import Foundation

/// What Sill Microphone's feed does when its sound engine says that its configuration changed (docs/microphone-plan.md
/// §16): SillMicrophoneFeed in Sill.app and a test host's stand-in (MicrophoneTestOutput) carry it out. Foundation only,
/// checked with swiftc (Tests/checks/mic-feed).
///
/// An engine starts on the Mac's own output and is then moved to Sill Microphone's hidden feed, and AVAudioEngine counts
/// that move as a change of configuration: it says so 100 ms after the last change (AVAudioEngineConfigurationChange),
/// whether it still runs or, when the change was handled after the start, has stopped itself. So every new engine says it
/// once, about its own beginning. Until 2026-12-22 Sill took it for "Sill Microphone is not ready", and in the same breath
/// for "ready again": the device stopped its recording and began another, which made another engine, which said it again.
/// Noah's Mac did that six times in 1.3 s, refused the iPhone's microphone for starting too often, and heard nothing.
///
/// - The feed is there and the engine runs: nothing (`keep`).
/// - The feed is there and the engine stopped: the same engine starts again where it is (`restart`). Starting makes no
///   change of its own, so it is not said again. The device hears nothing of it.
/// - It has stopped `most` times in `window` seconds: something else keeps changing the Mac's sound. The feed rests, a
///   little longer each time, and only then is Sill Microphone said not to be ready (`rest`).
/// - The engine runs by its own word, and its timeline stands still (MicrophoneWatch): started again once; within a
///   minute of that, it rests too.
/// - The feed is gone or is another device: the engine goes and what is there is read afresh (`gone`).
/// - The engine does not start at all, while the feed is there and a device records: tried again (`StartAgain`). Until
///   2026-12-25 it was tried once for each recording: the device went on recording, and the app heard silence until the
///   microphone was turned off and on.
struct MicrophoneFeedPolicy: Equatable {
    enum Answer: Equatable {
        case keep, restart
        /// Not ready for this many seconds.
        case rest(Double)
        case gone
    }

    static let most = 4
    static let window: Double = 10
    static let rests: [Double] = [5, 15, 60]

    private var stops: [Double] = []
    private var lastStop = -Double.infinity
    private var lastStood = -Double.infinity
    private var rested = 0

    init() {}

    mutating func changed(engineRuns: Bool, feedThere: Bool, at now: Double) -> Answer {
        guard feedThere else {
            self = MicrophoneFeedPolicy()
            return .gone
        }
        // Quiet for a minute: what went wrong before is over.
        if now - lastStop >= 60 { rested = 0 }
        stops.removeAll { now - $0 >= Self.window }
        guard !engineRuns else { return .keep }
        stops.append(now)
        lastStop = now
        return stops.count > Self.most ? rest() : .restart
    }

    /// The engine says that it runs, and nothing of its timeline moves.
    mutating func stood(at now: Double) -> Answer {
        defer { lastStood = now }
        return now - lastStood < 60 ? rest() : .restart
    }

    /// The engine did not start again where it was.
    mutating func startFailed() -> Answer { rest() }

    private mutating func rest() -> Answer {
        defer { rested += 1; stops = [] }
        return .rest(Self.rests[min(rested, Self.rests.count - 1)])
    }

    /// When an output that did not start is tried again: 1 s after the first failure, then 2, 5 and 15 s after the ones that
    /// follow, then once a minute, for as long as a device records. Each failure is a line in the log, so not each second.
    struct StartAgain: Equatable {
        static let waits: [Double] = [1, 2, 5, 15, 60]
        private var tries = 0
        private var next: Double?

        init() {}

        mutating func failed(at now: Double) {
            next = now + Self.waits[min(tries, Self.waits.count - 1)]
            tries += 1
        }

        /// Whether a try is due now; never before one failed.
        func due(at now: Double) -> Bool { next.map { now >= $0 } ?? false }

        /// It started, or no device records any more.
        mutating func over() { self = StartAgain() }
    }

    // MARK: The log's lines

    static func restLine(_ seconds: Double) -> String {
        "Microphone: Sill Microphone’s sound keeps stopping on this Mac; Sill tries it again in \(Int(seconds)) s."
    }
}
