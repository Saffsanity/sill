import Foundation
import CryptoKit

/// The Sill Folder on disk (docs/files-sync-plan.md §4, §6), the same code on the Mac and the device: the folder's
/// listing (regular files only, by SyncNames' rules, hashed with a cache keyed by inode, size and change times, so a
/// time is only a cache key, never which copy is newer), its token, and the steps a plan asks for, each done only if
/// the file is still what the plan saw (its SHA-256 now): a rename, a removal, a received file moved into place.
/// Every name is one component inside the folder (SyncNames.valid), every look is one that does not follow a link, every
/// open `O_NOFOLLOW`: a link or a folder in the folder is left out, never read, followed or replaced.
///
/// How it looks: on the Mac `lstat` (inode, size and change times, so a hash is read again only when one moved); on
/// the device FileManager's attributes of an item (its type, size and file number), because the stat family and file
/// dates are APIs the app's privacy manifest does not declare (ITMS-91053, Scripts/release-ios.sh): there every
/// listing reads every file again (no cache), and the folder's signature sees names, sizes and file numbers only.
///
/// Threading: none of its own; its owner calls it on one queue (FileHub's on the Mac, DeviceFiles' on the device).
public final class SyncDisk {
    /// The hidden file that holds the folder's token.
    public static let tokenName = ".sill-folder"
    /// The hidden folder received files are staged in (FileStore's, so a move into place is on one volume).
    public static let stagingName = ".Sill Incoming"

    /// What is at a name now.
    public enum State: Equatable, Sendable {
        /// Nothing (no file, no link, no folder).
        case none
        /// A regular file with this SHA-256.
        case file(String)
        /// Anything else: a link, a folder, something that cannot be read, an invalid name.
        case other
    }

    /// What a look at a name sees, never through a link.
    private struct Meta: Hashable {
        enum Kind: Hashable { case file, folder, link, other }
        var kind: Kind
        var size: UInt64
        var ino: UInt64
        /// The change times and device (the Mac's `lstat`), the hash cache's key; nil where they are not read (the
        /// device): no cache then.
        var stamp: [Int64]?
    }

    public let folder: URL
    /// Whether looks use `lstat` (the Mac); else FileManager's attributes (the device; the check runs both).
    private let useStat: Bool
    private var cache: [String: (stamp: [Int64], sha: String)] = [:]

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

    private func path(_ name: String) -> String { folder.appendingPathComponent(name, isDirectory: false).path }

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
        /// Its files as the other side is told, in name order.
        public var entries: [SyncEntry] = []
        /// Items left out by the rules (folders, links, names Sill would change, case twins, over SyncPolicy.maxFileBytes);
        /// hidden ones are not counted: they are never the person's to sync.
        public var skipped = 0
        /// Files that are the folder's to sync but could not be read now (another app writing, a file protected while
        /// the device is locked).
        public var unreadable = 0
        /// The files that are there but left out of this round: each over SyncPolicy.maxFileBytes (counted in
        /// `skipped`) or that could not be read now (`unreadable`). The planner leaves them, and the other side's copy
        /// of each, as they are (SyncPlanner.plan's `held`): a file missing from `entries` alone would read as deleted.
        public var held: [String] = []
        /// More than SyncPolicy.maxEntries files: which of them are listed would shift with each new one.
        public var overflow = false

        /// Whether the listing says every file the folder syncs, or holds it back by name (`held`). One that does not
        /// is never sent or planned from: a file missing from it would read as deleted.
        public var complete: Bool { !overflow }
    }

    /// The folder's files as the other side is told (SyncEntry), in name order, what was left out, and whether that is
    /// all of them (`Listing.complete`). Regular files only, valid names, one name for each key, SyncPolicy.maxEntries in
    /// all; one over SyncPolicy.maxFileBytes, or that cannot be read now, is named in `held` instead of listed.
    public func list() -> Listing {
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [])
            .sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }
        var l = Listing()
        var keys = Set<String>()
        var live = Set<String>()
        for name in names where !name.hasPrefix(".") {
            guard SyncNames.valid(name), let m = meta(path(name)), m.kind == .file,
                  keys.insert(SyncNames.key(name)).inserted else { l.skipped += 1; continue }
            guard l.entries.count + l.held.count < SyncPolicy.maxEntries else { l.overflow = true; continue }
            guard m.size <= SyncPolicy.maxFileBytes else { l.skipped += 1; l.held.append(name); continue }
            guard let sha = hash(name, m) else { l.unreadable += 1; l.held.append(name); continue }
            live.insert(name)
            l.entries.append(SyncEntry(name: name, size: m.size, sha256: sha))
        }
        cache = cache.filter { live.contains($0.key) }
        return l
    }

    /// A cheap fingerprint of the folder (names, inodes, sizes, change times; no file read): a side looks at it every
    /// SyncPolicy.lookEvery seconds and lists only when it moved.
    public func signature() -> Int {
        var h = Hasher()
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted()
        for name in names where !name.hasPrefix(".") {
            guard let m = meta(path(name)) else { continue }
            h.combine(name); h.combine(m)
        }
        return h.finalize()
    }

    /// What is at `name` now (on a volume that ignores case, a name of the same key).
    public func state(_ name: String) -> State {
        guard SyncNames.valid(name) else { return .other }
        var missing = false
        guard let m = meta(path(name), missing: &missing) else { return missing ? .none : .other }
        guard m.kind == .file, let sha = hash(name, m) else { return .other }
        return .file(sha)
    }

    /// `name` renamed `to`, only if `name` is a regular file whose SHA-256 is `sha256` and nothing is at `to`.
    @discardableResult
    public func rename(_ name: String, to: String, sha256: String) -> Bool {
        guard SyncNames.valid(to), SyncNames.key(name) != SyncNames.key(to), state(name) == .file(sha256), state(to) == .none else { return false }
        guard renamex_np(path(name), path(to), UInt32(RENAME_EXCL)) == 0 else { return false }
        cache[name] = nil
        return true
    }

    /// `name` out of the folder by `away` (the Mac's Trash, the device's Removed from Sill Folder, a test host's own
    /// folder), only if it is a regular file whose SHA-256 is `sha256`.
    @discardableResult
    public func remove(_ name: String, sha256: String, away: (URL) throws -> Void) -> Bool {
        guard state(name) == .file(sha256) else { return false }
        do { try away(folder.appendingPathComponent(name, isDirectory: false)) } catch { return false }
        cache[name] = nil
        return true
    }

    /// A received file, whole and checked, moved from `staged` to `name` in the folder: only if what is there is what
    /// the plan saw (`base` nil: nothing; else a regular file of that SHA-256). With nothing there the move never
    /// replaces anything (RENAME_EXCL); with a file there, the move replaces that file, never what a link points to.
    /// False: left for the next round (the caller deletes `staged`).
    public func place(_ staged: URL, as name: String, base: String?) -> Bool {
        guard SyncNames.valid(name) else { return false }
        let now = state(name)
        let ok: Bool
        if let base {
            guard now == .file(base) else { return false }
            ok = Darwin.rename(staged.path, path(name)) == 0
        } else {
            guard now == .none else { return false }
            ok = renamex_np(staged.path, path(name), UInt32(RENAME_EXCL)) == 0
        }
        if ok { cache[name] = nil }
        return ok
    }

    /// Where a removed file goes on a side without a Trash: `folder`, under a free name (FileNames.unique), made if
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

    /// `name`'s SHA-256 (base64url), from the cache when its inode, size and change times are those seen (the Mac);
    /// else read through `O_NOFOLLOW` (on the Mac only if the file opened is the one `lstat` saw).
    private func hash(_ name: String, _ m: Meta) -> String? {
        let key = m.stamp.map { $0 + [Int64(bitPattern: m.ino), Int64(bitPattern: m.size)] }
        if let key, let c = cache[name], c.stamp == key { return c.sha }
        let fd = Darwin.open(path(name), O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { return nil }
        defer { Darwin.close(fd) }
        #if os(macOS)
        if useStat {
            var fst = stat()
            guard fstat(fd, &fst) == 0, UInt64(fst.st_ino) == m.ino, fst.st_dev == Int32(truncatingIfNeeded: m.stamp?.first ?? 0) else { return nil }
        }
        #endif
        guard let sha = Self.sha256(fd: fd) else { return nil }
        if let key { cache[name] = (key, sha) }
        return sha
    }

    /// The SHA-256 of what `fd` reads to its end, base64url; nil on a read error.
    public static func sha256(fd: Int32) -> String? {
        var h = SHA256()
        var buf = [UInt8](repeating: 0, count: 1 << 20)
        while true {
            let n = Darwin.read(fd, &buf, buf.count)
            if n < 0 { if errno == EINTR { continue }; return nil }
            if n == 0 { break }
            h.update(data: buf[0..<n])
        }
        return Base64URL.encode(Data(h.finalize()))
    }
}
