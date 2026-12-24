import Foundation
import ScreenCaptureKit
import CoreMedia
import StreamProtocol

/// Runs one ScreenCaptureKit stream (a window or a display) and hands out 420f pixel buffers.
/// The coordinator stops and restarts it whenever the client picks a different source.
///
/// A start and a stop are waited for at most `startAnswer` and `stopAnswer` (AnswerWithin): on 2026-11-29 a Mac's
/// capture service stopped answering (−3805, its connection interrupted), a new stream's start never answered, and the
/// coordinator's switch, which awaited it, never ended (CaptureRestart). A stop that comes for a stream while its start
/// is waited for fails that start, so the switch learns of it at once; `onStopped` is for a stream that had started.
final class WindowCapture: NSObject, SCStreamOutput, SCStreamDelegate {
    /// The running stream, or the one being started. Set, read and taken under `streamLock`: its frames and its stop
    /// come on ScreenCaptureKit's threads, a start and a stop on the coordinator's.
    private var current: SCStream?
    /// The start being waited for, and how to fail it (a stop of its stream meanwhile). Under `streamLock`.
    private var starting: (stream: SCStream, fail: (Error) -> Void)?
    /// The running stream's frames on their way to the encoder, held to its rate evenly (CappedFrames, EvenCap). Set and
    /// taken with `current` under `streamLock`; it works on `queue` alone, and is ended there.
    private var frames: CappedFrames?
    private let streamLock = NSLock()
    private let queue = DispatchQueue(label: "sill.capture", qos: .userInteractive)
    var onFrame: ((CVPixelBuffer, CMTime) -> Void)?
    /// The stream ended on its own after it had started (the system stopped it, its window or display went, its
    /// connection to the capture service was lost, a person stopped it at the Mac). Called on an SCK thread.
    var onStopped: ((Error) -> Void)?
    /// A start answered: the stream runs (CaptureRestart counts how long). Called before `start` returns, off the main
    /// actor.
    var onStarted: (() -> Void)?
    /// The first frame of an HDR capture names another curve than the one asked for (HDRPolicy.wrongCurve), in words; that
    /// frame and the capture's others are not used. Called on the capture's queue.
    var onWrongCurve: ((String) -> Void)?
    /// Why the last start failed (ScreenCaptureKit's error, or AnswerWithin.NoAnswer); nil after one that answered, or
    /// once forgotten (`forgetStartFailure`). Written by `start`, read by the coordinator after awaiting it.
    private(set) var lastStartFailure: Error?
    /// How long a start and a stop are waited for: a start answers in a few hundred milliseconds, a stop in tens; one
    /// that has not in this long is taken for one that never will.
    static let startAnswer: TimeInterval = 5
    static let stopAnswer: TimeInterval = 3

    func forgetStartFailure() { lastStartFailure = nil }

    /// `showsCursor`: draw the Mac cursor into the frames. The host passes false: the client draws
    /// the pointer itself (with the Mac's current shape, sent separately), so the video never
    /// carries a round-trip-late cursor. Never change this on a running stream:
    /// `SCStream.updateConfiguration` wedged the stream on macOS 27 (frames stopped, the next
    /// `stopCapture` never returned, and the coordinator's switch flag stayed set for good).
    ///
    /// `sourceRect`: `--virtual-display` only. The part of a display filter to encode, in points in
    /// the display's own coordinate system (origin at its top-left, SCStream.h), i.e. exactly the
    /// staged window's rectangle, so the device gets the window and nothing else. Nil (the default,
    /// and the whole default path) leaves the configuration exactly as it was.
    ///
    /// `width` and `height` are the caller's: the content's points at the knob held to the display's
    /// own pixel scale (CaptureScale), since ScreenCaptureKit draws a window at its display's scale
    /// and never scales it up (`scalesToFit` is left false: a window is only ever scaled down). So a
    /// window asked a pixel larger than it is, an odd side rounded up to even, is drawn 1:1 at the
    /// buffer's top-left with one black column or row past it (`CaptureScale.windowPixels`).
    /// `scaleWords` end the line ("capturing at 1x, the display's own (2x asked)").
    ///
    /// `displayHz`: the refresh rate of the display the content is on (nil when not known). Frames are asked for sooner
    /// than one frame's time apart (`StreamRate.captureInterval`), or the capture gives fewer than `fps`: 107 of 120. On a
    /// display of Sill's own (`sillsDisplay`) faster than `fps`, of the refreshes it gives every second or fourth goes on
    /// (`CappedFrames`), evenly, in HDR as in SDR; a faster one of the Mac's own is asked for `fps` a second and no more.
    ///
    /// `hdr`: 10-bit frames in that curve, from a display made as an HDR one; off: today's 420f in sRGB
    /// (HDRPolicy.captureConfiguration).
    func start(filter: SCContentFilter, width: Int, height: Int, fps: Int, displayHz: Double? = nil, sillsDisplay: Bool = false, showsCursor: Bool,
               sourceRect: CGRect? = nil, scaleWords: String? = nil, hdr: HDRChoice = .off) async throws {
        let config = HDRPolicy.captureConfiguration(hdr)
        config.width = width
        config.height = height
        config.minimumFrameInterval = CMTime(value: Int64((StreamRate.captureInterval(rate: fps, displayHz: displayHz, sills: sillsDisplay) * 1_000_000).rounded()),
                                             timescale: 1_000_000)
        config.queueDepth = CappedFrames.buffers(rate: fps, displayHz: displayHz, sills: sillsDisplay)   // headroom: a wedged encoder may keep one buffer forever
        config.showsCursor = showsCursor
        if let sourceRect {
            config.sourceRect = sourceRect
            config.ignoreShadowsDisplay = true                 // the crop is the window's frame; its shadow would be clipped anyway
            config.backgroundColor = Self.black                  // deterministic black behind the rounded corners
        }

        let stream = SCStream(filter: filter, configuration: config, delegate: self)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        // Register before starting: a stop error that arrives during start must not be swallowed
        // by the identity check in didStopWithError. It fails the start (`starting`).
        let frames = CappedFrames(rate: fps, displayHz: displayHz, sills: sillsDisplay, queue: queue) { [weak self] in self?.onFrame?($0, $1) }
        streamLock.withLock { current = stream; self.frames = frames }
        framesSeen = 0
        (asked, wrong) = (hdr, false)
        do {
            try await AnswerWithin.wait(seconds: Self.startAnswer, what: "a start") { (answer: @escaping (Result<Void, Error>) -> Void) in
                self.streamLock.withLock { self.starting = (stream, { answer(.failure($0)) }) }
                stream.startCapture { error in if let error { answer(.failure(error)) } else { answer(.success(())) } }
            } late: { result, behind in
                // Answered after the wait gave up on it: a stream that started then is stopped, and none of its frames
                // is used (it is not `current`).
                if case .success = result { stream.stopCapture { _ in } }
                print("Capture: ScreenCaptureKit answered a start \(AnswerWithin.words(CaptureRestart.tenths(behind))) late; "
                      + (Self.succeeded(result) ? "that stream was stopped." : "it had failed."))
            }
        } catch {
            streamLock.withLock {
                if starting?.stream === stream { starting = nil }
                if current === stream { current = nil; self.frames = nil }
            }
            queue.async { frames.end() }
            lastStartFailure = error
            throw error
        }
        streamLock.withLock { if starting?.stream === stream { starting = nil } }
        lastStartFailure = nil
        let crop = sourceRect.map { String(format: " sourceRect (%.0f,%.0f,%.0f,%.0f)", $0.minX, $0.minY, $0.width, $0.height) } ?? ""
        print("Capture started: \(width)×\(height) @\(fps) fps, cursor \(showsCursor ? "in" : "out"), filter \(filter.contentRect.size) scale \(filter.pointPixelScale)"
              + crop + (hdr.isOn ? ", \(HDRPolicy.words(hdr))" : "") + (scaleWords.map { ", " + $0 } ?? "") + ", " + StreamRate.captureWords(rate: fps, displayHz: displayHz, sills: sillsDisplay))
        onStarted?()
    }

    private static func succeeded(_ result: Result<Void, Error>) -> Bool {
        if case .success = result { return true }
        return false
    }

    /// A 10-bit frame's colours as macOS tagged them, for the first frame's line; nothing for today's.
    private static func colours(_ pb: CVPixelBuffer) -> String {
        guard CVPixelBufferGetPixelFormatType(pb) == HDRPolicy.pixelFormat else { return "" }
        func tag(_ key: CFString) -> String { (CVBufferCopyAttachment(pb, key, nil) as? String) ?? "none" }
        return ", 10-bit, \(tag(kCVImageBufferColorPrimariesKey)), \(tag(kCVImageBufferTransferFunctionKey)), \(tag(kCVImageBufferYCbCrMatrixKey))"
    }

    private var framesSeen = 0
    /// The curve the capture was asked for, and whether its first frame named another (`onWrongCurve`).
    private var asked = HDRChoice.off, wrong = false
    /// Held by the type: `SCStreamConfiguration.backgroundColor` is unowned(unsafe) and would not keep
    /// a temporary alive.
    private static let black = CGColor(gray: 0, alpha: 1)

    func stop() async {
        let (stream, frames): (SCStream?, CappedFrames?) = streamLock.withLock {
            let s = current, f = self.frames
            current = nil
            self.frames = nil
            if let s, starting?.stream === s { starting = nil }
            return (s, f)
        }
        guard let stream else { return }
        do {
            try await AnswerWithin.wait(seconds: Self.stopAnswer, what: "a stop") { (answer: @escaping (Result<Void, Error>) -> Void) in
                stream.stopCapture { error in if let error { answer(.failure(error)) } else { answer(.success(())) } }
            }
        } catch let noAnswer as AnswerWithin.NoAnswer {
            print("Capture: \(noAnswer.description); going on without it (none of that stream's frames is used).")
        } catch {}   // a stop that failed: the stream had stopped already
        // stopCapture returning does not mean the sample-handler queue has drained. Wait for it,
        // so no late frame, nor one held for its slot, reaches the next encoder at the old size.
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in queue.async { frames?.end(); c.resume() } }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen else { return }
        // Only the current stream's frames: one given up on (a start or a stop that did not answer) may still send some.
        guard let frames = streamLock.withLock({ current === stream ? self.frames : nil }) else { Stats.shared.bump("cap.stale"); return }
        guard let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let statusRaw = attachments.first?[.status] as? Int,
              let status = SCFrameStatus(rawValue: statusRaw)
        else { Stats.shared.bump("cap.noStatus"); return }
        // .idle frames (nothing changed) are skipped, which is what we want.
        guard status == .complete else { Stats.shared.bump(status == .idle ? "cap.idle" : "cap.status\(statusRaw)"); return }
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { Stats.shared.bump("cap.noPixels"); return }
        framesSeen += 1
        if framesSeen == 1 {
            // Where on the Mac's screens macOS says it took it: another display's place says this stream shows that one
            // (DisplayNumbers, issue #357).
            let from = (attachments.first?[.screenRect] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) }
                .map { String(format: " from (%.0f,%.0f %.0f×%.0f)", $0.minX, $0.minY, $0.width, $0.height) } ?? ""
            print("Capture: first frame \(CVPixelBufferGetWidth(pixelBuffer))×\(CVPixelBufferGetHeight(pixelBuffer))\(from)" + Self.colours(pixelBuffer))
            if let what = HDRPolicy.wrongCurve(asked, said: CVBufferCopyAttachment(pixelBuffer, kCVImageBufferTransferFunctionKey, nil) as? String) {
                wrong = true
                onWrongCurve?(what)
            }
        }
        guard !wrong else { return }
        // Its presentation time is the refresh it was shown at: what the cap counts by.
        frames.came(pixelBuffer, CMSampleBufferGetPresentationTimeStamp(sampleBuffer))
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        // Taken under the lock: the current stream's stop, the stop of the one being started (which fails its start, for
        // the switch that awaits it to decide), or one of a stream already replaced or stopped.
        let (taken, fail): (Bool, ((Error) -> Void)?) = streamLock.withLock {
            guard current === stream else { return (false, nil) }
            current = nil
            if let frames = self.frames { queue.async { frames.end() } }     // a frame held for its slot is not the next stream's
            self.frames = nil
            guard let s = starting, s.stream === stream else { return (true, nil) }
            starting = nil
            return (true, s.fail)
        }
        let which = !taken ? "replaced" : fail != nil ? "starting" : "current"
        print("Capture stream stopped (\(which)): \(error) — \((error as NSError).userInfo)")
        guard taken else { return }   // a stream we already replaced
        if let fail { fail(error); return }
        onStopped?(error)
    }
}
