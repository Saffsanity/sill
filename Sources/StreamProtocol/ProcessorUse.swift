import Foundation

/// How much of the processor this app itself uses, on the Mac and on a device: the time macOS or iOS has charged to its
/// process (user and system, every thread), read once a second and set against the time that passed. 100 % is one core all
/// that second, so two busy cores read 200. What other processes do for Sill (macOS's capture service, its video encoder) is
/// not in it. One system call a reading (getrusage), nothing kept running for it.
///
/// Foundation only: Tests/checks/stats-line.
public struct ProcessorUse: Equatable, Sendable {
    /// Seconds of the processor since the process started, and when that was read (system uptime, which stands still while
    /// the machine sleeps, as the process does).
    public var used: Double
    public var at: Double

    public init(used: Double, at: Double) { self.used = used; self.at = at }

    public static func now() -> ProcessorUse? {
        var r = rusage()
        guard getrusage(RUSAGE_SELF, &r) == 0 else { return nil }
        func seconds(_ t: timeval) -> Double { Double(t.tv_sec) + Double(t.tv_usec) / 1_000_000 }
        return ProcessorUse(used: seconds(r.ru_utime) + seconds(r.ru_stime), at: ProcessInfo.processInfo.systemUptime)
    }

    /// The share of one core since `last`, in percent; nil without an earlier reading, or with one that is not earlier, or
    /// more than `within` seconds old: a mean over a stretch in which something else went on says nothing of this second.
    public func percent(since last: ProcessorUse?, within most: Double = .infinity) -> Double? {
        guard let last, at > last.at, at - last.at <= most, used >= last.used else { return nil }
        return (used - last.used) / (at - last.at) * 100
    }

    /// "0.04%", "4.1%", "112%": two figures or more, so a Mac at rest does not read 0.
    public static func words(_ percent: Double) -> String {
        guard percent.isFinite, percent >= 0 else { return "?" }
        let p = min(percent, 100_000)
        return String(format: p < 0.995 ? "%.2f%%" : p < 9.95 ? "%.1f%%" : "%.0f%%", p)
    }
}
