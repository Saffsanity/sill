import Foundation

// DialReport (iOSClient/DialReport.swift), issue #525: which way a remote connection went, as the connect screen says it
// under a dial that failed and as Copy puts it on the clipboard: which failures say it, every way's words, the reporter's
// own case, the whole report line by line, this device's VPN tunnels told from iOS's own; and that nothing copied says
// whose it is: no address, no Mac's name, whatever was dialed.

/// The wire's JSON as Switcher.swift has it, whose window list this check has no use for (all of StreamProtocol takes half a minute to compile).
enum Wire {
    static func encode<T: Encodable>(_ value: T) -> Data { (try? JSONEncoder().encode(value)) ?? Data() }
    static func decode<T: Decodable>(_ type: T.Type, from data: Data) -> T? { try? JSONDecoder().decode(type, from: data) }
}

typealias R = RemoteDialPolicy
typealias D = DialReport

var fails = 0, passes = 0
func check(_ what: @autoclosure () -> String, _ ok: Bool, line: Int = #line) {
    if ok { passes += 1 } else { fails += 1; print("FAIL (line \(line)): \(what())") }
}
func same(_ got: String?, _ want: String?, _ what: String, line: Int = #line) {
    check("\(what): \(got.map { "“\($0)”" } ?? "nothing"), not \(want.map { "“\($0)”" } ?? "nothing")", got == want, line: line)
}

let ts = R.Candidate(host: "100.101.102.103", port: 7455, kind: MacAddress.vpn, via: "Tailscale")
let ts6 = R.Candidate(host: "fd7a:115c:a1e0::1234", port: 7455, kind: MacAddress.vpn, via: "Tailscale")
let tsName = R.Candidate(host: "noahs-mac.tail1234.ts.net", port: 7455, kind: MacAddress.vpn, via: "Tailscale")
let wg = R.Candidate(host: "10.8.0.2", port: 7455, kind: MacAddress.vpn, via: "Home WireGuard")
let lan = R.Candidate(host: "192.168.1.20", port: 7455, kind: MacAddress.lan, via: "Wi‑Fi")
let router = R.Candidate(host: "203.0.113.9", port: 7455, kind: MacAddress.internet, via: "Router")
let router6 = R.Candidate(host: "2a0a:e5c0::9", port: 7460, kind: MacAddress.internet, via: "IPv6")
var typed = R.Candidate(host: "home.example.net", port: 7456, kind: MacAddress.internet, via: ""); typed.typed = true
var before = ts; before.remembered = true

let tunnel = D.Way(tunnel: true, names: ["utun4"]), cellular = D.Way(cellular: true, names: ["pdp_ip0"])
let wifi = D.Way(wifi: true, names: ["en0"]), wired = D.Way(wired: true, names: ["en3"]), none = D.Way()
func dial(_ c: R.Candidate, _ way: D.Way?, _ end: R.End? = .timeout, seconds: Double = 10) -> D {
    D(attempts: [D.Attempt(candidate: c, way: way, seconds: seconds, end: end)])
}

// MARK: Which failures say it

check("silence, a stranger, a name nobody knows and a refusal say which way the dial went",
      [.noAnswer, .vpnOff, .notSill, .nameNotFound, .refused, .localNetwork].allSatisfy { D.tells($0) })
check("the Mac's own word does not, nor a dial with nothing to dial",
      [.wrongMac, .revoked, .remoteOff, .busy, .noAddress].allSatisfy { !D.tells($0) })
for f in R.Failure.allCases {
    check("\(f): a line exactly where it tells", (dial(ts, cellular).line(failure: f, candidate: ts, device: "iPhone") != nil) == D.tells(f))
}

// MARK: The line

// The reporter's case (#525): the VPN on, the Mac's Tailscale address, on cellular: iOS sent it outside the tunnel, so the
// words above it are "Tailscale looks off on this iPhone or on ‹Mac›", and this line says what really happened.
same(dial(ts, cellular).line(failure: .vpnOff, candidate: ts, device: "iPhone"), "Sill tried 100.101.102.103 over cellular, not through your VPN.", "#525")
check("#525: that failure is the one a dial outside the tunnel gives", R.classify(.timeout, candidate: ts, usedTunnel: false) == .vpnOff)
same(dial(ts, tunnel).line(failure: .noAnswer, candidate: ts, device: "iPhone"), "Sill tried 100.101.102.103 through your VPN.", "through the tunnel: the iPhone's half was right")
same(dial(ts, wifi).line(failure: .vpnOff, candidate: ts, device: "iPad"), "Sill tried 100.101.102.103 over Wi\u{2011}Fi, not through your VPN.", "over Wi‑Fi")
same(dial(ts, wired).line(failure: .vpnOff, candidate: ts, device: "iPad"), "Sill tried 100.101.102.103 over a wired network, not through your VPN.", "over Ethernet")
same(dial(tsName, tunnel).line(failure: .noAnswer, candidate: tsName, device: "iPhone"), "Sill tried noahs-mac.tail1234.ts.net through your VPN.", "a VPN's name")
same(dial(wg, cellular).line(failure: .vpnOff, candidate: wg, device: "iPhone"), "Sill tried 10.8.0.2 over cellular, not through your VPN.", "another VPN's address")
same(dial(router, cellular).line(failure: .noAnswer, candidate: router, device: "iPhone"), "Sill tried 203.0.113.9 over cellular.", "an internet address needs no VPN, so none is spoken of")
same(dial(router, tunnel).line(failure: .noAnswer, candidate: router, device: "iPhone"), "Sill tried 203.0.113.9 through your VPN.", "unless a VPN takes everything")
same(dial(router6, wifi).line(failure: .noAnswer, candidate: router6, device: "iPhone"), "Sill tried [2a0a:e5c0::9]:7460 over Wi\u{2011}Fi.", "an IPv6 address with a port of its own")
same(dial(lan, cellular).line(failure: .noAnswer, candidate: lan, device: "iPhone"), "Sill tried 192.168.1.20 over cellular.", "a home's address, which cellular never reaches")
var both = cellular; both.tunnel = true; both.names = ["utun4", "pdp_ip0"]
same(D.words(both, to: ts), "through your VPN", "a tunnel over cellular is the tunnel")
var several = cellular; several.wifi = true
same(D.words(several, to: router), "over cellular", "over both, the one that costs is named")
same(D.words(none, to: ts), nil, "a path that names nothing a person knows")
same(dial(ts, none).line(failure: .noAnswer, candidate: ts, device: "iPhone"), nil, "and no line for it")
same(dial(ts, nil).line(failure: .noAnswer, candidate: ts, device: "iPhone"), nil, "nor for one iOS said nothing of")
same(D().line(failure: .noAnswer, candidate: nil, device: "iPhone"), nil, "nor for a dial that tried nothing")
for (closed, words) in [(D.Closed.noNetwork, "This iPhone had no network."), (.cellularOff, "Cellular data is off for Sill in this iPhone’s Settings."),
                        (.wifiOff, "Wi\u{2011}Fi is off for Sill in this iPhone’s Settings."), (.localNetworkOff, "Local Network is off for Sill in this iPhone’s Settings."),
                        (.vpnOff, "This iPhone’s VPN isn’t connected.")] {
    same(dial(ts, D.Way(closed: closed)).line(failure: .noAnswer, candidate: ts, device: "iPhone"), words, "no way at all: \(closed)")
}
check("every reason has words of its own, for an iPad too", Set(D.Closed.allCases.map { D.words($0, device: "iPad") }).count == D.Closed.allCases.count
      && D.Closed.allCases.allSatisfy { D.words($0, device: "iPad").contains("iPad") })
do {
    // Several addresses: the line is of the one the words above it speak of.
    let d = D(attempts: [D.Attempt(candidate: tsName, way: cellular, seconds: 0.1, end: .dns(R.dnsNoSuchName)),
                         D.Attempt(candidate: ts, way: cellular, seconds: 10, end: .timeout), D.Attempt(candidate: router, way: cellular, seconds: 9, end: .timeout)])
    same(d.line(failure: .vpnOff, candidate: ts, device: "iPhone"), "Sill tried 100.101.102.103 over cellular, not through your VPN.", "the address the failure came from")
    same(d.line(failure: .noAnswer, candidate: lan, device: "iPhone"), "Sill tried 203.0.113.9 over cellular.", "one it never tried: the last it did")
    same(d.line(failure: .noAnswer, candidate: nil, device: "iPhone"), "Sill tried 203.0.113.9 over cellular.", "none named: the last")
}

// MARK: What Copy takes

let about = D.About(device: "iPhone", version: "0.7.1 (2721)", model: "iPhone (iPhone18,3)", system: "iOS 27.1")
let when = Date(timeIntervalSince1970: 1_797_000_000), utc = TimeZone(identifier: "UTC")!
do {
    let d = D(attempts: [D.Attempt(candidate: tsName, way: cellular, seconds: 0.14, end: .dns(R.dnsNoSuchName)),
                         D.Attempt(candidate: ts, way: cellular, seconds: 10.02, end: .timeout),
                         D.Attempt(candidate: ts6, way: D.Way(closed: .noNetwork), seconds: 0, end: .posix(ENETUNREACH)),
                         D.Attempt(candidate: typed, way: both, seconds: 0.31, end: .posix(ECONNREFUSED)),
                         D.Attempt(candidate: router6, way: nil, seconds: 1)], tunnels: ["utun4"])
    same(d.copied(result: D.result(.vpnOff), about: about, at: when, timeZone: utc), """
    Sill connection report
    \(StatsForNerds.timestamp(when, timeZone: utc))
    Sill for iPhone 0.7.1 (2721) · iPhone (iPhone18,3) · iOS 27.1
    Remote connection: Not connected (vpnOff)
    1. Tailscale name: over cellular, not through your VPN (pdp_ip0); its name not found (DNS -65538); 0.1 s
    2. Tailscale address, IPv4: over cellular, not through your VPN (pdp_ip0); no answer; 10.0 s
    3. Tailscale address, IPv6: no way (noNetwork); no route (51); 0.0 s
    4. Internet name, its own port, typed here: through your VPN (utun4, pdp_ip0); refused (61); 0.3 s
    5. Internet address, IPv6, its own port: way unknown; let go; 1.0 s
    VPN on this iPhone: up (utun4)

    """, "the whole report")
}
do {
    var won = dial(ts, tunnel, nil, seconds: 0.42)
    won.attempts[0].connected = true
    same(won.copied(result: D.result(connected: "through Tailscale"), about: about, at: when, timeZone: utc), """
    Sill connection report
    \(StatsForNerds.timestamp(when, timeZone: utc))
    Sill for iPhone 0.7.1 (2721) · iPhone (iPhone18,3) · iOS 27.1
    Remote connection: Connected through Tailscale
    1. Tailscale address, IPv4: through your VPN (utun4); connected; 0.4 s
    VPN on this iPhone: none seen

    """, "a connection that worked")
    // It came up and brought no window list: it failed after all, the same way.
    let lost = won.endingConnected(.noWindowList)
    check("a winner that ends before its window list is no longer connected", lost.attempts[0].end == .noWindowList && !lost.attempts[0].connected)
    check("its report says so", lost.copied(result: D.result(.noAnswer), about: about, at: when, timeZone: utc).contains("1. Tailscale address, IPv4: through your VPN (utun4); answered, then sent nothing; 0.4 s"))
    same(lost.line(failure: .noAnswer, candidate: ts, device: "iPhone"), "Sill tried 100.101.102.103 through your VPN.", "and its line which way it went")
    let two = D(attempts: [D.Attempt(candidate: router, way: cellular, seconds: 1, end: .timeout), won.attempts[0]]).endingConnected(.notSill)
    check("only the one that had connected ends so", two.attempts[0].end == .timeout && two.attempts[1].end == .notSill)
}
check("a dial with nothing to dial says that", D().copied(result: D.result(.noAddress), about: about, at: when, timeZone: utc).contains("\nNo address tried\n"))

// Every kind of address, and how it ended, in words.
for (c, words) in [(ts, "Tailscale address, IPv4"), (ts6, "Tailscale address, IPv6"), (tsName, "Tailscale name"), (wg, "VPN address, IPv4"), (lan, "Home network address, IPv4"),
                   (router, "Internet address, IPv4"), (router6, "Internet address, IPv6, its own port"), (typed, "Internet name, its own port, typed here"),
                   (before, "Tailscale address, IPv4, from an earlier list")] {
    same(D.kind(c), words, "the kind of \(c.host)")
}
for (end, words) in [(R.End.timeout, "no answer"), (.noWindowList, "answered, then sent nothing"), (.notSill, "not Sill"), (.posix(ECONNRESET), "closed at the other end (54)"),
                     (.posix(EPIPE), "closed at the other end (32)"), (.posix(EHOSTUNREACH), "no route (65)"), (.posix(ENETDOWN), "no network (50)"), (.posix(ETIMEDOUT), "no answer (60)"),
                     (.posix(1), "error 1"), (.tls(-9808), "TLS refused (-9808)"), (.tlsAfterReady(-9825), "TLS ended (-9825)"), (.goodbye("remoteOff"), "the Mac said goodbye")] {
    check("“\(words)” for \(end)", dial(ts, tunnel, end).copied(result: "", about: about, at: when, timeZone: utc).contains("; \(words); "))
}

// Nothing copied says whose it is.
for c in [ts, ts6, tsName, wg, lan, router, router6, typed, before] {
    for end in [R.End.timeout, .dns(R.dnsNoSuchName), .goodbye("Noah’s Mac says \(c.host)"), .posix(ECONNREFUSED)] {
        let text = dial(c, both, end).copied(result: D.result(.noAnswer), about: about, at: when, timeZone: utc)
        check("no address and no name in the copied report of \(c.host): \(text)", !text.contains(c.host) && !text.contains("Noah") && !text.contains("WireGuard")
              && !text.contains("tail1234") && !text.contains("example"))
    }
}

// MARK: This device's tunnels

func v4(_ a: UInt8, _ b: UInt8, _ c: UInt8, _ d: UInt8) -> [UInt8] { [a, b, c, d] }
let linkLocal: [UInt8] = [0xFE, 0x80] + Array(repeating: 0, count: 13) + [1], ula: [UInt8] = [0xFD, 0x7A] + Array(repeating: 0, count: 13) + [2]
check("a VPN app's tunnel is up: it has an address of its own", D.tunnels([("en0", v4(192, 168, 1, 7)), ("utun0", linkLocal), ("utun4", linkLocal), ("utun4", v4(100, 90, 1, 2)), ("utun4", ula)]) == ["utun4"])
check("IPv6 alone will do", D.tunnels([("utun7", ula)]) == ["utun7"])
check("iOS's own utun interfaces, with a link-local address alone, are no VPN", D.tunnels([("utun0", linkLocal), ("utun1", linkLocal), ("utun2", linkLocal)]).isEmpty)
check("a link-local IPv4 address is none either", D.tunnels([("utun3", v4(169, 254, 3, 4))]).isEmpty)
check("a carrier's Wi‑Fi calling (ipsec), cellular and Wi‑Fi are none", D.tunnels([("ipsec0", v4(10, 0, 0, 2)), ("pdp_ip0", v4(10, 1, 2, 3)), ("en0", v4(10, 0, 0, 3)), ("awdl0", linkLocal)]).isEmpty)
check("two VPNs, in order, each once", D.tunnels([("utun4", v4(100, 90, 1, 2)), ("ppp0", v4(10, 9, 0, 2)), ("utun4", ula)]) == ["utun4", "ppp0"])
check("an address of no known family is nothing", D.tunnels([("utun4", [])]).isEmpty)
check("the button's words", D.Copy.button == "Copy" && D.Copy.copied == "Copied" && D.Copy.spoken == "Copy connection report" && D.Copy.hint == "For a bug report. It has no names or addresses in it.")

// MARK: Dials at home that came to nothing (HomeDials, issue #572)

typealias Reach = TLSHello.Reach
let homeWiFi = D.Way(wifi: true, names: ["en0"])
let stalled = HomeDials.Dial(way: homeWiFi, reach: Reach(said: .whole), seconds: 10, at: 100)
var home = HomeDials()
check("nothing kept, nothing said", home.line(macID: "A", now: 0) == nil)
home.failed(stalled, macID: "A"); home.failed(stalled, macID: "A"); home.failed(stalled, macID: "A")
check("another Mac's session says nothing and leaves the count", home.line(macID: "B", now: 140) == nil && home.line(macID: nil, now: 140) == nil && home.count == 3)
same(home.line(macID: "A", now: 140.4), "3 dials at home came to nothing before this. The last, 40 s ago over Wi\u{2011}Fi (en0): connected, hello sent, nothing back; 10.0 s.", "the report's case (#572)")
check("said once", home.line(macID: "A", now: 141) == nil && home.count == 0)
home.failed(stalled, macID: "A"); home.failed(stalled, macID: "B")
check("another Mac's dials begin the count again", home.count == 1 && home.macID == "B")
func homeLine(_ d: HomeDials.Dial, now: Double = 100) -> String? { var h = HomeDials(); h.failed(d, macID: "A"); return h.line(macID: "A", now: now) }
same(homeLine(HomeDials.Dial(way: nil, reach: nil, seconds: 9.96, at: 100)), "1 dial at home came to nothing before this. The last, 0 s ago: no connection made; 10.0 s.", "one that never connected, over nothing known")
same(homeLine(HomeDials.Dial(way: homeWiFi, reach: Reach(heard: .whole, said: .whole), end: .posix(ECONNRESET), seconds: 4.2, at: 100), now: 1000),
     "1 dial at home came to nothing before this. The last, 15 min ago over Wi\u{2011}Fi (en0): the Mac answered the hello, TLS not finished; closed at the other end (54); 4.2 s.", "one the Mac answered, and how it ended")
for (reach, ready, words) in [(Reach?.none, false, "no connection made"), (Reach(), false, "connected, no hello sent"), (Reach(said: .some), false, "connected, no hello sent"), (Reach(said: .whole), false, "connected, hello sent, nothing back"),
                              (Reach(heard: .some, said: .whole), false, "connected, part of an answer"), (Reach(heard: .whole, said: .whole), false, "the Mac answered the hello, TLS not finished"),
                              (Reach(heard: .whole, said: .whole), true, "TLS up, no window list")] {
    same(HomeDials.got(HomeDials.Dial(reach: reach, ready: ready, seconds: 1, at: 0)), words, "how far one got")
}
for (way, words) in [(D.Way(tunnel: true, wifi: true, names: ["utun4"]), "through a VPN (utun4)"), (D.Way(wired: true, names: ["en3"]), "over a wired network (en3)"), (D.Way(cellular: true), "over cellular"),
                     (D.Way(closed: .localNetworkOff), "with no way (localNetworkOff)"), (D.Way(names: ["awdl0"]), "over awdl0")] {
    same(HomeDials.over(way), words, "what one went over")
}
check("a path that says nothing is left out", HomeDials.over(D.Way()) == nil)
check("the hours", homeLine(stalled, now: 100 + 3 * 3600)?.contains("The last, 3 h ago") == true && homeLine(stalled, now: 100 + 7199)?.contains("119 min ago") == true && homeLine(stalled, now: 0)?.contains(", 0 s ago") == true)
let nobody = HomeDials.Dial(way: homeWiFi, reach: nil, seconds: 5, at: 0)
check("kept: a person's, and any that got a connection; never the reconnect's to nobody", HomeDials.keeps(nobody, tapped: true) && !HomeDials.keeps(nobody, tapped: false) && HomeDials.keeps(stalled, tapped: false)
      && HomeDials.keeps(HomeDials.Dial(reach: nil, ready: true, seconds: 1, at: 0), tapped: false))
do {
    // The longest there is fits the Mac's line for a device's note (DeviceNote.limit, 200).
    var h = HomeDials()
    let long = HomeDials.Dial(way: D.Way(wired: true, names: ["en10", "en11", "bridge100", "en12"]), reach: Reach(heard: .whole, said: .whole), end: .posix(ECONNRESET), seconds: 120.4, at: 0)
    for _ in 0..<999 { h.failed(long, macID: "A") }
    let line = h.line(macID: "A", now: 119 * 60) ?? ""
    check("999 dials fit the Mac's 200 characters (\(line.count)): \(line)", line.count <= 200 && line.contains("999 dials") && !line.contains("bridge100"))
}

print(fails == 0 ? "ok: \(passes) checks" : "FAILED: \(fails) of \(passes + fails) checks")
exit(fails == 0 ? 0 : 1)
