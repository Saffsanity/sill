import CoreGraphics
import Foundation

// Where Settings' list comes to rest around the iPhone Duo's fold: README.md says what is checked, run.sh how.

var failed = 0, passed = 0
func check(_ ok: Bool, _ what: String) {
    if ok { passed += 1; print("ok   \(what)") } else { failed += 1; print("FAIL \(what)") }
}
func near(_ a: CGFloat, _ b: CGFloat) -> Bool { abs(a - b) < 0.01 }
typealias Span = SettingsFold.Span

// MARK: The fold line

// The Duo upright, half open: 669×951, the band 455.5–495.5; the list from under the header to Disconnect.
let band = CGRect(x: 0, y: 455.5, width: 669, height: 40)
let list = CGRect(x: 0, y: 128, width: 669, height: 735)
let line = SettingsFold.line(band, list: list) ?? -1
check(near(line, 347.5), "the fold line is the band's middle, from the list's top")
check(SettingsFold.line(nil, list: list) == nil, "no fold (open flat, the cover, any other device): no line")
check(SettingsFold.line(CGRect(x: 455.5, y: 0, width: 40, height: 669), list: CGRect(x: 0, y: 0, width: 951, height: 700)) == nil, "a fold down the screen (the book pose): no line")
check(SettingsFold.line(band, list: CGRect(x: 0, y: 128, width: 669, height: 327.5)) == nil, "a list that ends at the fold, over the keyboard: no line")
check(SettingsFold.line(band, list: CGRect(x: 0, y: 128, width: 669, height: 350)) == nil, "a list that ends inside the band: no line")
check(SettingsFold.line(band, list: CGRect(x: 0, y: 470, width: 669, height: 400)) == nil, "a list that begins inside the band: no line")
check(SettingsFold.line(band, list: CGRect(x: 0, y: 455.5, width: 669, height: 40)).map { near($0, 20) } == true, "a list that just holds the band: a line")

// MARK: Between the rows

/// Settings' own shapes, from the top: cards with their rows' heights, the words under them, headings nothing tells of.
struct Page {
    var rows: [Span] = [], lines: [CGFloat] = [], words: [Span] = [], headings: [Span] = [], y: CGFloat = 12
    /// Every row by itself: a card's rows, a line of words.
    var each: [Span] = []
    mutating func card(_ heights: [CGFloat], under: CGFloat = 0) {
        let top = y
        for (i, h) in heights.enumerated() {
            if i > 0 { lines.append(y); y += 0.5 }
            each.append(Span(top: y, bottom: y + h)); y += h
        }
        rows.append(Span(top: top, bottom: y)); y += under
    }
    mutating func note(_ h: CGFloat) { y += 6; rows.append(Span(top: y, bottom: y + h)); each.append(rows.last!); y += h + 12 }
    mutating func heading(_ h: CGFloat) { y += 6; headings.append(Span(top: y, bottom: y + h)); y += h + 6 }
    var seams: [CGFloat] { SettingsFold.seams(rows.reversed(), lines: lines) }
}

var small = Page()
small.card([44, 44])
small.note(16)
small.card([44])
let s = small.seams
check(s.count == 5, "two rows, the words under them and a card: five places")
check(near(s[0], 12) && near(s[1], 56), "the first row's top; between a card's two rows")
check(near(s[2], (100.5 + 106.5) / 2), "between a card and the words under it, the middle")
check(near(s[3], (122.5 + 134.5) / 2), "between those words and the next card, the middle")
check(near(s[4], 178.5), "the last row's end")
check(SettingsFold.seams([], lines: [40]).isEmpty, "rows that said nothing: no place")
check(SettingsFold.seams([Span(top: 12, bottom: 56), Span(top: 30, bottom: 30)], lines: []) == [12, 56], "an empty card is none")
check(SettingsFold.seams([Span(top: 12, bottom: 200), Span(top: 50, bottom: 90), Span(top: 206, bottom: 220)], lines: []) == [12, 203, 220],
      "a card in a card is one row, and the next begins after the outer one")
check(SettingsFold.seams([Span(top: 12, bottom: 56), Span(top: 56, bottom: 90)], lines: []) == [12, 56, 90], "words right under a card: where they meet")
check(SettingsFold.seams([Span(top: 12, bottom: 56)], lines: [5, 12, 30, 56, 70]) == [12, 30, 56], "a divider that is not between two rows is none")
var headed = Page()
headed.card([44], under: 12)
headed.heading(16)
headed.card([44])
check(headed.seams == [12, 56, 96, 140], "a heading between two cards: the gap's ends, not its middle")
check(headed.seams.allSatisfy { y in headed.headings.allSatisfy { y <= $0.top || y >= $0.bottom } }, "none through a heading")

// MARK: The rest

let still = SettingsFold.rest(from: 100, to: 100.3, line: line, seams: [300, 460], furthest: 900)
check(still == 100.3, "asked without a scroll (a switch turned, the Duo bent): it stays")
check(SettingsFold.rest(from: 0, to: 100, line: nil, seams: [460], furthest: 900) == 100, "no fold line: it stops where it would")
check(SettingsFold.rest(from: 0, to: 100, line: line, seams: [], furthest: 900) == 100, "no rows known: it stops where it would")
check(near(SettingsFold.rest(from: 0, to: 100, line: line, seams: [430, 460, 520], furthest: 900), 460 - line), "the nearest place, further on")
check(near(SettingsFold.rest(from: 0, to: 100, line: line, seams: [430, 480], furthest: 900), 430 - line), "the nearest place, back")
check(near(SettingsFold.rest(from: 0, to: 100, line: 300, seams: [380, 420], furthest: 900), 120), "two as near: the one further on")
check(SettingsFold.rest(from: 100, to: 0, line: line, seams: [360], furthest: 900) == 0, "let go at the top: the top")
check(SettingsFold.rest(from: 100, to: -40, line: line, seams: [330, 360], furthest: 900) == -40, "pulled past the top: iOS's own way back")
check(SettingsFold.rest(from: 100, to: 900, line: line, seams: [1240], furthest: 900) == 900, "let go at the end: the end")
check(SettingsFold.rest(from: 100, to: 940, line: line, seams: [1240, 1290], furthest: 900) == 940, "pulled past the end: iOS's own way back")
check(SettingsFold.rest(from: 100, to: 3, line: line, seams: [line - 8, line + 40], furthest: 900) == 3, "by the top, the nearest place past it: it stops where it would")
check(SettingsFold.rest(from: 100, to: 897, line: line, seams: [line + 860, line + 908], furthest: 900) == 897, "by the end, the same")
check(near(SettingsFold.rest(from: 500, to: 20, line: line, seams: [line, line + 60], furthest: 900), 0), "the top is a place, where a row begins on the fold there")
check(near(SettingsFold.rest(from: 0, to: 880, line: line, seams: [line + 840, line + 900], furthest: 900), 900), "and the end")
check(near(SettingsFold.rest(from: 0, to: 890, line: line, seams: [line + 870, line + 910], furthest: 900), 870), "two as near, the further one past the end: the other")
check(near(SettingsFold.rest(from: 0, to: 100, line: line, seams: [line + 188], furthest: 900), 188), "88 pt away: it goes there")
check(SettingsFold.rest(from: 0, to: 100, line: line, seams: [line + 189], furthest: 900) == 100, "further: it stops where it would")

/// Every stop, half a point apart, of a list of `page`'s rows.
func everyStop(_ page: Page, _ name: String, tall: Bool = false) {
    let seams = page.seams, furthest = page.y + 34 - list.height
    var last: CGFloat = -1, wrong: [String: Int] = [:], onGap = 0, stops = 0, left = 0
    func must(_ ok: Bool, _ what: String) { if !ok { wrong[what, default: 0] += 1 } }
    var to: CGFloat = 0
    while to <= furthest {
        let rest = SettingsFold.rest(from: -1000, to: to, line: line, seams: seams, furthest: furthest)
        let at = rest + line, asked = to + line
        stops += 1
        must(rest >= 0 && rest <= furthest, "inside the list")
        must(abs(rest - to) <= SettingsFold.farthest, "88 pt at most")
        must(rest >= last, "never back past an earlier stop's place")
        must(near(SettingsFold.rest(from: -1000, to: rest, line: line, seams: seams, furthest: furthest), rest), "the same place again")
        if let row = page.each.first(where: { $0.top < asked && asked < $0.bottom }), rest != to {
            must(abs(rest - to) <= (row.bottom - row.top) / 2 + 6.01, "half a row at most, and half the gap")
        }
        let cut = page.each.contains { $0.top + 0.6 < at && at < $0.bottom - 0.6 } || page.headings.contains { $0.top < at && at < $0.bottom }
        if !cut { onGap += 1 } else {
            // On a row: only at an end, by one, or in the middle of a row too tall.
            left += 1
            let nearest = seams.min { abs($0 - asked) < abs($1 - asked) }! - line
            must(rest == to && (to <= 0 || to >= furthest - 0.5 || nearest < 0 || nearest > furthest || abs(nearest - to) > SettingsFold.farthest),
                 "on a row only at the list's ends or in a very tall one")
            if !tall { must(to < 88 || to > furthest - 88, "no row left on the fold but by the ends") }
        }
        last = rest
        to += 0.5
    }
    check(wrong.isEmpty, "\(name): \(stops) stops, \(onGap) between two rows, \(left) by an end or in a very tall row\(wrong.isEmpty ? "" : ": \(wrong)")")
    check(onGap * 10 >= stops * (tall ? 5 : 9), "\(name): nearly every stop is between two rows")
}

var ordinary = Page()
for i in 0..<9 {
    if i % 3 == 0 { ordinary.heading(16) }
    ordinary.card(i % 2 == 0 ? [44] : [44, 58, 58, 44])
    ordinary.note(i % 2 == 0 ? 16 : 34)
}
everyStop(ordinary, "the ordinary text size")
var large = Page()
for i in 0..<9 {
    if i % 3 == 0 { large.heading(36) }
    large.card(i % 2 == 0 ? [116] : [92, 150, 138])
    large.note(i % 2 == 0 ? 76 : 152)
}
everyStop(large, "the largest text")
var icons = ordinary
icons.card([420])
icons.note(34)
for _ in 0..<8 { icons.card([44]); icons.note(34) }
everyStop(icons, "a very tall row", tall: true)

// MARK: The views, as text

func text(_ i: Int) -> String { CommandLine.arguments.count > i ? (try? String(contentsOfFile: CommandLine.arguments[i], encoding: .utf8)) ?? "" : "" }
/// Without the lines that are comments alone.
func code(_ s: String) -> String { s.split(separator: "\n", omittingEmptySubsequences: false).filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }.joined(separator: "\n") }
/// From `start` to the first line after it that is `end`.
func block(_ s: String, _ start: String, _ end: String = "\n}") -> String {
    guard let from = s.range(of: start), let to = s.range(of: end, range: from.upperBound..<s.endIndex) else { return "" }
    return String(s[from.lowerBound..<to.upperBound])
}
let rest = code(text(1)), panel = code(text(2)), test = code(text(3)), pictures = code(text(4))
check(rest.contains(".scrollTargetBehavior(FoldRest(seams: seams, band: band))"), "the scroll view asks where to stop as a finger lifts")
let asks = block(rest, "private struct FoldRest: ScrollTargetBehavior")
check(asks.contains("guard let band, context.axes.contains(.vertical) else { return }"), "nothing changed without a fold, nor in a row that scrolls sideways")
check(asks.contains("from: context.originalTarget.rect.minY, to: target.rect.minY"), "asked with where the scroll began and where it would stop")
check(asks.contains("furthest: context.contentSize.height - context.containerSize.height"), "and with the list's end")
check(rest.contains(".environment(\\.foldSeams, band == nil ? nil : seams)"), "the rows are asked only with a fold across the list")
check(rest.contains("content.background { if let seams { FoldTeller("), "a row nobody asks has nothing added")
check(rest.contains("geo.frame(in: .named(SettingsPlaceKeeper.rows))"), "a row's place is the list's own, which no scroll changes")
check(rest.contains("seams.rows[id] = nil") && rest.contains("seams.lines[id] = nil"), "a row that goes is forgotten")
check(!rest.contains("withAnimation") && !rest.contains("scrollTo("), "nothing moves the list after it has stopped")
check(panel.contains(".environment(\\.settingsFoldBand, layout.arrangement == .oneColumn ? fold.horizontalBand : nil)"), "the fold is given to the one list alone")
check(panel.contains(".coordinateSpace(.named(SettingsFoldRest.pane))"), "in the pane's space")
let part = block(panel, "private func part<Content: View>(", "\n    }\n")
check(part.contains("ScrollView {") && part.contains(".modifier(SettingsFoldRest())"), "every list of Settings', its pages' and the search's, comes to rest so")
let card = "RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.control))\n            .modifier(FoldMark(.row))"
check(block(panel, "struct Rows<Content: View>: View").contains(card), "a card says where it is")
check(block(panel, "struct RowDivider: View").contains(".modifier(FoldMark(.line))"), "a divider too")
let note = ".modifier(FoldMark(.row))\n        .padding(.horizontal, 14)"
check(block(panel, "private struct Footnote: View").contains(note), "the words under a card, without the room round them")
check(block(panel, "private struct Callout: View").contains(".modifier(FoldMark(.row))\n        .padding(.bottom, 10)"), "a notice")
check(block(test, "private struct TestCard<Content: View>: View").contains(card), "Connection Test's cards")
check(block(test, "private struct TestDivider: View").contains(".modifier(FoldMark(.line))"), "its dividers")
check(block(test, "private struct TestNote: View").contains(".modifier(FoldMark(.row))"), "its notes")
check(block(test, "private func figures(", "\n    }\n").contains(".modifier(FoldMark(.line))"), "the lines of All Figures")
check(pictures.contains(".frame(height: 0.5).padding(.leading, 14).modifier(FoldMark(.line))"), "the icons' categories")

print("\(passed) passed, \(failed) failed")
exit(failed == 0 ? 0 : 1)
