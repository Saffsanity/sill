import CoreGraphics
import Foundation

/// Hands at rest on the trackpad under Sill's own keyboard (issue #403, LaptopKeyboard): the trackpad lies where the palms
/// and the thumbs of someone typing come down, and to a trackpad a thumb that brushes it is a click, a palm that lies on it a
/// drag (a finger held still presses the button), two of them a scroll or a right click. On a laptop macOS leaves a trackpad's
/// touches alone while keys go down; here the same is Sill's to do.
///
/// The rule, a finger at a time, as it lands, moves, and as keys go down:
/// - **Too wide for a fingertip** (`widest`): a palm, whenever it comes. It does nothing, ever, and is no finger beside another.
/// - **Landed within `after` of a key going down** (`afterOne` of a key by itself, so a click right after Return still counts): a
///   hand at the keys. It clicks, holds and scrolls nothing. If it goes `means` points it means it, and moves the pointer from
///   there; so somebody who types and reaches for the pointer loses nothing but the first few points of the way.
/// - **Lying there, hardly moved, as a key goes down**: a hand at rest, from then on nothing, however it lifts. A finger that has
///   moved is at work (the pointer moves while the other hand types) and goes on, and so does one that holds the button in a
///   drag.
/// - **Everything else** is a finger, as on every trackpad of Sill's: before a key has gone down, and again after a pause.
/// Only keys that type count (LaptopTyping.down): with ⌃, ⌥ or ⌘, for a shortcut, the trackpad is as ever, and so it is while a
/// key is held down longer (Space to move a drawing).
///
/// Pure (Foundation and CoreGraphics), checked in Tests/checks/typing-palms; TrackpadView.swift's surface asks it.
struct TypingPalms {
    /// How long after a key went down a finger that lands is a hand at the keys, once two came within `run` of each other
    /// (quick typing has a key every 0.1 to 0.3 s), and after a key by itself.
    static let after = 0.5
    static let afterOne = 0.25
    static let run = 1.0
    /// How far such a finger goes before it means it: more than a palm rolls, less than a stroke for the pointer.
    static let means: CGFloat = 14
    /// The widest a finger's contact is taken for (UITouch.majorRadius, in points). A guess until a Duo has said: a Debug build
    /// prints each touch's (`hands:` lines).
    static let widest: CGFloat = 42

    enum Verdict: Equatable {
        /// The trackpad's own, whatever it does.
        case finger
        /// A hand at the keys, until it has gone far enough.
        case waits
        /// It went far enough: it moves the pointer, and nothing else.
        case moves
        /// At rest: nothing until it lifts.
        case rests
    }

    private struct Touch { var landed: CGPoint; var at: CGPoint; var verdict: Verdict; var travelled = false }
    private var touches: [Int: Touch] = [:]
    /// The last key that went down, and whether another came within `run` before it.
    private var last: (at: Double, inRun: Bool)?

    init() {}

    /// What finger `id` is now; one never seen is the trackpad's own.
    func verdict(_ id: Int) -> Verdict { touches[id]?.verdict ?? .finger }

    /// Finger `id` landed.
    mutating func landed(_ id: Int, at point: CGPoint, radius: CGFloat, time: Double) -> Verdict {
        let typing = last.map { time >= $0.at && time - $0.at < ($0.inRun ? Self.after : Self.afterOne) } ?? false
        let verdict: Verdict = radius > Self.widest ? .rests : typing ? .waits : .finger
        touches[id] = Touch(landed: point, at: point, verdict: verdict)
        return verdict
    }

    /// Finger `id` is at `point` now, `radius` wide. `dragging`: the trackpad holds the button down for it. A palm often lands
    /// on its edge and settles: too wide before it has gone anywhere, it rests from now on.
    mutating func moved(_ id: Int, to point: CGPoint, radius: CGFloat, dragging: Bool) -> Verdict {
        guard var touch = touches[id] else { return .finger }
        touch.at = point
        if hypot(point.x - touch.landed.x, point.y - touch.landed.y) >= Self.means { touch.travelled = true }
        switch touch.verdict {
        case .finger: if radius > Self.widest, !touch.travelled, !dragging { touch.verdict = .rests }
        case .waits: touch.verdict = radius > Self.widest ? .rests : touch.travelled ? .moves : .waits
        case .moves, .rests: break
        }
        touches[id] = touch
        return touch.verdict
    }

    mutating func lifted(_ id: Int) { touches[id] = nil }

    /// What a key going down makes of the fingers on the trackpad.
    struct Rest: Equatable {
        /// These rest from now on: the trackpad forgets them.
        var rest: [Int] = []
        /// The one finger at work beside them: it goes on moving the pointer, and nothing else.
        var goesOn: Int?
    }

    /// A key that types went down at `time`. Nothing changes while the button is held in a drag, nor under two fingers at
    /// work, which scroll or pinch.
    mutating func key(at time: Double, dragging: Bool) -> Rest {
        last = (time, last.map { time - $0.at < Self.run } ?? false)
        let own = touches.filter { $0.value.verdict == .finger }
        let atWork = own.filter(\.value.travelled).keys.sorted()
        let still = own.filter { !$0.value.travelled }.keys.sorted()
        guard !dragging, !still.isEmpty, atWork.count < 2 else { return Rest() }
        for id in still { touches[id]?.verdict = .rests }
        if let id = atWork.first { touches[id]?.verdict = .moves }
        return Rest(rest: still, goesOn: atWork.first)
    }

    /// Where finger `id` is, as last told.
    func place(_ id: Int) -> CGPoint? { touches[id]?.at }
}
