import Foundation
import Network
import StreamProtocol

/// One dial of a Mac through the remote door (docs/remote-access-plan.md §7.5): its addresses in
/// RemoteDialPolicy's order, TLS 1.3 from RemoteTLS with this device's certificate, and the first
/// attempt to reach `.ready` as the winner. The others are cancelled at once, so the Mac never
/// serves a second catalog.
///
/// - A session dial (`.session`): attempts start `stagger` apart, or at once when the one before
///   fails; each connect gives up after RemoteTLS.dialTimeout; the whole dial after `wholeDial`.
///   Pinned to the saved Mac's key.
/// - A pairing dial (`.pairing`): one address at a time (pairing is single-use: two attempts
///   reaching the Mac would spend two of its tries), each let go when it is not ready within `pairingAttempt`:
///   the connect timeout is over once TCP connects, so an address where something takes the connection and
///   never answers TLS (a VPN's own end, a port forward to a silent machine) held the whole pairing, and the
///   code's other addresses were never tried, until 2026-12-30. The QR path is
///   pinned to the link's key, so a relay is refused before a byte is sent; the typed path takes
///   any P-256 key and binds the one it saw into its proof.
///
/// `.waiting(e)` ends an attempt at once (Network.framework would wait for a better path; a dial
/// with other addresses to try should not). Every callback arrives on `queue`, the client's
/// network queue, which the winner keeps.
final class RemoteConnector {
    enum Mode {
        case session(pin: Data)
        case pairing(pin: Data?)
    }

    struct Winner {
        let connection: NWConnection
        let candidate: RemoteDialPolicy.Candidate
        /// The Mac's key as this connection saw it (the pin, or on the typed path whatever it was).
        let fingerprint: Data
        /// The path went through a tunnel interface (a VPN).
        let usedTunnel: Bool
        /// Every address tried and the way each went, this one's last word "connected" (DialReport, issue #525).
        let report: DialReport
    }

    /// Every attempt failed (or the dial ran out of time): the most telling failure, with the
    /// address it came from.
    struct Failed {
        let failure: RemoteDialPolicy.Failure
        let candidate: RemoteDialPolicy.Candidate?
        let report: DialReport
    }

    private final class Attempt {
        let candidate: RemoteDialPolicy.Candidate
        let connection: NWConnection
        let started = ProcessInfo.processInfo.systemUptime
        var ended = false
        /// The way it went and how it ended, once it has (`note`).
        var noted: DialReport.Attempt?
        init(_ candidate: RemoteDialPolicy.Candidate, _ connection: NWConnection) {
            self.candidate = candidate; self.connection = connection
        }
    }

    private let queue: DispatchQueue
    private let candidates: [RemoteDialPolicy.Candidate]
    private let mode: Mode
    private let identity: RemoteIdentity
    /// A session dial's other keys by candidate (`Candidate.key`): saved Macs whose key may answer
    /// at that address in the pin's place (RemoteDialPolicy.successors). The winner's `fingerprint`
    /// says which key it met.
    private let successors: [String: [Data]]
    /// How long a pairing's attempt has to get ready (`RemoteDialPolicy.pairingAttempt`; shorter in the check).
    private let pairingAttempt: Double
    // On `queue`.
    private var attempts: [Attempt] = []
    private var next = 0
    private var results: [(RemoteDialPolicy.Failure, RemoteDialPolicy.Candidate)] = []
    private var finished = false
    private var staggerItem: DispatchWorkItem?
    private var wholeItem: DispatchWorkItem?

    /// On `queue`. The winner's state handler is the caller's to replace.
    var onWinner: ((Winner) -> Void)?
    /// On `queue`, once, when no attempt won.
    var onFailed: ((Failed) -> Void)?

    init(candidates: [RemoteDialPolicy.Candidate], mode: Mode, identity: RemoteIdentity, queue: DispatchQueue,
         successors: [String: [Data]] = [:], pairingAttempt: Double = RemoteDialPolicy.pairingAttempt) {
        self.candidates = candidates
        self.successors = successors
        self.pairingAttempt = pairingAttempt
        self.mode = mode
        self.identity = identity
        self.queue = queue
    }

    private var sequential: Bool { if case .pairing = mode { return true }; return false }

    func start() {
        queue.async { [self] in
            guard !finished else { return }
            if candidates.isEmpty { finish(); return }
            if !sequential {
                let item = DispatchWorkItem { [weak self] in self?.outOfTime() }
                wholeItem = item
                queue.asyncAfter(deadline: .now() + RemoteDialPolicy.wholeDial, execute: item)
            }
            startNext()
        }
    }

    /// Stops every attempt; nothing is called back afterwards. Any thread.
    func cancel() {
        queue.async { [self] in
            guard !finished else { return }
            finished = true
            staggerItem?.cancel(); wholeItem?.cancel()
            for a in attempts where !a.ended { a.ended = true; a.connection.cancel() }
        }
    }

    // MARK: On `queue`

    private func startNext() {
        guard !finished else { return }
        staggerItem?.cancel(); staggerItem = nil
        guard next < candidates.count else {
            if attempts.allSatisfy(\.ended) { finish() }
            return
        }
        let candidate = candidates[next]
        next += 1
        guard let port = NWEndpoint.Port(rawValue: UInt16(clamping: candidate.port)), candidate.port > 0 else {
            results.append((.noAnswer, candidate))
            startNext()
            return
        }
        let alpn = sequential ? RemoteTLS.pairingALPN : RemoteTLS.sessionALPN
        let pin: Data? = { switch mode { case .session(let p): return p; case .pairing(let p): return p } }()
        // The whole of trust: the pin, or on the typed pairing path any P-256 key (nil is no P-256).
        // The one TLS builder every connection to a Mac goes through (DeviceTLS).
        let others: [Data] = { if case .session = mode { return successors[candidate.key] ?? [] }; return [] }()
        let tls = DeviceTLS.options(identity: identity, alpn: alpn, pin: pin, queue: queue, alsoAccept: others)
        let connection = NWConnection(host: NWEndpoint.Host(candidate.host), port: port,
                                      using: DeviceTLS.observe(RemoteTLS.parameters(tls: tls, dialing: true), route: "remote"))
        let attempt = Attempt(candidate, connection)
        attempts.append(attempt)
        connection.stateUpdateHandler = { [weak self, weak attempt] state in
            guard let self, let attempt else { return }
            self.stateChanged(attempt, state)
        }
        connection.start(queue: queue)
        if !sequential {
            let item = DispatchWorkItem { [weak self] in self?.startNext() }
            staggerItem = item
            queue.asyncAfter(deadline: .now() + RemoteDialPolicy.stagger, execute: item)
        } else {
            queue.asyncAfter(deadline: .now() + pairingAttempt) { [weak self, weak attempt] in
                guard let self, let attempt, !self.finished, !attempt.ended else { return }
                self.end(attempt, .timeout)
            }
        }
    }

    private func stateChanged(_ attempt: Attempt, _ state: NWConnection.State) {
        guard !attempt.ended else { return }
        switch state {
        case .ready:
            guard !finished else { attempt.ended = true; attempt.connection.cancel(); return }
            finished = true
            attempt.ended = true
            staggerItem?.cancel(); wholeItem?.cancel()
            for other in attempts where other !== attempt && !other.ended {
                other.ended = true
                note(other, nil)
                other.connection.cancel()
            }
            let c = attempt.connection
            c.stateUpdateHandler = nil
            let fp: Data? = RemoteTLS.peerFingerprint(c) ?? { if case .session(let p) = mode { return p }; return nil }()
            guard let fp else {
                note(attempt, .notSill)
                c.cancel()
                onFailed?(Failed(failure: .notSill, candidate: attempt.candidate, report: report))
                return
            }
            note(attempt, nil, connected: true)
            onWinner?(Winner(connection: c, candidate: attempt.candidate, fingerprint: fp,
                             usedTunnel: c.currentPath?.usesInterfaceType(.other) ?? false, report: report))
        case .waiting(let error), .failed(let error):
            end(attempt, Self.end(of: error))
        case .cancelled:
            end(attempt, nil)
        default:
            break
        }
    }

    /// An attempt is over: its failure counts (unless it does not, a stranger at a LAN address),
    /// and the next address starts at once.
    private func end(_ attempt: Attempt, _ how: RemoteDialPolicy.End?) {
        attempt.ended = true
        note(attempt, how)
        let usedTunnel = attempt.connection.currentPath.map { $0.usesInterfaceType(.other) }
        attempt.connection.cancel()
        if let how, let failure = RemoteDialPolicy.classify(how, candidate: attempt.candidate, usedTunnel: usedTunnel) {
            results.append((failure, attempt.candidate))
        }
        #if DEBUG
        print("remote dial: \(attempt.candidate.host):\(attempt.candidate.port) ended \(how.map { "\($0)" } ?? "cancelled")")
        #endif
        guard !finished else { return }
        startNext()
    }

    private func outOfTime() {
        guard !finished else { return }
        for a in attempts where !a.ended {
            a.ended = true
            note(a, .timeout)
            a.connection.cancel()
            results.append((RemoteDialPolicy.classify(.timeout, candidate: a.candidate, usedTunnel: a.connection.currentPath.map { $0.usesInterfaceType(.other) }) ?? .noAnswer, a.candidate))
        }
        finish()
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        staggerItem?.cancel(); wholeItem?.cancel()
        let outcome = RemoteDialPolicy.failed(results, candidates: candidates)
        onFailed?(Failed(failure: outcome.failure, candidate: outcome.candidate, report: report))
    }

    // MARK: The way each address went (DialReport, issue #525)

    /// One attempt's way as iOS had it, before its connection is let go, and how it ended (nil: Sill let it go).
    private func note(_ attempt: Attempt, _ how: RemoteDialPolicy.End?, connected: Bool = false) {
        attempt.noted = DialReport.Attempt(candidate: attempt.candidate, way: attempt.connection.currentPath.map(Self.way),
                                           seconds: ProcessInfo.processInfo.systemUptime - attempt.started, end: how, connected: connected)
    }

    private var report: DialReport {
        DialReport(attempts: attempts.compactMap(\.noted), tunnels: DialReport.tunnels(StreamClient.ownAddresses()))
    }

    /// A connection's path as DialReport reads it: a tunnel's interface is `.other`, as in `usedTunnel`.
    static func way(_ path: NWPath) -> DialReport.Way {
        guard path.status != .unsatisfied else {
            let why: DialReport.Closed
            switch path.unsatisfiedReason {
            case .cellularDenied: why = .cellularOff
            case .wifiDenied: why = .wifiOff
            case .localNetworkDenied: why = .localNetworkOff
            case .vpnInactive: why = .vpnOff
            default: why = .noNetwork
            }
            return DialReport.Way(closed: why)
        }
        let used = [NWInterface.InterfaceType.other, .cellular, .wifi, .wiredEthernet].filter { path.usesInterfaceType($0) }
        return DialReport.Way(tunnel: used.contains(.other), cellular: used.contains(.cellular), wifi: used.contains(.wifi),
                              wired: used.contains(.wiredEthernet),
                              names: path.availableInterfaces.filter { used.contains($0.type) }.map(\.name))
    }

    /// Network.framework's error as the policy reads it.
    static func end(of error: NWError) -> RemoteDialPolicy.End {
        switch error {
        case .posix(let code): return code == .ETIMEDOUT ? .timeout : .posix(code.rawValue)
        case .dns(let code): return .dns(code)
        case .tls(let status): return .tls(status)
        default: return .notSill
        }
    }
}
