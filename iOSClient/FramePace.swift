import Foundation

/// How the picture's frames meet the screen (docs/frame-pace-plan.md; Noah, 2026-12-22: "I feel like this should be locked at
/// 120fps no?"): what Sill asks the screen for while anything moves, what a second's frames did between arriving and the
/// screen (`Counts`, `Second`), and why the Mac streams at fewer frames than the screen shows (`Reason`).
///
/// Pure: Foundation only, so Tests/checks/frame-pace compiles it on its own. FrameClock has the display link and feeds
/// the counts, StatsForNerds has the words.
enum FramePace {
    // MARK: What Sill asks the screen for

    /// What an iPhone's screen gives an app that asks for nothing: iOS goes past 60 Hz only for an app that says it may
    /// (Info.plist's CADisableMinimumFrameDurationOnPhone) and asks (a display link's or an animation's frame rate
    /// range); a video layer asks for nothing. (Apple, "Optimizing iPhone and iPad apps to support ProMotion displays".)
    /// The touches come at that rate too: on Noah's iPhone Duo 60 scrolls or moves a second at most, over an hour of
    /// streaming at 120 (his Mac's log, 2026-12-21 and 22).
    static let unasked = 60
    /// The least of the range Sill asks for, Apple's own for full-motion pictures (80 to 120, 120 preferred): where the
    /// screen cannot have 120 (heat), 80 is still better than a picture half as fast.
    static let least = 80
    /// The slower rates an iPhone's and an iPad's ProMotion screens both have (Apple's table, the same page: an iPhone also 80
    /// and 48, and some under 24). None has 75 or 90; asked for one it has not, iOS gives "the closest refresh rate possible".
    static let slower = [24, 30, 40, 60]
    /// How long after the picture last moved, or the person last did something, Sill goes on asking: at rest the screen
    /// rests.
    static let linger = 0.5
    /// The picture moves once this many frames come within `burstTime`: 20 a second and more. A caret that blinks, a clock
    /// or a line of text now and then does not, or a page someone only reads would hold the screen at 120 for good.
    static let burst = 4
    static let burstTime = 0.15

    /// A frame rate range, as a display link takes it.
    struct Ask: Equatable {
        var minimum: Int
        var maximum: Int
        var preferred: Int
    }

    /// What to ask the screen for while anything moves (docs/frame-pacing-plan.md, "The screen at the stream's rate"; Noah,
    /// 2026-12-23: "Let's not waste power unnecessarily"): the slowest rate it has that shows each frame of the stream for as
    /// many refreshes as the next, so 60 for a stream of 60 and 30 for one of 30; where it has none, its fastest: for 120;
    /// for 90, which 120 shows as three frames over every four refreshes (the third twice as long as the others) and 80 would
    /// show ten short a second; and for 75, which 80 would show with one frame in sixteen twice as long as the others. `hand`: the person touches or moves
    /// something, or did a moment ago (`Hand`): never less than 60, as the touches come once a refresh.
    ///
    /// `stream`: the rate the Mac says it runs, else the one this device asked for. Nil, nothing asked and iOS decides: nothing
    /// streams, or the screen has no more than 60.
    static func ask(stream: Int?, screen: Int, hand: Bool = false) -> Ask? {
        guard let stream, stream > 0, screen > unasked else { return nil }
        if let step = slower.first(where: { $0 % stream == 0 && screen % $0 == 0 && (!hand || $0 >= unasked) }) {
            return Ask(minimum: step, maximum: step, preferred: step)
        }
        return Ask(minimum: min(least, screen), maximum: screen, preferred: screen)
    }

    /// Whether the person's hand is at it, for `ask`: from the first touch, move or key until a second after the last. So a
    /// screen that rests at 30 goes to 60 once for a gesture, at its start, and back once, after its end, never during it.
    struct Hand {
        static let linger = 1.0
        private(set) var on = false
        private var last = -Double.infinity

        init() {}

        /// The person did something at `t`; whether that changed `on`.
        mutating func used(at t: Double) -> Bool {
            last = t
            defer { on = true }
            return !on
        }

        /// A refresh at `t`; whether that changed `on`.
        mutating func refreshed(at t: Double) -> Bool {
            guard on, t - last >= Self.linger else { return false }
            on = false
            return true
        }
    }

    /// How many steps a second a flicked scroll coasts in (ScrollMomentum), under `ask` (the hand's): the screen's rate while
    /// Sill asks for it, as each step is a picture of its own on the Mac, else 60.
    static func steps(_ ask: Ask?) -> Int { ask?.preferred ?? unasked }

    /// Whether anything moves: the picture (`burst`), or the person's hand, whose touches come at the screen's rate and
    /// whose next frame is on its way. Times as `Counts`'.
    struct Motion {
        private var frames: [Double] = []
        private var last: Double?

        init() {}

        /// A frame came at `t`.
        mutating func frame(at t: Double) {
            frames.append(t)
            if frames.count > FramePace.burst { frames.removeFirst() }
            if frames.count == FramePace.burst, t - frames[0] <= FramePace.burstTime { last = t }
        }

        /// The person touched, moved, scrolled or typed at `t`.
        mutating func input(at t: Double) { last = t }

        func moves(at now: Double) -> Bool {
            guard let last else { return false }
            return now - last < FramePace.linger
        }
    }

    // MARK: The person's hand, on its way to the Mac

    /// When a pointer move goes (StreamClient.sendLatest): at most 125 a second in the long run, as ever, but up to `early`
    /// before its turn, so a finger's moves that come 120 a second, some a little sooner than the last, each go the moment
    /// they come. Before 2026-12-22 one that came 7 ms after the last waited for a timer, and pushed the next one back too.
    struct MovePace {
        static let every = 0.008
        static let early = 0.004
        private var due = -Double.infinity

        init() {}

        /// How long a move that comes at `now` waits; 0: it goes at once.
        func wait(at now: Double) -> Double { max(0, due - Self.early - now) }

        /// A move went at `now` (its turn, or before a button that could not wait).
        mutating func went(at now: Double) { due = min(max(now, due), now + Self.early) + Self.every }
    }

    // MARK: One second's frames

    /// The typical (the median) and the worst of a second's samples, in milliseconds to a tenth.
    struct Spread: Equatable {
        var typical: Double
        var worst: Double

        init(typical: Double, worst: Double) { self.typical = typical; self.worst = worst }

        /// Nil for no samples: a second without a frame never reads as a fast one.
        init?(_ samples: [Double]) {
            guard !samples.isEmpty else { return nil }
            let sorted = samples.sorted(), mid = sorted.count / 2
            typical = Self.tenth(sorted.count % 2 == 1 ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2)
            worst = Self.tenth(sorted[sorted.count - 1])
        }

        static func tenth(_ ms: Double) -> Double { (ms * 10).rounded() / 10 }
    }

    /// What became of the frames that came in one second. What is not known is nil, never 0.
    struct Second: Equatable {
        /// Handed on to be decoded and shown: the frames that came, less those thrown away waiting for a keyframe or
        /// while Picture in Picture is paused.
        var handed = 0
        /// Sill's own renderer drew them (Picture Smoothing), which counts every step; else iOS's video layer, which
        /// decodes inside itself and says only what it showed.
        var own = false
        /// Decoded, and the time each took from arriving (own renderer only).
        var decoded: Int?
        var decode: Spread?
        /// On the screen, by the screen's own word (own renderer) or iOS's count; and those that never were.
        var shown: Int?
        var dropped: Int?
        /// From arriving to the screen, the wait for its refresh included (own renderer only).
        var toShown: Spread?
        /// Frames a newer one overtook: both came before the screen's next refresh, which shows the newer alone. Nil
        /// while the screen's refreshes are not counted.
        var overtaken: Int?
        /// How evenly the frames filled the screen's refreshes, and what the cushion held (FrameCushion.swift). Nil while the
        /// refreshes are not counted.
        var even: Even?
        /// Even Motion's lead (FramePace.Lead) in milliseconds to a tenth, in a second it gave frames their refreshes.
        var lead: Double?
        /// The screen's refreshes a second while the picture moved, as its clock ticked them.
        var screen: Int?
        /// The rate Sill asked the screen for (`FramePace.ask`), the last of this second; nil: it asked for nothing.
        var asked: Int?

        /// The second in one line, for the console (`-SillFrameLog 1`, the frame test): "118 to Sill's renderer, 118
        /// decoded in 2.1 ms (worst 4), 116 shown in 7.9 ms (worst 14.1), 2 dropped, 2 overtaken, screen 120 Hz (asked)".
        var line: String {
            func time(_ s: Spread?) -> String { s.map { " in \($0.typical) ms (worst \($0.worst))" } ?? "" }
            var parts = ["\(handed) to " + (own ? "Sill's renderer" : "iOS's layer")]
            if let decoded { parts.append("\(decoded) decoded" + time(decode)) }
            if let shown { parts.append("\(shown) shown" + time(toShown)) }
            if let dropped { parts.append("\(dropped) dropped") }
            if let overtaken { parts.append("\(overtaken) overtaken") }
            if let even {
                parts.append("\(even.repeats) repeated" + (even.macs > 0 ? " (\(even.macs) the Mac skipped)" : ""))
                if let longest = even.longest { parts.append("longest \(longest) ms") }
                if even.held > 0 { parts.append("\(even.held) held") }
            }
            if let lead { parts.append("Even Motion \(lead) ms") }
            parts.append(screen.map { "screen \($0) Hz" + (asked.map { " (asked for \($0))" } ?? "") } ?? "screen not counted")
            return parts.joined(separator: ", ")
        }
    }

    /// The running second, fed as each thing happens and closed once a second (`close`). Times are the media clock's
    /// (CACurrentMediaTime), in seconds.
    struct Counts {
        private var handed = 0
        private var own = false
        private var decodeMs: [Double] = []
        private var decoded = 0
        private var shownMs: [Double] = []
        private var shown = 0
        private var lost = 0
        /// Frames that came since the screen's last refresh, by their arrival.
        private var waiting: [Double] = []
        private var overtaken = 0
        private var intervals: [Double] = []
        private var asked: Int?
        /// The faster of two rates asked for in this second, when that changed; else 0.
        private var quicker = 0
        private var evenness = Evenness()
        /// The cushion gave the frames their refreshes: overtaken are those that shared one, not those that came for one.
        private var cushioned = false
        /// iOS's own running totals (frames, dropped) when last read, and what they grew by between the last two
        /// readings: how many a second it showed, and those it dropped.
        private var layerTotal: (frames: Int, dropped: Int, at: Double)?
        private var layerGrew: (shown: Int, dropped: Int)?

        init() {}

        /// A frame handed on at `t`: to Sill's renderer (`own`), else iOS's layer alone. `clocked`: the screen's clock
        /// runs, so the frame waits for a refresh to be counted against.
        mutating func came(at t: Double, own: Bool, clocked: Bool) {
            handed += 1
            self.own = own
            if clocked { waiting.append(t) } else { waiting.removeAll() }
        }

        /// The refresh a frame is for, or was on the screen at (Evenness); `cushioned`: the cushion gave it.
        mutating func placed(at refresh: Double, stamp: Double, interval: Double, period: Double? = nil, held: Bool, cushioned: Bool) {
            evenness.placed(at: refresh, stamp: stamp, interval: interval, period: period, held: held)
            self.cushioned = cushioned
        }

        /// Sill's renderer decoded the frame that arrived at `arrived`.
        mutating func decoded(arrived: Double, at t: Double) {
            decoded += 1
            decodeMs.append((t - arrived) * 1000)
        }

        /// Sill's renderer's frame that arrived at `arrived` was on the screen at `at`; 0 is Metal's word for never.
        mutating func presented(arrived: Double, at: Double) {
            guard at > 0 else { lost += 1; return }
            shown += 1
            shownMs.append((at - arrived) * 1000)
        }

        /// Decoded, and a newer frame took its place before it was drawn.
        mutating func replaced() { lost += 1 }

        /// The screen's clock ticked: a refresh began at `tick`, the next one `next`, the screen asked for `asked` a second
        /// or for nothing. Of the frames that came before it, those within one refresh of each other are one picture, the
        /// newest; the others were overtaken. A tick that came late (the clock's thread had no time) covers several
        /// refreshes, so the frames are laid out over them by when they came. A frame since `tick` waits for the next one.
        mutating func refreshed(at tick: Double, next: Double, asked: Int?) {
            let interval = next - tick
            guard interval > 0 else { return }
            intervals.append(interval)
            if let asked, let before = self.asked, asked != before { quicker = max(quicker, asked, before) }
            self.asked = asked
            let due = waiting.filter { $0 <= tick }
            guard !due.isEmpty else { return }
            waiting.removeAll { $0 <= tick }
            overtaken += due.count - FramePace.refreshes(due, before: tick, interval: interval)
        }

        /// iOS's running totals for its video layer, read at `t` (once a second, for the next second's `close`). A layer
        /// that counts again from 0 (flushed, made again) says nothing of the time before.
        mutating func layer(frames: Int, dropped: Int, at t: Double) {
            defer { layerTotal = (frames, dropped, t) }
            layerGrew = nil
            // Two readings a second apart; further, the picture stood still between them and their mean says nothing.
            guard let last = layerTotal, t > last.at, t - last.at < 1.5 else { return }
            let f = frames - last.frames, d = dropped - last.dropped
            guard f >= 0, d >= 0, d <= f else { return }
            layerGrew = (Int((Double(f - d) / (t - last.at)).rounded()), d)
        }

        /// iOS said nothing (before iOS 17.4, or no frame yet): the next reading starts afresh.
        mutating func layerSilent() { layerTotal = nil; layerGrew = nil }

        /// The second's end, `elapsed` seconds after the last: what it held, and the counts start again.
        mutating func close(elapsed: Double) -> Second {
            func perSecond(_ n: Int) -> Int { elapsed > 0 ? Int((Double(n) / elapsed).rounded()) : n }
            var s = Second()
            s.handed = perSecond(handed)
            s.own = own
            if own {
                s.decoded = perSecond(decoded)
                s.decode = Spread(decodeMs)
                s.shown = perSecond(shown)
                s.dropped = lost
                s.toShown = Spread(shownMs)
            } else if let layer = layerGrew {
                // Never more than the screen's refreshes: the two readings are a little more or less than a second apart.
                // In a second in which the screen changed its rate, the faster one's.
                s.shown = min(layer.shown, FramePace.rate(intervals).map { max($0, quicker) } ?? .max)
                s.dropped = layer.dropped
            }
            let even = evenness.close()
            if !intervals.isEmpty {
                s.even = even
                s.overtaken = overtaken + (cushioned ? even.unseen : 0)
                s.screen = FramePace.rate(intervals)
                s.asked = asked
            }
            // iOS's totals run on, and a frame that waits for its refresh is the next second's; with no refresh in the
            // whole second the clock stands still (Sill in the background), and nothing is kept for it.
            var next = Counts()
            next.layerTotal = layerTotal
            next.evenness = evenness
            if !intervals.isEmpty { next.waiting = waiting }
            self = next
            return s
        }
    }

    /// How many of the screen's refreshes the frames that came at `times` fall in, `interval` apart, counted back from
    /// the refresh at `tick`: the most of them the screen can have shown.
    static func refreshes(_ times: [Double], before tick: Double, interval: Double) -> Int {
        guard interval > 0 else { return min(1, times.count) }
        return Set(times.map { Int(((tick - $0) / interval).rounded(.down)) }).count
    }

    /// Refreshes a second, from the time between them: the typical one's (the screen changes its rate by itself).
    static func rate(_ intervals: [Double]) -> Int? {
        let sorted = intervals.filter { $0 > 0 }.sorted()
        guard !sorted.isEmpty else { return nil }
        return Int((1 / sorted[sorted.count / 2]).rounded())
    }

    // MARK: Why the Mac streams at fewer frames than this screen shows

    enum Reason: Equatable {
        /// The Mac's Frame Rate setting, which any device's Settings show and change.
        case setting
        /// This device's Low Power Mode, which holds its screen to 60: it asks for no more.
        case lowPower
        /// Away from home this device asks for 60, half the data.
        case away
        /// The Mac's software encoder, which stands in while the hardware one does not answer: 60 at most.
        case softwareEncoder
        /// None of those: what the Mac streams is not drawn faster than that (the display it is on).
        case display
    }

    /// Why the running stream (`stream`, the rate the Mac says) is slower than this device's screen (`screen`), as far as
    /// the device can tell; nil when it is not, or nothing streams. Of several caps the one a person can lift from here
    /// comes first: the Mac's Frame Rate (`limit`), then this device's own ask, then the Mac's encoder. Those three hold
    /// it to 60 exactly; any other rate is the display's. `heldBy`: the Mac's own word (MacStats.heldBy, from a Mac that
    /// says it), which knows better; none where it runs what its devices ask, or a later word: then as without it.
    static func reason(stream: Int?, screen: Int, limit: Int?, lowPower: Bool, away: Bool, softwareEncoder: Bool,
                       heldBy: String? = nil) -> Reason? {
        guard let stream, stream > 0, stream < screen else { return nil }
        switch heldBy {
        case "limit": return .setting
        case "display": return .display
        case "software": return .softwareEncoder
        default: break
        }
        if let limit, limit <= stream { return .setting }
        guard stream == unasked else { return .display }
        if lowPower { return .lowPower }
        if away { return .away }
        return softwareEncoder ? .softwareEncoder : .display
    }
}
