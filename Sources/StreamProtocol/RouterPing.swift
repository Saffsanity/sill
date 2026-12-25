import Foundation
import Network

/// The way to the router, asked by either app while a Connection Test runs and at no other time: which router an interface has
/// (`PathOnce`, Network framework's word), and how long small packets take there and back (`RouterPing`). Everything stays on
/// the local network.
public enum PathOnce {
    /// The path as it is now over a link of `type`, or the system's own choice where nil; nil when it does not answer within a
    /// second.
    public static func read(_ type: NWInterface.InterfaceType? = nil) async -> NWPath? {
        let monitor = type.map { NWPathMonitor(requiredInterfaceType: $0) } ?? NWPathMonitor()
        let queue = DispatchQueue(label: "sill.path.once", qos: .userInitiated)
        let answer = Once()
        return await withCheckedContinuation { (done: CheckedContinuation<NWPath?, Never>) in
            answer.waiting = done
            monitor.pathUpdateHandler = { path in answer.say(path); monitor.cancel() }
            monitor.start(queue: queue)
            queue.asyncAfter(deadline: .now() + 1) { answer.say(nil); monitor.cancel() }
        }
    }

    /// One answer to one question; set before the monitor starts, then on its queue alone.
    private final class Once: @unchecked Sendable {
        var waiting: CheckedContinuation<NWPath?, Never>?
        func say(_ path: NWPath?) { waiting?.resume(returning: path); waiting = nil }
    }

    /// The router's IPv4 address on this path; nil where it names none.
    public static func router(_ path: NWPath?) -> IPv4Address? {
        for gateway in path?.gateways ?? [] {
            if case .hostPort(host: .ipv4(let address), port: _) = gateway { return address }
        }
        return nil
    }
}

/// Pings (ICMP echo, IPv4) from a socket any app may open, no privilege needed: 20 of them 50 ms apart, then half a second for
/// the last ones. Blocks its thread meanwhile, so it runs on a queue of its own.
public enum RouterPing {
    /// The milliseconds each took that came back, in the order they were sent, and how many went out; nil when none could be sent.
    public static func run(_ address: IPv4Address, interface: Int?, count: Int = ConnectionTest.Limits.routerPings,
                           gap: Double = ConnectionTest.Limits.routerGap) async -> (ms: [Double], sent: Int)? {
        await withCheckedContinuation { done in
            DispatchQueue(label: "sill.router.ping", qos: .userInitiated).async {
                done.resume(returning: ping([UInt8](address.rawValue), interface: interface, count: count, gap: gap))
            }
        }
    }

    private static func ping(_ address: [UInt8], interface: Int?, count: Int, gap: Double) -> (ms: [Double], sent: Int)? {
        let s = socket(AF_INET, SOCK_DGRAM, IPPROTO_ICMP)
        guard s >= 0, address.count == 4 else { return nil }
        defer { close(s) }
        if let interface {
            var index = UInt32(interface)
            _ = setsockopt(s, IPPROTO_IP, IP_BOUND_IF, &index, socklen_t(MemoryLayout<UInt32>.size))
        }
        var to = sockaddr_in()
        to.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        to.sin_family = sa_family_t(AF_INET)
        to.sin_addr.s_addr = address.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }
        let id = UInt16.random(in: 1...UInt16.max)
        var out: [Int: Double] = [:], back: [Int: Double] = [:], sent = 0
        func now() -> Double { Double(DispatchTime.now().uptimeNanoseconds) / 1_000_000_000 }
        /// What comes within `seconds`.
        func listen(_ seconds: Double) {
            let until = now() + seconds
            while back.count < count {
                let left = until - now()
                guard left > 0 else { return }
                var p = pollfd(fd: s, events: Int16(POLLIN), revents: 0)
                guard poll(&p, 1, Int32((left * 1000).rounded(.up))) > 0 else { return }
                var buffer = [UInt8](repeating: 0, count: 512)
                let n = recv(s, &buffer, buffer.count, 0)
                let at = now()
                guard n > 0 else { return }
                if let seq = reply(Array(buffer[..<n]), id: id), let was = out[seq], back[seq] == nil { back[seq] = (at - was) * 1000 }
            }
        }
        for seq in 0..<count {
            let packet = request(id: id, seq: UInt16(seq))
            let at = now()
            let ok = packet.withUnsafeBytes { raw in
                withUnsafePointer(to: &to) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    sendto(s, raw.baseAddress, raw.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                } }
            }
            if ok == packet.count { out[seq] = at; sent += 1 }
            listen(gap)
        }
        guard sent > 0 else { return nil }
        if back.count < sent { listen(0.5) }
        return (back.keys.sorted().compactMap { back[$0] }, sent)
    }

    /// An echo request with nothing in it but 16 zeros.
    static func request(id: UInt16, seq: UInt16) -> [UInt8] {
        var p: [UInt8] = [8, 0, 0, 0, UInt8(id >> 8), UInt8(id & 0xFF), UInt8(seq >> 8), UInt8(seq & 0xFF)] + [UInt8](repeating: 0, count: 16)
        let sum = checksum(p)
        p[2] = UInt8(sum >> 8); p[3] = UInt8(sum & 0xFF)
        return p
    }

    /// The number of an echo reply to `id`; nil for anything else. Darwin hands the IP header over with it.
    static func reply(_ p: [UInt8], id: UInt16) -> Int? {
        var from = 0
        if let first = p.first, first >> 4 == 4 { from = Int(first & 0x0F) * 4 }
        guard p.count >= from + 8, p[from] == 0, p[from + 1] == 0, UInt16(p[from + 4]) << 8 | UInt16(p[from + 5]) == id else { return nil }
        return Int(p[from + 6]) << 8 | Int(p[from + 7])
    }

    static func checksum(_ p: [UInt8]) -> UInt16 {
        var sum: UInt32 = 0
        for i in stride(from: 0, to: p.count, by: 2) { sum += UInt32(p[i]) << 8 | UInt32(i + 1 < p.count ? p[i + 1] : 0) }
        while sum >> 16 != 0 { sum = (sum & 0xFFFF) + (sum >> 16) }
        return ~UInt16(sum)
    }
}
