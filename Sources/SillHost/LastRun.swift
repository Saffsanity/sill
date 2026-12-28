import Foundation
import StreamProtocol

/// How the last run of Sill for Mac ended, said in its log at the next launch when it did not quit (issue #380: five runs
/// ended in the middle of making a display, and nothing told a crash from a hang that was force-quit). A run keeps a mark on
/// disk while it lives (`Store`: ~/Library/Application Support/Sill/running) and takes it away as it quits. A mark found at
/// launch is of a run that ended some other way: this Mac restarted meanwhile, or Sill stopped, and then macOS's own report
/// of it (~/Library/Logs/DiagnosticReports/Sill-….ips, which macOS keeps on this Mac) says in one line what happened, on
/// which thread, and in which calls. Nothing is sent anywhere: the line is in Sill.log, which a person may send.
///
/// Pure; Tests/checks/last-run. `Store` (LastRunStore.swift) reads and writes, for Sill.app alone.
package enum LastRun {
    struct Mark: Equatable {
        var pid: Int32
        /// Seconds since 1970.
        var started: Double
        /// This start of the Mac, by macOS's own name for it (kern.bootsessionuuid).
        var boot: String

        var text: String { "\(pid) \(Int(started)) \(boot)\n" }

        init(pid: Int32, started: Double, boot: String) { self.pid = pid; self.started = started; self.boot = boot }

        init?(_ text: String) {
            let parts = text.split(whereSeparator: \.isWhitespace)
            guard parts.count == 3, let pid = Int32(parts[0]), pid > 0, let started = Double(parts[1]), started.isFinite else { return nil }
            self.init(pid: pid, started: started, boot: String(parts[2]))
        }
    }

    enum End: Equatable {
        /// It quit, or there was none.
        case quit
        /// The Mac restarted, or lost its power, while it ran.
        case macRestarted
        /// It runs still, beside this one: the mark is its own.
        case stillRuns
        /// It ended without quitting: a crash, a force quit, a kill.
        case stopped
    }

    /// `runs`: whether the process of that number is a Sill.
    static func end(_ mark: Mark?, boot: String, runs: (Int32) -> Bool) -> End {
        guard let mark else { return .quit }
        if mark.boot != boot { return .macRestarted }
        return runs(mark.pid) ? .stillRuns : .stopped
    }

    /// macOS's report of a crash, for one line.
    struct Crash: Equatable {
        /// When, as the report has it: "2026-11-12 09:31:19".
        var at: String
        /// "EXC_BAD_ACCESS (SIGSEGV) on the main thread, in SkyLight SLSCompleteDisplayConfiguration, CoreGraphics …".
        var words: String
    }

    /// What `report`, the text of a `.ips` file, says of process `pid` of the program `bundleID`: nil for any other
    /// process, and for a text that is no such report. The first line is a heading of its own, then the report, both JSON.
    /// `calls`: how many of the innermost calls are named, `nameCap` characters of each at most (a closure's name can have
    /// hundreds).
    static let nameCap = 110
    static func crash(_ report: String, pid: Int32, bundleID: String?, calls count: Int = 14) -> Crash? {
        func json(_ s: Substring) -> [String: Any]? { (try? JSONSerialization.jsonObject(with: Data(s.utf8))) as? [String: Any] }
        guard let cut = report.firstIndex(of: "\n"), let head = json(report[..<cut]), let body = json(report[report.index(after: cut)...]),
              body["pid"] as? Int == Int(pid) else { return nil }
        if let id = head["bundleID"] as? String, let bundleID, id != bundleID { return nil }
        let exception = body["exception"] as? [String: Any], termination = body["termination"] as? [String: Any]
        var words = [exception?["type"] as? String, (exception?["signal"] as? String).map { "(\($0))" }].compactMap { $0 }.joined(separator: " ")
        // Why macOS ended it, when that is more than the signal again ("Launch Constraint Violation").
        if let why = termination?["indicator"] as? String, termination?["namespace"] as? String != "SIGNAL" { words += ", \(why)" }
        // What the program itself said as it stopped: Swift's "Fatal error: …", an exception's reason.
        if let said = (body["asi"] as? [String: [String]])?.values.lazy.flatMap({ $0 }).first { words += ", “\(SafeText.label(said, limit: 200))”" }
        let threads = body["threads"] as? [[String: Any]] ?? [], faulting = body["faultingThread"] as? Int ?? 0
        if threads.indices.contains(faulting) {
            let images = (body["usedImages"] as? [[String: Any]] ?? []).map { $0["name"] as? String ?? "?" }
            // An exception's own calls say more than those of the abort that follows it.
            let frames = body["lastExceptionBacktrace"] as? [[String: Any]] ?? threads[faulting]["frames"] as? [[String: Any]] ?? []
            let named = frames.prefix(count).map { f -> String in
                let image = (f["imageIndex"] as? Int).flatMap { images.indices.contains($0) ? images[$0] : nil } ?? "?"
                let name = f["symbol"] as? String ?? "+\(f["imageOffset"] as? Int ?? 0)"
                return "\(image) \(name.count > nameCap ? String(name.prefix(nameCap)) + "…" : name)"
            }
            let queue = (threads[faulting]["queue"] as? String).map { " (\($0))" } ?? ""
            words += faulting == 0 ? " on the main thread" : " on thread \(faulting)\(queue)"
            if !named.isEmpty { words += ", in \(named.joined(separator: ", "))" }
        }
        return Crash(at: String((body["captureTime"] as? String ?? "").prefix(19)), words: words)
    }

    /// The last line of a log that a run wrote before `stamp` ("2026-11-12 09:31:18.073", as every line begins), but for
    /// the ones that come every second or so: where the last run was.
    static func lastLine(in log: String, before stamp: String) -> String? {
        log.split(separator: "\n").last { line in
            guard line.count > 24, line < Substring(stamp), line.first?.isNumber == true else { return false }
            let text = line.dropFirst(24)
            return !["[1s]", "[30s]", "client "].contains { text.hasPrefix($0) }
        }.map(String.init)
    }

    /// The line in the log; nil for a run that quit, or that still runs.
    static func line(_ end: End, crash: Crash?, file: String?, lastLine: String?) -> String? {
        let last = lastLine.map { " Its last line: \($0)" } ?? ""
        switch end {
        case .quit, .stillRuns: return nil
        case .macRestarted: return "Last run: this Mac restarted while Sill ran."
        case .stopped:
            guard let crash else {
                return "Last run: Sill ended without quitting, and macOS has no report of a crash: it was force-quit, or something else ended it.\(last)"
            }
            return "Last run: Sill stopped by itself at \(crash.at): \(crash.words). macOS's report: \(file ?? "?").\(last)"
        }
    }
}
