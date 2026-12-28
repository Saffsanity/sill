import Foundation
import Network

/// TEST ONLY: `SILL_TEST_LINK="down=1,delay=40,jitter=10,loss=2,seed=1"` on a --synthetic host that listens on loopback alone
/// (SILL_TEST_LOOPBACK=1): everything the host sends a device and hears from it crosses a made-up weak link first. Nothing of
/// this Mac's network is touched: the bytes wait inside the host, and go over loopback when the link would have delivered them.
/// Any other host ignores it with one line. docs/BUILD-AND-RUN.md has the commands, Tests/checks/test-link checks it.
///
/// What a relay in front of the host cannot show (Scripts/pacing/bottleneck.py, Scripts/sillrelay.py): their loopback sockets
/// hide 0.3 to 1 MB from the host, 5 to 16 s of a 0.5 Mbit/s link, and the host's rules for a slow device (HomePacing,
/// Backlog) go by what its connection has taken. Here "taken" comes from the link's own send buffer, whose size is said.
struct TestLinkShape: Equatable {
    /// Mbit/s to the device, and from it.
    var down: Double
    var up: Double
    /// Milliseconds: the round trip, half each way; and how much later than that, at most, a segment may arrive.
    var delay = 40.0
    var jitter = 0.0
    /// Percent of the segments lost, each way, from a run of numbers `seed` fixes.
    var loss = 0.0
    var seed: UInt64 = 1
    /// Bytes: what TCP takes from the host before the device acknowledged it (macOS's net.inet.tcp.sendspace), and what may
    /// wait in front of the slow link, as in a router, before more is dropped.
    var buffer = 131_072
    var queue = 262_144

    /// "key=value,…": `down` is needed, `up` is as `down` unless said; nil for anything else it does not know.
    init?(_ text: String) {
        var values: [String: Double] = [:]
        for part in text.split(separator: ",", omittingEmptySubsequences: false) {
            let pair = part.split(separator: "=", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            guard pair.count == 2, let range = Self.ranges[pair[0]], values[pair[0]] == nil,
                  let value = Double(pair[1]), range.contains(value) else { return nil }
            if Self.whole.contains(pair[0]), value != value.rounded() { return nil }
            values[pair[0]] = value
        }
        guard let down = values["down"] else { return nil }
        self.down = down
        up = values["up"] ?? down
        delay = values["delay"] ?? delay
        jitter = values["jitter"] ?? jitter
        loss = values["loss"] ?? loss
        seed = values["seed"].map { UInt64($0) } ?? seed
        buffer = values["buffer"].map { Int($0) } ?? buffer
        queue = values["queue"].map { Int($0) } ?? queue
    }

    private static let ranges: [String: ClosedRange<Double>] = [
        "down": 0.05...100, "up": 0.05...100, "delay": 0...5000, "jitter": 0...2000, "loss": 0...50, "seed": 0...1_000_000_000,
        "buffer": 16_384...16_777_216, "queue": 16_384...16_777_216,
    ]
    private static let whole: Set<String> = ["seed", "buffer", "queue"]

    /// What the environment asks of this host: the link, and the one line that says it, or says why there is none. `testHost`:
    /// --synthetic and not Sill.app itself (DoorPolicy.isTestHost); `loopback`: it listens on 127.0.0.1 alone.
    static func read(testHost: Bool, loopback: Bool, environment env: [String: String]) -> (shape: TestLinkShape?, line: String?) {
        guard let value = env["SILL_TEST_LINK"], !value.isEmpty else { return (nil, nil) }
        guard testHost else { return (nil, "SILL_TEST_LINK ignored: only a --synthetic host takes it.") }
        guard loopback else { return (nil, "SILL_TEST_LINK ignored: it needs SILL_TEST_LOOPBACK=1.") }
        guard let shape = TestLinkShape(value) else {
            return (nil, "SILL_TEST_LINK ignored: it takes down=MBPS and any of up, delay, jitter (ms), loss (percent), seed, buffer, queue (bytes).")
        }
        return (shape, shape.line)
    }

    var line: String {
        func n(_ v: Double) -> String { String(format: "%g", v) }
        return "Test link: \(n(down)) Mbit/s to each device and \(n(up)) from it, \(n(delay)) ms there and back, up to \(n(jitter)) ms late, "
            + "\(n(loss)) % lost (seed \(seed)), \(buffer / 1024) KB taken ahead, a queue of \(queue / 1024) KB (SILL_TEST_LINK)."
    }
}

/// One direction of the link, in virtual time and without a socket: bytes offered in, the same bytes delivered in order later.
/// A TCP connection over one slow hop, no more of it than decides when bytes arrive:
/// - segments of 1,448 bytes, 1,500 on the link, one after the other at its rate, then half the round trip and the jitter;
/// - a send buffer (`taken`: what the sender's TCP has accepted, `buffer` ahead of what is acknowledged) and a congestion
///   window (10 segments, doubled each round trip until the first loss, then CUBIC's numbers for a short path, RFC 9438: to 0.7
///   at a loss, once a round trip, and 0.53 of a segment more each round trip);
/// - loss: a segment crosses the link and never arrives, or finds the queue full. What came after it waits at the receiver, so
///   the device gets nothing until it is sent again: once a later one is acknowledged, or after two round trips (0.2 s at the
///   least) with nothing after it.
/// Left out: lost acknowledgements (the next one covers them), the handshake, two devices sharing one link.
struct TestLinkModel {
    static let segment = 1448
    static let overhead = 52
    static let firstWindow = 10.0
    static let shrink = 0.7
    static let growth = 0.53
    static let leastLate = 0.2

    private struct Piece { var from: Int; var to: Int }
    private struct Flying { let piece: Piece; let order: Int; let lost: Bool }
    private enum What { case arrives(Piece, Int), acknowledged(Int, Int), late(Int) }
    private struct Event { let at: Double; let what: What }

    private let rate: Double          // bytes a second
    private let half: Double, jitter: Double, loss: Double
    private let buffer: Int, queue: Int
    private var random: UInt64

    /// Offsets into everything offered: all of it, what is acknowledged without a gap, what the receiver has without a gap.
    private(set) var offered = 0
    private(set) var acknowledged = 0
    private(set) var delivered = 0
    /// What the sender's TCP has accepted.
    var taken: Int { min(offered, acknowledged + buffer) }
    /// Segments sent, and those of them sent again after a loss.
    private(set) var segments = 0
    private(set) var again = 0

    private var sentTo = 0
    private var flying: [Flying] = []
    private var missing: [Piece] = []         // lost, to send again, the first first
    private var ahead: [Piece] = []           // at the receiver, past a gap
    private var window = TestLinkModel.firstWindow
    private var threshold = Double.infinity
    private var shrunkUpTo = 0                // one loss in a round trip shrinks the window; the others of it do not
    private var free = 0.0                    // when the link is done with what it was given
    private var lastArrival = 0.0
    private var events: [Event] = []          // by time

    init(mbps: Double, delay: Double, jitter: Double, loss: Double, seed: UInt64, buffer: Int, queue: Int) {
        rate = mbps * 1_000_000 / 8
        half = delay / 2000
        self.jitter = jitter / 1000
        self.loss = loss / 100
        random = seed
        self.buffer = buffer
        self.queue = queue
    }

    /// When something happens next; nil when nothing is on its way.
    var next: Double? { events.first?.at }

    /// `bytes` more to carry, at `now`.
    mutating func offer(_ bytes: Int, at now: Double) {
        run(until: now)
        offered += bytes
        send(at: now)
    }

    /// Everything that happens up to and at `now`.
    mutating func run(until now: Double) {
        while let e = events.first, e.at <= now {
            events.removeFirst()
            switch e.what {
            case .arrives(let piece, let order): arrive(piece, order, at: e.at)
            case .acknowledged(let upTo, let order): acknowledge(upTo, order, at: e.at)
            case .late(let order):
                guard let i = flying.firstIndex(where: { $0.order == order }) else { continue }
                lose([flying.remove(at: i)])
                send(at: e.at)
            }
        }
    }

    private mutating func arrive(_ piece: Piece, _ order: Int, at now: Double) {
        ahead.insert(piece, at: ahead.firstIndex { $0.from > piece.from } ?? ahead.count)
        while let first = ahead.first, first.from <= delivered {
            delivered = max(delivered, first.to)
            ahead.removeFirst()
        }
        add(now + half + late(), .acknowledged(delivered, order))
    }

    private mutating func acknowledge(_ upTo: Int, _ order: Int, at now: Double) {
        let full = Double(flying.count) >= window.rounded(.down)
        flying.removeAll { $0.order == order }
        acknowledged = max(acknowledged, upTo)
        // Only a window that held the sender back grows, and none while a loss is being made good.
        if full, order > shrunkUpTo { window += window < threshold ? 1 : Self.growth / window }
        let lost = flying.filter { $0.lost && $0.order < order }
        if !lost.isEmpty {
            flying.removeAll { $0.lost && $0.order < order }
            lose(lost)
        }
        send(at: now)
    }

    private mutating func lose(_ lost: [Flying]) {
        for f in lost {
            missing.insert(f.piece, at: missing.firstIndex { $0.from > f.piece.from } ?? missing.count)
            guard f.order > shrunkUpTo else { continue }
            window = max(2, window * Self.shrink)
            threshold = window
            shrunkUpTo = segments
        }
    }

    /// Sends as long as the window and the send buffer allow.
    private mutating func send(at now: Double) {
        while Double(flying.count) < window.rounded(.down) {
            if !missing.isEmpty {
                again += 1
                transmit(missing.removeFirst(), at: now)
            } else if sentTo < taken {
                let piece = Piece(from: sentTo, to: min(sentTo + Self.segment, taken))
                sentTo = piece.to
                transmit(piece, at: now)
            } else {
                return
            }
        }
    }

    private mutating func transmit(_ piece: Piece, at now: Double) {
        segments += 1
        let order = segments
        let size = Double(piece.to - piece.from + Self.overhead)
        let start = max(free, now)
        let done = start + size / rate
        // A full queue drops it before the link; the air loses it after.
        let dropped = (start - now) * rate + size > Double(queue)
        if !dropped { free = done }
        let lost = dropped || (loss > 0 && draw() < loss)
        flying.append(Flying(piece: piece, order: order, lost: lost))
        if lost {
            add(now + max(Self.leastLate, 2 * (done + 2 * half - now)), .late(order))
        } else {
            lastArrival = max(lastArrival, done + half + late())
            add(lastArrival, .arrives(piece, order))
        }
    }

    private mutating func late() -> Double { jitter > 0 ? jitter * draw() : 0 }

    private mutating func add(_ at: Double, _ what: What) {
        var low = 0, high = events.count
        while low < high {
            let middle = (low + high) / 2
            if events[middle].at <= at { low = middle + 1 } else { high = middle }
        }
        events.insert(Event(at: at, what: what), at: low)
    }

    /// The next of the seed's numbers, 0 up to 1 (SplitMix64).
    private mutating func draw() -> Double {
        random &+= 0x9E37_79B9_7F4A_7C15
        var z = random
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return Double((z ^ (z >> 31)) >> 11) / Double(1 << 53)
    }
}

/// One device's connection behind the made-up link, both ways: `send` and `receive` are NWConnection's own, for StreamServer to
/// call instead. On the connection's queue throughout, and it calls nobody back inside a call.
final class TestLink {
    typealias Received = (Data?, NWConnection.ContentContext?, Bool, NWError?) -> Void
    private struct Message {
        let data: Data
        let start: Int          // where it begins in everything offered, after what TLS puts in front of it
        let end: Int
        var gone = 0            // bytes of it handed to loopback
        var completion: NWConnection.SendCompletion?
    }

    private let connection: NWConnection
    private let queue: DispatchQueue
    private var down: TestLinkModel
    private var up: TestLinkModel
    private var messages: [Message] = []
    private var untaken = 0                 // the first of `messages` TCP has not accepted whole
    private var coming = Data()             // read from the device, still on the link
    private var here = Data()               // …and across it
    private var read = 0                    // how much of what was offered up `here` has had
    private var wanted: (least: Int, most: Int, done: Received)?
    private var reading = false
    private var ended: (Bool, NWError?)?    // the device closed, or the connection failed
    private var soon = false
    private var timer: DispatchSourceTimer?
    /// How much of the device's own bytes may wait on the link before no more are read from loopback.
    private static let mostComing = 1 << 20

    init(_ shape: TestLinkShape, connection: NWConnection, queue: DispatchQueue) {
        self.connection = connection
        self.queue = queue
        down = TestLinkModel(mbps: shape.down, delay: shape.delay, jitter: shape.jitter, loss: shape.loss, seed: shape.seed,
                             buffer: shape.buffer, queue: shape.queue)
        up = TestLinkModel(mbps: shape.up, delay: shape.delay, jitter: shape.jitter, loss: shape.loss, seed: shape.seed &+ 1,
                           buffer: shape.buffer, queue: shape.queue)
    }

    deinit { timer?.cancel() }

    /// Bytes TCP accepted that the device has not acknowledged (NWProtocolTCP.Metadata.availableSendBuffer's place in
    /// StreamServer.reached).
    var unacknowledged: Int { down.taken - down.acknowledged }

    /// What crossed, for the log as the device leaves.
    var summary: String {
        "Test link: \(down.delivered) of \(down.offered) bytes had arrived; \(down.segments) segments, \(down.again) of them sent again."
    }

    /// `size`: its bytes as TLS puts them on the wire (StreamServer.wireBytes).
    func send(content data: Data, size: Int, completion: NWConnection.SendCompletion) {
        let start = down.offered + max(0, size - data.count)
        down.offer(max(size, data.count), at: Self.now)
        messages.append(Message(data: data, start: start, end: down.offered, completion: completion))
        stepSoon()
    }

    func receive(minimumIncompleteLength least: Int, maximumLength most: Int, completion: @escaping Received) {
        wanted = (least, most, completion)
        readMore()
        stepSoon()
    }

    private static var now: Double { ProcessInfo.processInfo.systemUptime }

    private func readMore() {
        guard !reading, ended == nil, coming.count < Self.mostComing else { return }
        reading = true
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, done, error in
            guard let self else { return }
            self.reading = false
            if let data, !data.isEmpty {
                self.coming.append(data)
                self.up.offer(data.count, at: Self.now)
            }
            if done || error != nil { self.ended = (done, error) }
            self.readMore()
            self.stepSoon()
        }
    }

    private func stepSoon() {
        guard !soon else { return }
        soon = true
        queue.async { [weak self] in
            guard let self else { return }
            self.soon = false
            self.step()
        }
    }

    /// Whatever the link has done by now: bytes to the device, sends taken, bytes from it.
    private func step() {
        switch connection.state {
        case .cancelled, .failed: return close()
        default: break
        }
        let now = Self.now
        down.run(until: now)
        up.run(until: now)

        var out = Data()
        var crossed = 0
        for i in messages.indices {
            let m = messages[i]
            let there = min(m.data.count, down.delivered - m.start)
            guard there > m.gone || down.delivered >= m.end else { break }
            if there > m.gone { out.append(m.data.subdata(in: (m.data.startIndex + m.gone)..<(m.data.startIndex + there))) }
            messages[i].gone = max(m.gone, there)
            if down.delivered >= m.end { crossed += 1 }
        }
        if !out.isEmpty { connection.send(content: out, completion: .contentProcessed { _ in }) }
        var done: [NWConnection.SendCompletion] = []
        while untaken < messages.count, messages[untaken].end <= down.taken {
            if let c = messages[untaken].completion { done.append(c) }
            messages[untaken].completion = nil
            untaken += 1
        }
        messages.removeFirst(crossed)       // whatever has crossed was taken before
        untaken -= crossed

        let more = up.delivered - read
        if more > 0 {
            here.append(coming.prefix(more))
            coming = Data(coming.dropFirst(more))
            read = up.delivered
            readMore()
        }
        for case .contentProcessed(let taken) in done { taken(nil) }
        serve()
        wake()
    }

    /// The bytes the server waits for, or the connection's end once everything before it is across.
    private func serve() {
        guard let w = wanted else { return }
        let end = coming.isEmpty ? ended : nil
        guard here.count >= w.least || end != nil else { return }
        wanted = nil
        let data = Data(here.prefix(w.most))
        here = Data(here.dropFirst(data.count))
        let last = here.isEmpty ? end : nil
        w.done(data.isEmpty ? nil : data, nil, last?.0 ?? false, last?.1)
        if wanted != nil { stepSoon() }
    }

    /// As NWConnection does once it is cancelled: every send and the read still waiting fail.
    private func close() {
        timer?.cancel(); timer = nil
        let waiting = messages.compactMap(\.completion)
        messages = []; untaken = 0
        coming = Data(); here = Data()
        for case .contentProcessed(let taken) in waiting { taken(.posix(.ECANCELED)) }
        if let w = wanted {
            wanted = nil
            w.done(nil, nil, false, .posix(.ECANCELED))
        }
    }

    private func wake() {
        guard let next = [down.next, up.next].compactMap({ $0 }).min() else { return }
        let t = timer ?? {
            let t = DispatchSource.makeTimerSource(flags: .strict, queue: queue)
            t.setEventHandler { [weak self] in self?.step() }
            t.schedule(deadline: .distantFuture)
            t.resume()
            timer = t
            return t
        }()
        t.schedule(deadline: .now() + max(0, next - Self.now), leeway: .nanoseconds(0))
    }
}
