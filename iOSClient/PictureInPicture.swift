import AVFoundation
import AVKit
import StreamProtocol
import UIKit

// MARK: - Video-call container hosting the live view hierarchy in Picture in Picture

/// Hosts `HEVCDisplayView` (including its `cursorLayer` Mac pointer sprite), the active `StreamZoom`
/// region-of-interest crop, and a clean lock-shade message inside AVKit's Picture in Picture window
/// without media-player transport chrome (`-10s`, `Stop`, `+10s`, or `LIVE` scrubber bar).
final class StreamPiPVideoCallController: AVPictureInPictureVideoCallViewController {
    let cropClipView = UIView()
    private let shadeView = UIView()
    private let shadeLabel = UILabel()
    private(set) var currentCrop = PictureInPicturePolicy.ViewportCrop.fallback
    weak var hostedDisplayView: HEVCDisplayView?
    var onAppearInPiP: (() -> Void)?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        view.isUserInteractionEnabled = false

        cropClipView.backgroundColor = .black
        cropClipView.clipsToBounds = true
        cropClipView.isUserInteractionEnabled = false
        view.addSubview(cropClipView)

        shadeView.backgroundColor = UIColor(white: 0.08, alpha: 0.92)
        shadeView.isHidden = true
        shadeView.isUserInteractionEnabled = false
        shadeLabel.textColor = UIColor(white: 0.92, alpha: 1)
        shadeLabel.font = .systemFont(ofSize: 14, weight: .medium)
        shadeLabel.textAlignment = .center
        shadeLabel.numberOfLines = 2
        shadeView.addSubview(shadeLabel)
        view.addSubview(shadeView)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        onAppearInPiP?()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        applyPlacement()
    }

    func update(crop: PictureInPicturePolicy.ViewportCrop, shadeText: String?) {
        currentCrop = crop
        let nextPreferred = CGSize(width: crop.preferredWidth, height: crop.preferredHeight)
        if abs(preferredContentSize.width - nextPreferred.width) > 0.5
            || abs(preferredContentSize.height - nextPreferred.height) > 0.5 {
            preferredContentSize = nextPreferred
        }
        if let shadeText, !shadeText.isEmpty {
            shadeLabel.text = shadeText
            shadeView.isHidden = false
        } else {
            shadeLabel.text = nil
            shadeView.isHidden = true
        }
        applyPlacement()
    }

    func applyPlacement() {
        let b = view.bounds
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        shadeView.frame = b
        shadeLabel.frame = b.insetBy(dx: 16, dy: 12)

        guard let placement = PictureInPicturePolicy.ViewportPlacement.place(
            crop: currentCrop,
            containerWidth: Double(b.width),
            containerHeight: Double(b.height)
        ) else { return }

        cropClipView.frame = CGRect(x: placement.clipX, y: placement.clipY,
                                    width: placement.clipWidth, height: placement.clipHeight)
        if let displayView = hostedDisplayView, displayView.superview === cropClipView {
            displayView.pipVisibleWidth = placement.clipWidth
            displayView.transform = .identity
            displayView.frame = CGRect(x: placement.displayX, y: placement.displayY,
                                       width: placement.displayWidth, height: placement.displayHeight)
        }
    }
}

// MARK: - One window's Picture in Picture

/// Picture in Picture for one window's session (issue #291, docs/picture-in-picture-plan.md): AVKit's
/// controller backed by `AVPictureInPictureVideoCallViewController` (`StreamPiPVideoCallController`)
/// anchored to `StreamClient.pipSourceView`. Sill never starts Picture in Picture itself in a Release
/// build; it only sets `canStartPictureInPictureAutomaticallyFromInline` as `PictureInPictureHub` decides.
/// Main thread.
final class PictureInPicture: NSObject {
    private weak var client: StreamClient?
    /// AVKit's controller, made once this window's picture is offered and its inline anchor view is mounted.
    private var controller: AVPictureInPictureController?
    private var videoCallController: StreamPiPVideoCallController?
    /// True while `client.displayView` is reparented inside `videoCallController.cropClipView`.
    private(set) var hostsDisplayView = false
    /// Snapshot of `StreamZoom` captured when PiP starts so background snapshot layout passes cannot warp the crop.
    private var frozenZoom: StreamZoom?
    /// The window's Picture in Picture over time (PictureInPicturePolicy.Lifecycle).
    private(set) var lifecycle = PictureInPicturePolicy.Lifecycle()
    var state: PictureInPicturePolicy.State { lifecycle.state }
    /// Offered now (PictureInPictureHub): iOS may take the picture into Picture in Picture as Sill leaves.
    private(set) var offered = false
    /// Asked to hold the app's audio session active (`holdSession`); `sessionHold` says whether it does.
    private var holdsSession = false
    /// The next look at a pause's end (Lifecycle.Effects.lookAt).
    private var look: DispatchWorkItem?
    private var observers: [NSObjectProtocol] = []
    #if DEBUG
    private var possibleObservation: NSKeyValueObservation?
    #endif

    init(client: StreamClient) {
        self.client = client
        super.init()
        let center = NotificationCenter.default
        // The device locked: iOS says protected data is about to go (with a passcode, about ten seconds after
        // the lock). Nobody is watching: Picture in Picture stops, and Sill is in the background as before.
        observers.append(center.addObserver(forName: UIApplication.protectedDataWillBecomeUnavailableNotification, object: nil,
                                            queue: .main) { [weak self] _ in
            self?.end(.deviceLocked, why: "the device locked")
        })
        // This window's scene in front again (the window's return button, or Sill opened any other way): the
        // picture belongs in Sill again. Read `inlineWindowScene` (never `displayView.window`, which points at
        // AVKit's remote PiP scene while `displayView` is hosted in `videoCallController`).
        observers.append(center.addObserver(forName: UIScene.didActivateNotification, object: nil, queue: .main) { [weak self] note in
            guard let self, let scene = note.object as? UIScene, scene === self.client?.inlineWindowScene else { return }
            self.end(.backInFront, why: "its window is in front again")
        })
    }

    deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
        look?.cancel()
        let hold = sessionHold
        Self.sessionQueue.async { hold.set(false) }
    }

    // MARK: Support

    /// iOS has Picture in Picture on this device: what decides whether a controller is made.
    static let systemSupports = AVPictureInPictureController.isPictureInPictureSupported()

    /// iOS has Picture in Picture on this device: the Settings panel's switch shows, and a session can
    /// qualify. DEBUG `-SillPiPSupported 1|0` says otherwise for one run (the harness's photos of the switch,
    /// on a simulator that may say no); AVKit's own answer still decides whether a controller is made.
    static var supported: Bool {
        #if DEBUG
        if let raw = UserDefaults.standard.string(forKey: "SillPiPSupported") { return raw == "1" }
        #endif
        return systemSupports
    }

    // MARK: Offered

    /// Called by `PiPSourceAnchorView` when the unscaled stream-pane anchor mounts in a `UIWindow`
    /// or receives non-zero bounds while inline. Ignored during active PiP so iOS background snapshot
    /// layout passes never mutate the active PiP window's aspect ratio or crop.
    func sourceAnchorChanged() {
        guard !hostsDisplayView, !state.active else { return }
        if offered, controller == nil {
            makeController()
            controller?.canStartPictureInPictureAutomaticallyFromInline = offered
        }
        if windowInFront {
            syncPresentation()
        }
    }

    /// Offered or not: PictureInPictureHub's decision (PictureInPicturePolicy.offered). Main thread.
    func setOffered(_ on: Bool) {
        // First, whatever the offer: the switch turned off lets the controller go even in a window that was
        // offered nothing (another window chosen, a locked Mac's cover).
        forgetIfUnused()
        guard on != offered else { return }
        offered = on
        client?.pictureInPictureOffered = on      // Picture Smoothing feeds the system's layer too while offered
        holdSession(on || state.active)
        if on, controller == nil { makeController() }
        controller?.canStartPictureInPictureAutomaticallyFromInline = on
        syncPresentation()
        #if DEBUG
        print("pip: " + (on ? "offered: iOS may take this window's picture into Picture in Picture as Sill leaves"
                            : "not offered") + (controller.map { " (possible \($0.isPictureInPicturePossible))" } ?? ""))
        if on { scheduleDebugStart() }
        #endif
        forgetIfUnused()
    }

    /// AVKit's video-call controller anchored to `client.pipSourceView`: omits media-player skip/scrubber
    /// chrome while rendering `HEVCDisplayView`, its `cursorLayer`, and `StreamZoom` crops directly.
    private func makeController() {
        guard Self.systemSupports, let client else { return }
        let anchor = client.pipSourceView
        guard anchor.window != nil, anchor.bounds.width > 0, anchor.bounds.height > 0 else {
            #if DEBUG
            print("pip: waiting for inline source anchor before making controller")
            #endif
            return
        }
        AudioOutput.preparePictureInPictureCategory()
        let callVC = StreamPiPVideoCallController()
        callVC.onAppearInPiP = { [weak self] in self?.moveDisplayToPiP() }
        let crop = computeCrop(for: client)
        callVC.preferredContentSize = CGSize(width: crop.preferredWidth, height: crop.preferredHeight)
        _ = callVC.view
        callVC.update(crop: crop, shadeText: shadeWords(for: client))

        let source = AVPictureInPictureController.ContentSource(
            activeVideoCallSourceView: anchor,
            contentViewController: callVC
        )
        let made = AVPictureInPictureController(contentSource: source)
        made.delegate = self
        Self.applyMinimalWindowChrome(to: made)
        made.canStartPictureInPictureAutomaticallyFromInline = offered
        #if DEBUG
        possibleObservation = made.observe(\.isPictureInPicturePossible, options: [.initial, .new]) { c, _ in
            let possible = c.isPictureInPicturePossible
            DispatchQueue.main.async { print("pip: possible \(possible) (video-call container)") }
        }
        print("pip: video-call controller made on inline anchor (\(Int(anchor.bounds.width))×\(Int(anchor.bounds.height)) pt)")
        #endif
        videoCallController = callVC
        controller = made
    }

    /// Switches AVKit's Pegasus chrome from `VideoCall` (`controlsStyle = 2`, which hides `[✕]` / `[❐]`
    /// and makes single-tap jump straight back to the app) to `controlsStyle = 1` (`SecurityCamera` HUD:
    /// shows `[✕]` close and `[吕 | ❐]` split/restore on single-tap `toggleVisibility`, with zero
    /// `-10s/+10s`, zero center play/stop button, zero `LIVE` badge, and zero bottom scrubber bar).
    fileprivate static func applyMinimalWindowChrome(to controller: AVPictureInPictureController) {
        let setter = Selector(("setControlsStyle:"))
        guard controller.responds(to: setter) else { return }
        controller.setValue(1, forKey: "controlsStyle")
    }

    /// Updates the PiP container's preferred aspect ratio, `StreamZoom` crop placement, and lock-shade
    /// message from the client's live state. Safe to call both before and during Picture in Picture.
    func syncPresentation() {
        guard let client, let callVC = videoCallController else { return }
        // During async PiP stop after session end (`videoSize == .zero`), preserve the last active crop
        // so a portrait Virtual Desktop window never snaps to 16:10 mid-close animation.
        let crop: PictureInPicturePolicy.ViewportCrop
        if state.active, client.videoSize.width <= 0 || client.videoSize.height <= 0 {
            crop = callVC.currentCrop
        } else {
            crop = computeCrop(for: client)
        }
        callVC.update(crop: crop, shadeText: shadeWords(for: client))
    }

    /// Resets any frozen zoom crop when the streamed Mac source changes (`StreamClient.active`), so a
    /// newly selected window or Desktop starts uncropped in PiP as well as inline.
    func activeSourceChanged() {
        if frozenZoom != nil {
            frozenZoom = StreamZoom()
        }
        syncPresentation()
    }

    private func computeCrop(for client: StreamClient) -> PictureInPicturePolicy.ViewportCrop {
        let z = frozenZoom ?? client.currentStreamZoom
        let pane = z.pane.width > 0 && z.pane.height > 0 ? z.pane : client.pipSourceView.bounds.size
        return PictureInPicturePolicy.ViewportCrop.compute(
            videoWidth: Double(client.videoSize.width),
            videoHeight: Double(client.videoSize.height),
            scale: Double(z.scale),
            offsetX: Double(z.offset.width),
            offsetY: Double(z.offset.height),
            paneWidth: Double(pane.width),
            paneHeight: Double(pane.height)
        )
    }

    private func shadeWords(for client: StreamClient) -> String? {
        guard let shade = client.lockShade else { return nil }
        return LockedMac.title(mac: client.macName, shade: shade)
    }

    /// Moves `client.displayView` into `videoCallController.cropClipView` for active PiP presentation.
    fileprivate func moveDisplayToPiP() {
        guard let client, let callVC = videoCallController else { return }
        if frozenZoom == nil {
            frozenZoom = client.currentStreamZoom
        }
        hostsDisplayView = true
        let view = client.displayView
        _ = callVC.view
        callVC.hostedDisplayView = view
        if view.superview !== callVC.cropClipView {
            view.removeFromSuperview()
            callVC.cropClipView.addSubview(view)
        }
        view.hostsInPictureInPicture = true
        view.setZoom(StreamZoom())
        syncPresentation()
    }

    /// Returns `client.displayView` to `client.inlineContainerView` once PiP has finished stopping.
    fileprivate func reclaimDisplayInline() {
        frozenZoom = nil
        guard hostsDisplayView else { return }
        hostsDisplayView = false
        videoCallController?.hostedDisplayView = nil
        guard let client else { return }
        client.displayView.pipVisibleWidth = nil
        client.displayView.hostsInPictureInPicture = false
        client.inlineContainerView.installIfInline(client.displayView, zoom: client.currentStreamZoom, pipHosting: false)
    }

    /// Nothing showing and nothing offered: AVKit's video-call controller goes (the next offer makes one
    /// again), releasing its `activeVideoCallSourceView` contentSource so a deselected full-screen iPad
    /// window or locked Mac cannot start Picture in Picture on its own.
    private func forgetIfUnused() {
        guard controller != nil, !offered, !state.active else { return }
        reclaimDisplayInline()
        #if DEBUG
        possibleObservation = nil
        print("pip: controller let go (not offered)")
        #endif
        videoCallController = nil
        controller = nil
    }

    // MARK: Endings

    /// One of Sill's endings (PictureInPicturePolicy.Ending): stops Picture in Picture when the rule says.
    /// Main thread.
    func end(_ ending: PictureInPicturePolicy.Ending, why: String) {
        event(why) { $0.ending(ending) }
    }

    /// Runs one event through the lifecycle, tells the client when the state changed, and carries out what
    /// the rule asks.
    private func event(_ why: String, _ change: (inout PictureInPicturePolicy.Lifecycle) -> PictureInPicturePolicy.Lifecycle.Effects) {
        let old = lifecycle.state
        let effects = change(&lifecycle)
        if lifecycle.state != old { stateChanged(from: old, why: why) }
        if !PictureInPicturePolicy.frozen(lifecycle.state) { look?.cancel(); look = nil }
        if let at = effects.lookAt { lookAgain(at: at) }
        if effects.stop {
            #if DEBUG
            print("pip: stopping: \(why)")
            #endif
            controller?.stopPictureInPicture()
        }
    }

    private func stateChanged(from old: PictureInPicturePolicy.State, why: String) {
        let now = lifecycle.state
        #if DEBUG
        print("pip: \(now.active ? (now.paused ? "paused" : "playing") : "off") (\(why))")
        if !now.active { startedInFront = false }
        #endif
        holdSession(offered || now.active)
        client?.pictureInPictureChanged(from: old, to: now)
        forgetIfUnused()
    }

    /// A pause's end, looked at when it is due (PictureInPicturePolicy.pauseEnds).
    private func lookAgain(at: Double) {
        look?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.event("paused for \(Int(PictureInPicturePolicy.pausedLimit / 60)) minutes") {
                $0.tick(now: ProcessInfo.processInfo.systemUptime)
            }
        }
        look = work
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0, at - ProcessInfo.processInfo.systemUptime), execute: work)
    }

    // MARK: The audio session

    /// Holds the app's audio session active (`.playback`, mixing) while this window's picture is offered or
    /// shows, so iOS finds a playback session when it decides; a device only, unless DEBUG `-SillPiPSession
    /// active` (the simulator's sound never opens an output: AudioOutput). DEBUG `-SillPiPSession inactive`
    /// never holds it, for the comparison (the plan's P3). The session's calls can block for a while, so they
    /// run on a queue of their own, in the order asked (`SessionHold`), never on the main thread.
    private func holdSession(_ want: Bool) {
        let want = want && Self.holdsAudioSession
        // Not only on a change: a take that failed (a call had the session) is tried again at the next look,
        // which `SessionHold` makes nothing of while it holds already.
        guard want || holdsSession else { return }
        holdsSession = want
        let hold = sessionHold
        Self.sessionQueue.async { hold.set(want) }
    }

    /// The audio session's calls for Picture in Picture, in order, off the main thread.
    private static let sessionQueue = DispatchQueue(label: "sill.pip.session", qos: .userInitiated)
    private let sessionHold = SessionHold()

    /// Whether this window's hold is taken, on `sessionQueue`: a take that failed (another app's call)
    /// holds nothing, so the give that follows gives nothing back.
    private final class SessionHold {
        private var held = false
        func set(_ want: Bool) {
            let was = held
            if want, !held {
                held = AudioOutput.holdSessionForPictureInPicture(true)
            } else if !want, held {
                held = AudioOutput.holdSessionForPictureInPicture(false)
            }
            #if DEBUG
            if held != was { print("pip: audio session \(held ? "held active (playback, mixing with other audio)" : "let go")") }
            #endif
        }
    }

    private static var holdsAudioSession: Bool {
        #if DEBUG
        switch UserDefaults.standard.string(forKey: "SillPiPSession") {
        case "active"?: return true
        case "inactive"?: return false
        default: break
        }
        #endif
        #if targetEnvironment(simulator)
        return false
        #else
        return true
        #endif
    }

    // MARK: DEBUG stand-ins for what a test cannot do

    #if DEBUG
    private var debugStartScheduled = false
    private var debugAfterStartScheduled = false
    /// The stand-in started it with Sill in front: no stop for that (`pictureInPictureControllerDidStart`).
    private var startedInFront = false

    /// `-SillPiPStartAt <s>`: s seconds after this window's picture is first offered, Picture in Picture
    /// starts as iOS's automatic start would as Sill leaves (startPictureInPicture, with Sill in front: a
    /// stand-in for leaving, which a test cannot do). Once a launch; never in a Release build.
    private func scheduleDebugStart() {
        guard !debugStartScheduled else { return }
        let at = UserDefaults.standard.double(forKey: "SillPiPStartAt")
        guard at > 0 else { return }
        debugStartScheduled = true
        print("pip: -SillPiPStartAt: Picture in Picture starts in \(at) s")
        DispatchQueue.main.asyncAfter(deadline: .now() + at) { [weak self] in
            guard let self, let controller = self.controller else { print("pip: -SillPiPStartAt: no controller"); return }
            print("pip: -SillPiPStartAt: starting (possible \(controller.isPictureInPicturePossible))")
            self.startedInFront = self.windowInFront
            controller.startPictureInPicture()
        }
    }

    /// `-SillPiPPauseAt <s>[,<s>…]`: at each of these seconds after Picture in Picture first started, its
    /// window's pause or play button as the person would press it (the playback delegate's setPlaying, the
    /// other way from what it is). `-SillPiPLockAt <s>`: s seconds after it first started, the device's lock
    /// as iOS says it. Once a launch.
    private func scheduleDebugAfterStart() {
        guard !debugAfterStartScheduled else { return }
        debugAfterStartScheduled = true
        let defaults = UserDefaults.standard
        let pauses = (defaults.string(forKey: "SillPiPPauseAt") ?? "")
            .split(whereSeparator: { $0 == "," || $0 == " " }).compactMap { Double($0) }.filter { $0 > 0 }
        for t in pauses {
            DispatchQueue.main.asyncAfter(deadline: .now() + t) { [weak self] in
                guard let self else { return }
                let playing = self.state.paused
                print("pip: -SillPiPPauseAt: the window's \(playing ? "play" : "pause") button at \(t) s")
                let now = ProcessInfo.processInfo.systemUptime
                self.event(playing ? "the window's play button" : "the window's pause button") { $0.setPlaying(playing, now: now) }
            }
        }
        let lockAt = defaults.double(forKey: "SillPiPLockAt")
        if lockAt > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + lockAt) { [weak self] in
                print("pip: -SillPiPLockAt: the device locks at \(lockAt) s")
                self?.end(.deviceLocked, why: "the device locked (-SillPiPLockAt)")
            }
        }
    }
    #endif
}

// MARK: - AVKit's delegates

extension PictureInPicture: AVPictureInPictureControllerDelegate {
    func pictureInPictureControllerWillStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        Self.applyMinimalWindowChrome(to: pictureInPictureController)
        moveDisplayToPiP()
        event("iOS starts Picture in Picture") { $0.willStart() }
    }

    func pictureInPictureControllerDidStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        moveDisplayToPiP()
        #if DEBUG
        print("pip: started")
        scheduleDebugAfterStart()
        #endif
        // Home, then straight back: the window's activation can come before iOS starts Picture in Picture, and
        // then nothing would stop it over Sill in front. Looked at a moment later, once the scene's state has
        // settled (a scene in the middle of leaving can still read active).
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.settle) { [weak self] in
            guard let self, self.state.active, self.windowInFront else { return }
            #if DEBUG
            if self.startedInFront { return }      // -SillPiPStartAt starts it with Sill in front, on purpose
            #endif
            self.end(.backInFront, why: "its window was in front as it started")
        }
    }

    /// How long after Picture in Picture starts its window is looked at (`pictureInPictureControllerDidStart`).
    private static let settle = 0.5

    /// This window's Sill scene is foreground active (read from the permanent inline anchor, never `displayView`).
    private var windowInFront: Bool {
        client?.inlineWindowScene?.activationState == .foregroundActive
    }

    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                    failedToStartPictureInPictureWithError error: Error) {
        #if DEBUG
        print("pip: failed to start: \((error as NSError).domain) \((error as NSError).code) \(error.localizedDescription)")
        #endif
        reclaimDisplayInline()
        event("it failed to start") { $0.ended() }
    }

    func pictureInPictureControllerWillStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        #if DEBUG
        print("pip: stopping (AVKit)")
        #endif
    }

    func pictureInPictureControllerDidStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        reclaimDisplayInline()
        event("it stopped") { $0.ended() }
    }

    /// The window's return button: keep `displayView` inside the morphing PiP window during AVKit's return
    /// animation so the morph never flashes black; `didStop` reclaims it onto `inlineContainerView` as it lands.
    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                    restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping (Bool) -> Void) {
        #if DEBUG
        print("pip: the window's return button: Sill's interface restored")
        #endif
        completionHandler(true)
    }
}

// MARK: - Which window offers it

/// Which of Sill's windows offers Picture in Picture (PictureInPicturePolicy.chosen: the one used last among
/// those in front, and while none is in front the last choice), and so each window's offer: one per process,
/// as DeviceIdleTimer is. Each window's WindowSessionObserver says which session it shows and in which
/// UIWindow, both weak, so a window that closed leaves nothing; every look lists them afresh. It looks when a
/// scene comes, goes or changes its activation, when a session connects, ends, changes its source, gets its
/// picture or a cover over it, when the switch changes, and when the person uses a window that is not the
/// chosen one. Main thread.
final class PictureInPictureHub {
    static let shared = PictureInPictureHub()

    private struct Entry {
        weak var client: StreamClient?
        weak var window: UIWindow?
        let id: Int
        /// When its window's scene last came to the front (systemUptime); nil while it is not there.
        var frontSince: Double?
    }
    private var entries: [Entry] = []
    private var nextID = 1
    /// The window whose session offers Picture in Picture (its entry's id), kept while Sill is away.
    private var chosen: Int?
    private var observers: [NSObjectProtocol] = []

    private init() {
        for name in [UIScene.willConnectNotification, UIScene.didDisconnectNotification, UIScene.didActivateNotification,
                     UIScene.willDeactivateNotification, UIScene.didEnterBackgroundNotification,
                     UIScene.willEnterForegroundNotification] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                // A scene's activation state reads its new value once its notification has gone out.
                DispatchQueue.main.async { self?.update() }
            })
        }
    }

    /// A session's screen moved into `window` (nil: out of every window, and so offered nowhere).
    func session(_ client: StreamClient, window: UIWindow?) {
        let kept = entries.first { $0.client === client }
        entries.removeAll { $0.client == nil || $0.client === client }
        if let window {
            let id: Int
            if let kept { id = kept.id } else { id = nextID; nextID += 1 }
            entries.append(Entry(client: client, window: window, id: id, frontSince: kept?.window === window ? kept?.frontSince : nil))
        } else {
            client.pictureInPicture.setOffered(false)
        }
        update()
    }

    /// The person used `client`'s window (input to the Mac, one of the stream screen's controls): with
    /// several windows the choice may move to it. Cheap when it is the chosen one already, or the only one.
    func used(_ client: StreamClient) {
        guard entries.count > 1, let entry = entries.first(where: { $0.client === client }), entry.id != chosen else { return }
        update()
    }

    /// Lists the windows afresh, chooses, and tells each session whether it is offered.
    func update() {
        let now = ProcessInfo.processInfo.systemUptime
        entries.removeAll { $0.client == nil || $0.window == nil }
        var windows: [PictureInPicturePolicy.Window] = []
        var sessions: [Int: PictureInPicturePolicy.Session] = [:]
        for i in entries.indices {
            guard let client = entries[i].client, let window = entries[i].window else { continue }
            let front = window.windowScene?.activationState == .foregroundActive
            if !front { entries[i].frontSince = nil } else if entries[i].frontSince == nil { entries[i].frontSince = now }
            let session = client.pictureInPictureSession
            sessions[entries[i].id] = session
            let used = DeviceIdlePolicy.lastUse(.init(input: client.lastPersonInputAt, control: client.lastActionAt,
                                                      session: client.personSessionAt, front: entries[i].frontSince))
            windows.append(PictureInPicturePolicy.Window(id: entries[i].id, foregroundActive: front,
                                                         qualifies: PictureInPicturePolicy.qualifies(session), lastUsedAt: used))
        }
        #if DEBUG
        let was = chosen
        #endif
        chosen = PictureInPicturePolicy.chosen(windows, previous: chosen)
        #if DEBUG
        if chosen != was, entries.count > 1 {
            print("pip: window \(chosen.map(String.init) ?? "none") of \(entries.count) offers Picture in Picture")
        }
        #endif
        for entry in entries {
            guard let client = entry.client, let session = sessions[entry.id] else { continue }
            let offered = PictureInPicturePolicy.offered(session, chosen: entry.id == chosen)
            #if DEBUG
            // With the switch on, why a window's picture is offered or not, once a change (the gates read it).
            if session.switchOn {
                let front = windows.first { $0.id == entry.id }?.foregroundActive ?? false
                let line = "pip: window \(entry.id) \(offered ? "offered" : "not offered"): iOS has it \(session.supported) "
                    + "(AVKit \(PictureInPicture.systemSupports)), connected \(session.connected), streaming \(session.streaming), "
                    + "picture \(session.pictureCame), covered \(session.covered), in front \(front), chosen \(entry.id == chosen)"
                if debugLines[entry.id] != line { debugLines[entry.id] = line; print(line) }
            }
            #endif
            client.pictureInPicture.setOffered(offered)
        }
    }

    #if DEBUG
    /// Each window's last "offered or not, and why" line, so each prints once a change.
    private var debugLines: [Int: String] = [:]
    #endif
}
