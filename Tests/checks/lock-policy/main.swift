// LockPolicy (Sources/SillHost/LockPolicy.swift; docs/locked-mac-plan.md), pure, compiled with
// StreamProtocol's sources as one module (the real files: module.txt): the three readings and how the
// witnesses make one (unknown counts as locked), what each notification sets, the effective reading's
// settle (an unlock only after 2 s of every witness saying so and a session read made since), when
// SessionLock reads, what each reading allows, what the server's gate withholds, a device's requests at
// each reading, the window list, the placeholder's size, the window that comes back, the TEST ONLY hooks'
// words, the lines, LockGate, the device's words and cover (Switcher.swift's LockedMac), and a copy of
// the coordinator's glue (StreamCoordinator.swift's `lockChanged`, `enforceLock`, `select`'s gate and its
// end, `lockedMidSwitch`, `afterUnlock`, `handle`'s weighing at the reading as a message arrived and now)
// run through directed and random sessions: no window and no display starts streaming while the gate
// reads locked, a locked Mac with a device settles on the placeholder, a pick made while locked never
// streams, and what streamed at the lock comes back after the unlock unless a pick, its closing or
// nobody left says otherwise.
import Foundation
import AppKit

var checks = 0, failures = 0
func check(_ ok: Bool, _ what: String) {
    checks += 1
    if ok { print("ok   \(what)") } else { failures += 1; print("FAIL \(what)") }
    fflush(stdout)
}
func json<T: Encodable>(_ v: T) -> String { String(decoding: Wire.encode(v), as: UTF8.self) }
/// The same with its keys sorted: two encodes of one value need not list them in one order.
func sortedJSON<T: Encodable>(_ v: T) -> String {
    let e = JSONEncoder()
    e.outputFormatting = [.sortedKeys]
    return String(decoding: (try? e.encode(v)) ?? Data(), as: UTF8.self)
}

typealias P = LockPolicy
typealias R = LockPolicy.Request
typealias Reading = LockPolicy.Reading
let readings = Reading.allCases

// MARK: - The readings

check(readings == [.unlocked, .screenLocked, .offConsole], "three readings, in the order of what each keeps from the devices")
check(Reading.unlocked < .screenLocked && Reading.screenLocked < .offConsole, "unlocked < screen locked < off console")
check(!Reading.unlocked.locked && Reading.screenLocked.locked && Reading.offConsole.locked, "both locked readings are locked")
for a in readings { for b in readings {
    check(P.restrictive(a, b) == max(a, b) && P.restrictive(a, b) == P.restrictive(b, a), "restrictive(\(a), \(b)) is the more restrictive")
} }

// MARK: - The witnesses' readers

let me: UInt32 = 501
check(P.console(name: "noah", uid: me, ownUID: me, readable: true) == .thisUser, "the console's user is this one: this user")
check(P.console(name: "loginwindow", uid: 0, ownUID: me, readable: true) == .otherUser,
      "loginwindow on the console (a fast user switch, uid 0): another user")
check(P.console(name: "loginwindow", uid: me, ownUID: me, readable: true) == .otherUser, "loginwindow is never this user, whatever its uid")
check(P.console(name: "alex", uid: 502, ownUID: me, readable: true) == .otherUser, "another user's session: another user")
check(P.console(name: nil, uid: 0, ownUID: me, readable: true) == .nobody && P.console(name: "", uid: me, ownUID: me, readable: true) == .nobody,
      "no console user: nobody")
check(P.console(name: "noah", uid: me, ownUID: me, readable: false) == .unreadable, "the dynamic store not asked: unreadable")

check(P.screen(registered: 0, got: 0, state: 0) == .unlocked, "notify state 0: the screen unlocked")
check(P.screen(registered: 0, got: 0, state: 1) == .locked && P.screen(registered: 0, got: 0, state: 7) == .locked, "notify state not 0: locked")
check(P.screen(registered: 1, got: 0, state: 0) == .unreadable && P.screen(registered: 0, got: 2, state: 0) == .unreadable,
      "a registration or a read that failed: unreadable")
check(P.screenStateName == "com.apple.sessionagent.screenIsLocked", "the screen's notify name")
// loginwindow posts a lock under the state's own name and an unlock under another (its log, 2026-12-21): both are heard.
check(P.screenUnlockedName == "com.apple.sessionagent.screenIsUnlocked" && P.screenNames(state: P.screenStateName) == [P.screenStateName, P.screenUnlockedName],
      "the state's name, then the unlock's: \(P.screenNames(state: P.screenStateName))")
check(P.screenNames(state: "me.saffer.sill.test.x") == ["me.saffer.sill.test.x", "me.saffer.sill.test.x.unlocked"],
      "a test's own name has its own unlock's, never macOS's: \(P.screenNames(state: "me.saffer.sill.test.x"))")

check(P.session(nil) == .noDictionary, "no session dictionary (no GUI session): none")
check(P.session([:]) == .offConsole, "a dictionary without kCGSSessionOnConsoleKey: off console")
check(P.session(["kCGSSessionOnConsoleKey": NSNumber(value: 0)]) == .offConsole, "kCGSSessionOnConsoleKey 0: off console")
check(P.session(["kCGSSessionOnConsoleKey": NSNumber(value: 1)]) == .unlocked, "on the console, no lock key: unlocked")
check(P.session(["kCGSSessionOnConsoleKey": NSNumber(value: 1), "CGSSessionScreenIsLocked": NSNumber(value: 1)]) == .screenLocked,
      "CGSSessionScreenIsLocked 1: screen locked")
check(P.session(["kCGSSessionOnConsoleKey": NSNumber(value: 1), "CGSSessionScreenIsLocked": NSNumber(value: 0)]) == .unlocked,
      "CGSSessionScreenIsLocked 0: unlocked")
check(P.session(["kCGSSessionOnConsoleKey": NSNumber(value: 1), "CGSSessionScreenIsLocked": "yes"]) == .screenLocked,
      "CGSSessionScreenIsLocked that is not a number: screen locked")
check(P.session(["kCGSSessionOnConsoleKey": "1"]) == .offConsole, "kCGSSessionOnConsoleKey that is not a number: off console")

// MARK: - The witnesses' reading (every combination)

let consoles: [P.Console] = [.notRead, .thisUser, .otherUser, .nobody, .unreadable]
let screens: [P.Screen] = [.notRead, .locked, .unlocked, .unreadable]
let sessions: [P.Session] = [.notRead, .unlocked, .screenLocked, .offConsole, .noDictionary, .unanswered]
/// The plan's rule, written again: off console when any console witness says so or the user is unknown;
/// else locked when any screen witness says so or one is unknown; the test hook's reading added.
func expectedReading(_ w: P.Witnesses) -> Reading {
    if w.test == .offConsole || w.console != .thisUser || w.consoleNote == .offConsole || w.session == .offConsole { return .offConsole }
    if w.test == .screenLocked || w.screen != .unlocked || w.screenNote == .screenLocked || w.session != .unlocked { return .screenLocked }
    return .unlocked
}
var combos = 0, wrong = 0, unlockedCombos = 0
var firstWrong: String?
for c in consoles { for s in screens { for d in sessions { for sn in [nil, P.Note.screenLocked] { for cn in [nil, P.Note.offConsole] {
    for t in [nil] + readings {
        var w = P.Witnesses()
        w.console = c; w.screen = s; w.session = d; w.screenNote = sn; w.consoleNote = cn; w.test = t
        combos += 1
        let got = P.reading(w)
        if got != expectedReading(w) { wrong += 1; if firstWrong == nil { firstWrong = "\(w) read \(got)" } }
        if got == .unlocked { unlockedCombos += 1 }
        // A session read is wanted exactly when every other witness says unlocked.
        var others = w; others.session = .unlocked
        if P.wantsSessionRead(w) != (P.reading(others) == .unlocked) { wrong += 1; if firstWrong == nil { firstWrong = "wantsSessionRead \(w)" } }
    }
} } } } }
check(wrong == 0 && combos == 5 * 4 * 6 * 2 * 2 * 4, "\(combos) witness combinations read as the rule says" + (firstWrong.map { ": \($0)" } ?? ""))
check(unlockedCombos == 2, "only every witness saying unlocked (and the test hook nothing or unlocked) reads unlocked: \(unlockedCombos) of \(combos)")
var w0 = P.Witnesses()
check(P.reading(w0) == .offConsole, "nothing read yet: off console (unknown counts as locked)")
w0.console = .thisUser; w0.screen = .unlocked; w0.session = .unlocked
check(P.reading(w0) == .unlocked, "every witness unlocked: unlocked")
var wl = w0; wl.screenNote = .screenLocked
check(P.reading(wl) == .screenLocked, "a lock notification with no unlock yet: screen locked")
var wu = w0; wu.session = .unanswered
check(P.reading(wu) == .screenLocked, "a session read that did not answer within its bound: locked")
var wn = w0; wn.screen = .unreadable
check(P.reading(wn) == .screenLocked, "the screen's state that cannot be read: locked")
var wf = w0; wf.console = .otherUser
check(P.reading(wf) == .offConsole, "another user (loginwindow) on the console: off console, whatever the screen says")
var wfs = w0; wfs.consoleNote = .offConsole
check(P.reading(wfs) == .offConsole, "a switch-away notification with no switch back: off console")
var wt = w0; wt.test = .screenLocked
check(P.reading(wt) == .screenLocked, "a test host's hook says locked: locked")
check(!P.wantsSessionRead(wl) && P.wantsSessionRead(wu) && P.wantsSessionRead(w0), "a session read only to confirm an unlock the others say")
var wStart = P.Witnesses(); wStart.console = .otherUser; wStart.screen = .locked
check(P.readsSession(P.Witnesses()) && P.readsSession(wStart) && !P.readsSession(wl) && P.readsSession(wu),
      "SessionLock reads the dictionary before it was ever read, whatever the others say; then only to confirm an unlock")

// SessionLock's look as it runs it: the console and the screen read, a session read started when
// `readsSession` says (answered at once here), then the reader's look. A host that starts while the Mac
// reads locked has its reading at its first look, and its unlock waits for the settle (found live: the
// reading had stayed unknown, so the device was told "another user" at a locked screen, and the unlock
// skipped the settle).
func sessionLockLook(_ r: inout P.Reader, console: P.Console, screen: P.Screen, answer: P.Session, at t: Double) -> [P.Change] {
    var changes: [P.Change] = []
    r.console(console); r.screen(screen)
    if let c = r.look(at: t) { changes.append(c) }
    if P.readsSession(r.witnesses) {
        r.session(answer, startedAt: t)
        if let c = r.look(at: t) { changes.append(c) }
    }
    return changes
}
let starts: [(P.Console, P.Screen, P.Session, Reading)] = [
    (.thisUser, .unlocked, .unlocked, .unlocked), (.thisUser, .locked, .screenLocked, .screenLocked),
    (.thisUser, .locked, .unlocked, .screenLocked), (.otherUser, .unlocked, .unlocked, .offConsole),
    (.otherUser, .unlocked, .offConsole, .offConsole), (.nobody, .unlocked, .noDictionary, .offConsole),
    (.thisUser, .unlocked, .unanswered, .screenLocked),
]
for (console, screen, answer, want) in starts {
    var r = P.Reader()
    let changes = sessionLockLook(&r, console: console, screen: screen, answer: answer, at: 0)
    check(r.established && r.gate == want && changes == [P.Change(from: nil, to: want)],
          "a host that starts with the console \(console), the screen \(screen), the dictionary \(answer): \(want) at its first look")
    guard want.locked else { continue }
    _ = sessionLockLook(&r, console: .thisUser, screen: .unlocked, answer: .unlocked, at: 10)
    let early = r.gate
    _ = sessionLockLook(&r, console: .thisUser, screen: .unlocked, answer: .unlocked, at: 12.1)
    check(early.locked && r.gate == .unlocked, "…and its unlock waits for the settle (\(early) at once, \(r.gate) 2.1 s later)")
}

// MARK: - The notifications

check(Set(P.noteNames.keys) == Set(P.distributedNames + P.workspaceNames) && P.noteNames.count == 6,
      "six notifications: loginwindow's four distributed ones and NSWorkspace's two")
check(P.noteNames["com.apple.screenIsLocked"] == .screenLocked && P.noteNames["com.apple.screenIsUnlocked"] == .screenUnlocked,
      "com.apple.screenIsLocked and screenIsUnlocked: the screen")
check(P.noteNames["com.apple.sessionDidMoveOffConsole"] == .offConsole && P.noteNames["com.apple.sessionDidMoveOnConsole"] == .onConsole,
      "com.apple.sessionDidMoveOffConsole and OnConsole: the console")
check(P.noteNames[NSWorkspace.sessionDidResignActiveNotification.rawValue] == .offConsole
      && P.noteNames[NSWorkspace.sessionDidBecomeActiveNotification.rawValue] == .onConsole,
      "NSWorkspace's session notifications, by AppKit's own names: resign is off console, become is on")
check(P.workspaceNames == [NSWorkspace.sessionDidResignActiveNotification.rawValue, NSWorkspace.sessionDidBecomeActiveNotification.rawValue],
      "the workspace names are AppKit's constants")
for short in ["screenIsLocked", "screenIsUnlocked", "sessionDidMoveOffConsole", "sessionDidMoveOnConsole", "sessionDidResignActive", "sessionDidBecomeActive"] {
    check(P.noteName(short).map { P.noteNames[$0] != nil } == true, "the short name \(short) names one SessionLock hears")
}
check(P.noteName("com.apple.screenIsLocked") == "com.apple.screenIsLocked" && P.noteName("screenIsDim") == nil && P.noteName("") == nil,
      "a full name as it is; an unknown one nothing")

/// A reader with every witness read unlocked at time 0 and its first look made (unlocked at once).
func unlockedReader() -> P.Reader {
    var r = P.Reader()
    r.console(.thisUser); r.screen(.unlocked); r.session(.unlocked, startedAt: 0)
    _ = r.look(at: 0)
    return r
}
for (name, note) in P.noteNames {
    var r = unlockedReader()
    r.note(note)
    let change = r.look(at: 0.001)
    switch note {
    case .screenLocked: check(change == P.Change(from: .unlocked, to: .screenLocked) && r.gate == .screenLocked, "\(name): locked at once, before any other witness")
    case .offConsole: check(change == P.Change(from: .unlocked, to: .offConsole) && r.gate == .offConsole, "\(name): off console at once")
    case .screenUnlocked, .onConsole: check(change == nil && r.gate == .unlocked, "\(name) alone changes nothing (never an unlock by itself)")
    }
}

// MARK: - The effective reading

var r = P.Reader()
check(!r.established && r.gate == .offConsole, "a new reader: no reading, the gate off console")
r.console(.thisUser); r.screen(.unlocked)
check(r.look(at: 0) == nil && !r.established, "before the session dictionary is read: still no reading")
r.session(.unlocked, startedAt: 0)
check(r.look(at: 0.001) == P.Change(from: nil, to: .unlocked) && r.gate == .unlocked, "the first reading with every witness read: taken as it is (unlocked at once)")
r.screen(.locked)
check(r.look(at: 5) == P.Change(from: .unlocked, to: .screenLocked) && r.gate == .screenLocked, "the screen locks: locked at once")
r.console(.otherUser)
check(r.look(at: 6) == P.Change(from: .screenLocked, to: .offConsole), "another user takes the console: off console at once")
r.console(.thisUser)
check(r.look(at: 7) == P.Change(from: .offConsole, to: .screenLocked), "back on the console with the screen locked: screen locked at once (a paired device may type)")
r.screen(.unlocked)
check(r.look(at: 8) == nil && r.gate == .screenLocked && r.unlockedSince == 8, "the screen unlocks: the settle starts, still locked")
check(r.look(at: 9.5) == nil && r.gate == .screenLocked, "1.5 s into the settle: still locked")
check(r.look(at: 10.1) == nil && r.gate == .screenLocked, "2.1 s, but no session read since the settle began: still locked")
r.session(.unlocked, startedAt: 10.2)
check(r.look(at: 10.2) == P.Change(from: .screenLocked, to: .unlocked) && r.gate == .unlocked && r.unlockedSince == nil,
      "2.2 s, a session read made since confirms it: unlocked")
check(P.Reader.settle == 2, "the settle is 2 s")
// Run 9 of PR #400: the raw unlock (`unlocking`), for the darkening alone: every witness unlocked while the reading is
// still a locked one, from the settle's start to its end; never while a witness says locked, never once unlocked.
do {
    var u = P.Reader()
    u.console(.thisUser); u.screen(.unlocked); u.session(.unlocked, startedAt: 0)
    _ = u.look(at: 0)
    check(!u.unlocking, "unlocked from the first reading: no raw unlock")
    u.screen(.locked); u.session(.screenLocked, startedAt: 1)
    _ = u.look(at: 1)
    check(!u.unlocking && u.gate == .screenLocked, "locked: none")
    u.screen(.unlocked)
    _ = u.look(at: 2)
    check(!u.unlocking, "the screen unlocked but the session dictionary still says locked from before: none")
    u.session(.unlocked, startedAt: 2.001)
    _ = u.look(at: 2.002)
    check(u.unlocking && u.gate == .screenLocked, "every witness unlocked, the settle under way: the raw unlock, the gate still locked")
    u.screen(.locked)
    _ = u.look(at: 3)
    check(!u.unlocking && u.gate == .screenLocked, "locked again before the settle ended: none")
    u.screen(.unlocked)
    _ = u.look(at: 4)
    check(u.unlocking, "unlocked again: the raw unlock again")
    u.session(.unlocked, startedAt: 6.1)
    _ = u.look(at: 6.1)
    check(!u.unlocking && u.gate == .unlocked, "the settle over: unlocked, no raw unlock any more")
}
do {
    let g = LockGate(.screenLocked)
    check(!g.unlocking, "a gate starts with no raw unlock")
    check(g.setUnlocking(true) && g.unlocking, "set: changed, and read")
    check(!g.setUnlocking(true) && g.unlocking, "set again: no change")
    check(g.setUnlocking(false) && !g.unlocking, "cleared: changed")
    _ = g.setUnlocking(true)
    check(g.reading == .screenLocked && g.withholds(.appList) && !LockGate(.unlocked).withholds(.appList),
          "and the devices' view never moves with it (the reading, what is withheld)")
}

// The flap: back on the console, unlocked for 1.2 s, then macOS's own lock (loginwindow, 2026-10-31).
var flap = P.Reader()
flap.console(.otherUser); flap.screen(.unlocked); flap.session(.unlocked, startedAt: 0)
_ = flap.look(at: 0)
check(flap.gate == .offConsole, "the flap: off console first")
flap.console(.thisUser); flap.note(.onConsole)
_ = flap.look(at: 44.052)
flap.session(.unlocked, startedAt: 44.06)
_ = flap.look(at: 44.06)
check(flap.gate == .offConsole && flap.unlockedSince == 44.052, "the flap: on the console with every witness unlocked, the settle runs, still locked")
flap.screen(.locked); flap.note(.screenLocked)
check(flap.look(at: 45.227) == P.Change(from: .offConsole, to: .screenLocked) && flap.unlockedSince == nil,
      "the flap: macOS locks 1.2 s later: screen locked, the windows never went out")
flap.screen(.unlocked); flap.note(.screenUnlocked)
_ = flap.look(at: 57.44)
flap.session(.unlocked, startedAt: 59.45)
check(flap.look(at: 59.45) == P.Change(from: .screenLocked, to: .unlocked), "the flap: the password typed, 2 s settle, unlocked")

// The clearing rules: a lost notification does not hold the Mac locked for good once a witness saw the change.
var lost = unlockedReader()
lost.note(.screenLocked); lost.screen(.locked)
_ = lost.look(at: 1)
lost.screen(.unlocked)                         // the unlock seen by notify(3), its notification lost
check(lost.witnesses.screenNote == nil, "a lock notification whose unlock was lost: cleared once notify(3) saw the unlock")
var lostC = unlockedReader()
lostC.note(.offConsole); lostC.console(.otherUser)
_ = lostC.look(at: 1)
lostC.console(.thisUser)                       // the switch back seen in the dynamic store, its notification lost
check(lostC.witnesses.consoleNote == nil, "a switch-away notification whose switch back was lost: cleared once the console's user is this one again")
var spurious = unlockedReader()
spurious.note(.screenLocked)                   // no witness ever moves (another app posting the name)
_ = spurious.look(at: 1)
spurious.screen(.unlocked); spurious.console(.thisUser)    // each look reads them again, unchanged
spurious.session(.unlocked, startedAt: 5)
check(spurious.look(at: 5) == nil && spurious.gate == .screenLocked && spurious.witnesses.screenNote == .screenLocked,
      "a lock notification no witness confirms keeps the Mac locked until its unlock (locked wins; a screen read unlocked all along clears nothing)")
spurious.note(.screenUnlocked)
_ = spurious.look(at: 6)
spurious.session(.unlocked, startedAt: 8.1)
check(spurious.look(at: 8.1) == P.Change(from: .screenLocked, to: .unlocked), "…and the unlock notification, with the settle, ends it")
var stillOther = unlockedReader()
stillOther.note(.offConsole)
_ = stillOther.look(at: 1)
stillOther.console(.thisUser)                  // this user throughout: no switch back seen
check(stillOther.witnesses.consoleNote == .offConsole && stillOther.gate == .offConsole,
      "a switch-away notification is not cleared by a console that never changed")

// Random witness sequences against the settle's invariants.
struct RNG { var x: UInt64; mutating func next() -> UInt64 { x ^= x << 13; x ^= x >> 7; x ^= x << 17; return x }
             mutating func int(_ n: Int) -> Int { Int(next() % UInt64(n)) } }
var rng = RNG(x: 0x5157_4C4F_434B_ED11)
var readerRuns = 0, readerBroken = 0, unlocks = 0, locks = 0
var readerFirst: String?
for _ in 0..<4_000 {
    var rd = P.Reader()
    var t = 0.0
    var rawUnlockedSince: Double?        // the model's own: since when every witness has said unlocked
    var lastSessionStart = -1.0
    var log: [String] = []
    var broken: String?
    for _ in 0..<(10 + rng.int(60)) {
        t += [0.001, 0.05, 0.3, 0.9, 1.0, 1.7, 2.0, 2.5][rng.int(8)]
        // Unlocked witnesses more often than not, so the settle is reached as often as a lock.
        switch rng.int(9) {
        case 0: let c = rng.int(3) > 0 ? P.Console.thisUser : consoles[1 + rng.int(4)]; rd.console(c); log.append("console \(c)")
        case 1: let s = rng.int(3) > 0 ? P.Screen.unlocked : screens[1 + rng.int(3)]; rd.screen(s); log.append("screen \(s)")
        case 2:
            let s = rng.int(3) > 0 ? P.Session.unlocked : sessions[1 + rng.int(5)]
            rd.session(s, startedAt: t); if s != .unanswered { lastSessionStart = t }; log.append("session \(s)")
        case 3:
            let n = rng.int(2) == 0 ? [P.Note.screenUnlocked, .onConsole][rng.int(2)] : [P.Note.screenLocked, .offConsole][rng.int(2)]
            rd.note(n); log.append("note \(n)")
        case 4: rd.test(rng.int(4) == 0 ? readings[rng.int(3)] : nil); log.append("test")
        default: log.append("look")
        }
        let wasGate = rd.gate, wasEstablished = rd.established
        let change = rd.look(at: t)
        let raw = P.reading(rd.witnesses)
        rawUnlockedSince = raw == .unlocked ? (rawUnlockedSince ?? t) : nil
        if raw.locked, rd.established, rd.gate != raw { broken = "the witnesses say \(raw) and the gate reads \(rd.gate)" }
        if rd.gate == .unlocked, raw.locked { broken = "unlocked while a witness says \(raw)" }
        if change?.to == .unlocked, change?.from != nil {
            unlocks += 1
            guard let since = rawUnlockedSince, t - since >= P.Reader.settle - 1e-9, lastSessionStart >= since else {
                broken = "unlocked without 2 s of every witness unlocked and a session read since (since \(rawUnlockedSince ?? -1), read \(lastSessionStart), now \(t))"
                break
            }
        }
        if change?.to.locked == true { locks += 1 }
        if wasEstablished, !rd.established { broken = "the reading was lost" }
        if wasEstablished, change == nil, rd.gate != wasGate { broken = "the gate moved without a change" }
        if broken != nil { break }
    }
    readerRuns += 1
    if let broken { readerBroken += 1; if readerFirst == nil { readerFirst = broken + " after " + log.joined(separator: ", ") } }
}
check(readerBroken == 0, "\(readerRuns) random witness sequences: locked at once, never unlocked while a witness says locked, an unlock only after the settle"
      + (readerFirst.map { ": \($0)" } ?? ""))
check(unlocks > 300 && locks > 1_000, "the random sequences reach what they test: \(unlocks) unlocks after a lock, \(locks) locks")

// MARK: - When SessionLock reads

check(P.pollInterval == 1, "once a second while a device is connected")
check(!P.polls(devices: 0) && P.polls(devices: 1) && P.polls(devices: 3), "no poll with no device connected")
check(P.sessionBound == 0.5, "a session read counts as unanswered after 0.5 s")

// MARK: - What each reading allows

let open = P.allowed(.unlocked), screen = P.allowed(.screenLocked), off = P.allowed(.offConsole)
check(open == P.Allowed(display: true, windows: true, appsAndIcons: true, launches: true, sound: true, clipboard: true, pointer: true,
                         gestures: true, virtualDisplay: true, input: .everyone, wakeOnConnect: true, wakeOnActivity: true),
      "unlocked: everything")
check(P.lockScreenStreams, "a locked screen's display streams: the device sees the lock screen itself (Noah, 2026-10-31)")
check(screen == P.Allowed(display: true, windows: false, appsAndIcons: false, launches: false, sound: false, clipboard: false, pointer: false,
                           gestures: false, virtualDisplay: false, input: .paired, wakeOnConnect: true, wakeOnActivity: true),
      "screen locked: nothing of the Mac, a paired device's input alone, which may wake the display")
check(off == P.Allowed(display: false, windows: false, appsAndIcons: false, launches: false, sound: false, clipboard: false, pointer: false,
                        gestures: false, virtualDisplay: false, input: .nobody, wakeOnConnect: false, wakeOnActivity: false),
      "off console: nothing at all, no input from anyone, no display activity")
for rd in readings { for paired in [false, true] {
    let want = rd == .unlocked || (rd == .screenLocked && paired)
    check(P.takesInput(rd, paired: paired) == want, "takesInput(\(rd), paired: \(paired)) is \(want)")
} }
// The one display Sill makes while locked (PR #200, #298, written down 2026-11-18): Sill's own Desktop display for a Mac
// with no working screen, at a locked screen too; never off console, the off-console view included. The stage's (a
// picked window's, `virtualDisplay`) stays off while locked.
check(P.makesDesktopDisplay(.unlocked) && P.makesDesktopDisplay(.screenLocked) && !P.makesDesktopDisplay(.offConsole),
      "Sill's Desktop display: unlocked and at a locked screen, never off console")
check(!screen.virtualDisplay && P.makesDesktopDisplay(.screenLocked),
      "at a locked screen: no stage display, Sill's Desktop display the written exception")
check(!P.allowed(.offConsole, offConsoleView: true).virtualDisplay && !P.makesDesktopDisplay(.offConsole),
      "the off-console view: neither display")

// MARK: - The server's gate

let gateKinds: [StreamMessageKind] = [.parameterSets, .frame, .windowList, .thumbnail, .appIcon, .appList, .pong, .tick, .cursorShape,
                                      .cursorKind, .textFocus, .hostSettings, .macInfo, .goodbye, .macMenu, .macPointer, .clipboard, .audio, .fileChunk, .fileTransfer, .camera, .appDates, .macKey]
let pictures: [P.Picture?] = [nil, .placeholder, .display, .window]
for rd in readings { for kind in gateKinds { for picture in pictures {
    let got = P.withheld(kind, picture: picture, reading: rd)
    let want: Bool
    if !rd.locked { want = false } else {
        switch kind {
        // A window's frames always; the display's where the rule does not let it stream (a locked screen does, off console never).
        case .frame, .parameterSets: want = (picture ?? .window) == .window || (picture == .display && !P.allowed(rd).display)
        case .thumbnail, .appIcon, .appList, .audio, .clipboard, .cursorShape, .cursorKind, .macPointer, .textFocus, .fileChunk, .fileTransfer: want = true
        case .camera: want = true   // a device's camera is refused at any lock: no demand goes either
        case .appDates: want = true  // what runs here and when, as the app list
        // The keys the Mac does itself: the answer that says it is locked goes (MacKeyHub sends no other then).
        case .macKey: want = false
        default: want = false
        }
    }
    check(got == want, "\(rd): kind \(kind.rawValue) (\(picture.map { "\($0)" } ?? "no picture")) \(want ? "withheld" : "sent")")
} } }
let gate = LockGate()
check(gate.reading == .unlocked && gate.established && !gate.withholds(.frame), "a server's own gate never locks (the harnesses)")
let session = LockGate(.offConsole, established: false)
check(session.reading == .offConsole && !session.established && session.withholds(.frame, picture: .display)
      && !session.withholds(.frame, picture: .placeholder), "SessionLock's gate before its first reading: off console, the display withheld")
session.set(.unlocked)
check(session.reading == .unlocked && session.established && !session.withholds(.thumbnail), "set: the reading, established")
session.set(.screenLocked)
check(session.locked && session.withholds(.thumbnail) && session.withholds(.macPointer) && !session.withholds(.windowList), "set locked: withheld at once")

// MARK: - A device's requests

let everyRequest: [(R, String)] = [
    (.pick(.window(7)), "a window picked"), (.pick(.desktop), "the Desktop picked"), (.pick(.none), "nothing picked"),
    (.launch, "an app launched"), (.windowCommand, "a window's buttons"), (.menuSubscription, "the menus' subscription"),
    (.menuRequest, "a menu fetched or chosen"), (.gesture, "a gesture"), (.clipboardSet, "a device's clipboard text or image"),
    (.clipboardSubscription, "the clipboard's subscription or stop"), (.input(letsGo: false), "input"),
    (.input(letsGo: true), "the up of what the device holds down"), (.other, "settings, the viewport, a keyframe, Pair This iPad…"),
    (.nextDisplay, "the Desktop's next display (kind 47)"), (.microphone, "a device's microphone (kind 48)"),
    (.camera, "the device's camera (kind 46)"), (.macKey, "a key the Mac does itself (kind 67)"),
    (.files(cancels: false), "a device's files (kinds 34 and 49)"), (.files(cancels: true), "a transfer's cancel"),
]
func expectedDecision(_ r: R, _ rd: Reading, paired: Bool) -> P.Decision {
    guard rd.locked else { return .take }
    switch r {
    case .pick(.window): return .refuse(.pick)
    case .pick: return .take
    case .nextDisplay: return .refuse(.pick)
    case .launch: return .refuse(.launch)
    case .windowCommand: return .refuse(.windowCommand)
    case .menuSubscription, .clipboardSubscription, .other: return .take
    case .menuRequest: return .refuse(.menus)
    case .gesture: return .refuse(.gesture)
    case .clipboardSet: return .refuse(.clipboard)
    case .files(let cancels): return cancels ? .take : .refuse(.files)
    case .microphone: return .refuse(.microphone)
    case .macKey: return .refuse(.macKey)   // a paired device's too: it acts on what the lock hides
    case .camera: return .refuse(.camera)   // a paired device's too, at a locked screen as off console
    case .input(let letsGo):
        let types = rd == .screenLocked && paired
        return types ? .take : (letsGo ? .letGo : .refuse(.input))
    }
}
for (q, what) in everyRequest { for rd in readings { for paired in [false, true] {
    let got = P.decide(q, reading: rd, paired: paired), want = expectedDecision(q, rd, paired: paired)
    check(got == want, "\(rd), \(what) from a\(paired ? " paired" : "n unpaired") session: \(want) (got \(got))")
} } }
check(P.decide(.input(letsGo: false), reading: .offConsole, paired: true) == .refuse(.input),
      "off console a paired session's input is dropped too (nothing typed here reaches another session's login window)")
check(P.decide(.input(letsGo: true), reading: .offConsole, paired: true) == .letGo, "off console the up of a key or button held down still goes")
check(P.decide(.input(letsGo: false), reading: .screenLocked, paired: true) == .take, "at a locked screen a paired session types (the owner's password)")
check(P.Refusal.allCases.map(\.rawValue) == ["pick", "launch", "windowCommand", "menus", "gesture", "clipboard", "input", "files", "microphone", "camera", "macKey"],
      "eleven refusal kinds, each its own summary line")
check(P.decide(.camera, reading: .screenLocked, paired: true) == .refuse(.camera) && P.decide(.camera, reading: .unlocked, paired: false) == .take,
      "the camera: refused at a locked screen even from a paired device; unlocked, the lock takes it (CameraHostPolicy judges pairing)")
// A device's kind 32 as the lock weighs it (#300's D2: an image has no text, so it counted as a subscription,
// taken at any reading, and one sent while the Mac read locked landed on its clipboard after the unlock).
func kind32(_ json: String) -> Clipboard? { Wire.decode(Clipboard.self, from: Data(json.utf8)) }
check(P.clipboardRequest(kind32(#"{"text":"pasted"}"#)) == .clipboardSet, "a device's text: a set")
check(P.clipboardRequest(kind32(#"{"image":"iVBORw0KGgo="}"#)) == .clipboardSet, "a device's image: a set (the defect's case)")
check(P.clipboardRequest(kind32(#"{"text":"t","image":"iVBORw0KGgo="}"#)) == .clipboardSet, "both: a set")
check(P.clipboardRequest(kind32("{}")) == .clipboardSubscription && P.clipboardRequest(kind32(#"{"accepts":2}"#)) == .clipboardSubscription,
      "{} and {\"accepts\":2}: subscriptions, taken at any reading")
check(P.clipboardRequest(kind32(#"{"text":""}"#)) == .clipboardSubscription, "empty text sets nothing: a subscription, as HostClipboard takes it")
check(P.clipboardRequest(kind32(#"{"stop":true}"#)) == .clipboardSubscription
      && P.clipboardRequest(kind32(#"{"stop":true,"text":"t"}"#)) == .clipboardSubscription
      && P.clipboardRequest(kind32(#"{"stop":true,"image":"iVBORw0KGgo="}"#)) == .clipboardSubscription,
      "a stop wins over anything with it: taken, so a device's switch going off is heard at a locked Mac too")
check(P.clipboardRequest(nil) == .clipboardSubscription, "what does not decode: taken, and HostClipboard ignores it")
for rd in readings {
    let image = P.decide(P.clipboardRequest(kind32(#"{"image":"iVBORw0KGgo="}"#)), reading: rd, paired: true)
    check(image == (rd.locked ? .refuse(.clipboard) : .take), "\(rd): a device's image \(rd.locked ? "refused" : "taken"), even from a paired session (got \(image))")
}
for arrived in readings { for now in readings {
    let took = P.decide(P.clipboardRequest(kind32(#"{"image":"iVBORw0KGgo="}"#)), arrived: arrived, now: now, paired: true) == .take
    check(took == (arrived == .unlocked && now == .unlocked),
          "an image that arrived \(arrived) and is handled \(now): written only if unlocked both times (the defect: it came locked, was handled after the unlock)")
} }
// Files (docs/files-plan.md §11): the gate lets a refusal or a cancel go, nothing else of kind 49.
check(P.passesLocked(.cancel(transfer: 1, reason: .locked)) && P.passesLocked(.refused(transfer: 1, reason: .locked))
      && P.passesLocked(FileTransfer(op: "answer", transfer: 1)), "a cancel and a refusal pass the gate")
check(!P.passesLocked(.accepted(transfer: 1)) && !P.passesLocked(.ack(transfer: 1, file: 1, offset: 1))
      && !P.passesLocked(.done(transfer: 1, kept: ["a"], place: "p")) && !P.passesLocked(.offer(transfer: 1, files: []))
      && !P.passesLocked(.end(transfer: 1, file: 1, sha256: "x")) && !P.passesLocked(.pick(transfer: 1))
      && !P.passesLocked(FileTransfer(op: "resume", transfer: 1)), "nothing else of kind 49 does")
// The Sill Folder (docs/files-sync-plan.md): its refusal of a listing passes (the device hears the lock), nothing else.
check(P.passesLocked(.syncRefused(.locked)), "a refused listing passes the gate")
check(!P.passesLocked(.syncPlan(steps: [SyncStep(.remove, "a", sha256: "x")], skipped: 0)) && !P.passesLocked(.syncPlan(steps: [], skipped: 0))
      && !P.passesLocked(.syncAsk) && !P.passesLocked(.syncOffer(transfer: 1, files: [])) && !P.passesLocked(.syncList(folder: "f", entries: [], skipped: 0)),
      "a plan, an ask, a sync offer or a listing never does")
check(P.decide(.microphone, reading: .screenLocked, paired: true) == .refuse(.microphone)
      && P.decide(.microphone, arrived: .screenLocked, now: .unlocked, paired: true) == .refuse(.microphone)
      && P.decide(.microphone, arrived: .unlocked, now: .unlocked, paired: false) == .take,
      "a device's microphone: refused at any lock, a paired one's too, and judged at its arrival; taken unlocked")
// Judged at the more restrictive of the reading at arrival and now: what came while locked never acts after.
for arrived in readings { for now in readings {
    let rd = P.restrictive(arrived, now)
    check((P.decide(.pick(.window(3)), reading: rd, paired: true) == .take) == (arrived == .unlocked && now == .unlocked),
          "a window pick that arrived \(arrived) and is handled \(now): taken only if unlocked both times")
} }

// MARK: - The window list

let windows = [WindowInfo(id: 11, title: "Budget.numbers", appName: "Numbers", bundleID: "com.apple.iWork.Numbers", width: 1200, height: 800),
               WindowInfo(id: 12, title: "Inbox", appName: "Mail", bundleID: "com.apple.mail", width: 1000, height: 700)]
var full = WindowList(macName: "Noah’s MacBook Pro", windows: windows, active: .window(11), launchID: "L1", hostVersion: "0.6.0",
                      protocol: 1, gestures: 1, clipboard: 1)
full.keyRepeat = 1
full.recordings = 1
full.inputSource = 1             // issue #482: this Mac's input source follows a device's keyboard, and its Caps Lock switches it
full.capsLockSwitches = true
full.combinations = 1            // this Mac takes a combination by its key's character
full.specialKeys = 1             // issue #297: this Mac takes the function row as its icons say
full.keyLegends = KeyLegends(bare: ["q"], shifted: ["Q"])       // issue #403: what its layout types
full.desktopDisplays = 2
full.desktopDisplay = 1
full.desktopDisplayNames = ["Built-in Retina Display", "DELL U2723QE"]
full.desktopVirtual = 2          // phase 2b: the second stop the Virtual Desktop
full.desktopReturns = true       // an app in the Mac's full screen, which the Desktop button goes back from
full.camera = 1
full.files = 1
full.sync = 1
full.gamepads = 1
full.nativeTouch = 2
full.appDates = 1
full.macKeys = ["shortcut", "fill"]
full.microphone = 1
let unlockedList = P.list(full, reading: .unlocked)
check(sortedJSON(unlockedList) == sortedJSON(full) && Wire.encode(unlockedList).count == Wire.encode(full).count,
      "unlocked: the list as it is, byte for byte: \(sortedJSON(unlockedList))")
check(!json(unlockedList).contains("locked") && !json(unlockedList).contains("offConsole"), "unlocked: no `locked`, no `offConsole`")
for rd in [Reading.screenLocked, .offConsole] {
    let l = P.list(full, reading: rd)
    check(l.inputSource == nil && l.capsLockSwitches == nil && !json(l).contains("inputSource") && !json(l).contains("capsLock"),
          "\(rd): no switch of the input source (the login window has its own), and a device's Caps Lock types a password's capitals")
    check(l.keyLegends == nil && !json(l).contains("keyLegends"), "\(rd): not what this Mac's keyboard layout types")
    check(l.combinations == nil && !json(l).contains("combinations"), "\(rd): no combination by its character (a device sends its keys, as at the login window before)")
    check(l.specialKeys == nil && !json(l).contains("specialKeys"), "\(rd): no brightness, Spotlight or media keys (a device's function row sends the plain F keys)")
    check(l.windows.isEmpty && l.clipboard == nil && !json(l).contains("clipboard"), "\(rd): no windows, no clipboard")
    check(l.camera == nil && !json(l).contains("camera"), "\(rd): no camera (a device sends no kind 46, and its camera stops)")
    check(l.files == nil && !json(l).contains(#""files""#), "\(rd): no files (a device offers none)")
    check(l.sync == nil && !json(l).contains(#""sync""#), "\(rd): no sync (a device lists nothing)")
    check(rd == .screenLocked ? l.nativeTouch == 2 : l.nativeTouch == nil && !json(l).contains("nativeTouch"), "\(rd): nativeTouch at the lock screen alone (a paired device's fingers land there; off console they go as Direct Touch's)")
    check(l.gamepads == nil && !json(l).contains("gamepads"), "\(rd): no gamepads (a device sends no controller)")
    check(l.appDates == nil && !json(l).contains("appDates"), "\(rd): no appDates (a device asks for none)")
    check(l.macKeys == nil && !json(l).contains("macKeys"), "\(rd): no macKeys (a device offers none and asks for none)")
    check(l.microphone == nil && !json(l).contains("microphone"), "\(rd): no microphone (a device sends no kind 48, and stops recording)")
    check(l.desktopDisplays == nil && l.desktopDisplay == nil && l.desktopDisplayNames == nil && !json(l).contains("desktopDisplay")
          && !json(l).contains("DELL"), "\(rd): no displays or their names either (one stop: a device sends no kind 47, and learns nothing of the Mac's screens)")
    check(l.desktopVirtual == nil && !json(l).contains("desktopVirtual"), "\(rd): no Virtual Desktop's stop either (phase 2b)")
    check(l.desktopReturns == nil && !json(l).contains("desktopReturns"), "\(rd): nor anything to go back from")
    check(l.locked == true && json(l).contains(#""locked":true"#), "\(rd): `locked` true")
    check(rd == .offConsole ? (l.offConsole == true && json(l).contains(#""offConsole":true"#)) : (l.offConsole == nil && !json(l).contains("offConsole")),
          "\(rd): `offConsole` \(rd == .offConsole ? "true" : "left out")")
    check(l.macName == full.macName && l.active == full.active && l.launchID == "L1" && l.hostVersion == "0.6.0" && l.protocol == 1
          && l.gestures == 1 && l.keyRepeat == 1, "\(rd): the rest of the list as it is")
    // A recording on the device goes on through a lock (it records the lock screen, or the placeholder): the Mac
    // still says it shows one (#284, RecordingNotice).
    check(l.recordings == 1 && json(l).contains(#""recordings":1"#), "\(rd): `recordings` kept")
    check(!json(l).contains("Budget") && !json(l).contains("Inbox") && !json(l).contains("com.apple.mail"), "\(rd): no window's title, app or bundle in the bytes")
    let back = Wire.decode(WindowList.self, from: Wire.encode(l))
    check(back?.locked == true && back?.offConsole == l.offConsole && back?.windows.isEmpty == true, "\(rd): the list round-trips")
}
let before = #"{"macName":"Mac mini","windows":[],"active":{"desktop":{}},"launchID":"L","hostVersion":"0.5.1","protocol":1,"gestures":1,"clipboard":1}"#
check(Wire.decode(WindowList.self, from: Data(before.utf8)).map { $0.locked == nil && $0.offConsole == nil && $0.clipboard == 1 } == true,
      "an older host's list (Sill for Mac 0.5.1's keys) decodes, locked and offConsole nil")
struct OlderReader: Decodable { var macName: String; var windows: [WindowInfo]; var active: StreamSource; var clipboard: Int?; var keyRepeat: Int? }
check(Wire.decode(OlderReader.self, from: Wire.encode(P.list(full, reading: .offConsole))).map { $0.windows.isEmpty && $0.clipboard == nil } == true,
      "an older device reads a locked list (it skips both keys) and sees no windows")

// The Unlock a device offers (Noah, 2026-12-26: "the Touch ID button will come up ... no password field showed up"): on a
// locked list only when a witness says the screen is locked, never when macOS merely did not answer, nor in the settle.
var unlockable = full
unlockable.unlockTyping = 2
check(sortedJSON(P.list(unlockable, reading: .unlocked, lockSeen: false)) == sortedJSON(unlockable), "unlocked: the list as it is, its unlockTyping too (Settings' row reads it)")
check(P.list(unlockable, reading: .screenLocked, lockSeen: true).unlockTyping == 2 && P.list(unlockable, reading: .screenLocked).unlockTyping == 2,
      "a lock a witness says: Unlock offered")
var unseen = P.list(unlockable, reading: .screenLocked, lockSeen: false)
check(unseen.unlockTyping == nil && !json(unseen).contains("unlockTyping"), "a lock nothing says: no Unlock (unlockTyping left out)")
unseen.unlockTyping = 2
check(sortedJSON(unseen) == sortedJSON(P.list(unlockable, reading: .screenLocked)), "a lock nothing says: every other word of the list a lock's, nothing more let out")
check(P.list(unlockable, reading: .offConsole, lockSeen: false).unlockTyping == 2, "off console: as it was (a device offers nothing there)")
// Every combination of the witnesses: seen only at a locked screen, and at every one but the unanswered read alone; an
// unanswered read stays a lock in all that is withheld and refused.
for c in consoles { for s in screens { for d in sessions { for n in [nil, P.Note.screenLocked] { for t in [nil, .unlocked, .screenLocked, .offConsole] as [Reading?] {
    var w = P.Witnesses()
    w.console = c; w.screen = s; w.session = d; w.screenNote = n; w.test = t
    let alone = c == .thisUser && s == .unlocked && d == .unanswered && n == nil && (t == nil || t == .unlocked)
    check(P.lockSeen(w) == (P.reading(w) == .screenLocked && !alone), "lockSeen: console \(c) screen \(s) session \(d) note \(n != nil) test \(String(describing: t))")
    if alone { check(P.reading(w) == .screenLocked, "an unanswered read alone is still a lock") }
} } } } }
do {    // The spell as Noah's log has it nine times: unlocked; no answer in 0.5 s; the answer; the settle; unlocked.
    var r = P.Reader()
    r.console(.thisUser); r.screen(.unlocked); r.session(.unlocked, startedAt: 0)
    _ = r.look(at: 0)
    r.session(.unanswered, startedAt: 1)
    check(r.look(at: 1.5) == P.Change(from: .unlocked, to: .screenLocked) && !P.lockSeen(r.witnesses), "no answer: locked at once, and no Unlock")
    r.session(.unlocked, startedAt: 1)
    check(r.look(at: 3) == nil && r.gate == .screenLocked && !P.lockSeen(r.witnesses), "the answer: still locked for the settle, and no Unlock")
    r.session(.unlocked, startedAt: 5)
    check(r.look(at: 5.1) == P.Change(from: .screenLocked, to: .unlocked), "then unlocked")
    // A real lock begun while macOS does not answer: Unlock the moment a witness says so, with no change of the reading.
    r.session(.unanswered, startedAt: 6); _ = r.look(at: 6.5)
    r.screen(.locked)
    check(r.look(at: 7) == nil && r.gate == .screenLocked && P.lockSeen(r.witnesses), "then a real lock: the reading as it was, Unlock offered")
    r.screen(.unlocked); r.session(.screenLocked, startedAt: 8); _ = r.look(at: 8)
    check(P.lockSeen(r.witnesses), "the session dictionary alone saying locked is a witness")
}
do {
    let g = LockGate(.unlocked)
    check(g.lockSeen && g.setLockSeen(false) && !g.setLockSeen(false) && !g.lockSeen, "the gate: lockSeen, and whether it changed")
    g.set(.screenLocked)
    check(g.locked && g.withholds(.thumbnail) && g.allowed == P.allowed(.screenLocked), "the gate: a lock nothing says withholds as any does")
}

// MARK: - The placeholder

check(P.placeholderSize(display: nil) == (1280, 800), "no display (a test host): 1280×800")
check(P.placeholderSize(display: (1512, 982)) == (1512, 982), "the display's own size in points")
check(P.placeholderSize(display: (1513, 983)) == (1512, 982), "even sides")
check(P.placeholderSize(display: (10, 20)) == (64, 64) && P.placeholderSize(display: (0, 900)) == (1280, 800), "at least 64 a side; a zero display none")

// MARK: - Reconciling coalesced changes

for rd in readings { for streams in [P.Streams.nothing, .placeholder, .display, .window] { for listed in [false, true] {
    let want: Bool
    switch (rd.locked, streams) {
    case (true, .window): want = true
    case (true, .display): want = !P.lockScreenStreams || rd == .offConsole
    case (true, _): want = false
    case (false, .placeholder): want = true
    case (false, _): want = listed
    }
    check(P.reconciles(rd, streams: streams, lockedListSent: listed) == want,
          "\(rd), \(streams) streaming\(listed ? ", a locked list sent last" : ""): \(want ? "acted on" : "nothing to put right")")
} } }

// An unlock asks for the picture before the sound (#706).
for now in readings { for was in [nil] + readings.map(Optional.some) {
    let want = now == .unlocked && (was == .screenLocked || was == .offConsole)
    check(P.pictureFirst(now, was: was) == want,
          "\(was.map { "\($0)" } ?? "nothing") to \(now): the sound \(want ? "waits for the picture" : "is not held back")")
} }

// MARK: - The window that comes back

var s = P.Restore()
check(s.comesBack == nil, "a new Restore: nothing to come back")
check(s.select(.window(3), active: .desktop, pick: true, reading: .unlocked) == .proceed, "unlocked: a window picked proceeds")
check(s.select(.desktop, active: .window(3), pick: false, reading: .unlocked) == .proceed && s.select(.none, active: .desktop, pick: false, reading: .unlocked) == .proceed,
      "unlocked: the Desktop and nothing proceed")
s.lockBegan(active: .window(5))
check(s.comesBack == 5, "the lock began with a window streaming: it is what comes back")
s = P.Restore(); s.lockBegan(active: .desktop)
check(s.comesBack == nil, "the lock began with the Desktop: no window comes back")
for rd in [Reading.screenLocked, .offConsole] {
    var t = P.Restore()
    check(t.select(.window(5), active: .window(5), pick: false, reading: rd) == .desktop && t.comesBack == 5,
          "\(rd): a restart of the window that streams becomes the Desktop (the placeholder), and comes back")
    check(t.select(.window(6), active: .desktop, pick: false, reading: rd) == .stay && t.comesBack == 6, "\(rd), the Desktop streaming: a window asked for changes nothing but what comes back")
    check(t.select(.window(8), active: .none, pick: true, reading: rd) == .desktop && t.comesBack == 8, "\(rd), nothing streaming: a window asked for starts the Desktop")
    check(t.select(.desktop, active: .desktop, pick: true, reading: rd) == .proceed && t.comesBack == 8, "\(rd): the Desktop picked proceeds (the placeholder) and keeps what comes back")
    check(t.select(.none, active: .desktop, pick: false, reading: rd) == .proceed && t.comesBack == 8, "\(rd): nothing proceeds (the last device left)")
}
var u = P.Restore(); _ = u.select(.window(8), active: .none, pick: false, reading: .screenLocked)
var v = u
check(v.afterUnlock(listed: [8, 9], active: .desktop, placeholder: true, devices: 1, reading: .unlocked) == .window(8) && v.comesBack == nil,
      "after the unlock: the window comes back in place of the placeholder, once")
check(v.afterUnlock(listed: [8, 9], active: .desktop, placeholder: true, devices: 1, reading: .unlocked) == .desktop,
      "…and a second time the Desktop (no window remembered)")
v = u
check(v.afterUnlock(listed: [9], active: .desktop, placeholder: true, devices: 1, reading: .unlocked) == .desktop && v.comesBack == nil,
      "after the unlock: a window no longer listed gives the Desktop in place of the placeholder")
v = u
check(v.afterUnlock(listed: [8], active: .window(9), placeholder: false, devices: 1, reading: .unlocked) == nil && v.comesBack == nil,
      "after the unlock: something else picked since (no placeholder): nothing")
v = u
check(v.afterUnlock(listed: [8], active: .desktop, placeholder: false, devices: 1, reading: .unlocked) == .window(8) && v.comesBack == nil,
      "after the unlock with the lock screen streaming (no placeholder): the remembered window comes back")
v = u
check(v.afterUnlock(listed: [7], active: .desktop, placeholder: false, devices: 1, reading: .unlocked) == nil && v.comesBack == nil,
      "…and gone from the list, the display streams on: nothing")
v = u
check(v.afterUnlock(listed: [8], active: .desktop, placeholder: true, devices: 0, reading: .unlocked) == nil && v.comesBack == nil,
      "no device connected: nothing")
v = u
check(v.afterUnlock(listed: [8], active: .desktop, placeholder: true, devices: 1, reading: .screenLocked) == nil && v.comesBack == 8,
      "locked again before the unlock's look: nothing, and the window is kept")
check(v.afterUnlock(listed: [8], active: .desktop, placeholder: true, devices: 1, reading: .unlocked) == .window(8), "…and it comes back at the next unlock")
v = u
check(v.select(.window(9), active: .desktop, pick: true, reading: .unlocked) == .proceed && v.comesBack == nil, "unlocked: a pick forgets what would have come back")
v = u
check(v.select(.desktop, active: .desktop, pick: false, reading: .unlocked) == .proceed && v.comesBack == 8, "unlocked: a restart keeps what comes back")
v = u
v.devicesLeft()
check(v.comesBack == nil, "the last device left: nothing comes back")

// MARK: - The TEST ONLY hooks

check(P.fileReading("1") == .screenLocked && P.fileReading("1\n") == .screenLocked && P.fileReading(" 1 \n") == .screenLocked, "the file: 1 is the screen locked")
check(P.fileReading("2") == .offConsole && P.fileReading("2\n") == .offConsole, "the file: 2 is off console")
check(P.fileReading("0") == nil && P.fileReading("") == nil && P.fileReading(nil) == nil && P.fileReading("yes") == nil
      && P.fileReading("11") == nil && P.fileReading("3") == nil && P.fileReading("12") == nil, "the file: anything else says nothing")
check(P.testNotifyName("me.saffer.sill.test.lock.1") == "me.saffer.sill.test.lock.1", "a test notify name under the prefix")
check(P.testNotifyName("com.apple.sessionagent.screenIsLocked") == nil && P.testNotifyName("me.saffer.sill.test.") == nil
      && P.testNotifyName(nil) == nil && P.testNotifyName("me.saffer.sill.test." + String(repeating: "x", count: 120)) == nil,
      "never a system name, an empty one or a long one")
let notes = P.testNotes("3 screenIsLocked; 8.5 com.apple.screenIsUnlocked;10 sessionDidResignActive")
check(notes?.count == 3 && notes?[0].at == 3 && notes?[0].name == "com.apple.screenIsLocked" && notes?[1].at == 8.5
      && notes?[2].name == "NSWorkspaceSessionDidResignActiveNotification", "SILL_TEST_LOCK_NOTE: times and names")
check(P.testNotes("3") == nil && P.testNotes("x screenIsLocked") == nil && P.testNotes("3 screenIsDim") == nil && P.testNotes("-1 screenIsLocked") == nil
      && P.testNotes("") == nil && P.testNotes(nil) == nil, "a part that does not parse: none")

check(P.fileUnanswered("3") && P.fileUnanswered(" 3\n") && !P.fileUnanswered("1") && !P.fileUnanswered("0") && !P.fileUnanswered("33") && !P.fileUnanswered(nil),
      "the file: 3 is a session dictionary that does not answer")

// MARK: - The lines

check(P.line(P.Change(from: nil, to: .unlocked)) == nil, "a host that starts unlocked says nothing new")
check(P.line(P.Change(from: nil, to: .screenLocked)) == P.line(P.Change(from: .unlocked, to: .screenLocked)), "one that starts locked says so")
check(P.line(P.Change(from: .unlocked, to: .screenLocked)) == "Locked: this Mac's screen is locked; devices see none of it until it is unlocked, and only a paired device types at it.",
      "the lock's line")
check(P.line(P.Change(from: .screenLocked, to: .offConsole)) == "Locked: another user, or the login window, is on this Mac's screen; devices see none of this session, and nothing they send is posted, until it is back.",
      "off console's line")
check(P.line(P.Change(from: .offConsole, to: .unlocked)) == P.unlockedLine
      && P.unlockedLine == "Unlocked: this Mac's screen is unlocked; devices see its windows again.", "the unlock's line")
// A lock that only means macOS did not answer (#380: twice, 1.1 and 1.3 s after Sill removed a display): said so, and still a
// lock; any witness that says locked, or off console, has the line it always had.
var busy = P.Witnesses()
busy.console = .thisUser; busy.screen = .unlocked; busy.session = .unanswered
check(P.reading(busy) == .screenLocked && P.onlyUnanswered(busy), "the session's dictionary did not answer, everything else says unlocked: locked, and only for that")
for (what, change) in [("the dictionary said locked", { $0.session = .screenLocked }), ("it answered unlocked", { $0.session = .unlocked }), ("it was never asked", { $0.session = .notRead }),
                       ("the screen's state says locked", { $0.screen = .locked }), ("the screen's state could not be read", { $0.screen = .unreadable }),
                       ("a lock was notified", { $0.screenNote = .screenLocked }), ("a switch away was notified", { $0.consoleNote = .offConsole }),
                       ("another user is on the console", { $0.console = .otherUser }), ("a test host's file says locked", { $0.test = .screenLocked })] as [(String, (inout P.Witnesses) -> Void)] {
    var w = busy
    change(&w)
    check(!P.onlyUnanswered(w), "not only for that: \(what)")
}
let unansweredLine = P.line(P.Change(from: .unlocked, to: .screenLocked), unanswered: true)
check(unansweredLine?.hasPrefix("Locked: macOS did not say within 0.5 s whether this Mac's screen is locked, and Sill counts it as locked until it does; nothing else says it is.") == true
      && unansweredLine?.contains("only a paired device types at it") == true, "its line (\(unansweredLine ?? "nil"))")
check(P.line(P.Change(from: .screenLocked, to: .offConsole), unanswered: true) == P.line(P.Change(from: .screenLocked, to: .offConsole))
      && P.line(P.Change(from: .screenLocked, to: .unlocked), unanswered: true) == P.unlockedLine, "the other lines as they were")
check(P.menuNote == "The Mac is locked.", "the menus' note")
// The displays as a lock or an unlock finds them (#298: a Mac with no active display turns its password away).
check(P.displaysLine(online: 2, active: 0, asleep: 2, sills: 0, standIn: 0) == "Displays: 2 online, 0 active, 2 asleep, 0 Sill's, 0 macOS's stand-in.",
      "the displays' line: a closed lid, its two monitors asleep")
check(P.displaysLine(online: 1, active: 1, asleep: 0, sills: 1, standIn: 0) == "Displays: 1 online, 1 active, 0 asleep, 1 Sill's, 0 macOS's stand-in.",
      "the displays' line: Sill's own display alone")
check(P.displaysLine(online: 0, active: 0, asleep: 0, sills: 0, standIn: 0) == "Displays: 0 online, 0 active, 0 asleep, 0 Sill's, 0 macOS's stand-in.",
      "the displays' line: none")
check(P.displaysLine(online: 1, active: 1, asleep: 0, sills: 0, standIn: 1).hasSuffix("1 macOS's stand-in."), "the displays' line: macOS's stand-in counted")
let words: [(P.Refusal, String, String)] = [
    (.pick, "Locked: refused a window pick; devices see none of this Mac until it is unlocked.",
     "Locked: refused 3 window picks; devices see none of this Mac until it is unlocked."),
    (.launch, "Locked: refused an app launch; devices see none of this Mac until it is unlocked.",
     "Locked: refused 3 app launches; devices see none of this Mac until it is unlocked."),
    (.windowCommand, "Locked: refused a window's button; devices see none of this Mac until it is unlocked.",
     "Locked: refused 3 presses of windows' buttons; devices see none of this Mac until it is unlocked."),
    (.menus, "Locked: refused a menu request; devices see none of this Mac until it is unlocked.",
     "Locked: refused 3 menu requests; devices see none of this Mac until it is unlocked."),
    (.gesture, "Locked: refused a gesture; devices see none of this Mac until it is unlocked.",
     "Locked: refused 3 gestures; devices see none of this Mac until it is unlocked."),
    (.clipboard, "Locked: dropped a device's clipboard text or image; the clipboard waits for this Mac to be unlocked.",
     "Locked: dropped 3 clipboard texts or images from devices; the clipboard waits for this Mac to be unlocked."),
    (.input, "Locked: dropped an input event; only a paired device types at a locked Mac, and no device at one switched to another user.",
     "Locked: dropped 3 input events; only a paired device types at a locked Mac, and no device at one switched to another user."),
    (.camera, "Locked: dropped a device's camera message; Sill Camera waits for this Mac to be unlocked.",
     "Locked: dropped 3 camera messages from devices; Sill Camera waits for this Mac to be unlocked."),
    (.files, "Locked: refused a device's file transfer; files wait for this Mac to be unlocked.",
     "Locked: refused 3 file transfers from devices; files wait for this Mac to be unlocked."),
    (.macKey, "Locked: refused a key this Mac does itself; devices see none of this Mac until it is unlocked.",
     "Locked: refused 3 keys this Mac does itself; devices see none of this Mac until it is unlocked."),
    (.microphone, "Locked: dropped a device's microphone message; Sill Microphone waits for this Mac to be unlocked.",
     "Locked: dropped 3 microphone messages from devices; Sill Microphone waits for this Mac to be unlocked."),
]
for (kind, one, three) in words {
    check(P.refusedLine(kind, count: 1) == one, "\(kind)'s line for one: \(P.refusedLine(kind, count: 1))")
    check(P.refusedLine(kind, count: 3) == three, "\(kind)'s line for three: \(P.refusedLine(kind, count: 3))")
    check(P.refusedLine(kind, count: 0) == one, "\(kind)'s line for a count of none reads as one")
}
let logLine = P.testLogLine(w0, raw: .unlocked, gate: .offConsole, established: false, cause: "start")
check(logLine.hasPrefix("Test lock: start: reads unlocked, gate unknown (off console)") && logLine.contains("console thisUser"),
      "the TEST ONLY lock log: \(logLine)")

// MARK: - The device's words and cover (StreamProtocol)

var locked1 = WindowList(macName: "M", windows: [], active: .desktop); locked1.locked = true
var locked2 = locked1; locked2.offConsole = true
check(LockedMac.why(WindowList(macName: "M", windows: [], active: .desktop)) == nil, "a list without `locked`: not locked")
check(LockedMac.why(locked1) == .screenLocked && LockedMac.why(locked2) == .otherUser, "`locked`: the screen; with `offConsole`: another user")
var odd = WindowList(macName: "M", windows: [], active: .desktop); odd.offConsole = true
check(LockedMac.why(odd) == nil, "`offConsole` without `locked`: not locked")
check(LockedMac.line(mac: "Noah’s MacBook Pro", why: .screenLocked) == "Noah’s MacBook Pro is locked. Unlock it to see its windows.", "the line, locked")
check(LockedMac.line(mac: "Noah’s MacBook Pro", why: .otherUser) == "Another user started controlling this Mac. Log in to your account to reactivate screen sharing with Sill.",
      "the line, another user: the cover's two sentences, Noah's words, no Mac's name")
check(LockedMac.line(mac: "", why: .screenLocked) == "The Mac is locked. Unlock it to see its windows.", "the line without the Mac's name")
check(LockedMac.title(mac: "Mac mini", shade: .locked(.screenLocked)) == "Mac mini is locked"
      && LockedMac.title(mac: "Mac mini", shade: .locked(.otherUser)) == "Another user started controlling this Mac."
      && LockedMac.title(mac: "Mac mini", shade: .unlocking) == "Unlocking…", "the cover's titles")
check(LockedMac.detail(shade: .locked(.screenLocked), paired: true) == "To unlock it from here, type its password and press Return. Its windows come back once it is unlocked."
      && LockedMac.detail(shade: .locked(.screenLocked), paired: false) == "Its windows come back once it is unlocked."
      && LockedMac.detail(shade: .locked(.screenLocked), paired: nil) == "Its windows come back once it is unlocked.",
      "the cover's line at a locked screen: the password only for a paired session")
check(LockedMac.detail(shade: .locked(.otherUser), paired: true) == "Log in to your account to reactivate screen sharing with Sill."
      && LockedMac.detail(shade: .locked(.otherUser), paired: false) == "Log in to your account to reactivate screen sharing with Sill."
      && LockedMac.detail(shade: .unlocking, paired: true) == nil, "the cover's line for another user (Noah's words), paired or not; none while unlocking")
check(LockedMac.shade(nil, list: nil) == nil && LockedMac.shade(nil, list: .screenLocked) == nil
      && LockedMac.shade(nil, list: .otherUser) == .locked(.otherUser) && LockedMac.shade(.locked(.otherUser), list: .otherUser) == .locked(.otherUser)
      && LockedMac.shade(.locked(.otherUser), list: .screenLocked) == .unlocking && LockedMac.shade(.unlocking, list: .screenLocked) == .unlocking,
      "the cover only for another user's console: a locked screen streams the lock screen, and a cover gives way to it through Unlocking…")
check(LockedMac.shade(.locked(.otherUser), list: nil) == .unlocking && LockedMac.shade(.unlocking, list: nil) == .unlocking,
      "after a locked list, an unlocked one: Unlocking… until the picture")
check(LockedMac.shade(.unlocking, frameIsKeyframe: true) == nil && LockedMac.shade(.unlocking, frameIsKeyframe: false) == .unlocking
      && LockedMac.shade(.locked(.screenLocked), frameIsKeyframe: true) == .locked(.screenLocked) && LockedMac.shade(nil, frameIsKeyframe: true) == nil,
      "a keyframe ends Unlocking…, never the locked cover (the placeholder's keyframe comes while locked)")
check(LockedMac.unlockingTimeout == 4, "Unlocking… waits 4 s at most")
// Random lists and frames: the cover is up whenever the last list said locked, and stays until a keyframe after it.
var shadeBroken = 0
for _ in 0..<2_000 {
    var shade: LockedMac.Shade? = nil
    var lastOff = false, waiting = false
    for _ in 0..<30 {
        if rng.int(2) == 0 {
            let why: LockedMac.Why? = [nil, .screenLocked, .otherUser][rng.int(3)]
            shade = LockedMac.shade(shade, list: why)
            // The cover only while another user has the console; a locked screen streams the lock screen.
            let off = why == .otherUser
            if off { waiting = false } else if lastOff || waiting { waiting = true }
            lastOff = off
        } else {
            let key = rng.int(3) == 0
            shade = LockedMac.shade(shade, frameIsKeyframe: key)
            if key, waiting { waiting = false }
        }
        if lastOff, shade != .locked(.otherUser) { shadeBroken += 1 }
        if waiting, shade != .unlocking { shadeBroken += 1 }
        if !lastOff, !waiting, shade != nil { shadeBroken += 1 }
    }
}
check(shadeBroken == 0, "2000 random sessions of lists and frames: the cover while another user has the console (a locked screen streams its lock screen), Unlocking… until a keyframe after it, none otherwise")

// MARK: - The off-console view (docs/off-console-plan.md, issue #316)

// The console's own witness: another user, loginwindow or nobody by SCDynamicStore, or a test host's 2;
// never a notification, the session dictionary, or an unread or unreadable witness.
var takenWrong = 0, takenCombos = 0
for c in consoles { for s in screens { for d in sessions { for sn in [nil, P.Note.screenLocked] { for cn in [nil, P.Note.offConsole] {
    for t in [nil] + readings {
        var w = P.Witnesses()
        w.console = c; w.screen = s; w.session = d; w.screenNote = sn; w.consoleNote = cn; w.test = t
        takenCombos += 1
        let want = c == .otherUser || c == .nobody || t == .offConsole
        if P.consoleTaken(w) != want { takenWrong += 1 }
        // Taken only where the reading is off console: the view can never stand for a locked screen.
        if P.consoleTaken(w), P.reading(w) != .offConsole { takenWrong += 1 }
    }
} } } } }
check(takenWrong == 0, "\(takenCombos) witness combinations: the console taken only by the console's user (another, loginwindow or nobody) or a test host's 2, and only where the reading is off console")
var noteOnly = P.Witnesses(); noteOnly.console = .thisUser; noteOnly.screen = .unlocked; noteOnly.session = .offConsole; noteOnly.consoleNote = .offConsole
check(P.reading(noteOnly) == .offConsole && !P.consoleTaken(noteOnly),
      "a switch-away notification or a stale session dictionary reads off console but never takes the console (no view)")
for r in readings { for est in [false, true] { for taken in [false, true] { for on in [false, true] {
    check(P.offConsoleView(reading: r, established: est, consoleTaken: taken, switchOn: on) == (r == .offConsole && est && taken && on),
          "the view at \(r), \(est ? "established" : "unknown"), console \(taken ? "taken" : "not taken"), switch \(on ? "on" : "off"): only all four")
} } } }

// What the view allows: to look at, nothing that acts or is the console's.
check(P.offConsoleViewAllowed == P.Allowed(display: true, windows: true, appsAndIcons: true, launches: false, sound: false, clipboard: false,
                                            pointer: false, gestures: false, virtualDisplay: false, input: .nobody,
                                            wakeOnConnect: false, wakeOnActivity: false, viewOnly: true),
      "the view: the display, windows, icons and apps; no launch, sound, clipboard, pointer, gesture, virtual display, input or wake")
check(P.allowed(.offConsole, offConsoleView: true) == P.offConsoleViewAllowed && !P.offConsoleViewAllowed.actsOnWindows,
      "off console with the view: the view's allowance, and nothing acts on a window (no raise, size, buttons or menus)")
for r in [Reading.unlocked, .screenLocked] {
    check(P.allowed(r, offConsoleView: true) == P.allowed(r), "\(r): the view changes nothing (a locked screen stays 0.6.0's)")
}
for r in readings { check(P.allowed(r).actsOnWindows == P.allowed(r).windows, "\(r): acting on a window goes with its windows, as before") }
for kind in gateKinds { for picture in pictures {
    let got = P.withheld(kind, picture: picture, reading: .offConsole, offConsoleView: true)
    let a = P.offConsoleViewAllowed
    let want: Bool
    switch kind {
    case .audio: want = !a.sound
    case .clipboard: want = !a.clipboard
    case .cursorShape, .cursorKind, .macPointer, .textFocus: want = !a.pointer   // kind 50 describes the cursor shape after it
    case .fileChunk, .fileTransfer: want = true          // nothing a device sends acts in the view, nor goes to it
    case .camera: want = true   // off console the camera is refused, the view or not
    case .appDates: want = true  // no All apps in the view: nothing asks, and when the apps were used is not its to say
    default: want = false
    }
    check(got == want, "the view: kind \(kind.rawValue) (\(picture.map { "\($0)" } ?? "no picture")) \(want ? "withheld" : "sent")")
    for r in [Reading.unlocked, .screenLocked] {
        check(P.withheld(kind, picture: picture, reading: r, offConsoleView: true) == P.withheld(kind, picture: picture, reading: r),
              "\(r): kind \(kind.rawValue) (\(picture.map { "\($0)" } ?? "no picture")) as without the view")
    }
} }

// A device's requests in the view, and at arrival and now.
for (q, what) in everyRequest { for paired in [false, true] {
    var want = expectedDecision(q, .offConsole, paired: paired)
    if case .pick = q { want = .take }
    check(P.decide(q, reading: .offConsole, paired: paired, offConsoleView: true) == want, "the view, \(what): \(want)")
    for r in [Reading.unlocked, .screenLocked] {
        check(P.decide(q, reading: r, paired: paired, offConsoleView: true) == P.decide(q, reading: r, paired: paired), "\(r), \(what): as without the view")
    }
    for arrived in readings { for now in readings {
        check(P.decide(q, arrived: arrived, now: now, paired: paired) == P.decide(q, reading: P.restrictive(arrived, now), paired: paired),
              "\(what) arrived \(arrived), handled \(now), the view off: 0.6.0's answer at the more restrictive reading")
        let both = P.stricter(P.decide(q, reading: arrived, paired: paired, offConsoleView: true), P.decide(q, reading: now, paired: paired, offConsoleView: true))
        check(P.decide(q, arrived: arrived, now: now, paired: paired, offConsoleView: true) == both, "\(what) arrived \(arrived), handled \(now) in the view: the stricter")
    } }
} }
check(P.decide(.pick(.window(4)), arrived: .screenLocked, now: .offConsole, paired: true, offConsoleView: true) == .refuse(.pick),
      "a window pick sent at a locked screen is refused, even if handled in the view")
check(P.decide(.pick(.window(4)), arrived: .offConsole, now: .offConsole, paired: false, offConsoleView: true) == .take
      && P.decide(.launch, arrived: .offConsole, now: .offConsole, paired: true, offConsoleView: true) == .refuse(.launch)
      && P.decide(.input(letsGo: false), arrived: .offConsole, now: .offConsole, paired: true, offConsoleView: true) == .refuse(.input),
      "in the view: a window picked; a launch and a paired device's input refused")
check(P.stricter(.take, .letGo) == .letGo && P.stricter(.letGo, .refuse(.input)) == .refuse(.input) && P.stricter(.take, .take) == .take
      && P.stricter(.refuse(.pick), .take) == .refuse(.pick), "stricter: a refusal, then letting go, then taking")

// The lists: the view's to a device that shows it; the plain one as 0.6.0's.
let viewList = P.list(full, reading: .offConsole, offConsoleView: true)
check(viewList.windows == full.windows && viewList.locked == true && viewList.offConsole == true && viewList.offConsoleView == true
      && viewList.clipboard == nil && json(viewList).contains(#""offConsoleView":true"#), "the view's list: the windows, `locked`, `offConsole` and `offConsoleView`, no clipboard")
var withDock = full; withDock.windows[0].minimized = true
check(P.list(withDock, reading: .offConsole, offConsoleView: true).windows == Array(full.windows.dropFirst()) && P.list(withDock, reading: .unlocked).windows == withDock.windows,
      "the view's list: none of the windows in the Dock (nothing could bring one out); unlocked, with them")
check(viewList.camera == nil && !json(viewList).contains("camera"), "the view's list: no camera")
check(viewList.files == nil, "the view's list: no files (nothing a device sends acts in the view)")
check(viewList.desktopDisplays == nil && viewList.desktopDisplay == nil && viewList.desktopDisplayNames == nil && !json(viewList).contains("desktopDisplay")
      && viewList.desktopVirtual == nil && !json(viewList).contains("desktopVirtual"),
      "the view's list: no displays, nor the Virtual Desktop's stop (one stop, this session's main display: no kind 47)")
check(sortedJSON(P.list(full, reading: .offConsole)) == sortedJSON(P.list(full, reading: .offConsole, offConsoleView: false))
      && !json(P.list(full, reading: .offConsole)).contains("offConsoleView"), "the plain list off console: 0.6.0's, no `offConsoleView`")
check(sortedJSON(P.list(full, reading: .screenLocked, offConsoleView: true)) == sortedJSON(P.list(full, reading: .screenLocked))
      && sortedJSON(P.list(full, reading: .unlocked, offConsoleView: true)) == sortedJSON(full), "the view's flag changes no other reading's list")
check(Wire.decode(OlderReader.self, from: Wire.encode(viewList)).map { $0.windows.count == 2 } == true
      && Wire.decode(WindowList.self, from: Wire.encode(viewList))?.offConsoleView == true, "the view's list decodes, for an older reader too")

// Reconciling and the window that comes back, in the view.
for streams in [P.Streams.nothing, .placeholder, .display, .window] { for listed in [false, true] {
    check(P.reconciles(.offConsole, streams: streams, lockedListSent: listed, offConsoleView: true) == (streams == .placeholder),
          "the view, \(streams) streaming: \(streams == .placeholder ? "acted on (this session's picture)" : "nothing to put right")")
    for r in [Reading.unlocked, .screenLocked] {
        check(P.reconciles(r, streams: streams, lockedListSent: listed, offConsoleView: true) == P.reconciles(r, streams: streams, lockedListSent: listed),
              "\(r), \(streams): as without the view")
    }
} }
var vr = P.Restore(); vr.lockBegan(active: .window(5))
check(vr.select(.window(6), active: .window(5), pick: true, reading: .offConsole, offConsoleView: true) == .proceed && vr.comesBack == nil,
      "the view: a window picked streams, and nothing else comes back after")
vr = P.Restore(); vr.lockBegan(active: .window(5))
check(vr.select(.window(5), active: .window(5), pick: false, reading: .offConsole, offConsoleView: true) == .proceed && vr.comesBack == 5,
      "the view: a restart of the window streams it on and keeps what comes back")
check(vr.select(.window(5), active: .desktop, pick: false, reading: .screenLocked, offConsoleView: true) == .stay,
      "a locked screen with the switch on: 0.6.0's (the window waits)")

// The lines.
check(P.line(P.Change(from: .unlocked, to: .offConsole), offConsoleView: true) == P.offConsoleViewLine
      && P.offConsoleViewLine == "Locked: another user, or the login window, is on this Mac's screen; devices see this session's own desktop and windows instead, but nothing they send reaches it until it is back.",
      "off console with the view: its line")
check(P.line(P.Change(from: .offConsole, to: .screenLocked), offConsoleView: true) == P.line(P.Change(from: .offConsole, to: .screenLocked))
      && P.line(P.Change(from: .screenLocked, to: .unlocked), offConsoleView: true) == P.unlockedLine, "the other lines as without the view")
check(P.viewChangedLine(true) == P.offConsoleViewLine && P.viewChangedLine(false) == P.line(P.Change(from: .unlocked, to: .offConsole)),
      "the view starting or ending off console: the matching off-console line")
check(P.offConsoleViewStartLine.hasPrefix("Off-console view: ") && P.offConsoleViewStartLine.contains("to look at"), "the start line")

// The gate with the view: the switch and the console's witness, only once established and off console.
let vg = LockGate(.offConsole, established: false)
_ = vg.setOffConsoleView(true); _ = vg.setConsoleTaken(true)
check(!vg.offConsoleView && vg.withholds(.frame, picture: .display) && !vg.allowed.windows, "an unknown reading never shows the view")
vg.set(.offConsole)
check(vg.offConsoleView && !vg.withholds(.frame, picture: .display) && !vg.withholds(.frame, picture: .window) && !vg.withholds(.thumbnail)
      && vg.withholds(.audio) && vg.withholds(.macPointer) && vg.withholds(.cursorShape) && vg.withholds(.cursorKind) && vg.withholds(.clipboard)
      && vg.allowed == P.offConsoleViewAllowed,
      "established off console, the console taken, the switch on: the view (its pictures go, nothing of the console's)")
check(vg.setConsoleTaken(false) == (true, false) && vg.withholds(.frame, picture: .display) && vg.withholds(.frame, picture: .window),
      "the console's witness back to this user: the view ends at once, before any settle")
check(vg.setConsoleTaken(true) == (false, true) && vg.setOffConsoleView(false) == (true, false) && vg.withholds(.frame, picture: .window),
      "the switch turned off: the view ends at once")
_ = vg.setOffConsoleView(true); vg.set(.screenLocked)
check(!vg.offConsoleView && vg.withholds(.frame, picture: .window) && vg.allowed == P.allowed(.screenLocked), "a locked screen with the switch on: 0.6.0's")
vg.set(.unlocked)
check(!vg.offConsoleView && !vg.withholds(.frame, picture: .window), "unlocked: everything, the view not in play")

// The device: the view's list, no cover and a live picture; the words.
var viewL = WindowList(macName: "M", windows: [], active: .desktop); viewL.locked = true; viewL.offConsole = true; viewL.offConsoleView = true
var oddView = WindowList(macName: "M", windows: [], active: .desktop); oddView.offConsoleView = true
var lockedView = oddView; lockedView.locked = true
check(LockedMac.view(viewL) && !LockedMac.view(oddView) && !LockedMac.view(lockedView) && !LockedMac.view(locked2) && LockedMac.why(viewL) == .otherUser,
      "the view only with `locked`, `offConsole` and `offConsoleView` together (still switched to another user)")
check(LockedMac.covers(.otherUser, view: false) && !LockedMac.covers(.otherUser, view: true) && !LockedMac.covers(.screenLocked, view: false)
      && !LockedMac.covers(nil, view: false), "covered (and its picture cleared) only off console without the view")
check(LockedMac.shade(nil, list: .otherUser, view: true) == nil && LockedMac.shade(.locked(.otherUser), list: .otherUser, view: true) == nil
      && LockedMac.shade(nil, list: .otherUser, view: false) == .locked(.otherUser) && LockedMac.shade(.locked(.otherUser), list: .screenLocked, view: false) == .unlocking
      && LockedMac.shade(nil, list: .screenLocked, view: false) == nil && LockedMac.shade(nil, list: nil, view: false) == nil,
      "the view's list: no cover (the picture is live); otherwise 0.6.0's cover")
var viewBroken = 0
for _ in 0..<2_000 {
    var shade: LockedMac.Shade? = nil
    var covered = false
    for _ in 0..<30 {
        let why: LockedMac.Why? = [nil, .screenLocked, .otherUser][rng.int(3)]
        let isView = why == .otherUser && rng.int(2) == 0
        if rng.int(2) == 0 { shade = LockedMac.shade(shade, list: why, view: isView); covered = LockedMac.covers(why, view: isView) }
        else { shade = LockedMac.shade(shade, frameIsKeyframe: rng.int(3) == 0) }
        if covered != (shade == .locked(.otherUser)) { viewBroken += 1 }
    }
}
check(viewBroken == 0, "2000 random sessions with the view: the cover exactly while off console without it")
check(LockedMac.viewGeneration == 1 && LockedMac.viewLine.contains("not this Mac’s screen") && LockedMac.viewLine.contains("Taps and keys")
      && LockedMac.viewPanelLine.hasPrefix("Another user is on this Mac’s screen.") && LockedMac.viewTextScaleHint.contains("back on this Mac’s screen"),
      "the device's words: the picture is not the screen, and taps and keys wait")
// The lock screen on Sill's own display with no real screen (Noah's try of PR #533, 2026-12-15: "Typing blind unlocked
// it, the field never appeared"): `lockOnSills` with a locked screen alone, never off console, never unlocked.
var blindL = WindowList(macName: "M", windows: [], active: .desktop); blindL.locked = true; blindL.lockOnSills = true
var blindOff = blindL; blindOff.offConsole = true
var blindUnlocked = WindowList(macName: "M", windows: [], active: .desktop); blindUnlocked.lockOnSills = true
var lockedOnly = WindowList(macName: "M", windows: [], active: .desktop); lockedOnly.locked = true
check(LockedMac.blind(blindL) && !LockedMac.blind(blindOff) && !LockedMac.blind(blindUnlocked) && !LockedMac.blind(lockedOnly),
      "the blind lock's line only with `locked` and `lockOnSills`, this session's own screen locked")
let blindJSON = String(data: Wire.encode(blindL), encoding: .utf8) ?? ""
let plainJSON = String(data: Wire.encode(lockedOnly), encoding: .utf8) ?? ""
check(blindJSON.contains("\"lockOnSills\":true") && !plainJSON.contains("lockOnSills")
      && Wire.decode(WindowList.self, from: Wire.encode(blindL))?.lockOnSills == true,
      "`lockOnSills` on the wire only when said (an older device skips it; a list without it is the bytes it was)")
check(LockedMac.blindLine.contains("password field may not show") && LockedMac.blindLine.contains("Type the Mac’s password and press Return")
      && !LockedMac.blindLine.contains("Unlocking"), "the blind lock's words: the field may not show, type the password anyway")
let hv = Hello(appVersion: "0.6.1", device: "iPad", offConsoleView: LockedMac.viewGeneration)
check(Wire.decode(Hello.self, from: Wire.encode(hv))?.offConsoleView == 1 && Wire.decode(Hello.self, from: Data(#"{"appVersion":"0.6.0"}"#.utf8))?.offConsoleView == nil
      && !json(Hello(appVersion: "0.6.0")).contains("offConsoleView"), "the hello's `offConsoleView`: 1 from this device, nil (and left out) before")

// The gate keeps the console's own witness as SessionLock last read it: Sill.app's camera feed goes by its changes
// (SessionLock.onScreen), whatever the off-console view's switch says.
do {
    let g = LockGate(.unlocked)
    check(!g.consoleTaken, "not taken until read so")
    g.setConsoleTaken(true)
    check(g.consoleTaken, "taken: another session holds the console")
    g.setOffConsoleView(true); g.set(.offConsole); g.setUnlocking(true)
    check(g.consoleTaken, "nothing else of the gate changes it")
    g.setConsoleTaken(false)
    check(!g.consoleTaken, "back")
}

// MARK: - The coordinator's glue

/// A copy of StreamCoordinator's glue around LockPolicy: the gate (SessionLock's effective reading, which
/// the Reader above makes), `lockChanged` once per change with the reading as it is then, a select taking a
/// step to finish (so one can be under way when the gate changes) and reading the gate again at its end, as
/// the coordinator does after each await; the tasks it starts run as their own steps.
struct Glue {
    enum Job: Equatable { case lockChanged, enforce, afterUnlock, desktop }
    var gate: Reading = .unlocked
    var acted: Reading? = .unlocked
    var restore = P.Restore()
    var active: StreamSource = .none
    var placeholder = false
    var inFlight: StreamSource?        // a select under way, with the source its gate let through
    var listed: Set<UInt32> = [1, 2, 3]
    var devices = 1
    var pendingLaunch: UInt32?
    var jobs: [Job] = []
    var deselectWhenSettled = false
    var violations: [String] = []
    /// Windows a device picked while the gate read locked, at arrival or after: none may ever stream before an unlock.
    var refusedPicks: Set<UInt32> = []
    var started: [String] = []
    /// The off-console view (docs/off-console-plan.md): the Mac's switch; the console's witness counts as
    /// taken whenever the gate reads off console here (SessionLock's side is checked above).
    var switchOn = false
    var actedView = false
    /// Sill's virtual display is on in settings, and the window streaming is staged on it.
    var virtualDisplay = true
    var staged = false
    var view: Bool { switchOn && gate == .offConsole }
    var allowed: P.Allowed { P.allowed(gate, offConsoleView: view) }

    mutating func switchChanges(to on: Bool) {
        guard on != switchOn else { return }
        let was = view
        switchOn = on
        if view != was { jobs.append(.lockChanged) }
    }

    mutating func gateChanges(to r: Reading) {
        guard r != gate else { return }
        gate = r
        if r.locked == false { refusedPicks = [] }
        jobs.append(.lockChanged)
    }

    var streams: P.Streams { placeholder ? .placeholder : isWindow(active) ? .window : active == .desktop ? .display : .nothing }

    mutating func lockChanged() {
        let now = gate
        let was = acted, wasView = actedView
        acted = now
        actedView = view
        guard now != was || view != wasView || P.reconciles(now, streams: streams, lockedListSent: false, offConsoleView: view) else { return }
        if now.locked {
            pendingLaunch = nil
            restore.lockBegan(active: active)
            enforceLock()
        } else if was != nil || devices > 0 {
            afterUnlock()
        }
    }

    mutating func enforceLock() {
        guard gate.locked, inFlight == nil, devices > 0 else { return }
        if isWindow(active), allowed.windows {
            if virtualDisplay, staged, !allowed.virtualDisplay { select(active, pick: false) }
            return
        }
        if active == .desktop, placeholder != allowed.display { return }
        select(.desktop, pick: false)
    }

    mutating func select(_ source: StreamSource, pick: Bool) {
        guard inFlight == nil else { return }       // `switching`: refused
        var source = source
        switch restore.select(source, active: active, pick: pick, reading: gate, offConsoleView: view) {
        case .proceed: break
        case .desktop: source = .desktop
        case .stay: return
        }
        inFlight = source
    }

    /// The select under way ends: its awaits are over, the gate is read again, and what it starts streams.
    mutating func finishSelect() {
        guard let source = inFlight else { return }
        inFlight = nil
        placeholder = false
        staged = false
        switch source {
        case .none:
            active = .none
        case .window(let id):
            if !allowed.windows { lockedMidSwitch(source); return }
            active = listed.contains(id) ? source : .none
            if case .window = active {
                started.append("window \(id) at \(gate)\(view ? " (the view)" : "")")
                staged = virtualDisplay && allowed.virtualDisplay
            }
        case .desktop:
            if allowed.display {
                active = .desktop
                started.append("display at \(gate)\(view ? " (the view)" : "")")
                if !allowed.display { violations.append("the display started while the gate read \(gate)") }
            } else {
                active = .desktop
                placeholder = true
            }
        }
        if !allowed.windows, case .window(let id) = active { violations.append("window \(id) began streaming while the gate read \(gate)") }
        if staged, !allowed.virtualDisplay { violations.append("a window staged on the virtual display at \(gate)") }
        if case .window(let id) = active, refusedPicks.contains(id), gate.locked, !view { violations.append("a refused pick of \(id) streams") }
        if deselectWhenSettled {
            deselectWhenSettled = false
            if devices == 0, active != .none { select(.none, pick: false) }
        }
        if gate.locked, active != .none, !placeholder || view { jobs.append(.enforce) }
    }

    mutating func lockedMidSwitch(_ source: StreamSource) {
        if devices > 0 { _ = restore.select(source, active: active, pick: false, reading: gate) }
        active = .none
        placeholder = false
        jobs.append(.desktop)
    }

    mutating func afterUnlock() {
        guard devices > 0 else { return }
        if inFlight != nil { jobs.append(.afterUnlock); return }     // waits for the switch
        guard !gate.locked else { return }
        if let next = restore.afterUnlock(listed: Array(listed), active: active, placeholder: placeholder, devices: devices, reading: gate) {
            select(next, pick: false)
        }
    }

    mutating func runJob() {
        guard !jobs.isEmpty else { return }
        switch jobs.removeFirst() {
        case .lockChanged: lockChanged()
        case .enforce: enforceLock()
        case .afterUnlock: afterUnlock()
        case .desktop: if devices > 0 { select(.desktop, pick: false) }
        }
    }

    /// A device's messages (`handle`): judged by the more restrictive of the gate as it arrived and now.
    mutating func devicePick(_ s: StreamSource, arrived: Reading) {
        guard devices > 0 else { return }
        if P.decide(.pick(s), arrived: arrived, now: gate, paired: true, offConsoleView: view) != .take {
            if case .window(let id) = s { refusedPicks.insert(id) }
            return
        }
        if inFlight != nil { return }                   // handlePick during a switch (to another source: dropped)
        select(s, pick: true)
    }

    mutating func deviceLaunch(_ id: UInt32, arrived: Reading) {
        guard devices > 0 else { return }
        guard P.decide(.launch, arrived: arrived, now: gate, paired: true, offConsoleView: view) == .take else { return }
        pendingLaunch = id
    }

    /// The launched app's window appears (`windowsChanged`, which the catalog's poll calls only while a
    /// device is connected).
    mutating func windowAppears(_ id: UInt32) {
        listed.insert(id)
        guard devices > 0 else { return }
        if !allowed.windows, !isWindow(active) { return }
        if pendingLaunch == id {
            pendingLaunch = nil
            select(.window(id), pick: true)
        }
    }

    mutating func windowCloses(_ id: UInt32) {
        listed.remove(id)
        guard devices > 0 else { return }
        if !allowed.windows, !isWindow(active) { return }
        if active == .window(id) { select(.none, pick: false) }
    }

    mutating func restart() { select(active, pick: false) }

    mutating func deviceLeaves() {
        guard devices > 0 else { return }
        devices -= 1
        if devices == 0 {
            restore.devicesLeft()
            if inFlight != nil { deselectWhenSettled = true } else if active != .none { select(.none, pick: false) }
        }
    }

    mutating func deviceJoins() { devices += 1 }

    mutating func settle() {
        var steps = 0
        while (inFlight != nil || !jobs.isEmpty), steps < 200 {
            if inFlight != nil { finishSelect() } else { runJob() }
            steps += 1
        }
        if steps >= 200 { violations.append("did not settle") }
    }

    var settledViolation: String? {
        if view {
            // The off-console view: this session's picture (a window where it is, or the display), never the
            // placeholder, never Sill's virtual display.
            if staged { return "settled in the view with a window on the virtual display" }
            if devices > 0, active == .desktop, placeholder { return "settled in the view with the placeholder" }
            return nil
        }
        if gate.locked, case .window(let id) = active { return "settled at \(gate) with window \(id) streaming" }
        if gate.locked, active == .desktop, !placeholder, !P.allowed(gate).display { return "settled at \(gate) with the display streaming" }
        if gate.locked, devices > 0, active != .desktop, active != .none { return "settled at \(gate) without the placeholder" }
        if !gate.locked, acted == .unlocked, placeholder { return "settled unlocked with the placeholder streaming" }
        return nil
    }

    func isWindow(_ s: StreamSource) -> Bool { if case .window = s { return true }; return false }
}

func scenario(_ name: String, _ body: (inout Glue) -> Bool) {
    var g = Glue()
    let ok = body(&g)
    check(ok && g.violations.isEmpty, "\(name)\(g.violations.isEmpty ? "" : ": " + g.violations.joined(separator: "; "))")
}

scenario("S1: a window streams, the screen locks: the Desktop streams (the lock screen; the placeholder with the switch off); the unlock: the window comes back") { g in
    g.devicePick(.window(2), arrived: .unlocked); g.settle()
    guard g.active == .window(2) else { return false }
    g.gateChanges(to: .screenLocked); g.settle()
    guard g.active == .desktop, g.placeholder == !P.lockScreenStreams, g.restore.comesBack == 2 else { return false }
    g.gateChanges(to: .unlocked); g.settle()
    return g.active == .window(2) && !g.placeholder
}
scenario("S2: the window closes while locked: the Desktop (the display) after the unlock") { g in
    g.devicePick(.window(2), arrived: .unlocked); g.settle()
    g.gateChanges(to: .screenLocked); g.settle()
    g.windowCloses(2); g.settle()
    g.gateChanges(to: .unlocked); g.settle()
    return g.active == .desktop && !g.placeholder
}
scenario("S3: a pick right after the unlock, before the window comes back, wins") { g in
    g.devicePick(.window(2), arrived: .unlocked); g.settle()
    g.gateChanges(to: .screenLocked); g.settle()
    g.gate = .unlocked                               // the gate unlocks; lockChanged not run yet
    g.devicePick(.window(3), arrived: .unlocked); g.settle()
    g.jobs.append(.lockChanged); g.settle()
    return g.active == .window(3)
}
scenario("S4: the gate locks while a switch to a window is under way: the window never streams, the placeholder follows") { g in
    g.devicePick(.window(2), arrived: .unlocked)     // under way
    g.gateChanges(to: .offConsole)
    g.finishSelect()
    guard g.active == .none, g.jobs.contains(.desktop) else { return false }
    g.settle()
    guard g.active == .desktop, g.placeholder, g.restore.comesBack == 2 else { return false }
    g.gateChanges(to: .unlocked); g.settle()
    return g.active == .window(2)
}
scenario("S5: a device's window pick while locked is refused, and never streams, after the unlock either") { g in
    g.devicePick(.desktop, arrived: .unlocked); g.settle()
    g.gateChanges(to: .screenLocked); g.settle()
    g.devicePick(.window(3), arrived: .screenLocked); g.settle()
    guard g.active == .desktop, g.placeholder == !P.lockScreenStreams, g.restore.comesBack == nil else { return false }
    g.gateChanges(to: .unlocked); g.settle()
    return g.active == .desktop && !g.placeholder
}
scenario("S6: a pick that arrived while locked and is handled after the unlock is refused (judged at its arrival)") { g in
    g.devicePick(.desktop, arrived: .unlocked); g.settle()
    g.gateChanges(to: .screenLocked); g.settle()
    g.gateChanges(to: .unlocked)
    g.devicePick(.window(1), arrived: .screenLocked); g.settle()
    return g.active == .desktop && !g.placeholder && g.refusedPicks.contains(1) && !g.started.contains { $0.hasPrefix("window 1") }
}
scenario("S7: a restart while locked and the placeholder streaming: nothing restarts, the window is remembered") { g in
    g.devicePick(.window(1), arrived: .unlocked); g.settle()
    g.gateChanges(to: .screenLocked); g.settle()
    g.select(.window(1), pick: false)                // a settings change's restart of what streamed
    guard g.inFlight == nil, g.active == .desktop, g.placeholder == !P.lockScreenStreams else { return false }
    g.gateChanges(to: .unlocked); g.settle()
    return g.active == .window(1)
}
scenario("S8: the last device leaves while locked: nothing comes back for the next one") { g in
    g.devicePick(.window(2), arrived: .unlocked); g.settle()
    g.gateChanges(to: .screenLocked); g.settle()
    g.deviceLeaves(); g.settle()
    guard g.active == .none else { return false }
    g.deviceJoins(); g.devicePick(.desktop, arrived: .screenLocked); g.settle()
    guard g.placeholder == !P.lockScreenStreams else { return false }
    g.gateChanges(to: .unlocked); g.settle()
    return g.active == .desktop && !g.placeholder
}
scenario("S9: a launch asked for before the lock picks nothing while locked") { g in
    g.devicePick(.desktop, arrived: .unlocked); g.settle()
    g.deviceLaunch(9, arrived: .unlocked)
    g.gateChanges(to: .screenLocked); g.settle()
    g.windowAppears(9); g.settle()
    guard g.active == .desktop, g.placeholder == !P.lockScreenStreams else { return false }
    g.gateChanges(to: .unlocked); g.settle()
    return g.active == .desktop && !g.placeholder
}
scenario("S10: a launch while locked is refused, also one that arrived locked and is handled unlocked") { g in
    g.devicePick(.desktop, arrived: .unlocked); g.settle()
    g.gateChanges(to: .offConsole); g.settle()
    g.deviceLaunch(9, arrived: .offConsole)
    g.gateChanges(to: .unlocked)
    g.deviceLaunch(8, arrived: .offConsole)
    return g.pendingLaunch == nil
}
scenario("S11: locked again before the unlock's look: the window waits for the next unlock") { g in
    g.devicePick(.window(2), arrived: .unlocked); g.settle()
    g.gateChanges(to: .screenLocked); g.settle()
    g.gate = .unlocked; g.gate = .screenLocked       // an unlock and a lock before lockChanged ran
    g.jobs.append(.lockChanged); g.settle()
    guard g.active == .desktop, g.placeholder == !P.lockScreenStreams, g.restore.comesBack == 2 else { return false }
    g.gateChanges(to: .unlocked); g.settle()
    return g.active == .window(2)
}
scenario("S12: nothing streams at the lock with a device connected: the lock screen (the placeholder with the switch off), then the Desktop after the unlock") { g in
    g.gateChanges(to: .screenLocked); g.settle()
    guard g.active == .desktop, g.placeholder == !P.lockScreenStreams else { return false }
    g.gateChanges(to: .unlocked); g.settle()
    return g.active == .desktop && !g.placeholder
}
scenario("S13: the Desktop asked for while off console streams the placeholder, never the display") { g in
    g.gateChanges(to: .offConsole); g.settle()
    g.devicePick(.desktop, arrived: .offConsole); g.settle()
    return g.active == .desktop && g.placeholder && g.started.isEmpty
}
scenario("S14: the Desktop asked for while the screen is locked: the lock screen streams (the placeholder with lockScreenStreams off)") { g in
    g.gateChanges(to: .screenLocked); g.settle()
    g.devicePick(.desktop, arrived: .screenLocked); g.settle()
    return g.active == .desktop && g.placeholder != P.lockScreenStreams && (P.lockScreenStreams || g.started.isEmpty)
}
scenario("S15: the display streams, another user takes the console: the placeholder at once; back and locked: the lock screen (the placeholder with the switch off)") { g in
    g.devicePick(.desktop, arrived: .unlocked); g.settle()
    guard g.active == .desktop, !g.placeholder else { return false }
    g.gateChanges(to: .offConsole); g.settle()
    guard g.placeholder else { return false }
    g.gateChanges(to: .screenLocked); g.settle()
    guard g.placeholder != P.lockScreenStreams else { return false }
    g.gateChanges(to: .unlocked); g.settle()
    return g.active == .desktop && !g.placeholder
}

scenario("V1: the view (switch on), another user takes the console with the Desktop streaming: this session's display, never the placeholder") { g in
    g.switchOn = true
    g.devicePick(.desktop, arrived: .unlocked); g.settle()
    g.gateChanges(to: .offConsole); g.settle()
    guard g.active == .desktop, !g.placeholder else { return false }
    g.restart(); g.settle()      // the capture restarted (a user switch takes this session's displays away first)
    return g.active == .desktop && !g.placeholder && g.started.contains("display at offConsole (the view)")
}
scenario("V2: the view: a window staged on the virtual display streams on where it is, never staged") { g in
    g.switchOn = true
    g.devicePick(.window(2), arrived: .unlocked); g.settle()
    guard g.active == .window(2), g.staged else { return false }
    g.gateChanges(to: .offConsole); g.settle()
    return g.active == .window(2) && !g.staged && g.started.contains("window 2 at offConsole (the view)")
}
scenario("V3: the view: a window picked streams (to look at); back on the console locked: the lock screen; unlocked: that window again") { g in
    g.switchOn = true
    g.gateChanges(to: .offConsole); g.settle()
    g.devicePick(.window(3), arrived: .offConsole); g.settle()
    guard g.active == .window(3) else { return false }
    g.gateChanges(to: .screenLocked); g.settle()
    guard g.active == .desktop, g.placeholder == !P.lockScreenStreams, g.restore.comesBack == 3 else { return false }
    g.gateChanges(to: .unlocked); g.settle()
    return g.active == .window(3)
}
scenario("V4: the switch turned off in the view: the placeholder at once; on again: this session's display") { g in
    g.switchOn = true
    g.gateChanges(to: .offConsole); g.settle()
    g.devicePick(.window(1), arrived: .offConsole); g.settle()
    g.switchChanges(to: false); g.settle()
    guard g.active == .desktop, g.placeholder, g.restore.comesBack == 1 else { return false }
    g.switchChanges(to: true); g.settle()
    return g.active == .desktop && !g.placeholder
}
scenario("V5: the switch off: off console is 0.6.0's (the placeholder, a window pick refused)") { g in
    g.gateChanges(to: .offConsole); g.settle()
    g.devicePick(.window(1), arrived: .offConsole); g.settle()
    return g.active == .desktop && g.placeholder && g.refusedPicks.contains(1) && g.started.isEmpty
}
scenario("V6: a launch in the view is refused; a window pick sent at a locked screen and handled in the view too") { g in
    g.switchOn = true
    g.gateChanges(to: .screenLocked); g.settle()
    g.gateChanges(to: .offConsole)
    g.devicePick(.window(2), arrived: .screenLocked)
    g.deviceLaunch(9, arrived: .offConsole); g.settle()
    return g.pendingLaunch == nil && g.refusedPicks.contains(2) && g.active == .desktop && !g.placeholder
}

// Random sessions: the rule's invariants under every interleaving the glue allows.
var sessionsRun = 0, sessionsBroken = 0, returned = 0, lockedSettles = 0, refusedSeen = 0, viewSettles = 0
var firstBroken: String?
for _ in 0..<5_000 {
    var g = Glue()
    var log: [String] = []
    var previousGate = g.gate
    for _ in 0..<(20 + rng.int(40)) {
        let e = rng.int(14)
        let arrived = rng.int(3) == 0 ? previousGate : g.gate     // a message that arrived a moment ago
        switch e {
        case 0: previousGate = g.gate; g.gateChanges(to: readings[rng.int(3)]); log.append("gate \(g.gate)")
        case 1: g.runJob(); log.append("job")
        case 2: let w = UInt32(1 + rng.int(4)); g.devicePick(.window(w), arrived: arrived); log.append("pick \(w) (arrived \(arrived))")
        case 3: g.devicePick(.desktop, arrived: arrived); log.append("pick desktop")
        case 4: g.restart(); log.append("restart")
        case 5: g.finishSelect(); log.append("finish")
        case 6: g.runJob(); log.append("job")
        case 7: let w = UInt32(1 + rng.int(4)); g.windowCloses(w); log.append("close \(w)")
        case 8: let w = UInt32(1 + rng.int(4)); g.windowAppears(w); log.append("open \(w)")
        case 9: let w = UInt32(5 + rng.int(2)); g.deviceLaunch(w, arrived: arrived); log.append("launch \(w)")
        case 10: if rng.int(3) == 0 { g.deviceLeaves(); log.append("leave") } else { g.deviceJoins(); log.append("join") }
        case 11: g.devicePick(.none, arrived: arrived); log.append("pick none")
        case 12: g.switchChanges(to: !g.switchOn); log.append("switch \(g.switchOn ? "on" : "off")")
        default: g.settle(); log.append("settle")
        }
        if !g.refusedPicks.isEmpty { refusedSeen += 1 }
    }
    // Settle with the gate as it is now.
    g.jobs.append(.lockChanged); g.settle()
    if let v = g.settledViolation { g.violations.append(v) }
    if g.gate.locked { lockedSettles += 1 }
    if g.view { viewSettles += 1 }
    // Then unlock and settle: what was remembered, if listed with a device left, streams.
    let remembered = g.restore.comesBack
    let wasLocked = g.gate.locked
    let placeholderAtUnlock = g.placeholder
    g.gateChanges(to: .unlocked); g.settle()
    if let v = g.settledViolation { g.violations.append(v) }
    if wasLocked, let w = remembered, g.listed.contains(w), g.devices > 0, placeholderAtUnlock, g.active != .window(w) {
        g.violations.append("window \(w) did not come back (active \(g.active))")
    }
    if wasLocked, let w = remembered, g.active == .window(w) { returned += 1 }
    sessionsRun += 1
    if !g.violations.isEmpty {
        sessionsBroken += 1
        if firstBroken == nil { firstBroken = g.violations.joined(separator: "; ") + " after " + log.joined(separator: ", ") }
    }
}
check(sessionsBroken == 0, "\(sessionsRun) random sessions: no window starts while the gate reads locked and the display only where the rule lets it (a locked screen), a locked Mac settles on the placeholder or the lock screen, the remembered window comes back"
      + (firstBroken.map { ": \($0)" } ?? ""))
check(viewSettles > 300, "the random sessions settle in the off-console view: \(viewSettles)")
check(returned > 150 && lockedSettles > 1_000 && refusedSeen > 1_000,
      "the random sessions reach what they test: \(returned) windows came back after an unlock, \(lockedSettles) settled locked, \(refusedSeen) steps after a refused pick")

print("\(checks - failures) of \(checks) checks passed")
exit(failures == 0 ? 0 : 1)
