import Foundation

/// An even picture (docs/frame-pacing-plan.md; Noah, 2026-12-22: "very close to rock solid 120 … a little microstuttering"):
/// which of the screen's refreshes each frame is for, how evenly the frames filled them (`Evenness`), the cushion of at most
/// one frame that evens them (`Cushion`), how long before its refresh a frame must have come (`Lead`), and the switch
/// (`EvenMotion`, on by default).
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

    /// How long before its refresh a frame's time is set: half a refresh, so that a clock a little off still takes the right one,
    /// but half a refresh of 120 Hz at most. On a screen asked for 60 or 30 that is as safe, a frame need not come sooner than at
    /// 120, and should the screen itself run faster than it was asked to, no refresh lies between the two.
    static func slot(_ interval: Double) -> Double { min(interval, 1.0 / 120) / 2 }

    /// From a frame's arriving to its being decoded, where nobody measured it (`Lead.decode`): what the counts take when Even
    /// Motion is off and Stats for Nerds asks. The cushion never goes by it.
    static let ready = 0.004

    // MARK: How evenly the frames filled the refreshes

    /// One second of it.
    struct Even: Equatable {
        /// Refreshes that showed the frame before again, beyond those each frame of this stream has (one at the screen's own
        /// rate, two for 60 on 120, up to two for 75 on 120, or 80 on an iPad: `Evenness.share`), while the Mac's frames came at the stream's rate; and those of them for which the Mac had
        /// made no frame (it skipped a refresh of its own), which no device can fill.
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

        /// `period`: the time between two frames of the stream (nil: the screen's own rate).
        mutating func placed(at refresh: Double, stamp: Double, interval: Double, period: Double? = nil, held: Bool = false) {
            guard interval > 0, refresh.isFinite, stamp.isFinite else { return }
            if held { second.held += 1 }
            guard let before = last else { last = (refresh, stamp); return }
            let apart = stamp - before.stamp
            // Stood still, another session's clock, or a Mac whose clock was set: nothing to say of the time between.
            guard apart >= 0, apart <= Self.still else { last = (refresh, stamp); made = []; return }
            let period = max(interval, period ?? interval), each = Self.share(period / interval)
            let runs = atStreamsRate(period)
            made.append(apart)
            if made.count > Self.run { made.removeFirst() }
            let steps = Int(((refresh - before.refresh) / interval).rounded())
            last = (max(refresh, before.refresh), stamp)
            guard steps > 0 else { second.unseen += 1; return }
            guard runs else { return }
            second.repeats += max(0, steps - each)
            second.macs += min(max(0, steps - each), max(0, Int((apart / interval).rounded()) - each))
            second.longest = max(second.longest ?? 0, Spread.tenth(Double(steps) * interval * 1000))
        }

        /// The most refreshes a frame has by the two rates alone, `apart` refreshes from one frame of the stream to the next.
        /// Where that is no whole number some frames have one more than others. As a rhythm (90 on 120: one, one and two in
        /// turn) the two are a frame's share and no repeat; a rare one (75 on 80: every fifteenth frame) is a hitch and counts.
        static func share(_ apart: Double) -> Int { Int((apart + 0.2).rounded()) }

        /// The frames before this one came from the Mac at the stream's rate: a film of 30 in it repeats refreshes by nature.
        private func atStreamsRate(_ period: Double) -> Bool {
            made.count == Self.run && made.sorted()[Self.run / 2] < period * 1.5
        }

        /// The second's end: what it held. The last frame stays, for the next one's distance to it.
        mutating func close() -> Even {
            defer { second = Even() }
            return second
        }
    }

    // MARK: The cushion

    /// Gives each frame a refresh of its own, in order: the first it can be ready for (`Lead`), or the one after it where the
    /// frame before has that one. Never later than that, so it holds a frame one refresh at most (8.3 ms at 120 Hz), and one
    /// frame at most. For a stream slower than the screen (`period`: 60, 75 and 90 on 120) each is as many refreshes after the
    /// last as the stream's frames are apart, the parts of a refresh kept for the next; it too is held one refresh at most. It starts empty and nothing is held until two frames come for one refresh; from then on a frame that
    /// comes late finds its refresh covered by the held one. A refresh nothing came for empties it, so a still picture, a stall
    /// or a slower stream is never held. While the picture moves it is never let go otherwise: that would cost a frame never
    /// shown, to save a delay that Noah does not mind ("Delay doesn't bother me right now", 2026-12-22).
    struct Cushion {
        struct Turn: Equatable {
            /// The refresh the frame is for.
            var refresh: Double
            /// When to show it: a little before that refresh (`FramePace.slot`), so that a clock a little off still takes
            /// the right one; for one that goes at once, when it arrived. Each later than the last.
            var at: Double
            /// The frames had stopped coming evenly: it goes as soon as it can, as without a cushion.
            var once = false
            /// It waits longer than it would have.
            var held = false
        }

        private var last: Double?
        /// Where the last frame belongs by the stream's rate: its refresh, or on a screen whose refreshes the rate does not fit a
        /// time near it.
        private var place = 0.0
        private var lastAt = -Double.infinity

        init() {}

        /// `lead`: how long before its refresh the frame must have come (`Lead`); `period`: the time between two frames of the
        /// stream (nil: the screen's own rate).
        mutating func turn(arrived: Double, grid: Grid, lead: Double, period: Double? = nil) -> Turn {
            let half = grid.interval / 2
            let own = grid.refresh(from: arrived + lead)
            // The refreshes from one frame to the next: whole ones, or for a rate that does not fit, not.
            let apart = max(1, (period ?? grid.interval) / grid.interval)
            let whole = abs(apart - apart.rounded()) < 0.02
            let step = (whole ? apart.rounded() : apart) * grid.interval
            // The frames stopped coming evenly: this one goes at once, and nothing waits before it.
            let even = last.map { own - $0 < step + half } ?? false
            var refresh = own
            if even {
                let wanted = place + step
                // The nearest, of two as near the later: when the screen goes from 120 to 60 the one before may have been for a
                // refresh there no longer is, and shows at the next, which must not be this one's too.
                let next = grid.refresh(from: wanted - 0.4 * grid.interval)
                refresh = max(own, min(next, own + grid.interval))
                place = whole || refresh != next ? refresh : wanted
            } else {
                place = own
            }
            last = refresh
            lastAt = max(even ? refresh - FramePace.slot(grid.interval) : arrived, lastAt + 1e-5)
            return Turn(refresh: refresh, at: lastAt, once: !even, held: refresh > own + half)
        }
    }

    // MARK: How long before its refresh

    /// How long before a refresh a frame must have come to be given it: this device's own time to decode a frame of this
    /// stream and half a refresh more, up to the next half refresh. A frame's time is half a refresh before its refresh
    /// (`Cushion.Turn.at`), so by then it is decoded; the rounding is room for one that takes a little longer. Half a refresh of
    /// 120 Hz (`slot`), whatever the screen is asked for: so the lead is the same at 120, 75, 60 and 30.
    ///
    /// From Noah's iPhone Duo, 2026-12-22, 2804×1700 at 120 (docs/frame-pacing-plan.md, "The frame test on the Duo"): decoding
    /// took 11.3 to 11.5 ms; of 482 frames a lead of 12 ms lost 7, one of 16 none. This gives 16.7 there.
    ///
    /// The time is measured (`measured`): with Picture Smoothing from every second's frames, with iOS's layer, which says
    /// nothing of its decoding, by a decoder of Sill's own over the first frames after a keyframe (DecodeTimer). Between two
    /// of those iOS's count of the frames it never showed stands in (`second`).
    struct Lead: Equatable {
        /// Half refreshes: before anything is measured (two refreshes, what that Duo needs), and never more than (three).
        static let unmeasured = 4
        static let most = 6
        /// A shorter time counts only this much under the one in use, so many readings running: a lead that goes back and forth
        /// costs a refresh each time. A longer one counts at once.
        static let room = 0.001
        static let calm = 3
        /// So many frames lost in `window` seconds that had a refresh of their own: half a refresh more, `raises` times at most.
        /// Of that Duo's 4 s, a lead of 12 ms lost 7, of 16 none.
        static let short = 6
        static let window = 4
        static let raises = 2
        /// One such half refresh is let go again once so many frames running, each given a refresh of its own, have lost none: 30
        /// seconds of motion at 120. What lost the frames may have been one bad spell, and until 2026-12-30 its delay stayed for as
        /// long as the size and the warmth did. Where `needs` frames are lost in `window` seconds before so many more have come, it
        /// was needed: it is back, and is not let go again before twice as many, then four times.
        static let calmFrames = 3600
        static let needs = 3

        /// The typical time from a frame's arriving to its being decoded, in seconds; nil: not measured.
        private(set) var decode: Double?
        private var quicker: [Double] = []
        private var extra = 0
        private var lost = 0
        private var seconds = 0
        private var sharedBefore = 0
        /// Frames running that lost none, how many it takes, and whether half a refresh was let go that many have not yet proved.
        private var good = 0
        private var needed = Self.calmFrames
        private var tried = false

        init() {}

        /// In seconds, for a screen that refreshes every `interval`.
        func value(interval: Double) -> Double {
            let half = FramePace.slot(interval)
            let steps = decode.map { Int(min(Double(Self.most), ($0 / half - 1e-6).rounded(.up))) + 1 } ?? Self.unmeasured
            return Double(min(Self.most, steps + extra)) * half
        }

        /// Decoding took `time` (a second's typical, or DecodeTimer's).
        mutating func measured(_ time: Double) {
            guard time > 0, time.isFinite else { return }
            guard let now = decode, time < now else { decode = time; quicker = []; return }
            guard time < now - Self.room else { quicker = []; return }
            quicker.append(time)
            if quicker.count == Self.calm { decode = quicker.max(); quicker = [] }
        }

        /// The end of a second in which the cushion gave the frames their refreshes: iOS never showed `lost` of them, and `shared`
        /// had no refresh of their own (a burst after a stall). iOS's count comes a second late, so the second before's count too.
        /// `paced`: the frames it held to a refresh; one that went at once says nothing of the lead.
        mutating func second(lost n: Int, shared: Int, paced: Int) {
            let own = max(0, n - shared - sharedBefore)
            lost += own
            sharedBefore = shared
            seconds += 1
            good = own > 0 ? 0 : good + paced
            if good >= needed {
                if tried { needed = Self.calmFrames }
                tried = extra > 0
                extra = max(0, extra - 1)
                good = 0
            }
            if lost >= (tried ? Self.needs : Self.short) {
                extra = min(Self.raises, extra + 1)
                if tried { needed *= 2 }
                tried = false
            } else if seconds < Self.window { return }
            lost = 0
            seconds = 0
        }

        /// Another size, or the device is warmer or cooler: what was lost so far says nothing more.
        mutating func afresh(sameSize: Bool) { self = sameSize ? Self(decode) : Self() }
        private init(_ decode: Double?) { self.decode = decode }

        /// What DecodeTimer's readings come to: the quicker quarter's slowest, without the first few (a decoder starting). It
        /// decodes beside iOS's own decoder, which can only make a frame take longer.
        static let starting = 4
        static func typical(_ times: [Double]) -> Double? {
            let sorted = times.dropFirst(starting).sorted()
            return sorted.isEmpty ? nil : sorted[sorted.count / 4]
        }
    }
}

/// Even Motion's switch (Settings, Picture and Display, under Picture Smoothing): this device's own, never sent, on unless
/// turned off. Noah, 2026-12-22: "Build it as a switch that is on by default", the words his
/// (2026-12-23: they name no rate, as it works at 60 and 30 too).
enum EvenMotion {
    static let key = "Sill.evenMotion"
    static let defaultOn = true
    static let title = String(localized: "Even Motion")
    static let footnote = String(localized: "Better paced frametimes. Slightly more delay. Avoids stutter. Recommended on.")
    /// The same for VoiceOver, "frame times" as two words.
    static let footnoteSpoken = String(localized: "Better paced frame times. Slightly more delay. Avoids stutter. Recommended on.")

    /// Where it does something: a screen faster than 60 Hz (FramePace.ask: at 60 or less nothing is asked and nothing held).
    static func offered(screen: Int) -> Bool { screen > FramePace.unasked }

    static func stored(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: key) == nil ? defaultOn : defaults.bool(forKey: key)
    }
}
