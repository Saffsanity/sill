// UnlockTyping (Sources/StreamProtocol/UnlockTyping.swift) and LockPolicy.lockScreenUpNow, with the device's
// UnlockPolicy beside them (docs/unlock-biometric-plan.md). Kind 51: the Mac types a device's password at its own
// lock screen only if, at that very moment, its own witnesses say the screen is locked.
//   - decide: every combination against an oracle, the spacing at its edges, a clock set back.
//   - lockScreenUpNow: every console, screen and test reading; nothing unknown counts as locked.
//   - UnlockKeys (the host's): the layout's keys typed for each character, Shift and Option pressed around them as
//     keys, ⌘A with the layout's own "a", nothing at all for a character no key types (#257), no modifier left down.
//   - The Mac's switch (Let devices unlock this Mac), Caps Lock and an untypable password: refused, nothing typed.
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
var rng = SystemRandomNumberGenerator()
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}

// MARK: Constants and the wire

check(T.generation == 2 && T.followsGeneration == 2, "generation 2: it types, and follows each typing")
check(UnlockPolicy.hostTypes(T.generation) && UnlockPolicy.hostFollows(T.generation) && !UnlockPolicy.hostFollows(1),
      "the device reads this host's generation as typing and following; one of 1 as typing alone")
check(T.maxLength == 256 && T.maxLength == UnlockPolicy.maxLength, "256 characters at most, the device's too")
check(T.spacing == 2, "2 s between typings")
check(StreamMessageKind.unlockTyping.rawValue == 51 && StreamMessageKind(rawValue: 51) == .unlockTyping, "kind 51")
check(T.Result.allCases.map(\.rawValue) == ["typed", "unlocked", "offConsole", "notPaired", "invalid", "tooSoon", "off", "untypable", "capsLock"],
      "the results' raw values never change")
check(T.Words.toggle == "Let devices unlock this Mac", "the Mac's switch")
check(T.Words.footnoteOn.contains("never keeps it") && T.Words.footnoteOff.contains("once this is on") && T.Words.footnoteOn != T.Words.footnoteOff,
      "the switch's footnotes")
for w in [T.Words.toggle, T.Words.footnoteOn, T.Words.footnoteOff] {
    check(!w.contains("'") && !w.lowercased().contains("passcode"), "the Mac's words: curly apostrophes, no passcode: \(w)")
}
let enc = JSONEncoder(); enc.outputFormatting = .sortedKeys
func json<E: Encodable>(_ e: E) -> String { String(decoding: try! enc.encode(e), as: UTF8.self) }
check(json(UnlockRequest(password: "pw", token: 4)) == #"{"password":"pw","token":4}"#, "the request's JSON: \(json(UnlockRequest(password: "pw", token: 4)))")
check(json(UnlockAnswer(token: 4, result: .unlocked)) == #"{"result":"unlocked","token":4}"#, "the answer's JSON")
check(UnlockAnswer(token: 1, result: .typed).known == .typed, "a known result")
check(UnlockAnswer(token: 1, result: "later" == "" ? .typed : .tooSoon).known == .tooSoon, "a known refusal")
var later = UnlockAnswer(token: 1, result: .typed); later.result = "later"
check(later.known == nil, "a result this build does not know: nil")

// MARK: the follow: what the Mac's own witnesses say after a typing

check(json(UnlockAnswer(token: 4, result: .typed, follow: .stillLocked)) == #"{"follow":"stillLocked","result":"typed","token":4}"#, "a follow's JSON")
check(!json(UnlockAnswer(token: 4, result: .typed)).contains("follow"), "a first answer leaves the follow out")
check(UnlockAnswer(token: 4, result: .typed, follow: .unlocking).knownFollow == .unlocking, "a follow read back")
var laterFollow = UnlockAnswer(token: 1, result: .typed); laterFollow.follow = "later"
check(laterFollow.knownFollow == nil, "a follow this build does not know: none")
struct OlderAnswer: Decodable { var token: Int; var result: String }
check(Wire.decode(OlderAnswer.self, from: Wire.encode(UnlockAnswer(token: 9, result: .typed, follow: .stillLocked)))?.result == "typed",
      "a device before it reads a follow as the same typed answer")
check(T.stillLockedAfter == 5 && T.followFor == 30 && T.followEvery <= 0.25, "still locked after 5 s; followed 30 s, looked at 4 times a second")
for elapsed in [-1.0, 0, 1, 4.99, 5, 6, 29.9, 30, 31] { for fresh in [false, true] { for settled in [false, true] { for unlocking in [false, true] {
    let got = T.follow(elapsed: elapsed, screenLockedNow: fresh, locked: settled, unlocking: unlocking)
    var want: T.Follow?
    if elapsed >= 0 && elapsed < 30 {
        if unlocking || !fresh || !settled { want = .unlocking } else if elapsed >= 5 { want = .stillLocked }
    }
    check(got == want, "follow at \(elapsed) s, fresh \(fresh), settled \(settled), unlocking \(unlocking): \(String(describing: got)) wanted \(String(describing: want))")
}}}}
check(T.follow(elapsed: 4.9, screenLockedNow: true, locked: true, unlocking: false) == nil, "macOS still checking the password: nothing said yet")
check(T.follow(elapsed: 12, screenLockedNow: true, locked: true, unlocking: true) == .unlocking, "unlocking, however late: never still locked")

// MARK: decide, against an oracle

func oracle(allowed: Bool, fresh: Bool, locked: Bool, off: Bool, unlocking: Bool, paired: Bool, valid: Bool, last: Double?, now: Double,
            typable: Bool, caps: Bool) -> T.Result {
    if !allowed { return .off }
    if !paired { return .notPaired }
    if !valid { return .invalid }
    if off { return .offConsole }
    if !(fresh && locked && !unlocking) { return .unlocked }
    if let last, now >= last, now - last < 2 { return .tooSoon }
    if !typable { return .untypable }
    if caps { return .capsLock }
    return .typed
}
let lasts: [Double?] = [nil, 100, 98.0001, 98, 97.9999, 150]
var combos = 0
for allowed in [false, true] { for fresh in [false, true] { for locked in [false, true] { for off in [false, true] { for unlocking in [false, true] {
    for paired in [false, true] { for pw in ["hunter2", "", "a\nb"] { for last in lasts { for typable in [false, true] { for caps in [false, true] {
        combos += 1
        let got = T.decide(allowed: allowed, screenLockedNow: fresh, locked: locked, offConsole: off, unlocking: unlocking, paired: paired,
                           password: pw, lastTypedAt: last, now: 100, typable: typable, capsLock: caps)
        let want = oracle(allowed: allowed, fresh: fresh, locked: locked, off: off, unlocking: unlocking, paired: paired, valid: T.isValid(pw),
                          last: last, now: 100, typable: typable, caps: caps)
        check(got == want, "decide allowed \(allowed) fresh \(fresh) locked \(locked) off \(off) unlocking \(unlocking) paired \(paired) pw \(pw.debugDescription) last \(String(describing: last)) typable \(typable) caps \(caps): \(got) wanted \(want)")
        // The property the kind exists for: typed only with every witness saying locked, the switch on, every
        // character a key and Caps Lock off.
        if got == .typed { check(allowed && fresh && locked && !unlocking && !off && paired && typable && !caps, "typed with something not saying so") }
    }}}}}
}}}}}
check(combos == 2 * 2 * 2 * 2 * 2 * 2 * 3 * lasts.count * 2 * 2, "every combination")
// What is answered before the keyboard and the lock screen are asked: `decide`'s own first answers, and nothing else.
for allowed in [false, true] { for paired in [false, true] { for pw in ["hunter2", "", "a\nb", String(repeating: "x", count: 256), String(repeating: "x", count: 257), String(repeating: "x", count: 1_000_000)] {
    let first = T.refusedFirst(allowed: allowed, paired: paired, password: pw)
    let want: T.Result? = !allowed ? .off : !paired ? .notPaired : !T.isValid(pw) ? .invalid : nil
    check(first == want, "first: allowed \(allowed) paired \(paired) a password of \(pw.count): \(String(describing: first)), not \(String(describing: want))")
    for fresh in [false, true] { for off in [false, true] { for typable in [false, true] {
        let whole = T.decide(allowed: allowed, screenLockedNow: fresh, locked: true, offConsole: off, unlocking: false, paired: paired, password: pw,
                             lastTypedAt: nil, now: 0, typable: typable, capsLock: false)
        if let first { check(whole == first, "\(first) is the answer whatever the rest says (\(whole))") }
        else { check(![.off, .notPaired, .invalid].contains(whole), "not refused first: none of the first answers (\(whole))") }
    }}}
}}}
// The log: one line a reason in 10 s for a connection, and a clock set back says it again.
check(T.saysRefusal(lastSaidAt: nil, now: 5) && !T.saysRefusal(lastSaidAt: 5, now: 5) && !T.saysRefusal(lastSaidAt: 5, now: 14.99)
      && T.saysRefusal(lastSaidAt: 5, now: 15) && T.saysRefusal(lastSaidAt: 50, now: 5), "a refusal's line: at once, then once in 10 s")
// The payload's cap: the longest password that may be typed fits, however its characters are written.
for c in ["a", "é", "\"", "\\", "语", "🔑"] {
    let longest = Wire.encode(UnlockRequest(password: String(repeating: c, count: T.maxLength), token: Int.max))
    check(longest.count <= T.maxPayload, "256 times \(c): \(longest.count) bytes fit")
}
check(T.maxPayload == 8192, "a request of 8,192 bytes at most")
func d(_ last: Double?, _ now: Double) -> T.Result {
    T.decide(allowed: true, screenLockedNow: true, locked: true, offConsole: false, unlocking: false, paired: true, password: "pw",
             lastTypedAt: last, now: now, typable: true, capsLock: false)
}
func dd(allowed: Bool = true, fresh: Bool = true, locked: Bool = true, unlocking: Bool = false, typable: Bool = true, caps: Bool = false) -> T.Result {
    T.decide(allowed: allowed, screenLockedNow: fresh, locked: locked, offConsole: false, unlocking: unlocking, paired: true, password: "pw",
             lastTypedAt: nil, now: 0, typable: typable, capsLock: caps)
}
check(d(nil, 0) == .typed, "the first typing")
check(d(10, 11.999) == .tooSoon && d(10, 12) == .typed, "2 s apart at least, exactly 2 s typed")
check(d(10, 5) == .typed, "a clock set back does not hold it off")
check(dd(fresh: false) == .unlocked, "the settled reading says locked, the fresh witnesses say unlocked: nothing typed (the race)")
check(dd(unlocking: true) == .unlocked, "a witness already unlocking: nothing typed")
check(dd(locked: false) == .unlocked, "the settled reading unlocked: nothing typed")
check(dd(allowed: false) == .off, "the Mac's switch off: nothing typed")
check(dd(typable: false) == .untypable, "a character with no key: nothing typed")
check(dd(caps: true) == .capsLock, "Caps Lock on: nothing typed")
check(dd(allowed: false, fresh: false) == .off && dd(fresh: false, typable: false, caps: true) == .unlocked,
      "the switch first; an unlocked Mac says unlocked before anything about the password")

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

// MARK: The keys typed (UnlockKeys)

typealias K = UnlockKeys
typealias P = UnlockKeys.Press
check(K.shiftKey == 56 && K.optionKey == 58 && K.commandKey == 55 && K.deleteKey == 51 && K.returnKey == 36 && K.ansiA == 0,
      "kVK_Shift, kVK_Option, kVK_Command, kVK_Delete, kVK_Return, kVK_ANSI_A")
check(K.shiftFlag == 0x02_0000 && K.optionFlag == 0x08_0000 && K.commandFlag == 0x10_0000, "the flags' bits")
// The table is typed text's (LayoutKeys, #556): checked with its mutants by typed-keys; read here as the unlock uses it.
check(LayoutKeys.keypad.count == 18 && !LayoutKeys.keypad.contains(0) && LayoutKeys.keypad.contains(82), "the keypad's keys left out")
// A US-like table: lower case plain, capitals with Shift, "@" Shift-2, "é" none (a dead key there), "π" Option-P,
// "∏" Shift-Option-P.
let us: [Character: P] = ["a": P(virtualKey: 0), "A": P(virtualKey: 0, shift: true), "h": P(virtualKey: 4), "H": P(virtualKey: 4, shift: true),
                          "2": P(virtualKey: 19), "@": P(virtualKey: 19, shift: true), "p": P(virtualKey: 35),
                          "π": P(virtualKey: 35, option: true), "∏": P(virtualKey: 35, shift: true, option: true), " ": P(virtualKey: 49)]
check(K.presses(for: "aH@", table: us) == [P(virtualKey: 0), P(virtualKey: 4, shift: true), P(virtualKey: 19, shift: true)], "each character's key")
check(K.presses(for: "aé", table: us) == nil && K.typing("aé", table: us) == nil, "a character no key types: nothing at all (never sent as text)")
check(K.presses(for: "", table: us) == [], "nothing for nothing")
check(LayoutKeys.better(P(virtualKey: 1), than: nil) && LayoutKeys.better(P(virtualKey: 1), than: P(virtualKey: 2, shift: true))
      && !LayoutKeys.better(P(virtualKey: 1, shift: true), than: P(virtualKey: 2)) && !LayoutKeys.better(P(virtualKey: 1), than: P(virtualKey: 2))
      && LayoutKeys.better(P(virtualKey: 1, option: true), than: P(virtualKey: 2, shift: true, option: true)),
      "the table keeps the press with the fewest modifiers, the first found among equals")
func E(_ k: UInt16, _ down: Bool, _ flags: UInt64, _ c: Character? = nil) -> K.Event { K.Event(virtualKey: k, down: down, flags: flags, character: c) }
let clear = [E(55, true, K.commandFlag), E(0, true, K.commandFlag), E(0, false, K.commandFlag), E(55, false, 0), E(51, true, 0), E(51, false, 0)]
let enter = [E(36, true, 0), E(36, false, 0)]
check(K.typing("aH", table: us) == clear + [E(0, true, 0, "a"), E(0, false, 0, "a"),
                                             E(56, true, K.shiftFlag), E(4, true, K.shiftFlag, "H"), E(4, false, K.shiftFlag, "H"), E(56, false, 0)] + enter,
      "⌘A, Delete, a, Shift down H Shift up, Return")
let pi = E(35, true, K.shiftFlag | K.optionFlag, "∏")
check(K.typing("∏", table: us) == clear + [E(56, true, K.shiftFlag), E(58, true, K.shiftFlag | K.optionFlag), pi,
                                            E(35, false, K.shiftFlag | K.optionFlag, "∏"), E(58, false, K.shiftFlag), E(56, false, 0)] + enter,
      "Shift and Option both down around the key, up in the reverse order")
check(K.typing("π", table: us) == clear + [E(58, true, K.optionFlag), E(35, true, K.optionFlag, "π"), E(35, false, K.optionFlag, "π"), E(58, false, 0)] + enter,
      "Option alone")
// AZERTY: "a" is kVK_ANSI_Q's key (12); ⌘A must be ⌘ with that key, never kVK_ANSI_A (that is ⌘Q there).
let azerty: [Character: P] = ["a": P(virtualKey: 12), "q": P(virtualKey: 0), "A": P(virtualKey: 12, shift: true)]
check(K.typing("q", table: azerty).map { Array($0.prefix(3)).map(\.virtualKey) } == [55, 12, 12], "⌘A takes the layout's own a")
check(K.typing("q", table: ["q": P(virtualKey: 12)]).map { Array($0.prefix(3)).map(\.virtualKey) } == [55, 0, 0], "no a on the layout: kVK_ANSI_A")
check(K.typing("q", table: ["q": P(virtualKey: 12), "a": P(virtualKey: 7, shift: true)]).map { Array($0.prefix(3)).map(\.virtualKey) } == [55, 0, 0],
      "an a that needs Shift is not ⌘A's key")
// Every key that goes down comes up, nothing typed carries ⌘, the last event leaves no flag, each modifier's event
// carries the flags then held, each character's event the flags of the modifiers held, and the characters spell it.
func balanced(_ events: [K.Event], _ password: String) -> Bool {
    var down: Set<UInt16> = []
    var held: UInt64 = 0
    var typed: [Character] = []
    for (i, e) in events.enumerated() {
        if e.down { if down.contains(e.virtualKey) { return false }; down.insert(e.virtualKey) }
        else { if !down.contains(e.virtualKey) { return false }; down.remove(e.virtualKey) }
        switch e.virtualKey {
        case K.shiftKey where i >= 6: held = e.down ? held | K.shiftFlag : held & ~K.shiftFlag; if e.flags != held { return false }
        case K.optionKey where i >= 6: held = e.down ? held | K.optionFlag : held & ~K.optionFlag; if e.flags != held { return false }
        case K.commandKey: if e.flags != (e.down ? K.commandFlag : 0) { return false }
        default:
            if i >= 6, e.flags & K.commandFlag != 0 { return false }
            if i >= 6, e.character != nil, e.flags != held { return false }
            if let c = e.character, e.down { typed.append(c) }
        }
    }
    return down.isEmpty && events.last?.flags == 0 && String(typed) == password
}
let fullTable: [Character: P] = {
    var t: [Character: P] = [:]
    for (i, c) in "abcdefghijklmnopqrstuvwxyz0123456789 ".enumerated() { t[c] = P(virtualKey: UInt16(i)) }
    for (i, c) in "ABCDEFGHIJKLMNOPQRSTUVWXYZ)!@#$%^&*(_".enumerated() where t[c] == nil { t[c] = P(virtualKey: UInt16(i), shift: true) }
    for (i, c) in "å∫ç∂ƒ©˙∆˚¬µøπœ®ß†√∑≈¥Ω".enumerated() where t[c] == nil { t[c] = P(virtualKey: UInt16(i), option: true) }
    for (i, c) in "ÅıÇÎÏ˝ÓÔÒÂØ∏Œ‰Í◊„˛Á¸".enumerated() where t[c] == nil { t[c] = P(virtualKey: UInt16(i), shift: true, option: true) }
    return t
}()
let typables = Array(fullTable.keys)
for _ in 0..<5_000 {
    let n = Int.random(in: 1...40, using: &rng)
    let pw = String((0..<n).map { _ in typables.randomElement(using: &rng)! })
    guard let events = K.typing(pw, table: fullTable) else { check(false, "typable: \(pw)"); continue }
    check(balanced(events, pw), "balanced and spelled: \(pw.debugDescription)")
    check(events.prefix(6).map(\.virtualKey) == [55, 0, 0, 55, 51, 51] && Array(events.suffix(2)) == enter, "cleared first, Return last")
    var withOne = pw; withOne.insert("é", at: withOne.index(withOne.startIndex, offsetBy: Int.random(in: 0...n, using: &rng)))
    check(K.typing(withOne, table: fullTable) == nil, "one untypable character anywhere: nothing")
}
check(!balanced([E(56, true, K.shiftFlag)], ""), "the balance itself: a Shift left down fails it")
check(!balanced(clear + [E(4, true, 0, "h"), E(4, false, 0, "h")] + enter, "H"), "the balance itself: a capital typed as its lower case fails it")

// MARK: The password's rule, the same on both ends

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
    let r = T.decide(allowed: true, screenLockedNow: fresh, locked: settledLocked, offConsole: false, unlocking: unlocking, paired: true,
                     password: "pw", lastTypedAt: nil, now: arrives, typable: true, capsLock: false)
    if r == .typed { newTyped += 1; if arrives >= unlockAt { newLanded += 1 } }
}
check(trials > 10_000 && oldLanded > 0, "the model shows the race before kind 51: \(oldLanded) of \(trials) taps landed in the unlocked Mac")
check(newLanded == 0, "with kind 51 none lands after the unlock: \(newLanded) of \(trials)")
check(newTyped > 0, "and a Mac still locked is typed into: \(newTyped) of \(trials)")
print("unlock-typing: the race in the model: \(oldLanded) of \(trials) taps landed in an unlocked Mac before, \(newLanded) now")

print("unlock-typing: \(checks) checks, \(failures) failures")
exit(failures == 0 ? 0 : 1)
