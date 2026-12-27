import Darwin
import Foundation

/// When Sill for Mac opens itself again because it crashed (Noah, 2026-12-27, asked whether it should, once and not again
/// within a minute: "Yes once and not again"; docs/steps/2026-12-27-reopen-after-crash.md): the rules CrashReopen carries
/// out. A stuck Sill is ReopenPolicy's; the two never open one each (CrashCatch.hold).
///
/// - **A crash is one of these signals** (`names`), told by the process itself as it gets one (CrashCatch). A quit, an
///   update, a logout, SIGTERM and SIGKILL (a force quit, macOS short of memory) are none, so nothing runs after them.
/// - **Once** (`minute`): a Sill opened this way that crashes before it has run a full minute stays closed until a person
///   opens it. The minute is time in which the Mac was awake. After it, a crash is a new one, with its own reopening.
/// - **Three in an hour** (`ReopenPolicy.most` in `within`): counted together with a stuck Sill's reopenings, so one that keeps
///   crashing a little over a minute after each opening stays closed the fourth time.
/// - **Not when something else opens one**: the update's watcher (it puts the Sill before it back), or a person already did.
/// - **Never a loop**: that Sill opened itself is on the disk before it opens; when that can't be written, it stays closed.
///
/// Pure (Foundation only), checked with swiftc (Tests/checks/crash-reopen).
enum CrashReopenPolicy {
    /// How long a Sill opened after a crash must have run for its own crash to be a new one.
    static let minute: Double = 60
    /// How long after its record a launch still is the one Sill made (`open`, and the wait for the Sill before it).
    static let launchedWithin: Double = 60
    /// How long a crashed Sill may take to be gone (macOS reads it for its report first), and after how long one that is
    /// there gets its signal once more: one sent from outside (`kill -SEGV`) does not come back by itself as a fault does.
    static let goneWithin: Double = 30
    static let againAfter: Double = 1

    /// A crash's signals, by name.
    static let names: [(signal: Int32, name: String)] = [
        (SIGSEGV, "SIGSEGV"), (SIGBUS, "SIGBUS"), (SIGILL, "SIGILL"), (SIGTRAP, "SIGTRAP"), (SIGABRT, "SIGABRT"),
        (SIGFPE, "SIGFPE"), (SIGSYS, "SIGSYS"),
    ]
    static func name(_ signal: Int32) -> String? { names.first { $0.signal == signal }?.name }

    // MARK: The decision

    struct Facts: Sendable {
        var signal: Int32
        /// The crashed process is gone.
        var gone = true
        /// Sill had opened that one after a crash; how long it ran, on a clock that stops while the Mac sleeps.
        var opened = false
        var ran: Double
        /// An update put it in place and its watcher still watches it.
        var updating = false
        /// Another Sill of this account is open.
        var open = false
        /// When Sill opened itself again before, stuck or crashed (ReopenCount), and now, in seconds since 1970.
        var past: [Double] = []
        var wall: Double
    }

    /// Why it stays closed.
    enum Stay: Equatable, Sendable {
        case notACrash, stillThere, open, update
        /// It crashed this many seconds after it had opened itself again.
        case again(Double)
        /// It has opened itself as often as it may in an hour.
        case bound
        case unremembered, notStarted(String)
    }
    enum Act: Equatable, Sendable {
        /// The how manieth within the hour this is.
        case reopen(Int)
        case stay(Stay)
    }

    static func judge(_ f: Facts) -> Act {
        guard name(f.signal) != nil else { return .stay(.notACrash) }
        guard f.gone else { return .stay(.stillThere) }
        if f.open { return .stay(.open) }
        if f.updating { return .stay(.update) }
        // Whatever can't be read as a full minute is none.
        if f.opened, !(f.ran >= minute) { return .stay(.again(f.ran.isFinite ? max(0, f.ran) : 0)) }
        let before = ReopenPolicy.counted(f.past, now: f.wall)
        guard before < ReopenPolicy.most else { return .stay(.bound) }
        return .reopen(before + 1)
    }

    // MARK: What the crashed Sill hands over

    /// The arguments of the Sill that runs once after a crash, opens the next one and ends (`word` first, after the
    /// program's own path). All but the signal and the lock are written while Sill is well: a crash can only fill in those.
    struct Asked: Equatable, Sendable {
        static let word = "--after-crash"

        var pid: Int32
        /// When it started: seconds on the clock that stops while the Mac sleeps.
        var started: Double
        /// Sill had opened it after a crash.
        var opened: Bool
        /// Its log file; empty for none.
        var log: String
        var signal: Int32
        /// Whether Lock this Mac when the last device leaves was owed a lock (PrivacyPolicy.State.owed), and an away one.
        var owed: Bool?

        /// As arguments. Two digits for the signal and one letter for the lock, each at a place of its own (CrashCatch).
        var arguments: [String] {
            [Self.word, String(pid), String(format: "%.3f", started), opened ? "opened" : "new", log,
             String(format: "%02d", signal), String(UnicodeScalar(Self.letter(owed)))]
        }
        static let signalAt = 5, owedAt = 6
        static func letter(_ owed: Bool?) -> UInt8 { UInt8(ascii: owed.map { $0 ? "a" : "h" } ?? "n") }

        init(pid: Int32, started: Double, opened: Bool, log: String, signal: Int32 = 0, owed: Bool? = nil) {
            (self.pid, self.started, self.opened, self.log, self.signal, self.owed) = (pid, started, opened, log, signal, owed)
        }

        /// Nil for anything but these seven.
        init?(_ a: [String]) {
            guard a.count == 7, a[0] == Self.word, let pid = Int32(a[1]), pid > 1, let started = Double(a[2]), started.isFinite, started >= 0,
                  ["opened", "new"].contains(a[3]), a[4].isEmpty || a[4].hasPrefix("/"), let signal = Int32(a[5]), ["a", "h", "n"].contains(a[6]) else { return nil }
            self.init(pid: pid, started: started, opened: a[3] == "opened", log: a[4], signal: signal, owed: a[6] == "n" ? nil : a[6] == "a")
        }
    }

    // MARK: The record

    /// The one reopening after a crash that a launch may be: when Sill opened itself, when it had crashed and of what
    /// signal, and the lock owed. There from just before the next Sill opens until that one has read it.
    struct Record: Equatable, Sendable {
        var at: Double
        var crashed: Double
        var signal: Int32
        var owed: Bool?

        var text: String { String(format: "%.3f %.3f %d ", at, crashed, signal) + (owed.map { $0 ? "away" : "home" } ?? "none") + "\n" }

        init(at: Double, crashed: Double, signal: Int32, owed: Bool?) {
            (self.at, self.crashed, self.signal, self.owed) = (at, crashed, signal, owed)
        }
        init?(_ text: String) {
            let words = text.split(whereSeparator: \.isWhitespace)
            guard words.count == 4, let at = Double(words[0]), at.isFinite, let crashed = Double(words[1]), crashed.isFinite,
                  let signal = Int32(words[2]), CrashReopenPolicy.name(signal) != nil, ["away", "home", "none"].contains(words[3]) else { return nil }
            self.init(at: at, crashed: crashed, signal: signal, owed: words[3] == "none" ? nil : words[3] == "away")
        }
    }

    /// The record when a launch at `now` is the one it was written for.
    static func launched(_ r: Record?, now: Double) -> Record? {
        r.flatMap { now >= $0.at && now - $0.at <= launchedWithin ? $0 : nil }
    }

    // MARK: The lines

    private static let byHand = "it stays closed until you open it"
    /// "SIGSEGV at 14:02:11".
    private static func what(_ signal: Int32, _ time: String) -> String { "\(name(signal) ?? "signal \(signal)") at \(time)" }

    static func goLine(_ signal: Int32, time: String, _ n: Int) -> String {
        "Watch: Sill crashed (\(what(signal, time))) and opens itself again now (\(n) of \(ReopenPolicy.bound))."
    }
    static func openedLine(_ signal: Int32, time: String) -> String {
        "Watch: Sill opened itself again, once, because it had crashed (\(what(signal, time))). If it crashes again within a minute, \(byHand)."
    }

    /// Nil: nothing to say.
    static func stayLine(_ s: Stay, _ signal: Int32, time: String) -> String? {
        let crashed = "Watch: Sill crashed (\(what(signal, time)))"
        switch s {
        case .notACrash: return nil
        case .stillThere: return "\(crashed), but it was still there \(Int(goneWithin)) s later, so it doesn't open itself again. Force-quit it and open it again."
        case .open: return "\(crashed). Another Sill is open already, so it doesn't open itself again."
        case .update: return "\(crashed) moments after an update put it in place. The update puts the Sill before it back, so it doesn't open itself again."
        case .again(let ran): return "\(crashed), \(Int(ran)) s after it had opened itself again. It does that once, so now \(byHand)."
        case .bound: return "\(crashed). It has opened itself again \(ReopenPolicy.most) times in the last hour, after a crash or because it was stuck. That's the most it does, so \(byHand)."
        case .unremembered: return "\(crashed). It couldn't write down that it opens itself again, which is what keeps it from doing so over and over, so \(byHand)."
        case .notStarted(let why): return "\(crashed) and couldn't be opened again (\(why)), so \(byHand)."
        }
    }
}
