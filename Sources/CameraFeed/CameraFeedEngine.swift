#if os(macOS)
import CoreMedia
import CoreVideo
import Foundation

/// Sill Camera without CoreMediaIO (docs/camera-plan.md §24): everything between a buffer that came through the sink
/// stream and the sample that goes out to the apps. CameraFeedPolicy decides; this keeps the newest picture and the drawn
/// words, makes the samples, and says what the apps see. SillCameraDevice runs it in the camera extension with
/// CoreMediaIO's streams on both sides; Tests/checks/camera-picture and a test host (CameraTestApp, SILL_TEST_CAMERA=app)
/// run the same code with a stand-in app, since an extension runs only once macOS has installed it: until 2026-12-22 this
/// part had never run before a person tried it.
///
/// One queue at a time (the extension's client queue), and no clock of its own: every moment is given, in seconds of this
/// Mac's host clock.
package final class CameraFeedEngine {
    package private(set) var policy = CameraFeedPolicy()
    /// The newest picture taken from the sink, and the words drawn for what they say now.
    private var newest: CVPixelBuffer?
    private var words: (said: CameraFeedPolicy.Placeholder, image: CVPixelBuffer)?
    private var samples = CameraSamples()
    private var lastDemand: String
    private var wordsFailed = false

    /// One sample out to every app that runs the source stream, and its host time.
    package var send: (CMSampleBuffer, Double) -> Void = { _, _ in }
    /// The demand changed: its new text.
    package var demandChanged: (String) -> Void = { _ in }
    /// Something the log should keep.
    package var log: (String) -> Void = { _ in }

    package init() { lastDemand = CameraFeedPolicy.encode(policy.demand) }

    /// Whether a device's picture is kept here: none is once its camera paused, stopped or belongs to another.
    package var holdsPicture: Bool { newest != nil }

    // MARK: Who feeds it, what apps want

    package func sinkStart(client: UUID, seen: CameraFeedPolicy.Seen) -> CameraFeedPolicy.SinkVerdict {
        defer { publish() }
        return policy.sinkStart(client: client, seen: seen)
    }

    package func sinkStop(client: UUID) { change { $0.sinkStop(client: client) } }

    package func clientLeft(_ client: UUID, pid: Int32) { change { $0.clientLeft(client, pid: pid) } }

    /// Whether `index` is a format Sill Camera offers.
    package func formatChosen(_ index: Int) -> Bool {
        var offered = false
        change { offered = $0.formatChosen(index) }
        return offered
    }

    package func frameDurationChosen(seconds: Double) { change { $0.frameDurationChosen(seconds: seconds) } }

    package func sourceStarted(apps: [CameraFeedPolicy.App]) {
        change {
            $0.sourceStarted()
            _ = $0.appsNow(apps)
        }
    }

    package func sourceStopped() { change { $0.sourceStopped() } }

    package func appsNow(_ apps: [CameraFeedPolicy.App]) { if policy.appsNow(apps) { publish() } }

    /// The policy hears of it, a picture it retired goes, and a demand it changed is said.
    private func change(_ body: (inout CameraFeedPolicy) -> Void) {
        body(&policy)
        if policy.frameAt == nil { newest = nil }
        publish()
    }

    private func publish() {
        let text = CameraFeedPolicy.encode(policy.demand)
        guard text != lastDemand else { return }
        lastDemand = text
        demandChanged(text)
    }

    // MARK: The pictures

    /// A buffer from the sink stream: Sill's words, or a picture of the device's. `more`: others wait behind it.
    package func take(_ image: CVPixelBuffer, from client: UUID, more: Bool, at now: Double) {
        if CameraWords.isWords(image) {
            guard let text = CameraWords.text(image), policy.said(text, by: client) else {
                log("Sill Camera: Sill said something that does not read")
                return
            }
            if policy.frameAt == nil { newest = nil }
            publish()
            tick(at: now)
            return
        }
        let before = policy.trouble
        switch policy.frame(from: client, width: CVPixelBufferGetWidth(image), height: CVPixelBufferGetHeight(image),
                            pixelFormat: CVPixelBufferGetPixelFormatType(image), more: more, at: now) {
        case .send:
            newest = image
            picture(image, at: now)
        case .kept:
            newest = image
        case .notFeeder, .notLive, .wrongSize, .wrongFormat:
            if policy.trouble != before { publish() }
        }
    }

    /// The feed's timer, `tickInterval` apart while an app runs the stream: what goes out now, if anything.
    package func tick(at now: Double) {
        switch policy.tick(at: now) {
        case .frame?:
            if let newest { picture(newest, at: now) }
        case .placeholder(let said)?:
            if words?.said != said, let image = Placeholder.draw(said) { words = (said, image) }
            guard let image = words?.image else { return }
            switch samples.make(image, fps: policy.fps, at: CameraSamples.time(now)) {
            case .success(let sample):
                send(sample, now)
                if policy.wordsSent() { publish() }
            case .failure(let why):
                if !wordsFailed { wordsFailed = true; log("Sill Camera: its words could not go out (\(why))") }
            }
        case nil:
            break
        }
    }

    private func picture(_ image: CVPixelBuffer, at now: Double) {
        switch samples.make(image, fps: policy.fps, at: CameraSamples.time(now)) {
        case .success(let sample):
            send(sample, now)
            if policy.pictureSent() { publish() }
        case .failure(let why):
            newest = nil
            guard policy.unsendable(why.status) else { return }
            log("Sill Camera: no sample could be made of the device's picture, \(CVPixelBufferGetWidth(image))×\(CVPixelBufferGetHeight(image)) (\(why)): apps see words instead")
            publish()
        }
    }
}
#endif
