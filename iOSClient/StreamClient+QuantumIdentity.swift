import Foundation
import Network
import StreamProtocol

// This device's side of the post-quantum identity (docs/post-quantum-plan.md, step 3; the rules are QuantumIdentity's, the
// Mac's side QuantumDesk). On each connection with a Mac this device paired with (MacTrust): its own proof goes to a Mac whose
// window list takes it, straight on that connection, for the proof is worth nothing on another; and the Mac's proof is
// judged: the first good one is pinned beside the Mac's P-256 key (SavedMac.quantumPin), a wrong one with a pin ends the
// session and has the Mac paired again, one that never comes is said in the panel's header. The session waits for none of it.
extension StreamClient {
    private static let quantumQueue = DispatchQueue(label: "sill.identity", qos: .userInitiated)

    /// The first window list of a connection that is the session's, or a later one: `said` the Mac's `pqIdentity`. Main thread.
    func quantumListed(_ said: Int?, on c: NWConnection?) {
        guard QuantumIdentity.isSupported, let c, quantumAsked !== c, provenMacID != nil, let peer = sessionKey else { return }
        quantumAsked = c
        DispatchQueue.main.asyncAfter(deadline: .now() + QuantumIdentity.grace) { [weak self] in self?.quantumWaited(c) }
        quantumTakes = QuantumIdentity.takes(said)
        guard quantumTakes else { return }
        if quantumJudged !== c { quantumStanding = .waiting }
        // The hello of this very connection said the same, so the Mac's comes too.
        Self.quantumQueue.async { [link = sessionLink] in
            guard let own = DeviceIdentity.existing()?.fingerprint, let signer = DeviceQuantumIdentity.signer(own: own),
                  let payload = signer.proof(role: .device, exporter: Self.quantumSecret(of: c), own: own, peer: peer) else { return }
            let message = StreamMessage(kind: .identityProof, timestamp: Date().timeIntervalSince1970, isKeyframe: false, payload: payload)
            link.sendProof(message.serialized(), on: c)
        }
    }

    /// A pairing the person made has just succeeded and is saved: a code, a QR code, or a tap over the cable, and nothing else. A
    /// post-quantum key of this device's that cannot be used gives way to a new one now (QuantumKeyPolicy), on the queue that signs
    /// with it, so the session that follows proves the new one. Main thread.
    func quantumPaired() {
        guard QuantumIdentity.isSupported else { return }
        Self.quantumQueue.async { if let own = DeviceIdentity.existing()?.fingerprint { DeviceQuantumIdentity.renew(own: own) } }
    }

    /// The connection's own TLS secret (RemoteTLS.exporter). Any thread.
    static func quantumSecret(of c: NWConnection) -> Data? {
        RemoteTLS.exporter(c, label: QuantumIdentity.exporterLabel, length: QuantumIdentity.exporterBytes)
    }

    /// The Mac's kind 66, on `c`, the connection it came on, whose secret it is held against (never the session's connection of
    /// the moment, which a move may just have changed): checked here, one a connection, and judged on the main thread, where
    /// which Mac this is has been said by then (it was queued as the connection became ready). On the network queue.
    func quantumProofArrived(_ payload: Data, on c: NWConnection) {
        guard QuantumIdentity.isSupported, quantumHeard !== c else { return }
        quantumHeard = c
        guard let peer = RemoteTLS.peerFingerprint(c), let own = DeviceIdentity.existing()?.fingerprint else { return }
        let checked = QuantumIdentity.check(payload, signer: .mac, exporter: Self.quantumSecret(of: c), signerP256: peer, readerP256: own,
                                            verify: QuantumKeys.verify)
        DispatchQueue.main.async { [weak self] in self?.quantumJudge(checked, on: c) }
    }

    private func quantumJudge(_ checked: QuantumIdentity.Checked, on c: NWConnection) {
        guard connection === c else { return }
        let id = provenMacID, pin = id.flatMap(savedMac).flatMap { QuantumIdentity.pin($0.quantumPin) }
        let verdict = QuantumIdentity.judge(checked, pin: pin, paired: id != nil)
        guard verdict != .ignored, let id else { return }
        quantumJudged = c
        #if DEBUG
        print("identity: the Mac's post-quantum proof: \(verdict)")
        #endif
        switch verdict {
        case .enroll(let key):
            if let next = SavedMacs.pinningQuantum(key, on: id, in: savedMacs) {
                savedMacs = next
                persistSavedMacs()
            }
        case .refuse:
            // As a Mac that answers with another P-256 key (HomeEnd.wrongKey): nothing reconnects, and a tap pairs it again.
            // Away, a tap connects and never pairs, so the words send the person to the Mac.
            let name = displayName(id), away = session?.route.isRemote == true
            markNewKey(id)
            endAtHome(away ? QuantumIdentity.newMacKeyAway(mac: name, device: Self.deviceWord)
                           : DiscoveryPolicy.HomeCopy.newKey(mac: name, device: Self.deviceWord))
            return
        case .proved, .ignored: break
        }
        quantumStanding = QuantumIdentity.standing(verdict, pin: pin, graceOver: false, takes: true)
    }

    private func quantumWaited(_ c: NWConnection) {
        guard connection === c, quantumJudged !== c else { return }
        let pin = provenMacID.flatMap(savedMac).flatMap { QuantumIdentity.pin($0.quantumPin) }
        quantumStanding = QuantumIdentity.standing(nil, pin: pin, graceOver: true, takes: quantumTakes)
        #if DEBUG
        if quantumStanding == .missing { print("identity: the Mac didn't prove the post-quantum key this device knows") }
        #endif
    }
}
