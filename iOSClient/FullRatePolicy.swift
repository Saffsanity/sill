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

    private(set) var drawnAt = -Double.infinity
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

/// Whether SwiftUI goes on at the screen's rate while something of Sill's is animated, told at each of the screen's refreshes; and
/// when its clock is to be started again (FastClock). A point SwiftUI lost on its way moves no more and says nothing, and all the rest
/// of that move is at half the rate: Settings' openings on Noah's iPhone Duo, 2026-12-24. Started again it takes three frames.
struct ClockWatch {
    /// Of so many refreshes in a row this many had nothing new: half of them do where SwiftUI is at half the rate. The first two or
    /// three frames of any move are, until the clock is fast; and one lost now and then is no more than that.
    static let looks = 12, misses = 5
    /// Not again and again: where it does not help, something else holds SwiftUI back.
    static let most = 2

    private var last = -Double.infinity
    private var missed: [Bool] = []
    /// How often the clock was started again in this move.
    private(set) var again = 0

    init() {}

    /// At a refresh: whether something is animated, and when an animation last gave a place. True: start the clock again.
    mutating func refreshed(moves: Bool, drawn: Double) -> Bool {
        guard moves else { self = ClockWatch(); return false }
        defer { last = drawn }
        guard last.isFinite else { return false }
        missed.append(drawn == last)
        if missed.count > Self.looks { missed.removeFirst() }
        guard again < Self.most, missed.count == Self.looks, missed.filter({ $0 }).count >= Self.misses else { return false }
        missed = []
        again += 1
        return true
    }
}
