import Foundation
#if canImport(StreamProtocol)
import StreamProtocol
#endif

/// The arithmetic of the latency test (docs/latency-plan.md): the Mac's clock on this device's, a run's pictures and taps as one
/// figure and its parts, and the words that say them. LatencyTest feeds it.
///
/// The Connection Test reads the Mac's clock by it too (`Clock`, `Spread`), and so does every session, for the age of its frames
/// (`FrameAges`), so it is in every build.
///
/// Pure: Foundation only, with LatencyCode by Tests/checks/latency. Times are seconds: the Mac's are its wall clock's (since
/// 1970, as every message's header has it), the device's the media clock's (CACurrentMediaTime).
enum LatencyMath {
    // MARK: The Mac's clock on this device's

    /// Sill's messages carry the Mac's time as they leave it, so the quickest of many says the two clocks' distance and the way
    /// here in one; half the quickest round trip is taken for that way. It can be off by as much as that half, whichever way
    /// the time really falls, and no more: that is `error`, and it is the whole measurement's.
    struct Clock {
        /// The quickest is looked for this far to each side of a moment: longer, and two clocks that run apart would count.
        static let reach = 5.0
        /// What two clocks drift apart in that time, at 50 millionths.
        static let drift = 50e-6 * reach

        private struct Second { var way = Double.infinity, round = Double.infinity }
        private var seconds: [Int: Second] = [:]

        init() {}

        /// A small message the Mac stamped `stamp` was here at `at`.
        mutating func heard(stamp: Double, at: Double) {
            guard stamp.isFinite, at.isFinite else { return }
            seconds[Int(at.rounded(.down)), default: Second()].way = min(seconds[Int(at.rounded(.down))]?.way ?? .infinity, at - stamp)
        }

        /// A ping took `took` there and back.
        mutating func wentRound(_ took: Double, at: Double) {
            guard took.isFinite, took >= 0, at.isFinite else { return }
            seconds[Int(at.rounded(.down)), default: Second()].round = min(seconds[Int(at.rounded(.down))]?.round ?? .infinity, took)
        }

        struct Estimate: Equatable {
            /// This device's clock less the Mac's.
            var offset: Double
            var error: Double
            func here(_ mac: Double) -> Double { mac + offset }
            func there(_ device: Double) -> Double { device - offset }
        }

        func estimate(at: Double) -> Estimate? {
            guard at.isFinite else { return nil }
            var way = Double.infinity, round = Double.infinity
            for s in Int((at - Self.reach).rounded(.down))...Int((at + Self.reach).rounded(.down)) {
                guard let one = seconds[s] else { continue }
                way = min(way, one.way); round = min(round, one.round)
            }
            guard way.isFinite, round.isFinite else { return nil }
            return Estimate(offset: way - round / 2, error: round / 2 + Self.drift)
        }

        /// How far the estimate moved between two moments, in seconds: more than their errors together, and a clock was set
        /// meanwhile (or the link changed): the run is not to be believed.
        func moved(from a: Double, to b: Double) -> Bool {
            guard let x = estimate(at: a), let y = estimate(at: b) else { return false }
            return abs(x.offset - y.offset) > x.error + y.error + 100e-6 * abs(b - a)
        }
    }

    // MARK: The age of a session's frames

    /// How old each frame of a session is as it arrives, in milliseconds: what the stats' "age" is, here and in the Mac's log.
    ///
    /// Until 2026-12-30 it was this device's wall clock less the Mac's stamp, so it held how far the two clocks are apart, which
    /// at home is as much as the delay: in 27 of 100 seconds of motion it read less than half the way there and back, often 0.
    /// Now the clocks are compared by `Clock`'s rule, once a second, on what is on the wire anyway: the second's quickest small
    /// message less half its quickest ping. It can be off by that half, no more.
    ///
    /// The best comparison of the session is kept, not the newest: while a link is full every message and every ping waits in the
    /// same queue, and a comparison made then would take half of that wait for the clocks' and hide it from the age. It counts
    /// for less as time goes, since two clocks drift, and not at all once one of them was set or this device slept: then two
    /// seconds in a row contradict it. One alone may be a second whose ping came back just before the link filled.
    ///
    /// On StreamClient's network queue. Times as above; a frame costs a subtraction and two comparisons.
    struct FrameAges {
        /// What two clocks may run apart, a second.
        static let drift = 100e-6
        /// A message this small leaves at once and is not itself what takes the time.
        static let small = 16_384
        /// A day: beyond it a stamp is no time, and nothing infinite goes on.
        static let most = 86_400_000.0

        private var best: (estimate: Clock.Estimate, at: Double)?
        /// The second before contradicted `best`.
        private var doubted = false
        /// The second's frames: when each was here less its stamp, and the quickest small message.
        private var arrivals: [Double] = []
        private var quickest: (stamp: Double, at: Double)?

        init() {}

        mutating func frame(stamp: Double, at: Double, bytes: Int) {
            guard (at - stamp).isFinite else { return }
            arrivals.append(at - stamp)
            heard(stamp: stamp, at: at, bytes: bytes)
        }

        /// A message the Mac stamped as it left.
        mutating func heard(stamp: Double, at: Double, bytes: Int) {
            guard bytes < Self.small, (at - stamp).isFinite else { return }
            if let q = quickest, q.at - q.stamp <= at - stamp { return }
            quickest = (stamp, at)
        }

        /// The second's end: its frames' ages, and the next one starts. `ping`: its quickest round trip, in seconds; nil for none.
        /// `alike`: how far this device's clock is from the Mac's if both are set right (its own media clock less its wall clock),
        /// for a session's first moment, before a ping came back.
        mutating func close(ping: Double?, at: Double, alike: Double) -> [Double] {
            if let q = quickest, let ping, ping.isFinite, ping >= 0 {
                let new = Clock.Estimate(offset: q.at - q.stamp - ping / 2, error: ping / 2 + Clock.drift)
                let off = best.map { $0.estimate.error + Self.drift * abs(at - $0.at) } ?? .infinity
                let contradicts = best.map { abs(new.offset - $0.estimate.offset) > new.error + off } ?? false
                if contradicts ? doubted : new.error <= off { best = (new, at); doubted = false } else { doubted = contradicts }
            }
            let offset = best?.estimate.offset ?? alike
            let ages = arrivals.map { min(max(($0 - offset) * 1000, 0), Self.most) }
            arrivals.removeAll(keepingCapacity: true)
            quickest = nil
            return ages
        }
    }

    // MARK: Many as one

    /// The middle one, the one 95 in 100 are under, and the worst, in milliseconds to a tenth.
    struct Spread: Equatable {
        var typical: Double, most: Double, worst: Double, count: Int

        init(typical: Double, most: Double, worst: Double, count: Int) { self.typical = typical; self.most = most; self.worst = worst; self.count = count }

        /// From seconds; nil for none.
        init?(_ seconds: [Double]) {
            guard !seconds.isEmpty else { return nil }
            let s = seconds.sorted(), mid = s.count / 2
            typical = Self.tenth(s.count % 2 == 1 ? s[mid] : (s[mid - 1] + s[mid]) / 2)
            most = Self.tenth(s[max(0, Int((Double(s.count) * 0.95).rounded(.up)) - 1)])
            worst = Self.tenth(s[s.count - 1])
            count = s.count
        }

        static func tenth(_ s: Double) -> Double { (s * 10_000).rounded() / 10 }
    }

    // MARK: The pictures

    /// One picture the screen showed.
    struct Picture: Equatable {
        /// When the Mac's window drew it (the Mac's clock), and the wait from there to its display's refresh.
        var drawn: Double
        var toRefresh: Double?
        /// The frame it came in: when it left the Mac's encoder (the Mac's clock), was here, was decoded. Only Sill's own
        /// renderer says which frame a picture came in; iOS's layer shows pictures and says no more.
        var stamp: Double?
        var arrived: Double?
        var decoded: Double?
        /// When the screen took it.
        var shown: Double
    }

    /// One stretch of a run.
    struct Stretch {
        var title: String
        /// Sill's renderer drew it, else iOS's layer.
        var own = false
        var pictures: [Picture] = []
        /// Every frame that came: when it left the Mac's encoder, and was here.
        var frames: [(stamp: Double, arrived: Double)] = []
        /// The Mac's own figure for a frame's time from capture to encoded, each second, in milliseconds.
        var macAge: [Double] = []
        /// iOS's own count of the time from a frame's arriving to its being on the screen, where it has one.
        var iosSays: Double?
        /// Pictures looked at in which no code could be read.
        var unread = 0

        init(title: String, own: Bool = false) { self.title = title; self.own = own }
    }

    /// A stretch in figures. A part nobody could measure is nil.
    struct Result: Equatable {
        var title: String
        var own: Bool
        /// Drawn on the Mac to on this screen.
        var whole: Spread
        /// Drawn to the Mac's display's refresh; from there to leaving the encoder; the way here; decoding; to the screen.
        var toRefresh: Spread?
        var mac: Spread?
        var way: Spread?
        var decode: Spread?
        var toScreen: Spread?
        /// Arriving to on the screen: measured with Sill's renderer; with iOS's layer what is left of the whole.
        var afterArriving: Double?
        /// Capture to encoded, by the Mac's own count (a mean).
        var macAge: Double?
        var iosSays: Double?
        /// The whole's middle, second by second.
        var seconds: [Double]
        var unread: Int
        var error: Double
    }

    /// A picture shown sooner than it was drawn by more than the clocks can be off, or this long after, is a mistake.
    static let longest = 2.0

    /// `macPart`: drawn to leaving the encoder (typical, milliseconds) as another stretch measured it, for iOS's layer.
    static func result(_ s: Stretch, clock: Clock, macPart: Double? = nil) -> Result? {
        var whole: [Double] = [], way: [Double] = [], error = 0.0, bySecond: [Int: [Double]] = [:]
        var kept: [Picture] = []
        for p in s.pictures {
            guard let c = clock.estimate(at: p.shown) else { continue }
            let took = p.shown - c.here(p.drawn)
            guard took > -c.error, took < longest else { continue }
            kept.append(p)
            whole.append(took)
            error = max(error, c.error)
            bySecond[Int((p.shown - s.pictures[0].shown).rounded(.down)), default: []].append(took)
        }
        guard let all = Spread(whole) else { return nil }
        for f in s.frames { if let c = clock.estimate(at: f.arrived) { way.append(f.arrived - c.here(f.stamp)) } }
        func each(_ part: (Picture) -> Double?) -> Spread? { Spread(kept.compactMap(part)) }
        let onWay = Spread(way)
        var after = each { p in p.arrived.map { p.shown - $0 } }?.typical
        if !s.own { after = macPart.flatMap { m in onWay.map { Spread.tenth((all.typical - m - $0.typical) / 1000) } } }
        return Result(title: s.title, own: s.own, whole: all,
                      toRefresh: each { $0.toRefresh },
                      mac: each { p in p.stamp.flatMap { stamp in p.toRefresh.map { stamp - p.drawn - $0 } } },
                      way: onWay,
                      decode: each { p in p.decoded.flatMap { d in p.arrived.map { d - $0 } } },
                      toScreen: each { p in p.decoded.map { p.shown - $0 } },
                      afterArriving: after,
                      macAge: s.macAge.isEmpty ? nil : Spread.tenth(s.macAge.reduce(0, +) / Double(s.macAge.count) / 1000),
                      iosSays: s.iosSays,
                      seconds: bySecond.keys.sorted().compactMap { Spread(bySecond[$0]!)?.typical },
                      unread: s.unread, error: error)
    }

    /// Drawn to leaving the encoder, typical, in milliseconds: the Mac's part, all on its own clock.
    static func macPart(_ s: Stretch) -> Double? { Spread(s.pictures.compactMap { p in p.stamp.map { $0 - p.drawn } })?.typical }

    // MARK: Taps

    /// A finger: down and up on this device's clock, as iOS sampled them.
    struct Touch: Equatable { var down: Double, up: Double }
    /// The first picture that answers a click: when the Mac's window had the click and when it drew the answer (the Mac's
    /// clock), and when the screen here showed it.
    struct Answer: Equatable { var clicked: Double, drawn: Double, shown: Double }
    struct Tap: Equatable { var touch: Touch, answer: Answer }

    /// Each answer with the finger it answers: the last one up before the click, by the clocks' error, each used once.
    static func pair(_ touches: [Touch], _ answers: [Answer], clock: Clock) -> [Tap] {
        var free = touches.sorted { $0.up < $1.up }, out: [Tap] = []
        for a in answers.sorted(by: { $0.shown < $1.shown }) {
            guard let c = clock.estimate(at: a.shown) else { continue }
            let clicked = c.here(a.clicked)
            guard let n = free.lastIndex(where: { $0.up <= clicked + c.error && clicked - $0.up < 1 && $0.up < a.shown }) else { continue }
            out.append(Tap(touch: free[n], answer: a))
            free.removeSubrange(...n)
        }
        return out
    }

    struct TapResult: Equatable {
        /// Finger up to its answer on this screen: a tap is a tap only once the finger lifts. And from the finger down.
        var fromUp: Spread, fromDown: Spread
        /// Finger up to the Mac's window having the click; to its drawing the answer; from there to this screen.
        var toClick: Spread, toDrawn: Spread, toShown: Spread
    }

    static func taps(_ taps: [Tap], clock: Clock) -> TapResult? {
        let known = taps.compactMap { t in clock.estimate(at: t.answer.shown).map { (t, $0) } }
        guard let fromUp = Spread(known.map { $0.0.answer.shown - $0.0.touch.up }),
              let fromDown = Spread(known.map { $0.0.answer.shown - $0.0.touch.down }),
              let toClick = Spread(known.map { $0.1.here($0.0.answer.clicked) - $0.0.touch.up }),
              let toDrawn = Spread(known.map { $0.0.answer.drawn - $0.0.answer.clicked }),
              let toShown = Spread(known.map { $0.0.answer.shown - $0.1.here($0.0.answer.drawn) }) else { return nil }
        return TapResult(fromUp: fromUp, fromDown: fromDown, toClick: toClick, toDrawn: toDrawn, toShown: toShown)
    }

    // MARK: The words

    /// Two lines a stretch: the whole, then its parts, typical each (they need not add up).
    static func lines(_ r: Result) -> [String] {
        var first = "\(r.title): \(r.whole.typical) ms from drawn to shown (95 in 100 under \(r.whole.most), worst \(r.whole.worst); \(r.whole.count) pictures"
        if r.unread > 0 { first += ", \(r.unread) not read" }
        var parts: [String] = []
        if let t = r.toRefresh { parts.append("to the Mac's refresh \(t.typical)") }
        if let m = r.mac { parts.append("captured and encoded \(m.typical)" + (r.macAge.map { " (\($0) of it from capture to encoded)" } ?? "")) }
        if let w = r.way { parts.append("on its way \(w.typical) (worst \(w.worst))") }
        if let d = r.decode { parts.append("decoded \(d.typical)") }
        if let s = r.toScreen { parts.append("to the screen \(s.typical)") }
        if !r.own, let a = r.afterArriving { parts.append("arriving to shown \(a)" + (r.iosSays.map { " (iOS counts \($0))" } ?? "")) }
        return [first + ")", "   " + parts.joined(separator: " · ")]
    }

    static func lines(_ t: TapResult) -> [String] {
        ["A tap: \(t.fromUp.typical) ms from the finger lifting to the Mac's answer here (worst \(t.fromUp.worst); \(t.fromUp.count) taps), \(t.fromDown.typical) from it going down",
         "   to the click on the Mac \(t.toClick.typical) · to the answer drawn \(t.toDrawn.typical) · to shown \(t.toShown.typical)"]
    }

    static func clockLine(_ error: Double, moved: Bool) -> String {
        moved ? "The clocks moved in the run: measure again."
              : "The two clocks are known to ±\(Spread.tenth(error)) ms. Not in these figures: the screen lighting up, the finger being sensed."
    }
}
