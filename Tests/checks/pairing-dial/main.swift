// Tests/checks/pairing-dial: RemoteConnector's pairing dial against listeners on 127.0.0.1 (README.md).
import Foundation
import Network

setvbuf(stdout, nil, _IOLBF, 0)
var failures = 0
func check(_ what: String, _ ok: Bool) { print("\(ok ? "ok" : "FAIL") \(what)"); if !ok { failures += 1 } }

/// StreamClient+Home.swift's, which needs the whole app: RemoteTLS's options with the pin, no log line.
enum DeviceTLS {
    static func options(identity: RemoteIdentity, alpn: String, pin: Data?, queue: DispatchQueue, alsoAccept: [Data] = []) -> NWProtocolTLS.Options {
        RemoteTLS.options(identity: identity.tls, role: .client(alpn: alpn), verify: { fp in fp != nil && (pin == nil || fp == pin) }, queue: queue)
    }
    static func observe(_ params: NWParameters, route: String) -> NWParameters { params }
}
enum StreamClient { static func ownAddresses() -> [(interface: String, address: [UInt8])] { [] } }

let queue = DispatchQueue(label: "check")
let mac = RemoteIdentity(privateKey: RemoteKey.generate()!)!
let device = RemoteIdentity(privateKey: RemoteKey.generate()!)!

/// A listener on 127.0.0.1: a Mac's pairing door, or one that takes every connection and never says a word.
final class Listener {
    let listener: NWListener
    private(set) var port = 0
    /// Connections taken, and when each began (uptime). On `queue`.
    private(set) var began: [Double] = []
    private var kept: [NWConnection] = []
    init(silent: Bool) {
        let params: NWParameters
        if silent {
            params = NWParameters(tls: nil, tcp: NWProtocolTCP.Options())
        } else {
            params = RemoteTLS.parameters(tls: RemoteTLS.options(identity: mac.tls, role: .server, queue: queue) { fp, alpn in fp == device.fingerprint && alpn != nil },
                                          dialing: false)
        }
        params.requiredInterfaceType = .loopback
        params.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
        listener = try! NWListener(using: params)
        let up = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { if case .ready = $0 { up.signal() } }
        listener.newConnectionHandler = { [unowned self] c in
            began.append(ProcessInfo.processInfo.systemUptime)
            kept.append(c)
            c.start(queue: queue)
        }
        listener.start(queue: queue)
        guard up.wait(timeout: .now() + 10) == .success else { print("FAIL a listener on loopback"); exit(1) }
        port = Int(listener.port!.rawValue)
    }
    var candidate: RemoteDialPolicy.Candidate { RemoteDialPolicy.Candidate(host: "127.0.0.1", port: port, kind: MacAddress.lan, via: "") }
    /// Its port once nobody listens there: a refusal.
    func closed() -> RemoteDialPolicy.Candidate {
        let c = candidate, gone = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { if case .cancelled = $0 { gone.signal() } }
        listener.cancel()
        _ = gone.wait(timeout: .now() + 5)
        return c
    }
}

struct Outcome {
    var won: RemoteConnector.Winner?
    var failed: RemoteConnector.Failed?
    var seconds = 0.0
}
/// Every dial made here, kept as the app keeps a pairing's until the Mac has answered: its limit comes while it is there.
var dials: [RemoteConnector] = []
/// One pairing dial of `candidates`, up to `limit` seconds: how it ended, or neither.
func pair(_ candidates: [RemoteDialPolicy.Candidate], attempt: Double = 1, cancelAfter: Double? = nil, limit: Double = 8) -> Outcome {
    var out = Outcome()
    let done = DispatchSemaphore(value: 0), began = ProcessInfo.processInfo.systemUptime
    let dial = RemoteConnector(candidates: candidates, mode: .pairing(pin: mac.fingerprint), identity: device, queue: queue, pairingAttempt: attempt)
    dial.onWinner = { out.won = $0; out.seconds = ProcessInfo.processInfo.systemUptime - began; done.signal() }
    dial.onFailed = { out.failed = $0; out.seconds = ProcessInfo.processInfo.systemUptime - began; done.signal() }
    dials.append(dial)
    dial.start()
    if let cancelAfter { queue.asyncAfter(deadline: .now() + cancelAfter) { dial.cancel() } }
    _ = done.wait(timeout: .now() + limit)
    return queue.sync { out }
}

let silent = Listener(silent: true), door = Listener(silent: false)

let good = pair([door.candidate])
check("the Mac's door alone: ready", good.won?.candidate == door.candidate && good.won?.fingerprint == mac.fingerprint)

let next = pair([silent.candidate, door.candidate])
check("an address that connects and never answers: the code's next one pairs", next.won?.candidate == door.candidate)
check("…after that address had its limit, not before (\(String(format: "%.2f", next.seconds)) s)", next.won != nil && next.seconds >= 0.95 && next.seconds < 5)
check("…and the report says it did not answer", next.won?.report.attempts.first?.end == .timeout)
let order = queue.sync { (silent.began.last ?? 0, door.began.last ?? 0) }
check("one address at a time: the second dial began once the first was let go", order.1 - order.0 >= 0.9)

let alone = pair([silent.candidate])
check("such an address alone: the pairing ends, as no answer there", alone.failed?.failure == .noAnswer && alone.failed?.candidate == silent.candidate)
let two = pair([silent.candidate, silent.candidate])
check("two of them: each its own limit (\(String(format: "%.2f", two.seconds)) s)", two.failed?.failure == .noAnswer && two.seconds >= 1.9)

let nobody = Listener(silent: true).closed()
let refused = pair([nobody, door.candidate], attempt: 6)
check("an address that refuses gives way at once (\(String(format: "%.2f", refused.seconds)) s)", refused.won?.candidate == door.candidate && refused.seconds < 3)

// A connection that got ready stays the pairing's when its limit passes.
let kept = pair([door.candidate], attempt: 1.5)
Thread.sleep(forTimeInterval: 2)
check("a connection that is ready outlives the limit", { if case .ready? = kept.won?.connection.state { return true }; return false }())

let before = queue.sync { door.began.count }
let cancelled = pair([silent.candidate, door.candidate], cancelAfter: 0.3, limit: 2.5)
check("after Cancel nothing is said and nothing more is dialed",
      cancelled.won == nil && cancelled.failed == nil && queue.sync { door.began.count } == before)

check("the limit in use: TCP's ten seconds and two more, as at home", RemoteDialPolicy.pairingAttempt == Double(RemoteTLS.dialTimeout) + 2 && RemoteDialPolicy.pairingAttempt == 12)

print(failures == 0 ? "pairing-dial: all ok" : "pairing-dial: \(failures) FAILED")
exit(failures == 0 ? 0 : 1)
