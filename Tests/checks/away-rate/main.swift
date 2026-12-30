import Foundation

// StreamFrameRate and StreamRate (#561, High Frame Rate Away; Noah, 2026-12-22). The cases on each route are
// mrkinglollipop's, from the pull request. Compiled by ../module.py with the files in module.txt.

var failures = 0, passes = 0
func check(_ name: String, _ ok: Bool) { if ok { passes += 1; print("ok   \(name)") } else { failures += 1; print("FAIL \(name)") } }
func eq<T: Equatable>(_ a: T, _ b: T, _ name: String) {
    if a == b { passes += 1; print("ok   \(name)") } else { failures += 1; print("FAIL \(name): got \(a), expected \(b)") }
}
typealias F = StreamFrameRate

// MARK: What a device asks for, on each route

for route: RemoteRoute in [.vpn("Tailscale"), .vpn(nil), .internet] {
    eq(F.wanted(screenMaximum: 120, lowPowerMode: false, route: route), 60, "\(route.phrase): defaults to 60 fps on a 120 Hz screen")
    eq(F.wanted(screenMaximum: 120, lowPowerMode: false, route: route, highFrameRateAway: true), 120, "\(route.phrase): requests 120 fps with High Frame Rate Away")
    eq(F.wanted(screenMaximum: 120, lowPowerMode: true, route: route, highFrameRateAway: true), 60, "\(route.phrase): Low Power Mode limits the opt-in to 60 fps")
    eq(F.wanted(screenMaximum: 60, lowPowerMode: false, route: route, highFrameRateAway: true), 60, "\(route.phrase): the opt-in respects a 60 Hz screen")
}
eq(F.wanted(screenMaximum: 120, lowPowerMode: false), 120, "home: requests the full screen rate by default")
eq(F.wanted(screenMaximum: 120, lowPowerMode: true), 60, "home: Low Power Mode limits the rate to 60 fps")
eq(F.wanted(screenMaximum: 120, lowPowerMode: false, route: .address), 120, "by address: requests the full screen rate by default")
eq(F.wanted(screenMaximum: 144, lowPowerMode: false, route: .internet, highFrameRateAway: true), 120, "High Frame Rate Away: never requests more than 120 fps")
check("off unless turned on, under its own name", !F.highFrameRateAwayDefault && F.highFrameRateAwayKey == "Sill.highFrameRateAway")

// Every route, screen and switch against the rule said again: 60 when Low Power Mode is on, or away with the switch off; else
// the screen's, 120 at most; never above the screen's.
var wrong = 0, cases = 0
for route: RemoteRoute? in [nil, .address, .internet, .vpn(nil), .vpn("Work")] {
    let away = route == .internet || route == .vpn(nil) || route == .vpn("Work")
    for screen in [24, 30, 48, 60, 75, 80, 90, 100, 120, 144, 240] {
        for low in [false, true] {
            for on in [false, true] {
                cases += 1
                let ceiling = low || (away && !on) ? 60 : 120
                if F.wanted(screenMaximum: screen, lowPowerMode: low, route: route, highFrameRateAway: on) != (screen < ceiling ? screen : ceiling) { wrong += 1 }
            }
        }
    }
}
check("the grid: \(cases) cases of route, screen, Low Power Mode and the switch", wrong == 0)
check("the switch changes nothing at home or by address", [nil, RemoteRoute.address].allSatisfy { r in
    [60, 120].allSatisfy { s in F.wanted(screenMaximum: s, lowPowerMode: false, route: r, highFrameRateAway: true) == F.wanted(screenMaximum: s, lowPowerMode: false, route: r) } })

// MARK: This device's own Frame Rate (Noah, 2026-12-27: "only set 90 to 90 and send the full 120 to 120")

for own in [30, 60, 80, 120] {
    eq(F.wanted(screenMaximum: 120, lowPowerMode: false, own: own), own, "Frame Rate \(own) on a 120 Hz screen: \(own)")
    eq(F.wanted(screenMaximum: 120, lowPowerMode: true, own: own), min(own, 60), "... in Low Power Mode: 60 at most")
    eq(F.wanted(screenMaximum: 60, lowPowerMode: false, own: own), min(own, 60), "... on a 60 Hz screen: 60 at most")
    eq(F.wanted(screenMaximum: 120, lowPowerMode: false, route: .internet, own: own), min(own, 60), "... away: 60 at most")
}
for limit in [30, 60, 80, 120] { for pick in [30, 60, 80, 120] {
    let p = F.picked(pick, limit: limit)
    check("a pick of \(pick), the Mac at \(limit): this device's own, the Mac's raised only for a higher one", p.own == pick && p.raises == (pick > limit ? pick : nil))
    eq(F.shown(own: pick, limit: max(limit, p.raises ?? 0)), pick, "... and the row shows it")
} }
eq(F.shown(own: nil, limit: 80), 80, "none chosen: the row shows the Mac's")
eq(F.shown(own: 120, limit: 60), 60, "the Mac's Frame Rate lowered since: the row shows what holds")
eq([F.own(nil, offered: nil), F.own(0, offered: nil), F.own(0, offered: [60, 120])], [nil, nil, nil], "none chosen follows the Mac's")
eq([F.own(80, offered: nil), F.own(80, offered: [30, 60, 80, 120]), F.own(80, offered: [60, 120]), F.own(30, offered: [60, 120])], [80, 80, 60, 30],
   "80 on a Mac that takes it, and 60 on an older one; a rate under all it takes as it is")
// A test build kept 90 for a morning of 2026-12-27: it is 80 now, and what an iPad's row has not is the nearest under it.
eq([F.own(90, offered: [30, 60, 80, 120]), F.own(90, offered: [30, 60, 120]), F.own(90, offered: nil), F.own(80, offered: [30, 60, 120])], [80, 60, 80, 60], "a kept 90 is 80; on an iPad 60")
// An iPad that follows the Mac's, set to 80 for an iPhone: 60, which its screen shows evenly. Any other rate of the Mac's stays the Mac's.
eq([F.own(nil, offered: [30, 60, 120], limit: 80), F.own(nil, offered: [30, 60], limit: 80), F.own(nil, offered: [30, 60, 80, 120], limit: 80), F.own(nil, offered: nil, limit: 80), F.own(nil, offered: [30, 60, 120], limit: 75), F.own(nil, offered: [30, 60, 120], limit: 120), F.own(nil, offered: [30, 60], limit: 40), F.own(nil, offered: [30, 40, 60, 80, 120], limit: 40)],
   [60, 60, nil, nil, nil, nil, 30, nil], "an iPad beside an iPhone at 80")
eq([F.shown(own: nil, limit: 120, screen: 60), F.shown(own: 60, limit: 120, screen: 60), F.shown(own: nil, limit: 120, screen: 120), F.shown(own: nil, limit: 75, screen: 120), F.shown(own: nil, limit: 30, screen: 60)], [60, 60, 120, 75, 30],
   "an iPad mini's row shows 60 under a Mac's 120")
check("kept on this device, under its own name", F.ownKey == "Sill.frameRate")

// MARK: What the Mac makes of it

eq(StreamRate.stream(asked: [120], limit: 120), 120, "the Mac: a device at 120, Frame Rate 120: 120")
eq(StreamRate.stream(asked: [120], limit: 60), 60, "the Mac: High Frame Rate Away asks for 120, Frame Rate 60 holds it to 60")
eq(StreamRate.stream(asked: [120], limit: 30), 30, "the Mac: … and Frame Rate 30 to 30")
eq(StreamRate.stream(asked: [60], limit: 120), 60, "the Mac: a device away with the switch off: 60")
eq(StreamRate.stream(asked: [60, 120, 60], limit: 120), 120, "the Mac: the fastest of three devices")
eq(StreamRate.stream(asked: [120, 60], limit: 120), 120, "the Mac: … whichever came first")
eq(StreamRate.stream(asked: [Int](), limit: 120), 60, "the Mac: a device that has not said its rate yet: 60")
eq(StreamRate.stream(asked: [10], limit: 120), 24, "the Mac: never under 24")
eq(StreamRate.stream(asked: [1_000_000], limit: 120), 120, "the Mac: a viewport's any number is held to Frame Rate")
eq(StreamRate.stream(asked: [-5], limit: 60), 24, "the Mac: … and a negative one to 24")
// A device's request through the Mac's rule: Low Power Mode, then Frame Rate, whichever is lower.
for (low, limit, expected) in [(false, 120, 120), (true, 120, 60), (false, 60, 60), (true, 30, 30)] {
    let asked = F.wanted(screenMaximum: 120, lowPowerMode: low, route: .internet, highFrameRateAway: true)
    eq(StreamRate.stream(asked: [asked], limit: limit), expected, "over the internet, the switch on, Low Power Mode \(low ? "on" : "off"), Frame Rate \(limit): \(expected)")
}

// MARK: The bits

for q in QualityPreset.allCases {
    eq(StreamRate.bitrate(per60: q.rawValue, fps: 60), q.rawValue, "\(q.name) at 60 fps: its own bits")
    eq(StreamRate.bitrate(per60: q.rawValue, fps: 120), q.rawValue * 2, "\(q.name) at 120 fps: exactly twice")
}
eq(StreamRate.bitrate(per60: 4_000_000, fps: 30), 2_000_000, "Low at 30 fps: half")

// MARK: When the switch is why the stream is fast

// MARK: What this device says of its screen itself (ViewportScreen.hz), for the Mac's Virtual Desktop

func said(_ reading: Int, _ low: Bool, _ kept: Int?) -> [Int?] { let r = F.screen(reading: reading, lowPowerMode: low, kept: kept); return [r.say, r.keep] }
eq(said(120, false, nil), [120, 120], "a ProMotion screen: 120, and kept")
eq(said(60, false, nil), [60, 60], "a 60 Hz screen: 60, and kept")
eq(said(60, false, 120), [60, 60], "Low Power Mode off, 60 now (iOS's own Limit Frame Rate, or another display of those pixels): 60, and kept")
eq(said(120, true, nil), [120, 120], "Low Power Mode, the screen still reads 120: 120")
eq(said(60, true, 120), [120, nil], "Low Power Mode, should it read 60 there: the 120 kept from before")
eq(said(60, true, 60), [60, nil], "Low Power Mode on a 60 Hz screen: its own 60")
eq(said(60, true, nil), [nil, nil], "Low Power Mode since the first run: not known, nothing said")
eq(said(100, true, 60), [100, 100], "a reading over 60 is the screen's whatever was kept")
check("kept under each screen's own pixels", F.screenKey(pixelWidth: 1488, pixelHeight: 2266) == "Sill.screenRate.1488x2266"
      && F.screenKey(pixelWidth: 1488, pixelHeight: 2266) != F.screenKey(pixelWidth: 2266, pixelHeight: 1488))

func reason(_ route: RemoteRoute?, _ on: Bool, _ wanted: Int, _ running: Int?) -> Int? {
    F.rateFromSwitch(route: route, highFrameRateAway: on, wanted: wanted, running: running)
}
eq(reason(.internet, true, 120, 120), 120, "away, on, 120 asked for and running: the switch is why")
eq(reason(.vpn("Tailscale"), true, 120, 100), 100, "… at the rate that runs (a display of 100 Hz)")
eq(reason(.internet, false, 60, 120), nil, "off: another device asked for 120")
eq(reason(.internet, false, 120, 120), nil, "off: not the reason, whatever was asked for")
eq(reason(.internet, true, 120, 60), nil, "on, but the Mac runs at 60 (its Frame Rate, or its software encoder)")
eq(reason(.internet, true, 60, 120), nil, "on, but this device asked for 60 (Low Power Mode): another device asked for 120")
eq(reason(.internet, true, 120, nil), nil, "nothing streams")
eq(reason(nil, true, 120, 120), nil, "at home: the switch counts for nothing")
eq(reason(.address, true, 120, 120), nil, "by address: as at home")

// Automatic Frame Rate: asked for only where it is chosen, and only of a Mac that says it runs it; nothing is said otherwise.
eq([F.automatic(chosen: true, hostTakes: true), F.automatic(chosen: true, hostTakes: false), F.automatic(chosen: true, hostTakes: nil), F.automatic(chosen: false, hostTakes: true)],
   [true, nil, nil, nil], "Automatic: said to a Mac that can, never to an older one, never unchosen")

// MARK: The words

eq(F.awayTitle, "High Frame Rate Away", "the title")
eq(F.awayFootnote(device: "iPhone"),
   "Away from home, this iPhone asks for up to 120 fps instead of 60. Your Mac’s Frame Rate and Low Power Mode still hold it.", "the footnote")
let steady = " On a slow or unsteady connection, the picture can stutter or lag more than at 60 fps."
eq(F.awayWarning(bitrate: 4_000_000),
   "Uses up to twice the data, which counts toward a phone plan: 3.6 GB an hour instead of 1.8 at Low quality." + steady, "the warning at Low, the quality away from home unless changed")
eq(F.awayWarning(bitrate: 15_000_000),
   "Uses up to twice the data, which counts toward a phone plan: 13.5 GB an hour instead of 6.8 at Balanced quality." + steady, "… at Balanced")
eq(F.awayWarning(bitrate: 40_000_000),
   "Uses up to twice the data, which counts toward a phone plan: 36 GB an hour instead of 18 at Pro quality." + steady, "… at Pro, whole numbers without a tenth")
eq(F.awayWarning(bitrate: 12_000_000),
   "Uses up to twice the data, which counts toward a phone plan: 10.8 GB an hour instead of 5.4 at 12 Mbps." + steady, "… at a quality set by hand")
eq(F.awayWarning(bitrate: nil), "Uses up to twice the data, which counts toward a phone plan." + steady, "… before the Mac has said its quality")
eq(F.awayWarning(bitrate: 0), "Uses up to twice the data, which counts toward a phone plan." + steady, "… or for one that is no quality")
// The figures are the encoder's own target, over an hour: bits a second at that rate, times 3600, in bytes, in 10^9s.
for q in QualityPreset.allCases {
    for fps in [60, 120] {
        let gigabytes = Double(StreamRate.bitrate(per60: q.rawValue, fps: fps)) * 3600 / 8 / 1_000_000_000
        let said = Double(F.gigabytesAnHour(q.rawValue, fps: fps)) ?? -1
        check("\(q.name) at \(fps): \(said) GB an hour is within a twentieth of the encoder's \(gigabytes)", abs(said - gigabytes) <= 0.0500001)
    }
}
check("two sentences, and the first says data, the second steadiness", F.awayWarning(bitrate: 4_000_000).components(separatedBy: ". ").count == 2)

print("\(passes) ok, \(failures) FAIL")
exit(failures == 0 ? 0 : 1)
