import Foundation

// FramePace (iOSClient/FramePace.swift) on its own: Tests/checks/frame-pace/run.sh.

var failed = 0, passed = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String) {
    if ok { passed += 1 } else { failed += 1; print("FAIL \(what())") }
}
typealias Spread = FramePace.Spread
struct LCG { var s: UInt64; mutating func next() -> Double { s = s &* 6364136223846793005 &+ 1442695040888963407; return Double(s >> 33) / Double(1 << 31) } }

// MARK: What Sill asks the screen for

let full = FramePace.Ask(minimum: 80, maximum: 120, preferred: 120)
func only(_ hz: Int) -> FramePace.Ask { .init(minimum: hz, maximum: hz, preferred: hz) }
/// As FramePace.ask, on an iPhone's screen.
func ask(_ stream: Int?, _ screen: Int = 120, phone: Bool = true) -> FramePace.Ask? { FramePace.ask(stream: stream, screen: screen, phone: phone) }
check(ask(120) == full && ask(120, phone: false) == full, "a stream of 120 on a screen of 120: \(String(describing: ask(120)))")
check(ask(80) == only(80), "80 for a stream of 80 on an iPhone, whose screen has it (Noah, 2026-12-27): \(String(describing: ask(80)))")
check(ask(80, phone: false) == full, "and an iPad's has not: its fastest")
check(ask(60) == only(60) && ask(60, phone: false) == only(60), "60 for a stream of 60: no more than it takes")
for hz in [24, 30, 40] { check(ask(hz) == only(hz) && ask(hz, phone: false) == only(hz), "\(hz), which both kinds of ProMotion screen have") }
check(ask(48) == only(48) && ask(48, phone: false) == full, "48, an iPhone's alone")
check(ask(20) == only(40) && ask(15) == only(30) && ask(10) == only(30), "a film's 24 the least it is held at: slower streams have each frame twice or three times")
for stream in [50, 59, 61, 72, 75, 90, 100, 119, 144] { check(ask(stream) == full && ask(stream, phone: false) == full, "\(stream) fits no slower rate either screen has: the fastest") }
check(ask(16) == only(48) && ask(16, phone: false) == full, "16 on an iPhone's 48, three times each")
for stream in 1...144 {
    for phone in [true, false] {
        let a = ask(stream, phone: phone)!
        if a.preferred < 120 { check(a.preferred % stream == 0 && (phone ? FramePace.phoneSteps : FramePace.padSteps).contains(a.preferred), "\(stream): every frame as long as the next at \(a), a rate the screen has") }
    }
}
check(FramePace.phoneSteps == [10, 12, 15, 16, 20, 24, 30, 40, 48, 60, 80, 120] && FramePace.padSteps == [24, 30, 40, 60, 120], "Apple's table")
check(ask(nil) == nil && ask(0) == nil, "nothing streams: nothing asked")
check(ask(120, 60) == nil && ask(30, 60) == nil && FramePace.full(screen: 60) == nil, "a screen of 60: iOS decides, as before")
check(ask(120, 0) == nil, "no screen")
check(ask(120, 75, phone: false) == only(75) && ask(75, 75, phone: false) == only(75), "a 75 Hz external display: never past what it has")
check(ask(60, 75, phone: false) == only(75), "nor a rate it cannot show, 60 on one of 75")
check(ask(120, 100, phone: false) == .init(minimum: 80, maximum: 100, preferred: 100), "a 100 Hz one")
for screen in 61...240 {
    let a = ask(121, screen)!
    check(a == FramePace.full(screen: screen) && a.minimum <= a.preferred && a.preferred == screen && a.maximum == screen && a.minimum > 0, "a range iOS takes at \(screen): \(a)")
}

// A flicked scroll's coast, over which the screen is at its full rate: a step for each picture the stream can show.
func coast(_ stream: Int?, _ screen: Int = 120, phone: Bool = true) -> Int { FramePace.coast(stream: stream, screen: screen, phone: phone) }
check(coast(120) == 120 && coast(75) == 120 && coast(80) == 120 && coast(24) == 120, "a coast at the screen's rate where 60 does not fit the stream")
check(coast(nil) == 60 && coast(60) == 60 && coast(30) == 60 && coast(120, 60) == 60, "60 steps otherwise, as before")
check(coast(75, 75, phone: false) == 75, "never more than the screen has")

// MARK: The screen after the pictures that arrive (FramePace.Follow)

/// What the screen is asked for as `frames` arrive and the hand is used at `touches`: a stand-in for the display link, which ticks at the
/// rate asked and stands still where nothing is. Each change with its time; and that a tick is never worse than its rate allows.
struct Played {
    var changes: [(t: Double, ask: FramePace.Ask?)] = []
    func at(_ t: Double) -> FramePace.Ask? { changes.last { $0.t <= t }?.ask }
    /// Steps up after the first, without those of a touch.
    var said: String { changes.map { "\((($0.t) * 100).rounded() / 100) s: \($0.ask.map { "\($0.preferred)" } ?? "none")" }.joined(separator: ", ") }
}
func play(_ frames: [Double], touches: [Double] = [], stream: Int, screen: Int = 120, phone: Bool = true, until end: Double, watched: Bool = false, follows: Bool = true) -> Played {
    var f = FramePace.Follow(), out = Played()
    f.runs(top: FramePace.ask(stream: stream, screen: screen, phone: phone), screen: screen, phone: phone, follows: follows)
    var now: FramePace.Ask?, tick = Double.infinity, i = 0, j = 0
    func look(_ t: Double) {
        let next = f.ask(at: t, watched: watched)
        if next != now {
            out.changes.append((t, next))
            now = next
        }
        // A link that starts ticks a refresh later; a new range counts from the next tick on.
        if next == nil { tick = .infinity } else if tick == .infinity { tick = t + 1 / Double(next!.preferred) }
    }
    if watched { look(0) }
    while true {
        let frame = i < frames.count ? frames[i] : .infinity, touch = j < touches.count ? touches[j] : .infinity
        let t = min(frame, touch, tick)
        guard t < end else { break }
        if t == touch { j += 1; if f.used(at: t) { look(t) } }
        else if t == frame { i += 1; if f.frame(at: t) { look(t) } }
        else {
            let changed = f.refreshed(at: t)
            tick = t + 1 / Double(now!.preferred)
            if changed || watched { look(t) }
        }
    }
    return out
}
var jitter = LCG(s: 80)
/// `rate` pictures a second from `from` to `to` as a Mac's display of `on` Hz shows them (each at its next refresh; nil: as they are made),
/// each arriving up to `late` later.
func film(_ rate: Double, on: Double? = nil, from: Double = 0, to: Double, late: Double = 0) -> [Double] {
    var out: [Double] = []
    for n in 0..<Int(((to - from) * rate).rounded(.down)) {
        let t = from + Double(n) / rate
        out.append((on.map { ((t * $0) - 1e-6).rounded(.up) / $0 } ?? t) + jitter.next() * late)
    }
    return out.sorted()
}
func hz(_ p: Played) -> [Int] { p.changes.map { $0.ask?.preferred ?? 0 } }

// Nothing that moves: nothing asked.
check(play([], stream: 80, until: 10).changes.isEmpty, "a still picture: nothing asked")
for rate in [1.0, 2, 5, 8, 10, 12, 15, 20] {
    let p = play(film(rate, to: 30, late: 0.004), stream: 80, until: 30)
    check(rate < 20 ? p.changes.isEmpty : hz(p).last ?? 0 == 0, "\(Int(rate)) pictures a second: nothing asked: \(p.said)")
}
// The picture moves: the stream's rate, from the fourth frame on, and nothing else for a minute.
for (stream, phone) in [(80, true), (60, true), (120, true), (30, true), (24, true), (120, false), (60, false), (80, false), (75, true), (90, true)] {
    let p = play(film(Double(stream), to: 60, late: 0.005), stream: stream, phone: phone, until: 60)
    check(p.changes.count == 1 && p.changes[0].ask == ask(stream, phone: phone) && p.changes[0].t <= 3.0 / Double(stream) + 0.006, "\(stream) a second on an \(phone ? "iPhone" : "iPad"): \(p.said)")
}
// Its end: half a second after the last frame, nothing.
let ends = play(film(80, to: 5), stream: 80, until: 20)
check(hz(ends) == [80, 0] && abs(ends.changes[1].t - 5.49) < 0.03, "half a second after the last frame the screen rests: \(ends.said)")
// Noah: "watching a 30fps video it should lower to 30hz same with 60 etc.", on the Virtual Desktop at each rate.
for (rate, on) in [(30.0, 120.0), (30, 80), (30, 60), (24, 120), (24, 80), (24, 60), (60, 120), (60, 80), (23.976, 120), (29.97, 120), (29.97, 80), (59.94, 120)] {
    for late in [0.0, 0.004, 0.008] {
        let p = play(film(rate, on: on, to: 60, late: late), stream: Int(on), until: 60), step = Int(rate.rounded())
        check(hz(p) == [ask(Int(on))!.preferred, step] && p.changes[1].t < 3.2 && p.changes[1].t >= 1, "a film of \(rate) on a Virtual Desktop at \(Int(on)), \(late * 1000) ms of jitter: \(p.said)")
    }
}
let pad = play(film(30, on: 120, to: 20, late: 0.004), stream: 120, phone: false, until: 20)
check(hz(pad) == [120, 30], "on an iPad too: \(pad.said)")
check(hz(play(film(48, to: 20), stream: 120, until: 20)) == [120, 48] && hz(play(film(48, to: 20), stream: 120, phone: false, until: 20)) == [120], "48 on an iPhone; an iPad has none and stays")
check(hz(play(film(80, to: 20), stream: 120, until: 20)) == [120, 80] && hz(play(film(80, to: 20), stream: 120, phone: false, until: 20)) == [120], "80 in a stream of 120, as beside a device at 120")
// A rate that is no step of the screen: the stream's own, since the next step up shows every fifth picture twice as long.
for rate in [25.0, 27, 35, 45, 50, 54, 66, 72] {
    for late in [0.0, 0.004] {
        let p = play(film(rate, on: 120, to: 60, late: late), stream: 120, until: 60)
        check(hz(p) == [120], "\(rate) a second is no step: \(p.said)")
    }
}
// Never a step below what arrives, whatever the rate.
for rate in 21...120 {
    let p = play(film(Double(rate), to: 20, late: 0.003), stream: 120, until: 20)
    check((p.at(19.9)?.preferred ?? 0) >= Int(Double(rate) * 0.98), "\(rate) a second: \(p.said)")
}
// A film that loses a frame now and then stays at its step.
let lossy = film(30, on: 120, to: 60, late: 0.004).enumerated().filter { $0.offset % 25 != 24 }.map(\.element)
check(hz(play(lossy, stream: 120, until: 60)) == [120, 30], "a frame lost now and then is no reason: \(play(lossy, stream: 120, until: 60).said)")
// As many pictures a second as a film has, but in clumps, or fast and slow in turn: no film.
let clumped = (0..<40).flatMap { n in (0..<15).map { Double(n) * 0.5 + Double($0) / 80 } }
check(hz(play(clumped, stream: 80, until: 20)) == [80], "thirty a second in two clumps: \(play(clumped, stream: 80, until: 20).said)")
let threes = (0..<200).flatMap { n in (0..<3).map { Double(n) * 0.1 + Double($0) / 80 } }
check(hz(play(threes, stream: 80, until: 20)) == [80], "thirty a second in threes: \(play(threes, stream: 80, until: 20).said)")
let swaying = (0..<7).flatMap { n in film(80, from: Double(n) * 3, to: Double(n) * 3 + 1.5) + film(40, from: Double(n) * 3 + 1.5, to: Double(n) * 3 + 3) }
check(!hz(play(swaying, stream: 80, until: 21)).contains(60), "80 and 40 in turn are no film of 60: \(play(swaying, stream: 80, until: 21).said)")
// Up at once: the first frames of something faster.
for (from, stream) in [(30.0, 80), (24, 80), (60, 80), (30, 120), (60, 120), (24, 60)] {
    let p = play(film(from, to: 10) + film(Double(stream), from: 10, to: 12), stream: stream, until: 12)
    let up = p.changes.first { $0.t > 9.5 }
    check(up?.ask == ask(stream) && (up?.t ?? 99) - 10 <= (from == 60 ? 5.5 : from == 24 && stream == 60 ? 3.5 : 2.5) / Double(stream), "from a film of \(from) to \(stream) a second at its second frame, from 60 to 80 its fifth: \(p.said)")
}
check(play(film(24, to: 10) + film(25, from: 10, to: 20), stream: 120, until: 20).at(19.9) == full, "24 and then 25: not held at 24")
// A touch: the full rate in that instant, whatever the picture's, and a second after the last.
for stream in [24, 30, 60, 75, 80, 120] {
    let still = play([], touches: [5], stream: stream, until: 20)
    check(still.changes.first?.t == 5 && still.changes.first?.ask == full && hz(still) == [120, 0] && abs(still.changes[1].t - 6) < 0.02, "a touch on a still picture, a stream of \(stream): the full rate at once, rest a second later: \(still.said)")
    let over = play(film(Double(stream), to: 20), touches: (0..<120).map { 5 + Double($0) / 60 }, stream: stream, until: 20)
    check(over.at(5) == full && over.at(7.9) == full && over.at(8.1) == ask(stream), "over a picture of \(stream): the full rate through the drag, the picture's again after it: \(over.said)")
    if stream < 120 { check(hz(over) == [ask(stream)!.preferred, 120, ask(stream)!.preferred].reduce(into: []) { if $0.last != $1 { $0.append($1) } }, "once up and once down: \(over.said)") }
}
let paused = play(film(30, on: 120, to: 20), touches: [8, 8.9, 9.8, 10.7], stream: 120, until: 20)
check(hz(paused) == [120, 30, 120, 30], "between two touches less than a second apart it stays; then the film's 30 again: \(paused.said)")
check(play([], touches: [3], stream: 80, phone: false, until: 5).at(3) == full, "an iPad's too")
check(play([], touches: [3], stream: 80, screen: 60, until: 5).changes.isEmpty, "a screen of 60 has no more to give")
// No flapping. A page whose twelve pictures a second come in clumps looks like motion once.
let spinner = (0..<60).flatMap { n in (0..<6).map { Double(n) * 0.5 + Double($0) / 80 } }
let turned = play(spinner, stream: 80, until: 30)
check(hz(turned) == [80, 0] && turned.changes[1].t < 2.5, "a spinner's clumps, twelve pictures a second: up once, down for good: \(turned.said)")
let scrolls = play(spinner + film(80, from: 30, to: 32), stream: 80, until: 32)
check((scrolls.changes.last?.ask) == only(80) && scrolls.changes.last!.t - 30 <= 0.12, "something that really moves then: up within nine frames: \(scrolls.said)")
let rested = play(spinner + film(80, from: 32, to: 33), stream: 80, until: 33)
check(rested.changes.last!.ask == only(80) && rested.changes.last!.t - 32 <= 0.04, "and within four again after a second of nothing: \(rested.said)")
// Whatever comes: never down within a second of going up, and so never up and down every second.
for n in 0..<400 {
    var t = 0.0, frames: [Double] = []
    while t < 40 {
        let rate = [6.0, 12, 18, 22, 24, 25, 30, 45, 60, 80][Int(jitter.next() * 10)], long = 0.2 + jitter.next() * 3
        frames += film(rate, from: t, to: t + long, late: 0.006)
        t += long + (jitter.next() > 0.7 ? jitter.next() : 0)
    }
    let p = play(frames.sorted(), stream: 80, until: 40)
    var up = -9.0, last = 0, good = true
    for (t, a) in p.changes {
        let now = a?.preferred ?? 0
        if now > last { up = t } else if now > 0 || t - (frames.last { $0 <= t } ?? 0) < 0.45 { good = good && t - up >= 0.999 }
        last = now
    }
    check(good, "mix \(n): down within a second of up: \(p.said)")
    if failed > 20 { break }
}
// At rest Sill asks for nothing; what it asks for never makes a touch or a first frame wait longer than a film's 24 does.
check(1000.0 / Double(FramePace.slowest) < 42 && FramePace.phoneSteps[0] == 10, "at most 42 ms at the slowest rate Sill asks for; at 10 it would be 100")
for rate in stride(from: 1.0, through: 120, by: 1) {
    check(play(film(rate, to: 8, late: 0.004), stream: 120, until: 8).changes.allSatisfy { $0.ask.map { $0.minimum >= 24 } ?? true }, "\(rate): never held under 24")
}
// With Stats for Nerds the link goes on at rest, and lets iOS go as fast as it likes at any time.
let watched = play(film(5, to: 10), stream: 80, until: 12, watched: true)
check(watched.changes.allSatisfy { $0.ask == .init(minimum: 10, maximum: 120, preferred: 10) }, "watched: 10 for five pictures a second: \(watched.said)")
let seventeen = play(film(17, to: 10), stream: 80, until: 10, watched: true)
check(seventeen.at(5) == .init(minimum: 10, maximum: 120, preferred: 20), "20 for seventeen: \(seventeen.said)")
check(play([], stream: 120, phone: false, until: 3, watched: true).at(2) == .init(minimum: 24, maximum: 120, preferred: 24), "an iPad's lowest is 24")
// The frame test's own rate, and a screen that is asked for nothing but counted.
check(hz(play(film(30, to: 10), stream: 120, until: 10, follows: false)) == [120], "the frame test's ask stays")
var counted = FramePace.Follow()
counted.runs(top: nil, screen: 60, phone: true)
for t in [1, 1.008, 1.017, 1.025] { _ = counted.frame(at: t) }
check(counted.moves && counted.ask(at: 1.03) == nil && counted.ask(at: 1.03, watched: true) == nil, "a screen of 60: it moves, nothing is asked")
check(counted.refreshed(at: 1.6) && !counted.moves, "and rests")
// Another stream while it moves: at that one's rate at once.
var other = FramePace.Follow()
other.runs(top: ask(120), screen: 120, phone: true)
for t in film(120, to: 1) { _ = other.frame(at: t) }
other.runs(top: ask(80), screen: 120, phone: true)
check(other.ask(at: 1) == only(80), "from 120 to 80 in Settings: \(String(describing: other.ask(at: 1)))")

// MARK: What a Virtual Desktop's rate does to a film

/// The times each picture stands on a Mac's display of `on` Hz, in ms, the pattern as it repeats.
func stands(_ rate: Int, on: Int) -> [Double] {
    let at = (0...rate).map { n in (n * on + rate - 1) / rate }        // whole refreshes
    let all = zip(at, at.dropFirst()).map { Spread.tenth(Double($1 - $0) * 1000 / Double(on)) }
    let length = (1...rate).first { k in rate % k == 0 && zip(all, all.dropFirst(k)).allSatisfy(==) } ?? rate
    return Array(all.prefix(length)).sorted()
}
check(stands(24, on: 120) == [41.7] && stands(30, on: 120) == [33.3] && stands(60, on: 120) == [16.7], "at 120 films of 24, 30 and 60 are even")
check(stands(30, on: 60) == [33.3] && stands(60, on: 60) == [16.7] && stands(24, on: 60) == [33.3, 50], "at 60 those of 30 and 60; 24 stands for 33 and 50 ms in turn")
check(stands(24, on: 80) == [37.5, 37.5, 50] && stands(30, on: 80) == [25, 37.5, 37.5] && stands(60, on: 80) == [12.5, 12.5, 25], "at 80 none: \(stands(24, on: 80)) \(stands(30, on: 80)) \(stands(60, on: 80))")
/// Such a film on the device, its screen at the film's own rate and Even Motion on: how many refreshes of ten seconds had no picture of
/// their own, over many places of the two clocks to each other.
func hitches(_ rate: Int, on: Int, late: Double) -> (worst: Int, mean: Double) {
    let counts = (0..<40).map { k -> Int in
        var c = FramePace.Cushion(), shown: [Int] = []
        let grid = FramePace.Grid(tick: Double(k) / 40 / Double(rate), interval: 1 / Double(rate))
        for t in film(Double(rate), on: Double(on), to: 11, late: late) {
            let turn = c.turn(arrived: t, grid: grid, lead: 0.0167, period: 1 / Double(on))
            if t > 1 { shown.append(Int((turn.refresh * Double(rate)).rounded())) }
        }
        return zip(shown, shown.dropFirst()).filter { $1 - $0 != 1 }.count
    }
    return (counts.max()!, Double(counts.reduce(0, +)) / 40)
}
for (rate, on) in [(24, 80), (30, 80), (60, 80), (24, 60), (30, 120), (60, 120), (80, 80)] {
    let h = hitches(rate, on: on, late: 0.002)
    print("  a film of \(rate) on a Virtual Desktop at \(on), the device's screen at \(rate) with Even Motion: \(h.mean) uneven pictures of \(rate * 10), \(h.worst) at worst")
}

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
func second(_ times: [Double], ticks: [Double], interval: Double, own: Bool = false, asked: Int? = 120) -> FramePace.Second {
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
ideal.handed = 120; ideal.overtaken = 0; ideal.even = FramePace.Even(); ideal.screen = 120; ideal.asked = 120
check(at120 == ideal, "120 on 120: \(at120)")
let at60 = second(every(hz120, from: 0.004, count: 120), ticks: every(1.0 / 60, from: 1.0 / 60, count: 60), interval: 1.0 / 60, asked: nil)
check(at60.handed == 120 && at60.overtaken == 60 && at60.screen == 60 && at60.asked == nil, "120 on a screen held to 60: every other one overtaken: \(at60)")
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
check(unclocked.handed == 120 && unclocked.overtaken == nil && unclocked.screen == nil && unclocked.asked == nil,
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
broken.refreshed(at: 0.2, next: 0.2, asked: 120)
check(broken.closedAlone.screen == nil && broken.closedAlone.overtaken == nil, "a tick of no length counts nothing")

// Frames that came after the tick, before the clock's thread told of it, wait for the next one.
var after = FramePace.Counts()
for t in [0.5, 0.5005, 0.5006] { after.came(at: t, own: false, clocked: true) }
after.refreshed(at: 0.5002, next: 0.5002 + hz120, asked: 120)
after.refreshed(at: 0.5002 + hz120, next: 0.5002 + 2 * hz120, asked: 120)
check(after.closedAlone.overtaken == 1, "two after the tick are one picture at the next, once: \(after.closedAlone)")

// Across a second's end: a frame that waits for its refresh is the next second's.
var across = FramePace.Counts()
across.came(at: 0.990, own: false, clocked: true)
across.refreshed(at: 0.992, next: 1.0, asked: 120)
across.came(at: 0.994, own: false, clocked: true)
let before = across.close(elapsed: 1)
across.came(at: 0.996, own: false, clocked: true)
across.refreshed(at: 1.0, next: 1.008, asked: 120)
let next = across.close(elapsed: 1)
check(before.handed == 2 && before.overtaken == 0 && next.handed == 1 && next.overtaken == 1, "a frame waiting at the second's end is overtaken in the next: \(before) \(next)")
// The clock stands still (Sill in the background) while frames go on: none of them wait for it.
var still = FramePace.Counts()
for t in every(hz120 / 2, count: 240) { still.came(at: t, own: false, clocked: true) }
_ = still.close(elapsed: 1)
still.came(at: 5.001, own: false, clocked: true)
still.refreshed(at: 5.002, next: 5.002 + hz120, asked: 120)
check(still.closedAlone.overtaken == 0, "frames of a second without one refresh are forgotten: \(still.closedAlone)")
// A frame that came unclocked drops what waited.
var off = FramePace.Counts()
off.came(at: 1.999, own: false, clocked: true)
off.came(at: 1.9995, own: false, clocked: false)
off.refreshed(at: 2, next: 2 + hz120, asked: 120)
check(off.closedAlone.overtaken == 0, "a clock that stopped forgets the frames that waited for it")

// Against an oracle: random frames and rates, ticks on time or missing.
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
// From arriving to the screen with iOS's layer: how long after a frame came its time was, by Sill, and how long after that iOS showed
// it, by iOS's total (Second.toShownMean). Played with Even Motion on and off: what is said is what the frames took.
for even in [true, false] {
    var c = FramePace.Counts(), cushion = FramePace.Cushion(), rng = LCG(s: 3), frames = 0, late = 0.0, took: [Double] = []
    let g = FramePace.Grid(tick: 0, interval: hz120)
    for second in 1...3 {
        for n in 0..<120 {
            let t = Double(second) + (Double(n) + 0.3 + 0.2 * rng.next()) * hz120
            let turn = cushion.turn(arrived: t, grid: g, lead: 2 * hz120)
            let time = even ? turn.at : t, shown = even ? turn.refresh : g.refresh(from: t + 0.0114)
            c.came(at: t, own: false, clocked: false, ahead: time - t)
            frames += 1; late += max(0, shown - time)
            if second == 3 { took.append(shown - t) }
        }
        c.layer(frames: 500 + frames, dropped: 7, late: 40 + late, at: Double(second) + 1)
        let s = c.close(elapsed: 1), mean = Spread.tenth(took.reduce(0, +) / 120 * 1000)
        if second == 1 { check(s.toShownMean == nil, "one reading says nothing of it either") }
        if second == 3 {
            check(s.toShownMean == mean && mean > (even ? 16.7 : 11.4) && s.toShown == nil, "Even Motion \(even ? "on" : "off"): arriving to shown is what the frames took, \(mean) ms: \(s.toShownMean ?? -1)")
            check(s.line.contains("120 shown in \(mean) ms on average"), "and on the line: \(s.line)")
        }
    }
}
/// Two readings a second apart round some frames: `ahead` for each, and iOS's dropped and late.
func arriving(_ ahead: [Double?], dropped: Int = 0, late: Double? = 0.5, before: Double? = 0, last: Int = 0) -> Double? {
    var c = FramePace.Counts()
    c.came(at: 9, own: false, clocked: false)       // before the first reading: not among them
    c.layer(frames: last, dropped: 0, late: before, at: 10)
    _ = c.close(elapsed: 1)
    for a in ahead { c.came(at: 10.5, own: false, clocked: false, ahead: a) }
    c.layer(frames: last + ahead.count, dropped: dropped, late: late, at: 11)
    return c.close(elapsed: 1).toShownMean
}
check(arriving(Array(repeating: 0.01, count: 100)) == 15, "10 ms ahead, 5 ms late: 15: \(String(describing: arriving(Array(repeating: 0.01, count: 100))))")
check(arriving(Array(repeating: 0.01, count: 100), dropped: 50) == 20, "iOS's lateness is of those it showed")
check(arriving(Array(repeating: 0.01, count: 99) + [nil]) == nil, "one shown at once, with no time: not known")
check(arriving(Array(repeating: 0.01, count: 100), dropped: 100) == nil && arriving([]) == nil, "none shown: nothing")
check(arriving(Array(repeating: 0.01, count: 100), late: nil) == nil && arriving(Array(repeating: 0.01, count: 100), before: nil) == nil && arriving(Array(repeating: 0.01, count: 100), late: 0.5, before: 9) == nil,
      "iOS does not say, or counts from 0 again: nothing")
check(arriving(Array(repeating: -0.002, count: 100)) == 5, "never less than iOS's own")
var asleep = FramePace.Counts()
asleep.layer(frames: 100, dropped: 0, late: 0, at: 10); asleep.came(at: 10.5, own: false, clocked: false, ahead: 0.01); asleep.layerSilent()
asleep.layer(frames: 100, dropped: 0, late: 0, at: 11); asleep.came(at: 11.5, own: false, clocked: false, ahead: 0.02); asleep.layer(frames: 101, dropped: 0, late: 0, at: 12)
check(asleep.close(elapsed: 1).toShownMean == 20, "nothing kept over a reading that did not come")
var twoSeconds = FramePace.Counts()
twoSeconds.layer(frames: 0, dropped: 0, late: 0, at: 10); twoSeconds.came(at: 10.5, own: false, clocked: false, ahead: 0.01)
_ = twoSeconds.close(elapsed: 1)                    // iOS's answer comes after the second's end
twoSeconds.came(at: 11.05, own: false, clocked: false, ahead: 0.03); twoSeconds.layer(frames: 2, dropped: 0, late: 0, at: 11.1)
check(twoSeconds.close(elapsed: 1).toShownMean == 20, "from reading to reading, whenever the second ends")

// Beside the screen's refreshes: never more shown than those, however far apart the two readings were.
var capped = FramePace.Counts()
capped.layer(frames: 100, dropped: 0, at: 10); capped.layer(frames: 222, dropped: 1, at: 11)
capped.refreshed(at: 11, next: 11 + hz120, asked: 120)
let cap = capped.close(elapsed: 1)
check(cap.shown == 120 && cap.dropped == 1, "121 shown on a screen of 120 is 120: \(cap)")
// A second in which Sill asks for another rate: iOS's count is capped at the faster of the two, whichever came first, and what
// is said to be asked for is the last.
for (first, then) in [(120, 60), (60, 120)] as [(Int, Int)] {
    var changed = FramePace.Counts(), t = 11.0
    changed.layer(frames: 100, dropped: 0, at: 10); changed.layer(frames: 180, dropped: 0, at: 11)
    // More refreshes at 60 than at 120, so that 60 is the second's typical rate.
    for (asked, n) in [(first, first == 60 ? 40 : 20), (then, then == 60 ? 40 : 20)] {
        for _ in 0..<n { changed.refreshed(at: t, next: t + 1 / Double(asked), asked: asked); t += 1 / Double(asked) }
    }
    let c = changed.close(elapsed: 1)
    check(c.shown == 80 && c.screen == 60 && c.asked == then, "from \(first) to \(then) in one second: 80 shown is not cut to 60: \(c)")
}
var letGo = FramePace.Counts()
letGo.refreshed(at: 11, next: 11 + hz120, asked: 60); letGo.refreshed(at: 11 + hz120, next: 11 + 2 * hz120, asked: nil)
let free = letGo.close(elapsed: 1)
check(free.asked == nil && free.screen == 120, "nothing asked any more: not what was asked before: \(free)")
var forTouch = FramePace.Counts()
forTouch.refreshed(at: 11, next: 11 + hz120, asked: 120, raised: true)
check(forTouch.closedAlone.raised, "asked for more than the stream takes")
forTouch.refreshed(at: 11 + hz120, next: 11 + 2 * hz120, asked: 80)
check(!forTouch.closedAlone.raised, "the last word of the second, as what was asked is")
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

check(at120.line == "120 to iOS's layer, 0 overtaken, 0 repeated, screen 120 Hz (asked for 120)", at120.line)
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

// MARK: The screen's refreshes (FrameCushion.swift)

let g = FramePace.Grid(tick: 10, interval: hz120)
func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-5 }
check(g.refresh(from: 10) == 10 && near(g.refresh(from: 10.001), 10 + hz120) && near(g.refresh(from: 10 + hz120), 10 + hz120), "the first refresh at a time or after it")
check(near(g.refresh(from: 10 + 7.2 * hz120), 10 + 8 * hz120) && near(g.refresh(from: 10 - 2.5 * hz120), 10 - 2 * hz120), "ahead of the tick and behind it")

// MARK: How evenly the frames filled them

typealias Even = FramePace.Even
/// Frames as (refresh number, the Mac's frame number), after enough of an even run that the picture counts as running.
func even(_ frames: [(Double, Double)], run: Int = 10, interval: Double = hz120) -> Even {
    var e = FramePace.Evenness()
    for n in 0..<run { e.placed(at: Double(n) * interval, stamp: 1000 + Double(n) * interval, interval: interval) }
    _ = e.close()
    for (r, m) in frames { e.placed(at: (Double(run - 1) + r) * interval, stamp: 1000 + (Double(run - 1) + m) * interval, interval: interval) }
    return e.close()
}
check(even([(1, 1), (2, 2), (3, 3)]) == Even(longest: 8.3), "a frame a refresh: \(even([(1, 1), (2, 2), (3, 3)]))")
check(even([(1, 1), (3, 2), (3, 3), (4, 4)]) == Even(repeats: 1, macs: 0, unseen: 1, longest: 16.7), "one late, the next right behind it: \(even([(1, 1), (3, 2), (3, 3), (4, 4)]))")
check(even([(1, 1), (3, 3), (4, 4)]) == Even(repeats: 1, macs: 1, unseen: 0, longest: 16.7), "one the Mac never made: \(even([(1, 1), (3, 3), (4, 4)]))")
check(even([(1, 1), (5, 3)]) == Even(repeats: 3, macs: 1, longest: 33.3), "one never made, and two refreshes late: \(even([(1, 1), (5, 3)]))")
check(even([(1, 1), (2, 3), (3, 4)]) == Even(longest: 8.3), "one never made, and the cushion covered it")
check(even([(1, 1), (13, 2)]) == Even(repeats: 11, longest: 100), "a stall on the way, twelve refreshes long: the Mac's own stamps say it did not stand still")
check(even([(1, 1), (61, 61), (62, 62)]) == Even(longest: 8.3), "half a second of nothing from the Mac: a still picture repeats nothing")
check(even([(1, 1), (30, 30)]).repeats == 28, "but less than a quarter of a second counts")
check(even([(1, 1), (2, -500), (4, -499)]) == Even(longest: 8.3), "a Mac whose clock was set back says nothing of the time between, nor what follows till it runs again")
check(even([(2, 2), (4, 4), (6, 6), (8, 8), (10, 10), (12, 12), (14, 14)]).repeats == 4, "a film of 60 begins: refreshes repeat till it is known for one: \(even([(2, 2), (4, 4), (6, 6), (8, 8), (10, 10), (12, 12), (14, 14)]))")
check(even((1...40).map { (Double(2 * $0), Double(2 * $0)) }).repeats == 4, "and then none")
check(even([(2, 2)], run: 8).repeats == 0 && even([(2, 2)], run: 9).repeats == 1, "eight times between frames before anything counts")
check(even((1...40).map { let n = Double($0 + ($0 - 1) / 3); return (n, n) }).repeats == 13, "90 a second on 120: every fourth refresh, and the Mac's: \(even((1...40).map { let n = Double($0 + ($0 - 1) / 3); return (n, n) }))")
check(even([(1.3, 1), (1.9, 2), (3.2, 3)]) == Even(longest: 8.3), "the screen's own word is a little off its grid: \(even([(1.3, 1), (1.9, 2), (3.2, 3)]))")
check(even([(1, .nan), (2, 2)]).repeats == 1 && even([(.infinity, 1), (1, 1)]) == Even(longest: 8.3), "no stamp or no refresh is no frame")
var twice = FramePace.Evenness()
for n in 0..<10 { twice.placed(at: Double(n) * hz120, stamp: Double(n) * hz120, interval: hz120, held: n % 2 == 0) }
check(twice.close().held == 5 && twice.close() == Even(), "the held ones counted, and a second's end starts again")
twice.placed(at: 11 * hz120, stamp: 10 * hz120, interval: hz120)
check(twice.close() == Even(repeats: 1, longest: 16.7), "a second's first frame against the last one's last")
twice.placed(at: 12 * hz120, stamp: 11 * hz120, interval: 0)
check(twice.close() == Even(), "no interval, nothing counted")


// A stream slower than the screen: each frame has as many refreshes as the two rates make, and only more are repeats.
/// As `even`, for a stream of `rate`: (refresh number, the Mac's frame number) on a screen of 120.
func evenAt(_ rate: Double, _ frames: [(Double, Double)], period: Bool = true) -> Even {
    var e = FramePace.Evenness()
    let each = 120 / rate
    for n in 0..<10 { e.placed(at: (Double(n) * each).rounded(.up) * hz120, stamp: Double(n) / rate, interval: hz120, period: period ? 1 / rate : nil) }
    _ = e.close()
    for (r, m) in frames { e.placed(at: ((9 * each).rounded(.up) + r) * hz120, stamp: (9 + m) / rate, interval: hz120, period: period ? 1 / rate : nil) }
    return e.close()
}
check(evenAt(60, [(2, 1), (4, 2), (6, 3)]) == Even(longest: 16.7), "60 on 120: two each: \(evenAt(60, [(2, 1), (4, 2), (6, 3)]))")
check(evenAt(60, [(2, 1), (5, 2), (6, 3)]) == Even(repeats: 1, longest: 25), "one a refresh late: \(evenAt(60, [(2, 1), (5, 2), (6, 3)]))")
check(evenAt(60, [(2, 1), (6, 3)]) == Even(repeats: 2, macs: 2, longest: 33.3), "one the Mac never made leaves two: \(evenAt(60, [(2, 1), (6, 3)]))")
check(evenAt(60, [(2, 1), (7, 3)]) == Even(repeats: 3, macs: 2, longest: 41.7), "and the third is not the Mac's: \(evenAt(60, [(2, 1), (7, 3)]))")
check(evenAt(75, [(2, 1), (3, 2), (5, 3), (6, 4), (8, 5)]) == Even(longest: 16.7), "75 on 120: one and two in turn, no repeat: \(evenAt(75, [(2, 1), (3, 2), (5, 3), (6, 4), (8, 5)]))")
check(evenAt(90, [(2, 1), (3, 2), (4, 3), (6, 4), (7, 5), (8, 6)]) == Even(longest: 16.7), "90 on 120: one, one and two in turn, no repeat: \(evenAt(90, [(2, 1), (3, 2), (4, 3), (6, 4), (7, 5), (8, 6)]))")
check(evenAt(90, [(2, 1), (3, 2), (6, 3), (7, 4)]) == Even(repeats: 1, longest: 25), "…a refresh more than that is one: \(evenAt(90, [(2, 1), (3, 2), (6, 3), (7, 4)]))")
check(evenAt(90, [(2, 1), (4, 3)]).macs == 0 && evenAt(90, [(2, 1), (5, 3)]) == Even(repeats: 1, macs: 1, longest: 25), "…and one the Mac never made is the Mac's: \(evenAt(90, [(2, 1), (5, 3)]))")
check(FramePace.Evenness.share(1) == 1 && FramePace.Evenness.share(2) == 2 && FramePace.Evenness.share(4) == 4 && FramePace.Evenness.share(1.998) == 2 && FramePace.Evenness.share(4.0 / 3) == 2
      && FramePace.Evenness.share(1.6) == 2 && FramePace.Evenness.share(80.0 / 75) == 1, "a frame's share: a rhythm's two, a rare hitch none")
check(evenAt(60, [(2, 1), (5, 2)], period: false) == Even(), "with no word of the stream's rate, 60 has no rhythm of the screen's")
check(evenAt(60, (1...40).map { (Double(4 * $0), Double(2 * $0)) }).repeats == 8, "a film of 30 in a stream of 60: until it is known for one")

// In a second's count: said with the refreshes, and with the cushion in place of what came for one refresh.
var evened = FramePace.Counts()
for n in 0..<10 {
    evened.came(at: Double(n) * hz120, own: false, clocked: false)
    evened.placed(at: Double(n == 9 ? 8 : n) * hz120, stamp: Double(n) * hz120, interval: hz120, held: n > 6, cushioned: true)
}
check(evened.closedAlone.even == nil && evened.closedAlone.overtaken == nil, "no refreshes, nothing of them")
evened.refreshed(at: 10 * hz120, next: 11 * hz120, asked: 120)
let evenSecond = evened.close(elapsed: 1)
check(evenSecond.even == Even(unseen: 1, longest: nil, held: 3) && evenSecond.overtaken == 1, "with the cushion, overtaken is what it could not place: \(evenSecond)")
evened.placed(at: 10 * hz120, stamp: 10 * hz120, interval: hz120, held: false, cushioned: false)
evened.refreshed(at: 11 * hz120, next: 12 * hz120, asked: 120)
let evenNext = evened.close(elapsed: 1)
check(evenNext.even == Even(repeats: 1, longest: 16.7) && evenNext.overtaken == 0, "the run goes on over a second's end: \(evenNext)")
var plain = FramePace.Counts()
for t in [0.5, 0.501] {
    plain.came(at: t * hz120, own: false, clocked: true)
    plain.placed(at: hz120, stamp: t * hz120, interval: hz120, held: false, cushioned: false)
}
plain.refreshed(at: hz120, next: 2 * hz120, asked: 120)
check(plain.closedAlone.overtaken == 1 && plain.closedAlone.even?.unseen == 1, "without the cushion one overtaken is one, not two: \(plain.closedAlone)")
var saidEven = at120
saidEven.even = Even(repeats: 3, macs: 1, unseen: 2, longest: 16.7, held: 40)
check(saidEven.line == "120 to iOS's layer, 0 overtaken, 3 repeated (1 the Mac skipped), longest 16.7 ms, 40 held, screen 120 Hz (asked for 120)", saidEven.line)
saidEven.lead = 16.7
check(saidEven.line == "120 to iOS's layer, 0 overtaken, 3 repeated (1 the Mac skipped), longest 16.7 ms, 40 held, Even Motion 16.7 ms, screen 120 Hz (asked for 120)", saidEven.line)
saidEven.lead = nil
saidEven.even = Even()
check(saidEven.line == "120 to iOS's layer, 0 overtaken, 0 repeated, screen 120 Hz (asked for 120)", saidEven.line)

// MARK: The cushion

typealias Turn = FramePace.Cushion.Turn
let zero = FramePace.Grid(tick: 0, interval: hz120)
/// The refresh each frame is given (its number), and whether it goes at once ("!"), is held ("+") or neither, for frames ready
/// (arrived and decoded) at these times, counted in refreshes.
func turns(_ ready: [Double]) -> String {
    var c = FramePace.Cushion()
    return ready.map { r -> String in
        let t = c.turn(arrived: r * hz120 - 0.004, grid: zero, lead: 0.004)
        return "\(Int((t.refresh / hz120).rounded()))" + (t.once ? "!" : "") + (t.held ? "+" : "")
    }.joined(separator: " ")
}
check(turns([0.5, 1.5, 2.5, 3.5]) == "1! 2 3 4", "even frames: none held: \(turns([0.5, 1.5, 2.5, 3.5]))")
check(turns([0.9, 2.1, 2.9, 3.9, 5.1, 5.9]) == "1! 3! 4+ 5+ 6 7+", "the first late one costs a repeat; the next late one is covered: \(turns([0.9, 2.1, 2.9, 3.9, 5.1, 5.9]))")
check(turns([0.5, 0.7]) == "1! 2+", "two for one refresh: the second a refresh later")
check(turns([0.5, 0.6, 0.7, 0.8]) == "1! 2+ 2+ 2+", "a burst: one held, never more, the newest of them: \(turns([0.5, 0.6, 0.7, 0.8]))")
check(turns([0.5, 0.7, 1.5, 2.5, 4.5, 5.5]) == "1! 2+ 3+ 4+ 5 6", "a refresh nothing came for empties it: \(turns([0.5, 0.7, 1.5, 2.5, 4.5, 5.5]))")
check(turns([0.5, 0.7, 40.5, 41.5]) == "1! 2+ 41! 42", "after a still picture the first goes at once: \(turns([0.5, 0.7, 40.5, 41.5]))")
check(turns([0.5, 2.5, 4.5, 6.5]) == "1! 3! 5! 7!", "60 a second on 120: all at once")

// A stream slower than the screen: as many refreshes apart as its frames are, whatever jitter, once one came late.
func turns(_ ready: [Double], every: Double) -> String {
    var c = FramePace.Cushion()
    return ready.map { r -> String in
        let t = c.turn(arrived: r * hz120 - 0.004, grid: zero, lead: 0.004, period: every * hz120)
        return "\(Int((t.refresh / hz120).rounded()))" + (t.once ? "!" : "") + (t.held ? "+" : "")
    }.joined(separator: " ")
}
check(turns([0.5, 2.5, 4.5, 6.5], every: 2) == "1! 3 5 7", "60 on 120, even: none held: \(turns([0.5, 2.5, 4.5, 6.5], every: 2))")
check(turns([0.9, 2.9, 5.1, 6.9, 8.9, 11.1], every: 2) == "1! 3 6! 8+ 10+ 12", "one late, and from then on each two after the last: \(turns([0.9, 2.9, 5.1, 6.9, 8.9, 11.1], every: 2))")
check(turns([0.5, 0.6, 0.7, 0.8], every: 2) == "1! 2+ 2+ 2+", "a burst: one held, one refresh at most: \(turns([0.5, 0.6, 0.7, 0.8], every: 2))")
check(turns([0.5, 4.5, 6.5], every: 2) == "1! 5! 7", "a frame missing: the next at once")
check(turns((0..<11).map { Double($0) * 1.6 + 0.99 }, every: 1.6) == "1! 3 5 7+ 8 10+ 11 13 15+ 16 18+", "75 on 120: eight refreshes for five frames: \(turns((0..<11).map { Double($0) * 1.6 + 0.99 }, every: 1.6))")
check(turns([0.5, 1.5, 2.5, 3.5], every: 0.5) == "1! 2 3 4", "a screen slower than the stream (heat): a refresh each")
// Its time: half a refresh of 120 before, on a slower screen too, so that no other refresh of a faster panel lies between.
for (hz, before) in [(120.0, hz120 / 2), (80, hz120 / 2), (60, hz120 / 2), (30, hz120 / 2), (240, 1.0 / 480)] {
    var c = FramePace.Cushion()
    let g = FramePace.Grid(tick: 0, interval: 1 / hz)
    _ = c.turn(arrived: 0.001, grid: g, lead: 0)
    let t = c.turn(arrived: 0.001 + 1 / hz, grid: g, lead: 0, period: 1 / hz)
    check(!t.once && near(t.refresh - t.at, before) && near(FramePace.slot(1 / hz), before), "at \(hz): \(t)")
}
// The refreshes are a few millionths off from tick to tick, and the frame before was placed by an older one: no extra refresh.
var ticks = FramePace.Cushion(), wobbly: [Turn] = []
for n in 0..<400 {
    let g = FramePace.Grid(tick: Double(n) / 60 + (n % 2 == 0 ? 8e-6 : -8e-6), interval: 1.0 / 60)
    wobbly.append(ticks.turn(arrived: Double(n) / 60 + 0.004, grid: g, lead: 0.004, period: 1.0 / 60))
}
check(zip(wobbly, wobbly.dropFirst()).allSatisfy { abs($1.refresh - $0.refresh - 1.0 / 60) < 1e-4 } && !wobbly.contains(where: \.held), "a tick's own few millionths hold nothing")
// The refreshes a little closer together than the clock says they are: each frame goes by the refresh it had, so nothing adds up
// to a refresh too many.
var drifting = FramePace.Cushion(), drifted: [Turn] = []
let closer = 0.999 / 60
for n in 0..<2_000 {
    let g = FramePace.Grid(tick: Double(n) * closer, interval: 1.0 / 60)
    drifted.append(drifting.turn(arrived: Double(n) * closer + 0.004, grid: g, lead: 0.004, period: 1.0 / 60))
}
check(zip(drifted, drifted.dropFirst()).allSatisfy { abs($1.refresh - $0.refresh - closer) < 1e-4 } && !drifted.contains(where: \.held),
      "a clock a thousandth off adds nothing up: \(drifted.firstIndex(where: \.held).map(String.init) ?? "none held")")

// Another lead: a frame is given the first refresh it can be ready for by that.
var longer = FramePace.Cushion()
let shortLead = longer.turn(arrived: 0.4 * hz120, grid: zero, lead: 0.5 * hz120), longLead = longer.turn(arrived: 1.4 * hz120, grid: zero, lead: 1.5 * hz120)
check(near(shortLead.refresh, hz120) && near(longLead.refresh, 3 * hz120), "the lead asked for is the one used: \(shortLead) \(longLead)")

// One that goes at once goes when it came, but never before the time of the one before it, which may not have shown yet.
var order = FramePace.Cushion()
let firstOne = order.turn(arrived: 0.1 * hz120, grid: zero, lead: 2 * hz120), secondOne = order.turn(arrived: 0.2 * hz120, grid: zero, lead: 2 * hz120)
let afterGap = order.turn(arrived: 2.3 * hz120, grid: zero, lead: 2 * hz120)
check(firstOne.once && near(firstOne.at, 0.1 * hz120) && !secondOne.once && near(secondOne.at, 3.5 * hz120), "at once, then at its own time: \(firstOne) \(secondOne)")
check(afterGap.once == false && afterGap.at > secondOne.at, "in order: \(afterGap)")
var gapped = FramePace.Cushion()
_ = gapped.turn(arrived: 0.1 * hz120, grid: zero, lead: 2 * hz120)
let evenOne = gapped.turn(arrived: 0.9 * hz120, grid: zero, lead: 2 * hz120)       // held: refresh 4, its time 3.5
let gapOne = gapped.turn(arrived: 3.3 * hz120, grid: zero, lead: 2 * hz120)          // for 6, two after: at once, but not before 3.5
check(evenOne.held && gapOne.once && gapOne.at > evenOne.at && gapOne.at < evenOne.at + 1e-4, "at once, but not before the one waiting: \(evenOne) \(gapOne)")

// Held for as long as the picture moves, needed or not: letting go would cost a frame never shown.
var moving = FramePace.Cushion()
_ = moving.turn(arrived: 0.5 * hz120, grid: zero, lead: 0)
let given = (0..<1200).map { moving.turn(arrived: (Double($0) + 0.6) * hz120, grid: zero, lead: 0) }
check(given.allSatisfy(\.held), "held all the while")
check(zip(given, given.dropFirst()).allSatisfy { near($0.refresh + hz120, $1.refresh) && $0.at < $1.at }, "each a refresh of its own, in order")

// MARK: How long before its refresh (Lead)

typealias Lead = FramePace.Lead
func lead(_ decodeMs: Double?, _ interval: Double = hz120) -> Double {
    var l = Lead()
    if let decodeMs { l.measured(decodeMs / 1000) }
    return (l.value(interval: interval) * 10_000).rounded() / 10
}
check(lead(nil) == 16.7, "nothing measured: two refreshes: \(lead(nil))")
check(lead(11.3) == 16.7 && lead(11.5) == 16.7, "the Duo's at 2804×1700: 16.7 ms, where 16 lost none: \(lead(11.3)) \(lead(11.5))")
check([lead(0.5), lead(4.1), lead(4.2), lead(8.3), lead(8.4), lead(12.4), lead(12.6)] == [8.3, 8.3, 12.5, 12.5, 16.7, 16.7, 20.8],
      "the decoding and half a refresh, up to the next half: \([lead(0.5), lead(4.1), lead(4.2), lead(8.3), lead(8.4), lead(12.4), lead(12.6)])")
check(lead(20) == 25 && lead(200) == 25, "three refreshes at most")
check(lead(11.4, 1 / 60) == 16.7 && lead(11.4, 1 / 80) == 16.7 && lead(11.4, 1 / 30) == 16.7 && lead(nil, 1 / 30) == 16.7, "the same on a screen asked for less: \(lead(11.4, 1 / 60)) \(lead(11.4, 1 / 30))")
check(lead(11.4, 1 / 240) == 12.5, "and in smaller steps on a faster one: \(lead(11.4, 1 / 240))")
for ms in stride(from: 0.5, through: 16.6, by: 0.1) {
    check(lead(ms) >= ms + 4.1 && lead(ms) < ms + 8.5, "\(ms) ms: decoded by the frame's time, half a refresh before its refresh, and no refresh more than it needs: \(lead(ms))")
}
var speed = Lead()
func says(_ ms: Double...) -> Double { ms.forEach { speed.measured($0 / 1000) }; return (speed.value(interval: hz120) * 10_000).rounded() / 10 }
check(says(11.4) == 16.7 && says(13) == 20.8, "slower: at once")
check(says(12.4, 12.4, 12.4, 12.4) == 20.8, "a little quicker: kept, so that it does not go back and forth")
check(says(11.4, 11.4) == 20.8 && says(11.4) == 16.7, "quicker for three readings: down")
check(says(8, 8, 11, 8, 8) == 16.7 && says(8.2) == 12.5, "three running, not three in all; the slowest of them")
check(says(1, 1, 4.5) == 12.5, "the slowest of the three counts")
check(says(0, -1, .nan, .infinity) == 12.5, "no time is no reading")

// What iOS says it never showed, second by second: (lost, of them without a refresh of their own).
func after(_ seconds: [(Int, Int)], decode: Double = 11.4) -> Double {
    var l = Lead(); l.measured(decode / 1000)
    for (lost, shared) in seconds { l.second(lost: lost, shared: shared) }
    return (l.value(interval: hz120) * 10_000).rounded() / 10
}
check(after([(2, 0), (2, 0), (1, 0), (2, 0)]) == 20.8, "seven in four seconds, as with 12 ms on the Duo: half a refresh more")
check(after([(0, 0), (1, 0), (0, 0), (1, 0), (1, 0), (0, 0), (1, 0), (1, 0), (1, 0), (1, 0)]) == 16.7, "one now and then: nothing")
check(after([(20, 20), (0, 0), (0, 0), (0, 0)]) == 16.7 && after([(0, 20), (20, 0), (0, 0), (0, 0)]) == 16.7, "a burst after a stall is none of it, in its second or the next")
check(after([(30, 0)]) == 20.8 && after([(30, 0), (30, 0)]) == 25 && after([(30, 0), (30, 0), (30, 0)]) == 25, "again, and no more than twice")
check(after(Array(repeating: (30, 0), count: 9), decode: 1) == 16.7, "twice at most, where three refreshes are far")
var again = Lead(); again.measured(0.0114); again.second(lost: 30, shared: 0)
var warmer = again; warmer.afresh(sameSize: true)
check(near(warmer.value(interval: hz120), 2 * hz120) && warmer.decode == 0.0114, "the device's warmth changed: from the measured time again")
var resized = again; resized.measured(0.003); resized.afresh(sameSize: false)
check(resized == Lead() && near(resized.value(interval: hz120), 2 * hz120), "another size: nothing known")

check(Lead.typical([]) == nil && Lead.typical([1, 1, 1, 1]) == nil, "a decoder starting says nothing")
check(Lead.typical([90, 90, 90, 90, 5, 1, 4, 2, 3, 8, 7, 6]) == 3, "the quicker quarter's slowest: \(String(describing: Lead.typical([90, 90, 90, 90, 5, 1, 4, 2, 3, 8, 7, 6])))")

// The frame test as Noah's Duo ran it (2026-12-22), in a model: the same uneven frames (FrameTest.Feeder's numbers), each ready
// 11.5 to 14.5 ms after it came, which fits his five lines best. Frames never shown of the last 480, over 50 phases.
struct Same: RandomNumberGenerator {
    var state: UInt64 = 20_261_222
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
func duoLoses(_ lead: Double?) -> (mean: Double, most: Int, wait: Double) {
    var waited = 0.0
    let all = (0..<50).map { phase -> Int in
        var r = Same(), own = LCG(s: 5), c = FramePace.Cushion(), due = 0.0, slots: [Int] = []
        let every = hz120 * (1 + 1 / 480.0)
        for n in 0..<598 {
            let sent = 1 + Double(phase) / 50 * hz120 + Double(n) * every
            due = max(due + 1e-5, sent + min(0.875, -log(Double.random(in: 1e-9...1, using: &r)) / 8) * every)
            var at = zero.refresh(from: due + 0.0115 + own.next() * 0.003)
            if let lead { let t = c.turn(arrived: due, grid: zero, lead: lead); if !t.once { at = max(at, t.refresh) } }
            waited += at - due
            slots.append(Int((at / hz120).rounded()))
        }
        var lost = 0, next = Int.max
        for (n, s) in slots.enumerated().reversed() { if s >= next { lost += n >= 118 ? 1 : 0 } else { next = s } }
        return lost
    }
    return (Double(all.reduce(0, +)) / 50, all.max()!, waited / 50 / 598 * 1000)
}
var known = Lead(); known.measured(0.0114)
let ruled = duoLoses(known.value(interval: hz120))
print("the Duo's frame test in a model, frames never shown of 480 (measured): " + [(nil, 46), (4, 34), (8, 29), (12, 7), (16, 0)].map { (ms: Double?, was: Int) in
    let m = duoLoses(ms.map { $0 / 1000 })
    return "\(ms.map { "\(Int($0)) ms" } ?? "not even") " + String(format: "%.1f", m.mean) + " (\(was))"
}.joined(separator: ", ") + "; by the rule, " + String(format: "%.1f", ruled.mean) + ", \(ruled.most) at most")
print(String(format: "  from arriving to the screen, on average: %.1f ms without, %.1f with", duoLoses(nil).wait, ruled.wait))
check(ruled.most == 0, "the rule's lead loses none at any phase: \(ruled)")
check(duoLoses(nil).mean > 30 && duoLoses(0.012).mean > 1 && duoLoses(0.016).most == 0, "the model loses where the Duo did, and none where it did not")

// MARK: The switch

check(EvenMotion.title == "Even Motion" && EvenMotion.footnote == "Better paced frametimes. Slightly more delay. Avoids stutter. Recommended on.", "Noah's words")
check(EvenMotion.footnoteSpoken == EvenMotion.footnote.replacingOccurrences(of: "frametimes", with: "frame times"), "and as VoiceOver says them")
check(EvenMotion.offered(screen: 120) && EvenMotion.offered(screen: 80) && !EvenMotion.offered(screen: 60) && !EvenMotion.offered(screen: 30), "only on a screen faster than 60 Hz")
let suite = "sill.frame-pace.check"
let kept = UserDefaults(suiteName: suite)!
kept.removePersistentDomain(forName: suite)
check(EvenMotion.stored(kept), "on unless turned off")
kept.set(false, forKey: EvenMotion.key)
check(!EvenMotion.stored(kept) && EvenMotion.key == "Sill.evenMotion", "off when turned off")
kept.set(true, forKey: EvenMotion.key)
check(EvenMotion.stored(kept), "and on again")
kept.removePersistentDomain(forName: suite)

// MARK: Two clocks, a link that delivers unevenly, and a Mac that skips a refresh now and then: with the cushion and without

/// What a screen shows of frames given a refresh each: the newest for it, else the one before again. Counted by itself, not
/// by Evenness, from the first frame to the last.
struct Shown { var refreshes = 0, repeats = 0, unseen = 0, missing = 0, added = 0.0, mostAdded = 0.0, frames = 0 }
struct Link { var name: String; var late: Double; var skips: Double; var ppm = 0.0 }

/// `seconds` of 120 a second. The frames leave the Mac on its clock (`ppm` off the screen's), each comes later by a random
/// time (`late` seconds on average, an exponential one: the worst of a second's 120 is about 4.7 times it past the
/// typical one: Noah's Duo over Wi-Fi, 2026-12-22, 6 ms past it, the middle of 121 reports), in order.
func show(_ link: Link, seconds: Double, phase: Double, cushion: Bool, seed: UInt64, counted: inout Even) -> Shown {
    var rng = LCG(s: seed), c = FramePace.Cushion(), e = FramePace.Evenness(), out = Shown()
    let made = hz120 * (1 + link.ppm / 1e6)
    var arrived = 0.0, taken: [Int: Int] = [:], least = Int.max, most = 0
    let total = Int(seconds / made)
    for n in 0..<total {
        if rng.next() < link.skips / 120 { out.missing += 1; continue }
        let stamp = (Double(n) + phase) * made
        arrived = max(arrived + 1e-5, stamp + 0.002 - log(max(1e-9, rng.next())) * link.late)
        let own = zero.refresh(from: arrived + FramePace.ready)
        let turn = c.turn(arrived: arrived, grid: zero, lead: FramePace.ready)
        let refresh = cushion ? turn.refresh : own
        let slot = Int((refresh / hz120).rounded())
        taken[slot, default: 0] += 1
        least = min(least, slot); most = max(most, slot)
        out.added += refresh - own; out.mostAdded = max(out.mostAdded, refresh - own); out.frames += 1
        if !turn.once { check(turn.at > refresh - 0.51 * hz120 && (turn.at < refresh || !cushion), "shown at its own refresh, \(turn.at) for \(refresh)") }
        e.placed(at: refresh, stamp: stamp, interval: hz120, held: cushion && turn.held)
    }
    out.refreshes = most - least + 1
    out.repeats = out.refreshes - taken.count
    out.unseen = out.frames - taken.count
    let s = e.close()
    counted.repeats += s.repeats; counted.macs += s.macs; counted.unseen += s.unseen; counted.held += s.held
    return out
}

let links = [Link(name: "USB, the Mac skips nothing", late: 0.0002, skips: 0),
             Link(name: "Wi-Fi tonight, the Mac skips nothing", late: 0.0013, skips: 0),
             Link(name: "Wi-Fi tonight, 0.18 skipped a second", late: 0.0013, skips: 0.18),
             Link(name: "Wi-Fi tonight, clocks 50 millionths apart", late: 0.0013, skips: 0.18, ppm: 50),
             Link(name: "rougher Wi-Fi, 0.4 skipped a second", late: 0.0025, skips: 0.4)]
print("a second, over 100 phases of the two clocks of 20 s each:        repeated   (worst phase)  the Mac's  never shown   added ms")
for link in links {
    var results: [Bool: (repeats: Double, unseen: Double, worst: Double, added: Double)] = [:]
    for on in [false, true] {
        var all = Shown(), counted = Even(), worst = 0.0
        for p in 0..<100 {
            let s = show(link, seconds: 20, phase: Double(p) / 100, cushion: on, seed: UInt64(7 + p), counted: &counted)
            all.refreshes += s.refreshes; all.repeats += s.repeats; all.unseen += s.unseen; all.missing += s.missing
            all.added += s.added; all.frames += s.frames; all.mostAdded = max(all.mostAdded, s.mostAdded)
            worst = max(worst, Double(s.repeats) / 20)
        }
        let seconds = Double(all.refreshes) / 120
        let r = (repeats: Double(all.repeats) / seconds, unseen: Double(all.unseen) / seconds, worst: worst, added: all.added / Double(all.frames) * 1000)
        results[on] = r
        func f(_ v: Double, _ width: Int) -> String { let t = String(format: "%.2f", v); return String(repeating: " ", count: max(0, width - t.count)) + t }
        print("  \(link.name.padding(toLength: 44, withPad: " ", startingAt: 0)) \(on ? "even" : "as now") \(on ? "  " : "")  \(f(r.repeats, 8)) \(f(worst, 13)) \(f(Double(all.missing) / seconds, 12)) \(f(r.unseen, 12)) \(f(r.added, 10))")
        // Evenness counts what the screen did, but for each run's first frames, before the picture is known to run.
        check(abs(counted.repeats - all.repeats) <= 100 + all.repeats / 50 && counted.unseen == all.unseen, "\(link.name): counted \(counted), shown \(all)")
        check(counted.macs <= all.missing, "\(link.name): no more blamed on the Mac than it skipped: \(counted.macs) of \(all.missing)")
        check(all.mostAdded <= hz120 + 1e-9 && (on || all.added == 0), "\(link.name): one refresh added at most: \(all.mostAdded * 1000) ms")
    }
    let now = results[false]!, evened = results[true]!
    check(evened.repeats <= now.repeats + 0.05 && evened.unseen <= now.unseen + 0.05, "\(link.name): never worse: \(now) \(evened)")
    if link.late >= 0.001 { check(evened.unseen < now.unseen / 4, "\(link.name): the unseen gone: \(now) \(evened)") }
}

// MARK: Decoding that takes longer than the cushion thinks (Noah's Duo, 2026-12-22, 23:00: with the cushion 4 to 17 frames a second dropped)

/// Frames never shown a second, when each is really ready `lead` after it came (and up to `spread` more, evenly spread) while
/// the cushion takes `assumed` for it. The screen shows, at each refresh, the newest frame ready whose time has come.
func lost(_ link: Link, seconds: Double, phase: Double, cushion: Bool, assumed: Double, lead: Double, spread: Double, seed: UInt64) -> Double {
    var rng = LCG(s: seed), c = FramePace.Cushion(), arrived = 0.0, slots: [Int] = []
    for n in 0..<Int(seconds * 120) {
        if rng.next() < link.skips / 120 { continue }
        arrived = max(arrived + 1e-5, (Double(n) + phase) * hz120 + 0.002 - log(max(1e-9, rng.next())) * link.late)
        let turn = c.turn(arrived: arrived, grid: zero, lead: assumed)
        var at = zero.refresh(from: arrived + lead + rng.next() * spread)
        if cushion, !turn.once { at = max(at, turn.refresh) }
        slots.append(Int((at / hz120).rounded()))
    }
    var unseen = 0, next = Int.max
    for s in slots.reversed() { if s >= next { unseen += 1 } else { next = s } }
    return Double(unseen) / seconds
}
print("never shown a second, over 100 phases of 20 s, by how long a frame really takes to be ready:   as now   cushion, 4 ms taken   cushion, the right lead")
for link in [links[0], links[2]] {
    for (lead, spread) in [(0.004, 0.0), (0.006, 0.002), (0.008, 0.002), (0.0125, 0.002), (0.0125, 0.004)] {
        func mean(_ on: Bool, _ assumed: Double) -> Double {
            (0..<100).map { lost(link, seconds: 20, phase: Double($0) / 100, cushion: on, assumed: assumed, lead: lead, spread: spread, seed: UInt64(7 + $0)) }.reduce(0, +) / 100
        }
        let now = mean(false, FramePace.ready), short = mean(true, FramePace.ready), right = mean(true, lead + spread)
        print("  " + link.name.padding(toLength: 40, withPad: " ", startingAt: 0) + String(format: "%5.1f to %4.1f ms  %8.2f %18.2f %22.2f", lead * 1000, (lead + spread) * 1000, now, short, right))
        check(short <= now * 1.05 + 0.1, "\(link.name), \(lead): a lead too short is as without a cushion, not worse: \(now) \(short)")
        check(right < 0.15, "\(link.name), \(lead): with the right lead none is lost: \(right)")
        if lead > FramePace.ready + hz120 { check(short > now * 0.9, "\(link.name), \(lead): and a refresh too short it does nothing: \(now) \(short)") }
    }
}

// MARK: The screen at the stream's rate (docs/frame-pacing-plan.md): which of its rates shows a stream evenly

/// What a screen shows of 20 seconds of a stream of `rate` over Wi-Fi as Noah's Duo had it, each frame ready 11.5 to 14.5 ms after
/// it came as there: `screen` gives the refreshes a second at each time (it may change, as with the hand's). Counted from the
/// refreshes alone: frames never shown, frames that stayed longer than their share (rounded to whole refreshes), the longest, how
/// far apart the soonest and the latest twentieth were from the Mac's own time (what an eye that follows the movement sees), and the wait.
struct Look { var unseen = 0.0, long = 0.0, longest = 0.0, spread = 0.0, wait = 0.0 }
func look(rate: Double, even: Bool, phases: Int = 40, screen: (Double) -> Double) -> Look {
    var out = Look(), lags: [Double] = []
    let seconds = 20.0
    for phase in 0..<phases {
        lags = []
        defer { lags.sort(); out.spread += (lags[lags.count * 19 / 20] - lags[lags.count / 20]) * 1000 / Double(phases) }
        var rng = LCG(s: UInt64(31 + phase)), c = FramePace.Cushion(), arrived = 0.0
        // The refreshes: each as long after the last as the rate asked for then makes it.
        var grid: [(at: Double, interval: Double)] = [(0, 1 / screen(0))]
        while let l = grid.last, l.at < seconds + 1 { let i = 1 / screen(l.at); grid.append((l.at + i, i)) }
        var at = 0, shown: [(refresh: Int, stamp: Double)] = [], before = -1.0
        for n in 0..<Int(seconds * rate) {
            let stamp = (Double(n) + Double(phase) / Double(phases)) / rate
            arrived = max(arrived + 1e-5, stamp + 0.002 - log(max(1e-9, rng.next())) * 0.0013)
            while grid[at + 1].at <= arrived { at += 1 }
            let g = FramePace.Grid(tick: grid[at].at, interval: grid[at].interval)
            var time = arrived
            if even { time = c.turn(arrived: arrived, grid: g, lead: known.value(interval: g.interval), period: 1 / rate).at }
            time = max(before + 1e-6, max(time, arrived + 0.0115 + rng.next() * 0.003))      // shown in order, once decoded
            before = time
            var r = at
            while grid[r].at < time { r += 1 }
            shown.append((r, stamp))
            out.wait += grid[r].at - arrived
        }
        var seen: [(refresh: Int, stamp: Double)] = []
        for f in shown { if seen.last?.refresh == f.refresh { seen.removeLast(); out.unseen += 1 }; seen.append(f) }
        for (a, b) in zip(seen, seen.dropFirst()) where a.stamp > 1 {
            let stayed = grid[b.refresh].at - grid[a.refresh].at, share = max(1, (1 / rate / grid[a.refresh].interval + 0.2).rounded()) * grid[a.refresh].interval
            if stayed > share + 0.001 { out.long += 1 }
            out.longest = max(out.longest, stayed)
            lags.append(grid[a.refresh].at - a.stamp)
        }
    }
    let all = Double(phases) * seconds
    out.wait = out.wait / (all * rate) * 1000
    out.unseen /= all; out.long /= all; out.longest *= 1000
    return out
}
print("a stream on a screen asked for a rate, in a model, a second:              never shown   too long   longest ms   apart ms   arriving to shown ms")
func row(_ rate: Double, _ hz: Double, _ even: Bool) -> Look {
    let l = look(rate: rate, even: even) { _ in hz }
    print("  \(Int(rate)) on \(Int(hz))\(even ? ", Even Motion" : "")".padding(toLength: 66, withPad: " ", startingAt: 0)
          + String(format: "%12.2f %10.2f %12.1f %10.1f %14.1f", l.unseen, l.long, l.longest, l.spread, l.wait))
    return l
}
let sixty = [row(60, 60, false), row(60, 60, true), row(60, 120, false), row(60, 120, true)]
let seventyFive = [row(75, 60, true), row(75, 80, true), row(75, 120, true)]
let ninety = [row(90, 60, true), row(90, 80, true), row(90, 120, false), row(90, 120, true)]
let eighty = [row(80, 60, true), row(80, 80, false), row(80, 80, true), row(80, 120, false), row(80, 120, true)]
let thirty = [row(30, 30, false), row(30, 30, true), row(30, 60, true), row(30, 120, true)]
let oneTwenty = row(120, 120, true)
check(sixty[1].unseen < 0.05 && sixty[1].long < 0.1 && sixty[1].longest < 34 && sixty[0].long > 2, "60 on 60 is as even as on 120 with Even Motion, and not without: \(sixty)")
check(thirty[1].unseen < 0.05 && thirty[1].long < 0.1, "30 on 30 too: \(thirty)")
check(oneTwenty.unseen < 0.05, "120 as before: \(oneTwenty)")
check(seventyFive[2].longest < 26 && seventyFive[2].long < 0.5 && seventyFive[1].long > 4 && seventyFive[1].spread > seventyFive[2].spread + 2 && seventyFive[0].unseen > 10,
      "75: on 120 no frame stays too long, on 80 five a second do, on 60 fifteen are never seen: \(seventyFive)")

check(ninety[3].unseen < 0.05 && ninety[3].long < 0.5 && ninety[3].longest < 26 && ninety[1].unseen > 8 && ninety[0].unseen > 25,
      "90: on 120 every frame is seen, for one or two refreshes; on 80 ten a second are not, on 60 thirty: \(ninety)")

check(eighty[2].unseen < 0.05 && eighty[2].long < 0.1 && eighty[2].spread < 3 && eighty[4].unseen < 0.05 && eighty[4].longest < 26 && eighty[4].spread > eighty[2].spread + 1.5 && eighty[0].unseen > 15,
      "80: on 80 every frame is seen once, each as long as the next; on 120, under a finger, for one and two refreshes in turn: \(eighty)")

// The hand's rate in between, as the frame test's `hand`: 1.3 s of every 1.8, so 1.1 changes a second. The change itself costs nothing at 60, and
// at 80 and 30 less than a frame a gesture (120's refreshes are not all 80's too).
func handed(_ rest: Double, _ hand: Double) -> (Double) -> Double { { t in t.truncatingRemainder(dividingBy: 1.8) < 0.5 ? rest : hand } }
for (rate, rest, hand, alone) in [(30.0, 30.0, 120.0, thirty[1]), (60, 60, 120, sixty[1]), (80, 80, 120, eighty[2])] {
    let l = look(rate: rate, even: true, screen: handed(rest, hand))
    print("  \(Int(rate)) on \(Int(rest)), \(Int(hand)) while the hand moves".padding(toLength: 66, withPad: " ", startingAt: 0)
          + String(format: "%12.2f %10.2f %12.1f %10.1f %14.1f", l.unseen, l.long, l.longest, l.spread, l.wait))
    check(l.unseen < alone.unseen + (rate == 60 ? 0.05 : 0.55), "\(rate): less than a frame lost a gesture: \(l)")
    check(l.long < (rate == 80 ? 1.0 : 0.6) && l.longest <= (rate == 80 ? 34 : alone.longest + 1), "\(rate): at most one frame at each change stays a refresh longer: \(l)")
}

print("frame-pace: \(passed) checks passed, \(failed) failed")
exit(failed == 0 ? 0 : 1)
