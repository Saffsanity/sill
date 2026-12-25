/// Whether a stroke on one of Settings' pages is the swipe in from the leading edge that goes back a page (Noah, 2026-12-25:
/// "I'd like to be able to swipe from the left edge inside a menu in settings to get back to the previous page";
/// docs/settings-pane-plan.md, "Menus"), and at the lift whether it goes back. Full screen's own rules, which Noah settled on his
/// devices: `EdgeSwipe` for the start, one finger that landed within 24 pt of the edge (or the safe area there, where wider) and
/// set off toward the trailing one no steeper than 45°; `EdgeReveal` for the rest, a third of the width, 80 pt at most, or a
/// flick. Unlike there a finger may rest first: nothing in Settings is waiting for a long press at the edge.
///
/// It is told where the finger landed and each place it was at since, never the pan's translation: UIKit counts that from where
/// the pan begins, 10 pt past the landing (the touch rig, 2026-11-12). Until 2026-12-25 the landing was worked out from it, and
/// the swipe did not work for Noah: most likely a finger at its usual speed showed under the 8 pt it is judged at
/// (docs/steps/2026-12-25-settings-swipe-back.md).
///
/// Pure (FullScreenPolicy.swift's rules alone): Tests/checks/settings-menus. x is measured from the leading edge, whichever that is.
struct SettingsBackDrag: Equatable {
    private var edge = EdgeSwipe()

    /// A finger landed, `alone` or beside another; `inset`, the safe area at the leading edge. False: no swipe back.
    mutating func landed(x: Double, y: Double, inset: Double, alone: Bool) -> Bool {
        Self.may(edge.began(x: x, y: y, t: 0, band: EdgeSwipe.reach(leftInset: inset), alone: alone))
    }

    /// It is here now. False: it is something else, for good.
    mutating func moved(x: Double, y: Double) -> Bool { Self.may(edge.moved(x: x, y: y, t: 0)) }

    /// Another finger came down.
    mutating func another() -> Bool { Self.may(edge.another()) }

    /// UIKit's pan would begin now, 10 pt from the landing as the crow flies. A slant can be there with neither side at the 8 pt
    /// it is judged at: then by where it is.
    var begins: Bool {
        switch edge.verdict {
        case .swipe: return true
        case .notASwipe: return false
        case .undecided:
            guard let landing = edge.landing, let last = edge.last else { return false }
            return last.x > landing.x && abs(last.y - landing.y) <= last.x - landing.x
        }
    }

    /// How far the page has come with the finger, 0…1 of the width.
    static func drawn(travel: Double, width: Double) -> Double { EdgeReveal.progress(translation: travel, width: width) }

    /// At the lift: back a page (true), or the page goes to its place again.
    static func goesBack(travel: Double, velocity: Double, width: Double) -> Bool {
        EdgeReveal.finishes(translation: travel, velocity: velocity, width: width)
    }

    /// The console's words for it (Debug builds).
    var numbers: String { edge.numbers }

    private static func may(_ verdict: EdgeSwipe.Verdict) -> Bool {
        if case .notASwipe = verdict { return false }
        return true
    }
}
