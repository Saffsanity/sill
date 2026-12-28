// Tests/checks/quantum-identity: the post-quantum identity beside P-256 (docs/post-quantum-plan.md, step 3), compiled with
// StreamProtocol's sources as one module (build.sh). The rules on made-up proofs; the keys, made here and kept in this
// process's memory alone; then two ends of RemoteTLS on loopback that prove themselves over the real TLS exporter, and
// somebody in the middle who holds both P-256 keys and still cannot pass one side's proof on to the other.
import CryptoKit
import Foundation
import Network

setvbuf(stdout, nil, _IOLBF, 0)
var failures = 0, count = 0
func check(_ ok: Bool, _ what: String) {
    count += 1
    print("\(ok ? "ok" : "FAIL") \(what)")
    if !ok { failures += 1 }
}
func eq<T: Equatable>(_ a: T, _ b: T, _ what: String) { check(a == b, a == b ? what : "\(what): \(a) (want \(b))") }
typealias Q = QuantumIdentity

// MARK: - What is signed

func bytes(_ b: UInt8, _ n: Int = 32) -> Data { Data(repeating: b, count: n) }
let secret = bytes(1), mac = bytes(2), device = bytes(3)
let base = Q.message(role: .device, exporter: secret, own: device, peer: mac)!
eq(base, Data("sill-pq-identity-v1device".utf8) + secret + device + mac, "the message, byte for byte: the purpose, the role, the connection's secret, own, peer")
eq(Q.exporterLabel, "EXPORTER-sill-pq-identity-v1", "the exporter's label never changes")
let others: [(String, Data?)] = [
    ("the other role", Q.message(role: .mac, exporter: secret, own: device, peer: mac)),
    ("another connection's secret", Q.message(role: .device, exporter: bytes(9), own: device, peer: mac)),
    ("another own key", Q.message(role: .device, exporter: secret, own: bytes(9), peer: mac)),
    ("another peer", Q.message(role: .device, exporter: secret, own: device, peer: bytes(9))),
    ("own and peer changed about", Q.message(role: .device, exporter: secret, own: mac, peer: device))]
for (what, m) in others { check(m != nil && m != base, "another message for \(what)") }
eq(Set(others.compactMap(\.1)).count, others.count, "and each its own")
for (e, o, p) in [(31, 32, 32), (32, 31, 32), (32, 32, 31), (33, 32, 32), (0, 32, 32), (32, 0, 32), (32, 32, 64)] {
    check(Q.message(role: .mac, exporter: bytes(1, e), own: bytes(2, o), peer: bytes(3, p)) == nil, "no message for \(e), \(o), \(p) bytes")
}

// MARK: - Who takes it

check(!Q.takes(nil) && !Q.takes(0) && !Q.takes(-1) && Q.takes(1) && Q.takes(2), "a peer that says 1 or more takes it; none, 0 and less do not")
eq(Q.said, Q.isSupported ? 1 : 0, "this side says 1 with ML-DSA, 0 without")
eq(Q.isSupported, ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 26, "ML-DSA from macOS 26")

// MARK: - What a proof says

func payload(_ p: IdentityProof) -> Data { Wire.encode(p) }
let key = bytes(7, Q.keyBytes), sig = bytes(8, Q.signatureBytes)
let whole = Q.proof(key: key, signature: sig)
eq(Q.read(payload(whole)), .proof(key: key, signature: sig), "a proof, there and back")
check(payload(whole).count < 8192 && payload(whole).count < Q.maxPayload, "it weighs \(payload(whole).count) bytes")
func changed(_ change: (inout IdentityProof) -> Void) -> Data { var p = whole; change(&p); return payload(p) }
eq(Q.read(changed { $0.v = 2 }), .later, "a later form: not for this build to judge")
eq(Q.read(changed { $0.alg = "ML-DSA-87" }), .later, "another algorithm: the same")
eq(Q.read(changed { $0.v = 2; $0.alg = nil; $0.key = nil; $0.sig = nil }), .later, "a later form without this one's fields")
for (what, p) in [("no form", changed { $0.v = nil }), ("form 0", changed { $0.v = 0 }), ("no algorithm", changed { $0.alg = nil }),
                  ("no key", changed { $0.key = nil }), ("no signature", changed { $0.sig = nil }),
                  ("a short key", changed { $0.key = Base64URL.encode(key.dropLast()) }), ("a long key", changed { $0.key = Base64URL.encode(key + [0]) }),
                  ("a short signature", changed { $0.sig = Base64URL.encode(sig.dropLast()) }), ("a key that is not base64url", changed { $0.key = "no key!" }),
                  ("nothing", Data()), ("{}", Data("{}".utf8)), ("not JSON", Data("no".utf8)), ("a number for the form", Data(#"{"v":"1"}"#.utf8))] {
    eq(Q.read(p), .bad, "\(what): no proof")
}
var heavy = payload(whole); heavy.append(Data(repeating: 0x20, count: Q.maxPayload - heavy.count))
eq(Q.read(heavy), .proof(key: key, signature: sig), "a proof at the cap, spaces and all")
eq(Q.read(heavy + Data(" ".utf8)), .bad, "past the cap: no proof")

// MARK: - What it changes: every checked proof against every pin

let mine = bytes(0x11), other = bytes(0x22)
let table: [(Q.Checked, Data?, Bool, Q.Verdict)] = [
    (.good(mine), nil, true, .enroll(mine)), (.good(mine), mine, true, .proved), (.good(mine), other, true, .refuse),
    (.bad, nil, true, .ignored), (.bad, mine, true, .refuse),
    (.unreadable, nil, true, .ignored), (.unreadable, mine, true, .ignored),
    (.good(mine), nil, false, .ignored), (.good(mine), mine, false, .ignored), (.good(mine), other, false, .ignored),
    (.bad, nil, false, .ignored), (.bad, mine, false, .ignored), (.unreadable, mine, false, .ignored)]
for (c, pin, paired, want) in table {
    eq(Q.judge(c, pin: pin, paired: paired), want, "\(c == .bad ? "a wrong proof" : c == .unreadable ? "one that cannot be judged" : "a good proof"), \(pin == nil ? "no pin" : pin == mine ? "its pin" : "another's pin"), \(paired ? "paired" : "not paired")")
}
for (v, pin, over, want) in [(Q.Verdict.enroll(mine), Data?.none, false, Q.Standing.proved), (.proved, mine, false, .proved), (.proved, mine, true, .proved),
                             (.ignored, mine, false, .waiting), (.ignored, mine, true, .missing), (.ignored, nil, true, .waiting), (.refuse, mine, false, .missing)] {
    eq(Q.standing(v, pin: pin, graceOver: over, takes: true), want, "standing: \(v == .ignored ? "nothing said" : "a verdict"), \(pin == nil ? "no pin" : "a pin"), the wait \(over ? "over" : "on")")
}
for takes in [false, true] {
    eq(Q.standing(nil, pin: mine, graceOver: true, takes: takes), .missing, "a peer with a pin that sent nothing: missing, once the wait is over, whatever it says (the field taken out, an older Sill)")
}
eq(Q.standing(nil, pin: mine, graceOver: false, takes: false), Q.Standing.none, "  …not before")
eq(Q.standing(nil, pin: mine, graceOver: false, takes: true), .waiting, "  …one that says it proves one: awaited")
eq(Q.standing(nil, pin: nil, graceOver: true, takes: true), .waiting, "  …for as long as it takes, with nothing to miss")
eq(Q.standing(nil, pin: nil, graceOver: true, takes: false), Q.Standing.none, "a peer without a pin that sent nothing: nothing to say (an older peer)")
eq(Q.pin(Base64URL.encode(mine)), mine, "a pin, read back")
for bad in [nil, "", "x", Base64URL.encode(mine.dropLast()), Base64URL.encode(mine + [0]), "not base64!"] as [String?] {
    eq(Q.pin(bad), nil, "\(bad ?? "none") is no pin")
}

// MARK: - The words

let hybrid = KeyExchange.sample(offered: true, chosen: true), classical = KeyExchange.sample(offered: false, chosen: false)
let onMac = KeyExchange.Side.mac(device: "Kitchen iPad", kind: "iPad"), onDevice = KeyExchange.Side.device(mac: "Studio", device: "iPhone")
let noName = KeyExchange.Side.device(mac: "the Mac", device: "iPad"), noon = Date(timeIntervalSince1970: 1_798_218_000)
func told(_ e: KeyExchange?, _ s: Q.Standing, _ side: KeyExchange.Side) -> ConnectionDetails? {
    ConnectionDetails(ConnectionFacts(exchange: e, standing: s, pairedAt: noon.addingTimeInterval(-86_400)), side: side, ownSystem: 27, now: noon)
}
func lines(_ e: KeyExchange?, _ s: Q.Standing, _ side: KeyExchange.Side) -> [String] { told(e, s, side).map { [$0.line, $0.more].compactMap { $0 } } ?? [] }
func identity(_ d: ConnectionDetails?) -> String? { d?.rows.first { $0.name == "Identity" }?.value }
eq(lines(hybrid, .none, onMac), ["Quantum-safe connection"], "the connection alone, as step 2 has it")
eq(lines(hybrid, .waiting, onMac), ["Quantum-safe connection"], "a proof still to come: no more than that")
eq(lines(hybrid, .proved, onMac), ["Quantum-safe connection and identity"], "both, on the Mac")
eq(lines(hybrid, .proved, onDevice), ["Quantum-safe connection and identity"], "both, on the device")
eq(lines(hybrid, .missing, onMac), ["Quantum-safe connection", "Kitchen iPad didn\u{2019}t show its newer key this time"], "a device with a pin and no proof")
eq(lines(hybrid, .missing, onDevice), ["Quantum-safe connection", "Studio didn\u{2019}t show its newer key this time"], "a Mac with a pin and no proof")
eq(told(hybrid, .missing, onDevice)?.spoken, "Quantum-safe connection. Studio didn\u{2019}t show its newer key this time", "  \u{2026}both spoken")
eq(lines(classical, .proved, onMac), ["Encrypted, not quantum-safe: needs iPadOS 26 or later on Kitchen iPad"], "a classical connection is never called safe, whoever proved what")
eq(lines(nil, .proved, onMac), [], "hellos not read: nothing about them")
eq(lines(nil, .waiting, onMac), [], "  \u{2026}nor of a proof still to come")
eq(lines(nil, .missing, noName), ["The Mac didn\u{2019}t show its newer key this time"], "a Mac that said no name begins the line")
eq(lines(nil, .missing, onDevice), ["Studio didn\u{2019}t show its newer key this time"], "  \u{2026}a missing proof is still said")
eq(told(nil, .missing, onDevice)?.title, "Encrypted connection", "  \u{2026}its card claims no more than that")
eq([told(hybrid, .none, onMac), told(hybrid, .waiting, onMac), told(hybrid, .missing, onMac), told(hybrid, .proved, onMac), told(classical, .proved, onMac), told(nil, .missing, onMac)].map { $0?.mark },
   [.safe, .safe, .safe, .both, .lock, .lock], "the mark: joined only where both hold, a lock where the connection is classical or not known")
eq(told(hybrid, .proved, onDevice)?.title, "Quantum-safe connection and identity", "the card's title, both")
let stays = "A recording of this connection should stay closed, even to a quantum computer."
eq(told(hybrid, .proved, onDevice)?.sentences, [stays, "Studio proved who it is with a key made for that too."], "the card, both")
eq(told(hybrid, .none, onDevice)?.sentences, [stays, "The Sill on Studio has no newer key of its own yet."], "the card, an older Sill")
eq(told(hybrid, .none, noName)?.sentences.last, "The Sill on the Mac has no newer key of its own yet.", "  \u{2026}on a Mac that said no name")
eq(told(hybrid, .waiting, onDevice)?.sentences, [stays, "Studio hasn\u{2019}t proved its newer key on this connection yet."], "the card, a proof still to come")
eq(told(hybrid, .missing, onDevice)?.sentences, [stays, "Studio showed the key from pairing, but not its newer one. An older Sill on it can be the reason."], "the card, a key missing")
eq(told(classical, .proved, onDevice)?.sentences.count, 1, "the card, classical: nothing of an identity that is no help to it")
eq([Q.Standing.none, .waiting, .proved, .missing].map { identity(told(hybrid, $0, onMac)) }, ["From pairing", "Not proved yet", "ML-DSA-65, proved", "Newer key not shown"], "the card's Identity row")
check(identity(told(hybrid, .proved, onMac))!.hasPrefix(Q.algorithm), "  \u{2026}by the algorithm's own name")

// MARK: - When a key is made, used or left: every state, at a connection and after a pairing

typealias P = QuantumKeyPolicy
let rule: [(P.Held, Bool, P.Step, P.Step)] = [      // held, noted, at a connection, as a person pairs
    (.works, true, .use, .use), (.works, false, .use, .use),
    (.missing, false, .make, .leave), (.missing, true, .leave, .make),
    (.refused, true, .leave, .make), (.refused, false, .leave, .make),
    (.damaged, true, .leave, .make), (.damaged, false, .leave, .make),
    (.later, true, .leave, .leave), (.later, false, .leave, .leave),
    (.unread, true, .leave, .leave), (.unread, false, .leave, .leave)]
check(rule.count == P.Held.allCases.count * 2, "every state of the store is in the table")
for (held, noted, connection, pairing) in rule {
    eq(P.connecting(held, noted: noted), connection, "a connection, the key \(held), \(noted ? "one known of" : "none known of")")
    eq(P.pairing(held, noted: noted), pairing, "a pairing, the key \(held), \(noted ? "one known of" : "none known of")")
}
for held in P.Held.allCases {
    for again in P.Held.allCases {
        for answers in [false, true] {
            let want = held == again && (held == .missing || held == .damaged || held == .refused && answers)
            eq(P.replaces(held, again: again, enclaveAnswers: answers), want, "replaced: \(held), then \(again), an Enclave that \(answers ? "answers" : "does not answer")")
        }
    }
}
eq(Q.newDeviceKey(mac: "Studio", away: false), "This device has a new key since it paired with Studio. Tap it to pair again.", "the Mac's words for a device's other key")
eq(Q.newDeviceKey(mac: "Studio", away: true), "This device has a new key since it paired with Studio. Pair it again from Sill\u{2019}s Settings on the Mac.", "  …away, where a tap cannot pair")
eq(Q.newMacKeyAway(mac: "Studio", device: "iPad"), "Studio has a new key since this iPad paired. Pair it again from Sill\u{2019}s Settings on the Mac.", "the device's words for the Mac's other key, away")

// MARK: - The keys: made once, used only once kept, replaced only at a pairing

final class Store {
    var kept: Data?, note: Data?, writes = 0, overs = 0
    var readFails = false, writeFails = false, loses = false, noteFails = false
    /// Runs at each read: what changes between two looks.
    var atRead: ((Int) -> Void)?, reads = 0
    struct Broken: Error {}
    func read() throws -> Data? { reads += 1; atRead?(reads); if readFails { throw Broken() }; return kept }
    func write(_ d: Data, _ over: Bool) throws {
        writes += 1; if over { overs += 1 }
        if writeFails || (kept != nil) != over { throw Broken() }     // as the Keychain: an add never replaces, an update never adds
        if !loses { kept = d }
    }
    func keys(_ enclave: Bool) -> QuantumKeys.Store {
        QuantumKeys.Store(enclave: enclave, read: read, write: write, note: { if self.noteFails { throw Broken() }; return self.note }, setNote: { if self.noteFails { throw Broken() }; self.note = $0 })
    }
    func load(enclave: Bool = false, own: Data = mac) -> QuantumKeys.Loaded { QuantumKeys.load(own: own, in: keys(enclave)) }
    func load(by m: QuantumKeys.Maker) -> QuantumKeys.Loaded { QuantumKeys.load(own: mac, in: keys(true), by: m) }
    func renew(enclave: Bool = false, own: Data = mac) -> QuantumKeys.Renewed { QuantumKeys.renew(own: own, in: keys(enclave)) }
    func renew(enclave: Bool = true, by m: QuantumKeys.Maker) -> QuantumKeys.Renewed { QuantumKeys.renew(own: mac, in: keys(enclave), by: m) }
}
func signer(_ l: QuantumKeys.Loaded) -> QuantumSigner? { if case .signer(let s, _) = l { return s }; return nil }
func made(_ l: QuantumKeys.Loaded) -> Bool? { if case .signer(_, let m) = l { return m }; return nil }
func why(_ l: QuantumKeys.Loaded) -> String { if case .unusable(let w) = l { return w }; return "" }
func signer(_ r: QuantumKeys.Renewed) -> QuantumSigner? { if case .made(let s, _) = r { return s }; return nil }
func word(_ r: QuantumKeys.Renewed) -> String { switch r { case .made: return "made"; case .nothing: return "nothing"; case .left: return "left" } }

guard Q.isSupported else {
    let store = Store()
    if case .unsupported = store.load() { check(store.writes == 0, "no ML-DSA here: nothing made, nothing kept") } else { check(false, "no ML-DSA here: unsupported") }
    check(word(store.renew()) == "nothing" && store.reads == 0, "  …nor at a pairing")
    print(failures == 0 ? "quantum-identity: \(count) checks passed (no ML-DSA on this system)" : "quantum-identity: \(failures) FAILED")
    exit(failures == 0 ? 0 : 1)
}
let store = Store()
check(word(store.renew()) == "nothing" && store.writes == 0, "a pairing before any key: none made, the first connection that asks makes it")
let first = store.load()
check(made(first) == true && store.writes == 1 && store.overs == 0, "no key yet: one is made and kept")
check(store.kept?.count == 33 && store.kept?.first == 1, "a software key: its 32-byte seed after the form's byte")
eq(store.note, mac, "  …and the note that there is one, by the P-256 key beside it")
let again = store.load()
check(made(again) == false && store.writes == 1 && signer(again)?.publicKey == signer(first)?.publicKey, "the next launch: the same key, nothing written")
eq(signer(first)?.publicKey.count, Q.keyBytes, "the public key's size")
check(word(store.renew()) == "nothing" && store.writes == 1, "a pairing with a key that works: it stays")
do {
    let s = Store(); s.readFails = true
    check(signer(s.load()) == nil && s.writes == 0, "a store that cannot be read now: no key, and none made in its place")
    check(word(s.renew()) == "left" && s.writes == 0, "  …nor at a pairing")
    let n = Store(); n.noteFails = true
    check(signer(n.load()) == nil && n.writes == 0 && word(n.renew()) == "left", "a note that cannot be read: as a key that cannot")
    let w = Store(); w.writeFails = true
    check(signer(w.load()) == nil && w.kept == nil && w.note == nil, "one that cannot be kept is not used")
    let l = Store(); l.loses = true
    check(signer(l.load()) == nil && l.writes == 1, "one the store does not give back is not used")
    let o = Store(); o.kept = store.kept
    check(made(o.load()) == false && o.note == mac, "a key from before there were notes: used, and noted")

    // Gone, with the note still there: no other key at a connection, one at a pairing.
    let g = Store(); g.note = mac
    check(signer(g.load()) == nil && g.writes == 0 && why(g.load()).contains("pairing again"), "the key gone, its note there: none made at a connection, and the log says what helps")
    let fresh = signer(g.renew())
    check(fresh != nil && g.writes == 1 && g.overs == 0, "  …one made as a person pairs")
    check(signer(g.load())?.publicKey == fresh?.publicKey && made(g.load()) == false, "  …and it is the key from then on")
    g.kept = nil
    check(made(g.load(own: device)) == true && g.note == device, "the P-256 key another one too: somebody new, so a connection makes the key")

    for (what, record) in [("empty", Data()), ("a short seed", Data([1]) + bytes(1, 31)), ("a form not known", Data([9]) + bytes(1))] {
        let d = Store(); d.kept = record; d.note = mac
        check(signer(d.load()) == nil && d.kept == record && d.writes == 0, "a stored key that cannot be used (\(what)): none at a connection, and it stays as it is")
        let r = d.renew(), later = record.first == 9
        check(later ? word(r) == "left" && d.kept == record && d.writes == 0 : signer(r) != nil && d.overs == 1 && signer(d.load())?.publicKey == signer(r)?.publicKey,
              later ? "  …nor at a pairing: a later Sill may be put back and use it" : "  …replaced in one step as a person pairs")
        check(later || word(d.renew()) == "nothing", "  …once: the next pairing finds a key that works")
        check(later != why(Store.with(record).load()).contains("pairing again"), "  …the log says that pairing again helps only where it does")
    }
    let f = Store(); f.kept = Data([1]); f.writeFails = true
    check(word(f.renew()) == "left" && f.kept == Data([1]), "the new one cannot be kept: the old record stays")
    let b = Store(); b.kept = Data([1]); b.loses = true
    check(word(b.renew()) == "left", "the new one not given back: not used")
}
extension Store { static func with(_ record: Data) -> Store { let s = Store(); s.kept = record; s.note = mac; return s } }

/// A Secure Enclave made up of software keys: it opens every record sealed for it and signs only for those of `life`, as a real
/// one does (measured on macOS 27.3: a sealed form with one bit changed opens, and fails to sign with CryptoTokenKit's -3).
final class Chip {
    var life: UInt8 = 1, answers = true, makes = 0
    var maker: QuantumKeys.Maker {
        let real = QuantumKeys.Maker.cryptoKit
        return QuantumKeys.Maker(make: { enclave in
            guard enclave, self.answers else { return real.make(false) }
            self.makes += 1
            return Data([QuantumKeys.enclaveForm, self.life]) + real.make(false)!.dropFirst()
        }, open: { record in
            guard record.first == QuantumKeys.enclaveForm else { return real.open(record) }
            guard record.count == 34, let inner = real.open(Data([QuantumKeys.softwareForm]) + record.dropFirst(2)) else { return nil }
            let life = record[record.startIndex + 1]
            return QuantumSigner(publicKey: inner.publicKey, inEnclave: true) { self.answers && life == self.life ? inner.signed($0) : nil }
        })
    }
}
do {
    let chip = Chip(), s = Store(), old = signer(s.load(by: chip.maker))!, record = s.kept
    check(old.inEnclave && word(s.renew(by: chip.maker)) == "nothing" && s.kept == record, "a key the Secure Enclave uses: a pairing leaves it")
    // The device erased and restored from its own backup: the record is back, the Enclave that sealed it is not.
    chip.life = 2
    check(signer(s.load(by: chip.maker)) == nil && s.kept == record && chip.makes == 1, "an Enclave that refuses it: nothing at a connection, however often")
    check(signer(s.load(by: chip.maker)) == nil && s.kept == record && chip.makes == 1, "  …the record as it was")
    let new = signer(s.renew(by: chip.maker))
    check(new?.inEnclave == true && new?.publicKey != old.publicKey && s.overs == 1, "  …as a person pairs: a new key in the old one's place")
    check(signer(s.load(by: chip.maker))?.publicKey == new?.publicKey && s.writes == 2, "  …used from then on")
    let p = new!.proof(role: .device, exporter: secret, own: device, peer: mac)!
    let on = Q.check(p, signer: .device, exporter: secret, signerP256: device, readerP256: mac, verify: QuantumKeys.verify)
    eq(Q.judge(on, pin: old.fingerprint, paired: true), .refuse, "a Mac that knew the old key ends the session: it asks to pair once more")
    eq(Q.judge(on, pin: nil, paired: true), .enroll(new!.fingerprint), "the Mac just paired with, whose record has no pin, takes the new one")

    // An Enclave that answers nobody just now says nothing of the key.
    chip.answers = false
    let now = s.kept
    check(signer(s.load(by: chip.maker)) == nil && word(s.renew(by: chip.maker)) == "left" && s.kept == now, "an Enclave that answers nobody: the key stays, at a pairing too")
    chip.answers = true
    check(signer(s.load(by: chip.maker))?.publicKey == new?.publicKey, "  …and is used again once it answers")
    // Busy at the first look alone.
    s.reads = 0; chip.answers = false
    var made = 0
    let slow = QuantumKeys.Maker(make: { chip.answers = true; made += 1; return chip.maker.make($0) }, open: { chip.maker.open($0) })
    check(word(s.renew(by: slow)) == "left" && made == 1 && s.kept == now, "refused at the first look and not at the second: it stays")
    // The record put back between the two looks.
    let r = Store(); r.note = mac; r.atRead = { if $0 == 2 { r.kept = now } }
    check(word(r.renew(by: chip.maker)) == "left" && r.kept == now, "gone at the first look and back at the second: it stays")
    // A store that may go to another machine keeps a software key, on the word of an Enclave that answers.
    let c = Store(); c.kept = Data([QuantumKeys.enclaveForm]) + bytes(9, 40)
    check(signer(c.renew(enclave: false, by: chip.maker))?.inEnclave == false && c.kept?.first == QuantumKeys.softwareForm, "a sealed key carried to another machine: a software one in its place")
}
// Only where this Mac has a Secure Enclave with ML-DSA; a virtual machine (CI) makes a software one, by the same call.
let sealed = Store()
if let s = signer(sealed.load(enclave: true)) {
    check(s.inEnclave == (sealed.kept?.first == 2), "asked for the Secure Enclave: made in \(s.inEnclave ? "it" : "software, for it has none here")")
    check(signer(sealed.load(enclave: true))?.publicKey == s.publicKey && sealed.writes == 1, "  …and found again")
    let p = s.proof(role: .mac, exporter: secret, own: mac, peer: device)!
    eq(Q.check(p, signer: .mac, exporter: secret, signerP256: mac, readerP256: device, verify: QuantumKeys.verify), .good(s.fingerprint), "  …its proof holds")
    if s.inEnclave {
        // One bit of the sealed form: this Mac's own Enclave refuses it, as it would one sealed before an erase.
        let e = Store(); e.note = mac; e.kept = sealed.kept
        e.kept![e.kept!.startIndex + 1000] ^= 1
        let bad = e.kept
        check(signer(e.load(enclave: true)) == nil && e.kept == bad, "  …one bit of it changed: the real Enclave refuses it, and a connection leaves it")
        let n = signer(e.renew(enclave: true))
        check(n?.inEnclave == true && signer(e.load(enclave: true))?.publicKey == n?.publicKey, "  …and a pairing puts a new one of the real Enclave in its place")
    }
} else { check(false, "asked for the Secure Enclave: a key, there or in software") }

// MARK: - A real proof, checked every wrong way

let its = signer(first)!, another = signer(Store().load())!
let proof = its.proof(role: .device, exporter: secret, own: device, peer: mac)!
func judged(_ p: Data, signer: Q.Role = .device, exporter: Data? = secret, own: Data = device, reader: Data = mac) -> Q.Checked {
    Q.check(p, signer: signer, exporter: exporter, signerP256: own, readerP256: reader, verify: QuantumKeys.verify)
}
eq(judged(proof), .good(its.fingerprint), "a real proof holds for its connection")
eq(judged(proof, exporter: bytes(9)), .bad, "replayed on another connection: wrong")
eq(judged(proof, signer: .mac), .bad, "a device's proof sent back as the Mac's: wrong")
eq(judged(proof, own: bytes(9)), .bad, "beside another P-256 key: wrong")
eq(judged(proof, reader: bytes(9)), .bad, "made for another Mac: wrong")
eq(judged(proof, exporter: nil), .unreadable, "this side cannot have the connection's secret: not judged, never refused for it")
eq(judged(another.proof(role: .device, exporter: secret, own: device, peer: mac)!), .good(another.fingerprint), "another key's own proof is good for that key")
eq(Q.judge(judged(another.proof(role: .device, exporter: secret, own: device, peer: mac)!), pin: its.fingerprint, paired: true), .refuse, "  …and refused by the pin")
if var p = Wire.decode(IdentityProof.self, from: proof) {
    p.key = Base64URL.encode(another.publicKey)
    eq(judged(payload(p)), .bad, "its signature under another key: wrong")
    p = Wire.decode(IdentityProof.self, from: proof)!
    var s = Base64URL.decode(p.sig!)!; s[100] ^= 1; p.sig = Base64URL.encode(s)
    eq(judged(payload(p)), .bad, "one bit of the signature: wrong")
}
check(its.proof(role: .mac, exporter: nil, own: mac, peer: device) == nil && its.proof(role: .mac, exporter: bytes(1, 16), own: mac, peer: device) == nil,
      "no secret, or a short one: nothing is signed")
do {
    var signing: [Double] = [], checking: [Double] = [], enclave: [Double] = []
    func ms(_ f: () -> Void) -> Double { let t = DispatchTime.now().uptimeNanoseconds; f(); return Double(DispatchTime.now().uptimeNanoseconds - t) / 1e6 }
    let box = signer(sealed.load(enclave: true))
    for _ in 0..<50 {
        signing.append(ms { _ = its.proof(role: .device, exporter: secret, own: device, peer: mac) })
        checking.append(ms { _ = judged(proof) })
        if let box { enclave.append(ms { _ = box.proof(role: .device, exporter: secret, own: device, peer: mac) }) }
    }
    func median(_ x: [Double]) -> String { x.isEmpty ? "none" : String(format: "%.2f ms", x.sorted()[x.count / 2]) }
    print("  timing (medians of 50, unoptimised code around CryptoKit): sign \(median(signing)), \(box?.inEnclave == true ? "in the Secure Enclave" : "again") \(median(enclave)), check \(median(checking))")
}

// MARK: - On loopback, over RemoteTLS

let q = DispatchQueue(label: "tls")
let macP256 = RemoteIdentity(privateKey: RemoteKey.generate()!)!, deviceP256 = RemoteIdentity(privateKey: RemoteKey.generate()!)!
let macSigner = signer(Store().load())!, deviceSigner = its

/// A listener on 127.0.0.1 with the Mac's P-256 identity; `ready` gets each connection once it is ready.
func listen(_ ready: @escaping (NWConnection) -> Void) -> NWListener {
    let p = RemoteTLS.parameters(tls: RemoteTLS.options(identity: macP256.tls, role: .server, queue: q) { fp, _ in fp == deviceP256.fingerprint }, dialing: false)
    p.requiredInterfaceType = .loopback
    p.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
    let l = try! NWListener(using: p), up = DispatchSemaphore(value: 0)
    l.newConnectionHandler = { c in
        c.stateUpdateHandler = { if case .ready = $0 { ready(c) } }
        c.start(queue: q)
    }
    l.stateUpdateHandler = { if case .ready = $0 { up.signal() } }
    l.start(queue: q)
    _ = up.wait(timeout: .now() + 5)
    return l
}
/// A device's session dial, pinned to the Mac's P-256 key.
func dial(_ l: NWListener) -> NWConnection {
    let p = RemoteTLS.parameters(tls: RemoteTLS.options(identity: deviceP256.tls, role: .client(alpn: RemoteTLS.sessionALPN), verify: { $0 == macP256.fingerprint }, queue: q), dialing: true)
    p.requiredInterfaceType = .loopback
    let c = NWConnection(to: .hostPort(host: "127.0.0.1", port: l.port!), using: p), up = DispatchSemaphore(value: 0)
    c.stateUpdateHandler = { if case .ready = $0 { up.signal() } }
    c.start(queue: q)
    check(up.wait(timeout: .now() + 10) == .success, "a session is ready")
    return c
}
func exporter(_ c: NWConnection) -> Data? { RemoteTLS.exporter(c, label: Q.exporterLabel, length: Q.exporterBytes) }
final class Accepted: @unchecked Sendable {
    let lock = NSLock(), came = DispatchSemaphore(value: 0)
    var list: [NWConnection] = []
    func add(_ c: NWConnection) { lock.lock(); list.append(c); lock.unlock(); came.signal() }
    func next() -> NWConnection { _ = came.wait(timeout: .now() + 10); lock.lock(); defer { lock.unlock() }; return list.last! }
}
let accepted = Accepted(), listener = listen(accepted.add)
let c1 = dial(listener), s1 = accepted.next(), c2 = dial(listener), s2 = accepted.next()
let e1 = exporter(c1), e2 = exporter(c2)
check(e1?.count == 32 && e1 == exporter(s1), "both ends of a session have the same secret")
check(e2?.count == 32 && e2 == exporter(s2) && e1 != e2, "another session between the same two has another")
check(RemoteTLS.exporter(c1, label: "EXPORTER-sill-something-else", length: 32) != e1, "another label, another secret")
let plain = NWConnection(host: "127.0.0.1", port: listener.port!, using: .tcp)
check(exporter(plain) == nil, "a connection that is not TLS has none")

/// Sends `data` one way and gives what arrives (the length first).
func carry(_ data: Data, from a: NWConnection, to b: NWConnection) -> Data {
    let came = DispatchSemaphore(value: 0)
    var got = Data()
    a.send(content: data, completion: .contentProcessed { _ in })
    b.receive(minimumIncompleteLength: data.count, maximumLength: data.count) { d, _, _, _ in got = d ?? Data(); came.signal() }
    _ = came.wait(timeout: .now() + 10)
    return got
}
// As the two apps do it: each signs over its own end's secret, each checks over its own.
let fromDevice = carry(deviceSigner.proof(role: .device, exporter: exporter(c1), own: deviceP256.fingerprint, peer: macP256.fingerprint)!, from: c1, to: s1)
eq(Q.check(fromDevice, signer: .device, exporter: exporter(s1), signerP256: RemoteTLS.peerFingerprint(s1)!, readerP256: macP256.fingerprint, verify: QuantumKeys.verify),
   .good(deviceSigner.fingerprint), "the device's proof, across the session, holds on the Mac")
let fromMac = carry(macSigner.proof(role: .mac, exporter: exporter(s1), own: macP256.fingerprint, peer: RemoteTLS.peerFingerprint(s1)!)!, from: s1, to: c1)
eq(Q.check(fromMac, signer: .mac, exporter: exporter(c1), signerP256: RemoteTLS.peerFingerprint(c1)!, readerP256: deviceP256.fingerprint, verify: QuantumKeys.verify),
   .good(macSigner.fingerprint), "the Mac's proof, across the session, holds on the device")
// Somebody in the middle with both P-256 keys (what a quantum computer would give them): the device's session ends at them
// (c1/s1), theirs goes on to the Mac (c2/s2), and everything is passed on. The proof was made for the first.
eq(Q.check(fromDevice, signer: .device, exporter: exporter(s2), signerP256: RemoteTLS.peerFingerprint(s2)!, readerP256: macP256.fingerprint, verify: QuantumKeys.verify),
   .bad, "passed on by somebody in the middle who holds both P-256 keys: wrong")
eq(Q.judge(.bad, pin: deviceSigner.fingerprint, paired: true), .refuse, "  …and the session is refused")
for c in [c1, c2, s1, s2] { c.cancel() }
listener.cancel()

print(failures == 0 ? "quantum-identity: \(count) checks passed" : "quantum-identity: \(failures) of \(count) FAILED")
exit(failures == 0 ? 0 : 1)
