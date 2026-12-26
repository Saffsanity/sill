import CoreGraphics
import Foundation

// A device's pointer move with the travel a mouse's move carries (issue #481: hovering a clip in Final Cut Pro's
// timeline from an iPad never showed its frames, while the pointer itself moved there).
//
// The iPad's hover does reach the Mac: every move of its pointer over the picture is a kind 8 move, posted as a
// mouse-moved event where it lands. But a CGEvent made at a position says nothing of motion: its
// kCGMouseEventDeltaX and Y are 0 and 0 (and so are the unaccelerated ones beside them), which no mouse's move ever
// says, and which an app may read as a pointer that did not move: a timeline that must not skim while it scrolls
// under a still pointer, a knob or a number dragged up and down with the pointer hidden, a game's camera. So a move
// and a drag carry the pointer's travel, as a mouse's do. Everything that reads only where the pointer is was right
// before and is as it was.
//
// `between` is the rule of the parked draft #564 (branch game-touch), which needed it for a game's drag; here it is
// alone, with where the travel is counted from (`PointerTravel`).
//
// Pure: Foundation and CoreGraphics only, checked with swiftc (Tests/checks/pointer-delta; its `package` access
// needs -package-name sill). Nothing here posts anything: InputInjector stamps the event it is about to post.

package enum PointerDelta {
    /// The travel from one place to another in whole points (the fields are integers): each position rounded
    /// first, so that the travels of a slow stroke, under a point at a time, add up to exactly where it went,
    /// however its positions fall between points. Nothing for a position that is no number.
    package static func between(_ from: CGPoint, _ to: CGPoint) -> (dx: Int64, dy: Int64) {
        guard from.x.isFinite, from.y.isFinite, to.x.isFinite, to.y.isFinite else { return (0, 0) }
        return (whole(to.x) - whole(from.x), whole(to.y) - whole(from.y))
    }

    /// Held to a billion points either way: Int64(_:) traps on a number past its range.
    private static func whole(_ v: CGFloat) -> Int64 { Int64(min(max(v.rounded(), -1e9), 1e9)) }
}

/// Where a move's travel is counted from: the place Sill's last pointer event went to, while a device is driving
/// (`settle`), else where the Mac's pointer is.
///
/// Not the Mac's pointer each time: a post takes effect a moment later, so two moves that come together would both
/// be counted from before the first; and an app that hides the pointer and holds it still during a drag (a knob, a
/// number field, a game) leaves it where the drag began, so every move would carry the whole drag again. And not the
/// last event's place for ever: the Mac's own mouse may have moved the pointer since, or an app warped it.
package struct PointerTravel: Sendable {
    /// Seconds after one of Sill's pointer events during which the next is counted from it: PointerControl.settle,
    /// the time in which a pointer that moves is taken for the device's.
    package static let settle = 0.25

    private var last: CGPoint?
    private var at = -Double.infinity

    package init() {}

    /// A pointer event about to be posted at `location`, `now` (seconds, the caller's clock): how far the pointer
    /// travels with it. Told of every pointer event, a button's too, so the next move starts where this one leaves
    /// the pointer. `pointer`, where the Mac's pointer is, is read only when no device was driving.
    package mutating func went(to location: CGPoint, at now: Double, from pointer: () -> CGPoint) -> (dx: Int64, dy: Int64) {
        let driving = now >= at && now - at <= Self.settle
        let start = driving ? last ?? pointer() : pointer()
        last = location
        at = now
        return PointerDelta.between(start, location)
    }

    /// Whether an event of this type says how far the pointer moved: a move and a drag. A button's down and up say 0
    /// and 0, as a mouse's do.
    package static func carries(_ type: CGEventType) -> Bool {
        switch type {
        case .mouseMoved, .leftMouseDragged, .rightMouseDragged: return true
        default: return false
        }
    }
}
