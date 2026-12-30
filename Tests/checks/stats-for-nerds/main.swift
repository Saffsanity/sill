import Foundation
import CoreGraphics

// Stats for Nerds (iOSClient/StatsForNerds.swift, docs/stats-plan.md) on its own: where the overlay sits in every pose
// and size and never over what it keeps off nor off its area; what the Copy button puts on the pasteboard and what it
// provably leaves out; what an older Mac shows; the ask's table; the words' numbers.

var checks = 0, failures = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String) {
    checks += 1
    if !ok { failures += 1; print("FAIL \(what())") }
}

typealias S = StatsForNerds
let inset = S.inset, gap = S.gap

// MARK: The ask

check(S.ask(hostSends: true, switchOn: true, asked: false) == (true, .subscribe), "on with a Mac that sends: subscribe")
check(S.ask(hostSends: true, switchOn: true, asked: true) == (true, .none), "asked already: nothing again")
check(S.ask(hostSends: true, switchOn: false, asked: true) == (false, .stop), "off after an ask: stop")
check(S.ask(hostSends: true, switchOn: false, asked: false) == (false, .none), "off, never asked: nothing")
check(S.ask(hostSends: false, switchOn: true, asked: false) == (false, .none), "an older Mac: never asked")
check(S.ask(hostSends: false, switchOn: true, asked: true) == (false, .none), "a Mac that stopped saying it: forgotten, no stop it would not read")
check(S.ask(hostSends: false, switchOn: false, asked: true) == (false, .none), "neither: forgotten")
check(S.size(nil) == .compact && S.size("full") == .full && S.size("compact") == .compact && S.size("FULL") == .compact
      && S.size("") == .compact, "the size: the strip unless \"full\"")
check(S.defaultOn == false, "off unless turned on")

// MARK: Placement

/// Every way a result can be wrong, or nil when it is right.
func wrong(_ r: CGRect?, wanted: CGSize, minHeight: CGFloat, minWidth: CGFloat, area: CGRect, keepOff: [CGRect]) -> String? {
    guard let r else { return nil }
    let usable = area.insetBy(dx: inset, dy: inset)
    let e: CGFloat = 0.0001
    if r.minX < usable.minX - e || r.minY < usable.minY - e || r.maxX > usable.maxX + e || r.maxY > usable.maxY + e {
        return "off its area: \(r) in \(usable)"
    }
    if r.width > wanted.width + e || r.height > wanted.height + e { return "larger than wanted: \(r) for \(wanted)" }
    if r.height < minHeight - e || r.width < minWidth - e { return "smaller than allowed: \(r)" }
    for k in keepOff where !k.isEmpty {
        if r.intersects(k.insetBy(dx: -gap + e, dy: -gap + e)) { return "over (or within the gap of) \(k): \(r)" }
    }
    return nil
}

/// The four corners at their smallest: is any free? (An oracle independent of `place`'s column walk.)
func anyCornerFree(wanted: CGSize, minHeight: CGFloat, minWidth: CGFloat, area: CGRect, keepOff: [CGRect]) -> Bool {
    let usable = area.insetBy(dx: inset, dy: inset)
    guard usable.width > 0, usable.height > 0 else { return false }
    let w = min(wanted.width, usable.width)
    guard w >= minWidth, w > 0, minHeight <= usable.height else { return false }
    let h = max(minHeight, 0.001)
    for (x, y) in [(usable.minX, usable.minY), (usable.maxX - w, usable.minY), (usable.minX, usable.maxY - h), (usable.maxX - w, usable.maxY - h)] {
        let r = CGRect(x: x, y: y, width: w, height: h)
        if !keepOff.contains(where: { !$0.isEmpty && r.intersects($0.insetBy(dx: -gap, dy: -gap)) }) { return true }
    }
    return false
}

/// The best free band (the tallest, up to what is wanted; then the highest; then the leftmost), in a column at the
/// area's edges or middle or just beside a rectangle (either side), starting at the top or at a rectangle's bottom
/// (widened by the gap); nil when none is free. (An oracle of its own: more columns than `place` tries, every start,
/// each height measured from the rectangles themselves.)
func bestBand(wanted: CGSize, minHeight: CGFloat, minWidth: CGFloat, area: CGRect, keepOff: [CGRect]) -> CGRect? {
    let usable = area.insetBy(dx: inset, dy: inset)
    guard usable.width > 0, usable.height > 0 else { return nil }
    let w = min(wanted.width, usable.width)
    guard w >= minWidth, w > 0, minHeight <= usable.height else { return nil }
    let h = max(minHeight, 0.001)
    let real = keepOff.filter { !$0.isEmpty }
    let xs = [usable.minX, usable.maxX - w, usable.midX - w / 2] + real.flatMap { [$0.maxX + gap, $0.minX - gap - w] }
    var best: CGRect?
    for x in xs where x >= usable.minX && x + w <= usable.maxX {
        for y in [usable.minY] + real.map({ $0.maxY + gap }) where y >= usable.minY && y + h <= usable.maxY + 0.0001 {
            let r = CGRect(x: x, y: y, width: w, height: h)
            // A hair inside, so that a rectangle exactly the gap away (rounding either way) does not count as over.
            if real.contains(where: { r.insetBy(dx: 0.0001, dy: 0.0001).intersects($0.insetBy(dx: -gap, dy: -gap)) }) { continue }
            // As tall as it goes: down to the first rectangle across its column below it, or the area's foot.
            var foot = usable.maxY
            for k in real where k.minX - gap < x + w - 0.0001 && k.maxX + gap > x + 0.0001 && k.minY - gap >= y - 0.0001 { foot = min(foot, k.minY - gap) }
            let got = CGRect(x: x, y: y, width: w, height: min(wanted.height, foot - y))
            if let b = best {
                let e: CGFloat = 0.0001
                let taller = got.height > b.height + e, same = abs(got.height - b.height) <= e
                let higher = got.minY < b.minY - e, level = abs(got.minY - b.minY) <= e
                guard taller || (same && (higher || (level && got.minX < b.minX - e))) else { continue }
            }
            best = got
        }
    }
    return best
}

/// A corner or, where none is, a band: is any free?
func anyPlaceFree(wanted: CGSize, minHeight: CGFloat, minWidth: CGFloat, area: CGRect, keepOff: [CGRect]) -> Bool {
    anyCornerFree(wanted: wanted, minHeight: minHeight, minWidth: minWidth, area: area, keepOff: keepOff)
        || bestBand(wanted: wanted, minHeight: minHeight, minWidth: minWidth, area: area, keepOff: keepOff) != nil
}

/// Is `r` at one of the four corners of `area`'s usable part?
func atCorner(_ r: CGRect, area: CGRect) -> Bool {
    let usable = area.insetBy(dx: inset, dy: inset), e: CGFloat = 0.0001
    let side = abs(r.minX - usable.minX) < e || abs(r.maxX - usable.maxX) < e
    return side && (abs(r.minY - usable.minY) < e || abs(r.maxY - usable.maxY) < e)
}

// The poses, each with the picture's area as the stream screen measures it (points, inside the safe area) and what
// main keeps off there; the drafts' rectangles (the Duo cover's camera pill, a touch controller's controls, the Unlock
// button) as they would add them.
struct Pose { let name: String; let area: CGRect; let keepOff: [CGRect] }
let strip = CGSize(width: 236, height: 22)
let panel = CGSize(width: 300, height: 420)
let poses: [Pose] = [
    Pose(name: "iPhone upright", area: CGRect(x: 0, y: 59, width: 393, height: 246), keepOff: []),
    Pose(name: "iPhone upright, recording light", area: CGRect(x: 0, y: 59, width: 393, height: 246),
         keepOff: [CGRect(x: 10, y: 69, width: 120, height: 24)]),
    Pose(name: "iPhone upright, link line", area: CGRect(x: 0, y: 59, width: 393, height: 246),
         keepOff: [CGRect(x: 16, y: 67, width: 361, height: 34)]),
    Pose(name: "iPhone sideways", area: CGRect(x: 59, y: 48, width: 734, height: 324), keepOff: []),
    Pose(name: "iPhone sideways, chip top right", area: CGRect(x: 59, y: 48, width: 734, height: 324),
         keepOff: [CGRect(x: 500, y: 56, width: 285, height: 40)]),
    Pose(name: "Duo closed upright", area: CGRect(x: 0, y: 96, width: 466, height: 291), keepOff: []),
    Pose(name: "Duo closed upright, the camera's pill (#566)", area: CGRect(x: 0, y: 96, width: 466, height: 291),
         keepOff: [CGRect(x: 168, y: 96, width: 130, height: 34)]),
    Pose(name: "Duo closed sideways", area: CGRect(x: 84, y: 44, width: 594, height: 422), keepOff: []),
    Pose(name: "Duo closed sideways, the camera's column (#566)", area: CGRect(x: 84, y: 44, width: 594, height: 422),
         keepOff: [CGRect(x: 84, y: 44, width: 40, height: 422)]),
    Pose(name: "Duo book", area: CGRect(x: 0, y: 56, width: 951, height: 613), keepOff: []),
    Pose(name: "Duo laptop", area: CGRect(x: 0, y: 24, width: 669, height: 418), keepOff: [CGRect(x: 560, y: 400, width: 100, height: 36)]),
    Pose(name: "Duo open flat upright", area: CGRect(x: 0, y: 24, width: 669, height: 418), keepOff: []),
    Pose(name: "iPad", area: CGRect(x: 0, y: 74, width: 1032, height: 1258), keepOff: []),
    Pose(name: "iPad, the touch controller (#548)", area: CGRect(x: 0, y: 74, width: 1032, height: 1258),
         keepOff: [CGRect(x: 20, y: 90, width: 160, height: 60), CGRect(x: 852, y: 90, width: 160, height: 60),
                   CGRect(x: 40, y: 1000, width: 260, height: 260), CGRect(x: 732, y: 1000, width: 260, height: 260)]),
    Pose(name: "Full Screen, iPhone sideways", area: CGRect(x: 59, y: 0, width: 734, height: 372), keepOff: [CGRect(x: 77, y: 160, width: 300, height: 52)]),
    Pose(name: "Full Screen, Unlock button (#553)", area: CGRect(x: 0, y: 0, width: 951, height: 669),
         keepOff: [CGRect(x: 395, y: 310, width: 160, height: 50)]),
]
for pose in poses {
    for (size, minH, minW, label) in [(strip, strip.height, CGFloat(140), "strip"), (panel, CGFloat(120), CGFloat(220), "panel")] {
        let r = S.place(wanted: size, minHeight: minH, minWidth: min(minW, size.width), area: pose.area, keepOff: pose.keepOff)
        if let why = wrong(r, wanted: size, minHeight: minH, minWidth: min(minW, size.width), area: pose.area, keepOff: pose.keepOff) {
            check(false, "\(pose.name), the \(label): \(why)")
        } else if label == "strip" {
            check(r != nil, "\(pose.name): the strip has a place")
        } else {
            // The panel where a corner, or else a band, has 120 points for it; elsewhere none.
            check((r != nil) == anyPlaceFree(wanted: size, minHeight: minH, minWidth: min(minW, size.width), area: pose.area, keepOff: pose.keepOff),
                  "\(pose.name): the panel has a place exactly when a corner or a band is free")
            check(r != nil, "\(pose.name): the panel has a place")
        }
        if let r, anyCornerFree(wanted: size, minHeight: minH, minWidth: min(minW, size.width), area: pose.area, keepOff: pose.keepOff) {
            check(atCorner(r, area: pose.area), "\(pose.name), the \(label): a corner while one is free: \(r)")
        }
    }
}
// By hand: the first corner free, top left when nothing is there.
let phone = CGRect(x: 0, y: 59, width: 393, height: 246)
check(S.place(wanted: strip, minHeight: 22, minWidth: 140, area: phone, keepOff: []) == CGRect(x: 8, y: 67, width: 236, height: 22),
      "top left, inside by 8: \(String(describing: S.place(wanted: strip, minHeight: 22, minWidth: 140, area: phone, keepOff: [])))")
let light = CGRect(x: 10, y: 69, width: 120, height: 24)
check(S.place(wanted: strip, minHeight: 22, minWidth: 140, area: phone, keepOff: [light]) == CGRect(x: 149, y: 67, width: 236, height: 22),
      "the recording light at the top left: top right")
let wholeTop = CGRect(x: 0, y: 59, width: 393, height: 40)
check(S.place(wanted: strip, minHeight: 22, minWidth: 140, area: phone, keepOff: [wholeTop]) == CGRect(x: 8, y: 275, width: 236, height: 22),
      "the top taken across: bottom left")
let panelPhone = S.place(wanted: panel, minHeight: 120, minWidth: 220, area: phone, keepOff: [])
check(panelPhone == CGRect(x: 8, y: 67, width: 300, height: 230), "the panel upright on an iPhone: the picture's height less the insets, scrolling: \(String(describing: panelPhone))")
let below = CGRect(x: 0, y: 200, width: 393, height: 10)
let cut = S.place(wanted: panel, minHeight: 120, minWidth: 220, area: phone, keepOff: [below])
check(cut == CGRect(x: 8, y: 67, width: 300, height: 129), "a rectangle below: the panel stops the gap above it: \(String(describing: cut))")
let tooLow = CGRect(x: 0, y: 170, width: 393, height: 10)
check(S.place(wanted: panel, minHeight: 120, minWidth: 220, area: phone, keepOff: [tooLow]) == nil,
      "no corner with 120 points: none (the strip then)")
check(S.place(wanted: strip, minHeight: 22, minWidth: 140, area: phone, keepOff: [phone]) == nil, "everything kept off: none")
check(S.place(wanted: strip, minHeight: 22, minWidth: 140, area: CGRect(x: 0, y: 0, width: 100, height: 300), keepOff: []) == nil,
      "an area narrower than the least width: none")
let narrow = S.place(wanted: strip, minHeight: 22, minWidth: 140, area: CGRect(x: 0, y: 0, width: 200, height: 300), keepOff: [])
check(narrow == CGRect(x: 8, y: 8, width: 184, height: 22), "narrower than wanted: the area's width less the insets")
check(S.place(wanted: strip, minHeight: 22, minWidth: 140, area: CGRect(x: 0, y: 0, width: 400, height: 30), keepOff: []) == nil,
      "an area too short: none")
check(S.place(wanted: strip, minHeight: 22, minWidth: 140, area: .null, keepOff: []) == nil, "no area: none")
check(S.place(wanted: .zero, minHeight: 0, minWidth: 0, area: phone, keepOff: []) == nil, "nothing wanted: none")
// A keep-off outside the area, or empty, changes nothing.
check(S.place(wanted: strip, minHeight: 22, minWidth: 140, area: phone, keepOff: [CGRect(x: 0, y: 0, width: 393, height: 59), .zero, .null])
      == CGRect(x: 8, y: 67, width: 236, height: 22), "the bar above the area and empty rectangles: top left still")
// A view of no size (one that reports its frame while it draws nothing) keeps nothing off.
check(S.place(wanted: strip, minHeight: 22, minWidth: 140, area: phone, keepOff: [CGRect(x: 20, y: 70, width: 0, height: 30), CGRect(x: 30, y: 72, width: 40, height: 0)])
      == CGRect(x: 8, y: 67, width: 236, height: 22), "an empty rectangle in the corner: top left still")
// A rectangle reaching above the area into its top corner blocks it; one reaching below the bottom, the bottom corner.
check(S.place(wanted: strip, minHeight: 22, minWidth: 140, area: phone, keepOff: [CGRect(x: 0, y: 0, width: 60, height: 70)])?.minX == 149,
      "a rectangle from above over the top left: top right")
let bothTop = [CGRect(x: 0, y: 0, width: 393, height: 70)]
check(S.place(wanted: strip, minHeight: 22, minWidth: 140, area: phone, keepOff: bothTop + [CGRect(x: 0, y: 290, width: 60, height: 100)])
      == CGRect(x: 149, y: 275, width: 236, height: 22), "the top taken and a rectangle from below over the bottom left: bottom right")
// Exactly at the gap: allowed; a hair inside: not.
let edge = CGRect(x: 8 + 236 + gap, y: 67, width: 20, height: 20)
check(S.place(wanted: strip, minHeight: 22, minWidth: 140, area: phone, keepOff: [edge])?.origin == CGPoint(x: 8, y: 67), "a rectangle the gap away: top left")
let hair = CGRect(x: 8 + 236 + gap - 0.5, y: 67, width: 20, height: 20)
check(S.place(wanted: strip, minHeight: 22, minWidth: 140, area: phone, keepOff: [hair])?.origin != CGPoint(x: 8, y: 67), "half a point inside the gap: elsewhere")

// 50,000 random areas, sizes and rectangles: never wrong, and nil only when no corner is free.
var rng = SystemRandomNumberGenerator()
/// On a grid of 1/64 point, which sums exactly: two edges are the same or clearly apart, never a hair (less than the
/// oracles' 0.0001) apart, where `place` and an oracle may each be right in its own way. Off the grid that failed a run now
/// and then (2026-12-22: a rectangle's gap reached 0.00004 into the right corner's column; `place` kept it, the oracle not).
func r(_ a: CGFloat, _ b: CGFloat) -> CGFloat { min(b, max(a, (CGFloat.random(in: a...b, using: &rng) * 64).rounded() / 64)) }
var placed = 0, none = 0, banded = 0
for i in 0..<50_000 {
    let area = CGRect(x: r(0, 200), y: r(0, 200), width: r(0, 1400), height: r(0, 1400))
    let wanted = Bool.random(using: &rng) ? CGSize(width: r(1, 400), height: r(10, 40)) : CGSize(width: r(150, 400), height: r(50, 900))
    let minH = min(wanted.height, r(1, 200)), minW = min(wanted.width, r(0, 300))
    let keep = (0..<Int.random(in: 0...6, using: &rng)).map { _ in
        CGRect(x: area.minX + r(-50, area.width + 50), y: area.minY + r(-50, area.height + 50), width: r(0, 300), height: r(0, 300))
    }
    let got = S.place(wanted: wanted, minHeight: minH, minWidth: minW, area: area, keepOff: keep)
    if let why = wrong(got, wanted: wanted, minHeight: minH, minWidth: minW, area: area, keepOff: keep) {
        check(false, "random \(i): \(why) (area \(area), wanted \(wanted), keep \(keep))"); break
    }
    if got == nil {
        none += 1
        if anyPlaceFree(wanted: wanted, minHeight: minH, minWidth: minW, area: area, keepOff: keep) {
            check(false, "random \(i): none, but a corner or a band is free (area \(area), wanted \(wanted), min \(minH)×\(minW), keep \(keep))"); break
        }
    } else {
        placed += 1
        if let got, anyCornerFree(wanted: wanted, minHeight: minH, minWidth: minW, area: area, keepOff: keep), !atCorner(got, area: area) {
            check(false, "random \(i): a band while a corner is free: \(got) (area \(area), wanted \(wanted), keep \(keep))"); break
        }
        if !atCorner(got!, area: area) {
            banded += 1
            let top = bestBand(wanted: wanted, minHeight: minH, minWidth: minW, area: area, keepOff: keep)
            if let top, abs(top.minY - got!.minY) > 0.0001 || abs(top.minX - got!.minX) > 0.0001 || abs(top.height - got!.height) > 0.0001 {
                check(false, "random \(i): not the best band: \(got!) for \(top) (area \(area), wanted \(wanted), keep \(keep))"); break
            }
        }
    }
}
check(placed > 10_000 && none > 1_000, "the random cases place some and refuse some: \(placed) placed, \(none) not")
check(banded > 100, "the random cases reach the bands: \(banded)")

// The touch controller (#548) as TouchPadLayout lays it out (arrangement A, each control's touch rectangle, taken from
// TouchPadLayout.controls at these sizes on 2026-12-21: L, D-pad, R, A, B, X, Y, LT, LB, RT, RB, View, Menu): no corner is
// free for the panel; the strip and the panel go to the best free band (the tallest, then the highest, then the leftmost:
// beside the triggers, under View and Menu, beside the D-pad; on an iPad the strip's bottom left corner, beside the
// stick, is free), the panel at 120 points or else 88.
struct Controller { let name: String; let area: CGRect; let keepOff: [CGRect]; let strip: CGRect; let panel: CGRect }
let controllers: [Controller] = [
    Controller(name: "iPhone sideways", area: CGRect(x: 59, y: 48, width: 734, height: 324), keepOff: [
        CGRect(x: 236, y: 224, width: 133, height: 133), CGRect(x: 75, y: 148, width: 113, height: 113), CGRect(x: 483, y: 224, width: 133, height: 133),
        CGRect(x: 652, y: 230, width: 67, height: 67), CGRect(x: 711, y: 171, width: 67, height: 67), CGRect(x: 593, y: 171, width: 67, height: 67),
        CGRect(x: 652, y: 112, width: 67, height: 67), CGRect(x: 71, y: 59, width: 93, height: 53), CGRect(x: 165, y: 59, width: 93, height: 53),
        CGRect(x: 689, y: 59, width: 93, height: 53), CGRect(x: 595, y: 59, width: 93, height: 53), CGRect(x: 358, y: 60, width: 53, height: 53),
        CGRect(x: 442, y: 60, width: 53, height: 53)],
        strip: CGRect(x: 67, y: 116, width: 236, height: 22), panel: CGRect(x: 192, y: 117, width: 300, height: 103)),
    Controller(name: "Duo closed sideways", area: CGRect(x: 84, y: 44, width: 594, height: 422), keepOff: [
        CGRect(x: 216, y: 318, width: 133, height: 133), CGRect(x: 100, y: 196, width: 113, height: 113), CGRect(x: 413, y: 318, width: 133, height: 133),
        CGRect(x: 537, y: 278, width: 67, height: 67), CGRect(x: 596, y: 219, width: 67, height: 67), CGRect(x: 478, y: 219, width: 67, height: 67),
        CGRect(x: 537, y: 160, width: 67, height: 67), CGRect(x: 96, y: 55, width: 93, height: 53), CGRect(x: 96, y: 107, width: 93, height: 53),
        CGRect(x: 574, y: 55, width: 93, height: 53), CGRect(x: 574, y: 107, width: 93, height: 53), CGRect(x: 313, y: 56, width: 53, height: 53),
        CGRect(x: 397, y: 56, width: 53, height: 53)],
        strip: CGRect(x: 193, y: 113, width: 236, height: 22), panel: CGRect(x: 217, y: 113, width: 300, height: 102)),
    // The book pose: the fold's band down the middle kept off too (StreamScreen adds it).
    Controller(name: "Duo book", area: CGRect(x: 0, y: 56, width: 951, height: 613), keepOff: [
        CGRect(x: 198, y: 521, width: 133, height: 133), CGRect(x: 16, y: 294, width: 113, height: 113), CGRect(x: 620, y: 521, width: 133, height: 133),
        CGRect(x: 810, y: 376, width: 67, height: 67), CGRect(x: 869, y: 317, width: 67, height: 67), CGRect(x: 751, y: 317, width: 67, height: 67),
        CGRect(x: 810, y: 258, width: 67, height: 67), CGRect(x: 12, y: 67, width: 93, height: 53), CGRect(x: 12, y: 119, width: 93, height: 53),
        CGRect(x: 847, y: 67, width: 93, height: 53), CGRect(x: 847, y: 119, width: 93, height: 53), CGRect(x: 411, y: 68, width: 53, height: 53),
        CGRect(x: 488, y: 68, width: 53, height: 53), CGRect(x: 455, y: 0, width: 41, height: 669)],
        strip: CGRect(x: 109, y: 64, width: 236, height: 22), panel: CGRect(x: 133, y: 125, width: 300, height: 392)),
    Controller(name: "iPad sideways", area: CGRect(x: 0, y: 74, width: 1366, height: 950), keepOff: [
        CGRect(x: 310, y: 876, width: 133, height: 133), CGRect(x: 16, y: 474, width: 113, height: 113), CGRect(x: 923, y: 876, width: 133, height: 133),
        CGRect(x: 1225, y: 556, width: 67, height: 67), CGRect(x: 1284, y: 497, width: 67, height: 67), CGRect(x: 1166, y: 497, width: 67, height: 67),
        CGRect(x: 1225, y: 438, width: 67, height: 67), CGRect(x: 12, y: 85, width: 93, height: 53), CGRect(x: 12, y: 137, width: 93, height: 53),
        CGRect(x: 1262, y: 85, width: 93, height: 53), CGRect(x: 1262, y: 137, width: 93, height: 53), CGRect(x: 615, y: 86, width: 53, height: 53),
        CGRect(x: 699, y: 86, width: 53, height: 53)],
        strip: CGRect(x: 8, y: 994, width: 236, height: 22), panel: CGRect(x: 133, y: 82, width: 300, height: 420)),
]
for c in controllers {
    let tall = CGSize(width: 300, height: 420)
    check(!anyCornerFree(wanted: tall, minHeight: S.panelTight, minWidth: 220, area: c.area, keepOff: c.keepOff),
          "\(c.name), the touch controller: no corner for the panel")
    let st = S.place(wanted: strip, minHeight: strip.height, minWidth: 140, area: c.area, keepOff: c.keepOff)
    check(st == c.strip, "\(c.name), the touch controller: the strip: \(String(describing: st))")
    let p = S.placePanel(wanted: tall, minWidth: 220, area: c.area, keepOff: c.keepOff)
    check(p == c.panel, "\(c.name), the touch controller: the panel: \(String(describing: p))")
    for r in [st, p].compactMap({ $0 }) {
        if let why = wrong(r, wanted: tall, minHeight: strip.height, minWidth: 140, area: c.area, keepOff: c.keepOff) { check(false, "\(c.name): \(why)") }
    }
}
// The panel at 88 only where 120 is nowhere.
check(S.placePanel(wanted: panel, minWidth: 220, area: phone, keepOff: []) == CGRect(x: 8, y: 67, width: 300, height: 230),
      "the panel with room: as place gives it")
check(S.placePanel(wanted: panel, minWidth: 220, area: phone, keepOff: [tooLow]) == CGRect(x: 8, y: 67, width: 300, height: 99),
      "no 120 anywhere: the first corner with 88, the top left's 99")
check(S.placePanel(wanted: panel, minWidth: 220, area: CGRect(x: 0, y: 0, width: 393, height: 90), keepOff: []) == nil,
      "under 88 anywhere: none (the strip then)")
check(S.panelLeast == 120 && S.panelTight == 88, "the panel's least heights: 120, else 88")
// 120 before 88: a corner with 98 is passed over for one with 120 and more.
let wide = CGRect(x: 0, y: 0, width: 800, height: 400)
check(S.placePanel(wanted: panel, minWidth: 220, area: wide, keepOff: [CGRect(x: 0, y: 110, width: 100, height: 10)])
      == CGRect(x: 492, y: 8, width: 300, height: 384), "a short top left: the top right's 384, not the top left's 98")

// MARK: The words, the copy, an older Mac

var f = S.Figures()
f.arriving = 116; f.shown = 115; f.pixelWidth = 1958; f.pixelHeight = 1188; f.codec = "HEVC"; f.scale = 1
f.macRate = 120; f.targetMbps = 30; f.mbps = 18.44; f.frameAge = .init(typical: 4, worst: 11)
f.droppedMinute = 1; f.waitedMinute = 2; f.keyframesMinute = 3; f.keyframeAsks = 1
f.history = [110, 116, 120]
f.route = "Wi\u{2011}Fi"; f.roundTrip = .init(typical: 7, worst: 31); f.jitter = 2; f.received = 412_345_678
f.macName = "Noah’s MacBook Pro"
f.macModel = "Mac16,10"; f.macOS = "27.2.1"; f.macSill = "0.7.1"
f.streaming = .virtualDesktop(width: 979, height: 594, scale: 2, hz: 120)
f.encoder = "hardware"; f.encodeMs = 4.1; f.encodeMaxMs = 9.3; f.captured = 118; f.encoded = 117; f.skipped = 1
f.deviceKind = "iPhone"; f.deviceModel = "iPhone (iPhone18,9)"; f.system = "27.3"; f.appVersion = "0.7.1"; f.appBuild = "4"
f.thermal = .nominal; f.lowPower = false; f.battery = 64
f.soundCodec = "aac-eld"; f.soundRate = 48_000; f.soundChannels = 2; f.soundBehind = 86; f.soundLate = 0

check(S.compact(f) == "116 fps · 7 ms · 18.4 Mbps · Wi\u{2011}Fi", "the strip: \(S.compact(f))")
var bare = S.Figures()
check(S.compact(bare) == "0 fps · – ms · 0 Mbps", "the strip before a second: \(S.compact(bare))")
check(S.compactSpoken(f).contains("116 frames a second") && S.compactSpoken(f).hasSuffix("Wi-Fi"), "the strip spoken: \(S.compactSpoken(f))")

let sections = S.sections(f)
check(sections.map(\.title) == ["Picture", "Network", "Mac", "This iPhone", "Sound"], "the sections: \(sections.map(\.title))")
func rows(_ title: String, _ s: [S.Section] = sections) -> [String] { s.first { $0.title == title }?.rows.map(\.text) ?? [] }
var glowing = f
glowing.room = "This iPhone’s screen up to 2.4× white now, 8× at most"
check(rows("Picture", S.sections(glowing)) == [rows("Picture")[0], "This iPhone’s screen up to 2.4× white now, 8× at most"] + rows("Picture").dropFirst(), "HDR: how bright the screen goes, under the codec")
check(S.sections(glowing)[0].rows[1].spoken == "This iPhone’s screen up to 2.4 times white now, 8 times at most", "and its × spoken")
check(rows("Picture") == ["1958×1188 · HEVC · scale 1×", "116 fps arriving · 115 shown · Mac at 120",
                          "18.4 Mbps · target 30 · age 4 ms, worst 11", "Last minute: 1 dropped · 2 waited for a keyframe · 3 keyframes",
                          "Keyframes asked for: 1"], "Picture: \(rows("Picture"))")
check(sections[0].graphAfter == 2, "the graph after the second row")
check(rows("Network") == ["Wi\u{2011}Fi", "Round trip 7 ms, worst 31 · jitter 2 ms", "Received 412.3 MB"], "Network: \(rows("Network"))")
var keyed = f; keyed.keyExchange = "Key exchange X25519MLKEM768 \u{00B7} quantum-safe"; keyed.keyMark = .safe
check(rows("Network", S.sections(keyed)) == ["Wi\u{2011}Fi", "Round trip 7 ms, worst 31 \u{00B7} jitter 2 ms", "Key exchange X25519MLKEM768 \u{00B7} quantum-safe", "Received 412.3 MB"],
      "the key exchange, after the round trip: \(rows("Network", S.sections(keyed)))")
check(S.sections(keyed)[1].rows[2].spoken == "Key exchange X25519MLKEM768, quantum-safe" && S.copied(keyed, at: Date(timeIntervalSince1970: 0)).contains("Key exchange X25519MLKEM768"),
      "\u{2026}spoken without its dot, and in the copy: it names nobody")
check(S.sections(keyed).flatMap(\.rows).filter { $0.mark != nil }.map(\.text) == [keyed.keyExchange!] && S.sections(keyed)[1].rows[2].mark == .safe,
      "\u{2026}with its mark in front, and no other row has one")
check(rows("Mac") == ["Noah’s MacBook Pro", "Mac16,10 · macOS 27.2.1 · Sill 0.7.1", "Virtual Desktop 979×594 @2× · 120 Hz",
                      "Encoder hardware · 4.1 ms a frame, worst 9.3", "Frames a second: captured 118 · encoded 117 · skipped 1 (encoder busy)"], "Mac: \(rows("Mac"))")
check(rows("This iPhone") == ["iPhone (iPhone18,9) · iOS 27.3 · Sill 0.7.1 (4)", "Thermal nominal · Low Power Mode off · battery 64%"],
      "This iPhone: \(rows("This iPhone"))")
check(rows("Sound") == ["AAC-ELD · 48 kHz · stereo", "86 ms behind the picture · 0 late"], "Sound: \(rows("Sound"))")
check(sections.allSatisfy { $0.rows.allSatisfy { !$0.spoken.isEmpty } }, "every row has words for VoiceOver")

// The Mac's part of a frame's way, and why it sent no more frames in its second.
var aged = f; aged.macAgeMs = 9.34; aged.macAgeMaxMs = 14.1
check(rows("Mac", S.sections(aged)).contains("Captured to encoded 9.34 ms, worst 14.1"), "the frame's age on the Mac: \(rows("Mac", S.sections(aged)))")
aged.macAgeMaxMs = nil
check(rows("Mac", S.sections(aged)).contains("Captured to encoded 9.34 ms") && !rows("Mac").contains { $0.hasPrefix("Captured to") },
      "its worst left out when not known, and the row with it from a Mac that does not say")
var short = f; short.captured = 92; short.encoded = 57; short.skipped = 35
check(rows("Mac", S.sections(short)).last == "The encoder can’t keep up: 35 of 92 skipped",
      "Noah's 01:37:03 on 2026-12-22, 92 captured and 57 encoded at 120: the encoder is the limit: \(rows("Mac", S.sections(short)))")
var calm = f; calm.captured = 42; calm.encoded = 42; calm.skipped = 0
check(rows("Mac", S.sections(calm)).last == "Only changes are sent: 42 in the last second", "42 changes at 120: said so")
for (captured, skipped, rate, says) in [
    (118, 1, 120, nil), (108, 0, 120, nil), (107, 0, 120, .picture(changes: 107)), (57, 0, 60, nil), (54, 0, 60, nil), (53, 0, 60, .picture(changes: 53)),
    (100, 10, 120, .encoder(skipped: 10, captured: 100)), (100, 9, 120, .picture(changes: 100)), (20, 2, 120, .picture(changes: 20)),
    (20, 3, 120, .encoder(skipped: 3, captured: 20)), (0, 0, 120, nil), (1, 0, 120, .picture(changes: 1)),
] as [(Int?, Int?, Int?, S.MacLimit?)] {
    check(S.macLimit(captured: captured, skipped: skipped, rate: rate) == says,
          "\(captured ?? -1) captured, \(skipped ?? -1) skipped at \(rate ?? -1): \(String(describing: S.macLimit(captured: captured, skipped: skipped, rate: rate)))")
}
check(S.macLimit(captured: nil, skipped: 9, rate: 120) == nil && S.macLimit(captured: 40, skipped: nil, rate: nil) == nil
      && S.macLimit(captured: 40, skipped: nil, rate: 120) == .picture(changes: 40) && S.macLimit(captured: 40, skipped: 20, rate: nil) == .encoder(skipped: 20, captured: 40),
      "a figure the Mac does not say: nothing made of it")
// Between arriving and the screen (docs/frame-pace-plan.md): why the Mac streams at less than this screen shows, the
// screen's own rate, the way to it, and the frames a newer one overtook; each left out where it is not known (above).
var paced = f
paced.macRate = 60; paced.rateReason = .setting; paced.screenRate = 120; paced.overtakenMinute = 14
paced.toShown = .init(typical: 6.1, worst: 14); paced.decode = .init(typical: 2.4, worst: 5)
let pacedRows = rows("Picture", S.sections(paced))
check(pacedRows == ["1958×1188 · HEVC · scale 1×", "116 fps arriving · 115 shown · Mac at 60 (its Frame Rate setting)",
                    "This iPhone’s screen at 120 Hz · arriving to shown 6.1 ms, worst 14 · decoding 2.4 ms",
                    "18.4 Mbps · target 30 · age 4 ms, worst 11", "Last minute: 1 dropped · 14 overtaken · 2 waited for a keyframe · 3 keyframes",
                    "Keyframes asked for: 1"], "Picture with the screen's part: \(pacedRows)")
check(S.sections(paced)[0].graphAfter == 2, "the graph still after the rate's row")
let pacedSpoken = S.sections(paced)[0].rows.map(\.spoken)
check(pacedSpoken[1] == "116 frames a second arriving, 115 shown, the Mac streams at 60: its Frame Rate setting"
      && pacedSpoken[2] == "This iPhone’s screen at 120 hertz, arriving to shown 6.1 milliseconds, worst 14, decoding 2.4 milliseconds", "spoken: \(pacedSpoken)")
check(copiedLines(paced).contains("116 fps arriving · 115 shown · Mac at 60 (its Frame Rate setting)"), "and in the copy")
paced.screenRate = 60; paced.screenAsked = 60; paced.toShown = nil; paced.decode = nil
check(S.sections(paced)[0].rows[2].text == "This iPhone’s screen at 60 Hz (asked for 60)" && S.sections(paced)[0].rows[2].spoken == "This iPhone’s screen at 60 hertz (asked for 60)", "what the screen was asked for: \(S.sections(paced)[0].rows[2])")
paced.screenRate = 80; paced.screenAsked = 120
check(copiedLines(paced).contains("This iPhone’s screen at 80 Hz (asked for 120)"), "and where iOS gives another")
// Noah, 2026-12-27, of "Mac at 90 (its Frame Rate setting)" over "Screen 120 Hz (asked for 120)", the Duo's own: "why was the virtual screen at
// 120Hz?" Each screen is named as whose it is, the Mac's beside its rate where the Mac says it.
var ninety = f
ninety.arriving = 17; ninety.shown = 13; ninety.macRate = 90; ninety.rateReason = .setting; ninety.macDisplay = 90; ninety.screenRate = 120; ninety.screenAsked = 120
let ninetyRows = S.sections(ninety)[0].rows
check(ninetyRows[1].text == "17 fps arriving · 13 shown · Mac at 90 (its Frame Rate setting), its display at 90 Hz"
      && ninetyRows[2].text == "This iPhone’s screen at 120 Hz (asked for 120)", "whose screen each rate is: \(ninetyRows[1].text) / \(ninetyRows[2].text)")
check(ninetyRows[1].spoken == "17 frames a second arriving, 13 shown, the Mac streams at 90: its Frame Rate setting, its display at 90 hertz"
      && ninetyRows[2].spoken == "This iPhone’s screen at 120 hertz (asked for 120)", "and spoken: \(ninetyRows[1].spoken)")
// 2026-12-27: the screen follows the pictures, and is at its full rate for a touch: the row says why it was asked for more.
ninety.macRate = 80; ninety.macDisplay = 80; ninety.screenRaised = true
check(S.sections(ninety)[0].rows[2].text == "This iPhone’s screen at 120 Hz (asked for 120, for a touch or Sill’s own movement)", "while a finger is down: \(S.sections(ninety)[0].rows[2].text)")
ninety.screenRaised = false; ninety.screenRate = 80; ninety.screenAsked = 80
check(S.sections(ninety)[0].rows[2].text == "This iPhone’s screen at 80 Hz (asked for 80)", "and the picture's own again: \(S.sections(ninety)[0].rows[2].text)")
ninety.screenRate = 120; ninety.screenAsked = 120
ninety.deviceKind = "iPad"; ninety.rateReason = nil; ninety.macDisplay = 120; ninety.macRate = 120
check(S.sections(ninety)[0].rows[1].text == "17 fps arriving · 13 shown · Mac at 120, its display at 120 Hz"
      && S.sections(ninety)[0].rows[2].text == "This iPad’s screen at 120 Hz (asked for 120)", "an iPad's, and no reason: \(S.sections(ninety)[0].rows[1].text)")
check(S.sections(ninety).flatMap(\.rows).allSatisfy { !$0.text.hasPrefix("Screen ") }, "no row begins with a screen that is nobody's")
ninety.macRate = nil
check(S.sections(ninety)[0].rows[1].text == "17 fps arriving · 13 shown", "nothing of the Mac's display without its rate")
var timeOnly = f; timeOnly.toShown = .init(typical: 8, worst: 9.5)
check(rows("Picture", S.sections(timeOnly))[2] == "Arriving to shown 8 ms, worst 9.5", "a row starts with a capital: \(rows("Picture", S.sections(timeOnly)))")
timeOnly.toShown = nil; timeOnly.toShownMean = 24.1
check(rows("Picture", S.sections(timeOnly))[2] == "Arriving to shown 24.1 ms on average" && S.sections(timeOnly)[0].rows[2].spoken == "arriving to shown 24.1 milliseconds on average",
      "with iOS's layer its average, called that: \(rows("Picture", S.sections(timeOnly)))")
var evenly = paced
evenly.screenAsked = nil; evenly.toShown = .init(typical: 6.1, worst: 14)
evenly.even = .init(repeats: 3, macs: 1, unseen: 2, longest: 16.7, held: 40); evenly.repeatedMinute = 21
let evenRows = S.sections(evenly)[0].rows
check(evenRows.count == 7 && evenRows[3].text == "3 repeated (1 the Mac skipped) · longest 16.7 ms · 40 held"
      && evenRows[3].spoken == "3 refreshes repeated (1 the Mac skipped), longest 16.7 milliseconds, 40 held", "how evenly the frames came: \(evenRows[3])")
check(evenRows[5].text == "Last minute: 1 dropped · 14 overtaken · 21 repeated · 2 waited for a keyframe · 3 keyframes", "and in the minute: \(evenRows[5].text)")
evenly.lead = 16.7
let ledRow = S.sections(evenly)[0].rows[3]
check(ledRow.text == "3 repeated (1 the Mac skipped) · longest 16.7 ms · 40 held · Even Motion 16.7 ms"
      && ledRow.spoken == "3 refreshes repeated (1 the Mac skipped), longest 16.7 milliseconds, 40 held, Even Motion 16.7 milliseconds", "Even Motion's lead: \(ledRow)")
evenly.lead = nil
evenly.even = .init(repeats: 0, longest: 8.3)
check(S.sections(evenly)[0].rows[3].text == "0 repeated · longest 8.3 ms", "an even second: \(S.sections(evenly)[0].rows[3].text)")
evenly.even = .init()
check(S.sections(evenly)[0].rows.count == 6, "a second in which the picture did not run at the screen's rate says nothing of it")
func copiedLines(_ figures: S.Figures) -> [String] { S.copied(figures, at: Date(timeIntervalSince1970: 0)).split(separator: "\n").map(String.init) }
let reasons: [(FramePace.Reason, String)] = [(.setting, "its Frame Rate setting"), (.lowPower, "this iPad’s Low Power Mode"), (.away, "away from home"),
                                             (.softwareEncoder, "its software encoder"), (.display, "its display")]
for (reason, words) in reasons { check(S.Copy.reason(reason, device: "iPad") == words, "why: \(S.Copy.reason(reason, device: "iPad"))") }
var noRate = f; noRate.macRate = nil; noRate.rateReason = .setting
check(rows("Picture", S.sections(noRate))[1] == "116 fps arriving · 115 shown", "no rate of the Mac's, no reason for it")

// The link and the Mac's frames (Noah, 2026-12-22), each only from a Mac that says it.
var linked = f
linked.route = "Wired"; linked.link = "cable"; linked.linkMbps = 480
linked.captured = 76; linked.encoded = 31; linked.sent = 29; linked.skipped = 45; linked.linkDropped = 2
linked.targetMbps = 160; linked.askedMbps = 300
check(rows("Network", S.sections(linked))[0] == "Wired, 480 Mb/s", "the cable's speed: \(rows("Network", S.sections(linked)))")
check(S.sections(linked).first { $0.title == "Network" }!.rows[0].spoken == "Wired, 480 megabits a second", "and spoken")
check(rows("Mac", S.sections(linked)).contains("Frames a second: captured 76 · encoded 31 · sent 29 · skipped 45 (encoder busy) · dropped 2 (link busy)"),
      "the Mac's frames: \(rows("Mac", S.sections(linked)))")
check(rows("Picture", S.sections(linked)).contains("18.4 Mbps · target 160 (Quality asks 300, the cable carries less) · age 4 ms, worst 11"),
      "the target a cable holds: \(rows("Picture", S.sections(linked)))")
check(copiedLines(linked).contains("Wired, 480 Mb/s"), "in the copy too: no name, no address")
let ways: [(String, String?, Int?, String)] = [
    ("Wired", "cable", 10_000, "Wired, 10 Gb/s"), ("Wired", "cable", nil, "Wired"), ("Wired", "cable", 0, "Wired"),
    ("Wi\u{2011}Fi", "cable", 480, "Wi\u{2011}Fi"), ("Wi\u{2011}Fi", "ethernet", 1000, "Wi\u{2011}Fi · Mac on Ethernet, 1 Gb/s"),
    ("Wi\u{2011}Fi", "ethernet", 2500, "Wi\u{2011}Fi · Mac on Ethernet, 2.5 Gb/s"), ("Wi\u{2011}Fi", "ethernet", nil, "Wi\u{2011}Fi · Mac on Ethernet"),
    ("Wi\u{2011}Fi", "wifi", nil, "Wi\u{2011}Fi · Mac on Wi\u{2011}Fi"), ("Direct", "direct", nil, "Direct"), ("Wired", "a later word", 480, "Wired"),
    ("Wired", nil, 480, "Wired")]
for (route, link, mbps, words) in ways { check(S.routeText(route, link: link, mbps: mbps) == words, "\(route), \(link ?? "nil"): \(S.routeText(route, link: link, mbps: mbps))") }
var awayLinked = linked; awayLinked.route = "Remote"; awayLinked.remoteHow = "through Tailscale"
check(rows("Network", S.sections(awayLinked))[0] == "Remote, through Tailscale", "away from home: how, and no link of the Mac's")
check(S.framesAfter(skipped: 0, sent: 60, dropped: 0) == ["sent 60", "skipped 0", "dropped 0"] && S.framesAfter(skipped: nil, sent: nil, dropped: nil).isEmpty,
      "nothing lost, no reason; nothing known, nothing said")
check(S.targetText(300, asked: 300) == "target 300" && S.targetText(300, asked: 160) == "target 300" && S.targetText(30, asked: nil) == "target 30", "a target nothing holds")
// Both of the Mac's words on its end: the one with the speed, once.
var bothWays = linked; bothWays.route = "Wi\u{2011}Fi"; bothWays.link = "ethernet"; bothWays.linkMbps = 1000; bothWays.macSide = S.MacSide(cameInOn: "ethernet")
check(rows("Network", S.sections(bothWays))[0] == "Wi\u{2011}Fi · Mac on Ethernet, 1 Gb/s", "the Mac's end said once: \(rows("Network", S.sections(bothWays)))")

// The Mac's battery only from a Mac that has one.
check(!rows("Mac").contains { $0.hasPrefix("Battery") }, "no battery row without one")
var battery = f; battery.macBattery = 82; battery.macCharging = true
check(rows("Mac", S.sections(battery)).last == "Battery 82%, on power", "a Mac with one: its row")

// Remote, the route's how; nothing streaming; a window; a Desktop stop.
var remote = f; remote.route = "Remote"; remote.remoteHow = "through Tailscale"
check(rows("Network", S.sections(remote)).first == "Remote, through Tailscale", "a remote route with its how")
check(S.compact(remote).hasSuffix(" · Remote"), "the strip says Remote alone")

// The Mac's end of a session at home, as the Mac says it (kind 16's cameInOn, Noah, 2026-12-22): its Ethernet or its Wi-Fi
// beside this device's own link; nothing for the cable, Direct, a word from a later Mac, or a Mac that says none.
var side = f; side.macSide = S.MacSide(cameInOn: "ethernet")
check(rows("Network", S.sections(side)).first == "Wi\u{2011}Fi, to the Mac’s Ethernet", "over Wi-Fi to the Mac's Ethernet: \(rows("Network", S.sections(side)))")
check(S.sections(side)[1].rows[0].spoken == "Wi-Fi, to the Mac’s Ethernet", "…spoken")
check(S.compact(side) == S.compact(f), "the strip says this device's link alone")
check(S.copied(side, at: Date(timeIntervalSince1970: 0)).contains("Wi\u{2011}Fi, to the Mac’s Ethernet"), "the copy says it too")
side.macSide = S.MacSide(cameInOn: "wifi")
check(rows("Network", S.sections(side)).first == "Wi\u{2011}Fi, to the Mac’s Wi\u{2011}Fi", "to the Mac's Wi-Fi")
side.route = "Wired"; side.macSide = S.MacSide(cameInOn: "ethernet")
check(rows("Network", S.sections(side)).first == "Wired, to the Mac’s Ethernet", "this device's own Ethernet adapter, to the Mac's Ethernet")
check([nil, "cable", "direct", "satellite", "Ethernet", ""].allSatisfy { S.MacSide(cameInOn: $0) == nil }, "no words for the cable, Direct, none, or a word not known")
side.route = "Remote"; side.remoteHow = "through Tailscale"
check(rows("Network", S.sections(side)).first == "Remote, through Tailscale", "away from home, how it came wins")
side.route = nil; side.remoteHow = nil
check(!rows("Network", S.sections(side)).contains { $0.contains("Ethernet") }, "no route: no row for the Mac's end alone")
check(S.streamingText(.window(app: "Xcode")) == "A window of Xcode" && S.streamingText(.desktop(stop: 2)) == "Desktop 2"
      && S.streamingText(.desktop(stop: nil)) == "The Desktop" && S.streamingText(.nothing) == "Streaming nothing"
      && S.streamingText(.virtualDesktop(width: nil, height: nil, scale: nil, hz: 60)) == "Virtual Desktop · 60 Hz", "what streams")

// Sound only while it plays; nothing of it otherwise.
var quiet = f; quiet.soundCodec = nil; quiet.soundBehind = nil; quiet.soundRate = nil; quiet.soundChannels = nil; quiet.soundLate = nil
check(!S.sections(quiet).contains { $0.title == "Sound" }, "no Sound section while none plays")
var behindOnly = quiet; behindOnly.soundBehind = 86; behindOnly.soundLate = 2
check(!S.sections(behindOnly).contains { $0.title == "Sound" }, "no Sound section without its format, whatever else is known")

// An older Mac: the device's own rows, one line saying a newer Sill for Mac shows more, never "unknown" or zeros.
var older = S.Figures()
older.arriving = 60; older.route = "Wired"; older.macName = "Studio"; older.macSill = "0.7.0"; older.olderMac = true
older.streaming = .desktop(stop: nil); older.deviceKind = "iPad"; older.deviceModel = "iPad (iPad16,6)"; older.system = "27.1"
let olderSections = S.sections(older)
let olderMac = rows("Mac", olderSections)
check(olderMac == ["Studio", "Sill 0.7.0", "The Desktop", S.Copy.olderMac], "an older Mac's rows: \(olderMac)")
let olderText = olderSections.flatMap { $0.rows.map(\.text) }.joined(separator: "\n")
check(!olderText.lowercased().contains("unknown") && !olderText.contains("Encoder") && !olderText.contains("captured"),
      "an older Mac: no row it cannot fill")
check(rows("This iPad", olderSections) == ["iPad (iPad16,6) · iPadOS 27.1"], "an iPad's system is iPadOS: \(rows("This iPad", olderSections))")
check(olderSections.map(\.title) == ["Picture", "Network", "Mac", "This iPad"], "an older Mac on an iPad: \(olderSections.map(\.title))")
check(rows("This iPad", olderSections).first == "iPad (iPad16,6) · iPadOS 27.1", "an iPad's system is iPadOS: \(rows("This iPad", olderSections))")
check(!rows("Picture", olderSections).contains { $0.contains("shown") || $0.contains("dropped") || $0.contains("target") || $0.contains("age") },
      "what is not known is left out of a row, never 0: \(rows("Picture", olderSections))")
check(S.copied(older, at: Date(timeIntervalSince1970: 0), timeZone: TimeZone(identifier: "UTC")!).contains(S.Copy.olderMac), "the copy says it too")

// The copy: what it is, when, both versions, then every row in the panel's words but the named ones.
let date = Date(timeIntervalSince1970: 1_800_000_000)
let copied = S.copied(f, at: date, timeZone: TimeZone(identifier: "America/New_York")!)
let lines = copied.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
check(lines[0] == "Sill Stats for Nerds" && lines[1] == "2027-01-15 03:00:00 -0500" && lines[2] == "Sill for iPhone 0.7.1 (4) · Sill for Mac 0.7.1",
      "the copy's head: \(lines.prefix(3))")
check(copied.hasSuffix("\n"), "ends with a line break")
for section in sections {
    for row in section.rows where !row.named {
        check(lines.contains(row.text), "the copy has the row \(row.text)")
    }
    if section.rows.contains(where: { !$0.named }) { check(lines.contains(section.title), "the copy has the title \(section.title)") }
}
check(lines.contains("Frames a second, last minute: low 110, high 120"), "the graph's line")
// Provably out: the Mac's name, in any case, and no address or identity of any kind can be in it.
check(!copied.contains("Noah") && !copied.lowercased().contains("macbook pro"), "the Mac's name is left out")
let named = sections.flatMap(\.rows).filter(\.named)
check(named.map(\.text) == ["Noah’s MacBook Pro"], "the Mac's name is the one named row")
for name in ["Alice’s iPhone", "192.168.1.20", "fe80::1%en0", "home.example.net", "Living Room"] {
    var g = f; g.macName = name
    let text = S.copied(g, at: date)
    check(!text.contains(name), "a Mac named \(name) is left out of the copy")
}
let ipv4 = try! NSRegularExpression(pattern: #"\b\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3}\b"#)
check(ipv4.firstMatch(in: copied, range: NSRange(copied.startIndex..., in: copied)) == nil, "no IPv4 address")
check(!copied.contains("::") && !copied.contains("%en"), "no IPv6 address")
// The Figures carry no device name, address or pairing identity at all: their fields, by name.
let fields = Mirror(reflecting: S.Figures()).children.compactMap(\.label)
check(!fields.contains { ["deviceName", "address", "host", "macID", "pairing", "identity", "endpoint", "ip"].contains($0) },
      "nothing in the figures could name a device or a place: \(fields)")
check(fields.filter { $0.lowercased().contains("name") } == ["macName"], "the only name is the Mac's: \(fields)")

// The numbers.
check(S.mbps(18.44) == "18.4" && S.mbps(0) == "0" && S.mbps(-3) == "0" && S.mbps(.nan) == "0" && S.mbps(123.6) == "124" && S.mbps(99.94) == "99.9",
      "megabits")
check(S.mbps(1e300) == "0" && S.mbps(.greatestFiniteMagnitude) == "0" && S.mbps(9e11) == "900000000000", "megabits past any link's: no number, and never the app's end")
check(S.megabytes(412_345_678) == "412.3" && S.megabytes(-5) == "0.0", "megabytes")
check(S.number(1) == "1" && S.number(0.75) == "0.75" && S.number(4.1) == "4.1" && S.number(2.006) == "2.01" && S.number(-0.5) == "-0.5", "numbers")
// A Mac's figures come as it sends them (kind 58, kind 16's captureScale): one too large to count with ended the app.
for v in [Double.nan, .infinity, -.infinity, 1e300, -1e300, 1e19, -1e19, .greatestFiniteMagnitude, 1e12] { check(S.number(v) == "–", "no measurement: \(v) reads \(S.number(v))") }
check(S.number(9.99e11) == "999000000000" && S.number(1e-300) == "0" && S.number(-0.0) == "0", "the largest that is one, the smallest, and nothing")
check(S.jitter([0, 1e300]) == nil && S.jitter([0, .infinity]) == nil && S.jitter([.nan, 1]) == nil, "jitter of what are no times: none")
check(S.history(Array(repeating: 1, count: 60), adding: 9).count == 60 && S.history(Array(repeating: 1, count: 60), adding: 9).last == 9
      && S.history([], adding: -4) == [0], "the minute's history: 60 at most, newest last, never below 0")
check(S.jitter([]) == nil && S.jitter([5]) == nil && S.jitter([5, 9, 7]) == 3 && S.jitter([10, 10, 10]) == 0, "jitter: the average change")
check(S.timestamp(Date(timeIntervalSince1970: 0), timeZone: TimeZone(identifier: "UTC")!) == "1970-01-01 00:00:00 +0000", "the time")

// Drawn, and the Apps list over the picture (review-071-ios-ui, 2).
check(S.draws(switchOn: true, appsListOpen: false), "on: drawn")
check(!S.draws(switchOn: true, appsListOpen: true), "the Apps list open: away, or it lay over the search box and took its taps")
check(!S.draws(switchOn: false, appsListOpen: false) && !S.draws(switchOn: false, appsListOpen: true), "off: never")

// The device's battery monitoring, one for the app, an overlay a window (review-071-ios-ui, 13).
do {
    var h = S.Holders()
    check(h.hold() && !h.hold(), "on with the first window's overlay, not again with the second")
    check(!h.release() && h.release(), "off with the last, not the first, to go")
    check(!h.release() && h.count == 0, "one release too many: nothing")
    check(h.hold(), "and on again with the next")
}


// MARK: The microphone (Noah, 2026-12-22: "a microphone visualization as well if that feature is enabled")

for bits in 0..<8 {
    check(S.hears(shared: bits & 1 != 0, recording: bits & 2 != 0, macUses: bits & 4 != 0) == (bits == 7),
          "the microphone shows only shared, recording and heard by the Mac: \(bits)")
}
check(!S.sections(f).contains { $0.title == "Microphone" } && !S.compactSpoken(f).contains("microphone"), "no microphone, nothing said of it")
var talking = f
talking.microphone = S.Microphone(codec: "aac-eld", rate: 48_000, channels: 1, bitrate: 64_000, packets: 100, dropped: 3)
let mic = S.sections(talking).last!
check(mic.title == "Microphone" && mic.levelAfter == 1 && mic.graphAfter == nil, "the last section, its level after its first row")
check(mic.rows.map(\.text) == ["AAC-ELD · 48 kHz · mono · 64 kbps", "100 packets a second · 3 dropped in the last minute"], "its rows: \(mic.rows.map(\.text))")
check(mic.rows.map(\.spoken) == ["AAC-ELD, 48 kilohertz, mono, 64 kilobits a second", "100 packets a second, 3 dropped in the last minute"], "…as VoiceOver reads them")
check(S.sections(talking).dropLast() == S.sections(f)[...] && S.sections(f).allSatisfy { $0.levelAfter == nil }, "the other sections as without it")
check(S.compact(talking) == S.compact(f) && S.compactSpoken(talking) == S.compactSpoken(f) + ", the Mac hears the microphone", "the strip's words the same, and said")
let copiedMic = S.copied(talking, at: Date(timeIntervalSince1970: 0))
check(copiedMic.contains("\nMicrophone\nAAC-ELD · 48 kHz · mono · 64 kbps\n100 packets a second · 3 dropped in the last minute\n"), "the copy has its numbers")
check(mic.rows.allSatisfy { !$0.named }, "and names nobody")
var unheard = f; unheard.microphone = S.Microphone()
check(S.sections(unheard).last!.rows.map(\.text) == ["0 dropped in the last minute"], "nothing known yet: only what is")

typealias L = MicrophoneLevel
func tone(_ amplitude: Float, _ n: Int) -> [Float] { (0..<n).map { amplitude * Float(sin(2 * .pi * 440 * Double($0) / 48_000)) } }
check(L.level(rms: 0) == 0 && L.level(rms: -1) == 0 && L.level(rms: .nan) == 0 && L.level(rms: .infinity) == 0, "silence, and no measurement: 0")
check(L.level(rms: 1) == 1 && L.level(rms: 0.0005) == 0, "full scale and louder than speech: 1; under the floor: 0")
check(abs(L.level(rms: pow(10, -35 / 20)) - 0.5) < 1e-4 && abs(L.level(rms: pow(10, -22.5 / 20)) - 0.75) < 1e-4, "even in decibels: -35 dB the middle, -22.5 dB three quarters")
let even = L.levels(tone(0.1, 4_800))
check(even.count == 5 && even.allSatisfy { abs($0 - L.level(rms: 0.1 / Float(2).squareRoot())) < 0.01 }, "a steady tone: five even levels")
let rising = L.levels((0..<5).flatMap { tone(0.01 * pow(2, Float($0)), 960) })
check(zip(rising, rising.dropFirst()).allSatisfy { $0 < $1 } && rising.count == 5, "a buffer's parts in the order they were heard")
check(L.levels([]) == [] && L.levels([0.5, 0.5, 0.5]).count == 3 && L.levels(tone(0.1, 4_803)).count == 5, "none for no samples, a short buffer's few, a leftover with the last")
check(L.levels(Array(repeating: 0, count: 960 * 4) + tone(0.5, 963)).last! > 0.9, "the last part takes what is left over")
check(L.levels([0, 0, 0, 0, 0, 0.5, 0.5, 0.5, 0.5]).last! > 0.9, "all of what is left over")
check(L.history([], adding: [1, 2], count: 4) == [0, 0, 1, 2] && L.history([1, 2, 3], adding: [4, 5], count: 4) == [2, 3, 4, 5]
      && L.history([1, 2, 3], adding: [], count: 2) == [2, 3], "the last levels, nothing before them")
var peak = L.Peak()
peak.hear(0.8, after: 0.1)
for _ in 0..<10 { peak.hear(0.2, after: 0.1) }
check(peak.value == 0.8, "the loudest stands for a second")
for _ in 0..<3 { peak.hear(0.2, after: 0.1) }
check(peak.value < 0.8 && peak.value > 0.5, "then falls: \(peak.value)")
var under = false
for _ in 0..<40 { peak.hear(0.2, after: 0.1); under = under || peak.value < 0.2 }
check(peak.value == 0.2 && !under, "never under the level now, at any step")
peak.hear(0.9, after: 0.1)
check(peak.value == 0.9, "a louder one at once")
check(L.rate([]) == nil && L.rate([(10, 0)]) == nil, "no time, no rate")
check(L.rate([(90, 1), (110, 1), (100, 1)]) == 100 && L.rate([(100, 0.5)]) == 200, "packets a second over the seconds counted")

// The meter: nothing measured while none is on screen, five levels a buffer while one is, the packets counted either way.
final class Sink: MicrophoneMeterSink {
    var got: [[Float]] = []
    func hear(_ levels: [Float], after seconds: Double) { got.append(levels) }
}
func settle() { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
let meter = MicrophoneMeter(), sink = Sink()
meter.heard(tone(0.1, 4_800)); meter.ended(); settle()
check(sink.got.isEmpty, "no meter on screen: nothing")
meter.watch(sink, true); meter.heard(tone(0.1, 4_800)); settle()
check(sink.got == [L.levels(tone(0.1, 4_800))], "on screen: a buffer's levels")
meter.ended(); settle()
check(sink.got.last == [0, 0, 0, 0, 0] && sink.got.count == 2, "the recording's end: silence")
let other = Sink()
meter.watch(other, true); meter.watch(sink, false); meter.heard(tone(0.2, 4_800)); settle()
check(sink.got.count == 2 && other.got.count == 1, "one gone, the other still fed")
meter.watch(other, false); meter.heard(tone(0.2, 4_800)); settle()
check(other.got.count == 1, "the last gone: nothing again")
meter.sending(10); meter.sent(true); meter.sending(10); meter.sent(true); meter.sending(4); meter.sent(false)
check(meter.taken() == (20, 4) && meter.taken() == (0, 0), "packets sent and dropped, since the last look")

print("\(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
