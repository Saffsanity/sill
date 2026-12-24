// EvenCap (Sources/SillHost/EvenCap.swift): which of a display's frames a slower stream takes. Compiled with StreamRate.swift
// (run.sh):
//   swiftc -O Sources/SillHost/EvenCap.swift Sources/SillHost/StreamRate.swift Tests/checks/even-cap/main.swift
import Foundation

var failures = 0, checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String) {
    checks += 1
    if ok { print("ok   \(what())") } else { failures += 1; print("FAIL \(what())") }
}
struct Mix: RandomNumberGenerator {           // seeded, so a failure is the same at each run
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

/// A frame the capture gives: the refresh it was shown at, that time as the capture stamps it, and when it arrives.
struct Shown { let refresh: Int; let pts: Double; let arrives: Double }
/// A frame sent to the encoder: the refresh it shows, when, and whether it had been held for its slot. `gap`: the cap's own.
struct Sent { let refresh: Int; let at: Double; let held: Bool; let gap: Double? }

/// What CappedFrames does with `frames` (in the order they arrive): the newest held one, its timer, `end` when the capture
/// stops being watched.
func run(_ cap: inout EvenCap, _ frames: [Shown]) -> [Sent] {
    var sent: [Sent] = []
    var held: (frame: Shown, due: Double)?
    for f in frames {
        if let h = held, h.due <= f.arrives {
            sent.append(Sent(refresh: h.frame.refresh, at: h.due, held: true, gap: cap.heldGoes()))
            held = nil
        }
        switch cap.came(f.pts) {
        case .take(let gap): held = nil; sent.append(Sent(refresh: f.refresh, at: f.arrives, held: false, gap: gap))
        case .hold(let wait): held = (f, f.arrives + wait)
        }
    }
    if let h = held { sent.append(Sent(refresh: h.frame.refresh, at: h.due, held: true, gap: cap.heldGoes())) }
    return sent
}

let start = 81_234.567                  // the host's clock, a day after it started
/// The refreshes `which` of a display at `hz`: each stamped up to `jitter` early or late and arriving `latency` after it, up
/// to `late` more.
func display(_ which: some Sequence<Int>, hz: Double, jitter: Double = 0, latency: Double = 0.004, late: Double = 0, rng: inout Mix) -> [Shown] {
    var arrived = 0.0
    return which.map { k in
        let t = start + Double(k) / hz
        let pts = t + (jitter > 0 ? Double.random(in: -jitter...jitter, using: &rng) : 0)
        arrived = max(arrived, t + latency + (late > 0 ? Double.random(in: 0...late, using: &rng) : 0))     // in order
        return Shown(refresh: k, pts: pts, arrives: arrived)
    }
}
var rng = Mix(state: 20261222)
func refreshes(_ s: [Sent]) -> [Int] { s.map(\.refresh) }
func steps(_ s: [Sent]) -> Set<Int> { Set(zip(s, s.dropFirst()).map { $1.refresh - $0.refresh }) }
func ms(_ s: Double) -> String { String(format: "%.2f ms", s * 1000) }

// MARK: Steady motion: a change on every refresh

for (rate, hz, every) in [(120, 120.0, 1), (60, 120.0, 2), (30, 120.0, 4), (24, 120.0, 5), (60, 60.0, 1), (30, 60.0, 2), (90, 90.0, 1),
                          (60, 119.88, 2), (30, 119.88, 4), (30, 59.94, 2), (60, 59.94, 1)] {
    var cap = EvenCap(rate: rate, displayHz: hz, sills: true)
    // Ten minutes, the times up to a tenth of a refresh early or late, deliveries up to a quarter of one late.
    let n = Int(hz * 600)
    let sent = run(&cap, display(0...(n / every * every), hz: hz, jitter: 0.1 / hz, late: 0.25 / hz, rng: &rng))
    let gaps = sent.compactMap(\.gap), want = Double(every) / hz
    // Every second of it: as many frames as the rate, by the refresh each shows.
    var seconds = [Int](repeating: 0, count: 600)
    for s in sent { let at = Int(Double(s.refresh) / hz + 1e-9); if at < 600 { seconds[at] += 1 } }
    let round = Int((hz / Double(every)).rounded())
    check(cap.every == every && steps(sent) == [every] && !sent.contains(where: \.held) && sent.count == n / every + 1
          && seconds.allSatisfy { abs($0 - round) <= (hz == hz.rounded() ? 0 : 1) }
          && gaps.allSatisfy { abs($0 - want) <= 0.2001 / hz },
          "\(rate) on \(hz) Hz: exactly every \(every == 1 ? "" : "\(every) ")refresh, \(seconds.min()!) to \(seconds.max()!) in each second of ten minutes, \(ms(gaps.min()!)) to \(ms(gaps.max()!)) apart")
}
do {
    // Times on the grid, as a display's are: the gap is the slot to the microsecond, its longest as its average.
    var cap = EvenCap(rate: 60, displayHz: 120, sills: true)
    let gaps = run(&cap, display(0...14_400, hz: 120, rng: &rng)).compactMap(\.gap)
    check(gaps.allSatisfy { abs($0 - 1.0 / 60) < 1e-6 }, "60 on 120, unshaken: 16.667 ms apart, each one (\(ms(gaps.max()! - gaps.min()!)) between the longest and the shortest)")
    // A display that runs a little off its name (120.3 Hz called 120): nothing drifts, no refresh is ever skipped or doubled.
    var off = EvenCap(rate: 60, displayHz: 120, sills: true)
    check(steps(run(&off, display(0...72_000, hz: 120.3, rng: &rng))) == [2], "a display at 120.3 Hz called 120: every second refresh for ten minutes, no beat")
}

// MARK: Early and late

do {
    var cap = EvenCap(rate: 60, displayHz: 120, sills: true)
    check(cap.came(10) == .take(gap: nil), "the first frame at once")
    // 1.4 ms early on one and late on the other (a sixth of a refresh each).
    if case .take = cap.came(10 + 2.0 / 120 - 0.0027) { check(true, "a frame 2.7 ms short of its slot: taken") } else { check(false, "a frame 2.7 ms short of its slot: taken") }
    var half = EvenCap(rate: 60, displayHz: 120, sills: true)
    _ = half.came(10)
    if case .hold(let wait) = half.came(10 + 1.5 / 120) { check(abs(wait - 1.0 / 120) < 1e-9, "a frame half way between two refreshes is not two on: held, until its slot and half a refresh (\(ms(wait)))") }
    else { check(false, "a frame half way between two refreshes is not two on: held") }
    var one = EvenCap(rate: 60, displayHz: 120, sills: true)
    _ = one.came(10)
    if case .hold(let wait) = one.came(10 + 1.0 / 120) { check(abs(wait - 1.5 / 120) < 1e-9, "the next refresh: held 12.5 ms at most (\(ms(wait)))") } else { check(false, "the next refresh held") }
    check(abs(one.heldGoes() - 1.0 / 60) < 1e-12 && abs(one.last! - (10 + 1.0 / 60)) < 1e-9, "a held one that goes out counts as its slot's")
    if case .hold(let wait) = one.came(10 + 2.0 / 120) { check(abs(wait - 2.5 / 120) < 1e-9, "the slot's own frame, come too late: held for the next slot") } else { check(false, "the slot's own frame, come too late: held") }
    if case .hold(let wait) = one.came(10 + 1.6 / 120) { check(abs(wait - 2.5 / 120) < 1e-9, "one older than the slot filled: no longer than that") } else { check(false, "one older than the slot filled: held") }
    if case .take = one.came(10 + 4.0 / 120) { check(true, "the next slot's: taken, the slots where they were") } else { check(false, "the next slot's taken") }
    if case .take = one.came(3) { check(true, "a time far before the last one (another clock): taken, never held for days") } else { check(false, "a time far before the last one taken") }
}

// MARK: A missed refresh, a late delivery

do {
    // The slot's own refresh (100) never comes: the one before it fills the slot on time, and the slots stay where they were.
    var cap = EvenCap(rate: 60, displayHz: 120, sills: true)
    let sent = run(&cap, display((0...198).filter { $0 != 100 }, hz: 120, rng: &rng))
    check(refreshes(sent) == (0..<100).map { $0 * 2 == 100 ? 99 : $0 * 2 }, "the slot's refresh missed: the one before it goes in its place, the next ones as they were")
    check(sent.filter(\.held).count == 1 && sent.compactMap(\.gap).allSatisfy { abs($0 - 1.0 / 60) < 1e-6 }, "…and no two slots further apart than the rest")
    // Any other refresh missed changes nothing.
    var other = EvenCap(rate: 60, displayHz: 120, sills: true)
    check(refreshes(run(&other, display((0...198).filter { $0 != 101 }, hz: 120, rng: &rng))) == (0..<100).map { $0 * 2 }, "a refresh between two slots missed: nothing changes")
    // The capture held up for 6 ms once, on a slot's refresh: that slot has the refresh before, the next its own.
    var slow = EvenCap(rate: 60, displayHz: 120, sills: true)
    var frames = display(0...198, hz: 120, rng: &rng)
    frames[100] = Shown(refresh: 100, pts: frames[100].pts, arrives: frames[100].arrives + 0.006)
    let late = run(&slow, frames)
    check(refreshes(late) == (0..<100).map { $0 * 2 == 100 ? 99 : $0 * 2 }, "a slot's frame 6 ms late: the same, and the late one is not sent beside it")
    let apart = zip(late, late.dropFirst()).map { $1.at - $0.at }
    check(apart.max()! < 0.0209 && apart.min()! > 0.0124, "…sent \(ms(apart.min()!)) to \(ms(apart.max()!)) apart, where the late one alone would have been 22.7 ms")
}

// MARK: Stillness, and the last change

for (rate, every) in [(60, 2), (30, 4)] {
    var cap = EvenCap(rate: rate, displayHz: 120, sills: true)
    // Motion to refresh 60, still for a second, motion again from an odd refresh.
    let sent = run(&cap, display(Array(0...60) + Array(181...241), hz: 120, rng: &rng))
    let again = sent.first { $0.refresh > 60 }!
    check(again.refresh == 181 && !again.held && abs(again.at - (start + 181.0 / 120 + 0.004)) < 1e-9, "\(rate): after a still second the first change at once, on whatever refresh it comes")
    check(refreshes(sent.filter { $0.refresh > 180 }) == Array(stride(from: 181, through: 241, by: every)), "\(rate): …and the slots from there")
    // The last change on each refresh a movement can end at: always sent, and by its slot and half a refresh.
    for end in 20..<(20 + every) {
        var c = EvenCap(rate: rate, displayHz: 120, sills: true)
        let s = run(&c, display(0...end, hz: 120, rng: &rng))
        let shownAt = start + Double(end) / 120
        check(s.last!.refresh == end && s.last!.at - shownAt <= 0.004 + (Double(every) - 0.5) / 120 + 1e-9,
              "\(rate): a movement that ends on refresh \(end): its last picture sent, \(ms(s.last!.at - shownAt)) after it was shown")
    }
}
do {
    // A letter a refresh after the caret's blink: sent, once.
    var cap = EvenCap(rate: 60, displayHz: 120, sills: true)
    check(refreshes(run(&cap, display([0, 1, 60, 61], hz: 120, rng: &rng))) == [0, 1, 60, 61], "typing: a change a refresh after another is never lost")
    // An app that draws at the stream's own rate, or at one below it, loses nothing and waits for nothing.
    for step in [2, 3, 4, 5] {
        var c = EvenCap(rate: 60, displayHz: 120, sills: true)
        let s = run(&c, display(stride(from: 1, to: 600, by: step), hz: 120, rng: &rng))
        check(refreshes(s) == Array(stride(from: 1, to: 600, by: step)) && !s.contains(where: \.held), "an app drawing every \(step) refreshes: each of its frames at once")
    }
}

// MARK: Where there is no even step

do {
    var cap = EvenCap(rate: 60, displayHz: 75, sills: true), none = EvenCap(rate: 60, displayHz: nil, sills: true)
    check(cap.every == 1 && none.every == 1, "60 on 75 Hz, and on no display known: every frame given is taken (ScreenCaptureKit keeps the rate)")
    let all = display(0..<100, hz: 75, rng: &rng)
    check(run(&cap, all).count == 100 && run(&none, all).count == 100, "…each of them")
    var quick = EvenCap(rate: 60, displayHz: nil, sills: true)
    check(run(&quick, display(0..<100, hz: 120, rng: &rng)).filter { !$0.held }.count == 100, "…also those closer together than the stream's frames")
    check(abs(cap.refresh - 1.0 / 75) < 1e-12 && abs(none.refresh - 1.0 / 60) < 1e-12, "…a refresh as long as the display's, or the stream's")
}

// MARK: The Mac's own displays (Noah, 2026-12-23: "This should only be true on the virtual display")

for (rate, hz) in [(60, 120.0), (30, 120.0), (60, 75.0), (75, 75.0), (60, 60.0)] {
    var cap = EvenCap(rate: rate, displayHz: hz, sills: false)
    let sent = run(&cap, display(0..<200, hz: hz, rng: &rng))
    check(cap.every == 1 && sent.count == 200 && !sent.contains(where: \.held), "\(rate) on the Mac's own \(hz) Hz display: each frame its capture gives, none held")
}

// MARK: An app at the stream's own rate, on the refreshes beside the slots

for (rate, every, step) in [(60, 2, 2), (30, 4, 4), (30, 4, 2)] {
    // In step, then one frame a refresh early (or late), as after a frame it was slow with; then in step again, beside the slots.
    for off in 1..<every {
        var cap = EvenCap(rate: rate, displayHz: 120, sills: true)
        let which = Array(stride(from: 0, through: 120, by: step)) + Array(stride(from: 120 + off + (off < 2 ? step : 0), to: 1_400, by: step))
        let frames = display(which, hz: 120, jitter: 0.0008, late: 0.001, rng: &rng)
        let sent = run(&cap, frames)
        let arrived = Dictionary(uniqueKeysWithValues: frames.map { ($0.refresh, $0.arrives) })
        let settled = sent.filter { $0.refresh > 120 + 4 * every && $0.refresh < 1_390 }
        let waits = settled.map { $0.at - arrived[$0.refresh]! }
        check(!settled.contains(where: \.held) && waits.max()! < 1e-9 && steps(settled) == [every],
              "\(rate), an app drawing every \(step) refreshes, \(off) beside the slots: two slots later each of its frames at once (the longest wait \(ms(waits.max()!)))")
    }
}
do {
    // An app that draws a refresh early every fifth frame (67 a second): the slots are moved once a second at most, so a frame a second more at most.
    var cap = EvenCap(rate: 60, displayHz: 120, sills: true)
    var which: [Int] = [], k = 0
    while k < 12_000 { which.append(k); k += which.count % 5 == 0 ? 1 : 2 }
    let sent = run(&cap, display(which, hz: 120, rng: &rng))
    let most = (0..<99).map { s in sent.filter { $0.at >= start + Double(s) && $0.at < start + Double(s) + 1 }.count }.max()!
    check(most <= 61, "an app a refresh early at every fifth frame: \(most) in a second at most")
    // An app at 40 a second under 30: three in twelve refreshes, the slots never moved to it.
    var forty = EvenCap(rate: 30, displayHz: 120, sills: true)
    let three = run(&forty, display(stride(from: 0, to: 2_401, by: 3), hz: 120, rng: &rng))
    check(refreshes(three) == Array(0...2_400).filter { [0, 3, 6].contains($0 % 12) }, "an app at 40 a second under 30: 30 of its frames, the slots where they were")
    // Motion on every refresh whose slot's own frame comes late twice running: the slots stay.
    var late = EvenCap(rate: 60, displayHz: 120, sills: true)
    var frames = display(0...198, hz: 120, rng: &rng)
    for r in [100, 102] { frames[r] = Shown(refresh: r, pts: frames[r].pts, arrives: frames[r].arrives + 0.006) }
    let kept = run(&late, frames)
    check(refreshes(kept) == (0..<100).map { [100, 102].contains($0 * 2) ? $0 * 2 - 1 : $0 * 2 }, "two slots' frames late in full motion: each filled by the refresh before, the slots where they were")
}

// MARK: 3,000 random lives

var lives = 0, wrong = 0, heldOut = 0, first: [String] = []
func bad(_ s: String) { wrong += 1; if first.count < 3 { first.append(s) } }
for life in 0..<3000 {
    let (rate, every) = [(60, 2), (30, 4), (24, 5)].randomElement(using: &rng)!
    var cap = EvenCap(rate: rate, displayHz: 120, sills: true)
    // Motion on every refresh, on some, single changes, stillness; a refresh in fifty missed.
    var which: [Int] = [], k = 0
    for _ in 0..<Int.random(in: 2...10, using: &rng) {
        let length = Int.random(in: 1...120, using: &rng)
        switch Int.random(in: 0..<4, using: &rng) {
        case 0: which += (k..<(k + length)).filter { _ in Int.random(in: 0..<50, using: &rng) > 0 }
        case 1: which += (k..<(k + length)).filter { _ in Bool.random(using: &rng) }
        case 2: which.append(k)
        default: break
        }
        k += length
    }
    guard !which.isEmpty else { continue }
    let frames = display(which, hz: 120, jitter: 0.0012, late: 0.01, rng: &rng)
    let sent = run(&cap, frames)
    lives += 1
    heldOut += sent.filter(\.held).count
    if sent.first!.refresh != which.first! { bad("life \(life): the first change not sent") }
    if sent.last!.refresh != which.last! { bad("life \(life): the last change, \(which.last!), not sent: \(sent.last!.refresh)") }
    for (a, b) in zip(sent, sent.dropFirst()) {
        if b.refresh <= a.refresh { bad("life \(life): \(b.refresh) after \(a.refresh)") }
        if b.gap! < (Double(every) - 0.36) / 120 { bad("life \(life): \(ms(b.gap!)) after the last one") }
    }
    // Never more than the rate in any second, one at its edge let in and one for the slots moved to an app beside them.
    for (i, s) in sent.enumerated() where i + rate + 2 < sent.count && sent[i + rate + 2].refresh - s.refresh < 119 { bad("life \(life): \(rate + 3) frames within a second"); break }
    // Every change is on the device within its slot, half a refresh and the delivery's own lateness.
    var j = 0
    for f in frames {
        while j < sent.count, sent[j].refresh < f.refresh { j += 1 }
        guard j < sent.count else { bad("life \(life): \(f.refresh) and nothing newer never sent"); break }
        if sent[j].at - f.arrives > (Double(every) + 0.5) / 120 + 0.0101 { bad("life \(life): refresh \(f.refresh) waited \(ms(sent[j].at - f.arrives))"); break }
    }
}
check(wrong == 0, "random lives: \(wrong) wrong; first: \(first)")
check(lives > 2500 && heldOut > 3000, "\(lives) random lives, \(heldOut) frames sent from hold")

print(failures == 0 ? "even-cap: \(checks) checks passed" : "even-cap: \(failures) of \(checks) checks FAILED")
exit(failures == 0 ? 0 : 1)
