import CryptoKit
import Foundation

// A post-quantum identity beside each side's P-256 key (docs/post-quantum-plan.md, step 3): a second key, ML-DSA-65, kept with
// the first, and proved on every connection by a signature over that connection's own TLS secret (kind 66). P-256 stays what
// admits a device and what a device pins: nothing here lets anybody in. Both have to hold.
//
// This file is the rules alone (Foundation, and CryptoKit for SHA-256), checked in Tests/checks/quantum-identity: what is
// signed, what a proof says, what it changes, what a person is told. The keys are QuantumKeys.swift's.

/// Kind 66, both ways, once a connection: JSON. The host sends it to a device whose hello says `pqIdentity` 1 or more, on a
/// session of a paired key; the device to a host whose window list says it, once the Mac is proven to be one it paired with
/// (MacTrust). Every field optional, as everywhere.
public struct IdentityProof: Codable, Sendable, Equatable {
    /// 1. A later form of the proof says another, which this build cannot read (`QuantumIdentity.Reading.later`).
    public var v: Int?
    /// "ML-DSA-65".
    public var alg: String?
    /// base64url of the public key's raw bytes (1952).
    public var key: String?
    /// base64url of the signature (3309 bytes) over `QuantumIdentity.message`.
    public var sig: String?

    public init(v: Int? = nil, alg: String? = nil, key: String? = nil, sig: String? = nil) {
        self.v = v; self.alg = alg; self.key = key; self.sig = sig
    }
}

public enum QuantumIdentity {
    // MARK: Who takes it

    /// What the hello and the window list say from a side that proves this identity and reads the other's.
    public static let generation = 1
    /// What this side says in both: 1 where CryptoKit has ML-DSA (macOS 26, iOS 26), 0 on an older system, which so says
    /// plainly that it is the system that lacks it. A Sill from before says nothing at all.
    public static var said: Int { isSupported ? generation : 0 }
    public static var isSupported: Bool { if #available(macOS 26, iOS 26, *) { return true } else { return false } }
    /// Whether the other side takes kind 66.
    public static func takes(_ said: Int?) -> Bool { (said ?? 0) >= generation }

    // MARK: What is signed

    public static let algorithm = "ML-DSA-65"
    public static let keyBytes = 1952
    public static let signatureBytes = 3309
    /// The TLS exporter's label (RFC 8446 §7.5) and length. Never another: both ends must ask for the same secret.
    public static let exporterLabel = "EXPORTER-sill-pq-identity-v1"
    public static let exporterBytes = 32
    static let context = "sill-pq-identity-v1"
    /// How much a proof may weigh: about 7 KB is one.
    public static let maxPayload = 16 << 10

    public enum Role: String, Sendable, CaseIterable { case mac, device }

    /// What the side of `role` signs: the purpose, its role, this TLS connection's own secret (so a proof is worth nothing on
    /// another connection, one through somebody in the middle included, whose two connections have two secrets), and both
    /// P-256 fingerprints, its own first (so the new key is tied to the one the other side knows). Nil unless each is 32
    /// bytes: with those lengths fixed, no two inputs give the same bytes.
    public static func message(role: Role, exporter: Data, own: Data, peer: Data) -> Data? {
        guard exporter.count == exporterBytes, own.count == 32, peer.count == 32 else { return nil }
        return Data(context.utf8) + Data(role.rawValue.utf8) + exporter + own + peer
    }

    /// What is pinned: the SHA-256 of the public key's raw bytes, as P-256's fingerprint is of its own.
    public static func fingerprint(ofKey key: Data) -> Data { Data(SHA256.hash(data: key)) }

    /// A pin as the two records keep it: base64url of 32 bytes; anything else is no pin.
    public static func pin(_ stored: String?) -> Data? {
        stored.flatMap(Base64URL.decode).flatMap { $0.count == 32 ? $0 : nil }
    }

    public static func proof(key: Data, signature: Data) -> IdentityProof {
        IdentityProof(v: 1, alg: algorithm, key: Base64URL.encode(key), sig: Base64URL.encode(signature))
    }

    // MARK: What a proof says

    public enum Reading: Equatable, Sendable {
        case proof(key: Data, signature: Data)
        /// A later form or another algorithm: not something this build can judge. As if none had come.
        case later
        /// Not a proof at all, or one whose parts are not what its form says.
        case bad
    }

    public static func read(_ payload: Data) -> Reading {
        guard payload.count <= maxPayload, let p = Wire.decode(IdentityProof.self, from: payload), let v = p.v, v >= 1 else { return .bad }
        guard v == 1, let alg = p.alg, alg == algorithm else { return p.alg == nil && v == 1 ? .bad : .later }
        guard let key = p.key.flatMap(Base64URL.decode), key.count == keyBytes,
              let signature = p.sig.flatMap(Base64URL.decode), signature.count == signatureBytes else { return .bad }
        return .proof(key: key, signature: signature)
    }

    /// A proof, checked against the connection it came on.
    public enum Checked: Equatable, Sendable {
        /// Its signature holds for this connection; the fingerprint of its key.
        case good(Data)
        case bad
        /// It cannot be judged here: a later form, or this connection's secret could not be had. As if none had come.
        case unreadable
    }

    /// `payload` as the side of `signer` sent it on the connection whose secret is `exporter`: `signerP256` is the key that side
    /// showed in the handshake, `readerP256` this side's own. `verify`: (key, signature, message), CryptoKit's.
    public static func check(_ payload: Data, signer: Role, exporter: Data?, signerP256: Data, readerP256: Data,
                             verify: (_ key: Data, _ signature: Data, _ message: Data) -> Bool) -> Checked {
        switch read(payload) {
        case .bad: return .bad
        case .later: return .unreadable
        case .proof(let key, let signature):
            guard let exporter, let message = message(role: signer, exporter: exporter, own: signerP256, peer: readerP256) else { return .unreadable }
            return verify(key, signature, message) ? .good(fingerprint(ofKey: key)) : .bad
        }
    }

    // MARK: What it changes

    public enum Verdict: Equatable, Sendable {
        /// The first good proof of a peer that has no pin: this key is pinned. Allowed because P-256 has just said who it is,
        /// which is worth something only while P-256 is.
        case enroll(Data)
        /// The pinned key, proved.
        case proved
        /// A pin, and a proof that is wrong or by another key: this session ends, always.
        case refuse
        /// Nothing changes: the peer is not a paired one, or a proof that says nothing with no pin to hold it against.
        case ignored
    }

    /// `paired`: the connection's P-256 key is a paired one, by this side's own record, now.
    public static func judge(_ checked: Checked, pin: Data?, paired: Bool) -> Verdict {
        guard paired else { return .ignored }
        switch checked {
        case .good(let key):
            guard let pin else { return .enroll(key) }
            return key == pin ? .proved : .refuse
        case .bad: return pin == nil ? .ignored : .refuse
        case .unreadable: return .ignored
        }
    }

    // MARK: What a person is told

    /// Where a session stands. `missing`: this peer has a pin and `grace` passed without its proof (an older Sill put back, a
    /// key that could not be read, or somebody who took the field out): shown and logged, never refused (step 6 is that).
    public enum Standing: Equatable, Sendable { case none, proved, missing }

    /// How long after a session begins a proof may take: it is the peer's first message or two, so this is for a slow link.
    public static let grace: Double = 10

    /// The standing once `verdict` came, or once `grace` passed without one (`nil`). A proof that says nothing (`ignored`) is no
    /// proof: the wait for one goes on, and ends in `missing` with a pin.
    public static func standing(_ verdict: Verdict?, pin: Data?, graceOver: Bool) -> Standing {
        switch verdict {
        case .enroll?, .proved?: return .proved
        case .refuse?: return .missing
        case .ignored?, nil: return graceOver && pin != nil ? .missing : .none
        }
    }

    /// The lines under a connected device in Sill for Mac's Settings › Devices, and in the header of the device's Settings: the
    /// connection's (KeyExchange), which says the identity too once both hold, and one more when a proof is missing.
    public static func lines(_ exchange: KeyExchange?, _ standing: Standing, side: KeyExchange.Side, ownSystem: Int) -> [String] {
        var out: [String] = []
        if let exchange {
            out.append(exchange.quantumSafe && standing == .proved ? safeBoth : exchange.line(side, ownSystem: ownSystem))
        }
        if standing == .missing {
            switch side {
            case .mac(let device): out.append(missing(device))
            case .device(let mac, _): out.append(missing(mac))
            }
        }
        return out
    }

    public static let safeBoth = "Quantum-safe connection and identity"
    /// `peer` a name, or "the Mac" for one that said none.
    public static func missing(_ peer: String) -> String { "\(peer == "the Mac" ? "The Mac" : peer) didn\u{2019}t prove its new identity" }
}
