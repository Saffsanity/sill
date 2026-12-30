// Full Screen from a device goes to the display it is shown (Noah, 2026-12-24; the host's FullScreenWhere): which way, the
// move and the full screen over a stand-in Mac, nothing half done, the Virtual Desktop's home, the lines, a test host's said
// apps, then 20,000 random windows against the rules' sentences; and the coordinator read as text. Compiled with
// DesktopBring.swift, VirtualDesktopApps.swift, DesktopWindowLedger.swift, WindowPairs.swift and WindowRestore.swift (run.sh).
import CoreGraphics
import Foundation

var failures = 0
var passed = 0
func check(_ ok: Bool, _ what: String) {
    if ok { passed += 1 } else { failures += 1 }
    print("\(ok ? "ok  " : "FAIL") \(what)")
}
func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x, y: y, width: w, height: h) }
typealias FW = FullScreenWhere
typealias DB = DesktopBring
typealias VA = VirtualDesktopApps

// Noah's Mac, 2026-12-24 01:35: the monitor, and the Virtual Desktop his iPhone Duo was shown.
let monitor = r(0, 0, 2560, 1440), vd = r(2560, 0, 979, 612), screens = [monitor, vd]
func area(_ d: CGRect) -> CGRect { CGRect(x: d.minX, y: d.minY + 30, width: d.width, height: d.height - 30) }
let onMonitor = r(300, 200, 1400, 900), onVD = r(2600, 60, 600, 400)

// MARK: The way

check(FW.way(frame: onMonitor, fullScreen: false, movable: true, shown: vd, among: screens) == .toShown, "on the monitor, the Virtual Desktop shown: there first")
check(FW.way(frame: onVD, fullScreen: false, movable: true, shown: vd, among: screens) == .whereItIs, "on the display shown already: its own button")
check(FW.way(frame: onVD, fullScreen: false, movable: false, shown: vd, among: screens) == .whereItIs, "there, and not one Sill moves: its own button all the same")
check(FW.way(frame: monitor, fullScreen: true, movable: true, shown: vd, among: screens) == .whereItIs, "in full screen on the monitor: it leaves it there, never moved")
check(FW.way(frame: onMonitor, fullScreen: false, movable: false, shown: vd, among: screens) == .cannot, "elsewhere, not one Sill moves: left, not in full screen out of sight")
check(FW.way(frame: nil, fullScreen: false, movable: false, shown: vd, among: screens) == .whereItIs, "no such window: its button says no by itself")
check(FW.way(frame: r(2400, 100, 500, 300), fullScreen: false, movable: true, shown: vd, among: screens) == .whereItIs
      && FW.way(frame: r(2200, 100, 500, 300), fullScreen: false, movable: true, shown: vd, among: screens) == .toShown, "across two displays: the one with more of it")
check(FW.way(frame: onVD, fullScreen: false, movable: true, shown: monitor, among: screens) == .toShown, "the monitor shown, the window on the Virtual Desktop: to the monitor")

// MARK: A stand-in Mac

/// The windows as Accessibility and macOS would have them. In full screen a window fills the display it is on, and takes no
/// move. `refuses`: no move; `sheet`: full screen answered yes, never gone into; `saysNo`: refused; `none`: its app has
/// none, and says so; `mute`: it does not say; `busy`: no answer to the ask, and it goes after `slide` all the same if not
/// in `sheet`; `keepsNew`: takes one move and no other.
struct Mac: FW.Access {
    var frames: [CGWindowID: CGRect] = [:]
    var before: [CGWindowID: CGRect] = [:]
    var due: [CGWindowID: Double] = [:]
    var full: Set<CGWindowID> = []
    var refuses: Set<CGWindowID> = [], sheet: Set<CGWindowID> = [], saysNo: Set<CGWindowID> = [], none: Set<CGWindowID> = []
    var mute: Set<CGWindowID> = [], busy: Set<CGWindowID> = [], keepsNew: Set<CGWindowID> = [], closes: Set<CGWindowID> = []
    var slide = 0.7
    var clock = 100.0
    var puts = 0, asks = 0
    func frame(_ w: CGWindowID) -> CGRect? { frames[w] }
    func isFullScreen(_ w: CGWindowID) -> Bool { full.contains(w) }
    func isListed(_ w: CGWindowID) -> Bool { frames[w] != nil }
    func visibleArea(around f: CGRect) -> CGRect? { screens.max { overlap($0, f) < overlap($1, f) }.map(area) }
    func overlap(_ d: CGRect, _ f: CGRect) -> CGFloat { let i = d.intersection(f); return i.isNull ? 0 : i.width * i.height }
    mutating func setPosition(_ w: CGWindowID, _ p: CGPoint) -> WindowRestore.Write { .refused(-25200) }
    mutating func setSize(_ w: CGWindowID, _ s: CGSize) -> WindowRestore.Write { .refused(-25200) }
    mutating func put(_ w: CGWindowID, at frame: CGRect) -> Bool {
        guard frames[w] != nil, !refuses.contains(w), !full.contains(w), !(keepsNew.contains(w) && puts > 0) else { return false }
        puts += 1
        frames[w] = frame
        return true
    }
    func name(_ w: CGWindowID) -> String { "window \(w)" }
    mutating func leaveFullScreen(_ w: CGWindowID) -> Bool { full.remove(w); frames[w] = before[w]; return true }
    mutating func goFullScreen(_ w: CGWindowID) -> Bool { false }
    func takesFullScreen(_ w: CGWindowID) -> Bool? { mute.contains(w) ? nil : !none.contains(w) }
    mutating func enterFullScreen(_ w: CGWindowID) -> FW.Answer {
        asks += 1
        if closes.contains(w) { frames[w] = nil; return .noAnswer }
        if saysNo.contains(w) || none.contains(w) { return .refused }
        if !sheet.contains(w) { due[w] = clock + slide }
        return busy.contains(w) ? .noAnswer : .done
    }
    func now() -> Double { clock }
    mutating func pause(_ s: Double) {
        clock += s
        for (w, at) in due where clock >= at {
            guard let f = frames[w] else { continue }
            before[w] = f; full.insert(w); due[w] = nil
            frames[w] = screens.max { overlap($0, f) < overlap($1, f) }
        }
    }
}
func go(_ m: inout Mac, to shown: CGRect = vd) -> FW.Came { FW.bring(1, 1, to: shown, area: area(shown), screens: screens, on: &m) }
func mac(_ f: CGRect = onMonitor, _ set: (inout Mac) -> Void = { _ in }) -> Mac { var m = Mac(); m.frames[1] = f; set(&m); return m }

var m = mac()
check(go(&m) == .shown(from: onMonitor) && m.full == [1] && m.frames[1] == vd, "moved, then in full screen on the Virtual Desktop, whose picture it fills")
check(m.leaveFullScreen(1) && m.frames[1] == VA.placed(onMonitor, from: area(monitor), to: area(vd)) && DesktopWindowLedger.isOn(m.frames[1]!, vd, among: screens),
      "out of full screen: still on the display it was made full screen on, at the place picking it there gives")
m = mac(onVD)
check(go(&m, to: monitor) == .shown(from: onVD) && m.frames[1] == monitor, "to the monitor, when that is shown")
check(m.leaveFullScreen(1) && m.frames[1]?.size == onVD.size, "one smaller than that display: its own size there once out of full screen, never filled")
m = mac { $0.mute = [1] }
check(go(&m) == .shown(from: onMonitor), "an app that does not say whether it has full screen: asked")
m = mac { $0.none = [1] }
check(go(&m) == .stayed(.noFullScreen) && m.puts == 0 && m.asks == 0 && m.frames[1] == onMonitor, "one that says it has none: never moved")
m = mac { $0.refuses = [1] }
check(go(&m) == .stayed(.notMoved) && m.asks == 0 && m.frames[1] == onMonitor, "not moved: never asked for full screen where the device does not look")
m = mac { $0.saysNo = [1] }
check(go(&m) == .stayed(.didNotGo) && m.puts == 2 && m.frames[1] == onMonitor && m.clock == 100, "full screen refused: back where it was at once")
m = mac { $0.sheet = [1] }
check(go(&m) == .stayed(.didNotGo) && m.frames[1] == onMonitor && m.full.isEmpty && m.clock >= 103 && m.clock < 103.1, "a sheet up: waited for 3 s, then back where it was")
m = mac { $0.busy = [1]; $0.slide = 2 }
check(go(&m) == .shown(from: onMonitor), "no answer in time, and it goes: in full screen there")
m = mac { $0.busy = [1]; $0.sheet = [1] }
check(go(&m) == .stayed(.noAnswer) && m.frames[1] == onMonitor, "no answer, and it does not go: back, said so")
m = mac { $0.saysNo = [1]; $0.keepsNew = [1] }
let kept = VA.placed(onMonitor, from: area(monitor), to: area(vd))
check(go(&m) == .left(.didNotGo, at: kept) && m.frames[1] == kept, "back refused: where it is, said so")
m = Mac()
check(go(&m) == .stayed(.gone) && m.asks == 0, "closed before: nothing")
m = mac { $0.closes = [1] }
check(go(&m) == .stayed(.gone), "closed as it was asked: gone")
check(FW.patience >= 2 && FW.patience <= 4 && FW.look > 0 && FW.look <= 0.1, "waited for past macOS's slide, and no longer than a person would")

// MARK: The outcome and the lines

check(FW.answer(.shown(from: onVD)) == .done, "in full screen there: done")
for why in [FW.Why.gone, .noFullScreen, .notMoved, .didNotGo] {
    check(FW.answer(.stayed(why)) == .refused && FW.answer(.left(why, at: onVD)) == .refused, "\(why): refused")
}
check(FW.answer(.stayed(.noAnswer)) == .noAnswer && FW.answer(.left(.noAnswer, at: onVD)) == .noAnswer, "no answer: said so")
func line(_ c: FW.Came) -> String { FW.line(c, app: "Claude", on: "the Virtual Desktop", device: "iPhone Duo") }
check(line(.shown(from: r(0, 33, 1400, 900))) == "Full screen: Claude's window, moved from (0,33,1400×900) to the Virtual Desktop for iPhone Duo, is in full screen there.", "the line of one that went")
check(line(.stayed(.didNotGo)) == "Full screen: Claude's window stays where it was, not in full screen on the Virtual Desktop for iPhone Duo (it did not go into full screen).", "of one that did not")
check(line(.left(.noAnswer, at: r(1, 2, 3, 4))) == "Full screen: Claude's window is not in full screen on the Virtual Desktop for iPhone Duo (its app did not answer), and did not go back from (1,2,3×4).", "of one that did not go back")
check(Set([FW.Why.gone, .noFullScreen, .notMoved, .didNotGo, .noAnswer].map(\.words)).count == 5, "five reasons, each its own words")

// MARK: A test host's said apps

let stops = [r(0, 0, 1512, 982), r(1512, 0, 2560, 1440), r(4072, 0, 1218, 800)]
guard var t = VA.TestApps.parse("Mail:open:1600x1000@40,60;Keynote:open:1280x800@100,100:refuses;Numbers:open:1512x982@0,0:full;Alert:open:400x300@50,50:nofull;Pages:open:900x700@60,60:stays;Notes:closed:never") else {
    print("FAIL the said apps did not parse"); exit(1)
}
var homes = VA.Homes()
let toVD = DB.Target(frame: stops[2], name: "the Virtual Desktop", virtual: true), toDell = DB.Target(frame: stops[1], name: "DELL", virtual: false)
func said(_ id: CGWindowID, _ target: DB.Target?) -> (answer: FW.Answer, line: String?)? { t.pressFullScreen(id, target: target, screens: stops, device: "iPad", homes: &homes) }
let mail = said(9001, toVD)
check(mail?.answer == .done && mail?.line?.hasPrefix("Full screen: Mail's window, moved from (40,60,1600×1000) to the Virtual Desktop for iPad, is in full screen there. (TEST ONLY") == true
      && t.mac.isFullScreen(9001) && homes.home(9001) == r(40, 60, 1600, 1000), "said: Mail to the Virtual Desktop and in full screen, its home kept")
let exit1 = said(9001, toDell)
check(exit1?.answer == .done && exit1?.line?.contains("out of full screen where it is") == true && !t.mac.isFullScreen(9001)
      && DesktopWindowLedger.isOn(t.mac.frames[9001]!, stops[2], among: stops), "said: Exit Full Screen, another display shown: out of it where it is")
let there = said(9001, toVD)
check(there?.line?.contains("in full screen where it is") == true && t.mac.isFullScreen(9001), "said: on the display shown already: where it is")
let key = said(9002, toDell)
check(key?.answer == .refused && key?.line?.contains("(Accessibility did not move it there)") == true && t.mac.frames[9002] == r(100, 100, 1280, 800) && !t.mac.isFullScreen(9002),
      "said: Keynote refuses the move: refused, not in full screen")
check(said(9003, toDell)?.answer == .done && !t.mac.isFullScreen(9003), "said: Numbers leaves full screen")
let alert = said(9004, toDell), pages = said(9005, toDell)
check(alert?.answer == .refused && alert?.line?.contains("has no full screen for it") == true && t.mac.frames[9004] == r(50, 50, 400, 300), "said: no full screen: never moved")
check(pages?.answer == .refused && pages?.line?.contains("did not go into full screen") == true && t.mac.frames[9005] == r(60, 60, 900, 700) && homes.home(9005) == nil,
      "said: Pages does not go: back where it was, no home")
check(said(9005, nil)?.line?.contains("where it is") == true && t.mac.frames[9005] == r(60, 60, 900, 700), "said: one window by itself: its own button")
check(said(9006, toDell) == nil && said(4242, toDell) == nil, "said: no window on screen: nothing")
t = VA.TestApps.parse("Mail:open:1600x1000@40,60")!; homes = VA.Homes()
check(said(9001, toDell)?.answer == .done && homes.isEmpty, "said: to a monitor: no home, as dragged there")

// MARK: 20,000 random windows

var seed: UInt64 = 0x5EED_2412_2026_0135
func rnd() -> UInt64 { seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17; return seed }
func pick(_ n: Int) -> Int { Int(rnd() % UInt64(n)) }
var held = true, counts: [String: Int] = [:]
for i in 0..<20_000 {
    let shown = screens[pick(2)], from = screens.first { $0 != shown }!
    let w = CGFloat(200 + pick(1200)), h = CGFloat(150 + pick(700))
    let f = CGRect(x: from.minX + CGFloat(pick(max(1, Int(from.width - min(w, from.width) + 1)))), y: from.minY + 30, width: min(w, from.width), height: min(h, from.height - 30))
    var m = mac(f) { m in
        m.slide = Double(pick(45)) / 10
        if pick(6) == 0 { m.refuses = [1] }
        if pick(6) == 0 { m.sheet = [1] }
        if pick(6) == 0 { m.saysNo = [1] }
        if pick(6) == 0 { m.none = [1] }
        if pick(6) == 0 { m.mute = [1] }
        if pick(6) == 0 { m.busy = [1] }
    }
    let slides = m.slide, came = go(&m, to: shown)
    var ok: Bool
    switch came {
    case .shown(let was):
        counts["shown", default: 0] += 1
        ok = was == f && m.full == [1] && m.frames[1] == shown && m.refuses.isEmpty && m.sheet.isEmpty && slides <= FW.patience + 0.1
    case .stayed(let why):
        counts["\(why)", default: 0] += 1
        // Nothing half done: where it was, at its own size, not in full screen anywhere.
        ok = m.full.isEmpty && m.frames[1] == f && why != .gone
    case .left: ok = false
    }
    if m.clock - 100 > FW.patience + 0.1 { ok = false }
    if !ok, held { held = false; print("     window \(i): \(came), \(m)") }
}
check(held, "20,000 random windows: in full screen on the display shown, or exactly where they were")
check((counts["shown"] ?? 0) > 5_000 && ["noFullScreen", "notMoved", "didNotGo", "noAnswer"].allSatisfy { (counts[$0] ?? 0) > 300 }, "every way taken often (\(counts))")

// MARK: The host goes by it

let args = CommandLine.arguments
func text(_ i: Int, _ path: String) -> String { (try? String(contentsOfFile: args.count > i ? args[i] : path, encoding: .utf8)) ?? "" }
let host = text(1, "Sources/SillHost/StreamCoordinator.swift"), reach = text(2, "Sources/SillHost/AppWindows.swift")
func part(_ s: String, from a: String, to b: String) -> String {
    guard let i = s.range(of: a), let j = s.range(of: b, range: i.upperBound..<s.endIndex) else { return "" }
    return String(s[i.lowerBound..<j.lowerBound])
}
let press = part(host, from: "    private func press(_ cmd: WindowCommand", to: "    /// Full Screen for a window on another display")
let own = part(host, from: "    private func fullScreenOnShown(", to: "    private static func outcome(")
check(press.components(separatedBy: "if cmd.action == .fullScreen, let outcome = await fullScreenOnShown(w, askedBy: device) { return outcome }").count == 3,
      "the button asks it for full screen alone, for a window that shows and for one brought back first")
check(press.range(of: "stage.placement, p.windowID == cmd.id").map { s in press.range(of: "fullScreenOnShown(").map { s.lowerBound < $0.lowerBound } ?? false } ?? false,
      "one on Sill's own display keeps its own button")
check(own.contains("guard !synthetic, active == .desktop, lockAllowed.actsOnWindows, catalog.fullScreen[id] == nil, AXIsProcessTrusted(),")
      && own.contains("let target = await desktopTarget(), active == .desktop, lockAllowed.actsOnWindows else { return nil }"),
      "only while the Desktop shows, on a Mac that takes it, for a window not in full screen; asked again after the wait")
check(own.contains("await AppReach.run(on: AppReach.picks, { AppReach.fullScreen(ask) })"), "off the main thread, in its turn among the picks")
check(own.contains("if target.virtual, virtualDesktopBounds() != nil { desktopHomes.brought(id, from: from) }"), "on the Virtual Desktop its home is kept, while that is there")
let full = part(reach, from: "    static func fullScreen(_ ask: Ask)", to: "    /// A hidden app shows, waited for")
check(full.contains("case .whereItIs: return nil") && full.contains("case .cannot: return .stayed(.notMoved)") && full.contains("if case .shown = came { _ = forward("),
      "the way decides, and only one in full screen there comes to the front")

print("\(passed) checks passed, \(failures) failed")
exit(failures == 0 ? 0 : 1)
