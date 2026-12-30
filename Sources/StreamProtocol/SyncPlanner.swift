import Foundation
import CryptoKit

// The Sill Folder (docs/files-sync-plan.md): one folder kept in sync between the Mac and a paired device while they
// are connected, folders inside it too (§11, generation 2). Pure: the wire's entries and steps, which names and paths
// are taken (SyncNames, SyncPaths), what to do with each file and folder (SyncPlanner, a three-way comparison of the
// Mac's folder, the device's and the index of what both last agreed on; no clock decides which copy is newer), the
// index (SyncIndex), who may sync when (SyncPolicy) and the words (SyncCopy). The disk is SyncDisk.swift's; the Mac's rounds Sources/SillHost/FolderSync.swift's, the device's
// iOSClient/DeviceFiles.swift's. Checked by Tests/checks/folder-sync with mutants.

/// One item of a folder's listing (`syncList`'s `entries`; the Mac's own the same): a file's path in the folder (its
/// name alone at the top; SyncPaths), its size, and the base64url (unpadded) SHA-256 of its bytes; or, in a round with
/// folders (SyncPolicy.folders), a folder's path with `folder` true.
public struct SyncEntry: Codable, Hashable, Sendable {
    public var name: String
    public var size: UInt64
    /// A file's SHA-256; "" for a folder.
    public var sha256: String
    /// True: a folder (`sha256` "", `size` 0), whose items are listed by their own paths after it. Nil: a file. Only in a
    /// listing of a round with folders: a build before them never sends or reads one.
    public var folder: Bool?
    /// A folder that holds something Sill leaves out (a link, an alias, a package, a folder too deep, a file too big or
    /// unreadable now, a name Sill would change; hidden files do not count): it is never removed whole.
    public var leftOut: Bool?

    public init(name: String, size: UInt64, sha256: String) {
        self.name = name; self.size = size; self.sha256 = sha256
    }

    /// A folder's entry.
    public static func folder(_ path: String, leftOut: Bool = false) -> SyncEntry {
        var e = SyncEntry(name: path, size: 0, sha256: "")
        e.folder = true
        e.leftOut = leftOut ? true : nil
        return e
    }

    public var isFolder: Bool { folder == true }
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
        /// Folder `name` made (its folder there already). Only in a round with folders.
        case make
        /// Folder `name`, whose items this round's renames moved out, removed: emptied it is deleted (nothing in it to
        /// keep), else it goes where a removal goes. Only in a round with folders.
        case prune
    }

    public var op: String
    public var name: String
    public var to: String?
    /// A file's SHA-256; for a step on a folder (`folder` true) what it holds now (SyncPaths.digest); "" for `make`.
    public var sha256: String
    /// True: `rename`, `remove` or `prune` of a folder, with all it holds. Nil: of a file.
    public var folder: Bool?

    public init(_ op: Op, _ name: String, to: String? = nil, sha256: String, folder: Bool = false) {
        self.op = op.rawValue; self.name = name; self.to = to; self.sha256 = sha256
        self.folder = folder ? true : nil
    }

    public var knownOp: Op? { Op(rawValue: op) }
    public var isFolder: Bool { folder == true }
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

/// Paths inside the Sill Folder (docs/files-sync-plan.md §11): its parts joined by "/", each one SyncNames.valid takes,
/// at most `maxDepth` parts and `maxBytes` of UTF-8. Every part is cut, joined and compared by Unicode scalars, never by
/// characters: a part that starts with a combining mark never merges with the "/" before it. A peer is never trusted
/// with one: it is taken only whole and valid, and used only inside the folder, a part at a time (SyncDisk).
public enum SyncPaths {
    /// The most parts a file's path has: folders 8 deep, a file in the last.
    public static let maxDepth = 9
    /// The most UTF-8 bytes a path has: 1,000 items whose paths are that long fit in one listing (FileTransfer.maxPayload).
    public static let maxBytes = 400
    /// The index's value for a folder (never a SHA-256: base64url has no "/").
    public static let folderMark = "/"

    /// `path`'s parts, empty ones kept (so "a//b", "/a" and "a/" each have an empty part, which no name is).
    public static func parts(_ path: String) -> [String] {
        path.unicodeScalars.split(separator: "/", omittingEmptySubsequences: false).map { String(String.UnicodeScalarView($0)) }
    }

    /// A file's path in a round of `depth` (1: the top level alone): at most `depth` parts (and SyncPaths.maxDepth),
    /// each a name the folder takes, at most `maxBytes`.
    public static func valid(_ path: String, depth: Int) -> Bool {
        guard path.utf8.count <= maxBytes else { return false }
        let ps = parts(path)
        return ps.count <= min(depth, maxDepth) && ps.allSatisfy(SyncNames.valid)
    }

    /// A folder's path in a round of `depth`: a file's path one part shorter (so a file fits in it), and not a package.
    public static func validFolder(_ path: String, depth: Int) -> Bool {
        valid(path, depth: depth - 1) && !package(last(path))
    }

    /// Two paths are one item when their keys are equal: each part's SyncNames.key.
    public static func key(_ path: String) -> String { parts(path).map(SyncNames.key).joined(separator: "/") }

    /// The folder `path` is in (nil at the top), and its last part.
    public static func parent(_ path: String) -> String? {
        let ps = parts(path)
        return ps.count > 1 ? ps.dropLast().joined(separator: "/") : nil
    }
    public static func last(_ path: String) -> String { parts(path).last ?? path }
    public static func join(_ parent: String?, _ name: String) -> String { parent.map { $0 + "/" + name } ?? name }

    /// Whether `key` is inside folder `folderKey` (both keys, or both a side's own paths), by UTF-8.
    public static func inside(_ key: String, _ folderKey: String) -> Bool {
        key.utf8.count > folderKey.utf8.count + 1 && key.utf8.starts(with: folderKey.utf8)
            && key.utf8.dropFirst(folderKey.utf8.count).first == UInt8(ascii: "/")
    }

    /// `path` relative to folder `folder` (`path` inside it).
    public static func relative(_ path: String, to folder: String) -> String {
        String(decoding: path.utf8.dropFirst(folder.utf8.count + 1), as: UTF8.self)
    }

    /// A package by its name: a folder whose name ends in an extension of ASCII letters and digits with a letter
    /// ("Photos Library.photoslibrary", "Pages.app", "Notes.rtfd"). Left out with all it holds: a package is one
    /// document to a person, and a package half synced is a broken document. The same rule on both sides (never what
    /// the Mac's apps say a package is, which the device cannot know).
    public static func package(_ name: String) -> Bool {
        guard let ext = FileNames.split(name).ext else { return false }
        var letter = false
        for s in ext.unicodeScalars {
            if (s >= "a" && s <= "z") || (s >= "A" && s <= "Z") { letter = true }
            else if !(s >= "0" && s <= "9") { return false }
        }
        return letter
    }

    /// What a folder holds, as one base64url SHA-256: each item under it by its path relative to it (its own names), a
    /// file with its SHA-256, a folder marked, in UTF-8 order. A step on a folder names it; the side doing the step
    /// reads the folder again (SyncDisk.folderDigest) and does it only if the digest is the same.
    public static func digest(_ items: [(path: String, sha256: String?)]) -> String {
        var h = SHA256()
        for i in items.sorted(by: { $0.path.utf8.lexicographicallyPrecedes($1.path.utf8) }) {
            let line = i.sha256.map { "f\u{0}\(i.path)\u{0}\($0)\n" } ?? "d\u{0}\(i.path)\n"
            h.update(data: Data(line.utf8))
        }
        return Base64URL.encode(Data(h.finalize()))
    }
}

// MARK: - The index

/// What the Mac keeps for each device (docs/files-sync-plan.md §4): each file's SHA-256 as both sides last agreed,
/// by key, and the token of each side's folder then. Saved as JSON; a token that changed empties `base`, so a
/// folder made anew or replaced deletes nothing.
public struct SyncIndex: Codable, Equatable, Sendable {
    public var macFolder: String?
    public var deviceFolder: String?
    public var base: [String: String]
    /// What was new on each side at the last round (key → SHA-256 or folder mark: listed there, not agreed on), and so on its
    /// way to the other one: `settle`. An item that was agreed on and that the side listed no more stands as `gone`: that is
    /// on its way too. Nil in an index saved before 2026-12-30.
    public var macNew: [String: String]?
    public var deviceNew: [String: String]?
    /// In `macNew` and `deviceNew`: agreed on, and listed there no more. No SHA-256 is empty, nor is the folder mark.
    static let gone = ""

    public init(macFolder: String? = nil, deviceFolder: String? = nil, base: [String: String] = [:]) {
        self.macFolder = macFolder; self.deviceFolder = deviceFolder; self.base = base
    }

    /// This round's tokens: either side's folder not the one the index knew (or no token) forgets what was agreed.
    public mutating func adopt(mac: String?, device: String?) {
        if mac == nil || device == nil || mac != macFolder || device != deviceFolder { base = [:]; macNew = nil; deviceNew = nil }
        macFolder = mac; deviceFolder = device
    }

    /// What crossed since the last round and changed again before this one: an item that is on one side now as the other had
    /// it at the last round was on both, so that is what they last agreed on, though no listing showed them alike. Until
    /// 2026-12-30 a file saved twice on one side within a few seconds read as changed on both, and one saved and then deleted
    /// or renamed came back. Only what a side is seen to hold says so, never that a transfer ended (a device says it kept a
    /// file it left for the next round) and never that an item is missing: that one goes across again.
    public mutating func settle(mac: [SyncEntry], device: [SyncEntry], depth: Int = 1) {
        let fromMac = macNew ?? [:], fromDevice = deviceNew ?? [:]
        guard !fromMac.isEmpty || !fromDevice.isEmpty else { return }
        let m = Self.contents(mac, depth: depth), d = Self.contents(device, depth: depth)
        for k in Set(fromMac.keys).union(fromDevice.keys) {
            // Gone from one side at the last round, and the other has none now: both let it go, so nothing of it is agreed on
            // any more, and what a side holds under that name since is new there (renamed back, made again). Without this a
            // file renamed and renamed back between two rounds read as deleted on the other side, and was removed. While the
            // other side still lists it, the removal has not crossed, and the plan asks for it again.
            if fromMac[k] == Self.gone && d[k] == nil || fromDevice[k] == Self.gone && m[k] == nil { base[k] = nil; continue }
            guard m[k] != d[k] else { continue }
            let crossedOver = d[k] != nil && d[k] == fromMac[k], crossedBack = m[k] != nil && m[k] == fromDevice[k]
            // Both (each has what the other had): which came first is not known, so both are kept.
            if crossedOver != crossedBack { base[k] = crossedOver ? d[k] : m[k] }
        }
    }

    /// The round's end: what its plan agreed on, and what is new on each side, for the next one's `settle`.
    public mutating func close(_ plan: SyncPlan, mac: [SyncEntry], device: [SyncEntry], depth: Int = 1) {
        base = plan.base
        let onMac = Self.contents(mac, depth: depth), onDevice = Self.contents(device, depth: depth)
        var fromMac = onMac.filter { plan.base[$0.key] != $0.value }
        var fromDevice = onDevice.filter { plan.base[$0.key] != $0.value }
        // The device's copy of a file both changed comes under its new name.
        for p in plan.pull { fromDevice[SyncPaths.key(p.target)] = p.sha256 }
        // What was agreed on and a side lists no more is on its way to the other as well.
        for k in plan.base.keys {
            if onMac[k] == nil { fromMac[k] = Self.gone }
            if onDevice[k] == nil, fromDevice[k] == nil { fromDevice[k] = Self.gone }
        }
        macNew = fromMac; deviceNew = fromDevice
    }

    /// A listing as the planner reads it: each item's SHA-256, or the folder mark, by key.
    private static func contents(_ entries: [SyncEntry], depth: Int) -> [String: String] {
        SyncPlanner.side(entries, depth: depth).byKey.mapValues { $0.isFolder ? SyncPaths.folderMark : $0.sha256 }
    }
}

// MARK: - The plan

/// One round's plan (SyncPlanner.plan).
public struct SyncPlan: Equatable, Sendable {
    /// The Mac's own steps: folders made, renames, removals (files, then folders).
    public var mac: [SyncStep] = []
    /// The device's steps: folders made, renames, removals, then the files it sends (`send`).
    public var device: [SyncStep] = []
    /// The Mac's files to the device.
    public var push: [SyncMove] = []
    /// The device's files to the Mac (each a `send` step in `device`), by the device's name.
    public var pull: [SyncMove] = []
    /// The index after the round: set only where both sides agree now, gone only where both lack the item.
    public var base: [String: String] = [:]
    /// Files both sides changed (each kept twice).
    public var conflicts = 0
    /// Items waiting for a later round (more than one offer holds, more steps than one message holds) or that no free
    /// name could keep.
    public var later = 0
    /// Items left out of the listings (invalid paths, case twins, too big, too many, a malformed hash).
    public var skippedMac = 0
    public var skippedDevice = 0
    /// Items a side has but held back this round (too big, unreadable now): each left as it is on both sides.
    public var held = 0
    /// Names that are a file on one side and a folder on the other: each left as it is, with all under it, on both.
    public var clashes = 0

    public init() {}

    /// Nothing to do on either side.
    public var isEmpty: Bool { mac.isEmpty && device.isEmpty && push.isEmpty && pull.isEmpty }
}

public enum SyncPlanner {
    /// A side's listing as the planner reads it, for a round of `depth` (SyncPolicy.roundDepth; 1: the top level
    /// alone): valid paths (a folder's one part shorter, never a package), a file with a well-formed hash at most
    /// SyncPolicy.maxFileBytes, a folder with none; each item inside a folder the listing took by that exact path
    /// (so a case twin's items go with it, and an item whose folder is not listed is not taken); by key (of two paths
    /// with one key, the first in UTF-8 order); at most SyncPolicy.maxEntries items and SyncPolicy.maxFolders folders
    /// in UTF-8 order; the rest counted.
    public static func side(_ entries: [SyncEntry], depth: Int = 1) -> (byKey: [String: SyncEntry], skipped: Int) {
        var byKey: [String: SyncEntry] = [:]
        var folders = Set<[UInt8]>()      // by bytes: two forms of one name are two folders here, as on a disk that keeps both
        var skipped = 0
        for e in entries.sorted(by: { $0.name.utf8.lexicographicallyPrecedes($1.name.utf8) }) {
            let ok = e.isFolder
                ? SyncPaths.validFolder(e.name, depth: depth) && e.sha256.isEmpty && folders.count < SyncPolicy.maxFolders
                : SyncPaths.valid(e.name, depth: depth) && SyncNames.validHash(e.sha256) && e.size <= SyncPolicy.maxFileBytes
            guard ok, SyncPaths.parent(e.name).map({ folders.contains(Array($0.utf8)) }) ?? true,
                  byKey.count < SyncPolicy.maxEntries else { skipped += 1; continue }
            let k = SyncPaths.key(e.name)
            if byKey[k] != nil { skipped += 1; continue }
            byKey[k] = e
            if e.isFolder { folders.insert(Array(e.name.utf8)) }
        }
        return (byKey, skipped)
    }

    /// The keys of the items a side has but holds back this round (SyncDisk.Listing.held: a file over
    /// SyncPolicy.maxFileBytes, a file or folder unreadable now): valid paths only, at most SyncPolicy.maxEntries. Never a step's or a move's name: a hostile
    /// one only leaves an item alone.
    public static func heldKeys(_ names: [String], depth: Int = 1) -> Set<String> {
        var out = Set<String>()
        for n in names where SyncPaths.valid(n, depth: depth) && out.count < SyncPolicy.maxEntries { out.insert(SyncPaths.key(n)) }
        return out
    }

    /// What to do with each file and folder (docs/files-sync-plan.md §3, §4, §11), from the index's `base` (key →
    /// SHA-256 both last agreed on, SyncPaths.folderMark for a folder), the Mac's listing and the device's, in a round
    /// of `depth`. `device` names the device for a conflict's copy.
    ///
    /// For each item, by its key: the same on both sides, agreed (the index takes it); on one side only: new there (it
    /// goes across, its folders made first) unless the index has it unchanged there (deleted on the other side: it is
    /// removed, or, when another item there is new with the same bytes, renamed to that); on both, different: whichever
    /// side still has what the index has takes the other's, and when neither does, both are kept (the device's copy
    /// renamed, SyncNames.conflict). A file deleted on one side and changed on the other comes back. A folder deleted on
    /// one side is removed whole on the other only if all it holds there is as both last agreed and it holds nothing
    /// Sill leaves out; else what is unchanged in it is removed and the rest comes back. A folder renamed or moved on
    /// one side with all it holds the same is one rename on the other. An item a side holds back (`macHeld`,
    /// `deviceHeld`: a file too big, a file or folder unreadable now), and a name that is a file on one side and a folder on the other, is left
    /// as it is with all under it, what was agreed on it kept, and no conflict's copy takes its name.
    public static func plan(base: [String: String], mac macEntries: [SyncEntry], device deviceEntries: [SyncEntry],
                            device deviceName: String, macHeld: [String] = [], deviceHeld: [String] = [], depth: Int = 1) -> SyncPlan {
        var p = SyncPlan()
        let mark = SyncPaths.folderMark
        let (mac, ms) = side(macEntries, depth: depth)
        let (dev, ds) = side(deviceEntries, depth: depth)
        p.skippedMac = ms; p.skippedDevice = ds
        let held = heldKeys(macHeld, depth: depth).union(heldKeys(deviceHeld, depth: depth))
        p.held = held.count
        let keys = Set(mac.keys).union(dev.keys).union(base.keys).union(held).sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }
        var taken = Set(keys)
        var handled = Set<String>()
        var newBase = base

        /// The keys under folder `k`, in order.
        func under(_ k: String) -> [String] { keys.filter { SyncPaths.inside($0, k) } }
        /// `k` and all under it left alone from here on.
        func cover(_ k: String) { handled.insert(k); for j in under(k) { handled.insert(j) } }
        for k in held { cover(k) }
        for k in keys where !handled.contains(k) {
            if let m = mac[k], let d = dev[k], m.isFolder != d.isFolder { cover(k); p.clashes += 1 }
        }

        /// `path` (one side's) in the other side's names: each folder it is in by the name that side gives it, where it
        /// has it (a folder's case may differ between the sides); the rest, and the last part, as they are.
        func translate(_ path: String, into other: [String: SyncEntry]) -> String {
            let ps = SyncPaths.parts(path)
            var out: [String] = [], key = ""
            for (i, part) in ps.enumerated() {
                key = i == 0 ? SyncNames.key(part) : key + "/" + SyncNames.key(part)
                if i < ps.count - 1, let f = other[key], f.isFolder { out.append(SyncPaths.last(f.name)) } else { out.append(part) }
            }
            return out.joined(separator: "/")
        }
        /// What is under folder `k` on `side`, by relative key: SHA-256s and folder marks.
        func shape(_ k: String, _ side: [String: SyncEntry]) -> [String: String] {
            var out: [String: String] = [:]
            for j in under(k) { if let e = side[j] { out[SyncPaths.relative(j, to: k)] = e.isFolder ? mark : e.sha256 } }
            return out
        }
        /// The digest of what folder `k` holds on `side` (its own names), less what this round's renames move out.
        func digest(_ k: String, _ side: [String: SyncEntry], less moved: Set<String> = []) -> String {
            guard let f = side[k] else { return "" }
            return SyncPaths.digest(under(k).compactMap { j in
                guard !moved.contains(j), let e = side[j] else { return nil }
                return (SyncPaths.relative(e.name, to: f.name), e.isFolder ? nil : e.sha256)
            })
        }
        /// Whether folder `k` on `side` holds only what both last agreed on, and nothing left out or held back.
        func whole(_ k: String, _ side: [String: SyncEntry]) -> Bool {
            guard side[k]?.leftOut != true, !held.contains(where: { SyncPaths.inside($0, k) }) else { return false }
            return under(k).allSatisfy { j in
                guard let e = side[j] else { return true }
                return e.isFolder ? base[j] == mark && e.leftOut != true : base[j] == e.sha256
            }
        }

        var macMakes: [SyncStep] = [], macRenames: [SyncStep] = [], macRemoves: [SyncStep] = [], macFolderRemoves: [SyncStep] = []
        var devMakes: [SyncStep] = [], devRenames: [SyncStep] = [], devRemoves: [SyncStep] = [], devFolderRemoves: [SyncStep] = []
        var macMoved = Set<String>(), devMoved = Set<String>()

        // Renamed folders: a folder gone from one side whose other copy holds what was agreed, and a new folder on that
        // side holding the same, is one rename on the other side. The new folders are matched outer first, so a folder
        // that lands inside another one's new place is never matched before that one (which would leave the outer's
        // place taken by a folder made for it).
        func folderRenames(renamer: [String: SyncEntry], other: [String: SyncEntry], into steps: inout [SyncStep], moved: inout Set<String>) {
            // Each gone folder by what it holds, worked out once: a listing may name 250 folders on each side, and each
            // look at one reads the whole list.
            var gone: [[String: String]: [String]] = [:]
            for k in keys where base[k] == mark && renamer[k]?.isFolder == true && other[k] == nil && whole(k, renamer) {
                gone[shape(k, renamer), default: []].append(k)
            }
            let new = gone.isEmpty ? [] : keys.filter { k in base[k] == nil && renamer[k] == nil && other[k]?.isFolder == true }
            for b in new where !handled.contains(b) {
                guard let a = gone[shape(b, other)]?.first(where: { !handled.contains($0) && !SyncPaths.inside(b, $0) && !SyncPaths.inside($0, b) }) else { continue }
                steps.append(SyncStep(.rename, renamer[a]!.name, to: translate(other[b]!.name, into: renamer), sha256: digest(a, renamer), folder: true))
                moved.insert(a); for j in under(a) { moved.insert(j) }
                cover(a); cover(b)
            }
        }
        // Renamed files: a file gone from one side whose other copy is unchanged, and a new file on that side with the
        // same bytes, is one rename on the other side.
        func renames(renamer: [String: SyncEntry], other: [String: SyncEntry], into steps: inout [SyncStep], moved: inout Set<String>) {
            var newByHash: [String: [String]] = [:]
            for k in keys where !handled.contains(k) && base[k] == nil && renamer[k] == nil && other[k]?.isFolder == false {
                newByHash[other[k]!.sha256, default: []].append(k)
            }
            for a in keys where !handled.contains(a) {
                guard let h = base[a], h != mark, other[a] == nil, let f = renamer[a], !f.isFolder, f.sha256 == h else { continue }
                guard var list = newByHash[h], let b = list.first(where: { !handled.contains($0) }) else { continue }
                list.removeAll { $0 == b }
                newByHash[h] = list
                steps.append(SyncStep(.rename, f.name, to: translate(other[b]!.name, into: renamer), sha256: h))
                handled.insert(a); handled.insert(b); moved.insert(a)
            }
        }
        // Renamed on the device: the Mac renames. Renamed on the Mac: the device renames.
        folderRenames(renamer: mac, other: dev, into: &macRenames, moved: &macMoved)
        folderRenames(renamer: dev, other: mac, into: &devRenames, moved: &devMoved)
        renames(renamer: mac, other: dev, into: &macRenames, moved: &macMoved)
        renames(renamer: dev, other: mac, into: &devRenames, moved: &devMoved)

        /// Folder `k` deleted on the other side, removed whole on `side`: only if `whole` but for what this round's
        /// renames move out of it; emptied by them alone, pruned.
        func removal(_ k: String, _ side: [String: SyncEntry], moved: Set<String>) -> SyncStep? {
            guard let f = side[k], f.leftOut != true, !held.contains(where: { SyncPaths.inside($0, k) }) else { return nil }
            var stays = 0, anyMoved = false
            for j in under(k) {
                guard let e = side[j] else { continue }
                if moved.contains(j) { anyMoved = true; continue }
                guard !handled.contains(j), e.isFolder ? base[j] == mark && e.leftOut != true : base[j] == e.sha256 else { return nil }
                stays += 1
            }
            return SyncStep(stays == 0 && anyMoved ? .prune : .remove, f.name, sha256: digest(k, side, less: moved), folder: true)
        }

        var sends: [SyncStep] = []
        var pushBytes: UInt64 = 0, pullBytes: UInt64 = 0
        var macWants: [String] = [], devWants: [String] = []     // folders each side must have, in its own names
        func push(_ m: SyncEntry, target: String, base b: String?) {
            guard p.push.count < FilePolicy.maxFiles, pushBytes &+ m.size <= FilePolicy.maxBytes else { p.later += 1; return }
            pushBytes &+= m.size
            p.push.append(SyncMove(name: m.name, target: target, size: m.size, sha256: m.sha256, base: b))
            if let parent = SyncPaths.parent(target) { devWants.append(parent) }
        }
        func pull(_ d: SyncEntry, name: String, target: String, base b: String?) {
            guard p.pull.count < FilePolicy.maxFiles, pullBytes &+ d.size <= FilePolicy.maxBytes else { p.later += 1; return }
            pullBytes &+= d.size
            p.pull.append(SyncMove(name: name, target: target, size: d.size, sha256: d.sha256, base: b))
            sends.append(SyncStep(.send, name, sha256: d.sha256))
            if let parent = SyncPaths.parent(target) { macWants.append(parent) }
        }
        for s in macRenames { if let to = s.to, let parent = SyncPaths.parent(to) { macWants.append(parent) } }
        for s in devRenames { if let to = s.to, let parent = SyncPaths.parent(to) { devWants.append(parent) } }

        for k in keys where !handled.contains(k) {
            let b = base[k], m = mac[k], d = dev[k]
            if m?.isFolder == true || d?.isFolder == true {
                switch (m, d) {
                case (_?, _?):
                    newBase[k] = mark
                case (let m?, nil):
                    if b == mark {
                        // Deleted on the device: removed whole here, or what is unchanged in it removed one by one.
                        if let step = removal(k, mac, moved: macMoved) { macFolderRemoves.append(step); cover(k) }
                    } else { devWants.append(translate(m.name, into: dev)) }
                case (nil, let d?):
                    if b == mark {
                        if let step = removal(k, dev, moved: devMoved) { devFolderRemoves.append(step); cover(k) }
                    } else { macWants.append(translate(d.name, into: mac)) }
                case (nil, nil):
                    break
                }
                continue
            }
            switch (m, d) {
            case (nil, nil):
                newBase[k] = nil
            case (let m?, nil):
                if let b, b == m.sha256 { macRemoves.append(SyncStep(.remove, m.name, sha256: m.sha256)) }
                else { push(m, target: translate(m.name, into: dev), base: nil) }
            case (nil, let d?):
                if let b, b == d.sha256 { devRemoves.append(SyncStep(.remove, d.name, sha256: d.sha256)) }
                else { pull(d, name: d.name, target: translate(d.name, into: mac), base: nil) }
            case (let m?, let d?):
                if m.sha256 == d.sha256 { newBase[k] = m.sha256; continue }
                if let b, b == m.sha256 { pull(d, name: d.name, target: m.name, base: m.sha256); continue }
                if let b, b == d.sha256 { push(m, target: d.name, base: d.sha256); continue }
                // Both changed (or never agreed): both kept. The device's copy takes a new name, in its folder, on both sides.
                let folderKey = SyncPaths.parent(k)
                guard let c = SyncNames.conflict(SyncPaths.last(d.name), device: deviceName,
                                                 taken: { taken.contains(SyncPaths.join(folderKey, $0)) }).map({ SyncPaths.join(SyncPaths.parent(d.name), $0) }),
                      SyncPaths.valid(c, depth: depth) else { p.later += 1; continue }
                taken.insert(SyncPaths.key(c))      // defensive: two conflicts' names never coincide (each keeps its own base)
                p.conflicts += 1
                devRenames.append(SyncStep(.rename, d.name, to: c, sha256: d.sha256))
                pull(d, name: c, target: translate(c, into: mac), base: nil)
                push(m, target: translate(m.name, into: dev), base: nil)
            }
        }
        /// The folders `wants` names (each with all it is in) that `side` lacks, made in order, parents first.
        func makes(_ wants: [String], _ side: [String: SyncEntry]) -> [SyncStep] {
            var made: [String: String] = [:]
            for path in wants {
                var prefix = "", key = ""
                for (i, part) in SyncPaths.parts(path).enumerated() {
                    prefix = i == 0 ? part : prefix + "/" + part
                    key = i == 0 ? SyncNames.key(part) : key + "/" + SyncNames.key(part)
                    if side[key] == nil, made[key] == nil { made[key] = prefix }
                }
            }
            return made.keys.sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }.map { SyncStep(.make, made[$0]!, sha256: "") }
        }
        macMakes = makes(macWants, mac)
        devMakes = makes(devWants, dev)

        p.mac = macMakes + macRenames + macRemoves + macFolderRemoves
        // The device's steps go in one message (FileTransfer.maxPayload): what does not fit waits for a later round, from
        // the end (its sends first, with their pulls), so a step's folder is always made before it.
        var steps = devMakes + devRenames + devRemoves + devFolderRemoves + sends
        var bytes = 256, fits = 0
        for s in steps {
            bytes += 2 * (s.name.utf8.count + (s.to?.utf8.count ?? 0)) + 128
            if bytes > FileTransfer.maxPayload { break }
            fits += 1
        }
        if fits < steps.count {
            for s in steps[fits...] {
                p.later += 1
                if s.knownOp == .send { p.pull.removeAll { $0.name == s.name } }
            }
            steps.removeSubrange(fits...)
        }
        p.device = steps
        p.base = newBase
        return p
    }
}

// MARK: - Who, when

public enum SyncPolicy {
    /// `Hello.sync` and `WindowList.sync` at 1 or more: the Sill Folder's messages, its top level alone.
    public static let generation = 1
    /// At 2 or more: folders inside it too (docs/files-sync-plan.md §11). A round has them only when both sides said so.
    public static let folders = 2
    /// What this build says in its hello and its list.
    public static let current = 2
    /// The most a file may be; a larger one is left out.
    public static let maxFileBytes: UInt64 = 2_000_000_000
    /// The most items (files and folders) a side syncs; more, and nothing syncs until there are fewer (which are listed
    /// would shift with each new one).
    public static let maxEntries = 1_000
    /// The most folders a side syncs, of those items: more, the same. So a peer's listing makes at most this many
    /// folders on the other side, and SyncDisk.make makes none past it.
    public static let maxFolders = 250
    /// How often a side looks at its folder for a change while it syncs, in seconds.
    public static let lookEvery = 5.0
    /// How often the device lists anyway (a change its look missed: on the device the look sees no file dates).
    public static let listEvery = 300.0
    /// The least time between two listings the Mac takes from one device, in seconds: each has it list its own folder and
    /// plan a round. One that comes sooner waits its turn, the newest alone.
    public static let listSpacing = 1.0
    /// How long until the Mac takes a device's listing, its last taken at `last`: 0, now.
    public static func listWait(last: Double?, now: Double) -> Double {
        guard let last, now >= last else { return 0 }
        return max(0, listSpacing - (now - last))
    }
    /// How often the log says the same refusal of one device's listings, in seconds.
    public static let refusalLineSpacing = 60.0
    /// How long the Mac waits for the device's files after a plan that asked for them.
    public static let pullWait = 30.0
    /// The same plan this many rounds in a row asks for no next round (a file that cannot be read never loops).
    public static let sameRounds = 2
    /// The folder's name on both sides.
    public static let folderName = "Sill Folder"
    /// The device's folder for removed files, beside the Sill Folder.
    public static let removedName = "Removed from Sill Folder"

    /// The window list's `sync`: `current` or 0 by the switch, on a host with an identity; nil on one without (the CLI's
    /// plain door). Left out while locked by LockPolicy.list, as `files`.
    public static func listValue(identity: Bool, on: Bool) -> Int? {
        guard identity else { return nil }
        return on ? current : 0
    }

    /// How deep a side lists for a peer whose hello or list said `sync` `peer`: SyncPaths.maxDepth for one that takes
    /// folders, else the top level alone (a peer before them is never sent a path).
    public static func depth(peer: Int?) -> Int { (peer ?? 0) >= folders ? SyncPaths.maxDepth : 1 }

    /// The Mac's round with a device whose hello said `sync` `hello` and whose listing says it listed `listed` deep (nil:
    /// the top level): the shallower, never deeper than this build lists.
    public static func roundDepth(hello: Int?, listed: Int?) -> Int {
        min(depth(peer: hello), max(1, min(listed ?? 1, SyncPaths.maxDepth)))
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
    /// path valid in that round's `depth` and no key twice, every hash and base well formed. Nil: refused (`declined`).
    public static func deviceTakes(_ offer: FilePolicy.Offer, on: Bool, listed: Bool, depth: Int = 1) -> [UInt32: SyncMove]? {
        guard on, listed else { return nil }
        var out: [UInt32: SyncMove] = [:]
        var keys = Set<String>()
        for f in offer.files {
            guard SyncPaths.valid(f.name, depth: depth), keys.insert(SyncPaths.key(f.name)).inserted, f.size <= maxFileBytes,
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
    public static let macSwitch = String(localized: "Sync the Sill Folder with Devices")
    /// Its footnote.
    public static let macFootnote = String(localized: "Keeps the Sill Folder in your home folder the same on this Mac and on each iPhone or iPad that turns on Sync the Sill Folder, while it’s connected. What’s deleted or replaced on one side goes to the Trash on the Mac, or to Removed from Sill Folder on the device. When both sides changed a file, both copies are kept.")
    /// The device's switch.
    public static let deviceSwitch = String(localized: "Sync the Sill Folder")

    /// What a round did, for the Mac's log: counts only, never a name.
    public static func roundLine(device: String, plan p: SyncPlan) -> String {
        if p.isEmpty { return "Sync: \(SafeText.label(device)) is in sync with the Sill Folder." }
        var parts: [String] = []
        func n(_ count: Int, _ one: String, _ many: String) { if count > 0 { parts.append(count == 1 ? "1 \(one)" : "\(count) \(many)") } }
        n(p.push.count, "file to the device", "files to the device")
        n(p.pull.count, "file from it", "files from it")
        func count(_ steps: [SyncStep], _ op: SyncStep.Op, folder: Bool) -> Int { steps.filter { $0.op == op.rawValue && $0.isFolder == folder }.count }
        n(count(p.mac, .remove, folder: false), "file to the Trash", "files to the Trash")
        n(count(p.mac, .remove, folder: true), "folder to the Trash", "folders to the Trash")
        n(count(p.device, .remove, folder: false), "file removed on the device", "files removed on the device")
        n(count(p.device, .remove, folder: true), "folder removed on the device", "folders removed on the device")
        n(count(p.mac, .make, folder: false), "folder made on this Mac", "folders made on this Mac")
        n(count(p.device, .make, folder: false), "folder made on the device", "folders made on the device")
        n(p.mac.filter { $0.op == SyncStep.Op.rename.rawValue }.count + p.device.filter { $0.op == SyncStep.Op.rename.rawValue }.count - p.conflicts,
          "rename", "renames")
        n(p.conflicts, "file changed on both sides, both kept", "files changed on both sides, both kept")
        return "Sync: \(SafeText.label(device)): " + parts.joined(separator: ", ") + "."
    }

    /// Why a listing was refused, for the Mac's log.
    public static func refusedLine(device: String, _ reason: FileReason) -> String {
        let why: String
        switch reason {
        case .off: why = "Sync the Sill Folder with Devices is off"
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
        /// The last round found nothing to do; `skipped` items left out (either side's), `unread` files and folders left
        /// out of it because they could not be read now (either side's: each syncs once it can); `folders`: folders inside it
        /// sync too (the Mac takes them).
        case inSync(skipped: Int, unread: Int = 0, folders: Bool = false)
        /// The Mac refused the round, why.
        case refused(String)
        /// The device's folder cannot be made or read, or its token: no listing goes until it can.
        case unreadable
    }

    public static func deviceLine(_ s: DeviceState, mac: String) -> String {
        let m = SafeText.label(mac)
        switch s {
        case .older: return String(localized: "Update Sill on \(m) to sync a folder.")
        case .macOff: return String(localized: "Turn on \(macSwitch) in Sill’s Settings on \(m).")
        case .off: return String(localized: "Keeps Files › Sill › Sill Folder the same as the Sill Folder on \(m) while connected.")
        case .waiting: return String(localized: "Files › Sill › Sill Folder syncs with \(m) while connected.")
        case .syncing: return String(localized: "Syncing with \(m)…")
        case .inSync(let skipped, let unread, let folders):
            var line = String(localized: "In sync with \(m).")
            if skipped > 0 {
                line += gapBetween + (folders
                    ? (skipped == 1 ? String(localized: "1 item is left out: links, aliases, packages, hidden files, files over 2 GB and folders more than 8 deep aren’t synced.")
                                    : String(localized: "\(skipped) items are left out: links, aliases, packages, hidden files, files over 2 GB and folders more than 8 deep aren’t synced."))
                    : (skipped == 1 ? String(localized: "1 item is left out: folders, links, aliases, hidden files and files over 2 GB aren’t synced.")
                                    : String(localized: "\(skipped) items are left out: folders, links, aliases, hidden files and files over 2 GB aren’t synced.")))
            }
            if unread > 0 {
                line += gapBetween + (unread == 1 ? String(localized: "1 item can’t be read now and syncs once it can.") : String(localized: "\(unread) items can’t be read now and sync once they can."))
            }
            return line
        case .refused(let reason):
            switch FileReason(rawValue: reason) {
            case .locked?: return String(localized: "\(m) is locked. The folder syncs once it’s unlocked.")
            case .notPaired?: return String(localized: "Pair with \(m) to sync the folder.")
            case .off?: return String(localized: "Turn on \(macSwitch) in Sill’s Settings on \(m).")
            case .cantRead?: return String(localized: "The Sill Folder on \(m) can’t be read now, so nothing syncs until it can.")
            case .tooMany?: return String(localized: "The Sill Folder here or on \(m) holds more than 1,000 items or 250 folders, so nothing syncs.")
            default: return String(localized: "Syncing with \(m)…")
            }
        case .unreadable: return String(localized: "The Sill Folder can’t be read now, so nothing syncs until it can.")
        }
    }

    /// The device's line in the order its state is read: older Mac, Mac's switch, its own, a session that is not paired
    /// (`paired` false: the Mac says so, or this device never paired with it), then the round.
    public static func deviceState(on: Bool, hostSync: Int?, hostVersion: String?, paired: Bool = true, syncs: Bool, running: Bool,
                                   lastRefusal: String?, skipped: Int?, unreadable: Bool = false, unread: Int = 0) -> DeviceState? {
        let folders = SyncPolicy.depth(peer: hostSync) > 1
        guard let hostSync else { return hostVersion == nil ? nil : .older }
        guard hostSync >= SyncPolicy.generation else { return .macOff }
        guard on else { return .off }
        guard paired else { return .refused(FileReason.notPaired.rawValue) }
        guard syncs else { return .waiting }
        if unreadable { return .unreadable }
        if let lastRefusal { return .refused(lastRefusal) }
        if running { return .syncing }
        if let skipped { return .inSync(skipped: skipped, unread: unread, folders: folders) }
        return .syncing
    }
}

/// Between two sentences joined into one line: a space in English, none in Chinese and Japanese. A name of its own: the checks
/// that compile this with PrivacyPolicy.swift would have two.
private var gapBetween: String {
    String(localized: "SentenceGap", defaultValue: " ", comment: "Between two sentences joined into one footnote: a space in English; empty in Chinese.")
}
