import Darwin
import Foundation

// The watch on Sill's main queue (Sources/SillHost/MainWatchPolicy.swift and MainWatch.swift, compiled with this file):
// the asks and when a hang is said, step by step and through 20,000 random lives; what the line says Sill was doing; the
// calls' lines and the walk up a stopped thread's frames, over a made-up stack; then this process's own main thread held
// in a function of this file while another thread reads its calls, and the whole watch run over a held main queue. Last,
// the wiring of the 2026-12-21 fix, read as text in the repository given as the first argument.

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
    c.leave()
    check(c.words(at: 95) == "Sill is in the keychain there, for 75 s.", "back in the outer: \(c.words(at: 95))")
    c.leave()
    check(c.words(at: 95) == "The last thing Sill noted there: asking macOS for Launch at Login, 65 s ago.", c.words(at: 95))
    c.leave()                       // one leave too many
    check(c.inside.isEmpty, "an extra leave leaves nothing")
    c.began("a wake", at: 100)
    check(c.words(at: 101) == "The last thing Sill noted there: a wake, 1 s ago.", c.words(at: 101))
    check(W.seconds(-3) == "0 s" && W.seconds(59.99) == "59 s", "whole seconds, none below zero")
}

// MARK: - The lines

do {
    let line = W.hungLine(62.4, since: "17:14:51", crumbs: "The last thing Sill noted there: a wake, 60 s ago.")
    check(line == "Watch: Sill's main thread has not answered for 62 s (it last did at 17:14:51): until it does, no device gets an answer and this log no status line. If it stays so, quit Sill and open it again. The last thing Sill noted there: a wake, 60 s ago.", line)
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

// MARK: - For real: the whole watch, then the main thread's calls

do {
    let read = DispatchSemaphore(value: 0)
    var before = -1
    Thread.detachNewThread { before = MainStack.addresses().count; read.signal() }
    read.wait()
    check(before == 0, "nothing read before the main thread was noted: \(before)")
}

/// What `body` prints.
func printed(_ body: () -> Void) -> [String] {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent("main-watch-\(getpid()).txt")
    FileManager.default.createFile(atPath: file.path, contents: nil)
    fflush(stdout)
    let saved = dup(1), to = open(file.path, O_WRONLY | O_TRUNC)
    dup2(to, 1); close(to)
    body()
    fflush(stdout)
    dup2(saved, 1); close(saved)
    defer { try? FileManager.default.removeItem(at: file) }
    return ((try? String(contentsOf: file, encoding: .utf8)) ?? "").split(separator: "\n").map(String.init)
}

// A close watch, its times a fifth: a main thread held with no change of Sill's displays before it, then right after one.
do {
    let w = MainWatch(times: W.Times(tick: 20, limit: 60, closeTick: 0.2, closeLimit: 1))
    func held(after change: Bool) -> [String] {
        printed {
            if change { w.closely() }
            Thread.sleep(forTimeInterval: 1.7)
            RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        }
    }
    w.start(appKitLoop: true, testHost: false, environment: [:])
    RunLoop.main.run(until: Date().addingTimeInterval(0.2))
    let plain = held(after: false)
    check(plain.isEmpty, "with no change the hold is nothing yet: \(plain)")
    let lines = held(after: true)
    let hung = lines.filter { $0.contains("has not answered for") }
    check(hung.count == 1 && hung[0].hasPrefix("Watch: Sill's main thread has not answered for 1 s (it last did at "), "for real: said once, a second (a fifth of five) after the change: \(hung)")
    check(lines.contains(W.callsLine) && lines.contains { $0.hasPrefix("Watch:   0 libsystem_kernel.dylib ") }, "with the main thread's calls: \(lines.dropFirst().first ?? "none")")
    check(lines.filter { $0.hasPrefix("Watch: Sill's main thread answers again, after ") }.count == 1, "and that it answers again: \(lines.last ?? "none")")
    withExtendedLifetime(w) {}           // its timer goes with it, before the next watch's lines are read
}

// The whole watch over a main queue held for two seconds: what it prints, read back.
do {
    let lines = printed {
        MainWatch.shared.start(appKitLoop: true, testHost: true, environment: ["SILL_TEST_MAIN_WATCH": "0.2 1", "SILL_TEST_MAIN_STALL": "0.5 2.2"])
        MainWatch.shared.start(appKitLoop: true, testHost: true, environment: ["SILL_TEST_MAIN_STALL": "0.1 9"])      // once only
        RunLoop.main.run(until: Date().addingTimeInterval(3.6))
    }
    check(lines.first == "Test watch: the main queue is held for 2 s in 0 s (SILL_TEST_MAIN_STALL).", "the test's own line: \(lines.first ?? "none")")
    let hung = lines.filter { $0.contains("has not answered for") }
    check(hung.count == 1 && hung[0].hasPrefix("Watch: Sill's main thread has not answered for 1 s (it last did at ") && hung[0].hasSuffix(" Sill is in the test's own hold there, for 0 s.")
          || hung.count == 1 && hung[0].hasSuffix(" Sill is in the test's own hold there, for 1 s."), "said once, naming what Sill is in: \(hung)")
    check(lines.contains(W.callsLine), "then its calls")
    let calls = lines.filter { $0.hasPrefix("Watch:   ") }
    check(calls.count >= 5 && calls.count <= W.frames && calls[0].hasPrefix("Watch:   0 libsystem_kernel.dylib "), "a line each, the innermost first: \(calls.first ?? "none") (\(calls.count))")
    check(lines.filter { $0.hasPrefix("Watch: Sill's main thread answers again, after ") }.count == 1, "and that it answers again, once: \(lines.last ?? "none")")
    print("the watch over a held main queue: \(lines.count) lines, \(calls.count) calls")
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
    check(part(coordinator, from: "    package func start(preselect:", to: "for line in testHookLines").contains("MainWatch.shared.start(appKitLoop: appKitLoop, testHost: server.isTestHost)"),
          "the watch starts with the host")
    for (what, place) in [("a change of this Mac's lock", "private func lockChanged() async {"), ("a change of this Mac's displays", "displays.watchReconfiguration {"),
                          ("a device's arrival", "server.onClientConnected = {"), ("a device's message", "private func handle(_ message: StreamMessage"),
                          ("a switch of what streams", "    func select(_ source: StreamSource"),
                          ("a wake, or the screens' sleep", "        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification")] {
        let at = coordinator.range(of: place).map { String(coordinator[$0.lowerBound...].prefix(900)) } ?? ""
        check(at.contains("MainWork.began(\"\(what)\")"), "noted as it begins: \(what)")
    }
    let hooks = source("Sources/SillHost/TestHooks.swift")
    check(hooks.contains("\"SILL_TEST_MAIN_WATCH\", \"SILL_TEST_MAIN_STALL\""), "the test's variables are said ignored elsewhere")
    check(source("Sources/SillHost/MainWatch.swift").contains("        if close, !stillClose {\n            close = false\n            schedule()\n        }\n"),
          "close no more, it asks every 20 s again: an idle Mac is not woken each second")
    let watchdog = source("Sources/SillHost/PrivacyWatchdog.swift")
    let end = part(watchdog, from: "    private func end(bundlePath: String) -> Never {", to: "\n    }\n")
    if let said = end.range(of: "MainWatch.printCalls()"), let flushed = end.range(of: "HostLog.shared.flush()"), let bound = end.range(of: "_exit(70) }") {
        check(bound.lowerBound < said.lowerBound && said.lowerBound < flushed.lowerBound, "a hung Sill ended behind the black says its calls first, its end already bounded")
    } else { check(false, "a hung Sill ended behind the black says its calls") }
}

print("\(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
