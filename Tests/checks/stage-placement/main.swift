import CoreGraphics
import Foundation

let old = CGRect(x: 2000, y: 30, width: 832, height: 750)
let target = CGRect(x: 2000, y: 30, width: 750, height: 832)
let movedOld = old.offsetBy(dx: 0, dy: -82)
let movedTarget = target.offsetBy(dx: 0, dy: -82)
let constrained = CGRect(x: 2000, y: -52, width: 1000, height: 832)

@MainActor
func check(_ name: String, refitting: Bool = true, axSize: CGSize?, frame: (Int) -> CGRect?,
           expected: CGRect?, settled: Bool, at expectedTime: Int) async {
    let start = ContinuousClock.now
    var elapsed = 0
    let result = await StagePlacementWait.wait(before: old, target: target, axSize: axSize,
                                               refitting: refitting, read: { frame(elapsed) },
                                               now: { start.advanced(by: .milliseconds(elapsed)) },
                                               pause: {
        elapsed += 20
        precondition(elapsed <= 1000, "\(name): the wait exceeded its deadline")
    })
    precondition(result.frame == expected && result.settled == settled && elapsed == expectedTime,
                 "\(name): expected \(String(describing: expected)) at \(expectedTime) ms, got \(result) at \(elapsed) ms")
    print("PASS \(name) at \(elapsed) ms")
}

await check("AX accepted, old size moves before commit", axSize: target.size,
            frame: { $0 >= 700 ? movedTarget : ($0 >= 40 ? movedOld : old) },
            expected: movedTarget, settled: true, at: 700)
await check("AX accepted a constrained size at a different origin", axSize: constrained.size,
            frame: { $0 >= 700 ? constrained : old }, expected: constrained, settled: true, at: 700)
await check("AX commit after deadline", axSize: target.size, frame: { _ in movedOld },
            expected: movedOld, settled: false, at: 1000)
await check("a transient size does not make the old size eligible", axSize: target.size,
            frame: { $0 == 80 ? constrained : movedOld }, expected: movedOld, settled: false, at: 1000)
await check("AX refused resize", axSize: old.size, frame: { _ in old },
            expected: old, settled: true, at: 160)
await check("AX unavailable on first placement", refitting: false, axSize: nil, frame: { _ in old },
            expected: old, settled: true, at: 40)
// A first placement that reaches the target's size at another origin (AppKit anchoring an edge) is
// not taken at once: only a refit after a turn accepts the size alone; this one waits to be still.
await check("first placement at the target's size, another origin: waits until it is still", refitting: false, axSize: nil,
            frame: { $0 >= 40 ? movedTarget : old }, expected: movedTarget, settled: true, at: 100)
await check("window disappears after AX accepted", axSize: target.size, frame: { $0 < 100 ? old : nil },
            expected: nil, settled: false, at: 160)

@MainActor
func checkCrossings() async throws {
    let physical = CGRect(x: 100, y: 70, width: 900, height: 568)
    let fixed = CGRect(x: 2000, y: 30, width: 900, height: 568)
    var live = physical
    var moves = 0
    var ticks = 0
    for landsAt in [6, 30, 51] {
        moves = 0
        ticks = 0
        live = physical
        let result = try await StagePlacementWait.cross(live, inside: { $0.minX >= 2000 }, read: { live },
                                                       move: { moves += 1 }, pause: {
            ticks += 1
            if ticks == landsAt { live = fixed }
        })
        precondition(result == (landsAt <= 50 ? fixed : physical))
        precondition(moves == (landsAt <= 25 ? 1 : 2) && ticks == min(landsAt, 50))
        precondition(result.size == fixed.size, "a crossing never changes fixed dimensions")
    }
    let unchanged = try await StagePlacementWait.cross(fixed, inside: { $0 == fixed },
        read: { fatalError("an already staged window was polled") },
        move: { fatalError("an already staged window was moved") })
    precondition(unchanged == fixed)
    let refused = StageSelectionHold(window: 11, owner: 7, reason: .moveRefused)
    precondition(refused.matches(11, owner: 7) && !refused.matches(11, owner: 8) && !refused.matches(12, owner: 7))
    precondition(refused.blocksStaging && !refused.blocksFitting(to: target.size) && !refused.blocksFitting(to: old.size) && !refused.endsWithFit,
                 "a refused move holds the move alone: fitted where it is, at each size, and held on")
    let restored = StageSelectionHold(window: 11, owner: 7, reason: .restored(fit: old.size))
    precondition(restored.endsWithFit && !restored.blocksStaging && restored.blocksFitting(to: old.size) && !restored.blocksFitting(to: target.size))
    // The coordinator's side, read as text: a turn or a text size fits such a window instead of returning.
    let coordinator = (try? String(contentsOfFile: "Sources/SillHost/StreamCoordinator.swift", encoding: .utf8)) ?? ""
    precondition(coordinator.contains("            if hold.blocksFitting(to: target) { return nil }\n            if hold.endsWithFit { stageHold = nil }\n"), "the hold outlives the fit")
    precondition(coordinator.contains("$0.matches(id, owner: owner) && $0.blocksStaging } ?? false) {\n                await select(active)\n                return\n            }\n        }\n"),
                 "a new panel tries the stage again only for a window not held")
    print("PASS fixed-sized crossing, bounded refusal, owner isolation and restored viewport")
}

try await checkCrossings()

// MARK: A window something else keeps taking back (StagePull, issue #714)

/// A window manager that takes the window back `after` seconds from each time Sill puts it on its display, and Sill's looks
/// every two seconds: how many times the picture starts again in ten minutes, and whether the window is let go.
func tugOfWar(after: Double, rule: Bool, times: Int = .max) -> (restarts: Int, letGo: Bool) {
    var pull = StagePull(), restarts = 0, letGo = false, placed: Double? = 0, tooks = 0
    var t = 0.0
    while t < 600 {
        t += 2
        guard let p = placed, t - p >= after, tooks < times else { continue }
        tooks += 1
        restarts += 1
        if rule, pull.taken(11, owner: 7, at: t) { letGo = true; placed = nil } else { placed = t }
    }
    return (restarts, letGo)
}

func checkPulls() {
    // The report's own times: placed, back at its tile about five seconds later, placed again.
    precondition(tugOfWar(after: 5, rule: false).restarts == 100, "without the rule: a restart every six seconds for as long as it streams")
    let end = tugOfWar(after: 5, rule: true)
    precondition(end.restarts == 3 && end.letGo, "the third one ends it")
    precondition(tugOfWar(after: 0.1, rule: true).restarts == 3 && tugOfWar(after: 25, rule: true).letGo, "a quick manager and a slow one")
    let twice = tugOfWar(after: 5, rule: true, times: 2)
    precondition(twice.restarts == 2 && !twice.letGo, "dragged off by hand twice: put back both times, as before")
    var pull = StagePull()
    precondition(!pull.taken(11, owner: 7, at: 0) && !pull.taken(11, owner: 7, at: 50) && !pull.taken(11, owner: 7, at: 100)
                 && !pull.taken(11, owner: 7, at: 150), "one now and then is never the end of it")
    pull = StagePull()
    precondition(!pull.taken(11, owner: 7, at: 0) && !pull.taken(11, owner: 7, at: 30) && pull.taken(11, owner: 7, at: 60), "three in a minute to the second")
    pull = StagePull()
    precondition(!pull.taken(11, owner: 7, at: 0) && !pull.taken(11, owner: 7, at: 5) && !pull.taken(12, owner: 7, at: 10)
                 && !pull.taken(12, owner: 7, at: 15) && !pull.taken(12, owner: 8, at: 16) && !pull.taken(12, owner: 8, at: 17), "each window for itself, and its owner")
    // Let go: neither moved nor sized, until it is picked again.
    let hold = StageSelectionHold(window: 11, owner: 7, reason: .takenBack)
    precondition(hold.blocksStaging && !hold.endsWithFit && hold.blocksFitting(to: target.size) && hold.blocksFitting(to: old.size), "left where it is, at its size")
    // In place: sized back to what it had before the fit, and nothing else, is taken back.
    let tile = CGSize(width: 1512, height: 950), phone = CGSize(width: 402, height: 874)
    precondition(StagePull.sizedBack(from: tile, fitted: phone, now: tile) && StagePull.sizedBack(from: tile, fitted: phone, now: CGSize(width: 1511, height: 949)), "back at its tile")
    precondition(!StagePull.sizedBack(from: tile, fitted: phone, now: CGSize(width: 900, height: 950)), "a person's drag to another size")
    precondition(!StagePull.sizedBack(from: tile, fitted: phone, now: phone), "the fit itself, seen late")
    precondition(!StagePull.sizedBack(from: phone, fitted: phone, now: phone), "a fit that changed nothing")
    precondition(StagePull.line(app: "Safari") == "Safari's window was taken back 3 times in a minute (by a window manager on this Mac?); Sill leaves it where it is and streams it there until it is picked again.")
    precondition(StagePull.summary == "another app keeps moving it back")
    // The coordinator's side, read as text.
    let coordinator = (try? String(contentsOfFile: "Sources/SillHost/StreamCoordinator.swift", encoding: .utf8)) ?? ""
    func has(_ text: String, _ why: String) { precondition(coordinator.contains(text), why) }
    has("if stage.windowLeftDisplay { takenBack(id); await select(active); return }", "a window off Sill's display is counted before it is put back")
    has("now: Self.liveBounds(of: id)?.size ?? scw.frame.size) { takenBack(id) }\n                    await select(active)\n", "so is one sized back in place")
    has("        defer { fitFrom = (window.windowID, from, fit.after.size) }\n", "a fit notes the size it found and the one it gave")
    has("        stageHold = StageSelectionHold(window: id, owner: owner, reason: .takenBack)\n", "let go: held off the stage")
    has("{ stageHold = nil; stagePull = StagePull(); fitFrom = nil }", "a pick, or another source, counts anew")
    has("            let letGo = holdsStage && onSills\n            if letGo {\n                await stage.releaseHome()\n                await catalog.refreshWindows()\n                w = catalog.window(id: id) ?? w\n",
        "home, and Sill's display gone, before it is captured where it is")
    has("                if comeForward || letGo, !shuttingDown, acts { activateAndRaise(window: w) }\n", "in front, where it can be covered from now on")
    print("PASS a window taken back again and again: \(end.restarts) restarts, not one every few seconds; a drag off by hand is still put back")
}

checkPulls()
