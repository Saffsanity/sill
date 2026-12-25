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

    /// The kind 66 payload for one connection; nil when the connection's secret is not to be had or the key does not sign now.
    public func proof(role: QuantumIdentity.Role, exporter: Data?, own: Data, peer: Data) -> Data? {
        guard let exporter, let message = QuantumIdentity.message(role: role, exporter: exporter, own: own, peer: peer),
              let signature = signing(message) else { return nil }
        return Wire.encode(QuantumIdentity.proof(key: publicKey, signature: signature))
    }
}

/// Making, keeping and reading that key (docs/post-quantum-plan.md, step 3), with CryptoKit's public API: ML-DSA-65 is in it
/// from macOS 26 and iOS 26, in software and in the Secure Enclave. Where the store keeps a thing on this device alone, the
/// Secure Enclave makes the key when it can (what is stored is then its own sealed form, of use to no other machine); else,
/// and wherever the Enclave refuses, it is a software key, whose 32-byte seed is stored as P-256's key is.
///
/// One rule above all, P-256's own (DeviceKeyPolicy, #140): a key is made only when the store says there is none, and used
/// only once the store has given it back. The other side pins it at the first proof, so a key that the next launch would not
/// find, or a second one made over one that could not be read for a moment, would be refused from then on.
public enum QuantumKeys {
    public enum Loaded: Sendable {
        case signer(QuantumSigner, made: Bool)
        /// This system has no ML-DSA.
        case unsupported
        /// There is a key that cannot be used now, or none that could be kept. Nothing is proved this time, and nothing replaced.
        case unusable(String)
    }

    /// The record's first byte, before the seed or the Enclave's sealed form.
    static let softwareForm: UInt8 = 1, enclaveForm: UInt8 = 2

    /// The key `read` gives, or one made now and kept by `write`. `enclave`: the store keeps things on this device alone.
    public static func load(enclave: Bool, read: () throws -> Data?, write: (Data) throws -> Void) -> Loaded {
        guard #available(macOS 26, iOS 26, *) else { return .unsupported }
        do {
            if let stored = try read() {
                guard let signer = signer(stored) else { return .unusable("the stored key can\u{2019}t be used") }
                return .signer(signer, made: false)
            }
        } catch { return .unusable("\(error)") }
        guard let stored = make(enclave: enclave) else { return .unusable("no ML-DSA key could be made") }
        do {
            try write(stored)
            guard try read() == stored else { return .unusable("the new key wasn\u{2019}t given back") }
        } catch { return .unusable("\(error)") }
        guard let signer = signer(stored) else { return .unusable("the new key can\u{2019}t be used") }
        return .signer(signer, made: true)
    }

    /// CryptoKit's own check, for `QuantumIdentity.check`; false on a system without ML-DSA, which never takes a proof.
    public static func verify(key: Data, signature: Data, message: Data) -> Bool {
        guard #available(macOS 26, iOS 26, *), let k = try? MLDSA65.PublicKey(rawRepresentation: key) else { return false }
        return k.isValidSignature(signature, for: message)
    }

    @available(macOS 26, iOS 26, *)
    static func make(enclave: Bool) -> Data? {
        if enclave, SecureEnclave.isAvailable, let key = try? SecureEnclave.MLDSA65.PrivateKey(),
           // One signature before it is kept: a chip whose Enclave makes the key and cannot use it gets the software one.
           let signature = try? key.signature(for: Data("sill".utf8)), key.publicKey.isValidSignature(signature, for: Data("sill".utf8)) {
            return Data([enclaveForm]) + key.dataRepresentation
        }
        return (try? MLDSA65.PrivateKey()).map { Data([softwareForm]) + $0.seedRepresentation }
    }

    @available(macOS 26, iOS 26, *)
    static func signer(_ stored: Data) -> QuantumSigner? {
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
