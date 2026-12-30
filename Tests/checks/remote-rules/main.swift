// H3 (step 5): DiscoveryPolicy's remote rules, RemoteDialPolicy and SavedMacs, pure, compiled with
// StreamProtocol's sources as one module (build.sh strips `import StreamProtocol`).
import Foundation
#if canImport(Darwin)
import Darwin
#endif
// Line by line, so a check that crashes (a mutant can make one) keeps the FAIL lines printed before it.
setvbuf(stdout, nil, _IOLBF, 0)
var fails = 0, passes = 0
func check(_ name: String, _ ok: Bool) { if ok { passes += 1; print("ok   \(name)") } else { fails += 1; print("FAIL \(name)") } }
typealias P = DiscoveryPolicy
typealias R = RemoteDialPolicy

// MARK: Remote rows
let saved: [(macID: String, name: String)] = [("A", "Mac mini"), ("B", "Studio")]
check("remote rows: none before the network's 3 s", P.remoteRows(saved: saved, listedIDs: [], now: 2.99, searchingSince: 0, localNetworkDenied: false).isEmpty)
check("remote rows: both at 3 s", P.remoteRows(saved: saved, listedIDs: [], now: 3.0, searchingSince: 0, localNetworkDenied: false).map(\.macID) == ["A", "B"])
check("remote rows: a listed Mac has no Remote row", P.remoteRows(saved: saved, listedIDs: ["A"], now: 10, searchingSince: 0, localNetworkDenied: false).map(\.macID) == ["B"])
check("remote rows: at once with Local Network denied", P.remoteRows(saved: saved, listedIDs: [], now: 0.1, searchingSince: 0, localNetworkDenied: true).count == 2)
check("remote rows: the 3 s count from the last search start", P.remoteRows(saved: saved, listedIDs: [], now: 12, searchingSince: 10, localNetworkDenied: false).isEmpty)

// MARK: Automatic remote dial timing
func due(_ now: Double, listed: Bool = false, lost: Double = 100, left: Double? = nil, direct: Bool = false, changed: Bool = false) -> (Bool, Double?) {
    let d = P.remoteDialDue(listed: listed, lostAt: lost, networkLeftAt: left, rememberedDirect: direct, pathChangedSinceLoss: changed, now: now)
    return (d.dial, d.recheckAt)
}
check("dial due: not at 2.99 s after the loss, recheck at 3 s", due(102.99) == (false, 103))
check("dial due: at 3 s", due(103).0)
check("dial due: never while a row lists the Mac", !due(103, listed: true).0 && due(103, listed: true).1 == nil)
check("dial due: a remembered Direct Mac waits 6 s", due(105.9, direct: true) == (false, 106) && due(106, direct: true).0)
check("dial due: the network listed it 1 s before the loss: not until 10 s after that", due(103, left: 99) == (false, 109) && due(109, left: 99).0)
check("dial due: the path changed since the loss: the grace is skipped", due(103, left: 99, changed: true).0)
// Back in Sill away from home, the session ended out of sight (StreamClient.resumeHeldReconnect; held-reconnect's rules hold the
// source to it): the kept row goes 3 s after the return. Compared with the network the session ended on, the dial goes then; with
// the return's own (0.8.0's, whenever iOS told of the new network first), 13 s after it.
check("dial due: back away from home: as the kept row goes, not ten seconds later",
      due(103, left: 103, changed: true).0 && due(103, left: 103, changed: false) == (false, 113))
check("dial due: a network sighting long ago changes nothing", due(103, left: 50).0)
check("dial due: stops 120 s after the loss", !due(219.9 + 0.2).0 && due(220.1).1 == nil && due(219.9).0)
check("retry delays 2, 4, 8, then 10 s", (1...6).map { P.remoteRetryDelay(afterFailures: $0) } == [2, 4, 8, 10, 10, 10])

// A saved Mac's sightings by Mac ID, as StreamClient.recomputeMacs keeps them (savedSightings) and
// reconnectIfListed passes them (review fix, 2026-09-25): the Mac listed at the connect and at one
// more browser change, then no change for an hour; its row goes at 3600, another Mac's comes, and
// the loss is seen at 3600.2. The grace counts from the moment the row went (the old input, the
// last look while it was listed, made the dial due 3 s after the loss).
var byID = P.NetworkSightings()
for t in [0.5, 5.1] { byID = P.sightings(byID, listed: ["A"], now: t) }
byID = P.sightings(byID, listed: ["B"], now: 3600)
check("sightings by Mac ID: the moment the row went, not the last look while it was listed",
      byID.leftAt == ["A": 3600] && byID.since == ["B": 3600])
check("dial due: a Mac listed since the connect whose row went at the loss waits until 10 s after it went",
      due(3603.2, lost: 3600.2, left: byID.leftAt["A"]) == (false, 3610) && due(3609.99, lost: 3600.2, left: byID.leftAt["A"]).0 == false
      && due(3610, lost: 3600.2, left: byID.leftAt["A"]).0)
byID = P.sightings(byID, listed: ["B"], now: 3605)
check("sightings by Mac ID: still gone 5 s later: the moment it went is kept", byID.leftAt["A"] == 3600)
byID = P.sightings(byID, listed: ["A", "B"], now: 3606)
check("sightings by Mac ID: back on the network: listed afresh, no dial", byID.leftAt["A"] == nil && byID.since["A"] == 3606
      && due(3606, listed: true, lost: 3600.2, left: byID.leftAt["A"]) == (false, nil))

// MARK: Dial order
func a(_ host: String, _ kind: String, _ via: String, port: Int? = nil) -> MacAddress { MacAddress(host: host, port: port, kind: kind, via: via) }
let mac = [a("192.168.1.20", "lan", "Wi-Fi"), a("mac-mini.tail1234.ts.net", "vpn", "Tailscale"), a("100.101.102.103", "vpn", "Tailscale"),
           a("fd7a:115c:a1e0::1234", "vpn", "Tailscale"), a("10.0.5.9", "lan", "Ethernet"), a("home.example.net", "internet", "Address name", port: 17455),
           a("203.0.113.9", "internet", "Router"), a("2001:db8::20", "internet", "IPv6"), a("100.101.102.103", "vpn", "Tailscale")]
let home: [(address: [UInt8], prefix: Int)] = [([192, 168, 1, 77], 24)]
let o1 = R.order(mac, remotePort: 7455, lastWorked: nil, localIPv4: home).map { "\($0.host):\($0.port)" }
check("order: VPN names, VPN v4, VPN v6, the shared LAN, internet names, internet IPs, other LANs; once each (\(o1))",
      o1 == ["mac-mini.tail1234.ts.net:7455", "100.101.102.103:7455", "fd7a:115c:a1e0::1234:7455", "192.168.1.20:7455",
             "home.example.net:17455", "203.0.113.9:7455", "2001:db8::20:7455", "10.0.5.9:7455"])
let away = R.order(mac, remotePort: 7455, lastWorked: nil, localIPv4: [([172, 20, 10, 2], 28)]).map(\.host)
check("order: away, the LAN addresses go last", Array(away.suffix(2)) == ["192.168.1.20", "10.0.5.9"])
check("order: the address that last worked first", R.order(mac, remotePort: 7455, lastWorked: "203.0.113.9|7455", localIPv4: home).first?.host == "203.0.113.9")
check("order: a stale lastWorked changes nothing", R.order(mac, remotePort: 7455, lastWorked: "1.2.3.4|7455", localIPv4: home).map { "\($0.host):\($0.port)" } == o1)
check("order: the Mac's port for addresses without one", R.order([a("100.64.0.1", "vpn", "Tailscale")], remotePort: 7460, lastWorked: nil, localIPv4: []).first?.port == 7460)
check("order: a test host's loopback address first (the simulator on the same Mac), whatever came before it",
      R.order([a("100.64.0.2", "vpn", "Tailscale"), a("127.0.0.1", "lan", "This Mac"), a("192.168.1.20", "lan", "Wi-Fi")], remotePort: 7455,
              lastWorked: nil, localIPv4: home).map(\.host) == ["127.0.0.1", "100.64.0.2", "192.168.1.20"])
check("order: a Tailscale-shaped address saved as internet is still a VPN address",
      R.order([a("203.0.113.9", "internet", "Router"), a("100.100.1.1", "internet", "")], remotePort: 7455, lastWorked: nil, localIPv4: []).first?.host == "100.100.1.1")

// MARK: Address shapes
check("Tailscale shapes", R.isVPNAddress("100.64.0.1") && R.isVPNAddress("100.127.255.254") && !R.isVPNAddress("100.128.0.1")
      && !R.isVPNAddress("100.63.255.255") && R.isVPNAddress("fd7a:115c:a1e0::9") && R.isVPNAddress("Mac.Tail1.TS.net") && !R.isVPNAddress("ts.net.example.com"))
check("kinds of addresses without one", R.kind(ofHost: "192.168.0.4") == "lan" && R.kind(ofHost: "10.1.2.3") == "lan" && R.kind(ofHost: "172.31.0.1") == "lan"
      && R.kind(ofHost: "172.32.0.1") == "internet" && R.kind(ofHost: "203.0.113.9") == "internet" && R.kind(ofHost: "127.0.0.1") == "lan"
      && R.kind(ofHost: "fd12::1") == "lan" && R.kind(ofHost: "2001:db8::1") == "internet" && R.kind(ofHost: "100.90.1.1") == "vpn"
      && R.kind(ofHost: "home.example.net") == "internet")
check("shared subnet", R.IPv4.sameNetwork([192, 168, 1, 20], [192, 168, 1, 77], prefix: 24) && !R.IPv4.sameNetwork([192, 168, 2, 20], [192, 168, 1, 77], prefix: 24)
      && R.IPv4.sameNetwork([10, 1, 200, 3], [10, 1, 7, 9], prefix: 16) && !R.IPv4.sameNetwork([10, 1, 2, 3], [10, 1, 2, 3], prefix: 0))

// MARK: Failures
let vpnC = R.Candidate(host: "100.101.102.103", port: 7455, kind: "vpn", via: "Tailscale")
let tsName = R.Candidate(host: "mac.tail1.ts.net", port: 7455, kind: "vpn", via: "Tailscale")
let lanC = R.Candidate(host: "192.168.1.20", port: 7455, kind: "lan", via: "Wi-Fi")
let netC = R.Candidate(host: "203.0.113.9", port: 7455, kind: "internet", via: "Router")
let nameC = R.Candidate(host: "home.example.net", port: 17455, kind: "internet", via: "Address name")
check("pin failed: wrong Mac", R.classify(.tls(-9808), candidate: vpnC, usedTunnel: true) == .wrongMac && R.classify(.tls(-9808), candidate: netC, usedTunnel: false) == .wrongMac)
check("pin failed on a LAN address: does not count", R.classify(.tls(-9808), candidate: lanC, usedTunnel: false) == nil)
check("the Mac refused our key: revoked", R.classify(.tlsAfterReady(-9825), candidate: vpnC, usedTunnel: true) == .revoked
      && R.classify(.tlsAfterReady(-9829), candidate: netC, usedTunnel: nil) == .revoked && R.classify(.goodbye("removed"), candidate: netC, usedTunnel: nil) == .revoked)
check("refused, and closed before TLS", R.classify(.posix(ECONNREFUSED), candidate: netC, usedTunnel: false) == .refused
      && R.classify(.posix(ECONNRESET), candidate: vpnC, usedTunnel: true) == .refused && R.classify(.tls(-9816), candidate: netC, usedTunnel: nil) == .refused)
check("goodbyes: remoteOff and busy", R.classify(.goodbye("remoteOff"), candidate: vpnC, usedTunnel: true) == .remoteOff && R.classify(.goodbye("busy"), candidate: vpnC, usedTunnel: true) == .busy)
check("names: not found; a .ts.net name that does not resolve is the VPN off",
      R.classify(.dns(-65554), candidate: nameC, usedTunnel: nil) == .nameNotFound && R.classify(.dns(-65538), candidate: tsName, usedTunnel: nil) == .vpnOff)
check("Local Network on a LAN address", R.classify(.dns(-65570), candidate: lanC, usedTunnel: false) == .localNetwork)
check("not Sill", R.classify(.tls(-9836), candidate: netC, usedTunnel: nil) == .notSill && R.classify(.notSill, candidate: netC, usedTunnel: nil) == .notSill
      && R.classify(.tls(-9810), candidate: vpnC, usedTunnel: true) == .notSill)
check("silence: didn't answer; on a VPN address with no tunnel in the path, the VPN is off here",
      R.classify(.timeout, candidate: netC, usedTunnel: false) == .noAnswer && R.classify(.posix(ETIMEDOUT), candidate: vpnC, usedTunnel: false) == .vpnOff
      && R.classify(.posix(ENETUNREACH), candidate: vpnC, usedTunnel: true) == .noAnswer && R.classify(.posix(EHOSTUNREACH), candidate: vpnC, usedTunnel: nil) == .noAnswer
      && R.classify(.noWindowList, candidate: netC, usedTunnel: nil) == .noAnswer)
check("priority", R.worst([.noAnswer, .wrongMac, .refused]) == .wrongMac && R.worst([.notSill, .refused]) == .refused
      && R.worst([.nameNotFound, .vpnOff]) == .vpnOff && R.worst([.noAnswer, .notSill]) == .notSill && R.worst([.revoked, .refused]) == .revoked
      && R.worst([.noAnswer]) == .noAnswer && R.worst([]) == nil && R.worst([.localNetwork, .noAnswer]) == .localNetwork)
check("the plan's order is kept", R.priority.firstIndex(of: .wrongMac)! < R.priority.firstIndex(of: .revoked)!
      && R.priority.firstIndex(of: .revoked)! < R.priority.firstIndex(of: .refused)! && R.priority.firstIndex(of: .refused)! < R.priority.firstIndex(of: .vpnOff)!
      && R.priority.firstIndex(of: .vpnOff)! < R.priority.firstIndex(of: .nameNotFound)! && R.priority.firstIndex(of: .nameNotFound)! < R.priority.firstIndex(of: .notSill)!
      && R.priority.firstIndex(of: .notSill)! < R.priority.firstIndex(of: .noAnswer)!)

// MARK: Saved Macs
func key(_ seed: UInt8) -> Data { Data(repeating: seed, count: 32) }
func savedMac(_ seed: UInt8, name: String = "Mac mini", paired: Double = 1000, last: Double? = nil) -> SavedMac {
    let fp = key(seed)
    return SavedMac(macID: MacID.make(fingerprint: fp), fingerprint: Base64URL.encode(fp), name: name, recognitionKey: Base64URL.encode(key(seed &+ 100)),
                    remotePort: 7455, addresses: [a("100.64.0.9", "vpn", "Tailscale")], typedAddresses: [a("home.example.net", "internet", "")],
                    infoIssuedAt: 50, bonjourName: nil, lastWorked: "100.64.0.9|7455", pairedAt: Date(timeIntervalSince1970: paired), method: "qr",
                    lastConnectedAt: last.map { Date(timeIntervalSince1970: $0) }, lastRoute: nil)
}
let m1 = savedMac(1)
check("encode/decode round trip", SavedMacs.decode(SavedMacs.encode([m1, savedMac(2)])) == [m1, savedMac(2)])
var forged = savedMac(3); forged.macID = m1.macID
check("a record whose Mac ID is not its key's is dropped", SavedMacs.decode(SavedMacs.encode([forged, m1])) == [m1])
check("garbage decodes to nothing", SavedMacs.decode("{") == [] && SavedMacs.decode(nil) == [] && SavedMacs.decode("[]") == [])
check("never saved: link-local, zones; loopback only when allowed",
      !SavedMacs.keepable("169.254.3.4", allowLoopback: true) && !SavedMacs.keepable("fe80::1", allowLoopback: true) && !SavedMacs.keepable("fe80::1%en0", allowLoopback: true)
      && !SavedMacs.keepable("127.0.0.1", allowLoopback: false) && SavedMacs.keepable("127.0.0.1", allowLoopback: true) && !SavedMacs.keepable("::1", allowLoopback: false)
      && SavedMacs.keepable("100.64.0.9", allowLoopback: false) && SavedMacs.keepable("fd7a:115c:a1e0::1", allowLoopback: false))
var list: [SavedMac] = []
for i in 0..<16 { list = SavedMacs.adding(savedMac(UInt8(10 + i), paired: Double(2000 + i), last: i == 0 ? 9000 : nil), to: list) }
list = SavedMacs.adding(savedMac(40, paired: 5000), to: list)
check("the cap: 16, the one used longest ago dropped (the oldest pairing, not the oldest-paired-but-used)",
      list.count == 16 && !list.contains { $0.macID == savedMac(11).macID } && list.contains { $0.macID == savedMac(10).macID })
var re = savedMac(12); re.name = "Renamed"
check("re-pairing replaces the record", SavedMacs.adding(re, to: list).filter { $0.macID == re.macID }.map(\.name) == ["Renamed"] && SavedMacs.adding(re, to: list).count == 16)
for host in ["fe8-mac.tail1.ts.net", "fe9-mac.local", "fearless.example.net", "february.example.net", "169.254.example.net", "127.example.net"] {
    check("a DNS name is not a link-local or loopback IP: \(host)", SavedMacs.keepable(host, allowLoopback: false))
}
for host in ["FE80::1", "fe90::1", "fea0::1", "febf::1", "::ffff:169.254.3.4", "0:0:0:0:0:0:0:1", "::ffff:127.0.0.1", "localhost."] {
    check("non-routable IP spellings stay out of saved addresses: \(host)", !SavedMacs.keepable(host, allowLoopback: false))
}
check("mapped and expanded loopback allowed for DEBUG",
      SavedMacs.keepable("::ffff:127.0.0.1", allowLoopback: true)
      && SavedMacs.keepable("0:0:0:0:0:0:0:1", allowLoopback: true))
check("IPv6 addresses outside the link-local /10 stay keepable",
      SavedMacs.keepable("fe7f::1", allowLoopback: false) && SavedMacs.keepable("fec0::1", allowLoopback: false))
check("a saved host must parse without a port",
      !SavedMacs.keepable("not an address", allowLoopback: true)
      && !SavedMacs.keepable("mac.example.net:7460", allowLoopback: true))
let info = MacInfo(macID: m1.macID, name: "Studio\u{202E}", issuedAt: 60, remoteAccess: true, remotePort: 7460, internet: false,
                   addresses: [a("mac.tail1.ts.net", "vpn", "Tailscale"), a("fe80::1", "lan", "Wi-Fi"), a("127.0.0.1", "lan", "This Mac"), a("192.168.1.5", "lan", "Wi-Fi")])
let r1 = SavedMacs.refreshed(m1, info: info, fingerprint: key(1), allowLoopback: false, now: 2_000)
check("refresh: name (clean), port and the Mac's addresses; typed and lastWorked kept; link-local and loopback dropped",
      r1?.name == "Studio" && r1?.remotePort == 7460 && r1?.addresses.map(\.host) == ["mac.tail1.ts.net", "192.168.1.5"]
      && r1?.typedAddresses == m1.typedAddresses && r1?.lastWorked == m1.lastWorked && r1?.infoIssuedAt == 60)
check("refresh: loopback kept when allowed (DEBUG)", SavedMacs.refreshed(m1, info: info, fingerprint: key(1), allowLoopback: true, now: 2_000)?.addresses.map(\.host).contains("127.0.0.1") == true)
check("refresh: another key, another Mac ID, or not newer: nothing",
      SavedMacs.refreshed(m1, info: info, fingerprint: key(2), allowLoopback: false, now: 2_000) == nil
      && SavedMacs.refreshed(m1, info: { var i = info; i.macID = savedMac(2).macID; return i }(), fingerprint: key(1), allowLoopback: false, now: 2_000) == nil
      && SavedMacs.refreshed(m1, info: { var i = info; i.issuedAt = 50; return i }(), fingerprint: key(1), allowLoopback: false, now: 2_000) == nil)
// Review fixes: a kind 18 with no addresses (Remote Access off, or before the Mac's first look at
// its networks) keeps the saved ones; the name, the port and issuedAt still refresh.
let empty18 = { () -> MacInfo in var i = info; i.addresses = []; i.issuedAt = 70; return i }()
let rEmpty = SavedMacs.refreshed(m1, info: empty18, fingerprint: key(1), allowLoopback: false, now: 2_000)
check("refresh: an empty list keeps the saved addresses (name, port and issuedAt still refresh)",
      rEmpty?.addresses == m1.addresses && rEmpty?.name == "Studio" && rEmpty?.remotePort == 7460 && rEmpty?.infoIssuedAt == 70
      && rEmpty?.typedAddresses == m1.typedAddresses)
let off18 = { () -> MacInfo in var i = info; i.remoteAccess = false; i.issuedAt = 71; return i }()
let rOff = SavedMacs.refreshed(m1, info: off18, fingerprint: key(1), allowLoopback: false, now: 2_000)
check("refresh: a list from a Mac with Remote Access off keeps the saved addresses", rOff?.addresses == m1.addresses && rOff?.infoIssuedAt == 71)
let onlyLocal18 = { () -> MacInfo in var i = info; i.addresses = [a("fe80::1", "lan", "Wi-Fi"), a("127.0.0.1", "lan", "This Mac")]; i.issuedAt = 72; return i }()
check("refresh: a list with nothing keepable (link-local, loopback in Release) keeps the saved addresses",
      SavedMacs.refreshed(m1, info: onlyLocal18, fingerprint: key(1), allowLoopback: false, now: 2_000)?.addresses == m1.addresses)
check("refresh: a list with something in it replaces the saved one (Remote Access on)",
      SavedMacs.refreshed(m1, info: { var i = info; i.addresses = [a("100.101.102.103", "vpn", "Tailscale")]; i.issuedAt = 73; return i }(),
                          fingerprint: key(1), allowLoopback: false, now: 2_000)?.addresses.map(\.host) == ["100.101.102.103"])
// Then a pairing made over the overlay's typed path (no addresses but the typed one), refreshed by
// this session's kind 18: the Mac's own list, the typed one kept.
var typedOnly = savedMac(1); typedOnly.addresses = []; typedOnly.infoIssuedAt = 0
check("refresh: a typed pairing takes the session's kind 18 list", SavedMacs.refreshed(typedOnly, info: info, fingerprint: key(1), allowLoopback: false, now: 2_000)?.allAddresses.map(\.host)
      == ["mac.tail1.ts.net", "192.168.1.5", "home.example.net"])

// MARK: The scanner's gate (RemoteDialPolicy.scanStartsPairing)
let s1 = Data([1, 2, 3]), s2 = Data([4, 5, 6])
check("scan: never while a pairing runs or has just succeeded, tapped or not",
      !R.scanStartsPairing(busy: true, failed: false, secret: s1, lastScanned: nil, tapped: false)
      && !R.scanStartsPairing(busy: true, failed: false, secret: s2, lastScanned: s1, tapped: true))
check("scan: after a failure the same code, found again by itself, is held",
      !R.scanStartsPairing(busy: false, failed: true, secret: s1, lastScanned: s1, tapped: false))
check("scan: after a failure a tap on the same code tries again", R.scanStartsPairing(busy: false, failed: true, secret: s1, lastScanned: s1, tapped: true))
check("scan: after a failure another code starts at once", R.scanStartsPairing(busy: false, failed: true, secret: s2, lastScanned: s1, tapped: false))
check("scan: after a failure that no scan started (typed, a link), a code starts", R.scanStartsPairing(busy: false, failed: true, secret: s1, lastScanned: nil, tapped: false))
check("scan: idle, any code starts (a card opened again)", R.scanStartsPairing(busy: false, failed: false, secret: s1, lastScanned: s1, tapped: false))

let names = SavedMacs.displayNames([savedMac(5, name: "Mac mini", paired: 30), savedMac(6, name: "Mac mini", paired: 20), savedMac(7, name: "Studio", paired: 10)])
check("two Macs of one name: by pairing date", names[savedMac(6).macID] == "Mac mini" && names[savedMac(5).macID] == "Mac mini (2)" && names[savedMac(7).macID] == "Studio")
let tag = RecognitionTag.make(recognitionKey: key(1 &+ 100))!
check("a tag names its Mac", SavedMacs.recognize(tag: tag, in: [savedMac(2), m1]) == m1.macID)
check("a tag of an unknown Mac, none, or garbage: nothing", SavedMacs.recognize(tag: RecognitionTag.make(recognitionKey: key(99))!, in: [m1]) == nil
      && SavedMacs.recognize(tag: nil, in: [m1]) == nil && SavedMacs.recognize(tag: "zzzz", in: [m1]) == nil)
var wrong = 0
for _ in 0..<2000 {
    var k = [UInt8](repeating: 0, count: 32); _ = SecRandomCopyBytes(kSecRandomDefault, 32, &k)
    if SavedMacs.recognize(tag: RecognitionTag.make(recognitionKey: Data(k))!, in: [m1, savedMac(2)]) != nil { wrong += 1 }
}
check("2,000 tags of random keys match no saved Mac", wrong == 0)
let parsed = try! AddressParser.parse("100.101.102.103:7460").get()
check("a linked address gets its kind and Tailscale's name", R.address(for: parsed) == MacAddress(host: "100.101.102.103", port: 7460, kind: "vpn", via: "Tailscale"))

// MARK: A Mac set up again: the old record superseded (2026-09-28)
// Noah's devices: "Noah's MacBook Pro" (the old key, last reached at 500) and "(2)" (the new key,
// paired at 900). A dial of the old one that completes with the new key at an address naming one
// machine retires it; the name alone, a private address, or a record reached since never do.
let oldRec = savedMac(20, name: "Noah’s MacBook Pro", paired: 100, last: 500)
var newRec = savedMac(21, name: "Noah’s MacBook Pro", paired: 900); newRec.typedAddresses = nil
let office = savedMac(22, name: "Studio", paired: 950)
let dup = [oldRec, newRec, office]
func cand(_ host: String, _ kind: String) -> R.Candidate { R.Candidate(host: host, port: 7455, kind: kind, via: "") }
func succ(_ c: R.Candidate, _ list: [SavedMac] = dup, old: SavedMac = oldRec, loop: Bool = false) -> [String] {
    R.successors(of: old, at: c, in: list, allowLoopback: loop).map(\.macID)
}
check("successor: the newer record of the name at a Tailscale address", succ(cand("100.64.0.9", "vpn")) == [newRec.macID])
check("successor: at a MagicDNS name, Tailscale IPv6, a public address or an internet name",
      succ(cand("mac.tail1.ts.net", "vpn")) == [newRec.macID] && succ(cand("fd7a:115c:a1e0::9", "vpn")) == [newRec.macID]
      && succ(cand("203.0.113.7", "internet")) == [newRec.macID] && succ(cand("home.example.net", "internet")) == [newRec.macID])
check("successor: none at a private, .local or other VPN's address (another network's Mac can hold it)",
      succ(cand("192.168.1.10", "lan")).isEmpty && succ(cand("10.8.0.6", "vpn")).isEmpty && succ(cand("172.16.0.2", "internet")).isEmpty
      && succ(cand("mac.local", "lan")).isEmpty && succ(cand("fd00::5", "lan")).isEmpty && succ(cand("home.example.net", "lan")).isEmpty)
check("successor: loopback only when allowed", succ(cand("127.0.0.1", "lan")).isEmpty && succ(cand("127.0.0.1", "lan"), loop: true) == [newRec.macID])
check("successor: never another name", succ(cand("100.64.0.9", "vpn"), [oldRec, office]).isEmpty)
var reached = oldRec; reached.lastConnectedAt = Date(timeIntervalSince1970: 950)
check("successor: none paired before the old one was last reached (two Macs in use)", succ(cand("100.64.0.9", "vpn"), old: reached).isEmpty)
var neverReached = oldRec; neverReached.lastConnectedAt = nil
check("successor: without a connection, the old one's pairing date counts", succ(cand("100.64.0.9", "vpn"), old: neverReached) == [newRec.macID])
var sameTime = newRec; sameTime.pairedAt = Date(timeIntervalSince1970: 500)
check("successor: paired at the very moment of the last reach is not after it", succ(cand("100.64.0.9", "vpn"), [oldRec, sameTime]).isEmpty)
var revokedNew = newRec; revokedNew.revoked = true
var newKeyNew = newRec; newKeyNew.newKey = true
check("successor: never a revoked or new-key record, nor the record itself",
      succ(cand("100.64.0.9", "vpn"), [oldRec, revokedNew]).isEmpty && succ(cand("100.64.0.9", "vpn"), [oldRec, newKeyNew]).isEmpty
      && succ(cand("100.64.0.9", "vpn"), [oldRec]).isEmpty)
var odd = oldRec; odd.pairedAt = Date(timeIntervalSince1970: 600)
check("successor: never the record itself, even one last reached before its pairing date", succ(cand("100.64.0.9", "vpn"), [odd], old: odd).isEmpty)
var oldTLS = oldRec; oldTLS.homeTLS = true
let after = SavedMacs.superseding(old: oldRec.macID, by: newRec.macID, proof: "mac.tail1.ts.net|7455", in: [oldTLS, newRec, office])
check("superseding: the old record goes, the others stay in order", after.map(\.macID) == [newRec.macID, office.macID])
check("superseding: the newer takes the typed addresses, homeTLS and the proof as the address that worked",
      after[0].typedAddresses?.map(\.host) == ["home.example.net"] && after[0].homeTLS == true && after[0].lastWorked == "mac.tail1.ts.net|7455"
      && after[0].fingerprint == newRec.fingerprint && after[0].addresses == newRec.addresses)
var typedBoth = newRec; typedBoth.typedAddresses = [a("home.example.net", "internet", "")]
check("superseding: a typed address the newer has already is not repeated",
      SavedMacs.superseding(old: oldRec.macID, by: newRec.macID, proof: "x|1", in: [oldRec, typedBoth])[0].typedAddresses?.count == 1)
var changedPort = newRec; changedPort.remotePort = 7460
let carriedPort = SavedMacs.superseding(old: oldRec.macID, by: changedPort.macID, proof: "mac.tail1.ts.net|7460", in: [oldRec, changedPort])[0]
check("superseding: an implicit typed port keeps the old destination",
      carriedPort.typedAddresses?.first?.port == oldRec.remotePort
      && R.order(carriedPort.allAddresses, remotePort: carriedPort.remotePort, lastWorked: nil, localIPv4: []).contains { $0.key == "home.example.net|\(oldRec.remotePort)" })
changedPort.typedAddresses = [a("HOME.example.net", "internet", "", port: oldRec.remotePort)]
check("superseding: deduplicate against the old effective port, case insensitively",
      SavedMacs.superseding(old: oldRec.macID, by: changedPort.macID, proof: "x|1", in: [oldRec, changedPort])[0].typedAddresses?.count == 1)
changedPort.typedAddresses = [a("home.example.net", "internet", "")]
check("superseding: the same host on different effective ports keeps both destinations",
      SavedMacs.superseding(old: oldRec.macID, by: changedPort.macID, proof: "x|1", in: [oldRec, changedPort])[0].typedAddresses?.count == 2)
var explicitPort = oldRec; explicitPort.typedAddresses = [a("home.example.net", "internet", "", port: 8443)]
check("superseding: an explicit typed port stays explicit",
      SavedMacs.superseding(old: explicitPort.macID, by: changedPort.macID, proof: "x|1", in: [explicitPort, changedPort])[0].typedAddresses?.last?.port == 8443)
check("superseding: nothing when either is not saved, or they are one record",
      SavedMacs.superseding(old: oldRec.macID, by: newRec.macID, proof: "x|1", in: [oldRec, office]) == [oldRec, office]
      && SavedMacs.superseding(old: oldRec.macID, by: newRec.macID, proof: "x|1", in: [newRec, office]) == [newRec, office]
      && SavedMacs.superseding(old: oldRec.macID, by: oldRec.macID, proof: "x|1", in: dup) == dup)
let twoOffice = savedMac(23, name: "Studio", paired: 50)
check("remote order: by pairing date, one name's records together, newest first",
      SavedMacs.remoteOrder([office, newRec, twoOffice, oldRec]).map(\.macID) == [office.macID, twoOffice.macID, newRec.macID, oldRec.macID])
check("remote order: distinct names keep the pairing date's order", SavedMacs.remoteOrder([savedMac(7, name: "B", paired: 20), savedMac(8, name: "A", paired: 10)]).map(\.name) == ["A", "B"])

// Pairing at home (docs/home-pairing-plan.md): the home model and the saved Macs' home fields, in home.swift.
homeRemote()

// #309: where the device can't tell which end's VPN is off, the words name both, never only this device.
let wgC = R.Candidate(host: "10.8.0.2", port: 7455, kind: "vpn", via: "")
check("#309: Tailscale off, words for both ends",
      RemoteCopy.dialFailure(.vpnOff, mac: "Mac mini", candidate: vpnC, vpnName: "Tailscale", device: "iPhone")
        == "Tailscale looks off on this iPhone or on Mac mini. Turn it on for both, then tap Mac mini.")
check("#309: a Tailscale name: the same words",
      RemoteCopy.dialFailure(.vpnOff, mac: "Mac mini", candidate: tsName, vpnName: "Tailscale", device: "iPad")
        == "Tailscale looks off on this iPad or on Mac mini. Turn it on for both, then tap Mac mini.")
check("#309: a VPN with no service name",
      RemoteCopy.dialFailure(.vpnOff, mac: "Studio", candidate: wgC, vpnName: nil, device: "iPhone")
        == "Your VPN looks off on this iPhone or on Studio. Turn it on for both, then tap Studio.")
check("#309: no candidate known",
      RemoteCopy.dialFailure(.vpnOff, mac: "Studio", candidate: nil, vpnName: nil, device: "iPhone")
        == "Your VPN looks off on this iPhone or on Studio. Turn it on for both, then tap Studio.")
check("#309: a Tailscale name not found asks about both ends",
      RemoteCopy.dialFailure(.nameNotFound, mac: "Mac mini", candidate: tsName, vpnName: "Tailscale", device: "iPhone")
        == "This iPhone can’t look up mac.tail1.ts.net. Is Tailscale on, here and on Mac mini?")
check("#309: another name not found: as before",
      RemoteCopy.dialFailure(.nameNotFound, mac: "Mac mini", candidate: nameC, vpnName: nil, device: "iPhone")
        == "This iPhone can’t look up home.example.net.")
check("#309: no answer over Tailscale: the Mac's end, as before",
      RemoteCopy.dialFailure(.noAnswer, mac: "Mac mini", candidate: vpnC, vpnName: "Tailscale", device: "iPhone")
        == "Mac mini didn’t answer. It may be asleep, or Tailscale may be off on the Mac.")

// #511, its second half: a Mac whose router did not say its internet address tells its own IPv6 address alone, which most
// routers let nothing in to, while the port forward on the router's IPv4 address is never dialed. The words then say so,
// and where that address goes. A Mac whose provider shares one address among homes tells the same alone, and its own
// Settings say that no port forward can reach it: the words name the VPN too.
let v6C = R.Candidate(host: "2a0a:ef40:1::7", port: 7455, kind: "internet", via: "IPv6")
let v4C = R.Candidate(host: "203.0.113.9", port: 7455, kind: "internet", via: "Router")
let v6A = a("2a0a:ef40:1::7", "internet", "IPv6"), v4A = a("203.0.113.9", "internet", "Router")
let ifChanged = "If your home’s internet address changed, connect at home once to update it, or add an address name on the Mac."
check("#511: no answer at the Mac's IPv6 address, its only way in: the router, and where its address goes",
      RemoteCopy.dialFailure(.noAnswer, mac: "Mac mini", candidate: v6C, vpnName: nil, device: "iPhone", onlyIPv6: true)
        == "Mac mini didn’t answer at 2a0a:ef40:1::7. Most routers let nothing in to an address like this. In Sill’s Settings on the Mac, enter your home’s internet address as the address name, then connect at home once. If your provider shares that address among homes, use a VPN instead.")
check("#511: with another way in from the internet beside it, the words as before",
      RemoteCopy.dialFailure(.noAnswer, mac: "Mac mini", candidate: v6C, vpnName: nil, device: "iPhone", onlyIPv6: false) == "Mac mini didn’t answer at 2a0a:ef40:1::7. \(ifChanged)"
      && RemoteCopy.dialFailure(.noAnswer, mac: "Mac mini", candidate: v6C, vpnName: nil, device: "iPhone") == "Mac mini didn’t answer at 2a0a:ef40:1::7. \(ifChanged)")
check("#511: no answer at an IPv4 address: as before, whatever else the dial had",
      RemoteCopy.dialFailure(.noAnswer, mac: "Mac mini", candidate: v4C, vpnName: nil, device: "iPhone", onlyIPv6: true) == "Mac mini didn’t answer at 203.0.113.9. \(ifChanged)")
check("#511: a name, a VPN's address and another failure keep their own words",
      RemoteCopy.dialFailure(.noAnswer, mac: "Mac mini", candidate: nameC, vpnName: nil, device: "iPhone", onlyIPv6: true) == "Mac mini didn’t answer. It may be asleep."
      && RemoteCopy.dialFailure(.noAnswer, mac: "Mac mini", candidate: vpnC, vpnName: "Tailscale", device: "iPhone", onlyIPv6: true) == "Mac mini didn’t answer. It may be asleep, or Tailscale may be off on the Mac."
      && RemoteCopy.dialFailure(.notSill, mac: "Mac mini", candidate: v6C, vpnName: nil, device: "iPhone", onlyIPv6: true) == "Something answered at 2a0a:ef40:1::7, but it isn’t Sill. Your home’s internet address may have changed.")
check("#511: only IPv6: every way in from the internet the dial had is an IPv6 address",
      RemoteCopy.onlyIPv6([v6A]) && RemoteCopy.onlyIPv6([v6A, a("2a0a:ef40:1::8", "internet", "IPv6")]))
check("#511: the router's address, an address name or a typed address beside it: not",
      !RemoteCopy.onlyIPv6([v6A, v4A]) && !RemoteCopy.onlyIPv6([a("home.example.net", "internet", "Address name"), v6A]) && !RemoteCopy.onlyIPv6([v6A, a("198.51.100.4", "internet", "")]))
check("#511: no way in from the internet at all: not", !RemoteCopy.onlyIPv6([]) && !RemoteCopy.onlyIPv6([a("100.101.102.103", "vpn", "Tailscale"), a("192.168.1.10", "lan", "Wi‑Fi")]))
check("#511: a VPN's and a home network's addresses are no way in from the internet, whatever they were saved as",
      !RemoteCopy.onlyIPv6([a("fd7a:115c:a1e0::1", "internet", "")])
      && RemoteCopy.onlyIPv6([v6A, a("100.101.102.103", "vpn", "Tailscale"), a("192.168.1.10", "lan", "Wi‑Fi"), a("fd7a:115c:a1e0::1", "vpn", "Tailscale")]))

// A Mac paired at home while its Remote Access was off gives this device no address (kind 18 lists none then), so away from
// home nothing is dialed, and until 2026-12-21 the device said "Mac mini didn't answer. It may be asleep.", which it had
// never asked. Paired, away, home again with Remote Access on, away again:
do {
    let day = 86_400.0, t = 1_797_000_000.0
    var mac = savedMac(9, paired: t)
    mac.addresses = []; mac.typedAddresses = nil; mac.rememberedAddresses = nil; mac.infoIssuedAt = 0
    let fp = mac.fingerprintData!
    func info(_ list: [MacAddress], on: Bool, at: Double) -> MacInfo {
        MacInfo(macID: mac.macID, name: "Mac mini", issuedAt: at, remoteAccess: on, remotePort: 7455, internet: false, addresses: list)
    }
    func dial(_ m: SavedMac, at now: Double) -> [R.Candidate] {
        R.order(m.addresses, typed: m.typedAddresses ?? [], remembered: SavedMacs.remembered(m, now: now), remotePort: m.remotePort, lastWorked: m.lastWorked, localIPv4: [])
    }
    let words = "This iPhone has no address for Mac mini away from home. Turn on Remote Access in Sill’s Settings on the Mac, then connect once at home."
    mac = SavedMacs.refreshed(mac, info: info([], on: false, at: t + 1), fingerprint: fp, allowLoopback: false, now: t + 1) ?? mac
    check("no address: a Mac paired at home with Remote Access off leaves none", !SavedMacs.hasAddress(mac, now: t + 1) && dial(mac, at: t + 1).isEmpty)
    let away = R.failed([], candidates: dial(mac, at: t + day))
    check("no address: that is why the dial failed, not that the Mac didn't answer", away.failure == .noAddress && away.candidate == nil)
    check("no address: the words say what is missing and what to do", RemoteCopy.dialFailure(away.failure, mac: "Mac mini", candidate: away.candidate, vpnName: nil, device: "iPhone") == words)
    check("no address: they never say that it may be asleep", !words.contains("asleep") && !words.contains("didn’t answer"))
    check("no address: with an address dialed, silence is silence still", R.failed([], candidates: [vpnC]).failure == .noAnswer)
    check("no address: the last of every failure, since nothing else can come with it", R.priority.last == .noAddress && Set(R.priority) == Set(R.Failure.allCases) && R.priority.count == R.Failure.allCases.count)
    // Home once with Remote Access on: the Mac lists its addresses, and away they are dialed.
    let ts = MacAddress(host: "100.101.102.103", kind: MacAddress.vpn, via: "Tailscale")
    let home = SavedMacs.refreshed(mac, info: info([ts], on: true, at: t + 2 * day), fingerprint: fp, allowLoopback: false, now: t + 2 * day) ?? mac
    check("no address: connected once at home with Remote Access on, it has one", SavedMacs.hasAddress(home, now: t + 3 * day) && dial(home, at: t + 3 * day).map(\.host) == ["100.101.102.103"])
    // Turned off again, the addresses stay (and a dial then says what the Mac's silence deserves).
    let off = SavedMacs.refreshed(home, info: info([], on: false, at: t + 4 * day), fingerprint: fp, allowLoopback: false, now: t + 4 * day) ?? home
    check("no address: Remote Access off again takes none away", SavedMacs.hasAddress(off, now: t + 5 * day))
    // One typed here, or one an earlier list had, will do; one remembered too long will not.
    var typed = mac; typed.typedAddresses = [MacAddress(host: "203.0.113.9", kind: MacAddress.internet, via: "")]
    var kept = mac; kept.rememberedAddresses = [RememberedAddress(address: ts, listedAt: t)]
    check("no address: a typed one is one", SavedMacs.hasAddress(typed, now: t))
    check("no address: one remembered is one, for as long as it is dialed", SavedMacs.hasAddress(kept, now: t + SavedMacs.rememberFor) && !SavedMacs.hasAddress(kept, now: t + SavedMacs.rememberFor + 1))
}

// #140: the launch, a pairing, a SIGKILL and the next launch with each Keychain and UserDefaults fault, in launch.swift.
launchModel()

// A Mac's VPN addresses kept when a later list from it lacks them (2026-11-11), in vpnmemory.swift.
vpnMemory()

// An address typed onto a saved Mac's record without pairing (2026-11-27), in typedadd.swift.
typedAdd()

print("\(passes) passed, \(fails) failed")
exit(fails == 0 ? 0 : 1)
