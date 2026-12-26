import Foundation
import Network
import StreamProtocol

/// This Mac's side of the post-quantum identity (docs/post-quantum-plan.md, step 3; the rules are QuantumIdentity's): on each
/// session of a paired key it proves its own ML-DSA key to a device that takes it, and judges the device's proof: the first
/// good one is pinned beside the device's P-256 key, a wrong one with a pin ends the session (goodbye "removed": the device
/// pairs again), and one that never comes is said in Settings › Devices and the log. The session never waits for any of it.
///
/// Nothing runs for a session whose key is not paired, on a macOS without ML-DSA, and for a device that does not say it.
@MainActor
final class QuantumDesk {
    private struct Session {
        let connection: NWConnection
        /// The device's P-256 fingerprint, from the handshake.
        let key: Data
        let name: String
        /// It came through the remote door: a tap there connects and never pairs.
        let away: Bool
        var verdict: QuantumIdentity.Verdict?
        var helloSeen = false
        /// Its hello says it proves an identity.
        var takes = false
        var wait: Task<Void, Never>?
    }
    private var sessions: [ObjectIdentifier: Session] = [:]
    private weak var remote: RemoteAccess?
    private weak var server: StreamServer?
    /// The Mac's key, once asked for: read or made at the first session that needs it, never at launch.
    private var signer: QuantumSigner?
    private var asked = false
    /// A session's standing changed: Settings › Devices.
    var onStanding: ((ObjectIdentifier, QuantumIdentity.Standing) -> Void)?

    init(remote: RemoteAccess, server: StreamServer) {
        self.remote = remote
        self.server = server
        guard QuantumIdentity.isSupported, let own = remote.identity?.fingerprint else { return }
        remote.onPairedWithCode = { [weak self] name in
            // After the pairing's answer has gone, and before the session that follows it.
            Task { @MainActor in self?.renew(as: name) }
        }
        // On the network queue, on the connection it came on: its own secret and the key it showed.
        server.onIdentityProof = { [weak self] connection, payload in
            guard let peer = RemoteTLS.peerFingerprint(connection) else { return }
            let checked = QuantumIdentity.check(payload, signer: .device, exporter: Self.secret(of: connection), signerP256: peer, readerP256: own,
                                                verify: QuantumKeys.verify)
            Task { @MainActor in self?.arrived(ObjectIdentifier(connection), checked) }
        }
    }

    /// The connection's own TLS secret, for the proofs. Any thread.
    nonisolated static func secret(of connection: NWConnection) -> Data? {
        guard QuantumIdentity.isSupported else { return nil }
        return RemoteTLS.exporter(connection, label: QuantumIdentity.exporterLabel, length: QuantumIdentity.exporterBytes)
    }

    /// A session of a paired key began.
    func joined(_ connection: NWConnection, key: Data, name: String, away: Bool) {
        guard QuantumIdentity.isSupported else { return }
        let id = ObjectIdentifier(connection)
        var s = Session(connection: connection, key: key, name: name, away: away)
        s.wait = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(QuantumIdentity.grace * 1e9))
            if !Task.isCancelled { self?.waited(id) }
        }
        sessions[id] = s
    }

    func left(_ id: ObjectIdentifier) {
        sessions.removeValue(forKey: id)?.wait?.cancel()
    }

    /// The device's hello: `said` its `pqIdentity`, `secret` its connection's. This Mac's proof goes to one that takes it.
    func hello(_ id: ObjectIdentifier, said: Int?, secret: Data?) {
        guard var s = sessions[id], !s.helloSeen else { return }
        s.helloSeen = true
        s.takes = QuantumIdentity.takes(said)
        sessions[id] = s
        if s.takes, s.verdict == nil { onStanding?(id, .waiting) }
        guard QuantumIdentity.takes(said), let own = remote?.identity?.fingerprint, let signer = key(), let server else { return }
        let connection = s.connection, peer = s.key, name = s.name
        // Off the main actor: the Secure Enclave takes about 12 ms.
        DispatchQueue.global(qos: .userInitiated).async {
            guard let payload = signer.proof(role: .mac, exporter: secret, own: own, peer: peer) else {
                print("Identity: this Mac\u{2019}s post-quantum key could not sign for \(name).")
                return
            }
            server.send(StreamMessage(kind: .identityProof, timestamp: Date().timeIntervalSince1970, isKeyframe: false, payload: payload), to: connection)
        }
    }

    private func key() -> QuantumSigner? {
        if asked { return signer }
        asked = true
        switch remote?.quantumKey() {
        case .signer(let s, let made)?:
            signer = s
            print("Identity: this Mac\u{2019}s post-quantum key (ML-DSA-65, \(RemoteIdentity.shortName(s.fingerprint))\u{2026}, "
                  + "\(s.inEnclave ? "in the Secure Enclave" : "in software")) \(made ? "made" : "read").")
        case .unusable(let why)?:
            // Asked again at the next session: the keychain may answer then.
            asked = false
            print("Identity: no post-quantum key this time (\(why)).")
        case .unsupported?, nil: break
        }
        return signer
    }

    /// A person has just paired `name`: a key that cannot be used gives way to a new one (QuantumKeyPolicy). The Mac's other
    /// devices, which know the old one, end their next session and say that this Mac has a new key.
    private func renew(as name: String) {
        switch remote?.renewQuantumKey() {
        case .made(let s, let why)?:
            signer = s
            asked = true
            print("Identity: this Mac\u{2019}s post-quantum key could not be used any more (\(why)). \(name) paired, so a new one was made "
                  + "(ML-DSA-65, \(RemoteIdentity.shortName(s.fingerprint))\u{2026}, \(s.inEnclave ? "in the Secure Enclave" : "in software")); "
                  + "devices that knew the old one ask to pair once more.")
        case .left(let why)?: print("Identity: this Mac\u{2019}s post-quantum key cannot be used and was left as it is (\(why)).")
        case .nothing?, nil: break
        }
    }

    private func arrived(_ id: ObjectIdentifier, _ checked: QuantumIdentity.Checked) {
        guard var s = sessions[id], s.verdict == nil, let remote else { return }
        let record = remote.quantumPin(of: s.key)
        var verdict = QuantumIdentity.judge(checked, pin: record.pin, paired: record.paired)
        switch verdict {
        case .enroll(let key):
            if remote.pinQuantum(key, for: s.key) {
                print("Identity: \(s.name) proved a post-quantum key (ML-DSA-65, \(RemoteIdentity.shortName(key))\u{2026}); this Mac knows it from now on.")
            } else { verdict = .ignored }
        case .proved:
            print("Identity: \(s.name) proved its post-quantum key.")
        case .refuse:
            print("Identity: \(s.name) at \(s.connection.endpoint) showed a post-quantum key that is not its own; disconnecting it.")
            // As one the Mac removed, which it pairs again from; its own words, since it is on the list still.
            server?.refuse(s.connection, Goodbye(reason: Goodbye.removed, message: QuantumIdentity.newDeviceKey(mac: remote.shownMacName, away: s.away)))
        case .ignored:
            print("Identity: \(s.name) sent a post-quantum proof this Mac can\u{2019}t use.")
        }
        s.verdict = verdict
        sessions[id] = s
        onStanding?(id, QuantumIdentity.standing(verdict, pin: record.pin, graceOver: false, takes: true))
    }

    private func waited(_ id: ObjectIdentifier) {
        guard let s = sessions[id], let remote else { return }
        let standing = QuantumIdentity.standing(s.verdict, pin: remote.quantumPin(of: s.key).pin, graceOver: true, takes: s.takes)
        guard standing == .missing else { return }
        print("Identity: \(s.name) didn\u{2019}t prove the post-quantum key this Mac knows (an older Sill there, or somebody took it out); it is served all the same.")
        onStanding?(id, standing)
    }
}
