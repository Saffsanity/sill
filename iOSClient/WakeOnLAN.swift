import Darwin
import Foundation
import Network

/// Wake Mac: one magic packet (six 0xFF, then the adapter's address 16 times) over UDP to the discard port, 9, at the
/// address the Mac last had on this network. To that one address, since iOS gives broadcast and multicast only to an app
/// with Apple's multicast entitlement, which Sill does not have. Only over a Wi-Fi or Ethernet interface whose own
/// network holds the address: no name is looked up, and nothing goes through a VPN or a router.
enum WakeOnLAN {
    enum Failure: Error {
        case notOnLink
        case sendFailed
    }

    static func hardwareAddress(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let separator: Character = trimmed.contains(":") ? ":" : "-"
        let groups = trimmed.split(separator: separator, omittingEmptySubsequences: false)
        let digits: [String]
        if groups.count == 6, groups.allSatisfy({ $0.count == 2 }) {
            digits = groups.map(String.init)
        } else if groups.count == 1, trimmed.count == 12 {
            let chars = Array(trimmed)
            digits = stride(from: 0, to: 12, by: 2).map { String(chars[$0..<$0 + 2]) }
        } else {
            return nil
        }
        let bytes = digits.compactMap { part -> UInt8? in
            guard part.utf8.allSatisfy({ (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0) }) else { return nil }
            return UInt8(part, radix: 16)
        }
        guard bytes.count == 6, bytes[0] & 1 == 0, bytes.contains(where: { $0 != 0 }) else { return nil }
        return bytes.map { String(format: "%02X", $0) }.joined(separator: ":")
    }

    static func packet(for hardware: String) -> Data? {
        guard let canonical = hardwareAddress(hardware) else { return nil }
        let bytes = canonical.split(separator: ":").compactMap { UInt8($0, radix: 16) }
        return Data(repeating: 0xff, count: 6) + Data(Array(repeating: bytes, count: 16).joined())
    }

    /// Numeric addresses only. Retain the interface name from a scoped IPv6 endpoint if supplied.
    static func ipAddress(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(separator: "%", omittingEmptySubsequences: false)
        guard let base = parts.first, parts.count <= 2 else { return nil }
        switch NWEndpoint.Host(String(base)) {
        case .ipv4(let ip) where parts.count == 1:
            let bytes = Array(ip.rawValue)
            guard bytes[0] > 0, bytes[0] < 224, bytes[0] != 127 else { return nil }
            return String(describing: ip)
        case .ipv6(let ip):
            let bytes = Array(ip.rawValue)
            guard bytes[0] != 0xff, bytes.prefix(12).contains(where: { $0 != 0 }),
                  !(bytes.prefix(10).allSatisfy({ $0 == 0 }) && bytes[10] == 0xff && bytes[11] == 0xff) else { return nil }
            if parts.count == 1 { return String(describing: ip) }
            let scope = parts[1]
            guard isAdapter(String(scope)), isLinkLocalV6(bytes) else { return nil }
            return "\(ip)%\(scope)"
        default:
            return nil
        }
    }

    static func peerIP(_ endpoint: NWEndpoint?) -> String? {
        guard case .hostPort(let host, _)? = endpoint else { return nil }
        switch host {
        case .ipv4(let ip): return ipAddress(String(describing: ip))
        case .ipv6(let ip):
            let address = String(describing: ip).components(separatedBy: "%")[0]
            return ipAddress(ip.interface.map { "\(address)%\($0.name)" } ?? address)
        default: return nil
        }
    }

    private static func isAdapter(_ name: String) -> Bool {
        name.hasPrefix("en") && !name.dropFirst(2).isEmpty && name.dropFirst(2).utf8.allSatisfy { (48...57).contains($0) }
    }

    private static func isLinkLocalV6(_ bytes: [UInt8]) -> Bool { bytes[0] == 0xfe && bytes[1] & 0xc0 == 0x80 }

    static func isPeer(_ peer: [UInt8], local: [UInt8], mask: [UInt8]) -> Bool {
        guard peer.count == local.count, local.count == mask.count, [4, 16].contains(peer.count),
              mask.contains(where: { $0 != 0 }), peer != local,
              peer.indices.allSatisfy({ (peer[$0] & mask[$0]) == (local[$0] & mask[$0]) }) else { return false }
        if peer.count == 16 { return true }
        let host = peer.indices.map { peer[$0] & ~mask[$0] }
        return !host.allSatisfy { $0 == 0 } && !host.indices.allSatisfy { host[$0] == ~mask[$0] }
    }

    private static func bytes(at address: UnsafePointer<sockaddr>, family: Int32) -> [UInt8] {
        if family == AF_INET {
            let copy = UnsafeRawPointer(address).assumingMemoryBound(to: sockaddr_in.self).pointee.sin_addr
            return withUnsafeBytes(of: copy) { Array($0) }
        }
        let copy = UnsafeRawPointer(address).assumingMemoryBound(to: sockaddr_in6.self).pointee.sin6_addr
        return withUnsafeBytes(of: copy) { Array($0) }
    }

    private static func interface(for peer: [UInt8], family: Int32, scope: String?) -> UInt32? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return nil }
        defer { freeifaddrs(list) }
        var matches: Set<UInt32> = []
        for entry in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let interface = entry.pointee
            let name = String(cString: interface.ifa_name)
            let flags = interface.ifa_flags
            guard isAdapter(name), scope == nil || scope == name, flags & UInt32(IFF_UP) != 0,
                  flags & UInt32(IFF_BROADCAST) != 0, flags & UInt32(IFF_POINTOPOINT | IFF_LOOPBACK) == 0,
                  let local = interface.ifa_addr, Int32(local.pointee.sa_family) == family,
                  let mask = interface.ifa_netmask else { continue }
            var localIP = bytes(at: UnsafePointer(local), family: family)
            // Darwin embeds the scope in the link-local address returned by getifaddrs.
            if family == AF_INET6, isLinkLocalV6(localIP) { localIP[2] = 0; localIP[3] = 0 }
            guard isPeer(peer, local: localIP, mask: bytes(at: UnsafePointer(mask), family: family)) else { continue }
            let index = if_nametoindex(interface.ifa_name)
            if index != 0 { matches.insert(index) }
        }
        return matches.count == 1 ? matches.first : nil
    }

    static func send(hardware: String, host: String) throws {
        guard let payload = packet(for: hardware), let numeric = ipAddress(host) else { throw Failure.notOnLink }
        let pieces = numeric.split(separator: "%")
        let scope = pieces.count == 2 ? String(pieces[1]) : nil
        let family: Int32
        let peer: [UInt8]
        switch NWEndpoint.Host(String(pieces[0])) {
        case .ipv4(let ip): family = AF_INET; peer = Array(ip.rawValue)
        case .ipv6(let ip): family = AF_INET6; peer = Array(ip.rawValue)
        default: throw Failure.notOnLink
        }
        guard var index = interface(for: peer, family: family, scope: scope) else { throw Failure.notOnLink }
        let fd = socket(family, SOCK_DGRAM, IPPROTO_UDP)
        guard fd >= 0 else { throw Failure.sendFailed }
        defer { close(fd) }
        let boundIndex = index
        guard setsockopt(fd, family == AF_INET ? IPPROTO_IP : IPPROTO_IPV6,
                         family == AF_INET ? IP_BOUND_IF : IPV6_BOUND_IF,
                         &index, socklen_t(MemoryLayout<UInt32>.size)) == 0 else { throw Failure.sendFailed }

        func transmit<T>(_ destination: inout T) throws {
            let length = MemoryLayout<T>.size
            let sent = withUnsafePointer(to: &destination) { ptr in
                ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { addr in
                    payload.withUnsafeBytes { sendto(fd, $0.baseAddress, $0.count, 0, addr, socklen_t(length)) }
                }
            }
            guard sent == payload.count else { throw Failure.sendFailed }
        }
        if family == AF_INET {
            var destination = sockaddr_in()
            destination.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            destination.sin_family = sa_family_t(AF_INET)
            destination.sin_port = UInt16(9).bigEndian
            withUnsafeMutableBytes(of: &destination.sin_addr) { $0.copyBytes(from: peer) }
            try transmit(&destination)
        } else {
            var destination = sockaddr_in6()
            destination.sin6_len = UInt8(MemoryLayout<sockaddr_in6>.size)
            destination.sin6_family = sa_family_t(AF_INET6)
            destination.sin6_port = UInt16(9).bigEndian
            if isLinkLocalV6(peer) { destination.sin6_scope_id = boundIndex }
            withUnsafeMutableBytes(of: &destination.sin6_addr) { $0.copyBytes(from: peer) }
            try transmit(&destination)
        }
    }
}
