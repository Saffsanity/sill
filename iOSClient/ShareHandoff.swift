import Foundation

/// The extension publishes whole shares here. Only Sill takes one out, after the person chooses Send.
/// No dependency on UIKit or StreamProtocol so the same disk protocol runs in Tests/checks/share-handoff.
struct ShareHandoff {
    enum Failure: Error { case invalid, full }
    static let changed = "me.saffer.sill.shareInbox"
    static let maxFiles = 500, maxBytes: UInt64 = 100_000_000_000  // FilePolicy
    static let maxBatches = 32
    private static let manifest = "manifest.json"
    private static let fm = FileManager.default
    private let staging, pending: URL

    init(container: URL) throws {
        let root = container.appendingPathComponent("ShareInbox", isDirectory: true)
        staging = root.appendingPathComponent("staging", isDirectory: true)
        pending = root.appendingPathComponent("pending", isDirectory: true)
        for url in [root, staging, pending] {
            try Self.fm.createDirectory(at: url, withIntermediateDirectories: true)
            try Self.checkDirectory(url)
        }
        var folder = root, values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
    }

    private static func checkDirectory(_ url: URL) throws {
        guard try fm.attributesOfItem(atPath: url.path)[.type] as? FileAttributeType == .typeDirectory else {
            throw Failure.invalid
        }
    }

    /// Provider URLs are untrusted. Never copy a directory, a link or the contents of a remote URL.
    private static func size(_ url: URL) throws -> UInt64 {
        guard url.isFileURL, url.host == nil || url.host == "" || url.host == "localhost",
              url.user == nil, url.password == nil, url.port == nil, url.query == nil, url.fragment == nil,
              url.path.hasPrefix("/"), url.path == url.path(percentEncoded: false),
              !url.pathComponents.contains("..") else { throw Failure.invalid }
        let attributes = try fm.attributesOfItem(atPath: url.path)
        guard attributes[.type] as? FileAttributeType == .typeRegular,
              let bytes = attributes[.size] as? UInt64 else { throw Failure.invalid }
        return bytes
    }

    /// FileNames' 200-byte budget, including the number when two providers suggest the same name.
    static func name(_ suggested: String, taken: Set<String> = []) -> String {
        var leaf = String.UnicodeScalarView()
        for s in suggested.unicodeScalars {
            if s == "/" || s == "\\" { leaf.removeAll(); continue }
            switch s.properties.generalCategory {
            case .control, .format, .lineSeparator, .paragraphSeparator: continue
            default: leaf.append(s == ":" ? "-" : s)
            }
        }
        let trim = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "."))
        let clean = String(leaf).trimmingCharacters(in: trim).precomposedStringWithCanonicalMapping
        var stem = clean, ext = ""
        if let dot = clean.lastIndex(of: "."), clean[dot...].utf8.count <= 17 {
            stem = String(clean[..<dot])
            ext = String(clean[dot...])
        }
        var n = 1
        while true {
            let suffix = n == 1 ? "" : " \(n)"
            let budget = 200 - suffix.utf8.count - ext.utf8.count
            var base = "", used = 0
            for c in stem {
                used += String(c).utf8.count
                if used > budget { break }
                base.append(c)
            }
            if ext.isEmpty { base = base.trimmingCharacters(in: trim) }
            let candidate = (base.isEmpty ? "File" : base) + suffix + ext
            let key = candidate.lowercased()
            if key != manifest && !taken.contains(key) { return candidate }
            n += 1
        }
    }

    static func fits(count: Int, total: UInt64, adding bytes: UInt64) -> Bool {
        count < maxFiles && total <= maxBytes && bytes <= maxBytes - total
    }

    fileprivate struct Entry: Codable, Equatable {
        let name: String
        let bytes: UInt64
    }

    /// One writer, in selection order. A provider's temporary URL is valid only inside its callback.
    struct Draft {
        fileprivate let folder: URL
        fileprivate var files: [Entry] = []
        private var taken = Set<String>()
        private var total: UInt64 = 0

        fileprivate init(folder: URL) { self.folder = folder }

        mutating func add(_ url: URL, as suggested: String) throws {
            let bytes = try size(url)
            guard fits(count: files.count, total: total, adding: bytes) else { throw Failure.full }
            let name = ShareHandoff.name(suggested, taken: taken)
            let copy = folder.appendingPathComponent(name)
            try fm.copyItem(at: url, to: copy)
            guard try size(copy) == bytes else { throw Failure.invalid }
            files.append(Entry(name: name, bytes: bytes))
            taken.insert(name.lowercased())
            total += bytes
        }

        func cancel() { try? fm.removeItem(at: folder) }
    }

    func begin() throws -> Draft {
        guard try ids().count < Self.maxBatches else { throw Failure.full }
        let folder = staging.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try Self.fm.createDirectory(at: folder, withIntermediateDirectories: false)
        return Draft(folder: folder)
    }

    func cleanStaging(now: Date = Date()) throws {
        for name in try Self.fm.contentsOfDirectory(atPath: staging.path) where UUID(uuidString: name) != nil {
            let folder = staging.appendingPathComponent(name, isDirectory: true)
            guard let attrs = try? Self.fm.attributesOfItem(atPath: folder.path),
                  attrs[.type] as? FileAttributeType == .typeDirectory, let date = attrs[.modificationDate] as? Date,
                  now.timeIntervalSince(date) > 3600 else { continue }
            try? Self.fm.removeItem(at: folder)
        }
    }

    func commit(_ draft: Draft, now: Date = Date()) throws {
        guard !draft.files.isEmpty else { throw Failure.invalid }
        guard try ids().count < Self.maxBatches else { throw Failure.full }
        let stamp = String(format: "%016lld", Int64(now.timeIntervalSince1970 * 1_000_000))
        let target = pending.appendingPathComponent(stamp + "-" + draft.folder.lastPathComponent, isDirectory: true)
        try JSONEncoder().encode(draft.files).write(to: draft.folder.appendingPathComponent(Self.manifest), options: .atomic)
        try Self.fm.moveItem(at: draft.folder, to: target)
    }

    private func ids() throws -> [String] {
        try Self.fm.contentsOfDirectory(atPath: pending.path).filter { id in
            id.utf8.count == 53 && id.utf8.prefix(16).allSatisfy { (48...57).contains($0) }
                && id.dropFirst(16).first == "-" && UUID(uuidString: String(id.suffix(36))) != nil
        }.sorted()
    }

    struct Batch: Equatable {
        fileprivate let folder: URL
        fileprivate let files: [Entry]
        var isPending: Bool { fm.fileExists(atPath: folder.path) }
        var urls: [URL] { files.map { folder.appendingPathComponent($0.name) } }
    }

    private func read(_ folder: URL) throws -> Batch {
        try Self.checkDirectory(folder)
        let manifest = folder.appendingPathComponent(Self.manifest)
        guard try Self.size(manifest) <= 256 * 1024 else { throw Failure.invalid }
        let files = try JSONDecoder().decode([Entry].self, from: Data(contentsOf: manifest))
        guard (1...Self.maxFiles).contains(files.count) else { throw Failure.invalid }
        var contents = Set(try Self.fm.contentsOfDirectory(atPath: folder.path))
        guard contents.remove(Self.manifest) != nil, contents.count == files.count else { throw Failure.invalid }
        var seen = Set<String>(), total: UInt64 = 0
        for file in files {
            guard Self.fits(count: seen.count, total: total, adding: file.bytes),
                  file.name.utf8.count <= 200, Self.name(file.name).utf8.elementsEqual(file.name.utf8),
                  seen.insert(file.name.lowercased()).inserted, contents.remove(file.name) != nil,
                  try Self.size(folder.appendingPathComponent(file.name)) == file.bytes else { throw Failure.invalid }
            total += file.bytes
        }
        return Batch(folder: folder, files: files)
    }

    /// A damaged entry cannot hide later shares. Read only as far as the next question.
    func first() throws -> Batch? {
        for id in try ids() {
            if let batch = try? read(pending.appendingPathComponent(id, isDirectory: true)) { return batch }
        }
        return nil
    }

    /// Moving the directory claims every file in one operation. A second claim cannot find the source.
    func claim(_ batch: Batch, into outbox: URL) throws -> [URL] {
        guard try read(batch.folder) == batch else { throw Failure.invalid }
        try Self.fm.createDirectory(at: outbox, withIntermediateDirectories: true)
        try Self.checkDirectory(outbox)
        let destination = outbox.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try Self.fm.moveItem(at: batch.folder, to: destination)
        try? Self.fm.removeItem(at: destination.appendingPathComponent(Self.manifest))
        return batch.files.map { destination.appendingPathComponent($0.name) }
    }

    func discard(_ batch: Batch) throws {
        do { try Self.fm.removeItem(at: batch.folder) }
        catch CocoaError.fileNoSuchFile { }
    }
}
