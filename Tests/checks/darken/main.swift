// DarkenPolicy (Sources/SillHost/DarkenPolicy.swift; docs/privacy-mode-plan.md, part 2): this Mac's screens dark while a
// device uses it (issues #133 and #323), compiled with StreamProtocol's sources, HostConfig.swift and PrivacyPolicy.swift
// as one module (module.txt).
//
//   Tests/checks/darken/run.sh             compile and run the check
//   Tests/checks/darken/run.sh --mutants   one-line mutants of DarkenPolicy.swift (and five of PrivacyPolicy.swift's
//                                          switches and route); each must fail it
//
// What it checks: the constants (the lock's wait and confirmation shared, the windows under the lock screen); the probe
// G0's measurements (the black windows' level and opacity); rule 7's events (which count, which are Sill's own); the
// Settings switches as the scope; rule 14, who darkens (Sill.app itself alone, the lock's rule
// PrivacyPolicy.locksForReal; the dry run's words for everything else); rule 13's screens (through
// DesktopDisplays.role's real identities); rule 2's sessions that darken; rule 1, off
// (nothing ever); rules 3 and 5, the dark and its raise at a connect (its line, the hint, the order); rule 6, the wait
// (its line, a return, its boundary, two sessions, a move, a move home, a test host's shorter wait) and the hold for the
// lock when the same departure started the lock's wait (held while the lock is under way, never past its bound, never
// for a departure that left a session behind); rule 6 as Noah asked on 2026-11-24 (run 6): Settings' wait, 5 s by
// default or 30 s, its hint, a key or click after the last device left lighting the screen at once and locking nothing
// unless a lock follows, a device back inside the wait, two devices of which one leaves, the hold still bounded by the
// lock's own wait; rule 15, the pointer (hidden after the black is up on an unlocked Mac, shown for the lock screen and
// another user, before every way the black comes down, never with its switch off); rule 4, under the lock screen and
// its fallback; rule 7, a key, a click and
// the pointer on the dark Mac (the lock asked once per confirmation, its confirmation, a lock that does not show or
// cannot be made, the hint's wording and pace, Sill's own events, a locked Mac); rule 8, taken back (the Mac's own unlock
// and the device's, the window, off console, until every session has left or a switch changes); rule 9, the switches;
// rule 11, a quit; rule 12, the watchdog's decisions and its reopening; rule 13's count; the TEST ONLY hooks; every word
// (the log's, the hint's, the watchdog's, Settings'); both rules
// together, scripted (part 1's three switches and each session's route: a visit away and one at home under only after a
// device away, a device at home left behind, a move home, a switch turned on or off during the waits, the display left
// on); then a model of the coordinator's glue running this rule beside the lock's (PrivacyPolicy, its three switches,
// each session's route given to it as the server orders the callbacks) through 20,000 seeded random sessions against
// the invariants:
//   I1 the windows are up exactly when the rule says (`up` == `shouldBeUp` after every event), and always while a
//      session that darkens is connected with the switch on, a screen, no quit, not taken back, and (under the lock
//      screen, or unlocked);
//   I2 never up with the switch off, while quitting or with no screen;
//   I3 never up longer than the longer of the wait and the lock's wait + `lockConfirm` + the slack, plus one lock asked
//      at a key (`lockConfirm`) and a tick, once no session that darkens is connected (R0: the screen never stays black);
//   I4 a lock only at a person's key or click on the dark, unlocked Mac with keys locking, never while quitting, taken
//      back, or within `lockConfirm` of the last;
//   I5 taken back only by an unlock with no paired device's input at the locked screen in the window before it, and
//      cleared once no session is connected or a switch of darkening changes;
//   I6 `raise` and `lift` alternate, and the glue's windows follow them;
//   I7 Sill's own (tagged) input never does anything;
//   I8 the dark never lifts while the lock its departure started is still under way, within the hold's bound (the lock's
//      own line says whether its wait started with that departure: Only after a device away from home lets a visit
//      at home go);
//   I9 at a connect that darkens, `raise` comes from the session count, before the glue declares the display wake;
//   I10 a hold begins only for a departure that left no session with the lock's switch on, nothing since ending that,
//      while the lock's rule has its wait or a confirmation under way;
//   I11 the glue's pointer is hidden exactly while the black is up, the Mac reads unlocked and Hide the pointer too is on:
//      hidden only after a raise, shown before every lift, never hidden after a quit;
//   I12 a person's key or click in a wait with no lock to follow lights the screen at once and asks no lock, and never
//      while the lock its departure started is under way;
//   I13 rule 15's renewal (run 7): the pointer's hide made again only while the glue has it hidden; after the displays
//      changed, a step or Sill's warp always, whatever it reads; at a look only when it reads as showing and at most
//      `lookTries` looks in a row, the next saying once in a raise that it still shows; each renewal's line once per
//      cause and read in a raise.
//   (I14 to I16 are run 9's, said where they are checked.)
//   I17 Wait before locking (2026-12-08): the lock never comes sooner than its choice after a device that left, nor than
//      a drop's wait after a dropped connection (each departure told to the lock before its count, as the glue does).
// Wait before locking beside the darkening (2026-12-08): every combination of the two waits, a leave or a drop and the
// drop's cover, scripted (the lock at its wait, never lit before the lock shows, a drop back within 30 s neither).
// Rule 15, renewed (run 7; Noah, 2026-11-26: the pointer showed on the black after his iPhone stepped to a Virtual
// Desktop and back): its causes, their keys and words, the constants, the cases scripted, and the test file's words.
import Foundation

var checks = 0, failures = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String) {
    checks += 1
    if ok { print("ok   \(what())") } else { failures += 1; print("FAIL \(what())") }
}
func same<T: Equatable>(_ got: T, _ want: T, _ what: String) {
    check(got == want, got == want ? what : "\(what): got \(got), want \(want)")
}

typealias D = DarkenPolicy
typealias A = DarkenPolicy.Action
typealias W = DarkenPolicy.Words
typealias PW = PrivacyPolicy.Words
/// Settings' long wait, the lock's own (30 s): the cases written before run 6 use it, and the defaults' cases the short.
let G = HostConfig.DarkenWait.long.seconds
let S = HostConfig.DarkenWait.short.seconds

func lines(_ a: [A]) -> [String] { a.compactMap { if case .line(let l) = $0 { return l } else { return nil } } }
func hints(_ a: [A]) -> [D.Hint] { a.compactMap { if case .hint(let h, _) = $0 { return h } else { return nil } } }
func pointers(_ a: [A]) -> [Bool] { a.compactMap { if case .pointer(let h) = $0 { return h } else { return nil } } }
/// The cases written before run 9 (2026-11-29) without run 9's two actions, the clicks the black takes and the unlock told to
/// #402's lock, which run 9's own cases check: their expectations stay as they were written.
func old(_ a: [A]) -> [A] {
    a.filter { if case .clicks = $0 { return false }; if case .unlockedHere = $0 { return false }; return true }
}

/// A state with `screens` screens and the Mac read unlocked, nothing connected. The cases written before run 6 run with
/// the long wait and the pointer's switch off (their actions as they were); `pointer` and `wait` choose.
func make(_ scope: HostConfig.Darken = .away, keysLock: Bool = true, lock: Bool = false, under: Bool = true,
          screens: Int = 1, wait: Double = G, pointer: Bool = false, lockGrace: Double = D.lockGrace,
          coversDrops: Bool = true, voiceOverLocks: Bool = true) -> D.State {
    var s = D.State(scope: scope, keysLock: keysLock, lockAfterSession: lock, wait: wait, hidesPointer: pointer, coversDrops: coversDrops,
                    voiceOverLocks: voiceOverLocks, lockGrace: lockGrace, underLockScreen: under)
    _ = s.screens(screens, at: 0)
    _ = s.reading(.unlocked, at: 0)
    return s
}

// MARK: - The constants

same(D.lockGrace, PrivacyPolicy.grace, "the hold's bound is the lock's own wait")
same(D.lockGrace, 30, "the lock's wait is 30 s")
same(HostConfig.DarkenWait.allCases.map(\.rawValue), [5, 30], "Settings' two waits: 5 and 30 seconds")
same(HostConfig.DarkenWait.long.seconds, D.lockGrace, "the long one is the lock's own wait")
same(HostConfig.standard.darkenWait, .short, "5 s by default (Noah, 2026-11-24: 30 s was too long)")
same(HostConfig.app.darkenWait, .short, "in Sill.app too")
check(HostConfig.standard.darkenHidesPointer && HostConfig.app.darkenHidesPointer, "the pointer hidden by default (Noah, 2026-11-24)")
do {
    let d = D.State(scope: .away, keysLock: true, lockAfterSession: false)
    check(d.wait == S && d.hidesPointer && d.lockGrace == D.lockGrace && !d.pointerHidden,
          "the rule's defaults are Settings': the short wait, the pointer hidden, the lock's own bound, nothing hidden yet")
}
same(D.lockConfirm, PrivacyPolicy.lockConfirm, "a lock asked at a key has the lock's 3 s to show")
same(D.remoteUnlockWindow, 10, "an unlock is the device's if it typed at the lock screen in the 10 s before")
check(D.remoteUnlockWindow > 2 + 2, "the window covers the gate's 2 s settle and the typing")
same(D.hintFor, 10, "the hint shows for 10 s")
same(D.hangLimit, 10, "the watchdog waits 10 s")
same(D.relaunchSpacing, 600, "Sill reopens at most once in 10 minutes")
check(D.eventTag != 0 && D.eventTag != 1 && D.eventTag != -1, "the tag is no value a person's hardware or a default sets")
check(D.tick > 0 && D.tick * 2 <= D.lockConfirm, "the tick looks at least twice within a confirmation")
check(D.holdSlack >= 2 * D.tick, "the hold's slack covers the two rules' ticks")
check(D.staysUnderLockScreen, "the black windows sit under the lock screen (the probe G0 found a level for it)")
same(D.beat, 1, "the main actor beats once a second while dark: the watchdog's beat and the pointer's look (rule 15, renewed)")
check(D.hangLimit >= 10 * D.beat, "the watchdog waits ten beats")
same(D.lookTries, 2, "the look hides the pointer again at most twice in a row")
same(D.displaysSettle, 0.25, "the pointer's hide made again once the displays have been still 0.25 s")
check(D.displaysSettle > 0 && D.displaysSettle < D.beat, "sooner than the next look")

// MARK: - The probe G0 (2026-11-23): the black windows' level and opacity

same(D.probeHidden, [996, 101, 23, 20, 19, 14, 2], "what G0 saw stay behind the black: Force Quit, the volume indicator, a notification and Spotlight, Mission Control and the Dock")
same(D.probeSameLevel, 1000, "the screen saver's level, where another app's window was listed in front of the black")
same(D.probeLockScreen, [2001, 2004], "the lock screen's layers, in front of the black")
same(D.assistiveLevel, 1500, "kCGAssistiveTechHighWindowLevel, the highest level macOS names under the lock screen")
check(D.levelFits(D.windowLevel), "the black windows' level fits what G0 measured")
same(D.windowLevel, 1501, "one above the assistive level")
check(D.probeHidden.allSatisfy { $0 < D.windowLevel }, "above everything G0 saw stay hidden")
check(D.windowLevel > D.probeSameLevel && D.windowLevel > D.assistiveLevel, "above every named level under the lock screen: no other app's window ties with it")
check(D.probeLockScreen.allSatisfy { D.windowLevel < $0 } && D.windowLevel <= D.probeLockScreen.min()! - 500,
      "under the lock screen, 500 below it at least, so a person at the Mac always sees it")
check(!D.levelFits(1000), "not the screen saver's level (#184's): another app's window can be ordered in front of it there")
check(!D.levelFits(1500), "not the assistive level: its windows (spoken text's captions, hover text) could show over the black")
check(D.levelFits(1501) && D.levelFits(2000), "anything above 1500 and under the lock screen fits")
check(!D.levelFits(2001) && !D.levelFits(2004) && !D.levelFits(2_147_483_628), "never at or over the lock screen (the shielding level, S3, covered it)")
check(!D.levelFits(996) && !D.levelFits(0), "never with the Force Quit window or ordinary windows")
check(D.windowOpaque, "opaque, as #184's: G0's S2 (not opaque) drew no differently")

// MARK: - Rule 7: which events are this Mac's own, and which Sill posted (G0's step 4)

same(D.localKind(eventType: 10), .key, "a key down is a key")
for t in [1, 3, 25] { same(D.localKind(eventType: t), .click, "mouse button down \(t) is a click") }
for t in [5, 6, 7, 27, 22] { same(D.localKind(eventType: t), .move, "pointer move, drag or scroll \(t) only shows the hint") }
for t in [2, 4, 26, 11, 12, 0, 9, 14, 18, 29, 30, 31, 32] { same(D.localKind(eventType: t), nil, "event type \(t) counts for nothing (an up, a modifier alone, a gesture, anything else)") }
same(Set(D.watchedEventTypes), Set((0..<64).filter { D.localKind(eventType: $0) != nil }), "the observer asks for exactly the events that count")
same(D.watchedEventTypes.count, Set(D.watchedEventTypes).count, "each once")
same(D.eventTag, 0x5349_4C4C_5052_5631, "the tag G0 saw kept in the global monitor (0x53494C4C50525631)")
check(D.ownEvent(userData: D.eventTag, sourcePID: 0, ownPID: 500), "the tag alone: Sill's own (an event a helper of Sill's might post)")
check(D.ownEvent(userData: 0, sourcePID: 500, ownPID: 500), "this process as the source alone: Sill's own (G0: a posted event names its poster)")
check(!D.ownEvent(userData: 0, sourcePID: 0, ownPID: 500), "a person's hardware (G0: process 0, no tag) is a person's")
check(!D.ownEvent(userData: 0, sourcePID: 777, ownPID: 500), "another app's posted event is a person's (someone at the Mac runs it)")
check(!D.ownEvent(userData: 0x1234, sourcePID: 0, ownPID: 500) && !D.ownEvent(userData: D.eventTag &+ 1, sourcePID: 0, ownPID: 500),
      "another tag is not Sill's")

// MARK: - Settings › Devices: the two switches as the scope

same(D.scope(on: false, onlyAway: true), .off, "off, only away remembered: off")
same(D.scope(on: false, onlyAway: false), .off, "off, whenever remembered: off")
same(D.scope(on: true, onlyAway: true), .away, "on, only while a device is away from home")
same(D.scope(on: true, onlyAway: false), .any, "on, whenever a device is connected")

// MARK: - Rule 14: only Sill.app itself darkens (the review of PR #400, follow-up 1)

check(D.darkensForReal(synthetic: false, bundled: true), "Sill.app itself: its own black windows, watch and lock")
check(!D.darkensForReal(synthetic: false, bundled: false),
      "the bare SillMenuBar binary and the CLI (not bundled), even without --synthetic: the dry run")
check(!D.darkensForReal(synthetic: true, bundled: true), "Sill.app with --synthetic: the dry run")
check(!D.darkensForReal(synthetic: true, bundled: false), "a test host: the dry run")
for synthetic in [false, true] {
    for bundled in [false, true] {
        same(D.darkensForReal(synthetic: synthetic, bundled: bundled), PrivacyPolicy.locksForReal(synthetic: synthetic, bundled: bundled),
             "the lock's rule, synthetic \(synthetic), bundled \(bundled): whatever darkens for real locks for real, and nothing else")
    }
}

// MARK: - Rule 13: the screens to cover

typealias DD = DesktopDisplays
let builtIn = D.Display(id: 1, vendor: 0x610, product: 0xA050, width: 1512, height: 982)
let dell = D.Display(id: 2, vendor: 0x10AC, product: 0x4205, width: 2560, height: 1440)
let stage = D.Display(id: 3, vendor: DD.sillVendor, product: DD.stageProduct, width: 1920, height: 1080)
let sillDesktop = D.Display(id: 4, vendor: DD.sillVendor, product: DD.desktopProduct, width: 2732, height: 2048)
let standIn = D.Display(id: 5, vendor: 0x756e6b6e, product: 0x76697274, width: 1920, height: 1080)
let gone = D.Display(id: 6, vendor: DD.noMonitor, product: DD.noMonitor, madeByStage: true, width: 1920, height: 1080)
same(D.screens([builtIn, dell]), [1, 2], "the Mac's own panel and a monitor are covered, in the order given")
same(D.screens([dell, builtIn]), [2, 1], "the order is the caller's")
same(D.screens([stage, sillDesktop, standIn, gone]), [], "never Sill's stage or Desktop display, macOS's stand-in, or a display the stage made that has gone")
same(D.screens([stage, dell, sillDesktop]), [2], "a monitor beside Sill's displays")
same(D.screens([D.Display(id: 7, vendor: 0x10AC, product: 1, width: 0, height: 900), D.Display(id: 8, vendor: 0x10AC, product: 1, width: 900, height: 0)]),
     [], "a zero-size display is not covered")
same(D.screens([]), [], "no display, nothing to cover")
same(D.screens([D.Display(id: 9, vendor: DD.sillVendor, product: 9, width: 100, height: 100)]), [9],
     "another display with Sill's vendor number but neither of its products is a screen (DesktopDisplays.role's rule)")

// MARK: - Rule 2: which sessions darken

check(!D.counts(.off, away: true) && !D.counts(.off, away: false), "off: no session darkens")
check(D.counts(.away, away: true) && !D.counts(.away, away: false), "only away: a session away from home, not one at home")
check(D.counts(.any, away: true) && D.counts(.any, away: false), "whenever: every session")

// MARK: - Rule 1: off, nothing ever

do {
    var s = make(.off, lock: true)
    var all: [A] = []
    all += s.sessions(away: 1, home: 1, at: 1)
    all += s.local(.key, tagged: false, at: 2)
    all += s.reading(.screenLocked, at: 3)
    s.deviceInputAtLockedScreen("iPad", at: 3.5)
    all += s.reading(.unlocked, at: 4)
    all += s.sessions(away: 0, home: 0, at: 5)
    all += s.tick(at: 40, lockHolds: true)
    all += s.screens(2, at: 41)
    all += s.screens(0, at: 42)
    all += s.screens(1, at: 43)
    all += s.switched(scope: .off, keysLock: false, lockAfterSession: false, at: 44)
    all += s.called(.unavailable("x"), at: 45)
    same(all, [], "with darkening off nothing happens and nothing is said, whatever comes")
    check(!s.up && !s.pending, "and nothing is up or waiting")
}

// MARK: - Rules 3 and 5: dark while a session that darkens is connected; up at its connect

do {
    var s = make(.away)
    same(s.sessions(away: 0, home: 1, at: 1), [], "only away: a device at home connects, nothing changes")
    let a = s.sessions(away: 1, home: 1, at: 2)
    same(a, [.raise, .line(W.dark(.away, screens: 1)), .hint(.lock, until: 2 + D.hintFor)],
         "a device away from home connects: up first, then its line and the hint for 10 s (rule 5: the glue calls this before the wake)")
    same(lines(a), ["Privacy: this Mac’s screen is dark while a device away from home is connected (1 display)."], "the dark's line")
    check(s.up && !s.pending, "up, nothing waits on the clock")
    same(s.sessions(away: 2, home: 1, at: 3), [], "a second device away: nothing new")
    same(s.sessions(away: 1, home: 1, at: 4), [], "one of two away leaves: still dark, no line")
}
do {
    var s = make(.any, screens: 2)
    let a = s.sessions(away: 0, home: 1, at: 1)
    same(a.first, .raise, "whenever connected: a device at home darkens too, up first")
    same(lines(a), ["Privacy: this Mac’s screen is dark while a device is connected (2 displays)."], "its line, two displays")
}
do {
    var s = make(.any, screens: 0)
    same(s.sessions(away: 1, home: 0, at: 1), [], "no screen to cover (#200's Mac with Sill's display only): nothing goes up")
    let a = s.screens(1, at: 2)
    same(a.first, .raise, "a screen appears while a device is connected: up")
    same(lines(a), [W.dark(.any, screens: 1)], "with the dark's line")
}
do {
    var s = make(.any)
    _ = s.sessions(away: 0, home: 1, at: 1)
    same(s.screens(2, at: 2), [], "a second screen while up: nothing for the rule (the glue covers it)")
    let a = s.screens(0, at: 3)
    same(a, [.line(W.noScreen), .lift], "every screen gone: down, with its line")
    same(s.screens(1, at: 4).first, .raise, "and up again when one comes back")
}
do {
    // A move: the new connection registers before the old one leaves.
    var s = make(.away)
    _ = s.sessions(away: 1, home: 0, at: 1)
    same(s.sessions(away: 2, home: 0, at: 2) + s.sessions(away: 1, home: 0, at: 2.1), [], "a move away to away: nothing")
    // A move home: under "only away" the device no longer darkens; the wait runs as for a departure.
    _ = s.sessions(away: 1, home: 1, at: 3)
    let a = s.sessions(away: 0, home: 1, at: 3.1)
    same(a, [.line(W.lastLeft(G, keyLights: true)), .hint(.left(30), until: 3.1 + D.hintFor)],
         "a move home: the last device away has gone; the screen stays dark for the wait, and says when it comes back")
    check(s.up && s.waitingSince == 3.1 && !s.lockFollows, "up, waiting, and no lock follows (a session is still connected)")
}

// MARK: - Rule 6: the wait, and the hold for the lock

do {
    var s = make(.away)
    _ = s.sessions(away: 1, home: 0, at: 1)
    same(s.sessions(away: 0, home: 0, at: 10),
         [.line("Privacy: the last device left; this Mac’s screen stays dark for 30 s in case it comes back, or until a key or click on it."),
          .hint(.left(30), until: 20), .clicks(taken: true)],
         "the last device leaves (Settings' long wait): its line, still up, the hint says when it comes back, and (run 9) no device "
         + "left to click, the black takes the Mac's own clicks")
    check(s.up && s.pending && s.waitingSince == 10, "up and waiting")
    same(s.tick(at: 39.9, lockHolds: false), [], "29.9 s later: still dark")
    same(s.tick(at: 40, lockHolds: false), [.line("Privacy: this Mac’s screen is lit again."), .clicks(taken: false), .lift],
         "30 s later: lit again, the clicks let through first")
    check(!s.up && !s.pending, "down, nothing waits")
    same(s.tick(at: 41, lockHolds: false), [], "nothing after")
}
do {
    var s = make(.away)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.sessions(away: 0, home: 0, at: 10)
    same(s.sessions(away: 1, home: 0, at: 25), [.line("Privacy: a device came back; this Mac’s screen stays dark."), .clicks(taken: false)],
         "a device back within the wait (its hint gone by then): one line, no second raise, and every click goes through again")
    check(s.up && !s.pending, "up, the wait over")
    same(s.tick(at: 41, lockHolds: false), [], "the old wait's end changes nothing")
}
do {
    var s = make(.away, wait: 5)
    _ = s.sessions(away: 1, home: 0, at: 1)
    same(lines(s.sessions(away: 0, home: 0, at: 2)), [W.lastLeft(5, keyLights: true)], "a shorter wait in its line")
    check(W.lastLeft(5, keyLights: true).contains(" 5 s "), "the line says 5 s")
    same(s.tick(at: 6.9, lockHolds: false), [], "before 5 s: dark")
    same(s.tick(at: 7, lockHolds: false).last, .lift, "at 5 s: lit")
}
do {
    // The same departure started the lock's wait: the dark holds while the lock is under way.
    var s = make(.away, lock: true)
    _ = s.sessions(away: 1, home: 0, at: 1)
    same(s.sessions(away: 0, home: 0, at: 10), [.line(W.lastLeft(G, keyLights: false)), .clicks(taken: true)],
         "with a lock to follow: the line says so, no hint (a key locks, as before), and the black takes the Mac's own clicks")
    check(s.lockFollows, "no session left with the lock on: the lock's wait started with this one")
    same(s.tick(at: 40, lockHolds: true), [.line(W.holding)], "the wait's end while the lock is under way: still dark, and the line says why")
    check(s.up && s.pending && s.holdingSince == 10, "held, since the departure")
    same(s.tick(at: 41.5, lockHolds: true), [], "the lock still being confirmed: dark")
    same(s.tick(at: 42, lockHolds: false), [.line(W.lit), .clicks(taken: false), .lift], "the lock decided: lit (under the lock screen)")
}
do {
    var s = make(.away, lock: true)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.sessions(away: 0, home: 0, at: 10)
    _ = s.tick(at: 40, lockHolds: true)
    same(s.tick(at: 43.9, lockHolds: true), [], "a lock that never decides: dark up to its bound")
    same(s.tick(at: 10 + D.lockGrace + D.lockConfirm + D.holdSlack, lockHolds: true).last, .lift,
         "and lit at the lock's wait + the confirmation + the slack, whatever the lock says (R0)")
}
do {
    var s = make(.away, lock: true)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.sessions(away: 0, home: 0, at: 10)
    same(s.tick(at: 40, lockHolds: false).last, .lift, "the lock's wait ended with no lock (locked already, no display): lit at once")
}
do {
    var s = make(.away, lock: true)
    _ = s.sessions(away: 1, home: 1, at: 1)
    _ = s.sessions(away: 0, home: 1, at: 10)
    check(!s.lockFollows, "a device at home still connected: the lock's wait has not started")
    same(s.tick(at: 40, lockHolds: true).last, .lift, "so the dark's end does not wait for a lock that is not this departure's")
}
do {
    var s = make(.away, lock: true)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.sessions(away: 0, home: 0, at: 10)
    _ = s.sessions(away: 0, home: 1, at: 12)
    check(!s.lockFollows, "a device at home joins during the wait: the lock's wait ended with it")
    _ = s.sessions(away: 0, home: 0, at: 20)
    check(!s.lockFollows, "and leaving again starts a later lock wait: not this one's")
    same(s.tick(at: 40, lockHolds: true).last, .lift, "the dark's end at 30 s does not hold for it")
}
do {
    var s = make(.away, lock: false)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.sessions(away: 0, home: 0, at: 10)
    check(!s.lockFollows, "the lock's switch off: no lock follows")
    same(s.tick(at: 40, lockHolds: true).last, .lift, "the dark's end never holds")
}
do {
    var s = make(.away, lock: true)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.sessions(away: 0, home: 0, at: 10)
    _ = s.tick(at: 40, lockHolds: true)
    same(s.sessions(away: 1, home: 0, at: 41), [.line(W.cameBack), .clicks(taken: false)], "a device back during the hold: dark goes on")
    check(s.up && s.holdingSince == nil && !s.pending, "no hold, nothing waits")
}

// MARK: - Rule 4: under the lock screen, and the fallback

do {
    var s = make(.away)
    _ = s.sessions(away: 1, home: 0, at: 1)
    same(s.reading(.screenLocked, at: 2), [], "under the lock screen: a lock changes nothing (the lock screen shows above)")
    check(s.up, "still up under it")
    same(s.reading(.offConsole, at: 3), [], "another user on the console: nothing (this session's windows are off the screen)")
}
do {
    var s = make(.away, under: false)
    _ = s.sessions(away: 1, home: 0, at: 1)
    same(s.reading(.screenLocked, at: 2), [.line("Privacy: this Mac is locked; the black lifts so its lock screen shows."), .lift],
         "fallback: a lock takes the black down so the person at the Mac sees the lock screen")
    s.deviceInputAtLockedScreen("iPad", at: 5)
    let a = s.reading(.unlocked, at: 6)
    same(a.first, .line(W.deviceUnlocked("iPad")), "the device's unlock: its line first")
    same(Array(a.dropFirst().prefix(2)), [.raise, .line(W.dark(.away, screens: 1))], "then the black up again")
    same(s.reading(.offConsole, at: 7), [.line(W.lockScreenShows), .lift], "fallback: off console, down too")
}
do {
    var s = D.State(scope: .any, keysLock: true, lockAfterSession: false, underLockScreen: false)
    _ = s.screens(1, at: 0)
    same(s.sessions(away: 0, home: 1, at: 1), [], "fallback: a reading not established yet: nothing up (it could be the lock screen)")
    same(s.reading(.unlocked, at: 2).first, .raise, "up once it reads unlocked")
    var u = D.State(scope: .any, keysLock: true, lockAfterSession: false)
    _ = u.screens(1, at: 0)
    same(u.sessions(away: 0, home: 1, at: 1).first, .raise, "under the lock screen: up before any reading")
}

// MARK: - Rule 7: someone at the Mac

do {
    var s = make(.away)
    _ = s.sessions(away: 1, home: 0, at: 1)
    let k = s.local(.key, tagged: false, at: 20)
    same(k, [.line("Privacy: locking this Mac: someone pressed a key or clicked on it."), .lock, .hint(.lock, until: 30)],
         "a key on the dark Mac: the lock, its line and the hint")
    check(s.pending && s.askedAt == 20, "its confirmation waits on the clock")
    same(s.local(.key, tagged: false, at: 20.5), [], "another key half a second later: no second lock, no hint (a second hasn't passed)")
    same(s.tick(at: 21.5, lockHolds: false), [.look], "the tick asks SessionLock to look while the lock is confirmed")
    same(s.reading(.screenLocked, at: 22), [], "the lock shows: confirmed, nothing more (the lock screen is above)")
    check(s.askedAt == nil && !s.pending && s.up, "nothing waits; still up under the lock screen")
    same(s.local(.key, tagged: false, at: 22.5), [], "a key at the locked Mac: the lock screen takes it")
    s.deviceInputAtLockedScreen("iPad", at: 24)
    same(s.reading(.unlocked, at: 26), [.line(W.deviceUnlocked("iPad")), .unlockedHere(false)],
         "the device typed the password: dark stays, and the lock is told it was a device's (run 9)")
    same(s.local(.click, tagged: false, at: 26.5), [.line(W.locking), .lock, .hint(.lock, until: 36.5)],
         "a click 6.5 s after the last lock asked: locks again")
}
do {
    var s = make(.away)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.local(.key, tagged: false, at: 10)
    same(s.local(.click, tagged: false, at: 12.9), [.hint(.lock, until: 22.9)], "within 3 s of the last ask: only the hint")
    same(s.tick(at: 12.95, lockHolds: false), [.look], "still being confirmed")
    let t = s.tick(at: 13, lockHolds: false)
    same(t, [.line("Privacy: couldn’t lock this Mac (it still read unlocked 3 s later); its screen now says to press Control-Command-Q."),
             .hint(.pass, until: 23)], "unlocked 3 s later: the failure's line, and the hint says ⌃⌘Q")
    check(s.keysPass && s.up, "keys pass from now on; still dark")
    same(s.local(.key, tagged: false, at: 20), [.hint(.pass, until: 30)], "a key after a failed lock: the ⌃⌘Q hint, no new lock")
    _ = s.reading(.screenLocked, at: 21)
    check(!s.keysPass, "a lock that shows (the person's ⌃⌘Q) lets keys lock again")
}
do {
    var s = make(.away)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.local(.key, tagged: false, at: 10)
    same(s.called(.made, at: 10.01), [], "the call made: the reading decides")
    let a = s.called(.unavailable(PW.unavailableLog), at: 10.02)
    same(a, [.line("Privacy: couldn’t lock this Mac (macOS has no SACLockScreenImmediate); its screen now says to press Control-Command-Q."),
             .hint(.pass, until: 20.02)], "no lock call on this macOS: its line, the ⌃⌘Q hint")
    same(s.called(.unavailable(PW.unavailableLog), at: 10.03), [], "answered once")
    same(s.tick(at: 13.5, lockHolds: false), [], "and no confirmation runs out after it")
}
do {
    var s = make(.away, keysLock: false)
    _ = s.sessions(away: 1, home: 0, at: 1)
    same(s.local(.key, tagged: false, at: 12), [.hint(.pass, until: 22)], "keys pass: a key only shows the ⌃⌘Q hint (it reaches the app)")
    same(s.local(.click, tagged: false, at: 12.5), [], "the hint at most once a second")
    same(s.local(.move, tagged: false, at: 13.1), [.hint(.pass, until: 23.1)], "a second later, again")
}
do {
    var s = make(.away)
    _ = s.sessions(away: 1, home: 0, at: 1)
    same(s.local(.move, tagged: false, at: 12), [.hint(.lock, until: 22)], "the pointer moved: only the hint, never a lock")
    same(s.local(.move, tagged: false, at: 12.5), [], "half a second later: nothing")
    same(s.local(.key, tagged: true, at: 14), [], "a key Sill posted (tagged): nothing")
    same(s.local(.click, tagged: true, at: 14), [], "a click Sill posted: nothing")
    same(s.local(.move, tagged: true, at: 30), [], "a move Sill posted: nothing")
}
do {
    var s = make(.away)
    same(s.local(.key, tagged: false, at: 1), [], "nothing connected, not dark: a key is nobody's business")
    _ = s.sessions(away: 0, home: 1, at: 2)
    same(s.local(.key, tagged: false, at: 3), [], "a device at home under only away: not dark, nothing")
    var o = make(.away)
    _ = o.sessions(away: 1, home: 0, at: 1)
    _ = o.reading(.offConsole, at: 2)
    same(o.local(.key, tagged: false, at: 3), [], "off console: nothing counts")
    _ = o.quit(at: 4)
    _ = o.reading(.unlocked, at: 5)
    same(o.local(.key, tagged: false, at: 6), [], "quitting: nothing counts")
}

do {
    // With a lock to follow, a key in the wait's last moments locks (as before run 6): the dark holds for that lock's
    // confirmation, then lifts if it did not show.
    var s = make(.away, lock: true)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.sessions(away: 0, home: 0, at: 1.5)
    same(s.local(.key, tagged: false, at: 31), [.line(W.locking), .lock, .hint(.lock, until: 41)], "a key half a second before the wait ends")
    same(s.tick(at: 31.5, lockHolds: false), [.look], "the wait over, its lock still being confirmed: still dark")
    check(s.up && s.waitingSince == nil && s.askedAt == 31, "held by that lock alone")
    same(old(s.tick(at: 34, lockHolds: false)), [.line(W.couldNotLock(W.stillUnlocked)), .line(W.lit), .lift],
         "the lock did not show within 3 s: its line, lit")
}
do {
    // A failed lock leaves keys passing until a lock shows or a switch of darkening changes.
    var s = make(.away)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.local(.key, tagged: false, at: 2)
    _ = s.called(.unavailable(PW.unavailableLog), at: 2.1)
    check(s.keysPass, "keys pass after the call was unavailable")
    _ = s.switched(scope: .any, keysLock: true, lockAfterSession: false, at: 3)
    check(!s.keysPass, "a switch of darkening changed: keys may lock again")
    same(s.local(.key, tagged: false, at: 6).dropLast(), [.line(W.locking), .lock], "and a key asks the lock again")
}

// MARK: - Rule 8: taken back

do {
    var s = make(.away)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.reading(.screenLocked, at: 5)
    same(old(s.reading(.unlocked, at: 8)), [.line("Privacy: unlocked on this Mac itself; its screen stays lit until every device has left."), .lift],
         "unlocked with nothing typed from a device (Touch ID, the password at the Mac): the Mac's own, lit")
    check(s.takenBack && !s.up, "taken back")
    same(s.sessions(away: 2, home: 0, at: 9), [], "another device away connects: still lit")
    same(s.local(.key, tagged: false, at: 10), [], "keys at the Mac do nothing now")
    same(s.sessions(away: 1, home: 0, at: 11), [], "one leaves: nothing (no wait while taken back)")
    same(s.sessions(away: 0, home: 0, at: 12), [], "the last leaves: no wait, nothing")
    check(!s.takenBack && !s.pending, "taken back ends when no session is connected")
    same(s.sessions(away: 1, home: 0, at: 13).first, .raise, "the next device away darkens it again")
}
do {
    var s = make(.away)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.reading(.screenLocked, at: 5)
    s.deviceInputAtLockedScreen("iPad (iPad14,1)", at: 6)
    same(old(s.reading(.unlocked, at: 16)), [.line("Privacy: unlocked from iPad (iPad14,1); this Mac’s screen stays dark.")],
         "unlocked 10 s after the device typed: the device's, dark")
    _ = s.reading(.screenLocked, at: 20)
    s.deviceInputAtLockedScreen("iPad", at: 21)
    same(old(s.reading(.unlocked, at: 31.01)), [.line(W.takenBack), .lift], "more than 10 s after: the Mac's own")
}
do {
    var s = make(.away)
    _ = s.sessions(away: 1, home: 0, at: 1)
    s.deviceInputAtLockedScreen("iPad", at: 2)
    _ = s.reading(.screenLocked, at: 3)
    same(old(s.reading(.unlocked, at: 4)), [.line(W.takenBack), .lift], "input from a device while unlocked is no witness for a later unlock")
}
do {
    var s = make(.away)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.reading(.screenLocked, at: 2)
    s.deviceInputAtLockedScreen("iPad", at: 3)
    _ = s.reading(.offConsole, at: 4)
    same(old(s.reading(.unlocked, at: 5)), [.line(W.takenBack), .lift], "back to the console from another user: always the Mac's own")
}
do {
    var s = make(.away)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.reading(.screenLocked, at: 2)
    s.deviceInputAtLockedScreen("iPad", at: 3)
    _ = s.reading(.unlocked, at: 4)
    _ = s.reading(.screenLocked, at: 5)
    same(old(s.reading(.unlocked, at: 6)), [.line(W.takenBack), .lift], "a device's input is used once: the next unlock is judged afresh")
}
do {
    var s = make(.away)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.reading(.screenLocked, at: 2)
    _ = s.reading(.unlocked, at: 3)
    let a = s.switched(scope: .away, keysLock: false, lockAfterSession: false, at: 4)
    same(a.first, .raise, "taken back, then a switch of darkening changes: dark again")
    check(!s.takenBack, "no longer taken back")
}
do {
    var s = make(.away)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.sessions(away: 0, home: 0, at: 2)
    _ = s.reading(.screenLocked, at: 3)
    same(old(s.reading(.unlocked, at: 4)), [.line(W.takenBackNone), .lift], "unlocked here during the wait: lit at once, no device kept")
    check(!s.pending && !s.takenBack, "the wait is over, and nothing is taken back")
    same(s.tick(at: 40, lockHolds: true), [], "and its end does nothing")
    same(s.sessions(away: 1, home: 0, at: 41).first, .raise, "the next device away darkens it as usual")
}
do {
    var s = make(.away)
    _ = s.reading(.screenLocked, at: 1)
    same(old(s.reading(.unlocked, at: 2)), [], "an unlock while not dark: nothing")
    check(!s.takenBack, "and nothing is taken back")
    same(W.deviceUnlocked("iPad\nPrivacy: forged"), "Privacy: unlocked from iPad Privacy: forged; this Mac’s screen stays dark.",
         "a device's name is one line (SafeText)")
    same(W.deviceUnlocked(nil), "Privacy: unlocked from a device; this Mac’s screen stays dark.", "no name: a device")
}

// MARK: - Rule 9: the switches

do {
    var s = make(.away)
    _ = s.sessions(away: 1, home: 0, at: 1)
    same(s.switched(scope: .off, keysLock: true, lockAfterSession: false, at: 2),
         [.line("Privacy: Darken this Mac’s screen is off; this Mac’s screen is lit again."), .lift], "off: lit at once")
    same(s.switched(scope: .away, keysLock: true, lockAfterSession: false, at: 3).first, .raise, "on with a device away: dark at once")
}
do {
    var s = make(.away)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.sessions(away: 0, home: 0, at: 2)
    same(old(s.switched(scope: .off, keysLock: true, lockAfterSession: false, at: 3)), [.line(W.switchedOff), .lift], "off during the wait: lit at once")
    check(!s.pending, "the wait cancelled")
}
do {
    var s = make(.away)
    _ = s.sessions(away: 0, home: 1, at: 1)
    same(s.switched(scope: .any, keysLock: true, lockAfterSession: false, at: 2).first, .raise, "only away → whenever, a device at home: dark")
    same(s.switched(scope: .away, keysLock: true, lockAfterSession: false, at: 3),
         [.line("Privacy: Darken this Mac’s screen changed, and no device it darkens for is connected; this Mac’s screen is lit again."), .lift],
         "whenever → only away, only a device at home: lit at once, no wait")
    check(!s.pending, "no wait")
}
do {
    var s = make(.away)
    _ = s.sessions(away: 1, home: 0, at: 1)
    same(s.switched(scope: .away, keysLock: false, lockAfterSession: false, at: 2), [.hint(.pass, until: 12)],
         "keys locking → passing while dark: the hint says ⌃⌘Q at once")
    same(s.local(.key, tagged: false, at: 13), [.hint(.pass, until: 23)], "and a key no longer locks")
    same(s.switched(scope: .away, keysLock: false, lockAfterSession: true, at: 14), [], "the lock's switch alone: nothing for the dark")
}
do {
    var s = make(.away, lock: true)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.sessions(away: 0, home: 0, at: 2)
    same(old(s.switched(scope: .away, keysLock: false, lockAfterSession: true, at: 3)), [.hint(.pass, until: 13)],
         "keys passing during the wait: the hint's new wording, and the wait goes on")
    check(s.pending && s.lockFollows, "still waiting, the lock still following")
    _ = s.switched(scope: .away, keysLock: false, lockAfterSession: false, at: 4)
    check(!s.lockFollows, "the lock's switch off: no lock follows")
    same(s.tick(at: 32, lockHolds: true).last, .lift, "so the wait's end lifts")
}

// MARK: - Rule 6 as Noah asked on 2026-11-24 (run 6): Settings' wait, and a key or click after the last device left

do {
    // The default: dark 5 s after the last device leaves, and the hint says so.
    var s = D.State(scope: .away, keysLock: true, lockAfterSession: false, hidesPointer: false)
    _ = s.screens(1, at: 0)
    _ = s.reading(.unlocked, at: 0)
    _ = s.sessions(away: 1, home: 0, at: 1)
    same(old(s.sessions(away: 0, home: 0, at: 10)), [.line(W.lastLeft(5, keyLights: true)), .hint(.left(5), until: 20)],
         "the last device leaves: dark 5 s by default, its line and the hint say so")
    same(s.tick(at: 14.9, lockHolds: false), [], "4.9 s later: still dark")
    same(old(s.tick(at: 15, lockHolds: false)), [.line(W.lit), .lift], "5 s later: lit")
}
do {
    // Settings' long wait chosen while dark, then the short one during the wait.
    var s = make(.away, wait: S)
    _ = s.sessions(away: 1, home: 0, at: 1)
    same(s.switched(scope: .away, keysLock: true, lockAfterSession: false, wait: G, at: 2), [], "the wait's choice alone while dark: nothing now")
    check(s.wait == G && s.up && !s.takenBack, "kept; not a switch of darkening")
    _ = s.sessions(away: 0, home: 0, at: 10)
    same(s.tick(at: 15, lockHolds: false), [], "30 s chosen: still dark 5 s after the departure")
    same(s.switched(scope: .away, keysLock: true, lockAfterSession: false, wait: S, at: 16), [], "switched to 5 s, 6 s into the wait: nothing at once")
    same(old(s.tick(at: 16.5, lockHolds: false)), [.line(W.lit), .lift], "lit at the next tick: the wait ends by the new choice")
    var l = make(.away, wait: S)
    _ = l.sessions(away: 1, home: 0, at: 1)
    _ = l.sessions(away: 0, home: 0, at: 10)
    _ = l.switched(scope: .away, keysLock: true, lockAfterSession: false, wait: G, at: 12)
    same(l.tick(at: 15, lockHolds: false), [], "switched to 30 s during a 5 s wait: still dark at 5 s")
    same(l.tick(at: 40, lockHolds: false).last, .lift, "lit 30 s after the departure")
}
do {
    // No lock to follow: a key or click lights the screen at once and locks nothing; a move only shows the wait's hint.
    var s = make(.away, wait: S)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.sessions(away: 0, home: 0, at: 10)
    check(s.lightsAtKey, "the wait with no lock to follow")
    same(s.local(.move, tagged: false, at: 10.5), [], "a move half a second after the departure's hint: nothing new")
    same(s.local(.move, tagged: false, at: 11.5), [.hint(.left(5), until: 21.5)], "a move a second later: the wait's hint again, never a light")
    same(s.local(.key, tagged: true, at: 12), [], "a key Sill posted: nothing")
    same(old(s.local(.key, tagged: false, at: 12.5)), [.line(W.litByKey), .lift], "a person's key: lit at once, nothing locks")
    check(!s.up && !s.pending && s.lastAsk == nil && !s.takenBack, "no wait, no lock asked, not taken back")
    same(s.tick(at: 15, lockHolds: false), [], "the wait's old end does nothing")
    let back = s.sessions(away: 1, home: 0, at: 16)
    same(back.first, .raise, "a device back after the key lit it: dark again at once")
    same(lines(back), [W.dark(.away, screens: 1)], "with the dark's line (its wait was over: nothing came back within it)")
    var c = make(.away, wait: S)
    _ = c.sessions(away: 1, home: 0, at: 1)
    _ = c.sessions(away: 0, home: 0, at: 10)
    same(old(c.local(.click, tagged: false, at: 11)), [.line(W.litByKey), .lift], "a click: the same")
    var p = make(.away, keysLock: false, wait: S)
    _ = p.sessions(away: 1, home: 0, at: 1)
    _ = p.sessions(away: 0, home: 0, at: 10)
    same(old(p.local(.key, tagged: false, at: 11)), [.line(W.litByKey), .lift], "keys passing: a key after the last device left lights it too")
    var k = make(.away, wait: S)
    _ = k.sessions(away: 1, home: 0, at: 1)
    _ = k.sessions(away: 0, home: 0, at: 10)
    _ = k.reading(.screenLocked, at: 11)
    same(k.local(.key, tagged: false, at: 12), [], "the Mac locked meanwhile: its lock screen takes the key")
}
do {
    // Lock this Mac when the last device leaves on: nothing changes. The black holds until the lock lands, whatever the
    // wait, and a key or click in that wait, or during the hold, locks at once.
    var s = make(.away, lock: true, wait: S)
    _ = s.sessions(away: 1, home: 0, at: 1)
    same(old(s.sessions(away: 0, home: 0, at: 10)), [.line(W.lastLeft(5, keyLights: false))], "no hint: a key locks")
    check(!s.lightsAtKey, "a lock follows")
    same(s.local(.key, tagged: false, at: 12), [.line(W.locking), .lock, .hint(.lock, until: 22)], "a key in the wait locks at once, as before")
    var h = make(.away, lock: true, wait: S)
    _ = h.sessions(away: 1, home: 0, at: 1)
    _ = h.sessions(away: 0, home: 0, at: 10)
    same(h.tick(at: 15, lockHolds: true), [.line(W.holding)], "the 5 s over while the lock's 30 s run: held, and the line says why")
    same(h.local(.click, tagged: false, at: 20), [.line(W.locking), .lock, .hint(.lock, until: 30)], "a click during the hold locks at once, as before")
    var b = make(.away, lock: true, wait: S)
    _ = b.sessions(away: 1, home: 0, at: 1)
    _ = b.sessions(away: 0, home: 0, at: 10)
    _ = b.tick(at: 15, lockHolds: true)
    same(b.tick(at: 43.9, lockHolds: true), [], "held up to the lock's bound (its own 30 s), not the dark's 5 s")
    same(old(b.tick(at: 10 + D.lockGrace + D.lockConfirm + D.holdSlack, lockHolds: true)), [.line(W.lit), .lift], "lit at it, whatever the lock says (R0)")
    var o = make(.away, lock: true, wait: S)
    _ = o.sessions(away: 1, home: 0, at: 1)
    _ = o.sessions(away: 0, home: 0, at: 10)
    _ = o.tick(at: 15, lockHolds: true)
    same(old(o.tick(at: 40.5, lockHolds: false)), [.line(W.lit), .lift], "lit at the lock's outcome")
    var g = make(.away, lock: true, wait: S, lockGrace: 3)
    _ = g.sessions(away: 1, home: 0, at: 1)
    _ = g.sessions(away: 0, home: 0, at: 10)
    same(old(g.tick(at: 15, lockHolds: false)), [.line(W.lit), .lift], "a lock's wait shorter than the dark's (a test host's), decided by then: lit at the dark's end")
}
do {
    // A device back inside the wait: dark goes on, and the wait's hint, still showing, says the Mac is in use again.
    var s = make(.away, wait: S)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.sessions(away: 0, home: 0, at: 10)
    same(old(s.sessions(away: 1, home: 0, at: 12)), [.line(W.cameBack), .hint(.lock, until: 20)], "a device back after 2 s: the line, the hint's words until it fades")
    check(s.up && !s.pending && !s.lightsAtKey, "no wait")
    same(s.local(.key, tagged: false, at: 13), [.line(W.locking), .lock, .hint(.lock, until: 23)], "a key now locks: a device is connected")
    var l = make(.away, lock: true, wait: S)
    _ = l.sessions(away: 1, home: 0, at: 1)
    _ = l.sessions(away: 0, home: 0, at: 5)
    same(old(l.sessions(away: 1, home: 0, at: 7)), [.line(W.cameBack)],
         "with a lock to follow (no wait's hint): the line alone, the connect's hint left as it is")
}
do {
    // Two devices, of which one leaves: no wait, and a key still locks.
    var s = make(.any, wait: S)
    _ = s.sessions(away: 1, home: 1, at: 1)
    same(s.sessions(away: 0, home: 1, at: 2), [], "one of two leaves: still dark, no wait, no hint")
    same(Array(s.local(.click, tagged: false, at: 3).dropLast()), [.line(W.locking), .lock], "a click locks: a device is still connected")
}
do {
    // Only away with a device at home left behind: no lock follows (a session is connected), so a key lights the screen.
    var s = make(.away, lock: true, wait: S)
    _ = s.sessions(away: 1, home: 1, at: 1)
    same(s.sessions(away: 0, home: 1, at: 2), [.line(W.lastLeft(5, keyLights: true)), .hint(.left(5), until: 12)],
         "the last device away leaves one at home: the wait with no lock to follow")
    same(s.local(.key, tagged: false, at: 3), [.line(W.litByKey), .lift], "a key lights it, and nothing locks")
}
do {
    // A lock asked at a key while connected, still being confirmed as the last device leaves: no light at a key then.
    var s = make(.away, wait: S)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.local(.key, tagged: false, at: 5)
    same(old(s.sessions(away: 0, home: 0, at: 6)), [.line(W.lastLeft(5, keyLights: false))], "no hint: a lock is under way")
    check(!s.lightsAtKey, "a key does not light it while that lock is confirmed")
    same(s.local(.key, tagged: false, at: 7), [.hint(.lock, until: 17)], "a key now: only the hint (one lock per confirmation)")
}

// MARK: - Rule 6, the Virtual Desktop first (2026-11-29: its wait, 5 s by default, ends with the dark's)
//
// Noah, 2026-11-29, about the Virtual Desktop's wait: "a choice in Settings of 5 or 30 seconds, with 5 as the default". With
// Darken this Mac's screen on at its own 5 s, both waits start at the same departure; macOS dims the screens as it removes
// a display. So the dark's end holds while Sill's own display goes (the coordinator's word, `sillDisplayGoes`), until the
// displays have been still (`displaysSettling`), at most `displaysHold`: never for a display change alone. Run 9's actions
// (the clicks, the unlock told to the lock) are left out here (`old`): its own cases beside the drop's read them.

same(D.displaysHold, 5, "the dark holds at most 5 s past its wait for Sill's own display to go")
same(D.displaysReport, 1, "macOS's changes of a display Sill made or removed are waited for a second")
check(D.displaysHold >= 3 + D.displaysReport + D.displaysSettle, "the hold covers the Virtual Desktop's spacing (3 s), macOS's changes and the settle")
same(W.holdingForDisplays, "Privacy: this Mac’s screen stays dark while the Virtual Desktop goes, until its displays settle.", "the hold's line")
do {
    // The last device leaves while it shows the Virtual Desktop: at the dark's end, its removal is due too.
    var s = make(.any, wait: S)
    _ = s.sessions(away: 0, home: 1, at: 1)
    _ = s.sessions(away: 0, home: 0, at: 10)
    same(old(s.tick(at: 14.5, lockHolds: false, sillDisplayGoes: true)), [], "before the wait's end: dark, whatever Sill's display does")
    same(old(s.tick(at: 15, lockHolds: false, sillDisplayGoes: true)), [.line(W.holdingForDisplays)],
         "the wait's end while Sill's display goes: still dark, and the line says why")
    check(s.up && s.pending && s.displaysHoldSince == 15 && s.waitingSince == nil, "held since the wait's end, the tick still running")
    same(old(s.tick(at: 15.5, lockHolds: false, sillDisplayGoes: true)), [], "its removal under way: dark")
    same(old(s.tick(at: 16, lockHolds: false, sillDisplayGoes: false, displaysSettling: true)), [], "gone, macOS's changes still coming: dark")
    same(old(s.tick(at: 16.5, lockHolds: false)), [.line(W.lit), .lift], "gone and the displays still: lit")
    check(!s.up && !s.pending && s.displaysHoldSince == nil, "down, nothing waits")
}
do {
    // Nothing of Sill's going at the wait's end: lit as before, whatever the displays do.
    var s = make(.any, wait: S)
    _ = s.sessions(away: 0, home: 1, at: 1)
    _ = s.sessions(away: 0, home: 0, at: 10)
    same(old(s.tick(at: 15, lockHolds: false, sillDisplayGoes: false, displaysSettling: true)), [.line(W.lit), .lift],
         "a display change alone at the wait's end: lit as before")
    // Bounded (R0): Sill's display still going 5 s past the wait: lit then.
    var b = make(.any, wait: S)
    _ = b.sessions(away: 0, home: 1, at: 1)
    _ = b.sessions(away: 0, home: 0, at: 10)
    _ = b.tick(at: 15, lockHolds: false, sillDisplayGoes: true)
    same(old(b.tick(at: 19.9, lockHolds: false, sillDisplayGoes: true, displaysSettling: true)), [], "4.9 s into the hold: dark")
    same(old(b.tick(at: 20, lockHolds: false, sillDisplayGoes: true, displaysSettling: true)), [.line(W.lit), .lift], "5 s into it: lit, whatever it says")
}
do {
    // The lock's hold comes first: a departure that started the lock's wait holds for the lock, not the display.
    var s = make(.any, lock: true, wait: S)
    _ = s.sessions(away: 0, home: 1, at: 1)
    _ = s.sessions(away: 0, home: 0, at: 10)
    same(old(s.tick(at: 15, lockHolds: true, sillDisplayGoes: true)), [.line(W.holding)], "the lock under way: its own hold and line")
    check(s.holdingSince == 10 && s.displaysHoldSince == nil, "the lock's hold, not the display's")
    var d = make(.any, lock: true, wait: S, lockGrace: 3)
    _ = d.sessions(away: 0, home: 1, at: 1)
    _ = d.sessions(away: 0, home: 0, at: 10)
    same(old(d.tick(at: 15, lockHolds: false, sillDisplayGoes: true)), [.line(W.holdingForDisplays)], "no lock under way by then: the display's hold")
}
do {
    // During the hold: a key or click lights it at once and locks nothing; a device back keeps it dark; a change of the
    // scope, or the Mac taken back, ends it.
    var k = make(.any, wait: S)
    _ = k.sessions(away: 0, home: 1, at: 1)
    _ = k.sessions(away: 0, home: 0, at: 10)
    _ = k.tick(at: 15, lockHolds: false, sillDisplayGoes: true)
    check(k.lightsAtKey, "the hold, as the wait: a key lights it")
    same(old(k.local(.key, tagged: false, at: 15.5)), [.line(W.litByKey), .lift], "a key during the hold: lit at once, nothing locks")
    check(!k.up && !k.pending && k.displaysHoldSince == nil && k.lastAsk == nil, "no hold, no lock asked")
    var b = make(.any, wait: S)
    _ = b.sessions(away: 0, home: 1, at: 1)
    _ = b.sessions(away: 0, home: 0, at: 10)
    _ = b.tick(at: 15, lockHolds: false, sillDisplayGoes: true)
    same(old(b.sessions(away: 0, home: 1, at: 15.5)), [.line(W.cameBack), .hint(.lock, until: 20)],
         "a device back during the hold: its line, and the hint still showing says the Mac is in use")
    check(b.up && b.displaysHoldSince == nil && !b.pending, "the hold over, the dark the device's")
    var o = make(.any, wait: S)
    _ = o.sessions(away: 0, home: 1, at: 1)
    _ = o.sessions(away: 0, home: 0, at: 10)
    _ = o.tick(at: 15, lockHolds: false, sillDisplayGoes: true)
    same(old(o.switched(scope: .away, keysLock: true, lockAfterSession: false, at: 15.5)), [.line(W.noneCounts), .lift],
         "a change of scope during the hold: lit at once")
    check(!o.pending && o.displaysHoldSince == nil, "and the hold forgotten")
    var t = make(.any, wait: S)
    _ = t.sessions(away: 0, home: 1, at: 1)
    _ = t.sessions(away: 0, home: 0, at: 10)
    _ = t.tick(at: 15, lockHolds: false, sillDisplayGoes: true)
    _ = t.reading(.screenLocked, at: 15.5)
    same(old(t.reading(.unlocked, at: 16)), [.line(W.takenBackNone), .lift], "unlocked on this Mac during the hold: lit, no device kept")
    check(!t.pending && t.displaysHoldSince == nil && !t.takenBack, "and the hold forgotten")
}

// MARK: - Rule 15: the pointer (Noah, 2026-11-24: "The cursor is still shown when darkened")

do {
    var s = make(.away, pointer: true)
    let a = s.sessions(away: 1, home: 0, at: 1)
    same(a, [.raise, .line(W.dark(.away, screens: 1)), .hint(.lock, until: 1 + D.hintFor), .pointer(hidden: true)],
         "a device away connects: up first, its line and the hint, then the pointer hidden (never over the desktop)")
    check(s.pointerHidden && s.shouldHidePointer, "hidden")
    same(s.sessions(away: 2, home: 0, at: 2), [], "a second device: nothing new")
    same(s.local(.move, tagged: true, at: 3), [], "Sill's own move: nothing")
    same(pointers(s.local(.move, tagged: false, at: 4)), [], "a person's move only shows the hint: the pointer stays hidden")
    same(s.reading(.screenLocked, at: 5), [.pointer(hidden: false)], "the lock screen over the black: the pointer shown for it")
    s.deviceInputAtLockedScreen("iPad", at: 6)
    same(old(s.reading(.unlocked, at: 7)), [.line(W.deviceUnlocked("iPad")), .pointer(hidden: true)], "the device's unlock: dark goes on, hidden again")
    same(s.reading(.offConsole, at: 8), [.pointer(hidden: false)], "another user on the console: shown")
    same(old(s.reading(.unlocked, at: 9)), [.line(W.takenBack), .lift], "back at the console (the Mac's own): lit, the pointer already shown")
    check(!s.pointerHidden && !s.up, "shown, lit")
}
do {
    var s = make(.away, wait: S, pointer: true)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.sessions(away: 0, home: 0, at: 10)
    check(s.pointerHidden, "hidden through the wait")
    same(old(s.tick(at: 15, lockHolds: false)), [.line(W.lit), .pointer(hidden: false), .lift], "the wait's end: shown before the black comes down")
    _ = s.sessions(away: 1, home: 0, at: 20)
    _ = s.sessions(away: 0, home: 0, at: 21)
    same(old(s.local(.key, tagged: false, at: 22)), [.line(W.litByKey), .pointer(hidden: false), .lift], "a key after the last device left: shown, then lit")
    same(s.sessions(away: 1, home: 0, at: 23).last, .pointer(hidden: true), "a device back: up, then hidden")
    same(s.switched(scope: .off, keysLock: true, lockAfterSession: false, at: 24), [.line(W.switchedOff), .pointer(hidden: false), .lift],
         "darkening off: shown, then lit")
}
do {
    var s = make(.away, pointer: true)
    _ = s.sessions(away: 1, home: 0, at: 1)
    same(s.switched(scope: .away, keysLock: true, lockAfterSession: false, hidesPointer: false, at: 2), [.pointer(hidden: false)],
         "Hide the pointer too turned off while dark: shown at once, the black stays")
    check(s.up && !s.hidesPointer, "still dark")
    same(s.switched(scope: .away, keysLock: true, lockAfterSession: false, hidesPointer: true, at: 3), [.pointer(hidden: true)], "on again: hidden at once")
    same(s.quit(at: 4), [.pointer(hidden: false), .lift, .line(W.quitting)], "a quit: shown, lit, then its line")
    check(!s.pointerHidden, "never left hidden")
    var t = make(.away, pointer: true)
    _ = t.sessions(away: 1, home: 0, at: 1)
    _ = t.reading(.screenLocked, at: 2)
    _ = t.reading(.unlocked, at: 3)
    check(t.takenBack && !t.up && !t.pointerHidden, "taken back at the Mac: lit, the pointer shown")
    same(t.switched(scope: .away, keysLock: true, lockAfterSession: false, hidesPointer: false, at: 4), [], "the pointer's switch while taken back: nothing")
    check(t.takenBack, "and it is no switch of darkening: still taken back")
}
do {
    var s = make(.away, pointer: true)
    _ = s.sessions(away: 1, home: 0, at: 1)
    same(s.screens(0, at: 2), [.line(W.noScreen), .pointer(hidden: false), .lift], "no screen left: shown, then down")
    same(s.screens(1, at: 3).last, .pointer(hidden: true), "a screen back: up, then hidden")
    var n = make(.away, pointer: false)
    var all: [A] = []
    all += n.sessions(away: 1, home: 0, at: 1)
    all += n.reading(.screenLocked, at: 2)
    n.deviceInputAtLockedScreen("iPad", at: 2.5)
    all += n.reading(.unlocked, at: 3)
    all += n.sessions(away: 0, home: 0, at: 4)
    all += n.tick(at: 40, lockHolds: false)
    check(all.contains(.raise) && all.contains(.lift), "a whole visit with Hide the pointer too off, dark and lit")
    same(pointers(all), [], "and the pointer never touched")
}
do {
    // Before the gate's first reading (under the lock screen, rule 4): up, the pointer left alone until it reads unlocked.
    var s = D.State(scope: .any, keysLock: true, lockAfterSession: false)
    _ = s.screens(1, at: 0)
    let a = s.sessions(away: 0, home: 1, at: 1)
    same(a.first, .raise, "up before any reading")
    same(pointers(a), [], "the pointer left alone while the console is not read yet")
    same(s.reading(.unlocked, at: 2), [.pointer(hidden: true)], "hidden once it reads unlocked")
    // The fallback (the black down at a lock): the pointer shown before it comes down.
    var f = make(.away, under: false, pointer: true)
    _ = f.sessions(away: 1, home: 0, at: 1)
    same(f.reading(.screenLocked, at: 2), [.line(W.lockScreenShows), .pointer(hidden: false), .lift], "fallback: shown, then down for the lock screen")
}

// MARK: - Rule 15, renewed (run 7; Noah, 2026-11-26: "the cursor shows on the Mac display when the Mac desktop is selected
// on iPhone", after it stepped to a Virtual Desktop Sill made and back)

typealias PC = DarkenPolicy.PointerCause
same(PC.allCases, [.displays, .step, .warp, .look], "four causes: the displays changed, a step, Sill's warp, the look")
same(PC.allCases.map(\.statsKey), ["priv.renewDisplays", "priv.renewStep", "priv.renewWarp", "priv.renewLook"],
     "each renewal counted by its cause's own key")
same(Set(PC.allCases.map(\.when)).count, 4, "and said in words of its own")
do {
    var s = make(.away, pointer: true)
    for c in PC.allCases { same(s.pointerCheck(c, showing: true), [], "\(c) with nothing dark: nothing, whatever it reads") }
    _ = s.sessions(away: 1, home: 0, at: 1)
    check(s.pointerHidden, "a device connects: hidden")
    same(s.pointerCheck(.displays, showing: false), [.renewPointer(.displays), .line(W.pointerRenewed(.displays, showing: false))],
         "the displays changed and it reads hidden: made again anyway (the window server keeps a hide per display), then its line")
    same(s.pointerCheck(.displays, showing: false), [.renewPointer(.displays)], "again: made again, its line said once")
    same(s.pointerCheck(.displays, showing: nil), [.renewPointer(.displays)], "nothing to read it (the dry run): made again, as when it reads hidden")
    same(s.pointerCheck(.displays, showing: true), [.renewPointer(.displays), .line(W.pointerRenewed(.displays, showing: true))],
         "it reads showing: made again, and the line says it was showing")
    same(s.pointerCheck(.step, showing: false), [.renewPointer(.step), .line(W.pointerRenewed(.step, showing: false))], "a step: made again")
    same(s.pointerCheck(.step, showing: true), [.renewPointer(.step), .line(W.pointerRenewed(.step, showing: true))], "a step that left it showing")
    same(s.pointerCheck(.warp, showing: nil), [.renewPointer(.warp), .line(W.pointerRenewed(.warp, showing: false))], "Sill's warp: made again")
    check(s.pointerHidden && s.up, "still hidden, still dark")
    same(s.pointerCheck(.look, showing: false), [], "a look that reads hidden: nothing (no show that could make it flash)")
    same(s.pointerCheck(.look, showing: nil), [], "a look with nothing to read: nothing")
    same(s.pointerCheck(.look, showing: true), [.renewPointer(.look), .line(W.pointerRenewed(.look, showing: true))],
         "a look that reads showing: hidden again, then its line")
    same(s.pointerCheck(.look, showing: true), [.renewPointer(.look)], "still showing a beat later: again, the line said once")
    same(s.pointerCheck(.look, showing: true), [.line(W.pointerStillShows)], "a third: no more renewals, once that it still shows")
    same(s.pointerCheck(.look, showing: true), [], "and nothing after")
    same(s.pointerCheck(.step, showing: true), [.renewPointer(.step)], "a step still makes it again")
    same(s.pointerCheck(.look, showing: false), [], "it reads hidden again")
    same(s.looksShowing, 0, "the look counts from zero")
    same(s.pointerCheck(.look, showing: true), [.renewPointer(.look)], "and acts again on the next that reads showing")
    same(s.pointerCheck(.look, showing: true), [.renewPointer(.look)], "twice")
    same(s.pointerCheck(.look, showing: true), [], "the line that it still shows said once in a raise")
}
do {
    // Never while the pointer is not Sill's to hide: the lock screen, another user, its switch off, the black down, a quit.
    var s = make(.away, pointer: true)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.reading(.screenLocked, at: 2)
    for c in PC.allCases { same(s.pointerCheck(c, showing: true), [], "the lock screen in front (the pointer shown for it): \(c) nothing") }
    s.deviceInputAtLockedScreen("iPad", at: 3)
    _ = s.reading(.unlocked, at: 4)
    same(s.pointerCheck(.look, showing: true).first, .renewPointer(.look), "the device's unlock: hidden again, the look acts")
    _ = s.reading(.offConsole, at: 5)
    for c in PC.allCases { same(s.pointerCheck(c, showing: true), [], "another user on the console: \(c) nothing") }
    _ = s.reading(.screenLocked, at: 5.6)
    s.deviceInputAtLockedScreen("iPad", at: 5.7)
    _ = s.reading(.unlocked, at: 6)
    _ = s.switched(scope: .away, keysLock: true, lockAfterSession: false, hidesPointer: false, at: 7)
    for c in PC.allCases { same(s.pointerCheck(c, showing: true), [], "Hide the pointer too turned off: \(c) nothing") }
    _ = s.switched(scope: .away, keysLock: true, lockAfterSession: false, hidesPointer: true, at: 8)
    same(s.pointerCheck(.step, showing: false).first, .renewPointer(.step), "on again: hidden again, a step makes it again")
    _ = s.screens(0, at: 9)
    for c in PC.allCases { same(s.pointerCheck(c, showing: true), [], "no screen left (the black down): \(c) nothing") }
    _ = s.screens(1, at: 10)
    _ = s.quit(at: 11)
    for c in PC.allCases { same(s.pointerCheck(c, showing: true), [], "after a quit: \(c) nothing") }
    var n = make(.away, pointer: false)
    _ = n.sessions(away: 1, home: 0, at: 1)
    for c in PC.allCases { same(n.pointerCheck(c, showing: true), [], "dark with Hide the pointer too off: \(c) nothing") }
}
do {
    // Each raise says each line again; the look counts from zero at each hide.
    var s = make(.away, wait: S, pointer: true)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.pointerCheck(.step, showing: false)
    _ = s.pointerCheck(.look, showing: true)
    _ = s.pointerCheck(.look, showing: true)
    same(s.pointerCheck(.look, showing: true), [.line(W.pointerStillShows)], "three looks that read showing")
    check(s.saidStillShows && s.renewalsSaid.count == 2, "two lines said and the one that it still shows")
    _ = s.sessions(away: 0, home: 0, at: 2)
    same(old(s.tick(at: 7, lockHolds: false)), [.line(W.lit), .pointer(hidden: false), .lift], "the wait's end: shown, lit")
    check(s.renewalsSaid.isEmpty && !s.saidStillShows, "the black down: nothing said any more")
    same(s.pointerCheck(.step, showing: true), [], "a step with the black down: nothing")
    _ = s.sessions(away: 1, home: 0, at: 8)
    same(s.pointerCheck(.step, showing: false), [.renewPointer(.step), .line(W.pointerRenewed(.step, showing: false))], "a new raise: the step's line again")
    same(s.pointerCheck(.look, showing: true), [.renewPointer(.look), .line(W.pointerRenewed(.look, showing: true))], "the look's too, from zero")
    same(s.pointerCheck(.look, showing: true), [.renewPointer(.look)], "a second")
    _ = s.reading(.screenLocked, at: 9)
    s.deviceInputAtLockedScreen("iPad", at: 9.5)
    _ = s.reading(.unlocked, at: 10)
    same(s.looksShowing, 0, "hidden anew in the same raise: the look counts from zero")
    same(s.pointerCheck(.look, showing: true), [.renewPointer(.look)], "and acts, its line already said in this raise")
    same(s.pointerCheck(.look, showing: true), [.renewPointer(.look)], "twice")
    same(s.pointerCheck(.look, showing: true), [.line(W.pointerStillShows)], "then once that it still shows")
    // The fallback (the black down at a lock, up again at the device's unlock) is a new raise.
    var f = make(.away, under: false, pointer: true)
    _ = f.sessions(away: 1, home: 0, at: 1)
    _ = f.pointerCheck(.displays, showing: true)
    _ = f.reading(.screenLocked, at: 2)
    f.deviceInputAtLockedScreen("iPad", at: 3)
    _ = f.reading(.unlocked, at: 4)
    same(f.pointerCheck(.displays, showing: true), [.renewPointer(.displays), .line(W.pointerRenewed(.displays, showing: true))],
         "fallback: down for the lock screen and up again, a new raise: the line again")
}

// MARK: - Run 9 (2026-11-29): PR #400's known defects 1, 3, 5, 6, 7, 12 and 13

func clickActions(_ a: [A]) -> [Bool] { a.compactMap { if case .clicks(let t) = $0 { return t } else { return nil } } }
func toldHere(_ a: [A]) -> [Bool] { a.compactMap { if case .unlockedHere(let h) = $0 { return h } else { return nil } } }

// The constants.
same(D.lookEvery, 0.1, "the look reads the pointer ten times a second while Sill has it hidden (known defect 13)")
check(D.lookEvery * 5 <= D.beat, "at least five looks a beat (it was one)")
same(D.leftWithin, 2, "a departure is a leave only if the device was heard within 2 s and its link drained (known defect 1)")
check(D.leftWithin >= 4 * 0.25, "more than four of a device's pings (it pings every 0.25 s)")
check(D.leftWithin < 4 && D.leftWithin < 8, "and less than the Mac's own drops (4 s at home, 8 s away)")
same(D.ownKeyQuiet, 2, "no key of Sill's own for 2 s before a key count's rise, or before VoiceOver starts, and it was a person's")
same(D.keyCountEvery, 0.25, "the key count read four times a second while dark")

// Rule 6, a dropped connection (known defect 1): StreamServer's Departure.
check(D.dropped(D.Departure(byMac: .silent, heardAgo: 8.5, stuckFor: 0)), "the Mac's own drop for silence is a drop")
check(D.dropped(D.Departure(byMac: .stalled, heardAgo: 0.2, stuckFor: 4)), "its drop for a stalled link is one, however recently it was heard")
check(D.dropped(D.Departure(byMac: .stalled, heardAgo: 0.2, stuckFor: 0)), "always")
check(!D.dropped(D.Departure(byMac: .cutOff, heardAgo: 30, stuckFor: 30)), "the Mac's own user's cut is a leave, whatever the link did")
check(!D.dropped(D.Departure(heardAgo: 0.3, stuckFor: 0)), "the device ended it while it talked and its link drained: a leave")
check(!D.dropped(D.Departure(heardAgo: 2, stuckFor: 2)), "2 s exactly: still a leave")
check(D.dropped(D.Departure(heardAgo: 2.01, stuckFor: 0)), "heard 2.01 s before: a drop (a crash's reset, a timeout)")
check(D.dropped(D.Departure(heardAgo: 0.3, stuckFor: 2.01)), "its sends stuck 2.01 s: a drop (it ended it because it no longer heard the Mac)")
do {
    var s = make(.away, wait: S)
    _ = s.sessions(away: 1, home: 0, at: 1)
    let a = s.sessions(away: 0, home: 0, dropped: true, at: 10)
    same(lines(a), [W.lastDropped(G, keyLights: true)], "a drop: its own line, dark for 30 s")
    check(W.lastDropped(G, keyLights: true).contains("connection dropped") && W.lastDropped(G, keyLights: true).contains(" 30 s "), "which says so")
    same(hints(a), [.left(30)], "the hint says the screen comes back within 30 seconds")
    check(s.waitDropped && s.runningWait == G, "the wait is the drop's")
    same(s.tick(at: 15, lockHolds: false), [], "5 s later (Settings' wait): still dark")
    same(s.tick(at: 39.9, lockHolds: false), [], "29.9 s later: still dark")
    same(s.tick(at: 40, lockHolds: false).last, .lift, "30 s later: lit")
    check(!s.waitDropped, "the drop's wait over")
}
do {
    var s = make(.away, wait: S)
    _ = s.sessions(away: 1, home: 0, at: 1)
    same(lines(s.sessions(away: 0, home: 0, dropped: false, at: 10)), [W.lastLeft(S, keyLights: true)], "a leave: Settings' 5 s")
    same(s.tick(at: 15, lockHolds: false).last, .lift, "lit 5 s later")
}
do {
    var s = make(.away, wait: S, coversDrops: false)
    _ = s.sessions(away: 1, home: 0, at: 1)
    same(lines(s.sessions(away: 0, home: 0, dropped: true, at: 10)), [W.lastLeft(S, keyLights: true)],
         "Stay dark 30 seconds if a connection drops off: a drop waits Settings' 5 s, said as a leave")
    same(s.tick(at: 15, lockHolds: false).last, .lift, "lit 5 s later")
}
do {
    var s = make(.away, wait: G)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.sessions(away: 0, home: 0, dropped: true, at: 10)
    check(s.runningWait == G, "Settings at 30 s: a drop waits 30 s too")
    same(s.tick(at: 40, lockHolds: false).last, .lift, "lit at 30 s")
}
do {
    var s = make(.away, wait: S)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.sessions(away: 0, home: 0, dropped: true, at: 10)
    same(lines(s.sessions(away: 1, home: 0, at: 20)), [W.cameBack], "back within the drop's wait: dark, as before")
    check(!s.waitDropped && s.up, "the drop forgotten")
    _ = s.sessions(away: 0, home: 0, dropped: false, at: 30)
    same(s.tick(at: 35, lockHolds: false).last, .lift, "and its next departure, a leave, waits 5 s")
}
do {
    var s = make(.away, wait: S)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.sessions(away: 0, home: 0, dropped: true, at: 10)
    _ = s.switched(scope: .away, keysLock: true, lockAfterSession: false, coversDrops: false, at: 12)
    same(s.tick(at: 15, lockHolds: false).last, .lift, "the drop's switch turned off during its wait: it ends by Settings' 5 s")
}
do {
    var s = make(.away, wait: S)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.sessions(away: 0, home: 0, dropped: true, at: 10)
    same(lines(s.local(.key, tagged: false, at: 11)), [W.litByKey], "a key during a drop's wait lights the screen at once, as in any wait")
}
do {
    var s = make(.away, lock: true, wait: S)
    _ = s.sessions(away: 1, home: 0, at: 1)
    same(lines(s.sessions(away: 0, home: 0, dropped: true, at: 10)), [W.lastDropped(G, keyLights: false)], "a drop with a lock to follow: said so")
    same(s.tick(at: 40, lockHolds: true), [.line(W.holding)], "and the hold for the lock as before")
}
do {
    var s = make(.away, wait: S)
    _ = s.sessions(away: 2, home: 0, at: 1)
    same(s.sessions(away: 1, home: 0, dropped: true, at: 5), [], "one of two drops: nothing (no wait)")
    _ = s.sessions(away: 0, home: 0, dropped: false, at: 6)
    same(s.tick(at: 11, lockHolds: false).last, .lift, "only the departure that starts the wait decides it: a leave, 5 s")
}

// Rule 6, the Virtual Desktop first (#460) beside run 9 (2026-12-08, main merged): a drop's 30 s wait ends into the same
// hold for Sill's own display, the black taking the Mac's clicks through it and letting them through before it lifts; an
// unlock here at the raw unlock ends the hold as the settled one does, and is told to the lock.
do {
    var s = make(.any, wait: S)
    _ = s.sessions(away: 0, home: 1, at: 1)
    same(clickActions(s.sessions(away: 0, home: 0, dropped: true, at: 10)), [true], "a drop: the black takes the Mac's clicks")
    same(s.tick(at: 15, lockHolds: false, sillDisplayGoes: true), [], "Settings' 5 s is not a drop's end, whatever Sill's display does")
    same(s.tick(at: 39.9, lockHolds: false, sillDisplayGoes: true), [], "29.9 s: still the drop's wait")
    same(s.tick(at: 40, lockHolds: false, sillDisplayGoes: true), [.line(W.holdingForDisplays)],
         "the drop's 30 s end while Sill's display goes: the same hold, its line, the clicks still taken")
    check(s.up && s.displaysHoldSince == 40 && s.waitingSince == nil && !s.waitDropped && s.takesClicks && s.lightsAtKey,
          "held since the drop's end, its wait over, a key or click still lighting it")
    same(s.tick(at: 41, lockHolds: false), [.line(W.lit), .clicks(taken: false), .lift], "gone and still: the clicks let through, then lit")
    var g = make(.any, wait: S)
    _ = g.sessions(away: 0, home: 1, at: 1)
    _ = g.sessions(away: 0, home: 0, dropped: true, at: 10)
    same(g.tick(at: 40, lockHolds: false), [.line(W.lit), .clicks(taken: false), .lift],
         "the Virtual Desktop gone long before the drop's end (its 5 s): lit at it, no hold")
}
do {
    var t = make(.any, wait: S)
    _ = t.sessions(away: 0, home: 1, at: 1)
    _ = t.sessions(away: 0, home: 0, at: 10)
    _ = t.tick(at: 15, lockHolds: false, sillDisplayGoes: true)
    _ = t.reading(.screenLocked, at: 15.5)
    check(t.up && t.displaysHoldSince != nil, "the hold under the lock screen")
    same(lines(t.raw(unlocking: true, at: 16)), [W.takenBackNone], "unlocked on this Mac during the hold, at the raw unlock: lit, no device kept")
    check(!t.up && !t.pending && t.displaysHoldSince == nil && !t.takenBack, "lit at once, the hold forgotten, nothing waits")
    same(toldHere(t.reading(.unlocked, at: 18)), [true], "the settled unlock after it: told to the lock as this Mac's own, once")
}

// Rule 7, the Mac's own clicks while no device is connected (known defect 6).
do {
    var s = make(.away, wait: S)
    same(clickActions(s.sessions(away: 1, home: 0, at: 1)), [], "a device connected: the black lets every click through")
    check(!s.takesClicks, "it takes none")
    same(clickActions(s.sessions(away: 0, home: 0, at: 10)), [true], "the last device leaves: the black takes the Mac's own clicks")
    let a = s.local(.click, tagged: false, at: 11)
    same(lines(a), [W.litByKey], "the click lights the screen (it reached no app)")
    same(Array(a.suffix(2)), [.clicks(taken: false), .lift], "the clicks let through again before the black comes down")
}
do {
    var s = make(.away, keysLock: false, wait: S)
    _ = s.sessions(away: 1, home: 0, at: 1)
    same(clickActions(s.sessions(away: 0, home: 0, at: 10)), [true],
         "keys passing, the wait with no lock to follow: a click lights the screen, so the black takes it too")
}
do {
    var s = make(.away, wait: S)
    _ = s.sessions(away: 1, home: 1, at: 1)
    let a = s.sessions(away: 0, home: 1, at: 10)
    check(s.lightsAtKey && clickActions(a).isEmpty && !s.takesClicks,
          "a device at home still connected (only away): the wait runs, and the black takes no click (that device's must reach its app)")
}
do {
    var s = make(.away, lock: true, wait: S)
    _ = s.sessions(away: 1, home: 0, at: 1)
    same(clickActions(s.sessions(away: 0, home: 0, at: 10)), [true], "the hold for the lock with keys locking: the click that locks is taken")
    let k = s.local(.click, tagged: false, at: 11)
    check(k.contains(.lock), "and locks")
    var q = make(.away, keysLock: false, lock: true, wait: S)
    _ = q.sessions(away: 1, home: 0, at: 1)
    check(clickActions(q.sessions(away: 0, home: 0, at: 10)).isEmpty && !q.takesClicks,
          "keys passing in the hold: clicks go through, as that switch says")
}
do {
    var s = make(.away, lock: true, wait: S)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.sessions(away: 0, home: 0, at: 10)
    _ = s.local(.click, tagged: false, at: 11)
    same(clickActions(s.tick(at: 14, lockHolds: true)), [false], "a lock at a click that did not show (keys pass from then): clicks go through")
}
do {
    var s = make(.away, wait: S)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.sessions(away: 0, home: 0, at: 10)
    same(clickActions(s.sessions(away: 1, home: 0, at: 12)), [false], "a device back: every click goes through again, before its input can come")
    _ = s.sessions(away: 0, home: 0, at: 20)
    let q = s.quit(at: 21)
    same(Array(q.prefix(2)), [.clicks(taken: false), .lift], "a quit lets the clicks through, then the black down")
}
do {
    var s = make(.away, lock: true, wait: S)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.sessions(away: 0, home: 0, at: 10)
    check(s.takesClicks, "taking clicks in the wait before the hold, a lock to follow")
    same(clickActions(s.switched(scope: .away, keysLock: false, lockAfterSession: true, at: 11)), [false],
         "keys passing turned on: the clicks go through again (a click would only show the hint)")
}

// Rule 8 at the raw unlock (known defect 7).
do {
    var s = make(.away, wait: S, pointer: true)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.reading(.screenLocked, at: 2)
    let a = s.raw(unlocking: true, at: 5)
    same(lines(a), [W.takenBack], "every witness says unlocked (the settle not over): the Mac's own unlock takes it back now")
    same(a.last, .lift, "lit at the raw unlock, not 2 s later")
    same(pointers(a), [], "the pointer already shown for the lock screen")
    check(s.takenBack && s.provisional && !s.up, "taken back, until the settled reading confirms it")
    let b = s.reading(.unlocked, at: 7)
    same(lines(b), [], "the settled unlock 2 s later: no second line")
    same(toldHere(b), [true], "and the lock is told: unlocked here")
    check(s.takenBack && !s.provisional, "confirmed")
    same(s.raw(unlocking: false, at: 7.1), [], "the witnesses' flag going down after the settle: nothing")
}
do {
    var s = make(.away, wait: S)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.reading(.screenLocked, at: 2)
    s.deviceInputAtLockedScreen("iPad", at: 4)
    let a = s.raw(unlocking: true, at: 5)
    same(lines(a), [W.deviceUnlocked("iPad")], "the device typed the password at the lock screen: its unlock, dark stays")
    check(s.up && !s.takenBack && !s.provisional, "up")
    let b = s.reading(.unlocked, at: 7)
    same(lines(b), [], "the settled unlock: no second line")
    same(toldHere(b), [false], "and the lock is told: a device's")
}
do {
    var s = make(.away, wait: S)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.reading(.screenLocked, at: 2)
    s.deviceInputAtLockedScreen("iPad", at: 4)
    same(lines(s.raw(unlocking: true, at: 14.01)), [W.takenBack], "the device's input 10.01 s before the raw unlock: the Mac's own")
}
do {
    var s = make(.away, wait: S)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.reading(.screenLocked, at: 2)
    s.deviceInputAtLockedScreen("iPad", at: 4)
    same(lines(s.raw(unlocking: true, at: 13)), [W.deviceUnlocked("iPad")], "the device's input 9 s before the raw unlock: the device's")
    same(toldHere(s.reading(.unlocked, at: 15)), [false],
         "and the settled unlock 11 s after its input goes by the raw moment's decision: the lock is told a device's")
    check(s.up, "still dark")
}
do {
    var s = make(.away, wait: S)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.reading(.screenLocked, at: 2)
    _ = s.raw(unlocking: true, at: 5)
    check(!s.up, "lit at the raw unlock")
    let a = s.raw(unlocking: false, at: 6)
    same(lines(a), [W.lockedAgain, W.dark(.away, screens: 1)],
         "locked again before the settle ended (macOS's own lock after a return to the console): said, and the dark's line again")
    same(a.first(where: { $0 == .raise }), .raise, "and the black up again (under the lock screen that shows)")
    check(s.up && !s.takenBack && !s.provisional, "the takeback undone")
    same(toldHere(s.reading(.unlocked, at: 9)), [true], "a later unlock decided anew, at the settled reading (no raw this time)")
    check(s.takenBack && !s.up, "the Mac's own: lit")
}
do {
    var s = make(.away, wait: S)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.reading(.offConsole, at: 2)
    same(lines(s.raw(unlocking: true, at: 5)), [W.takenBack], "back to the console from another user: the Mac's own, at the raw unlock")
}
do {
    var s = make(.away, wait: S)
    _ = s.sessions(away: 1, home: 0, at: 1)
    same(s.raw(unlocking: true, at: 3), [], "the witnesses' flag while the Mac reads unlocked: nothing")
    var l = make(.away, wait: S)
    _ = l.reading(.screenLocked, at: 2)
    same(l.raw(unlocking: true, at: 3), [], "not dark: nothing to take back")
    same(toldHere(l.reading(.unlocked, at: 5)), [true], "but the settled unlock is told (no device typed)")
    var o = make(.off)
    _ = o.reading(.screenLocked, at: 2)
    _ = o.raw(unlocking: true, at: 3)
    same(o.reading(.unlocked, at: 5), [], "darkening off: nothing said, nothing told")
}
do {
    var s = make(.away, wait: S)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.reading(.screenLocked, at: 2)
    _ = s.raw(unlocking: true, at: 5)
    _ = s.sessions(away: 0, home: 0, at: 6)
    check(!s.takenBack && !s.provisional, "every device gone: the takeback ends, and the raw one with it")
    same(s.raw(unlocking: false, at: 6.5), [], "so the witnesses saying locked again undo nothing")
}

// Rule 8 with no device connected (Noah's test of 2026-12-08: an unlock at the Mac in the hold for the lock, with no
// device connected, kept the next connection lit). Taken back holds only the devices connected at the unlock.
do {
    // His log's sequence: the last device leaves, the 5 s wait, the hold for the lock, a key locks, the raw unlock at the
    // Mac 2 s before the settled one, a device connects 0.3 s after the settled unlock.
    var s = make(.away, lock: true, wait: S)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.sessions(away: 0, home: 0, at: 10)
    same(s.tick(at: 15, lockHolds: true), [.line(W.holding)], "the 5 s over: held for the lock")
    same(lines(s.local(.key, tagged: false, at: 20)).first, W.locking, "a key at the Mac in the hold: locking")
    _ = s.reading(.screenLocked, at: 21)
    let a = s.raw(unlocking: true, at: 23)
    same(lines(a), [W.takenBackNone], "the raw unlock at the Mac, no device connected: lit, and the line says no device is kept")
    check(!s.up && !s.pending && !s.takenBack && !s.provisional, "lit, nothing waits, nothing taken back")
    same(toldHere(s.reading(.unlocked, at: 25)), [true], "the settled unlock 2 s later: told to the lock as this Mac's own")
    let b = s.sessions(away: 1, home: 0, at: 25.3)
    same(b.first, .raise, "a device away connects 0.3 s later: dark at once")
    same(lines(b).first, W.dark(.away, screens: 1), "with the dark's line")
}
do {
    // The same at the settled unlock alone (no raw witness): no device connected, nothing kept.
    var s = make(.away, lock: true, wait: S)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.sessions(away: 0, home: 0, at: 10)
    _ = s.tick(at: 15, lockHolds: true)
    _ = s.reading(.screenLocked, at: 21)
    same(old(s.reading(.unlocked, at: 25)), [.line(W.takenBackNone), .lift], "unlocked in the hold for the lock: lit, no device kept")
    same(s.sessions(away: 0, home: 1, at: 26), [], "a device at home under only away: still lit")
    same(s.sessions(away: 1, home: 1, at: 27).first, .raise, "a device away joins it: dark (the home one was not connected at the unlock)")
}
do {
    // Unlocked at the raw moment during the 5 s wait, and during a dropped connection's 30 s cover.
    var s = make(.away, wait: S)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.sessions(away: 0, home: 0, at: 10)
    _ = s.reading(.screenLocked, at: 11)
    same(lines(s.raw(unlocking: true, at: 12)), [W.takenBackNone], "in the 5 s wait: lit, no device kept")
    _ = s.reading(.unlocked, at: 14)
    same(s.sessions(away: 1, home: 0, at: 15).first, .raise, "the next device darkens")
    var d = make(.away, wait: S)
    _ = d.sessions(away: 1, home: 0, at: 1)
    _ = d.sessions(away: 0, home: 0, dropped: true, at: 10)
    _ = d.reading(.screenLocked, at: 20)
    same(lines(d.raw(unlocking: true, at: 30)), [W.takenBackNone], "in a drop's 30 s cover: lit, no device kept")
    check(!d.up && !d.pending && !d.takenBack, "the cover over")
    _ = d.reading(.unlocked, at: 32)
    same(d.sessions(away: 1, home: 0, at: 33).first, .raise, "the dropped device back: dark again")
}
do {
    // Locked again before the settle, with no device connected: nothing to undo, no line, still lit; the next darkens.
    var s = make(.away, wait: S)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.sessions(away: 0, home: 0, at: 10)
    _ = s.reading(.screenLocked, at: 11)
    _ = s.raw(unlocking: true, at: 12)
    same(s.raw(unlocking: false, at: 13), [], "locked again before the settle: no line (nothing was kept), the black stays down")
    check(!s.up && !s.pending, "lit under the lock screen")
    same(s.sessions(away: 1, home: 0, at: 14).first, .raise, "a device connects: dark")
}
do {
    // A device connected at the unlock still keeps the screen lit until every device connected then has left.
    var s = make(.away, wait: S)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.reading(.screenLocked, at: 2)
    same(lines(s.raw(unlocking: true, at: 3)), [W.takenBack], "the raw unlock at the Mac with a device connected: kept lit until it leaves")
    _ = s.reading(.unlocked, at: 5)
    check(s.takenBack && !s.up, "taken back")
    same(s.sessions(away: 0, home: 0, at: 9), [], "it leaves: no wait, nothing")
    check(!s.takenBack, "nothing kept")
    same(s.sessions(away: 1, home: 0, at: 10).first, .raise, "the next device darkens")
}
do {
    // A device that does not darken (at home, under only away) connected at the unlock is a device connected then: the
    // screen stays lit until it has left too, as with any session (rule 8: until no session at all is connected).
    var s = make(.away, wait: S)
    _ = s.sessions(away: 1, home: 1, at: 1)
    _ = s.sessions(away: 0, home: 1, at: 10)
    _ = s.reading(.screenLocked, at: 11)
    same(lines(s.raw(unlocking: true, at: 12)), [W.takenBack], "in the wait with a device at home connected: kept lit until it leaves")
    _ = s.reading(.unlocked, at: 14)
    same(s.sessions(away: 1, home: 1, at: 15), [], "a device away joins while it is connected: still lit")
    _ = s.sessions(away: 0, home: 0, at: 16)
    same(s.sessions(away: 1, home: 0, at: 17).first, .raise, "both gone: the next device away darkens")
}
do {
    // An unlock while already taken back takes nothing: a relock before its settle undoes nothing.
    var s = make(.away, wait: S)
    _ = s.sessions(away: 1, home: 0, at: 1)
    _ = s.reading(.screenLocked, at: 2)
    _ = s.reading(.unlocked, at: 3)
    _ = s.reading(.screenLocked, at: 4)
    same(s.raw(unlocking: true, at: 5), [], "taken back already: the raw unlock says nothing")
    same(s.raw(unlocking: false, at: 6), [], "and a relock before the settle undoes nothing")
    check(s.takenBack && !s.up, "still taken back, lit")
}

// Rule 7, a key the observer could not see (known defect 5).
check(!D.hiddenKey(secure: false, countRose: true, sinceOwnKey: nil), "no secure input: the observer saw the key; the count judges nothing")
check(D.hiddenKey(secure: true, countRose: true, sinceOwnKey: nil), "secure input, the count rose, no key of Sill's ever: a person's")
check(!D.hiddenKey(secure: true, countRose: false, sinceOwnKey: nil), "no rise: nothing")
check(!D.hiddenKey(secure: true, countRose: true, sinceOwnKey: 0.1), "a key of Sill's own 0.1 s before: nothing judged (a device's key is never a person's)")
check(!D.hiddenKey(secure: true, countRose: true, sinceOwnKey: 2), "2 s exactly: still nothing")
check(D.hiddenKey(secure: true, countRose: true, sinceOwnKey: 2.01), "2.01 s: a person's")

// Rule 7, VoiceOver (known defect 12).
do {
    var s = make(.away, wait: S)
    _ = s.sessions(away: 1, home: 0, at: 1)
    let a = s.voiceOver(on: true, ownInputAgo: nil, at: 10)
    same(a, [.line(W.lockingVoiceOver), .lock, .hint(.lock, until: 20)], "VoiceOver starts on the dark Mac: it locks, with its line")
    check(s.askedAt == 10, "confirmed as a key's lock is")
    same(s.voiceOver(on: true, ownInputAgo: nil, at: 11), [], "once per confirmation")
}
do {
    var s = make(.away, keysLock: false, wait: S)
    _ = s.sessions(away: 1, home: 0, at: 1)
    check(s.voiceOver(on: true, ownInputAgo: nil, at: 10).contains(.lock), "keys passing: VoiceOver still locks (it would read the covered windows aloud)")
}
do {
    var s = make(.away, wait: S)
    _ = s.sessions(away: 1, home: 0, at: 1)
    same(s.voiceOver(on: true, ownInputAgo: 0.5, at: 10), [], "a device's input 0.5 s before: the device turned it on, nothing")
    same(s.voiceOver(on: true, ownInputAgo: 2, at: 10), [], "2 s exactly: still the device's")
    check(s.voiceOver(on: true, ownInputAgo: 2.5, at: 10).contains(.lock), "2.5 s: someone at the Mac")
}
do {
    var s = make(.away, wait: S, voiceOverLocks: false)
    _ = s.sessions(away: 1, home: 0, at: 1)
    same(s.voiceOver(on: true, ownInputAgo: nil, at: 10), [], "Starting VoiceOver on this Mac locks it off: nothing")
    var t = make(.away, wait: S)
    _ = t.sessions(away: 1, home: 0, at: 1)
    same(t.voiceOver(on: false, ownInputAgo: nil, at: 10), [], "VoiceOver turning off: nothing")
    _ = t.reading(.screenLocked, at: 11)
    same(t.voiceOver(on: true, ownInputAgo: nil, at: 12), [], "the Mac locked: nothing (the lock screen reads only itself)")
    var u = make(.away, wait: S)
    same(u.voiceOver(on: true, ownInputAgo: nil, at: 10), [], "not dark: nothing")
    _ = u.sessions(away: 1, home: 0, at: 11)
    _ = u.local(.key, tagged: false, at: 12)
    _ = u.tick(at: 15, lockHolds: false)
    check(u.keysPass, "a key's lock that did not show")
    same(u.voiceOver(on: true, ownInputAgo: nil, at: 16), [], "after it no lock is asked at VoiceOver either (the hint says ⌃⌘Q)")
}

// Silence this Mac's speakers too (run 9, known defect 2; Noah, 2026-11-29: off until someone turns it on).
do {
    typealias SP = DarkenPolicy.Speakers
    let all: [SP.Access] = [.allowed, .denied, .notAsked, .unknown, .unavailable]
    check(!HostConfig.standard.darkenSilencesSpeakers, "off by default (Noah: a switch that is off until someone turns it on)")
    check(SP.silenced(on: true, dark: true, access: .allowed), "on, dark, allowed: silent")
    check(SP.silenced(on: true, dark: true, access: .unknown), "on, dark, access not known: tried (a tap made without it fails and says so)")
    for access in all {
        check(!SP.silenced(on: false, dark: true, access: access), "the switch off: the speakers play (\(access))")
        check(!SP.silenced(on: true, dark: false, access: access), "not dark: the speakers play (\(access))")
    }
    check(!SP.silenced(on: true, dark: true, access: .denied), "denied: never tried")
    check(!SP.silenced(on: true, dark: true, access: .notAsked), "not asked yet: never tried (turning the switch on asks)")
    check(!SP.silenced(on: true, dark: true, access: .unavailable), "before macOS 14.2: no taps")
    same(all.filter(SP.offered), [.allowed, .denied, .notAsked, .unknown], "the switch and its Permissions row offered on 14.2 and later only")
    same(all.map(SP.rowAllowed), [true, false, false, false, false], "the row says Allowed only when allowed")
    same(all.map(SP.rowButton), ["Open System Settings…", "Open System Settings…", "Allow…", "Open System Settings…", "Open System Settings…"],
         "its button: Allow… while macOS has not asked, else System Settings")
    same(all.map { SP.warning($0) != nil }, [false, true, true, false, false], "the switch's warning while Sill may not silence them")
    same(SP.toggle, "Silence this Mac’s speakers too", "the switch's words")
    same(SP.rowTitle, "System Audio Recording", "the row's name, macOS's own")
    check(SP.warning(.denied)?.contains("Settings › Permissions") == true, "the warning points to its row")
    check(SP.rowExplanation.contains("Nothing is recorded or saved."), "the row says nothing is kept")
    same(SP.silencing, "Privacy: this Mac’s speakers are silent while its screen is dark.", "the silence's line")
    same(SP.playing, "Privacy: this Mac’s speakers play again.", "and its end")
    check(SP.drySilence.hasPrefix("Privacy (dry run): would silence") && SP.drySilence.hasSuffix("nothing is muted."), "the dry run mutes nothing")
}

// An attempt that fails is no silence (2026-12-30): it is made again while the Mac is dark, soon and then once a minute, its
// line said once; until then one failure left the Mac playing out loud until the next dark.
do {
    typealias SP = DarkenPolicy.Speakers
    /// PrivacyScreen.followSpeakers with a clock: what the seam answers, by attempt, and the looks a Task makes after `again`.
    struct Desk {
        var follow = SP.Follow(), on = true, dark = false, access = SP.Access.allowed
        var works: (Int) -> Bool
        var tried: [Double] = [], lines: [String] = [], reads = 0, next: Double?
        mutating func look(at: Double) {
            var read = 0
            let access = access
            switch follow.look(on: on, dark: dark, access: { read += 1; return access }) {
            case .nothing: break
            case .silence(let says):
                tried.append(at)
                let worked = works(tried.count)
                if worked { lines.append("silent") } else if says { lines.append("failed") }
                follow.answered(worked)
            case .play: lines.append("play")
            case .sayNotAllowed: lines.append("not allowed")
            }
            reads += read
            next = follow.again.map { at + $0 }
        }
        mutating func run(to end: Double) { while let at = next, at <= end { look(at: at) } }
    }
    var d = Desk(works: { $0 >= 3 }); d.look(at: 0)
    check(d.tried.isEmpty && d.reads == 0 && d.next == nil, "lit: nothing tried or read")
    d.dark = true; d.look(at: 10); d.run(to: 600)
    same(d.tried, [10, 11, 14], "two failures, then silence: tried again after 1 s and 3 s, and no more")
    same(d.lines, ["failed", "silent"], "the failure said once")
    check(d.follow.silent && d.next == nil, "silent, nothing due")
    d.look(at: 700); d.access = .denied; d.look(at: 701)
    same(d.lines, ["failed", "silent"], "silent stays, whatever is read since"); same(d.reads, 3, "and nothing is read for it")
    d.dark = false; d.look(at: 800)
    check(d.lines.last == "play" && !d.follow.silent && d.next == nil, "lit: they play, nothing due")

    var f = Desk(dark: true, works: { _ in false }); f.look(at: 0); f.run(to: 200)
    same(f.tried, [0, 1, 4, 14, 44, 104, 164], "never works: 1, 3, 10, 30 s, then once a minute")
    same(f.lines, ["failed"], "one line in the whole dark"); check(!f.follow.silent, "and never taken for silence")
    f.dark = false; f.look(at: 201); same(f.lines, ["failed"], "lit: nothing was silent, so nothing plays again"); check(f.next == nil, "nor is anything tried")
    f.dark = true; f.look(at: 300); same(f.lines, ["failed", "failed"], "the next dark says it again")
    f.on = false; f.look(at: 301); check(f.next == nil, "the switch off: no more")

    var a = Desk(dark: true, access: .notAsked, works: { _ in true }); a.look(at: 0); a.run(to: 20)
    same(a.lines, ["not allowed"], "Sill may not: said once, not tried"); check(a.tried.isEmpty, "never tried without")
    a.access = .allowed; a.run(to: 50); same(a.lines, ["not allowed", "silent"], "allowed while dark: silent at the next look")
}

// Both rules together: #402's lock and an unlock here (known defect 3).
do {
    var b = Pair(.away, lock: true, wait: S, spares: true)
    b.join(away: true, at: 1)
    b.key(at: 5)
    b.reading(.screenLocked, at: 6)
    b.reading(.unlocked, at: 9)
    same(b.at("told: unlocked here"), [9], "a key locked the dark Mac and it was unlocked at the Mac: the lock is told")
    same(b.at("dark lift"), [9], "and the dark is lit (taken back)")
    b.leave(away: true, at: 20)
    b.run(to: 60)
    same(b.at("lock: " + PW.notAfterUnlockHere), [20], "the last device leaves: no lock's wait, its line says why")
    same(b.at("lock lock"), [], "and no lock comes")
}
do {
    var b = Pair(.away, lock: true, wait: S, spares: false)
    b.join(away: true, at: 1)
    b.reading(.screenLocked, at: 6)
    b.reading(.unlocked, at: 9)
    b.leave(away: true, at: 20)
    b.run(to: 60)
    same(b.at("lock lock"), [50], "the switch off: the lock 30 s after the last device leaves, as main's")
}
do {
    var b = Pair(.away, lock: true, wait: S, spares: true)
    b.join(away: true, at: 1)
    b.reading(.screenLocked, at: 6)
    b.reading(.unlocked, at: 9)
    b.reading(.screenLocked, at: 12)
    b.reading(.unlocked, at: 14, typed: true)
    same(b.at("told: unlocked by a device"), [14], "locked again and unlocked from the device")
    b.leave(away: true, at: 20)
    b.run(to: 60)
    same(b.at("lock lock"), [50], "the visit's last unlock was the device's: the lock comes")
}
do {
    var b = Pair(.away, lock: true, wait: S, spares: true)
    b.join(away: true, at: 1)
    b.leave(away: true, at: 10)
    b.reading(.screenLocked, at: 12)
    b.reading(.unlocked, at: 15)
    same(b.at("lock: " + PW.unlockedHereInWait), [15], "unlocked at the Mac during the lock's wait: the wait ends with its line")
    b.run(to: 60)
    same(b.at("lock lock"), [], "no lock")
}
do {
    var b = Pair(.away, lock: true, wait: S, spares: true)
    b.reading(.screenLocked, at: 1)
    b.reading(.unlocked, at: 2)
    b.join(away: true, at: 5)
    b.leave(away: true, at: 10)
    b.run(to: 60)
    same(b.at("lock lock"), [40], "an unlock at the Mac before the visit's first device: it does not count")
}
do {
    var b = Pair(.off, lock: true, wait: S, spares: true)
    b.join(away: true, at: 1)
    b.reading(.screenLocked, at: 6)
    b.reading(.unlocked, at: 9)
    b.leave(away: true, at: 20)
    b.run(to: 60)
    same(b.at("told: unlocked here"), [], "darkening off: no unlock is told")
    same(b.at("lock lock"), [50], "and the lock is main's")
}

// Every word (run 9).
same(W.dropsToggle, "Stay dark 30 seconds if a connection drops", "the drop's switch")
same(W.voiceOverToggle, "Starting VoiceOver on this Mac locks it", "VoiceOver's switch")
same(PW.unlockHereToggle, "Not if you unlocked it here meanwhile", "the lock's new switch")
same(W.lastDropped(30, keyLights: true),
     "Privacy: the last device’s connection dropped; this Mac’s screen stays dark for 30 s in case it comes back, or until a key or click on it.",
     "the drop's line")
same(W.lastDropped(30, keyLights: false),
     "Privacy: the last device’s connection dropped; this Mac’s screen stays dark for 30 s in case it comes back, and then while a lock is under way.",
     "and with a lock to follow")
same(W.lockedAgain, "Privacy: this Mac locked again right after it was unlocked; its screen is dark again.", "the undo's line")
same(W.lockingVoiceOver, "Privacy: locking this Mac: VoiceOver started on it, and it would read the covered windows aloud.", "VoiceOver's lock")
same(W.dryClicks(taken: true), "Privacy (dry run): would take this Mac’s own clicks on the black, so none reaches an app; nothing is drawn.", "the dry clicks")
same(W.dryClicks(taken: false), "Privacy (dry run): would let clicks through the black again; nothing is drawn.", "and let through")
check(W.hiddenKeyLine.contains("password field") && !W.hiddenKeyLine.contains("key code"), "the hidden key's line says what, never which key")
check(W.footnoteOn(onlyAway: true, keysLock: true, wait: S, drops: true).contains(" They come back 5 seconds after the last one leaves (30 seconds if its connection drops), "),
      "the footnote: 30 seconds after a drop")
check(!W.footnoteOn(onlyAway: true, keysLock: true, wait: G, drops: true).contains("drops"), "with Settings at 30 seconds, no word of it")
check(!W.footnoteOn(onlyAway: true, keysLock: true, wait: S, drops: false).contains("drops"), "nor with the switch off")
same(W.startLine(.away, keysLock: true, wait: S, drops: true, voiceOver: true, dry: false),
     "Privacy: Darken this Mac’s screen is on: while a device away from home is connected and for 5 s after the last one leaves (30 s after a dropped connection); a key or click on this Mac locks it, and so does starting VoiceOver; the pointer is hidden on the black.",
     "the start line with run 9's two")
check(W.startLine(.away, keysLock: false, wait: S, voiceOver: true, dry: false).contains("; keys and clicks on this Mac reach its apps, and starting VoiceOver locks it"),
      "keys passing, VoiceOver locking")
check(!W.startLine(.away, keysLock: true, wait: G, drops: true, dry: false).contains("dropped"), "Settings at 30 s: no word of drops")
check(PW.footnoteOn(30, unlockHere: true).contains(" Not when you unlocked it here at the Mac while one was connected: you’re at it."),
      "the lock's footnote with its new switch")
check(!PW.footnoteOn(30).contains("unlocked it here"), "and without")

// The test words (run 9).
same(D.testWord("secure on"), .secure(true), "secure on")
same(D.testWord("secure off"), .secure(false), "secure off")
same(D.testWord("hidden key"), .hiddenKey(tagged: false), "hidden key")
same(D.testWord("hidden key tagged"), .hiddenKey(tagged: true), "hidden key tagged")
same(D.testWord("voiceover on"), .voiceOver(true), "voiceover on")
same(D.testWord("voiceover off"), .voiceOver(false), "voiceover off")
check(D.testWord("secure maybe") == nil && D.testWord("hidden") == nil && D.testWord("hidden key now") == nil && D.testWord("voiceover") == nil,
      "nothing else")

// MARK: - Rule 11: a quit

do {
    var s = make(.away, lock: true)
    _ = s.sessions(away: 1, home: 0, at: 1)
    same(s.quit(at: 2), [.lift, .line("Privacy: Sill is quitting; this Mac’s screen is lit again.")], "a quit: lit at once, then its line")
    same(s.quit(at: 2.1), [], "once")
    var all: [A] = []
    all += s.sessions(away: 0, home: 0, at: 3)
    all += s.sessions(away: 1, home: 0, at: 4)
    all += s.reading(.screenLocked, at: 5)
    all += s.reading(.unlocked, at: 6)
    all += s.local(.key, tagged: false, at: 7)
    all += s.switched(scope: .any, keysLock: false, lockAfterSession: true, at: 8)
    all += s.screens(0, at: 9)
    all += s.screens(1, at: 10)
    all += s.tick(at: 50, lockHolds: false)
    all += s.called(.unavailable("x"), at: 51)
    same(all, [], "nothing after a quit")
    check(!s.up && !s.pending, "down, nothing waits")
    var n = make(.away)
    same(n.quit(at: 1), [], "a quit with nothing dark: nothing said")
}

// MARK: - Rule 12: a hung Sill

check(!D.watchdogFires(lastBeat: 0, now: 9.99, dark: true), "9.99 s without a beat: not yet")
check(D.watchdogFires(lastBeat: 0, now: 10, dark: true), "10 s: the watchdog ends Sill")
check(!D.watchdogFires(lastBeat: 0, now: 100, dark: false), "never while not dark")
check(D.reopens(lastReopen: nil, now: 5), "the first such end reopens Sill")
check(!D.reopens(lastReopen: 100, now: 699), "not again within 10 minutes")
check(D.reopens(lastReopen: 100, now: 700), "again after them")
check(D.reopens(lastReopen: 100, now: 50), "a clock that went back (a restart) never stops it")
same(D.reopenedWithin, 60, "a launch within a minute of the watchdog's end is its reopening")
check(D.followsWatchdog(record: 100, now: 100) && D.followsWatchdog(record: 100, now: 160), "the launch the watchdog's reopening makes says so")
check(!D.followsWatchdog(record: 100, now: 160.01), "a launch later is an ordinary one")
check(!D.followsWatchdog(record: 100, now: 99), "a record from the future (the clock went back) is no reopening")
check(!D.followsWatchdog(record: nil, now: 5), "no record, no reopening")
same(D.reopenCommand(bundlePath: "/Applications/Sill.app"), ["/usr/bin/open", "-n", "-g", "/Applications/Sill.app"],
     "a new instance of Sill.app's own bundle, in the background")
same(D.reopenCommand(bundlePath: "/Users/x/sill/.build/release"), nil, "never the bare binary's folder")

// MARK: - The TEST ONLY hooks

do {
    let env = ["SILL_TEST_PRIVACY_INPUT": "/tmp/x", "SILL_TEST_PRIVACY_LOG": "1"]
    same(D.testHooks(testHost: false, environment: env), D.TestHooks(), "not a test host: no hook taken, no line")
    let h = D.testHooks(testHost: true, environment: env)
    same(h.inputFile, "/tmp/x", "a test host reads the Mac's own input from the file")
    check(h.log, "and stamps its lines")
    same(h.lines.count, 2, "one line each")
    let r = D.testHooks(testHost: true, environment: ["SILL_TEST_PRIVACY_INPUT": "relative", "SILL_TEST_PRIVACY_LOG": "yes"])
    same(r.inputFile, nil, "a relative path is ignored")
    check(!r.log, "SILL_TEST_PRIVACY_LOG takes 1 only")
    same(r.lines, ["SILL_TEST_PRIVACY_INPUT=relative ignored: an absolute path."], "with its line")
    same(D.testHooks(testHost: true, environment: [:]), D.TestHooks(), "nothing set: nothing")
    let stall = D.testHooks(testHost: true, environment: ["SILL_TEST_PRIVACY_STALL": "12"])
    same(stall.stall, 12, "a test host stops its main thread once for SILL_TEST_PRIVACY_STALL's seconds")
    same(stall.lines, ["Test privacy: the main thread stops once for 12 s, a second after the black first goes up (SILL_TEST_PRIVACY_STALL)."], "with its line")
    same(D.testHooks(testHost: false, environment: ["SILL_TEST_PRIVACY_STALL": "12"]).stall, nil, "never anywhere but a test host")
    for raw in ["0.5", "31", "x"] {
        let h = D.testHooks(testHost: true, environment: ["SILL_TEST_PRIVACY_STALL": raw])
        check(h.stall == nil && h.lines == ["SILL_TEST_PRIVACY_STALL=\(raw) ignored: seconds from 1 to 30."], "a stall of \(raw) s is ignored, with its line")
    }
    check(D.testHooks(testHost: true, environment: ["SILL_TEST_PRIVACY_STALL": "1"]).stall == 1
          && D.testHooks(testHost: true, environment: ["SILL_TEST_PRIVACY_STALL": "30"]).stall == 30, "1 and 30 s are taken")
    check(D.testInput("key")! == (.key, false) && D.testInput("click")! == (.click, false) && D.testInput("move")! == (.move, false),
          "the file's words: key, click, move")
    check(D.testInput("key tagged")! == (.key, true) && D.testInput(" move  tagged ")! == (.move, true), "with tagged: one Sill posted")
    check(D.testInput("") == nil && D.testInput("type") == nil && D.testInput("key now") == nil && D.testInput("key tagged twice") == nil,
          "anything else is nothing")
    // Rule 15, renewed (run 7): the file's other words.
    same(D.testWord("key"), .input(.key, tagged: false), "the file's input words as before")
    same(D.testWord("move tagged"), .input(.move, tagged: true), "with tagged")
    same(D.testWord("displays 2"), .displays(2), "displays N: a test host's screens to cover now N, a display change")
    check(D.testWord("displays 0") == .displays(0) && D.testWord("displays 16") == .displays(16), "0 and 16 are taken")
    check(D.testWord("displays 17") == nil && D.testWord("displays -1") == nil && D.testWord("displays x") == nil
          && D.testWord("displays") == nil && D.testWord("displays 2 3") == nil, "17, -1, a word, nothing or two numbers are nothing")
    same(D.testWord("pointer showing"), .pointer(showing: true), "pointer showing: the dry run reads it as showing from then on")
    same(D.testWord("pointer hidden"), .pointer(showing: false), "pointer hidden: as hidden")
    check(D.testWord("pointer") == nil && D.testWord("pointer shown") == nil && D.testWord("pointer showing now") == nil
          && D.testWord("showing pointer") == nil, "anything else is nothing")
    same(D.testWord(""), nil, "an empty file is nothing")
}

// MARK: - Every word

do {
    let all: [String] = [W.dark(.away, screens: 1), W.dark(.any, screens: 2), W.lastLeft(5, keyLights: true), W.lastLeft(30, keyLights: false),
                         W.cameBack, W.holding, W.holdingForDisplays, W.litByKey, W.lit, W.switchedOff,
                         W.noneCounts, W.noScreen, W.quitting, W.locking, W.couldNotLock("why"), W.lockScreenShows, W.takenBack, W.takenBackNone,
                         W.deviceUnlocked("iPad"), W.watchdog, W.watchdogNoReopen, W.reopened, W.noAccessibility,
                         W.pointerHidden, W.pointerShown, W.pointerUnavailable, W.pointerRefused(1001), W.pointerShowFailed(1001),
                         W.startLine(.away, keysLock: true, dry: false), W.startLine(.any, keysLock: false, wait: 30, hidesPointer: false, dry: true),
                         W.pointerStillShows, W.pointerNoLook]
        + DarkenPolicy.PointerCause.allCases.flatMap { [W.pointerRenewed($0, showing: true), W.pointerRenewed($0, showing: false)] }
    check(all.allSatisfy { $0.hasPrefix("Privacy: ") && $0.hasSuffix(".") && !$0.contains("\n") }, "every log line begins with Privacy: and is one sentence")
    check(Set(all).count == all.count, "no two lines alike")
    check(all.allSatisfy { !$0.contains("'") }, "typographic apostrophes only")
    same(W.watchdog, "Privacy: Sill’s main thread hasn’t answered for 10 s while this Mac’s screen was dark; Sill quits so the screen isn’t left black, and opens again.", "the watchdog's line")
    same(W.reopened, "Privacy: Sill opened again after it quit with this Mac’s screen dark (its main thread had stopped answering).", "the line at the next launch")
    same(W.hintFirst(.lock), "This Mac is in use from another device.", "the hint's first line")
    same(W.hintFirst(.pass), W.hintFirst(.lock), "the same with keys passing")
    same(W.hintSecond(.lock), "Press any key or click to lock it.", "its second, keys locking: a click too (a secure field withholds keys from an observer, never a click)")
    same(W.hintSecond(.pass), "To use it here, press Control-Command-Q, then unlock it.", "its second, keys passing")
    same(W.hintFirst(.left(5)), "This Mac’s screen comes back within 5 seconds.", "in the wait with no lock to follow: when it comes back")
    same(W.hintFirst(.left(30)), "This Mac’s screen comes back within 30 seconds.", "the long wait's")
    same(W.hintSecond(.left(5)), "Press any key or click to bring it back now.", "and that a key or click brings it back now")
    same(W.dryRaise(1), "Privacy (dry run): would darken 1 display; nothing is drawn.", "the dry run's raise (anything but Sill.app itself)")
    same(W.dryRaise(3), "Privacy (dry run): would darken 3 displays; nothing is drawn.", "plural")
    same(W.dryLift, "Privacy (dry run): would light this Mac’s screen again; nothing was drawn.", "the dry run's lift")
    same(W.dryHint(.pass), "Privacy (dry run): would show “This Mac is in use from another device. To use it here, press Control-Command-Q, then unlock it.”; nothing is drawn.", "the dry run's hint")
    same(W.dryHint(.left(5)), "Privacy (dry run): would show “This Mac’s screen comes back within 5 seconds. Press any key or click to bring it back now.”; nothing is drawn.",
         "the dry run's hint in the wait")
    same(W.dryPointerHide(found: true, reads: true),
         "Privacy (dry run): would hide this Mac’s pointer (CGSMainConnectionID and CGSSetConnectionProperty found, and CGCursorIsVisible to look at it); it stays visible.",
         "the dry run's pointer, the private calls and the look's read found by name (never called)")
    same(W.dryPointerHide(found: true, reads: false),
         "Privacy (dry run): would hide this Mac’s pointer (CGSMainConnectionID and CGSSetConnectionProperty found; no CGCursorIsVisible to look at it); it stays visible.",
         "the private calls without the read")
    same(W.dryPointerHide(found: false, reads: true), "Privacy (dry run): would leave this Mac’s pointer visible: this macOS has no CGSSetConnectionProperty.",
         "and without them")
    same(W.dryPointerHide(found: false, reads: false), W.dryPointerHide(found: false, reads: true), "the read alone hides nothing")
    same(W.dryPointerShow, "Privacy (dry run): would show this Mac’s pointer again; it was never hidden.", "the dry run's pointer shown")
    same(W.dryPointerRenew(.displays), "Privacy (dry run): would hide this Mac’s pointer again after the displays changed (a show and a hide at once); it stays visible.",
         "the dry run's renewal (rule 15, renewed)")
    same(W.dryPointerRenew(.look), "Privacy (dry run): would hide this Mac’s pointer again on the black (a show and a hide at once); it stays visible.",
         "the look's")
    let dryRenewals = DarkenPolicy.PointerCause.allCases.map(W.dryPointerRenew)
    same(Set(dryRenewals).count, 4, "one for each cause")
    check([W.dryRaise(1), W.dryLift, W.dryHint(.lock), W.dryPointerHide(found: true, reads: true), W.dryPointerHide(found: true, reads: false),
           W.dryPointerHide(found: false, reads: true), W.dryPointerShow, PW.dryLock].allSatisfy { $0.hasPrefix("Privacy (dry run): would ") && $0.hasSuffix(".") }
          && dryRenewals.allSatisfy { $0.hasPrefix("Privacy (dry run): would ") && $0.hasSuffix(".") && !$0.contains("'") },
          "the dry curtain's lines begin as the lock's dry run's")
    same(W.pointerHidden, "Privacy: this Mac’s pointer is hidden while its screen is dark.", "Sill.app's line as it hides the pointer")
    same(W.pointerShown, "Privacy: this Mac’s pointer shows again.", "and as it shows it")
    same(W.pointerUnavailable, "Privacy: this Mac’s pointer stays visible on the black: this macOS has no CGSSetConnectionProperty for Sill to hide it with.",
         "once, on a macOS without the private calls")
    same(W.pointerRefused(1001), "Privacy: this Mac’s pointer stays visible on the black: macOS didn’t let Sill hide it (error 1001).", "once, when macOS refuses")
    same(W.pointerShowFailed(1001), "Privacy: couldn’t show this Mac’s pointer again (error 1001); it comes back when Sill quits.", "a show that failed")
    // Rule 15, renewed (run 7): what Noah's next trial greps for, one line per cause and read in a raise.
    same(W.pointerRenewed(.displays, showing: true), "Privacy: this Mac’s pointer was showing again after the displays changed; hidden again.",
         "the displays changed and it was showing: cause (1) of run 7")
    same(W.pointerRenewed(.displays, showing: false), "Privacy: this Mac’s pointer hidden again after the displays changed, to be sure.",
         "the displays changed, it read hidden: made again anyway")
    same(W.pointerRenewed(.step, showing: true), "Privacy: this Mac’s pointer was showing again after a device stepped to another display; hidden again.",
         "a step that left it showing: cause (2)")
    same(W.pointerRenewed(.step, showing: false), "Privacy: this Mac’s pointer hidden again after a device stepped to another display, to be sure.", "a step")
    same(W.pointerRenewed(.warp, showing: true), "Privacy: this Mac’s pointer was showing again after Sill moved it to another display; hidden again.",
         "Sill's warp home that left it showing")
    same(W.pointerRenewed(.look, showing: true), "Privacy: this Mac’s pointer was showing again on the black; hidden again.",
         "the look found it showing, with no change before")
    same(W.pointerStillShows, "Privacy: this Mac’s pointer still showed after Sill hid it again twice; it may stay visible on the black.",
         "the look's last word in a raise (macOS not hiding it)")
    same(W.pointerNoLook, "Privacy: this macOS has no CGCursorIsVisible; Sill hides the pointer again only after a display change or a step.",
         "once a run, without the read")
    check(DarkenPolicy.PointerCause.allCases.allSatisfy { W.pointerRenewed($0, showing: true).hasPrefix("Privacy: this Mac’s pointer was showing again ")
                                                          && W.pointerRenewed($0, showing: false).hasPrefix("Privacy: this Mac’s pointer hidden again ") },
          "every renewal's line begins as the grep in Noah's step looks for it")
    same(W.lastLeft(5, keyLights: true), "Privacy: the last device left; this Mac’s screen stays dark for 5 s in case it comes back, or until a key or click on it.",
         "the departure with no lock to follow")
    same(W.lastLeft(30, keyLights: false), "Privacy: the last device left; this Mac’s screen stays dark for 30 s in case it comes back, and then while a lock is under way.",
         "the departure with a lock to follow")
    same(W.cameBack, "Privacy: a device came back; this Mac’s screen stays dark.", "a device back within the wait")
    same(W.holding, "Privacy: this Mac’s screen stays dark until the lock under way shows.", "the hold for the lock")
    same(W.litByKey, "Privacy: someone pressed a key or clicked on this Mac after the last device left; its screen is lit again, and nothing locks.",
         "a key or click after the last device left")
    same(W.startLine(.away, keysLock: true, dry: false),
         "Privacy: Darken this Mac’s screen is on: while a device away from home is connected and for 5 s after the last one leaves; a key or click on this Mac locks it; the pointer is hidden on the black.",
         "the start line, as it comes: only away, 5 s, keys locking, the pointer hidden (Sill.app itself)")
    same(W.startLine(.any, keysLock: false, wait: 30, hidesPointer: false, dry: true),
         "Privacy: Darken this Mac’s screen is on: while a device is connected and for 30 s after the last one leaves; keys and clicks on this Mac reach its apps; the pointer stays visible on the black. A dry run here (only Sill.app itself darkens a Mac’s screen): it says what it would do.",
         "whenever, 30 s, keys passing, the pointer shown, a dry run: it says so")
    check(W.startLine(.away, keysLock: true, dry: true).hasPrefix(W.startLine(.away, keysLock: true, dry: false)),
          "the dry run's sentence comes after the switch's words")
    same(W.watchdogNoReopen, "Privacy: Sill’s main thread hasn’t answered for 10 s while this Mac’s screen was dark; Sill quits so the screen isn’t left black, and doesn’t open again (it did less than 10 minutes ago).",
         "the watchdog's line within 10 minutes of the last reopening")
    same(W.noAccessibility, "Privacy: Sill can’t notice a key pressed on this Mac without Accessibility; a click still locks it.", "no Accessibility as the screen darkens")
    same(W.dryWatchdog, "Privacy (dry run): Sill’s main thread hasn’t answered for 10 s while this Mac’s screen was dark; would quit Sill and open it again; nothing quits.",
         "the watchdog's dry run (anything but Sill.app itself)")
    check(W.dryWatchdog.hasPrefix("Privacy (dry run): "), "it begins as every dry run's line")
    // Settings › Devices
    same(W.toggle, "Darken this Mac’s screen", "the switch")
    same(W.awayToggle, "Only while a device is away from home", "the scope's switch under it")
    same(W.keysToggle, "A key or click on this Mac locks it", "the keys' switch under it")
    same(W.pointerToggle, "Hide the pointer too", "the pointer's switch under it (as the lock's Turn off its display too)")
    same(W.waitPicker, "Stay dark after the last device leaves", "the wait's row under it")
    same(HostConfig.DarkenWait.allCases.map(W.waitChoice), ["5 seconds", "30 seconds"], "its two choices")
    same(W.footnoteOff, "For a Mac you use from afar: its displays stay black while you use it, so people near it see nothing.", "the footnote, off")
    same(W.footnoteOn(onlyAway: true, keysLock: true),
         "This Mac’s displays turn black while an iPhone or iPad uses it from away from home (through a VPN or over the internet), so people near it see nothing. They come back 5 seconds after the last one leaves, or at once with a key or click on this Mac. While a device is connected, a key or click on this Mac locks it; unlock it here with your password or Touch ID and its displays stay lit until every device has left.",
         "the footnote, on as it comes: only away, 5 s, keys locking")
    same(W.footnoteOn(onlyAway: false, keysLock: false, wait: 30),
         "This Mac’s displays turn black while an iPhone or iPad is connected, so people near it see nothing. They come back 30 seconds after the last one leaves, or at once with a key or click on this Mac. While a device is connected, keys and clicks on this Mac still reach its apps, unseen. To use it here, press Control-Command-Q, then unlock it.",
         "the footnote, whenever, 30 s, keys passing")
    same(W.footnoteOn(onlyAway: true, keysLock: true, lock: true),
         "This Mac’s displays turn black while an iPhone or iPad uses it from away from home (through a VPN or over the internet), so people near it see nothing. They come back 5 seconds after the last one leaves, or, when this Mac locks then, once its lock screen shows. While a device is connected, a key or click on this Mac locks it; unlock it here with your password or Touch ID and its displays stay lit until every device has left.",
         "the footnote with Lock this Mac when the last device leaves on: the black holds for its lock")
    check(W.footnoteOn(onlyAway: true, keysLock: false, wait: 1).contains("They come back 1 second after"), "the footnote says the wait it has")
    same(W.accessibilityWarning, "Sill needs Accessibility to notice a key pressed on this Mac; a click still locks it. Allow it in Settings › Permissions.",
         "the warning without Accessibility")
    let settings = [W.toggle, W.awayToggle, W.keysToggle, W.pointerToggle, W.waitPicker, W.footnoteOff, W.footnoteOn(onlyAway: true, keysLock: true),
                    W.footnoteOn(onlyAway: false, keysLock: false), W.footnoteOn(onlyAway: true, keysLock: true, lock: true), W.accessibilityWarning]
    check(settings.allSatisfy { !$0.contains("'") && !$0.contains("\n") }, "Settings' words: typographic apostrophes, one line each")
    check([W.toggle, W.awayToggle, W.keysToggle, W.pointerToggle, W.waitPicker].allSatisfy { !$0.hasSuffix(".") }, "a row's title has no full stop")
    check([W.footnoteOff, W.footnoteOn(onlyAway: true, keysLock: true), W.footnoteOn(onlyAway: true, keysLock: true, lock: true),
           W.accessibilityWarning].allSatisfy { $0.hasSuffix(".") }, "footnotes and the warning are sentences")
    same(W.displays(1) + ", " + W.displays(0) + ", " + W.displays(2), "1 display, 0 displays, 2 displays", "display counts")
    same(W.stillUnlocked, PW.stillUnlockedLog, "the same words as the lock's for a lock that did not show")
}

// MARK: - Both rules together: part 1's switches and each session's route (the review of PR #400, follow-up 2)

/// Darkening beside the lock (part 1's PrivacyPolicy with its three switches: Lock this Mac when the last device leaves,
/// Turn off its display too, Only after a device away from home), run as the coordinator runs them: at a registration
/// the server's count first (the lock's `sessions`, then `joined(away:)` with the session's route: onClientCountChanged
/// comes before onClientConnected), then the dark's sessions; at a departure the dark's first (onClientDisconnected
/// comes before onClientCountChanged), then the lock's count; the switches as setTarget gives them (the lock's, then the
/// dark's); both rules' ticks every `D.tick`, the lock's first, the dark reading the lock's `pending`; a lock asked shows
/// in the reading 1 s later. Every action of both, with its time.
struct Pair {
    var d: D.State
    var p: PrivacyPolicy.State
    var away = 0, home = 0
    var mac: PrivacyPolicy.Mac = .unlocked
    var askedAt: Double?
    var t = 0.0
    var log: [(t: Double, what: String)] = []

    /// `wait`: Settings' long one for the cases written before run 6, which run 6's own cases set to the short one, with
    /// the pointer hidden (`pointer`).
    /// `spares` (run 9): Not if you unlocked it here meanwhile, as the glue gives it (while darkening is on).
    /// `lockWait` (2026-12-08): Wait before locking, 30 s unless given; `covers`: Stay dark 30 seconds if a connection drops.
    init(_ scope: HostConfig.Darken, lock: Bool, sleeps: Bool = true, onlyAway: Bool = false, wait: Double = G, pointer: Bool = false,
         spares: Bool = false, lockWait: Double? = nil, covers: Bool = HostConfig.standard.darkenCoversDrops) {
        d = D.State(scope: scope, keysLock: true, lockAfterSession: lock, wait: wait, hidesPointer: pointer, coversDrops: covers)
        p = PrivacyPolicy.State(on: lock, sleeps: sleeps, onlyAway: onlyAway, wait: lockWait, sparesUnlockHere: spares && scope != .off)
        _ = d.screens(1, at: 0)
        _ = d.reading(.unlocked, at: 0)
    }

    mutating func dark(_ actions: [A]) {
        for a in actions {
            switch a {
            case .raise: log.append((t, "dark raise"))
            case .lift: log.append((t, "dark lift"))
            case .lock: log.append((t, "dark lock"))
            case .pointer(let hidden): log.append((t, hidden ? "pointer hide" : "pointer show"))
            case .renewPointer(let cause): log.append((t, "pointer renew " + cause.rawValue))
            case .clicks(let taken): log.append((t, taken ? "clicks taken" : "clicks let"))
            case .unlockedHere(let here):
                // Run 9: the glue tells the lock (PrivacyLock.unlocked(here:)).
                log.append((t, here ? "told: unlocked here" : "told: unlocked by a device"))
                lock(p.unlocked(here: here, at: t))
            case .line(let l): log.append((t, "dark: " + l))
            case .hint, .look: break
            }
        }
    }

    mutating func lock(_ actions: [PrivacyPolicy.Action]) {
        for a in actions {
            switch a {
            case .lock: log.append((t, "lock lock")); askedAt = t
            case .sleepDisplays: log.append((t, "lock sleepDisplays"))
            case .line(let l): log.append((t, "lock: " + l))
            case .look: break
            }
        }
    }

    /// Both rules' ticks up to `until`.
    mutating func run(to until: Double) {
        while t + D.tick <= until + 1e-9 {
            t += D.tick
            if let asked = askedAt, t >= asked + 1, mac == .unlocked {
                mac = .screenLocked
                askedAt = nil
                dark(d.reading(mac, at: t))
            }
            lock(p.tick(at: t, mac: mac, display: .screen))
            dark(d.tick(at: t, lockHolds: p.pending))
        }
        t = until
    }

    mutating func join(away isAway: Bool, at time: Double) {
        run(to: time)
        if isAway { away += 1 } else { home += 1 }
        lock(p.sessions(away + home, at: t))
        p.joined(away: isAway)
        dark(d.sessions(away: away, home: home, at: t))
    }

    mutating func leave(away isAway: Bool, at time: Double, dropped: Bool = false) {
        run(to: time)
        if isAway { away -= 1 } else { home -= 1 }
        dark(d.sessions(away: away, home: home, dropped: dropped, at: t))
        // The glue tells the lock how it ended, in the same Task, before the count (2026-12-08).
        p.departed(dropped: dropped)
        lock(p.sessions(away + home, at: t))
    }

    /// Run 9: a key or click on the Mac (the observer, a person's).
    mutating func key(at time: Double) {
        run(to: time)
        dark(d.local(.key, tagged: false, at: t))
    }

    /// Run 9: the Mac's console as SessionLock reads it; `typed`: a paired device typed at the locked screen just before.
    mutating func reading(_ new: PrivacyPolicy.Mac, at time: Double, typed: Bool = false) {
        run(to: time)
        if typed { d.deviceInputAtLockedScreen("iPad", at: t) }
        mac = new
        dark(d.reading(new, at: t))
        lock(p.tick(at: t, mac: mac, display: .screen))
    }

    /// The switches as setTarget gives them: PrivacyLock.switched (its display, the lock, only away), then the dark's.
    mutating func switches(lock on: Bool, sleeps: Bool = true, onlyAway: Bool, scope: HostConfig.Darken, at time: Double) {
        run(to: time)
        p.setSleeps(sleeps)
        lock(p.switched(on, at: t))
        lock(p.setOnlyAway(onlyAway, at: t))
        dark(d.switched(scope: scope, keysLock: d.keysLock, lockAfterSession: on, at: t))
    }

    /// When `what` happened.
    func at(_ what: String) -> [Double] { log.filter { $0.what == what }.map(\.t) }
}

do {
    var b = Pair(.away, lock: true, onlyAway: true)
    b.join(away: true, at: 1)
    b.leave(away: true, at: 10)
    b.run(to: 45)
    same(b.at("lock: " + PW.lastLeft(G)), [10], "only away, and the lock only after a device away: a device away leaves, the lock's wait starts")
    same(b.at("dark: " + W.lastLeft(G, keyLights: false)), [10], "and the dark's, at the same departure, a lock to follow")
    same(b.at("lock lock"), [40], "the lock at the wait's end")
    same(b.at("lock: " + PW.lockedAndSleeps), [41], "confirmed when the reading says locked, its display asleep")
    same(b.at("dark lift"), [41], "the dark held through the lock, lit once it showed and never before (rule 6)")
}
do {
    var b = Pair(.any, lock: true, onlyAway: true)
    b.join(away: false, at: 1)
    b.leave(away: false, at: 10)
    b.run(to: 50)
    same(b.at("dark raise"), [1], "whenever: a device at home darkens")
    same(b.at("lock: " + PW.notAway), [10], "the lock only after a device away: a visit at home starts no lock's wait")
    same(b.at("lock lock"), [], "and no lock comes")
    same(b.at("dark lift"), [40], "so the dark is lit at its own wait's end, held for no lock")
}
do {
    var b = Pair(.any, lock: true, onlyAway: true)
    b.join(away: true, at: 1)
    b.join(away: false, at: 2)
    b.leave(away: true, at: 5)
    b.leave(away: false, at: 10)
    b.run(to: 45)
    same(b.at("dark: " + W.lastLeft(G, keyLights: false)) + b.at("lock: " + PW.lastLeft(G)), [10, 10],
         "whenever, a visit with a device away that left first: both waits start at the last departure, the one at home")
    same(b.at("lock lock"), [40], "the lock, for the visit had a device away")
    same(b.at("dark lift"), [41], "and the dark held for it")
}
do {
    var b = Pair(.away, lock: true)
    b.join(away: true, at: 1)
    b.join(away: false, at: 2)
    b.leave(away: true, at: 5)
    b.leave(away: false, at: 10)
    b.run(to: 45)
    same(b.at("dark: " + W.lastLeft(G, keyLights: true)), [5], "only away: the last device away leaves, the dark's wait (a device at home stays: no lock follows)")
    same(b.at("lock: " + PW.lastLeft(G)), [10], "the lock's wait at the last departure of all")
    same(b.at("dark lift"), [35], "the dark lit at its own end: its departure left a device behind, so no lock followed it")
    same(b.at("lock lock"), [40], "the lock 30 s after the device at home left")
    same(b.at("dark raise"), [1], "nothing darkened again for the device at home")
}
do {
    var b = Pair(.away, lock: true, onlyAway: true)
    b.join(away: true, at: 1)
    b.join(away: false, at: 10)   // a move home: its new connection first
    b.leave(away: true, at: 10)   // then the old one away leaves
    b.leave(away: false, at: 20)
    b.run(to: 55)
    same(b.at("dark: " + W.lastLeft(G, keyLights: true)), [10], "a move home under only away: the dark's wait")
    same(b.at("lock: " + PW.lastLeft(G)), [20], "the lock's at the departure from home (the visit had a device away)")
    same(b.at("dark lift"), [40], "the dark lit at its own end, never held for that later lock")
    same(b.at("lock lock"), [50], "the lock 30 s after that departure")
}
do {
    var b = Pair(.any, lock: true)
    b.join(away: false, at: 1)
    b.leave(away: false, at: 10)
    b.switches(lock: true, onlyAway: true, scope: .any, at: 15)
    b.run(to: 50)
    same(b.at("lock: " + PW.nowOnlyAway), [15], "only after a device away turned on during a visit at home's waits: the lock's ends")
    same(b.at("lock lock"), [], "no lock")
    same(b.at("dark lift"), [40], "the dark's wait goes on (none of its switches changed) and ends lit, held for nothing")
}
do {
    var b = Pair(.away, lock: false)
    b.join(away: true, at: 1)
    b.switches(lock: true, onlyAway: false, scope: .away, at: 5)
    b.leave(away: true, at: 10)
    b.run(to: 45)
    same(b.at("lock lock"), [40], "the lock's switch turned on while a device is connected: its departure locks")
    same(b.at("dark lift"), [41], "and the dark, told of that switch, holds for that lock")
}
do {
    var b = Pair(.away, lock: true, sleeps: false)
    b.join(away: true, at: 1)
    b.leave(away: true, at: 10)
    b.run(to: 45)
    same(b.at("lock: " + PW.locked), [41], "Turn off its display too off: locked, its display left on")
    same(b.at("lock sleepDisplays"), [], "no display sleep")
    same(b.at("dark lift"), [41], "the dark held for the lock as with it on: that switch is the lock's alone")
}
do {
    var b = Pair(.away, lock: true)
    b.join(away: true, at: 1)
    b.leave(away: true, at: 10)
    b.switches(lock: false, onlyAway: false, scope: .away, at: 20)
    b.run(to: 45)
    same(b.at("lock: " + PW.switchedOff), [20], "the lock's switch off during the waits: its wait ends")
    same(b.at("lock lock"), [], "no lock")
    same(b.at("dark lift"), [40], "the dark ends at its own time, held for nothing")
}
do {
    var b = Pair(.away, lock: true, onlyAway: true)
    b.join(away: true, at: 1)
    b.leave(away: true, at: 10)
    b.join(away: false, at: 12)
    b.leave(away: false, at: 20)
    b.run(to: 55)
    same(b.at("lock: " + PW.cameBack(G)), [12], "a device at home during the waits: the lock's wait ends")
    same(b.at("lock: " + PW.lastLeft(G)), [10, 20], "and starts again as it leaves (the visit had a device away)")
    same(b.at("dark lift"), [40], "the dark, which a device at home does not keep, lit at its own end: not held for the later lock")
    same(b.at("lock lock"), [50], "the lock 30 s after the device at home left")
}
do {
    var b = Pair(.away, lock: false)
    b.join(away: true, at: 1)
    b.leave(away: true, at: 10)
    b.run(to: 45)
    same(b.at("lock: " + PW.lastLeft(G)) + b.at("lock lock"), [], "the lock's switch off: darkening alone, no lock's wait and no lock")
    same(b.at("dark lift"), [40], "the dark lit at its own wait's end")
}

do {
    // Run 6's defaults beside the lock: dark 5 s after the last device leaves, the pointer hidden. With the lock on, the
    // black holds until its lock shows whatever the dark's wait (nothing changed for #402), and the pointer shows for the
    // lock screen as it comes in front, then the black lifts under it.
    var b = Pair(.away, lock: true, wait: S, pointer: true)
    b.join(away: true, at: 1)
    b.leave(away: true, at: 10)
    b.run(to: 45)
    same(b.at("pointer hide"), [1], "the pointer hidden at the connect")
    same(b.at("dark: " + W.holding), [15], "the dark's 5 s over while the lock's 30 s run: held")
    same(b.at("lock lock"), [40], "the lock at its own wait's end")
    same(b.at("pointer show"), [41], "the pointer shown for the lock screen as it shows")
    same(b.at("dark lift"), [41], "and the black lifted under it then, never before")
}
do {
    var b = Pair(.away, lock: false, wait: S, pointer: true)
    b.join(away: true, at: 1)
    b.leave(away: true, at: 10)
    b.run(to: 20)
    same(b.at("dark lift"), [15], "the lock off: lit 5 s after the last device left")
    same(b.at("pointer show"), [15], "the pointer shown with it")
    let show = b.log.firstIndex { $0.what == "pointer show" }, lift = b.log.firstIndex { $0.what == "dark lift" }
    check(show != nil && lift != nil && show! < lift!, "before the black comes down")
}

// Wait before locking (2026-12-08; Noah: "Make it a choice of 5 or 30 like darkening has") beside the darkening, every
// combination: the dark's wait (5 or 30), the lock's (5 or 30), a device that left or a dropped connection, Stay dark 30
// seconds if a connection drops on or off. The lock comes at its own wait after a leave and at 30 s after a drop whatever
// its choice; the black never lifts before the lock shows (the room never sees the desktop between them), and lifts at
// the later of its own wait and the lock's confirmation. A drop back within 30 s finds the Mac neither locked nor lit.
do {
    for darkWait in [S, G] {
        for lockWait in [S, G] {
            for drop in [false, true] {
                for covers in [true, false] {
                    let what = "dark \(Int(darkWait)) s, lock \(Int(lockWait)) s, a \(drop ? "drop" : "leave"), drops covered \(covers)"
                    var b = Pair(.any, lock: true, wait: darkWait, lockWait: lockWait, covers: covers)
                    b.join(away: false, at: 1)
                    b.leave(away: false, at: 10, dropped: drop)
                    b.run(to: 60)
                    let lockAt = 10 + (drop ? G : lockWait)
                    same(b.at("lock lock"), [lockAt], what + ": the lock at \(Int(lockAt - 10)) s")
                    let ownEnd = 10 + (drop && covers ? max(darkWait, G) : darkWait)
                    let lift = b.at("dark lift")
                    check(lift.count == 1 && lift[0] >= lockAt + 1 - 1e-9, what + ": never lit before the lock shows (\(lift))")
                    check(lift.count == 1 && lift[0] >= lockAt && lift[0] <= max(ownEnd, lockAt + 1) + D.tick + 1e-9,
                          what + ": lit at the later of its own wait (\(ownEnd)) and the lock shown (\(lockAt + 1)): \(lift)")
                    // The same departure, back 15 s later.
                    var c = Pair(.any, lock: true, wait: darkWait, lockWait: lockWait, covers: covers)
                    c.join(away: false, at: 1)
                    c.leave(away: false, at: 10, dropped: drop)
                    c.join(away: false, at: 25)
                    c.run(to: 70)
                    if drop {
                        same(c.at("lock lock"), [], what + ", back 15 s later: never locked")
                        same(c.at("dark lift"), [], what + ", back 15 s later: never lit")
                    } else if lockWait == S {
                        same(c.at("lock lock"), [15], what + ", back 15 s later: locked at 5 s, before it came back")
                    }
                }
            }
        }
    }
    // The lines of a drop with 5 s chosen.
    var b = Pair(.any, lock: true, wait: S, lockWait: S)
    b.join(away: false, at: 1)
    b.leave(away: false, at: 10, dropped: true)
    same(b.at("lock: " + PW.lastDropped(G)), [10], "lock 5 s, a drop: the lock's line says the drop's 30 s")
    same(b.at("dark: " + W.lastDropped(G, keyLights: false)), [10], "and the dark's its 30 s")
}

// MARK: - A model of the glue, both rules together, through random sessions

/// SplitMix64: the same sessions every run.
struct Rng {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func below(_ n: Int) -> Int { Int(next() % UInt64(n)) }
    mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
}

var violations: [String: Int] = [:]
var firstViolation: [String: String] = [:]
func violated(_ name: String, _ what: String) {
    violations[name, default: 0] += 1
    if firstViolation[name] == nil { firstViolation[name] = what }
}

let runs = 20_000
let eps = 1e-9
var raises = 0, lifts = 0, keyLocks = 0, holds = 0, takenBacks = 0, deviceUnlocks = 0, waitsLit = 0, fallbackRuns = 0
var holdsBegun = 0, onlyAwayHolds = 0, visitsAtHomeLetGo = 0, onlyAwayEndedWaits = 0, displayOnLocks = 0
var pointerHides = 0, keyLights = 0
/// Rule 15, renewed (run 7): the renewals made, those of the look, the lines that it still shows.
var renewals = 0, lookRenewals = 0, stillShows = 0
/// Run 9: clicks taken, drops covered, raw takebacks and their undoing, VoiceOver's locks, visits the lock spared.
var shortLockLocks = 0, dropLockLocks = 0
var clicksTakenCount = 0, dropsCovered = 0, rawTakebacks = 0, rawUndone = 0, voiceOverLocks = 0, visitsSpared = 0
/// Every renewal's line, and its cause and read (`I13`: each once per raise).
let renewalLines = Dictionary(uniqueKeysWithValues: DarkenPolicy.PointerCause.allCases.flatMap { c in
    [true, false].map { (W.pointerRenewed(c, showing: $0), "\(c.rawValue) \($0)") }
})
/// The dark's waits the model draws from: shorter than the lock's, as long, and longer (a test host's).
let waits = [1.0, 2.0, 6.0]
var rng = Rng(state: 0x5111_DA2C)
for run in 0..<runs {
    let under = rng.below(5) != 0
    if !under { fallbackRuns += 1 }
    let scopes: [HostConfig.Darken] = [.off, .away, .any]
    var scope = scopes[rng.below(3)]
    var keysLock = rng.below(4) != 0
    var lockOn = rng.below(2) == 0
    // Part 1's two other switches (the review of PR #400, follow-up 2): its display, and only after a device away.
    var lockSleeps = rng.below(3) != 0
    var lockOnlyAway = rng.below(3) == 0
    let lockGrace = rng.below(3) == 0 ? 2.0 : 6.0
    // Wait before locking (2026-12-08): the drop's own, or a shorter one for a device that left.
    let lockChoice = rng.below(2) == 0 ? lockGrace : 1.0
    // Run 6's two (Noah, 2026-11-24): Settings' wait after the last device leaves, and Hide the pointer too.
    var wait = waits[rng.below(3)]
    var waitMax = wait
    var hides = rng.below(4) != 0
    // Run 9's three: the drop's cover, VoiceOver's lock, and the lock's Not if you unlocked it here meanwhile (which the
    // glue gives the lock only while darkening is on, as the coordinator's `sparesUnlockHere` does).
    var covers = rng.below(4) != 0
    var voLocks = rng.below(4) != 0
    var spares = rng.below(3) != 0
    var d = D.State(scope: scope, keysLock: keysLock, lockAfterSession: lockOn, wait: wait, hidesPointer: hides, coversDrops: covers,
                    voiceOverLocks: voLocks, lockGrace: lockGrace, underLockScreen: under)
    var p = PrivacyPolicy.State(on: lockOn, sleeps: lockSleeps, onlyAway: lockOnlyAway, grace: lockGrace, wait: lockChoice,
                                sparesUnlockHere: spares && scope != .off)
    var t = 0.0
    var sessions: [Bool] = []           // each connected session's away flag
    var mac: PrivacyPolicy.Mac = .unlocked
    var screens = 1 + rng.below(2)
    var quit = false
    var windows = false                 // what the glue did with the black windows
    var pointerGlue = false             // and with the pointer
    var saidRenewals: Set<String> = []  // the renewals' lines said since the black last came down (I13)
    var saidStill = false               // and the line that it still shows
    var looksInRow = 0                  // the looks in a row that read showing since the pointer was last hidden or read hidden
    var lastCountingAt: Double? = nil   // when the sessions that darken last dropped to none, while none is connected
    var lastAsk: Double? = nil
    var deviceTypedAt: Double? = nil
    var takenBack = false
    var lockWaitFor: Double? = nil      // the departure that started the dark's wait and the lock's own (its line said)
    var holdAllowed = false             // the dark's wait's departure left no session with the lock on, and nothing since ended that
    var lockShowsAt: Double? = nil      // a lock asked: the reading says locked then
    var pendingCall: PrivacyPolicy.Call? = nil
    var callFor = 0                     // 1: the dark's lock, 2: the lock rule's
    var nextTick: Double? = nil
    var clicksGlue = false              // run 9: what the glue did with the Mac's own clicks
    var rawUp = false                   // run 9: the witnesses say unlocked before the settle
    var provisional = false             // and that took the Mac back (undone if they say locked again first)
    var rawOwn: Bool? = nil             // the unlock decided at the raw moment
    var unlockedHereModel = false       // the visit's last unlock the darkening told the lock was at the Mac
    var lockDepAt: Double? = nil        // 2026-12-08: when the lock's wait under way started, and whether a drop started it
    var lockDepDropped = false

    func counting() -> Int { sessions.filter { D.counts(scope, away: $0) }.count }

    _ = d.screens(screens, at: 0)
    _ = d.reading(.unlocked, at: 0)

    func apply(_ actions: [A], from event: String) {
        for a in actions {
            switch a {
            case .raise:
                raises += 1
                if windows { violated("I6", "run \(run): raise while up (\(event)) at \(t)") }
                windows = true
            case .lift:
                lifts += 1
                if !windows { violated("I6", "run \(run): lift while down (\(event)) at \(t)") }
                if clicksGlue { violated("I14", "run \(run): the black lifted still taking clicks (\(event)) at \(t)") }
                if pointerGlue { violated("I11", "run \(run): the black lifted with the pointer still hidden (\(event)) at \(t)") }
                windows = false
                saidRenewals = []
                saidStill = false
                // I8: never down while the lock its departure started is under way, within the hold's bound.
                if let dep = lockWaitFor, event == "tick", p.pending, t < dep + lockGrace + D.lockConfirm + D.holdSlack - eps {
                    violated("I8", "run \(run): lit \(t - dep) s after the departure while the lock is under way")
                }
            case .lock:
                keyLocks += 1
                if event == "voiceover" { voiceOverLocks += 1 }
                if event != "key" && event != "click" && event != "voiceover" { violated("I4", "run \(run): a lock from \(event) at \(t)") }
                // VoiceOver's lock (run 9) follows its own switch, keys locking or passing.
                if !(event == "voiceover" ? voLocks : keysLock) || quit || takenBack || mac != .unlocked || !windows {
                    violated("I4", "run \(run): a lock (\(event)) with keys \(keysLock), VoiceOver \(voLocks), quit \(quit), taken back \(takenBack), \(mac), up \(windows)")
                }
                if let l = lastAsk, t - l < D.lockConfirm - eps { violated("I4", "run \(run): a lock \(t - l) s after the last") }
                lastAsk = t
                // The lock call: unavailable now and then; made, the reading says locked soon, late, or never.
                if rng.below(6) == 0 {
                    pendingCall = .unavailable(PW.unavailableLog); callFor = 1
                } else {
                    lockShowsAt = rng.below(4) != 0 ? t + rng.unit() * 4 : nil
                }
            case .pointer(let hidden):
                if hidden { pointerHides += 1 }
                if hidden && !windows { violated("I11", "run \(run): the pointer hidden with the black down (\(event)) at \(t)") }
                if hidden == pointerGlue { violated("I11", "run \(run): the pointer told \(hidden) twice (\(event)) at \(t)") }
                pointerGlue = hidden
                if hidden { looksInRow = 0 }
            case .clicks(let taken):
                // I14 (run 9): the clicks taken only while the black is up and no session at all is connected.
                if taken {
                    clicksTakenCount += 1
                    if !windows || !sessions.isEmpty { violated("I14", "run \(run): clicks taken with the black \(windows), \(sessions.count) sessions (\(event)) at \(t)") }
                }
                if taken == clicksGlue { violated("I14", "run \(run): clicks told \(taken) twice (\(event)) at \(t)") }
                clicksGlue = taken
            case .unlockedHere(let here):
                // Run 9: the glue tells the lock (PrivacyLock.unlocked(here:)).
                if p.sessions > 0 || p.waitingSince != nil { unlockedHereModel = here }
                applyLock(p.unlocked(here: here, at: t))
            case .renewPointer:
                renewals += 1
                // I13: only while the glue has the pointer hidden, and only from a renewal's event.
                if !pointerGlue { violated("I13", "run \(run): the pointer renewed while not hidden (\(event)) at \(t)") }
                if !event.hasPrefix("renew") { violated("I13", "run \(run): a renewal from \(event) at \(t)") }
            case .hint, .look:
                break
            case .line(let l):
                // I13: each renewal's line once per cause and read in a raise, and the line that it still shows once.
                if let key = renewalLines[l] {
                    if !saidRenewals.insert(key).inserted { violated("I13", "run \(run): \(key)'s line said twice in a raise at \(t)") }
                }
                if l == W.pointerStillShows {
                    stillShows += 1
                    if saidStill { violated("I13", "run \(run): that it still shows said twice in a raise at \(t)") }
                    saidStill = true
                }
                if l == W.takenBack || l == W.takenBackNone { takenBacks += 1 }
                if l.hasPrefix("Privacy: unlocked from") { deviceUnlocks += 1 }
                if l == W.lit && event == "tick" { waitsLit += 1 }
            }
        }
    }

    /// The lock's actions; whether its wait started (its own line says so, whatever its switches decided).
    @discardableResult
    func applyLock(_ actions: [PrivacyPolicy.Action]) -> Bool {
        var started = false
        for a in actions {
            switch a {
            case .lock:
                // I17 (2026-12-08): never sooner than the choice after a leave, nor than the drop's wait after a drop.
                if let at = lockDepAt, t - at < (lockDepDropped ? max(lockChoice, lockGrace) : lockChoice) - eps {
                    violated("I17", "run \(run): the lock \(t - at) s after a \(lockDepDropped ? "drop" : "leave") (choice \(lockChoice), drop \(lockGrace))")
                }
                if lockDepDropped { dropLockLocks += 1 } else if lockChoice < lockGrace { shortLockLocks += 1 }
                // I15 (run 9): the lock never locks a visit whose last told unlock was at the Mac, with its switch on.
                if p.sparesUnlockHere && unlockedHereModel {
                    violated("I15", "run \(run): the lock locked although the visit's last unlock was here, at \(t)")
                }
                if rng.below(6) == 0 { pendingCall = .unavailable(PW.unavailableLog); callFor = 2 }
                else { lockShowsAt = rng.below(4) != 0 ? t + rng.unit() * 4 : nil }
            case .line(let l):
                if l.hasPrefix("Privacy: the last device left; this Mac locks in ")
                    || l.hasPrefix("Privacy: the last device’s connection dropped; this Mac locks in ") { started = true }
                if l == PW.notAway { visitsAtHomeLetGo += 1 }
                if l == PW.nowOnlyAway { onlyAwayEndedWaits += 1 }
                if l == PW.locked { displayOnLocks += 1 }
                if l == PW.notAfterUnlockHere || l == PW.unlockedHereInWait { visitsSpared += 1; unlockedHereModel = false }
                if l == PW.unlockedHereInWait { lockWaitFor = nil }
            default: break
            }
        }
        return started
    }

    /// I1, I2, I3 after every event.
    func invariants(_ event: String) {
        if d.up != d.shouldBeUp { violated("I1", "run \(run): up \(d.up), should \(d.shouldBeUp) after \(event) at \(t)") }
        if windows != d.up { violated("I6", "run \(run): the glue's windows \(windows), the rule's \(d.up) after \(event)") }
        let wanted = scope != .off && counting() > 0 && screens > 0 && !quit && !takenBack && (under || mac == .unlocked)
        if wanted && !windows { violated("I1", "run \(run): down with a session that darkens after \(event) at \(t)") }
        if windows && (scope == .off || quit || screens == 0) { violated("I2", "run \(run): up with scope \(scope), quit \(quit), screens \(screens)") }
        if windows, counting() == 0, let since = lastCountingAt,
           t - since > max(waitMax, lockGrace + D.lockConfirm + D.holdSlack) + D.lockConfirm + 2 * D.tick + eps {
            violated("I3", "run \(run): up \(t - since) s after the last session that darkens (\(event))")
        }
        // I11: the pointer hidden exactly while the black is up on a Mac read unlocked, with Hide the pointer too on.
        if pointerGlue != (windows && hides && mac == .unlocked) {
            violated("I11", "run \(run): the pointer hidden \(pointerGlue) with the black \(windows), \(mac), its switch \(hides) after \(event) at \(t)")
        }
        if takenBack != d.takenBack { violated("I5", "run \(run): taken back \(d.takenBack), the model's \(takenBack) after \(event)") }
        // I14 (run 9): taken exactly while up with no session at all and a click would act (light, or lock with keys locking).
        let wantClicks = windows && sessions.isEmpty && (d.lightsAtKey || (keysLock && !d.keysPass))
        if clicksGlue != wantClicks { violated("I14", "run \(run): clicks taken \(clicksGlue), want \(wantClicks) after \(event) at \(t)") }
    }

    /// A session registers (the last of `new`, its route with it) or leaves, in the server's order: at a registration
    /// the count first (the lock's `sessions`, then `joined(away:)`: onClientCountChanged comes before
    /// onClientConnected), then the dark's sessions and the wake; at a departure the dark's first (onClientDisconnected
    /// comes before onClientCountChanged), then the lock's count. Each callback is a main-actor Task of its own.
    func setSessions(_ new: [Bool], _ event: String, dropped: Bool = false) {
        let before = counting()
        let darkBefore = d.wantsDark
        let joining = new.count > sessions.count ? new.last : nil
        if sessions.isEmpty, !new.isEmpty, p.waitingSince == nil { unlockedHereModel = false }    // a visit starts
        sessions = new
        if counting() == 0 { if before > 0 { lastCountingAt = t } } else { lastCountingAt = nil }
        if sessions.isEmpty { takenBack = false; provisional = false }
        var lockStarted = false
        if let away = joining {
            lockStarted = applyLock(p.sessions(sessions.count, at: t))
            p.joined(away: away)
        }
        let a = d.sessions(away: sessions.filter { $0 }.count, home: sessions.filter { !$0 }.count, dropped: dropped, at: t)
        if a.contains(where: { if case .line(let l) = $0 { return l.hasPrefix("Privacy: the last device’s connection dropped") } else { return false } }) {
            dropsCovered += 1
            if !(dropped && covers) { violated("I16", "run \(run): a drop's line for a leave or with the cover off at \(t)") }
        }
        apply(a, from: event)
        // I9 (rule 5): a session that darkens is up when the dark's call returns, before the wake is declared; and only
        // a session that darkens joining raises.
        let wanted = scope != .off && counting() > 0 && screens > 0 && !quit && !takenBack && (under || mac == .unlocked)
        if wanted && !windows { violated("I9", "run \(run): not up when \(event) returned, before the wake, at \(t)") }
        if a.contains(.raise), counting() <= before { violated("I9", "run \(run): a raise from \(event) with no session that darkens joining") }
        if joining == nil {
            // The glue tells the lock how it ended before its count (2026-12-08).
            p.departed(dropped: dropped)
            lockStarted = applyLock(p.sessions(sessions.count, at: t))
            if lockStarted { lockDepAt = t; lockDepDropped = dropped }
        }
        // The dark's wait started at this departure: whether the lock may hold it (no session left, the lock on), and,
        // for I8, whether the lock's own wait started with it (Only after a device away from home lets a visit at home go).
        if !sessions.isEmpty { lockWaitFor = nil; holdAllowed = false }
        if before > 0, counting() == 0, darkBefore {
            holdAllowed = sessions.isEmpty && lockOn
            lockWaitFor = lockStarted ? t : nil
        }
        invariants(event)
    }

    while t < 120 && !(quit && t > 1) {
        t += 0.05 + rng.unit() * 1.5
        // The ticks due by now, both rules, the lock's first (each runs on its own Task; the order is not promised, so
        // the dark's hold looks at the lock's `pending` either way).
        while let due = nextTick, due <= t {
            let saved = t
            t = due
            if lockShowsAt.map({ $0 <= t }) ?? false, mac == .unlocked {
                mac = .screenLocked; lockShowsAt = nil
                apply(d.reading(mac, at: t), from: "reading")
                applyLock(p.tick(at: t, mac: mac, display: screens > 0 ? .screen : .nowhere(.cannotMake)))
                invariants("reading")
            }
            let wasHolding = d.holdingSince != nil
            var lockHolds = false
            if rng.below(2) == 0 {
                applyLock(p.tick(at: t, mac: mac, display: screens > 0 ? .screen : .nowhere(.cannotMake)))
                lockHolds = p.pending
                apply(d.tick(at: t, lockHolds: lockHolds), from: "tick")
            } else {
                lockHolds = p.pending
                apply(d.tick(at: t, lockHolds: lockHolds), from: "tick")
                applyLock(p.tick(at: t, mac: mac, display: screens > 0 ? .screen : .nowhere(.cannotMake)))
            }
            if d.holdingSince != nil { holds += 1 }
            // I10: a hold begins only for a departure that left no session with the lock's switch on (nothing since ending
            // that: a session, the lock's switch off, a change of scope, taken back), while the lock's rule has its wait
            // or a confirmation under way.
            if !wasHolding, d.holdingSince != nil {
                holdsBegun += 1
                if lockOnlyAway { onlyAwayHolds += 1 }
                if !holdAllowed || !lockHolds {
                    violated("I10", "run \(run): a hold begun at \(t) (allowed \(holdAllowed), the lock under way \(lockHolds))")
                }
            }
            invariants("tick")
            t = saved
            nextTick = (d.pending || p.pending) ? due + D.tick : nil
        }
        if let call = pendingCall {
            pendingCall = nil
            if callFor == 1 { apply(d.called(call, at: t), from: "call") } else { applyLock(p.called(call, at: t)) }
            invariants("call")
        }
        guard !quit else { break }
        switch rng.below(23) {
        case 0, 1, 2:
            setSessions(sessions + [rng.below(2) == 0], "join")
        case 3, 4:
            if !sessions.isEmpty { var s = sessions; s.remove(at: rng.below(s.count)); setSessions(s, "leave", dropped: rng.below(3) == 0) }
        case 5:
            // A move: the new connection first, then the old one's departure.
            if !sessions.isEmpty {
                let i = rng.below(sessions.count)
                setSessions(sessions + [rng.below(2) == 0], "move")
                var s = sessions; s.remove(at: i); setSessions(s, "move")
            }
        case 6:
            // The Mac's own lock (⌃⌘Q), another user, or back.
            let options: [PrivacyPolicy.Mac] = [.screenLocked, .offConsole, .unlocked]
            let new = options[rng.below(3)]
            if new != mac {
                let was = mac
                mac = new
                if new == .unlocked, was != .unlocked, rawOwn == nil, d.wantsDark {
                    let devices = was == .screenLocked && (deviceTypedAt.map { t - $0 <= D.remoteUnlockWindow } ?? false)
                    if !devices { takenBack = !sessions.isEmpty; lockWaitFor = nil; holdAllowed = false }
                }
                if new == .unlocked { deviceTypedAt = nil; rawOwn = nil; rawUp = false; provisional = false }
                if new != .unlocked, was == .unlocked { rawUp = false }
                apply(d.reading(new, at: t), from: "reading")
                if lockShowsAt != nil, new != .unlocked { lockShowsAt = nil }
                applyLock(p.tick(at: t, mac: mac, display: screens > 0 ? .screen : .nowhere(.cannotMake)))
                invariants("reading")
            }
        case 7:
            // A paired device types at the locked screen.
            if mac == .screenLocked, !sessions.isEmpty, rng.below(2) == 0 {
                d.deviceInputAtLockedScreen("iPad", at: t)
                deviceTypedAt = t
            }
        case 8, 9, 10:
            let kinds: [D.Local] = [.key, .click, .move]
            let k = kinds[rng.below(3)]
            let tagged = rng.below(4) == 0
            // I12: a person's key or click in a wait with no lock to follow lights the screen at once and asks no lock;
            // never while the lock its departure started is under way.
            let lights = !tagged && k != .move && d.lightsAtKey && windows && mac == .unlocked && !quit
            let a = d.local(k, tagged: tagged, at: t)
            if tagged, !a.isEmpty { violated("I7", "run \(run): Sill's own \(k) did \(a)") }
            apply(a, from: k == .key ? "key" : k == .click ? "click" : "move")
            if lights {
                keyLights += 1
                if a.contains(.lock) || windows { violated("I12", "run \(run): a \(k) in a wait with no lock to follow did \(a) at \(t)") }
                if lockWaitFor != nil { violated("I12", "run \(run): lit by a \(k) while the lock its departure started is under way") }
            } else if a.contains(.line(W.litByKey)) {
                violated("I12", "run \(run): lit by a \(k) outside a wait with no lock to follow at \(t)")
            }
            invariants("local")
        case 11:
            let newScope = scopes[rng.below(3)], newKeys = rng.below(4) != 0, newLock = rng.below(2) == 0
            let newSleeps = rng.below(3) != 0, newOnlyAway = rng.below(3) == 0
            let newWait = waits[rng.below(3)], newHides = rng.below(4) != 0
            wait = newWait; waitMax = max(waitMax, newWait); hides = newHides
            if newScope != scope || newKeys != keysLock { takenBack = false; provisional = false }
            let wasCounting = counting()
            scope = newScope; keysLock = newKeys
            if newScope != d.scope { lockWaitFor = nil; holdAllowed = false }
            if newLock != lockOn, !newLock { lockWaitFor = nil; holdAllowed = false }
            if counting() == 0, wasCounting > 0 || newScope != d.scope { lastCountingAt = t }
            if counting() > 0 { lastCountingAt = nil }
            lockOn = newLock; lockSleeps = newSleeps; lockOnlyAway = newOnlyAway
            // As setTarget gives them: the lock's (PrivacyLock.switched: its display, the switch, only away), then the dark's.
            p.setSleeps(lockSleeps)
            let lockActions = p.switched(lockOn, at: t) + p.setOnlyAway(lockOnlyAway, at: t) + p.setSparesUnlockHere(spares && newScope != .off, at: t)
            if lockActions.contains(.line(PW.nowOnlyAway)) { lockWaitFor = nil }
            applyLock(lockActions)
            apply(d.switched(scope: newScope, keysLock: newKeys, lockAfterSession: newLock, wait: newWait, hidesPointer: newHides, at: t), from: "switch")
            invariants("switch")
        case 12:
            screens = rng.below(4) == 0 ? 0 : 1 + rng.below(3)
            apply(d.screens(screens, at: t), from: "screens")
            invariants("screens")
        case 14, 15, 19, 20:
            // Rule 15, renewed (run 7): the displays changed, a step, Sill's warp or the look, with what the pointer reads
            // (four of the 23 draws since run 9; and the look five times in eight since run 9's first run, which saw the line
            // that it still shows only twice in 20000 sessions with the four causes alike: it takes three looks in a row).
            let cause = rng.below(2) == 0 ? DarkenPolicy.PointerCause.look : DarkenPolicy.PointerCause.allCases[rng.below(4)]
            let reads: [Bool?] = [true, false, nil]
            let read = reads[rng.below(3)]
            let hidden = pointerGlue
            let a = d.pointerCheck(cause, showing: read)
            let renewed = a.contains(.renewPointer(cause))
            // I13: nothing while not hidden; after an event always; at a look only when it reads showing, at most
            // `lookTries` in a row, the next saying once in a raise that it still shows.
            if !hidden, !a.isEmpty { violated("I13", "run \(run): \(cause) did \(a) with the pointer not hidden at \(t)") }
            if hidden, cause != .look, !renewed { violated("I13", "run \(run): \(cause) did not renew (read \(String(describing: read))) at \(t)") }
            if hidden, cause == .look {
                if read == true { looksInRow += 1 } else { looksInRow = 0 }
                let should = read == true && looksInRow <= D.lookTries
                if renewed != should {
                    violated("I13", "run \(run): the look renewed \(renewed) with read \(String(describing: read)), \(looksInRow) in a row, at \(t)")
                }
                let still = read == true && looksInRow == D.lookTries + 1 && !saidStill
                if a.contains(.line(W.pointerStillShows)) != still {
                    violated("I13", "run \(run): that it still shows \(!still) after \(looksInRow) looks in a row at \(t)")
                }
                if renewed { lookRenewals += 1 }
            }
            apply(a, from: "renew " + cause.rawValue)
            invariants("renew")
        case 16:
            // Run 9: the witnesses say unlocked before the gate's settle (rule 8 at the raw unlock), or locked again.
            if mac != .unlocked, !rawUp {
                let own = !(mac == .screenLocked && (deviceTypedAt.map { t - $0 <= D.remoteUnlockWindow } ?? false))
                let takes = own && d.wantsDark
                // Taken back holds only the sessions connected now (Noah's test, 2026-12-08).
                if takes { takenBack = !sessions.isEmpty; lockWaitFor = nil; holdAllowed = false; rawTakebacks += 1 }
                provisional = takes && takenBack
                rawOwn = own
                rawUp = true
                apply(d.raw(unlocking: true, at: t), from: "raw")
                invariants("raw")
            } else if mac != .unlocked, rawUp, rng.below(2) == 0 {
                if provisional { takenBack = false; rawUndone += 1 }
                provisional = false
                rawOwn = nil
                rawUp = false
                apply(d.raw(unlocking: false, at: t), from: "raw")
                invariants("raw")
            }
        case 17:
            // Run 9: VoiceOver turns on, with or without input of Sill's own just before.
            let ago: Double? = [nil, 0.5, 5.0][rng.below(3)]
            let a = d.voiceOver(on: rng.below(4) != 0, ownInputAgo: ago, at: t)
            apply(a, from: "voiceover")
            if a.contains(.lock), let ago, ago <= D.ownKeyQuiet { violated("I7", "run \(run): VoiceOver Sill's own input started locked at \(t)") }
            invariants("voiceover")
        case 18:
            // Run 9: the three new switches, as setTarget gives them (the lock's only while darkening is on).
            covers = rng.below(4) != 0; voLocks = rng.below(4) != 0; spares = rng.below(3) != 0
            applyLock(p.setSparesUnlockHere(spares && scope != .off, at: t))
            apply(d.switched(scope: scope, keysLock: keysLock, lockAfterSession: lockOn, coversDrops: covers, voiceOverLocks: voLocks, at: t),
                  from: "switch")
            invariants("switch")
        case 13:
            if rng.below(30) == 0 {
                quit = true
                apply(d.quit(at: t), from: "quit")
                applyLock(p.quit())
                if windows { violated("I2", "run \(run): up after the quit") }
                if pointerGlue { violated("I11", "run \(run): the pointer hidden after the quit") }
            }
        default:
            break
        }
        if nextTick == nil, d.pending || p.pending { nextTick = t + D.tick }
    }
}
for name in ["I1", "I2", "I3", "I4", "I5", "I6", "I7", "I8", "I9", "I10", "I11", "I12", "I13", "I14", "I15", "I16", "I17"] {
    check(violations[name] == nil, "\(runs) random sessions hold \(name)" + (violations[name].map { ": \($0) violations, e.g. \(firstViolation[name]!)" } ?? ""))
}
check(raises > 10_000 && lifts > 10_000 && keyLocks > 1_000 && holds > 100 && takenBacks > 500 && deviceUnlocks > 100 && waitsLit > 1_000 && fallbackRuns > 1_000,
      "the random sessions reach what they test: \(raises) raises, \(lifts) lifts, \(keyLocks) locks at a key, \(holds) ticks held for a lock, "
      + "\(takenBacks) taken back, \(deviceUnlocks) devices' unlocks, \(waitsLit) waits that ended lit, \(fallbackRuns) runs with the fallback")
check(holdsBegun > 100 && onlyAwayHolds > 20 && visitsAtHomeLetGo > 100 && onlyAwayEndedWaits > 10 && displayOnLocks > 50,
      "and part 1's switches with each session's route beside the dark: \(holdsBegun) holds begun, \(onlyAwayHolds) of them under only "
      + "after a device away, \(visitsAtHomeLetGo) visits at home the lock let go, \(onlyAwayEndedWaits) lock waits only away ended, "
      + "\(displayOnLocks) locks with the display left on")
check(pointerHides > 2_000 && keyLights > 100,
      "and run 6's: \(pointerHides) pointers hidden, \(keyLights) keys or clicks in a wait with no lock to follow, each lighting the screen")
check(renewals > 2_000 && lookRenewals > 300 && stillShows > 5,
      "and run 7's: \(renewals) renewals of the pointer's hide, \(lookRenewals) of them at a look, \(stillShows) lines that it still shows")
check(clicksTakenCount > 1_000 && dropsCovered > 300 && rawTakebacks > 100 && rawUndone > 20 && voiceOverLocks > 100 && visitsSpared > 50,
      "and run 9's: \(clicksTakenCount) times the black took the clicks, \(dropsCovered) drops covered, \(rawTakebacks) takebacks at the raw "
      + "unlock (\(rawUndone) undone), \(voiceOverLocks) locks at VoiceOver, \(visitsSpared) visits the lock spared")

check(shortLockLocks > 100 && dropLockLocks > 100,
      "and Wait before locking's (2026-12-08): \(shortLockLocks) locks after a leave under the short choice, \(dropLockLocks) after a drop")

print("darken: \(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
