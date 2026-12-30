import Foundation
// KeyframeRhythm (Sources/SillHost/KeyframeRhythm.swift): when the encoder makes a keyframe nobody asked for, and that no device is left
// without a picture by it. The rule at its edges, then whole streams in virtual time: an encoder with its own interval, devices that can
// ask, cannot ask, record, or wait, the server's look once a second, and asks that the encoder loses.
typealias R = KeyframeRhythm
var passed = 0, failures = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    if ok { passed += 1; print("ok   \(what())") } else { failures += 1; print("FAIL (line \(line)): \(what())") }
}

// MARK: Who leans on the encoder's own keyframes

check(R.interval(fps: 60) == 1800 && R.interval(fps: 120) == 3600 && R.interval(fps: 24) == 720, "the encoder's own: 30 s of frames")
check(!R.leans(asks: true, recording: false, waitsSince: nil, now: 100), "a device that can ask, records nothing and waits for nothing leans on none")
check(R.leans(asks: false, recording: false, waitsSince: nil, now: 100), "one that cannot ask leans on them")
check(R.leans(asks: true, recording: true, waitsSince: nil, now: 100), "one that records the stream leans on them")
check(!R.leans(asks: true, recording: false, waitsSince: 96.501, now: 100), "one that has waited under 3.5 s for a keyframe does not yet")
check(R.leans(asks: true, recording: false, waitsSince: 96.5, now: 100), "one that has waited 3.5 s does, so the fourth look of the server finds it")

// MARK: The frames as they go in

/// The frames of `n` forced to be keyframes, the first one a session's own.
func forced(_ n: Int, fps: Int, leaned: (Int) -> Bool, asked: (Int) -> Bool = { _ in false }, came: (Int) -> Bool = { $0 == 0 }) -> [Int] {
    var r = KeyframeRhythm(), out: [Int] = []
    for i in 0..<n {
        if r.handed(asked: asked(i), leaned: leaned(i), fps: fps) { out.append(i) }
        if came(i) { r.came() }
    }
    return out
}
for fps in [24, 60, 90, 120] {
    check(forced(fps * 13, fps: fps, leaned: { _ in true }) == [fps * 4, fps * 8, fps * 12],
          "leaned on, at \(fps) a second: every \(fps * 4)th frame, as VideoToolbox made them for every stream before")
    check(forced(fps * 60, fps: fps, leaned: { _ in false }).isEmpty, "not leaned on, at \(fps) a second: none forced in a minute")
}
check(forced(600, fps: 60, leaned: { _ in true }, asked: { $0 == 100 }) == [100, 340, 580], "one asked for starts the count again")
check(forced(600, fps: 60, leaned: { _ in true }, came: { $0 == 0 || $0 == 150 }) == [390], "so does one nobody forced")
check(forced(1200, fps: 60, leaned: { $0 >= 1000 }) == [1000], "a device that begins to lean gets one at the next frame when the last is over 4 s of frames old")
check(forced(1200, fps: 60, leaned: { $0 >= 100 }) == [240, 480, 720, 960], "and at 4 s of frames when it is not")

// MARK: Whole streams

struct Device {
    var asks = true, recording = false
    var needs = false            // it waits for a keyframe (the server's needsKeyframe)
    var waitsSince: Double?      // as the server's sweep has it
    var began: Double?           // when it truly began to wait
    var longest = 0.0            // its longest wait
}
/// A stream in virtual time. `lose`: how many frames handed over as keyframes the encoder loses from then on (a frame over its data
/// rate limit, with its three retries), as [time: count]. `gop`: the encoder's own interval in frames; nil: KeyframeRhythm's.
final class Stream {
    var devices: [Device], fps: Int, own: Int, rule: Bool
    var r = KeyframeRhythm(), leaned = false, asked = true, loses = 0
    var sinceOwn = 0, keys: [Double] = [], t = 0.0, i = 0, moving = true
    init(_ devices: [Device], fps: Int, gop: Int? = nil) {
        self.devices = devices; self.fps = fps; own = gop ?? KeyframeRhythm.interval(fps: fps); rule = gop == nil
    }
    func look() { leaned = rule && devices.contains { R.leans(asks: $0.asks, recording: $0.recording, waitsSince: $0.waitsSince, now: t) } }
    func lost(_ d: Int, asks: Bool) {
        devices[d].needs = true
        if devices[d].began == nil { devices[d].began = t }
        if asks { asked = true }
    }
    func step() {
        if moving {
            let mustBe = r.handed(asked: asked, leaned: leaned, fps: fps)
            asked = false
            sinceOwn += 1
            let key = mustBe || sinceOwn >= own || keys.isEmpty && loses == 0
            if key {
                if loses > 0 { loses -= 1 } else {
                    r.came(); sinceOwn = 0; keys.append(t)
                    for d in devices.indices {
                        if let b = devices[d].began { devices[d].longest = max(devices[d].longest, t - b) }
                        devices[d].needs = false; devices[d].began = nil; devices[d].waitsSince = nil
                    }
                }
            }
        }
        if i % fps == fps - 1 {      // the server's sweep, once a second
            for d in devices.indices { devices[d].waitsSince = devices[d].needs ? devices[d].waitsSince ?? t : nil }
            look()
        }
        i += 1; t = Double(i) / Double(fps)
    }
    func run(_ seconds: Double) -> Stream { let end = i + Int(seconds * Double(fps)); while i < end { step() }; return self }
    /// The longest time between two keyframes from `a` to `b`.
    func gap(_ a: Double, _ b: Double) -> Double {
        let k = [a] + keys.filter { $0 > a && $0 < b } + [b]
        return zip(k, k.dropFirst()).map { $1 - $0 }.max() ?? 0
    }
}

for fps in [60, 120] {
    let before = Stream([Device()], fps: fps, gop: fps * 4).run(600), now = Stream([Device()], fps: fps).run(600)
    check(before.keys.count == 150 && now.keys.count == 20, "ten minutes of motion at \(fps): \(now.keys.count) keyframes, \(before.keys.count) before")
    let old = Stream([Device(), Device(asks: false)], fps: fps).run(600)
    check(abs(old.keys.count - 150) <= 1 && old.gap(8, 592) < 4.1, "with a device that cannot ask connected: \(old.keys.count), the longest gap \(old.gap(8, 592)) s, as before")
}
do {
    // A device records from 100 s to 160 s.
    let s = Stream([Device(), Device()], fps: 120).run(100)
    s.devices[1].recording = true; s.look()
    _ = s.run(60)
    s.devices[1].recording = false; s.look()
    _ = s.run(200)
    check(s.gap(100.1, 160) <= 4.1, "while one records, the video has a keyframe every 4 s: the longest gap \(s.gap(100.1, 160)) s")
    check(s.gap(165, 355) > 29, "after it, 30 s again")
}
do {
    // A device joins a stream that runs: the keyframe asked for it is lost, and its three retries. It has no picture and nothing asks again.
    let s = Stream([Device(), Device()], fps: 120).run(10.3); s.lost(1, asks: true); s.loses = 4
    for _ in 0..<4 { s.asked = true; s.step() }
    _ = s.run(60)
    check(s.devices[1].longest > 3.9 && s.devices[1].longest <= 5.1,
          "a first keyframe lost with its retries: the picture comes after \((s.devices[1].longest * 100).rounded() / 100) s")
}
do {
    // 2,000 lives: loss, joining, asks lost with their retries, stillness, recordings, other devices beside.
    struct Seeded: RandomNumberGenerator {
        var s: UInt64
        mutating func next() -> UInt64 { s &+= 0x9e3779b97f4a7c15; var z = s; z = (z ^ (z >> 30)) &* 0xbf58476d1ce4e5b9; z = (z ^ (z >> 27)) &* 0x94d049bb133111eb; return z ^ (z >> 31) }
    }
    var g = Seeded(s: 20261230)
    var worst = 0.0, stuck = 0, lostAsks = 0
    for _ in 0..<2000 {
        let fps = [30, 60, 90, 120].randomElement(using: &g)!
        let s = Stream((0..<Int.random(in: 1...3, using: &g)).map { _ in Device(asks: Int.random(in: 0..<5, using: &g) > 0) }, fps: fps)
        for _ in 0..<12 {
            _ = s.run(Double.random(in: 0...9, using: &g))
            let d = Int.random(in: 0..<s.devices.count, using: &g)
            switch Int.random(in: 0..<4, using: &g) {
            case 0: s.lost(d, asks: true)
            case 1:                                             // the ask is lost, or the device's queue was full as it came
                s.lost(d, asks: false); s.r.came(); lostAsks += 1
            case 2: s.devices[d].recording.toggle()
            default: s.lost(d, asks: false)                    // nobody asked
            }
            // It waits from here on while the picture moves: at most until the encoder makes one for it.
            _ = s.run(6.2)
            for d in s.devices { worst = max(worst, d.longest); if d.needs { stuck += 1 } }
        }
    }
    check(stuck == 0 && worst <= 5.1, "2,000 random streams, \(lostAsks) asks lost: no device waits longer than \((worst * 100).rounded() / 100) s of motion for a picture")
}
print("\nkeyframe-rhythm: \(passed) passed, \(failures) failed")
exit(failures == 0 ? 0 : 1)
