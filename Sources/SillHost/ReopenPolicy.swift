import Foundation

/// When Sill opens itself again because its main thread is stuck (Noah, 2026-12-22, asked whether it should after 60 s:
/// "Yes"; docs/steps/2026-12-21-fix-host-stall.md): the rules MainWatch asks once it has said a hang, and Reopener
/// carries out. In every state, not only behind the black (there PrivacyWatchdog ends it after 10 s, its own rule).
///
/// - **60 s, as the watch itself saw them** (`Seen`): on a clock that stops while the Mac sleeps, afresh from each wake,
///   and a gap in which this process did not run (stopped, App Nap) counts as one tick at most. Afresh from the end of a
///   question too: the time a person took to answer it is none of Sill's, and what the main thread does next has its 60 s.
/// - **Never a loop** (`most` in `within`): the times are kept in a file, written before Sill ends; the fourth hang in an
///   hour is only said, and that Sill stays as it is, also once the hour is over. With no file written, nothing ends.
///   A reopening after a crash counts here too, and one of these there (CrashReopenPolicy).
/// - **Never while a question holds the main thread** (`Hold.question`): the main run loop still turns (a panel, an alert or
///   a menu run from within the main queue, against the modal-loop rule), or Sill is in a call that macOS may answer with a
///   question of its own (MainWork.run's `mayAsk`: the permissions', the login keychain's).
/// - **Never while an update proves itself** (`Hold.update`): its watcher puts the copy before it back when this one goes.
/// - Only Sill.app itself, by the watchdog's own command (DarkenPolicy.reopenCommand); a test host only with its variable.
///
/// Pure (Foundation only), checked with swiftc (Tests/checks/main-watch).
enum ReopenPolicy {
    /// At most this many reopenings (the black's and a crash's among them) in this many seconds.
    static let most = 3
    static let within: Double = 3600
    /// How much further the clock that counts sleep went than the one that does not, between two ticks, for a sleep.
    static let sleepSign: Double = 1
    /// How much later than its time and leeway a tick may come and still count whole.
    static let slack: Double = 1
    /// How long after its record a launch still is the one Sill made (`open`, and the wait for the Sill before it to go).
    static let launchedWithin: Double = 60
    /// The hidden default that turns it off for a run: `-SillReopenWhenStuck NO`. Not a setting.
    static let key = "SillReopenWhenStuck"

    // MARK: The time

    /// How long the main queue has not answered, of the time in which the Mac was awake and this process ran.
    struct Seen: Equatable, Sendable {
        private var from: Double?
        private var lost = 0.0
        private var lastTick = 0.0
        private var asleep = 0.0

        init() {}

        /// A tick of the watch at `now`; `asleep`: how long the Mac has slept since it started; `every`: the longest a tick
        /// may take.
        mutating func tick(at now: Double, asleep: Double, every: Double) {
            defer { lastTick = now; self.asleep = asleep }
            guard let from else { self.from = now; return }
            guard asleep - self.asleep < ReopenPolicy.sleepSign else { self.from = now; lost = 0; return }
            lost += max(0, now - max(lastTick, from) - every)
        }
        mutating func answered(at now: Double) { from = now; lost = 0 }
        /// A question held the main thread until `t` (`Hold.question`): counted from there, never from before it.
        mutating func question(until t: Double) {
            guard let from, t > from else { return }
            self.from = t
            lost = 0
        }
        func stuck(at now: Double) -> Double { from.map { now - $0 - lost } ?? 0 }
    }

    /// Whether the main thread turns its run loop although the main queue does not answer: asked through the loop at each
    /// tick over an ask, and it does when the ask before was answered.
    struct LoopAsk: Equatable, Sendable {
        private var asked = false
        private var answered = false

        init() {}

        /// `runs`: it answered since the last tick. `ask`: ask it now (never twice at once).
        mutating func tick() -> (runs: Bool, ask: Bool) {
            let runs = asked && answered
            let ask = !asked || answered
            if ask { asked = true; answered = false }
            return (runs, ask)
        }
        mutating func turned() { if asked { answered = true } }
    }

    // MARK: The decision

    struct Facts: Sendable {
        /// The time the main thread has not answered (`Seen`), and how long it may.
        var stuck: Double
        var limit: Double
        /// Not turned off for this run (`key`).
        var on = true
        /// There is a Sill.app to open (or a test host's own command).
        var opens = true
        /// The main run loop turns (`LoopAsk`).
        var loopRuns = false
        /// Sill is in a call that macOS may answer with a question (MainWatchPolicy.Crumbs.mayAsk).
        var asks = false
        /// An update put this Sill in place and it has not run for long enough yet.
        var updating = false
        /// When Sill opened itself again before, and now, in seconds since 1970.
        var past: [Double] = []
        var wall: Double
    }

    /// Why not now: looked at again at every tick.
    enum Hold: Equatable, Sendable { case question, update }
    /// Why not at all, for this hang.
    enum Stay: Equatable, Sendable { case off, notApp, bound, unremembered, notStarted(String), recovered }
    enum Act: Equatable, Sendable {
        /// Not 60 s of its own yet (a wake in between).
        case wait
        case hold(Hold)
        case stay(Stay)
        /// The how manieth within `within` this is.
        case reopen(Int)
    }

    static func judge(_ f: Facts) -> Act {
        guard f.on else { return .stay(.off) }
        guard f.opens else { return .stay(.notApp) }
        let before = counted(f.past, now: f.wall)
        guard before < most else { return .stay(.bound) }
        if f.loopRuns || f.asks { return .hold(.question) }
        if f.updating { return .hold(.update) }
        guard f.stuck >= f.limit else { return .wait }
        return .reopen(before + 1)
    }

    /// The reopenings that count now. One later than now is a clock set back since: it does not hold Sill for years.
    static func counted(_ past: [Double], now: Double) -> Int { past.filter { $0 <= now && now - $0 < within }.count }

    // MARK: The record

    /// One reopening, a line of the file: when, which rule's, and whether Lock this Mac when the last device leaves was
    /// owed a lock (PrivacyPolicy.State.owed: a device was connected; whether one away from home), for the next Sill.
    struct Record: Equatable, Sendable {
        enum Why: String, Sendable { case stuck, dark, crash }
        var at: Double
        var why: Why
        var owed: Bool?

        var text: String { String(format: "%.3f ", at) + why.rawValue + (owed.map { $0 ? " away" : " home" } ?? " none") }

        init(at: Double, why: Why, owed: Bool?) { self.at = at; self.why = why; self.owed = owed }
        init?(_ line: Substring) {
            let words = line.split(separator: " ")
            guard words.count == 3, let at = Double(words[0]), at.isFinite, let why = Why(rawValue: String(words[1])),
                  ["away", "home", "none"].contains(words[2]) else { return nil }
            self.init(at: at, why: why, owed: words[2] == "none" ? nil : words[2] == "away")
        }
    }

    static func records(_ text: String) -> [Record] { text.split(separator: "\n").compactMap { Record($0) } }

    /// The file with one more: those that no longer count are left out.
    static func text(_ past: [Record], adding r: Record) -> String {
        (past.filter { $0.at <= r.at && r.at - $0.at < within } + [r]).map { $0.text + "\n" }.joined()
    }

    /// The reopening a launch at `now` is, if it is one. Never a crash's: that has a record of its own, read by one launch alone
    /// (CrashReopenPolicy.launched).
    static func launched(_ past: [Record], now: Double) -> Record? {
        past.last.flatMap { $0.why != .crash && now >= $0.at && now - $0.at <= launchedWithin ? $0 : nil }
    }

    // MARK: The lines

    private static let byHand = "Quit Sill and open it again."
    static let bound = "at most \(most) in an hour"

    static func goLine(_ n: Int) -> String { "Watch: Sill quits and opens itself again now, so devices can connect again (\(n) of \(bound))." }

    static func holdLine(_ h: Hold) -> String {
        switch h {
        case .question: "Watch: Sill's main thread may be waiting for an answer to a question on this Mac's screen, so Sill doesn't open itself again while it does. If there is no question: \(byHand)"
        case .update: "Watch: an update put this Sill in place moments ago and still watches it, so Sill doesn't open itself again now."
        }
    }

    /// Nil: nothing to say (it answers again, which has its own line).
    static func stayLine(_ s: Stay) -> String? {
        switch s {
        case .off: "Watch: Sill doesn't open itself again in this run (\(key) is off). \(byHand)"
        case .notApp: "Watch: only Sill.app opens itself again; this one stays as it is until it is started again by hand."
        case .bound: "Watch: Sill has opened itself again \(most) times in the last hour, the most it does (\(bound)), so now it stays as it is. \(byHand)"
        case .unremembered: "Watch: Sill couldn't write down that it opens itself again, which is what keeps it from doing so for ever, so it stays as it is. \(byHand)"
        case .notStarted(let why): "Watch: Sill couldn't be opened again (\(why)), so it stays as it is. \(byHand)"
        case .recovered: nil
        }
    }

    static func openedLine(_ n: Int) -> String {
        "Watch: Sill opened itself again because its main thread had stopped answering (\(n) of \(bound)); the lines before say what it was in."
    }

    /// What was put right on the Mac before Sill went; nil for nothing.
    static func putBackLine(keys: Int, buttons: Int, windows: Int, dry: Bool) -> String? {
        var parts: [String] = []
        if keys + buttons > 0 { parts.append("let go of what a device held down (\(count(keys, "key")), \(count(buttons, "button")))") }
        if windows > 0 { parts.append("put \(count(windows, "window")) back that Sill had sized for a device") }
        return parts.isEmpty ? nil : "Watch: before it went, Sill \(dry ? "would have " : "")\(parts.joined(separator: " and "))."
    }
    private static func count(_ n: Int, _ what: String) -> String { "\(n) \(what)\(n == 1 ? "" : "s")" }
}
