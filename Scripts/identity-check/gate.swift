// TEST ONLY (docs/post-quantum-plan.md, step 3): devices of a synthetic host on 127.0.0.1, and what it does with their
// post-quantum identities. Built by build.sh with Sources/StreamProtocol, run by live.py:
//
//   gate keys DIR          two devices' P-256 keys, made here; the first's and the second's records in DIR/paired.json
//   gate run PORT DIR      the cases below against the host that uses DIR, one JSON line each on stdout
//   gate quiet PORT DIR    one session of the first device that proves nothing: whether the host proved its own key
//
// Test keys only, made here, in DIR and in memory. Never anything but loopback.
import Foundation
import Network

setvbuf(stdout, nil, _IOLBF, 0)
let args = CommandLine.arguments
func usage() -> Never { print("usage: gate keys DIR | gate run|quiet PORT DIR"); exit(2) }
guard args.count >= 3 else { usage() }

func keyFile(_ dir: URL, _ name: String) -> URL { dir.appendingPathComponent("client-\(name)") }
if args[1] == "keys" {
    let dir = URL(fileURLWithPath: args[2])
    var records: [[String: Any]] = []
    for name in ["a", "b"] {
        let key = RemoteKey.generate()!
        try! RemoteKey.export(key)!.write(to: keyFile(dir, name))
        records.append(["fingerprint": Base64URL.encode(SPKI.fingerprint(of: key)!), "name": "Test \(name.uppercased())", "pairedAt": 1_790_000_000, "method": "code", "renamed": false])
    }
    try! JSONSerialization.data(withJSONObject: records).write(to: dir.appendingPathComponent("paired.json"))
    exit(0)
}
guard args[1] == "run" || args[1] == "quiet", args.count >= 4, let port = NWEndpoint.Port(args[2]) else { usage() }
let dir = URL(fileURLWithPath: args[3])
guard QuantumIdentity.isSupported else { print("{\"case\":\"none\",\"unsupported\":true}"); exit(0) }

let q = DispatchQueue(label: "client")
func identity(_ name: String) -> RemoteIdentity { RemoteIdentity(privateKey: RemoteKey.importPrivate(try! Data(contentsOf: keyFile(dir, name)))!)! }
func signer() -> QuantumSigner {
    var kept: Data?, note: Data?
    let store = QuantumKeys.Store(enclave: false, read: { kept }, write: { r, _ in kept = r }, note: { note }, setNote: { note = $0 })
    guard case .signer(let s, _) = QuantumKeys.load(own: Data(count: 32), in: store) else { fatalError("no ML-DSA key") }
    return s
}

/// What a session saw.
struct Saw {
    var ready = false, listSays: Int?, frames = 0
    var proofs: [String] = []         // the Mac's kind 66s: "good <fingerprint>", "bad", "unreadable"
    var goodbye: String?, closed = false
    var sent: Data?                   // the proof this device sent
}
enum Sends {
    case none, own(QuantumSigner), replay(Data)
    /// The Mac's own proof, sent back to it as this device's.
    case mirror
}

/// One session of `who`: its hello says `said` (nil: a Sill from before), `sends` once the list has come, then `seconds` more.
func session(_ who: RemoteIdentity, said: Int?, _ sends: Sends, seconds: Double) -> Saw {
    let lock = NSLock()
    var saw = Saw()
    func note(_ f: (inout Saw) -> Void) { lock.lock(); f(&saw); lock.unlock() }
    let p = RemoteTLS.parameters(tls: RemoteTLS.options(identity: who.tls, role: .client(alpn: RemoteTLS.sessionALPN), verify: { $0 != nil }, queue: q), dialing: true)
    p.requiredInterfaceType = .loopback
    let c = NWConnection(to: .hostPort(host: "127.0.0.1", port: port), using: p)
    let ended = DispatchSemaphore(value: 0)
    func send(_ kind: StreamMessageKind, _ payload: Data) {
        c.send(content: StreamMessage(kind: kind, timestamp: Date().timeIntervalSince1970, isKeyframe: false, payload: payload).serialized(), completion: .contentProcessed { _ in })
    }
    func secret() -> Data? { RemoteTLS.exporter(c, label: QuantumIdentity.exporterLabel, length: QuantumIdentity.exporterBytes) }
    var listed = false
    func took(_ kind: StreamMessageKind, _ payload: Data) {
        switch kind {
        case .windowList where !listed:
            listed = true
            let list = Wire.decode(WindowList.self, from: payload)
            note { $0.listSays = list?.pqIdentity }
            let mac = RemoteTLS.peerFingerprint(c)!
            switch sends {
            case .none: break
            case .own(let s):
                let proof = s.proof(role: .device, exporter: secret(), own: who.fingerprint, peer: mac)!
                note { $0.sent = proof }
                send(.identityProof, proof)
            case .replay(let old): send(.identityProof, old)
            case .mirror: break
            }
        case .identityProof:
            if case .mirror = sends { send(.identityProof, payload) }
            let checked = QuantumIdentity.check(payload, signer: .mac, exporter: secret(), signerP256: RemoteTLS.peerFingerprint(c)!, readerP256: who.fingerprint, verify: QuantumKeys.verify)
            note {
                switch checked {
                case .good(let key): $0.proofs.append("good \(Base64URL.encode(key))")
                case .bad: $0.proofs.append("bad")
                case .unreadable: $0.proofs.append("unreadable")
                }
            }
        case .goodbye: note { $0.goodbye = Wire.decode(Goodbye.self, from: payload)?.reason }
        case .frame: note { $0.frames += 1 }
        default: break
        }
    }
    func read() {
        c.receive(minimumIncompleteLength: StreamMessage.headerLength, maximumLength: StreamMessage.headerLength) { d, _, _, _ in
            guard let d, d.count == StreamMessage.headerLength, let h = StreamMessage.parseHeader(d) else { note { $0.closed = true }; ended.signal(); return }
            guard h.payloadLength > 0 else { took(h.kind, Data()); read(); return }
            c.receive(minimumIncompleteLength: h.payloadLength, maximumLength: h.payloadLength) { d, _, _, _ in
                guard let d, d.count == h.payloadLength else { note { $0.closed = true }; ended.signal(); return }
                took(h.kind, d)
                read()
            }
        }
    }
    var hello = Hello(appVersion: "0.8.0", protocol: SillProtocol.current, device: "Test")
    hello.pqIdentity = said
    send(.hello, Wire.encode(hello))
    c.stateUpdateHandler = { st in
        switch st {
        case .ready: note { $0.ready = true }; read()
        case .failed, .waiting: ended.signal()
        default: break
        }
    }
    c.start(queue: q)
    _ = ended.wait(timeout: .now() + seconds)
    lock.lock(); let out = saw; lock.unlock()
    c.cancel()
    Thread.sleep(forTimeInterval: 0.3)
    return out
}
/// The pin the host keeps for `who` now.
func pin(_ who: RemoteIdentity) -> String? {
    let list = (try? JSONSerialization.jsonObject(with: Data(contentsOf: dir.appendingPathComponent("paired.json")))) as? [[String: Any]]
    return list?.first { $0["fingerprint"] as? String == Base64URL.encode(who.fingerprint) }?["quantumPin"] as? String
}
func say(_ name: String, _ s: Saw, _ who: RemoteIdentity, _ more: [String: Any] = [:]) {
    var d: [String: Any] = ["case": name, "ready": s.ready, "listSays": s.listSays ?? NSNull(), "proofs": s.proofs, "goodbye": s.goodbye ?? NSNull(), "closed": s.closed, "pin": pin(who) ?? NSNull()]
    for (k, v) in more { d[k] = v }
    print(String(decoding: try! JSONSerialization.data(withJSONObject: d, options: [.sortedKeys]), as: UTF8.self))
}

let a = identity("a"), b = identity("b"), key = signer(), other = signer()
if args[1] == "quiet" { say("quiet", session(a, said: 1, .none, seconds: 1.5), a); exit(0) }
let own = Base64URL.encode(key.fingerprint)
let first = session(a, said: 1, .own(key), seconds: 2)
say("enrolls", first, a, ["own": own])
say("proves", session(a, said: 1, .own(key), seconds: 2), a, ["own": own])
say("another key", session(a, said: 1, .own(other), seconds: 3), a, ["own": own])
say("replayed", session(a, said: 1, .replay(first.sent ?? Data()), seconds: 3), a, ["own": own])
say("mirrored", session(a, said: 1, .mirror, seconds: 3), a, ["own": own])
say("still itself", session(a, said: 1, .own(key), seconds: 2), a, ["own": own])
// A proof of a later form: nothing this Mac can judge, so as if none had come.
let later = Wire.encode(IdentityProof(v: 2, alg: "ML-DSA-65", key: "AA", sig: "AA"))
say("a later form", session(a, said: 1, .replay(later), seconds: 1.5), a, ["own": own])
// Two connections of one device at once, as while a session moves to another network: each proves itself. Then a wrong key on
// the second alone, which ends that one and no other.
func beside(_ second: Sends, seconds: Double) -> (Saw, Saw) {
    var one = Saw()
    let done = DispatchSemaphore(value: 0)
    DispatchQueue.global().async { one = session(a, said: 1, .own(key), seconds: seconds + 1); done.signal() }
    Thread.sleep(forTimeInterval: 1)
    let two = session(a, said: 1, second, seconds: seconds)
    done.wait()
    return (one, two)
}
let (left, moved) = beside(.own(key), seconds: 2)
say("moving, the old connection", left, a, ["own": own])
say("moving, the new connection", moved, a, ["own": own])
let (real, wrong) = beside(.own(other), seconds: 2.5)
say("beside a wrong one", real, a, ["own": own])
say("the wrong one beside it", wrong, a, ["own": own])
say("an older Sill, never proved", session(b, said: nil, .none, seconds: 1.5), b)
say("an older iOS", session(b, said: 0, .none, seconds: 1.5), b)
say("wrong, no pin", session(b, said: 1, .replay(first.sent ?? Data()), seconds: 2), b)
say("taken out", session(a, said: nil, .none, seconds: QuantumIdentity.grace + 2), a, ["own": own])
