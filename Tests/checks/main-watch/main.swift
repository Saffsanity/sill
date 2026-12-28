import Darwin
import Foundation

// The watch on Sill's main queue (Sources/SillHost/MainWatchPolicy.swift and MainWatch.swift, compiled with this file):
// the asks and when a hang is said, step by step and through 20,000 random lives; what the line says Sill was doing; the
// calls' lines and the walk up a stopped thread's frames, over a made-up stack; then this process's own main thread held
// in a function of this file while another thread reads its calls, and the whole watch run over a held main queue. Last,
// the wiring of the 2026-12-21 fix, read as text in the repository given as the first argument. Since 2026-12-22 also when
// Sill opens itself again (ReopenPolicy.swift): the time, the bound, the holds, the record and the words, a random life of
// it, and the watch asking for it over main queues held for real. `wiring` as the second argument runs the text alone.

let wiringOnly = CommandLine.arguments.dropFirst(2).first == "wiring"
var checks = 0
var failures = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}
typealias W = MainWatchPolicy

/// SplitMix64: the same lives on every run.
struct Rand {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func int(_ r: ClosedRange<Int>) -> Int { r.lowerBound + Int(next() % UInt64(r.upperBound - r.lowerBound + 1)) }
}

// MARK: - The asks, and when a hang is said

do {
    check(W.tick == 20 && W.leeway == 5 && W.limit == 60 && W.ticks == 2, "asked every 20 s (up to 5 later), said at 60 s and two ticks")
    // A main queue that answers: asked at every tick, never said.
    var w = W.Watch()
    for i in 0..<50 {
        let t = Double(i) * 20
        check(w.tick(at: t) == .ask, "tick \(i) asks")
        check(w.answered(at: t + 0.001) == nil, "an answer in time says nothing")
    }
    // The hang of 2026-12-21: the queue answers at 0 and never again.
    w = W.Watch()
    check(w.tick(at: 0) == .ask && w.answered(at: 0) == nil, "the last answer")
    check(w.tick(at: 20) == .ask, "asked again")
    check(w.tick(at: 40) == .wait, "40 s: not yet")
    check(w.tick(at: 60) == .hung(60), "60 s after the last answer: said, with how long")
    check(w.tick(at: 80) == .wait && w.tick(at: 4000) == .wait, "once, however long it lasts")
    check(w.answered(at: 4100) == 4100, "it answers: how long it had not")
    check(w.tick(at: 4120) == .ask && w.answered(at: 4120) == nil, "and is asked as before")
    // The next hang is a new one.
    check(w.tick(at: 4140) == .ask && w.tick(at: 4160) == .wait && w.tick(at: 4180) == .hung(60), "a second hang is said too")
    // Late ticks (macOS's leeway): said by 75 s.
    w = W.Watch()
    _ = w.tick(at: 0); _ = w.answered(at: 0)
    check(w.tick(at: 25) == .ask && w.tick(at: 50) == .wait && w.tick(at: 75) == .hung(75), "with every tick 5 s late, at 75 s")
    // It never answered at all: from the first ask.
    w = W.Watch()
    check(w.tick(at: 100) == .ask && w.tick(at: 120) == .wait && w.tick(at: 140) == .wait && w.tick(at: 160) == .hung(60), "never answered: from the first ask")
    // A process that did not run for 500 s (App Nap, stopped): its ask is old at the first tick, and the queue is fine.
    w = W.Watch()
    _ = w.tick(at: 0); _ = w.answered(at: 0)
    check(w.tick(at: 20) == .ask, "asked, then nothing of this process ran")
    check(w.tick(at: 520) == .wait, "the first tick after says nothing")
    check(w.answered(at: 520.1) == nil, "the queue answers: nothing was wrong")
    // The same, stopped between an answer and the next ask.
    check(w.tick(at: 2000) == .ask && w.answered(at: 2000.1) == nil, "a long gap between ticks alone is no hang")
    // Short ticks do not make it early.
    w = W.Watch()
    _ = w.tick(at: 0); _ = w.answered(at: 0)
    check((1...59).allSatisfy { w.tick(at: Double($0)) != .hung(Double($0)) }, "59 asks a second apart: not before 60 s")
    check(w.tick(at: 60) == .hung(60), "then said")
    // A test's own times.
    w = W.Watch()
    _ = w.tick(at: 0, limit: 1); _ = w.answered(at: 0)
    check(w.tick(at: 0.4, limit: 1) == .ask && w.tick(at: 0.8, limit: 1) == .wait && w.tick(at: 1.2, limit: 1) == .hung(1.2), "a test's limit")
}

// MARK: - Close, around a change of Sill's own displays (#380)

do {
    check(W.closeTick == 1 && W.closeLimit == 5 && W.closeFor == 10, "asked every second for ten, said at five")
    /// The watch as MainWatch runs it, a tick at a time: the act, and whether it is close.
    func tick(_ w: inout W.Watch, _ t: Double) -> W.Act { w.tick(at: t, limit: w.isClose(at: t) ? W.closeLimit : W.limit) }
    // #380's fourth pick: the display is made at 100 s, the main thread never comes back, the person quits Sill 20 s later.
    var w = W.Watch()
    _ = w.tick(at: 85); _ = w.answered(at: 85)
    check(!w.isClose(at: 99), "not close by itself")
    check(w.closely(at: 100) == nil && w.isClose(at: 100) && w.last == 100, "a change is an answer too: its hang is counted from here, not from the last ask")
    var said: [Double] = []
    for s in 1...20 { if case .hung(let long) = tick(&w, 100 + Double(s)) { said.append(long) } }
    check(said == [5], "said five seconds after, once: \(said)")
    check(w.answered(at: 130) == 30, "and that it answers again")
    // As the watch was before: nothing in the 20 to 31 s that person waited.
    w = W.Watch()
    _ = w.tick(at: 85); _ = w.answered(at: 85)
    check([105.0, 125].allSatisfy { if case .hung = w.tick(at: $0) { return false }; return true }, "0.7.1 without it: 25 s in, not a word")
    // A main queue that answers: close for ten seconds, then as ever.
    w = W.Watch()
    _ = w.closely(at: 0)
    for s in 1...9 { check(tick(&w, Double(s)) == .ask && w.isClose(at: Double(s)) && w.answered(at: Double(s)) == nil, "\(s) s: asked, and it answers") }
    check(!w.isClose(at: 10), "ten seconds later it is close no more")
    check(w.closely(at: 60) == nil && w.isClose(at: 69.9) && w.closely(at: 65) == nil && w.isClose(at: 74.9) && !w.isClose(at: 75), "the next change counts from itself")
    // A hang that begins at the end of it is still said at five seconds.
    w = W.Watch()
    _ = w.closely(at: 0)
    for s in 1...8 { _ = tick(&w, Double(s)); _ = w.answered(at: Double(s)) }
    check(tick(&w, 9) == .ask, "asked at nine, and no answer")
    check(w.isClose(at: 12) && tick(&w, 10) == .wait && tick(&w, 11) == .wait && tick(&w, 12) == .wait, "past the ten seconds with an ask open: close still")
    check(tick(&w, 13) == .hung(5) && !w.isClose(at: 14), "said, and then as ever")
    // A change while a hang had been said: it is back.
    w = W.Watch()
    _ = w.closely(at: 0)
    for s in 1...6 { _ = tick(&w, Double(s)) }
    check(w.closely(at: 8) == 8, "the next change says the main thread is back")
}

// MARK: - Random lives

do {
    var rng = Rand(state: 0x57A11)
    var said = 0, back = 0, answers = 0
    outer: for life in 0..<20_000 {
        var w = W.Watch()
        var now = 0.0, last: Double?, asked = false, ticksOver = 0, isSaid = false
        for _ in 0..<rng.int(3...60) {
            now += Double(rng.int(1...300)) / 10
            if asked, rng.int(0...99) < 35 {
                let r = w.answered(at: now)
                if (r != nil) != isSaid { check(false, "life \(life): \(String(describing: r)) after \(isSaid ? "a said" : "no said") hang"); break outer }
                if let r, abs(r - (now - (last ?? now))) > 0.0001 { check(false, "life \(life): back after \(r), not \(now - (last ?? now))"); break outer }
                back += r == nil ? 0 : 1
                answers += 1
                last = now; asked = false; isSaid = false
                continue
            }
            if last == nil { last = now }
            switch w.tick(at: now) {
            case .ask:
                if asked { check(false, "life \(life): asked twice"); break outer }
                asked = true; ticksOver = 0
            case .wait:
                if !asked { check(false, "life \(life): waits for no ask"); break outer }
                ticksOver += 1
                if !isSaid, ticksOver >= W.ticks, now - last! >= W.limit { check(false, "life \(life): \(now - last!) s unsaid"); break outer }
            case .hung(let s):
                ticksOver += 1
                if !asked || isSaid || ticksOver < W.ticks || s < W.limit || abs(s - (now - last!)) > 0.0001 {
                    check(false, "life \(life): said \(s) at \(now), last \(last!), ticks \(ticksOver), asked \(asked), said \(isSaid)"); break outer
                }
                isSaid = true; said += 1
            }
        }
    }
    check(said > 5_000 && back > 2_000 && answers > 50_000, "every part reached: \(said) hangs, \(back) back, \(answers) answers")
}

// MARK: - What Sill was doing there

do {
    var c = W.Crumbs()
    check(c.words(at: 5) == "Sill noted nothing of its own there yet.", "nothing noted: \(c.words(at: 5))")
    c.began("a change of this Mac's lock", at: 10)
    check(c.words(at: 72.9) == "The last thing Sill noted there: a change of this Mac's lock, 62 s ago.", c.words(at: 72.9))
    c.enter("the keychain", at: 20)
    check(c.words(at: 85) == "Sill is in the keychain there, for 65 s.", c.words(at: 85))
    c.enter("asking macOS for Launch at Login", at: 30)
    check(c.words(at: 95) == "Sill is in asking macOS for Launch at Login there, for 65 s.", "the innermost: \(c.words(at: 95))")
    c.leave(at: 95)
    check(c.words(at: 95) == "Sill is in the keychain there, for 75 s.", "back in the outer: \(c.words(at: 95))")
    c.leave(at: 95)
    check(c.words(at: 95) == "The last thing Sill noted there: asking macOS for Launch at Login, 65 s ago.", c.words(at: 95))
    c.leave(at: 95)                 // one leave too many
    check(c.inside.isEmpty, "an extra leave leaves nothing")
    c.began("a wake", at: 100)
    check(c.words(at: 101) == "The last thing Sill noted there: a wake, 1 s ago.", c.words(at: 101))
    check(W.seconds(-3) == "0 s" && W.seconds(59.99) == "59 s", "whole seconds, none below zero")
}

// MARK: - The lines

do {
    let line = W.hungLine(62.4, since: "17:14:51", crumbs: "The last thing Sill noted there: a wake, 60 s ago.")
    check(line == "Watch: Sill's main thread has not answered for 62 s (it last did at 17:14:51): until it does, no device gets an answer and this log no status line. The last thing Sill noted there: a wake, 60 s ago.", line)
    check(W.backLine(75.2) == "Watch: Sill's main thread answers again, after 75 s.", W.backLine(75.2))
    check(W.frameLine(3, .init(image: "CoreMediaIO", symbol: "-[CMIODALExtensionPlugIn unsuspendCurrentDevicesIfRequired]", offset: 412))
          == "Watch:   3 CoreMediaIO -[CMIODALExtensionPlugIn unsuspendCurrentDevicesIfRequired] + 412", "a call with its name")
    check(W.frameLine(12, .init(image: "Sill", symbol: nil, offset: 0x1A2B3C)) == "Watch:   12 Sill + 0x1a2b3c", "a call without one: into its library")
    let long = W.frameLine(0, .init(image: "Sill", symbol: String(repeating: "x", count: 400), offset: 7))
    check(long == "Watch:   0 Sill " + String(repeating: "x", count: 110) + "… + 7", "a long name cut: \(long.count)")
    check(W.callsLine.hasPrefix("Watch: ") && W.frames == 24, "at most 24 calls")
}

// MARK: - The walk up the frames, over a made-up stack

do {
    /// Frames at `at`, each its caller's frame and return address, 32 bytes apart, from `low`.
    func stack(_ n: Int, low: UInt = 0x1000) -> (words: [UInt: UInt], high: UInt) {
        var words: [UInt: UInt] = [:]
        for i in 0..<n {
            let f = low + UInt(i) * 32
            words[f] = i + 1 < n ? f + 32 : 0
            words[f + 8] = 0x9000 + UInt(i)
        }
        return (words, low + UInt(n) * 32)
    }
    var outside: [UInt] = []
    func read(_ s: (words: [UInt: UInt], high: UInt)) -> (UInt) -> UInt {
        { a in
            if let w = s.words[a] { return w }
            outside.append(a)
            return 0
        }
    }
    let s = stack(4)
    check(W.walk(pc: 1, lr: 2, fp: 0x1000, low: 0x1000, high: s.high, read: read(s)) == [1, 2, 0x9000, 0x9001, 0x9002, 0x9003], "where it is, where that returns to, then each frame's")
    check(W.walk(pc: 1, lr: 0x9000, fp: 0x1000, low: 0x1000, high: s.high, read: read(s)) == [1, 0x9000, 0x9001, 0x9002, 0x9003], "an address in the register and the first frame both: once")
    check(W.walk(pc: 1, lr: 0, fp: 0x1000, low: 0x1000, high: s.high, read: read(s)) == [1, 0x9000, 0x9001, 0x9002, 0x9003], "no address in the register (Intel)")
    check(W.walk(pc: 7, lr: 7, fp: 0, low: 0x1000, high: s.high, read: read(s)) == [7], "no frame: only where it is")
    check(W.walk(pc: 1, lr: 2, fp: 0x1000, low: 0x1000, high: s.high, limit: 3, read: read(s)) == [1, 2, 0x9000], "at most the limit")
    let deep = stack(60)
    check(W.walk(pc: 1, lr: 2, fp: 0x1000, low: 0x1000, high: deep.high, read: read(deep)).count == 24, "24 of 60")
    // Broken stacks: never a read outside, always an end.
    check(W.walk(pc: 1, lr: 2, fp: 0x0FF8, low: 0x1000, high: s.high, read: read(s)) == [1, 2], "a frame below the stack")
    check(W.walk(pc: 1, lr: 2, fp: s.high - 8, low: 0x1000, high: s.high, read: read(s)) == [1, 2], "a frame whose second word is past it")
    check(W.walk(pc: 1, lr: 2, fp: s.high + 0x100, low: 0x1000, high: s.high, read: read(s)) == [1, 2], "a frame past it")
    check(W.walk(pc: 1, lr: 2, fp: 0x1004, low: 0x1000, high: s.high, read: read(s)) == [1, 2], "a frame not aligned")
    var loop = s
    loop.words[0x1020] = 0x1000
    check(W.walk(pc: 1, lr: 2, fp: 0x1000, low: 0x1000, high: loop.high, read: read(loop)) == [1, 2, 0x9000, 0x9001], "a frame that points back down ends it")
    var same = s
    same.words[0x1000] = 0x1000
    check(W.walk(pc: 1, lr: 2, fp: 0x1000, low: 0x1000, high: same.high, read: read(same)) == [1, 2, 0x9000], "a frame that points at itself")
    var empty = s
    empty.words[0x1028] = 0
    check(W.walk(pc: 1, lr: 2, fp: 0x1000, low: 0x1000, high: empty.high, read: read(empty)) == [1, 2, 0x9000], "no return address: the end")
    check(W.walk(pc: 1, lr: 2, fp: 0, low: 0, high: 8, read: { outside.append($0); return 0 }) == [1, 2], "a stack too small for a frame")
    check(outside.isEmpty, "nothing read outside the stack: \(outside.map { String($0, radix: 16) })")
}

// MARK: - TEST ONLY: the variables' words

do {
    check(W.pair("1 3", max: 60)! == (1, 3) && W.pair(" 0.5   8 ", max: 120)! == (0.5, 8), "two numbers")
    for bad in [nil, "", "3", "1 2 3", "a 3", "3 b", "0 3", "3 0.05", "61 3", "3 61", "-1 3", "nan 3", "inf 3"] as [String?] {
        check(W.pair(bad, max: 60) == nil, "refused: \(bad ?? "none")")
    }
    let t = W.Times()
    check(t.tick == 20 && t.leeway == 5 && t.limit == 60, "the times without a test")
    check(W.Times(tick: 0.3, limit: 2) == { var x = W.Times(); x.tick = 0.3; x.leeway = 0; x.limit = 2; return x }(), "a test's times, on the dot")
}

// MARK: - Opening itself again: the time

typealias O = ReopenPolicy
do {
    check(O.most == 3 && O.within == 3600 && O.sleepSign == 1 && O.slack == 1 && O.launchedWithin == 60, "3 in an hour")
    check(O.key == "SillReopenWhenStuck", "the hidden default's name")
    let every = 26.0
    // Awake and running all along: the time since the last answer, to the bit.
    var s = O.Seen()
    check(s.stuck(at: 5) == 0, "nothing seen yet")
    s.tick(at: 0, asleep: 100, every: every); s.answered(at: 0.25)
    for t in [20.0, 40, 60] { s.tick(at: t, asleep: 100, every: every) }
    check(s.stuck(at: 60) == 59.75 && s.stuck(at: 80) == 79.75, "since the answer: \(s.stuck(at: 60))")
    s.answered(at: 70)
    check(s.stuck(at: 70) == 0 && s.stuck(at: 75) == 5, "an answer starts it afresh")
    // Never answered at all: from the first tick.
    s = O.Seen()
    s.tick(at: 100, asleep: 0, every: every); s.tick(at: 120, asleep: 0, every: every)
    check(s.stuck(at: 120) == 20, "from the first ask")
    // The Mac slept eight hours, 50 s into a hang: all of it again from the wake.
    s = O.Seen()
    s.tick(at: 0, asleep: 0, every: every); s.answered(at: 0)
    for t in [20.0, 40] { s.tick(at: t, asleep: 0, every: every) }
    s.tick(at: 60, asleep: 28_800, every: every)
    check(s.stuck(at: 60) == 0, "the first tick after a wake: afresh")
    s.tick(at: 80, asleep: 28_800, every: every); s.tick(at: 100, asleep: 28_800.2, every: every)
    check(s.stuck(at: 100) == 40, "counted from there, the clocks a little apart or not")
    // A Mac that wakes for a moment every few minutes (Power Nap) never gets there.
    s = O.Seen()
    var worst = 0.0
    for i in 0..<200 { s.tick(at: Double(i) * 20, asleep: Double(i / 2) * 900, every: every); worst = max(worst, s.stuck(at: Double(i) * 20)) }
    check(worst <= 20, "short wakes never add up: \(worst)")
    // This process did not run for 500 s: one tick's worth.
    s = O.Seen()
    s.tick(at: 0, asleep: 0, every: every); s.answered(at: 0)
    s.tick(at: 20, asleep: 0, every: every); s.tick(at: 520, asleep: 0, every: every)
    check(s.stuck(at: 520) == 46, "20 s, then a gap counted as 26: \(s.stuck(at: 520))")
    // The gap before an answer is none of the next hang's.
    s.answered(at: 1000); s.tick(at: 1010, asleep: 0, every: every)
    check(s.stuck(at: 1010) == 10, "from the answer, not the tick before it: \(s.stuck(at: 1010))")
    s.tick(at: 1100, asleep: 0, every: every)
    s.answered(at: 1200); s.tick(at: 1210, asleep: 0, every: every)
    check(s.stuck(at: 1210) == 10, "nor what was lost before it: \(s.stuck(at: 1210))")
    s.tick(at: 1300, asleep: 0, every: every); s.tick(at: 1310, asleep: 50, every: every); s.tick(at: 1330, asleep: 50, every: every)
    check(s.stuck(at: 1330) == 20, "nor before a wake: \(s.stuck(at: 1330))")

    // A question until 85 s, answered then: what comes after it has its own 60 s (GitHub's runs of #673 and #717).
    s = O.Seen()
    s.question(until: 5)
    check(s.stuck(at: 9) == 0, "a question before the first tick: nothing counted yet")
    s.tick(at: 0, asleep: 0, every: every); s.answered(at: 0)
    for t in [20.0, 40, 60, 80] { s.tick(at: t, asleep: 0, every: every) }
    s.question(until: 85); s.tick(at: 100, asleep: 0, every: every)
    check(s.stuck(at: 100) == 15, "from the answer to the question: \(s.stuck(at: 100))")
    s.question(until: 85); s.question(until: 30)
    check(s.stuck(at: 100) == 15, "the same one, or one before it, again: \(s.stuck(at: 100))")
    s.tick(at: 200, asleep: 0, every: every)
    check(s.stuck(at: 200) == 41, "a gap after it still counts as a tick: \(s.stuck(at: 200))")
    s.question(until: 210); s.tick(at: 220, asleep: 0, every: every)
    check(s.stuck(at: 220) == 10, "nothing lost before a question counts after it: \(s.stuck(at: 220))")

    // The main run loop, asked beside the main queue.
    var l = O.LoopAsk()
    l.turned()                      // an old ask's, answered late
    check(l.tick() == (false, true), "asked at the first tick")
    check(l.tick() == (false, false) && l.tick() == (false, false), "a thread that is stuck: never asked twice, never runs")
    l.turned()
    check(l.tick() == (true, true), "answered: it runs, and is asked again")
    check(l.tick() == (false, false), "and is stuck from here")
}

// MARK: - Opening itself again: the decision

do {
    let f = O.Facts(stuck: 60, limit: 60, wall: 100_000)
    func j(_ change: (inout O.Facts) -> Void) -> O.Act { var x = f; change(&x); return O.judge(x) }
    check(O.judge(f) == .reopen(1), "60 s: reopened, the first")
    check(j { $0.stuck = 59.9 } == .wait, "not before")
    check(j { $0.stuck = 3; $0.limit = 2 } == .reopen(1) && j { $0.stuck = 1; $0.limit = 2 } == .wait, "a test's limit")
    check(j { $0.on = false } == .stay(.off), "turned off for the run")
    check(j { $0.opens = false } == .stay(.notApp), "no Sill.app to open")
    check(j { $0.loopRuns = true } == .hold(.question), "a panel's loop turns: a question")
    check(j { $0.asks = true } == .hold(.question), "a call macOS may ask about")
    check(j { $0.updating = true } == .hold(.update), "an update's watcher")
    // Held or stayed whatever the time says; the bound before the holds, which end.
    check(j { $0.past = [99_000, 99_100, 99_200]; $0.asks = true } == .stay(.bound), "the bound first")
    check(j { $0.past = [99_000, 99_100] } == .reopen(3), "the third in an hour")
    check(j { $0.past = [99_000, 99_100, 99_200] } == .stay(.bound), "never a fourth")
    check(j { $0.past = [96_400, 99_100, 99_200] } == .reopen(3), "an hour old no longer counts")
    check(j { $0.past = [96_401, 99_100, 99_200] } == .stay(.bound), "a second less does")
    check(j { $0.past = [100_000, 100_000, 100_000] } == .stay(.bound), "this very moment counts")
    check(j { $0.past = [200_000, 200_001, 200_002] } == .reopen(1), "a clock set back since: not held for a day")
    check(j { $0.past = O.records("99000.000 stuck none\n99100.000 crash away\n99200.000 crash none\n").map(\.at) } == .stay(.bound), "crashes' reopenings count towards the bound")

    // A Sill that is stuck again right after every start, for a week: 3 reopenings, then none (nothing starts a next one).
    var records: [O.Record] = [], wall = 1_000_000.0, lives = 1
    while lives < 1000 {
        var x = f; x.wall = wall; x.past = records.map(\.at)
        guard case .reopen(let n) = O.judge(x) else { break }
        check(n == lives, "counted: \(n)")
        records = O.records(O.text(records, adding: .init(at: wall, why: .stuck, owed: nil)))
        lives += 1
        wall += 75
    }
    check(lives == 4, "three reopenings, then the fourth Sill stays: \(lives) lives")
    // Whatever the gaps, never more than 3 in any hour.
    var rng = Rand(state: 0x2EB00)
    for _ in 0..<2_000 {
        var kept: [O.Record] = [], all: [Double] = [], t = 0.0
        for _ in 0..<30 {
            t += Double(rng.int(60...3000))
            var x = f; x.wall = t; x.past = kept.map(\.at)
            if case .reopen = O.judge(x) { kept = O.records(O.text(kept, adding: .init(at: t, why: .stuck, owed: nil))); all.append(t) }
        }
        let most = all.map { a in all.filter { $0 >= a && $0 - a < 3600 }.count }.max() ?? 0
        if most > 3 || kept.count > 3 { check(false, "\(most) in an hour, \(kept.count) kept"); break }
    }
}

// MARK: - Opening itself again: the record, and the words

do {
    let r = O.Record(at: 1_766_400_000.5, why: .stuck, owed: true)
    check(r.text == "1766400000.500 stuck away", r.text)
    for owed in [nil, true, false] as [Bool?] { for why in [O.Record.Why.stuck, .dark, .crash] {
        let x = O.Record(at: 12.25, why: why, owed: owed)
        check(O.Record(Substring(x.text)) == x, "there and back: \(x.text)")
    } }
    for bad in ["", "12", "12 stuck", "x stuck none", "inf stuck none", "12 else none", "12 stuck far", "12 stuck none more"] {
        check(O.Record(Substring(bad)) == nil, "refused: \(bad)")
    }
    check(O.records("12.000 stuck none\nnonsense\n13.000 dark home\n").map(\.at) == [12, 13], "a broken line is left out")
    let text = O.text([.init(at: 100, why: .dark, owed: nil), .init(at: 5000, why: .stuck, owed: nil), .init(at: 9000, why: .stuck, owed: nil)],
                      adding: .init(at: 6000, why: .stuck, owed: false))
    check(text == "5000.000 stuck none\n6000.000 stuck home\n", "those that count, then the new one last: \(text)")
    let past = [O.Record(at: 100, why: .stuck, owed: nil), O.Record(at: 200, why: .dark, owed: true)]
    check(O.launched(past, now: 205) == past[1] && O.launched(past, now: 260) == past[1], "a launch within a minute is Sill's own")
    check(O.launched(past, now: 260.1) == nil && O.launched(past, now: 199) == nil && O.launched([], now: 5) == nil, "a later one, or none, is not")
    // A crash's counts with the rest, but the launch after it is told by a record of its own (CrashReopen).
    check(O.launched(past + [.init(at: 203, why: .crash, owed: true)], now: 205) == nil, "a crash's reopening is not told here")

    check(O.goLine(2) == "Watch: Sill quits and opens itself again now, so devices can connect again (2 of at most 3 in an hour).", O.goLine(2))
    check(O.openedLine(1) == "Watch: Sill opened itself again because its main thread had stopped answering (1 of at most 3 in an hour); the lines before say what it was in.", O.openedLine(1))
    check(O.stayLine(.bound)?.contains("3 times in the last hour") == true, "the bound says the number")
    for s in [O.Stay.off, .bound, .unremembered, .notStarted("x")] { check(O.stayLine(s)?.hasPrefix("Watch: ") == true && O.stayLine(s)?.hasSuffix(" Quit Sill and open it again.") == true, "what to do: \(s)") }
    check(O.stayLine(.notApp)?.contains("only Sill.app") == true && O.stayLine(.recovered) == nil, "nothing to say of one that answers again")
    check(O.stayLine(.off)?.contains("SillReopenWhenStuck") == true && O.stayLine(.notStarted("open ended with 1"))?.contains("(open ended with 1)") == true, "why")
    check(O.holdLine(.question).contains("a question on this Mac's screen") && O.holdLine(.update).contains("an update"), "the holds")
    check(O.putBackLine(keys: 0, buttons: 0, windows: 0, dry: false) == nil, "nothing left behind: no line")
    check(O.putBackLine(keys: 1, buttons: 0, windows: 2, dry: false)
          == "Watch: before it went, Sill let go of what a device held down (1 key, 0 buttons) and put 2 windows back that Sill had sized for a device.", "both")
    check(O.putBackLine(keys: 0, buttons: 1, windows: 0, dry: true) == "Watch: before it went, Sill would have let go of what a device held down (0 keys, 1 button).", "a dry run says so")
    var c = W.Crumbs()
    c.enter("the keychain", at: 1, mayAsk: true); c.enter("inside it", at: 2)
    check(c.mayAsk, "a call that may ask, around another"); c.leave(at: 3)
    check(c.mayAsk && c.askedUntil == nil, "still, and the other's end is no question's"); c.leave(at: 4)
    check(!c.mayAsk && c.askedUntil == 4, "left, and when")
    c.enter("another", at: 5); c.leave(at: 6); c.leave(at: 7)
    check(c.askedUntil == 4, "a call that asks nothing, and a leave too many, change nothing: \(String(describing: c.askedUntil))")
}

// MARK: - For real: the whole watch, then the main thread's calls

// Each of these holds a real main queue: not worth it once a rule is wrong, nor for the text alone.
if failures > 0 { print("\(checks) checks, \(failures) failed"); exit(1) }
if !wiringOnly {

/// What the watch asks for, and what it is told.
final class Asked: @unchecked Sendable {
    let lock = NSLock()
    var past: [Double] = [], updating = false, went = 0, still = false, wentAt = 0.0
    func with<T>(_ f: (Asked) -> T) -> T { lock.lock(); defer { lock.unlock() }; return f(self) }
}
let asked = Asked()
let reopening = MainWatch.Reopening(on: true, opens: true, past: { asked.with { $0.past } }, updating: { asked.with { $0.updating } },
                                    go: { still in let s = still(); asked.with { $0.went += 1; $0.still = s; $0.wentAt = MainWork.uptime() }; return .notStarted("the check") })

/// Where `printed` keeps what the watch prints, and that so far.
let file = FileManager.default.temporaryDirectory.appendingPathComponent("main-watch-\(getpid()).txt")
func soFar() -> [String] {
    fflush(stdout)
    return ((try? String(contentsOf: file, encoding: .utf8)) ?? "").split(separator: "\n").map(String.init)
}
/// What the watch prints while `body` runs.
func printed(_ body: () -> Void) -> [String] {
    FileManager.default.createFile(atPath: file.path, contents: nil)
    fflush(stdout)
    let saved = dup(1), to = open(file.path, O_WRONLY | O_TRUNC)
    dup2(to, 1); close(to)
    body()
    fflush(stdout)
    dup2(saved, 1); close(saved)
    defer { try? FileManager.default.removeItem(at: file) }
    return soFar()
}
func turn(_ s: Double) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }
/// `step` again and again until `line` is printed: the event, however slow the machine. The limit only ends a watch that never
/// says it.
func wait(for line: String, _ step: () -> Void) {
    let end = MainWork.uptime() + 10
    while MainWork.uptime() < end, !soFar().contains(where: { $0.hasPrefix(line) }) { step() }
}
/// The main thread held until `line` is printed, and for two ticks more, for what must not come.
func hold(until line: String) { wait(for: line) { Thread.sleep(forTimeInterval: 0.05) }; Thread.sleep(forTimeInterval: 0.45) }
let back = "Watch: Sill's main thread answers again, after "

do {
    let read = DispatchSemaphore(value: 0)
    var before = -1
    Thread.detachNewThread { before = MainStack.addresses().count; read.signal() }
    read.wait()
    check(before == 0, "nothing read before the main thread was noted: \(before)")
}

// A close watch, its times a fifth: a main thread held with no change of Sill's displays before it, then right after one.
do {
    let w = MainWatch(times: W.Times(tick: 20, limit: 60, closeTick: 0.2, closeLimit: 1))
    func held(after change: Bool) -> [String] {
        printed {
            if change { w.closely() }
            Thread.sleep(forTimeInterval: 1.7)
            turn(0.5)
            if change { wait(for: back) { turn(0.05) } }
        }
    }
    w.start(appKitLoop: true, testHost: false, reopening: reopening, environment: [:])
    turn(0.2)
    let plain = held(after: false)
    check(plain.isEmpty, "with no change the hold is nothing yet: \(plain)")
    let lines = held(after: true)
    let hung = lines.filter { $0.contains("has not answered for") }
    check(hung.count == 1 && hung[0].hasPrefix("Watch: Sill's main thread has not answered for 1 s (it last did at "), "for real: said once, a second (a fifth of five) after the change: \(hung)")
    check(lines.contains(W.callsLine) && lines.contains { $0.hasPrefix("Watch:   0 libsystem_kernel.dylib ") }, "with the main thread's calls: \(lines.dropFirst().first ?? "none")")
    check(lines.filter { $0.hasPrefix("Watch: Sill's main thread answers again, after ") }.count == 1, "and that it answers again: \(lines.last ?? "none")")
    check(asked.with { $0.went } == 0 && !lines.contains { $0.contains("opens itself again") || $0.contains("stays as it is") }, "said after 5 s, and nothing of a reopening before 60: \(lines)")
    withExtendedLifetime(w) {}           // its timer goes with it, before the next watch's lines are read
}

// The whole watch over a main queue held for two seconds: what it prints, read back.
do {
    let lines = printed {
        MainWatch.shared.start(appKitLoop: true, testHost: true, reopening: reopening, environment: ["SILL_TEST_MAIN_WATCH": "0.2 1", "SILL_TEST_MAIN_STALL": "0.5 2.2"])
        MainWatch.shared.start(appKitLoop: true, testHost: true, reopening: reopening, environment: ["SILL_TEST_MAIN_STALL": "0.1 9"])      // once only
        turn(3.6)
        wait(for: back) { turn(0.05) }
    }
    check(lines.first == "Test watch: the main queue is held for 2 s in 0 s (SILL_TEST_MAIN_STALL).", "the test's own line: \(lines.first ?? "none")")
    let hung = lines.filter { $0.contains("has not answered for") }
    check(hung.count == 1 && hung[0].hasPrefix("Watch: Sill's main thread has not answered for 1 s (it last did at ") && hung[0].hasSuffix(" Sill is in the test's own hold there, for 0 s.")
          || hung.count == 1 && hung[0].hasSuffix(" Sill is in the test's own hold there, for 1 s."), "said once, naming what Sill is in: \(hung)")
    check(lines.contains(W.callsLine), "then its calls")
    let calls = lines.filter { $0.hasPrefix("Watch:   ") }
    check(calls.count >= 5 && calls.count <= W.frames && calls[0].hasPrefix("Watch:   0 libsystem_kernel.dylib "), "a line each, the innermost first: \(calls.first ?? "none") (\(calls.count))")
    check(lines.filter { $0.hasPrefix("Watch: Sill's main thread answers again, after ") }.count == 1, "and that it answers again, once: \(lines.last ?? "none")")
    let go = lines.firstIndex(of: O.goLine(1)) ?? -1
    check(asked.with { $0.went } == 1 && asked.with { $0.still }, "opened again once, the main thread stuck still: \(asked.with { $0.went })")
    check(go > (lines.lastIndex { $0.hasPrefix("Watch:   ") } ?? 99), "said after the calls: \(go)")
    check(lines.filter { $0 == O.stayLine(.notStarted("the check")) }.count == 1, "and that it did not, once")
    print("the watch over a held main queue: \(lines.count) lines, \(calls.count) calls")

    /// The main queue held once more by `body`, the watch's lines until it answers again, and whether it was asked to open Sill
    /// again. (Until 2026-12-27 the lines ended 0.6 s on, answered or not: on a slow machine the main thread was then stuck for
    /// real while the check went on, and the watch said so.)
    func held(_ body: @escaping () -> Void) -> (lines: [String], went: Bool) {
        turn(0.05)
        asked.with { $0.went = 0 }
        let l = printed { DispatchQueue.main.async(execute: body); wait(for: back) { turn(0.05) } }
        check(l.filter { $0.contains("has not answered for") }.count == 1, "a hang of its own each time: \(l)")
        return (l, asked.with { $0.went } > 0)
    }
    // A panel run from within the main queue: its loop turns, the queue does not. (The loop's modes are the common ones.)
    // A timer keeps it turning, as a panel's own events do: a loop with nothing to wait for ends at once.
    // Then half a second of the same work: the question is over, the main queue has not answered yet, and Sill is not stuck.
    // By one clock: it may be asked for a second (the limit) after the question's end, never before, however slow the machine.
    var ended = 0.0
    func early(_ r: (lines: [String], went: Bool)) -> Bool { r.went && asked.with { $0.wentAt } - ended < 0.95 }
    var r = held {
        let events = Timer.scheduledTimer(withTimeInterval: 0.02, repeats: true) { _ in }
        wait(for: O.holdLine(.question)) { turn(0.05) }
        turn(0.45)
        events.invalidate()
        ended = MainWork.uptime()
        Thread.sleep(forTimeInterval: 0.5)
    }
    check(!early(r) && r.lines.filter { $0 == O.holdLine(.question) }.count == 1, "a loop that turns is a question: \(r.lines.suffix(3))")
    // A call macOS may ask about, and the same without that word.
    r = held {
        MainWork.run("the keychain", mayAsk: true) { hold(until: O.holdLine(.question)); ended = MainWork.uptime() }
        Thread.sleep(forTimeInterval: 0.5)
    }
    check(!early(r) && r.lines.filter { $0 == O.holdLine(.question) }.count == 1, "said again for the next hang: \(r.lines.suffix(3))")
    asked.with { $0.updating = true }
    r = held { MainWork.run("the keychain") { hold(until: O.holdLine(.update)) } }
    check(!r.went && r.lines.filter { $0 == O.holdLine(.update) }.count == 1, "an update: \(r.lines.suffix(3))")
    let now = Date().timeIntervalSince1970
    asked.with { $0.updating = false; $0.past = [now - 300, now - 200, now - 100] }
    r = held { hold(until: O.stayLine(.bound)!) }
    check(!r.went && r.lines.filter { $0 == O.stayLine(.bound) }.count == 1, "the bound, once: \(r.lines.suffix(3))")
    // Nothing of a reopening is said of a main queue that is only slow: the hang's own line comes first.
    let said = r.lines.firstIndex { $0.contains("has not answered for") } ?? 99, bound = r.lines.firstIndex { $0 == O.stayLine(.bound) } ?? -1
    check(bound > said, "after the hang is said, never before: \(bound), \(said)")
}

// This process's own main thread, held for real: every call of it placed.

/// Holds the main thread in a wait that another thread ends.
@inline(never)
func heldInThisCheck(_ s: DispatchSemaphore) -> Int { s.wait(); return checks }

do {
    let held = DispatchSemaphore(value: 0)
    var frames: [MainWatchPolicy.Frame] = []
    MainStack.note()
    check(MainStack.addresses().isEmpty, "never read from the main thread itself")
    Thread.detachNewThread {
        MainStack.note()             // from another thread: nothing changes
        usleep(300_000)              // the main thread is in its wait by now
        frames = MainStack.addresses().enumerated().map { MainStack.frame($0.element, innermost: $0.offset == 0) }
        held.signal()
    }
    check(heldInThisCheck(held) >= 0, "")
    let me = URL(fileURLWithPath: CommandLine.arguments[0]).lastPathComponent
    check(frames.count >= 4, "its calls read: \(frames.count)")
    check(frames.first?.image == "libsystem_kernel.dylib", "innermost, the kernel's wait: \(frames.first?.image ?? "none")")
    check(frames.dropFirst().prefix(4).contains { $0.image == "libdispatch.dylib" }, "then the semaphore's: \(frames.map(\.image))")
    check(frames.contains { $0.image == me }, "then this check's own function: \(frames.map(\.image))")
    check(frames.last?.image == "dyld" || frames.contains { $0.image == me && ($0.symbol ?? "") .contains("main") }, "out to where the program starts: \(frames.suffix(2))")
    check(!frames.contains { $0.image == "?" }, "every call placed: \(frames.map { W.frameLine(0, $0) })")
}

}       // not wiringOnly

// MARK: - The wiring, read as text

let root = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : FileManager.default.currentDirectoryPath)
func source(_ path: String) -> String { (try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)) ?? "" }
func count(_ text: String, _ s: String) -> Int { s.components(separatedBy: text).count - 1 }
/// The text from `start` up to `end` after it; empty when either is missing.
func part(_ s: String, from start: String, to end: String) -> String {
    guard let a = s.range(of: start), let b = s.range(of: end, range: a.upperBound..<s.endIndex) else { return "" }
    return String(s[a.lowerBound..<b.lowerBound])
}

do {
    let sink = source("Sources/SillMenuBar/CameraSink.swift")
    check(count("cmio.async", sink) == 1, "every CoreMediaIO call of the sink goes through `call`, which bounds it: \(count("cmio.async", sink)) places queue one")
    let call = part(sink, from: "    private func call(_ what: CameraSinkPolicy.Call", to: "\n    }\n")
    check(call.contains("guard calls.withLock({ $0.takes(what) }) else { return false }") && call.contains("$0.began(what, at: Self.now)")
          && call.contains("$0.ended(at: Self.now)") && call.contains("self?.lookAtCalls()"), "a call is refused behind a stuck one, noted as it begins and ends, and looked at")
    check(call.contains("        if what != .read || connection == nil { q.asyncAfter(deadline: .now() + CameraSinkPolicy.callWait + 0.05)"),
          "every call is looked at on its own but the reads the feed's timer watches")
    let read = part(sink, from: "    private func readDemand() {", to: "\n    }\n")
    check(read.contains("if calls.withLock({ $0.dueIn(at: Self.now) }) == 0 { lookAtCalls() }"), "which looks once the read before is late")
    let away = part(sink, from: "    func accountOnScreen(_ here: Bool) {", to: "    // MARK: The calls, each with its bound")
    check(away.contains("guard screen.saw(here: here, at: Self.now), enabled else { return }") && away.contains("            round += 1\n            asking = nil\n            stopFeeding()\n"),
          "off the screen: what is on its way set aside, the feed stopped")
    check(away.contains("self.call(.check)"), "and CoreMediaIO asked once whether it still answers")
    let look = part(sink, from: "    private func look() {", to: "        listRead = true\n")
    check(look.contains("switch screen.ask(at: Self.now) {") && look.contains("case .whenBack:\n            lookWhenBack = true\n            return\n"), "nothing is looked for while the account is off the screen")
    check(sink.contains("CMIOObjectPropertySelector(kCMIOHardwarePropertySuspendedBySystem)) == 1 {\n                q.async { self.suspended(n) }\n                return\n"),
          "nor while CoreMediaIO counts it as switched away")

    let lock = source("Sources/SillHost/SessionLock.swift")
    let looked = part(lock, from: "    private func look(cause: String", to: "    /// The reader's look at `now`")
    let after = part(looked, from: "flipped, screenNow)\n        }\n", to: "if let line { print(line) }")
    check(after.contains("if let screenNow { onScreen?(screenNow) }"), "the screen's witness reaches the camera before anything else of a look")
    check(looked.contains("let screenNow = gate.consoleTaken == taken ? nil : !taken\n            let after = gate.setConsoleTaken(taken).now"), "at a change alone, read before it is stored")
    let register = part(lock, from: "    private func registerScreen() {", to: "\n    }\n")
    check(register.contains("notify_register_dispatch(names[0],") && register.contains("notify_register_dispatch(names[1],"), "both of the screen's names heard on the lock's own queue")

    let model = source("Sources/SillMenuBar/AppModel.swift")
    let start = part(model, from: "    func start() {", to: "StreamCoordinator(config:")
    check(start.contains("SessionLock.shared.onScreen = { [cameraSink] here in cameraSink.accountOnScreen(here) }"), "Sill.app's sink hears it, set before the host starts")

    let coordinator = source("Sources/SillHost/StreamCoordinator.swift")
    check(part(coordinator, from: "    package func start(preselect:", to: "for line in testHookLines").contains("MainWatch.shared.start(appKitLoop: appKitLoop, testHost: server.isTestHost,\n                               reopening: Reopener.start(real: isSillApp, testHost: server.isTestHost))"),
          "the watch starts with the host, and only Sill.app itself is opened again")
    check(coordinator.contains("        isSillApp = PrivacyPolicy.locksForReal(synthetic: synthetic, bundled: !testHooks)\n"), "which is what may lock and darken")
    check(coordinator.contains("if let away = reopened.owed { privacy.takeOver(away: away) }") && coordinator.contains("if let line = reopened.line { print(line) }"),
          "a Sill that opened itself again says so, and takes the lock it owes over")
    check(coordinator.contains("didSet { LeftBehind.windows(fits.entries.values.map { ($0.handle.element, $0.record) }) }"), "the windows Sill sized noted for an end")
    for (what, place) in [("a change of this Mac's lock", "private func lockChanged() async {"), ("a change of this Mac's displays", "displays.watchReconfiguration {"),
                          ("a device's arrival", "server.onClientConnected = {"), ("a device's message", "private func handle(_ message: StreamMessage"),
                          ("a switch of what streams", "    func select(_ source: StreamSource"),
                          ("a wake, or the screens' sleep", "        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification")] {
        let at = coordinator.range(of: place).map { String(coordinator[$0.lowerBound...].prefix(900)) } ?? ""
        check(at.contains("MainWork.began(\"\(what)\")"), "noted as it begins: \(what)")
    }
    // The main thread waits for no service of macOS's without a bound (the review of 2026-12-21): the lock's queue at an
    // unlock, the controllers' at Quit, the Mac's sound service at launch, the privacy service at each change of the status.
    // An AI agent's step does wait for the queue (`unlockedNow`), on the thread of its own that the AI's connection runs on.
    let agents = part(lock, from: "    package func unlockedNow() -> Bool {", to: "\n    }\n"), agentHost = source("Sources/SillMenuBar/AgentHost.swift")
    check(agents.contains("queue.sync { look(") && part(agentHost, from: "    private static func conditions(", to: "\n    }\n").contains("DispatchQueue.main.sync {"),
          "an AI agent's step looks at the lock off the main thread, which it asks in turn")
    let up = part(lock, from: "    package func lockScreenUpNow() -> Bool {", to: "\n    }\n")
    check(up.contains("queue.async(") && !up.contains("queue.sync") && up.contains("done.wait(timeout: .now() + Self.upNowWait) == .success") && up.contains("            return false\n")
          && lock.contains("private static let upNowWait = 0.5\n") && !lock.replacingOccurrences(of: agents, with: "").contains("queue.sync"), "an unlock waits half a second for the lock's queue, and no answer types nothing")
    let follow = part(coordinator, from: "    private func followUnlock(", to: "\n    }\n")
    check(follow.contains("let up = await SessionLock.shared.lockScreenUp()") && follow.contains("screenLockedNow: up,") && !follow.contains("lockScreenUpNow()"), "what became of it is asked for without holding the main thread")
    let pads = part(source("Sources/SillHost/PadHub.swift"), from: "    func quit() {", to: "\n    }\n")
    check(pads.contains("queue.async {") && !pads.contains("queue.sync") && pads.contains("done.wait(timeout: .now() + 1)"), "Quit waits a second for the controllers")
    let feed = source("Sources/SillHost/SillMicrophoneFeed.swift")
    let made = part(feed, from: "    init(queue: DispatchQueue, app: URL?) {", to: "\n    }\n")
    check(made.contains("state = SillMicrophoneDevice.stateByFiles(app: app)") && !made.contains("SillMicrophoneDevice.read("), "the microphone's feed asks the Mac's sound service nothing as it is made")
    check(part(feed, from: "    func watch() {", to: "\n    }\n").contains("        reread() "), "its first reading is on its own queue")
    let files = part(source("Sources/SillHost/SillMicrophoneDevice.swift"), from: "    package static func stateByFiles(", to: "\n    }\n")
    check(!files.isEmpty && files.contains("feedFound: false") && !files.contains("device(") && !files.contains("AudioObject"), "and what it says until then is the files' alone")
    let access = source("Sources/SillMenuBar/Permissions.swift")
    let observed = part(model, from: "    private func observePresentation() {", to: "\n    }\n")
    let two = part(access, from: "    private func readStatus() {", to: "\n    }\n")
    check(observed.contains("self?.permissions.refreshStatus()") && !observed.contains("permissions.refresh()"), "a change of the status reads the two permissions it shows")
    check(two.contains("CGPreflightScreenCaptureAccess()") && two.contains("AXIsProcessTrusted()") && !two.contains("cameraAccess()") && !two.contains("RemovableVolumesAccess")
          && !two.contains("MacClipboard") && !two.contains("AudioCaptureAccess"), "and no other")
    check(part(access, from: "    func refresh() {", to: "\n    }\n").contains("        readStatus()\n"), "a whole look reads them too")
    let hooks = source("Sources/SillHost/TestHooks.swift")
    check(hooks.contains("\"SILL_TEST_MAIN_WATCH\", \"SILL_TEST_MAIN_STALL\", \"SILL_TEST_REOPEN\""), "the test's variables are said ignored elsewhere")
    check(source("Sources/SillHost/MainWatch.swift").contains("        if close, !stillClose {\n            close = false\n            schedule()\n        }\n"),
          "close no more, it asks every 20 s again: an idle Mac is not woken each second")
    let watchdog = source("Sources/SillHost/PrivacyWatchdog.swift")
    let end = part(watchdog, from: "    private func end(bundlePath: String) -> Never {", to: "\n    }\n")
    if let said = end.range(of: "MainWatch.printCalls()"), let flushed = end.range(of: "HostLog.shared.flush()"), let bound = end.range(of: "_exit(70) }") {
        check(bound.lowerBound < said.lowerBound && said.lowerBound < flushed.lowerBound, "a hung Sill ended behind the black says its calls first, its end already bounded")
    } else { check(false, "a hung Sill ended behind the black says its calls") }
    check(end.contains("Reopener.remember(.dark)") && end.contains("Reopener.launch(command)"), "it is counted with the others, and opened again the same way")

    // The answer starts the reopening's own time afresh. (Only a process that did not run in the middle of a hang shows the
    // difference, hours after its start: read here, its rule is `Seen`'s above.)
    let watch = source("Sources/SillHost/MainWatch.swift")
    check(part(watch, from: "            DispatchQueue.main.async { [self] in\n", to: "                if let after {").contains("                    s.seen.answered(at: now)\n"),
          "each answer of the main queue told to the reopening's time")

    // The reopening itself: nothing ends before its successor started, and every wait has an end.
    let reopener = source("Sources/SillHost/Reopener.swift")
    let go = part(reopener, from: "    private static func go(_ command: [String]", to: "\n    }\n")
    let steps = ["within(2) { fflush(stdout); HostLog.shared.flush() }", "guard still() else { return .recovered }", "guard remember(.stuck) else { return .unremembered }",
                 "within(3) { LeftBehind.putRight(dry: dry) }", "try launch(command)", "return .notStarted(\"open ended", "return .notStarted(error", "        _exit(70)"]
    let places = steps.map { go.range(of: $0)?.lowerBound }
    check(!places.contains(nil) && zip(places, places.dropFirst()).allSatisfy { $0! < $1! }, "the log on the disk, still stuck, counted, put right, started, then ended: \(places.map { $0 != nil })")
    check(count("_exit(", reopener) == 1, "one end")
    check(part(reopener, from: "        if real {\n", to: "        return MainWatch.Reopening").contains("command = DarkenPolicy.reopenCommand(bundlePath: Bundle.main.bundleURL.path)")
          && reopener.contains("} else if testHost, let path = env[\"SILL_TEST_REOPEN\"]"), "Sill.app by the watchdog's command, a test host only with its variable")
    check(reopener.contains("        return ReopenCount.remember(") && source("Sources/SillHost/ReopenCount.swift").contains("        return records(in: folder).last?.text == r.text\n"), "the count read back before anything ends")
    let right = part(reopener, from: "    static func putRight(dry: Bool) {", to: "\n    }\n}")
    check(right.contains("        if !dry {\n") && right.contains("VirtualStage.emergencyRestore()") && right.contains("s.keys.subtracting(modifiers).sorted() + modifiers.sorted()"),
          "a dry run posts and moves nothing; the modifiers up last; the window on Sill's display home")
    let injector = source("Sources/SillHost/InputInjector.swift")
    check(injector.contains("LeftBehind.posted(event.type)") && injector.contains("LeftBehind.key(stroke.virtualKey, down: stroke.down)"), "what devices hold down noted at every post")
    check(source("Sources/SillHost/PrivacyLock.swift").contains("private var state: PrivacyPolicy.State { didSet { LeftBehind.owes(state.owed) } }"), "the lock owed noted at every change")
    check(count("MainWork.run(\"the keychain\", mayAsk: !dataProtection)", source("Sources/SillHost/KeychainIdentityStore.swift")) == 4, "every call of the login keychain may be a question; the data-protection one never asks")
    let permissions = source("Sources/SillMenuBar/Permissions.swift")
    check(permissions.contains("mayAsk: true) { CGRequestScreenCaptureAccess() }") && permissions.contains("mayAsk: true) { AXIsProcessTrustedWithOptions(options) }"), "and macOS's two alerts")
    check(start.contains("Reopener.whileUpdating { UpdateInstaller.readNote(AppUpdater.pendingNote) != nil }"), "an update that proves itself is its watcher's, set before the host starts")
    // The modal-loop rule holds: Sill.app runs no panel or alert as a modal loop. (A menu it pops up turns the main loop, which
    // answers the watch.)
    let app = root.appendingPathComponent("Sources/SillMenuBar")
    let modal = ((try? FileManager.default.contentsOfDirectory(atPath: app.path)) ?? []).filter { $0.hasSuffix(".swift") }.flatMap { file in
        source("Sources/SillMenuBar/" + file).split(separator: "\n").filter { line in
            !line.drop(while: { $0 == " " }).hasPrefix("//") && [".runModal(", "beginModalSession"].contains { line.contains($0) }
        }.map { file + ": " + $0 }
    }
    check(modal.isEmpty, "no modal panel of Sill's own: \(modal)")
}

print("\(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
