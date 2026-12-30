// Bring Windows to the Desktop (Noah, 2026-12-15; StreamProtocol's DesktopPick, the host's DesktopBring): the device's rules
// (when a pick sends kind 54, when the old Open Apps on the Virtual Desktop still applies, the switch's first value carried
// over from the Mac's old setting, the defaults, the keys, the words), the host's (when a launch is a plain pick, which
// Desktop a window comes to, which window, where it goes and how it fills, its way there over a stand-in Mac judged by where
// it is read back, the Virtual Desktop's home kept, the lines, a test host's said apps), then 20,000 random windows brought
// against the rules' sentences. Compiled with VirtualDesktopApps.swift, DesktopWindowLedger.swift, WindowPairs.swift and WindowRestore.swift
// (Tests/checks/desktop-pick/run.sh).
import CoreGraphics
import Foundation

var failures = 0
var passed = 0
func check(_ ok: Bool, _ what: String) {
    if ok { passed += 1 } else { failures += 1 }
    print("\(ok ? "ok  " : "FAIL") \(what)")
}
func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x, y: y, width: w, height: h) }
typealias DP = DesktopPick
typealias DB = DesktopBring
typealias VA = VirtualDesktopApps

// MARK: The device: when a pick brings, the old way, the first value

check(DP.generation == 1, "the generation: 1")
check(DP.defaultOn && DP.fillDefaultOn, "both switches on by default (Noah, 2026-12-15)")
check(Set([DP.switchKey, DP.fillKey, DP.seededKey]).count == 3 && DP.switchKey == "bringWindowsToDesktop" && DP.fillKey == "bringWindowsFill"
      && DP.seededKey == "bringWindowsToDesktopSeeded", "three keys of their own")
for host in [nil, 0, 1, 2] as [Int?] {
    let offered = (host ?? 0) >= 1
    check(DP.offered(host: host) == offered, "offered by a host saying \(host.map(String.init) ?? "nothing"): \(offered)")
    for on in [false, true] {
        check(DP.brings(on: on, host: host) == (on && offered), "brings: switch \(on ? "on" : "off"), host \(host.map(String.init) ?? "nil"): \(on && offered)")
    }
    for opens in [false, true] {
        check(DP.legacyOpensThere(host: host, opensAppsOnVirtualDesktop: opens) == (!offered && opens),
              "the old Apps list on the Virtual Desktop: host \(host.map(String.init) ?? "nil"), the Mac opening there \(opens): \(!offered && opens)")
    }
}
for seeded in [false, true] {
    for mac in [nil, false, true] as [Bool?] {
        let want: Bool? = seeded ? nil : mac
        check(DP.seed(seeded: seeded, macApps: mac) == want,
              "the first value: \(seeded ? "seeded" : "not seeded"), the Mac's old setting \(mac.map { $0 ? "on" : "off" } ?? "not said"): \(want.map { $0 ? "on" : "off" } ?? "nothing stored")")
    }
}

// MARK: The device's words, and the Mac's

check(DP.row == "Bring Windows to the Desktop" && DP.fillRow == "Fill the Desktop", "the rows' titles")
check(DP.footnote(on: true, fill: true) == "A window or app you pick comes to the Desktop you’re showing, in front and filling it; the menu bar and Dock stay in view.",
      "the footnote, on and filling")
check(DP.footnote(on: true, fill: false) == "A window or app you pick comes to the Desktop you’re showing, in front, at its own size.", "the footnote, on, its own size")
check(DP.footnote(on: false, fill: true) == DP.footnote(on: false, fill: false)
      && DP.footnote(on: false, fill: true) == "A window or app you pick shows by itself. Turn this on to bring it to the Desktop you’re showing instead.",
      "the footnote, off (Fill the Desktop not shown)")
check(DP.needsNewerMac(mac: "Studio") == "Needs a newer Sill for Mac on Studio." && DP.needsNewerMac(mac: "") == "Needs a newer Sill for Mac on the Mac.",
      "an older Mac's line")
check(DP.macFootnote.hasPrefix("A device with Bring Windows to the Desktop on (in its own Settings) brings a window it picks to the Desktop it shows")
      && DP.macFootnote.contains("Fill the Desktop") && DP.macFootnote.hasSuffix("goes back where it was when the Virtual Desktop goes."),
      "the Mac's footnote")
for s in [DP.row, DP.fillRow, DP.footnote(on: true, fill: true), DP.footnote(on: true, fill: false), DP.footnote(on: false, fill: false), DP.macFootnote] {
    check(!s.lowercased().contains("movie") && !s.contains("'"), "no \"movie\", curly apostrophes: \(s.prefix(40))…")
}

// MARK: The host: when a launch is a plain pick

for knows in [false, true] { for appsOn in [false, true] { for shown in [false, true] { for exists in [false, true] {
    let want: VA.Route = !knows && appsOn && shown && exists ? .virtualDesktop : .pick
    check(DB.launchRoute(knows: knows, appsOn: appsOn, shown: shown, exists: exists) == want,
          "launch: \(knows ? "a device with the switch" : "a 0.7.x device"), apps \(appsOn ? "on" : "off"), \(shown ? "shown" : "not shown"), \(exists ? "made" : "not made"): \(want)")
} } } }

// MARK: Which Desktop

// A MacBook's display, a monitor right of it, and the Virtual Desktop right of that, each with its visible area.
let mainD = r(0, 0, 1512, 982), mainArea = r(0, 38, 1512, 944)
let monD = r(1512, -200, 2560, 1440), monArea = r(1512, -175, 2560, 1415)
let vdD = r(4072, 0, 1218, 800), vdArea = r(4072, 25, 1218, 775)
let screens = [mainD, monD, vdD]
let displayAreas = [(mainD, mainArea), (monD, monArea), (vdD, vdArea)]
func area(_ d: CGRect) -> CGRect { displayAreas.first { $0.0 == d }!.1 }

check(DB.target(virtual: true, virtualDesktop: vdD, stop: monD, stopName: "DELL", main: mainD) == DB.Target(frame: vdD, name: "the Virtual Desktop", virtual: true),
      "target: the Virtual Desktop's stop, made: its display")
check(DB.target(virtual: true, virtualDesktop: nil, stop: monD, stopName: "DELL", main: mainD) == nil, "target: the Virtual Desktop's stop not made yet: none (waited for)")
check(DB.target(virtual: true, virtualDesktop: .zero, stop: nil, stopName: nil, main: mainD) == nil, "target: the Virtual Desktop of no size: none")
check(DB.target(virtual: false, virtualDesktop: vdD, stop: monD, stopName: "DELL U2723QE", main: mainD) == DB.Target(frame: monD, name: "DELL U2723QE", virtual: false),
      "target: a monitor's stop, by its name")
check(DB.target(virtual: false, virtualDesktop: nil, stop: monD, stopName: "", main: mainD)?.name == "the main display"
      && DB.target(virtual: false, virtualDesktop: nil, stop: monD, stopName: nil, main: nil)?.frame == monD, "target: a stop with no name")
check(DB.target(virtual: false, virtualDesktop: nil, stop: nil, stopName: nil, main: mainD) == DB.Target(frame: mainD, name: "the main display", virtual: false),
      "target: no stop (never stepped, one display): the main display")
check(DB.target(virtual: false, virtualDesktop: nil, stop: .zero, stopName: "x", main: mainD)?.frame == mainD, "target: a stop of no size: the main display")
check(DB.target(virtual: false, virtualDesktop: nil, stop: nil, stopName: nil, main: nil) == nil, "target: nothing at all: none")

// MARK: Which window

func w(_ id: CGWindowID, _ f: CGRect, main: Bool = false, standard: Bool = true, full: Bool = false) -> VA.Window {
    VA.Window(id: id, frame: f, main: main, standard: standard, fullScreen: full)
}
let onMain = r(100, 100, 800, 600), onMon = r(1700, 0, 800, 600), onVD = r(4200, 100, 600, 400)
check(DB.choose(7, in: [w(7, onMain)], target: monD, among: screens) == .move(7), "a thumbnail's window elsewhere: moved")
check(DB.choose(7, in: [w(7, onMon)], target: monD, among: screens) == .there(7), "a thumbnail's window there already: forward")
check(DB.choose(7, in: [w(7, onMain, full: true)], target: monD, among: screens) == .fullScreen(7), "a thumbnail's window in full screen: by itself")
check(DB.choose(7, in: [w(7, onMon, full: true)], target: monD, among: screens) == .fullScreen(7), "in full screen on that display too: by itself")
check(DB.choose(7, in: [w(7, onMain, standard: false)], target: monD, among: screens) == .cannotMove(7), "a panel, or no Accessibility window: by itself")
check(DB.choose(7, in: [w(7, onMain, standard: false, full: true)], target: monD, among: screens) == .cannotMove(7), "not one Sill can move comes first")
check(DB.choose(7, in: [w(8, onMain)], target: monD, among: screens) == .none, "a thumbnail's window no longer on screen: none")
// Two windows of one app, both filling the Desktop (Fill the Desktop gives each the same frame): a tap brings forward the
// one tapped. Until 2026-12-30 each took the first Accessibility window with its frame, so the first came forward again.
do {
    typealias Seen = WindowPairs.Seen
    let filled = DB.filled(CGRect(x: 0, y: 25, width: 1512, height: 957)), small = r(100, 100, 700, 500)
    func s(_ title: String, _ frame: CGRect? = nil) -> Seen { Seen(frame: frame ?? filled, title: title) }
    check(DB.own([s("News"), s("Mail")], among: [s("News"), s("Mail")]) == [0, 1], "two windows filling the Desktop: each its own")
    check(DB.own([s("News"), s("Mail")], among: [s("Mail"), s("News")]) == [1, 0], "...by their titles, whatever the order")
    check(DB.own([s("New Tab"), s("New Tab")], among: [s("New Tab"), s("New Tab")]) == [0, 1], "...of one title: front to back")
    check(DB.own([s("News"), s("Mail"), s("Old", small)], among: [s("Old", small), s("News"), s("Mail")]) == [1, 2, 0], "a third at its own frame stays itself")
    check(DB.own([s(""), s("")], among: [s("")]) == [0, 0], "a layer laid over a window without a title: both are that window, as before")
    check(DB.own([s(""), s("News")], among: [s("News - App")]) == [0, 0], "...or over one Accessibility names otherwise")
    check(DB.own([s(""), s("News"), s("Mail")], among: [s("News"), s("Mail")]) == [nil, 0, 1], "...over one of two: neither window loses its own to it")
    check(DB.own([s(""), s("News"), s("Mail")], among: [s("News - App"), s("Mail")]) == [nil, 0, 1], "...and where Accessibility names that one otherwise: the window with a title still chooses before the layer")
    check(DB.own([s("News")], among: [s("News", small)]) == [nil], "none at its frame: none")
    check(DB.own([s("News"), s("Mail")], among: []) == [nil, nil], "Accessibility has none: none")
    // Tapped in turn over a stand-in app: the front one is listed first by both the window server and Accessibility.
    for (from, titles) in [("two titles", ["News", "Mail"]), ("one title", ["New Tab", "New Tab"]), ("three", ["A", "B", "A"])] {
        var order = Array(titles.indices)       // front to back
        var wrong = 0
        for tap in [1, 0, 1, titles.count - 1, 0, 1, 1, 0] {
            let seen = order.map { s(titles[$0]) }
            if let at = DB.own(seen, among: seen)[order.firstIndex(of: tap)!] { let raised = order.remove(at: at); order.insert(raised, at: 0) }
            if order[0] != tap { wrong += 1 }
        }
        check(wrong == 0, "tapped in turn, \(from): each tap brings forward the window tapped (\(wrong) of 8 did not)")
    }
}
check(DB.choose(7, in: [w(8, onMain, main: true), w(7, onMain)], target: monD, among: screens) == .move(7), "the thumbnail's own window, not the app's main")
check(DB.choose(nil, in: [w(1, onMain), w(2, onMain, main: true)], target: monD, among: screens) == .move(2), "an app: its main window")
check(DB.choose(nil, in: [w(1, onMain), w(2, onMon)], target: monD, among: screens) == .there(2), "an app: one there already first")
check(DB.choose(nil, in: [w(1, onMain, main: true, full: true)], target: monD, among: screens) == .fullScreen(1), "an app in full screen only: by itself")
check(DB.choose(nil, in: [w(1, onMon, main: true, full: true)], target: monD, among: screens) == .fullScreen(1), "an app in full screen on that display: by itself, never filled")
check(DB.choose(nil, in: [w(2, onMon), w(1, onMon, main: true, full: true)], target: monD, among: screens) == .there(2), "an ordinary window of its in front there: forward")
check(DB.choose(nil, in: [w(1, onMain, standard: false)], target: monD, among: screens) == .none, "an app with a panel alone: none (opened, waited for)")
check(DB.choose(nil, in: [], target: vdD, among: screens) == .none, "an app with no window: none")
check(DB.choose(nil, in: [w(1, onVD)], target: vdD, among: screens) == .there(1) && DB.choose(nil, in: [w(1, onVD)], target: mainD, among: screens) == .move(1),
      "an app on the Virtual Desktop: there for it, moved for the main display")

// MARK: How: the frames

check(DB.filled(mainArea) == mainArea && DB.filled(r(0.5, 37.2, 1511, 944.9)) == r(1, 38, 1510, 944), "filled: the area in whole points, inside it")
check(DB.filled(r(10.2, 10.2, 0.5, 0.5)).width == 0 && DB.filled(r(10.2, 10.2, 0.5, 0.5)).height == 0, "filled: never a negative side")
check(DB.centred(CGSize(width: 400, height: 300), in: mainArea) == r(556, 360, 400, 300), "centred: in the middle, whole points")
check(DB.centred(CGSize(width: 401, height: 301), in: mainArea) == r(556, 360, 401, 301), "centred: an odd size rounded")
check(DB.centred(CGSize(width: 2000, height: 1200), in: mainArea) == r(0, 38, 2000, 1200), "centred: larger than the area: at its top left")
check(DB.centred(CGSize(width: 2000, height: 300), in: mainArea) == r(0, 360, 2000, 300), "centred: wider only: at its left, centred up and down")
check(DB.spot(onMain, from: mainArea, to: monArea, fill: true, there: false) == monArea, "spot: filling, from anywhere")
check(DB.spot(onMon, from: monArea, to: monArea, fill: true, there: true) == monArea, "spot: filling, there already")
check(DB.spot(onMon, from: monArea, to: monArea, fill: false, there: true) == onMon, "spot: there already, its own size: where it is")
check(DB.spot(onMain, from: mainArea, to: monArea, fill: false, there: false) == VA.placed(onMain, from: mainArea, to: monArea), "spot: moved, its own size: its share")
check(DB.spot(r(0, 38, 1512, 944), from: mainArea, to: vdArea, fill: false, there: false).size == vdArea.size, "spot: larger than the area: made to fit")
check(DB.sameSize(CGSize(width: 100, height: 100), CGSize(width: 101, height: 99)) && !DB.sameSize(CGSize(width: 100, height: 100), CGSize(width: 102, height: 100)),
      "the same size give or take a point")

// MARK: How: a stand-in Mac

/// The windows as Accessibility would move them: a window that `refuses` keeps its frame; one that is `fixed` takes a
/// position but not a size (macOS's -25200); one its app `keeps` takes nothing and answers yes; `minSize` holds a size up.
struct Mac: DesktopWindowLedger.Access {
    var frames: [CGWindowID: CGRect] = [:]
    var refuses: Set<CGWindowID> = []
    var fixed: Set<CGWindowID> = []
    var keeps: Set<CGWindowID> = []
    var maxSize: [CGWindowID: CGSize] = [:]
    var fullScreen: Set<CGWindowID> = []
    var puts = 0
    func frame(_ w: CGWindowID) -> CGRect? { frames[w] }
    func isFullScreen(_ w: CGWindowID) -> Bool { fullScreen.contains(w) }
    func isListed(_ w: CGWindowID) -> Bool { frames[w] != nil }
    func visibleArea(around f: CGRect) -> CGRect? {
        func overlap(_ d: CGRect) -> CGFloat { let i = d.intersection(f); return i.isNull ? 0 : i.width * i.height }
        guard let d = screens.max(by: { overlap($0) < overlap($1) }), overlap(d) > 0 else { return nil }
        return area(d)
    }
    mutating func setPosition(_ w: CGWindowID, _ p: CGPoint) -> WindowRestore.Write {
        guard var f = frames[w] else { return .refused(-25202) }
        if refuses.contains(w) { return .refused(-25200) }
        if keeps.contains(w) { return .done }
        f.origin = p; frames[w] = f
        return .done
    }
    mutating func setSize(_ w: CGWindowID, _ s: CGSize) -> WindowRestore.Write {
        guard var f = frames[w] else { return .refused(-25202) }
        if refuses.contains(w) || fixed.contains(w) { return .refused(-25200) }
        if keeps.contains(w) { return .done }
        let m = maxSize[w] ?? CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        f.size = CGSize(width: min(s.width, m.width), height: min(s.height, m.height)); frames[w] = f
        return .done
    }
    mutating func put(_ w: CGWindowID, at frame: CGRect) -> Bool {
        puts += 1
        guard frames[w] != nil else { return true }
        let a = setPosition(w, frame.origin), b = setSize(w, frame.size)
        return a == .done && b == .done
    }
    func name(_ w: CGWindowID) -> String { "window \(w)" }
    mutating func leaveFullScreen(_ w: CGWindowID) -> Bool { fullScreen.remove(w); return true }
    mutating func goFullScreen(_ w: CGWindowID) -> Bool { fullScreen.insert(w); return true }
}

func bring(_ mac: inout Mac, _ id: CGWindowID, to t: CGRect, fill: Bool, home: Bool, homes: inout VA.Homes) -> DB.Brought {
    DB.bring(id, id, to: t, area: area(t), screens: screens, fill: fill, keepsHome: home, on: &mac, homes: &homes)
}

var mac = Mac()
var homes = VA.Homes()
mac.frames[1] = onMain
check(bring(&mac, 1, to: monD, fill: false, home: false, homes: &homes) == .moved(from: onMain, to: VA.placed(onMain, from: mainArea, to: monArea))
      && homes.isEmpty, "moved to a monitor at its share, its own size; no home kept (it stays where it was put)")
mac.frames[1] = onMain
check(bring(&mac, 1, to: monD, fill: true, home: false, homes: &homes) == .moved(from: onMain, to: monArea), "moved to a monitor, filling its area")
mac.frames[2] = onMain
check(bring(&mac, 2, to: vdD, fill: false, home: true, homes: &homes) == .moved(from: onMain, to: VA.placed(onMain, from: mainArea, to: vdArea))
      && homes.home(2) == onMain, "moved to the Virtual Desktop: its home kept, where it was")
mac.frames[3] = onMon
mac.puts = 0
check(bring(&mac, 3, to: monD, fill: false, home: false, homes: &homes) == .stayed(onMon) && mac.puts == 0, "there already, its own size: left as it is, nothing put")
mac.frames[3] = onMon
check(bring(&mac, 3, to: monD, fill: true, home: false, homes: &homes) == .stayed(monArea), "there already, filling: filled")
mac.frames[4] = onVD
check(bring(&mac, 4, to: vdD, fill: true, home: true, homes: &homes) == .stayed(vdArea) && homes.home(4) == nil, "on the Virtual Desktop already: no home kept")
mac.frames[5] = onMain; mac.fixed.insert(5)
check(bring(&mac, 5, to: monD, fill: true, home: false, homes: &homes) == .moved(from: onMain, to: DB.centred(onMain.size, in: monArea)),
      "one that cannot resize: its size, centred")
mac.frames[6] = onMain; mac.maxSize[6] = CGSize(width: 1600, height: 900)
check(bring(&mac, 6, to: monD, fill: true, home: false, homes: &homes) == .moved(from: onMain, to: DB.centred(CGSize(width: 1600, height: 900), in: monArea)),
      "one held to a largest size: the size it took, centred")
mac.frames[11] = onMain; mac.maxSize[11] = CGSize(width: 400, height: 300)
let share11 = VA.placed(onMain, from: mainArea, to: monArea)
check(bring(&mac, 11, to: monD, fill: false, home: false, homes: &homes) == .moved(from: onMain, to: CGRect(origin: share11.origin, size: CGSize(width: 400, height: 300))),
      "its own size, held smaller by the app: left at its share's corner, never centred (only Fill the Desktop centres)")
mac.frames[7] = onMain; mac.refuses.insert(7)
check(bring(&mac, 7, to: monD, fill: true, home: true, homes: &homes) == .refused && homes.home(7) == nil && mac.frames[7] == onMain, "refused: nothing kept, left")
mac.frames[8] = onMain; mac.keeps.insert(8)
check(bring(&mac, 8, to: vdD, fill: false, home: true, homes: &homes) == .refused && homes.home(8) == nil, "kept where it was by its app: refused, judged by where it is")
check(bring(&mac, 99, to: monD, fill: true, home: false, homes: &homes) == .gone, "no frame: gone")
mac.frames[9] = onMon; mac.fixed.insert(9)
check(bring(&mac, 9, to: monD, fill: true, home: false, homes: &homes) == .stayed(DB.centred(onMon.size, in: monArea)), "there already, cannot resize: centred there")
// A window Fill the Desktop leaves at its own size, and one at its largest, never jump to the area's corner.
do {
    var m = Mac(), h = VA.Homes()
    m.frames[1] = onMain
    let one = DB.bring(1, 1, to: monD, area: monArea, screens: screens, fill: true, takesFill: false, keepsHome: false, on: &m, homes: &h)
    check(one == .moved(from: onMain, to: DB.centred(onMain.size, in: monArea)) && m.puts == 1, "its zoom button off, though it could be sized: moved once, centred at its own size")
    let two = DB.bring(1, 1, to: monD, area: monArea, screens: screens, fill: true, takesFill: false, keepsHome: false, on: &m, homes: &h)
    check(two == .stayed(DB.centred(onMain.size, in: monArea)) && m.puts == 1, "and picked again: not touched")
    m.frames[2] = onMon; m.fixed.insert(2)
    let was = m.puts
    check(bring(&m, 2, to: monD, fill: true, home: false, homes: &h) == .stayed(DB.centred(onMon.size, in: monArea)) && m.puts == was + 1, "there already, takes no size: put once, in the middle")
    check(bring(&m, 2, to: monD, fill: true, home: false, homes: &h) == .stayed(DB.centred(onMon.size, in: monArea)) && m.puts == was + 1, "and picked again: not moved")
    m.frames[3] = onMon; m.maxSize[3] = CGSize(width: 900, height: 700)
    _ = bring(&m, 3, to: monD, fill: true, home: false, homes: &h)
    let largest = m.puts, at = m.frames[3]
    check(at == DB.centred(CGSize(width: 900, height: 700), in: monArea), "held to a largest size: in the middle at it")
    check(bring(&m, 3, to: monD, fill: true, home: false, homes: &h) == .stayed(at!) && m.puts == largest && m.frames[3] == at, "and picked again: not moved")
}
mac.frames[10] = r(0, 38, 1512, 944)
let wentFit = bring(&mac, 10, to: vdD, fill: false, home: true, homes: &homes)
check(wentFit == .moved(from: r(0, 38, 1512, 944), to: r(4072, 25, 1218, 775)) && VA.fitted(r(0, 38, 1512, 944), to: vdArea),
      "larger than the Virtual Desktop, its own size: made to fit")
// The Virtual Desktop goes: the windows brought there go back where they were (#452's way, kept).
var book = DesktopWindowLedger.Book<CGWindowID>()
let onIt = mac.frames.keys.sorted().filter { DesktopWindowLedger.isOn(mac.frames[$0]!, vdD, among: screens) }.map { (id: $0, w: $0) }
let out = VA.moveAllOut(onIt, homes: &homes, area: vdArea, mainArea: mainArea, on: &mac, into: &book)
check(out.home == 2 && mac.frames[2] == onMain && mac.frames[10] == r(0, 38, 1512, 944) && out.of == 1 && mac.frames[4] != onVD,
      "the Virtual Desktop goes: the two brought there back where they were, the one there before to the main display")

// MARK: The lines

check(DB.movedLine(app: "Mail", to: "DELL U2723QE", from: r(40, 60, 1600, 1000), now: r(2560, 25, 2560, 1415), filled: true, fitted: true, device: "iPad mini")
      == "Desktop: Mail's window moved to DELL U2723QE for iPad mini, from (40,60,1600×1000) to (2560,25,2560×1415), filling it.", "the moved line, filling")
check(DB.movedLine(app: "Mail", to: "the Virtual Desktop", from: r(40, 60, 1600, 1000), now: r(4072, 25, 1218, 775), filled: false, fitted: true, device: "iPad mini")
      .hasSuffix("to (4072,25,1218×775), made to fit."), "the moved line, made to fit")
check(DB.movedLine(app: "Notes", to: "the main display", from: r(1, 2, 3, 4), now: r(5, 6, 3, 4), filled: false, fitted: false, device: "iPhone").hasSuffix("(5,6,3×4)."),
      "the moved line, as it was")
check(DB.thereLine(app: "Mail", on: "the main display", filled: true, device: "iPad mini") == "Desktop: Mail's window is on the main display already; brought forward for iPad mini, filling it."
      && DB.thereLine(app: "Mail", on: "the main display", filled: false, device: "iPad mini").hasSuffix("for iPad mini."), "the there line")
check(DB.byItselfLine(app: "Keynote", why: .fullScreen, device: "iPad mini") == "Desktop: Keynote's window stays where it is (it is in full screen on this Mac); it streams by itself for iPad mini.",
      "the by-itself line")
check(Set([DB.Why.refused, .noAccessibility, .fullScreen, .cannotMove, .noDesktop].map(\.words)).count == 5, "five reasons, each its own words")
// An app opened for a device is looked at often until its window comes, so it shows on its own screen only briefly.
check(DB.lookEvery > 0 && DB.lookEvery <= 0.15, "a waited app looked at every 0.15 s or less (not the catalog's 2 s)")
check(DB.looksAgain(fill: true, waited: true, elapsed: 0, wait: 30) && DB.looksAgain(fill: false, waited: true, elapsed: 29.9, wait: 30),
      "looked at again while waited for, Fill the Desktop on or off")
check(!DB.looksAgain(fill: nil, waited: true, elapsed: 1, wait: 30), "no more once brought (its fill gone)")
check(!DB.looksAgain(fill: true, waited: false, elapsed: 1, wait: 30), "no more once no longer waited for")
check(!DB.looksAgain(fill: true, waited: true, elapsed: 30, wait: 30) && !DB.looksAgain(fill: true, waited: true, elapsed: -1, wait: 30),
      "no more past the wait, nor on a clock gone back")
// An app without a window on screen is not asked: nothing it says could add one.
func listed(_ pid: Int32, layer: Int = 0, alpha: Double? = 1) -> [String: Any] {
    var w: [String: Any] = [kCGWindowOwnerPID as String: NSNumber(value: pid), kCGWindowLayer as String: NSNumber(value: layer)]
    if let alpha { w[kCGWindowAlpha as String] = NSNumber(value: alpha) }
    return w
}
check(!DB.onScreen(7, in: []) && !DB.onScreen(7, in: [listed(8), listed(9)]), "no window of the app on screen: it is not asked")
check(DB.onScreen(7, in: [listed(8), listed(7)]), "a window of its own: it is")
check(DB.onScreen(7, in: [listed(7, alpha: nil)]), "one whose alpha the list leaves out counts, as the look takes it")
check(!DB.onScreen(7, in: [listed(7, layer: 25), listed(7, alpha: 0)]), "a menu bar item or a window not seen: nothing a look would take")
// A look waits a second for an app busy launching, so it never runs on the main thread, where every device's input runs
// (review-071-host, 1): in the coordinator, each ask of an app's windows goes through AppReach, which refuses the main thread.
// (A minimized window's own thumbnail picked, `bringOutOfDock`, asks for that one window of a running app: another call.)
check(DB.lookTimeout >= 0.5 && DB.lookTimeout <= 1, "an app slow to answer has up to a second")
do {
    let args = CommandLine.arguments
    func lines(_ i: Int, _ path: String) -> [String] {
        ((try? String(contentsOfFile: args.count > i ? args[i] : path, encoding: .utf8)) ?? "").components(separatedBy: "\n")
    }
    let coordinator = lines(1, "Sources/SillHost/StreamCoordinator.swift"), reach = lines(2, "Sources/SillHost/AppWindows.swift")
    let asks = coordinator.filter { l in ["WindowSizer.appWindows(", "WindowSizer.unminimize(pid:", "AppReach.bring("].contains { l.contains($0) } && !l.contains("///") }
    check(asks.count == 3 && asks.allSatisfy { $0.contains("await AppReach.run(on: ") }, "the coordinator asks an app for its windows off the main thread only (\(asks.count) places)")
    check(reach.contains { $0.contains("dispatchPrecondition(condition: .notOnQueue(.main))") }, "and AppReach never runs on it")
    let app = reach.joined(separator: "\n")
    check(app.contains("zip(listed, DesktopBring.own(listed.map(\\.seen), among: theirs.map(\\.seen)))"), "an app's windows are matched each to its own")
    check(app.contains("title: info[kCGWindowName as String] as? String ?? \"\"") && app.contains("title: text(c, kAXTitleAttribute) ?? \"\""), "by their titles too")
    check(app.contains("(candidates.filter { !docked.contains($0) } + docked)"), "one in the Dock, which keeps its frame, after the others")
}
// An app that was not running is opened hidden, and shown once its window is where it goes.
do {
    typealias H = DB.Hidden
    var h = H(opened: 100)
    check(h.look(at: 100.1, hidden: false, launched: false, knowsWindow: false) == .wait, "listed before it is marked hidden: not taken as shown")
    check(h.look(at: 100.5, hidden: true, launched: false, knowsWindow: false) == .wait, "still launching: waited for")
    check(h.look(at: 101, hidden: true, launched: true, knowsWindow: false) == .wait, "launched, no window yet: waited for")
    check(h.look(at: 103.9, hidden: true, launched: true, knowsWindow: false) == .wait, "and for three seconds from then")
    check(h.look(at: 104, hidden: true, launched: true, knowsWindow: false) == .showAndAsk, "then shown and asked for a window")
    var own = H(opened: 100)
    check(own.look(at: 100.6, hidden: false, launched: true, knowsWindow: true, onScreen: true) == .shown,
          "one that came forward by itself, a window of its on a screen, is nobody's to show")
    var unhid = H(opened: 100)
    check(unhid.look(at: 101, hidden: true, launched: true, knowsWindow: false) == .wait && unhid.look(at: 101.1, hidden: false, launched: true, knowsWindow: false) == .shown,
          "nor one hidden and shown again on the Mac")
    // Noah's Calculator, 2026-12-24 01:14:54.774, as macOS logged it: ready at +0.348 s, its window made at +0.407 s, both
    // before macOS says it is hidden. It was taken as shown there, and left hidden until he tapped again 12 s later.
    var calculator = H(opened: 54.774)
    check([(54.88, false), (54.98, false), (55.08, false), (55.18, true), (55.28, true)].allSatisfy {
        calculator.look(at: $0.0, hidden: false, launched: $0.1, knowsWindow: false) == .wait
    } && calculator.look(at: 55.38, hidden: true, launched: true, knowsWindow: false) == .wait && calculator.wasHidden,
          "launched a moment before macOS says it is hidden: still Sill's to show, not taken as shown")
    var early = H(opened: 100)
    check(early.look(at: 100.2, hidden: false, launched: false, knowsWindow: false, onScreen: true) == .wait, "a splash up while it still launches: waited for")
    var never = H(opened: 100)
    check(never.look(at: 101, hidden: false, launched: true, knowsWindow: false) == .wait && never.look(at: 103.9, hidden: false, launched: true, knowsWindow: false) == .wait
            && never.look(at: 104, hidden: false, launched: true, knowsWindow: false) == .showAndAsk, "one that never hides and shows no window: asked for one after three seconds")
    var panel = H(opened: 100)
    check(panel.look(at: 101, hidden: true, launched: true, knowsWindow: true) == .wait, "an Open panel or a splash: a moment for the window after it")
    check(panel.look(at: 101.9, hidden: true, launched: true, knowsWindow: true) == .wait && panel.look(at: 102, hidden: true, launched: true, knowsWindow: true) == .show,
          "then shown, a second after it came, with nothing more asked")
    var splash = H(opened: 100)
    _ = splash.look(at: 101, hidden: true, launched: false, knowsWindow: true)
    check(splash.look(at: 101.5, hidden: true, launched: true, knowsWindow: false) == .wait
            && splash.look(at: 102.2, hidden: true, launched: true, knowsWindow: true) == .wait
            && splash.look(at: 103.1, hidden: true, launched: true, knowsWindow: true) == .wait
            && splash.look(at: 103.2, hidden: true, launched: true, knowsWindow: true) == .show, "a splash gone: the next window's second starts anew")
    var bare = H(opened: 100)
    _ = bare.look(at: 101, hidden: true, launched: true, knowsWindow: false)
    _ = bare.look(at: 101.5, hidden: true, launched: true, knowsWindow: true)
    check(bare.look(at: 102, hidden: true, launched: true, knowsWindow: false) == .wait && bare.look(at: 104.5, hidden: true, launched: true, knowsWindow: false) == .wait
            && bare.look(at: 105, hidden: true, launched: true, knowsWindow: false) == .showAndAsk, "a window gone again: three seconds without one start anew")
    var slow = H(opened: 100)
    check(slow.look(at: 109.9, hidden: true, launched: false, knowsWindow: false) == .wait && slow.look(at: 110, hidden: true, launched: false, knowsWindow: false) == .show,
          "never hidden past ten seconds, launched or not")
    var clock = H(opened: 100)
    check(clock.look(at: 99, hidden: true, launched: false, knowsWindow: false) == .show, "nor on a clock gone back")
    // Any app at all, 20,000 launches: hidden no longer than the ten seconds and one look.
    var g = SystemRandomNumberGenerator(), tooSoon = 0, longest = 0.0, ways: [String: Int] = [:]
    for _ in 0..<20_000 {
        let launched = Double.random(in: 0...15, using: &g), window = Double.random(in: 0...20, using: &g), itself = Double.random(in: 0...40, using: &g)
        let late = Double.random(in: 0...0.5, using: &g)
        var h = H(opened: 0), t = 0.0
        while true {
            t += Double.random(in: 0.1...1.1, using: &g)      // a look, its answer waited for up to a second
            // Said hidden up to half a second after it launched, as macOS does; shown by itself: with its window on a screen.
            let hidden = t < itself && t >= launched + late
            let step = h.look(at: t, hidden: hidden, launched: t >= launched, knowsWindow: t >= window, onScreen: t >= itself && t >= window)
            if step == .shown, t < itself { tooSoon += 1 }
            if step != .wait { ways["\(step)", default: 0] += 1; if step != .shown { longest = max(longest, t) }; break }
            if t > 60 { break }
        }
    }
    check(tooSoon == 0, "and none taken as shown before it showed (\(tooSoon))")
    check(longest <= H.most + 1.11 && ["show", "showAndAsk", "shown"].allSatisfy { (ways[$0] ?? 0) > 500 }, "20,000 launches, each ended in time (\(longest) s at the most, \(ways))")
}
// Another tap while it opens: nothing opened, shown or asked for twice.
check(DB.underWay(asked: 0, hidden: true, running: true) && DB.underWay(asked: 9.9, hidden: true, running: true), "opened hidden and not shown yet: under way, however long")
check(DB.underWay(asked: 4.9, hidden: false, running: true) && !DB.underWay(asked: 5, hidden: false, running: true), "asked for a window: under way for five seconds, then asked again")
check(DB.underWay(asked: 2.9, hidden: true, running: false) && !DB.underWay(asked: 3, hidden: true, running: false), "not running after three seconds (it quit, or never came): opened again")
check(!DB.underWay(asked: nil, hidden: true, running: true) && !DB.underWay(asked: -1, hidden: true, running: true), "not waited for, or a clock gone back: not under way")
// Which first: forward, or its place.
check(DB.forwardFirst(.there(1), hidden: false), "on the Desktop shown already: forward before it is filled, so it never goes behind the window in front")
check(!DB.forwardFirst(.move(1), hidden: false) && !DB.forwardFirst(.there(1), hidden: true) && !DB.forwardFirst(.none, hidden: false),
      "from another display, or hidden: its place first, so it shows only there")
// Fill the Desktop: as a double click on the title bar.
check(DB.takesFill(sizeSettable: true, zoomEnabled: true) && DB.takesFill(sizeSettable: nil, zoomEnabled: nil) && DB.takesFill(sizeSettable: true, zoomEnabled: nil),
      "a window that can be sized, or does not say, fills")
check(!DB.takesFill(sizeSettable: false, zoomEnabled: true) && !DB.takesFill(sizeSettable: true, zoomEnabled: false) && !DB.takesFill(sizeSettable: false, zoomEnabled: nil),
      "one of one size, or with its zoom button off, does not")
check(DB.fills(CGSize(width: 1512, height: 930), mainArea) && !DB.fills(CGSize(width: 1512, height: 700), mainArea) && !DB.fills(CGSize(width: 700, height: 944), mainArea),
      "filling: nine tenths of the area each way (a terminal rounds to its letters)")
check(DB.movedLine(app: "Zoom", to: "the Virtual Desktop", from: r(623, 365, 1314, 710), now: r(2604, 85, 1314, 710), filled: true, ownSize: true, fitted: false, device: "iPhone")
      .hasSuffix("(2604,85,1314×710), in the middle at its own size (it does not fill a screen).")
      && DB.thereLine(app: "Calculator", on: "the main display", filled: true, ownSize: true, device: "iPhone").hasSuffix("for iPhone, in the middle at its own size (it does not fill a screen)."),
      "the lines of one that keeps its own size")
check(DB.askedLine(app: "Safari", to: "the main display", device: "iPhone")
      == "Desktop: Safari runs without a window; asked it for one for iPhone, as a click in the Dock does; it comes to the main display when it appears.", "the asked line")
check(DB.underWayLine(app: "Calculator", to: "the main display", device: "iPhone")
      == "Desktop: Calculator picked again by iPhone while it opens; its first window still comes to the main display.", "the picked again line")
check(DB.shownLine(app: "Preview", device: "iPad mini") == "Desktop: Preview made no window to bring while hidden; shown as macOS opens it for iPad mini.", "the line of one shown as it is")
check(DB.openingLine(app: "Notes", to: "the main display", device: "iPhone") == "Desktop: opening Notes for iPhone; its first window comes to the main display when it appears.",
      "the opening line")
check(DB.unminimizedLine(app: "Notes", device: "iPhone").hasPrefix("Desktop: Notes's window back from the Dock for iPhone"), "the Dock's line")
check(DB.expiredLine(app: "Pages", seconds: 30) == "Desktop: Pages showed no window within 30 s; one it opens later stays where macOS puts it.", "the wait's line")
check(DB.goneLine(window: 812, device: "iPhone") == "Desktop: window 812 is no longer on screen; nothing brought for iPhone.", "the gone line")

// MARK: A test host's said apps (SILL_TEST_VD_APPS)

guard var t = VA.TestApps.parse("Mail:open:1600x1000@40,60;Keynote:open:1280x800@100,100:refuses;Numbers:open:1512x982@0,0:full;Notes:closed:1100x700@200,150:1.5") else {
    print("FAIL the said apps did not parse"); exit(1)
}
let stops = [r(0, 0, 1512, 982), r(1512, 0, 2560, 1440), r(4072, 0, 1218, 800)]
var saidHomes = VA.Homes()
let mon = DB.Target(frame: stops[1], name: "Studio", virtual: false), vd = DB.Target(frame: stops[2], name: "the Virtual Desktop", virtual: true)
let mail = t.bringToDesktop(window: nil, app: VA.TestApps.bundleID("Mail"), target: mon, screens: stops, fill: true, device: "iPad mini", homes: &saidHomes)
check(mail?.line == "Desktop: Mail's window moved to Studio for iPad mini, from (40,60,1600×1000) to (1512,33,2560×1407), filling it. (TEST ONLY: said; nothing moved or activated.)"
      && mail?.byItself == nil && saidHomes.isEmpty, "said: Mail to a monitor, filling it: \(mail?.line ?? "nil")")
let again = t.bringToDesktop(window: 9001, app: nil, target: mon, screens: stops, fill: false, device: "iPad mini", homes: &saidHomes)
check(again?.line.hasPrefix("Desktop: Mail's window is on Studio already; brought forward for iPad mini.") == true, "said: Mail's thumbnail again, there already")
let toVD = t.bringToDesktop(window: 9001, app: nil, target: vd, screens: stops, fill: false, device: "iPad mini", homes: &saidHomes)
check(toVD?.line.contains("moved to the Virtual Desktop") == true && toVD?.line.contains("made to fit") == true && saidHomes.home(9001) != nil,
      "said: Mail to the Virtual Desktop, made to fit, its home kept")
let key = t.bringToDesktop(window: nil, app: VA.TestApps.bundleID("Keynote"), target: mon, screens: stops, fill: true, device: "iPad mini", homes: &saidHomes)
check(key?.byItself == 9002 && key?.line.hasSuffix("(Accessibility did not move it there); it streams by itself for iPad mini. (TEST ONLY: said; nothing picked.)") == true,
      "said: Keynote refuses: by itself")
let num = t.bringToDesktop(window: 9003, app: nil, target: mon, screens: stops, fill: true, device: "iPad mini", homes: &saidHomes)
check(num?.byItself == 9003 && num?.line.contains("in full screen") == true, "said: Numbers in full screen: by itself")
check(t.bringToDesktop(window: nil, app: VA.TestApps.bundleID("Notes"), target: mon, screens: stops, fill: true, device: "iPad mini", homes: &saidHomes) == nil,
      "said: Notes not running: nothing (opened, waited for)")
check(t.appear(VA.TestApps.bundleID("Notes"))
      && t.bringToDesktop(window: nil, app: VA.TestApps.bundleID("Notes"), target: mon, screens: stops, fill: true, device: "iPad mini", homes: &saidHomes)?.line
        .contains("Notes's window moved to Studio") == true, "said: Notes's first window, once it appears, comes")
check(t.bringToDesktop(window: 4242, app: nil, target: mon, screens: stops, fill: true, device: "iPad mini", homes: &saidHomes) == nil
      && t.bringToDesktop(window: nil, app: "me.saffer.sill.test.nobody", target: mon, screens: stops, fill: true, device: "iPad mini", homes: &saidHomes) == nil,
      "said: a window or an app it does not have: nothing")

// One of one size, and one running without a window.
if var t = VA.TestApps.parse("Calculator:closed:230x408@200,150:1:fixed;Maps:open:900x600@40,60:fixed;Safari:bare:1100x700@200,150:1") {
    check(t.app(window: 9001)?.fixed == true && t.app(window: 9003)?.bare == true && t.app(window: 9003)?.open == false && t.mac.frames.keys.sorted() == [9002],
          "said: of one size, open or not running; running without a window")
    _ = t.appear(VA.TestApps.bundleID("Calculator"))
    let c = t.bringToDesktop(window: nil, app: VA.TestApps.bundleID("Calculator"), target: mon, screens: stops, fill: true, device: "iPhone", homes: &saidHomes)
    check(c?.line == "Desktop: Calculator's window moved to Studio for iPhone, from (200,150,230×408) to (2677,533,230×408), in the middle at its own size (it does not fill a screen). (TEST ONLY: said; nothing moved or activated.)",
          "said: a calculator, not filled: \(c?.line ?? "nil")")
    let again = t.bringToDesktop(window: nil, app: VA.TestApps.bundleID("Calculator"), target: mon, screens: stops, fill: true, device: "iPhone", homes: &saidHomes)
    check(again?.line.contains("is on Studio already; brought forward for iPhone, in the middle at its own size") == true && t.mac.frames[9001] == r(2677, 533, 230, 408),
          "said: and picked again, where it is")
    let maps = t.bringToDesktop(window: 9002, app: nil, target: mon, screens: stops, fill: false, device: "iPhone", homes: &saidHomes)
    check(maps?.line.contains("own size") == false && t.mac.frames[9002]?.size == CGSize(width: 900, height: 600), "said: Fill the Desktop off: nothing said of its size")
} else { check(false, "said: the apps of one size parse") }
check(VA.TestApps.parse("A:closed:10x10@0,0:1:full") == nil && VA.TestApps.parse("A:bare:never") == nil && VA.TestApps.parse("A:open:10x10@0,0:fixed:x") == nil,
      "said: nothing else after a closed app's seconds")

// MARK: 20,000 random windows brought

var seed: UInt64 = 0xB21_96D_0E5C_7A11
func rnd() -> UInt64 { seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17; return seed }
func pick(_ n: Int) -> Int { Int(rnd() % UInt64(n)) }
func between(_ a: CGFloat, _ b: CGFloat) -> CGFloat { (a + CGFloat(rnd() % 10_000) / 10_000 * (b - a)).rounded() }
var counts = (moved: 0, stayed: 0, filled: 0, centred: 0, refused: 0, kept: 0, fitted: 0)
var sentencesHeld = true
for i in 0..<20_000 {
    var m = Mac()
    var h = VA.Homes()
    let from = screens[pick(3)], to = screens[pick(3)]
    let fa = area(from), ta = area(to)
    let wd = between(200, fa.width * 1.3), ht = between(150, fa.height * 1.3)
    let f = CGRect(x: between(fa.minX, fa.maxX - min(wd, fa.width)), y: between(fa.minY, fa.maxY - min(ht, fa.height)), width: wd, height: ht)
    let id: CGWindowID = 1
    m.frames[id] = f
    switch pick(10) {
    case 0: m.fixed.insert(id)
    case 1: m.refuses.insert(id)
    case 2: m.keeps.insert(id)
    case 3: m.maxSize[id] = CGSize(width: between(300, 1400), height: between(200, 900))
    default: break
    }
    let fill = pick(2) == 0, home = to == vdD
    let there = DesktopWindowLedger.isOn(f, to, among: screens)
    let got = DB.bring(id, id, to: to, area: ta, screens: screens, fill: fill, keepsHome: home, on: &m, homes: &h)
    var ok = true
    switch got {
    case .gone:
        ok = false
    case .refused:
        counts.refused += 1
        // Refused only when it is not on the Desktop as read back; nothing kept.
        ok = !DesktopWindowLedger.isOn(m.frames[id]!, to, among: screens) && h.isEmpty
    case .stayed(let now), .moved(_, let now):
        if case .stayed = got { counts.stayed += 1; ok = ok && there } else { counts.moved += 1; ok = ok && !there }
        ok = ok && DesktopWindowLedger.isOn(now, to, among: screens) && now == m.frames[id]
        if m.refuses.contains(id) || m.keeps.contains(id) {
            ok = ok && now == f                                  // there already and refusing: forward, as it is
        } else if fill {
            if DB.sameSize(now.size, DB.filled(ta).size) { counts.filled += 1; ok = ok && now == DB.filled(ta) }
            else { counts.centred += 1; ok = ok && now == DB.centred(now.size, in: ta) }
        } else if there {
            ok = ok && now == f                                  // there already, its own size: untouched
        } else if !m.fixed.contains(id) && m.maxSize[id] == nil {
            ok = ok && now == VA.placed(f, from: fa, to: ta)    // its share, no larger than the area
            ok = ok && now.width <= ta.width && now.height <= ta.height && ta.insetBy(dx: -1, dy: -1).contains(now)
            if VA.fitted(f, to: ta) { counts.fitted += 1 }
        }
        // A home only for one moved onto the Virtual Desktop, where it was.
        if case .moved = got, home { counts.kept += 1; ok = ok && h.home(id) == f } else { ok = ok && h.isEmpty }
    }
    if !ok {
        sentencesHeld = false
        print("FAIL random \(i): \(WindowRestore.text(f)) to \(WindowRestore.text(to)) fill \(fill): \(got)")
        break
    }
}
check(sentencesHeld, "20,000 random windows: on the Desktop as read back or refused; filled, else centred at the size it took; there already and its own size: untouched; else its share, no larger; a home only for one moved onto the Virtual Desktop")
check(counts.moved > 4000 && counts.stayed > 1000 && counts.filled > 2000 && counts.centred > 500 && counts.refused > 1000 && counts.kept > 1000 && counts.fitted > 500,
      "each way exercised: \(counts)")

print("\(passed) passed, \(failures) failed")
exit(failures == 0 ? 0 : 1)
