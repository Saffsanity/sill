import CoreGraphics
import Foundation

// Where the input of a device that is only the Mac's trackpad lands (TrackpadPointer.swift, issue #551). Compiled
// with Sources/StreamProtocol, as build.sh does.
var failures = 0, checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}
typealias P = TrackpadPointer
func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
/// The global point a landing is.
func at(_ l: P.Landing?) -> CGPoint? {
    guard let l else { return nil }
    let p: (Double, Double)
    switch l.event {
    case .pointer(_, let x, let y), .scroll(let x, let y, _, _), .scrollGesture(_, let x, let y),
         .magnify(_, let x, let y, _), .rotate(_, let x, let y, _): p = (x, y)
    case .nudge, .key, .text, .inputSource, .specialKey: return nil
    }
    return CGPoint(x: l.rect.minX + CGFloat(p.0) * l.rect.width, y: l.rect.minY + CGFloat(p.1) * l.rect.height)
}
func near(_ a: CGPoint?, _ b: CGPoint, _ by: CGFloat = 0.01) -> Bool {
    guard let a else { return false }
    return abs(a.x - b.x) <= by && abs(a.y - b.y) <= by
}
func isMove(_ l: P.Landing?) -> Bool { if case .pointer(.move, _, _)? = l?.event { return true } else { return false } }

let mac = P.Display(frame: CGRect(x: 0, y: 0, width: 1000, height: 600), scale: 2)
let tv = P.Display(frame: CGRect(x: 1000, y: 0, width: 2000, height: 1000), scale: 1)      // right of the Mac's, taller
let left = P.Display(frame: CGRect(x: -800, y: 100, width: 800, height: 400), scale: 1)
let all = [mac, tv, left]
let main = mac.frame.width      // the width the device is told, and reckons in on every display

// Nowhere to land.
do {
    var t = P()
    check(t.land(.nudge(dx: 0.1, dy: 0), pointer: pt(5, 5), displays: [], mainWidth: main, at: 1) == nil, "no display: nowhere to land")
}

// A movement: from where the pointer reads, by fractions of the main display's width, both ways, on every display.
do {
    var t = P()
    let l = t.land(.nudge(dx: 0.1, dy: 0.1), pointer: pt(500, 300), displays: all, mainWidth: main, at: 1)
    check(isMove(l), "a movement lands as the pointer's move")
    check(near(at(l), pt(600, 400)), "a tenth of the width each way, down by the width too: \(String(describing: at(l)))")
    check(l?.rect == mac.frame && l?.scale == 2, "on the display the pointer is on, at its scale")
    var u = P()
    check(near(at(u.land(.nudge(dx: 0.1, dy: 0), pointer: pt(1500, 300), displays: all, mainWidth: main, at: 1)), pt(1600, 300)),
          "on the wider display, as many points as on the main one")
    var small = P()
    check(near(at(small.land(.nudge(dx: 0.1, dy: 0), pointer: pt(-700, 300), displays: all, mainWidth: main, at: 1)), pt(-600, 300)), "and on a smaller one")
    var none = P()
    check(near(at(none.land(.nudge(dx: 0.1, dy: 0), pointer: pt(1500, 300), displays: all, mainWidth: 0, at: 1)), pt(1700, 300)),
          "no main display's width: by the display's own")
    var v = P()
    check(near(at(v.land(.nudge(dx: -0.1, dy: -0.1), pointer: pt(500, 300), displays: all, mainWidth: main, at: 1)), pt(400, 200)), "back and up")
}

// Every other event lands where the pointer is, whatever place it says, and keeps what else it carries.
do {
    var t = P()
    func land(_ e: InputEvent) -> InputEvent? { t.land(e, pointer: pt(250, 150), displays: all, mainWidth: main, at: 1)?.event }
    check(land(.pointer(.leftDown, x: 0.9, y: 0.9)) == .pointer(.leftDown, x: 0.25, y: 0.25), "a press at the pointer")
    check(land(.pointer(.rightUp, x: 0.9, y: 0.9)) == .pointer(.rightUp, x: 0.25, y: 0.25), "a release too")
    check(land(.scroll(x: 0.9, y: 0.9, dx: 0.1, dy: -0.2)) == .scroll(x: 0.25, y: 0.25, dx: 0.1, dy: -0.2), "a scroll at the pointer, its amounts kept")
    check(land(.scrollGesture(.began, x: 0.9, y: 0.9)) == .scrollGesture(.began, x: 0.25, y: 0.25), "a scroll's phase")
    check(land(.magnify(.changed, x: 0.9, y: 0.9, amount: 0.3)) == .magnify(.changed, x: 0.25, y: 0.25, amount: 0.3), "a pinch")
    check(land(.rotate(.changed, x: 0.9, y: 0.9, degrees: 3)) == .rotate(.changed, x: 0.25, y: 0.25, degrees: 3), "a turn")
    check(land(.text("a")) == .text("a"), "text as it is")
    let key = InputEvent.key(hidUsage: 4, down: true, modifiers: 0)
    check(land(key) == key, "a key as it is")
}

// The place is remembered: a pointer that reads late loses nothing, and a slow stroke adds up.
do {
    var t = P()
    _ = t.land(.nudge(dx: 0.1, dy: 0), pointer: pt(500, 300), displays: all, mainWidth: main, at: 1)
    check(near(at(t.land(.nudge(dx: 0.1, dy: 0), pointer: pt(500, 300), displays: all, mainWidth: main, at: 1.008)), pt(700, 300)),
          "a pointer that does not show the last move yet")
    check(near(at(t.land(.pointer(.leftDown, x: 0, y: 0), pointer: pt(500, 300), displays: all, mainWidth: main, at: 1.02)), pt(700, 300)),
          "a press right after lands where the move left it")
    check(near(at(t.land(.pointer(.leftDown, x: 0, y: 0), pointer: pt(200, 200), displays: all, mainWidth: main, at: 1.4)), pt(200, 200)),
          "later, where the Mac's own mouse took it")
    check(near(at(t.land(.pointer(.leftDown, x: 0, y: 0), pointer: pt(900, 300), displays: all, mainWidth: main, at: 1.02 + 0.1)), pt(900, 300)),
          "a short pause later the live pointer wins (its own trackpad may have moved it)")
    check(near(at(t.land(.pointer(.leftUp, x: 0, y: 0), pointer: pt(200, 200), displays: all, mainWidth: main, at: 0.5)), pt(200, 200)),
          "a clock set back trusts the pointer")

    var slow = P()
    var read = pt(500, 300)
    for i in 0..<100 {      // a fifth of a point each, half a second apart, the Mac dropping each part of a pixel
        let p = at(slow.land(.nudge(dx: 0.0002, dy: 0.0002), pointer: read, displays: all, mainWidth: main, at: Double(i) * 0.5))!
        read = pt(p.x.rounded(.down), p.y.rounded(.down))
    }
    check(near(read, pt(520, 320), 1.01), "a slow stroke adds up though each step is under a pixel: \(read)")
}

// From one display to the next, and along the edges with nothing past them.
do {
    var t = P()
    let over = t.land(.nudge(dx: 0.1, dy: 0), pointer: pt(950, 300), displays: all, mainWidth: main, at: 1)
    check(near(at(over), pt(1050, 300)) && over?.rect == tv.frame && over?.scale == 1, "onto the display to the right, at its scale")
    let back = t.land(.nudge(dx: -0.1, dy: 0), pointer: pt(1050, 300), displays: all, mainWidth: main, at: 1.1)
    check(near(at(back), pt(950, 300)) && back?.rect == mac.frame, "and back")

    var crawl = P()
    var read = pt(998, 300), crossed = false
    for i in 0..<20 {
        let l = crawl.land(.nudge(dx: 0.0002, dy: 0), pointer: read, displays: all, mainWidth: main, at: Double(i) * 0.5)
        read = pt(at(l)!.x.rounded(.down), 300)
        if l?.rect == tv.frame { crossed = true }
    }
    check(crossed, "a slow stroke crosses too")

    var edge = P()
    let b = at(edge.land(.nudge(dx: 0.1, dy: 0.9), pointer: pt(500, 300), displays: all, mainWidth: main, at: 1))!
    check(near(b, pt(600, 600)) && b.y < 600, "past the bottom: held just inside it, and on along it: \(b)")
    var corner = P()
    let c = at(corner.land(.nudge(dx: -0.9, dy: 0), pointer: pt(500, 50), displays: all, mainWidth: main, at: 1))!
    check(near(c, pt(0, 50)), "the display to the left does not reach up there: held at the edge: \(c)")
    var slide = P()
    let s = at(slide.land(.nudge(dx: -0.3, dy: -0.2), pointer: pt(100, 150), displays: all, mainWidth: main, at: 1))!
    check(near(s, pt(-200, 100)), "past a corner it goes the way it goes most, held on the other: \(s)")
    var down = P()      // both ways lead somewhere: left onto the display there, down along this one
    let w = at(down.land(.nudge(dx: -0.1, dy: 0.45), pointer: pt(50, 110), displays: all, mainWidth: main, at: 1))!
    check(near(w, pt(0, 560)), "and mostly down past a corner, down: \(w)")
    var across = P()
    let a = at(across.land(.nudge(dx: -0.48, dy: 0.4), pointer: pt(50, 110), displays: all, mainWidth: main, at: 1))!
    check(near(a, pt(-430, 500)), "and mostly left past the same corner, left: \(a)")
    var alone = P()
    let one = at(alone.land(.nudge(dx: 2, dy: 2), pointer: pt(500, 300), displays: [mac], mainWidth: main, at: 1))!
    check(near(one, pt(1000, 600)) && one.x < 1000 && one.y < 600, "one display alone: its far corner, on it")
}

// What a device could say wrong, and a display that went.
do {
    var t = P()
    for (dx, dy) in [(Double.nan, 0.1), (0.1, .nan), (.infinity, 0), (0, -.infinity)] {
        check(near(at(t.land(.nudge(dx: dx, dy: dy), pointer: pt(500, 300), displays: [mac], mainWidth: main, at: 1)), pt(500, 300)), "\(dx), \(dy) moves nothing")
    }
    var far = P()
    let row = (0..<12).map { P.Display(frame: CGRect(x: CGFloat($0) * 100, y: 0, width: 100, height: 1000), scale: nil) }
    let f = at(far.land(.nudge(dx: 1e300, dy: 0), pointer: pt(50, 10), displays: row, mainWidth: 100, at: 1))!
    check(near(f, pt(250, 10)), "at most two widths a message: \(f)")
    var gone = P()
    let g = gone.land(.pointer(.leftDown, x: 0, y: 0), pointer: pt(5000, 300), displays: [mac, tv], mainWidth: main, at: 1)
    check(g?.rect == tv.frame && near(at(g), pt(3000, 300)), "a pointer on no display: the nearest one's edge")
    var flat = P()
    let empty = P.Display(frame: .zero, scale: nil)
    check(flat.land(.nudge(dx: 0.1, dy: 0), pointer: .zero, displays: [empty], mainWidth: main, at: 1) == nil, "a display with no size is none")
}

print(failures == 0 ? "trackpad-pointer: all \(checks) checks passed" : "trackpad-pointer: \(failures) of \(checks) checks FAILED")
exit(failures == 0 ? 0 : 1)
