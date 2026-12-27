import Foundation

/// The watch on Sill's main queue (docs/steps/2026-12-21-fix-host-stall.md): the rules MainWatch carries out. On
/// 2026-12-21 the main thread hung inside macOS's camera framework: the status line stopped, no device got more than its
/// hello logged, and the log said nothing of why. Now a queue of its own asks the main queue to answer every `tick`, and
/// when the last answer is `limit` seconds old the log says so once: what Sill itself was doing there (`Crumbs`, noted
/// before each call that waits on another part of macOS), and, in Sill.app, the calls the main thread is in, read from this
/// process's own thread (MainStack; no debugger). When it runs again, that is said too. What Sill does then (it opens
/// itself again) is ReopenPolicy's.
///
/// - Judged by an ask left unanswered, never by the time alone: the clock is one that stops while the Mac sleeps, and a
///   process that did not run for a while (App Nap, a stopped process) finds its last answer old at its first tick, so
///   `ticks` ticks must have passed over the ask too.
/// - One line a hang, with its calls; the next hang is a new one.
/// - Close around a change of Sill's own displays (`closeFor`): Sill has stopped in macOS's part of one (issue #380), and a
///   person opens it again within half a minute, long before `limit`.
/// Pure (Foundation only), checked with swiftc (Tests/checks/main-watch).
enum MainWatchPolicy {
    /// How often the main queue is asked, how much later macOS may make it (it wakes with others then), how old its last
    /// answer may be, and how many ticks must have passed over an ask it left unanswered. A hang is said 60 to
    /// 85 s after the last answer.
    static let tick: Double = 20
    static let leeway: Double = 5
    static let limit: Double = 60
    static let ticks = 2
    /// The same while the watch is close, and for how long it is after each make or removal of a display of Sill's: a hang is
    /// said 5 to 6 s after it began. #380's runs were opened again 20 to 31 s after four of its five picks.
    static let closeTick: Double = 1
    static let closeLimit: Double = 5
    static let closeFor: Double = 10

    /// The times of a watch: the ones above, or a test's (TEST ONLY, SILL_TEST_MAIN_WATCH).
    struct Times: Equatable, Sendable {
        var tick = MainWatchPolicy.tick
        var leeway = MainWatchPolicy.leeway
        var limit = MainWatchPolicy.limit
        var closeTick = MainWatchPolicy.closeTick
        var closeLimit = MainWatchPolicy.closeLimit
        init() {}
        init(tick: Double, limit: Double, closeTick: Double = MainWatchPolicy.closeTick, closeLimit: Double = MainWatchPolicy.closeLimit) {
            (self.tick, self.leeway, self.limit) = (tick, 0, limit)
            (self.closeTick, self.closeLimit) = (closeTick, closeLimit)
        }
    }

    enum Act: Equatable, Sendable {
        /// Ask the main queue to answer.
        case ask
        /// It has an ask already, not old enough to say.
        case wait
        /// Its last answer is this many seconds old: said once.
        case hung(Double)
    }

    /// The asks and their answers.
    struct Watch: Equatable, Sendable {
        private(set) var asked = false
        /// When it last answered (before the first answer: when it was first asked).
        private(set) var last: Double?
        private(set) var passed = 0
        private(set) var said = false
        /// Close until then.
        private(set) var closeUntil: Double?

        init() {}

        /// Sill changes its displays now, on the main queue: which is an answer too (`answered`'s), and the watch is close.
        mutating func closely(at now: Double) -> Double? {
            closeUntil = now + MainWatchPolicy.closeFor
            return answered(at: now)
        }

        /// Whether it is close: for `closeFor`, and past that while an ask is open that has not been said.
        func isClose(at now: Double) -> Bool {
            guard let closeUntil else { return false }
            return now < closeUntil || (asked && !said)
        }

        mutating func tick(at now: Double, limit: Double = MainWatchPolicy.limit) -> Act {
            let last = self.last ?? now
            self.last = last
            guard asked else {
                asked = true
                passed = 0
                return .ask
            }
            passed += 1
            guard !said, passed >= MainWatchPolicy.ticks, now - last >= limit else { return .wait }
            said = true
            return .hung(now - last)
        }

        /// The main queue answered: how old its last answer was, when that had been said.
        mutating func answered(at now: Double) -> Double? {
            defer { asked = false; passed = 0; said = false; last = now }
            guard said, let last else { return nil }
            return now - last
        }
    }

    // MARK: What Sill does there

    /// What Sill's own code does on the main queue, as it says so itself: the calls it is in now, innermost last, and the
    /// last thing it began. `StaticString`s, so noting one costs a lock and no memory.
    struct Crumbs: Sendable {
        struct Crumb: Sendable {
            let what: StaticString
            let at: Double
            var mayAsk = false
        }
        private(set) var inside: [Crumb] = []
        private(set) var last: Crumb?
        /// When it last left a call that macOS may answer with a question.
        private(set) var askedUntil: Double?

        init() { inside.reserveCapacity(8) }

        /// Something begins there that has no single end (a handler with waits in it).
        mutating func began(_ what: StaticString, at now: Double) { last = Crumb(what: what, at: now) }

        /// A call that may wait on another part of macOS, entered and left.
        mutating func enter(_ what: StaticString, at now: Double, mayAsk: Bool = false) {
            let c = Crumb(what: what, at: now, mayAsk: mayAsk)
            inside.append(c)
            last = c
        }
        mutating func leave(at now: Double) { if inside.popLast()?.mayAsk == true { askedUntil = now } }

        /// It is in a call that macOS may answer with a question on this Mac's screen.
        var mayAsk: Bool { inside.contains { $0.mayAsk } }

        /// The line's words for it: the call it is in; else what it last began, and that nothing of its own runs there now
        /// (so what does is macOS's: the calls that follow the line name it).
        func words(at now: Double) -> String {
            if let c = inside.last { return "Sill is in \(c.what) there, for \(MainWatchPolicy.seconds(now - c.at))." }
            guard let last else { return "Sill noted nothing of its own there yet." }
            return "The last thing Sill noted there: \(last.what), \(MainWatchPolicy.seconds(now - last.at)) ago."
        }
    }

    // MARK: The calls

    /// One call of the main thread's, as the log shows it: the library it is in, the function when its name is known, and how
    /// far into it (into the library without one).
    struct Frame: Equatable, Sendable {
        var image: String
        var symbol: String?
        var offset: UInt
    }

    /// How many calls the log shows, from the innermost, and the longest name.
    static let frames = 24
    static let nameCap = 110

    static func frameLine(_ i: Int, _ f: Frame) -> String {
        let place = f.symbol.map { s in "\(s.count > nameCap ? String(s.prefix(nameCap)) + "…" : s) + \(f.offset)" } ?? "+ 0x\(String(f.offset, radix: 16))"
        return "Watch:   \(i) \(f.image) \(place)"
    }

    /// The addresses of a stopped thread's calls: where it is, where that returns to, then up the frames, each a pair (the
    /// next frame, the address it returns to) at an address inside the stack (`low` up to `high`), 16 bytes on or more and
    /// aligned. A frame that breaks any of that ends the walk, so a stack read while it changes gives a short answer, never a
    /// bad read. `read` gives the word at an address the walk has checked.
    static func walk(pc: UInt, lr: UInt, fp: UInt, low: UInt, high: UInt, limit: Int = MainWatchPolicy.frames, read: (UInt) -> UInt) -> [UInt] {
        var out = [pc]
        if lr != 0, lr != pc { out.append(lr) }
        var frame = fp
        while out.count < limit, frame >= low, frame % 8 == 0, high >= 16, frame <= high - 16 {
            let next = read(frame), back = read(frame + 8)
            guard back != 0 else { break }
            // A function that has saved its caller's address already shows it twice: once in the register, once here.
            if out.last != back { out.append(back) }
            guard next > frame else { break }
            frame = next
        }
        return Array(out.prefix(limit))
    }

    // MARK: The lines

    static func seconds(_ s: Double) -> String { "\(Int(max(0, s).rounded(.down))) s" }

    /// `since`: the time of day the queue last answered.
    static func hungLine(_ s: Double, since: String, crumbs: String) -> String {
        "Watch: Sill's main thread has not answered for \(seconds(s)) (it last did at \(since)): until it does, no device gets an answer and this log no status line. \(crumbs)"
    }
    static let callsLine = "Watch: the main thread's calls, the innermost first:"
    static func backLine(_ s: Double) -> String { "Watch: Sill's main thread answers again, after \(seconds(s))." }

    // MARK: TEST ONLY

    /// SILL_TEST_MAIN_WATCH "<tick> <limit>" (seconds, 0.1 to 60) and SILL_TEST_MAIN_STALL "<s> <seconds>" (the main queue held
    /// from s for that long, at most 120), each two numbers; nil when it does not read.
    static func pair(_ raw: String?, max longest: Double) -> (Double, Double)? {
        guard let raw else { return nil }
        let words = raw.split(separator: " ", omittingEmptySubsequences: true)
        guard words.count == 2, let a = Double(words[0]), let b = Double(words[1]), a.isFinite, b.isFinite, a >= 0.1, b >= 0.1,
              a <= longest, b <= longest else { return nil }
        return (a, b)
    }
}
