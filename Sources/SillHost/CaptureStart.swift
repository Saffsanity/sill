import Foundation

/// Which ScreenCaptureKit stream is WindowCapture's, and whether its start holds. A stream's stop can come at any moment
/// of its start, and must reach the coordinator either as that start's failure or as the stop of a stream that runs:
/// one that fell between the two left the coordinator streaming a stream that had ended, its last picture on the device
/// for good (issue #645, notlikki's; #646).
///
/// - `began`: the stream is registered with how to fail the wait for its start, before it is asked to start.
/// - `stopped` before `commit`: that wait fails, if it still waits. If macOS answered the start first, the wait is
///   over and failing it does nothing, so the stop is also kept, and `commit` throws it.
/// - `commit`: the start holds. The coordinator calls it in the same turn of the main actor in which it takes the stream
///   for running, so a stop before it fails the start and one after it finds `active` set (`captureStopped`).
///
/// `Stream` is SCStream; the check has a class of its own. No lock: WindowCapture's `streamLock` is held around every
/// call, and `fail` is called outside it. Pure: Foundation only; checked with swiftc (Tests/checks/capture-restart).
struct CaptureStart<Stream: AnyObject> {
    /// What a stream's stop is.
    enum Stop {
        /// Of a stream already replaced, stopped or given up on: nothing to do.
        case replaced
        /// Of the one being started: `fail` ends the wait for its start, if it still waits.
        case starting(fail: (Error) -> Void)
        /// Of the one that runs.
        case running
    }

    /// The running stream, or the one being started.
    private(set) var current: Stream?
    /// The start that has not been committed: its stream, how to fail the wait for it, and its stop, if one came.
    private var pending: (stream: Stream, fail: (Error) -> Void, stopped: Error?)?

    /// `stream` is about to be asked to start.
    mutating func began(_ stream: Stream, fail: @escaping (Error) -> Void) {
        current = stream
        pending = (stream, fail, nil)
    }

    /// `stream` stopped by itself.
    mutating func stopped(_ stream: Stream, _ error: Error) -> Stop {
        guard current === stream else { return .replaced }
        current = nil
        guard let start = pending, start.stream === stream else { return .running }
        pending?.stopped = error
        return .starting(fail: start.fail)
    }

    /// The start answered and the caller takes the stream for running. Throws the stop that came meanwhile, or
    /// CancellationError if the stream was taken away (`taken`).
    mutating func commit() throws {
        guard let start = pending else { throw CancellationError() }
        pending = nil
        if let error = start.stopped { throw error }
    }

    /// The start of `stream` failed or did not answer in time.
    mutating func gaveUp(_ stream: Stream) {
        if pending?.stream === stream { pending = nil }
        if current === stream { current = nil }
    }

    /// The caller stops what runs or starts: the stream to stop, if there is one.
    mutating func taken() -> Stream? {
        defer { current = nil; pending = nil }
        return current
    }
}
