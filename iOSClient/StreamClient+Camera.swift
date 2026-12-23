import AVFoundation
import CoreMedia
import Foundation
import UIKit
import StreamProtocol

/// What the views read of Share Camera now (StreamClient's `cameraLook`): whether this device offers its camera to
/// this session's Mac, whether the camera runs for it, and why not while the Mac wants it (CameraPolicy's pause).
struct CameraLook: Equatable {
    var offering = false
    var capturing = false
    var pause: String?
}

/// The camera's state for this session, main thread (StreamClient's `cameraSession`).
struct CameraSessionState {
    /// What this device last said of its offer on this connection (CameraPolicy.offerStep).
    var offer = CameraPolicy.Offer()
    /// The Mac's last type 3 (its size, rate and bitrate ceiling).
    var demand: CameraDemand?
    /// What iOS says of the camera besides the switch (CameraPolicy.Device).
    var device = CameraPolicy.Device()
    /// The pressure the format follows (CameraPolicy.Heat), and the wake for its next step down.
    var heat = CameraPolicy.Heat()
    var heatStep: DispatchWorkItem?
    /// The next try of a camera that would not open (CameraPolicy.retryAfter).
    var retry: DispatchWorkItem?
    /// The capture asked for, and the stop that waits a moment (a move, the Mac changing its mind).
    var request: CameraCapture.Request?
    var stopWork: DispatchWorkItem?
    /// Camera access asked once this launch.
    var askedAccess = false
    /// The last second the camera ran for the Mac (DeviceIdlePolicy.Uses.camera; systemUptime).
    var lastUseAt: Double?
    /// The stream's last second, for ClientStats: nil while the camera does not run.
    var second: CameraStream.Second?
    /// DEBUG: the harness set what the camera looks like (MockCatalog.seedCamera); nothing decides it then.
    var mocked = false
}

// Share Camera, this device's side (kind 46; docs/camera-plan.md §6.1, §8, §9, with §0's settlement and the
// overview's decision 4). CameraPolicy has the rules, CameraStream the stream's, CameraCapture the camera, CameraEncoder
// the encoder; this keeps the session's state and carries them out.
//
// - The switch (`shareCameraKey`, the Settings panel's This iPad group, a beta) starts off at every launch: the camera
//   runs only after the person turned it on since Sill launched; it stays on through reconnects and moves, and goes off
//   when a session starts with another Mac (StreamClient+Trust, SharedWith). A Mac this device has not proven to be one
//   it paired with is read as one that says `unpaired` (MacTrust.heard), whatever it says.
// - The offer (kind 46 type 1 without a codec): while the switch is on and the Mac's list says `camera` 1 or more,
//   on each connection, again when the Mac's camera comes back from its switch, Sill Camera's readiness, a lock or
//   pairing (it must be said again within 10 s: CameraHostPolicy.grace), with its pause when it changes; `claim` once
//   after the person turned the switch on; `stop` when the person turns it off.
// - The camera runs only while CameraPolicy.captures says so: kind 16's `camera` says `inUse` (an app on the Mac uses
//   Sill Camera and this device is it), Sill is in front, and nothing pauses it. Its format follows the Mac's type 3
//   (CameraPolicy.format, upright: the capture turns the pictures as the device turns), its bitrate CameraPolicy's.
//   iOS's interruptions (another app, multitasking, the background) leave the session to resume by itself.
// - Each second the camera runs counts as the person's use (DeviceIdlePolicy.Uses.camera); ClientStats carry its
//   frames, rate, drops and pause.
//
// Everything here is main thread; DeviceCamera runs the stream on its own queue.
extension StreamClient {
    /// This device's switch, Share Camera (#193's key): off until turned on, and off again at every launch
    /// (`resetShareCameraAtLaunch`). The device's own, never sent; read at each decision.
    static let shareCameraKey = "Sill.shareCamera"
    static var shareCameraOn: Bool { UserDefaults.standard.bool(forKey: shareCameraKey) }
    /// Posted as the switch moves in one of Sill's windows: it is the device's, so every window's camera follows it.
    static let shareCameraChanged = Notification.Name("SillShareCameraChanged")

    /// Which camera (Camera: Front | Back under the switch): front unless chosen; remembered.
    static let cameraPositionKey = "Sill.cameraPosition"
    static var cameraPosition: String { CameraCodec.position(UserDefaults.standard.string(forKey: cameraPositionKey)) }

    /// Mirror Camera, under Camera: Front | Back: off unless turned on; remembered, either camera's, this device's own.
    static let cameraMirroredKey = "Sill.cameraMirrored"
    static var cameraMirrored: Bool {
        let d = UserDefaults.standard
        return d.object(forKey: cameraMirroredKey) == nil ? CameraPolicy.mirrorDefaultOn : d.bool(forKey: cameraMirroredKey)
    }

    /// As Sill launches (SillApp): the switch off, so the camera never runs before the person turned it on in this
    /// launch (the overview's decision 4). A launch argument's value (the harness's `-Sill.shareCamera 1`) is in
    /// another domain and stays.
    static func resetShareCameraAtLaunch() {
        UserDefaults.standard.removeObject(forKey: shareCameraKey)
    }

    /// Sill's scene coming and going, the pairing scanner, and the switch moved in another of Sill's windows change what
    /// the camera may do. From init.
    func observeCameraActivation() {
        let center = NotificationCenter.default
        for name in [UIScene.didActivateNotification, UIScene.willDeactivateNotification, UIScene.didEnterBackgroundNotification,
                     UIScene.willEnterForegroundNotification, UIApplication.didBecomeActiveNotification,
                     UIApplication.willResignActiveNotification, CodeScanner.liveChanged, Self.shareCameraChanged] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let why = note.name == Self.shareCameraChanged ? "the switch, in one of Sill's windows" : "Sill's scene or the scanner"
                // A scene's activation state reads its new value once its notification has gone out.
                DispatchQueue.main.async { self?.updateCamera(why: why) }
            }
        }
    }

    // MARK: From the Mac and the person

    /// Each window list's `camera`.
    func hostCameraChanged(_ value: Int?) {
        guard hostCamera != value else { return }
        hostCamera = value
        updateCamera(why: "the Mac's list says camera \(value.map(String.init) ?? "nothing")")
    }

    /// Kind 16's `camera` for this connection. Back from a refusal (the Mac's switch, Sill Camera's readiness,
    /// pairing), the offer is said again.
    func cameraStateChanged(_ state: CameraState?) {
        // The harness's mock answers a pick with its own state, which says nothing of the camera it set.
        guard cameraState != state, !cameraSession.mocked else { return }
        if CameraPolicy.offersAgain(from: cameraState, to: state) { cameraSession.offer.offered = false }
        cameraState = state
        updateCamera(why: "the Mac says \(state.map { $0.state + ($0.app.map { " (\($0))" } ?? "") } ?? "nothing")")
    }

    /// A type 3: the Mac's size, rate and bitrate ceiling, and its keyframe ask.
    func receiveCameraDemand(_ d: CameraDemand) {
        var shape = d
        shape.keyframe = nil
        shape.token = nil
        if d.keyframe == true { cameraPipeline?.keyframeAsked() }
        #if DEBUG
        print("camera: the Mac asks \(d.width ?? 0)x\(d.height ?? 0) at \(d.fps ?? 0) fps, at most \(d.maxBitrate ?? 0) bit/s\(d.keyframe == true ? ", a keyframe" : "") (token \(d.token ?? 0))")
        #endif
        guard cameraSession.demand != shape else { return }
        cameraSession.demand = shape
        updateCamera(why: "the Mac's demand")
    }

    /// The switch moved, in Settings or on the key row's Camera: this window's camera at once, then every other
    /// window's (`shareCameraChanged`), or one with a session of its own went on sending to its Mac with the switch off.
    func cameraSwitchChanged() {
        if sharesCamera {
            cameraSession.offer.claimOwed = true
            cameraSession.offer.offered = false
        }
        updateCamera(why: "the switch \(sharesCamera ? "on" : "off")")
        NotificationCenter.default.post(name: Self.shareCameraChanged, object: nil)
    }

    /// Camera: Front | Back moved, in Settings or by the key row's Flip: this window's camera, then every other window's, since
    /// the choice is the device's; each draws its Flip afresh, whose words name the other camera.
    func cameraPositionChanged() {
        for client in [self] + SharedSwitches.others(than: self) {
            client.updateCamera(why: "the \(Self.cameraPosition) camera chosen")
            client.objectWillChange.send()
        }
    }

    /// Mirror Camera moved in Settings: this window's camera at once, then every other window's. The Mac is told nothing: the
    /// next pictures come mirrored, at the same size, through the same encoder.
    func cameraMirrorChanged() {
        for client in [self] + SharedSwitches.others(than: self) {
            client.updateCamera(why: "Mirror Camera \(Self.cameraMirrored ? "on" : "off")")
        }
    }

    /// The key row's Flip: the other camera, kept as Settings keeps it. It mirrors nothing: that is Mirror Camera, in Settings.
    func flipCamera() {
        UserDefaults.standard.set(CameraPolicy.other(Self.cameraPosition), forKey: Self.cameraPositionKey)
        cameraPositionChanged()
    }

    /// A move handed the session to its new connection (`finishMove`): the Mac knows the new one afresh, so the offer
    /// goes again on it (no claim) and the camera waits for its kind 16; the capture stays warm meanwhile.
    func cameraMoved() {
        cameraSession.offer.offered = false
        cameraSession.demand = nil
        cameraState = nil
        updateCamera(why: "a move")
    }

    /// The session ended: the camera stops at once, nothing of the session is kept.
    func resetCamera() {
        hostCamera = nil
        cameraState = nil
        cameraSession.stopWork?.cancel()
        cameraSession.heatStep?.cancel()
        cameraSession.retry?.cancel()
        let kept = (cameraSession.askedAccess, cameraSession.lastUseAt)
        cameraSession = CameraSessionState()
        cameraSession.askedAccess = kept.0
        cameraSession.lastUseAt = kept.1
        cameraPipeline?.run(nil, plan: nil)
        cameraLook = CameraLook()
    }

    // MARK: The decision

    /// The one place the camera's state is decided: what iOS says now, the offer, and the capture.
    func updateCamera(why: String) {
        guard !cameraSession.mocked else { return }
        var s = cameraSession
        let switchOn = sharesCamera      // on, and on for this session's Mac (SharedWith)
        let position = Self.cameraPosition
        // What iOS says.
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        s.device.denied = status == .denied || status == .restricted
        s.device.hasCamera = Self.cameraSourceIsPattern || CameraCapture.camera(at: position) != nil
        s.device.front = sceneInFront && !shownOnlyInPictureInPicture
        s.device.scanner = CodeScanner.live > 0
        s.device.pressure = s.heat.followed
        if !s.device.front { s.device.busy = false; s.device.multitasking = false }   // iOS says again once Sill is back
        // The offer (CameraPolicy.offerStep): said when new on this connection or changed, `claim` once after the switch
        // went on, `stop` when the person turned the switch off while the Mac takes the camera.
        let offering = CameraPolicy.offers(switchOn: switchOn, hostCamera: hostCamera, connected: connected) && !CameraPolicy.refuses(cameraState)
        let pause = CameraPolicy.pause(state: cameraState, device: s.device)
        if offering, switchOn, status == .notDetermined, !s.askedAccess {
            s.askedAccess = true
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async { self?.updateCamera(why: "camera access \(granted ? "allowed" : "refused")") }
            }
        }
        let hostTakes = connected && (hostCamera ?? 0) >= CameraCodec.generation
        if let said = CameraPolicy.offerStep(&s.offer, offering: offering, switchOn: switchOn, hostTakes: hostTakes, pause: pause, position: position) {
            if let m = CameraMessage.message(.format(said), now: Date().timeIntervalSince1970) { sendCameraControl(m.serialized()) }
            #if DEBUG
            print(said.stop == true ? "camera: stopped sharing"
                  : "camera: offered (\(position)\(said.claim == true ? ", claiming it" : "")\(pause.map { ", paused: \($0)" } ?? ""))")
            #endif
        }
        // The capture runs through iOS's own interruptions and the worst pressure (CameraPolicy.sessionRuns), so iOS
        // says when they end; its pictures go to the Mac exactly while nothing pauses it (`captures`).
        let runs = CameraPolicy.sessionRuns(offering: offering, state: cameraState, device: s.device)
        let capturing = CameraPolicy.captures(offering: offering, state: cameraState, device: s.device)
        if runs {
            s.stopWork?.cancel()
            s.stopWork = nil
            let away = remoteRoute != nil
            let device = Self.cameraSourceIsPattern ? nil : CameraCapture.camera(at: position)
            let f = CameraPolicy.format(demand: s.demand, upright: false, away: away, pressure: s.heat.followed) { w, h, fps in
                Self.cameraSourceIsPattern || CameraCapture.supports(device, width: w, height: h, fps: fps)
            }
            let request = CameraCapture.Request(position: position, width: f.width, height: f.height, fps: f.fps, mirrored: Self.cameraMirrored)
            let bitrate = CameraPolicy.bitrate(width: f.width, height: f.height, fps: f.fps, away: away, ceiling: s.demand?.maxBitrate)
            let pipeline = cameraPipeline ?? makeCameraPipeline()
            #if DEBUG
            if s.request != request { print("camera: capturing \(f.width)x\(f.height) at \(f.fps) fps, \(bitrate) bit/s (\(position)\(request.mirrored ? ", mirrored" : ""), \(why))") }
            #endif
            s.request = request
            pipeline.run(request, plan: capturing ? CameraStream.Plan(fps: f.fps, bitrate: bitrate, position: position) : nil)
        } else if s.request != nil, s.stopWork == nil {
            // The stream stops at once; the camera a moment later, unless it is wanted again meanwhile.
            cameraPipeline?.run(s.request, plan: nil)
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.cameraSession.stopWork = nil
                self.cameraSession.request = nil
                self.cameraPipeline?.run(nil, plan: nil)
                #if DEBUG
                print("camera: off")
                #endif
            }
            s.stopWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.cameraStopDelay, execute: work)
        }
        cameraSession = s
        let look = CameraLook(offering: offering, capturing: capturing, pause: offering ? pause : nil)
        if look != cameraLook { cameraLook = look }
        if capturing { DeviceIdleTimer.shared.used() }
    }

    /// How long the camera stays on after it is no longer wanted: a move or a quick change of the Mac's mind finds it
    /// still running; the green dot goes within it.
    static let cameraStopDelay = 0.5

    /// DEBUG `-SillCameraSource pattern`: CameraPattern's moving pattern instead of the camera (the simulator has
    /// none). Never in a Release build.
    static var cameraSourceIsPattern: Bool {
        #if DEBUG
        return UserDefaults.standard.string(forKey: "SillCameraSource") == "pattern"
        #else
        return false
        #endif
    }

    /// The stream's runner, made the first time the camera runs, with this session's way out.
    private func makeCameraPipeline() -> DeviceCamera {
        let p = DeviceCamera(pattern: Self.cameraSourceIsPattern)
        p.sendControl = { [weak self] data in self?.sendCameraControl(data) }
        p.sendFrame = { [weak self] data in self?.sendCameraFrame(data) ?? false }
        p.uplink = { [weak self] in self?.cameraUplink ?? SessionLink.Uplink(fenced: true, unsent: 0, takenLastSecond: 0) }
        p.onEvent = { [weak self] event in DispatchQueue.main.async { self?.cameraEvent(event) } }
        p.onSecond = { [weak self] second in DispatchQueue.main.async { self?.cameraSecond(second) } }
        cameraPipeline = p
        return p
    }

    /// What the camera says: iOS's interruptions and their end, its pressure, a missing camera.
    private func cameraEvent(_ event: CameraCapture.Event) {
        switch event {
        case .running:
            guard cameraSession.device.heard(.running) else { return }
        case .interrupted(let why):
            switch why {
            case .multitasking?: guard cameraSession.device.heard(.multitasking) else { return }
            case .busy?: guard cameraSession.device.heard(.busy) else { return }
            case .pressure?: pressureChanged(.shutdown)
            case .background?, nil: break      // the scene's own state says it
            }
        case .interruptionEnded:
            cameraSession.device.heard(.interruptionEnded)
        case .failed(let code):
            #if DEBUG
            print("camera: the capture failed (\(code)); it starts again when it can")
            #endif
            _ = code
            return
        case .pressure(let p):
            pressureChanged(p)
        case .noCamera:
            // The camera is there (`updateCamera` asks for none that is not) and would not open: looked at again a moment
            // later, never at once.
            guard cameraSession.retry == nil else { return }
            #if DEBUG
            print("camera: it would not open; tried again in \(CameraPolicy.retryAfter) s")
            #endif
            let work = DispatchWorkItem { [weak self] in
                self?.cameraSession.retry = nil
                self?.updateCamera(why: "the camera would not open")
            }
            cameraSession.retry = work
            DispatchQueue.main.asyncAfter(deadline: .now() + CameraPolicy.retryAfter, execute: work)
            return
        }
        #if DEBUG
        print("camera: \(event)")
        #endif
        updateCamera(why: "the camera: \(event)")
    }

    /// The system's pressure (CameraPolicy.Heat): a rise is taken at once (`cameraEvent` decides again), a fall a step
    /// at a time.
    private func pressureChanged(_ p: CameraPolicy.Pressure) {
        _ = cameraSession.heat.read(p, at: ProcessInfo.processInfo.systemUptime)
        wakeForHeatStep()
    }

    /// Wakes when the heat's next step down is due, takes it, decides again, and waits for the one after.
    private func wakeForHeatStep() {
        cameraSession.heatStep?.cancel()
        cameraSession.heatStep = nil
        guard let due = cameraSession.heat.nextStep else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.cameraSession.heatStep = nil
            if self.cameraSession.heat.step(at: ProcessInfo.processInfo.systemUptime) { self.updateCamera(why: "the pressure fell") }
            self.wakeForHeatStep()
        }
        cameraSession.heatStep = work
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0, due - ProcessInfo.processInfo.systemUptime), execute: work)
    }

    /// A second of the stream: its numbers for ClientStats, and the person's use while it ran (DeviceIdlePolicy).
    private func cameraSecond(_ second: CameraStream.Second) {
        guard connected else { return }
        // A run's last second closes after the camera was told to stop: it counts as use, and its figures are over.
        cameraSession.second = cameraLook.capturing ? second : nil
        if second.frames > 0 {
            cameraSession.lastUseAt = ProcessInfo.processInfo.systemUptime
            DeviceIdleTimer.shared.used()
        }
    }

    /// ClientStats' camera fields for the second just closed (CameraPolicy.reports): nil while the camera does not run.
    func cameraStatsFields(_ stats: inout ClientStats) {
        let says = CameraPolicy.reports(offering: cameraLook.offering, state: cameraState, capturing: cameraLook.capturing, pause: cameraLook.pause)
        stats.cameraPause = says.pause
        guard says.second, let s = cameraSession.second else { return }
        stats.cameraFps = s.frames
        stats.cameraKbps = s.kbps
        stats.cameraDropped = s.skipped + s.dropped
    }

    /// When the camera last ran for the Mac (DeviceIdlePolicy.Uses.camera).
    var lastCameraUseAt: Double? { cameraSession.lastUseAt }
}

/// The device's camera stream on its queue `sill.camera.media` (docs/camera-plan.md §9): the source's pictures
/// (CameraCapture, or DEBUG's PatternSource) through CameraStream into CameraEncoder (the device's own encoder; in the
/// simulator VideoToolbox's software one, never the Mac's hardware encoder), and what comes back out to the Mac: an
/// epoch's format through SessionLink.send, its frames through SessionLink.sendCamera. Its seconds and the camera's
/// events go to the main thread. Nothing here touches the views.
final class DeviceCamera {
    let queue = DispatchQueue(label: "sill.camera.media", qos: .userInitiated)
    var sendControl: ((Data) -> Void)?
    var sendFrame: ((Data) -> Bool)?
    var uplink: (() -> SessionLink.Uplink)?
    var onEvent: ((CameraCapture.Event) -> Void)?
    var onSecond: ((CameraStream.Second) -> Void)?

    private var stream = CameraStream()
    private let source: CameraSource
    private var encoder: CameraEncoder?
    private var serial = 0
    private var timer: DispatchSourceTimer?
    private var running = false
    private var encoderFailedSaid = false
    /// The encoder CameraStream asked for, made again at most once a second while VideoToolbox gives none.
    private var wanted: (encoder: CameraStream.Encoder, bitrate: Int)?
    private var retryAt = 0.0
    /// In the simulator VideoToolbox runs on the Mac: its software encoder only.
    private static let software: Bool = {
        #if targetEnvironment(simulator)
        return true
        #else
        return false
        #endif
    }()

    init(pattern: Bool) {
        if pattern {
            source = PatternSource(queue: queue)
        } else {
            source = CameraCapture(outputQueue: queue)
        }
        source.onPicture = { [weak self] image, pts in self?.picture(image, pts: pts) }
        source.onEvent = { [weak self] event in self?.onEvent?(event) }
    }

    /// From the main thread: the camera runs at `request` (nil: off), and its pictures go to the Mac with `plan` (nil:
    /// none go, the camera kept warm).
    func run(_ request: CameraCapture.Request?, plan: CameraStream.Plan?) {
        if let request { source.start(request) } else { source.stop() }
        queue.async { [self] in
            apply(stream.run(plan, at: Self.now), image: nil)
            let wants = plan != nil
            guard wants != running else { return }
            running = wants
            if wants {
                let t = DispatchSource.makeTimerSource(queue: queue)
                t.schedule(deadline: .now() + 1, repeating: 1, leeway: .milliseconds(50))
                t.setEventHandler { [weak self] in self?.closeSecond() }
                t.resume()
                timer = t
            } else {
                timer?.cancel()
                timer = nil
                closeSecond()
            }
        }
    }

    /// The Mac asked for a keyframe.
    func keyframeAsked() { queue.async { [self] in stream.keyframeAsked(at: Self.now) } }

    private static var now: Double { ProcessInfo.processInfo.systemUptime }

    /// A picture, on `queue`.
    private func picture(_ image: CVPixelBuffer, pts: CMTime) {
        let u = uplink?() ?? SessionLink.Uplink(fenced: true, unsent: 0, takenLastSecond: 0)
        let acts = stream.picture(width: CVPixelBufferGetWidth(image), height: CVPixelBufferGetHeight(image),
                                  uplink: CameraStream.Uplink(fenced: u.fenced, unsent: u.unsent, takenLastSecond: u.takenLastSecond), at: Self.now)
        apply(acts, image: (image, pts))
    }

    private func apply(_ actions: [CameraStream.Action], image: (CVPixelBuffer, CMTime)?) {
        for action in actions {
            switch action {
            case .encoder(let e, let bitrate):
                encoder = nil
                serial = e.serial
                wanted = (e, bitrate)
                retryAt = 0
                makeEncoder()
            case .noEncoder:
                encoder = nil
                wanted = nil
            case .encode(let keyframe):
                if encoder == nil, Self.now >= retryAt { makeEncoder() }
                guard let (pixels, pts) = image, let encoder else { stream.encodeFailed(serial: serial); continue }
                let serial = self.serial
                let status = encoder.encode(pixels, pts: pts, keyframe: keyframe) { [weak self] status, output in
                    guard let self else { return }
                    self.queue.async { self.encoded(serial: serial, status: status, output: output) }
                }
                if status != noErr { stream.encodeFailed(serial: serial) }
            case .format(let f):
                if let m = CameraMessage.message(.format(f), now: Date().timeIntervalSince1970) { sendControl?(m.serialized()) }
            case .frame(let f, let keyframe):
                guard let m = CameraMessage.frameMessage(f, captured: captured, keyframe: keyframe) else { continue }
                if sendFrame?(m.serialized()) != true { stream.notSent() }
            case .bitrate(let b):
                encoder?.setBitrate(b)
            }
        }
    }

    /// The encoder CameraStream asked for (`wanted`), its bitrate the steps' now; when VideoToolbox gives none, said once
    /// and tried again a second later, each picture meanwhile counted as one the encoder did not give back.
    private func makeEncoder() {
        guard let (e, bitrate) = wanted else { return }
        retryAt = Self.now + 1
        switch CameraEncoder.make(width: e.width, height: e.height, fps: e.fps, bitrate: stream.step?.current ?? bitrate, software: Self.software) {
        case .success(let made):
            encoder = made
            encoderFailedSaid = false
        case .failure(let why):
            if !encoderFailedSaid {
                encoderFailedSaid = true
                print("camera: no encoder for \(e.width)x\(e.height) at \(e.fps) fps (\(why)); trying again each second")
            }
        }
    }

    /// The capture time of the frame being sent (the device's wall clock, converted from the host clock by an elapsed
    /// time alone: the privacy manifest's reason 35F9.1).
    private var captured = 0.0

    private func encoded(serial: Int, status: OSStatus, output: CameraEncoder.Output?) {
        guard let output else { stream.encodeFailed(serial: serial); return }
        let hostNow = CMClockGetTime(CMClockGetHostTimeClock()).seconds
        captured = Date().timeIntervalSince1970 - max(0, hostNow - output.pts.seconds)
        let fenced = uplink?().fenced ?? true
        apply(stream.encoded(serial: serial, data: output.data, keyframe: output.keyframe, parameterSets: output.parameterSets,
                             fenced: fenced, at: Self.now), image: nil)
    }

    private func closeSecond() {
        let (second, acts) = stream.closeSecond(at: Self.now)
        apply(acts, image: nil)
        onSecond?(second)
    }
}
