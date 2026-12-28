import Foundation
import ObjectiveC
import UIKit
import StreamProtocol

// Viewport reporting: the stream panel's size in points and the text scale the user picked with
// the Aa button. The host resizes the Mac window to match (milestone 3's fallback path; see
// `Viewport` for what the scale means). `StreamScreen` decides when to call this.
//
// The same message carries the local-cursor flag: whether this client draws its own pointer, so
// the host leaves the Mac cursor out of the video. The display view reports hidden ↔ shown
// through `setLocalCursor`. Everything here is main thread.
extension StreamClient {
    /// Tell the host how big the stream panel is and how the Mac window should be sized to it.
    /// A viewport that leaves `localCursor` nil (StreamScreen measures panels and knows nothing
    /// about pointers) gets the current flag filled in, so a rotation or an Aa change never puts
    /// the Mac cursor back under a client-drawn one. Remembers what went out in `lastViewport`.
    /// Held to what a Mac takes (ViewportBounds.held: each side 1 to 16384 points, a scale 0.25 to 4),
    /// so no Mac refuses it; a panel not measured yet sends nothing. A no-op on the wire without a
    /// connection. Main thread.
    func sendViewport(_ v: Viewport) {
        guard var v = ViewportBounds.held(v) else { return }
        if v.localCursor == nil { v.localCursor = localCursorState.wanted }
        v.autoFrameRate = automaticFrameRate
        // The screen the picture is on (2026-11-25): a Mac makes an iPhone's Virtual Desktop pixel for pixel from it.
        if v.screen == nil { v.screen = Self.screenFacts(displayView.window?.windowScene?.screen).flatMap { ViewportBounds.screen($0) } }
        // While the picture shows only in Picture in Picture (#291), a layout iOS makes for its snapshots
        // must not resize the Mac's window or restart its stream: the viewport waits for Sill's window
        // (`pictureBackInSill`), the last one sent standing meanwhile.
        if shownOnlyInPictureInPicture {
            viewportHeld = v
            #if DEBUG
            print("viewport: held while the picture shows only in Picture in Picture")
            #endif
            return
        }
        lastViewport = v
        // Until the Mac says what runs (kind 16), the screen's clock goes by what was asked.
        if settings.host?.stream == nil { displayView.streamRate = v.fps }
        send(.viewport, payload: Wire.encode(v))
        #if DEBUG
        MockVirtualDesktop.follow(v, self)      // the harness's mock Mac alone
        #endif
    }

    /// Say whether this client draws its own pointer: true takes the Mac cursor out of the video,
    /// false puts it back. Re-sends `lastViewport` with the flag, 200 ms after the last call, since
    /// Pencil hover and touch can flip the pointer several times a second and each viewport makes
    /// the host re-check the window. Nothing goes out when the host already has this value, or
    /// before any viewport has been sent (the first `sendViewport` then carries it). Main thread.
    func setLocalCursor(_ wanted: Bool) {
        let state = localCursorState
        state.wanted = wanted
        state.pending?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.localCursorState.pending = nil
            // The newest viewport: one held while the picture showed only in Picture in Picture, else the last sent.
            guard var v = self.viewportHeld ?? self.lastViewport, (v.localCursor ?? false) != wanted else { return }
            v.localCursor = wanted
            self.sendViewport(v)
        }
        state.pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.localCursorDebounce, execute: work)
    }

    private static let localCursorDebounce: TimeInterval = 0.2

    /// Whether Aa's ruler has Off (`TextScale.offersOff`): not while the window streams on the Mac's
    /// virtual display, by the running stream the Mac reports while a window streams (Virtual Display
    /// can be on while the window streams in place), else by the Mac's Virtual Display setting as this
    /// device knows it. Every bar's Aa asks here.
    var textScaleOffersOff: Bool {
        TextScale.offersOff(virtualDisplay: settings.displayed?.virtualDisplay, streaming: active,
                            onVirtualDisplay: settings.host?.stream?.onVirtualDisplay)
    }

    /// Whether Aa can be used now: only while a window streams (`TextScale.selectable`; Noah,
    /// 2026-10-29). Every bar's Aa asks here, and the harness's `-SillScaleOpen`.
    var textScaleSelectable: Bool { TextScale.selectable(streaming: active, fullScreen: watchesFullScreen) && !lockView }

    /// The same for Aa's place in the bar with Hide Aa When It Can’t Be Used on (`AaButton`).
    var aaUse: AaButton.Use { AaButton.Use(selectable: textScaleSelectable, streaming: active) }

    /// The window that streams is in the Mac's own full screen (`WindowInfo.fullScreen`), where nothing sizes it.
    private var watchesFullScreen: Bool {
        guard case .window(let id) = active else { return false }
        return windows.first { $0.id == id }?.fullScreen == true
    }

    /// What VoiceOver hears after a dimmed Aa: in the off-console view no window is sized (docs/off-console-plan.md).
    var textScaleUnavailableHint: String {
        lockView ? LockedMac.viewTextScaleHint : watchesFullScreen ? TextScale.fullScreenHint : TextScale.unavailableHint
    }

    /// The session ended (`tearDown`): its last viewport and a pointer re-send still waiting go with
    /// it, so neither reaches the next connection, whose stream screen sends a viewport of its own
    /// once connected. The pointer flag stays, for that viewport to carry. Main thread.
    func forgetViewport() {
        localCursorState.pending?.cancel()
        localCursorState.pending = nil
        lastViewport = nil
        viewportHeld = nil
    }

    /// The rate this device wants on its current screen and route (`StreamFrameRate`). `screen`: the one the picture is on
    /// (`askedFPS`); nil, the one the person is looking at. The stream
    /// screen re-sends its viewport when these change, or when Low Power Mode or the preference changes.
    static func wantedFPS(route: RemoteRoute? = nil,
                          highFrameRateAway: Bool = StreamFrameRate.highFrameRateAwayDefault, screen: UIScreen? = nil, own: Int? = nil) -> Int {
        StreamFrameRate.wanted(screenMaximum: screenMaximumFPS(screen),
                               lowPowerMode: ProcessInfo.processInfo.isLowPowerModeEnabled,
                               route: route, highFrameRateAway: highFrameRateAway, own: own)
    }

    /// This device's own Frame Rate, on the Mac it is connected to (StreamFrameRate.own); nil follows the Mac's.
    var ownFrameRate: Int? {
        StreamFrameRate.own(Self.choosesAutomatic ? nil : UserDefaults.standard.object(forKey: StreamFrameRate.ownKey) as? Int,
                            offered: settings.host == nil ? nil : frameRates, limit: settings.host?.settings.maxFPS)
    }

    /// Automatic Frame Rate is chosen: by `-SillAutoFrameRate 1` in a Debug build alone, until its Settings row is there.
    static var choosesAutomatic: Bool {
        #if DEBUG
        UserDefaults.standard.bool(forKey: "SillAutoFrameRate")
        #else
        false
        #endif
    }

    /// What this device's viewport says of it to the Mac it is connected to (StreamFrameRate.automatic).
    private var automaticFrameRate: Bool? { StreamFrameRate.automatic(chosen: Self.choosesAutomatic, hostTakes: settings.host?.autoFrameRate) }

    /// What this device's Frame Rate row has: what the Mac takes and this screen shows evenly.
    var frameRates: [Int] {
        let screen = Self.screenFacts(displayView.window?.windowScene?.screen)
        return SettingsChoices.even(SettingsChoices.frameRates(offered: settings.host?.frameRates), screen: screen?.hz,
                                    phone: UIDevice.current.userInterfaceIdiom == .phone)
    }

    /// This device's High Frame Rate Away switch, for what reads it outside a view.
    static var highFrameRateAwayOn: Bool {
        let key = StreamFrameRate.highFrameRateAwayKey, stored = UserDefaults.standard
        return stored.object(forKey: key) == nil ? StreamFrameRate.highFrameRateAwayDefault : stored.bool(forKey: key)
    }

    /// The rate the Mac's stream runs at because of this device's High Frame Rate Away, nil when it does not
    /// (`StreamFrameRate.rateFromSwitch`): what the link's callout and line offer to lower first. Main thread.
    var rateFromSwitch: Int? {
        let on = Self.highFrameRateAwayOn
        return StreamFrameRate.rateFromSwitch(route: remoteRoute, highFrameRateAway: on,
                                              wanted: Self.wantedFPS(route: remoteRoute, highFrameRateAway: on, own: ownFrameRate),
                                              running: settings.host?.stream?.fps)
    }

    /// Away from home by a route that is held to 60 fps, and High Frame Rate Away is off: why the Mac streams at 60 (Stats for
    /// Nerds). Main thread.
    var awayCapsFrameRate: Bool { remoteRoute?.capsFrameRateByDefault == true && !Self.highFrameRateAwayOn }

    /// The rate this window asks its Mac for now: by the screen its own picture is on (with Sill in two windows, one of
    /// them on an iPad's external display, each asks for its own), and whether it is away. Main thread.
    var askedFPS: Int { Self.wantedFPS(route: remoteRoute, highFrameRateAway: Self.highFrameRateAwayOn, screen: displayView.window?.windowScene?.screen, own: ownFrameRate) }

    /// A second closed (`closeWindow`), on main: the picture's clock follows the screen it is on, iOS's own count of the
    /// frames it showed is read for the next second while frames come, and a screen that shows another rate than the last
    /// viewport asked for asks again: a window dragged between an iPad and its external display changes neither its size
    /// nor anything else `StreamScreen` watches, and stayed at the other screen's rate until the next turn.
    func secondClosed(_ stats: LinkStats) {
        displayView.followScreen()
        if let pace = stats.pace, pace.handed > 0 {
            if !pace.own { displayView.readLayer() }
            #if DEBUG
            if UserDefaults.standard.bool(forKey: "SillFrameLog") { print("frames: \(stats.fps) came, " + pace.line) }
            #endif
        }
        // Or a screen whose own fastest rate is not the one last said (`ViewportScreen.hz`): in Low Power Mode or away from
        // home both screens ask for 60, and Low Power Mode going off can be what tells it.
        guard displayView.window != nil, !shownOnlyInPictureInPicture, var v = lastViewport, let asked = v.fps else { return }
        let hz = Self.screenFacts(displayView.window?.windowScene?.screen).flatMap { ViewportBounds.screen($0) }?.hz
        // Or the Mac has said since that it runs Automatic Frame Rate (its settings come after the first viewport).
        guard asked != askedFPS || (hz != nil && hz != v.screen?.hz) || v.autoFrameRate != automaticFrameRate else { return }
        #if DEBUG
        print("viewport: the picture's screen shows \(askedFPS) fps now, not \(asked) (\(hz.map(String.init) ?? "?") Hz itself): asking again")
        #endif
        v.fps = askedFPS
        v.screen = nil          // this screen's own facts (`sendViewport`)
        sendViewport(v)
    }

    /// The screen this device's picture is on now, for every viewport (`Viewport.screen`): its own pixels held upright
    /// (`nativeBounds`: an iPhone 15 Pro's 1179 × 2556), the pixels a point Sill draws the picture at (`scale`: 3 there),
    /// and whether it is an iPhone's (the idiom; the iPhone Duo's both screens, whichever its window is on as it folds).
    /// A Mac makes an iPhone's Virtual Desktop pixel for pixel from it (Noah, 2026-11-24), the picture's space counted in
    /// those pixels; and the fastest the screen itself refreshes, Low Power Mode or not (`StreamFrameRate.screen`), which a Mac
    /// makes the Virtual Desktop at. `of`: the screen the picture is on, where its window is known. Nil before a scene is connected.
    static func screenFacts(_ of: UIScreen? = nil) -> ViewportScreen? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let screen = of ?? (scenes.first { $0.activationState == .foregroundActive } ?? scenes.first)?.screen else { return nil }
        let px = screen.nativeBounds.size, width = Int(px.width.rounded()), height = Int(px.height.rounded())
        let key = StreamFrameRate.screenKey(pixelWidth: width, pixelHeight: height), stored = UserDefaults.standard
        let kept = stored.object(forKey: key) as? Int
        let own = StreamFrameRate.screen(reading: screenMaximumFPS(screen), lowPowerMode: ProcessInfo.processInfo.isLowPowerModeEnabled, kept: kept)
        if let keep = own.keep, keep != kept { stored.set(keep, forKey: key) }
        return ViewportScreen(pixelWidth: width, pixelHeight: height, scale: Double(screen.scale),
                              phone: UIDevice.current.userInterfaceIdiom == .phone, hz: own.say)
    }

    /// The fastest rate this device's screen shows, Low Power Mode aside: 120 on ProMotion, 60 on
    /// the iPad mini and other 60 Hz panels. The Settings panel's frame rate note tells the two
    /// reasons for a 60 fps stream apart with it.
    static func screenMaximumFPS(_ of: UIScreen? = nil) -> Int {
        #if DEBUG
        // `-SillScreenFPS 120`: the simulator's 60 Hz screen stands in for a ProMotion one, so the
        // frame rate request and its footnote can be checked there (S8).
        let forced = UserDefaults.standard.integer(forKey: "SillScreenFPS")
        if forced > 0 { return forced }
        #endif
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        // `connectedScenes` is unordered: prefer the scene the user is looking at.
        let screen = of ?? (scenes.first { $0.activationState == .foregroundActive } ?? scenes.first)?.screen
        return max(30, screen?.maximumFramesPerSecond ?? 60)
    }
}

/// `setLocalCursor`'s bookkeeping. An extension cannot add stored properties, so it hangs off the
/// client as an associated object. Main thread only.
private final class LocalCursorState {
    /// The latest request, sent or not; what `sendViewport` fills in. nil until the pointer first shows.
    var wanted: Bool?
    /// The debounced re-send, if one is waiting.
    var pending: DispatchWorkItem?
}

private var localCursorStateKey: UInt8 = 0

private extension StreamClient {
    var localCursorState: LocalCursorState {
        if let state = objc_getAssociatedObject(self, &localCursorStateKey) as? LocalCursorState { return state }
        let state = LocalCursorState()
        objc_setAssociatedObject(self, &localCursorStateKey, state, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        return state
    }
}
