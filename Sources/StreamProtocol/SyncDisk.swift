import Foundation
import CryptoKit

/// The Sill Folder on disk (docs/files-sync-plan.md §4, §6, §11), the same code on the Mac and the device: the folder's
/// listing (regular files and, in a round with folders, the folders inside it, by SyncPaths' rules; files hashed with a
/// cache keyed by inode, size and change times, so a time is only a cache key, never which copy is newer), its token,
/// and the steps a plan asks for, each done only if the item is still what the plan saw (a file's SHA-256, a folder's
/// SyncPaths.digest): a folder made, a rename, a removal, a received file moved into place.
///
/// Never outside the folder, never through a link: every path is SyncPaths.valid; every look is one that does not follow
/// a link; the listing goes into a folder only when the look saw a folder; every step reaches its item through the
/// folders on its way, each opened `O_DIRECTORY | O_NOFOLLOW` from the folder's own (`openParent`), and acts on it from
/// there (`openat`, `mkdirat`, `renameatx_np`, `unlinkat`), so a folder on the way swapped for a link fails the step. A
/// link, an alias (a Finder alias file, by its bytes), a package (SyncPaths.package) or a folder too deep is left out,
/// never read, followed, replaced or made; a received file that is an alias is never placed.
///
/// How it looks: on the Mac `lstat` (inode, size and change times, so a hash is read again only when one moved); on
/// the device FileManager's attributes of an item (its type, size and file number), because the stat family and file
/// dates are APIs the app's privacy manifest does not declare (ITMS-91053, Scripts/release-ios.sh): there every
/// listing reads every file again (no cache), and the folder's signature sees names, sizes and file numbers only.
///
/// Threading: none of its own; its owner calls it on one queue (FileHub's on the Mac, DeviceFiles' on the device), and the
/// device `rescue` at launch, before there is one.
public final class SyncDisk {
    /// The hidden file that holds the folder's token.
    public static let tokenName = ".sill-folder"
    /// The hidden folder received files are staged in (FileStore's, so a move into place is on one volume).
    public static let stagingName = ".Sill Incoming"

    /// What is at a path now.
    public enum State: Equatable, Sendable {
        /// Nothing (no file, no link, no folder).
        case none
        /// A regular file with this SHA-256.
        case file(String)
        /// Anything else: a link, a folder, an alias, something that cannot be read, an invalid path, a path whose
        /// folders are not all there.
        case other
    }

    /// What a look at a path sees, never through a link.
    private struct Meta: Hashable {
        enum Kind: Hashable { case file, folder, link, other }
        var kind: Kind
        var size: UInt64
        var ino: UInt64
        /// The change times and device (the Mac's `lstat`), the hash cache's key; nil where they are not read (the
        /// device): no cache then.
        var stamp: [Int64]?
    }

    /// A file's bytes as the listing reads them.
    private enum Read: Equatable { case sha(String), alias, unreadable }

    public let folder: URL
    /// Whether looks use `lstat` (the Mac); else FileManager's attributes (the device; the check runs both).
    private let useStat: Bool
    private var cache: [String: (stamp: [Int64], read: Read)] = [:]
    /// What the other side last put here, by item: its SHA-256 and when (`keepsOld`).
    private var came: [String: (sha256: String, at: Double)] = [:]
    /// TEST ONLY (the folder-sync check): what happens between `place`'s look at a file and its move.
    var beforeSwap: (() -> Void)?
    /// TEST ONLY (the folder-sync check): what happens while `place` reads the version that came out.
    var afterSwap: (() -> Void)?
    /// TEST ONLY (the folder-sync check): how the next name of an open folder is read, so a read can fail half way.
    var nextName: (UnsafeMutablePointer<DIR>) -> UnsafeMutablePointer<dirent>? = { readdir($0) }
    /// The folders the last whole listing saw, and those made since: `make` makes none past SyncPolicy.maxFolders.
    private var folders = 0

    public init(folder: URL, useStat: Bool = SyncDisk.statByDefault) {
        self.folder = folder.standardizedFileURL
        self.useStat = useStat
    }

    #if os(macOS)
    public static let statByDefault = true
    #else
    public static let statByDefault = false
    #endif

    /// What is at `path` (nil: nothing, or it cannot be looked at: `missing` says which).
    private func meta(_ path: String, missing: inout Bool) -> Meta? {
        missing = false
        #if os(macOS)
        if useStat {
            var st = stat()
            guard lstat(path, &st) == 0 else { missing = errno == ENOENT; return nil }
            let kind: Meta.Kind
            switch st.st_mode & S_IFMT {
            case S_IFREG: kind = .file
            case S_IFDIR: kind = .folder
            case S_IFLNK: kind = .link
            default: kind = .other
            }
            return Meta(kind: kind, size: UInt64(max(0, st.st_size)), ino: UInt64(st.st_ino),
                        stamp: [Int64(st.st_dev), Int64(st.st_mtimespec.tv_sec), Int64(st.st_mtimespec.tv_nsec),
                                Int64(st.st_ctimespec.tv_sec), Int64(st.st_ctimespec.tv_nsec)])
        }
        #endif
        let a: [FileAttributeKey: Any]
        do { a = try FileManager.default.attributesOfItem(atPath: path) } catch {
            missing = (error as? CocoaError)?.code == .fileReadNoSuchFile || (error as? CocoaError)?.code == .fileNoSuchFile
            return nil
        }
        let kind: Meta.Kind
        switch a[.type] as? FileAttributeType {
        case .typeRegular?: kind = .file
        case .typeDirectory?: kind = .folder
        case .typeSymbolicLink?: kind = .link
        default: kind = .other
        }
        return Meta(kind: kind, size: (a[.size] as? NSNumber)?.uint64Value ?? 0, ino: (a[.systemFileNumber] as? NSNumber)?.uint64Value ?? 0,
                    stamp: nil)
    }

    private func meta(_ path: String) -> Meta? { var m = false; return meta(path, missing: &m) }

    /// The names in folder `dir` (nil: the folder itself), in UTF-8 order; nil when it cannot be read to its end (its
    /// permissions, a read error, its volume gone). What it holds is then not known, which is never the same as nothing:
    /// until 2026-12-25 it read as emptied, and the other side's copies of all it held were removed. Read by `readdir`,
    /// whose end and whose failure errno tells apart (FileManager's listing does not say one that stopped half way).
    private func names(in dir: String?) -> [String]? {
        let fd = Darwin.open(dir.map(path) ?? folder.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { return nil }
        guard let stream = fdopendir(fd) else { Darwin.close(fd); return nil }
        defer { closedir(stream) }
        var found: [String] = []
        while true {
            errno = 0
            guard let entry = nextName(stream) else { break }
            let length = Int(entry.pointee.d_namlen)
            found.append(withUnsafeBytes(of: &entry.pointee.d_name) { String(decoding: $0.prefix(length), as: UTF8.self) })
        }
        guard errno == 0 else { return nil }
        return found.sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }
    }

    /// The full path of `rel` (valid: checked by every caller).
    private func path(_ rel: String) -> String { folder.path + "/" + rel }

    /// `rel`'s URL in the folder (the Trash and Removed from Sill Folder take URLs).
    public func url(_ rel: String) -> URL { URL(fileURLWithPath: path(rel), isDirectory: false) }

    /// `url` as a path inside the folder, nil when it is not inside it.
    public func relative(_ url: URL) -> String? {
        let p = url.standardizedFileURL.path, root = folder.path
        guard SyncPaths.inside(p, root) else { return nil }
        return SyncPaths.relative(p, to: root)
    }

    /// The folder `rel` is in, opened from the folder's own through each folder on the way, `O_DIRECTORY | O_NOFOLLOW`:
    /// -1 when one of them is not a real folder there (missing, a file, a link). The caller closes it.
    private func openParent(_ rel: String) -> Int32 {
        var fd = Darwin.open(folder.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { return -1 }
        for part in SyncPaths.parts(rel).dropLast() {
            let next = openat(fd, part, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            Darwin.close(fd)
            guard next >= 0 else { return -1 }
            fd = next
        }
        return fd
    }

    /// Whether every folder on `rel`'s way is a real folder there.
    private func parentsReal(_ rel: String) -> Bool {
        let fd = openParent(rel)
        guard fd >= 0 else { return false }
        Darwin.close(fd)
        return true
    }

    /// The folder, made if it is missing (0755, its parent too). It must be a folder, not a link to one.
    public func prepare() throws {
        if let m = meta(folder.path) {
            guard m.kind == .folder else { throw CocoaError(.fileWriteInvalidFileName) }
            return
        }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o755])
        guard meta(folder.path)?.kind == .folder else { throw CocoaError(.fileWriteInvalidFileName) }
    }

    /// The folder's token: read from `.sill-folder`, or written there new. A folder made anew, or replaced, has a new
    /// one (SyncIndex.adopt then forgets what was agreed). Nil when it can be neither read nor written.
    public func token() -> String? {
        let p = path(Self.tokenName)
        let fd = Darwin.open(p, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
        if fd >= 0 {
            defer { Darwin.close(fd) }
            var buf = [UInt8](repeating: 0, count: 64)
            let n = Darwin.read(fd, &buf, 64)
            if n > 0, let s = String(bytes: buf[0..<n], encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
               s.count >= 16, s.count <= 64, s.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" }) { return s }
            return nil
        }
        guard errno == ENOENT else { return nil }
        let made = UUID().uuidString
        let w = Darwin.open(p, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o644)
        guard w >= 0 else { return nil }
        defer { Darwin.close(w) }
        let bytes = Array(made.utf8)
        guard Darwin.write(w, bytes, bytes.count) == bytes.count else { return nil }
        return made
    }

    /// A folder's listing (`list`).
    public struct Listing: Equatable, Sendable {
        /// Its files, and in a round with folders its folders (each before what it holds), as the other side is told.
        public var entries: [SyncEntry] = []
        /// Items left out by the rules (links, aliases, packages, folders too deep or in a round without folders, names
        /// Sill would change, case twins, over SyncPolicy.maxFileBytes), each counted once (what a left-out folder
        /// holds is not looked at); hidden ones are not counted: they are never the person's to sync.
        public var skipped = 0
        /// Items that are the folder's to sync but could not be read now (another app writing, a file protected while
        /// the device is locked, a file or folder whose permissions were lost, a read error): a folder counts once.
        public var unreadable = 0
        /// The items that are there but left out of this round: each file over SyncPolicy.maxFileBytes (counted in
        /// `skipped`), and each file or folder that could not be read now (`unreadable`), a folder with all it holds.
        /// The planner leaves them, and the other side's copy of each, as they are (SyncPlanner.plan's `held`): an item
        /// missing from `entries` alone would read as deleted.
        public var held: [String] = []
        /// How many folders it lists.
        public var folders = 0
        /// More than SyncPolicy.maxEntries items or SyncPolicy.maxFolders folders: which of them are listed would shift
        /// with each new one.
        public var overflow = false
        /// The folder itself could not be read to its end now: nothing it holds is known.
        public var unknown = false

        /// Whether the listing says every item the folder syncs, or holds it back by name (`held`). One that does not
        /// is never sent or planned from: an item missing from it would read as deleted.
        public var complete: Bool { !overflow && !unknown }
    }

    /// The folder's items as the other side is told (SyncEntry), what was left out, and whether that is all of them
    /// (`Listing.complete`), for a round of `depth` (1: the top level alone, folders left out as items). A folder is
    /// listed, then what it holds, in UTF-8 order; at most SyncPolicy.maxEntries items and SyncPolicy.maxFolders
    /// folders; a file over SyncPolicy.maxFileBytes, and a file or folder that cannot be read now, is named in `held`
    /// instead of listed. What cannot be read is not known, never empty and never deleted.
    public func list(depth: Int = 1) -> Listing {
        let depth = min(max(depth, 1), SyncPaths.maxDepth)
        var l = Listing()
        var live = Set<String>()
        /// Lists folder `dir` (nil: the folder itself) at `level` parts; true when it holds something left out, nil when
        /// it cannot be read (nothing of it listed then).
        func walk(_ dir: String?, level: Int) -> Bool? {
            guard let names = self.names(in: dir) else { return nil }
            var keys = Set<String>()
            var leftOut = false
            for name in names where name.utf8.first != UInt8(ascii: ".") {
                if l.overflow { break }
                let rel = SyncPaths.join(dir, name)
                var missing = false
                let look = meta(path(rel), missing: &missing)
                if look == nil, !missing, SyncPaths.valid(rel, depth: level + 1) {
                    // There, but not to be looked at now (its folder's permissions, a read error).
                    guard l.entries.count + l.held.count < SyncPolicy.maxEntries else { l.overflow = true; break }
                    l.unreadable += 1; l.held.append(rel); leftOut = true
                    continue
                }
                guard SyncPaths.valid(rel, depth: level + 1), let m = look, m.kind == .file || m.kind == .folder,
                      keys.insert(SyncNames.key(name)).inserted else { l.skipped += 1; leftOut = true; continue }
                if m.kind == .folder {
                    guard SyncPaths.validFolder(rel, depth: depth) else { l.skipped += 1; leftOut = true; continue }
                    guard l.entries.count + l.held.count < SyncPolicy.maxEntries, l.folders < SyncPolicy.maxFolders else { l.overflow = true; break }
                    let index = l.entries.count
                    l.entries.append(.folder(rel))
                    l.folders += 1
                    guard let inside = walk(rel, level: level + 1) else {
                        // Held back whole: neither listed nor, by its absence, gone.
                        l.entries.remove(at: index)
                        l.unreadable += 1; l.held.append(rel); leftOut = true
                        continue
                    }
                    if inside { l.entries[index].leftOut = true }
                    continue
                }
                guard l.entries.count + l.held.count < SyncPolicy.maxEntries else { l.overflow = true; break }
                guard m.size <= SyncPolicy.maxFileBytes else { l.skipped += 1; l.held.append(rel); leftOut = true; continue }
                switch read(rel, m) {
                case .sha(let sha):
                    live.insert(rel)
                    l.entries.append(SyncEntry(name: rel, size: m.size, sha256: sha))
                case .alias:
                    live.insert(rel)
                    l.skipped += 1; leftOut = true
                case .unreadable:
                    l.unreadable += 1; l.held.append(rel); leftOut = true
                }
            }
            return leftOut
        }
        l.unknown = walk(nil, level: 0) == nil
        if depth == SyncPaths.maxDepth, !l.unknown {
            // One that stopped at its limit saw its first items alone: what it did not come to is not gone. Forgotten, the files
            // past the limit were read again at every listing once `readAhead` had read them (a device asks every 30 s then).
            if !l.overflow { cache = cache.filter { live.contains($0.key) } }
            folders = l.folders
        }
        return l
    }

    /// What a read-ahead has read (`readAhead`): each file once, so one that keeps changing or never reads ends it all the same.
    public struct Ahead: Sendable {
        fileprivate var tried = Set<String>()
        public init() {}
    }

    /// Hashes files the cache does not have yet, for about `seconds` and one file at least, and says whether none is left:
    /// `list` then finds them read. Only where there is a cache (the Mac): tens of gigabytes put into the folder at once
    /// would else be read in one go, and nothing else on the owner's queue would run meanwhile. What cannot be read is
    /// passed over here; `list` says so.
    public func readAhead(_ ahead: inout Ahead, depth: Int, seconds: Double) -> Bool {
        guard useStat else { return true }
        let end = ProcessInfo.processInfo.systemUptime + seconds
        var read = 0, seen = 0
        /// False: the time is up.
        func walk(_ dir: String?, level: Int) -> Bool {
            for name in ((try? FileManager.default.contentsOfDirectory(atPath: dir.map(path) ?? folder.path)) ?? []).sorted() where name.utf8.first != UInt8(ascii: ".") {
                seen += 1
                guard seen <= 2 * SyncPolicy.maxEntries else { return true }       // more than a listing takes: it reads none of it
                let rel = SyncPaths.join(dir, name)
                guard SyncPaths.valid(rel, depth: level + 1), let m = meta(path(rel)) else { continue }
                if m.kind == .folder, SyncPaths.validFolder(rel, depth: depth) {
                    guard walk(rel, level: level + 1) else { return false }
                } else if m.kind == .file, m.size <= SyncPolicy.maxFileBytes, !ahead.tried.contains(rel), !cached(rel, m) {
                    guard read == 0 || ProcessInfo.processInfo.systemUptime < end else { return false }
                    ahead.tried.insert(rel)
                    _ = self.read(rel, m)
                    read += 1
                }
            }
            return true
        }
        return walk(nil, level: 0)
    }

    /// Whether the cache has the hash of file `rel` as `m` sees it.
    private func cached(_ rel: String, _ m: Meta) -> Bool {
        guard let stamp = m.stamp, let c = cache[rel] else { return false }
        return c.stamp == stamp + [Int64(bitPattern: m.ino), Int64(bitPattern: m.size)]
    }

    /// A cheap fingerprint of the folder (paths, inodes, sizes, change times; no file read) to SyncPaths.maxDepth: a side
    /// looks at it every SyncPolicy.lookEvery seconds and lists only when it moved.
    public func signature() -> Int {
        var h = Hasher()
        var seen = 0
        func walk(_ dir: String?, level: Int) {
            guard let names = self.names(in: dir) else { h.combine(false); return }      // so it moves once it can be read
            for name in names where name.utf8.first != UInt8(ascii: ".") {
                seen += 1
                guard seen <= 2 * SyncPolicy.maxEntries + 1 else { return }
                let rel = SyncPaths.join(dir, name)
                guard SyncPaths.valid(rel, depth: level + 1), let m = meta(path(rel)) else { h.combine(name); continue }
                h.combine(rel); h.combine(m)
                if m.kind == .folder, SyncPaths.validFolder(rel, depth: SyncPaths.maxDepth) { walk(rel, level: level + 1) }
            }
        }
        walk(nil, level: 0)
        return h.finalize()
    }

    /// What is at `rel` now (on a volume that ignores case, a path of the same key).
    public func state(_ rel: String) -> State {
        guard SyncPaths.valid(rel, depth: SyncPaths.maxDepth), parentsReal(rel) else { return .other }
        var missing = false
        guard let m = meta(path(rel), missing: &missing) else { return missing ? .none : .other }
        guard m.kind == .file, case .sha(let sha) = read(rel, m) else { return .other }
        return .file(sha)
    }

    /// What folder `rel` holds now, as SyncPaths.digest reads it (the same rules as the listing's): nil when it is not a
    /// real folder there, or it holds anything Sill leaves out but hidden items (a link, an alias, a package, a folder
    /// too deep, a case twin, a file too big), or more than SyncPolicy.maxEntries items, or it, a folder in it or a file
    /// cannot be read now.
    public func folderDigest(_ rel: String) -> String? {
        guard SyncPaths.validFolder(rel, depth: SyncPaths.maxDepth), parentsReal(rel), meta(path(rel))?.kind == .folder else { return nil }
        var items: [(path: String, sha256: String?)] = []
        var clean = true
        func walk(_ dir: String) {
            guard let names = self.names(in: dir) else { clean = false; return }
            var keys = Set<String>()
            for name in names where name.utf8.first != UInt8(ascii: ".") {
                guard clean, items.count <= SyncPolicy.maxEntries else { clean = false; return }
                let r = SyncPaths.join(dir, name)
                guard SyncPaths.valid(r, depth: SyncPaths.maxDepth), let m = meta(path(r)), keys.insert(SyncNames.key(name)).inserted else { clean = false; return }
                switch m.kind {
                case .folder:
                    guard SyncPaths.validFolder(r, depth: SyncPaths.maxDepth) else { clean = false; return }
                    items.append((SyncPaths.relative(r, to: rel), nil))
                    walk(r)
                case .file:
                    guard m.size <= SyncPolicy.maxFileBytes, case .sha(let sha) = read(r, m) else { clean = false; return }
                    items.append((SyncPaths.relative(r, to: rel), sha))
                default:
                    clean = false; return
                }
            }
        }
        walk(rel)
        return clean ? SyncPaths.digest(items) : nil
    }

    /// Whether `rel` is now what a step on it names: a file of SHA-256 `sha256`, or a folder (`folder`) that holds
    /// what digest `sha256` says.
    private func holds(_ rel: String, _ sha256: String, folder isFolder: Bool) -> Bool {
        isFolder ? folderDigest(rel) == sha256 : state(rel) == .file(sha256)
    }

    /// The cache's entries for `rel` and all under it forgotten.
    private func forget(_ rel: String) {
        cache = cache.filter { $0.key != rel && !SyncPaths.inside($0.key, rel) }
    }

    /// Folder `rel` made, in a folder that is there (a plan makes the folders on the way first): only a valid folder
    /// path that is not a package, never past SyncPolicy.maxFolders. True when it is there now (made, or one already).
    @discardableResult
    public func make(_ rel: String) -> Bool {
        guard SyncPaths.validFolder(rel, depth: SyncPaths.maxDepth) else { return false }
        let pfd = openParent(rel)
        guard pfd >= 0 else { return false }
        defer { Darwin.close(pfd) }
        if meta(path(rel))?.kind == .folder { return true }
        guard folders < SyncPolicy.maxFolders, mkdirat(pfd, SyncPaths.last(rel), 0o755) == 0 else { return false }
        folders += 1
        return true
    }

    /// `name` renamed `to` (a file, or a folder with all it holds: `folder`), only if `name` is still what `sha256` says
    /// (SyncPaths.digest for a folder), nothing is at `to`, and `to` is not inside it. Never onto anything
    /// (RENAME_EXCL).
    @discardableResult
    public func rename(_ name: String, to: String, sha256: String, folder isFolder: Bool = false) -> Bool {
        guard isFolder ? SyncPaths.validFolder(to, depth: SyncPaths.maxDepth) : SyncPaths.valid(to, depth: SyncPaths.maxDepth),
              SyncPaths.key(name) != SyncPaths.key(to), !SyncPaths.inside(SyncPaths.key(to), SyncPaths.key(name)),
              holds(name, sha256, folder: isFolder), state(to) == .none else { return false }
        let from = openParent(name), into = openParent(to)
        defer { if from >= 0 { Darwin.close(from) }; if into >= 0 { Darwin.close(into) } }
        guard from >= 0, into >= 0, renameatx_np(from, SyncPaths.last(name), into, SyncPaths.last(to), UInt32(RENAME_EXCL)) == 0 else { return false }
        forget(name)
        return true
    }

    /// `name` out of the folder by `away` (the Mac's Trash, the device's Removed from Sill Folder, a test host's own
    /// folder), only if it is still what `sha256` says: a file of that SHA-256, or a folder (`folder`) that holds what
    /// that digest says, which goes whole.
    @discardableResult
    public func remove(_ name: String, sha256: String, folder isFolder: Bool = false, away: (URL) throws -> Void) -> Bool {
        guard holds(name, sha256, folder: isFolder) else { return false }
        do { try away(url(name)) } catch { return false }
        forget(name)
        return true
    }

    /// Folder `name`, whose items this round's renames moved out, removed if it holds what `sha256` says (nothing, but
    /// hidden items): deleted when it is empty (nothing in it to keep), else by `away`.
    @discardableResult
    public func prune(_ name: String, sha256: String, away: (URL) throws -> Void) -> Bool {
        guard holds(name, sha256, folder: true) else { return false }
        let pfd = openParent(name)
        guard pfd >= 0 else { return false }
        defer { Darwin.close(pfd) }
        if unlinkat(pfd, SyncPaths.last(name), AT_REMOVEDIR) != 0 {
            do { try away(url(name)) } catch { return false }
        }
        forget(name)
        return true
    }

    /// One of a plan's steps on this side (the Mac's own, or the device's), by its op: false when it was not done (the
    /// item changed since the listing, or the step is not one this side does). `send` is the caller's.
    @discardableResult
    public func apply(_ s: SyncStep, away: (URL) throws -> Void) -> Bool {
        switch s.knownOp {
        case .make?: return make(s.name)
        case .rename?: return s.to.map { rename(s.name, to: $0, sha256: s.sha256, folder: s.isFolder) } ?? false
        case .remove?: return remove(s.name, sha256: s.sha256, folder: s.isFolder, away: away)
        case .prune?: return s.isFolder && prune(s.name, sha256: s.sha256, away: away)
        case .send?, nil: return false
        }
    }

    /// A received file, whole and checked, moved from `staged` to `name` in the folder: only if what is there is what
    /// the plan saw (`base` nil: nothing; else a regular file of that SHA-256), its folder is there, and it is not an
    /// alias. With nothing there the move never replaces anything (RENAME_EXCL); with a file there, the move replaces
    /// that file, never what a link points to. False: left for the next round (the caller deletes `staged`).
    ///
    /// The version it replaces goes out by `away`, under its own name, as a removed file does (2026-12-21: until then it
    /// was lost), unless it is a step of one edit on the other side (`keepsOld`; `sha256`, the new file's, is remembered for
    /// that) and is deleted. Kept or not, the two change places in one move (RENAME_SWAP), so the folder never lacks the file,
    /// and what came out must be the version the plan saw: one saved here in that moment goes back, and the round after sees
    /// it. Saved here once more while that was read, the newest stays and the one before it goes out by `away`. Meanwhile what is
    /// not in the folder stands in one of its own beside `staged` (`setAside`), for `rescue`. A volume that cannot swap
    /// replaces, as before.
    public func place(_ staged: URL, as name: String, base: String?, sha256: String? = nil, away: ((URL) throws -> Void)? = nil,
                      at time: Double = ProcessInfo.processInfo.systemUptime) -> Bool {
        guard SyncPaths.valid(name, depth: SyncPaths.maxDepth), !Self.isAlias(staged) else { return false }
        let now = state(name)
        if let base { guard now == .file(base) else { return false } } else { guard now == .none else { return false } }
        let pfd = openParent(name)
        guard pfd >= 0 else { return false }
        defer { Darwin.close(pfd) }
        let last = SyncPaths.last(name)
        func move(_ from: URL, _ flags: Int32) -> Bool { renameatx_np(AT_FDCWD, from.path, pfd, last, UInt32(flags)) == 0 }
        let done: Bool
        if let base {
            guard let aside = Self.setAside(staged, named: last) else { return false }
            beforeSwap?()
            let keep = keepsOld(name, base, at: time) ? away : nil
            var ours = false        // whether what is left aside is a version saved here
            if move(aside, RENAME_SWAP) {
                afterSwap?()
                done = Self.sha256(of: aside) == base && (keep.map { (try? $0(aside)) != nil } ?? (unlink(aside.path) == 0))
                if !done {
                    let back = move(aside, RENAME_SWAP), left = Self.sha256(of: aside)
                    if let sha256, let away, left != sha256 {       // not known to be the received file: a version saved here
                        if back, left != nil { _ = move(aside, RENAME_SWAP) }
                        ours = true
                        try? away(aside)
                    }
                }
            } else { done = errno == ENOTSUP && move(aside, 0) }
            if !done, !ours { _ = Darwin.rename(aside.path, staged.path) }
            rmdir(aside.deletingLastPathComponent().path)       // it stays while it holds a version that could not go out
        } else {
            beforeSwap?()
            done = move(staged, RENAME_EXCL)
        }
        guard done else { return false }
        forget(name)
        came = came.filter { time - $0.value.at < Self.oneEdit }
        came[SyncPaths.key(name)] = sha256.map { ($0, time) }
        return true
    }

    /// How long a version that came from the other side must have stood here to be kept once that side changes it again.
    public static let oneEdit: Double = 600

    /// Whether the version of `name` with SHA-256 `base` is kept when the other side's replaces it: always, but for one that
    /// itself came from there under `oneEdit` ago, a step of an edit going on over there (a document that saves itself every
    /// half minute would else leave a hundred versions an hour here). What was made or changed here is always kept.
    private func keepsOld(_ name: String, _ base: String, at time: Double) -> Bool {
        guard let c = came[SyncPaths.key(name)], c.sha256 == base else { return true }
        return time - c.at >= Self.oneEdit
    }

    /// What the name of a folder that `setAside` makes begins with.
    private static let asidePrefix = "old-"

    /// The file at `url` moved into a folder of its own beside it, as `name`, where it changes places with the version it
    /// replaces: so that version has its own name where it goes, and a Sill that ends before it went there finds it (`rescue`).
    private static func setAside(_ url: URL, named name: String) -> URL? {
        let folder = url.deletingLastPathComponent().appendingPathComponent(asidePrefix + UUID().uuidString, isDirectory: true)
        guard mkdir(folder.path, 0o700) == 0 else { return nil }
        let named = folder.appendingPathComponent(name)
        guard Darwin.rename(url.path, named.path) == 0 else { rmdir(folder.path); return nil }
        return named
    }

    /// What `place` had set aside in `staging` when Sill ended in the middle of it (a crash, a quit), or could not put away:
    /// out by `away`, never deleted, for it may be a version made here that is nowhere else. (Ended just before the two
    /// changed places, it is the received file, which the next round brings again.) What cannot go now stays for the next
    /// time. A link is not taken for such a folder. Returns how many went. Not while `place` runs.
    @discardableResult
    public static func rescue(in staging: URL, by away: (URL) throws -> Void) -> Int {
        let fm = FileManager.default
        func isFolder(_ url: URL) -> Bool { (try? fm.attributesOfItem(atPath: url.path))?[.type] as? FileAttributeType == .typeDirectory }
        guard isFolder(staging) else { return 0 }
        var gone = 0
        for name in (try? fm.contentsOfDirectory(atPath: staging.path)) ?? [] where name.hasPrefix(asidePrefix) {
            let folder = staging.appendingPathComponent(name, isDirectory: true)
            guard isFolder(folder) else { continue }
            for item in (try? fm.contentsOfDirectory(atPath: folder.path)) ?? [] where (try? away(folder.appendingPathComponent(item))) != nil { gone += 1 }
            rmdir(folder.path)
        }
        return gone
    }

    /// File `rel` opened for reading, never through a link on its way or at its end; -1 when it cannot be.
    public func open(_ rel: String) -> Int32 {
        guard SyncPaths.valid(rel, depth: SyncPaths.maxDepth) else { return -1 }
        let pfd = openParent(rel)
        guard pfd >= 0 else { return -1 }
        defer { Darwin.close(pfd) }
        return openat(pfd, SyncPaths.last(rel), O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
    }

    /// A file in the folder by its URL (a transfer's source), as `open`.
    public func open(url: URL) -> Int32 { relative(url).map(open) ?? -1 }

    /// Where a removed item goes on a side without a Trash: `folder`, under a free name (FileNames.unique), made if
    /// missing. The device's Removed from Sill Folder; a test host's own.
    public static func moveAway(_ url: URL, into folder: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        guard let name = FileNames.unique(url.lastPathComponent, taken: { n in
            (try? fm.attributesOfItem(atPath: folder.appendingPathComponent(n).path)) != nil
        }) else { throw CocoaError(.fileWriteFileExists) }
        guard renamex_np(url.path, folder.appendingPathComponent(name).path, UInt32(RENAME_EXCL)) == 0 else {
            throw CocoaError(.fileWriteUnknown)
        }
    }

    /// `rel`'s bytes, from the cache when its inode, size and change times are those seen (the Mac); else read through
    /// `open` (on the Mac only if the file opened is the one `lstat` saw): its SHA-256, or an alias.
    private func read(_ rel: String, _ m: Meta) -> Read {
        let key = m.stamp.map { $0 + [Int64(bitPattern: m.ino), Int64(bitPattern: m.size)] }
        if let key, let c = cache[rel], c.stamp == key { return c.read }
        let fd = open(rel)
        guard fd >= 0 else { return .unreadable }
        defer { Darwin.close(fd) }
        #if os(macOS)
        if useStat {
            var fst = stat()
            guard fstat(fd, &fst) == 0, UInt64(fst.st_ino) == m.ino, fst.st_dev == Int32(truncatingIfNeeded: m.stamp?.first ?? 0) else { return .unreadable }
        }
        #endif
        guard let (sha, alias) = Self.hash(fd: fd) else { return .unreadable }
        let r: Read = alias ? .alias : .sha(sha)
        if let key { cache[rel] = (key, r) }
        return r
    }

    /// Whether bytes start as a Finder alias file's do: a bookmark ("book", 4 bytes, "mark").
    public static func aliasBytes(_ b: some Collection<UInt8>) -> Bool {
        let a = Array(b.prefix(12))
        return a.count == 12 && a[0..<4] == [0x62, 0x6F, 0x6F, 0x6B] && a[8..<12] == [0x6D, 0x61, 0x72, 0x6B]
    }

    /// Whether the file at `url` is an alias (its first bytes).
    public static func isAlias(_ url: URL) -> Bool {
        let fd = Darwin.open(url.path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { return false }
        defer { Darwin.close(fd) }
        var buf = [UInt8](repeating: 0, count: 12)
        return Darwin.read(fd, &buf, 12) == 12 && aliasBytes(buf)
    }

    /// The SHA-256 of what `fd` reads to its end, base64url, and whether it starts as an alias does; nil on a read error.
    static func hash(fd: Int32) -> (String, Bool)? {
        var h = SHA256()
        var buf = [UInt8](repeating: 0, count: 1 << 20)
        var head: [UInt8] = []
        while true {
            let n = Darwin.read(fd, &buf, buf.count)
            if n < 0 { if errno == EINTR { continue }; return nil }
            if n == 0 { break }
            if head.count < 12 { head += buf[0..<min(n, 12 - head.count)] }
            h.update(data: buf[0..<n])
        }
        return (Base64URL.encode(Data(h.finalize())), aliasBytes(head))
    }

    /// The SHA-256 of what `fd` reads to its end, base64url; nil on a read error.
    public static func sha256(fd: Int32) -> String? { hash(fd: fd)?.0 }

    /// The SHA-256 of the regular file at `url`, never through a link; nil for anything else or on a read error.
    private static func sha256(of url: URL) -> String? {
        let fd = Darwin.open(url.path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK)
        guard fd >= 0 else { return nil }
        defer { Darwin.close(fd) }
        return sha256(fd: fd)
    }
}
