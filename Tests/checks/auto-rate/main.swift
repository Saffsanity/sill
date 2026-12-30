// Automatic Frame Rate's rule (Sources/SillHost/AutoFrameRate.swift; docs/auto-frame-rate-plan.md), with LinkJudge.swift and StreamProtocol's
// HostSettings.swift as one module (build.sh). usage: check FOLDER LINKS (this folder, for its measurements; model.py's links.txt).
import Foundation

setvbuf(stdout, nil, _IOLBF, 0)
var failures = 0
func check(_ ok: Bool, _ what: String) { print("\(ok ? "ok" : "FAIL") \(what)"); if !ok { failures += 1 } }
func eq<T: Equatable>(_ a: T, _ b: T, _ what: String) { check(a == b, "\(what): \(a)" + (a == b ? "" : " (want \(b))")) }
let folder = CommandLine.arguments[1], links = CommandLine.arguments[2]
func text(_ path: String) -> String { try! String(contentsOfFile: path, encoding: .utf8) }

typealias A = AutoFrameRate
let q = 15_000_000, balanced = A.Load(bitrate: q, keyframe: 250_000)
func second(_ sent: Int, _ withheld: Int = 0, age: Int? = 30, reading: Double? = nil) -> A.Second {
    A.Second(link: .init(sent: sent, withheld: withheld, taken: 0, waiting: 0, heard: true), ageMs: age, reading: reading)
}
let good = second(60), bad = second(30, 30), still = second(0, age: nil)
/// The seconds of `pattern` ("b" bad, "g" good, "s" still) after two that never count: the steps as "at:rate".
func run(_ pattern: String, _ a: inout A, load: A.Load = balanced) -> String {
    var out: [String] = []
    for (i, c) in pattern.enumerated() {
        let n = a.rate
        let s = c == "b" ? second(n / 2, n / 2) : c == "s" ? still : second(n)
        if let m = a.close(s, load: load) { out.append("\(i + 1):\(m.to)") }
    }
    return out.joined(separator: " ")
}
func fresh(_ steps: [Int] = [120, 60, 40, 30]) -> A { var a = A(steps: steps); _ = run("gg", &a); return a }
func n(_ c: Character, _ k: Int) -> String { String(repeating: String(c), count: k) }

// MARK: The steps

eq(A.steps(top: 120), [120, 60, 40, 30], "from 120")
eq(A.steps(top: 120, screens: [120, 120]), [120, 60, 40, 30], "from 120 on screens of 120")
eq(A.steps(top: 80, screens: [120, 80]), [80, 40], "from 80 only 40")
eq(A.steps(top: 60, screens: [60]), [60, 30], "on a 60 Hz screen 60 and 30")
eq(A.steps(top: 60, screens: [120, 60]), [60, 30], "a 60 Hz display on the Mac, the same")
eq(A.steps(top: 120, screens: [0, 120]), [120, 60, 40, 30], "a display that says no rate holds nothing"); eq(A.steps(top: 60, screens: [120]), [60, 40, 30], "held to 60 away from home, on a screen of 120")
eq(A.steps(top: 40), [40, 30], "from 40"); eq(A.steps(top: 30), [30], "from 30 nothing"); eq(A.steps(top: 24), [24], "a 24 Hz display: nothing")
for top in 24...120 { for hz in [0, 60, 120] where A.steps(top: top, screens: [hz]).dropFirst().contains(where: { $0 < 30 || $0 >= top }) { check(false, "a step from \(top) under 30 or not down") } }
check(true, "from no rate a step under 30, or up")

// MARK: Down

do {
    var a = fresh(); eq(run("bbbbb" + n("g", 60), &a), "", "5 bad seconds in a row: nothing")
    a = fresh(); eq(run("bbbbbb", &a), "6:60", "6 in a row: to half")
    a = fresh(); eq(run("bbbggbbb", &a), "8:60", "6 of 8")
    a = fresh(); eq(run("bbbgggbbbgg", &a), "", "6 of 9: nothing")
    a = fresh(); eq(run("bbggggbbggggbbggggbbg", &a), "", "8 of 20: nothing")
    a = fresh(); eq(run("bbggggbbggggbbggggbbgb", &a), "", "9 of 21, 8 in the last 20: nothing")
    a = fresh(); eq(run("bbgggbbgggbbgggbbgb", &a), "19:60", "9 of 20")
    a = fresh([80, 40]); eq(run("bbbbbb", &a), "6:40", "80 to 40")
    a = fresh([60, 40, 30]); eq(run("bbbbbb", &a), "6:30", "60 to 30, not 40")
    a = fresh([60, 30]); eq(run(n("b", 60), &a), "6:30", "at the lowest and still bad: it stays")
    a = A(steps: [120, 60, 40, 30]); eq(run(n("b", 16), &a), "8:60 16:30", "from the start and after a step, 2 seconds do not count")
    a = fresh([30]); eq(run(n("b", 90) + n("g", 90), &a), "", "30 alone never moves")
}
// Late pictures, by the usual one's age.
do {
    func late(_ first: Int, _ then: Int, sent: Int = 60) -> Int? {
        var a = fresh([60, 30])
        for _ in 0..<4 { _ = a.close(second(60, age: first), load: balanced) }
        for i in 1...30 { if a.close(second(sent, age: then), load: balanced) != nil { return i } }
        return nil
    }
    eq(late(30, 230), nil, "200 ms later than the best second is not late"); eq(late(30, 231), 6, "201 is")
    eq(late(0, 201), 6, "201 beside 0"); eq(late(400, 340), nil, "a slow start counts as 150: 340 is not late"); eq(late(400, 351), 2, "351 is, as 400 was")
    eq(late(30, 900, sent: 30), nil, "30 pictures a second and late: no lower rate would send fewer"); eq(late(30, 900, sent: 31), 6, "31: one would")
    var a = fresh([60, 30])
    _ = a.close(second(60, age: 100), load: balanced)
    for _ in 0..<70 { _ = a.close(second(60, age: 250), load: balanced) }       // the best second is a minute old: 150 counts now
    eq(a.rate, 60, "250 beside a best of 100 a minute ago stays"); var m = 0
    for _ in 0..<20 where a.close(second(60, age: 345), load: balanced) != nil { m += 1 }
    eq(m, 0, "345 a minute later is not late: the best second is the last minute's")
    a = fresh(); eq((0..<40).compactMap { _ in a.close(second(6, 6), load: balanced) }.count, 0, "a page that hardly changes, most of it kept back: nothing")
    a = fresh(); eq((0..<40).compactMap { _ in a.close(second(118, 2), load: balanced) }.count, 0, "2 pictures of 120 kept back: nothing")
}
// One slow keyframe every 4 seconds, and Wi-Fi gone for 3 or 5 seconds every minute.
do {
    var a = fresh(); eq(run(String(repeating: "bggg", count: 30), &a), "", "a bad second at each keyframe, 1 of 4: nothing")
    for gone in [3, 5] { a = fresh(); eq(run(String(repeating: n("b", gone) + n("g", 60 - gone), count: 10), &a), "", "gone for \(gone) s every minute: nothing") }
}

// The device's clock and the Mac's: an age no older than the round trip.
eq(A.usual(ageMs: 30, rttMs: 45), 30, "30 ms old, 45 there and back"); eq(A.usual(ageMs: 1030, rttMs: 45), 45, "a device's clock a second ahead")
eq(A.usual(ageMs: 0, rttMs: 400), 400, "one that is behind"); eq(A.usual(ageMs: 300, rttMs: -1), 300, "no answer to a ping"); eq(A.usual(ageMs: -1, rttMs: 45), nil, "no picture")
do {
    var a = fresh([60, 30]); var m = 0
    for _ in 0..<60 where a.close(second(60, age: A.usual(ageMs: 1030, rttMs: 45)), load: balanced) != nil { m += 1 }
    eq(m, 0, "a clock a second ahead on a good connection: nothing")
}

// MARK: Up

do {
    var a = fresh(); eq(run("bbbbbb" + n("g", 40), &a), "6:60 38:120", "up after 30 good seconds, the first 2 not counted")
    a = fresh(); eq(run("bbbbbb" + n("g", 31) + "b" + n("g", 31), &a), "6:60 68:120", "a bad second starts them again")
    // With readings: room for 60 is 15 + 0.5 Mbit/s with a fifth to spare.
    func up(_ readings: [Double]) -> Int? {
        var a = fresh([60, 30]); _ = run("bbbbbb", &a)
        for i in 1...60 { if a.close(second(30, reading: i <= readings.count ? readings[i - 1] : nil), load: balanced) != nil { return i } }
        return nil
    }
    eq(up([]), 32, "no reading: 30 good seconds"); eq(up([19.4, 19.4]), 17, "the keyframes show room: 15"); eq(up([19.3, 19.3]), 32, "a hair too little: 30")
    eq(up([90]), 32, "one reading alone: 30"); eq(up([90, 10, 9, 8, 7]), 32, "one odd reading among five decides nothing")
    eq(up([90, 90, 8, 8, 8, 8, 8]), 32, "readings from before five others are gone")
    a = fresh(); eq(run("bbbbbb" + n("g", 2) + n("b", 6) + n("g", 400), &a), "6:60 14:30 46:40 76:60 106:120", "one step at a time: 40, 60, 120")
    a = fresh(); eq(run("bbbbbb" + n("s", 300), &a), "6:60 38:120", "on a still picture it comes back one step")
    a = fresh(); eq(run("bbbbbb" + "gg" + n("b", 6) + n("s", 600), &a), "6:60 14:30 46:40", "and no further until that one was in motion")
    eq(run(n("g", 10), &a), "10:60", "ten seconds in motion later the next")
}
// A try.
do {
    var a = fresh(); _ = run("bbbbbb" + n("g", 32), &a); eq(a.rate, 120, "trying 120")
    var b = a; eq(run("bb", &b), "2:60", "bad twice at once: back"); eq(b.wait, 60, "and the wait doubles")
    b = a; eq(run("gbgb", &b), "4:60", "2 of 3: back"); b = a; eq(run("bggbggbgg", &b), "", "1 of 3: it stays")
    b = a; eq(run(n("g", 9) + "bb", &b), "", "after ten good seconds it is no try any more: 2 bad ones are nothing")
    b = a; eq(run(n("g", 11) + "bbbbbb", &b), "17:60", "down again within a minute of it"); eq(b.wait, 60, "the wait doubles for that too")
    b = a; eq(run(n("g", 60) + "bbbbbb", &b), "66:60", "down later than a minute"); eq(b.wait, 30, "it does not")
    b = a; eq(run(n("s", 58) + "bb", &b), "60:60", "a still try lasts a minute"); b = a; eq(run(n("s", 60) + "bb", &b), "", "and no longer")
    b = a; for _ in 0..<5 { _ = run("bb", &b); _ = run(n("g", b.wait + 2), &b) }; eq(b.wait, 240, "the wait goes to 4 minutes and no further")
    eq(b.rate, 120, "and then it tries again"); _ = run(n("g", 238), &b); eq(b.wait, 240, "after 238 good seconds up there still 4 minutes")
    _ = run("gg", &b); eq(b.wait, 30, "after 4 minutes up there 30 seconds again")
}
// A reading that brought a try forward and was wrong brings no second one until it shows a quarter more.
do {
    var a = fresh([60, 30]); _ = run("bbbbbb", &a)
    func seconds(_ reading: Double, _ k: Int) -> Int? { for i in 1...k { if a.close(second(a.rate, reading: reading), load: balanced) != nil { return i } }; return nil }
    eq(seconds(25, 60), 17, "25 read: tried after 15"); _ = run("bb", &a); eq(a.rate, 30, "it did not hold")
    eq(seconds(25, 100), 62, "25 read again: the whole wait, 60"); _ = run("bb", &a)
    eq(seconds(32, 100), 17, "32 read: at once")
}

// MARK: What the person and the Mac do

do {
    var a = fresh(); _ = run("bbbbbb", &a)
    a.follow([60, 30]); eq([a.rate, a.held ?? 0], [60, 0], "60 of 120, and the Mac's limit comes to 60: at the top"); a.follow([120, 60, 40, 30]); eq(a.rate, 120, "and back: the top")
    _ = run("ggbbbbbb", &a); _ = run("ggbbbbbb", &a); eq(a.rate, 30, "at 30"); a.follow([80, 40]); eq(a.rate, 40, "of 80 and 40 the lowest")
    a.follow([40, 30]); eq(a.rate, 40, "the top of 40 and 30"); var b = fresh(); b.follow([80, 40]); eq(b.held, nil, "from the top it stays at the top")
    a = fresh(); _ = run("bbbbb", &a); a.restarted(); eq(run("bbb", &a), "3:60", "a restart: 2 seconds do not count, those before it do")
    a = fresh(); _ = run("bbbbb", &a); eq(run("b", &a, load: .init(bitrate: 8_000_000)), "", "another quality: judged afresh")
    eq(a.rate, 120, "from the rate it holds"); a = fresh(); _ = run("bbbbbb" + n("g", 32) + "bb", &a); eq(a.wait, 60, "a doubled wait")
    _ = run("g", &a, load: .init(bitrate: 8_000_000)); eq([a.wait, a.rate], [30, 60], "is over with another quality, the rate stays")
}
eq(A.reading(keyframe: 250_000, usualMs: 46, worstMs: 246), 10, "a keyframe of 250 kB that came 200 ms late: 10 Mbit/s")
eq(A.reading(keyframe: 250_000, usualMs: 46, worstMs: 51), nil, "5 ms late: nothing to read"); eq(A.reading(keyframe: 0, usualMs: 46, worstMs: 246), nil, "no keyframe")
eq(A.reading(keyframe: 250_000, usualMs: -1, worstMs: 246), nil, "no age said")
eq(A.Load(bitrate: q, keyframe: 250_000).mbps(at: 60), 15.5, "Balanced at 60 with its keyframes"); eq(A.Load(bitrate: q).mbps(at: 30), 7.5, "at 30 half")

// MARK: The log's lines

for (m, want) in [(A.Move(from: 60, to: 30, why: .late(6, of: 8)), "Frame Rate: 60 → 30 fps for iPad (6 of 8 seconds late)."),
                  (A.Move(from: 30, to: 40, why: .room), "Frame Rate: 30 → 40 fps for iPad (there is room again)."),
                  (A.Move(from: 30, to: 40, why: .steady(30)), "Frame Rate: 30 → 40 fps for iPad (steady for 30 s, trying)."),
                  (A.Move(from: 40, to: 30, why: .back(wait: 60)), "Frame Rate: 40 → 30 fps for iPad (40 did not hold; the next try after 60 good seconds).")] {
    eq(A.line(m, device: "iPad"), want, "the line")
}

// MARK: The plan's ten minutes, second by second, on connections of a known speed (Balanced, from 120)

func tenMinutes(_ what: String, _ want: String, badAtMost: Int, readings: Bool = true, shows: Double? = nil, _ cap: (Int) -> Double) {
    var a = A(steps: [120, 60, 40, 30]), moves: [String] = [], shorts = 0
    for t in 0..<600 {
        let r = a.rate, c = cap(t), short = balanced.mbps(at: r) > c
        if short { shorts += 1 }
        let reading = readings && t % 4 == 0 && !short ? (shows ?? c * 0.9) : nil
        if let m = a.close(second(short ? r / 4 : r, short ? r - r / 4 : 0, reading: reading), load: balanced) { moves.append("\(t):\(m.to)") }
    }
    eq(moves.joined(separator: " "), want, what); check(shorts <= badAtMost, "\(what): \(shorts) bad seconds of 600")
}
tenMinutes("50 all along", "", badAtMost: 0) { _ in 50 }
tenMinutes("20 all along", "7:60 39:120 41:60 103:120 105:60 227:120 229:60 471:120 473:60", badAtMost: 16) { _ in 20 }
tenMinutes("10 all along", "7:60 15:30 47:40 49:30 111:40 113:30 235:40 237:30 479:40 481:30", badAtMost: 24) { _ in 10 }
tenMinutes("5 all along: to 30, too little, and it stays there", "7:60 15:30", badAtMost: 600) { _ in 5 }
tenMinutes("100, 12 s at 5", "65:60 86:120", badAtMost: 12) { 60..<72 ~= $0 ? 5 : 100 }
tenMinutes("100, 10 for three minutes", "65:60 73:30 105:40 107:30 169:40 171:30 244:40 259:60 274:120", badAtMost: 18) { 60..<240 ~= $0 ? 10 : 100 }
tenMinutes("gone for 3 s every minute", "", badAtMost: 30) { $0 % 60 < 3 ? 0.1 : 100 }
tenMinutes("gone for 5 s every minute", "", badAtMost: 50) { $0 % 60 < 5 ? 0.1 : 100 }
tenMinutes("20 for a minute, then 100 that reads 8: a wrong reading holds nothing for good", "7:60 39:120 41:60 103:120", badAtMost: 10, shows: 8) { $0 < 60 ? 20 : 100 }
tenMinutes("10 all along, no reading", "7:60 15:30 47:40 49:30 111:40 113:30 235:40 237:30 479:40 481:30", badAtMost: 24, readings: false) { _ in 10 }

// MARK: The measured runs (docs/auto-frame-rate-plan.md's table; Scripts/pacing, one of each): when each would have stepped down

/// After how many seconds, of 25 from the 8th; nil never. (The rate as it ran: a run at 30 alone has no lower step, so its bad seconds are counted.)
var downs: [String: Int?] = [:]
for l in text(folder + "/runs.txt").split(separator: "\n") {
    let w = l.split(separator: " "), name = String(w[0]), rate = Int(name.split(separator: "-").last!)!
    var a = A(steps: [rate, 24]); _ = a.close(second(0, age: nil), load: balanced); _ = a.close(second(0, age: nil), load: balanced)
    var at: Int?
    for (i, s) in w.dropFirst().enumerated() where at == nil {
        let v = s.split(separator: "/", omittingEmptySubsequences: false).map { Int($0) }
        if a.close(second(v[0]!, v[1]!, age: v[2].flatMap { A.usual(ageMs: $0, rttMs: v[3] ?? -1) }), load: balanced) != nil { at = i }
    }
    downs[name] = .some(at)
}
eq(downs.count, 79, "measured runs")
let fits = ["A-10-120", "A-10-80", "A-10-60", "A-10-40", "A-10-30", "A-5-60", "A-5-40", "A-5-30", "A-3-30", "H-10-30", "H-20-60", "H-20-40", "H-20-30",
            "H-50big-120", "H-50big-80", "H-50big-60", "H-50big-40", "H-50big-30", "H-10big-30", "H-20big-60", "H-50-80", "H-50-60", "H-50-40", "H-50-30"]
    + ["saw100", "saw250"].flatMap { s in [120, 80, 60, 40, 30].map { "H-\(s)-\($0)" } }
let slowly: [String: Int] = ["H-10-40": 14, "H-20-80": 17]
for (name, at) in downs.sorted(by: { $0.key < $1.key }) {
    if fits.contains(name) { check(at.flatMap { $0 } == nil, "\(name) fits: no step (\(at.flatMap { $0 }.map(String.init) ?? "none"))") }
    else if let want = slowly[name] { eq(at.flatMap { $0 } ?? -1, want, "\(name) nearly fits: down after \(want) s") }
    else { check(at.flatMap { $0 }.map { 5...7 ~= $0 } ?? false, "\(name) does not fit: down after \(at.flatMap { $0 }.map(String.init) ?? "never") s") }
}

// MARK: This rule on Noah's own log (December 25 to 28, 52,045 seconds of streaming, 106 of them short)

do {
    let l = text(folder + "/log.txt").split(separator: "\n"), total = Int(l[0])!
    var short: [Int: (Int, Int)] = [:], at = 0
    for s in l[1].split(separator: " ") { let v = s.split(whereSeparator: { ":/".contains($0) }).map { Int($0)! }; at += v[0]; short[at] = (v[1], v[2]) }
    eq([total, short.count], [52_045, 106], "the log's seconds, and its short ones")
    var a = A(steps: [120, 60, 40, 30]), down = 0, up = 0
    for t in 0..<total {
        let s = short[t].map { second($0.0, $0.1) } ?? second(a.rate)
        if let m = a.close(s, load: balanced) { if m.to < m.from { down += 1 } else { up += 1 } }
    }
    eq([down, up], [1, 1], "in the whole log one step down, and one back up"); eq(a.rate, 120, "at 120 at its end")
}

// MARK: The model (model.py), on 400 made-up connections

do {
    var a = A(steps: [30]), name = "", seconds = 0, wrong: [String] = [], steps = 0, lost = false
    for l in text(links).split(separator: "\n") {
        if l.hasPrefix("=") {
            let w = l.dropFirst(2).split(separator: ";"); name = String(w[0]); lost = false
            a = A(steps: w[1].split(separator: "/").map { Int($0)! }); continue
        }
        let v = l.split(separator: ",", omittingEmptySubsequences: false)
        if v[5] == "r" { a.restarted() } else if !v[5].isEmpty { a.follow(v[5].split(separator: "/").map { Int($0)! }) }
        let s = second(Int(v[0])!, Int(v[1])!, age: Int(v[2]), reading: Double(v[3]))
        if a.close(s, load: .init(bitrate: Int(v[4])!, keyframe: 250_000)) != nil { steps += 1 }
        seconds += 1
        if a.rate != Int(v[6])!, !lost { lost = true; wrong.append("connection \(name), line \(seconds): \(a.rate), the model \(v[6])") }
    }
    eq(wrong.first ?? "none", "none", "\(seconds) seconds of made-up connections, \(steps) steps, against the model")
    check(steps > 1500, "enough steps among them")
}

// MARK: Random connections: never more than so many steps, never under 30, and at the top once there is room

do {
    var x: UInt64 = 88172645463325252
    func random(_ n: Int) -> Int { x ^= x << 13; x ^= x >> 7; x ^= x << 17; return Int(x % UInt64(n)) }
    var most = 0, under = 0, notBack = 0, slowest = 0
    for _ in 0..<500 {
        var a = A(steps: [[120, 60, 40, 30], [80, 40], [60, 30]][random(3)]), moves: [Int] = [], cap = 50.0
        for t in 0..<900 {
            if random(15) == 0 { cap = [2.0, 6, 9, 12, 18, 30, 60][random(7)] }
            let c = t >= 500 ? 100 : cap, r = a.rate, short = balanced.mbps(at: r) > c
            if a.close(second(short ? r / 3 : r, short ? r - r / 3 : 0, reading: t % 4 == 0 && !short ? c * 0.9 : nil), load: balanced) != nil { moves.append(t) }
            if a.rate < 30 { under += 1 }
            if a.held != nil, t >= 500 { slowest = max(slowest, t - 500) }
        }
        for m in moves { most = max(most, moves.filter { $0 >= m && $0 < m + 60 }.count) }
        if a.held != nil { notBack += 1 }
    }
    eq([under, notBack], [0, 0], "500 random connections: under 30, and not back at the top"); check(most <= 8, "at most \(most) steps in any minute")
    check(slowest <= 70, "back at the top \(slowest + 1) s after there is room for good, at the slowest")
}

// MARK: The Mac's devices (AutoFrameRates)

do {
    typealias R = AutoFrameRates<Int>
    let steps = [120, 60, 40, 30], b = second(10, 50), g = second(120)
    func feed(_ r: inout R, _ id: Int, _ s: A.Second, _ n: Int, load: A.Load = balanced, steps: [Int] = steps, now: R.Now = .init()) -> [Int] {
        (0..<n).compactMap { _ in r.close(id, s, load: load, steps: steps, now: now)?.to }
    }
    /// Device 1 on Automatic from 120, held to 60.
    func held() -> R { var r = R(); r.says(1, automatic: true, asks: 120); _ = feed(&r, 1, b, 8); return r }
    var r = R(); r.says(1, automatic: false, asks: 120)
    eq(feed(&r, 1, b, 60), [], "a device that did not ask, on a bad connection: no step"); eq([r.asks(1, 120), r.ids.count], [120, 0], "it gets what it asks for, and is not watched")
    r.says(2, automatic: true, asks: 120); eq(feed(&r, 2, b, 8), [60], "one that did steps down"); eq([r.asks(1, 120), r.asks(2, 120)], [120, 60], "the other one beside it is not touched")
    eq(r.asks(2, 30), 30, "never more than it asks"); check(r.holds, "one is held"); eq(r.ids, [2], "and watched")
    r = held(); r.says(1, automatic: true, asks: 120); eq(r.asks(1, 120), 60, "its viewport again, a turn: the rate stays")
    r.says(1, automatic: false, asks: 60); eq(r.asks(1, 60), 60, "a rate the person picks: exactly that"); check(!r.holds && r.ids.isEmpty, "with no rule")
    r = held(); r.says(1, automatic: false, asks: 120); eq(r.asks(1, 120), 120, "120 picked while held to 60: 120 at once"); eq(feed(&r, 1, b, 60), [], "and it stays")
    r = held(); r.says(1, automatic: true, asks: 60); eq(r.asks(1, 60), 60, "it asks for another top (away from home, Low Power Mode): that one"); check(!r.holds, "whole")
    r = held(); r.limitChanged(); eq(r.asks(1, 120), 120, "the Mac's Frame Rate changed by a person: tried whole"); eq(feed(&r, 1, b, 7, steps: [80, 40]), [], "and judged from the start")
    eq(feed(&r, 1, b, 1, steps: [80, 40]), [40], "under the new one")
    r = held(); eq(feed(&r, 1, g, 1, steps: [60, 30]), [], "the display that shows is a 60 Hz one"); check(!r.holds, "60 is the top there: nothing held")
    r = held(); r.left(1); eq(r.asks(1, 120), 120, "it left"); eq(feed(&r, 1, b, 60), [], "a second of it that comes late does nothing"); check(!r.holds && r.ids.isEmpty, "it is gone")
    r = held(); r.allLeft(); check(!r.holds && r.ids.isEmpty, "all left")
    // What keeps a second from counting: with each, sixty bad ones are nothing, and the first two after it are not counted either.
    let no: [(String, R.Now)] = [("nothing streams, or a locked Mac's still", .init(streams: false)), ("the stream starts again: a pick, a turn, a setting, the Virtual Desktop made again", .init(changing: true)),
                                 ("a device records", .init(recording: true)), ("nobody looks at its picture", .init(watched: false))]
    for (what, now) in no {
        r = held(); eq(feed(&r, 1, b, 60, now: now), [], "\(what): no step down"); eq(r.asks(1, 120), 60, "\(what): the rate stays")
        r = held(); eq(feed(&r, 1, second(60), 400, now: now), [], "\(what): none up")
        r = R(); r.says(1, automatic: true, asks: 120); _ = feed(&r, 1, g, 2); _ = feed(&r, 1, b, 5); eq(feed(&r, 1, b, 5, now: now) + feed(&r, 1, b, 2), [], "\(what): the first two seconds after it do not count")
        eq(feed(&r, 1, b, 1), [60], "\(what): the third does, with those before it")
    }
    r = R(); r.says(1, automatic: true, asks: 120); _ = feed(&r, 1, g, 2); _ = feed(&r, 1, b, 5); r.restarted()
    eq(feed(&r, 1, b, 2), [], "a restart for something else: two seconds do not count"); eq(feed(&r, 1, b, 1), [60], "then on")
    // A step under way: the seconds that come meanwhile find `changing`, so no second step can begin in it.
    r = R(); r.says(1, automatic: true, asks: 120); r.says(2, automatic: true, asks: 120); _ = feed(&r, 1, b, 7); _ = feed(&r, 2, b, 7)
    eq(feed(&r, 1, b, 1), [60], "two devices on Automatic, both late: the first steps"); eq(feed(&r, 2, b, 1, now: .init(changing: true)), [], "the second not in the same moment")
    eq([r.asks(1, 120), r.asks(2, 120)], [60, 120], "so the stream both share stays for the second as it is"); eq(feed(&r, 2, b, 3), [60], "and steps with it seconds later")
    // Random: never more than what is asked, never under 30, never for a device that did not ask.
    var x: UInt64 = 0x9E3779B97F4A7C15; func random(_ n: Int) -> Int { x ^= x << 13; x ^= x >> 7; x ^= x << 17; return Int(x % UInt64(n)) }
    var wrong = 0; r = R(); var asks = [0: 120, 1: 60, 2: 120, 3: 80], auto = [0: true, 1: true, 2: false, 3: true], limit = 120
    for i in asks.keys { r.says(i, automatic: auto[i]!, asks: asks[i]!) }
    for _ in 0..<200_000 {
        let i = random(4)
        switch random(400) {
        case 0: asks[i] = [30, 60, 80, 120][random(4)]; auto[i] = random(3) > 0; r.says(i, automatic: auto[i]!, asks: asks[i]!)
        case 1: limit = [30, 40, 60, 80, 120][random(5)]; r.limitChanged()
        case 2: r.restarted()
        default:
            let now = R.Now(changing: random(20) == 0, recording: random(50) == 0), before = r.asks(i, asks[i]!)
            let m = r.close(i, random(3) > 0 ? b : second(60), load: balanced, steps: A.steps(top: min(limit, asks[i]!)), now: now)
            if m != nil, !now.counts || !auto[i]! { wrong += 1 }
            if m == nil, r.asks(i, asks[i]!) < before, now.counts == false { wrong += 1 }
        }
        for k in asks.keys { let a = r.asks(k, asks[k]!); if a > asks[k]! || a < 30 || (!auto[k]! && a != asks[k]!) { wrong += 1 } }
    }
    eq(wrong, 0, "200,000 random moments of four devices")
}

print(failures == 0 ? "all ok" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
