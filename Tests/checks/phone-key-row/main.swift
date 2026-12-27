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
//   K14 Sound between Mic and Camera (Noah, 2026-12-27), the closer caps that keep one more in view with it, and the row that
//      stands still where all of it is;
//   K13 Keyboard in the row's last place on every page the halves' row has, at every width, and the air beside a cap's word;
//   K11 Mic and Camera (Noah, 2026-12-23), each while the Mac takes it: right after shift on a phone, the numbers of each
//      width; in the same order in the halves' one line, before the arrows, Keyboard still at its end; right after shift in the split row; no
//      cap ever cut; VoiceOver's actions and words;
//   K12 Flip (Noah, the same night), right beside Camera wherever that is, never without it; live only while this device shares its
//      camera, so that no tap changes the row; and the numbers of each width with it;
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
let all: [R.Group] = [.modifiers, .arrows, .functions], both: [R.Toggle] = [.microphone, .camera], three: [R.Toggle] = [.microphone, .camera, .flip], four: [R.Toggle] = [.microphone, .sound, .camera, .flip]
eq(all.map(\.caps), [6, 4, 12], "K2 esc to shift, ← ↓ ↑ →, F1 to F12")
eq(R.groups(arrowKeys: false, functionKeys: false), [.modifiers], "K2 both off: the six, as the row was")
eq(R.groups(arrowKeys: true, functionKeys: false), [.modifiers, .arrows], "K2 Arrow Keys: the arrows after shift")
eq(R.groups(arrowKeys: false, functionKeys: true), [.modifiers, .functions], "K2 Function Keys: F1 to F12 after shift")
eq(R.groups(arrowKeys: true, functionKeys: true), [.modifiers, .arrows, .functions], "K2 both: the arrows, then F1 to F12")
eq([false, true].flatMap { a in [false, true].map { R.scrolls(arrowKeys: a, functionKeys: $0) } }, [false, true, true, true],
   "K2 the row slides with either switch on, and never with both off")

// MARK: K3 the row that slides, on PhonePortraitLayout's row

let combos: [[R.Group]] = [[.modifiers, .arrows], [.modifiers, .functions], [.modifiers, .arrows, .functions]]
/// Every row a phone can have with Mic, with Camera and Flip, or with the three (and `both`, two toggles, as a row could have).
let shared: [[R.Group]] = [[.microphone], [.camera, .flip], both, three].flatMap { t in
    [false, true].flatMap { a in [false, true].map { R.groups(toggles: t, arrowKeys: a, functionKeys: $0) } }
}
eq(R.minCapWidth, 44, "K3 a touch target's least: 44 pt")
let gap = PhonePortraitLayout.gap
eq(gap, 8, "K3 the gap between caps is PhonePortraitLayout's 8 pt")

/// A group's caps, written out apart from the rule.
func size(_ g: R.Group) -> Int {
    switch g {
    case .modifiers: return 6
    case .toggles(let t): return t.count
    case .arrows: return 4
    case .tools(let spotlight): return spotlight ? 2 : 1
    case .spotlight: return 1
    case .functions: return 12
    }
}

/// The row's numbers written out apart from the rule: the most whole caps that leave each at least 44 pt, found by trying, six
/// at the least and every cap at the most.
func model(row: CGFloat, gap: CGFloat, groups: [R.Group]) -> (whole: Int, cap: CGFloat, stops: [Int]) {
    let sizes = groups.map(size)
    let count = sizes.reduce(0, +)
    func width(_ n: Int) -> CGFloat { (row - CGFloat(n - 1) * gap) / CGFloat(n) }
    var whole = min(6, count)
    // A hundredth of a point's grace over the whole row.
    while whole < count, (44 - width(whole + 1)) * CGFloat(whole + 1) <= 0.01 { whole += 1 }
    var stops: Set<Int> = [0]
    let last = max(0, count - whole)
    let shares = groups.reduce(0) { n, g in if case .toggles = g { return n + size(g) } else { return n } }
    let arrowsEnd = 10 + shares
    if groups.contains(.arrows) { stops.insert(max(0, arrowsEnd - whole)) }
    // Mic and Camera: their own rest, but where the arrows' has them whole too.
    if shares > 0, !groups.contains(.arrows) || arrowsEnd - whole > 6 { stops.insert(max(0, 6 + shares - whole)) }
    if groups.contains(.functions) {
        var first = (groups.contains(.arrows) ? 10 : 6) + shares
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
    for groups in combos + shared {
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

eq(all.map(R.Copy.show), ["Show the modifier keys", "Show the arrow keys", "Show the function keys"], "K7 the actions' words (#293's)")
eq([[.microphone], [.camera, .flip], three, [.sound], [.microphone, .sound], [.sound, .camera, .flip], four].map { R.Copy.show(.toggles($0)) },
   ["Show the microphone key", "Show the camera keys", "Show the microphone and camera keys", "Show the sound key", "Show the microphone and sound keys",
    "Show the sound and camera keys", "Show the microphone, sound and camera keys"],
   "K7 and Mic's, Sound's, Camera's and Flip's")
eq([R.Group.tools(spotlight: true), .spotlight].map(R.Copy.show), ["Show the keyboard key", "Show the Spotlight key"], "K7 and the halves' last caps'")
/// The actions of `s`, for every group and at every rest: each group reached where the row rests, all of it in view when it can
/// be, its first cap VoiceOver's; at a rest an action for exactly the groups not all in view (F1 to F12: none from F1 on).
func voiceOver(_ s: Strip, _ detail: String) {
    var first = 0
    for group in s.groups {
        let n = size(group)
        defer { first += n }
        guard let reach = s.reach(group) else { violated("a group nowhere", "\(group) \(detail)"); continue }
        if reach.cap != first { violated("VoiceOver on another cap", "\(group): \(reach) \(detail)") }
        if !s.stops.contains(reach.stop) { violated("the action takes the row where it never rests", "\(group): \(reach), \(s.stops) \(detail)") }
        if !(reach.stop <= first && first < reach.stop + s.whole) { violated("the group's first cap out of view", "\(group): \(reach) \(detail)") }
        if n <= s.whole, first + n > reach.stop + s.whole { violated("the group not whole in view", "\(group): \(reach) \(detail)") }
        if group != .functions, let sooner = s.stops.first(where: { $0 <= first && first + n <= $0 + s.whole }), sooner != reach.stop {
            violated("not the first rest with the group", "\(group): \(reach), \(sooner) \(detail)")
        }
        for (i, stop) in s.stops.enumerated() {
            let inView = stop <= first && first + n <= stop + s.whole
            let offered = s.offered(scrolled: s.rests[i]).contains(group)
            let want = group == .functions ? stop < reach.stop : !inView
            if offered != want { violated("an action too many or too few", "\(group) at \(stop): \(offered) \(detail)") }
        }
    }
}
for groups in combos + shared {
    for row: CGFloat in [292, 347, 374, 438] {
        voiceOver(Strip(rowWidth: row, gap: gap, groups: groups), "of \(groups), \(row)")
        let s = Strip(rowWidth: row, gap: gap, groups: groups)
        for group in all + [.toggles(both), .tools(spotlight: true), .spotlight] where !groups.contains(group) && s.reach(group) != nil {
            violated("a group the row has not", "\(group) of \(groups)")
        }
    }
}
settle("K7 each group's action takes the row where it rests with that group in view, and VoiceOver to its first cap")
eq(duo.offered(scrolled: rests[0]), [.arrows, .functions], "K7 at the start: the arrows and the function keys")
eq(duo.offered(scrolled: rests[3]), [.modifiers, .arrows], "K7 at the last F keys: the modifiers and the arrows")
eq(duo.offered(scrolled: rests[1] - 20), [.modifiers, .functions], "K7 near the arrows' rest: the others")
eq(Strip(rowWidth: 520, gap: gap, groups: [.modifiers]).offered(scrolled: 0), [], "K7 the six alone: nowhere else to go")

// MARK: K11 Mic and Camera

eq(R.toggles(microphone: false, camera: false), [], "K11 neither while the Mac takes neither")
eq(R.toggles(microphone: true, camera: false), [.microphone], "K11 Mic alone")
eq(R.groups(toggles: both, arrowKeys: false, functionKeys: false), [.modifiers, .toggles(both)], "K11 right after shift")
eq(R.groups(toggles: both, arrowKeys: true, functionKeys: true), [.modifiers, .toggles(both), .arrows, .functions], "K11 before the arrows and F1")
eq(R.groups(toggles: [], arrowKeys: true, functionKeys: true), all, "K11 without them the row as it was")
eq(R.scrolls(toggles: [.camera], arrowKeys: false, functionKeys: false), true, "K11 one of them alone, and the row can slide")
eq(R.scrolls(toggles: [], arrowKeys: false, functionKeys: false), false, "K11 none, and it is the six equal caps")
eq(R.Toggle.allCases.map(R.Copy.word), ["Mic", "Sound", "Camera", "Flip"], "K11 the words on the caps")
// On the Duo's cover both are in view without a slide (Noah: "On the Duo's cover both are then in view without sliding").
eq(stops(438, [.modifiers, .toggles(both)]), [0], "K11 the Duo's cover: all eight fit, nothing to slide")
eq(stops(438, [.modifiers, .toggles(both), .arrows, .functions]), [0, 4, 12, 16], "K11 the Duo's cover, all of them: Mic and Camera first in view, the arrows one slide on")
eq(stops(374, [.modifiers, .toggles(both), .arrows, .functions]), [0, 5, 12, 17], "K11 seven whole: Camera beside the arrows, one rest for both")
eq(stops(347, [.modifiers, .toggles(both), .arrows, .functions]), [0, 6, 12, 18], "K11 six whole: Mic, Camera and the arrows, a row of their own")
eq(stops(374, [.modifiers, .toggles(both)]), [0, 1], "K11 seven whole, no other keys: Camera one slide away")
eq(stops(374, [.modifiers, .toggles([.microphone])]), [0], "K11 and Mic alone fits")
eq(stops(347, [.modifiers, .toggles(both), .functions]), [0, 2, 8, 14], "K11 six whole with F1 to F12")
// One order on every screen (Noah, 2026-12-23: "the location of the arrow keys and the toggles changes on inner vs outer screen
// right now"): the halves' one line is a phone's row with its arrows, Keyboard standing still after it.
eq(R.own(spotlight: true), [.modifiers, .arrows, .tools(spotlight: true)], "K11 the halves without a toggle: their own twelve, as before")
eq(R.own(spotlight: false).flatMap(\.list), R.groups(arrowKeys: true, functionKeys: false).flatMap(\.list) + [.keyboard], "K11 and eleven, a phone's ten and Keyboard")
eq(R.halves(toggles: both, spotlight: true, functionKeys: true), [.modifiers, .toggles(both), .arrows, .spotlight, .functions], "K11 with them: right after shift, before the arrows")
for t in [[], [.microphone], [.camera, .flip], three, [.sound], four] as [[R.Toggle]] { for f in [false, true] {
    let phone = R.groups(toggles: t, arrowKeys: true, functionKeys: f).flatMap(\.list)
    for spotlight in [false, true] {
        let inner = R.halves(toggles: t, spotlight: spotlight, functionKeys: f).flatMap(\.list)
        if inner.filter({ $0 != .spotlight }) != phone { violated("another order on the inner display", "\(inner)") }
        if inner.contains(.keyboard) { violated("Keyboard among what slides", "\(inner)") }
    }
} }
settle("K11 the cover's caps and the inner display's, in one order, with every toggle")
for group in combos.flatMap({ $0 }) + shared.flatMap({ $0 }) + [.tools(spotlight: true), .tools(spotlight: false), .spotlight] {
    if group.caps != size(group) || group.list.count != size(group) || Set(group.list).count != group.list.count { violated("a group's caps", "\(group.list)") }
}
settle("K11 every group's caps, each once")
eq(R.Group.tools(spotlight: true).list, [.spotlight, .keyboard], "K11 Spotlight, then Keyboard, in the halves' own row (Keyboard first until 2026-12-24)")
eq(R.Group.tools(spotlight: false).list, [.keyboard], "K11 and Keyboard alone while a window streams")
eq(R.Group.toggles(three).list, [.toggle(.microphone), .toggle(.camera), .toggle(.flip)], "K11 a cap is the toggle it is, wherever it stands")
eq([R.Group.modifiers, .arrows, .functions].map { $0.list.first! }, [.named(0), .arrow(0), .function(0)], "K11 and the key it is")
func pinned(_ row: CGFloat, _ toggles: [R.Toggle], spotlight: Bool, _ f: Bool, gap g: CGFloat = gap) -> Strip {
    R.Pinned(rowWidth: row, gap: g, groups: R.halves(toggles: toggles, spotlight: spotlight, functionKeys: f)).strip
}
let inner = pinned(641, three, spotlight: true, true)
eq(Array(inner.caps.prefix(inner.whole)), [.named(0), .named(1), .named(2), .named(3), .named(4), .named(5), .toggle(.microphone), .toggle(.camera),
                                            .toggle(.flip), .arrow(0), .arrow(1), .arrow(2), .arrow(3)], "K11 the inner display's first view: esc to shift, the three, all four arrows (and Keyboard)")
near(inner.capWidth, 576.0 / 14, "K11 fourteen caps, 41.1 pt each")
near(inner.gap, 5, "K11 5 pt apart")
eq(inner.stops, [0, 1, 13], "K11 then Spotlight, then F1 to F12, all in view")
eq(pinned(641, three, spotlight: false, false).stops, [0], "K11 while a window streams, no Spotlight: all in view, nothing to slide")
eq([R.leastGap, R.narrow, R.narrowest], [5, 40, 38], "K11 how close and how narrow they get")
let camera = pinned(641, [.camera, .flip], spotlight: true, false)
eq(camera.stops, [0], "K11 Camera and Flip without Mic: all of them in view with Spotlight")
let mic = pinned(641, [.microphone], spotlight: true, false)
eq(mic.stops, [0], "K11 Mic alone: all in view")
near(mic.capWidth, 44, "K11 thirteen caps at a touch target's least")
near(mic.gap, 5.75, "K11 no closer than that takes")
near(pinned(641, [.microphone], spotlight: false, false).capWidth, (641 - 11 * 8) / 12, "K11 Mic alone while a window streams: twelve caps, as wide as without it")
let pad = pinned(996, three, spotlight: true, false)
eq(pad.stops, [0], "K11 an iPad: all fifteen in view")
near(pad.gap, 8, "K11 8 pt apart as ever")
eq(pinned(996, three, spotlight: true, true).stops, [0, 12], "K11 with F1 to F12: those one slide on, all at once, the row's last")
// The row's dots under the middle of the whole row, Keyboard with it, and not under the sliding line's own (a cap's: Mic's
// on the inner display, 2026-12-24).
for (row, toggles, spotlight, f) in [(CGFloat(641), three, true, true), (641, [R.Toggle.microphone], true, false), (641, [.camera, .flip], true, false),
                                      (996, three, true, true), (996, three, true, false), (500, three, false, true)] {
    let p = R.Pinned(rowWidth: row, gap: gap, groups: R.halves(toggles: toggles, spotlight: spotlight, functionKeys: f))
    near(p.strip.rowWidth / 2 + p.dotsShift, row / 2, "K11 the dots under the middle of a row of \(row) pt")
    if p.dotsShift <= 0 { violated("the dots' shift", "\(p.dotsShift)") }
}
settle("K11 the dots are right of the sliding line's middle, by half of Keyboard and its gap")
let line = pinned(641, three, spotlight: true, true)
near((line.rowWidth / 2).truncatingRemainder(dividingBy: line.capWidth + line.gap), line.capWidth / 2, "K11 the line's own middle is a cap's (Mic's), where the dots stood")
eq(pinned(572, three, spotlight: true, false).stops, [0, 2], "K11 an iPad window's narrowest: twelve, then → and Spotlight")
var halvesRows = 0
for w in stride(from: 600.0 - 28, through: 1_400, by: 0.5) { for t in [[.microphone], [.camera, .flip], three, [.sound], [.sound, .camera, .flip], four] as [[R.Toggle]] { for spotlight in [false, true] { for f in [false, true] {
    let s = pinned(CGFloat(w), t, spotlight: spotlight, f), at = "\(t), Spotlight \(spotlight), F \(f), a row of \(w)"
    halvesRows += 1
    // The caps in view, from the words of the rule: the most of (all but F1 to F12), (to the last arrow) that stay 40 pt wide with
    // Keyboard at 5 pt apart, 38 where it keeps the last arrow; twelve at the least, or all there are.
    let arrows = 6 + t.count + 4, own = arrows + (spotlight ? 1 : 0)
    func wide(_ n: Int) -> Double { (w - Double(n) * 5) / Double(n + 1) }
    let want = min(s.count, max(12, wide(own) >= 40 ? own : wide(arrows) >= 38 ? arrows : 0))
    if s.whole != want { violated("the caps in view", "\(s.whole), want \(want) \(at)") }
    if s.gap > 8 || s.gap < 5 { violated("the gap", "\(s.gap) \(at)") }
    if s.gap < 8, s.capWidth > 44.001 { violated("closer than they need", "\(s.gap), \(s.capWidth) \(at)") }
    if s.gap > 5.001, s.capWidth < 43.999 { violated("narrower than they need", "\(s.gap), \(s.capWidth) \(at)") }
    if s.capWidth < (s.whole == arrows ? 38 : 40), s.whole > 12 { violated("too narrow for one more", "\(s.capWidth) \(at)") }
    if w >= 641, s.whole < arrows { violated("an arrow out of the first view", at) }
    if abs(CGFloat(s.whole) * s.capWidth + CGFloat(s.whole - 1) * s.gap - s.rowWidth) > 1e-6 { violated("the sliding row not filled", at) }
    if abs(s.rowWidth + s.gap + s.capWidth - CGFloat(w)) > 1e-6 { violated("Keyboard not as wide as the rest", at) }
    for rest in s.rests where !cut(s, rest).isEmpty { violated("a cap cut at rest", at) }
    if s.stops != s.stops.sorted() || Set(s.stops).count != s.stops.count { violated("the stops out of order", "\(s.stops) \(at)") }
    if (f ? 3 : 2) < s.stops.count { violated("more stops than groups to show", "\(s.stops) \(at)") }
    voiceOver(s, at)
} } } }
settle("K11 \(halvesRows) of the halves' rows from 572 to 1,400 pt: whole caps at every rest, every arrow in the first view from the Duo's 641 pt up, Keyboard always there")

// MARK: K12 Flip

eq(R.toggles(microphone: true, camera: true), three, "K12 Mic, Camera, then Flip, Share Camera on or off: no tap changes the row")
eq(R.toggles(microphone: false, camera: true), [.camera, .flip], "K12 without Mic, right beside Camera")
eq(three.map { R.live($0, sharing: false) }, [true, true, false], "K12 Share Camera off: Flip alone is grey")
eq(three.map { R.live($0, sharing: true) }, [true, true, true], "K12 on: all three take a tap")
eq(R.Copy.flipWaits, "Turn on Share Camera to switch cameras.", "K12 what VoiceOver says of it while grey")
eq(stops(438, [.modifiers, .toggles(three)]), [0, 1], "K12 the Duo's cover: Mic and Camera in view, Flip one slide on (nine would be 41.6 pt each)")
eq(stops(438, [.modifiers, .toggles(three), .arrows, .functions]), [0, 5, 13, 17], "K12 the Duo's cover, all of them: Flip beside the arrows")
eq(stops(438, [.modifiers, .toggles([.camera, .flip])]), [0], "K12 the Duo's cover without Mic: Camera and Flip, nothing to slide")
eq(stops(374, [.modifiers, .toggles(three)]), [0, 2], "K12 seven whole: Camera and Flip one slide on")
eq(stops(374, [.modifiers, .toggles(three), .arrows, .functions]), [0, 6, 13, 18], "K12 seven whole: the three and the arrows, a row of their own")
eq(stops(347, [.modifiers, .toggles(three)]), [0, 3], "K12 six whole: shift's three and these")
eq(stops(472, [.modifiers, .toggles(three)]), [0], "K12 an iPad's compact window: all nine in its first line")

// MARK: K14 Sound (SoundKey; Noah, 2026-12-27)

eq(R.toggles(microphone: true, sound: true, camera: true), four, "K14 Mic, Sound, Camera, Flip")
eq(R.toggles(microphone: false, sound: true, camera: false), [.sound], "K14 Sound alone")
eq([true, false].map { R.live(.sound, sharing: $0) }, [true, true], "K14 Sound takes a tap whatever Share Camera says")
/// A phone's row as KeyRow draws it: the gap from the rule, then the caps.
func phone(_ width: CGFloat, _ groups: [R.Group]) -> Strip {
    Strip(rowWidth: width - 28, gap: R.gap(rowWidth: width - 28, gap: gap, groups: groups), groups: groups)
}
func rounded(_ s: Strip) -> [Double] { [s.capWidth, s.gap].map { (Double($0) * 100).rounded() / 100 } }
// The drawn widths (next to a cap and a gap, whether it stands still): Sound alone as nearly everyone has it, then with all four.
let sounds: [(CGFloat, [Double], Bool, Int, [Double], String)] = [
    (320, [44, 5.6], false, 6, [44, 5.6], "Display Zoom: Sound one slide on"), (375, [44, 6.5], true, 7, [44, 6.5], "an SE or a mini: in view"),
    (390, [44.86, 8], true, 7, [44.86, 8], "the 12 to 14"), (402, [46.57, 8], true, 7, [46.57, 8], "the 17 Pro"),
    (430, [50.57, 8], true, 8, [44, 7.14], "a Plus"), (440, [52, 8], true, 8, [44.5, 8], "a Pro Max"),
    (466, [55.71, 8], true, 9, [44, 5.25], "the Duo's cover: Mic, Sound and Camera in view"),
]
for (width, alone, still, whole, all, what) in sounds {
    let s = phone(width, [.modifiers, .toggles([.sound])]), f = phone(width, [.modifiers, .toggles(four), .arrows])
    eq(rounded(s), alone, "K14 \(Int(width)) pt (\(what)): a cap and a gap")
    eq(s.still, still, "K14 \(Int(width)) pt: whether all of it is in view")
    eq(f.whole, whole, "K14 \(Int(width)) pt with all four and the arrows: whole caps")
    eq(rounded(f), all, "K14 \(Int(width)) pt with all four: a cap and a gap")
}
for w in stride(from: CGFloat(300), to: 600, by: 0.5) { for groups in combos + shared { for (g, sound) in [(groups, false)] + (groups.contains { if case .toggles = $0 { return true } else { return false } } ? [] : [([.modifiers, .toggles([.sound])] + groups.dropFirst(), true)]) {
    let row = w - 28, close = R.gap(rowWidth: row, gap: gap, groups: g), at = "\(g), a row of \(row)"
    let s = Strip(rowWidth: row, gap: close, groups: g), wide = Strip(rowWidth: row, gap: gap, groups: g)
    if !sound { if close != gap { violated("closer without Sound", at) }; continue }
    if close > gap || close < 5 { violated("the gap", "\(close) \(at)") }
    if s.whole < wide.whole { violated("fewer caps than 8 pt apart", at) }
    // One more, as far apart as 44 pt caps let it be; else as ever. (Six at 320 pt: as many as before, 44 pt wide now.)
    if close < gap, abs(s.capWidth - 44) > 1e-6 { violated("closer than one more needs", "\(s.capWidth) \(at)") }
    if close == gap, wide.whole < s.count, CGFloat(wide.whole + 1) * 44 + CGFloat(wide.whole) * 5 <= row { violated("one more would fit", at) }
    for rest in s.rests where !cut(s, rest).isEmpty { violated("a cap cut at rest", at) }
    if s.still != (s.stops == [0]) { violated("standing still with somewhere to go", at) }
    voiceOver(s, at)
} } }
settle("K14 a phone's row with Sound, 300 to 599.5 pt: closer only where one more cap is then in view, and without it as it was")
eq(R.gap(rowWidth: 0, gap: gap, groups: [.modifiers, .toggles([.sound])]), 8, "K14 a row of no width: as ever")
let innerSound = pinned(641, four, spotlight: true, false)
eq(innerSound.whole, 14, "K14 the inner display: esc to shift, the four, all four arrows, and Keyboard")
near(innerSound.capWidth, 571.0 / 15, "K14 fifteen caps, 38.1 pt each")
eq(innerSound.stops, [0, 1], "K14 Spotlight one slide on")
eq(pinned(641, [.sound], spotlight: true, false).still, true, "K14 Sound alone, as nearly everyone has it: all in view, standing still")
near(pinned(641, [.sound], spotlight: true, false).capWidth, 44, "K14 44 pt each with Spotlight")
near(pinned(641, [.sound], spotlight: false, false).capWidth, (641 - 11 * 8) / 12, "K14 46.1 without")

// MARK: K8 the halves' two pages

for row: CGFloat in [472, 641, 716, 996] {
    let pages = R.Pages(rowWidth: row, gap: gap)
    eq(pages.rests, [0, row + gap], "K8 a row of \(row) pt: its own caps, then F1 to F12 a whole page on")
    eq(R.rest(from: 0, to: row * 0.4, rests: pages.rests), row + gap, "K8 a slide to F1 to F12")
    eq(R.rest(from: row + gap, to: row * 0.5, rests: pages.rests), 0, "K8 and back")
}

// MARK: K13 Keyboard, last on every page

typealias Line = PhoneKeyRow.FunctionLine
/// Every place Keyboard has in a row `row` wide, as (its leading edge, its width), from the rules' own numbers: the row's own page
/// (or its first view with a toggle), F1 to F12's, and with the Desktop streaming or a window. `split`: an iPad window under 600 pt.
func keyboards(_ row: CGFloat, split: Bool, toggles: [R.Toggle], gap g: CGFloat = gap) -> [(spotlight: Bool, own: CGRect, functions: CGRect)] {
    [false, true].map { spotlight in
        if !split, !toggles.isEmpty {
            let s = pinned(row, toggles, spotlight: spotlight, true, gap: g)      // stands still beside every rest
            let at = CGRect(x: s.rowWidth + s.gap, y: 0, width: s.capWidth, height: 44)
            return (spotlight, at, at)
        }
        let caps = R.own(spotlight: spotlight).flatMap(\.list)
        let line = split ? Array(caps.dropFirst(6)) : caps
        let n = CGFloat(line.count), cap = (row - (n - 1) * g) / n
        guard let i = line.firstIndex(of: .keyboard) else { return (spotlight, .null, .null) }
        let f = Line(rowWidth: row, gap: g, own: line.count, count: split ? 6 : 12), before = CGFloat(split ? 6 : 12) * (f.cap + f.gap)
        return (spotlight, CGRect(x: CGFloat(i) * (cap + g), y: 0, width: cap, height: 44), CGRect(x: before, y: 0, width: f.keyboard, height: 44))
    }
}
// The photo cases' windows: a Slide Over, iPad mini's half and an iPad's compact one, iPad Pro's half, the Duo's inner display
// upright, iPad mini and iPad Pro whole; each row 28 pt narrower.
for (window, what) in [(CGFloat(375), "the narrowest iPad window"), (500, "a compact one"), (561, "iPad mini's half"), (600, "iPad Pro's half"),
                       (669, "the Duo's inner display"), (744, "iPad mini"), (834, "iPad Pro")] {
    for toggles in [[], three] as [[R.Toggle]] {
        for k in keyboards(window - 28, split: window < 600, toggles: toggles) {
            let with = "\(what), \(toggles.isEmpty ? "no toggle" : "Mic and Camera"), Spotlight \(k.spotlight)"
            near(k.own.maxX, window - 28, "K13 \(with): Keyboard at the row's end", within: 1e-6)
            near(k.functions.maxX, window - 28, "K13 \(with): and on F1 to F12's page", within: 1e-6)
            check("K13 \(with): under the same finger on both (\(k.own.midX), \(k.functions.midX))", k.functions.minX < k.own.midX && k.functions.width >= 39)
        }
    }
}
let inner12 = Line(rowWidth: 641, gap: gap, own: 12, count: 12), inner11 = Line(rowWidth: 641, gap: gap, own: 11, count: 12)
near(inner12.keyboard, (641.0 - 88) / 12, "K13 the Duo's inner display: Keyboard on F1 to F12's page as wide as on the row's own")
near(inner12.cap, 44, "K13 and the F keys a touch target's least")
near(inner11.keyboard, (641.0 - 80) / 11, "K13 while a window streams, eleven caps: as wide as there too")
near(inner11.cap, 44, "K13 and the F keys the same")
let mini = Line(rowWidth: 533, gap: gap, own: 5, count: 6)
eq([mini.gap, mini.keyboard], [8, (533 - 32) / 5], "K13 iPad mini's half window: Keyboard as wide as beside the arrows, 8 pt apart")
near(mini.cap, (533 - 48 - 100.2) / 6, "K13 F7 to F12 share the rest")
let over = Line(rowWidth: 347, gap: gap, own: 5, count: 6)
eq([over.gap, over.cap, over.keyboard], [5, 44, 53], "K13 the narrowest window: 5 pt apart, F7 to F12 44 pt, Keyboard the rest")
for w in stride(from: 292.0, through: 1_400, by: 0.5) { for g in [CGFloat(4), 8] { for (own, count) in [(5, 6), (6, 6), (11, 12), (12, 12)] {
    if count == 12, w < 572 { continue }
    let f = Line(rowWidth: CGFloat(w), gap: g, own: own, count: count), at = "\(own) own, \(count) F keys, \(g) apart, a row of \(w): \(f)"
    let there = (CGFloat(w) - CGFloat(own - 1) * g) / CGFloat(own), equal = (CGFloat(w) - CGFloat(count) * f.gap) / CGFloat(count + 1)
    if abs(CGFloat(count) * (f.cap + f.gap) + f.keyboard - CGFloat(w)) > 1e-6 { violated("the line not filled", at) }
    if f.gap > g || f.gap < min(g, 5) { violated("the gap", at) }
    if f.keyboard > there + 1e-6 { violated("Keyboard wider than on the row's own page", at) }
    if f.keyboard < there - 1e-6, f.cap > 44.001 { violated("Keyboard gave way for nothing", at) }
    if f.keyboard < min(there, equal) - 1e-6 { violated("Keyboard narrower than an equal share", at) }
    if f.cap < 43.999, f.gap > min(g, 5) + 1e-6 { violated("narrow F keys with room between them", at) }
    if f.gap < g - 1e-6, f.cap > 44.001 { violated("closer than they need", at) }
    if w >= 347, f.cap < 39 { violated("an F key too narrow", at) }
} } }
settle("K13 every width: the line filled, Keyboard as wide as it was wherever the F keys keep 44 pt")
eq(Line(rowWidth: 0, gap: 8, own: 0, count: 12).cap, 0, "K13 a row of no width: caps of no width")
// Camera, 10.5 pt medium, is 38.3 pt wide (measured in the iPad Pro's half window, where it filled its 39.4 pt cap).
eq([R.wordAir, R.wordShrink], [3, 0.8], "K13 3 pt of air beside a word, which shrinks to 0.8 at the most")
for window: CGFloat in [600, 669, 744, 834] { for toggles in [three, four] {
    for spotlight in [false, true] {
        let cap = pinned(window - 28, toggles, spotlight: spotlight, true).capWidth
        check("K13 Camera whole in a cap of \(cap) with its air", 38.3 * R.wordShrink <= cap - 2 * R.wordAir)
    }
} }

// MARK: K9 the words

eq(R.Copy.group, "Keys", "K9 the group's heading")
eq(R.Copy.title, "Arrow Keys", "K9 the switch")
eq(R.Copy.footnote, "Adds ← ↓ ↑ → after shift in the key row. Swipe the row to reach them.", "K9 the words under it")

// MARK: K10 random rows and slides, and the degenerate ones

var rng = Rng(s: 297)
var turned = 0, kept = 0
for _ in 0..<20_000 {
    let row = 240 + rng.unit() * 420, g = 4 + rng.unit() * 8, groups = (combos + shared)[rng.below(combos.count + shared.count)]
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
