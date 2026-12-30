import Foundation
import Network
import StreamProtocol

/// Admission at a TLS door (docs/home-pairing-plan.md §4.4), one class behind both listeners: the
/// remote door (RemoteServer's listener, port 7455) and the home door once it speaks TLS
/// (StreamServer's Bonjour listener in Sill.app and SillHost --pairing). Who gets in is
/// DoorPolicy's, so a rule changes in one place; this runs it. RemoteServer's admission, moved.
///
/// Before admission a connection is cheap to refuse, and waiting costs (DoorPolicy.Places, finding
/// 9 of the security scan of 2026-10-18): 8 places for anyone and 2 more for addresses that
/// recently proved a paired key, 2 per source (an IPv6 address answers for its /64 too), 4 s for
/// the TLS handshake (10 s from a known address) and 4 s after it for a pairing connection's kind
/// 19, 10 s in all. A connection that ends unadmitted, and a pairing connection when its kind 19
/// comes, costs its address (and, from an address not known, its /64) a tenth of a failure, one
/// more for every 2 s it waited beyond the first 2, never less than a tenth for each second it
/// waited, and at least one when the door refused it; one that never finished its TLS handshake
/// (timed out, or gone before `.ready`) is never a refusal and costs the tenth alone unless every
/// shared place was held while it waited (issue #314, DoorPolicy.chargeBeforeKey), with its own
/// line; 5 failures within 60 s refuse the address for 300 s, 12 within 300 s its /64 (an address
/// counting 6 at most; never the /64's known addresses), and a paired key clears its address's
/// count. Sources the door does not admit are cancelled before the connection starts, so they get
/// no byte, and judged again at `.preparing`, `.ready` and at kind 19. The verify block decides
/// trust from the lock-protected TrustSnapshot and the negotiated ALPN (DoorPolicy.trusts).
/// Refusals, backoffs and handshakes that never finished are counted and reported at most once a
/// minute, one line each per door. Devices' connections that never finish theirs one after another,
/// with none through since, are a run (StallRun, issue #314): the third in a row is said in the menu
/// (`onStalls`) and the log, and at the home door the server replaces its listener once. The log then
/// says, in a line of its own, whether macOS's own log has its network filter failing inside this
/// process (FilterLog, FilterSigns).
///
/// Admitted sessions pass the device gate here, one place for both doors (DeviceGate; with the
/// floor above "0" the hello, the first message inside TLS, is read before anything is registered,
/// and what changed while the gate read it is judged again, DoorPolicy.afterGate), then go to
/// `StreamServer.serve` with their route; a pairing connection carries exactly one PairRequest,
/// judged on the main actor (RemoteAccess), and one PairResult back, and never meets the gate. At
/// the home door an attempt also says where it came from, whether that is this Mac itself, and
/// which iPhone or iPad it came over by the USB cable, read afresh (CableLink).
///
/// Threading: everything here runs on StreamServer's network queue, which the listeners, the
/// connections, their verify blocks and the timers share. Callbacks out are on that queue.
///
/// TEST ONLY, on a test host only (DoorPolicy.isTestHost): SILL_TEST_BACKOFF_SECONDS=<s> replaces
/// the 300 s backoff; SILL_TEST_CABLE_INTERFACE=<if> counts a client scoped to that interface as
/// one on the cable to an "iPad" (CableLink.testInterface).
final class Door {
    /// One pairing attempt, for RemoteAccess to judge on the main actor.
    struct PairAttempt: Sendable {
        let door: DoorPolicy.Door
        let request: PairRequest
        /// From the TLS session, never from the message.
        let deviceFingerprint: Data
        /// The connection's address without its zone: the per-source rules' key.
        let source: String
        /// The address as the log names it: with its scope at the home door ("fe80::1%en0"), as
        /// `source` at the remote door (its lines are unchanged).
        let display: String
        let origin: OriginPolicy.Origin
        /// The interface it arrived on (the scope, else the owner of the local address).
        let interface: String?
        /// Loopback, or one of this Mac's own addresses (DoorPolicy.isFromThisMac), read afresh.
        let fromThisMac: Bool
        /// Home door only: the iPhone or iPad this connection came over by the USB cable, by the
        /// Mac's own rule (CableLink.device over the arrival interface, read afresh); nil otherwise.
        let cable: CableLink.Ancestry?
    }

    let kind: DoorPolicy.Door
    private let queue: DispatchQueue
    private let identity: HostIdentity
    private let trust: TrustBox
    private let testHost: Bool
    private let backoff: TimeInterval
    /// TEST ONLY: the interface that stands in for the USB cable (home door, test host).
    private let cableStandIn: String?
    /// Set right after the server's own init (the home door is made inside it); every connection
    /// comes after that.
    weak var server: StreamServer?

    /// A pairing attempt; the reply may be called from any thread.
    var onPairAttempt: ((PairAttempt, @escaping @Sendable (PairResult) -> Void) -> Void)?
    /// Home door: plain Sill messages at the TLS door (an older Sill, -9836), for the menu: once one
    /// source has tried so `DoorPolicy.olderSillTries` times within a minute (a TLS 1.2 client, which
    /// fails the same way, usually tries once).
    var onOlderSill: (() -> Void)?
    /// Devices' connections stall one after another before their TLS handshake finishes (StallRun.said), or
    /// no longer do, for the menu.
    var onStalls: ((Bool) -> Void)?

    private struct Pending {
        let connection: NWConnection
        let source: String
        var origin: OriginPolicy.Origin?
        var interface: String?
        /// Where it came from as it was accepted (`StreamServer.arrivalBeforeStart`), for one that ends
        /// before its own path says (`origin`).
        var arrival: (origin: OriginPolicy.Origin, interface: String?)?
        /// Home door: the listener that accepted it included peer-to-peer Wi-Fi (Direct Wireless on).
        var peerToPeer = false
        /// The door refused it (counted in the minute's summary already), so its end costs its
        /// source at least one failure.
        var refused = false
        /// The Mac let it go (Direct Wireless turned off): its end costs nothing.
        var dropped = false
        /// Its deadline passed before `.ready`: no TLS handshake finished, no key was checked (issue
        /// #314). Never a refusal.
        var timedOut = false
        var deadline: DispatchWorkItem?
    }
    private var pending: [ObjectIdentifier: Pending] = [:]
    /// Who waits in a place, and what each address and /64 owes (DoorPolicy.Places), on `clock`.
    private var places: DoorPolicy.Places
    /// Home door: each source's plain tries within the last minute (DoorPolicy.olderSillTry).
    private var olderTries: [String: [CFAbsoluteTime]] = [:]
    /// Devices' connections that never finished their handshake, one after another, on `clock`.
    private var stallRun = StallRun()

    private lazy var refusals: RefusalSummary = {
        switch kind {
        case .remote:
            // Byte for byte as before this door was shared.
            return RefusalSummary(queue: queue, categories: ["unpaired", "internet", "limit"]) { c in
                let n = c.values.reduce(0, +)
                return "Remote access refused \(n) connection\(n == 1 ? "" : "s") in the last minute: \(c["unpaired", default: 0]) unpaired, "
                    + "\(c["internet", default: 0]) from the internet (internet access off), \(c["limit", default: 0]) over the limit."
            }
        case .home:
            return RefusalSummary(queue: queue, categories: ["unpaired", "vpn", "internet", "older", "limit"]) { c in
                let n = c.values.reduce(0, +)
                return "Home door refused \(n) connection\(n == 1 ? "" : "s") in the last minute: \(c["unpaired", default: 0]) unpaired, "
                    + "\(c["vpn", default: 0]) through a VPN, \(c["internet", default: 0]) from the internet, "
                    + "\(c["older", default: 0]) from an older Sill (not TLS), \(c["limit", default: 0]) over the limit."
            }
        }
    }()

    /// Connections that never finished their TLS handshake (issue #314; DoorPolicy.stall), one line a
    /// minute at most per door (the first at once), apart from the refusals: no key was checked.
    private lazy var stalls: RefusalSummary = {
        let door = kind
        return RefusalSummary(queue: queue, categories: []) { DoorPolicy.stallLine(door, $0) }
    }()

    /// The addresses and /64s backed off, one line a minute at most per door (the first at once):
    /// "Home door backed off 10.0.0.5 for 300 s: …", or "… 4 sources for 300 s in the last minute:
    /// a, b, c and d; …". Never a device's name: none is known before admission.
    private lazy var backoffs: RefusalSummary = {
        let door = DoorPolicy.name(kind)
        let seconds = Int(backoff.rounded())
        return RefusalSummary(queue: queue, categories: []) { c in
            let n = c.count
            let list = DoorPolicy.names(c.keys.sorted())
            return n == 1
                ? "\(door) backed off \(list) for \(seconds) s: its connections waited without being admitted, or were refused."
                : "\(door) backed off \(n) sources for \(seconds) s in the last minute: \(list); their connections waited without being admitted, or were refused."
        }
    }()

    /// The clock `places` runs on: monotonic, so a change of the Mac's clock moves nothing (RemoteAccess's).
    private static func clock() -> Double { Double(clock_gettime_nsec_np(CLOCK_MONOTONIC)) / 1_000_000_000 }

    init(_ kind: DoorPolicy.Door, queue: DispatchQueue, identity: HostIdentity, trust: TrustBox, testHost: Bool) {
        self.kind = kind
        self.queue = queue
        self.identity = identity
        self.trust = trust
        self.testHost = testHost
        let environment = ProcessInfo.processInfo.environment
        var b = DoorPolicy.backoffSeconds
        if testHost, let v = environment["SILL_TEST_BACKOFF_SECONDS"], let s = Double(v), s > 0 { b = s }
        backoff = b
        places = DoorPolicy.Places(backoff: b)
        cableStandIn = kind == .home ? CableLink.testInterface(testHost: testHost, environment: environment) : nil
    }

    /// The server's TLS options for this door's listener: the identity, both application
    /// protocols, a client certificate required, and the verify block (DoorPolicy.trusts). A new
    /// value for every listener (a Direct Wireless replacement builds its own).
    func tlsOptions() -> NWProtocolTLS.Options {
        RemoteTLS.options(identity: identity.remote.tls, role: .server, queue: queue) { [weak self] fp, alpn in
            self?.verify(fp, alpn) ?? false
        }
    }

    /// The observer below TLS on this door's listener (TLSGroupObserver; docs/post-quantum-plan.md,
    /// step 1): one line per connection saying which key-exchange group its handshake negotiated,
    /// what the device offered, and the hellos' sizes; 20 a minute at most (TLSHello.Lines), but every
    /// one on a test host, whose gate counts them. Nothing else changes: it reads the two hellos
    /// in plain and steps aside, and it never refuses a connection.
    func observeKeyExchange(_ params: NWParameters) {
        let door = kind == .home ? "Home door" : "Remote door"
        TLSGroupObserver.add(to: params) { [keyExchangeLines, testHost] o, remote in
            var from = ""
            if case .hostPort(let host, _)? = remote { from = " (\(StreamServer.addressText(host).text))" }
            let line = "\(door): \(TLSHello.logLine(o))\(from)"
            if let written = testHost ? line : keyExchangeLines.take(line, now: Self.clock()) { print(written) }
        }
    }

    /// The door's TLSHello.Lines, for every listener it has (a report comes on its connection's queue).
    private final class KeyExchangeLines: @unchecked Sendable {
        private let lock = NSLock()
        private var lines = TLSHello.Lines()
        func take(_ line: String, now: Double) -> String? {
            lock.lock(); defer { lock.unlock() }
            return lines.take(line, now: now)
        }
    }
    private let keyExchangeLines = KeyExchangeLines()

    // MARK: Admission

    /// What DoorPolicy knows about a key, from the snapshot as it is now.
    private func trustFor(_ fp: Data?, _ t: TrustSnapshot) -> DoorPolicy.Trust {
        DoorPolicy.Trust(hasKey: fp != nil, paired: fp.map { t.paired[$0] != nil } ?? false, requirePairing: t.requirePairing,
                         remoteAccess: t.remoteAccess, internetAccess: t.internetAccess, pairingOpen: t.pairingOpen,
                         remotePairingOpen: t.remotePairingOpen)
    }

    /// On `queue`, in the TLS handshake: trust is the pin and the protocol, nothing else.
    private func verify(_ fp: Data?, _ alpn: String?) -> Bool {
        DoorPolicy.trusts(kind, alpn: alpn, trustFor(fp, trust.snapshot))
    }

    private func sourceText(_ c: NWConnection) -> String {
        guard case .hostPort(let host, _) = c.endpoint else { return "\(c.endpoint)" }
        return StreamServer.addressText(host).text
    }

    /// On `queue`: a new connection from the listener. `peerToPeer`: that listener included
    /// peer-to-peer Wi-Fi (the home door with Direct Wireless on; never the remote door).
    func accept(_ c: NWConnection, peerToPeer: Bool = false) {
        guard let server else { c.cancel(); return }
        let now = Self.clock()
        let source = sourceText(c)
        // The places' rules know a source by its address and its group (an IPv6 address's /64).
        let from = Self.source(of: c).map { DoorPolicy.source($0.bytes, scope: $0.scope) }
            ?? DoorPolicy.Source(address: source, group: source)
        prune(now)
        if places.backedOff(from, now: now) {
            c.cancel()
            refusals.count("limit")
            return
        }
        // The origin before the connection starts: once started, TLS answers a ClientHello that is
        // already waiting with the whole server flight, the Mac's certificate included, before any
        // state callback could refuse it. A source this door does not admit gets no byte.
        let arrival = server.arrivalBeforeStart(of: c, remoteDoor: kind == .remote)
        if let a = arrival,
           let word = DoorPolicy.refusalBeforeStart(kind, origin: a.origin, internetAccess: trust.snapshot.internetAccess) {
            c.cancel()
            refusals.count(word)
            for k in places.refusedBeforeStart(from, now: now) { backoffs.count(k) }
            return
        }
        let id = ObjectIdentifier(c)
        guard case .taken = places.arrive(id, from, now: now) else {
            c.cancel()
            refusals.count("limit")
            return
        }
        pending[id] = Pending(connection: c, source: source, arrival: arrival, peerToPeer: peerToPeer)
        armDeadline(id, now: now)
        c.stateUpdateHandler = { [weak self] state in self?.stateChanged(id, c, state) }
        c.start(queue: queue)
    }

    /// (Re)schedules `id`'s deadline from its place (DoorPolicy.deadline): the handshake's at
    /// accept, the kind 19's once a pairing connection is ready.
    private func armDeadline(_ id: ObjectIdentifier, now: Double) {
        guard var p = pending[id], let at = places.deadline(id) else { return }
        p.deadline?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.deadlinePassed(id) }
        p.deadline = item
        pending[id] = p
        queue.asyncAfter(deadline: .now() + max(0, at - now), execute: item)
    }

    /// `id` leaves its place: removed from `pending`, its deadline cancelled, and what its end costs
    /// its source counted (a backoff it starts is reported). On `queue`.
    @discardableResult
    private func take(_ id: ObjectIdentifier, _ end: DoorPolicy.Places.End) -> Pending? {
        guard let p = pending.removeValue(forKey: id) else { return nil }
        p.deadline?.cancel()
        for k in places.leave(id, end, now: Self.clock()) { backoffs.count(k) }
        return p
    }

    /// On `queue`: cancels every connection still waiting for admission that `match` names (Direct
    /// Wireless turned off: an ask or a proof in flight over peer-to-peer Wi-Fi). Its end is no
    /// refusal: nothing is counted.
    func cancelPending(where match: (NWConnection) -> Bool) {
        for (id, p) in pending where match(p.connection) {
            pending[id]?.dropped = true
            p.connection.cancel()
        }
    }

    private func stateChanged(_ id: ObjectIdentifier, _ c: NWConnection, _ state: NWConnection.State) {
        switch state {
        case .preparing:
            _ = checkOrigin(id, c)
        case .ready:
            places.ready(id, now: Self.clock())
            if let p = pending[id] { gotIn(p) }
            readyArrived(id, c)
        case .failed(let e):
            c.cancel()
            endedBeforeAdmission(id, error: e)
        case .cancelled:
            endedBeforeAdmission(id, error: nil)
        default:
            break
        }
    }

    /// The origin, classified once from the connection's own path, judged as the switches are now:
    /// at `.preparing` (behind the check before start), again at `.ready` and at a pairing's kind
    /// 19, so the remote door's internet switch turned off during the handshake refuses a
    /// connection not yet admitted. Admitted ones are `closeSessions`' (RemoteAccess changes the
    /// snapshot before it queues that), so none slips between the two; one the device gate holds
    /// (the floor above "0") is neither pending nor a client yet, and `afterGate` judges it again as
    /// the gate admits it, from the same snapshot: admitted before the change, it is a client when
    /// `closeSessions` runs; after it, it is refused. False when refused, or no longer pending.
    private func checkOrigin(_ id: ObjectIdentifier, _ c: NWConnection) -> Bool {
        guard var p = pending[id], let server else { return false }
        if p.origin == nil {
            let (origin, interface) = server.arrival(of: c, remoteDoor: kind == .remote)
            p.origin = origin
            p.interface = interface
            pending[id] = p
        }
        let origin = p.origin ?? .internet
        if let word = DoorPolicy.refusalBeforeStart(kind, origin: origin, internetAccess: trust.snapshot.internetAccess) {
            refuse(id, word)
            c.cancel()
            return false
        }
        return true
    }

    private func readyArrived(_ id: ObjectIdentifier, _ c: NWConnection) {
        guard pending[id] != nil, checkOrigin(id, c), let server else { return }
        let fp = RemoteTLS.peerFingerprint(c)
        let t = trust.snapshot
        switch DoorPolicy.atReady(kind, alpn: RemoteTLS.negotiatedALPN(c), trustFor(fp, t), remoteSessions: server.remoteSessionCount) {
        case .session:
            guard let fp else { refuse(id, "unpaired"); c.cancel(); return }
            admitSession(id, c, fp, t)
        case .pairing:
            guard let fp else { refuse(id, "unpaired"); c.cancel(); return }
            armDeadline(id, now: Self.clock())       // now the kind 19's: 4 s
            readPairRequest(id, c, fp)
        case .goodbye(let reason):
            // A paired key the door does not serve now: it proved itself, so its address is known
            // and starts clean.
            // Closed with a FIN and a drain (`closeWithGoodbye`): the device has sent its hello by
            // now, and a cancel with it unread answered with a reset that could beat the goodbye.
            guard take(id, .admitted(paired: true)) != nil else { return }
            if reason == Goodbye.busy { refusals.count("limit") }
            StreamServer.closeWithGoodbye(Goodbye(reason: reason), on: c, queue: queue)
        case .refuse(let word):
            refuse(id, word)
            c.cancel()
        }
    }

    /// `sill/1`, judged again at `.ready`: the remote door's paired session (Remote Access on,
    /// fewer than 8 sessions), or the home door's session with its key (paired, or any key while
    /// Require pairing is off). A paired key makes its address known and clears what it owed. Then
    /// the device gate, here for both doors (StreamServer's `gate`): with the floor at "0" (every
    /// build so far) nothing waits; above it the session's first message inside TLS must be a hello
    /// the floor admits, and any other device gets the update goodbye and is never registered. While
    /// the gate reads (up to 2 s) the session is neither pending nor a client, so a change that
    /// closes sessions cannot see it: as the gate admits it, it is judged again from the snapshot as
    /// it is then (`afterGate`). Registered with its route (`serve`), then its line.
    private func admitSession(_ id: ObjectIdentifier, _ c: NWConnection, _ fp: Data, _ t: TrustSnapshot) {
        let name = t.paired[fp]
        guard let server, let p = take(id, .admitted(paired: name != nil)) else { return }
        if kind == .remote, name == nil { c.cancel(); return }    // atReady admits only a paired key here
        let origin = p.origin ?? .loopback
        // Home: the iPhone or iPad behind the cable, read once, as the session is admitted.
        let ancestry = kind == .home ? cableDevice(of: c) : nil
        let cable = ancestry?.serial.map(CableLink.deviceID)
        server.gate(c) { [weak self] hello in
            guard let self, let server = self.server else { c.cancel(); return }
            var snapshot = t
            if let hello {
                // Held by the gate: judged again as it is now.
                snapshot = self.trust.snapshot
                if let reason = DoorPolicy.afterGate(self.kind, wasPaired: name != nil, origin: origin, self.trustFor(fp, snapshot),
                                                     remoteSessions: server.remoteSessionCount) {
                    self.closeAfterGate(c, reason, name: name ?? SafeText.label(hello.device ?? ""))
                    return
                }
                if self.kind == .home, server.droppedForDirectWireless(c, acceptedPeerToPeer: p.peerToPeer, hello: hello) { return }
            }
            let endpoint = "\(c.endpoint)"
            switch self.kind {
            case .remote:
                guard let paired = snapshot.paired[fp] else { c.cancel(); return }
                let label = OriginPolicy.label(origin, interface: p.interface, serviceName: p.interface.flatMap { snapshot.serviceNames[$0] }) ?? String(localized: "by address")
                server.serve(c, route: .remote(origin: origin, label: label, fingerprint: fp, name: paired), hello: hello,
                             admitted: { print("Remote client connected: \(paired) \(label) (\(endpoint))") })
            case .home:
                let peer = ClientRoute.Peer(fingerprint: fp, name: snapshot.paired[fp], cableDevice: cable, cableMbps: ancestry?.mbps)
                server.serve(c, route: .home(origin, peer: peer), hello: hello, admitted: { print("Client connected: \(endpoint)") })
            }
        }
    }

    /// A session the gate held that `afterGate` refused: the line the change's own `closeSessions`
    /// prints (Remove, Require pairing, Remote Access, internet access; the limit is counted, as at
    /// `.ready`), then the goodbye and the close (`closeWithGoodbye`), never registered. `name`: its
    /// paired name, else the hello's device name. On `queue`.
    private func closeAfterGate(_ c: NWConnection, _ reason: String, name: String) {
        let who = name.isEmpty ? "a device" : name
        let endpoint = "\(c.endpoint)"
        switch reason {
        case Goodbye.removed: print("Removed \(who): disconnecting it at \(endpoint).")
        case Goodbye.remoteOff: print("Remote access off: disconnecting \(who) at \(endpoint).")
        case Goodbye.internetOff: print("Internet access off: disconnecting \(who) at \(endpoint).")
        case Goodbye.pairingRequired: print("Require pairing: disconnecting \(who) at \(endpoint), which isn’t paired.")
        case Goodbye.busy: refusals.count("limit")
        default: break
        }
        StreamServer.closeWithGoodbye(Goodbye(reason: reason), on: c, queue: queue)
    }

    /// `sill-pair/1`: exactly one kind 19 of at most 4 KB within 4 s of `.ready`, which pays for the
    /// place it held (`Places.End.request`: a tenth for a device's, which comes at once; more for one
    /// held back toward its deadline), then DoorPolicy.pairing says how it is treated: judged on the
    /// main actor (an ask at home, or a proof for the pairing window), or, for an ask at the remote
    /// door and for a request of a later generation (`v` not 1) at either, answered `closed` here
    /// with no try counted. One kind 20 back, then closed once that is sent (or after 250 ms); to a
    /// device that waits for this Mac's person (`PairRequest.waits`), one more before it. A
    /// device that goes away before its kind 19 is not refused, only closed. Pairing is never
    /// refused for the device's age (DeviceGate judges sessions only): a device too old for this
    /// Mac's sessions can still pair, and hears the update notice when it connects.
    private func readPairRequest(_ id: ObjectIdentifier, _ c: NWConnection, _ fp: Data) {
        c.receive(minimumIncompleteLength: StreamMessage.headerLength, maximumLength: StreamMessage.headerLength) { [weak self] data, _, _, _ in
            guard let self else { return }
            guard let data else { c.cancel(); return }
            guard let h = StreamMessage.parseHeader(data), h.kind == .pairRequest,
                  h.payloadLength > 0, h.payloadLength <= StreamMessage.maxPairingPayload else {
                self.refuse(id, "unpaired")
                c.cancel()
                return
            }
            c.receive(minimumIncompleteLength: h.payloadLength, maximumLength: h.payloadLength) { [weak self] data, _, _, _ in
                guard let self else { return }
                guard let data else { c.cancel(); return }
                guard let request = Wire.decode(PairRequest.self, from: data) else {
                    self.refuse(id, "unpaired")
                    c.cancel()
                    return
                }
                // The switches as they are now (the internet switch may have gone off since
                // `.ready`). Gone from `pending`: the deadline passed while the payload came in.
                guard self.checkOrigin(id, c), let p = self.take(id, .request) else { c.cancel(); return }
                let queue = self.queue
                let reply: @Sendable (PairResult) -> Void = { result in
                    queue.async {
                        let message = StreamMessage(kind: .pairResult, timestamp: Date().timeIntervalSince1970, isKeyframe: false,
                                                    payload: Wire.encode(result)).serialized()
                        // The device waits for this Mac's person (CableAsk): another kind 20 follows on this connection,
                        // which whoever holds `reply` keeps until then.
                        if result.waiting == true {
                            c.send(content: message, completion: .contentProcessed { _ in })
                            return
                        }
                        c.send(content: message, completion: .contentProcessed { _ in c.cancel() })
                        queue.asyncAfter(deadline: .now() + 0.25) { c.cancel() }
                    }
                }
                if DoorPolicy.pairing(self.kind, method: request.method, version: request.v) == .closed {
                    reply(PairResult(ok: false, reason: PairResult.closed))
                    return
                }
                guard let judge = self.onPairAttempt else { c.cancel(); return }
                judge(self.attempt(request, fp, c, p), reply)
            }
        }
    }

    /// The attempt as RemoteAccess judges it. At home: the address with its scope, whether it is
    /// this Mac itself, and the cable, each read afresh for this connection.
    private func attempt(_ request: PairRequest, _ fp: Data, _ c: NWConnection, _ p: Pending) -> PairAttempt {
        let origin = p.origin ?? .internet
        guard kind == .home, let s = Self.source(of: c) else {
            return PairAttempt(door: kind, request: request, deviceFingerprint: fp, source: p.source, display: p.source, origin: origin,
                               interface: p.interface, fromThisMac: false, cable: nil)
        }
        let own = InterfaceSnapshot.ownAddresses()
        return PairAttempt(door: kind, request: request, deviceFingerprint: fp, source: p.source,
                           display: s.display, origin: origin, interface: p.interface,
                           fromThisMac: DoorPolicy.isFromThisMac(source: s.bytes, ownAddresses: own),
                           cable: cableDevice(s, ownAddresses: own))
    }

    /// The iPhone or iPad a home connection came over by the USB cable, by the Mac's rule
    /// (CableLink.device), its arrival interface's ancestry read afresh: a device swapped for
    /// another keeps the interface's name.
    func cableDevice(of c: NWConnection) -> CableLink.Ancestry? {
        guard kind == .home, let s = Self.source(of: c) else { return nil }
        return cableDevice(s, ownAddresses: InterfaceSnapshot.ownAddresses())
    }

    /// What is at the other end of the cable on interface `scope` now, read afresh: a question about a device leaves when
    /// it is unplugged (CableQuestions.look). Any thread.
    func cableNow(_ scope: String) -> CableLink.Ancestry? {
        if let cableStandIn, scope == cableStandIn { return CableLink.testAncestry }
        let a = InterfaceSnapshot.readCable(scope).ancestry
        return CableLink.isPhoneOrPadCable(a) ? a : nil
    }

    private func cableDevice(_ s: (bytes: [UInt8], scope: String?, display: String), ownAddresses: Set<[UInt8]>) -> CableLink.Ancestry? {
        guard let scope = s.scope else { return nil }
        let reading = InterfaceSnapshot.readCable(scope)
        var cables: [String: CableLink.Ancestry] = [:]
        if let a = reading.ancestry { cables[scope] = a }
        return CableLink.device(source: s.bytes, scope: scope, ownAddresses: ownAddresses, cables: cables, standIn: cableStandIn)
    }

    /// A connection's source: its bytes (4 or 16), the interface a link-local IPv6 address is
    /// scoped to, and the address as the log names it ("fe80::1%en0", "10.0.0.5").
    static func source(of c: NWConnection) -> (bytes: [UInt8], scope: String?, display: String)? {
        guard case .hostPort(let host, _) = c.endpoint else { return nil }
        let bytes: [UInt8]
        let interface: String?
        switch host {
        case .ipv4(let a): bytes = [UInt8](a.rawValue); interface = a.interface?.name
        case .ipv6(let a): bytes = [UInt8](a.rawValue); interface = a.interface?.name
        default: return nil
        }
        let scope = bytes.count == 16 && IPBytes.isLinkLocal(bytes) ? (interface ?? OriginPolicy.scope(ofEndpoint: "\(c.endpoint)")) : nil
        let text = IPBytes.text(IPBytes.unmapped(bytes))
        return (bytes, scope, text + (scope.map { "%\($0)" } ?? ""))
    }

    /// The door refuses a pending connection: one count for the minute's summary (once per
    /// connection), and its end then costs its source at least one failure.
    private func refuse(_ id: ObjectIdentifier, _ category: String) {
        guard var p = pending[id], !p.refused else { return }
        p.refused = true
        pending[id] = p
        refusals.count(category)
    }

    /// Its deadline (DoorPolicy.deadline) passed while it waited: the handshake's, or once ready the
    /// kind 19's. One that finds its place's deadline still ahead (moved at `.ready`, or a timer that
    /// fired early) waits again for it. A pairing connection that reached `.ready` and sent no kind 19
    /// showed a key: refused ("unpaired"). One whose handshake never finished showed none: timed out
    /// (issue #314), counted on its own line and never as a refusal.
    private func deadlinePassed(_ id: ObjectIdentifier) {
        guard let p = pending[id], let at = places.deadline(id) else { return }
        let now = Self.clock()
        if now < at - 0.05 { armDeadline(id, now: now); return }
        if places.waited(id, now: now)?.ready == true {
            refuse(id, "unpaired")
        } else {
            pending[id]?.timedOut = true
        }
        p.connection.cancel()        // `.cancelled` then counts what it costs
    }

    /// A connection that ended before it was admitted costs its address and its /64
    /// (DoorPolicy.Places): at least one failure when the door refused it (marked by `refuse`, or a
    /// handshake the door failed, DoorPolicy.handshakeRefusal, counted for the summary here). One
    /// that never finished its TLS handshake, timed out at its deadline or gone by itself before
    /// `.ready`, showed no key (issue #314): never a refusal, it costs a tenth of a failure, and what
    /// holding its place costs (one more for every 2 s beyond the first 2, never less than a tenth a
    /// second) only when every shared place was held while it waited (DoorPolicy.chargeBeforeKey).
    /// Those that timed out, or that the other end gave up on after 2 s or more, are counted on their
    /// own line (DoorPolicy.stall, `stalls`) and in `door.stalled`. A device that cancels the losers
    /// of its own staggered dial, or gives up on a Mac whose key it no longer pins, never adds up to
    /// a backoff, nor does an older Sill's plain try at the home door (-9836), which is counted and
    /// shown instead and costs a tenth, so an iPad updated after a few plain retries is not refused
    /// for 5 minutes; nor, now, does a device whose every dial stalls before Sill sees its key.
    /// Connections that hold every place, waiting for nothing, still do: their address refused for
    /// 300 s. One that waited past `.ready` and went away by itself (a pairing connection without its
    /// kind 19) costs what it held. Direct Wireless turned off (`cancelPending`) costs nothing.
    private func endedBeforeAdmission(_ id: ObjectIdentifier, error: NWError?) {
        guard let p = pending[id] else { return }
        var refused = p.refused
        var older = false
        if !refused, !p.timedOut, let error, let status = RemoteTLS.status(of: error) {
            switch DoorPolicy.handshakeRefusal(kind, status: status) {
            case .refused(let word)?:
                refused = true
                refusals.count(word)
                gotIn(p)            // the door judged what it sent: nothing held it
            case .olderSill?:
                older = true
                refusals.count("older")
                gotIn(p)
                let seen = DoorPolicy.olderSillTry(olderTries[p.source] ?? [], now: CFAbsoluteTimeGetCurrent())
                olderTries[p.source] = seen.tries
                if seen.shown { onOlderSill?() }
            case nil:
                break
            }
        }
        if !refused, !older, !p.dropped, let w = places.waited(id, now: Self.clock()), !w.ready,
           let end = DoorPolicy.stall(timedOut: p.timedOut, held: w.held, failedHere: error.map(Self.failedHere) ?? false) {
            let reached = DoorPolicy.reached(TLSGroupObserver.reach(of: p.connection, dialed: false))
            stalls.count(DoorPolicy.stallCount(end, reached: reached, from: from(p)))
            Stats.shared.bump("door.stalled")
            stalled(p)
        }
        take(id, p.dropped ? .dropped : refused ? .refused : p.timedOut ? .timedOut : .ended)
    }

    /// macOS failed the connection on this Mac's side (DoorPolicy.failedHere), and not TLS or the other end.
    private static func failedHere(_ error: NWError) -> Bool {
        if case .posix(let code) = error { return DoorPolicy.failedHere(errno: code.rawValue) }
        return false
    }

    // MARK: Connections that stall one after another (StallRun; issue #314)

    /// TEST ONLY, on a test host: SILL_TEST_STALLS=1 counts a connection from this Mac as a device's here, and has the
    /// server replace its listener though it is not Sill.app's (`StreamServer.replaceStalledListener`), so a gate on
    /// loopback can watch a run.
    static let testStalls = ProcessInfo.processInfo.environment["SILL_TEST_STALLS"] == "1"

    /// Where a connection came from, as the log names it: the address with its scope, or with the interface it arrived on
    /// ("fe80::1%en0", "192.168.1.30 on en0").
    private func from(_ p: Pending) -> String {
        let display = Self.source(of: p.connection)?.display ?? p.source
        guard !display.contains("%"), let interface = p.interface ?? p.arrival?.interface else { return display }
        return "\(display) on \(interface)"
    }

    /// Whether it says anything about what holds a device's connections (StallRun.counts).
    private func isADevices(_ p: Pending) -> Bool {
        if testHost, Self.testStalls { return true }
        let mine = Self.source(of: p.connection).map { DoorPolicy.isFromThisMac(source: $0.bytes, ownAddresses: InterfaceSnapshot.ownAddresses()) } ?? true
        return StallRun.counts(origin: (p.origin ?? p.arrival?.origin ?? .internet).rawValue, fromThisMac: mine)
    }

    /// One more that never finished its handshake. Not while a device is connected through this door: something lets
    /// devices in then.
    private func stalled(_ p: Pending) {
        guard isADevices(p), server?.servesDevice(remote: kind == .remote) != true else { return }
        let now = Self.clock(), door = DoorPolicy.name(kind)
        switch stallRun.stalled(from: from(p), now: now) {
        case .nothing: break
        case .say(let replace):
            let replacing = replace && kind == .home && server?.replaceStalledListener() == true
            if replacing { stallRun.replaced(now: now) }
            print(StallRun.sayLine(door: door, count: stallRun.count, from: DoorPolicy.names(stallRun.from), replacing: replacing))
            // What macOS's own log has of its network filter inside this process, in a line of its own a moment later:
            // the reporters of #314 found the cause there, with Terminal (FilterSigns). Off this queue.
            FilterLog.read(last: StallRun.span) { print(FilterSigns.line(door: door, $0, minutes: Int(StallRun.span / 60))) }
            onStalls?(true)
        case .noHelp: print(StallRun.noHelpLine(door: door))
        }
        guard stallRun.said else { return }
        // Over by itself once nobody has tried for that long.
        queue.asyncAfter(deadline: .now() + StallRun.span + 1) { [weak self] in
            guard let self, stallRun.isOver(now: Self.clock()) else { return }
            stallRun.forget()
            onStalls?(false)
        }
    }

    /// A handshake finished, whatever its key was good for: nothing holds this door's connections (any more).
    private func gotIn(_ p: Pending) {
        guard stallRun.count > 0, isADevices(p), case .over(let ago) = stallRun.gotIn(now: Self.clock()) else { return }
        print(StallRun.overLine(door: DoorPolicy.name(kind), replacedAgo: ago))
        onStalls?(false)
    }

    /// Forgets stale per-source records, so a scan from many addresses cannot grow them for ever.
    private func prune(_ now: Double) {
        places.prune(now: now)
        let wall = CFAbsoluteTimeGetCurrent()
        if olderTries.count > 256 { olderTries = olderTries.filter { $0.value.contains { wall - $0 < DoorPolicy.olderSillSpan } } }
    }
}

extension InterfaceSnapshot.CableReading {
    /// As CableLink judges it: the first USB host device above the interface; nil when none is.
    var ancestry: CableLink.Ancestry? {
        guard usbDevice else { return nil }
        return CableLink.Ancestry(ncm: ncm, vendor: vendor, productName: productName, serial: serial, session: session,
                                  mbps: usbSpeed.map { $0 / 1_000_000 })
    }
}
