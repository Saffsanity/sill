// Pure check of iOSClient/TrackpadStroke.swift and iOSClient/TrackpadPalmGuard.swift:
//   Tests/checks/trackpad-stroke/run.sh
import CoreGraphics
import Foundation

var failures = 0, checks = 0
func check(_ ok: Bool, _ what: String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what)") }
}
func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
typealias Stroke = TrackpadStroke<Int>
let gap = 0.3

extension TrackpadStroke {
    /// The finger past the distance that makes a drag of a second tap, and back.
    mutating func cross(_ id: ID) { moved(id, to: pt(100 + Self.dragTravel + 1, 100)); moved(id, to: pt(100, 100)) }
}

/// A pad whose last stroke was a tap that clicked at `time`.
func tapped(at time: TimeInterval) -> Stroke {
    var s = Stroke()
    s.down(1, at: pt(100, 100), time: time - 0.05, dragGap: gap)
    check(s.up(1, at: 50) == .nothing, "a tap's lift lets no button go")
    check(s.tapClicks, "a tap clicks")
    s.tapped(at: time)
    return s
}

// MARK: Tap-drag

do {
    var s = tapped(at: 10)
    s.down(2, at: pt(100, 100), time: 10.2, dragGap: gap)
    check(!s.dragging && s.holdsBack, "the second landing holds nothing yet, and moves nothing")
    s.moved(2, to: pt(100, 100 + Stroke.dragTravel))
    check(s.holdsBack && !s.pointerMoved() && !s.dragging, "nor does a drift up to the drag's distance")
    s.moved(2, to: pt(100, 100.5 + Stroke.dragTravel))
    check(!s.holdsBack && !s.dragging, "past it the finger moves the pointer")
    check(s.pointerMoved(), "the finger's first real move presses the button")
    check(s.dragging, "and holds it")
    check(!s.pointerMoved(), "pressed once")
    check(s.up(2, at: 50) == .releases, "the lift lets it go")
    check(!s.dragging && s.up(2, at: 50) == .nothing, "once")
    check(!s.tapClicks, "a short drag that UIKit also calls a tap does not click again")
    s.down(3, at: pt(100, 100), time: 10.4, dragGap: gap)
    check(s.tapClicks, "the next stroke's tap clicks")
    check(!s.pointerMoved(), "a drag is no tap: the stroke after it moves the pointer")
}
do {
    var s = tapped(at: 10)
    s.down(2, at: pt(100, 100), time: 10.2, dragGap: gap)
    check(!s.tapClicks, "UIKit's tap clicks nothing, whether it comes before the lift is heard of")
    s.moved(2, to: pt(104, 103))
    check(s.up(2, at: 10.25) == .clicks, "lifted near where it landed: the second click of a double-click, drifted or not")
    check(!s.tapClicks && s.up(2, at: 10.25) == .nothing, "or after it: one click")
    s.down(3, at: pt(100, 100), time: 10.4, dragGap: gap)
    s.cross(3)
    check(s.pointerMoved(), "a double-click's second tap can start a drag too")
}
do {
    var s = tapped(at: 10)
    s.down(2, at: pt(100, 100), time: 10.2, dragGap: gap)
    s.cross(2)
    check(s.up(2, at: 10.3) == .nothing && !s.tapClicks, "past the distance and lifted before it moved the pointer: no click")
    s = tapped(at: 10)
    s.down(2, at: pt(100, 100), time: 10.2, dragGap: gap)
    check(s.up(2, at: nil) == .nothing && !s.tapClicks, "a second tap the system took is no click")
    s.down(3, at: pt(100, 100), time: 10.3, dragGap: gap)
    check(!s.holdsBack && s.tapClicks, "and the stroke after it an ordinary one")
}
do {
    var late = tapped(at: 10)
    late.down(2, at: pt(100, 100), time: 10.31, dragGap: gap)
    check(!late.holdsBack && late.tapClicks && !late.pointerMoved(), "past the gap: a move, held back by nothing")
    var edge = tapped(at: 10)
    edge.down(2, at: pt(100, 100), time: 10.29, dragGap: gap)
    edge.cross(2)
    check(edge.pointerMoved(), "within the gap: a drag")
    var off = tapped(at: 10)
    off.down(2, at: pt(100, 100), time: 10.1, dragGap: nil)
    check(!off.holdsBack && off.tapClicks, "a pad without tap-drag holds nothing back, and UIKit's tap clicks")
    check(!off.pointerMoved(), "a pad without tap-drag only moves")
    var first = Stroke()
    first.down(1, at: pt(0, 0), time: 0.1, dragGap: gap)
    check(!first.pointerMoved(), "no tap before it: a move")
    // A tap used up by the stroke after it.
    var used = tapped(at: 10)
    used.down(2, at: pt(100, 100), time: 10.05, dragGap: gap)
    used.cross(2)
    check(used.up(2, at: 50) == .nothing, "nothing held")
    used.down(3, at: pt(100, 100), time: 10.2, dragGap: gap)
    check(!used.holdsBack && !used.pointerMoved(), "a tap counts for the next stroke alone")
}

do {
    // In numbers: a few points are a tap's drift, 9 a drag.
    var s = tapped(at: 10)
    s.down(2, at: pt(100, 100), time: 10.2, dragGap: gap)
    s.moved(2, to: pt(107, 100))
    check(s.holdsBack, "7 pt off is still a tap")
    s.moved(2, to: pt(109, 100))
    check(!s.holdsBack && s.pointerMoved(), "9 pt off drags")
}

// MARK: A second finger soon after a tap

do {
    var s = tapped(at: 10)
    s.down(2, at: pt(100, 100), time: 10.10, dragGap: gap)
    s.down(3, at: pt(160, 100), time: 10.13, dragGap: gap)
    check(!s.dragging && !s.holdsBack && !s.pointerMoved(), "two fingers after a tap hold no button")
    check(s.twoFingerTapClicks && s.tapClicks, "their tap is UIKit's to see, and right-clicks")
    check(s.up(3, at: 50) == .nothing && !s.pointerMoved(), "nor when one of them lifts and the other goes on")
    check(s.up(2, at: 50) == .nothing, "and no button is let go")
}
do {
    var s = tapped(at: 10)
    s.down(2, at: pt(100, 100), time: 10.10, dragGap: gap)
    s.down(3, at: pt(160, 100), time: 10.12, dragGap: gap)
    s.down(4, at: pt(220, 100), time: 10.14, dragGap: gap)
    check(!s.dragging, "three fingers landing one after another hold nothing, so the stroke can go silent")
}

// MARK: Which finger ends the drag

do {
    var s = tapped(at: 10)
    s.down(2, at: pt(100, 100), time: 10.1, dragGap: gap)
    s.cross(2)
    check(s.pointerMoved(), "a drag")
    s.down(3, at: pt(200, 100), time: 10.5, dragGap: gap)
    check(s.dragging && s.up(3, at: 50) == .nothing && s.dragging, "another finger's lift leaves the button held")
    check(!s.twoFingerTapClicks, "and is no right click")
    check(s.up(2, at: 50) == .releases && !s.dragging, "the dragging finger's own lets it go")
}
do {
    var s = tapped(at: 10)
    s.down(2, at: pt(100, 100), time: 10.1, dragGap: gap)
    s.cross(2)
    _ = s.pointerMoved()
    check(s.abandon(), "a pad taken away mid-drag lets the button go")
    check(!s.abandon() && !s.dragging && s.up(2, at: 50) == .nothing, "once")
    s.down(5, at: pt(1, 1), time: 11, dragGap: gap)
    check(s.tapClicks && s.twoFingerTapClicks, "and the next stroke starts clean")
    var idle = Stroke()
    check(!idle.abandon(), "nothing held, nothing let go")
}

// MARK: A two-finger tap

do {
    var s = Stroke()
    s.down(1, at: pt(100, 100), time: 1, dragGap: nil)
    s.down(2, at: pt(160, 100), time: 1.02, dragGap: nil)
    for i in 0..<60 {
        let jitter: CGFloat = i % 2 == 0 ? 0.6 : 0
        s.moved(1, to: pt(100 + jitter, 100)); s.moved(2, to: pt(160, 100 + jitter))
    }
    check(s.twoFingerTapClicks, "jitter that adds up to no distance is still a tap")
    s.moved(2, to: pt(160 + Stroke.tapTravel, 100))
    check(s.twoFingerTapClicks, "at the limit too")
    s.moved(2, to: pt(161 + Stroke.tapTravel, 100))
    s.moved(2, to: pt(160, 100))
    check(!s.twoFingerTapClicks, "a finger that went past it and came back is none")
    _ = s.up(1, at: 50); _ = s.up(2, at: 50)
    check(!s.twoFingerTapClicks, "the tap's action runs after the lifts: still none")
    s.down(3, at: pt(100, 100), time: 2, dragGap: nil)
    s.down(4, at: pt(160, 100), time: 2, dragGap: nil)
    check(s.twoFingerTapClicks, "the next stroke's is one")
    s.scrolled()
    _ = s.up(3, at: 50); _ = s.up(4, at: 50)
    check(!s.twoFingerTapClicks, "a stroke that scrolled does not right-click")
    s.down(5, at: pt(100, 100), time: 3, dragGap: nil)
    s.down(6, at: pt(160, 100), time: 3, dragGap: nil)
    check(s.twoFingerTapClicks, "the stroke after a scroll does")
    s.moved(9, to: pt(500, 500))
    check(s.up(9, at: 50) == .nothing, "a finger it never saw is nothing")
}

// MARK: The edge band

do {
    let pad = CGRect(x: 0, y: 0, width: 645, height: 435)
    let edges = TrackpadPalmGuard(edgeInset: 14)
    check(!edges.rejects(pt(200, 200), in: pad, holdingButton: false), "the middle is taken")
    for p in [pt(5, 200), pt(638, 200), pt(300, 4), pt(300, 430), pt(0, 0)] {
        check(edges.rejects(p, in: pad, holdingButton: false), "\(p) in the band is not")
        check(!edges.rejects(p, in: pad, holdingButton: true), "\(p) is, while a button is held")
        check(!TrackpadPalmGuard(edgeInset: 0).rejects(p, in: pad, holdingButton: false), "\(p) is, with no band")
    }
    for p in [pt(14, 200), pt(631, 200), pt(300, 14), pt(300, 421)] {
        check(!edges.rejects(p, in: pad, holdingButton: false), "\(p) just inside is taken")
    }
    check(!edges.rejects(pt(0, 0), in: .zero, holdingButton: false), "a pad with no size rejects nothing")
}

print("\(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
