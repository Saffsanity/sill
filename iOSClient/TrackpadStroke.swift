import CoreGraphics
import Foundation

/// What a stroke on the trackpad is besides motion, from its first finger down to its last up: a click, a tap-drag
/// (Trackpad Only), a two-finger tap. `TrackpadSurface` feeds it every touch the pad takes and asks it as UIKit's taps
/// recognize, whose actions run after the lift: what a stroke was stands until the next one's first finger.
///
/// Tap-drag: a finger that lands soon after a tap is only a *candidate*. It moves nothing until it is `dragTravel` from
/// where it landed, and the button goes down as it first moves the pointer after that. So a scroll, a right click or a
/// three-finger swipe begun soon after a tap, whose fingers rarely land together, holds no button. Lifted before, it is the
/// second click of a double-click however it drifted: the Mac takes a press after a move for a first click, so a tap that
/// nudged the pointer would make two single clicks. That click is decided here, at the lift, since a drift can fail
/// UIKit's tap.
///
/// Pure: CoreGraphics and Foundation, checked in Tests/checks/trackpad-stroke. Main thread, as the touches come.
struct TrackpadStroke<ID: Hashable> {
    /// How far each finger of a two-finger tap may get from where it landed, in points: about what a pan takes to begin.
    /// From the landing, not along the path, which a resting finger's jitter alone makes long.
    static var tapTravel: CGFloat { 10 }

    /// How far a finger that landed soon after a tap gets from there before it drags, in points: past a tap's drift.
    static var dragTravel: CGFloat { 8 }

    /// What a finger's lift does to the left button: nothing, a whole click, or the up of a drag's.
    enum Lift { case nothing, clicks, releases }

    /// Each finger down, and where it landed.
    private var fingers: [ID: CGPoint] = [:]
    /// When the last tap clicked, until the next stroke uses it up.
    private var lastTap: TimeInterval?
    /// The finger whose first move holds the button down.
    private var candidate: ID?
    /// The finger that holds it.
    private var dragger: ID?
    /// This stroke held the button.
    private var dragged = false
    /// This stroke's click is decided here, at its lift, and not by UIKit's tap: it began as a candidate.
    private var decides = false
    /// This stroke scrolled, or pinched for the Mac.
    private var hasScrolled = false
    /// The farthest any finger of this stroke got from where it landed.
    private var farthest: CGFloat = 0

    /// The left button is held by a tap-drag.
    var dragging: Bool { dragger != nil }
    /// A finger that may drag is still where a tap would be: the pointer stays.
    var holdsBack: Bool { candidate != nil && farthest <= Self.dragTravel }
    /// Whether a tap UIKit saw is a click: not a second tap's, which clicks as it lifts (`up`), nor a short drag's.
    var tapClicks: Bool { !decides }
    /// Whether a two-finger tap UIKit saw is a right click.
    var twoFingerTapClicks: Bool { !dragged && !hasScrolled && farthest <= Self.tapTravel }

    /// A finger lands. `dragGap`: how soon after a tap a landing may become a drag; nil on a pad without tap-drag.
    mutating func down(_ id: ID, at point: CGPoint, time: TimeInterval, dragGap: TimeInterval?) {
        if fingers.isEmpty {
            dragged = false
            decides = false
            hasScrolled = false
            farthest = 0
            candidate = nil
            if let dragGap, let lastTap, time - lastTap <= dragGap { (candidate, decides) = (id, true) }
            lastTap = nil
        } else if candidate != nil {
            candidate = nil     // a second finger: a scroll, a right click or a gesture
            decides = false     // UIKit's again
        }
        fingers[id] = point
    }

    mutating func moved(_ id: ID, to point: CGPoint) {
        guard let landed = fingers[id] else { return }
        farthest = max(farthest, hypot(point.x - landed.x, point.y - landed.y))
    }

    /// One finger's motion moved the pointer. True when the left button goes down now.
    mutating func pointerMoved() -> Bool {
        guard let id = candidate, !holdsBack else { return false }
        candidate = nil
        dragger = id
        dragged = true
        return true
    }

    /// A finger lifts at `time`, or the system takes it (nil), which clicks nothing. A drag's button comes up with the
    /// finger that held it; another's lift leaves it down.
    mutating func up(_ id: ID, at time: TimeInterval?) -> Lift {
        fingers[id] = nil
        if candidate == id, holdsBack, let time {
            candidate = nil
            lastTap = time
            return .clicks
        }
        if candidate == id { candidate = nil }
        guard dragger == id else { return .nothing }
        dragger = nil
        return .releases
    }

    /// The pad left the screen, whatever UIKit said of its touches. True when the button was held.
    mutating func abandon() -> Bool {
        let held = dragging
        fingers = [:]
        candidate = nil
        dragger = nil
        return held
    }

    /// Two fingers scrolled, or pinched for the Mac.
    mutating func scrolled() { hasScrolled = true }

    /// A tap UIKit saw clicked at `time` (its lift, on the touches' own clock).
    mutating func tapped(at time: TimeInterval) { lastTap = time }
}
