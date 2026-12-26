import CoreGraphics
import Foundation

/// Which way the fingers went, on a device's scroll as the Mac's apps read it (issue #334: a sideways two-finger swipe in
/// Mail went the wrong way; addhumal found the mark). A trackpad's scroll says two things: how far the content is to move,
/// and whether that is the way the fingers went (natural scrolling) or against it. Scrolling needs the first alone, but a
/// swipe (a message in Mail, a page back in Safari) is the fingers' own way, which AppKit works out from the two together:
/// `NSEvent.scrollingDeltaX` with `isDirectionInvertedFromDevice`. An event made in software says "against the fingers" unless
/// told otherwise, and Sill's deltas follow them, so every such swipe came out backwards.
///
/// A device's deltas follow the fingers, natural scrolling's way, whatever this Mac's own setting is, unless its Reverse
/// Scrolling turned them around, which it says as the gesture begins (`InputEvent.scrollGesture`'s `reversed`). A device from
/// before that says nothing, and is taken to follow them, as nearly every one does.
///
/// The event's field for the mark has no public name: 137, which CoreGraphics keeps with the event wherever it goes
/// (Tests/checks/scroll-mark builds events and reads them back as an app does; none is posted). A private number, as the
/// pinch's fields are (InputInjector); should a macOS drop it, a swipe goes the way it does without it.
package enum ScrollMark {
    package static let field = CGEventField(rawValue: 137)!

    /// Whether an event says that its deltas follow the fingers: every event of a gesture and of its coast, the closing
    /// ones too, whose scroll follows them; never a wheel's plain deltas, which no app takes for a swipe and which go out as
    /// they always have.
    package static func followsFingers(phased: Bool, reversed: Bool?) -> Bool { phased && reversed != true }

    package static func set(_ follows: Bool, on event: CGEvent) {
        event.setIntegerValueField(field, value: follows ? 1 : 0)
    }

    package static func isSet(on event: CGEvent) -> Bool { event.getIntegerValueField(field) != 0 }
}
