import Foundation

/// The file in which Sill counts how often it opened itself again, stuck (Reopener) or crashed (CrashReopen): one count for
/// both, so that together they come to ReopenPolicy.most in an hour at most. What a line of it says is ReopenPolicy.Record's.
enum ReopenCount {
    static func file(in folder: URL) -> URL { folder.appendingPathComponent("reopenings") }

    static func records(in folder: URL) -> [ReopenPolicy.Record] { ReopenPolicy.records(read(file(in: folder), most: 4096) ?? "") }

    /// One more, on the disk before this returns true.
    static func remember(_ r: ReopenPolicy.Record, in folder: URL) -> Bool {
        guard write(ReopenPolicy.text(records(in: folder), adding: r), to: file(in: folder)) else { return false }
        return records(in: folder).last?.text == r.text
    }

    static func read(_ file: URL, most: Int) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return nil }
        defer { try? handle.close() }
        return String(decoding: (try? handle.read(upToCount: most)) ?? Data(), as: UTF8.self)
    }

    /// Whole or not at all, and synced.
    static func write(_ text: String, to file: URL) -> Bool {
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: file, options: .atomic)
            let handle = try FileHandle(forWritingTo: file)
            defer { try? handle.close() }
            try handle.synchronize()
        } catch { return false }
        return true
    }
}
