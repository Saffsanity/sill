import Foundation

/// Automatic Frame Rate's rule for one device (docs/auto-frame-rate-plan.md): the rate its connection carries, judged once a second
/// from what the Mac sent it, what it kept back and how old its pictures came. A connection a little too slow for a rate loses most of its
/// pictures, not a few; half the rate is half the data, and steady again.
///
/// - A second is bad when it was short (`LinkJudge.isShort`), or the usual picture came more than `lateBy` ms later than in the best second
///   of the last minute. Never one with too few pictures for a lower rate to save any (a page that hardly changes).
/// - Down, to half: 6 bad seconds of the last 8, or 9 of 20. Wi-Fi gone for a moment is over before that.
/// - Up, one step: after 15 good seconds where the last keyframes say that there is room, else after 30.
/// - A step up is tried: 2 bad seconds of 3 and it goes back, and the wait doubles, up to 4 minutes.
///
/// It only says what it would have; the Mac's own limits are the caller's, who gives the steps (`steps`) under them. Pure (with LinkJudge's
/// second), checked against its model in Python with Tests/checks/auto-rate.
struct AutoFrameRate: Equatable {
    // MARK: The steps

    /// Never fewer pictures than this (Noah, 2026-12-28: "30 fps").
    static let least = 30

    /// The rates it steps through, from `top`, the most this device may have now: 120, 60, 40, 30; 80, 40; 60, 30 where a screen of 60 Hz
    /// shows it, on which 40 comes unevenly. `screens`: the device's own refresh rate and the shown display's, those that are known.
    static func steps(top: Int, screens: [Int] = []) -> [Int] {
        if top == 80 { return [80, 40] }
        let slow = screens.contains { $0 > 0 && $0 < 80 }
        return [top] + [60, 40, 30].filter { $0 < top && ($0 != 40 || !slow) }
    }

    // MARK: A second

    struct Second: Equatable {
        /// What the Mac sent this device and kept back from it.
        var link: LinkJudge.Second
        /// How old its usual picture was as it came, in ms (`usual`); nil when it did not say, or none came.
        var ageMs: Int?
        /// The connection's speed as a keyframe that crossed in this second showed it, in Mbit/s (`reading`).
        var reading: Double?
    }

    /// How old the usual picture was, from the device's report. Its age is by two clocks, the Mac's as it was sent and the device's as it came, and
    /// one of them may be wrong by a second. The round trip is by one clock, and an answer to a ping waits behind the same pictures: none is
    /// older than that (a device's clock that runs ahead makes no connection slow), and an age of nothing, a clock that is behind, is taken from it.
    static func usual(ageMs: Int, rttMs: Int) -> Int? {
        guard ageMs >= 0 else { return nil }
        guard rttMs >= 0 else { return ageMs }
        return ageMs == 0 ? rttMs : min(ageMs, rttMs)
    }

    /// What the stream asks of the connection: the quality's bits a second at 60 fps, and its last keyframe's bytes, one every 4 s.
    struct Load: Equatable {
        var bitrate: Int
        var keyframe: Int = 0
        func mbps(at rate: Int) -> Double { (Double(bitrate) * Double(rate) / 60 + Double(keyframe) * 8 / 4) / 1_000_000 }
    }

    /// The speed a keyframe shows: its size over how much later it came than the usual picture. Too low over Wi-Fi that pauses, so it may
    /// bring a try forward, never forbid one. Nil where it came no later to speak of.
    static func reading(keyframe bytes: Int, usualMs: Int, worstMs: Int) -> Double? {
        guard bytes > 0, usualMs >= 0, worstMs > usualMs + 5 else { return nil }
        return Double(bytes) * 8 / 1000 / Double(worstMs - usualMs)
    }

    /// Down after `down.bad` bad seconds of the last `down.of`, or of the longer `slow`; a try back after `tried`.
    static let down = (bad: 6, of: 8), slow = (bad: 9, of: 20), tried = (bad: 2, of: 3)
    /// Late: this much older than the best second's usual picture, which counts as `bestMost` at the most (a connection slow from its start).
    static let lateBy = 200, bestMost = 150, bestOver = 60
    /// Seconds that do not count after a step or a restart, while the new keyframe crosses.
    static let settles = 2
    /// Good seconds before a step up: with room by the keyframes (`spare` of what they show is kept free), and without.
    static let withRoom = 15, firstWait = 30, mostWait = 240, spare = 0.2
    /// A step up is tried for this many seconds in motion (`triedMost` at the most, a still picture tries nothing), and is the last one until then.
    static let triedFor = 10, triedMost = 60

    // MARK: What it holds

    private(set) var steps: [Int]
    private var at = 0
    /// The last 20 seconds that counted, bad or not.
    private var recent: [Bool] = []
    private var ages: [Int] = []
    private var readings: [Double] = []
    private var load: Load?
    /// Seconds since the last step, and since the last one up (nil: none yet).
    private var since = 0
    private var sinceUp: Int?
    private var good = 0
    private var inMotion = 0
    private var trying = false
    /// The last step was up.
    private var rose = false
    private(set) var wait = firstWait
    /// What the keyframes showed as a try failed: they have to show a quarter more before they bring another forward.
    private var failedAt = 0.0
    private var unsettled = 0

    init(steps: [Int]) { self.steps = steps.isEmpty ? [Self.least] : steps }

    var rate: Int { steps[at] }
    /// The rate it holds the device to; nil at the top, where it holds nothing.
    var held: Int? { at == 0 ? nil : steps[at] }

    // MARK: A step

    enum Why: Equatable {
        /// Bad seconds, of so many.
        case late(Int, of: Int)
        /// The try did not hold; the next is this many good seconds away.
        case back(wait: Int)
        /// The keyframes show room.
        case room
        /// Good for this long.
        case steady(Int)
    }

    struct Move: Equatable {
        var from: Int
        var to: Int
        var why: Why
    }

    /// Closes a second. The step to take now, if any: `rate` is the new one already.
    mutating func close(_ s: Second, load: Load) -> Move? {
        if let old = self.load, old.bitrate != load.bitrate { otherQuality() }
        self.load = load
        guard unsettled == 0 else { unsettled -= 1; return nil }
        since += 1
        if let up = sinceUp { sinceUp = up + 1 }
        if let r = s.reading { readings = (readings + [r]).suffix(5) }
        if since <= Self.settles, !trying { return nil }
        let offered = s.link.sent + s.link.withheld
        let bad = isBad(s, offered: offered)
        recent = (recent + [bad]).suffix(Self.slow.of)
        good = bad ? 0 : good + 1
        if 2 * offered >= rate { inMotion += 1 }
        if trying {
            if count(Self.tried.of) >= Self.tried.bad {
                failedAt = shown ?? 0
                wait = min(Self.mostWait, wait * 2)
                return step(to: at + 1, .back(wait: wait))
            }
            if inMotion >= Self.triedFor || since >= Self.triedMost { trying = false }
        }
        // Up for as long as the longest wait: whatever failed before is over.
        if rose, since >= Self.mostWait { wait = Self.firstWait; failedAt = 0 }
        let late = count(Self.down.of), slow = count(Self.slow.of)
        if at + 1 < steps.count, late >= Self.down.bad || slow >= Self.slow.bad {
            if let up = sinceUp, up < 60 { wait = min(Self.mostWait, wait * 2) }
            let half = steps.indices.first { $0 > at && 2 * steps[$0] <= rate } ?? steps.count - 1
            return step(to: half, late >= Self.down.bad ? .late(late, of: Self.down.of) : .late(slow, of: Self.slow.of))
        }
        guard at > 0, !trying, !rose || inMotion >= Self.triedFor else { return nil }
        let room = shown.map { $0 * (1 - Self.spare) >= load.mbps(at: steps[at - 1]) && $0 > 1.25 * failedAt } ?? false
        guard good >= Self.withRoom, room || good >= wait else { return nil }
        let why = room ? Why.room : .steady(good)
        let move = step(to: at - 1, why)
        trying = true
        rose = true
        sinceUp = 0
        return move
    }

    /// The stream started again for something else (a window picked, a turn, the Virtual Desktop made again): what it knows stays, and the
    /// next seconds do not count.
    mutating func restarted() { unsettled = Self.settles }

    /// Other steps, for another display or limit: from the top it stays at the top, else at the nearest rate at or under the one it holds.
    mutating func follow(_ new: [Int]) {
        guard !new.isEmpty, new != steps else { return }
        let was = rate
        steps = new
        at = at == 0 ? 0 : new.firstIndex { $0 <= was } ?? new.count - 1
        if at == 0 { trying = false; rose = false }
    }

    /// Another quality asks something else of the connection: judged afresh, from the rate it holds.
    private mutating func otherQuality() {
        recent = []; good = 0; trying = false; rose = false; wait = Self.firstWait; failedAt = 0; sinceUp = nil
    }

    private mutating func isBad(_ s: Second, offered: Int) -> Bool {
        if let age = s.ageMs, age >= 0 { ages = (ages + [age]).suffix(Self.bestOver) }
        // No fewer pictures at any lower rate: nothing to gain. (At the lowest a bad second still says that there is no room above.)
        guard at == steps.count - 1 || offered > (steps.last ?? 0) else { return false }
        if LinkJudge.isShort(s.link) { return true }
        guard let age = s.ageMs, let best = ages.min() else { return false }
        return age > min(best, Self.bestMost) + Self.lateBy
    }

    /// The bad seconds of the last `n`.
    private func count(_ n: Int) -> Int { recent.suffix(n).filter { $0 }.count }

    /// What the connection carries by its last keyframes: the second fastest of five, so one odd one decides nothing.
    private var shown: Double? { readings.count < 2 ? nil : readings.sorted()[readings.count - 2] }

    private mutating func step(to new: Int, _ why: Why) -> Move {
        let from = rate
        at = new
        recent = []; since = 0; good = 0; inMotion = 0; trying = false; rose = false
        return Move(from: from, to: rate, why: why)
    }

    // MARK: The log's line

    /// "Frame Rate: 60 → 30 fps for iPad (6 of 8 seconds late)."
    static func line(_ m: Move, device: String) -> String {
        let why: String
        switch m.why {
        case .late(let bad, let of): why = "\(bad) of \(of) seconds late"
        case .back(let wait): why = "\(m.from) did not hold; the next try after \(wait) good seconds"
        case .room: why = "there is room again"
        case .steady(let s): why = "steady for \(s) s, trying"
        }
        return "Frame Rate: \(m.from) → \(m.to) fps for \(device) (\(why))."
    }
}
