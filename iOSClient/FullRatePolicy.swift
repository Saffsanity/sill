/// When the screen is asked for its full rate, 120 Hz where it has that, for what Sill itself moves (Noah, 2026-12-23: "Every
/// animation should support up to 120Hz yes"; docs/full-rate-plan.md): while something of Sill's moves or a finger is down, and
/// half a second after; then for nothing, so a still screen rests. Beside the stream's own ask (FramePace.ask), which this
/// neither reads nor changes: of the two the screen takes the faster.
///
/// Pure: Tests/checks/full-rate plays it. Times are the media clock's, in seconds; they may come a little out of order (an
/// animation is drawn on SwiftUI's thread, a finger on main).
struct FullRatePolicy {
    /// After the last move or touch: a switch still turning, two steps of a flick, one move begun as another ends.
    static let linger = 0.5
    /// An animation nobody drew for this long is over: SwiftUI asks for its place at every frame until it stands still.
    static let still = 0.1

    private var drawnAt = -Double.infinity
    private var usedAt = -Double.infinity
    /// Fingers (and Pencils) on the screen now.
    private(set) var fingers = 0

    init() {}

    /// An animation of Sill's began, or gave SwiftUI its place for a frame.
    mutating func drawn(at now: Double) { drawnAt = max(drawnAt, now) }
    /// Something moved that SwiftUI does not animate: rows scrolled, the pointer placed.
    mutating func moved(at now: Double) { usedAt = max(usedAt, now) }
    /// Fingers came down (`by` above 0), moved (0) or left.
    mutating func touched(by change: Int, at now: Double) {
        fingers = max(0, fingers + change)
        usedAt = max(usedAt, now)
    }

    /// SwiftUI is told to draw at each refresh.
    func draws(at now: Double) -> Bool { now - drawnAt < Self.still }
    /// The screen is asked for its full rate.
    func asks(at now: Double) -> Bool { fingers > 0 || now - max(drawnAt, usedAt) < Self.linger }
}
