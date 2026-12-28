// TEST ONLY: a byte relay on 127.0.0.1 that reads each connection's two TLS hellos as they pass
// (TLSHello.Flight, the same parser the apps' observer uses), with the times they passed, and keeps
// each direction's first bytes as captured. Used by Tests/checks/tls-hello (in-process, in front of
// a RemoteTLS server) and by Scripts/tls-check (in front of a synthetic host). Never anything but
// loopback: the listener accepts on the loopback interface alone, bound to 127.0.0.1.
import Foundation
import Network

final class HelloRelay: @unchecked Sendable {
    /// One relayed connection: its hellos, its first bytes each way, and when things passed
    /// (seconds from its accept, monotonic).
    struct Record {
        var up = TLSHello.Flight()          // client → server: the ClientHello
        var down = TLSHello.Flight()        // server → client: the ServerHello (or a retry)
        var rawUp: [UInt8] = []
        var rawDown: [UInt8] = []
        var helloUp: Double?                // the ClientHello's last byte passed
        var firstDown: Double?              // the server's first byte passed
        var secondUp: Double?               // the client's first byte after the server's first
        var ended = false
        var observation: TLSHello.Observation { TLSHello.Observation(up, down, ended: ended) }
    }

    static let keep = 65536
    let queue = DispatchQueue(label: "relay")
    private let listener: NWListener
    private let target: NWEndpoint
    private var records: [Int: Record] = [:]
    private var accepted = 0
    private var open: [NWConnection] = []
    let ready = DispatchSemaphore(value: 0)

    init(to port: NWEndpoint.Port) throws {
        let p = NWParameters.tcp
        p.requiredInterfaceType = .loopback
        p.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
        listener = try NWListener(using: p)
        target = .hostPort(host: .ipv4(.loopback), port: port)
        listener.stateUpdateHandler = { [weak self] st in if case .ready = st { self?.ready.signal() } }
        listener.newConnectionHandler = { [weak self] c in self?.accept(c) }
        listener.start(queue: queue)
        _ = ready.wait(timeout: .now() + 5)
    }

    var port: NWEndpoint.Port { listener.port! }

    /// The records since the last `reset`, in accept order.
    var all: [Record] { queue.sync { records.sorted { $0.key < $1.key }.map(\.value) } }
    /// Forgets the records so far; a connection still open goes on relaying, unrecorded.
    func reset() { queue.sync { records = [:] } }

    func stop() { queue.sync { open.forEach { $0.cancel() }; open = []; listener.cancel() } }

    private static func now() -> Double { Double(clock_gettime_nsec_np(CLOCK_UPTIME_RAW)) / 1e9 }

    private func accept(_ inbound: NWConnection) {
        let i = accepted
        accepted += 1
        records[i] = Record()
        let t0 = Self.now()
        let p = NWParameters.tcp
        p.requiredInterfaceType = .loopback
        let outbound = NWConnection(to: target, using: p)
        open += [inbound, outbound]
        func pipe(_ from: NWConnection, _ to: NWConnection, up: Bool) {
            from.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, done, error in
                guard let self else { return }
                if let data, !data.isEmpty, var r = self.records[i] {
                    let t = Self.now() - t0
                    if up {
                        if r.rawUp.count < Self.keep { r.rawUp += data.prefix(Self.keep - r.rawUp.count) }
                        if !r.up.isFinished, r.up.add(data) { r.helloUp = t }
                        if r.firstDown != nil, r.secondUp == nil { r.secondUp = t }
                    } else {
                        if r.rawDown.count < Self.keep { r.rawDown += data.prefix(Self.keep - r.rawDown.count) }
                        r.down.add(data)
                        if r.firstDown == nil { r.firstDown = t }
                    }
                    self.records[i] = r
                }
                if let data, !data.isEmpty { to.send(content: data, completion: .contentProcessed { _ in }) }
                if done || error != nil {
                    self.records[i]?.ended = true
                    to.send(content: nil, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { _ in })
                    return
                }
                pipe(from, to, up: up)
            }
        }
        outbound.stateUpdateHandler = { st in
            switch st {
            case .ready: pipe(inbound, outbound, up: true); pipe(outbound, inbound, up: false)
            case .failed, .waiting: inbound.cancel(); outbound.cancel()
            default: break
            }
        }
        inbound.start(queue: queue)
        outbound.start(queue: queue)
    }
}

