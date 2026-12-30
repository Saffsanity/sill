// PickMeanwhile (Sources/SillHost/PickMeanwhile.swift): a device's pick while the Mac still changes to another one. Found by
// reading on 2026-12-30: a second tap before the first window showed was thrown away. Tests/checks/pick-meanwhile/run.sh
// compiles it.
import Foundation

var passed = 0, failed = 0
func check(_ ok: Bool, _ what: String) {
    if ok { passed += 1 } else { failed += 1 }
    print("\(ok ? "ok  " : "FAIL") \(what)")
}

check(PickMeanwhile.does(desktop: false, asked: false, going: false) == .waits, "another window: waits for the change to end")
check(PickMeanwhile.does(desktop: false, asked: false, going: true) == .clears, "the window on its way: what waited is not wanted any more")
check(PickMeanwhile.does(desktop: true, asked: false, going: false) == .dropped, "the Desktop, which the device may ask for by itself: dropped")
check(PickMeanwhile.does(desktop: true, asked: false, going: true) == .dropped, "...the Desktop on its way too: what waited stays")
check(PickMeanwhile.does(desktop: true, asked: true, going: false) == .waits, "the Desktop a person asked for: waits")
check(PickMeanwhile.does(desktop: true, asked: true, going: true) == .clears, "...on its way already: what waited is not wanted any more")

// MARK: The coordinator's way, in small: one change at a time, and what waited runs as it ends

struct Host {
    let rule: Bool                      // false: as before 2026-12-30
    var active = 0, going: Int?, kept: Int?     // 0 the Desktop, else a window
    mutating func pick(_ source: Int, asked: Bool) {
        guard let to = going else {
            if source != active { going = source }
            return
        }
        guard rule else { return }
        switch PickMeanwhile.does(desktop: source == 0, asked: asked, going: source == to) {
        case .waits: kept = source
        case .clears: kept = nil
        case .dropped: break
        }
    }
    mutating func ends() {
        guard let to = going else { return }
        active = to; going = nil
        if let k = kept { kept = nil; if k != active { going = k } }
    }
}
var seed: UInt64 = 20261230
func random(_ n: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int((seed >> 33) % UInt64(n)) }
var wrong = 0, wrongBefore = 0, meanwhile = 0, byItself = 0
for _ in 0..<20_000 {
    var now = Host(rule: true), before = Host(rule: false), last = 0
    for _ in 0..<(1 + random(8)) {
        switch random(5) {
        case 0, 1, 2:                   // a window tapped, or one brought to the Desktop
            last = random(4)
            if now.going != nil { meanwhile += 1 }
            now.pick(last, asked: true); before.pick(last, asked: true)
        case 3 where now.going != nil:  // the device's own ask for the Desktop, landing in a change
            byItself += 1
            now.pick(0, asked: false); before.pick(0, asked: false)
        default:
            now.ends(); before.ends()
        }
    }
    for _ in 0..<3 { now.ends(); before.ends() }
    if now.active != last || now.going != nil || now.kept != nil { wrong += 1 }
    if before.active != last { wrongBefore += 1 }
}
check(wrong == 0, "20,000 random runs of taps: what a person tapped last streams (\(wrong) not)")
check(wrongBefore > 5_000, "...where the rule as it was left another \(wrongBefore) times")
check(meanwhile > 10_000 && byItself > 2_000, "...with \(meanwhile) taps in a change and \(byItself) of the device's own asks")

// MARK: Its use

let host = (try? String(contentsOfFile: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Sources/SillHost/StreamCoordinator.swift", encoding: .utf8)) ?? ""
func body(_ start: String) -> String {
    guard let a = host.range(of: start), let b = host.range(of: "\n    }\n", range: a.upperBound..<host.endIndex) else { return "" }
    return String(host[a.upperBound..<b.lowerBound])
}
let pick = body("    private func handlePick("), kept = body("    private func keptMeanwhile("), bring = body("    private func bringToDesktop(")
check(pick.contains("        if switching {\n            if keptMeanwhile(source, why: why) { return }\n"), "a pick in a change goes by it first")
check(kept.contains("guard restartOf == nil, startingAgain == nil, let going = selecting?.target else {"), "one while the same source starts again: the rule of before")
check(kept.contains("PickMeanwhile.does(desktop: source == .desktop, asked: asked, going: source == going)"), "each by what it is and where the Mac is going")
check(kept.contains("case .waits:\n            picks += 1\n            pickArrivedWhileSwitching = source; pickArrivedWhy = why\n"), "one that waits runs as the change ends, and counts as a pick")
check(kept.contains("case .clears:\n            picks += 1\n            pickArrivedWhileSwitching = nil; pickArrivedWhy = nil\n"), "the one on its way leaves nothing waiting")
check(kept.contains("if source != .desktop { picks += 1 }"), "a window picked while the same source starts again counts too: a minimized one before it gives way")
check(bring.contains("if !keptMeanwhile(.desktop, why: toDesktop, asked: true) {"), "a window brought to the Desktop asks for it for certain")
check(bring.contains("while pickArrivedWhileSwitching == .desktop || switching || active != .desktop,") && bring.contains("guard (selecting?.target ?? active) == .desktop else { return }"),
      "...and is brought once the Desktop is there, or not at all")
check(host.contains("Task { @MainActor in await self.handlePick(pick, why: pickWhy"), "what waited is a pick like any")

print("\(passed) passed, \(failed) failed")
exit(failed == 0 ? 0 : 1)
