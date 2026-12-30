import Foundation

// LatencyCode and LatencyMath (iOSClient) on their own: Tests/checks/latency/run.sh.

var failed = 0, passed = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String) {
    if ok { passed += 1 } else { failed += 1; if failed < 40 { print("FAIL \(what())") } }
}
/// The same numbers in every run (SplitMix64).
struct Same: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
var random = Same(state: 20_261_222)
typealias Code = LatencyCode
typealias Reading = LatencyCode.Reading
func near(_ a: Double?, _ b: Double, _ by: Double = 1e-9) -> Bool { a.map { abs($0 - b) <= by } ?? false }

// MARK: The code

func flat(_ s: [[Bool]]) -> [Bool] { Array(s.dropFirst().joined()) }
func any() -> Reading {
    Reading(time: .random(in: 0..<Code.timeWrap, using: &random), taps: .random(in: 0..<Code.tapWrap, using: &random),
            tapAge: .random(in: 0...Code.tapAgeNone, using: &random), toRefresh: .random(in: 0...Code.refreshNone, using: &random))
}
for _ in 0..<20_000 {
    let r = any()
    check(Code.reading(flat(Code.squares(r))) == r, "a code read back: \(r)")
}
check(Code.squares(any()).count == 5 && Code.squares(any()).allSatisfy { $0.count == 17 }, "five rows of seventeen")
check(Code.squares(any())[0] == (0..<17).map { $0 % 2 == 0 }, "the first row alternates, black at both ends")
check(Code.timeBits + Code.tapBits + Code.ageBits + Code.refreshBits + 16 == 4 * Code.columns, "every square used")
do {
    let r = any(), s = flat(Code.squares(r))
    for i in s.indices { var t = s; t[i].toggle(); check(Code.reading(t) == nil, "square \(i) turned: not read") }
    for i in s.indices.dropLast() { var t = s; t[i].toggle(); t[i + 1].toggle(); check(Code.reading(t) == nil, "squares \(i) and the next turned: not read") }
    check(Code.reading(Array(s.dropLast())) == nil && Code.reading([]) == nil, "too few squares")
    check(Code.reading([Bool](repeating: true, count: 68)) == nil && Code.reading([Bool](repeating: false, count: 68)) == nil, "all black, all white: no code")
}
check(Code.check("123456789".utf8.flatMap { b in (0..<8).reversed().map { (b >> $0) & 1 == 1 } }) == 0x29B1, "the sum is CRC-16 CCITT (its published test value)")

// From clocks to a reading and back.
let wall = 1_766_460_000.12345
do {
    let r = Code.reading(at: wall, taps: 3, tapAge: 0.0123, toRefresh: 0.00412)
    check(r.taps == 3 && r.tapAge == 123 && r.toRefresh == 41, "clicks, age and wait in tenths: \(r)")
    check(near(Code.whole(r.time, near: wall + 0.04), wall, 6e-5), "the time whole again")
    check(near(Code.whole(r.time, near: wall - 3000), wall, 6e-5) && near(Code.whole(r.time, near: wall + 3000), wall, 6e-5), "within 50 minutes either way")
    let none = Code.reading(at: wall, taps: 0, tapAge: nil, toRefresh: nil)
    check(none.tapAge == Code.tapAgeNone && none.toRefresh == Code.refreshNone, "not known is said")
    let far = Code.reading(at: wall, taps: 64 + 5, tapAge: 2, toRefresh: 0.5)
    check(far.taps == 5 && far.tapAge == Code.tapAgeNone && far.toRefresh == Code.refreshNone, "past what fits: not known; clicks go round")
    check(Code.reading(at: wall, taps: -1, tapAge: -1, toRefresh: .nan) == Reading(time: none.time, taps: 63), "nonsense is not known")
    for i in 0..<400 {
        let t = wall + Double(i) * 33.7
        let r = Code.reading(at: t, taps: 0, tapAge: nil, toRefresh: nil)
        check(r.time >= 0 && r.time < Code.timeWrap && near(Code.whole(r.time, near: t + 0.05), t, 6e-5), "across the wrap at \(i)")
    }
}

// MARK: In a picture

/// A picture of one byte a pixel, or of four with the green among them.
struct Image {
    var width: Int, height: Int, step: Int
    var bytes: [UInt8]
    init(_ width: Int, _ height: Int, step: Int = 1, fill: UInt8 = 90) { self.width = width; self.height = height; self.step = step; bytes = [UInt8](repeating: fill, count: width * height * step) }
    mutating func set(_ x: Int, _ y: Int, _ v: Double) { if x >= 0, y >= 0, x < width, y < height { bytes[(y * width + x) * step + (step == 4 ? 1 : 0)] = UInt8(max(0, min(255, v))) } }
    func get(_ x: Int, _ y: Int) -> Double { Double(bytes[(min(height - 1, max(0, y)) * width + min(width - 1, max(0, x))) * step + (step == 4 ? 1 : 0)]) }
    func plane<T>(_ body: (Code.Plane) -> T) -> T {
        bytes.withUnsafeBufferPointer { body(Code.Plane(base: $0.baseAddress! + (step == 4 ? 1 : 0), width: width, height: height, row: width * step, step: step)) }
    }
    mutating func noise(_ by: Int) { for y in 0..<height { for x in 0..<width { set(x, y, get(x, y) + Double(Int.random(in: -by...by, using: &random))) } } }
    mutating func blur() {
        let was = self
        for y in 0..<height { for x in 0..<width { set(x, y, (was.get(x - 1, y) + 2 * was.get(x, y) + was.get(x + 1, y) + was.get(x, y - 1) + was.get(x, y + 1)) / 6) } }
    }
    mutating func draw(_ r: Reading, x: Double, y: Double, side: Double, black: Double = 16, white: Double = 235) {
        let s = Code.squares(r)
        for py in Int(y - side)..<Int(y + 6 * side) {
            for px in Int(x - side)..<Int(x + 18 * side) {
                let c = Int(((Double(px) + 0.5 - x) / side).rounded(.down)), l = Int(((Double(py) + 0.5 - y) / side).rounded(.down))
                set(px, py, c >= 0 && c < 17 && l >= 0 && l < 5 && s[l][c] ? black : white)
            }
        }
    }
    /// A busy page round it: rows of runs as text has them, stripes, noise.
    mutating func busy() {
        for y in 0..<height { for x in 0..<width { set(x, y, (y / 9) % 3 == 0 ? Double((x * 7 + y / 9 * 131) / 5 % 2 * 200 + 20) : (x / 11 % 2 == 0 ? 30 : 220)) } }
    }
}
for (n, side) in [8.0, 9.5, 12, 16, 24, 33.3, 48, 60].enumerated() {
    for step in [1, 4] {
        var i = Image(Int(side * 19) + 160, Int(side * 7) + 120, step: step)
        i.busy()
        let r = any(), x = side + Double(17 + n * 5), y = side + Double(23 + n * 3)
        i.draw(r, x: x, y: y, side: side, black: n % 2 == 0 ? 16 : 45, white: n % 3 == 0 ? 235 : 190)
        i.blur(); i.noise(12)
        let found = i.plane { Code.find($0) }
        check(found?.reading == r, "found by itself at \(side) pixels a square, \(step) bytes a pixel: \(String(describing: found))")
        if let place = found?.place {
            check(abs(place.x - x) <= 3 && abs(place.y - y) <= 3 && abs(place.side - side) < 0.4, "and where: \(place) for \(x), \(y), \(side)")
            // The next picture is read where this one was.
            let next = any()
            i.draw(next, x: x, y: y, side: side); i.blur()
            check(i.plane { Code.read($0, at: place) } == next, "the next read at the same place")
        }
    }
}
do {
    var i = Image(700, 420)
    i.busy()
    check(i.plane { Code.find($0) } == nil, "a busy page with no code: none")
    i.noise(120)
    check(i.plane { Code.find($0) } == nil, "noise: none")
    // Rows that alternate as the code's first does, with nothing under them (a ruler, a progress bar); a code further down.
    var j = Image(700, 700, fill: 235)
    for y in 40..<60 { for x in 0..<700 { j.set(x, y, (x / 20) % 2 == 0 ? 16 : 235) } }
    check(j.plane { Code.find($0) } == nil, "a ruler is no code")
    let r = any()
    j.draw(r, x: 100, y: 300, side: 20)
    check(j.plane { Code.find($0) }?.reading == r, "the code after the ruler")
    // At the picture's own edges.
    var k = Image(17 * 20 + 40, 7 * 20, fill: 0)
    k.draw(r, x: 20, y: 20, side: 20)
    check(k.plane { Code.find($0) }?.reading == r, "a picture of nothing else")
    check(k.plane { Code.read($0, at: .init(x: 40, y: 20, side: 20)) } == nil, "a square to the side: not read")
    check(k.plane { Code.read($0, at: .init(x: 20, y: 40, side: 20)) } == nil, "a square down: not read")
    check(k.plane { Code.read($0, at: .init(x: 200, y: 20, side: 20)) } == nil && k.plane { Code.read($0, at: .init(x: 20, y: 100, side: 20)) } == nil
          && k.plane { Code.read($0, at: .init(x: -5, y: 20, side: 20)) } == nil, "past the edge: nothing, and no crash")
    // A few pixels cut off, though every square's middle is there: not read either.
    for (w, h, what) in [(17 * 20 + 16, 7 * 20, "right"), (17 * 20 + 40, 5 * 20 + 16, "bottom")] {
        var cut = Image(w, h, fill: 235)
        cut.draw(r, x: 20, y: 20, side: 20)
        check(cut.plane { Code.read($0, at: .init(x: 20, y: 20, side: 20)) } == nil, "cut off at the \(what): not read")
    }
    // The first row's runs not as long as each other, though every square's middle is right: no code's row.
    var uneven = k
    for y in 20..<40 { for x in 140..<146 { uneven.set(x, y, 235) } }
    check(uneven.plane { Code.read($0, at: .init(x: 20, y: 20, side: 20)) } == r && uneven.plane { Code.find($0) } == nil, "runs of 26 and 14 among 20s: not taken for a code")
    // Each square in turn neither black nor white: nothing is guessed.
    for c in 0..<17 { for l in 1..<5 {
        var m = k
        for y in 0..<20 { for x in 0..<20 { m.set(20 + c * 20 + x, 20 + l * 20 + y, 125) } }
        check(m.plane { Code.read($0, at: .init(x: 20, y: 20, side: 20)) } == nil, "a grey square at \(c), \(l): not read")
    } }
    var low = Image(17 * 20 + 40, 7 * 20)
    low.draw(r, x: 20, y: 20, side: 20, black: 110, white: 150)
    check(low.plane { Code.read($0, at: .init(x: 20, y: 20, side: 20)) } == nil, "hardly any difference: not read")
    var small = Image(40, 20); small.busy()
    check(small.plane { Code.find($0) } == nil, "too small a picture")
}

// MARK: The clocks

typealias Clock = LatencyMath.Clock
check(Clock().estimate(at: 10) == nil, "nothing known: no estimate")
do {
    var c = Clock()
    c.heard(stamp: 1000, at: 10)
    check(c.estimate(at: 10) == nil, "no round trip: no estimate")
    c.wentRound(0.004, at: 10.5)
    let e = c.estimate(at: 10)
    check(near(e?.offset, -990.002) && near(e?.error, 0.002 + 0.00025), "the quickest less half the round trip: \(String(describing: e))")
    check(near(e?.here(1000), 9.998) && near(e?.there(9.998), 1000), "there and back")
    c.heard(stamp: 1000.2, at: 10.9); c.wentRound(0.050, at: 10.9)
    check(c.estimate(at: 10) == e, "nor does a slow one in the same second")
    c.heard(stamp: 1001, at: 11.5); c.wentRound(0.050, at: 11.5)
    check(c.estimate(at: 11) == e, "a slow one changes nothing")
    c.heard(stamp: 1000.5, at: 10.499); c.wentRound(0.002, at: 12)
    check(near(c.estimate(at: 11)?.offset, -990.002) && near(c.estimate(at: 11)?.error, 0.00125), "a quicker one does")
    check(c.estimate(at: 30) == nil, "nothing within reach")
    c.heard(stamp: .nan, at: 10); c.wentRound(-1, at: 10); c.wentRound(.infinity, at: 10); c.heard(stamp: 1, at: .nan)
    check(near(c.estimate(at: 11)?.offset, -990.002), "nonsense counts for nothing")
    check(c.estimate(at: .nan) == nil, "no moment")
}
/// A link: at least `least` there and `leastBack` back, more by chance; the Mac's clock `ahead`, and running `fast`.
func clocks(least: Double, back: Double, more: Double, ahead: Double, fast: Double = 0, seconds: Int = 30, set: Double? = nil) -> (Clock, (Double) -> Double) {
    var c = Clock()
    func mac(_ t: Double) -> Double { t + ahead + fast * t + (set.map { t > 15 ? $0 : 0 } ?? 0) }
    for i in 0..<(seconds * 120) {
        let t = Double(i) / 120, late = -log(Double.random(in: 1e-9...1, using: &random)) * more
        c.heard(stamp: mac(t), at: t + least + late)
        if i % 30 == 0 { c.wentRound(least + back + late - log(Double.random(in: 1e-9...1, using: &random)) * more, at: t + least + back + late) }
    }
    return (c, mac)
}
for (least, back) in [(0.0005, 0.0005), (0.002, 0.004), (0.004, 0.001), (0.0001, 0.006)] {
    for fast in [0.0, 40e-6, -40e-6] {
        let (c, mac) = clocks(least: least, back: back, more: 0.002, ahead: 1.7e9, fast: fast)
        for t in stride(from: 1.0, through: 29, by: 0.5) {
            guard let e = c.estimate(at: t) else { check(false, "an estimate at \(t)"); continue }
            check(abs(e.here(mac(t)) - t) <= e.error + 0.0004, "the true distance within the error (\(least), \(back), \(fast)) at \(t): off by \((e.here(mac(t)) - t) * 1000) of \(e.error * 1000) ms")
        }
        check(!c.moved(from: 2, to: 28), "two clocks that drift by 40 millionths have not moved")
    }
}
check(clocks(least: 0.001, back: 0.001, more: 0.001, ahead: 5, set: 0.02).0.moved(from: 2, to: 28), "a clock set by 20 ms has")
check(clocks(least: 0.001, back: 0.001, more: 0.001, ahead: 5, set: -0.02).0.moved(from: 2, to: 28), "and back")
check(!Clock().moved(from: 1, to: 2), "nothing known: nothing moved")

// MARK: Many as one

typealias Spread = LatencyMath.Spread
check(Spread([]) == nil, "none: nil, never 0")
check(Spread([0.003, 0.001, 0.002]) == Spread(typical: 2, most: 3, worst: 3, count: 3), "the middle of three")
check(Spread([0.004, 0.001, 0.002, 0.003]) == Spread(typical: 2.5, most: 4, worst: 4, count: 4), "of four")
check(Spread((1...100).map { Double($0) / 1000 }.shuffled(using: &random)) == Spread(typical: 50.5, most: 95, worst: 100, count: 100), "95 in 100")
check(Spread([0.01234]) == Spread(typical: 12.3, most: 12.3, worst: 12.3, count: 1), "to a tenth")

// MARK: A run

typealias Stretch = LatencyMath.Stretch
typealias Picture = LatencyMath.Picture
do {
    // By hand: the same clock, no way to speak of.
    var c = Clock()
    for t in 0..<20 { c.heard(stamp: Double(t), at: Double(t)); c.wentRound(0, at: Double(t)) }
    var s = Stretch(title: "By hand", own: true)
    s.pictures = [Picture(drawn: 1, toRefresh: 0.004, stamp: 1.020, arrived: 1.021, decoded: 1.032, shown: 1.040)]
    s.frames = [(1.020, 1.021)]
    s.macAge = [8, 10]; s.unread = 2
    let r = LatencyMath.result(s, clock: c)
    check(r?.whole == Spread(typical: 40, most: 40, worst: 40, count: 1), "the whole: \(String(describing: r?.whole))")
    check(r?.toRefresh?.typical == 4 && r?.mac?.typical == 16 && r?.way?.typical == 1 && r?.decode?.typical == 11 && r?.toScreen?.typical == 8 && r?.afterArriving == 19 && r?.macAge == 9,
          "its parts: \(String(describing: r))")
    check(near(r?.error, 0.00025) && r?.seconds == [40] && r?.unread == 2, "the error, the second, what was not read")
    check(LatencyMath.macPart(s) == 20, "the Mac's part")
    var odd = s
    odd.pictures.append(Picture(drawn: 3, toRefresh: 0.5, stamp: 3.9, arrived: 4, decoded: 5, shown: 5.5))
    let o = LatencyMath.result(odd, clock: c)
    check(o?.whole == r?.whole && o?.toRefresh == r?.toRefresh && o?.mac == r?.mac && o?.decode == r?.decode && o?.toScreen == r?.toScreen, "one left out takes its parts with it: \(String(describing: o))")
    check(r.map(LatencyMath.lines) == ["By hand: 40.0 ms from drawn to shown (95 in 100 under 40.0, worst 40.0; 1 pictures, 2 not read)",
                                       "   to the Mac's refresh 4.0 · captured and encoded 16.0 (9.0 from macOS handing it over, before that refresh) · on its way 1.0 (worst 1.0) · decoded 11.0 · to the screen 8.0"], "its words: \(r.map(LatencyMath.lines) ?? [])")
    // The same by iOS's layer, which says nothing of the frame.
    var i = Stretch(title: "iOS")
    i.pictures = [Picture(drawn: 1, toRefresh: 0.004, shown: 1.040), Picture(drawn: 2.5, toRefresh: nil, shown: 2.542)]
    i.frames = [(1.020, 1.021), (2.520, 2.521)]; i.iosSays = 19.5
    let q = LatencyMath.result(i, clock: c, macPart: 20)
    check(q?.whole.typical == 41 && q?.afterArriving == 20 && q?.decode == nil && q?.toScreen == nil && q?.mac == nil && q?.way?.typical == 1, "what is left of the whole: \(String(describing: q))")
    check(q?.seconds == [40, 42], "second by second: \(String(describing: q?.seconds))")
    check(q.map(LatencyMath.lines)?[1] == "   to the Mac's refresh 4.0 · on its way 1.0 (worst 1.0) · arriving to shown 20.0 (iOS counts 19.5)", "its words: \(q.map(LatencyMath.lines) ?? [])")
    check(LatencyMath.result(i, clock: c)?.afterArriving == nil, "without the Mac's part: not known")
    // Shown before it was drawn, or seconds later: a mistake, not a figure.
    i.pictures += [Picture(drawn: 3, shown: 2.99), Picture(drawn: 3, shown: 5.5), Picture(drawn: 100, shown: 100.04)]
    check(LatencyMath.result(i, clock: c)?.whole.count == 2, "what the clocks cannot believe is left out")
    check(LatencyMath.result(i, clock: Clock()) == nil && LatencyMath.result(Stretch(title: "none"), clock: c) == nil, "no clocks, no pictures: no result")
    check(LatencyMath.clockLine(0.00061, moved: false).contains("±0.6 ms") && LatencyMath.clockLine(0.0006, moved: true).contains("measure again"), "the clocks' line")
}
do {
    // At random, every part known: each back within the clocks' error.
    for (least, back) in [(0.0006, 0.0004), (0.003, 0.004)] {
        let (c, mac) = clocks(least: least, back: back, more: 0.001, ahead: -4321, fast: 10e-6)
        var s = Stretch(title: "random", own: true), i = Stretch(title: "random")
        for n in 240..<3000 {
            let t = Double(n) / 120, wait = Double.random(in: 0.001...0.008, using: &random), encoded = t + wait + Double.random(in: 0.015...0.017, using: &random)
            let here = encoded + least + Double.random(in: 0...0.001, using: &random), decoded = here + 0.0114, shown = decoded + Double.random(in: 0...0.008, using: &random)
            s.frames.append((mac(encoded), here))
            s.pictures.append(Picture(drawn: mac(t), toRefresh: wait, stamp: mac(encoded), arrived: here, decoded: decoded, shown: shown))
            i.pictures.append(Picture(drawn: mac(t), toRefresh: wait, shown: shown))
        }
        i.frames = s.frames
        guard let r = LatencyMath.result(s, clock: c), let q = LatencyMath.result(i, clock: c, macPart: LatencyMath.macPart(s)) else { check(false, "results"); continue }
        let true_ = 4.5 + 16 + (least + 0.0005) * 1000 + 11.4 + 4, off = r.error * 1000 + 0.4
        check(abs(r.whole.typical - true_) < off, "the whole \(r.whole.typical) for \(true_)")
        check(abs(r.toRefresh!.typical - 4.5) < 0.3 && abs(r.mac!.typical - 16) < 0.2 && abs(r.decode!.typical - 11.4) < 0.11 && abs(r.toScreen!.typical - 4) < 0.3, "the parts one clock knows, whatever the link: \(r)")
        check(abs(r.way!.typical - (least + 0.0005) * 1000) < off, "the way \(r.way!.typical)")
        check(abs(q.afterArriving! - 15.4) < 0.6, "iOS's layer, what is left: \(q.afterArriving!)")
        check(r.whole == q.whole && r.whole.count == 2760, "the same whole by either")
        check(r.seconds.count == 23 && r.seconds.allSatisfy { abs($0 - r.whole.typical) < 1.5 }, "a figure a second: \(r.seconds)")
    }
}

// MARK: Taps

do {
    typealias Touch = LatencyMath.Touch
    typealias Answer = LatencyMath.Answer
    var c = Clock()
    for t in 0..<40 { c.heard(stamp: Double(t) + 500, at: Double(t) + 0.0005); c.wentRound(0.001, at: Double(t)) }
    let touches = [Touch(down: 1, up: 1.08), Touch(down: 2, up: 2.09), Touch(down: 3, up: 3.07), Touch(down: 4, up: 4.05)]
    // The second was never answered; the fourth's answer not yet here.
    let answers = [Answer(clicked: 501.100, drawn: 501.104, shown: 1.145), Answer(clicked: 503.090, drawn: 503.098, shown: 3.137)]
    let pairs = LatencyMath.pair(touches, answers.reversed(), clock: c)
    check(pairs.map(\.touch) == [touches[0], touches[2]] && pairs.map(\.answer) == answers, "each answer its own finger: \(pairs)")
    let t = LatencyMath.taps(pairs, clock: c)
    check(t?.fromUp == Spread(typical: 66, most: 67, worst: 67, count: 2) && t?.fromDown.typical == 141, "from the finger: \(String(describing: t))")
    check(t?.toClick.typical == 20 && t?.toDrawn.typical == 6 && t?.toShown.typical == 40, "its parts: \(String(describing: t))")
    check(t.map(LatencyMath.lines) == ["A tap: 66.0 ms from the finger lifting to the Mac's answer here (worst 67.0; 2 taps), 141.0 from it going down",
                                       "   to the click on the Mac 20.0 · to the answer drawn 6.0 · to shown 40.0"], "its words: \(t.map(LatencyMath.lines) ?? [])")
    check(LatencyMath.pair(touches, [Answer(clicked: 510, drawn: 510.01, shown: 10.05)], clock: c).isEmpty, "a click long after any finger: not its answer")
    check(LatencyMath.pair(touches, [Answer(clicked: 500.9, drawn: 500.91, shown: 0.95)], clock: c).isEmpty, "a click before any finger")
    // A second finger down and up between the click and its answer's showing: the first one's answer still.
    check(LatencyMath.pair([touches[0], Touch(down: 1.11, up: 1.13)], [answers[0]], clock: c).map(\.touch) == [touches[0]], "a finger that lifted after the click: not its answer")
    check(LatencyMath.pair([touches[0]], [answers[0], Answer(clicked: 501.2, drawn: 501.21, shown: 1.25)], clock: c).count == 1, "a finger answers once")
    check(LatencyMath.taps([], clock: c) == nil, "no taps: nothing")
}

print(failed == 0 ? "latency: all \(passed) passed" : "latency: \(failed) FAILED, \(passed) passed")
exit(failed == 0 ? 0 : 1)
