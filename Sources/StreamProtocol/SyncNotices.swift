import Foundation

// What an iPhone or iPad says over the picture when the Sill Folder syncs (docs/files-sync-plan.md §12; Noah, 2026-12-22:
// "When a sync event happens, show a notification on the screen like you do when paste or a file transfer happens (i.e.
// Sync deleted X folder/document, Sync added a.txt to Sill/Sill Folder/Test/)"). Pure: what a round did as events
// (`steps`, `came`, `sent`, `problems`), the words for a burst of them (`notices`), and which notice shows when (`Board`):
// a burst gathered into one, the files on their way as one line with its percentage, each notice for its time on the
// screen, nothing said twice. iOSClient/DeviceFiles.swift says what happened, StreamClient+Files keeps the board and
// FileChip draws its notice. Checked by Tests/checks/sync-notices with mutants, and with the device's own code against
// the Mac's own hub over loopback in Tests/checks/device-files.

public enum SyncNotices {
    // MARK: - What happened

    /// One thing a sync did.
    public struct Event: Hashable, Sendable {
        public enum What: Hashable, Sendable {
            /// New: a file, or a folder.
            case added
            /// A file's bytes replaced by the other side's newer ones.
            case updated
            /// Renamed, or moved to another folder: its new path.
            case renamed(to: String)
            /// Out of the folder: to Removed from Sill Folder here, to the Trash on the Mac.
            case deleted
            /// Both sides had changed it: both versions kept, this device's at a new path.
            case keptBoth(copy: String)
            /// One of this device's files, kept in the Mac's folder.
            case sent
            /// Not synced, why (FileReason's raw value), and whether the Mac said so.
            case failed(String, byMac: Bool)
            /// Nothing syncs, why (FileReason's raw value).
            case stopped(String)
        }

        public var what: What
        /// Its path in the folder ("Test/a.txt"); "" where it is about none.
        public var path: String
        public var isFolder: Bool
        /// Done on the Mac, with a change made on this device; else here, with one made on the Mac.
        public var onMac: Bool

        public init(_ what: What, _ path: String, folder: Bool = false, onMac: Bool = false) {
            self.what = what; self.path = path; isFolder = folder; self.onMac = onMac
        }

        /// What this device's own change did on the Mac: said only with Include This iPhone’s Changes on.
        var isOwn: Bool {
            switch what {
            case .failed, .stopped, .keptBoth: return false
            case .added, .updated, .renamed, .deleted, .sent: return onMac
            }
        }

        /// A person has something to do about it, so it waits until it is seen.
        var matters: Bool {
            switch what {
            case .failed, .stopped, .keptBoth: return true
            case .added, .updated, .renamed, .deleted, .sent: return false
            }
        }
    }

    /// The events of a plan's steps that were done here, in order. `sends`: the paths the same plan asks this device to
    /// send. A file renamed to one of them is a conflict's copy (SyncPlanner.plan: this device's version takes a new name
    /// and goes to the Mac, whose version comes under the old one), not a rename. A folder pruned (this round's renames
    /// emptied it) has no event of its own: the moves say it.
    public static func steps(_ done: [SyncStep], sends: Set<String>) -> [Event] {
        done.compactMap { s in
            switch s.knownOp {
            case .make?: return Event(.added, s.name, folder: true)
            case .rename?:
                guard let to = s.to else { return nil }
                return !s.isFolder && sends.contains(to) ? Event(.keptBoth(copy: to), s.name) : Event(.renamed(to: to), s.name, folder: s.isFolder)
            case .remove?: return Event(.deleted, s.name, folder: s.isFolder)
            case .prune?, .send?, nil: return nil
            }
        }
    }

    /// The steps the Mac says it did itself (`FileTransfer.did`), as events on the Mac: what this device's own changes did
    /// there. Only paths the folder takes, as deep as this device listed, at most SyncPolicy.maxEntries.
    public static func macSteps(_ did: [SyncStep], depth: Int) -> [Event] {
        let valid = did.prefix(SyncPolicy.maxEntries).filter { s in
            SyncPaths.valid(s.name, depth: depth) && (s.to.map { SyncPaths.valid($0, depth: depth) } ?? true)
        }
        return steps(Array(valid), sends: []).map { e in
            var e = e
            e.onMac = true
            return e
        }
    }

    /// A file from the Mac, placed: new, or in place of the version here. Nil for the Mac's version of a file both sides had
    /// changed (`conflicts`: the keys of this round's), which that notice says.
    public static func came(_ m: SyncMove, conflicts: Set<String>) -> Event? {
        if m.base != nil { return Event(.updated, m.target) }
        return conflicts.contains(SyncPaths.key(m.target)) ? nil : Event(.added, m.target)
    }

    /// This device's files the Mac kept, but this round's conflicts' copies (`copies`), which that notice says.
    public static func sent(_ names: [String], copies: Set<String>) -> [Event] {
        names.filter { !copies.contains($0) }.map { Event(.sent, $0, onMac: true) }
    }

    /// A transfer of the folder's that stopped, for the files it was about: nothing unless it is a fault a person should
    /// hear of. Not one that gave way to a person's own files, the session's end, a switch or the lock, nor one whose file
    /// changed while it was read (`cantRead`, `damaged`: a document being saved): the next round makes those good.
    public static func problems(_ reason: String, byMac: Bool, _ paths: [String]) -> [Event] {
        switch FileReason(rawValue: reason) {
        case .noRoom?, .cantSave?, .stalled?: return paths.map { Event(.failed(reason, byMac: byMac), $0) }
        default: return []
        }
    }

    /// A round the Mac refused, or this device's own folder stops: nothing unless nothing syncs until a person acts.
    public static func refused(_ reason: String) -> [Event] {
        switch FileReason(rawValue: reason) {
        case .tooMany?, .cantSave?: return [Event(.stopped(reason), "")]
        default: return []
        }
    }

    // MARK: - What the chip says

    public struct Notice: Equatable, Sendable {
        public enum Kind: Equatable, Sendable {
            /// What changed.
            case change
            /// Both versions of a file kept: this device's has a new name.
            case both
            case problem
            /// Files on their way here, with their percentage.
            case moving
        }
        public var kind: Kind
        public var text: String
        /// The second line: how this device's version is named, or the percentage.
        public var detail: String?
        /// 0 to 1 while files come, in whole percents.
        public var fraction: Double?
        /// A number of its own for each notice the board shows (the same while the percentage moves).
        public var id = 0

        public init(_ kind: Kind, _ text: String, detail: String? = nil, fraction: Double? = nil) {
            self.kind = kind; self.text = text; self.detail = detail; self.fraction = fraction
        }

        /// As VoiceOver says it: "Sill Folder, Test" for "Sill Folder › Test".
        public var spoken: String {
            (kind == .moving ? text : detail.map { text + gapBetween + $0 } ?? text).replacingOccurrences(of: " › ", with: ", ")
        }
    }

    /// The files on their way from the Mac (one transfer at a time).
    public struct Moving: Equatable, Sendable {
        /// Its number, new for each transfer.
        public var transfer: Int
        public var paths: [String]
        /// How many of them take the place of a version here.
        public var updates: Int
        public var total: UInt64
        public var written: UInt64

        public init(transfer: Int, paths: [String], updates: Int, total: UInt64, written: UInt64 = 0) {
            self.transfer = transfer; self.paths = paths; self.updates = updates; self.total = total; self.written = written
        }

        /// A whole percent, 100 only once every byte is written.
        public var percent: Int { total == 0 ? 0 : min(100, Int(Double(written) * 100 / Double(total))) }
    }

    // MARK: Names and places

    /// A name on the chip: whole up to `limit` characters, else its middle left out, its end (the extension) kept.
    static func short(_ name: String, limit: Int = 40) -> String {
        guard name.count > limit else { return name }
        let tail = limit * 2 / 5
        return String(name.prefix(limit - 1 - tail)) + "…" + String(name.suffix(tail))
    }

    static func quoted(_ path: String) -> String { "“" + short(SyncPaths.last(path)) + "”" }

    /// "the Sill Folder" for its top, "Sill Folder › Test" for a folder in it: at most two folders named, the last always.
    static func place(_ folder: String?) -> String {
        guard let folder, !folder.isEmpty else { return String(localized: "the Sill Folder (in a sync notice)", defaultValue: "the Sill Folder", comment: "Where something was synced: “Added “a.txt” to the Sill Folder.” Sill Folder is a name and stays English.") }
        let parts = SyncPaths.parts(folder).map { short($0, limit: 24) }
        return ([SyncPolicy.folderName] + (parts.count > 2 ? ["…", parts[parts.count - 1]] : parts)).joined(separator: " › ")
    }

    /// The deepest folder every one of `paths` is in, by the first's own names; nil: the top.
    static func common(_ paths: [String]) -> String? {
        guard let first = paths.first, var parts = SyncPaths.parent(first).map(SyncPaths.parts) else { return nil }
        for p in paths.dropFirst() {
            let other = SyncPaths.parent(p).map { SyncPaths.parts($0).map(SyncNames.key) } ?? []
            var same = 0
            while same < parts.count, same < other.count, SyncNames.key(parts[same]) == other[same] { same += 1 }
            parts.removeSubrange(same...)
            if parts.isEmpty { return nil }
        }
        return parts.joined(separator: "/")
    }

    /// The events not inside a folder that is one of them: a new folder and its files are one thing to a person.
    static func tops(_ events: [Event]) -> [Event] {
        let folders = Set(events.filter(\.isFolder).map { SyncPaths.key($0.path) })
        guard !folders.isEmpty else { return events }
        return events.filter { e in
            var up = SyncPaths.parent(SyncPaths.key(e.path))
            while let folder = up {
                if folders.contains(folder) { return false }
                up = SyncPaths.parent(folder)
            }
            return true
        }
    }

    // MARK: The sentences

    /// What a burst of events says, the most important first: what could not be synced, files kept twice, then what changed
    /// here, then what this device's own changes did on the Mac. A few notices at most, whatever the count. The same event
    /// twice is one.
    public static func notices(_ events: [Event], mac: String, device: String) -> [Notice] {
        var seen = Set<Event>()
        let events = events.filter { seen.insert($0).inserted }
        return problemNotices(events, mac: mac, device: device) + conflictNotices(events, device: device)
            + changeNotices(events.filter { !$0.onMac }, on: nil) + changeNotices(events.filter(\.onMac), on: mac)
    }

    /// The kinds of change, in the order a mixed line counts them.
    private enum Change: Int, CaseIterable { case added, updated, renamed, moved, deleted }

    private static func change(_ e: Event) -> Change? {
        switch e.what {
        case .added, .sent: return .added
        case .updated: return .updated
        case .renamed(let to): return SyncPaths.parent(SyncPaths.key(e.path)) == SyncPaths.parent(SyncPaths.key(to)) ? .renamed : .moved
        case .deleted: return .deleted
        case .keptBoth, .failed, .stopped: return nil
        }
    }

    /// `mac`: nil for what changed here, the Mac's name for what changed there. One kind of change: its own sentence;
    /// several: "Sill Folder: 3 added, 1 deleted."
    private static func changeNotices(_ events: [Event], on mac: String?) -> [Notice] {
        let kinds = Change.allCases.compactMap { c -> (Change, [Event])? in
            let its = events.filter { change($0) == c }
            return its.isEmpty ? nil : (c, its)
        }
        guard let first = kinds.first else { return [] }
        if kinds.count == 1 { return [Notice(.change, sentence(first.0, first.1, on: mac))] }
        let counts = kinds.map { c, its -> String in
            switch c {
            case .added: return mac == nil ? String(localized: "\(its.count) added", comment: "Files and folders, in “Sill Folder: 3 added, 1 deleted.”")
                                           : String(localized: "\(its.count) copied", comment: "Files and folders, in “Sill Folder on Mac mini: 3 copied, 1 deleted.”")
            case .updated: return String(localized: "\(its.count) updated", comment: "Files, in “Sill Folder: 3 added, 1 updated.”")
            case .renamed: return String(localized: "\(its.count) renamed", comment: "Files and folders, in “Sill Folder: 3 added, 1 renamed.”")
            case .moved: return String(localized: "\(its.count) moved", comment: "Files and folders, in “Sill Folder: 3 added, 1 moved.”")
            case .deleted: return String(localized: "\(its.count) deleted", comment: "Files and folders, in “Sill Folder: 3 added, 1 deleted.”")
            }
        }
        let all = counts.joined(separator: String(localized: "ListSeparator", defaultValue: ", ", comment: "Between the items of a list but the last two"))
        return [Notice(.change, mac.map { String(localized: "Sill Folder on \($0): \(all).", comment: "The second name is a list: “3 copied, 1 deleted”") }
                                    ?? String(localized: "Sill Folder: \(all).", comment: "The name is a list: “3 added, 1 deleted”"))]
    }

    /// One kind of change, a whole sentence here and another on the Mac (`mac`), so that a language can put each part where
    /// it goes. On the Mac this device's files are copied, new there or a newer version.
    private static func sentence(_ change: Change, _ events: [Event], on mac: String?) -> String {
        let outer = tops(events)
        let one = outer.count == 1 ? outer[0] : nil
        let place = place(common(outer.map(\.path)))
        switch change {
        case .added:
            let what = one.map { thing($0, inside: events.count - 1) } ?? items(events.count)
            guard let mac else { return String(localized: "Added \(what) to \(place).") }
            return String(localized: "Copied \(what) to \(place) on \(mac).")
        case .updated:
            let what = one.map { thing($0) } ?? String(localized: "\(events.count) files")
            guard let mac else { return String(localized: "Updated \(what) in \(place).") }
            return String(localized: "Updated \(what) in \(place) on \(mac).")
        case .deleted:
            let what = one.map { thing($0) } ?? items(outer.count)
            guard let mac else { return String(localized: "Deleted \(what) from \(place).") }
            return String(localized: "Deleted \(what) from \(place) on \(mac).")
        case .renamed:
            guard let one, case .renamed(let to) = one.what else {
                let what = items(events.count)
                guard let mac else { return String(localized: "Renamed \(what) in \(place).") }
                return String(localized: "Renamed \(what) in \(place) on \(mac).")
            }
            let what = thing(one), name = quoted(to)
            guard let mac else { return String(localized: "Renamed \(what) to \(name) in \(place).") }
            return String(localized: "Renamed \(what) to \(name) in \(place) on \(mac).")
        case .moved:
            guard let one, case .renamed(let to) = one.what else {
                let new = events.compactMap { e -> String? in
                    guard case .renamed(let to) = e.what else { return nil }
                    return to
                }
                let what = items(events.count)
                guard Set(new.map { SyncPaths.parent(SyncPaths.key($0)) }).count == 1 else {
                    let top = Self.place(nil)
                    guard let mac else { return String(localized: "Moved \(what) in \(top).") }
                    return String(localized: "Moved \(what) in \(top) on \(mac).")
                }
                let there = Self.place(common(new))
                guard let mac else { return String(localized: "Moved \(what) to \(there).") }
                return String(localized: "Moved \(what) to \(there) on \(mac).")
            }
            let folder = SyncPaths.parent(to), there = Self.place(folder), what = thing(one)
            let from = folder == nil ? SyncPaths.parent(one.path).map(quoted) : nil
            let name = SyncNames.key(SyncPaths.last(to)) == SyncNames.key(SyncPaths.last(one.path)) ? nil : quoted(to)
            switch (from, name, mac) {
            case (nil, nil, nil): return String(localized: "Moved \(what) to \(there).")
            case (nil, nil, let mac?): return String(localized: "Moved \(what) to \(there) on \(mac).")
            case (let from?, nil, nil): return String(localized: "Moved \(what) from \(from) to \(there).")
            case (let from?, nil, let mac?): return String(localized: "Moved \(what) from \(from) to \(there) on \(mac).")
            case (nil, let name?, nil): return String(localized: "Moved \(what) to \(there) as \(name).")
            case (nil, let name?, let mac?): return String(localized: "Moved \(what) to \(there) as \(name) on \(mac).")
            case (let from?, let name?, nil): return String(localized: "Moved \(what) from \(from) to \(there) as \(name).")
            case (let from?, let name?, let mac?): return String(localized: "Moved \(what) from \(from) to \(there) as \(name) on \(mac).")
            }
        }
    }

    /// "“a.txt”", "the folder “Test”", or one with what came in it: "the folder “Test” with 3 items".
    private static func thing(_ e: Event, inside: Int = 0) -> String {
        guard e.isFolder else { return quoted(e.path) }
        let name = short(SyncPaths.last(e.path))
        switch inside {
        case 0: return String(localized: "the folder “\(name)”", comment: "What a sync did something to: “Deleted the folder “Test” from the Sill Folder.”")
        case 1: return String(localized: "the folder “\(name)” with 1 item", comment: "What a sync did something to: “Added the folder “Test” with 1 item to the Sill Folder.”")
        default: return String(localized: "the folder “\(name)” with \(inside) items", comment: "What a sync did something to: “Added the folder “Test” with 3 items to the Sill Folder.”")
        }
    }

    private static func items(_ count: Int) -> String {
        String(localized: "\(count) items", comment: "Files and folders, two or more: “Added 3 items to the Sill Folder.”")
    }

    private static func conflictNotices(_ events: [Event], device: String) -> [Notice] {
        let both = events.compactMap { e -> (path: String, copy: String)? in
            guard case .keptBoth(let copy) = e.what else { return nil }
            return (e.path, copy)
        }
        guard let first = both.first else { return [] }
        let place = place(common(both.map(\.path)))
        if both.count == 1 {
            return [Notice(.both, String(localized: "Kept both versions of \(quoted(first.path)) in \(place)."), detail: String(localized: "This \(device)’s is \(quoted(first.copy)).", comment: "This iPhone’s version of a file both sides changed, by its new name"))]
        }
        return [Notice(.both, String(localized: "Kept both versions of \(both.count) files in \(place)."), detail: String(localized: "This \(device)’s have its name in brackets."))]
    }

    /// One notice for each reason, in the order they came.
    private static func problemNotices(_ events: [Event], mac: String, device: String) -> [Notice] {
        var order: [Event.What] = [], paths: [Event.What: [String]] = [:]
        for e in events {
            switch e.what {
            case .failed, .stopped:
                if paths[e.what] == nil { order.append(e.what) }
                paths[e.what, default: []].append(e.path)
            default: break
            }
        }
        return order.compactMap { what in
            switch what {
            case .stopped(let reason): return Notice(.problem, stoppedWords(reason, mac: mac))
            case .failed(let reason, let byMac): return Notice(.problem, failedWords(reason, byMac: byMac, paths[what] ?? [], mac: mac, device: device))
            default: return nil
            }
        }
    }

    private static func stoppedWords(_ reason: String, mac: String) -> String {
        reason == FileReason.cantSave.rawValue ? String(localized: "Sill couldn’t make the Sill Folder on \(mac), so nothing syncs.")
                                               : SyncCopy.deviceLine(.refused(reason), mac: mac)
    }

    private static func failedWords(_ reason: String, byMac: Bool, _ paths: [String], mac: String, device: String) -> String {
        let file = paths.count == 1 ? quoted(paths[0]) : String(localized: "\(paths.count) files")
        let where_ = byMac ? mac : String(localized: "this \(device)")
        switch FileReason(rawValue: reason) {
        case .noRoom?: return String(localized: "There isn’t enough room on \(where_) to sync \(file).")
        case .cantSave?: return String(localized: "Sill couldn’t save \(file) in the Sill Folder on \(where_).")
        default: return String(localized: "Syncing \(file) stopped moving. Sill tries again.")        // `stalled`, the only other (`problems`)
        }
    }

    /// The line while files come, no period: "Adding “movie.mov” to the Sill Folder", its percentage under it.
    public static func moving(_ m: Moving) -> Notice {
        let what = m.paths.count == 1 ? quoted(m.paths[0]) : String(localized: "\(m.paths.count) files")
        let place = place(common(m.paths))
        let text = m.updates == 0 ? String(localized: "Adding \(what) to \(place)") : m.updates >= m.paths.count ? String(localized: "Updating \(what) in \(place)")
                                                                                              : String(localized: "Syncing \(what) in \(place)")
        return Notice(.moving, text, detail: "\(m.percent)%", fraction: Double(m.percent) / 100)
    }

    // MARK: - The switches

    /// Show Sync Notices, in the device's Settings under Sync the Sill Folder: on unless turned off (Noah's wish).
    public static let switchTitle = String(localized: "Show Sync Notices")
    /// Under it, while it is on: off unless turned on.
    public static func ownTitle(device: String) -> String { String(localized: "Include This \(device)’s Changes") }

    public static func footnote(on: Bool, own: Bool, mac: String, device: String) -> String {
        guard on else { return String(localized: "Changes in the Sill Folder sync without a word.") }
        return own ? String(localized: "Says over the picture what \(mac) changed in the Sill Folder, and when a change made on this \(device) has reached \(mac).")
                   : String(localized: "Says over the picture what \(mac) changed in the Sill Folder.")
    }

    /// The chip's button while files come: the line goes, the files keep coming.
    public static let hideSpoken = String(localized: "Hide this notice")

    // MARK: - Which shows when

    /// Nothing more must have happened for this long before a burst is said: a round's steps and files are one notice.
    public static let quiet = 2.0
    /// A burst that never pauses is said after this long all the same.
    public static let gathers = 10.0
    /// How long a notice stays, counted only while it is on the screen; one that left the screen after `read` is done.
    public static func life(_ kind: Notice.Kind) -> Double { kind == .change ? 5 : 8 }
    public static let read = 2.0
    /// Files on their way show their line only once they have taken this long, and only if as much again is left.
    public static let movingAfter = 1.5
    /// How long what changed waits for the chip's place (Settings open, another chip there, Sill in the background); a
    /// problem and files kept twice wait until they are seen.
    public static let waits = 300.0
    /// A file updated again within this long of its last notice is not said again (a document that saves itself).
    public static let updateAgain = 60.0
    /// The same problem with the same file is said again only after this long.
    public static let problemAgain = 600.0
    /// After a transfer of as many files as one carries, more are likely on their way: the burst waits this long for them.
    public static let moreWait = 20.0

    /// Which notice shows, by the monotonic clock its owner gives it (StreamClient, on the main thread; the checks): the
    /// owner tells it what happened, then asks `look`, and asks again at the time that returns. A value, no timer of its own.
    public struct Board: Equatable, Sendable {
        private struct Waiting: Equatable, Sendable {
            var event: Event
            var at: Double
        }

        /// Show Sync Notices.
        public private(set) var on = true
        /// Include This iPhone’s Changes.
        public private(set) var own = false
        /// What the chip shows now.
        public private(set) var shown: Notice?

        /// What has not been said yet, in order.
        private var waiting: [Waiting] = []
        /// The rest of the burst `shown` is of.
        private var rest: [Notice] = []
        /// The events that burst came from, while none of it has been on the screen: said again with what comes meanwhile.
        private var unseen: [Waiting] = []
        /// When `shown` came up, since when it is on the screen, and how long it was there before.
        private var took = 0.0
        private var since: Double?
        private var was = 0.0
        /// The files on their way, and since when.
        private var files: Moving?
        private var filesSince = 0.0
        /// The transfer whose line the person hid.
        private var hidden: Int?
        /// The burst waits until then for another transfer (`moreWait`).
        private var moreUntil: Double?
        /// The files' line was up as its transfer ended: what it did is said at once, in its place.
        private var hurry = false
        private var ids = 0
        /// When each update and each problem was last said, for `updateAgain` and `problemAgain`.
        private var said: [Event: Double] = [:]

        public init() {}

        /// The switches as they are now. Off: nothing shows or waits.
        public mutating func set(on: Bool, own: Bool) {
            self.on = on
            self.own = own
            if !on { clear() }
            if !own { waiting.removeAll { $0.event.isOwn } }
        }

        /// The session ended: nothing of it is said any more (what was said lately stays known).
        public mutating func clear() {
            var new = Board()
            new.on = on; new.own = own; new.ids = ids; new.said = said
            self = new
        }

        /// What a sync did.
        public mutating func add(_ events: [Event], now: Double) {
            guard on else { return }
            said = said.filter { now - $0.value < SyncNotices.problemAgain }
            for e in events where (own || !e.isOwn) && !saidLately(e, now) { waiting.append(Waiting(event: e, at: now)) }
        }

        private func saidLately(_ e: Event, _ now: Double) -> Bool {
            guard let at = said[e] else { return false }
            return now - at < (e.what == .updated ? SyncNotices.updateAgain : SyncNotices.problemAgain)
        }

        /// The files on their way from the Mac, at each change; nil: none any more.
        public mutating func move(_ m: Moving?, now: Double) {
            guard on else { return }
            if let m {
                if files?.transfer != m.transfer { filesSince = now }
                files = m
                moreUntil = nil
                hurry = false
            } else if let f = files {
                files = nil
                if f.paths.count >= FilePolicy.maxFiles { moreUntil = now + SyncNotices.moreWait }
                hurry = shown?.kind == .moving
            }
        }

        /// A round found nothing to do: no more files are on their way (an offer still crossing comes within `quiet`).
        public mutating func settled(now: Double) {
            if let until = moreUntil { moreUntil = min(until, now + SyncNotices.quiet) }
        }

        /// The notice `id` came on the screen, or left it (something opened over the stream, Sill left).
        public mutating func seen(_ id: Int, _ onScreen: Bool, now: Double) {
            guard shown?.id == id else { return }
            if onScreen {
                if since == nil { since = now }
                unseen = []
            } else if let s = since {
                was += max(0, now - s)
                since = nil
            }
        }

        /// The person hid the files' line: it does not come back for this transfer, whose end is still said.
        public mutating func hide() {
            guard shown?.kind == .moving else { return }
            hidden = files?.transfer
            hurry = false
            show(nil, now: 0)
        }

        private mutating func show(_ n: Notice?, now: Double) {
            since = nil; was = 0; took = now
            guard var n else { shown = nil; return }
            ids += 1
            n.id = ids
            shown = n
        }

        /// What was never on the screen waits again, with the rest.
        private mutating func takeBack() {
            waiting = unseen + waiting
            unseen = []; rest = []
            show(nil, now: 0)
        }

        /// What shows now; the time to look again, nil when only a call can change it. `free`: no other chip has the place.
        public mutating func look(now: Double, free: Bool, mac: String, device: String) -> Double? {
            guard on else { return nil }
            if let s = shown {
                if s.kind == .moving {
                    let more = moreUntil.map { now < $0 } ?? false
                    if !free || files.map({ $0.transfer == hidden }) ?? !more { show(nil, now: now) }
                } else if !unseen.isEmpty {
                    // Never on the screen: its place is another chip's, it is old, or more has happened since.
                    if !free || now - took >= SyncNotices.waits || ripe(now) { takeBack() }
                } else if done(s, now) {
                    show(rest.isEmpty ? nil : rest.removeFirst(), now: now)
                }
            }
            waiting.removeAll { !$0.event.matters && now - $0.at >= SyncNotices.waits }
            if free, let f = files, f.transfer != hidden { showFiles(f, now: now) }
            if free, shown == nil, ripe(now) { say(now: now, mac: mac, device: device) }
            if waiting.isEmpty { hurry = false }
            return again(now: now, free: free)
        }

        /// `shown` had its time on the screen, or left it once read, or (what changed alone) waited too long to come back.
        private func done(_ n: Notice, _ now: Double) -> Bool {
            let up = was + (since.map { now - $0 } ?? 0)
            return up >= SyncNotices.life(n.kind) - 0.001
                || (since == nil && (was >= SyncNotices.read || (n.kind == .change && now - took >= SyncNotices.waits)))
        }

        /// The burst waiting is over: no files on their way, none expected, and `quiet`.
        private func ripe(_ now: Double) -> Bool {
            guard files == nil, moreUntil.map({ now >= $0 }) ?? true, let first = waiting.first, let last = waiting.last else { return false }
            return hurry || now - last.at >= SyncNotices.quiet - 0.001 || now - first.at >= SyncNotices.gathers
        }

        /// The files' line: moved on while it shows; else it comes up once they have taken `movingAfter` and, at the rate so
        /// far, will take as long again.
        private mutating func showFiles(_ f: Moving, now: Double) {
            var n = SyncNotices.moving(f)
            if let s = shown {
                guard s.kind == .moving else { return }
                n.id = s.id
                if s != n { shown = n }
                return
            }
            let taken = now - filesSince
            guard taken >= SyncNotices.movingAfter - 0.001, f.written < f.total else { return }
            let left = f.written == 0 ? .infinity : taken * Double(f.total - f.written) / Double(f.written)
            guard left >= SyncNotices.movingAfter else { return }
            show(n, now: now)
        }

        /// Everything waiting, as its notices: the first shows, the rest follow it.
        private mutating func say(now: Double, mac: String, device: String) {
            let all = waiting
            waiting = []
            hurry = false
            moreUntil = nil
            for w in all {
                switch w.event.what {
                case .updated, .failed, .stopped: said[w.event] = now
                default: break
                }
            }
            rest = SyncNotices.notices(all.map(\.event), mac: mac, device: device)
            guard !rest.isEmpty else { return }
            unseen = all
            show(rest.removeFirst(), now: now)
        }

        private func again(now: Double, free: Bool) -> Double? {
            var times: [Double] = []
            if let s = shown, s.kind != .moving {
                if let since { times.append(since + SyncNotices.life(s.kind) - was) }
                else if s.kind == .change || !unseen.isEmpty { times.append(took + SyncNotices.waits) }
            }
            if free, shown == nil, let f = files, f.transfer != hidden, now < filesSince + SyncNotices.movingAfter {
                times.append(filesSince + SyncNotices.movingAfter)
            }
            if shown?.kind == .moving, files == nil, let moreUntil { times.append(moreUntil) }
            if free, files == nil, shown == nil || !unseen.isEmpty, let first = waiting.first, let last = waiting.last {
                times.append(max(min(last.at + SyncNotices.quiet, first.at + SyncNotices.gathers), moreUntil ?? 0))
            }
            // Its place is another chip's: whether that one has gone is asked every second.
            if !free, !waiting.isEmpty || files != nil { times.append(now + 1) }
            return times.min().map { max($0, now + 0.01) }
        }
    }
}

/// Between two sentences joined into one footnote: a space in English, none in Chinese and Japanese. By this name, for
/// PrivacyPolicy.swift has a `sentenceGap` the whole package sees, and some checks compile the two together (as in SyncPlanner.swift).
private var gapBetween: String {
    String(localized: "SentenceGap", defaultValue: " ", comment: "Between two sentences joined into one footnote: a space in English; empty in Chinese.")
}
