// ButtonHold and PointerDelta (Sources/SillHost/ButtonHold.swift), compiled with Sources/StreamProtocol as one
// module (build.sh): a device's button stays down on the Mac at least 50 ms, whatever comes after its up waits
// behind it in order, a down never waits for the rule, and a move or a drag carries the pointer's travel in whole
// points. Scenarios with the exact times (a Direct Touch tap, a Trackpad tap with a latched modifier, a drag, a
// double tap, a hold's right click, a pen behind an up, the host's end), then 20,000 random sessions against a
// model: each message goes out at the latest of its arrival, the message before it, and for an up its down plus
// 50 ms.
import CoreGraphics
import Foundation

var fails = 0, passes = 0
func check(_ ok: Bool, _ name: String) { if ok { passes += 1 } else { fails += 1; print("FAIL \(name)") } }

typealias T = ButtonHoldTiming
typealias Rule = ButtonHold<String>
let m = T.minimum

// MARK: - The number and what kind 8 is to the rule

check(m == 0.05, "a button stays down at least 50 ms: \(m)")
check(T.kind(of: .pointer(.leftDown, x: 0.5, y: 0.5)) == .down(.left), "a left down is the left button's down")
check(T.kind(of: .pointer(.leftUp, x: 0.5, y: 0.5)) == .up(.left), "a left up is the left button's up")
check(T.kind(of: .pointer(.rightDown, x: 0.5, y: 0.5)) == .down(.right), "a right down is the right button's down")
check(T.kind(of: .pointer(.rightUp, x: 0.5, y: 0.5)) == .up(.right), "a right up is the right button's up")
check(T.kind(of: .pointer(.move, x: 0.5, y: 0.5)) == .other, "a move is neither")
check(T.kind(of: .scroll(x: 0.5, y: 0.5, dx: 0, dy: 0.1)) == .other, "a scroll is neither")
check(T.kind(of: .text("a")) == .other, "text is neither")
check(T.kind(of: .key(hidUsage: 4, down: true, modifiers: 0)) == .other, "a key's down is not a button's")
check(T.kind(of: .key(hidUsage: 4, down: false, modifiers: 0)) == .other, "a key's up is not a button's")

// MARK: - A Direct Touch tap: its move, down and up together, as the finger lifts

do {
    var r = Rule(), t0 = 100.0
    check(r.take("move", .other, now: t0) == ["move"], "tap: the move goes at once")
    check(r.take("down", .down(.left), now: t0) == ["down"], "tap: the down goes at once, never later than before")
    check(r.take("up", .up(.left), now: t0) == [], "tap: the up waits")
    check(r.nextDue == t0 + m, "tap: the up is due 50 ms after the down: \(String(describing: r.nextDue))")
    check(r.due(now: t0 + m - 0.001) == [], "tap: 49 ms in, it still waits")
    check(r.take("key", .other, now: t0 + 0.01) == [], "tap: a key 10 ms after the tap waits behind the up")
    check(r.count == 2, "tap: two wait")
    check(r.due(now: t0 + m) == ["up", "key"], "tap: at 50 ms the up goes, the key after it")
    check(r.isEmpty && r.nextDue == nil, "tap: nothing waits after it")
    check(r.take("move2", .other, now: t0 + 0.2) == ["move2"], "tap: a move after it goes at once")
}

// MARK: - A Trackpad tap with a latched modifier: the modifier's key up after the click, in order

do {
    var r = Rule(), t0 = 5.0
    check(r.take("shift down", .other, now: t0) == ["shift down"], "latched: the modifier's down at once")
    check(r.take("down", .down(.left), now: t0) == ["down"], "latched: the click's down at once")
    check(r.take("up", .up(.left), now: t0) == [], "latched: the click's up waits")
    check(r.take("shift up", .other, now: t0) == [], "latched: the modifier's up waits behind it, so the click is a shift-click")
    check(r.due(now: t0 + 0.07) == ["up", "shift up"], "latched: both at the wake, the click's up first")
}

// MARK: - A drag: its up long after its down never waits

do {
    var r = Rule(), t0 = 1.0
    _ = r.take("down", .down(.left), now: t0)
    check(r.take("drag", .other, now: t0 + 0.01) == ["drag"], "drag: a drag 10 ms after the down goes at once (nothing waits)")
    check(r.take("up", .up(.left), now: t0 + 0.4) == ["up"], "drag: the up 400 ms in goes at once")
    check(r.take("stray up", .up(.left), now: t0 + 0.41) == ["stray up"], "an up with no down goes at once")
}
do {
    var r = Rule(), t0 = 2.0
    _ = r.take("down", .down(.left), now: t0)
    check(r.take("up", .up(.left), now: t0 + m) == ["up"], "an up exactly 50 ms after its down goes at once")
}

// MARK: - A double tap: the second down never waits

do {
    var r = Rule(), t0 = 10.0
    _ = r.take("move", .other, now: t0); _ = r.take("down1", .down(.left), now: t0); _ = r.take("up1", .up(.left), now: t0)
    check(r.due(now: t0 + m) == ["up1"], "double: the first up at 50 ms")
    check(r.take("move2", .other, now: t0 + 0.12) == ["move2"], "double: the second tap's move at once")
    check(r.take("down2", .down(.left), now: t0 + 0.12) == ["down2"], "double: the second down at once, 120 ms after the first")
    check(r.take("up2", .up(.left), now: t0 + 0.12) == [], "double: the second up waits for its own down")
    check(r.nextDue == t0 + 0.12 + m, "double: due 50 ms after the second down")
}

// MARK: - Two buttons: each up waits for its own down

do {
    var r = Rule(), t0 = 20.0
    _ = r.take("left down", .down(.left), now: t0)
    check(r.take("left up", .up(.left), now: t0 + 0.2) == ["left up"], "buttons: the left's up, its down 200 ms old, at once")
    _ = r.take("right down", .down(.right), now: t0 + 0.21)
    check(r.take("right up", .up(.right), now: t0 + 0.21) == [], "buttons: a hold's right click: the right up waits for the right down")
    check(r.nextDue == t0 + 0.21 + m, "buttons: due 50 ms after the right down")
}
do {
    var r = Rule(), t0 = 30.0
    _ = r.take("right down", .down(.right), now: t0)
    _ = r.take("left down", .down(.left), now: t0 + 0.2)
    check(r.take("right up", .up(.right), now: t0 + 0.2) == ["right up"], "buttons: a right up is not held by a left down")
}

// MARK: - A down that comes while an up waits goes behind it, at its time

do {
    var r = Rule(), t0 = 40.0
    _ = r.take("down1", .down(.left), now: t0); _ = r.take("up1", .up(.left), now: t0)
    check(r.take("down2", .down(.left), now: t0 + 0.01) == [], "behind: a down 10 ms later waits behind the up")
    check(r.take("up2", .up(.left), now: t0 + 0.01) == [], "behind: and its up")
    check(r.due(now: t0 + m) == ["up1", "down2"], "behind: the up, then the down, at 50 ms; the second up waits again")
    check(r.nextDue == t0 + m + m, "behind: the second up 50 ms after the second down went out")
    check(r.due(now: t0 + 2 * m) == ["up2"], "behind: and goes then")
}

// MARK: - flush: everything at once, in order, and a flushed down counts from the flush

do {
    var r = Rule(), t0 = 50.0
    _ = r.take("down1", .down(.left), now: t0); _ = r.take("up1", .up(.left), now: t0)
    _ = r.take("down2", .down(.left), now: t0 + 0.01); _ = r.take("text", .other, now: t0 + 0.01)
    check(r.flush(now: t0 + 0.02) == ["up1", "down2", "text"], "flush: all that waits, in order")
    check(r.isEmpty && r.nextDue == nil, "flush: nothing waits after it")
    check(r.flush(now: t0 + 0.02) == [], "flush: twice, nothing twice")
    check(r.take("up2", .up(.left), now: t0 + 0.03) == [], "flush: the flushed down counts from the flush: its up 10 ms later waits")
    check(r.nextDue == t0 + 0.02 + m, "flush: due 50 ms after the flush")
}
do {
    var r = Rule(), t0 = 60.0
    _ = r.take("down", .down(.left), now: t0); _ = r.take("up", .up(.left), now: t0)
    check(r.flush(now: t0 + 0.01) == ["up"], "flush: the up that waited")
    check(r.take("stray up", .up(.left), now: t0 + 0.02) == ["stray up"], "flush: an up after it, with no down since, goes at once")
}

// MARK: - 20,000 random sessions against the model

var rng = SystemRandomNumberGenerator()
var modelFails = 0, downsDelayed = 0, sessions = 0
for _ in 0..<20_000 {
    sessions += 1
    var r = Rule()
    var t = Double.random(in: 0...1000, using: &rng)
    // Arrivals: (name, kind, time), in time order; clusters as a device sends them.
    var arrivals: [(String, ButtonHoldTiming.Kind, Double)] = []
    var down: Set<ButtonHoldTiming.Button> = []
    for i in 0..<Int.random(in: 1...30, using: &rng) {
        t += [0, 0, 0, 0.001, 0.01, 0.03, 0.049, 0.05, 0.051, 0.12, 0.5].randomElement(using: &rng)!
        let b: ButtonHoldTiming.Button = Bool.random(using: &rng) ? .left : .right
        let kind: ButtonHoldTiming.Kind
        switch Int.random(in: 0..<4, using: &rng) {
        case 0: kind = down.contains(b) ? .up(b) : .down(b)
        case 1: kind = .up(b)        // sometimes an up with no down
        case 2: kind = .down(b)
        default: kind = .other
        }
        if case .down(let x) = kind { down.insert(x) }
        if case .up(let x) = kind { down.remove(x) }
        arrivals.append(("m\(i)", kind, t))
    }
    // The model: each goes out at max(arrival, the one before's out, an up's down's out + m).
    var expected: [String: Double] = [:]
    var prev = -Double.infinity
    var downOut: [ButtonHoldTiming.Button: Double] = [:]
    for (name, kind, at) in arrivals {
        var out = max(at, prev)
        switch kind {
        case .up(let b): if let d = downOut[b] { out = max(out, d + m) }; downOut[b] = nil
        case .down(let b): downOut[b] = out
        case .other: break
        }
        expected[name] = out; prev = out
    }
    // The driver: arrivals in order, the timer woken exactly when due.
    var got: [(String, Double)] = []
    var i = 0
    while i < arrivals.count || r.nextDue != nil {
        if let due = r.nextDue, i >= arrivals.count || due <= arrivals[i].2 {
            for n in r.due(now: due) { got.append((n, due)) }
            continue
        }
        let (name, kind, at) = arrivals[i]; i += 1
        let waitedBefore = !r.isEmpty
        let out = r.take(name, kind, now: at)
        for n in out { got.append((n, at)) }
        if case .down = kind, !waitedBefore, !out.contains(name) { downsDelayed += 1 }
    }
    let order = got.map { $0.0 } == arrivals.map { $0.0 }
    let times = got.allSatisfy { abs($0.1 - expected[$0.0]!) < 1e-9 }
    if !order || !times {
        modelFails += 1
        if modelFails <= 3 { print("  session: \(arrivals.map { "\($0.0) \($0.1) \($0.2)" }) got \(got) expected \(expected)") }
    }
}
check(modelFails == 0, "\(sessions) random sessions: every message out in order, at the model's time (\(modelFails) wrong)")
check(downsDelayed == 0, "random: a down with nothing waiting ahead of it always went at once (\(downsDelayed) delayed)")

// MARK: - PointerDelta: whole points, rounded first, adding up

typealias D = PointerDelta
func eq(_ a: (dx: Int64, dy: Int64), _ dx: Int64, _ dy: Int64) -> Bool { a.dx == dx && a.dy == dy }
check(eq(D.between(CGPoint(x: 100, y: 200), CGPoint(x: 112, y: 197)), 12, -3), "delta: 12 right, 3 up")
check(eq(D.between(CGPoint(x: 10.4, y: 20.6), CGPoint(x: 15.6, y: 18.4)), 6, -3), "delta: each position rounded first (10, 21 to 16, 18)")
check(eq(D.between(CGPoint(x: 10.4, y: 10.4), CGPoint(x: 10.6, y: 10.4)), 1, 0), "delta: a fifth of a point across a half is one point")
check(eq(D.between(CGPoint(x: 10.6, y: 10.6), CGPoint(x: 10.6, y: 10.6)), 0, 0), "delta: still is none")
check(eq(D.between(CGPoint(x: -5, y: 3), CGPoint(x: -20, y: 3)), -15, 0), "delta: on a display left of the main one")
check(eq(D.between(CGPoint(x: CGFloat.nan, y: 0), CGPoint(x: 5, y: 5)), 0, 0), "delta: from nowhere (not a number) none, no trap")
check(eq(D.between(CGPoint(x: 0, y: 0), CGPoint(x: CGFloat.infinity, y: 5)), 0, 0), "delta: to infinity none, no trap")
check(eq(D.between(CGPoint(x: 0, y: 0), CGPoint(x: 1e300, y: -1e300)), 1_000_000_000, -1_000_000_000), "delta: past Int64 held, no trap")
do {
    var all = true
    for _ in 0..<2_000 {
        var p = CGPoint(x: CGFloat.random(in: -3000...3000), y: CGFloat.random(in: -3000...3000))
        let start = p
        var sx: Int64 = 0, sy: Int64 = 0
        for _ in 0..<Int.random(in: 1...60) {
            let q = CGPoint(x: p.x + CGFloat.random(in: -7.3...7.3), y: p.y + CGFloat.random(in: -7.3...7.3))
            let d = D.between(p, q); sx += d.dx; sy += d.dy; p = q
        }
        let whole = D.between(start, p)
        if sx != whole.dx || sy != whole.dy { all = false }
    }
    check(all, "delta: 2,000 random strokes: the travels add up to exactly where each went")
}

print("\(passes) passed, \(fails) failed")
exit(fails == 0 ? 0 : 1)
