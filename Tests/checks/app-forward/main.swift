// AppForward (Sources/SillHost/AppForward.swift): an app and its window brought forward for a device without Sill waiting with
// it. Found by reading on 2026-12-30: a click on a window whose app hangs held every device's input for a second and more.
// Tests/checks/app-forward/run.sh compiles it. Nothing here goes by the clock: the stand-in app answers when it is let.
import Foundation

var passed = 0, failed = 0
func check(_ ok: Bool, _ what: String) {
    if ok { passed += 1 } else { failed += 1 }
    print("\(ok ? "ok  " : "FAIL") \(what)")
}

// MARK: What is asked, in which order

typealias Came = AppForward.Came
/// One bringing forward: `answers`: the app takes the activation; `has`: Accessibility has the window; `ends`: another source is
/// chosen as this was asked.
func bring(_ steps: [AppForward.Do], activates: Bool = true, answers: Bool = true, has: Bool = true, raises: Bool = true, ends: String? = nil,
           wanted: AppForward.Wanted = AppForward.Wanted()) -> (came: Came, asked: [String]) {
    var asked: [String] = []
    func ask(_ what: String) { asked.append(what); if what == ends { wanted.end() } }
    let came = AppForward.run(steps, wanted: wanted, activate: activates ? { ask("front"); return answers } : nil,
                              window: { () -> Int? in ask("window"); return has ? 7 : nil }, key: { _ in ask("key") }, raise: { _ in ask("raise"); return raises })
    return (came, asked)
}
func same(_ got: (came: Came, asked: [String]), _ came: Came, _ asked: [String]) -> Bool { got.came == came && got.asked == asked }

check(same(bring([.key]), Came(answered: true, found: true, raised: false), ["front", "window", "key"]), "a click beside its app: the app in front, then its window key")
check(same(bring([.key, .raise]), Came(answered: true, found: true, raised: true), ["front", "window", "key", "raise"]), "a covered one: key, then raised")
check(same(bring([.raise, .key]), Came(answered: true, found: true, raised: true), ["front", "window", "raise", "key"]), "a pick: raised, then key")
check(same(bring([.raise], activates: false), Came(answered: true, found: true, raised: true), ["window", "raise"]), "a scroll on a covered one: raised, its app left as it is")
check(same(bring([.key, .raise], answers: false), Came(answered: false, found: false, raised: false), ["front"]), "an app that let the first question run out is asked nothing more")
check(same(bring([.key, .raise], has: false), Came(answered: true, found: false, raised: false), ["front", "window"]), "a window Accessibility does not have: nothing pressed on")
check(same(bring([.raise], raises: false), Came(answered: true, found: true, raised: false), ["front", "window", "raise"]), "a raise refused is told")
check(same(bring([]), Came(), ["front"]), "nothing to do with the window: it is not looked for")

let over = AppForward.Wanted()
check(over.still && over.end() && !over.still && !over.end(), "no longer wanted: once, and for good")
check(same(bring([.key, .raise], wanted: over), Came(), []), "another source before it began: the app is not asked at all")
check(bring([.key, .raise], ends: "front").asked == ["front"], "another source while the app was asked: its window is not looked for")
check(bring([.key, .raise], ends: "window").asked == ["front", "window"], "...while its window was: neither key nor raised over the new one")
check(bring([.key, .raise], ends: "key").asked == ["front", "window", "key"], "...while it was made key: not raised")

// MARK: Sill's main thread while the app has not answered

let queue = DispatchQueue(label: "check.app", attributes: .concurrent)
@MainActor func waits() async {
    // The app answers once the main thread has had 50 turns: asked on the main thread, it never would.
    let let50 = DispatchSemaphore(value: 0)
    var turns = 0, onMain = false, answered = false
    let ticking = Task { @MainActor in
        while turns < 50 { turns += 1; await Task.yield() }
        let50.signal()
    }
    let wanted = AppForward.Wanted()
    let came = await AppForward.away(within: 60, wanted: wanted, on: queue) { () -> Came in
        onMain = Thread.isMainThread
        if !onMain { let50.wait() }
        answered = true
        return Came(answered: true, found: true, raised: true)
    }
    await ticking.value
    check(!onMain && answered, "the app is asked away from Sill's main thread")
    check(turns == 50 && came == Came(answered: true, found: true, raised: true), "which had its 50 turns before the app answered, and then the answer")
    check(wanted.still, "an answer in time leaves the ask wanted")

    // One that never answers: an end by the limit, and nothing more is done when it does.
    let hang = DispatchSemaphore(value: 0), done = DispatchSemaphore(value: 0)
    let given = AppForward.Wanted()
    var later = true
    let none = await AppForward.away(within: 0.05, wanted: given, on: queue) { () -> Came in
        hang.wait()
        later = given.still
        done.signal()
        return Came(answered: true, found: true, raised: true)
    }
    check(none == nil, "an app that never answers: an end all the same")
    check(!given.still, "...and what is left of the ask is not wanted any more")
    hang.signal()
    await withCheckedContinuation { c in queue.async { done.wait(); c.resume() } }
    check(!later, "...so its late answer raises nothing, and is not given twice")
}
let all = DispatchSemaphore(value: 0)
Task { @MainActor in await waits(); all.signal(); CFRunLoopStop(CFRunLoopGetMain()) }
while all.wait(timeout: .now()) == .timedOut { CFRunLoopRunInMode(.defaultMode, 1, false) }
check(AppForward.longest >= 4.5 && AppForward.longest <= 10, "the limit is over what an app with a window or two takes that answers just in time (4 to 4.5 s), and no more than ten")

// MARK: Its use

let host = (try? String(contentsOfFile: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Sources/SillHost/StreamCoordinator.swift", encoding: .utf8)) ?? ""
func body(_ start: String) -> String {
    guard let a = host.range(of: start), let b = host.range(of: "\n    }\n", range: a.upperBound..<host.endIndex) else { return "" }
    return host[a.upperBound..<b.lowerBound].split(separator: "\n").map { line in line.range(of: "// ").map { String(line[..<$0.lowerBound]) } ?? String(line) }.joined(separator: "\n")
}
let raise = body("    private func raiseIfInteracting("), pick = body("    private func activateAndRaise("), menus = body("    private func focusForMenus("),
    press = body("    private func press("), pressed = body("    private func pressed(_ action: WindowCommand.Action, element"),
    pressedKnown = body("    private func pressed(_ action: WindowCommand.Action, on w"), select = body("    func select("), forward = body("    private func bringForward(_ steps: ")
for (name, text) in [("a click or a key", raise), ("a pick", pick), ("a menu", menus), ("a window's button", press)] {
    let asks = ["activate(pid", "Self.bringForward(", "WindowSizer.makeKey(", "WindowSizer.raise(", "sizer.element(", "WindowSizer.perform(", "sizer.perform("].filter(text.contains)
    check(!text.isEmpty && asks.isEmpty, "\(name) asks no app on the main thread\(asks.isEmpty ? "" : ": " + asks.joined(separator: ", "))")
}
check(forward.contains("await AppForward.away(wanted: wanted, on: AppReach.waited) {\n            AppForward.run(steps, wanted: wanted,"), "they go through AppForward, on the queue of the apps waited for")
check(pressed.contains("await AppReach.run(on: AppReach.waited) { WindowSizer.perform(") && pressedKnown.contains("await AppReach.run(on: AppReach.waited) { WindowSizer.perform("), "...a button through AppReach")
check(press.components(separatedBy: "await pressed(cmd.action,").count == 5, "...each of the four ways to it")
check(raise.contains("holdUntil = now + AppForward.longest + 0.5\n        Task { @MainActor in\n            let did = await self.bringForward("), "what is sent to the window meanwhile is held, longer than the ask can take")
check(raise.contains("guard now - lastActivationAt > 2, forwarding == nil else {") && raise.contains("if self.forwarding === wanted { self.forwarding = nil }"), "an app that has not answered is not asked again")
check(raise.contains("guard self.heldReleases == turn else { return }"), "a hold another source has ended is left alone")
check(raise.contains("guard did.answered else {") && raise.components(separatedBy: "self.releaseHeldInput()").count == 3, "an app that did not answer: what is held goes, as after the wait")
check(select.contains("heldInput = []; holdUntil = 0; heldReleases += 1\n        forwarding?.end()"), "another source ends what an old window's app has not answered yet")
check(select.contains("answers = await activateAndRaise(window: w)\n                    if !lockAllowed.windows { await lockedMidSwitch(source); return }"), "a Mac locked while a picked window's app was asked: nothing of it is captured")
check(select.contains("if acts, answers, lockAllowed.actsOnWindows, let resized = fitToViewport(w) {"), "one that did not answer is not asked for its size")

print("\(passed) passed, \(failed) failed")
exit(failed == 0 ? 0 : 1)
