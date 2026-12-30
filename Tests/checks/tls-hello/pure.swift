// Tests/checks/tls-hello, its pure half: TLSHello (the hellos' parser), docs/post-quantum-plan.md
// step 1, compiled on its own with util.swift (run.sh):
//
//   Tests/checks/tls-hello/build.sh pure ROOT OUT [TLSHello.swift]   (as main.swift), then OUT Tests/checks/tls-hello
//
// hand-built ClientHellos and ServerHellos (groups, shares, a retry, records split anywhere,
// two messages in one record, every malformed length), the hellos captured from this Mac's own TLS
// (captured.txt), 5,000 damaged copies never trapping, and the log line. live.swift has the rest.
import Foundation

setvbuf(stdout, nil, _IOLBF, 0)

// MARK: - Hand-built hellos (RFC 8446 §4.1.2, §4.1.3)

func u16(_ v: Int) -> [UInt8] { [UInt8(v >> 8 & 0xFF), UInt8(v & 0xFF)] }
func u24(_ v: Int) -> [UInt8] { [UInt8(v >> 16 & 0xFF), UInt8(v >> 8 & 0xFF), UInt8(v & 0xFF)] }
func ext(_ type: Int, _ data: [UInt8]) -> [UInt8] { u16(type) + u16(data.count) + data }
func handshake(_ type: UInt8, _ body: [UInt8]) -> [UInt8] { [type] + u24(body.count) + body }
func records(_ message: [UInt8], split: [Int] = [], type: UInt8 = 22, version: [UInt8] = [3, 1]) -> [UInt8] {
    var out: [UInt8] = [], at = 0
    for end in split + [message.count] where end > at {
        out.append(type)
        out += version
        out += u16(end - at)
        out += message[at..<end]
        at = end
    }
    return out
}
func clientBody(groups: [Int], shares: [(Int, Int)], versions: [Int] = [0x0304, 0x0303], session: Int = 32, extra: [UInt8] = []) -> [UInt8] {
    var e: [UInt8] = []
    e += ext(0, [0, 5, 0, 0, 2] + Array("ab".utf8))                              // server_name
    e += ext(10, u16(groups.count * 2) + groups.flatMap(u16))
    e += ext(43, [UInt8(versions.count * 2)] + versions.flatMap(u16))
    var ks: [UInt8] = []
    for (group, length) in shares { ks += u16(group); ks += u16(length); ks += [UInt8](repeating: 0xAB, count: length) }
    e += ext(51, u16(ks.count) + ks)
    e += ext(16, [0, 7, 6] + Array("sill/1".utf8))                                // ALPN
    e += extra
    var b: [UInt8] = u16(0x0303)
    b += [UInt8](repeating: 7, count: 32)
    b.append(UInt8(session))
    b += [UInt8](repeating: 1, count: session)
    b += [0, 6, 0x13, 0x01, 0x13, 0x02, 0x13, 0x03]                               // three suites
    b += [1, 0]                                                                   // no compression
    b += u16(e.count)
    b += e
    return b
}
let retryRandom: [UInt8] = [0xCF, 0x21, 0xAD, 0x74, 0xE5, 0x9A, 0x61, 0x11, 0xBE, 0x1D, 0x8C, 0x02, 0x1E, 0x65, 0xB8, 0x91,
                            0xC2, 0xA2, 0x11, 0x16, 0x7A, 0xBB, 0x8C, 0x5E, 0x07, 0x9E, 0x09, 0xE2, 0xC8, 0xA8, 0x33, 0x9C]
func serverBody(group: Int?, keyLength: Int = 32, retry: Bool = false, version: Int? = 0x0304, session: Int = 32) -> [UInt8] {
    var e: [UInt8] = []
    if let version { e += ext(43, u16(version)) }
    if let group {
        var share = u16(group)
        if !retry { share += u16(keyLength); share += [UInt8](repeating: 0xCD, count: keyLength) }
        e += ext(51, share)
    }
    var b: [UInt8] = u16(0x0303)
    b += retry ? retryRandom : [UInt8](repeating: 9, count: 32)
    b.append(UInt8(session))
    b += [UInt8](repeating: 1, count: session)
    b += [0x13, 0x02, 0]                                                          // the suite, no compression
    b += u16(e.count)
    b += e
    return b
}

let hybridFirst = [0x11EC, 0x001D, 0x0017, 0x0018, 0x0019]
let ch = handshake(1, clientBody(groups: hybridFirst, shares: [(0x11EC, 1216), (0x001D, 32)]))
let wantClient = TLSHello.ClientHello(groups: hybridFirst.map { UInt16($0) }, keyShares: [0x11EC, 0x001D], offersTLS13: true, size: ch.count)
eq(TLSHello.parse(records(ch)), .done(.client(wantClient)), "a ClientHello with a hybrid and an X25519 share, \(ch.count) bytes")
eq(TLSHello.parse(records(ch, split: [3])), .done(.client(wantClient)), "the same, its header split across two records")
eq(TLSHello.parse(records(ch, split: [200, 900, 1300])), .done(.client(wantClient)), "the same in four records")
eq(TLSHello.parse(records(ch) + records(handshake(2, serverBody(group: 0x001D)))), .done(.client(wantClient)),
   "the first message only, a second one after it")
eq(TLSHello.parse(records(ch + handshake(2, serverBody(group: 0x001D)))), .done(.client(wantClient)), "the first of two messages in one record")
let classic = handshake(1, clientBody(groups: [0x001D, 0x0017], shares: [(0x001D, 32)], versions: [0x0303]))
eq(TLSHello.parse(records(classic)), .done(.client(.init(groups: [0x001D, 0x0017], keyShares: [0x001D], offersTLS13: false, size: classic.count))),
   "a classical ClientHello without TLS 1.3")
let noShares = handshake(1, clientBody(groups: [0x11EC], shares: [], session: 0))
eq(TLSHello.parse(records(noShares)), .done(.client(.init(groups: [0x11EC], keyShares: [], offersTLS13: true, size: noShares.count))),
   "a ClientHello with no share and no session id")

var flight = TLSHello.Flight()
let bytes = records(ch, split: [700])
var finishedAt = -1
for (i, b) in bytes.enumerated() where flight.add([b]) && finishedAt < 0 { finishedAt = i }
eq(finishedAt, bytes.count - 1, "byte by byte: finished at the last byte, not before")
eq(flight.result, .done(.client(wantClient)), "byte by byte: the same hello")
check(!flight.hasBytes, "a finished flight keeps no bytes")
check(flight.add([1, 2, 3]) && flight.result == .done(.client(wantClient)), "a finished flight takes no more")

let sh = handshake(2, serverBody(group: 0x11EC, keyLength: 1120))
eq(TLSHello.parse(records(sh, version: [3, 3])), .done(.server(.init(group: 0x11EC, isRetry: false, version: 0x0304, size: sh.count))),
   "a ServerHello with a hybrid share, \(sh.count) bytes")
let hrr = handshake(2, serverBody(group: 0x11EC, retry: true))
eq(TLSHello.parse(records(hrr)), .done(.server(.init(group: 0x11EC, isRetry: true, version: 0x0304, size: hrr.count))), "a HelloRetryRequest for the hybrid")
let tls12 = handshake(2, serverBody(group: nil, version: nil))
eq(TLSHello.parse(records(tls12)), .done(.server(.init(group: nil, isRetry: false, version: nil, size: tls12.count))), "a TLS 1.2 ServerHello: no group")
let x = handshake(2, serverBody(group: 0x001D))
eq(TLSHello.parse(records(x, split: [40])), .done(.server(.init(group: 0x001D, isRetry: false, version: 0x0304, size: x.count))), "an X25519 ServerHello in two records")

func invalid(_ p: TLSHello.Parse) -> Bool { if case .invalid = p { return true }; return false }
eq(TLSHello.parse([]), .needMore, "nothing yet: more")
eq(TLSHello.parse(Array(records(ch).prefix(4))), .needMore, "four bytes of a record: more")
eq(TLSHello.parse(Array(records(ch).dropLast())), .needMore, "all but the last byte: more")
eq(TLSHello.parse(Array(records(ch, split: [500]).prefix(505))), .needMore, "a first record whole, the second's header only: more")
check(invalid(TLSHello.parse(records(ch, type: 23))), "application data first: not a hello")
check(invalid(TLSHello.parse([21, 3, 3, 0, 2, 2, 40])), "an alert first: not a hello")
check(invalid(TLSHello.parse(Array("GET / HTTP/1.1\r\n".utf8))), "plain text: not a hello")
check(invalid(TLSHello.parse(records(ch, version: [2, 0]))), "a record of another version: not TLS")
check(invalid(TLSHello.parse([22, 3, 1, 0, 0])), "an empty record: invalid")
check(invalid(TLSHello.parse([22, 3, 1, 0x40, 0x01] + [UInt8](repeating: 0, count: 10))), "a record said to be over 2^14 bytes: invalid at its header")
check(invalid(TLSHello.parse(records(ch, split: [600]).enumerated().map { $0.offset == 605 ? 21 : $0.element })),
      "a second record of another type inside the hello: invalid")
check(invalid(TLSHello.parse(records(handshake(4, [0, 0, 0, 0])))), "a NewSessionTicket first: not a hello")
check(invalid(TLSHello.parse(records([1] + u24(70000) + [UInt8](repeating: 0, count: 16000), split: [8000]))), "a hello said to be 70,000 bytes: invalid")
check(invalid(TLSHello.parse(records(handshake(1, clientBody(groups: [0x1D], shares: [(0x1D, 32)]) + [0])))), "a byte past the extensions: invalid")
check(invalid(TLSHello.parse(records(handshake(1, clientBody(groups: [0x1D], shares: [(0x1D, 32)]) + [0xFF, 0x01, 0, 0])))),
      "an empty extension past the extensions' length: invalid")
var shortExt = clientBody(groups: [0x1D], shares: [(0x1D, 32)])
shortExt.removeLast()
check(invalid(TLSHello.parse(records(handshake(1, shortExt)))), "an extension cut short: invalid")
check(invalid(TLSHello.parse(records(handshake(1, clientBody(groups: [0x1D], shares: [(0x1D, 32)], session: 33))))), "a 33-byte session id: invalid")
func badGroups() -> [UInt8] {   // supported_groups whose inner length says 3
    var b = clientBody(groups: [0x1D, 0x17], shares: [(0x1D, 32)])
    let at = b.indices.first { b[$0] == 0 && b[$0 + 1] == 10 && b[$0 + 2] == 0 && b[$0 + 3] == 6 }!
    b[at + 5] = 3
    return b
}
check(invalid(TLSHello.parse(records(handshake(1, badGroups())))), "supported_groups of an odd length: invalid")
check(invalid(TLSHello.parse(records(handshake(1, clientBody(groups: [0x1D], shares: [(0x1D, 0)]))))), "an empty key share: invalid")
let noVersions = handshake(1, clientBody(groups: [0x1D], shares: [(0x1D, 32)], versions: []))
eq(TLSHello.parse(records(noVersions)), .done(.client(.init(groups: [0x1D], keyShares: [0x1D], offersTLS13: false, size: noVersions.count))),
   "an empty supported_versions parses, offering no TLS 1.3")
var shortShare = handshake(2, serverBody(group: 0x11EC, keyLength: 1120))
shortShare = Array(shortShare.dropLast(1))
shortShare[1...3] = ArraySlice(u24(shortShare.count - 4))
check(invalid(TLSHello.parse(records(shortShare))), "a ServerHello share a byte short: invalid")
var hrrWithKey = serverBody(group: 0x11EC, keyLength: 32, retry: false)
hrrWithKey.replaceSubrange(2..<34, with: retryRandom)
check(invalid(TLSHello.parse(records(handshake(2, hrrWithKey)))), "a retry that carries a key: invalid")
check(invalid(TLSHello.parse(records(handshake(2, Array(serverBody(group: 0x1D).prefix(30)))))), "a ServerHello cut inside its random: invalid")

// MARK: - The observation and its line

func done(_ m: [UInt8]) -> TLSHello.Flight { var f = TLSHello.Flight(); f.add(records(m)); return f }
func done2(_ b: [UInt8]) -> TLSHello.Flight { var f = TLSHello.Flight(); f.add(b); return f }
let both = TLSHello.Observation(done(ch), done(sh))
check(both.isSettled && both.group == 0x11EC && both.isPostQuantum, "both hellos: settled, X25519MLKEM768, post-quantum")
eq(TLSHello.Observation(done(sh), done(ch)), both, "either direction may carry either hello")
eq(TLSHello.logLine(both), "key exchange X25519MLKEM768 (0x11EC, post-quantum hybrid); offered X25519MLKEM768 X25519 P-256 P-384 P-521, shares X25519MLKEM768 X25519; ClientHello \(ch.count) B, ServerHello \(sh.count) B",
   "the line for a hybrid session")
let classical = TLSHello.Observation(done(classic), done(x))
check(classical.group == 0x001D && !classical.isPostQuantum, "X25519: classical")
eq(TLSHello.logLine(classical), "key exchange X25519 (0x001D, classical); offered X25519 P-256, shares X25519; ClientHello \(classic.count) B, ServerHello \(x.count) B",
   "the line for a classical session")
eq(TLSHello.logLine(TLSHello.Observation(done(ch), done(hrr))),
   "key exchange X25519MLKEM768 (0x11EC, post-quantum hybrid) after a HelloRetryRequest; offered X25519MLKEM768 X25519 P-256 P-384 P-521, shares X25519MLKEM768 X25519; ClientHello \(ch.count) B, ServerHello \(hrr.count) B",
   "the line after a retry")
let onlyClient = TLSHello.Observation(done(ch), TLSHello.Flight())
check(!onlyClient.isSettled && onlyClient.group == nil, "a ClientHello alone: not settled yet")
let ended = TLSHello.Observation(done(ch), TLSHello.Flight(), ended: true)
check(ended.isSettled, "a ClientHello alone at the end: settled")
eq(TLSHello.logLine(ended), "key exchange unknown: the connection ended before the ServerHello", "its line")
eq(TLSHello.logLine(TLSHello.Observation(TLSHello.Flight(), TLSHello.Flight(), ended: true)), "key exchange unknown: the connection ended before any hello", "nothing at all")
var alert = TLSHello.Flight(); alert.add([21, 3, 3, 0, 2, 2, 120])
let refused = TLSHello.Observation(done(ch), alert)
check(refused.isSettled && refused.group == nil, "an alert for a ServerHello: settled, no group")
eq(TLSHello.logLine(refused), "key exchange unknown: a record of type 21, not a handshake", "its line")
eq(TLSHello.logLine(TLSHello.Observation(done(ch), done(tls12))), "key exchange unknown: the ServerHello has no key share", "a ServerHello without a share")
let greased = handshake(1, clientBody(groups: [0x2A2A, 0x11EC, 0x001D], shares: [(0x2A2A, 1), (0x11EC, 1216), (0x001D, 32)]))
let greasedObservation = TLSHello.Observation(done(greased), done(sh))
eq(greasedObservation.client?.keyShares, [0x2A2A, 0x11EC, 0x001D], "a GREASE group and share are kept as they came")
eq(TLSHello.logLine(greasedObservation), "key exchange X25519MLKEM768 (0x11EC, post-quantum hybrid); offered X25519MLKEM768 X25519, shares X25519MLKEM768 X25519; ClientHello \(greased.count) B, ServerHello \(sh.count) B",
   "…and left out of the line")
// A line names eight groups of a list at most, however many a hello has, and a door writes twenty lines a minute at most.
let many = handshake(1, clientBody(groups: [0x001D] + Array(0x2000..<0x2000 + 6000), shares: [(0x001D, 32)] + (0..<40).map { (0x3000 + $0, 1) }))
let manyLine = TLSHello.logLine(TLSHello.Observation(done(many), done(x)))
check(manyLine.hasPrefix("key exchange X25519 (0x001D, classical); offered X25519 0x2000 0x2001 0x2002 0x2003 0x2004 0x2005 0x2006 and 5992 more, shares X25519 0x3000")
      && manyLine.contains("0x3006 and 33 more; ClientHello ") && manyLine.count < 300, "6,001 groups, a GREASE among them: the first eight and a count, \(manyLine.count) characters")
let eight = handshake(1, clientBody(groups: Array(0x2000..<0x2008), shares: [(0x001D, 32)]))
check(TLSHello.logLine(TLSHello.Observation(done(eight), done(x))).contains("0x2006 0x2007, shares X25519;"), "eight groups: all of them, nothing counted")
var written = TLSHello.Lines(), said: [String] = []
for i in 0..<500 { if let l = written.take("line \(i)", now: Double(i) * 0.05) { said.append(l) } }      // 500 connections in 25 s
eq(said, (0..<20).map { "line \($0)" }, "500 connections in 25 s: the first twenty lines")
eq(written.take("next", now: 59.9), nil, "…and none within the minute")
eq(written.take("next", now: 60.0), "next; 481 connections before it without a line", "a minute after the first: one more, with how many went without")
eq(written.take("after", now: 60.04), nil, "…and no second until the next of the twenty is a minute old")
eq(written.take("after", now: 60.05), "after; 1 connection before it without a line", "…then that one")
var slow = TLSHello.Lines()
check((0..<200).allSatisfy { slow.take("line \($0)", now: Double($0) * 3.1) == "line \($0)" }, "a connection every 3.1 s: every line, none counted")

check([0x0A0A, 0x1A1A, 0x9A9A, 0xFAFA].allSatisfy { TLSHello.isGrease(UInt16($0)) && TLSHello.name(UInt16($0)) == "GREASE" }
      && ![0x11EC, 0x001D, 0x0A1A, 0x0A0B, 0x1A0A].contains { TLSHello.isGrease(UInt16($0)) }, "GREASE: the sixteen 0x?A?A values, nothing else")
for (g, n, pq) in [(0x11EC, "X25519MLKEM768", true), (0x001D, "X25519", false), (0x0017, "P-256", false), (0x11EB, "SecP256r1MLKEM768", true),
                   (0x11ED, "SecP384r1MLKEM1024", true), (0x6399, "X25519Kyber768Draft00", true), (0x0201, "MLKEM768", true), (0x1234, "0x1234", false)] {
    check(TLSHello.name(UInt16(g)) == n && TLSHello.isPostQuantum(UInt16(g)) == pq, "group 0x\(String(g, radix: 16)): \(n), \(pq ? "post-quantum" : "classical")")
}

// MARK: - Captured from this Mac's TLS (captured.txt: RemoteTLS on both ends, macOS 27.2, 2026-12-20)

let here = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")   // the check's folder
if let text = try? String(contentsOf: here.appendingPathComponent("captured.txt"), encoding: .utf8) {
    var captured: [String: [UInt8]] = [:]
    for line in text.split(separator: "\n") where !line.hasPrefix("#") {
        let parts = line.split(separator: " ", maxSplits: 1)
        if parts.count == 2 { captured[String(parts[0])] = unhex(String(parts[1])) }
    }
    if let c = captured["client"], let s = captured["server"] {
        let o = TLSHello.Observation(done2(c), done2(s))
        check(o.group == 0x11EC && o.server?.isRetry == false && o.client?.offersTLS13 == true
              && o.client?.keyShares.filter { !TLSHello.isGrease($0) } == [0x11EC, 0x001D] && o.client?.keyShares.contains(where: TLSHello.isGrease) == true,
              "captured: a GREASE share, then X25519MLKEM768's and X25519's; the hybrid chosen at once: \(TLSHello.logLine(o))")
        var damaged = 0, parsed = 0
        var rng = SystemRandomNumberGenerator()
        for i in 0..<5000 {
            var b = i % 2 == 0 ? c : s
            for _ in 0..<(1 + i % 4) { b[Int.random(in: 0..<b.count, using: &rng)] = UInt8.random(in: 0...255, using: &rng) }
            if i % 5 == 0 { b = Array(b.prefix(Int.random(in: 0..<b.count, using: &rng))) }
            switch TLSHello.parse(b) { case .done: parsed += 1; case .invalid: damaged += 1; case .needMore: break }
        }
        check(true, "5,000 damaged copies of the captured hellos never trap (\(parsed) still parse, \(damaged) refused)")
    } else { check(false, "captured.txt has a client and a server line") }
} else {
    print("note: no captured.txt beside the check; the captured cases are skipped")
}

// MARK: - KeyExchange: what a person is told (docs/post-quantum-plan.md, step 2)

func exchange(offered: [Int], chose: Int?, failure: String? = nil) -> KeyExchange? {
    let c = TLSHello.ClientHello(groups: offered.map { UInt16($0) }, keyShares: [], offersTLS13: true, size: 1)
    let s = TLSHello.ServerHello(group: chose.map { UInt16($0) }, isRetry: false, version: 0x0304, size: 1)
    return KeyExchange(TLSHello.Observation(client: c, server: s, failure: failure))
}
let hybrid = exchange(offered: [0x2A2A, 0x11EC, 0x001D], chose: 0x11EC)!
let oldDevice = exchange(offered: [0x001D, 0x0017], chose: 0x001D)!           // iOS 17/18's hello
let oldMac = exchange(offered: [0x11EC, 0x001D], chose: 0x001D)!              // macOS 14/15's answer to a new one
check(hybrid.quantumSafe && !oldDevice.quantumSafe && !oldMac.quantumSafe, "quantum-safe by the group chosen alone, never by what was offered")
check(hybrid.deviceOffered && !oldDevice.deviceOffered && oldMac.deviceOffered, "whether the device offered the hybrid, by its own hello")
eq(exchange(offered: [0x11EC], chose: nil), nil, "a ServerHello without a share: not known")
eq(exchange(offered: [0x11EC], chose: 0x11EC, failure: "an alert"), nil, "hellos that did not both pass: not known, whatever was read")
eq(KeyExchange(TLSHello.Observation(client: nil, server: .init(group: 0x11EC, isRetry: false, version: 0x0304, size: 1))), nil, "no ClientHello: not known")
let onMac = KeyExchange.Side.mac(device: "Kitchen iPad", kind: "iPad"), onDevice = KeyExchange.Side.device(mac: "Studio", device: "iPhone")
for system in [14, 26, 27] {
    eq(hybrid.line(onMac, ownSystem: system), "Quantum-safe connection", "the Mac's line, macOS \(system), hybrid")
    eq(hybrid.line(onDevice, ownSystem: system), "Quantum-safe connection", "the device's line, iOS \(system), hybrid")
}
eq(oldDevice.line(onMac, ownSystem: 26), "Encrypted, not quantum-safe: needs iPadOS 26 or later on Kitchen iPad", "the Mac's, an older iPad: its system by its own name")
eq(oldDevice.line(.mac(device: "Pro", kind: "iPhone"), ownSystem: 26), "Encrypted, not quantum-safe: needs iOS 26 or later on Pro", "the Mac's, an older iPhone")
eq(oldMac.line(onMac, ownSystem: 15), "Encrypted, not quantum-safe: needs macOS 26 or later on this Mac", "the Mac's, an older Mac")
eq(oldDevice.line(onMac, ownSystem: 25), "Encrypted, not quantum-safe: needs iPadOS 26 or later on Kitchen iPad and macOS 26 or later on this Mac", "the Mac's, both older")
eq(oldMac.line(onMac, ownSystem: 26), "Encrypted, not quantum-safe", "the Mac's, both new enough and still classical: no system to blame")
eq(oldMac.line(onDevice, ownSystem: 26), "Encrypted, not quantum-safe: needs macOS 26 or later on Studio", "the device's, an older Mac")
eq(oldDevice.line(onDevice, ownSystem: 18), "Encrypted, not quantum-safe: needs iOS 26 or later on this iPhone", "the device's, an older device")
eq(oldDevice.line(.device(mac: "Studio", device: "iPad"), ownSystem: 18), "Encrypted, not quantum-safe: needs iPadOS 26 or later on this iPad", "the device's, an older iPad")
eq(oldDevice.line(onDevice, ownSystem: 27), "Encrypted, not quantum-safe", "the device's, new enough and still classical: no system to blame")
eq(hybrid.statsLine, "Key exchange X25519MLKEM768 \u{00B7} quantum-safe", "Stats for Nerds, hybrid")
eq(oldDevice.statsLine, "Key exchange X25519 \u{00B7} not quantum-safe", "Stats for Nerds, classical")
eq(KeyExchange.kind(model: "iPad14,1", name: "Studio"), "iPad", "an iPad by its model")
eq(KeyExchange.kind(model: "iPhone17,1", name: "Not an iPad"), "iPhone", "an iPhone by its model, whatever its name")
eq(KeyExchange.kind(model: nil, name: "Kitchen iPad"), "iPad", "no model: by its name")
eq(KeyExchange.kind(model: nil, name: "Pro"), "iPhone", "neither says: an iPhone")

// MARK: - ConnectionDetails: the line and the card a tap on it opens (Noah, 2026-12-25)

var calendar = Calendar(identifier: .gregorian)
calendar.timeZone = TimeZone(identifier: "America/New_York")!
let us = Locale(identifier: "en_US")
let noon = calendar.date(from: DateComponents(year: 2026, month: 12, day: 25, hour: 12))!
/// The system's formats put a narrow no-break space before AM.
func plain(_ s: String) -> String { s.replacingOccurrences(of: "\u{202F}", with: " ") }
func card(_ e: KeyExchange, _ side: KeyExchange.Side, own: Int = 27, route: String? = "Wi\u{2011}Fi", ago: Double? = 78 * 60, pairedDays: Double? = 22) -> ConnectionDetails {
    ConnectionDetails(ConnectionFacts(exchange: e, route: route, since: ago.map { noon.addingTimeInterval(-$0) }, pairedAt: pairedDays.map { noon.addingTimeInterval(-$0 * 86_400) }),
                      side: side, ownSystem: own, now: noon, calendar: calendar, locale: us)!
}
func rows(_ d: ConnectionDetails) -> [String] { d.rows.map { plain("\($0.name): \($0.value)") } }
let good = card(hybrid, onDevice)
eq(good.mark, .safe, "the card, quantum-safe: its mark")
eq(good.line, "Quantum-safe connection", "\u{2026}its line"); eq(good.title, "Quantum-safe connection", "\u{2026}its title")
eq([good.me, good.other], ["This iPhone", "Studio"], "\u{2026}its two sides, this one first")
eq(good.sentences, ["A recording of this connection should stay closed, even to a quantum computer.", "The Sill on Studio has no newer key of its own yet."], "\u{2026}what it means")
eq(rows(good), ["Key exchange: X25519MLKEM768", "Identity: From pairing", "Connected: Wi\u{2011}Fi, since 10:42 AM", "Paired: Dec 3"], "\u{2026}its rows")
let old = card(oldDevice, onMac)
eq(old.mark, .lock, "the card, classical: a plain lock")
eq(old.line, oldDevice.line(onMac, ownSystem: 27), "\u{2026}its line is KeyExchange's, with what it needs"); eq(old.title, "Encrypted, not quantum-safe", "\u{2026}its title without")
eq([old.me, old.other], ["This Mac", "Kitchen iPad"], "\u{2026}its two sides, on the Mac")
eq(old.sentences, ["Computers today can\u{2019}t open it. A recording might be opened one day, with a large enough quantum computer.",
                   "Needs iPadOS 26 or later on Kitchen iPad."], "\u{2026}what it means, and what it needs")
eq(rows(old).first, "Key exchange: X25519", "\u{2026}the group that was used")
eq(card(oldMac, onMac).sentences.count, 1, "both new enough and still classical: nothing it needs is said")
eq(card(hybrid, .device(mac: "the Mac", device: "iPad")).other, "The Mac", "a Mac that said no name")
eq(rows(card(hybrid, onDevice, pairedDays: nil)), ["Key exchange: X25519MLKEM768", "Connected: Wi\u{2011}Fi, since 10:42 AM"], "not paired: no identity and no date claimed")
eq(card(hybrid, onDevice, pairedDays: nil).sentences.count, 1, "\u{2026}nor a word on its key")
eq(good.more, nil, "one line alone")
eq(rows(card(hybrid, onDevice, route: "through Tailscale", ago: 59))[2], "Connected: Through Tailscale, just now", "a route in words begins the row; the first minute is just now")
eq(rows(card(hybrid, onDevice, ago: 60))[2], "Connected: Wi\u{2011}Fi, since 11:59 AM", "\u{2026}and no longer")
eq(rows(card(hybrid, onDevice, ago: 86_400))[2], "Connected: Wi\u{2011}Fi, since Dec 24, 12:00 PM", "since another day: with its day")
eq(rows(card(hybrid, onDevice, route: nil))[2], "Connected: Since 10:42 AM", "a route nobody can say")
eq(rows(card(hybrid, onDevice, route: nil, ago: nil)).count, 3, "neither: no row")
eq(rows(card(hybrid, onDevice, pairedDays: 400)).last, "Paired: Nov 20, 2025", "paired in another year")

// How far a handshake got (Reach, issue #572).
do {
    func flight(_ b: [UInt8]) -> TLSHello.Flight { var f = TLSHello.Flight(); f.add(b); return f }
    let whole = flight([22, 3, 1, 0, 4, 2, 0, 0, 0])
    eq(TLSHello.Flight().hello, .none, "no byte passed")
    eq(flight([22, 3, 1]).hello, .some, "the first bytes of a record")
    eq(flight([80, 79, 83, 84, 32]).hello, .some, "bytes that are no TLS")
    eq(whole.hello, .some, "a message that is no hello")
    eq(done(ch).hello, .whole, "a whole ClientHello")
    eq(TLSHello.Reach(heard: done(ch), said: TLSHello.Flight()), .init(heard: .whole, said: .none), "heard whole, nothing said")
    typealias R = TLSHello.Reach
    let order: [R] = [R(), R(said: .some), R(said: .whole), R(heard: .some), R(heard: .some, said: .whole), R(heard: .whole), R(heard: .whole, said: .whole)]
    check(order.indices.allSatisfy { i in order.indices.allSatisfy { j in order[i].isFurther(than: order[j]) == (i > j) } }, "what came back is further than anything said")
}

print(failures == 0 ? "tls-hello (pure): all passed" : "tls-hello (pure): \(failures) FAILED")
exit(failures == 0 ? 0 : 1)
