import Foundation
import UniformTypeIdentifiers
import StreamProtocol

/// The device's own words for files and photos (docs/files-plan.md §10): the Files rows of This ‹device›,
/// their footnote, and the chip over the stream that follows a transfer either way. The reasons' words both
/// ends share are FilesCopy's (StreamProtocol). Pure (Foundation, UniformTypeIdentifiers and StreamProtocol):
/// Tests/checks/files reads every line, and which rows and which chip show when (`rows`, `chip`).
enum DeviceFilesCopy {
    /// A stopped transfer's reason that never goes on the wire: the person picked a folder, which this
    /// version does not send (docs/files-plan.md §8.3).
    static let folderReason = "folder"

    // MARK: The rows

    static func sendFiles(mac: String) -> String { String(localized: "Send Files to \(mac)…") }
    static func sendPhotos(mac: String) -> String { String(localized: "Send Photos to \(mac)…") }

    /// How the Files rows show for what FilePolicy.deviceOffers says: hidden (nothing to show: the CLI,
    /// a locked Mac, whose header already says why), shown and enabled only at `yes`, shown disabled with
    /// the footnote's reason otherwise.
    struct Rows: Equatable {
        let shown: Bool
        let enabled: Bool
    }

    static func rows(_ offering: FilePolicy.Offering) -> Rows {
        switch offering {
        case .hidden: return Rows(shown: false, enabled: false)
        case .yes: return Rows(shown: true, enabled: true)
        case .older, .off, .notPaired, .busy: return Rows(shown: true, enabled: false)
        }
    }

    /// Under the rows: where the files go, or why the rows are disabled. Nil while they are hidden.
    static func footnote(_ offering: FilePolicy.Offering, mac: String, device: String) -> String? {
        switch offering {
        case .hidden: return nil
        case .yes, .busy:
            return String(localized: "Files and photos you send go to \(FilesCopy.defaultPlace) on \(mac), or to the folder chosen in Sill’s Settings there. They go as they are: photos and videos as originals.")
        case .notPaired:
            return String(localized: "Files go only between paired devices. Pair this \(device) with \(mac) to send files.")
        case .off:
            return String(localized: "\(mac) doesn’t take files now. Turn on Share files with devices in Sill’s Settings on \(mac).")
        case .older:
            return String(localized: "To send files, update Sill on \(mac).")
        }
    }

    // MARK: The chip

    /// "“IMG_1204.heic”", or "3 files".
    static func what(_ names: [String]) -> String {
        names.count == 1 ? "“\(names[0])”" : String(localized: "\(names.count) files")
    }

    /// The chip's first line for a transfer in each phase.
    static func title(_ s: OutgoingFiles, mac: String, device: String) -> String {
        switch s.phase {
        case .preparing: return String(localized: "Getting \(what(s.names)) ready…")
        case .offering, .sending, .finishing: return String(localized: "Sending \(what(s.names)) to \(mac)")
        case .done(let t): return saved(t, count: s.names.count, mac: mac)
        case .stopped(let reason, let message, let byPeer, let name):
            return stopped(reason, message: message, byPeer: byPeer, name: name, mac: mac, device: device)
        }
    }

    /// The chip's second line while it runs: what it waits for, or how far it is. Nil once it is over.
    static func detail(_ s: OutgoingFiles, mac: String) -> String? {
        switch s.phase {
        case .preparing: return String(localized: "Reading the files…")
        case .offering: return String(localized: "Waiting for \(mac)…")
        case .sending, .finishing: return percent(s.fraction)
        case .done, .stopped: return nil
        }
    }

    /// "42%": rounded down, so it says 100% only once the Mac has written every byte.
    static func percent(_ fraction: Double) -> String {
        let f = fraction.isFinite ? min(max(fraction, 0), 1) : 0
        return "\(Int((f * 100).rounded(.down)))%"
    }

    /// The Mac's `done`: "Dropped into ‹App› on ‹Mac›." when a drop succeeded, or "Saved in Downloads › Sill on ‹Mac›."
    /// (with why the drop did not happen, if offered as a drop).
    static func saved(_ t: FileTransfer, count: Int, mac: String) -> String {
        if let appRaw = t.droppedInto {
            let app = appRaw == "the app" ? String(localized: "the app") : SafeText.label(appRaw, limit: 80)
            if !app.isEmpty {
                return count == 1 ? String(localized: "Dropped into \(app) on \(mac).")
                                  : String(localized: "Dropped \(count) files into \(app) on \(mac).")
            }
        }
        let place = SafeText.label(t.place ?? "", limit: 120)
        let where_ = place.isEmpty ? FilesCopy.defaultPlace : place
        let base = count == 1 ? String(localized: "Saved in \(where_) on \(mac).") : String(localized: "Saved \(count) files in \(where_) on \(mac).")
        if let whyRaw = t.dropRefused {
            // Leave room for the switch's name and the Mac's full name (up to 63 bytes).
            var why = SafeText.label(whyRaw, limit: 128)
            while why.hasSuffix(".") { why.removeLast() }
            if !why.isEmpty {
                return base + sentenceGap + dropRefusal(why, mac: mac)
            }
        }
        return base
    }

    private static var sentenceGap: String {
        String(localized: "SentenceGap", defaultValue: " ", comment: "Between two sentences joined into one footnote: a space in English; empty in Chinese.")
    }

    /// The Mac sends English. Translate known refusals here and keep a newer Mac's own explanation.
    private static func dropRefusal(_ why: String, mac: String) -> String {
        switch why {
        case "\(mac) was locked": return String(localized: "It wasn’t dropped: \(mac) was locked.")
        case "“Let devices drop files into apps” is off in Sill’s Settings on \(mac)":
            return String(localized: "It wasn’t dropped: “Let devices drop files into apps” is off in Sill’s Settings on \(mac).")
        case "“Share files with devices” was turned off on \(mac)":
            return String(localized: "It wasn’t dropped: “Share files with devices” was turned off on \(mac).")
        case "\(mac) can’t click for Sill yet": return String(localized: "It wasn’t dropped: \(mac) can’t click for Sill yet.")
        case "a mouse button was held": return String(localized: "It wasn’t dropped: a mouse button was held.")
        case "nothing was on screen": return String(localized: "It wasn’t dropped: nothing was on screen.")
        case "another window was chosen while it sent": return String(localized: "It wasn’t dropped: another window was chosen while it sent.")
        case "it landed outside the window": return String(localized: "It wasn’t dropped: it landed outside the window.")
        case "the Dock was there": return String(localized: "It wasn’t dropped: the Dock was there.")
        case "macOS controls were there": return String(localized: "It wasn’t dropped: macOS controls were there.")
        case "another window covers that spot": return String(localized: "It wasn’t dropped: another window covers that spot.")
        case "the window there didn’t take it": return String(localized: "It wasn’t dropped: the window there didn’t take it.")
        default: return String(localized: "It wasn’t dropped: \(why).")
        }
    }

    /// A stopped transfer's line: the person's own Cancel, a folder, or the reason both ends share
    /// (FilesCopy.reasonLine; one this build does not know by the Mac's own words).
    static func stopped(_ reason: String, message: String?, byPeer: Bool, name: String?, mac: String, device: String) -> String {
        if reason == folderReason {
            return name.map { String(localized: "“\($0)” is a folder. Sill sends files, not folders.") } ?? String(localized: "That is a folder. Sill sends files, not folders.")
        }
        if reason == FileReason.cancelled.rawValue {
            return byPeer ? String(localized: "\(mac) stopped the transfer.") : String(localized: "Sending stopped.")
        }
        return FilesCopy.reasonLine(reason, mac: mac, device: device, name: name, message: message)
    }

    /// Whether the chip's line is a warning (the triangle): anything stopped but the person's own Cancel.
    static func warns(_ s: OutgoingFiles) -> Bool {
        if case .stopped(let reason, _, let byPeer, _) = s.phase {
            return !(reason == FileReason.cancelled.rawValue && !byPeer)
        }
        return false
    }

    /// VoiceOver's label for the running chip, its value the percentage.
    static func spoken(_ s: OutgoingFiles, mac: String, device: String) -> String {
        let title = title(s, mac: mac, device: device)
        guard let detail = detail(s, mac: mac) else { return title }
        return title + ", " + detail
    }

    /// What VoiceOver is told as a transfer starts, ends or stops: nil for the phases in between.
    static func announcement(_ s: OutgoingFiles, mac: String, device: String) -> String? {
        switch s.phase {
        case .offering: return String(localized: "Sending \(what(s.names)) to \(mac).")
        case .done, .stopped: return title(s, mac: mac, device: device)
        case .preparing, .sending, .finishing: return nil
        }
    }

    static let cancel = String(localized: "Cancel")
    static let cancelSpoken = String(localized: "Cancel sending")
    static let send = String(localized: "Send")
    /// The Files rows' row while a transfer runs.
    static let stopSending = String(localized: "Stop Sending")

    /// The Settings panel's line under the Files rows while a transfer runs or just ended: the chip's words
    /// on one line ("Sending “a.pdf” to Mac mini · 42%").
    static func panelLine(_ s: OutgoingFiles, mac: String, device: String) -> String {
        title(s, mac: mac, device: device) + (detail(s, mac: mac).map { " · " + $0 } ?? "")
    }

    // MARK: A file shared into Sill

    /// The chip's question while a session takes files.
    static func sendShared(_ names: [String], mac: String) -> String { String(localized: "Send \(what(names)) to \(mac)?") }
    /// The connect screen's line while none does.
    static func sharedWaits(_ names: [String]) -> String { String(localized: "Connect to a Mac to send \(what(names)).") }

    /// How long a transfer's end stays on the chip.
    static let resultLifetime = 6.0

    // MARK: Files from the Mac (docs/files-plan.md §8.4, §9 and §10)

    static func getFiles(mac: String) -> String { String(localized: "Get Files from \(mac)…") }
    static let askBeforeTitle = String(localized: "Ask Before Receiving Files")
    static let photosTitle = String(localized: "Save Photos and Videos to Photos")

    /// Under the receiving rows: where files from the Mac are, whether Sill asks first, and where photos go.
    static func receiveFootnote(askBefore: Bool, photos: Bool, mac: String, device: String) -> String {
        var out = String(localized: "Files from \(mac) are in the Files app, in On My \(device) › Sill.")
        out += askBefore ? String(localized: " Sill asks before saving files \(mac) sends you; files you get with Get Files come at once.")
                         : String(localized: " Files \(mac) sends you are saved without asking.")
        if photos { out += String(localized: " Photos and videos from \(mac) go to your Photos library.") }
        return out
    }

    /// The folder in Documents (On My ‹iPad› › Sill) where files from `mac` go: "From Mac mini", the Mac's name
    /// cleaned as a file's name is (FileNames: one component, never hidden).
    static let fromPrefix = "From "
    static func folderName(mac: String) -> String {
        let name = FileNames.clean(mac)
        return fromPrefix + (name == FileNames.fallback && mac.isEmpty ? String(localized: "Mac") : name)
    }

    /// Where they are, in this device's words, which `done` tells the Mac (`FileTransfer.place`).
    static func place(mac: String) -> String { String(localized: "Files › Sill › \(folderName(mac: mac))") }

    /// A photo or a video, by its cleaned name's extension (never the sender's `type`): what Save to Photos
    /// takes.
    static func isPhotoOrVideo(_ name: String) -> Bool {
        let ext = (name as NSString).pathExtension
        guard !ext.isEmpty, let type = UTType(filenameExtension: ext) else { return false }
        return type.conforms(to: .image) || type.conforms(to: .movie)
    }

    /// The chip's first line for a transfer from the Mac.
    static func incomingTitle(_ i: IncomingFiles, mac: String, device: String) -> String {
        switch i.phase {
        case .picking: return i.inPicture ? String(localized: "Choose the files on \(mac)’s picture") : String(localized: "Choose files on \(mac)")
        case .asking: return String(localized: "\(mac) wants to send you \(what(i.names)) (\(FilesCopy.size(i.total))).")
        case .receiving: return String(localized: "Receiving \(what(i.names)) from \(mac)")
        case .done(let kept):
            return kept.count == 1 ? String(localized: "“\(kept[0])” from \(mac) is in Files › Sill.") : String(localized: "\(kept.count) files from \(mac) are in Files › Sill.")
        case .stopped(let reason, let message, let byPeer, let name):
            return incomingStopped(reason, message: message, byPeer: byPeer, name: name, names: i.names, mac: mac, device: device)
        }
    }

    /// The chip's second line while it runs; nil otherwise.
    static func incomingDetail(_ i: IncomingFiles) -> String? {
        if case .receiving = i.phase { return percent(i.fraction) }
        return nil
    }

    /// A transfer from the Mac that stopped, in the receiver's words; a reason this end has none of its own
    /// for, in the words both ends share (FilesCopy.reasonLine).
    static func incomingStopped(_ reason: String, message: String?, byPeer: Bool, name: String?, names: [String],
                                mac: String, device: String) -> String {
        let file = name.map { "“\($0)”" } ?? what(names)
        switch FileReason(rawValue: reason) {
        case .cancelled?: return byPeer ? String(localized: "\(mac) stopped the transfer.") : String(localized: "Receiving stopped.")
        case .noRoom? where !byPeer: return String(localized: "There isn’t enough room on this \(device) for \(file).")
        case .cantSave? where !byPeer: return String(localized: "Sill couldn’t save \(file) on this \(device).")
        case .lost?: return String(localized: "The connection to \(mac) ended before \(file) came.")
        case .stalled?: return String(localized: "The transfer from \(mac) stopped moving.")
        case .damaged?: return String(localized: "\(file) didn’t arrive whole.")
        case .background?: return String(localized: "Receiving stopped when Sill left the screen.")
        case .locked?: return String(localized: "\(mac) locked, so the transfer stopped.")
        case .off?: return String(localized: "\(mac) doesn’t share files now.")
        default: return FilesCopy.reasonLine(reason, mac: mac, device: device, name: name, message: message)
        }
    }

    /// Whether a transfer from the Mac's end shows on the chip: not this device's own Decline, nor a question
    /// nobody here answered (nobody looked); every other end does.
    static func incomingEndShown(_ i: IncomingFiles) -> Bool {
        if case .stopped(let reason, _, let byPeer, _) = i.phase, !byPeer,
           reason == FileReason.declined.rawValue || reason == FileReason.noAnswer.rawValue { return false }
        return true
    }

    /// Whether its end is a warning: anything stopped but this device's own Cancel and the Open panel's (nothing chosen).
    static func incomingWarns(_ i: IncomingFiles) -> Bool {
        guard case .stopped(let reason, _, let byPeer, _) = i.phase, reason != FileReason.nothingChosen.rawValue else { return false }
        return !(reason == FileReason.cancelled.rawValue && !byPeer)
    }

    /// What VoiceOver is told as a transfer from the Mac is offered, starts, ends or stops.
    static func incomingAnnouncement(_ i: IncomingFiles, mac: String, device: String) -> String? {
        switch i.phase {
        case .picking: return incomingTitle(i, mac: mac, device: device) + "."
        case .asking: return String(localized: "\(mac) wants to send you \(what(i.names)).")
        case .receiving: return String(localized: "Receiving \(what(i.names)) from \(mac).")
        case .done, .stopped: return incomingEndShown(i) ? incomingTitle(i, mac: mac, device: device) : nil
        }
    }

    /// How long the end of a transfer from the Mac stays on the chip: longer than one to it, for Preview, Open
    /// and Save to Photos.
    static let incomingResultLifetime = 12.0

    static let accept = String(localized: "Accept")
    static let decline = String(localized: "Decline")
    /// The first kept file, over the stream (Quick Look, which carries the system's Share).
    static let preview = String(localized: "Preview")
    /// The folder the files went to, in Files' own browser (FilesOverStream). A folder icon where the word has no room (ReceivedRow).
    static let open = String(localized: "Open")
    /// Open for VoiceOver, which reads it after Preview, for the word and for the icon.
    static let openSpoken = String(localized: "Open the folder")
    static let cancelReceivingSpoken = String(localized: "Cancel receiving")
    static let cancelPickSpoken = String(localized: "Stop asking for files")

    /// Save to Photos, for the kept files that are photos or videos: "Save to Photos", "Save 3 to Photos".
    static func saveToPhotos(count: Int) -> String { count == 1 ? String(localized: "Save to Photos") : String(localized: "Save \(count) to Photos") }

    /// The notice's buttons once files from the Mac are kept: Preview and Open while any of them is still where it was
    /// saved (Save Photos and Videos to Photos takes them out again, and a person may from Open), else neither, since
    /// Preview would show nothing and Open a folder without them; and Save to Photos until it was used.
    struct ReceivedButtons: Equatable {
        /// The file Preview opens first: the first one still there.
        var preview: String?
        var open = false
        /// How many Save to Photos takes; 0: no such button.
        var photos = 0
    }

    static func receivedButtons(_ i: IncomingFiles, photosAnswered: Bool) -> ReceivedButtons {
        guard i.folder != nil, let first = i.here.first else { return ReceivedButtons() }
        return ReceivedButtons(preview: first, open: true, photos: photosAnswered ? 0 : i.photos.count)
    }

    /// How the buttons stand. Preview and Open always share a row; no word is cut or made smaller.
    struct ReceivedRow: Hashable {
        /// Open is the folder icon, not its word.
        var icon: Bool
        /// Save to Photos has a row of its own, under them.
        var photosBelow: Bool
    }

    /// The rows to try, in order: the first that fits shows (FileChip). Noah, 2026-12-27: "if the word open doesn't fit, you
    /// can use a files icon". So the icon comes before Save to Photos leaves the row, and with that gone the word is tried again.
    static func receivedRows(_ b: ReceivedButtons) -> [ReceivedRow] {
        (b.photos > 0 ? [false, true] : [false]).flatMap { below in
            [ReceivedRow(icon: false, photosBelow: below), ReceivedRow(icon: true, photosBelow: below)]
        }
    }

    /// What became of Save to Photos, on the chip.
    enum PhotosResult: Equatable {
        case saved(Int)
        /// Add-only access refused (or restricted).
        case denied
        /// Photos refused the file (a format it does not take), named.
        case failed(String)
    }

    static func photosLine(_ r: PhotosResult) -> String {
        switch r {
        case .saved(let n): return n == 1 ? String(localized: "Saved to Photos.") : String(localized: "Saved \(n) to Photos.")
        case .denied: return String(localized: "Sill can’t add to Photos. Allow it in Settings › Privacy & Security › Photos.")
        case .failed(let name): return String(localized: "Photos couldn’t take “\(name)”.")
        }
    }

    /// Which transfer the chip shows when both directions have one: a question from the Mac first (it waits for
    /// the person), then one going to the Mac, then one coming from it, then whichever ended last.
    enum Chip: Equatable { case none, outgoing, incoming }

    static func chip(out: OutgoingFiles?, incoming: IncomingFiles?) -> Chip {
        if let i = incoming, i.phase == .asking || i.phase == .picking { return .incoming }
        if let o = out, !o.isOver { return .outgoing }
        if let i = incoming, !i.isOver { return .incoming }
        let shownIn = incoming.flatMap { incomingEndShown($0) ? $0 : nil }
        switch (out, shownIn) {
        case (let o?, let i?): return i.since > o.since ? .incoming : .outgoing
        case (.some, nil): return .outgoing
        case (nil, .some): return .incoming
        case (nil, nil): return .none
        }
    }

    /// Whether the session's own moves wait: while a transfer either way runs, since it belongs to the
    /// connection it began on (docs/files-plan.md §8.5).
    static func movesWait(out: OutgoingFiles?, incoming: IncomingFiles?) -> Bool {
        OutgoingFiles.holdsMoves(out) || IncomingFiles.holdsMoves(incoming)
    }
}

/// A transfer from the Mac to this device as the chip and the rows show it (DeviceFiles publishes it at each
/// change). Pure, so the words above are checked with it.
struct IncomingFiles: Equatable {
    enum Phase: Equatable {
        /// This device's Get Files asked the Mac, whose Open panel is up: its answer (files, or nothing chosen)
        /// is awaited.
        case picking
        /// Offered by the Mac's person, not asked for here, and Ask Before Receiving Files is on: Accept or
        /// Decline (the Mac's minute runs).
        case asking
        case receiving
        /// Every file kept, by its name as kept, in order.
        case done([String])
        /// Stopped, by this device or the Mac (`byPeer`), with its reason, and the file it was about.
        case stopped(reason: String, message: String?, byPeer: Bool, name: String?)
    }

    /// A number for this transfer, new at each offer the device takes up (from 1).
    let serial: Int
    var phase: Phase
    /// The offer's names, cleaned as they will be kept (FileNames), in order.
    let names: [String]
    let total: UInt64
    /// What has been written here.
    var written: UInt64
    /// When the phase last changed (systemUptime).
    var since: Double
    /// The files answer this device's own Get Files.
    let asked: Bool
    /// Where kept files go: Documents › From ‹Mac› (SillDocuments), for Preview, Open and Save to Photos.
    var folder: URL?
    /// `picking`: the Mac said its Open panel is in the picture this device shows (`FileTransfer.inPicture`); else it is on
    /// the Mac's own screen, or an older Mac said nothing.
    var inPicture = false
    /// Kept files that are no longer where they were saved, as `look` last found.
    var gone: Set<String> = []

    /// The kept files still where they were saved, in order.
    var here: [String] {
        if case .done(let kept) = phase { return kept.filter { !gone.contains($0) } }
        return []
    }

    /// Looks which kept files are still in their folder. Asked once they are kept, after Save to Photos and after Preview or
    /// Open closes, never as the chip draws.
    mutating func look(exists: (URL) -> Bool) {
        guard let folder, case .done(let kept) = phase else { return }
        gone = Set(kept.filter { !exists(folder.appendingPathComponent($0)) })
    }

    var isOver: Bool {
        switch phase {
        case .done, .stopped: return true
        case .picking, .asking, .receiving: return false
        }
    }

    /// The share written so far, 0 to 1 (1 once done).
    var fraction: Double {
        if case .done = phase { return 1 }
        return total == 0 ? 0 : min(1, Double(written) / Double(total))
    }

    /// The kept files that are photos or videos (Save to Photos), still where they were saved.
    var photos: [String] { here.filter(DeviceFilesCopy.isPhotoOrVideo) }

    /// Whether the session's own moves wait for it: while it runs (asked about, or coming).
    static func holdsMoves(_ i: IncomingFiles?) -> Bool { i.map { !$0.isOver } ?? false }
}

/// This device's outgoing transfer as the chip and the rows show it (DeviceFiles publishes it at each
/// change). Pure, so the words below are checked with it.
struct OutgoingFiles: Equatable {
    enum Phase: Equatable {
        /// Reading the files' sizes (an iCloud file downloads first).
        case preparing
        /// Offered: waiting for the Mac's answer.
        case offering
        case sending
        /// Every byte went: waiting for the Mac's word that it kept them.
        case finishing
        /// The Mac kept every file: its `done` (where, in its words).
        case done(FileTransfer)
        /// Stopped, by this device or the Mac (`byPeer`), with its reason (a string: one from the Mac
        /// this build may not know, shown by `message`), and the file it was about, if one.
        case stopped(reason: String, message: String?, byPeer: Bool, name: String?)
    }

    /// A number for this transfer, new at each `send` (from 1); `localSerial` for what the client shows before
    /// DeviceFiles has the files (the Photos picker's items loading, or what could not be had of them).
    let serial: Int
    static let localSerial = 0
    var phase: Phase
    /// The files' names as sent, in order.
    let names: [String]
    var total: UInt64
    /// What the Mac has written (its acknowledgements).
    var acked: UInt64
    /// When the phase last changed (systemUptime).
    var since: Double

    var isOver: Bool {
        switch phase {
        case .done, .stopped: return true
        case .preparing, .offering, .sending, .finishing: return false
        }
    }

    /// The share written so far, 0 to 1 (1 for a transfer of no bytes once done).
    var fraction: Double {
        if case .done = phase { return 1 }
        return total == 0 ? 0 : min(1, Double(acked) / Double(total))
    }

    /// Whether the session's own moves wait (from Direct Wireless to the network, up to the cable, home from
    /// away; docs/files-plan.md §8.5): while a transfer runs, since it belongs to the connection it was
    /// offered on and a move would end it. A move off a path that is gone never waits.
    static func holdsMoves(_ out: OutgoingFiles?) -> Bool { out.map { !$0.isOver } ?? false }
}
