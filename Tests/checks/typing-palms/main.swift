import CoreGraphics
import Foundation

// TypingPalms (iOSClient/TypingPalms.swift, issue #403): hands at rest on the trackpad under Sill's own keyboard. Scenes of
// someone typing with the thumbs and palms on the pad, someone who reaches for it, someone who points with one hand and types
// with the other; then 20,000 random ones against the rule told the other way round, from everything that happened to a finger.

var failures = 0, checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; if failures <= 60 { print("FAIL (line \(line)): \(what())") } }
}
typealias P = TypingPalms

struct Rng {
    var s: UInt64
    mutating func next() -> UInt64 {
        s &+= 0x9E37_79B9_7F4A_7C15
        var z = s
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9; z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
    mutating func below(_ n: Int) -> Int { Int(next() % UInt64(n)) }
}
func at(_ x: CGFloat, _ y: CGFloat = 100) -> CGPoint { CGPoint(x: x, y: y) }
let none = P.Rest()

check(P.after == 0.5 && P.afterOne == 0.25 && P.run == 1.0 && P.means == 14 && P.widest == 42, "half a second in a run of keys, a quarter after one; 14 pt; 42 pt wide")

// MARK: Nobody types

do {
    var p = P()
    check(p.landed(1, at: at(100), radius: 24, time: 10) == .finger && p.verdict(1) == .finger, "before any key a finger is a finger")
    check(p.moved(1, to: at(300), radius: 26, dragging: false) == .finger, "and moves as one")
    p.lifted(1); check(p.verdict(1) == .finger && p.place(1) == nil, "one never seen, or gone, is the trackpad's own")
    check(p.landed(2, at: at(100), radius: 43, time: 11) == .rests, "a palm is a palm whenever it comes")
    check(p.moved(2, to: at(200), radius: 20, dragging: false) == .rests, "however it goes on")
    check(p.landed(3, at: at(300), radius: 24, time: 11.1) == .finger, "a finger beside it works")
    check(p.moved(3, to: at(305), radius: 50, dragging: false) == .rests, "an edge that settles into a palm rests")
    check(p.moved(3, to: at(305), radius: 24, dragging: false) == .rests, "from then on")
    check(p.landed(4, at: at(300), radius: 42, time: 12) == .finger, "a broad thumb is still a finger")
    check(p.moved(4, to: at(320), radius: 30, dragging: false) == .finger && p.moved(4, to: at(340), radius: 60, dragging: false) == .finger, "one at work that broadens goes on")
    check(p.landed(5, at: at(10), radius: 24, time: 13) == .finger && p.moved(5, to: at(12), radius: 60, dragging: true) == .finger, "and one that holds the button")
}

// MARK: Someone types

do {
    var p = P()
    check(p.key(at: 20, dragging: false) == none, "a key with nothing on the pad")
    check(p.landed(1, at: at(200), radius: 24, time: 20.24) == .waits, "a thumb just after it: a hand at the keys")
    check(p.moved(1, to: at(206), radius: 24, dragging: false) == .waits && p.verdict(1) == .waits, "that rolls a little")
    check(p.moved(1, to: at(200, 113.9), radius: 24, dragging: false) == .waits, "not far enough")
    check(p.moved(1, to: at(200, 114), radius: 24, dragging: false) == .moves, "14 pt on it means it: the pointer")
    check(p.moved(1, to: at(200, 100), radius: 24, dragging: false) == .moves, "and stays the pointer's, back where it began")
    p.lifted(1)
    check(p.landed(2, at: at(200), radius: 24, time: 20.25) == .finger, "a quarter of a second after a key by itself: a click right after Return")
    p.lifted(2)
    // In a run of keys, half a second.
    _ = p.key(at: 21.0, dragging: false)
    check(p.landed(3, at: at(200), radius: 24, time: 21.26) == .finger, "a second on is a key by itself again"); p.lifted(3)
    _ = p.key(at: 21.99, dragging: false)
    check(p.landed(4, at: at(200), radius: 24, time: 22.48) == .waits, "in a run of keys, half a second"); p.lifted(4)
    check(p.landed(5, at: at(200), radius: 24, time: 22.5) == .finger, "and no longer"); p.lifted(5)
    _ = p.key(at: 22.6, dragging: false)
    check(p.landed(6, at: at(200), radius: 30, time: 22.6) == .waits, "a thumb with the key"); 
    check(p.moved(6, to: at(203), radius: 44, dragging: false) == .rests, "that settles into a palm rests"); p.lifted(6)
    check(p.landed(7, at: at(200), radius: 24, time: 22.5) == .finger, "a touch of before the key, told late, is no hand at the keys"); p.lifted(7)
}

// MARK: Hands lying there as a key goes down

do {
    var p = P()
    _ = p.landed(1, at: at(150), radius: 24, time: 30); _ = p.landed(2, at: at(450), radius: 28, time: 30.1)
    _ = p.moved(1, to: at(153), radius: 24, dragging: false)
    check(p.key(at: 31, dragging: false) == P.Rest(rest: [1, 2], goesOn: nil), "two thumbs that lay still are at rest from the first key")
    check(p.verdict(1) == .rests && p.moved(1, to: at(400), radius: 24, dragging: false) == .rests, "however far they go then")
    check(p.key(at: 31.2, dragging: false) == none, "the next key says nothing more of them")
    p.lifted(1); p.lifted(2)
    // One hand points, the other types.
    _ = p.landed(3, at: at(100), radius: 24, time: 40); _ = p.moved(3, to: at(160), radius: 24, dragging: false)
    check(p.key(at: 40.5, dragging: false) == none && p.verdict(3) == .finger, "a finger at work by itself goes on, whole")
    _ = p.landed(4, at: at(500), radius: 24, time: 41.4); check(p.verdict(4) == .finger, "")
    check(p.key(at: 41.5, dragging: false) == P.Rest(rest: [4], goesOn: 3), "a thumb still beside it rests, and it goes on by itself")
    check(p.verdict(3) == .moves && p.verdict(4) == .rests && p.place(3) == at(160), "moving the pointer, from where it is")
    _ = p.moved(3, to: at(170), radius: 24, dragging: false); check(p.place(3) == at(170), "")
    p.lifted(3); p.lifted(4)
    // Two at work scroll or pinch: left alone.
    _ = p.landed(5, at: at(100), radius: 24, time: 50); _ = p.landed(6, at: at(200), radius: 24, time: 50); _ = p.landed(7, at: at(500), radius: 24, time: 50)
    _ = p.moved(5, to: at(100, 60), radius: 24, dragging: false); _ = p.moved(6, to: at(200, 60), radius: 24, dragging: false)
    check(p.key(at: 50.2, dragging: false) == none && p.verdict(7) == .finger, "a scroll under way is not broken off")
    for id in 5...7 { p.lifted(id) }
    // The button held in a drag, and a key pressed beside it (Shift for a straight line, Space).
    _ = p.landed(8, at: at(100), radius: 24, time: 60)
    check(p.key(at: 60.6, dragging: true) == none && p.verdict(8) == .finger, "a drag that has not moved yet keeps its finger")
    check(p.landed(9, at: at(300), radius: 24, time: 60.7) == .waits, "the key still counts for who lands after it")
}

// MARK: Any hands at all

/// The rule told from a finger's whole story: how it landed, how far it ever went before each thing that happened to it.
struct Story {
    enum Event { case move(CGPoint, CGFloat, dragging: Bool), key(dragging: Bool, others: Bool, atWork: Int) }
    var landed: CGPoint, radius: CGFloat, afterKey: Double?, inRun: Bool
    var events: [Event] = []
    func far(_ i: Int) -> Bool {
        events.prefix(i + 1).contains { if case .move(let q, _, _) = $0 { return hypot(q.x - landed.x, q.y - landed.y) >= 14 } else { return false } }
    }
    var verdict: P.Verdict {
        if radius > 42 { return .rests }
        let atKeys = afterKey.map { $0 >= 0 && $0 < (inRun ? 0.5 : 0.25) } ?? false
        for (i, event) in events.enumerated() {
            switch event {
            case .move(_, let radius, let dragging):
                if atKeys {
                    if radius > 42 { return .rests }
                    if far(i) { return .moves }
                } else if radius > 42, !far(i), !dragging { return .rests }
            case .key(let dragging, let others, let atWork):
                guard !atKeys, !dragging, atWork < 2 else { continue }
                if !far(i) { return .rests }
                if others { return .moves }
            }
        }
        return atKeys ? .waits : .finger
    }
}
var rng = Rng(s: 4030), counts: [String: Int] = [:]
for scene in 0..<20_000 {
    var p = P(), stories: [Int: Story] = [:], t = 100.0, key: (Double, Bool)?, id = 0
    for _ in 0..<(4 + rng.below(26)) {
        t += rng.unit() * (rng.below(4) == 0 ? 1.2 : 0.2)
        let radius = CGFloat(18 + rng.unit() * (rng.below(4) == 0 ? 40 : 20)), dragging = rng.below(8) == 0
        switch rng.below(6) {
        case 0 where stories.count < 4:
            id += 1
            let point = at(CGFloat(rng.unit() * 600), CGFloat(rng.unit() * 190))
            stories[id] = Story(landed: point, radius: radius, afterKey: key.map { t - $0.0 }, inRun: key?.1 ?? false)
            let got = p.landed(id, at: point, radius: radius, time: t)
            check(got == stories[id]!.verdict, "scene \(scene): landed \(got), want \(stories[id]!.verdict)")
        case 1, 2, 3:
            guard let one = stories.keys.sorted().dropFirst(rng.below(max(1, stories.count))).first, let here = p.place(one) else { continue }
            let point = CGPoint(x: here.x + CGFloat(rng.unit() - 0.5) * 24, y: here.y + CGFloat(rng.unit() - 0.5) * 24)
            stories[one]!.events.append(.move(point, radius, dragging: dragging))
            let got = p.moved(one, to: point, radius: radius, dragging: dragging)
            check(got == stories[one]!.verdict && p.place(one) == point, "scene \(scene): moved \(got), want \(stories[one]!.verdict)")
        case 4:
            let own = stories.filter { $0.value.verdict == .finger }
            let work = own.filter { $0.value.far($0.value.events.count - 1) }.keys, still = own.keys.filter { !work.contains($0) }.sorted()
            for one in own.keys { stories[one]!.events.append(.key(dragging: dragging, others: !still.isEmpty, atWork: work.count)) }
            let rest = p.key(at: t, dragging: dragging)
            key = (t, key.map { t - $0.0 < 1.0 } ?? false)
            let want = dragging || still.isEmpty || work.count > 1 ? P.Rest() : P.Rest(rest: still, goesOn: work.first)
            check(rest == want, "scene \(scene): a key: \(rest), want \(want)")
        case 5:
            guard let one = stories.keys.sorted().last else { continue }
            p.lifted(one); stories[one] = nil
        default: continue
        }
        for (one, story) in stories {
            check(p.verdict(one) == story.verdict, "scene \(scene): finger \(one) \(p.verdict(one)), want \(story.verdict)")
            counts["\(story.verdict)", default: 0] += 1
        }
    }
}
check(["finger", "waits", "moves", "rests"].allSatisfy { counts[$0, default: 0] > 5_000 }, "\(counts)")

print("typing-palms: \(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
