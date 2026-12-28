// StreamRate (Sources/SillHost/StreamRate.swift): the rate a stream runs at and what holds it under the rate its devices
// ask (this Mac's Frame Rate, the display's refresh rate, the software encoder), and how often ScreenCaptureKit is asked
// for a frame so that the stream gets that rate: Noah's Sill.log of a month shows it gave 107 frames of 120 asked for one
// frame's time apart. Compiled with that file alone (run.sh):
//   swiftc -O Sources/SillHost/StreamRate.swift Tests/checks/stream-rate/main.swift
import Foundation

var failures = 0, checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String) {
    checks += 1
    if ok { print("ok   \(what())") } else { failures += 1; print("FAIL \(what())") }
}
/// Many cases under one line.
func all(_ what: String, _ cases: () -> String?) {
    checks += 1
    if let bad = cases() { failures += 1; print("FAIL \(what): \(bad)") } else { print("ok   \(what)") }
}
typealias R = StreamRate
func rule(_ asked: Int?, _ limit: Int = 120, software: Bool = false, _ hz: Double? = nil) -> R.Ruling {
    R.ruling(asked: asked, limit: limit, software: software ? R.softwareMost : nil, displayHz: hz)
}
func says(_ r: R.Ruling, _ rate: Int, _ heldBy: R.Hold?) -> Bool { r.rate == rate && r.heldBy == heldBy }

// MARK: - The rate, and what holds it

check(says(rule(120), 120, nil), "an iPhone Duo's 120 with nothing in the way: 120, held by nothing")
check(says(rule(120, 120, 120), 120, nil), "on a 120 Hz display (the Virtual Desktop made at it, a ProMotion screen): 120, held by nothing")
check(says(rule(120, 60, 60), 60, .limit), "Frame Rate at 60 on a 60 Hz display: 60, held by the setting")
check(says(rule(120, 60, 120), 60, .limit), "Frame Rate at 60 on a 120 Hz display, as the Virtual Desktop always is: held by the setting")
check(says(rule(120, 80, 120), 80, .limit) && says(rule(120, 80, 80), 80, .limit), "Frame Rate at 80 on a 120 Hz display, and on the Virtual Desktop at 80 with it: held by the setting")
check(says(rule(120, 80, 60), 60, .display) && says(rule(60, 80, 120), 60, nil), "…on a 60 Hz monitor: the display's 60; for a 60 Hz device: what it asks")
check(says(rule(120, 30), 30, .limit), "Frame Rate at 30: 30, held by the setting")
check(says(rule(120, 120, 60), 60, .display), "a 60 Hz monitor: 60, held by the display")
check(says(rule(120, 120, 59.94), 60, .display), "a 59.94 Hz one: 60, held by the display")
check(says(rule(120, 120, 75), 75, .display), "a 75 Hz one: 75, held by the display")
check(says(rule(120, 60, 30), 30, .display), "a 30 Hz display under a limit of 60: held by the display")
check(says(rule(120, software: true), 60, .software), "the software encoder: 60, held by it")
check(says(rule(120, 120, software: true, 30), 30, .display), "the software encoder on a 30 Hz display: held by the display")
check(says(rule(120, 60, software: true, 60), 60, .limit), "all three at 60: the setting is named, which a person can change")
check(says(rule(120, 120, software: true, 60), 60, .display), "the display and the software encoder at 60: the display")
check(says(R.ruling(asked: 120, limit: 120, software: 120, displayHz: nil), 120, nil), "a test host's software encoder let run at 120: 120")
check(says(rule(60, 120, 120), 60, nil), "a 60 Hz device: 60, which is what it asks")
check(says(rule(60, 60, software: true, 60), 60, nil), "a 60 Hz device with everything at 60: held by nothing")
check(says(rule(nil), 60, nil), "no device has said: 60")
check(says(rule(10), 24, nil) && says(rule(120, 10), 24, .limit) && says(rule(120, 120, 5), 24, .display), "never under 24, whoever asks")
check(rule(144, 120).asked == 144 && rule(nil).asked == 60 && rule(10).asked == 24, "what the devices ask is said as it is, 60 before any has, 24 at least")
for hz in [0, -60, Double.nan, .infinity, 100_000] {
    check(says(rule(120, 120, hz), 120, nil), "a display that reads \(hz) Hz reports none: 120")
}

/// The rate as StreamCoordinator worked it out before this rule: the devices' highest held to 24 and to the limit, the
/// software encoder's 60, then the display's (DesktopDisplays.rate).
func before(_ asked: Int?, _ limit: Int, _ software: Bool, _ hz: Double?) -> Int {
    let wanted = min(limit, max(24, asked ?? 60)), effective = software ? min(wanted, 60) : wanted
    guard let hz, hz > 0, hz < 1000 else { return effective }
    return min(effective, max(24, Int(hz.rounded())))
}
let askeds: [Int?] = [nil] + stride(from: 0, through: 240, by: 6).map { $0 }
let hertz: [Double?] = [nil, 0, .nan, 23.98, 30, 48, 50, 59.94, 60, 75, 90, 100, 119.88, 120, 144, 165, 240, 999, 1000]
all("the same rate as before in every case, and a hold named exactly when it is under what is asked, by one that is at it") {
    for asked in askeds { for limit in 24...120 { for software in [false, true] { for hz in hertz {
        let r = rule(asked, limit, software: software, hz)
        let old = before(asked, limit, software, hz)
        if r.rate != old { return "\(String(describing: asked)) asked, limit \(limit), software \(software), \(String(describing: hz)) Hz: \(r.rate), before \(old)" }
        if (r.heldBy != nil) != (r.rate < r.asked) { return "\(r) for limit \(limit), software \(software), \(String(describing: hz)) Hz" }
        switch r.heldBy {
        case .limit?: if limit != r.rate { return "the limit named at \(limit): \(r)" }
        case .display?: if max(24, Int((hz ?? 0).rounded())) != r.rate || limit == r.rate { return "the display named at \(String(describing: hz)): \(r)" }
        case .software?: if !software || r.rate != 60 || limit == 60 || hz.map({ $0.rounded() == 60 }) == true { return "the software encoder named: \(r)" }
        case nil: break
        }
    } } } }
    return nil
}

// MARK: - How often the capture is asked

/// On one of Sill's own displays, unless `sills` is false.
func ms(_ rate: Int, _ hz: Double?, sills: Bool = true) -> Double { R.captureInterval(rate: rate, displayHz: hz, sills: sills) * 1000 }
func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.001 }
check(near(ms(120, 120), 4.1667), "120 on a 120 Hz display: half a refresh, 4.17 ms")
check(near(ms(60, 60), 8.3333) && near(ms(60, 59.94), 8.3417), "60 on a 60 or 59.94 Hz display: half a refresh")
check(near(ms(120, 60), 8.3333), "120 on a 60 Hz display (a window whose display is not known to hold it): half of its refresh")
check(near(ms(60, 120), 4.1667) && near(ms(30, 120), 4.1667) && near(ms(60, 119.88), 4.1708) && near(ms(30, 60), 8.3333),
      "60 and 30 on the Virtual Desktop at 120 Hz, 30 on one at 60: half a refresh too, every refresh asked for (EvenCap takes every second or fourth)")
check(near(ms(60, 75), 15.6667) && near(ms(80, 120), 11.5), "60 on a 75 Hz display, 80 on a 120 Hz one: a frame's time less what the capture adds")
check(near(ms(120, nil), 7.3333) && near(ms(60, nil), 15.6667), "a display not known: a frame's time less what the capture adds")
check(near(ms(120, 0), 7.3333) && near(ms(120, .nan), 7.3333), "one that reports none: the same")
check(ms(1000, nil) > 0 && ms(0, nil) > 0 && ms(-5, nil) > 0, "always a time, whatever the rate")
check(R.captureWords(rate: 120, displayHz: 120, sills: true) == "asked every 4.2 ms of a 120 Hz display", "the capture line's words: \(R.captureWords(rate: 120, displayHz: 120, sills: true))")
check(R.captureWords(rate: 60, displayHz: 59.94, sills: true) == "asked every 8.3 ms of a 60 Hz display", "a 59.94 Hz display's: \(R.captureWords(rate: 60, displayHz: 59.94, sills: true))")
check(R.captureWords(rate: 120, displayHz: nil, sills: true) == "asked every 7.3 ms", "with none known: \(R.captureWords(rate: 120, displayHz: nil, sills: true))")
check(R.captureWords(rate: 60, displayHz: 120, sills: true) == "asked every 4.2 ms of a 120 Hz display, one refresh in 2 taken (every 16.7 ms)"
      && R.captureWords(rate: 30, displayHz: 120, sills: true) == "asked every 4.2 ms of a 120 Hz display, one refresh in 4 taken (every 33.3 ms)",
      "60 and 30 of 120, both rates said: \(R.captureWords(rate: 60, displayHz: 120, sills: true))")
check(R.captureWords(rate: 60, displayHz: 75, sills: true) == "asked every 15.7 ms of a 75 Hz display, for 60 a second", "60 of 75: \(R.captureWords(rate: 60, displayHz: 75, sills: true))")

/// ScreenCaptureKit as Sill.log shows it, with one constant: a display that changes at every refresh; a change that comes
/// at least `interval` after the last frame handed over goes out at once, an earlier one when the time is up and `late`
/// more, the newest change at that moment. How many frames a second come out, over 20 s.
func delivered(interval: Double, displayHz: Double, late: Double) -> Double {
    var seed: UInt64 = 42
    func jitter() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return (Double(seed >> 40) / Double(1 << 24) - 0.5) * 0.0004 }
    let seconds = 20.0
    var last = -1.0, due: Double?, frames = 0
    for k in 0..<Int(displayHz * seconds) {
        let t = Double(k) / displayHz + jitter()
        if let d = due, d <= t { last = d; due = nil; frames += 1 }
        if t - last >= interval { last = t; due = nil; frames += 1 } else if due == nil { due = last + interval + late }
    }
    return Double(frames) / seconds
}

// The Mac's own displays (Noah, 2026-12-23: "This should only be true on the virtual display. If a display is 60Hz, 75Hz, etc, the
// display should run at 75Hz and so should the stream and Sill. Let's not waste power unnecessarily").
/// The interval as it was asked for before EvenCap (#601), on any display.
func before601(_ rate: Int, _ hz: Double?) -> Double {
    let frame = 1 / Double(max(1, rate))
    if let hz, hz > 0, hz < 1000, hz < Double(rate) + 0.5 { return 0.5 / hz }
    return frame - min(0.001, frame / 4)
}
all("a display of the Mac's own: asked for just what it was before the Virtual Desktop's rule, at every rate and display") {
    for rate in 24...120 { for hz in hertz {
        if R.captureInterval(rate: rate, displayHz: hz, sills: false) != before601(rate, hz) { return "\(rate) on \(String(describing: hz)) Hz" }
    } }
    return nil
}
check(near(ms(60, 120, sills: false), 15.6667) && near(ms(30, 120, sills: false), 32.3333) && near(ms(30, 60, sills: false), 32.3333),
      "60 and 30 on the Mac's own 120 Hz screen, 30 on a 60 Hz one: the stream's rate asked for, never every refresh")
for hz in [30.0, 50, 59.94, 60, 75, 90, 100, 119.88, 120, 144, 240] {
    let r = rule(120, 120, hz), own = min(120, Int(hz.rounded()))
    let got = delivered(interval: R.captureInterval(rate: r.rate, displayHz: hz, sills: false), displayHz: hz, late: R.late)
    check(r.rate == own && got > Double(own) * 0.985 && got < Double(own) * 1.015, "a \(hz) Hz monitor for a 120 Hz device: the stream at \(r.rate), the capture giving \(String(format: "%.1f", got)) a second")
    for limit in [60, 30] where Double(limit) + 0.5 < hz {
        let l = delivered(interval: R.captureInterval(rate: limit, displayHz: hz, sills: false), displayHz: hz, late: R.late)
        check(R.every(rate: limit, displayHz: hz, sills: false) == nil && l < Double(limit) * 1.055, "…a limit of \(limit) on it: \(String(format: "%.1f", l)) a second and no more")
    }
}
check(R.every(rate: 75, displayHz: 75, sills: false) == 1 && R.every(rate: 120, displayHz: 60, sills: false) == 1, "…each refresh of one no faster than the stream")
check(R.captureWords(rate: 75, displayHz: 75, sills: false) == "asked every 6.7 ms of a 75 Hz display"
      && R.captureWords(rate: 60, displayHz: 120, sills: false) == "asked every 15.7 ms of a 120 Hz display, for 60 a second", "…and the line says so: \(R.captureWords(rate: 60, displayHz: 120, sills: false))")

// Of how many refreshes one is taken, on Sill's own.
check(R.every(rate: 120, displayHz: 120, sills: true) == 1 && R.every(rate: 60, displayHz: 120, sills: true) == 2 && R.every(rate: 30, displayHz: 120, sills: true) == 4 && R.every(rate: 24, displayHz: 120, sills: true) == 5
      && R.every(rate: 60, displayHz: 60, sills: true) == 1 && R.every(rate: 30, displayHz: 60, sills: true) == 2 && R.every(rate: 60, displayHz: 240, sills: true) == 4, "every refresh, every second, fourth, fifth")
check(R.every(rate: 60, displayHz: 119.88, sills: true) == 2 && R.every(rate: 30, displayHz: 59.94, sills: true) == 2 && R.every(rate: 60, displayHz: 59.94, sills: true) == 1 && R.every(rate: 30, displayHz: 119.88, sills: true) == 4,
      "a 119.88 or 59.94 Hz display as its round number")
check(R.every(rate: 120, displayHz: 60, sills: true) == 1, "a display slower than the stream: each refresh")
for (rate, hz) in [(60, 75.0), (60, 100), (60, 144), (80, 120), (50, 120), (60, 165), (45, 60)] {
    check(R.every(rate: rate, displayHz: hz, sills: true) == nil, "\(rate) on \(hz) Hz: no even step")
}
check(R.every(rate: 60, displayHz: nil, sills: true) == nil && R.every(rate: 60, displayHz: 0, sills: true) == nil && R.every(rate: 0, displayHz: 120, sills: true) == nil, "no display known, one that reports none, no rate: none")

// The old way, one frame's time: the log's medians in full motion, from the one constant (each within two frames).
for (rate, hz, seen) in [(60, 60.0, 57.0), (75, 75.0, 70.0), (120, 120.0, 107.0), (30, 60.0, 29.0)] {
    let model = delivered(interval: 1 / Double(rate), displayHz: hz, late: R.late)
    check(abs(model - seen) <= 2, "asked one frame's time, the model gives \(String(format: "%.1f", model)) of \(rate): Sill.log's \(Int(seen))")
}
// The rule: the whole rate on a display at the stream's rate, every refresh on one it divides (EvenCap then takes its own),
// about the rate on any other faster one, never under what the old way gave.
for (rate, hz) in [(120, 120.0), (60, 60.0), (75, 75.0), (60, 59.94), (80, 80.0), (30, 30.0)] {
    let got = delivered(interval: R.captureInterval(rate: rate, displayHz: hz, sills: true), displayHz: hz, late: R.late)
    check(got > hz * 0.998 && got < hz * 1.002, "asked by the rule, \(rate) on a \(hz) Hz display: \(String(format: "%.1f", got))")
}
for (rate, hz) in [(60, 120.0), (30, 120.0), (30, 60.0), (24, 120.0)] {
    let got = delivered(interval: R.captureInterval(rate: rate, displayHz: hz, sills: true), displayHz: hz, late: R.late)
    check(got > hz * 0.998 && got < hz * 1.002, "\(rate) on a \(hz) Hz display: every refresh given, \(String(format: "%.1f", got)) a second")
}
for (rate, hz) in [(60, 75.0), (80, 120.0), (24, 60.0), (60, 144.0)] {
    let got = delivered(interval: R.captureInterval(rate: rate, displayHz: hz, sills: true), displayHz: hz, late: R.late)
    let old = delivered(interval: 1 / Double(rate), displayHz: hz, late: R.late)
    check(got > Double(rate) * 0.985 && got < Double(rate) * 1.015 && got >= old,
          "asked by the rule, \(rate) on a \(hz) Hz display: \(String(format: "%.1f", got)) (the old way \(String(format: "%.1f", old)))")
}
// The limit from 120 to 80 on the Virtual Desktop: the capture starts at 80 while the display is still at 120, which then follows
// in place with no second restart: as asked then, it gives every refresh of 80.
do {
    let got = delivered(interval: R.captureInterval(rate: 80, displayHz: 120, sills: true), displayHz: 80, late: R.late)
    check(got > 80 * 0.998 && got < 80 * 1.002 && R.every(rate: 80, displayHz: 80, sills: true) == 1, "asked for 80 on 120 Hz, the display at 80 since: \(String(format: "%.1f", got))")
}
// But 1 ms short of a refresh, and on a real Mac at 90 it lost one in 31 seconds of 35. So it is asked by the rate the display will have, and says that one.
do {
    let hz = R.coming(rate: 80, now: 120, wanted: 80)
    check(hz == 80 && near(R.captureInterval(rate: 80, displayHz: hz, sills: true) * 1000, 6.25), "80 on 120 Hz that is to be 80: asked for half a refresh of 80: \(String(describing: hz))")
    check(R.captureWords(rate: 80, displayHz: hz, sills: true) == "asked every 6.3 ms of a 80 Hz display", "and its line: \(R.captureWords(rate: 80, displayHz: hz, sills: true))")
    let got = delivered(interval: 0.00625, displayHz: 120, late: R.late), after = delivered(interval: 0.00625, displayHz: 80, late: R.late)
    check(got < 120.3 && after > 79.8 && after < 80.2, "no more than the display's 120 till it is there, every refresh of 80 then: \(got) \(after)")
    check(R.coming(rate: 60, now: 80, wanted: 60) == 60 && R.runsOnLine(rate: 80, from: hz, to: 80) == nil, "60 for Low Power Mode too; and nothing more to say once it is there")
    check(R.coming(rate: 60, now: 120, wanted: 60) == 120 && R.coming(rate: 80, now: 80, wanted: 60) == 80 && R.coming(rate: 80, now: 60, wanted: 80) == 60 && R.coming(rate: 80, now: 120, wanted: nil) == 120
          && R.coming(rate: 80, now: 120, wanted: 120) == 120 && R.coming(rate: 80, now: nil, wanted: 80) == nil && R.coming(rate: 40, now: 120, wanted: 80) == 120 && R.coming(rate: 50, now: 120, wanted: 100) == 120,
          "the one it has where the rate divides it, where it goes up, stays or is not known, or where the coming one shows more than the stream")
}
check([(80, 120.0, 80.0), (60, 80, 60), (60, 120, 60), (60, 120, 80), (120, 80, 120), (60, 60, 120)].allSatisfy { !R.startsAgain(rate: $0.0, from: $0.1, to: $0.2) }
      && !R.startsAgain(rate: 60, from: nil, to: 120) && !R.startsAgain(rate: 60, from: 80, to: nil), "a stream already at its rate runs on as the display comes to it, or was even before")
check(R.startsAgain(rate: 60, from: 80, to: 120) && R.startsAgain(rate: 40, from: 100, to: 80), "one that was uneven starts again where the display's refreshes can be counted now: 60, from 80 Hz to 120")
// Its line, printed as it began, named the display's old rate (Noah's Mac, 2026-12-27: "asked every 10.1 ms of a 120 Hz display", at 90 Hz 45 ms later).
check(R.runsOnLine(rate: 80, from: 120, to: 80) == "Desktop: the Virtual Desktop is at 80 Hz now (was 120 Hz as its capture began); it runs on at 80 fps, asked every 11.5 ms.",
      "one that runs on says the display's rate now: \(R.runsOnLine(rate: 80, from: 120, to: 80) ?? "nothing")")
check(R.runsOnLine(rate: 60, from: 80, to: 60) == "Desktop: the Virtual Desktop is at 60 Hz now (was 80 Hz as its capture began); it runs on at 60 fps, asked every 15.7 ms.", "and for 60 begun on 80 Hz")
check(R.runsOnLine(rate: 80, from: 80, to: 80) == nil && R.runsOnLine(rate: 60, from: 59.94, to: 60) == nil && R.runsOnLine(rate: 80, from: nil, to: 80) == nil
      && R.runsOnLine(rate: 80, from: 120, to: nil) == nil && R.runsOnLine(rate: 80, from: 120, to: 0) == nil, "nothing where the rate is the same or not known")
do {
    // Low Power Mode at 80: the stream starts at 60 while the display is at 80 still, which is at 60 a moment later: every refresh, with no second start.
    let got = delivered(interval: R.captureInterval(rate: 60, displayHz: 80, sills: true), displayHz: 60, late: R.late)
    check(got > 60 * 0.998 && got < 60 * 1.002, "asked for 60 on 80 Hz, the display at 60 since: \(String(format: "%.1f", got))")
}
all("never over the rate asked by more than a twentieth or so (a rate just under the display's takes every refresh) where it does not divide the display's, nor over what the display shows, for any rate and display") {
    for rate in stride(from: 24, through: 120, by: 6) { for hz in [30.0, 50, 59.94, 60, 75, 100, 120, 144] {
        for known in [true, false] {
            let got = delivered(interval: R.captureInterval(rate: rate, displayHz: known ? hz : nil, sills: true), displayHz: hz, late: R.late)
            if got > Double(rate) * 1.055, !known || R.every(rate: rate, displayHz: hz, sills: true) == nil { return "\(rate) on \(hz) Hz (known \(known)): \(got)" }
            if got > hz * 1.002 { return "\(rate) on \(hz) Hz (known \(known)): \(got), more than it shows" }
        }
    } }
    return nil
}

print(failures == 0 ? "stream-rate: \(checks) checks passed" : "stream-rate: \(failures) of \(checks) checks FAILED")
exit(failures == 0 ? 0 : 1)
