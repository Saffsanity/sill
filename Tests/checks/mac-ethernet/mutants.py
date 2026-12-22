"""Mutants of the Mac's Ethernet before its Wi-Fi: EthernetOffer (what a Mac says), EthernetTXT (how) and DiscoveryPolicy (what
a device makes of it). Each must compile and make mac-ethernet/main.swift fail. usage: mutants.py ROOT [NAME PREFIX...]"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
D = "iOSClient/DiscoveryPolicy.swift"
O = "Sources/SillHost/EthernetOffer.swift"
T = "Sources/StreamProtocol/EthernetTXT.swift"
SORT = "($0.interface == primary ? 0 : 1, $0.interface.count, $0.interface) < ($1.interface == primary ? 0 : 1, $1.interface.count, $1.interface)"
SHARED = "        if let router = cable.router, router == radio.router, sameHardware(cable.routerHardware, radio.routerHardware),\n"
PLACE = "        guard !direct, let place, place.port > 0, !networks.contains(where: { $0.address == place.address }) else { return nil }\n"
UP = "        if !i.dead, !i.pathReported, !cableComes, Method.ethernet.rank > route.rank, let up = ethernetPlan(i) {\n"
OFF = "        guard !i.pathReported, let wifi = i.wifi else { return .stay(.lost, recheckAt: nil) }\n"
DOWN = "        let ethernet = i.ethernetFailures == 0 && i.ethernetSince != i.refusedEthernet ? i.ethernet : nil\n"
SETTLED = "        let settled = max(since, i.lastDown ?? since, i.sessionSince ?? since) + cableSettle\n"
M = [
    # What a Mac says.
    ("O1 the Wi-Fi's own address said", O, "let cables = services.filter { $0.hardware == ethernet && $0.linked }", "let cables = services.filter { $0.linked }"),
    ("O2 a cable just pulled still said", O, "$0.hardware == ethernet && $0.linked", "$0.hardware == ethernet"),
    ("O3 said without a Wi-Fi beside it", O, "        return nil\n    }\n\n    /// The Ethernet's address on the network it shares",
     "        if radios.isEmpty, let c = cables.first, let a = c.ipv4.first.flatMap({ IPBytes.parse($0.text) }) { return Offer(interface: c.interface, address: a, link: nil) }\n        return nil\n    }\n\n    /// The Ethernet's address on the network it shares"),
    ("O4 another router's network said", O, SHARED, "        if cable.router != nil, sameHardware(cable.routerHardware, radio.routerHardware),\n"),
    ("O5 the same numbers at another router said", O, "router == radio.router, sameHardware(cable.routerHardware, radio.routerHardware),", "router == radio.router,"),
    ("O6 a router's hardware not known is another", O, "        guard let a, let b, !a.isEmpty, !b.isEmpty else { return true }\n", "        guard let a, let b, !a.isEmpty, !b.isEmpty else { return false }\n"),
    ("O7 hardware addresses by their letters' case", O, "return a.lowercased() == b.lowercased()", "return a == b"),
    ("O8 a link-local address said", O, "bytes.count == count, !IPBytes.isLinkLocal(bytes), !IPBytes.isLoopback(bytes)", "bytes.count == count, !IPBytes.isLoopback(bytes)"),
    ("O9 another subnet of the router said", O, "t.bits == a.bits && a.bits > 0 && IPBytes.parse(t.text).map { IPBytes.contains(network: bytes, bits: a.bits, address: $0) } == true", "t.bits == a.bits"),
    ("O10 a wider subnet said", O, "t.bits == a.bits && a.bits > 0", "a.bits > 0"),
    ("O11 the primary one not first", O, SORT, "($0.interface.count, $0.interface) < ($1.interface.count, $1.interface)"),
    ("O12 by name alone: en13 before en7", O, SORT, "($0.interface == primary ? 0 : 1, $0.interface) < ($1.interface == primary ? 0 : 1, $1.interface)"),
    ("O13 an address macOS will not keep said", O, "for a in mine where !a.passing {", "for a in mine {"),
    ("O14 IPv6 through another router said", O, "        guard cable.router6 == radio.router6 else { return nil }\n", ""),
    ("O15 only the first address looked at", O, "for a in mine where !a.passing {", "for a in mine.prefix(1) where !a.passing {"),
    ("O16 its link-local address not said", O, "link: cable.link.flatMap(linkLocal))", "link: nil)"),
    ("O17 the Wi-Fi's link-local address said", O, "link: cable.link.flatMap(linkLocal))", "link: (radio.link ?? cable.link).flatMap(linkLocal))"),
    ("O18 any address said as link-local", O, "$0.count == 16 && Array($0.prefix(8)) == [0xFE, 0x80, 0, 0, 0, 0, 0, 0] ? $0 : nil", "$0"),
    # How it says it.
    ("T1 sealed with the recognition key itself", T, "SymmetricKey(data: Data(HMAC<SHA256>.authenticationCode(for: Data(label.utf8), using: SymmetricKey(data: recognitionKey))))", "SymmetricKey(data: recognitionKey)"),
    ("T2 the port the other way round", T, "Data([UInt8(place.port >> 8), UInt8(place.port & 0xFF)] + place.address + link)", "Data([UInt8(place.port & 0xFF), UInt8(place.port >> 8)] + place.address + link)"),
    ("T3 the port read the other way round", T, "port: UInt16(b[0]) << 8 | UInt16(b[1])", "port: UInt16(b[1]) << 8 | UInt16(b[0])"),
    ("T4 any address sealed", T, "        guard place.address.count == 4 || place.address.count == 16, let nonce = nonce(tag) else { return nil }\n", "        guard let nonce = nonce(tag) else { return nil }\n"),
    ("T5 no IPv6 opened", T, "[22, 30, 34, 42].contains(bytes.count)", "[22, 30].contains(bytes.count)"),
    ("T6 multicast usable", T, "address[0] != 0 && address[0] < 224", "address[0] != 0"),
    ("T7 link-local usable", T, " && !(address[0] == 169 && address[1] == 254)", ""),
    ("T8 no port needed", T, "            guard port > 0, link.map(", "            guard link.map("),
    ("T9 loopback usable for all", T, "if address[0] == 127 { return loopback }", "if address[0] == 127 { return true }"),
    ("T11 its link-local address not sealed", T, "+ place.address + link)", "+ place.address)"),
    ("T12 … or not read", T, "link: rest.isEmpty ? nil : linkPrefix + rest)", "link: nil)"),
    ("T13 a link-local address of another prefix sealed as Apple's", T, "$0.count == 16 && Array($0.prefix(8)) == linkPrefix ? Array($0.suffix(8)) : nil", "$0.count == 16 ? Array($0.suffix(8)) : nil"),
    ("T14 any address beside it usable", T, "guard port > 0, link.map({ $0.count == 16 && Array($0.prefix(8)) == EthernetTXT.linkPrefix }) ?? true else { return false }", "guard port > 0 else { return false }"),
    ("T10 another key's label", T, 'static let label = "sill-ethernet-v1"', 'static let label = "sill-tag-v1"'),
    # Where a device dials it.
    ("D1 an address on another network dialled", D, "networks.contains { $0.interface == i.name && sameNetwork($0.address, place.address, prefix: $0.prefix) }", "networks.contains { $0.interface == i.name }"),
    ("D2 on any of this device's networks", D, "networks.contains { $0.interface == i.name && sameNetwork(", "networks.contains { sameNetwork("),
    ("D3 its Wi-Fi before its own adapter", D, "let mine = own.filter { $0.type == .wiredEthernet } + own.filter { $0.type == .wifi }", "let mine = own.filter { $0.type == .wifi } + own.filter { $0.type == .wiredEthernet }"),
    ("D4 over peer-to-peer Wi-Fi", D, "        let own = interfaces.filter { !isPeerToPeer($0.name) }\n        let mine", "        let own = interfaces\n        let mine"),
    ("D24 its link-local address lost", D, "EthernetDial(address: place.address, link: place.link,", "EthernetDial(address: place.address, link: nil,"),
    ("D26 the network's address first", D, "plain.contains(dial) == second ? dial.link ?? dial.address : dial.address", "plain.contains(dial) != second ? dial.link ?? dial.address : dial.address"),
    ("D27 never the network's address", D, "plain.contains(dial) == second ? dial.link ?? dial.address : dial.address", "dial.link ?? dial.address"),
    ("D28 the one that answered not remembered", D, "else if dial.link != nil { plain.insert(dial) }", "else if dial.link == nil { plain.insert(dial) }"),
    ("D29 … nor forgotten", D, "if atLink { plain.remove(dial) }", "if atLink { _ = dial }"),
    ("D30 marked without end", D, "            if plain.count > 16 { plain = [] }\n", ""),
    ("D25 a link-local address vouches for a network", D, "sameNetwork($0.address, place.address, prefix: $0.prefix)", "(sameNetwork($0.address, place.address, prefix: $0.prefix) || (place.link != nil && isLinkLocal($0.address)))"),
    ("D5 for a Direct row", D, PLACE, PLACE.replace("!direct, ", "")),
    ("D6 without a port", D, PLACE, PLACE.replace("place.port > 0, ", "")),
    ("D7 this device's own address", D, PLACE, PLACE.replace(", !networks.contains(where: { $0.address == place.address })", "")),
    ("D8 the mask a bit off", D, "0xFF00 >> bits", "0x1FE00 >> bits"),
    ("D9 link-local ones share a network", D, "prefix <= a.count * 8, !isLinkLocal(a), !isLinkLocal(b) else", "prefix <= a.count * 8 else"),
    ("D10 a network of no size", D, "guard a.count == b.count, prefix > 0,", "guard a.count == b.count, prefix >= 0,"),
    ("D11 an adapter taken for the cable", D, ".allSatisfy { isLinkLocal($0.address) || $0.address == [172, 20, 10, 1] }", ".contains { isLinkLocal($0.address) || $0.address == [172, 20, 10, 1] }"),
    ("D12 the hotspot over the cable an adapter", D, "isLinkLocal($0.address) || $0.address == [172, 20, 10, 1]", "isLinkLocal($0.address)"),
    ("D13 the Ethernet before USB", D, "        if wired, usb { return .usb }\n        if ethernet { return .ethernet }\n", "        if ethernet { return .ethernet }\n        if wired, usb { return .usb }\n"),
    ("D14 this device's adapter before the Mac's Ethernet", D, "        if ethernet { return .ethernet }\n        return wired ? .adapter : .listed\n", "        return wired ? .adapter : ethernet ? .ethernet : .listed\n"),
    ("D15 a miss held for good", D, "now - $0.at < ethernetHold", "now >= $0.at"),
    ("D16 a miss never held", D, "each[dial].map { now - $0.at < ethernetHold } ?? false", "false"),
    ("D17 misses not counted in a row", D, "Miss(count: (each[dial]?.count ?? 0) + 1, at: at)", "Miss(count: 1, at: at)"),
    ("D18 one that answers not forgotten", D, "dial.link != nil { plain.insert(dial) }\n            each[dial] = nil\n", "dial.link != nil { plain.insert(dial) }\n"),
    ("D19 the newest miss dropped", D, "each.min(by: { $0.value.at < $1.value.at })", "each.max(by: { $0.value.at < $1.value.at })"),
    ("D20 since a record made again", D, "previous.dial[row.name] == dial ? previous.since[row.name] ?? now : now", "now"),
    ("D21 since whatever place was said", D, "previous.dial[row.name] == dial ? previous.since[row.name] ?? now : now", "previous.since[row.name] ?? now"),
    ("D22 a Mac on Ethernet alone leaves it at a silence", D, "route == .wifi && onEthernet && offered ? .ethernet : route", "route == .wifi && onEthernet ? .ethernet : route"),
    ("D23 the cable's session taken for the Ethernet's", D, "route == .wifi && onEthernet && offered", "onEthernet && offered"),
    # Following it.
    ("P1 never up to it", D, UP, UP.replace("!i.dead, ", "false, ")),
    ("P2 up while this device's Wi-Fi is gone", D, UP, UP.replace("!i.pathReported, ", "")),
    ("P3 not waiting for a cable that comes", D, UP, UP.replace("!cableComes, ", "")),
    ("P4 a failing cable keeps it from its turn", D, "cable != nil && i.upFailures == 0 && i.wiredSince != i.refusedCable", "cable != nil"),
    ("P5 a connection that ended moved up", D, UP, UP.replace("!i.dead, ", "")),
    ("P6 no settle for a young session", D, SETTLED, "        let settled = max(since, i.lastDown ?? since) + cableSettle\n"),
    ("P7 no settle after a move down", D, SETTLED, "        let settled = max(since, i.sessionSince ?? since) + cableSettle\n"),
    ("P8 no settle", D, SETTLED, "        let settled = max(since, i.lastDown ?? since, i.sessionSince ?? since)\n"),
    ("P9 no hysteresis up", D, "        let afterUp = (i.lastUp ?? -.infinity) + pathHysteresis\n", "        let afterUp = -Double.infinity\n"),
    ("P10 no back-off", D, "(i.lastEthernetMiss ?? -.infinity) + upWait(failures: i.ethernetFailures) : -.infinity", "(i.lastEthernetMiss ?? -.infinity) + pathHysteresis : -.infinity"),
    ("P11 a refused place tried again", D, "        if since == i.refusedEthernet { return .stay(.ethernetRefused, recheckAt: nil) }\n", ""),
    ("P12 a gone Ethernet waits for a refused cable", D, "        if route == .ethernet, pathGone(i) { return offEthernet(i) }\n", ""),
    ("P13 off it at a second's silence while it is said", D, "return silence >= (i.ethernet == nil ? pongSilence : ethernetSilence)", "return silence >= pongSilence"),
    ("P14 off it only after 3 s though it is no longer said", D, "return silence >= (i.ethernet == nil ? pongSilence : ethernetSilence)", "return silence >= ethernetSilence"),
    ("P15 off it as soon as it is no longer said", D, "return silence >= (i.ethernet == nil ? pongSilence : ethernetSilence)", "return i.ethernet == nil || silence >= ethernetSilence"),
    ("P16 the silence 5.9 s", D, "static let ethernetSilence = 3.0", "static let ethernetSilence = 5.9"),
    ("P17 off it though this device's own Wi-Fi went", D, OFF, "        guard let wifi = i.wifi else { return .stay(.lost, recheckAt: nil) }\n"),
    ("P18 made again over Wi-Fi though the Mac closed it", D, "if i.dead { return i.ethernet == nil ? .reconnectNow(.wifi, interface: wifi) : .stay(.lost, recheckAt: nil) }", "if i.dead { return .reconnectNow(.wifi, interface: wifi) }"),
    ("P19 no hysteresis down from it", D, "        if let last = i.lastDown, i.now < last + pathHysteresis { return .stay(.downTooSoon, recheckAt: last + pathHysteresis) }\n", ""),
    ("P20 the cable pulled: to Wi-Fi first", D, DOWN, "        let ethernet: String? = nil\n"),
    ("P21 … to an Ethernet that did not answer", D, DOWN, DOWN.replace("i.ethernetFailures == 0 && ", "")),
    ("P22 … to one that reached another Mac", D, DOWN, DOWN.replace(" && i.ethernetSince != i.refusedEthernet", "")),
    ("P23 no look again while on it", D, ".stay(i.ethernet == nil ? .ethernetUnlisted : .ethernet, recheckAt: look)", ".stay(i.ethernet == nil ? .ethernetUnlisted : .ethernet, recheckAt: nil)"),
    ("P24 the look too late once it is no longer said", D, "let look = i.lastPong + (i.ethernet == nil ? pongSilence : ethernetSilence)", "let look = i.lastPong + ethernetSilence"),
    ("P27 its silence not watched beside a cable", D, ".stay(first, recheckAt: min(due ?? look, look))", ".stay(first, recheckAt: due)"),
    ("P25 the later of two looks", D, "[due, at].compactMap { $0 }.min()", "[due, at].compactMap { $0 }.max()"),
    ("P26 the Ethernet ranked over the cable", D, "            case .wired: return 3\n            case .ethernet: return 2\n", "            case .wired: return 2\n            case .ethernet: return 3\n"),
]
want = sys.argv[2:]
chosen = [m for m in M if not want or any(m[0].split(" ")[0] == w for w in want)]
sys.exit(0 if module.mutate("mac-ethernet", chosen, sys.argv[1]) else 1)
