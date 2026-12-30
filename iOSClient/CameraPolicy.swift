import Foundation
import StreamProtocol

/// The device's rules for Share Camera (docs/camera-plan.md §6.1, §6.2, with §0's settlement): when the row
/// shows, when the device offers its camera and when it captures, the pause it says and why, the format and
/// bitrate it sends, the heat's steps, its keyframes, the chip, every word, and the send budget that keeps
/// the camera from queuing in front of input (`CameraPacing`). Pure: Foundation and StreamProtocol's types,
/// checked with swiftc (Tests/checks/camera). StreamClient+Camera, CameraCapture and CameraEncoder (the
/// next step) read it; nothing here touches AVFoundation, VideoToolbox or the network.
enum CameraPolicy {
    // MARK: The row

    /// What the device's Settings show for Share Camera with this Mac: nothing (the CLI, a host before the
    /// camera without a version: an older SillHost), "Update Sill on ‹Mac›" (a Sill.app from before the
    /// camera: a list with a `hostVersion` and no `camera`), the switch disabled with the Mac's words (the
    /// list says 0: its Use iPhone and iPad cameras off or Sill Camera not ready), or the switch.
    enum Row: Equatable { case hidden, updateMac, disabled, enabled }

    /// `locked`: the Mac's list says it is locked (LockPolicy leaves `camera` out then): hidden, the header
    /// says why.
    static func row(hostCamera: Int?, hostVersion: String?, locked: Bool) -> Row {
        if locked { return .hidden }
        guard let camera = hostCamera else { return hostVersion == nil ? .hidden : .updateMac }
        return camera >= CameraCodec.generation ? .enabled : .disabled
    }

    /// The other camera: what the key row's Flip changes Camera: Front | Back to.
    static func other(_ position: String) -> String {
        CameraCodec.position(position) == CameraCodec.positionBack ? CameraCodec.positionFront : CameraCodec.positionBack
    }

    // MARK: Upright, and mirrored if asked

    /// Mirror Camera (Noah, 2026-12-23: "add the ability to flip the cameras image off by default as a toggle in settings"):
    /// off unless turned on, either camera's, this device's own, never sent.
    static let mirrorDefaultOn = false

    /// Sets how the capture turns the camera's pictures: level by the angle iOS gives for how the device is held (`horizon`,
    /// AVCaptureDevice.RotationCoordinator; nil: none yet), and mirrored left to right while Mirror Camera is on. The angle is
    /// the same either way: the data output turns the pictures themselves, and `isVideoMirrored` mirrors "the video flowing
    /// through the connection … about its vertical axis" (AVCaptureSession.h), so the turned picture, whose up stays up; a
    /// mirror before the turn would want the angle's opposite. Called as the capture starts, as the device turns and as the
    /// switch moves; only what differs is set, since each change has iOS build its capture's pipeline again.
    static func turn(_ c: CameraConnection, horizon: CGFloat?, mirror: Bool) {
        // iOS chooses the mirroring itself until told not to, and throws at a choice made while it does.
        if c.automaticallyAdjustsVideoMirroring { c.automaticallyAdjustsVideoMirroring = false }
        if c.isVideoMirroringSupported, c.isVideoMirrored != mirror { c.isVideoMirrored = mirror }
        if let horizon, c.videoRotationAngle != horizon, c.isVideoRotationAngleSupported(horizon) { c.videoRotationAngle = horizon }
    }

    /// Whether the key row has Camera (PhoneKeyRow, ShareKeys): while this Mac takes this device's camera, its switch on, Sill
    /// Camera ready and this device paired (`state`, kind 16's word), whatever Share Camera says here.
    static func offersKey(row: Row, state: String?) -> Bool {
        row == .enabled && state != CameraState.off && state != CameraState.notReady && state != CameraState.unpaired
    }

    // MARK: Offering and capturing

    /// The iOS side's pressure (AVCaptureDevice.SystemPressureState.Level), in order.
    enum Pressure: Int, Comparable, CaseIterable {
        case nominal, fair, serious, critical, shutdown
        static func < (a: Pressure, b: Pressure) -> Bool { a.rawValue < b.rawValue }
    }

    /// What iOS says of the camera, besides the person's switch.
    struct Device: Equatable {
        /// Camera access refused (AVAuthorizationStatus .denied or .restricted).
        var denied = false
        /// A camera at the position chosen exists.
        var hasCamera = true
        /// Sill's scene is active with this session's window in front: never in the background or Picture in
        /// Picture, where iOS stops the camera.
        var front = true
        /// The iPad shares its screen with another app (Split View, Slide Over, Stage Manager without an
        /// external display), where iPadOS stops the camera.
        var multitasking = false
        /// Another app or a call has the camera (the session's interruption).
        var busy = false
        /// Sill's own pairing scanner shows.
        var scanner = false
        var pressure: Pressure = .nominal

        /// iOS's word on the capture session, taken in: true when it changed something, and the camera is decided afresh.
        /// `.running` clears the interruptions as their end does: iOS says an end only to a session that still ran, and
        /// Sill may have stopped it meanwhile (the Mac's app let the camera go), so without it the next start had the
        /// camera on, its green dot lit, and every picture held back as "Another app is using the camera".
        @discardableResult
        mutating func heard(_ said: Said) -> Bool {
            let was = self
            switch said {
            case .running, .interruptionEnded: busy = false; multitasking = false
            case .busy: busy = true
            case .multitasking: multitasking = true
            }
            return self != was
        }
    }

    /// What iOS says happened to the capture session (`Device.heard`): it runs, its pictures coming; another app or a call
    /// took the camera; the iPad shares its screen; an interruption ended.
    enum Said: Equatable { case running, busy, multitasking, interruptionEnded }

    /// How long after a camera that would not open, or a capture session that stopped on an error, it is tried again:
    /// never at once, or an error that comes back at each start keeps the device busy for nothing.
    static let retryAfter: Double = 1

    /// The device offers its camera (type 1 without a pause, or with one) while the person's switch is on
    /// (turned on since Sill launched), the Mac's list says `camera` 1 or more, the session is connected, and
    /// iOS has not refused the camera: a refusal is said once as a pause and offers nothing more.
    static func offers(switchOn: Bool, hostCamera: Int?, connected: Bool) -> Bool {
        switchOn && connected && (hostCamera ?? 0) >= CameraCodec.generation
    }

    /// The capture session runs only while all hold: it offers, kind 16's camera says `inUse`, and nothing
    /// pauses it (`pause` is nil).
    static func captures(offering: Bool, state: CameraState?, device: Device) -> Bool {
        offering && state?.wanted == true && pause(state: state, device: device) == nil
    }

    /// Why the camera does not run although the device offers it, in this order: iOS refused it, there is no
    /// camera, it is too warm to run at all, Sill is not in front, the iPad shares its screen, Sill's scanner
    /// shows, another app has the camera; else `waiting` while the Mac wants nothing. Nil while it runs.
    static func pause(state: CameraState?, device d: Device) -> String? {
        if d.denied { return CameraFormat.denied }
        if !d.hasCamera { return CameraFormat.unavailable }
        if d.pressure == .shutdown { return CameraFormat.thermal }
        if !d.front { return CameraFormat.background }
        if d.multitasking { return CameraFormat.multitasking }
        if d.scanner { return CameraFormat.scanner }
        if d.busy { return CameraFormat.busy }
        if state?.wanted != true { return CameraFormat.waiting }
        return nil
    }

    /// Each second the camera captures counts as the person's use (DeviceIdlePolicy): a call keeps a phone
    /// awake.
    static func countsAsUse(capturing: Bool) -> Bool { capturing }

    /// The capture session runs: as `captures`, but through iOS's own interruptions (another app, the iPad's
    /// multitasking) and the system's worst pressure, where iOS stops the camera itself and says when it gives it
    /// back, which a session stopped by Sill would never hear; its pictures go to the Mac only while `captures`.
    static func sessionRuns(offering: Bool, state: CameraState?, device: Device) -> Bool {
        var calm = device
        calm.busy = false
        calm.multitasking = false
        calm.pressure = min(device.pressure, .critical)
        return captures(offering: offering, state: state, device: calm)
    }

    // MARK: The offer on the wire

    /// Kind 16's word refuses this device's camera: the Mac's switch off, Sill Camera not ready, not paired. The
    /// device offers nothing then (`offering` leaves it out), and its row says why.
    static func refuses(_ s: CameraState?) -> Bool {
        guard let s else { return false }
        return [CameraState.off, CameraState.notReady, CameraState.unpaired].contains(s.knownState)
    }

    /// Kind 16 changed from a refusal to a word that takes the camera (the Mac's switch, Sill Camera's readiness,
    /// pairing): the offer is said again, since the Mac lets an offer stand only `CameraHostPolicy.grace` after the
    /// camera comes back.
    static func offersAgain(from old: CameraState?, to new: CameraState?) -> Bool {
        refuses(old) && new != nil && !refuses(new)
    }

    /// What this device last said of its offer on the session's connection.
    struct Offer: Equatable {
        var offered = false
        var pause: String?
        var position: String?
        /// The person just turned Share Camera on: the next offer claims the camera from any other device.
        var claimOwed = false
    }

    /// The type 1 that goes now, if any. While `offering` (`offers` and kind 16 not refusing): the offer, when it is
    /// new on this connection or its pause or camera changed, with `claim` once after the switch went on. Once it no
    /// longer offers: `stop` only when the person turned the switch off and the Mac's list still says it takes the
    /// camera (a Mac whose list stopped saying `camera`, locked or its switch off, is sent no kind 46; it lets the
    /// offer go by itself), else nothing. The offer is never said twice unchanged.
    static func offerStep(_ o: inout Offer, offering: Bool, switchOn: Bool, hostTakes: Bool, pause: String?,
                          position: String) -> CameraFormat? {
        if offering {
            guard !o.offered || o.pause != pause || o.position != position else { return nil }
            let said = CameraFormat(position: position, claim: o.claimOwed ? true : nil, pause: pause)
            o = Offer(offered: true, pause: pause, position: position, claimOwed: false)
            return said
        }
        guard o.offered else { return nil }
        o.offered = false
        o.pause = nil
        o.position = nil
        return !switchOn && hostTakes ? CameraFormat(stop: true) : nil
    }

    // MARK: The format, the heat, the bitrate

    /// What the device sends: the demand's size if its camera has a format at that size and rate (`supports`),
    /// else 1280×720; upright, so a phone held upright sends 720×1280 inside a 1280×720 demand (the Mac
    /// pillarboxes); the demand's rate, at most 30; away from home at most 1280×720; the heat's caps on top.
    static func format(demand: CameraDemand?, upright: Bool, away: Bool, pressure: Pressure,
                       supports: (Int, Int, Int) -> Bool) -> (width: Int, height: Int, fps: Int) {
        var w = demand?.width ?? 1280, h = demand?.height ?? 720
        var fps = min(demand?.fps ?? 30, CameraCodec.rates.upperBound)
        if w < h { swap(&w, &h) }                                  // the camera's own landscape terms
        if !supports(w, h, fps) { (w, h) = (1280, 720) }
        let capped = away || pressure >= .critical
        if capped, w * h > 1280 * 720 { (w, h) = (1280, 720) }
        fps = min(fps, maxRate(pressure))
        return upright ? (h, w, fps) : (w, h, fps)
    }

    /// The rate the heat allows: 20 fps from `.serious`, 15 from `.critical`.
    static func maxRate(_ p: Pressure) -> Int {
        switch p {
        case .nominal, .fair: return 30
        case .serious: return 20
        case .critical, .shutdown: return 15
        }
    }

    /// How long the pressure must have fallen before the format steps back up.
    static let thermalRecovery: Double = 30

    /// The pressure the format follows (`format`, `maxRate`, the pause): iOS's reading at once when it rises; when it
    /// falls, a step at a time, the first `thermalRecovery` after the reading went under what the format follows, each
    /// next as long after the step before, so a device cooling down comes back a step at a time, and a reading that
    /// changes while still under holds nothing back. StreamClient+Camera reads iOS's each reading into it and wakes at
    /// `nextStep`.
    struct Heat: Equatable {
        /// What the format follows.
        private(set) var followed: Pressure = .nominal
        /// iOS's last reading.
        private(set) var reading: Pressure = .nominal
        /// Since when the reading has stayed under `followed`, or since its last step down; nil while it is not under.
        private(set) var underSince: Double?

        init() {}

        /// iOS's reading at `now`; true when what the format follows changed (a rise, taken at once).
        mutating func read(_ p: Pressure, at now: Double) -> Bool {
            reading = p
            guard p < followed else {
                let rose = p != followed
                followed = p
                underSince = nil
                return rose
            }
            if underSince == nil { underSince = now }
            return false
        }

        /// When the next step down is due; nil while none is.
        var nextStep: Double? { underSince.map { $0 + CameraPolicy.thermalRecovery } }

        /// At `now`: one step down when it is due; true when it stepped.
        mutating func step(at now: Double) -> Bool {
            guard let due = nextStep, now >= due, let lower = Pressure(rawValue: followed.rawValue - 1) else { return false }
            followed = lower
            underSince = reading < followed ? now : nil
            return true
        }
    }

    /// The encoder's target: 2.5 Mbit/s for 1280×720 at 30 fps at home, 1.2 away; 4 for 1920×1080 at home;
    /// by area and rate between, at least 300 kbit/s; never over the demand's ceiling.
    static func bitrate(width: Int, height: Int, fps: Int, away: Bool, ceiling: Int?) -> Int {
        let pixels = Double(width * height) * Double(max(1, fps)) / 30
        let small = Double(1280 * 720), large = Double(1920 * 1080)
        var rate = pixels <= small ? 2_500_000 * pixels / small : 2_500_000 + 1_500_000 * min(1, (pixels - small) / (large - small))
        if away { rate = min(rate, 1_200_000) }
        if let ceiling, ceiling > 0 { rate = min(rate, Double(ceiling)) }
        return max(300_000, Int(rate.rounded()))
    }

    /// The bitrate as the link allows: a third down after each second with a pacing drop, a tenth back up
    /// every 5 s without one, never above the target nor under a fifth of it (300 kbit/s at least).
    struct BitrateStep: Equatable {
        private(set) var target: Int
        private(set) var current: Int
        private var quietSince: Double

        init(target: Int, at now: Double) { self.target = target; current = target; quietSince = now }

        static let upEvery: Double = 5

        /// A new target (a new demand or format): taken at once, the steps start again.
        mutating func retarget(_ t: Int, at now: Double) { target = t; current = t; quietSince = now }

        /// One second closed: whether a frame was dropped in it.
        mutating func second(dropped: Bool, at now: Double) {
            let floor = max(300_000, target / 5)
            if dropped {
                current = max(floor, current * 2 / 3)
                quietSince = now
            } else if now - quietSince >= Self.upEvery {
                current = min(target, current + max(1, target / 10))
                quietSince = now
            }
        }
    }

    // MARK: Keyframes

    /// The encoder's next frame is a keyframe: at a new epoch, at a demand's `keyframe` (at most one a second),
    /// after a pacing drop; never otherwise (an infinite GOP, as the Mac's stream).
    static func keyframe(newEpoch: Bool, demanded: Bool, lastDemandedAt: Double?, droppedSince: Bool, at now: Double) -> Bool {
        if newEpoch || droppedSince { return true }
        guard demanded else { return false }
        return now - (lastDemandedAt ?? -.infinity) >= 1
    }

    // MARK: What the Mac's client line hears

    /// The stream's last second goes into ClientStats only while the camera runs for the Mac, and its pause only while the
    /// Mac wants it and it pauses. Until 2026-12-22 the second went on for good once the camera had run, so the Mac's log read
    /// "camera 4 fps" for minutes after Share Camera was off (the last, cut-off second of a camera that had run at 30).
    static func reports(offering: Bool, state: CameraState?, capturing: Bool, pause: String?) -> (second: Bool, pause: String?) {
        (capturing, offering && state?.wanted == true ? pause : nil)
    }

    // MARK: The words

    enum Copy {
        static let row = String(localized: "Share Camera")
        static let beta = String(localized: "Beta")
        static let position = String(localized: "Camera")
        static let front = String(localized: "Front")
        static let back = String(localized: "Back")
        static let openSettings = String(localized: "Open Settings")
        static let mirror = String(localized: "Mirror Camera")

        /// The footnote for Mirror Camera, under the camera's own while the row shows.
        static func mirrorFootnote(mac: String) -> String {
            String(localized: "Mirror Camera flips the camera’s picture left to right, for an app on \(mac) that shows it backwards. In a call, the others see it flipped too.")
        }

        /// The state VoiceOver reads after "Share Camera" on the key row's Camera; `capturing`: the camera runs for ‹Mac› now.
        static func keySpoken(on: Bool, capturing: Bool, app: String?, mac: String) -> String {
            on ? (capturing ? String(localized: "On. \(app ?? String(localized: "An app")) on \(mac) is using this camera.") : String(localized: "On")) : String(localized: "Off")
        }

        /// VoiceOver's name for the key row's Flip, `position` the camera chosen now: the one a tap changes to.
        static func flip(position: String) -> String {
            CameraPolicy.other(position) == CameraCodec.positionBack ? String(localized: "Switch to Back Camera") : String(localized: "Switch to Front Camera")
        }

        /// The footnote under the row: the Mac's word (kind 16's camera), the pause, or what the switch does.
        static func footnote(row: Row, switchOn: Bool, state: CameraState?, pause: String?, mac: String, device: String) -> String {
            switch row {
            case .hidden: return ""
            case .updateMac: return String(localized: "Update Sill on \(mac) to share this \(device)’s camera with it.")
            case .disabled, .enabled: break
            }
            // The Mac's words by its literal state: a state this build does not know never captures (`wanted`), and
            // its words are the switch's own below. Not ready first: the list says 0 for it too, which disables the row,
            // and kind 16 says which of the two it is.
            if state?.state == CameraState.notReady {
                return String(localized: "Sill Camera isn’t ready on \(mac). In Sill’s Settings there, Streaming shows what it needs.")
            }
            if row == .disabled || state?.state == CameraState.off {
                return String(localized: "Turn on Use iPhone and iPad cameras in Sill’s Settings on \(mac) to share this \(device)’s camera with it.")
            }
            if state?.state == CameraState.unpaired { return String(localized: "Pair this \(device) with \(mac) to share its camera.") }
            guard switchOn else {
                return String(localized: "Lets apps on \(mac), such as FaceTime or Zoom, use this \(device)’s camera as “Sill Camera”. The camera turns on only while one of them uses it, and a green dot shows when it’s on. Share Camera turns off when Sill closes or connects to another Mac.")
            }
            switch pause {
            case CameraFormat.denied?: return String(localized: "Sill isn’t allowed to use the camera. Open the Settings app and turn on Camera for Sill.")
            case CameraFormat.unavailable?: return String(localized: "This \(device) has no camera Sill can use.")
            case CameraFormat.thermal?: return String(localized: "The camera is paused while this \(device) cools down.")
            case CameraFormat.multitasking?: return String(localized: "The camera pauses while another app shares the screen with Sill.")
            case CameraFormat.busy?: return String(localized: "Another app is using the camera. Sill’s comes back when it’s done.")
            default: break
            }
            switch state?.state {
            case CameraState.another?:
                let holder = state?.holder.flatMap { $0.isEmpty ? nil : $0 } ?? String(localized: "Another device")
                return String(localized: "\(holder) is \(mac)’s camera now. Turn Share Camera off and on to use this \(device) instead.")
            case CameraState.inUse?:
                return state?.app.map { String(localized: "\($0) on \(mac) is using this \(device)’s camera.") } ?? String(localized: "An app on \(mac) is using this \(device)’s camera.")
            default:
                return String(localized: "Apps on \(mac) can choose “Sill Camera”. The camera turns on only while one of them uses it.")
            }
        }

        /// The settings button beside a refusal's footnote.
        static func showsOpenSettings(pause: String?) -> Bool { pause == CameraFormat.denied }
    }
}

/// What `CameraPolicy.turn` sets of the camera's connection: AVCaptureConnection's own names (CameraCapture), so the check
/// can stand in one that turns and mirrors as Apple's says it does.
protocol CameraConnection: AnyObject {
    var automaticallyAdjustsVideoMirroring: Bool { get set }
    var isVideoMirroringSupported: Bool { get }
    var isVideoMirrored: Bool { get set }
    var videoRotationAngle: CGFloat { get set }
    func isVideoRotationAngleSupported(_ videoRotationAngle: CGFloat) -> Bool
}

/// The device's send budget for the camera (docs/camera-plan.md §6.2): its frames share the session's TCP
/// connection with input, so they never queue in front of it. A captured picture goes to the encoder only
/// while no hand-over fence or hold stands (SessionLink) and the bytes the connection has not taken yet (sent,
/// `.contentProcessed` not yet called; the camera's and everyone's) are within the budget: the larger of 16 KB
/// and 40 ms of what the connection took over the last second. Otherwise the picture is skipped before it is
/// encoded (latency beats quality: drop before queuing), so the encoder never makes a frame that a later one
/// needs and is then lost, and no keyframe is forced. So input waits behind at most the budget and the one
/// frame then crossing. An encoded frame is dropped only when a fence went up between its encoding and its
/// sending (a move): the move's new epoch then starts with a keyframe.
///
/// (The plan's first draft dropped encoded frames and forced a keyframe after each drop. Its model, in
/// Tests/checks/camera, showed a 2.5 Mbit/s camera on a 5 Mbit/s link dropping every frame after each keyframe:
/// a keyframe is five frames' bytes, over the budget for its own drain, each drop forced another keyframe, and
/// the stream fell to its lowest bitrate. Skipping before the encoder has no such cycle.)
struct CameraPacing: Equatable {
    static let minimumBudget = 16_384
    static let budgetSeconds = 0.040

    /// The budget for what the connection took in the last second.
    static func budget(takenLastSecond: Int) -> Int {
        max(minimumBudget, Int(Double(takenLastSecond) * budgetSeconds))
    }

    /// Pictures skipped before the encoder, and encoded frames dropped at a fence (ClientStats' `cameraDropped`
    /// is their sum).
    private(set) var skipped = 0
    private(set) var dropped = 0
    /// A frame was dropped and no keyframe has gone since: only a keyframe may go now.
    private(set) var needsKeyframe = false

    /// Whether a captured picture goes to the encoder. `fenced`: a hand-over's fence or hold stands;
    /// `unsent`: bytes handed to the connection and not taken yet; `takenLastSecond`: what it took in the last
    /// second.
    mutating func encodes(fenced: Bool, unsent: Int, takenLastSecond: Int) -> Bool {
        if fenced || unsent > Self.budget(takenLastSecond: takenLastSecond) { skipped += 1; return false }
        return true
    }

    /// Whether an encoded frame goes now: always, but while a fence or hold stands (a move began since it was
    /// encoded), and never a frame that needs a dropped one before a keyframe.
    mutating func sends(keyframe: Bool, fenced: Bool) -> Bool {
        if fenced || (needsKeyframe && !keyframe) { dropped += 1; needsKeyframe = true; return false }
        if keyframe { needsKeyframe = false }
        return true
    }
}
