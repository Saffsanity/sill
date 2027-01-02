import Foundation

// The rules of files and photos between a device and the Mac, both ends (docs/files-plan.md §6): who may
// offer and when, how each end answers (FilePolicy), what a name from the other end becomes (FileNames), how
// much of a file may be on its way at once so the picture and the person's input come first (FileFlow),
// each transfer's ledger at its sender and at its receiver (FileSender, FileReceiver: the plan's
// FileTransferState, §6.4), and the words both ends show (FilesCopy). Pure (Foundation only): the Mac's FileHub and FileStore and the device's
// DeviceFiles do only what reads, writes and sends; Tests/checks/files checks this file with StreamProtocol.

public enum FilePolicy {
    /// `WindowList.files` from a host that takes files from a paired device.
    public static let takes = 1
    /// `WindowList.files` from a host that also gives files to one (the Open panel, the menu).
    public static let gives = 2
    /// `Hello.files` from a device that takes files from the Mac.
    public static let deviceTakes = 1
    /// The most files one transfer carries. Folders are not offered in this version.
    public static let maxFiles = 500
    /// The most bytes one transfer carries (100 GB, as Finder counts them).
    public static let maxBytes: UInt64 = 100_000_000_000
    /// What a transfer leaves free on the Mac's volume (2 GB): one that would leave less is refused.
    public static let keepFree: UInt64 = 2_000_000_000
    /// Offers a second from one connection; more are refused `rate`. A cancel never counts.
    public static let offerRate = 2
    /// Incoming transfers running on the Mac at once, from every device.
    public static let macTransfers = 4
    /// How long a sender waits for its offer's answer (the receiver's person deciding, at most).
    public static let answerWait = 60.0
    /// How long a transfer may go without progress before its sender (or receiver) stops it `stalled`.
    public static let stallLimit = 30.0
    /// How long the Mac's Open panel waits for a pick.
    public static let panelLimit = 180.0
    /// How soon after a device's own pick closed it may ask again.
    public static let pickSpacing = 5.0

    // MARK: An offer, as a receiver reads it

    /// An offer as a receiver judges it: its transfer, its files in order, their total (saturating, so a
    /// hostile size never wraps) and, from a device, where it let go.
    public struct Offer: Equatable, Sendable {
        public let transfer: UInt32
        public let files: [FileTransfer.File]
        public let total: UInt64
        public let drop: FileTransfer.Point?
        public let asked: Bool
    }

    /// A kind 49 `offer` as this build takes it: nil when it has no transfer, no files, or one id twice (a
    /// receiver refuses it `damaged` when it names a transfer, and drops it otherwise). A drop point that is
    /// not a number is dropped (saved, never dropped). Its count and total are judged by `answer`.
    public static func offer(_ t: FileTransfer) -> Offer? {
        guard t.knownOp == .offer, let transfer = t.transfer, let files = t.files, !files.isEmpty,
              Set(files.map(\.id)).count == files.count else { return nil }
        var total: UInt64 = 0
        for f in files {
            let (sum, over) = total.addingReportingOverflow(f.size)
            total = over ? .max : sum
        }
        let drop = t.drop.flatMap { $0.x.isFinite && $0.y.isFinite ? $0 : nil }
        return Offer(transfer: transfer, files: files, total: total, drop: drop, asked: t.asked == true)
    }

    // MARK: The device offers

    /// What the device's Files rows say (docs/files-plan.md §9): hidden (nothing to show: a Mac that says
    /// nothing of files and no version, the CLI; or a locked Mac, whose header says why), `older` (update
    /// Sill on the Mac), `off` (its switch), `notPaired`, `busy` (a transfer of this device's runs), or
    /// `yes`.
    public enum Offering: Equatable, Sendable {
        case hidden, older, off, notPaired, busy, yes
    }

    /// `hostFiles`: the last window list's `files`; `hostVersion`: its `hostVersion`; `locked`: its
    /// `locked`; `sessionPaired`: the last kind 16's (nil before one came); `sending`: an outgoing transfer
    /// of this session runs.
    public static func deviceOffers(connected: Bool, hostFiles: Int?, hostVersion: String?, locked: Bool,
                                    sessionPaired: Bool?, sending: Bool) -> Offering {
        guard connected, !locked else { return .hidden }
        guard let files = hostFiles else { return hostVersion == nil ? .hidden : .older }
        guard files >= takes else { return .off }
        guard sessionPaired == true else { return .notPaired }
        return sending ? .busy : .yes
    }

    /// What the device's Get Files from ‹Mac›… row says (docs/files-plan.md §9): hidden unless the Mac gives
    /// files (`files` at `gives` or more: a Mac that only takes them, its switch off, an older Mac, the CLI and a
    /// locked Mac show no such row), `notPaired`, `busy` while a transfer from the Mac to this device runs or is
    /// asked about, or `yes`. The same reading shows the receiving switches (Ask Before Receiving Files, Save
    /// Photos and Videos to Photos), which matter only where a Mac gives files.
    public static func deviceGets(connected: Bool, hostFiles: Int?, locked: Bool, sessionPaired: Bool?,
                                  receiving: Bool) -> Offering {
        guard connected, !locked, let files = hostFiles, files >= gives else { return .hidden }
        guard sessionPaired == true else { return .notPaired }
        return receiving ? .busy : .yes
    }

    /// Whether the Mac's offer answers this device's own pick, so it is taken without asking: it says
    /// `asked`, it names the transfer the device's `pick` chose, and it came within the Open panel's time
    /// (`panelLimit`, and `pickSlack` for the crossing) of that pick. Any other offer that says `asked` is asked
    /// about like the Mac's unasked ones: a Mac's word alone never skips the device's question.
    public static func askedFor(_ offer: Offer, pick: UInt32?, pickedAt: Double?, now: Double) -> Bool {
        guard offer.asked, let pick, offer.transfer == pick, let at = pickedAt else { return false }
        return now - at <= panelLimit + pickSlack
    }

    /// What a pick's answer may take beyond the panel's own time: the crossing and the reading of sizes.
    public static let pickSlack = 30.0

    // MARK: The Mac answers a device's offer

    /// The Mac's answer to a device's offer, first failing wins: Share files with devices off; the session's
    /// key not on the trust list now; the Mac locked or off console, at the reading the offer arrived at or
    /// at the reading now (`locked`, LockPolicy's judgement); past the rate (`rateAdmits` false, from
    /// `admits`); another transfer from this device running, or `macTransfers` on the Mac; more than
    /// `maxFiles` files; more than `maxBytes`; less free space than the total and `keepFree` (`freeSpace`,
    /// read only when everything else passed; nil when it cannot be read, which refuses nothing: the
    /// write's own failure says so). Nil: accept. A name is never a reason: it is cleaned (FileNames).
    public static func answer(_ offer: Offer, shareFiles: Bool, paired: Bool, locked: Bool, rateAdmits: Bool,
                              runningFromDevice: Int, runningOnMac: Int, freeSpace: () -> UInt64?) -> FileReason? {
        guard shareFiles else { return .off }
        guard paired else { return .notPaired }
        guard !locked else { return .locked }
        guard rateAdmits else { return .rate }
        guard runningFromDevice == 0, runningOnMac < macTransfers else { return .busy }
        guard offer.files.count <= maxFiles else { return .tooMany }
        guard offer.total <= maxBytes else { return .tooBig }
        if let free = freeSpace() {
            let (need, over) = offer.total.addingReportingOverflow(keepFree)
            if over || free < need { return .noRoom }
        }
        return nil
    }

    /// The rate of a connection's offers at `now`, after `arrivals` (the times of its earlier offers the
    /// rate took in the last second, whatever `answer` then said of them; never a cancel, which is not
    /// counted at all): whether this one is within `offerRate` a second, and the arrivals to keep (at most
    /// `offerRate`, so a flood costs nothing more).
    public static func admits(arrivals: [Double], now: Double) -> (taken: Bool, kept: [Double]) {
        let recent = arrivals.filter { now - $0 < 1 }
        guard recent.count < offerRate else { return (false, recent) }
        return (true, recent + [now])
    }

    // MARK: The device answers the Mac's offer

    public enum DeviceAnswer: Equatable, Sendable {
        case accept
        /// Wait for the person: Accept, or Decline (`declined`).
        case ask
        case refuse(FileReason)
    }

    /// Another incoming transfer running: `busy`; over `maxFiles` or `maxBytes`: `tooMany`, `tooBig`; files
    /// this device asked for (`askedFor`, the device's own judgement of the offer's `asked`): accept; Ask Before
    /// Receiving Files on: ask; else accept.
    public static func deviceAnswers(_ offer: Offer, receiving: Bool, askBefore: Bool, askedFor: Bool) -> DeviceAnswer {
        if receiving { return .refuse(.busy) }
        if offer.files.count > maxFiles { return .refuse(.tooMany) }
        if offer.total > maxBytes { return .refuse(.tooBig) }
        if askedFor { return .accept }
        return askBefore ? .ask : .accept
    }

    // MARK: The Mac offers to a device

    /// Whether the Mac may offer files to a device, nil when it may: its hello said it takes files; the
    /// session is paired; the Mac unlocked; Share files with devices on; no other outgoing transfer to it.
    public static func macOffers(helloFiles: Int?, paired: Bool, locked: Bool, shareFiles: Bool,
                                 sendingToDevice: Bool) -> FileReason? {
        guard shareFiles else { return .off }
        guard (helloFiles ?? 0) >= deviceTakes else { return .off }
        guard paired else { return .notPaired }
        guard !locked else { return .locked }
        return sendingToDevice ? .busy : nil
    }

    /// Whether the Mac shows its Open panel for a device's pick, nil when it does: as `macOffers`, and no
    /// panel already up for any device, and none of this device's closed within `pickSpacing`.
    public static func takesPick(helloFiles: Int?, paired: Bool, locked: Bool, shareFiles: Bool, sendingToDevice: Bool,
                                 panelUp: Bool, lastClosed: Double?, now: Double) -> FileReason? {
        if let why = macOffers(helloFiles: helloFiles, paired: paired, locked: locked, shareFiles: shareFiles,
                               sendingToDevice: sendingToDevice) { return why }
        if panelUp { return .busy }
        if let closed = lastClosed, now - closed < pickSpacing { return .rate }
        return nil
    }

    // MARK: Formatting saved paths for pasting into agents or shells

    private static let shellMetacharacters = Set(" \t\r\n'\"\\$&;|*?()[]{}<>!#~`^=".unicodeScalars)

    /// Formats one or more saved POSIX paths on the Mac for pasting into an agent prompt or terminal:
    /// plain paths without whitespace or shell metacharacters stay unquoted (`/Users/me/Downloads/Sill/合同.pdf`);
    /// paths containing spaces, newlines, or special characters are POSIX single-quoted scalar-by-scalar
    /// (so `'` followed by a combining mark such as `U+0301` is still escaped byte-for-byte); NUL-bearing or
    /// non-absolute paths are rejected; multiple paths join with spaces.
    public static func shellFormatPaths(_ rawPaths: [String]) -> String? {
        var formatted: [String] = []
        for path in rawPaths {
            guard !path.isEmpty, path.hasPrefix("/"), !path.unicodeScalars.contains(where: { $0.value == 0 }) else {
                return nil
            }
            let needsQuotes = path.unicodeScalars.contains { shellMetacharacters.contains($0) }
            if needsQuotes {
                var out = String.UnicodeScalarView()
                out.append("'")
                for scalar in path.unicodeScalars {
                    if scalar == "'" {
                        out.append(contentsOf: "'\\''".unicodeScalars)
                    } else {
                        out.append(scalar)
                    }
                }
                out.append("'")
                formatted.append(String(out))
            } else {
                formatted.append(path)
            }
        }
        return formatted.isEmpty ? nil : formatted.joined(separator: " ")
    }
}

// MARK: - Names

/// A file's name from the other end (docs/files-plan.md §6.2): one path component, never hidden, never
/// empty, at most `maxBytes` of UTF-8 with its extension whole, so a number to keep it unique and the
/// volume's 255 bytes always fit. Logs never carry one (FilesCopy).
public enum FileNames {
    /// The most UTF-8 bytes a cleaned name keeps.
    public static let maxBytes = 200
    /// An extension kept whole when a name is cut is at most this many UTF-8 bytes.
    public static let maxExtensionBytes = 16
    /// What an empty name becomes, and what goes in front of a name that starts with a dot.
    public static let fallback = "File"
    /// How many numbers `unique` tries.
    public static let uniqueTries = 9_999

    /// `/`, `:` and NUL become `-`; every other control character (C0, DEL, C1), every format character
    /// (the bidi controls U+202A–U+202E, U+2066–U+2069, U+200E, U+200F and U+061C, the zero-width U+200B–
    /// U+200D and U+FEFF, and the rest of Unicode's invisible Cf) and every line and paragraph separator
    /// removed; NFC; white space trimmed at both ends and dots at the end; a name whose first byte is a dot
    /// gets `fallback` in front (never a hidden file); empty becomes `fallback`; cut to `maxBytes` on a
    /// character boundary, the extension (≤ `maxExtensionBytes`) kept whole. Idempotent.
    public static func clean(_ name: String) -> String {
        var scalars = String.UnicodeScalarView()
        for s in name.unicodeScalars {
            if s.value == 0 || s == "/" || s == ":" { scalars.append("-"); continue }
            switch s.properties.generalCategory {
            case .control, .format, .lineSeparator, .paragraphSeparator: continue
            default: scalars.append(s)
            }
        }
        var out = trimmed(String(scalars).precomposedStringWithCanonicalMapping)
        if out.utf8.first == UInt8(ascii: ".") { out = fallback + out }
        if out.isEmpty { out = fallback }
        out = cut(out)
        return out.isEmpty ? fallback : out
    }

    /// White space at both ends and dots at the end, by scalars, until neither is left.
    static func trimmed(_ s: String) -> String {
        var scalars = Array(s.unicodeScalars)
        while let first = scalars.first, first.properties.isWhitespace { scalars.removeFirst() }
        while let last = scalars.last, last.properties.isWhitespace || last == "." { scalars.removeLast() }
        var view = String.UnicodeScalarView()
        view.append(contentsOf: scalars)
        return String(view)
    }

    /// `name`'s extension: what follows its last dot, when that dot is not its first scalar and the
    /// extension is 1 to `maxExtensionBytes` UTF-8 bytes.
    static func split(_ name: String) -> (base: String, ext: String?) {
        let scalars = Array(name.unicodeScalars)
        guard let dot = scalars.lastIndex(of: "."), dot > 0, dot < scalars.count - 1 else { return (name, nil) }
        var base = String.UnicodeScalarView(), ext = String.UnicodeScalarView()
        base.append(contentsOf: scalars[..<dot]); ext.append(contentsOf: scalars[(dot + 1)...])
        let e = String(ext)
        guard e.utf8.count <= maxExtensionBytes else { return (name, nil) }
        return (String(base), e)
    }

    /// At most `maxBytes`, by whole characters, the extension kept; what the cut leaves at the end is
    /// trimmed again.
    static func cut(_ name: String) -> String {
        guard name.utf8.count > maxBytes else { return name }
        let (base, ext) = split(name)
        let budget = ext.map { maxBytes - $0.utf8.count - 1 } ?? maxBytes
        var kept = "", used = 0
        for c in base {
            let n = String(c).utf8.count
            if used + n > budget { break }
            kept.append(c); used += n
        }
        // A first character larger than the budget leaves nothing: never ".ext" (a hidden file).
        if kept.isEmpty, ext != nil { kept = fallback }
        return trimmed(ext.map { kept + "." + $0 } ?? kept)
    }

    /// `name`, or "name 2.ext", "name 3.ext"… whichever `taken` says is free (the folder's own answer: a
    /// volume that ignores case counts "A.pdf" as "a.pdf"). Nil after `uniqueTries`. The move into place
    /// is exclusive anyway, so a name taken in between is never overwritten.
    public static func unique(_ name: String, taken: (String) -> Bool) -> String? {
        if !taken(name) { return name }
        let (base, ext) = split(name)
        for n in 2...(uniqueTries + 1) {
            let candidate = ext.map { "\(base) \(n).\($0)" } ?? "\(name) \(n)"
            if !taken(candidate) { return candidate }
        }
        return nil
    }
}

// MARK: - The window

/// How much of a file may be on its way at once (docs/files-plan.md §6.3): a sender keeps at most a window
/// of bytes beyond the receiver's last acknowledgement, so a tap waits behind at most that much, and the
/// picture never waits behind a file's backlog.
public enum FileFlow {
    /// The most a sender puts in one part.
    public static let chunkBytes = 64 * 1024
    /// At home while the person does nothing: about 100 MB/s at 5 ms round trips.
    public static let homeIdle = 512 * 1024
    /// At home while the person uses the stream, or away while they do nothing.
    public static let shared = 128 * 1024
    /// Away while the person uses the stream, or while the link is behind or stalled: 6.5 Mbit/s at 80 ms.
    public static let tight = 64 * 1024
    /// Input from this device this recently counts as the person using the stream.
    public static let activeFor = 1.0
    /// The Mac's sends wait until the connection holds no more than this of what it was handed.
    public static let idleBytes = 64 * 1024

    public static func window(away: Bool, active: Bool, linkBehind: Bool) -> Int {
        if linkBehind || (away && active) { return tight }
        if away || active { return shared }
        return homeIdle
    }

    /// Whether the person used the stream within `activeFor` of `now` (`lastInput`: their last input).
    public static func active(lastInput: Double?, now: Double) -> Bool {
        guard let last = lastInput else { return false }
        return now - last < activeFor
    }

    /// Whether a part of `count` bytes may go, `inFlight` bytes being unacknowledged: within the window,
    /// or the first when nothing is (so a window smaller than a part never stops a transfer).
    public static func maySend(inFlight: UInt64, count: Int, window: Int) -> Bool {
        inFlight == 0 || inFlight + UInt64(max(0, count)) <= UInt64(max(0, window))
    }

    /// The Mac's own sends to a device: only while its connection holds no more than `idleBytes` of what it
    /// was handed (`pendingBytes`), and never while the device waits for a keyframe or one is still on its
    /// way to it, so a frame never queues behind more than one part and a keyframe never waits for one. A
    /// device waits for a keyframe from its connect until the first comes, and nothing streams at all while
    /// no source is picked: so the wait holds files only while the picture moves (`sinceFrame`, the seconds
    /// since the Mac last sent any device a frame, under `keyframeWait`; nil: none since the stream began).
    public static func hostMaySend(pendingBytes: Int, needsKeyframe: Bool, keyframesInFlight: Int, sinceFrame: Double?) -> Bool {
        guard pendingBytes <= idleBytes, keyframesInFlight == 0 else { return false }
        guard needsKeyframe, let since = sinceFrame else { return true }
        return since >= keyframeWait
    }

    /// How long without a frame to any device before a device's wait for a keyframe no longer holds the Mac's
    /// files: a moving picture sends frames many times a second, and an asked keyframe comes within 50 ms
    /// even of a window that shows still (HEVCEncoder.requestKeyframe).
    public static let keyframeWait = 1.0
}

// MARK: - The ledger: a transfer at its receiver

/// One transfer as its receiver keeps it (docs/files-plan.md §6.4): the offer's files, cleaned, what has
/// been written of the one on its way, which are kept, and what to do next. Pure: driven by events (the
/// answer, a part, an end, a finish, a cancel, a stop, the clock), it returns what its owner does, in
/// order. The owner performs `write` and `finish` and, when either fails, skips the actions after it and
/// calls `stop` (cantSave or noRoom). Parts come in order, file after file; anything else ends the
/// transfer `damaged`. Nothing is written before the transfer is accepted, or after it ends.
public struct FileReceiver: Equatable, Sendable {
    public enum Phase: Equatable, Sendable {
        /// Offered, not answered yet (a device's person deciding; the Mac answers at once).
        case asking
        case receiving
        case done
        /// Stopped, by either end, with its reason (one this build may not know, from the other end).
        case cancelled(String)
    }

    public struct Entry: Equatable, Sendable {
        public let id: UInt32
        /// FileNames.clean of the offer's name.
        public let name: String
        public let size: UInt64
        public fileprivate(set) var written: UInt64 = 0
        /// Its name as kept, once kept.
        public fileprivate(set) var kept: String?
    }

    public enum Action: Equatable, Sendable {
        /// This kind 49 to the sender.
        case send(FileTransfer)
        /// Make this file's staging file, new and empty.
        case open(UInt32)
        /// Write the part's bytes at `offset` of this file's staging file.
        case write(UInt32, offset: UInt64, count: Int)
        /// It is whole: check its size and its SHA-256 against `sha256`, mark it, move it into place under
        /// a free name, and report with `finished`.
        case finish(UInt32, sha256: String)
        /// Delete every staging file of this transfer; what was kept stays.
        case deletePartials
        /// Every file kept, by its name as kept: tell the person.
        case completed([String])
        /// Stopped: tell the person why (`byPeer`: the other end said so).
        case stopped(String, byPeer: Bool)
    }

    /// What became of a file `finish` checked.
    public enum Finish: Equatable, Sendable {
        case kept(String)
        /// Its size or its SHA-256 is not the sender's.
        case damaged
        /// It could not be marked or moved into place (`cantSave`), or the volume is full (`noRoom`).
        case failed(FileReason)
    }

    public let transfer: UInt32
    /// Where kept files are, in the receiver's words (`FileTransfer.place`).
    public let place: String
    /// Absolute POSIX path of the destination folder on the Mac, when reported (`FileTransfer.folder`).
    public let folderPath: String?
    public private(set) var files: [Entry]
    public private(set) var phase: Phase = .asking
    /// The file on its way (an index of `files`).
    public private(set) var current = 0
    /// The time of the offer, the answer, or the last part, end or finish.
    public private(set) var lastProgress: Double

    public init(offer: FilePolicy.Offer, place: String, folderPath: String? = nil, now: Double) {
        transfer = offer.transfer
        self.place = place
        self.folderPath = folderPath
        files = offer.files.map { Entry(id: $0.id, name: FileNames.clean($0.name), size: $0.size) }
        lastProgress = now
    }

    public var isOver: Bool {
        switch phase {
        case .done, .cancelled: return true
        case .asking, .receiving: return false
        }
    }

    /// Whether this transfer's parts are being taken (a part for another phase is dropped by its owner).
    public var takesParts: Bool { phase == .receiving }
    /// The names of the files kept so far, in order.
    public var keptNames: [String] { files.compactMap(\.kept) }
    /// What has been written in all, kept files included.
    public var bytesWritten: UInt64 { files.reduce(0) { $0 + $1.written } }
    public var totalBytes: UInt64 { files.reduce(0) { $0 &+ $1.size } }

    public mutating func accept(now: Double) -> [Action] {
        guard phase == .asking else { return [] }
        phase = .receiving
        lastProgress = now
        return [.send(.accepted(transfer: transfer)), .open(files[0].id)]
    }

    public mutating func decline(_ reason: FileReason) -> [Action] {
        guard phase == .asking else { return [] }
        phase = .cancelled(reason.rawValue)
        return [.send(.refused(transfer: transfer, reason: reason)), .stopped(reason.rawValue, byPeer: false)]
    }

    /// A kind 34 for this transfer: the next bytes of the file on its way, or the end of the transfer.
    public mutating func part(id: UInt32, total: UInt64, offset: UInt64, count: Int, now: Double) -> [Action] {
        guard phase == .receiving else { return [] }
        let f = files[current]
        guard id == f.id, total == f.size, offset == f.written, count > 0, count <= FileChunk.maxBytes,
              UInt64(count) <= f.size - f.written else { return stop(.damaged, tellPeer: true) }
        files[current].written += UInt64(count)
        lastProgress = now
        return [.write(id, offset: offset, count: count),
                .send(.ack(transfer: transfer, file: id, offset: offset + UInt64(count)))]
    }

    /// The sender's end of the file on its way: it must be whole, and its SHA-256 well formed.
    public mutating func end(file: UInt32?, sha256: String?, now: Double) -> [Action] {
        guard phase == .receiving else { return [] }
        let f = files[current]
        guard file == f.id, f.written == f.size, let sha = sha256, Base64URL.decode(sha)?.count == 32
        else { return stop(.damaged, tellPeer: true) }
        lastProgress = now
        return [.finish(f.id, sha256: sha)]
    }

    /// What `finish` found for the file on its way: kept, the next one opened or, after the last, `done`.
    public mutating func finished(_ file: UInt32, _ result: Finish, now: Double) -> [Action] {
        guard phase == .receiving, files[current].id == file else { return [] }
        switch result {
        case .damaged: return stop(.damaged, tellPeer: true)
        case .failed(let reason): return stop(reason, tellPeer: true)
        case .kept(let name):
            files[current].kept = name
            current += 1
            lastProgress = now
            if current < files.count { return [.open(files[current].id)] }
            phase = .done
            let names = keptNames
            return [.send(.done(transfer: transfer, kept: names, place: place, folder: folderPath)), .completed(names)]
        }
    }

    /// The sender's cancel.
    public mutating func peerCancelled(_ reason: String?) -> [Action] {
        guard !isOver else { return [] }
        let why = reason ?? FileReason.lost.rawValue
        phase = .cancelled(why)
        return [.deletePartials, .stopped(why, byPeer: true)]
    }

    /// This end stops it: a lock, a cut-off, a write that failed, the Mac's switch, a quit, the connection
    /// gone (`tellPeer` false then), the person's Cancel.
    public mutating func stop(_ reason: FileReason, tellPeer: Bool) -> [Action] {
        guard !isOver else { return [] }
        phase = .cancelled(reason.rawValue)
        var out: [Action] = [.deletePartials]
        if tellPeer { out.append(.send(.cancel(transfer: transfer, reason: reason))) }
        out.append(.stopped(reason.rawValue, byPeer: false))
        return out
    }

    /// The clock: no answer within `answerWait` (`noAnswer`), no progress within `stallLimit` (`stalled`).
    public mutating func tick(now: Double) -> [Action] {
        switch phase {
        case .asking where now - lastProgress >= FilePolicy.answerWait: return stop(.noAnswer, tellPeer: true)
        case .receiving where now - lastProgress >= FilePolicy.stallLimit: return stop(.stalled, tellPeer: true)
        default: return []
        }
    }
}

// MARK: - The ledger: a transfer at its sender

/// One transfer as its sender keeps it (docs/files-plan.md §6.4): the files by id and size, how much has
/// gone and how much the receiver acknowledged, and what to send next within the window. Pure, as
/// FileReceiver: its owner sends the offer, then asks `next` for a part or an end whenever the window may
/// have room (an answer, an ack, its own send done), reads and sends what it says, and passes on the
/// receiver's messages and the clock.
public struct FileSender: Equatable, Sendable {
    public enum Phase: Equatable, Sendable {
        case offering
        case sending
        /// Every part and end sent: waiting for the receiver's `done`.
        case finishing
        case done
        case cancelled(String)
    }

    public struct Entry: Equatable, Sendable {
        public let id: UInt32
        public let size: UInt64

        public init(id: UInt32, size: UInt64) { self.id = id; self.size = size }
    }

    public enum Action: Equatable, Sendable {
        /// This kind 49 to the receiver.
        case send(FileTransfer)
        /// Read these bytes of this file and send them as one kind 34.
        case sendPart(UInt32, offset: UInt64, count: Int)
        /// All of this file went: send its `end` with the SHA-256 of what was read.
        case sendEnd(UInt32)
        /// The receiver kept every file: its `done`.
        case completed(FileTransfer)
        case stopped(String, byPeer: Bool)
    }

    public let transfer: UInt32
    public let files: [Entry]
    public private(set) var phase: Phase = .offering
    /// The file whose parts go now.
    public private(set) var current = 0
    public private(set) var sentInFile: UInt64 = 0
    public private(set) var sentTotal: UInt64 = 0
    public private(set) var ackedTotal: UInt64 = 0
    public private(set) var offeredAt: Double
    public private(set) var lastProgress: Double
    /// Each file's first byte in the whole transfer.
    private let starts: [UInt64]

    public init(transfer: UInt32, files: [Entry], now: Double) {
        self.transfer = transfer
        self.files = files
        var s: [UInt64] = [], at: UInt64 = 0
        for f in files { s.append(at); at = at &+ f.size }
        starts = s
        offeredAt = now
        lastProgress = now
    }

    public var isOver: Bool {
        switch phase {
        case .done, .cancelled: return true
        case .offering, .sending, .finishing: return false
        }
    }

    public var totalBytes: UInt64 { files.reduce(0) { $0 &+ $1.size } }
    /// Sent and not acknowledged.
    public var inFlight: UInt64 { sentTotal - ackedTotal }

    /// The receiver's answer: accepted, the sending starts (ask `next`); refused, stopped with its reason.
    public mutating func answered(_ t: FileTransfer, now: Double) -> [Action] {
        guard phase == .offering else { return [] }
        if t.accept == true {
            phase = files.isEmpty ? .finishing : .sending
            lastProgress = now
            return []
        }
        let why = t.reason ?? FileReason.declined.rawValue
        phase = .cancelled(why)
        return [.stopped(why, byPeer: true)]
    }

    /// The next part within `window`, or the end of a file all of whose bytes went (a file of no bytes has
    /// only its end); nil when the window is full or nothing is left to send.
    public mutating func next(window: Int, chunk: Int = FileFlow.chunkBytes) -> Action? {
        guard phase == .sending, current < files.count else { return nil }
        let f = files[current]
        if sentInFile < f.size {
            let count = Int(min(UInt64(max(1, chunk)), f.size - sentInFile))
            guard FileFlow.maySend(inFlight: inFlight, count: count, window: window) else { return nil }
            let part = Action.sendPart(f.id, offset: sentInFile, count: count)
            sentInFile += UInt64(count)
            sentTotal += UInt64(count)
            return part
        }
        current += 1
        sentInFile = 0
        if current == files.count { phase = .finishing }
        return .sendEnd(f.id)
    }

    /// The receiver has written everything of `file` before `offset`. An ack of a file not sent yet, past
    /// what was sent, or going back ends the transfer `damaged`.
    public mutating func acked(file: UInt32?, offset: UInt64?, now: Double) -> [Action] {
        guard phase == .sending || phase == .finishing else { return [] }
        guard let file, let offset, let k = files.firstIndex(where: { $0.id == file }), offset <= files[k].size
        else { return stop(.damaged, tellPeer: true) }
        let at = starts[k] + offset
        guard at >= ackedTotal, at <= sentTotal else { return stop(.damaged, tellPeer: true) }
        ackedTotal = at
        lastProgress = now
        return []
    }

    /// The receiver's `done`: only once every end went and every byte was acknowledged, naming every file.
    public mutating func done(_ t: FileTransfer) -> [Action] {
        guard !isOver else { return [] }
        guard phase == .finishing, ackedTotal == sentTotal, sentTotal == totalBytes, t.kept?.count == files.count
        else { return stop(.damaged, tellPeer: true) }
        phase = .done
        return [.completed(t)]
    }

    public mutating func peerCancelled(_ reason: String?) -> [Action] {
        guard !isOver else { return [] }
        let why = reason ?? FileReason.lost.rawValue
        phase = .cancelled(why)
        return [.stopped(why, byPeer: true)]
    }

    public mutating func stop(_ reason: FileReason, tellPeer: Bool) -> [Action] {
        guard !isOver else { return [] }
        phase = .cancelled(reason.rawValue)
        var out: [Action] = []
        if tellPeer { out.append(.send(.cancel(transfer: transfer, reason: reason))) }
        out.append(.stopped(reason.rawValue, byPeer: false))
        return out
    }

    /// The clock: no answer within `answerWait` (`noAnswer`), no acknowledgement within `stallLimit`
    /// (`stalled`).
    public mutating func tick(now: Double) -> [Action] {
        switch phase {
        case .offering where now - offeredAt >= FilePolicy.answerWait: return stop(.noAnswer, tellPeer: true)
        case .sending where now - lastProgress >= FilePolicy.stallLimit,
             .finishing where now - lastProgress >= FilePolicy.stallLimit:
            return stop(.stalled, tellPeer: true)
        default: return []
        }
    }
}

// MARK: - The words

/// The words both ends show for a transfer (docs/files-plan.md §10): the reasons, and the Mac's log lines,
/// which carry counts and sizes and never a name. The device's own rows and chips are in
/// iOSClient/FilesCopy+Device.swift, the Mac's menu and Settings in StatusText and SettingsPanes.
public enum FilesCopy {
    /// Where the Mac keeps files from devices, as its menu, its log and a device say it.
    public static let defaultPlace = String(localized: "Downloads › Sill")

    /// A reason as the person reads it. `mac`, `device`: the names; `name`: the file it is about, if one;
    /// `message`: the other end's own words for a reason this build does not know (cleaned here).
    public static func reasonLine(_ reason: String, mac: String, device: String, name: String? = nil,
                                  message: String? = nil) -> String {
        let file = name.map { "“\($0)”" } ?? String(localized: "The file")
        switch FileReason(rawValue: reason) {
        case .off?: return String(localized: "\(mac) doesn’t take files now.")
        case .notPaired?: return String(localized: "Files go only between paired devices.")
        case .locked?: return String(localized: "\(mac) is locked. Unlock it to send files.")
        case .busy?: return String(localized: "Another transfer with \(mac) is still going. Try again when it’s done.")
        case .tooMany?: return String(localized: "That’s more than \(FilePolicy.maxFiles) files. Send fewer at a time.")
        case .tooBig?: return String(localized: "That’s more than \(FilePolicy.maxBytes / 1_000_000_000) GB. Send less at a time.")
        case .noRoom?: return String(localized: "There isn’t enough room on \(mac) for these files.")
        case .rate?: return String(localized: "Too many at once. Try again in a moment.")
        case .declined?: return String(localized: "\(device) declined the files.")
        case .noAnswer?: return String(localized: "Nobody answered on \(device).")
        case .stalled?: return String(localized: "The transfer stopped moving. Send it again.")
        case .damaged?: return String(localized: "\(file) didn’t arrive whole. Send it again.")
        case .lost?: return String(localized: "The connection to \(mac) ended. Send it again.")
        case .cantSave?: return name.map { String(localized: "\(mac) couldn’t save “\($0)”.") } ?? String(localized: "\(mac) couldn’t save the files.")
        case .cantRead?: return name.map { String(localized: "Sill couldn’t read “\($0)” on this \(device).") } ?? String(localized: "Sill couldn’t read the file on this \(device).")
        case .nothingChosen?: return String(localized: "No files were chosen on \(mac).")
        case .background?: return String(localized: "Sending stopped when Sill left the screen. Send it again.")
        case .cancelled?: return String(localized: "The transfer was stopped.")
        case .dark?: return String(localized: "\(mac)’s screen is dark, so nobody can choose files there now. Send them with Sill’s menu on \(mac) when you’re at it.")
        case .tookTooLong?: return String(localized: "Nobody chose files on \(mac) for \(Int(FilePolicy.panelLimit / 60)) minutes, so it stopped asking.")
        case nil:
            let own = SafeText.label(message ?? "", limit: 200)
            return own.isEmpty ? String(localized: "\(mac) couldn’t take the files.") : own
        }
    }

    /// The words the Mac sends with a reason that a device from before it does not know: that device shows them as they
    /// are, whatever language either is set to, so they go in English (docs/COMPATIBILITY.md), the same as `reasonLine`'s
    /// (Tests/checks/files). Nil for a reason every device knows.
    public static func wireLine(_ reason: FileReason, mac: String) -> String? {
        switch reason {
        case .dark: return "\(mac)’s screen is dark, so nobody can choose files there now. Send them with Sill’s menu on \(mac) when you’re at it."
        case .tookTooLong: return "Nobody chose files on \(mac) for \(Int(FilePolicy.panelLimit / 60)) minutes, so it stopped asking."
        default: return nil
        }
    }

    // MARK: The Mac's log (counts and sizes, never a name or a byte)

    /// "12.3 MB", "512 KB", "1 byte": decimal, as Finder counts.
    public static func size(_ bytes: UInt64) -> String {
        if bytes == 1 { return String(localized: "1 byte") }
        if bytes < 1_000 { return String(localized: "\(bytes) bytes") }
        let units: [(Double, String)] = [(1e12, "TB"), (1e9, "GB"), (1e6, "MB"), (1e3, "KB")]
        let b = Double(bytes)
        for (scale, unit) in units where b >= scale {
            let v = b / scale
            return v < 10 ? String(format: "%.1f", v) + " " + unit : "\(Int(v.rounded())) \(unit)"
        }
        return String(localized: "\(bytes) bytes")
    }

    static func count(_ n: Int) -> String { n == 1 ? String(localized: "1 file") : String(localized: "\(n) files") }

    /// "Files: saved 2 files (12.3 MB) from iPad in Downloads/Sill in 4.1 s."
    public static func savedLine(files: Int, bytes: UInt64, device: String, folder: String, seconds: Double) -> String {
        "Files: saved \(count(files)) (\(size(bytes))) from \(device) in \(folder) in \(String(format: "%.1f", seconds)) s."
    }

    /// "Files: iPad offers 2 files (12.3 MB)."
    public static func offeredLine(files: Int, bytes: UInt64, device: String) -> String {
        "Files: \(device) offers \(count(files)) (\(size(bytes)))."
    }

    /// "Files: the transfer from iPad stopped (the connection ended)." `byPeer`: "iPad cancelled …". `toDevice`:
    /// the Mac's own transfer to it, "Files: the transfer to iPad stopped (…)."
    public static func stoppedLine(_ reason: String, device: String, byPeer: Bool, toDevice: Bool = false) -> String {
        let why = logReason(reason)
        return byPeer ? "Files: \(device) cancelled (\(why))." : "Files: the transfer \(toDevice ? "to" : "from") \(device) stopped (\(why))."
    }

    /// "Files: offering 2 files (12 MB) to iPad."
    public static func offeringLine(files: Int, bytes: UInt64, device: String) -> String {
        "Files: offering \(count(files)) (\(size(bytes))) to \(device)."
    }

    /// "Files: sent 1 file (2.0 MB) to iPad in 0.4 s."
    public static func sentLine(files: Int, bytes: UInt64, device: String, seconds: Double) -> String {
        "Files: sent \(count(files)) (\(size(bytes))) to \(device) in \(String(format: "%.1f", seconds)) s."
    }

    /// "Files: nothing offered to iPad (locked)." The Mac's files not offered: the rules, or the files chosen.
    public static func notOfferedLine(_ reason: String, device: String) -> String {
        "Files: nothing offered to \(device) (\(logReason(reason)))."
    }

    /// "Files: iPad asked for files from this Mac." A device's Get Files, which shows the Open panel.
    public static func pickLine(device: String) -> String { "Files: \(device) asked for files from this Mac." }

    /// "Files: refused 3 offers from devices: not paired (2), locked (1)." (RefusalSummary's line).
    public static func refusedLine(_ counts: [String: Int]) -> String {
        let total = counts.values.reduce(0, +)
        let parts = FileReason.allCases.compactMap { r -> String? in
            guard let n = counts[r.rawValue], n > 0 else { return nil }
            return "\(logReason(r.rawValue)) (\(n))"
        }
        let others = counts.filter { FileReason(rawValue: $0.key) == nil && $0.value > 0 }.map(\.value).reduce(0, +)
        let all = parts + (others > 0 ? ["other (\(others))"] : [])
        return "Files: refused \(total == 1 ? "1 offer" : "\(total) offers") from devices: \(all.joined(separator: ", "))."
    }

    /// A reason in the log's words.
    public static func logReason(_ reason: String) -> String {
        switch FileReason(rawValue: reason) {
        case .off?: return "Share files with devices is off"
        case .notPaired?: return "not paired"
        case .locked?: return "locked"
        case .busy?: return "busy"
        case .tooMany?: return "too many files"
        case .tooBig?: return "too large"
        case .noRoom?: return "not enough room"
        case .rate?: return "too many offers"
        case .declined?: return "declined"
        case .noAnswer?: return "no answer"
        case .stalled?: return "stalled"
        case .damaged?: return "damaged"
        case .lost?: return "the connection ended"
        case .cantSave?: return "could not save"
        case .cantRead?: return "could not read"
        case .nothingChosen?: return "nothing chosen"
        case .background?: return "Sill left the screen"
        case .cancelled?: return "its person stopped it"
        case .dark?: return "the Mac's screen is dark"
        case .tookTooLong?: return "nobody chose for \(Int(FilePolicy.panelLimit / 60)) minutes"
        case nil: return "a reason this build does not know"
        }
    }
}

// MARK: - Sill's menu on the Mac

/// Send Files to ‹device›… in Sill's status menu (docs/files-plan.md §7.5), and the Open panel it and a device's
/// Get Files show: which connected devices the menu offers files to, how the item reads for one device or for
/// several (a submenu, a name said twice numbered), and the panel's words. The menu offers what the Mac would send
/// (FilePolicy.macOffers): a device whose hello takes files, paired, while Share files with devices is on and the
/// Mac unlocked; a transfer already going to a device leaves it listed (the hub's `busy` says so in the log). The
/// coordinator publishes the targets (`targets`), the menu draws them (`item`).
public enum FilesMenu {
    /// One connected device as the menu reads it: its short name, its hello's `files`, its pairing now.
    public struct Device: Equatable, Sendable {
        public var name: String
        public var helloFiles: Int?
        public var paired: Bool

        public init(name: String, helloFiles: Int?, paired: Bool) {
            self.name = name; self.helloFiles = helloFiles; self.paired = paired
        }
    }

    /// One line of the item: its title, for the target at `index`.
    public struct Choice: Equatable, Sendable {
        public var index: Int
        public var title: String

        public init(index: Int, title: String) { self.index = index; self.title = title }
    }

    /// The item as the menu shows it: nothing, one item for one device ("Send Files to iPad…"), or a submenu of the
    /// devices ("Send Files To" ▸ "iPad…", "iPhone…").
    public enum Item: Equatable, Sendable {
        case none
        case one(Choice)
        case several(title: String, items: [Choice])
    }

    /// The submenu's title with two devices or more.
    public static let submenuTitle = String(localized: "Send Files To")
    /// The Open panel's button.
    public static let panelPrompt = String(localized: "Send")

    /// "Send Files to iPad…"
    public static func itemTitle(device: String) -> String { String(localized: "Send Files to \(device)…") }
    /// The Open panel's title: "Send Files to iPad".
    public static func panelTitle(device: String) -> String { String(localized: "Send Files to \(device)") }
    /// The Open panel's message for a device's own Get Files.
    public static func pickMessage(device: String) -> String { String(localized: "\(device) asked for files from this Mac. Choose what to send.") }

    /// The devices the menu offers files to, in their order: those the Mac would offer to now.
    public static func targets(shareFiles: Bool, locked: Bool, devices: [Device]) -> [Int] {
        devices.indices.filter { i in
            FilePolicy.macOffers(helloFiles: devices[i].helloFiles, paired: devices[i].paired, locked: locked,
                                 shareFiles: shareFiles, sendingToDevice: false) == nil
        }
    }

    /// The connection that takes files chosen for the device of `key` (its paired key), once they are chosen: `chosen`, the
    /// one the menu showed, while it is still that device's; else that device's newest (it left and came back while the
    /// panel was open); nil when it has none. By the key, never by the connection alone: one that is gone can lend its
    /// identity to another device's. `connections` in the order they were made.
    public static func route<ID: Equatable>(to chosen: ID, key: Data, connections: [(id: ID, key: Data?)]) -> ID? {
        let its = connections.filter { $0.key == key }.map(\.id)
        return its.contains(chosen) ? chosen : its.last
    }

    /// The item for the targets' names, in their order (`targets`' devices). Two with one name are told apart by
    /// their order: "iPad…", "iPad (2)…".
    public static func item(names: [String]) -> Item {
        guard let first = names.first else { return .none }
        if names.count == 1 { return .one(Choice(index: 0, title: itemTitle(device: first))) }
        var seen: [String: Int] = [:]
        let items = names.indices.map { i -> Choice in
            seen[names[i], default: 0] += 1
            let n = seen[names[i]] ?? 1
            return Choice(index: i, title: n == 1 ? "\(names[i])…" : "\(names[i]) (\(n))…")
        }
        return .several(title: submenuTitle, items: items)
    }
}

// MARK: - Sill's menu on the Mac: its own transfers, the icon's drop, what it sends

/// What the Mac shows of its own transfers and how it sends (docs/files-plan.md §7.5, #417's defects of 2026-12-15):
/// each transfer either way in the status menu's card, with its percentage and Stop Transfer while it runs and its end
/// for `endShownFor` after; which of the Mac's items it sends and how (a document saved as a package goes as a .zip, an
/// app or a folder never); and what a drop of files on Sill's menu bar icon does. Where a device's Get Files shows the Open
/// panel is SillHost's PickPanel.
extension FilesMenu {
    /// One transfer as Sill's menu shows it. The hub publishes it at each change (a whole percent at most).
    public struct Transfer: Equatable, Sendable {
        public enum Way: Equatable, Sendable { case toDevice, fromDevice }
        public enum State: Equatable, Sendable {
            /// The Mac's offer, waiting for the device's person to accept it.
            case waiting
            case moving
            /// Every file kept at the other end (`toDevice`), or here.
            case done
            /// Refused or stopped, by this Mac or (`byPeer`) by the device, with its reason.
            case stopped(String, byPeer: Bool)
        }

        public var way: Way
        /// The device's short name.
        public var device: String
        /// The files' names in order (as kept here, once a transfer from a device is done).
        public var names: [String]
        /// Bytes moved: acknowledged by the device, or written here.
        public var done: UInt64
        public var total: UInt64
        public var state: State
        /// Where a finished transfer from a device is kept, in the Mac's words ("Downloads › Sill").
        public var place: String?
        /// That folder, for Show in Finder (with `names`, as kept).
        public var folder: URL?

        public init(way: Way, device: String, names: [String], done: UInt64 = 0, total: UInt64, state: State, place: String? = nil,
                    folder: URL? = nil) {
            self.way = way; self.device = device; self.names = names; self.done = done; self.total = total; self.state = state
            self.place = place; self.folder = folder
        }

        public var isOver: Bool {
            switch state {
            case .waiting, .moving: return false
            case .done, .stopped: return true
            }
        }

        public var percent: Int { FilesMenu.percent(done: done, total: total) }
    }

    /// How long a transfer's end stays in the menu.
    public static let endShownFor = 30.0
    /// The item under the card that shows files from a device in Finder.
    public static let showInFinder = String(localized: "Show in Finder")

    /// The item under the card that stops a running transfer: "Stop Transfer", or with several running, which:
    /// "Stop Sending to iPad", "Stop Receiving from iPad".
    public static func stopTitle(_ t: Transfer, several: Bool) -> String {
        guard several else { return String(localized: "Stop Transfer") }
        return t.way == .toDevice ? String(localized: "Stop Sending to \(t.device)") : String(localized: "Stop Receiving from \(t.device)")
    }

    /// A whole percent, never 100 before the last byte nor past it.
    public static func percent(done: UInt64, total: UInt64) -> Int {
        guard total > 0 else { return 0 }
        if done >= total { return 100 }
        return min(99, Int(Double(done) * 100 / Double(total)))
    }

    static func what(_ names: [String]) -> String { names.count == 1 ? "“\(names[0])”" : String(localized: "\(names.count) files") }

    /// The card's line: "Sending “a.pdf” to iPad", "Received 3 files from iPad", "“a.pdf” wasn’t sent to iPad".
    public static func title(_ t: Transfer) -> String {
        let w = what(t.names)
        switch (t.state, t.way) {
        case (.waiting, .toDevice), (.moving, .toDevice): return String(localized: "Sending \(w) to \(t.device)")
        case (.waiting, .fromDevice), (.moving, .fromDevice): return String(localized: "Receiving \(w) from \(t.device)")
        case (.done, .toDevice): return String(localized: "Sent \(w) to \(t.device)")
        case (.done, .fromDevice): return String(localized: "Received \(w) from \(t.device)")
        case (.stopped, .toDevice):
            return t.names.count == 1 ? String(localized: "“\(t.names[0])” wasn’t sent to \(t.device)") : String(localized: "\(t.names.count) files weren’t sent to \(t.device)")
        case (.stopped, .fromDevice):
            return t.names.count == 1 ? String(localized: "“\(t.names[0])” from \(t.device) wasn’t saved") : String(localized: "\(t.names.count) files from \(t.device) weren’t saved")
        }
    }

    /// Under it: the percentage while it moves, whom it waits for, where the files are, or why it stopped.
    public static func detail(_ t: Transfer) -> String? {
        switch t.state {
        case .waiting: return String(localized: "Waiting for \(t.device) to accept")
        case .moving: return "\(t.percent)%"
        case .done: return t.way == .fromDevice ? t.place.map { String(localized: "In \($0)") } : nil
        case .stopped(let reason, let byPeer): return why(reason, byPeer: byPeer, way: t.way, device: t.device)
        }
    }

    /// Why a transfer ended, in the Mac's words.
    public static func why(_ reason: String, byPeer: Bool, way: Transfer.Way, device: String) -> String {
        switch FileReason(rawValue: reason) {
        case .declined?: return String(localized: "\(device) declined.")
        case .noAnswer?: return String(localized: "Nobody answered on \(device).")
        case .cancelled?: return byPeer ? String(localized: "Stopped on \(device).") : String(localized: "Stopped on this Mac.")
        case .locked?: return String(localized: "This Mac locked.")
        case .off?: return byPeer ? String(localized: "\(device) doesn’t take files now.") : String(localized: "Share files with devices is off.")
        case .notPaired?: return String(localized: "\(device) isn’t paired with this Mac.")
        case .busy?: return String(localized: "Another transfer with \(device) is still going.")
        case .tooMany?: return String(localized: "That’s more than \(FilePolicy.maxFiles) files.")
        case .tooBig?: return String(localized: "That’s more than \(FilePolicy.maxBytes / 1_000_000_000) GB.")
        case .noRoom?: return way == .toDevice ? String(localized: "There isn’t enough room on \(device).") : String(localized: "There isn’t enough room on this Mac.")
        case .rate?: return String(localized: "Too many at once. Try again in a moment.")
        case .stalled?: return String(localized: "It stopped moving.")
        case .damaged?: return String(localized: "It didn’t arrive whole.")
        case .lost?: return String(localized: "The connection to \(device) ended.")
        case .cantSave?: return byPeer ? String(localized: "\(device) couldn’t save it.") : String(localized: "This Mac couldn’t save it.")
        case .cantRead?: return byPeer ? String(localized: "\(device) couldn’t read it.") : String(localized: "Sill couldn’t read it on this Mac.")
        case .nothingChosen?: return String(localized: "No files were chosen.")
        case .background?: return String(localized: "Sill left the screen on \(device).")
        case .dark?: return String(localized: "This Mac’s screen is dark.")
        case .tookTooLong?: return String(localized: "Nobody chose files for \(Int(FilePolicy.panelLimit / 60)) minutes.")
        case nil: return byPeer ? String(localized: "\(device) couldn’t take the files.") : String(localized: "It stopped.")
        }
    }

    // MARK: What the Mac sends

    /// One of the Mac's items as the Open panel, a drop or a test host hands it over.
    public enum MacItem: Equatable, Sendable {
        case file
        /// A document saved as a package (a folder Finder shows as one file: Pages, Keynote, an .rtfd).
        case package
        case app
        case folder
        /// Anything else: an alias not followed, a pipe, a socket, a device, a file that cannot be read.
        case other
    }

    public enum Sending: Equatable, Sendable { case asIs, zipped, refused }

    /// A file goes as it is, a document saved as a package as a .zip of it (made on the Mac, named as the document:
    /// `zipName`), an app or a folder never (docs/files-plan.md §17 Q14: folders not in this version).
    public static func sends(_ item: MacItem) -> Sending {
        switch item {
        case .file: return .asIs
        case .package: return .zipped
        case .app, .folder, .other: return .refused
        }
    }

    /// "Report.pages" goes as "Report.pages.zip": the device's Files app opens it back into the document.
    public static func zipName(_ name: String) -> String { name + ".zip" }

    /// The Open panel's note: what it dims and how a package goes.
    public static let panelNote = String(localized: "Apps can’t be sent. Documents saved as packages go as .zip files.")

    // MARK: A drop on Sill's menu bar icon

    public enum Drop: Equatable, Sendable {
        /// Not taken: macOS shows the drop refused (the files slide back).
        case refused
        /// To the target at this index (`targets`' order).
        case send(Int)
        /// Several targets: the Send Files To submenu opens at the icon.
        case choose
    }

    /// The menu a drop with several targets opens at the icon: its title, and each device by name (a name said twice
    /// numbered, as `item` does), no ellipsis: a choice sends at once.
    public static let dropTitle = String(localized: "Send Files To")
    public static func dropChoices(names: [String]) -> [Choice] {
        var seen: [String: Int] = [:]
        return names.indices.map { i in
            seen[names[i], default: 0] += 1
            let n = seen[names[i]] ?? 1
            let title = n == 1 ? names[i] : "\(names[i]) (\(n))"
            return Choice(index: i, title: title)
        }
    }

    /// `targets`: how many devices the menu offers files to now (`targets`, so none while Share files with devices
    /// is off, the Mac locked, or no paired device that takes files is connected). Any item that cannot be sent
    /// refuses the whole drop, as one folder refuses a whole offer.
    public static func drop(targets: Int, items: [MacItem]) -> Drop {
        guard targets > 0, !items.isEmpty, !items.contains(where: { sends($0) == .refused }) else { return .refused }
        return targets == 1 ? .send(0) : .choose
    }
}
