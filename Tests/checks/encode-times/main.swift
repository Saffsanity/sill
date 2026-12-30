// How long a frame takes on the Mac, in its parts (EncodeTimes), and when it was handed over (CappedFrames). Run by run.sh.
import CoreMedia
import CoreVideo
import Foundation

var failures = 0
func check(_ ok: Bool, _ what: String) {
    print((ok ? "ok   " : "FAIL ") + what)
    if !ok { failures += 1 }
}
func near(_ a: Double?, _ b: Double, _ by: Double = 1e-9) -> Bool { a.map { abs($0 - b) < by } ?? false }

// One frame as Noah's log has them at 2804×1700 and 120: handed over 4.1 ms before its refresh, 7.7 ms in the encoder.
let one = EncodeTimes.parts(handed: 100, refresh: 100.0041, turn: 0.0077, back: 100.0078)
check(near(one.wait, 0.0001) && near(one.whole, 0.0078) && near(one.age, 0.0037), "handed over 4.1 ms before its refresh: \(one)")
// Until 2026-12-30 "captured to encoded" was counted from the refresh and never below 0.
func old(_ refresh: Double, _ back: Double) -> Double { max(0, back - refresh) }
check(old(100.0041, 100.0078) < 0.0077 && one.whole >= 0.0077, "the old rule's was shorter than the time in the encoder, this one holds it")
let soon = EncodeTimes.parts(handed: 100, refresh: 100.0083, turn: 0.003, back: 100.0031)
check(near(soon.age, -0.0052) && near(soon.whole, 0.0031), "gone before its refresh: below 0, not 0: \(soon)")
let late = EncodeTimes.parts(handed: 100.012, refresh: 100, turn: 0.007, back: 100.034)
check(near(late.wait, 0.015) && near(late.whole, 0.022) && near(late.age, 0.034), "handed over late, and it waited for the frame before it: \(late)")
var held = true
for lead in stride(from: -0.02, through: 0.02, by: 0.005) {
    for wait in [0, 0.002, 0.02] {
        for turn in [0.003, 0.03] {
            let p = EncodeTimes.parts(handed: 50, refresh: 50 + lead, turn: turn, back: 50 + wait + turn)
            if !near(p.wait, wait) || !near(p.whole, wait + turn) || !near(p.age, wait + turn - lead) || p.whole < turn - 1e-9 { held = false }
        }
    }
}
check(held, "the wait and the turn are the whole, whenever the refresh is, and the whole is never shorter than the turn")

// A second of them.
var t = EncodeTimes()
check(t.take() == nil, "none")
t.add(turn: 0.008, one)
t.add(turn: 0.004, soon)
t.add(turn: 0.03, nil)
let s = t.take()
check(near(s?.averageMs, 14) && near(s?.longestMs, 30), "the encoder's average and longest, one encoded once more with them")
check(near(s?.ageMs, 5.45, 1e-6) && near(s?.oldestMs, 7.8, 1e-6), "captured to encoded, without it: \(String(describing: s))")
check(t.take() == nil, "counting starts again")
t.add(turn: 0.03, nil)
let again = t.take()
check(again != nil && again?.ageMs == nil && again?.oldestMs == nil, "a keyframe of a still picture alone: no captured to encoded")

// The counters.
let low = [-0.0041, -0.0052, -0.003].reduce(nil) { Stats.adding($1, to: $0) } as (count: Int, sum: Double, longest: Double)?
check(low?.count == 3 && near(low?.sum, -0.0123) && near(low?.longest, -0.003), "times below 0: the longest is the nearest to 0, never 0: \(String(describing: low))")
let mixed = Stats.adding(0.002, to: Stats.adding(-0.004, to: nil))
check(near(mixed.longest, 0.002) && near(mixed.sum, -0.002), "and one above")

// The real CappedFrames: 60 a second of Sill's 120 Hz display. The first frame is taken as it comes; the next refresh's is held
// for its slot, 12.5 ms, and goes on with when it came, not when it went.
var pb: CVPixelBuffer?
CVPixelBufferCreate(nil, 16, 16, kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, nil, &pb)
func uptime() -> Double { Double(DispatchTime.now().uptimeNanoseconds) / 1e9 }
let queue = DispatchQueue(label: "capture")
var went: [(handed: Double, at: Double, pts: Double)] = []
let frames = CappedFrames(rate: 60, displayHz: 120, sills: true, queue: queue) { went.append(($2, uptime(), $1.seconds)) }
var came: [(before: Double, after: Double)] = []
for i in 0..<2 {
    queue.sync {
        let before = uptime()
        frames.came(pb!, CMTime(seconds: 1000 + Double(i) / 120, preferredTimescale: 1_000_000_000))
        came.append((before, uptime()))
    }
}
Thread.sleep(forTimeInterval: 0.3)
queue.sync { frames.end() }
check(went.count == 2, "both went on: \(went.count)")
if went.count == 2 {
    check(zip(went, came).allSatisfy { $0.handed >= $1.before && $0.handed <= $1.after }, "each with when it was handed over")
    check(went[1].at - went[1].handed > 0.011, "the held one's wait is in it: \(((went[1].at - went[1].handed) * 1000).rounded()) ms")
    check(went[1].pts > went[0].pts, "and its own refresh")
}

print(failures == 0 ? "encode-times: all passed" : "encode-times: \(failures) FAILED")
exit(failures == 0 ? 0 : 1)
