import AppKit
import CoreGraphics
import StreamProtocol

/// Synthesizes a macOS file drag-and-drop onto `point` (CG global points, top-left origin) from an 8×8
/// non-activating panel of Sill's own, reporting whether the receiving window accepted the session
/// (docs/files-plan.md §7.4). Main actor only.
@MainActor
final class FileDrop: NSObject, NSDraggingSource {
    enum StartResolution {
        case drop(point: CGPoint, appName: String)
        case refused(String?)
    }

    enum JobOutcome {
        case droppedInto(String)
        case refused(String?)
    }

    private struct QueuedJob {
        let ownerID: ObjectIdentifier
        let urls: [URL]
        let resolve: () -> StartResolution
        let done: (JobOutcome) -> Void
    }

    private var runID: UInt64 = 0
    private var activeOwnerID: ObjectIdentifier?
    private var activeAppName: String = ""
    private var panel: NSPanel?
    private var pendingURLs: [URL] = []
    private var completion: ((JobOutcome) -> Void)?
    private var safetyTimer: DispatchWorkItem?
    private var runBySession: [ObjectIdentifier: UInt64] = [:]
    private var activeSessionID: ObjectIdentifier?
    private var mouseDownPosted = false
    private var mouseUpPosted = false
    private var lastPostedPoint: CGPoint = .zero
    private var waitingJobs: [QueuedJob] = []
    private var reportingBusy = false

    var onSillMotion: (() -> Void)?
    var onDragActiveChanged: ((Bool) -> Void)?
    var canPost: () -> Bool = { true }

    /// Inspects the frontmost on-screen window at `point` (CG global coordinates, top-left origin),
    /// ignoring Sill's own windows, transparent shims, wallpaper/desktop layers (`layer < 0`), and
    /// Window Server cursor layers below `dockLayerFloor` while preserving the menu bar (`layer == 24`).
    static func topmostWindow(at point: CGPoint) -> FileDropPolicy.TopWindow? {
        let selfPID = getpid()
        let ceiling = Int(CGWindowLevelForKey(.popUpMenuWindow))
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] else {
            return nil
        }
        let running = NSWorkspace.shared.runningApplications
        var bundleByPID: [Int32: String] = [:]
        for app in running {
            if let bid = app.bundleIdentifier {
                bundleByPID[app.processIdentifier] = bid
            }
        }
        for entry in list {
            guard let pidNum = entry[kCGWindowOwnerPID as String] as? NSNumber else { continue }
            let pid = pidNum.int32Value
            if pid == selfPID { continue }
            let layer = (entry[kCGWindowLayer as String] as? NSNumber)?.intValue ?? 0
            if layer < 0 || layer >= ceiling { continue }
            let alpha = (entry[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1.0
            if alpha <= 0.01 { continue }
            guard let boundsDict = entry[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: boundsDict),
                  rect.width > 1, rect.height > 1,
                  rect.contains(point) else {
                continue
            }
            let ownerName = (entry[kCGWindowOwnerName as String] as? String) ?? ""
            let bundleID = bundleByPID[pid]
            if ownerName == "Window Server" && bundleID == nil && layer < FileDropPolicy.dockLayerFloor {
                continue
            }
            if layer == 0 && ownerName.isEmpty && (bundleID ?? "").isEmpty { continue }
            let wid = (entry[kCGWindowNumber as String] as? NSNumber)?.uint32Value ?? 0
            return FileDropPolicy.TopWindow(windowID: wid, ownerName: ownerName, bundleID: bundleID, pid: pid, layer: layer)
        }
        return nil
    }

    private func syncBusy() {
        let busy = (completion != nil || activeSessionID != nil || !waitingJobs.isEmpty)
        if busy != reportingBusy {
            reportingBusy = busy
            onDragActiveChanged?(busy)
        }
    }

    /// Cancels any active and queued drops (e.g. when the Mac locks or Sill quits), balancing any held left button.
    func cancelAll(refusal: String? = nil) {
        let queued = waitingJobs
        waitingJobs = []
        activeSessionID = nil
        runBySession.removeAll()
        finishCurrent(forRun: runID, outcome: .refused(refusal), startNext: false)
        for job in queued {
            job.done(.refused(refusal))
        }
        syncBusy()
    }

    /// Cancels any queued or active drop belonging to `ownerID` (e.g. when that session disconnects or unpairs).
    func cancel(forOwner ownerID: ObjectIdentifier, refusal: String? = nil) {
        let removed = waitingJobs.filter { $0.ownerID == ownerID }
        waitingJobs.removeAll { $0.ownerID == ownerID }
        for job in removed {
            job.done(.refused(refusal))
        }
        if activeOwnerID == ownerID {
            activeSessionID = nil
            finishCurrent(forRun: runID, outcome: .refused(refusal), startNext: true)
        }
        syncBusy()
    }

    /// Enqueues or starts the synthetic drag for `ownerID`, resolving `resolve()` right as the job starts
    /// so window visibility, lock state, and source coordinates are fresh at injection time.
    func enqueue(ownerID: ObjectIdentifier, urls: [URL],
                 resolve: @escaping () -> StartResolution,
                 done: @escaping (JobOutcome) -> Void) {
        guard !urls.isEmpty else { done(.refused(nil)); return }
        let job = QueuedJob(ownerID: ownerID, urls: urls, resolve: resolve, done: done)
        if completion != nil || activeSessionID != nil {
            waitingJobs.append(job)
            syncBusy()
            return
        }
        startJob(job)
    }

    private func startJob(_ job: QueuedJob) {
        guard canPost() else {
            job.done(.refused(nil))
            startNextIfAny()
            return
        }
        let point: CGPoint
        let appName: String
        switch job.resolve() {
        case .refused(let why):
            job.done(.refused(why))
            startNextIfAny()
            return
        case .drop(let pt, let app):
            point = pt
            appName = app
        }

        runID &+= 1
        let thisRun = runID
        activeOwnerID = job.ownerID
        activeAppName = appName
        pendingURLs = job.urls
        completion = job.done
        mouseDownPosted = false
        mouseUpPosted = false
        lastPostedPoint = point
        syncBusy()

        let zeroHeight = NSScreen.screens.first?.frame.height ?? CGDisplayBounds(CGMainDisplayID()).height
        let appKitFrame = NSRect(x: point.x - 4, y: zeroHeight - point.y - 4, width: 8, height: 8)
        let p = UnclampedDropPanel(contentRect: appKitFrame,
                                   styleMask: [.borderless, .nonactivatingPanel],
                                   backing: .buffered,
                                   defer: false)
        p.level = .screenSaver
        p.sharingType = .none
        p.isOpaque = false
        p.backgroundColor = NSColor.black.withAlphaComponent(0.01)
        p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.setFrame(appKitFrame, display: true)

        let view = FileDropStartView(frame: NSRect(x: 0, y: 0, width: 8, height: 8))
        view.onPress = { [weak self, weak view] event in
            guard let self, let view, self.runID == thisRun, self.completion != nil else { return }
            self.beginSession(from: view, event: event, forRun: thisRun)
        }
        p.contentView = view
        p.orderFrontRegardless()
        panel = p

        // Pre-release watchdog in case mouseDown/mouseUp blocks never reach completion.
        armSafetyTimer(forRun: thisRun, after: 1.5)

        let source = CGEventSource(stateID: .hidSystemState)
        func post(_ type: CGEventType, at pos: CGPoint, after: Double) {
            DispatchQueue.main.asyncAfter(deadline: .now() + after) { [weak self] in
                guard let self, self.runID == thisRun, self.completion != nil else { return }
                guard self.canPost() else {
                    self.activeSessionID = nil
                    self.finishCurrent(forRun: thisRun, outcome: .refused(nil), startNext: true)
                    return
                }
                self.onSillMotion?()
                self.lastPostedPoint = pos
                if type == .leftMouseDown { self.mouseDownPosted = true }
                if type == .leftMouseUp {
                    self.mouseUpPosted = true
                    // Give the target app's `performDragOperation` 2.5 s from release to finish.
                    self.armSafetyTimer(forRun: thisRun, after: 2.5)
                }
                CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: pos, mouseButton: .left)?
                    .post(tap: .cghidEventTap)
            }
        }

        post(.mouseMoved, at: point, after: 0.04)
        post(.leftMouseDown, at: point, after: 0.09)
        post(.leftMouseDragged, at: CGPoint(x: point.x + 6, y: point.y + 6), after: 0.18)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            guard let self, self.runID == thisRun else { return }
            self.panel?.orderOut(nil)
        }
        post(.leftMouseDragged, at: CGPoint(x: point.x + 2, y: point.y + 2), after: 0.36)
        post(.leftMouseDragged, at: point, after: 0.50)
        post(.leftMouseUp, at: point, after: 0.68)
    }

    private func armSafetyTimer(forRun thisRun: UInt64, after seconds: Double) {
        safetyTimer?.cancel()
        let timeout = DispatchWorkItem { [weak self] in
            guard let self, self.runID == thisRun else { return }
            self.activeSessionID = nil
            self.finishCurrent(forRun: thisRun, outcome: .refused(FileDropPolicy.notTakenReason), startNext: true)
        }
        safetyTimer = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: timeout)
    }

    private func beginSession(from view: NSView, event: NSEvent, forRun thisRun: UInt64) {
        guard canPost() else {
            finishCurrent(forRun: thisRun, outcome: .refused(nil), startNext: true)
            return
        }
        let items = pendingURLs.map { url -> NSDraggingItem in
            let item = NSDraggingItem(pasteboardWriter: url as NSURL)
            item.setDraggingFrame(NSRect(x: 0, y: 0, width: 8, height: 8),
                                  contents: NSWorkspace.shared.icon(forFile: url.path))
            return item
        }
        guard !items.isEmpty else {
            finishCurrent(forRun: thisRun, outcome: .refused(nil), startNext: true)
            return
        }
        let session = view.beginDraggingSession(with: items, event: event, source: self)
        let sid = ObjectIdentifier(session)
        runBySession[sid] = thisRun
        activeSessionID = sid
    }

    nonisolated func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        [.copy, .generic]
    }

    nonisolated func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        let took = !operation.isEmpty
        let sid = ObjectIdentifier(session)
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let mappedRun = self.runBySession.removeValue(forKey: sid)
            if self.activeSessionID == sid {
                self.activeSessionID = nil
            }
            if let mappedRun {
                let outcome: JobOutcome = took
                    ? .droppedInto(self.activeAppName)
                    : .refused(FileDropPolicy.notTakenReason)
                self.finishCurrent(forRun: mappedRun, outcome: outcome, startNext: true)
            } else {
                self.startNextIfAny()
                self.syncBusy()
            }
        }
    }

    private func finishCurrent(forRun targetRun: UInt64, outcome: JobOutcome, startNext: Bool) {
        guard runID == targetRun, let cb = completion else { return }
        completion = nil
        activeOwnerID = nil
        safetyTimer?.cancel()
        safetyTimer = nil
        panel?.close()
        panel = nil
        pendingURLs = []

        if mouseDownPosted && !mouseUpPosted {
            mouseUpPosted = true
            onSillMotion?()
            let source = CGEventSource(stateID: .hidSystemState)
            CGEvent(mouseEventSource: source, mouseType: .leftMouseUp, mouseCursorPosition: lastPostedPoint, mouseButton: .left)?
                .post(tap: .cghidEventTap)
        }

        cb(outcome)
        if startNext { startNextIfAny() }
        syncBusy()
    }

    private func startNextIfAny() {
        guard completion == nil, activeSessionID == nil else { return }
        guard !waitingJobs.isEmpty else {
            syncBusy()
            return
        }
        let next = waitingJobs.removeFirst()
        startJob(next)
    }
}

private final class UnclampedDropPanel: NSPanel {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}

private final class FileDropStartView: NSView {
    var onPress: ((NSEvent) -> Void)?
    override func mouseDown(with event: NSEvent) { onPress?(event) }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
