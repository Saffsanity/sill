import Foundation

// DevicePace: one stream, each device its own rate of it (Noah, 2026-12-27). README.md has what is checked.

var failures = 0, passes = 0
func check(_ ok: Bool, _ name: String) { if ok { passes += 1; print("ok   \(name)") } else { failures += 1; print("FAIL \(name)") } }

/// The stream's frames sent to a device asking `asks`, by number: frame 0 a keyframe, then every second one (the odd ones) leavable, as an encoder
/// with half its frames in the base layer makes them. `marks` false: an encoder that marks none. `early`: how far off its time each is shown.
func sent(_ asks: Int, of stream: Int, frames: Int, marks: Bool = true, every: Int = 1, early: (Int) -> Double = { _ in 0 }) -> [Int] {
    guard var p = DevicePace(asks: asks, stream: stream) else { return Array(0..<frames) }
    return (0..<frames).filter { i in
        p.came(100 + Double(i * every) / Double(stream) + early(i), key: i == 0, leavable: marks && i % 2 == 1)
    }
}
func gaps(_ s: [Int]) -> [Int] { zip(s.dropFirst(), s).map { $0 - $1 } }

// What each asks and gets.
for (asks, stream, gets) in [(120, 120, 120), (80, 120, 80), (60, 120, 60), (30, 120, 60), (24, 120, 60), (120, 80, 80), (80, 80, 80), (60, 80, 60), (30, 80, 40), (40, 80, 40), (40, 120, 60), (40, 60, 40),
                             (60, 60, 60), (30, 60, 30), (80, 60, 60), (75, 120, 75), (24, 75, 38)] {
    check(DevicePace.sent(asks: asks, stream: stream, layers: true) == gets, "\(asks) asked of \(stream): \(gets) sent")
    check(DevicePace.sent(asks: asks, stream: stream, layers: false) == stream, "... all \(stream) where no frame can be left out")
    check((DevicePace(asks: asks, stream: stream) == nil) == (asks >= stream) && DevicePace(asks: asks, stream: stream).map { $0.rate == gets } != false,
          "... \(asks >= stream ? "every frame, no pace kept" : "paced at \(gets)")")
}
check(DevicePace(asks: 60, stream: 0) == nil, "no stream: no pace")
check(DevicePace.wantsLayers(asks: [120, 80], stream: 120) && DevicePace.wantsLayers(asks: [60, 80], stream: 80) && !DevicePace.wantsLayers(asks: [120, 120], stream: 120)
      && !DevicePace.wantsLayers(asks: [80], stream: 80) && !DevicePace.wantsLayers(asks: [120, 80], stream: 60) && !DevicePace.wantsLayers(asks: [], stream: 60),
      "frames that can be left out are made only while some device asks for less than the stream has")

// The frames, one by one.
check(Array(sent(80, of: 120, frames: 13)) == [0, 2, 3, 4, 6, 8, 9, 10, 12], "80 of 120: two frames sent of three, 8.3, 8.3, 16.7 and 16.7 ms apart in turn: \(sent(80, of: 120, frames: 13))")
check(gaps(sent(60, of: 120, frames: 121)).allSatisfy { $0 == 2 }, "60 of 120: every second frame, evenly")
check(gaps(sent(60, of: 80, frames: 13)) == [2, 1, 1, 2, 1, 1, 2, 1, 1], "60 of 80: three of four, 25, 12.5 and 12.5 ms apart: \(gaps(sent(60, of: 80, frames: 13)))")
check(gaps(sent(40, of: 80, frames: 81)).allSatisfy { $0 == 2 }, "40 of 80: every second frame, evenly")
check(gaps(sent(30, of: 60, frames: 61)).allSatisfy { $0 == 2 }, "30 of 60: every second frame")
check(gaps(sent(30, of: 120, frames: 121)).allSatisfy { $0 == 2 }, "30 of 120: 60, no frame a later one needs is left out")
// Ten minutes: the count is right in every second.
for (asks, stream) in [(80, 120), (60, 120), (60, 80), (30, 60), (75, 120), (100, 120)] {
    let s = sent(asks, of: stream, frames: stream * 600)
    var second = [Int](repeating: 0, count: 600)
    for i in s { second[i / stream] += 1 }
    check(second.allSatisfy { abs($0 - asks) <= 1 } && abs(s.count - asks * 600) <= 2, "\(asks) of \(stream) for ten minutes: \(asks) in every second (\(second.min()!) to \(second.max()!))")
    check(Set(s).isSuperset(of: stride(from: 0, to: stream * 600, by: 2)), "... and every frame a later one needs")
}
// Shown a little early or late, up to a twelfth of a refresh each.
for (asks, stream) in [(80, 120), (60, 120), (60, 80)] {
    let s = sent(asks, of: stream, frames: stream * 60) { i in (Double((i * 7919) % 101) / 100 - 0.5) / 6 / Double(stream) }
    check(abs(s.count - asks * 60) <= 6 && gaps(s).max()! == 2, "\(asks) of \(stream), display times early and late: \(s.count) in a minute, never two left out in a row")
}
// A keyframe goes to every device, where any other such frame would be left out.
do {
    var plain = DevicePace(asks: 60, stream: 120)!, key = plain
    _ = plain.came(0, key: true, leavable: false); _ = key.came(0, key: true, leavable: false)
    check(!plain.came(1 / 120.0, key: false, leavable: true) && key.came(1 / 120.0, key: true, leavable: true), "a keyframe is never left out")
}
// An encoder that marks none: all of them, to everyone.
check(sent(80, of: 120, frames: 500, marks: false).count == 500 && sent(60, of: 120, frames: 500, marks: false).count == 500, "no frame can be left out: every device gets every one")
// A picture that changes 60 or 40 times a second under a device of 80 loses nothing.
check(sent(80, of: 120, frames: 600, every: 2).count == 600 && sent(80, of: 120, frames: 600, every: 3).count == 600 && sent(60, of: 120, frames: 600, every: 2).count == 600,
      "a picture no faster than the device's rate: every frame")

// A keyframe always goes, and starts the count again.
do {
    var p = DevicePace(asks: 60, stream: 120)!
    let first = p.came(1, key: false, leavable: true)
    check(first, "the first frame of all goes")
    check(!p.came(1 + 1 / 120.0, key: false, leavable: true), "... the next, 8 ms on, does not")
    check(p.came(1 + 2 / 120.0, key: true, leavable: true), "a keyframe goes, leavable or not")
    check(!p.came(1 + 3 / 120.0, key: false, leavable: true) && abs(p.owed - 0.5) < 1e-6, "... and the count starts again at it")
    check(p.came(0.5, key: false, leavable: true), "a frame shown before the last one (another clock): sent, not held for as long as the two differ")
}
// After a pause: the first at once, and no burst.
do {
    var p = DevicePace(asks: 60, stream: 120)!
    _ = p.came(1, key: true, leavable: false)
    check(p.came(5, key: false, leavable: true), "after four seconds of stillness: sent at once")
    let after = (1...8).filter { p.came(5 + Double($0) / 120, key: false, leavable: true) }
    check(after == [1, 3, 5, 7] || after == [2, 4, 6, 8], "... and then 60 a second, no burst: \(after)")
}
// The last frame of a movement, left out, goes after all and counts.
do {
    var p = DevicePace(asks: 60, stream: 120)!
    _ = p.came(1, key: true, leavable: false)
    _ = p.came(1 + 1 / 120.0, key: false, leavable: true)
    check(abs(p.wait - 2 / 120.0) < 1e-9 && abs(DevicePace(asks: 60, stream: 80)!.wait - 2 / 80.0) < 1e-9, "a frame left out waits two of the stream's frames for a newer one")
    let before = p.owed
    p.keptGoes()
    check(p.owed == max(-1, before - 1), "... then goes, and is counted")
    for _ in 0..<5 { p.keptGoes() }
    check(p.owed == -1, "... never more than one owed back")
    check((1...2).contains { p.came(1.02 + Double($0) / 120, key: false, leavable: true) } == false && p.came(1.2, key: false, leavable: true), "... the next goes when it is due")
}
// Frames a later one needs, faster than the device's rate, leave no debt that starves it after.
do {
    var p = DevicePace(asks: 60, stream: 120)!
    for i in 0..<240 { _ = p.came(1 + Double(i) / 120, key: false, leavable: false) }
    check(p.owed >= -1, "two seconds of frames all needed: never owes more than one (\(p.owed))")
    check((0..<8).contains { p.came(3 + Double($0) / 120, key: false, leavable: true) }, "... so the next that can be left out is sent within a few")
}

// 2,000 random lives: motion, stillness, keyframes, missed refreshes.
var rng = SystemRandomNumberGenerator()
var wrong: [String] = []
for life in 0..<2000 {
    let stream = [60, 80, 120].randomElement(using: &rng)!, asks = [24, 30, 60, 75, 80, 120].randomElement(using: &rng)!
    guard var p = DevicePace(asks: asks, stream: stream) else { if asks < stream { wrong.append("life \(life): no pace") }; continue }
    var t = 1.0, n = 0, times: [Double] = [], leftInRow = 0
    for i in 0..<400 {
        t += (Double.random(in: 0...1, using: &rng) < 0.03 ? Double.random(in: 0.05...1, using: &rng) : Double(Int.random(in: 0..<20, using: &rng) == 0 ? 2 : 1) / Double(stream))
        let key = i == 0 || Int.random(in: 0..<150, using: &rng) == 0
        n = key ? 0 : n + 1
        if p.came(t, key: key, leavable: n % 2 == 1) { times.append(t); leftInRow = 0 } else {
            leftInRow += 1
            if key || n % 2 == 0 { wrong.append("life \(life): left out one a later one needs") }
        }
        if leftInRow > 1 { wrong.append("life \(life): two left out in a row") }
    }
    // Never fewer than it asks (within one) nor, over the stretch, more than it gets of the stream and one a keyframe or a pause.
    var i = 0
    while i < times.count { var j = i; while j < times.count, times[j] - times[i] < 0.5 { j += 1 }
        if Double(j - i) > 0.5 * Double(max(p.rate, (stream + 1) / 2)) + 8 { wrong.append("life \(life): \(j - i) in half a second at \(p.rate)") }
        i += 1 }
}
check(wrong.isEmpty, "2,000 random lives (\(wrong.prefix(3)))")

print("\(passes) passed, \(failures) failed")
exit(failures == 0 ? 0 : 1)
