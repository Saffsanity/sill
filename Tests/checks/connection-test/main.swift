// Connection Test's rules on their own (docs/connection-test-plan.md): the verdicts' limits, the weak spot, the advice, what is
// skipped and why, the words, the way drawn, the copied text's privacy, the burst's speed, the Mac's turn (one test at a time,
// in order, held to its bytes and seconds) and the messages.
import Foundation

typealias T = ConnectionTest
typealias W = ConnectionTest.Words
typealias V = ConnectionTest.Viewer
var fails = 0, passes = 0
func check(_ name: String, _ ok: Bool, _ got: @autoclosure () -> Any = "") {
    if ok { passes += 1 } else { fails += 1; print("FAIL", name, got()) }
}

// MARK: A good test at home, as the mockup has it

func trips(_ middle: Double, _ most: Double, _ worst: Double, _ jitter: Double = 0.8, sent: Int = 20, lost: Int = 0) -> T.Trips {
    T.Trips(middle: middle, most: most, worst: worst, jitter: jitter, sent: sent, lost: lost)
}
let good: T.Report = {
    var r = T.Report(at: 1_798_000_000)
    r.device.link = "wifi"; r.device.wifi = 6; r.device.quality = "good"; r.device.router = trips(3.1, 5, 8)
    r.device.lowPower = false; r.device.heat = "normal"; r.device.online = true
    r.device.model = "iPhone19,4"; r.device.system = "27.2"; r.device.app = "0.8.0 (1)"
    var m = T.Side()
    m.link = "ethernet"; m.speed = 1000; m.router = trips(0.8, 1, 1.4); m.directWireless = false; m.firewall = "allows"; m.wifiOn = true
    m.lowPower = false; m.heat = "normal"; m.online = true; m.model = "Mac16,10"; m.system = "27.3"; m.app = "0.8.0 (41)"
    r.mac = m
    r.between.trips = trips(4.2, 6, 9.1, sent: 50); r.between.busy = trips(5, 9, 11.7, sent: 32)
    r.between.down = 412; r.between.up = 365; r.between.resent = 0.1; r.between.away = false
    r.picture.width = 2804; r.picture.height = 1700; r.picture.fps = 120; r.picture.mbps = 80; r.picture.bitrate = 40_000_000
    r.picture.sent = 120; r.picture.shown = 119.9; r.picture.encodeMs = 3.1; r.picture.encodeMaxMs = 5.6; r.picture.encoded = 120; r.picture.arrived = 119.9
    r.picture.toScreen = 19; r.picture.give = 2; r.picture.lead = 8
    return r
}()
func with(_ change: (inout T.Report) -> Void) -> T.Report { var r = good; change(&r); return r }
let phone = V.device("iPhone", mac: "Mac mini"), macs = V.mac(device: "Kitchen iPhone", kind: "iPhone")

check("a good test is good, whole, nobody's fault", T.overall(good) == T.Overall(verdict: .good, weak: nil, partly: false), T.overall(good) as Any)
check("every part good", T.Part.allCases.allSatisfy { T.verdict($0, good) == .good }, T.Part.allCases.map { T.verdict($0, good) as Any })
check("its headline and answer", W.headline(good) == "Good" && W.answer(good, phone) == "Carries Pro at 120 fps with plenty to spare.", W.answer(good, phone))
check("no advice", W.advice(good, phone).isEmpty && W.missing(good, phone) == nil)
let lines = T.Part.allCases.map { W.line($0, good, phone) }
check("its five lines", lines == ["Wi\u{2011}Fi 6, good link · router in 3 ms", "Ethernet, 1 Gb/s · router in 0.8 ms", "4 ms round trip · 412 Mbps here, 365 back",
      "120 of 120 fps shown · 19 ms to this screen", "Both are online, iOS and macOS say. At home, Sill doesn’t use it."], lines)
check("the parts' names, on either machine", T.Part.allCases.map { W.part($0, phone) } == ["This iPhone", "Mac mini", "Between Them", "The Picture", "Internet"]
      && W.part(.device, macs) == "Kitchen iPhone" && W.part(.mac, macs) == "This Mac")
check("the way between them, on the Mac", W.line(.between, good, macs) == "4 ms round trip · 412 Mbps to Kitchen iPhone, 365 back")
check("the way drawn", W.way(good) == W.Way(middle: .router, legs: [.init(words: "3 ms", verdict: .good), .init(words: "0.8 ms", verdict: .good)]), W.way(good) as Any)

// MARK: Limits, each just inside and just past

func between(_ middle: Double, away: Bool = false, lost: Int = 0) -> T.Verdict? {
    T.verdict(.between, with { $0.between.trips = trips(middle, middle, middle, sent: 50, lost: lost); $0.between.busy = $0.between.trips; $0.between.away = away; $0.between.down = 4000 })
}
check("a round trip at home: 10 and 30 ms", between(10) == .good && between(10.1) == .fair && between(30) == .fair && between(30.1) == .poor)
check("away: 40 and 90 ms", between(40, away: true) == .good && between(40.1, away: true) == .fair && between(90, away: true) == .fair && between(90.1, away: true) == .poor)
check("round trips lost: 1 and 5 of 50", between(4, lost: 1) == .good && between(4, lost: 2) == .fair && between(4, lost: 5) == .fair && between(4, lost: 6) == .poor)
/// Pro at 120 fps, which needs 80 Mbps, by what gets through: with frames lost on the way, or with no picture measured.
func speed(_ down: Double, lost: Bool = true) -> T.Verdict? { T.verdict(.between, with { $0.between.down = down
    if lost { $0.picture.arrived = 80; $0.picture.shown = 80 } else { $0.picture.sent = nil; $0.picture.shown = nil } }) }
func jumpy(_ most: Double, away: Bool = false) -> T.Verdict? { T.verdict(.between, with { $0.between.trips = trips(6, most, most, sent: 50); $0.between.busy = $0.between.trips; $0.between.away = away; $0.between.down = 4000 }) }
check("round trips that jump: 25 and 60 ms for nine in ten, 90 and 180 away", jumpy(25) == .good && jumpy(26) == .fair && jumpy(60) == .fair && jumpy(61) == .poor
      && jumpy(90, away: true) == .good && jumpy(91, away: true) == .fair && jumpy(181, away: true) == .poor)
let jumps = with { $0.between.trips = trips(6, 80, 140, sent: 50); $0.between.busy = trips(7, 82, 150, sent: 40) }
check("and said", W.answer(jumps, phone) == "Round trips jump between 6 ms and 150 ms, so motion may stutter.", W.answer(jumps, phone))
let dozes = with { $0 = jumps; $0.between.busy = good.between.busy }
check("they jump only while nothing moves: no trouble, a figure still", T.verdict(.between, dozes) == .good && W.advice(dozes, phone).isEmpty && W.line(.between, dozes, phone) == "6 ms round trip · 412 Mbps here, 365 back"
      && W.copyText(dozes, when: "").contains("Round trip: 6.0 ms, worst 140.0"), W.line(.between, dozes, phone))
check("with no picture measured they are all there is", T.verdict(.between, with { $0 = dozes; $0.picture.sent = nil; $0.picture.shown = nil }) == .poor)
check("long while still, quick while it moves: long, and no worst under it", W.line(.between, with { $0.between.trips = trips(26, 30, 40, sent: 50) }, phone).hasPrefix("26 ms round trip, worst 26 · "))
check("one of the 38 while it moved still under way: not lost", T.verdict(.between, with { $0.between.busy = trips(5, 9, 12, sent: 38, lost: 1) }) == .good
      && T.verdict(.between, with { $0.between.busy = trips(5, 9, 12, sent: 38, lost: 2) }) == .fair
      && W.answer(with { $0.between.busy = trips(5, 9, 12, sent: 38, lost: 2) }, phone) == "2 of 38 round trips never came back.")
check("the speed with frames lost on the way: under half of it needed is good, up to 70% fair", speed(161) == .good && speed(160) == .fair && speed(114.3) == .fair && speed(114.2) == .poor)
check("with no picture measured: up to 70% is good, all of it fair", speed(114.3, lost: false) == .good && speed(114.2, lost: false) == .fair && speed(80, lost: false) == .fair && speed(79.9, lost: false) == .poor)
check("a picture that came whole: never the speed", [500.0, 160, 114, 81, 61].allSatisfy { d in let r = with { $0.between.down = d }
    return T.overall(r) == T.Overall(verdict: .good, weak: nil, partly: false) && W.advice(r, phone).isEmpty })
check("nor where the Mac or the screen loses the frames", T.verdict(.between, with { $0.between.down = 100; $0.picture.encoded = 60; $0.picture.arrived = 60; $0.picture.shown = 60 }) == .good
      && T.verdict(.between, with { $0.between.down = 100; $0.picture.shown = 60 }) == .good)
check("little room is a quiet line under Good", W.answer(with { $0.between.down = 100 }, phone) == "Carries Pro at 120 fps, which uses 80 of the 100 Mbps that get through."
      && W.answer(with { $0.between.down = 170 }, phone) == "Carries Pro at 120 fps." && W.answer(with { $0.between.down = 61 }, phone) == "Every frame came, though Pro at 120 fps can use 80 Mbps, and 61 get through.",
      [W.answer(with { $0.between.down = 100 }, phone), W.answer(with { $0.between.down = 61 }, phone)])
check("and under a lesser word the speed is no good news", W.answer(with { $0.between.down = 100; $0.picture.sent = nil; $0.picture.shown = nil }, phone) == "Pro at 120 fps needs 80 Mbps of the 100 that get through, which leaves little to spare.",
      W.answer(with { $0.between.down = 100; $0.picture.sent = nil; $0.picture.shown = nil }, phone))
// What a router's pings, a signal and iOS's word are judged beside: a way between the two that costs something.
let long = trips(15, 20, 25, sent: 50)
func router(_ middle: Double, _ most: Double, lost: Int = 0) -> T.Verdict? { T.verdict(.mac, with { $0.mac?.router = trips(middle, most, most, lost: lost); $0.between.trips = long }) }
check("the router: 10 and 30 ms", router(10, 10) == .good && router(10.1, 11) == .fair && router(30, 30) == .fair && router(30.1, 31) == .poor)
check("the router's ninth of ten: 25 and 60 ms (Direct Wireless: 48 of a quick 4)", router(4, 25) == .good && router(4, 48) == .fair && router(4, 60) == .fair && router(4, 61) == .poor)
check("pings lost: 1 and 3 of 20", router(1, 1, lost: 1) == .good && router(1, 1, lost: 2) == .fair && router(1, 1, lost: 3) == .fair && router(1, 1, lost: 4) == .poor)
func signal(_ s: Int, link: String = "wifi") -> T.Verdict? { T.verdict(.mac, with { $0.mac?.link = link; $0.mac?.signal = s; $0.between.trips = long }) }
check("the signal: -67 and -75 dBm, on Wi-Fi alone", signal(-67) == .good && signal(-68) == .fair && signal(-75) == .fair && signal(-76) == .poor && signal(-90, link: "ethernet") == .good)
func quality(_ q: String?) -> T.Verdict? { T.verdict(.device, with { $0.device.quality = q; $0.between.trips = long }) }
check("iOS's own word", quality("good") == .good && quality("moderate") == .fair && quality("minimal") == .poor && quality(nil) == .good && quality("splendid") == .good)
func heat(_ h: String) -> T.Verdict? { T.verdict(.device, with { $0.device.heat = h; $0.picture.shown = 60 }) }
check("heat", heat("normal") == .good && heat("fair") == .good && heat("serious") == .fair && heat("critical") == .poor)
func shown(_ s: Double) -> T.Verdict? { T.verdict(.picture, with { $0.picture.sent = 100; $0.picture.shown = s }) }
check("the picture: 97 and 90 in 100", shown(97) == .good && shown(96.9) == .fair && shown(90) == .fair && shown(89.9) == .poor)
check("a firewall that keeps devices out", T.verdict(.mac, with { $0.mac?.firewall = "blocks" }) == .poor)

// MARK: What is not known is not judged

let silent = with { $0.mac?.router = nil; $0.mac?.routerSilent = true }
check("a router that answers no ping: not judged, and said", T.verdict(.mac, silent) == .good && W.line(.mac, silent, phone) == "Ethernet, 1 Gb/s · the router doesn’t answer pings", W.line(.mac, silent, phone))
var blank = T.Report(at: 0)
check("nothing measured: nothing judged", T.overall(blank) == nil && W.headline(blank) == "Nothing Tested" && T.Part.allCases.allSatisfy { T.verdict($0, blank) == nil })
check("a figure not known is no row", !W.figures(blank, phone).flatMap(\.rows).contains { $0.value.contains("nil") || $0.value.contains("Optional") } && W.figures(blank, phone).isEmpty)
check("no trips of none", T.Trips([], sent: 20) == nil)
check("trips from samples", T.Trips([4, 6, 5, 30], sent: 5) == T.Trips(middle: 5.5, most: 30, worst: 30, jitter: 9.3, sent: 5, lost: 1), T.Trips([4, 6, 5, 30], sent: 5) as Any)
check("the ninth of ten", T.Trips((1...20).map(Double.init), sent: 20)?.most == 18)

// MARK: The weak spot

let weak = with {
    $0.mac?.link = "wifi"; $0.mac?.speed = nil; $0.mac?.band = "5"; $0.mac?.signal = -78; $0.mac?.router = trips(22, 90, 140); $0.mac?.directWireless = true
    $0.between.trips = trips(26, 90, 148, sent: 50); $0.between.busy = trips(27, 88, 148, sent: 40); $0.between.down = 61; $0.between.up = 48; $0.picture.shown = 91; $0.picture.arrived = 91
}
check("the Mac's Wi-Fi is to blame, not what suffers from it", T.overall(weak) == T.Overall(verdict: .poor, weak: .mac, partly: false), T.overall(weak) as Any)
check("and said", W.headline(weak) == "Poor" && W.answer(weak, phone) == "Mac mini’s Wi\u{2011}Fi is the weak spot." && W.answer(weak, macs) == "This Mac’s Wi\u{2011}Fi is the weak spot.")
check("a verdict's word is one word in English, whatever it is said of",
      [(T.Verdict.good, "Good"), (.fair, "Fair"), (.poor, "Poor")].allSatisfy { v, word in
          W.word(v) == word && T.Part.allCases.allSatisfy { W.word(v, of: $0) == word }
      } && T.Part.allCases.allSatisfy { W.word(nil, of: $0) == "Skipped" })
check("its lines", W.line(.mac, weak, phone) == "5 GHz Wi\u{2011}Fi, weak signal · router in 22 ms, worst 140"
      && W.line(.between, weak, phone) == "26 ms round trip, worst 148 · 61 Mbps here, 48 back" && W.line(.picture, weak, phone) == "91 of 120 fps shown · 19 ms to this screen",
      [W.line(.mac, weak, phone), W.line(.between, weak, phone)])
let todo = W.advice(weak, phone)
check("what to do: three things, the first the one that helps most", todo == ["Plug Mac mini into the router with a cable, or move it closer.",
      "Turn off Direct Wireless Connection. It takes Mac mini off its Wi\u{2011}Fi for moments.",
      "Until then, choose Balanced: Pro at 120 fps needs 80 Mbps, and 61 get through."], todo)
let both = with { $0.device.router = trips(40, 80, 90); $0.mac?.router = trips(35, 70, 90); $0.between.trips = trips(75, 90, 99, sent: 50) }
check("both far from the router: the farther one", T.overall(both)?.weak == .device && T.overall(with { $0 = both; $0.device.router = trips(35, 70, 90); $0.mac?.router = trips(40, 80, 90) })?.weak == .mac)
let far = with { $0.device.router = trips(20, 40, 70); $0.between.trips = trips(21, 42, 71, sent: 50) }
check("the device's: move closer", W.answer(far, phone) == "This iPhone’s Wi\u{2011}Fi is the weak spot." && W.advice(far, phone) == ["Move this iPhone closer to the router."], W.advice(far, phone))
let slow = with { $0.between.down = 61; $0.picture.arrived = 80; $0.picture.shown = 80 }
check("the way between: what it needs and what gets through", W.answer(slow, phone) == "Pro at 120 fps needs 80 Mbps, and 61 get through."
      && W.advice(slow, phone) == ["Choose Balanced: Pro at 120 fps needs 80 Mbps, and 61 get through."], W.advice(slow, phone))
check("Direct Wireless costs nothing on Ethernet", !T.directWirelessCosts(with { $0.mac?.directWireless = true; $0.between.trips = long }) && T.directWirelessCosts(weak))
// The Mac's radio on other channels for peer-to-peer Wi-Fi (RadioAir, 2026-12-30): said only while the Mac reads it of itself and this
// test's own figures cost something.
let leaving = with { $0.mac?.link = "wifi"; $0.mac?.speed = nil; $0.mac?.band = "6"; $0.mac?.channel = 101; $0.mac?.signal = -50; $0.mac?.radioLeaves = true
    $0.mac?.router = trips(3, 70, 96); $0.between.trips = trips(9, 70, 104, sent: 50); $0.between.busy = trips(9, 80, 104, sent: 40) }
let leaves = "Mac mini’s Wi\u{2011}Fi keeps leaving your network for a moment to look for Apple devices nearby, like AirDrop does, so the picture can stutter. Plug the Mac into Ethernet or use the USB cable, and it won’t matter."
check("the radio leaves: said, and nothing that would not help", W.advice(leaving, phone) == [leaves], W.advice(leaving, phone))
check("in Sill for Mac, of this Mac", W.advice(leaving, macs) == ["This Mac" + leaves.dropFirst("Mac mini".count)] && W.copyText(leaving, when: "").contains("What to do:\nMac’s Wi\u{2011}Fi keeps"), W.advice(leaving, macs))
check("a Mac whose router answers no ping: the same", W.advice(with { $0 = leaving; $0.mac?.router = nil }, phone) == [leaves], W.advice(with { $0 = leaving; $0.mac?.router = nil }, phone))
check("not read of the Mac: not said", !W.advice(with { $0 = leaving; $0.mac?.radioLeaves = nil }, phone).isEmpty && !W.advice(with { $0 = leaving; $0.mac?.radioLeaves = nil }, phone).contains(leaves)
      && !W.advice(with { $0 = leaving; $0.mac?.radioLeaves = false }, phone).contains(leaves))
check("nothing in the test shows it: not said", W.advice(with { $0.mac?.link = "wifi"; $0.mac?.radioLeaves = true }, phone).isEmpty)
check("on Ethernet or away: not said", !T.radioLeavesCosts(with { $0 = leaving; $0.mac?.link = "ethernet" }) && !T.radioLeavesCosts(with { $0 = leaving; $0.between.away = true; $0.between.trips = trips(9, 300, 400, sent: 50) }))
check("Direct Wireless, which a person can turn off, comes first and alone", W.advice(with { $0 = leaving; $0.mac?.directWireless = true }, phone).allSatisfy { $0 != leaves })
check("frames lost on the way are a cost too", T.radioLeavesCosts(with { $0 = leaving; $0.mac?.router = nil; $0.between.trips = trips(4, 5, 6, sent: 50); $0.between.busy = trips(4, 5, 6, sent: 40); $0.picture.arrived = 80; $0.picture.shown = 80 }))
check("a weak signal beside it is still said", W.advice(with { $0 = leaving; $0.mac?.signal = -80; $0.mac?.router = nil }, phone).prefix(2) == [leaves, "Plug Mac mini into the router with a cable, or move it closer."], W.advice(with { $0 = leaving; $0.mac?.signal = -80; $0.mac?.router = nil }, phone))
check("an older Sill skips it, and a report keeps it", Wire.decode(T.Side.self, from: Wire.encode(leaving.mac!))?.radioLeaves == true && !String(decoding: Wire.encode(good.mac!), as: UTF8.self).contains("radioLeaves"))
check("nor is it named where all is well", W.advice(with { $0.mac?.link = "wifi"; $0.mac?.directWireless = true }, phone).isEmpty)
let low = with { $0.picture.bitrate = 4_000_000; $0.picture.mbps = 4; $0.picture.fps = 60; $0.between.down = 5; $0.picture.arrived = 80; $0.picture.shown = 80 }
check("nothing lower than Low", T.fits(low) == nil && W.advice(low, phone).first?.hasPrefix("Use the USB cable") == true, W.advice(low, phone))
let fast = with { $0.picture.bitrate = 4_000_000; $0.picture.mbps = 8; $0.between.down = 10; $0.picture.arrived = 80; $0.picture.shown = 80 }
check("then 60 fps first", W.advice(fast, phone).first?.hasPrefix("Choose 60 fps: ") == true)
// 80 fps (2026-12-27; 90 before), from a Mac that takes it: only where the test's own figures say it would do.
let phone80 = V.device("iPhone", mac: "Mac mini", frameRates: SettingsChoices.maxFPS)
check("80 fps where that fits the link: 5.3 of the 7 Mbps there are at most", W.advice(fast, phone80).first?.hasPrefix("Choose 80 fps: Low at 120 fps needs 8 Mbps") == true, W.advice(fast, phone80))
let faster = with { $0.picture.bitrate = 4_000_000; $0.picture.mbps = 8; $0.between.down = 7.4; $0.picture.arrived = 80; $0.picture.shown = 80 }
check("…else 60", W.advice(faster, phone80).first?.hasPrefix("Choose 60 fps: ") == true && T.rateThatFits(fast, of: [30, 60, 120]) == 60, W.advice(faster, phone80))
check("a lower quality still comes first", W.advice(slow, phone80) == W.advice(slow, phone))
check("a quality that fits: at most 70% of what gets through, never a higher one", T.fits(slow) == .balanced && T.fits(good) == .high
      && T.fits(with { $0.between.down = 71.5 }) == .high && T.fits(with { $0.between.down = 71.3 }) == .balanced)
let encoder = with { $0.picture.shown = 60; $0.picture.arrived = 60; $0.picture.encoded = 60; $0.picture.encodeMs = 15.2 }
check("an encoder too slow", W.answer(encoder, phone) == "Only 60 of 120 frames a second reach the screen."
      && W.advice(encoder, phone) == ["Choose Standard resolution, or turn on Prioritize Encoding Speed: Mac mini keeps up with 60 of 120 frames a second."], W.advice(encoder, phone))
check("frames that arrived, where the device can't say what it showed", W.answer(with { $0.picture.shown = 60; $0.picture.arrived = 60; $0.picture.encoded = 60; $0.picture.arrivedOnly = true }, phone)
      == "Only 60 of 120 frames a second arrive.")
let eighty = with { $0.picture.shown = 96; $0.picture.arrived = 96; $0.picture.encoded = 96; $0.picture.encodeMs = 10.4 }
check("an encoder too slow for 120 that holds 80", W.advice(eighty, phone80) == ["Choose 80 fps, or Standard resolution: Mac mini keeps up with 96 of 120 frames a second."]
      && W.advice(with { $0 = eighty; $0.picture.standard = true }, phone80) == ["Choose 80 fps: Mac mini keeps up with 96 of 120 frames a second."], W.advice(eighty, phone80))
check("…from a Mac without 80: as before", W.advice(eighty, phone).first?.hasPrefix("Choose Standard resolution, or turn on") == true)
check("…one too slow for 80: as before", W.advice(encoder, phone80) == W.advice(encoder, phone))
check("the edge: 1000 / 80 ms", T.rateTheEncoderHolds(with { $0.picture.encodeMs = 12.5 }, of: SettingsChoices.maxFPS) == 80
      && T.rateTheEncoderHolds(with { $0.picture.encodeMs = 12.6 }, of: SettingsChoices.maxFPS) == nil)
check("nor one it did not keep up with, however quick a frame", T.rateTheEncoderHolds(with { $0.picture.encodeMs = 10.4; $0.picture.encoded = 60 }, of: SettingsChoices.maxFPS) == nil)
check("at 80 already, no 80 again", W.advice(with { $0.picture.fps = 80; $0.picture.sent = 80; $0.picture.encoded = 65; $0.picture.arrived = 65; $0.picture.shown = 65; $0.picture.encodeMs = 14 }, phone80).first?.hasPrefix("Choose Standard") == true
      && T.rateTheEncoderHolds(with { $0.picture.fps = 80; $0.picture.encodeMs = 10 }, of: SettingsChoices.maxFPS) == nil)
check("the copied text and the Mac say the same", W.copyText(eighty, when: "", frameRates: SettingsChoices.maxFPS).contains("Choose 80 fps, or Standard resolution: the Mac keeps up with 96 of 120")
      && !W.copyText(eighty, when: "").contains("80 fps") && W.advice(eighty, V.mac(device: "Kitchen iPhone", kind: "iPhone", frameRates: SettingsChoices.maxFPS)).first?.hasPrefix("Choose 80 fps") == true)
check("Low Power Mode is named only where the picture suffers", W.advice(with { $0.device.lowPower = true }, phone).isEmpty
      && W.advice(with { $0.device.lowPower = true; $0.picture.shown = 60 }, phone) == ["Turn off Low Power Mode on this iPhone."])
check("hot", W.answer(with { $0.device.heat = "critical"; $0.picture.shown = 60 }, phone) == "This iPhone is hot, which slows it down.")

// MARK: Noah's first runs (2026-12-24, his iPhone Duo and a Mac14,9): each said Poor or Fair; none was

/// What the Mac's log and the device counted, a second a row: (closed at, frames, ms a frame, the longest). The first ones are
/// each run's own; the picture ended after 2 s then. The steady ones are the same Mac's after them: 119 a second at 7.2 ms at
/// 2804×1700 (00:04:11), and at 1958×1224 the UFO test's half a minute later.
typealias Row = (Double, Double, Double, Double)
let steadyRetina: [Row] = (0..<6).map { (2.75 + Double($0), [119, 120, 119, 118, 119, 122][$0], 7.2, 7.8) }
let steadyUFO: [Row] = [(2.76, 119, 7.0, 7.4), (3.75, 119, 7.0, 7.5), (4.74, 119, 7.0, 7.5), (5.76, 116, 6.9, 7.4), (6.75, 119, 7.1, 8.9), (7.77, 122, 7.3, 9.2)]
func run(width: Int, height: Int, quality: String, trip: Double, down: Double, _ rows: [Row], length: Double = 8) -> T.Report {
    with {
        $0.device.quality = quality; $0.device.app = "0.7.1 (4)"; $0.device.router = trips(3.7, 4.5, 5.6); $0.mac?.app = "0.7.1 (3197)"; $0.mac?.router = trips(1, 1.3, 1.4)
        $0.between.trips = trips(trip, 7.1, 10.4, 1.4, sent: 50); $0.between.down = down; $0.between.up = 531; $0.between.resent = 0.2
        var p = T.Picture(); p.width = width; p.height = height; p.fps = 120; p.mbps = 300; p.bitrate = 150_000_000; p.sent = 120
        let seconds = rows.map { T.Second(at: $0.0, frames: $0.1, ms: $0.2, worstMs: $0.3) }
        T.encoder(seconds, length: length, into: &p)
        $0.pictureSkip = T.frames(arrived: seconds, shown: nil, length: length, into: &p)?.rawValue
        $0.picture = p
    }
}
let first: [Row] = [(0.5, 24, 23.2, 25.1), (1.5, 49, 20.7, 23.1)], second: [Row] = [(1.05, 52, 19.1, 33.7)], third: [Row] = [(0.45, 22, 23, 25), (1.45, 45, 22.4, 28.2)]
let fourth: [Row] = [(0.75, 70, 12.4, 14.7), (1.75, 96, 10.2, 36.4)]
let runs: [(String, T.Report)] = [
    ("the first", run(width: 2804, height: 1700, quality: "moderate", trip: 5.9, down: 621, first + steadyRetina)),
    ("the second", run(width: 2804, height: 1700, quality: "good", trip: 6, down: 640, second + [(2.05, 119, 7.2, 7.8)] + steadyRetina.dropFirst())),
    ("the third", run(width: 2804, height: 1700, quality: "good", trip: 6, down: 640, third + steadyRetina)),
    ("the fourth", run(width: 1958, height: 1224, quality: "good", trip: 6, down: 848.2, fourth + steadyUFO)),
]
for (name, r) in runs {
    check("\(name) run: Good, and nothing to do", T.overall(r) == T.Overall(verdict: .good, weak: nil, partly: false) && W.advice(r, phone).isEmpty && W.answer(r, phone).hasPrefix("Carries Extreme at 120 fps"),
          [T.overall(r) as Any, W.advice(r, phone), W.answer(r, phone)])
    check("\(name) run: the encoder's steady time, not its first", (r.picture.encodeMs ?? 0) < 7.4 && (r.picture.encoded ?? 0) >= 119 && (r.picture.encodeMaxMs ?? 99) < 10, r.picture)
}
let duo = runs[3].1
check("the first second is told, apart", duo.picture.first == 96 && duo.picture.firstMs == 10.2 && W.line(.picture, duo, phone) == "119 of 120 fps arrived · 96 fps in the first second"
      && W.copyText(duo, when: "").contains("First second: 96.0 fps, 10.2 ms a frame\n") && W.copyText(duo, when: "").contains("Encoder: 7.1 ms a frame, worst 9.2\n"), W.copyText(duo, when: ""))
check("both with their builds", W.copyText(duo, when: "").contains("Sill: 0.7.1 (4)\n") && W.copyText(duo, when: "").contains("Sill: 0.7.1 (3197)\n"))
check("iOS's Moderate alone earns no line, and is a figure still", W.advice(runs[0].1, phone).isEmpty && T.verdict(.device, runs[0].1) == .good
      && W.line(.device, runs[0].1, phone) == "Wi\u{2011}Fi 6 · router in 4 ms" && W.copyText(runs[0].1, when: "").contains("by iOS: Moderate"), W.line(.device, runs[0].1, phone))
let brief = run(width: 1958, height: 1224, quality: "good", trip: 6, down: 848.2, fourth, length: 2)
check("a picture as short as theirs was says nothing of what lasts", brief.pictureSkip == "short" && T.verdict(.picture, brief) == nil && W.advice(brief, phone).isEmpty
      && W.headline(brief) == "Good, as Far as Tested" && W.line(.picture, brief, phone) == "It ran too briefly to judge." && W.answer(brief, phone).contains("too briefly"), [W.headline(brief), W.answer(brief, phone)])
// The first with the picture's 8 s (01:56), every figure as the Mac kept it. It said Fair: 300 of the 499.7 Mbps are over half.
let fifth = with {
    $0.device.wifi = nil; $0.device.router = trips(3.9, 5, 11.5); $0.device.app = "0.7.1 (4)"; $0.mac?.router = trips(0.8, 0.9, 0.9); $0.mac?.app = "0.7.1 (3232)"
    $0.between.trips = trips(4.8, 6.7, 8.5, 1.2, sent: 50); $0.between.busy = trips(4.7, 6.6, 13.1, 1.8, sent: 39)
    $0.between.down = 499.7; $0.between.up = 507.1; $0.between.resent = 0
    var p = T.Picture(); p.width = 1958; p.height = 1224; p.fps = 120; p.mbps = 300; p.bitrate = 150_000_000; p.sent = 120; p.encoded = 120; p.arrived = 120; p.shown = 120; p.arrivedOnly = true
    p.encodeMs = 7; p.encodeMaxMs = 7.4; p.first = 85; p.firstMs = 11.6; p.slowest = 120; p.toScreen = 35.4; p.give = 1.9; p.lead = 12.5; p.standard = false; p.prioritized = false
    $0.picture = p
}
check("the fifth run: Good, every part of it, nothing to do", T.overall(fifth) == T.Overall(verdict: .good, weak: nil, partly: false) && T.Part.allCases.allSatisfy { T.verdict($0, fifth) == .good } && W.advice(fifth, phone).isEmpty,
      [T.overall(fifth) as Any, W.advice(fifth, phone)])
check("and what it needs of what gets through, quietly", W.answer(fifth, phone) == "Carries Extreme at 120 fps, which uses 300 of the 500 Mbps that get through."
      && W.copyText(fifth, when: "").contains("\nOverall: Good. Carries Extreme") && !W.copyText(fifth, when: "").contains("What to do"), W.answer(fifth, phone))
check("nor does iOS's Moderate count with it", T.overall(with { $0 = fifth; $0.device.quality = "moderate"; $0.device.router = trips(12, 30, 40) })?.verdict == .good)
var kept = duo; kept.picture = T.Picture(); kept.picture.fps = 120; kept.picture.mbps = 300; kept.picture.bitrate = 150_000_000
kept.picture.sent = 120; kept.picture.shown = 95; kept.picture.arrivedOnly = true; kept.picture.encodeMs = 11.3; kept.picture.encodeMaxMs = 36.4
check("nor does a result kept from before advise by its first seconds", W.advice(kept, phone).isEmpty)

// MARK: The steady seconds

func seconds(_ frames: [Double], ms: Double = 7) -> [T.Second] { frames.enumerated().map { T.Second(at: Double($0.offset) + 1.3, frames: $0.element, ms: ms, worstMs: ms + 1) } }
let paced = T.pace(seconds([60, 80, 90, 119, 60, 119, 120]), length: 8)
check("the steady seconds are those that began three after it did, the middle one of them", paced.steady == T.Pace(seconds([119, 60, 119, 120])) && paced.steady?.frames == 119 && paced.steady?.slowest == 60, paced)
check("the first is the first whole one", paced.first?.frames == 60)
check("a second under way as it began or ended is none of either", T.pace([.init(at: 0.6, frames: 5), .init(at: 1.6, frames: 50), .init(at: 2.6, frames: 60)], length: 8).first?.frames == 50
      && T.pace(seconds([1, 1, 1, 119, 119, 119]) + [.init(at: 8.6, frames: 9)], length: 8).steady?.slowest == 119)
check("one steady second is too few", T.pace(seconds([60, 80, 90, 119]), length: 5).steady == nil && T.pace(seconds([60, 80, 90, 119, 119]), length: 6).steady?.frames == 119)
func measured(_ arrived: [Double], shown: [Double]? = nil, length: Double = 8) -> (T.Picture, T.Skip?) {
    var p = good.picture; p.shown = nil; p.arrived = nil
    let skip = T.frames(arrived: seconds(arrived), shown: shown.map { seconds($0) }, length: length, into: &p)
    return (p, skip)
}
check("a short picture that came whole counts", measured([119, 120], length: 3).1 == nil && measured([119, 120], length: 3).0.shown == 119.5 && measured([110, 110], length: 3).1 == .short && measured([], length: 3).1 == .short)
check("no more arrives than was sent", measured([122, 122, 122, 122, 122, 122]).0.shown == 120 && measured([122, 122, 122, 122, 122, 122]).0.arrived == 120)
check("shown where iOS says it, arrived beside it", { let p = measured(Array(repeating: 119, count: 7), shown: Array(repeating: 80, count: 7)).0; return p.shown == 80 && p.arrived == 119 && p.arrivedOnly == nil }())
let hiccup = with { $0.picture.shown = 119; $0.picture.slowest = 60 }
check("one slow second is a figure, no verdict", T.verdict(.picture, hiccup) == .good && W.copyText(hiccup, when: "").contains("Shown: 119.0 of 120.0 fps, slowest second 60.0\n"), W.copyText(hiccup, when: ""))
check("a start as good as the rest is no word", W.line(.picture, with { $0.picture.first = 110 }, phone) == W.line(.picture, good, phone))

// MARK: What each line of advice needs

/// `sent` 120; the Mac encodes, the way carries, the screen shows so many.
func lost(_ encoded: Double, _ arrived: Double, _ shown: Double, _ change: (inout T.Report) -> Void = { _ in }) -> T.Report {
    with { $0.picture.encoded = encoded; $0.picture.arrived = arrived; $0.picture.shown = shown; if encoded < 110 { $0.picture.encodeMs = 14 }; change(&$0) }
}
check("whichever loses the most limits the picture", T.limit(lost(90, 88, 86)) == .mac && T.limit(lost(118, 80, 78)) == .way && T.limit(lost(119, 118, 60)) == .device && T.limit(good) == nil
      && T.limit(lost(90, 88, 86) { $0.picture.encoded = nil }) == nil)
let mini = "Mac mini keeps up with 90 of 120 frames a second."
check("a Mac too slow: what is not on already", W.advice(lost(90, 90, 90), phone) == ["Choose Standard resolution, or turn on Prioritize Encoding Speed: \(mini)"]
      && W.advice(lost(90, 90, 90) { $0.picture.standard = true }, phone) == ["Turn on Prioritize Encoding Speed: \(mini)"]
      && W.advice(lost(90, 90, 90) { $0.picture.prioritized = true }, phone) == ["Choose Standard resolution: \(mini)"]
      && W.advice(lost(90, 90, 90) { $0.picture.standard = true; $0.picture.prioritized = true }, phone) == ["Choose 60 fps: \(mini)"], W.advice(lost(90, 90, 90) { $0.picture.standard = true }, phone))
check("its frames quick and still too few: no setting is to blame", W.advice(lost(90, 90, 90) { $0.picture.encodeMs = 7 }, phone) == ["Test again when Mac mini is less busy: it keeps up with 90 of 120 frames a second."],
      W.advice(lost(90, 90, 90) { $0.picture.encodeMs = 7 }, phone))
check("a slow frame with every frame there is no trouble", W.advice(with { $0.picture.encodeMs = 9 }, phone).isEmpty)
check("frames lost on the way: a lower Quality", W.advice(lost(120, 80, 80), phone) == ["Choose a lower Quality: 80 of 120 frames a second arrive."], W.advice(lost(120, 80, 80), phone))
check("frames this device does not show: 60 fps", W.advice(lost(120, 119, 70), phone) == ["Choose 60 fps: this iPhone shows 70 of the 119 frames a second that arrive."])
check("Low Power Mode of the one that limits it alone", W.advice(lost(90, 90, 90) { $0.device.lowPower = true }, phone).count == 1 && W.advice(lost(90, 90, 90) { $0.mac?.lowPower = true }, phone).last == "Turn off Low Power Mode on Mac mini."
      && W.advice(lost(120, 119, 60) { $0.mac?.lowPower = true }, phone).count == 1)
check("heat of the one that limits it alone", T.verdict(.mac, lost(90, 90, 90) { $0.mac?.heat = "serious" }) == .fair && T.verdict(.device, lost(90, 90, 90) { $0.device.heat = "serious" }) == .good
      && T.verdict(.device, with { $0.device.heat = "critical" }) == .good && T.verdict(.mac, with { $0.mac?.heat = "serious"; $0.picture = T.Picture() }) == .fair)
check("a router slow to pings alone, or a weak signal: no trouble", { let r = with { $0.device.router = trips(20, 70, 90); $0.mac?.link = "wifi"; $0.mac?.signal = -80 }
    return T.overall(r)?.verdict == .good && W.advice(r, phone).isEmpty }())
check("the Mac by itself has its signal and its router judged", T.verdict(.mac, with { let m = $0.mac; $0 = T.Report(at: 5); $0.mac = m; $0.macAlone = true; $0.mac?.link = "wifi"; $0.mac?.signal = -80 }) == .poor)
check("a cost on the other's side is not this one's", T.verdict(.device, with { $0.device.quality = "moderate"; $0.between.trips = long; $0.mac?.router = trips(14, 30, 40) }) == .good)
check("Direct Wireless: a measured cost, never the encoder's or the heat's", W.advice(lost(90, 90, 90) { $0.mac?.link = "wifi"; $0.mac?.directWireless = true; $0.mac?.heat = "critical" }, phone).allSatisfy { !$0.contains("Direct Wireless") }
      && W.advice(lost(120, 80, 80) { $0.mac?.link = "wifi"; $0.mac?.directWireless = true }, phone).first?.contains("Direct Wireless") == true)
let radio: (inout T.Report) -> Void = { $0.mac?.link = "wifi"; $0.mac?.radioLeaves = true }
check("the radio leaves: frames lost on the way, never the encoder's or the device's", T.radioLeavesCosts(lost(120, 80, 80, radio)) && !T.radioLeavesCosts(lost(90, 90, 90, radio)) && !T.radioLeavesCosts(lost(120, 119, 70, radio)))
check("the same with frames lost on the way: a quality that fits", W.advice(lost(120, 80, 80) { $0.between.down = 140 }, phone) == ["Choose High: Pro at 120 fps needs 80 Mbps of the 140 that get through, and frames are lost on the way."], W.advice(lost(120, 80, 80) { $0.between.down = 140 }, phone))
check("long trips: by the way they take", W.advice(with { $0.between.trips = long }, phone) == ["Restart the router. If that doesn’t help, use the USB cable."]
      && W.advice(with { $0.between.trips = long; $0.device.link = "cable" }, phone) == ["Unplug the USB cable and plug it in again."]
      && W.advice(with { $0.between.trips = long; $0.device.link = "direct" }, phone) == ["Move this iPhone closer to Mac mini."])
check("a device on Ethernet is not moved", W.advice(with { $0 = far; $0.device.link = "ethernet" }, phone) == ["Check this iPhone’s network cable, and restart the router."])

// MARK: The internet

let offline = with { $0.device.online = false }
check("at home the internet never counts", T.verdict(.internet, offline) == .poor && T.overall(offline)?.verdict == .good && W.advice(offline, phone).isEmpty)
check("and is said", W.line(.internet, offline, phone) == "This iPhone isn’t online, iOS says. At home, Sill doesn’t use it.")
let away = with {
    $0.between.away = true; $0.device.link = "cellular"; $0.device.cellular = "5G"; $0.device.wifi = nil; $0.device.router = nil
    $0.between.trips = trips(48, 60, 80, sent: 50); $0.between.busy = trips(47, 60, 80, sent: 38); $0.between.down = 23; $0.between.up = 9; $0.device.vpn = true
    $0.picture.bitrate = 4_000_000; $0.picture.fps = 60; $0.picture.mbps = 4; $0.picture.sent = 60; $0.picture.encoded = 60; $0.picture.arrived = 60; $0.picture.shown = 60; $0.picture.toScreen = 71
}
check("away: what it needs and what gets through", W.answer(with { $0 = away; $0.between.trips = trips(38, 60, 80, sent: 50) }, phone) == "Low at 60 fps needs 4 Mbps, and 23 get through.", W.answer(away, phone))
check("away, drawn through the internet", W.way(away) == W.Way(middle: .internet, legs: [.init(words: "5G", verdict: .good), .init(words: "Ethernet", verdict: .good)]), W.way(away) as Any)
check("away, its lines", W.line(.device, away, phone) == "5G, good link" && W.line(.between, away, phone) == "48 ms round trip, worst 80 · 23 Mbps here, 9 back · by VPN"
      && W.line(.internet, away, phone) == "Both are online, iOS and macOS say. The speeds above are the internet’s, both ways.", W.line(.between, away, phone))
let awayOff = with { $0 = away; $0.between.trips = trips(38, 60, 80, sent: 50); $0.mac?.online = false }
check("away it counts, and is to blame", T.overall(awayOff) == T.Overall(verdict: .poor, weak: .internet, partly: false) && W.answer(awayOff, phone) == "Mac mini isn’t online.")
let cable = with { $0.device.link = "cable"; $0.device.speed = 480; $0.device.wifi = nil; $0.mac?.link = "cable"; $0.mac?.speed = 480; $0.device.router = nil; $0.between.trips = trips(1, 1, 1, sent: 50) }
check("on the cable: one leg", W.way(cable) == W.Way(middle: nil, legs: [.init(words: "USB cable, 1 ms", verdict: .good)]) && W.line(.device, cable, phone) == "USB cable, 480 Mb/s, good link", W.way(cable) as Any)

// MARK: What was not tested

let streaming = with { $0.speedSkip = "streaming"; $0.pictureSkip = "streaming"; $0.between.down = nil; $0.between.up = nil; let p = $0.picture; $0.picture = T.Picture(); $0.picture.mbps = p.mbps; $0.picture.bitrate = p.bitrate; $0.picture.fps = p.fps }
check("another device streams", W.headline(streaming) == "Good, as Far as Tested" && T.verdict(.picture, streaming) == nil && W.word(T.verdict(.picture, streaming)) == "Skipped"
      && W.answer(streaming, phone) == "Another device is streaming from Mac mini too, so the speed and the picture weren’t tested."
      && W.line(.picture, streaming, phone) == "The test would interrupt the other device’s picture.", W.answer(streaming, phone))
let older = with { $0.mac = nil; $0.speedSkip = "older"; $0.pictureSkip = nil; $0.between.down = nil; $0.picture = T.Picture(); $0.picture.sent = 120; $0.picture.shown = 118; $0.picture.arrivedOnly = true }
check("an older Mac", W.headline(older) == "Good, as Far as Tested" && W.answer(older, phone) == "A newer Sill for Mac tests more here." && W.way(older) == nil
      && W.line(.mac, older, phone) == "Update Sill on Mac mini to test its side." && W.line(.picture, older, phone) == "118 of 120 fps arrived", W.answer(older, phone))
check("a reason a later Mac may give", T.Skip.read("volcano") == .other && T.Skip.read(nil) == nil && W.missing(with { $0.speedSkip = "volcano" }, phone) == "Mac mini couldn’t test more now, so the speed wasn’t tested.",
      W.missing(with { $0.speedSkip = "volcano" }, phone) as Any)
check("every reason has a sentence", T.Skip.allCases.allSatisfy { why in !W.line(.picture, with { $0.picture = T.Picture(); $0.pictureSkip = why.rawValue }, phone).isEmpty })
let alone = with { let m = $0.mac; $0 = T.Report(at: 5); $0.mac = m; $0.macAlone = true }
check("the Mac alone", T.overall(alone) == T.Overall(verdict: .good, weak: nil, partly: false) && W.answer(alone, macs) == "Nothing to change on this Mac." && W.way(alone) == nil
      && W.figures(alone, macs).map(\.title) == ["This Mac", "Internet"] && W.line(.internet, alone, macs) == "This Mac is online, macOS says.", W.figures(alone, macs).map(\.title))

// MARK: Nothing personal in the copied text

let named = with { $0.device.model = "Noah’s iPhone"; $0.device.app = "192.168.1.20"; $0.device.system = "fe80::1"; $0.mac?.model = "Noahs-Mac-mini.local"; $0.mac?.app = "10.0.0.7 (4)"; $0.mac?.system = "HomeNet" }
for (what, r) in [("good", good), ("weak", weak), ("away", away), ("older", older), ("names where figures belong", named)] {
    let text = W.copyText(r, when: "2026-12-23 09:12:40 -0500")
    for bad in ["Noah", "Mac mini", "Kitchen", "192.168", "10.0.0", "fe80", "HomeNet", ".local", "This iPhone", "nil", "Optional"] {
        check("copied (\(what)): no \(bad)", !text.contains(bad), text)
    }
    check("copied (\(what)): no address of any kind", text.range(of: #"\b[0-9]{1,3}(\.[0-9]{1,3}){3}\b|[0-9a-fA-F]{1,4}:[0-9a-fA-F]{1,4}:"#, options: .regularExpression)
          .map { text[$0].hasPrefix("09:12:") } ?? true)
}
let copied = W.copyText(good, when: "2026-12-23 09:12:40 -0500")
check("copied: what a bug report needs", ["Sill Connection Test\n2026-12-23 09:12:40 -0500\nOverall: Good. Carries Pro at 120 fps with plenty to spare.\n\niPhone: Good\nLink: Wi\u{2011}Fi 6\n",
      "Model: iPhone19,4", "System: iOS 27.2", "Sill: 0.8.0 (1)", "\nMac: Good\n", "Model: Mac16,10", "Router: 0.8 ms, worst 1.4, 0 of 20 lost", "Round trip: 4.2 ms, worst 9.1, jitter 0.8\n",
      "To the iPhone: 412 Mbps", "Encoder: 3.1 ms a frame, worst 5.6", "Encoded: 120.0 of 120.0 fps", "Sill: 0.8.0 (41)", "Shown: 119.9 of 120.0 fps", "Mac to screen: 19.0 ms, give or take 2.0"].allSatisfy(copied.contains), copied)
check("copied: what to do goes with it", W.copyText(weak, when: "").contains("What to do:\nPlug the Mac into the router with a cable, or move it closer.\n"))
check("a model and a version by their form", T.Side.cleanModel("iPad16,1") == "iPad16,1" && T.Side.cleanModel("iPad") == nil && T.Side.cleanVersion("27.2.1") == "27.2.1"
      && T.Side.cleanVersion("0.8.0 (41)") == "0.8.0 (41)" && T.Side.cleanVersion("1.2.3.4") == nil && T.Side.cleanVersion("8.8.8.8 (1)") == nil)
check("no sentence says loss or a server's name", !W.startNote(away: false, older: false, mac: "Mac mini").contains("getsill"))

// MARK: What another machine says is never counted with as it comes

let wild = Data(#"{"at":1e300,"device":{"link":"wifi","band":"Noah","cellular":"HomeNet","signal":-99999999999,"rate":9000000000000,"router":{"middle":1e300,"most":1,"worst":1,"jitter":1,"sent":5,"lost":0}},"mac":{"link":"dance","speed":-4,"router":{"middle":1,"most":1,"worst":1,"jitter":1,"sent":3,"lost":9}},"between":{"down":1e300,"up":-3,"trips":{"middle":2,"most":2,"worst":1e99,"jitter":0,"sent":9,"lost":0}},"picture":{"sent":1e300,"shown":1e300,"encodeMs":1e300,"toScreen":1e300,"fps":0,"mbps":9223372036854775807,"bitrate":1}}"#.utf8)
if let r = Wire.decode(T.Report.self, from: wild)?.cleaned() {
    let all = T.Part.allCases.map { W.line($0, r, phone) } + W.figures(r, phone).flatMap(\.rows).map(\.value) + W.advice(r, phone) + [W.headline(r), W.answer(r, phone), W.copyText(r, when: "")]
    check("a wild report reads, with nothing of it shown", r.device.router == nil && r.mac?.router == nil && r.between.trips == nil && r.between.down == nil && r.between.up == nil
          && r.picture.sent == nil && r.picture.fps == nil && r.picture.mbps == nil && r.at == 0 && !all.contains { $0.contains("Noah") || $0.contains("HomeNet") || $0.contains("e+") || $0.contains("99999") }, all)
} else { check("a wild report decodes", false) }
check("a band and a cellular kind by their names alone", { () -> Bool in
    var s = T.Side(); s.link = "cellular"; s.cellular = "HomeNet"; s.band = "Noah"
    var known = s; known.cellular = "LTE"; known.band = "2.4"
    return s.cleaned().cellular == nil && s.cleaned().band == nil && known.cleaned() == known
}())
check("a report cleaned is the same report", good.cleaned() == good && weak.cleaned() == weak && away.cleaned() == away && cable.cleaned() == cable)
check("nor is an answer: eight seconds at most", { () -> Bool in
    guard case .answer(let a)? = Wire62Message(#"{"test":1,"to":"picture","seconds":1e200,"mbps":1e300}"#), case .answer(let b)? = Wire62Message(#"{"test":1,"to":"picture","seconds":9000}"#) else { return false }
    return a.seconds == nil && a.mbps == nil && b.seconds == 8
}())
func Wire62Message(_ json: String) -> ConnectionTestWire.Message? { ConnectionTestWire.Message.parse(Data([2]) + Data(json.utf8)) }

// MARK: How much, how long

typealias L = T.Limits
check("at home 500 MB at most, away 25", L.most(away: false) == 500_000_000 && L.most(away: true) == 25_000_000)
check("the picture's seconds: eight, fewer at a rate that would send more", L.pictureSeconds(mbps: 80, away: false) == 8 && L.pictureSeconds(mbps: 100, away: false) == 8
      && L.pictureSeconds(mbps: 300, away: false) == 8 && L.pictureSeconds(mbps: 600, away: false) == 4 && L.pictureSeconds(mbps: 4, away: true) == 8 && L.pictureSeconds(mbps: 15, away: true) == 6 && L.pictureSeconds(mbps: 5000, away: true) == 1)
check("what may wait: 256 KB to 1 MB", L.waiting(bytesPerSecond: 0) == 262_144 && L.waiting(bytesPerSecond: 10_000_000) == 500_000 && L.waiting(bytesPerSecond: 1e9) == 1 << 20)
check("the words say the same", W.startNote(away: false, older: false, mac: "m").contains("500 MB over your own network") && W.startNote(away: true, older: false, mac: "m").contains("up to 25 MB") && W.cellularNote.contains("25 MB"))
check("seconds left", W.seconds(left: 10.2) == "11 seconds left" && W.seconds(left: 0.3) == "1 second left")

var burst = T.Burst()
for i in 0...200 { burst.came(i < 50 ? 1_000 : 500_000, at: 100 + Double(i) / 100) }       // slow for half a second, then 50 MB/s
check("a burst's speed is its steady one", burst.mbps.map { abs($0 - 400) < 1 } == true, burst.mbps as Any)
check("and its last quarter second's", burst.now(at: 102).map { abs($0 - 400) < 1 } == true)
var quick = T.Burst(); quick.came(65_536, at: 1)
check("one piece says nothing", quick.mbps == nil && T.Burst().mbps == nil)
// The speeds Noah's runs read, and quicker links: each its own, though 100 MB are through in under the two seconds from 400 Mbps on.
for mbps in [499.7, 621, 848.2, 940, 2400] {
    var b = T.Burst(), at = 5.0, sent = 0
    while at < 5 + L.burst, sent + L.piece <= L.burstBytes(away: false, up: false) { b.came(L.piece, at: at); sent += L.piece; at += Double(L.piece) * 8 / (mbps * 1_000_000) }
    check("a burst at \(mbps) Mbps reads so", b.mbps.map { abs($0 - mbps) < 0.2 } == true, b.mbps as Any)
}
// 100 MB in 47 ms, as the loopback gate has it: past any cable, and still a speed.
var rush = T.Burst(); for i in 0..<1526 { rush.came(65_536, at: 5 + Double(i) * 0.047 / 1525) }
check("a very quick burst has its speed", rush.mbps.map { abs($0 - 17_011) < 60 } == true, rush.mbps as Any)
var moment = T.Burst(); for i in 0..<9 { moment.came(65_536, at: 5 + Double(i) / 1000) }
check("eight thousandths of a second say nothing", moment.mbps == nil, moment.mbps as Any)

// MARK: The Mac's turn

typealias Turn = ConnectionTestTurn<Int>
var t = Turn()
check("a device starts", t.start(1, test: 7, away: false, speedSkip: nil, now: 0) && t.owner == 1)
check("another one waits while it runs", { var o = t; return !o.start(2, test: 1, away: false, speedSkip: nil, now: 1) && o.owner == 1 }())
check("its own second start begins afresh", { var o = t; return o.start(1, test: 8, away: false, speedSkip: nil, now: 1) && o.test == 8 }())
check("and one gone quiet makes room", { var o = t; return o.start(2, test: 1, away: false, speedSkip: nil, now: 13) && o.owner == 2 }())
check("no step of another test, another device, or a start twice", !t.takes(.down, from: 1, test: 6, now: 1) && !t.takes(.down, from: 2, test: 7, now: 1) && !t.takes(.start, from: 1, test: 7, now: 1))
check("no padding before its step", { var o = t; return !o.padding(100, from: 1, now: 1) }())
check("no end of a speed that never began", { var o = t; return !o.takes(.upEnd, from: 1, test: 7, now: 1) }())
check("down, then up, then its end", t.takes(.down, from: 1, test: 7, now: 2) && !t.takes(.down, from: 1, test: 7, now: 2) && t.takes(.up, from: 1, test: 7, now: 4))
check("padding while it may", t.padding(60_000_000, from: 1, now: 4.5) && t.padding(40_000_000, from: 1, now: 5) && t.burst.bytes == 100_000_000)
check("and no more than it may", { var o = t; return !o.padding(200_000, from: 1, now: 5.1) }())
check("away far less", { var o = Turn(); _ = o.start(1, test: 1, away: true, speedSkip: nil, now: 0); _ = o.takes(.up, from: 1, test: 1, now: 0); return o.padding(5_000_000, from: 1, now: 1) && !o.padding(200_000, from: 1, now: 1) }())
check("what is left of an ended test is nobody's fault", { var o = t; o.end(); return o.padding(65_536, from: 1, now: 5) && o.owner == nil }())
check("its end, and no padding after", t.takes(.upEnd, from: 1, test: 7, now: 6) && { var o = t; return !o.padding(100, from: 1, now: 6) }())
check("never back a step", !t.takes(.down, from: 1, test: 7, now: 6))
check("the picture, the result, the end", t.takes(.picture, from: 1, test: 7, now: 7) && t.takes(.result, from: 1, test: 7, now: 16) && t.takes(.end, from: 1, test: 7, now: 16))
check("refused speeds are refused", { var o = Turn(); _ = o.start(1, test: 1, away: false, speedSkip: .streaming, now: 0); return !o.takes(.down, from: 1, test: 1, now: 1) && !o.takes(.up, from: 1, test: 1, now: 1) && o.takes(.picture, from: 1, test: 1, now: 1) }())
check("a reason found later too", { var o = Turn(); _ = o.start(1, test: 1, away: false, speedSkip: nil, now: 0); o.refuseSpeeds(.locked); return !o.takes(.down, from: 1, test: 1, now: 1) }())
check("quiet for 12 s, or 45 s in all, and it is over", { var o = Turn(); _ = o.start(1, test: 1, away: false, speedSkip: nil, now: 0)
    let q = !o.expired(12) && o.expired(12.1); for s in stride(from: 10.0, through: 40, by: 10) { o.works(now: s) }
    return q && !o.expired(45) && o.expired(45.1) && !Turn().expired(1000) }())

// MARK: The messages

typealias Wire62 = ConnectionTestWire
let ask = Wire62.Ask(test: 3, step: .result, away: true, report: good)
check("an ask there and back", Wire62.Message.parse(Wire62.payload(ask)) == .ask(ask) && Wire62.payload(ask).first == 1)
var answer = Wire62.Answer(test: 3, to: .start); answer.mac = good.mac; answer.speedSkip = "locked"
check("an answer there and back", Wire62.Message.parse(Wire62.payload(answer)) == .answer(answer) && Wire62.payload(answer).first == 2)
let pad = Wire62.padding(now: 5)
let header = StreamMessage.parseHeader(pad)
check("a piece of padding", pad.count == L.piece && header?.kind == .connectionTest && header?.payloadLength == pad.count - StreamMessage.headerLength
      && Wire62.Message.parse(Data(pad.dropFirst(StreamMessage.headerLength))) == .padding(pad.count - StreamMessage.headerLength))
check("a piece fits what a Mac takes in one message", L.piece < StreamMessage.maxClientPayload)
check("no two pieces alike", Wire62.padding(now: 5) != pad)
check("what is none", Wire62.Message.parse(Data()) == nil && Wire62.Message.parse(Data([9, 1])) == nil && Wire62.Message.parse(Data([1]) + Data("[".utf8)) == nil
      && Wire62.Message.parse(Data([1]) + Data(repeating: 32, count: 20_000)) == nil)
let short = Data(#"{"test":1,"step":"start"}"#.utf8)
check("one too large is not read, sound as it is", Wire62.Message.parse(Data([1]) + short + Data(repeating: 32, count: 100)) != nil
      && Wire62.Message.parse(Data([1]) + short + Data(repeating: 32, count: Wire62.maxJSON)) == nil)
check("an ask of a later device", Wire62.Message.parse(Data([1]) + Data(#"{"test":1,"step":"dance","new":true}"#.utf8)).map { if case .ask(let a) = $0 { return Wire62.Step(rawValue: a.step ?? "") == nil }; return false } == true)
check("only to one that said it", Wire62.takes(1) && Wire62.takes(2) && !Wire62.takes(nil) && !Wire62.takes(0))
check("a report as text is small", Wire62.payload(ask).count < 4096, Wire62.payload(ask).count)

// MARK: The router's pings, as bytes

let request = RouterPing.request(id: 0xBEEF, seq: 3)
check("a ping's sum is right", RouterPing.checksum(request) == 0 && request[0] == 8 && request.count == 24)
var reply = request; reply[0] = 0
check("its reply, with the IP header Darwin hands over and without", RouterPing.reply(reply, id: 0xBEEF) == 3
      && RouterPing.reply([0x45] + [UInt8](repeating: 0, count: 19) + reply, id: 0xBEEF) == 3)
check("nobody else's, no request, nothing short", RouterPing.reply(reply, id: 1) == nil && RouterPing.reply(request, id: 0xBEEF) == nil
      && RouterPing.reply([0, 0, 0], id: 0xBEEF) == nil && RouterPing.reply([], id: 1) == nil)

print(fails == 0 ? "connection-test: all \(passes) passed" : "connection-test: \(fails) FAILED of \(fails + passes)")
exit(fails == 0 ? 0 : 1)
