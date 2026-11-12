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
check(policy.filter == .windows([200, 201, 202]), "second instance includes its main window, sheet and popover only")
check(StageCaptureWindows(selected: selected, applications: [], windows: windows) == policy,
      "window owners also reveal a duplicate instance")
check(StageCaptureWindows(selected: selected, applications: apps.reversed(), windows: windows.reversed()) == policy,
      "reordering is not a membership change")
check(StageCaptureWindows(selected: selected, applications: apps, windows: windows.filter { $0.id != 200 }) == policy,
      "a selected window resolved by ID stays included when absent from the on-screen list")
check(StageCaptureWindows(selected: selected, applications: apps, windows: windows + [W(id: 203, owner: second)]).filter
      == .windows([200, 201, 202, 203]), "opening an owned auxiliary window changes membership")
check(StageCaptureWindows(selected: selected, applications: apps, windows: windows.filter { $0.id != 201 }).filter
      == .windows([200, 202]), "closing an owned auxiliary window changes membership")
check(StageCaptureWindows(selected: selected, applications: apps, windows: windows + [W(id: 302, owner: unrelated)]) == policy,
      "unrelated auxiliary windows do not change membership")
check(StageCaptureWindows(selected: windows[0], applications: apps, windows: windows).filter == .windows([100, 101]),
      "switching to the first instance discards the second PID's set")
check(StageCaptureWindows(selected: W(id: 200, owner: nil), applications: apps, windows: windows).filter == .windows([200]),
      "missing owner permits only the selected window")
check(StageCaptureWindows(selected: selected, applications: [second], windows: [selected]).filter == .application(20),
      "a single instance keeps app filtering")
check(StageCaptureWindows(selected: selected, applications: [second, unrelated], windows: [selected, windows[5]]).filter == .application(20),
      "different bundle identifiers keep app filtering")
check(StageCaptureWindows(selected: selected, applications: [second, second], windows: [selected, selected]).filter == .application(20),
      "repeated entries for one PID are not a collision")
check(StageCaptureWindows(selected: W(id: 200, owner: A(pid: 20, bundleID: "")),
                          applications: [A(pid: 10, bundleID: ""), A(pid: 20, bundleID: "")], windows: []).filter == .application(20),
      "empty bundle identifiers do not group unrelated processes")

// The review's cases (2026-11-12). The other copy known only to LaunchServices, with nothing on screen (hidden,
// minimized, every window closed): still a copy, so its bundle identifier's filter can't stand for this one.
check(StageCaptureWindows(selected: selected, applications: apps, windows: windows.filter { $0.owner?.pid != 10 }).filter
      == .windows([200, 201, 202]), "a copy with no window on screen still makes the window list")
check(StageCaptureWindows(selected: W(id: 200, owner: A(pid: 20, bundleID: "Example.App")),
                          applications: [A(pid: 10, bundleID: "example.app")], windows: []).filter == .windows([200]),
      "bundle identifiers compared in any case")
check(StageCaptureWindows(selected: selected, applications: [second], windows: [selected, W(id: 301, owner: nil)]).filter
      == .application(20), "a window with no owner is no copy")
check(StageCaptureWindows(selected: selected, applications: [second], windows: [selected, W(id: 400, owner: A(pid: 40, bundleID: "example.app"))]).filter
      == .windows([200]), "a copy LaunchServices does not list, seen by its window on screen, still counts")

// 20,000 seeded random looks against the rule written out: a few processes of three bundle identifiers (in two
// cases, and none), each with a few windows, some windows with no owner; the window streamed among them or not.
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
        want = copy ? .windows(Set(onList.filter { $0.owner?.pid == owner.pid }.map(\.id) + [99])) : .application(owner.pid)
    } else {
        want = .windows([99])
    }
    if got.filter != want || got != shuffled || got.selectedID != 99 { randomFailures += 1 }
}
check(randomFailures == 0, "20,000 random looks against the rule written out (\(randomFailures) differ)")

print("stage-capture-windows: \(cases) checks, \(failures) failed")
if failures > 0 { exit(1) }
