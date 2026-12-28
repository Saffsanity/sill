import AppKit
import Darwin
import Foundation

/// The marks and macOS's reports, for LastRun.
extension LastRun {
    /// Sill.app's: `begin` once at launch, with the log open; `quitting` at every orderly end, on any thread.
    package enum Store {
        private static var url: URL? {
            FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?.appendingPathComponent("Sill/running")
        }

        /// This run's mark in place of the last one's, whose end is then said in the log. macOS writes its report some
        /// seconds after a crash: with none yet it is looked for once more.
        package static func begin() {
            guard let url else { return }
            let mark = (try? String(contentsOf: url, encoding: .utf8)).flatMap(Mark.init)
            let own = Bundle.main.bundleIdentifier, boot = bootSession()
            let end = LastRun.end(mark, boot: boot) { pid in
                NSRunningApplication(processIdentifier: pid).map { $0.bundleIdentifier == own } ?? false
            }
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? Mark(pid: getpid(), started: Date().timeIntervalSince1970, boot: boot).text.write(to: url, atomically: true, encoding: .utf8)
            guard let mark, end != .quit, end != .stillRuns else { return }
            let log = HostLog.shared.fileURL, first = HostLog.shared.lines(after: 0).first?.date ?? Date()
            let queue = DispatchQueue.global(qos: .utility)
            queue.async {
                let last = end == .stopped ? log.flatMap { lastLine(of: $0, before: first) } : nil
                func say(_ found: (crash: Crash, file: String)?) {
                    if let line = LastRun.line(end, crash: found?.crash, file: found?.file, lastLine: last) { print(line) }
                }
                guard end == .stopped else { say(nil); return }
                if let found = report(of: mark, bundleID: own) { say(found); return }
                queue.asyncAfter(deadline: .now() + 20) { say(report(of: mark, bundleID: own)) }
            }
        }

        package static func quitting() {
            Reopener.quits()
            guard let url, let mark = (try? String(contentsOf: url, encoding: .utf8)).flatMap(Mark.init), mark.pid == getpid() else { return }
            try? FileManager.default.removeItem(at: url)
        }

        private static func bootSession() -> String {
            var text = [CChar](repeating: 0, count: 64), size = 64
            return sysctlbyname("kern.bootsessionuuid", &text, &size, nil, 0) == 0 ? String(cString: text) : "?"
        }

        /// macOS's report of that run: the newest written since it began that is of that very process.
        private static func report(of mark: Mark, bundleID: String?) -> (crash: Crash, file: String)? {
            let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/DiagnosticReports")
            let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
            let since = files.filter { $0.lastPathComponent.hasPrefix("Sill-") && $0.pathExtension == "ips" }.compactMap { file -> (URL, Date)? in
                guard let at = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate,
                      at.timeIntervalSince1970 >= mark.started else { return nil }
                return (file, at)
            }.sorted { $0.1 > $1.1 }
            for (file, _) in since.prefix(20) {
                if let text = try? String(contentsOf: file, encoding: .utf8), let crash = LastRun.crash(text, pid: mark.pid, bundleID: bundleID) {
                    return (crash, file.lastPathComponent)
                }
            }
            return nil
        }

        /// The last run's last line, from the end of the log, or of the one before it when Sill moved that aside at this launch.
        private static func lastLine(of log: URL, before first: Date) -> String? {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
            let stamp = f.string(from: first)
            for file in [log, log.deletingPathExtension().appendingPathExtension("1.log")] {
                guard let handle = try? FileHandle(forReadingFrom: file), let end = try? handle.seekToEnd() else { continue }
                defer { try? handle.close() }
                try? handle.seek(toOffset: end > 65_536 ? end - 65_536 : 0)
                if let data = try? handle.readToEnd(), let line = LastRun.lastLine(in: String(decoding: data, as: UTF8.self), before: stamp) { return line }
            }
            return nil
        }
    }
}
