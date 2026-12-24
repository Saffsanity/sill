import CoreGraphics
import Foundation
import StreamProtocol

// A device's click as a mouse's click, in time and in motion (2026-12-20, branch game-touch; Noah, playing a
// game on his iPhone Duo: a card "selected when I touch it, then I have to tap the target, then tap again", and
// others he had to "spam click"). A device sends a tap's move, its button's down and its up together, as the
// finger lifts (InputOverlay, TrackpadSurface), so the Mac posted all three in the same instant: the button was
// down for no time at all, where a mouse's click holds it down some 80 ms. An app that handles each event as it
// comes never noticed; one that looks at the mouse once a frame, as a game does, can find the button up at
// every look, and miss the click. Two rules, for every app and every device, with no wire change:
//   - ButtonHold: a button's up goes out no sooner than `minimum` after its down went out. Whatever comes after
//     the up (a move, a key, a scroll, the next click) waits behind it, so nothing overtakes it and every event
//     keeps its order. A down never waits for the rule (only behind an up that waits, which a hand cannot
//     make: two clicks 50 ms apart), so a click lands as soon as it did; a drag's up, long after its down,
//     and a double click's second down, a tap later, never wait.
//   - PointerDelta: a move and a drag carry the pointer's travel (kCGMouseEventDeltaX and Y), as a mouse's
//     motion does. A CGEvent made at a position carries none (0, 0), and an app that reads the motion rather
//     than the position (a game's drag, a Godot app's drag and drop, which starts once the motion adds up to
//     10 points) saw the pointer never move.
//
// Pure: Foundation, CoreGraphics and StreamProtocol, checked with swiftc in Tests/checks/button-hold.

/// The button rule: a queue of what a device sent, in order, each let out when it may go (InputInjector feeds
/// it every kind 8 and kind 45 message, `Item` being the message, and posts what it lets out).
package struct ButtonHold<Item> {
    package typealias Button = ButtonHoldTiming.Button
    package typealias Kind = ButtonHoldTiming.Kind

    /// When each button's down went out, while it is down (seconds, on the caller's clock).
    private var downAt: [Button: Double] = [:]
    /// What waits, in order: the first is always an up that may not go yet.
    private var waiting: [(item: Item, kind: Kind)] = []

    package init() {}

    /// Nothing waits.
    package var isEmpty: Bool { waiting.isEmpty }
    /// How many messages wait.
    package var count: Int { waiting.count }

    /// One message, arrived at `now`: what goes out now, in order (`take`'s own message last, or not yet).
    package mutating func take(_ item: Item, _ kind: Kind, now: Double) -> [Item] {
        waiting.append((item, kind))
        return due(now: now)
    }

    /// What may go out at `now`, from the front: everything up to an up whose down went out less than
    /// `ButtonHoldTiming.minimum` ago, which waits, and all behind it with it.
    package mutating func due(now: Double) -> [Item] {
        var out: [Item] = []
        while let first = waiting.first {
            switch first.kind {
            case .up(let button):
                if let at = downAt[button], now < at + ButtonHoldTiming.minimum { return out }
                downAt[button] = nil
            case .down(let button):
                downAt[button] = now
            case .other:
                break
            }
            out.append(first.item)
            waiting.removeFirst()
        }
        return out
    }

    /// When the up that waits may go (and with it what waits behind it); nil when nothing waits.
    package var nextDue: Double? {
        guard case .up(let button)? = waiting.first?.kind else { return nil }
        return downAt[button].map { $0 + ButtonHoldTiming.minimum } ?? -Double.infinity
    }

    /// Everything that waits, at once, in order (the host's end, a device leaving, a question about what the
    /// Mac has down): nothing must be left behind or overtaken.
    package mutating func flush(now: Double) -> [Item] {
        var out: [Item] = []
        for (item, kind) in waiting {
            switch kind {
            case .up(let button): downAt[button] = nil
            case .down(let button): downAt[button] = now
            case .other: break
            }
            out.append(item)
        }
        waiting.removeAll()
        return out
    }
}

/// The rule's numbers and what it sees of kind 8, apart from the generic queue.
package enum ButtonHoldTiming {
    package enum Button: Hashable, Sendable { case left, right }
    /// What the rule sees of a message: a button's down or up, or anything else.
    package enum Kind: Equatable, Sendable {
        case down(Button), up(Button), other
    }

    /// The shortest a device's button stays down on the Mac, in seconds: three frames of a game at 60 frames a
    /// second, one and a half at 30, and still under a mouse's own click (some 80 ms).
    package static let minimum = 0.05

    /// What a kind 8 message is to the rule: a left or right button's down or up, or anything else.
    package static func kind(of event: InputEvent) -> Kind {
        guard case .pointer(let action, _, _) = event else { return .other }
        switch action {
        case .leftDown: return .down(.left)
        case .leftUp: return .up(.left)
        case .rightDown: return .down(.right)
        case .rightUp: return .up(.right)
        case .move: return .other
        }
    }
}

/// The travel a move or a drag carries: from where the pointer was to where the event puts it, in whole
/// points (the fields are integers), each position rounded first, so that the travels of a stroke add up to
/// exactly where it went, however its positions fall between points.
package enum PointerDelta {
    package static func between(_ from: CGPoint, _ to: CGPoint) -> (dx: Int64, dy: Int64) {
        guard from.x.isFinite, from.y.isFinite, to.x.isFinite, to.y.isFinite else { return (0, 0) }
        return (whole(to.x) - whole(from.x), whole(to.y) - whole(from.y))
    }

    private static func whole(_ v: CGFloat) -> Int64 {
        let r = v.rounded()
        return r >= 1e9 ? 1_000_000_000 : r <= -1e9 ? -1_000_000_000 : Int64(r)
    }
}
