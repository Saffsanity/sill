// LidLock (Sources/SillHost/LidLock.swift) on its own, and its wiring read as text. Noah's try of PR #533 (2026-12-15,
// a MacBook with no monitor, an iPad, his Lock Screen setting "immediately") and his decision the same night: "No switch.
// Closing the Mac lid should lock the mac even if Sill is connected. We need the lock screen to show correctly on Sill
// when the lid is closed."
//   swiftc -O Sources/SillHost/LidLock.swift Tests/checks/lid-lock/main.swift -o .build/checks/lid-lock/check
import CoreGraphics
import Foundation

var passed = 0, failed = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String) {
    if ok { passed += 1 } else { failed += 1; print("FAIL \(what())") }
}

// MARK: The Lock Screen setting

check(LidLock.password(sysadminctl: "2026-12-15 21:58:02.134 sysadminctl[43189:30962864] screenLock delay is immediate\n") == .after(0),
      "Noah's Mac: immediately")
check(LidLock.password(sysadminctl: "x sysadminctl[1:2] screenLock delay is 300 seconds\n") == .after(300), "a delay of 300 s")
check(LidLock.password(sysadminctl: "x sysadminctl[1:2] screenLock is off\n") == .never, "off: never asks")
check(LidLock.password(sysadminctl: "") == .unknown && LidLock.password(sysadminctl: "something else") == .unknown,
      "no answer, or words not known: not known")
check(LidLock.password(sysadminctl: "warning: a line\nscreenLock delay is 5 seconds") == .after(5), "the answer on any line")

// MARK: The lock

let t0 = 1000.0
func fresh(open: Bool = true) -> LidLock.Watch {
    var w = LidLock.Watch()
    _ = w.look(lidClosed: !open, realScreens: open ? 1 : 0, mac: .unlocked, password: .after(0), at: t0 - 100)
    return w
}

var w = fresh()
check(w.look(lidClosed: true, realScreens: 0, mac: .unlocked, password: .after(0), at: t0) == .wait(until: t0 + LidLock.settle),
      "the lid closes, nothing but Sill's display: wait the settle first (a lock macOS makes is seen in it)")
check(w.look(lidClosed: true, realScreens: 0, mac: .unlocked, password: .after(0), at: t0 + 0.5) == .wait(until: t0 + 1), "still waiting")
if case .lock(let line) = w.look(lidClosed: true, realScreens: 0, mac: .unlocked, password: .after(0), at: t0 + 1) {
    check(line.hasPrefix("Lid: closed with no real screen working") && line.contains("immediately"), "the line says why it locked")
} else { check(false, "locked at the settle's end") }
check(w.look(lidClosed: true, realScreens: 0, mac: .unlocked, password: .after(0), at: t0 + 2) == .none, "never twice for one closing")
check(w.look(lidClosed: true, realScreens: 0, mac: .locked, password: .after(0), at: t0 + 3) == .none
      && w.look(lidClosed: true, realScreens: 0, mac: .unlocked, password: .after(0), at: t0 + 60) == .none,
      "the person's unlock from the device stands with the lid still closed")
_ = w.look(lidClosed: false, realScreens: 1, mac: .unlocked, password: .after(0), at: t0 + 100)
check(w.look(lidClosed: true, realScreens: 0, mac: .unlocked, password: .after(0), at: t0 + 200) == .wait(until: t0 + 201)
      && w.look(lidClosed: true, realScreens: 0, mac: .unlocked, password: .after(0), at: t0 + 201) != .none,
      "opened and closed once more: locked again")

w = fresh(open: false)
check(w.look(lidClosed: true, realScreens: 0, mac: .unlocked, password: .after(0), at: t0) == .none
      && w.look(lidClosed: true, realScreens: 0, mac: .unlocked, password: .after(0), at: t0 + 50) == .none,
      "a lid closed at launch is no closing")
_ = w.look(lidClosed: false, realScreens: 1, mac: .unlocked, password: .after(0), at: t0 + 60)
check(w.look(lidClosed: true, realScreens: 0, mac: .unlocked, password: .after(0), at: t0 + 61) == .wait(until: t0 + 62),
      "after it opens, the next closing counts")
var first = LidLock.Watch()
check(first.look(lidClosed: true, realScreens: 0, mac: .unlocked, password: .after(0), at: t0) == .none, "the very first look, closed: no closing")

w = fresh()
check(w.look(lidClosed: true, realScreens: 1, mac: .unlocked, password: .after(0), at: t0) == .none
      && w.look(lidClosed: true, realScreens: 1, mac: .unlocked, password: .after(0), at: t0 + 30) == .none,
      "a real monitor still works: macOS's own behaviour, nothing")
check(w.look(lidClosed: true, realScreens: 0, mac: .unlocked, password: .after(0), at: t0 + 40) != .none,
      "the monitor unplugged with the lid still closed: locked (macOS would have slept)")

w = fresh()
_ = w.look(lidClosed: true, realScreens: 0, mac: .unlocked, password: .after(0), at: t0)
check(w.look(lidClosed: true, realScreens: 0, mac: .locked, password: .after(0), at: t0 + 0.4) == .none
      && w.look(lidClosed: true, realScreens: 0, mac: .unlocked, password: .after(0), at: t0 + 5) == .none,
      "macOS locked it by itself within the settle: Sill does not, and the unlock after stands")

w = fresh()
check(w.look(lidClosed: true, realScreens: 0, mac: .unlocked, password: .never, at: t0) == .none
      && w.look(lidClosed: true, realScreens: 0, mac: .unlocked, password: .never, at: t0 + 600) == .none,
      "a setting that never asks: not locked (macOS would not have asked)")
w = fresh()
check(w.look(lidClosed: true, realScreens: 0, mac: .unlocked, password: .after(300), at: t0) == .wait(until: t0 + 300)
      && w.look(lidClosed: true, realScreens: 0, mac: .unlocked, password: .after(300), at: t0 + 299) == .wait(until: t0 + 300)
      && w.look(lidClosed: true, realScreens: 0, mac: .unlocked, password: .after(300), at: t0 + 300) != .none,
      "a 300 s setting: locked 300 s after the closing, as macOS would ask")
w = fresh()
if case .lock(let line) = { _ = w.look(lidClosed: true, realScreens: 0, mac: .unlocked, password: .unknown, at: t0)
                            return w.look(lidClosed: true, realScreens: 0, mac: .unlocked, password: .unknown, at: t0 + 1) }() {
    check(line.contains("could not be read"), "an unreadable setting: locked at the settle's end, and the line says so")
} else { check(false, "an unreadable setting locks") }
w = fresh()
check(w.look(lidClosed: true, realScreens: 0, mac: .offConsole, password: .after(0), at: t0) == .none
      && w.look(lidClosed: true, realScreens: 0, mac: .unknown, password: .after(0), at: t0 + 2) == .none
      && w.look(lidClosed: true, realScreens: 0, mac: .unlocked, password: .after(0), at: t0 + 3) != .none,
      "off console or no reading yet: nothing then, locked once unlocked is read")
w = fresh()
_ = w.look(lidClosed: true, realScreens: 0, mac: .unlocked, password: .after(0), at: t0)
check(w.look(lidClosed: false, realScreens: 1, mac: .unlocked, password: .after(0), at: t0 + 0.5) == .none
      && w.look(lidClosed: false, realScreens: 1, mac: .unlocked, password: .after(0), at: t0 + 5) == .none,
      "the lid opened within the settle: nothing")

// Random sessions against the invariants.
struct Rng { var s: UInt64; mutating func next() -> UInt64 { s ^= s << 13; s ^= s >> 7; s ^= s << 17; return s }
             mutating func int(_ n: Int) -> Int { Int(next() % UInt64(n)) } }
var rng = Rng(s: 0x5111_1d10c)
var leftUnlocked = 0, lockedWithScreen = 0, twice = 0, afterLock = 0, locks = 0, closings = 0
for _ in 0..<20_000 {
    var watch = LidLock.Watch()
    var t = 0.0
    var closed = rng.int(2) == 0
    var real = rng.int(3) == 0 ? 1 : 0
    var mac: LidLock.Mac = .unlocked
    let password: LidLock.Password = [.after(0), .after(0), .after(5), .never, .unknown][rng.int(5)]
    var closingAt: Double? = nil, closingCounts = false, lockedThisClosing = false, sillLocks = 0
    var unlockedNoScreenSince: Double? = nil
    _ = watch.look(lidClosed: closed, realScreens: real, mac: mac, password: password, at: t)
    for _ in 0..<60 {
        t += [0.1, 0.5, 1, 3][rng.int(4)]
        switch rng.int(6) {
        case 0:
            closed.toggle()
            if closed { closingAt = t; closingCounts = true; lockedThisClosing = false; sillLocks = 0; closings += 1 } else { closingAt = nil; closingCounts = false }
        case 1: real = real == 0 ? 1 : 0
        case 2: if mac == .locked, rng.int(2) == 0 { mac = .unlocked } else if rng.int(4) == 0 { mac = .locked }
        default: break
        }
        if mac == .locked { lockedThisClosing = true }
        let d = watch.look(lidClosed: closed, realScreens: real, mac: mac, password: password, at: t)
        if case .lock = d {
            locks += 1; sillLocks += 1
            if real > 0 { lockedWithScreen += 1 }
            if sillLocks > 1 { twice += 1 }
            if lockedThisClosing { afterLock += 1 }
            mac = .locked; lockedThisClosing = true
        }
        // Never left unlocked: a closing Sill saw, no lock in it yet, unlocked with no real screen past the delay.
        if closed, closingCounts, !lockedThisClosing, mac == .unlocked, real == 0, password != .never {
            if unlockedNoScreenSince == nil { unlockedNoScreenSince = t }
            let delay: Double = { if case .after(let s) = password { return s }; return 0 }()
            if let c = closingAt, t >= c + max(delay, LidLock.settle) { leftUnlocked += 1 }
        } else { unlockedNoScreenSince = nil }
    }
}
check(leftUnlocked == 0, "20,000 random sessions: never left unlocked past the setting's delay (\(leftUnlocked))")
check(lockedWithScreen == 0, "never locked with a real screen working (\(lockedWithScreen))")
check(twice == 0, "never twice for one closing (\(twice))")
check(afterLock == 0, "never after a lock in the same closing (\(afterLock))")
check(locks > 2_000 && closings > 50_000, "the random sessions reach what they test: \(locks) locks in \(closings) closings")

// MARK: The main display

check(LidLock.arrangement(sills: 183, main: 1, realScreens: 0, madeMain: false, tried: nil) == .makeMain(sills: 183, was: 1),
      "no real screen, the closed lid's screen still main: Sill's display made main")
check(LidLock.arrangement(sills: 183, main: 183, realScreens: 0, madeMain: false, tried: nil) == .leave, "Sill's display main already: left")
check(LidLock.arrangement(sills: 183, main: 1, realScreens: 1, madeMain: false, tried: nil) == .leave, "a real screen works: nothing changes")
check(LidLock.arrangement(sills: nil, main: 1, realScreens: 0, madeMain: false, tried: nil) == .leave, "no display of Sill's: nothing")
check(LidLock.arrangement(sills: 183, main: 1, realScreens: 0, madeMain: false, tried: 183) == .leave
      && LidLock.arrangement(sills: 185, main: 1, realScreens: 0, madeMain: false, tried: 183) == .makeMain(sills: 185, was: 1),
      "a refusal is not tried again for the same display; a new display of Sill's is")
check(LidLock.arrangement(sills: 183, main: 183, realScreens: 1, madeMain: true, tried: 183) == .restore,
      "a real screen works again: put back")
check(LidLock.arrangement(sills: nil, main: 1, realScreens: 0, madeMain: true, tried: 183) == .restore, "Sill's display gone: put back")
check(LidLock.arrangement(sills: 183, main: 183, realScreens: 0, madeMain: true, tried: 183) == .leave, "still no real screen: kept")
let before: [UInt32: CGPoint] = [1: CGPoint(x: 0, y: 0), 183: CGPoint(x: -1089, y: 182)]
let shifted = LidLock.shifted(before, to: 183)
check(shifted == [1: CGPoint(x: 1089, y: -182), 183: CGPoint(x: 0, y: 0)], "shifted alike: Sill's at the origin, the shape kept")
check(LidLock.shifted(before, to: 9) == nil, "a display not listed: nothing")
check(LidLock.restored(before, online: [1]) == [1: CGPoint(x: 0, y: 0)] && LidLock.restored(before, online: [1, 183]) == before,
      "put back for the displays still online")
check(LidLock.madeMainLine(sills: 183, was: 1, ok: true, code: 0).contains("display 1")
      && LidLock.madeMainLine(sills: 183, was: 1, ok: true, code: 0).contains("id 183")
      && LidLock.restoredLine(main: 1, ok: true, code: 0).contains("display 1 again"),
      "the log says which display was main before and after")

// MARK: The words on a device

check(LidLock.typesBlind(screenLocked: true, desktopOnSills: true, realScreens: 0), "locked, on Sill's display, no real screen: said")
check(!LidLock.typesBlind(screenLocked: true, desktopOnSills: true, realScreens: 1), "a real screen works: not said")
check(!LidLock.typesBlind(screenLocked: false, desktopOnSills: true, realScreens: 0), "unlocked (or off console): not said")
check(!LidLock.typesBlind(screenLocked: true, desktopOnSills: false, realScreens: 0), "the Desktop not on Sill's display: not said")

// MARK: The picture through a closing: a model of macOS and Sill (Noah's third try, 2026-12-15, 23:01:47)

// The closing as macOS's log and Sill's showed it that night (a MacBook on power, no monitor, an iPad, the Lock Screen
// setting "immediately"): the lid's notification within 0.15 s; the Desktop's capture loses the closed screen at about
// 0.1 s; macOS locks at about 0.2 s while no other display is there; with no display left macOS sleeps the Mac for its
// lid ("Clamshell Sleep") 2 s after the closing and again as each wake's 10 s grace ends; a tap on the device wakes it;
// Sill's display takes 0.45 to 0.9 s to come up, never while the Mac sleeps; Sill runs only while the Mac is awake (a
// dark wake is taken as asleep, the worst case). Sill's side is the real rules: LidLock.Closing, LidLock.keepsPicture,
// LidLock.Watch, CaptureRestart (its tries, its wait for a display, CaptureRestart.lockStops). `f4cb19f6` is the glue
// before this work, as its code was: the restart stopped by any lock, nothing made at the closing or a wake, Sill's
// display only from a select that waits 2 s after a wake and gives up when the screens read asleep at its look.
enum Glue { case now, f4cb19f6 }
struct Scenario {
    var device = true               // a device connected when the lid closes
    var connectAt: Double? = nil    // else one that connects then, the lid closed already
    var shows = true                // the device is shown this Mac (the Desktop) at the closing
    var monitor = false             // a real monitor works
    var notify = 0.05, captureDies = 0.12, macLocks = 0.2, make = 0.6
    var taps: [Double] = []
    var lidOpens: Double? = nil
    var asleepAtLook = false        // f4cb19f6's look at a wake read the screens asleep (23:02:00.025, 23:02:11.232)
    var end = 45.0
}
struct Outcome {
    var sleptWhileShown = false     // a Clamshell Sleep while a device was shown this Mac (after the closing)
    var firstPicture: Double? = nil // the first picture after the closing (or after the connection)
    var longestFrozen = 0.0         // the longest stretch, awake with a display there and a device shown, without one
    var made = 0                    // Sill's displays made
    var held = false                // this Mac held awake
    var lockedAt: Double? = nil
}
func simulate(_ glue: Glue, _ s: Scenario) -> Outcome {
    var o = Outcome()
    let dt = 0.01
    var t = -1.0
    var lidClosed = false
    var awake = true, nextClamshell: Double? = nil
    var sills = false, makeDone: Double? = nil
    var locked = false
    var connected = s.device && s.connectAt == nil
    var shown = connected && s.shows            // the device wants the Desktop
    var capturing = shown                       // a capture runs on a display there
    var active = shown
    var closing = LidLock.Closing(), lock = LidLock.Watch()
    var restart = CaptureRestart()
    var tryAt: (Double, Int)? = nil
    var displaysSeen = 1, nextDisplayLook = 0.0
    var oldLookAt: Double? = nil
    var frozenSince: Double? = nil
    var taps = s.taps
    let real = { (s.monitor ? 1 : 0) + (lidClosed ? 0 : 1) }     // the lid's own screen counts while open (no disablesleep)
    func contextFor(_ wanted: CaptureRestart.Wanted?) -> CaptureRestart.Context {
        let streams = locked  // screen locked: the lock screen streams (LockPolicy's display) on any display there
        let stops = glue == .now ? CaptureRestart.lockStops(wanted, locked: locked, lockScreenStreams: streams) : locked
        return CaptureRestart.Context(devices: connected ? 1 : 0, locked: stops, quitting: false)
    }
    func context() -> CaptureRestart.Context { contextFor(restart.wanted) }   // the coordinator's `captureContext`
    func apply(_ d: CaptureRestart.Decision) {
        if d.deselect { active = false; capturing = false }
        if let i = d.tryIn { tryAt = (t + i, restart.plan) }
    }
    func startMake() {
        guard makeDone == nil, !sills else { return }
        makeDone = t + s.make
        o.made += 1
    }
    func keep() {           // keepPictureThroughLid
        guard glue == .now, closing.atOnce(realScreens: real()), makeDone == nil, !sills else { return }
        let showing = active || restart.wanted != nil
        if LidLock.keepsPicture(atOnce: true, devices: connected ? 1 : 0, showing: showing, sills: false, gate: true) {
            o.held = true
            startMake()
        }
    }
    var notified = false, asked = false
    closing.saw(lidClosed: false, realScreens: real())
    while t < s.end {
        t += dt
        // macOS: the lid, the lock, the sleep and the wakes.
        if !lidClosed, t >= 0, s.lidOpens.map({ t < $0 }) ?? true { lidClosed = true; if real() == 0 { nextClamshell = 2 } }
        if lidClosed, let open = s.lidOpens, t >= open {
            lidClosed = false; nextClamshell = nil
            if !awake { awake = true }
            closing.saw(lidClosed: false, realScreens: real())
            _ = lock.look(lidClosed: false, realScreens: real(), mac: locked ? .locked : .unlocked, password: .after(0), at: t)
        }
        if lidClosed, !locked, !sills, real() == 0, t >= s.macLocks, t < s.macLocks + dt * 1.5 { locked = true }
        if let c = s.connectAt, !connected, t >= c { connected = true; shown = s.shows; taps.insert(t, at: 0) }
        if let tap = taps.first, t >= tap {
            taps.removeFirst()
            if !awake, lidClosed {
                awake = true; nextClamshell = t + 10
                if glue == .f4cb19f6, active { oldLookAt = t + (s.asleepAtLook ? 0.05 : 2.05) }
                closing.saw(lidClosed: true, realScreens: real()); keep()
            } else if awake { nextClamshell = lidClosed && !sills && real() == 0 ? max(nextClamshell ?? 0, t + 10) : nextClamshell; keep() }
        }
        if let c = nextClamshell, t >= c, awake, lidClosed, real() == 0, !sills {
            awake = false; nextClamshell = nil
            if shown, connected { o.sleptWhileShown = true }
        }
        guard awake else { frozenSince = nil; continue }
        // Sill.
        if let m = makeDone, t >= m { sills = true; makeDone = nil }
        if lidClosed, !notified, t >= s.notify {
            notified = true
            closing.saw(lidClosed: true, realScreens: real())
            keep()
        }
        if !lidClosed { notified = false }
        if o.lockedAt == nil, locked { o.lockedAt = t }
        switch lock.look(lidClosed: lidClosed && notified, realScreens: real(), mac: locked ? .locked : .unlocked,
                         password: .after(0), at: t) {
        case .lock: locked = true
        default: break
        }
        // The Desktop's capture loses the closed screen.
        if capturing, lidClosed, !sills, real() == 0, t >= s.captureDies {
            capturing = false
            apply(restart.stopped(.gone, code: nil, wanted: .desktop, what: "the whole desktop", context: contextFor(.desktop), at: t))
        }
        // The device asks for the Desktop when it connects.
        if connected, shown, !asked, s.connectAt.map({ t >= $0 + 0.3 }) ?? false {
            asked = true
            if real() > 0 || sills { active = true; capturing = true }
            else if glue == .now, closing.atOnce(realScreens: real()) { startMake(); active = true }
            else if glue == .f4cb19f6 { active = true; oldLookAt = t + (s.asleepAtLook ? 0.05 : 2.05) }
        }
        // The Desktop's select onto Sill's display once it is up (keepPictureThroughLid's, or a select's own make).
        if active, !capturing, sills, tryAt?.1 != -1 { capturing = true; apply(restart.started(at: t)) }
        // A try of the restart.
        if let (at, plan) = tryAt, plan != -1, t >= at {
            tryAt = nil
            let (n, early) = restart.due(plan: plan, context: context(), at: t)
            if n == nil { apply(early) } else if real() > 0 || sills {
                active = true; capturing = true; apply(restart.tried(.started, context: context(), at: t))
            } else if glue == .now, closing.atOnce(realScreens: real()) {
                startMake(); active = true
                if let m = makeDone { tryAt = (m, -1) }        // the select waits for it (at most 3 s)
            } else { apply(restart.tried(.noDisplay, context: context(), at: t)) }
        }
        if let (at, plan) = tryAt, plan == -1, t >= at, sills { tryAt = nil; capturing = true; apply(restart.tried(.started, context: context(), at: t)) }
        // The restart's look at the displays every 2 s while it waits for one.
        if restart.watchesDisplays, t >= nextDisplayLook {
            nextDisplayLook = t + CaptureRestart.displayLook
            let now = real() + (sills ? 1 : 0)
            if now != displaysSeen { displaysSeen = now; apply(restart.displaysChanged(context: context(), at: t)) }
        } else if !restart.watchesDisplays { displaysSeen = real() + (sills ? 1 : 0) }
        // f4cb19f6's select at a wake: the screens asleep at its look, or a wait of 2 s, then the display.
        if glue == .f4cb19f6, let look = oldLookAt, t >= look {
            oldLookAt = nil
            if s.asleepAtLook { active = false } else if real() == 0, !sills { startMake() }
        }
        // A Desktop on Sill's display follows it; the lid opened, onto the Mac's own screen (followDesktopDisplay).
        if active, capturing, !lidClosed { sills = false }
        let picture = connected && shown && active && capturing && (sills || real() > 0)
        if picture, o.firstPicture == nil, t >= (s.connectAt ?? 0) { o.firstPicture = t - (s.connectAt ?? 0) }
        let displayThere = sills || real() > 0
        if connected, shown, displayThere, !picture { frozenSince = frozenSince ?? t } else { frozenSince = nil }
        if let f = frozenSince { o.longestFrozen = max(o.longestFrozen, t - f) }
    }
    return o
}

// Tonight's closing (23:01:47.725 is 0): the capture lost at 0.125, macOS's lock at 0.212, Clamshell Sleep at 2, the
// tap's full wake at 12.3 and its grace's end at 22.4, the next full wake at 23.5, the lid opened at 26.1.
let tonight = Scenario(notify: 0.0, captureDies: 0.125, macLocks: 0.212, make: 0.62, taps: [2.25, 12.3, 23.5],
                       lidOpens: 26.1, asleepAtLook: true)
let old = simulate(.f4cb19f6, tonight)
check(old.sleptWhileShown && old.firstPicture == nil && old.longestFrozen > 15,
      "the model finds tonight's freeze on f4cb19f6 (slept \(old.sleptWhileShown), first picture \(String(describing: old.firstPicture)), frozen \(old.longestFrozen) s)")
let fixed = simulate(.now, tonight)
check(!fixed.sleptWhileShown && (fixed.firstPicture ?? 99) < 1.5 && fixed.longestFrozen < 1.6 && fixed.made == 1,
      "tonight's closing now: Sill's display before the first Clamshell Sleep, the picture in \(String(describing: fixed.firstPicture)) s, frozen at most \(fixed.longestFrozen) s")
check((fixed.lockedAt ?? 99) < 0.3, "the Mac still locks at the closing")

// Every order, with random delays.
var mrng = Rng(s: 0x1d_f4ee_2e)
func r(_ lo: Double, _ hi: Double) -> Double { lo + (hi - lo) * Double(mrng.int(10_000)) / 10_000 }
var oldFroze = 0, nowSlept = 0, nowLate = 0, nowFrozen = 0, madeAlone = 0, heldAlone = 0, unlocked = 0, withMonitor = 0, sessions = 0
var worstFirst = 0.0, worstFrozen = 0.0
for _ in 0..<3000 {
    var s = Scenario()
    s.device = mrng.int(8) != 0
    if s.device, mrng.int(5) == 0 { s.connectAt = r(3, 20) }
    s.shows = mrng.int(6) != 0
    s.monitor = mrng.int(10) == 0
    s.notify = r(0, 0.15); s.captureDies = mrng.int(3) == 0 ? r(0.2, 1.6) : r(0.08, 0.2); s.macLocks = r(0.15, 0.35); s.make = r(0.45, 0.9)
    var tap = r(0.5, 6); while tap < 40 { s.taps.append(tap); tap += r(1, 8) }
    if mrng.int(5) < 3 { s.lidOpens = r(15, 40) }
    s.asleepAtLook = mrng.int(2) == 0
    sessions += 1
    let n = simulate(.now, s), f = simulate(.f4cb19f6, s)
    let shown = s.device && s.shows && !s.monitor
    if shown, f.sleptWhileShown || f.longestFrozen > 5 { oldFroze += 1 }
    if shown, s.connectAt == nil, n.sleptWhileShown { nowSlept += 1 }
    if shown { let first = n.firstPicture ?? 99; worstFirst = max(worstFirst, first); if first > 2 { nowLate += 1 } }
    if shown { worstFrozen = max(worstFrozen, n.longestFrozen); if n.longestFrozen > 2.5 { nowFrozen += 1 } }
    if !s.device, n.made > 0 { madeAlone += 1 }
    if !s.device || !s.shows, n.held { heldAlone += 1 }
    if s.monitor, n.made > 0 { withMonitor += 1 }
    if shown, s.connectAt == nil, (n.lockedAt ?? 99) > 1.5 { unlocked += 1 }
}
check(oldFroze > 0, "random orders: f4cb19f6 froze in \(oldFroze) of \(sessions)")
check(nowSlept == 0, "random orders: never a Clamshell Sleep while a device is shown this Mac (\(nowSlept))")
check(nowLate == 0, "random orders: the picture within 2 s of the closing or the connection (\(nowLate); worst \(worstFirst) s)")
check(nowFrozen == 0, "random orders: never frozen more than 2.5 s while a display is there (\(nowFrozen); worst \(worstFrozen) s)")
check(madeAlone == 0 && heldAlone == 0, "random orders: no device shown, nothing made or held (\(madeAlone), \(heldAlone))")
check(withMonitor == 0, "random orders: a real monitor working, nothing made (\(withMonitor))")
check(unlocked == 0, "random orders: the Mac locked within 1.5 s of the closing (\(unlocked))")
print("model: f4cb19f6 froze in \(oldFroze) of \(sessions) random sessions; now: first picture at worst \(worstFirst) s, frozen at worst \(worstFrozen) s")

// The closing's own rules, by hand.
var c = LidLock.Closing()
check(!c.saw(lidClosed: true, realScreens: 0) && !c.atOnce(realScreens: 0), "a lid closed at launch is no closing")
c.saw(lidClosed: false, realScreens: 1)
check(c.saw(lidClosed: true, realScreens: 0) && c.atOnce(realScreens: 0), "a closing with no real screen: at once")
check(!c.saw(lidClosed: true, realScreens: 0) && c.atOnce(realScreens: 0), "the lid's notification again (a wake): no new closing, still at once")
check(!c.atOnce(realScreens: 1), "a monitor working: not at once")
c.saw(lidClosed: false, realScreens: 1)
check(!c.atOnce(realScreens: 0), "the lid opened: over")
c.saw(lidClosed: true, realScreens: 1)
check(!c.atOnce(realScreens: 0), "a closing with a monitor working stays waited out (a fast user switch's second without it)")
check(LidLock.keepsPicture(atOnce: true, devices: 1, showing: true, sills: false, gate: true), "made for a device shown this Mac")
check(!LidLock.keepsPicture(atOnce: true, devices: 0, showing: true, sills: false, gate: true), "no device: nothing")
check(!LidLock.keepsPicture(atOnce: true, devices: 1, showing: false, sills: false, gate: true), "a device shown nothing: nothing")
check(!LidLock.keepsPicture(atOnce: true, devices: 1, showing: true, sills: true, gate: true), "Sill's display there: nothing")
check(!LidLock.keepsPicture(atOnce: true, devices: 1, showing: true, sills: false, gate: false), "the switch off or no Screen Recording: nothing")
check(!LidLock.keepsPicture(atOnce: false, devices: 1, showing: true, sills: false, gate: true), "no closing: the waits before")
check(!CaptureRestart.lockStops(.desktop, locked: true, lockScreenStreams: true), "the lock screen streams: the Desktop started again")
check(CaptureRestart.lockStops(.desktop, locked: true, lockScreenStreams: false) && CaptureRestart.lockStops(.window(7), locked: true, lockScreenStreams: true)
      && CaptureRestart.lockStops(nil, locked: true, lockScreenStreams: true), "the lock stops a window, the placeholder, or a Desktop it withholds")
check(!CaptureRestart.lockStops(.window(7), locked: false, lockScreenStreams: false), "unlocked: nothing stopped")
check(LidLock.awakeCap == 10, "held awake at most 10 s")

// MARK: The wiring, read as text

let root = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : FileManager.default.currentDirectoryPath
func read(_ path: String) -> String { (try? String(contentsOfFile: root + "/" + path, encoding: .utf8)) ?? "" }
let coord = read("Sources/SillHost/StreamCoordinator.swift")
let privacy = read("Sources/SillHost/PrivacyLock.swift")
let watcher = read("Sources/SillHost/LidWatcher.swift")
func body(_ text: String, _ start: String, _ length: Int = 2400) -> String {
    guard let r = text.range(of: start) else { return "" }
    return String(text[r.lowerBound...].prefix(length))
}
/// A method whole, from its first line to the brace that ends it: lines added to it never push out the one asked for (a count
/// of letters did, twice: #592's and the laptop keyboard's, #597).
func method(_ text: String, _ start: String) -> String {
    guard let r = text.range(of: start), let end = text.range(of: "\n    }\n", range: r.upperBound..<text.endIndex) else { return "" }
    return String(text[r.lowerBound..<end.upperBound])
}
check(!coord.isEmpty && !privacy.isEmpty && !watcher.isEmpty, "the sources are read")
let lidChanged = method(coord, "    private func lidChanged() {")
check(lidChanged.contains("releaseHeadlessDisplayIfDone()") && lidChanged.contains("lookAtDisplays(changed: true)"),
      "A: the lid opening looks at the displays and releases Sill's display (no display change may come)")
check(lidChanged.contains("lookAtLid()") && lidChanged.contains("arrangeMain()"), "the lid's change: the lock and the arrangement")
let unlock = body(coord, "        if !now.locked {\n            lookAtDisplays()", 200)
check(unlock.contains("releaseHeadlessDisplayIfDone()") && unlock.contains("arrangeMain()"),
      "A: an unlock looks again and releases Sill's display when a real screen works")
check(method(coord, "    private func lockChanged() async {").contains("        lookAtLid()\n"), "a lock or unlock is looked at by the lid's rule")
let polled = method(coord, "    private func catalogPolled() {")
check(polled.contains("WindowCatalog.lidClosed() != seen.lidClosed { lidChanged() }"), "A: the 2 s poll catches a lid the notification missed")
let reconfig = body(coord, "        displays.watchReconfiguration { [weak self] in", 1000)
if let a = reconfig.range(of: "self.arrangeMain()"), let v = reconfig.range(of: "self.lookAtVirtualDesktop()") {
    check(a.lowerBound < v.lowerBound, "the arrangement put back before the Virtual Desktop's never-main rule reads the main display")
} else { check(false, "the reconfiguration callback arranges and looks at the Virtual Desktop") }
check(reconfig.contains("self.lookAtLid()"), "a display change is looked at by the lid's rule")
check(body(coord, "    private func watchLid() {", 600).contains("LidWatcher {"), "the lid's notification is watched")
check(body(coord, "    package func shutdownForExit() {", 1100).contains("\n        restoreMain()"), "Quit puts the arrangement back")
check(coord.contains("private static func configureOrigins(_ origins: [UInt32: CGPoint], remember: Bool = false) -> Int32 {")
      && coord.contains("return CGCompleteDisplayConfiguration(config, remember ? .permanently : .forAppOnly).rawValue")
      && coord.contains("let code = Self.configureOrigins(shifted)\n") && coord.contains("Self.configureOrigins(back)\n"),
      "the lid's arrangement for this app only: macOS puts it back when Sill exits or crashes (only MainDisplay's is kept)")
check(body(coord, "        case .lock(let line):", 200).contains("privacy.lockForLid(line)"), "the lock through the privacy lock")
check(body(privacy, "    func lockForLid(_ line: String) {", 600).contains("locker.lock {"), "the privacy lock's locker (Sill.app alone locks)")
check(watcher.contains("static let clamshellStateChange: UInt32 = 0xE003_4100"), "kIOPMMessageClamshellStateChange's value")
check(body(coord, "        var shown = LockPolicy.list(", 800).contains("if lockOnSillsSent { shown.lockOnSills = true }"),
      "the list says `lockOnSills` as the rule says")
check(body(coord, "    private var lidLooks: Bool {", 200).contains("!synthetic || testHeadlessFile != nil"),
      "a synthetic host without its scripted lid never reads this Mac's own")

// The closing's picture, wired (LidLock.Closing, keepsPicture; CaptureRestart.lockStops).
check(body(coord, "    private func ensureHeadlessDisplayIfNeeded() async {", 4000)
        .contains("if !lidClosing.atOnce(realScreens: displayWatch.real) {\n                guard await headlessDisplaySettled() else { return }"),
      "a closing with no real screen makes Sill's display at once, no settle or wait for a wake")
check(lidChanged.contains("if closed { keepPictureThroughLid(.closing) } else { endLidAwake() }"),
      "the closing makes Sill's display; the opening lets the Mac's hold go")
check(lidChanged.contains("if closed != lidSaid { print("), "one line a change of the lid, not one a notification (22:58:52 and 22:58:59)")
check(body(coord, "    private func watchWakes() {", 1600).contains("self.keepPictureThroughLid(.wake)"), "a wake with the lid closed makes it at once")
check(body(coord, "    private func personDeclared() {", 200).contains("keepPictureThroughLid(.tap)"), "a tap's wake with the lid closed makes it at once")
let looked = body(coord, "    private func lookAtDisplays(changed: Bool = false) {", 900)
check(looked.contains("if lidLooks { newClosing = lidClosing.saw(lidClosed: seen.lidClosed, realScreens: seen.real) }")
        && looked.contains("if newClosing { keepPictureThroughLid(.closing) }"), "every look feeds the closing, and the look that sees it acts")
check(body(coord, "    private func captureContext(for wanted: CaptureRestart.Wanted?) -> CaptureRestart.Context {", 500)
        .contains("locked: CaptureRestart.lockStops(wanted, locked: lockReading.locked,"), "the capture's restart stops only for what the lock withholds")
check(coord.contains("context: captureContext(for: wanted),"), "a stop's context for what it wants")
check(coord.contains("if !synthetic, catalog.display == nil, !lidClosing.atOnce(realScreens: displayWatch.real) {"),
      "a closing's try selects the Desktop (its select makes Sill's display), not a wait for a display")
check(body(coord, "    private func keepPictureThroughLid(_ moment: LidLock.Moment) {", 900).contains("LidAwake(reason:")
        && watcher.contains("\"NetworkClientActive\" as CFString"), "the Mac held awake, by NetworkClientActive")
check(body(coord, "    package func shutdownForExit() {", 1100).contains("\n        endLidAwake()"), "Quit lets the hold go")

print("\(passed) of \(passed + failed) checks passed")
exit(failed == 0 ? 0 : 1)
