import Foundation

/// Which of the frames of Sill's own display a stream slower than it takes, so that they are evenly apart: the Frame Rate limit
/// (or a device that asks for less than the display shows) kept by the display's own refreshes, never by a clock beside them.
///
/// Noah, 2026-12-22: "Knowing how hard proper frame capping is, make sure that this results in rock solid frametimes,
/// framerates and consistency with lowest latency reasonable!" The Virtual Desktop refreshes as fast as its devices' screens whatever
/// the limit (VirtualDesktopSize.rate), the capture is asked for every refresh (StreamRate.captureInterval), and of those this takes one
/// in `every` (StreamRate.every: 2 for 60 on 120 Hz, 4 for 30).
///
/// The rule, for a frame shown at `pts` (its presentation time, the display's):
/// - Taken when `every` refreshes have passed since the last one taken, or more. Counted from that frame, not from a grid
///   begun long ago or from when frames arrive, so nothing drifts or beats: in motion every frame taken is `every`
///   refreshes after the one before. After a still stretch the first change is taken at once, waiting for no slot.
/// - Sooner than that, it is held, the newest one only. A newer frame takes its place, and the one that comes when the slot
///   does is taken instead: in motion a held frame never goes out.
/// - Nothing newer by half a refresh past the slot: the held one goes out then. A capture sends a frame only when something
///   changed, so without this the last change of a movement (the letter typed a refresh after another, the place a window
///   came to rest) would never reach the device. It counts as the slot's frame, so the next one is `every` refreshes on.
///
/// - Held frames that go out for two slots in a row, `every` refreshes apart, from an app that draws no refresh between: it
///   draws at the stream's own rate (or half the display's), on the refreshes beside the slots, as after one it was late
///   with. Each would wait for its slot from then on (12.5 ms at 60 on 120 Hz). So the slots move to its frames (`last` is
///   then the held frame's own time): the next goes out as it comes. Once a second at most, for each adds a frame.
///   (A run of 2026-12-23, a capture giving 60 a second under a limit of 30: 776 of 870 frames held.)
///
/// Times are seconds, `pts` and the waits on clocks of the same speed (both are the host's). Pure (Foundation only), checked
/// with its mutants by Tests/checks/even-cap. `CappedFrames` runs it, for the real capture and the test host's alike.
struct EvenCap: Equatable {
    /// How many refreshes sooner than `every` still counts as that many: display times a little early or late (under a sixth of
    /// a refresh each, 1.4 ms at 120 Hz) change nothing, and a display that refreshes off its grid (ProMotion, half way
    /// between two) is not taken for one that keeps it.
    static let early = 1.0 / 3
    /// How long past its slot a held frame waits for the slot's own, in refreshes: half of one.
    static let grace = 0.5

    /// One refresh in this many is taken; 1 takes every frame.
    let every: Int
    /// One refresh's time.
    let refresh: Double
    /// When the last frame taken was shown; for a held one that went out, its slot. Nil before the first.
    private(set) var last: Double?
    /// The frame that came last, and the one waiting for its slot, by their own times.
    private var newest: Double?, waiting: Double?
    /// The last held frame that filled a slot, by its own time; nil once a refresh was drawn beside the one before it since.
    /// And when the slots were last moved.
    private var filled: Double?, moved: Double?

    enum Step: Equatable {
        /// To the encoder now. `gap`: since the last one taken; nil for the first.
        case take(gap: Double?)
        /// Kept, in place of any kept before; it goes out (`heldGoes`) when this long passes with no newer frame.
        case hold(wait: Double)
    }

    /// For a stream at `rate` on a display at `displayHz` (nil: none known). Where the rate does not divide the display's
    /// (StreamRate.every nil), and on a faster display that is not Sill's own (`sills` false), every frame the capture gives is
    /// taken: its own interval keeps the rate, as before.
    init(rate: Int, displayHz: Double?, sills: Bool) {
        every = StreamRate.every(rate: rate, displayHz: displayHz, sills: sills) ?? 1
        refresh = 1 / (StreamRate.usable(displayHz) ?? Double(max(1, rate)))
    }

    /// A frame shown at `pts` arrived.
    mutating func came(_ pts: Double) -> Step {
        if let newest, (pts - newest) / refresh < 1.5 { filled = nil }       // drawn on every refresh, or two in a row: no such app
        newest = pts
        guard let last else { self.last = pts; return .take(gap: nil) }
        let passed = (pts - last) / refresh
        // Far behind the last one: another clock (never seen); taken, rather than held for as long as the two differ.
        guard every > 1, passed < Double(every) - Self.early, passed > -Double(every) - 1 else {
            self.last = pts
            waiting = nil
            return .take(gap: pts - last)
        }
        waiting = pts
        return .hold(wait: (Double(every) - max(0, passed) + Self.grace) * refresh)      // under 0: older than a slot already filled
    }

    /// The held frame's wait passed with no newer frame: it goes out as its slot's. The time since the last one taken.
    mutating func heldGoes() -> Double {
        let gap = Double(every) * refresh, slot = (last ?? 0) + gap
        last = slot
        guard let shown = waiting else { return gap }
        waiting = nil
        if let before = filled, abs((shown - before) / refresh - Double(every)) < Self.early, slot - (moved ?? -.infinity) >= 1 {
            last = shown; moved = slot; filled = nil
        } else {
            filled = shown
        }
        return gap
    }
}
