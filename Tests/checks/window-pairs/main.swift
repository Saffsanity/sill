// WindowPairs (Sources/SillHost/WindowPairs.swift): which of Accessibility's windows each listed one is. Found by reading on
// 2026-12-30: each window on the Virtual Desktop took the first of its app's with its frame, so of two that both fill it one
// was moved twice as it went and the other never. Tests/checks/window-pairs/run.sh compiles it.
import CoreGraphics
import Foundation

var passed = 0, failed = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String) {
    if ok { passed += 1 } else { failed += 1; print("FAIL \(what())") }
}
func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x, y: y, width: w, height: h) }
func s(_ f: CGRect, _ title: String = "") -> WindowPairs.Seen { WindowPairs.Seen(frame: f, title: title) }

let fills = r(1512, 25, 1218, 775), other = r(1600, 100, 800, 600)

// MARK: The match

check(WindowPairs.match([], to: [s(fills)]) == [], "nothing listed")
check(WindowPairs.match([s(fills)], to: []) == [nil], "Accessibility has none")
check(WindowPairs.match([s(other), s(fills)], to: [s(fills), s(other)]) == [1, 0], "each by its frame")
check(WindowPairs.match([s(fills, "A"), s(fills, "B")], to: [s(fills, "A"), s(fills, "B")]) == [0, 1], "two of one frame: two")
check(WindowPairs.match([s(fills, "A"), s(fills, "B")], to: [s(fills, "B"), s(fills, "A")]) == [1, 0], "…by their titles, whatever the order")
check(WindowPairs.match([s(fills, "New Tab"), s(fills, "New Tab")], to: [s(fills, "New Tab"), s(fills, "New Tab")]) == [0, 1], "…of one title: front to back")
check(WindowPairs.match([s(fills), s(fills)], to: [s(fills), s(fills)]) == [0, 1], "…of no title: front to back")
check(WindowPairs.match([s(fills, "Page"), s(fills, "Other")], to: [s(fills, "Page - App"), s(fills, "Other - App")]) == [0, 1], "a title said otherwise: the frame and the order")
check(WindowPairs.match([s(fills, "Page"), s(fills, "Other")], to: [s(fills, "Other"), s(fills, "Page - App")]) == [1, 0], "one title that agrees keeps its window from the other")
check(WindowPairs.match([s(fills, "A")], to: [s(other, "A")]) == [nil], "a title alone is not it: the frame has to agree")
check(WindowPairs.match([s(fills), s(fills, "Page")], to: [s(fills, "Page - App")]) == [nil, 0], "a shade laid over the window does not take its place")
check(WindowPairs.match([s(fills, "A"), s(fills, "B")], to: [s(fills, "A")]) == [0, nil], "one more listed than Accessibility has: left out, not taken twice")
check(WindowPairs.match([s(fills.offsetBy(dx: 4, dy: -4))], to: [s(fills)]) == [0], "4 pt apart: the same window")
for off in [r(1517, 25, 1218, 775), r(1512, 30, 1218, 775), r(1512, 25, 1223, 775), r(1512, 25, 1218, 770)] {
    check(WindowPairs.match([s(off)], to: [s(fills)]) == [nil], "5 pt: another (\(off))")
}
check(WindowPairs.match([s(fills.offsetBy(dx: 3, dy: 0)), s(fills)], to: [s(fills), s(fills.offsetBy(dx: 3, dy: 0))]) == [1, 0], "two a few points apart: each the nearest")

// Random apps: up to six windows on three frames with three titles, Accessibility's in the same order or another, now and
// then one listed that it does not have.
var seed: UInt64 = 20261230
func random(_ n: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int((seed >> 33) % UInt64(n)) }
var twice = 0, wrongFrame = 0, notItself = 0, leftOut = 0
for _ in 0..<5000 {
    let windows = (0..<(1 + random(6))).map { _ in s([fills, other, r(0, 38, 900, 700)][random(3)], ["A", "B", "Untitled"][random(3)]) }
    let same = WindowPairs.match(windows, to: windows)
    if same != windows.indices.map({ $0 }) { notItself += 1 }
    var theirs = windows
    for i in stride(from: theirs.count - 1, to: 0, by: -1) { theirs.swapAt(i, random(i + 1)) }
    var listed = windows
    if random(3) == 0 { listed.insert(s(listed[random(listed.count)].frame), at: random(listed.count + 1)) }
    let m = WindowPairs.match(listed, to: theirs)
    let taken = m.compactMap { $0 }
    if Set(taken).count != taken.count { twice += 1 }
    for (l, at) in zip(listed, m) { if let at, theirs[at].frame != l.frame || (!l.title.isEmpty && theirs[at].title != l.title) { wrongFrame += 1 } }
    if zip(listed, m).contains(where: { !$0.title.isEmpty && $1 == nil }) { leftOut += 1 }
}
check(twice == 0, "5,000 random apps: no window taken twice (\(twice))")
check(wrongFrame == 0, "…none at another frame or of another title (\(wrongFrame))")
check(notItself == 0, "…in one order, each is itself (\(notItself))")
check(leftOut == 0, "…and every window Accessibility has is found (\(leftOut))")

// MARK: The Virtual Desktop goes and returns

let mainArea = r(0, 38, 1512, 944), vdArea = r(1512, 25, 1218, 775), vd = r(1512, 0, 1218, 800)
/// A stand-in Mac: each window's frame by its element (here a number), every move done.
struct Mac: DesktopWindowLedger.Access {
    var frames: [Int: CGRect]
    func frame(_ w: Int) -> CGRect? { frames[w] }
    func isFullScreen(_ w: Int) -> Bool { false }
    func isListed(_ w: Int) -> Bool { true }
    func visibleArea(around f: CGRect) -> CGRect? { f.midX > 1512 ? vdArea : mainArea }
    func setPosition(_ w: Int, _ p: CGPoint) -> WindowRestore.Write { .done }
    func setSize(_ w: Int, _ s: CGSize) -> WindowRestore.Write { .done }
    mutating func put(_ w: Int, at frame: CGRect) -> Bool { frames[w] = frame; return true }
    func name(_ w: Int) -> String { "window \(w)" }
    func leaveFullScreen(_ w: Int) -> Bool { true }
    func goFullScreen(_ w: Int) -> Bool { true }
}
/// As the coordinator did until 2026-12-30: each listed window the first with its frame.
func firstOfFrame(_ listed: [WindowPairs.Seen], to windows: [WindowPairs.Seen]) -> [Int?] {
    listed.map { l in windows.firstIndex { WindowPairs.apart(l.frame, $0.frame) != nil } }
}
/// Two windows of one app, numbers 101 and 102 with elements 0 and 1, both filling the Virtual Desktop; `homes`: brought there
/// by a device from these places. It goes (macOS puts whatever is still on it at the main display's corner) and returns.
func goAndReturn(_ match: ([WindowPairs.Seen], [WindowPairs.Seen]) -> [Int?], homes: [CGRect]?) -> (out: [CGRect], back: [CGRect]) {
    var mac = Mac(frames: [0: fills, 1: fills])
    var kept = VirtualDesktopApps.Homes(), book = DesktopWindowLedger.Book<Int>()
    if let homes { kept.brought(101, from: homes[0]); kept.brought(102, from: homes[1]) }
    let seen = [s(fills, "Mail"), s(fills, "News")]
    let windows = zip([CGWindowID(101), 102], match(seen, seen)).compactMap { id, at in at.map { (id: id, w: $0) } }
    _ = VirtualDesktopApps.moveAllOut(windows, homes: &kept, area: vdArea, mainArea: mainArea, on: &mac, into: &book)
    for (w, f) in mac.frames where f.intersects(vd) { mac.frames[w] = CGRect(origin: mainArea.origin, size: f.size) }
    let out = [mac.frames[0]!, mac.frames[1]!]
    _ = DesktopWindowLedger.bringBack(&book, area: vdArea, on: &mac)
    return (out, [mac.frames[0]!, mac.frames[1]!])
}
let places = [r(60, 90, 900, 700), r(400, 200, 1000, 640)]
for homes in [nil, places] {
    let how = homes == nil ? "opened there" : "brought there by a device"
    let now = goAndReturn({ WindowPairs.match($0, to: $1) }, homes: homes)
    if let homes { check(now.out == homes, "\(how): each goes back where it was (\(now.out))") }
    check(now.out.allSatisfy { !$0.intersects(vd) }, "\(how): both off it")
    check(now.back == [fills, fills], "\(how): both return to it (\(now.back))")
    let before = goAndReturn({ firstOfFrame($0, to: $1) }, homes: homes)
    check(before.back != [fills, fills], "\(how): as matched before, one did not (\(before.back))")
}
check(goAndReturn({ firstOfFrame($0, to: $1) }, homes: places).back.allSatisfy { $0 != fills }, "brought by a device, before: neither returned")

// MARK: Its use

func source(_ path: String) -> String { (try? String(contentsOfFile: path, encoding: .utf8)) ?? "" }
let coordinator = source("Sources/SillHost/StreamCoordinator.swift"), sizer = source("Sources/SillHost/WindowSizer.swift")
if let on = coordinator.range(of: "    private func windowsOn(_ bounds: CGRect, besides known: ") {
    let rest = coordinator[on.upperBound...]
    let body = String(rest[..<(rest.range(of: "\n    }\n")?.lowerBound ?? rest.endIndex)])
    check(body.contains("WindowPairs.match(its.map { listed[$0].seen }, to: windows.map(\\.seen))"), "the Virtual Desktop's windows matched one to one, app by app")
    check(body.contains("(info[kCGWindowName as String] as? String) ?? \"\""), "by their titles too")
    check(body.contains("!known.contains(where: { $0.id == id })") && body.contains("!known.contains { CFEqual($0.w.element, a.element) }"),
          "one matched already is out, its number and its element")
    check(!body.contains("axWindow(pid"), "never by the frame alone")
} else { check(false, "windowsOn not found") }
check(coordinator.contains("then: windowsOn(bounds, besides: full) ?? [])"), "those just out of full screen are known, and out of the second look")
check(sizer.contains("minimized as? Bool == true { return nil }\n            return (element: c, seen:"), "one in the Dock, which keeps its frame, is none of them")
check(sizer.contains("private static let frameTolerance: CGFloat = 4") && WindowPairs.tolerance == 4, "as near as WindowSizer's own matches")

print(failed == 0 ? "window-pairs: \(passed) checks passed" : "window-pairs: \(failed) of \(passed + failed) checks FAILED")
exit(failed == 0 ? 0 : 1)
