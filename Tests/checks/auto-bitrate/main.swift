// Automatic Quality's rule (AutoBitrate) and its reading of a connection (LinkReading), Sources/SillHost/AutoBitrate.swift
// (docs/auto-bitrate-plan.md): by themselves, second by second, then running against the host's own pacing on made-up connections (link.swift),
// each beside the same connection without the rule. Made-up pictures, no encoder, virtual time.
import Foundation

setvbuf(stdout, nil, _IOLBF, 0)
var failures = 0
func check(_ ok: Bool, _ what: String) {
    print("\(ok ? "ok" : "FAIL") \(what)")
    if !ok { failures += 1 }
}
func eq<T: Equatable>(_ a: T, _ b: T, _ what: String) { check(a == b, "\(what): \(a)" + (a == b ? "" : " (want \(b))")) }

// MARK: The rule, second by second

typealias Rule = AutoBitrate
let top = 15_000_000
/// A second at 60: `kept` pictures kept back, the usual one `age` ms old, and the reading; `share` of the bits used.
func second(_ rule: Rule, kept: Int = 0, age: Int? = 30, kbps: Int? = nil, sent: Int = 60, waiting: Int = 0, queued: Int = 0, share: Double = 0.9,
            crossed: Bool = true, heard: Bool = true) -> Rule.Second {
    .init(link: .init(sent: sent - kept, withheld: kept, taken: Int(Double(rule.bits) / 8 * share), waiting: waiting, heard: heard), ageMs: age,
          carriedKbps: kbps, queued: queued, crossed: crossed)
}
extension AutoBitrate {
    mutating func good(_ n: Int = 1, share: Double = 0.9) -> [Move] {
        (0..<n).compactMap { _ in close(second(self, share: share), load: .init(fps: 60, running: bits)) }
    }
    mutating func bad(_ kbps: Int?, queued: Int = 0, keyframe: Int = 0) -> Move? {
        close(second(self, kept: 30, age: 30, kbps: kbps, queued: queued), load: .init(fps: 60, keyframe: keyframe, running: bits))
    }
}
/// Good seconds until the next step up.
func untilUp(_ r: inout Rule) -> Int { (1...999).first { _ in !r.good().isEmpty } ?? 999 }
/// A rule that went down once, after `good` seconds, to what `kbps` leaves, and has settled.
func lowered(_ kbps: Int, top: Int = top) -> Rule {
    var r = Rule(top: top)
    _ = r.good(5)
    _ = r.bad(kbps); _ = r.bad(kbps)
    _ = r.good(Rule.settles)
    return r
}

do {
    var r = Rule(top: top)
    eq(r.bits, top, "it starts at the Quality picked")
    check(!r.holds, "and holds nothing then")
    eq(r.good(300).count, 0, "five good minutes: no step")
    eq(r.bad(9000), nil, "one bad second: no step")
    _ = r.good(2)
    eq(r.bad(9000), nil, "a bad second, two good ones, a bad one: no step")
    _ = r.good()
    let m = r.bad(9000)
    eq(m, Rule.Move(from: top, to: 7_200_000, why: .late(kbps: 9000)), "2 bad seconds of 3: to 80 % of what was carried")
    check(r.holds, "it holds the stream lower now")
}
do {
    var r = Rule(top: top)
    eq(r.close(second(r, kept: 2), load: .init(fps: 60, running: r.bits)), nil, "2 pictures kept back")
    eq(r.close(second(r, kept: 2), load: .init(fps: 60, running: r.bits)), nil, "twice: no bad second")
    for _ in 0..<5 { _ = r.close(second(r, age: 30), load: .init(fps: 60, running: r.bits)) }
    eq(r.close(second(r, age: 230), load: .init(fps: 60, running: r.bits)), nil, "pictures 200 ms later than the best")
    eq(r.close(second(r, age: 230), load: .init(fps: 60, running: r.bits)), nil, "twice: not late")
    _ = r.close(second(r, age: 231, kbps: 9000), load: .init(fps: 60, running: r.bits))
    check(r.close(second(r, age: 231, kbps: 9000), load: .init(fps: 60, running: r.bits)) != nil, "a millisecond more, twice: late")
}
do {
    var r = Rule(top: top)
    _ = r.close(second(r, age: 900, kbps: 9000), load: .init(fps: 60, running: r.bits))
    check(r.close(second(r, age: 900, kbps: 9000), load: .init(fps: 60, running: r.bits)) != nil, "slow from its first picture: late, whatever its best is")
    var s = Rule(top: top)
    for _ in 0..<5 { _ = s.close(second(s, age: 10), load: .init(fps: 60, running: s.bits)) }
    for _ in 0..<60 { _ = s.close(second(s, age: 150), load: .init(fps: 60, running: s.bits)) }
    _ = s.close(second(s, age: 300), load: .init(fps: 60, running: s.bits))
    eq(s.close(second(s, age: 300), load: .init(fps: 60, running: s.bits)), nil, "the best second is the last minute's")
}
do {
    var r = Rule(top: top)
    _ = r.bad(nil)
    eq(r.bad(nil)?.to, 10_500_000, "no reading: to 70 %")
    r = Rule(top: top)
    _ = r.bad(14_900)
    eq(r.bad(14_900)?.to, 11_920_000, "it carried nearly all: to 80 % of that")
    r = Rule(top: top)
    _ = r.bad(18_000)
    eq(r.bad(18_000)?.to, 12_000_000, "it carried more: by a fifth all the same")
    r = Rule(top: top)
    _ = r.bad(22_500)
    eq(r.bad(22_500)?.to, 12_000_000, "one and a half times what is asked: still a step")
    r = Rule(top: top)
    _ = r.bad(22_501)
    eq(r.bad(22_501), nil, "more than that: gone for a moment, no step")
    eq(r.bad(9000), nil, "and those seconds are forgotten")
    r = Rule(top: top)
    _ = r.bad(23_000, keyframe: 250_000)
    check(r.bad(23_000, keyframe: 250_000) != nil, "the keyframes are asked for too")
    r = Rule(top: top)
    _ = r.bad(500)
    eq(r.bad(500)?.to, Rule.least, "never under the least")
}
do {
    let f = Rule.fits(carried: 10_000_000, fill: 0.8, keyframe: 250_000, at: 15_000_000)
    let keys = 250_000 * 8 / 4 * (f / 15_000_000).squareRoot()
    check(abs(f + keys - 8_000_000) < 1, "what fits, with a keyframe every 4 s that shrinks as the bits' root: \(Int(f)) and \(Int(keys))")
    var r = Rule(top: top)
    _ = r.bad(10_000, keyframe: 250_000)
    eq(r.bad(10_000, keyframe: 250_000)?.to, Int(f.rounded()), "the step goes there")
}
do {
    var r = Rule(top: top)
    _ = r.bad(8000, queued: 1_000_000)
    eq(r.bad(8000, queued: 1_000_000)?.pause, 0.95, "1 MB waits at 8 Mbit/s: nothing encoded for a second, less what is always on its way")
    r = Rule(top: top)
    _ = r.bad(1000, queued: 1_000_000)
    eq(r.bad(1000, queued: 1_000_000)?.pause, 3, "3 seconds at the most")
    r = Rule(top: top)
    _ = r.bad(8000, queued: 149_000)
    eq(r.bad(8000, queued: 149_000)?.pause, 0, "under 0.1 s: none")
    r = Rule(top: top)
    _ = r.bad(nil, queued: 1_000_000)
    eq(r.bad(nil, queued: 1_000_000)?.pause, 0, "no reading: none")
}
do {
    var r = Rule(top: top)
    _ = r.bad(9000); _ = r.bad(9000)
    eq([r.bad(9000), r.bad(9000)], [nil, nil], "2 seconds after a step do not count")
    eq(r.bad(9000), nil, "nor does the first after them alone")
    check(r.bad(9000) != nil, "the next does")
    // What waited still goes: up to 6 seconds more.
    for (waiting, age) in [(16 * 1024, 30), (0, 900)] {
        r = Rule(top: top)
        _ = r.good(3)
        _ = r.bad(9000); _ = r.bad(9000)
        var n = 0
        while n < 30, r.close(second(r, kept: 30, age: age, kbps: 5000, waiting: waiting), load: .init(fps: 60, running: r.bits)) == nil { n += 1 }
        eq(n, 2 + 6 + 1, "\(waiting) bytes waiting, \(age) ms old: seconds before the next step")
    }
    r = Rule(top: top)
    _ = r.good(3)
    r.restarted()
    eq([r.bad(5000), r.bad(5000), r.bad(5000)], [nil, nil, nil], "a stream that started again: 2 seconds do not count")
    check(r.bad(5000) != nil, "then they do")
    r.restarted()
    let old = { r.close(second(r, kept: 30, age: 900, kbps: 2000, waiting: 100_000), load: .init(fps: 60, running: r.bits)) }
    eq([old(), old(), old()], [nil, nil, nil], "just after a step too")
    check(old() != nil, "and what waited before it is not waited for")
}
do {
    // At the least: only what waits goes first.
    var r = Rule(top: top)
    _ = r.bad(500); _ = r.bad(500)
    _ = r.good(2)
    _ = r.bad(700, queued: 100_000)
    let m = r.bad(700, queued: 100_000)
    check(m?.from == Rule.least && m?.to == Rule.least && m?.why == .least && (m?.pause ?? 0) > 1, "the least and late still: the queue empties, nothing else")
    _ = r.good(2)
    _ = r.bad(700)
    eq(r.bad(700), nil, "with nothing waiting: nothing")
    _ = r.good(2)
    eq(untilUp(&r), Rule.firstWait, "and up from there only as a try: it was late at that")
}

// MARK: Up

do {
    var r = lowered(9000)
    eq(r.bits, 7_200_000, "down to 7.2 of 15")
    // 0.9 of 9 is 8.1: a fifth more is past that, so it is a try, after 15.
    eq(r.good(14).count, 0, "near what it carried: nothing for 14 good seconds")
    eq(r.good().first, Rule.Move(from: 7_200_000, to: 8_640_000, why: .trying), "then a try, a fifth up")
    eq(r.bad(9000), nil, "a bad second in the try")
    eq(r.bad(9000), Rule.Move(from: 8_640_000, to: 7_200_000, why: .back(wait: 30)), "two: back to where it was, and twice the wait")
    _ = r.good(Rule.settles)
    eq(r.good(29).count, 0, "29 good seconds")
    eq(r.good().first?.why, .trying, "the 30th tries again")
    eq(r.good(7).count, 0, "it is tried for 8 seconds")
    eq(r.good().first, Rule.Move(from: 8_640_000, to: 10_368_000, why: .room), "it holds: past what was carried and what failed, up at once")
    eq(r.wait, Rule.firstWait, "and the wait is the first again")
}
do {
    var r = lowered(9000)
    var waits: [Int] = []
    for _ in 0..<8 {
        _ = untilUp(&r)
        _ = r.bad(9000)
        if case .back(let w)? = r.bad(9000)?.why { waits.append(w) }
        _ = r.good(Rule.settles)
    }
    eq(waits, [30, 60, 120, 240, 240, 240, 240, 240], "each try that fails doubles the wait, to 4 minutes")
    eq(untilUp(&r), 240, "and it is waited")
    eq(r.good(8).count, 1, "one that holds: on, at once")
    eq(r.wait, Rule.firstWait, "and the first wait again")
}
do {
    // Something waits all the time: not late, but no better either.
    func drags(_ r: inout Rule, _ age: Int) -> Rule.Move? { r.close(second(r, age: age, kbps: 6000), load: .init(fps: 60, running: r.bits)) }
    var r = Rule(top: top)
    _ = r.good()
    eq((0..<60).compactMap { _ in drags(&r, 200) }.count, 0, "170 ms later than the best for a minute, at the Quality: no step")
    r = lowered(9000)
    eq((0..<15).compactMap { _ in drags(&r, 110) }.count, 1, "80 ms later once it is lower: a try after 15 seconds, as ever")
    r = lowered(9000)
    _ = r.good(14)
    eq((0..<4).compactMap { _ in drags(&r, 111) }.count, 0, "a millisecond more: no step up, and none down for 4 seconds")
    eq(r.good(), [], "one good second: from the first again")
    eq((0..<4).compactMap { _ in drags(&r, 111) }.count, 0, "4 more")
    eq(drags(&r, 111)?.to, 4_800_000, "the fifth in a row: down, by what it carried")
    _ = r.good(2)
    eq((0..<4).compactMap { _ in drags(&r, 111) }.count, 0, "counted anew after the step")
}
do {
    // Far below: a step every 4 good seconds.
    var r = lowered(4000, top: 4_000_000)       // to 3.2 of 4, 0.9 x 4 is 3.6
    _ = r.bad(700); _ = r.bad(700)              // 0.75; it carried 0.7
    _ = r.good(2)
    eq(r.bits, Rule.least, "at the least")
    var at: [Int] = [], n = 0
    while r.holds, n < 200 { n += 1; if !r.good().isEmpty { at.append(n) } }
    eq(r.bits, 4_000_000, "back at the Quality, never over it")
    check(at.count <= 11 && at.last! < 110, "in \(at.count) steps and \(at.last ?? 0) s: \(at)")
    check(zip(at, at.dropFirst()).allSatisfy { $1 - $0 >= Rule.calm }, "no step sooner than 4 good seconds after another")
}
do {
    // What fails stays known: a try under it that holds does not open the way to it.
    var r = lowered(10_000)                     // 8, failed at 15
    _ = untilUp(&r)                             // 9.6, a try: past 9
    _ = r.good(8)                               // held: 11.5 at once; what it carried is behind, and 0.85 of the 15 that failed is 12.75
    eq(r.bits, 11_520_000, "11.5")
    var near = r
    eq(untilUp(&near), Rule.firstWait, "13.8 is near the 15 that failed: after 15, a try")
    _ = r.bad(11_000); let back = r.bad(11_000)
    eq(back?.to, 8_800_000, "which it does not carry")
    _ = r.good(2)
    eq(untilUp(&r), Rule.firstWait, "10.56 is near 11.52, which failed: after 15")
    eq(untilUp(&r), Rule.firstWait, "12.7 is past it: after 15 again, not 4")
}
do {
    var r = lowered(9000)
    eq(r.good(200, share: 0.39).count, 0, "a page that hardly changes uses few of its bits: it says nothing of more")
    eq(r.good(15, share: 0.41).count, 1, "one that uses them does")
    r = lowered(9000)
    var moves = 0
    for _ in 0..<100 where r.close(second(r), load: .init(fps: 60, running: 5_000_000)) != nil { moves += 1 }
    eq(moves, 0, "a stream that another device holds lower says nothing of more")
    let m = { () -> Rule.Move? in _ = r.close(second(r, kept: 30), load: .init(fps: 60, running: 5_000_000)); return r.close(second(r, kept: 30), load: .init(fps: 60, running: 5_000_000)) }()
    eq(m?.to, 3_500_000, "but where that is late, the step goes down from there")
    r = lowered(9000)
    for _ in 0..<100 { check(r.close(second(r, sent: 19), load: .init(fps: 60, running: r.bits)) == nil, "19 of 60 pictures: not in motion") }
    for _ in 0..<4 { check(r.close(second(r, kept: 30, kbps: 3000, crossed: false), load: .init(fps: 60, running: r.bits)) == nil, "nothing crossed: gone, not slow") }
    for _ in 0..<4 { check(r.close(second(r, kept: 30, kbps: 3000, heard: false), load: .init(fps: 60, running: r.bits)) == nil, "nothing came from the device: the same") }
    eq(r.good(15).count, 1, "and all that changed nothing")
}
do {
    var r = Rule(top: top)
    r.follow(top: 30_000_000)
    eq(r.bits, 30_000_000, "another frame rate, at the top: the new top")
    r = lowered(9000)
    r.follow(top: 30_000_000)
    eq(r.bits, 7_200_000, "held lower: what it holds stays")
    r.follow(top: 5_000_000)
    eq(r.bits, 5_000_000, "never over the new top")
    check(!r.holds, "which it is at")
}

// MARK: The device's clock, the log's line

eq(Rule.usual(ageMs: 30, rttMs: 40), 30, "the usual picture's age")
eq(Rule.usual(ageMs: 1030, rttMs: 40), 40, "never older than the round trip")
eq(Rule.usual(ageMs: 0, rttMs: 40), 40, "a clock that is behind: the round trip")
eq(Rule.usual(ageMs: 30, rttMs: -1), 30, "no round trip said")
eq(Rule.usual(ageMs: -1, rttMs: 40), nil, "no picture came")
func line(_ from: Int, _ to: Int, _ why: Rule.Why) -> String { Rule.line(.init(from: from, to: to, why: why), device: "iPad") }
eq(line(15_000_000, 3_600_000, .late(kbps: 4700)), "Quality: 15 → 3.6 Mbps for iPad (late, the connection carried about 4.7 Mbps).", "the line")
eq(line(15_000_000, 10_500_000, .late(kbps: nil)), "Quality: 15 → 10.5 Mbps for iPad (late).", "without a reading")
eq(line(4_320_000, 3_600_000, .back(wait: 30)), "Quality: 4.3 → 3.6 Mbps for iPad (that did not hold; the next try after 30 good seconds).", "a try that failed")
eq(line(3_600_000, 4_320_000, .room), "Quality: 3.6 → 4.3 Mbps for iPad (there is room again).", "room")
eq(line(3_600_000, 4_320_000, .trying), "Quality: 3.6 → 4.3 Mbps for iPad (steady, trying).", "a try")

// MARK: The reading

do {
    var r = LinkReading()
    r.note(waiting: 1000, reached: 0, now: 0)
    r.note(waiting: 500, reached: 50_000, now: 0.05)
    r.note(waiting: 0, reached: 125_000, now: 0.1)
    eq(r.close(reached: 125_000, now: 0.9).carried, 10_000, "125 KB in the 0.1 s something waited, of a whole second: 10 Mbit/s")
    eq(r.close(reached: 125_000, now: 5.1).carried, 10_000, "for five seconds")
    eq(r.close(reached: 125_000, now: 5.2).carried, nil, "not longer")
    r = LinkReading()
    r.note(waiting: 1000, reached: 0, now: 0)
    r.note(waiting: 0, reached: 1000, now: 0.049)
    eq(r.close(reached: 1000, now: 1).carried, nil, "under 0.05 s of waiting: no reading")
    r = LinkReading()
    r.note(waiting: 1000, reached: 0, now: 0)
    eq(r.close(reached: 125_000, now: 1).carried, 1000, "a wait that goes on counts so far")
    r.note(waiting: 0, reached: 500_000, now: 2)
    eq(r.close(reached: 500_000, now: 2).carried, 2000, "and once only")
    r.note(waiting: 1000, reached: 500_000, now: 2)
    eq(r.close(reached: 500_000, now: 3).carried, 2000, "a second in which nothing crossed: gone, and not counted")
    r.note(waiting: 0, reached: 625_000, now: 4)
    eq(r.close(reached: 625_000, now: 4).carried, 1667, "what crossed after it is")
}
do {
    var r = LinkReading()
    for _ in 0..<60 { r.sent(picture: 31_250) }
    r.reported(pictures: 40, usualMs: 200)
    eq(r.close(reached: 0, now: 0).came, nil, "pictures that came in time say nothing")
    r.reported(pictures: 20, usualMs: 201)
    eq(r.close(reached: 0, now: 1).came, 5000, "20 late pictures of 31 KB in a second: 5 Mbit/s")
    r.reported(pictures: 24, usualMs: 900)
    r.reported(pictures: 10, usualMs: 900)
    eq(r.close(reached: 0, now: 2).came, 6000, "the most of the last ones")
    for _ in 0..<3 { r.reported(pictures: 60, usualMs: 30) }
    eq(r.close(reached: 0, now: 3).came, nil, "three reports later they are forgotten")
    r = LinkReading()
    for i in 0..<300 { r.sent(picture: i < 180 ? 1_000_000 : 10_000) }
    r.reported(pictures: 10, usualMs: 900)
    eq(r.close(reached: 0, now: 0).came, 800, "the size is the last 120 pictures'")
}
do {
    // Which of the two the step goes by.
    func to(_ carried: Int?, _ came: Int?) -> Int? {
        var r = Rule(top: top), s = second(r, age: 900, kbps: carried)
        s.cameKbps = came
        _ = r.close(s, load: .init(fps: 60, running: top))
        return r.close(s, load: .init(fps: 60, running: top))?.to
    }
    eq(to(9000, 600), 7_200_000, "it carried less than is asked: by that, whatever came (icons crossed too)")
    eq(to(80_000, 5000), 4_000_000, "it carried far more, and what came is less: something on the way took it, by what came")
    eq(to(15_000, 5000), 4_000_000, "just what is asked: the same")
    eq(to(nil, 5000), 4_000_000, "no reading of its own: the same")
    eq(to(80_000, 16_000), nil, "all came, late: gone for a moment, no step")
    eq(to(80_000, nil), nil, "nothing late said: the same")
}

// MARK: The devices of one Mac

checkDevices()

// MARK: On a connection: today, and with the rule

struct Row { var today: (fps: Double, age: Int); var rule: (fps: Double, age: Int); var steps: [(t: Double, move: Rule.Move)]; var run: Run }
func row(_ name: String, _ kind: Kind, fps: Int = 60, secs: Int = 60, from: Int = 30, _ wire: () -> Wire) -> Row {
    let a = Double(from), b = Double(secs)
    let t = Run(wire(), kind, fps: fps, auto: false).run(secs), r = Run(wire(), kind, fps: fps, auto: true).run(secs)
    let x = Row(today: (t.fps(a, b), t.age(a, b)), rule: (r.fps(a, b), r.age(a, b)), steps: r.steps, run: r)
    print(String(format: "   %@: today %.0f a second, %d ms old; with the rule %.0f, %d ms, at %@ Mbit/s", name, x.today.fps, x.today.age, x.rule.fps, x.rule.age,
                 r.mbps(from, secs - 1)))
    if CommandLine.arguments.contains("--steps") { for s in r.steps { print("      \(s.t) s", Rule.line(s.move, device: "it"), s.move.pause) } }
    return x
}
func shaped(_ mbps: Int, _ more: String = "") -> () -> Wire { { Shaped("down=\(mbps),delay=40\(more)") } }
let lossy = ",jitter=10,loss=2,seed=1"

// What the harness measured with the real server on the same links (2026-12-28, one run each): this model has to say the same of today.
for (mbps, pictures, age) in [(10, 10, 329), (5, 11, 583), (3, 8, 1700), (2, 5, 2700)] {
    let r = row("Balanced at home on \(mbps)", .balanced, shaped(mbps))
    check(abs(r.today.fps - Double(pictures)) <= 3 && Double(r.today.age) > 0.7 * Double(age) && Double(r.today.age) < 1.5 * Double(age),
          "today as measured: \(pictures) a second, \(age) ms")
    check(r.rule.fps >= 55 && r.rule.age <= 100, "with the rule: 55 a second or more, 100 ms or less")
}
do {
    let r = row("Balanced at home on 1", .balanced, shaped(1))
    check(r.today.fps < 5 && r.rule.fps >= 50 && r.rule.age < 700, "1 Mbit/s: near enough")
    for (mbps, name) in [(3, "3"), (2, "2")] {
        let r = row("Low away on \(name)", .low, shaped(mbps))
        check(r.today.age > 800 && r.rule.fps >= 55 && r.rule.age <= 120, "away: steady, and close behind")
    }
    let one = row("Low away on 1", .low, shaped(1))
    check(one.today.fps < 14 && one.rule.fps >= 50 && one.rule.age < 700, "1 Mbit/s away")
    let h = row("Balanced at home on 20, 2 % lost", .balanced, shaped(20, lossy)), a = row("Low away on 5, 2 % lost", .low, shaped(5, lossy))
    check(h.today.fps < 8 && h.rule.fps >= 52 && h.rule.age <= 120, "a lossy one at home")
    check(a.today.fps < 25 && a.rule.fps >= 52 && a.rule.age <= 120, "a lossy one away")
    let fast = row("Balanced at home on 20, 120 a second", .balanced, fps: 120, shaped(20)), slow = row("Balanced at home on 10, 120 a second", .balanced, fps: 120, shaped(10))
    check(fast.rule.fps >= 105 && slow.rule.fps >= 105 && fast.rule.age <= 100 && slow.rule.age <= 100, "at 120")
    for mbps in [5, 10] {
        let r = row("Balanced at home on \(mbps) behind something that acknowledges", .balanced) { Pipe(relay: 262_144) { _ in Double(mbps) } }
        check(r.rule.fps >= 55 && r.rule.age <= 150, "bytes that wait on the way")
    }
}
// Where nothing is wrong, nothing happens.
for (name, kind, wire) in [("Balanced at home on 20", Kind.balanced, shaped(20)), ("Low away on 5", .low, shaped(5)),
                           ("Balanced at home on 100, nothing for 0.1 s twice a second", .balanced, { Pipe(ahead: 524_288) { t in t > 1 && (t - 1).truncatingRemainder(dividingBy: 0.524) < 0.1 ? 0 : 100 } }),
                           ("Balanced at home on 100, nothing for 0.25 s once a second", .balanced, { Pipe(ahead: 1_048_576) { t in t > 1 && (t - 1).truncatingRemainder(dividingBy: 1) < 0.25 ? 0 : 100 } })] as [(String, Kind, () -> Wire)] {
    let r = row(name, kind, wire)
    check(r.steps.isEmpty && r.rule == r.today, "no step, and the same pictures")
}
do {
    let gone: (Double) -> Double = { t in [15.0, 33, 51].contains { t >= $0 && t < $0 + 3 } ? 0 : 100 }
    for ahead in [131_072, 524_288] {
        let r = row("Balanced at home on 100, gone for 3 s three times, \(ahead / 1024) KB ahead", .balanced, secs: 70, from: 10) { Pipe(ahead: ahead, gone) }
        check(r.steps.isEmpty, "gone is not slow: no step")
    }
    let fall = row("Balanced at home on 50, 5 from second 20 to 50", .balanced, secs: 130, from: 26) { Pipe { t in t >= 20 && t < 50 ? 5 : 50 } }
    let down = fall.steps.first!, back = fall.run.bitsAt.lastIndex { $0 < top }.map { $0 + 2 } ?? 0
    check(down.t <= 24, "down at \(down.t) s")
    check(fall.rule.fps >= 57 && fall.rule.age <= 60, "steady from 6 s after the fall on")
    check(back <= 50 + 60, "at the Quality again at \(back) s")
}

// Any connection: never over the Quality, never under the least, not many steps a minute, and the Quality again a while after it is fast.
do {
    var x: UInt64 = 20_261_230
    func draw() -> Double { x ^= x << 13; x ^= x >> 7; x ^= x << 17; return Double(x >> 11) / Double(1 << 53) }
    var most = 0, over = 0, under = 0, stuck = 0, steps = 0
    for _ in 0..<60 {
        let speeds = (0..<6).map { _ in 0.7 * pow(40, draw()) }, fps = [30, 60, 120][Int(draw() * 3)], away = draw() < 0.5
        let run = Run(Pipe(ahead: 1 << 20) { t in t < 120 ? speeds[Int(t / 20)] : 200 }, away ? .low : .balanced, fps: fps, auto: true).run(480)
        let top = (away ? 4_000_000 : 15_000_000) * fps / 60
        over += run.bitsAt.filter { $0 > top }.count
        under += run.bitsAt.filter { $0 < min(top, Rule.least) }.count
        if run.bitsAt.last! != top { stuck += 1 }
        let at = run.steps.filter { $0.move.from != $0.move.to }.map(\.t)
        steps += at.count
        for t in at { most = max(most, at.filter { $0 >= t && $0 < t + 60 }.count) }
    }
    print("   60 random connections: \(steps) steps, at most \(most) in a minute")
    check(over == 0 && under == 0, "never over the Quality, never under the least")
    eq(stuck, 0, "each at its Quality again 6 minutes after the connection is fast (after many tries that failed the wait is 4)")
    check(most <= 16, "no more than 16 steps in any minute")
}

print(failures == 0 ? "auto-bitrate: all passed" : "auto-bitrate: \(failures) FAILED")
exit(failures == 0 ? 0 : 1)
