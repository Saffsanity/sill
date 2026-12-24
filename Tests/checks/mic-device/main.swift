// DeviceMicrophone (iOSClient/DeviceMicrophone.swift) on its own (run.sh): the reviews of the 0.7.1 test build
// (review-071-ios-input, 1, 3 and 11).
//   swiftc -O iOSClient/DeviceMicrophone.swift Tests/checks/mic-device/main.swift -o .build/checks/mic-device/check
import Foundation

var failures = 0, checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}
typealias D = DeviceMicrophone

// MARK: A call, and trying again

do {
    var h = D.Hold()
    check(!h.stands && h.told(starting: false) == nil && h.told(starting: true) == nil, "nothing holds it")
    h.began()
    check(h.stands && h.interrupted && !h.failed && h.told(starting: false) == .call, "a call: paused")
    h.ended()
    check(h == D.Hold(), "its end: free")

    // iOS never says the end (a call declined on the banner, Siri). The rule before waited for it for good.
    h.began()
    check(h.lookAgain() && !h.stands, "Sill back in front: tried again")
    check(h.told(starting: true) == .call, "the row and the Mac still hear of the call while the engine starts")
    check(h.told(starting: false) == nil, "but not when nothing starts, the Mac's app having let the microphone go meanwhile: never stuck")
    h.started()
    check(h == D.Hold(), "the engine starts: the call is over, whatever iOS said")

    // The call is still on: the engine does not start, and the row says the call, not "no microphone".
    h.began()
    _ = h.lookAgain()
    h.startFailed()
    check(h.interrupted && !h.failed && h.told(starting: false) == .call, "still on the call: paused by it, as before")
    check(h.lookAgain() && !h.stands, "and tried again at the next look")
    h.ended()
    check(h == D.Hold(), "iOS says the end after all: free")

    // No microphone: said as that, tried again, and never as a call.
    h.startFailed()
    check(h.failed && !h.interrupted && h.told(starting: false) == .noMicrophone, "an engine that does not start: no microphone")
    check(h.lookAgain() && !h.stands && h.told(starting: true) == .noMicrophone, "tried again")
    h.startFailed()
    check(h.failed && !h.interrupted, "still none: said as that")
    h.ended()
    check(h == D.Hold(), "an interruption's end frees it too")
    check(!h.lookAgain() && h == D.Hold(), "a look with nothing to try again changes nothing")

    // A call that comes while it is tried again is a call, and so is one that comes as the engine starts and fails for it.
    h.began(); _ = h.lookAgain(); h.began()
    check(h.interrupted, "a second call while trying: paused by it")
    h.startFailed()
    check(h.interrupted, "the start that failed for that call: the call, not a missing microphone")
    // A start that worked, then a failure: no call any more.
    h.ended(); h.began(); _ = h.lookAgain(); h.started(); h.startFailed()
    check(h.failed && !h.interrupted, "a failure after a start that worked: no microphone, not the old call")
    check(D.Hold.lookEvery >= 10 && D.Hold.lookEvery <= 30, "a call whose end never comes is looked at again soon, and not in a loop")
}

// Random lives: a phone with calls whose end iOS says or not, and looks. `call`: what is really so.
struct Rng {
    var s: UInt64
    mutating func next() -> UInt64 {
        s &+= 0x9E37_79B9_7F4A_7C15
        var z = s
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func below(_ n: Int) -> Int { Int(next() % UInt64(n)) }
}
var rng = Rng(s: 0x071_1221)
var stuck = 0, wrongWords = 0, looks = 0, stuckBefore = 0
for _ in 0..<20_000 {
    var h = D.Hold(), call = false, wanted = true
    var before = false                      // the rule before: interrupted until iOS says the end
    for _ in 0..<12 {
        switch rng.below(5) {
        case 0: call = true; h.began(); before = true
        case 1:                             // the call ends; iOS says so half the time
            guard call else { continue }
            call = false
            if rng.below(2) == 0 { h.ended(); before = false }
        case 2:                             // Sill back in front (or the switch, a session, a headset): a look, and the engine
            looks += 1
            if h.lookAgain(), wanted { if call { h.startFailed() } else { h.started() } }
            if wanted ? h.stands != call : h.stands { stuck += 1 }
            if wanted, call, h.told(starting: false) != .call { wrongWords += 1 }
            if !call, h.told(starting: false) != nil { wrongWords += 1 }
            if before, !call { stuckBefore += 1 }
        case 3: wanted.toggle()             // the Mac's app takes the microphone up, or lets it go
            if wanted, !h.stands, h.why != nil { if call { h.startFailed() } else { h.started() } }
        default: break
        }
    }
}
check(stuck == 0, "after every look the microphone the Mac wants is held exactly while a call is on, and one it does not want by nothing (\(stuck) of \(looks) looks not)")
check(wrongWords == 0, "and the row says the call while it is on, and none that is over (\(wrongWords) not)")
check(stuckBefore > 1_000, "the rule before was still paused with no call on at \(stuckBefore) of \(looks) looks")

// MARK: A route that won't settle

/// The voice engine made again at each change of the sound's configuration, `change` seconds after each start while
/// `changesLeft` says one comes: how often it was made again in `seconds`, and whether it was given up.
func life(changes: Int, every change: Double, seconds: Double = 60.1, limited: Bool = true) -> (again: Int, gaveUp: Bool) {
    var r = D.Restarts(), t = 0.0, again = 0
    for _ in 0..<changes {
        t += change
        guard t <= seconds else { break }
        if limited, !r.again(at: t) { return (again, true) }
        again += 1
    }
    return (again, false)
}
let settles = life(changes: 3, every: 0.4)
check(settles.again == 3 && !settles.gaveUp, "a headset that settles after three changes: made again three times, and it goes on")
let loops = life(changes: 1_000, every: 0.4)
check(loops.again == D.Restarts.most && loops.gaveUp, "a change at every start: made again \(loops.again) times, then the row says so")
check(life(changes: 1_000, every: 0.4, limited: false).again == 150, "the rule before made it again 150 times a minute")
let nowAndThen = life(changes: 1_000, every: 3)
check(nowAndThen.again == 20 && !nowAndThen.gaveUp, "a change every 3 s (a person trying headsets): never given up")
do {
    var r = D.Restarts()
    for k in 0..<D.Restarts.most { check(r.again(at: Double(k)), "restart \(k + 1)") }
    check(!r.again(at: 5), "one more within the window: no")
    check(r.times.count == D.Restarts.most, "a refused one is not counted")
    check(!r.again(at: D.Restarts.window - 0.001) && r.again(at: D.Restarts.window), "the first one out of the window: one more")
}
check(D.Restarts.most == 5 && D.Restarts.window == 10, "five in ten seconds")

// MARK: A Mac that keeps stopping it (2026-12-22)

do {
    // That night: the Mac's word turned every 0.21 s for as long as an app listened.
    func night(limited: Bool, seconds: Double) -> (starts: Int, rests: Int, most: Int) {
        var s = D.Starts(), t = 0.0, starts: [Double] = [], rests = 0
        while t < seconds {
            if !limited || s.start(at: t) { starts.append(t); t += 0.21 } else { rests += 1; t += D.Starts.rest; s = D.Starts() }
        }
        // The most in any minute: a Mac before 0.7.2 refuses the seventh.
        let most = starts.indices.map { i in starts[i...].prefix { $0 - starts[i] < 60 }.count }.max() ?? 0
        return (starts.count, rests, most)
    }
    let before = night(limited: false, seconds: 60), after = night(limited: true, seconds: 600)
    check(before.starts == 286, "a minute of it without a limit: \(before.starts) starts")
    check(after.starts == 50 && after.rests == 10 && after.most == 5, "ten minutes with it: \(after.starts) starts, \(after.most) in any minute, \(after.rests) rests")
    // Control Center pulled down and up every few seconds: never held.
    var hand = D.Starts(), held = 0
    for i in 0..<100 { if !hand.start(at: Double(i) * 2.1) { held += 1 } }
    check(held == 0, "a start every two seconds: never held (\(held))")
    var e = D.Starts()
    for k in 0..<D.Starts.limit { check(e.start(at: Double(k)), "start \(k + 1)") }
    check(!e.start(at: 5) && e.made.count == D.Starts.limit, "one more within the span: no, and not counted")
    check(!e.start(at: D.Starts.span - 0.001) && e.start(at: D.Starts.span), "the first one out of the span: one more")
    check(D.Starts.limit == 5 && D.Starts.span == 10 && D.Starts.rest == 60, "five in ten seconds, then a minute")
    // It rests: held by neither a call nor a missing microphone, and tried again by whatever may free it.
    var h = D.Hold()
    h.startedTooOften()
    check(h.stands && h.rests && !h.failed && !h.interrupted && h.told(starting: false) == .restless, "it rests, and is said to")
    check(h.lookAgain() && !h.stands && !h.rests, "tried again")
    h.startedTooOften()
    h.started()
    check(h == D.Hold(), "a start that worked ends it")
    h.startedTooOften(); h.began()
    check(h.interrupted && !h.rests, "a call while it rests: the call")
    h.ended()
    check(h == D.Hold(), "whose end frees it")
    check(D.restless(mac: "Mac mini") == "Mac mini kept stopping this microphone, so it rests for a minute. Turn this off and on to try again now.", "the row's words")
}

// MARK: Awake, and the row's words

check(D.lastUse(recording: true, stoppedAt: nil, now: 50) == 50 && D.lastUse(recording: true, stoppedAt: 20, now: 50) == 50, "recording: used now")
check(D.lastUse(recording: false, stoppedAt: 20, now: 50) == 20, "stopped: used then")
check(D.lastUse(recording: false, stoppedAt: nil, now: 50) == nil, "never recorded: no use")
let words = "Mac mini hears this iPhone’s microphone as Sill Microphone. While it’s on, sound from Mac mini plays as on a call."
check(D.footnote(words, heard: true, device: "iPhone") == words + " This iPhone stays awake meanwhile.", "heard: the row says the phone stays awake")
check(D.footnote(words, heard: false, device: "iPhone") == words, "not heard: its words alone")
check(D.awake(device: "iPad") == "This iPad stays awake meanwhile.", "an iPad's")

print("mic-device: \(checks) checks, \(failures) failures")
exit(failures == 0 ? 0 : 1)
