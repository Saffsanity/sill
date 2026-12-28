import Foundation
import Network

setvbuf(stdout, nil, _IOLBF, 0)
var failures = 0
var held: [Any] = []       // what a pair of connections needs to live
func check(_ what: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("ok   \(what)") } else { failures += 1; print("FAIL \(what) \(detail())") }
}

// MARK: What it may say, and who may have it

typealias S = TestLinkShape
let plain = S("down=1")
check("down alone: up the same, 40 ms, no jitter, no loss, seed 1, macOS's 128 KB, a 256 KB queue",
      plain.map { $0.down == 1 && $0.up == 1 && $0.delay == 40 && $0.jitter == 0 && $0.loss == 0 && $0.seed == 1 && $0.buffer == 131_072 && $0.queue == 262_144 } ?? false)
check("up is as down unless said", S("down=3")?.up == 3)
let all = S("down=0.5,up=0.25,delay=80,jitter=10,loss=2,seed=7,buffer=65536,queue=32768")
check("every key", all.map { $0.down == 0.5 && $0.up == 0.25 && $0.delay == 80 && $0.jitter == 10 && $0.loss == 2 && $0.seed == 7 && $0.buffer == 65_536 && $0.queue == 32_768 } ?? false)
check("spaces around a key and a value", S("down = 1, loss = 2") == S("down=1,loss=2") && S("down = 1") != nil)
for bad in ["", "1", "loss=2", "down=", "down=0", "down=-1", "down=101", "down=nan", "down=1,loss=51", "down=1,loss=-1", "down=1,delay=5001", "down=1,jitter=-1",
            "down=1,seed=1.5", "down=1,buffer=100", "down=1,queue=99999999", "down=1,down=2", "down=1,speed=2", "down=1,", "down=1=2"] {
    check("refused: \"\(bad)\"", S(bad) == nil)
}
let asked = ["SILL_TEST_LINK": "down=1,loss=2"]
func read(_ testHost: Bool, _ loopback: Bool, _ env: [String: String]) -> (shape: S?, line: String?) { S.read(testHost: testHost, loopback: loopback, environment: env) }
check("nothing asked: no link and no line", read(true, true, [:]).shape == nil && read(true, true, [:]).line == nil && read(false, false, ["SILL_TEST_LINK": ""]).line == nil)
check("a synthetic host on loopback has it, and says so",
      read(true, true, asked).shape == S("down=1,loss=2")
      && read(true, true, asked).line == "Test link: 1 Mbit/s to each device and 1 from it, 40 ms there and back, up to 0 ms late, 2 % lost (seed 1), 128 KB taken ahead, a queue of 256 KB (SILL_TEST_LINK).",
      read(true, true, asked).line ?? "nil")
check("no other host has it", read(false, true, asked).shape == nil && read(false, true, asked).line == "SILL_TEST_LINK ignored: only a --synthetic host takes it."
      && read(false, false, asked).shape == nil)
check("nor one that listens on every interface", read(true, false, asked).shape == nil && read(true, false, asked).line == "SILL_TEST_LINK ignored: it needs SILL_TEST_LOOPBACK=1.")
check("a text it cannot read: none, one line", read(true, true, ["SILL_TEST_LINK": "fast"]).shape == nil && (read(true, true, ["SILL_TEST_LINK": "fast"]).line ?? "").hasPrefix("SILL_TEST_LINK ignored: it takes down="))

// MARK: The link, in virtual time

func link(_ text: String) -> TestLinkModel {
    let s = S(text)!
    return TestLinkModel(mbps: s.down, delay: s.delay, jitter: s.jitter, loss: s.loss, seed: s.seed, buffer: s.buffer, queue: s.queue)
}
/// Runs it dry: each step's time and how much had arrived.
func drain(_ m: inout TestLinkModel, until end: Double = 100_000) -> [(at: Double, delivered: Int)] {
    var out: [(Double, Int)] = []
    while let t = m.next, t <= end { m.run(until: t); out.append((t, m.delivered)) }
    return out
}
func near(_ a: Double, _ b: Double, _ by: Double) -> Bool { abs(a - b) <= by }

do {
    var m = link("down=1,delay=40")
    m.offer(144_800, at: 0)                      // 100 segments: 150,000 bytes with their headers
    let steps = drain(&m)
    let whole = steps.first { $0.delivered == 144_800 }!.at
    check("100 segments at 1 Mbit/s: 1.2 s and half the round trip", near(whole, 1.22, 0.001), "\(whole)")
    check("the first one: 12 ms and half the round trip", near(steps[0].at, 0.032, 1e-6) && steps[0].delivered == 1448, "\(steps[0])")
    check("nothing lost, nothing sent again", m.segments == 100 && m.again == 0 && m.acknowledged == 144_800 && m.next == nil)
}
do {
    var m = link("down=100,delay=200")
    m.offer(1448 * 30, at: 0)
    let steps = drain(&m)
    let after = { (t: Double) in steps.last { $0.at <= t }?.delivered ?? 0 }
    check("a long path: 10 segments in the first round trip, 20 in the next", after(0.19) == 14_480 && after(0.35) == 43_440 && steps.last { $0.delivered < 43_440 }!.at > 0.3, "\(after(0.19)) \(after(0.35))")
}
do {
    var m = link("down=1,delay=40")
    m.offer(1_000_000, at: 0)
    check("the send buffer accepts 128 KB at once", m.taken == 131_072 && m.delivered == 0)
    m.run(until: 1)
    check("…and as much more as was acknowledged", m.acknowledged > 100_000 && m.taken == m.acknowledged + 131_072, "\(m.acknowledged) \(m.taken)")
    var small = link("down=1,delay=40,buffer=16384")
    small.offer(1_000_000, at: 0)
    check("a smaller one less", small.taken == 16_384)
    let whole = drain(&m).first { $0.delivered == 1_000_000 }!.at
    check("1 MB at 1 Mbit/s: 8.3 s, the headers counted", near(whole, 8.31, 0.02), "\(whole)")
}
do {
    var m = link("down=2,delay=100,jitter=50")
    var early = 0, late = 0.0
    for i in 0..<200 {                             // one segment at a time, so each one's own lateness shows
        let t = Double(i)
        m.offer(1448, at: t)
        var at = 0.0
        while m.delivered < (i + 1) * 1448 { at = m.next!; m.run(until: at) }
        let over = at - t - 0.056
        if over < -1e-9 { early += 1 }
        late = max(late, over)
    }
    check("jitter: never early, up to 50 ms late", early == 0 && late > 0.045 && late <= 0.05, "\(early) \(late)")
    var one = link("down=20,delay=40,jitter=30")
    one.offer(1_000_000, at: 0)
    let steps = drain(&one)
    check("…and nothing out of order for it, nothing sent again", zip(steps, steps.dropFirst()).allSatisfy { $0.delivered <= $1.delivered } && one.again == 0 && one.delivered == 1_000_000)
}
do {
    func trace(_ seed: Int) -> [Int] {
        var m = link("down=2,delay=40,jitter=5,loss=2,seed=\(seed)")
        m.offer(500_000, at: 0)
        return drain(&m).map { $0.delivered }
    }
    check("the same seed, the same run", trace(3) == trace(3))
    check("another seed, another run", trace(3) != trace(4))
}
do {
    var m = link("down=2,delay=40,loss=2,seed=5")
    m.offer(14_480_000, at: 0)                    // 10,000 segments
    let steps = drain(&m)
    check("2 % lost: about 2 % sent again, every byte there", m.delivered == 14_480_000 && (150...260).contains(m.again) && m.segments == 10_000 + m.again, "\(m.again) of \(m.segments)")
    var still = 0.0, last = 0.0, had = 0
    for s in steps where s.delivered > had { still = max(still, s.at - last); last = s.at; had = s.delivered }
    check("a loss holds back what follows it, a round trip or more", still > 0.045, "\(still)")
    let mbps = 14_480_000 * 8 / steps.first { $0.delivered == 14_480_000 }!.at / 1e6
    check("2 Mbit/s at 40 ms with 2 % lost still carries most of its rate", mbps > 1.2 && mbps < 1.95, "\(mbps)")
}
do {
    var m = link("down=50,delay=40,loss=2,seed=5")
    m.offer(5_000_000, at: 0)
    let mbps = 5_000_000 * 8 / drain(&m).first { $0.delivered == 5_000_000 }!.at / 1e6
    check("a fast path that loses 2 % carries what TCP's window leaves it, 1.5 to 5 Mbit/s", mbps > 1.5 && mbps < 5, "\(mbps)")
}
do {
    var on = 0, off = 0, wrong = 0
    for seed in 1...200 {
        var m = link("down=1,delay=40,loss=50,seed=\(seed)")
        m.offer(100, at: 0)
        let at = drain(&m).first { $0.delivered == 100 }!.at
        if m.again == 0 { on += 1; if !near(at, 0.0212, 0.001) { wrong += 1 } }
        else { off += 1; if at < 0.2 * Double(m.again) + 0.02 { wrong += 1 } }
    }
    check("a loss with nothing after it: sent again 0.2 s later at the least", wrong == 0 && on > 70 && off > 70, "\(on) \(off) \(wrong)")
}
do {
    var wrong = 0, held = 0
    for seed in 1...200 {                          // eight segments, some lost: nothing is there whole while one is still to come
        var m = link("down=5,delay=40,loss=15,seed=\(seed)")
        m.offer(8 * 1448, at: 0)
        var whole: Int?
        while let t = m.next { m.run(until: t); if whole == nil, m.delivered == 8 * 1448 { whole = m.again } }
        if m.again > 0 { held += 1 }
        if whole != m.again { wrong += 1 }
    }
    check("what is past a gap waits for what fills it", wrong == 0 && held > 100, "\(wrong) of \(held)")
}
do {
    var m = link("down=1,delay=40,buffer=1048576,queue=16384")
    m.offer(2_000_000, at: 0)
    let at = drain(&m).first { $0.delivered == 2_000_000 }!.at
    check("a short queue overflows: sent again, all there, the link still mostly busy", m.again > 0 && 2_000_000 * 8 / at / 1e6 > 0.7, "\(m.again) \(at)")
    var roomy = link("down=1,delay=40,buffer=131072,queue=262144")
    roomy.offer(2_000_000, at: 0)
    _ = drain(&roomy)
    check("a queue longer than the send buffer never does", roomy.again == 0)
}
do {
    var m = link("down=1,delay=0")
    for i in 0..<100 { m.offer(48, at: Double(i)) }
    check("a small message costs its headers too: 100 bytes, 0.8 ms", { var x = link("down=1,delay=0"); x.offer(48, at: 0); return near(x.next!, 0.0008, 1e-9) }())
    m.run(until: 100)
    check("an idle link is ready at once: a hundred of them, one a second", m.delivered == 4800 && m.segments == 100)
}
do {
    var wrong = "", x: UInt64 = 99
    func pick(_ n: Int) -> Int { x = x &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407; return Int(x >> 33) % n }
    for run in 0..<300 where wrong.isEmpty {
        var m = link("down=\(Double(pick(400) + 5) / 100),delay=\(pick(300)),jitter=\(pick(40)),loss=\(pick(20)),seed=\(run),buffer=\(16_384 + pick(300_000)),queue=\(16_384 + pick(300_000))")
        var t = 0.0, given = 0
        for _ in 0..<40 {
            t += Double(pick(1000)) / 2000
            let n = 1 + pick(60_000)
            let before = m.delivered
            m.offer(n, at: t); given += n
            if m.delivered < before || m.delivered > m.taken || m.acknowledged > m.delivered || m.taken > m.offered || m.offered != given { wrong = "run \(run) at \(t)" }
        }
        _ = drain(&m)
        if m.delivered != given || m.acknowledged != given || m.next != nil { wrong = "run \(run): \(m.delivered) of \(given)" }
    }
    check("300 random loads: everything arrives, once, and never more than was sent", wrong.isEmpty, wrong)
}

// MARK: Two connections on 127.0.0.1

func bytes(_ n: Int, _ seed: Int) -> Data { Data((0..<n).map { UInt8(truncatingIfNeeded: ($0 &* 31) ^ ($0 >> 8) ^ seed) }) }
let queue = DispatchQueue(label: "link")
let shape = S("down=8,up=2,delay=60,jitter=10,loss=2,seed=3")!
/// A pair on loopback, the server's end behind the link: (the link, its connection, the device's end).
func pair(_ body: @escaping (TestLink, NWConnection, NWConnection) -> Void) -> NWListener {
    let p = NWParameters.tcp
    p.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
    let l = try! NWListener(using: p)
    var device: NWConnection!
    l.newConnectionHandler = { c in
        c.start(queue: queue)
        body(TestLink(shape, connection: c, queue: queue), c, device)
    }
    l.stateUpdateHandler = { s in
        guard case .ready = s else { return }
        device = NWConnection(host: "127.0.0.1", port: l.port!, using: .tcp)
        device.start(queue: queue)
    }
    l.start(queue: queue)
    return l
}
func uptime() -> Double { ProcessInfo.processInfo.systemUptime }
func readAll(_ c: NWConnection, into: @escaping (Data) -> Void) {
    c.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { d, _, done, e in
        if let d { into(d) }
        if !done, e == nil { readAll(c, into: into) }
    }
}
do {
    let finished = DispatchSemaphore(value: 0)
    let messages = (0..<30).map { bytes(200 + $0 * 700, $0) }
    let sent = messages.reduce(Data(), +), up = bytes(30_000, 9)
    var got = Data(), took: [Int] = [], began = 0.0, tookAll = 0.0, whole = 0.0, most = 0
    var heard = Data(), firstHeard = 0.0, wholeHeard = 0.0, sizes: [Int] = [], ended = false, afterEnd = 0
    let l = pair { link, server, device in
        held = [link, server, device]
        began = uptime()
        for (i, m) in messages.enumerated() {
            link.send(content: m, size: m.count + 22, completion: .contentProcessed { e in
                if e == nil { took.append(i) }
                if took.count == messages.count { tookAll = uptime() }
            })
        }
        most = link.unacknowledged
        check("the calls themselves call nobody back", took.isEmpty)
        func next(_ n: Int) {
            link.receive(minimumIncompleteLength: n, maximumLength: n) { d, _, done, e in
                guard let d else { ended = done || e != nil; afterEnd = heard.count; finished.signal(); return }
                if heard.isEmpty { firstHeard = uptime() }
                heard.append(d); sizes.append(d.count)
                if heard.count == up.count { wholeHeard = uptime() }
                next(min(1000, max(1, up.count - heard.count)))
            }
        }
        next(1000)
        device.send(content: up, completion: .contentProcessed { _ in })
        readAll(device) { d in
            got.append(d)
            if got.count == sent.count { whole = uptime(); device.send(content: nil, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { _ in }) }
        }
    }
    let inTime = finished.wait(timeout: .now() + 20) == .success
    queue.sync {
        check("every byte to the device, in order", inTime && got == sent, "\(got.count) of \(sent.count)")
        check("every byte from it, in order, in the reads asked for", heard == up && sizes.allSatisfy { $0 == 1000 }, "\(heard.count) of \(up.count)")
        // 311,160 bytes and their headers at 8 Mbit/s: 0.32 s, and 30 ms of the round trip; 30,000 at 2: 0.12 s and 30 ms.
        check("no sooner than the link brings them", whole - began >= 0.34 && firstHeard - began >= 0.03 && wholeHeard - began >= 0.15, "\(whole - began) \(firstHeard - began) \(wholeHeard - began)")
        check("sends are taken in order, the last before it has arrived", took == Array(0..<30) && tookAll < whole && tookAll > began + 0.1, "\(took) \(tookAll - began)")
        check("no more is unacknowledged than the send buffer holds", most == 131_072, "\(most)")
        check("the device's end is told after its last byte", ended && afterEnd == up.count)
    }
    l.cancel(); held = []
}
do {
    let finished = DispatchSemaphore(value: 0), up = bytes(30_000, 4)
    var heard = Data(), told = 0
    let l = pair { link, server, device in         // the device says all it has and closes at once
        held = [link, server, device]
        func next() {
            link.receive(minimumIncompleteLength: 1, maximumLength: 1000) { d, _, done, e in
                if let d { heard.append(d) }
                if done || e != nil { told = heard.count; finished.signal() } else { next() }
            }
        }
        next()
        device.send(content: up, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { _ in })
    }
    let inTime = finished.wait(timeout: .now() + 10) == .success
    queue.sync { check("a device that closes at once is heard to its last byte first", inTime && heard == up && told == up.count, "\(told) of \(up.count)") }
    l.cancel(); held = []
}
do {
    let finished = DispatchSemaphore(value: 0)
    var failed = 0, taken = 0, read = 0
    let l = pair { link, server, device in
        held = [link, server, device]
        for i in 0..<10 {
            link.send(content: bytes(100_000, i), size: 100_022, completion: .contentProcessed { e in if e == nil { taken += 1 } else { failed += 1 } })
        }
        link.receive(minimumIncompleteLength: 14, maximumLength: 14) { d, _, done, e in if d == nil, done || e != nil { read += 1 } }
        queue.asyncAfter(deadline: .now() + 0.2) { server.cancel() }
        queue.asyncAfter(deadline: .now() + 0.6) {
            link.receive(minimumIncompleteLength: 14, maximumLength: 14) { d, _, done, e in if d == nil, done || e != nil { read += 1 } }
        }
        queue.asyncAfter(deadline: .now() + 1) { finished.signal() }
    }
    _ = finished.wait(timeout: .now() + 10)
    queue.sync { check("a cancelled connection ends every send still waiting, the read, and a read asked for after it, each once", taken >= 1 && taken + failed == 10 && failed >= 1 && read == 2, "\(taken) taken, \(failed) failed, \(read) read") }
    l.cancel(); held = []
}

// MARK: Where it stands in the host

func text(_ path: String) -> String {
    guard let t = try? String(contentsOfFile: path, encoding: .utf8) else { print("FAIL cannot read \(path)"); exit(1) }
    return t
}
let server = text("Sources/SillHost/StreamServer.swift"), coordinator = text("Sources/SillHost/StreamCoordinator.swift")
func body(_ head: String, _ end: String = "\n    }\n") -> String {
    guard let r = server.range(of: head) else { return "" }
    let rest = server[r.lowerBound...]
    return String(rest[..<(rest.range(of: end)?.upperBound ?? rest.endIndex)])
}
func times(_ t: String, _ p: String) -> Int { t.components(separatedBy: p).count - 1 }
check("wiring: no send to a served device passes the link by", !server.contains("client.connection.send(") && times(server, "client.send(content:") >= 8)
check("wiring: both of the server's reads go through it", body("    private func receiveLoop(").contains("client.receive(minimumIncompleteLength: StreamMessage.headerLength")
      && body("    private func readPayload(").contains("client.receive(minimumIncompleteLength: want") && !body("    private func receiveLoop(").contains(" c.receive("))
check("wiring: without a link they are the connection's own", server.contains("guard let weakLink else { connection.send(content: data, completion: completion); return }"))
check("wiring: what a device acknowledged is the link's count", body("    private func reached(").contains("if let link = client.weakLink { return client.handed - client.pendingBytes - link.unacknowledged }"))
check("wiring: a goodbye waits its turn on the link", body("    private static func sayGoodbye(").contains("if let link { link.send("))
check("wiring: every registered device gets one", body("    private func register(").contains("if let weakLink { client.weakLink = TestLink(weakLink, connection: client.connection, queue: queue) }"))
check("wiring: the coordinator asks the rule, by the server's own word for loopback",
      coordinator.contains("let weak = TestLinkShape.read(testHost: server.isTestHost, loopback: server.loopbackOnly, environment: env)\n        server.weakLink = weak.shape")
      && times(coordinator, "weakLink") == 1)

print(failures == 0 ? "test-link: all passed" : "test-link: \(failures) FAILED")
exit(failures == 0 ? 0 : 1)
