import Foundation
#if canImport(StreamProtocol)
import StreamProtocol
#endif

/// Counters for the spike, printed as one line so a stalled stage is obvious.
///
/// Cadence: a line every second while there is something to report (any counter bumped in the
/// last second) or a client is connected. When a second passes with neither, the 1 s timer is
/// rescheduled to a 30 s heartbeat with generous leeway, so an idle host is not woken every
/// second. The next `bump` or a client arriving switches back to 1 s.
///
/// Beside the counters each line says what they cost: `cpu` is this process's own use of the processor since the line before
/// (ProcessorUse), `load` the Mac's load average over the last minute, so a slow second can be told from a busy Mac. Both are
/// read once a line, in the tick. `net.kB` is what the devices' connections took, in thousands of bytes (counted as
/// `net.bytes`). What the words are is `line` and `restLine`, pure: Tests/checks/stats-line.
///
/// Threading: `bump` comes from the capture queue, VideoToolbox's callback thread and the
/// network queue; `activeClients` / `windowCount` from the main actor. All shared state is under
/// `lock`. The timer, its schedule and `fast` belong to the main queue, and every reschedule runs
/// there, so a wake-up enqueued by `bump` always lands after the tick that armed it.
package final class Stats {
    package static let shared = Stats()

    /// Each tick's counters (empty on an idle heartbeat), on the main queue just before the line
    /// prints: the app's live encoded fps. Set it on the main queue. The main queue is not always
    /// the main thread (the CLI's dispatchMain drains it on a worker), so a main-actor consumer
    /// hops with `Task { @MainActor }` rather than assuming isolation.
    var onTick: (([String: Int]) -> Void)?

    private let lock = NSLock()
    // Guarded by `lock`.
    private var counts: [String: Int] = [:]
    private var times: [String: (count: Int, sum: Double, longest: Double)] = [:]
    private var clients = 0
    private var windows = 0
    /// Set by a quiet tick: the next bump (or client) must wake the 1 s timer. Keeps `bump` to one
    /// extra bool check on the hot path.
    private var armed = false

    // Main queue only.
    private var timer: DispatchSourceTimer?
    private var fast = true
    private var used: ProcessorUse?

    static let activeInterval: DispatchTimeInterval = .seconds(1)
    static let idleInterval: DispatchTimeInterval = .seconds(30)

    func bump(_ key: String) {
        lock.lock()
        counts[key, default: 0] += 1
        let wake = armed
        armed = false
        lock.unlock()
        if wake { DispatchQueue.main.async { self.goFast() } }
    }

    /// `n` at once (the microphone's test sink counts frames).
    func bump(_ key: String, by n: Int) {
        guard n != 0 else { return }
        lock.lock()
        counts[key, default: 0] += n
        let wake = armed
        armed = false
        lock.unlock()
        if wake { DispatchQueue.main.async { self.goFast() } }
    }

    /// How long something took (a frame in the encoder), beside a counter bumped for it: the line says the second's
    /// average and its longest in milliseconds, "enc.ms 8.3/11.0".
    func time(_ key: String, _ seconds: Double) {
        lock.lock()
        let t = times[key] ?? (0, 0, 0)
        times[key] = (t.count + 1, t.sum + seconds, max(t.longest, seconds))
        lock.unlock()
    }

    /// Connected clients. With any, the line prints every second even when nothing is counted.
    var activeClients: Int {
        get { lock.lock(); defer { lock.unlock() }; return clients }
        set {
            lock.lock()
            clients = newValue
            let wake = newValue > 0 && armed
            if wake { armed = false }
            lock.unlock()
            if wake { DispatchQueue.main.async { self.goFast() } }
        }
    }

    /// Windows in the catalog's last poll, for the idle heartbeat. While idle the catalog does
    /// not poll, so this is the count as of the last look.
    var windowCount: Int {
        get { lock.lock(); defer { lock.unlock() }; return windows }
        set { lock.lock(); windows = newValue; lock.unlock() }
    }

    /// Call once, on the main queue.
    package func startPrinting() {
        dispatchPrecondition(condition: .onQueue(.main))
        guard timer == nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.setEventHandler { [weak self] in self?.tick() }
        self.timer = timer
        fast = true
        used = .now()
        schedule()
        timer.resume()
    }

    private func schedule() {
        if fast {
            timer?.schedule(deadline: .now() + Self.activeInterval, repeating: Self.activeInterval, leeway: .milliseconds(50))
        } else {
            // Leeway lets the kernel coalesce this wake-up with others; nobody needs it on the dot.
            timer?.schedule(deadline: .now() + Self.idleInterval, repeating: Self.idleInterval, leeway: .seconds(5))
        }
    }

    /// Main queue. Back to one line a second.
    private func goFast() {
        guard timer != nil, !fast else { return }
        fast = true
        schedule()
    }

    private func tick() {
        lock.lock()
        let snapshot = counts
        counts = [:]
        let took = times
        times = [:]
        let clients = self.clients, windows = self.windows
        let quiet = snapshot.isEmpty && clients == 0
        if quiet { armed = true }
        lock.unlock()

        let use = ProcessorUse.now()
        let cpu = use?.percent(since: used)
        used = use

        onTick?(snapshot)
        if quiet {
            if fast { fast = false; schedule() }       // heartbeat from now on, until woken
            print(Self.restLine(windows: windows, cpu: cpu))
            return
        }
        if !fast { fast = true; schedule() }           // a heartbeat tick found work (normally bump wakes us first)
        print(Self.line(counts: snapshot, times: took, cpu: cpu, load: Self.loadAverage(), clients: clients))
    }

    /// One second's line: every counter and time by its name, in the alphabet's order, and who is connected at its end, where
    /// the scripts that read the log look for it.
    static func line(counts: [String: Int], times: [String: (count: Int, sum: Double, longest: Double)], cpu: Double?, load: Double?,
                     clients: Int) -> String {
        // What a connection took is of what was sent before too: a second with nothing else in it had nothing captured.
        let nothing = counts.keys.allSatisfy { $0 == "net.bytes" } && times.isEmpty ? "nothing captured  " : ""
        var words = counts.mapValues { "\($0)" }
        if let bytes = counts["net.bytes"] {
            words["net.bytes"] = nil
            words["net.kB"] = "\(Int((Double(bytes) / 1000).rounded()))"
        }
        for (key, t) in times where words[key] == nil && t.count > 0 {
            words[key] = String(format: "%.1f/%.1f", t.sum / Double(t.count) * 1000, t.longest * 1000)
        }
        if let cpu { words["cpu"] = ProcessorUse.words(cpu) }
        if let load { words["load"] = String(format: "%.1f", load) }
        let line = nothing + words.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: "  ")
        return "[1s] " + line.trimmingCharacters(in: .whitespaces) + " · " + (clients == 1 ? "1 client" : "\(clients) clients")
    }

    /// The idle heartbeat's: what Sill costs a Mac that streams nothing, over the whole time since the line before.
    static func restLine(windows: Int, cpu: Double?) -> String {
        "[30s] idle · 0 clients · \(windows) windows" + (cpu.map { " · cpu " + ProcessorUse.words($0) } ?? "")
    }

    /// How many threads on the whole Mac ran or waited to run, over the last minute; nil where macOS does not say.
    private static func loadAverage() -> Double? {
        var one = 0.0
        return getloadavg(&one, 1) == 1 ? one : nil
    }

    /// One-shot print of every counter, for the self-test.
    func dump() {
        lock.lock(); let snapshot = counts; lock.unlock()
        print("   stats: " + snapshot.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: "  "))
    }
}
