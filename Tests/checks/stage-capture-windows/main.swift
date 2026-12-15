import Foundation

var failures = 0
var cases = 0
func check(_ ok: Bool, _ what: String) {
    cases += 1
    print((ok ? "ok   " : "FAIL ") + what)
    if !ok { failures += 1 }
}

typealias A = StageCaptureWindows.Application
typealias W = StageCaptureWindows.Window
let first = A(pid: 10, bundleID: "example.app")
let second = A(pid: 20, bundleID: "example.app")
let unrelated = A(pid: 30, bundleID: "example.other")
let selected = W(id: 200, owner: second)
let windows = [W(id: 100, owner: first), W(id: 101, owner: first),
               selected, W(id: 201, owner: second), W(id: 202, owner: second),
               W(id: 300, owner: unrelated), W(id: 301, owner: nil)]
let apps = [first, second, unrelated]
let policy = StageCaptureWindows(selected: selected, applications: apps, windows: windows)

// Which capture (mvanhorn's PR #350's cases, for the display's capture since Noah's test of 2026-11-12).
check(policy.filter == .display, "a second copy gets the display's capture")
check(StageCaptureWindows(selected: selected, applications: [], windows: windows) == policy,
      "window owners also reveal a duplicate instance")
check(StageCaptureWindows(selected: selected, applications: apps.reversed(), windows: windows.reversed()) == policy,
      "reordering is not a change")
check(StageCaptureWindows(selected: selected, applications: apps, windows: windows.filter { $0.id != 200 }) == policy,
      "the selected window off the on-screen list is not a change")
check(StageCaptureWindows(selected: windows[0], applications: apps, windows: windows).filter == .display,
      "the first copy gets the display's capture too")
check(StageCaptureWindows(selected: W(id: 200, owner: nil), applications: apps, windows: windows).filter == .window(200),
      "a window with no owner is captured alone")
check(StageCaptureWindows(selected: selected, applications: [second], windows: [selected]).filter == .application(20),
      "a single copy keeps its app's filter")
check(StageCaptureWindows(selected: selected, applications: [second, unrelated], windows: [selected, windows[5]]).filter == .application(20),
      "different bundle identifiers keep the app's filter")
check(StageCaptureWindows(selected: selected, applications: [second, second], windows: [selected, selected]).filter == .application(20),
      "repeated entries for one process are not a copy")
check(StageCaptureWindows(selected: W(id: 200, owner: A(pid: 20, bundleID: "")),
                          applications: [A(pid: 10, bundleID: ""), A(pid: 20, bundleID: "")], windows: []).filter == .application(20),
      "empty bundle identifiers do not group unrelated processes")

// The copy's own windows coming and going (a menu, a sheet, a popover, a tooltip) never change the capture: no
// restart for them (Noah's test of 2026-11-12: 27 restarts in three minutes of menus with #350's window list).
check(StageCaptureWindows(selected: selected, applications: apps, windows: windows + [W(id: 203, owner: second)]) == policy,
      "a menu of the copy opening is not a change")
check(StageCaptureWindows(selected: selected, applications: apps, windows: windows.filter { $0.id != 201 }) == policy,
      "a sheet of the copy closing is not a change")
check(StageCaptureWindows(selected: selected, applications: apps, windows: windows + [W(id: 302, owner: unrelated)]) == policy,
      "another app's window is not a change")
// The other copy known only to LaunchServices, with nothing on screen (hidden, minimized, every window closed: the
// case Noah met, the second copy running with no window open): still a copy.
check(StageCaptureWindows(selected: selected, applications: apps, windows: windows.filter { $0.owner?.pid != 10 }).filter == .display,
      "a copy with no window on screen still makes the display's capture")
check(StageCaptureWindows(selected: W(id: 200, owner: A(pid: 20, bundleID: "Example.App")),
                          applications: [A(pid: 10, bundleID: "example.app")], windows: []).filter == .display,
      "bundle identifiers compared in any case")
check(StageCaptureWindows(selected: selected, applications: [second], windows: [selected, W(id: 301, owner: nil)]).filter
      == .application(20), "a window with no owner is no copy")
check(StageCaptureWindows(selected: selected, applications: [second], windows: [selected, W(id: 400, owner: A(pid: 40, bundleID: "example.app"))]).filter
      == .display, "a copy LaunchServices does not list, seen by its window on screen, still counts")
// The second copy quitting: back to the app's filter (one restart), and starting: the display's (one restart).
check(StageCaptureWindows(selected: selected, applications: [second], windows: windows.filter { $0.owner?.pid != 10 }).filter
      == .application(20), "the other copy gone: the app's filter again")

// What the display's capture leaves out: Sill's own windows, and macOS's own interface whatever lands on Sill's
// display (the wallpaper behind the window's corners, the Dock, notifications, Control Center, the menu bar's extras,
// Stage Manager, the screenshot tools), never the copy or another app.
let ownPID: Int32 = 77
check(StageCaptureWindows.leavesOut(A(pid: 77, bundleID: "me.saffer.sill.mac"), ownPID: ownPID), "Sill's own windows left out")
check(StageCaptureWindows.leavesOut(A(pid: 77, bundleID: ""), ownPID: ownPID), "the CLI's own process left out, with no bundle")
for id in ["com.apple.windowmanager", "com.apple.dock", "com.apple.controlcenter", "com.apple.systemuiserver",
           "com.apple.notificationcenterui", "com.apple.screencaptureui"] {
    check(StageCaptureWindows.leavesOut(A(pid: 5, bundleID: id), ownPID: ownPID), "\(id) left out")
}
check(StageCaptureWindows.leavesOut(A(pid: 5, bundleID: "com.apple.WindowManager"), ownPID: ownPID),
      "macOS's own interface left out in any case (the wallpaper's owner as macOS 27 spells it)")
check(!StageCaptureWindows.leavesOut(A(pid: 20, bundleID: "example.app"), ownPID: ownPID), "the copy itself shown")
check(!StageCaptureWindows.leavesOut(A(pid: 6, bundleID: "com.apple.appkit.xpc.openAndSavePanelService"), ownPID: ownPID),
      "the open and save panel service shown (a sandboxed copy's Save sheet)")
check(!StageCaptureWindows.leavesOut(A(pid: 7, bundleID: "com.apple.finder"), ownPID: ownPID), "another app shown")
check(!StageCaptureWindows.leavesOut(A(pid: 8, bundleID: "com.apple.dock.extra"), ownPID: ownPID),
      "an identifier that only starts with macOS's own shown")
check(!StageCaptureWindows.leavesOut(A(pid: 9, bundleID: "example.com.apple.dock"), ownPID: ownPID),
      "an identifier that only ends with macOS's own shown")
check(!StageCaptureWindows.leavesOut(A(pid: 9, bundleID: ""), ownPID: ownPID), "a process with no bundle, not this one, shown")

// 20,000 seeded random looks against the rule written out: a few processes of three bundle identifiers (in two
// cases, and none), each with a few windows, some windows with no owner; the window streamed among them or not; and
// the streamed process's windows coming and going never changing the capture.
var seed: UInt64 = 0x331
func next(_ n: Int) -> Int {
    seed = seed &* 6364136223846793005 &+ 1442695040888963407
    return Int((seed >> 33) % UInt64(n))
}
let ids = ["", "example.app", "Example.App", "example.other"]
var randomFailures = 0
for _ in 0..<20_000 {
    let processes = (0..<(1 + next(4))).map { A(pid: Int32(10 + $0), bundleID: ids[next(ids.count)]) }
    var looked: [W] = []
    for p in processes where next(4) > 0 {
        for _ in 0..<next(4) { looked.append(W(id: UInt32(100 + looked.count), owner: p)) }
    }
    if next(5) == 0 { looked.append(W(id: UInt32(100 + looked.count), owner: nil)) }
    let listed = processes.filter { _ in next(3) > 0 }               // LaunchServices' copies (some left out)
    let pick = W(id: 99, owner: next(8) == 0 ? nil : processes[next(processes.count)])
    let onList = next(2) == 0 ? looked + [pick] : looked
    let got = StageCaptureWindows(selected: pick, applications: listed, windows: onList)
    let shuffled = StageCaptureWindows(selected: pick, applications: listed.reversed(), windows: onList.reversed())
    let want: StageCaptureWindows.Filter
    if let owner = pick.owner {
        let others = (listed + onList.compactMap(\.owner)).filter { $0.pid != owner.pid }
        let copy = !owner.bundleID.isEmpty && others.contains { $0.bundleID.caseInsensitiveCompare(owner.bundleID) == .orderedSame }
        want = copy ? .display : .application(owner.pid)
        // The streamed process opening a menu or closing a sheet: the same capture.
        let churned = StageCaptureWindows(selected: pick, applications: listed,
                                          windows: onList + [W(id: 999, owner: owner)])
        if churned != got { randomFailures += 1 }
    } else {
        want = .window(99)
    }
    if got.filter != want || got != shuffled || got.selectedID != 99 { randomFailures += 1 }
}
check(randomFailures == 0, "20,000 random looks against the rule written out (\(randomFailures) differ)")

print("stage-capture-windows: \(cases) checks, \(failures) failed")
if failures > 0 { exit(1) }
