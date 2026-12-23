import Foundation

// FramePace (iOSClient/FramePace.swift) on its own: Tests/checks/frame-pace/run.sh.

var failed = 0, passed = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String) {
    if ok { passed += 1 } else { failed += 1; print("FAIL \(what())") }
}
typealias Spread = FramePace.Spread

// MARK: What Sill asks the screen for

let full = FramePace.Ask(minimum: 80, maximum: 120, preferred: 120)
check(FramePace.ask(stream: 120, screen: 120) == full, "a stream of 120 on a screen of 120: \(String(describing: FramePace.ask(stream: 120, screen: 120)))")
check(FramePace.ask(stream: 61, screen: 120) == full, "61 is more than an unasked screen shows")
check(FramePace.ask(stream: 75, screen: 120) == full, "a 75 Hz monitor's stream: the screen's rate, not the stream's")
check(FramePace.ask(stream: 60, screen: 120) == nil, "a stream of 60 asks for nothing: as before")
check(FramePace.ask(stream: 30, screen: 120) == nil, "nor one of 30")
check(FramePace.ask(stream: nil, screen: 120) == nil, "nothing streams: nothing asked")
check(FramePace.ask(stream: 120, screen: 60) == nil, "a screen of 60 has no more to give")
check(FramePace.ask(stream: 120, screen: 0) == nil, "no screen")
check(FramePace.ask(stream: 120, screen: 75) == .init(minimum: 75, maximum: 75, preferred: 75), "a 75 Hz external display: never past what it has")
check(FramePace.ask(stream: 120, screen: 100) == .init(minimum: 80, maximum: 100, preferred: 100), "a 100 Hz one")
for screen in 61...240 {
    let a = FramePace.ask(stream: 120, screen: screen)!
    check(a.minimum <= a.preferred && a.preferred == screen && a.maximum == screen && a.minimum > 0, "a range iOS takes at \(screen): \(a)")
}

// A flicked scroll's coast: a step for each picture the stream can show.
check(FramePace.steps(full) == 120 && FramePace.steps(FramePace.ask(stream: 75, screen: 120)) == 120, "a coast at the screen's rate while it is asked for")
check(FramePace.steps(nil) == 60 && FramePace.steps(FramePace.ask(stream: 60, screen: 120)) == 60, "60 steps otherwise, as before")
check(FramePace.steps(.init(minimum: 75, maximum: 75, preferred: 75)) == 75, "never more than the screen has")

// MARK: When, and for how long

/// A picture whose frames came at `times`, the person's hand at `inputs`: whether anything moves at `now`.
func moves(_ times: [Double], inputs: [Double] = [], at now: Double) -> Bool {
    var m = FramePace.Motion()
    for (t, frame) in (times.map { ($0, true) } + inputs.map { ($0, false) }).sorted(by: { $0.0 < $1.0 }) {
        if frame { m.frame(at: t) } else { m.input(at: t) }
    }
    return m.moves(at: now)
}
check(!moves([], at: 10), "nothing yet: nothing moves")
check(moves([1, 1.008, 1.017, 1.025], at: 1.025), "four frames of 120 a second: at the fourth")
check(!moves([1, 1.008, 1.017], at: 1.017), "not at the third")
check(moves([1, 1.033, 1.067, 1.1], at: 1.1) && moves([1, 1.05, 1.1, 1.15], at: 1.15), "a film of 30, and 20 a second")
check(!moves([1, 1.1, 1.2, 1.3, 1.4, 1.5], at: 1.5), "10 a second is no motion")
check(!moves((0..<40).map { Double($0) * 0.5 }, at: 19.5), "nor a caret that blinks twice a second, however long")
check(!moves([1, 1.008, 2, 2.008, 3, 3.008], at: 3.008), "nor two frames now and then")
check(moves([1, 5, 5.01, 5.02, 5.03], at: 5.03), "a still picture that starts to move: the old frame does not hold it back")
check(moves([1, 1.01, 1.02, 1.03], at: 1.52) && !moves([1, 1.01, 1.02, 1.03], at: 1.54), "half a second after the last of them")
check(moves([1, 1.01, 1.02, 1.03, 1.6], at: 1.5) && !moves([1, 1.01, 1.02, 1.03, 1.6], at: 1.61), "a lone frame afterwards does not carry it on")
check(moves([], inputs: [2], at: 2) && moves([], inputs: [2], at: 2.49) && !moves([], inputs: [2], at: 2.51), "a touch counts at once, and as long")
check(FramePace.linger >= 0.25 && FramePace.linger <= 1, "between a pause in a scroll and a wasted screen: \(FramePace.linger) s")

// MARK: Spread

check(Spread([]) == nil, "no samples: not a fast second")
check(Spread([3]) == Spread(typical: 3, worst: 3), "one sample")
check(Spread([9, 1, 2]) == Spread(typical: 2, worst: 9), "the middle one and the largest, whatever the order")
check(Spread([1, 2, 4, 9]) == Spread(typical: 3, worst: 9), "an even count: between the two in the middle")
check(Spread([2.449, 2.449, 7.26]) == Spread(typical: 2.4, worst: 7.3), "to a tenth: \(String(describing: Spread([2.449, 2.449, 7.26])))")

// MARK: The person's hand, on its way to the Mac

/// Moves that come at `times`, sent as StreamClient.sendLatest sends them, its timer up to `timer` late: when each came
/// that went, and when it went.
func moved(_ times: [Double], timer: Double = 0.001, pace: FramePace.MovePace = .init()) -> [(came: Double, went: Double)] {
    var p = pace, out: [(Double, Double)] = [], waiting: Double?, fires = 0.0
    for t in times {
        if let w = waiting, fires <= t { p.went(at: fires); out.append((w, fires)); waiting = nil }
        let wait = p.wait(at: t)
        if wait <= 0 { waiting = nil; p.went(at: t); out.append((t, t)) }
        else { if waiting == nil { fires = t + wait + timer }; waiting = t }
    }
    if let w = waiting { out.append((w, fires)) }
    return out
}
var dice = SystemRandomNumberGenerator()
let hand = (0..<1200).map { Double($0) / 120 + Double.random(in: -0.0019...0.0019, using: &dice) }
let handed = moved(hand)
check(handed.count == 1200 && handed.allSatisfy { $0.went == $0.came }, "120 a second, each up to 2 ms early or late: every one goes the moment it comes (\(handed.count), \(handed.filter { $0.went > $0.came }.count) waited)")
let mouse = moved((0..<10_000).map { Double($0) / 1000 }, timer: 0)
check(mouse.count >= 1240 && mouse.count <= 1255, "a mouse of 1,000 a second: 125 a second, as ever (\(mouse.count) in 10 s)")
check(zip(mouse, mouse.dropFirst()).allSatisfy { $1.went - $0.went > 0.0039 }, "and never two within 4 ms")
check(mouse.last!.came == 9.999, "the last move always goes")
var pace = FramePace.MovePace()
check(pace.wait(at: 0) == 0 && pace.wait(at: 1000) == 0, "the first at once, whatever the clock")
pace.went(at: 10)
check(abs(pace.wait(at: 10) - 0.004) < 1e-9 && pace.wait(at: 10.0045) == 0, "one right behind it waits 4 ms: \(pace.wait(at: 10))")
for _ in 0..<50 { pace.went(at: 10) }       // moves that went before buttons, not in their turn
check(pace.wait(at: 10) <= 0.0081, "however many went out of turn, the next waits 8 ms at most: \(pace.wait(at: 10))")
check(pace.wait(at: 60) == 0, "nothing owed after a rest")

// MARK: Refreshes and the screen's rate

let hz120 = 1.0 / 120
check(FramePace.refreshes([], before: 1, interval: hz120) == 0, "no frames, no refresh with one")
check(FramePace.refreshes([0.999, 0.995], before: 1, interval: hz120) == 1, "two within one refresh")
check(FramePace.refreshes([0.999, 0.990], before: 1, interval: hz120) == 2, "two in two")
check(FramePace.refreshes([1.0], before: 1, interval: hz120) == 1, "one on the tick")
check(FramePace.refreshes([0.9, 0.95], before: 1, interval: 0) == 1 && FramePace.refreshes([], before: 1, interval: 0) == 0, "no interval: one at most")
check(FramePace.rate([]) == nil && FramePace.rate([0, -1]) == nil, "no ticks: no rate")
check(FramePace.rate([hz120, hz120, hz120]) == 120, "120")
check(FramePace.rate([hz120, 1.0 / 60, 1.0 / 60, 1.0 / 60, hz120]) == 60, "the typical refresh's, not the mean's")
check(FramePace.rate([1.0 / 80, 1.0 / 80]) == 80, "80")

// MARK: A second of iOS's layer

/// Frames at `times`, ticks at `ticks` (each `interval` after the last), one second closed.
func second(_ times: [Double], ticks: [Double], interval: Double, own: Bool = false, asked: Bool = true) -> FramePace.Second {
    var c = FramePace.Counts()
    var all = times.map { ($0, true) } + ticks.map { ($0, false) }
    all.sort { $0.0 == $1.0 ? $0.1 && !$1.1 : $0.0 < $1.0 }
    for (t, frame) in all {
        if frame { c.came(at: t, own: own, clocked: true) } else { c.refreshed(at: t, next: t + interval, asked: asked) }
    }
    return c.close(elapsed: 1)
}
func every(_ interval: Double, from: Double = 0, count: Int) -> [Double] { (0..<count).map { from + Double($0) * interval } }

let at120 = second(every(hz120, from: 0.004, count: 120), ticks: every(hz120, from: hz120, count: 120), interval: hz120)
var ideal = FramePace.Second()
ideal.handed = 120; ideal.overtaken = 0; ideal.screen = 120; ideal.asked = true
check(at120 == ideal, "120 on 120: \(at120)")
let at60 = second(every(hz120, from: 0.004, count: 120), ticks: every(1.0 / 60, from: 1.0 / 60, count: 60), interval: 1.0 / 60, asked: false)
check(at60.handed == 120 && at60.overtaken == 60 && at60.screen == 60 && !at60.asked, "120 on a screen held to 60: every other one overtaken: \(at60)")
let slow = second(every(1.0 / 60, from: 0.004, count: 60), ticks: every(hz120, from: hz120, count: 120), interval: hz120)
check(slow.handed == 60 && slow.overtaken == 0, "60 on 120: none")
let pair = second([0.001, 0.002, 0.003, 0.012], ticks: every(hz120, from: hz120, count: 3), interval: hz120)
check(pair.overtaken == 2, "three in one refresh are one picture: \(pair)")
let onTick = second([hz120], ticks: [hz120, 2 * hz120], interval: hz120)
check(onTick.overtaken == 0 && onTick.handed == 1, "a frame on the tick belongs to it, once")
// The clock's thread had no time: one tick for four refreshes with a frame in each.
let late = second(every(hz120, from: 0.004, count: 4), ticks: [4 * hz120], interval: hz120)
check(late.overtaken == 0, "a late tick covers the refreshes it stands for: \(late)")
let lateTwo = second([0.004, 0.005, 0.013], ticks: [4 * hz120], interval: hz120)
check(lateTwo.overtaken == 1, "and still finds two in one: \(lateTwo)")

// Without a clock nothing is said of the screen.
var bare = FramePace.Counts()
for t in every(hz120, count: 60) { bare.came(at: t, own: false, clocked: false) }
let unclocked = bare.close(elapsed: 0.5)
check(unclocked.handed == 120 && unclocked.overtaken == nil && unclocked.screen == nil && !unclocked.asked,
      "no ticks: the screen is not counted, and nothing was asked of it: \(unclocked)")
check(unclocked.shown == nil && unclocked.dropped == nil && unclocked.decoded == nil && unclocked.toShown == nil && unclocked.decode == nil,
      "what iOS's layer did not say is nil, never 0")
check(FramePace.Counts().closedAlone == FramePace.Second(), "an empty second: \(FramePace.Counts().closedAlone)")

extension FramePace.Counts {
    /// The second these counts would close as, themselves untouched.
    var closedAlone: FramePace.Second {
        var c = self
        return c.close(elapsed: 1)
    }
}

// A tick with no length is no tick.
var broken = FramePace.Counts()
broken.came(at: 0.1, own: false, clocked: true)
broken.refreshed(at: 0.2, next: 0.2, asked: true)
check(broken.closedAlone.screen == nil && broken.closedAlone.overtaken == nil, "a tick of no length counts nothing")

// Frames that came after the tick, before the clock's thread told of it, wait for the next one.
var after = FramePace.Counts()
for t in [0.5, 0.5005, 0.5006] { after.came(at: t, own: false, clocked: true) }
after.refreshed(at: 0.5002, next: 0.5002 + hz120, asked: true)
after.refreshed(at: 0.5002 + hz120, next: 0.5002 + 2 * hz120, asked: true)
check(after.closedAlone.overtaken == 1, "two after the tick are one picture at the next, once: \(after.closedAlone)")

// Across a second's end: a frame that waits for its refresh is the next second's.
var across = FramePace.Counts()
across.came(at: 0.990, own: false, clocked: true)
across.refreshed(at: 0.992, next: 1.0, asked: true)
across.came(at: 0.994, own: false, clocked: true)
let before = across.close(elapsed: 1)
across.came(at: 0.996, own: false, clocked: true)
across.refreshed(at: 1.0, next: 1.008, asked: true)
let next = across.close(elapsed: 1)
check(before.handed == 2 && before.overtaken == 0 && next.handed == 1 && next.overtaken == 1, "a frame waiting at the second's end is overtaken in the next: \(before) \(next)")
// The clock stands still (Sill in the background) while frames go on: none of them wait for it.
var still = FramePace.Counts()
for t in every(hz120 / 2, count: 240) { still.came(at: t, own: false, clocked: true) }
_ = still.close(elapsed: 1)
still.came(at: 5.001, own: false, clocked: true)
still.refreshed(at: 5.002, next: 5.002 + hz120, asked: true)
check(still.closedAlone.overtaken == 0, "frames of a second without one refresh are forgotten: \(still.closedAlone)")
// A frame that came unclocked drops what waited.
var off = FramePace.Counts()
off.came(at: 1.999, own: false, clocked: true)
off.came(at: 1.9995, own: false, clocked: false)
off.refreshed(at: 2, next: 2 + hz120, asked: true)
check(off.closedAlone.overtaken == 0, "a clock that stopped forgets the frames that waited for it")

// Against an oracle: random frames and rates, ticks on time or missing.
struct LCG { var s: UInt64; mutating func next() -> Double { s = s &* 6364136223846793005 &+ 1442695040888963407; return Double(s >> 33) / Double(1 << 31) } }
var rng = LCG(s: 20261222)
for n in 0..<20_000 {
    let interval = [1.0 / 120, 1.0 / 80, 1.0 / 60][Int(rng.next() * 3)]
    let ticks = every(interval, from: interval, count: 12)
    let end = ticks.last!
    let times = (0..<Int(rng.next() * 20)).map { _ in rng.next() * end * 0.999 + 1e-6 }.sorted()
    // Some ticks came late, together with the one after them; the last always comes.
    let kept = ticks.enumerated().filter { $0.offset == ticks.count - 1 || rng.next() > 0.2 }.map(\.element)
    let s = second(times, ticks: kept, interval: interval)
    let shown = Set(times.map { Int(((end - $0) / interval + 1e-9).rounded(.down)) }).count
    // Frames exactly on a refresh's edge can fall either way by a rounding; random times never do.
    check(s.overtaken == times.count - shown, "case \(n): \(times.count) frames at \(1 / interval) Hz, \(shown) refreshes with one, overtaken \(String(describing: s.overtaken))")
    if failed > 20 { break }
}

// MARK: iOS's running totals

var ios = FramePace.Counts()
ios.layer(frames: 1000, dropped: 10, at: 50)
check(ios.closedAlone.shown == nil, "one reading says nothing of a second")
ios.layer(frames: 1121, dropped: 14, at: 51)
let said = ios.close(elapsed: 1)
check(said.shown == 117 && said.dropped == 4, "a second's growth: \(said)")
check(ios.closedAlone.shown == nil, "told once, not again the second after without a reading")
ios.layer(frames: 1247, dropped: 14, at: 52.05)
check(ios.closedAlone.shown == 120 && ios.closedAlone.dropped == 0, "by the time between the readings, not the second's: \(ios.closedAlone)")
ios.layer(frames: 1300, dropped: 14, at: 53.6)
check(ios.closedAlone.shown == nil, "readings further apart: the picture stood still between them")
ios.layer(frames: 1420, dropped: 14, at: 54.6)
check(ios.closedAlone.shown == 120, "and on from the last one")
ios.layer(frames: 12, dropped: 0, at: 55.6)
check(ios.closedAlone.shown == nil && ios.closedAlone.dropped == nil, "a layer that counts from 0 again says nothing")
ios.layer(frames: 132, dropped: 1, at: 56.6)
check(ios.closedAlone.shown == 119 && ios.closedAlone.dropped == 1, "until its next reading: \(ios.closedAlone)")
ios.layer(frames: 140, dropped: 20, at: 57.6)
check(ios.closedAlone.shown == nil, "more dropped than came: not a count")
ios.layer(frames: 150, dropped: 21, at: 57.6)
check(ios.closedAlone.shown == nil, "two readings at one time say nothing")
ios.layerSilent()
ios.layer(frames: 200, dropped: 21, at: 58.6)
check(ios.closedAlone.shown == nil, "after silence the next reading starts afresh")

// MARK: Sill's own renderer

var own = FramePace.Counts()
for i in 0..<4 { own.came(at: Double(i) / 100, own: true, clocked: false) }
for i in 0..<4 { own.decoded(arrived: Double(i) / 100, at: Double(i) / 100 + (i == 3 ? 0.005 : 0.002)) }
own.presented(arrived: 0, at: 0.008); own.presented(arrived: 0.01, at: 0.022); own.replaced(); own.presented(arrived: 0.03, at: 0)
own.layer(frames: 100, dropped: 0, at: 1); own.layer(frames: 200, dropped: 0, at: 2)
let drawn = own.close(elapsed: 1)
check(drawn.own && drawn.handed == 4 && drawn.decoded == 4 && drawn.decode == Spread(typical: 2, worst: 5), "decoded, and in what: \(drawn)")
check(drawn.shown == 2 && drawn.dropped == 2 && drawn.toShown == Spread(typical: 10, worst: 12), "shown by the screen's word; replaced and never shown are dropped: \(drawn)")
var ownHalf = FramePace.Counts()
for i in 0..<30 { let t = Double(i) / 60; ownHalf.came(at: t, own: true, clocked: false); ownHalf.decoded(arrived: t, at: t); ownHalf.presented(arrived: t, at: t + 0.01) }
let half = ownHalf.close(elapsed: 0.5)
check(half.handed == 60 && half.decoded == 60 && half.shown == 60, "a second, however long it was: \(half)")
var noTime = FramePace.Counts()
noTime.came(at: 0, own: true, clocked: false)
check(noTime.close(elapsed: 0).handed == 1, "no time: the count itself")

// MARK: The console's line

check(at120.line == "120 to iOS's layer, 0 overtaken, screen 120 Hz (asked)", at120.line)
check(unclocked.line == "120 to iOS's layer, screen not counted", unclocked.line)
check(said.line == "0 to iOS's layer, 117 shown, 4 dropped, screen not counted", said.line)
var full1 = drawn
full1.screen = 60; full1.overtaken = 1
check(full1.line == "4 to Sill's renderer, 4 decoded in 2.0 ms (worst 5.0), 2 shown in 10.0 ms (worst 12.0), 2 dropped, 1 overtaken, screen 60 Hz", full1.line)

// MARK: Why the Mac streams at fewer frames than the screen shows

typealias R = FramePace.Reason
func why(_ stream: Int?, _ screen: Int = 120, limit: Int? = 120, low: Bool = false, away: Bool = false, soft: Bool = false, held: String? = nil) -> R? {
    FramePace.reason(stream: stream, screen: screen, limit: limit, lowPower: low, away: away, softwareEncoder: soft, heldBy: held)
}
check(why(120) == nil && why(60, 60) == nil && why(nil) == nil && why(0) == nil, "nothing to explain")
check(why(60, limit: 60) == .setting && why(30, limit: 30) == .setting, "the Mac's Frame Rate setting")
check(why(60, limit: 60, low: true, away: true, soft: true) == .setting, "it first: it can be changed from here")
check(why(60, low: true) == .lowPower && why(60, low: true, away: true, soft: true) == .lowPower, "this device's Low Power Mode")
check(why(60, away: true) == .away && why(60, away: true, soft: true) == .away, "away from home")
check(why(60, soft: true) == .softwareEncoder, "the Mac's software encoder")
check(why(60) == .display && why(75) == .display && why(60, limit: nil) == .display, "else the display it streams")
check(why(75, low: true, away: true, soft: true) == .display && why(50, low: true) == .display, "a cap of 60 never explains another rate")
check(why(50, limit: 60) == .display, "nor a setting above the rate")

// The Mac's own word, where it says one.
check(why(60, limit: 60, held: "display") == .display && why(75, held: "limit") == .setting && why(60, low: true, held: "software") == .softwareEncoder,
      "the Mac's word before the device's guess")
check(why(60, low: true, held: "a later word") == .lowPower && why(60, away: true, held: nil) == .away, "a later word, or none: as without it")
check(why(120, held: "limit") == nil, "nothing to explain, whatever it says")

print("frame-pace: \(passed) checks passed, \(failed) failed")
exit(failed == 0 ? 0 : 1)
