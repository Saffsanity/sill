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
check(!coord.isEmpty && !privacy.isEmpty && !watcher.isEmpty, "the sources are read")
let lidChanged = body(coord, "    private func lidChanged() {", 900)
check(lidChanged.contains("releaseHeadlessDisplayIfDone()") && lidChanged.contains("lookAtDisplays(changed: true)"),
      "A: the lid opening looks at the displays and releases Sill's display (no display change may come)")
check(lidChanged.contains("lookAtLid()") && lidChanged.contains("arrangeMain()"), "the lid's change: the lock and the arrangement")
let unlock = body(coord, "        if !now.locked {\n            lookAtDisplays()", 200)
check(unlock.contains("releaseHeadlessDisplayIfDone()") && unlock.contains("arrangeMain()"),
      "A: an unlock looks again and releases Sill's display when a real screen works")
check(body(coord, "    private func lockChanged() async {", 6000).contains("        lookAtLid()\n"), "a lock or unlock is looked at by the lid's rule")
let polled = body(coord, "    private func catalogPolled() {", 400)
check(polled.contains("WindowCatalog.lidClosed() != seen.lidClosed { lidChanged() }"), "A: the 2 s poll catches a lid the notification missed")
let reconfig = body(coord, "        displays.watchReconfiguration { [weak self] in", 600)
if let a = reconfig.range(of: "self.arrangeMain()"), let v = reconfig.range(of: "self.lookAtVirtualDesktop()") {
    check(a.lowerBound < v.lowerBound, "the arrangement put back before the Virtual Desktop's never-main rule reads the main display")
} else { check(false, "the reconfiguration callback arranges and looks at the Virtual Desktop") }
check(reconfig.contains("self.lookAtLid()"), "a display change is looked at by the lid's rule")
check(body(coord, "    private func watchLid() {", 600).contains("LidWatcher {"), "the lid's notification is watched")
check(body(coord, "    package func shutdownForExit() {", 900).contains("\n        restoreMain()"), "Quit puts the arrangement back")
check(coord.contains("return CGCompleteDisplayConfiguration(config, .forAppOnly).rawValue"),
      "the arrangement for this app only: macOS puts it back when Sill exits or crashes")
check(body(coord, "        case .lock(let line):", 200).contains("privacy.lockForLid(line)"), "the lock through the privacy lock")
check(body(privacy, "    func lockForLid(_ line: String) {", 600).contains("locker.lock {"), "the privacy lock's locker (Sill.app alone locks)")
check(watcher.contains("static let clamshellStateChange: UInt32 = 0xE003_4100"), "kIOPMMessageClamshellStateChange's value")
check(body(coord, "        var shown = LockPolicy.list(", 800).contains("if lockOnSillsSent { shown.lockOnSills = true }"),
      "the list says `lockOnSills` as the rule says")
check(body(coord, "    private var lidLooks: Bool {", 200).contains("!synthetic || testHeadlessFile != nil"),
      "a synthetic host without its scripted lid never reads this Mac's own")

print("\(passed) of \(passed + failed) checks passed")
exit(failed == 0 ? 0 : 1)
