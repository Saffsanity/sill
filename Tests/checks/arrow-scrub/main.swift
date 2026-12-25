import Foundation
import CoreGraphics

var passed = 0
var failed = 0

func check(_ condition: Bool, _ label: String, detail: String = "") {
    if condition {
        passed += 1
        print("ok   \(label)")
    } else {
        failed += 1
        print("FAIL \(label)" + (detail.isEmpty ? "" : ": \(detail)"))
    }
}

let deviceOwner = NSObject()
let device = KeyStrokes.Device(deviceOwner)

func applyToMac(_ events: [InputEvent], keys: inout KeyStrokes) -> [KeyStroke] {
    var out: [KeyStroke] = []
    for ev in events {
        if case .key(let usage, let down, let mods) = ev,
           let strokes = keys.key(usage: usage, down: down, modifiers: mods, from: device) {
            out += strokes
        }
    }
    return out
}

func arrowDowns(_ events: [InputEvent]) -> [UInt16] {
    events.compactMap {
        if case .key(let u, true, _) = $0, (0x4F...0x52).contains(u) { return u }
        return nil
    }
}

let left: UInt16 = 0x50, right: UInt16 = 0x4F, up: UInt16 = 0x52, down: UInt16 = 0x51

// The panel stores a Bool. Launch arguments come through UserDefaults as strings.
do {
    let suite = "arrow-scrub-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let key = "Sill.arrowScrub"
    check(ArrowScrub.switchKey == key && ArrowScrub.defaultOn && ArrowScrub.isEnabled(in: defaults),
          "Slide to Move the Cursor is on before the switch is set")
    for flag in [false, true] {
        defaults.set(flag, forKey: key)
        check(ArrowScrub.isEnabled(in: defaults) == flag, "the space bar reads the panel's \(flag)")
        let value = flag ? "1" : "0"
        defaults.set(value, forKey: key)
        check(ArrowScrub.isEnabled(in: defaults) == flag, "-Sill.arrowScrub \(value) reads as \(flag)")
    }
}

// Down at the touch, up at the lift, exactly as the plain cap does it.
do {
    var plain = HeldCap()
    var s = ArrowScrub()
    var mac = KeyStrokes()
    let start = s.begin(cap: left, at: .zero, time: 1, latched: .option)
    _ = applyToMac(start.events, keys: &mac)
    check(start.events == plain.touchDown(left, latched: .option, at: 1) && start.spendsLatch
          && start.ticks == 0 && mac.isDown(left) && mac.heldFlags == KeyStrokes.option,
          "⌥← goes down and spends Option immediately, as in HeldCap")
    let jitter = s.move(to: CGPoint(x: 5, y: 6), time: 1.04)
    let lift = s.end(at: CGPoint(x: 7.9, y: 0), time: 1.08)
    _ = applyToMac(lift.events, keys: &mac)
    check(jitter == .init() && lift == .init(events: plain.touchUp(left, at: 1.08))
          && mac.down.isEmpty && mac.heldFlags == 0 && !s.isActive,
          "a tap with jitter under 8 pt only releases the original chord at lift")

    let first = s.begin(cap: right, at: .zero, time: 2, latched: [])
    let second = s.begin(cap: up, at: .zero, time: 2.1, latched: .shift)
    _ = applyToMac(first.events + second.events, keys: &mac)
    check(first == .init(events: KeyChord.down(right, with: []))
          && second.events == KeyChord.up(right, with: []) + KeyChord.down(up, with: .shift)
          && !mac.isDown(right) && mac.isDown(up), "a new cap releases the old one before its own down")
    let cancelled = s.cancel()
    _ = applyToMac(cancelled.events, keys: &mac)
    check(cancelled == .init(events: KeyChord.up(up, with: .shift)) && !s.isActive
          && mac.down.isEmpty && mac.heldFlags == 0 && s.end(time: 2.2) == .init(),
          "cancellation releases the arrow and Shift once, even if a lift follows")
}

// Feed KeyStrokes' output to KeyRepeat just as InputInjector does. No client timer or second down.
do {
    var s = ArrowScrub()
    var mac = KeyStrokes()
    var repeating = KeyRepeat()
    let timing = KeyRepeat.Timing(delay: 0.5, interval: 1.0 / 30)
    func post(_ result: ArrowScrub.StepResult, at time: Double) {
        for key in applyToMac(result.events, keys: &mac) {
            repeating.posted(virtualKey: key.virtualKey, down: key.down, flags: key.flags, by: device,
                             at: time, timing: key.down ? timing : nil)
        }
    }
    post(s.begin(cap: left, at: .zero, time: 0, latched: .shift), at: 0)
    let held = s.move(to: CGPoint(x: 1, y: 2), time: 0.49)
    post(held, at: 0.49)
    check(held == .init() && repeating.step(at: 0.49, heard: 0.25, landing: .lands, holding: mac.heldFlags) == .wait(until: 0.5)
          && repeating.step(at: 0.5, heard: 0.5, landing: .lands, holding: mac.heldFlags)
              == .post(virtualKey: 123, flags: KeyStrokes.shift, next: 0.5 + timing.interval),
          "the Mac repeats ⇧← after its own 0.5 s delay")
    let crossing = s.move(to: CGPoint(x: 0, y: 8), time: 0.51)
    post(crossing, at: 0.51)
    check(crossing == .init(events: KeyChord.up(left, with: .shift)) && s.isScrubbing
          && mac.down.isEmpty && mac.heldFlags == 0
          && repeating.step(at: 0.55, heard: 0.55, landing: .lands, holding: mac.heldFlags) == .idle,
          "at exactly 8 pt the key comes up and repeat stops without a step")
    let slide = s.move(to: CGPoint(x: 16, y: 24), time: 0.75)
    post(slide, at: 0.75)
    let twoRight = KeyChord.press(right, with: .shift) + KeyChord.press(right, with: .shift)
    check(slide == .init(events: twoRight + KeyChord.press(down, with: .shift), ticks: 3)
          && s.end(time: 0.8) == .init() && mac.down.isEmpty && mac.heldFlags == 0 && repeating.held == nil,
          "a slide after repeat carries Shift on both axes and leaves nothing repeating")
}

// Only travel beyond the threshold counts, including the last sample at lift.
do {
    var s = ArrowScrub()
    _ = s.begin(cap: right, at: .zero, time: 0, latched: [])
    let barely = s.move(to: CGPoint(x: 8.5, y: 0), time: 0.01)
    check(barely == .init(events: KeyChord.up(right, with: [])) && s.isScrubbing && s.end(time: 0.02) == .init(),
          "even a fast move just past 8 pt adds nothing on crossing or lift")

    _ = s.begin(cap: left, at: CGPoint(x: 100, y: 100), time: 1, latched: .option)
    let before = s.move(to: CGPoint(x: 100, y: 94), time: 1.02)
    let flick = s.end(at: CGPoint(x: 100, y: 60), time: 1.04)
    let twoUp = KeyChord.press(up, with: .option) + KeyChord.press(up, with: .option)
    check(before == .init() && flick == .init(events: KeyChord.up(left, with: .option) + twoUp, ticks: 2),
          "a 40 pt upward flick at lift releases ⌥← before two ⌥↑ steps for the remaining 32 pt")

    _ = s.begin(cap: down, at: .zero, time: 2, latched: [])
    let diagonal = s.move(to: CGPoint(x: 6, y: 8), time: 2.1)
    let rest = s.end(at: CGPoint(x: 19, y: 23), time: 2.3)
    check(diagonal == .init(events: KeyChord.up(down, with: [])) && rest.ticks == 2
          && arrowDowns(rest.events) == [right, down],
          "a diagonal crossing retains the part of each axis beyond the 8 pt radius")
}

// Velocity and sample timing. A cap's first move uses the full sample speed and only the excess distance.
do {
    func drag(_ x: CGFloat, in seconds: Double) -> ArrowScrub.StepResult {
        var s = ArrowScrub()
        _ = s.begin(cap: right, at: .zero, time: 0, latched: [])
        return s.end(at: CGPoint(x: x, y: 0), time: seconds)
    }
    let slow = drag(24, in: 0.2)
    check(arrowDowns(slow.events) == [right, right] && slow.ticks == 2, "slow slide steps every 8 pt beyond the threshold")
    check(arrowDowns(drag(24, in: 0.1).events) == Array(repeating: right, count: 3),
          "at 240 pt/s, 16 pt beyond the threshold gives three 5 pt steps")
    check(arrowDowns(drag(-26, in: 0.05).events) == Array(repeating: left, count: 6),
          "at 520 pt/s, 18 pt beyond the threshold gives six 2.8 pt steps")

    var s = ArrowScrub()
    _ = s.begin(cap: right, at: .zero, time: 0, latched: [])
    _ = s.move(to: CGPoint(x: 8, y: 0), time: 0.1)
    check(s.move(to: CGPoint(x: 11, y: 0), time: 0.1005) == .init(),
          "the 120 Hz sample floor keeps 3 pt of delivery jitter out of the fast tier")
    check(s.move(to: CGPoint(x: 16, y: 0), time: 0.2).ticks == 1
          && s.end(at: CGPoint(x: 17, y: 0), time: 0.3) == .init(),
          "fractional travel counts once across samples")
}

// The space bar starts at the first point, with no threshold or arrow down.
do {
    var f = ArrowScrub()
    let start = f.beginFloating(at: .zero, time: 0, latched: .option)
    check(start == .init() && f.isScrubbing && f.move(to: CGPoint(x: 0, y: 6), time: 0.1) == .init()
          && f.end(time: 0.2) == .init(), "a short space bar slide sends nothing and keeps Option latched")
    _ = f.beginFloating(at: .zero, time: 0, latched: .option)
    let step = f.move(to: CGPoint(x: 5, y: 0), time: 0.02)
    check(step == .init(events: KeyChord.press(right, with: .option), ticks: 1)
          && f.end(time: 0.1) == .init(spendsLatch: true) && f.cancel() == .init(),
          "a 5 pt space bar slide can send ⌥→ and spends Option once on lift")
    _ = f.beginFloating(at: .zero, time: 1, latched: .command)
    let unused = f.cancel()
    _ = f.beginFloating(at: .zero, time: 2, latched: .command)
    let moved = f.move(to: CGPoint(x: 0, y: -16), time: 2.2)
    check(unused == .init() && moved == .init(events: KeyChord.press(up, with: .command), ticks: 1)
          && f.cancel() == .init(spendsLatch: true) && !f.isActive,
          "cancelling a floating cursor spends Command only if it moved the cursor")
}

// Cross-axis drift and the combined step budget.
do {
    var coal = ArrowScrub()
    _ = coal.beginFloating(at: .zero, time: 0.0, latched: [])
    let cRes = coal.move(to: CGPoint(x: 32, y: 16), time: 0.20)
    _ = coal.end(time: 0.25)
    check(arrowDowns(cRes.events) == Array(repeating: ArrowScrub.rightUsage, count: 4),
          "coalesced (32, 16) horizontal drag dampens minor Y delta and emits 4 → with 0 ↓",
          detail: "got \(arrowDowns(cRes.events))")

    // 4 frames of (+3 pt X, +12 pt Y) plus a coalesced (+10 pt X, +32 pt Y) vertical swipe emit Downs only and ZERO Rights!
    var sv = ArrowScrub()
    _ = sv.beginFloating(at: .zero, time: 0.0, latched: [])
    var vEvents: [InputEvent] = []
    for i in 1...4 {
        vEvents += sv.move(to: CGPoint(x: CGFloat(i * 3), y: CGFloat(i * 12)), time: Double(i) * 0.08).events
    }
    vEvents += sv.move(to: CGPoint(x: 22, y: 80), time: 0.52).events   // +10 pt X, +32 pt Y in one coalesced frame
    _ = sv.end(time: 0.55)
    check(arrowDowns(vEvents) == Array(repeating: ArrowScrub.downUsage, count: 5),
          "vertical scrub (+3, +12) × 4 then coalesced (+10, +32) dampens horizontal drift and emits 5 ↓ with 0 →",
          detail: "got \(arrowDowns(vEvents))")

    // Diagonal stall jump (300, 300) caps TOTAL emitted arrow presses across both axes to maxStepsPerUpdate (8):
    var diag = ArrowScrub()
    _ = diag.begin(cap: ArrowScrub.rightUsage, at: .zero, time: 0.0, latched: [])
    let jump = diag.move(to: CGPoint(x: 300, y: 300), time: 0.05)
    check(arrowDowns(jump.events).count == ArrowScrub.maxStepsPerUpdate && jump.ticks == ArrowScrub.maxStepsPerUpdate,
          "diagonal stall jump caps combined X+Y presses to maxStepsPerUpdate (8)")
}

// A hold locks Shift, a tap adds Option for one use. A new latch during the slide waits for the next key.
do {
    var s = ArrowScrub()
    var mac = KeyStrokes()
    var (latched, locked) = ModifierLock.held(.shift, latched: [], locked: [])
    (latched, locked) = ModifierLock.tapped(.option, latched: latched, locked: locked)
    let start = s.begin(cap: right, at: .zero, time: 0, latched: latched)
    if start.spendsLatch { latched = ModifierLock.spent(locked: locked) }
    check(latched == .shift && locked == .shift, "touch spends the tapped Option and keeps locked Shift")
    (latched, locked) = ModifierLock.tapped(.command, latched: latched, locked: locked)
    let horizontal = s.move(to: CGPoint(x: -16, y: 0), time: 0.2)
    let vertical = s.move(to: CGPoint(x: -16, y: 16), time: 0.4)
    let finish = s.cancel()
    let strokes = applyToMac(start.events + horizontal.events + vertical.events + finish.events, keys: &mac)
    let arrows = strokes.filter { $0.down && (123...126).contains($0.virtualKey) }
    check(arrows.map(\.virtualKey) == [124, 123, 125]
          && arrows.allSatisfy { $0.flags == KeyStrokes.option | KeyStrokes.shift }
          && !horizontal.spendsLatch && !vertical.spendsLatch && finish == .init()
          && mac.down.isEmpty && mac.heldFlags == 0,
          "the down and both axes carry the original ⌥⇧ without spending the new Command latch")
    let next = s.begin(cap: left, at: .zero, time: 1, latched: latched)
    if next.spendsLatch { latched = ModifierLock.spent(locked: locked) }
    let lift = s.end(time: 1.1)
    check(next.events + lift.events == KeyChord.press(left, with: [.command, .shift])
          && !lift.spendsLatch && latched == .shift && locked == .shift,
          "the next tap carries Command and Shift, leaving only locked Shift")
}

// Seeded gestures, including stationary holds, cancellations and steps delivered with the lift.
struct RNG {
    var state: UInt64
    mutating func next() -> UInt64 {
        state ^= state << 13; state ^= state >> 7; state ^= state << 17
        return state
    }
    mutating func int(_ n: Int) -> Int { Int(next() % UInt64(n)) }
    mutating func double(_ lo: Double, _ hi: Double) -> Double {
        lo + Double(next() % 10_000) / 10_000.0 * (hi - lo)
    }
}

let caps: [UInt16] = [ArrowScrub.leftUsage, ArrowScrub.rightUsage, ArrowScrub.upUsage, ArrowScrub.downUsage]
let modChoices: [KeyModifiers] = [[], .option, .shift, [.option, .shift], .command, [.control, .option]]
var rng = RNG(state: 0x5C8B_2026_1125)
var mac = KeyStrokes()
var s = ArrowScrub()
var randomFail: String?

for trial in 0..<4_000 {
    var t = Double(trial) * 2.0
    var p = CGPoint(x: 200, y: 200)
    let initial = modChoices[rng.int(modChoices.count)]
    let locked = initial.intersection(modChoices[rng.int(modChoices.count)])
    var uiLatch = initial
    var spends = 0
    var sentArrow = false

    func applyStep(_ result: ArrowScrub.StepResult) {
        for event in result.events {
            if case .key(let usage, true, let flags) = event, caps.contains(usage) {
                sentArrow = true
                if flags != initial.rawValue { randomFail = "trial \(trial): wrong modifiers on \(usage)" }
            }
        }
        _ = applyToMac(result.events, keys: &mac)
        if result.spendsLatch {
            uiLatch = ModifierLock.spent(locked: locked)
            spends += 1
        }
        if result.ticks > 8 || (s.isScrubbing && (!mac.down.isEmpty || mac.heldFlags != 0)) {
            randomFail = "trial \(trial): \(result.ticks) ticks, down=\(mac.down), flags=\(mac.heldFlags)"
        }
    }

    if rng.int(5) == 0 {
        applyStep(s.beginFloating(at: p, time: t, latched: uiLatch))
    } else {
        let cap = caps[rng.int(caps.count)]
        applyStep(s.begin(cap: cap, at: p, time: t, latched: uiLatch))
        if !mac.isDown(cap) || mac.heldFlags != initial.rawValue || uiLatch != locked {
            randomFail = "trial \(trial): wrong key or latch at touch"
        }
    }
    for _ in 0..<rng.int(8) {
        if rng.int(4) == 0 {
            t += rng.double(0.05, 0.75)
        } else {
            t += rng.double(0.001, 0.12)
            p.x += CGFloat(rng.double(-25, 25))
            p.y += CGFloat(rng.double(-25, 25))
        }
        applyStep(s.move(to: p, time: t))
    }
    if rng.int(4) == 0 {
        applyStep(s.cancel())
    } else {
        p.x += CGFloat(rng.double(-6, 6))
        p.y += CGFloat(rng.double(-6, 6))
        applyStep(s.end(at: p, time: t + 0.02))
    }
    if !mac.down.isEmpty || mac.heldFlags != 0 || s.isActive {
        randomFail = "trial \(trial): down=\(mac.down), heldFlags=\(mac.heldFlags), active=\(s.isActive)"
    }
    if spends != (sentArrow && !initial.isEmpty ? 1 : 0) || uiLatch != (sentArrow ? locked : initial) {
        randomFail = "trial \(trial): \(spends) spends, initial=\(initial), locked=\(locked), left=\(uiLatch)"
    }
    if randomFail != nil { break }
}
check(randomFail == nil, "4,000 random sequences leave the Mac clean and spend only the used latch once",
      detail: randomFail ?? "")

print("arrow-scrub: \(passed) passed, \(failed) failed")
exit(failed == 0 ? 0 : 1)
