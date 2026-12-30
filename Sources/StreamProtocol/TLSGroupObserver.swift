import Foundation
import Network

/// Which key-exchange group a connection's TLS negotiated, read from below TLS with public
/// Network.framework API (docs/post-quantum-plan.md, step 1(b)). Apple's TLS has no public call that
/// reports the group, but TLS 1.3's two hellos cross the wire in plain, so a framer under TLS, over
/// TCP, copies the bytes of each direction until its hello is complete (TLSHello.Flight), hands
/// every byte on unchanged, and then steps aside (`passThroughInput`, `passThroughOutput`): after
/// the hellos it costs nothing. It never sees a key or a byte of the session, and it never refuses
/// anything: a direction that is not a hello is passed through at once.
///
/// `report` runs once per connection that said anything, on the connection's queue: when both hellos
/// have passed, when a direction turned out not to be a hello, or when the connection ended first.
/// Each app writes one log line from it (Door on the Mac, DeviceTLS on the device), and the last few are
/// kept with the parameters (`Box`), so either side can ask what a connection of its own negotiated
/// (`observation(of:dialed:)`, for the status line, KeyExchange). Not a switch: nothing on the wire.
public final class TLSGroupObserver: NWProtocolFramerImplementation {
    public static let label = "Sill TLS group"
    public static let definition = NWProtocolFramer.Definition(implementation: TLSGroupObserver.self)
    static let reportKey = "report"
    /// The most of one direction handed to `parseInput` at a time.
    static let chunk = 16384

    public typealias Report = @Sendable (_ observation: TLSHello.Observation, _ remote: NWEndpoint?) -> Void
    /// The report, carried in the framer's options (a closure is not an option value by itself), and what
    /// was seen under them: a dialed connection's own (its few attempts), or a listener's last connections,
    /// by the peer's address and port. Both hellos have passed before a connection is ready, and what they said
    /// is kept before the report runs, so a ready connection's is always here (unless `kept` later ones came).
    final class Box: @unchecked Sendable {
        let report: Report
        static let kept = 64
        private let lock = NSLock()
        private var seen: [(remote: String, observation: TLSHello.Observation)] = []
        init(_ report: @escaping Report) { self.report = report }

        func keep(_ o: TLSHello.Observation, _ remote: NWEndpoint?) {
            guard let remote else { return }
            let name = "\(remote)"
            lock.lock(); defer { lock.unlock() }
            seen.removeAll { $0.remote == name }      // a port used again: the newer connection's
            seen.append((name, o))
            if seen.count > Self.kept { seen.removeFirst(seen.count - Self.kept) }
        }

        private var reached: [(peer: String, reach: TLSHello.Reach)] = []

        /// How far the connection with `remote` has got, while it goes on: from the moment TCP is up and TLS may start.
        func mark(_ reach: TLSHello.Reach, _ remote: NWEndpoint?) {
            guard let remote else { return }
            let peer = Self.peer(remote)
            lock.lock(); defer { lock.unlock() }
            reached.removeAll { $0.peer == peer }
            reached.append((peer, reach))
            if reached.count > Self.kept { reached.removeFirst(reached.count - Self.kept) }
        }

        /// How far the connection with one of `remotes` got; for a dialed connection the furthest of its attempts, since
        /// one that never was ready may not say which address it dialed. Nil when TLS never started on it.
        func reach(_ remotes: [NWEndpoint], dialed: Bool) -> TLSHello.Reach? {
            lock.lock(); defer { lock.unlock() }
            for r in remotes {
                if let hit = reached.last(where: { $0.peer == Self.peer(r) }) { return hit.reach }
            }
            guard dialed else { return nil }
            return reached.reduce(nil) { best, one in best.map { !one.reach.isFurther(than: $0) } ?? false ? best : one.reach }
        }

        /// A peer by its address's bytes and its port: the same connection's endpoint is spelled with its interface in one
        /// place and without it in another, and an IPv4 address may stand inside an IPv6 one.
        static func peer(_ e: NWEndpoint) -> String {
            guard case .hostPort(let host, let port) = e else { return "\(e)" }
            let bytes: [UInt8]
            switch host {
            case .ipv4(let a): bytes = [UInt8](a.rawValue)
            case .ipv6(let a): bytes = [UInt8]((a.asIPv4?.rawValue) ?? a.rawValue)
            default: return "\(e)"
            }
            return bytes.map { String(format: "%02x", $0) }.joined() + " \(port.rawValue)"
        }

        /// What was seen with `remote`; for a dialed connection whose path does not name its address yet, what every
        /// attempt under these parameters agreed on, and nothing when they did not.
        func find(_ remotes: [NWEndpoint], dialed: Bool) -> TLSHello.Observation? {
            lock.lock(); defer { lock.unlock() }
            for r in remotes {
                if let hit = seen.last(where: { $0.remote == "\(r)" }) { return hit.observation }
            }
            guard dialed, let last = seen.last?.observation,
                  seen.allSatisfy({ KeyExchange($0.observation) == KeyExchange(last) }) else { return nil }
            return last
        }
    }

    /// What `connection`'s two hellos said, once it is ready; nil when its parameters carry no observer (a plain
    /// connection). `dialed`: this side made the connection (its parameters are its own); false for one a listener
    /// accepted, whose parameters it shares with every other, so only its own peer's address and port will do.
    public static func observation(of connection: NWConnection, dialed: Bool) -> TLSHello.Observation? {
        for case let framer as NWProtocolFramer.Options in connection.parameters.defaultProtocolStack.applicationProtocols {
            guard let box = framer[reportKey] as? Box else { continue }
            return box.find([connection.currentPath?.remoteEndpoint, connection.endpoint].compactMap { $0 }, dialed: dialed)
        }
        return nil
    }

    /// The same, as the status line has it (KeyExchange).
    public static func keyExchange(of connection: NWConnection, dialed: Bool) -> KeyExchange? {
        observation(of: connection, dialed: dialed).flatMap(KeyExchange.init)
    }

    /// How far `connection`'s TLS has got, ready or not, ended or not (TLSHello.Reach); nil when it never started, below
    /// TLS nothing having come up, or when its parameters carry no observer. `dialed` as in `observation(of:dialed:)`.
    public static func reach(of connection: NWConnection, dialed: Bool) -> TLSHello.Reach? {
        for case let framer as NWProtocolFramer.Options in connection.parameters.defaultProtocolStack.applicationProtocols {
            guard let box = framer[reportKey] as? Box else { continue }
            return box.reach([connection.currentPath?.remoteEndpoint, connection.endpoint].compactMap { $0 }, dialed: dialed)
        }
        return nil
    }

    /// Puts the observer right below TLS in `parameters` (between TLS and TCP), with `report`.
    /// Parameters without TLS are left as they are.
    public static func add(to parameters: NWParameters, report: @escaping Report) {
        let stack = parameters.defaultProtocolStack
        guard let tls = stack.applicationProtocols.firstIndex(where: { $0 is NWProtocolTLS.Options }) else { return }
        let options = NWProtocolFramer.Options(definition: definition)
        options[reportKey] = Box(report)
        // applicationProtocols runs from the top down: after TLS is below it.
        stack.applicationProtocols.insert(options, at: tls + 1)
    }

    /// Whether `parameters` carry the observer below TLS (the checks).
    public static func isBelowTLS(in parameters: NWParameters) -> Bool {
        let p = parameters.defaultProtocolStack.applicationProtocols
        guard let tls = p.firstIndex(where: { $0 is NWProtocolTLS.Options }), tls + 1 < p.count,
              let framer = p[tls + 1] as? NWProtocolFramer.Options else { return false }
        return framer[reportKey] is Box
    }

    private var inbound = TLSHello.Flight()
    private var outbound = TLSHello.Flight()
    private var box: Box?
    private var reported = false
    private var inputPassed = false
    private var outputPassed = false
    /// What the box was last told (`mark`).
    private var marked: TLSHello.Reach?

    public required init(framer: NWProtocolFramer.Instance) {
        box = framer.options[Self.reportKey] as? Box
    }

    public func start(framer: NWProtocolFramer.Instance) -> NWProtocolFramer.StartResult {
        mark(framer)
        return .ready
    }

    /// Tells the box how far this connection has got, when that changed: a handful of times, all before TLS is up.
    private func mark(_ framer: NWProtocolFramer.Instance) {
        let reach = TLSHello.Reach(heard: inbound, said: outbound)
        guard reach != marked else { return }
        marked = reach
        box?.mark(reach, framer.remote)
    }

    public func handleInput(framer: NWProtocolFramer.Instance) -> Int {
        while !inputPassed {
            var count = 0
            let parsed = framer.parseInput(minimumIncompleteLength: 1, maximumLength: Self.chunk) { buffer, _ in
                guard let buffer, buffer.count > 0 else { return 0 }
                count = buffer.count
                self.inbound.add(buffer)
                return 0   // nothing consumed: the same bytes go up below
            }
            guard parsed, count > 0 else { return 0 }
            _ = framer.deliverInputNoCopy(length: count, message: NWProtocolFramer.Message(instance: framer), isComplete: false)
            settle(framer)
        }
        return 0
    }

    public func handleOutput(framer: NWProtocolFramer.Instance, message: NWProtocolFramer.Message, messageLength: Int, isComplete: Bool) {
        if !outputPassed, messageLength > 0 {
            _ = framer.parseOutput(minimumIncompleteLength: messageLength, maximumLength: messageLength) { buffer, _ in
                if let buffer { self.outbound.add(buffer) }
                return 0   // nothing consumed: written as it is below
            }
        }
        do { try framer.writeOutputNoCopy(length: messageLength) } catch { framer.markFailed(error: error as? NWError) }
        settle(framer)
    }

    /// Steps aside in each direction whose hello is complete, and reports once both are known.
    private func settle(_ framer: NWProtocolFramer.Instance) {
        mark(framer)
        if inbound.isFinished, !inputPassed { inputPassed = true; framer.passThroughInput() }
        if outbound.isFinished, !outputPassed { outputPassed = true; framer.passThroughOutput() }
        let o = TLSHello.Observation(inbound, outbound)
        if o.isSettled { send(o, framer) }
    }

    private func send(_ o: TLSHello.Observation, _ framer: NWProtocolFramer.Instance) {
        guard !reported else { return }
        reported = true
        box?.keep(o, framer.remote)
        box?.report(o, framer.remote)
    }

    public func wakeup(framer: NWProtocolFramer.Instance) {}

    public func stop(framer: NWProtocolFramer.Instance) -> Bool {
        finish(framer)
        return true
    }

    public func cleanup(framer: NWProtocolFramer.Instance) { finish(framer) }

    /// The connection is over: a connection that said anything and was not reported is, now.
    private func finish(_ framer: NWProtocolFramer.Instance) {
        guard !reported, inbound.isFinished || outbound.isFinished || inbound.hasBytes || outbound.hasBytes else { return }
        send(TLSHello.Observation(inbound, outbound, ended: true), framer)
    }
}
