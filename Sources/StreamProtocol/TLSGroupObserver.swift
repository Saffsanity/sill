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
/// Each app writes one log line from it (Door on the Mac, DeviceTLS on the device). Not a switch:
/// nothing a person sees, nothing on the wire.
public final class TLSGroupObserver: NWProtocolFramerImplementation {
    public static let label = "Sill TLS group"
    public static let definition = NWProtocolFramer.Definition(implementation: TLSGroupObserver.self)
    static let reportKey = "report"
    /// The most of one direction handed to `parseInput` at a time.
    static let chunk = 16384

    public typealias Report = @Sendable (_ observation: TLSHello.Observation, _ remote: NWEndpoint?) -> Void
    /// The report, carried in the framer's options (a closure is not an option value by itself).
    final class Box: @unchecked Sendable {
        let report: Report
        init(_ report: @escaping Report) { self.report = report }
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
    private var report: Report?
    private var reported = false
    private var inputPassed = false
    private var outputPassed = false

    public required init(framer: NWProtocolFramer.Instance) {
        report = (framer.options[Self.reportKey] as? Box)?.report
    }

    public func start(framer: NWProtocolFramer.Instance) -> NWProtocolFramer.StartResult { .ready }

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
        if inbound.isFinished, !inputPassed { inputPassed = true; framer.passThroughInput() }
        if outbound.isFinished, !outputPassed { outputPassed = true; framer.passThroughOutput() }
        let o = TLSHello.Observation(inbound, outbound)
        if o.isSettled { send(o, framer) }
    }

    private func send(_ o: TLSHello.Observation, _ framer: NWProtocolFramer.Instance) {
        guard !reported else { return }
        reported = true
        report?(o, framer.remote)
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
