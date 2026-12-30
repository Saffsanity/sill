import Foundation

/// Automatic Quality's rule for one device (docs/auto-bitrate-plan.md): the most bits a second its connection carries of the Quality that was
/// picked, judged once a second. A connection a little too slow for the Quality loses most of its pictures and shows the others late (Balanced on
/// 10 Mbit/s: 10 pictures a second, a third of a second old); asked for what it carries, all 60 cross and none waits. The encoder takes another
/// average while it runs, so a step restarts nothing: it costs sharpness while things move.
///
/// - A second is bad when it was short (`LinkJudge.isShort`), or the usual picture came more than `lateBy` ms later than in the best second of the
///   last minute.
/// - A second drags when that picture came more than `dragsBy` ms later: something waits all the time, and it is no more than the connection holds.
/// - Down after 2 bad seconds of 3, or once it holds the stream lower after 5 in a row that drag, to what the connection carried (`LinkReading`) less a reserve and its keyframes. Never when it carried far more
///   than is asked: then it was gone for a moment, and fewer bits would not have helped. A second in which nothing at all crossed, or nothing came
///   from the device (it pings four times a second), counts for nothing.
/// - What waits already goes first: the step says how long nothing should be encoded (`Move.pause`). A picture that was never made needs no
///   keyframe after it.
/// - Up by a fifth after 4 good seconds that used the bits; near what the connection carried, or what failed last, only after 15, as a try. One
///   that fails goes back, and the next waits twice as long, up to 4 minutes.
///
/// All bits a second here are the whole stream's, at the rate it runs. Never over the Quality, never under `least`. Pure (with LinkJudge's second),
/// checked in Tests/checks/auto-bitrate, where it runs against HomePacing on made-up links.
struct AutoBitrate: Equatable {
    /// The least the pictures get, whatever the frame rate.
    static let least = 750_000

    // MARK: A second

    struct Second: Equatable {
        /// What the Mac sent this device and kept back from it.
        var link: LinkJudge.Second
        /// How old its usual picture was as it came, in ms (`usual`); nil when it did not say, or none came.
        var ageMs: Int?
        /// What the connection carried while it was full, and what came of late pictures (`LinkReading.close`); nil when it was not, and none did.
        var carriedKbps: Int?
        var cameKbps: Int?
        /// Bytes on their way: handed to the connection, not acknowledged.
        var queued = 0
        /// Whether the device acknowledged anything in it.
        var crossed = true
    }

    /// How old the usual picture was, from the device's report. That age is by two clocks, and one of them may be wrong by a second. The round trip
    /// is by one, and an answer to a ping waits behind the same pictures: none is older than that, and an age of nothing is taken from it.
    static func usual(ageMs: Int, rttMs: Int) -> Int? {
        guard ageMs >= 0 else { return nil }
        guard rttMs >= 0 else { return ageMs }
        return ageMs == 0 ? rttMs : min(ageMs, rttMs)
    }

    /// The stream in that second.
    struct Load: Equatable {
        var fps: Int
        /// Its last keyframe's bytes; one comes every 4 s.
        var keyframe = 0
        /// The bits a second it ran at: under what this rule asks for while another device holds it lower.
        var running: Int
    }

    /// A connection's bits a second for the pictures, where it carries `carried`: `fill` of that, less a keyframe every 4 s. A keyframe shrinks with
    /// the bits, at the least as their root does (368 KB at 15 Mbit/s, 72 at 4, on the hardware encoder, 2026-12-28).
    static func fits(carried: Double, fill: Double, keyframe: Int, at bits: Double) -> Double {
        guard bits > 0 else { return 0 }
        let b = Double(keyframe) * 8 / 4 / bits.squareRoot(), root = (-b + (b * b + 4 * fill * carried).squareRoot()) / 2
        return root * root
    }

    /// Down after `down.bad` bad seconds of the last `down.of`.
    static let down = (bad: 2, of: 3)
    /// Late: this much older than the best second's usual picture, which counts as `bestMost` at the most (a connection slow from its start).
    static let lateBy = 200, bestMost = 150, bestOver = 60
    /// Dragging: this much older than that, for so many seconds in a row, where it holds the stream lower already.
    static let dragsBy = 80, dragsFor = 5
    /// A step down goes to this share of what was carried, or without a reading to `blind` of what it had; by a fifth at the least.
    static let fill = 0.8, blind = 0.7, atLeast = 0.8
    /// It carried this many times what was asked: gone for a moment, not slow.
    static let gone = 1.5
    /// Seconds that do not count after a step, and up to `settlesMore` further ones while what waited still goes.
    static let settles = 2, settlesMore = 6
    /// A step up, the good seconds before one, and before a try: one past `nearCarried` of what it carried or `nearFailed` of what failed.
    static let up = 1.2, calm = 4, firstWait = 15, mostWait = 240, nearCarried = 0.9, nearFailed = 0.85
    /// A try has held after this many good seconds.
    static let triedFor = 8
    /// A good second says something of a step up only where the stream used this share of its bits: a page that hardly changes fills nothing. (The
    /// hardware encoder gives 0.56 to 0.86 of what it is asked for in motion.)
    static let used = 0.4
    /// The longest nothing is encoded, in seconds, and the shortest worth it.
    static let mostPause = 3.0, leastPause = 0.1

    // MARK: What it holds

    /// The Quality's bits a second, and what this device gets of them.
    private(set) var top: Int
    private(set) var bits: Int
    private var recent: [Bool] = []
    private var ages: [Int] = []
    private var good = 0, dragged = 0
    private var unsettled = 0, longer = 0
    /// What failed last, and what the connection carried then: past them a step up is a try.
    private var failed = Double.infinity, carried = Double.infinity
    private(set) var wait = firstWait
    /// The bits before a try that has not held yet.
    private var before: Int?

    init(top: Int) { self.top = max(1, top); bits = self.top }

    /// It gives this device fewer bits than the Quality has.
    var holds: Bool { bits < top }

    // MARK: A step

    enum Why: Equatable {
        /// Bad seconds, and what the connection carried in them.
        case late(kbps: Int?)
        /// The try did not hold; the next is this many good seconds away.
        case back(wait: Int)
        case room
        /// Room as far as it knows: past what the connection carried last.
        case trying
        /// It has the least already: only what waits goes first.
        case least
    }

    struct Move: Equatable {
        var from: Int
        var to: Int
        var why: Why
        /// Seconds in which nothing should be encoded, so that what waits crosses.
        var pause = 0.0
    }

    /// Closes a second. The step to take now, if any: `bits` is the new one already.
    mutating func close(_ s: Second, load: Load) -> Move? {
        if let age = s.ageMs, age >= 0 { ages = (ages + [age]).suffix(Self.bestOver) }
        let over = s.ageMs.map { $0 - min(ages.min() ?? $0, Self.bestMost) } ?? 0, late = over > Self.lateBy
        if unsettled > 0 {
            unsettled -= 1
            if unsettled == 0, longer > 0, late || s.link.waiting >= LinkJudge.measureWaiting { unsettled = 1; longer -= 1 }
            return nil
        }
        // A picture that hardly changes says nothing.
        let offered = s.link.sent + s.link.withheld
        guard offered > 0, 3 * offered >= load.fps, s.crossed, s.link.heard else { return nil }
        let bad = late || LinkJudge.isShort(s.link)
        recent = (recent + [bad]).suffix(Self.down.of)
        let ran = min(bits, load.running)
        dragged = over > Self.dragsBy ? dragged + 1 : 0
        if bad || dragged > 0 {
            good = 0
        } else if Double(s.link.taken) * 8 >= Self.used * Double(bits), ran >= bits {
            good += 1
        }
        if recent.filter({ $0 }).count >= Self.down.bad || (holds && dragged >= Self.dragsFor) { return isLate(s, load, ran: ran) }
        if before != nil, good >= Self.triedFor {
            // The try holds: what is under it is known to cross.
            before = nil
            if Double(bits) >= carried { carried = .infinity }
            if Double(bits) >= failed { failed = .infinity }
            wait = Self.firstWait
        }
        guard holds, before == nil else { return nil }
        let next = min(top, Int((Double(bits) * Self.up).rounded()))
        let near = Double(next) > min(Self.nearFailed * failed, carried)
        guard good >= (near ? wait : Self.calm) else { return nil }
        if near { before = bits }
        return step(to: next, near ? .trying : .room)
    }

    private mutating func isLate(_ s: Second, _ load: Load, ran: Int) -> Move? {
        let asked = Double(ran) + Double(load.keyframe) * 8 / 4
        var read = s.carriedKbps.map { Double($0) * 1000 }
        // It carried all that is asked, and yet the pictures come late: they wait past what acknowledges for the device. Then by what came of them.
        if read ?? asked >= asked, let came = s.cameKbps.map({ Double($0) * 1000 }), came < asked { read = came }
        if let read, read > Self.gone * asked { recent = []; dragged = 0; return nil }
        var pause = 0.0
        if let read, read > 0 {
            pause = min(Self.mostPause, Double(s.queued) * 8 / read - 0.05)
            if pause < Self.leastPause { pause = 0 }
        }
        defer { unsettled = Self.settles; longer = Self.settlesMore }
        if let read { carried = Self.fits(carried: read, fill: Self.nearCarried, keyframe: load.keyframe, at: Double(ran)) }
        failed = Double(ran)
        guard bits > Self.least else {
            recent = []; good = 0; dragged = 0
            return pause > 0 ? Move(from: bits, to: bits, why: .least, pause: pause) : nil
        }
        var move: Move
        if let was = before {
            wait = min(Self.mostWait, wait * 2)
            move = step(to: was, .back(wait: wait))
        } else {
            let fit = read.map { Self.fits(carried: $0, fill: Self.fill, keyframe: load.keyframe, at: Double(ran)) } ?? Self.blind * Double(ran)
            move = step(to: min(top, max(Self.least, Int(min(fit, Self.atLeast * Double(ran)).rounded()))), .late(kbps: read.map { Int($0 / 1000) }))
        }
        move.pause = pause
        return move
    }

    private mutating func step(to new: Int, _ why: Why) -> Move {
        let from = bits
        bits = new
        recent = []; good = 0; dragged = 0
        if case .trying = why {} else { before = nil }
        return Move(from: from, to: new, why: why)
    }

    /// The stream started again for something else (a window picked, a turn): what it knows stays, and the next seconds do not count.
    mutating func restarted() { unsettled = Self.settles; longer = 0 }

    /// The same Quality at another frame rate asks for `new` in all: at the top it stays there, else what it holds stays, under the new top.
    mutating func follow(top new: Int) {
        guard new > 0, new != top else { return }
        bits = holds ? min(bits, new) : new
        top = new
        before = nil
    }

    // MARK: The log's line

    /// "Quality: 15 → 3.6 Mbps for iPad (late, the connection carried about 4.7 Mbps)."
    static func line(_ m: Move, device: String) -> String {
        func n(_ bits: Int) -> String { LinkJudge.mbps(kbps: (bits + 500) / 1000) }
        let why: String
        switch m.why {
        case .late(let kbps): why = "late" + (kbps.map { ", the connection carried about \(LinkJudge.mbps(kbps: $0)) Mbps" } ?? "")
        case .back(let wait): why = "that did not hold; the next try after \(wait) good seconds"
        case .room: why = "there is room again"
        case .trying: why = "steady, trying"
        case .least: why = "late, with no less to give"
        }
        return "Quality: \(n(m.from)) → \(n(m.to)) Mbps for \(device) (\(why))."
    }
}

/// What a connection carries, in kbit/s, read while something waited for it: the bytes the device acknowledged over just that time.
///
/// Bytes a second alone read far too low at home: after a dropped picture the Mac sends nothing until the next keyframe (0.7 s of each second on
/// 10 Mbit/s), so 10 read 3.5 and LinkJudge had no number at all; this read 9.1 (docs/auto-bitrate-plan.md). One case fools it: where something on
/// the way acknowledges for the device (a VPN's box), what waits there is not seen. For that there is a second reading, by how many pictures came in
/// a second in which they came late; it is too low where other things crossed too (the icons as a device connects), so AutoBitrate asks it second.
struct LinkReading: Equatable {
    /// Seconds a reading looks back, and the least time something must have waited in them.
    static let over = 5.0, needed = 0.05
    /// A wait that goes on is counted once a second from here on, else as it ends. One this long in which nothing crossed is not counted: the
    /// connection was gone, not slow.
    static let whole = 0.3
    /// Reports kept of how many pictures came, and pictures whose usual size counts.
    static let reports = 3, pictures = 120

    private struct Spell: Equatable { var ended: Double; var seconds: Double; var bytes: Int; var gone: Bool { bytes <= 0 && seconds > whole } }
    private var spells: [Spell] = []
    private var open: (at: Double, from: Int)?
    private var sizes: [Int] = []
    private var came: [Double?] = []

    static func == (a: LinkReading, b: LinkReading) -> Bool {
        a.spells == b.spells && a.open?.at == b.open?.at && a.open?.from == b.open?.from && a.sizes == b.sizes && a.came == b.came
    }

    /// A message was handed to the connection, or taken by it. `waiting`: bytes it has not taken; `reached`: how far into everything it was handed
    /// the device has acknowledged.
    mutating func note(waiting: Int, reached: Int, now: Double) {
        if let o = open {
            guard waiting <= 0 else { return }
            spells.append(Spell(ended: now, seconds: now - o.at, bytes: reached - o.from))
            open = nil
        } else if waiting > 0 {
            open = (now, reached)
        }
    }

    /// A picture was handed to the connection.
    mutating func sent(picture bytes: Int) {
        sizes.append(bytes)
        if sizes.count > Self.pictures { sizes.removeFirst(sizes.count - Self.pictures) }
    }

    /// The device's report of its second: how many pictures came, and how old the usual one was.
    mutating func reported(pictures: Int, usualMs: Int?) {
        let late = (usualMs ?? 0) > AutoBitrate.lateBy && !sizes.isEmpty
        came = (came + [late ? Double(pictures) * Double(sizes.reduce(0, +)) / Double(sizes.count) : nil]).suffix(Self.reports)
    }

    /// Closes a second: what the connection carried, nil where nothing waited long enough; and what came of late pictures, nil where none was late.
    mutating func close(reached: Int, now: Double) -> (carried: Int?, came: Int?) {
        if let o = open, now - o.at > Self.whole {
            spells.append(Spell(ended: now, seconds: now - o.at, bytes: reached - o.from))
            open = (now, reached)
        }
        spells.removeAll { now - $0.ended > Self.over || $0.gone }
        let seconds = spells.reduce(0) { $0 + $1.seconds }
        let full = seconds >= Self.needed ? Double(max(0, spells.reduce(0) { $0 + $1.bytes })) / seconds : nil
        func kbps(_ bytes: Double) -> Int { Int((bytes * 8 / 1000).rounded()) }
        return (full.map(kbps), came.compactMap { $0 }.max().map(kbps))
    }
}
