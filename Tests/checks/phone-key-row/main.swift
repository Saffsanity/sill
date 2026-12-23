// PhoneKeyRow (iOSClient/PhoneKeyRow.swift): the key row of a phone held upright and its switches, Arrow Keys (issue #287,
// PR #315 by oyyblin) and Function Keys (issue #297), and the halves' second page. Compiled with PhonePortraitLayout
// (iOSClient/PhonePortraitLayout.swift), whose row 3 the caps are laid across, with swiftc (run.sh).
//
// What it checks:
//   K1 the switches: `Sill.arrowKeys` and `Sill.functionKeys`, both off by default; Arrow Keys offered on an iPhone alone;
//   K2 the caps: both off, the six that name a key, the row as it was (it does not slide); the arrows after shift, F1 to F12
//      after those, and the row slides;
//   K3 the row that slides, at every width a phone's arrangement has (300 to 599.5 pt, in half points) on
//      PhonePortraitLayout's own row 3 and gap: the row filled by whole caps exactly, each at least 44 pt wide (or the six of
//      the row with the switches off, where they are narrower), as many as fit so (maximal); each named iPhone's numbers, the
//      Duo's cover's among them, and the 44 pt bound itself;
//   K4 where it rests: no cap is ever cut there; esc at the leading edge first; the arrows whole beside shift; F1 at the
//      leading edge, then each next whole group, the last with F12 at the trailing edge; every cap whole at some rest;
//   K5 how a slide ends (Noah, 2026-12-21: it snaps): at a rest whatever its speed, one rest a slide, on from a third of the
//      way, back short of it, never past an end;
//   K6 the fade and the dots: nothing fades at a rest, all of an edge's cap 12 pt off it, the nearest rest's dot;
//   K7 VoiceOver's actions: each other group, its first cap in view where they take the row, and the words;
//   K8 the halves' two pages: whole at both rests, one slide between them;
//   K9 the words of Settings;
//   K10 20,000 random rows and slides against an independent model, and the degenerate ones.
import CoreGraphics
import Foundation

var fails = 0, passes = 0
func check(_ what: String, _ ok: Bool) {
    if ok { passes += 1; print("ok   \(what)") } else { fails += 1; print("FAIL \(what)") }
}
func eq<T: Equatable>(_ a: T, _ b: T, _ what: String) { check("\(what): \(a)" + (a == b ? "" : " (want \(b))"), a == b) }
func near(_ a: CGFloat, _ b: CGFloat, _ what: String, within: CGFloat = 1e-9) {
    check("\(what): \(String(format: "%.4f", Double(a)))" + (abs(a - b) <= within ? "" : " (want \(String(format: "%.4f", Double(b))))"),
          abs(a - b) <= within)
}
/// Failures counted under one line each, as the sweeps and the random rows make thousands of cases.
var violations: [String: (n: Int, first: String)] = [:]
func violated(_ what: String, _ detail: @autoclosure () -> String) { violations[what, default: (0, detail())].n += 1 }
func settle(_ what: String, also ok: Bool = true) {
    for (v, x) in violations.sorted(by: { $0.key < $1.key }) { check("\(what): \(v): \(x.n) times; first: \(x.first)", false) }
    check(what, violations.isEmpty && ok)
    violations = [:]
}

typealias R = PhoneKeyRow
typealias Strip = PhoneKeyRow.Strip

struct Rng {
    var s: UInt64
    mutating func next() -> UInt64 {
        s &+= 0x9E37_79B9_7F4A_7C15
        var z = s
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func unit() -> CGFloat { CGFloat(Double(next() >> 11) / Double(1 << 53)) }
    mutating func below(_ n: Int) -> Int { Int(next() % UInt64(n)) }
}

// MARK: K1 the switches

eq(R.arrowKeysKey, "Sill.arrowKeys", "K1 Arrow Keys' key, this device's own (-Sill.arrowKeys 1 for one run)")
eq(R.arrowKeysDefault, false, "K1 Arrow Keys is off unless turned on")
eq(R.functionKeysKey, "Sill.functionKeys", "K1 Function Keys' key, this device's own (-Sill.functionKeys 1 for one run)")
eq(R.functionKeysDefault, false, "K1 Function Keys is off unless turned on")
eq(R.offered(phoneArrangement: true), true, "K1 Arrow Keys offered on an iPhone (the phone's arrangement upright, the Duo's cover too)")
eq(R.offered(phoneArrangement: false), false, "K1 and never on an iPad, whose key rows have the arrows")

// MARK: K2 the caps

eq(R.named, PhonePortraitLayout.capCount, "K2 the caps that name a key are PhonePortraitLayout's six")
eq(R.Group.allCases.map(\.caps), [6, 4, 12], "K2 esc to shift, ← ↓ ↑ →, F1 to F12")
eq(R.groups(arrowKeys: false, functionKeys: false), [.modifiers], "K2 both off: the six, as the row was")
eq(R.groups(arrowKeys: true, functionKeys: false), [.modifiers, .arrows], "K2 Arrow Keys: the arrows after shift")
eq(R.groups(arrowKeys: false, functionKeys: true), [.modifiers, .functions], "K2 Function Keys: F1 to F12 after shift")
eq(R.groups(arrowKeys: true, functionKeys: true), [.modifiers, .arrows, .functions], "K2 both: the arrows, then F1 to F12")
eq([false, true].flatMap { a in [false, true].map { R.scrolls(arrowKeys: a, functionKeys: $0) } }, [false, true, true, true],
   "K2 the row slides with either switch on, and never with both off")

// MARK: K3 the row that slides, on PhonePortraitLayout's row

let combos: [[R.Group]] = [[.modifiers, .arrows], [.modifiers, .functions], [.modifiers, .arrows, .functions]]
eq(R.minCapWidth, 44, "K3 a touch target's least: 44 pt")
let gap = PhonePortraitLayout.gap
eq(gap, 8, "K3 the gap between caps is PhonePortraitLayout's 8 pt")

/// The row's numbers written out apart from the rule: the most whole caps that leave each at least 44 pt, found by trying, six
/// at the least and every cap at the most.
func model(row: CGFloat, gap: CGFloat, groups: [R.Group]) -> (whole: Int, cap: CGFloat, stops: [Int]) {
    let sizes = groups.map { $0 == .modifiers ? 6 : $0 == .arrows ? 4 : 12 }
    let count = sizes.reduce(0, +)
    func width(_ n: Int) -> CGFloat { (row - CGFloat(n - 1) * gap) / CGFloat(n) }
    var whole = min(6, count)
    // A hundredth of a point's grace over the whole row.
    while whole < count, (44 - width(whole + 1)) * CGFloat(whole + 1) <= 0.01 { whole += 1 }
    var stops: Set<Int> = [0]
    let last = max(0, count - whole)
    if groups.contains(.arrows) { stops.insert(max(0, 10 - whole)) }
    if groups.contains(.functions) {
        var first = groups.contains(.arrows) ? 10 : 6
        while first < count { stops.insert(min(first, last)); first += whole }
    }
    return (whole, max(0, width(whole)), stops.sorted())
}

/// Every cap, laid from the strip's own numbers, slid to `scrolled`: the ones not whole in view and not wholly out of it.
func cut(_ s: Strip, _ scrolled: CGFloat) -> [Int] {
    (0..<s.count).filter { i in
        let from = CGFloat(i) * (s.capWidth + s.gap) - scrolled, to = from + s.capWidth
        return !(from >= -0.001 && to <= s.rowWidth + 0.001) && !(to <= 0.001 || from >= s.rowWidth - 0.001)
    }
}

var widths = 0, narrowest: CGFloat = .infinity, wholes: Set<Int> = []
var sw: CGFloat = 300
while sw < 600 {
    let layout = PhonePortraitLayout(size: CGSize(width: sw, height: 812))
    let row = layout.keys.width
    for groups in combos {
        let s = Strip(rowWidth: row, gap: gap, groups: groups)
        let at = "at \(sw) (row \(row)), \(groups)"
        let m = model(row: row, gap: gap, groups: groups)
        widths += 1
        wholes.insert(s.whole)
        if sw >= 336 { narrowest = min(narrowest, s.capWidth) }       // from where six of 44 pt fit
        if s.whole != m.whole { violated("whole caps", "\(s.whole), want \(m.whole) \(at)") }
        if abs(s.capWidth - m.cap) > 1e-9 { violated("a cap's width", "\(s.capWidth), want \(m.cap) \(at)") }
        if s.stops != m.stops { violated("the stops", "\(s.stops), want \(m.stops) \(at)") }
        if abs(CGFloat(s.whole) * s.capWidth + CGFloat(s.whole - 1) * gap - row) > 1e-9 { violated("the row not filled by whole caps", at) }
        if s.whole == 6, abs(s.capWidth - layout.caps[0].width) > 1e-9 { violated("six caps not as wide as with the switches off", at) }
        for rest in s.rests where !cut(s, rest).isEmpty { violated("a cap cut at rest", "caps \(cut(s, rest)) at \(rest) \(at)") }
        if !(0..<s.count).allSatisfy({ i in s.stops.contains { $0 <= i && i < $0 + s.whole } }) { violated("a cap never whole at a rest", at) }
        if abs((s.rests.last ?? 0) - s.maxScroll) > 1e-6 { violated("the last rest is not the row's end", "\(s.rests) of \(s.maxScroll) \(at)") }
    }
    sw += 0.5
}
settle("K3, K4 \(widths) rows from 300 to 599.5 pt: whole caps alone at every rest, the narrowest \(String(format: "%.2f", Double(narrowest))) pt from 336 pt on, \(wholes.sorted()) whole",
       also: narrowest >= 44 && wholes == [6, 7, 8, 9, 10, 11])

// Named screens, upright (row 3 is 28 pt narrower than the stream screen; the Duo's cover's reaches into the camera's column).
let named: [(CGFloat, Int, CGFloat, String)] = [
    (320, 6, 42, "Display Zoom on an SE, a mini or a 6.1-inch iPhone: the six as wide as with the switches off"),
    (375, 6, (347.0 - 40) / 6, "an SE or a mini"),
    (390, 7, (362.0 - 48) / 7, "the 12 to 14"),
    (393, 7, (365.0 - 48) / 7, "the 15 and 16"),
    (402, 7, (374.0 - 48) / 7, "the 17 and the 17 and 18 Pro"),
    (430, 7, (402.0 - 48) / 7, "a Plus or a Pro Max"),
    (440, 8, (412.0 - 56) / 8, "the 17 and 18 Pro Max"),
    (466, 8, (438.0 - 56) / 8, "the iPhone Duo's cover, its row to the screen's edge"),
]
for (width, whole, cap, what) in named {
    let s = Strip(rowWidth: width - 28, gap: gap, groups: [.modifiers, .arrows, .functions])
    eq(s.whole, whole, "K3 \(Int(width)) pt (\(what)): whole caps")
    near(s.capWidth, cap, "K3 \(Int(width)) pt: a cap's width", within: 1e-9)
}
// The bound itself: a row where N caps are exactly 44 pt keeps them (44 counts), and a tenth less has one fewer.
for whole in 7...10 {
    let exact = 44 * CGFloat(whole) + CGFloat(whole - 1) * gap
    let s = Strip(rowWidth: exact, gap: gap, groups: [.modifiers, .functions])
    eq(s.whole, whole, "K3 a row of \(exact) pt: \(whole) caps of exactly 44 pt")
    eq(Strip(rowWidth: exact - 0.1, gap: gap, groups: [.modifiers, .functions]).whole, whole - 1, "K3 \(exact - 0.1) pt: \(whole - 1)")
}

// MARK: K4 where it rests

func stops(_ row: CGFloat, _ groups: [R.Group]) -> [Int] { Strip(rowWidth: row, gap: gap, groups: groups).stops }
eq(stops(347, [.modifiers, .functions]), [0, 6, 12], "K4 six whole: esc to shift, F1 to F6, F7 to F12")
eq(stops(347, [.modifiers, .arrows]), [0, 4], "K4 six whole: esc to shift, then cmd, shift and the arrows")
eq(stops(347, [.modifiers, .arrows, .functions]), [0, 4, 10, 16], "K4 six whole, both: the arrows, F1 to F6, F7 to F12")
eq(stops(374, [.modifiers, .functions]), [0, 6, 11], "K4 seven whole: F1 to F7, then F6 to F12, F12 at the trailing edge")
eq(stops(374, [.modifiers, .arrows, .functions]), [0, 3, 10, 15], "K4 seven whole, both")
eq(stops(438, [.modifiers, .functions]), [0, 6, 10], "K4 the Duo's cover, eight whole: F1 to F8, then F5 to F12")
eq(stops(438, [.modifiers, .arrows]), [0, 2], "K4 the Duo's cover: esc to ↓, then ctrl to →")
eq(stops(438, [.modifiers, .arrows, .functions]), [0, 2, 10, 14], "K4 the Duo's cover, both")
eq(stops(520, [.modifiers, .arrows]), [0], "K4 a row that holds all ten: one rest, nothing to slide")
let duo = Strip(rowWidth: 438, gap: gap, groups: [.modifiers, .arrows, .functions])
near(duo.rests[2], 10 * (duo.capWidth + gap), "K4 F1 at the leading edge")
near(duo.content, 22 * duo.capWidth + 21 * gap, "K4 the content, twenty-two caps and the gaps between them")
near(duo.maxScroll, duo.content - 438, "K4 and it slides its end to the row's, no further")

// MARK: K5 how a slide ends

let rests = duo.rests       // 0, the arrows, F1, the end
near(R.turn, 1.0 / 3, "K5 a third of the way turns the row")
eq(R.rest(from: 0, to: 0, rests: rests), 0, "K5 a tap or a slide back to where it was: there")
eq(R.rest(from: 0, to: rests[1] / 3 - 0.5, rests: rests), 0, "K5 short of a third of the way: back")
eq(R.rest(from: 0, to: rests[1] / 3 + 0.5, rests: rests), rests[1], "K5 past it: on to the arrows")
eq(R.rest(from: 0, to: 5_000, rests: rests), rests[1], "K5 however hard the flick, one rest a slide")
eq(R.rest(from: rests[1], to: 5_000, rests: rests), rests[2], "K5 the next slide: F1 at the leading edge")
eq(R.rest(from: rests[2], to: 5_000, rests: rests), rests[3], "K5 the next: the next whole group, to F12")
eq(R.rest(from: rests[3], to: 5_000, rests: rests), rests[3], "K5 at the end, on no further (a bounce)")
eq(R.rest(from: rests[3], to: rests[3] - 5_000, rests: rests), rests[2], "K5 back from the end: F1 at the leading edge again")
eq(R.rest(from: rests[2], to: rests[2] - (rests[2] - rests[1]) / 3 + 0.5, rests: rests), rests[2], "K5 back, short of a third: stays")
eq(R.rest(from: rests[2], to: rests[2] - (rests[2] - rests[1]) / 3 - 0.5, rests: rests), rests[1], "K5 back, past it: the rest before")
eq(R.rest(from: 0, to: -300, rests: rests), 0, "K5 before the start: esc at the leading edge")
eq(R.rest(from: rests[2] + 9, to: rests[2] + 9, rests: rests), rests[2], "K5 a finger lifted off a moving row: the nearest rest")
eq(R.rest(from: 40, to: 90, rests: []), 0, "K5 a row with nowhere to rest: its start")

// MARK: K6 the fade and the dots

for (i, rest) in rests.enumerated() {
    eq(R.moving(scrolled: rest, rests: rests), 0, "K6 at rest \(i) nothing fades")
    eq(R.stop(scrolled: rest, rests: rests), i, "K6 at rest \(i) its dot")
}
near(R.fadeWidth, 12, "K6 the fade's width")
near(R.moving(scrolled: 6, rests: rests), 0.5, "K6 half faded 6 pt off a rest")
near(R.moving(scrolled: 12, rests: rests), 1, "K6 all of it 12 pt off")
near(R.moving(scrolled: 40, rests: rests), 1, "K6 and between two rests")
near(R.moving(scrolled: rests[3] + 6, rests: rests), 0.5, "K6 past the end (a bounce) as off any rest")
eq(R.stop(scrolled: (rests[1] + rests[2]) / 2 - 1, rests: rests), 1, "K6 short of half way: the dot it came from")
eq(R.stop(scrolled: (rests[1] + rests[2]) / 2 + 1, rests: rests), 2, "K6 past half way: the next dot")
eq(R.stop(scrolled: 50, rests: []), 0, "K6 no rests: the first")
eq(R.moving(scrolled: 50, rests: []), 0, "K6 no rests: no fade")

// MARK: K7 VoiceOver

eq(R.Group.allCases.map(R.Copy.show), ["Show the modifier keys", "Show the arrow keys", "Show the function keys"], "K7 the actions' words (#293's)")
for groups in combos {
    for row: CGFloat in [292, 347, 374, 438] {
        let s = Strip(rowWidth: row, gap: gap, groups: groups)
        for group in groups {
            guard let reach = s.reach(group) else { check("K7 \(group) in \(groups): nowhere", false); continue }
            let size = group == .modifiers ? 6 : group == .arrows ? 4 : 12
            let first = groups[..<groups.firstIndex(of: group)!].reduce(0) { $0 + ($1 == .modifiers ? 6 : 4) }
            if reach.cap != first { violated("VoiceOver on another cap", "\(group) of \(groups), \(row): \(reach)") }
            if !s.stops.contains(reach.stop) { violated("the action takes the row where it never rests", "\(group) of \(groups), \(row): \(reach), \(s.stops)") }
            if !(reach.stop <= first && first < reach.stop + s.whole) { violated("the group's first cap out of view", "\(group), \(row): \(reach)") }
            if size <= s.whole, !(reach.stop <= first && first + size <= reach.stop + s.whole) { violated("the group not whole in view", "\(group), \(row): \(reach)") }
            if s.standing(scrolled: CGFloat(reach.stop) * (s.capWidth + gap)) != group { violated("the group not the one the row stands at", "\(group) of \(groups), \(row)") }
        }
        for group in R.Group.allCases where !groups.contains(group) && s.reach(group) != nil { violated("a group the row has not", "\(group) of \(groups)") }
    }
}
settle("K7 each group's action takes the row where it rests with that group in view, and VoiceOver to its first cap")
eq(duo.standing(scrolled: rests[3]), .functions, "K7 at the last F keys it stands at the function keys")
eq(duo.standing(scrolled: rests[1] - 20), .arrows, "K7 near the arrows' rest, at the arrows")
eq(Strip(rowWidth: 520, gap: gap, groups: [.modifiers]).standing(scrolled: 0), .modifiers, "K7 the six alone: at the modifiers")

// MARK: K8 the halves' two pages

for row: CGFloat in [472, 641, 716, 996] {
    let pages = R.Pages(rowWidth: row, gap: gap)
    eq(pages.rests, [0, row + gap], "K8 a row of \(row) pt: its own caps, then F1 to F12 a whole page on")
    eq(R.rest(from: 0, to: row * 0.4, rests: pages.rests), row + gap, "K8 a slide to F1 to F12")
    eq(R.rest(from: row + gap, to: row * 0.5, rests: pages.rests), 0, "K8 and back")
}

// MARK: K9 the words

eq(R.Copy.group, "Keys", "K9 the group's heading")
eq(R.Copy.title, "Arrow Keys", "K9 the switch")
eq(R.Copy.footnote, "Adds ← ↓ ↑ → after shift in the key row. Swipe the row to reach them.", "K9 the words under it")

// MARK: K10 random rows and slides, and the degenerate ones

var rng = Rng(s: 297)
var turned = 0, kept = 0
for _ in 0..<20_000 {
    let row = 240 + rng.unit() * 420, g = 4 + rng.unit() * 8, groups = combos[rng.below(3)]
    let s = Strip(rowWidth: row, gap: g, groups: groups), m = model(row: row, gap: g, groups: groups)
    let detail = "row \(row), gap \(g), \(groups): \(s)"
    if s.whole != m.whole || abs(s.capWidth - m.cap) > 1e-6 || s.stops != m.stops { violated("not the model's row", detail + ", want \(m)") }
    for rest in s.rests where !cut(s, rest).isEmpty { violated("a cap cut at rest", detail) }
    // A slide: from a rest or anywhere, to anywhere. It ends at a rest, at most one from the nearest to its start, on the side it
    // went to, and one that went most of the way goes on.
    let from = rng.below(4) == 0 ? rng.unit() * s.maxScroll : s.rests[rng.below(s.rests.count)]
    let to = from + (rng.unit() * 2 - 1) * (s.maxScroll + 200)
    let end = R.rest(from: from, to: to, rests: s.rests)
    let here = s.rests.enumerated().min { abs($0.element - from) < abs($1.element - from) }!.offset
    guard let there = s.rests.firstIndex(where: { abs($0 - end) < 1e-9 }) else { violated("a slide ends off a rest", detail + " \(from)→\(to): \(end)"); continue }
    if abs(there - here) > 1 { violated("a slide past a rest", detail + " \(from)→\(to): \(end)") }
    if there > here, to <= s.rests[here] { violated("a slide the other way", detail + " \(from)→\(to): \(end)") }
    if there < here, to >= s.rests[here] { violated("a slide the other way", detail + " \(from)→\(to): \(end)") }
    let next = to > s.rests[here] ? here + 1 : here - 1
    if s.rests.indices.contains(next) {
        let way = abs(to - s.rests[here]) / abs(s.rests[next] - s.rests[here])
        if way > 0.34, there != next { violated("a slide past a third of the way went back", detail + " \(from)→\(to): \(end)") }
        if way < 0.33, there != here { violated("a slide short of a third of the way went on", detail + " \(from)→\(to): \(end)") }
    }
    if there == here { kept += 1 } else { turned += 1 }
    if cut(s, end).isEmpty == false { violated("a cap cut after a slide", detail + " \(from)→\(to): \(end)") }
}
settle("K10 20,000 random rows and slides (\(turned) turned, \(kept) did not) against the model", also: turned > 5_000 && kept > 2_000)
let none = Strip(rowWidth: 0, gap: 8, groups: [.modifiers, .functions])
eq(none.capWidth, 0, "K10 a row of no width (before layout): caps of no width")
check("K10 a row of no width: rests that count", none.rests.count == none.stops.count && none.rests.allSatisfy { $0.isFinite && $0 >= 0 })
eq(Strip(rowWidth: 2_000, gap: 8, groups: [.modifiers, .arrows, .functions]).stops, [0], "K10 a row that holds all twenty-two: one rest")
near(Strip(rowWidth: 2_000, gap: 8, groups: [.modifiers, .arrows, .functions]).capWidth, (2_000 - 21 * 8) / 22, "K10 and they fill it")

print("\(passes) passed, \(fails) failed")
exit(fails == 0 ? 0 : 1)
