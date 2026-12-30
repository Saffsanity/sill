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
        /// The window did not go to Sill's display in two tries, or its app refused the move: it streams from its own place
        /// until it is picked again, fitted there to the device as any window in regular mode is (until 2026-12-25 it was
        /// not: it stayed at its Mac size, small and letterboxed, whatever the device did).
        case moveRefused
        /// Not set by the coordinator in the 0.7.1 integration (fix-071-community): a window that came
        /// home as Virtual Display was turned off is fitted as main fits it, until Noah says otherwise.
        case restored(fit: CGSize?)
        /// Something else on this Mac kept taking it back from Sill (StagePull): it streams from its own place, at the size it
        /// has there, until it is picked again. Not fitted either: what takes a window back sizes it back too.
        case takenBack
    }

    let window: CGWindowID
    let owner: pid_t?
    let reason: Reason

    func matches(_ window: CGWindowID, owner: pid_t?) -> Bool {
        self.window == window && self.owner == owner
    }

    var blocksStaging: Bool {
        switch reason {
        case .moveRefused, .takenBack: return true
        case .restored: return false
        }
    }

    /// Whether a fit that goes ahead ends the hold: not the refused move's, which lasts until the window is picked again.
    var endsWithFit: Bool { !blocksStaging }

    func blocksFitting(to size: CGSize) -> Bool {
        switch reason {
        case .moveRefused: return false
        case .takenBack: return true
        case .restored(let fit): return fit.map { StagePlacementWait.sameSize($0, size) } == true
        }
    }
}

/// A window that something else on this Mac, a window manager say, takes back each time Sill moves or sizes it. Sill put it
/// where it streams from again each time, and the picture started again with it: every five seconds or so, without end
/// (issue #714: placed on Sill's display, five seconds later back at its tile, placed again). Two put back, as after a
/// drag off by hand or in Mission Control; the third within `within` is let go: the window streams where that keeps it
/// (`StageSelectionHold.takenBack`) until it is picked again, which counts anew. Whatever takes it, and however it is
/// called: Sill goes by the window alone.
struct StagePull {
    static let most = 3
    /// Seconds from the first of them to the last. A manager answers within seconds, or at its next change of a window.
    static let within: TimeInterval = 60

    private var window: CGWindowID?
    private var owner: pid_t?
    private var times: [TimeInterval] = []

    /// `window` was found taken back at `now` (seconds, a clock that only goes forward); true: Sill lets it go.
    mutating func taken(_ window: CGWindowID, owner: pid_t?, at now: TimeInterval) -> Bool {
        if window != self.window || owner != self.owner { times = [] }
        self.window = window
        self.owner = owner
        times = times.filter { now - $0 <= Self.within } + [now]
        return times.count >= Self.most
    }

    /// Whether a window Sill fitted where it is has been sized back: from the size it was given (`fitted`) to the one it had
    /// just before (`from`). Any other size is a person's drag or the app's own, and is no one's taking back.
    static func sizedBack(from: CGSize, fitted: CGSize, now: CGSize) -> Bool {
        !StagePlacementWait.sameSize(from, fitted) && StagePlacementWait.sameSize(from, now)
    }

    /// The log's line as Sill lets it go.
    static func line(app: String) -> String {
        "\(app)'s window was taken back \(most) times in a minute (by a window manager on this Mac?); Sill leaves it where it is and streams it there until it is picked again."
    }

    /// The menu's and Settings' word for it, after "real window (virtual display: …)" and "Streamed where it is: …".
    static var summary: String { String(localized: "another app keeps moving it back") }
}
