import Foundation

// The Sill Folder (docs/files-sync-plan.md): one folder kept in sync between the Mac and a paired device while they
// are connected. Pure: the wire's entries and steps, which names are taken (SyncNames), what to do with each file
// (SyncPlanner, a three-way comparison of the Mac's folder, the device's and the index of what both last agreed
// on; no clock decides which copy is newer), the index (SyncIndex), who may sync when (SyncPolicy) and the words
// (SyncCopy). The disk is SyncDisk.swift's; the Mac's rounds Sources/SillHost/FolderSync.swift's, the device's
// iOSClient/DeviceFiles.swift's. Checked by Tests/checks/folder-sync with mutants.

/// One file of a folder's listing (`syncList`'s `entries`; the Mac's own the same): its name in the folder, its
/// size, and the base64url (unpadded) SHA-256 of its bytes.
public struct SyncEntry: Codable, Hashable, Sendable {
    public var name: String
    public var size: UInt64
    public var sha256: String

    public init(name: String, size: UInt64, sha256: String) {
        self.name = name; self.size = size; self.sha256 = sha256
    }
}

/// One of the device's steps (`syncPlan`'s `steps`), or one the Mac does itself. `op` a String on the wire: a step a
/// build does not know is skipped. Every step names the SHA-256 its file must have now; a file changed since the
/// listing is left for the next round.
public struct SyncStep: Codable, Hashable, Sendable {
    public enum Op: String, Sendable {
        /// `name` becomes `to` (nothing may be at `to`).
        case rename
        /// `name` leaves the folder: to the Mac's Trash, or to the device's Removed from Sill Folder.
        case remove
        /// The device offers `name` to the Mac (a sync offer).
        case send
    }

    public var op: String
    public var name: String
    public var to: String?
    public var sha256: String

    public init(_ op: Op, _ name: String, to: String? = nil, sha256: String) {
        self.op = op.rawValue; self.name = name; self.to = to; self.sha256 = sha256
    }

    public var knownOp: Op? { Op(rawValue: op) }
}

/// A file one side sends the other in a round: `name` is the sender's (read from), `target` the receiver's (written
/// to), `base` the SHA-256 the receiver's file of that name must have now (nil: none there).
public struct SyncMove: Hashable, Sendable {
    public var name: String
    public var target: String
    public var size: UInt64
    public var sha256: String
    public var base: String?

    public init(name: String, target: String, size: UInt64, sha256: String, base: String?) {
        self.name = name; self.target = target; self.size = size; self.sha256 = sha256; self.base = base
    }
}

// MARK: - Names

/// Which names a folder syncs, and how two names are the same file (docs/files-sync-plan.md §6). A peer is never
/// trusted with a path: a name is one component Sill would keep as it is, used only inside the folder.
public enum SyncNames {
    /// One component that FileNames.clean keeps as it is (its NFC form): no `/`, `:`, NUL, control or invisible
    /// character, no leading dot (never hidden, never `.` or `..`), no trailing dot or space, not empty, at most
    /// FileNames.maxBytes. A name that is not is left out on its own side and refused from the other.
    public static func valid(_ name: String) -> Bool {
        let n = name.precomposedStringWithCanonicalMapping
        return FileNames.clean(n) == n          // never empty (clean gives "File"), never over FileNames.maxBytes (it cuts)
    }

    /// Two names are one file when their keys are equal: NFC and lower case, as the Mac's volume compares them.
    public static func key(_ name: String) -> String { name.precomposedStringWithCanonicalMapping.lowercased() }

    /// Whether a SHA-256 as the wire carries it: 43 characters of base64url.
    public static func validHash(_ s: String) -> Bool {
        s.utf8.count == 43 && s.utf8.allSatisfy { c in
            (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A) || (c >= 0x30 && c <= 0x39) || c == 0x2D || c == 0x5F
        }
    }

    /// Whether a folder's token as a peer sends it: 16 to 64 letters, digits and hyphens (SyncDisk.token's UUID). Any
    /// other is read as no token (SyncIndex.adopt then forgets what was agreed).
    public static func validToken(_ s: String) -> Bool {
        (16...64).contains(s.utf8.count) && s.utf8.allSatisfy { c in
            (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A) || (c >= 0x30 && c <= 0x39) || c == 0x2D
        }
    }

    /// The name the device's copy takes when both sides changed a file: "Notes (iPhone).txt", then "Notes (iPhone
    /// 2).txt"…, the first whose key `taken` says is free; nil after `tries`.
    public static func conflict(_ name: String, device: String, taken: (String) -> Bool) -> String? {
        let (base, ext) = FileNames.split(name)
        var who = FileNames.clean(SafeText.label(device))
        if who == FileNames.fallback { who = "device" }
        for n in 1...tries {
            let mark = n == 1 ? who : "\(who) \(n)"
            let candidate = FileNames.clean(ext.map { "\(base) (\(mark)).\($0)" } ?? "\(base) (\(mark))")
            if valid(candidate), !taken(key(candidate)) { return candidate }
        }
        return nil
    }
    public static let tries = 99
}

// MARK: - The index

/// What the Mac keeps for each device (docs/files-sync-plan.md §4): each file's SHA-256 as both sides last agreed,
/// by key, and the token of each side's folder then. Saved as JSON; a token that changed empties `base`, so a
/// folder made anew or replaced deletes nothing.
public struct SyncIndex: Codable, Equatable, Sendable {
    public var macFolder: String?
    public var deviceFolder: String?
    public var base: [String: String]

    public init(macFolder: String? = nil, deviceFolder: String? = nil, base: [String: String] = [:]) {
        self.macFolder = macFolder; self.deviceFolder = deviceFolder; self.base = base
    }

    /// This round's tokens: either side's folder not the one the index knew (or no token) forgets what was agreed.
    public mutating func adopt(mac: String?, device: String?) {
        if mac == nil || device == nil || mac != macFolder || device != deviceFolder { base = [:] }
        macFolder = mac; deviceFolder = device
    }
}

// MARK: - The plan

/// One round's plan (SyncPlanner.plan).
public struct SyncPlan: Equatable, Sendable {
    /// The Mac's own steps: renames and removals.
    public var mac: [SyncStep] = []
    /// The device's steps: renames and removals first, then the files it sends (`send`).
    public var device: [SyncStep] = []
    /// The Mac's files to the device.
    public var push: [SyncMove] = []
    /// The device's files to the Mac (each a `send` step in `device`), by the device's name.
    public var pull: [SyncMove] = []
    /// The index after the round: set only where both sides agree now, gone only where both lack the file.
    public var base: [String: String] = [:]
    /// Files both sides changed (each kept twice).
    public var conflicts = 0
    /// Files waiting for a later round (more than one offer holds) or that no free name could keep.
    public var later = 0
    /// Items left out of the listings (invalid names, case twins, too big, too many, a malformed hash).
    public var skippedMac = 0
    public var skippedDevice = 0
    /// Files a side has but held back this round (too big, unreadable now): each left as it is on both sides.
    public var held = 0

    public init() {}

    /// Nothing to do on either side.
    public var isEmpty: Bool { mac.isEmpty && device.isEmpty && push.isEmpty && pull.isEmpty }
}

public enum SyncPlanner {
    /// A side's listing as the planner reads it: valid names with a well-formed hash, at most SyncPolicy.maxFileBytes
    /// each, by key (of two names with one key, the first in name order), at most SyncPolicy.maxEntries in name
    /// order; the rest counted.
    public static func side(_ entries: [SyncEntry]) -> (byKey: [String: SyncEntry], skipped: Int) {
        var byKey: [String: SyncEntry] = [:]
        var skipped = 0
        for e in entries.sorted(by: { $0.name.utf8.lexicographicallyPrecedes($1.name.utf8) }) {
            guard SyncNames.valid(e.name), SyncNames.validHash(e.sha256), e.size <= SyncPolicy.maxFileBytes,
                  byKey.count < SyncPolicy.maxEntries else { skipped += 1; continue }
            let k = SyncNames.key(e.name)
            if byKey[k] != nil { skipped += 1; continue }
            byKey[k] = e
        }
        return (byKey, skipped)
    }

    /// The keys of the files a side has but holds back this round (SyncDisk.Listing.held: over SyncPolicy.maxFileBytes,
    /// or unreadable now): valid names only, at most SyncPolicy.maxEntries. Never a step's or a move's name: a hostile
    /// one only leaves a file alone.
    public static func heldKeys(_ names: [String]) -> Set<String> {
        var out = Set<String>()
        for n in names where SyncNames.valid(n) && out.count < SyncPolicy.maxEntries { out.insert(SyncNames.key(n)) }
        return out
    }

    /// What to do with each file (docs/files-sync-plan.md §3, §4), from the index's `base` (key → SHA-256 both last
    /// agreed on), the Mac's listing and the device's. `device` names the device for a conflict's copy.
    ///
    /// For each file, by its key: the same on both sides, agreed (the index takes it); on one side only: new there
    /// (it goes across) unless the index has it unchanged there (deleted on the other side: it is removed, or, when
    /// another file there is new with the same bytes, renamed to that); on both, different: whichever side still
    /// has what the index has takes the other's, and when neither does, both are kept (the device's copy renamed,
    /// SyncNames.conflict). A file deleted on one side and changed on the other comes back. A file a side holds back
    /// (`macHeld`, `deviceHeld`: too big, unreadable now) is there: nothing is done to it or to the other side's copy of
    /// its name, what was agreed on it is kept, and no conflict's copy takes its name.
    public static func plan(base: [String: String], mac macEntries: [SyncEntry], device deviceEntries: [SyncEntry],
                            device deviceName: String, macHeld: [String] = [], deviceHeld: [String] = []) -> SyncPlan {
        var p = SyncPlan()
        let (mac, ms) = side(macEntries)
        let (dev, ds) = side(deviceEntries)
        p.skippedMac = ms; p.skippedDevice = ds
        let held = heldKeys(macHeld).union(heldKeys(deviceHeld))
        p.held = held.count
        let keys = Set(mac.keys).union(dev.keys).union(base.keys).union(held).sorted()
        var taken = Set(keys)
        var handled = held
        var newBase = base

        // Renames: a file gone from one side whose other copy is unchanged, and a new file on that side with the same
        // bytes, is one rename on the other side.
        func renames(gone isGone: (String) -> Bool, new isNew: (String) -> Bool, from: [String: SyncEntry], to: [String: SyncEntry],
                     into steps: inout [SyncStep]) {
            var newByHash: [String: [String]] = [:]
            for k in keys where isNew(k) { newByHash[to[k]!.sha256, default: []].append(k) }
            for a in keys where isGone(a) && !handled.contains(a) {
                let h = base[a]!
                guard var list = newByHash[h], let b = list.first(where: { !handled.contains($0) }) else { continue }
                list.removeAll { $0 == b }
                newByHash[h] = list
                steps.append(SyncStep(.rename, from[a]!.name, to: to[b]!.name, sha256: h))
                handled.insert(a); handled.insert(b)
            }
        }
        // Renamed on the device: the Mac renames.
        renames(gone: { k in base[k] != nil && dev[k] == nil && mac[k]?.sha256 == base[k] },
                new: { k in base[k] == nil && mac[k] == nil && dev[k] != nil },
                from: mac, to: dev, into: &p.mac)
        // Renamed on the Mac: the device renames.
        renames(gone: { k in base[k] != nil && mac[k] == nil && dev[k]?.sha256 == base[k] },
                new: { k in base[k] == nil && dev[k] == nil && mac[k] != nil },
                from: dev, to: mac, into: &p.device)

        var sends: [SyncStep] = []
        var pushBytes: UInt64 = 0, pullBytes: UInt64 = 0
        func push(_ m: SyncEntry, target: String, base b: String?) {
            guard p.push.count < FilePolicy.maxFiles, pushBytes &+ m.size <= FilePolicy.maxBytes else { p.later += 1; return }
            pushBytes &+= m.size
            p.push.append(SyncMove(name: m.name, target: target, size: m.size, sha256: m.sha256, base: b))
        }
        func pull(_ d: SyncEntry, name: String, target: String, base b: String?) {
            guard p.pull.count < FilePolicy.maxFiles, pullBytes &+ d.size <= FilePolicy.maxBytes else { p.later += 1; return }
            pullBytes &+= d.size
            p.pull.append(SyncMove(name: name, target: target, size: d.size, sha256: d.sha256, base: b))
            sends.append(SyncStep(.send, name, sha256: d.sha256))
        }

        for k in keys where !handled.contains(k) {
            let b = base[k], m = mac[k], d = dev[k]
            switch (m, d) {
            case (nil, nil):
                newBase[k] = nil
            case (let m?, nil):
                if let b, b == m.sha256 { p.mac.append(SyncStep(.remove, m.name, sha256: m.sha256)) }
                else { push(m, target: m.name, base: nil) }
            case (nil, let d?):
                if let b, b == d.sha256 { p.device.append(SyncStep(.remove, d.name, sha256: d.sha256)) }
                else { pull(d, name: d.name, target: d.name, base: nil) }
            case (let m?, let d?):
                if m.sha256 == d.sha256 { newBase[k] = m.sha256; continue }
                if let b, b == m.sha256 { pull(d, name: d.name, target: m.name, base: m.sha256); continue }
                if let b, b == d.sha256 { push(m, target: d.name, base: d.sha256); continue }
                // Both changed (or never agreed): both kept. The device's copy takes a new name on both sides.
                guard let c = SyncNames.conflict(d.name, device: deviceName, taken: { taken.contains($0) }) else { p.later += 1; continue }
                taken.insert(SyncNames.key(c))      // defensive: two conflicts' names never coincide (each keeps its own base)
                p.conflicts += 1
                p.device.append(SyncStep(.rename, d.name, to: c, sha256: d.sha256))
                pull(d, name: c, target: c, base: nil)
                push(m, target: m.name, base: nil)
            }
        }
        p.device += sends
        p.base = newBase
        return p
    }
}

// MARK: - Who, when

public enum SyncPolicy {
    /// `Hello.sync` and `WindowList.sync`: this generation.
    public static let generation = 1
    /// The most a file may be; a larger one is left out.
    public static let maxFileBytes: UInt64 = 2_000_000_000
    /// The most files a side syncs; the rest (in name order) are left out.
    public static let maxEntries = 1_000
    /// How often a side looks at its folder for a change while it syncs, in seconds.
    public static let lookEvery = 5.0
    /// How often the device lists anyway (a change its look missed: on the device the look sees no file dates).
    public static let listEvery = 300.0
    /// How long the Mac waits for the device's files after a plan that asked for them.
    public static let pullWait = 30.0
    /// The same plan this many rounds in a row asks for no next round (a file that cannot be read never loops).
    public static let sameRounds = 2
    /// The folder's name on both sides.
    public static let folderName = "Sill Folder"
    /// The device's folder for removed files, beside the Sill Folder.
    public static let removedName = "Removed from Sill Folder"

    /// The window list's `sync`: 1 or 0 by the switch, on a host with an identity; nil on one without (the CLI's plain
    /// door). Left out while locked by LockPolicy.list, as `files`.
    public static func listValue(identity: Bool, on: Bool) -> Int? {
        guard identity else { return nil }
        return on ? generation : 0
    }

    /// Whether the device lists its folder for this Mac now: its own switch on, the Mac's list says `sync` 1 or more,
    /// unlocked, connected, and the session paired (kind 16's `sessionPaired`).
    public static func deviceSyncs(on: Bool, connected: Bool, hostSync: Int?, locked: Bool, sessionPaired: Bool?) -> Bool {
        on && connected && (hostSync ?? 0) >= generation && !locked && sessionPaired == true
    }

    /// The Mac's answer to a device's listing: nil takes it, else why not (in this order: the switch, the hello, the
    /// pairing, the lock, a round still running).
    public static func macTakes(on: Bool, helloSync: Int?, paired: Bool, locked: Bool, roundRunning: Bool) -> FileReason? {
        guard on else { return .off }
        guard (helloSync ?? 0) >= generation else { return .off }
        guard paired else { return .notPaired }
        guard !locked else { return .locked }
        guard !roundRunning else { return .busy }
        return nil
    }

    /// The Mac's reading of the device's sync offer: each offered file must be one the plan asked for, by name, size
    /// and SHA-256, and no file twice; then each file's id with its move. Nil: refused (`declined`).
    public static func admits(_ offer: FilePolicy.Offer, pull: [SyncMove]) -> [UInt32: SyncMove]? {
        var byName: [String: SyncMove] = [:]
        for m in pull { byName[m.name] = m }
        var out: [UInt32: SyncMove] = [:]
        var used = Set<String>()
        for f in offer.files {
            guard let m = byName[f.name], f.size == m.size, f.sha256 == m.sha256, used.insert(m.name).inserted else { return nil }
            out[f.id] = m
        }
        return out
    }

    /// The device's reading of the Mac's sync offer: its switch on and a round of its own on this connection, every
    /// name valid and no key twice, every hash and base well formed. Nil: refused (`declined`).
    public static func deviceTakes(_ offer: FilePolicy.Offer, on: Bool, listed: Bool) -> [UInt32: SyncMove]? {
        guard on, listed else { return nil }
        var out: [UInt32: SyncMove] = [:]
        var keys = Set<String>()
        for f in offer.files {
            guard SyncNames.valid(f.name), keys.insert(SyncNames.key(f.name)).inserted, f.size <= maxFileBytes,
                  let sha = f.sha256, SyncNames.validHash(sha) else { return nil }
            let base = f.base.flatMap { $0.isEmpty ? nil : $0 }
            if let base, !SyncNames.validHash(base) { return nil }
            out[f.id] = SyncMove(name: f.name, target: f.name, size: f.size, sha256: sha, base: base)
        }
        return out
    }

    /// Whether a plan is the same as the last ones (`recent`, the newest last): `sameRounds` in a row asks for no next
    /// round.
    public static func stuck(_ signature: Int, recent: [Int]) -> Bool {
        recent.count >= sameRounds - 1 && recent.suffix(sameRounds - 1).allSatisfy { $0 == signature }
    }

    /// A plan's signature: its steps and moves, not the index.
    public static func signature(_ p: SyncPlan) -> Int {
        var h = Hasher()
        h.combine(p.mac); h.combine(p.device); h.combine(p.push); h.combine(p.pull)
        return h.finalize()
    }
}

// MARK: - The words

public enum SyncCopy {
    /// Sill for Mac's switch (Settings › General, the Files section).
    public static let macSwitch = "Sync the Sill Folder with Devices"
    /// Its footnote.
    public static let macFootnote = "Keeps the Sill Folder in your home folder the same on this Mac and on each iPhone or iPad that turns on Sync the Sill Folder, while it’s connected. A file deleted on one side goes to the Trash on the Mac, or to Removed from Sill Folder on the device. When both sides changed a file, both copies are kept."
    /// The device's switch.
    public static let deviceSwitch = "Sync the Sill Folder"

    /// What a round did, for the Mac's log: counts only, never a name.
    public static func roundLine(device: String, plan p: SyncPlan) -> String {
        if p.isEmpty { return "Sync: \(SafeText.label(device)) is in sync with the Sill Folder." }
        var parts: [String] = []
        func n(_ count: Int, _ one: String, _ many: String) { if count > 0 { parts.append(count == 1 ? "1 \(one)" : "\(count) \(many)") } }
        n(p.push.count, "file to the device", "files to the device")
        n(p.pull.count, "file from it", "files from it")
        n(p.mac.filter { $0.op == SyncStep.Op.remove.rawValue }.count, "file to the Trash", "files to the Trash")
        n(p.device.filter { $0.op == SyncStep.Op.remove.rawValue }.count, "file removed on the device", "files removed on the device")
        n(p.mac.filter { $0.op == SyncStep.Op.rename.rawValue }.count + p.device.filter { $0.op == SyncStep.Op.rename.rawValue }.count - p.conflicts,
          "rename", "renames")
        n(p.conflicts, "file changed on both sides, both kept", "files changed on both sides, both kept")
        return "Sync: \(SafeText.label(device)): " + parts.joined(separator: ", ") + "."
    }

    /// Why a listing was refused, for the Mac's log.
    public static func refusedLine(device: String, _ reason: FileReason) -> String {
        let why: String
        switch reason {
        case .off: why = "\(macSwitch) is off"
        case .busy: why = "a round was still running"
        default: why = FilesCopy.logReason(reason.rawValue)
        }
        return "Sync: \(SafeText.label(device))’s folder was not synced (\(why))."
    }

    /// The device's line under its switch.
    public enum DeviceState: Equatable, Sendable {
        /// Sill for Mac is older than the Sill Folder.
        case older
        /// The Mac's switch is off.
        case macOff
        /// The device's switch is off.
        case off
        /// Not connected, locked or not paired.
        case waiting
        /// A round runs.
        case syncing
        /// The last round found nothing to do; `skipped` items left out (either side's), `unread` files left out of
        /// it because they could not be read now (either side's: each syncs once it can).
        case inSync(skipped: Int, unread: Int = 0)
        /// The Mac refused the round, why.
        case refused(String)
        /// The device's folder cannot be made or its token read: no listing goes until it can.
        case unreadable
    }

    public static func deviceLine(_ s: DeviceState, mac: String) -> String {
        let m = SafeText.label(mac)
        switch s {
        case .older: return "Update Sill on \(m) to sync a folder."
        case .macOff: return "Turn on \(macSwitch) in Sill’s Settings on \(m)."
        case .off: return "Keeps Files › Sill › Sill Folder the same as the Sill Folder on \(m) while connected."
        case .waiting: return "Files › Sill › Sill Folder syncs with \(m) while connected."
        case .syncing: return "Syncing with \(m)…"
        case .inSync(let skipped, let unread):
            var line = "In sync with \(m)."
            if skipped > 0 {
                line += " " + (skipped == 1 ? "1 item is" : "\(skipped) items are") + " left out: folders, links, hidden files and files over 2 GB aren’t synced."
            }
            if unread > 0 {
                line += " " + (unread == 1 ? "1 file can’t be read now and syncs once it can." : "\(unread) files can’t be read now and sync once they can.")
            }
            return line
        case .refused(let reason):
            switch FileReason(rawValue: reason) {
            case .locked?: return "\(m) is locked. The folder syncs once it’s unlocked."
            case .notPaired?: return "Pair with \(m) to sync the folder."
            case .off?: return "Turn on \(macSwitch) in Sill’s Settings on \(m)."
            case .cantRead?: return "A file in the Sill Folder on \(m) can’t be read now, so nothing syncs until it can."
            case .tooMany?: return "The Sill Folder here or on \(m) holds more than 1,000 files, so nothing syncs."
            default: return "Syncing with \(m)…"
            }
        case .unreadable: return "A file in the Sill Folder can’t be read now, so nothing syncs until it can."
        }
    }

    /// The device's line in the order its state is read: older Mac, Mac's switch, its own, then the round.
    public static func deviceState(on: Bool, hostSync: Int?, hostVersion: String?, syncs: Bool, running: Bool, lastRefusal: String?,
                                   skipped: Int?, unreadable: Bool = false, unread: Int = 0) -> DeviceState? {
        guard let hostSync else { return hostVersion == nil ? nil : .older }
        guard hostSync >= SyncPolicy.generation else { return .macOff }
        guard on else { return .off }
        guard syncs else { return .waiting }
        if unreadable { return .unreadable }
        if let lastRefusal { return .refused(lastRefusal) }
        if running { return .syncing }
        if let skipped { return .inSync(skipped: skipped, unread: unread) }
        return .syncing
    }
}
