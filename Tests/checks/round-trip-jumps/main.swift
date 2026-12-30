// When a device's round trips jump again and again (RoundTripJumps), and what the log says of it. Run by run.sh.
import Foundation

var failures = 0
func check(_ ok: Bool, _ what: String) {
    print((ok ? "ok   " : "FAIL ") + what)
    if !ok { failures += 1 }
}
typealias Event = RoundTripJumps.Event
struct Same: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 { state &+= 0x9E37_79B9_7F4A_7C15; var z = state; z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9; z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB; return z ^ (z >> 31) }
}
var random = Same(state: 20_261_230)

/// Windows of two seconds, each a jump or not, told as two reports a second apart: what was said, and at which window (from 1).
func play(_ windows: [Bool], median: Int = 9, high: Int = 96, low: Int = 14, rule: inout RoundTripJumps, from: Double = 1000) -> [(Int, Event)] {
    var said: [(Int, Event)] = []
    for (n, jumps) in windows.enumerated() {
        let t = from + Double(n) * 2
        // The first report of a window closes the one before it.
        if let e = rule.report(median: median, worst: jumps ? high : low, now: t) { said.append((n, e)) }
        if let e = rule.report(median: median, worst: low, now: t + 1) { said.append((n, e)) }
    }
    return said
}
func fresh(_ windows: [Bool], median: Int = 9, high: Int = 96, low: Int = 14) -> [(Int, Event)] {
    var r = RoundTripJumps()
    return play(windows, median: median, high: high, low: low, rule: &r)
}
let on = [Bool](repeating: true, count: 40), off = [Bool](repeating: false, count: 60)
/// `n` in every ten, spread.
func every(_ n: Int, _ count: Int) -> [Bool] { (0..<count).map { ($0 * n) % 10 < n } }

// It begins
let bad = fresh(on)
check(bad.count == 1 && bad[0].0 == 12 && bad[0].1 == .began(jumps: 12, of: 12, worst: 96, usual: 9), "all of them: said once, after 24 s: \(bad)")
check(fresh(off).isEmpty, "none")
func some(_ n: Int) -> [Bool] { (0..<30).map { $0 >= 30 - n } + [false] }
check(fresh(some(12)).map(\.1) == [.began(jumps: 12, of: 30, worst: 96, usual: 9)], "12 of 30: \(fresh(some(12)))")
check(fresh(some(11)).isEmpty, "11 of 30: not yet")
check(fresh(every(5, 100)).count == 1, "every other one, as in the log")
check(fresh(every(3, 300)).isEmpty, "three in ten: not begun")
check(fresh(on, high: 60).count == 1 && fresh(on, high: 59).isEmpty, "60 ms is a jump, 59 is not")
check(fresh(on, median: 20).count == 1 && fresh(on, median: 21).isEmpty, "a link that is slow throughout is another matter")
check(fresh([Bool](repeating: true, count: 12)).isEmpty, "a device's first seconds")

// It ends
var r = RoundTripJumps()
let whole = play(on + off, rule: &r)
check(whole.count == 2 && whole[1].0 == 67 && whole[1].1 == .ended(seconds: 134, jumps: 40, windows: 67), "said once as it ends, with 3 left of the last 30: \(whole)")
check(r.going == nil, "and over")
check(play(on, rule: &r, from: 1200).count == 1, "it can begin again")
// Between the two: neither begun nor ended.
var edge = RoundTripJumps()
let wavering = play(on + every(2, 300), rule: &edge)
check(wavering.count == 1 && edge.going != nil, "two in ten after it began: it goes on, no second line")

// What is no sample
r = RoundTripJumps()
check((0..<80).allSatisfy { r.report(median: 9, worst: nil, now: Double($0)) == nil }, "an older device says no worst one")
check((80..<160).allSatisfy { r.report(median: -1, worst: -1, now: Double($0)) == nil }, "seconds without a pong")
r = RoundTripJumps()
check((0..<80).allSatisfy { r.report(median: -1, worst: 90, now: 400 + Double($0)) == nil } && r.going == nil, "nor a second with a worst one and no usual one, however long")
var gaps = RoundTripJumps()
_ = play([Bool](repeating: true, count: 11), rule: &gaps)
check(play([Bool](repeating: true, count: 11), rule: &gaps, from: 1060).isEmpty, "a pause: what came before says nothing of now")
var near = RoundTripJumps()
_ = play([Bool](repeating: true, count: 11), rule: &near)
check(play([true, true], rule: &near, from: 1022 + 5).count == 1, "a few seconds are no pause")
// Reports of two seconds each, as the log has them: the same.
var slow = RoundTripJumps(), told: [Event] = []
for n in 0..<40 { if let e = slow.report(median: 10, worst: 100, now: 50 + Double(n) * 2.05) { told.append(e) } }
check(told == [.began(jumps: 12, of: 12, worst: 100, usual: 10)], "one report a window: \(told)")
// The jump may be in either of a window's two seconds.
var second = RoundTripJumps(), late: [Event] = []
for n in 0..<26 { for (i, worst) in [14, 96].enumerated() { if let e = second.report(median: 9, worst: worst, now: 3000 + Double(n) * 2 + Double(i)) { late.append(e) } } }
check(late == [.began(jumps: 12, of: 12, worst: 96, usual: 9)], "a jump in a window's second second counts: \(late)")
// After a pause what came before says nothing of now, so it is not over before a full minute has said so.
var paused = RoundTripJumps()
_ = play(on, rule: &paused)
let quiet = play([Bool](repeating: false, count: 29), rule: &paused, from: 1100)
check(quiet.isEmpty && paused.going != nil, "it went on, a pause, then quiet for under a minute: not said to be over: \(quiet)")
let full = play([Bool](repeating: false, count: 3), rule: &paused, from: 1158)
check(full.map(\.1) == [.ended(seconds: 160, jumps: 39, windows: 69)] && paused.going == nil, "and over once the minute is full: \(full)")

// It leaves
check(r.leaves(now: 200) == nil, "nothing went on")
r = RoundTripJumps()
_ = play(on, rule: &r)
check(r.leaves(now: 1100) == .left(seconds: 100, jumps: 39, windows: 39) && r.going == nil, "it left meanwhile")
check(r.leaves(now: 1100) == nil, "said once")

// As in the log: half of the windows with a jump for hours, then 2 in 100, as on Ethernet.
var hours = RoundTripJumps(), events: [Event] = []
let evening = (0..<5400).map { _ in Double.random(in: 0...1, using: &random) < 0.5 } + (0..<5400).map { _ in Double.random(in: 0...1, using: &random) < 0.02 }
events = play(evening, rule: &hours).map(\.1)
if events.count == 2, case .began = events[0], case .ended(let s, let j, let w) = events[1] {
    check(abs(s - 10_800) < 90 && j > w * 4 / 10, "three hours of it: two lines, \(s) s, \(j) of \(w)")
} else { check(false, "three hours of it: \(events)") }

// The words
let mac = RadioState(peerUp: true, packets: 1500, otherAccount: false)
func line(_ e: Event, _ s: RadioState, then: Int? = nil) -> String {
    RoundTripJumps.line(e, device: "iPhone (iPhone19,4)", link: "Wi-Fi (en0)", direct: "off", radio: s, then: then)
}
check(line(.began(jumps: 14, of: 30, worst: 104, usual: 9), mac)
      == "Round trips to iPhone (iPhone19,4) jump: 60 ms or more in 14 of the last 30 stretches of 2 s, up to 104, with 9 the usual. This Mac's end: Wi-Fi (en0). Peer-to-peer Wi-Fi (awdl0): up. Sill's Direct Wireless: off. Sill in another account of this Mac: no.",
      line(.began(jumps: 14, of: 30, worst: 104, usual: 9), mac))
let nothing = line(.began(jumps: 12, of: 30, worst: 60, usual: 9), RadioState(peerUp: nil, packets: nil, otherAccount: nil))
check(nothing.contains("(awdl0): not there.") && nothing.hasSuffix("of this Mac: not known."), nothing)
check(line(.began(jumps: 12, of: 30, worst: 60, usual: 9), RadioState(peerUp: false, packets: 0, otherAccount: true)).contains("(awdl0): down. Sill's Direct Wireless: off. Sill in another account of this Mac: running."), "down, and another Sill")
check(line(.ended(seconds: 104, jumps: 40, windows: 52), mac, then: 1200)
      == "Round trips to iPhone (iPhone19,4) are steady again after 104 s with a jump in 40 of 52 stretches of 2 s. Through awdl0 meanwhile: 300 packets.", line(.ended(seconds: 104, jumps: 40, windows: 52), mac, then: 1200))
check(line(.left(seconds: 104, jumps: 40, windows: 52), mac)
      == "Round trips to iPhone (iPhone19,4) still jumped as it left, after 104 s with a jump in 40 of 52 stretches of 2 s. What went through awdl0 meanwhile is not known.", line(.left(seconds: 104, jumps: 40, windows: 52), mac))
check(line(.ended(seconds: 1, jumps: 1, windows: 1), mac, then: 2000).hasSuffix("is not known."), "a counter that began again")

// With the Mac's channel, and whether AWDL is on (RadioAir): what the log of 2026-12-30 05:23 lacked
let air = RadioAir(channel: .init(number: 101, band: .six, width: 160), peersOn: true)
func with(_ a: RadioAir) -> RadioState { var s = mac; s.air = a; return s }
let told844 = line(.began(jumps: 14, of: 30, worst: 104, usual: 9), with(air))
check(told844 == "Round trips to iPhone (iPhone19,4) jump: 60 ms or more in 14 of the last 30 stretches of 2 s, up to 104, with 9 the usual. This Mac's end: Wi-Fi (en0). Peer-to-peer Wi-Fi (awdl0): up, on. This Mac's Wi-Fi: channel 101, 6 GHz, 160 MHz wide, which the radio leaves for peer-to-peer Wi-Fi. Sill's Direct Wireless: off. Sill in another account of this Mac: no.", told844)
let rests = line(.began(jumps: 14, of: 30, worst: 104, usual: 9), with(RadioAir(channel: air.channel, peersOn: false)))
check(rests.contains("(awdl0): up, off. This Mac's Wi-Fi: channel 101, 6 GHz, 160 MHz wide. Sill's"), rests)
let unsure = line(.began(jumps: 14, of: 30, worst: 104, usual: 9), with(RadioAir()))
check(unsure.contains("(awdl0): up. This Mac's Wi-Fi: no channel. Sill's"), unsure)
check(line(.ended(seconds: 104, jumps: 40, windows: 52), with(RadioAir(channel: air.channel, peersOn: false)), then: 1200).hasSuffix("300 packets. Peer-to-peer Wi-Fi is off.")
      && line(.left(seconds: 104, jumps: 40, windows: 52), with(air), then: 1200).hasSuffix("300 packets. Peer-to-peer Wi-Fi is on."), "whether it is on as they end")

// It goes on now, for what is said on a screen
var now = RoundTripJumps()
_ = play([Bool](repeating: true, count: 11), rule: &now)
check(!now.goesOn(now: 1022), "not begun")
_ = play([true, true], rule: &now, from: 1022)
check(now.goesOn(now: 1026) && now.goesOn(now: 1035) && !now.goesOn(now: 1036), "begun: while the device still says something")

// The real reading
let began = Date(), real = RadioState.now(), took = Date().timeIntervalSince(began)
check(took < 1, "this Mac read in \((took * 1000).rounded()) ms: \(real)")
check(real.otherAccount != nil, "the list of processes was read")
check((real.packets == nil) == (real.peerUp == nil), "awdl0's counters are read where it is there")

print(failures == 0 ? "round-trip-jumps: all passed" : "round-trip-jumps: \(failures) FAILED")
exit(failures == 0 ? 0 : 1)
