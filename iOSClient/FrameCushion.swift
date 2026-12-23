import Foundation

/// An even picture (docs/frame-pacing-plan.md; Noah, 2026-12-22: "very close to rock solid 120 … a little microstuttering"):
/// which of the screen's refreshes each frame is for, how evenly the frames filled them (`Evenness`), and the cushion of at
/// most one frame that evens them (`Cushion`), off unless asked for.
///
/// The Mac's display and this screen are two clocks of 120 a second, and a frame comes a few milliseconds sooner or later than
/// the last. So now and then one comes just after a refresh, which repeats the frame before, and the next right behind it, and
/// one of the two is never shown. A frame the Mac never made leaves a refresh with nothing too, and nothing here can fill it:
/// `Evenness` tells the two apart by the Mac's stamps.
///
/// Pure: Foundation only, compiled with FramePace by Tests/checks/frame-pace. FrameClock feeds both.
extension FramePace {
    /// The screen's refreshes: one at `tick`, and one every `interval` before and after it. Media clock, seconds.
    struct Grid: Equatable {
        var tick: Double
        var interval: Double

        /// The first refresh at `t` or after it (to a microsecond).
        func refresh(from t: Double) -> Double { tick + ((t - tick - 1e-6) / interval).rounded(.up) * interval }
    }

    /// From a frame's arriving to the last moment the screen can still take it for a refresh: the decoding, and what iOS needs
    /// ahead of a refresh to put a picture on it. iOS's layer decodes inside itself and says neither, so this is taken, not
    /// measured. Too short and frames miss the refresh they were given, and two meet on the next as without a cushion; too
    /// long and they wait for nothing. On Noah's iPhone Duo, 2026-12-22, 4 ms looks too short (docs/frame-pacing-plan.md, "The
    /// first run on the Duo"): `-SillEvenLead` and the frame test's `lead` words try others.
    static let ready = 0.004

    // MARK: How evenly the frames filled the refreshes

    /// One second of it.
    struct Even: Equatable {
        /// Refreshes that showed the frame before again while the Mac's frames came at the screen's rate; and those of them
        /// for which the Mac had made no frame (it skipped a refresh of its own), which no device can fill.
        var repeats = 0
        var macs = 0
        /// Frames never shown: another came for the same refresh.
        var unseen = 0
        /// The longest a frame stayed on the screen while the picture ran, in milliseconds to a tenth; nil when it never ran.
        var longest: Double?
        /// Frames the cushion held one refresh.
        var held = 0
    }

    /// Fed each frame with the refresh it is for (`placed`) and when the Mac stamped it (the header's time, the frame leaving
    /// its encoder; only the time between two stamps counts, so the clocks need not agree).
    struct Evenness {
        /// The Mac's last times between frames that say at what rate the picture runs: that many, the typical one of them.
        static let run = 8
        /// The Mac made nothing for this long: the picture stood still, and what the screen showed meanwhile is no repeat.
        static let still = 0.25

        private(set) var second = Even()
        private var last: (refresh: Double, stamp: Double)?
        private var made: [Double] = []

        init() {}

        mutating func placed(at refresh: Double, stamp: Double, interval: Double, held: Bool = false) {
            guard interval > 0, refresh.isFinite, stamp.isFinite else { return }
            if held { second.held += 1 }
            guard let before = last else { last = (refresh, stamp); return }
            let apart = stamp - before.stamp
            // Stood still, another session's clock, or a Mac whose clock was set: nothing to say of the time between.
            guard apart >= 0, apart <= Self.still else { last = (refresh, stamp); made = []; return }
            let runs = atScreensRate(interval)
            made.append(apart)
            if made.count > Self.run { made.removeFirst() }
            let steps = Int(((refresh - before.refresh) / interval).rounded())
            last = (max(refresh, before.refresh), stamp)
            guard steps > 0 else { second.unseen += 1; return }
            guard runs else { return }
            second.repeats += steps - 1
            second.macs += min(steps - 1, max(0, Int((apart / interval).rounded()) - 1))
            second.longest = max(second.longest ?? 0, Spread.tenth(Double(steps) * interval * 1000))
        }

        /// The frames before this one came from the Mac at the screen's rate: a film of 30 or 60 repeats refreshes by nature.
        private func atScreensRate(_ interval: Double) -> Bool {
            made.count == Self.run && made.sorted()[Self.run / 2] < interval * 1.5
        }

        /// The second's end: what it held. The last frame stays, for the next one's distance to it.
        mutating func close() -> Even {
            defer { second = Even() }
            return second
        }
    }

    // MARK: The cushion

    /// Gives each frame a refresh of its own, in order: the first it can be ready for, or the one after it where the frame
    /// before has that one. Never later than that, so it adds one refresh at most (8.3 ms at 120 Hz) and holds one frame at
    /// most. It starts empty and nothing is held until two frames come for one refresh; from then on a frame that comes late
    /// finds its refresh covered by the held one. A refresh nothing came for empties it, so a still picture, a stall or a
    /// slower stream is never held.
    struct Cushion {
        /// So many frames held one after another without one coming late enough to need it (two seconds at 120): the cushion
        /// is let go for one frame never shown, and the picture is a refresh sooner again.
        static let needless = 240

        struct Turn: Equatable {
            /// The refresh the frame is for.
            var refresh: Double
            /// When to show it: halfway between that refresh and the one before, so that a clock a little off still takes
            /// the right one; each later than the last. Nil: at once, as without a cushion.
            var at: Double?
            /// It waits one refresh longer than it would have.
            var held = false
        }

        private var last: Double?
        private var lastAt = -Double.infinity
        private var inRow = 0

        init() {}

        /// `lead`: how long the frame takes to be ready for the screen (`FramePace.ready`).
        mutating func turn(arrived: Double, grid: Grid, lead: Double = FramePace.ready) -> Turn {
            let half = grid.interval / 2
            let own = grid.refresh(from: arrived + lead)
            var refresh = own, held = false
            if let last, last > own - half {        // the frame before has this refresh, or the next
                inRow += 1
                if inRow > Self.needless, last < own + half { inRow = 0 } else { refresh = own + grid.interval; held = true }
            } else {
                inRow = 0
            }
            // The frames stopped coming evenly: this one goes at once, and nothing waits before it.
            let even = last.map { own - $0 < grid.interval * 1.5 } ?? false
            last = refresh
            guard even else { lastAt = arrived; return Turn(refresh: refresh, at: nil) }
            lastAt = max(refresh - half, lastAt + 1e-5)
            return Turn(refresh: refresh, at: lastAt, held: held)
        }
    }
}
