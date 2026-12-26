import CryptoKit
import Foundation

/// This side's ML-DSA-65 key, as whatever signs with it: the public key's raw bytes and the signature. Made only on a system
/// that has ML-DSA, so its users need no availability of their own.
public struct QuantumSigner: Sendable {
    public let publicKey: Data
    /// Whether the Secure Enclave holds it (the log's word).
    public let inEnclave: Bool
    private let signing: @Sendable (Data) -> Data?

    init(publicKey: Data, inEnclave: Bool, signing: @escaping @Sendable (Data) -> Data?) {
        self.publicKey = publicKey; self.inEnclave = inEnclave; self.signing = signing
    }

    public var fingerprint: Data { QuantumIdentity.fingerprint(ofKey: publicKey) }

    func signed(_ message: Data) -> Data? { signing(message) }

    /// Whether it signs now, by one signature that holds.
    var signs: Bool {
        let words = Data("sill".utf8)
        return signed(words).map { QuantumKeys.verify(key: publicKey, signature: $0, message: words) } ?? false
    }

    /// The kind 66 payload for one connection; nil when the connection's secret is not to be had or the key does not sign now.
    public func proof(role: QuantumIdentity.Role, exporter: Data?, own: Data, peer: Data) -> Data? {
        guard let exporter, let message = QuantumIdentity.message(role: role, exporter: exporter, own: own, peer: peer),
              let signature = signing(message) else { return nil }
        return Wire.encode(QuantumIdentity.proof(key: publicKey, signature: signature))
    }
}

/// When a key is used, made or left (docs/post-quantum-plan.md, step 3, "A lost key"): the rule alone, checked in
/// Tests/checks/quantum-identity. The other side pins the key at its first proof, so another key in its place is refused by
/// everybody who knew the first, until they pair once more. So a connection makes one only where there never was one; and one
/// that truly cannot be used is replaced only as a person pairs, which is what clears the pins.
public enum QuantumKeyPolicy {
    /// What the store holds, tried with a signature: the Secure Enclave opens a key it cannot use, and refuses only to sign.
    public enum Held: Equatable, Sendable, CaseIterable {
        case works
        /// The Secure Enclave's sealed form, and it does not sign: sealed by another Enclave, or before this one was erased.
        case refused
        /// Nothing in the record, or a software key that is none.
        case damaged
        /// A form this build does not know: a later Sill's, which may be put back.
        case later
        case missing
        /// The store did not answer: nothing is known, so nothing is done.
        case unread
    }
    public enum Step: Equatable, Sendable { case use, make, leave }

    /// At a connection. `noted`: this very identity had a key before (`QuantumKeys.Store`'s note).
    public static func connecting(_ held: Held, noted: Bool) -> Step {
        switch held {
        case .works: return .use
        case .missing: return noted ? .leave : .make
        case .refused, .damaged, .later, .unread: return .leave
        }
    }

    /// Once a pairing that a person made has succeeded. A key never made waits for the first connection that asks for one.
    public static func pairing(_ held: Held, noted: Bool) -> Step {
        switch held {
        case .works: return .use
        case .missing: return noted ? .make : .leave
        case .refused, .damaged: return .make
        case .later, .unread: return .leave
        }
    }

    /// The last look before the old key goes, the new one in hand: it is held as before (`again`), and a refusal counts only
    /// from a Secure Enclave that has just made a key and signed with it. One that is busy or locked refuses everything.
    public static func replaces(_ held: Held, again: Held, enclaveAnswers: Bool) -> Bool {
        pairing(held, noted: true) == .make && again == held && (held != .refused || enclaveAnswers)
    }
}

/// Making, keeping and reading that key (docs/post-quantum-plan.md, step 3), with CryptoKit's public API: ML-DSA-65 is in it
/// from macOS 26 and iOS 26, in software and in the Secure Enclave. Where the store keeps a thing on this device alone, the
/// Secure Enclave makes the key when it can (what is stored is then its own sealed form, of use to no other machine); else,
/// and wherever the Enclave refuses, it is a software key, whose 32-byte seed is stored as P-256's key is.
///
/// QuantumKeyPolicy says when one is made, and it is used only once the store has given it back: the other side pins it at the
/// first proof, so a key that the next launch would not find would be refused from then on.
public enum QuantumKeys {
    /// Where one side keeps its key and, apart from it, a note that it has had one.
    public struct Store {
        /// It keeps things on this device alone, so a key of this device's Secure Enclave may go into it.
        let enclave: Bool
        let read: () throws -> Data?
        /// `over`: in the old record's place, at once, so there is no moment without either; else only where there is none.
        let write: (_ record: Data, _ over: Bool) throws -> Void
        /// The fingerprint of the P-256 key it was made beside. With that key gone too this is somebody new, whose post-quantum
        /// key nobody knows, and the note counts for nothing.
        let note: () throws -> Data?
        let setNote: (Data) throws -> Void

        public init(enclave: Bool, read: @escaping () throws -> Data?, write: @escaping (_ record: Data, _ over: Bool) throws -> Void,
                    note: @escaping () throws -> Data?, setNote: @escaping (Data) throws -> Void) {
            self.enclave = enclave; self.read = read; self.write = write; self.note = note; self.setNote = setNote
        }
    }

    public enum Loaded: Sendable {
        case signer(QuantumSigner, made: Bool)
        /// This system has no ML-DSA.
        case unsupported
        /// There is a key that cannot be used now, or none that could be kept. Nothing is proved this time, and nothing replaced.
        case unusable(String)
    }

    public enum Renewed: Sendable {
        /// The old key could not be used (why); this one is in its place.
        case made(QuantumSigner, why: String)
        /// The key works, or none was ever made.
        case nothing
        /// It cannot be used, and stays as it is (why).
        case left(String)
    }

    /// The record's first byte, before the seed or the Enclave's sealed form.
    static let softwareForm: UInt8 = 1, enclaveForm: UInt8 = 2

    /// CryptoKit's part, which the check puts others in the place of.
    struct Maker {
        /// A new record, in the Secure Enclave when asked and it can, already tried with a signature.
        let make: (_ enclave: Bool) -> Data?
        let open: (_ record: Data) -> QuantumSigner?
        static let cryptoKit = Maker(make: { QuantumKeys.make(enclave: $0) }, open: { QuantumKeys.open($0) })
    }

    /// For a connection: the key kept beside the P-256 key `own`, or one made now and kept, where there never was one.
    public static func load(own: Data, in store: Store) -> Loaded { load(own: own, in: store, by: .cryptoKit) }

    static func load(own: Data, in store: Store, by maker: Maker) -> Loaded {
        guard QuantumIdentity.isSupported else { return .unsupported }
        let now = look(own: own, in: store, by: maker)
        switch QuantumKeyPolicy.connecting(now.held, noted: now.noted) {
        case .use:
            guard let signer = now.signer else { return .unusable(now.why) }
            if !now.noted { try? store.setNote(own) }       // one from before there were notes
            return .signer(signer, made: false)
        case .leave:
            return .unusable(now.why + (QuantumKeyPolicy.pairing(now.held, noted: now.noted) == .make ? "; pairing again makes a new one" : ""))
        case .make:
            guard let record = maker.make(store.enclave) else { return .unusable("no ML-DSA key could be made") }
            do { return .signer(try keep(record, over: false, own: own, in: store, by: maker), made: true) } catch { return .unusable("\(error)") }
        }
    }

    /// Once a pairing that a person made has succeeded, and never else: a key that cannot be used gives way to a new one. Whoever
    /// knew the old one refuses the new until they pair once more. Nothing the other side sends is asked or read here.
    public static func renew(own: Data, in store: Store) -> Renewed { renew(own: own, in: store, by: .cryptoKit) }

    static func renew(own: Data, in store: Store, by maker: Maker) -> Renewed {
        guard QuantumIdentity.isSupported else { return .nothing }
        let now = look(own: own, in: store, by: maker)
        switch QuantumKeyPolicy.pairing(now.held, noted: now.noted) {
        case .use: return .nothing
        case .leave: return now.held == .missing ? .nothing : .left(now.why)
        case .make: break
        }
        // A refusal is believed of an Enclave that makes a key and uses it now, even where the store takes a software key.
        let witness = now.held == .refused ? maker.make(true) : nil, answers = witness?.first == enclaveForm
        guard let record = store.enclave && answers ? witness : maker.make(store.enclave) else { return .left(now.why + "; no new one could be made") }
        guard QuantumKeyPolicy.replaces(now.held, again: look(own: own, in: store, by: maker).held, enclaveAnswers: answers) else { return .left(now.why + ", this time") }
        do { return .made(try keep(record, over: now.held != .missing, own: own, in: store, by: maker), why: now.why) } catch { return .left("\(error)") }
    }

    /// What the store holds, tried with a signature; whether its note is of `own`; and why the key cannot be used.
    private static func look(own: Data, in store: Store, by maker: Maker) -> (held: QuantumKeyPolicy.Held, noted: Bool, signer: QuantumSigner?, why: String) {
        do {
            let record = try store.read(), noted = try store.note() == own
            guard let record else { return (.missing, noted, nil, "the key there was is gone") }
            switch record.first {
            case nil: return (.damaged, noted, nil, "the stored key is empty")
            case softwareForm?, enclaveForm?:
                if let signer = maker.open(record), signer.signs { return (.works, noted, signer, "") }
                return record.first == enclaveForm ? (.refused, noted, nil, "the Secure Enclave refuses the stored key") : (.damaged, noted, nil, "the stored key is damaged")
            default: return (.later, noted, nil, "the stored key is a later Sill\u{2019}s")
            }
        } catch { return (.unread, false, nil, "\(error)") }
    }

    private struct NotKept: Error, CustomStringConvertible { let description: String }

    /// `record` written, and the key of it once the store gives it back.
    private static func keep(_ record: Data, over: Bool, own: Data, in store: Store, by maker: Maker) throws -> QuantumSigner {
        try store.write(record, over)
        guard try store.read() == record else { throw NotKept(description: "the new key wasn\u{2019}t given back") }
        guard let signer = maker.open(record) else { throw NotKept(description: "the new key can\u{2019}t be used") }
        try? store.setNote(own)     // one that is not kept is written at the next launch
        return signer
    }

    /// CryptoKit's own check, for `QuantumIdentity.check`; false on a system without ML-DSA, which never takes a proof.
    public static func verify(key: Data, signature: Data, message: Data) -> Bool {
        guard #available(macOS 26, iOS 26, *), let k = try? MLDSA65.PublicKey(rawRepresentation: key) else { return false }
        return k.isValidSignature(signature, for: message)
    }

    private static func make(enclave: Bool) -> Data? {
        guard #available(macOS 26, iOS 26, *) else { return nil }
        if enclave, SecureEnclave.isAvailable, let key = try? SecureEnclave.MLDSA65.PrivateKey(),
           // One signature before it is kept: a chip whose Enclave makes the key and cannot use it gets the software one.
           let signature = try? key.signature(for: Data("sill".utf8)), key.publicKey.isValidSignature(signature, for: Data("sill".utf8)) {
            return Data([enclaveForm]) + key.dataRepresentation
        }
        return (try? MLDSA65.PrivateKey()).map { Data([softwareForm]) + $0.seedRepresentation }
    }

    private static func open(_ stored: Data) -> QuantumSigner? {
        guard #available(macOS 26, iOS 26, *) else { return nil }
        let form = stored.first, body = Data(stored.dropFirst())
        switch form {
        case softwareForm?:
            guard body.count == 32, let key = try? MLDSA65.PrivateKey(seedRepresentation: body, publicKey: nil) else { return nil }
            return QuantumSigner(publicKey: key.publicKey.rawRepresentation, inEnclave: false) { try? key.signature(for: $0) }
        case enclaveForm?:
            guard let key = try? SecureEnclave.MLDSA65.PrivateKey(dataRepresentation: body) else { return nil }
            return QuantumSigner(publicKey: key.publicKey.rawRepresentation, inEnclave: true) { try? key.signature(for: $0) }
        default: return nil
        }
    }
}
