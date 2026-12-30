// WindowOwn (Sources/SillHost/WindowOwn.swift): which of Accessibility's windows one of the Mac's is. Found by reading on
// 2026-12-30: a window on a desktop that does not show is not listed by Accessibility, and its twin on the screen, of its
// title or at its frame, was taken for it, so Close from a device closed that. Tests/checks/window-own/run.sh compiles it.
import CoreGraphics
import Foundation

var passed = 0, failed = 0
func check(_ ok: Bool, _ what: String) {
    if ok { passed += 1 } else { failed += 1 }
    print("\(ok ? "ok  " : "FAIL") \(what)")
}
typealias Seen = WindowPairs.Seen
let filled = CGRect(x: 0, y: 25, width: 1512, height: 957), small = CGRect(x: 100, y: 100, width: 700, height: 500)
let beside = CGRect(x: 860, y: 100, width: 600, height: 500)
func s(_ title: String, _ frame: CGRect = filled) -> Seen { Seen(frame: frame, title: title) }

// MARK: The title alone

check(WindowOwn.byTitle("News", listed: ["News", "Mail"], windows: ["Mail", "News"]) == 1, "one of the title on the screen and in Accessibility: it")
check(WindowOwn.byTitle("News", listed: ["News", "News"], windows: ["News"]) == nil, "two on the screen: the title is not enough")
check(WindowOwn.byTitle("News", listed: ["News"], windows: ["News", "News"]) == nil, "two in Accessibility: not enough")
check(WindowOwn.byTitle("", listed: ["", "Mail"], windows: ["", "Mail"]) == nil, "no title says nothing")
check(WindowOwn.byTitle("News", listed: ["News"], windows: ["News - App"]) == nil, "none of the title: not enough")

// MARK: On the screen

check(WindowOwn.onScreen(0, listed: [s("New Tab"), s("New Tab")], windows: [s("New Tab"), s("New Tab")]) == 0
      && WindowOwn.onScreen(1, listed: [s("New Tab"), s("New Tab")], windows: [s("New Tab"), s("New Tab")]) == 1,
      "two of one title and one frame: the one behind is the one behind")
check(WindowOwn.onScreen(1, listed: [s("Untitled", small), s("Untitled", beside)], windows: [s("Untitled", beside), s("Untitled", small)]) == 0, "two of one title: by the frame")
check(WindowOwn.onScreen(0, listed: [s("", small), s("", beside)], windows: [s("", beside), s("", small)]) == 1, "no titles: by the frame")
check(WindowOwn.onScreen(1, listed: [s("News"), s("Mail")], windows: [s("News - App"), s("Mail - App")]) == 1, "titles said otherwise, one frame: front to back")
check(WindowOwn.onScreen(0, listed: [s("Untitled", small), s("Untitled", beside)],
                         windows: [s("Untitled", small.offsetBy(dx: 60, dy: 0)), s("Untitled", beside)]) == 0, "one on the move: the only one left of its title")
check(WindowOwn.onScreen(0, listed: [s("News", small), s("Mail", beside)], windows: [s("Page", filled), s("Mail", beside)]) == nil, "neither its title nor its frame: none")
check(WindowOwn.onScreen(1, listed: [s(""), s("")], windows: [s("")]) == 0 && WindowOwn.onScreen(0, listed: [s(""), s("")], windows: [s("")]) == 0,
      "a layer over a window without a title: both are that window")

// MARK: On a desktop that does not show

check(WindowOwn.offScreen(s("Untitled", small), listed: [s("Untitled", beside)], windows: [s("Untitled", beside)]) == nil, "its twin on the screen is not it")
check(WindowOwn.offScreen(s("New Tab"), listed: [s("New Tab")], windows: [s("New Tab")]) == nil, "...nor one at its very frame")
check(WindowOwn.offScreen(s("News"), listed: [s("Mail")], windows: [s("Mail")]) == nil, "...nor one of another title that fills the screen as it does")
check(WindowOwn.offScreen(s("News"), listed: [s("Mail")], windows: [s("Mail"), s("News")]) == 1, "listed all the same: it")
check(WindowOwn.offScreen(s("New Tab"), listed: [s("New Tab")], windows: [s("New Tab"), s("New Tab")]) == 1, "...its twin on the screen taken")
check(WindowOwn.offScreen(s("News", small), listed: [], windows: [s("News", beside)]) == 0, "its app hidden: by its title")
check(WindowOwn.offScreen(s("News", small), listed: [], windows: [s("Mail - App", beside), s("News - App", small)]) == 1, "...or its frame, where Accessibility says the title otherwise")
check(WindowOwn.offScreen(s("Untitled", small), listed: [s("Untitled", beside)], windows: [s("Untitled", beside.offsetBy(dx: -90, dy: 0))]) == nil,
      "its twin on the move across the screen is not it either")
check(WindowOwn.offScreen(s("New Tab"), listed: [], windows: [s("New Tab"), s("New Tab")]) == nil, "two that could be it: none")
check(WindowOwn.offScreen(s("Untitled", small), listed: [], windows: [s("Untitled", beside), s("Untitled", small), s("Mail", small)]) == 1,
      "two of its title: the one at its frame, whatever of another title is there too")

// MARK: Random apps

/// As WindowSizer matched until 2026-12-30: the only one of its title; else the first at its frame among those of its title,
/// or among all where none has it.
func before(_ its: Seen, _ windows: [Seen]) -> Int? {
    let titled = its.title.isEmpty ? [] : windows.indices.filter { windows[$0].title == its.title }
    if titled.count == 1 { return titled[0] }
    return (titled.isEmpty ? Array(windows.indices) : titled).first { WindowPairs.apart(its.frame, windows[$0].frame) != nil }
}
struct Window { var id: Int, seen: Seen, shows: Bool }
var seed: UInt64 = 20261230
func random(_ n: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int((seed >> 33) % UInt64(n)) }
var wrong = 0, wrongBefore = 0, lost = 0, away = 0, twins = 0
for _ in 0..<20_000 {
    let app = (0..<(1 + random(5))).map { Window(id: $0, seen: s(["News", "Mail", "New Tab", ""][random(4)], [filled, small, beside][random(3)]), shows: random(3) > 0) }
    let shown = app.filter(\.shows)                                     // front to back, as both list them
    let all = random(4) == 0                                            // some apps list the other desktops' windows too
    let theirs = shown + (all ? app.filter { !$0.shows } : [])
    for w in app {
        let listed = shown.map(\.seen), windows = theirs.map(\.seen)
        let at: Int?
        if let i = shown.firstIndex(where: { $0.id == w.id }) {
            at = WindowOwn.byTitle(w.seen.title, listed: listed.map(\.title), windows: windows.map(\.title)) ?? WindowOwn.onScreen(i, listed: listed, windows: windows)
            if at == nil { lost += 1 }
            if listed.filter({ $0 == w.seen }).count > 1 { twins += 1 }
        } else {
            at = WindowOwn.offScreen(w.seen, listed: listed, windows: windows)
            away += 1
        }
        if let at, theirs[at].id != w.id { wrong += 1 }
        if let at = before(w.seen, windows), theirs[at].id != w.id { wrongBefore += 1 }
    }
}
check(wrong == 0, "20,000 random apps: never another window (\(wrong))")
check(lost == 0, "...and every one on a screen is found (\(lost) not)")
check(wrongBefore > 5000, "...where the rule as it was took another \(wrongBefore) times")
check(away > 10_000 && twins > 1000, "...with \(away) on a desktop that does not show and \(twins) twins on the screen")

// MARK: Its use

let sizer = (try? String(contentsOfFile: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Sources/SillHost/WindowSizer.swift", encoding: .utf8)) ?? ""
if let start = sizer.range(of: "nonisolated static func axWindow(titled title: String, id: CGWindowID, frame: CGRect, in app: AXUIElement)"),
   let end = sizer.range(of: "\n    }\n", range: start.upperBound..<sizer.endIndex) {
    let body = String(sizer[start.upperBound..<end.lowerBound])
    check(body.contains("CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements]"), "the app's windows on the screen are asked of the window server")
    check(body.contains("if target == nil, isInDock(id) {\n            let there = minimizedWindows(of: app)"), "one in the Dock only among those there")
    check(body.contains("candidates.indices.filter { !docked.contains($0) } + (target == nil ? [] : docked)"), "one in the Dock never for a window that is not there")
    check(body.contains("target.map { WindowOwn.onScreen($0,") && body.contains("?? WindowOwn.offScreen("), "each by where it is")
    check(body.contains("if let target, let at = WindowOwn.byTitle("), "the title alone only for one on the screen")
} else { check(false, "WindowSizer's matcher found") }
check(sizer.contains("        axWindow(titled: window.title ?? \"\", id: window.windowID, frame: window.frame, in: app)\n"), "a window's buttons, raise, keys and place go by it")

print("\(passed) passed, \(failed) failed")
exit(failed == 0 ? 0 : 1)
