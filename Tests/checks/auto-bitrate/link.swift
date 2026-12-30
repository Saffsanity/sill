// One device on a made-up connection, in virtual time: the host's own pacing (HomePacing and Requests; away a copy of StreamServer.paceRemote),
// its link judge, the reading and the rule, and pictures of the size an encoder would make. No encoder, no socket, no clock: the same every run.
import Foundation

/// The connection: bytes offered, taken by its send buffer, acknowledged, and arrived.
protocol Wire: AnyObject {
    func offer(_ bytes: Int, at t: Double)
    func run(until t: Double)
    var taken: Int { get }
    var acknowledged: Int { get }
    var arrived: Int { get }
}

/// The link of SILL_TEST_LINK (TestLinkModel): a TCP connection over one slow hop, with loss and jitter.
final class Shaped: Wire {
    var model: TestLinkModel
    init(_ words: String) {
        let s = TestLinkShape(words)!
        model = TestLinkModel(mbps: s.down, delay: s.delay, jitter: s.jitter, loss: s.loss, seed: s.seed, buffer: s.buffer, queue: s.queue)
    }
    func offer(_ bytes: Int, at t: Double) { model.offer(bytes, at: t) }
    func run(until t: Double) { model.run(until: t) }
    var taken: Int { model.taken }
    var acknowledged: Int { model.acknowledged }
    var arrived: Int { model.delivered }
}

/// A plain pipe whose speed changes: 40 ms there and back, `ahead` bytes taken before they are acknowledged. `relay`: something on the way that acknowledges for the device and
/// holds this many bytes in front of the slow part, as a VPN's box does.
final class Pipe: Wire {
    let speed: (Double) -> Double       // Mbit/s at a time
    let relay: Int?, ahead: Int
    private var offered = 0, crossed = 0.0, last = 0.0
    private var past: [(t: Double, n: Int)] = [], head = 0
    private(set) var acknowledged = 0, arrived = 0
    init(relay: Int? = nil, ahead: Int = 131_072, _ speed: @escaping (Double) -> Double) { self.relay = relay; self.ahead = ahead; self.speed = speed }
    var taken: Int { min(offered, acknowledged + ahead) }
    func offer(_ bytes: Int, at t: Double) { offered += bytes }
    func run(until t: Double) {
        while last + 0.001 <= t + 1e-9 {
            last += 0.001
            let there = relay == nil ? taken : acknowledged
            crossed = min(Double(there), crossed + speed(last) * 1e6 / 8 * 0.001)
            past.append((last, Int(crossed)))
            while past[head].t < last - 0.04 { head += 1 }
            if relay == nil { acknowledged = max(acknowledged, past[head].n) } else { acknowledged = max(acknowledged, min(taken, Int(crossed) + relay!)) }
            arrived = past[max(head, past.count - 21)].n
        }
        if head > 10_000 { past.removeFirst(head); head = 0 }
    }
}

/// A Quality as the encoder made it for the plan's runs: its bits a second at 60 fps, and a keyframe's bytes at each (kbit/s: bytes).
struct Kind {
    let bits: Int, away: Bool, keys: [(Double, Double)]
    static let balanced = Kind(bits: 15_000_000, away: false, keys: [(1000, 28_930), (4000, 88_974), (15_000, 250_000)])
    static let low = Kind(bits: 4_000_000, away: true, keys: [(500, 92_986), (1000, 97_738), (2000, 118_778), (4000, 150_000)])
    func keyframe(_ bits: Double) -> Int {
        let q = bits / 1000
        guard let hi = keys.first(where: { $0.0 >= q }) else { return Int(keys.last!.1) }
        guard let lo = keys.last(where: { $0.0 < q }) else { return Int(hi.1) }
        return Int(lo.1 + (hi.1 - lo.1) * (log(q) - log(lo.0)) / (log(hi.0) - log(lo.0)))
    }
}

final class Run {
    struct Message { let end: Int; let bytes: Int; let frame: Bool; let key: Bool; let stamp: Double }
    let wire: Wire, kind: Kind, fps: Int
    /// The share of its bits the picture fills at a time: 1 while all of it moves.
    let motion: (Double) -> Double
    var rule: AutoBitrate?
    var reading = LinkReading(), steps: [(t: Double, move: AutoBitrate.Move)] = [], bitsAt: [Int] = []
    var shown: [(t: Double, age: Double)] = []

    private var offered = 0, pending = 0, inflight = 0, frames = 0
    private var untaken: [Message] = [], uTaken = 0, uCame = 0
    private var needs = true, first = true, wanted = true
    private var pacing = HomePacing(), requests = HomePacing.Requests(), times = Backlog.FrameTimes()
    private var ask = true, lastKey = -100.0, asked = -100.0
    private var remoteFloor = 0, remoteKeys = 0, remoteKeyBytes = 0
    private var sent = 0, withheld = 0, took = 0
    private var from = 0.0, to = 0.0, since = 0.0, quietUntil = 0.0, keyBytes = 0
    private var reached = 0
    private var gotAges: [Double] = [], gotRtts: [Double] = [], usual: Int?

    init(_ wire: Wire, _ kind: Kind, fps: Int = 60, auto: Bool, motion: @escaping (Double) -> Double = { _ in 1 }) {
        self.wire = wire; self.kind = kind; self.fps = fps; self.motion = motion
        let top = kind.bits * fps / 60
        if auto { rule = AutoBitrate(top: top) }
        from = Double(top); to = from
    }

    /// The encoder's data moves to a new average in a straight line over half a second (the hardware's took 0.5 s down from 15 to 5).
    private func bits(_ t: Double) -> Double { from + (to - from) * min(1, (t - since) / 0.5) }

    private func hand(_ bytes: Int, _ t: Double, frame: Bool = false, key: Bool = false) {
        offered += bytes; pending += bytes; inflight += 1
        wire.offer(bytes, at: t)
        untaken.append(Message(end: offered, bytes: bytes, frame: frame, key: key, stamp: t))
        if frame {
            frames += 1; sent += 1
            times.handed(at: t, keyframe: key)
            if key { if kind.away { remoteKeys += 1; remoteKeyBytes += bytes } else { pacing.keyframeSent(bytes: bytes) } }
            reading.sent(picture: bytes)
        }
        reading.note(waiting: pending, reached: wire.acknowledged, now: t)
    }

    private func settle(_ t: Double) {
        wire.run(until: t)
        while uTaken < untaken.count, untaken[uTaken].end <= wire.taken {
            let m = untaken[uTaken]; uTaken += 1
            pending -= m.bytes; inflight -= 1; took += m.bytes
            if kind.away {
                if m.key { remoteKeys -= 1; remoteKeyBytes -= m.bytes; if remoteKeys == 0 { remoteFloor = pending } }
            } else {
                pacing.bytesTaken(pendingBytes: pending)
                if m.key { pacing.keyframeTaken(bytes: m.bytes, pendingBytes: pending) }
            }
            if m.frame { frames -= 1; times.taken(at: t) }
            reading.note(waiting: pending, reached: wire.acknowledged, now: t)
        }
        while uCame < untaken.count, untaken[uCame].end <= wire.arrived {
            let m = untaken[uCame]; uCame += 1
            if m.frame { shown.append((t, t - m.stamp)); gotAges.append(t - m.stamp) } else if m.bytes == 22 { gotRtts.append(t - m.stamp + 0.02) }
        }
        if uCame > 5000 { untaken.removeFirst(uCame); uTaken -= uCame; uCame = 0 }
    }

    private func frame(_ t: Double) {
        if t < quietUntil { return }        // nothing is encoded
        let key = ask || t - lastKey >= 4
        ask = false
        let q = bits(t) * motion(t) * 60 / Double(fps)
        let bytes = key ? kind.keyframe(q) : Int(q / 8 / 60)
        if key { lastKey = t; keyBytes = bytes; requests.recordKeyframe(now: t) }
        if kind.away { return remote(key, bytes, t) }
        let may = requests.due(now: t, oneOff: pacing.asksSoon)
        switch pacing.decide(isKeyframe: key, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first, inflight: inflight,
                             inflightFrames: frames, pendingBytes: pending, mayAskKeyframe: may, now: t, lateWait: times.lateWait(now: t)) {
        case .send(let sets):
            if sets { hand(100, t) }
            hand(bytes, t, frame: true, key: key)
        case .drop: withheld += 1
        case .waitKey(let counted, let asks):
            if counted { withheld += 1 }
            if asks { requests.recordRequest(now: t); ask = true }
        }
    }

    /// StreamServer.paceRemote, its numbers with it.
    private func remote(_ key: Bool, _ bytes: Int, _ t: Double) {
        remoteFloor = min(remoteFloor, pending)
        if needs {
            guard key else {
                if !first { withheld += 1 }
                if wanted, pending <= 16_384, t - asked >= 2 { asked = t; wanted = false; ask = true }
                return
            }
            guard first || pending <= 262_144 else { withheld += 1; wanted = true; return }
            hand(100, t)
            needs = false; first = false
        } else if remoteKeys > 0 ? pending - remoteKeyBytes > 524_288 : pending > max(262_144, remoteFloor + 131_072) {
            withheld += 1; needs = true; wanted = true
            return
        }
        hand(bytes, t, frame: true, key: key)
    }

    private func second(_ t: Double) {
        let s = LinkJudge.Second(sent: sent, withheld: withheld, taken: took, waiting: pending, heard: true)
        sent = 0; withheld = 0; took = 0
        // The device's report of the second before, 20 ms late.
        usual = gotAges.isEmpty ? nil : AutoBitrate.usual(ageMs: ms(gotAges), rttMs: gotRtts.isEmpty ? -1 : ms(gotRtts))
        reading.reported(pictures: gotAges.count, usualMs: usual)
        gotAges = []; gotRtts = []
        let read = reading.close(reached: wire.acknowledged, now: t)
        if rule != nil, let move = rule!.close(.init(link: s, ageMs: usual, carriedKbps: read.carried, cameKbps: read.came, queued: offered - wire.acknowledged, crossed: wire.acknowledged > reached),
                                               load: .init(fps: fps, keyframe: keyBytes, running: rule!.bits)) {
            steps.append((t, move))
            from = bits(t); to = Double(move.to); since = t
            quietUntil = t + move.pause
        }
        reached = wire.acknowledged
        bitsAt.append(rule?.bits ?? Int(to))
        // A still window's keyframe is asked for here (the sweep).
        if !kind.away, pacing.canAskOnSweep(needsKeyframe: needs, awaitingFirstKeyframe: first, inflightFrames: frames, pendingBytes: pending),
           requests.due(now: t, oneOff: pacing.asksSoon) { requests.recordRequest(now: t); pacing.requested(); ask = true }
    }

    private func ms(_ x: [Double]) -> Int { Int((x.sorted()[x.count / 2] * 1000).rounded()) }

    @discardableResult
    func run(_ seconds: Int) -> Run {
        var last = -1
        // At home the icons go as a device connects, and thumbnails then and every 6 s; away they wait for the picture (CatalogHold).
        if !kind.away { for _ in 0..<119 { hand(6_000, 0) } }
        for i in 0..<(seconds * 1000) {
            let t = Double(i) / 1000
            settle(t)
            let f = i * fps / 1000
            if f > last { last = f; if motion(t) > 0 { frame(t) } }
            if i % 250 == 0 { hand(22, t) }
            if i % 6000 == 0, !kind.away { for _ in 0..<11 { hand(8_000, t) } }
            if i % 1000 == 0, i > 0 { second(t) }
        }
        return self
    }

    /// Pictures shown a second, and how old the usual one was, from second `a` to `b`.
    func fps(_ a: Double, _ b: Double) -> Double { Double(shown.filter { $0.t >= a && $0.t < b }.count) / (b - a) }
    func age(_ a: Double, _ b: Double) -> Int { let x = shown.filter { $0.t >= a && $0.t < b }.map(\.age); return x.isEmpty ? 99_999 : ms(x) }
    func mbps(_ a: Int, _ b: Int) -> String {
        let x = bitsAt[a..<b]
        func n(_ v: Int) -> String { String(format: "%.2f", Double(v) / 1e6) }
        return x.min() == x.max() ? n(x.min()!) : "\(n(x.min()!)) to \(n(x.max()!))"
    }
}
