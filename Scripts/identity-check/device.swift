// TEST ONLY (docs/post-quantum-plan.md, step 3): a device of ONE version of Sill, for matrix.py. Built by old.sh with that
// version's own Sources/StreamProtocol, so its hello, its reader and its TLS are that version's; with -D PQ_IDENTITY where that
// has QuantumIdentity, and then it does what the app does (StreamClient+QuantumIdentity), its record in a file.
//
//   device pair PORT FILE CODE NAME VERSION    a key if FILE has none, one pairing with the typed code; FILE is its record then
//   device session PORT FILE SECONDS VERSION [said=N]   one session with the Mac of FILE: the Desktop asked for, what came
//
// One JSON line on stdout. Test keys only, in FILE. Never anything but loopback.
import CryptoKit
import Foundation
import Network

setvbuf(stdout, nil, _IOLBF, 0)
let args = CommandLine.arguments
func say(_ d: [String: Any]) { print(String(decoding: try! JSONSerialization.data(withJSONObject: d, options: [.sortedKeys]), as: UTF8.self)) }
guard args.count >= 6, let port = NWEndpoint.Port(args[2]) else { print("usage: device pair|session PORT FILE …"); exit(2) }
let file = URL(fileURLWithPath: args[3]), q = DispatchQueue(label: "device")

/// This device's record: its P-256 key, the Mac's fingerprint, the Mac's pin, its own ML-DSA key as QuantumKeys keeps it, and the note
/// that it has had one.
var record = ((try? JSONSerialization.jsonObject(with: Data(contentsOf: file))) as? [String: String]) ?? [:]
func keep() { try! JSONSerialization.data(withJSONObject: record, options: [.sortedKeys]).write(to: file, options: .atomic) }
if record["key"] == nil { record["key"] = RemoteKey.export(RemoteKey.generate()!)!.base64EncodedString(); keep() }
let own = RemoteIdentity(privateKey: RemoteKey.importPrivate(Data(base64Encoded: record["key"]!)!)!)!

#if PQ_IDENTITY
let store = QuantumKeys.Store(enclave: false, read: { record["quantum"].flatMap { Data(base64Encoded: $0) } }, write: { r, _ in record["quantum"] = r.base64EncodedString(); keep() },
                              note: { record["quantumNote"].flatMap(Base64URL.decode) }, setNote: { record["quantumNote"] = Base64URL.encode($0); keep() })
#endif

func connection(_ alpn: String, pin: Data?) -> NWConnection {
    let p = RemoteTLS.parameters(tls: RemoteTLS.options(identity: own.tls, role: .client(alpn: alpn), verify: { $0 != nil && (pin == nil || $0 == pin) }, queue: q), dialing: true)
    p.requiredInterfaceType = .loopback
    #if PQ_IDENTITY
    TLSGroupObserver.add(to: p) { _, _ in }
    #endif
    return NWConnection(to: .hostPort(host: "127.0.0.1", port: port), using: p)
}
/// One message after another, its kind as the byte it is, until the end.
func read(_ c: NWConnection, _ took: @escaping (UInt8, Data) -> Void, _ end: @escaping () -> Void) {
    c.receive(minimumIncompleteLength: StreamMessage.headerLength, maximumLength: StreamMessage.headerLength) { d, _, _, _ in
        guard let d, d.count == StreamMessage.headerLength, let h = StreamMessage.parseHeader(d) else { return end() }
        let kind = d[d.startIndex]
        guard h.payloadLength > 0 else { took(kind, Data()); return read(c, took, end) }
        c.receive(minimumIncompleteLength: h.payloadLength, maximumLength: h.payloadLength) { d, _, _, _ in
            guard let d, d.count == h.payloadLength else { return end() }
            took(kind, d)
            read(c, took, end)
        }
    }
}
func message(_ kind: UInt8, _ payload: Data) -> Data {
    var d = StreamMessage(kind: .hello, timestamp: Date().timeIntervalSince1970, isKeyframe: false, payload: payload).serialized()
    d[d.startIndex] = kind
    return d
}
func json(_ d: Data) -> [String: Any] { ((try? JSONSerialization.jsonObject(with: d)) as? [String: Any]) ?? [:] }

let ended = DispatchSemaphore(value: 0)
var out: [String: Any] = ["ready": false]

if args[1] == "pair" {
    let code = args[4], c = connection(RemoteTLS.pairingALPN, pin: nil)
    c.stateUpdateHandler = { st in
        guard case .ready = st else { if case .failed(let e) = st { out["error"] = "\(e)"; ended.signal() }; return }
        out["ready"] = true
        guard let mac = RemoteTLS.peerFingerprint(c), let key = PairingProof.codeKey(code: code, macFingerprint: mac) else { ended.signal(); return }
        let proof = Base64URL.encode(PairingProof.deviceProof(key: key, deviceFingerprint: own.fingerprint, macFingerprint: mac))
        let ask: [String: Any] = ["v": 1, "method": "code", "proof": proof, "name": args[5], "model": "test"]
        c.send(content: message(19, try! JSONSerialization.data(withJSONObject: ask)), completion: .contentProcessed { _ in })
        read(c, { kind, payload in
            guard kind == 20 else { return }
            let r = json(payload)
            out["reason"] = r["reason"] as? String
            let theirs = (r["proof"] as? String).flatMap(Base64URL.decode) ?? Data()
            out["ok"] = r["ok"] as? Bool == true && PairingProof.isValidMacProof(theirs, key: key, macFingerprint: mac, deviceFingerprint: own.fingerprint)
            if out["ok"] as? Bool == true { record["mac"] = Base64URL.encode(mac); record["pin"] = nil; keep() }   // a new pairing's record has no pin
            ended.signal()
        }, { ended.signal() })
    }
    c.start(queue: q)
    _ = ended.wait(timeout: .now() + 10)
    out["own"] = Base64URL.encode(own.fingerprint)
    #if PQ_IDENTITY
    // As the app does once a pairing has succeeded (StreamClient.quantumPaired).
    if out["ok"] as? Bool == true {
        switch QuantumKeys.renew(own: own.fingerprint, in: store) {
        case .made(let s, let why): out["renewed"] = Base64URL.encode(s.fingerprint); out["renewedFor"] = why
        case .left(let why): out["left"] = why
        case .nothing: break
        }
    }
    #endif
    say(out)
    exit(out["ok"] as? Bool == true ? 0 : 1)
}

let seconds = Double(args[4])!, mac = record["mac"].flatMap(Base64URL.decode)
var said: Int? = nil
var kinds: [String: Int] = [:], began = Date()
var firstFrame: Double?
#if PQ_IDENTITY
said = args.last!.hasPrefix("said=") ? Int(args.last!.dropFirst(5)) : QuantumIdentity.said
var verdict: QuantumIdentity.Verdict?, takes = false
let pinBefore = QuantumIdentity.pin(record["pin"])
/// This device's own key, by the app's rule for a connection: made only where there never was one.
let signer: QuantumSigner? = {
    guard case .signer(let s, _) = QuantumKeys.load(own: own.fingerprint, in: store) else { return nil }
    return s
}()
#endif
let c = connection(RemoteTLS.sessionALPN, pin: mac)
func took(_ kind: UInt8, _ payload: Data) {
    kinds["\(kind)", default: 0] += 1
    switch kind {
    case 1 where firstFrame == nil: firstFrame = Date().timeIntervalSince(began)
    case 22: out["goodbye"] = json(payload)["reason"] as? String; out["goodbyeWords"] = json(payload)["message"] as? String
    case 2 where kinds["2"] == 1:
        let list = json(payload)
        out["listSays"] = list["pqIdentity"] as? Int
        out["hostVersion"] = list["hostVersion"] as? String
        out["listRead"] = Wire.decode(WindowList.self, from: payload) != nil     // this version's own reader takes the Mac's list
        c.send(content: message(6, Data(#"{"desktop":{}}"#.utf8)), completion: .contentProcessed { _ in })
        #if PQ_IDENTITY
        takes = QuantumIdentity.takes(list["pqIdentity"] as? Int)
        if takes, QuantumIdentity.takes(said), let peer = RemoteTLS.peerFingerprint(c), peer == mac,
           let proof = signer?.proof(role: .device, exporter: RemoteTLS.exporter(c, label: QuantumIdentity.exporterLabel, length: QuantumIdentity.exporterBytes), own: own.fingerprint, peer: peer) {
            c.send(content: message(66, proof), completion: .contentProcessed { _ in })
            out["proofSent"] = true
        }
        #endif
    #if PQ_IDENTITY
    case 66 where kinds["66"] == 1:
        guard let peer = RemoteTLS.peerFingerprint(c) else { return }
        let checked = QuantumIdentity.check(payload, signer: .mac, exporter: RemoteTLS.exporter(c, label: QuantumIdentity.exporterLabel, length: QuantumIdentity.exporterBytes),
                                            signerP256: peer, readerP256: own.fingerprint, verify: QuantumKeys.verify)
        if case .good(let key) = checked { out["macKey"] = Base64URL.encode(key) }
        let v = QuantumIdentity.judge(checked, pin: pinBefore, paired: peer == mac)
        verdict = v
        switch v {
        case .enroll(let key): record["pin"] = Base64URL.encode(key); keep()
        case .refuse: ended.signal()          // the app ends the session here, and pairs again with a tap
        case .proved, .ignored: break
        }
    #endif
    default: break
    }
}
c.stateUpdateHandler = { st in
    switch st {
    case .ready:
        out["ready"] = true
        out["readyMs"] = Int(Date().timeIntervalSince(began) * 1000)
        #if PQ_IDENTITY
        if let k = TLSGroupObserver.keyExchange(of: c, dialed: true) { out["group"] = k.group; out["quantumSafe"] = k.quantumSafe; out["offered"] = k.deviceOffered }
        #endif
        read(c, took, { out["closed"] = true; ended.signal() })
    case .failed(let e), .waiting(let e): out["error"] = "\(e)"; ended.signal()
    default: break
    }
}
var hello = json(Wire.encode(Hello(appVersion: args[5], build: "1", protocol: SillProtocol.current, device: "Test \(args[5])")))
if let said { hello["pqIdentity"] = said }
c.send(content: message(23, try! JSONSerialization.data(withJSONObject: hello)), completion: .contentProcessed { _ in })
began = Date()
c.start(queue: q)
_ = ended.wait(timeout: .now() + seconds)
q.sync {
    out["kinds"] = kinds
    out["frames"] = kinds["1"] ?? 0
    out["firstFrame"] = firstFrame
    if out["closed"] == nil { out["closed"] = false }
    #if PQ_IDENTITY
    out["hadPin"] = pinBefore != nil
    out["ownKey"] = signer.map { Base64URL.encode($0.fingerprint) }
    out["pin"] = record["pin"]
    out["verdict"] = verdict.map { v -> String in switch v { case .enroll: return "enroll"; case .proved: return "proved"; case .refuse: return "refuse"; case .ignored: return "ignored" } }
    out["standing"] = "\(QuantumIdentity.standing(verdict, pin: QuantumIdentity.pin(record["pin"]), graceOver: Date().timeIntervalSince(began) >= QuantumIdentity.grace, takes: takes))"
    #endif
}
c.cancel()
say(out)
