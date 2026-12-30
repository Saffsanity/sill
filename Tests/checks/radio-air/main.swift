// Whether the Mac's radio leaves its Wi-Fi channel for peer-to-peer Wi-Fi (RadioAir, PeerWiFi). Run by run.sh.
import Foundation

var failures = 0
func check(_ ok: Bool, _ what: String) {
    print((ok ? "ok   " : "FAIL ") + what)
    if !ok { failures += 1 }
}
typealias Channel = RadioAir.Channel
func on(_ n: Int, _ band: Channel.Band, _ width: Int? = 20) -> Channel { Channel(number: n, band: band, width: width) }

// The channel
check(on(101, .six, 160).leftForPeers == true, "6 GHz: none of AWDL's channels is there (Noah's Mac, 2026-12-30)")
check([1, 5, 37, 149, 233].allSatisfy { on($0, .six, 320).leftForPeers == true && on($0, .six, nil).leftForPeers == true }, "6 GHz: by the band, whatever the number and the width")
check(on(100, .five, 160).leftForPeers == true && on(100, .five, nil).leftForPeers == true, "5 GHz, channel 100: both 44 and 149 are elsewhere")
check(on(149, .five).leftForPeers == nil && on(44, .five).leftForPeers == nil && on(6, .two).leftForPeers == nil, "one of AWDL's own: for some turns it stays, not known for which")
check(on(1, .two).leftForPeers == true && on(11, .two).leftForPeers == true, "2.4 GHz, channels 1 and 11")
// Wide channels hear their neighbours.
check(on(36, .five, 20).leftForPeers == true && on(36, .five, 40).leftForPeers == true && on(36, .five, 80).leftForPeers == nil, "36: 44 is in its 80 MHz, not in its 40")
check(on(48, .five, 40).leftForPeers == nil && on(48, .five, 20).leftForPeers == true, "48: 44 is in its 40 MHz")
check(on(52, .five, 80).leftForPeers == true && on(52, .five, 160).leftForPeers == nil && on(64, .five, 160).leftForPeers == nil, "52 and 64: 44 is in their 160 MHz alone")
check(on(157, .five, 40).leftForPeers == true && on(153, .five, 40).leftForPeers == nil && on(161, .five, 80).leftForPeers == nil, "149 likewise")
check(on(165, .five, 20).leftForPeers == true && on(144, .five, 80).leftForPeers == true, "165 and 144")
check(on(165, .five, 160).leftForPeers == nil && on(177, .five, nil).leftForPeers == nil && on(165, .five, 80).leftForPeers == true, "165 and 177: 149 is in their 160 MHz, counted from 149")
check(on(3, .two, 40).leftForPeers == nil && on(3, .two, 20).leftForPeers == true && on(1, .two, 40).leftForPeers == true && on(10, .two, 40).leftForPeers == nil, "2.4 GHz at 40 MHz: four numbers either way")
check(on(36, .five, nil).leftForPeers == nil && on(60, .five, nil).leftForPeers == nil && on(3, .two, nil).leftForPeers == nil, "a width not known counts as the widest")
check(on(12, .five).leftForPeers == true && on(0, .five, nil).leftForPeers == true, "a number macOS never gives: no crash")

// Both together
let six = on(101, .six, 160)
check(RadioAir(channel: six, peersOn: true).leaves, "on, and elsewhere: it leaves")
check(!RadioAir(channel: six, peersOn: false).leaves && !RadioAir(channel: six, peersOn: nil).leaves, "off, or not known: not said")
check(!RadioAir(channel: nil, peersOn: true).leaves && !RadioAir(channel: on(149, .five), peersOn: true).leaves, "no channel, or one that may be AWDL's: not said")
check(!RadioAir().leaves && RadioAir().counters.isEmpty, "nothing known: nothing said")
check(RadioAir(channel: six, peersOn: true).counters == ["wifi.ch": 101, "wifi.GHz": 6, "wifi.awdl": 1], "the second's counters: \(RadioAir(channel: six, peersOn: true).counters)")
check(RadioAir(channel: on(6, .two), peersOn: false).counters == ["wifi.ch": 6, "wifi.GHz": 2, "wifi.awdl": 0] && RadioAir(channel: six).counters["wifi.awdl"] == nil, "2.4 GHz, off; not known: left out")
check(RadioAir(channel: six, peersOn: true).words == "This Mac's Wi-Fi: channel 101, 6 GHz, 160 MHz wide, which the radio leaves for peer-to-peer Wi-Fi.", RadioAir(channel: six, peersOn: true).words)
check(RadioAir(channel: on(11, .two, nil), peersOn: false).words == "This Mac's Wi-Fi: channel 11, 2.4 GHz." && RadioAir(peersOn: true).words == "This Mac's Wi-Fi: no channel.", RadioAir(channel: on(11, .two, nil), peersOn: false).words)

// AWDL on and off, as on 2026-12-30 (macOS's log): on 05:23:09 to 05:24:12, on 05:24:19 to 05:26:12
var p = PeerWiFi(sent: 100)
p.look(sent: 100, now: 0)
check(p.on == nil, "since it began it neither sent nor went off: not known")
p.look(sent: 102, now: 9)
check(p.on == true, "it sent: on")
p.look(sent: 102, now: 60)
check(p.on == true, "and stays on while it sends nothing")
p.off(now: 72)
check(p.on == false, "its address changed: off")
p.look(sent: 103, now: 73); p.look(sent: 104, now: 75)
check(p.on == false, "what it sends 3 s after it went off is of what was, looked at twice meanwhile")
p.look(sent: 104, now: 77)
p.look(sent: 104, now: 79)
check(p.on == false, "settled: off")
p.look(sent: 105, now: 79.5)
check(p.on == true, "on again")
p.off(now: 192); p.off(now: 192.01)
check(p.on == false, "macOS says the end twice")
p.look(sent: 110, now: 197.1); p.look(sent: 110, now: 900)
check(p.on == false, "off for good")
var late = PeerWiFi(sent: 500)
late.look(sent: 500, now: 1); late.off(now: 30); late.look(sent: 501, now: 35.1); late.look(sent: 501, now: 36)
check(late.on == false, "a watch that began while it was on: not known, then off")
var made = PeerWiFi(sent: 500)
made.look(sent: 501, now: 1); made.look(sent: 3, now: 2)
check(made.on == nil, "fewer than before: another interface, not known")
made.look(sent: 4, now: 3)
check(made.on == true, "and counted from there")
var none = PeerWiFi(sent: nil)
none.look(sent: nil, now: 1)
check(none.on == nil, "a Mac without awdl0")
none.look(sent: 7, now: 2); none.look(sent: 8, now: 3)
check(none.on == true, "one that comes later")
none.look(sent: nil, now: 4)
check(none.on == nil, "and goes")

// The real reading: nothing asked for, nothing turned on
let began = Date(), sent = RadioWatch.sent(), took = Date().timeIntervalSince(began)
check(took < 0.1, "awdl0's count in \(Int(took * 1_000_000)) µs: \(sent.map(String.init) ?? "no awdl0")")
if sent != nil {
    let ask = Process(), pipe = Pipe()
    ask.executableURL = URL(fileURLWithPath: "/usr/sbin/netstat"); ask.arguments = ["-I", "awdl0", "-n"]; ask.standardOutput = pipe
    try! ask.run()
    let text = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    ask.waitUntilExit()
    let columns = text.split(separator: "\n").dropFirst().first?.split(separator: " ").map(String.init) ?? []
    // Name Mtu Network Address Ipkts Ierrs Opkts Oerrs Coll
    let theirs = columns.count >= 7 ? Int(columns[columns.count - 3]) : nil, after = RadioWatch.sent()
    check(theirs.map { $0 >= sent! && $0 <= after! } == true, "the same as netstat's: \(theirs.map(String.init) ?? text)")
}
let watch = RadioWatch()
watch.start()
Thread.sleep(forTimeInterval: 0.5)
let seen = watch.look()
check(seen.channel == RadioWatch.channel(), "this Mac: \(seen.words) AWDL: \(seen.peersOn.map { $0 ? "on" : "off" } ?? "not known yet")")

print(failures == 0 ? "radio-air: all passed" : "radio-air: \(failures) FAILED")
exit(failures == 0 ? 0 : 1)
