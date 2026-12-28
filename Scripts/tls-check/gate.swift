// TEST ONLY (docs/post-quantum-plan.md, step 1(a)): what a Sill session's TLS negotiates, read on the
// wire. Built by build.sh into .build/tls-check/gate with Sources/StreamProtocol and
// Tests/checks/tls-hello's relay; run by live.py against a synthetic host on 127.0.0.1:
//
//   gate HOSTPORT OUT N [OPENSSL CERT KEY]
//
// A relay on 127.0.0.1 in front of the host's home door reads every connection's two hellos. Through
// it: N connections of a test client with RemoteTLS's options exactly as the device makes them
// (TLS 1.3 only, this client's P-256 identity, no tickets, the SNI "sill", one ALPN, the observer
// below TLS) for each of `sill-pair/1` and `sill/1`; then, with OPENSSL (3.5 or later), N
// connections of `openssl s_client` for each group set below, the same host's TLS facing a client
// that offers other groups: a classical one (an older device's), one that sends an X25519 share but
// offers the hybrid, and one that sends only the hybrid's share. Each connection is one JSON line in
// OUT/connections.jsonl; the summary is printed. Last, CryptoKit's ML-KEM-768 and X25519 times on
// this Mac, for the hybrid's own cost. Never anything but loopback.
import CryptoKit
import Foundation
import Network

setvbuf(stdout, nil, _IOLBF, 0)
let args = CommandLine.arguments
guard args.count >= 4, let hostPort = NWEndpoint.Port(args[1]), let n = Int(args[3]) else {
    print("usage: gate HOSTPORT OUT N [OPENSSL CERT KEY]"); exit(2)
}
let out = URL(fileURLWithPath: args[2])
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
let openssl = args.count >= 7 ? (path: args[4], cert: args[5], key: args[6]) : nil

let relay = try HelloRelay(to: hostPort)
let q = DispatchQueue(label: "client")
let me = RemoteIdentity(privateKey: RemoteKey.generate()!)!
var lines: [String] = []

final class Seen: @unchecked Sendable {
    let lock = NSLock(); var reports: [TLSHello.Observation] = []
    func add(_ o: TLSHello.Observation) { lock.lock(); reports.append(o); lock.unlock() }
    var all: [TLSHello.Observation] { lock.lock(); defer { lock.unlock() }; return reports }
}

func json(_ d: [String: Any]) -> String {
    String(data: try! JSONSerialization.data(withJSONObject: d, options: [.sortedKeys]), encoding: .utf8)!
}

/// What the relay saw of the connection it accepted last, as JSON fields.
func wire(_ r: HelloRelay.Record) -> [String: Any] {
    let o = r.observation
    var d: [String: Any] = ["line": TLSHello.logLine(o)]
    if let g = o.group { d["group"] = String(format: "0x%04X", g); d["groupName"] = TLSHello.name(g) }
    if let c = o.client { d["offered"] = c.groups.map(TLSHello.name); d["shares"] = c.keyShares.map(TLSHello.name); d["clientHello"] = c.size }
    if let s = o.server { d["serverHello"] = s.size; d["retry"] = s.isRetry }
    if let a = r.helloUp, let b = r.firstDown { d["serverMs"] = (b - a) * 1000 }
    if let b = r.firstDown, let c = r.secondUp { d["clientMs"] = (c - b) * 1000 }
    return d
}

/// One connection of the device's TLS, through the relay: ready, its time, and its observer's report.
func apple(alpn: String) -> [String: Any] {
    relay.reset()
    let seen = Seen()
    // As DeviceTLS.home builds it for a Mac with no pin yet (an open door's first connection): any P-256 key.
    let tcp = NWProtocolTCP.Options()
    tcp.noDelay = true
    let p = RemoteTLS.parameters(tls: RemoteTLS.options(identity: me.tls, role: .client(alpn: alpn), verify: { $0 != nil }, queue: q),
                                 tcp: tcp, peerToPeer: false)
    p.requiredInterfaceType = .loopback
    TLSGroupObserver.add(to: p) { o, _ in seen.add(o) }
    let c = NWConnection(to: .hostPort(host: "127.0.0.1", port: relay.port), using: p)
    let done = DispatchSemaphore(value: 0)
    var ready = false, ms = Double.nan, failure: String?
    var finished = false
    func finish() { if !finished { finished = true; done.signal() } }
    let t0 = DispatchTime.now().uptimeNanoseconds
    c.stateUpdateHandler = { st in
        switch st {
        case .ready: ready = true; ms = Double(DispatchTime.now().uptimeNanoseconds - t0) / 1e6; finish()
        case .failed(let e): failure = "\(e)"; finish()
        case .waiting(let e): failure = "waiting: \(e)"; finish()
        default: break
        }
    }
    c.start(queue: q)
    q.asyncAfter(deadline: .now() + 10) { finish() }
    done.wait()
    Thread.sleep(forTimeInterval: 0.05)   // the client's second flight passes the relay
    c.cancel()
    Thread.sleep(forTimeInterval: 0.1)
    var d = relay.all.last.map(wire) ?? [:]
    d["client"] = "RemoteTLS"; d["alpn"] = alpn; d["ready"] = ready
    if ms.isFinite { d["toReadyMs"] = ms }
    if let failure { d["failure"] = failure }
    let reports = seen.all
    d["observerReports"] = reports.count
    d["observerMatches"] = reports.first == relay.all.last?.observation
    return d
}

/// One connection of `openssl s_client` offering `groups` (its own syntax: the first group's share
/// only, unless a group is starred), through the relay.
func opensslClient(groups: String, alpn: String) -> [String: Any] {
    relay.reset()
    let p = Process()
    p.executableURL = URL(fileURLWithPath: openssl!.path)
    p.arguments = ["s_client", "-connect", "127.0.0.1:\(relay.port.rawValue)", "-tls1_3", "-alpn", alpn, "-servername", "sill",
                   "-cert", openssl!.cert, "-key", openssl!.key, "-groups", groups, "-brief"]
    p.standardInput = FileHandle.nullDevice
    let pipe = Pipe()
    p.standardOutput = pipe; p.standardError = pipe
    let t0 = DispatchTime.now().uptimeNanoseconds
    try! p.run()
    let deadline = Date().addingTimeInterval(10)
    while p.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.01) }
    if p.isRunning { p.terminate() }
    let text = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    Thread.sleep(forTimeInterval: 0.1)
    var d = relay.all.last.map(wire) ?? [:]
    d["client"] = "openssl"; d["groupsAsked"] = groups; d["alpn"] = alpn
    d["processMs"] = Double(DispatchTime.now().uptimeNanoseconds - t0) / 1e6
    d["handshake"] = text.contains("CONNECTION ESTABLISHED") || text.contains("Protocol version: TLSv1.3")
    if let g = text.split(separator: "\n").first(where: { $0.contains("Negotiated TLS1.3 group") || $0.contains("Server Temp Key") || $0.contains("group:") }) {
        d["opensslSays"] = String(g).trimmingCharacters(in: .whitespaces)
    }
    return d
}

func summary(_ label: String, _ ds: [[String: Any]]) {
    let groups = Set(ds.compactMap { $0["groupName"] as? String }).sorted()
    let retries = ds.filter { $0["retry"] as? Bool == true }.count
    let ok = ds.filter { ($0["ready"] as? Bool ?? $0["handshake"] as? Bool) == true }.count
    func med(_ k: String) -> String {
        let xs = ds.compactMap { $0[k] as? Double }.filter { $0.isFinite }.map { $0 / 1000 }
        return xs.isEmpty ? "–" : String(format: "%.2f", medianMs(xs))
    }
    let ch = Set(ds.compactMap { $0["clientHello"] as? Int }).sorted().map(String.init).joined(separator: "/")
    let sh = Set(ds.compactMap { $0["serverHello"] as? Int }).sorted().map(String.init).joined(separator: "/")
    print("\(label): \(ok)/\(ds.count) completed; group \(groups.joined(separator: ", ")); \(retries) retries; ClientHello \(ch) B, ServerHello \(sh) B; "
          + "median ms: to ready \(med("toReadyMs")), server's first flight \(med("serverMs")), client's second \(med("clientMs"))")
    if let first = ds.first {
        print("  offered \((first["offered"] as? [String] ?? []).joined(separator: " ")); shares \((first["shares"] as? [String] ?? []).joined(separator: " "))")
    }
}

var all: [[String: Any]] = []
for alpn in [RemoteTLS.pairingALPN, RemoteTLS.sessionALPN] {
    let runs = (0..<n).map { _ in apple(alpn: alpn) }
    all += runs
    summary("RemoteTLS client, \(alpn)", runs)
    let mismatched = runs.filter { $0["observerMatches"] as? Bool != true || $0["observerReports"] as? Int != 1 }.count
    print("  the client's observer: \(n - mismatched) of \(n) reported once and matched the wire")
}
if openssl != nil {
    for (label, groups) in [("openssl, the hybrid's share", "X25519MLKEM768"),
                            ("openssl, X25519 only (a classical client)", "X25519"),
                            ("openssl, P-256 only (a classical client)", "P-256"),
                            ("openssl, an X25519 share, the hybrid offered after it", "X25519:X25519MLKEM768"),
                            ("openssl, the hybrid offered first, an X25519 share only", "X25519MLKEM768:*X25519")] {
        let runs = (0..<n).map { _ in opensslClient(groups: groups, alpn: RemoteTLS.pairingALPN) }
        all += runs
        summary(label, runs)
    }
}
try! all.map(json).joined(separator: "\n").appending("\n").write(to: out.appendingPathComponent("connections.jsonl"), atomically: true, encoding: .utf8)
relay.stop()

// CryptoKit on this Mac: the hybrid's own work beside X25519's (the client makes both key pairs and
// decapsulates; the server encapsulates and agrees).
if #available(macOS 26.0, *) {
    func time(_ k: Int, _ body: () throws -> Void) rethrows -> Double {
        let t = DispatchTime.now().uptimeNanoseconds
        for _ in 0..<k { try body() }
        return Double(DispatchTime.now().uptimeNanoseconds - t) / Double(k) / 1000
    }
    let k = 2000
    let gen = try time(k) { _ = try MLKEM768.PrivateKey.generate() }
    let sk = try MLKEM768.PrivateKey.generate()
    let enc = try time(k) { _ = try sk.publicKey.encapsulate() }
    let e = try sk.publicKey.encapsulate()
    let dec = try time(k) { _ = try sk.decapsulate(e.encapsulated) }
    let xgen = time(k) { _ = Curve25519.KeyAgreement.PrivateKey() }
    let a = Curve25519.KeyAgreement.PrivateKey(), b = Curve25519.KeyAgreement.PrivateKey()
    let xagree = try time(k) { _ = try a.sharedSecretFromKeyAgreement(with: b.publicKey) }
    print(String(format: "CryptoKit, µs each (mean of %d): ML-KEM-768 key pair %.1f, encapsulate %.1f, decapsulate %.1f; X25519 key pair %.1f, agreement %.1f",
                 k, gen, enc, dec, xgen, xagree))
    print(String(format: "  the hybrid's added work per handshake, both ends: about %.0f µs", gen + enc + dec))
    print("  sizes: ML-KEM-768 public key \(sk.publicKey.rawRepresentation.count) B, ciphertext \(e.encapsulated.count) B")
}
