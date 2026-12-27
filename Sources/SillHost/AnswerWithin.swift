import Foundation

/// A framework call that answers through a callback, waited for at most so long (CaptureRestart). ScreenCaptureKit's
/// calls go to macOS's capture service, and a service that stops answering leaves them waiting for good: on a Mac
/// whose capture the system stopped and whose connection to that service was then interrupted (−3805, a report by mail
/// of 2026-11-29), a new stream's start never answered, so the coordinator's switch never ended and every pick after
/// it, for 4 h 40 min, was dropped without a line. With this a call that does not answer in time throws `NoAnswer`,
/// the switch goes on, and the answer, if it ever comes, goes to `late` once (a stream that started late is stopped
/// there). The first answer wins; any later one is dropped.
///
/// Pure: Foundation only (a lock and a timer on a global queue); checked with swiftc (Tests/checks/capture-restart).
enum AnswerWithin {
    /// The call did not answer in time: what was asked, and how long it was waited for. An NSError of its own domain
    /// (`domain`, code 1), which CaptureRestart reads as a capture service that does not answer.
    struct NoAnswer: Error, CustomNSError, CustomStringConvertible, Equatable {
        static let domain = "Sill.NoAnswer"
        let what: String
        let seconds: TimeInterval
        static var errorDomain: String { domain }
        var errorCode: Int { 1 }
        var errorUserInfo: [String: Any] { [NSLocalizedDescriptionKey: description] }
        var description: String { "macOS’s screen capture didn’t answer \(what) in \(AnswerWithin.words(seconds))" }
    }

    /// "5 s", "0.25 s": a wait's words, whole seconds without a fraction, else to the hundredth.
    static func words(_ seconds: TimeInterval) -> String {
        let s = max(0, seconds)
        if s == s.rounded() { return "\(Int(s)) s" }
        return "\((s * 100).rounded() / 100) s"
    }

    /// How one call was settled: by its answer or by the timeout, whichever came first, under one lock (the call
    /// answers on any thread, the timer on a global queue).
    final class Once: @unchecked Sendable {
        enum Answer: Equatable {
            /// The first: it is the call's result.
            case first
            /// After the timeout settled it, this many seconds after: the late one, said once.
            case late(TimeInterval)
            /// Any other: dropped.
            case dropped
        }
        private let lock = NSLock()
        private var settled = false
        private var gaveUpAt: TimeInterval?
        private var lateSaid = false

        /// An answer came at `t`.
        func answered(at t: TimeInterval) -> Answer {
            lock.lock(); defer { lock.unlock() }
            if !settled { settled = true; return .first }
            guard let g = gaveUpAt, !lateSaid else { return .dropped }
            lateSaid = true
            return .late(max(0, t - g))
        }

        /// The wait ran out at `t`: true when that settles it (no answer came first).
        func ranOut(at t: TimeInterval) -> Bool {
            lock.lock(); defer { lock.unlock() }
            if settled { return false }
            settled = true
            gaveUpAt = t
            return true
        }
    }

    /// Calls `call` with a function to answer through, and returns its answer, or throws `NoAnswer` once `seconds` have
    /// passed without one. An answer after that goes to `late`, with how many seconds late it came, once; any answer
    /// after the first is dropped. `seconds` at 0 or below waits for nothing: `NoAnswer` as soon as the timer runs,
    /// unless `call` answered while it was being made.
    static func wait<T>(seconds: TimeInterval, what: String,
                        _ call: (@escaping (Result<T, Error>) -> Void) -> Void,
                        late: ((Result<T, Error>, TimeInterval) -> Void)? = nil) async throws -> T {
        let once = Once()
        return try await withCheckedThrowingContinuation { (c: CheckedContinuation<T, Error>) in
            call { result in
                switch once.answered(at: ProcessInfo.processInfo.systemUptime) {
                case .first: c.resume(with: result)
                case .late(let behind): late?(result, behind)
                case .dropped: break
                }
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + max(0, seconds)) {
                guard once.ranOut(at: ProcessInfo.processInfo.systemUptime) else { return }
                c.resume(throwing: NoAnswer(what: what, seconds: seconds))
            }
        }
    }
}
