import Foundation

// The Mac's own Ethernet before its Wi-Fi (Noah, 2026-12-22), both ends on their own: EthernetOffer (what a Mac says),
// EthernetTXT (how), DiscoveryPolicy (what a device makes of it). Compiled by ../module.py with the files in module.txt.

setvbuf(stdout, nil, _IOLBF, 0)
var failures = 0, passes = 0
func check(_ name: String, _ ok: Bool) { if ok { passes += 1; print("ok   \(name)") } else { failures += 1; print("FAIL \(name)") } }
func eq<T: Equatable>(_ a: T, _ b: T, _ name: String) {
    if a == b { passes += 1; print("ok   \(name)") } else { failures += 1; print("FAIL \(name): got \(a), expected \(b)") }
}
typealias P = DiscoveryPolicy
typealias O = EthernetOffer
typealias T = EthernetTXT
/// Small, seeded, the same at every run.
struct Seeded: RandomNumberGenerator {
    var s: UInt64
    mutating func next() -> UInt64 { s &+= 0x9E3779B97F4A7C15; var z = s; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; return z ^ (z >> 31) }
}
func ip(_ s: String) -> [UInt8] { IPBytes.parse(s)! }

// MARK: What a Mac says (EthernetOffer)

// A MacBook Pro in its dock, shaped as SCDynamicStore had Noah's on 2026-12-22: Wi-Fi and the dock's Ethernet on one network,
// the iPad on the USB cable ("iPhone USB", a link-local address alone) and Tailscale. Wi-Fi is the primary one.
let router = "02:00:5e:10:20:30"
let wifi = O.Service(interface: "en0", hardware: "AirPort", ipv4: [O.Address(text: "192.168.1.34", bits: 24)], router: "192.168.1.1", routerHardware: router,
                     ipv6: [O.Address(text: "fd00:1234:5678:9abc:1083:aa29:4357:c7a9", bits: 64)])
let dock = O.Service(interface: "en13", hardware: "Ethernet", ipv4: [O.Address(text: "192.168.1.148", bits: 24)], router: "192.168.1.1", routerHardware: router,
                     ipv6: [O.Address(text: "fd00:1234:5678:9abc:4f4:34e3:a317:a0ad", bits: 64)], link: "fe80::1c49:3bcc:cf13:aa01")
let cable = O.Service(interface: "en14", hardware: "Ethernet", ipv4: [O.Address(text: "169.254.149.97", bits: 16)])
let vpn = O.Service(interface: "utun4", hardware: "", ipv4: [O.Address(text: "100.101.102.103", bits: 32)], router: "100.101.102.103",
                    ipv6: [O.Address(text: "fd7a:115c:a1e0::1234", bits: 48)], router6: "fd7a:115c:a1e0::")
func said(_ s: [O.Service], primary: String? = "en0") -> String? { O.offer(s, primary: primary).map { "\($0.interface) \(IPBytes.text($0.address))" } }
func with(_ s: O.Service, _ change: (inout O.Service) -> Void) -> O.Service { var c = s; change(&c); return c }
eq(said([wifi, dock, cable, vpn]), "en13 192.168.1.148", "offer: the docked Mac: its Ethernet's address, though Wi-Fi is the primary one")
eq(said([cable, dock, vpn, wifi]), "en13 192.168.1.148", "offer: … in any order")
eq(said([wifi, cable, vpn]), nil, "offer: undocked: none")
eq(said([dock, cable, vpn]), nil, "offer: Wi-Fi off: none, as every address is the Ethernet's already")
eq(said([]), nil, "offer: no network: none")
eq(said([wifi, with(dock) { $0.linked = false }]), nil, "offer: its cable just pulled, its address still there: none")
eq(said([wifi, with(dock) { $0.ipv4 = []; $0.ipv6 = []; $0.router = nil }]), nil, "offer: plugged in with nothing at the other end: none")
eq(said([wifi, with(dock) { $0.ipv4 = [O.Address(text: "169.254.10.1", bits: 16)]; $0.router = nil; $0.ipv6 = [] }]), nil, "offer: no address from the router: none")
eq(said([wifi, with(dock) { $0.ipv4 = [O.Address(text: "192.168.7.20", bits: 24)]; $0.router = "192.168.7.1"; $0.ipv6 = [] }]), nil, "offer: another network: none")
eq(said([wifi, with(dock) { $0.routerHardware = "aa:bb:cc:dd:ee:ff"; $0.ipv6 = [] }]), nil, "offer: the same numbers at another router: none")
eq(said([wifi, with(dock) { $0.routerHardware = nil }]), "en13 192.168.1.148", "offer: the router's hardware not known yet: the router's address and the subnet say it")
eq(said([wifi, with(dock) { $0.routerHardware = router.uppercased() }]), "en13 192.168.1.148", "offer: its hardware address in capitals: the same")
eq(said([wifi, with(dock) { $0.ipv4 = [O.Address(text: "192.168.2.148", bits: 24)]; $0.ipv6 = [] }]), nil, "offer: the same router, another subnet: none")
eq(said([wifi, with(dock) { $0.ipv4 = [O.Address(text: "192.168.1.148", bits: 16)]; $0.ipv6 = [] }]), nil, "offer: the same router, a wider subnet: none")
eq(said([wifi, with(dock) { $0.interface = "bridge0"; $0.ipv4 = [O.Address(text: "192.168.2.1", bits: 24)]; $0.router = nil; $0.ipv6 = [] }]), nil,
   "offer: a Thunderbolt Bridge to another Mac: none")
eq(said([wifi, with(dock) { $0.interface = "bridge0" }]), "bridge0 192.168.1.148", "offer: a bridge of ports on the router's network: Ethernet")
eq(said([wifi, with(dock) { $0.interface = "en14"; $0.ipv4 = [O.Address(text: "172.20.10.2", bits: 28)]; $0.router = "172.20.10.1"; $0.ipv6 = [] }]), nil,
   "offer: an iPhone's hotspot over the USB cable: none")
eq(said([wifi, with(dock) { $0.hardware = "" }]), nil, "offer: a virtual machine's or a VPN's interface with the same numbers: none")
let second = with(dock) { $0.interface = "en7"; $0.ipv4 = [O.Address(text: "192.168.1.9", bits: 24)] }
eq(said([wifi, dock, second]), "en7 192.168.1.9", "offer: two Ethernets: the first by name (en7 before en13)")
eq(said([wifi, dock, second], primary: "en13"), "en13 192.168.1.148", "offer: … but the primary one first")
eq(said([wifi, with(second) { $0.linked = false }, dock]), "en13 192.168.1.148", "offer: … of those with a link")
eq(said([wifi, with(second) { $0.router = "10.0.0.1"; $0.ipv6 = [] }, dock]), "en13 192.168.1.148", "offer: … of those on the Wi-Fi's network")
eq(said([wifi, with(dock) { $0.ipv4 = [O.Address(text: "169.254.3.3", bits: 16), O.Address(text: "192.168.1.148", bits: 24)] }]), "en13 192.168.1.148", "offer: a link-local address beside its own is passed over")
// IPv6 alone.
let wifi6 = with(wifi) { $0.ipv4 = []; $0.router = nil; $0.routerHardware = nil }, dock6 = with(dock) { $0.ipv4 = []; $0.router = nil; $0.routerHardware = nil }
eq(said([wifi6, dock6]), "en13 fd00:1234:5678:9abc:4f4:34e3:a317:a0ad", "offer: a network with IPv6 alone: its lasting address there")
eq(said([wifi6, with(dock6) { $0.ipv6[0].passing = true }]), nil, "offer: … never one macOS will not keep")
eq(said([wifi6, with(dock6) { $0.ipv6 = [O.Address(text: "fe80::1c49:3bcc:cf13:f6e1", bits: 64)] }]), nil, "offer: … never a link-local one")
eq(said([with(wifi6) { $0.ipv6 = [O.Address(text: "fe80::1", bits: 64)] }, with(dock6) { $0.ipv6 = [O.Address(text: "fe80::2", bits: 64)] }]), nil, "offer: … though every network's look alike")
eq(said([wifi6, with(dock6) { $0.ipv6 = [O.Address(text: "fd00:1234:5678:ffff::1", bits: 64)] }]), nil, "offer: … never another network's")
eq(said([with(wifi6) { $0.router6 = "fe80::a" }, with(dock6) { $0.router6 = "fe80::b" }]), nil, "offer: … nor through another router")
// The interface's link-local address beside it, which is what a device dials.
let linkBytes = ip("fe80::1c49:3bcc:cf13:aa01")
eq(O.offer([wifi, dock], primary: "en0"), O.Offer(interface: "en13", address: ip("192.168.1.148"), link: linkBytes), "offer: its link-local address goes along")
eq(O.offer([wifi, with(dock) { $0.link = nil }], primary: "en0"), O.Offer(interface: "en13", address: ip("192.168.1.148"), link: nil), "offer: … none with IPv6 off, and the address alone")
eq(O.offer([wifi, with(dock) { $0.link = "fe80:1::1" }], primary: "en0")?.link, nil, "offer: … none of another prefix than Apple's")
eq(O.offer([wifi, with(dock) { $0.link = "192.168.1.9" }], primary: "en0")?.link, nil, "offer: … nor what is no such address")
eq(O.offer([with(wifi) { $0.link = "fe80::77" }, dock], primary: "en0")?.link, linkBytes, "offer: … never the Wi-Fi's")
eq(O.line(O.Offer(interface: "en13", address: ip("192.168.1.148"), link: linkBytes)), "Ethernet: devices come in on en13 (192.168.1.148) first, not on this Mac’s Wi\u{2011}Fi.", "the log's line")
eq(O.line(nil), "Ethernet: this Mac no longer has it beside its Wi\u{2011}Fi; devices come in as they find it.", "… and when it goes")
func script(_ s: String) -> String { (O.testScript(s) ?? []).map { "\($0.address.map(IPBytes.text) ?? "none")@\($0.at)" }.joined(separator: " ") }
eq(script("127.0.0.1"), "127.0.0.1@0.0", "SILL_TEST_ETHERNET: one address, from the start")
eq(script("none@0, 127.0.0.1@4.5,none@9"), "none@0.0 127.0.0.1@4.5 none@9.0", "… a script")
eq(script("127.0.0.1@9,none@3"), "none@3.0 127.0.0.1@9.0", "… in the order of its seconds")
check("… nothing readable: none", O.testScript("") == nil && O.testScript("en13") == nil && O.testScript("127.0.0.1@x") == nil && O.testScript("127.0.0.1@-1") == nil)

// MARK: How it says it (EthernetTXT)

let key = Data((0..<32).map { UInt8($0) }), other = Data((1...32).map { UInt8($0) })
let nonce = Data([1, 2, 3, 4, 5, 6]), tag = RecognitionTag.make(recognitionKey: key, nonce: nonce)!
let place = T.Place(address: ip("192.168.1.148"), port: 52114), place6 = T.Place(address: ip("fd00:1234:5678:9abc:4f4:34e3:a317:a0ad"), port: 7455)
// Made by hand in Python (RFC 8439's ChaCha20-Poly1305, checked against the RFC's own example), so both ends agree with it.
eq(tag, "AQIDBAUGZbeEBvBH", "the tag of the vector")
eq(T.seal(place, recognitionKey: key, tag: tag), "fg8B1ACsjzChQ4SHTEaA7CzclikGUA", "seal: an IPv4 place is the vector's 30 characters")
eq(T.seal(place6, recognitionKey: key, tag: tag), "qII8fBMMqj3W5qmx2sX2TsdMltBX6mu6VRJYopnwRMhKPw", "seal: an IPv6 one the vector's 46")
let linked = T.Place(address: place.address, port: place.port, link: linkBytes), linked6 = T.Place(address: place6.address, port: place6.port, link: linkBytes)
eq(T.seal(linked, recognitionKey: key, tag: tag), "fg8B1ACs4Ax3lmJWRCcMQ4IDdSApxRqOmNs69wn6", "seal: with its link-local address the vector's 40")
eq(T.seal(linked6, recognitionKey: key, tag: tag), "qII8fBMMqj3W5qmx2sX2TsdM_GRIOiV4aSIaxBNGnnfsQpi2ogCyBBzL", "seal: … over IPv6 the vector's 56, the longest there is")
let sealed = T.seal(place, recognitionKey: key, tag: tag)!, sealed6 = T.seal(place6, recognitionKey: key, tag: tag)!
eq(T.open(sealed, recognitionKey: key, tag: tag), place, "open: the place again")
eq(T.open(sealed6, recognitionKey: key, tag: tag), place6, "open: … over IPv6")
eq(T.open(T.seal(linked, recognitionKey: key, tag: tag), recognitionKey: key, tag: tag), linked, "open: … with its link-local address")
eq(T.open(T.seal(linked6, recognitionKey: key, tag: tag), recognitionKey: key, tag: tag), linked6, "open: … with both of IPv6")
eq(T.open(T.seal(T.Place(address: place.address, port: 5, link: ip("fe80:1::1")), recognitionKey: key, tag: tag), recognitionKey: key, tag: tag), T.Place(address: place.address, port: 5),
   "seal: a link-local address of another prefix is left out")
check("open: a device not paired with this Mac (another key) reads nothing", T.open(sealed, recognitionKey: other, tag: tag) == nil)
let later = RecognitionTag.make(recognitionKey: key)!
check("open: under another record's tag nothing: a value cannot be put into another record", T.open(sealed, recognitionKey: key, tag: later) == nil)
check("open: no value, no tag, or a tag that is none", T.open(nil, recognitionKey: key, tag: tag) == nil && T.open(sealed, recognitionKey: key, tag: nil) == nil
      && T.open(sealed, recognitionKey: key, tag: "short") == nil && T.seal(place, recognitionKey: key, tag: "") == nil)
var forged = 0
for i in sealed.indices { for c in "AQgw_-9z" where sealed[i] != c {
    var s = sealed; s.replaceSubrange(i...i, with: String(c))
    if T.open(s, recognitionKey: key, tag: tag) != nil { forged += 1 }
}}
check("open: not one changed character passes", forged == 0)
check("open: other values: empty, plain words, another length, one too long", ["", "192.168.1.148:52114", String(sealed.dropLast(4)), sealed + "AAAA", String(repeating: "A", count: 400)]
      .allSatisfy { T.open($0, recognitionKey: key, tag: tag) == nil })
check("seal: every registration another value", T.seal(place, recognitionKey: key, tag: later) != sealed)
check("seal: it shows no address", !sealed.contains("192.168") && Base64URL.decode(sealed).map { !$0.starts(with: [0xCB, 0x92]) && $0.range(of: Data(place.address)) == nil } == true)
check("seal: an address of another length is none", T.seal(T.Place(address: [1, 2, 3], port: 1), recognitionKey: key, tag: tag) == nil)
eq(T.key, "e", "the TXT key")
check("the record's keys are apart", Set([T.key, RecognitionTag.txtKey, HomeDoorTXT.key, VersionTXT.key]).count == 4)
for (a, port, ok) in [("10.0.0.5", 1, true), ("192.168.1.20", 52114, true), ("10.0.0.5", 0, false), ("0.0.0.0", 5, false), ("127.0.0.1", 5, false), ("169.254.1.1", 5, false),
                      ("224.0.0.251", 5, false), ("255.255.255.255", 5, false), ("fd00::1", 5, true), ("2001:db8::1", 5, true), ("fe80::1", 5, false), ("ff02::fb", 5, false),
                      ("::1", 5, false), ("::", 5, false)] as [(String, UInt16, Bool)] {
    eq(T.Place(address: ip(a), port: port).usable(), ok, "usable: \(a) at \(port): \(ok ? "yes" : "no")")
}
check("usable: with a link-local address beside it, and only such a one", linked.usable() && linked6.usable() && !T.Place(address: place.address, port: 5, link: ip("fd00::1")).usable()
      && !T.Place(address: place.address, port: 5, link: [1, 2]).usable() && !T.Place(address: ip("fe80::1"), port: 5, link: linkBytes).usable())
check("usable: a test host's loopback only when asked for", T.Place(address: ip("127.0.0.1"), port: 5).usable(loopback: true) && T.Place(address: ip("::1"), port: 5).usable(loopback: true)
      && !T.Place(address: ip("::"), port: 5).usable(loopback: true) && !T.Place(address: [10, 0, 0], port: 5).usable())

// MARK: Where a device dials it (DiscoveryPolicy)

typealias I = P.Interface
let en0 = I(name: "en0", type: .wifi), en2 = I(name: "en2", type: .wiredEthernet), anpi0 = I(name: "anpi0", type: .wiredEthernet), awdl0 = I(name: "awdl0", type: .wifi)
let utun = I(name: "utun3", type: .other), cell = I(name: "pdp_ip0", type: .cellular)
typealias N = (interface: String, address: [UInt8], prefix: Int)
let home: [N] = [("en0", ip("192.168.1.51"), 24), ("en0", ip("fe80::1"), 64), ("en0", ip("fd00:1234:5678:9abc::5"), 64), ("pdp_ip0", ip("10.3.3.3"), 8)]
typealias Said = (address: [UInt8], port: UInt16, link: [UInt8]?)
let at: Said = (place.address, place.port, nil), at6: Said = (place6.address, place6.port, nil)
func dial(_ p: Said?, _ i: [I], _ n: [N], direct: Bool = false) -> String? {
    P.ethernetDial(place: p, direct: direct, interfaces: i, networks: n)
        .map { "\(P.addressText($0.address)):\($0.port)\($0.link.map { " or \(P.addressText($0))" } ?? "") \($0.interface)" }
}
eq(dial(at, [en0], home), "192.168.1.148:52114 en0", "dial: on this device's own network, over its Wi-Fi")
eq(dial(at6, [en0], home), "fd00:1234:5678:9abc:4f4:34e3:a317:a0ad:7455 en0", "dial: … by an IPv6 address on its /64")
eq(dial((at.address, at.port, linkBytes), [en0], home), "192.168.1.148:52114 or fe80::1c49:3bcc:cf13:aa01 en0", "dial: with its link-local address when it says one, on the interface its network one vouches for")
eq(dial((at6.address, at6.port, linkBytes), [en0], home), "fd00:1234:5678:9abc:4f4:34e3:a317:a0ad:7455 or fe80::1c49:3bcc:cf13:aa01 en0", "dial: … on an IPv6 network too")
eq(dial((at.address, at.port, linkBytes), [en0], [("en0", ip("10.0.0.5"), 24), ("en0", ip("fe80::1"), 64)]), nil, "dial: … never on another network, where every link-local address looks at home")
eq(dial(nil, [en0], home), nil, "dial: a Mac that says none")
eq(dial((at.address, 0, linkBytes), [en0], home), nil, "dial: no port")
eq(dial(at, [en0], [("en0", ip("10.0.0.5"), 24)]), nil, "dial: an address on another network is never dialled")
eq(dial(at, [en0], [("en0", ip("192.3.3.3"), 8)]), "192.168.1.148:52114 en0", "dial: a wide network holds it")
eq(dial(at, [en0], [("en0", ip("192.168.1.51"), 0)]), nil, "dial: a network of no known size holds none")
eq(dial(at, [en2], home), nil, "dial: this device is on that network over an interface the Mac is not seen on")
eq(dial(at, [], home), nil, "dial: the Mac seen on no interface")
eq(dial(at, [en0], home, direct: true), nil, "dial: never for a Direct row")
eq(dial(at, [awdl0], [("awdl0", ip("192.168.1.51"), 24)]), nil, "dial: never over peer-to-peer Wi-Fi")
eq(dial(at, [utun, cell], [("utun3", ip("192.168.1.51"), 24), ("pdp_ip0", ip("192.168.1.51"), 24)]), nil, "dial: nor over a VPN or cellular")
eq(dial(at, [en0], [("en0", place.address, 24)]), nil, "dial: never this device's own address")
eq(dial(at, [en0, en2], home + [("en2", ip("192.168.1.77"), 24)]), "192.168.1.148:52114 en2", "dial: over this iPad's own Ethernet adapter before its Wi-Fi")
eq(dial(at, [en0, en2], home + [("en2", ip("fe80::9"), 64), ("en2", ip("169.254.9.9"), 16)]), "192.168.1.148:52114 en0", "dial: … not over the USB cable, which has no such network")
var wrongMask = 0, masks = 0
var rng = Seeded(s: 20261222)
for _ in 0..<6000 {
    let n = Bool.random(using: &rng) ? 4 : 16, bits = Int.random(in: -1...(n * 8 + 1), using: &rng)
    var a = (0..<n).map { _ in UInt8.random(in: 0...255, using: &rng) }, b = a
    if Bool.random(using: &rng) { let i = Int.random(in: 0..<n * 8, using: &rng); b[i / 8] ^= 0x80 >> (i % 8) }
    if a[0] == 169 || a[0] == 0xFE { a[0] = 9 }     // link-local ones apart, below
    if b[0] == 169 || b[0] == 0xFE { b[0] = 9 }
    // The rule said again, bit by bit.
    let same = bits >= 1 && bits <= n * 8 && (0..<max(0, min(bits, n * 8))).allSatisfy { a[$0 / 8] & (0x80 >> ($0 % 8)) == b[$0 / 8] & (0x80 >> ($0 % 8)) }
    masks += 1
    if P.sameNetwork(a, b, prefix: bits) != same { wrongMask += 1 }
}
check("sameNetwork: \(masks) random pairs as bit by bit", wrongMask == 0)
check("sameNetwork: never of two kinds, never link-local", !P.sameNetwork(ip("10.0.0.1"), ip("fd00::1"), prefix: 8) && !P.sameNetwork(ip("fe80::1"), ip("fe80::2"), prefix: 64)
      && !P.sameNetwork(ip("169.254.1.1"), ip("169.254.1.2"), prefix: 16))
let own: [(interface: String, address: [UInt8])] = [("en0", ip("192.168.1.51")), ("en2", ip("fe80::9")), ("en2", ip("169.254.9.9")), ("en3", ip("192.168.1.77")), ("en3", ip("fe80::3")),
                                                    ("en4", ip("172.20.10.1")), ("en4", ip("fe80::4")), ("en5", ip("172.20.10.2"))]
check("isUSB: the cable to the Mac: link-local addresses alone, or none yet", P.isUSB("en2", own: own) && P.isUSB("anpi0", own: own))
check("isUSB: an Ethernet adapter on a network is none", !P.isUSB("en3", own: own))
check("isUSB: an iPhone sharing its connection over the cable is on the cable; a device on an iPhone's hotspot is not", P.isUSB("en4", own: own) && !P.isUSB("en5", own: own))
var table: [String] = []
for w in [false, true] { for u in [false, true] { for e in [false, true] { table.append("\(P.firstDial(wired: w, usb: u, ethernet: e))") } } }
eq(table, ["listed", "ethernet", "listed", "ethernet", "adapter", "ethernet", "usb", "usb"], "firstDial: USB, the Mac's Ethernet, this device's adapter, the row as listed")
check("the order: USB over the Mac's Ethernet over its Wi-Fi over Direct", [P.Method.wired, .ethernet, .wifi, .direct].map(\.rank) == [3, 2, 1, 0])
check("the waits: 1 s for a dial of it, ten minutes after one that did not answer, 3 s of silence on it", P.ethernetWait == 1 && P.ethernetHold == 600 && P.ethernetSilence == 3)
// Those that did not answer.
let e1 = P.EthernetDial(address: place.address, port: 1, interface: "en0"), e2 = P.EthernetDial(address: place.address, port: 2, interface: "en0")
var misses = P.EthernetMisses()
check("misses: none held at first", !misses.held(e1, now: 0) && misses.each.isEmpty)
misses.missed(e1, at: 100)
check("misses: held for ten minutes, and no longer; another place is not", misses.held(e1, now: 100) && misses.held(e1, now: 699.9) && !misses.held(e1, now: 700) && !misses.held(e2, now: 100))
misses.missed(e1, at: 110); misses.missed(e1, at: 130)
check("misses: counted in a row, from the last dial's start", misses.each[e1] == P.EthernetMisses.Miss(count: 3, at: 130) && misses.held(e1, now: 729))
misses.answered(e1)
check("misses: one that answers is forgotten", misses.each[e1] == nil && !misses.held(e1, now: 131))
for i in 0..<20 { misses.missed(P.EthernetDial(address: [10, 0, 0, UInt8(i)], port: 9, interface: "en0"), at: Double(i)) }
check("misses: 16 at most, the oldest gone", misses.each.count == 16 && misses.each[P.EthernetDial(address: [10, 0, 0, 3], port: 9, interface: "en0")] == nil
      && misses.each[P.EthernetDial(address: [10, 0, 0, 4], port: 9, interface: "en0")] != nil)
// Which of its two addresses.
let e3 = P.EthernetDial(address: place.address, link: linkBytes, port: 3, interface: "en0")
var tries = P.EthernetMisses(), dialled: [String] = []
func now(_ d: P.EthernetDial) -> String { tries.address(d) == linkBytes ? "link" : "network" }
check("address: one that says no link-local one is always dialled at its network's", now(e1) == "network")
for i in 0..<5 { dialled.append(now(e3)); tries.missed(e3, at: Double(i)) }
eq(dialled, ["link", "network", "link", "network", "link"], "address: link-local first, the network's at every second try")
check("address: … the sixth, the network's, answers: from then on that one first", { () -> Bool in tries.answered(e3); return now(e3) == "network" && tries.each[e3] == nil }())
tries.missed(e3, at: 9)
check("address: … and link-local again once it does not", now(e3) == "link")
tries.answered(e3)
check("address: … which answers: first again", now(e3) == "link")
tries.missed(e1, at: 9); tries.answered(e1)
check("address: a place without one is never marked", tries.plain.isEmpty && now(e1) == "network")
for i in 0..<40 { let d = P.EthernetDial(address: [10, 0, 1, UInt8(i)], link: linkBytes, port: 9, interface: "en0"); tries.missed(d, at: 1); tries.answered(d) }
check("address: 17 places marked at most", (1...17).contains(tries.plain.count))
// Since when a row says it.
typealias ES = P.EthernetSightings
var es = P.ethernetSightings(ES(), rows: [("Studio", e1), ("Mini", nil)], now: 5)
check("sightings: said from 5; a Mac that says none has none", es.dial == ["Studio": e1] && es.since == ["Studio": 5])
es = P.ethernetSightings(es, rows: [("Studio", e1)], now: 8)
check("sightings: the record made again with the same place: still since 5", es.since == ["Studio": 5])
es = P.ethernetSightings(es, rows: [("Studio", e2)], now: 9)
check("sightings: another port, address or interface: another sighting", es.since == ["Studio": 9] && es.dial == ["Studio": e2])
es = P.ethernetSightings(es, rows: [("Studio", nil)], now: 10); es = P.ethernetSightings(es, rows: [("Studio", e2)], now: 11)
check("sightings: gone and back: since it came back", es.since == ["Studio": 11])
check("sightings: a name's first row counts", P.ethernetSightings(ES(), rows: [("A", e1), ("A", e2)], now: 1).dial == ["A": e1])
// What a session runs on.
check("pathRoute: over Wi-Fi to the Mac's Ethernet, once its row said one", P.pathRoute(.wifi, onEthernet: true, offered: true) == .ethernet)
check("pathRoute: a Mac on Ethernet alone says none: its sessions stay on Wi-Fi's rule", P.pathRoute(.wifi, onEthernet: true, offered: false) == .wifi)
check("pathRoute: on the Mac's Wi-Fi", P.pathRoute(.wifi, onEthernet: false, offered: true) == .wifi)
check("pathRoute: the cable, an adapter, Direct and an unknown path are what they were", [P.Method.wired, .direct].allSatisfy { P.pathRoute($0, onEthernet: true, offered: true) == $0 }
      && P.pathRoute(nil, onEthernet: true, offered: true) == nil)

// MARK: Following it (pathPlan)

typealias PI = P.PathInput
func pin(_ route: P.Method?, now: Double = 100, dead: Bool = false, reported: Bool = false, pong: Double? = nil, wired: String? = nil, since: Double? = nil, wifi: String? = "en0",
         up: Double? = nil, down: Double? = nil, refused: Double? = nil, failures: Int = 0, eth: String? = "en0", ethSince: Double? = 0, ethRefused: Double? = nil,
         ethFailures: Int = 0, miss: Double? = nil, began: Double? = 0) -> PI {
    PI(now: now, route: route, dead: dead, pathReported: reported, lastPong: pong ?? now, wired: wired, wiredSince: since, wifi: wifi, lastUp: up, lastDown: down,
       refusedCable: refused, upFailures: failures, ethernet: eth, ethernetSince: eth == nil ? nil : ethSince, refusedEthernet: ethRefused, ethernetFailures: ethFailures,
       lastEthernetMiss: miss, sessionSince: began)
}
func plan(_ i: PI) -> P.PathPlan { P.pathPlan(i) }
eq(plan(pin(.wifi)), .moveTo(.ethernet, interface: "en0"), "up: on the Mac's Wi-Fi, its Ethernet said long since: moves")
eq(plan(pin(.wifi, now: 11, ethSince: 10)), .stay(.ethernetSettling, recheckAt: 12), "up: said for 1 s: waits for its 2 s")
eq(plan(pin(.wifi, now: 12, ethSince: 10)), .moveTo(.ethernet, interface: "en0"), "up: … moves at exactly 2 s")
eq(plan(pin(.wifi, now: 51, began: 50)), .stay(.ethernetSettling, recheckAt: 52), "up: a session 1 s old waits as long (the Mac's word on where it came in is on its way)")
eq(plan(pin(.wifi, now: 41, down: 40)), .stay(.ethernetSettling, recheckAt: 42), "up: a move down starts the 2 s again")
eq(plan(pin(.wifi, now: 43, up: 40)), .stay(.ethernetTooSoon, recheckAt: 45), "up: 5 s after the last move up")
eq(plan(pin(.wifi, now: 45, up: 40)), .moveTo(.ethernet, interface: "en0"), "up: … and not later")
for (n, wait) in [(1, 10.0), (2, 20), (3, 40), (4, 60), (9, 60)] {
    check("up: \(n) dials of it that did not answer: the next \(Int(wait)) s after the last", plan(pin(.wifi, now: 50 + wait - 0.01, ethFailures: n, miss: 50)) == .stay(.ethernetFailing, recheckAt: 50 + wait)
          && plan(pin(.wifi, now: 50 + wait, ethFailures: n, miss: 50)) == .moveTo(.ethernet, interface: "en0"))
}
eq(plan(pin(.wifi, ethSince: 7, ethRefused: 7)), .stay(.ethernetRefused, recheckAt: nil), "up: a place that reached another Mac is not tried again while it is said")
eq(plan(pin(.wifi, ethSince: 8, ethRefused: 7)), .moveTo(.ethernet, interface: "en0"), "up: … said afresh, it is")
eq(plan(pin(.wifi, reported: true)), .stay(.lost, recheckAt: nil), "up: not while this device's own Wi-Fi is gone")
eq(plan(pin(.wifi, dead: true)), .stay(.lost, recheckAt: nil), "up: not for a connection that ended: the reconnect dials the row")
eq(plan(pin(.wifi, eth: nil)), .stay(.wifi, recheckAt: nil), "up: a Mac that says none: stays on Wi-Fi, as before")
// The cable first.
eq(plan(pin(.wifi, wired: "anpi0", since: 0)), .moveTo(.wired, interface: "anpi0"), "the USB cable before the Mac's Ethernet")
eq(plan(pin(.wifi, wired: "anpi0", since: 99)), .stay(.cableSettling, recheckAt: 101), "a cable that just came is waited for, not the Ethernet first")
eq(plan(pin(.ethernet, wired: "anpi0", since: 0)), .moveTo(.wired, interface: "anpi0"), "from the Mac's Ethernet up to the cable")
eq(plan(pin(.wifi, wired: "anpi0", since: 0, up: 95, failures: 2)), .moveTo(.ethernet, interface: "en0"), "a cable that does not carry the Mac leaves the Ethernet its turn")
eq(plan(pin(.wifi, now: 98, wired: "anpi0", since: 0, up: 95, failures: 2)), .stay(.cableFailing, recheckAt: 100), "… at the sooner of the two")
eq(plan(pin(.wifi, wired: "anpi0", since: 3, refused: 3)), .moveTo(.ethernet, interface: "en0"), "… and so does one that reaches another Mac")
eq(plan(pin(.wifi, wired: "anpi0", since: 3, refused: 3, eth: nil)), .stay(.cableRefused, recheckAt: nil), "… with no Ethernet: as before")
eq(plan(pin(.wifi, wired: "anpi0", since: 3, refused: 3, ethSince: 5, ethRefused: 5)), .stay(.cableRefused, recheckAt: nil), "… both refused: stays")
eq(plan(pin(.ethernet, wired: "anpi0", since: 3, refused: 3)), .stay(.cableRefused, recheckAt: 103), "on the Ethernet beside a refused cable: stays, its silence still watched")
eq(plan(pin(.ethernet, wired: "anpi0", since: 99)), .stay(.cableSettling, recheckAt: 101), "… beside a cable that just came: looks again when that has settled")
eq(plan(pin(.ethernet, pong: 98.5, wired: "anpi0", since: 0, up: 95, failures: 3)), .stay(.cableFailing, recheckAt: 101.5), "… beside one that fails: at the sooner of the two")
eq(plan(pin(.ethernet, pong: 90, wired: "anpi0", since: 3, refused: 3)), .moveTo(.wifi, interface: "en0"), "… and still leaves an Ethernet that is gone")
eq(plan(pin(.wired, wired: "anpi0", since: 0)), .stay(.cable, recheckAt: nil), "never off a cable that works, for the Ethernet either")
// Down from the cable.
eq(plan(pin(.wired, reported: true)), .moveTo(.ethernet, interface: "en0"), "the cable pulled: to the Mac's Ethernet, not to its Wi-Fi")
eq(plan(pin(.wired, dead: true, eth: "en0")), .reconnectNow(.ethernet, interface: "en0"), "the cable pulled with the connection: the same, at once")
eq(plan(pin(.wired, reported: true, ethFailures: 1, miss: 50)), .moveTo(.wifi, interface: "en0"), "… to Wi-Fi when its Ethernet did not answer")
eq(plan(pin(.wired, reported: true, ethSince: 4, ethRefused: 4)), .moveTo(.wifi, interface: "en0"), "… or reached another Mac")
eq(plan(pin(.wired, reported: true, eth: nil)), .moveTo(.wifi, interface: "en0"), "… or is not said, as before")
eq(plan(pin(.wired, reported: true, down: 97)), .stay(.downTooSoon, recheckAt: 102), "… at most one move down in 5 s")
// On it, and off it.
eq(plan(pin(.ethernet, pong: 99.75)), .stay(.ethernet, recheckAt: 102.75), "on the Mac's Ethernet: stays, and looks again 3 s after the last pong")
eq(plan(pin(.ethernet, pong: 97.25)), .stay(.ethernet, recheckAt: 100.25), "silent for under 3 s while it is said: stays")
eq(plan(pin(.ethernet, pong: 97)), .moveTo(.wifi, interface: "en0"), "silent for 3 s: to the Mac's Wi-Fi")
eq(plan(pin(.ethernet, pong: 99.5, eth: nil)), .stay(.ethernetUnlisted, recheckAt: 100.5), "no longer said, its pongs still coming: stays (the Mac's Wi-Fi went, or a word was lost)")
eq(plan(pin(.ethernet, pong: 99, eth: nil)), .moveTo(.wifi, interface: "en0"), "no longer said and silent for 1 s: to the Mac's Wi-Fi")
eq(plan(pin(.ethernet, pong: 90, down: 96)), .stay(.downTooSoon, recheckAt: 101), "at most one move down in 5 s")
eq(plan(pin(.ethernet, reported: true, pong: 90)), .stay(.lost, recheckAt: nil), "this device's own Wi-Fi gone: no address of the Mac's helps")
eq(plan(pin(.ethernet, pong: 90, wifi: nil)), .stay(.lost, recheckAt: nil), "the Mac seen on no Wi-Fi: stays; the reconnect takes over")
eq(plan(pin(.ethernet, dead: true, eth: nil)), .reconnectNow(.wifi, interface: "en0"), "ended, and no longer said: on over the Mac's Wi-Fi at once")
eq(plan(pin(.ethernet, dead: true)), .stay(.lost, recheckAt: nil), "ended while it is said: the Mac closed it: the ordinary end, as over Wi-Fi")
eq(plan(pin(.ethernet, dead: true, reported: true, eth: nil)), .stay(.lost, recheckAt: nil), "ended with this device's own Wi-Fi: the ordinary end")
check("a remote session, a Direct one and one whose path says nothing are never moved, whatever the Ethernet says", { () -> Bool in
    var r = pin(.wifi); r.remote = true
    return plan(r) == .stay(.remote, recheckAt: nil) && plan(pin(.direct)) == .stay(.direct, recheckAt: nil) && plan(pin(nil)) == .stay(.routeUnknown, recheckAt: nil)
}())
check("each reason has words of its own", Set([P.Keep.ethernet, .ethernetUnlisted, .ethernetSettling, .ethernetTooSoon, .ethernetFailing, .ethernetRefused, .wifi, .cable, .lost].map(\.text)).count == 9)

// MARK: A Mac that says nothing is what it was

// The plan as it was before the Mac's Ethernet (test-build-071 at 2eb97483), word for word but for its names.
func oldGone(_ i: PI) -> Bool {
    if i.dead || i.pathReported { return true }
    guard i.route == .wired, i.wired == nil else { return false }
    return i.pathHinted || i.now - i.lastPong >= P.pongSilence
}
func oldPlan(_ i: PI) -> P.PathPlan {
    if i.remote { return .stay(.remote, recheckAt: nil) }
    guard let route = i.route else { return .stay(.routeUnknown, recheckAt: nil) }
    if route == .direct { return .stay(.direct, recheckAt: nil) }
    if !i.dead, route != .wired, let wired = i.wired, let since = i.wiredSince {
        if since == i.refusedCable { return .stay(.cableRefused, recheckAt: nil) }
        let settled = max(since, i.lastDown ?? since) + P.cableSettle
        let due = max(settled, (i.lastUp ?? -.infinity) + P.upWait(failures: i.upFailures))
        if i.now >= due { return .moveTo(.wired, interface: wired) }
        return .stay(due > settled ? (i.upFailures > 0 ? .cableFailing : .upTooSoon) : .cableSettling, recheckAt: due)
    }
    let gone = oldGone(i)
    if route == .wifi { return .stay(gone ? .lost : .wifi, recheckAt: nil) }
    guard gone else {
        if i.wired == nil { return .stay(.cableUnlisted, recheckAt: i.lastPong + P.pongSilence) }
        return .stay(.cable, recheckAt: nil)
    }
    if i.dead, !i.pathReported, let wired = i.wired { return .reconnectNow(.wired, interface: wired) }
    guard let wifi = i.wifi else { return .stay(.noWifi, recheckAt: nil) }
    if i.dead { return .reconnectNow(.wifi, interface: wifi) }
    if let last = i.lastDown, i.now < last + P.pathHysteresis { return .stay(.downTooSoon, recheckAt: last + P.pathHysteresis) }
    return .moveTo(.wifi, interface: wifi)
}
var older = 0, differs: PI?
for route in [nil, P.Method.wired, .wifi, .direct] { for flags in 0..<16 { for pong in [100.0, 99.2, 99.0, 93.0] { for (w, s) in [(nil, nil), ("anpi0", 0.0), ("anpi0", 99.0)] as [(String?, Double?)] {
    for wifi in [nil, "en0"] as [String?] { for up in [nil, 40.0, 96.0] as [Double?] { for down in [nil, 96.0, 99.5] as [Double?] { for refused in [nil, 0.0] as [Double?] { for f in [0, 3] {
        var i = PI(now: 100, route: route, dead: flags & 1 != 0, pathReported: flags & 2 != 0, pathHinted: flags & 4 != 0, lastPong: pong, wired: w, wiredSince: s, wifi: wifi,
                   lastUp: up, lastDown: down, refusedCable: refused, upFailures: f, remote: flags & 8 != 0)
        // An older Mac says none; a session's start and a miss of long ago change nothing then.
        i.sessionSince = 99; i.ethernetFailures = 1; i.lastEthernetMiss = 98
        older += 1
        if P.pathPlan(i) != oldPlan(i) || P.pathGone(i) != oldGone(i) { differs = differs ?? i }
    }}}}}
}}}}
check("a Mac that says no Ethernet, \(older) moments: the plan as it was, one for one\(differs.map { ": not \($0)" } ?? "")", differs == nil)

// MARK: Models

// StreamClient's glue in small, against a Mac whose links come and go: the record follows them after a lag (or a lost word),
// pongs come every 0.25 s over a path that carries, a dial of a path that carries is a session 0.1 s later, one that does not
// gives way after its wait, and 6 s of silence end the session.
/// `crosses`: the network's Wi-Fi reaches its cables; `v6`: over IPv6 too.
struct Links: Equatable { var wifi = true, ethernet = false, usb = false, crosses = true, air = true, v6 = true }
final class Sim {
    var truth: Links, now = 0.0, rng: Seeded
    /// The browser's view, and when a change of the truth reaches it.
    var saidEthernet = false, usbSince: Double?, wordAt: Double?, lag: ClosedRange<Double> = 0.6...1.6
    var es = P.EthernetSightings(), misses = P.EthernetMisses(), lastE = false
    let place = P.EthernetDial(address: [192, 168, 1, 148], link: linkBytes, port: 52114, interface: "en0")
    // The session.
    var path: P.Method = .wifi, connected = false, since = 0.0, dialled = false, offered = false
    var lastPong = 0.0, lastUp: Double?, lastDown: Double?, cableFails = (listing: -1.0, count: 0)
    enum Kind { case cable, ethernet, down }
    var move: (kind: Kind, target: P.Method?, start: Double, wait: Double, carrying: Double)?
    var redialAt: Double? = 0
    // What happened.
    var log: [(t: Double, what: String)] = [], lost = 0, longestSilence = 0.0, tries = 0
    init(_ t: Links, seed: UInt64) { truth = t; rng = Seeded(s: seed); saidEthernet = t.ethernet && t.wifi; lastE = saidEthernet; if t.usb { usbSince = 0 } }

    func carries(_ p: P.Method) -> Bool {
        switch p {
        case .wired: return truth.usb
        case .ethernet: return truth.ethernet && truth.crosses && truth.air
        case .wifi: return truth.wifi && truth.air
        case .direct: return false
        }
    }
    /// A dial of the Mac's Ethernet at the address its turn is.
    func answers() -> Bool { carries(.ethernet) && (truth.v6 || misses.address(place) != linkBytes) }
    /// The row as listed: whichever of the Mac's addresses answers, either when both do.
    func listed() -> P.Method? {
        let up = [P.Method.ethernet, .wifi].filter(carries)
        return up.randomElement(using: &rng)
    }
    func change(_ f: (inout Links) -> Void, lostWord: Bool = false) {
        f(&truth)
        if truth.usb { usbSince = usbSince ?? now } else { usbSince = nil }
        let e = truth.ethernet && truth.wifi
        if e != lastE { lastE = e; wordAt = now + (lostWord ? Double.random(in: 8...20, using: &rng) : Double.random(in: lag, using: &rng)) }
    }
    func came(_ p: P.Method, ethernet: Bool) {
        path = p; since = now; lastPong = now; dialled = ethernet; connected = true
        if ethernet { misses.answered(place) }
        log.append((now, "on \(p.word)"))
    }
    var onEthernet: Bool { now - since > 0.05 ? path == .ethernet : dialled }
    func input() -> PI {
        let miss = misses.each[place]
        if saidEthernet { offered = true }
        let listing = usbSince
        return PI(now: now, route: P.pathRoute(path == .wired ? .wired : .wifi, onEthernet: onEthernet, offered: offered), pathReported: path == .wired && !truth.usb,
                  lastPong: lastPong, wired: usbSince == nil ? nil : "anpi0", wiredSince: usbSince, wifi: truth.wifi || truth.ethernet ? "en0" : nil, lastUp: lastUp, lastDown: lastDown,
                  upFailures: listing == cableFails.listing ? cableFails.count : 0, ethernet: es.dial["Mac"]?.interface, ethernetSince: es.since["Mac"],
                  ethernetFailures: miss?.count ?? 0, lastEthernetMiss: miss?.at, sessionSince: since)
    }
    func step() {
        now += 0.05
        if let at = wordAt, now >= at { saidEthernet = truth.ethernet && truth.wifi; wordAt = nil }
        es = P.ethernetSightings(es, rows: [("Mac", saidEthernet ? place : nil)], now: now)
        guard connected else { connect(); return }
        if Int((now / 0.05).rounded()) % 5 == 0, carries(path) { lastPong = now }
        longestSilence = max(longestSilence, now - lastPong)
        if now - lastPong >= 6 { lost += 1; connected = false; move = nil; redialAt = now; log.append((now, "lost")); return }
        if var m = move {
            // Its path came back while it left: called off.
            if m.kind == .down, !P.pathGone(input()) { move = nil; log.append((now, "stayed")); return }
            let target = m.target ?? listed()
            if let target, m.target == .ethernet ? answers() : carries(target) {
                m.carrying += 0.05; move = m
                if m.carrying >= 0.1 { move = nil; came(target, ethernet: m.kind == .ethernet || m.target == .ethernet) }
            } else {
                m.carrying = 0; move = m
                guard now - m.start >= m.wait else { return }
                if m.target == .ethernet { misses.missed(place, at: m.start) }
                if m.kind == .down, m.target != nil { move = (.down, nil, now, 5, 0); return }     // the row as listed
                if m.kind == .cable { cableFails = (usbSince ?? -1, cableFails.listing == usbSince ? cableFails.count + 1 : 1) }
                move = nil
            }
            return
        }
        switch P.pathPlan(input()) {
        case .stay: break
        case .moveTo(.wired, _): lastUp = now; tries += 1; move = (.cable, .wired, now, P.wiredWait, 0)
        case .moveTo(.ethernet, _) where path != .wired: lastUp = now; tries += 1; move = (.ethernet, .ethernet, now, P.ethernetWait, 0)
        case .moveTo(.ethernet, _): lastDown = now; move = (.down, .ethernet, now, P.ethernetWait, 0)
        case .moveTo: lastDown = now; move = (.down, .wifi, now, P.wiredWait, 0)
        case .reconnectNow: failures += 1; print("FAIL the model never has a dead connection")
        }
    }
    func connect() {
        guard let at = redialAt, now >= at else { return }
        lastUp = nil; lastDown = nil; offered = false
        switch P.firstDial(wired: usbSince != nil, usb: true, ethernet: es.dial["Mac"] != nil && !misses.held(place, now: now)) {
        case .usb where carries(.wired): came(.wired, ethernet: false); return
        case .ethernet:
            if answers() { came(.ethernet, ethernet: true); return }
            misses.missed(place, at: now); now += P.ethernetWait
        default: break
        }
        if let p = listed() { came(p, ethernet: false) } else { redialAt = now + 1 }
    }
    func run(_ seconds: Double) { let end = now + seconds; while now < end - 0.001 { step() } }
    /// Where a session should be: USB, the Mac's Ethernet where this device reaches it, its Wi-Fi.
    var best: P.Method? { [P.Method.wired, .ethernet, .wifi].first(where: carries) }
    func said(after t: Double) -> [String] { log.filter { $0.t > t }.map(\.what) }
}

// Docking while a device streams over the Mac's Wi-Fi.
var s = Sim(Links(), seed: 1); s.run(10); s.change { $0.ethernet = true }; s.run(10)
check("model: the Mac docked while a device streams: moves once, within 4 s, with no silence: \(s.log.map { String(format: "%.1f %@", $0.t, $0.what) })",
      s.said(after: 10) == ["on Ethernet"] && s.log.last!.t < 14 && s.longestSilence < 0.4 && s.lost == 0)
// Already docked: the first dial is the Ethernet's.
s = Sim(Links(ethernet: true), seed: 2); s.run(30)
check("model: a docked Mac: the first dial goes to its Ethernet, and stays there", s.log.map(\.what) == ["on Ethernet"] && s.tries == 0)
// Undocked, the word in time.
s = Sim(Links(ethernet: true), seed: 3); s.run(10); s.change { $0.ethernet = false }; s.run(10)
check(String(format: "model: undocked: on the Mac's Wi-Fi after %.1f s of silence, the session going on", s.longestSilence), s.said(after: 10) == ["on Wi\u{2011}Fi"] && s.longestSilence < 2.2 && s.lost == 0)
// Undocked, the word lost.
s = Sim(Links(ethernet: true), seed: 4); s.run(10); s.change({ $0.ethernet = false }, lostWord: true); s.run(30)
check(String(format: "model: … the Mac's word lost: after %.1f s, and still no end", s.longestSilence), s.said(after: 10) == ["on Wi\u{2011}Fi"] && s.longestSilence > 2.9 && s.longestSilence < 3.4 && s.lost == 0)
// This device's Wi-Fi silent for 3.5 s: the move is called off as the pongs come back.
s = Sim(Links(ethernet: true), seed: 5); s.run(10); s.change { $0.air = false }; s.run(3.5); s.change { $0.air = true }; s.run(20)
check("model: this device's Wi-Fi silent for 3.5 s: on the Mac's Ethernet again, one round trip at most: \(s.said(after: 10))", s.path == .ethernet && s.lost == 0 && s.said(after: 10).count <= 2)
// The USB cable in and out beside it.
s = Sim(Links(ethernet: true), seed: 6); s.run(10); s.change { $0.usb = true }; s.run(10)
check("model: the USB cable plugged in: up to it", s.path == .wired)
s.change { $0.usb = false }; s.run(5)
check("model: … and pulled: to the Mac's Ethernet at once, never by its Wi-Fi: \(s.said(after: 20))", s.said(after: 20) == ["on Ethernet"] && s.longestSilence < 0.6)
// A network whose Wi-Fi does not reach its cables.
s = Sim(Links(ethernet: true, crosses: false), seed: 7); s.run(200)
check("model: a network whose Wi-Fi cannot reach the Mac's Ethernet: on its Wi-Fi throughout, \(s.tries) more tries in 200 s", s.log.map(\.what) == ["on Wi\u{2011}Fi"] && (2...6).contains(s.tries) && s.lost == 0)
let firstAt = s.log[0].t
s.connected = false; s.redialAt = s.now; let again = s.now; s.run(1)
check(String(format: "model: … its first connect took %.2f s, the next one %.2f", firstAt, s.log.last!.t - again), firstAt < 1.2 && s.log.last!.t - again < 0.2)
// A network that carries no IPv6 from its Wi-Fi to its cables: the second try goes to the network's address, and stays there.
// (A life whose first connect, as listed, came in on the Mac's Wi-Fi.)
s = (10..<60).lazy.map { seed -> Sim in let one = Sim(Links(ethernet: true, v6: false), seed: UInt64(seed)); one.run(30); return one }.first { $0.log[0].what == "on Wi\u{2011}Fi" }!
check("model: a network without IPv6 to its cables: on the Mac's Ethernet at the second try: \(s.log.map { String(format: "%.1f %@", $0.t, $0.what) })",
      s.log.map(\.what) == ["on Wi\u{2011}Fi", "on Ethernet"] && s.log.last!.t < 13 && s.tries == 1)
s.connected = false; s.redialAt = s.now; let straight = s.now; s.run(1)
check(String(format: "model: … and the next connect goes there at once (%.2f s)", s.log.last!.t - straight), s.path == .ethernet && s.log.last!.t - straight < 0.2)
// The Mac's Wi-Fi turned off while the session is on its Ethernet.
s = Sim(Links(ethernet: true), seed: 8); s.run(10); s.change { $0.wifi = false }; s.run(30)
check("model: the Mac's Wi-Fi off: the session on its Ethernet never notices", s.log.map(\.what) == ["on Ethernet"] && s.lost == 0)
// A loose Ethernet cable: in and out every 4 s.
s = Sim(Links(ethernet: true), seed: 9); s.run(5)
for k in 0..<30 { s.change { $0.ethernet = k % 2 == 1 }; s.run(4) }
check("model: a loose Ethernet cable for two minutes: the session never ends, \(s.log.count) hand-overs", s.lost == 0 && s.log.count <= 31)

// 160 random lives: links changing at random for two minutes, then still for 95 s.
var strays: [String] = [], ends = 0, worst = 0.0, handovers = 0
for seed in 0..<160 {
    var r = Seeded(s: UInt64(seed) &* 7919 &+ 13)
    let sim = Sim(Links(wifi: true, ethernet: .random(using: &r), usb: Int.random(in: 0..<4, using: &r) == 0, crosses: Int.random(in: 0..<5, using: &r) > 0, v6: Int.random(in: 0..<4, using: &r) > 0), seed: UInt64(seed))
    while sim.now < 120 {
        sim.run(Double.random(in: 0.5...12, using: &r))
        switch Int.random(in: 0..<8, using: &r) {
        case 0, 1, 2: sim.change({ $0.ethernet.toggle() }, lostWord: Int.random(in: 0..<4, using: &r) == 0)
        case 3: sim.change { $0.usb.toggle() }
        case 4: sim.change { $0.air = false }; sim.run(Double.random(in: 0.2...4, using: &r)); sim.change { $0.air = true }
        // The Mac's own Wi-Fi off and on, while the session is on its Ethernet (off under a session on it ends that, as ever).
        case 5: if sim.truth.ethernet, sim.truth.crosses, sim.path == .ethernet || !sim.truth.wifi { sim.change { $0.wifi.toggle() } }
        default: break
        }
        if !sim.truth.wifi, !(sim.truth.ethernet && sim.truth.crosses) { sim.change { $0.wifi = true } }     // some way always
    }
    sim.change { $0.air = true }
    sim.run(75)
    let settled = sim.log.count, tries = sim.tries
    sim.run(20)
    ends += sim.lost; worst = max(worst, sim.longestSilence); handovers += sim.log.count
    if sim.path != sim.best || sim.log.count != settled { strays.append("seed \(seed): on \(sim.path.word), best \(sim.best?.word ?? "none"), \(sim.log.count - settled) late moves, \(sim.truth)") }
    if sim.truth.crosses, sim.tries != tries { strays.append("seed \(seed): \(sim.tries - tries) late tries") }
}
check("model: 160 random lives of a Mac's links end on the best way, and rest there (\(handovers) hand-overs)\(strays.isEmpty ? "" : ": " + strays.prefix(3).joined(separator: "; "))", strays.isEmpty)
check(String(format: "model: … and no session ended while a way was there (%d ended; the longest silence %.1f s)", ends, worst), ends == 0)

// Both ends' words for where a session came in are one another's.
check("Stats for Nerds reads the Mac's own words", StatsForNerds.MacSide(cameInOn: HostSettingsState.CameIn.ethernet) == .ethernet
      && StatsForNerds.MacSide(cameInOn: HostSettingsState.CameIn.wifi) == .wifi && StatsForNerds.MacSide(cameInOn: HostSettingsState.CameIn.cable) == nil
      && StatsForNerds.MacSide(cameInOn: HostSettingsState.CameIn.direct) == nil)

print("\(passes) ok, \(failures) FAIL")
exit(failures == 0 ? 0 : 1)
