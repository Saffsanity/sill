import Foundation

/// What a device's connection has not taken yet, and when a device is too far behind to keep: at home and away, every
/// route (docs/steps/2026-11-29-home-pacing.md). Pure (Foundation only), checked with swiftc (Tests/checks/home-pacing).
///
/// What a connection "has not taken" is Network.framework's own queue, in Sill's memory: `.contentProcessed` comes once
/// the kernel has a message's last byte, so the kernel's send buffer and the network's queues come on top, unseen.
///
/// - `FrameTimes`: when each frame a connection has not taken was handed to it. The oldest one's wait is the ceiling's
///   (`oldestWait`); at home the time cap (`HomePacing.homeLate`) reads it as `lateWait`, which counts a frame's wait
///   from when the keyframe ahead of it was taken, if that is later: a keyframe takes as long as the link needs for its
///   size (a Retina one a second on a phone's hotspot), and the frames behind it are not late for that.
/// - The ceiling (`eviction`): a device whose connection holds more than `ceilingBytes`, at any time, or whose oldest
///   frame not taken has waited more than `ceilingWait` at home or `remoteCeilingWait` away (after its grace), is
///   dropped. Beside it the drain backstop, as since the first commit: nothing taken for `deadAfter` at home, no frame
///   for `remoteDeadAfter` away, after its grace.
/// - At home since 2026-12-28 what counts is that bytes go, not whole frames (docs/steps/2026-12-28-weak-home.md): a big
///   frame is handed over in pieces (`inPieces`), each one taken restarts the drain clock, and the ceiling's wait of a frame
///   behind a keyframe begins once that keyframe is taken (`FrameTimes.ceilingWait`). Before, a picture that a weak link
///   needed more than 4 s for, or 10 s with what waited before it, ended the session, and the device came back into the same. StreamServer drops a device once, with one line (`line`), cancels its
///   connection and queues nothing more for it; the device reconnects as from any drop. Until 2026-11-29 only the drain
///   backstop dropped a device, which a slow but live link never meets, and it printed its line again at every frame
///   until the cancel was through (issue #359: 258 lines in 4 s, 12 GB queued).
package enum Backlog {
    // MARK: The numbers (docs/steps/2026-11-29-home-pacing.md has the measurements behind them)

    /// The drain backstop at home: nothing taken for this long, not one piece of a big frame, once `graceAfterConnect` has passed since the device
    /// was admitted (the catalog and the first keyframe), is a device that stopped reading (app killed, device asleep).
    /// Time-based rather than a frame count: a slow decoder or the connect burst can hold many frames and be alive.
    package static let deadAfter: TimeInterval = 4
    package static let graceAfterConnect: TimeInterval = 8
    /// The same away, where a keyframe takes seconds on a slow uplink (1.5 MB at 2 Mbit/s: 6 s).
    package static let remoteDeadAfter: TimeInterval = 15
    package static let remoteGrace: TimeInterval = 15
    /// The ceiling on what one connection may hold: twice the largest frame a device takes
    /// (StreamMessage.maxFramePayload, 32 MiB). The pacing keeps a queue to a few megabytes; this is the backstop for
    /// what it lets through whatever is queued (a restarted stream's first keyframe, the catalog, thumbnails).
    package static let ceilingBytes = 64 << 20
    /// The ceiling on how long the oldest frame may wait, after the grace. Away twice `remoteDeadAfter`, and above the most
    /// remote pacing holds on a 0.3 Mbit/s link (its budget, its hold cap and a keyframe: about 24 s, issue #427). At home
    /// the same since 2026-12-28 (10 s before): a Retina picture of 1.5 MB takes 24 s at 0.5 Mbit/s, and a link that needs
    /// longer than this for one picture carries nothing of use. The queue is bounded by bytes, not by this (`ceilingBytes`,
    /// HomePacing's budget and hold).
    package static let ceilingWait: TimeInterval = 30
    package static let remoteCeilingWait: TimeInterval = 30

    // MARK: A big frame in pieces, at home

    /// What a big frame is handed over in, so that a slow link shows that it takes them: at 0.13 Mbit/s one still goes
    /// within `deadAfter`.
    package static let piece = 64 * 1024

    /// Whether a frame of `bytes` for a device at home is handed over in pieces: a keyframe (the picture a weak link takes
    /// longest for, a few a minute), and any frame while the link does not keep up. The rest go whole, as ever.
    package static func inPieces(bytes: Int, isKeyframe: Bool, keepsUp: Bool) -> Bool {
        bytes > piece && (isKeyframe || !keepsUp)
    }

    // MARK: Too far behind

    package enum Eviction: Equatable {
        /// No frame taken for this many seconds: a device that stopped reading (the drain backstop).
        case notDraining(seconds: Int)
        /// Past the ceiling: its connection holds `bytes`, its oldest frame has waited `wait` seconds.
        case tooFarBehind(bytes: Int, wait: TimeInterval)
    }

    /// Whether a device is dropped now, and why: its connection holds more than `ceilingBytes` (at any time); or, once
    /// its grace has passed since it was admitted (`connectedFor`), nothing was taken for longer than its route's drain
    /// backstop (`noFrameTakenFor`: StreamServer's drain clock, nil with nothing waiting), or its oldest frame not
    /// taken has waited longer than its route's ceiling (`oldestFrameWait`, `FrameTimes.ceilingWait`).
    package static func eviction(away: Bool, connectedFor: TimeInterval, noFrameTakenFor: TimeInterval?,
                                 bytes: Int, oldestFrameWait: TimeInterval) -> Eviction? {
        if bytes > ceilingBytes { return .tooFarBehind(bytes: bytes, wait: oldestFrameWait) }
        guard connectedFor > (away ? remoteGrace : graceAfterConnect) else { return nil }
        if let quiet = noFrameTakenFor, quiet > (away ? remoteDeadAfter : deadAfter) { return .notDraining(seconds: Int(quiet)) }
        if oldestFrameWait > (away ? remoteCeilingWait : ceilingWait) { return .tooFarBehind(bytes: bytes, wait: oldestFrameWait) }
        return nil
    }

    /// The one line a dropped device gets: "Client not draining for 4 s, dropping: 192.168.1.20:52114", as since the
    /// first commit, or "Client too far behind (64.1 MB queued for it, its oldest frame waiting 3 s), dropping: …".
    package static func line(_ e: Eviction, endpoint: String) -> String {
        switch e {
        case .notDraining(let seconds):
            return "Client not draining for \(seconds) s, dropping: \(endpoint)"
        case .tooFarBehind(let bytes, let wait):
            return "Client too far behind (\(megabytes(bytes)) queued for it, its oldest frame waiting \(Int(wait)) s), dropping: \(endpoint)"
        }
    }

    /// 67_200_000 → "67.2 MB" (10^6 bytes, as LinkJudge's lines count them), 900_000 → "0.9 MB".
    package static func megabytes(_ n: Int) -> String {
        let tenths = Int((Double(n) / 100_000).rounded())
        return "\(tenths / 10).\(tenths % 10) MB"
    }

    // MARK: The frames a connection has not taken

    /// When each frame a connection has not taken yet was handed to it, oldest first, by a clock that never steps
    /// (seconds of system uptime). A connection takes its messages in order, so the frame taken is always the oldest one
    /// still there.
    package struct FrameTimes: Equatable {
        private struct Frame: Equatable { var at: TimeInterval; var keyframe: Bool }
        private var times: [Frame] = []
        private var head = 0
        /// When the last keyframe it took was taken: the frames behind it count their wait for the time cap from then.
        private var keyframeTakenAt = -TimeInterval.infinity

        package init() {}

        /// Frames handed over and not taken.
        package var count: Int { times.count - head }

        /// A frame was handed to the connection at `t`.
        package mutating func handed(at t: TimeInterval, keyframe: Bool) { times.append(Frame(at: t, keyframe: keyframe)) }

        /// The oldest was taken at `t` (its `.contentProcessed`).
        package mutating func taken(at t: TimeInterval) {
            guard head < times.count else { return }
            if times[head].keyframe { keyframeTakenAt = t }
            head += 1
            if head == times.count {
                times.removeAll(keepingCapacity: true)
                head = 0
            } else if head >= 1024 {
                times.removeFirst(head)
                head = 0
            }
        }

        /// How long the oldest frame not taken has waited at `now`; 0 with none. The ceiling's.
        package func oldestWait(now: TimeInterval) -> TimeInterval {
            head < times.count ? max(0, now - times[head].at) : 0
        }

        /// The wait the ceiling goes by: away `oldestWait`; at home `lateWait`, since what queued behind a keyframe that a
        /// weak link took in 24 s has not itself waited for that link yet.
        package func ceilingWait(away: Bool, now: TimeInterval) -> TimeInterval {
            away ? oldestWait(now: now) : lateWait(now: now)
        }

        /// The same counted from when the keyframe ahead of it was taken, if that is later; 0 with none. The time cap's
        /// (`HomePacing.homeLate`): the frames that queued behind a keyframe while the link took it start their clock once
        /// it is taken.
        package func lateWait(now: TimeInterval) -> TimeInterval {
            head < times.count ? max(0, now - max(times[head].at, keyframeTakenAt)) : 0
        }
    }
}
