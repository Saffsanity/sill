import CoreGraphics
import Foundation

/// Waits for Window Server to commit a staged placement after the Accessibility writes return.
enum StagePlacementWait {
    static func sameSize(_ a: CGSize, _ b: CGSize) -> Bool {
        abs(a.width - b.width) <= 2 && abs(a.height - b.height) <= 2
    }

    static func close(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) <= 2 && abs(a.minY - b.minY) <= 2 && sameSize(a.size, b.size)
    }

    /// A position write can report a refusal before the move appears in the window list.
    /// Verify the crossing before any size write and give the same display one retry.
    @MainActor
    static func cross(_ frame: CGRect, inside: (CGRect) -> Bool, read: () throws -> CGRect,
                      move: () throws -> Void,
                      pause: () async -> Void = { try? await Task.sleep(for: .milliseconds(20)) })
        async throws -> CGRect {
        var live = frame
        for _ in 0..<2 where !inside(live) {
            try move()
            for sample in 0...25 {
                if sample > 0 { await pause() }
                live = try read()
                if inside(live) { return live }
            }
        }
        return live
    }

    @MainActor
    static func wait(before: CGRect?, target: CGRect, axSize: CGSize?, refitting: Bool,
                     read: () -> CGRect?,
                     now: () -> ContinuousClock.Instant = { .now },
                     pause: () async -> Void = { try? await Task.sleep(for: .milliseconds(20)) })
        async -> (frame: CGRect?, settled: Bool) {
        let taken = axSize.flatMap { size in
            before.map { !sameSize(size, $0.size) } == true ? size : nil
        }
        let deadline = now().advanced(by: .milliseconds(taken == nil ? 500 : 1000))
        var stableSince = now()
        var last = before
        var same = 0
        while true {
            let live = read()
            let sampledAt = now()
            if let live {
                let pending = taken != nil && before.map { sameSize(live.size, $0.size) } == true
                // An origin change does not commit a size. AppKit can anchor the bottom edge
                // during a resize, so accept the AX size even if the origin is still different.
                if !pending && (close(live, target) ||
                    (refitting && sameSize(live.size, target.size)) ||
                    taken.map({ sameSize(live.size, $0) }) == true) {
                    return (live, true)
                }
                if refitting ? live.size == last?.size : live == last {
                    same += 1
                } else {
                    same = 0
                    stableSince = sampledAt
                }
                if !pending, same >= 3, !refitting || sampledAt - stableSince >= .milliseconds(160) {
                    return (live, true)
                }
            } else {
                same = last == nil ? same + 1 : 0
                if same >= 3 { return (nil, false) }
            }
            if sampledAt >= deadline { return (live, false) }
            last = live
            await pause()
        }
    }
}

/// The choice belongs to a window and its owner, not to reusable window IDs.
struct StageSelectionHold {
    enum Reason {
        case moveRefused
        /// Not set by the coordinator in the 0.7.1 integration (fix-071-community): a window that came
        /// home as Virtual Display was turned off is fitted as main fits it, until Noah says otherwise.
        case restored(fit: CGSize?)
    }

    let window: CGWindowID
    let owner: pid_t?
    let reason: Reason

    func matches(_ window: CGWindowID, owner: pid_t?) -> Bool {
        self.window == window && self.owner == owner
    }

    var blocksStaging: Bool {
        if case .moveRefused = reason { return true }
        return false
    }

    func blocksFitting(to size: CGSize) -> Bool {
        switch reason {
        case .moveRefused: return true
        case .restored(let fit): return fit.map { StagePlacementWait.sameSize($0, size) } == true
        }
    }
}
