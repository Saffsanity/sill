import Foundation

/// Which of this Mac's addresses it tells its devices to come in on first: its Ethernet's, while it is on Ethernet and
/// Wi-Fi at once and both are on one network (Noah, 2026-12-22: "Sill should prefer Ethernet by itself … USB > Ethernet >
/// Wi-Fi > Direct > VPN"). The Mac's Bonjour name resolves to both addresses, so a device on that network took either: his
/// came in over a docked Mac's Wi-Fi 10 times and over its Ethernet 26 times in six hours of Sill's log. The address goes
/// into the TXT record, sealed (`e`, EthernetTXT); the device dials it first, and the row as listed when it does not answer
/// (DiscoveryPolicy.firstDial).
///
/// Nothing is said when there is nothing to choose or nothing to be sure of:
/// - no Wi-Fi, or no network on it: every address a device finds is the Ethernet's already;
/// - an Ethernet port without a network of its own: no cable, one just pulled, one with nothing at the other end, no address
///   from the router (only a link-local one);
/// - an Ethernet on another network than the Wi-Fi's: another router, another subnet, or, where macOS knows both routers'
///   hardware addresses, the same numbers at another router (two homes' 192.168.1.1). A device that sees this Mac on the
///   Wi-Fi's network may not reach it there;
/// - what is no Ethernet to the router: the USB cable to an iPhone or iPad and its hotspot over it, a Thunderbolt Bridge to
///   another Mac, a virtual machine's or a VPN's interface. None of them has the Wi-Fi's router, so the rule above leaves
///   them out; a bridge or a bond of real ports that has it counts as the Ethernet it is.
///
/// Of several, the one macOS sends by first (the primary one), else the first by name. An IPv4 address before an IPv6 one,
/// whose network a device can check as well (its /64); never a link-local one alone: every network has the same. The
/// interface's link-local address goes beside it, for the dial itself (EthernetTXT.Place).
///
/// Pure: checked in Tests/checks/mac-ethernet. EthernetWatch reads the facts and hears of their changes.
enum EthernetOffer {
    /// A network service of this Mac that has addresses now, as SCDynamicStore says it: one with no cable, or turned off, has
    /// none and is not there.
    struct Service: Equatable, Sendable {
        /// "en0".
        var interface: String
        /// Its Setup's `Hardware`: "AirPort" for Wi-Fi, "Ethernet" for the rest (the USB cable's and a bridge's too).
        var hardware: String
        /// Something is at the other end (the interface's `Link`). macOS keeps the addresses for some seconds after a cable
        /// is pulled; this says it at once, so a device on the Ethernet hears that it went while there is time to move.
        var linked = true
        var ipv4: [Address] = []
        /// The IPv4 router and its hardware address, as ARP resolved it: macOS's own signature of a network.
        var router: String?
        var routerHardware: String?
        var ipv6: [Address] = []
        var router6: String?
        /// Its link-local IPv6 address, which its service does not list; nil with IPv6 off.
        var link: String?
    }

    /// An address and its network's prefix length; `passing` for an IPv6 address macOS will not keep (temporary, deprecated).
    struct Address: Equatable, Sendable {
        var text: String
        var bits: Int
        var passing = false
    }

    static let wifi = "AirPort", ethernet = "Ethernet"

    /// What to say: the addresses, as their bytes, and their interface for the log.
    struct Offer: Equatable, Sendable {
        var interface: String
        var address: [UInt8]
        var link: [UInt8]?
    }

    /// What to say now; nil for nothing (above).
    static func offer(_ services: [Service], primary: String?) -> Offer? {
        let radios = services.filter { $0.hardware == wifi }
        let cables = services.filter { $0.hardware == ethernet && $0.linked }
            .sorted { ($0.interface == primary ? 0 : 1, $0.interface.count, $0.interface) < ($1.interface == primary ? 0 : 1, $1.interface.count, $1.interface) }
        for cable in cables {
            for radio in radios {
                if let a = shared(cable, radio) { return Offer(interface: cable.interface, address: a, link: cable.link.flatMap(linkLocal)) }
            }
        }
        return nil
    }

    /// The Ethernet's address on the network it shares with the Wi-Fi: its IPv4 one, else its lasting IPv6 one.
    static func shared(_ cable: Service, _ radio: Service) -> [UInt8]? {
        if let router = cable.router, router == radio.router, sameHardware(cable.routerHardware, radio.routerHardware),
           let a = address(cable.ipv4, on: radio.ipv4, count: 4) { return a }
        guard cable.router6 == radio.router6 else { return nil }
        return address(cable.ipv6, on: radio.ipv6, count: 16)
    }

    /// The first of `mine` on a network one of `theirs` is on: the same length of prefix, and the same prefix.
    private static func address(_ mine: [Address], on theirs: [Address], count: Int) -> [UInt8]? {
        for a in mine where !a.passing {
            guard let bytes = IPBytes.parse(a.text), bytes.count == count, !IPBytes.isLinkLocal(bytes), !IPBytes.isLoopback(bytes) else { continue }
            if theirs.contains(where: { t in
                t.bits == a.bits && a.bits > 0 && IPBytes.parse(t.text).map { IPBytes.contains(network: bytes, bits: a.bits, address: $0) } == true
            }) { return bytes }
        }
        return nil
    }

    /// A link-local address in fe80::/64, as macOS makes them; nil for any other.
    private static func linkLocal(_ text: String) -> [UInt8]? {
        IPBytes.parse(text).flatMap { $0.count == 16 && Array($0.prefix(8)) == [0xFE, 0x80, 0, 0, 0, 0, 0, 0] ? $0 : nil }
    }

    /// Two hardware addresses of a router that may be one's: the same, or either not known.
    private static func sameHardware(_ a: String?, _ b: String?) -> Bool {
        guard let a, let b, !a.isEmpty, !b.isEmpty else { return true }
        return a.lowercased() == b.lowercased()
    }

    // MARK: Words for the log

    /// Sill.app's log when what it says changes: "Ethernet: devices come in on en13 (192.168.1.148) first, not on this Mac’s
    /// Wi‑Fi." and "Ethernet: this Mac no longer has it beside its Wi‑Fi; devices come in as they find it."
    static func line(_ offer: Offer?) -> String {
        guard let offer else { return "Ethernet: this Mac no longer has it beside its Wi\u{2011}Fi; devices come in as they find it." }
        return "Ethernet: devices come in on \(offer.interface) (\(IPBytes.text(offer.address))) first, not on this Mac’s Wi\u{2011}Fi."
    }

    // MARK: TEST ONLY: SILL_TEST_ETHERNET

    /// SILL_TEST_ETHERNET's script on a test host, whose own interfaces are never read: "127.0.0.1" from its start, or what is
    /// said from each second on, "none@0,127.0.0.1@4,none@9". Nil when nothing in it reads.
    static func testScript(_ text: String) -> [(address: [UInt8]?, at: TimeInterval)]? {
        var steps: [(address: [UInt8]?, at: TimeInterval)] = []
        for item in text.split(separator: ",") {
            let parts = item.split(separator: "@", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count <= 2, let at = parts.count == 2 ? TimeInterval(parts[1]) : 0, at >= 0, at.isFinite else { continue }
            if parts[0] == "none" { steps.append((nil, at)) } else if let a = IPBytes.parse(parts[0]) { steps.append((a, at)) }
        }
        return steps.isEmpty ? nil : steps.sorted { $0.at < $1.at }
    }
}
