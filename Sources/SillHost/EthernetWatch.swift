import Foundation
import SystemConfiguration

/// Reads what EthernetOffer decides from, this Mac's network services as SCDynamicStore has them, at the start and whenever
/// an address, a router or a service changes, and hands on the address to say when it changes. Read-only: no permission, no
/// setting touched, no polling; a change is read half a second after the last of its burst (a dock coming up changes several
/// keys), and what it says goes into the Bonjour record at once (`onChange`). On a test host with SILL_TEST_ETHERNET the
/// script says it instead, and this Mac's own network is never read.
final class EthernetWatch: @unchecked Sendable {
    private let queue = DispatchQueue(label: "sill.ethernet", qos: .utility)
    private let onChange: (EthernetOffer.Offer?) -> Void
    private var store: SCDynamicStore?
    private var readScheduled = false
    /// What was last said, read by any thread (`said`).
    private let lock = NSLock()
    private var value: EthernetOffer.Offer?

    static let coalesce: TimeInterval = 0.5

    /// `onChange` is called on this object's own queue.
    init(onChange: @escaping (EthernetOffer.Offer?) -> Void) { self.onChange = onChange }

    /// The address devices are told to come in on now; nil for none. Thread-safe: the Bonjour record is made on the network
    /// queue.
    var said: EthernetOffer.Offer? {
        lock.lock(); defer { lock.unlock() }
        return value
    }

    /// Starts watching, or runs `script` (a test host's).
    func start(script: [(address: [UInt8]?, at: TimeInterval)]?) {
        queue.async { [self] in
            if let script {
                for step in script {
                    queue.asyncAfter(deadline: .now() + step.at) { [self] in say(step.address.map { EthernetOffer.Offer(interface: "test", address: $0) }) }
                }
                return
            }
            guard store == nil else { return }
            var context = SCDynamicStoreContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
                                                retain: nil, release: nil, copyDescription: nil)
            guard let s = SCDynamicStoreCreate(nil, "Sill Ethernet" as CFString, { _, _, info in
                guard let info else { return }
                Unmanaged<EthernetWatch>.fromOpaque(info).takeUnretainedValue().changed()
            }, &context) else { return }
            // Real interfaces' alone: peer-to-peer Wi-Fi's address and link come and go all the time.
            let patterns = ["State:/Network/Service/[^/]+/IPv[46]", "State:/Network/Interface/(en|bond|bridge|vlan)[0-9]+/(Link|IPv6)",
                            "State:/Network/Global/IPv4"]
            SCDynamicStoreSetNotificationKeys(s, nil, patterns as CFArray)
            SCDynamicStoreSetDispatchQueue(s, queue)
            store = s
            read()
        }
    }

    /// On `queue`: one read after the burst settles.
    private func changed() {
        guard !readScheduled else { return }
        readScheduled = true
        queue.asyncAfter(deadline: .now() + Self.coalesce) { [self] in
            readScheduled = false
            read()
        }
    }

    private func read() {
        let facts = Self.services()
        say(EthernetOffer.offer(facts.services, primary: facts.primary))
    }

    /// On `queue`: hands on what is said now, when it is another than before.
    private func say(_ offer: EthernetOffer.Offer?) {
        lock.lock()
        let same = value == offer
        value = offer
        lock.unlock()
        if !same { onChange(offer) }
    }

    /// This Mac's network services with addresses now, and the interface it sends by first.
    static func services() -> (services: [EthernetOffer.Service], primary: String?) {
        guard let store = SCDynamicStoreCreate(nil, "Sill Ethernet (read)" as CFString, nil, nil) else { return ([], nil) }
        func dict(_ key: String) -> [String: Any]? { SCDynamicStoreCopyValue(store, key as CFString) as? [String: Any] }
        var out: [String: EthernetOffer.Service] = [:]
        let keys = (SCDynamicStoreCopyKeyList(store, "State:/Network/Service/[^/]+/IPv[46]" as CFString) as? [String]) ?? []
        for key in keys.sorted() {
            let parts = key.split(separator: "/").map(String.init)
            guard parts.count == 5, let d = dict(key), let interface = d["InterfaceName"] as? String else { continue }
            let id = parts[3], addresses = d["Addresses"] as? [String] ?? []
            // The interface's own IPv6 addresses, each with its flags in the same order (as Reachability reads them): the
            // link-local one is there alone.
            let v6 = dict("State:/Network/Interface/\(interface)/IPv6")
            let own = v6?["Addresses"] as? [String] ?? [], flags = v6?["Flags"] as? [Int] ?? []
            var s = out[id] ?? EthernetOffer.Service(interface: interface,
                                                     hardware: dict("Setup:/Network/Service/\(id)/Interface")?["Hardware"] as? String ?? "",
                                                     linked: dict("State:/Network/Interface/\(interface)/Link")?["Active"] as? Bool ?? true,
                                                     link: own.first { AddressList.isLinkLocalV6($0) })
            if parts[4] == "IPv4" {
                let masks = d["SubnetMasks"] as? [String] ?? []
                s.ipv4 = zip(addresses, masks).map { a, m in
                    EthernetOffer.Address(text: a, bits: IPBytes.parse(m).map { $0.reduce(0) { $0 + $1.nonzeroBitCount } } ?? 0)
                }
                s.router = d["Router"] as? String
                s.routerHardware = d["ARPResolvedHardwareAddress"] as? String
            } else {
                let bits = d["PrefixLength"] as? [Int] ?? []
                let passing = AddressList.IPv6Entry.temporary | AddressList.IPv6Entry.deprecated
                s.ipv6 = zip(addresses, bits).map { a, b in
                    let flag = own.firstIndex(of: a).flatMap { $0 < flags.count ? flags[$0] : nil } ?? 0
                    return EthernetOffer.Address(text: a, bits: b, passing: flag & passing != 0)
                }
                s.router6 = d["Router"] as? String
            }
            out[id] = s
        }
        return (out.values.sorted { $0.interface < $1.interface }, dict("State:/Network/Global/IPv4")?["PrimaryInterface"] as? String)
    }
}
