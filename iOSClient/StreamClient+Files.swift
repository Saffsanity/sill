import Foundation
import UIKit
import UniformTypeIdentifiers
import StreamProtocol

/// A file shared into Sill from another app (the share sheet, Open In), waiting for the person's Send while a
/// session takes files, or for one to (`FilesShared.wait`).
struct FilesShared: Equatable {
    let sources: [DeviceFiles.Source]
    /// When it came (systemUptime).
    let at: Double
    var names: [String] { sources.map { FileNames.clean($0.name) } }
    /// How long a shared file waits for a session that takes files.
    static let wait = 600.0
}

// Files and photos, this device's side of the session (docs/files-plan.md §8): the Mac's word (`files` in its
// window list, `sessionPaired` in kind 16) decides what the Files rows offer (FilePolicy.deviceOffers); the rows'
// pickers, a file shared into Sill and the share sheet's question hand sources to DeviceFiles, which sends them
// on the session's connection; its snapshots come back here for the chip, the rows, VoiceOver, the background
// task that lets a transfer outlast Sill leaving the screen for a while, the device's auto-lock and the moves a
// transfer holds. From the Mac (docs/files-plan.md §8.4): its hello says `files` 1, so the Mac may offer it files
// (asked about while Ask Before Receiving Files is on) and answer its Get Files; DeviceFiles keeps them in Documents ›
// From ‹Mac›, and the chip shows them with Show and Save to Photos (PhotoSaver), or saves photos and videos to Photos
// by itself while Save Photos and Videos to Photos is on.
//
// Everything here is main thread.
extension StreamClient {
    private var macWord: String { macName.isEmpty ? "the Mac" : macName }

    /// What the Files rows and the share sheet's question offer now.
    var filesOffering: FilePolicy.Offering { filesOffering(ignoringLocal: false) }

    /// `ignoringLocal`: the Photos picker's items still loading (`showFilesLocally`, before DeviceFiles has
    /// them) do not count as a transfer of this device's: the send they lead to is theirs.
    private func filesOffering(ignoringLocal: Bool) -> FilePolicy.Offering {
        let sending = fileOut.map { !$0.isOver && !(ignoringLocal && $0.serial == OutgoingFiles.localSerial) } ?? false
        return FilePolicy.deviceOffers(connected: connected, hostFiles: hostFiles, hostVersion: hostVersion, locked: macLocked,
                                       sessionPaired: settings.host?.sessionPaired, sending: sending)
    }

    /// Each window list's `files`: a file shared into Sill that waited for such a session is asked about now.
    func hostFilesChanged(_ value: Int?) {
        if hostFiles != value { hostFiles = value }
        updateFilesContext()
    }

    /// The transfers' context: away from home (the remote door), the Mac's report of this device's link, Ask
    /// Before Receiving Files, the Mac's name (its folder in Documents).
    func updateFilesContext() {
        let away = remoteRoute != nil
        let behind = settings.host?.link.map { $0.state == LinkReport.behind || $0.state == LinkReport.stalled } ?? false
        deviceFiles.update(DeviceFiles.Context(away: away, linkBehind: behind, askBefore: Self.askBeforeReceivingOn, mac: macName))
    }

    // MARK: Files from the Mac

    /// This device's switch, Ask Before Receiving Files (the Settings panel's This iPad group, while the Mac gives
    /// files): on unless turned off. Files this device asked for (Get Files) come without asking either way. The
    /// device's own preference, never sent; read at each offer.
    static let askBeforeReceivingKey = "Sill.askBeforeReceiving"
    static var askBeforeReceivingOn: Bool {
        let defaults = UserDefaults.standard
        return defaults.object(forKey: askBeforeReceivingKey) == nil || defaults.bool(forKey: askBeforeReceivingKey)
    }

    /// This device's switch, Save Photos and Videos to Photos: off unless turned on (Noah's rule for new
    /// behaviour); with it on, the photos and videos of a transfer from the Mac go to the Photos library (add-only
    /// access, asked as the switch goes on) and leave Files once Photos has them.
    static let photosAutoSaveKey = "Sill.photosAutoSave"
    static var photosAutoSaveOn: Bool { UserDefaults.standard.bool(forKey: photosAutoSaveKey) }

    /// What the Get Files row and the receiving switches say now (FilePolicy.deviceGets).
    var filesGetting: FilePolicy.Offering {
        FilePolicy.deviceGets(connected: connected, hostFiles: hostFiles, locked: macLocked, sessionPaired: settings.host?.sessionPaired,
                              receiving: IncomingFiles.holdsMoves(fileIn))
    }

    /// Get Files from ‹Mac›…: the Mac shows its Open panel; the files chosen come without asking.
    func getFiles() {
        guard filesGetting == .yes, let c = connection else { return }
        updateFilesContext()
        deviceFiles.pickFiles(on: c)
        noteAction()
    }

    func acceptIncoming() { deviceFiles.acceptIncoming(); noteAction() }
    func declineIncoming() { deviceFiles.declineIncoming(); noteAction() }
    func cancelIncoming() { deviceFiles.cancelIncoming(); noteAction() }

    /// A snapshot of the transfer from the Mac: the chip and the rows, VoiceOver at its start and end, the
    /// background task and the auto-lock hold while it runs, and at its end the moves it held and, with Save
    /// Photos and Videos to Photos on, the photos and videos to Photos.
    func incomingSnapshot(_ s: IncomingFiles) {
        let was = fileIn
        fileIn = s
        fileInExpiry?.cancel()
        fileInExpiry = nil
        let newPhase = was?.serial != s.serial || !Self.samePhase(was?.phase, s.phase)
        if newPhase, let words = DeviceFilesCopy.incomingAnnouncement(s, mac: macWord, device: Self.deviceWord) {
            UIAccessibility.post(notification: .announcement, argument: words)
        }
        if s.isOver {
            endFilesBackgroundTaskIfIdle()
            if newPhase, UIDevice.current.userInterfaceIdiom == .phone, DeviceFilesCopy.incomingEndShown(s) {
                UINotificationFeedbackGenerator().notificationOccurred(DeviceFilesCopy.incomingWarns(s) ? .warning : .success)
            }
            if !DeviceFilesCopy.incomingEndShown(s) { fileIn = nil }
            let serial = s.serial
            let work = DispatchWorkItem { [weak self] in
                guard let self, self.fileIn?.serial == serial, self.fileIn?.isOver == true else { return }
                self.fileIn = nil
                self.photosResult = nil
            }
            fileInExpiry = work
            DispatchQueue.main.asyncAfter(deadline: .now() + DeviceFilesCopy.incomingResultLifetime, execute: work)
            if IncomingFiles.holdsMoves(was), !OutgoingFiles.holdsMoves(fileOut) { filesMovesResume() }
            if newPhase, case .done = s.phase, Self.photosAutoSaveOn, !s.photos.isEmpty { saveToPhotos(removing: true) }
            #if DEBUG
            print("files: \(DeviceFilesCopy.incomingTitle(s, mac: "the Mac", device: Self.deviceWord))")
            #endif
        } else {
            beginFilesBackgroundTask()
            lastFileProgressAt = ProcessInfo.processInfo.systemUptime
            if was?.written != s.written || newPhase { DeviceIdleTimer.shared.used() }
        }
    }

    private static func samePhase(_ a: IncomingFiles.Phase?, _ b: IncomingFiles.Phase) -> Bool {
        switch (a, b) {
        case (.picking?, .picking), (.asking?, .asking), (.receiving?, .receiving): return true
        case (.done?, .done), (.stopped?, .stopped): return a == b
        default: return false
        }
    }

    /// Save to Photos: the kept photos and videos of the last transfer from the Mac (add-only access, asked the
    /// first time). `removing`: the automatic switch's, which takes them out of Files once Photos has them.
    func saveToPhotos(removing: Bool = false) {
        guard let s = fileIn, let folder = s.folder, !s.photos.isEmpty else { return }
        let urls = s.photos.map { folder.appendingPathComponent($0) }
        photosResult = nil
        PhotoSaver.save(urls) { [weak self] result in
            guard let self else { return }
            if removing, case .saved = result { for url in urls { try? FileManager.default.removeItem(at: url) } }
            self.photosResult = result
            UIAccessibility.post(notification: .announcement, argument: DeviceFilesCopy.photosLine(result))
        }
        noteAction()
    }

    // MARK: Sending

    /// The person picked files or photos (the rows' pickers) or said Send to a shared file: one transfer on
    /// the session's connection. Dropped, Sill's own copies with it, when the session no longer takes files
    /// (a pick that finished after the Mac locked or the session ended).
    func sendFiles(_ sources: [DeviceFiles.Source]) {
        guard !sources.isEmpty else { return }
        guard filesOffering(ignoringLocal: true) == .yes, let c = connection else {
            for s in sources where s.ownCopy { DeviceFiles.deleteOwnCopy(s.url) }
            filesDropped()
            #if DEBUG
            print("files: \(sources.count) picked, not sent: the session offers \(filesOffering)")
            #endif
            return
        }
        updateFilesContext()
        deviceFiles.send(sources, on: c)
        noteAction()
        #if DEBUG
        print("files: sending \(sources.count) \(sources.count == 1 ? "file" : "files") to the Mac")
        #endif
    }

    /// The chip's Cancel (and Stop Sending): DeviceFiles' transfer, or the Photos picker's items still loading,
    /// whose send is then dropped (`filesLocalToken`).
    func cancelFiles() {
        if let out = fileOut, out.serial == OutgoingFiles.localSerial, !out.isOver {
            filesLocalToken += 1
            showFilesLocally(.stopped(reason: FileReason.cancelled.rawValue, message: nil, byPeer: false, name: nil), names: out.names)
        }
        deviceFiles.cancel()
        noteAction()
    }

    /// Something to show before DeviceFiles has a transfer: the Photos picker's items loading (`preparing`), or
    /// what could not be had of them (a stop with its reason), as the chip shows a transfer.
    func showFilesLocally(_ phase: OutgoingFiles.Phase, names: [String]) {
        let s = OutgoingFiles(serial: OutgoingFiles.localSerial, phase: phase, names: names, total: 0, acked: 0,
                              since: ProcessInfo.processInfo.systemUptime)
        fileSnapshot(s)
    }

    /// A pick that never became a transfer (the session no longer took files, or one of this device's had
    /// just started): the Photos picker's own "getting ready" goes, so nothing waits for it.
    func filesDropped() {
        guard let out = fileOut, out.serial == OutgoingFiles.localSerial, !out.isOver else { return }
        fileOut = nil
        endFilesBackgroundTaskIfIdle()
    }

    /// A snapshot of the transfer (DeviceFiles, or `showFilesLocally`): the chip and the rows, what
    /// VoiceOver hears at its start and end, the background task while it runs, the auto-lock hold, and at
    /// its end the moves it held.
    func fileSnapshot(_ s: OutgoingFiles) {
        let was = fileOut
        if was?.serial != s.serial {
            filePathCopied = nil
            filePathCollapsedSerial = nil
        }
        fileOut = s
        fileOutExpiry?.cancel()
        fileOutExpiry = nil
        let newPhase = was?.serial != s.serial || !Self.samePhase(was?.phase, s.phase)
        if newPhase, let words = DeviceFilesCopy.announcement(s, mac: macWord, device: Self.deviceWord) {
            UIAccessibility.post(notification: .announcement, argument: words)
        }
        if s.isOver {
            endFilesBackgroundTaskIfIdle()
            if newPhase, UIDevice.current.userInterfaceIdiom == .phone {
                UINotificationFeedbackGenerator().notificationOccurred(DeviceFilesCopy.warns(s) ? .warning : .success)
            }
            let hasCopyAction = copyButtonShown(s)
            if !(hasCopyAction && HostSettingsPanel.voiceOverRunning) {
                scheduleFileOutExpiry(serial: s.serial, after: DeviceFilesCopy.resultLifetime(copyable: hasCopyAction))
            }
            if OutgoingFiles.holdsMoves(was), !IncomingFiles.holdsMoves(fileIn) { filesMovesResume() }
            #if DEBUG
            print("files: \(DeviceFilesCopy.title(s, mac: "the Mac", device: Self.deviceWord))")
            #endif
        } else {
            beginFilesBackgroundTask()
            lastFileProgressAt = ProcessInfo.processInfo.systemUptime
            if was?.acked != s.acked || newPhase { DeviceIdleTimer.shared.used() }
        }
    }

    func copyButtonShown(_ out: OutgoingFiles) -> Bool {
        DeviceFilesCopy.copyButtonShown(out, collapsedSerial: filePathCollapsedSerial, copiedSerial: filePathCopied?.serial)
    }

    /// The first interaction elsewhere gives the picture its touches back.
    func collapseFileResult() {
        guard let out = fileOut, copyButtonShown(out) else { return }
        filePathCollapsedSerial = out.serial
        let remaining = DeviceFilesCopy.plainResultRemaining(out, now: ProcessInfo.processInfo.systemUptime)
        scheduleFileOutExpiry(serial: out.serial, after: remaining)
    }

    private func clearFileResult() {
        fileOutExpiry?.cancel()
        fileOutExpiry = nil
        fileOut = nil
        filePathCopied = nil
        filePathCollapsedSerial = nil
    }

    private func scheduleFileOutExpiry(serial: Int, after seconds: Double) {
        guard seconds > 0 else { clearFileResult(); return }
        fileOutExpiry?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.fileOut?.serial == serial, self.fileOut?.isOver == true else { return }
            self.clearFileResult()
        }
        fileOutExpiry = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    func observeFilesAccessibility() {
        NotificationCenter.default.addObserver(forName: UIAccessibility.voiceOverStatusDidChangeNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            guard let self, let out = self.fileOut, self.copyButtonShown(out) else { return }
            if HostSettingsPanel.voiceOverRunning {
                self.fileOutExpiry?.cancel()
                self.fileOutExpiry = nil
            } else if self.fileOutExpiry == nil {
                self.scheduleFileOutExpiry(serial: out.serial, after: DeviceFilesCopy.copyableResultLifetime)
            }
        }
    }

    /// Copies the Mac's saved file path(s) to both this device's pasteboard and the Mac's pasteboard (`kind 32`),
    /// then relays directly into Sill's native `ClipboardChip` ("Paste on ‹Mac›") so one tap on `Paste` sends `⌘V`
    /// once the person focuses their target input field.
    func copySavedFilePaths() {
        guard let out = fileOut, let text = DeviceFilesCopy.copyablePaths(out) else { return }
        let pasteWaiting = clipboardReceipt.map { !$0.late } ?? false
        let macPayload = (!pasteWaiting && connected && ClipboardPolicy.hostTakes(hostClipboard) && Self.clipboardOn)
            ? ClipboardPolicy.payload(text: text)
            : nil
        let sentToMac = (macPayload != nil)

        let board = UIPasteboard.general
        var pasteboardOpts: [UIPasteboard.OptionsKey: Any] = [
            .expirationDate: Date().addingTimeInterval(ClipboardPolicy.deviceExpiry),
        ]
        if sentToMac {
            pasteboardOpts[.localOnly] = true
        }
        board.setItems([[UTType.utf8PlainText.identifier: text]], options: pasteboardOpts)

        if let payload = macPayload {
            send(.clipboard, payload: payload)
            clipboardSent = ClipboardPolicy.Sent(text: text, changeCount: board.changeCount)
        }

        if UIDevice.current.userInterfaceIdiom == .phone {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }

        let canRelayToPasteChip = sentToMac && ClipboardPolicy.offersChip(
            connected: connected,
            hostClipboard: hostClipboard,
            switchOn: Self.clipboardOn,
            hasStrings: board.hasStrings,
            changeCount: board.changeCount,
            handled: clipboardHandled
        )
        if canRelayToPasteChip {
            clearFileResult()
            clipboardNoteExpiry?.cancel()
            clipboardNoteExpiry = nil
            clipboardNote = nil
            if clipboardChip { hideClipboardChip() }
            lookAtClipboard(why: "copied saved file path")
        } else {
            if sentToMac {
                clipboardHandled = board.changeCount
            }
            let line = DeviceFilesCopy.pathCopiedLine(count: out.names.count, mac: sentToMac ? macWord : nil)
            filePathCopied = (serial: out.serial, text: line)
            UIAccessibility.post(notification: .announcement, argument: line)
            scheduleFileOutExpiry(serial: out.serial, after: DeviceFilesCopy.copiedFlashLifetime)
        }
        noteAction()
    }

    /// Dismisses the completed transfer chip right away.
    func dismissFileResult() {
        guard fileOut?.isOver == true else { return }
        clearFileResult()
        noteAction()
    }

    private static func samePhase(_ a: OutgoingFiles.Phase?, _ b: OutgoingFiles.Phase) -> Bool {
        switch (a, b) {
        case (.preparing?, .preparing), (.offering?, .offering), (.sending?, .sending), (.finishing?, .finishing): return true
        case (.done?, .done), (.stopped?, .stopped): return a == b
        default: return false
        }
    }

    /// While a transfer runs, Sill leaving the screen keeps it going for the time iOS gives a background
    /// task (about 30 s); when that ends, the transfer stops `background`, and the chip says so when Sill
    /// comes back. With Picture in Picture showing, Sill runs and the transfer goes on. Either direction's.
    private func beginFilesBackgroundTask() {
        guard filesBackgroundTask == .invalid else { return }
        filesBackgroundTask = UIApplication.shared.beginBackgroundTask(withName: "Sill files") { [weak self] in
            guard let self else { return }
            self.deviceFiles.stop(.background, tellPeer: true)
            self.endFilesBackgroundTask()
        }
    }

    /// The background task ends once neither direction runs.
    private func endFilesBackgroundTaskIfIdle() {
        guard !DeviceFilesCopy.movesWait(out: fileOut, incoming: fileIn) else { return }
        endFilesBackgroundTask()
    }

    private func endFilesBackgroundTask() {
        guard filesBackgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(filesBackgroundTask)
        filesBackgroundTask = .invalid
    }

    /// The session ended: its transfer with it (`lost`; the Mac deletes what it had when the connection
    /// goes). The chip's last word stays for its moment; a shared file keeps waiting for the next session.
    func filesSessionEnded() {
        deviceFiles.stop(.lost, tellPeer: false)
        hostFiles = nil
        lastFileProgressAt = nil
        if let out = fileOut, out.isOver, DeviceFilesCopy.copyablePaths(out) != nil {
            clearFileResult()
        }
    }

    // MARK: A file shared into Sill

    /// A file another app opened in Sill (the share sheet's Sill, Open In): its own copy when iOS made one
    /// (the app's Inbox), moved to the outbox; else the original, read in place under its security scope.
    /// While a session takes files the chip asks "Send ‹name› to ‹Mac›?"; else it waits `FilesShared.wait`
    /// for one, and the connect screen's line says so.
    func fileShared(_ url: URL) {
        let fm = FileManager.default
        let name = url.lastPathComponent
        var source = DeviceFiles.Source(url: url, name: name, scoped: true, type: UTType(filenameExtension: url.pathExtension)?.identifier)
        let inbox = SillDocuments.inbox
        if url.standardizedFileURL.path.hasPrefix(inbox.standardizedFileURL.path + "/") {
            let folder = DeviceFiles.outbox.appendingPathComponent(UUID().uuidString, isDirectory: true)
            let moved = folder.appendingPathComponent(name)
            do {
                try fm.createDirectory(at: folder, withIntermediateDirectories: true)
                try fm.moveItem(at: url, to: moved)
                source = DeviceFiles.Source(url: moved, name: name, ownCopy: true, type: source.type)
            } catch {
                try? fm.removeItem(at: url)
                showFilesLocally(.stopped(reason: FileReason.cantRead.rawValue, message: nil, byPeer: false, name: FileNames.clean(name)), names: [name])
                return
            }
        }
        if let old = filesShared { dropShared(old) }
        filesShared = FilesShared(sources: [source], at: ProcessInfo.processInfo.systemUptime)
        filesSharedExpiry?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, let shared = self.filesShared else { return }
            self.dropShared(shared)
            self.filesShared = nil
        }
        filesSharedExpiry = work
        DispatchQueue.main.asyncAfter(deadline: .now() + FilesShared.wait, execute: work)
        #if DEBUG
        print("files: a file shared into Sill (\(source.ownCopy ? "Sill's own copy" : "in place")); the session offers \(filesOffering)")
        #endif
    }

    /// The share question's Send.
    func sendShared() {
        guard let shared = filesShared else { return }
        filesShared = nil
        filesSharedExpiry?.cancel()
        filesSharedExpiry = nil
        sendFiles(shared.sources)
    }

    /// The share question's Cancel.
    func cancelShared() {
        guard let shared = filesShared else { return }
        filesShared = nil
        filesSharedExpiry?.cancel()
        filesSharedExpiry = nil
        dropShared(shared)
    }

    private func dropShared(_ shared: FilesShared) {
        for s in shared.sources where s.ownCopy { DeviceFiles.deleteOwnCopy(s.url) }
    }
}
