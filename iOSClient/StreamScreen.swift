import SwiftUI
import Combine
import StreamProtocol

// MARK: - Palette

extension Color {
    /// 0xRRGGBB, the way the design boards write colours.
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

enum Palette {
    static let bar = Color(hex: 0x16181C)          // top bar and drawer background
    static let control = Color(hex: 0x23262C)      // bar buttons, search field, selected row
    static let controlOpen = Color(hex: 0x2C3550)  // a bar button whose thing is showing
    static let accent = Color(hex: 0x9BB7FF)
    static let text = Color(hex: 0xEEF0F3)
    static let barLabel = Color(hex: 0xC4C9D1)     // the 11pt labels under the bar icons
    static let muted = Color(hex: 0xA4ABB5)        // section headers, window counts, placeholder
    static let panel = Color(hex: 0x1F2126)        // the stream panel behind the video
    static let trackpad = Color(hex: 0x101215)     // the portrait trackpad's well
    static let thumbBody = Color(hex: 0x26282D)    // thumbnail placeholder
    static let thumbTitleBar = Color(hex: 0x34373D)
    static let iconFallback = Color(hex: 0x3A3D44) // two-letter app badge
}

// MARK: - Layout selection

/// Which layout a screen gets, decided from its size in points alone: no device check, no idiom,
/// so an iPad at an odd split size and an iPhone each get the layout their dimensions deserve (only
/// the arrangement `.outerPortrait` draws depends on the device; below). The numbers are written
/// for the iPhone Duo (first guessed at 1000×710 and 500×710; the real sizes, from the iOS 27.1
/// simulator, are these, the stream screen's: docs/iphone-duo-plan.md):
///
/// * inner display sideways, open flat or half-folded (the book pose) — 951×669 → `.innerLandscape`
///   (top bar over the stream)
/// * inner display upright, open flat or half-folded (the laptop pose) — 669×951 → `.innerPortrait`
///   (stream over controls)
/// * the cover on its side — 594×466 (678×466 less the camera's strip) → `.outerLandscape`
/// * the cover upright — 382×678 (466×678 less that strip) → `.outerPortrait`
///
/// The outer display is not a different app: it is the same two layouts at compact sizes, because
/// the posture only changed how much room there is, not what the screen is for. The thresholds sit
/// between those sizes with room to spare — 600 separates the cover's 382 pt width from the inner
/// 669, and 560 the cover's 466 pt height from the inner 669. Where the fold runs across the inner
/// display, and whether it is in the way, is the device's word (iOS 27.1, DuoPosture), not the size's.
///
/// The same sizes catch the phones: every iPhone held upright (375–440 pt wide, 320 with Display
/// Zoom) is `.outerPortrait` and on its side `.outerLandscape`, and so is an iPad window narrower
/// than 600 pt held upright (Slide Over, a narrow Split View). On an iPhone `.outerPortrait` draws
/// the phone's arrangement (Noah, 2026-09-27: the picture in a fixed 16:10 pane on top, then the
/// Keyboard button's row, the thumbnails, six keys and the trackpad; `PhonePortraitLayout`), the
/// Duo's outer display included: it has a phone's shape and the same keyboard over its key row. An
/// iPad keeps the compact halves in such a window, as before: the approval covered iPhones and left
/// the iPad as it was (`phoneArrangement`, the one place the layout reads the idiom). To give the
/// Duo's outer display back the halves, draw `.compact` from 480 pt wide (phones are at most 440;
/// docs/iphone-portrait-plan.md, Detection).
enum DuoLayout {
    case innerLandscape, innerPortrait, outerPortrait, outerLandscape

    /// Narrower than this and taller than wide: the outer display held upright.
    static let outerMaxWidth: CGFloat = 600
    /// Shorter than this and wider than tall: the outer display on its side.
    static let outerMaxHeight: CGFloat = 560

    static func of(_ size: CGSize) -> DuoLayout {
        if size.height > size.width, size.width < outerMaxWidth { return .outerPortrait }
        if size.width > size.height, size.height < outerMaxHeight { return .outerLandscape }
        return size.width > size.height ? .innerLandscape : .innerPortrait
    }

    /// The laptop layout, inner or outer: stream on top, the key row and the trackpad below. Only
    /// there does the device draw its own pointer, for the trackpad (PointerPresence).
    var isPortrait: Bool { self == .innerPortrait || self == .outerPortrait }

    /// Whether `.outerPortrait` draws the phone's arrangement: on an iPhone, yes; on an iPad (a
    /// window narrower than 600 pt held upright), no: the compact halves, as before. DEBUG:
    /// `-SillIdiom pad` (or `phone`) draws the other device's, so the harness can photograph an
    /// iPad window's on an iPhone simulator (ContentView's contract).
    static var phoneArrangement: Bool {
        #if DEBUG
        switch UserDefaults.standard.string(forKey: "SillIdiom") {
        case "pad"?: return false
        case "phone"?: return true
        default: break
        }
        #endif
        return UIDevice.current.userInterfaceIdiom == .phone
    }

    /// Whether a screen of this size draws the phone's arrangement.
    static func drawsPhone(_ size: CGSize) -> Bool { of(size) == .outerPortrait && phoneArrangement }
}

// MARK: - Screen

/// Sill's hold on the device's own auto-lock (UIApplication.isIdleTimerDisabled) across its windows
/// (DeviceIdlePolicy, PR #230). Each window's WindowSessionObserver says which session it shows and
/// in which UIWindow, both weak as MacMenuHub's are, so a window that closed leaves nothing, whether
/// or not its stream screen ran its onDisappear; every look lists them afresh: whether a window's
/// scene is foreground active now, whether its session is connected and streaming, and when the
/// person last used it (DeviceIdlePolicy.lastUse: input the person sent the Mac, one of the stream
/// screen's controls, the start of a session the person started, the moment the window came to the
/// front; nothing the device did by itself). It looks again when a scene comes, goes or changes its
/// activation, when a session connects, disconnects or changes its source, when the person uses a
/// session while nothing holds, and when the hold would end. Main thread.
final class DeviceIdleTimer {
    static let shared = DeviceIdleTimer()

    private struct Entry {
        weak var client: StreamClient?
        weak var window: UIWindow?
        /// When its window's scene last came to the front (systemUptime); nil while it is not there.
        var frontSince: Double?
    }
    private var entries: [Entry] = []
    private var observers: [NSObjectProtocol] = []
    private var recheck: Timer?
    /// Whether auto-lock is held off now.
    private(set) var holding = false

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

    /// A session's screen moved into `window` (nil: out of every window).
    func session(_ client: StreamClient, window: UIWindow?) {
        let kept = entries.first { $0.client === client }
        entries.removeAll { $0.client == nil || $0.client === client }
        if let window {
            entries.append(Entry(client: client, window: window, frontSince: kept?.window === window ? kept?.frontSince : nil))
        }
        update()
    }

    /// The person used a session (input to the Mac, one of the stream screen's controls). While
    /// auto-lock is held off its timer looks again when the hold would end; while it is not, now.
    func used() { if !holding { update() } }

    /// Lists the windows afresh and applies DeviceIdlePolicy.
    func update() {
        let now = ProcessInfo.processInfo.systemUptime
        entries.removeAll { $0.client == nil || $0.window == nil }
        var windows: [DeviceIdlePolicy.Window] = []
        for i in entries.indices {
            guard let client = entries[i].client, let window = entries[i].window else { continue }
            let streaming = DeviceIdlePolicy.inUse(connected: client.connected, streams: client.active != .none,
                                                   camera: client.cameraLook.capturing, microphone: client.micRuns)
            let front = window.windowScene?.activationState == .foregroundActive
            if !front { entries[i].frontSince = nil } else if entries[i].frontSince == nil { entries[i].frontSince = now }
            let used = DeviceIdlePolicy.lastUse(.init(input: client.lastPersonInputAt, control: client.lastActionAt,
                                                      session: client.personSessionAt, front: entries[i].frontSince,
                                                      recording: client.recordingHoldsAwake(now: now),
                                                      transfer: client.lastFileProgressAt, camera: client.lastCameraUseAt,
                                                      microphone: client.microphoneHoldsAwake(now: now)))
            windows.append(DeviceIdlePolicy.Window(foregroundActive: front, streaming: streaming, lastUsedAt: used))
        }
        let ends = DeviceIdlePolicy.holdEnds(windows, now: now, limit: Self.limit)
        recheck?.invalidate()
        recheck = nil
        if let ends {
            let timer = Timer(timeInterval: max(ends - now, 0.5), repeats: false) { [weak self] _ in self?.update() }
            RunLoop.main.add(timer, forMode: .common)
            recheck = timer
        }
        let hold = ends != nil
        guard hold != holding || UIApplication.shared.isIdleTimerDisabled != hold else { return }
        holding = hold
        UIApplication.shared.isIdleTimerDisabled = hold
        #if DEBUG
        if let ends {
            print("idle: auto-lock held off while a window streams, \(Int((ends - now).rounded())) s more without use")
        } else {
            print("idle: auto-lock is the device's own again")
        }
        #endif
    }

    /// DEBUG `-SillIdleLimit <s>`: the hold's limit for one run, to see it end without waiting ten
    /// minutes; DeviceIdlePolicy.idleLimit otherwise, and always in a Release build.
    #if DEBUG
    private static let limit: Double = {
        let s = UserDefaults.standard.double(forKey: "SillIdleLimit")
        return s > 0 ? s : DeviceIdlePolicy.idleLimit
    }()
    #else
    private static let limit = DeviceIdlePolicy.idleLimit
    #endif
}

struct StreamScreen: View {
    @ObservedObject var client: StreamClient
    @State private var drawerOpen = false
    /// The drawer just opened and its search field is to take the keyboard (AppDrawer's `searchPending`).
    @State private var drawerSearchPending = false
    @State private var keyboardShown = false
    /// Modifiers held down by the portrait key row until the next key, character or click uses
    /// them. Lives up here so rotating the iPad does not drop a half-typed shortcut: while no key row is on
    /// screen to show it (on its side, full screen) nothing carries it, and upright again the row shows it
    /// as it was (ModifierLock.carried, #268).
    @State private var latched: KeyModifiers = []
    /// The part of `latched` a use does not spend: a modifier locked by a long press on its cap
    /// (ModifierLock, with Hold to Lock Modifiers on). Lives here with `latched`, for the same reason.
    @State private var locked: KeyModifiers = []
    /// The page the key row was left on, for the row another way up or on the iPhone Duo's other display makes.
    @State private var keyRowPlace = KeyRowPlace()
    /// Hold to Lock Modifiers (Settings › This iPad › Keys; ModifierLock.switchKey): turned off, every lock
    /// is let go (ModifierLock.switchedOff).
    @AppStorage(ModifierLock.switchKey) private var holdToLock = ModifierLock.defaultOn
    /// The bar's Keyboard button drives the overlay's first responder through this.
    @State private var overlay = InputOverlayProxy()
    /// The Aa control's text scale, device points per Mac point; nil means the Mac window has never
    /// been asked to fit (the control shows 1× for it). Up here, like `latched`, so it survives
    /// rotation and both layouts share it.
    @State private var textScale: Double? = nil
    /// The Aa slider is unfolded (finger down): the bars fade their other buttons meanwhile.
    @State private var scaleOpen = false
    /// Hide Aa When It Can’t Be Used (AaButton; Settings, Look): on unless turned off, this device's own.
    @AppStorage(AaButton.key) private var hidesAa = AaButton.defaultOn
    /// Aa worked until a moment ago (AaFollows): it stays while nothing streams for less than AaButton.hold.
    @State private var aaHeld = false
    /// Whether every bar has Aa now.
    private var aaInBar: Bool { AaButton.inBar(hides: hidesAa, use: client.aaUse, held: aaHeld, rulerOpen: scaleOpen) }
    /// The thumbnail whose traffic-light submenu is open (held for ThumbnailHold's length, 0.5 s unless
    /// changed in Settings; issue #113). The bars clip their content, so the submenu is drawn by this
    /// root, anchored to the thumbnail's frame.
    @State private var windowMenu: UInt32? = nil
    /// The Settings panel (the Mac's streaming settings) is open. Up here, next to the drawer, so a
    /// rotation keeps it open and it re-anchors in the other layout.
    @State private var settingsOpen = false
    /// The Unlock button's memory at a locked Mac (docs/unlock-biometric-plan.md); held here so hiding the
    /// button under the panel or the drawer forgets nothing.
    @StateObject private var unlockModel = UnlockModel()
    /// The keyboard was up (the overlay first responder) when the panel opened: closing the panel
    /// puts it back.
    @State private var keyboardBeforeSettings = false
    /// The Menus pull-down closed the Settings panel, which had taken the keyboard down: it comes
    /// back when the pull-down goes (`menusClosed`).
    @State private var keyboardAfterMenus = false
    /// The Menus pull-down is open: it takes the arrows and Return itself, so a hardware keyboard's
    /// hold lets go meanwhile (`keyboardTakers`).
    @State private var menusOpen = false
    /// Pair This iPad… (the panel's Away from home group): the pairing overlay covers the stream.
    /// Up here, like the panel, so a rotation keeps it. An outside sill://pair link shows the same
    /// overlay with its confirmation.
    @State private var pairingOverlay = false
    /// The DEBUG harness's stand-in for the camera (the simulator has none); nil on a device.
    private var scannerOverride: CodeScanner.Mode? = nil
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The stream panel's size in points, as the layout on screen reports it; not one on its way out (PanelSizes).
    @State private var panels = PanelSizes<DuoLayout>()
    /// The Unlock button's height as drawn (UnlockPolicy.buttonTop places it by it).
    @State private var unlockHeight: CGFloat = 62
    @Environment(\.displayScale) private var screenScale
    /// The room the picture has with the controls hidden (Full Screen's, FullScreenPolicy.hiddenRoom), in points, measured
    /// whether they show now or not: the viewport's `room` (phase 2b), by which the Mac tells a turn from a tap on Full
    /// Screen; its Virtual Desktop is sized to the panel, the space the picture has.
    @State private var hiddenRoomSize: CGSize = .zero
    /// Full Screen on the iPhone Duo's cover: the picture's space as the Mac is told it (CameraCorner.fullScreenSpace,
    /// the same as the room then), sent as the panel in place of the picture's own frame, which follows the picture's
    /// shape (CameraCorner.fullScreenPicture); zero everywhere else.
    @State private var coverSpace: CGSize = .zero
    /// The picture's pinch zoom (StreamZoom, issue #65): one per stream screen, so a turn keeps it and
    /// the next session starts at 1×. Held, not watched (`@State`, as `overlay` is; a `@StateObject`
    /// would redraw this whole screen at every step of a pinch): only the picture's own view watches it
    /// (ZoomedStreamView).
    @State private var zoom = StreamZoomModel()
    /// The viewport send waiting out its debounce, if any.
    @State private var pendingViewport: Task<Void, Never>? = nil
    /// The line over the stream while the link cannot carry the quality (docs/remote-bundle-plan.md
    /// §6.7; AwayCopy's LinkLine), and its next look (the linger's end).
    @State private var linkLine = LinkLine()
    @State private var linkLineCheck: Task<Void, Never>? = nil

    // The first-run tour (TourPolicy, TourOverlay; docs/first-run-walkthrough-plan.md). One stream
    // screen is one session. What the session decided is `client.tourSession`, which outlives the
    // screen: the automatic reconnect's session goes on with it (TourPolicy.nextSession).
    /// The tour on screen, if any. While it shows the layouts take no touch and the keyboard is down.
    @State private var tour: TourRun? = nil
    /// Where the tour's targets are, as the layout on screen reports them.
    @State private var tourTargets: [TourTarget: CGRect] = [:]
    /// What the key row on screen has, as it says itself while the tour shows (KeyRow.tourSays).
    @State private var tourKeyRow = TourKeyRow()
    /// Settings, open or opening, has the offer of its own tour (SettingsTourPolicy.offers).
    @State private var settingsOffer = false
    /// The Duo's cover upright: the camera's column (`coverColumn`), as the body last read it, for what is drawn
    /// outside its reader (a thumbnail's lights); nil everywhere else.
    @State private var coverNow: PhonePortraitLayout.Column? = nil
    /// The Keyboard toggle on the Duo's inner display (#215), while it shows: the clipboard's chip keeps clear.
    @State private var keyboardToggleFrame: CGRect? = nil
    /// Stats for Nerds (docs/stats-plan.md): this device's switch, the overlay's figures (made once; they run only while
    /// the switch is on) and what the overlay keeps off (`statsKeepOff()`: the notices, chips and lights on the picture).
    @AppStorage(StatsForNerds.key) private var statsSwitch = StatsForNerds.defaultOn
    @StateObject private var statsSampler = StatsSampler()
    @State private var statsKeepOff: [CGRect] = []
    /// This session's first picture (the Mac's name, a frame size, a source), systemUptime.
    @State private var pictureAt: Double? = nil
    /// The layout on screen (nil until the screen has a size), and when it began.
    @State private var tourLayout: TourLayout? = nil
    @State private var layoutAt: Double = ProcessInfo.processInfo.systemUptime
    /// The decision waiting out its beat.
    @State private var tourWait: Task<Void, Never>? = nil
    /// Every touch on the screen, taken by none.
    @State private var touches = TouchWatch()
    @State private var tourStore = TourStore()
    /// The keyboard comes back when the tour ends: it was up when the tour came, or when the
    /// Settings panel that started it opened.
    @State private var tourKeyboardAfter = false
    /// Set Up Sill Again (Settings › About and Help): the first-time setup over the stream, which takes no touch meanwhile, and
    /// whether the keyboard was up before Settings opened, for Settings' own way back after it.
    @State private var setupAgain = false
    @State private var setupKeyboardAfter = false
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    /// The Duo's hinge (iOS 27.1, DuoPostureReader): with the fold, the book and laptop poses.
    @Environment(\.duoEnvironment) private var duoEnvironment
    /// This device's Larger Picture switch (the Settings panel's This iPhone; docs/larger-picture-plan.md).
    /// It acts only while a window streams (`largerPictureNow`).
    @AppStorage(StreamClient.largerPictureKey) private var largerPicture = false
    @AppStorage(StreamFrameRate.ownKey) private var ownFrameRate = 0
    @AppStorage(StreamFrameRate.highFrameRateAwayKey) private var highFrameRateAway = StreamFrameRate.highFrameRateAwayDefault
    /// This device's touch mode on the stream picture (`TouchMode`, issue #178): Direct Touch by default.
    @AppStorage(TouchMode.defaultsKey) private var touchModeRaw: String?
    /// The trackpad in the middle of the touch controller (`touchPad`): on unless turned off.
    @AppStorage(GamepadPolicy.touchTrackpadKey) private var controllerTrackpad = GamepadPolicy.touchTrackpadDefaultOn
    /// Larger Picture as it was in effect when the Settings panel opened (`largerPictureNow`), which
    /// the arrangement keeps until the panel closes; nil while it is closed. The panel hangs under row
    /// 1, which the arrangement moves by the picture's growth (157 pt on an 18 Pro Max), so a change
    /// applied at once would move the panel under the finger: the switch flipped there, or what
    /// streams changing meanwhile (a window closed on the Mac, another device's pick). It applies as
    /// the panel goes, in the same motion.
    @State private var largerPictureHeld: Bool? = nil

    // Full screen (docs/full-screen-plan.md; FullScreenPolicy, FullScreen.swift): Sill's interface hidden, the
    // picture in the screen's room. Up here, as the drawer is, so a rotation and a trip to another app keep it;
    // a new session's screen (a launch, a reconnect) starts with everything shown, and nothing is stored.
    /// How much of the interface shows.
    @State private var chrome: ChromeLevel = .shown
    /// The swipe in from the left bezel while it drags: how far the interface has come in (0…1), drawn over
    /// the hidden picture (`revealPreview`); nil otherwise.
    @State private var reveal: CGFloat? = nil
    /// Whether the controls slide in and out with the left edge as they come and go; off for the moment an
    /// interactive swipe in lands, whose preview has brought them in already.
    @State private var chromeSlides = true
    /// The controls pushed away (PushAway): how far they have gone. Held, not watched (`@State`, as `overlay` is): only the
    /// controls and the picture watch it.
    @State private var push = PushDrag()
    /// Sill's window covers the screen (FullScreenEdges; FullScreenPolicy.offered): full screen is offered. While the
    /// controls are hidden a window smaller for a moment still counts (`windowCovers`): since when it is smaller, and the
    /// look at the end of that moment.
    @State private var coversScreen = true
    @State private var windowSmallerSince: Double? = nil
    @State private var coverageLook: Task<Void, Never>? = nil
    /// The window's safe area while the controls last showed (its status bar's room included): where the swipe
    /// in's preview lays them out, so they land where the shown layout puts them; nil before any was read.
    @State private var shownInsets: FullScreenPolicy.Insets? = nil
    /// Laptop Keyboard, and Use When Open Flat under it (LaptopFlat): the laptop pose's layout on a Duo open flat and upright.
    @AppStorage(LaptopKeyboard.switchKey) private var laptopKeyboardOn = LaptopKeyboard.defaultOn
    @AppStorage(LaptopFlat.switchKey) private var laptopFlatOn = LaptopFlat.defaultOn
    /// Controls in the Crease, and a hardware keyboard: for Sill's own text fields (`ownFieldScreen`).
    @AppStorage(CreaseStrip.switchKey) private var creaseStripOn = CreaseStrip.defaultOn
    @ObservedObject private var hardwareKeyboards = HardwareKeyboardMonitor.shared
    /// The picture's shape as the halves last took it with the controls shown (StreamClient.duoPaneAspect): the touch
    /// controller's place upright (`touchPad`).
    @State private var shownAspect: CGFloat? = nil
    /// The row Settings opens at this time; nil, at its first screen, as nearly always.
    @State private var settingsRow: SettingsMenus.Row? = nil
    /// The window's safe area as UIKit has it now (FullScreenEdges): full screen's room is measured by it, since
    /// this screen's reader, which ignores the safe area while hidden, then reports none (`deviceInsets`).
    @State private var windowInsets: FullScreenPolicy.Insets? = nil
    /// The microphone or a camera ran within the last SystemDots.lingers seconds, and the front camera did: iOS's dot, and its pill,
    /// may still show (DotLinger).
    @State private var dotLingers = false
    @State private var pillLingers = false
    /// The harness's fake screen's safe area (ContentView's LayoutHarness, DEBUG), which stands for the window's
    /// there; nil on a device.
    @Environment(\.harnessSafeArea) private var harnessSafeArea
    /// The person's own software keyboard was up when the interface hid: it comes back with the interface.
    @State private var keyboardBeforeHide = false
    /// The hint over the hidden picture (FullScreenHint), the first few times, and its fade.
    @State private var hintShown = false
    @State private var hintFade: Task<Void, Never>? = nil
    /// Why Settings › Full Screen left the controls where they are, on the hint's card for as long (`refuseHide`).
    @State private var refusedLine: String? = nil
    /// How many times the hint has shown on this device (FullScreenPolicy.showsHint).
    @AppStorage(StreamScreen.fullScreenHintsKey) private var hintsShown = 0
    /// Shake to Show Controls (Settings › This iPad): on unless turned off (FullScreenPolicy.shakeShows).
    @AppStorage(FullScreenPolicy.shakeKey) private var shakeShowsControls = true
    /// Start in Full Screen (#416): its switch, and this session's start (FullScreenPolicy.Start).
    @AppStorage(FullScreenPolicy.startKey) private var startInFullScreen = false
    @State private var start = FullScreenPolicy.Start()
    /// Pinch (Settings › This iPad, PinchRouting, PR #261): Zoom Picture unless Zoom on ‹Mac› is chosen. Watched to
    /// undo the picture's zoom as fingers' pinch changes hands (`fingersPinch`), and for the tour's pinch row.
    @AppStorage(PinchRouting.zoomOnMacKey) private var pinchZoomsMac = PinchRouting.zoomOnMacDefault
    /// Rotate on ‹Mac› (PinchRouting): off unless turned on; for the tour's pinch row.
    @AppStorage(PinchRouting.rotateKey) private var rotateOnMac = PinchRouting.rotateDefault
    /// This screen turned iOS's Shake to Undo off for the app (FullScreenPolicy.shakeToUndoOff), so it is the
    /// one to turn it back on.
    @State private var shakeToUndoTurnedOff = false
    static let fullScreenHintsKey = "Sill.fullScreenHints"
    #if DEBUG
    /// The console says once when a decision starts to wait.
    @State private var tourWaitLogged: Double? = nil
    /// `-SillTourPress skip@S` skips once.
    @State private var tourSkipPressed = false
    #endif

    #if DEBUG
    /// DEBUG only, for the layout harness: start on a given state so a posture can be photographed
    /// with the drawer already open. `StreamScreen(client:)` still means exactly what it did.
    init(client: StreamClient, drawerOpen: Bool = false, keyboardShown: Bool = false,
         scaleOpen: Bool = false, textScale: Double? = nil, settingsOpen: Bool = false,
         pairingOverlay: Bool = false, scannerOverride: CodeScanner.Mode? = nil) {
        self.client = client
        _drawerOpen = State(initialValue: drawerOpen)
        _keyboardShown = State(initialValue: keyboardShown)
        _scaleOpen = State(initialValue: scaleOpen)
        _textScale = State(initialValue: textScale)
        _settingsOpen = State(initialValue: settingsOpen)
        #if DEBUG
        // Open from the start, in a harness photo: with the offer where `-SillSettingsTour offer` asks for it, as `openSettings` does.
        _settingsOffer = State(initialValue: settingsOpen && SettingsTourStore.offers(client, firstScreen: true))
        #endif
        // The panel open over the keyboard, as in a session: it took the keyboard down, and closing
        // it puts it back (`-SillSettings 1 -SillKeyboard 1`).
        _keyboardBeforeSettings = State(initialValue: settingsOpen && keyboardShown)
        // And it holds the Larger Picture it opened with, as `openSettings` does.
        _largerPictureHeld = State(initialValue: settingsOpen
            ? PhonePortraitLayout.largerPicture(switchOn: UserDefaults.standard.bool(forKey: StreamClient.largerPictureKey),
                                                streaming: .init(client.active))
            : nil)
        _pairingOverlay = State(initialValue: pairingOverlay)
        self.scannerOverride = scannerOverride
        // `-SillFullScreen 1`: the interface hidden from the start (FullScreenDebug), and `-SillFullScreenReveal
        // P` the swipe in caught at P of the way, so each can be photographed.
        let debug = FullScreenDebug.current
        _chrome = State(initialValue: debug.startHidden ? .hidden : .shown)
        _reveal = State(initialValue: debug.startHidden ? debug.reveal : nil)
        _hintShown = State(initialValue: debug.startHidden && debug.hint != .off)
        _refusedLine = State(initialValue: debug.hint == .refused ? FullScreenPolicy.Copy.refusedLine(nil, mac: "") : nil)
        // `-SillLocked cmd` and `-SillLatched shift`: the key row's modifiers as a hold and a tap leave them,
        // so a photo shows a lock and a latch (the harness never touches a cap).
        let keys = Self.debugModifiers
        _latched = State(initialValue: keys.latched.union(keys.locked))
        _locked = State(initialValue: keys.locked)
    }

    /// DEBUG `-SillLatched` and `-SillLocked`: the modifiers each names (ctrl, opt, cmd and shift, comma
    /// separated, the caps' own words), latched for their one use and locked (a lock is latched too).
    private static var debugModifiers: (latched: KeyModifiers, locked: KeyModifiers) {
        let caps: [String: KeyModifiers] = ["ctrl": .control, "opt": .option, "cmd": .command, "shift": .shift]
        func read(_ key: String) -> KeyModifiers {
            (UserDefaults.standard.string(forKey: key) ?? "").split(separator: ",").reduce(into: KeyModifiers()) { set, word in
                if let flag = caps[word.trimmingCharacters(in: .whitespaces).lowercased()] { set.insert(flag) }
            }
        }
        return (read("SillLatched"), read("SillLocked"))
    }
    #endif

    var body: some View {
        // Which layout, and at which size — see `DuoLayout` for the thresholds and the Duo posture
        // behind each one.
        GeometryReader { geo in
            let duo = DuoLayout.of(geo.size)
            let layout: TourLayout = duo == .innerLandscape || duo == .outerLandscape ? .landscape
                : (DuoLayout.drawsPhone(geo.size) ? .phone : .portrait)
            // The fold across this screen, in its own space (iOS 27.1 on the Duo; else as before), as read (`read`) and as
            // the layouts take it (`posture`): in Full Screen on the inner display the hinge does not count, open flat
            // whatever it reads (DuoPosture.forLayout; Noah, 2026-12-21).
            let hidden = chromeHidden
            // Before that, Use When Open Flat (LaptopFlat): open flat and upright as half folded like a laptop (`posed`).
            let read = DuoPosture.read(geo, duoEnvironment)
            let posed = read.asLaptop(LaptopFlat.on(laptopKeyboard: laptopKeyboardOn, whenFlat: laptopFlatOn), in: geo.size)
            let posture = posed.forLayout(controlsHidden: hidden)
            // Larger Picture on a phone held upright: the software keyboard its rows are kept above;
            // none with the switch off, while the Desktop or nothing streams (`largerPictureNow`),
            // sideways, on an iPad, on the iPhone Duo (a hinge), and where the picture would be no
            // larger (Display Zoom at 320 pt wide). While the Settings panel is open, Larger Picture
            // as it was in effect when it opened (`largerPictureHeld`). The arrangement, its viewport
            // (PortraitStreamScreen's picture) and the tour's targets and words all follow from this.
            let largerKeyboard = layout == .phone
                ? PhonePortraitLayout.keyboard(for: geo.size, largerPicture: largerPictureHeld ?? largerPictureNow,
                                               foldable: posture.hinge != .unknown) : nil
            // The Settings panel's switch: on an iPhone without a hinge whose picture Larger Picture
            // makes larger, judged on this screen held upright, whichever way it is held now.
            let offersLarger = DuoLayout.phoneArrangement && posture.hinge == .unknown
                && PhonePortraitLayout.offersLargerPicture(screen: geo.size)
            // Full screen (docs/full-screen-plan.md): while hidden this reader takes the whole screen (the
            // safe area ignored), and the picture goes in the room FullScreenPolicy gives (clear of the
            // sensor housing, down to the bottom edge; on the Duo's inner display as open flat, whatever the hinge).
            let insets = deviceInsets(geo)
            // The Duo's cover upright: the camera's column, which the phone's rows reach into below what iOS keeps
            // of it (Noah, 2026-12-20); nil everywhere else.
            let cover = layout == .phone ? coverColumn(geo, posture: posture, insets: insets, hidden: hidden) : nil
            // The Duo's cover sideways: the camera's column, which the picture under the controls reaches into when all
            // iOS keeps of it lies beside the controls (Noah, 2026-12-20, "Do 1"); nil everywhere else and where it does
            // not reach. `sideTop`: where the shown picture's panel starts, in this reader's space.
            let sideTop = (hidden ? insets.top : 0) + Self.sidePictureTop
            let side = duo == .outerLandscape ? coverSide(geo, posture: posture, insets: insets, hidden: hidden, pictureTop: sideTop) : nil
            let shownRoom = FullScreenPolicy.room(size: geo.size, insets: insets, choice: Self.roomChoice,
                                                  topIsStatusBar: !DuoLayout.phoneArrangement,
                                                  foldTop: posture.info(in: geo.size).horizontalBand?.minY)
            // The closed cover, either way up, in Full Screen (Noah, 2026-12-21: "use all available area as long as you're
            // not cutting it away with the camera hole"): only the lens and 8 pt round it keep the picture out; it goes
            // where CameraCorner.fullScreenPicture puts one of its shape, and the Mac is told the space
            // CameraCorner.fullScreenSpace gives (`coverSpace`; a Virtual Desktop is sized to it). Nil off the cover and
            // where no camera is read: then, sideways, the same room under the camera's box, on to its edge
            // (CoverSide.room), as before.
            let coverRooms = posture.hinge == .closed
                ? CameraCorner.fullScreenRooms(DuoPosture.occlusions(geo, duoEnvironment), screen: DuoPosture.screen(geo, duoEnvironment))
                : nil
            // While the microphone or a camera runs, iOS's disc hangs from the cover's camera over the picture's edge: the
            // picture keeps clear of it, here in Full Screen, under the bar by `discTop` (Noah, 2026-12-23: "make the picture
            // smaller so that it doesn't overlap"). What the Mac is told stays, so nothing on it changes size.
            let disc = SystemDots.disc(dot: dotShows, hinge: posture.hinge)
                ? CameraCorner.disc(DuoPosture.occlusions(geo, duoEnvironment), screen: DuoPosture.screen(geo, duoEnvironment)) : nil
            let discTop = side.map { side in
                hidden ? 0 : CameraCorner.discInset(panel: CGRect(x: side.edge == .leading ? -side.width : 0, y: sideTop,
                                                                  width: geo.size.width + side.width, height: geo.size.height - sideTop),
                                                    video: client.videoSize, disc: disc)
            } ?? 0
            let room = hidden ? coverRooms.map { CameraCorner.fullScreenPicture($0, video: client.videoSize, disc: disc) }
                ?? side?.room(shownRoom, size: geo.size, pictureTop: sideTop) ?? shownRoom : shownRoom
            // The same room measured whether the controls show or not, for the Mac's Virtual Desktop (`Viewport.room`).
            let readerTop = geo.safeAreaInsets.top
            // With the controls hidden the hinge does not count (`forLayout`), so neither does it here, shown or not: on the
            // inner display a fold while the controls show changes the panel alone, and hiding them leaves the room as it was.
            let hiddenRoomPlain = FullScreenPolicy.hiddenRoom(reader: geo.size, readerInsets: Self.insets(geo.safeAreaInsets), insets: insets,
                                                              choice: Self.roomChoice, topIsStatusBar: !DuoLayout.phoneArrangement,
                                                              foldTop: posed.forLayout(controlsHidden: true).info(in: geo.size).horizontalBand?.minY)
            let coverRoom = coverRooms.map { CGRect(origin: .zero, size: CameraCorner.fullScreenSpace($0).size) }
            let hiddenRoom = coverRoom ?? side.map {
                $0.movedDown(readerTop).room(hiddenRoomPlain,
                                             size: CGSize(width: geo.size.width + geo.safeAreaInsets.leading + geo.safeAreaInsets.trailing,
                                                          height: geo.size.height + readerTop + geo.safeAreaInsets.bottom),
                                             pictureTop: sideTop + readerTop)
            } ?? hiddenRoomPlain
            // Where the touch controller stands while it is on, and so whether the picture takes touches beside it.
            let controller = touchPadPlace(geo, posture: posed, insets: insets, hidden: hidden)
            ZStack {
                Group {
                    layouts(duo, size: geo.size, posture: posture, largerKeyboard: largerKeyboard, hidden: hidden, room: room,
                            cover: cover.map { ($0, hidden ? geo.size.width : geo.size.width + $0.width) }, side: side, discTop: discTop)
                        .environment(\.pictureTakesTouches, TouchPadRoom.pictureTakesTouches(controller?.standing))
                }
                // The bar around iOS's pill, the picture clear of its disc: one move each way; at once under Reduce Motion.
                .animation(reduceMotion ? nil : chromeMotion, value: dotShows)
                .animation(reduceMotion ? nil : chromeMotion, value: pillShows)
                // Under the pairing overlay, the tour and Settings nothing takes a touch: not the bar, and
                // not the stream's UIKit input view (nor, so, the Pencil, a hover or a key).
                .allowsHitTesting(!overlayShown && tour == nil && !settingsOpen && !setupAgain)
                // Under Settings, which covers all of it, nothing for VoiceOver either (the pane is modal too).
                .modifier(HiddenUnderSettings(hidden: settingsOpen || setupAgain))
                // The pointer sprite follows the layout and touch mode: the trackpad's arrow shows in
                // the laptop layout (unless full screen hides the trackpad), when Trackpad mode is chosen (#178) or while
                // the touch controller has its trackpad, and a rotation or mode change re-renders it at once; the Mac's arrow stays.
                .onChange(of: TouchMode.showsPointer(isPortrait: DuoLayout.of(geo.size).isPortrait && !hidden,
                                                     mode: TouchMode.stored(touchModeRaw),
                                                     controllerTrackpad: controllerTrackpad && TouchPadDebug.shows(client.touchPadShown)), initial: true) { _, show in
                    client.setPointerLayout(portrait: show)
                }
                // The clipboard's chip on screen or not: its 20 s run only while it is, and VoiceOver
                // is told when it first shows (ClipboardPolicy.chipCounts).
                .onChange(of: clipboardChipOnScreen, initial: true) { _, onScreen in
                    client.clipboardChipShown(onScreen)
                }
                // The iPhone Duo closed: Sill's style around the cover's camera (CameraCorner), in the column beside
                // the layouts, under the panels; moving only while nothing is over this screen. The same round the Dynamic
                // Island of an iPhone, upright and sideways (CameraIsland; Noah, 2026-12-26). Nothing on any other device or pose.
                if duoEnvironment.hinge == .closed || CameraCorner.offers(duo: false, island: duoEnvironment.island) {
                    let ends = cornerEnds(geo, hidden: hidden, cover: cover, largerKeyboard: largerKeyboard)
                    CameraCornerLayer(battery: client.macBattery, front: !overlayShown && tour == nil && !settingsOpen,
                                      bottom: ends.bottom, freeTo: ends.freeTo, fullScreen: hidden,
                                      safe: duoEnvironment.island?.edge == .trailing ? insets.right : insets.left, foot: insets.bottom,
                                      pictureTop: layout == .phone ? ends.pictureTop : nil)
                }
                // The swipe in from the left bezel, while it drags: the interface as it will be, coming in
                // with the finger over the hidden picture, which shows through its picture's pane.
                if hidden, let progress = reveal {
                    revealPreview(progress, size: geo.size, posture: posed, insets: insets, cover: cover)
                }
                // The touch controller (TouchPadLayer; off unless turned on): over the layouts and the swipe in's preview,
                // so it stands still while the controls come and go around it.
                touchPad(controller, hidden: hidden, sideways: layout == .landscape)
                // Settings › Full Screen hid nothing: why, on the hint's card in the middle of the picture (`refuseHide`).
                if !hidden, let refusedLine {
                    let panel = tourTargets[.stream] ?? room
                    FullScreenHint(refused: refusedLine)
                        .padding(.horizontal, 18)
                        .frame(width: panel.width)
                        .position(x: panel.midX, y: panel.midY)
                        .transition(.opacity.lettingGo)
                }
                // The hint, the first few times the interface hides: how to bring it back, by the left edge.
                if hidden, hintShown {
                    FullScreenHint()
                        .padding(.leading, room.minX + 18)
                        .padding(.trailing, 18)
                        .frame(width: geo.size.width, alignment: .leading)
                        .position(x: geo.size.width / 2, y: room.midY)
                        .transition(.opacity.lettingGo)
                }
                // The chips' corner (docs/clipboard-plan.md; FileChip, docs/files-plan.md §10;
                // #284): siblings after the layouts, so their buttons take their touches
                // over the stream's UIKit input view, and nothing else does (the frame around them is empty). Near
                // the bar, off the link's line, inside the stream panel's corner; never while something is open over
                // the stream. One of three at a time, as before: the files' chip (files first: the overview's §2.3),
                // else a recording's note (#284; the clipboard's chip waits while it shows), else the clipboard's chip
                // or its note. Nothing here says that the camera or the microphone is live: iOS's own dots do,
                // which it shows with the status bar hidden too (docs/steps/2026-12-23-row-toggles.md).
                if fileChipShows || recordingNoteShows || clipboardChipShows, let panel = tourTargets[.stream] {
                    chipCorner(panel: panel, landscape: layout == .landscape)
                        .transition(.opacity.lettingGo)
                }
                // The Unlock button at a locked Mac (docs/unlock-biometric-plan.md): by itself while it offers (a password
                // kept for this Mac, a paired session over TLS to the saved Mac, its own locked screen, a Mac that types
                // it), in the stream's pane where it covers neither the lock screen's clock, its password field nor the
                // key row (UnlockPolicy.buttonTop: the letterbox above the picture, else between the clock and the
                // field), below the link's line when it shows. The files' chip, a recording's note and the clipboard's
                // chip wait meanwhile. Face ID starts only from its tap.
                if fileChipAllowed, unlockOffered, let panel = tourTargets[.stream] {
                    // Below the line: 76 clears its two lines; the off-console view's and the blind lock's take three (a
                    // closed lid's lock screen on Sill's display, #533), so 96 then.
                    let clear: CGFloat = streamLine == nil ? 16 : streamLineLines > 2 ? 96 : 76
                    let picture = PictureFit.rect(in: CGRect(origin: .zero, size: panel.size), videoSize: client.videoSize, screenScale: screenScale)
                    UnlockButton(client: client, model: unlockModel)
                        .frame(maxWidth: max(0, panel.width - 32))
                        .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { unlockHeight = $0 }
                        .padding(.top, UnlockPolicy.buttonTop(pane: panel.size, picture: picture, clear: clear, height: unlockHeight))
                        .frame(width: panel.width, height: panel.height, alignment: .top)
                        .position(x: panel.midX, y: panel.midY)
                        .transition(.opacity.lettingGo)
                }
                // Send Audio turned off for every device, not from here (SoundKey.tellsOff): said over the picture for a moment, below
                // the link's line, the recording's light and the chips' corner; the Unlock button has this place at a locked Mac.
                // A key of the row that the Mac did itself, or could not (KeyRowMac.Notice), has the same place, before it.
                if client.keyNotice != nil || client.soundOffNotice, linkLineAllowed, !unlockOffered, let panel = tourTargets[.stream] {
                    NoticeLine(symbol: client.keyNotice?.symbol ?? SoundKey.symbol(.off), text: client.keyNotice?.text ?? SoundKey.Copy.offForAll,
                               top: streamLine == nil ? 52 : streamLineLines > 2 ? 96 : 76)
                        .frame(width: panel.width, height: panel.height)
                        .position(x: panel.midX, y: panel.midY)
                        .transition(.opacity.lettingGo)
                }
                // The Mac's encoder can't hold the rate in HDR (HDRNotice): what is wrong and three ways out, on the
                // trackpad where one shows, so the picture stays clear, else in the picture's corner; not while something is
                // open over the stream.
                if linkLineAllowed, let about = client.hdrNotice.shows, let state = client.settings.host, let fps = state.stream?.fps,
                   let place = tourTargets[.trackpad] ?? tourTargets[.stream] {
                    let onPad = tourTargets[.trackpad] != nil
                    HDRNoticeCard(mac: client.macName.isEmpty ? String(localized: "the Mac") : client.macName, rate: fps, about: about,
                                  levers: HDRLever.offered(rate: fps, about: about, rates: client.frameRates, captureScale: state.settings.captureScale, paired: state.takesVirtualDesktop),
                                  choose: { client.changeSettings($0.change); client.hdrNotice.close() },
                                  close: { withAnimation(.easeOut(duration: 0.2)) { client.hdrNotice.close() } })
                        .frame(maxWidth: onPad ? HDRNoticeCard.widest : HDRNoticeCard.inPicture)
                        .padding(onPad ? 4 : 24)
                        .frame(width: place.width, height: place.height, alignment: onPad ? .bottom : .bottomTrailing)
                        .position(x: place.midX, y: place.midY)
                        // It has buttons: while it fades out it takes no touch (SettingsPager's `lettingGo`, full-rate's rule).
                        .transition(.opacity.lettingGo)
                }
                setupKept
                // Stats for Nerds (docs/stats-plan.md): a sibling after the layouts and the chips, so its own taps reach it over
                // the stream's UIKit input view and nothing beside it is taken; under Settings, the tour and the pairing
                // overlay, and away while the Apps list is open, which lies over the picture too (StatsForNerds.draws). In
                // the picture's area inside the safe area, at the first corner clear of what it keeps off, never across the
                // Duo's fold (the book pose's band down the middle).
                if StatsForNerds.draws(switchOn: Self.statsShown(statsSwitch), appsListOpen: drawerOpen), let panel = tourTargets[.stream] {
                    StatsOverlay(sampler: statsSampler,
                                 area: panel.intersection(Self.safeRect(size: geo.size, insets: insets, hidden: hidden)),
                                 keepOff: statsKeepOff + [keyboardToggleFrame, posture.info(in: geo.size).band].compactMap { $0 })
                        .transition(.opacity.lettingGo)
                }
                // Settings (docs/settings-pane-plan.md): a whole-screen pane over everything above, a sibling after
                // the layouts so it takes every touch over the stream's UIKit input view, as the pairing overlay
                // does. The layouts stay as they are under it (no viewport changes, the picture keeps decoding).
                // The tour and the pairing overlay close it before they come (its zIndex keeps it over them while
                // it slides away). Its bottom inset, the home indicator's, is the window's (`deviceInsets`): this
                // reader ignores the bottom edge and so reports none there (the review of #393: Disconnect sat
                // 16 pt from the edge, in the home indicator's 34).
                if settingsOpen {
                    HostSettingsPanel(client: client, close: { closeSettings(.done) }, pairThisDevice: openPairingOverlay,
                                      takeTour: takeTour, whatsNew: showWhatsNew, setUpAgain: setUpAgain, fullScreen: fullScreenRow, bottomInset: insets.bottom,
                                      startRow: settingsRow, offersTour: settingsOffer)
                        .environment(\.duoFold, posture.bentInfo(in: geo.size))     // a fold that is there (LaptopFlat)
                        .transition(settingsTransition(height: geo.size.height, topInset: insets.top))
                        .zIndex(1)
                }
                // The tour: a sibling above the layouts, as the pairing overlay is, and under it: an
                // outside link puts the tour aside until the overlay has closed.
                if let run = tour, !overlayShown {
                    // With Larger Picture no thumbnails: the bar card is about Apps, and the cards
                    // upright stand in the picture's whole room, the black under a short picture. The
                    // words follow what this Mac and this device have now (TourFeatures).
                    let features = withPinch(tourFeatures)
                    let copy = tourCopy(run, layout, keysOnItsSide: posture.onInnerDisplay,
                                        thumbnails: largerKeyboard == nil, features: features)
                    TourOverlay(run: run, copy: copy,
                                layout: layout, targets: tourTargets,
                                thumbnails: largerKeyboard == nil,
                                room: largerKeyboard.map { PhonePortraitLayout(size: geo.size, keyboard: $0).picture },
                                screen: geo.size, bottomInset: geo.safeAreaInsets.bottom, cover: cover, side: side,
                                next: tourNext, back: tourBack, skip: tourSkip, openSettings: tourOpenSettings)
                        .transition(.opacity.lettingGo)
                        #if DEBUG
                        // The console's line for the photo gates: each card's rows and what they looked at.
                        .onChange(of: Self.tourRowsLine(run, copy, features), initial: true) { _, line in print(line) }
                        #endif
                }
                setupLayer(bottomInset: insets.bottom)
                // A sibling in the same stack, not an `.overlay`: over the stream's UIKit input
                // view, only a sibling drawn after it received the touches (measured on the
                // simulator: an overlay's buttons were drawn but never tapped).
                if overlayShown {
                    PairingOverlay(client: client, scannerMode: scannerOverride ?? CodeScanner.currentMode,
                                   close: { withAnimation(.easeOut(duration: 0.2)) { pairingOverlay = false } })
                        .transition(.opacity.lettingGo)
                }
            }
            .coordinateSpace(.named(TourSpace.name))
            .environment(\.underSetup, setupAgain)
            .onPreferenceChange(TourTargetsKey.self) { tourTargets = $0 }
            .onPreferenceChange(TourKeyRowKey.self) { tourKeyRow = $0 }
            #if DEBUG
            // Every place the picture's panel is laid out at while Camera is tapped (`-SillCameraTapAt`), on the whole screen.
            .onChange(of: tourTargets[.stream].map { $0.offsetBy(dx: geo.frame(in: .global).minX, dy: geo.frame(in: .global).minY) }, initial: true) { _, now in
                if let now, UserDefaults.standard.string(forKey: "SillCameraTapAt") != nil {
                    print(String(format: "picture: %.3f s: the panel at %.1f,%.1f, %.1f×%.1f", ProcessInfo.processInfo.systemUptime,
                                 now.minX, now.minY, now.width, now.height))
                }
            }
            #endif
            .onPreferenceChange(KeyboardToggleFrameKey.self) { keyboardToggleFrame = $0 }
            .onPreferenceChange(StatsKeepOffKey.self) { statsKeepOff = $0 }
            // Stats for Nerds' switch: the figures start or stop with it, and the Mac is asked or told to stop.
            .onChange(of: Self.statsShown(statsSwitch), initial: true) { _, on in
                let kind = DuoLayout.phoneArrangement ? "iPhone" : "iPad"
                #if DEBUG
                if on, UserDefaults.standard.string(forKey: "SillLayout") != nil {
                    statsSampler.mock(deviceKind: kind, mac: UserDefaults.standard.string(forKey: "SillStatsMac"))
                    return
                }
                #endif
                statsSampler.run(on, client: client, deviceKind: kind)
                client.updateStatsAsk()
            }
            .onChange(of: layout, initial: true) { _, now in layoutChanged(to: now) }
            .onChange(of: hiddenRoom.size, initial: true) { _, size in hiddenRoomSize = size }
            // Where the picture goes as the controls are pushed away; on the Duo it goes there after them, as from Settings.
            .onChange(of: posture.hinge == .unknown ? hiddenRoom : nil, initial: true) { _, room in push.pictureRoom = room }
            .onChange(of: duo, initial: true) { _, now in panels.showing = now }
            // Full Screen on the Duo's cover: the space the Mac is told in place of the picture's own frame.
            .onChange(of: hidden ? coverRoom?.size ?? .zero : .zero, initial: true) { _, size in coverSpace = size }
            // The Duo's cover column, for a thumbnail's lights (drawn outside this reader).
            .onChange(of: cover, initial: true) { _, now in coverNow = now }
            // A thumbnail's lights hang from the strip, which Larger Picture's arrangement has none
            // of: when the arrangement changes under them (what streams changed, or a turn), they
            // close rather than wait, unseen, to come back with the strip.
            .onChange(of: largerKeyboard != nil) { _, _ in
                #if DEBUG
                if windowMenu != nil { print("lights: closed, the phone's arrangement changed under them") }
                #endif
                closeWindowMenu()
            }
            .background(TouchWatcher(watch: touches))
            // Full screen's edges on the window: the swipe in from the left edge and the pointer at the edge
            // while the interface is hidden (nothing while it shows), the shake, and whether the window covers
            // the screen.
            .background(fullScreenEdges)
            // The layouts and the overlays share this screen's space, and so its fold; the inner
            // display gives the picture the status bar's strip in every pose.
            .duoFold(posture, size: geo.size, screen: "stream screen")
            .environment(\.duoEnvironment, duoEnvironment.laidOut(posture, read: read))
            // DEBUG: what the cover's rules read on the device and decide from it ("duo: cover: stream screen: …").
            .duoCoverLog(DuoPosture.coverReport(geo, posture) + coverDecisions(geo, posture: posture, insets: insets,
                                                                               hidden: hidden, sideTop: sideTop),
                         screen: "stream screen", known: posture.hinge != .unknown)
            .duoStatusBar(posture, size: geo.size)
            #if DEBUG
            // What iOS shows of its dots by Sill's own word, and what makes way ("dots: …").
            .onChange(of: SystemDots.line(dot: dotShows, pill: pillShows, pose: read.pose(geo.size), barShows: !hidden), initial: true) { _, line in
                print(line)
            }
            #endif
            .modifier(FullScreenSystem(hidden: hidden))
            // Laptop Keyboard is the keyboard of the laptop pose, and of an iPad upright (LaptopScreen): nothing brings iOS's over it by itself. Not as Full Screen
            // has it, so that Full Screen's end, which puts a keyboard back, knows it already.
            .modifier(LaptopKeyboardPlace(overlay: overlay, folded: layout == .portrait && LaptopScreen.place(geo.size, fold: posed.info(in: geo.size)) != nil,
                                          controlsHidden: hidden, controller: TouchPadDebug.shows(client.touchPadShown),
                                          swipeAsks: { client.swipeAsksTextFocus = $0; client.updateTextFocusAsk() },
                                          note: { [weak client] in client?.noteForMac($0) }))
            // And of Sill's own text fields over this screen (OwnField): where its keys go then: over the keys' own place with
            // the Apps list, which lies over the picture, and down to the screen's foot with anything else.
            .modifier(OwnFieldPlace(screen: ownFieldScreen(geo, fold: layout == .portrait ? LaptopScreen.place(geo.size, fold: posed.info(in: geo.size)) : nil)))
            .environment(\.largerPictureOffered, offersLarger)
            // Whether the Mac takes a pinch, for every trackpad on this screen (TrackpadView: Pinch's Zoom on ‹Mac›).
            .environment(\.macTakesPinch, PinchRouting.macTakes(client.hostPinch))
            // And the function row's icons, for every key row on it (KeyRow: Function Keys).
            .environment(\.macTakesSpecialKeys, SpecialKey.macTakes(client.hostSpecialKeys))
            .environment(\.keyRowPlace, keyRowPlace)
            #if DEBUG
            // The console's line for the gates: what Larger Picture's rule made of the switch and of
            // what streams, on a phone held upright, each time one of them or the outcome changes.
            .onChange(of: layout == .phone ? largerPictureLine(largerKeyboard) : "", initial: true) { _, line in
                if !line.isEmpty { print(line) }
            }
            #endif
        }
        .background(Color.black)
        .overlayPreferenceValue(WindowMenuAnchorKey.self) { anchor in
            if let anchor, let id = windowMenu, let window = client.windows.first(where: { $0.id == id }) {
                WindowLightsMenu(anchor: anchor, window: window,
                                 command: { action in client.command(action, window: id); closeWindowMenu() },
                                 dismiss: closeWindowMenu,
                                 alwaysBelow: DuoLayout.drawsPhone, cover: coverNow)
                    // The Duo's cover upright: over the camera's column too, as the thumbnails are.
                    .ignoresSafeArea(.container, edges: coverNow != nil ? .trailing : [])
                    // It takes every tap on the screen, to close: not once it is told to go.
                    .transition(.opacity.lettingGo)
            }
        }
        .animation(.spring(duration: 0.25, bounce: 0.2), value: windowMenu)
        .onChange(of: client.pendingLink) { _, link in
            // An outside link while streaming: the panel and the keyboard go first, as for Pair This iPad….
            if link != nil { openLinkOverlay() }
        }
        .onChange(of: scenePhase) { _, phase in
            // A gesture cut short by a scene change never ends: put the transient UI away.
            if phase != .active { scaleOpen = false; windowMenu = nil }
        }
        // One thing open at a time: the Aa ruler and a thumbnail's traffic lights put Settings away (both are
        // under the pane while it shows). (Opening Settings closes them, the drawer and the keyboard.)
        .onChange(of: scaleOpen) { _, open in if open { closeSettings(.bar) } }
        .onChange(of: windowMenu) { _, menu in if menu != nil { closeSettings(.bar) } }
        // Full screen takes the whole screen; otherwise the bottom alone, under the home indicator, as before.
        .ignoresSafeArea(edges: chromeHidden ? .all : .bottom)
        .modifier(DotLinger(live: dotLive, lingers: $dotLingers))
        .modifier(DotLinger(live: pillLive, lingers: $pillLingers))
        #if DEBUG
        .modifier(SlowMotion())
        #endif
        .onAppear {
            // Where the software keyboard is, from now on: the laptop pose's key row follows it (#215).
            _ = KeyboardFrameMonitor.shared
            // A click, a key, a pick, a menu item or a gesture from anywhere on this screen, before it
            // goes out: the input view sends what is still composed, then forgets what was typed, which
            // dictation and an input method may revise (#138).
            let proxy = overlay
            client.onCaretMayMove = { [weak proxy] in
                proxy?.caretMayHaveMoved()
                proxy?.textFields.personMoves()     // Word Suggestions forgets the word being tapped
            }
            // Keyboard for Text Fields: the Mac's text fields and the person's clicks, for the keyboard.
            client.onTextField = { [weak proxy] in proxy?.textFields.took($0) }
            proxy.textFields.took(client.textPlace)
            proxy.textFields.fullScreen = chromeHidden
            // A fresh connection starts on the Desktop (the client asks for it as soon as the host
            // reports nothing streaming), so the drawer stays closed until the user opens it.
            sendViewport()
            // A link that came in before this connection did waits here now.
            if client.pendingLink != nil { openLinkOverlay() }
            #if DEBUG
            runLaunchArguments()
            #endif
        }
        // Trackpad mode lies over the picture, so no pinch could undo a zoom made before it (#178).
        .onChange(of: touchModeRaw) { _, _ in zoom.reset(); client.nativeTouchChanged() }
        // Nor in Native Touch, where a pinch is the Mac's: the whole picture as the Mac's touchscreen comes.
        .onChange(of: client.nativeTouchActs) { _, acts in if acts { zoom.reset() } }
        .onChange(of: client.active) { _, source in
            // Another source, whoever picked it: the whole picture again (a new frame size of the same
            // source keeps the zoom where it is on the pane).
            zoom.reset()
            if source != .none { withAnimation(.easeOut(duration: 0.18)) { drawerOpen = false } }
            // Another source, whoever picked it: the Mac's caret is in another window (#138). A pick or a
            // launch from this device has let go of what was typed already, before it went out.
            overlay.caretMayHaveMoved()
            // The host sizes a window as it selects it, from the last viewport it has; this repeat
            // is for a host that restarted, or a window that was picked from the Mac's side.
            sendViewport()
        }
        .onChange(of: client.connected) { _, up in
            if up { sendViewport() }
        }
        // Who two fingers' pinch on the picture belongs to (PinchRouting): under Zoom on ‹Mac› the picture never
        // zooms, so nothing could undo a zoom made before; it is the whole picture again as the choice changes,
        // or as a Mac that takes the pinch comes or goes (the review of #261: a picture left stuck zoomed).
        .onChange(of: fingersPinch) { _, _ in zoom.reset() }
        // A hardware keyboard (docs/hardware-keyboard-plan.md §2): the input view takes the keyboard by
        // itself while one is attached and nothing open takes it, never as the person's own.
        .onReceive(HardwareKeyboardMonitor.shared.$attached) { overlay.update(attached: $0) }
        .onChange(of: keyboardTakers, initial: true) { _, takers in
            overlay.update(takers: takers)
            client.gamepadCovered = !takers.isEmpty      // game controllers go neutral under Settings, the tour… (GamepadPolicy)
        }
        // Rotation animates, and a Mac window resize restarts the stream, so let the size settle.
        // (While `coverSpace` is what the Mac is told, the picture's own frame says nothing: it moves for iOS's disc.)
        .onChange(of: panels.now) { _, _ in if coverSpace == .zero { sendViewport(after: 0.25) } }
        // The room with the controls hidden (a turn, a fold, a resized window): the Mac tells a turn from a tap by it.
        .onChange(of: hiddenRoomSize) { _, _ in sendViewport(after: 0.25) }
        .onChange(of: coverSpace) { _, _ in sendViewport(after: 0.25) }
        // Same wait for Aa: cycling from Off to 0.8× passes three sizes nobody wants the Mac to try.
        .onChange(of: textScale) { _, _ in sendViewport(after: 0.25) }
        // Hold to Lock Modifiers turned off (Settings): every lock on the key row is let go, as a tap on its
        // cap lets it go; a modifier only latched stays for its one use (ModifierLock.switchedOff, #268).
        .onChange(of: holdToLock) { _, on in
            if !on { (latched, locked) = ModifierLock.switchedOff(latched: latched, locked: locked) }
        }
        // Full screen: the interface comes back by itself whenever something needs it (FullScreenPolicy.mustShow).
        // Shake to Show Controls turned on or off (Settings): Shake to Undo follows while hidden.
        .onChange(of: shakeShowsControls) { _, _ in applyShakeToUndo() }
        .onChange(of: FullScreenPolicy.mustShow(fullScreenSituation)) { _, reason in
            if let reason, chrome != .shown { showChrome(by: reason.rawValue, person: false) }
        }
        // Start in Full Screen (#416): once, at the session's start, after what the tour owes; turned on during a
        // session, from the next one (FullScreenPolicy.Start).
        .onChange(of: startLook, initial: true) { _, look in
            if start.look(look), hideChrome(by: "Start in Full Screen") { start.hid() }
        }
        // The stream rate follows the panel (`StreamClient.wantedFPS`): re-send when Low Power Mode
        // toggles or the screen's mode changes. Both notifications can arrive off the main thread.
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: RunLoop.main)) { _ in
            sendViewport(after: 0.25)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIScreen.modeDidChangeNotification).receive(on: RunLoop.main)) { _ in
            sendViewport(after: 0.25)
        }
        // The move home uses the screen's rate, while VPN and internet routes also follow the local preference.
        .onChange(of: client.remoteRoute) { _, _ in sendViewport() }
        // This device's own Frame Rate too, everywhere (one `onChange` for both: the compiler gives up on a longer chain).
        .onChange(of: [ownFrameRate, highFrameRateAway ? 1 : 0]) { old, new in
            if old[0] != new[0] || client.remoteRoute?.capsFrameRateByDefault == true { sendViewport() }
        }
        // The link's line over the stream (§6.7): a report arriving or clearing, or the panel, the
        // drawer or the pairing overlay opening or closing over it.
        .onChange(of: linkReportLine, initial: true) { _, _ in updateLinkLine() }
        .onChange(of: linkLineAllowed) { _, _ in updateLinkLine() }
        // The off-console view (docs/off-console-plan.md): VoiceOver hears what the picture is, once, as it comes.
        .onChange(of: client.lockView) { _, on in if on { AccessibilityNotification.Announcement(LockedMac.viewLine).post() } }
        .onChange(of: blindLineShows) { _, on in if on { AccessibilityNotification.Announcement(LockedMac.blindLine).post() } }
        // The tour: the first picture starts its beat; an outside link puts it aside and back.
        .onChange(of: pictureReady, initial: true) { _, ready in if ready { pictureCame() } }
        // The bar's own controls used, by a tap or by VoiceOver, Switch Control, Voice Control or
        // Full Keyboard Access (none of which makes a touch): something happening, for its rule.
        .onChange(of: drawerOpen) { _, open in
            // Keyboard for Text Fields: a keyboard that came up by itself is no one's to keep. The list's search box has it
            // where it takes one (Keyboard When Apps Opens); else it goes. A defer, so it has the last word.
            defer {
                if open, overlay.textFields.rule.ours {
                    let searches = AppDrawer.searchesOnOpen(personsKeyboardUp: false, overlay: overlay, client: client)
                    drawerSearchPending = searches
                    if !searches { overlay.byItself(up: false) }
                }
            }
            client.noteAction()
            drawerSearchPending = open && AppDrawer.searchesOnOpen(personsKeyboardUp: keyboardShown, overlay: overlay, client: client)
        }
        .onChange(of: settingsOpen) { _, _ in client.noteAction() }
        .background(FilesOverStream(client: client))
        .modifier(SettingsCovers(client: client, open: settingsOpen, quickOpened: quickOpenShown))
        .modifier(UnlockFollows(client: client, model: unlockModel, settingsOpen: settingsOpen))
        .modifier(AaFollows(client: client, held: $aaHeld))
        .onChange(of: keyboardShown) { _, _ in client.noteAction() }
        .onChange(of: scaleOpen) { _, _ in client.noteAction() }
        .onChange(of: textScale) { _, _ in client.noteAction() }
        .onChange(of: tourCard, initial: true) { _, card in tourCardChanged(card) }
        .onChange(of: tourVoiceOver) { _, _ in carryTour(reason: "VoiceOver") }
        // The session is over: a decision still waiting out its beat must not land in the next
        // session's `client.tourSession`.
        .onDisappear {
            tourWait?.cancel()
            tourWait = nil
            // Shake to Undo back for the rest of the app, should this screen go while hidden.
            if shakeToUndoTurnedOff {
                UIApplication.shared.applicationSupportsShakeToEdit = true
                shakeToUndoTurnedOff = false
            }
        }
    }

    // MARK: The link's line

    /// What the Mac's report says for the line now: nil while the link keeps up.
    private var linkReportLine: String? {
        let host = client.settings.host
        return AwayCopy.streamLine(link: host?.link, away: host?.away, mac: client.macName.isEmpty ? String(localized: "the Mac") : client.macName,
                                   rateFromSwitch: client.rateFromSwitch)
    }

    /// Nothing open over the stream: the Settings panel (which has the callout), the drawer, the
    /// pairing overlay, the first-run tour (its dim and card; VoiceOver is on its card meanwhile).
    private var linkLineAllowed: Bool { !settingsOpen && !drawerOpen && !overlayShown && !tourOnScreen && !setupAgain }

    /// The clipboard's chip shows where the link's line may, and not over a thumbnail's lights or the
    /// Aa ruler either (the Settings panel has its own Paste), nor while the files' chip shows in its place.
    private var clipboardChipAllowed: Bool { fileChipAllowed && !unlockOffered && !FileChip.shows(client) }

    /// The Unlock button offers at a locked Mac (UnlockModel.offer): the chips in the corner wait meanwhile.
    private var unlockOffered: Bool { unlockModel.offer(client: client) != nil }

    /// The files' chip (FileChip): where the clipboard's may show (the Settings panel has the Files rows and
    /// their line).
    private var fileChipAllowed: Bool { linkLineAllowed && windowMenu == nil && !scaleOpen }

    /// The files' chip shows now (in the chips' corner, first), not while the Unlock button offers.
    private var fileChipShows: Bool { fileChipAllowed && !unlockOffered && FileChip.shows(client) }

    /// A recording's note shows now (#284), in the clipboard chip's place.
    private var recordingNoteShows: Bool { clipboardChipAllowed && client.recordingNote != nil }

    /// The clipboard's chip or its note shows now: not while a recording's note is in its place.
    private var clipboardChipShows: Bool {
        clipboardChipAllowed && !recordingNoteShows && (client.clipboardChip || client.clipboardNote != nil)
    }

    /// The chips' corner of the stream panel (ClipboardPolicy.chipCorner, ChipCorner.edge).
    private func chipCorner(panel: CGRect, landscape: Bool) -> some View {
        let corner = ClipboardPolicy.chipCorner(landscape: landscape, linkLineShown: streamLine != nil)
        // Never over the Keyboard toggle in the pane's other bottom corner (#215).
        let widest = corner == .bottomTrailing ? DuoPosture.clipboardChipMaxWidth(panel: panel, toggle: keyboardToggleFrame)
                                               : max(0, panel.width - 2 * ChipCorner.inset)
        let edge = ChipCorner.edge(width: panel.width, recording: client.recording.lit, landscape: landscape, linkLineShown: streamLine != nil)
        return cornerChip
            .frame(maxWidth: widest, alignment: .trailing)
            .padding(.horizontal, ChipCorner.inset)
            .padding(corner == .topTrailing ? .top : .bottom, edge)
            .frame(width: panel.width, height: panel.height, alignment: corner == .topTrailing ? .topTrailing : .bottomTrailing)
            .position(x: panel.midX, y: panel.midY)
    }

    /// The one chip in the corner now: a file's, else a recording's note, else the clipboard's or its note.
    @ViewBuilder private var cornerChip: some View {
        if fileChipShows {
            FileChip(client: client)
        } else if recordingNoteShows, let note = client.recordingNote {
            RecordingNoteView(note: note)
        } else if clipboardChipShows {
            ClipboardChip(client: client)
        }
    }

    /// The chip itself on screen, not its note in its place: its time runs only then.
    private var clipboardChipOnScreen: Bool {
        clipboardChipAllowed && client.clipboardChip && client.clipboardNote == nil && client.recordingNote == nil && tourTargets[.stream] != nil
    }

    /// Runs LinkLine on the report and what is open, says the line once a spell, and looks again at
    /// the linger's end.
    private func updateLinkLine() {
        if let words = linkLine.update(report: linkReportLine, allowed: linkLineAllowed, now: ProcessInfo.processInfo.systemUptime) {
            AccessibilityNotification.Announcement(words).post()
            #if DEBUG
            print("link: the stream's line “\(words)” (announced)")
            #endif
        }
        linkLineCheck?.cancel()
        linkLineCheck = nil
        guard let at = linkLine.recheckAt else { return }
        linkLineCheck = Task { @MainActor in
            try? await Task.sleep(for: .seconds(max(0.01, at - ProcessInfo.processInfo.systemUptime)))
            if !Task.isCancelled { updateLinkLine() }
        }
    }

    /// The line as it shows over the stream now, or nil.
    private var shownLinkLine: String? { linkLine.visible ? linkLine.text : nil }

    /// The line over the stream: the off-console view's while it lasts and nothing is open over the stream
    /// (LockedMac.viewLine; docs/off-console-plan.md), else the link's.
    private var streamLine: String? {
        if client.lockView { return linkLineAllowed ? LockedMac.viewLine : nil }
        if blindLineShows { return linkLineAllowed ? LockedMac.blindLine : nil }
        return shownLinkLine
    }
    /// The off-console view's line and the blind lock's take three lines at most, the link's two.
    private var streamLineLines: Int { client.lockView || blindLineShows ? 3 : 2 }
    /// The Mac's lock screen on Sill's own display with no real screen (LockedMac.blind), to a paired device alone
    /// (only its keys reach a locked screen): the password can be typed though its field may not show.
    private var blindLineShows: Bool { client.lockBlind && client.settings.host?.sessionPaired == true }

    // MARK: Viewport

    /// Tells the host the panel size and text scale, now or after `delay` seconds. A newer call
    /// replaces a pending one, so a burst of changes sends only the last. Nothing goes out until the
    /// panel has been measured, or while disconnected.
    private func sendViewport(after delay: Double = 0) {
        pendingViewport?.cancel()
        pendingViewport = Task { @MainActor in
            if delay > 0 {
                try? await Task.sleep(for: .seconds(delay))
                if Task.isCancelled { return }
            }
            let panel = coverSpace.width > 0 && coverSpace.height > 0 ? coverSpace : panels.now
            guard client.connected, panel.width > 0, panel.height > 0 else { return }
            let fps = client.askedFPS
            // The room with the controls hidden (phase 2b): none before the screen has measured one.
            let room = hiddenRoomSize.width > 0 && hiddenRoomSize.height > 0
                ? ViewportRoom(width: Double(hiddenRoomSize.width), height: Double(hiddenRoomSize.height)) : nil
            #if DEBUG
            print("viewport: \(Self.points(panel.width))×\(Self.points(panel.height)) pt, scale "
                  + (textScale.map { TextScaleControl.label($0) } ?? "off") + ", \(fps) fps"
                  + (room.map { ", room \(Self.points(CGFloat($0.width)))×\(Self.points(CGFloat($0.height))) pt" } ?? ""))
            #endif
            client.sendViewport(Viewport(width: Double(panel.width),
                                         height: Double(panel.height),
                                         scale: textScale,
                                         fps: fps,
                                         room: room))
        }
    }

    #if DEBUG
    /// A length for the console: whole points as whole numbers (within a hundredth: a scaled harness
    /// screen measures 693.99…), anything else to a tenth.
    private static func points(_ value: CGFloat) -> String {
        abs(value - value.rounded()) < 0.01 ? "\(Int(value.rounded()))" : String(format: "%.1f", value)
    }

    /// `larger picture: the switch on, the Desktop streams: the standard arrangement`, or `…, a window
    /// streams: Larger Picture above a 301 pt keyboard`, with `(held … while Settings is open)` while
    /// the panel holds it; nothing while the switch is off and nothing is held (the other gates'
    /// consoles stay as they were).
    private func largerPictureLine(_ keyboard: CGFloat?) -> String {
        guard largerPicture || largerPictureHeld != nil || keyboard != nil else { return "" }
        let streaming: String
        switch client.active {
        case .none: streaming = "nothing streams"
        case .desktop: streaming = "the Desktop streams"
        case .window: streaming = "a window streams"
        }
        var line = "larger picture: the switch " + (largerPicture ? "on" : "off") + ", " + streaming + ": "
        line += keyboard.map { "Larger Picture above a \(Self.points($0)) pt keyboard" } ?? "the standard arrangement"
        if let held = largerPictureHeld { line += " (held " + (held ? "on" : "off") + " while Settings is open)" }
        return line
    }

    /// The harness's arguments that act once the stream screen shows (ContentView's contract), once
    /// per launch. `-SillKeyboard 1` brings the software keyboard up for real in a live session (the
    /// mock only lights the button, from its init); `-SillKeyboardToggle <s>[,<s>…]` toggles it at
    /// those seconds as the Keyboard button does, a stand-in for a tap. In a live session (the
    /// normal app with `-SillConnect`, or `-SillLive 1`) `-SillDrawer 1`, `-SillSettings 1` and
    /// `-SillScaleOpen 1` (with `-SillScale`) open theirs 1.5 s in, once the Desktop has started
    /// (`-SillSettingsCloseAt <s>` closes the panel again s seconds in):
    /// its start closes a drawer opened before it, and the normal app has no harness to pass them
    /// in at the start.
    private func runLaunchArguments() {
        guard !Self.launchArgumentsRan else { return }
        Self.launchArgumentsRan = true
        let defaults = UserDefaults.standard
        let live = !client.mockDiscovery
        func after(_ seconds: Double, _ step: @escaping () -> Void) {
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: step)
        }
        // `-SillRecordFor S` (#284): Start Recording 3 s in (as Record Sound says), then its count, stopped S s after
        // the light.
        let recordFor = defaults.double(forKey: "SillRecordFor")
        if recordFor > 0, live {
            after(3) { client.startRecording() }
            after(3 + Double(RecordingPolicy.countFrom) + recordFor) { client.stopRecording(.stop) }
        }
        if defaults.bool(forKey: "SillKeyboard"), live {
            after(0.5) {
                print("keyboard: -SillKeyboard 1, the input view takes first responder")
                overlay.setKeyboard(shown: true)
            }
        }
        overlay.textFields.runLaunchArgument()
        let times = (defaults.string(forKey: "SillKeyboardToggle") ?? "")
            .split(whereSeparator: { $0 == "," || $0 == " " }).compactMap { Double($0) }.filter { $0 >= 0 }
        for time in times {
            after(time) {
                print("keyboard: toggled at \(Self.points(CGFloat(time))) s, as the Keyboard button does (it was "
                      + (keyboardShown ? "up" : "down") + ")")
                closeSettings(.bar)
                overlay.toggleKeyboard()
            }
        }
        // `-SillTurnAt <s>[,<s>…]`: at each second the scene is asked for the other orientation (upright
        // or sideways, from the screen's shape then), a turn mid-session with no hand on the simulator
        // (an iPhone's; iPadOS's windowing refuses it, and says so); sideways the other way round with `-SillTurnTo left`.
        let turns = (defaults.string(forKey: "SillTurnAt") ?? "")
            .split(whereSeparator: { $0 == "," || $0 == " " }).compactMap { Double($0) }.filter { $0 >= 0 }
        for time in turns {
            after(time) {
                for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
                    let bounds = scene.keyWindow?.bounds ?? .zero
                    let mask: UIInterfaceOrientationMask = bounds.width > bounds.height ? .portrait
                        : defaults.string(forKey: "SillTurnTo") == "left" ? .landscapeLeft : .landscapeRight
                    print("turn: at \(Self.points(CGFloat(time))) s, asking for " + (mask == .portrait ? "portrait" : "landscape"))
                    scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { error in
                        print("turn: refused: \(error.localizedDescription)")
                    }
                }
            }
        }
        // `-SillAXDump <s>`: s seconds in, the screen's accessibility elements in the order the
        // accessibility tree hands them out (VoiceOver's order, without VoiceOver), labels and frames.
        let dump = defaults.double(forKey: "SillAXDump")
        if dump > 0 { after(dump) { Self.accessibilityDump() } }
        // `-SillAXAction '<label>|<action>'`: half a second after the dump, that element's custom action.
        if dump > 0, let spec = defaults.string(forKey: "SillAXAction") { after(dump + 0.5) { Self.accessibilityPerform(spec) } }
        // `-SillLargerPictureToggle <s>[,<s>…]`: Larger Picture switched at those seconds, as the
        // Settings panel's switch does (saved; without `-Sill.largerPicture`, which would hold it).
        let toggles = (defaults.string(forKey: "SillLargerPictureToggle") ?? "")
            .split(whereSeparator: { $0 == "," || $0 == " " }).compactMap { Double($0) }.filter { $0 >= 0 }
        for time in toggles {
            after(time) {
                largerPicture.toggle()
                print("harness: Larger Picture switched " + (largerPicture ? "on" : "off") + " at " + Self.points(CGFloat(time)) + " s"
                      + (largerPictureHeld != nil ? "; the Settings panel is open, so it applies when the panel closes" : ""))
            }
        }
        // `-SillZoom 'S@X,Y[; T S@X,Y …]'`: the picture's zoom for photos (StreamZoom): at T seconds (1
        // without one), one pinch step of factor S about that fraction of the picture's pane (its middle
        // without one), then the lift's settle, as two fingers would leave it: `2.5@0.3,0.4`, then
        // `3 0.1` for a pinch all the way out. In the mock too.
        for (time, factor, point) in Self.zoomSteps(defaults.string(forKey: "SillZoom") ?? "") {
            after(time) {
                var z = zoom.zoom
                let size = z.pane
                guard size.width > 0, size.height > 0 else { print("harness: -SillZoom: no picture pane yet"); return }
                let at = CGPoint(x: point.x * size.width, y: point.y * size.height)
                z.pinch(factor: factor, from: at, to: at, in: size)
                z.settle()
                zoom.set(z)
                print("harness: -SillZoom \(factor)@\(point.x),\(point.y): " + Self.zoomLine(z))
            }
        }
        // `-SillHitTest 'S x,y[; x,y …]'`: at S seconds, what UIKit's hit test finds at each point of the
        // window (its points), for the zoom's gate: a zoomed picture never under the bar's or the keys'
        // touches (StreamZoom; HEVCDisplayView takes none).
        let probe = (defaults.string(forKey: "SillHitTest") ?? "").split(separator: ";").map { $0.split(separator: " ").map(String.init) }
        if let first = probe.first, first.count == 2, let time = Double(first[0]) {
            let points = ([first[1]] + probe.dropFirst().compactMap { $0.first }).compactMap { item -> CGPoint? in
                let xy = item.split(separator: ",").compactMap { Double($0) }
                return xy.count == 2 ? CGPoint(x: xy[0], y: xy[1]) : nil
            }
            after(time) {
                guard let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first else { return }
                for point in points {
                    let hit = window.hitTest(point, with: nil)
                    print("harness: hit test at (\(Self.points(point.x)), \(Self.points(point.y))): "
                          + (hit.map { String(describing: type(of: $0)) } ?? "nothing") + ", the zoom " + Self.zoomLine(zoom.zoom))
                }
            }
        }
        // Full screen (FullScreenDebug; docs/full-screen-plan.md): hidden or shown at these seconds, as Settings ›
        // Full Screen and the swipe in do; a swipe in played; a shake.
        let fullScreen = FullScreenDebug.current
        for time in fullScreen.toggles {
            after(time) {
                print("harness: full screen toggled at " + Self.points(CGFloat(time)) + " s (the controls were " + (chrome == .shown ? "shown" : "hidden") + ")")
                if chrome == .shown { hideChrome(by: "the harness") } else { showChrome(by: "the harness") }
            }
        }
        func swipeIn(at time: Double) {
            // Its progress in five steps of 0.1, 30 ms apart, then its lift at a flick's speed.
            for step in 1...5 {
                after(time + Double(step) * 0.03) {
                    let width = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow?.bounds.width }.first ?? 1000
                    revealMoved(step == 1 ? .began : .changed, travel: width * 0.1 * CGFloat(step), speed: 0, width: width)
                }
            }
            after(time + 0.2) {
                let width = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow?.bounds.width }.first ?? 1000
                print("harness: a swipe in from the left edge played at " + Self.points(CGFloat(time)) + " s")
                revealMoved(.ended, travel: width * 0.5, speed: 600, width: width)
            }
        }
        fullScreen.swipes.forEach(swipeIn)
        // `--then=S:do=…` of Scripts/harness-photos.sh, in step with the folds it makes (HarnessDo).
        if !live {
            HarnessDo.listen { what in
                switch what {
                case .keyboard: closeSettings(.bar); overlay.toggleKeyboard()
                case .fullscreen: if chrome == .shown { hideChrome(by: "the harness") } else { showChrome(by: "the harness") }
                case .swipe: swipeIn(at: 0)
                }
            }
        }
        for time in fullScreen.takeBacks {
            // In 60 % of the width in six steps 30 ms apart, then lifted moving back at 1,500 pt/s: it springs back.
            for step in 1...6 {
                after(time + Double(step) * 0.03) {
                    let width = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow?.bounds.width }.first ?? 1000
                    revealMoved(step == 1 ? .began : .changed, travel: width * 0.1 * CGFloat(step), speed: 0, width: width)
                }
            }
            after(time + 0.25) {
                let width = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow?.bounds.width }.first ?? 1000
                print("harness: a swipe in taken back at " + Self.points(CGFloat(time)) + " s")
                revealMoved(.ended, travel: width * 0.6, speed: -1500, width: width)
            }
        }
        for time in fullScreen.shakes {
            after(time) {
                print("harness: a shake at " + Self.points(CGFloat(time)) + " s")
                let window = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
                NotificationCenter.default.post(name: .sillDeviceShaken, object: window)
            }
        }
        // `-SillDrawerOpenAt <s>`: the Apps list opened s seconds in as the Apps button opens it (the mock too; `-SillDrawer
        // 1` opens it from the start there), so a photo shows whether the keyboard comes with it (Keyboard When Apps Opens).
        if case let at = defaults.double(forKey: "SillDrawerOpenAt"), at > 0 {
            after(at) {
                print("harness: the Apps button tapped at " + Self.points(CGFloat(at)) + " s")
                withAnimation(.easeOut(duration: 0.18)) { drawerOpen = true }
            }
        }
        if fullScreen.startHidden, fullScreen.hint == .every { showHint() }
        // `-SillDrawerOpenAt <s>`: the Apps list opened s seconds in as the Apps button opens it, its motion and all (the
        // mock too; `-SillDrawer 1` opens it from the start there), so the harness can photograph its frames with
        // `-SillSlowMotion`.
        let drawerAt = defaults.double(forKey: "SillDrawerOpenAt")
        if drawerAt > 0 {
            after(drawerAt) {
                print("harness: the Apps button tapped at " + Self.points(CGFloat(drawerAt)) + " s")
                closeSettings(.bar)
                withAnimation(.easeOut(duration: 0.18)) { drawerOpen = true }
            }
        }
        // `-SillSetupOver 1`: Set Up Sill Again over this screen, as its row in Settings runs it, at `-SillSetup`'s page.
        if SetupHarness.overStream { after(1) { print("harness: Set Up Sill Again over the stream"); showSetup(true) } }
        // `-SillSettingsToggleAt <s>[,<s>…]`: Settings opened or closed at those seconds as its button does, its motion and all
        // (the mock too, where `-SillSettings 1` has it open from the start), so a photo can catch it opening, and show where
        // it stands opened again.
        for time in (defaults.string(forKey: "SillSettingsToggleAt") ?? "").split(separator: ",").compactMap({ Double($0) }) {
            after(time) {
                print("harness: the Settings button tapped at " + Self.points(CGFloat(time)) + " s")
                setSettings(!settingsOpen)
            }
        }
        // `-SillCameraTapAt <s>[,<s>…]`: the mock's Share Camera turned on or off at those seconds as the key row's Camera turns
        // it, the mock's capture with it (nothing captures), so a photo can catch the row and the picture as
        // they change (`-SillSlowMotion`). With `-Sill.shareCamera 1` it is on from the start.
        for time in live ? [] : (defaults.string(forKey: "SillCameraTapAt") ?? "").split(separator: ",").compactMap({ Double($0) }) {
            after(time) {
                let on = !client.sharesCamera
                print("harness: Camera tapped \(on ? "on" : "off") at " + Self.points(CGFloat(time)) + " s")
                // A launch argument's value would win over the switch's own from here on.
                var arguments = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
                arguments[StreamClient.shareCameraKey] = nil
                defaults.removeVolatileDomain(forName: UserDefaults.argumentDomain)
                defaults.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)
                client.shareCamera(on)
                client.cameraLook = CameraLook(offering: on, capturing: on)
            }
        }
        // `-SillSoundOffAt <s>`: the mock Mac turns Send Audio off then, as another device or the Mac's menu would (SoundKey.tellsOff:
        // the line over the picture); `-SillSoundTapAt <s>[,<s>…]`: the key row's Sound tapped then.
        let soundOffAt = defaults.double(forKey: "SillSoundOffAt")
        if !live, soundOffAt > 0 {
            after(soundOffAt) {
                guard var state = client.settings.host else { return }
                state.settings.sendAudio = false
                client.receiveSettings(state)
            }
        }
        for time in live ? [] : (defaults.string(forKey: "SillSoundTapAt") ?? "").split(separator: ",").compactMap({ Double($0) }) {
            after(time) {
                print("harness: Sound tapped at " + Self.points(CGFloat(time)) + " s")
                ShareKeys(client, openSettingsAt: { openSettings(at: $0) }).tap(.sound)
            }
        }
        // `-SillSoundMenuAt <s>`: the menu of the key row's Sound opened then, as press and hold opens it (SoundMenuHarness).
        let soundMenuAt = defaults.double(forKey: "SillSoundMenuAt")
        if !live, soundMenuAt > 0 { after(soundMenuAt) { SoundMenuHarness.open() } }
        // `-SillActiveAt '<s> <desktop|none|window ID>[; …]'`: what the mock streams changes at those seconds, as the Mac's
        // window list would say (Hide Aa When It Can’t Be Used, AaButton: the bar as the button goes and comes).
        for step in (defaults.string(forKey: "SillActiveAt") ?? "").split(separator: ";") {
            let parts = step.split(separator: " ")
            let source: StreamSource? = parts.count != 2 ? nil : parts[1] == "desktop" ? .desktop : parts[1] == "none" ? StreamSource.none
                : UInt32(parts[1]).map { .window($0) }
            guard parts.count == 2, let at = Double(parts[0]), let source, defaults.string(forKey: "SillLayout") != nil, !defaults.bool(forKey: "SillLive") else {
                print("harness: -SillActiveAt: “\(step.trimmingCharacters(in: .whitespaces))” is not “<s> <desktop|none|window ID>” in the mock; skipped")
                continue
            }
            after(at) { print("harness: \(parts[1]) streams"); client.active = source }
        }
        guard live else { return }
        client.runSoundArguments()
        // `-SillDesktopTapAt <s>[,<s>…]` (live): the Desktop button tapped at those seconds, as a finger does
        // (StreamClient.tapDesktop: with the Desktop streaming on a Mac of two stops or more, the next stop), so
        // a gate can show that full screen keeps the stop the Desktop is on (docs/full-screen-plan.md).
        for time in (defaults.string(forKey: "SillDesktopTapAt") ?? "").split(separator: ",").compactMap({ Double($0) }) {
            after(time) {
                print("harness: the Desktop button tapped at " + Self.points(CGFloat(time)) + " s (it read \"" + client.desktopButton.label + "\")")
                client.tapDesktop()
            }
        }
        if defaults.bool(forKey: "SillDrawer") {
            after(1.5) { print("harness: the drawer opened"); withAnimation(.easeOut(duration: 0.18)) { drawerOpen = true } }
        }
        if defaults.bool(forKey: "SillSettings") {
            after(1.5) { print("harness: the Settings panel opened"); openSettings() }
            // `-SillSettingsCloseAt <s>`: closed again s seconds in, as Done does (the clipboard's chip
            // waiting under it, then showing: docs/clipboard-plan.md).
            let closeAt = defaults.double(forKey: "SillSettingsCloseAt")
            if closeAt > 1.5 { after(closeAt) { print("harness: the Settings panel closed"); closeSettings(.harness) } }
        }
        if defaults.bool(forKey: "SillScaleOpen") {
            after(1.5) {
                let scale = defaults.double(forKey: "SillScale")
                if scale > 0 { textScale = TextScale.scale(at: scale) }     // 0.25 is Off's place: no scale
                // Aa sizes a window: over the Desktop, or nothing, its ruler does not open (TextScale.selectable).
                guard client.textScaleSelectable else {
                    print("harness: the Aa ruler stays closed: Aa is for a window, and none streams")
                    return
                }
                print("harness: the Aa ruler opened")
                scaleOpen = true
            }
        }
        // `-SillScaleScript '<s> <scale|off>[; …]'`: Aa's value set s seconds in, as the ruler's release
        // sets it, whatever streams (a synthetic host streams only the Desktop, over which Aa is dimmed):
        // the viewport it sends (the console's `viewport: …` line), and the host's `win.fitOff` for a
        // scale then Off (issue #179). A test hook: the bars never send a scale while Aa is dimmed.
        for step in (defaults.string(forKey: "SillScaleScript") ?? "").split(separator: ";") {
            let parts = step.split(separator: " ")
            let time = parts.count == 2 ? Double(parts[0]) : nil
            let off = parts.count == 2 && parts[1].lowercased() == "off"
            let scale = parts.count == 2 ? Double(parts[1]).map { TextScale.snap($0, offered: false) } : nil
            guard let time, time >= 0, off || scale != nil else {
                print("harness: -SillScaleScript: “\(step.trimmingCharacters(in: .whitespaces))” is not “<s> <scale|off>”; skipped")
                continue
            }
            after(time) {
                print("harness: Aa set to " + (off ? "Off" : TextScale.title(at: scale!)) + " at " + Self.points(CGFloat(time)) + " s")
                textScale = off ? nil : scale
            }
        }
        // `-SillSmoothingAt '<s> <level>[; <s> <level>…]'`: Picture Smoothing set at those seconds (automatic,
        // none, low, medium, high), as its row in Settings sets it (PictureSmoothing.store).
        for step in (defaults.string(forKey: "SillSmoothingAt") ?? "").split(separator: ";") {
            let parts = step.split(separator: " ")
            guard parts.count == 2, let at = Double(parts[0]), let level = PictureSmoothing(rawValue: String(parts[1])) else {
                print("harness: -SillSmoothingAt: “\(step.trimmingCharacters(in: .whitespaces))” is not “<s> <level>”; skipped")
                continue
            }
            after(at) {
                print("harness: Picture Smoothing \(level.title) at \(at) s")
                PictureSmoothing.store(level)
            }
        }
    }
    private static var launchArgumentsRan = false

    /// `-SillZoom`'s steps: (seconds, factor, the fraction of the pane); none for what does not read.
    static func zoomSteps(_ text: String) -> [(Double, CGFloat, CGPoint)] {
        text.split(separator: ";").compactMap { item in
            let words = item.split(separator: " ", omittingEmptySubsequences: true)
            guard words.count == 1 || words.count == 2 else { return nil }
            let time = words.count == 2 ? Double(words[0]) : 1
            let parts = words[words.count - 1].split(separator: "@")
            guard let time, time >= 0, let factor = Double(parts[0]), factor > 0, parts.count <= 2 else { return nil }
            let xy = parts.count == 2 ? parts[1].split(separator: ",").compactMap { Double($0) } : [0.5, 0.5]
            guard xy.count == 2 else { return nil }
            return (time, CGFloat(factor), CGPoint(x: xy[0], y: xy[1]))
        }
    }

    /// "2.50×, offset (125.0, 60.0) in a 1000×650 pt pane", for the console.
    static func zoomLine(_ z: StreamZoom) -> String {
        String(format: "%.2f×, offset (%.1f, %.1f) in a %@×%@ pt pane", z.scale, z.offset.width, z.offset.height,
               points(z.pane.width), points(z.pane.height))
    }

    /// `-SillAXDump`: walks the key window as an assistive technology does (an element, else its
    /// `accessibilityElements`, else its element count, else its subviews) and prints one line per
    /// element: "ax: 1 Apps (14,454 76×50)".
    static func accessibilityDump() {
        guard let elements = accessibilityElementsInOrder() else { print("ax: no key window"); return }
        for (i, element) in elements.enumerated() {
            let f = element.accessibilityFrame
            let label = element.accessibilityLabel ?? element.accessibilityValue ?? "(no label)"
            // What VoiceOver says after the name: the value, the hint, dimmed and adjustable (Aa's
            // Off and its dimmed state over the Desktop, issue #179); and its actions (the version's Copy).
            var said: [String] = []
            if element.accessibilityLabel != nil, let value = element.accessibilityValue, !value.isEmpty { said.append("value “\(value)”") }
            if let hint = element.accessibilityHint, !hint.isEmpty { said.append("hint “\(hint)”") }
            if element.accessibilityTraits.contains(.notEnabled) { said.append("dimmed") }
            if element.accessibilityTraits.contains(.adjustable) { said.append("adjustable") }
            if let actions = element.accessibilityCustomActions, !actions.isEmpty {
                said.append("actions " + actions.map { "“\($0.name)”" }.joined(separator: ", "))
            }
            print("ax: \(i + 1) \(label) (\(Int(f.minX)),\(Int(f.minY)) \(Int(f.width))×\(Int(f.height)))"
                  + (said.isEmpty ? "" : ": " + said.joined(separator: ", ")))
        }
    }

    /// The key window's accessibility elements in the order the tree hands them out.
    private static func accessibilityElementsInOrder() -> [NSObject]? {
        guard let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first else { return nil }
        var elements: [NSObject] = []
        var seen = Set<ObjectIdentifier>()
        func visit(_ object: Any, _ depth: Int) {
            guard depth < 60, seen.count < 5000, let element = object as? NSObject, !element.accessibilityElementsHidden,
                  seen.insert(ObjectIdentifier(element)).inserted else { return }
            if element.isAccessibilityElement { elements.append(element); return }
            if let children = element.accessibilityElements, !children.isEmpty {
                children.forEach { visit($0, depth + 1) }
                return
            }
            let count = element.accessibilityElementCount()
            if count != NSNotFound, count > 0 {
                (0..<count).forEach { if let child = element.accessibilityElement(at: $0) { visit(child, depth + 1) } }
                return
            }
            if let view = element as? UIView {
                view.subviews.filter { !$0.isHidden && $0.alpha > 0 }.forEach { visit($0, depth + 1) }
            }
        }
        visit(window, 0)
        return elements
    }

    /// `-SillAXAction '<label>|<action>'`: performs the custom action of that name on the first element
    /// whose label begins with that label, as VoiceOver's actions rotor does, and says what the
    /// clipboard holds after it (the version's Copy: docs/version-label-plan.md).
    static func accessibilityPerform(_ spec: String) {
        let parts = spec.split(separator: "|", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { print("ax: -SillAXAction wants '<label>|<action>'"); return }
        guard let element = accessibilityElementsInOrder()?.first(where: { ($0.accessibilityLabel ?? "").hasPrefix(parts[0]) }) else {
            print("ax: no element whose label begins “\(parts[0])”"); return
        }
        guard let action = element.accessibilityCustomActions?.first(where: { $0.name == parts[1] }) else {
            print("ax: “\(element.accessibilityLabel ?? "")” has no action “\(parts[1])”"); return
        }
        let done: Bool
        if let handler = action.actionHandler { done = handler(action) }
        else if let target = action.target as? NSObject { _ = target.perform(action.selector, with: action); done = true }
        else { done = false }
        print("ax: performed “\(action.name)” on “\(element.accessibilityLabel ?? "")”: \(done); the clipboard holds "
              + (UIPasteboard.general.string.map { "“\($0)”" } ?? "no text"))
    }
    #endif

    private func closeWindowMenu() { windowMenu = nil }

    /// Pair This iPad…, or an outside link waiting for its confirmation.
    private var overlayShown: Bool { pairingOverlay || client.pendingLink != nil }

    /// Who two fingers' pinch on the picture belongs to now: the picture's zoom, or the Mac's own pinch under
    /// Zoom on ‹Mac› for a Mac that takes it (PinchRouting).
    private var fingersPinch: PinchRouting.Owner {
        PinchRouting.owner(.fingers, zoomOnMac: pinchZoomsMac, macTakesPinch: PinchRouting.macTakes(client.hostPinch))
    }

    /// The tour's features with Pinch and Rotate on ‹Mac› as fingers have them now (TourFeatures.pinchOnMac): the
    /// picture's card says what a pinch does.
    private func withPinch(_ features: TourFeatures) -> TourFeatures {
        var f = features
        f.pinchOnMac = fingersPinch == .mac
        f.rotateOnMac = PinchRouting.turns(.fingers, zoomOnMac: pinchZoomsMac, rotate: rotateOnMac,
                                           macTakesPinch: PinchRouting.macTakes(client.hostPinch))
        return f
    }

    /// What is open over the stream that takes the keyboard for itself or must keep keys from the Mac
    /// (HardwareKeyboardPolicy.Taker): while any is, a hardware keyboard's hold lets go, and it comes
    /// back when the last closes.
    private var keyboardTakers: Set<HardwareKeyboardPolicy.Taker> {
        var takers: Set<HardwareKeyboardPolicy.Taker> = []
        if settingsOpen { takers.insert(.settings) }
        if overlayShown { takers.insert(.pairing) }
        if tour != nil || setupAgain { takers.insert(.tour) }
        if drawerOpen { takers.insert(.drawer) }
        if menusOpen { takers.insert(.menus) }
        if client.filesUp { takers.insert(.files) }
        return takers
    }

    /// What this screen says of Laptop Keyboard for Sill's own text fields (OwnFieldPlace): `fold`, the bend it stands under, or
    /// where an iPad's would be.
    private func ownFieldScreen(_ geo: GeometryProxy, fold: CGRect?) -> OwnFieldBoard.Screen {
        let takes = LaptopKeyboard.Situation(switchOn: laptopKeyboardOn, folded: fold != nil, hardwareKeyboard: hardwareKeyboards.attached,
                                             controller: TouchPadDebug.shows(client.touchPadShown)).takesPlace
        guard takes, let fold else { return OwnFieldBoard.Screen() }
        let macTakes = SpecialKey.macTakes(client.hostSpecialKeys), sizes = PortraitMetrics.regular
        return OwnFieldBoard.Screen(
            place: OwnField.Place(screen: geo.frame(in: .global), fold: fold, sides: sizes.padSide, below: sizes.rowGap + sizes.padBottom,
                                  strip: creaseStripOn, trial: .now,
                                  keysOnly: keyboardTakers.subtracting([.drawer]).isEmpty),
            legends: LaptopKeyboard.Legends(mac: client.hostKeyLegends),
            functionTap: FunctionKey.presses(macTakes: macTakes, standard: UserDefaults.standard.bool(forKey: FunctionKey.standardKey)).tap,
            macTakesSpecialKeys: macTakes)
    }

    /// Pair This iPad…: the panel and the keyboard are put away first, so no key reaches the Mac
    /// while the code is typed, then the overlay covers the stream. What an earlier pairing left
    /// (a "Paired with…" whose fade never ran, an error) goes first: the overlay would show it,
    /// and a stale "Paired" closed it after a second.
    private func openPairingOverlay() {
        putAwayForOverlay()
        client.cancelPairing()
        withAnimation(.easeOut(duration: 0.2)) { pairingOverlay = true }
    }

    /// An outside link to confirm over the stream. The overlay is held open, not shown only while
    /// the link waits: Pair clears the link, and the overlay went with it, before "Pairing with…",
    /// any error or "Paired with…" could show. A pairing still running is left alone; one that
    /// ended earlier leaves nothing behind.
    private func openLinkOverlay() {
        putAwayForOverlay()
        if !pairingOverlay {
            switch client.pairing {
            case .working, .idle: break
            case .failed, .paired: client.pairing = .idle
            }
        }
        withAnimation(.easeOut(duration: 0.2)) { pairingOverlay = true }
    }

    private func putAwayForOverlay() {
        closeSettings(.overlay)
        // A link from outside, or a tour, ends the setup as Not Now does.
        if setupAgain { showSetup(false) }
        withAnimation(.easeOut(duration: 0.18)) { drawerOpen = false }
        windowMenu = nil
        scaleOpen = false
        overlay.setKeyboard(shown: false)
    }

    /// Larger Picture in effect now (PhonePortraitLayout's rule): the switch, while a window streams.
    /// The Desktop, which Aa never resizes, and nothing streaming keep the standard arrangement.
    private var largerPictureNow: Bool {
        PhonePortraitLayout.largerPicture(switchOn: largerPicture, streaming: .init(client.active))
    }

    /// Opens Settings, the whole-screen pane (docs/settings-pane-plan.md): the drawer, the traffic lights and
    /// the Aa ruler go, and the keyboard goes down: with the overlay not first responder no hardware key
    /// reaches the Mac, and Esc (or ⌘.) reaches the pane's Done instead. It comes up from the bottom edge (a
    /// fade under Reduce Motion). While it is open the arrangement under it keeps the Larger Picture it opened
    /// with (`largerPictureHeld`): a change of the switch, or of what streams, applies as it closes, so the
    /// layouts under the pane never change, and no viewport goes to the Mac, while it shows.
    /// `row`: opened at that row, on its menu's page (the key row's Mic and Camera, where iOS refuses them: ShareKeys).
    private func openSettings(at row: SettingsMenus.Row? = nil) {
        guard !settingsOpen else { return }
        #if DEBUG
        Moves.step("tap")
        defer { Moves.step("told") }
        #endif
        settingsRow = row
        settingsOffer = SettingsTourStore.offers(client, firstScreen: row == nil)
        if settingsOffer { SettingsPlaceKeeper.first(of: client).startOver() }
        withAnimation(.easeOut(duration: 0.18)) { drawerOpen = false }
        windowMenu = nil
        scaleOpen = false
        keyboardBeforeSettings = keyboardShown
        overlay.setKeyboard(shown: false)
        #if DEBUG
        Moves.step("keyboard down")
        #endif
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .settingsMove) {
            settingsOpen = true
            largerPictureHeld = largerPictureNow
        }
    }

    /// Closes Settings for `why` (SettingsPane.Close): back to the stream screen (Done, Esc, ⌘., the VoiceOver
    /// escape gesture, the harness), the keyboard comes back if the pane took it down and VoiceOver reads the
    /// screen afresh once the pane has gone; otherwise what comes next decides about the keyboard (the pairing
    /// overlay, the tour, full screen, a bar's control). It goes down to the bottom edge.
    private func closeSettings(_ why: SettingsPane.Close) {
        guard settingsOpen else { return }
        #if DEBUG
        Moves.step("tap")
        #endif
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .easeInOut(duration: SettingsPane.closeSeconds)) {
            settingsOpen = false
            largerPictureHeld = nil
        } completion: {
            if why.backToStream, !settingsOpen { AccessibilityNotification.ScreenChanged().post() }
        }
        #if DEBUG
        Moves.step("told")
        #endif
        if why.backToStream, keyboardBeforeSettings { overlay.setKeyboard(shown: true) }
        #if DEBUG
        Moves.step("keyboard up")
        #endif
        keyboardBeforeSettings = false
    }

    /// A widget or the Control Center button asked for something on the Mac that streams here: what was left open over the
    /// picture goes, so what was asked for is what shows.
    private func quickOpenShown() {
        closeSettings(.done)
        windowMenu = nil
        scaleOpen = false
        withAnimation(.easeOut(duration: 0.18)) { drawerOpen = false }
    }

    /// The bars' way to Settings (TopBar, PortraitStreamScreen): open, or close; `restoreKeyboard` false from
    /// the Apps and Keyboard buttons, which decide about the keyboard themselves (a bar's control), true from
    /// the Settings button (the person's own close; under the pane, as are they).
    private func setSettings(_ open: Bool, restoreKeyboard: Bool = true) {
        if open { openSettings() } else { closeSettings(restoreKeyboard ? .done : .bar) }
    }

    /// `then`, once Settings, closed for `why`, has gone, when what follows waits for it (SettingsPane.Close's
    /// `waitsForClose`: the tour, full screen), and only if the session is still the one it closed in.
    private func afterSettings(_ why: SettingsPane.Close, _ then: @escaping @MainActor () -> Void) {
        guard why.waitsForClose else { then(); return }
        let mark = client.sessionBeganAt
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(SettingsPane.closeSeconds))
            guard sameSession(mark) else { return }         // the session ended meanwhile
            then()
        }
    }

    /// The Menus pull-down opened: the drawer, a thumbnail's lights and the Settings panel go, one
    /// thing open at a time; the keyboard stays as it is (the plan's §7.5). The panel had taken it
    /// down, so it comes back, but only when the pull-down goes: raised now, the software keyboard
    /// would come up, and key focus move, under the open menu.
    private func menusOpened() {
        keyboardAfterMenus = settingsOpen && keyboardBeforeSettings
        #if DEBUG
        if settingsOpen { print("menus: the pull-down opened over the Settings panel, which closes; the keyboard " + (keyboardAfterMenus ? "comes back when the pull-down goes" : "was down before it")) }
        #endif
        closeSettings(.bar)
        windowMenu = nil
        withAnimation(.easeOut(duration: 0.18)) { drawerOpen = false }
        menusOpen = true
    }

    private func menusClosed() {
        #if DEBUG
        if keyboardAfterMenus { print("menus: the pull-down went; the keyboard back up, as before the Settings panel") }
        #endif
        if keyboardAfterMenus { overlay.setKeyboard(shown: true) }
        keyboardAfterMenus = false
        menusOpen = false
    }

    // MARK: Full screen

    /// The interface is hidden (docs/full-screen-plan.md): the picture alone, in the screen's room.
    private var chromeHidden: Bool { chrome == .hidden }

    /// Full screen's edges on the window: the swipe in from the left edge and the pointer at the edge while the
    /// interface is hidden (while it shows nothing of full screen's listens), the shake, whether the window
    /// covers the screen, and its safe area.
    private var fullScreenEdges: FullScreenEdges {
        FullScreenEdges(
            hidden: chrome != .shown,
            onReveal: { state, travel, speed, width in revealMoved(state, travel: travel, speed: speed, width: width) },
            onDwell: { showChrome(by: "the pointer at the left edge") },
            onShake: {
                if FullScreenPolicy.shakeShows(chrome, switchOn: shakeShowsControls) {
                    showChrome(by: "a shake")
                } else if chrome != .shown {
                    #if DEBUG
                    print("full screen: a shake, and Shake to Show Controls is off: the controls stay hidden")
                    #endif
                }
            },
            onCoverage: { windowCovers($0) },
            onInsets: { e in
                let now = FullScreenPolicy.Insets(top: e.top, left: e.left, bottom: e.bottom, right: e.right)
                windowInsets = now
                if chrome == .shown { shownInsets = now }
            })
    }

    /// Whether the window covers the screen, as FullScreenEdges reads it at each layout. With the controls hidden a smaller
    /// one brings them back only once it has been so for FullScreenPolicy.windowBears: looked at again then.
    private func windowCovers(_ covers: Bool) {
        coverageLook?.cancel()
        coverageLook = nil
        let now = ProcessInfo.processInfo.systemUptime
        let since = covers ? nil : windowSmallerSince ?? now
        windowSmallerSince = since
        coversScreen = FullScreenPolicy.covers(smallerFor: since.map { now - $0 }, hidden: chrome != .shown)
        guard !covers, coversScreen else { return }
        coverageLook = Task { @MainActor in
            try? await Task.sleep(for: .seconds(FullScreenPolicy.windowBears))
            if !Task.isCancelled { windowCovers(false) }
        }
    }

    /// What FullScreenPolicy weighs: whether a hide may start, and the interface must come back by itself (the
    /// tour, a pairing, the link's line, the Mac's cover or off-console view, nothing streaming, the window no
    /// longer filling the screen).
    private var fullScreenSituation: FullScreenPolicy.Situation {
        FullScreenPolicy.Situation(coversScreen: coversScreen,
                                   streaming: client.active != .none,
                                   somethingOpen: settingsOpen || setupAgain || drawerOpen || menusOpen || windowMenu != nil || scaleOpen,
                                   tour: tour != nil,
                                   pairing: overlayShown,
                                   linkLine: linkReportLine != nil,
                                   lockCover: client.lockShade != nil,
                                   offConsoleView: client.lockView)
    }

    /// What Start in Full Screen goes by now (FullScreenPolicy.Start). The tour has decided once `considerTour` said so for
    /// this session, or where it never runs by itself (a Debug build without `-SillTourState`).
    private var startLook: FullScreenPolicy.Start.Look {
        let used = [client.lastInputAt, client.lastActionAt].compactMap { $0 }.max()
        return .init(switchOn: startInFullScreen, session: client.sessionBeganAt,
                     tourDecided: client.tourSession.decided || !tourStore.automatic,
                     used: used.flatMap { u in pictureAt.map { u > $0 } } ?? false, situation: fullScreenSituation)
    }

    /// Settings › Full Screen's row: dimmed while a hide could not start (nothing streams, the window does
    /// not fill the screen, something that would bring the controls straight back), and why under it; the panel
    /// itself is not counted, as the row closes it first.
    private var fullScreenRow: HostSettingsPanel.FullScreenRow {
        var s = fullScreenSituation
        s.somethingOpen = false
        return HostSettingsPanel.FullScreenRow(offered: FullScreenPolicy.hideAllowed(s),
                                               note: FullScreenPolicy.Copy.rowNote(FullScreenPolicy.mustShow(s), mac: macWords), hide: hideFromSettings)
    }

    /// The Mac by its name, for a sentence.
    private var macWords: String { client.macName.isEmpty ? String(localized: "your Mac") : client.macName }

    /// The iPhone Duo's cover held upright (DuoPosture.coverColumn): the camera's column at the screen's trailing
    /// edge, the window's safe area there, and how far down iOS keeps it, read from what it reports in this
    /// reader's space (DuoPosture.occlusions; the harness's stand-in). While the interface shows this reader keeps
    /// to the safe area and the column lies past its trailing edge; full screen it covers the display, the
    /// column its last points. Nil in every other pose and on every other device.
    private func coverColumn(_ geo: GeometryProxy, posture: DuoPosture, insets: FullScreenPolicy.Insets,
                             hidden: Bool) -> PhonePortraitLayout.Column? {
        let width = DuoPosture.coverColumn(posture.pose(geo.size), trailingInset: insets.right)
        guard width > 0, width < geo.size.width else { return nil }
        let x = hidden ? geo.size.width - width : geo.size.width
        return .reading(CGRect(x: x, y: 0, width: width, height: geo.size.height), occlusions: coverOcclusions(geo))
    }

    /// What iOS reports as occluded, in this reader's space, as the cover's rules take it (CameraCorner.kept: what is
    /// kept of the camera's column, from the lens; read over the whole window, DuoPosture.occlusions).
    private func coverOcclusions(_ geo: GeometryProxy) -> [CGRect]? {
        CameraCorner.kept(DuoPosture.occlusions(geo, duoEnvironment), screen: DuoPosture.screen(geo, duoEnvironment))
    }

    /// Where the camera's style ends, for CameraCornerLayer, measured down from the screen's top, while the controls show
    /// (in Full Screen nothing is drawn there, CameraCorner.placement): `bottom`, on its side, the bar's bottom edge;
    /// `freeTo`, upright, the bottom of what is beside the column, where the style ends (the picture's pane's bottom edge,
    /// Larger Picture's room included, the rows starting under it; else nil: the halo's own area). `pictureTop`: on an iPhone
    /// held upright, where its picture's pane starts, which the style round a Dynamic Island ends at.
    private func cornerEnds(_ geo: GeometryProxy, hidden: Bool, cover: PhonePortraitLayout.Column?,
                            largerKeyboard: CGFloat?) -> (bottom: CGFloat?, freeTo: CGFloat?, pictureTop: CGFloat?) {
        let top = -DuoPosture.screen(geo, duoEnvironment).minY
        guard !hidden else { return (nil, nil, nil) }
        switch posture(geo).pose(geo.size) {
        case .closedSide:
            return (top + BarMetrics.compact.height, nil, nil)
        case .closedUpright:
            guard let cover else { return (nil, nil, nil) }
            let rows = PhonePortraitLayout(size: CGSize(width: geo.size.width + cover.width, height: geo.size.height),
                                           keyboard: largerKeyboard, column: cover)
            return (nil, top + rows.picture.maxY, nil)
        default:
            return (nil, nil, top + PhonePortraitLayout(size: geo.size, keyboard: largerKeyboard).picture.minY)
        }
    }

    /// The posture this screen's reader reads (DuoPosture.read).
    private func posture(_ geo: GeometryProxy) -> DuoPosture { DuoPosture.read(geo, duoEnvironment) }

    /// The iPhone Duo's cover held sideways (CoverSide.place): the camera's column at the screen's leading or trailing
    /// edge, the window's safe area there, and what iOS keeps of it, read from what it reports in this reader's space
    /// (DuoPosture.occlusions; the harness's stand-in). While the interface shows this reader keeps to the safe area and
    /// the column lies past its edge; full screen it covers the display, the column its first or last points. Nil in
    /// every other pose, on every other device, and where the shown picture, its panel `pictureTop` down, would not
    /// reach into it (nothing read; the camera beside the picture, as in the turn that puts it at the bottom).
    private func coverSide(_ geo: GeometryProxy, posture: DuoPosture, insets: FullScreenPolicy.Insets, hidden: Bool,
                           pictureTop: CGFloat) -> CoverSide? {
        guard let place = CoverSide.place(posture.pose(geo.size), leadingInset: insets.left, trailingInset: insets.right),
              place.width < geo.size.width else { return nil }
        let x: CGFloat
        switch place.edge {
        case .leading: x = hidden ? 0 : -place.width
        case .trailing: x = hidden ? geo.size.width - place.width : geo.size.width
        }
        let side = CoverSide.reading(CGRect(x: x, y: 0, width: place.width, height: geo.size.height), edge: place.edge,
                                     occlusions: coverOcclusions(geo))
        return side.reach(pictureTop: pictureTop) > 0 ? side : nil
    }

    /// DEBUG's line (`duoCoverLog`): what the cover's rules decide from what iOS reports here: the window's insets as
    /// this screen takes them, whether the interface is hidden, the upright column's reading and reach for the first row,
    /// the sideways column's reading, the picture's top and reach, and where the camera's style goes (in this reader's
    /// space; the layer reads over the whole window).
    private func coverDecisions(_ geo: GeometryProxy, posture: DuoPosture, insets: FullScreenPolicy.Insets, hidden: Bool,
                                sideTop: CGFloat) -> String {
        // Nothing kept is a null rectangle, at infinity: Int(v) ended a Debug build there as a second window opened or Sill
        // went to the background on the Duo (2026-12-22).
        func n(_ v: CGFloat) -> String { !v.isFinite ? "–" : v == v.rounded() ? String(Int(v)) : String(format: "%.1f", Double(v)) }
        func r(_ c: CGRect) -> String { "(\(n(c.minX)),\(n(c.minY)) \(n(c.width))×\(n(c.height)))" }
        let read = DuoPosture.occlusions(geo, duoEnvironment)
        let occlusions = coverOcclusions(geo)
        var words = " | insets t\(n(insets.top)) l\(n(insets.left)) b\(n(insets.bottom)) r\(n(insets.right))"
            + (hidden ? ", hidden" : ", shown") + ", screen \(r(DuoPosture.screen(geo, duoEnvironment)))"
            + ", occlusions read \(read.map { $0.map(r).joined(separator: " ") } ?? "nil")"
            + ", kept \(occlusions.map { $0.map(r).joined(separator: " ") } ?? "nil")"
        let pose = posture.pose(geo.size)
        let upright = DuoPosture.coverColumn(pose, trailingInset: insets.right)
        if upright > 0 {
            let x = hidden ? geo.size.width - upright : geo.size.width
            let column = PhonePortraitLayout.Column.reading(CGRect(x: x, y: 0, width: upright, height: geo.size.height),
                                                            occlusions: occlusions)
            words += ", upright column w\(n(column.width)) taken to \(column.takenTo.map(n) ?? "all")"
        }
        if let place = CoverSide.place(pose, leadingInset: insets.left, trailingInset: insets.right) {
            let x: CGFloat
            switch place.edge {
            case .leading: x = hidden ? 0 : -place.width
            case .trailing: x = hidden ? geo.size.width - place.width : geo.size.width
            }
            let side = CoverSide.reading(CGRect(x: x, y: 0, width: place.width, height: geo.size.height), edge: place.edge,
                                         occlusions: occlusions)
            words += ", side column \(place.edge == .leading ? "leading" : "trailing") w\(n(place.width)) x\(n(x))"
                + " taken \(side.taken.map { "\(n($0.lowerBound))–\(n($0.upperBound))" } ?? "all")"
                + ", bar bottom \(n(BarMetrics.compact.height)), picture top \(n(sideTop)), reach \(n(side.reach(pictureTop: sideTop)))"
        }
        let screen = DuoPosture.screen(geo, duoEnvironment)
        let window = read?.map { $0.offsetBy(dx: -screen.minX, dy: -screen.minY) }
        if let place = CameraCorner.placement(closed: posture.hinge == .closed, occlusions: window, screen: screen.size) {
            words += ", corner (in the window) area \(r(place.area)) lens \(r(place.lens))" + (place.pill.map { " pill \(r($0))" } ?? "")
        } else {
            words += ", corner none"
        }
        return words
    }

    /// Where the picture's panel starts on the Duo's cover held sideways while the controls show: the compact bar's
    /// bottom edge, the panel edge to edge under it where it reaches into the camera's column (CoverSide.edgeToEdge;
    /// Noah, 2026-12-21). What iOS keeps of the column must end above it.
    static let sidePictureTop: CGFloat = BarMetrics.compact.height

    /// The safe area as FullScreenPolicy takes it.
    /// Stats for Nerds shows: its switch, or DEBUG `-SillStats compact|full|off` for one run.
    static func statsShown(_ switchOn: Bool) -> Bool {
        #if DEBUG
        if let raw = UserDefaults.standard.string(forKey: "SillStats"), !raw.isEmpty { return raw != "off" }
        #endif
        return switchOn
    }

    /// The safe area in this reader's space, for Stats for Nerds: while the controls show the reader keeps every edge
    /// but the bottom, which it ignores (the home indicator's inset is taken off here); hidden, it ignores them all.
    static func safeRect(size: CGSize, insets: FullScreenPolicy.Insets, hidden: Bool) -> CGRect {
        let top = hidden ? insets.top : 0, left = hidden ? insets.left : 0, right = hidden ? insets.right : 0
        return CGRect(x: left, y: top, width: max(0, size.width - left - right), height: max(0, size.height - top - insets.bottom))
    }

    private static func insets(_ e: EdgeInsets) -> FullScreenPolicy.Insets {
        FullScreenPolicy.Insets(top: e.top, left: e.leading, bottom: e.bottom, right: e.trailing)
    }

    /// The screen's safe area as full screen measures its room and the swipe in's preview by (the sensor
    /// housing's side, the status bar's room, the home indicator's): the window's, as UIKit gives it, or in the
    /// harness its fake screen's. Not this screen's reader's: a GeometryReader that ignores the safe area, as
    /// this one does while hidden, reports none (the live gate measured the hidden room at 393×852 on a
    /// 393×852 screen with a 59 pt Dynamic Island), so the picture would have gone under the island. The
    /// reader's own only before the window has said.
    private func deviceInsets(_ geo: GeometryProxy) -> FullScreenPolicy.Insets {
        if let harnessSafeArea { return Self.insets(harnessSafeArea) }
        return windowInsets ?? Self.insets(geo.safeAreaInsets)
    }

    // MARK: iOS's dots (SystemDots)

    /// The microphone, or a camera, runs for the Mac: iOS shows its dot. (The harness's mock records nothing: as if it did.)
    private var dotLive: Bool {
        SystemDots.dot(microphoneRuns: client.micRuns || StreamClient.debugMicrophoneHeard, cameraRuns: client.cameraLook.capturing)
    }
    /// The front camera does, which on the open Duo is the inner display's own: iOS shows its pill there.
    private var pillLive: Bool {
        SystemDots.pill(cameraRuns: client.cameraLook.capturing, front: StreamClient.cameraPosition == CameraCodec.positionFront)
    }
    /// Either, and a moment after it stopped, until iOS's have gone too.
    private var dotShows: Bool { dotLive || dotLingers }
    private var pillShows: Bool { pillLive || pillLingers }

    /// The bar sideways parted around iOS's pill (SystemDots.partsBar, BarParting); nil at any other time and where it cannot
    /// be. `before`: the bar's buttons between the thumbnails and the pill.
    private func barParting(_ bar: BarMetrics, screen: CGSize, fold: FoldInfo, barShows: Bool, before: Int) -> BarParting? {
        let pose = DuoPosture(hinge: duoEnvironment.hinge).pose(screen)
        guard SystemDots.partsBar(pill: pillShows, pose: pose, barShows: barShows) else { return nil }
        let origin = duoEnvironment.window?.origin ?? .zero
        return BarParting.place(width: screen.width, height: bar.height, camera: duoEnvironment.innerCamera?.offsetBy(dx: -origin.x, dy: -origin.y),
                                padding: bar.padding, gap: bar.gap, buttonWidth: bar.buttonWidth, thumbWidth: bar.thumbWidth,
                                before: before, fold: fold.verticalBand)
    }

    /// Where the hidden picture goes: clear of the sensor housing, down to the bottom edge (open question 5;
    /// DEBUG `-SillFullScreenRoom` photographs the others).
    private static var roomChoice: FullScreenPolicy.Room {
        #if DEBUG
        return FullScreenDebug.current.room ?? .clearOfHousing
        #else
        return .clearOfHousing
        #endif
    }

    /// The motion of the controls going and coming: they slide with the left edge, the picture's pane grows
    /// and shrinks; a fade under Reduce Motion.
    private var chromeMotion: Animation {
        reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.34, bounce: 0.06)
    }

    /// The controls' own transition as they go and come: out by the left edge and back from it, but not while
    /// an interactive swipe in lands (its preview brought them in already).
    private var chromeTransition: AnyTransition {
        guard chromeSlides else { return .identity }
        // A bar on its way out lies over the picture until its spring is wholly still.
        return (reduceMotion ? AnyTransition.opacity : .move(edge: .leading).combined(with: .opacity)).lettingGo
    }

    /// Hides the interface: Settings › Full Screen, or the harness. Only while a hide
    /// may start (FullScreenPolicy.hideAllowed). The person's own software keyboard goes with it (a hardware
    /// keyboard's hold stays, and keeps typing to the Mac: HardwareKeyboardPolicy.toggled), and comes back with
    /// the interface. The hint the first few times; VoiceOver hears where the controls went every time.
    /// `gone`: the controls have been pushed off the screen already (`landPush`), so nothing slides, and a picture that grew
    /// with them is where it goes.
    @discardableResult
    private func hideChrome(by how: String, keyboardWasUp: Bool? = nil, gone: Bool = false) -> Bool {
        guard chrome == .shown else { return true }
        guard FullScreenPolicy.hideAllowed(fullScreenSituation) else {
            #if DEBUG
            print("full screen: \(how): not now (" + (FullScreenPolicy.mustShow(fullScreenSituation)?.rawValue ?? "something is open") + ")")
            #endif
            return false
        }
        keyboardBeforeHide = keyboardWasUp ?? keyboardShown
        overlay.putKeyboardAside()
        overlay.textFields.fullScreen = true
        chromeSlides = !gone
        reveal = nil
        let there = gone && push.grows
        push.grows = false
        withAnimation(there ? nil : chromeMotion) { chrome = chrome.afterHide; refusedLine = nil }
        applyShakeToUndo()
        client.noteAction()
        if FullScreenPolicy.showsHint(shownBefore: hintsShown, forced: hintForced) {
            hintsShown += 1
            showHint()
        }
        // The screen is new to VoiceOver (the picture alone): it reads it afresh, and says where the controls went.
        UIAccessibility.post(notification: .screenChanged, argument: FullScreenPolicy.Copy.announcement)
        #if DEBUG
        print("full screen: hidden by \(how)" + (keyboardBeforeHide ? "; the keyboard comes back with the controls" : ""))
        #endif
        return true
    }

    /// Brings the interface back: the swipe in, a shake, an assistive technology, the pointer at the edge, the
    /// harness, or by itself (`person` false: FullScreenPolicy.mustShow).
    private func showChrome(by why: String, person: Bool = true) {
        guard chrome != .shown else { return }
        hintFade?.cancel()
        hintFade = nil
        push.reset()
        withAnimation(chromeMotion) {
            chrome = chrome.afterReveal
            reveal = nil
            hintShown = false
        }
        // A window that was smaller for a moment counts at once now that the controls show.
        if windowSmallerSince != nil { windowCovers(false) }
        if !person { client.noteForMac(FullScreenPolicy.Copy.cameBackNote(why)) }
        applyShakeToUndo()
        overlay.textFields.fullScreen = false
        if keyboardBeforeHide { overlay.setKeyboard(shown: true) }
        keyboardBeforeHide = false
        if person { client.noteAction() }
        if voiceOverEnabled { UIAccessibility.post(notification: .screenChanged, argument: FullScreenPolicy.Copy.shownAnnouncement) }
        #if DEBUG
        print("full screen: shown by \(why)")
        #endif
    }

    /// The handle or a swipe pushes the controls away (PushAway) while Full Screen would hide them: nothing open over the
    /// picture, nothing that would bring them straight back. Otherwise there is no handle.
    private var pushOffered: Bool { chrome == .shown && FullScreenPolicy.hideAllowed(fullScreenSituation) }

    /// A finger pushes the controls (PushPad), `room` points from where they stand to off the screen.
    private func pushMoved(_ state: UIGestureRecognizer.State, travel: CGFloat, speed: CGFloat, room: CGFloat) {
        guard chrome == .shown, !push.landing else { return }
        switch state {
        case .began, .changed:
            if state == .began { push.start(room: room) }
            // Under Reduce Motion the controls stand until the lift, then go as from Settings.
            if !reduceMotion { push.travel = min(travel, push.room) }
        case .ended:
            let goes = PushAway.finishes(travel: Double(travel), speed: Double(speed), room: Double(room))
            #if DEBUG
            print(String(format: "push: lifted after %.0f pt at %.0f pt/s of %.0f pt: the controls %@ (they go past %.0f pt)",
                         travel, speed, room, goes ? "go" : "come back", PushAway.distance(room: Double(room))))
            #endif
            if goes { landPush(by: "a swipe on them") } else { pushBack() }
        default:
            pushBack()
        }
    }

    /// The handle tapped.
    private func pushTapped(room: CGFloat) {
        guard chrome == .shown, !push.landing else { return }
        push.start(room: room)
        landPush(by: "their handle")
    }

    /// The controls the rest of the way out, the picture into the room they leave, and then full screen's layout in its place.
    private func landPush(by how: String) {
        guard FullScreenPolicy.hideAllowed(fullScreenSituation) else {
            pushBack()
            refuseHide()
            return
        }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        guard !reduceMotion else {
            push.reset()
            hideChrome(by: how)
            return
        }
        push.landing = true
        chromeSlides = false
        withAnimation(.easeOut(duration: PushAway.landSeconds(progress: push.progress))) {
            push.travel = push.room
        } completion: {
            guard push.landing else { return }          // brought back meanwhile (`showChrome`)
            guard hideChrome(by: how, gone: true) else {
                pushBack()
                refuseHide()
                return
            }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(0.4))
                push.reset()
                chromeSlides = true
            }
        }
    }

    /// The controls back where they stood.
    private func pushBack() {
        push.landing = false
        withAnimation(chromeMotion) { push.travel = 0 } completion: { if push.travel == 0 { push.reset(); chromeSlides = true } }
    }

    /// iOS's Shake to Undo for the app: off only while the interface is hidden and a shake is Sill's
    /// (FullScreenPolicy.shakeToUndoOff), so a shake never brings an Undo alert then; otherwise as it was.
    private func applyShakeToUndo() {
        let off = FullScreenPolicy.shakeToUndoOff(chrome, switchOn: shakeShowsControls)
        guard off != shakeToUndoTurnedOff else { return }
        UIApplication.shared.applicationSupportsShakeToEdit = !off
        shakeToUndoTurnedOff = off
    }

    /// Settings › Full Screen: the pane closes (the keyboard it took down stays down, and comes back with the
    /// controls if it was up before the pane), then, once it has gone, the interface hides.
    private func hideFromSettings() {
        let keyboard = keyboardBeforeSettings
        closeSettings(.fullScreen)
        afterSettings(.fullScreen) {
            if !hideChrome(by: "Settings › Full Screen", keyboardWasUp: keyboard) { refuseHide() }
        }
    }

    /// Settings › Full Screen closed the pane and hid nothing: why, on the hint's card for as long as the hint, to VoiceOver,
    /// and in the Mac's log (issue #472: nothing said so).
    private func refuseHide() {
        let reason = FullScreenPolicy.mustShow(fullScreenSituation)
        client.noteForMac(FullScreenPolicy.Copy.refusedNote(reason))
        guard let line = FullScreenPolicy.Copy.refusedLine(reason, mac: macWords) else { return }
        hintFade?.cancel()
        withAnimation(.easeOut(duration: 0.2)) { refusedLine = line }
        UIAccessibility.post(notification: .announcement, argument: "\(FullScreenPolicy.Copy.refusedTitle). \(line)")
        hintFade = Task { @MainActor in
            try? await Task.sleep(for: .seconds(FullScreenPolicy.hintSeconds))
            if !Task.isCancelled { withAnimation(.easeOut(duration: 0.35)) { refusedLine = nil } }
        }
    }

    /// The hint: on, then faded after `hintSeconds` (DEBUG `-SillFullScreenHint hold` keeps it).
    private func showHint() {
        hintFade?.cancel()
        withAnimation(.easeOut(duration: 0.2)) { hintShown = true }
        #if DEBUG
        if FullScreenDebug.current.hint == .hold { return }
        #endif
        hintFade = Task { @MainActor in
            try? await Task.sleep(for: .seconds(FullScreenPolicy.hintSeconds))
            if !Task.isCancelled { withAnimation(.easeOut(duration: 0.35)) { hintShown = false } }
        }
    }

    /// DEBUG `-SillFullScreenHint 1`: the hint every time.
    private var hintForced: Bool {
        #if DEBUG
        return FullScreenDebug.current.hint != .off
        #else
        return false
        #endif
    }

    /// The swipe in from the left bezel (RevealEdgePan): the preview follows the finger, and at the lift it
    /// finishes or springs back (EdgeReveal).
    private func revealMoved(_ state: UIGestureRecognizer.State, travel: CGFloat, speed: CGFloat, width: CGFloat) {
        guard chrome != .shown else { return }
        switch state {
        case .began, .changed:
            reveal = CGFloat(EdgeReveal.progress(translation: Double(travel), width: Double(width)))
        case .ended:
            let finishes = EdgeReveal.finishes(translation: Double(travel), velocity: Double(speed), width: Double(width))
            #if DEBUG
            print(String(format: "reveal: lifted after %.0f pt at %.0f pt/s on a screen %.0f pt wide: %@ (it finishes past %.0f pt)",
                         Double(travel), Double(speed), Double(width), finishes ? "comes in" : "springs back",
                         EdgeReveal.distance(width: Double(width))))
            #endif
            if finishes { landReveal() } else { springBack() }
        default:
            #if DEBUG
            print(String(format: "reveal: cancelled after %.0f pt", Double(travel)))
            #endif
            springBack()
        }
    }

    /// The swipe in finished: the preview the rest of the way in, then the controls in its place with no slide
    /// of their own, and the picture into its pane.
    private func landReveal() {
        withAnimation(.easeOut(duration: 0.14 * revealSlow)) { reveal = 1 }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.14 * revealSlow))
            guard chrome != .shown, reveal != nil else { return }
            chromeSlides = false
            showChrome(by: "the swipe in from the left edge")
            try? await Task.sleep(for: .seconds(0.4))
            chromeSlides = true
        }
    }

    /// The swipe in's own animations at their speed (1), or slower for photos mid-way (DEBUG `-SillRevealSlow`).
    private var revealSlow: Double {
        #if DEBUG
        return FullScreenDebug.current.slow
        #else
        return 1
        #endif
    }

    /// The swipe in sprang back: the preview out by the left edge, then gone.
    private func springBack() {
        withAnimation(.easeOut(duration: 0.2 * revealSlow)) { reveal = 0 }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.22 * revealSlow))
            if chrome != .shown, reveal == 0 { reveal = nil }
        }
    }

    /// The layout for a screen of `size`: the real one, or (`preview`) the swipe in's picture of it. `cover`: the
    /// Duo's cover upright, its camera's column and the screen's width with it from this screen's leading edge
    /// (`coverColumn`).
    @ViewBuilder
    private func layouts(_ duo: DuoLayout, size: CGSize, posture: DuoPosture, largerKeyboard: CGFloat?, hidden: Bool,
                         room: CGRect, preview: Bool = false, cover: (PhonePortraitLayout.Column, CGFloat)? = nil,
                         side: CoverSide? = nil, discTop: CGFloat = 0, beside: EdgeInsets = EdgeInsets()) -> some View {
        switch duo {
        case .innerLandscape:
            landscape(bar: .regular, width: size.width, fold: posture.info(in: size), screen: size, hidden: hidden,
                      room: room, preview: preview, beside: beside)
        case .outerLandscape:
            landscape(bar: .compact, width: size.width, fold: posture.info(in: size), screen: size, hidden: hidden,
                      room: room, preview: preview, side: side, discTop: discTop, beside: beside)
        case .innerPortrait:
            portrait(duo, metrics: .regular, hidden: hidden, room: room, preview: preview,
                     laptopPlace: hidden ? nil : LaptopScreen.place(size, fold: posture.info(in: size)))
        case .outerPortrait:
            portrait(duo, metrics: DuoLayout.phoneArrangement ? .phone : .compact, largerKeyboard: largerKeyboard,
                     hidden: hidden, room: room, preview: preview, cover: cover)
        }
    }

    /// The swipe in's preview: the interface as it will show, laid out where it will be (the safe area, down to
    /// the bottom edge, as the stream screen is while shown), `progress` of the way in from the left edge, over
    /// the hidden picture. Each layout's preview draws its controls with the background they sit on and nothing
    /// of the picture's place (RevealCut): no pane, panel, rim, margin or black there, by construction, and no
    /// mask or measurement that could arrive a frame late, so the hidden picture is all there is around the
    /// controls until they land. It takes no touch, says nothing to VoiceOver and reports no tour target.
    private func revealPreview(_ progress: CGFloat, size: CGSize, posture: DuoPosture, insets now: FullScreenPolicy.Insets,
                               cover: PhonePortraitLayout.Column?) -> some View {
        // Where the shown layout will be: the safe area it will have, down to the bottom edge.
        let insets = insetsWhenShown(now)
        let shown = CGRect(x: insets.left, y: insets.top, width: max(0, size.width - insets.left - insets.right),
                           height: max(0, size.height - insets.top))
        let duo = DuoLayout.of(shown.size)
        let keyboard = DuoLayout.drawsPhone(shown.size)
            ? PhonePortraitLayout.keyboard(for: shown.size, largerPicture: largerPictureNow, foldable: posture.hinge != .unknown) : nil
        // The Duo's cover upright: the rows over the camera's column past the safe area, as when shown.
        return layouts(duo, size: shown.size, posture: posture, largerKeyboard: keyboard, hidden: false, room: .zero, preview: true,
                       cover: duo == .outerPortrait ? cover.map { ($0, shown.width + $0.width) } : nil,
                       // The sides the bar's colour reaches into when it lands: no safe area is left here to say them.
                       beside: EdgeInsets(top: 0, leading: insets.left, bottom: 0, trailing: insets.right))
            .frame(width: shown.width, height: shown.height)
            .transformPreference(TourTargetsKey.self) { $0 = [:] }
            .transformPreference(KeyboardToggleFrameKey.self) { $0 = nil }
            .offset(x: shown.minX - (1 - progress) * size.width, y: shown.minY)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            // The controls as they will land, so in the pose as read: on the inner display the laptop pose's halves even
            // while the picture behind them is Full Screen's, open flat (DuoPosture.forLayout).
            .environment(\.duoFold, posture.info(in: size))
            .environment(\.duoBentFold, posture.bentInfo(in: size))
            .environment(\.duoEnvironment, duoEnvironment)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .transition(.identity)
    }

    /// The safe area with the controls shown, now `now`: on an iPad with the status bar's room it had while shown (hidden
    /// now, the status bar comes back as the controls land). An iPhone's top inset is its sensor housing's, the same either
    /// way, and a turn while hidden changes it.
    private func insetsWhenShown(_ now: FullScreenPolicy.Insets) -> FullScreenPolicy.Insets {
        let pad = !DuoLayout.phoneArrangement      // an iPad's idiom (DEBUG `-SillIdiom` changes it, as for the layouts)
        return FullScreenPolicy.Insets(top: pad ? (shownInsets?.top ?? now.top) : now.top, left: now.left, bottom: now.bottom, right: now.right)
    }

    // MARK: The touch controller

    /// Where TouchPadRoom.standing puts the touch controller, and the layout that gives it that place: the one with the
    /// controls shown, in Full Screen too, so hiding them moves none of it (Noah, 2026-12-22). `posture`: as read, not as
    /// Full Screen's layouts take it. Nil while the controller does not show.
    private func touchPadPlace(_ geo: GeometryProxy, posture: DuoPosture, insets now: FullScreenPolicy.Insets,
                               hidden: Bool) -> (layout: TouchPadRoom.Layout, standing: TouchPadRoom.Standing)? {
        guard TouchPadDebug.shows(client.touchPadShown) else { return nil }
        let aspect = client.duoPaneAspect(textScale: textScale), insets = insetsWhenShown(now)
        let safe = TouchPadLayout.Insets(top: insets.top, left: insets.left, bottom: insets.bottom, right: insets.right)
        let read = DuoPosture.occlusions(geo, duoEnvironment), whole = DuoPosture.screen(geo, duoEnvironment)
        let closed = posture.hinge == .closed && CameraCorner.camera(read, screen: whole) != nil
        let screen = TouchPadRoom.Screen(size: geo.size, hidden: hidden, safe: safe, posture: posture,
                                         camera: closed ? CameraCorner.kept(read, screen: whole) : nil)
        let layout = touchPadLayout(screen, aspect: hidden ? shownAspect ?? aspect : aspect)
        var standing = TouchPadRoom.standing(screen, layout, side: TouchPadDebug.side, video: client.videoSize)
        standing.trackpad = controllerTrackpad
        return (layout, standing)
    }

    /// The touch controller at its place (`touchPadPlace`). A locked Mac's cover hides it where it lies over the picture, as
    /// it hides the picture.
    @ViewBuilder private func touchPad(_ placed: (layout: TouchPadRoom.Layout, standing: TouchPadRoom.Standing)?, hidden: Bool,
                                       sideways: Bool) -> some View {
        let aspect = client.duoPaneAspect(textScale: textScale)
        Group {
            if let (place, standing) = placed, !drawerOpen, client.lockShade == nil || !(sideways || hidden) {
                TouchPadLayer(shown: client.touchPadShown, standing: standing,
                              waiting: client.controllersWaiting,
                              trackpad: touchPadTrackpad(standing.travel, keys: touchPadKeys(place, hidden: hidden)),
                              onState: { [client] in client.gamepads.touch($0) })
                    .allowsHitTesting(!overlayShown && tour == nil && !settingsOpen && !setupAgain)
                    .modifier(HiddenUnderSettings(hidden: settingsOpen || setupAgain))
                    // Follow the Pointer, as for the trackpad upright (PortraitStreamScreen).
                    .environment(\.trackpadFollow, TrackpadFollow(
                        zoom: { [zoom] in zoom.zoom },
                        follow: { [zoom, client, screenScale] point in
                            zoom.followTrackpadPointer(point, videoSize: client.videoSize, screenScale: screenScale)
                        }))
            }
        }
        // The Duo open flat, upright: the trackpad begins under the picture's own shape, and a Virtual Desktop takes
        // another in Full Screen. The controller keeps the place it had.
        .onChange(of: hidden ? shownAspect : aspect, initial: true) { _, now in if !hidden { shownAspect = now } }
    }

    /// Whether a key row is on screen beside the touch controller, so its latch and lock ride a click there as on the usual
    /// trackpad (ModifierLock.carried): upright, a phone's only with the keyboard up.
    private func touchPadKeys(_ place: TouchPadRoom.Layout, hidden: Bool) -> Bool {
        switch place {
        case .side: return ModifierLock.keyRowOnScreen(upright: false, controlsHidden: hidden, rowDisplaced: false)
        case .halves: return ModifierLock.keyRowOnScreen(upright: true, controlsHidden: hidden, rowDisplaced: false)
        case .phone(_, let keyRow): return ModifierLock.keyRowOnScreen(upright: true, controlsHidden: hidden, rowDisplaced: !keyRow)
        }
    }

    /// The trackpad in the touch controller's middle: the usual one (TrackpadView, as PortraitStreamScreen's `trackpad` hands
    /// it on), a finger's travel on it measured as there (`travel`).
    private func touchPadTrackpad(_ travel: CGSize, keys: Bool) -> TrackpadView {
        TrackpadView(send: { client.sendInput($0) },
                     setPointer: { client.setOwnPointer($0, from: .trackpad) },
                     feed: { let f = client.pointerFeedState; return (f.anchor, f.reseeds) },
                     onFingers: { client.trackpadFingers($0) },
                     latched: ModifierLock.carried(latched, keyRowOnScreen: keys),
                     onModifiersConsumed: { latched = ModifierLock.spent(locked: locked) },
                     locked: ModifierLock.carried(locked, keyRowOnScreen: keys),
                     verticalSpan: travel.height,
                     horizontalSpan: travel.width,
                     sendGesture: { client.sendGesture($0, fingers: $1) },
                     fingersSilent: { client.fingersSilent(strokeBeganAt: $0) })
    }

    /// The layout with the controls shown, as the touch controller's place needs it: the numbers `layouts` draws it by.
    private func touchPadLayout(_ screen: TouchPadRoom.Screen, aspect: CGFloat) -> TouchPadRoom.Layout {
        func halves(_ m: PortraitMetrics) -> TouchPadRoom.Layout {
            .halves(controls: m.controlsHeight, side: m.padSide, foot: m.padBottom, aspect: aspect)
        }
        let size = screen.shown.size
        switch DuoLayout.of(size) {
        case .innerLandscape: return .side(bar: BarMetrics.regular.height)
        case .outerLandscape: return .side(bar: BarMetrics.compact.height)
        case .innerPortrait: return halves(.regular)
        case .outerPortrait where !DuoLayout.phoneArrangement: return halves(.compact)
        case .outerPortrait:
            return .phone(keyboard: PhonePortraitLayout.keyboard(for: size, largerPicture: largerPictureHeld ?? largerPictureNow,
                                                                 foldable: screen.posture.hinge != .unknown),
                          keyRowShown: TouchPadLayout.Placement.phoneKeyRowShown(controllerOn: true, keyboardUp: keyboardShown))
        }
    }

    // MARK: The tour

    /// The picture, as the tour counts it: the Mac's first window list, a frame size and a source
    /// that streams. A Mac that refuses this device, or cannot capture, never gets here.
    private var pictureReady: Bool {
        // Not in the off-console view: nothing the tour teaches reaches the Mac then (docs/off-console-plan.md).
        !client.macName.isEmpty && client.videoSize != .zero && client.active != .none && !client.lockView
    }

    /// The tour is on screen (not put aside under the pairing overlay).
    private var tourOnScreen: Bool { tour != nil && !overlayShown }

    /// Whether the session a piece of the tour's delayed work began in (`client.sessionBeganAt` then) is
    /// still the one on screen. A stream screen that has gone keeps its last state, and work it left
    /// waiting would act on it (a DEBUG stand-in pressed a card's Next after its session ended), and
    /// now write the next session's `client.tourSession`. A move to another connection is the same session
    /// (one often moves within its first second, when the tour's decision waits out its beat).
    private func sameSession(_ mark: Date?) -> Bool { client.connected && client.sessionBeganAt == mark }
    /// The card on screen, if any.
    private var tourCard: TourTopic? { tourOnScreen ? tour?.at : nil }

    private var tourVoiceOver: Bool {
        #if DEBUG
        if TourDebug.current.voiceOver { return true }
        #endif
        return voiceOverEnabled
    }

    /// What is open at the decision, if anything (the rule's `busy`), in the console's words.
    private var tourBusy: String? {
        if drawerOpen { return "the Apps list was open" }
        if settingsOpen { return "Settings was open" }
        if setupAgain { return "the setup was open" }
        if windowMenu != nil { return "a window's lights were open" }
        if scaleOpen { return "the Aa ruler was open" }
        // The person's own keyboard: a hardware keyboard's hold is not theirs, so a person with a
        // keyboard attached still gets the tour (HardwareKeyboardPolicy).
        if keyboardShown { return "the keyboard was up" }
        if overlayShown { return "the pairing overlay was open" }
        // Full screen: the tour points at the controls, which the person has just put away.
        if chrome != .shown { return "the controls were hidden" }
        // UIKit's word, not the scene phase: in a headless simulator the environment's scenePhase
        // stays inactive for an app that is active and on screen.
        if UIApplication.shared.applicationState != .active { return "the app was not active" }
        return nil
    }

    /// `keysOnItsSide`: the iPhone Duo open, whose keys and trackpad come with the device on its side.
    /// `thumbnails`: false for a phone with Larger Picture. `features`: `tourFeatures`.
    private func tourCopy(_ run: TourRun, _ layout: TourLayout, keysOnItsSide: Bool = false, thumbnails: Bool = true,
                          features: TourFeatures) -> TourCopy {
        TourPolicy.copy(run.at, layout, mac: client.macName, device: StreamClient.deviceWord,
                        voiceOver: tourVoiceOver, firstOfRun: run.firstOfRun, keysOnItsSide: keysOnItsSide,
                        thumbnails: thumbnails, deviceSymbol: DeviceSymbol.name(model: ClientStatsReporter.hardwareIdentifier, word: StreamClient.deviceWord, open: keysOnItsSide),
                        features: features)
    }

    /// What the tour's words depend on now (TourFeatures): the Menus button on screen (its target
    /// reported), this device's Hold, Then Drag (TouchHold, PR #292), the Desktop button's stops and
    /// whether the last is the Virtual Desktop (the window list's), whether Full Screen can hide the controls here (Sill's
    /// window covers the screen), this device's Touch Mode, what this Mac takes and gives (StreamClient.tourMac), which Duo
    /// this is, the key row as it says itself, and Laptop Keyboard. The window list comes before the picture and kind 16
    /// right after it, so a card sees them; a late change redraws its rows.
    private var tourFeatures: TourFeatures {
        let stops = client.hostDesktopDisplays ?? 1
        let duo = duoEnvironment.hinge != .unknown, onAMac = ProcessInfo.processInfo.isiOSAppOnMac
        let laptop = UserDefaults.standard.bool(forKey: LaptopKeyboard.switchKey)
        var controls = false
        if #available(iOS 18.0, *) { controls = true }
        return TourFeatures(menus: tourTargets[.menus] != nil,
                            holdThenDrag: StreamClient.holdThenDragOn,
                            desktopStops: max(1, stops),
                            virtualDesktopStop: stops > 1 && client.hostDesktopVirtual != nil,
                            virtualDesktopFirst: stops > 1 && client.virtualDesktopFirst(client.hostDesktopVirtual),
                            fullScreen: coversScreen,
                            // Touch Mode (#178): Trackpad gives the picture its own card; none on a Mac (TouchMode.offered).
                            trackpadMode: TouchMode.offered(isiOSAppOnMac: onAMac) ? TouchMode.stored(touchModeRaw) == .trackpad : nil,
                            nativeTouch: client.nativeTouchChosen,
                            mac: client.tourMac, duo: duo, closedDuo: duoEnvironment.hinge == .closed,
                            widgets: !onAMac, controlCenter: controls, keyRow: tourKeyRow,
                            laptopKeyboard: duo ? (tourKeyRow.laptop ? .shows : laptop ? .on : .off) : nil)
    }

    #if DEBUG
    /// "tour: card bar (Windows and Desktop): 4 rows; Menus button, hold then drag, 3 Desktop stops, the last the
    /// Virtual Desktop, Full Screen, no Trackpad mode, no Native Touch, …".
    static func tourRowsLine(_ run: TourRun, _ copy: TourCopy, _ f: TourFeatures) -> String {
        func has(_ on: Bool, _ name: String) -> String { on ? name : "no " + name }
        func offered(_ on: Bool?, _ name: String) -> String { on.map { has($0, name) } ?? name + " not offered" }
        let what = [has(f.menus, "Menus button"), has(f.holdThenDrag, "hold then drag"),
                    "\(f.desktopStops) Desktop stop\(f.desktopStops == 1 ? "" : "s")" + (f.virtualDesktopStop ? ", the \(f.virtualDesktopFirst ? "first" : "last") the Virtual Desktop" : ""),
                    has(f.fullScreen, "Full Screen"), offered(f.trackpadMode, "Trackpad mode"), has(f.nativeTouch, "Native Touch"),
                    f.mac.older ? "an older Mac" : [has(f.mac.camera, "camera"), has(f.mac.microphone, "microphone"), has(f.mac.getFiles, "files"),
                                                    has(f.mac.games, "games"), has(f.mac.runsKeys, "its own keys")].joined(separator: ", "),
                    f.duo ? (f.closedDuo ? "a closed Duo" : "a Duo") : "no Duo", has(f.widgets, "widgets"),
                    has(f.keyRow.pages, "pages of keys"), has(f.keyRow.mic, "Mic"), has(f.keyRow.camera, "Camera"),
                    f.laptopKeyboard.map { "Laptop Keyboard \($0)" } ?? "Laptop Keyboard not offered"]
        return "tour: card \(run.at.rawValue) (\(copy.title)): \(copy.rows.count) rows; " + what.joined(separator: ", ")
    }
    #endif

    private func tourLog(_ line: @autoclosure () -> String) {
        #if DEBUG
        print("tour: " + line())
        #endif
    }

    /// The first picture: once per session. Its decision comes a beat later.
    private func pictureCame() {
        guard pictureAt == nil else { return }
        pictureAt = ProcessInfo.processInfo.systemUptime
        #if DEBUG
        let debug = TourDebug.current
        let mark = client.sessionBeganAt
        if let step = debug.start {
            // A turn later, once the screen has said which layout it is.
            Task { @MainActor in
                guard sameSession(mark) else { return }
                startTour(TourPolicy.replay(tourLayout ?? .landscape, voiceOver: tourVoiceOver, from: step))
            }
        }
        if let s = debug.activityAt, !TourDebug.touchedOnce {
            TourDebug.touchedOnce = true
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(s))
                guard sameSession(mark) else { return }
                touches.lastTouchAt = ProcessInfo.processInfo.systemUptime
                tourLog("a stand-in touch \(s) s after the picture")
                considerTour()
            }
        }
        if let s = debug.takeTourAt {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(s))
                guard sameSession(mark) else { return }
                tourLog("a stand-in for Settings, then Take the Tour")
                openSettings()
                try? await Task.sleep(for: .seconds(1))
                guard sameSession(mark) else { return }
                takeTour()
            }
        }
        #endif
        considerTour()
    }

    /// Portrait or landscape changed (a rotation, a resize, the Duo folding), or the screen came.
    /// A turn after the picture's decision gets one of its own; a run on screen follows the layout.
    private func layoutChanged(to layout: TourLayout) {
        let changed = tourLayout != nil && layout != tourLayout
        tourLayout = layout
        if changed {
            layoutAt = ProcessInfo.processInfo.systemUptime
            carryTour(reason: "a turn")
        }
        considerTour()
    }

    /// The run on screen as the layout (or VoiceOver) now has it; it ends, nothing more saved,
    /// when nothing of it is left here.
    private func carryTour(reason: String) {
        guard let run = tour, let layout = tourLayout else { return }
        guard let carried = TourPolicy.carry(run, to: layout, voiceOver: tourVoiceOver, memory: tourStore.memory) else {
            tourLog("ended by \(reason): nothing of it here (\(layout.rawValue))")
            endTour()
            return
        }
        // Shown in this layout now: a later turn back into it offers nothing again this session.
        client.tourSession.offered.insert(layout)
        guard carried != run else { return }
        tourLog("carried to \(carried.at.rawValue) (\(carried.index + 1) of \(carried.count), \(layout.rawValue))")
        tour = carried
    }

    /// The automatic tour's rule (TourPolicy.automatic), asked at the picture, at a layout change
    /// and when a wait runs out. One decision per session and layout.
    private func considerTour() {
        tourWait?.cancel()
        tourWait = nil
        guard tour == nil, let layout = tourLayout else { return }
        let now = ProcessInfo.processInfo.systemUptime
        // A touch anywhere, input sent to the Mac, or a control used by any means. VoiceOver's
        // swipes that only move its focus are reading, as a look around the screen is, and are not
        // counted; VoiceOver also moves its focus by itself as a screen or a layout comes.
        let activity = [touches.lastTouchAt, client.lastInputAt, client.lastActionAt].compactMap { $0 }.max()
        let session = client.tourSession
        let moment = TourMoment(now: now, pictureAt: pictureAt, layoutAt: layoutAt, decided: session.decided,
                                lastActivityAt: activity, touchesDown: touches.down, busy: tourBusy != nil,
                                offered: session.offered.contains(layout), voiceOver: tourVoiceOver,
                                enabled: tourStore.automatic)
        switch TourPolicy.automatic(moment, layout, tourStore.memory) {
        case .wait(let until):
            guard let until else { return }
            #if DEBUG
            if tourWaitLogged != until {
                tourWaitLogged = until
                let owed = TourPolicy.owed(layout, voiceOver: tourVoiceOver, tourStore.memory)
                tourLog("owed here: \(Self.names(owed.map(\.rawValue))) (\(layout.rawValue); seen: \(Self.names(tourStore.memory.names)))")
                tourLog("waiting until 1.0 s after the \(session.decided && layoutAt > (pictureAt ?? 0) ? "turn" : "picture")")
            }
            #endif
            let mark = client.sessionBeganAt
            tourWait = Task { @MainActor in
                try? await Task.sleep(for: .seconds(max(0.01, until - ProcessInfo.processInfo.systemUptime)))
                if !Task.isCancelled, sameSession(mark) { considerTour() }
            }
        case .pass(let reason):
            // A pass before the picture (the tour off) or once decided changes nothing.
            guard pictureAt != nil, moment.enabled, !moment.offered else { return }
            let since = session.decided && layoutAt > (pictureAt ?? 0) ? "the turn" : "the picture"
            client.tourSession.offered.insert(layout)
            client.tourSession.decided = true
            switch reason {
            case .nothingOwed:
                tourLog("nothing owed here (\(layout.rawValue); seen: \(Self.names(tourStore.memory.names))\(tourStore.memory.skipped ? "; skipped" : ""))")
            case .used:
                tourLog("not this session: used within a second of \(since)")
            case .busy:
                tourLog("not this session: \(touches.down > 0 ? "a touch was down" : tourBusy ?? "something was open")")
            }
        case .show(let steps):
            startTour(TourPolicy.run(owed: steps))
        }
    }

    private static func names(_ list: [String]) -> String {
        list.isEmpty ? "none" : list.joined(separator: ", ")
    }

    /// Starts a run: what could be open goes away (as for the pairing overlay), the keyboard goes
    /// down, and so hardware keys stop reaching the Mac. `keyboardAfter` is whether it comes back at
    /// the end (Take the Tour: whether it was up before Settings opened).
    private func startTour(_ run: TourRun?, keyboardAfter: Bool? = nil) {
        guard let run else { return }
        tourWait?.cancel()
        tourWait = nil
        if let layout = tourLayout { client.tourSession.offered.insert(layout) }
        client.tourSession.decided = true
        client.tourSession.running = true
        let keyboard = keyboardAfter ?? keyboardShown
        putAwayForOverlay()
        tourKeyboardAfter = keyboard
        withAnimation(.easeOut(duration: 0.25)) { tour = run }
    }

    /// Next, or Done on the last card: the step is saved as passed.
    private func tourNext() {
        guard let run = tour else { return }
        tourStore.save(TourPolicy.passed(run.at, tourStore.memory))
        tourLog("passed \(run.at.rawValue)")
        if let next = TourPolicy.next(run) {
            let motion: Animation = reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.35, bounce: 0.1)
            withAnimation(motion) { tour = next }
        } else {
            tourLog("done (saved: \(Self.names(tourStore.memory.names))\(tourStore.writes ? "" : "; this run only"))")
            endTour()
        }
    }

    /// Back: the card before, nothing saved.
    private func tourBack() {
        guard let run = tour, let back = TourPolicy.back(run) else { return }
        let motion: Animation = reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.35, bounce: 0.1)
        withAnimation(motion) { tour = back }
    }

    /// Skip (Esc, VoiceOver's escape gesture): the automatic tour is off for good on this device;
    /// in Take the Tour it only closes the run (TourPolicy.skip).
    private func tourSkip() {
        guard let run = tour else { return }
        let memory = TourPolicy.skip(run, tourStore.memory)
        if memory != tourStore.memory { tourStore.save(memory) }
        tourLog(run.replay ? "closed (Take the Tour; nothing more saved)" : "skipped (saved\(tourStore.writes ? "" : "; this run only"))")
        endTour()
    }

    /// The run ends: Done, Skip, or a turn with nothing of it left. Put aside under the pairing
    /// overlay (an outside link), it ends there too, and the keyboard stays down under that
    /// overlay, as the overlay leaves it at its own close.
    private func endTour() {
        let onScreen = tourOnScreen
        withAnimation(.easeOut(duration: 0.2)) { tour = nil }
        client.tourSession.running = false
        if tourKeyboardAfter && !overlayShown { overlay.setKeyboard(shown: true) }
        tourKeyboardAfter = false
        // VoiceOver reads the stream screen afresh (not from under the pairing overlay).
        if onScreen { AccessibilityNotification.ScreenChanged().post() }
    }

    /// Settings › Take the Tour: the pane closes without putting the keyboard back (the tour does,
    /// at its end, if it was up before the pane opened), then, once it has gone, every step of the
    /// layout on screen.
    private func takeTour() {
        let keyboard = keyboardBeforeSettings
        closeSettings(.tour)
        tourLog("Take the Tour")
        afterSettings(.tour) {
            startTour(TourPolicy.replay(tourLayout ?? .landscape, voiceOver: tourVoiceOver), keyboardAfter: keyboard)
        }
    }

    /// Settings › What's New: as Take the Tour, its one card.
    private func showWhatsNew() {
        let keyboard = keyboardBeforeSettings
        closeSettings(.tour)
        tourLog("What’s New")
        afterSettings(.tour) {
            startTour(TourPolicy.whatsNewRun, keyboardAfter: keyboard)
        }
    }

    /// Settings › Set Up Sill Again: as Take the Tour, the first-time setup's questions, each on what is so now (SetupPolicy).
    private func setUpAgain() {
        let keyboard = keyboardBeforeSettings
        closeSettings(.tour)
        afterSettings(.tour) {
            setupKeyboardAfter = keyboard
            showSetup(true)
        }
    }

    /// Nothing reaches the Mac as input while it shows, as while a tour's card does.
    private func showSetup(_ on: Bool) {
        withAnimation(.easeOut(duration: 0.25)) { setupAgain = on }
        client.inputPaused = on || tourCard != nil
    }

    /// The setup over the stream, behind an AnyView: this screen's type is large enough as it is. `bottomInset`: the window's, as
    /// Settings' pane takes it, so its buttons stand where they stood in the first run.
    @ViewBuilder private func setupLayer(bottomInset: CGFloat) -> some View {
        if setupAgain, !overlayShown {
            AnyView(SetupScreen(client: client, again: true, bottomInset: bottomInset) { _ in setupOver() })
                .transition(.opacity.lettingGo)
        }
    }

    /// Done, or Not Now on the last page: back in Settings, where it was opened from.
    /// This Mac kept its own desktops, not the one picked in the setup (SetupCarry): on the trackpad where one shows, else in the
    /// picture's corner, as HDRNotice, which goes first; once the tour's turn is over.
    @ViewBuilder private var setupKept: some View {
        if client.setupKept, linkLineAllowed, client.hdrNotice.shows == nil, client.tourSession.decided || !tourStore.automatic,
           let place = tourTargets[.trackpad] ?? tourTargets[.stream] {
            let onPad = tourTargets[.trackpad] != nil
            AnyView(SetupKeptCard(mac: client.macName) { withAnimation(.easeOut(duration: 0.2)) { client.settleSetup() } }
                .frame(maxWidth: onPad ? HDRNoticeCard.widest : HDRNoticeCard.inPicture)
                .padding(onPad ? 4 : 24)
                .frame(width: place.width, height: place.height, alignment: onPad ? .bottom : .bottomTrailing)
                .position(x: place.midX, y: place.midY))
                .transition(.opacity.lettingGo)
        }
    }

    private func setupOver() {
        showSetup(false)
        openSettings(at: .tour)
        keyboardBeforeSettings = setupKeyboardAfter
    }

    /// What's New's Open Settings: its card is passed, as by Done, and Settings opens, the keyboard put back
    /// at its Done when it was up before the tour.
    private func tourOpenSettings() {
        guard let run = tour else { return }
        tourStore.save(TourPolicy.passed(run.at, tourStore.memory))
        tourLog("passed \(run.at.rawValue); Open Settings")
        let keyboard = tourKeyboardAfter
        tourKeyboardAfter = false
        endTour()
        openSettings()
        keyboardBeforeSettings = keyboard
    }

    /// A card came on screen (the tour's first, the next, or the same one back from under the
    /// pairing overlay), or the tour went or was put aside under that overlay.
    private func tourCardChanged(_ card: TourTopic?) {
        // Nothing reaches the Mac as input while a card shows (StreamClient.inputPaused).
        client.inputPaused = card != nil || setupAgain
        guard let run = tour else { return }
        if card != nil {
            let since = pictureAt.map { String(format: ", %.2f s after the picture", ProcessInfo.processInfo.systemUptime - $0) } ?? ""
            tourLog("showing \(run.at.rawValue) (\(run.index + 1) of \(run.count))\(since)")
            tourPressLater(run)
        } else {
            tourLog("put aside for the pairing overlay, at \(run.at.rawValue)")
        }
    }

    /// DEBUG `-SillTourPress`: presses a card's Next (or Skip, once) a while after it appears.
    private func tourPressLater(_ run: TourRun) {
        #if DEBUG
        guard let press = TourDebug.current.press else { return }
        let seconds: Double
        let skip: Bool
        switch press {
        case .next(let s): seconds = s; skip = false
        case .skip(let s): seconds = s; skip = !tourSkipPressed
        }
        if skip { tourSkipPressed = true }
        let mark = client.sessionBeganAt
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(seconds))
            guard sameSession(mark), tour?.at == run.at, tourOnScreen else { return }
            tourLog("a stand-in presses \(skip ? "Skip" : run.isLast ? "Done" : "Next")")
            if skip { tourSkip() } else { tourNext() }
        }
        #endif
    }

    /// Settings comes up from the bottom edge and goes back down, as a whole-screen page does
    /// (SettingsPane.openSeconds, closeSeconds); a plain fade under Reduce Motion. Its rows and its ground move as one
    /// (MovedWhole; `.move(edge:)` left the rows standing in place while the ground came). Going, it leaves the touches to the
    /// stream at once.
    private func settingsTransition(height: CGFloat, topInset: CGFloat) -> AnyTransition {
        (reduceMotion ? AnyTransition.opacity : MovedWhole.rising(SettingsPane.travel(height: height, topInset: topInset))).lettingGo
    }

    /// `hidden`: full screen (docs/full-screen-plan.md): no bar, and the stream panel at `room` with no
    /// margin, corner or rim, its letterbox black; the panel is the same view either way (its input view stays
    /// first responder, a composition and a coast go on), so its frame animates. `screen`: this layout's size.
    /// `preview`: the swipe in's picture of the shown layout: the bar alone, which carries its own background;
    /// nothing under it, the picture's place (RevealCut.landscape), is drawn. `side`: the Duo's cover sideways, the
    /// camera's column the area under the bar reaches into while the bar shows (StreamScreen's `coverSide`). `discTop`: there
    /// too, how much lower the picture starts while iOS's disc hangs from the camera (CameraCorner.discInset). `beside`: the
    /// preview's sides past the safe area, which the bar's colour covers there as it does once it has landed.
    private func landscape(bar plain: BarMetrics, width: CGFloat, fold: FoldInfo, screen: CGSize, hidden: Bool = false,
                           room: CGRect = .zero, preview: Bool = false, side: CoverSide? = nil, discTop: CGFloat = 0,
                           beside: EdgeInsets = EdgeInsets()) -> some View {
        // Spotlight on its side (issue #549): a button after Keyboard where the bar holds it at no cost, else the Menus
        // pull-down's first item (DuoPosture.spotlightPlace; DEBUG `-SillSpotlightPlace bar|menus` puts it there anyway).
        let aa = aaInBar
        let spotlight = Self.spotlightPlace(desktop: client.active == .desktop, menus: client.menus.hasMenus, textSize: aa, width: width,
                                            fold: fold, bar: plain)
        // The book pose (docs/iphone-duo-plan.md, (a)): nothing on the fold's band; elsewhere as before.
        // Around iOS's pill at the inner display's front camera the bar parts instead (BarParting), with the buttons it has at rest.
        let parting = barParting(plain, screen: screen, fold: fold, barShows: !hidden,
                                 before: 1 + (aa ? 1 : 0) + (client.menus.hasMenus ? 1 : 0) + (spotlight == .bar ? 1 : 0))
        let (cleared, stripWidth) = parting != nil ? (plain, nil)
            : plain.clearing(fold, width: width, spotlightBeside: spotlight == .bar && client.menus.hasMenus && aa)
        // Apps, Menus while the Mac sent some, Aa (where the bar has it), Keyboard, Desktop, Settings, and Spotlight where it is in the
        // bar, beside the thumbnails, which give way first where the window is narrow (DuoPosture.barRoom). The Mac's sound has no
        // button: Send Audio and Mute are the Settings panel's switches (Noah, 2026-10-27).
        let buttons = DuoPosture.barButtons + (client.menus.hasMenus ? 1 : 0) + (spotlight == .bar ? 1 : 0) - (aa ? 0 : 1)
        let (bar, thumbnails) = parting != nil || stripWidth != nil ? (cleared, true)
            : cleared.holding(buttons: buttons, width: width - 2 * cleared.padding, aaLeft: !aa && spotlight != .bar)
        // The Duo's cover sideways (Noah, 2026-12-20, "Do 1"): the area under the bar, its picture, letterbox, gestures
        // and drawer, on into the camera's column to the screen's edge, with the other edge's margin; what iOS keeps of
        // the column above the picture's panel (the box's last points under the bar) left out of its black and the
        // drawer's dim, so nothing is drawn or touched there. Full screen has its room (CameraCorner.fullScreenPicture);
        // the swipe in's preview draws nothing there. Reaching in, the picture's panel is edge to edge: no margin, square
        // corners (CoverSide.edgeToEdge; Noah, 2026-12-21).
        let reach = hidden || preview ? 0 : side?.reach(pictureTop: Self.sidePictureTop) ?? 0
        let hole = reach > 0 ? side?.hole(areaTop: bar.height, areaWidth: width + reach, pictureTop: Self.sidePictureTop) : nil
        let edgeToEdge = !hidden && !preview && side?.edgeToEdge(barBottom: Self.sidePictureTop) == true
        return VStack(spacing: 0) {
            if !hidden {
                TopBar(client: client, metrics: bar, stripWidth: stripWidth, parting: parting,
                       colourEdges: fold.barReachesEnds ? [.top, .horizontal] : .top,
                       colourBeside: fold.barReachesEnds ? beside : EdgeInsets(), drawerOpen: $drawerOpen,
                       keyboardShown: $keyboardShown,
                       textScale: $textScale, scaleOpen: $scaleOpen, windowMenu: $windowMenu,
                       settingsOpen: settingsOpen, aaInBar: aa,
                       thumbnails: thumbnails,
                       spotlight: spotlight,
                       toggleKeyboard: { overlay.toggleKeyboard() },
                       setSettings: { setSettings($0, restoreKeyboard: $1) },
                       menusOpened: menusOpened, menusClosed: menusClosed)
                    .modifier(PushedControls(push: push, way: .up))
                    .transition(chromeTransition)
            }
            contentArea(screen: screen, hidden: hidden, room: room, preview: preview, hole: hole, edgeToEdge: edgeToEdge, discTop: discTop)
                .padding(side?.edge == .trailing ? .trailing : .leading, -reach)
                #if DEBUG
                // `-SillSmallTrackpad`, the mockups of the Duo open flat on its side alone.
                .modifier(SmallTrackpadSide(mock: !hidden && !preview && plain.height == BarMetrics.regular.height && fold == .known(nil)
                                                ? SmallTrackpadMock.current : nil,
                                            controls: SmallTrackpadControls(client: client, latched: $latched, locked: $locked,
                                                                            windowMenu: $windowMenu, keyboardShown: keyboardShown,
                                                                            toggleKeyboard: { overlay.toggleKeyboard() })))
                #endif
        }
        // The bar pushed off the top (PushAway): from anywhere on it, or by the handle at its foot, which takes a tap in the margin
        // its buttons leave there and the one round the picture. Its fade is its own: the picture never moves with it.
        .overlay(alignment: .top) {
            ZStack(alignment: .top) {
                if pushOffered, !hidden, !preview {
                    let foot = (bar.height - bar.buttonHeight) / 2, room = bar.height + (shownInsets?.top ?? 0) + 8
                    PushPad(way: .up) { pushMoved($0, travel: $1, speed: $2, room: room) }
                        .frame(height: bar.height + 8)
                        .allowsHitTesting(false)
                        .overlay(alignment: .bottom) {
                            // The pill in the black between the bar and the picture, as upright: on the bar the thumbnails'
                            // badges, 4 pt from its foot, would scroll under it. On the bar where the picture leaves no black.
                            PushHandle(lowered: edgeToEdge ? -4 : foot / 2) { pushTapped(room: room) }
                                .frame(width: PushAway.tapWidth, height: foot + 8)
                        }
                        .modifier(PushedControls(push: push, way: .up))
                        .transition(.opacity.lettingGo)
                }
            }
            .animation(.easeOut(duration: 0.18), value: pushOffered)
        }
    }

    /// Spotlight's place in a landscape bar `width` wide with these metrics (DuoPosture.spotlightPlace); DEBUG
    /// `-SillSpotlightPlace bar|menus` (ContentView's contract) puts it there whatever the room, while the Desktop streams,
    /// so the harness can photograph each placement in each pose.
    static func spotlightPlace(desktop: Bool, menus: Bool, textSize: Bool, width: CGFloat, fold: FoldInfo, bar: BarMetrics) -> DuoPosture.SpotlightPlace {
        #if DEBUG
        if desktop, let forced = UserDefaults.standard.string(forKey: "SillSpotlightPlace").flatMap(DuoPosture.SpotlightPlace.init(rawValue:)) {
            return forced
        }
        #endif
        return DuoPosture.spotlightPlace(desktop: desktop, menus: menus, textSize: textSize, width: width, fold: fold, padding: bar.padding, gap: bar.gap,
                                         buttonWidth: bar.buttonWidth, compactButtonWidth: BarMetrics.compact.buttonWidth,
                                         thumbWidth: bar.thumbWidth)
    }

    /// `largerKeyboard`: Larger Picture's keyboard on a phone (see `body`), nil otherwise. `hidden`, `room`,
    /// `preview`: full screen's, as `landscape`'s.
    private func portrait(_ duo: DuoLayout, metrics: PortraitMetrics, largerKeyboard: CGFloat? = nil, hidden: Bool = false,
                          room: CGRect = .zero, preview: Bool = false, cover: (PhonePortraitLayout.Column, CGFloat)? = nil, laptopPlace: CGRect? = nil) -> some View {
        PortraitStreamScreen(client: client, metrics: metrics, drawerOpen: $drawerOpen,
                             drawerSearchPending: $drawerSearchPending,
                             keyboardShown: $keyboardShown,
                             textScale: $textScale, scaleOpen: $scaleOpen, windowMenu: $windowMenu,
                             latched: $latched, locked: $locked, overlay: overlay,
                             settingsOpen: settingsOpen,
                             setSettings: { setSettings($0, restoreKeyboard: $1) },
                             menusOpened: menusOpened, menusClosed: menusClosed,
                             onPanelSize: { if !preview { panels.report($0, by: duo) } },
                             linkLine: streamLine,
                             linkLineLines: streamLineLines,
                             largerKeyboard: largerKeyboard,
                             cover: cover?.0, coverScreen: cover?.1 ?? 0,
                             zoom: zoom,
                             hidden: hidden, room: room, aaInBar: aaInBar, preview: preview, tour: TourPolicy.clearsLaptopKeyboard(tour), tourReads: tour != nil, laptopPlace: laptopPlace,
                             chromeTransition: chromeTransition,
                             showChrome: { showChrome(by: "an assistive technology") },
                             push: push, pushOffered: pushOffered,
                             pushMoved: { pushMoved($0, travel: $1, speed: $2, room: $3) }, pushTapped: { pushTapped(room: $0) },
                             openSettingsAt: { openSettings(at: $0) })
    }

    /// The stream panel's shape: rounded inside its margin, square while full screen.
    private func streamShape(_ hidden: Bool) -> RoundedRectangle { RoundedRectangle(cornerRadius: hidden ? 0 : 12, style: .continuous) }

    /// Under the bar: the stream panel and the drawer (Settings covers the whole screen: StreamScreen's `body`).
    /// In the swipe in's preview, nothing at
    /// all: it is the picture's place (RevealCut.landscape), so no pane, rim, margin or black can come in with
    /// the bar, by construction (Noah, 2026-11-12: "no bezel gets rendered above or below the controls until
    /// they are fully summoned").
    @ViewBuilder
    private func contentArea(screen: CGSize, hidden: Bool, room: CGRect, preview: Bool, hole: CGRect? = nil,
                             edgeToEdge: Bool = false, discTop: CGFloat = 0) -> some View {
        if preview {
            Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            liveContentArea(screen: screen, hidden: hidden, room: room, hole: hole, edgeToEdge: edgeToEdge, discTop: discTop)
        }
    }

    /// `hole`: the Duo's cover sideways, what iOS keeps of the camera's column under the bar, in this area's space
    /// (CoverSide.hole): its black and the drawer's dim leave it out and take no touch there. Only those two: the
    /// picture's panel starts below it, and a clip of the whole area would mask the video's layer. `edgeToEdge`: the
    /// Duo's cover sideways reaching into the column (CoverSide.edgeToEdge): the panel is the whole area, square, its
    /// letterbox black, as Full Screen's. `discTop`: how much lower the picture's panel starts for iOS's disc, the Mac told as without.
    private func liveContentArea(screen: CGSize, hidden: Bool, room: CGRect, hole: CGRect? = nil, edgeToEdge: Bool = false,
                                 discTop: CGFloat = 0) -> some View {
        // Square and black, without a rim: Full Screen, and the cover's panel edge to edge.
        let square = hidden || edgeToEdge
        // A layout on its side has no key row, so nothing typed or clicked in it carries what the portrait
        // row latched or locked (ModifierLock.carried, #268).
        let keys = ModifierLock.keyRowOnScreen(upright: false, controlsHidden: hidden, rowDisplaced: false)
        return ZStack(alignment: .topLeading) {
            HoleFill(color: .black, hole: hole)

            ZStack {
                // Scaled and moved by the picture's zoom, inside the clip below.
                ZoomedStreamView(client: client, zoom: zoom, videoSize: client.videoSize)
                #if DEBUG
                if HarnessPictureFill.on { HarnessPictureFill(videoSize: client.videoSize) }
                #endif
                // Same frame as the video, so a touch maps straight onto the streamed frame (through the
                // zoom, StreamZoom.unzoomedPoint).
                InputOverlay(videoSize: client.videoSize,
                             send: { client.sendInput($0) },
                             setOwnPointer: { client.setOwnPointer($0, from: $1) },
                             proxy: overlay,
                             isKeyboardShown: $keyboardShown,
                             latchedModifiers: ModifierLock.carried(latched, keyRowOnScreen: keys),
                             lockedModifiers: ModifierLock.carried(locked, keyRowOnScreen: keys),
                             onModifiersConsumed: { latched = ModifierLock.spent(locked: locked) },
                             sendGesture: { client.sendGesture($0, fingers: $1) },
                             pen: client.penLink,
                             dictatedBreaks: client.dictatedBreakLink,
                             macRepeatsKeys: { KeyTyping.macRepeats(keyRepeat: client.hostKeyRepeat) },
                             macTakesPinch: { PinchRouting.macTakes(client.hostPinch) },
                             macHasISOKeys: { ISOKeys.macHasThem(keyRepeat: client.hostKeyRepeat) },
                             macHasLanguageKeys: { LanguageKeys.macHasThem(keyRepeat: client.hostKeyRepeat) },
                             macSwitching: { client.macSwitching },
                             readZoom: { [zoom] in zoom.zoom },
                             writeZoom: { [zoom] in zoom.set($0) },
                             native: client.nativeTouchLink)
                // Trackpad mode (TouchMode, #178): the whole picture is the Mac's trackpad, over the input view,
                // which still takes the Pencil, iPadOS's pointer and the keyboard (`pointerTouch`). Its clicks carry
                // the key row's latch and lock as the input view's touches do: none here, on the device's side (#268).
                if TouchMode.stored(touchModeRaw) == .trackpad {
                    TrackpadView(send: { client.sendInput($0) },
                                 setPointer: { client.setOwnPointer($0, from: .trackpad) },
                                 feed: { let f = client.pointerFeedState; return (f.anchor, f.reseeds) },
                                 onFingers: { client.trackpadFingers($0) },
                                 latched: ModifierLock.carried(latched, keyRowOnScreen: keys),
                                 onModifiersConsumed: { latched = ModifierLock.spent(locked: locked) },
                                 locked: ModifierLock.carried(locked, keyRowOnScreen: keys),
                                 verticalSpan: nil,
                                 sendGesture: { client.sendGesture($0, fingers: $1) },
                                 overPicture: true,
                                 pointerTouch: { [overlay] in overlay.view?.takePointerTouch($0, $1, with: $2) },
                                 // A palm resting here while the Pencil draws on the picture under it (PenStrokes.Palm, #175) says nothing.
                                 fingersSilent: { client.fingersSilent(strokeBeganAt: $0) })
                }
                // While the touch controller is on (`touchPad`, over the layouts) the picture under it takes no touch
                // (TouchPadRoom.pictureTakesTouches): this lies over the input view and the trackpad, and only the
                // controller's controls answer. The bar, Settings, full screen's swipe in and the shake are not the picture's.
                PictureTouchGate()
            }
            // Keyboard for Text Fields: on its side, a field tapped low on the picture comes into view over the keyboard.
            .modifier(TextFieldInView(overlay.textFields))
            // Full screen's letterbox is black, as a film's (and edge to edge on the cover); the panel's own grey otherwise.
            .background(square ? Color.black : Palette.panel)
            // A locked Mac: its cover over the picture (LockedMac), under the link's line.
            .overlay { LockedMacShade(client: client) }
            // A recording's count and light (#284), over the cover too: it records what the Mac sends.
            .overlay { RecordingLight(client: client, linkLineShown: streamLine != nil) }
            .overlay(alignment: .top) { LinkLineView(text: streamLine, lines: streamLineLines) }
            // Full screen: the picture as one element for VoiceOver, Switch Control and Voice Control.
            .overlay { HiddenPictureElement(hidden: hidden, mac: client.macName.isEmpty ? String(localized: "The Mac") : client.macName,
                                            show: { showChrome(by: "an assistive technology") }) }
            .clipShape(streamShape(square))
            .overlay(streamShape(square).strokeBorder(Color.white.opacity(square ? 0 : 0.09), lineWidth: 1))
            .modifier(PushedPicture(push: push, video: client.videoSize))
            .tourTarget(.stream)
            .padding(.top, discTop)
            // The panel itself, inside the padding below, with what it gives iOS's disc: the size the host fits the Mac window to.
            .onGeometryChange(for: CGSize.self, of: { $0.size }, action: { panels.report($0, by: DuoLayout.of(screen)) })
            // 8 pt all round (none edge to edge); full screen, the room (the panel's frame is the room, in this area's space).
            .padding(hidden ? EdgeInsets(top: room.minY, leading: room.minX, bottom: max(0, screen.height - room.maxY),
                                         trailing: max(0, screen.width - room.maxX))
                            : edgeToEdge ? EdgeInsets() : EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))

            // The dim comes after the overlay on purpose: with the drawer open a tap on the dim
            // closes the drawer instead of clicking the Mac.
            if drawerOpen {
                HoleFill(color: .black.opacity(0.58), hole: hole)
                    .onTapGesture { withAnimation(.easeOut(duration: 0.18)) { drawerOpen = false } }
                    .accessibilityHidden(true)
                    .transition(.opacity.lettingGo)

                AppDrawer(client: client, drawerOpen: $drawerOpen, searchPending: $drawerSearchPending)
                    .frame(width: 380)
                    .frame(maxHeight: .infinity)
                    .padding(.leading, 22)
                    .padding(.top, 8)
                    .padding(.bottom, 14)
                    .transition(.opacity.lettingGo)
            }

        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Keeps `lingers` true from when `live` does until SystemDots.lingers seconds after it no longer is; live again meanwhile, it
/// stays. What is drawn goes by either (StreamScreen's `dotShows`), so it changes once as one starts and once after it stopped.
private struct DotLinger: ViewModifier {
    let live: Bool
    @Binding var lingers: Bool

    func body(content: Content) -> some View {
        content.task(id: live) {
            if !live, lingers { try? await Task.sleep(for: .seconds(SystemDots.lingers)) }
            if !Task.isCancelled { lingers = live }
        }
    }
}

#if DEBUG
/// `-SillSlowMotion F` (ContentView's contract): every motion on the stream screen F times slower, SwiftUI's (each
/// transaction's animation) and Core Animation's (the scene's windows' layers, UIKit's animations and the keyboard's
/// in this process), so the harness, which photographs one still a launch, can catch a motion's frames at their waits.
struct SlowMotion: ViewModifier {
    static let factor: Double = max(1, UserDefaults.standard.double(forKey: "SillSlowMotion"))

    func body(content: Content) -> some View {
        if Self.factor > 1 {
            content
                .transaction { transaction in
                    if let animation = transaction.animation { transaction.animation = animation.speed(1 / Self.factor) }
                }
                .onAppear {
                    let windows = UIApplication.shared.connectedScenes.flatMap { ($0 as? UIWindowScene)?.windows ?? [] }
                    windows.forEach { $0.layer.speed = Float(1 / Self.factor) }
                    print("harness: slow motion, \(Self.factor)× slower, \(windows.count) windows")
                }
        } else {
            content
        }
    }
}
#endif

// MARK: - The link's line

/// The line over the stream while the link cannot carry the quality (docs/remote-bundle-plan.md §6.7):
/// a capsule at the top centre of the stream panel, 8 pt inside its top edge and at most the panel's
/// width less 32 pt, footnote text on the bar's colour; two lines at most, the text no larger than
/// xxLarge. It never takes a touch meant for the Mac, and comes and goes with a fade (with Reduce
/// Motion too). VoiceOver hears it once a spell (StreamScreen.updateLinkLine) and can read it here.
/// In the iPhone Duo's book pose it is centred on the leading page instead, off the fold
/// (docs/iphone-duo-plan.md).
struct LinkLineView: View {
    let text: String?
    /// Two lines for the link's words; the off-console view's take three (docs/off-console-plan.md).
    var lines = 2
    /// The Duo's hinge (iOS 27.1): with the fold, where the line goes.
    @Environment(\.duoEnvironment) private var duoEnvironment
    var body: some View {
        GeometryReader { geo in
            let page = DuoPosture.leadingPage(DuoPosture.read(geo, duoEnvironment).info(in: geo.size))
            line
                .frame(width: page ?? geo.size.width)
                .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .allowsHitTesting(false)
    }

    private var line: some View {
        ZStack {
            if let text {
                Text(text)
                    .font(.footnote)
                    .foregroundStyle(Palette.text)
                    .multilineTextAlignment(.center)
                    .lineLimit(lines)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Capsule(style: .continuous).fill(Palette.bar.opacity(0.92)))
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    .statsKeepOff()
                    .transition(.opacity.lettingGo)
                    .accessibilityAddTraits(.isStaticText)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .frame(maxWidth: .infinity, alignment: .top)
        .allowsHitTesting(false)
        .animation(.easeOut(duration: 0.2), value: text)
    }
}

#if DEBUG
/// Opens the menu of the key row's Sound for a photo: the harness has no finger, and UIKit has no public way to open the menu of a
/// long press. DEBUG alone. The key is the lowest control on the screen that has a menu.
@MainActor private enum SoundMenuHarness {
    static func open() {
        func controls(_ view: UIView) -> [UIControl] {
            ((view as? UIControl).map { [$0] } ?? []).filter { $0.contextMenuInteraction != nil } + view.subviews.flatMap(controls)
        }
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        let lowest = windows.flatMap(controls).max { $0.convert($0.bounds, to: nil).minY < $1.convert($1.bounds, to: nil).minY }
        let selector = NSSelectorFromString("_presentMenuAtLocation:")
        guard let key = lowest, let menu = key.contextMenuInteraction, menu.responds(to: selector) else {
            print("harness: no key with a menu to open"); return
        }
        print("harness: the menu of the key at \(key.convert(key.bounds, to: nil)) opened")
        typealias Present = @convention(c) (AnyObject, Selector, CGPoint) -> Void
        unsafeBitCast(menu.method(for: selector), to: Present.self)(menu, selector, CGPoint(x: key.bounds.midX, y: key.bounds.midY))
    }
}
#endif

/// "Sound is off for every device" (SoundKey) or what a key the Mac did has to say (KeyRowMac) over the picture, its symbol before it, `top` from the picture's top and in its
/// middle; on the Duo half folded like a book, on the leading page, as the link's line. It takes no touch.
private struct NoticeLine: View {
    let symbol: String
    let text: String
    let top: CGFloat
    @Environment(\.duoEnvironment) private var duoEnvironment

    var body: some View {
        GeometryReader { geo in
            let page = DuoPosture.leadingPage(DuoPosture.read(geo, duoEnvironment).info(in: geo.size))
            HStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 16, weight: .medium)).accessibilityHidden(true)
                Text(text).font(.subheadline.weight(.medium)).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(Palette.text)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            // As round as a capsule at one line and at two, and no rounder at the four a Mac's longest sentence takes.
            .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Palette.bar))
            .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .statsKeepOff()     // Stats for Nerds never covers it (StatsOverlay)
            .accessibilityElement(children: .combine)
            .frame(maxWidth: 520)
            .padding(.horizontal, 16)
            .padding(.top, top)
            .frame(width: page ?? geo.size.width)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Under Settings

/// The stream screen's layouts while Settings covers them (docs/settings-pane-plan.md): hidden from VoiceOver and
/// the other assistive technologies, and otherwise as if the modifier were not there (iOS 18's `isEnabled:`, as
/// PortraitStreamScreen's `accessibilityHidden(while:)`: a plain `accessibilityHidden(false)` would show what the
/// layouts hide themselves). The same views either way, so nothing under the pane is built anew. Before iOS 18
/// the pane's modal trait alone keeps VoiceOver in it, as it kept it in the panel.
private struct HiddenUnderSettings: ViewModifier {
    let hidden: Bool
    @ViewBuilder func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.accessibilityHidden(true, isEnabled: hidden)
        } else {
            content
        }
    }
}

// MARK: - A locked Mac's cover

/// What covers the stream while the Mac shows nothing of itself (`StreamClient.lockShade`, LockedMac,
/// docs/locked-mac-plan.md): an opaque panel with why, then after the unlock "Unlocking…" until its
/// picture's first keyframe. The picture under it was removed at the lock (HEVCDisplayView.blank), and the
/// Mac streams a black placeholder meanwhile. It takes no touch: a paired device's keys and taps still
/// reach a locked screen, where the Mac takes them; off console the Mac drops them. VoiceOver reads it as
/// one element.
struct LockedMacShade: View {
    @ObservedObject var client: StreamClient

    var body: some View {
        ZStack {
            if let shade = client.lockShade {
                Palette.panel
                VStack(spacing: 10) {
                    if shade == .unlocking {
                        ProgressView().tint(Palette.muted)
                    } else {
                        Image(systemName: shade == .locked(.otherUser) ? "person.2.fill" : "lock.fill")
                            .font(.system(size: 28))
                            .foregroundStyle(Palette.muted)
                            .accessibilityHidden(true)
                    }
                    Text(LockedMac.title(mac: client.macName, shade: shade))
                        .font(.headline)
                        .foregroundStyle(Palette.text)
                        .multilineTextAlignment(.center)
                    if let detail = LockedMac.detail(shade: shade, paired: client.settings.host?.sessionPaired) {
                        Text(detail)
                            .font(.subheadline)
                            .foregroundStyle(Palette.muted)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(24)
                .frame(maxWidth: 440)
                .statsKeepOff()
                .accessibilityElement(children: .combine)
                .transition(.opacity.lettingGo)
            }
        }
        .allowsHitTesting(false)
        .animation(.easeOut(duration: 0.2), value: client.lockShade)
    }
}

// MARK: - Top bar

/// The landscape top bar's numbers. The inner display gets the Main board's roomy bar; the outer
/// display gets the Laptop board's compact one, which is 8 pt shorter and tighter all round — on a
/// 500 pt tall screen the bar is a sixth of everything there is, so every point it gives back is a
/// point of Mac. Every bar carries the Aa control (Noah, 2026-09-22: both orientations); it takes
/// one button's width and unfolds over its neighbours only while touched.
struct BarMetrics {
    let height: CGFloat
    let padding: CGFloat
    let gap: CGFloat
    let buttonWidth: CGFloat
    let buttonHeight: CGFloat
    let buttonSpacing: CGFloat      // between a button's icon and its label
    let thumbWidth: CGFloat
    let thumbHeight: CGFloat
    let thumbRadius: CGFloat
    let thumbSpacing: CGFloat
    let thumbPad: CGFloat
    let thumbFade: Double
    let showsTextSize: Bool

    /// The symbols sit in a box this tall, the gear's height, the tallest of them, so the words under them share one line, as a
    /// tab bar's do (2026-12-24; the keyboard's symbol is a third lower, and its word stood 2 to 4 pt over Settings).
    static func iconBox(symbol: CGFloat) -> CGFloat { symbol + 1 }
    /// The symbols' size in every landscape bar.
    static let icon: CGFloat = 22
    /// How far a label may shrink to stay whole in its button. English fits at its own size; German's Einstellungen is 72 points
    /// at 11 and has 52 on the narrowest button (0.85 cut it off on the open Duo, 2026-12-26).
    static let labelShrink: CGFloat = 0.7

    static let regular = BarMetrics(height: 86, padding: 22, gap: 12,
                                    buttonWidth: 66, buttonHeight: 66, buttonSpacing: 4,
                                    thumbWidth: 104, thumbHeight: 66, thumbRadius: 10,
                                    thumbSpacing: 16, thumbPad: 10, thumbFade: 0.86,
                                    showsTextSize: true)

    static let compact = BarMetrics(height: 78, padding: 14, gap: 12,
                                    buttonWidth: 64, buttonHeight: 58, buttonSpacing: 3,
                                    thumbWidth: 92, thumbHeight: 58, thumbRadius: 9,
                                    thumbSpacing: 14, thumbPad: 10, thumbFade: 0.88,
                                    showsTextSize: true)
}

private struct TopBar: View {
    @ObservedObject var client: StreamClient
    let metrics: BarMetrics
    /// The book pose: the strip's width, so that it ends short of the fold (BarMetrics.clearing);
    /// nil: it takes the room there is, as before.
    var stripWidth: CGFloat? = nil
    /// Around iOS's pill (BarParting): the thumbnails take what the buttons before it leave.
    var parting: BarParting? = nil
    /// The edges its colour runs to past the safe area (FoldInfo.barReachesEnds), and the swipe in's preview's sides,
    /// where there is no safe area to run past.
    var colourEdges: Edge.Set = .top
    var colourBeside = EdgeInsets()
    @Binding var drawerOpen: Bool
    @Binding var keyboardShown: Bool
    @Binding var textScale: Double?
    @Binding var scaleOpen: Bool
    @Binding var windowMenu: UInt32?
    let settingsOpen: Bool
    /// Whether the bar has Aa (AaButton.inBar): with it hidden, the thumbnails take its room, or Spotlight does.
    let aaInBar: Bool
    /// Whether the bar has room for thumbnails beside its buttons (`DuoPosture.barRoom`).
    let thumbnails: Bool
    /// Where Spotlight is (DuoPosture.spotlightPlace): a button after Keyboard, Menus' first item, or nowhere.
    let spotlight: DuoPosture.SpotlightPlace
    let toggleKeyboard: () -> Void
    /// Opens or closes the Settings panel; the second argument says whether closing puts the
    /// keyboard back (see `StreamScreen.setSettings`).
    let setSettings: (_ open: Bool, _ restoreKeyboard: Bool) -> Void
    /// The Menus pull-down opened and went (see `StreamScreen.menusOpened`).
    let menusOpened: () -> Void
    let menusClosed: () -> Void

    /// The fold's room before a button of the parted bar, counted from the pill (BarParting.pastFold).
    private func foldGap(_ fromPill: Int) -> CGFloat {
        guard let parting, parting.pastFold == fromPill else { return 0 }
        return parting.foldGap
    }

    var body: some View {
        let beside = spotlight == .bar ? 1 : 0      // the buttons between Keyboard and Desktop
        return HStack(spacing: metrics.gap) {
            button(open: drawerOpen, symbol: "magnifyingglass", label: String(localized: "Apps"),
                   accessibilityLabel: drawerOpen ? String(localized: "Close the app list") : String(localized: "Open the app list"),
                   action: {
                       setSettings(false, false)
                       withAnimation(.easeOut(duration: 0.18)) { drawerOpen.toggle() }
                   })

            if thumbnails {
                WindowStrip(client: client, width: metrics.thumbWidth, height: metrics.thumbHeight,
                            radius: metrics.thumbRadius, spacing: metrics.thumbSpacing,
                            pad: metrics.thumbPad, fade: metrics.thumbFade, menuFor: $windowMenu)
                    .opacity(scaleOpen ? 0.2 : 1)      // the ruler is centred on Aa and reaches over the strip's end
                    .allowsHitTesting(!scaleOpen)
                    .frame(width: stripWidth)
                    .tourTarget(.strip, inset: WindowStrip.tourBand(pad: metrics.thumbPad))
                    .transition(.opacity.lettingGo)
            }
            // The book pose: the fold's band, and nothing on it, between the strip and the buttons.
            if stripWidth != nil { Spacer(minLength: 0) }

            // The Mac's menus of the streamed app, next to the thumbnails because they are the picked
            // window's app's. Only while the Mac sent some: with none the strip takes its room back.
            if client.menus.hasMenus {
                MacMenuButton(client: client, width: metrics.buttonWidth, height: metrics.buttonHeight,
                              spacing: metrics.buttonSpacing, iconBox: BarMetrics.iconBox(symbol: BarMetrics.icon),
                              onOpen: menusOpened, onClose: menusClosed,
                              spotlight: spotlight == .menus ? { Spotlight.press(send: { client.sendInput($0) }) } : nil)
                    .padding(.leading, foldGap(beside + (aaInBar ? 3 : 2)))
                    .opacity(scaleOpen ? 0 : 1)    // under the Aa ruler, as the buttons after Aa
                    .allowsHitTesting(!scaleOpen)
                    .transition(.opacity.lettingGo)
            }

            // Text size: the host sizes the Mac window to the panel divided by this scale, so a
            // bigger number means a smaller Mac window and bigger text here. The slider unfolds to
            // the right, over the two buttons after it, which fade while it is open.
            // With Hide Aa When It Can’t Be Used on, only while it can be (AaButton).
            if aaInBar {
                TextScaleControl(scale: $textScale, open: $scaleOpen,
                                 width: metrics.buttonWidth, height: metrics.buttonHeight,
                                 pointsPerStep: metrics.buttonHeight >= 60 ? 44 : 40,
                                 iconBox: BarMetrics.iconBox(symbol: BarMetrics.icon), iconSpacing: metrics.buttonSpacing,
                                 offered: client.textScaleOffersOff, available: client.textScaleSelectable,
                                 unavailableHint: client.textScaleUnavailableHint)
                    .padding(.leading, foldGap(beside + 2))
                    .zIndex(scaleOpen ? 1 : 0)      // the ruler over its neighbours, as TextScaleControl has it
                    .transition(.opacity.lettingGo)
            }

            button(open: keyboardShown, symbol: "keyboard", label: String(localized: "Keyboard"),
                   accessibilityLabel: keyboardShown ? String(localized: "Hide the keyboard") : String(localized: "Show the keyboard"),
                   action: { setSettings(false, false); toggleKeyboard() })
                .padding(.leading, foldGap(beside + 1))
                .opacity(scaleOpen ? 0 : 1)
                .allowsHitTesting(!scaleOpen)

            // Spotlight on the Mac, exactly ⌘Space, while the Desktop streams, where the bar holds it (issue #549; upright
            // it is in the key row, before Keyboard). A layout on its side has no key row, so no latch to spend.
            if spotlight == .bar {
                button(open: false, symbol: Spotlight.symbol, label: String(localized: "Spotlight"), accessibilityLabel: String(localized: "Open Spotlight on the Mac"),
                       action: { setSettings(false, false); Spotlight.press(send: { client.sendInput($0) }) })
                    .padding(.leading, foldGap(1))
                    .opacity(scaleOpen ? 0 : 1)
                    .allowsHitTesting(!scaleOpen)
                    .transition(.opacity.lettingGo)
            }

            // The Desktop on the Mac's stop it shows, and with two stops or more the next at a tap
            // (DesktopDisplays): "Desktop 2", a dot per stop while the Desktop streams.
            let desktop = client.desktopButton
            button(open: client.active == .desktop, symbol: desktop.symbol, label: desktop.label,
                   accessibilityLabel: desktop.accessibilityLabel,
                   action: { client.tapDesktop() })
                .desktopStops(desktop, inset: metrics.buttonHeight >= 60 ? 5 : 3.5)
                .opacity(scaleOpen ? 0 : 1)
                .allowsHitTesting(!scaleOpen)
                .tourTarget(.desktop)
                .padding(.leading, parting?.pillGap ?? 0)

            // Leave's old slot: Disconnect is the Settings panel's pinned last row now.
            button(open: settingsOpen, symbol: "gearshape", label: String(localized: "Settings"),
                   accessibilityLabel: settingsOpen ? String(localized: "Close settings")
                       : client.macName.isEmpty ? String(localized: "Settings for the Mac") : String(localized: "Settings for \(client.macName)"),
                   action: { setSettings(!settingsOpen, true) })
                .opacity(scaleOpen ? 0 : 1)
                .allowsHitTesting(!scaleOpen)
                .tourTarget(.settings)
                .padding(.trailing, parting?.endGap ?? 0)
        }
        .animation(.easeOut(duration: 0.16), value: scaleOpen)
        .animation(.easeOut(duration: 0.18), value: client.menus.hasMenus)
        .animation(.easeOut(duration: 0.18), value: spotlight)
        .animation(.easeOut(duration: 0.18), value: aaInBar)
        .frame(height: metrics.height)
        .padding(.horizontal, metrics.padding)
        // The bar's colour runs to the screen's edges, the top and, on an iPhone on its side, both ends; its contents
        // stay inside the safe area.
        .background(Palette.bar
            .padding(.leading, -colourBeside.leading)
            .padding(.trailing, -colourBeside.trailing)
            .ignoresSafeArea(edges: colourEdges))
        #if DEBUG
        .keyboardTrapProbe("the bar")       // where it is drawn, for the keyboard trap's record (KeyboardTrap)
        #endif
    }

    private func button(open: Bool, symbol: String, label: String, accessibilityLabel: String,
                        action: @escaping () -> Void) -> some View {
        BarButton(open: open, width: metrics.buttonWidth, height: metrics.buttonHeight,
                  accessibilityLabel: accessibilityLabel, action: action) {
            VStack(spacing: metrics.buttonSpacing) {
                Image(systemName: symbol)
                    .font(.system(size: BarMetrics.icon))
                    .foregroundStyle(open ? Palette.accent : Palette.text)
                    .frame(height: BarMetrics.iconBox(symbol: BarMetrics.icon))
                Text(label)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(open ? Palette.accent : Palette.barLabel)
                    .lineLimit(1)
                    .minimumScaleFactor(BarMetrics.labelShrink)
                    .padding(.horizontal, 2)
            }
        }
    }
}

// MARK: - Spotlight

/// Spotlight on the Mac: exactly ⌘Space, down then up. Whatever modifiers are latched never join
/// it — the button means Spotlight, not "space with whatever happens to be held".
enum Spotlight {
    /// The sparkle magnifier where the system has it. The Apps button already uses the plain
    /// magnifier, so the fallback must still look different from it.
    static let symbol: String = UIImage(systemName: "sparkle.magnifyingglass") != nil
        ? "sparkle.magnifyingglass" : "magnifyingglass.circle"

    static func press(send: (InputEvent) -> Void) {
        KeyChord.spotlight.forEach(send)
    }
}

/// A bar button: 66×66 in the roomy top bar, 64×58 in the compact one and the portrait window bar,
/// 56×50 with a 14 pt radius in the outer display's portrait bar, and 50 pt tall with its share of
/// the row's width in a phone's row 1.
struct BarButton<Content: View>: View {
    let open: Bool
    let width: CGFloat
    let height: CGFloat
    let radius: CGFloat
    let accessibilityLabel: String
    let action: () -> Void
    let content: () -> Content

    init(open: Bool, width: CGFloat = 66, height: CGFloat = 66, radius: CGFloat = 16,
         accessibilityLabel: String,
         action: @escaping () -> Void, @ViewBuilder content: @escaping () -> Content) {
        self.open = open
        self.width = width
        self.height = height
        self.radius = radius
        self.accessibilityLabel = accessibilityLabel
        self.action = action
        self.content = content
    }

    var body: some View {
        Button(action: action) {
            content()
                .frame(width: width, height: height)
                .background(RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(open ? Palette.controlOpen : Palette.control))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
    }
}

extension View {
    /// The Desktop button beyond its label and symbol (DesktopDisplays.button), on a Mac with two stops or
    /// more: VoiceOver's value ("Display 2 of 3, DELL U2723QE") and hint ("Shows the next display." while
    /// a tap steps), and the stops' dots, the shown one filled ("3/7" from seven), over the button's bottom
    /// margin `inset` from its edge while the Desktop streams, so no bar's layout moves for them. Nothing
    /// with one stop or a Mac from before this, as before.
    func desktopStops(_ face: DesktopDisplays.Button, inset: CGFloat, dot: CGFloat = 4) -> some View {
        accessibilityValue(face.accessibilityValue ?? "")
            .accessibilityHint(face.accessibilityHint ?? "")
            .overlay(alignment: .bottom) { DesktopStopDots(face: face, dot: dot).padding(.bottom, inset) }
    }
}

/// The Desktop button's place among the Mac's stops while the Desktop streams (DesktopDisplays): one dot per
/// stop, the shown one filled, as a page control shows a page; "3/7" in place of seven dots or more. The
/// button reads it whole; VoiceOver hears its value instead.
struct DesktopStopDots: View {
    let face: DesktopDisplays.Button
    var dot: CGFloat = 4

    var body: some View {
        Group {
            if let counter = face.counter {
                // As tall as the dots it stands for, so its digits sit where they would and never reach the
                // label above (an 8 pt line of its own overlapped "Desktop 3" in a 58 pt window bar).
                Text(counter)
                    .font(.system(size: dot + 3, weight: .bold).monospacedDigit())
                    .foregroundStyle(Palette.accent)
                    .frame(height: dot)
            } else if face.dots > 0 {
                HStack(spacing: dot * 0.75) {
                    ForEach(1...face.dots, id: \.self) { i in
                        Circle()
                            .fill(Palette.accent.opacity(i == face.lit ? 1 : 0.32))
                            .frame(width: dot, height: dot)
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Text size control

/// Keeps `held` (AaButton.held) with what streams, and lets it go `AaButton.hold` after nothing does.
struct AaFollows: ViewModifier {
    @ObservedObject var client: StreamClient
    @Binding var held: Bool

    func body(content: Content) -> some View {
        content.task(id: client.aaUse) {
            held = AaButton.held(after: client.aaUse, was: held)
            guard client.aaUse == .nothing, held else { return }
            try? await Task.sleep(for: .seconds(AaButton.hold))
            if !Task.isCancelled { held = false }
        }
    }
}

/// The Aa control: a bar button that opens into a ruler while the finger is down, the way the
/// camera's zoom button opens into its dial and the Dynamic Island timer scrubs. The thumb stays
/// put at the button's centre and the ruler slides under it: six detents, Off and then 0.5× to 1.5×
/// in 0.25 steps, a tick of haptic at each. The bar fades the buttons next to it while `open` and
/// brings them back on release, when the chosen value is applied once (every change restarts the
/// stream, so nothing is sent mid-drag). A nil scale means the Mac window is not fitted: the leftmost
/// detent, Off, one step below 0.5× (`TextScale`; issue #179). Off is not offered while the virtual
/// display is on, where a nil scale is 1× (`offered`). Only a window is sized by it: while anything
/// else streams it is dimmed, its ruler never opens and VoiceOver hears why (`available`,
/// `TextScale.selectable`; Noah, 2026-10-29).
struct TextScaleControl: View {
    @Binding var scale: Double?
    @Binding var open: Bool
    var width: CGFloat = 66
    var height: CGFloat = 66
    var radius: CGFloat = 16
    /// Finger travel (and ruler spacing) per detent; smaller in the tighter bars so the ruler,
    /// centred on the button, stays inside the screen.
    var pointsPerStep: CGFloat = 44
    /// A fixed height for "Aa", and the space under it, so its value lines up with the labels of
    /// bar buttons whose symbols sit in a box of that height (every bar's); nil: as tall as the
    /// text, 2 pt over the value.
    var iconBox: CGFloat? = nil
    var iconSpacing: CGFloat = 2
    /// Whether the ruler has an Off detent (`TextScale.detents`, `TextScale.offersOff`).
    var offered = true
    /// Whether Aa can be used now (`TextScale.selectable`: only while a window streams). Otherwise
    /// dimmed, no ruler, a VoiceOver swipe changes nothing, and VoiceOver hears
    /// `TextScale.unavailableHint`; its value stays, for the next window.
    var available = true
    /// What VoiceOver hears while Aa cannot be used (the off-console view's own, else `TextScale.unavailableHint`).
    var unavailableHint = TextScale.unavailableHint

    var steps: [Double] { TextScale.detents(offered: offered) }
    /// Padding either side of the visible ruler; two detents show each side of the thumb.
    static let sliderInset: CGFloat = 30
    /// The ruler's frame shows two detents either side of the thumb, whatever the detents: Off's
    /// sixth slides in as the finger nears it. So every bar's ruler keeps the width it had with five,
    /// and a phone's row 1 the room it was laid out for (PhonePortraitLayout's `rulerSpans`).
    static let detentsEachSide = 2
    var sliderWidth: CGFloat { pointsPerStep * CGFloat(2 * Self.detentsEachSide) + Self.sliderInset * 2 }
    /// How much of itself a dimmed Aa shows.
    static let unavailableOpacity = 0.35

    @State private var live: Double = 1.0
    @State private var startValue: Double = 1.0
    /// Where the ruler has the scale now.
    private var position: Double { TextScale.position(of: scale, offered: offered) }
    @State private var startX: CGFloat = 0

    var body: some View {
        VStack(spacing: iconBox == nil ? 2 : iconSpacing) {
            if let iconBox {
                Text("Aa")
                    .font(.system(size: height >= 60 ? 19 : 17, weight: .semibold))
                    .foregroundStyle(Palette.text)
                    .frame(height: iconBox)
            } else {
                Text("Aa")
                    .font(.system(size: height >= 60 ? 19 : 17, weight: .semibold))
                    .foregroundStyle(Palette.text)
            }
            Text(TextScale.title(at: position))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Palette.barLabel)
                .lineLimit(1)
                .minimumScaleFactor(BarMetrics.labelShrink)
                .padding(.horizontal, 2)
        }
        .opacity(available ? 1 : Self.unavailableOpacity)     // dimmed: Aa sizes a window, and none streams
        .frame(width: width, height: height)
        .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Palette.control))
        .opacity(open ? 0 : 1)
        .overlay {
            // Centred on the button: the thumb is where the finger came down.
            slider
                .opacity(open ? 1 : 0)
                .scaleEffect(open ? 1 : 0.6)
                .allowsHitTesting(false)
        }
        .zIndex(open ? 1 : 0)
        // A ruler asked open while Aa cannot be used (the harness's `-SillScaleOpen` over the Desktop)
        // folds at once; one open when the window stops streaming (closed on the Mac, the Desktop
        // picked from another device) folds without applying (`onChange(of: available)`, and `onEnded`
        // applies nothing while Aa cannot be used).
        .onChange(of: open, initial: true) { _, isOpen in
            guard isOpen else { return }
            if available { live = position } else { open = false }
        }
        .onChange(of: available) { _, now in if !now, open { withAnimation(.easeOut(duration: 0.2)) { open = false } } }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .local)
                .onChanged { g in
                    if !open {
                        startValue = position
                        live = startValue
                        startX = g.location.x
                        withAnimation(.spring(duration: 0.22, bounce: 0.15)) { open = true }
                    }
                    // The ruler follows the finger: dragging right raises the value, and the ticks
                    // slide left under the fixed thumb.
                    let dx = g.location.x - startX
                    let snapped = TextScale.snap(startValue + Double(dx / pointsPerStep) * 0.25, offered: offered)
                    if snapped != live {
                        UISelectionFeedbackGenerator().selectionChanged()
                        withAnimation(.easeOut(duration: 0.1)) { live = snapped }
                    }
                }
                .onEnded { _ in
                    // A plain tap on an untouched control changes nothing, and nor does a drag the
                    // stream left a window during.
                    if available, position != live { scale = TextScale.scale(at: live) }
                    withAnimation(.easeOut(duration: 0.2)) { open = false }
                },
            including: available ? .all : .none      // dimmed: a touch opens nothing
        )
        .onDisappear { open = false }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Text size"))
        .accessibilityValue(TextScale.spoken(at: position))
        .accessibilityHint(available ? "" : unavailableHint)
        // Always adjustable, so Aa stays one view and one accessibility element when a window starts or
        // stops streaming: VoiceOver keeps its place on it, and the ruler's fold above runs. Dimmed, it
        // is what a disabled slider is ("dimmed, adjustable"): a swipe changes nothing. (Adding the
        // action only while Aa can be used made a new view and element at every change: the review of
        // #181.)
        .accessibilityAdjustableAction { direction in
            guard available else { return }
            switch direction {
            case .increment: scale = TextScale.scale(at: TextScale.step(from: position, up: true, offered: offered))
            case .decrement: scale = TextScale.scale(at: TextScale.step(from: position, up: false, offered: offered))
            @unknown default: break
            }
        }
        .disabled(!available)     // VoiceOver: "dimmed"
    }

    /// The ruler: a track with a tick and a label at each detent that slides so the live value sits
    /// under the fixed thumb; the ends fade out where they run past the frame (two detents each side).
    private var slider: some View {
        let w = sliderWidth
        let step = pointsPerStep
        let midX = w / 2
        let midY = height / 2 + 4
        func x(_ value: Double) -> CGFloat { midX + CGFloat((value - live) / 0.25) * step }
        let steps = self.steps
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Palette.controlOpen)
            ZStack(alignment: .topLeading) {
                Capsule().fill(Palette.barLabel.opacity(0.35))
                    .frame(width: step * CGFloat(steps.count - 1), height: 3)
                    .offset(x: x(steps[0]), y: midY - 1.5)
                ForEach(steps, id: \.self) { value in
                    Rectangle().fill(Palette.barLabel.opacity(0.6))
                        .frame(width: 2, height: 9)
                        .offset(x: x(value) - 1, y: midY - 4.5)
                    Text(value == TextScale.off ? TextScale.offWord : TextScale.number(value))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(value == live ? Palette.text : Palette.barLabel)
                        .frame(width: step, alignment: .center)
                        .offset(x: x(value) - step / 2, y: midY + 9)
                }
            }
            .frame(width: w, height: height, alignment: .topLeading)   // the mask below is sized to this
            .mask(
                LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.12),
                                       .init(color: .black, location: 0.88), .init(color: .clear, location: 1)],
                               startPoint: .leading, endPoint: .trailing)
            )
            Circle().fill(Palette.accent)
                .frame(width: 22, height: 22)
                .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                .offset(x: midX - 11, y: midY - 11)
            // The live value over the thumb, where the finger does not cover it. In a 50 pt ruler
            // (a phone's row 1, the compact window bar) `midY - 34` put the top of its digits 2 pt
            // outside the clip; it sits where the 58 pt bars put it (1 pt above the frame's top,
            // the digits 2 pt inside), and in the taller bars as it always has.
            Text(TextScale.title(at: live))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Palette.text)
                .frame(width: 60, alignment: .center)
                .offset(x: midX - 30, y: max(midY - 34, -1))
        }
        .frame(width: w, height: height, alignment: .topLeading)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }

    /// 0.5, 0.75, 1, 1.25, 1.5: trailing zeros dropped, and "1" rather than "1.0".
    static func label(_ scale: Double) -> String { TextScale.number(scale) }
}

// MARK: - Window thumbnails

/// The live window thumbnails. Defaults are the roomy top bar's numbers; the compact bars are
/// tighter (92×58 gap 14 fade 88%, and 80×50 radius 8 gap 12 with a 22 pt badge on the outer
/// display), so every size travels as a parameter and the thumbnail, its badge and its active halo
/// stay one view in every posture.
struct WindowStrip: View {
    @ObservedObject var client: StreamClient
    var width: CGFloat = 104
    var height: CGFloat = 66
    var radius: CGFloat = 10
    var spacing: CGFloat = 16
    /// Room above and below for the badge (6 pt out, and its ring 2 more: `hang`) and the active halo
    /// (5 pt out), which the ScrollView would otherwise clip. It is also what makes the strip as tall
    /// as its bar; a pad under `hang` (6, the phone's and the compact halves') keeps the bar's height,
    /// and the ScrollView reaches the difference past it, into the empty room between two rows.
    var pad: CGFloat = 10
    /// How far the app badge's ring reaches below its thumbnail.
    static let hang: CGFloat = 8
    var fade: Double = 0.86
    var badge: CGFloat = 24
    /// Which thumbnail has its traffic-light submenu open. Owned by the screen root, which draws
    /// the submenu outside this clipped strip.
    @Binding var menuFor: UInt32?

    /// Press and hold a thumbnail for the hold (ThumbnailHold: 0.5 s unless changed in Settings ›
    /// This iPad or iPhone, 0.2 to 3 s; issue #113, it was a fixed 1.5 s): it starts to wiggle and its traffic
    /// lights (close, minimize, full screen) appear in a submenu beside it, the way a held Home Screen
    /// icon offers its menu. Keep holding and move: the submenu goes, the thumbnail lifts and drags
    /// into a new slot. The arrangement is the device's own, persisted per Mac. A tap selects.
    ///
    /// `Sill.thumbnailHold`, read for its changes (the panel's stepper writes it, and this redraws the
    /// strip, whose thumbnails take the new length at once); the length itself through
    /// `ThumbnailHold.seconds(stored:)`, since `-Sill.thumbnailHold 0.3` is a string in UserDefaults.
    @AppStorage(ThumbnailHold.key) private var storedHold = ThumbnailHold.standard
    private var hold: TimeInterval {
        _ = storedHold
        return ThumbnailHold.seconds(stored: UserDefaults.standard.object(forKey: ThumbnailHold.key))
    }
    #if DEBUG
    /// The last length the console was told ("thumbnails: hold 0.5 s"), so a strip that comes and goes
    /// (a rotation, another bar) says it only when it changes.
    @MainActor private static var loggedHold: TimeInterval?
    @MainActor private static func logHold(_ hold: TimeInterval) {
        guard loggedHold != hold else { return }
        loggedHold = hold
        print(ThumbnailHold.consoleLine(hold))
    }
    #endif
    /// What the tour lights of the strip: its thumbnails' band (the strip is as tall as its bar),
    /// with the active halo's 5 pt above and the app badge's 6 pt below.
    static func tourBand(pad: CGFloat) -> EdgeInsets {
        EdgeInsets(top: max(0, pad - 5), leading: 0, bottom: max(0, pad - 6), trailing: 0)
    }
    @State private var lifted: UInt32? = nil
    @State private var liftOffset: CGFloat = 0
    @State private var liftStartIndex = 0

    var body: some View {
        let windows = client.orderedWindows
        let slot = width + spacing
        let hold = self.hold    // read here, in the body, so a change of the setting redraws the strip
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: spacing) {
                ForEach(Array(windows.enumerated()), id: \.element.id) { index, window in
                    WindowThumbnail(window: window,
                                    image: client.thumbnails[window.id],
                                    icon: client.icons[window.bundleID],
                                    isActive: client.active == .window(window.id),
                                    width: width, height: height, radius: radius, badge: badge,
                                    menuOpen: menuFor == window.id,
                                    lifted: lifted == window.id,
                                    onSelect: { client.pick(window: window.id) },
                                    onCommand: { client.command($0, window: window.id) },
                                    onMove: { step in
                                        client.moveWindow(window.id, to: index + step)
                                        client.persistWindowOrder()
                                    })
                        .overlay {
                            HoldDragOverlay(minimumHold: hold,
                                            onTap: { if menuFor != nil { closeMenu() } else { client.pick(window: window.id) } },
                                            onHold: { openMenu(for: window.id) },
                                            onMove: { t in holdMoved(window: window, index: index, count: windows.count, slot: slot, translation: t) },
                                            onEnd: { holdEnded(window: window) })
                        }
                        .offset(x: lifted == window.id ? liftOffset : 0)
                        .zIndex(lifted == window.id ? 1 : 0)
                        // The lifted thumbnail follows the finger: its slot change must not animate,
                        // or the layout springs one way while the compensating offset jumps the other.
                        .transaction { if lifted == window.id { $0.animation = nil } }
                }
            }
            .padding(.vertical, max(pad, Self.hang))
            .padding(.horizontal, 8)
        }
        .coordinateSpace(name: "strip")
        .scrollDisabled(lifted != nil)
        .frame(maxWidth: .infinity)
        .mask(LinearGradient(stops: [.init(color: .black, location: 0),
                                     .init(color: .black, location: fade),
                                     .init(color: .clear, location: 1)],
                             startPoint: .leading, endPoint: .trailing))
        .padding(.vertical, min(0, pad - Self.hang))
        .onChange(of: client.windows) { _, now in
            // A window that closed or minimized takes its menu, and any drag, with it.
            if let id = menuFor, !now.contains(where: { $0.id == id }) { closeMenu() }
            if let id = lifted, !now.contains(where: { $0.id == id }) {
                lifted = nil; liftOffset = 0
                client.persistWindowOrder()
            }
        }
        .onDisappear { lifted = nil; liftOffset = 0 }
        #if DEBUG
        // Harness: `-SillWindowMenu 1` opens the first window's submenu at launch, `-SillWindowMenu N` the Nth's.
        .onAppear {
            Self.logHold(hold)
            let n = UserDefaults.standard.integer(forKey: "SillWindowMenu"), windows = client.orderedWindows
            if n > 0, !windows.isEmpty { menuFor = windows[min(n, windows.count) - 1].id }
        }
        .onChange(of: hold) { _, now in Self.logHold(now) }
        #endif
    }

    /// The finger moved while the hold is still down. More than 8 pt lifts the thumbnail and
    /// drags it; the drag reorders live: crossing the middle of a neighbour swaps slots, and the
    /// lifted thumbnail's offset is corrected by the slots it has moved so it stays under the finger.
    private func holdMoved(window: WindowInfo, index: Int, count: Int, slot: CGFloat, translation t: CGSize) {
        if lifted == nil {
            guard abs(t.width) > 8 || abs(t.height) > 8 else { return }
            closeMenu()
            lifted = window.id
            liftStartIndex = index
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        }
        guard lifted == window.id else { return }
        let shift = Int((t.width / slot).rounded())
        let target = max(0, min(count - 1, liftStartIndex + shift))
        if let current = client.orderedWindows.firstIndex(where: { $0.id == window.id }), current != target {
            UISelectionFeedbackGenerator().selectionChanged()
            withAnimation(.spring(duration: 0.3, bounce: 0.15)) { client.moveWindow(window.id, to: target) }
        }
        liftOffset = t.width - CGFloat(target - liftStartIndex) * slot
    }

    /// The finger lifted after a hold: drop the thumbnail (the submenu, if open, stays).
    private func holdEnded(window: WindowInfo) {
        guard lifted == window.id else { return }
        withAnimation(.spring(duration: 0.3, bounce: 0.2)) { lifted = nil; liftOffset = 0 }
        client.persistWindowOrder()
    }

    private func openMenu(for id: UInt32) {
        guard menuFor != id else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        menuFor = id
    }

    private func closeMenu() { menuFor = nil }
}

/// A thumbnail's touch handling, in UIKit: a tap selects; a hold of `minimumHold` opens the
/// submenu and keeps tracking the finger, so moving it afterwards drags. UIKit rather than SwiftUI
/// gestures because a SwiftUI long press sequenced with a drag swallowed plain taps inside the
/// ScrollView (2026-09-23), and UIKit's long press is exactly the Home Screen mechanic: by the time
/// it recognizes, the scroll view's pan has already given up, so the drag is ours.
struct HoldDragOverlay: UIViewRepresentable {
    /// The hold's length (ThumbnailHold): a change reaches the long press already made, so the
    /// thumbnails on screen wait the new length from their next press.
    var minimumHold: TimeInterval
    var onTap: () -> Void
    var onHold: () -> Void
    /// Translation since the hold began, in window coordinates (stable while the view moves).
    var onMove: (CGSize) -> Void
    var onEnd: () -> Void

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped))
        let hold = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.held(_:)))
        hold.minimumPressDuration = minimumHold
        hold.allowableMovement = 12        // more than this before the hold fires is a scroll, not a hold
        view.addGestureRecognizer(tap)
        view.addGestureRecognizer(hold)
        context.coordinator.hold = hold
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        context.coordinator.parent = self
        // Settings › This iPad (or iPhone) changed the hold: this thumbnail's next press waits the new length.
        if let hold = context.coordinator.hold, hold.minimumPressDuration != minimumHold { hold.minimumPressDuration = minimumHold }
    }
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject {
        var parent: HoldDragOverlay
        /// The thumbnail's long press, for `updateUIView` to give it a new length.
        weak var hold: UILongPressGestureRecognizer?
        private var start = CGPoint.zero
        init(_ parent: HoldDragOverlay) { self.parent = parent }

        @objc func tapped() { parent.onTap() }

        @objc func held(_ g: UILongPressGestureRecognizer) {
            let p = g.location(in: g.view?.window)
            switch g.state {
            case .began: start = p; parent.onHold()
            case .changed: parent.onMove(CGSize(width: p.x - start.x, height: p.y - start.y))
            case .ended, .cancelled, .failed: parent.onEnd()
            default: break
            }
        }
    }
}

/// `color` over its whole frame, taking touches there; with `hole` (the Duo's cover sideways: what iOS keeps of the
/// camera's column under the bar, CoverSide.hole) left out of both.
private struct HoleFill: View {
    let color: Color
    let hole: CGRect?
    var body: some View {
        if let hole {
            RectWithout(hole: hole).fill(color, style: FillStyle(eoFill: true))
                .contentShape(RectWithout(hole: hole), eoFill: true)
        } else {
            color.contentShape(Rectangle())
        }
    }
}

/// The frame of the thumbnail whose submenu is open, reported up to the screen root.
struct WindowMenuAnchorKey: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? = nil
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        if let next = nextValue() { value = next }
    }
}

/// macOS's three lights in a floating submenu beside the held thumbnail: below it when the bar
/// is at the top of the screen, above it when the bar is at the bottom (portrait's halves), and
/// always below it on a phone upright, where the strip sits under row 1 and the key row below has
/// room on every phone (above, it would cover row 1 on the shortest). A tap anywhere else
/// dismisses it. Drawn by the screen root, over everything.
/// A rectangle with `hole` left out (even-odd): what of the Duo's cover column iOS keeps takes no touch.
struct RectWithout: Shape {
    var hole: CGRect?
    func path(in rect: CGRect) -> Path {
        var path = Path(rect)
        if let hole { path.addRect(hole) }
        return path
    }
}

struct WindowLightsMenu: View {
    let anchor: Anchor<CGRect>
    let window: WindowInfo
    let command: (WindowCommand.Action) -> Void
    let dismiss: () -> Void
    /// Whether a screen of this size always puts the lights below the thumbnail (the phone's
    /// arrangement); otherwise they go on the side of the screen's middle away from it.
    var alwaysBelow: (CGSize) -> Bool = { _ in false }
    /// The Duo's cover upright (StreamScreen's `coverColumn`): this reaches over the camera's column at the
    /// screen's trailing edge, where the thumbnails do below what iOS keeps of it; the lights go there only below
    /// that, and nothing here takes a touch above it. Nil everywhere else.
    var cover: PhonePortraitLayout.Column? = nil

    private static let size = WindowLights.size
    /// The Duo's hinge (iOS 27.1): the lights keep off its fold.
    @Environment(\.duoEnvironment) private var duoEnvironment

    var body: some View {
        GeometryReader { proxy in
            let frame = proxy[anchor]
            let w = Self.size.width
            // The screen less the Duo's cover column, and where the lights may go (below the thumbnail, into the
            // column only below what iOS keeps of it).
            let screen = CGSize(width: proxy.size.width - (cover?.width ?? 0), height: proxy.size.height)
            let phoneBelow = alwaysBelow(screen)
            let edge = screen.width + (phoneBelow ? cover?.reach(from: frame.maxY + 8) ?? 0 : 0)
            // Off the Duo's fold (iOS 27.1): onto a page beside it, below the thumbnail when above it
            // would sit on it; elsewhere as before.
            let at = DuoPosture.lightsMenu(x: min(max(frame.midX, w / 2 + 8), edge - w / 2 - 8),
                                           below: phoneBelow || frame.midY < screen.height / 2,
                                           thumbnail: frame, size: Self.size, gap: 8, screenWidth: screen.width,
                                           fold: DuoPosture.read(proxy, duoEnvironment).info(in: screen))
            let below = at.below, x = at.x, y = at.y
            ZStack {
                Color.clear.contentShape(RectWithout(hole: cover?.taken(in: proxy.size)), eoFill: true).onTapGesture(perform: dismiss)
                WindowLights(window: window, command: command)
                    .position(x: x, y: y)
                .transition(.scale(scale: 0.8, anchor: below ? .top : .bottom).combined(with: .opacity).lettingGo)
            }
            .accessibilityLabel(String(localized: "\(window.appName) window actions"))
        }
    }
}

/// The three lights on their ground, for a thumbnail held (WindowLightsMenu) and for an icon held in the crease (CreaseWindowCard).
struct WindowLights: View {
    let window: WindowInfo
    let command: (WindowCommand.Action) -> Void

    static let size = CGSize(width: 214, height: 62)

    var body: some View {
        // The circles in one line, also with the green light's words on two ("Exit Full Screen").
        HStack(alignment: .top, spacing: 6) {
            light(.close, Color(hex: 0xFF5F57), "xmark", String(localized: "Close"))
            // In the Dock already: the yellow light brings it back, as a tap on the thumbnail does.
            light(.minimize, Color(hex: 0xFEBC2E), MinimizedWindow.light(window).symbol, MinimizedWindow.light(window).label,
                  spoken: MinimizedWindow.light(window).action)
            light(.fullScreen, Color(hex: 0x28C840), FullScreenLight.symbol(window), FullScreenLight.label(window),
                  spoken: window.fullScreen == true ? FullScreenLight.label(window) : nil)
        }
        .padding(.horizontal, 10)
        .frame(width: Self.size.width, height: Self.size.height)
        .background(CreaseCardGround())
    }

    private func light(_ action: WindowCommand.Action, _ color: Color, _ symbol: String, _ label: String, spoken: String? = nil) -> some View {
        Button { command(action) } label: {
            VStack(spacing: 5) {
                ZStack {
                    Circle().fill(color).frame(width: 24, height: 24)
                    Image(systemName: symbol)
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundStyle(.black.opacity(0.65))
                }
                Text(label)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Palette.barLabel)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            .frame(width: 60)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(spoken ?? String(localized: "\(label) window"))
    }
}

/// A window's thumbnail, or its icon in the crease (CreaseStripView), for VoiceOver: one button that says which window it is,
/// with the hold's lights and the drag as its actions.
struct WindowSpoken: ViewModifier {
    let window: WindowInfo
    let isActive: Bool
    let onSelect: () -> Void
    let onCommand: (WindowCommand.Action) -> Void
    let onMove: (Int) -> Void

    func body(content: Content) -> some View {
        content
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(FullScreenLight.spoken(window, active: isActive))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default) { onSelect() }
            .accessibilityAction(named: "Close window") { onCommand(.close) }
            .accessibilityAction(named: Text(MinimizedWindow.light(window).action)) { onCommand(.minimize) }
            .accessibilityAction(named: Text(FullScreenLight.action(window))) { onCommand(.fullScreen) }
            .accessibilityAction(named: "Move left") { onMove(-1) }
            .accessibilityAction(named: "Move right") { onMove(1) }
    }
}

private struct WindowThumbnail: View {
    let window: WindowInfo
    let image: UIImage?
    let icon: UIImage?
    let isActive: Bool
    let width: CGFloat
    let height: CGFloat
    let radius: CGFloat
    let badge: CGFloat
    let menuOpen: Bool
    let lifted: Bool
    /// VoiceOver's routes to what the finger does with a tap, the hold submenu and the drag.
    let onSelect: () -> Void
    let onCommand: (WindowCommand.Action) -> Void
    let onMove: (Int) -> Void

    var body: some View {
        // Two stages: one long chain of modifiers here is more than the type checker will take.
        card
            .modifier(WindowSpoken(window: window, isActive: isActive, onSelect: onSelect, onCommand: onCommand, onMove: onMove))
    }

    /// The thumbnail with its badge, halo, wiggle and lift.
    private var card: some View {
        let halo = RoundedRectangle(cornerRadius: radius + 5, style: .continuous)
            .strokeBorder(Palette.accent, lineWidth: 2)
            .padding(-5)
        return preview
            .frame(width: width, height: height)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
            // The active halo sits under the app badge: the badge's bar-coloured ring then reads as
            // cutting through the halo, instead of the halo slicing across the icon. It follows the
            // thumbnail's own radius so both sizes keep the same 3 pt gap.
            .overlay { if isActive { halo } }
            // The badge barely scales with the thumbnail; it is the app's identity, not chrome,
            // so it only shrinks once, to 22 pt, on the outer display's smallest bar.
            .overlay(alignment: .bottomLeading) { appBadge.offset(x: -6, y: 6) }
            // Held: the Home Screen wiggle, until the submenu is dismissed. Lifted: bigger, with a shadow.
            .rotationEffect(.degrees(menuOpen ? 1.8 : 0))
            .offset(y: menuOpen ? -1 : 0)
            .animation(menuOpen ? .easeInOut(duration: 0.13).repeatForever(autoreverses: true) : .easeOut(duration: 0.15),
                       value: menuOpen)
            .scaleEffect(lifted ? 1.08 : (menuOpen ? 1.04 : 1))
            .shadow(color: .black.opacity(lifted ? 0.45 : 0), radius: 10, y: 4)
            .anchorPreference(key: WindowMenuAnchorKey.self, value: .bounds) { menuOpen ? $0 : nil }
    }

    /// In the Dock (`WindowInfo.minimized`): its last picture dimmed, or its app's icon where the Mac has none, under the mark.
    @ViewBuilder private var preview: some View {
        if window.minimized == true {
            ZStack {
                if image != nil {
                    picture.overlay(Color.black.opacity(0.5))
                    minimizedMark(height * 0.36)
                } else {
                    Palette.thumbBody
                    AppIcon(image: icon, name: window.appName, size: height * 0.5, radius: height * 0.5 * 0.29, fontSize: height * 0.2)
                        .opacity(0.6)
                    minimizedMark(height * 0.24)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .padding(4)
                }
            }
        } else {
            picture
        }
    }

    private func minimizedMark(_ size: CGFloat) -> some View {
        Image(systemName: MinimizedWindow.symbol)
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(.white.opacity(0.92))
            .shadow(color: .black.opacity(0.6), radius: 2)
    }

    @ViewBuilder private var picture: some View {
        if let image {
            Image(uiImage: image)
                .resizable()
                .aspectRatio(contentMode: .fill)
        } else {
            VStack(spacing: 0) {
                Palette.thumbTitleBar.frame(height: 9)
                Palette.thumbBody
            }
        }
    }

    /// The app icon, with a 2 pt bar-coloured ring around it so it cuts through the thumbnail's
    /// edge and its halo instead of sitting on top of them.
    private var appBadge: some View {
        let corner = (badge * 0.29).rounded()      // 7 at 24 pt, 6 at 22
        return AppIcon(image: icon, name: window.appName, size: badge, radius: corner,
                       fontSize: (badge * 0.42).rounded())
            .background {
                RoundedRectangle(cornerRadius: corner + 2, style: .continuous)
                    .fill(Palette.bar)
                    .frame(width: badge + 4, height: badge + 4)
            }
    }
}

/// An app icon, or its first two letters while the host has not sent one.
struct AppIcon: View {
    let image: UIImage?
    let name: String
    let size: CGFloat
    let radius: CGFloat
    let fontSize: CGFloat

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                Palette.iconFallback.overlay(
                    Text(String(name.prefix(2)))
                        .font(.system(size: fontSize, weight: .semibold))
                        .foregroundStyle(.white))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

// MARK: - App drawer

private struct OpenApp: Identifiable {
    let bundleID: String
    let name: String
    let windows: [WindowInfo]
    var id: String { bundleID }
}

struct AppDrawer: View {
    @ObservedObject var client: StreamClient
    @Binding var drawerOpen: Bool
    /// The drawer just opened ready to type in (issue #447; StreamScreen sets it as `drawerOpen` turns true,
    /// `searchesOnOpen`): the search field takes the keyboard once, a moment after it shows, and this is
    /// spent, so the drawer built again while it stays open (a turn, the Mac unlocking) raises no keyboard.
    @Binding var searchPending: Bool
    @State private var search = ""
    /// The search field has the keyboard: as the drawer opens (`searchPending`), a tap anywhere on its box,
    /// or DEBUG `-SillDrawerSearch` (ContentView's contract).
    @FocusState private var searchFocused: Bool
    /// The sort chosen last, which the list opens with, and Show Favorites (AppsList); this device's own.
    @AppStorage(AppSort.key) private var sortRaw = AppSort.standard.rawValue
    @AppStorage(FavoriteApps.showKey) private var showsFavorites = FavoriteApps.showDefaultOn
    /// Edit Favorites is on: the favorites as it found them. The rows keep their places until Done, so none moves away
    /// under the finger that stars it.
    @State private var editing: [String]?
    /// The date the list has waited a second for in vain: All apps then shows A to Z rather than nothing.
    @State private var waitedFor: String?

    /// Whether a drawer opening now takes the keyboard for its search field (AppsKeyboard, Keyboard When Apps Opens): with
    /// the switch on, or a hardware keyboard, which draws none. Not while the person's own keyboard is up, which they
    /// raised to type to the Mac and the drawer leaves up (a tap on the box still takes it); a hardware keyboard's hold is
    /// no one's, so its keys type to search and go back to the Mac as the drawer closes (HardwareKeyboardPolicy's takers).
    /// Nor where Laptop Keyboard is the keyboard, which iOS's would cover.
    /// Not for a locked Mac's drawer, which has no search field (it would take the keyboard later, as the Mac unlocks).
    /// Never for the DEBUG harness's `-SillDrawer`, whose photos show the drawer as it was (`-SillDrawerSearch` shows it
    /// with a keyboard, `-SillDrawerOpenAt` as the Apps button opens it).
    static func searchesOnOpen(personsKeyboardUp: Bool, overlay: InputOverlayProxy, client: StreamClient) -> Bool {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "SillDrawer") { return false }
        #endif
        return AppsKeyboard.opensReady(switchOn: AppsKeyboard.on(stored: UserDefaults.standard.object(forKey: AppsKeyboard.key)),
                                       up: personsKeyboardUp, attached: overlay.policy.attached, searches: client.lockWhy == nil || client.lockView,
                                       ownKeyboard: overlay.textFields.ownKeyboard)
    }

    var body: some View {
        VStack(spacing: 6) {
            if let why = client.lockWhy, !client.lockView {
                // A locked Mac sends no windows, apps or icons (its LockPolicy, docs/locked-mac-plan.md),
                // and launches nothing: one line where they would be.
                lockedLine(why)
                Spacer(minLength: 0)
            } else {
                // The off-console view (docs/off-console-plan.md): what the picture is, above the open apps; nothing
                // is launched then, so no All apps.
                if client.lockView { viewLine }
                HStack(spacing: 8) {
                    searchField
                    // Nothing is launched in the off-console view, so nothing is sorted and nothing is a favorite there.
                    if !client.lockView {
                        AppsSortButton(sort: AppSort.stored(sortRaw), showsFavorites: showsFavorites, macHasDates: macHasDates,
                                       mac: client.macName, editing: editing != nil, choose: choose, done: { editing = nil })
                    }
                }
                ScrollView {
                    VStack(spacing: 6) {
                        if !openApps.isEmpty {
                            header(AppsList.Copy.open)
                            ForEach(openApps) { app in
                                DrawerRow(height: 50,
                                          highlighted: app.bundleID == activeBundleID,
                                          title: app.name,
                                          trailing: editing == nil ? MinimizedWindow.count(app.windows) : nil,
                                          mark: editing == nil && marks(app.bundleID),
                                          star: star(app.bundleID),
                                          action: { if !toggled(app.bundleID) { show(app) } }) {
                                    AppIcon(image: client.icons[app.bundleID], name: app.name,
                                            size: 32, radius: 9, fontSize: 12)
                                }
                                .modifier(FavoriteMenu(items: holdMenu(app.bundleID)))
                            }
                        }
                        if !client.lockView {
                            let closed = closedSections
                            let favorites = closed.favorites.filter { matches($0.name) }, all = closed.all.filter { matches($0.name) }
                            if !favorites.isEmpty {
                                header(AppsList.Copy.favorites).padding(.top, 2)
                                ForEach(favorites) { app in
                                    closedRow(app, trailing: nil, menu: holdMenu(app.bundleID, shown: closed.favorites.map(\.bundleID)))
                                }
                            }
                            if !all.isEmpty {
                                header(AppsList.Copy.all, note: sort == .standard ? nil : sort.title).padding(.top, 2)
                                // Its first order of the session comes with the Mac's dates, a moment after the list opens:
                                // no rows until then, rather than rows that change places under a finger.
                                if !waitsForDates {
                                    let now = Date()
                                    ForEach(all) { app in
                                        closedRow(app, trailing: AppsList.when(dates?.dates[app.bundleID], sort: sort, now: now),
                                                  menu: holdMenu(app.bundleID))
                                    }
                                }
                            }
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
        // This view is there only while the list is open, so the Mac is asked for a date only then, and only for the one the
        // list is sorted by; again when an app opens or closes meanwhile (one closed was just used).
        .task(id: Asking(of: asksFor, open: Set(client.windows.map(\.bundleID)))) {
            guard let of = asksFor else { return }
            client.askForAppDates(of)
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { waitedFor = of }
        }
        #if DEBUG
        // `-SillAppsEdit 1`: the list with Edit Favorites on, for a photo.
        .onAppear { if UserDefaults.standard.bool(forKey: "SillAppsEdit") { editing = client.favorites } }
        #endif
        .padding(14)
        // The list appears in its box (Noah, 2026-12-20, the Duo sideways: "the list scrolls in from off the screen
        // instead of in the UI box that is drawn"): the search field and the list are UIKit's views, which SwiftUI would
        // otherwise move from wherever they start to their place with the opening's animation. Inside the box nothing
        // moves as it opens or closes (only the whole drawer fades, its `.transition(.opacity)`), and nothing inside is
        // drawn outside the box. The rows change without motion as before (a search, a new window).
        .transaction { $0.animation = nil }
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Palette.bar))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
            .strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(color: .black.opacity(0.65), radius: 30, x: 0, y: 24)
    }

    /// A locked Mac (`StreamClient.lockWhy`): one line in place of the search field and both lists, read
    /// by VoiceOver as it is (the lock symbol is not).
    private func lockedLine(_ why: LockedMac.Why) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: why == .otherUser ? "person.2.fill" : "lock.fill")
                .font(.system(size: 15))
                .foregroundStyle(Palette.muted)
                .accessibilityHidden(true)
            Text(LockedMac.line(mac: client.macName, why: why))
                .font(.system(size: 15))
                .foregroundStyle(Palette.text)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.control))
    }

    /// The off-console view's line, in the locked line's look (person.2.fill), read by VoiceOver as it is.
    private var viewLine: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: "person.2.fill")
                .font(.system(size: 15))
                .foregroundStyle(Palette.muted)
                .accessibilityHidden(true)
            Text(LockedMac.viewPanelLine)
                .font(.system(size: 15))
                .foregroundStyle(Palette.text)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.control))
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 18))
                .foregroundStyle(Palette.muted)
            TextField("", text: $search)
                .typedOnLaptopKeyboard()
                .font(.system(size: 15))
                .foregroundStyle(Palette.text)
                .textFieldStyle(.plain)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
                .accessibilityLabel(String(localized: "Search apps on this Mac"))
                .focused($searchFocused)
                // Its placeholder, whole or shorter, never cut short: the sort button takes some of its room (a phone in
                // Display Zoom, a Mac of a long name).
                .background(alignment: .leading) {
                    if search.isEmpty {
                        ViewThatFits(in: .horizontal) {
                            Text("Search apps on \(client.macName)")
                            Text("Search apps")
                        }
                        .font(.system(size: 15))
                        .foregroundStyle(Palette.muted)
                        .lineLimit(1)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                    }
                }
        }
        .frame(height: 48)
        .padding(.horizontal, 14)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.control))
        // The whole box gives the field the keyboard (issue #447): the field itself is one line of text,
        // so a tap on the magnifying glass, the padding or the box's height above and below it went nowhere.
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onTapGesture { searchFocused = true }
        .onAppear {
            if searchPending {
                searchPending = false
                // The next turn of the run loop: set as the drawer is inserted, inside its fade, the focus can
                // be dropped (the field is not yet in a window to take first responder).
                DispatchQueue.main.async { searchFocused = true }
            }
            #if DEBUG
            searchFromLaunchArguments()
            #endif
        }
    }

    #if DEBUG
    /// `-SillDrawerSearch <text>` (ContentView's contract): the drawer, once open, searches for that
    /// text with the keyboard up for its field, as a tap and typing would, so a photo shows what the
    /// keyboard leaves in view of the results.
    private func searchFromLaunchArguments() {
        guard let query = UserDefaults.standard.string(forKey: "SillDrawerSearch") else { return }
        search = query
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            searchFocused = true
            print("harness: the drawer's search field has the keyboard, searching for \"\(query)\"")
        }
    }
    #endif

    /// `note`: the sort, at the right of All apps.
    private func header(_ title: String, note: String? = nil) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Palette.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let note {
                Text(note)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Palette.accent)
                    .fixedSize()
            }
        }
        .padding(.top, 10)
        .padding(.horizontal, 10)
        .padding(.bottom, 2)
    }

    // MARK: Contents

    /// Running apps, grouped from the window list and kept in its front-to-back order.
    private var openApps: [OpenApp] {
        var order: [String] = []
        var names: [String: String] = [:]
        var grouped: [String: [WindowInfo]] = [:]
        for window in client.windows {
            if grouped[window.bundleID] == nil {
                order.append(window.bundleID)
                names[window.bundleID] = window.appName
            }
            grouped[window.bundleID, default: []].append(window)
        }
        return order.map { OpenApp(bundleID: $0, name: names[$0] ?? $0, windows: grouped[$0] ?? []) }
            .filter { matches($0.name) }
    }

    // MARK: Favorites and the sort (AppsList)

    private var macHasDates: Bool { AppDates.hostTakes(client.hostAppDates) }
    private var sort: AppSort { AppSort.stored(sortRaw).shown(macHasDates: macHasDates) }
    private var dates: AppDates? { sort.dates.flatMap { client.appDates[$0] } }
    private var asksFor: String? {
        AppSort.asks(open: drawerOpen, showsAll: client.lockWhy == nil && !client.lockView, sort: sort, macHasDates: macHasDates)
    }
    private var waitsForDates: Bool { sort.dates != nil && dates == nil && waitedFor != sort.dates }

    private struct Asking: Equatable {
        var of: String?
        var open: Set<String>
    }

    /// Favorites and All apps, before the search narrows them.
    private var closedSections: AppsList.Sections {
        AppsList.sections(apps: client.apps, open: Set(client.windows.map(\.bundleID)), favorites: editing ?? client.favorites,
                          showsFavorites: showsFavorites, sort: sort, dates: dates)
    }

    private func closedRow(_ app: AppInfo, trailing: String?, menu: [FavoriteMenu.Item]) -> some View {
        DrawerRow(height: 46, highlighted: false, title: app.name, trailing: editing == nil ? trailing : nil, star: star(app.bundleID),
                  action: { if !toggled(app.bundleID) { launch(app.bundleID) } }) {
            AppIcon(image: client.icons[app.bundleID], name: app.name, size: 32, radius: 9, fontSize: 12)
        }
        .modifier(FavoriteMenu(items: menu))
    }

    /// An open favorite's small star: it is in Open now alone while it is open.
    private func marks(_ app: String) -> Bool { showsFavorites && !client.lockView && client.favorites.contains(app) }

    /// The row's star while Edit Favorites is on, nil otherwise.
    private func star(_ app: String) -> Bool? { editing == nil ? nil : client.favorites.contains(app) }

    /// A tap while Edit Favorites is on stars the app or takes its star; false otherwise.
    private func toggled(_ app: String) -> Bool {
        guard let editing else { return false }
        client.favorites = FavoriteApps.toggled(app, in: client.favorites, before: editing)
        return true
    }

    private func choose(_ does: AppsList.Item.Does) {
        switch does {
        case .sort(let next): sortRaw = next.rawValue
        case .show: showsFavorites.toggle()
        case .edit: editing = client.favorites
        }
    }

    /// What holding an app offers. `shown`: the favorites the list shows, for one of them.
    private func holdMenu(_ app: String, shown: [String] = []) -> [FavoriteMenu.Item] {
        guard showsFavorites, editing == nil, !client.lockView else { return [] }
        let list = client.favorites
        guard list.contains(app) else {
            return [.init(title: AppsList.Copy.add, symbol: "star") { client.favorites = FavoriteApps.toggled(app, in: list) }]
        }
        var items: [FavoriteMenu.Item] = []
        for up in [true, false] {
            guard let next = FavoriteApps.moved(app, up: up, in: list, shown: shown) else { continue }
            items.append(.init(title: up ? AppsList.Copy.up : AppsList.Copy.down, symbol: up ? "arrow.up" : "arrow.down") { client.favorites = next })
        }
        return items + [.init(title: AppsList.Copy.remove, symbol: "star.slash") { client.favorites = FavoriteApps.toggled(app, in: list) }]
    }

    private var activeBundleID: String? {
        guard case .window(let id) = client.active else { return nil }
        return client.windows.first { $0.id == id }?.bundleID
    }

    private func matches(_ name: String) -> Bool {
        let query = search.trimmingCharacters(in: .whitespaces)
        return query.isEmpty || name.range(of: query, options: .caseInsensitive) != nil
    }

    /// While the Mac opens apps on its Virtual Desktop (HostSettingsState.opensAppsOnVirtualDesktop) and this device streams
    /// the Desktop, which shows it: an app picked here goes there, the Mac picks nothing, and the device stays where it is.
    /// Only with a Mac on Sill 0.7.x (DesktopPick.legacyOpensThere): a newer one has Bring Windows to the Desktop instead.
    private var opensThere: Bool {
        client.active == .desktop
            && DesktopPick.legacyOpensThere(host: client.hostDesktopPick,
                                            opensAppsOnVirtualDesktop: client.settings.host?.opensAppsOnVirtualDesktop == true)
    }

    /// An app of All apps opened on the Mac: its first window is picked for this device, as before, so the list stays until
    /// the picture changes; on the Virtual Desktop nothing is picked, and the list closes at once. With Bring Windows to the
    /// Desktop on (DesktopPick), it comes to the Desktop shown instead, and the list closes at once too.
    private func launch(_ bundleID: String) {
        if client.bringsToDesktop {
            client.bringToDesktop(app: bundleID)
            withAnimation(.easeOut(duration: 0.18)) { drawerOpen = false }
            return
        }
        let there = opensThere
        client.launch(bundleID: bundleID)
        if there { withAnimation(.easeOut(duration: 0.18)) { drawerOpen = false } }
    }

    /// First window of the app, or the next one if this app is already showing. On the Virtual Desktop, the app is sent as
    /// a launch instead (`opensThere`): the Mac brings its window over, or forward where it is on it already. With Bring
    /// Windows to the Desktop on, the app goes to the Desktop shown (its main window, as the Mac takes it).
    private func show(_ app: OpenApp) {
        if opensThere || client.bringsToDesktop {
            launch(app.bundleID)
            return
        }
        var streaming: UInt32?
        if case .window(let id) = client.active { streaming = id }
        guard let target = MinimizedWindow.next(of: app.windows, streaming: streaming) else { return }
        client.select(.window(target.id))
        withAnimation(.easeOut(duration: 0.18)) { drawerOpen = false }
    }
}

/// What holding an app in the Apps list offers: a favorite made, moved or taken out. Nothing with no items.
struct FavoriteMenu: ViewModifier {
    struct Item {
        let title: String
        let symbol: String
        let act: () -> Void
    }
    let items: [Item]

    func body(content: Content) -> some View {
        content.contextMenu {
            ForEach(items.indices, id: \.self) { i in
                Button(action: items[i].act) { Label(items[i].title, systemImage: items[i].symbol) }
            }
        }
    }
}

/// One app row: icon, name, optional trailing count. `mark`: a small star after the name (an open favorite). `star`: a star at
/// the right, filled or not, while Edit Favorites is on.
struct DrawerRow<Leading: View>: View {
    let height: CGFloat
    let highlighted: Bool
    let title: String
    let trailing: String?
    let mark: Bool
    let star: Bool?
    let action: () -> Void
    let leading: () -> Leading

    init(height: CGFloat, highlighted: Bool, title: String, trailing: String?, mark: Bool = false, star: Bool? = nil,
         action: @escaping () -> Void, @ViewBuilder leading: @escaping () -> Leading) {
        self.height = height
        self.highlighted = highlighted
        self.title = title
        self.trailing = trailing
        self.mark = mark
        self.star = star
        self.action = action
        self.leading = leading
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                leading()
                HStack(spacing: 6) {
                    Text(title)
                        .font(.system(size: 15))
                        .foregroundStyle(Palette.text)
                        .lineLimit(1)
                    if mark {
                        Image(systemName: "star.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(Palette.muted)
                            .accessibilityLabel(AppsList.Copy.mark)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let star {
                    Image(systemName: star ? "star.fill" : "star")
                        .font(.system(size: 17))
                        .foregroundStyle(star ? Palette.accent : Palette.muted)
                        .frame(width: 28)
                        .accessibilityLabel(star ? AppsList.Copy.mark : "Not a favorite")
                }
                if let trailing {
                    // Whole, on one line, whatever the title's length: the title truncates instead
                    // ("Not paired", "Update Sill" and "3 windows" hold a space).
                    Text(trailing)
                        .font(.system(size: 13))
                        .foregroundStyle(Palette.muted)
                        .fixedSize()
                }
            }
            .padding(.horizontal, 10)
            .frame(height: height)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(highlighted ? Palette.control : Color.clear))
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Larger Picture's view of what streams

extension PhonePortraitLayout.Streaming {
    /// What the Mac's window list says streams (`StreamClient.active`), as Larger Picture's rule
    /// (`PhonePortraitLayout.largerPicture(switchOn:streaming:)`) reads it.
    init(_ source: StreamSource) {
        switch source {
        case .none: self = .nothing
        case .desktop: self = .desktop
        case .window: self = .window
        }
    }
}

#if DEBUG
/// The harness's `-SillPictureFill 1`: the mock's picture, black otherwise, drawn blue with a white rim where the video's
/// layer would show it (fitted to its shape, as `.resizeAspect`), so a photo shows its place; in the landscape layouts'
/// stream panel (StreamScreen) and the upright ones' picture pane (PortraitStreamScreen).
/// `desktop` draws a Mac's desktop there instead (HarnessDesktop). Nothing before there is a picture.
struct HarnessPictureFill: View {
    private static let desktop = UserDefaults.standard.string(forKey: "SillPictureFill") == "desktop"
    static let on = UserDefaults.standard.bool(forKey: "SillPictureFill") || desktop
    let videoSize: CGSize

    var body: some View {
        if videoSize.width > 0, videoSize.height > 0 {
            if Self.desktop {
                HarnessDesktop(videoSize: videoSize)
            } else {
                Rectangle().fill(Color(red: 0.22, green: 0.42, blue: 0.72))
                    .overlay(Rectangle().strokeBorder(Color.white, lineWidth: 2))
                    .aspectRatio(videoSize, contentMode: .fit)
                    .allowsHitTesting(false)
            }
        }
    }
}
#endif
