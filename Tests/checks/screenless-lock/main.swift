// The lock on a Mac with no screen, and the way back in (Noah, 2026-12-08: Lock this Mac when the last device leaves is to
// lock a Mac whose only display is Sill's; docs/privacy-mode-plan.md, rule 10). With no monitor nobody can type the
// password at the Mac itself, so Sill may lock it only while a device that comes back always gets in again. This check
// holds that promise against the real rules it rests on, compiled as one module (module.txt):
//   PrivacyPolicy              when Sill locks, and what a device needs to come back in (`typesAt`, `WayBack`)
//   HeadlessDesktopPolicy      Sill's display: kept with no device connected, made again for the next one (`Watch`)
//   LockPolicy                 at a locked screen: the display may be made, the lock screen streams, a connect wakes the
//                              screens, the Desktop is given to a device that asks, a paired device's keys are taken
//   DisplayWake                a device's connect declares the activity that wakes the screens
//   DisplayMakeGuard           the guard for #380, which makes no display after two stops
//
//   Tests/checks/screenless-lock/run.sh             compile and run the check
//   Tests/checks/screenless-lock/run.sh --mutants   one-line mutants of those rules and of their wiring; each must fail it
//
// How: a Mac modelled (its monitors, macOS's stand-in, its screens' sleep, its lock), with the coordinator's glue copied
// around the real rules (each part names the function it copies). First a Mac mini with no monitor, by hand, then 4,000 lives:
// devices paired and not come and go, a person changes a switch, a permission or the paired devices, monitors come and go,
// macOS sleeps the screens, locks the Mac or takes Sill's display away, Sill restarts. At each lock Sill makes on a Mac
// with no screen, three futures with nobody there are played on copies (the display taken, Sill restarted, the screens
// asleep, in any order and time), and a paired device comes back:
//   J1 Sill locks a Mac with no screen only with its display there, nothing missing and a paired device in the visit;
//   J2 in every one of those futures the device sees the lock screen and types within 4 s of its connection;
//   J3 a wait that ends without a lock says the reason that is true of the Mac then, and one with nothing missing locks;
//   J4 Sill never takes its display away by itself while no monitor works and its switch is on;
//   J5 a Mac with a monitor locks as ever, whatever a device would lack.
// Then the wiring, read as text (StreamCoordinator.swift, PrivacyLock.swift): the way back in is read from this Mac, each
// departure says whether its device was paired, and the steps the model copies are the coordinator's.
import Foundation

var checks = 0, failures = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String) {
    checks += 1
    if ok { print("ok   \(what())") } else { failures += 1; print("FAIL \(what())") }
}

typealias P = PrivacyPolicy
typealias HDP = HeadlessDesktopPolicy
typealias DD = DesktopDisplays

// MARK: - The Mac, and Sill on it

/// Sill's side for one run of it: gone at a restart.
struct Host {
    var watch = HDP.Watch()
    var rule: P.State
    var wake = DisplayWake(testHost: false)
    /// What macOS last said of the screens (the coordinator's `screensSaidAsleep`).
    var said = false
    var sessions: [Int] = []
    /// The Desktop streams, or was asked for.
    var desktop = false
    /// `ensureHeadlessDisplayIfNeeded` waits since, and looks again at.
    var wanted: Double?, lookAt: Double?
    var releaseAt: Double?
    var tickAt: Double?
    init(sleeps: Bool) { rule = P.State(on: true, sleeps: sleeps, wait: 5) }
}

struct Mac {
    var now = 0.0
    // macOS: its monitors, Sill's display while it is online, its display sleep (every screen at once), its lock.
    var monitors = 0
    var sills = false
    var asleep = false
    var locked = false
    // The person's: the three settings, the paired devices; and the guard's count, which outlives a run.
    var switchOn = true, recording = true, accessibility = true
    var sleeps = true
    var trusted: Set<Int> = []
    var stops = 0
    var host = Host(sleeps: true)
    // What is under way at macOS: a wake asked for, a lock asked for.
    var wakesAt: Double?, locksAt: Double?
    // The record.
    var said: [(at: Double, line: String)] = []
    var locks: [Double] = []
    var sillTookIt = 0          // J4
    var visit: Set<Int> = []    // this visit's devices that were paired as they left
    var onLock: ((Mac) -> Void)?
    var onWaitEnd: ((Mac, [String]) -> Void)?

    // MARK: What the glue reads

    var reading: LockPolicy.Reading { locked ? .screenLocked : .unlocked }
    /// The displays online, by their identities: macOS makes its stand-in when there is no display at all.
    var roles: [DD.Role] {
        var ids = [(UInt32, UInt32)](repeating: (0x10AC, 0x4205), count: monitors)
        if sills { ids.append((DD.sillVendor, DD.desktopProduct)) }
        if ids.isEmpty { ids.append((0x756e6b6e, 0x76697274)) }
        return ids.map { DD.role(vendor: $0.0, product: $0.1, madeByStage: false) }
    }
    /// StreamCoordinator.wayBackIn.
    var back: P.WayBack {
        P.WayBack(canMake: true, switchOn: switchOn, held: DisplayMakeGuard.holds(stops: stops), screenRecording: recording,
                  accessibility: accessibility, paired: !trusted.isEmpty)
    }
    /// StreamCoordinator.headlessGateAllows.
    var gate: Bool {
        HDP.needsVirtualDesktop(hasDisplay: host.watch.real > 0, clientCount: host.sessions.count, appKitLoop: true, synthetic: false,
                                apiAvailable: true, screenRecording: recording, onConsole: LockPolicy.makesDesktopDisplay(reading),
                                guardHolds: DisplayMakeGuard.holds(stops: stops), switchOn: switchOn)
    }
    /// A device sees the lock screen and its keys reach it.
    func getsIn(_ device: Int) -> Bool {
        host.sessions.contains(device) && host.desktop && (sills || monitors > 0) && !asleep && recording
            && LockPolicy.allowed(reading).display && accessibility && LockPolicy.takesInput(reading, paired: trusted.contains(device))
    }

    // MARK: The coordinator's glue, copied around the rules

    /// `lookAtDisplays` and `displaysNow`.
    mutating func look(changed: Bool = false) {
        if changed { host.watch.changed(at: now) }
        let kinds = roles.map { HDP.kind($0, online: true) }
        let real = kinds.filter { $0 == .real }.count
        let working = asleep ? 0 : kinds.filter { $0 == .real || $0 == .standIn }.count
        if real > 0, !asleep { host.said = false }
        let was = host.watch.asleep
        host.watch.saw(real: HDP.realDisplays(active: asleep ? 0 : real, online: real, lidClosed: false),
                       list: kinds.map { "\($0):\(asleep ? "asleep" : "active")" },
                       asleep: HDP.screensAsleep(said: host.said, active: working), at: now)
        // `screensWoke`
        if was, !host.watch.asleep, HDP.desktopAgainAtWake(streamsDesktop: host.desktop, sills: sills, gate: gate) { selectDesktop() }
    }

    /// The Desktop's `select`: `ensureHeadlessDisplayIfNeeded`, then `headlessDisplaySettled`'s looks.
    mutating func selectDesktop() {
        guard !host.sessions.isEmpty, LockPolicy.allowed(reading).display else { return }
        host.desktop = true
        host.wanted = nil; host.lookAt = nil
        look()
        guard host.watch.real == 0, gate, !sills else { return }
        host.wanted = now
        settle()
    }
    mutating func settle() {
        guard let wanted = host.wanted else { return }
        switch host.watch.make(wantedSince: wanted, now: now) {
        case .no, .asleep:
            host.wanted = nil; host.lookAt = nil
        case .wait(let until):
            host.lookAt = until
        case .make:
            host.wanted = nil; host.lookAt = nil
            sills = true
            stops = DisplayMakeGuard.afterMake(cameUp: true, stops: stops)
            look(changed: true)
        }
    }

    /// `releaseHeadlessDisplayIfDone`: at every display change, as the last device leaves, and at a wait it named.
    mutating func release() {
        guard sills else { return }
        look()
        switch host.watch.release(now: now) {
        case .keep: host.releaseAt = nil
        case .wait(let until): host.releaseAt = until
        case .release: host.releaseAt = nil; takeSills()
        }
    }
    mutating func takeSills() {
        if monitors == 0, switchOn { sillTookIt += 1 }
        sills = false
        look(changed: true)
    }

    /// PrivacyLock.run.
    mutating func run(_ actions: [P.Action]) {
        for a in actions {
            switch a {
            case .line(let l): said.append((now, l))
            case .look: break
            case .lock:
                locks.append(now)
                locksAt = now + 0.3
                onLock?(self)
            case .sleepDisplays: sleepScreens()
            }
        }
        if host.rule.pending { if host.tickAt == nil { host.tickAt = now + P.tick } } else { host.tickAt = nil }
    }
    mutating func tick() {
        let waited = host.rule.waitingSince != nil, shows = P.typesAt(roles, back: back)
        let actions = host.rule.tick(at: now, mac: locked ? .screenLocked : .unlocked, display: shows)
        if waited, host.rule.waitingSince == nil {
            onWaitEnd?(self, actions.compactMap { if case .line(let l) = $0 { return l } else { return nil } })
        }
        run(actions)
    }

    // MARK: What happens to it

    mutating func connect(_ device: Int) {
        if host.sessions.isEmpty, host.rule.waitingSince == nil { visit = [] }
        host.sessions.append(device)
        run(host.rule.sessions(host.sessions.count, at: now))
        // `deviceActive(.connect)`, and `personDeclared` once it is declared: macOS wakes the screens a moment later.
        if LockPolicy.allowed(reading).wakeOnConnect, case .declare = host.wake.decide(.connect, at: now) {
            if asleep { wakesAt = now + 1.5 }
            if host.said { host.said = false; host.watch.cameBack(at: now); look() }
        }
        // Nothing streams: the device asks for the Desktop by itself on its first list (DiscoveryPolicy.autoDesktop).
        if !host.desktop, LockPolicy.decide(.pick(.desktop), reading: reading, paired: trusted.contains(device)) == .take { selectDesktop() }
    }
    mutating func leave(_ device: Int) {
        guard let i = host.sessions.firstIndex(of: device) else { return }
        host.rule.departed(dropped: false, paired: trusted.contains(device))
        if trusted.contains(device) { visit.insert(device) }
        host.sessions.remove(at: i)
        run(host.rule.sessions(host.sessions.count, at: now))
        if host.sessions.isEmpty { host.desktop = false; host.wanted = nil; host.lookAt = nil; release() }
    }
    /// macOS's display sleep: Sill's `pmset displaysleepnow`, or its own.
    mutating func sleepScreens() {
        asleep = true
        wakesAt = nil
        host.said = true
        look()
    }
    mutating func wakeScreens() {
        asleep = false
        host.said = false
        host.watch.cameBack(at: now)
        look()
    }
    /// macOS removes Sill's display on its own (`desktopDisplayLost`).
    mutating func loseSills() {
        guard sills else { return }
        sills = false
        look(changed: true)
        if host.desktop, !host.sessions.isEmpty { selectDesktop() }
    }
    /// A restart of Sill (an update): its display goes with it, its sessions end, everything it knew is gone.
    mutating func restart() {
        _ = host.rule.quit()
        sills = false
        host = Host(sleeps: sleeps)
        look()
    }
    mutating func setMonitors(_ n: Int) {
        monitors = n
        look(changed: true)
        release()
    }
    /// `lockChanged`: a lock changes nothing of the display; an unlock is a return, and looks again.
    mutating func setLocked(_ on: Bool) {
        guard on != locked else { return }
        locked = on
        if host.rule.pending { tick() }
        if !on { host.watch.cameBack(at: now); host.said = false; look(); release() }
    }
    /// `headlessSwitched`.
    mutating func setSwitch(_ on: Bool) {
        switchOn = on
        if !on, sills, monitors == 0 { sills = false; look(changed: true) }
        if on, host.desktop, !sills { selectDesktop() }
    }

    /// Time passes to `end`, everything due in its order.
    mutating func pass(to end: Double) {
        while true {
            let due = [host.tickAt, host.lookAt, host.releaseAt, wakesAt, locksAt].compactMap { $0 }.min() ?? .infinity
            guard due <= end else { break }
            now = max(now, due)
            if locksAt == due { locksAt = nil; setLocked(true); continue }
            if wakesAt == due { wakesAt = nil; wakeScreens(); continue }
            if host.releaseAt == due { host.releaseAt = nil; release(); continue }
            if host.lookAt == due {
                host.lookAt = nil
                look()
                guard host.watch.real > 0 || gate else { host.wanted = nil; continue }
                settle()
                continue
            }
            if host.tickAt == due { host.tickAt = nil; tick() }
        }
        now = max(now, end)
    }
    /// How long after its connection `device` sees the lock screen and types there; nil: not within `limit`.
    mutating func comesBack(_ device: Int, limit: Double = 4) -> Double? {
        let start = now
        connect(device)
        while now - start <= limit {
            if getsIn(device) { return now - start }
            pass(to: now + 0.1)
        }
        return nil
    }
}

// MARK: - A Mac mini with no monitor, by hand

let ipad = 1, guest = 2
/// A Mac mini with no monitor, everything as Sill sets it: the iPad paired, used from 10 to 100, and gone for a minute.
func visited(_ change: (inout Mac) -> Void = { _ in }, by device: Int = ipad, for length: Double = 90) -> Mac {
    var m = Mac()
    m.trusted = [ipad]
    change(&m)
    m.pass(to: 10)
    m.connect(device)
    m.pass(to: 10 + length)
    m.leave(device)
    m.pass(to: 10 + length + 60)
    return m
}
func lines(_ m: Mac) -> [String] { m.said.map(\.line) }

do {
    var m = Mac()
    m.trusted = [ipad]
    m.pass(to: 10)
    m.connect(ipad)
    check(!m.sills, "a Mac mini with no monitor, unlocked: a paired iPad connects, and Sill's display is not there yet")
    m.pass(to: 13)
    check(m.sills && m.roles == [.sillDesktop], "…within 3 s it is, the only display")
    m.pass(to: 100)
    m.leave(ipad)
    m.pass(to: 104)
    check(m.sills && m.locks.isEmpty, "the iPad leaves: 4 s later Sill's display is still there and the Mac unlocked")
    m.pass(to: 160)
    check(m.locks.count == 1 && abs(m.locks[0] - 105) <= P.tick && m.locked, "…locked at the wait's end (\(m.locks))")
    check(m.asleep && m.sills, "…its screens asleep, and Sill's display still there")
    check(lines(m).suffix(3) == [P.Words.locking(5), P.Words.onSills, P.Words.lockedAndSleeps], "…and the log says where its lock screen shows")
    m.pass(to: 40_000)
    check(m.sills, "eleven hours with no device: Sill's display is still there")
    let t = m.comesBack(ipad)
    check(t != nil && t! <= 2, "the iPad comes back: its connection wakes the screens, and it types the password \(t.map { String(format: "%.1f s later", $0) } ?? "never")")
}
do {
    var m = visited()
    m.pass(to: 300)
    m.loseSills()
    check(!m.sills && m.locked, "macOS takes Sill's display away while the Mac is locked and nobody is there")
    m.pass(to: 700)
    check(!m.sills, "…it is not made again for nobody")
    let t = m.comesBack(ipad)
    check(t != nil && m.sills, "the iPad comes back: made again at the locked screen, the password typed \(t.map { String(format: "%.1f s after its connection", $0) } ?? "never")")
}
do {
    var m = visited()
    m.pass(to: 500)
    m.restart()
    check(!m.sills && m.locked, "Sill updates itself while the Mac is locked: its display goes with it")
    m.pass(to: 700)
    let t = m.comesBack(ipad)
    check(t != nil && m.sills, "the iPad comes back: made again at the locked screen, the password typed \(t.map { String(format: "%.1f s after its connection", $0) } ?? "never")")
}
do {
    var m = visited()
    m.restart()
    m.sleepScreens()
    m.pass(to: 700)
    let t = m.comesBack(ipad)
    check(t != nil, "the same with the screens asleep: \(t.map { String(format: "%.1f s", $0) } ?? "never")")
    var kept = visited { $0.sleeps = false; $0.host = Host(sleeps: false) }
    check(kept.locked && !kept.asleep, "Turn off its display too off: locked, its screens left on")
    check(kept.comesBack(ipad) != nil, "…and the iPad gets in again")
}
// Everything that would keep a device out: not locked, and the log says which.
for (what, change, device, length, why) in [
    ("Make a display when this Mac has no screen is off", { (m: inout Mac) in m.switchOn = false }, ipad, 90.0, P.NoDisplay.switchedOff),
    ("the guard for #380 holds", { $0.stops = DisplayMakeGuard.tripAt }, ipad, 90, .held),
    ("Sill has no Screen Recording", { $0.recording = false }, ipad, 90, .noScreenRecording),
    ("Sill has no Accessibility", { $0.accessibility = false }, ipad, 90, .noAccessibility),
    ("only a device that isn't paired used it", { _ in }, guest, 90, .unpaired),
    ("no device is paired with it", { $0.trusted = [] }, guest, 90, .unpaired),
    ("the iPad left before Sill's display came up", { _ in }, ipad, 0.5, .notThere),
] as [(String, (inout Mac) -> Void, Int, Double, P.NoDisplay)] {
    let m = visited(change, by: device, for: length)
    check(m.locks.isEmpty && !m.locked && lines(m).last == P.Words.noDisplay(why), "\(what): not locked, and the log says so (\(lines(m).last ?? "nothing"))")
    // With a monitor none of it matters: the person at the Mac types there.
    let monitor = visited({ change(&$0); $0.monitors = 1 }, by: device, for: length)
    check(monitor.locks.count == 1 && monitor.locked && !lines(monitor).contains(P.Words.onSills), "\(what), with a monitor: locked as ever")
}
do {
    // The person removes their devices from the iPad itself, the iPad last: it goes as it leaves.
    var m = Mac()
    m.trusted = [ipad, 3]
    m.connect(3); m.connect(ipad)
    m.pass(to: 50)
    m.leave(3)
    m.trusted = []
    m.leave(ipad)
    m.pass(to: 100)
    check(m.locks.isEmpty && lines(m).last == P.Words.noDisplay(.unpaired), "every device removed during the visit: not locked")
    // A monitor plugged in while it is locked takes the lock screen: Sill's display goes, and unplugged, the next device has it again.
    var plugged = visited()
    plugged.setMonitors(1)
    plugged.pass(to: 300)
    check(!plugged.sills && plugged.sillTookIt == 0, "a monitor plugged in at the locked Mac: Sill's display goes, the lock screen is on the monitor")
    plugged.setMonitors(0)
    plugged.pass(to: 400)
    check(plugged.comesBack(ipad) != nil, "…and unplugged again, the iPad still gets in")
}

// MARK: - Random lives

/// SplitMix64: the same lives every run.
struct Rng {
    var s: UInt64
    mutating func next() -> UInt64 {
        s &+= 0x9E37_79B9_7F4A_7C15
        var z = s
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
    mutating func below(_ n: Int) -> Int { Int(next() % UInt64(n)) }
}
var violations: [String: Int] = [:], firstViolation: [String: String] = [:]
func violated(_ what: String, _ detail: String) {
    violations[what, default: 0] += 1
    if firstViolation[what] == nil { firstViolation[what] = detail }
}
/// The reason a Mac with no screen is not locked, from the Mac alone (never from the rule).
func reason(_ m: Mac) -> P.NoDisplay? {
    if m.monitors > 0 { return nil }
    if !m.switchOn { return .switchedOff }
    if m.stops >= 2 { return .held }
    if !m.recording { return .noScreenRecording }
    if !m.accessibility { return .noAccessibility }
    if m.trusted.isEmpty { return .unpaired }
    if !m.sills { return .notThere }
    return m.visit.isEmpty ? .unpaired : nil
}

var lives = 0, sillLocks = 0, monitorLocks = 0, futures = 0, unlocked: [P.NoDisplay: Int] = [:], worst = 0.0, madeAgain = 0
for life in 0..<4_000 {
    lives += 1
    var rng = Rng(s: 0x1208_0000 + UInt64(life))
    var m = Mac()
    m.trusted = Set((1...3).filter { _ in rng.below(5) != 0 })
    m.monitors = rng.below(4) == 0 ? 1 : 0
    m.sleeps = rng.below(3) != 0
    m.host = Host(sleeps: m.sleeps)
    if rng.below(6) == 0 { m.switchOn = false }
    if rng.below(12) == 0 { m.recording = false }
    if rng.below(12) == 0 { m.accessibility = false }
    if rng.below(12) == 0 { m.stops = 2 }
    var futureRng = Rng(s: 0x5EED_0000 + UInt64(life))
    m.onWaitEnd = { m, lines in
        guard !m.locked else { return }
        let why = reason(m)
        if let why {
            unlocked[why, default: 0] += 1
            if lines != [P.Words.noDisplay(why)] { violated("J3", "life \(life): \(why) is true, said \(lines) at \(m.now)") }
        } else if !lines.contains(P.Words.locking(5)) {
            violated("J3", "life \(life): nothing missing, not locked: \(lines) at \(m.now)")
        }
        if m.monitors > 0, !lines.contains(P.Words.locking(5)) { violated("J5", "life \(life): with a monitor, \(lines) at \(m.now)") }
    }
    m.onLock = { locked in
        guard locked.monitors == 0 else { monitorLocks += 1; return }
        sillLocks += 1
        if let why = reason(locked) { violated("J1", "life \(life): locked at \(locked.now) with \(why)"); return }
        for _ in 0..<3 {
            // Nobody there: macOS and Sill alone.
            futures += 1
            var f = locked
            f.onLock = nil; f.onWaitEnd = nil
            f.pass(to: f.now + 1)
            var had = f.sills
            for _ in 0..<futureRng.below(6) {
                f.pass(to: f.now + futureRng.unit() * [2, 60, 5_000][futureRng.below(3)])
                switch futureRng.below(4) {
                case 0: f.loseSills()
                case 1: f.restart()
                case 2: f.sleepScreens()
                default: break
                }
                had = had && f.sills
            }
            guard let device = f.visit.intersection(f.trusted).min() ?? f.trusted.min() else {
                violated("J1", "life \(life): locked at \(locked.now) with no paired device left"); continue
            }
            if !f.locked { violated("J2", "life \(life): the lock asked at \(locked.now) never showed"); continue }
            f.pass(to: f.now + futureRng.unit() * 3)
            guard let t = f.comesBack(device) else {
                violated("J2", "life \(life): locked at \(locked.now); device \(device), back at \(f.now), does not get in (display \(f.sills), asleep \(f.asleep))")
                continue
            }
            if !had { madeAgain += 1 }
            worst = max(worst, t)
            if f.sillTookIt > 0 { violated("J4", "life \(life): Sill took its display away at the locked Mac") }
        }
    }
    for _ in 0..<(20 + rng.below(40)) {
        m.pass(to: m.now + rng.unit() * [1, 8, 30][rng.below(3)])
        switch rng.below(20) {
        case 0...5:
            let d = 1 + rng.below(4)                    // 4 is never paired
            if !m.host.sessions.contains(d) { m.connect(d) }
        case 6...11:
            if !m.host.sessions.isEmpty { m.leave(m.host.sessions[rng.below(m.host.sessions.count)]) }
        case 12: m.sleepScreens()
        case 13: m.loseSills()
        case 14: if m.host.sessions.isEmpty { m.restart() }
        case 15: m.setMonitors(rng.below(3) == 0 ? 1 : 0)
        case 16: if rng.below(3) == 0 { m.setLocked(true) }                // macOS's own lock
        case 17:
            // A device at the lock screen unlocks it, when it can.
            if m.locked, m.host.sessions.contains(where: { m.getsIn($0) }) || m.monitors > 0 { m.setLocked(false) }
        case 18:
            // A person's change, at the Mac unlocked (through a device, or Screen Sharing).
            guard !m.locked else { break }
            switch rng.below(5) {
            case 0: m.setSwitch(!m.switchOn)
            case 1: m.recording.toggle()
            case 2: m.accessibility.toggle()
            case 3: m.stops = 0                             // Try Again
            default:
                let d = 1 + rng.below(3)
                if m.trusted.contains(d) {
                    m.trusted.remove(d)
                    if m.host.sessions.contains(d) { m.leave(d) }           // its session is cut off
                } else { m.trusted.insert(d) }
            }
        default: break
        }
    }
    if m.sillTookIt > 0 { violated("J4", "life \(life): Sill took its display away \(m.sillTookIt) times with no monitor") }
}
for name in ["J1", "J2", "J3", "J4", "J5"] {
    check(violations[name] == nil, "\(lives) random lives hold \(name)" + (violations[name].map { ": \($0) violations, e.g. \(firstViolation[name]!)" } ?? ""))
}
check(sillLocks > 800 && monitorLocks > 800 && futures > 2_400 && madeAgain > 500 && P.NoDisplay.allCases.allSatisfy { $0 == .cannotMake || unlocked[$0, default: 0] > 40 },
      "the random lives reach what they test: \(sillLocks) locks on a Mac with no screen, \(futures) ways back in (\(madeAgain) with the display "
      + "made again; the slowest \(String(format: "%.1f", worst)) s), \(monitorLocks) locks with a monitor, waits that ended unlocked: "
      + P.NoDisplay.allCases.map { "\($0) \(unlocked[$0, default: 0])" }.joined(separator: ", "))
check(worst <= 3.2, "a device that comes back types within \(String(format: "%.1f", worst)) s of its connection at worst")

// MARK: - The wiring, read as text

// The repository (run.sh runs this in it), or the folder a mutant of the wiring gives (mutants.py).
let root = ProcessInfo.processInfo.environment["SILL_CHECK_TEXT"] ?? FileManager.default.currentDirectoryPath
func read(_ path: String) -> String { (try? String(contentsOfFile: root + "/" + path, encoding: .utf8)) ?? "" }
let coord = read("Sources/SillHost/StreamCoordinator.swift")
let lock = read("Sources/SillHost/PrivacyLock.swift")
func body(_ text: String, _ start: String, _ length: Int) -> String {
    guard let r = text.range(of: start) else { return "" }
    return String(text[r.lowerBound...].prefix(length))
}
check(!coord.isEmpty && !lock.isEmpty, "the sources are read")
check(coord.contains("privacy.wayBack = { [weak self] in self?.wayBackIn() ??"), "the lock asks the coordinator for the way back in")
let way = body(coord, "    private func wayBackIn() -> PrivacyPolicy.WayBack {", 900)
for (what, text) in [("whether a display can be made here", "appKitLoop && !synthetic && virtualDesktopAPIProblem == nil"),
                     ("the person's switch", "switchOn: config.headlessDisplay"),
                     ("the guard for #380", "held: displayGuard?.holds ?? false"),
                     ("Screen Recording", "screenRecording: scripted || CGPreflightScreenCaptureAccess()"),
                     ("Accessibility", "accessibility: scripted || AXIsProcessTrusted()"),
                     ("the paired devices", "paired: status.snapshot.remote?.paired.isEmpty == false")] {
    check(way.contains(text), "the way back in reads \(what)")
}
check(lock.contains("return PrivacyPolicy.typesAt(roles, back: wayBack())") && lock.contains("run(state.tick(at: now(), mac: mac, display: typesAt()))"),
      "a wait's end reads this Mac's displays and the way back in")
check(lock.contains("WindowCatalog.onlineDisplayIDs().map { WindowCatalog.role(of: $0, madeByStage: false) }"), "every display online now, by its role")
let left = body(coord, "        server.onClientDisconnected = { [weak self] connection, departure in", 4_000)
let told = left.range(of: "paired: self.sessionPaired(ObjectIdentifier(connection))"), forgot = left.range(of: "self.routes[id] = nil")
check(told != nil && forgot != nil && told!.lowerBound < forgot!.lowerBound, "each departure says whether its device was paired, before its route is forgotten")
// The steps the model copies.
// Since #847 the steps of the last device's leaving are `stopForNobody`'s, for both places that take them.
check(body(coord, "        server.onClientCountChanged = { [weak self] count in", 2_600).contains("await self.stopForNobody()")
      && body(coord, "    private func stopForNobody() async {", 400).contains("guard catalog.clientCount > 0 else { releaseHeadlessDisplayIfDone(); return }"),
      "the last device leaves: only the release's rule is asked of Sill's display")
let released = body(coord, "    private func releaseHeadlessDisplayIfDone() {", 700)
check(released.contains("switch displayWatch.release(now: CFAbsoluteTimeGetCurrent()) {\n        case .keep:"), "…which keeps it while no screen works")
check(body(coord, "    private func headlessGateAllows(", 1_400).contains("onConsole: LockPolicy.makesDesktopDisplay(lockReading)"), "the display's gate takes a locked screen")
check(coord.contains("if !cut { self.deviceActive(.connect, connection) }"), "a device's connection declares activity")
check(body(coord, "    private func deviceActive(", 500).contains("if case .connect = event { guard allowed.wakeOnConnect else { return } }"), "…as the lock's rule allows")
check(body(coord, "    private func personDeclared() {", 400).contains("displayWatch.cameBack(at: CFAbsoluteTimeGetCurrent())"), "…and the display waits no longer for the wake")

print("screenless-lock: \(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
