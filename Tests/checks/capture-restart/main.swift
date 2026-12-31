// CaptureRestart, AnswerWithin and CaptureStart (Sources/SillHost) on their own: when macOS stops the screen capture by itself, the
// host starts again what streamed (a Mac mini's capture stopped by the system, then its connection to the capture
// service interrupted, and nothing streamed for 4 h 40 min, 2026-11-29, a report by mail; issue #318's comment of the
// same day, a capture stopped six times in 20 minutes), and a framework call waited for at most so long.
//
//   Tests/checks/capture-restart/run.sh
//
// What it checks: which stops are started again (every code there is, other domains, AnswerWithin's own) and their
// words; a stop, each try's time, the outcomes, the spacing to the sixth try and the giving up with its words by reason
// (quit and reopen Sill only for a capture service that does not answer); a stream that ran 10 s beginning a new count
// at its edge; what the lock, no device and quitting do; a pick of the same source and of another; a change of the
// displays after giving up and while no display is on; the menu's words in every phase; the TEST ONLY script's grammar,
// its limits and its line; the bounded wait in real time (an answer, an error, none, a late one said once, two answers);
// a stop at every moment of a start (#646), and 20,000 random orders of two streams' calls in which none is lost;
// then 20,000 random runs against the rule's nine properties:
//   R1 never more than six tries in a count; R2 each try's wait is the schedule's for its number (a change of the
//   displays: at once); R3 a person's stop or a refused permission never plans a try, nor does the lock, no device or a
//   quit, at a stop or at a try's time, nor a change of the displays but while one is waited for or after giving up; R4 giving up comes only with six tries made; R5 the words in the menu are none
//   exactly while nothing is planned or waited for; R6 a try from an older plan is never made; R7 every give-up, wait for
//   a display and person's stop says a line; R8 a stream that ran 10 s or more always begins a new count; R9 the
//   quit-and-reopen words only after a capture service that did not answer or was interrupted.
import Foundation

var failures = 0, passes = 0
func check(_ ok: Bool, _ what: String) {
    if ok { passes += 1; print("ok   \(what)") } else { failures += 1; print("FAIL \(what)") }
}
func eq<T: Equatable>(_ a: T, _ b: T, _ what: String) { check(a == b, "\(what): \(a)" + (a == b ? "" : " (want \(b))")) }

typealias R = CaptureRestart
typealias D = CaptureRestart.Decision
let SCK = R.streamErrorDomain
func ctx(_ devices: Int = 1, locked: Bool = false, quitting: Bool = false) -> R.Context {
    R.Context(devices: devices, locked: locked, quitting: quitting)
}

// MARK: Which stops, and their words

eq(SCK, "com.apple.ScreenCaptureKit.SCStreamErrorDomain", "ScreenCaptureKit's domain")
eq(R.cause(domain: SCK, code: -3821), .system, "−3821: macOS stopped it")
eq(R.cause(domain: SCK, code: -3805), .interrupted, "−3805: the capture service's connection interrupted")
eq(R.cause(domain: SCK, code: -3804), .interrupted, "−3804: the connection lost")
eq(R.cause(domain: SCK, code: -3815), .gone, "−3815: no capture source")
eq(R.cause(domain: SCK, code: -3814), .gone, "−3814: no display list")
eq(R.cause(domain: SCK, code: -3813), .gone, "−3813: no window list")
eq(R.cause(domain: SCK, code: -3817), .person, "−3817: a person stopped it")
eq(R.cause(domain: SCK, code: -3801), .permission, "−3801: the person declined")
eq(R.cause(domain: SCK, code: -3803), .permission, "−3803: entitlements missing")
eq(R.cause(domain: SCK, code: -3811), .other(SCK, -3811), "−3811 (an internal error): one the rule does not name")
eq(R.cause(domain: SCK, code: -3822), .other(SCK, -3822), "a code from a later macOS")
eq(R.cause(domain: SCK, code: 3821), .other(SCK, 3821), "+3821 is not −3821")
eq(R.cause(domain: "CoreGraphicsErrorDomain", code: 1003), .other("CoreGraphicsErrorDomain", 1003), "another domain (2026-10-28's \"The stream is nil\")")
eq(R.cause(domain: "Foundation._GenericObjCError", code: 0), .other("Foundation._GenericObjCError", 0), "a nil error from macOS")
eq(R.cause(domain: "SCStreamErrorDomain", code: -3821), .other("SCStreamErrorDomain", -3821), "the domain's short name is not the domain")
eq(R.cause(domain: AnswerWithin.NoAnswer.domain, code: 1), .noAnswer, "AnswerWithin's own: no answer")
eq(R.cause(domain: AnswerWithin.NoAnswer.domain, code: 7), .noAnswer, "AnswerWithin's own, whatever the code")
let allCauses: [R.Cause] = [.system, .interrupted, .gone, .person, .permission, .noAnswer, .other(SCK, -3811), .other("X", 1)]
for c in allCauses {
    let want: Bool
    switch c { case .person, .permission: want = false; default: want = true }
    eq(R.retried(c), want, "retried: \(c)")
}
eq(Set(allCauses.dropLast().map(R.words)).count, allCauses.count - 1, "each cause's words its own")
eq(R.words(.system), "macOS stopped it", "words: −3821")
eq(R.words(.interrupted), "its connection to macOS’s screen capture was interrupted", "words: −3805")
eq(R.words(.person), "stopped on this Mac, not by macOS", "words: −3817")
eq(R.words(.noAnswer), "macOS’s screen capture didn’t answer", "words: no answer")
eq(R.codeWords(domain: SCK, code: -3821), "SCStreamErrorDomain -3821", "code words: ScreenCaptureKit's")
eq(R.codeWords(domain: "CoreGraphicsErrorDomain", code: 1003), "CoreGraphicsErrorDomain 1003", "code words: a domain without dots")
eq(R.codeWords(domain: "Foundation._GenericObjCError", code: 0), "_GenericObjCError 0", "code words: the last part")
eq(R.codeWords(domain: AnswerWithin.NoAnswer.domain, code: 1), nil, "code words: none for AnswerWithin's own")
eq(R.codeWords(domain: "a.", code: 2), "a 2", "code words: a domain ending in a dot, its last part")
eq(R.codeWords(domain: ".", code: 3), ". 3", "code words: a domain of dots alone kept whole")

// MARK: The schedule

eq(R.delays, [0.25, 1, 2, 4, 8, 15], "the waits: 0.25 s, then 1, 2, 4, 8 and 15 s")
eq(R.maxTries, 6, "six tries")
eq(R.lasted, 10, "a stream that ran 10 s begins a new count")
eq(R.displayLook, 2, "the displays looked at every 2 s while waiting")
check(R.delays.reduce(0, +) < 31, "the six waits add up to about half a minute: \(R.delays.reduce(0, +)) s")

// MARK: A stop, and a try that works (the restart in place)

var r = R()
eq(r.phase, .idle, "fresh: idle")
eq(r.note, nil, "fresh: no words")
var d = r.stopped(.system, code: "SCStreamErrorDomain -3821", wanted: .desktop, what: "the whole desktop", context: ctx(), at: 100)
eq(d, D(deselect: false, tryIn: 0.25,
        line: "Capture: macOS stopped it (SCStreamErrorDomain -3821); starting the whole desktop again in 0.25 s (try 1 of 6)."),
   "−3821 while the Desktop streams to a device: a try in 0.25 s, nothing selected meanwhile")
eq(r.phase, .trying, "trying")
eq(r.note, "macOS stopped the capture. Starting it again…", "the menu: starting it again")
eq(r.wanted, .desktop, "the Desktop is wanted")
check(!r.watchesDisplays, "no look at the displays while trying")
var plan = r.plan
var (n, early) = r.due(plan: plan, context: ctx(), at: 100.25)
eq(n, 1, "try 1 is made")
eq(early, D(), "nothing else to do")
eq(r.tries, 1, "one try made")
d = r.tried(.started, context: ctx(), at: 100.7)
eq(d, D(line: "Capture: the whole desktop streams again, 0.7 s after the capture stopped (try 1 of 6)."), "it streams again, said")
eq(r.phase, .idle, "idle again")
eq(r.note, nil, "the menu's words gone")
eq(r.started(at: 100.71), D(), "the capture's own start a moment later: nothing more said")
eq(r.tried(.started, context: ctx(), at: 100.72), D(), "an outcome after the plan ended: nothing")

// The same with the start's own report first (the coordinator says it as it commits the start, before the try's end).
r = R()
_ = r.stopped(.system, code: nil, wanted: .window(77), what: "Safari — Apple", context: ctx(), at: 0)
(n, early) = r.due(plan: r.plan, context: ctx(), at: 0.25)
eq(r.started(at: 0.6), D(line: "Capture: Safari — Apple streams again, 0.6 s after the capture stopped (try 1 of 6)."), "the start's report first: said once")
eq(r.tried(.started, context: ctx(), at: 0.61), D(), "then the try's end: nothing more")
var plain = R()
eq(plain.stopped(.system, code: nil, wanted: .desktop, what: "the whole desktop", context: ctx(), at: 0).line,
   "Capture: macOS stopped it; starting the whole desktop again in 0.25 s (try 1 of 6).", "no code: no parentheses")
// An interrupted connection to the capture service: nothing selected first, the devices told at once.
r = R()
d = r.stopped(.interrupted, code: "SCStreamErrorDomain -3805", wanted: .desktop, what: "the whole desktop", context: ctx(), at: 0)
eq(d, D(deselect: true, tryIn: 0.25,
        line: "Capture: its connection to macOS’s screen capture was interrupted (SCStreamErrorDomain -3805); starting the whole desktop again in 0.25 s (try 1 of 6)."),
   "−3805: nothing selected first, a try in 0.25 s")
for c in allCauses {
    let want: Bool
    switch c { case .interrupted, .noAnswer: want = false; default: want = true }
    eq(R.restartsInPlace(c), want, "restarted in place after \(c)")
}
for c in [R.Cause.gone, .other(SCK, -3811)] {
    var r = R()
    eq(r.stopped(c, code: nil, wanted: .desktop, what: "the whole desktop", context: ctx(), at: 0).deselect, false, "\(c): restarted in place")
}

// MARK: Not started again

r = R()
d = r.stopped(.person, code: "SCStreamErrorDomain -3817", wanted: .desktop, what: "the whole desktop", context: ctx(), at: 5)
eq(d, D(deselect: true, line: "Capture: stopped on this Mac, not by macOS (SCStreamErrorDomain -3817); Sill won’t start it again until a device picks something."),
   "−3817: nothing selected, no try, said")
eq(r.phase, .stoppedHere(.person), "a person's stop")
eq(r.note, "Screen sharing was stopped on this Mac. Pick a window on the device to stream again.", "the menu: a person's stop")
check(!r.watchesDisplays, "a person's stop: no look at the displays")
eq(r.due(plan: r.plan, context: ctx(), at: 6).tryNumber, nil, "no try after a person's stop")
r.picked(.desktop)
eq(r.phase, .idle, "a pick after a person's stop ends its wait")
eq(r.note, nil, "and its words")
r = R()
d = r.stopped(.permission, code: "SCStreamErrorDomain -3801", wanted: .window(3), what: "Notes", context: ctx(), at: 5)
eq(d, D(deselect: true, line: "Capture: Sill may not record the screen (SCStreamErrorDomain -3801); Sill won’t start it again until it may."), "−3801: not started again")
eq(r.note, "Sill can’t record the screen. Allow it in System Settings › Privacy & Security › Screen & System Audio Recording.", "the menu: the permission")
r = R()
eq(r.stopped(.system, code: nil, wanted: .desktop, what: "the whole desktop", context: ctx(0), at: 1), D(deselect: true), "no device: nothing selected, as before")
eq(r.phase, .idle, "no device: idle")
eq(r.note, nil, "no device: no words")
r = R()
eq(r.stopped(.system, code: nil, wanted: .desktop, what: "the whole desktop", context: ctx(locked: true), at: 1),
   D(deselect: true, line: R.lockedLine), "locked: nothing selected, the lock decides")
eq(R.lockedLine, "Capture: not starting it again: this Mac is locked or another user is on its screen, and the lock decides what streams.", "the lock's line")
eq(r.phase, .idle, "locked: idle")
r = R()
eq(r.stopped(.system, code: nil, wanted: .desktop, what: "the whole desktop", context: ctx(quitting: true), at: 1), D(), "quitting: nothing at all")
r = R()
eq(r.stopped(.system, code: nil, wanted: nil, what: "", context: ctx(), at: 1), D(deselect: true), "nothing wanted (the placeholder, nothing): nothing selected, as before")
eq(r.phase, .idle, "nothing wanted: idle")

// MARK: Tries that fail, the spacing, giving up

func failing(_ cause: R.Cause, code: String? = nil, startedTries: Bool = false) -> (R, [TimeInterval], [String], D) {
    var r = R()
    var t = 1000.0
    var waits: [TimeInterval] = []
    var lines: [String] = []
    var d = r.stopped(.system, code: "SCStreamErrorDomain -3821", wanted: .desktop, what: "the whole desktop", context: ctx(), at: t)
    lines.append(d.line ?? "")
    while let wait = d.tryIn {
        waits.append(wait)
        t += wait
        let (n, _) = r.due(plan: r.plan, context: ctx(), at: t)
        guard n != nil else { break }
        t += 0.5                                    // the try's own time
        if startedTries {
            _ = r.tried(.started, context: ctx(), at: t)
            t += 2                                  // it ran 2 s, then macOS stopped it again
            d = r.stopped(.system, code: "SCStreamErrorDomain -3821", wanted: .desktop, what: "the whole desktop", context: ctx(), at: t)
        } else {
            d = r.tried(.failed(cause, code: code), context: ctx(), at: t)
        }
        lines.append(d.line ?? "")
    }
    return (r, waits, lines, d)
}
var (fr, waits, lines, last) = failing(.noAnswer)
eq(waits, [0.25, 1, 2, 4, 8, 15], "tries that never answer: the six waits in order")
eq(fr.tries, 6, "six tries made")
eq(fr.phase, .gaveUp, "then it gives up")
eq(last.deselect, true, "giving up selects nothing")
eq(last.tryIn, nil, "and plans no try")
eq(lines[2], "Capture: the whole desktop didn’t start again (macOS’s screen capture didn’t answer); trying again in 2 s (try 3 of 6).", "a try that did not answer, said")
eq(lines.last, "Capture: gave up on the whole desktop after 6 tries in 33.3 s: macOS’s screen capture isn’t answering Sill. Quit and reopen Sill to stream again.",
   "giving up on a capture service that does not answer: quit and reopen Sill")
eq(fr.note, "macOS’s screen capture isn’t answering. Quit and reopen Sill to stream again.", "the menu: quit and reopen Sill")
check(fr.watchesDisplays, "given up: the displays are looked at")
eq(fr.due(plan: fr.plan, context: ctx(), at: 2000).tryNumber, nil, "given up: no try is made")
(fr, waits, lines, last) = failing(.interrupted, code: "SCStreamErrorDomain -3805")
eq(lines[1], "Capture: the whole desktop didn’t start again (its connection to macOS’s screen capture was interrupted, SCStreamErrorDomain -3805); trying again in 1 s (try 2 of 6).",
   "a try whose connection was interrupted, said with its code")
check(lines.last?.hasSuffix("Quit and reopen Sill to stream again.") == true, "giving up after −3805: quit and reopen Sill")
(fr, waits, lines, last) = failing(.other(SCK, -3811), code: "SCStreamErrorDomain -3811")
eq(lines.last, "Capture: gave up on the whole desktop after 6 tries in 33.3 s (it stopped). A pick on a device tries again.", "giving up after an unknown code")
eq(fr.note, "The capture couldn’t start again. Pick a window on the device to try again.", "the menu: it couldn't start again")
(fr, waits, lines, last) = failing(.system, startedTries: true)
eq(waits, [0.25, 1, 2, 4, 8, 15], "a capture macOS stops 2 s after each start: the same six waits")
eq(lines.last, "Capture: gave up on the whole desktop after 6 tries in 45.3 s: macOS keeps stopping it. A pick on a device tries again.",
   "a capture that keeps stopping: said so")
eq(fr.note, "macOS keeps stopping the capture. Pick a window on the device to try again.", "the menu: keeps stopping")
check(lines[1].hasPrefix("Capture: macOS stopped it (SCStreamErrorDomain -3821); starting the whole desktop again in 1 s (try 2 of 6)"),
      "a stop 2 s after a try's start counts on: try 2 in 1 s")
(fr, waits, lines, last) = failing(.person, code: "SCStreamErrorDomain -3817")
eq(waits, [0.25], "a try refused as a person's stop: no more tries")
eq(fr.phase, .stoppedHere(.person), "a person's stop at a try")
eq(last.deselect, true, "nothing selected")

// MARK: The count: a stream that ran 10 s begins a new one

for (ran, want) in [(9.99, 2), (10.0, 1), (10.01, 1), (3600, 1), (0, 2)] as [(Double, Int)] {
    var r = R()
    _ = r.stopped(.system, code: nil, wanted: .desktop, what: "the whole desktop", context: ctx(), at: 0)
    _ = r.due(plan: r.plan, context: ctx(), at: 0.25)
    _ = r.tried(.started, context: ctx(), at: 0.5)
    let d = r.stopped(.system, code: nil, wanted: .desktop, what: "the whole desktop", context: ctx(), at: 0.5 + ran)
    check(d.line?.contains("(try \(want) of 6)") == true, "a stop \(ran) s after the try's start: try \(want) next")
    eq(d.tryIn, R.delays[want - 1], "and its wait")
}
r = R()
_ = r.stopped(.system, code: nil, wanted: .desktop, what: "the whole desktop", context: ctx(), at: 50)
_ = r.due(plan: r.plan, context: ctx(), at: 50.25)
_ = r.tried(.started, context: ctx(), at: 50.5)
d = r.stopped(.system, code: nil, wanted: .desktop, what: "the whole desktop", context: ctx(), at: 40)
check(d.line?.contains("(try 2 of 6)") == true, "a clock set back: no time ran, the count goes on")
r = R()
d = r.stopped(.system, code: nil, wanted: .desktop, what: "the whole desktop", context: ctx(), at: 7)
check(d.line?.contains("(try 1 of 6)") == true, "no start seen before: a new count")
(fr, _, _, _) = failing(.noAnswer)
d = fr.stopped(.system, code: nil, wanted: .desktop, what: "the whole desktop", context: ctx(), at: 9000)
check(d.line?.contains("(try 1 of 6)") == true, "a stop with no start seen since giving up: a new count")
// Six tries, then a stream that lasted: the next stop has six tries again.
(fr, _, _, _) = failing(.system)
eq(fr.phase, .gaveUp, "given up after six")
eq(fr.started(at: 5000), D(line: "Capture: the whole desktop streams again."), "a device's pick streams again after giving up: said")
eq(fr.phase, .idle, "idle")
d = fr.stopped(.system, code: nil, wanted: .desktop, what: "the whole desktop", context: ctx(), at: 5003)
eq(d.deselect, true, "stopped 3 s after that start: the tries are spent, it gives up at once")
eq(fr.phase, .gaveUp, "given up again")
_ = fr.started(at: 6000)
d = fr.stopped(.system, code: nil, wanted: .desktop, what: "the whole desktop", context: ctx(), at: 6010)
eq(d.tryIn, 0.25, "stopped 10 s after a start: six tries again, the first in 0.25 s")

// MARK: What a try finds

r = R()
_ = r.stopped(.gone, code: "SCStreamErrorDomain -3815", wanted: .window(9), what: "Notes — Shopping", context: ctx(), at: 0)
eq(r.note, "macOS stopped the capture. Starting it again…", "a window's capture gone: tried (a fresh look decides)")
_ = r.due(plan: r.plan, context: ctx(), at: 0.25)
d = r.tried(.gone, context: ctx(), at: 0.3)
eq(d, D(deselect: true, line: "Capture: Notes — Shopping is gone; nothing to start again."), "the window gone from the fresh look: nothing, said")
eq(r.phase, .idle, "idle")
eq(r.wanted, nil, "nothing wanted")
r = R()
_ = r.stopped(.gone, code: "SCStreamErrorDomain -3815", wanted: .desktop, what: "the whole desktop", context: ctx(), at: 0)
_ = r.due(plan: r.plan, context: ctx(), at: 0.25)
d = r.tried(.noDisplay, context: ctx(), at: 0.3)
eq(d, D(deselect: true, line: "Capture: no display is on; the whole desktop starts again when one is."), "no display: wait for one, said")
eq(r.phase, .waitingForDisplay, "waiting for a display")
eq(r.note, "No display is on. The desktop streams again when one is.", "the menu: no display")
check(r.watchesDisplays, "the displays are looked at")
d = r.displaysChanged(context: ctx(), at: 30)
eq(d, D(tryIn: 0, line: "Capture: the displays changed; trying the whole desktop again."), "a display came: a try at once")
eq(r.phase, .trying, "trying")
eq(r.due(plan: r.plan, context: ctx(), at: 30).tryNumber, 2, "try 2")
eq(r.tried(.started, context: ctx(), at: 30.4).line, "Capture: the whole desktop streams again, 30.4 s after the capture stopped (try 2 of 6).", "it streams again")

// MARK: The displays change after giving up: one more try

(fr, _, _, _) = failing(.noAnswer)
d = fr.displaysChanged(context: ctx(), at: 3000)
eq(d.tryIn, 0, "given up: a change of the displays makes a try at once")
eq(fr.tries, 5, "one more try allowed")
eq(fr.due(plan: fr.plan, context: ctx(), at: 3000).tryNumber, 6, "it is try 6")
d = fr.tried(.failed(.noAnswer, code: nil), context: ctx(), at: 3000.5)
eq(fr.phase, .gaveUp, "it fails: given up again at once")
eq(d.tryIn, nil, "no further try")
r = R()
eq(r.displaysChanged(context: ctx(), at: 1), D(), "nothing waited for: a change of the displays does nothing")
r = R()
_ = r.stopped(.person, code: nil, wanted: .desktop, what: "the whole desktop", context: ctx(), at: 0)
eq(r.displaysChanged(context: ctx(), at: 1), D(), "a person's stop: a change of the displays does nothing")
eq(r.phase, .stoppedHere(.person), "and its wait stays")
r = R()
_ = r.stopped(.system, code: nil, wanted: .desktop, what: "the whole desktop", context: ctx(), at: 0)
eq(r.displaysChanged(context: ctx(), at: 0.1), D(), "while a try is due: a change of the displays does nothing")
_ = r.due(plan: r.plan, context: ctx(), at: 0.25)
_ = r.tried(.started, context: ctx(), at: 0.5)
eq(r.displaysChanged(context: ctx(), at: 1), D(), "streaming again: a change of the displays does nothing")
(fr, _, _, _) = failing(.noAnswer)
eq(fr.displaysChanged(context: ctx(0), at: 1), D(), "no device: nothing")
eq(fr.displaysChanged(context: ctx(locked: true), at: 1), D(), "locked: nothing")
eq(fr.displaysChanged(context: ctx(quitting: true), at: 1), D(), "quitting: nothing")

// MARK: Picks

r = R()
_ = r.stopped(.system, code: nil, wanted: .window(4), what: "Mail", context: ctx(), at: 0)
plan = r.plan
r.picked(.window(4))
eq(r.phase, .trying, "a pick of the same window: the plan goes on")
eq(r.due(plan: plan, context: ctx(), at: 0.25).tryNumber, 1, "and its try is made")
r = R()
_ = r.stopped(.system, code: nil, wanted: .window(4), what: "Mail", context: ctx(), at: 0)
plan = r.plan
r.picked(.desktop)
eq(r.phase, .idle, "a pick of something else ends the plan")
eq(r.wanted, nil, "nothing wanted")
eq(r.note, nil, "no words")
eq(r.due(plan: plan, context: ctx(), at: 0.25).tryNumber, nil, "its try is not made")
r = R()
_ = r.stopped(.system, code: nil, wanted: .window(4), what: "Mail", context: ctx(), at: 0)
r.picked(nil)
eq(r.phase, .idle, "a pick of nothing ends it too")
r = R()
r.picked(.desktop)
eq(r.phase, .idle, "a pick with nothing planned: nothing")
(fr, _, _, _) = failing(.noAnswer)
fr.picked(.desktop)
eq(fr.phase, .gaveUp, "given up: a pick of the same source keeps the words until it streams")
fr.picked(.window(1))
eq(fr.phase, .idle, "given up: a pick of another source ends them")

// MARK: The try's time: the plan, the lock, the devices

r = R()
_ = r.stopped(.system, code: nil, wanted: .desktop, what: "the whole desktop", context: ctx(), at: 0)
eq(r.due(plan: r.plan - 1, context: ctx(), at: 0.25).tryNumber, nil, "an older plan's try: not made")
eq(r.tries, 0, "and not counted")
var r2 = r
var (n2, d2) = r2.due(plan: r2.plan, context: ctx(0), at: 0.25)
eq(n2, nil, "no device left at the try: not made")
eq(d2, D(), "nothing said")
eq(r2.phase, .idle, "the plan ends")
r2 = r
(n2, d2) = r2.due(plan: r2.plan, context: ctx(locked: true), at: 0.25)
eq(n2, nil, "locked at the try: not made")
eq(d2, D(line: R.lockedLine), "said; the lock decides what streams (its placeholder stays)")
r2 = r
(n2, d2) = r2.due(plan: r2.plan, context: ctx(quitting: true), at: 0.25)
eq(n2, nil, "quitting at the try: not made")
eq(d2, D(), "nothing")
r2 = r
_ = r2.due(plan: r2.plan, context: ctx(), at: 0.25)
eq(r2.recheck(context: ctx()), nil, "just before the select: it goes on")
var r3 = r2
eq(r3.recheck(context: ctx(locked: true)), D(line: R.lockedLine), "locked during the try's looks: said, the lock decides")
eq(r3.phase, .idle, "the plan ends")
r3 = r2
eq(r3.recheck(context: ctx(0)), D(), "no device during the try's looks: the plan ends, nothing said")
r3 = r2
r3.picked(.window(2))
eq(r3.recheck(context: ctx()), D(), "a pick during the try's looks: nothing more")
r2.devicesLeft()
eq(r2.phase, .idle, "the devices left: idle")
eq(r2.tries, 0, "and the count begins again")
eq(r2.wanted, nil, "nothing wanted")

// MARK: Waking the display first

for asleep in [false, true] {
    for none in [false, true] {
        for allowed in [false, true] {
            eq(R.wakesFirst(displayAsleep: asleep, noDisplay: none, wakeAllowed: allowed), allowed && (asleep || none),
               "wake first: asleep \(asleep), no display \(none), the lock allows it \(allowed)")
        }
    }
}

// MARK: The menu's words in every phase

r = R()
_ = r.stopped(.interrupted, code: nil, wanted: .desktop, what: "the whole desktop", context: ctx(), at: 0)
eq(r.note, "macOS’s screen capture was interrupted. Starting it again…", "the menu: interrupted, starting it again")
r = R()
_ = r.stopped(.other(SCK, -1), code: nil, wanted: .desktop, what: "the whole desktop", context: ctx(), at: 0)
eq(r.note, "macOS stopped the capture. Starting it again…", "the menu: another code, starting it again")

// MARK: TEST ONLY: the script

typealias S = CaptureRestart.Script
eq(S.parse("3:-3821")?.steps, [.stopAfter(3, -3821)], "a stop 3 s in")
eq(S.parse("0.5:-3805")?.steps, [.stopAfter(0.5, -3805)], "half a second")
eq(S.parse("ok, hang ,start:-3805")?.steps, [.run, .hang, .failStart(-3805)], "each kind, spaces around")
eq(S.parse("hang*3,ok")?.steps, [.hang, .hang, .hang, .run], "a repeat")
eq(S.parse("1:-3821*2")?.steps, [.stopAfter(1, -3821), .stopAfter(1, -3821)], "a repeated stop")
eq(S.parse("0:0")?.steps, [.stopAfter(0, 0)], "0 s and code 0")
eq(S.parse("600:-1")?.steps, [.stopAfter(600, -1)], "600 s at most")
eq(S.parse("hang*64")?.steps.count, 64, "64 steps")
for bad in ["", ",", "ok,", "x", "3:", ":5", "-1:5", "600.5:1", "601:5", "nan:1", "inf:1", "start:", "start:x", "hang*0",
            "hang*65", "hang*", "hang*2*2", "ok*64,ok", "3:-3821:1", "OK", "stop:1"] {
    eq(S.parse(bad), nil, "not a script: \"\(bad)\"")
}
var s = S.parse("2:-3821,hang")!
eq(s.next(), .stopAfter(2, -3821), "first step")
eq(s.next(), .hang, "second step")
eq(s.next(), nil, "spent")
eq(s.next(), nil, "still spent")
eq(S.parse("3:-3821,hang*12,start:-3805,ok")?.words,
   "stops 3 s in with -3821, a start that never answers ×12, a start that fails with -3805, a start that runs", "the steps' words")
var read = S.read(testHost: true, environment: [:])
check(read.script == nil && read.line == nil, "not set: nothing, no line")
read = S.read(testHost: true, environment: [S.variable: ""])
check(read.script == nil && read.line == nil, "empty: nothing, no line")
read = S.read(testHost: false, environment: [S.variable: "3:-3821"])
eq(read.script, nil, "not a test host: ignored")
eq(read.line, "SILL_TEST_CAPTURE_STOP ignored: only a --synthetic host takes it.", "with one line")
read = S.read(testHost: true, environment: [S.variable: "3:-3821,\u{202E}evil"])
eq(read.script, nil, "a bad script: ignored")
check(read.line?.contains("evil") == false && read.line?.hasPrefix("SILL_TEST_CAPTURE_STOP ignored: steps of") == true, "its line never echoes the value")
read = S.read(testHost: true, environment: [S.variable: "3:-3821,hang*2"])
eq(read.script?.steps.count, 3, "a test host takes it")
eq(read.line, "Test capture: the test pattern’s next 3 starts follow SILL_TEST_CAPTURE_STOP: stops 3 s in with -3821, a start that never answers ×2.", "its line")
eq(S.hangAnswer, 1, "a start that never answers is waited for 1 s on a test host")

// MARK: AnswerWithin, in real time

eq(AnswerWithin.words(5), "5 s", "words: 5 s")
eq(AnswerWithin.words(0.25), "0.25 s", "words: 0.25 s")
eq(AnswerWithin.words(1.5), "1.5 s", "words: 1.5 s")
eq(AnswerWithin.words(0.333), "0.33 s", "words: to the hundredth")
eq(AnswerWithin.words(0), "0 s", "words: 0")
eq(AnswerWithin.words(-2), "0 s", "words: never below 0")
let na = AnswerWithin.NoAnswer(what: "a start", seconds: 5)
eq(na.description, "macOS’s screen capture didn’t answer a start in 5 s", "NoAnswer's words")
eq((na as NSError).domain, "Sill.NoAnswer", "NoAnswer as an NSError: its domain")
eq((na as NSError).code, 1, "its code")
eq((na as NSError).localizedDescription, na.description, "its description")
eq(R.cause(domain: (na as NSError).domain, code: (na as NSError).code), .noAnswer, "the rule reads it as no answer")
let once = AnswerWithin.Once()
eq(once.answered(at: 1), .first, "Once: the first answer settles it")
eq(once.ranOut(at: 2), false, "the wait running out after: nothing")
eq(once.answered(at: 3), .dropped, "a second answer: dropped")
let once2 = AnswerWithin.Once()
eq(once2.ranOut(at: 10), true, "Once: the wait runs out first")
eq(once2.answered(at: 12.5), .late(2.5), "then the answer: late by 2.5 s")
eq(once2.answered(at: 13), .dropped, "said once")
eq(once2.ranOut(at: 14), false, "the wait again: nothing")
let once3 = AnswerWithin.Once()
_ = once3.ranOut(at: 10)
eq(once3.answered(at: 9), .late(0), "a clock set back: late by 0")

final class Box: @unchecked Sendable {
    private let lock = NSLock(); private var items: [String] = []
    func add(_ s: String) { lock.lock(); items.append(s); lock.unlock() }
    var all: [String] { lock.lock(); defer { lock.unlock() }; return items }
}
func uptime() -> TimeInterval { ProcessInfo.processInfo.systemUptime }
/// How late a slow Mac may run any timer or thread of this check (CI's runner, 2026-12-26: some 0.2 s; Noah's Mac under full
/// load: seconds). No verdict below needs a Mac quicker than that: each limit is the code's own by a wide margin, or is taken
/// from this check's own clock.
let slow: TimeInterval = 15
var t0 = uptime()
var got = try? await AnswerWithin.wait(seconds: 1, what: "x") { (answer: @escaping (Result<Int, Error>) -> Void) in answer(.success(42)) }
eq(got, 42, "an answer while the call is made")
check(uptime() - t0 < slow, "returned at once: \(uptime() - t0) s")
t0 = uptime()
got = try? await AnswerWithin.wait(seconds: 2 * slow, what: "x") { (answer: @escaping (Result<Int, Error>) -> Void) in
    DispatchQueue.global().asyncAfter(deadline: .now() + 0.1) { answer(.success(7)) }
}
eq(got, 7, "an answer 0.1 s later")
check(uptime() - t0 < slow, "not waited for to the end of the wait: \(uptime() - t0) s")
struct Oops: Error, Equatable {}
do {
    _ = try await AnswerWithin.wait(seconds: 1, what: "x") { (answer: @escaping (Result<Int, Error>) -> Void) in answer(.failure(Oops())) }
    check(false, "an error answer throws it")
} catch {
    check(error is Oops, "an error answer throws it: \(error)")
}
// The late answer is given here, once the wait has given up: no timer of the answer's races the wait's own, which a slow Mac
// may fire in either order. How late it came is held against this check's own clock: the wait gave up after `t0 + 0.2` and
// before its error arrived here (`caught`); the answer was given after `given` and before `late` was called (`heard`).
final class Kept: @unchecked Sendable {
    private let lock = NSLock(); private var answer: ((Result<Int, Error>) -> Void)?, t: [String: TimeInterval] = [:]
    func keep(_ a: @escaping (Result<Int, Error>) -> Void) { lock.lock(); answer = a; lock.unlock() }
    func give(_ n: Int) { lock.lock(); let a = answer; lock.unlock(); a?(.success(n)) }
    func set(_ k: String, _ v: TimeInterval) { lock.lock(); t[k] = v; lock.unlock() }
    subscript(_ k: String) -> TimeInterval? { lock.lock(); defer { lock.unlock() }; return t[k] }
}
t0 = uptime()
let lates = Box(), kept = Kept()
do {
    _ = try await AnswerWithin.wait(seconds: 0.2, what: "a stop") { (answer: @escaping (Result<Int, Error>) -> Void) in
        kept.keep(answer)
        // Never needed: a wait that never gives up is an answer at last, not a check that never ends.
        DispatchQueue.global().asyncAfter(deadline: .now() + 2 * slow) { answer(.success(-9)) }
    } late: { result, behind in kept.set("heard", uptime()); kept.set("behind", behind); lates.add("\((try? result.get()) ?? -1)") }
    check(false, "no answer in 0.2 s throws NoAnswer")
} catch let e as AnswerWithin.NoAnswer {
    let caught = uptime()
    eq(e, AnswerWithin.NoAnswer(what: "a stop", seconds: 0.2), "no answer in 0.2 s: NoAnswer")
    check(caught - t0 >= 0.18 && caught - t0 < slow, "after its 0.2 s: \(caught - t0) s")
    try? await Task.sleep(nanoseconds: 300_000_000)
    let given = uptime()
    kept.give(1); kept.give(2)
    eq(lates.all, ["1"], "the late answer said once; the second dropped")
    if let behind = kept["behind"], let heard = kept["heard"] {
        check(behind >= given - caught && behind <= heard - (t0 + 0.2) + 0.01,
              "with how late it came: \(behind) s, between \(given - caught) and \(heard - (t0 + 0.2)) s")
    } else {
        check(false, "with how late it came: never said")
    }
} catch {
    check(false, "no answer throws NoAnswer, not \(error)")
}
let seconds = Box()
got = try? await AnswerWithin.wait(seconds: 0.3, what: "x") { (answer: @escaping (Result<Int, Error>) -> Void) in
    answer(.success(1)); answer(.success(2))
} late: { _, _ in seconds.add("late") }
eq(got, 1, "two answers: the first wins")
try? await Task.sleep(nanoseconds: 500_000_000)
eq(seconds.all, [], "no late call for an answer that came before the wait ran out")

// MARK: A stop at every moment of a start (CaptureStart, #645, #646)

final class Stream {}
struct Stopped: Error, Equatable { var code: Int }
/// What a stop was, in a word, `fail` called as WindowCapture calls it.
func said(_ s: CaptureStart<Stream>.Stop, _ e: Error) -> String {
    switch s {
    case .replaced: return "replaced"
    case .starting(let fail): fail(e); return "starting"
    case .running: return "running"
    }
}
/// How `commit` ended: "holds", a stop's code, or "taken away".
func committed(_ c: inout CaptureStart<Stream>) -> String {
    do { try c.commit(); return "holds" } catch let e as Stopped { return "stopped \(e.code)" } catch is CancellationError { return "taken away" } catch { return "\(error)" }
}
do {
    let a = Stream(), b = Stream()
    // One start as WindowCapture makes it: `answers` is ScreenCaptureKit's, `then` runs once it has answered.
    func start(_ c: inout CaptureStart<Stream>, _ s: Stream, before: Bool, after: Bool) async -> String {
        var run = c
        let r: String
        do {
            try await AnswerWithin.wait(seconds: 5, what: "a start") { (answer: @escaping (Result<Void, Error>) -> Void) in
                run.began(s, fail: { answer(.failure($0)) })
                if before { _ = said(run.stopped(s, Stopped(code: -3821)), Stopped(code: -3821)) }
                answer(.success(()))
                if after { _ = said(run.stopped(s, Stopped(code: -3821)), Stopped(code: -3821)) }
            }
            r = "answered, " + committed(&run)
        } catch { run.gaveUp(s); r = "failed \((error as? Stopped)?.code ?? 0)" }
        c = run
        return r
    }
    var c = CaptureStart<Stream>()
    eq(await start(&c, a, before: false, after: false), "answered, holds", "a start with no stop holds")
    check(c.current === a, "its stream is the current one")
    eq(said(c.stopped(a, Stopped(code: 1)), Stopped(code: 1)), "running", "a stop after commit: the running stream's")
    check(c.current == nil, "nothing runs then")
    eq(said(c.stopped(a, Stopped(code: 1)), Stopped(code: 1)), "replaced", "a second stop of it: nothing to do")
    eq(await start(&c, a, before: true, after: false), "failed -3821", "a stop before macOS answers fails the start, with its own error")
    check(c.current == nil, "nothing runs after it")
    eq(await start(&c, a, before: false, after: true), "answered, stopped -3821", "a stop right after macOS answered: commit throws it (#645)")
    check(c.current == nil, "nothing runs after that either")
    eq(committed(&c), "taken away", "a second commit never holds")
    eq(await start(&c, b, before: false, after: false), "answered, holds", "the next start is its own")
    c.began(a, fail: { _ in })
    eq(said(c.stopped(b, Stopped(code: 2)), Stopped(code: 2)), "replaced", "a stop of the stream before, during a start: nothing to do")
    eq(committed(&c), "holds", "and it fails no start")
    c.began(a, fail: { _ in })
    check(c.taken() === a, "taken during a start: its stream to stop")
    check(c.current == nil && c.taken() == nil, "once")
    eq(committed(&c), "taken away", "its commit does not hold")
    c.began(a, fail: { _ in }); c.gaveUp(a)
    eq(said(c.stopped(a, Stopped(code: 3)), Stopped(code: 3)), "replaced", "a stream given up on: its stop is nothing")
    c.began(b, fail: { _ in }); c.gaveUp(a)
    check(c.current === b, "giving up on one leaves the next")
    eq(committed(&c), "holds", "and its start")

    // 20,000 random orders of one start's events: a stop of it is heard exactly once, as the wait's failure, by commit or
    // as the running stream's, and a commit holds exactly with its stream running.
    var seed: UInt64 = 645, wrong = 0, false_ = 0, late = 0
    func below(_ n: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int((seed >> 33) % UInt64(n)) }
    for _ in 0..<20_000 {
        var c = CaptureStart<Stream>(), waits = true, failed = false, commits = false, stops = 0, heard = 0
        let s = Stream()
        c.began(s, fail: { _ in if waits { failed = true } })
        func commit() {
            commits = true
            let live = c.current === s, r = committed(&c)
            if (r == "holds") != live { false_ += 1 }
            if r == "stopped 9" { heard += 1; late += 1 }
        }
        for _ in 0..<(1 + below(6)) {
            switch below(3) {
            case 0:
                waits = false                       // macOS answers: failing the wait does nothing from here on
            case 1:
                let live = c.current === s
                if live { stops += 1 }
                let was = said(c.stopped(s, Stopped(code: 9)), Stopped(code: 9))
                if (was == "replaced") == live { false_ += 1 }
                if was == "running" { heard += 1 }
            default:
                if !waits, !commits { commit() }
            }
            if failed { heard += 1; c.gaveUp(s); break }
        }
        if !failed, !commits { commit() }           // the coordinator always does, once the start answered
        if heard != stops { wrong += 1 }
    }
    eq(wrong, 0, "20,000 random orders of a start, its stop and its commit: every stop heard exactly once")
    eq(false_, 0, "a commit holds exactly with its stream running")
    check(late > 1000, "\(late) of the stops came between macOS's answer and commit")
}

// The coordinator's half: it commits the capture it started, and awaits nothing before `active` names the source, so
// a stop after the commit finds what streamed.
do {
    let path = ProcessInfo.processInfo.environment["SILL_CHECK_COORDINATOR"] ?? "Sources/SillHost/StreamCoordinator.swift"
    let code = ((try? String(contentsOfFile: path, encoding: .utf8)) ?? "").split(separator: "\n", omittingEmptySubsequences: false)
        .map { line in line.range(of: "//").map { String(line[..<$0.lowerBound]) } ?? String(line) }.joined(separator: "\n")
    let commits = code.components(separatedBy: "try capture.commit()")
    eq(code.components(separatedBy: "try await capture.start(").count - 1, 1, "the coordinator starts the capture in one place")
    eq(commits.count - 1, 1, "and commits it in one place")
    let after = commits.count == 2 ? commits[1] : ""
    let turn = after.range(of: "\n        active = source\n").map { String(after[..<$0.lowerBound]) }
    check(turn != nil && !turn!.contains("await"), "nothing is awaited between the commit and `active`")
    check(turn?.contains("captureRestartStarted()") == true, "the start is counted in the same turn, before any stop of it")
}

// MARK: 20,000 random runs

struct Rng { var s: UInt64
    mutating func next() -> UInt64 { s &+= 0x9E3779B97F4A7C15; var z = s; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; return z ^ (z >> 31) }
    mutating func below(_ n: Int) -> Int { Int(next() % UInt64(n)) }
    mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
}
var rng = Rng(s: 0x5111_2026_1129)
var stats = (stops: 0, tries: 0, gaveUp: 0, newCounts: 0, displays: 0, picks: 0, quitReopen: 0)
var broke: [String] = []
func fail(_ s: String) { if broke.count < 20 { broke.append(s) } }
let causes: [R.Cause] = [.system, .system, .system, .interrupted, .gone, .person, .permission, .noAnswer, .other(SCK, -3811)]
for run in 0..<20_000 {
    var r = R()
    var t = Double(rng.below(1000))
    var pending: [(plan: Int, at: Double)] = []
    var lastStartAt: Double? = nil
    for _ in 0..<(10 + rng.below(40)) {
        let c = R.Context(devices: rng.below(30) == 0 ? 0 : 1, locked: rng.below(30) == 0, quitting: rng.below(200) == 0)
        let before = r
        var d = D()
        var event = ""
        // A stop comes after a start (nearly always: a few without, as a host's first stream); a try's time most often.
        let roll = rng.below(20)
        let kind = roll < 3 ? (lastStartAt != nil || rng.below(8) == 0 ? 0 : 3) : roll < 14 ? 3 : roll < 15 ? 6 : roll < 17 ? 7 : roll < 19 ? 8 : 9
        switch kind {
        case 0, 1, 2:
            event = "stop"
            stats.stops += 1
            let cause = causes[rng.below(causes.count)]
            let wanted: R.Wanted? = rng.below(15) == 0 ? nil : (rng.below(2) == 0 ? .desktop : .window(UInt32(rng.below(3))))
            t += rng.unit() * 15
            let ran = lastStartAt.map { t - $0 }
            d = r.stopped(cause, code: nil, wanted: wanted, what: "w", context: c, at: t)
            // R8: a stream that ran 10 s or more begins a new count.
            if ran.map({ $0 >= R.lasted }) ?? true {
                if r.tries != 0 { fail("run \(run): R8 a stream that ran \(ran ?? -1) s kept the count \(r.tries)") }
                stats.newCounts += 1
            }
            lastStartAt = nil
            if !R.retried(cause) || c.devices == 0 || c.locked || c.quitting || wanted == nil {
                if d.tryIn != nil { fail("run \(run): R3 a try planned after \(cause), \(c), wanted \(String(describing: wanted))") }
            }
        case 3, 4, 5:
            event = "due"
            guard let p = pending.first else { continue }
            pending.removeFirst()
            t = max(t, p.at)
            let wasPlan = r.plan
            let (n, dd) = r.due(plan: p.plan, context: c, at: t)
            d = dd
            if p.plan != wasPlan, n != nil { fail("run \(run): R6 an older plan's try was made") }
            if c.devices == 0 || c.locked || c.quitting, n != nil { fail("run \(run): R3 a try made with \(c)") }
            guard let n else { break }
            stats.tries += 1
            if n > R.maxTries { fail("run \(run): R1 try \(n)") }
            t += rng.unit()
            let o: R.Outcome
            switch rng.below(12) {
            case 0, 1: o = .started; lastStartAt = t
            case 2: o = .gone
            case 3: o = .noDisplay
            case 4, 5, 6: o = .failed(.noAnswer, code: nil)
            case 7, 8: o = .failed(.interrupted, code: "SCStreamErrorDomain -3805")
            case 9: o = .failed(.person, code: nil)
            default: o = .failed(.system, code: nil)
            }
            d = r.tried(o, context: c, at: t)
            if case .failed(let cause, _) = o, !R.retried(cause), d.tryIn != nil { fail("run \(run): R3 a try planned after a refused try") }
        case 6:
            event = "pick"
            stats.picks += 1
            r.picked(rng.below(2) == 0 ? .desktop : .window(UInt32(rng.below(3))))
        case 7:
            event = "displays"
            stats.displays += 1
            t += rng.unit() * 5
            d = r.displaysChanged(context: c, at: t)
            if d.tryIn != nil, d.tryIn != 0 { fail("run \(run): R2 a change of the displays waited \(d.tryIn!) s") }
            if d.tryIn != nil, before.phase != .waitingForDisplay, before.phase != .gaveUp {
                fail("run \(run): R3 a change of the displays planned a try in \(before.phase)")
            }
        case 8:
            event = "started"
            t += rng.unit()
            d = r.started(at: t)
            lastStartAt = t
        default:
            event = "left"
            r.devicesLeft()
        }
        // R2: each planned try's wait is the schedule's for its number.
        if let wait = d.tryIn {
            if event != "displays", wait != R.delays[r.tries] { fail("run \(run): R2 try \(r.tries + 1)'s wait \(wait), not \(R.delays[r.tries])") }
            pending.append((r.plan, t + wait))
        }
        // R1
        if r.tries > R.maxTries { fail("run \(run): R1 \(r.tries) tries") }
        // R4: giving up only with six tries made.
        if r.phase == .gaveUp, before.phase != .gaveUp {
            stats.gaveUp += 1
            if r.tries != R.maxTries { fail("run \(run): R4 gave up after \(r.tries) tries") }
            // R7
            if d.line == nil { fail("run \(run): R7 gave up without a line") }
            // R9
            let quit = d.line?.contains("Quit and reopen Sill") == true
            if quit { stats.quitReopen += 1 }
            if quit != (r.lastCause == .noAnswer || r.lastCause == .interrupted) { fail("run \(run): R9 quit-and-reopen words after \(String(describing: r.lastCause))") }
        }
        if r.phase == .waitingForDisplay, before.phase != .waitingForDisplay, d.line == nil { fail("run \(run): R7 waiting for a display without a line") }
        if case .stoppedHere = r.phase, before.phase != r.phase, d.line == nil { fail("run \(run): R7 a person's stop without a line") }
        // R5: words exactly while something is planned or waited for.
        if (r.note == nil) != (r.phase == .idle) { fail("run \(run): R5 words \(String(describing: r.note)) in \(r.phase)") }
    }
}
check(broke.isEmpty, "20,000 random runs: \(stats.stops) stops, \(stats.tries) tries, \(stats.newCounts) new counts, \(stats.gaveUp) give-ups (\(stats.quitReopen) quit and reopen), \(stats.displays) changes of the displays, \(stats.picks) picks"
      + (broke.isEmpty ? "" : ": " + broke.joined(separator: "; ")))
check(stats.tries > 20_000 && stats.gaveUp > 200 && stats.quitReopen > 50 && stats.newCounts > 10_000 && stats.displays > 5_000,
      "the random runs reach every part of the rule")

// The lock stops the rule only for what it withholds (lockStops; Noah's third try of 2026-12-15, 23:01:47: the Desktop's
// capture lost the closed lid's screen 0.1 s before macOS locked, and the try at 0.25 s ended the rule).
check(!CaptureRestart.lockStops(.desktop, locked: true, lockScreenStreams: true), "the lock screen streams: the Desktop is started again")
check(CaptureRestart.lockStops(.desktop, locked: true, lockScreenStreams: false), "a Desktop the lock withholds stops")
check(CaptureRestart.lockStops(.window(3), locked: true, lockScreenStreams: true), "a window stops at the lock")
check(CaptureRestart.lockStops(nil, locked: true, lockScreenStreams: true), "nothing wanted stops")
check(!CaptureRestart.lockStops(.window(3), locked: false, lockScreenStreams: false) && !CaptureRestart.lockStops(.desktop, locked: false, lockScreenStreams: false),
      "unlocked: nothing stopped")

// macOS refuses the screen (#505): said until a capture starts, whatever a device asks for meanwhile. A device asks for the
// Desktop by itself every ten seconds while nothing streams, and that ask used to clear the only words there were.
var off = R()
_ = off.started(at: 0)
check(!off.refused, "a capture that runs: not refused")
_ = off.stopped(.permission, code: "SCStreamErrorDomain -3801", wanted: .desktop, what: "the whole desktop", context: ctx(), at: 100)
check(off.refused && off.note != nil, "macOS withdrew Screen Recording: refused")
off.picked(.desktop)
check(off.note == nil && off.refused, "the device's own ask ends the plan's words, not the refusal")
off.startFailed(.permission)
off.startFailed(.noAnswer)
check(off.refused, "each ask fails, and a failure of another kind says nothing of it")
_ = off.started(at: 130)
check(!off.refused, "a capture starts: allowed again")
off.startFailed(.gone)
check(!off.refused, "a window that is gone is no refusal")
off.startFailed(.permission)
check(off.refused, "a pick macOS refuses is one, with no stop before it")
var trying = R()
_ = trying.stopped(.system, code: nil, wanted: .desktop, what: "the whole desktop", context: ctx(), at: 0)
_ = trying.due(plan: trying.plan, context: ctx(), at: 1)
_ = trying.tried(.failed(.permission, code: nil), context: ctx(), at: 1)
check(trying.refused, "so is the rule's own try")
check(R.recordingOff(refused: true, allowed: true, streams: false), "refused, though macOS still answers this process yes: off")
check(R.recordingOff(refused: false, allowed: false, streams: false), "never allowed: off")
check(!R.recordingOff(refused: false, allowed: true, streams: false), "allowed and nothing picked: on")
check(!R.recordingOff(refused: false, allowed: false, streams: true) && !R.recordingOff(refused: true, allowed: true, streams: true), "something streams: on, whatever macOS answers")
// Where the host, Sill for Mac and the device read it, as text.
func text(_ path: String) -> String { (try? String(contentsOfFile: path, encoding: .utf8)) ?? "" }
// The coordinator by the same path as the wiring above, so that a mutant of it is the one read.
let host = text(ProcessInfo.processInfo.environment["SILL_CHECK_COORDINATOR"] ?? "Sources/SillHost/StreamCoordinator.swift")
check(host.contains("restoreFits(keeping: nil); captureDidNotStart(source) }\n"), "a switch that ended with nothing streaming looks at why")
check(host.contains("captureRestart.startFailed(CaptureRestart.cause(domain: e.domain, code: e.code))"), "…by the capture's own error")
check(host.contains("            await select(.none, why: .captureStopped)\n            showCaptureNote() "), "…and so does a stop, once nothing streams")
check(host.contains("        if s.screenRecordingOff { state.screenRecordingOff = true }\n"), "the devices are told only while it is so")
check(text("Sources/SillMenuBar/Permissions.swift").contains("let sr = CGPreflightScreenCaptureAccess() && !captureRefused(), ax")
      && text("Sources/SillMenuBar/AppModel.swift").contains("permissions.captureRefused = { [weak self] in self?.coordinator?.status.snapshot.screenRecordingOff == true }"),
      "Settings › Permissions' row says Screen Recording is off then, and so does the menu")
check(text("iOSClient/StreamScreen.swift").contains("        if recordingOffShows { return linkLineAllowed ? ScreenRecordingOff.line : nil }\n"), "the device's line")

print("\(passes) ok, \(failures) FAIL")
exit(failures == 0 ? 0 : 1)
