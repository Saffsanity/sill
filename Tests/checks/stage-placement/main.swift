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
