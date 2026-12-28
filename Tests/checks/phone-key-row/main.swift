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
//   K4 where it rests (Noah, 2026-12-25): whole pages of N caps, cap 0, N, 2N, … at the leading edge and nothing else, but for the
//      arrows (K14); every cap on one page alone; the last page may hold fewer, its room empty; no cap is ever cut there;
//   K14 the four arrows together (Noah, the same day), at every width of a phone's row and of the halves': on one page always; the
//      page they left filled by the caps that stayed, and no other cap another width; no page more than without the rule; a page a
//      dot; no other group kept together; without the arrows in the row, nothing else than before;
//   K5 how a slide ends: on a page whatever its speed, one page a slide, a flick always, a slower one from a third of the way;
//   K6 the fade and the dots: nothing fades at a rest, all of an edge's cap 12 pt off it; the lit dot is the page the row is on, or
//      is going to; the page kept through another width or other caps; right to left;
//   K7 VoiceOver's actions: each group not all in view, a cap of it in view where they take the row, and the words;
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

/// The pages written out cap by cap, `whole` a page: a page is turned when it is full, and, `kept`, before the first arrow where
/// the four would not all find room on it.
func paged(_ whole: Int, _ groups: [R.Group], kept: Bool = true) -> [[Int]] {
    var pages: [[Int]] = [[]], cap = 0
    for g in groups { for i in 0..<size(g) {
        let room = whole - pages[pages.count - 1].count
        if room == 0 || kept && g == .arrows && i == 0 && room < 4 { pages.append([]) }
        pages[pages.count - 1].append(cap)
        cap += 1
    } }
    return pages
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
    return (whole, max(0, width(whole)), paged(whole, groups).map { $0[0] })
}

/// Every cap, laid one after the other `gap` apart as the view lays them (its own width each), slid to `scrolled`: the ones not
/// whole in view and not wholly out of it.
func cut(_ s: Strip, _ scrolled: CGFloat) -> [Int] {
    var from = -scrolled
    return (0..<s.count).filter { i in
        let at = from, to = at + s.width(at: i)
        from = to + s.gap
        return !(at >= -0.001 && to <= s.rowWidth + 0.001) && !(to <= 0.001 || at >= s.rowWidth - 0.001)
    }
}
/// The caps on each page, from where each begins.
func pages(_ s: Strip) -> [Range<Int>] { s.stops.indices.map { s.stops[$0]..<($0 + 1 < s.stops.count ? s.stops[$0 + 1] : s.count) } }
/// What holds of the arrows in any row (K14); `at` says which.
func together(_ s: Strip, _ at: String) {
    let on = pages(s), before = paged(s.whole, s.groups, kept: false)
    if on.flatMap({ Array($0) }) != Array(0..<s.count) || on.contains(where: \.isEmpty) { violated("a cap not on one page alone", "\(on) \(at)") }
    if on.contains(where: { $0.count > s.whole }) { violated("a page with too many caps", "\(on) \(at)") }
    if on.count != before.count { violated("another number of pages", "\(on.count), \(before.count) without the rule \(at)") }
    if s.rests.count != on.count || s.firsts.count != on.count { violated("not a dot a page", at) }
    if (0..<s.count).contains(where: { !on[s.page(at: $0)].contains($0) }) { violated("a cap said to be on another page", at) }
    let caps = s.caps, arrows = caps.indices.filter { if case .arrow = caps[$0] { return true } else { return false } }
    guard let first = arrows.first else {
        if on.map({ Array($0) }) != before { violated("without the arrows, other pages than before", "\(on) \(at)") }
        if (0..<s.count).contains(where: { s.width($0) != s.capWidth }) { violated("without the arrows, another width than before", at) }
        return
    }
    if Set(arrows.map { s.page(at: $0) }).count != 1 { violated("the arrows on two pages", "\(on) \(at)") }
    for (i, page) in on.enumerated() {
        let left = page.upperBound == first && page.count < s.whole, n = CGFloat(page.count)
        if i < on.count - 1, page.count < s.whole, !left { violated("a short page the arrows did not leave", "\(on) \(at)") }
        for cap in page where abs(s.width(cap) - (left ? (s.rowWidth - (n - 1) * s.gap) / n : s.capWidth)) > 1e-9 {
            violated("a cap's width on a page", "cap \(cap), \(s.width(cap)) \(at)")
        }
        if i < on.count - 1, abs(page.reduce(0) { $0 + s.width($1) } + (n - 1) * s.gap - s.rowWidth) > 1e-6 { violated("a page not filled", at) }
    }
}
extension Strip { func width(_ cap: Int) -> CGFloat { width(at: cap) } }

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
        together(s, at)
        // Arrow Keys alone, or with F1 to F12: the first page is the six of the row with both switches off, where the arrows left it.
        if groups.starts(with: [.modifiers, .arrows]), s.whole < 10, zip(0..<6, layout.caps).contains(where: { abs(s.width(at: $0) - $1.width) > 1e-9 }) {
            violated("the first page not the six of the switches off", at)
        }
        if abs((s.rests.last ?? 0) - s.maxScroll) > 1e-6 { violated("the last rest is not the row's end", "\(s.rests) of \(s.maxScroll) \(at)") }
    }
    sw += 0.5
}
settle("K3, K4, K14 \(widths) rows from 300 to 599.5 pt: whole caps alone at every rest, the narrowest \(String(format: "%.2f", Double(narrowest))) pt from 336 pt on, \(wholes.sorted()) whole",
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
eq(stops(347, [.modifiers, .functions]), [0, 6, 12], "K4 six a page: esc to shift, F1 to F6, F7 to F12")
eq(stops(347, [.modifiers, .arrows]), [0, 6], "K4 six a page: esc to shift, then the arrows")
eq(stops(347, [.modifiers, .arrows, .functions]), [0, 6, 12, 18], "K4 six a page, both: twenty-two caps, four pages")
eq(stops(374, [.modifiers, .functions]), [0, 7, 14], "K4 seven a page: esc to F1, F2 to F8, F9 to F12")
eq(stops(374, [.modifiers, .arrows, .functions]), [0, 6, 13, 20], "K4 seven a page, both: the arrows whole, so six on the first")
eq(stops(438, [.modifiers, .functions]), [0, 8, 16], "K4 the Duo's cover, eight a page")
eq(stops(438, [.modifiers, .arrows]), [0, 6], "K4 the Duo's cover: esc to shift, then the arrows")
eq(stops(438, [.modifiers, .arrows, .functions]), [0, 6, 14], "K4 the Duo's cover, both: the arrows and F1 to F4 on the second")
eq(stops(520, [.modifiers, .arrows]), [0], "K4 a row that holds all ten: one page, nothing to slide")
let duo = Strip(rowWidth: 438, gap: gap, groups: [.modifiers, .arrows, .functions])
near(duo.rests[1], 6 * (duo.width(at: 0) + gap), "K4 the seventh cap, ←, at the leading edge")
near(duo.rests[1], 438 + gap, "K4 which is a whole row and a gap on", within: 1e-9)
near(duo.content, 3 * 438 + 2 * gap, "K4 the content: three rows and the gaps between them, the last one's empty room with it")
near(duo.maxScroll, duo.rests[2], "K4 and it slides to its last page, no further")
eq(duo.firsts, [.named(0), .arrow(0), .function(4)], "K4 each page's first cap: esc, ←, F5")

// MARK: K14 the arrows together

/// A row's pages by their caps' names, and the widths on each: Noah's mockup of 2026-12-25 ("I like your picks").
func drawn(_ s: Strip) -> [String] {
    let names = ["esc", "tab", "ctrl", "opt", "cmd", "shift"], arrows = ["←", "↓", "↑", "→"]
    return pages(s).map { page in
        page.map { i -> String in
            switch s.caps[i] {
            case .named(let k): return names[k]
            case .toggle(let t): return R.Copy.word(t)
            case .arrow(let k): return arrows[k]
            case .keyboard: return "Keyboard"
            case .spotlight: return "Spotlight"
            case .function(let k): return "F\(k + 1)"
            case .own: return "a key of a row of one's own, which none of these is"
            }
        }.joined(separator: " ") + String(format: ": %.1f", Double(s.width(at: page.lowerBound)))
    }
}
func phone(_ row: CGFloat, _ toggles: [R.Toggle] = [], arrows: Bool = true, f: Bool) -> [String] {
    drawn(Strip(rowWidth: row, gap: gap, groups: R.groups(toggles: toggles, arrowKeys: arrows, functionKeys: f)))
}
eq(phone(374, f: false), ["esc tab ctrl opt cmd shift: 55.7", "← ↓ ↑ →: 46.6"], "K14 an iPhone 17 Pro, Arrow Keys")
eq(phone(374, f: true), ["esc tab ctrl opt cmd shift: 55.7", "← ↓ ↑ → F1 F2 F3: 46.6", "F4 F5 F6 F7 F8 F9 F10: 46.6", "F11 F12: 46.6"], "K14 and Function Keys")
eq(phone(374, three, f: true), ["esc tab ctrl opt cmd shift Mic: 46.6", "Camera Flip ← ↓ ↑ → F1: 46.6", "F2 F3 F4 F5 F6 F7 F8: 46.6", "F9 F10 F11 F12: 46.6"],
   "K14 with everything on the arrows were together: as before")
eq(phone(438, f: false), ["esc tab ctrl opt cmd shift: 66.3", "← ↓ ↑ →: 47.8"], "K14 the Duo's cover, Arrow Keys")
eq(phone(438, f: true), ["esc tab ctrl opt cmd shift: 66.3", "← ↓ ↑ → F1 F2 F3 F4: 47.8", "F5 F6 F7 F8 F9 F10 F11 F12: 47.8"], "K14 and Function Keys: three pages, as before")
eq(phone(438, three, f: true), ["esc tab ctrl opt cmd shift Mic Camera: 47.8", "Flip ← ↓ ↑ → F1 F2 F3: 47.8", "F4 F5 F6 F7 F8 F9 F10 F11: 47.8", "F12: 47.8"],
   "K14 with everything on as before: Mic and Camera on the first page, Flip on the next, F12 alone on the last")
eq(phone(438, [.microphone], f: false), ["esc tab ctrl opt cmd shift Mic: 55.7", "← ↓ ↑ →: 47.8"], "K14 with Mic alone: Mic stays on the first page")
eq(phone(347, three, f: true), ["esc tab ctrl opt cmd shift: 51.2", "Mic Camera Flip: 110.3", "← ↓ ↑ → F1 F2: 51.2", "F3 F4 F5 F6 F7 F8: 51.2", "F9 F10 F11 F12: 51.2"],
   "K14 an SE or a mini with everything on: the page they leave is the second, and that one is filled")
eq(phone(438, three, arrows: false, f: true), ["esc tab ctrl opt cmd shift Mic Camera: 47.8", "Flip F1 F2 F3 F4 F5 F6 F7: 47.8", "F8 F9 F10 F11 F12: 47.8"],
   "K14 Arrow Keys off: the pages as they were")
func beside(_ row: CGFloat, spotlight: Bool, _ functions: Bool) -> [String] {
    drawn(R.Pinned(rowWidth: row, gap: gap, groups: R.halves(toggles: three, spotlight: spotlight, functionKeys: functions)).strip)
}
eq(beside(641, spotlight: true, true).map { String($0.split(separator: ":")[0]) },
   ["esc tab ctrl opt cmd shift Mic Camera Flip ← ↓ ↑ →", "Spotlight F1 F2 F3 F4 F5 F6 F7 F8 F9 F10 F11 F12"], "K14 the Duo's inner display as before")
eq(beside(716, spotlight: true, true).count, 2, "K14 an iPad mini's two pages as before")
eq(beside(572, spotlight: true, true).map { String($0.split(separator: ":")[0]) },
   ["esc tab ctrl opt cmd shift Mic Camera Flip", "← ↓ ↑ → Spotlight F1 F2 F3 F4 F5 F6 F7", "F8 F9 F10 F11 F12"], "K14 an iPad window 600 pt wide: together too")
// A page too short for the four runs on through them, and ends.
eq(Strip(rowWidth: 148, gap: gap, groups: [.modifiers, .arrows], least: 1, most: 3).stops, [0, 3, 6, 9], "K14 three caps a page: no page without an end")
eq(Strip(rowWidth: 200, gap: gap, groups: [.modifiers, .arrows, .functions], least: 1, most: 4).stops, [0, 4, 6, 10, 14, 18], "K14 four a page: the arrows a page of their own")

// MARK: K5 how a slide ends

let rests = duo.rests, page = rests[1]       // three pages, 446 pt each
/// A slide from `from`, let go `moved` pt from its rest, at `speed` pt a second: iOS carries a slide half a second's worth on.
func slide(_ from: Int, moved: CGFloat, speed: CGFloat = 0, _ rests: [CGFloat] = rests) -> Int {
    R.turned(page: from, scrolled: rests[from] + moved, to: rests[from] + moved + speed / 2, rests: rests)
}
near(R.turn, 1.0 / 3, "K5 a third of the way turns the page")
near(R.flick, 125, "K5 and a flick from 250 pt a second")
eq(slide(0, moved: 0), 0, "K5 a tap or a slide back to where it was: there")
eq(slide(0, moved: page / 3 - 0.5), 0, "K5 a drag short of a third of the way: back")
eq(slide(0, moved: page / 3 + 0.5), 1, "K5 past it: the next page")
eq(slide(0, moved: 60, speed: 100), 0, "K5 a short slow drag: back")
eq(slide(0, moved: 20, speed: 260), 1, "K5 a short flick: the next page")
eq(slide(0, moved: 20, speed: 240), 0, "K5 a little slower and as short: back")
for (from, on) in [(0, 1), (1, 2), (2, 2)] {
    eq([300, 1_000, 3_000, 10_000].map { slide(from, moved: 30, speed: $0) }, [on, on, on, on], "K5 a flick on from page \(from), slow to very hard")
}
for (from, back) in [(0, 0), (1, 0), (2, 1)] {
    eq([300, 1_000, 3_000, 10_000].map { slide(from, moved: -30, speed: -$0) }, [back, back, back, back], "K5 a flick back from page \(from)")
}
eq(slide(1, moved: -page / 3 + 0.5), 1, "K5 back, short of a third: stays")
eq(slide(1, moved: -page / 3 - 0.5), 0, "K5 back, past it: the page before")
eq(slide(0, moved: 300, speed: -1_000), 0, "K5 dragged on and flicked back: where it was")
eq(slide(1, moved: 300, speed: -5_000), 1, "K5 however hard: never the page before that")
eq(slide(1, moved: -300, speed: 2_000), 1, "K5 the same the other way")
// Between two pages: a finger on a row still going from page 0 to page 1.
eq(slide(1, moved: -0.6 * page, speed: 2_000), 1, "K5 caught on its way and flicked on: the page it was going to, not the one after")
eq(slide(1, moved: -0.6 * page, speed: -2_000), 0, "K5 and flicked back: the page it came from")
eq(slide(1, moved: -0.6 * page), 0, "K5 caught and let go early: back")
eq(slide(1, moved: -0.2 * page), 1, "K5 caught and let go late: on")
eq(slide(1, moved: 5, speed: 2_000), 2, "K5 arrived, and flicked on: the next")
eq(R.turned(page: 0, scrolled: 40, to: 90, rests: []), 0, "K5 a row with nowhere to rest: its start")
eq(R.turned(page: 7, scrolled: rests[2], to: rests[2], rests: rests), 2, "K5 a page the row has no more: its last")

// Noah's row (2026-12-25): the iPhone Duo's inner display upright, Mic, Camera, Flip, the Desktop streaming, Function Keys on. It
// had three dots, for esc, tab and F1 at the leading edge, and a flick went from esc to tab.
let his = R.Pinned(rowWidth: 641, gap: gap, groups: R.halves(toggles: three, spotlight: true, functionKeys: true)).strip
eq([his.count, his.whole], [26, 13], "K5 the inner display: twenty-six caps that slide, thirteen a page, Keyboard beside them")
eq(his.stops, [0, 13], "K5 two pages, two dots")
eq(Array(his.caps[..<13]), (0..<6).map(R.Cap.named) + [.toggle(.microphone), .toggle(.camera), .toggle(.flip)] + (0..<4).map(R.Cap.arrow),
   "K5 esc to shift, Mic, Camera, Flip, the arrows")
eq(Array(his.caps[13...]), [.spotlight] + (0..<12).map(R.Cap.function), "K5 then Spotlight and F1 to F12, no place empty")
eq([300, 1_000, 3_000, 10_000].map { his.firsts[slide(0, moved: 30, speed: $0, his.rests)] }, Array(repeating: .spotlight, count: 4),
   "K5 a flick from esc: Spotlight at the leading edge, never tab")

// MARK: K6 the fade, the dots, the page kept, right to left

for (i, rest) in rests.enumerated() {
    eq(R.moving(scrolled: rest, rests: rests), 0, "K6 on page \(i) nothing fades")
    eq(R.stop(scrolled: rest, rests: rests), i, "K6 the rest nearest to page \(i)'s")
}
near(R.fadeWidth, 12, "K6 the fade's width")
near(R.moving(scrolled: 6, rests: rests), 0.5, "K6 half faded 6 pt off a rest")
near(R.moving(scrolled: 12, rests: rests), 1, "K6 all of it 12 pt off")
near(R.moving(scrolled: 40, rests: rests), 1, "K6 and between two rests")
near(R.moving(scrolled: rests[2] + 6, rests: rests), 0.5, "K6 past the end (a bounce) as off any rest")
eq(R.stop(scrolled: 50, rests: []), 0, "K6 no rests: the first")
eq(R.moving(scrolled: 50, rests: []), 0, "K6 no rests: no fade")
var paging = R.Paging()
func at(_ x: CGFloat) -> Int { paging.moved(x, rests: rests); return paging.dot }
eq([at(0), at(40), at(page / 3 - 1), at(page / 3 + 1), at(page - 1)], [0, 0, 0, 1, 1], "K6 under a finger the dot is the page the row would go to, let go there")
eq([at(40), paging.page], [0, 0], "K6 and dragged back, the one it came from; the page has not turned")
paging.lifted(from: 0, to: 40 + 900, rests: rests)
eq([paging.dot, paging.page], [1, 1], "K6 flicked at 40 pt: the next page's dot at once")
eq([at(60), at(200), at(page - 20), at(page)], [1, 1, 1, 1], "K6 and all the way there")
check("K6 arrived, not gliding", !paging.gliding)
eq(at(page + page / 2), 2, "K6 the next slide's dot follows the finger again")
paging.lifted(from: page, to: page + page / 2, rests: rests)
eq(paging.page, 2, "K6 let go there, on")
eq(at(page + page / 2 + 9), 2, "K6 its dot")
paging.go(0, rests: rests)
eq([paging.page, paging.dot, at(700), at(300)], [0, 0, 0, 0], "K6 taken to a page (VoiceOver, a new width): that one's dot from the start")
paging.lifted(from: 700, to: -400, rests: rests)
eq([paging.page, paging.dot], [0, 0], "K6 caught on its way there and flicked on: that page")
paging.go(9, rests: rests)
eq(paging.page, 0, "K6 a page the row has not: it stays")
_ = at(0)
paging.go(0, rests: rests)
eq([paging.gliding ? 1 : 0, at(page / 2)], [0, 1], "K6 sent where it stands it is there, and the next finger's dot follows")
_ = at(0)
eq([at(rests[2] - 30), paging.page], [2, 0], "K6 taken two pages on by VoiceOver: the dot of where it is")
paging.lifted(from: rests[2], to: rests[2] - 900, rests: rests)
eq(paging.page, 1, "K6 and a flick back from there: the page before that one")
// The page with the cap that was first on screen, after a turn, a fold, another width, a switch in Settings.
let cover = Strip(rowWidth: 438, gap: gap, groups: R.groups(toggles: three, arrowKeys: true, functionKeys: true))
func kept(_ key: R.Cap, _ s: Strip) -> [R.Cap] { Array(s.caps[pages(s)[s.page(keeping: key)]]) }
eq(cover.stops, [0, 8, 16, 24], "K6 the cover with everything on: four pages of eight, F12 alone on the last")
eq(his.page(keeping: cover.firsts[2]), 1, "K6 F4 first on the cover: F1 to F12's page on the inner display")
eq(cover.page(keeping: .spotlight), 1, "K6 Spotlight first there, which the cover has not: the page with the next cap, F1")
check("K6 and F1 is on it", kept(.spotlight, cover).contains(.function(0)))
eq(cover.page(keeping: .keyboard), 0, "K6 a cap that never slides: the first page")
eq(Strip(rowWidth: 438, gap: gap, groups: [.modifiers, .arrows]).page(keeping: .function(5)), 1, "K6 Function Keys turned off from F6: the last page before them")
eq(Strip(rowWidth: 347, gap: gap, groups: [.modifiers, .arrows, .functions]).page(keeping: .toggle(.microphone)), 1, "K6 Mic gone: the arrows' page")
eq([R.Pages.page(of: .named(0)), R.Pages.page(of: .spotlight), R.Pages.page(of: .function(7))], [0, 0, 1], "K6 the halves' two pages the same")
eq(R.Pages.firsts.map(R.Pages.page), [0, 1], "K6 each begins with its own first cap")
eq(R.order.count, 27, "K6 the one order has every cap that slides")
for groups in combos + shared { for a: CGFloat in [292, 347, 374, 402, 438, 520] { for b: CGFloat in [292, 347, 374, 402, 438, 520] {
    let was = Strip(rowWidth: a, gap: gap, groups: groups), now = Strip(rowWidth: b, gap: gap, groups: groups)
    for first in was.firsts {
        if !kept(first, now).contains(first) { violated("the first cap not on the page kept", "\(first), \(a) to \(b), \(groups)") }
        if was.firsts[was.page(keeping: first)] != first { violated("back at the old width, another page", "\(first), \(a), \(groups)") }
    }
    for cap in was.caps {
        let i = was.caps.firstIndex(of: cap)!
        if !pages(was)[was.page(at: i)].contains(i) { violated("a cap on another page", "\(cap)") }
    }
} } }
settle("K6 every page kept from any width to any other, and back again")
eq(duo.page(at: 99), 2, "K6 past the end: the last page")
// Right to left: esc at the right end, each page one row further right.
eq(R.mirrored(100, content: duo.content, rowWidth: 438, rightToLeft: false), 100, "K6 left to right as it is")
near(R.mirrored(duo.maxScroll, content: duo.content, rowWidth: 438, rightToLeft: true), 0, "K6 right to left it starts at its right end")
near(R.mirrored(0, content: duo.content, rowWidth: 438, rightToLeft: true), rests[2], "K6 and ends at its left")
for x in rests { near(R.mirrored(R.mirrored(x, content: duo.content, rowWidth: 438, rightToLeft: true), content: duo.content, rowWidth: 438, rightToLeft: true), x, "K6 there and back") }

// MARK: K7 VoiceOver

eq(all.map(R.Copy.show), ["Show the modifier keys", "Show the arrow keys", "Show the function keys"], "K7 the actions' words (#293's)")
eq([[.microphone], [.camera, .flip], three, [.sound], [.microphone, .sound], [.sound, .camera, .flip], four].map { R.Copy.show(.toggles($0)) },
   ["Show the microphone key", "Show the camera keys", "Show the microphone and camera keys", "Show the sound key", "Show the microphone and sound keys",
    "Show the sound and camera keys", "Show the microphone, sound and camera keys"],
   "K7 and Mic's, Sound's, Camera's and Flip's")
eq([R.Group.tools(spotlight: true), .spotlight].map(R.Copy.show), ["Show the keyboard key", "Show the Spotlight key"], "K7 and the halves' last caps'")
/// The actions of `s`, for every group and on every page: an action for exactly the groups not all in view (F1 to F12: none from
/// F1's page on), which takes the row to another page, VoiceOver to a cap of the group in view there: its first, or, with that
/// one in view already, the first that is not.
func voiceOver(_ s: Strip, _ detail: String) {
    var first = 0
    for group in s.groups {
        let n = size(group)
        defer { first += n }
        for (i, stop) in s.stops.enumerated() {
            guard let reach = s.reach(group, from: i) else { violated("a group nowhere", "\(group) \(detail)"); continue }
            let here = pages(s)[i], inView = (first..<first + n).filter(here.contains)
            let offered = s.offered(page: i).contains(group)
            let want = group == .functions ? here.upperBound <= first : inView.count < n
            if offered != want { violated("an action too many or too few", "\(group) at \(stop): \(offered) \(detail)") }
            guard s.stops.indices.contains(reach.page) else { violated("the action takes the row where it never rests", "\(group): \(reach) \(detail)"); continue }
            if !pages(s)[reach.page].contains(reach.cap) { violated("VoiceOver on a cap out of view", "\(group): \(reach) \(detail)") }
            if offered, reach.page == i { violated("an action that goes nowhere", "\(group) at \(stop) \(detail)") }
            let rest = inView.first == first ? (first..<first + n).first { $0 >= here.upperBound } ?? first : first
            if reach.cap != rest { violated("VoiceOver on another cap", "\(group) at \(stop): \(reach), want \(rest) \(detail)") }
        }
    }
}
for groups in combos + shared {
    for row: CGFloat in [292, 347, 374, 438] {
        voiceOver(Strip(rowWidth: row, gap: gap, groups: groups), "of \(groups), \(row)")
        let s = Strip(rowWidth: row, gap: gap, groups: groups)
        for group in all + [.toggles(both), .tools(spotlight: true), .spotlight] where !groups.contains(group) && s.reach(group, from: 0) != nil {
            violated("a group the row has not", "\(group) of \(groups)")
        }
    }
}
settle("K7 each group's action takes the row to a page with more of that group, and VoiceOver to its first cap there")
eq(duo.offered(page: 0), [.arrows, .functions], "K7 at the start of the cover's row: the arrows and the function keys")
eq(duo.offered(page: 1), [.modifiers], "K7 on the page with the arrows and F1: the modifiers alone")
eq(duo.offered(page: 2), [.modifiers, .arrows], "K7 at the last F keys: the modifiers and the arrows")
eq([duo.reach(.arrows, from: 0)!.cap, duo.reach(.arrows, from: 1)!.cap, duo.reach(.functions, from: 0)!.cap], [6, 6, 10], "K7 to ←, there still, to F1")
eq([cover.offered(page: 0), cover.offered(page: 1)], [[.toggles(three), .arrows, .functions], [.modifiers, .toggles(three)]], "K7 the toggles, cut after Camera: from either page")
eq([cover.reach(.toggles(three), from: 0)!.cap, cover.reach(.toggles(three), from: 1)!.cap], [8, 6], "K7 to Flip, back to Mic")
eq(Strip(rowWidth: 520, gap: gap, groups: [.modifiers]).offered(page: 0), [], "K7 the six alone: nowhere else to go")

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
eq(stops(438, [.modifiers, .toggles(both), .arrows, .functions]), [0, 8, 16], "K11 the Duo's cover, all of them: Mic and Camera first in view, the arrows one slide on")
eq(stops(374, [.modifiers, .toggles(both), .arrows, .functions]), [0, 7, 14, 21], "K11 seven a page: Camera and the arrows on the second")
eq(stops(347, [.modifiers, .toggles(both), .arrows, .functions]), [0, 6, 12, 18], "K11 six a page: Mic, Camera and the arrows, a page of their own")
eq(stops(374, [.modifiers, .toggles(both)]), [0, 7], "K11 seven a page, no other keys: Camera alone on the second")
eq(stops(374, [.modifiers, .toggles([.microphone])]), [0], "K11 and Mic alone fits")
eq(stops(347, [.modifiers, .toggles(both), .functions]), [0, 6, 12, 18], "K11 six a page with F1 to F12")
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
eq(inner.stops, [0, 13], "K11 then Spotlight and F1 to F12, all in view")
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
eq(pinned(996, three, spotlight: true, true).stops, [0, 14], "K11 with F1 to F12: those one slide on, all at once, F1 first")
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
eq(pinned(572, three, spotlight: true, false).stops, [0, 9], "K11 an iPad window's narrowest, twelve a page: the arrows and Spotlight on the second")
eq(pinned(641, three, spotlight: true, false).stops, [0, 13], "K11 the inner display without F1 to F12: Spotlight alone on the second page")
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
    if s.stops != paged(want, s.groups).map({ $0[0] }) { violated("not whole pages", "\(s.stops) \(at)") }
    together(s, at)
    if (f ? 3 : 2) < s.stops.count { violated("more pages than groups to show", "\(s.stops) \(at)") }
    voiceOver(s, at)
} } } }
settle("K11, K14 \(halvesRows) of the halves' rows from 572 to 1,400 pt: whole caps at every rest, every arrow in the first view from the Duo's 641 pt up, Keyboard always there")

// MARK: K12 Flip

eq(R.toggles(microphone: true, camera: true), three, "K12 Mic, Camera, then Flip, Share Camera on or off: no tap changes the row")
eq(R.toggles(microphone: false, camera: true), [.camera, .flip], "K12 without Mic, right beside Camera")
eq(three.map { R.live($0, sharing: false) }, [true, true, false], "K12 Share Camera off: Flip alone is grey")
eq(three.map { R.live($0, sharing: true) }, [true, true, true], "K12 on: all three take a tap")
eq(R.Copy.flipWaits, "Turn on Share Camera to switch cameras.", "K12 what VoiceOver says of it while grey")
eq(stops(438, [.modifiers, .toggles(three)]), [0, 8], "K12 the Duo's cover: Mic and Camera in view, Flip one slide on (nine would be 41.6 pt each)")
eq(stops(438, [.modifiers, .toggles(three), .arrows, .functions]), [0, 8, 16, 24], "K12 the Duo's cover, all of them: Flip beside the arrows")
eq(stops(438, [.modifiers, .toggles([.camera, .flip])]), [0], "K12 the Duo's cover without Mic: Camera and Flip, nothing to slide")
eq(stops(374, [.modifiers, .toggles(three)]), [0, 7], "K12 seven a page: Camera and Flip one slide on")
eq(stops(374, [.modifiers, .toggles(three), .arrows, .functions]), [0, 7, 14, 21], "K12 seven a page: Mic beside shift, Camera, Flip and the arrows one slide on")
eq(stops(347, [.modifiers, .toggles(three)]), [0, 6], "K12 six a page: these three on the second")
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
eq(innerSound.stops, [0, 14], "K14 Spotlight first on the next page")
eq(pinned(641, four, spotlight: true, true).stops, [0, 14], "K14 with F1 to F12 too: they and Spotlight on the second page")
eq(phone(466, R.groups(toggles: four, arrowKeys: true, functionKeys: true)).stops, [0, 9, 18], "K14 the cover with everything on: nine a page, Flip and the arrows on the second")
eq(pinned(641, [.sound], spotlight: true, false).still, true, "K14 Sound alone, as nearly everyone has it: all in view, standing still")
near(pinned(641, [.sound], spotlight: true, false).capWidth, 44, "K14 44 pt each with Spotlight")
near(pinned(641, [.sound], spotlight: false, false).capWidth, (641 - 11 * 8) / 12, "K14 46.1 without")

// MARK: K8 the halves' two pages

for row: CGFloat in [472, 641, 716, 996] {
    let pages = R.Pages(rowWidth: row, gap: gap)
    eq(pages.rests, [0, row + gap], "K8 a row of \(row) pt: its own caps, then F1 to F12 a whole page on")
    eq(R.turned(page: 0, scrolled: row * 0.4, to: row * 0.4, rests: pages.rests), 1, "K8 a slide to F1 to F12")
    eq(R.turned(page: 0, scrolled: 20, to: 170, rests: pages.rests), 1, "K8 a flick, however wide the row")
    eq(R.turned(page: 1, scrolled: row * 0.5, to: row * 0.5, rests: pages.rests), 0, "K8 and back")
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
eq([R.wordAir, R.wordShrink], [3, 0.75], "K13 3 pt of air beside a word, which shrinks to 0.75 at the most")
for window: CGFloat in [600, 669, 744, 834] { for toggles in [three, four] {
    for spotlight in [false, true] {
        let cap = pinned(window - 28, toggles, spotlight: spotlight, true).capWidth
        check("K13 Camera whole in a cap of \(cap) with its air", (R.wordShrink > 0.75 ? 32.5 : 30.6) <= cap - 2 * R.wordAir)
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
    together(s, detail)
    // A slide: on a page, or on the way to it; let go anywhere, at any speed. It ends at most one page from that one, never
    // further that way than the next page, on the side the flick or the drag went to.
    let here = rng.below(s.rests.count), full = s.rowWidth + s.gap
    let lift = s.rests[here] + (rng.unit() * 2 - 1) * full, speed = rng.below(2) == 0 ? 0 : (rng.unit() * 2 - 1) * 4_000
    let to = lift + speed / 2
    let there = R.turned(page: here, scrolled: lift, to: to, rests: s.rests)
    let how = detail + " page \(here), let go at \(lift), \(speed) pt/s: \(there)"
    guard s.rests.indices.contains(there) else { violated("a slide ends off a page", how); continue }
    if abs(there - here) > 1 { violated("a slide past a page", how) }
    let off = lift - s.rests[here]
    var want = here
    if abs(speed) >= 250 { if off * speed >= 0 { want = here + (speed > 0 ? 1 : -1) } }
    else if abs(off + speed / 2) >= full / 3 { want = here + (off + speed / 2 > 0 ? 1 : -1) }
    want = min(max(0, want), s.rests.count - 1)
    if abs(abs(off + speed / 2) - full / 3) > 0.01, abs(abs(speed) - 250) > 0.01, there != want { violated("not the page the slide was for", how + ", want \(want)") }
    if there == here { kept += 1 } else { turned += 1 }
    if cut(s, s.rests[there]).isEmpty == false { violated("a cap cut after a slide", how) }
}
settle("K10 20,000 random rows and slides (\(turned) turned, \(kept) did not) against the model", also: turned > 5_000 && kept > 2_000)
let none = Strip(rowWidth: 0, gap: 8, groups: [.modifiers, .functions])
eq(none.capWidth, 0, "K10 a row of no width (before layout): caps of no width")
check("K10 a row of no width: rests that count", none.rests.count == none.stops.count && none.rests.allSatisfy { $0.isFinite && $0 >= 0 })
eq(Strip(rowWidth: 2_000, gap: 8, groups: [.modifiers, .arrows, .functions]).stops, [0], "K10 a row that holds all twenty-two: one rest")
near(Strip(rowWidth: 2_000, gap: 8, groups: [.modifiers, .arrows, .functions]).capWidth, (2_000 - 21 * 8) / 22, "K10 and they fill it")

print("\(passes) passed, \(fails) failed")
exit(fails == 0 ? 0 : 1)
