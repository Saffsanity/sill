// UnlockTyping (Sources/StreamProtocol/UnlockTyping.swift) and LockPolicy.lockScreenUpNow, with the device's
// UnlockPolicy beside them (docs/unlock-biometric-plan.md). Kind 51: the Mac types a device's password at its own
// lock screen only if, at that very moment, its own witnesses say the screen is locked.
//   - decide: every combination against an oracle, the spacing at its edges, a clock set back.
//   - lockScreenUpNow: every console, screen and test reading; nothing unknown counts as locked.
//   - events: exactly what is typed, nothing for an invalid password, no modifier left down.
//   - isValid: the same rule as the device's (UnlockPolicy), on edge cases and random strings.
//   - Result: its raw values, a note on the device for each refusal, an unknown one read as refused.
//   - The JSON of the request and the answer.
//   - The race: a real unlock while the device's view lags it; typing from the device lands keys in the
//     unlocked Mac, the Mac's own decision never does.
import Foundation

typealias T = UnlockTyping
typealias L = LockPolicy
var checks = 0
var failures = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}

// MARK: Constants and the wire

check(T.generation == 1, "generation 1")
check(T.maxLength == 256 && T.maxLength == UnlockPolicy.maxLength, "256 characters at most, the device's too")
check(T.spacing == 2, "2 s between typings")
check(StreamMessageKind.unlockTyping.rawValue == 51 && StreamMessageKind(rawValue: 51) == .unlockTyping, "kind 51")
check(T.Result.allCases.map(\.rawValue) == ["typed", "unlocked", "offConsole", "notPaired", "invalid", "tooSoon"], "the results' raw values never change")
let enc = JSONEncoder(); enc.outputFormatting = .sortedKeys
func json<E: Encodable>(_ e: E) -> String { String(decoding: try! enc.encode(e), as: UTF8.self) }
check(json(UnlockRequest(password: "pw", token: 4)) == #"{"password":"pw","token":4}"#, "the request's JSON: \(json(UnlockRequest(password: "pw", token: 4)))")
check(json(UnlockAnswer(token: 4, result: .unlocked)) == #"{"result":"unlocked","token":4}"#, "the answer's JSON")
check(UnlockAnswer(token: 1, result: .typed).known == .typed, "a known result")
check(UnlockAnswer(token: 1, result: "later" == "" ? .typed : .tooSoon).known == .tooSoon, "a known refusal")
var later = UnlockAnswer(token: 1, result: .typed); later.result = "later"
check(later.known == nil, "a result this build does not know: nil")

// MARK: decide, against an oracle

func oracle(fresh: Bool, locked: Bool, off: Bool, unlocking: Bool, paired: Bool, valid: Bool, last: Double?, now: Double) -> T.Result {
    if !paired { return .notPaired }
    if !valid { return .invalid }
    if off { return .offConsole }
    if !(fresh && locked && !unlocking) { return .unlocked }
    if let last, now >= last, now - last < 2 { return .tooSoon }
    return .typed
}
let lasts: [Double?] = [nil, 100, 98.0001, 98, 97.9999, 150]
var combos = 0
for fresh in [false, true] { for locked in [false, true] { for off in [false, true] { for unlocking in [false, true] {
    for paired in [false, true] { for pw in ["hunter2", "", "a\nb"] { for last in lasts {
        combos += 1
        let got = T.decide(screenLockedNow: fresh, locked: locked, offConsole: off, unlocking: unlocking, paired: paired,
                           password: pw, lastTypedAt: last, now: 100)
        let want = oracle(fresh: fresh, locked: locked, off: off, unlocking: unlocking, paired: paired, valid: T.isValid(pw), last: last, now: 100)
        check(got == want, "decide fresh \(fresh) locked \(locked) off \(off) unlocking \(unlocking) paired \(paired) pw \(pw.debugDescription) last \(String(describing: last)): \(got) wanted \(want)")
        // The property the kind exists for: typed only with every witness saying locked.
        if got == .typed { check(fresh && locked && !unlocking && !off && paired, "typed with a witness not saying locked") }
    }}}
}}}}
check(combos == 2 * 2 * 2 * 2 * 2 * 3 * lasts.count, "every combination")
func d(_ last: Double?, _ now: Double) -> T.Result {
    T.decide(screenLockedNow: true, locked: true, offConsole: false, unlocking: false, paired: true, password: "pw", lastTypedAt: last, now: now)
}
check(d(nil, 0) == .typed, "the first typing")
check(d(10, 11.999) == .tooSoon && d(10, 12) == .typed, "2 s apart at least, exactly 2 s typed")
check(d(10, 5) == .typed, "a clock set back does not hold it off")
check(T.decide(screenLockedNow: false, locked: true, offConsole: false, unlocking: false, paired: true, password: "pw", lastTypedAt: nil, now: 0) == .unlocked,
      "the settled reading says locked, the fresh witnesses say unlocked: nothing typed (the race)")
check(T.decide(screenLockedNow: true, locked: true, offConsole: false, unlocking: true, paired: true, password: "pw", lastTypedAt: nil, now: 0) == .unlocked,
      "a witness already unlocking: nothing typed")
check(T.decide(screenLockedNow: true, locked: false, offConsole: false, unlocking: false, paired: true, password: "pw", lastTypedAt: nil, now: 0) == .unlocked,
      "the settled reading unlocked: nothing typed")

// MARK: lockScreenUpNow, every combination

let consoles: [L.Console] = [.notRead, .thisUser, .otherUser, .nobody, .unreadable]
let screens: [L.Screen] = [.notRead, .locked, .unlocked, .unreadable]
let tests: [L.Reading?] = [nil, .unlocked, .screenLocked, .offConsole]
for console in consoles { for screen in screens { for test in tests { for witnessed in [false, true] {
    let got = L.lockScreenUpNow(console: console, screen: screen, test: test, screenWitnessed: witnessed)
    var want = console == .thisUser
    if witnessed { want = want && screen == .locked }
    if let test { want = want && test == .screenLocked } else { want = want && witnessed }
    check(got == want, "lockScreenUpNow \(console) \(screen) test \(String(describing: test)) witnessed \(witnessed): \(got) wanted \(want)")
    if got { check(console == .thisUser, "up with another user, nobody or an unknown console") }
    if got, witnessed { check(screen == .locked, "up with the screen's own state not saying locked") }
}}}}
check(!L.lockScreenUpNow(console: .thisUser, screen: .unreadable, test: nil, screenWitnessed: true),
      "an unreadable screen is not locked here (the settled reading counts it locked; typing a password needs it known)")
check(!L.lockScreenUpNow(console: .thisUser, screen: .notRead, test: nil, screenWitnessed: false),
      "a test host with nothing to say: not up")
check(L.lockScreenUpNow(console: .thisUser, screen: .notRead, test: .screenLocked, screenWitnessed: false),
      "a test host's SILL_TEST_LOCKED with its screen not consulted: up")
check(!L.lockScreenUpNow(console: .thisUser, screen: .unlocked, test: .screenLocked, screenWitnessed: true),
      "a test reading never overrides the real screen saying unlocked")

// MARK: The keys typed

let cmd = T.commandFlag
check(cmd == 1 << 20, "⌘ is bit 20")
check(T.events(for: "hunter2") == [
    .key(hidUsage: 0xE3, down: true, modifiers: cmd), .key(hidUsage: 4, down: true, modifiers: cmd),
    .key(hidUsage: 4, down: false, modifiers: cmd), .key(hidUsage: 0xE3, down: false, modifiers: 0),
    .key(hidUsage: 42, down: true, modifiers: 0), .key(hidUsage: 42, down: false, modifiers: 0),
    .text("hunter2"),
    .key(hidUsage: 40, down: true, modifiers: 0), .key(hidUsage: 40, down: false, modifiers: 0)], "⌘A, Delete, the text, Return")
for bad in ["", "a\nb", "a\rb", "a\tb", "\u{7F}", "\u{0}", String(repeating: "x", count: 257)] {
    check(T.events(for: bad).isEmpty, "nothing typed for \(bad.prefix(8).debugDescription)")
}
// Every key that goes down comes up, and nothing typed after ⌘'s up carries ⌘.
func balanced(_ events: [InputEvent]) -> Bool {
    var down: Set<UInt16> = []
    var commandUp = false
    for e in events {
        switch e {
        case .key(let usage, let isDown, let mods):
            if isDown { if down.contains(usage) { return false }; down.insert(usage) } else { if !down.contains(usage) { return false }; down.remove(usage) }
            if usage == T.commandUsage, !isDown { commandUp = true } else if commandUp, mods & cmd != 0 { return false }
        case .text: if !commandUp { return false }
        default: return false
        }
    }
    return down.isEmpty
}
check(balanced(T.events(for: "hunter2")), "every key up, no ⌘ after ⌘'s up, the text typed with nothing held")

// MARK: The password's rule, the same on both ends

var rng = SystemRandomNumberGenerator()
let alphabet: [Character] = Array("aZ9 é✓密👩‍👩‍👧") + ["\n", "\t", "\r", "\u{7F}", "\u{1}", "\u{20}"]
for n in [0, 1, 255, 256, 257] {
    let s = String(repeating: "é", count: n)
    check(T.isValid(s) == UnlockPolicy.isValid(s), "isValid agrees at \(n) characters")
}
for _ in 0..<20_000 {
    let n = Int.random(in: 0...260, using: &rng)
    let s = String((0..<n).map { _ in alphabet.randomElement(using: &rng)! })
    check(T.isValid(s) == UnlockPolicy.isValid(s), "isValid agrees: \(s.prefix(12).debugDescription)")
}

// MARK: The device's notes for each result

check(UnlockPolicy.Copy.refusal(T.Result.typed.rawValue, mac: "M") == nil, "typed: no note")
var refusalNotes: Set<String> = []
for r in T.Result.allCases where r != .typed {
    let note = UnlockPolicy.Copy.refusal(r.rawValue, mac: "M")
    check(note != nil && note != UnlockPolicy.Copy.refusal("unknown result", mac: "M"), "\(r) has a note of its own")
    if let note { refusalNotes.insert(note) }
}
check(refusalNotes.count == T.Result.allCases.count - 1, "every refusal's note differs")
check(UnlockPolicy.Copy.refusal("unknown result", mac: "M") != nil, "an unknown result reads as refused")
check(UnlockPolicy.phase(after: .waiting(token: 1, at: 0), answer: 1, result: T.Result.typed.rawValue, now: 1) == .typed(at: 1),
      "the device reads the Mac's typed as typed")

// MARK: The race

// A real unlock at the Mac at `unlockAt`. The device learns of it from a window list sent after the host's 2 s
// settle and a link's delay; its tap's message arrives at the Mac a link's delay after it is sent. Before kind 51
// the device sent the keys (kind 8) whenever its own view said locked, and the Mac posted them as they came; now
// the Mac decides at arrival by its fresh witnesses, which say unlocked from `unlockAt` on.
var oldLanded = 0, newLanded = 0, trials = 0, newTyped = 0
for _ in 0..<50_000 {
    let unlockAt = Double.random(in: 10...20, using: &rng)
    let link = Double.random(in: 0.002...0.3, using: &rng)
    let deviceSeesUnlockAt = unlockAt + L.Reader.settle + link
    let tapAt = Double.random(in: 5...25, using: &rng)
    guard tapAt < deviceSeesUnlockAt else { continue }          // the device's chip shows only while it reads locked
    trials += 1
    let arrives = tapAt + link
    if arrives >= unlockAt { oldLanded += 1 }                 // kind 8: posted as it came, into the unlocked Mac
    let fresh = arrives < unlockAt
    let settledLocked = arrives < unlockAt + L.Reader.settle
    let unlocking = arrives >= unlockAt && settledLocked
    let r = T.decide(screenLockedNow: fresh, locked: settledLocked, offConsole: false, unlocking: unlocking, paired: true,
                     password: "pw", lastTypedAt: nil, now: arrives)
    if r == .typed { newTyped += 1; if arrives >= unlockAt { newLanded += 1 } }
}
check(trials > 10_000 && oldLanded > 0, "the model shows the race before kind 51: \(oldLanded) of \(trials) taps landed in the unlocked Mac")
check(newLanded == 0, "with kind 51 none lands after the unlock: \(newLanded) of \(trials)")
check(newTyped > 0, "and a Mac still locked is typed into: \(newTyped) of \(trials)")
print("unlock-typing: the race in the model: \(oldLanded) of \(trials) taps landed in an unlocked Mac before, \(newLanded) now")

print("unlock-typing: \(checks) checks, \(failures) failures")
exit(failures == 0 ? 0 : 1)
