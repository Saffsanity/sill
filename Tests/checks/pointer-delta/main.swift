import CoreGraphics
import Foundation

// PointerDelta and PointerTravel (Sources/SillHost/PointerDelta.swift), issue #481: the travel a device's pointer move
// carries, as a mouse's does, where an event made at a position says 0, 0. What the travel is, where it is counted from
// (the last event while a device drives, the Mac's pointer otherwise), that a stroke's travels add up to where it went,
// and which events carry one. Compiled by ../module.py with -package-name sill. Nothing is posted.

var failures = 0, checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}
func P(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x, y: y) }
func same(_ a: (dx: Int64, dy: Int64), _ x: Int64, _ y: Int64, _ what: String, line: Int = #line) {
    check(a.dx == x && a.dy == y, "\(what): \(a.dx), \(a.dy), expected \(x), \(y)", line: line)
}

// MARK: The cause

// What the Mac was sent before: an event made at a position says the pointer did not move, whatever its position was.
if let bare = CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: P(400.4, 300.6), mouseButton: .left) {
    check(bare.getIntegerValueField(.mouseEventDeltaX) == 0 && bare.getIntegerValueField(.mouseEventDeltaY) == 0,
          "a move CoreGraphics makes at a position carries no travel: \(bare.getIntegerValueField(.mouseEventDeltaX))")
    bare.setIntegerValueField(.mouseEventDeltaX, value: -7)
    bare.setIntegerValueField(.eventUnacceleratedPointerMovementX, value: -7)
    check(bare.getIntegerValueField(.mouseEventDeltaX) == -7 && bare.getIntegerValueField(.eventUnacceleratedPointerMovementX) == -7,
          "both fields hold what is set in them")
}

// MARK: The travel between two places

same(PointerDelta.between(P(100, 100), P(103, 98)), 3, -2, "three right, two up")
same(PointerDelta.between(P(100, 100), P(100, 100)), 0, 0, "nowhere")
same(PointerDelta.between(P(0.4, 0.4), P(0.6, 0.6)), 1, 1, "across a half: the positions are rounded, not the difference")
same(PointerDelta.between(P(0.6, 0.6), P(1.4, 1.4)), 0, 0, "within a point: nothing yet")
same(PointerDelta.between(P(-1200.5, 40), P(1512, -900.25)), 2713, -940, "across displays, left of and above the main one")
same(PointerDelta.between(P(.nan, 0), P(5, 5)), 0, 0, "from no number")
same(PointerDelta.between(P(0, 0), P(5, .infinity)), 0, 0, "to infinity")
same(PointerDelta.between(P(-1e30, 0), P(1e30, 0)), 2_000_000_000, 0, "held to a billion points a side, never a trap")

// MARK: Where it is counted from

do {
    var t = PointerTravel(); var asked = 0
    let mac = { () -> CGPoint in asked += 1; return P(500, 400) }
    same(t.went(to: P(510, 400), at: 10, from: mac), 10, 0, "the first move: from where the Mac's pointer is")
    check(asked == 1, "the Mac's pointer read once")
    same(t.went(to: P(530, 395), at: 10.008, from: mac), 20, -5, "the next, 8 ms later: from the last event, not from a pointer the first may not have moved yet")
    check(asked == 1, "the Mac's pointer not read again while the device drives")
    same(t.went(to: P(540, 395), at: 10.258, from: mac), 10, 0, "still driving a settle later")
    same(t.went(to: P(540, 395), at: 10.6, from: mac), 40, -5, "longer: from the Mac's pointer, which its own mouse may have moved")
    check(asked == 2, "and that is read")
    same(t.went(to: P(541, 396), at: 9, from: mac), 41, -4, "a clock that went back: from the Mac's pointer")
}
// An app that hides the pointer and holds it still during a drag (a knob, a number field, a game's camera): every read
// gives where the drag began, and each move carries only its own travel.
do {
    var t = PointerTravel(); var total: Int64 = 0
    for step in 0...20 { total += t.went(to: P(500, 400 - Double(step) * 3), at: Double(step) * 0.008, from: { P(500, 400) }).dy }
    check(total == -60, "a knob turned 60 points: 60 in all, not each move from where it began (\(total))")
}
// A button's event is told too, so the move after it starts where it left the pointer.
do {
    var t = PointerTravel()
    _ = t.went(to: P(100, 100), at: 1, from: { P(0, 0) })
    same(t.went(to: P(120, 100), at: 1.001, from: { P(0, 0) }), 20, 0, "a press 20 points on")
    same(t.went(to: P(121, 100), at: 1.01, from: { P(0, 0) }), 1, 0, "the drag's first move: from the press")
}

// MARK: Which events carry one

for type in [CGEventType.mouseMoved, .leftMouseDragged, .rightMouseDragged] { check(PointerTravel.carries(type), "\(type.rawValue) carries its travel") }
for type in [CGEventType.leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp, .scrollWheel, .keyDown, .flagsChanged, .tabletProximity] {
    check(!PointerTravel.carries(type), "\(type.rawValue) carries none, as a mouse's button says 0, 0")
}

// MARK: Random strokes

struct Seeded: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 { state &+= 0x9E3779B97F4A7C15; var z = state; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; return z ^ (z >> 31) }
}
var rng = Seeded(state: 481)
for session in 0..<3000 {
    var t = PointerTravel(), now = 0.0
    var at = P(Double.random(in: -3000...3000, using: &rng), Double.random(in: -2000...2000, using: &rng))
    let start = at
    var sum = (dx: Int64(0), dy: Int64(0)), moves = 0
    for _ in 0..<Int.random(in: 1...120, using: &rng) {
        now += Double.random(in: 0.0001...0.24, using: &rng)
        let reach = Bool.random(using: &rng) ? 0.7 : 40
        at = P(at.x + Double.random(in: -reach...reach, using: &rng), at.y + Double.random(in: -reach...reach, using: &rng))
        let step = t.went(to: at, at: now, from: { start })
        sum.dx += step.dx; sum.dy += step.dy; moves += 1
    }
    let whole = (dx: Int64(at.x.rounded()) - Int64(start.x.rounded()), dy: Int64(at.y.rounded()) - Int64(start.y.rounded()))
    check(sum == whole, "session \(session): \(moves) moves add up to \(sum), the stroke went \(whole)")
}

print("\(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
