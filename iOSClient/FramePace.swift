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
    /// The least of the range Sill asks for at the full rate, Apple's own for full-motion pictures (80 to 120, 120 preferred):
    /// where the screen cannot have 120 (heat), 80 is still better than a picture half as fast.
    static let least = 80
    /// The rates a ProMotion screen runs at (Apple's table, the same page, read again 2026-12-27). There is no 90 and no 75;
    /// asked for one it has not, iOS gives "the closest refresh rate possible". The table goes by family ("iPhone 17 and later") and
    /// does not name the iPhone Duo.
    static let phoneSteps = [10, 12, 15, 16, 20, 24, 30, 40, 48, 60, 80, 120]
    static let padSteps = [24, 30, 40, 60, 120]
    /// Those of an iPhone's screen or an iPad's. Of any other than ProMotion's 120 (an iPad's external display of 75 or 100) only what
    /// divides it.
    static func steps(screen: Int, phone: Bool) -> [Int] {
        (phone ? phoneSteps : padSteps).filter { $0 <= screen && (screen == 120 || screen % $0 == 0) }
    }
    /// The slowest Sill holds a screen at for a picture that moves, a film's 24. Below it Sill asks for nothing (`Follow`).
    static let slowest = 24
    /// How long after the last frame the screen is let go: at rest it rests.
    static let linger = 0.5
    /// The picture moves once this many frames come within `burstTime`: 20 a second and more. A caret that blinks, a clock
    /// or a line of text now and then does not, or a page someone only reads would hold the screen at its full rate for good.
    static let burst = 4
    static let burstTime = 0.15

    /// A frame rate range, as a display link takes it.
    struct Ask: Equatable {
        var minimum: Int
        var maximum: Int
        var preferred: Int

        static func only(_ step: Int) -> Ask { Ask(minimum: step, maximum: step, preferred: step) }
    }

    /// The screen's full rate: while a person touches anything (Noah, 2026-12-27: "Ramp the app up to a higher refresh rate (120Hz)
    /// for user interactions always!") and while anything of Sill's own moves (FullRate). Nil on a screen of 60 or less.
    static func full(screen: Int) -> Ask? {
        screen > unasked ? Ask(minimum: min(least, screen), maximum: screen, preferred: screen) : nil
    }

    /// What to ask the screen for while the picture moves at the stream's rate (docs/frame-pacing-plan.md, "The screen at the
    /// stream's rate"; Noah, 2026-12-23: "Let's not waste power unnecessarily"; 2026-12-27: "match the refresh rate to the fps"): the
    /// slowest rate it has that shows each frame of the stream for as many refreshes as the next, so 80 for a stream of 80 on an
    /// iPhone, 60 for one of 60 and 30 for one of 30. Where it has none, its fastest: for 120; for 75 and 90; and for 80 on an iPad,
    /// whose screen has no 80 (one and two refreshes in turn there).
    ///
    /// `stream`: the rate the Mac says it runs, else the one this device asked for. Nil, nothing asked and iOS decides: nothing
    /// streams, or the screen has no more than 60.
    static func ask(stream: Int?, screen: Int, phone: Bool) -> Ask? {
        guard let stream, stream > 0, let full = full(screen: screen) else { return nil }
        let step = steps(screen: screen, phone: phone).first { $0 >= slowest && $0 < screen && $0 % stream == 0 }
        return step.map(Ask.only) ?? full
    }

    /// How many steps a second a flicked scroll coasts in (ScrollMomentum), the screen at its full rate meanwhile as the coast is the
    /// hand's: 60 for a stream of 60 or 30, since each step is a picture of its own on the Mac and more would be thrown away there;
    /// the screen's fastest for one that 60 does not fit; and 60 with nothing asked.
    static func coast(stream: Int?, screen: Int, phone: Bool) -> Int {
        guard let ask = ask(stream: stream, screen: screen, phone: phone) else { return unasked }
        return unasked % ask.preferred == 0 ? unasked : screen
    }

    /// The screen after the pictures that really arrive, not only the stream's rate. Noah, 2026-12-27: "Can we ideally constantly
    /// ramp refresh rate up and down? For example, watching a 30fps video it should lower to 30hz same with 60 etc.", and "drop the
    /// refresh to 10Hz when the phone is showing 1-10fps right? Save battery".
    ///
    /// **Up at once.** Any touch, key or move of the pointer: the full rate, whatever the picture's, until `handLinger` after the last.
    /// Frames that come faster than the step the screen is at: the stream's rate (`ask`), from the frame that shows it (`risen`).
    ///
    /// **Down after a whole second** (`hold`) in which a lower step would have done throughout. A film: the step that is its rate, 24,
    /// 30, 40, 48, 60 or 80 where the screen has it (`steady`). A rate that is no step (25, 50) or that wanders stays at the
    /// stream's: on the next step up every fifth picture would stand twice as long. So never a step below what arrives.
    ///
    /// **Rest.** No frame for `linger`, or so few that nothing moves (`few` in a second, a second long): Sill asks for nothing and its
    /// display link stops, and iOS takes the screen down by itself, to 10 on an iPhone. Sill does not ask for the 10: a new range counts
    /// from a link's next tick on (Apple), which at 10 is up to 100 ms away, a touch or a first frame that late; at 24, the slowest it
    /// asks for, it is 42 at the most. And a link at rest is ten wake-ups a second for nothing. Only while Stats for Nerds shows is the
    /// link kept (`watched`), to count what the screen does, and then as a range that lets iOS go faster at any time.
    ///
    /// **No flapping.** Up counts frames, down takes a second. A page whose few frames come in clumps (a spinner) looks like motion at its
    /// first clump; after that has proved wrong once, it takes nine frames in a row (`surely`) until the picture stood still for a second.
    ///
    /// Times are the media clock's, in seconds.
    struct Follow {
        static let hold = 1.0
        /// The person's hand counts for this long after the last touch, move or key: between two strokes the rate stays.
        static let handLinger = 1.0
        static let few = 20
        static let surely = 9, surelyTime = 0.3
        /// How far back frames are kept, and how often a tick looks at them.
        static let window = 2.0
        static let every = 0.05

        /// The stream's own ask; nil: a screen that is asked for nothing, whose clock only counts.
        private(set) var top: Ask?
        private var full: Ask?
        private var steps: [Int] = []
        /// The step the picture has now; nil: at rest. `top`'s preferred rate is the stream's own.
        private(set) var step: Int?
        private(set) var hand = false
        private var handAt = -Double.infinity
        private var times: [Double] = []
        /// Since when another step would do, and the fastest of those since; 0: rest.
        private var other: (since: Double, step: Int)?
        private var clumps = false
        private var looked = -Double.infinity

        init() {}

        /// The stream's rate at its own ask, for a clock with nothing to ask for too.
        private var most: Int { top?.preferred ?? FramePace.unasked }

        /// Another stream or screen. `follows` false: the stream's ask alone (the frame test).
        mutating func runs(top: Ask?, screen: Int, phone: Bool, follows: Bool = true) {
            self.top = top
            full = top == nil ? nil : FramePace.full(screen: screen)
            steps = top == nil || !follows ? [] : FramePace.steps(screen: screen, phone: phone)
            if step != nil { step = most }
            other = nil
        }

        /// The person did something at `t`; whether that changed what is asked.
        mutating func used(at t: Double) -> Bool {
            handAt = max(handAt, t)
            defer { hand = true }
            return !hand
        }

        /// A frame came at `t`; whether the ask goes up for it.
        mutating func frame(at t: Double) -> Bool {
            if let last = times.last, t - last >= 1 { clumps = false }
            times.append(t)
            times.removeAll { $0 < t - Self.window }
            guard step != most, risen() else { return false }
            step = most
            other = nil
            return true
        }

        /// The time the last `n` frames took.
        private func span(_ n: Int) -> Double { times.count >= n ? times[times.count - 1] - times[times.count - n] : .infinity }

        private func risen() -> Bool {
            guard let step else {
                return clumps ? span(Self.surely) <= Self.surelyTime : span(FramePace.burst) <= FramePace.burstTime
            }
            // The last eight times between frames together a seventh too short: at the second of 80 a second after a film of 24 or 30, at the
            // fifth after one of 60. (25 after 24 is found by `steady`.)
            return span(9) < 8 / Double(step) * 0.85
        }

        /// A refresh at `now`; whether what is asked changed.
        mutating func refreshed(at now: Double) -> Bool {
            let before = (hand, step)
            if hand, now - handAt >= Self.handLinger { hand = false }
            if let step {
                if now - (times.last ?? -.infinity) >= FramePace.linger {
                    self.step = nil
                    other = nil
                } else if now - looked >= Self.every || now < looked {
                    looked = now
                    let does = steady(at: now)
                    if does == step {
                        other = nil
                    } else {
                        let o = other.map { ($0.since, max($0.step, does)) } ?? (now, does)
                        other = o
                        if now - o.0 >= Self.hold {
                            self.step = o.1 == 0 ? nil : o.1
                            other = nil
                            if o.1 == 0 { clumps = true }
                        }
                    }
                }
            }
            return before != (hand, step)
        }

        /// The step that shows the last second's frames: their own rate where they come evenly at one the screen has, 0 for too few to be
        /// motion, else the stream's.
        private func steady(at now: Double) -> Int {
            let last = times.filter { $0 > now - 1 && $0 <= now }
            guard last.count > Self.few, let first = last.first, let end = last.last, end > first else { return 0 }
            let rate = Double(last.count - 1) / (end - first)
            // For a whole second at every look (`hold`), which frames that come in clumps or now fast, now slow never are: their first and last in the
            // window are now nearer, now further.
            return steps.first { $0 >= FramePace.slowest && $0 < most && rate >= Double($0) * 0.95 && rate <= Double($0) * 1.02 } ?? most
        }

        /// Whether the clock ticks for the picture or the hand: at rest it need not.
        var moves: Bool { hand || step != nil }

        /// What the screen is asked for now; nil: nothing. `watched`: Stats for Nerds counts its refreshes.
        func ask(at now: Double, watched: Bool = false) -> Ask? {
            guard let top, let full else { return nil }
            if hand { return full }
            if let step { return step == top.preferred ? top : .only(step) }
            guard watched, let lowest = steps.first else { return nil }
            let count = times.filter { $0 > now - 1 }.count
            return Ask(minimum: lowest, maximum: full.maximum, preferred: steps.first { $0 >= count } ?? lowest)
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
        /// The same from iOS's layer, on average alone: it adds up how long after the time each frame was given it showed it, and
        /// Sill knows how long after a frame's arriving that time was. In milliseconds to a tenth; nil where a frame had no time (the
        /// first after a still picture) or iOS does not say. As `toShown`, to the refresh, not to the light of the screen.
        var toShownMean: Double?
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
        /// The rate Sill asked the screen for (`FramePace.Follow`), the last of this second; nil: it asked for nothing. `raised`: more
        /// than the stream takes, for the person's hand or something of Sill's that moved.
        var asked: Int?
        var raised = false

        /// The second in one line, for the console (`-SillFrameLog 1`, the frame test): "118 to Sill's renderer, 118
        /// decoded in 2.1 ms (worst 4), 116 shown in 7.9 ms (worst 14.1), 2 dropped, 2 overtaken, screen 120 Hz (asked)".
        var line: String {
            func time(_ s: Spread?) -> String { s.map { " in \($0.typical) ms (worst \($0.worst))" } ?? "" }
            var parts = ["\(handed) to " + (own ? "Sill's renderer" : "iOS's layer")]
            if let decoded { parts.append("\(decoded) decoded" + time(decode)) }
            if let shown { parts.append("\(shown) shown" + time(toShown) + (toShownMean.map { " in \($0) ms on average" } ?? "")) }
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
        private var raised = false
        /// The faster of two rates asked for in this second, when that changed; else 0.
        private var quicker = 0
        private var evenness = Evenness()
        /// The cushion gave the frames their refreshes: overtaken are those that shared one, not those that came for one.
        private var cushioned = false
        /// iOS's own running totals (frames, dropped) when last read, and what they grew by between the last two
        /// readings: how many a second it showed, and those it dropped.
        private var layerTotal: (frames: Int, dropped: Int, late: Double?, at: Double)?
        private var layerGrew: (shown: Int, dropped: Int)?
        /// The frames for iOS's layer since that reading: how long after their arriving the times they were given were, together,
        /// and how many had one, or had none. And what comes of it at the next reading (`Second.toShownMean`).
        private var given = (ahead: 0.0, timed: 0, untimed: 0)
        private var layerTook: Double?

        init() {}

        /// A frame handed on at `t`: to Sill's renderer (`own`), else iOS's layer alone. `clocked`: the screen's clock
        /// runs, so the frame waits for a refresh to be counted against. `ahead`: how long after it came the time is that iOS's layer
        /// was given to show it; nil: none.
        mutating func came(at t: Double, own: Bool, clocked: Bool, ahead: Double? = nil) {
            handed += 1
            self.own = own
            if !own {
                if let ahead { given.ahead += max(0, ahead); given.timed += 1 } else { given.untimed += 1 }
            }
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
        mutating func refreshed(at tick: Double, next: Double, asked: Int?, raised: Bool = false) {
            let interval = next - tick
            guard interval > 0 else { return }
            intervals.append(interval)
            if let asked, let before = self.asked, asked != before { quicker = max(quicker, asked, before) }
            self.asked = asked
            self.raised = raised
            let due = waiting.filter { $0 <= tick }
            guard !due.isEmpty else { return }
            waiting.removeAll { $0 <= tick }
            overtaken += due.count - FramePace.refreshes(due, before: tick, interval: interval)
        }

        /// iOS's running totals for its video layer, read at `t` (once a second, for the next second's `close`). A layer
        /// that counts again from 0 (flushed, made again) says nothing of the time before.
        /// `late`: how long after their times it showed them, all together.
        mutating func layer(frames: Int, dropped: Int, late: Double? = nil, at t: Double) {
            defer { layerTotal = (frames, dropped, late, t); given = (0, 0, 0) }
            layerGrew = nil
            layerTook = nil
            // Two readings a second apart; further, the picture stood still between them and their mean says nothing.
            guard let last = layerTotal, t > last.at, t - last.at < 1.5 else { return }
            let f = frames - last.frames, d = dropped - last.dropped
            guard f >= 0, d >= 0, d <= f else { return }
            layerGrew = (Int((Double(f - d) / (t - last.at)).rounded()), d)
            guard let late, let before = last.late, late >= before, f > d, given.timed > 0, given.untimed == 0 else { return }
            layerTook = Spread.tenth(((late - before) / Double(f - d) + given.ahead / Double(given.timed)) * 1000)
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
                s.toShownMean = layerTook
            }
            let even = evenness.close()
            if !intervals.isEmpty {
                s.even = even
                s.overtaken = overtaken + (cushioned ? even.unseen : 0)
                s.screen = FramePace.rate(intervals)
                s.asked = asked
                s.raised = raised
            }
            // iOS's totals run on, and a frame that waits for its refresh is the next second's; with no refresh in the
            // whole second the clock stands still (Sill in the background), and nothing is kept for it.
            var next = Counts()
            next.layerTotal = layerTotal
            next.given = given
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
