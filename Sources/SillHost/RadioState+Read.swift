import Darwin
import Foundation

extension RadioState {
    /// One look at the interfaces and one at the list of processes, a few milliseconds together. Any thread.
    static func now() -> RadioState {
        var s = RadioState(peerUp: nil, packets: nil, otherAccount: otherSill())
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return s }
        defer { freeifaddrs(list) }
        for p in sequence(first: first, next: { $0.pointee.ifa_next }) where String(cString: p.pointee.ifa_name) == "awdl0" {
            s.peerUp = p.pointee.ifa_flags & UInt32(IFF_UP) != 0
            // The link's own entry has its counters.
            guard let address = p.pointee.ifa_addr, Int32(address.pointee.sa_family) == AF_LINK, let data = p.pointee.ifa_data else { continue }
            let d = data.assumingMemoryBound(to: if_data.self).pointee
            s.packets = Int(d.ifi_ipackets) + Int(d.ifi_opackets)
        }
        return s
    }

    /// Whether a process named as this app's own runs for another person of this Mac; nil when macOS gives no list. The list
    /// says each one's name and whose it is, which every process may read; nobody's name goes into the log.
    private static func otherSill() -> Bool? {
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_ALL]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        size += size / 8        // some start meanwhile
        var all = [kinfo_proc](repeating: kinfo_proc(), count: size / MemoryLayout<kinfo_proc>.stride)
        size = all.count * MemoryLayout<kinfo_proc>.stride
        guard sysctl(&mib, 3, &all, &size, nil, 0) == 0 else { return nil }
        let me = getuid()
        return all.prefix(size / MemoryLayout<kinfo_proc>.stride).contains { p in
            guard p.kp_eproc.e_ucred.cr_uid != me else { return false }
            return withUnsafeBytes(of: p.kp_proc.p_comm) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) } == "Sill"
        }
    }
}
