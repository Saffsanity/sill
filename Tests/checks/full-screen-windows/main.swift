// Windows in the Mac's own full screen, and in Spaces no screen shows (issues #456, #457, #422, #346): MacSpaces,
// CatalogWindows' rules of full screen and FullScreenPick, compiled as one module (module.txt, ../module.py).
import CoreGraphics
import Foundation

var passes = 0, fails = 0
func check(_ what: @autoclosure () -> String, _ ok: Bool, line: Int = #line) {
    if ok { passes += 1 } else { fails += 1; if fails <= 40 { print("FAIL \(what()) (line \(line))") } }
}
func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x, y: y, width: w, height: h) }
typealias P = CatalogWindows.Placed
func win(_ id: UInt32, _ frame: CGRect, title: String = "Page", pid: Int32 = 7, listable: Bool? = nil) -> P {
    P(id: id, pid: pid, title: title, listable: listable ?? (frame.width > 100 && frame.height > 100), frame: frame)
}
typealias S = MacSpaces.Space
func desk(_ id: UInt64, _ open: Set<UInt32> = []) -> S { S(id: id, fullScreen: false, desktop: true, open: open) }
func full(_ id: UInt64, _ open: Set<UInt32>) -> S { S(id: id, fullScreen: true, desktop: false, open: open) }
func one(_ shown: UInt64, _ spaces: [S], key: String = "A") -> MacSpaces { MacSpaces(screens: [.init(key: key, shown: shown, spaces: spaces)]) }
func look(_ on: [P], _ all: [P], _ spaces: MacSpaces?, _ displays: [CGRect], covered: Set<UInt32> = [], streaming: UInt32? = nil) -> CatalogWindows.Look {
    CatalogWindows.look(onScreen: on, all: all, spaces: spaces, displays: displays, covered: covered, streaming: streaming)
}
func look(_ on: [P], _ spaces: MacSpaces?, _ displays: [CGRect]) -> CatalogWindows.Look { look(on, [], spaces, displays) }

// MARK: The white thumbnail (#456), by Sill's own log of 2026-11-15 and 2026-11-29: Google Chrome in full screen
// (display, its window, the untitled one beside it)

let seen: [(CGRect, CGRect, CGRect)] = [
    (rect(1512, 0, 1512, 979), rect(1512, 122, 1512, 857), rect(1512, 0, 1512, 158)),       // the one tapped: "Selecting window 8173"
    (rect(1512, 0, 1512, 1498), rect(1512, 122, 1512, 1376), rect(1512, 0, 1512, 158)),
    (rect(1512, 0, 1586, 1616), rect(1512, 122, 1586, 1494), rect(1512, 0, 1586, 158)),
    (rect(1512, 0, 1512, 1487), rect(1512, 0, 1512, 1487), rect(1512, 0, 1512, 149)),
    (rect(2560, 0, 2560, 1440), rect(2560, 0, 2560, 1440), rect(2560, 0, 2560, 149)),
    (rect(1512, 0, 2234, 2264), rect(1512, 0, 2234, 2264), rect(1512, 0, 2234, 115)),
]
for (d, v, w) in seen {
    let chrome = win(396, v), strip = win(8173, w, title: ""), here = CatalogWindows.Look(fullScreen: [396: d], strips: [8173])
    check("\(w) is the toolbar's window of \(v)", CatalogWindows.isStrip(strip, of: chrome) && !CatalogWindows.isStrip(chrome, of: strip))
    check("with the Spaces: the window in full screen has all of \(d), and its toolbar's window is no tile: \(look([strip, chrome], one(9, [desk(1), full(9, [396, 8173])]), [d]))",
          look([strip, chrome], one(9, [desk(1), full(9, [396, 8173])]), [d]) == here)
    check("the same without them, by where they are: \(look([strip, chrome], nil, [d]))", look([strip, chrome], nil, [d]) == here)
    check("the same from the back", look([chrome, strip], nil, [d]) == here && look([chrome, strip], one(9, [desk(1), full(9, [396, 8173])]), [d]) == here)
}
let D = rect(1512, 0, 1512, 979), V = win(396, rect(1512, 122, 1512, 857)), W = win(8173, rect(1512, 0, 1512, 158), title: "")
func strip(_ change: (inout P) -> Void) -> Bool { var w = W; change(&w); return CatalogWindows.isStrip(w, of: V) }
check("another app's is not", !strip { $0.pid = 8 })
check("one with a title of its own is not (a window someone works in)", !strip { $0.title = "Find" })
check("one with the window's own title is", strip { $0.title = "Page" })
check("a title of spaces is none", strip { $0.title = " \n" })
check("2 points off its left edge is the same edge, 3 are not", strip { $0.frame.origin.x += 2 } && strip { $0.frame.origin.x -= 2 }
      && !strip { $0.frame.origin.x += 3 } && !strip { $0.frame.origin.x -= 3 })
check("2 points wider is as wide, 3 are not (a sheet is narrower)", strip { $0.frame.size.width += 2 } && !strip { $0.frame.size.width += 3 } && !strip { $0.frame.size.width -= 3 })
check("it reaches the window: 2 points short do, 3 do not", strip { $0.frame.size.height = 120 } && !strip { $0.frame.size.height = 119 })
check("it starts no lower than the window: 2 points do, 3 do not",
      strip { $0.frame = rect(1512, 124, 1512, 60) } && !strip { $0.frame = rect(1512, 125, 1512, 60) })
check("an untitled one as tall as a titled window is its helper's; a titled one as tall is not",
      strip { $0.frame = V.frame } && strip { $0.frame = D } && !strip { $0.frame = V.frame; $0.title = "Page" })
var bare = V; bare.title = ""
check("of two untitled windows the shorter goes, two alike stay", CatalogWindows.isStrip(W, of: bare)
      && !CatalogWindows.isStrip({ var w = W; w.frame = bare.frame; return w }(), of: bare) && !CatalogWindows.isStrip(bare, of: bare))
check("the reproduction's guess, a whole untitled window over a whole titled one: one tile",
      look([win(101, rect(0, 0, 1512, 982), title: "Notes"), win(40001, rect(0, 0, 1512, 982), title: "")], nil, [rect(0, 0, 1512, 982)])
      == .init(fullScreen: [101: rect(0, 0, 1512, 982)], strips: [40001])
      && look([win(40001, rect(0, 0, 1512, 982), title: ""), win(101, rect(0, 0, 1512, 982), title: "Notes")], one(9, [desk(1), full(9, [101, 40001])]), [rect(0, 0, 1512, 982)])
      == .init(fullScreen: [101: rect(0, 0, 1512, 982)], strips: [40001]))
// A toolbar shorter than a tile (Notes' 52 points) is no tile anyway, but its window begins under it.
let low = win(396, rect(0, 52, 1512, 930)), thin = win(5, rect(0, 0, 1512, 88), title: "")
check("a toolbar too short for a tile still belongs to its window's part of the display",
      look([low, thin], one(9, [desk(1), full(9, [396, 5])]), [rect(0, 0, 1512, 982)]).fullScreen == [396: rect(0, 0, 1512, 982)]
      && look([low, thin], nil, [rect(0, 0, 1512, 982)]).fullScreen == [396: rect(0, 0, 1512, 982)])

// MARK: What is in full screen

let book = rect(0, 0, 1512, 982)                                  // a MacBook's own screen: the camera's strip is the top 33 points
let notched = win(1, rect(0, 33, 1512, 949)), zoomed = win(2, rect(0, 33, 1512, 949), title: "Zoomed")
check("under a MacBook's camera, by its Space: from the camera's strip down",
      look([notched], one(9, [desk(1), full(9, [1])]), [book]) == .init(fullScreen: [1: notched.frame]))
check("a window that fills the same place on a desktop is not in full screen", look([zoomed], one(1, [desk(1, [2])]), [book]) == .init())
check("nor by its place, where the Spaces are not known", look([zoomed], nil, [book]) == .init())
let left = win(1, rect(0, 33, 750, 949)), right = win(2, rect(762, 33, 750, 949), title: "B", pid: 8)
check("two side by side: each its own half", look([left, right], one(9, [desk(1), full(9, [1, 2])]), [book])
      == .init(fullScreen: [1: left.frame, 2: right.frame]))
let palette = win(3, rect(200, 200, 400, 300), title: "Colors"), sheet = win(4, rect(400, 33, 700, 500), title: "")
check("its app's other windows there are not in full screen, and stay tiles",
      look([palette, sheet, notched], one(9, [desk(1), full(9, [1, 3, 4])]), [book]) == .init(fullScreen: [1: notched.frame]))
let small = win(1, rect(256, 200, 1000, 600))
check("an app that keeps its window smaller there: the largest", look([palette, small], one(9, [desk(1), full(9, [1, 3])]), [book])
      == .init(fullScreen: [1: small.frame]))
check("three quarters of the display's height is in full screen, less is only the largest",
      Set(CatalogWindows.filling([win(1, rect(0, 245, 700, 737)), win(2, rect(710, 245, 700, 737), title: "b")], [book]).windows.keys) == [1, 2]
      && Set(CatalogWindows.filling([win(1, rect(0, 246, 700, 736)), win(2, rect(710, 246, 701, 736), title: "b")], [book]).windows.keys) == [2])
check("down to the display's bottom edge", CatalogWindows.filling([notched, win(2, rect(0, 33, 700, 940), title: "b")], [book]).windows == [1: notched.frame])
check("a window past the display's side is on no display alone", CatalogWindows.filling([win(1, rect(-10, 33, 760, 949)), win(2, rect(762, 33, 750, 949), title: "b")], [book]).windows
      == [2: rect(762, 33, 750, 949)])
check("nothing in it: nothing", CatalogWindows.filling([], [book]).windows.isEmpty && CatalogWindows.filling([win(1, rect(0, 0, 90, 90))], [book]).windows.isEmpty)
check("a full-screen Space whose windows are none of those on the screen: by their places",
      look([win(1, book)], one(9, [desk(1), full(9, [77])]), [book]) == .init(fullScreen: [1: book])
      && look([notched], one(9, [desk(1), full(9, [77])]), [book]) == .init())
check("one that does not show and says none of its windows: by their places too",
      look([win(9, rect(100, 90, 1200, 800))], [win(9, rect(100, 90, 1200, 800)), win(1, book), win(2, rect(0, 0, 1512, 149), title: "")], one(1, [desk(1, [9]), full(9, [])]), [book])
      == .init(fullScreen: [1: book], strips: [2], away: [1]))
for (dx, dy, dw, dh, ok) in [(2, 0, 0, 0, true), (3, 0, 0, 0, false), (0, 2, 0, 0, true), (0, 3, 0, 0, false), (0, 0, -2, 0, true),
                             (0, 0, -3, 0, false), (0, 0, 0, -2, true), (0, 0, 0, -3, false)] as [(CGFloat, CGFloat, CGFloat, CGFloat, Bool)] {
    let f = rect(book.minX + dx, book.minY + dy, book.width - dx + dw, book.height - dy + dh)
    check("covers a display to its very edges, 2 points allowed: \(f)", CatalogWindows.covers(f, [book]) == ok)
}
check("on the display it is on, wherever that is", CatalogWindows.covers(D, [book, D]) && !CatalogWindows.covers(D, [book]))

// MARK: What is listed though no screen shows it

let twin = rect(1512, 0, 1920, 1080)
let safari = win(1, rect(100, 90, 1200, 800), title: "Start Page"), keynote = win(2, book, title: "Slides", pid: 8), helper = win(3, rect(0, 0, 1512, 149), title: "", pid: 8)
let mail = win(4, rect(1600, 60, 1100, 700), title: "Inbox", pid: 9), closed = win(5, rect(0, 440, 500, 500), title: "", pid: 9), old = win(6, rect(40, 40, 900, 700), title: "Old", pid: 9)
let every = [safari, keynote, helper, mail, closed, old]
let away = MacSpaces(screens: [.init(key: "A", shown: 1, spaces: [desk(1, [1]), full(9, [2, 3])]), .init(key: "B", shown: 5, spaces: [desk(5, [4])])])
check("#422: the desktop shows, an app in full screen does not: listed, and in full screen; nothing closed, no toolbar's window",
      look([safari, mail], every, away, [book, twin], covered: away.covered(last: [:]))
      == .init(fullScreen: [2: book], strips: [3], away: [2]))
let over = MacSpaces(screens: [.init(key: "A", shown: 9, spaces: [desk(1, [1]), full(9, [2, 3])]), .init(key: "B", shown: 5, spaces: [desk(5, [4])])])
check("its Space shows: the desktop it covers stays listed, so a device can go back to it",
      over.covered(last: [:]) == [1]
      && look([keynote, helper, mail], every, over, [book, twin], covered: over.covered(last: [:])) == .init(fullScreen: [2: book], strips: [3], away: [1]))
check("not without that rule", look([keynote, helper, mail], every, over, [book, twin]).away.isEmpty)
let two = MacSpaces(screens: [.init(key: "A", shown: 2, spaces: [desk(1, [1]), desk(2, []), full(9, [2, 3])])])
check("another desktop: its windows are not listed, as before, but the one a device watches is (#346)",
      look([], every, two, [book]) == .init(fullScreen: [2: book], strips: [3], away: [2])
      && look([], every, two, [book], streaming: 1).away == [1, 2])
check("the one it watches, closed or minimized: gone", look([], every, two, [book], streaming: 6).away == [2])
check("nor one that is no tile", look([], every, one(2, [desk(1, [1, 5]), desk(2)]), [book], streaming: 5).away == [5]
      && look([], [win(8, rect(0, 0, 80, 80))], one(2, [desk(1, [8]), desk(2)]), [book], streaming: 8).away.isEmpty)
check("nor a toolbar's window, though a device got to stream it before its app's window was there to know it by",
      look([safari, mail], every, away, [book, twin], covered: away.covered(last: [:]), streaming: 3).away == [2])
check("a window no screen shows but its own Space's: a screen's is never away", look(every, every, over, [book, twin], covered: [1], streaming: 1).away.isEmpty)
check("put aside by Stage Manager (open in the desktop that shows, on no screen): watched, it stays",
      look([mail], every, one(1, [desk(1, [1, 4])]), [book], streaming: 1).away == [1] && look([mail], every, one(1, [desk(1, [1, 4])]), [book]).away.isEmpty)
check("without the Spaces: one that covers its display with a title, on no screen; no other",
      look([safari, mail], every, nil, [book, twin], streaming: 6) == .init(fullScreen: [2: book], strips: [3], away: [2])
      && look([safari], [win(7, book, title: "")], nil, [book]) == .init())
let chromeAway = [win(396, rect(0, 122, 1512, 860)), win(8173, rect(0, 0, 1512, 158), title: "")]
check("without them, one that begins under its toolbar", look([safari], chromeAway, nil, [book]) == .init(fullScreen: [396: book], strips: [8173], away: [396]))
let small2 = [win(396, rect(0, 60, 1512, 922)), win(8173, rect(0, 0, 1512, 90), title: "")]
check("and under one too short for a tile", look([safari], small2, nil, [book]).away == [396])

// MARK: A full-screen Space that slides away (#456 again, by Sill's own log of 2026-12-24 01:55:06, build 3232)
//
// Chrome in full screen on the Virtual Desktop (979 × 612 at -979,-436, left of a 2560 × 1440 monitor): window 7067 at
// (-979,-314,979×490), its toolbar's window 8021 at (-979,-436,979×158). A swipe from a device to the next Space at
// 01:55:05.457; the look it set off had the Desktop's Space as the one that shows and Chrome's two windows still on the
// screen, 1,834 points to the right ("Selecting window 8021 Google Chrome —  frame (855.0, -436.0, 979.0, 158.0) onScreen
// true"): the toolbar's window was a tile, tapped 0.7 s after the swipe.
let lenovo = rect(0, 0, 2560, 1440), dell = rect(-1920, 176, 1920, 1080), virtual = rect(-979, -436, 979, 612)
let ufo = win(7067, rect(-979, -314, 979, 490), title: "UFO Test"), bar = win(8021, rect(-979, -436, 979, 158), title: "")
func slid(_ w: P, _ dx: CGFloat) -> P { var w = w; w.frame.origin.x += dx; return w }
let claude = win(93, rect(-979, -406, 1003, 582), title: "Sill", pid: 9), finder = win(126, rect(300, 200, 900, 600), title: "Downloads", pid: 10)
let swiped = MacSpaces(screens: [.init(key: "V", shown: 3, spaces: [desk(3, [93]), full(9, [7067, 8021])]), .init(key: "L", shown: 1, spaces: [desk(1, [126])])])
let three = [lenovo, dell, virtual]
for dx in [1834, 0, 40, 979, -700, 3000] as [CGFloat] {
    let on = [slid(bar, dx), slid(ufo, dx), claude, finder]
    let first = look(on, swiped, three), whole = look(on, on, swiped, three)
    check("sliding \(dx) points off: its toolbar's window is no tile at the look that has the screen's windows alone: \(first.strips)", first.strips == [8021])
    check("nor at the look that has them all, where its window is one in full screen still, with all the Space had: \(whole)",
          whole == .init(fullScreen: [7067: virtual.offsetBy(dx: dx, dy: 0)], strips: [8021]))
    check("from the back the same", look(Array(on.reversed()), Array(on.reversed()), swiped, three) == whole)
}
check("the slide over, no screen has them: listed as before, in its place",
      look([claude, finder], [claude, finder, ufo, bar], swiped, three) == .init(fullScreen: [7067: virtual], strips: [8021], away: [7067]))
check("another app's window on the screen is nothing of that Space's",
      look([slid(bar, 1834), slid(ufo, 1834), claude, finder], swiped, three).fullScreen.keys.sorted() == [7067])
check("an app whose toolbar is too short for a tile: its window is in full screen while it slides too",
      look([slid(low, 300), slid(thin, 300)], [slid(low, 300), slid(thin, 300)], one(1, [desk(1), full(9, [396, 5])]), [book])
      == .init(fullScreen: [396: book.offsetBy(dx: 300, dy: 0)], strips: [5]))
check("two Spaces that slide at once, on two displays: each its own",
      look([slid(bar, 500), slid(ufo, 500), slid(notched, -200)], MacSpaces(screens: [
          .init(key: "V", shown: 3, spaces: [desk(3), full(9, [7067, 8021])]), .init(key: "B", shown: 1, spaces: [desk(1), full(8, [1])])]), [book, virtual])
      == .init(fullScreen: [7067: virtual.offsetBy(dx: 500, dy: 0), 1: notched.frame.offsetBy(dx: -200, dy: 0)], strips: [8021]))
// `sliding` itself: the ones no screen shows; with none of them so, the ones it still has.
let members: Set<UInt32> = [7067, 8021]
check("its windows off the screen, as before", CatalogWindows.sliding(members, onScreen: [claude], away: [ufo, bar, finder]) == [ufo, bar])
check("all of them on the screen still: those", CatalogWindows.sliding(members, onScreen: [claude, bar, ufo], away: [finder]) == [bar, ufo])
check("some off it and some on it is no slide: the ones off it alone (a window kept on every Space is open in each)",
      CatalogWindows.sliding(members, onScreen: [bar], away: [ufo]) == [ufo] && CatalogWindows.sliding([7067, 8021, 93], onScreen: [claude], away: [ufo, bar]) == [ufo, bar])
check("none of them anywhere: none", CatalogWindows.sliding(members, onScreen: [claude], away: [finder]).isEmpty && CatalogWindows.sliding([], onScreen: [bar], away: [ufo]).isEmpty)
// One that fills the display as a window in full screen would, so that only the rule keeps it out.
let pinned = win(94, rect(-979, -406, 979, 582), title: "Pinned", pid: 9)
check("a window kept on every Space, on the screen while its app's full screen is away, is in no full screen for it",
      look([pinned, finder], [pinned, finder, ufo, bar], MacSpaces(screens: [.init(key: "V", shown: 3, spaces: [desk(3, [94]), full(9, [7067, 8021, 94])]),
                                                                           .init(key: "L", shown: 1, spaces: [desk(1, [126])])]), three)
      == .init(fullScreen: [7067: virtual], strips: [8021], away: [7067]))

check("every window is asked for only while something is away", !CatalogWindows.asksForAll(onScreen: [1], spaces: one(1, [desk(1, [1])]), covered: [], streaming: nil))
check("a full-screen Space that does not show", CatalogWindows.asksForAll(onScreen: [1, 4], spaces: away, covered: [], streaming: nil))
check("a covered desktop with windows, none without", CatalogWindows.asksForAll(onScreen: [2, 3, 4], spaces: over, covered: [1], streaming: nil)
      && !CatalogWindows.asksForAll(onScreen: [2, 3, 4], spaces: over, covered: [], streaming: nil))
check("the watched window on no screen: while it is open", CatalogWindows.asksForAll(onScreen: [2], spaces: one(2, [desk(1, [1]), desk(2)]), covered: [], streaming: 1)
      && !CatalogWindows.asksForAll(onScreen: [2], spaces: one(2, [desk(1, [1]), desk(2)]), covered: [], streaming: 6)
      && !CatalogWindows.asksForAll(onScreen: [1], spaces: one(2, [desk(1, [1]), desk(2)]), covered: [], streaming: 1))
check("without the Spaces, by the plain list", CatalogWindows.asksForAll(onScreen: [1, 4], all: every, displays: [book, twin])
      && !CatalogWindows.asksForAll(onScreen: [1, 2, 3, 4], all: every, displays: [book, twin])
      && !CatalogWindows.asksForAll(onScreen: [1], all: [safari, closed, old, win(7, book, title: "")], displays: [book]))

var said: Set<String> = []
let words = CatalogWindows.stripLines(look([W, V], nil, [D]), [W, V], names: [8173: "Google Chrome"], named: &said)
check("the log's line: \(words)", words == ["Catalog: leaving out Google Chrome's window 8173, untitled, 1512×158 at 1512,0: the toolbar of its window in full screen, not a window."])
check("once an app", CatalogWindows.stripLines(look([W, V], nil, [D]), [W, V], names: [8173: "Google Chrome"], named: &said).isEmpty)
var said2: Set<String> = []
check("none for a toolbar that was never a tile", CatalogWindows.stripLines(look([low, thin], nil, [book]), [low, thin], names: [:], named: &said2).isEmpty)

// MARK: Windows minimized to the Dock (Noah, 2026-12-23)

check("in the Dock: an app's window the window server calls so, on no screen", CatalogWindows.minimized([1, 5, 6, 77], onScreen: [4], all: every) == [1, 5, 6])
check("one a screen still shows, on its way, is the screen's", CatalogWindows.minimized([1, 6], onScreen: [1], all: every) == [6])
check("no helper's, nor one too small for a tile", CatalogWindows.minimized([8, 9], onScreen: [], all: [win(8, rect(0, 0, 80, 80)), win(9, rect(0, 0, 800, 600), listable: false)]).isEmpty)
check("closed or hidden, not minimized: not", CatalogWindows.minimized([], onScreen: [], all: every).isEmpty)
check("every window is asked for once for one newly there, not at each look", CatalogWindows.asksForAll(minimized: [6], asked: []) && CatalogWindows.asksForAll(minimized: [5, 6], asked: [6])
      && !CatalogWindows.asksForAll(minimized: [6], asked: [6, 5]) && !CatalogWindows.asksForAll(minimized: [], asked: []))

// MARK: Tabs (#366): a window that is only away is none that was replaced

let tab1 = CatalogWindows.Tab(id: 1, pid: 7, x: 0, y: 0, width: 1512, height: 982), tab2 = CatalogWindows.Tab(id: 2, pid: 7, x: 0, y: 0, width: 1512, height: 982)
check("another window of the app at its frame, its own still open in its Space: no switch", CatalogWindows.tabSwaps(from: [tab1], to: [tab2], away: [1]).isEmpty)
check("a tab behind another, open nowhere: a switch, as before", CatalogWindows.tabSwaps(from: [tab1], to: [tab2]) == [1: 2]
      && CatalogWindows.tabSwaps(from: [tab1], to: [tab2], away: [3]) == [1: 2])

// MARK: The window server's answer (macOS 27.3's, this Mac's on 2026-12-21, and a full-screen Space's as macOS keeps it)

func n(_ v: Int) -> NSNumber { NSNumber(value: v) }
let plainSpace: [String: Any] = ["id64": n(1), "uuid": "", "type": n(0), "ManagedSpaceID": n(1), "wsid": n(1), "WindowManagerInfo": ["windowSets": [String: Any]()]]
let secondSpace: [String: Any] = ["id64": n(36), "uuid": "CDB98EA3", "type": n(0), "ManagedSpaceID": n(36)]
let tiled: [String: Any] = ["id64": n(40), "type": n(4), "uuid": "F", "TileLayoutManager": ["TileSpaces": [["id64": n(41), "name": "Notes"], ["id64": n(42), "Inner": [["id64": n(43)]]]], "x": n(5)]]
var asked: [[UInt64]] = []
let opened: [UInt64: Set<UInt32>] = [1: [10, 11], 36: [20], 41: [30], 42: [31]]
func ask(_ ids: [UInt64]) -> Set<UInt32>? { asked.append(ids); return ids.reduce(into: []) { $0.formUnion(opened[$1] ?? []) } }
let raw: [[String: Any]] = [["Current Space": plainSpace, "Spaces": [plainSpace, tiled], "Display Identifier": "F7749C49"],
                            ["Current Space": secondSpace, "Spaces": [secondSpace], "Display Identifier": "99D7C812"]]
let got = MacSpaces.read(raw, open: ask)
check("read: \(String(describing: got))", got == MacSpaces(screens: [
    .init(key: "F7749C49", shown: 1, spaces: [desk(1, [10, 11]), full(40, [30, 31])]),
    .init(key: "99D7C812", shown: 36, spaces: [desk(36, [20])])]))
check("a full-screen Space is asked with its tiles, a desktop alone: \(asked)", asked == [[1], [40, 41, 42, 43], [36]])
check("the answer without a full-screen Space's windows is none", MacSpaces.read(raw) { $0.contains(40) ? nil : [] } == nil)
check("a desktop's not said: none open there", MacSpaces.read(raw) { $0 == [1] ? nil : [9] }?.screens.first?.spaces.first?.open == [])
check("nothing in it is a display's Spaces", MacSpaces.read([], open: ask) == nil && MacSpaces.read([["Display Identifier": "A"]], open: ask) == nil
      && MacSpaces.read([["Collapsed Space": plainSpace, "Display Identifier": "A"]], open: ask) == nil
      && MacSpaces.read([["Current Space": plainSpace, "Spaces": [["id64": "1"]], "Display Identifier": "A"]], open: ask) == nil)
let own: [String: Any] = ["id64": n(50), "type": n(2)]
check("macOS's own kind of Space is neither a desktop nor an app's",
      MacSpaces.read([["Current Space": own, "Spaces": [own], "Display Identifier": "A"]]) { _ in [1] } == one(50, [S(id: 50, open: [1])]))

let order = MacSpaces.Screen(key: "A", shown: 9, spaces: [desk(1), desk(2), full(9, []), desk(3), full(8, [])])
check("covered: the desktop that showed last, else the nearest on its left, else the first",
      order.covered(last: 3)?.id == 3 && order.covered(last: 1)?.id == 1 && order.covered(last: nil)?.id == 2 && order.covered(last: 77)?.id == 2
      && order.covered(last: 8)?.id == 2
      && MacSpaces.Screen(key: "A", shown: 9, spaces: [full(9, []), desk(3), desk(4)]).covered(last: nil)?.id == 3
      && MacSpaces.Screen(key: "A", shown: 9, spaces: [full(9, [])]).covered(last: nil) == nil)
check("none while a desktop shows", MacSpaces.Screen(key: "A", shown: 2, spaces: order.spaces).covered(last: 1) == nil
      && MacSpaces.Screen(key: "A", shown: 77, spaces: order.spaces).covered(last: 1) == nil)
check("the desktop shown last, a display at a time", over.desktops(after: ["A": 3, "C": 4]) == ["A": 3, "B": 5, "C": 4] && away.desktops(after: ["A": 3]) == ["A": 1, "B": 5])
check("every window open in some Space", over.open == [1, 2, 3, 4] && over.fullScreenShown == [[2, 3]] && over.fullScreenAway.isEmpty && away.fullScreenAway == [[2, 3]])

// MARK: The way (Noah, 2026-12-21: "Let's do A I will test it and see if I like it")

typealias F = FullScreenPick
check("A: in the Mac's full screen, as it is, with Virtual Display on or off", F.way(fullScreen: true, onSills: false, stages: true) == .asItIs
      && F.way(fullScreen: true, onSills: false, stages: false) == .asItIs)
check("on Sill's own display it stays the stage's, in full screen or not", F.way(fullScreen: true, onSills: true, stages: true) == .stage
      && F.way(fullScreen: false, onSills: true, stages: true) == .stage)
check("any other window as before", F.way(fullScreen: false, onSills: false, stages: true) == .stage && F.way(fullScreen: false, onSills: false, stages: false) == .window
      && F.way(fullScreen: true, onSills: true, stages: false) == .window)

check("its part of its display while its Space shows, its window alone while another does",
      F.picture(.init(area: book, onScreen: true)) == .screen(book) && F.picture(.init(area: book, onScreen: false)) == .window
      && F.picture(.init(area: nil, onScreen: true)) == .window)
func cut(_ area: CGRect, of display: CGRect, _ scale: CGFloat, _ crop: CGRect?, _ lands: CGRect) -> Bool {
    let c = F.capture(area, of: display, scale: scale)
    return c.crop == crop && c.area == lands
}
check("all of the display: no crop, its very bounds", cut(D, of: D, 2, nil, D) && cut(D.insetBy(dx: 1, dy: 1), of: D, 2, nil, D))
check("under the camera: a crop in the display's own points", cut(rect(0, 33, 1512, 949), of: book, 2, rect(0, 33, 1512, 949), rect(0, 33, 1512, 949)))
check("on another display its place there", cut(rect(1512, 0, 960, 1080), of: twin, 1, rect(0, 0, 960, 1080), rect(1512, 0, 960, 1080)))
check("an odd side a pixel shorter, at both scales", cut(rect(0, 33, 753, 949), of: book, 1, rect(0, 33, 752, 948), rect(0, 33, 752, 948))
      && cut(rect(0, 33, 753, 949), of: book, 2, rect(0, 33, 753, 949), rect(0, 33, 753, 949)))
check("held to the display", cut(rect(-40, 33, 800, 2000), of: book, 2, rect(0, 33, 760, 949), rect(0, 33, 760, 949)))
check("a part that is none: all of it", cut(rect(5000, 0, 10, 10), of: book, 2, nil, book) && cut(rect(0, 0, 1, 900), of: book, 2, nil, book)
      && cut(rect(0, 33, 753, 949), of: book, 0, nil, book))

func follows(_ running: F.Picture?, _ seen: [F.Seen]) -> [Bool] { var f = F.Follow(); return seen.map { f.restarts(running: running, seen: $0) } }
let there = F.Seen(area: book, onScreen: true), hidden = F.Seen(area: book, onScreen: false), plain = F.Seen(area: nil, onScreen: true), gone = F.Seen(area: nil, onScreen: false)
let half = F.Seen(area: rect(0, 33, 750, 949), onScreen: true), other = F.Seen(area: rect(762, 33, 750, 949), onScreen: true)
let under = F.Seen(area: rect(0, 30, 1512, 952), onScreen: true)
check("an ordinary window goes into full screen: made again; stays one: never", follows(nil, [plain, plain, there]) == [false, false, true] && follows(nil, [hidden]) == [true])
check("as it was: never", follows(.screen(book), [there, there, there]) == [false, false, false] && follows(.window, [hidden, hidden]) == [false, false])
check("another Space comes over it, and goes", follows(.screen(book), [hidden]) == [true] && follows(.window, [hidden, there]) == [false, true])
check("out of full screen: once a screen shows it", follows(.screen(book), [gone, gone, plain]) == [false, false, true] && follows(.window, [gone, plain]) == [false, true])
check("another part of the display: the second look that says so", follows(.screen(book), [half, half]) == [false, true])
check("what slides past in a moment: not", follows(.screen(book), [half, there, half, there, half, other]) == [false, false, false, false, false, false])
check("the menu bar shows and the toolbar is under it: not, for as long as it does", follows(.screen(book), [under, under, under, there]) == [false, false, false, false])
check("picked while it showed: once it is gone, the second look that says so", follows(.screen(under.area!), [under, there, there]) == [false, false, true])
check("lower and another edge too: another part", follows(.screen(book), [.init(area: rect(0, 30, 1512, 900), onScreen: true), .init(area: rect(0, 30, 1512, 900), onScreen: true)]) == [false, true]
      && follows(.screen(book), [.init(area: rect(0, 30, 750, 952), onScreen: true), .init(area: rect(0, 30, 750, 952), onScreen: true)]) == [false, true]
      && follows(.screen(book), [.init(area: rect(762, 30, 750, 952), onScreen: true), .init(area: rect(762, 30, 750, 952), onScreen: true)]) == [false, true])
check("a point or two is the same part", follows(.screen(book), [.init(area: book.insetBy(dx: 1, dy: 1), onScreen: true), .init(area: book.insetBy(dx: 1, dy: 1), onScreen: true)]) == [false, false])

// MARK: A Space comes back

/// Asked every 50 ms: when each way was asked, and what came. `by`: the ways that bring it, and after how long; `no`: those that say no at once.
func come(named: Bool, by: [F.Coming.Step: Double], no: Set<F.Coming.Step> = []) -> (asked: [F.Coming.Step], at: [Double], end: F.Coming.Step, time: Double) {
    var c = F.Coming(named: named), t = 0.0, refused = false, here = Double.infinity, asked: [F.Coming.Step] = [], at: [Double] = []
    for _ in 0..<200 {
        let step = c.next(onScreen: t >= here, elapsed: t, refused: refused)
        refused = false
        switch step {
        case .accessibility, .windowServer:
            asked.append(step); at.append(t)
            if no.contains(step) { refused = true; continue }
            if let d = by[step] { here = min(here, t + d) }
        case .here, .givenUp: return (asked, at, step, t)
        case .wait: break
        }
        t += F.Coming.look
    }
    return (asked, at, .wait, t)
}
check("Accessibility first where it names the window, and no more once it came", { let c = come(named: true, by: [.accessibility: 0.4]); return c.asked == [.accessibility] && c.end == .here && c.time < 0.5 }())
check("the window server first where it does not", { let c = come(named: false, by: [.windowServer: 0.4]); return c.asked == [.windowServer] && c.end == .here }())
check("the other a second later", { let c = come(named: true, by: [.windowServer: 0.4]); return c.asked == [.accessibility, .windowServer] && c.at[1] >= 1 && c.at[1] < 1.1 && c.end == .here }())
check("and at once when the first says no", { let c = come(named: false, by: [.accessibility: 0.4], no: [.windowServer]); return c.asked == [.windowServer, .accessibility] && c.at == [0, 0] && c.end == .here && c.time < 0.5 }())
check("neither: given up after 2.5 s", { let c = come(named: true, by: [:]); return c.asked.count == 2 && c.end == .givenUp && c.time >= 2.5 && c.time < 2.6 }())
check("both say no: at once", { let c = come(named: true, by: [:], no: [.accessibility, .windowServer]); return c.asked.count == 2 && c.end == .givenUp && c.time == 0 }())
check("a screen shows it already: nothing asked", { var c = F.Coming(named: true); return c.next(onScreen: true, elapsed: 0) == .here }())
check("one that comes as the time ends still came", { let c = come(named: true, by: [.accessibility: 2.45]); return c.end == .here }())

check("the log's lines", F.asItIsLine(app: "Notes", picture: .screen(book)) == "Full screen: Notes is in the Mac's full screen; it streams as it is, from (0,0,1512×982)."
      && F.asItIsLine(app: "Notes", picture: .window) == "Full screen: Notes is in the Mac's full screen, but another Space shows there; its window streams alone until its own does."
      && F.cameLine(app: "Notes", by: .windowServer, ms: 640) == "Spaces: Notes's window was in a Space no screen showed; it shows after 640 ms (the window server brought it)."
      && F.cameLine(app: "Notes", by: .accessibility, ms: 90).hasSuffix("90 ms (Accessibility brought it).")
      && F.stayedLine(app: "Notes") == "Spaces: Notes's window is in a Space no screen shows, and it did not come in 2.5 s.")

// MARK: An app in full screen that brings another one forward (Noah, 2026-12-25: the device follows, within a few seconds of
// its own tap, key or button, and only to one in full screen on the same display)

do {
    typealias H = F.Handover
    // Steam's Big Picture (7) and the game (9), by the log of 2026-12-25.
    let steam: UInt32 = 11200, game: UInt32 = 11235
    func watched(_ on: Bool, window: UInt32 = 11200, display: UInt32? = 5, pictured: Bool = true) -> H.Watched {
        H.Watched(window: window, pid: 7, display: display, onScreen: on, pictured: pictured)
    }
    func other(_ window: UInt32 = 11235, pid: Int32 = 9, display: UInt32? = 5, titled: Bool = true, size: CGFloat = 979 * 612) -> H.Other {
        H.Other(window: window, pid: pid, display: display, titled: titled, size: size)
    }
    /// Steam on the screen at 100, and what the look at `now` says.
    func judged(_ w: H.Watched?, _ others: [H.Other], front: Int32? = nil, on: Bool = true, input: Double? = 100.5, now: Double = 102) -> H.Verdict? {
        var h = H()
        check("on the screen: nothing", h.look(watched(true), others: [], front: 7, on: on, input: input, now: 100) == nil)
        return h.look(w, others: others, front: front, on: on, input: input, now: now)
    }
    check("Resume: the game, 1.5 s after the button", judged(watched(false), [other()]) == .follows(game, after: 1.5))
    check("4 s after the input: still followed", H.within == 4 && judged(watched(false), [other()], input: 98) == .follows(game, after: 4))
    check("later than that: not", judged(watched(false), [other()], input: 97.5) == .stays(game, .noInput(4.5)))
    check("no input of a device at all: not", judged(watched(false), [other()], input: nil) == .stays(game, .noInput(nil)))
    check("the switch off: not", judged(watched(false), [other()], on: false) == .stays(game, .off))
    check("the first app's window closed, or out of full screen: its own rules", judged(nil, [other()]) == nil && judged(watched(false, display: nil), [other()]) == nil)
    check("in full screen on another display: not", judged(watched(false), [other(display: 6)]) == nil && judged(watched(false), [other(display: nil)]) == nil)
    check("another window of the same app: not", judged(watched(false), [other(pid: 7)]) == nil)
    check("the first app shows still, beside another: not", judged(watched(true), [other()]) == nil)
    check("a desktop shows there, not an app: not", judged(watched(false), []) == nil)
    check("two side by side: the one in front, else the larger, else the older",
          judged(watched(false), [other(1, pid: 8, size: 10), other(2, pid: 9, size: 20)], front: 8) == .follows(1, after: 1.5)
          && judged(watched(false), [other(1, pid: 8, size: 10), other(2, pid: 9, size: 20)]) == .follows(2, after: 1.5)
          && judged(watched(false), [other(2, pid: 8), other(1, pid: 9)]) == .follows(1, after: 1.5))
    // Once for each time the Mac leaves it.
    var h = H()
    _ = h.look(watched(true), others: [], front: nil, on: true, input: nil, now: 0)
    check("a swipe at the Mac: said once", h.look(watched(false), others: [other()], front: nil, on: true, input: nil, now: 1) == .stays(game, .noInput(nil)))
    check("no second line, whatever a device presses later", h.look(watched(false), others: [other()], front: nil, on: true, input: 2.9, now: 3) == nil
          && h.look(watched(false), others: [other(3, pid: 4)], front: nil, on: true, input: 4.9, now: 5) == nil)
    _ = h.look(watched(true), others: [], front: nil, on: true, input: 4.9, now: 6)
    check("back on the screen, then judged anew", h.look(watched(false), others: [other()], front: nil, on: true, input: 7, now: 8) == .follows(game, after: 1))
    // A game that starts: its window on a desktop first, then in full screen.
    h = H()
    _ = h.look(watched(true), others: [], front: nil, on: true, input: nil, now: 0)
    check("a desktop on the way", h.look(watched(false), others: [], front: nil, on: true, input: 0.5, now: 2) == nil
          && h.look(watched(false, pictured: false), others: [other()], front: nil, on: true, input: 0.5, now: 3) == .follows(game, after: 2.5))
    h = H()
    _ = h.look(watched(true), others: [], front: nil, on: true, input: nil, now: 0)
    check("a desktop for long: left for good, so what comes there later is no app's doing", h.look(watched(false), others: [], front: nil, on: true, input: 9, now: 10) == nil
          && h.look(watched(false), others: [other()], front: nil, on: true, input: 11, now: 12) == nil)
    // Picked, and away again before the first look.
    h = H()
    check("its picture had it on the screen: judged at the first look", h.look(watched(false), others: [other()], front: nil, on: true, input: 1, now: 2) == .follows(game, after: 1))
    h = H()
    check("it never came to a screen: nothing left it", h.look(watched(false, pictured: false), others: [other()], front: nil, on: true, input: 1, now: 2) == nil)
    h = H()
    _ = h.look(watched(true, window: 1), others: [], front: nil, on: true, input: 1, now: 1)
    check("another window was on the screen, not this one", h.look(watched(false, window: steam, pictured: false), others: [other()], front: nil, on: true, input: 1, now: 2) == nil)
    // macOS's own untitled window as one goes into full screen.
    h = H()
    _ = h.look(watched(true), others: [], front: nil, on: true, input: nil, now: 0)
    check("untitled: a second look first", h.look(watched(false), others: [other(8, titled: false)], front: nil, on: true, input: 0.5, now: 1) == .waits)
    check("the app's own in its place: that one", h.look(watched(false), others: [other()], front: nil, on: true, input: 0.5, now: 1.8) == .follows(game, after: 1.3))
    h = H()
    _ = h.look(watched(true), others: [], front: nil, on: true, input: nil, now: 0)
    _ = h.look(watched(false), others: [other(titled: false)], front: nil, on: true, input: 0.5, now: 4)
    check("untitled still: followed, timed from when it came", h.look(watched(false), others: [other(titled: false)], front: nil, on: true, input: 0.5, now: 6) == .follows(game, after: 3.5))
    // The watched app back on the screen: what was seen before it is forgotten.
    h = H()
    _ = h.look(watched(true), others: [], front: nil, on: true, input: nil, now: 0)
    _ = h.look(watched(false), others: [other(titled: false)], front: nil, on: true, input: 0.5, now: 1)
    _ = h.look(watched(true), others: [], front: nil, on: true, input: 0.5, now: 2)
    check("an untitled one after the app was back: a second look again", h.look(watched(false), others: [other(titled: false)], front: nil, on: true, input: 2.5, now: 3) == .waits)
    h = H()
    _ = h.look(watched(true), others: [], front: nil, on: true, input: nil, now: 0)
    _ = h.look(watched(false), others: [other()], front: nil, on: true, input: nil, now: 1)
    _ = h.look(watched(true), others: [], front: nil, on: true, input: nil, now: 2)
    _ = h.look(watched(false, window: 1), others: [], front: nil, on: true, input: nil, now: 3)
    check("judged, back, another picked for a moment, picked again and left at once: judged anew",
          h.look(watched(false), others: [other()], front: nil, on: true, input: 4, now: 5) == .follows(game, after: 1))
    // The words.
    check("the line of one followed", H.followsLine(app: "Slay the Spire 2", from: "Steam Helper", device: "Noah’s iPhone Duo", after: 1.46)
          == "Full screen: Slay the Spire 2 came forward in full screen over Steam Helper, 1.5 s after Noah’s iPhone Duo's input; it streams now.")
    let stays = "Full screen: Slay the Spire 2 came forward in full screen over Steam Helper, which streams on: "
    check("the lines of one not followed", H.staysLine(app: "Slay the Spire 2", from: "Steam Helper", why: .off) == stays + "Follow apps in full screen is off."
          && H.staysLine(app: "Slay the Spire 2", from: "Steam Helper", why: .noInput(nil)) == stays + "no device sent a tap, a key or a button."
          && H.staysLine(app: "Slay the Spire 2", from: "Steam Helper", why: .noInput(37.04)) == stays + "a device's last tap, key or button was 37.0 s before, not within 4 s.")
    check("the switch's sentence is one", H.macNote.filter { $0 == "." }.count == 1 && H.macNote.hasSuffix("."))
}

// MARK: Random sessions on a stand-in Mac, with a copy of the catalog's and the coordinator's steps around the real functions

struct Random: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 { state = state &* 6364136223846793005 &+ 1442695040888963407; var x = state; x ^= x >> 33; x = x &* 0xff51afd7ed558ccd; x ^= x >> 33; return x }
}
struct StandIn {
    struct Win { var p: P; var screen: Int; var space: UInt64; var minimized = false; var before = CGRect.zero; var strip: UInt32? = nil; var isStripOf: UInt32? = nil }
    struct Screen { var frame: CGRect; var camera: CGFloat; var spaces: [(id: UInt64, full: Bool)]; var shown: UInt64; var last: UInt64 }
    var screens: [Screen], wins: [Win] = [], nextID: UInt32 = 100, nextSpace: UInt64 = 50
    var knowsSpaces = true
    /// A swipe's slide: the Space that showed on `screen` before it, whose windows the screen still has at the next look,
    /// `dx` points from their places (the log's 1,834; never under 40, so that no place is taken for the same).
    var slide: (screen: Int, space: UInt64, dx: CGFloat)? = nil

    func shows(_ w: Win) -> Bool { !w.minimized && screens[w.screen].shown == w.space }
    func slides(_ w: Win) -> Bool { slide.map { !w.minimized && w.screen == $0.screen && w.space == $0.space && !shows(w) } ?? false }
    var onScreen: [P] { wins.filter(shows).map(\.p) + wins.filter(slides).map { var p = $0.p; p.frame.origin.x += slide!.dx; return p } }
    /// The window server's answer, as the reader gets it.
    var raw: [[String: Any]] {
        screens.enumerated().map { i, s in
            func space(_ id: UInt64, _ full: Bool) -> [String: Any] {
                full ? ["id64": NSNumber(value: id), "type": n(4), "TileLayoutManager": ["TileSpaces": [["id64": NSNumber(value: id + 1000)]]]] : ["id64": NSNumber(value: id), "type": n(0)]
            }
            let now = s.spaces.first { $0.id == s.shown }!
            return ["Display Identifier": "S\(i)", "Current Space": space(now.id, now.full), "Spaces": s.spaces.map { space($0.id, $0.full) }]
        }
    }
    func spaces() -> MacSpaces? {
        guard knowsSpaces else { return nil }
        // Half of the full-screen windows are kept under the Space's tile, as macOS may.
        return MacSpaces.read(raw) { ids in Set(wins.filter { w in !w.minimized && (ids.contains(w.space) && (w.space % 2 == 0 || w.space < 50) || ids.contains(w.space + 1000) && w.space >= 50 && w.space % 2 == 1) }.map(\.p.id)) }
    }
    mutating func open(_ g: inout Random, pid: Int32) {
        let i = Int.random(in: 0..<screens.count, using: &g), s = screens[i]
        guard let space = s.spaces.first(where: { $0.id == s.shown }), !space.full else { return }
        let w = CGFloat.random(in: 200...900, using: &g).rounded(), h = CGFloat.random(in: 200...700, using: &g).rounded()
        let zoomed = Int.random(in: 0..<4, using: &g) == 0
        let f = zoomed ? rect(s.frame.minX, s.frame.minY + 33, s.frame.width, s.frame.height - 33)
            : rect(s.frame.minX + .random(in: 0...300, using: &g).rounded(), s.frame.minY + .random(in: 33...200, using: &g).rounded(), w, h)
        nextID += 1
        wins.insert(Win(p: win(nextID, f, title: Int.random(in: 0..<6, using: &g) == 0 ? "" : "W\(nextID)", pid: pid), screen: i, space: s.shown), at: 0)
    }
    mutating func enter(_ g: inout Random, _ k: Int) {
        guard !wins[k].minimized, wins[k].space < 50, wins[k].isStripOf == nil else { return }
        let i = wins[k].screen, s = screens[i]
        nextSpace += 1
        let at = s.spaces.firstIndex { $0.id == wins[k].space }!
        screens[i].spaces.insert((nextSpace, true), at: at + 1)
        screens[i].last = wins[k].space
        screens[i].shown = nextSpace
        wins[k].before = wins[k].p.frame
        let kind = Int.random(in: 0..<4, using: &g), top = s.frame.minY + s.camera, d = s.frame
        switch kind {
        case 0: wins[k].p.frame = rect(d.minX, d.minY + 122, d.width, d.height - 122)     // as Chrome's, by the log
        default: wins[k].p.frame = rect(d.minX, top, d.width, d.maxY - top)
        }
        wins[k].space = nextSpace
        if kind < 3 {
            nextID += 1
            wins[k].strip = nextID
            let h: CGFloat = kind == 0 ? 158 : kind == 1 ? 149 : 88
            var strip = win(nextID, rect(d.minX, kind == 0 ? d.minY : top, d.width, h), title: "", pid: wins[k].p.pid)
            strip.listable = h > 100
            wins.insert(Win(p: strip, screen: i, space: nextSpace, isStripOf: wins[k].p.id), at: 0)
        }
    }
    mutating func leave(_ id: UInt32) {
        guard let k = wins.firstIndex(where: { $0.p.id == id }), wins[k].space >= 50 else { return }
        let i = wins[k].screen, space = wins[k].space, at = screens[i].spaces.firstIndex { $0.id == space }!
        let back = screens[i].spaces[..<at].last { !$0.full }!.id
        wins.removeAll { $0.isStripOf == id }
        let j = wins.firstIndex { $0.p.id == id }!
        wins[j].p.frame = wins[j].before; wins[j].space = back; wins[j].strip = nil
        if screens[i].shown == space { screens[i].shown = back; screens[i].last = back }
        screens[i].spaces.removeAll { $0.id == space }
    }
    mutating func close(_ id: UInt32) { leave(id); wins.removeAll { $0.p.id == id } }
    mutating func show(_ i: Int, _ space: UInt64) {
        // By the numbers at hand, not the generator: the sessions' steps stay the ones they were before the slides.
        if screens[i].shown != space {
            slide = (i, screens[i].shown, CGFloat(40 + Int((space &* 131 &+ UInt64(nextID) &* 17) % 1900)) * (nextID % 2 == 0 ? 1 : -1))
        }
        screens[i].shown = space
        if screens[i].spaces.contains(where: { $0.id == space && !$0.full }) { screens[i].last = space }
    }
    /// What a device's list should have, by the rule in words.
    func expected(_ streaming: UInt32?) -> (listed: Set<UInt32>, full: Set<UInt32>) {
        var listed: Set<UInt32> = [], full: Set<UInt32> = []
        for w in wins where w.isStripOf == nil && !w.minimized {
            let s = screens[w.screen], covered = s.spaces.contains { $0.id == s.shown && $0.full } && w.space == s.last
            if w.space >= 50 { full.insert(w.p.id) }
            if shows(w) || slides(w) || w.space >= 50 || covered || w.p.id == streaming { listed.insert(w.p.id) }
        }
        return (listed, full)
    }
}

var looks = 0, restarts = 0, brought = 0, slidAway = 0, slidToolbars = 0
for seed in 0..<3000 {
    var g = Random(state: UInt64(seed) &* 2654435761 &+ 7)
    let count = Int.random(in: 1...3, using: &g)
    var x: CGFloat = 0
    var mac = StandIn(screens: (0..<count).map { i in
        let f = i == 0 ? book : rect(x, 0, [1920, 2560].randomElement(using: &g)!, [1080, 1440].randomElement(using: &g)!)
        x = f.maxX
        let desks = (0..<Int.random(in: 1...3, using: &g)).map { (id: UInt64(1 + i * 10 + $0), full: false) }
        return StandIn.Screen(frame: f, camera: i == 0 ? 33 : 0, spaces: desks, shown: desks[0].id, last: desks[0].id)
    })
    var last: [String: UInt64] = [:]
    var active: UInt32?, running: F.Picture?, follow = F.Follow()
    let stages = Bool.random(using: &g)
    var tabs: [CatalogWindows.Tab] = []
    for _ in 0..<40 {
        let ids = mac.wins.filter { $0.isStripOf == nil }.map(\.p.id)
        switch Int.random(in: 0..<12, using: &g) {
        case 0...2: mac.open(&g, pid: Int32.random(in: 1...3, using: &g))
        case 3...4: if let k = mac.wins.indices.filter({ mac.wins[$0].isStripOf == nil && mac.shows(mac.wins[$0]) }).randomElement(using: &g) { mac.enter(&g, k) }
        case 5: if let id = ids.randomElement(using: &g) { mac.leave(id) }
        case 6: if let id = ids.randomElement(using: &g) { mac.close(id) }
        case 7: if let k = mac.wins.indices.filter({ mac.wins[$0].isStripOf == nil && mac.wins[$0].space < 50 }).randomElement(using: &g) { mac.wins[k].minimized.toggle() }
        case 8...9:
            let i = Int.random(in: 0..<count, using: &g)
            mac.show(i, mac.screens[i].spaces.randomElement(using: &g)!.id)
        default:
            // A device picks a window its list has: its Space shows, then the window streams the rule's way.
            let list = mac.expected(active).listed
            if let id = list.sorted().randomElement(using: &g), let w = mac.wins.first(where: { $0.p.id == id }) {
                if !mac.shows(w) { mac.show(w.screen, w.space); brought += 1 }
                active = id
                running = F.way(fullScreen: w.space >= 50, onSills: false, stages: stages) == .asItIs ? .screen(CatalogWindows.area(w.p, among: mac.onScreen)) : nil
                follow = F.Follow()
            }
        }
        if let id = active, mac.wins.first(where: { $0.p.id == id }).map({ $0.minimized }) ?? true { active = nil; running = nil }
        // The catalog's look: the one a swipe sets off has the windows of the Space that goes too (the slide).
        looks += 1
        let sliding = mac.wins.filter(mac.slides)
        if sliding.contains(where: { $0.space >= 50 }) { slidAway += 1 }
        if sliding.contains(where: { $0.isStripOf != nil && $0.p.listable }) { slidToolbars += 1 }
        let on = mac.onScreen
        var spaces = mac.spaces()!
        spaces.minimized = Set(mac.wins.filter(\.minimized).map(\.p.id))
        last = spaces.desktops(after: last)
        let covered = spaces.covered(last: last), shown = Set(on.map(\.id))
        let asks = CatalogWindows.asksForAll(onScreen: shown, spaces: spaces, covered: covered, streaming: active)
        let l = look(on, asks ? mac.wins.map(\.p) : [], spaces, mac.screens.map(\.frame), covered: covered, streaming: active)
        let listed = Set(on.filter { $0.listable && !l.strips.contains($0.id) }.map(\.id)).union(l.away)
        let want = mac.expected(active)
        check("seed \(seed): the list \(listed.sorted()) is \(want.listed.sorted())\(sliding.isEmpty ? "" : " (a Space slides away)")", listed == want.listed)
        check("seed \(seed): in full screen \(l.fullScreen.keys.sorted()) are \(want.full.sorted())", Set(l.fullScreen.keys) == want.full)
        for (id, area) in l.fullScreen {
            let s = mac.screens[mac.wins.first { $0.p.id == id }!.screen]
            check("seed \(seed): its part of its display is all below the camera: \(area)", area.maxY == s.frame.maxY && area.width == s.frame.width
                  && (area.minY == s.frame.minY || area.minY == s.frame.minY + s.camera))
        }
        // The windows in the Dock, listed and marked: every one an app's own, no other.
        let dock = CatalogWindows.minimized(spaces.minimized, onScreen: shown, all: mac.wins.map(\.p))
        check("seed \(seed): in the Dock \(dock.sorted())", dock == Set(mac.wins.filter { $0.minimized && $0.isStripOf == nil }.map(\.p.id)) && dock.isDisjoint(with: listed))
        // No tab ever switched here, so no window follows another: one minimized is not replaced by the next at its place.
        func tab(_ p: P) -> CatalogWindows.Tab { .init(id: p.id, pid: p.pid, x: p.frame.minX, y: p.frame.minY, width: p.frame.width, height: p.frame.height) }
        let now = on.filter { listed.contains($0.id) }.map(tab)
        let known = Set(mac.wins.map(\.p.id))
        let swaps = CatalogWindows.tabSwaps(from: tabs.filter { t in known.contains(t.id) }, to: now, away: spaces.open.union(spaces.minimized).subtracting(shown))
        check("seed \(seed): nothing followed: \(swaps)", swaps.isEmpty)
        tabs = mac.wins.map(\.p).filter { listed.contains($0.id) }.map(tab)      // the catalog keeps every tile's, away or not
        // The coordinator's follow: at rest within two looks, and then what a device sees is what the rule says.
        if let id = active, listed.contains(id) {
            for turn in 0..<4 {
                let s = F.Seen(area: l.fullScreen[id], onScreen: !l.away.contains(id))
                if follow.restarts(running: running, seen: s) {
                    restarts += 1
                    check("seed \(seed): it settles", turn < 3)
                    running = F.way(fullScreen: l.fullScreen[id] != nil, onSills: false, stages: stages) == .asItIs ? F.picture(s) : nil
                    follow = F.Follow()
                } else if turn >= 2 {
                    let shouldBe: F.Picture? = l.fullScreen[id].map { s.onScreen ? .screen($0) : .window }
                    check("seed \(seed): \(String(describing: running)) is \(String(describing: shouldBe))", running == shouldBe || (l.fullScreen[id] == nil && !s.onScreen))
                }
            }
        }
        mac.slide = nil     // over by the next look
    }
}
check("the sessions had something in them: \(looks) looks, \(restarts) restarts, \(brought) Spaces brought", looks == 120_000 && restarts > 1000 && brought > 1000)
check("and slides: \(slidAway) looks with a full-screen Space sliding away, \(slidToolbars) of them with a toolbar's window a tile would be made of",
      slidAway > 300 && slidToolbars > 100)

// MARK: The host goes by it, in one place

let root = FileManager.default.currentDirectoryPath
func text(_ p: String) -> String { (try? String(contentsOfFile: root + "/" + p, encoding: .utf8)) ?? "" }
let host = text("Sources/SillHost/StreamCoordinator.swift"), catalog = text("Sources/SillHost/WindowCatalog.swift"), stage = text("Sources/SillHost/VirtualStage.swift")
func occurrences(_ a: String, _ b: String) -> Int { b.components(separatedBy: a).count - 1 }
check("the decision is asked once, before anything is staged, sized or raised for it", occurrences("FullScreenPick.way(", host) == 1 && host.contains("            if way == .asItIs {\n")
      && host.contains("            } else if way == .stage {\n") && host.contains("            if way != .asItIs, sourceRect == nil {\n"))
if let from = host.range(of: "            if way == .asItIs {\n"), let to = host.range(of: "            } else if way == .stage {\n") {
    let branch = String(host[from.upperBound..<to.lowerBound])
    check("as it is: nothing takes it out of full screen, moves it or sizes it", !branch.contains("leaveFullScreen") && !branch.contains("fitToViewport") && !branch.contains("resize(")
          && !branch.contains(".move(") && !branch.contains("stage.prepare") && !branch.contains(".perform(") && branch.contains("activateAndRaise(window: w)"))
} else { check("the branch is there", false) }
check("an app brought forward is followed before the first one's picture is made again", host.contains("        if followsBroughtApp() { return }\n        if followsFullScreen() {\n"))
if let from = host.range(of: "    private func follow(broughtApp id: CGWindowID"), let to = host.range(of: "    private func lastDeviceInput()") {
    let body = String(host[from.upperBound..<to.lowerBound])
    check("followed without raising anything: the Mac's own apps did it", body.contains("await select(.window(id), why: .broughtForward(by: first, device: device))") && !body.contains("bringForward")
          && !body.contains("activateAndRaise") && body.contains("active == was"))
} else { check("the follow is there", false) }
check("not while Sill itself takes the Mac from Space to Space", host.contains("guard !switching, !shuttingDown, !goingBack, !pressingElsewhere, lockAllowed.windows else { return false }"))
check("a tap, a click, a key and text are a device's input, a move and a scroll not", host.contains("case .buttonDown, .buttonUp, .keyDown, .text: pressedAt[device] = "))
check("a viewport sizes nothing there", host.contains("if asItIs != nil { return }\n"))
check("the menu bar is in the picture while macOS shows it", host.contains("if #available(macOS 14.2, *) { filter.includeMenuBar = true }"))
check("the lights reach a window by its ID, listed or not", host.contains("if found == nil { found = await catalog.resolveWindow(id: cmd.id) }"))
check("a thumbnail tapped with Bring Windows to the Desktop on: by itself at once, the Desktop not shown first",
      host.range(of: "if let id = listed, catalog.fullScreen[id] != nil {").map { a in host.range(of: "if active != .desktop { await handlePick(.desktop, why: .picked(device: device, fromNothing: active == .none)) }").map { a.lowerBound < $0.lowerBound } ?? false } ?? false)
check("the list leaves the toolbar's window out and marks what is in full screen", catalog.contains("filter { $1.listable && !strips.contains($1.id) }")
      && catalog.contains("if look.fullScreen[w.windowID] != nil { info.fullScreen = true }"))
check("the list has the windows in the Dock marked, and nothing that streams or launches one goes by them",
      catalog.contains("if inDock.contains(w.windowID) { info.minimized = true }") && catalog.contains("infos = newListed.filter { $0.minimized != true }")
      && catalog.contains("windows = everyListed.filter { !inDock.contains($0.windowID) }") && host.contains("WindowList(macName: macName, windows: catalog.listed,"))
check("minimized while it streams: the Desktop, by the host itself, for no device asks while the window is listed",
      host.contains("if catalog.minimized[id] != nil { missingPolls = 0; await select(.desktop, why: .minimized); return }"))
check("a pick brings it out before anything that streams is touched", host.range(of: "guard await bringOutOfDock(id), picks == mine else { return }").map { a in
      host[a.upperBound...].prefix(200).contains("await handlePick(source, why: why, asked: asked, caller: caller)") } == true)
check("the stage makes no display for a window in the Mac's full screen", stage.contains("if placement?.windowID != p.windowID, WindowSizer.isFullScreen(p.element) { throw Failure.inFullScreen }\n\n        // (3)"))

print("\(passes) passed, \(fails) failed; \(looks) looks, \(restarts) pictures made again, \(brought) Spaces brought, \(slidAway) slides away from a full screen")
exit(fails == 0 ? 0 : 1)
