// Tests/checks/tls-hello, its live half: TLSGroupObserver (the framer below TLS) and RemoteTLS on
// loopback, docs/post-quantum-plan.md step 1, compiled with Sources/StreamProtocol/*.swift, util.swift
// and relay.swift (run.sh):
//
//   Tests/checks/tls-hello/build.sh live ROOT OUT [a replacement source…]   (as main.swift), then OUT DATA
//
// As `protocol`'s TLS cases: RemoteTLS on both ends with the observer below TLS on both, through the
// relay, for `sill/1` and `sill-pair/1`: the session works, and the client's observer, the server's
// and the relay report the same hellos, once each (and, on macOS 26 or later, X25519MLKEM768 at once
// with an X25519 share beside it); a refused pin and an ALPN the server does not offer report too;
// the time to ready and a 32 MB transfer with and without the observer. It writes the hellos it
// relayed to DATA/captured.txt (the pure half's captured.txt came from there).
import Foundation
import Network

setvbuf(stdout, nil, _IOLBF, 0)
let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : NSTemporaryDirectory())
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

/// The records of `b` up to the end of its first hello (what a capture keeps of a direction).
func helloRecords(_ b: [UInt8]) -> [UInt8] {
    var at = 0
    while at + 5 <= b.count {
        at += 5 + (Int(b[at + 3]) << 8 | Int(b[at + 4]))
        if case .done = TLSHello.parse(Array(b.prefix(at))) { return Array(b.prefix(at)) }
    }
    return []
}

// MARK: - Live on loopback: RemoteTLS with the observer below TLS, through the relay

final class Seen: @unchecked Sendable {
    let lock = NSLock()
    var reports: [TLSHello.Observation] = []
    func add(_ o: TLSHello.Observation) { lock.lock(); reports.append(o); lock.unlock() }
    var all: [TLSHello.Observation] { lock.lock(); defer { lock.unlock() }; return reports }
}
final class Locked<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: T
    init(_ value: T) { self.value = value }
    func get() -> T { lock.lock(); defer { lock.unlock() }; return value }
    func set(_ new: T) { lock.lock(); value = new; lock.unlock() }
}
let q = DispatchQueue(label: "tls")
let mac = RemoteIdentity(privateKey: RemoteKey.generate()!)!
let dev = RemoteIdentity(privateKey: RemoteKey.generate()!)!

struct Run {
    var ready = false, echo = false
    var toReady: Double = .nan
    var failure: String?
    var clientSeen = Seen(), serverSeen = Seen()
    var observerBelow = (client: false, server: false)
    /// What each end's own connection says it negotiated once ready (TLSGroupObserver.observation).
    var clientAsks: TLSHello.Observation?, serverAsks: TLSHello.Observation?
}

/// One handshake: a server (both ALPNs, as a host) and a client of `alpn` pinning `pin`, the observer
/// on each end when `observe`, through `relay` when given; then `payload` bytes each way checked.
func session(alpn: String, pin: Data, observe: Bool, viaRelayTo: ((NWEndpoint.Port) -> HelloRelay)? = nil,
             payload: Int = 4) -> Run {
    var run = Run()
    let server = RemoteTLS.options(identity: mac.tls, role: .server, queue: q) { fp, a in fp == dev.fingerprint && a != nil }
    let params = RemoteTLS.parameters(tls: server, dialing: false)
    params.requiredInterfaceType = .loopback
    params.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
    let serverSeen = run.serverSeen, clientSeen = run.clientSeen
    if observe { TLSGroupObserver.add(to: params) { o, _ in serverSeen.add(o) } }
    run.observerBelow.server = TLSGroupObserver.isBelowTLS(in: params)
    let l = try! NWListener(using: params)
    var accepted: [NWConnection] = []
    let listening = DispatchSemaphore(value: 0)
    l.newConnectionHandler = { c in
        accepted.append(c)
        c.stateUpdateHandler = { st in
            guard case .ready = st else { return }
            run.serverAsks = TLSGroupObserver.observation(of: c, dialed: false)
            var got = 0
            func read() {
                c.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { d, _, fin, e in
                    got += d?.count ?? 0
                    if got >= payload { c.send(content: Data("done".utf8), completion: .contentProcessed { _ in }); return }
                    if fin || e != nil { return }
                    read()
                }
            }
            read()
        }
        c.start(queue: q)
    }
    l.stateUpdateHandler = { if case .ready = $0 { listening.signal() } }
    l.start(queue: q)
    _ = listening.wait(timeout: .now() + 5)
    var r: HelloRelay?
    var port = l.port!
    if let viaRelayTo { r = viaRelayTo(port); port = r!.port }
    let cp = RemoteTLS.parameters(tls: RemoteTLS.options(identity: dev.tls, role: .client(alpn: alpn), verify: { $0 == pin }, queue: q), dialing: true)
    cp.requiredInterfaceType = .loopback
    if observe { TLSGroupObserver.add(to: cp) { o, _ in clientSeen.add(o) } }
    run.observerBelow.client = TLSGroupObserver.isBelowTLS(in: cp)
    let c = NWConnection(to: .hostPort(host: "127.0.0.1", port: port), using: cp)
    let done = DispatchSemaphore(value: 0)
    var finished = false
    func finish() { if !finished { finished = true; c.cancel(); done.signal() } }
    let t0 = DispatchTime.now().uptimeNanoseconds
    c.stateUpdateHandler = { st in
        switch st {
        case .ready:
            run.ready = true
            run.toReady = Double(DispatchTime.now().uptimeNanoseconds - t0) / 1e9
            run.clientAsks = TLSGroupObserver.observation(of: c, dialed: true)
            let chunk = Data(repeating: 0x5A, count: min(payload, 1 << 20))
            var sent = 0
            func send() {
                let n = min(chunk.count, payload - sent)
                c.send(content: chunk.prefix(n), completion: .contentProcessed { e in
                    if e != nil { finish(); return }
                    sent += n
                    if sent < payload { send() }
                })
            }
            send()
            c.receive(minimumIncompleteLength: 4, maximumLength: 4) { d, _, _, e in
                run.echo = d == Data("done".utf8)
                if let e { run.failure = "read: \(e)" }
                finish()
            }
        case .failed(let e): run.failure = "failed: \(e)"; finish()
        case .waiting(let e): run.failure = "waiting: \(e)"; finish()
        default: break
        }
    }
    c.start(queue: q)
    q.asyncAfter(deadline: .now() + 20) { finish() }
    done.wait()
    q.sync { accepted.forEach { $0.cancel() }; l.cancel() }
    r?.stop()
    Thread.sleep(forTimeInterval: 0.2)   // the framers' cleanup, on the queue
    return run
}

var lastRelay: HelloRelay?
func viaRelay(_ port: NWEndpoint.Port) -> HelloRelay { let r = try! HelloRelay(to: port); lastRelay = r; return r }

var capturedOut = ""
let osMajor = ProcessInfo.processInfo.operatingSystemVersion.majorVersion
for alpn in [RemoteTLS.sessionALPN, RemoteTLS.pairingALPN] {
    let run = session(alpn: alpn, pin: mac.fingerprint, observe: true, viaRelayTo: viaRelay)
    check(run.observerBelow.client && run.observerBelow.server, "\(alpn): the observer sits right below TLS on both ends")
    check(run.ready && run.echo, "\(alpn): through the relay with the observer on both ends, ready and the bytes come back (\(run.failure ?? "no error"))")
    let relayed = lastRelay!.all
    eq(relayed.count, 1, "\(alpn): the relay saw one connection")
    guard let rec = relayed.first else { continue }
    let wire = rec.observation
    eq(run.clientSeen.all.count, 1, "\(alpn): the client's observer reported once")
    eq(run.serverSeen.all.count, 1, "\(alpn): the server's observer reported once")
    eq(run.clientSeen.all.first, wire, "\(alpn): the client's observer saw what crossed the wire")
    eq(run.serverSeen.all.first, wire, "\(alpn): the server's observer saw what crossed the wire")
    eq(run.clientAsks, wire, "\(alpn): the client's ready connection, asked, says what crossed the wire")
    eq(run.serverAsks, wire, "\(alpn): the server's ready connection, asked, says what crossed the wire")
    print("  \(alpn): \(TLSHello.logLine(wire))")
    if osMajor >= 26 {
        check(wire.group == TLSHello.x25519MLKEM768 && wire.server?.isRetry == false,
              "\(alpn): macOS \(osMajor) to itself with RemoteTLS's options: X25519MLKEM768 at once, no retry")
        check(wire.client?.keyShares.contains(TLSHello.x25519) == true,
              "\(alpn): the client also sends an X25519 share, so a classical server needs no retry")
    }
    if alpn == RemoteTLS.sessionALPN {
        capturedOut = "# RemoteTLS on both ends, macOS \(ProcessInfo.processInfo.operatingSystemVersionString), sill/1, through the relay\n"
        capturedOut += "client \(hex(helloRecords(rec.rawUp)))\n"
        capturedOut += "server \(hex(helloRecords(rec.rawDown)))\n"
    }
}
try? capturedOut.write(to: out.appendingPathComponent("captured.txt"), atomically: true, encoding: .utf8)

let unobserved = session(alpn: RemoteTLS.sessionALPN, pin: mac.fingerprint, observe: false)
check(unobserved.ready && unobserved.clientAsks == nil && unobserved.serverAsks == nil, "without the observer a connection says nothing of its key exchange")

// The keeper by itself: a listener's connections share it, so each is found by its own peer alone.
do {
    func seen(_ group: UInt16) -> TLSHello.Observation {
        .init(client: .init(groups: [group], keyShares: [group], offersTLS13: true, size: 1), server: .init(group: group, isRetry: false, version: 0x0304, size: 1))
    }
    func peer(_ port: UInt16) -> NWEndpoint { .hostPort(host: "127.0.0.1", port: .init(rawValue: port)!) }
    let hybrid = seen(TLSHello.x25519MLKEM768), classical = seen(TLSHello.x25519)
    let box = TLSGroupObserver.Box { _, _ in }
    box.keep(hybrid, peer(1001)); box.keep(classical, peer(1002))
    eq(box.find([peer(1001)], dialed: false), hybrid, "two peers of one listener: the first its own")
    eq(box.find([peer(1002)], dialed: false), classical, "  …the second its own")
    eq(box.find([peer(1003)], dialed: false), nil, "  …a third, never seen, nothing")
    eq(box.find([peer(1003)], dialed: true), nil, "a dial whose attempts disagree and whose address is not known: nothing")
    box.keep(classical, peer(1001))
    eq(box.find([peer(1001)], dialed: false), classical, "a port used again: the newer connection's")
    eq(box.find([peer(1003)], dialed: true), classical, "a dial whose attempts all agree: what they agreed on")
    eq(box.find([peer(1003)], dialed: false), nil, "  …never for an accepted connection")
    for p in 2000..<(2000 + UInt16(TLSGroupObserver.Box.kept)) { box.keep(hybrid, peer(p)) }
    eq(box.find([peer(1001)], dialed: false), nil, "the oldest are let go of")
}

let wrongPin = session(alpn: RemoteTLS.sessionALPN, pin: dev.fingerprint, observe: true)
check(!wrongPin.ready, "a pin that does not match: never ready (\(wrongPin.failure ?? "no error"))")
check(wrongPin.clientSeen.all.count >= 1, "a pin that does not match: the client's observer reported (\(wrongPin.clientSeen.all.count) attempt(s))")
check(wrongPin.clientSeen.all.first?.group != nil || osMajor < 26, "  …and it knew the group: \(wrongPin.clientSeen.all.first.map(TLSHello.logLine) ?? "nothing")")
let noALPN = session(alpn: "sill/2", pin: mac.fingerprint, observe: true)
check(!noALPN.ready, "an ALPN the server does not offer: refused (\(noALPN.failure ?? "no error"))")
eq(noALPN.clientSeen.all.count, 1, "  …the client's observer reported once: \(noALPN.clientSeen.all.first.map(TLSHello.logLine) ?? "nothing")")
eq(noALPN.serverSeen.all.count, 1, "  …the server's observer reported once: \(noALPN.serverSeen.all.first.map(TLSHello.logLine) ?? "nothing")")

// How far a connection got that never was ready (TLSGroupObserver.reach, issue #572): the Mac's end and the device's, each
// with a peer that is no TLS at all, so that every stop on the way is held still and looked at.
do {
    let relayEnd = DispatchQueue(label: "reach")
    func listener(_ params: NWParameters, host: NWEndpoint.Host, _ got: @escaping (NWConnection) -> Void) -> NWListener {
        params.requiredInterfaceType = .loopback
        params.requiredLocalEndpoint = .hostPort(host: host, port: .any)
        let l = try! NWListener(using: params), up = DispatchSemaphore(value: 0)
        l.stateUpdateHandler = { if case .ready = $0 { up.signal() } }
        l.newConnectionHandler = got
        l.start(queue: relayEnd)
        check(up.wait(timeout: .now() + 5) == .success, "a listener on \(host)")
        return l
    }
    func wait(_ what: () -> Bool) { for _ in 0..<60 where !what() { Thread.sleep(forTimeInterval: 0.05) } }
    // The Mac's end: a plain TCP client that says what it is told to. Over IPv4 and over IPv6.
    for host in [NWEndpoint.Host.ipv4(.loopback), .ipv6(.loopback)] {
        let box = Locked<NWConnection?>(nil)
        let params = RemoteTLS.parameters(tls: RemoteTLS.options(identity: mac.tls, role: .server, queue: q) { _, _ in true }, dialing: false)
        TLSGroupObserver.add(to: params) { _, _ in }
        let l = listener(params, host: host) { c in box.set(c); c.start(queue: relayEnd) }
        let tcp = NWParameters.tcp
        tcp.requiredInterfaceType = .loopback
        let client = NWConnection(host: host, port: l.port!, using: tcp)
        client.start(queue: relayEnd)
        wait { box.get() != nil }
        guard let server = box.get() else { check(false, "\(host): accepted"); continue }
        func reach() -> TLSHello.Reach? { TLSGroupObserver.reach(of: server, dialed: false) }
        wait { reach() != nil }
        Thread.sleep(forTimeInterval: 0.3)
        eq(reach(), .init(), "\(host): a client that says nothing: TLS waits, no byte came")
        let hello = [UInt8](lastRelay!.all.first!.rawUp)
        let whole = helloRecords(hello)
        client.send(content: Data(whole.prefix(40)), completion: .idempotent)
        wait { reach()?.heard == .some }
        eq(reach(), .init(heard: .some), "\(host): part of a hello came")
        client.send(content: Data(whole.dropFirst(40)), completion: .idempotent)
        wait { reach()?.said == .whole }
        eq(reach(), .init(heard: .whole, said: .whole), "\(host): the whole hello came, and was answered, the handshake never finished")
        server.cancel(); Thread.sleep(forTimeInterval: 0.2)
        eq(reach(), .init(heard: .whole, said: .whole), "\(host): …and so it is said once the connection is over")
        client.cancel(); l.cancel()
    }
    // The device's end: a listener that takes the connection and never says a word, and a port nobody listens on.
    func dial(_ port: NWEndpoint.Port) -> NWConnection {
        let params = RemoteTLS.parameters(tls: RemoteTLS.options(identity: dev.tls, role: .client(alpn: RemoteTLS.sessionALPN), verify: { _ in true }, queue: q), dialing: true)
        TLSGroupObserver.add(to: params) { _, _ in }
        let c = NWConnection(host: .ipv4(.loopback), port: port, using: params)
        c.start(queue: relayEnd)
        return c
    }
    let kept = Locked<NWConnection?>(nil)
    let mute = listener(.tcp, host: .ipv4(.loopback)) { c in kept.set(c); c.start(queue: relayEnd) }
    let c = dial(mute.port!)
    wait { TLSGroupObserver.reach(of: c, dialed: true)?.said == .whole }
    Thread.sleep(forTimeInterval: 0.2)
    eq(TLSGroupObserver.reach(of: c, dialed: true), .init(said: .whole), "a dial to one that never answers: its hello went, nothing came back")
    c.cancel(); Thread.sleep(forTimeInterval: 0.2)
    eq(TLSGroupObserver.reach(of: c, dialed: true), .init(said: .whole), "  …and so it is said once it is given up")
    let port = mute.port!
    kept.get()?.cancel(); mute.cancel(); Thread.sleep(forTimeInterval: 0.3)
    let nobody = dial(port)
    Thread.sleep(forTimeInterval: 0.5)
    eq(TLSGroupObserver.reach(of: nobody, dialed: true), nil, "a dial nobody took: TLS never started")
    nobody.cancel()
    // The keeper by itself.
    func peer(_ port: UInt16) -> NWEndpoint { .hostPort(host: "127.0.0.1", port: .init(rawValue: port)!) }
    let keeper = TLSGroupObserver.Box { _, _ in }
    keeper.mark(.init(said: .whole), peer(1001)); keeper.mark(.init(), peer(1002))
    eq(keeper.reach([peer(1002)], dialed: false), .init(), "two peers of one listener: each its own")
    eq(keeper.reach([peer(1003)], dialed: false), nil, "  …a third, never seen, nothing")
    eq(keeper.reach([peer(1003)], dialed: true), .init(said: .whole), "a dial whose address is not known: the furthest of its attempts")
    keeper.mark(.init(heard: .some), peer(1004)); keeper.mark(.init(said: .whole), peer(1005))
    eq(keeper.reach([peer(1003)], dialed: true), .init(heard: .some), "  …where an answer, even a part of one, is further than anything said")
    eq(TLSGroupObserver.Box.peer(.hostPort(host: .ipv6(IPv6Address("::ffff:10.0.0.5")!), port: 9)), TLSGroupObserver.Box.peer(.hostPort(host: "10.0.0.5", port: 9)), "an IPv4 address inside an IPv6 one is itself")
    let bare = NWEndpoint.hostPort(host: .ipv6(IPv6Address("fe80::1")!), port: 9), scoped = NWEndpoint.hostPort(host: .ipv6(IPv6Address("fe80::1%lo0")!), port: 9)
    check("\(bare)" != "\(scoped)" && TLSGroupObserver.Box.peer(bare) == TLSGroupObserver.Box.peer(scoped), "an address spelled with its interface is the same peer as without it (\(scoped))")
    for p in 2000..<(2000 + UInt16(TLSGroupObserver.Box.kept)) { keeper.mark(.init(), peer(p)) }
    eq(keeper.reach([peer(1001)], dialed: false), nil, "the oldest are let go of")
}

// The cost: time to ready and a bulk transfer, with and without the observer (printed: a shared
// runner's timing is no rule; the bytes are).
var plain: [Double] = [], observed: [Double] = []
for i in 0..<40 {
    let r = session(alpn: RemoteTLS.sessionALPN, pin: mac.fingerprint, observe: i % 2 == 1)
    if r.ready { if i % 2 == 1 { observed.append(r.toReady) } else { plain.append(r.toReady) } }
}
check(plain.count == 20 && observed.count == 20, String(format: "time to ready, median of 20 each: %.2f ms plain, %.2f ms with the observer", medianMs(plain), medianMs(observed)))
let mb = 32
for observe in [false, true, false, true] {
    let t = DispatchTime.now().uptimeNanoseconds
    let r = session(alpn: RemoteTLS.sessionALPN, pin: mac.fingerprint, observe: observe, payload: mb << 20)
    let s = Double(DispatchTime.now().uptimeNanoseconds - t) / 1e9
    check(r.ready && r.echo, "\(mb) MB \(observe ? "with" : "without") the observer: all arrived, " + String(format: "%.0f MB/s (handshake included)", Double(mb) / s))
}

print(failures == 0 ? "tls-hello (live): all passed" : "tls-hello (live): \(failures) FAILED")
exit(failures == 0 ? 0 : 1)
