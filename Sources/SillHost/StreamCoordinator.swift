import Foundation
import AppKit
import Network
import ScreenCaptureKit
import StreamProtocol

/// Owns the pipeline for the life of the process and points it at whatever source the client
/// picks. Threading: this class is main-actor; frames flow capture queue → VT thread → network
/// queue without touching it. Network callbacks hop here with Task { @MainActor }.
@MainActor
package final class StreamCoordinator {
    /// The knobs (HostConfig.swift): the CLI's `standard` values and flag, or the app's Settings.
    /// A new value is taken only between pipelines, inside `select` (see `setTarget`), so one
    /// pipeline never mixes two. The knob properties below read it, so every existing read keeps
    /// its text.
    package private(set) var config: HostConfig
    /// Settings from the app or a device that wait for the next `select` (a restart, or a switch in
    /// flight). This, else `config`, is the `target`: what the Mac's menu and the devices show.
    private var pendingConfig: HostConfig?
    /// Ceiling for the stream rate (HostConfig). Each device asks for its own panel's rate
    /// through the viewport: 120 on ProMotion, 60 elsewhere, 60 while Low Power Mode caps it.
    private var maxFPS: Int { config.maxFPS }
    /// The rate the current pipeline runs at, re-read from `wantedFPS` at every select. The capture's cap (EvenCap), the
    /// encoder session and the stage's display follow it; the Virtual Desktop does not (VirtualDesktopSize.rate: the devices' screens).
    private(set) var fps: Int = 60
    /// Each connected client's wanted rate (60 for one that has not said). The stream runs at the
    /// highest, so a ProMotion device is not held to a 60 Hz one beside it; a re-sent viewport
    /// from either is then a no-op instead of a restart. Cleared when the client leaves.
    private var clientFPS: [ObjectIdentifier: Int] = [:]
    /// The devices whose picture nobody looks at now (DeviceTakes: their person left Sill). As a device that left, one asks for nothing meanwhile.
    private var unwatched: Set<ObjectIdentifier> = []
    /// Whether a device counts among those that ask for a rate: one that looks at the picture, or any while none does (nothing changes then).
    private func asks(_ id: ObjectIdentifier) -> Bool { !unwatched.contains(id) || unwatched.isSuperset(of: clientFPS.keys) }
    /// The highest rate asked: by the devices, and on the Virtual Desktop by one that left a moment ago (`screensLeft`), as its display keeps the rate
    /// for that long, so that a short absence restarts nothing. Each device is sent its own rate from that (`paceDevices`, DevicePace).
    private var streamAsked: Int? {
        let left = active == .desktop && virtualDesktopShown ? screensLeft.counting(at: CFAbsoluteTimeGetCurrent(), hold: desktopLife.graceSeconds).map(\.asks) : []
        let now = clientFPS.filter { asks($0.key) }.map(\.value)
        return now.isEmpty ? nil : (now + left).max()
    }
    private var wantedFPS: Int { ruling(software: nil).rate }
    /// What the next pipeline will run at: the software encoder is not asked for more than 60.
    private var effectiveFPS: Int { ruling(software: useSoftwareEncoder ? softwareMost : nil).rate }
    /// The rate the devices ask, held to the Frame Rate limit, to the software encoder's most while it carries the stream
    /// and, when given, to a display's refresh rate, and which of them holds it (StreamRate.ruling).
    private func ruling(software: Int?, displayHz: Double? = nil) -> StreamRate.Ruling {
        StreamRate.ruling(asked: streamAsked, limit: maxFPS, software: software, displayHz: displayHz)
    }
    /// The refresh rate of the display the running stream shows (`shownHz`), read as its capture started; nil for none
    /// known. Stats for Nerds says when it holds the stream (`sendMacStats`).
    private var streamDisplayHz: Double?
    /// The refresh rate of the display under the window that streams in regular mode; nil for one staged on Sill's own
    /// display, which is made at the stream's rate, and with no window. Its stream is held to it, as the Desktop's to its
    /// stop's: a window on a 60 Hz monitor streams at 60, at the 60 fps bitrate, to a 120 Hz iPad (`streamRate`).
    private var windowHz: Double?
    /// The rate the next pipeline for `source` runs at: the devices' (`wanted`, `effectiveFPS` unless
    /// said), and the Desktop's held to its stop's refresh rate (DesktopDisplays.rate): a 60 Hz monitor's
    /// Desktop streams at 60, at the 60 fps bitrate, to a 120 Hz iPad, since its capture gives no more; on Sill's
    /// own display (a Mac with no working screen: no stop), to that display's (VirtualDesktopSize.refreshHeld). A
    /// test host's test pattern only under SILL_TEST_DISPLAYS, whose stops say their rate, or once SILL_TEST_HEADLESS's
    /// display was said to be made, at the rate said. A window's in regular mode held to its display's (`windowHz`).
    private func streamRate(for source: StreamSource, wanted: Int? = nil) -> Int {
        let wanted = wanted ?? effectiveFPS
        if case .window = source { return DesktopDisplays.rate(wanted, refreshHz: windowHz) }
        guard source == .desktop, !synthetic || catalog.testDisplays != nil || testHeadlessMade else { return wanted }
        return DesktopDisplays.rate(wanted, refreshHz: VirtualDesktopSize.refreshHeld(stop: catalog.desktopStop?.refreshHz, sills: headlessHz,
                                                                                         onSills: desktopOnSills(catalog.display?.displayID)))
    }

    /// Whether the Desktop's display `id` is Sill's own (a test host: once its display was said to be made, the test
    /// pattern stands for it; under SILL_TEST_VIRTUAL_DESKTOP, its stop among the test's).
    private func desktopOnSills(_ id: UInt32?) -> Bool {
        if testVirtualDesktop, testHeadlessFile == nil { return displays.isSaid(.desktop) && id == Self.testVirtualDesktopID }
        if testHeadlessMade { return true }
        guard let made = headlessDisplay?.displayID, made != 0 else { return false }
        return id == made
    }
    /// The bitrate knob is per 60 fps; a faster stream gets proportionally more so each frame
    /// keeps its share of bits.
    private var streamBitrate: Int { StreamBits.bitrate(per60: bitrate, fps: fps) }
    /// The quality the pipeline runs: the away pair while it runs the away quality (`awayRunning`),
    /// else the home pair (HostConfig.effective).
    private var scale: CGFloat { config.effective(away: awayRunning).captureScale }
    private var bitrate: Int { config.effective(away: awayRunning).bitrate }
    private var prioritizeSpeed: Bool { config.prioritizeSpeed }

    let server: StreamServer

    /// Holds (or releases) new sessions at every door, and says how many are connected now
    /// (StreamServer.holdNewSessions): the automatic update's last look before it installs.
    package func holdNewSessions(_ hold: Bool) -> Int { server.holdNewSessions(hold) }
    /// A sleeping display gives the stream black frames (issue #134): a device's session connecting,
    /// and what a person does to the Mac from it, are user activity on the Mac, declared as a key press
    /// would be (`deviceActive`). DisplayWake alone decides which messages count and when (`handle`
    /// forwards every one); DisplayActivity makes the call, off the main actor. Nothing is held: the
    /// display sleeps again by the Mac's own setting once no device uses it. A test host
    /// (`--synthetic`, as `injector.dryRun`) only counts `disp.wakeDry`.
    private var displayWake: DisplayWake
    private let displayActivity: DisplayActivity
    /// The parameter sets that last went out, forgotten as each stream starts (`select`): a stream's
    /// first, and any that differ, are a new frame size for the devices (`parameterSetsSent`).
    private var lastParameterSets: Data?
    let catalog = WindowCatalog()
    let capture = WindowCapture()
    /// `--synthetic`: the Desktop source streams a test pattern instead of the screen.
    let synthetic: Bool
    let syntheticCapture = SyntheticCapture()
    /// A locked Mac's placeholder (LockPolicy): a black still, no ScreenCaptureKit.
    let stillCapture = StillCapture()
    /// The Connection Test's picture, in the capture's place while a test asks for it (docs/connection-test-plan.md).
    private let testPicture = ConnectionTestPicture()
    /// The encoder's figures of each second it ran, and when it began (ProcessInfo's uptime).
    private var testSeconds: [ConnectionTest.Second] = []
    private var testBegan = 0.0
    let injector = InputInjector()
    /// The field that has the Mac's keyboard, read when a device asks after a dictated line break (kind 56,
    /// LineBreakField): its number and whether ⇧Return is a new line there, nothing of its text.
    let focusedField = FocusedField()
    let sizer = WindowSizer()
    /// The Mac's pointer (PointerWatch): who moves it, and where it is in the streamed source, for
    /// the devices that are not moving it (kind 26, sent by StreamServer). Its geometry follows the
    /// source (`pointerGeometry`); InputInjector and VirtualStage note Sill's own motion there.
    let pointer: PointerWatch
    /// The test pattern's size in points (a synthetic host's Desktop), and the space the TEST ONLY
    /// scripted pointer moves in.
    static let testPatternRect = CGRect(x: 0, y: 0, width: 1512, height: 949)
    /// TEST ONLY (SILL_TEST_SOFTWARE_ENCODER=1, a synthetic host): every stream runs on the software
    /// encoder, the launch probe never runs and the re-check never starts, so no test touches the
    /// Mac's one hardware encoder while Noah streams (PointerTestHooks).
    private let softwareOnly: Bool
    /// The most the software encoder is asked for: 60, or what that hook says.
    private let softwareMost: Int
    /// The TEST ONLY hooks' lines (PointerTestHooks, InputInjector.testInputLog, `keyframeIgnoreHook`,
    /// FirewallCheck.TestHook), printed as `start` begins; empty without them.
    private let testHookLines: [String]
    /// The macOS firewall (FirewallRule, a user's report of 2026-10-29): the paths a rule may name
    /// for this process, the TEST ONLY answers a test host takes instead of asking, and one check at
    /// a time (`checkFirewall`), with one more after it when asked meanwhile.
    private let firewallPaths: FirewallRule.Paths
    private let firewallHook: FirewallCheck.TestHook?
    private var firewallChecking = false
    private var firewallAgain = false
    /// A picked window streams from its own HiDPI display (see VirtualStage): the CLI's
    /// `--virtual-display`, or the app's setting. Every branch this adds is behind this flag;
    /// without it the coordinator behaves as before. It changes only inside `select` (`adopt`).
    private var virtualDisplay: Bool { config.virtualDisplay }
    /// This process runs NSApplication's event loop (the app always, the CLI under
    /// --virtual-display), so `NSWorkspace.frontmostApplication` is current (see `activePID`).
    /// The virtual display needs that loop too: without it the setting is forced off.
    private let appKitLoop: Bool
    /// When the apps were last used and updated, for a device's Apps list (kind 63). Kept by Sill.app alone.
    private let appDates: AppDatesHub
    /// The keys of the devices' key rows that this Mac does itself (kind 67), and the apps in the order they were used,
    /// for Switch App.
    private let macKeys: MacKeyHub
    private var recentApps = MacKeyPolicy.RecentApps()
    private var recentAppWatch: [NSObjectProtocol] = []
    /// Every display Sill makes (SillDisplays, docs/virtual-desktop-plan.md §9): the stage's and the Desktop's.
    let displays: SillDisplays
    let stage: VirtualStage
    /// What the menu bar app shows. Written here, at the moment things happen; never read back.
    package let status: HostStatus
    /// Lock this Mac when the last device leaves (PrivacyLock, PrivacyPolicy; docs/privacy-mode-plan.md, part 1): the
    /// server's count of registered sessions, each session's route as it registers, the switches (at once, from
    /// `setTarget`), the lock's reading and a quit go to it. Only Sill.app's own (`testHooks` false, not `synthetic`:
    /// PrivacyPolicy.locksForReal) locks; the CLI's, the bare SillMenuBar binary's and a test host's lock nothing and
    /// put no display to sleep: they say what they would do.
    private let privacy: PrivacyLock
    /// Darken this Mac's screen while a device uses it (PrivacyScreen, DarkenPolicy; docs/privacy-mode-plan.md, part 2):
    /// the registered sessions away and at home (at a connect before the wake, rule 5), the switches (at once, from
    /// `setTarget`), the lock's reading, a paired device's input at the locked screen and a quit go to it. Only Sill.app's
    /// own darkens (DarkenPolicy.darkensForReal, the lock's rule: its black windows, its watch on this Mac's own input,
    /// its watchdog); the CLI's, the bare SillMenuBar binary's and a test host's draw nothing, watch nothing, lock
    /// nothing and never quit for the watchdog: they say what they would.
    private let darken: PrivacyScreen
    /// Set by the signal handler: a select in flight when Ctrl-C lands must not stage anything new.
    private var shuttingDown = false
    private var stageLosses = 0
    /// The private CGVirtualDisplay API is checked once per run, the first time the mode is on.
    private var apiChecked = false
    /// Why that check failed, if it did: the virtual display then stays off for the whole run.
    private var apiProblem: String?
    private var encoder: HEVCEncoder? { didSet { encoderBox.current = encoder } }
    /// The display's own pixel scale under the running pipeline (CaptureScale): ScreenCaptureKit's for
    /// its filter (`pointPixelScale`), Sill's virtual display's (2) for a staged window, nil for the
    /// test pattern. Set with `active` as a pipeline starts (`startPipeline`); the injector lands
    /// input on that display's last pixel row and column at most (InputLanding).
    private var streamDisplayScale: CGFloat?
    /// Hardware HEVC normally. When a hardware session stops returning frames, or the launch probe
    /// gets no answer, the stream runs on the software encoder at 1x (Standard: half the scale each
    /// way on a Retina display, the hardware's own on a 1x one) and up to 60 fps, slow but alive
    /// (`enterSoftwareFallback`), until a re-check finds the hardware keeping up with the stream
    /// again (`recheckLoop`, `hardwareIsBack`). The hardware has been stuck for hours (2026-09-22)
    /// and busy for seconds (2026-09-24, when this used to last until the host relaunched: 3 h at
    /// half resolution, a Retina display's Standard, after a 1.8 s stall).
    private var useSoftwareEncoder = false
    private var softwareRestarts = 0
    private var lastSoftwareHangAt: CFAbsoluteTime = 0
    /// The re-check while on the software encoder. It runs only while a device is connected, so an
    /// idle host opens no hardware session. Only the task itself clears it, when its loop has ended
    /// (`stopRecheck` only cancels), so there is never a second loop, and never two tests at once;
    /// `recheckToken` keeps an ended task from clearing a newer one.
    private var recheckTask: Task<Void, Never>?
    private var recheckToken = 0
    /// Seconds from one re-check to the next: 30 at first, doubled up to 300 by a check where the
    /// hardware did not keep up (no answer, or too slow) or by a hardware hang within 5 min of a
    /// return (the busy spell was still on), and back to 30 when a return had lasted 10 min.
    private var recheckInterval = StreamCoordinator.recheckFirstInterval
    /// When the next re-check may run, and when the last one ran (or the fallback began).
    private var recheckDue: CFAbsoluteTime = 0
    private var lastRecheck: CFAbsoluteTime = 0
    /// The re-check found `maxStuckProbes` probes still stuck and said so; cleared by a return.
    private var recheckHeldBack = false
    /// When the stream last went back to the hardware encoder (0: never), and the newest encoder
    /// at that moment: a hang reported by an encoder no newer than that is stale and must not put
    /// the host back on the software encoder.
    private var lastReturnAt: CFAbsoluteTime = 0
    private var returnSerial = 0
    /// 30 s, and 300 s at most. TEST ONLY: `SILL_TEST_RECHECK_SECONDS=N` makes them N and 10 N, so
    /// the backoff and the stuck-probe limit can be run through in a minute.
    private static let recheckFirstInterval = TimeInterval(ProcessInfo.processInfo.environment["SILL_TEST_RECHECK_SECONDS"] ?? "") ?? 30
    private static let recheckMaxInterval = recheckFirstInterval * 10
    /// A hang this soon after a return doubles the interval; a return that lasted this long resets it.
    private static let returnDidNotLast: TimeInterval = 300
    private static let returnLasted: TimeInterval = 600
    /// What the encoder engine does alone, in pixels a second, for the rate a return needs
    /// (`EncoderProbe.returnBar`): the best any re-check's test measured this run, and until then
    /// an assumed rate below what this Mac's engine does.
    private var enginePixelRate = EncoderProbe.assumedEnginePixelRate
    /// TEST ONLY. `SILL_TEST_PROBE_SIZE=WxH`: the re-check tests this size instead of the stream's,
    /// as for a Retina 5K or 6K Desktop on a smaller screen. Read once; nil without it.
    private static let testProbeSize: (width: Int, height: Int)? = {
        let parts = (ProcessInfo.processInfo.environment["SILL_TEST_PROBE_SIZE"] ?? "").split(separator: "x").compactMap { Int($0) }
        guard parts.count == 2, parts[0] >= 64, parts[1] >= 64 else { return nil }
        return (parts[0] & ~1, parts[1] & ~1)
    }()
    /// Probes whose frame never came back each hold a blocked thread (a stuck encoder never lets
    /// go); with this many out, the re-check stops probing until one comes back. A busy encoder
    /// hands them back within seconds, so only a stuck one reaches it (after 22–28 min of checks
    /// with no answer).
    private static let maxStuckProbes = 8
    /// The current encoder, readable off the main actor: the network queue asks it for a keyframe
    /// after dropping a delta. A lock instead of an actor hop keeps that request immediate.
    private let encoderBox = EncoderBox()
    private final class EncoderBox: @unchecked Sendable {
        private let lock = NSLock()
        private var value: HEVCEncoder?
        var current: HEVCEncoder? {
            get { lock.lock(); defer { lock.unlock() }; return value }
            set { lock.lock(); value = newValue; lock.unlock() }
        }
    }
    package private(set) var active: StreamSource = .none {
        didSet {
            // One line each time the source changes (#532, for #346), with why: `select`'s caller's reason, or
            // the one a path set for this change (`nextSourceWhy`); a source `select` did not reach could not start.
            if active != oldValue {
                let why = SourceChange.why(set: nextSourceWhy, selecting: selecting, now: active, name: sourceName)
                let name = sourceName(active)
                print(SourceChange.line(from: activeName, to: name, why: why))
                activeName = name
            }
            nextSourceWhy = nil
            if case .window(let id) = active { catalog.activeWindowID = id } else { catalog.activeWindowID = nil }
            if asItIs.map({ active != .window($0.window) }) == true { asItIs = nil }
            if active != oldValue { handover = FullScreenPick.Handover() }
            if streamedHandle.map({ active != .window($0.windowID) }) == true { streamedHandle = nil }
            if active == .none { status.update { $0.stream = nil } }
            if active == .none || active == .desktop { stageHold = nil }
            server.setStreaming(active != .none)   // link keepalive ticks while a source is live
            // The Mac's cursor shape, never while it is locked (LockPolicy: another user's, or the lock screen's).
            cursorShapes.running = active != .none && lockAllowed.pointer
            textFocusFollow()
            pointer.setGeometry(pointerGeometry(), fps: fps)   // also on a restart of the same source
            menuTargetChanged()                     // the menus' app follows the source (only for devices that asked)
            audioFollow()                           // and the sound (the same app keeps its stream)
            if active != oldValue { titleBarLetsGo() }
            nativeTouch.sourceChanged()             // fingers that were on the picture before are taken back
            pushNativeTouch()                       // and the touchscreen follows to the display shown
        }
    }
    /// The source `select` is going to and its caller's reason (SourceChange), while it runs; nil outside it.
    private var selecting: (target: StreamSource, why: SourceChange.Why)?
    /// The reason for the next change of `active` when it is not `select`'s caller's (the lock mid-switch).
    private var nextSourceWhy: SourceChange.Why?
    /// What streams, as the log names it: kept, because a closed window is no longer in the catalog to be named.
    private var activeName = SourceChange.nothing

    /// A source as the log names it (SourceChange): a window by its app and title as the catalog lists it.
    private func sourceName(_ source: StreamSource) -> String {
        switch source {
        case .none: return SourceChange.nothing
        case .desktop: return SourceChange.desktop
        case .window(let id):
            guard let w = catalog.listed.first(where: { $0.id == id }) else { return "window \(id)" }
            return SourceChange.name(window: w.appName, title: w.title)
        }
    }
    private var rectCache: (id: CGWindowID, rect: CGRect, at: CFAbsoluteTime)?
    private var pendingLaunch: String?
    private var switching = false
    /// The stage generation whose latest catalog look still needs judging. Kept across a switch,
    /// but discarded when that stage is released or replaced.
    private var pendingStageCaptureRefresh: Int?
    /// Fallback virtual display created for Desktop mode on a headless Mac or closed-lid MacBook (#61): the Desktop
    /// role's display, made and removed by SillDisplays, as every display of Sill's.
    private var headlessDisplay: VirtualDisplay? { displays.display(.desktop) }
    private var releasingHeadless = false
    /// The displays as this session has looked at them, and the rules for making Sill's display and for its going
    /// (HeadlessDesktopPolicy.Watch: Noah's test of 2026-11-12). Fed by macOS's reconfiguration callback, the
    /// Desktop's select, the lock's changes and a wake (`lookAtDisplays`).
    private var displayWatch = HeadlessDesktopPolicy.Watch()
    /// The displays' numbers (DisplayNumbers, issue #357): when this Mac's displays last changed (seconds of uptime), the
    /// look once they have been quiet (`lookAtNumbers`), and the numbers as the log last said them.
    private var displaysChangedAt = -Double.infinity
    private var numbersLook: Task<Void, Never>?
    private var numbersSaid = ""
    /// The look `Watch.release` asked for, at the end of a real screen's two seconds (`scheduleReleaseCheck`).
    private var releaseCheck: Task<Void, Never>?
    /// The closed lid (LidLock, Noah's decision of 2026-12-15): its closings and the lock once a closing
    /// (`lookAtLid`), the person's Lock Screen setting as last read (`refreshLidPassword`), the look a wait asked for,
    /// the lid's own notification (LidWatcher), and the arrangement Sill changed to make its display the main one
    /// (`arrangeMain`: the origins to put back, and the display it last tried).
    private var lidLock = LidLock.Watch()
    private var lidPassword: LidLock.Password = .unknown
    private var lidCheck: Task<Void, Never>?
    private var lidWatcher: LidWatcher?
    private var mainOrigins: [UInt32: CGPoint]?
    private var mainTried: UInt32?
    /// A closing with no real screen left (LidLock.Closing, fed by every look): Sill's display is made at once, at the
    /// closing and at any wake after it (`keepPictureThroughLid`), while `lidMaking`; this Mac held awake for it
    /// meanwhile (`lidAwake`, at most LidLock.awakeCap); the lid as the log last said it (one line a change, not one a
    /// notification: macOS also sends the lid's notification at a wake).
    private var lidClosing = LidLock.Closing()
    private var lidMaking = false
    private var lidAwake: LidAwake?
    private var lidAwakeEnd: Task<Void, Never>?
    private var lidSaid: Bool?
    /// What the last list said of `lockOnSills` (LidLock.typesBlind), so a change of it sends the list again.
    private var lockOnSillsSent = false
    /// What macOS last said of the screens: asleep (NSWorkspace's screensDidSleep; a test host's `screens asleep` line
    /// coming) until it says they woke (screensDidWake; the line going), a person at a device has activity declared
    /// (it wakes them: `personDeclared`), a look finds a real display working, or this session is unlocked or back on
    /// the console (each needs them awake). Sill's display waits for the wake (HeadlessDesktopPolicy.screensAsleep,
    /// Watch.make).
    private var screensSaidAsleep = false
    /// The last look's counts (`displaysNow`), for the line a Desktop prints when the screens are asleep, not gone.
    private var lastDisplaysSeen: (active: Int, online: Int, lidClosed: Bool)?
    /// The two lines of the screens' sleep, each once: "asleep, not gone" until a real display works again, "none
    /// made until they wake" until they wake.
    private var saidAsleepNotGone = false
    private var saidWaitsForWake = false
    /// TEST ONLY. `SILL_TEST_HEADLESS=<file>` on a --synthetic host: its displays are what the file lists
    /// (HeadlessDesktopPolicy.testHeadlessList), so the rules and their looks run for real against a scripted list, and
    /// Sill's display is only said to be made (`testHeadlessMade`) and removed, never made. Nil otherwise.
    private let testHeadlessFile: String?
    /// TEST ONLY: the display a test host with SILL_TEST_HEADLESS said it made (listed as Sill's, active): SillDisplays'
    /// said Desktop display (`say`), never made.
    private var testHeadlessMade: Bool { displays.isSaid(.desktop) }
    /// Sill's display exists (or, on a test host, was said to be made).
    private var hasHeadlessDisplay: Bool { displays.exists(.desktop) }
    /// Each connection's last viewport and whose came last, and the device that asked for the Desktop last (its pick of
    /// it, or a step: kind 47): Sill's display is that device's size and rate (VirtualDesktopSize.matched, Noah's decision
    /// of 2026-11-18), never only the last viewport any device sent.
    private var viewports: [ObjectIdentifier: Viewport] = [:]
    private var newestViewport: ObjectIdentifier?
    /// The screens of devices that just left (VirtualDesktopSize.ScreensLeft).
    private var screensLeft = VirtualDesktopSize.ScreensLeft()
    private var desktopAsker: ObjectIdentifier?
    /// Sill's display's last confirmed refresh rate (a test host's said one): the Desktop's rate is held to it
    /// while the Desktop shows it (`streamRate`, VirtualDesktopSize.refreshHeld).
    private var headlessHz: Double?
    /// The rate Sill's headless display would not take (`raiseHeadlessRate`): not asked for again at every viewport, only
    /// once a device connects after the last one left, or of another display. Nil: none.
    private var headlessRefusedHz: Int?
    /// The guard for #380 (DisplayMakeGuard): Sill.app's marker in Application Support and its count, or a test host's
    /// under SILL_TEST_MAKE_GUARD; nil in the CLI, which keeps none.
    private let displayGuard: DisplayMakeGuard.Store?
    /// Its line for a Desktop with no real screen, once a run.
    private var saidGuardHolds = false
    /// The line for a Desktop with no real screen while the person's switch is off (HostConfig.headlessDisplay), once
    /// until it is turned on again.
    private var saidSwitchedOff = false
    // The Virtual Desktop (phase 2b of docs/virtual-desktop-plan.md as revised 2026-11-18; HostConfig.virtualDesktop, off by
    // default): the last of the Desktop's stops, Sill's Desktop display (SillDisplays' `.desktop`, the same identity as a
    // Mac with no screen's: one display in two roles), made when a device shows its stop, kept while a device that showed it
    // is connected (or, with HostConfig.virtualDesktopOnlyWhileShown, while shown) and its grace after
    // (HostConfig.virtualDesktopWait: 30 s in Sill.app, or 5), its windows moved to the main display as it goes and back as it
    // returns. `lookAtVirtualDesktop` asks its rule.
    /// When it exists (VirtualDesktopLife): told of every make and removal of the Desktop's display, either role.
    private var desktopLife: VirtualDesktopLife
    /// The devices that hold it: those connected while it was shown (VirtualDesktopLife.Holders), kept by each look.
    private var desktopHolders = VirtualDesktopLife.Holders()
    /// A new size for it that waits until a device shows it anew (VirtualDesktopLife.Refit).
    private var desktopRefit = VirtualDesktopLife.Refit()
    /// TEST ONLY: a test host's grace (SILL_TEST_VD_GRACE), which Settings' wait never replaces; nil: the config's.
    private let testVirtualDesktopGrace: Double?
    /// The windows Sill moved off it, back when it returns in this run (DesktopWindowLedger, memory only).
    private var desktopBook = DesktopWindowLedger.Book<WindowSizer.Placement>()
    /// Its matched device's space over time (VirtualDesktopSize.Follow), from its make; nil while it does not exist.
    private var desktopFollow: VirtualDesktopSize.Follow?
    /// What it is now (nil while it does not exist).
    private var virtualDesktopNow: VirtualDesktopNow?
    private struct VirtualDesktopNow {
        /// Its size and rate: as it came up, or as a follow in place left it.
        var size: VirtualDesktopSize.Size
        var hz: Int
        /// The rate it was last asked for (made at, or followed to): what a change of the rate it should have is compared
        /// with (VirtualDesktopSize.rateStep), never the rate it came up at, so a display macOS keeps at another is not asked
        /// again and again.
        var askedHz: Int
        /// The rate it came up at when it was made: apps on it may keep it for good (VirtualDesktopSize.rateStep).
        var madeHz: Int
        /// The most it can take in place (VirtualDesktopSize.backing; the display's own, VirtualDisplay.backing).
        var backing: VirtualDesktopSize.Backing
        /// The device it is for (plan §5's matched device: the one it was made for, or that stepped onto it since; once
        /// that one left, the one the make's rule names next: `adoptVirtualDesktopDevice`); nil while none, and from the
        /// moment that one leaves (a later connection's object may take the same address, and so the same identifier).
        var device: ObjectIdentifier?
        var deviceName: String?
        /// Whether it showed the last look: a device that shows it again has its space looked at again (`.shown`).
        var shown = true
        /// The person's choice of a size as it was made (HostConfig.virtualDesktopSize; nil: made as the display of a Mac with
        /// no screen), and whether its device wants a size it could not take in place while it stays: `virtualDesktopRefits`.
        var choice: String?
        var missed = false
    }
    /// This run, a change of the Virtual Desktop's rate in place did not work out: macOS refused it, or an app open on it stayed at the rate the
    /// display was made at (VirtualDesktopSize.rateStep's `keeps`). Never tried again where it matters, so nothing goes round and round.
    private var ratesStay = false
    /// A follow in place under way (`followVirtualDesktopInPlace`): the Desktop's display follower waits for its end, which
    /// restarts the Desktop once, at the size it ends at (probe P2c: a turn is two reconfigurations, 1x then 2x).
    private var virtualDesktopResizing = false
    /// An iPhone's pixel-for-pixel sizes macOS did not keep this run (VirtualDesktopSize.id; at a make, or in place): each
    /// is asked as the size that works from then on (VirtualDesktopSize.device(space:screen:refused:), its line once).
    private var phoneRefused: Set<String> = []
    /// The sizes a Virtual Desktop has been at in this run, made or followed in place, less those that did not land since: macOS keeps
    /// those (VirtualDesktopSize.saysNotKept).
    private var virtualDesktopHad: Set<String> = []
    /// A chosen size's picture held to the smallest budget among the devices connected (part B, VirtualDesktopBudget): the
    /// Desktop's capture size before the hold and after it, while the Desktop streams the Virtual Desktop at a chosen size;
    /// nil otherwise. Its line, once a hold.
    private var budgetHold: (from: (width: Int, height: Int), fps: Int, to: (width: Int, height: Int))?
    private var budgetHoldLine: String?
    /// What this Mac's encoder carries of the chosen size (`lookAtVirtualDesktopEncoder`), by the size's id and rate it was
    /// asked for ("2752x2064@2:120"), so each is asked once a run; its line once.
    private var encoderCarried: [String: VirtualDesktopBudget.Encoder] = [:]
    private var encoderCarriedLine: String?
    private var encoderMeasuring = false
    /// TEST ONLY (SILL_TEST_ENCODER, a test host): what its encoder is said to carry (`widest`, `fps`), for the gates; nil.
    private let testEncoder: VirtualDesktopBudget.Encoder?
    /// TEST ONLY: a test host's said Virtual Desktop as Noah's probes measured a display (VirtualDesktopSize.TestDisplay),
    /// and SILL_TEST_VD_STEPS' knobs for it.
    private var testVirtualDisplay: VirtualDesktopSize.TestDisplay?
    private let testVirtualDesktopKnobs: VirtualDesktopSize.TestKnobs
    /// The Mac's screens as they were before Sill last made the Virtual Desktop (MainDisplay.before): where they go back to
    /// when macOS makes it the main display (`giveMainBack`). TEST ONLY beside it: macOS's side of that on a test host
    /// (SILL_TEST_VD_STEPS' `main`, `main-kept` and `main-follow`); nil otherwise.
    private var screensBefore: [MainDisplay.Place] = []
    // Show it on this Mac's screens too (HostConfig.virtualDesktopMirrored; ScreenMirror): what was asked, and each screen as
    // it was before: what it mirrored, its mode and its place.
    private var mirror = ScreenMirror()
    private var mirrorWas: [UInt32: (mirrors: UInt32?, mode: CGDisplayMode?, frame: CGRect)] = [:]
    private var testMainDisplay: MainDisplay.TestMac?
    /// The one look scheduled (the grace's end, the spacing's, a real screen's 2 s, a follow's settle), replaced by each look.
    private var virtualDesktopCheck: Task<Void, Never>?
    /// A make or a removal under way (their awaits): a look meanwhile is left to its end, which looks again.
    private var virtualDesktopChanging = false
    /// A make or a removal the spacing holds back, since when, and whether ten changes in a minute hold it (its line once done).
    private var virtualDesktopWaited: (since: Double, fullMinute: Bool)?
    /// A make that failed this run (the error, or that it never came up): no more tries until its switch is turned off and
    /// on (VirtualDesktopWords.failed), as the stage's failures.
    private var virtualDesktopFailure: String?
    /// The kept-while-locked line, once a lock.
    private var saidVirtualDesktopKept = false
    /// The device that switched it on, shown it once its switch is taken (open decision 12 (a): `virtualDesktopSwitched`).
    private var showVirtualDesktopTo: ObjectIdentifier?
    /// TEST ONLY (SILL_TEST_VIRTUAL_DESKTOP with SILL_TEST_DISPLAYS on a test host, VirtualDesktopLife.testHook): this host can
    /// have the Virtual Desktop and only says it makes it, listed as one more test stop (`testVirtualDesktopID`).
    private let testVirtualDesktop: Bool
    private static let testVirtualDesktopID: UInt32 = 0x5D
    // Open Apps on the Virtual Desktop (HostConfig.virtualDesktopApps; VirtualDesktopApps): the apps opened to go there whose
    // first window has not come yet, the windows brought over with where each was, and a test host's said apps.
    private var desktopLaunches = VirtualDesktopApps.Waits()
    private var desktopHomes = VirtualDesktopApps.Homes()
    /// TEST ONLY (SILL_TEST_VD_APPS on a test host whose Virtual Desktop is only said): its apps and windows, only said.
    private var testApps: VirtualDesktopApps.TestApps?
    // Bring Windows to the Desktop (DesktopBring; kind 54): the devices whose hello says they have it (their launches are
    // plain picks, never Open Apps on the Virtual Desktop), and the apps opened by a kind 54 whose first window is waited
    // for in `desktopLaunches`, each with its Fill the Desktop (an app waited for without one is Open Apps on the Virtual
    // Desktop's).
    private var desktopPickers = Set<ObjectIdentifier>()
    private var bringFills: [String: Bool] = [:]
    // Start on the Virtual Desktop (DesktopDisplays.startsOnVirtual): the devices whose hello asked to start there, from
    // their hello until a stream starts (`select`'s end): a device that joins a stream, or whose first one has started, is
    // moved nowhere by it later. True: a quick launch's, whatever stop still stands (DesktopDisplays.startOutright).
    private var virtualStarters: [ObjectIdentifier: Bool] = [:]
    /// The apps a kind 54 opened hidden, until their first window is on the Desktop and they show (DesktopBring.Hidden).
    private var openedHidden: [String: DesktopBring.Hidden] = [:]
    /// The waited apps a look is out for (AppReach.waited): one look at a time for each.
    private var lookedFor = Set<String>()

    // HDR (HDRPolicy, HostConfig.hdr): what each connected device's hello said of it (nil: none yet, since `at`),
    // the curve that streams now, whether a stream or a display failed in it this run, whether the last second's look found
    // it owed another way (`hdrLook`), how the encoder holds the rate, and a test host's hook with what its said displays are.
    private var hdrDevices: [ObjectIdentifier: (said: Int??, at: Double)] = [:]
    private var hdrRuns = HDRChoice.off
    private var hdrRefused = false
    private var hdrDisplayRefused = false
    /// Another display in the Virtual Desktop's place was no use since Color was chosen (VirtualDesktopLife.swapEnd).
    private var hdrStaysAsMade = false
    /// Color did not change in place once in this run (VirtualDesktopColor): this Mac's displays are swapped for it from then on.
    private var colorInPlaceFailed = false
    private var hdrOwed = false
    private var hdrPace: HDRPolicy.Pace?
    private var testHDR = false
    private var testHDRSteps: [(choice: HDRChoice, at: Double)] = []
    private var testHDRRooms: [(screen: Int, room: Double, at: Double)] = []
    private var testRooms: [UInt32: Double] = [:]
    private var testDisplayHDR: Bool?
    /// `HDRPolicy.noScreenLine` was said for the display there is, at the Color there is.
    private var saidNoScreenHDR = false
    /// Whether this Mac can stream HDR at all (HDRPolicy.macCan): looked up once, by a host that could capture one.
    private lazy var hdrMacCan: Bool = {
        if testHDR { return testVirtualDesktop || testHeadlessFile != nil }
        guard appKitLoop, !synthetic else { return false }
        #if arch(arm64)
        let silicon = true
        #else
        let silicon = false
        #endif
        return HDRPolicy.macCan(macOS: ProcessInfo.processInfo.operatingSystemVersion.majorVersion, appleSilicon: silicon)
    }()
    /// Whether it can make an HDR display of its own.
    private lazy var hdrCanMake: Bool = testHDR || VirtualDisplay.hdrProblem() == nil
    /// The Desktop's display size in points as its capture was built (`desktopCapture`).
    private var desktopStreamPoints: CGSize?
    /// A restart of the active source is in flight (a settings change, a resize, a rate change,
    /// the encoder fallback, a lost display): the source being restarted. Nil during a switch to
    /// another source.
    private var restartOf: StreamSource?
    /// A device's pick of a different source that came in during that restart (`handlePick`);
    /// taken by select's defer. Never set during a switch to another source: the device's automatic
    /// Desktop request can land then (StreamClient's window list handling) and must not override
    /// the user's pick.
    private var pickArrivedWhileSwitching: StreamSource?
    /// The window whose start is tried again (`startWindowAgain`): a pick of something else meanwhile is kept, and ends it.
    private var startingAgain: StreamSource?
    /// Its reason, for the log's line (SourceChange).
    private var pickArrivedWhy: SourceChange.Why?
    /// The display the Desktop's capture was built on (`desktopCapture`). When the catalog's Desktop
    /// display moves off it (the display a device stepped to plugged in again, a new ID after a sleep),
    /// the Desktop restarts there, so input never lands on a display the devices are not shown.
    private var desktopStreamDisplay: UInt32?
    /// TEST ONLY (SILL_TEST_DISPLAYS, DesktopDisplaysHook): each test stop's pixel scale, for the test
    /// pattern's size. Empty on every other host.
    private var testDisplayScales: [UInt32: CGFloat] = [:]
    /// The client's last stream panel size and text scale. One stream, so with several clients
    /// the last one to report wins. Only ever one a host takes (ViewportBounds); a refused one
    /// leaves it as it was.
    private var viewport: Viewport?
    /// When each connection's last "Viewport from … refused" line was printed: one a second at most.
    private var viewportRefusedLineAt: [ObjectIdentifier: CFAbsoluteTime] = [:]
    /// Each connection's last viewport scale, nil for none: Aa going from a scale to Off puts the windows back.
    private var fitScales: [ObjectIdentifier: Double] = [:]
    /// The windows Sill sized for a device in regular mode, each with its way back (WindowRestore,
    /// issue #57): recorded at the first fit (`fitToViewport`), put back when the window stops
    /// streaming (`restoreFits`), handed to the virtual display's stage when it takes the window.
    /// Sill.app itself, the one host that opens itself again when it is stuck (Reopener; the lock's and the darkening's rule).
    private let isSillApp: Bool
    private var fits = WindowRestore.Ledger<WindowSizer.Placement>() {
        didSet { LeftBehind.windows(fits.entries.values.map { ($0.handle.element, $0.record) }) }
    }
    /// The window streaming in regular mode was in full screen when the catalog last listed it (its
    /// frame covered a display), or when it was picked: off the list, it may be leaving full screen
    /// (`windowsChanged`, WindowRestore.keepsStreaming).
    private var listedFullScreen: CGWindowID?
    /// The window that streams as it is from the Mac's own full screen (FullScreenPick: Noah's option A of 2026-12-21, on
    /// trial); nil for every other source. `fullScreenFollow` says when its picture is made again, and `screenRefused` is a
    /// window whose display would not be captured this way: alone until it is picked again.
    private var asItIs: AsItIs?
    private struct AsItIs {
        let window: CGWindowID
        /// What a device is shown of it, as the look it was made from had it.
        let picture: FullScreenPick.Picture
        /// The rectangle a device's touches land in (global points): the captured part of its display; nil: the window's.
        var lands: CGRect?
    }
    private var fullScreenFollow = FullScreenPick.Follow()
    /// Another app the one that streams as it is brings forward (`followsBroughtApp`), and when each device last tapped or
    /// typed, by ProcessInfo's uptime; its controllers' buttons are `pads`'.
    private var handover = FullScreenPick.Handover()
    private var pressedAt: [ObjectIdentifier: Double] = [:]
    /// A device's button of a window in another Space is being pressed (`press`): the Space comes and goes for that.
    private var pressingElsewhere = false
    private var screenRefused: CGWindowID?
    /// The window came out of full screen and its picture is about to be made again (`restartForFullScreen`).
    private var resting = false
    /// Its Accessibility window, for telling a close from the second it is off every list as it leaves full screen.
    private var streamedHandle: WindowSizer.Placement?
    /// A window a device asked to go in or out of full screen, and when: off every list for a second or two then
    /// (`windowsChanged`), whether Sill had sized it or not.
    private var pressedFullScreen: (window: CGWindowID, at: CFAbsoluteTime)?
    /// The window that streams, when its Space did not come to a screen though a device touched it: nothing of a device
    /// lands meanwhile, for what shows there is another window (`comesBack`).
    private var outOfReach: CGWindowID?
    /// The Mac is on its way back from an app in its full screen (`goBackFromFullScreen`): a second press meanwhile is none.
    private var goingBack = false
    /// What streamed when a window list last said that the Desktop button goes back (`WindowList.desktopReturns`): a press
    /// that comes once the Mac left the app by itself still shows the Desktop.
    private var saidReturns: StreamSource?
    /// The devices' picks, counted: one that waited for its window to come out of the Dock gives way to a later one.
    private var picks = 0
    /// The app of the window `select` last resolved, so the sound still finds it while a regular-mode
    /// window streams on off the catalog's list (`windowsChanged`'s looks, issue #57; `audioKey`).
    private var streamedPID: (window: CGWindowID, pid: pid_t)?
    /// Each connection's kind 17 changes of the last second (applied or refused), and when its
    /// "ignored" line was last printed: `settingsPerSecond` a second, one line a second at most.
    private var settingsArrivals: [ObjectIdentifier: [CFAbsoluteTime]] = [:]
    private var settingsIgnoredLineAt: [ObjectIdentifier: CFAbsoluteTime] = [:]
    static let settingsPerSecond = 4
    /// Trackpad gestures (kind 28, docs/trackpad-gestures-plan.md §7): the view Sill's last gesture
    /// opened, which the opposite gesture closes (GestureChords), and each connection's gestures of
    /// the last second: `gesturesPerSecond` a second, the rest dropped with one line a minute.
    private var gestureChords = GestureChords()
    private var gestureArrivals: [ObjectIdentifier: [CFAbsoluteTime]] = [:]
    static let gesturesPerSecond = 4
    private lazy var gestureDrops = RefusalSummary(queue: .main, categories: ["gestures"]) { counts in
        "Gestures ignored: \(counts["gestures"] ?? 0) in a minute, from devices sending more than \(StreamCoordinator.gesturesPerSecond) a second."
    }
    /// A device's keyframe requests (kind 44, issue #101: its picture was interrupted): when each
    /// connection's last one was taken, at most one a second, the rest dropped with one line a minute.
    /// A device asks once per interruption, again only when the keyframe has not come in 4 s or more,
    /// 2 s apart at least (KeyframeRecovery), and each costs a keyframe to every device.
    private var keyframeRequestAt: [ObjectIdentifier: CFAbsoluteTime] = [:]
    /// When the Mac last typed a device's password at its lock screen, for each paired device by its key (kind 51,
    /// UnlockTyping.spacing), so a reconnect does not start the spacing afresh. A few entries at most; kept.
    private var unlockTypedAt: [Data: CFAbsoluteTime] = [:]
    /// When each refusal of a connection's was last said in the log (UnlockTyping.saysRefusal); gone with the connection.
    private var unlockRefusedAt: [ObjectIdentifier: [UnlockTyping.Result: CFAbsoluteTime]] = [:]
    /// Each connected device's recording lines (#284, RecordingNotice): what the log last said of its
    /// reports, at most a line every 10 s. Forgotten when its connection closes, after its last line.
    private var recordingLines: [ObjectIdentifier: RecordingNotice.Lines] = [:]
    /// What each connection last said of its device's app icon (DeviceIconWatch, issue #495).
    private var deviceIcons: [ObjectIdentifier: DeviceIconWatch] = [:]
    /// TEST ONLY. `SILL_TEST_KEYFRAME_IGNORE=<n>` on a --synthetic host: the first n keyframe requests
    /// it takes are ignored, with a line each, as a Mac from before kind 44 skips every one, so a
    /// device's ask again after its wait runs for real (`keyframeIgnoreHook`). Zero otherwise.
    private var keyframeRequestsToIgnore: Int
    /// TEST ONLY. `SILL_TEST_DISPLAY_ASLEEP=<file>` on a --synthetic host: its display reads asleep
    /// while the file exists, so a test client's press shows DisplayWake.pass at work
    /// (`pressLandsAsleep`). Nil otherwise: a test host's display never reads asleep.
    private let testDisplayAsleepFile: String?
    /// TEST ONLY. `SILL_TEST_DESKTOP_FAIL=<n>` on a --synthetic host: the first n starts of the
    /// Desktop's capture fail, as ScreenCaptureKit's "Start stream failed … The stream is nil" did on
    /// 2026-10-28 (CatalogLook), so the host's one more try (n = 1) and a device's second ask (n = 2:
    /// the try fails too) run for real (`desktopFailHook`). Zero otherwise.
    private var desktopStartsToFail: Int
    static let keyframeRequestSpacing: CFTimeInterval = 1
    private lazy var keyframeRequestDrops = RefusalSummary(queue: .main, categories: ["keyframes"]) { counts in
        "Keyframe requests ignored: \(counts["keyframes"] ?? 0) in a minute, from devices asking more than once a second."
    }
    /// Gestures waiting for a switch in flight to finish, in arrival order, with the connection that
    /// sent each, and the task posting them.
    private var pendingGestures: [(gesture: TrackpadGesture, device: String, id: ObjectIdentifier)] = []
    private var gestureDrain: Task<Void, Never>?
    /// A host that does not advertise (the synthetic test hosts, which tests reach by port) posts no
    /// gesture's chord: it logs the one it would post, "(not posted: a test host)", and counts
    /// `in.gestureDry`, so a test can send gestures without touching this Mac.
    private let gesturesDry: Bool
    /// TEST ONLY: a test host's SILL_TEST_HOTKEYS table (GestureChords.testTable), used instead of
    /// this Mac's Keyboard Shortcuts; nil on every other host.
    private let testHotKeys: [Int: HotKey]?
    /// This macOS had no getters for its Keyboard Shortcuts at a gesture: said once.
    private var saidHotKeysMissing = false
    /// A viewport that came in mid-switch, when `active` still names the old source: applied once
    /// the switch is done, so a rotation during a restart is not lost.
    private var viewportArrivedWhileSwitching = false
    private var viewportSizeChangedWhileSwitching = false
    private var stageHold: StageSelectionHold?
    /// The last client left mid-switch, when `select(.none)` would have been refused (or `active`
    /// still named the old source): applied once the switch settles, if the room is still empty.
    /// Matters most with `--virtual-display`, where a switch can take seconds and would otherwise
    /// leave the window on the virtual display, streaming to nobody.
    private var deselectWhenSettled = false
    /// The Mac's cursor shape, streamed to the clients that draw the pointer themselves.
    let cursorShapes = CursorShapeWatcher()
    /// Whether the cursor stands in a text field on the Mac, and whether a device's tap was in one (kind 64,
    /// TextFocusWatcher; pull request #500), for the devices that want it (`textFocusWanted`).
    private let textFocus = TextFocusWatcher()
    private var textFocusTakers: Set<ObjectIdentifier> = []
    /// Those of them that ask for the kind of place (TextPlacePolicy).
    private var textPlaceTakers: Set<ObjectIdentifier> = []
    /// The Mac's own name everywhere it goes (docs/names-plan.md): its name for Sill (Settings › General's Name,
    /// `setMacName`) else the computer name, cleaned and at most 63 bytes (NameRules.macName): the Bonjour name,
    /// kinds 2, 18 and 20, the pairing link and the goodbyes.
    private(set) package var macName = StreamCoordinator.computerName
    /// The computer name from Sharing settings, cleaned, read at launch ("Mac" for none).
    nonisolated package static var computerName: String {
        let n = NameRules.macName(Host.current().localizedName ?? "")
        return n.isEmpty ? "Mac" : n
    }

    /// Settings › General's Name (empty: the computer name), the CLI's `--name`: the Mac's own name changes
    /// everywhere at once, the Bonjour registration (StreamServer.setServiceName), kinds 20 and 18
    /// (RemoteAccess.setMacName; kind 18 to every device now) and a window list to every device. One line.
    package func setMacName(_ chosen: String) {
        let clean = NameRules.macName(chosen)
        let next = clean.isEmpty ? Self.computerName : clean
        guard next != macName else { return }
        print("This Mac\u{2019}s name for Sill: \u{201C}\(next)\u{201D} (was \u{201C}\(macName)\u{201D}).")
        macName = next
        server.setServiceName(next)   // and the goodbyes' name, on the network queue
        remote?.setMacName(next)
        broadcastList()
    }
    /// In every window list (`WindowList.launchID`): a device moving its session from AWDL to the
    /// network checks that the new connection reaches this same running host, since the Bonjour
    /// name it found it by can belong to another Mac too. Per launch, so nothing is stored.
    private let launchID: String
    /// In every window list (`WindowList.hostVersion`, with `protocol`): Sill.app's version; nil
    /// from the CLI, which has no bundle. For later devices, which can then say which Mac to update.
    private let hostVersion: String?
    /// Remote access (RemoteAccess): Sill.app always, SillHost only with --remote or --pairing
    /// (with --pairing alone, an identity for the TLS home door and no remote door). Nil: no
    /// identity, no TXT tag, no kind 18, no remote door, no `away` in kind 16: exactly the host
    /// as before.
    package let remote: RemoteAccess?
    /// The post-quantum identity's side of each paired session (docs/post-quantum-plan.md, step 3); nil without an identity.
    private var quantum: QuantumDesk?
    /// Each admitted connection's route (home and its origin, or the remote door's), from the server.
    private var routes: [ObjectIdentifier: ClientRoute] = [:]
    /// Connections the Mac no longer serves (StreamServer.closeSessions: a pairing removed, Remote
    /// Access or internet access off, Require pairing on), from the moment the server marks them until
    /// they leave: nothing they send lands but the up of a key or a button they hold down on the Mac
    /// (RevokedInput), whether it comes now, waits in the input held for an activation or waits for a
    /// switch (a gesture). Security scan finding 10.
    private var revoked: Set<ObjectIdentifier> = []
    /// This Mac's screen locked, or another user, the login window or nobody on its console (LockPolicy,
    /// docs/locked-mac-plan.md, Noah's finding of 2026-10-31): SessionLock's gate has the reading, set the
    /// moment a witness changes it on SessionLock's own queue, and every decision here reads it then
    /// (`lockReading`); `lockActedOn` is the reading `lockChanged` last acted on, `restore` the window
    /// that streamed when the lock began, picked again after the unlock.
    private let lockGate = SessionLock.shared.gate
    private var lockActedOn: LockPolicy.Reading?
    /// The off-console view `lockChanged` last acted on (docs/off-console-plan.md).
    private var lockActedView = false
    private var restore = LockPolicy.Restore()
    /// The Desktop streams the placeholder (a black still, no capture: StillCapture), not the display:
    /// what a locked Mac streams.
    private var placeholderStreams = false
    /// The last window list built was a locked one (`listMessage`): an unlock `lockChanged` missed (its
    /// changes coalesced) still sends the devices the unlocked one.
    private var lockedListSent = false
    /// Whether that list was built with a witness saying the lock (`LockGate.lockSeen`): only then does it offer Unlock.
    private var lockSeenSent = true
    /// The Mac's battery as every window list says it (`WindowList.macBattery`): nil until the first reading, and
    /// under SILL_TEST_BATTERY's "unknown". MacBatteryWatch reads it, and a change sends the list again.
    private var macBattery: MacBattery?
    /// Reads it (IOKit's power sources: no permission) and calls back on a change; a test host's hook instead.
    private var batteryWatch: MacBatteryWatch?
    /// The connections whose catalog brought the icons and the installed apps (`sendCatalog` while
    /// unlocked): one that connected while this Mac was locked gets all of them at the unlock.
    private var appsAndIconsSent: Set<ObjectIdentifier> = []
    /// The apps whose larger icons each connection got (SharpIcons).
    private var sharpIconsSent: [ObjectIdentifier: Set<String>] = [:]
    /// The requests the lock refused: one line a minute at most for each kind, the first at once.
    private lazy var lockRefusals: [LockPolicy.Refusal: RefusalSummary] = Dictionary(uniqueKeysWithValues:
        LockPolicy.Refusal.allCases.map { kind in
            (kind, RefusalSummary(queue: .main, categories: [kind.rawValue]) { counts in
                LockPolicy.refusedLine(kind, count: counts[kind.rawValue] ?? 0)
            })
        })
    /// Away from home (docs/remote-bundle-plan.md §5; AwayPolicy): every connected device is away,
    /// so the away quality is the target. Kept while no device is connected; the next to register
    /// decides (`routesChanged`). What the Mac's card, menu and every device are told.
    private var awayWanted = false
    /// The away quality runs: the value the last `select` (or `adopt`) took. The pipeline reads it.
    private(set) var awayRunning = false
    /// A device that joined and flipped `awayWanted` (`routesChanged`): its first viewport, which
    /// carries its rate and which a device sends as soon as it is connected, takes the flip in the
    /// same restart as the rate; without one within a second (a test client), the flip goes alone.
    /// Nothing else applies the flip meanwhile but a `select` that runs anyway, which takes it.
    private var flipWait: ObjectIdentifier?
    private var flipWaitToken = 0
    /// Each connection whose catalog went out (`sendCatalog`): the ones settings states reach.
    private var connections: [ObjectIdentifier: NWConnection] = [:]
    /// Each connection's link while it does not keep up (LinkJudge, docs/remote-bundle-plan.md §6.5):
    /// its kind 16's `link`, and the card's. A state leaves out a report whose bitrate (the running
    /// one when it was judged) is no longer the target's, so the answer to the pick that lowers it
    /// already carries none (the restart's reset follows). The bitrate alone: a change of the capture
    /// scale alone may restart nothing (the software encoder runs at points).
    private var linkReports: [ObjectIdentifier: LinkReport] = [:]
    /// The quality the devices' links are judged at: the running stream's (`select`'s commit), nil
    /// while nothing streams. A restart that keeps it keeps their judgement (LinkJudge.judgedAfresh).
    private var judgedQuality: LinkJudge.Quality?
    /// When each connection last asked for a pairing code (kind 21): once per 30 s.
    private var lastPairingWanted: [ObjectIdentifier: CFAbsoluteTime] = [:]
    /// The streamed app's menus, for the devices that asked for them (kinds 24, 25 and 27,
    /// MenuMirror). Reads and presses nothing for a device that never asked.
    let menus: MenuMirror
    /// The clipboard both ways (kind 32, HostClipboard; docs/clipboard-plan.md), for the devices that
    /// subscribed, while Share clipboard with devices (`HostConfig.shareClipboard`) is on. Looks at
    /// nothing while nobody subscribes.
    let clipboard: HostClipboard
    /// The devices' microphones (kind 48, MicrophoneReceiver on its own queue `sill.mic`; docs/microphone-plan.md):
    /// nil on the CLI, which cannot feed Sill Microphone and never says `microphone`, and in Sill.app until Sill
    /// Microphone (the plan's next part); a TEST ONLY output's on a test host (SILL_TEST_MIC_SINK).
    private let microphone: MicrophoneReceiver?
    /// Sill.app's Sill Microphone feed (the receiver's output), whose setup state the status carries; nil elsewhere.
    private let micFeed: SillMicrophoneFeed?
    /// What the window list says of the microphone: the receiver's word (1, or 0 while the switch is off or Sill
    /// Microphone is not set up), nil without a receiver. LockPolicy.list leaves it out while locked.
    private var micAdvertised: Int?
    /// Each connection's kind 16 microphone as the receiver last said it (absent: none).
    private var micStates: [ObjectIdentifier: MicrophoneState] = [:]
    /// The devices' cameras (kind 46, CameraReceiver on its own queue `sill.camera`; docs/camera-plan.md):
    /// nil on the CLI, which cannot host Sill Camera and never says `camera`; Sill.app's CameraSink in Sill.app
    /// (`cameraOutput`, the plan's step 8); a TEST ONLY output's on a test host (SILL_TEST_CAMERA), which wins.
    private let camera: CameraReceiver?
    /// What the window list says of the camera: the receiver's word (1, or 0 while the switch is off or
    /// Sill Camera is not ready), nil without a receiver. LockPolicy.list leaves it out while locked.
    private var cameraAdvertised: Int?
    /// Each connection's kind 16 camera as the receiver last said it (absent: none).
    private var cameraStates: [ObjectIdentifier: CameraState] = [:]
    /// Files from devices (kinds 34 and 49, FileHub; docs/files-plan.md): every transfer on its own queue,
    /// `sill.files`. The main actor pushes what it knows (`pushFilesContext`) and stops a device's transfer
    /// when it leaves or is cut off, and every transfer when the Mac locks.
    let files: FileHub
    /// This host has an identity (Sill.app, SillHost --pairing or --remote): only then does it take files,
    /// which come only from a paired device; the CLI's plain door says nothing of files.
    private let filesIdentity: Bool
    /// A synthetic host's own folder for files (never ~/Downloads), or SILL_TEST_FILES_DIR's on a test host.
    private let filesTestFolder: URL?
    /// What `files` was last told.
    private var filesContext: FileHub.Context?
    /// The devices whose hello says they take files from the Mac (Hello.files; docs/files-plan.md §5.1).
    private var filesTakers = Set<ObjectIdentifier>()
    /// The devices whose hello says they take the Sill Folder's messages (Hello.sync; docs/files-sync-plan.md §5).
    private var syncTakers = Set<ObjectIdentifier>()
    /// Those whose hello says they take folders inside it too (Hello.sync 2, SyncPolicy.folders).
    private var syncFolderTakers = Set<ObjectIdentifier>()
    /// TEST ONLY (a test host): SILL_TEST_SYNC_DIR, the Sill Folder on in this folder whatever the switch says.
    private let syncTestFolder: URL?
    /// Devices' game controllers (kind 55, PadHub; docs/game-controller-plan.md): every state on its own queue,
    /// `sill.pad`. The main actor pushes the switch, the lock and the sessions (`pushPadContext`).
    let pads: PadHub
    /// Native touch (kind 57, NativeTouchHub): the touchscreen made for the display shown, for a device that asks. Does nothing
    /// unless this Mac offers it (NativeTouchPolicy.offered, `pushNativeTouch`).
    let nativeTouch: NativeTouchHub
    /// What the window list says of it: nil while it is not offered.
    private var nativeTouchSaid: Int?
    /// Counts landings and lifts, so a pointer move that waits for a lift (`pointerFollowsFinger`) knows it is still the last.
    private var nativeLift = 0
    /// The pointer's way after a touch as last said in the log (`pointerFollowsFinger`).
    private var nativeTouchPointerSaid: NativeTouchPolicy.PointerFollow?
    /// The lock's reading at the last push to NativeTouchHub (`pushNativeTouch`).
    private var nativeTouchLock: LockPolicy.Reading = .unlocked
    /// The devices with a finger down as a finger, and where a touch that may be a tap landed.
    private var touching: [ObjectIdentifier: (at: CFAbsoluteTime, x: Double, y: Double, one: Bool)] = [:]
    /// A finger that landed at a window's top (NativeTouchTitleBar), by its device, until it leaves. `stroke`: with the hidden
    /// choice `click`, which delivers it; else it is on the touchscreen as any other.
    private struct TitleBarTouch {
        var window: NativeTouchTitleBar.Window
        var depth: Double
        var place: CGPoint
        var choice: NativeTouchTitleBar.Choice
        /// One of the window's own buttons, which stays a touch: looked up with `Way.click` alone.
        var on: NativeTouchTitleBar.On
        /// The left button of a mouse at the Mac was down as it landed.
        var mouseHeld: Bool
        var stroke: TitleBarStroke?
    }
    private var titleBarTouches: [ObjectIdentifier: TitleBarTouch] = [:]
    /// The last tap at a window's top that went as a touch, until its cure is done (`cureGhost`).
    private var ghostOwed: (touch: TitleBarTouch, device: ObjectIdentifier)?
    /// Devices whose fingers were down as the lock changed: no title bar's until they have all left.
    private var staleFingers: Set<ObjectIdentifier> = []
    /// The devices that ask for the touchscreen now (`TouchFrame.on`), for the log alone: a press of one that comes as the
    /// mouse's is counted (`touch.asPointer`).
    private var nativeTouchAsking: Set<ObjectIdentifier> = []
    private var titleBarSaid: NativeTouchTitleBar.Choice?
    /// TEST ONLY: SILL_TEST_TITLE_BAR (NativeTouchSettings.testTitleBar).
    private let testTitleBar: NativeTouchTitleBar.Choice?
    private let testTitleLights: [NativeTouchTitleBar.Light: CGRect]?
    /// The devices whose hello says they send their controllers and read the Mac's answer (Hello.gamepads).
    private var padTakers = Set<ObjectIdentifier>()
    /// TEST ONLY (a test host): SILL_TEST_SYNC_FLAT=1, the list says `sync` 1 and every round is the top level alone, as
    /// a Mac before folders inside the Sill Folder.
    private let syncTestFlat: Bool
    /// TEST ONLY (a test host): SILL_TEST_FILES_PICK's files, which answer a device's pick with no Open panel (the
    /// list then says `files` 2), and SILL_TEST_FILES_OFFER's, offered on cue as Sill's menu would.
    private let filesTestPick: [URL]?
    private let filesTestPickWait: Double?
    private let filesTestPickView: String?
    private let filesTestOffer: (seconds: Double, urls: [URL])?
    /// This host gives files to a device that asks (`WindowList.files` 2): Sill.app, whose Open panel answers a
    /// device's Get Files (`onFilesPick`), or a test host's TEST ONLY choice (SILL_TEST_FILES_PICK). The panel shows on the
    /// display the devices are shown, in their picture (PickPanel, `showFilesPick`).
    private var filesGives: Bool { filesTestPick != nil || onFilesPick != nil }
    /// Sill.app's Open panel for a device's Get Files from ‹Mac›…: the device, its name and the pick's transfer, on
    /// the main actor. The app answers with `answerFilesPick` (the files chosen, or none). Set, the host says
    /// `files` 2 to every device; nil (the CLI), a device's pick is answered with nothing chosen.
    package var onFilesPick: ((_ device: ObjectIdentifier, _ name: String, _ transfer: UInt32, _ view: PickPanel.View) -> Void)? {
        didSet {
            guard (oldValue == nil) != (onFilesPick == nil) else { return }
            pushFilesContext()
            broadcastList()
        }
    }
    /// The pick's panel must close (its 3 minutes ran out, the device left or cancelled, the Mac locked, the switch
    /// went off): the device and the pick's transfer, on the main actor.
    package var onFilesPickClosed: ((_ device: ObjectIdentifier, _ transfer: UInt32) -> Void)?
    /// The Desktop with the pick's panel in it is built on `display` now (a device stepped, the display changed size): the
    /// panel goes along, on the main actor.
    package var onFilesPickMoved: ((_ device: ObjectIdentifier, _ transfer: UInt32, _ display: UInt32) -> Void)?
    /// The pick whose Open panel is up, or coming up.
    private var filesPickNow: (device: ObjectIdentifier, transfer: UInt32)?
    /// That panel while it is in the devices' picture (PickPanel).
    private struct PickShow {
        let device: ObjectIdentifier
        let transfer: UInt32
        /// Its window, the one window of Sill's own the Desktop's capture takes in; nil on a test host, which has no panel.
        var window: SCWindow?
        /// The display it is on.
        var on: UInt32
        /// What streamed before, when it was not the Desktop: it comes back after the pick.
        var back: StreamSource?
        /// The stop the Desktop was taken to for it, and the one chosen before, which comes back too.
        var stop: (set: String, before: String?)?
    }
    private var pickShow: PickShow?
    /// The Mac's sound (kind 43, AudioPipeline): the sound of what streams, to the devices that play
    /// it, while Send Audio is on. It follows the source from `active`'s didSet, as the pointer and
    /// the menus do, so the picture always starts first, and nothing of it waits on the picture or the
    /// other way round.
    let audio = AudioPipeline()
    /// Whether any device hears it now: its capture stops while none does (`audioHeard`).
    private var audioIdle = AudioIdle()
    private var audioIdleTask: Task<Void, Never>?
    /// Connected devices that play the sound (the server's count, from their hellos).
    private var audioListeners = 0
    /// Unlocked, and the picture that comes back not asked for yet: no sound until then (LockPolicy.pictureFirst).
    private var soundWaitsForPicture = false
    /// TEST ONLY. `SILL_TEST_MENU_PID=<pid>` on a --synthetic host: the test pattern's menus are that
    /// process's (the gates' fixture, Scripts/menufixture.swift), read and pressed through the same
    /// code, never activated (the Desktop's rule). Nil otherwise; `testMenuLine` is what `start`
    /// prints about it, only when the variable is set.
    private let testMenuPID: pid_t?
    private let testMenuLine: String?
    /// The Desktop's frontmost app is looked at again 0.3 s after a device's click or key, at most
    /// once per 0.5 s (a click on another app's window activates it 50–200 ms later).
    private var menuFrontCheckAt: CFAbsoluteTime = 0
    private var menuFrontCheckPending = false
    /// Under the AppKit loop, while a device subscribes: app activations on the Mac.
    private var frontmostObserver: NSObjectProtocol?

    /// `config` is validated, and its virtual display forced off without the AppKit loop, which
    /// the display needs (VirtualDisplay.swift, "Event loop"). `appKitLoop`: see the property.
    /// `homePairing`: the home door speaks TLS with `remote`'s identity and trust list
    /// (docs/home-pairing-plan.md §4.9; Sill.app, SillHost --pairing), or has no listener at all
    /// when that identity could not be loaded; without it the home door is plain, as before (the
    /// CLI's default). `testHooks`: false for Sill.app's own executable, which honours no TEST ONLY
    /// hook that bears on who gets in or what pairing needs (§4.3): with it false, or on a host
    /// that advertises, those hooks are ignored with one line each. `hostVersion`: Sill.app's
    /// version for the window lists, when it has one that parses. `displayGuard`: keep the guard for #380 in
    /// Application Support (DisplayMakeGuard: Sill.app's; the CLI keeps none). `microphoneFeed`: take devices'
    /// microphones into Sill Microphone (SillMicrophoneFeed; Sill.app's, whose bundle ID alone the plug-in takes a
    /// feed from; never the CLI's). A test host's SILL_TEST_MIC_SINK wins over it. `cameraOutput`: Sill.app's feed into
    /// Sill Camera (CameraSink), with which this host takes the devices' cameras while `deviceCamera` is on and says
    /// `camera` 0 while it is off; nil (the CLI) takes none and says nothing of a camera, as before.
    package init(config: HostConfig, synthetic: Bool = false, appKitLoop: Bool, remote: RemoteAccess? = nil,
                 homePairing: Bool = false, testHooks: Bool = true, hostVersion: String? = nil, displayGuard: Bool = false,
                 microphoneFeed: Bool = false, cameraOutput: CameraOutput? = nil) throws {
        var config = config.validated()
        if !appKitLoop { config.virtualDisplay = false }
        self.config = config
        self.synthetic = synthetic
        self.appKitLoop = appKitLoop
        // `displayGuard`: Sill.app itself, not the bare binary, a test host or the CLI.
        appDates = AppDatesHub(defaults: displayGuard && !synthetic ? .standard : nil)
        // A test host's keys only say what they would do (RecordedMacKeys): never this Mac's sound, disks, sleep or shortcuts.
        macKeys = MacKeyHub(doer: synthetic ? RecordedMacKeys() : SystemMacKeys(defaults: displayGuard ? .standard : nil))
        self.hostVersion = hostVersion
        let env = ProcessInfo.processInfo.environment
        let path = PointerTestHooks.pointerPath(synthetic: synthetic, environment: env)
        let software = PointerTestHooks.softwareEncoder(synthetic: synthetic, environment: env)
        let inputLog = InputInjector.testInputLog(synthetic: synthetic, environment: env)
        let noScreen = PointerTestHooks.noScreen(synthetic: synthetic, environment: env)
        WindowCatalog.screenless = noScreen.on
        let keyframeIgnore = Self.keyframeIgnoreHook(synthetic: synthetic, environment: env)
        let desktopFail = Self.desktopFailHook(synthetic: synthetic, environment: env)
        let displaysHook = DesktopDisplaysHook.read(testHost: DoorPolicy.isTestHost(advertises: !synthetic, bundled: !testHooks),
                                                    environment: env)
        // TEST ONLY: a test host's Sill Camera (CameraTestHook), with its switch on.
        let cameraHook = CameraTestHook.read(testHost: DoorPolicy.isTestHost(advertises: !synthetic, bundled: !testHooks),
                                             environment: env)
        if cameraHook.hook != nil { config.deviceCamera = true; self.config = config }
        let penClock = PenClock.mode(environment: env)       // TEST ONLY, every host: the Pencil's stroke clock off
        // TEST ONLY: a test host's Sill Microphone (MicrophoneTestHook), with its switch on.
        let micHook = MicrophoneTestHook.read(testHost: DoorPolicy.isTestHost(advertises: !synthetic, bundled: !testHooks),
                                              environment: env)
        if micHook.hook != nil { config.deviceMicrophone = true; self.config = config }
        pointer = PointerWatch(synthetic: synthetic, path: path.path)
        softwareOnly = software.on
        softwareMost = software.most ?? StreamRate.softwareMost
        let cable = CableLink.testSpeed(synthetic: synthetic, environment: env)
        let userActive = DisplayWake.userActive(environment: env, testHost: synthetic)
        displayActivity = DisplayActivity(remote: userActive.remote)
        keyframeRequestsToIgnore = keyframeIgnore.count
        let displayAsleep = DisplayWake.testDisplayAsleep(environment: env, testHost: synthetic)
        testDisplayAsleepFile = displayAsleep.path
        let testHeadless = HeadlessDesktopPolicy.testHeadless(environment: env,
                                                              testHost: DoorPolicy.isTestHost(advertises: !synthetic, bundled: !testHooks))
        testHeadlessFile = testHeadless.path
        // The guard for #380: Sill.app's, else a test host's own folder (TEST ONLY, never Sill.app's).
        let guardHook = Self.makeGuardHook(environment: env, testHost: DoorPolicy.isTestHost(advertises: !synthetic, bundled: !testHooks))
        self.displayGuard = displayGuard ? DisplayMakeGuard.Store.app() : guardHook.store
        // TEST ONLY: the Virtual Desktop said, never made, on a test host with SILL_TEST_DISPLAYS' stops, and its grace.
        let vdHook = VirtualDesktopLife.testHook(environment: env, testHost: DoorPolicy.isTestHost(advertises: !synthetic, bundled: !testHooks),
                                                 stops: displaysHook.stops != nil, wait: config.virtualDesktopWait.seconds)
        testVirtualDesktop = vdHook.on
        let testHostNow = DoorPolicy.isTestHost(advertises: !synthetic, bundled: !testHooks)
        testUnchosen = testHostNow ? env["SILL_TEST_UNCHOSEN"].map { Set($0.split(separator: ",").map(String.init)) } : nil
        if let testUnchosen { print("TEST ONLY: nobody chose \(testUnchosen.isEmpty ? "nothing" : testUnchosen.sorted().joined(separator: ", ")) here (SILL_TEST_UNCHOSEN).") }
        let hdrHook = HDRPolicy.testHook(environment: env, testHost: DoorPolicy.isTestHost(advertises: !synthetic, bundled: !testHooks))
        testHDR = hdrHook.on
        testHDRSteps = hdrHook.steps
        testHDRRooms = hdrHook.rooms
        if let line = hdrHook.line { print(line) }
        testVirtualDesktopGrace = vdHook.grace
        desktopLife = VirtualDesktopLife(grace: vdHook.grace ?? config.virtualDesktopWait.seconds, stays: !config.virtualDesktopOnlyWhileShown)
        let vdSteps = VirtualDesktopSize.testSteps(environment: env, on: vdHook.on || testHeadless.path != nil)
        testVirtualDesktopKnobs = vdSteps.knobs
        testMainDisplay = vdSteps.knobs.main ? MainDisplay.TestMac(kept: vdSteps.knobs.mainKept, atFollow: vdSteps.knobs.mainFollow) : nil
        let appsHook = VirtualDesktopApps.TestApps.read(environment: env, testHost: DoorPolicy.isTestHost(advertises: !synthetic, bundled: !testHooks),
                                                        on: vdHook.on)
        testApps = appsHook.apps
        // TEST ONLY: what a test host's encoder is said to carry (part B), never its hardware's.
        let encoderHook = VirtualDesktopBudget.testEncoder(environment: env, testHost: DoorPolicy.isTestHost(advertises: !synthetic, bundled: !testHooks))
        testEncoder = encoderHook.encoder
        // The firewall's TEST ONLY answers, for a test host alone (StreamServer's own rule).
        let firewallTest = FirewallCheck.TestHook.read(testHost: DoorPolicy.isTestHost(advertises: !synthetic, bundled: !testHooks),
                                                       environment: env)
        firewallHook = firewallTest.hook
        firewallPaths = FirewallRule.paths(executable: FirewallCheck.executablePath())
        desktopStartsToFail = desktopFail.count
        // Files (FileHub): a synthetic host keeps them in a folder of its own; the TEST ONLY hooks on a test host.
        let fileHooks = FileHub.testHooks(testHost: DoorPolicy.isTestHost(advertises: !synthetic, bundled: !testHooks),
                                          synthetic: synthetic, environment: env)
        filesTestFolder = fileHooks.folder
        filesTestPick = fileHooks.pick
        filesTestPickWait = fileHooks.pickWait
        filesTestPickView = fileHooks.pickView
        filesTestOffer = fileHooks.offer
        syncTestFolder = fileHooks.sync
        syncTestFlat = fileHooks.syncFlat
        filesIdentity = remote?.identity != nil
        // Game controllers (PadHub): a synthetic host never makes a device (SILL_TEST_PADS=log prints each report);
        // any other makes one only with the entitlement in its own signature (VirtualPads).
        let padHook = PadHub.testHook(synthetic: synthetic, environment: env)
        let touchHook = NativeTouchHub.testHook(synthetic: synthetic, environment: env)
        nativeTouch = NativeTouchHub(synthetic: synthetic, testHook: touchHook.value)
        let titleBarHook = NativeTouchSettings.testTitleBar(synthetic: synthetic, environment: env)
        testTitleBar = titleBarHook.choice
        testTitleLights = titleBarHook.lights
        let focusHook = TextFocusTestApp.read(synthetic: synthetic, picture: Self.testPatternRect, environment: env)
        testHookLines = [path.line, software.line, inputLog.line, userActive.line, keyframeIgnore.line, desktopFail.line,
                         noScreen.line, firewallTest.line, displayAsleep.line, displaysHook.line, testHeadless.line,
                         guardHook.line, cameraHook.line, penClock.line, micHook.line, cable.line].compactMap { $0 } + vdHook.lines + [vdSteps.line, encoderHook.line, appsHook.line].compactMap { $0 } + fileHooks.lines
            + [padHook.line, touchHook.line, titleBarHook.line, focusHook.line].compactMap { $0 }
        status = HostStatus()
        isSillApp = PrivacyPolicy.locksForReal(synthetic: synthetic, bundled: !testHooks)
        let keptTest = isSillApp ? UserDefaults.standard.data(forKey: ConnectionTestNote.key).flatMap { Wire.decode(ConnectionTestNote.self, from: $0) } : nil     // as it was cleaned
        privacy = PrivacyLock(on: config.lockAfterSession, sleeps: config.lockSleepsDisplay, onlyAway: config.lockOnlyAfterAway,
                              spares: Self.sparesUnlockHere(config), wait: config.lockWait.seconds,
                              real: PrivacyPolicy.locksForReal(synthetic: synthetic, bundled: !testHooks),
                              testHost: DoorPolicy.isTestHost(advertises: !synthetic, bundled: !testHooks),
                              status: status, gate: SessionLock.shared.gate)
        darken = PrivacyScreen(config: config, real: DarkenPolicy.darkensForReal(synthetic: synthetic, bundled: !testHooks),
                               testHost: DoorPolicy.isTestHost(advertises: !synthetic, bundled: !testHooks),
                               status: status, gate: SessionLock.shared.gate)
        var home = StreamServer.HomeDoorMode.plain
        if homePairing, let remote {
            if let identity = remote.identity {
                home = .tls(StreamServer.HomeTLS(identity: identity, trust: remote.trust))
            } else {
                home = .closed("Sill couldn’t use its key \(remote.keyPlace) (\(remote.identityProblem ?? "no identity"))")
            }
        }
        // The test pattern is for test clients, not devices.
        server = try StreamServer(advertise: !synthetic, home: home, testHooks: testHooks)
        server.macName = macName                           // the update goodbye names this Mac (DeviceGate)
        server.testCableMbps = cable.mbps                  // TEST ONLY: SILL_TEST_CABLE_MBPS
        // TEST ONLY: SILL_TEST_LINK, a slow, late and lossy link for every device of a host on loopback alone.
        let weak = TestLinkShape.read(testHost: server.isTestHost, loopback: server.loopbackOnly, environment: env)
        server.weakLink = weak.shape
        if let line = weak.line { print(line) }
        TestHooks.reportIgnored(testHost: server.isTestHost)
        // A host that does not advertise, `--synthetic` in the CLI and in the app alike (as
        // `injector.dryRun` below), not `server.isTestHost`, which also leaves out Sill.app's own
        // executable: that narrowing is for the door and pairing hooks (TestHooks), and a gesture's
        // chord must never be posted from the test pattern.
        gesturesDry = synthetic                            // a test host never posts a gesture (§7.4)
        displayWake = DisplayWake(testHost: synthetic)     // nor declares user activity (issue #134)
        testHotKeys = synthetic ? Self.testHotKeyTable() : nil
        menus = MenuMirror(server: server)
        let launch = UUID().uuidString
        launchID = launch
        // A synthetic host shares a pasteboard of its own, never this Mac's clipboard.
        clipboard = HostClipboard(server: server, enabled: config.shareClipboard, images: config.shareClipboardImages,
                                  launchID: launch, synthetic: synthetic)
        if let hook = cameraHook.hook {
            let output: CameraOutput
            if case .app(let folder) = hook.output { output = CameraTestApp(hook: hook, folder: folder) } else { output = CameraTestOutput(hook: hook) }
            camera = CameraReceiver(output: output, server: server, gate: lockGate, software: true, testLog: hook.log)
        } else if let cameraOutput {
            // Sill.app's Sill Camera (the bare binary's is a dry run that never finds it): VideoToolbox's decoder,
            // hardware preferred, and its software decoder on a test host, as the hook's.
            camera = CameraReceiver(output: cameraOutput, server: server, gate: lockGate, software: synthetic, testLog: false)
        } else {
            camera = nil
        }
        let fileServer = server
        files = FileHub(gate: SessionLock.shared.gate, folder: fileHooks.folder ?? Self.filesFolder(config),
                        testLog: fileHooks.log, testFree: fileHooks.free,
                        send: { t, c in fileServer.sendFileMessage(t, to: c) },
                        sendPart: { data, c in fileServer.sendFilePart(data, to: c) },
                        lastInput: { c in fileServer.lastInput(from: ObjectIdentifier(c)) })
        pads = PadHub(mode: VirtualPads.mode(synthetic: synthetic, testPads: padHook.value),
                      testSwitch: padHook.value.map { $0 != "off" },
                      sendStatus: { status, c in
                          fileServer.send(StreamMessage(kind: .gamepad, timestamp: Date().timeIntervalSince1970, isKeyframe: false,
                                                        payload: status.encoded()), to: c)
                      })
        if let hook = micHook.hook {
            let micQueue = DispatchQueue(label: "sill.mic", qos: .userInteractive)
            microphone = MicrophoneReceiver(queue: micQueue, output: MicrophoneTestOutput(hook: hook, queue: micQueue),
                                            gate: lockGate, testLog: hook.log)
            micFeed = nil
        } else if microphoneFeed {
            // Sill.app: Sill Microphone's feed, whether or not it is installed yet (the receiver says notReady to
            // devices until it is; Settings offers the install).
            let micQueue = DispatchQueue(label: "sill.mic", qos: .userInteractive)
            let feed = SillMicrophoneFeed(queue: micQueue, app: Bundle.main.bundleURL)
            microphone = MicrophoneReceiver(queue: micQueue, output: feed, gate: lockGate, testLog: false)
            micFeed = feed
        } else {
            microphone = nil
            micFeed = nil
        }
        let hook = Self.testMenuHook(synthetic: synthetic)
        testMenuPID = hook.pid
        testMenuLine = hook.line
        self.remote = remote
        // Direct Wireless is the listener's: built with it at start, replaced when it changes (adopt).
        server.setPeerToPeer(config.directWireless)
        displays = SillDisplays(catalog: catalog)
        stage = VirtualStage(sizer: sizer, catalog: catalog, displays: displays)
        // Sill's own motion is Sill's: the server counts each device's input, the injector notes
        // each post just before it (and a synthetic host posts nothing: the test pattern is not the
        // screen, docs/pointer-visibility-plan.md Q10), the stage its warp home.
        server.pointerWatch = pointer
        injector.watch = pointer
        injector.dryRun = synthetic
        injector.testLog = synthetic && inputLog.on
        // The input sources a device's keyboard switches (issue #482): this Mac's, or a test host's own.
        if let line = injector.inputSources.start(synthetic: synthetic, environment: env) { print(line) }
        if let line = injector.startTestLayout(synthetic: synthetic, environment: env) { print(line) }
        injector.penClockArrival = penClock.arrival
        // A held key repeats (KeyRepeat) only while its device is heard from: a network can hold the
        // key's up back for seconds before the device is given up.
        injector.heardFrom = { [server] id in server.lastHeard(from: id) }
        stage.onWarp = { [pointer, darken] in
            pointer.sillMoved()
            // Darken this Mac's screen (rule 15, renewed): on the turn after the warp, the pointer's hide made again.
            Task { @MainActor in darken.warped() }
        }
        // A locked Mac (LockPolicy, docs/locked-mac-plan.md): SessionLock's gate is what the server drops
        // by on its own queue, and what each part that reads or posts on this Mac's behalf asks first,
        // whatever the main actor is doing. Its witnesses start now, before any door opens: until their
        // first reading the gate reads off console.
        let gate = lockGate
        server.lockGate = gate
        // Show this account while another user is on the screen (docs/off-console-plan.md): the gate has the
        // switch before its first reading, so that reading's line and the first frames already follow it.
        gate.setOffConsoleView(config.offConsoleView)
        // An icon or the apps that raced the lock (the gate withheld them on the network queue after this
        // side had sent them): the device they were for gets every icon and the apps at the unlock.
        server.onCatalogWithheld = { [weak self] id in
            Task { @MainActor in
                guard let self else { return }
                if let id { self.appsAndIconsSent.remove(id) } else { self.appsAndIconsSent.removeAll() }
            }
        }
        // Darken this Mac's screen, rule 6 (the Virtual Desktop first): its wait's end asks whether Sill's own display goes.
        darken.sillDisplayGoes = { [weak self] within in self?.sillDisplayGoes(within: within) ?? false }
        // Lock this Mac when the last device leaves, rule 10: what a device needs to get in again on a Mac with no screen.
        privacy.wayBack = { [weak self] in self?.wayBackIn() ?? PrivacyPolicy.WayBack() }
        privacy.testRoles = { [weak self] in self?.testHeadlessRoles }
        catalog.isLocked = { !gate.allowed.windows }    // the off-console view lists windows and takes thumbnails
        // TEST ONLY: a test host's stops in place of this Mac's displays (SILL_TEST_DISPLAYS).
        if let stops = displaysHook.stops {
            catalog.testDisplays = stops.map(\.display)
            testDisplayScales = Dictionary(stops.map { ($0.display.id, $0.scale) }, uniquingKeysWith: { a, _ in a })
        }
        clipboard.isLocked = { gate.locked }
        menus.isLocked = { gate.locked }
        injector.lockReading = { gate.reading }
        stage.mayWarp = { gate.reading != .offConsole }       // the cursor is the console's then, never moved from here
        stage.mayMakeDisplay = { !gate.locked }
        stage.onHDRRefused = { [weak self] in self?.hdrDisplayRefused = true }
        displays.makeGuard = self.displayGuard
        catalog.remembersBuiltIn = displayGuard        // Sill.app's preference alone (#200's defect 10)
        SessionLock.shared.onChange = { [weak self] in Task { @MainActor in await self?.lockChanged() } }
        // Darken this Mac's screen (rule 8 at the raw unlock, run 9 of PR #400): the witnesses saying unlocked before the
        // gate's settle, for the darkening alone (the devices' view keeps the settle).
        SessionLock.shared.onUnlocking = { [weak self] in Task { @MainActor in self?.darken.unlockingChanged() } }
        // And each settled unlock, at the Mac or from a device, told to the lock (Not if you unlocked it here meanwhile).
        darken.onUnlockedHere = { [weak self] here in self?.privacy.unlocked(here: here) }
        // The Unlock a device offers, once a witness says the lock is one (LockPolicy.lockSeen), or no longer.
        SessionLock.shared.onLockSeen = { [weak self] in Task { @MainActor in self?.lockSeenChanged() } }
        SessionLock.shared.start(testHost: server.isTestHost)
        // The Mac's battery for the iPhone Duo's Mac Battery style: in every list, and the list sent again on a change.
        batteryWatch = MacBatteryWatch(testHost: server.isTestHost, environment: ProcessInfo.processInfo.environment) { [weak self] word in
            Task { @MainActor in self?.batteryChanged(word) }
        }
        // The identity's TXT record (its tag, and `p` on a TLS home door) must be in the first
        // registration: set before `server.start()`.
        remote?.attach(server: server, status: status, macName: macName, requirePairing: config.requirePairing,
                       cablePairsByItself: config.cablePairsByItself)
        // A device's name heard, a rename here, Use “‹own›”: every paired session's card follows (DeviceNames).
        remote?.onNamesChanged = { [weak self] in self?.renameCards() }
        stage.onLost = { [weak self] in Task { @MainActor in await self?.stageLost() } }
        // macOS removed Sill's Desktop display on its own (a sleep, display arbitration), in either role: counted gone, and a
        // Desktop that showed it starts again on what is left (SillDisplays already forgot it).
        displays.onLost[.desktop] = { [weak self] in self?.desktopDisplayLost() }
        let guardHeld = self.displayGuard?.holds ?? false
        status.update { $0.synthetic = synthetic; $0.virtualDisplayOn = config.virtualDisplay; $0.displayMakeHeld = guardHeld; $0.connectionTest = keptTest }
        // Every change of the snapshot re-publishes the devices' settings state (deduplicated, so
        // the once-a-second stats send nothing). One before `server.start()` reaches nobody, and
        // every device gets a fresh state in `sendCatalog`, so early calls are harmless.
        status.onChange = { [weak self] in self?.publishSettings() }
        injector.repeatLanding = { [weak self] in self?.keyRepeatLanding() ?? .nowhere }
        menus.prepare = { [weak self] in await self?.focusForMenus() ?? true }
        menus.currentTarget = { [weak self] in self?.menuTarget() }
        menus.onSubscribersChanged = { [weak self] any in self?.watchFrontmostApp(any) }
        catalog.onPolled = { [weak self] in self?.catalogPolled() }
        // The sound's messages go straight from its queue to the network queue; its status to the Mac's.
        let server = self.server
        audio.onFormat = { data, epoch in server.broadcastAudio(format: data, epoch: epoch) }
        audio.onPackets = { data, epoch in server.broadcastAudio(packets: data, epoch: epoch) }
        audio.onStatus = { [weak self] _ in self?.showAudio() }
        // A sound that failed or ended by itself, due to be tried again (issue #365): what it should be of
        // now, from the source, the display and the lock as they are (`audioKey`), never the key it had. Not
        // during a switch, whose end asks anyway (`active`'s didSet, set on every path of `select`), and
        // whose stage may have just taken the display that sound was built on away.
        audio.onRetry = { [weak self] in
            guard let self, !self.switching else { return }
            self.audioFollow()
        }
        server.onAudioQuietChanged = { [audio] allowed in audio.setQuietAllowed(allowed) }
        server.onAudioHeardChanged = { [weak self, audio] heard in
            audio.setHeard(heard)                       // the encoding, at once
            Task { @MainActor in self?.audioHeard(heard) }   // the capture, after a grace
        }
        server.onAudioListenersChanged = { [weak self] count in
            Task { @MainActor in
                guard let self else { return }
                self.audioListeners = count
                self.audio.connected(devices: count)     // before `audioFollow`, which asks
                self.audioFollow()
                self.showAudio()
            }
        }

        if let remote, remote.identity != nil {
            let desk = QuantumDesk(remote: remote, server: server)
            desk.onStanding = { [weak self] id, standing in
                self?.status.update {
                    guard let i = $0.devices.firstIndex(where: { $0.id == id }) else { return }
                    $0.devices[i].quantumStanding = standing
                }
            }
            quantum = desk
        }

        server.onClientConnected = { [weak self] connection, route, link in
            // What its own two hellos said (TLSGroupObserver; KeyExchange, docs/post-quantum-plan.md, step 2), for
            // Settings › Devices: read once, here, for a session's key exchange never changes.
            let exchange = route.encrypted ? TLSGroupObserver.keyExchange(of: connection, dialed: false) : nil
            Task { @MainActor in
                guard let self else { return }
                MainWork.began("a device's arrival")
                let id = ObjectIdentifier(connection)
                LostInputs.forget(id)       // its number may have been an earlier connection's
                self.routes[id] = route
                if link == .direct { self.onDirectSession?() }
                // Lock this Mac when the last device leaves, Only after a device away from home: this visit had one
                // (after the count that took it, which the server reported first).
                self.privacy.joined(away: route.isAway)
                // A paired device shows its paired name until its own stats arrive, and a remote one
                // its route; a home device its link (Wired, Wi-Fi, Direct) as soon as it is known.
                var device = HostStatusSnapshot.Device(id: id, endpoint: "\(connection.endpoint)", name: route.pairedName,
                                                       route: link, remoteRoute: route.label)
                device.pairedID = route.fingerprint.map(Base64URL.encode)
                device.keyExchange = exchange
                device.since = Date()
                self.status.update { $0.devices.append(device) }
                // Admitted while the Mac was deciding a change that cuts it off (Remove, Require pairing,
                // Remote Access or internet access: the decision saved it, a keychain write or its prompt,
                // while this registration waited behind it, out of `cutOff`'s sight): cut off now, before
                // any message of it, which all come after this (security scan finding 10, the review of
                // PR #254). The server says goodbye to it as to the others. Nothing of it wakes the display
                // or counts as the paired device's last connection.
                if let remote = self.remote, !remote.stillServes(route) { self.markRevoked(id) }
                let cut = self.revoked.contains(id)
                // A paired key's session, at either door: the pane's "last connected", and over the
                // cable the iPhone or iPad the key runs on (learned once).
                if !cut, let fp = route.fingerprint, route.pairedName != nil {
                    let words = route.label ?? Self.homeRouteWords(route, link: link)
                    self.remote?.sessionStarted(fingerprint: fp, route: words, cableDevice: route.cableDevice)
                }
                // A device got in from the network while the firewall's verdict said none could:
                // that verdict is stale (FirewallRule.asksAgain). One through a relay on this Mac came
                // from this Mac itself, as one over loopback does, which says nothing of the firewall.
                if FirewallRule.asksAgain(after: self.status.snapshot.firewall, fromLoopback: route.origin == .loopback || route.origin == .relay) {
                    self.checkFirewall()
                }
                // The post-quantum identity of a paired device's session: this Mac's proof goes with its hello, the device's is
                // awaited (QuantumDesk).
                if !cut, let fp = route.fingerprint, let name = route.pairedName { self.quantum?.joined(connection, key: fp, name: name, away: route.isRemote) }
                // Home or away before its catalog: its settings state says which quality it sets.
                self.routesChanged(joined: id, endpoint: "\(connection.endpoint)")
                // Darken this Mac's screen (rule 5): a session that darkens has the black up now, in this turn, before
                // the wake below lights a sleeping panel, so the panel lights up black.
                self.darkenSessions()
                // A sleeping display gives black frames: the session's start wakes it, as a key would
                // (not at a locked Mac, which streams none of it: DisplayWake's gate in `deviceActive`).
                if !cut { self.deviceActive(.connect, connection) }
                // The microphone knows the session before its catalog says `microphone`, so before any kind 48 of it.
                self.microphone?.joined(connection, key: route.fingerprint, paired: !cut && self.sessionPaired(id),
                                        name: route.pairedName ?? "\(connection.endpoint)", away: route.isAway)
                // The camera knows the session before its catalog says `camera`, so before any kind 46 of it.
                self.camera?.joined(connection, key: route.fingerprint, paired: !cut && self.sessionPaired(id),
                                    name: route.pairedName ?? "\(connection.endpoint)", away: route.isAway)
                // Catalog first: the client's UI needs it even if the keyframe is slow to come. A locked
                // Mac's has no windows, icons or apps from the first (the gate's reading now, LockPolicy).
                self.catalog.thumbnailsWanted = true
                self.sendCatalog(to: connection)
                self.encoder?.requestKeyframe()
                // The Virtual Desktop: held by a device that showed it and is back, or shown to this one now.
                if self.displays.exists(.desktop) { self.lookAtVirtualDesktop() }
            }
        }
        // A device the Mac no longer serves: from now on nothing of it lands but what lets go of what it
        // holds (RevokedInput), in the same order as its messages, which the server hands on after this.
        server.onClientRevoked = { [weak self] connection in
            Task { @MainActor in self?.clientRevoked(connection) }
        }
        // The same devices, marked as the Mac decides (RemoteAccess, on the main actor): before any of
        // their messages already waiting here, which the server's mark above would only follow.
        remote?.onCutOff = { [weak self] matching in self?.cutOff(matching) }
        // Each device's link (LinkJudge): the report its kind 16 carries, the card's row, one line.
        server.onClientLinkChanged = { [weak self] connection, verdict in
            let id = ObjectIdentifier(connection)
            Task { @MainActor in self?.linkChanged(id, verdict) }
        }
        server.onKeyframeNeeded = { [weak self] in
            // Network queue → encoder lock: the next repaint carries the keyframe, or the last frame is
            // re-encoded once the window has been still for 50 ms (HEVCEncoder.requestKeyframe).
            self?.encoderBox.current?.requestKeyframe()
        }
        server.onClientDisconnected = { [weak self] connection, departure in
            Task { @MainActor in
                guard let self else { return }
                // Lock this Mac when the last device leaves: how it ended, before the count it changes (the server calls
                // this before onClientCountChanged, and each Task runs on the main actor in the order it was made): a
                // dropped connection waits 30 s whatever Wait before locking says (2026-12-08).
                self.privacy.departed(dropped: DarkenPolicy.dropped(departure), paired: self.sessionPaired(ObjectIdentifier(connection)))
                let rested = self.unwatched.remove(ObjectIdentifier(connection)) != nil      // it stopped counting then
                self.clientFPS[ObjectIdentifier(connection)] = nil
                self.fitScales[ObjectIdentifier(connection)] = nil
                self.settingsArrivals[ObjectIdentifier(connection)] = nil
                self.settingsIgnoredLineAt[ObjectIdentifier(connection)] = nil
                let id = ObjectIdentifier(connection)
                self.gestureArrivals[id] = nil
                self.quantum?.left(id)
                self.macKeys.left(id)
                self.unlockRefusedAt[id] = nil
                self.keyframeRequestAt[id] = nil
                self.viewportRefusedLineAt[id] = nil
                self.deviceIcons[id] = nil
                if let v = self.viewports[id], !rested {         // it counts a moment longer against lowering the display
                    self.screensLeft.left(Self.screenHz(v), asks: v.fps ?? 60, at: CFAbsoluteTimeGetCurrent(), hold: self.desktopLife.graceSeconds)
                }
                self.viewports[id] = nil
                if self.newestViewport == id { self.newestViewport = nil }
                if self.desktopAsker == id { self.desktopAsker = nil }
                // The Virtual Desktop's matched device left: its size stays, until the device the make's rule names next
                // asks for the Desktop on it (adoptVirtualDesktopDevice), or it is made again (plan §5).
                if self.virtualDesktopNow?.device == id { self.virtualDesktopNow?.device = nil }
                if self.showVirtualDesktopTo == id { self.showVirtualDesktopTo = nil }
                // A chosen size: the picture the devices left allow, and a measure of the encoder that waited for none.
                self.lookAtVirtualDesktopBudget()
                self.routes[id] = nil
                self.lastPairingWanted[id] = nil
                self.connections[id] = nil
                self.titleBarLetsGo(id)
                self.touching[id] = nil
                self.staleFingers.remove(id)
                self.nativeTouchAsking.remove(id)
                self.nativeTouch.gone(id)
                self.sharpIconsSent[id] = nil
                LostInputs.forget(id)
                self.appsAndIconsSent.remove(id)
                self.lastPublished[id] = nil
                self.linkReports[id] = nil
                if self.flipWait == id { self.flipWait = nil }
                self.menus.clientLeft(connection)
                self.clipboard.clientLeft(connection)
                self.textFocusWanted(by: connection, false, places: false)
                self.camera?.left(connection)
                self.cameraStates[id] = nil
                self.files.stop(connection: id, .lost, tellPeer: false)     // its partial files deleted
                self.filesTakers.remove(id)
                self.desktopPickers.remove(id)
                self.virtualStarters[id] = nil
                self.hdrDevices[id] = nil
                self.lookAtHDR()
                self.syncTakers.remove(id)
                self.padTakers.remove(id)
                self.syncFolderTakers.remove(id)
                self.pushFilesContext()
                self.microphone?.left(connection)
                self.micStates[id] = nil
                self.displayWake.forget(id)
                self.pressedAt[id] = nil
                // Its keys go up, and its buttons when the Mac no longer served it (`revoked`, read before
                // it is forgotten below). Its input still held for an activation is judged as a departed
                // device's from here on (`gone`: `leftWhileHeld`), and an identifier a later connection
                // takes is never revoked.
                self.releaseKeys(of: id)
                self.revoked.remove(id)
                // Its last recording line (RecordingNotice): that it left while recording, or a stop the
                // log held back. Before it leaves the snapshot, which names it.
                if var lines = self.recordingLines.removeValue(forKey: id), let line = lines.closed() {
                    print(RecordingNotice.text(line, device: self.deviceName(connection)))
                }
                self.status.update { $0.devices.removeAll { $0.id == id } }
                // The last device at home left devices away behind: the away quality, at once.
                let flipped = self.routesChanged(joined: nil, endpoint: nil)
                // Darken this Mac's screen: the last session that darkens leaving starts its wait (a dropped connection's
                // the old cover, run 9).
                self.darkenSessions(departure: departure)
                // A 120 Hz device left a 60 Hz one behind: come down to its rate. The restart takes
                // the flip too (select's commit), so a device that leaves costs one.
                if self.active != .none, self.catalog.clientCount > 1, self.streamRate(for: self.active) != self.fps {
                    await self.select(self.active)
                } else if flipped {
                    await self.applyPending()
                }
                self.paceDevices()
            }
        }
        // A device nobody looks at asks for no rate, as one that left: the display and the stream come down once it has been so for the display's own
        // wait (`lookAtVirtualDesktop`), and up again as it is back.
        server.onPictureTaken = { [weak self] connection, takes in
            Task { @MainActor in
                guard let self else { return }
                let id = ObjectIdentifier(connection)
                guard let v = self.viewports[id], takes == self.unwatched.contains(id) else { return }
                if takes {
                    self.unwatched.remove(id)
                } else {
                    self.screensLeft.left(Self.screenHz(v), asks: v.fps ?? 60, at: CFAbsoluteTimeGetCurrent(), hold: self.desktopLife.graceSeconds)
                    self.unwatched.insert(id)
                }
                self.lookAtVirtualDesktop()
                if self.active != .none, !self.switching, self.streamRate(for: self.active) != self.fps { await self.select(self.active) }
                self.paceDevices()
            }
        }
        server.onClientCountChanged = { [weak self] count in
            Task { @MainActor in
                guard let self else { return }
                let wasEmpty = self.catalog.clientCount == 0
                // Lock this Mac when the last device leaves: every registered session counts, and only those (a
                // pairing connection, one the device gate refuses and one an update's hold sends away never are).
                self.privacy.sessions(count)
                // SessionLock looks once a second while someone watches, and at once as the first comes.
                SessionLock.shared.devices(count)
                self.catalog.clientCount = count          // the catalog idles itself at 0
                // Nobody is watching: stop capturing and encoding. The next client picks afresh.
                // The fallback display stays between devices while no real screen works, and goes once one has
                // worked two seconds (HeadlessDesktopPolicy.Watch), devices or not; when the last leaves, after
                // `select(.none)` has stopped the capture.
                if count == 0 { self.viewport = nil; self.clientFPS = [:]; self.unwatched = []; self.fitScales = [:] }   // the next device starts from scratch
                if count == 0 { self.viewports = [:]; self.newestViewport = nil; self.desktopAsker = nil; self.headlessRefusedHz = nil }
                if count == 0 { self.gestureChords.forget() }                 // and did not open a view it could close
                // On the software encoder, the hardware is checked only while someone watches.
                if count == 0 { self.stopRecheck() } else { self.devicesPresent(firstArrived: wasEmpty) }
                // With nobody left, no window comes back at the unlock (LockPolicy.Restore).
                if count == 0 { self.restore.devicesLeft() }
                if count > 0 {
                    self.deselectWhenSettled = false
                } else if self.switching {
                    self.deselectWhenSettled = true     // `select` would refuse it now; its tail applies it
                } else {
                    if self.active != .none { await self.select(.none, why: .lastDeviceLeft) }
                    if self.catalog.clientCount == 0 { self.releaseHeadlessDisplayIfDone() }
                }
                // The Virtual Desktop: held no more once the last device that showed it left (its grace starts), or shown to a
                // device that came.
                self.lookAtVirtualDesktop()
                // Its chosen size: a measure of this Mac's encoder that waited for no device to be connected (part B).
                if count == 0 { self.lookAtVirtualDesktopEncoder() }
            }
        }
        textFocus.use(focusHook.app)
        textFocus.frontmostPID = { [weak self] in
            guard let self else { return nil }
            return Self.activePID(trustAppKit: self.appKitLoop)
        }
        textFocus.mayRead = { [weak self] in self?.lockAllowed.pointer == true }
        textFocus.onSend = { [weak self] send, why in
            switch send {
            case .state(let focus): self?.server.sendTextFocus(focus, why: why?.words)
            case .tap(let focus, let device):
                if let connection = self?.connections[device] { self?.server.sendTextFocus(focus.tapped, to: connection, why: why?.words) }
            }
        }
        server.onTextFocusWanted = { [weak self] connection, on, places in
            Task { @MainActor in self?.textFocusWanted(by: connection, on, places: places) }
        }
        cursorShapes.onChange = { [weak self] blob, standard in
            // Whether it is a standard cursor goes first (kind 50), so a device applies both together.
            let now = Date().timeIntervalSince1970
            self?.server.broadcast(StreamMessage(kind: .cursorKind, timestamp: now, isKeyframe: false,
                                                 payload: Wire.encode(CursorKind(standard: standard))))
            self?.server.broadcast(StreamMessage(kind: .cursorShape, timestamp: now, isKeyframe: false, payload: blob))
        }
        catalog.onInstalledAppsReady = { [weak self] apps in
            guard let self else { return }
            self.server.broadcast(StreamMessage(kind: .appList, timestamp: Date().timeIntervalSince1970,
                                                isKeyframe: false, payload: Wire.encode(apps)))
        }
        // The devices' microphones (MicrophoneReceiver): kind 48 straight from the network queue to `sill.mic`, the
        // receiver's word on kind 16 and the list back here when it changes, never per packet.
        if let microphone {
            server.onMicrophoneMessage = { [microphone] message, connection, arrived in
                microphone.received(message, from: connection, arrived: arrived)
            }
            microphone.onStates = { [weak self] states in Task { @MainActor in self?.micStatesChanged(states) } }
            microphone.onAdvertised = { [weak self] value in Task { @MainActor in self?.micAdvertisedChanged(value) } }
            microphone.onInUse = { [weak self] id in Task { @MainActor in self?.micInUseChanged(id) } }
            if let micFeed {
                // Set on its queue before the receiver starts it watching.
                let initial = micFeed.state
                status.update { $0.microphoneSetup = initial }
                microphone.queue.async {
                    micFeed.onState = { [weak self] s in Task { @MainActor in self?.status.update { $0.microphoneSetup = s } } }
                    micFeed.onTrouble = { [weak self] t in Task { @MainActor in self?.status.update { $0.microphoneTrouble = t } } }
                }
            }
            microphone.start(switchOn: config.deviceMicrophone)
        }
        // The devices' cameras (CameraReceiver): kind 46 straight from the network queue to `sill.camera`, the
        // receiver's word on kind 16 and the list back here when it changes, never per frame.
        if let camera {
            server.onCameraMessage = { [camera] message, connection, arrived in camera.received(message, from: connection, arrived: arrived) }
            camera.onStates = { [weak self] states in Task { @MainActor in self?.cameraStatesChanged(states) } }
            camera.onAdvertised = { [weak self] value in Task { @MainActor in self?.cameraAdvertisedChanged(value) } }
            camera.start(switchOn: config.deviceCamera)
        }
        // Each message with the gate's reading as it arrived (the network queue's): judged by the more
        // restrictive of that and the reading when it is handled (LockPolicy.restrictive).
        server.onMessage = { [weak self] message, connection, arrived in
            Task { @MainActor in await self?.handle(message, from: connection, arrived: arrived) }
        }
        // Files go from the network queue straight to their own (FileHub), with the reading as they arrived.
        server.onFileMessage = { [files] message, connection, arrived, done in
            files.received(message, from: connection, arrived: arrived, done: done)
        }
        // A part of the Mac's file went to a device's connection: the next is read (FileHub, on its queue).
        server.onFileRoom = { [files] connection in files.room(connection) }
        // A device's controllers go from the network queue straight to their own (PadHub), with the reading as they
        // arrived: input's priority, never the main actor's.
        server.onPadMessage = { [pads] message, connection, arrived in pads.received(message, from: connection, arrived: arrived) }
        pads.onPlayers = { [weak self] players in
            let words = players.map { PadCopy.playerWords($0) }
            Task { @MainActor in self?.status.update { $0.controllerPlayers = words } }
        }
        nativeTouch.onSay = { [weak self] value in
            Task { @MainActor in
                guard let self, self.nativeTouchSaid != nil, self.nativeTouchSaid != value else { return }
                self.nativeTouchSaid = value
                self.broadcastList()
            }
        }
        nativeTouch.onCancelled = { [weak self] id in
            Task { @MainActor in
                guard let self else { return }
                print("Native Touch: a touch from \(self.deviceName(id: id)) was cancelled by the device, so macOS makes no click of it.")
            }
        }
        // A device's pick (its Get Files): the Open panel. A test host answers it with SILL_TEST_FILES_PICK's files.
        files.onPick = { [weak self] id, transfer in
            Task { @MainActor in
                guard let self, let connection = self.connections[id] else { return }
                self.filesPicked(connection, transfer: transfer)
            }
        }
        // The pick's panel must close (FileHub's own reasons): Sill.app's Open panel goes.
        files.onPickClosed = { [weak self] id, transfer in
            Task { @MainActor in
                self?.onFilesPickClosed?(id, transfer)
                self?.filesPickOver(id, transfer)
            }
        }
        // Transfers running: the snapshot says how many, so Sill.app keeps the Mac awake meanwhile.
        files.onRunning = { [weak self] count in
            Task { @MainActor in self?.status.update { $0.fileTransfers = count } }
        }
        // Each transfer as Sill's menu shows it (its card's line, Stop Transfer), its end for a while after.
        files.onTransfer = { [weak self] id, transfer in
            Task { @MainActor in self?.fileTransferChanged(id, transfer) }
        }
        // A device's offer is a person at it: the display wakes as for a tap (DisplayWake).
        files.onOffer = { [weak self] id in
            Task { @MainActor in
                guard let self, let connection = self.connections[id] else { return }
                self.deviceActive(.files, connection)
            }
        }
        catalog.onWindowsChanged = { [weak self] infos in
            Task { @MainActor in await self?.windowsChanged(infos) }
        }
        catalog.onDesktopDisplaysChanged = { [weak self] in
            guard let self else { return }
            self.broadcastList()
            Task { @MainActor in await self.followDesktopDisplay() }
        }
        catalog.streamRepaintedAt = { [weak self] in self?.encoder?.repaintedAt }
        catalog.onThumbnail = { [weak self] id, jpeg in
            self?.server.broadcast(StreamMessage(kind: .thumbnail, timestamp: Date().timeIntervalSince1970, isKeyframe: false,
                                                 payload: ImageBlob.encodeThumbnail(windowID: id, jpeg: jpeg)))
        }
        catalog.onNewIcon = { [weak self] id, png in
            self?.server.broadcast(StreamMessage(kind: .appIcon, timestamp: Date().timeIntervalSince1970, isKeyframe: false,
                                                 payload: ImageBlob.encodeIcon(bundleID: id, png: png)))
        }
        capture.onStopped = { [weak self] error in
            print("Capture stopped: \(error.localizedDescription)")
            // A user switch takes this session's displays away before its notifications arrive (0.12 s on
            // 2026-11-01), and a device asks for the Desktop again the moment nothing streams: the lock is
            // read again first, so that pick meets the new reading (LockPolicy; the placeholder off console).
            SessionLock.shared.lookNow(cause: "the capture stopped")
            // Started again by the host, or nothing selected as before, by why it stopped (CaptureRestart).
            Task { @MainActor in await self?.captureStopped(error) }
        }
        // HDR: the first frame of a capture says another curve than the stream would, so it is no HDR to send.
        capture.onWrongCurve = { [weak self] what in
            Task { @MainActor in
                guard let self, self.config.hdr.isOn, !self.hdrRefused else { return }
                self.hdrRefused = true
                print(HDRPolicy.refusedLine(what))
                self.lookAtHDR()        // nothing while the start is still awaited: its end looks again
            }
        }
        // Status for the menu bar app. The server's callbacks hop here from its network queue; the
        // stats tick runs on the main queue, which under the CLI's dispatchMain is drained by a
        // worker thread, so it hops too instead of assuming main-actor isolation (that traps).
        server.onListenerState = { [weak self] state in
            let network: HostStatusSnapshot.Network
            switch state {
            case .ready: network = .registering          // refined in `listenerChanged`
            case .waiting(let e): network = .waiting("\(e)")
            case .failed(let e): network = .failed("\(e)")
            default: return
            }
            Task { @MainActor in self?.listenerChanged(network) }
        }
        server.onServiceRegistered = { [weak self] name in
            Task { @MainActor in self?.serviceRegistered(name) }
        }
        // Display only: the menu card's word for how the device reaches this Mac.
        server.onClientRouteChanged = { [weak self] connection, route in
            let id = ObjectIdentifier(connection)
            Task { @MainActor in
                if route == .direct { self?.onDirectSession?() }
                self?.status.update {
                    guard let i = $0.devices.firstIndex(where: { $0.id == id }) else { return }
                    $0.devices[i].route = route
                }
            }
        }
        // Direct Wireless rests while a device is connected another way (DirectRest): the menu says so.
        server.onDirectResting = { [weak self] resting in
            Task { @MainActor in self?.status.update { $0.directResting = resting } }
        }
        // A device's hello names it before its first stats (a second later): the card shows
        // "iPad (iPad14,1)" from the first moment instead of an address. Its stats replace it, as
        // they always did; a remote device keeps its paired name meanwhile.
        server.onClientHello = { [weak self] connection, hello in
            let id = ObjectIdentifier(connection)
            // A device that shows the off-console view (docs/off-console-plan.md): its hello is read after its first
            // window list went out (the plain one: the server knew no better yet), so while the view applies it is
            // sent the view's list now (StreamServer picks it by the hello, as every list from here on).
            if (hello.offConsoleView ?? 0) >= LockedMac.viewGeneration {
                Task { @MainActor in
                    guard let self, let view = self.listMessages().view else { return }
                    self.server.send(view, to: connection)
                }
            }
            // This Mac's post-quantum proof, to a device that takes it (QuantumDesk). The connection's secret is read here, on its queue.
            let said = hello.pqIdentity
            let secret = QuantumIdentity.takes(said) ? QuantumDesk.secret(of: connection) : nil
            Task { @MainActor in self?.quantum?.hello(id, said: said, secret: secret) }
            // Bring Windows to the Desktop: this device's launches are plain picks from now on (DesktopBring.launchRoute).
            if (hello.desktopPick ?? 0) >= DesktopPick.generation {
                Task { @MainActor in self?.desktopPickers.insert(id) }
            }
            // Start on the Virtual Desktop: asked for as it connects, for when nothing streams yet (startOnVirtualDesktop).
            if let start = hello.desktopStart, start >= DesktopDisplays.startGeneration {
                Task { @MainActor in
                    guard let self, self.connections[id] != nil, self.active == .none || self.switching else { return }
                    self.virtualStarters[id] = start >= DesktopDisplays.startOutright
                }
            }
            // Whether its screen shows HDR: the stream is 10-bit only while every device's does (HDRPolicy).
            let hdr = hello.hdr
            Task { @MainActor in
                guard let self, self.connections[id] != nil else { return }
                self.hdrDevices[id] = (.some(hdr), CFAbsoluteTimeGetCurrent())
                self.lookAtHDR()
            }
            // Files from the Mac go only to a device whose hello takes them (FileHub, docs/files-plan.md §5.1).
            if (hello.files ?? 0) >= FilePolicy.deviceTakes {
                Task { @MainActor in self?.filesHello(id) }
            }
            // Its app icon, for Sill.app's menu bar (issue #495).
            let icon = hello.appIcon
            Task { @MainActor in self?.deviceIconSaid(id, icon) }
            // The Sill Folder's messages only to a device whose hello takes them (docs/files-sync-plan.md §5).
            if (hello.sync ?? 0) >= SyncPolicy.generation {
                Task { @MainActor in
                    guard let self, self.connections[id] != nil else { return }
                    self.syncTakers.insert(id)
                    if (hello.sync ?? 0) >= SyncPolicy.folders { self.syncFolderTakers.insert(id) }
                    self.pushFilesContext()
                }
            }
            // The Mac's answer about its controllers goes only to a device whose hello reads it (PadHub).
            if (hello.gamepads ?? 0) >= Gamepad.generation {
                Task { @MainActor in
                    guard let self, self.connections[id] != nil else { return }
                    self.padTakers.insert(id)
                    self.pushPadContext()
                }
            }
            // Its model description, and the name it gives itself, taken only from a key on the trust list
            // (DeviceNames.heard): a paired device's card shows this Mac's name for it from the first moment.
            let model = SafeText.label(hello.device ?? "")
            Task { @MainActor in
                guard let self else { return }
                self.deviceNamed(id, model: model.isEmpty ? nil : model, name: hello.name, firstOnly: true)
            }
        }
        server.onTestAsk = { [weak self] connection, ask, skip in
            Task { @MainActor in await self?.testAsked(ask, serverSkips: skip, by: connection) }
        }
        server.onTestEnded = { [weak self] in
            Task { @MainActor in self?.testPicture.stop() }
        }
        server.onClientStats = { [weak self] connection, stats in
            let id = ObjectIdentifier(connection)
            // The device's own words, cleaned before the menu, Settings or a log line shows them.
            let model = SafeText.label(stats.device)
            // Whether it records the stream (#284): shown in the menu and the log, never acted on.
            let recording = stats.recording == true
            let icon = stats.appIcon, sharp = stats.sharpIcons
            Task { @MainActor in
                if sharp != nil { self?.sharpIconsAsked(sharp, by: connection) }
                self?.deviceNamed(id, model: model.isEmpty ? nil : model, name: stats.name, firstOnly: false)
                self?.deviceIconSaid(id, icon)
                self?.status.update {
                    guard let i = $0.devices.firstIndex(where: { $0.id == id }) else { return }
                    $0.devices[i].fps = stats.fps
                    $0.devices[i].frameAgeMs = stats.frameAgeMs
                    $0.devices[i].rttMs = stats.rttMs
                    $0.devices[i].recording = recording
                }
                // A name come (or changed) with the stats: Sill for Mac's list of the devices that said their screen.
                self?.publishBudgetDevices()
                self?.recordingReported(connection, recording)
                // How long this device waits for a menu (the second's worst round trip; the median
                // from an older device): a request whose turn comes later is not read.
                self?.menus.clientStats(connection, rttMs: stats.rttMaxMs ?? stats.rttMs)
            }
        }
        Stats.shared.onTick = { [weak self] counts in
            let encoded = counts["enc.out"] ?? 0
            Task { @MainActor in
                self?.status.update { $0.encodedFPS = encoded }
                self?.hdrSecond(encoded: encoded, skipped: counts["enc.mailboxDrop"] ?? 0)
                self?.hdrLook()
                if self?.status.snapshot.hdr.without == "" { self?.publishHDR() }      // its name came with its stats
                self?.sendMacStats(counts)
            }
        }
        // A check's frame came back late (on a utility queue): the encoder may not be stuck after all.
        EncoderProbe.onStalledProbeBack = { [weak self] seconds in
            Task { @MainActor in self?.stalledProbeCameBack(after: seconds) }
        }
    }

    /// Stats for Nerds (kind 58, MacStats.swift; docs/stats-plan.md): the second the stats line just closed, to every
    /// device that subscribed, built only while one does. The counters are the line's own (`cap.complete`, `enc.out`,
    /// `enc.mailboxDrop`) and the encode times the encoder adds up anyway; taken every second, so a subscription that
    /// starts never sees a longer stretch than its first second.
    private func sendMacStats(_ counts: [String: Int]) {
        let times = encoder?.takeEncodeTimes()
        if testPicture.isRunning {
            testSeconds.append(.init(at: ProcessInfo.processInfo.systemUptime - testBegan, frames: Double(counts["enc.out"] ?? 0),
                                     ms: times?.averageMs, worstMs: times?.longestMs))
        }
        guard server.statsWanted else { return }
        // What holds the running stream under the rate its devices ask, if it runs at the rate the rule gives now (one
        // about to restart at another says nothing).
        let r = ruling(software: useSoftwareEncoder ? softwareMost : nil, displayHz: streamDisplayHz)
        let held = encoder != nil && r.rate == fps
        let stats = MacStats(macOS: Self.macOSVersion, model: Self.macModel,
                             encoder: encoder.map { $0.software ? MacStats.software : MacStats.hardware },
                             captured: synthetic ? nil : counts["cap.complete"] ?? 0,
                             encoded: counts["enc.out"] ?? 0, skipped: counts["enc.mailboxDrop"] ?? 0,
                             encodeMs: times?.averageMs, encodeMaxMs: times?.longestMs,
                             asked: clientFPS.isEmpty ? nil : r.asked, heldBy: held ? r.heldBy?.rawValue : nil,
                             displayHz: encoder == nil ? nil : streamDisplayHz.map { Int($0.rounded()) },
                             ageMs: times?.ageMs, ageMaxMs: times?.oldestMs)
        server.sendMacStats(stats)
    }

    // MARK: Connection Test (kind 62; docs/connection-test-plan.md)

    /// Why neither a speed nor a picture is tested now, nil for nothing: what uses the connection, or the Mac locked.
    private func testBlocked(_ id: ObjectIdentifier) -> ConnectionTest.Skip? {
        if lockReading.locked { return .locked }
        let s = status.snapshot
        if s.devices.contains(where: { $0.recording }) { return .recording }
        if s.fileTransfers > 0 || s.devices.contains(where: { $0.camera != nil || $0.microphone }) { return .busy }
        return s.devices.contains { $0.id != id } ? .streaming : nil
    }

    /// The stream as the test names it: its size, rate and what its quality needs.
    private func testStream(_ enc: HEVCEncoder) -> ConnectionTest.Picture {
        var p = ConnectionTest.Picture()
        p.width = enc.width; p.height = enc.height; p.fps = fps
        p.mbps = max(1, streamBitrate / 1_000_000); p.bitrate = bitrate; p.software = enc.software
        p.standard = captureScale < 1.5; p.prioritized = prioritizeSpeed || enc.software
        return p
    }

    /// A step of a device's test that is not the server's: the Mac's own side at its start, the moving picture, the result.
    private func testAsked(_ ask: ConnectionTestWire.Ask, serverSkips: ConnectionTest.Skip?, by connection: NWConnection) async {
        guard let step = ask.step.flatMap(ConnectionTestWire.Step.init(rawValue:)) else { return }
        let id = ObjectIdentifier(connection)
        let blocked = serverSkips ?? testBlocked(id)
        let still = encoder == nil || active == .none || placeholderStreams
        var answer = ConnectionTestWire.Answer(test: ask.test, to: step)
        switch step {
        case .start:
            if let enc = encoder, !still { answer.picture = testStream(enc) }
            answer.speedSkip = blocked?.rawValue
            answer.pictureSkip = (blocked ?? (still ? .still : nil))?.rawValue
            guard let link = await server.testLink(of: connection) else { return }
            answer.away = link.away
            answer.mac = await testSide(link: link)
            print("Connection test: \(deviceName(connection)) started one" + (blocked.map { " (\($0.rawValue): no speeds, no picture)" } ?? ""))
            server.answerTest(answer, to: connection, refuses: blocked)
        case .picture:
            guard blocked == nil, !still, let enc = encoder else {
                answer.pictureSkip = (blocked ?? .still).rawValue
                server.answerTest(answer, to: connection)
                return
            }
            let away = routes[id]?.isRemote == true || ask.away == true
            let seconds = ConnectionTest.Limits.pictureSeconds(mbps: streamBitrate / 1_000_000, away: away)
            testSeconds = []
            testBegan = ProcessInfo.processInfo.systemUptime
            var stream = testStream(enc)
            let test = ask.test
            let started = testPicture.start(enc, fps: fps, seconds: seconds) { [weak self] fed, took, whole in
                Task { @MainActor in
                    guard let self else { return }
                    var end = ConnectionTestWire.Answer(test: test, to: .picture)
                    if whole, took > 0 {
                        stream.sent = (Double(fed) / took * 10).rounded() / 10
                        ConnectionTest.encoder(self.testSeconds, length: seconds, into: &stream)
                        end.picture = stream
                    } else {
                        end.pictureSkip = ConnectionTest.Skip.stopped.rawValue
                    }
                    self.server.answerTest(end, to: connection)
                }
            }
            guard started else { return }
            answer.seconds = seconds
            server.answerTest(answer, to: connection)
        case .result:
            guard var report = ask.report else { return }
            report.at = Date().timeIntervalSince1970
            keepTest(ConnectionTestNote(report: report, device: deviceName(connection)))
            print("Connection test: \(deviceName(connection)): \(ConnectionTest.Words.headline(report))")
        case .down, .up, .upEnd, .end: break
        }
    }

    /// This Mac's side: what the host knows, then what macOS says. A synthetic host asks the router and the Wi-Fi nothing.
    private func testSide(link: (interface: String?, link: String?, speed: Int?, away: Bool)?) async -> ConnectionTest.Side {
        await ConnectionTestMac.read(.init(interface: link?.interface, link: link?.link, speed: link?.speed, away: link?.away ?? false,
                                           directWireless: config.directWireless, firewall: status.snapshot.firewall, app: ConnectionTestMac.app(hostVersion),
                                           asks: !synthetic))
    }

    /// Test This Mac… in Sill's Settings: its link, its way to the router and the internet, no device needed.
    package func testThisMac() async -> ConnectionTest.Report {
        var report = ConnectionTest.Report(at: Date().timeIntervalSince1970)
        report.macAlone = true
        report.mac = await testSide(link: nil)
        return report
    }

    /// The last test with a device, for Settings › Devices; Sill.app's own outlives a quit.
    private func keepTest(_ note: ConnectionTestNote) {
        status.update { $0.connectionTest = note }
        if isSillApp { UserDefaults.standard.set(Wire.encode(note), forKey: ConnectionTestNote.key) }
    }

    /// "27.2.1": macOS's version as Stats for Nerds shows it (no patch when it is 0).
    nonisolated static let macOSVersion: String = {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return "\(v.majorVersion).\(v.minorVersion)" + (v.patchVersion > 0 ? ".\(v.patchVersion)" : "")
    }()

    /// "Mac15,3": the model identifier (sysctl hw.model), nil when it cannot be read.
    nonisolated static let macModel: String? = {
        var size = 0
        guard sysctlbyname("hw.model", nil, &size, nil, 0) == 0, size > 1 else { return nil }
        var bytes = [CChar](repeating: 0, count: size)
        guard sysctlbyname("hw.model", &bytes, &size, nil, 0) == 0 else { return nil }
        let model = String(cString: bytes)
        return model.isEmpty ? nil : String(model.prefix(32))
    }()

    /// A home device's link as kind 16 tells it to the device itself (`HostSettingsState.cameInOn`).
    static func cameIn(_ link: ClientLink.Route) -> String {
        switch link {
        case .wired: return HostSettingsState.CameIn.cable
        case .ethernet: return HostSettingsState.CameIn.ethernet
        case .wifi: return HostSettingsState.CameIn.wifi
        case .direct: return HostSettingsState.CameIn.direct
        }
    }

    /// How the Devices pane says a paired device last connected at home: "over the USB cable",
    /// "on this Mac", "directly" (peer-to-peer Wi-Fi), "over Wi‑Fi", "over Ethernet", else "at home".
    static func homeRouteWords(_ route: ClientRoute, link: ClientLink.Route?) -> String {
        if route.cableDevice != nil { return String(localized: "over the USB cable") }
        if route.origin == .loopback { return String(localized: "on this Mac") }
        switch link {
        case .direct?: return String(localized: "directly")
        case .wifi?: return String(localized: "over Wi\u{2011}Fi")
        case .ethernet?: return String(localized: "over Ethernet")
        case .wired?: return String(localized: "over the USB cable")
        case nil: return route.origin == .direct ? String(localized: "directly") : String(localized: "at home")
        }
    }

    /// The listener is up, waiting or failed. Up means registering until Bonjour confirms a name,
    /// or not advertised at all in synthetic mode; a "ready" while a registration lasts shows its name
    /// (ServiceRefresh.nameAtReady): a late one at launch, and one back from waiting, after which no new
    /// `.add` comes, so "Registering on the local network…" stayed while devices saw the Mac.
    private func listenerChanged(_ network: HostStatusSnapshot.Network) {
        status.update {
            guard network == .registering else { $0.network = network; return }
            if synthetic {
                $0.network = .notAdvertised(port: Int(server.port ?? 0))
            } else if let name = ServiceRefresh.nameAtReady(registered: server.registeredServiceName) {
                $0.network = .advertising(name)
            } else {
                $0.network = .registering
            }
        }
        // The listener is up, at launch or replaced (Direct Wireless): whether the macOS firewall
        // lets devices reach it.
        if network == .registering { checkFirewall() }
    }

    /// Bonjour registered this name (nil: the registration went away, to come back).
    private func serviceRegistered(_ name: String?) {
        status.update {
            if let name {
                $0.network = .advertising(name)
            } else if case .advertising = $0.network {
                $0.network = .registering
            }
        }
    }

    // MARK: The macOS firewall

    /// Asks the macOS firewall, read-only, whether it blocks this process (FirewallCheck, then
    /// FirewallRule's verdict into the status: Sill.app's Settings › General and its menu say so), and
    /// prints one line when the verdict changes (none for a first one that blocks nothing). At launch,
    /// whenever the listener comes up, when Sill.app's status menu opens (a block that came after
    /// launch; the menu is built before the answer, so its item shows from the next opening), when
    /// its Settings › General opens or Sill becomes active over it, and when a device gets in from
    /// the network while the verdict says none can; never on a timer. One check at a time: one asked
    /// for meanwhile runs once more after it, so its answer is never older than the request.
    package func checkFirewall() {
        guard !firewallChecking else { firewallAgain = true; return }
        firewallChecking = true
        let paths = firewallPaths, hook = firewallHook
        Task { @MainActor in
            let raw = await FirewallCheck.read(paths, hook: hook)
            let verdict = FirewallRule.verdict(raw, paths: paths)
            if let line = FirewallRule.Copy.logLine(from: status.snapshot.firewall, to: verdict) { print(line) }
            status.update { $0.firewall = verdict }
            firewallChecking = false
            if firewallAgain {
                firewallAgain = false
                checkFirewall()
            }
        }
    }

    /// `preselect` is the optional command-line match; without it nothing streams until a client picks.
    /// `promptForPermissions: false` (the app) asks for nothing at launch: no Accessibility alert,
    /// and no window list before Screen Recording is granted, because the first ScreenCaptureKit
    /// call raises the system's Screen Recording alert. That should follow a click in Settings or
    /// a device connecting, not a login.
    package func start(preselect: String?, promptForPermissions: Bool = true) async {
        // The main queue's watch (MainWatch): a hang there is said in the log, with what it hangs in, and Sill opens itself
        // again (ReopenPolicy).
        MainWatch.shared.start(appKitLoop: appKitLoop, testHost: server.isTestHost,
                               reopening: Reopener.start(real: isSillApp, testHost: server.isTestHost))
        let reopened = Reopener.launched()
        if let line = reopened.line { print(line) }
        for line in testHookLines { print(line) }
        if let line = clipboard.testHookLine { print(line) }   // TEST ONLY, and only with one of its variables set
        // TEST ONLY, on a test host with one of SessionLock's variables set.
        for line in SessionLock.testHookLines(testHost: server.isTestHost, environment: ProcessInfo.processInfo.environment) { print(line) }
        // Show this account while another user is on the screen (docs/off-console-plan.md): one line, only when on.
        if config.offConsoleView { print(LockPolicy.offConsoleViewStartLine) }
        // Lock this Mac when the last device leaves: a test host's hooks, and one line, only when on.
        for line in privacy.startLines { print(line) }
        if let away = reopened.owed { privacy.takeOver(away: away) }
        // Darken this Mac's screen: a test host's hooks, and one line, only when on.
        for line in darken.startLines { print(line) }
        // The guard for #380: one line, only when the last run ended while making a display.
        if let line = displayGuard?.launchLine { print(line) }
        if let line = batteryWatch?.testLine { print(line) }   // TEST ONLY, and only with SILL_TEST_BATTERY set
        batteryWatch?.start()                                   // the Mac's battery, then each change
        checkFirewall()                                         // at launch, beside the listener's own check
        watchDisplayChanges()                                   // the fallback display goes when a real one is back
        watchLid()                                              // the lid: its lock, Sill's display as main, the release
        watchWakes()                                            // a wake: the displays may still be changing
        watchTestHeadless()                                     // TEST ONLY: SILL_TEST_HEADLESS's changes, as macOS's
        lookAtDisplays()                                        // what the displays are now, before any change
        refreshVirtualDesktop()                                 // the Virtual Desktop's stop, and whether it can be made
        if !synthetic, promptForPermissions { InputInjector.ensureAccessibility() }   // prompts once; input is dropped silently without it
        if softwareOnly {
            // TEST ONLY: a gate that must never touch the Mac's one hardware encoder (Noah may be
            // streaming): the software encoder from the start, no probe, no re-check.
            useSoftwareEncoder = true
            status.update { $0.softwareEncoder = true }
        } else {
            // One small frame through the hardware encoder before anything streams. If the Mac's
            // hardware encoder is stuck or busy, start on the software encoder now, instead of
            // hanging the first stream for 1.5 s and restarting it; the re-check comes back to the
            // hardware once it answers.
            let hardwareResponds = await Task.detached(priority: .userInitiated) { EncoderProbe.hardwareResponds() }.value
            if !hardwareResponds { enterSoftwareFallback(afterHang: false) }
        }
        if virtualDisplay { enableVirtualDisplay() }
        // TEST ONLY (SILL_TEST_HDR): HDR's choice changed as a person's.
        for step in testHDRSteps {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(step.at))
                var next = self.target
                next.hdr = step.choice
                self.setTarget(next)
            }
        }
        // And a said screen's High Dynamic Range, as turned on or off in System Settings: the look once a second finds it.
        for step in testHDRRooms {
            let id = UInt32(100 + step.screen)      // DesktopDisplaysHook numbers its stops from 101
            if step.at == 0 { testRooms[id] = step.room; continue }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(step.at))
                self.testRooms[id] = step.room
                print("Test HDR: screen \(step.screen) goes to \(step.room) times white now (TEST ONLY).")
            }
        }
        // The Virtual Desktop's chosen size: what this Mac's encoder carries of it (part B), once the launch probe is done.
        lookAtVirtualDesktopEncoder()
        // The Apps list: this Mac's own disk at once; its other volumes too once a device connects
        // (#370: macOS may ask whether Sill may read one, and nothing is asked at launch), never on a
        // test host; under the AppKit loop again as they come and go while a device is connected.
        catalog.start(volumes: !synthetic)
        if appKitLoop && !synthetic { catalog.watchVolumes() }
        if appKitLoop && !synthetic { catalog.watchSpaces(); appDates.watch(WindowCatalog.used); watchRecentApps() }
        startMacKeys()
        // The only startup line Direct Wireless adds, and only when it is on: the default path
        // prints what it always printed.
        if config.directWireless {
            print("Direct wireless connection on: also advertised over peer-to-peer Wi-Fi (AWDL), which takes this Mac's Wi-Fi off its channel for up to ~100 ms twice a second.")
        }
        if let testMenuLine { print(testMenuLine) }   // TEST ONLY, and only with SILL_TEST_MENU_PID set
        if config.sendAudio { audio.prepare() }       // the codec, loaded before the first chunk needs it
        server.start()
        remote?.apply(config)        // the remote door, when Remote Access is on (or a pairing window opens later)
        if promptForPermissions || CGPreflightScreenCaptureAccess() { await catalog.refreshWindows() }
        if let match = preselect?.lowercased(),
           let w = catalog.infos.first(where: { $0.appName.lowercased().contains(match) || $0.title.lowercased().contains(match) }) {
            await select(.window(w.id), bringForward: true, why: .commandLine)   // a pick, made on the command line
        }
    }

    // MARK: Settings (the app's menu and Settings window, and devices through .changeSettings, on both hosts)

    /// The virtual display's parts, for the CLI's flag at launch or the app's setting turning on.
    /// The private API is checked on the first call only, printing what the CLI always printed.
    /// Every call clears a run-level disable left by repeated display losses (the app's Try
    /// Again); a missing API stays a disable for the whole run.
    private func enableVirtualDisplay() {
        if !apiChecked {
            apiChecked = true
            // Decide once whether the private API is there; a picked window falls back to plain
            // window capture (with a log line) when it is not.
            let problems = VirtualDisplay.checkPrivateAPI()
            if problems.isEmpty {
                print("Virtual display: private CGVirtualDisplay API present (\(VirtualDisplay.privateAPISurface.count) selectors); a picked window streams from its own HiDPI display.")
            } else {
                apiProblem = problems.joined(separator: "; ")
                print("Virtual display unavailable: \(apiProblem!). Streaming real windows as before.")
            }
        }
        stageLosses = 0
        stage.disabledReason = apiProblem
        status.update {
            $0.virtualDisplayProblem = apiProblem
            $0.virtualDisplayAPIMissing = apiProblem != nil
        }
    }

    /// What the host is set to: a value still waiting for its restart, else the running one. What
    /// the Mac's menu checks and what devices are told. (Private: the app merges over its own
    /// settings, never over this.)
    private var target: HostConfig { pendingConfig ?? config }

    /// Who keeps the settings when a device changes one. Sill.app lays the change over its
    /// HostSettings (saved, shown in its menu and Settings) and returns the result: over the away
    /// quality (`applyingAway`) for a device away from home (`away`), else over the home one
    /// (`applying`). Unset (the CLI): the change lands on `target` the same way and lasts until the
    /// process ends. Set it before `start`.
    package var onDeviceSettingsChange: (@MainActor (HostSettingsChange, _ away: Bool) -> HostConfig)?
    /// Which settings nobody has chosen at this Mac (SetupCarry, kind 16's `unchosen`): Sill.app's, which saves them. Unset (the CLI):
    /// none is said, so no device sends what its first-time setup asked. Set it before `start`.
    package var unchosenSettings: (@MainActor () -> [String])?
    /// TEST ONLY (SILL_TEST_UNCHOSEN on a test host): the same for the CLI, forgotten as they are chosen.
    private var testUnchosen: Set<String>?
    private func unchosenNow() -> [String]? { testUnchosen.map { $0.sorted() } ?? unchosenSettings?() }

    /// A paired device said which app icon it shows (`Hello.appIcon`), or changed it during its session: the first
    /// characters of its key and the icon's name, for Sill.app's menu bar icon (MenuBarIcon, issue #495). Unset (the
    /// CLI): nothing listens. Set it before `start`.
    package var onDeviceIcon: (@MainActor (_ keyPrefix: String, _ icon: String) -> Void)?
    /// A device is connected directly (peer-to-peer Wi-Fi): Sill.app notes that Direct Wireless is used (DirectUse).
    /// Unset (the CLI): nothing listens. Set it before `start`.
    package var onDirectSession: (@MainActor () -> Void)?

    /// New settings from the app or a device, applied live. Synchronous: validated, the virtual
    /// display kept off without the AppKit loop, compared with the target, told to every device.
    /// The pipeline takes them in a Task: at once when nothing streaming depends on what changed,
    /// otherwise through one restart of the current source, `select` taking them between the old
    /// pipeline and the new one. A value that arrives mid-switch waits (select's defer comes back
    /// to `applyPending`), and a newer value replaces one still waiting, so requests that arrive
    /// out of order still converge on the last. Returns whether the target moved.
    ///
    /// Why the pipeline work is scheduled rather than awaited: the device handler must answer
    /// before any await; a burst of changes that arrives before the Task runs is one restart; and
    /// `applyPending` tolerates repeated calls (it returns while switching, and a later Task finds
    /// `pendingConfig` already consumed).
    @discardableResult
    package func setTarget(_ requested: HostConfig) -> Bool {
        guard !shuttingDown else { return false }
        var new = requested.validated()
        if !appKitLoop { new.virtualDisplay = false }
        // Share clipboard with devices, at once rather than between pipelines: off must stop what goes
        // out now, not after a restart. The lists say `clipboard` again (or no longer).
        if clipboard.setEnabled(new.shareClipboard) { broadcastList() }
        // Use iPhone and iPad cameras, at once too (CameraReceiver: the lists and kind 16 follow its word).
        camera?.setSwitch(new.deviceCamera)
        // Include images, the same way: the lists say 2 or 1 (ClipboardPolicy.hostGeneration).
        if clipboard.setImages(new.shareClipboardImages) { broadcastList() }
        // Use iPhone and iPad microphones, at once too (MicrophoneReceiver: the lists and kind 16 follow its word).
        microphone?.setSwitch(new.deviceMicrophone)
        // Show this account while another user is on the screen (docs/off-console-plan.md), at once too: the
        // gate takes it now (off stops this session's pictures before the next frame), the stream follows.
        let view = lockGate.setOffConsoleView(new.offConsoleView)
        if view.was != view.now {
            print(LockPolicy.viewChangedLine(view.now))
            Task { @MainActor in await self.lockChanged() }
        }
        // Lock this Mac when the last device leaves and its two switches, at once too: off ends a wait under way now.
        privacy.switched(on: new.lockAfterSession, sleeps: new.lockSleepsDisplay, onlyAway: new.lockOnlyAfterAway,
                         spares: Self.sparesUnlockHere(new), wait: new.lockWait.seconds)
        // Darken this Mac's screen, at once too: off lifts the black now.
        darken.switched(new)
        guard new != target else { return false }
        let filesWere = target.shareFiles
        let syncWas = target.syncFolder
        let unlockWas = target.unlockByDevices
        let shortcutsWere = target.shortcutsByDevices
        let padsWere = target.deviceControllers
        let touchWas = target.nativeTouch
        pendingConfig = new
        publishSettings()
        // Let devices unlock this Mac, at once: the lists say `unlockTyping` (or no longer), and kind 51 follows `target`.
        if new.unlockByDevices != unlockWas { broadcastList() }
        // Devices Can Run Your Shortcuts, at once: the lists name `shortcut` (or no longer), and kind 67 follows `target`.
        if new.shortcutsByDevices != shortcutsWere { broadcastList() }
        // Share files with devices, at once: off stops every transfer (FileHub), and the lists say files 0 or 1.
        // Sync the Sill Folder with Devices, the same: off stops every round, and the lists say sync 0 or 1.
        if new.shareFiles != filesWere || new.syncFolder != syncWas { broadcastList() }
        // Use iPhone and iPad controllers, at once: off removes every player (PadHub), and the lists say 0 or 1.
        if new.deviceControllers != padsWere { broadcastList() }
        // Native Touch, at once: off takes the fingers back and removes the touchscreen (NativeTouchHub), and the lists say it
        // or no longer do, so a device's Touch Mode gains or loses the choice (pushNativeTouch sends the list as it goes).
        if new.nativeTouch != touchWas {
            pushNativeTouch()
            if nativeTouchSaid != nil { broadcastList() }
        }
        pushFilesContext()
        Task { @MainActor in await self.applyPending() }   // a burst before it runs is one restart
        return true
    }

    /// Takes what waits for the pipeline: settings (`pendingConfig`), and a flip between the home and
    /// the away quality (`awayWanted` against `awayRunning`) unless it waits for a joined device's
    /// first viewport (`flipWait`), which then brings both in one restart. At once when nothing
    /// streaming depends on it, else through one restart of the current source.
    private func applyPending() async {
        let flip = awayWanted != awayRunning && flipWait == nil
        guard pendingConfig != nil || flip, !switching, !shuttingDown else { return }   // select's defer calls it again
        let new = pendingConfig ?? config
        // A flip still waiting for its viewport stays out of a settings change that needs no restart;
        // a restart takes it anyway (select's commit).
        let away = flipWait == nil ? awayWanted : awayRunning
        guard restartNeeded(for: new, away: away) else { pendingConfig = nil; adopt(new, away: away); return }
        // A restart, not a pick. Turning the virtual display off still brings the staged window
        // forward as it comes home: select's commit decides that, from the value it actually takes.
        await select(active)   // committed inside select
    }

    /// Home or away (docs/remote-bundle-plan.md §5.4): a device registered (`joined`, before its
    /// catalog) or one left (nil). The away quality becomes the target once every connected device
    /// is away, the home one once any is at home; with nobody connected the flag stays (AwayPolicy).
    /// A flip prints its line; one from a device that joined waits for that device's first viewport
    /// (`flipAwaits`), one from a device that left is the caller's to apply. Returns whether it
    /// flipped.
    @discardableResult
    private func routesChanged(joined: ObjectIdentifier?, endpoint: String?) -> Bool {
        let before = awayWanted
        awayWanted = AwayPolicy.wanted(devicesAway: routes.values.map(\.isAway), current: awayWanted)
        let flipped = awayWanted != before
        if flipped {
            print(awayWanted ? AwayPolicy.awayLine(target) : AwayPolicy.homeLine(target, endpoint: endpoint ?? "a device"))
            if let joined { flipAwaits(joined) } else { flipWait = nil }
        }
        status.update { $0.away = awayWanted && !routes.isEmpty }   // publishes (status.onChange)
        return flipped
    }

    /// Darken this Mac's screen (PrivacyScreen): the registered sessions now, away from home and at home, those the
    /// Mac no longer serves (`revoked`) left out; at a departure, how it ended (StreamServer's, run 9).
    private func darkenSessions(departure: DarkenPolicy.Departure? = nil) {
        let live = routes.filter { !revoked.contains($0.key) }.values
        darken.sessions(away: live.filter(\.isAway).count, home: live.filter { !$0.isAway }.count, departure: departure)
    }

    /// Not if you unlocked it here meanwhile counts only while Darken this Mac's screen is on: the darkening is what tells
    /// the lock each unlock (run 9 of PR #400), and with it off the lock is main's.
    private static func sparesUnlockHere(_ config: HostConfig) -> Bool {
        config.lockNotAfterUnlockHere && config.darkenScreen != .off
    }

    /// The flip waits for `id`'s first viewport, which carries its rate, so the two go in one
    /// restart; after a second without one (a test client) it goes alone.
    private func flipAwaits(_ id: ObjectIdentifier) {
        flipWaitToken += 1
        let token = flipWaitToken
        flipWait = id
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1))
            guard self.flipWaitToken == token, self.flipWait == id else { return }
            self.flipWait = nil
            await self.applyPending()
        }
    }

    /// Whether the running pipeline would come out different under `new` with the home or the away
    /// quality (`away`): its rate (the devices' highest under the new limit, 60 at most on the
    /// software encoder), capture scale and bitrate (the pair `away` picks), encoder speed, or, for a
    /// window, the virtual display. The Desktop never uses the display. Direct Wireless is
    /// deliberately absent: it is the listener's (`adopt` hands it over). The capture scale is the
    /// knob's: on a 1x display Retina and Standard are one capture (CaptureScale), and a change between
    /// them still restarts once, to the same size, so the devices' links are judged afresh at a new
    /// setting as everywhere else (`judgeLinks`).
    ///
    /// A new bitrate needs a new encoder session. VideoToolbox accepts AverageBitRate on a live
    /// session and reads it back, but the hardware HEVC encoder's rate control does not follow it
    /// (measured 2026-09-25 on this M2 Pro, 1512×948 at 60 fps: raised from 8 to 40 Mbps the output
    /// stayed at 9.6 Mbps for 5 s and across a keyframe, against 28 Mbps for a session made at 40;
    /// lowered from 40 to 8 it dropped 41 of the next 60 frames). Only the software encoder and
    /// low-latency rate control follow a live change.
    private func restartNeeded(for new: HostConfig, away: Bool) -> Bool {
        guard active != .none else { return false }
        let wanted = StreamRate.ruling(asked: streamAsked, limit: new.maxFPS, software: nil, displayHz: nil).rate
        let effective = useSoftwareEncoder ? min(wanted, softwareMost) : wanted
        if active == .desktop, new.headlessDisplay, headlessRaise(wanted: effective) != nil { return true }
        let newFPS = streamRate(for: active, wanted: effective)
        let pair = new.effective(away: away)
        let newScale = useSoftwareEncoder ? min(pair.captureScale, 1.0) : pair.captureScale
        if newFPS != fps || newScale != captureScale { return true }
        if pair.bitrate != bitrate || new.prioritizeSpeed != config.prioritizeSpeed { return true }
        if new.virtualDisplay != config.virtualDisplay, case .window = active { return true }
        // Fill the Picture: the window streaming is sized again (StageFill), as it comes up or goes back to its bars.
        if new.fillPicture != config.fillPicture, case .window = active { return true }
        return false
    }

    /// Makes `next` the running settings, and `away` the quality the pipeline runs, inside `select`
    /// or at once when nothing running depends on what changed. Logs one "Settings:" line when the
    /// settings changed; a flip alone prints nothing here (`routesChanged` said it).
    private func adopt(_ next: HostConfig, away: Bool) {
        awayRunning = away
        let old = config
        guard next != old else { return }
        if next.virtualDisplay != old.virtualDisplay { stageHold = nil }
        config = next
        // The listener's, not the pipeline's: StreamServer replaces it and connected devices keep streaming.
        if old.directWireless != next.directWireless { server.setPeerToPeer(next.directWireless) }
        // The doors', not the pipeline's: RemoteAccess starts, stops or moves the remote door, and
        // Require pairing changes who the home door admits (and its TXT record).
        if old.remoteAccess != next.remoteAccess || old.remotePort != next.remotePort || old.internetAccess != next.internetAccess
            || old.requirePairing != next.requirePairing || old.cablePairsByItself != next.cablePairsByItself {
            remote?.apply(next)
        }
        if old.virtualDisplay && !next.virtualDisplay {
            stage.release()        // idempotent: select has already sent a staged window home
            status.update { $0.lastStageFailure = nil }
        }
        if !old.virtualDisplay && next.virtualDisplay { enableVirtualDisplay() }
        status.update { $0.virtualDisplayOn = next.virtualDisplay }
        print("Settings: " + old.changes(to: next))
        // The sound's own stream's, not the pipeline's: at once when nothing is switching; inside a
        // select, `active`'s didSet follows once the picture has started. Turned on, the codec loads
        // in the background, before the first chunk needs it, and a sound left off after a start that macOS never answered
        // may be asked for once more: the person asks.
        if !old.sendAudio, next.sendAudio { audio.prepare(); audio.turnedOn() }
        if old.sendAudio != next.sendAudio, !switching { audioFollow() }
        // A Mac with no screen's switch (Settings › Virtual Display), Sill's display's alone, never the pipeline's.
        if old.headlessDisplay != next.headlessDisplay { headlessSwitched(on: next.headlessDisplay) }
        if old.hdr != next.hdr { saidNoScreenHDR = false }
        // The Virtual Desktop's switch (Settings › Displays, the menu, a paired device): its stop and its display, at once.
        if old.virtualDesktop != next.virtualDesktop { virtualDesktopSwitched(on: next.virtualDesktop) }
        // How long it stays once its devices are gone, or none shows it (Settings › Displays; the Mac's alone): the rule looks again at once, so a
        // shorter wait already over removes it now (the spacing still holds), and a longer one keeps it. A test host's own
        // grace (SILL_TEST_VD_GRACE) stays.
        // HDR: the Virtual Desktop made anew for off to on and back. A choice made again is tried again.
        if old.hdr != next.hdr {
            hdrRefused = false; hdrDisplayRefused = false; hdrStaysAsMade = false
            lookAtHDR()
        }
        if old.virtualDesktopWait != next.virtualDesktopWait, testVirtualDesktopGrace == nil {
            desktopLife.graceSeconds = next.virtualDesktopWait.seconds
            lookAtVirtualDesktop()
        }
        // Remove it when no device shows it (Settings › Displays; the Mac's alone): the rule looks again at once. Turned on
        // while it only stays for a connected device, its wait counts from now; off, that device holds it.
        if old.virtualDesktopOnlyWhileShown != next.virtualDesktopOnlyWhileShown {
            desktopLife.stays = !next.virtualDesktopOnlyWhileShown
            lookAtVirtualDesktop()
        }
        // Show it on this Mac's screens too (Settings › Displays; the Mac's alone), or darkening, which it gives way to: at once,
        // the Desktop a device shows now going to the Virtual Desktop.
        if old.virtualDesktopMirrored != next.virtualDesktopMirrored || (old.darkenScreen == .off) != (next.darkenScreen == .off) {
            mirror.made()                               // chosen anew: tried anew
            if mirrorWanted, active == .desktop, !virtualDesktopShown {
                Task { @MainActor in if self.active == .desktop, !self.switching { await self.select(.desktop) } }
            } else {
                lookAtVirtualDesktop()
            }
        }
        // Its chosen size: taken when a device shows it anew (`virtualDesktopRefits`), so whether one does now is looked at.
        if old.virtualDesktopSize != next.virtualDesktopSize { lookAtVirtualDesktop() }
        // Its chosen size or rate, or the Resolution its capture runs at: what this Mac's encoder carries of it (part B).
        if old.virtualDesktop != next.virtualDesktop || old.virtualDesktopSize != next.virtualDesktopSize
            || old.virtualDesktopHz != next.virtualDesktopHz || old.captureScale != next.captureScale {
            lookAtVirtualDesktopEncoder()
        }
        // The person's rate choice (and a limit, where it changes the rate a display should have: VirtualDesktopSize.rate):
        // the Virtual Desktop that exists takes it (Noah, 2026-12-20); inside a select, its end's look does it.
        if old.maxFPS != next.maxFPS || old.virtualDesktopHz != next.virtualDesktopHz { followVirtualDesktopRate() }
    }

    /// The person turned "Make a display when this Mac has no screen" off or on (HostConfig.headlessDisplay; Sill.app's
    /// alone at run time). Off: Sill's display goes at once, and a Desktop on it starts again on what macOS shows
    /// (`removeHeadlessAtOnce`). On: a Desktop streaming with no real screen and no Sill's display asks again, so it is
    /// made as `Watch` says, as after Try Again. A switch under way first, at most 5 s.
    private func headlessSwitched(on: Bool) {
        saidSwitchedOff = false
        Task { @MainActor in
            guard on else {
                await self.removeHeadlessAtOnce(line: HeadlessDesktopPolicy.switchedOffRemovedLine) { !self.config.headlessDisplay }
                return
            }
            for _ in 0..<100 where self.switching { try? await Task.sleep(for: .milliseconds(50)) }
            guard self.config.headlessDisplay, self.active == .desktop, !self.switching, !self.shuttingDown,
                  !self.hasHeadlessDisplay, !self.releasingHeadless else { return }
            self.lookAtDisplays()
            guard self.displayWatch.real == 0, self.headlessGateAllows() else { return }
            await self.select(.desktop)
        }
    }

    /// Settings › Virtual Display › Try Again: clear a run-level disable, and stage the streamed
    /// window again.
    package func retryVirtualDisplay() async {
        enableVirtualDisplay()
        if virtualDisplay, case .window = active { await select(active) }
    }

    /// The app keeps running when the Bonjour listener fails, with the failure in its menu; the
    /// CLI exits as it always has. Call before `start`.
    package func keepRunningOnListenerFailure() {
        server.onListenerFailed = { [weak self] error in
            Task { @MainActor in self?.status.update { $0.network = .failed("\(error)") } }
        }
    }

    /// Windows on the screen in the catalog's last look, for the CLI's startup line.
    package var windowCount: Int { catalog.infos.count - catalog.away.count }

    /// A window is staged on the virtual display and in a full-screen Space there. The app's Quit
    /// takes it out of full screen first (`beginLeavingFullScreenForQuit`), or it cannot go home.
    package var stagedWindowIsFullScreen: Bool {
        guard let p = stage.placement else { return false }
        return WindowSizer.isFullScreen(p.element)
    }

    /// Presses the staged window's full-screen button; the app's Quit then waits for
    /// `stagedWindowSettled`.
    package func beginLeavingFullScreenForQuit() {
        guard let p = stage.placement else { return }
        _ = WindowSizer.perform(.fullScreen, element: p.element)
    }

    /// The staged window (if any) is out of full screen and back on a window list, so it can be
    /// put back where it was. Leaving full screen, a window is off every list for about a second;
    /// the same test as `VirtualStage.leaveFullScreenIfNeeded`.
    package var stagedWindowSettled: Bool {
        guard let p = stage.placement else { return true }
        return !WindowSizer.isFullScreen(p.element) && WindowSizer.liveBounds(of: p.windowID) != nil
    }

    /// Whether `id` is one of Sill's virtual displays (the stage's or the Desktop's), which the app keeps its own
    /// windows off. Sill's display rules tell the two apart by role (WindowCatalog.headlessKind, DesktopDisplays.role).
    package nonisolated static func isSillVirtualDisplay(_ id: CGDirectDisplayID) -> Bool {
        CGDisplayVendorNumber(id) == VirtualStage.vendorID
    }

    /// Sill's display for the Desktop when no real screen is online (a closed lid and no monitor, a headless Mac; issue
    /// #61; a monitor asleep counts: HeadlessDesktopPolicy.realDisplays), made only once the displays have settled and
    /// while the screens are awake: HeadlessDesktopPolicy.Watch says when, and this looks again then
    /// (`headlessDisplaySettled`), making it on that look alone. Returns at once while a real screen is there.
    private func ensureHeadlessDisplayIfNeeded() async {
        lookAtDisplays()
        // The lid closed and the monitors asleep, not gone (macOS's display sleep): they count as real screens, and a
        // person's tap on a device wakes them (DisplayWake). 0.6.1 (1414) made Sill's display here; one line says
        // what is done instead, once until a real display works again.
        if !saidAsleepNotGone, let seen = lastDisplaysSeen,
           let asleep = HeadlessDesktopPolicy.asleepNotGone(lidClosed: seen.lidClosed, online: seen.online, active: seen.active),
           headlessGateAllows(screens: false) {
            print(HeadlessDesktopPolicy.asleepNotGoneLine(asleep: asleep))
            saidAsleepNotGone = true
        }
        guard displayWatch.real == 0, headlessGateAllows() else {
            // No real screen, and only the person's switch (Settings › Virtual Display, --no-headless-display), or the
            // guard for #380, keeps Sill's display from being made: one line, the switch's until it is turned on again,
            // the guard's once a run.
            if displayWatch.real == 0, !config.headlessDisplay {
                if !saidSwitchedOff, headlessGateAllows(guardHolds: false, switchOn: true) {
                    print(HeadlessDesktopPolicy.switchedOffLine)
                    saidSwitchedOff = true
                }
            } else if displayWatch.real == 0, displayGuard?.holds == true, !saidGuardHolds, headlessGateAllows(guardHolds: false) {
                print(DisplayMakeGuard.headlessHeldLine)
                saidGuardHolds = true
            }
            return
        }
        // The system removed it on its own (sleep and wake can, as VirtualStage's `onLost` knows): made again, not
        // kept as a display that is no longer there, with the Desktop on macOS's stand-in until Sill quits.
        if let d = headlessDisplay, CGDisplayIsOnline(d.displayID) == 0 {
            print("Headless display: the virtual Desktop display (id \(d.displayID)) is gone; making it again.")
            displays.remove(.desktop)
            desktopLife.removed(at: CFAbsoluteTimeGetCurrent())
            headlessHz = nil
            status.update { $0.sillDisplay = nil }
        }
        if !hasHeadlessDisplay {
            // A closing with no real screen left: at once, before macOS's Clamshell Sleep (LidLock.Closing); else once the
            // displays have settled and the screens are awake.
            if !lidClosing.atOnce(realScreens: displayWatch.real) {
                guard await headlessDisplaySettled() else { return }
            }
            // The device's size (Noah, 2026-11-18): the device that asked for the Desktop, else the one whose viewport
            // came last, else #200's 1920×1080; at the rate of the fastest screen connected (VirtualDesktopSize.headlessRate). Decided here, once: never
            // resized while it is the Mac's only display (phase 2b follows a device's turn, in place and unlocked).
            let matched = VirtualDesktopSize.matched(asker: desktopAsker, newest: newestViewport, sent: Set(viewports.keys))
            let vp = matched.flatMap { viewports[$0] }
            let asked = VirtualDesktopSize.device(space: vp.map(Self.space)) ?? VirtualDesktopSize.fallback
            let hz = VirtualDesktopSize.headlessRate(screens: deviceScreens, asked: devicesAsk, limit: maxFPS)
            let device = vp == nil ? nil : matched.map { deviceName(id: $0) }
            // HDR from its first settings, or never in its life: the Virtual Desktop's rule (HDRPolicy). The settle above is longer
            // than a device's hello takes.
            let hdr = HDRPolicy.displayHDR(hdrSeen(making: true))
            saidNoScreenHDR = false
            // The guard's marker from just before the private calls until Sill has lived with the display, or it failed (#380;
            // SillDisplays: `make`'s throw, `waitUntilUp`, a test host's `say`).
            displays.willMake(.desktop)
            if testHeadlessFile != nil {
                // TEST ONLY: said, never made (SillDisplays.say); listed as Sill's from now on (`displaysNow`), at the size and
                // rate a Mac's would be asked for.
                displays.say(.desktop)
                testDisplayHDR = hdr
                desktopLife.made(.headless, at: CFAbsoluteTimeGetCurrent())   // a change of the Desktop's display, for the spacing
                let cameHz = testVirtualDesktopKnobs.madeHz ?? hz       // SILL_TEST_VD_STEPS=made-30: macOS brings it up slower
                headlessHz = Double(cameHz)
                headlessRefusedHz = nil
                testVirtualDisplay = VirtualDesktopSize.TestDisplay(made: asked, backing: .init(wide: asked.widthPt * asked.scale, high: asked.heightPt * asked.scale),
                                                                    hz: cameHz, knobs: testVirtualDesktopKnobs)
                catalog.keepsSills = true
                print(VirtualDesktopSize.createdLine(came: asked, asked: asked, hz: cameHz, id: nil, device: device))
                if hdr { print("HDR: that display is said to be an HDR one (TEST ONLY).") }
                status.update { $0.sillDisplay = HostStatusSnapshot.SillDisplay(widthPt: asked.widthPt, heightPt: asked.heightPt, scale: asked.scale, hz: cameHz, device: device) }
                lookAtDisplays(changed: true)
                return
            }
            let made: VirtualDisplay
            do {
                // Made where every display of Sill's is (SillDisplays): the Desktop's identity ("Sill Desktop", 0x5111,
                // 0x0002, serial 2: DesktopDisplays.role's `.sillDesktop`).
                made = try displays.make(.desktop, widthPt: asked.widthPt, heightPt: asked.heightPt, scale: asked.scale,
                                         refreshHz: Double(hz), hdr: hdr)
            } catch {
                if hdr { await makeHeadlessWithoutHDR("\(error)"); return }
                print("Headless display: could not create virtual display (\(error)).")
                return
            }
            desktopLife.made(.headless, at: CFAbsoluteTimeGetCurrent())   // a change of the Desktop's display, for the spacing
            catalog.keepsSills = true
            // Up, and with a number of its own (DisplayNumbers): with no screen of the Mac's nothing else has one to share,
            // and one it shared to the end it keeps, being the Mac's only display.
            let d = await displays.waitUntilUp(made, as: .desktop, timeout: 3).display
            // Removed meanwhile (its switch turned off, this session off the console, Quit): SillDisplays destroyed it at
            // once, and the line that removed it said so.
            guard headlessDisplay === d else { return }
            let b = d.bounds
            guard b.width > 0 else {
                // It never came up: nothing to show on it. Removed; the Desktop stays on what macOS shows.
                displays.remove(.desktop)
                desktopLife.removed(at: CFAbsoluteTimeGetCurrent())
                catalog.keepsSills = false
                if hdr { await makeHeadlessWithoutHDR("the display never came up"); return }
                print("Headless display: it never came up (asked \(asked.widthPt)×\(asked.heightPt) @\(asked.scale)× at \(hz) Hz); removed it.")
                return
            }
            // The mode it came up at, not the one asked for (the stage's rule since 2026-10-27; #200's line said "@2×"
            // whatever macOS made it), and the rate it reads, which the Desktop's rate is held to.
            let came = VirtualDesktopSize.Size(widthPt: Int(b.width), heightPt: Int(b.height), scale: d.currentScale)
            let cameHz = d.reading.flatMap { $0.hz > 0 ? $0.hz : nil } ?? hz     // one that says no rate is taken at the rate asked for
            headlessHz = Double(cameHz)
            headlessRefusedHz = nil
            print(VirtualDesktopSize.createdLine(came: came, asked: asked, hz: cameHz, id: d.displayID, device: device))
            if hdr {
                print(HDRPolicy.displayLine("Sill's display for this Mac, which has no screen,", id: d.displayID, reference: VirtualDisplay.isReference, room: VirtualStage.room(of: d.displayID)))
            }
            status.update { $0.sillDisplay = HostStatusSnapshot.SillDisplay(widthPt: came.widthPt, heightPt: came.heightPt, scale: came.scale, hz: cameHz, device: device) }
        }
        await raiseHeadlessRate()
        // Until the catalog's look has it (macOS's stand-in may still be listed beside it).
        guard let made = headlessDisplay?.displayID else { return }
        let onIt = { [catalog] in catalog.display?.displayID == made }
        let deadline = Date().addingTimeInterval(3)
        while !onIt(), Date() < deadline {
            await catalog.refreshWindows()
            if onIt() { break }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    /// The HDR display for a Mac with no screen was not made or never came up (`why`): one line, no HDR display until it is
    /// chosen again, and the ordinary one it always was in its place, so a Mac with no screen never goes without.
    private func makeHeadlessWithoutHDR(_ why: String) async {
        print(HDRPolicy.displayRefusedLine("Sill's display for this Mac, which has no screen, could not be made as an HDR display (\(why))"))
        hdrDisplayRefused = true
        await ensureHeadlessDisplayIfNeeded()
    }

    /// The rate Sill's headless display should go up to now, else nil (VirtualDesktopSize.raisesHeadlessRate; #561): only
    /// while it is this Mac's one working screen, unlocked and awake. Looked at whenever the Desktop starts, a device's
    /// viewport comes or the Mac's Frame Rate changes.
    private func headlessRaise(wanted: Int) -> Int? {
        guard VirtualDesktopSize.raisesHeadlessRate(headlessHz, wantedFPS: wanted, refused: headlessRefusedHz),
              desktopLife.role == .headless, !lockReading.locked, !displayWatch.asleep, !releasingHeadless, headlessGateAllows() else { return nil }
        if testHeadlessFile != nil { return testVirtualDisplay == nil ? nil : wanted }     // TEST ONLY: the said display
        // At the size and scale it was asked for: one macOS keeps at another (a small one at 1x) is left as it is.
        guard let d = headlessDisplay, d.hasRequestedMode, d.displayID == CGMainDisplayID(), CGDisplayIsActive(d.displayID) != 0 else { return nil }
        return wanted
    }

    /// Between two captures of the Desktop: the display takes the rate in place (VirtualDesktopSize.RateInPlace, as the
    /// Virtual Desktop does), the same display at the same size. It is the Mac's only screen, so one that will not take it
    /// is never removed: it is given its own rate back and asked again once a device connects after the last one left.
    private func raiseHeadlessRate() async {
        guard let to = headlessRaise(wanted: effectiveFPS), let from = headlessHz.map({ Int($0.rounded()) }),
              let said = status.snapshot.sillDisplay else { return }
        let size = VirtualDesktopSize.Size(widthPt: said.widthPt, heightPt: said.heightPt, scale: said.scale)
        let display = headlessDisplay
        var machine = VirtualDesktopSize.RateInPlace(size: size, from: from, to: to, at: CFAbsoluteTimeGetCurrent())
        guard let outcome = await driveRate(&machine, on: display, selects: true) else { return }   // gone meanwhile: its own line said so
        var now = to
        if case .remake(let why, _) = outcome {
            headlessRefusedHz = to
            now = from
            if why != .refused {
                // It took the list and did not come up at it: its own list again, and what it reads then is its rate.
                var back = VirtualDesktopSize.RateInPlace(size: size, from: to, to: from, at: CFAbsoluteTimeGetCurrent())
                _ = await driveRate(&back, on: display, selects: true)
                if let reads = display?.reading?.hz ?? testVirtualDisplay?.readHz(at: CFAbsoluteTimeGetCurrent()), reads > 0 { now = reads }
            }
        }
        guard !shuttingDown, displays.exists(.desktop), headlessDisplay === display else { return }
        headlessHz = Double(now)
        virtualDesktopNow?.hz = now             // a real screen can have come back meanwhile, and it is the Virtual Desktop now
        virtualDesktopNow?.askedHz = now
        status.update { $0.sillDisplay?.hz = now }
        if let line = VirtualDesktopSize.headlessRateLine(machine, outcome: outcome, now: now) { print(line + (display == nil ? " (TEST ONLY: said.)" : "")) }
        if display != nil { await catalog.refreshWindows() }
    }

    /// Drives one change of the rate in place (`followVirtualDesktopRateInPlace`, `raiseHeadlessRate`): applySettings: with
    /// the size it has alone, read back every 20 ms, to its end; nil when the display went meanwhile. `selects`: half a
    /// second in and still at the old rate, macOS is asked for the new mode by name too (public CoreGraphics), as #561 does
    /// for a display that cannot be made again. `display` nil: a test host's said one. `apps`: what an app open on it is told. The main actor.
    private func driveRate(_ machine: inout VirtualDesktopSize.RateInPlace, on display: VirtualDisplay?, selects: Bool, apps: AppsRateListener? = nil) async -> VirtualDesktopSize.RateInPlace.Action? {
        func read() -> (size: VirtualDesktopSize.Size?, hz: Int?, apps: Double?) {
            if let d = display {
                let r = d.reading
                return (r.map { VirtualDesktopSize.Size(widthPt: $0.widthPt, heightPt: $0.heightPt, scale: $0.scale) }, r?.hz, apps?.hz)
            }
            let now = CFAbsoluteTimeGetCurrent()
            return (testVirtualDisplay?.read(at: now), testVirtualDisplay?.readHz(at: now), testVirtualDisplay?.appsHz(at: now))
        }
        var action = machine.first
        var select = selects ? CFAbsoluteTimeGetCurrent() + 0.5 : .infinity
        while !shuttingDown, displays.exists(.desktop), headlessDisplay === display {
            switch action {
            case .apply(let s, let rate):
                let answered: Bool
                if let d = display {
                    answered = (try? d.applyModes([VirtualDisplay.ModeSize(width: s.widthPt, height: s.heightPt)], refreshHz: Double(rate))) ?? false
                } else {
                    answered = testVirtualDisplay?.applyRate(s, hz: rate, at: CFAbsoluteTimeGetCurrent()) ?? false
                }
                let r = read()
                action = machine.applied(answered, reading: r.size, hz: r.hz, apps: r.apps, at: CFAbsoluteTimeGetCurrent())
            case .wait:
                try? await Task.sleep(for: .milliseconds(20))
                if let d = display, CFAbsoluteTimeGetCurrent() >= select {
                    d.selectRequestedMode(refreshHz: Double(machine.to))
                    select = .infinity
                }
                let r = read()
                action = machine.saw(r.size, hz: r.hz, apps: r.apps, at: CFAbsoluteTimeGetCurrent())
            case .done, .remake:
                return action
            }
        }
        return nil
    }

    /// Waits as `Watch.make` says and looks again each time it said to: true when Sill's display is to be made on the
    /// look just taken, false once a real screen works again, the screens sleep (the wake asks again:
    /// `screensWoke`) or the gate closed meanwhile (the last device left, this session off the console). The first
    /// answer is a wait, of a second at least, so the display is never made on the look that first wanted it. Inside
    /// the Desktop's `select`: three seconds at most (`settleCap`).
    private func headlessDisplaySettled() async -> Bool {
        let wanted = CFAbsoluteTimeGetCurrent()
        var waited = false
        while true {
            switch displayWatch.make(wantedSince: wanted, now: CFAbsoluteTimeGetCurrent()) {
            case .no:
                if waited { print("Headless display: a real screen works again; none made.") }
                return false
            case .asleep:
                if !saidWaitsForWake { print(HeadlessDesktopPolicy.waitsForWakeLine); saidWaitsForWake = true }
                return false
            case .make:
                return true
            case .wait(let until):
                let wait = max(0, until - CFAbsoluteTimeGetCurrent())
                if !waited { print("Headless display: no real screen; looking again in \(String(format: "%.1f", wait)) s before making one.") }
                waited = true
                try? await Task.sleep(for: .seconds(wait))
                guard !shuttingDown else { return false }
                lookAtDisplays()
                // A real screen back: the rule's own `.no` next, with its line. Else the gate again (the last device
                // left, this session off the console).
                guard displayWatch.real > 0 || headlessGateAllows() else { return false }
            }
        }
    }

    /// What `needsVirtualDesktop` asks of this host now, from the watch's last look (`screens`: whether a real screen
    /// counts as there; `false` asks what it would say with none; `guardHolds` and `switchOn` likewise, for the lines that
    /// say which keeps it from being made). A test host with SILL_TEST_HEADLESS stands in for a Mac with an AppKit loop,
    /// the private API and Screen Recording: it makes no display, only says so.
    private func headlessGateAllows(screens: Bool? = nil, guardHolds: Bool? = nil, switchOn: Bool? = nil) -> Bool {
        let scripted = testHeadlessFile != nil
        return HeadlessDesktopPolicy.needsVirtualDesktop(
            hasDisplay: screens ?? (displayWatch.real > 0),
            clientCount: catalog.clientCount,
            appKitLoop: appKitLoop || scripted,
            synthetic: synthetic && !scripted,
            apiAvailable: scripted || VirtualDisplay.checkPrivateAPI().isEmpty,
            screenRecording: scripted || CGPreflightScreenCaptureAccess(),  // never a display without it (VirtualStage.prepare's rule)
            onConsole: LockPolicy.makesDesktopDisplay(lockReading),         // locked too (#298); never off console
            guardHolds: guardHolds ?? (displayGuard?.holds ?? false),       // two runs in a row ended making one (#380)
            switchOn: switchOn ?? config.headlessDisplay                    // the person's switch, on by default
        )
    }

    /// Rule 10 of Lock this Mac when the last device leaves, on a Mac with no screen (PrivacyPolicy.WayBack): whether Sill
    /// would make its display for the next device at the lock screen, by the gate above, with the permission that device's
    /// keys need and whether any device is paired. A test host with SILL_TEST_HEADLESS stands in for a Mac as there.
    private func wayBackIn() -> PrivacyPolicy.WayBack {
        let scripted = testHeadlessFile != nil
        return PrivacyPolicy.WayBack(canMake: scripted || (appKitLoop && !synthetic && virtualDesktopAPIProblem == nil),
                                     switchOn: config.headlessDisplay, held: displayGuard?.holds ?? false,
                                     screenRecording: scripted || CGPreflightScreenCaptureAccess(),
                                     accessibility: scripted || AXIsProcessTrusted(),
                                     paired: status.snapshot.remote?.paired.isEmpty == false)
    }

    /// TEST ONLY: a scripted host's displays (SILL_TEST_HEADLESS) by their roles, with the one it said it made; nil on
    /// every other host.
    private var testHeadlessRoles: [DesktopDisplays.Role]? {
        testHeadlessFile.map { path in
            HeadlessDesktopPolicy.testHeadlessList((try? String(contentsOfFile: path, encoding: .utf8)) ?? "").displays
                .map { $0.kind == .standIn ? DesktopDisplays.Role.standIn : .screen } + (testHeadlessMade ? [.sillDesktop] : [])
        }
    }

    /// A device's name as the card has it (its ClientStats), for Sill's display's line; "a device" before it said.
    private func deviceName(id: ObjectIdentifier) -> String {
        status.snapshot.devices.first { $0.id == id }?.name ?? "a device"
    }

    /// The Desktop's rate on the display it streams, judged once that display is known (a look during the awaits can
    /// have moved it to a stop of another rate, or onto Sill's own display just made): the stop's refresh rate, else
    /// Sill's display's while the Desktop is on it (VirtualDesktopSize.refreshHeld); judged at the rate it runs.
    private func holdDesktopRate(onDisplay id: UInt32?) {
        run(at: DesktopDisplays.rate(effectiveFPS, refreshHz: desktopHz(onDisplay: id)))
    }

    /// The refresh rate the Desktop's stream on display `id` is held to: its stop's, else Sill's own display's while the
    /// Desktop is on it (VirtualDesktopSize.refreshHeld).
    private func desktopHz(onDisplay id: UInt32?) -> Double? {
        VirtualDesktopSize.refreshHeld(stop: catalog.desktopCandidates.first { $0.id == id }?.refreshHz, sills: headlessHz,
                                       onSills: desktopOnSills(id))
    }

    /// The pipeline being built runs at `rate`, its links judged at it.
    private func run(at rate: Int) {
        guard rate != fps else { return }
        fps = rate
        judgeLinks(LinkJudge.Quality(bitrate: bitrate, fps: fps, captureScale: Double(captureScale)))
    }

    /// The refresh rate of the display that a stream of `source` shows, as its capture starts: the Desktop's display, the
    /// one a window is staged on (`staged`) or the one it is on; nil for none known (a display that reports none, a locked
    /// Mac's placeholder, the test pattern without a said display). And whether that display is one of Sill's own, the only
    /// ones a slower stream is captured from at every refresh (StreamRate.every; Noah, 2026-12-23).
    private func shownHz(_ source: StreamSource, picture: LockPolicy.Picture, staged: Bool) -> (hz: Double?, sills: Bool) {
        switch source {
        case .desktop:
            guard picture == .display, !synthetic || catalog.testDisplays != nil || testHeadlessMade else { return (nil, false) }
            return (desktopHz(onDisplay: desktopStreamDisplay), desktopOnSills(desktopStreamDisplay))
        case .window(let id):
            return staged ? (stage.displayHz, true) : (windowHz, Self.display(under: id).map { desktopOnSills($0) } ?? false)
        default: return (nil, false)
        }
    }

    /// The refresh rate of the display that holds most of window `id`, read now from the window server.
    private static func displayHz(under id: CGWindowID) -> Double? {
        display(under: id).flatMap { CGDisplayCopyDisplayMode($0) }.flatMap { StreamRate.usable($0.refreshRate) }
    }

    /// The display that holds most of window `id`, or of a `frame` said; nil for one on none.
    private static func display(under id: CGWindowID) -> CGDirectDisplayID? { liveBounds(of: id).flatMap { display(under: $0) } }
    private static func display(under frame: CGRect) -> CGDirectDisplayID? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16), n: UInt32 = 0
        guard CGGetDisplaysWithRect(frame, 16, &ids, &n) == .success else { return nil }
        func share(_ d: CGDirectDisplayID) -> CGFloat { let r = CGDisplayBounds(d).intersection(frame); return r.isNull ? 0 : r.width * r.height }
        return ids.prefix(Int(n)).max { share($0) < share($1) }
    }

    /// Try Again, from Settings › Virtual Display while the guard for #380 holds: Sill makes its displays again, and a
    /// Desktop streaming with no real screen asks for Sill's display at once.
    package func tryDisplaysAgain() {
        guard let displayGuard, displayGuard.holds else { return }
        displayGuard.tryAgain()
        saidGuardHolds = false
        print(DisplayMakeGuard.tryAgainLine)
        status.update { $0.displayMakeHeld = false }
        refreshVirtualDesktop()          // the Virtual Desktop's stop back in the cycle, when its switch is on
        guard active == .desktop, !switching, !shuttingDown else { return }
        Task { @MainActor in
            self.lookAtDisplays()
            guard self.displayWatch.real == 0, self.active == .desktop, !self.switching else { return }
            await self.select(.desktop)
        }
    }

    /// A look at the displays, for the watch (HeadlessDesktopPolicy.Watch): `changed` when macOS said the
    /// configuration changed (its callback, or a TEST ONLY file's change). A look that finds the screens awake after
    /// asleep is their wake (`screensWoke`).
    private func lookAtDisplays(changed: Bool = false) {
        let now = CFAbsoluteTimeGetCurrent()
        if changed { displayWatch.changed(at: now) }
        let seen = displaysNow()
        lastDisplaysSeen = (seen.active, seen.online, seen.lidClosed)
        var newClosing = false
        if lidLooks { newClosing = lidClosing.saw(lidClosed: seen.lidClosed, realScreens: seen.real) }
        if seen.active > 0 { screensSaidAsleep = false; saidAsleepNotGone = false }   // a real display works: awake
        let wasAsleep = displayWatch.asleep
        displayWatch.saw(real: seen.real, list: seen.list, asleep: seen.asleep, at: now)
        if wasAsleep, !displayWatch.asleep { screensWoke() }
        if newClosing { keepPictureThroughLid(.closing) }       // whichever look saw it first (LidLock.Closing)
    }

    /// The real screens as `HeadlessDesktopPolicy.realDisplays` counts them (macOS's stand-in and Sill's own are
    /// none; an asleep one counts), whether the screens sleep (`screensAsleep`: what macOS said, and no real display or
    /// stand-in working), the real ones active and online and the lid, and the whole list (each display's ID, kind and
    /// state). A test host with SILL_TEST_HEADLESS reads its file instead, with the display it said it made as Sill's.
    private func displaysNow() -> (real: Int, list: [String], asleep: Bool, active: Int, online: Int, lidClosed: Bool) {
        if let path = testHeadlessFile {
            let scripted = HeadlessDesktopPolicy.testHeadlessList((try? String(contentsOfFile: path, encoding: .utf8)) ?? "")
            let displays = scripted.displays + (testHeadlessMade ? [HeadlessDesktopPolicy.TestDisplay(kind: .sills, active: true)] : [])
            let real = displays.filter {
                $0.kind == .real && HeadlessDesktopPolicy.countsAsScreen(builtIn: $0.builtIn, lidClosed: scripted.lidClosed,
                                                                         sleepDisabled: scripted.sleepDisabled)
            }
            let active = real.filter(\.active).count
            let working = scripted.displays.filter { $0.active && $0.kind != .sills }.count
            let count = HeadlessDesktopPolicy.realDisplays(active: active, online: real.count, lidClosed: scripted.lidClosed)
            return (count, displays.enumerated().map {
                        "\($0.offset):\($0.element.kind)\($0.element.builtIn ? "-builtin" : ""):\($0.element.active ? "active" : "asleep")"
                    },
                    HeadlessDesktopPolicy.screensAsleep(said: screensSaidAsleep, active: working), active, real.count,
                    scripted.lidClosed)
        }
        let online = WindowCatalog.onlineDisplayIDs()
        let active = WindowCatalog.activeDisplayIDs()
        // By role (WindowCatalog.headlessKind): the stage's display and Sill's own are no screen, and an ID listed
        // online is there now. The Mac's own screen with its lid closed is none either, unless macOS may not sleep
        // (HeadlessDesktopPolicy.countsAsScreen, #517).
        let kind = { (id: UInt32) in HeadlessDesktopPolicy.kind(self.catalog.role(of: id), online: true) }
        let lidClosed = WindowCatalog.lidClosed()
        let sleepDisabled = lidClosed && WindowCatalog.sleepDisabled()
        let real = { (ids: [UInt32]) in
            ids.filter {
                kind($0) == .real && HeadlessDesktopPolicy.countsAsScreen(builtIn: CGDisplayIsBuiltin($0) != 0, lidClosed: lidClosed,
                                                                          sleepDisabled: sleepDisabled)
            }.count
        }
        let working = active.filter { [.real, .standIn].contains(kind($0)) }.count     // the real ones and macOS's stand-in
        let count = HeadlessDesktopPolicy.realDisplays(active: real(active), online: real(online), lidClosed: lidClosed)
        let list = online.map { id in
            "\(id):\(kind(id)):\(active.contains(id) ? "active" : CGDisplayIsAsleep(id) != 0 ? "asleep" : "online")"
        }.sorted()
        return (count, list, HeadlessDesktopPolicy.screensAsleep(said: screensSaidAsleep, active: working), real(active),
                real(online), lidClosed)
    }

    /// A person at a device had activity declared (DisplayWake: a connect, a tap, a key…; a test host's count), which
    /// wakes the screens: if macOS last said they slept, this is their wake, two seconds from now (`Watch.cameBack`),
    /// and a look finds it (`screensWoke`), so Sill's display, which waited for it, is made then if no real screen came
    /// back. Nothing when macOS said nothing: an awake Mac's timings are as before.
    private func personDeclared() {
        keepPictureThroughLid(.tap)          // a tap's wake with the lid closed (LidLock.Closing)
        guard screensSaidAsleep else { return }
        screensSaidAsleep = false
        displayWatch.cameBack(at: CFAbsoluteTimeGetCurrent())
        lookAtDisplays()
    }

    // MARK: Each device's link (docs/remote-bundle-plan.md §6)

    /// The stream's quality as `select` commits it (nil: nothing streams). The devices' links are
    /// judged afresh when it changes (LinkJudge.judgedAfresh: another bitrate, rate or resolution, or
    /// no stream), and keep their judgement through a restart that keeps it, so a device's report,
    /// line and callout neither go nor come back for a window picked or a rotation.
    private func judgeLinks(_ quality: LinkJudge.Quality?) {
        if LinkJudge.judgedAfresh(from: judgedQuality, to: quality) { server.resetLinks() }
        judgedQuality = quality
    }

    /// A device's link changed: behind or stalled becomes its report (the running quality, what was
    /// withheld, the carried rate and what would fit at the running pair and the stream's rate), a
    /// line when the state is new, and the card's row; a report that only moves the carried rate
    /// prints nothing, and changes nothing unless it changes the suggestion; fine clears it, with
    /// "keeping up again" only for a judged recovery, never for a restart's reset. The snapshot
    /// change publishes, and each connection's state carries its own.
    private func linkChanged(_ id: ObjectIdentifier, _ v: LinkJudge.Verdict) {
        guard routes[id] != nil else { return }       // gone meanwhile
        defer { pushFilesContext() }                  // the Mac's files to it go in a smaller window while it is behind
        let device = status.snapshot.devices.first { $0.id == id }
        let who = device?.name ?? device?.endpoint ?? "a device"
        switch v.state {
        case .fine:
            let had = linkReports.removeValue(forKey: id) != nil
            status.update {
                guard let i = $0.devices.firstIndex(where: { $0.id == id }) else { return }
                $0.devices[i].link = nil
            }
            if had, !v.reset { print(LinkJudge.fineLine(device: who)) }
        case .behind, .stalled:
            let behind = v.state == .behind
            let fps = status.snapshot.stream?.fps ?? self.fps
            // Against what the capture runs at: on a 1x display Standard would change nothing.
            let suggestion = LinkJudge.suggestion(carriedKbps: v.carriedKbps, bitrate: bitrate, fps: fps, captureScale: Double(streamPixelScale))
            let report = LinkReport(state: behind ? LinkReport.behind : LinkReport.stalled, withheldPerSecond: v.withheld,
                                    bitrate: bitrate, carriedKbps: v.carriedKbps,
                                    suggestedBitrate: suggestion?.bitrate, suggestedCaptureScale: suggestion?.captureScale)
            let previous = linkReports[id]
            // The same state with the same suggestion (the judge reporting its rate as it moves): the
            // device and the card have nothing new to show, so nothing is published.
            if let previous, previous.state == report.state, previous.suggestedBitrate == report.suggestedBitrate,
               previous.suggestedCaptureScale == report.suggestedCaptureScale { return }
            linkReports[id] = report
            let shown = HostStatusSnapshot.LinkStatus(state: behind ? .behind : .stalled, withheld: v.withheld, bitrate: bitrate,
                                                      carriedKbps: v.carriedKbps, suggestedBitrate: suggestion?.bitrate,
                                                      suggestedCaptureScale: suggestion?.captureScale)
            status.update {
                guard let i = $0.devices.firstIndex(where: { $0.id == id }) else { return }
                $0.devices[i].link = shown
            }
            guard previous?.state != report.state else { return }
            print(behind ? LinkJudge.behindLine(device: who, bitrate: bitrate, withheld: v.withheld, offered: v.offered,
                                                carriedKbps: v.carriedKbps, suggestion: suggestion)
                         : LinkJudge.stalledLine(device: who, waiting: v.waiting))
        }
    }

    // MARK: Client messages

    /// `arrived`: the lock's reading as the network queue read the message (StreamServer.onMessage).
    private func handle(_ message: StreamMessage, from connection: NWConnection, arrived: LockPolicy.Reading) async {
        MainWork.began("a device's message")
        // Input decoded once, for the display's rule and for its case below.
        let input = message.kind == .input ? Wire.decode(InputEvent.self, from: message.payload) : nil
        // An Apple Pencil's message (kind 45), decoded once too: the lock and a revoked device judge it
        // as they do kind 8, by what of it still lets its pen go (PenTablet.stillGoes).
        let pen = message.kind == .pen ? Wire.decode(PenInput.self, from: message.payload)?.checked() : nil
        // A device the Mac no longer serves (`revoked`): only the up of a key or a button it holds down
        // on the Mac still goes, where the pointer is; nothing else of it acts, wakes the display or
        // raises a window. Its connection closes within 0.25 s.
        let sender = ObjectIdentifier(connection)
        if revoked.contains(sender) {
            if let input, injector.releasesWhatItHolds(input, from: sender) {
                deliver(input, in: .null, from: sender)
            } else if let pen, injector.penStillGoes(pen) {
                deliver(pen: pen, in: .null, from: sender)
            } else if message.kind == .input || message.kind == .gesture || message.kind == .pen || message.kind == .touches {
                if message.kind == .touches { titleBarLetsGo(sender); nativeTouch.gone(sender) }      // its fingers are taken back
                Stats.shared.bump("in.revoked")
            }
            return
        }
        // A locked Mac (LockPolicy, docs/locked-mac-plan.md), judged by the more restrictive of the gate's
        // reading as the message arrived and now, so nothing sent while the Mac read locked acts after an
        // unlock: a window picked, an app launched, a window's buttons, a menu fetched or chosen, a gesture
        // and a device's clipboard text are refused; input lands only from whom the reading lets type (a
        // paired session at a locked screen, nobody off console), and from any other only the up of what
        // it holds down, where the pointer is. What the lock refuses wakes nothing either.
        let reading = LockPolicy.restrictive(arrived, lockReading)
        // A device's clipboard decoded once, for the lock and for HostClipboard: an image's is up to 11 MB of
        // JSON (#300's D7: it was decoded three times here, where every device's input is handled).
        let clip = message.kind == .clipboard ? Wire.decode(Clipboard.self, from: message.payload) : nil
        switch lockDecision(message, input: input, clip: clip, pen: pen, from: sender, arrived: arrived) {
        case .take:
            // Darken this Mac's screen (rule 8): a paired device's input taken at the locked screen makes the unlock
            // that follows the device's, so the screen stays dark; an unlock with none is the Mac's own.
            if reading == .screenLocked, input != nil { darken.deviceInputAtLockedScreen(deviceName(connection)) }
        case .letGo:
            if let input { deliver(input, in: .null, from: sender) }
            if let pen { deliver(pen: pen, in: .null, from: sender) }
            return
        case .refuse(let why):
            refusedWhileLocked(why, message, from: connection)
            return
        }
        // A press on a display that reads asleep wakes it and goes no further, nor does its release
        // (DisplayWake.pass, PR #228): a tap on a black picture clicks nothing out of sight. Only input the
        // lock took gets here, so what the lock refuses or lets go is never held back.
        let passed = input.map { event in
            displayWake.pass(event, from: sender, at: CFAbsoluteTimeGetCurrent(),
                             asleep: { pressLandsAsleep(event) })
        }
        // An Apple Pencil's tip (kind 45) likewise: its down there wakes the display and goes no further,
        // nor does its lift, and its stroke between them only moves the pointer: nothing is drawn out of
        // sight (DisplayWake.pass(pen:)). The pointer event it amounts to says where it lands.
        let penEvent = pen.flatMap { PenTablet.pointerEvent(for: $0) }
        let penPassed = pen.map { p in
            displayWake.pass(pen: p, from: sender, at: CFAbsoluteTimeGetCurrent(),
                             asleep: { penEvent.map { pressLandsAsleep($0) } ?? false })
        }
        let waking = passed?.waking == true || penPassed?.waking == true
        if waking { Stats.shared.bump(DisplayWake.heldKey) }
        // Every message goes to DisplayWake, which alone says which of them is a person at the device
        // (a pick never is: the device asks for the Desktop by itself; a Pencil's leave never is either),
        // issue #134; a press held back declares at once; at the lock's reading.
        // A look at one of the keys the Mac does itself (kind 67) is the device's own, sent as its list opens.
        let macKeyAsk = message.kind == .macKey ? MacKeyAsk.read(message.payload) : nil
        if message.kind != .macKey || macKeyAsk.map({ $0.look != true }) == true {
            deviceActive(waking ? .wakingPress : .message(message.kind, input ?? penEvent), connection, reading: reading)
        }
        switch message.kind {
        case .selectSource:
            guard let source = Wire.decode(StreamSource.self, from: message.payload) else { LostInputs.count(.undecodable, from: sender); return }
            // A window picked comes forward on the Mac, which closes a view a gesture opened; the
            // Desktop picked (as a device does before a gesture made over a window) leaves it.
            if case .window = source { gestureChords.forget() }
            // The Desktop asked by this device: Sill's own display, if one is made for it, is this device's size.
            if source == .desktop {
                desktopAsker = ObjectIdentifier(connection)
                // Its Start on the Virtual Desktop: straight there, nothing streaming yet.
                if await startOnVirtualDesktop(ObjectIdentifier(connection)) { return }
            }
            // A pick from the device's switcher, or the device's own request (StreamClient's window
            // list: the Desktop at a connection's start or once the Mac stopped it, and after a move
            // what it watched, the Desktop or a window).
            await handlePick(source, why: .picked(device: deviceName(id: ObjectIdentifier(connection)), fromNothing: active == .none))
        case .nextDisplay:
            // The Desktop button tapped while the Desktop streams (DesktopDisplays). A synthetic host's
            // Desktop is the test pattern, which has stops only under SILL_TEST_DISPLAYS.
            guard !synthetic || catalog.testDisplays != nil else { return }
            switch DesktopDisplays.ask(message.payload) {
            case .next:
                desktopAsker = ObjectIdentifier(connection)
                await nextDesktopDisplay(askedBy: deviceName(connection))
            case .virtualDesktop:
                await showVirtualDesktop(for: ObjectIdentifier(connection))
            case .unknown:
                LostInputs.count(.undecodable, from: sender)        // a stop's name from a later device
            }
        case .windowCommand:
            // The bar's long-press menu: the window's own traffic lights, pressed through
            // Accessibility. The staged window's element is already matched; others are looked up.
            guard let cmd = Wire.decode(WindowCommand.self, from: message.payload) else { LostInputs.count(.undecodable, from: sender); return }
            gestureChords.forget()              // a window's own button: a view a gesture opened is left behind
            let outcome = await press(cmd, askedBy: deviceName(connection))
            print("Window \(cmd.id) \(cmd.action.rawValue): \(outcome.words(for: cmd.action))")
            Stats.shared.bump("win.\(cmd.action.rawValue)")
            await catalog.refreshWindows()      // show the result now, not at the next poll
        case .launchApp:
            guard let req = Wire.decode(LaunchApp.self, from: message.payload) else { LostInputs.count(.undecodable, from: sender); return }
            if await refusesItself(req.bundleID, brings: false, asker: ObjectIdentifier(connection)) { return }
            // Open Apps on the Virtual Desktop: there, and nothing picked (VirtualDesktopApps.route), for a device without
            // Bring Windows to the Desktop alone (DesktopBring.launchRoute); else as before.
            if await launchOnVirtualDesktop(req.bundleID, asker: ObjectIdentifier(connection)) { return }
            launchAsBefore(req.bundleID)
        case .bringToDesktop:
            // Bring Windows to the Desktop (DesktopBring): a thumbnail's window or an app's, to the Desktop this device shows.
            guard let req = Wire.decode(BringToDesktop.self, from: message.payload)?.checked() else { LostInputs.count(.undecodable, from: sender); return }
            if let app = req.app, await refusesItself(app, brings: true, asker: ObjectIdentifier(connection)) { return }
            await bringToDesktop(req, asker: ObjectIdentifier(connection))
        case .input:
            // It does not decode, or a release held back.
            guard let event = passed?.event else { LostInputs.count(input == nil ? .undecodable : .heldRelease, from: sender); return }
            cursorShapes.used()
            let device = ObjectIdentifier(connection)
            guard let rect = currentSourceRect() else {
                // Nothing streams (between sources, or the stream stopped: the window closed under a
                // drag): input has nowhere to land. The up of a key or a button the Mac has down still
                // goes (DroppedInput), a button's where the pointer is (`.null`), so no modifier this
                // device pressed stays down to make a later click a ⌘-click, and no button to make
                // every later move a drag. A held key no longer repeats (KeyRepeat).
                injector.stopRepeating()
                guard injector.isUpOfSomethingDown(event) else {
                    LostInputs.count(.noPlace, from: device, person: Self.isAnAct(event))
                    return
                }
                deliver(event, in: .null, from: device)
                return
            }
            // A click, a key or text may close a view a gesture opened; a move or a scroll does not.
            gestureChords.input(Self.gestureInput(event))
            // A synthetic host acts on nothing: it posts no event (InputInjector.dryRun), so it
            // activates and raises nothing either.
            if !synthetic { raiseIfInteracting(event, from: device) }
            if nativeTouchAsking.contains(device), case .pointer(.leftDown, _, _) = event { Stats.shared.bump("touch.asPointer") }
            if landsElsewhere(), !injector.isUpOfSomethingDown(event) {
                LostInputs.count(.away, from: device, person: Self.isAnAct(event))
                return
            }
            notePress(event, from: device)
            deliver(event, in: rect, from: device)
            textFocusInput(event, in: rect, from: device)
            desktopInputMayActivate(event)
        case .pen:
            // An Apple Pencil as a pen (docs/pencil-pressure-plan.md §4.3): the mouse events of kind
            // 8 with a tablet pen's pressure and tilt, so it goes through kind 8's rules as the
            // pointer event it amounts to (PenTablet.pointerEvent): a down closes a gesture's view
            // and brings the window forward, as a click does.
            // It does not decode, or a lift held back.
            guard let pen = penPassed?.input else { LostInputs.count(pen == nil ? .undecodable : .heldRelease, from: sender); return }
            let device = ObjectIdentifier(connection)
            guard let rect = currentSourceRect() else {
                // Nowhere to land: the up of a button the Mac has down still goes, where the pointer
                // is, and the pen's leave (PenTablet.stillGoes), as kind 8's ups do above.
                guard injector.penStillGoes(pen) else {
                    LostInputs.count(.noPlace, from: device, person: pen.phase == PenInput.down)
                    return
                }
                deliver(pen: pen, in: .null, from: device)
                return
            }
            let event = PenTablet.pointerEvent(for: pen)
            if let event {
                gestureChords.input(Self.gestureInput(event))
                if !synthetic { raiseIfInteracting(event, from: device) }
            }
            if landsElsewhere(), !injector.penStillGoes(pen) {
                LostInputs.count(.away, from: device, person: pen.phase == PenInput.down)
                return
            }
            if let event { notePress(event, from: device) }
            deliver(pen: pen, in: rect, from: device)
            if let event { textFocusInput(event, in: rect, from: device); desktopInputMayActivate(event) }
        case .touches:
            guard let frame = Wire.decode(TouchFrame.self, from: message.payload)?.checked() else { LostInputs.count(.touchSkipped, from: sender); return }
            tookTouches(frame, from: connection, reading: reading)
        case .gesture:
            // A three- or four-finger gesture (docs/trackpad-gestures-plan.md §7.4), which the Mac
            // turns into its own shortcut. At most `gesturesPerSecond` a second per connection: a
            // stroke makes one, so more is a runaway or hostile client.
            guard let gesture = Wire.decode(TrackpadGesture.self, from: message.payload) else { LostInputs.count(.undecodable, from: sender); return }
            let id = ObjectIdentifier(connection)
            let now = CFAbsoluteTimeGetCurrent()
            var recent = (gestureArrivals[id] ?? []).filter { now - $0 < 1 }
            guard recent.count < Self.gesturesPerSecond else {
                gestureArrivals[id] = recent
                gestureDrops.count("gestures")
                LostInputs.count(.gestureTooMany, from: id)
                return
            }
            recent.append(now)
            gestureArrivals[id] = recent
            queueGesture(gesture, from: deviceName(connection), id: id)
        case .unlockTyping:
            handleUnlock(message, from: connection)
        case .keyframeRequest:
            // A device's picture was interrupted (its display layer failed, or iOS stopped it while
            // Sill was away) and waits for a keyframe, which a still window never sends. The encoder
            // makes one from the next repaint, or encodes a still window's last frame again
            // (HEVCEncoder.requestKeyframe); every device gets it, as when a device joins. Never a
            // restart or a pick: nothing else streams again and no window comes forward.
            let id = ObjectIdentifier(connection)
            let now = CFAbsoluteTimeGetCurrent()
            if let last = keyframeRequestAt[id], now >= last, now - last < Self.keyframeRequestSpacing {
                keyframeRequestDrops.count("keyframes")
                return
            }
            keyframeRequestAt[id] = now
            if keyframeRequestsToIgnore > 0 {      // TEST ONLY: SILL_TEST_KEYFRAME_IGNORE
                keyframeRequestsToIgnore -= 1
                print("Test keyframes: ignored a keyframe request from \(deviceName(connection)) (\(keyframeRequestsToIgnore) more to ignore).")
                return
            }
            guard active != .none, let encoder else { return }     // nothing streams: the next stream starts with one
            print("Keyframe for \(deviceName(connection)): its picture was interrupted.")
            encoder.requestKeyframe()
        case .viewport:
            // A device's panel and text scale. One outside what a host takes (ViewportBounds), or a
            // payload that does not decode, is refused whole, with a line: the last viewport stands and
            // nothing of the message is taken, its rate neither. Until 2026-10-29 a side of 1e300 points
            // reached the window's fit and the virtual display's window size, whose lines trapped in
            // Int(), and the host died with every device's session (security scan, finding 4).
            guard let v = Wire.decode(Viewport.self, from: message.payload) else {
                refuseViewport("it does not decode as a viewport", from: connection)
                return
            }
            if let why = ViewportBounds.refusal(v) {
                refuseViewport(why, from: connection)
                return
            }
            let id = ObjectIdentifier(connection)
            // Aa set to Off by the device that had fitted a window: the windows Sill sized go back to
            // their own frames now, as when they stop streaming, not at the end of the session (#179).
            // Per connection: another device's viewport without a scale ends nobody's fit.
            let previousScale = fitScales[id]
            fitScales[id] = v.scale
            var restored = false
            if TextScale.endsFit(from: previousScale, to: v.scale) {
                Stats.shared.bump("win.fitOff")
                restored = restoreFits(keeping: nil)
            }
            let panelChanged = viewport.map {
                abs($0.width - v.width) > 2 || abs($0.height - v.height) > 2
            } ?? true
            viewport = v
            let before = viewports[id]
            viewports[id] = v; newestViewport = id      // Sill's own display is sized to a device's (VirtualDesktopSize)
            virtualDesktopViewport(v, before: before, from: id)   // the Virtual Desktop follows its matched device's space (rule A)
            clientFPS[id] = v.fps ?? 60
            // The flip its connection made waited for this, its rate (`flipAwaits`): the restart the
            // rate needs takes the flip too, and the flip alone restarts once when the rate needs none.
            let flipWaited = flipWait == id
            if flipWaited { flipWait = nil }
            if switching {
                viewportArrivedWhileSwitching = true
                viewportSizeChangedWhileSwitching = viewportSizeChangedWhileSwitching || panelChanged
                return
            }
            // The streamed window went back to its own size: the stream restarts at it now, as after a
            // fit (`applyViewportToActiveWindow`), not at the catalog's next look up to 2 s later.
            if restored { await catalog.refreshWindows() }
            await applyViewportToActiveWindow(retryStage: panelChanged)
            if flipWaited { await applyPending() }
        case .pairingWanted:
            // "Show your pairing code" (Pair This iPad…): only from a device near the Mac (the home
            // door, from loopback, this network or peer-to-peer Wi-Fi), once per 30 s per connection.
            // At a TLS home door only from an unpaired session (Require pairing off), which goes
            // through the ask rule; a paired session's is ignored.
            let id = ObjectIdentifier(connection)
            guard let remote, case .home(let origin, let peer)? = routes[id], [.loopback, .lan, .direct].contains(origin) else { return }
            if server.homeTLS, peer.map({ remote.isPaired($0.fingerprint) }) ?? true { return }
            let now = CFAbsoluteTimeGetCurrent()
            if let last = lastPairingWanted[id], now - last < 30 { return }
            lastPairingWanted[id] = now
            var session: (fingerprint: Data, source: String, display: String, from: String, fromThisMac: Bool)?
            if server.homeTLS, let peer, let s = Door.source(of: connection) {
                let thisMac = DoorPolicy.isFromThisMac(source: s.bytes, ownAddresses: InterfaceSnapshot.ownAddresses())
                let source: String
                if case .hostPort(let host, _) = connection.endpoint { source = StreamServer.addressText(host).text } else { source = s.display }
                session = (peer.fingerprint, source, s.display,
                           origin == .direct ? String(localized: "nearby") : (thisMac || origin == .loopback ? String(localized: "on this Mac") : String(localized: "on this network")), thisMac)
            }
            remote.pairingWanted(by: deviceName(connection), session: session)
        case .changeSettings:
            // A device's settings control. No `await` in this case: the answer leaves in request
            // order, per device and across devices, and before any restart (setTarget schedules the
            // pipeline work). Malformed JSON has no token to answer, so it gets nothing.
            guard let change = Wire.decode(HostSettingsChange.self, from: message.payload) else { return }
            let who = deviceName(connection)
            // At most `settingsPerSecond` changes a second per connection: a panel's control sends
            // one per tap, so more is a runaway or hostile client, and each could cost a restart.
            // The excess applies nothing and is answered with the state as it stands, so the
            // device's ledger still hears back.
            let id = ObjectIdentifier(connection)
            let now = CFAbsoluteTimeGetCurrent()
            var recent = (settingsArrivals[id] ?? []).filter { now - $0 < 1 }
            if recent.count >= Self.settingsPerSecond {
                settingsArrivals[id] = recent
                if now - (settingsIgnoredLineAt[id] ?? 0) >= 1 {
                    settingsIgnoredLineAt[id] = now
                    print("Settings from \(who) ignored: more than \(Self.settingsPerSecond) changes a second.")
                }
                server.send(settingsMessage(settingsState(for: id, answering: change.token)), to: connection)
                return
            }
            recent.append(now)
            settingsArrivals[id] = recent
            // A connection whose route is not known (never: it is set before any message is
            // handled) counts as remote and unpaired, so nothing it sends can widen exposure. Paired:
            // its key on the trust list as the Mac's status has it now (`sessionPaired`).
            // The Virtual Desktop: an "on" only while this Mac can make it now (VirtualDesktopWords.note: the private API, the
            // AppKit loop, Screen Recording, the console, the guard for #380), from a paired session alone.
            refreshVirtualDesktop()
            // What a new person picked before any Mac (SetupCarry): only where nobody chose here, judged again now.
            let first = change.firstSetup == true
            let (wanted, kept) = SetupCarry.taken(change, unchosen: unchosenNow())
            if !kept.isEmpty { print("Settings from \(who): its first setup’s \(kept.map(SetupCarry.logName).joined(separator: ", ")) not taken: chosen here already.") }
            let (ok, refused) = DeviceSettings.accepted(wanted, virtualDisplayAvailable: appKitLoop,
                                                        virtualDesktopAvailable: status.snapshot.virtualDesktop.available,
                                                        hdrAvailable: hdrMacCan,
                                                        fromRemote: routes[id].map { $0.isRemote } ?? true,
                                                        paired: sessionPaired(id))
            if !refused.isEmpty { print("Settings from \(who) refused: \(refused.joined(separator: ", "))") }
            if !ok.isEmpty, !shuttingDown {
                let before = target
                // A device away from home sets the away quality, never the home one (§5.1).
                let away = routes[id]?.isAway ?? false
                // The Virtual Desktop turned on from this device: shown to it at once, once its switch is taken (open
                // decision 12 (a), `virtualDesktopSwitched`).
                if ok.virtualDesktop == true, !before.virtualDesktop, SetupCarry.shows(firstSetup: first, others: connections.count - 1) { showVirtualDesktopTo = id }
                if let v = ok.virtualDesktop {
                    testUnchosen?.remove(SetupCarry.virtualDesktop)
                    if first, v == before.virtualDesktop { print("Settings from \(who): virtual desktop \(v ? "on" : "off"), as it was (its first setup)") }
                }
                // The app: the hook assigns its settings, whose didSet has already set the target
                // (this call then finds it equal). The CLI: the change lands on the target.
                setTarget(onDeviceSettingsChange?(ok, away) ?? (away ? before.applyingAway(ok) : before.applying(ok)))
                if target != before { print("Settings from \(who): " + before.changes(to: target) + (first ? " (its first setup)" : "")) }
                if first { publishSettings() }      // chosen now, on or off: every device hears it
            }
            // Exactly one answer, to this device alone: the settings as they now stand, so a
            // refused or ignored field goes back to the Mac's value on the device.
            server.send(settingsMessage(settingsState(for: id, answering: change.token)), to: connection)
        case .fetchMenu:
            // The Mac's menus (MenuMirror): no `await` here either; the mirror schedules its reads
            // and answers this device alone. JSON that does not decode has no token to answer.
            guard let r = Wire.decode(FetchMenu.self, from: message.payload) else { return }
            menus.fetch(r, from: connection, who: deviceName(connection))
        case .clipboard:
            // The clipboard (HostClipboard): a subscription, a device's text or image, or its stop. No
            // `await`: it reads and writes the pasteboard at once, and says nothing per copy. A text or an
            // image that came while this Mac read locked was refused above (LockPolicy.clipboardRequest);
            // one the gate turned locked since, HostClipboard drops itself (its own look at the gate), said
            // here, a line a minute at most.
            if !clipboard.received(clip, from: connection, who: deviceName(connection), away: routes[sender]?.isAway ?? false) {
                refusedWhileLocked(.clipboard, message, from: connection)
            }
        case .pressMenuItem:
            guard let r = Wire.decode(PressMenuItem.self, from: message.payload) else { LostInputs.count(.undecodable, from: sender); return }
            // One of the Mac's menu items chosen from a device acts as a click on it would, and may
            // bring a window forward: a view a gesture opened is left behind, as after a click.
            gestureChords.forget()
            menus.press(r, from: connection, who: deviceName(connection))
        case .dictatedBreak:
            // A device's Dictated Line Breaks (kind 56, DictatedBreaks.swift): an ask after a ⇧Return it sent,
            // or a correction across one, typed only in the field it is for (LineBreakField).
            guard let b = Wire.decode(DictatedBreak.self, from: message.payload) else { LostInputs.count(.undecodable, from: sender); return }
            dictatedBreak(b, from: connection)
        case .appDates:
            // A device's Apps list, open and sorted by Last Used or Last Updated (kind 63, AppDatesHub): read now, off this
            // actor, and sent to that device alone. Nothing while locked, as the app list (the gate withholds one under way).
            guard let ask = AppDatesAsk.read(message.payload), !lockReading.locked, !arrived.locked else { return }
            appDates.asked(ask.of, by: sender, places: catalog.installedPaths,
                           front: appKitLoop ? NSWorkspace.shared.frontmostApplication.flatMap { WindowCatalog.used($0) ?? $0.bundleIdentifier } : nil) { [weak self] dates in
                self?.server.send(StreamMessage(kind: .appDates, timestamp: Date().timeIntervalSince1970, isKeyframe: false,
                                                payload: Wire.encode(dates)), to: connection)
            }
        case .macKey:
            // A key of a device's key row that this Mac does itself (kind 67, MacKeyHub): judged and done there, in turn.
            guard let ask = macKeyAsk else { LostInputs.count(.undecodable, from: sender); return }
            macKeys.asked(ask, by: sender, name: deviceName(connection), at: CFAbsoluteTimeGetCurrent())
        default:
            // A kind this Sill does not know, which a newer device sends only where an older Mac skips it unharmed.
            if message.kind == .unknown { LostInputs.count(.unknownKind, from: sender) }
        }
    }

    /// Kind 56 from a device (DictatedBreaks.swift, LineBreakField). An ask: whether the field its ⇧Return went
    /// to takes it as a new line, read now; not while input is held back (that ⇧Return is not posted yet) and
    /// never on a synthetic host, which reads nothing of this Mac: then no. A guarded edit: typed, in order with
    /// kind 8's input, only while the field it is for has the keyboard and takes ⇧Return as a new line; else
    /// none of it, and the device is told so (`dropped`), which forgets what it typed.
    private func dictatedBreak(_ b: DictatedBreak, from connection: NWConnection) {
        if b.isChecked { return checkedCorrection(b, from: connection) }
        let holding = !heldInput.isEmpty || CFAbsoluteTimeGetCurrent() < holdUntil
        let read = synthetic || holding ? nil : focusedField.read()
        let reply: DictatedBreak
        if let ask = b.ask {
            reply = DictatedBreak(answer: ask, field: LineBreakField.answer(read))
        } else if let field = b.field, b.answer == nil, b.dropped == nil {
            if b.isEdit, LineBreakField.types(edit: field, read: read), let rect = currentSourceRect() {
                let device = ObjectIdentifier(connection)
                for event in b.events { deliver(event, in: rect, from: device) }
                return
            }
            Stats.shared.bump("in.dictated.dropped")
            reply = DictatedBreak(dropped: field)
        } else {
            LostInputs.count(.undecodable, from: ObjectIdentifier(connection))
            return
        }
        server.send(StreamMessage(kind: .dictatedBreak, timestamp: Date().timeIntervalSince1970, isKeyframe: false,
                                  payload: Wire.encode(reply)), to: connection)
    }

    /// A checked correction (`DictatedBreak.after`): the device's own keyboard mended a word it typed, or a word was picked there
    /// (Word Suggestions). What stands before the cursor is looked at off this actor (TextFocusWatcher.check), while all other
    /// input waits behind it as for an activation (`heldInput`), so nothing the person types next goes in between; it waits its
    /// own turn behind what is held, another of its kind too. Typed only where it matches; else what they pressed with it goes
    /// alone, and the device is told. Nowhere to land: dropped.
    private func checkedCorrection(_ b: DictatedBreak, from connection: NWConnection) {
        guard currentSourceRect() != nil else { return dropChecked(connection) }
        // As for typed text: the streamed window's app comes to the front first, so that it is looked at, and nothing is
        // typed into another.
        if !synthetic { raiseIfInteracting(.text(""), from: ObjectIdentifier(connection)) }
        if landsElsewhere() { LostInputs.count(.away, from: ObjectIdentifier(connection)); return dropChecked(connection) }
        if !heldInput.isEmpty || CFAbsoluteTimeGetCurrent() < holdUntil { heldInput.append(.checked(b, connection)); return }
        lookThenType(b, from: connection)
    }

    /// Nothing is held now, and all that comes is until the look is over.
    private func lookThenType(_ b: DictatedBreak, from connection: NWConnection) {
        guard let rect = currentSourceRect() else { return dropChecked(connection) }
        let device = ObjectIdentifier(connection)
        let until = CFAbsoluteTimeGetCurrent() + CaretCheck.hold, release = heldReleases
        holdUntil = until
        textFocus.check(after: b.after ?? "", blind: b.blind == true) { [weak self] verdict in
            guard let self else { return }
            let matches = verdict == .matches || verdict == .completed
            // What waited behind it went meanwhile (an activation let it go, another source came): it may have moved the
            // cursor, so this goes nowhere.
            guard self.heldReleases == release else { return self.dropChecked(connection) }
            guard !self.lockReading.locked, !self.gone(device) else {
                self.releaseHeldInput()
                return self.dropChecked(connection)
            }
            for event in b.checkedEvents(matches: matches, completed: verdict == .completed) {
                self.inject(event, in: rect, from: device)
            }
            // A longer hold came meanwhile (an activation): it lets go of the rest itself.
            if self.holdUntil <= until { self.releaseHeldInput() }
            if !matches { self.dropChecked(connection) }
        }
    }

    private func dropChecked(_ connection: NWConnection) {
        Stats.shared.bump("in.correction.dropped")
        server.send(StreamMessage(kind: .dictatedBreak, timestamp: Date().timeIntervalSince1970, isKeyframe: false,
                                  payload: Wire.encode(DictatedBreak(dropped: DictatedBreak.checkedDropped))), to: connection)
    }

    /// A device's session connected, or it sent a message: DisplayWake says whether someone is using
    /// the Mac from it, as a key press on it would say (issue #134), and whether this one declares it;
    /// DisplayActivity makes the call on its own queue and says "Woke the display for …" only when the
    /// display read asleep before and on half a second later. A test host counts `disp.wakeDry` and
    /// touches nothing. A locked Mac (LockPolicy.allowed, at `reading`, by default the gate's now): off
    /// console nothing is declared (the console and its display are another user's); at a locked screen a
    /// session's start declares nothing (none of the screen streams), a person's activity a paired
    /// session's taken input brought still does, as the Mac's own keyboard would.
    private func deviceActive(_ event: DisplayWake.Event, _ connection: NWConnection, reading: LockPolicy.Reading? = nil) {
        let allowed = LockPolicy.allowed(reading ?? lockReading, offConsoleView: lockGate.offConsoleView)
        if case .connect = event { guard allowed.wakeOnConnect else { return } } else { guard allowed.wakeOnActivity else { return } }
        switch displayWake.decide(event, at: CFAbsoluteTimeGetCurrent()) {
        case .nothing: break
        case .count:
            Stats.shared.bump(DisplayWake.dryKey)
            // TEST ONLY (SILL_TEST_PRIVACY_LOG): stamped beside the dry curtain's line, so rule 5's order shows.
            if case .connect = event { darken.testLog("\(DisplayWake.dryKey) for \(deviceName(connection))") }
            personDeclared()
        // The line reads the display the devices are shown: the Desktop's stop, else the main display.
        case .declare(let activity):
            displayActivity.declare(for: deviceName(connection), activity,
                                    display: active == .desktop && !placeholderStreams ? desktopStreamDisplay : nil)
            personDeclared()
        }
    }

    /// Whether the display a device's press lands on reads asleep (DisplayWake.pass asks only for a
    /// press): the display under the press in the streamed source, the virtual display when a window
    /// is staged there, as CoreGraphics reads it; the main display when nothing streams or the press
    /// lands on no display. A test host never reads a display: its test pattern never sleeps, but
    /// under SILL_TEST_DISPLAY_ASLEEP while that file exists.
    private func pressLandsAsleep(_ event: InputEvent) -> Bool {
        if synthetic { return testDisplayAsleepFile.map { FileManager.default.fileExists(atPath: $0) } ?? false }
        guard case .pointer(_, let x, let y) = event, let rect = currentSourceRect(), !rect.isNull else {
            return CGDisplayIsAsleep(CGMainDisplayID()) != 0
        }
        var display = CGDirectDisplayID(0)
        var count: UInt32 = 0
        let point = InputLanding.point(x: x, y: y, in: rect, displayScale: nil)
        guard CGGetDisplaysWithPoint(point, 1, &display, &count) == .success, count == 1 else {
            return CGDisplayIsAsleep(CGMainDisplayID()) != 0
        }
        return CGDisplayIsAsleep(display) != 0
    }

    /// Parameter sets went out at `time` (the encoder's callback, hopped here). A stream's first, and
    /// any that differ from the last, are a new frame size for the devices, which move their own
    /// pointer to its middle as they arrive (DisplayWake.recentre).
    private func parameterSetsSent(_ sets: Data, at time: CFAbsoluteTime) {
        guard sets != lastParameterSets else { return }
        lastParameterSets = sets
        displayWake.streamChanged(at: time)
    }

    // MARK: A locked Mac (LockPolicy; docs/locked-mac-plan.md)
    //
    // While this Mac's screen is locked, or another user, the login window or nobody is on its console,
    // the devices see none of it: a placeholder (a black still, no capture) streams in place of the
    // Desktop, and nothing else of the Mac goes out; a paired device types at a locked screen, nobody at
    // a Mac off console. SessionLock reads the witnesses on its own queue and sets the gate the moment
    // one says locked: the server withholds by it from then on, and every decision here reads it then
    // (`lockReading`). `lockChanged` follows each change: what the devices are shown, and the stream.
    // Unlocked, nothing here prints or changes anything.

    /// The gate's reading now (SessionLock's, set on its own queue).
    private var lockReading: LockPolicy.Reading { lockGate.reading }
    /// What the lock lets the devices see and do now: the gate's reading with the off-console view, the Mac's
    /// switch Show this account while another user is on the screen (LockPolicy.allowed; docs/off-console-plan.md).
    private var lockAllowed: LockPolicy.Allowed { lockGate.allowed }

    /// The gate changed (SessionLock.onChange, hopped here): what the devices are shown follows the reading
    /// as it is now, once per change however many came meanwhile. SessionLock printed its line already.
    /// Locked: the window list without windows, no thumbnail, icon or installed app, no menus' app, no
    /// sound, the clipboard paused, no pointer or cursor shape, and the placeholder in place of what
    /// streamed (`enforceLock`), whose window is remembered; unlocked (after the settle), the catalog
    /// looked at again and what streamed back (`afterUnlock`).
    private func lockChanged() async {
        MainWork.began("a change of this Mac's lock")
        // A lock Sill asked for (Lock this Mac when the last device leaves) is confirmed by the reading's change.
        privacy.readingChanged()
        // Darken this Mac's screen: a lock, the device's unlock or the Mac's own (taken back, rule 8).
        darken.readingChanged()
        let now = lockReading
        guard lockGate.established else { return }
        // A question about a device on the cable waits for the unlock (CableAsk).
        remote?.lockChanged()
        // A device's microphone is refused at any lock (LockPolicy); the receiver hears every reading.
        microphone?.setUnlocked(now == .unlocked)
        // A device's camera is refused at any lock (LockPolicy); the receiver hears every reading.
        camera?.setUnlocked(now == .unlocked)
        let was = lockActedOn, wasView = lockActedView
        let view = lockGate.offConsoleView
        lockActedOn = now
        lockActedView = view
        // Back on the console, or unlocked: the displays this session sees may still be changing (Noah's test of
        // 2026-11-12: back from a fast user switch, macOS's stand-in alone for about a second), and Sill's display
        // waits for them (HeadlessDesktopPolicy.Watch). Either needs the screens awake, so a wake macOS did not say
        // (screensDidWake) holds Sill's display back no longer.
        if let was, was != now, was == .offConsole || now == .unlocked {
            displayWatch.cameBack(at: CFAbsoluteTimeGetCurrent())
            screensSaidAsleep = false
        }
        // Changes coalesce (a lock and an unlock both before this ran): it acts on the reading as it is,
        // and also when nothing changed but what streams or was listed does not fit it: a select that
        // finished while the gate read locked (the placeholder) or unlocked (a window, the display) in
        // between, or a locked list sent meanwhile (LockPolicy.reconciles).
        let streams: LockPolicy.Streams = placeholderStreams ? .placeholder : Self.isWindow(active) ? .window
            : active == .desktop ? .display : .nothing
        guard now != was || view != wasView
              || LockPolicy.reconciles(now, streams: streams, lockedListSent: lockedListSent, offConsoleView: view) else { return }
        let allowed = LockPolicy.allowed(now, offConsoleView: view)
        let catalogWithheld = catalog.locked
        catalog.locked = !allowed.windows
        // Locked, or another user on the screen: the Desktop's one stop is the main display, whose lock
        // screen takes the password (DesktopDisplays); the stop a device chose comes back after the unlock.
        // A Desktop on another display moves now (`followDesktopDisplay`, from the catalog's change).
        catalog.mainOnly = now.locked
        status.update { $0.offConsoleView = view }      // the card's subtitle
        clipboard.setLocked(!allowed.clipboard)
        cursorShapes.running = active != .none && allowed.pointer
        textFocusFollow()
        pointer.setGeometry(pointerGeometry(), fps: fps)     // nothing of the pointer read while locked
        if now.locked {
            pendingLaunch = nil              // a launch asked for before the lock picks nothing now
            _ = desktopLaunches.clear()      // nor moves a window onto the Virtual Desktop, or to the Desktop
            bringFills = [:]
            showOpenedHidden()
            injector.stopRepeating()         // a held key repeats no more
            files.stopAll(.locked, tellPeer: true)   // every transfer, its partial files deleted
        }
        publishFileTargets(share: filesContext?.share ?? false)   // Sill's menu offers no files while locked
        pushPadContext()                     // players let go while locked, removed off console (PadHub)
        // Off console (another user, or the login window, on the screen): Sill's own Desktop display goes at once
        // (LockPolicy.makesDesktopDisplay: never off console).
        if now == .offConsole, hasHeadlessDisplay {
            await removeHeadlessAtOnce(line: "Headless display: this session is off the console; removed Sill's display (it would be the displays of the user on the screen).") {
                self.lockReading == .offConsole
            }
        }
        // The Virtual Desktop (VirtualDesktopLife): kept while locked until the unlock, removed at once off console; its stop
        // and whether it can be made follow the reading.
        if !now.locked { saidVirtualDesktopKept = false }
        refreshVirtualDesktop()
        lookAtVirtualDesktop()
        lookAtWaitingStage()                 // a display that waits, empty, for a pick goes at any lock (StageWait)
        // The closed lid's lock: a lock by anyone spends the closing, so the unlock that follows stands (LidLock).
        lookAtLid()
        // Unlocked: a lid opened to type the password changed no display (its screen stayed online), so Sill's display
        // for a Mac with no screen is looked at again here, not only at the next display change (Noah's try of
        // 2026-12-15: unlocked 21:49:55, released only at a window's pick 21:50:14).
        if !now.locked {
            lookAtDisplays()
            arrangeMain()
            releaseHeadlessDisplayIfDone()
        }
        menuTargetChanged()                  // no app's menus while locked, the source's again after
        // And no sound; after an unlock it comes once the picture has been asked for (`afterUnlock`).
        if now.locked { soundWaitsForPicture = false } else if LockPolicy.pictureFirst(now, was: was) { soundWaitsForPicture = true }
        audioFollow()
        broadcastList()                      // the windows go now; they come back once looked at
        // The off-console view began after a lock (the switch on while off console, or the console's witness
        // after a note): what the lock withheld of the icons and the installed apps goes now; the catalog takes
        // every thumbnail again by itself.
        if now.locked, catalogWithheld, !catalog.locked { sendWithheldAppsAndIcons() }
        if now.locked {
            restore.lockBegan(active: active)    // a window streaming now is what comes back
            await enforceLock()
        } else if was != nil || catalog.clientCount > 0 {
            await afterUnlock()
        }
    }

    /// The gate's `lockSeen` changed while the reading stayed a locked one (macOS did not answer, then a witness said
    /// locked, or all said unlocked): the list again, with the Unlock a device may offer or without it. Nothing else follows
    /// it; a change of the reading sends its own list (`lockChanged`).
    private func lockSeenChanged() {
        guard lockReading == .screenLocked, lockedListSent, lockSeenSent != lockGate.lockSeen else { return }
        broadcastList()
    }

    /// Locked: no picture of this Mac streams. A window gives way (it goes home: the stage's way on the
    /// virtual display, WindowRestore's in regular mode), and so does the display unless it may stream at
    /// this reading (`LockPolicy.lockScreenStreams`), to the placeholder: `select`'s Desktop makes it while
    /// locked, and its keyframe replaces every device's last picture, older devices' too. With a device
    /// connected and nothing streaming, the placeholder too. A switch under way calls this again at its end.
    private func enforceLock() async {
        // With no device left, the client count's own select(.none) stops the stream instead.
        guard lockReading.locked, !switching, catalog.clientCount > 0 else { return }
        let allowed = lockAllowed
        // The off-console view (docs/off-console-plan.md): a window streams on, never from Sill's virtual display,
        // which would join the other user's displays: a staged one is restarted where it is (`select`).
        if Self.isWindow(active), allowed.windows {
            if virtualDisplay, stage.isStaged, !allowed.virtualDisplay { await select(active) }
            return
        }
        // The Desktop already as this reading has it (the placeholder, or the display where it may stream:
        // a locked screen with `LockPolicy.lockScreenStreams`); else the Desktop again, so another user
        // taking the console turns the display into the placeholder, and this session back on it, locked,
        // turns the placeholder into the lock screen.
        // The display only on the main display (DesktopDisplays: `mainOnly`), whatever stop was chosen.
        if active == .desktop, placeholderStreams != allowed.display, placeholderStreams || desktopOnItsStop { return }
        await select(.desktop, why: .locked)
    }

    /// The Desktop's capture runs on the stop the catalog shows (a test host's test pattern without
    /// SILL_TEST_DISPLAYS has none, and is on it).
    private var desktopOnItsStop: Bool {
        if synthetic, catalog.testDisplays == nil { return true }
        return desktopStreamDisplay == catalog.desktopDisplayID
    }

    /// A switch to a window found this Mac locked just before the window would be staged or its pipeline
    /// started: no frame of the window goes out, no virtual display is made. Nothing streams for a moment,
    /// the window goes home (the stage's way here, WindowRestore's in `select`'s defer), the placeholder
    /// follows at once, and the window is what comes back after the unlock (unless no device is left, as
    /// `LockPolicy.Restore.devicesLeft` says). The caller returns from `select`.
    private func lockedMidSwitch(_ source: StreamSource) async {
        if catalog.clientCount > 0 { _ = restore.select(source, active: active, pick: false, reading: lockReading) }
        if virtualDisplay { await stage.releaseHome() }
        nextSourceWhy = .locked
        active = .none
        placeholderStreams = false
        broadcastList()
        Task { @MainActor in
            guard self.catalog.clientCount > 0 else { return }   // nobody left to stream the placeholder to
            await self.select(.desktop, why: .locked)
        }
    }

    /// Unlocked (SessionLock's settle over): the catalog looked at afresh; the icons and the installed apps
    /// a locked Mac withheld, and the window list, to every device (the thumbnails follow: the catalog takes
    /// every one again); then, in place of the placeholder, the window that streamed at the lock, picked
    /// again as a restart is (nothing comes forward on the Mac), if it is still listed, else the Desktop.
    /// Nothing when something else was picked since. A switch under way is waited for. The sound comes after it all.
    private func afterUnlock() async {
        guard await pictureAfterUnlock() else { return }
        guard soundWaitsForPicture else { return }
        soundWaitsForPicture = false
        audioFollow()
    }

    /// `afterUnlock` but for the sound. False: a switch was still under way, and `afterUnlock` runs again in a moment.
    private func pictureAfterUnlock() async -> Bool {
        guard catalog.clientCount > 0 else { return true }
        await catalog.refreshWindows()
        let deadline = CFAbsoluteTimeGetCurrent() + 2
        while switching, CFAbsoluteTimeGetCurrent() < deadline { try? await Task.sleep(for: .milliseconds(20)) }
        guard !lockReading.locked, !shuttingDown else { return true }
        guard !switching else {
            // Still switching after 2 s: look again in a moment, the placeholder must not outlast the lock.
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(200))
                await self.afterUnlock()
            }
            return false
        }
        sendWithheldAppsAndIcons()
        broadcastList()
        if let next = restore.afterUnlock(listed: catalog.infos.map(\.id), active: active, placeholder: placeholderStreams,
                                          devices: catalog.clientCount, reading: lockReading) {
            await select(next, why: .unlocked)
        }
        return true
    }

    /// The icons and the installed apps a locked Mac withheld: all of them to a device that connected while
    /// it was locked, and to the others what came while it was (WindowCatalog.takeWithheld).
    private func sendWithheldAppsAndIcons() {
        let withheld = catalog.takeWithheld()
        let now = Date().timeIntervalSince1970
        let apps = StreamMessage(kind: .appList, timestamp: now, isKeyframe: false, payload: Wire.encode(catalog.installedApps))
        func icon(_ i: (bundleID: String, png: Data)) -> StreamMessage {
            StreamMessage(kind: .appIcon, timestamp: now, isKeyframe: false, payload: ImageBlob.encodeIcon(bundleID: i.bundleID, png: i.png))
        }
        var messages: [(NWConnection, StreamMessage)] = []
        for (id, connection) in connections {
            if appsAndIconsSent.insert(id).inserted {
                messages += catalog.allIcons.map { (connection, icon($0)) } + [(connection, apps)]
            } else {
                messages += withheld.icons.map { (connection, icon($0)) }
                if withheld.apps { messages.append((connection, apps)) }
            }
        }
        if !messages.isEmpty { server.send(each: messages) }
    }

    /// What the lock makes of a device's message at `reading` (LockPolicy.decide). Unlocked, nothing is
    /// decoded or looked up; locked, whether the session is paired is (input comes up to 120 times a
    /// second, and only while locked does it matter).
    private func lockDecision(_ message: StreamMessage, input: InputEvent?, clip: Clipboard?, pen: PenInput?, from id: ObjectIdentifier,
                              arrived: LockPolicy.Reading) -> LockPolicy.Decision {
        let now = lockReading
        guard arrived.locked || now.locked else { return .take }
        let request: LockPolicy.Request
        switch message.kind {
        case .input:
            guard let input else { return .take }    // one that does not decode is dropped below
            request = .input(letsGo: injector.releasesWhatItHolds(input, from: id))
        case .pen:
            // An Apple Pencil is input as kind 8 is: a paired session at a locked screen draws (taps),
            // anyone else only lets its pen go.
            guard let pen else { return .take }      // one that does not decode is dropped below
            request = .input(letsGo: injector.penStillGoes(pen))
        case .selectSource:
            request = .pick(Wire.decode(StreamSource.self, from: message.payload) ?? .none)
        case .nextDisplay:
            request = .nextDisplay
        case .launchApp, .bringToDesktop:
            request = .launch
        case .windowCommand:
            request = .windowCommand
        case .fetchMenu:
            request = Wire.decode(FetchMenu.self, from: message.payload)?.id == nil ? .menuSubscription : .menuRequest
        case .pressMenuItem:
            request = .menuRequest
        case .gesture:
            request = .gesture
        case .clipboard:
            request = LockPolicy.clipboardRequest(clip)
        case .touches:
            // Fingers are input as kind 8 is: a paired session's land at a locked screen (Noah, 2026-12-25), nobody's off
            // console. Nothing of them lets anything go: a lock takes the touches back (NativeTouchState.update).
            request = .input(letsGo: false)
        case .dictatedBreak:
            // Typing, as kind 8's text is: from whom the reading lets type, and nothing of it lets anything go.
            request = .input(letsGo: false)
        case .macKey:
            request = .macKey
        default:
            return .take
        }
        // At the reading as it arrived and now, the off-console view as it is now: the stricter answer.
        return LockPolicy.decide(request, arrived: arrived, now: now, paired: sessionPaired(id), offConsoleView: lockGate.offConsoleView)
    }

    /// A request the lock refused: counted, a line a minute at most for its kind (the first at once), and
    /// a menu's fetch or choice answered at once with the menus' note, so the device waits for nothing.
    /// A pick, a launch, a window's buttons and a gesture are quiet on the device: its list is empty.
    private func refusedWhileLocked(_ why: LockPolicy.Refusal, _ message: StreamMessage, from connection: NWConnection) {
        Stats.shared.bump(why == .input ? "in.locked" : "lock.refused")
        lockRefusals[why]?.count(why.rawValue)
        switch message.kind {
        case .fetchMenu:
            if let r = Wire.decode(FetchMenu.self, from: message.payload) { menus.refuse(r, from: connection, note: LockPolicy.menuNote) }
        case .pressMenuItem:
            if let r = Wire.decode(PressMenuItem.self, from: message.payload) { menus.refuse(r, from: connection, note: LockPolicy.menuNote) }
        case .dictatedBreak:
            // A guarded edit refused: the device forgets what it typed, as for one the field no longer takes.
            if let b = Wire.decode(DictatedBreak.self, from: message.payload), b.ask == nil,
               let field = b.field ?? (b.isChecked ? DictatedBreak.checkedDropped : nil) {
                server.send(StreamMessage(kind: .dictatedBreak, timestamp: Date().timeIntervalSince1970, isKeyframe: false,
                                          payload: Wire.encode(DictatedBreak(dropped: field))), to: connection)
            }
        case .macKey:
            if let ask = MacKeyAsk.read(message.payload) { macKeys.refusedWhileLocked(ask, by: ObjectIdentifier(connection)) }
        default:
            break
        }
    }

    private static func isWindow(_ source: StreamSource) -> Bool {
        if case .window = source { return true }
        return false
    }

    // MARK: Where input lands

    /// The active source's rectangle on screen, in CG global points (top-left origin), which is
    /// what the injector maps the client's fractions onto. Nil when nothing is streaming, so
    /// input that arrives between sources is dropped rather than poked at the wrong window.
    private func currentSourceRect() -> CGRect? {
        switch active {
        case .none:
            return nil
        case .desktop:
            // The test pattern with the TEST ONLY scripted pointer: its own space, where a test
            // client's input moves that pointer (a synthetic host posts nothing). Under SILL_TEST_DISPLAYS
            // the shown stop's own space instead, so the dry run's log shows where input lands on each.
            if synthetic, pointer.hasTestPointer, catalog.testDisplays == nil { return Self.testPatternRect }
            return desktopFrame
        case .window(let id):
            // On the virtual display the video is the captured crop, not the whole window: an app
            // that took a larger size than asked overhangs the display and the overhang is not shown.
            if virtualDisplay, stage.isStaged, let onScreen = stage.captureRectOnScreen { return onScreen }
            // As it is in the Mac's full screen: the part of its display the picture shows, its toolbar's window too.
            if let shown = asItIs, shown.window == id, let lands = shown.lands { return lands }
            // The catalog only refreshes every 2 s, so ask the window server for live bounds —
            // but cache them briefly, or a 120 Hz Pencil drag hits it on every single event.
            let now = CFAbsoluteTimeGetCurrent()
            if let cached = rectCache, cached.id == id, now - cached.at < 0.1 { return cached.rect }
            guard let rect = Self.liveBounds(of: id) ?? catalog.window(id: id)?.frame else { return nil }
            rectCache = (id, rect, now)
            return rect
        }
    }

    /// The Desktop's rectangle: the stop its capture runs on (DesktopDisplays.landing), else the
    /// catalog's display (a test host's stop under SILL_TEST_DISPLAYS).
    private var desktopFrame: CGRect? {
        DesktopDisplays.landing(streaming: desktopStreamDisplay, among: catalog.desktopCandidates)
            ?? (catalog.testDisplays != nil ? catalog.desktopStop?.frame : catalog.display?.frame)
    }

    private static func liveBounds(of id: CGWindowID) -> CGRect? {
        guard let list = CGWindowListCopyWindowInfo([.optionIncludingWindow], id) as? [[String: Any]],
              let bounds = list.first?[kCGWindowBounds as String] as? NSDictionary else { return nil }
        return CGRect(dictionaryRepresentation: bounds as CFDictionary)
    }

    // MARK: The Mac cursor
    //
    // The video never carries the Mac cursor. The client draws the pointer where its trackpad or
    // Pencil says it is (no round trip), and `cursorShapes` streams the Mac's current cursor image
    // so that pointer takes the right shape. Toggling `showsCursor` on a running SCStream with
    // `updateConfiguration` wedged the capture on macOS 27, so it is fixed at start.
    //
    // While the Mac (its own mouse or trackpad), or another device, moves the pointer, the devices
    // draw it from where the host says it is (kind 26: `pointer`, StreamServer), in the same shape.

    /// What the Mac's pointer is judged against (docs/pointer-visibility-plan.md §4.7): the streamed
    /// source's rectangle in global points, the injector's own (`currentSourceRect`). The Desktop:
    /// its display. A window on the virtual display: the crop, or the full-screen band. One streamed as it is
    /// from the Mac's full screen: its part of its display (FullScreenPick). A window in
    /// regular mode: its live bounds, which the watch re-reads, and it must be on screen. A
    /// synthetic host has one only for the test pattern under the TEST ONLY scripted pointer, so it
    /// never reads the real pointer (a real window picked there included).
    private func pointerGeometry() -> PointerWatch.Geometry? {
        // A locked Mac's pointer is never read (LockPolicy): off console it is the console's, another user's.
        guard lockAllowed.pointer else { return nil }
        switch active {
        case .none:
            return nil
        case .desktop:
            if synthetic { return pointer.hasTestPointer ? .rect(Self.testPatternRect) : nil }
            return desktopFrame.map { .rect($0) }
        case .window(let id):
            guard !synthetic else { return nil }
            if virtualDisplay, stage.isStaged, let onScreen = stage.captureRectOnScreen { return .rect(onScreen) }
            if let shown = asItIs, shown.window == id, let lands = shown.lands { return .rect(lands) }
            return currentSourceRect().map { .window(id, $0) }
        }
    }

    // MARK: Fitting the window to the client

    /// Resizes the streamed window to the client's panel at its text scale, if one is set and the
    /// window is not already there. Returns the size the window actually took, or nil if nothing
    /// changed. Mac points throughout: the panel in device points divided by the scale (device
    /// points per Mac point). Scale nil means leave the window alone, and so is a window in full
    /// screen (WindowRestore.fit). Every resize the app took, or left unanswered (a busy app may take
    /// it later), is a fit for `fits`: the window goes back to its own frame when it stops streaming
    /// (`restoreFits`, issue #57). None once the host is shutting down: nothing would put it back.
    ///
    /// Fill the Picture (HostConfig.fillPicture) sizes an app that will not go that small as the virtual display does
    /// (StageFill), where the Mac's own screen has room for it: each resize reads back the size the app took, so there is
    /// nothing to wait for between them.
    private func fitToViewport(_ window: SCWindow) -> CGSize? {
        guard !shuttingDown, let v = viewport, let textScale = v.scale,
              let target = viewportFitSize else { return nil }
        if let hold = stageHold, hold.matches(window.windowID, owner: window.owningApplication?.processID) {
            if hold.blocksFitting(to: target) { return nil }
            if hold.endsWithFit { stageHold = nil }
        }
        let current = Self.liveBounds(of: window.windowID)?.size ?? window.frame.size
        if abs(current.width - target.width) <= 2, abs(current.height - target.height) <= 2 { return nil }
        // Where the last fit for this picture left it, larger and in its shape: asked again, it would shrink and grow back
        // at every viewport a device sends again.
        if config.fillPicture, let left = pictureFilled, left.window == window.windowID, StageFill.same(left.picture, target),
           StageFill.same(left.size, current) { return nil }
        guard var fit = sizer.resize(window: window, to: target) else { return nil }
        fits.fitted(window.windowID, handle: fit.placement, before: fit.before, after: fit.after, asked: target)
        if config.fillPicture {
            var fill = StageFill(picture: target), had = fit.before.size
            while !fit.timedOut, let room = WindowSizer.visibleArea(around: fit.after)?.size,
                  let size = fill.next(had: had, took: fit.after.size, most: room, probe: room) {
                if fill.ask == .filled {
                    print(StageFill.line(app: window.owningApplication?.applicationName ?? "?", least: "\(ViewportBounds.whole(fit.after.size))",
                                         filled: "\(ViewportBounds.whole(size))", picture: "\(ViewportBounds.whole(target))"))
                }
                guard let more = sizer.resize(window: window, to: size) else { break }
                fits.fitted(window.windowID, handle: more.placement, before: more.before, after: more.after, asked: size)
                had = more.before.size
                fit = more
            }
            pictureFilled = StageFill.fills(fit.after.size, picture: target) ? (window.windowID, target, fit.after.size) : nil
        }
        let actual = fit.after.size
        // Asked again for a size the app already refused (its minimum): nothing moved.
        guard abs(actual.width - current.width) >= 1 || abs(actual.height - current.height) >= 1 else { return nil }
        Stats.shared.bump("win.resized")
        // ViewportBounds.whole prints as Int() did, without its trap (finding 4: 1e300 points got here).
        print("Resized \(window.owningApplication?.applicationName ?? "?") to \(ViewportBounds.whole(actual)) pt "
              + "(asked \(ViewportBounds.whole(target)) for a \(ViewportBounds.whole(CGSize(width: v.width, height: v.height))) panel at \(textScale)×)")
        return actual
    }

    /// In regular mode, the window Fill the Picture left larger than the picture and in its shape, and for which picture.
    private var pictureFilled: (window: CGWindowID, picture: CGSize, size: CGSize)?

    private var viewportFitSize: CGSize? {
        guard let v = viewport, let scale = v.scale, scale > 0, v.width > 0, v.height > 0 else { return nil }
        return CGSize(width: (v.width / scale).rounded(), height: (v.height / scale).rounded())
    }

    /// A device's viewport refused (ViewportBounds; `why` its words, or that it does not decode):
    /// counted (`vp.refused` in the stats line) and said in a line that names the device, at once and
    /// then at most once a second per connection, so a device that sends nothing else costs a line a
    /// second, not one per message.
    private func refuseViewport(_ why: String, from connection: NWConnection) {
        Stats.shared.bump("vp.refused")
        let id = ObjectIdentifier(connection)
        let now = CFAbsoluteTimeGetCurrent()
        if let last = viewportRefusedLineAt[id], now >= last, now - last < 1 { return }
        viewportRefusedLineAt[id] = now
        print("Viewport from \(deviceName(connection)) refused: \(why)")
    }

    /// A new viewport while a window streams. The encoder is fixed to the old size, but the
    /// catalog's resize check (`windowsChanged`) already restarts the pipeline when the window's
    /// size changes; refreshing now just saves waiting up to two seconds for its next poll.
    /// The desktop and nothing-streaming ignore viewports.
    private func applyViewportToActiveWindow(retryStage: Bool) async {
        defer { paceDevices() }
        // A different rate (a ProMotion device joined, Low Power Mode toggled) needs a new capture
        // interval and encoder session: one restart, whatever the source.
        if active != .none, streamRate(for: active) != fps || (active == .desktop && headlessRaise(wanted: effectiveFPS) != nil) {
            await select(active); return
        }
        // In the Mac's full screen its picture has the Mac's shape, whatever the device's (FullScreenPick).
        if asItIs != nil { return }
        if virtualDisplay, stage.isStaged, case .window(let id) = active {
            // One restart: prepare re-places the window on the same display (the display is only
            // recreated if the envelope grew). The client's identical re-send after a switch is a
            // no-op through the 2 pt compare.
            var found = catalog.window(id: id)
            if found == nil { found = await catalog.resolveWindow(id: id) }
            // The lookup may have suspended for up to 3 s with `switching` clear, so another
            // select can have run to completion meanwhile: only restart if `id` is still active.
            guard let w = found, case .window(let now) = active, now == id else { return }
            let want = wantedStage(for: w)
            if stage.matches(windowID: id, size: want.size) { return }
            await select(.window(id))
            return
        }
        // A previous virtual placement can have fallen back to real-window capture. Retry only
        // for a new panel size so the client's repeated viewport does not restart that stream.
        if retryStage, virtualDisplay, stage.disabledReason == nil, lockAllowed.virtualDisplay,
           case .window(let id) = active {
            let owner = catalog.window(id: id)?.owningApplication?.processID ?? streamedPID?.pid
            // One that would not go to Sill's display is not tried again for a turn or a text size: fitted where it is, below.
            if !(stageHold.map { $0.matches(id, owner: owner) && $0.blocksStaging } ?? false) {
                await select(active)
                return
            }
        }
        // A locked Mac sizes no window (LockPolicy): the one streaming at the lock gives way to the placeholder.
        // Nor does the off-console view (Accessibility acts in a session nobody at the device can use).
        guard case .window(let id) = active, lockAllowed.actsOnWindows, let w = catalog.window(id: id) else { return }
        if fitToViewport(w) != nil { await catalog.refreshWindows() }
    }

    /// `--virtual-display`: how big the window should be on the virtual display and how big the
    /// display must be, from the last viewport (or the window's own size before any arrived).
    private func wantedStage(for w: SCWindow) -> (size: CGSize, envelope: CGSize) {
        let own = Self.liveBounds(of: w.windowID)?.size ?? w.frame.size
        let size = VirtualStage.windowSize(for: viewport, own: own)
        // The envelope also covers the window's current size: an app's minimum is never larger
        // than what it shows now, so the "insists on a larger size, grow the display" recreate
        // (seen twice per rotation for Chrome and Claude) does not happen.
        var env = VirtualStage.envelope(for: viewport, windowSize: size)
        // Not while the window is full screen: its frame is the whole display, and growing the
        // envelope to it would recreate the display under the full-screen Space.
        if !(stage.isStaged && stage.windowStillFullScreen) {
            env = CGSize(width: max(env.width, own.width), height: max(env.height, own.height))
            // And room to fill the picture, for an app that won't go as small as it.
            if config.fillPicture { env = StageFill.roomier(env, picture: size, window: own) }
        }
        return (size, env)
    }

    // MARK: The Mac's full screen, and Spaces no screen shows (FullScreenPick; #456, #457, #422, #346)
    //
    // An app in the Mac's own full screen has a Space of its own. A window there streams as it is, where it is: never moved,
    // never taken out of it (Noah, 2026-12-21, on trial; the whole decision is FullScreenPick.way). While its Space shows, a
    // device sees its part of its display with its app's windows there, for in full screen the toolbar is a window of its
    // own; while another Space shows, its window alone. The catalog lists such a window either way, and while it shows, the
    // windows of the desktop it covers, so a device can go from one to the other: a pick, a touch or a button brings the
    // window's Space to its display first (`bringSpaceForward`).

    /// How long a window may be off every list as it goes in or out of full screen after a device asked for it: macOS's
    /// slide and three looks (WindowRestore.fullScreenGrace).
    private static let fullScreenChange: TimeInterval = 6

    /// Whether no screen shows the window though it is open: listed so by the last look, and still so now.
    private func isAway(_ id: CGWindowID) -> Bool { catalog.away.contains(id) && !WindowCatalog.isOnScreen(id) }

    /// The window that streams, as the last look has it, for FullScreenPick.
    private func fullScreenSeen(_ id: CGWindowID) -> FullScreenPick.Seen {
        let area = catalog.fullScreen[id]
        return FullScreenPick.Seen(area: area, onScreen: !catalog.away.contains(id) && (area == nil || screenRefused != id))
    }

    /// The capture of a window in the Mac's full screen: its part of its display with its app's windows there and the menu
    /// bar while it shows, as the stage captures Sill's own display; its window alone while another Space shows.
    private func asItIsCapture(_ w: SCWindow) async -> (filter: SCContentFilter, picture: FullScreenPick.Picture, lands: CGRect?, crop: CGRect?,
                                                        scale: CGFloat?, size: CGSize) {
        let picture = FullScreenPick.picture(fullScreenSeen(w.windowID))
        if case .screen(let area) = picture, let d = catalog.display(holding: area) {
            let filter = await catalog.appFilter(for: w, on: d)
            // The menu bar, while macOS shows it there (the pointer at the top): the app's toolbar goes down under it.
            if #available(macOS 14.2, *) { filter.includeMenuBar = true }
            let scale = Self.displayScale(of: filter)
            let cut = FullScreenPick.capture(area, of: d.frame, scale: CaptureScale.effective(knob: captureScale, displayScale: scale))
            return (filter, picture, cut.area, cut.crop, scale, cut.area.size)
        }
        if picture != .window { screenRefused = w.windowID }     // no display has it: not asked again at every look
        let alone = SCContentFilter(desktopIndependentWindow: w)
        return (alone, .window, nil, nil, Self.displayScale(of: alone), Self.liveBounds(of: w.windowID)?.size ?? w.frame.size)
    }

    /// At each look: the window that streams went into the Mac's full screen or came out of it, its Space came or went, or
    /// its part of its display changed (FullScreenPick.Follow). Never on Sill's own display, whose stage follows it itself.
    private func followsFullScreen() -> Bool {
        guard !switching, !shuttingDown, case .window(let id) = active, !(virtualDisplay && stage.isStaged),
              catalog.window(id: id) != nil else { return false }
        return fullScreenFollow.restarts(running: asItIs?.picture, seen: fullScreenSeen(id))
    }

    /// At each look: the app that streams from the Mac's full screen brought another app's forward there, and the stream goes
    /// to it (FullScreenPick.Handover). True: nothing else follows at this look. Not while Sill itself takes the Mac from one
    /// Space to another.
    private func followsBroughtApp() -> Bool {
        guard !switching, !shuttingDown, !goingBack, !pressingElsewhere, lockAllowed.windows else { return false }
        func display(_ id: CGWindowID) -> UInt32? { catalog.fullScreen[id].flatMap { catalog.display(holding: $0)?.displayID } }
        var watched: FullScreenPick.Handover.Watched?, first = "?"
        var others: [FullScreenPick.Handover.Other] = []
        if case .window(let id) = active, let shown = asItIs, shown.window == id, !(virtualDisplay && stage.isStaged),
           let w = catalog.window(id: id), let app = w.owningApplication {
            first = app.applicationName
            let away = catalog.away.contains(id)
            watched = FullScreenPick.Handover.Watched(window: id, pid: app.processID, display: display(id), onScreen: !away, pictured: shown.picture != .window)
            if away {
                others = catalog.fullScreen.compactMap { (other, area) -> FullScreenPick.Handover.Other? in
                    guard !catalog.away.contains(other), let o = catalog.window(id: other), let pid = o.owningApplication?.processID else { return nil }
                    return FullScreenPick.Handover.Other(window: other, pid: pid, display: display(other), titled: !WindowCatalog.placed(o).untitled,
                                                         size: area.width * area.height)
                }
            }
        }
        let input = lastDeviceInput()
        let verdict = handover.look(watched, others: others, front: others.count > 1 ? Self.activePID(trustAppKit: appKitLoop) : nil,
                                    on: target.followsFullScreenApps, input: input?.at, now: ProcessInfo.processInfo.systemUptime)
        func name(_ id: CGWindowID) -> String { catalog.window(id: id)?.owningApplication?.applicationName ?? "an app" }
        switch verdict {
        case .follows(let id, after: let after)?:
            let device = input.map { deviceName(id: $0.device) } ?? "a device", was = active
            let line = FullScreenPick.Handover.followsLine(app: name(id), from: first, device: device, after: after)
            Task { @MainActor in await self.follow(broughtApp: id, by: first, device: device, from: was, line: line) }
            return true
        case .stays(let id, let why)?:
            print(FullScreenPick.Handover.staysLine(app: name(id), from: first, why: why))
            return false
        case .waits?:
            return true
        case nil:
            return false
        }
    }

    /// The stream goes to the window the Mac brought forward, as after a pick of it, but that nothing is raised: it is in
    /// front. The desktop the Desktop button goes back to stays the one before the first app (DesktopReturn).
    private func follow(broughtApp id: CGWindowID, by first: String, device: String, from was: StreamSource, line: String) async {
        guard !switching, !shuttingDown, active == was, lockAllowed.windows, catalog.window(id: id) != nil else { return }
        print(line)
        catalog.tabSwaps[id] = nil
        screenRefused = nil
        if lockAllowed.actsOnWindows { catalog.openingFullScreen(id) }
        await select(.window(id), why: .broughtForward(by: first, device: device))
    }

    /// The device that last tapped, typed or pressed a controller's button, and when (ProcessInfo's uptime).
    private func lastDeviceInput() -> (device: ObjectIdentifier, at: Double)? {
        connections.keys.compactMap { id in
            [pressedAt[id], pads.lastPress(from: id)].compactMap { $0 }.max().map { (device: id, at: $0) }
        }.max { $0.at < $1.at }
    }

    /// A device's input on its way to the window that streams: a tap or click, a key or text is noted, a move or a scroll not.
    private func notePress(_ event: InputEvent, from device: ObjectIdentifier) {
        switch Self.gestureInput(event) {
        case .buttonDown, .buttonUp, .keyDown, .text: pressedAt[device] = ProcessInfo.processInfo.systemUptime
        default: break
        }
    }

    /// Its picture made again. A restart: nothing comes forward on the Mac. Out of full screen it is any window again, on
    /// Sill's display with Virtual Display on.
    private func restartForFullScreen() async {
        guard !switching, !shuttingDown, !resting, case .window(let id) = active, !(virtualDisplay && stage.isStaged) else { return }
        // Out of full screen: once macOS has put it where it goes (FullScreenExit.Rest). What streams goes on meanwhile.
        if asItIs != nil, catalog.fullScreen[id] == nil {
            resting = true
            await restsOutOfFullScreen(id)
            await catalog.refreshWindows()
            resting = false
            // Picked, locked or gone meanwhile, or in full screen again: the next look says what follows.
            guard !switching, !shuttingDown, active == .window(id), !(virtualDisplay && stage.isStaged), catalog.window(id: id) != nil,
                  !catalog.away.contains(id), catalog.fullScreen[id] == nil else { return }
        }
        await select(active)
    }

    /// Waits, at most `FullScreenExit.Rest.longest`, until the window `id`, back from full screen, rests.
    private func restsOutOfFullScreen(_ id: CGWindowID) async {
        var rest = FullScreenExit.Rest()
        let started = CFAbsoluteTimeGetCurrent()
        while !shuttingDown, active == .window(id), !switching {
            let full = streamedHandle.map { $0.windowID == id && WindowSizer.isFullScreen($0.element) } ?? false
            if rest.rests(frame: Self.liveBounds(of: id), fullScreen: full, elapsed: CFAbsoluteTimeGetCurrent() - started) { return }
            try? await Task.sleep(for: .milliseconds(Int(FullScreenExit.Rest.every * 1000)))
        }
    }

    /// The Space of `w` onto its display, as a click on it in the Dock or Mission Control would (FullScreenPick.Coming: by
    /// Accessibility or the window server, no event posted and no app opened). True once a screen shows the window and
    /// Accessibility lists it.
    private func bringSpaceForward(_ w: SCWindow) async -> Bool {
        guard !synthetic, let pid = w.owningApplication?.processID else { return false }
        let id = w.windowID, app = w.owningApplication?.applicationName ?? "?"
        let element = sizer.element(for: w)
        var coming = FullScreenPick.Coming(named: element != nil)
        var by: FullScreenPick.Coming.Step?
        var refused = false
        let started = CFAbsoluteTimeGetCurrent()
        while !shuttingDown, lockAllowed.actsOnWindows {
            let elapsed = CFAbsoluteTimeGetCurrent() - started
            let step = coming.next(onScreen: WindowCatalog.isOnScreen(id), elapsed: elapsed, refused: refused)
            refused = false
            switch step {
            case .accessibility:
                by = step
                if let element {
                    _ = WindowSizer.raise(element)
                    WindowSizer.makeKey(element)
                }
                refused = !activate(pid: pid)
            case .windowServer:
                by = step
                refused = !SpaceReader.bringForward(window: id, pid: pid)
            case .here:
                Stats.shared.bump("win.cameForward")
                if let by { print(FullScreenPick.cameLine(app: app, by: by, ms: Int(elapsed * 1000))) }
                // Accessibility lists it a moment later; the stage and its buttons go by that.
                while CFAbsoluteTimeGetCurrent() - started < elapsed + FullScreenPick.Coming.first, sizer.element(for: w) == nil {
                    try? await Task.sleep(for: .milliseconds(Int(FullScreenPick.Coming.look * 1000)))
                }
                return true
            case .givenUp:
                print(FullScreenPick.stayedLine(app: app))
                return false
            case .wait:
                break
            }
            if !refused { try? await Task.sleep(for: .milliseconds(Int(FullScreenPick.Coming.look * 1000))) }
        }
        return false
    }

    /// A device touched the window that streams while no screen shows it: its Space comes back, and what is sent meanwhile
    /// waits and lands on it then. If it does not come, nothing lands: another window is there. Tried again at the next
    /// touch, two seconds on.
    private func comesBack(_ w: SCWindow, at now: CFAbsoluteTime) {
        outOfReach = w.windowID
        guard now - lastActivationAt > 2 else { return }
        lastActivationAt = now
        holdUntil = now + FullScreenPick.Coming.all + FullScreenPick.Coming.first + 0.5
        if catalog.fullScreen[w.windowID] != nil { catalog.openingFullScreen(w.windowID) }      // the person swiped away, and is back in it
        Task { @MainActor in
            // On its way out of the Mac's full screen it comes by itself: nothing is raised in the middle of the slide.
            while self.catalog.fullScreenExit.leaving?.window == w.windowID, self.active == .window(w.windowID), !self.shuttingDown,
                  !WindowCatalog.isOnScreen(w.windowID) { try? await Task.sleep(for: .milliseconds(Int(FullScreenPick.Coming.look * 1000))) }
            guard self.active == .window(w.windowID) else { return }
            let came = await self.bringSpaceForward(w)
            guard self.active == .window(w.windowID) else { return }     // another source meanwhile, whose select took the held input
            if came {
                self.outOfReach = nil
                if let element = self.sizer.element(for: w) { WindowSizer.makeKey(element) }
            }
            self.releaseHeldInput(nowhere: !came)
            if came { await self.catalog.refreshWindows(); if self.followsFullScreen() { await self.restartForFullScreen() } }
        }
    }

    /// Whether what a device sends now would land on another window: the one that streams is in a Space no screen shows and
    /// has not come back (while it is on its way, input waits).
    private func landsElsewhere() -> Bool {
        guard let id = outOfReach, active == .window(id) else { return false }
        return heldInput.isEmpty && CFAbsoluteTimeGetCurrent() >= holdUntil
    }

    /// A window's button from a device (kind 15): the staged window's by its element; any other's by its ID, listed or not
    /// (issue #457: one in full screen was off the list while another Space showed, and its buttons were refused). One no
    /// screen shows is brought back first where Accessibility does not list it, and always to go in or out of full screen,
    /// which macOS does on its display; a window that streamed from the Mac's screen meanwhile then has it again. While the
    /// Desktop shows, Full Screen is on the display it shows (`fullScreenOnShown`).
    private func press(_ cmd: WindowCommand, askedBy device: String) async -> WindowSizer.CommandOutcome {
        if testApps?.app(window: cmd.id) != nil { return await pressSaid(cmd, askedBy: device) }     // TEST ONLY
        if virtualDisplay, let p = stage.placement, p.windowID == cmd.id {
            return WindowSizer.perform(cmd.action, element: p.element)
        }
        var found = catalog.window(id: cmd.id)
        if found == nil { found = await catalog.resolveWindow(id: cmd.id) }
        guard let w = found else { return .refused }
        if cmd.action == .fullScreen { pressedFullScreen = (cmd.id, CFAbsoluteTimeGetCurrent()) }
        // Full screen for one in the Dock: out of it first. Its close button works there; Minimize has nothing to do.
        if cmd.action == .fullScreen, inDock(cmd.id), !(await bringOutOfDock(cmd.id)) { return .refused }
        guard !synthetic, isAway(cmd.id) else {
            if cmd.action == .fullScreen, let outcome = await fullScreenOnShown(w, askedBy: device) { return outcome }
            return sizer.perform(cmd.action, on: w)
        }
        if cmd.action != .fullScreen, let element = sizer.element(for: w) { return WindowSizer.perform(cmd.action, element: element) }
        var watched: SCWindow?
        if cmd.action != .fullScreen, case .window(let id) = active, id != cmd.id, !(virtualDisplay && stage.isStaged),
           WindowCatalog.isOnScreen(id) { watched = catalog.window(id: id) }
        pressingElsewhere = true
        defer { pressingElsewhere = false }
        _ = await bringSpaceForward(w)      // if it does not come, Accessibility may still have the window
        if cmd.action == .fullScreen, let outcome = await fullScreenOnShown(w, askedBy: device) { return outcome }
        let outcome = sizer.perform(cmd.action, on: w)
        if let watched, active == .window(watched.windowID), !WindowCatalog.isOnScreen(watched.windowID) { _ = await bringSpaceForward(watched) }
        return outcome
    }

    /// Full Screen for a window on another display than the one the Desktop shows (FullScreenWhere; Noah, 2026-12-24): moved
    /// there first, then made full screen there, the Desktop streaming on. Nil, and nothing done: its own button does it where
    /// it is (one window streams by itself, it is on that display already, or it is in full screen and leaves it).
    private func fullScreenOnShown(_ w: SCWindow, askedBy device: String) async -> WindowSizer.CommandOutcome? {
        let id = w.windowID
        guard !synthetic, active == .desktop, lockAllowed.actsOnWindows, catalog.fullScreen[id] == nil, AXIsProcessTrusted(),
              let pid = w.owningApplication?.processID, let target = await desktopTarget(), active == .desktop, lockAllowed.actsOnWindows else { return nil }
        let app = bringName(window: id, app: nil)
        let area = WindowSizer.visibleArea(around: target.frame).flatMap { $0.intersects(target.frame) ? $0 : nil } ?? target.frame
        let ask = AppReach.Ask(window: id, pid: pid, app: app, openedHidden: false, isHidden: false, target: target.frame, area: area,
                               areas: WindowSizer.visibleAreas(), screens: WindowSizer.displayFrames(), fill: false)
        guard let came = await AppReach.run(on: AppReach.picks, { AppReach.fullScreen(ask) }) else { return nil }
        print(FullScreenWhere.line(came, app: app, on: target.name, device: device))
        if case .shown(let from) = came {
            Stats.shared.bump("win.fullOnShown")
            // As a window brought to the Virtual Desktop: back where it was as that goes, unless it went meanwhile.
            if target.virtual, virtualDesktopBounds() != nil { desktopHomes.brought(id, from: from) }
            // Its Space shows as macOS slides to it; one that did not come is brought.
            if active == .desktop, !WindowCatalog.isOnScreen(id) { _ = await bringSpaceForward(w) }
        }
        return Self.outcome(FullScreenWhere.answer(came))
    }

    private static func outcome(_ answer: FullScreenWhere.Answer) -> WindowSizer.CommandOutcome {
        switch answer {
        case .done: return .done
        case .refused: return .refused
        case .noAnswer: return .noAnswer
        }
    }

    /// TEST ONLY: a said window's Full Screen (SILL_TEST_VD_APPS), by the same rules; its other buttons are refused.
    private func pressSaid(_ cmd: WindowCommand, askedBy device: String) async -> WindowSizer.CommandOutcome {
        guard cmd.action == .fullScreen else { return .refused }
        let target = active == .desktop ? await desktopTarget() : nil
        guard let said = testApps?.pressFullScreen(cmd.id, target: target, screens: catalog.testDisplays?.map(\.frame) ?? [], device: device,
                                                   homes: &desktopHomes) else { return .refused }
        if let line = said.line { print(line) }
        return Self.outcome(said.answer)
    }

    // MARK: Back from the Mac's full screen (DesktopReturn; Noah, 2026-12-23)

    /// The displays the Desktop button's press goes back on, as `spaces` are: the app in full screen that streams, or a picked
    /// one the Desktop's stop shows.
    private func desktopReturns(_ spaces: MacSpaces?) -> [String] {
        guard let spaces, active != .none, lockAllowed.actsOnWindows else { return [] }
        var leaving: CGWindowID?
        if case .window(let id) = active, asItIs?.window == id { leaving = id }
        return catalog.desktopReturn.returns(spaces, stop: catalog.desktopStop?.uuid, leaving: leaving)
    }

    /// The displays `keys` from the full-screen app back to the desktop each showed last: by a window there, else by the
    /// Mac's own shortcut for the Space beside it (DesktopReturn.Going). Whether it came or not, the next press steps.
    private func goBackFromFullScreen(_ keys: [String], askedBy who: String) async {
        goingBack = true
        defer { goingBack = false }
        let streams = active
        for key in keys {
            guard let now = SpaceReader.read(),
                  var going = catalog.desktopReturn.way(key, in: now, last: catalog.lastDesktops, listed: catalog.windows.map(\.windowID)) else { continue }
            let started = CFAbsoluteTimeGetCurrent()
            var asked = started, refused = false, byShortcut = false
            steps: while !shuttingDown, lockAllowed.actsOnWindows, active == streams, !switching {
                let spaces = SpaceReader.read(), at = CFAbsoluteTimeGetCurrent()
                let step = going.next(spaces, elapsed: at - asked, refused: refused)
                refused = false
                switch step {
                case .window(let id):
                    if let w = catalog.window(id: id) { refused = !(await bringSpaceForward(w)) } else { refused = true }
                    asked = CFAbsoluteTimeGetCurrent()
                case .left, .right:
                    byShortcut = true
                    refused = !(await pressSpaceShortcut(step == .left ? .previousSpace : .nextSpace, onDisplay: key))
                    asked = CFAbsoluteTimeGetCurrent()
                case .wait:
                    try? await Task.sleep(for: .milliseconds(Int(DesktopReturn.Going.look * 1000)))
                case .here:
                    Stats.shared.bump("desk.back")
                    print(DesktopReturn.backLine(spaces.flatMap { DesktopReturn.number(of: going.desktop, on: key, in: $0) }, device: who,
                                                 ms: Int((at - started) * 1000), byShortcut: byShortcut))
                    break steps
                case .givenUp:
                    print(DesktopReturn.stayedLine(device: who))
                    break steps
                }
            }
            catalog.desktopReturn.done(key)
        }
        await catalog.refreshWindows()
        broadcastList()
    }

    /// The Mac's own shortcut for the Space beside the one display `key` shows, as a device's three-finger swipe posts it
    /// (GestureChords). macOS takes it for the display the pointer is on, so the pointer goes there first. False when that
    /// shortcut is off, or this host posts none.
    private func pressSpaceShortcut(_ action: GestureAction, onDisplay key: String) async -> Bool {
        guard !gesturesDry, case .chord(_, _, let keyCode, let flags) = GestureChords.chord(for: action, table: hotKeyTable()) else { return false }
        let id = WindowCatalog.activeDisplayIDs().first {
            CGDisplayCreateUUIDFromDisplayID($0).map { CFUUIDCreateString(nil, $0.takeRetainedValue()) as String } == key
        }
        if let id, let to = DesktopDisplays.pointerTarget(pointer: CGEvent(source: nil)?.location, on: CGDisplayBounds(id)) {
            pointer.sillMoved()
            CGWarpMouseCursorPosition(to)
            darken.stepped()
            try? await Task.sleep(for: .milliseconds(50))
        }
        injector.chord(keyCode: keyCode, flags: flags)
        return true
    }

    // MARK: Windows in the Dock (Noah, 2026-12-23)

    /// Whether the window is minimized to the Dock: by the last look, or now (a device's list can be two seconds behind).
    private func inDock(_ id: CGWindowID) -> Bool {
        guard !synthetic else { return false }
        return catalog.minimized[id] != nil || SpaceReader.read()?.minimized.contains(id) == true
    }

    /// A minimized window out of the Dock, by Accessibility, as a click on it there would bring it: true once a screen shows
    /// it and the list has it as any other. One that comes back on a desktop no screen shows has that desktop brought too.
    /// What streams goes on meanwhile, and stays when it does not come.
    private func bringOutOfDock(_ id: CGWindowID) async -> Bool {
        guard !synthetic, lockAllowed.actsOnWindows else { return false }
        var found = catalog.minimized[id] ?? catalog.window(id: id)
        if found == nil { found = await catalog.resolveWindow(id: id) }
        guard let w = found else { return false }
        let app = w.owningApplication?.applicationName ?? "?", started = CFAbsoluteTimeGetCurrent()
        if !WindowCatalog.isOnScreen(id) {
            let staged = stage.placement.flatMap { $0.windowID == id ? $0.element : nil }
            guard let element = staged ?? sizer.minimizedElement(for: w), WindowSizer.unminimize(element) else {
                print(DesktopBring.staysInDockLine(app: app))
                return false
            }
            while CFAbsoluteTimeGetCurrent() - started < DesktopBring.dockWait, !WindowCatalog.isOnScreen(id) {
                try? await Task.sleep(for: .milliseconds(50))
            }
            if !WindowCatalog.isOnScreen(id), !(await bringSpaceForward(w)) { return false }
        }
        // ScreenCaptureKit's list has it a moment after the window server does.
        for _ in 0..<5 {
            await catalog.refreshWindows()
            if catalog.minimized[id] == nil, catalog.window(id: id) != nil {
                Stats.shared.bump("win.outOfDock")
                print(DesktopBring.outOfDockLine(app: app, ms: Int((CFAbsoluteTimeGetCurrent() - started) * 1000)))
                return true
            }
            try? await Task.sleep(for: .milliseconds(100))
        }
        print(DesktopBring.staysInDockLine(app: app))
        return false
    }

    // MARK: Source switching

    /// A pick from a device's switcher, and one that waited out a restart (select's defer): one
    /// rule for both, so a queued pick is not lost to a select that starts before its Task runs.
    /// While the active source restarts (a settings change, a resize, a rate change, the encoder
    /// fallback, a lost display), the pick waits for it and runs once it is done: the newest
    /// wins, and a pick of the source being restarted needs nothing. During a switch to another
    /// source it is dropped, as before this rule existed: the device's automatic Desktop request
    /// can land then and must not override the user's pick.
    ///
    /// The host cannot tell that request from a Desktop tap. The device holds it back when the
    /// user has picked since the watched window closed (StreamClient's window list); an older
    /// device, or a pick made before the device heard of the close, can still let it land during
    /// a restart that follows the user's pick, and then it is queued like the user's own.
    ///
    /// `why`: the pick's reason for the log's line (SourceChange): which device, or what opened it.
    private func handlePick(_ source: StreamSource, why: SourceChange.Why?, caller: String = #function) async {
        captureRestartPicked(source)        // a pick of something else ends the host's own tries (CaptureRestart)
        if switching {
            if let r = restartOf ?? startingAgain, source != r || stageHold?.blocksStaging == true {
                pickArrivedWhileSwitching = source; pickArrivedWhy = why
            }
            return
        }
        picks += 1
        if case .window(let id) = source, inDock(id) {
            // Minimized: out of the Dock first, while what streams goes on; then a pick like any (this rule again, for a
            // restart may have begun meanwhile). A later pick has won.
            let mine = picks
            guard await bringOutOfDock(id), picks == mine else { return }
            await handlePick(source, why: why, caller: caller)
            return
        }
        // A pick of a window the catalog lists is the person's choice of it as it shows now: a tab switch
        // still held for it (owed while it streamed, its follow held back by a switch in flight) is not
        // followed after the pick (#368's review). One the catalog no longer lists (hidden behind another
        // tab since the device's list) keeps it, and the stream follows to the tab that shows.
        if case .window(let id) = source, catalog.window(id: id) != nil { catalog.tabSwaps[id] = nil }
        screenRefused = nil
        await select(source, bringForward: true, why: why, caller: caller)
    }

    /// Streams `source` in place of whatever streams now. Also how the host restarts the current
    /// source (a resize, a rate change, the encoder fallback, a lost virtual display).
    /// `bringForward` marks a pick instead: the device's switcher, the command line, an app
    /// launched from the device. In regular mode a picked window comes forward on the Mac, and a
    /// pick that falls back from the virtual display to the real window counts as regular mode;
    /// restarts leave Mac focus where it is, and so does staging a window on the virtual display.
    /// One exception: a staged window that comes home because the virtual display was turned off
    /// comes forward too, whichever select commits that change (see `cameHome`).
    ///
    /// While this Mac is locked no picture of it streams (LockPolicy, docs/locked-mac-plan.md): a window
    /// asked for here (a restart, a launched app's first window, a pick queued before the lock) becomes the
    /// Desktop and is what comes back after the unlock; with the Desktop streaming already, nothing
    /// happens; the Desktop itself is the placeholder, a black still with no capture. A device's own pick
    /// of a window never gets here while locked (`handle` refuses it). The gate is read again after each
    /// await that could let a lock in: before a window is staged and before any capture starts. Unlocked,
    /// a pick forgets the window that would have come back.
    ///
    /// `why`: the reason a change of source is logged with (SourceChange, #532); a caller that gives none is named by
    /// its function (`caller`).
    func select(_ source: StreamSource, bringForward: Bool = false, why: SourceChange.Why? = nil, caller: String = #function) async {
        guard !switching, !shuttingDown else { return }
        var source = source
        var why = why ?? .other(caller: caller)
        switch restore.select(source, active: active, pick: bringForward, reading: lockReading, offConsoleView: lockGate.offConsoleView) {
        case .proceed: break
        case .desktop: source = .desktop; why = .locked
        case .stay: return
        }
        MainWork.began("a switch of what streams")
        switching = true
        // A window in the Desktop's place while a pick's panel is in it: no picture shows the panel any more, so the pick ends.
        if case .window = source, let show = pickShow, let c = connections[show.device] { files.endPick(c, transfer: show.transfer, .nothingChosen) }
        if source != active || bringForward { stageHold = nil }
        selecting = (source, why)
        if source != active { missingPolls = 0 }    // a window's looks off the list are its own
        restartOf = (source == active && source != .none) ? source : nil
        defer {
            switching = false
            let retryStage = viewportSizeChangedWhileSwitching
            viewportSizeChangedWhileSwitching = false
            selecting = nil
            restartOf = nil
            var pick = pickArrivedWhileSwitching
            let pickWhy = pickArrivedWhy
            pickArrivedWhileSwitching = nil
            pickArrivedWhy = nil
            // Requests that arrived mid-switch, applied now that `switching` is clear again (every
            // return path, including the early ones). A last client leaving wins over a viewport
            // and over a queued pick: there is nobody left to fit the window to or stream to.
            if deselectWhenSettled {
                deselectWhenSettled = false
                if catalog.clientCount == 0 {
                    viewportArrivedWhileSwitching = false
                    Task { @MainActor in
                        if self.active != .none { await self.select(.none, why: .lastDeviceLeft) }
                        if self.catalog.clientCount == 0 { self.releaseHeadlessDisplayIfDone() }
                    }
                }
            }
            if catalog.clientCount == 0 { pick = nil }
            if let pick, pick != active || stageHold?.blocksStaging == true {
                // The pick's own select fits the latest viewport. Run after it has started, the
                // viewport tail would resize the old window, which `active` still names mid-switch.
                viewportArrivedWhileSwitching = false
                // Through the handler's rule again, not straight to `select`: another restart can
                // start before this Task runs (a viewport's new rate, an encoder hang, a lost
                // display), and `select` would drop the pick; the rule queues it behind that one.
                Task { @MainActor in await self.handlePick(pick, why: pickWhy) }
            } else if viewportArrivedWhileSwitching {
                viewportArrivedWhileSwitching = false
                Task { @MainActor in await self.applyViewportToActiveWindow(retryStage: retryStage) }
            }
            // Settings, or a flip between the home and the away quality, that came in meanwhile; a
            // no-op when the pick's select commits them first.
            if pendingConfig != nil || (awayWanted != awayRunning && flipWait == nil) { Task { @MainActor in await self.applyPending() } }
            // A stream that did not start (its window gone, capture refused): nothing streams, so
            // the links have nothing to be judged at, and a window sized for it goes back.
            if active == .none { judgeLinks(nil); restoreFits(keeping: nil) }
            // A stream runs: every device connected has begun, and Start on the Virtual Desktop is for a beginning.
            if active != .none { virtualStarters.removeAll() }
            // Locked while this switch was under way, and what started is a picture of the Mac (a window,
            // the display): the placeholder now (LockPolicy). The gate withheld its frames meanwhile.
            // The off-console view: the placeholder that started meanwhile gives way to this session's picture.
            if lockReading.locked, active != .none, !placeholderStreams || lockGate.offConsoleView { Task { @MainActor in await self.enforceLock() } }
            if !stage.isStaged { pendingStageCaptureRefresh = nil }
            if pendingStageCaptureRefresh != nil {
                Task { @MainActor in await self.refreshStageCaptureIfNeeded() }
            }
            // The Virtual Desktop: shown now or no longer (its grace starts), looked at once this switch is over; and HDR,
            // where a device came or went meanwhile.
            Task { @MainActor in self.lookAtVirtualDesktop(); self.lookAtHDR() }
        }

        testPicture.stop(givesBack: false)      // a Connection Test's picture ends with the stream it measured
        await capture.stop()
        await syntheticCapture.stop()
        await stillCapture.stop()
        // Every queue drained: let the old encoder go.
        capture.onFrame = nil; syntheticCapture.onFrame = nil; stillCapture.onFrame = nil
        placeholderStreams = false
        rectCache = nil
        // Input held for the old source must not replay into the new one, but what acts on the whole
        // Mac still goes, in order: a gesture's chord held behind it, and the up of a key or a button
        // the Mac has down (DroppedInput: a modifier left down makes the next click a ⌘-click, a
        // button every move a drag), a button's where the pointer is (`.null`), not where the old
        // source would have put it. The keys of devices that left meanwhile go up after them.
        // A device the Mac no longer serves, or one that left meanwhile, gets only the up of what it
        // holds down itself (RevokedInput), and none of its gestures; so does an unpaired one while this
        // Mac is locked, and nobody's gesture goes then (LockPolicy).
        let dropped = heldInput
        heldInput = []; holdUntil = 0; heldReleases += 1
        for item in dropped {
            switch item {
            case .input(let event, _, let device):
                if (gone(device) || lockedOut(device)) ? injector.releasesWhatItHolds(event, from: device) : injector.isUpOfSomethingDown(event) {
                    injector.apply(event, in: .null, from: device)
                } else {
                    LostInputs.count(.switched, from: device)
                }
            case .chord(let keyCode, let flags, let device):
                if gone(device) { Stats.shared.bump("in.revoked"); continue }
                if !lockAllowed.gestures { Stats.shared.bump("in.locked"); continue }
                injector.chord(keyCode: keyCode, flags: flags)
            case .pen(let pen, _, let device):
                if injector.penStillGoes(pen) { injector.pen(pen, in: .null, from: device) } else { LostInputs.count(.switched, from: device) }
            case .checked(_, let connection): dropChecked(connection)       // for the old source's field
            }
        }
        releaseKeysOfDevicesThatLeft()
        injector.stopRepeating()            // nor does a held key repeat into the next source (KeyRepeat)
        encoder = nil                  // deinit invalidates the VT session
        hdrRuns = .off; hdrPace = nil
        server.resetForNewStream()          // every client waits for the next parameter sets + keyframe
        lastParameterSets = nil             // and the new stream's first go out as a new frame (DisplayWake)
        // New settings take effect here, between pipelines, before the rate, the scale and the
        // stage are worked out for the next one.
        var leftStage = false
        // The virtual display turned off (from the Mac or a device) sends a staged window home, and
        // it comes forward the way a pick does in regular mode (Q3). Decided here, from the value
        // this commit takes, not by the caller: any select can take that change, a restart
        // included (a newer value replaces the one that started it during the awaits above), and
        // a restart raises nothing on its own.
        var cameHome: WindowSizer.Placement?
        if let first = pendingConfig {
            if config.virtualDisplay && !first.virtualDisplay {
                // The virtual display block below is skipped once the flag reads off: send the
                // window home now, and re-read the catalog so the .window lookup below gets its
                // home frame, not the staged one.
                cameHome = stage.placement
                await stage.leaveFullScreenIfNeeded(); await stage.releaseHome()
                if case .window = source { await catalog.refreshWindows() }
                leftStage = true
            }
            // The newest value: another may have arrived during those awaits.
            let next = pendingConfig ?? first
            pendingConfig = nil
            adopt(next, away: awayWanted)
        } else if awayWanted != awayRunning {
            // Home or away changed (a device joined or left): the pipeline takes the other pair.
            adopt(config, away: awayWanted)
        }
        // The devices' panel rate (highest), or 60 before any has said; the Desktop's held to its stop's
        // refresh rate (the stop as the last look has it, the main display while locked: checked again once
        // the capture is built).
        catalog.mainOnly = lockReading.locked
        // A window that stays on its own display: that one's. With the virtual display on, Sill's is made at the rate the
        // devices ask, and a window that cannot go there is held below.
        windowHz = nil
        if case .window(let id) = source, !virtualDisplay { windowHz = Self.displayHz(under: id) }
        fps = streamRate(for: source)
        // The devices' links: judged afresh when the stream comes back at another quality or not at
        // all, kept through a restart that keeps it (a window picked, a rotation, a resize).
        judgeLinks(source == .none ? nil : LinkJudge.Quality(bitrate: bitrate, fps: fps, captureScale: Double(captureScale)))
        let comeForward = bringForward || cameHome.map { source == .window($0.windowID) } == true

        if virtualDisplay {
            // The stage follows the selection. A different window sends the staged one home first
            // and keeps the display for the newcomer; the same window keeps its place (prepare then
            // skips the move); none or desktop puts the window back and removes the display.
            if case .window(let id) = source {
                if let staged = stage.placement, staged.windowID != id {
                    await stage.leaveFullScreenIfNeeded()
                    await stage.releaseHome(keepingDisplay: catalog.fullScreen[id] == nil)      // one in the Mac's full screen needs none
                }
            } else {
                // The display goes once the window server shows the window home (StageRelease: as it went in the
                // same millisecond, macOS moved a window still committing its move to the main display, 2026-11-12); for
                // the Desktop it waits a little for the next pick, empty, where nothing speaks against it (StageWait, #333).
                let waits = stageMayWait(desktop: source == .desktop)
                await stage.leaveFullScreenIfNeeded()
                await stage.releaseHome(keepingDisplay: waits)
                if waits { stage.waitForPick() }
            }
        }
        // In regular mode, every window Sill sized but the one about to stream goes back to its own
        // frame (WindowRestore, issue #57): another window or the Desktop picked, `.none` when the
        // last device leaves or the stream stops. A restart of the same window keeps it fitted.
        if case .window(let next) = source { restoreFits(keeping: next) } else { restoreFits(keeping: nil) }
        // The catalog's look, before a capture is built from it (CatalogLook): after a spell with no
        // device it can be hours old and its display gone (the black screen of 2026-10-28), so it is
        // looked at again first. The Desktop reads its display after this and after its own await.
        // Locked, or another user on the screen: the Desktop's stop is the main display (DesktopDisplays),
        // before the look below is taken, so its line never takes the lock for a change of displays.
        catalog.mainOnly = lockReading.locked
        let lookBefore = (display: catalog.display?.displayID, age: catalog.lookAge)
        if source != .none, !(synthetic && source == .desktop) {
            await lookAgainIfStale()
            guard !shuttingDown else { active = .none; broadcastList(); return }
        }

        var filter: SCContentFilter?     // nil only for the synthetic test pattern
        var sourceRect: CGRect? = nil    // set only when the window streams from the virtual display
        var picked: SCWindow?            // the resolved window, for the fallback after a failed start
        // The source's display's own pixel scale (CaptureScale): its filter's, the virtual display's
        // for a staged window, none for the test pattern. The capture runs at the knob held to it.
        var displayScale: CGFloat? = nil
        var width = 0, height = 0
        var describe = ""
        var title = ""                   // for the app's menu: "Safari — Apple Developer", "Whole Desktop"
        var kind = HostStatusSnapshot.Stream.Kind.window
        // What the frames show, for the server's gate (LockPolicy.withheld): a window's, the display's
        // (or the test pattern's), or a locked Mac's placeholder.
        var picture = LockPolicy.Picture.window
        // A window in the Mac's own full screen, streamed as it is, and what of it is shown (FullScreenPick).
        var asItIs: AsItIs?
        switch source {
        case .none:
            active = .none
            broadcastList()
            return
        case .window(let id):
            await hdrHellos()
            // The off-console view (docs/off-console-plan.md): never Sill's virtual display; a window staged there
            // goes home first (Sill's own staging undone) and streams where it is.
            if virtualDisplay, lockAllowed.windows, !lockAllowed.virtualDisplay, stage.isStaged {
                await stage.leaveFullScreenIfNeeded(); await stage.releaseHome(); await catalog.refreshWindows(); leftStage = true
            }
            // On the virtual display the window may have left the on-screen list; look it up fully.
            var found = catalog.window(id: id)
            if found == nil, virtualDisplay || leftStage { found = await catalog.resolveWindow(id: id) }
            guard var w = found else {
                if virtualDisplay { await stage.releaseHome() }
                active = .none; broadcastList(); return
            }
            // Locked during this switch's awaits: nothing of the window is staged, sized, raised or
            // captured (LockPolicy), but in the off-console view, which captures it where it is.
            if !lockAllowed.windows { await lockedMidSwitch(source); return }
            print("Selecting window \(w.windowID) \(w.owningApplication?.applicationName ?? "?") — \(w.title ?? "") frame \(w.frame) onScreen \(w.isOnScreen) active \(w.isActive)")
            // Picked, in a Space no screen shows (in the Mac's full screen, or on the desktop an app in full screen
            // covers): that Space first. Accessibility reaches it only then, and only then is it drawn. A restart leaves
            // the Mac as it is.
            let onSills = virtualDisplay && stage.isStaged && stage.placement?.windowID == id
            // In the Mac's full screen: the desktop its display shows now is where the Desktop button goes back to.
            if comeForward, !onSills, lockAllowed.actsOnWindows, catalog.fullScreen[id] != nil { catalog.openingFullScreen(id) }
            if comeForward, !onSills, lockAllowed.actsOnWindows, isAway(id) {
                if await bringSpaceForward(w) {
                    await catalog.refreshWindows()
                    w = catalog.window(id: id) ?? w
                }
                guard !shuttingDown else { active = .none; broadcastList(); return }
                if !lockAllowed.windows { await lockedMidSwitch(source); return }
            }
            picked = w
            listedFullScreen = catalog.fullScreen[id] != nil || WindowRestore.coversDisplay(w.frame, WindowSizer.displayFrames()) ? id : nil
            streamedPID = w.owningApplication.map { (window: id, pid: $0.processID) }
            title = Self.menuTitle(for: w)
            var size = w.frame.size
            let owner = w.owningApplication?.processID
            let holdsStage = stageHold.map { $0.matches(id, owner: owner) && $0.blocksStaging } == true
            let way = FullScreenPick.way(fullScreen: catalog.fullScreen[id] != nil, onSills: onSills,
                                         stages: virtualDisplay && stage.disabledReason == nil && lockAllowed.virtualDisplay && !holdsStage)
            if way == .asItIs {
                // Never taken out of full screen, never moved: nothing of it goes on Sill's display, which goes (a window
                // staged there went home above). A pick makes it the Mac's front window, as any in regular mode.
                if virtualDisplay { await stage.releaseHome() }
                if comeForward, !shuttingDown, lockAllowed.actsOnWindows { activateAndRaise(window: w) }
                await catalog.refreshWindows()      // where it is now: Sill's display may have gone meanwhile, and its Space come
                streamedHandle = nil
                if lockAllowed.actsOnWindows, let owner, let element = sizer.element(for: w) {
                    streamedHandle = WindowSizer.Placement(windowID: id, pid: owner, element: element, originalFrame: w.frame,
                                                           appName: w.owningApplication?.applicationName ?? "?", title: w.title ?? "")
                }
                let shown = await asItIsCapture(w)
                if !lockAllowed.windows { await lockedMidSwitch(source); return }
                filter = shown.filter; sourceRect = shown.crop; displayScale = shown.scale; size = shown.size
                asItIs = AsItIs(window: id, picture: shown.picture, lands: shown.lands)
                windowHz = Self.displayHz(under: id)        // the Mac's display it covers, or Sill's
                run(at: streamRate(for: source))
                status.update { $0.lastStageFailure = nil }
                describe = "\(w.owningApplication?.applicationName ?? "?") — \(w.title ?? "") as it is in the Mac's full screen\(useSoftwareEncoder ? " (software encoder)" : "")"
                print(FullScreenPick.asItIsLine(app: w.owningApplication?.applicationName ?? "?", picture: shown.picture))
            } else if way == .stage {
                let want = wantedStage(for: w)
                // A window Sill sized in regular mode (the virtual display turned on while it
                // streamed): the stage keeps the frame it would have gone back to as its way home.
                let home = stageHome(for: id)
                // On an HDR display where the screen the window came from is one (HDRPolicy.stageHDR).
                stage.hdr = stageHDR(for: id, cameFrom: home ?? w.frame)
                do {
                    // Sill's own display is 2x: the knob, as before (CaptureScale.virtualDisplay).
                    let stageScale = CaptureScale.effective(knob: captureScale, displayScale: CaptureScale.virtualDisplay)
                    let prepared = try await stage.prepare(window: w, wanted: want.size, envelope: want.envelope, captureScale: stageScale,
                                                           refreshHz: fps, home: home, explicitPick: bringForward,
                                                           fills: config.fillPicture)
                    _ = fits.take(id)     // the stage puts it back from now on; a staging that failed keeps the record
                    guard !shuttingDown else { stage.release(); active = .none; broadcastList(); return }
                    filter = prepared.filter
                    sourceRect = prepared.sourceRect
                    displayScale = CaptureScale.virtualDisplay
                    size = prepared.outputSize ?? prepared.sourceRect.size
                    describe = prepared.describe + (useSoftwareEncoder ? " (software encoder)" : "")
                    status.update { $0.lastStageFailure = nil }
                } catch {
                    // Locked while the window was being staged: no display was made (or it goes now), and
                    // nothing of the window streams in its place (LockPolicy).
                    if !lockAllowed.windows { await lockedMidSwitch(source); return }
                    print("Virtual display fallback for \(w.owningApplication?.applicationName ?? "?"): \(error). Streaming the real window instead.")
                    Stats.shared.bump("vd.fallback")
                    if let failure = error as? VirtualStage.Failure {
                        switch failure {
                        case .moveRefused, .notOnDisplay, .axWindowNotFound:
                            stageHold = StageSelectionHold(window: id, owner: owner, reason: .moveRefused)
                        default: break
                        }
                    }
                    await stage.releaseHome()
                    // For the menu: why this window streams in place, and whether the stage gave up
                    // for the run (it does after repeated display creation failures).
                    let why = (error as? VirtualStage.Failure)?.summary ?? "\(error)"
                    status.update {
                        $0.lastStageFailure = why
                        if let off = stage.disabledReason { $0.virtualDisplayProblem = off }
                    }
                }
            }
            if way != .asItIs, sourceRect == nil {
                // Locked while the stage tried (its awaits): nothing raised or sized either. The off-console view
                // captures the window where it is, and raises and sizes nothing (LockPolicy.Allowed.actsOnWindows).
                if !lockAllowed.windows { await lockedMidSwitch(source); return }
                let acts = lockAllowed.actsOnWindows
                if virtualDisplay, !lockAllowed.virtualDisplay { status.update { $0.lastStageFailure = "another user is on the screen" } }
                // Today's path: capture the window where it is, at most at its display's own scale
                // (a window on a 1x display drawn at 1x into a 2x buffer filled its top-left quarter).
                let windowFilter = SCContentFilter(desktopIndependentWindow: w)
                filter = windowFilter
                displayScale = Self.displayScale(of: windowFilter)
                windowHz = Self.displayHz(under: id)
                run(at: streamRate(for: source))
                // Regular mode raises the picked window (2026-09-23, Noah: the Mac must show the
                // picked window). A covered window stops repainting, so it would stream frozen, and
                // keys go to the active app's key window. Done before capture starts, so the first
                // frames already show it uncovered. The virtual display's fallback lands here too.
                if comeForward, !shuttingDown, acts { activateAndRaise(window: w) }
                // Fit the window to the client's panel before capture starts, so the stream comes up
                // at the new size instead of restarting once the catalog notices. `w` is a snapshot
                // with the old frame; the window server has the new one.
                // Virtual Display turned off while this window streamed: it came home, and is fitted
                // here as any window in regular mode is (main's behaviour, kept; PR #497 held it at its
                // own size until the next turn, a change of what Noah tested, left to his word).
                size = Self.liveBounds(of: id)?.size ?? size
                if acts, let resized = fitToViewport(w) {
                    size = Self.liveBounds(of: id)?.size ?? resized
                }
                describe = "\(w.owningApplication?.applicationName ?? "?") — \(w.title ?? "")\(useSoftwareEncoder ? " (software encoder)" : "")"
            }
            if sourceRect == nil, asItIs?.lands == nil {
                // The window as it is, drawn 1:1 at its display's scale: an odd side rounds up, one black
                // column or row past the window, never its pixels shrunk into one fewer (CaptureScale.windowPixels).
                let pixels = CaptureScale.windowSize(size, knob: captureScale, displayScale: displayScale)
                width = pixels.width; height = pixels.height
            } else {
                // A crop of Sill's virtual display, or a window in the Mac's full screen with its display's: which
                // ScreenCaptureKit scales to the buffer, as a display.
                let pixelScale = CaptureScale.effective(knob: captureScale, displayScale: displayScale)
                width = evenPixels(size.width * pixelScale); height = evenPixels(size.height * pixelScale)
            }
            // Staged on the virtual display, nothing is activated or raised on select: the window
            // cannot be covered there, and the AX moves that put it there touch no focus.
        case .desktop:
            // The Desktop asked for on the Virtual Desktop's stop: made first, so its capture is built on it (phase 2b; the
            // spacing may hold it back, and the Desktop shows the main display meanwhile).
            await hdrHellos()
            if mirrorWanted, catalog.virtualDesktopStop, catalog.clientCount > 0, !lockReading.locked,
               catalog.desktopDisplayUUID != DesktopDisplays.virtualDesktopChoice {
                catalog.chooseDesktopDisplay(DesktopDisplays.virtualDesktopChoice)     // one desktop, on every screen (ScreenMirror)
            }
            await ensureVirtualDesktop()
            if !lockAllowed.display {
                // A locked Mac's Desktop (LockPolicy): the placeholder, a black still and no capture.
                (width, height) = placeholderSize()
                picture = .placeholder
                describe = "a placeholder (this Mac is locked: nothing of it is captured)"
                title = "Locked"; kind = .desktop
            } else if synthetic, let stop = testStop() {
                // TEST ONLY (SILL_TEST_DISPLAYS): the test pattern at the shown stop's size and scale, with
                // its number and name drawn on it, its rate held to the stop's (`streamRate`).
                desktopStreamDisplay = stop.display.id
                pickPanelFollows()
                let pixelScale = CaptureScale.effective(knob: captureScale, displayScale: stop.scale)
                width = evenPixels(stop.display.frame.width * pixelScale); height = evenPixels(stop.display.frame.height * pixelScale)
                describe = "a synthetic test pattern of \(stop.words)\(useSoftwareEncoder ? " (software encoder)" : "")"
                title = "Test Pattern"; kind = .testPattern
                picture = .display
                syntheticCapture.label = stop.words
                run(at: DesktopDisplays.rate(effectiveFPS, refreshHz: stop.display.refreshHz))
                // The said Virtual Desktop at a chosen size: held to the devices' budgets, as a Mac's (part B).
                if stop.display.id == Self.testVirtualDesktopID {
                    (width, height) = virtualDesktopBudgetHold(width: width, height: height, fps: fps)
                } else {
                    budgetHold = nil
                }
            } else if synthetic {
                // TEST ONLY: with SILL_TEST_HEADLESS, Sill's display is judged on the file's list as on a Mac's, and
                // only said to be made; the test pattern streams either way.
                if testHeadlessFile != nil {
                    await ensureHeadlessDisplayIfNeeded()
                    holdDesktopRate(onDisplay: nil)
                }
                // A 1512×949-point test pattern: the same size as a typical streamed window, so the
                // encoder and the fallback see realistic load without Screen Recording.
                width = evenPixels(1512 * captureScale); height = evenPixels(949 * captureScale)
                describe = "a synthetic test pattern\(useSoftwareEncoder ? " (software encoder)" : "")"
                title = "Test Pattern"; kind = .testPattern
                picture = .display
            } else {
                // No real screen online (a closed lid and no monitor, a headless Mac; macOS's 1x stand-in is none, an
                // asleep monitor is one): Sill's own Retina display first (#61), once the displays have settled and the
                // screens are awake (Watch).
                await ensureHeadlessDisplayIfNeeded()
                // The display as the newest look has it, read after every await (`desktopCapture`).
                guard let plan = await desktopCapture() else { active = .none; broadcastList(); return }
                if let line = CatalogLook.desktopLine(was: lookBefore.display, now: plan.displayID, age: lookBefore.age) { print(line) }
                filter = plan.filter
                displayScale = plan.displayScale
                width = plan.width; height = plan.height
                describe = "the whole desktop\(useSoftwareEncoder ? " (software encoder)" : "")"
                title = "Whole Desktop"; kind = .desktop
                picture = .display
                // The stop's own refresh rate, now that its display is known (a look during the awaits can
                // have moved the Desktop to a stop of another rate), or Sill's own display's: judged at the rate it runs.
                holdDesktopRate(onDisplay: plan.displayID)
                // The Virtual Desktop at a chosen size: its picture held to the devices' budgets (part B).
                if desktopOnSills(plan.displayID), desktopLife.role == .virtualDesktop {
                    (width, height) = virtualDesktopBudgetHold(width: width, height: height, fps: fps)
                } else {
                    budgetHold = nil
                }
            }
        }

        // Locked while this switch was under way (the gate set during its awaits): no frame of a window
        // goes out (`lockedMidSwitch`), and the display gives way to the placeholder (LockPolicy).
        if case .window = source, !lockAllowed.windows { await lockedMidSwitch(source); return }
        if picture == .display, !lockAllowed.display {
            filter = nil; displayScale = nil
            (width, height) = placeholderSize()
            picture = .placeholder
            describe = "a placeholder (this Mac is locked: nothing of it is captured)"
            title = "Locked"; kind = .desktop
        }

        do {
            try await startPipeline(source: source, filter: filter, sourceRect: sourceRect, displayScale: displayScale,
                                    width: width, height: height, describe: describe, title: title, kind: kind, picture: picture,
                                    asItIs: asItIs)
        } catch {
            // `picked`, not a catalog lookup: a staged window may have left the on-screen list.
            if virtualDisplay, stage.isStaged, let w = picked {
                // The display filter failed to start: send the window home and stream it there.
                print("Capture on the virtual display failed: \(error); retrying with the real window.")
                status.update { $0.lastStageFailure = "capture on the display failed" }
                await stage.releaseHome()
                if comeForward, !shuttingDown, lockAllowed.actsOnWindows { activateAndRaise(window: w) }   // regular mode now: a pick comes forward
                let fallback = "\(w.owningApplication?.applicationName ?? "?") — \(w.title ?? "")\(useSoftwareEncoder ? " (software encoder)" : "")"
                let windowFilter = SCContentFilter(desktopIndependentWindow: w)
                let windowScale = Self.displayScale(of: windowFilter)
                let pixels = CaptureScale.windowSize(w.frame.size, knob: captureScale, displayScale: windowScale)
                if !lockAllowed.windows { await lockedMidSwitch(source); return }   // locked meanwhile: no frame of it either
                windowHz = Self.displayHz(under: w.windowID)
                run(at: streamRate(for: source))
                do {
                    try await startPipeline(source: source, filter: windowFilter, sourceRect: nil, displayScale: windowScale,
                                            width: pixels.width, height: pixels.height,
                                            describe: fallback, title: title, kind: kind, picture: .window)
                } catch {
                    await startWindowAgain(w.windowID, after: error, describe: fallback, title: title)
                }
            } else if let shown = asItIs, shown.lands != nil, let w = picked, lockAllowed.windows {
                // Its display's capture did not start: its window alone, as while another Space shows, until it is picked again.
                print("Full screen: the capture of its display failed: \(error); its window alone.")
                screenRefused = shown.window
                let alone = SCContentFilter(desktopIndependentWindow: w)
                let scale = Self.displayScale(of: alone)
                let pixels = CaptureScale.windowSize(Self.liveBounds(of: w.windowID)?.size ?? w.frame.size, knob: captureScale, displayScale: scale)
                do {
                    try await startPipeline(source: source, filter: alone, sourceRect: nil, displayScale: scale, width: pixels.width,
                                            height: pixels.height, describe: describe, title: title, kind: kind, picture: .window,
                                            asItIs: AsItIs(window: shown.window, picture: .window))
                } catch {
                    await startWindowAgain(w.windowID, after: error, describe: describe, title: title)
                }
            } else if picture == .placeholder {
                // The placeholder's encoder refused (no capture to retry): nothing streams; the device asks
                // for the Desktop again.
                print("Could not start streaming \(describe): \(error)")
                active = .none
            } else if source == .desktop {
                // One more try, from a new look at the displays, with one line (CatalogLook.retryLine).
                await startDesktopAgain(after: error, describe: describe, title: title, kind: kind,
                                        testPattern: (width: width, height: height))
            } else if case .window(let id) = source {
                if virtualDisplay { await stage.releaseHome() }   // nothing streams: never leave a window on the virtual display
                await startWindowAgain(id, after: error, describe: describe, title: title)
            } else {
                print("Could not start streaming \(describe): \(error)")
                active = .none
            }
        }
        broadcastList()
        // Mid-switch requests (a viewport, the last client leaving) are applied by the defer.
    }

    /// Kind 47: the Desktop on the Mac's next stop (DesktopDisplays: the main display first, then each
    /// display to its right, wrapping round), worked out from a fresh look at the displays, then the Mac's
    /// pointer to its centre so the device's arrow shows at once. Ignored unless the Desktop streams, and
    /// mid-switch, so a second quick tap never skips a stop. A step whose stop does not stream goes back to
    /// the choice before it. A test host steps through its SILL_TEST_DISPLAYS and never moves the pointer.
    ///
    /// First of all it goes back from an app in the Mac's full screen that a device picked (DesktopReturn), a window
    /// streaming or not: the Desktop shows, then the Mac slides to the desktop the app was picked from. The press after that steps.
    private func nextDesktopDisplay(askedBy who: String) async {
        guard !switching, !goingBack, !shuttingDown else { return }
        let back = synthetic ? [] : desktopReturns(SpaceReader.read())
        if !back.isEmpty || active != .none && active != .desktop && saidReturns == active {
            if active != .desktop { await handlePick(.desktop, why: .picked(device: who, fromNothing: false)) }
            if !back.isEmpty { await goBackFromFullScreen(back, askedBy: who) }
            return
        }
        guard active == .desktop else { return }
        // A fresh look at the displays before every step, whatever the last one's age: a display that went since (the
        // stage's, removed as the Desktop came back: "display 1 of 3" with two screens, 2026-11-12) is no stop.
        if !synthetic { await catalog.refreshWindows() }
        let previous = catalog.desktopDisplayUUID
        // Locked during that look (LockPolicy refused kind 47 only as it was read on arrival): no step.
        guard active == .desktop, !switching, !shuttingDown, !lockReading.locked,
              let next = catalog.chooseNextDesktopDisplay() else { return }
        await showDesktop(on: next, previous: previous, why: "asked by \(who)")
    }

    /// The Desktop on `next`, which the catalog has chosen already; `previous` is the choice before it, to go back to if `next`
    /// does not stream. Whether it streams.
    @discardableResult
    private func showDesktop(on next: DesktopDisplays.Display, previous: String?, why: String) async -> Bool {
        let candidates = catalog.desktopCandidates
        let name = Self.displayName(next)
        print("Desktop: display \(DesktopDisplays.number(of: next.id, in: candidates) ?? 0) of \(candidates.count) (\(name)), \(why).")
        Stats.shared.bump("desk.next")
        // Darken this Mac's screen (rule 15, renewed): a step, and Sill's warp of the pointer to its stop below, can let
        // macOS show the pointer over the black; once the step is done, its hide is made again (nothing unless Sill has
        // the pointer hidden; a test host's step, which warps nothing, too).
        defer { darken.stepped() }
        await select(.desktop)
        guard !shuttingDown else { return false }
        let streamed = active == .desktop
        catalog.chooseDesktopDisplay(DesktopDisplays.afterStep(stepped: next.uuid, previous: previous, streamed: streamed))
        if !streamed {
            // Its start and the one more try failed: the Desktop goes back to the stop it was on, rather
            // than staying black where the button can no longer step from.
            print("Desktop: \(name) did not stream; back to the display it was on.")
            await select(.desktop)
            return false
        }
        arrived(onStop: next.uuid)
        return true
    }

    /// A device asks for the Virtual Desktop itself (kind 47 with its name, DesktopDisplays.toVirtual): shown from any stop and
    /// any window, its display made if need be, and nothing done where it shows already. An ask that comes while the picture
    /// changes waits for that to end (`askWaits`) and is judged after: the Desktop starts a second time just after its first
    /// start, at the display's own rate, and a step that came in between was lost without a word (2026-12-27).
    private func showVirtualDesktop(for id: ObjectIdentifier) async {
        let who = deviceName(id: id), end = CFAbsoluteTimeGetCurrent() + DesktopDisplays.askWaits
        func changing() -> Bool { switching || goingBack }
        while changing(), connections[id] != nil, !shuttingDown, CFAbsoluteTimeGetCurrent() < end { try? await Task.sleep(for: .milliseconds(20)) }
        // A fresh look at the displays, as before a step; what began meanwhile is waited for too.
        if !synthetic { await catalog.refreshWindows() }
        while changing(), connections[id] != nil, !shuttingDown, CFAbsoluteTimeGetCurrent() < end { try? await Task.sleep(for: .milliseconds(20)) }
        guard connections[id] != nil, !shuttingDown, !lockReading.locked else { return }
        guard !changing() else {
            print("Desktop: the \(VirtualDesktopWords.name) not shown, as \(who) asks: the picture is still changing.")
            return
        }
        refreshVirtualDesktop()
        let why = SourceChange.Why.picked(device: who, fromNothing: active == .none)
        switch DesktopDisplays.toVirtual(desktop: active == .desktop, streaming: catalog.desktopDisplayID, among: catalog.desktopCandidates) {
        case .stays:
            print("Desktop: \(who) asks for the \(VirtualDesktopWords.name): \(catalog.virtualDesktopStop ? "it shows already" : "this Mac has none now, the Desktop shows").")
            return
        case .desktop:
            print("Desktop: \(who) asks for the \(VirtualDesktopWords.name): this Mac has none now, so the Desktop is shown.")
            desktopAsker = id
            await handlePick(.desktop, why: why)
            return
        case .goes:
            break
        }
        print("Desktop: the \(VirtualDesktopWords.name), as \(who) asks.")
        Stats.shared.bump("desk.named")
        desktopAsker = id
        gestureChords.forget()              // another display shows: a view a gesture opened is left behind
        if active == .none {
            // Nothing streams: a start there, which waits for the device's own size and for the spacing.
            virtualStarters[id] = true
            if !(await startOnVirtualDesktop(id)) { await handlePick(.desktop, why: why) }
            return
        }
        let previous = catalog.desktopDisplayUUID, from = active, mine = picks
        // Its display went a moment ago and may not be made again yet (VirtualDesktopLife's spacing, 3 s at most): what shows
        // stays until it may, never the main display in between. A tap meanwhile wins.
        let ready = CFAbsoluteTimeGetCurrent() + desktopLife.startWait(at: CFAbsoluteTimeGetCurrent())
        while !displays.exists(.desktop), CFAbsoluteTimeGetCurrent() < ready, !shuttingDown { try? await Task.sleep(for: .milliseconds(50)) }
        while changing(), CFAbsoluteTimeGetCurrent() < ready + DesktopDisplays.askWaits, !shuttingDown { try? await Task.sleep(for: .milliseconds(20)) }
        guard connections[id] != nil, !shuttingDown, !lockReading.locked, !changing(), picks == mine, active == from,
              catalog.desktopDisplayUUID == previous else {
            print("Desktop: the \(VirtualDesktopWords.name) not shown, as \(who) asks: something else was asked for meanwhile.")
            return
        }
        catalog.chooseDesktopDisplay(DesktopDisplays.virtualDesktopChoice)
        defer { darken.stepped() }          // as after a step (nextDesktopDisplay)
        await handlePick(.desktop, why: why)
        guard !shuttingDown, catalog.desktopDisplayUUID == DesktopDisplays.virtualDesktopChoice else { return }
        if active != .desktop, !switching {
            // It did not stream: back to what showed, as after a step that does not.
            print("Desktop: the \(VirtualDesktopWords.name) did not stream; back to what showed.")
            catalog.chooseDesktopDisplay(previous)
            await select(from)
        } else if !catalog.virtualDesktopStop {
            catalog.chooseDesktopDisplay(previous)      // it could not be made (its line says why): the stop from before
        } else if active == .desktop {
            arrived(onStop: DesktopDisplays.virtualDesktopChoice)
        }
    }

    /// The Desktop streams on the stop a device stepped to, or started on (`uuid`): the Virtual Desktop is that device's
    /// now, and the Mac's pointer goes to the stop's centre, so the device's arrow shows at once.
    private func arrived(onStop uuid: String) {
        // Onto the Virtual Desktop: it is for the device that stepped (plan §5), which it follows in place.
        if catalog.desktopDisplayUUID == DesktopDisplays.virtualDesktopChoice, let asker = desktopAsker {
            adoptVirtualDesktopDevice(stepper: asker)
            lookAtVirtualDesktop()
        }
        // Never a test host's pointer (it posts nothing: the test pattern is not the screen), nor while
        // locked or off console (the console's pointer: the stage's `mayWarp`). The stop as the Desktop shows it now: the
        // Virtual Desktop's has its display (and its frame) only once the step made it.
        guard !synthetic, let shown = catalog.desktopStop, shown.uuid == uuid, !lockReading.locked,
              let to = DesktopDisplays.pointerTarget(pointer: CGEvent(source: nil)?.location, on: shown.frame) else { return }
        pointer.sillMoved()
        CGWarpMouseCursorPosition(to)
    }

    /// Start on the Virtual Desktop (Noah, 2026-12-22; DesktopDisplays.startsOnVirtual): the device's first ask for the
    /// Desktop, whose hello said its switch is on, shows the Virtual Desktop and never the main display on the way. The
    /// choice is taken and listed first (`listed`: its button says "Virtual" from then on), then, nothing streaming yet:
    /// up to a second for the device's own viewport, which can come just after its ask, so the display is made once, at its
    /// size; and the rest of the spacing after a change of the Desktop's display a moment ago (VirtualDesktopLife.startWait:
    /// a device back just after it went), so the main display does not show meanwhile. The Desktop's select then makes it
    /// (`ensureVirtualDesktop`). One that cannot be made, or does not stream, leaves the device on the main display, as
    /// without the switch. Locked: the lock screen's main display now, the Virtual Desktop at the unlock, as for a stop
    /// chosen before a lock. False, and nothing done: the ask goes on as any device's.
    private func startOnVirtualDesktop(_ id: ObjectIdentifier) async -> Bool {
        // With the Mac's screens showing it too, every device starts there: there is one desktop.
        guard let outright = mirrorWanted ? true : virtualStarters[id], !switching, !shuttingDown else { return false }
        refreshVirtualDesktop()
        guard DesktopDisplays.startsOnVirtual(asked: true, idle: active == .none, chosen: catalog.desktopDisplayUUID,
                                              among: catalog.desktopCandidates, outright: outright) else { return false }
        let who = deviceName(id: id)
        print("Desktop: starting on the \(VirtualDesktopWords.name), as \(who) asks.")
        Stats.shared.bump("desk.start")
        catalog.chooseDesktopDisplay(DesktopDisplays.virtualDesktopChoice)
        broadcastList()
        await readyToStartOnVirtualDesktop(id)
        // Something else began meanwhile (another device's ask, a window picked), or the device left.
        guard connections[id] != nil, active == .none, !switching, !shuttingDown else { return true }
        // Darken this Mac's screen, as after a step (nextDesktopDisplay): the pointer's hide made again once this is done.
        defer { darken.stepped() }
        let why = SourceChange.Why.picked(device: who, fromNothing: true)
        await handlePick(.desktop, why: why)
        guard !shuttingDown, catalog.clientCount > 0, catalog.desktopDisplayUUID == DesktopDisplays.virtualDesktopChoice,
              !lockReading.locked else { return true }
        if !catalog.virtualDesktopStop {
            // It could not be made (its line says why): the main display streams, and is the stop from here on.
            catalog.chooseDesktopDisplay(nil)
        } else if active == .none, !switching {
            print("Desktop: the \(VirtualDesktopWords.name) did not stream; starting on the main display.")
            catalog.chooseDesktopDisplay(nil)
            await handlePick(.desktop, why: why)
        } else if active == .desktop {
            arrived(onStop: DesktopDisplays.virtualDesktopChoice)
        }
        return true
    }

    /// What a start on the Virtual Desktop waits for, while nothing streams and the Virtual Desktop is not there already:
    /// the device's viewport (1 s at most), a removal under way, and the spacing (`startWait`, 3 s at most).
    private func readyToStartOnVirtualDesktop(_ id: ObjectIdentifier) async {
        func waits() -> Bool {
            connections[id] != nil && active == .none && !switching && !shuttingDown && !lockReading.locked && !displays.exists(.desktop)
        }
        let t0 = CFAbsoluteTimeGetCurrent()
        while waits(), viewports[id] == nil || virtualDesktopChanging, CFAbsoluteTimeGetCurrent() - t0 < 1 {
            try? await Task.sleep(for: .milliseconds(20))
        }
        let end = CFAbsoluteTimeGetCurrent() + desktopLife.startWait(at: CFAbsoluteTimeGetCurrent())
        while waits(), CFAbsoluteTimeGetCurrent() < end { try? await Task.sleep(for: .milliseconds(50)) }
    }

    /// A stop's name for the log and the devices (NSScreen's, cleaned), else "display 3".
    private static func displayName(_ d: DesktopDisplays.Display) -> String {
        let name = SafeText.label(d.name ?? "", limit: 64)
        return name.isEmpty ? "display \(d.id)" : name
    }

    /// TEST ONLY (SILL_TEST_DISPLAYS, DesktopDisplaysHook): the stop a test host's Desktop shows, its scale
    /// and its words ("display 2 of 3 (DELL U2723QE)"); nil on every other host.
    private func testStop() -> (display: DesktopDisplays.Display, scale: CGFloat, words: String)? {
        guard synthetic, catalog.testDisplays != nil, let stop = catalog.desktopStop,
              let n = DesktopDisplays.number(of: stop.id, in: catalog.desktopCandidates) else { return nil }
        return (stop, testDisplayScales[stop.id] ?? 1, "display \(n) of \(catalog.desktopCandidates.count) (\(Self.displayName(stop)))")
    }

    /// The Desktop follows its display, one follower for every trigger, so one display change restarts it once (the
    /// assessment of 2026-11-18, defect 7: opening the lid restarted it twice, #355's stop follower and #200's size
    /// follower each on its own, the second comparing a size it had read before the first restart). It restarts when it
    /// streams a display other than the stop the catalog shows now (a step, the stop unplugged or back, the main display
    /// changed, this Mac locked or unlocked: `mainOnly`), else when the display it streams changed size under it (the lid
    /// opened: the built-in screen at its default for a moment, then at the person's own; a resolution changed in System
    /// Settings), rather than streaming it scaled into the old size. `look`: macOS's reconfiguration callback, which looks
    /// at the displays first. Both are judged after that look, against what streams then, so a restart made meanwhile is
    /// never made again. Not the placeholder, which captures no display; not mid-switch, whose own end decides; not while
    /// Sill's display is being released, whose own restart moves the Desktop; a test host's test pattern only under
    /// SILL_TEST_DISPLAYS, and never for a size. Not while the Virtual Desktop follows its device in place, whose end
    /// restarts the Desktop once, at the size it ends at (`restartDesktopOnVirtualDesktop`).
    private func followDesktopDisplay(look: Bool = false) async {
        guard active == .desktop, !switching, !shuttingDown, !placeholderStreams, !releasingHeadless, !virtualDesktopResizing,
              synthetic ? catalog.testDisplays != nil : true else { return }
        if look { await catalog.refreshWindows() }
        guard active == .desktop, !switching, !shuttingDown, !placeholderStreams, !releasingHeadless,
              let streams = desktopStreamDisplay else { return }
        if streams != catalog.desktopDisplayID { await select(.desktop); return }
        guard !synthetic, let was = desktopStreamPoints, let d = catalog.display, d.displayID == streams,
              CGSize(width: d.width, height: d.height) != was else { return }
        print("Desktop: the display is \(d.width)×\(d.height) pt now (was \(Int(was.width))×\(Int(was.height))); restarting at its size.")
        await select(.desktop)
    }

    /// The catalog's look, before a capture is built from it (CatalogLook): looked at once more when it
    /// is old (the first pick after a spell with no device), there was none, or its display is no
    /// longer among the active ones. Nil when the last look will do, else why it looked again. One
    /// ScreenCaptureKit call, about 50 ms; while a device keeps the catalog polling, a pick needs none.
    @discardableResult
    private func lookAgainIfStale() async -> CatalogLook.Why? {
        guard let why = CatalogLook.lookAgain(age: catalog.lookAge, display: catalog.display?.displayID,
                                              displaysNow: WindowCatalog.activeDisplayIDs(),
                                              pollInterval: CatalogLook.seconds(WindowCatalog.pollInterval)) else { return nil }
        await catalog.refreshWindows()
        return why
    }

    /// The Desktop's capture as the catalog's newest look has it: its display's filter, with Sill's
    /// own windows left out, the display's scale and the size. The display is read after this
    /// function's own await, so a look that landed meanwhile is the one used: on 2026-10-28 the filter
    /// was built on a display read before an await, which the look that landed during it had replaced
    /// (CatalogLook). Nil when the catalog has no display, or the host is quitting.
    private func desktopCapture() async -> (filter: SCContentFilter, displayID: UInt32, displayScale: CGFloat?, width: Int, height: Int)? {
        // Locked, or another user on the screen, the Desktop is the main display (DesktopDisplays): its lock
        // screen, whatever stop a device chose, which comes back after the unlock. Read now, ahead of the
        // lock's own change (`lockChanged`), so no other display's lock screen is ever built on.
        catalog.mainOnly = lockReading.locked
        guard catalog.display != nil else { return nil }
        // Sill's own windows (Settings, Log, the pairing window with its code) never go out
        // in a Desktop stream. Fixed here at pipeline start: a running SCStream is never
        // reconfigured, so a host that can show a pairing code (remote access) looks for
        // Sill among every window when the last on-screen look missed it; excluding nothing
        // would let a pairing window opened later reach the devices. Without Sill anywhere
        // (the CLI has no windows), as before.
        var resolved: SCRunningApplication? = nil
        if catalog.ownApplication == nil, remote != nil {
            resolved = await catalog.resolveOwnApplication()
            guard !shuttingDown else { return nil }
        }
        guard let d = catalog.display else { return nil }
        let own = catalog.ownApplication ?? resolved      // the newest look's, read with its display
        // But one: the Open panel a device's Get Files put up, while the pick lasts (PickPanel, `showFilesPick`).
        let panel = pickShow?.window.map { [$0] } ?? []
        let displayFilter = own.map { SCContentFilter(display: d, excludingApplications: [$0], exceptingWindows: panel) }
            ?? SCContentFilter(display: d, excludingWindows: [])
        // At most the display's own scale: ScreenCaptureKit scales a display up to fill a larger
        // buffer (5120×2880 for a 1x 2560×1440 display: four times the pixels to encode).
        let scale = Self.displayScale(of: displayFilter)
        let pixelScale = CaptureScale.effective(knob: captureScale, displayScale: scale)
        desktopStreamDisplay = d.displayID
        desktopStreamPoints = CGSize(width: d.width, height: d.height)
        pickPanelFollows()
        return (displayFilter, d.displayID, scale, evenPixels(CGFloat(d.width) * pixelScale), evenPixels(CGFloat(d.height) * pixelScale))
    }

    /// The Desktop's one more try, after a start that failed: from a new look at the displays (the
    /// test pattern has none, so the same start again), with one line (CatalogLook.retryLine). A second
    /// failure is the line as before, and nothing streams; `select` broadcasts either way. On
    /// 2026-10-28 the first start failed on a display gone since the last look, and the host never
    /// tried again.
    private func startDesktopAgain(after error: Error, describe: String, title: String, kind: HostStatusSnapshot.Stream.Kind,
                                   testPattern: (width: Int, height: Int)) async {
        var plan: (filter: SCContentFilter?, displayID: UInt32?, displayScale: CGFloat?, width: Int, height: Int)
            = (nil, nil, nil, testPattern.width, testPattern.height)
        if !synthetic {
            await catalog.refreshWindows()
            guard !shuttingDown, let next = await desktopCapture() else {
                if !shuttingDown { print("Could not start streaming \(describe): \(error)") }   // no display in the new look
                active = .none
                return
            }
            plan = (next.filter, next.displayID, next.displayScale, next.width, next.height)
        }
        // Locked during those awaits (LockPolicy): the placeholder, never the display.
        let locked = !lockAllowed.display
        if locked { plan = (nil, nil, nil, placeholderSize().width, placeholderSize().height) }
        print(CatalogLook.retryLine(source: describe, error: "\(error)", display: plan.displayID))
        do {
            try await startPipeline(source: .desktop, filter: plan.filter, sourceRect: nil, displayScale: plan.displayScale,
                                    width: plan.width, height: plan.height,
                                    describe: locked ? "a placeholder (this Mac is locked: nothing of it is captured)" : describe,
                                    title: locked ? "Locked" : title, kind: kind, picture: locked ? .placeholder : .display)
        } catch {
            print("Could not start streaming \(describe): \(error)")
            active = .none
        }
    }

    /// A window's start failed. While macOS slides it out of its full screen or into another Space it has nothing to show
    /// ("The stream is nil"), so the window is looked for again and started where it now is, by itself, a few times
    /// (FullScreenExit.Again); the devices keep their last picture. Any other failure, a window that is gone, or a
    /// device's other pick meanwhile: nothing streams, as before.
    private func startWindowAgain(_ id: CGWindowID, after first: Error, describe: String, title: String) async {
        var error = first
        var tries = 1
        startingAgain = .window(id)
        defer { startingAgain = nil }
        while !shuttingDown {
            let e = error as NSError
            guard let wait = FullScreenExit.Again.wait(tries: tries, passes: FullScreenExit.Again.passes(domain: e.domain, code: e.code),
                                                       open: Self.liveBounds(of: id) != nil,
                                                       picked: pickArrivedWhileSwitching != nil || deselectWhenSettled) else { break }
            print(FullScreenExit.Again.line(describe, error: "\(error)", wait: wait, tries: tries))
            try? await Task.sleep(for: .milliseconds(Int(wait * 1000)))
            await catalog.refreshWindows()
            guard !shuttingDown, pickArrivedWhileSwitching == nil else { break }
            if !lockAllowed.windows { await lockedMidSwitch(.window(id)); return }
            guard let w = await catalog.resolveWindow(id: id) else { break }
            if !lockAllowed.windows { await lockedMidSwitch(.window(id)); return }
            let filter = SCContentFilter(desktopIndependentWindow: w)
            let scale = Self.displayScale(of: filter)
            let pixels = CaptureScale.windowSize(Self.liveBounds(of: id)?.size ?? w.frame.size, knob: captureScale, displayScale: scale)
            windowHz = Self.displayHz(under: id)
            run(at: streamRate(for: .window(id)))
            do {
                try await startPipeline(source: .window(id), filter: filter, sourceRect: nil, displayScale: scale,
                                        width: pixels.width, height: pixels.height, describe: describe, title: title, kind: .window, picture: .window)
                return
            } catch let next {
                error = next
                tries += 1
            }
        }
        print("Could not start streaming \(describe): \(error)")
        active = .none
    }

    /// Encoder, then capture (ScreenCaptureKit for a filter, the test pattern without one), then
    /// `active`. Throws with `active` untouched if either refuses; the caller decides what to do.
    /// `title` and `kind` describe the stream in the app's menu. `displayScale`: the source's display's
    /// own pixel scale (nil for the test pattern), which `width` and `height` were held to
    /// (CaptureScale) and the injector lands input by (InputLanding). `picture`: what the frames show, for
    /// the server's gate (LockPolicy.withheld), which drops a window's and the display's from the moment
    /// the Mac reads locked; the placeholder's (a locked Mac's black still, `StillCapture`) always go.
    /// `asItIs`: a window streamed from the Mac's own full screen, and what of it is shown (FullScreenPick).
    ///
    /// In 10 bits where what shows is HDR and every device can show it (HDRPolicy); never a locked Mac's still. One that does
    /// not start that way is tried once more in SDR: started so, HDR was the trouble, and is off until it is chosen again;
    /// failing too, it was the source's own, which the caller deals with as ever, and HDR stays.
    private func startPipeline(source: StreamSource, filter: SCContentFilter?, sourceRect: CGRect?, displayScale: CGFloat?,
                               width: Int, height: Int, describe: String,
                               title: String, kind: HostStatusSnapshot.Stream.Kind, picture: LockPolicy.Picture,
                               asItIs: AsItIs? = nil) async throws {
        let hdr = picture == .placeholder ? .off : HDRPolicy.runs(hdrSeen(of: source))
        do {
            try await startPipeline(source: source, filter: filter, sourceRect: sourceRect, displayScale: displayScale, width: width,
                                    height: height, describe: describe, title: title, kind: kind, picture: picture, asItIs: asItIs, hdr: hdr)
        } catch {
            // Locked meanwhile, or quitting: nothing of the Mac's again; the caller's.
            guard hdr.isOn, !shuttingDown, source == .desktop ? lockAllowed.display : lockAllowed.windows else { throw error }
            try await startPipeline(source: source, filter: filter, sourceRect: sourceRect, displayScale: displayScale, width: width,
                                    height: height, describe: describe, title: title, kind: kind, picture: picture, asItIs: asItIs, hdr: .off)
            hdrRefused = true
            print(HDRPolicy.refusedLine("the stream did not start in \(HDRPolicy.words(hdr)) (\(error)) and did in SDR"))
            publishHDR()
        }
    }

    private func startPipeline(source: StreamSource, filter: SCContentFilter?, sourceRect: CGRect?, displayScale: CGFloat?,
                               width: Int, height: Int, describe: String,
                               title: String, kind: HostStatusSnapshot.Stream.Kind, picture: LockPolicy.Picture,
                               asItIs: AsItIs?, hdr: HDRChoice) async throws {
        let asked = (width: width, height: height)
        var width = width, height = height
        if !useSoftwareEncoder {
            let fit = Self.hardwareFit(width, height)
            if fit != asked {
                print("This Mac's hardware video encoder doesn’t take \(width)×\(height): streaming \(describe) at \(fit.width)×\(fit.height), scaled down.")
                (width, height) = fit
            }
        } else if let widest = testEncoder?.widest, let held = EncoderLimit.held(width: width, height: height, side: widest) {
            // TEST ONLY (SILL_TEST_ENCODER, a test host on the software encoder): the hold a Mac whose hardware takes no
            // picture past `widest` makes, said and made, so the gates see it (part B: the Virtual Desktop at a size of its own).
            print("This Mac's hardware video encoder doesn’t take \(width)×\(height): streaming \(describe) at \(held.width)×\(held.height), scaled down."
                  + " (TEST ONLY: \(VirtualDesktopBudget.testEncoderVariable))")
            (width, height) = held
        }
        let refresh = shownHz(source, picture: picture, staged: sourceRect != nil)
        // The Virtual Desktop on its way to another rate: by the one it will have.
        let displayHz = source == .desktop && refresh.sills ? StreamRate.coming(rate: fps, now: refresh.hz, wanted: virtualDesktopRateWanted) : refresh.hz
        let shown = hdrShown(source) ?? HDRPolicy.Shown.none
        let enc = try HEVCEncoder(width: width, height: height, fps: fps, bitrate: streamBitrate, prioritizeSpeed: prioritizeSpeed,
                                  software: useSoftwareEncoder, hdr: hdr, room: shown.said,
                                  layers: DevicePace.wantsLayers(asks: Array(clientFPS.values), stream: fps))
        enc.onLayersRefused = { [weak self] in Task { @MainActor in self?.publishSettings() } }
        enc.onHung = { [weak self, weak enc] in
            Task { @MainActor in
                guard let enc else { return }
                await self?.encoderHung(enc)
            }
        }
        let server = self.server
        enc.rests = { server.pictureRests }
        enc.onEncoded = { [weak self] data, isKey, parameterSets, note in
            let now = Date().timeIntervalSince1970
            if let ps = parameterSets {
                let sets = ps.encoded()
                server.broadcast(StreamMessage(kind: .parameterSets, timestamp: now, isKeyframe: true, payload: sets), picture: picture, hdr: hdr.isOn)
                // Every keyframe repeats them; a new frame size goes out with the first that differ.
                let sentAt = CFAbsoluteTimeGetCurrent()
                Task { @MainActor in self?.parameterSetsSent(sets, at: sentAt) }
            }
            server.broadcast(StreamMessage(kind: .frame, timestamp: now, isKeyframe: isKey, payload: data), picture: picture, hdr: hdr.isOn, note: note)
        }
        if source == .desktop, picture != .placeholder, desktopStartsToFail > 0 {
            // TEST ONLY (SILL_TEST_DESKTOP_FAIL, a --synthetic host): this start fails where the capture
            // would start, after the encoder was made, as ScreenCaptureKit's did on 2026-10-28.
            desktopStartsToFail -= 1
            throw NSError(domain: "CoreGraphicsErrorDomain", code: 1003,
                          userInfo: [NSLocalizedDescriptionKey: "Start stream failed (TEST ONLY: SILL_TEST_DESKTOP_FAIL)"])
        }
        // TEST ONLY (SILL_TEST_CAPTURE_STOP, a --synthetic host): the test pattern's start fails, never answers, or it
        // stops by itself later, with ScreenCaptureKit's code, as macOS's capture can (CaptureRestart.Script).
        if picture == .display, filter == nil { try await scriptedTestStart() }
        if picture == .placeholder {
            // A locked Mac: a black still, no ScreenCaptureKit, nothing of the Mac (StillCapture).
            stillCapture.onFrame = { pixelBuffer, pts in enc.encode(pixelBuffer, pts: pts) }
            stillCapture.start(width: width, height: height)
        } else if let filter {
            capture.onFrame = { [testPicture] pixelBuffer, pts in if !testPicture.holds(pixelBuffer) { enc.encode(pixelBuffer, pts: pts) } }
            try await capture.start(filter: filter, width: width, height: height, fps: fps, displayHz: displayHz, sillsDisplay: refresh.sills,
                                    showsCursor: false, sourceRect: sourceRect,
                                    scaleWords: CaptureScale.words(knob: captureScale, displayScale: displayScale), hdr: hdr,
                                    of: captureOf(source, staged: sourceRect != nil && asItIs == nil), again: restartOf == source)
            // Nothing is awaited from here to `active`: a stop of the stream before this line fails the start, one after it
            // finds `active` set and is started again (CaptureStart, #646).
            try capture.commit()
            captureRestartStarted()
        } else {
            syntheticCapture.onFrame = { [testPicture] pixelBuffer, pts in if !testPicture.holds(pixelBuffer) { enc.encode(pixelBuffer, pts: pts) } }
            syntheticCapture.start(width: width, height: height, fps: fps, displayHz: displayHz, sills: refresh.sills, hdr: hdr)
        }
        encoder = enc
        hdrRuns = hdr
        hdrPace = hdr.isOn ? HDRPolicy.Pace(rate: fps) : nil
        publishHDR()
        encoderAsked = asked
        placeholderStreams = picture == .placeholder
        self.asItIs = asItIs             // before `active`, whose change asks where the pointer and input land
        fullScreenFollow = FullScreenPick.Follow()
        outOfReach = nil
        active = source
        streamDisplayScale = displayScale
        streamDisplayHz = displayHz
        injector.displayScale = displayScale
        print("Streaming \(describe) at \(width)×\(height), \(fps) fps, \(streamBitrate / 1_000_000) Mbps" + (hdr.isOn ? ", \(HDRPolicy.words(hdr))" : ""))
        if config.hdr.isOn, hdrMacCan, picture != .placeholder, let line = HDRPolicy.screenLine(shown, runs: hdr) { print(line) }
        // The card names Sill's own display when the Desktop shows it (a Mac with no working screen).
        let onSills = kind == .desktop && picture == .display && headlessDisplay != nil && desktopOnSills(desktopStreamDisplay)
        status.update {
            $0.stream = HostStatusSnapshot.Stream(kind: kind, title: title, width: width, height: height, fps: fps,
                                                  mbps: streamBitrate / 1_000_000, onVirtualDisplay: sourceRect != nil && asItIs == nil,
                                                  softwareEncoder: useSoftwareEncoder, onSillDisplay: onSills)
        }
        // Frames can reach the encoder while `capture.start` is still awaiting, so its watchdog
        // may already have fired, and that report was ignored (no current encoder yet).
        if enc.isDead { Task { @MainActor in await self.encoderHung(enc) } }
        paceDevices()
    }

    /// Each device its own rate of the one stream (DevicePace): the server leaves frames out for one that asks for fewer, and while there is one the
    /// encoder makes frames that can be. As a device comes, goes, asks for another rate or as a stream starts.
    private func paceDevices() {
        guard active != .none, let encoder else { return }
        server.setPaces(clientFPS, stream: fps)
        encoder.setLayers(DevicePace.wantsLayers(asks: Array(clientFPS.values), stream: fps))
        publishSettings()        // each device's own rate (`settingsState`)
    }

    /// What the log's line of a picture's start and stop names (CaptureAsk).
    private func captureOf(_ source: StreamSource, staged: Bool) -> CaptureAsk.Of {
        guard case .window(let id) = source else { return .desktop(display: desktopStreamDisplay, sills: desktopOnSills(desktopStreamDisplay)) }
        if staged { return .window(display: stage.scDisplay?.displayID, sills: true) }
        let display = Self.display(under: id)
        return .window(display: display, sills: display.map { desktopOnSills($0) } ?? false)
    }

    // MARK: Bringing the target forward
    //
    // On select, regular mode raises the picked window (`activateAndRaise`, 2026-09-23, Noah: the
    // Mac must show the picked window). A window staged on the virtual display never touches Mac
    // focus on select (a pick that falls back to the real window is regular mode), and neither do
    // the host's own restarts. On interaction, both modes do what a real click does: a click,
    // keystroke or typed text into the streamed window first activates its app, because keys go to
    // the active app's key window and a first click into an inactive app is otherwise eaten as
    // "activate". On the regular path the window is also raised when another window covers the
    // click or scroll point, so the event reaches it and it repaints; on the virtual display a
    // cover can only be a stranger, which is moved off instead. Activation is Accessibility only
    // (the direct NSRunningApplication call is refused from a background process since macOS 14,
    // and a Launch Services "open" trips app-based Focus automations); the app comes up a moment
    // later, so the events that triggered it are held and replayed in order once it is up. A pick always goes
    // through Accessibility. Interaction stays cheap: one frontmost lookup per half second at
    // most, and Accessibility only when the app is not active or a cover is found. An app that
    // lets the activation run into its timeout (a beach ball) gets no further AX calls from
    // either: each would hold the main actor for another second.
    /// Consecutive catalog polls the streamed window has been missing from the list while it may be
    /// entering or leaving full screen: the staged full-screen window, or in regular mode one that was
    /// full screen when last listed or that Sill fitted (`windowsChanged`).
    private var missingPolls = 0
    private var lastRaiseCheck: CFAbsoluteTime = 0
    private var lastActivationAt: CFAbsoluteTime = 0
    /// Input held for an activation, replayed in order once the app is up, each with the device that
    /// sent it (its keys are its own, KeyStrokes); a gesture's chord that arrives meanwhile waits
    /// behind it, so a click just before the gesture lands first. A device the Mac no longer serves, or
    /// one that left while it waited (`gone`), gets only the up of what it holds down (RevokedInput)
    /// and none of its chords; of an Apple Pencil's, only what lets its pen go (PenTablet.stillGoes).
    private enum Held {
        case input(InputEvent, CGRect, KeyStrokes.Device), chord(keyCode: UInt16, flags: UInt64, device: KeyStrokes.Device)
        case pen(PenInput, CGRect, KeyStrokes.Device)
        /// A checked correction, looked at when its turn comes (`lookThenType`).
        case checked(DictatedBreak, NWConnection)
    }
    private var heldInput: [Held] = []
    private var holdUntil: CFAbsoluteTime = 0
    /// How often held input was let go or dropped: a checked correction waiting meanwhile is void (`checkedCorrection`).
    private var heldReleases = 0
    /// Devices that left while input was held: their keys go up after it (`releaseKeys`), and the
    /// buttons of one the Mac no longer served (`revoked`).
    private var leftWhileHeld: [(device: KeyStrokes.Device, revoked: Bool)] = []
    /// How long held input waits for the app to become frontmost before it is replayed anyway.
    private static let activationTimeout: TimeInterval = 0.6

    private func deliver(_ event: InputEvent, in rect: CGRect, from device: KeyStrokes.Device) {
        // Queue while holding, and while anything is still queued, so order is never inverted.
        if !heldInput.isEmpty || CFAbsoluteTimeGetCurrent() < holdUntil { heldInput.append(.input(event, rect, device)); return }
        logClick(event, in: rect)
        inject(event, in: rect, from: device)
    }

    /// TEST ONLY beside the injector: a synthetic host's made-up fields take text as it goes in, not as it came (TextFocusTestHook).
    private func inject(_ event: InputEvent, in rect: CGRect, from device: KeyStrokes.Device) {
        injector.apply(event, in: rect, from: device)
        if textFocus.isTest, case .text(let typed) = event { textFocus.typed(typed) }
    }

    /// The same for an Apple Pencil's message: held in order with the input around it.
    private func deliver(pen: PenInput, in rect: CGRect, from device: KeyStrokes.Device) {
        if !heldInput.isEmpty || CFAbsoluteTimeGetCurrent() < holdUntil { heldInput.append(.pen(pen, rect, device)); return }
        if let event = PenTablet.pointerEvent(for: pen) { logClick(event, in: rect) }
        injector.pen(pen, in: rect, from: device)
    }

    /// `nowhere`: the window it was for did not come to a screen (`comesBack`), so only what lets go of something goes.
    private func releaseHeldInput(nowhere: Bool = false) {
        holdUntil = 0
        heldReleases += 1
        let held = heldInput
        heldInput = []
        for (n, item) in held.enumerated() {
            switch item {
            case .checked(let b, let connection):
                if nowhere || gone(ObjectIdentifier(connection)) || lockReading.locked || currentSourceRect() == nil { dropChecked(connection); continue }
                // It holds the rest anew, until its look is over.
                heldInput = Array(held[(n + 1)...])
                return lookThenType(b, from: connection)
            case .input(let event, let rect, let device):
                // Held for the streamed window's app, which a locked Mac no longer streams (LockPolicy):
                // whoever sent it, only the up of what it holds down still goes, where the pointer is.
                if nowhere || gone(device) || lockReading.locked {
                    if injector.releasesWhatItHolds(event, from: device) { injector.apply(event, in: .null, from: device) }
                    else { Stats.shared.bump(gone(device) ? "in.revoked" : lockReading.locked ? "in.locked" : "in.away") }
                    continue
                }
                logClick(event, in: rect); inject(event, in: rect, from: device)
            case .chord(let keyCode, let flags, let device):
                if gone(device) { Stats.shared.bump("in.revoked"); continue }
                if !lockAllowed.gestures { Stats.shared.bump("in.locked"); continue }   // no gesture at a locked Mac
                injector.chord(keyCode: keyCode, flags: flags)
            case .pen(let pen, let rect, let device):
                // As kind 8's above: only what lets its pen go, where the pointer is.
                if nowhere || gone(device) || lockReading.locked {
                    if injector.penStillGoes(pen) { injector.pen(pen, in: .null, from: device) }
                    else { Stats.shared.bump(gone(device) ? "in.revoked" : lockReading.locked ? "in.locked" : "in.away") }
                    continue
                }
                if let event = PenTablet.pointerEvent(for: pen) { logClick(event, in: rect) }
                injector.pen(pen, in: rect, from: device)
            }
        }
        releaseKeysOfDevicesThatLeft()
    }

    /// A device the Mac no longer serves (`revoked`), or one that left while input was held
    /// (`leftWhileHeld`): of what it sent, only the up of a key or a button it holds down still goes.
    private func gone(_ device: KeyStrokes.Device) -> Bool {
        revoked.contains(device) || leftWhileHeld.contains { $0.device == device }
    }

    /// A device the lock's reading does not let type (LockPolicy.takesInput: an unpaired one at a locked
    /// screen, every one off console): of its input only the up of a key or a button it holds down still
    /// goes, as of a device the Mac no longer serves.
    private func lockedOut(_ device: KeyStrokes.Device) -> Bool {
        let r = lockReading
        return r.locked && !LockPolicy.takesInput(r, paired: sessionPaired(device))
    }

    /// StreamServer marked this device revoked (`closeSessions`). Ignored once it has left (no route):
    /// its identifier may be a later connection's by then.
    private func clientRevoked(_ connection: NWConnection) {
        let id = ObjectIdentifier(connection)
        guard routes[id] != nil else { return }
        markRevoked(id)
    }

    /// RemoteAccess cut these devices off (Remove, Require pairing turned on, Remote Access or internet
    /// access turned off), on the main actor as it decided: each connection whose route `matching`
    /// names is marked now, so its messages still waiting for the main actor (read off the network
    /// while the Mac saved the change, the keychain's write) land nothing either. The server marks each
    /// again as it says goodbye (`clientRevoked`). A connection whose registration still waits here (one
    /// admitted while the Mac was saving the change) is marked as it registers, before any message of it
    /// (RemoteAccess.stillServes, `onClientConnected`).
    private func cutOff(_ matching: (ClientRoute) -> Bool) {
        for (id, route) in routes where matching(route) { markRevoked(id) }
    }

    private func markRevoked(_ id: ObjectIdentifier) {
        guard revoked.insert(id).inserted else { return }
        // Its transfer stops, its partial files deleted (docs/files-plan.md §11).
        files.stop(connection: id, .notPaired, tellPeer: true)
        // A menu choice or fetch of it still waiting for its turn is neither made nor read.
        menus.clientRevoked(id)
        // Its microphone is no longer Sill Microphone's (its kind 48 was dropped as revoked already).
        if let c = connections[id] { microphone?.revoked(c) }
        // Its camera is no longer Sill Camera's (its frames were dropped as revoked already).
        if let c = connections[id] { camera?.revoked(c) }
        // TEST ONLY (SILL_TEST_INPUT_LOG, a synthetic host): where its input stops landing, so a test
        // reads what was posted for it after this line.
        if injector.testLog {
            let device = status.snapshot.devices.first { $0.id == id }
            print("Test input: \(device?.name ?? device?.endpoint ?? "a device") is no longer served: only the up of a key or a button it holds down goes from here on.")
        }
    }

    /// A device left: the keys it still holds down on the Mac go up (InputInjector.releaseKeys), and
    /// the buttons of one the Mac no longer served (`revoked`: RevokedInput.buttonsLetGo), after
    /// whatever of its input is still held for an activation, so no up of its own is overtaken and no
    /// down of its own comes after.
    private func releaseKeys(of device: KeyStrokes.Device) {
        let wasRevoked = revoked.contains(device)
        if !heldInput.isEmpty || CFAbsoluteTimeGetCurrent() < holdUntil { leftWhileHeld.append((device, wasRevoked)); return }
        injector.releaseKeys(of: device, revoked: wasRevoked)
    }

    private func releaseKeysOfDevicesThatLeft() {
        let left = leftWhileHeld
        leftWhileHeld = []
        for (device, wasRevoked) in left { injector.releaseKeys(of: device, revoked: wasRevoked) }
    }

    /// Where a held key's repeat would land now (InputInjector.repeatLanding, KeyRepeat), as a
    /// device's input lands: nowhere while it has nowhere to land (nothing streams, or the source's
    /// rectangle cannot be read: the repeat stops), held while input waits for an app's activation (a
    /// repeat must not go out ahead of it), else on the source.
    private func keyRepeatLanding() -> KeyRepeat.Landing {
        guard currentSourceRect() != nil, !landsElsewhere() else { return .nowhere }
        if !heldInput.isEmpty || CFAbsoluteTimeGetCurrent() < holdUntil { return .held }
        return .lands
    }

    private func raiseIfInteracting(_ event: InputEvent, from device: ObjectIdentifier) {
        // Nothing mid-switch, pick or restart: `active` names the old source until capture has
        // started, and by then a pick has already raised the new window. Raising or activating
        // the old one here would put it back in front of the pick (a flick's momentum scroll keeps
        // arriving through a tap on the switcher). The event itself is still delivered, so no
        // key-up or button-up goes missing.
        guard !switching, case .window(let id) = active else { return }
        // Scroll routes to the window under the cursor whatever the active app is: it only needs
        // uncovering (regular path). Clicks, keys and text need the app active and the window key.
        let needsFocus: Bool
        switch event {
        case .pointer(let action, _, _): guard action == .leftDown || action == .rightDown else { return }; needsFocus = true
        case .scroll: needsFocus = false
        case .scrollGesture(let phase, _, _, _): guard phase == .began else { return }; needsFocus = false
        case .magnify(let phase, _, _, _), .rotate(let phase, _, _, _): guard phase == .began else { return }; needsFocus = false
        case .key(_, let down, _): guard down else { return }; needsFocus = true
        // A switch of the input source is a key too: with macOS's per-window sources it belongs to the app in front.
        case .text, .inputSource: needsFocus = true
        // A key of the function row as its icon says is macOS's own; only dictation writes into the app in front.
        case .specialKey(let name, _): guard SpecialKey(rawValue: name).map(SpecialKeys.needsFocus) == true else { return }; needsFocus = true
        case .combination: needsFocus = true
        }
        let now = CFAbsoluteTimeGetCurrent()
        guard now - lastRaiseCheck > 0.5 else {              // a burst of keys or scroll ticks is one check
            if case .pointer = event { LostInputs.count(.forwardUnlooked, from: device) }
            return
        }
        lastRaiseCheck = now
        let staged = virtualDisplay && stage.isStaged
        guard let pid = staged ? stage.placement?.pid : catalog.window(id: id)?.owningApplication?.processID else {
            LostInputs.count(.forwardUnlisted, from: device)
            return
        }
        // In a Space no screen shows: it comes back first, and what is sent meanwhile waits for it.
        if !staged, isAway(id), let w = catalog.window(id: id) { comesBack(w, at: now); return }
        outOfReach = nil
        // `NSWorkspace.frontmostApplication` is stale in a process without an AppKit run loop
        // (measured: it named an app that had not been active for minutes), so it is only used
        // under that loop (the app; the CLI's --virtual-display). Otherwise the active app is read
        // off the window list: the owner of the topmost layer-0 window. Covered = another app's
        // window under the click point.
        let point = injectorProbePoint(event)
        let cover = point.flatMap { Self.topmostWindow(at: $0) }
        // On the stage, and in the Mac's full screen, the app's own sheet, toolbar or new tab (#366) is not a stranger.
        let covered = cover != nil && cover?.id != id && !((staged || asItIs != nil) && cover?.pid == pid)
        // On the virtual display a cover is a stranger (a window left there by an earlier run):
        // move it off, then the click lands.
        if staged, covered { stage.evictForeignWindows() }
        let notActive = needsFocus && Self.activePID(trustAppKit: appKitLoop) != pid
        guard notActive || covered else { return }
        // A failed activation must not stall every later interaction: one attempt per 2 s.
        guard now - lastActivationAt > 2 else { LostInputs.count(.forwardSoon, from: device); return }
        lastActivationAt = now
        // An app that let the activation run into its timeout gets no more AX calls, each of which
        // would wait out another second; the hold below still applies.
        let answered = notActive ? activate(pid: pid) : true
        // The streamed window must also be the app's key window, or its first click only makes it
        // key (acceptsFirstMouse is false for most controls). Raising lifts it above the cover.
        // One window lookup serves both.
        if answered {
            if staged, let element = stage.placement?.element {
                if needsFocus { WindowSizer.makeKey(element) }
                // A cover the stage could not send anywhere (Sill's display the Mac's only one, #426): lift over it.
                if covered, WindowSizer.raise(element) { Stats.shared.bump("win.raised") }
            } else if let w = catalog.window(id: id), let element = sizer.element(for: w) {
                if needsFocus { WindowSizer.makeKey(element) }
                if covered {
                    if WindowSizer.raise(element) { Stats.shared.bump("win.raised") } else { LostInputs.count(.forwardCovered, from: device) }
                }
            } else if covered {
                LostInputs.count(.forwardCovered, from: device)
            }
        } else if covered, !staged {
            LostInputs.count(.forwardCovered, from: device)
        }
        holdUntil = now + Self.activationTimeout
        Task { @MainActor in
            // Replay as soon as our window is the one under the click (usually 50–200 ms), or at
            // the timeout. On the virtual display nothing can cover it: wait for activation only.
            let deadline = CFAbsoluteTimeGetCurrent() + Self.activationTimeout
            var came = false
            while CFAbsoluteTimeGetCurrent() < deadline {
                let active = Self.activePID(trustAppKit: self.appKitLoop) == pid
                let onTop = staged || point.flatMap { Self.topmostWindow(at: $0) }?.pid == pid
                if active && onTop { came = true; break }
                try? await Task.sleep(for: .milliseconds(20))
            }
            if !came { LostInputs.count(.forwardLate, from: device) }
            self.releaseHeldInput()
        }
    }

    /// A pick in regular mode: the window comes forward on the Mac as if clicked there. Its app is
    /// activated, the window raised to the front and made key, so capture starts on an uncovered
    /// window and typed keys go to it. `raiseIfInteracting`'s throttle is left alone: a click
    /// right after a pick that finds the app not up yet still activates and holds as usual.
    /// Every AX call here is synchronous on the main actor, and a hung app (a beach ball, a
    /// debugger pause) holds every device's input and the catalog for a second per call: raise
    /// and key share one window lookup, and none is made once the activation ran into its timeout.
    private func activateAndRaise(window w: SCWindow) {
        guard let pid = w.owningApplication?.processID else { return }
        guard activate(pid: pid) else {
            print("\(w.owningApplication?.applicationName ?? "?") is not answering Accessibility; its window is not raised.")
            return
        }
        guard let element = sizer.element(for: w) else { return }
        if WindowSizer.raise(element) { Stats.shared.bump("win.raised") }
        WindowSizer.makeKey(element)
    }

    /// Makes `pid` the active app, through Accessibility only: synchronous, and it touches only this
    /// app's ordering. Never through Launch Services: "opening" an already-running app that way
    /// counts as opening it, and it switched on Noah's Work Focus (an app-based Focus automation)
    /// every time (2026-09-22 and 23). If AX refuses, the app stays where it is and the raise below
    /// still runs. False when the app did not answer at all, so the caller makes no further AX
    /// calls into it. Only a call that ran out the whole timeout counts: `.cannotComplete` is also
    /// a quick refusal from a live app, whose window may still take a raise.
    private func activate(pid: pid_t) -> Bool { Self.bringForward(pid: pid) }

    /// `activate`'s ask, from any thread but for Sill's own process.
    nonisolated private static func bringForward(pid: pid_t) -> Bool {
        let timeout: Float = 1.0
        guard let app = AppElement.of(pid, timeout: timeout) else { return false }
        let started = CFAbsoluteTimeGetCurrent()
        let err = AXUIElementSetAttributeValue(app, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        if err == .success {
            Stats.shared.bump("win.activated")
            return true
        }
        Stats.shared.bump("win.activateRefused")
        let timedOut = err == .cannotComplete && CFAbsoluteTimeGetCurrent() - started >= Double(timeout) * 0.9
        if timedOut { Stats.shared.bump("win.axTimeout") }
        return !timedOut
    }

    /// One line per second at most: where a click lands on the Mac and which window is there,
    /// against the one being streamed. The quickest way to see a mapping or ordering problem.
    private var lastClickLog: CFAbsoluteTime = 0
    private func logClick(_ event: InputEvent, in rect: CGRect) {
        guard case .pointer(let action, let x, let y) = event, action == .leftDown || action == .rightDown,
              case .window(let id) = active else { return }
        let now = CFAbsoluteTimeGetCurrent()
        guard now - lastClickLog > 1 else { return }
        lastClickLog = now
        let p = InputLanding.point(x: x, y: y, in: rect, displayScale: streamDisplayScale)
        let top = Self.topmostWindow(at: p)
        // In the Mac's full screen the toolbar, a sheet and a menu are windows of their own, in the picture too.
        let its = asItIs != nil && top != nil && top?.pid == streamedPID?.pid
        let verdict = top?.id == id ? "the streamed window" : its ? "its app's window \(top?.id ?? 0), in the picture"
            : "window \(top.map { String($0.id) } ?? "none"), not the streamed \(id)"
        print("Click at (\(Int(p.x)),\(Int(p.y))) in (\(Int(rect.minX)),\(Int(rect.minY)),\(Int(rect.width))×\(Int(rect.height))) → \(verdict)")
    }

    /// The screen point an interaction lands on (for the topmost-window check); nil for keys.
    private func injectorProbePoint(_ event: InputEvent) -> CGPoint? {
        guard let rect = currentSourceRect() else { return nil }
        switch event {
        case .pointer(_, let x, let y), .scroll(let x, let y, _, _), .scrollGesture(_, let x, let y, _),
             .magnify(_, let x, let y, _), .rotate(_, let x, let y, _):
            return InputLanding.point(x: x, y: y, in: rect, displayScale: streamDisplayScale)
        default: return nil
        }
    }

    /// The on-screen layer-0 window under `point` (any point when nil, i.e. the frontmost normal
    /// window on screen) and its owner, or nil when unknown.
    private static func topmostWindow(at point: CGPoint?) -> NativeTouchTitleBar.Window? {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return nil }
        for info in list {   // front to back
            guard (info[kCGWindowLayer as String] as? Int) == 0,
                  (info[kCGWindowAlpha as String] as? Double ?? 1) > 0,   // invisible overlays are not covers
                  let b = info[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: b as CFDictionary),
                  let id = info[kCGWindowNumber as String] as? CGWindowID,
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t else { continue }
            if let point, !rect.contains(point) { continue }
            return .init(id: id, pid: pid, app: info[kCGWindowOwnerName as String] as? String ?? "", frame: rect)
        }
        return nil
    }

    /// The active app's pid. AppKit's answer only when this process runs the AppKit loop (the
    /// app, or the CLI's --virtual-display); otherwise the owner of the frontmost normal window,
    /// which is what the window server considers active for input.
    private static func activePID(trustAppKit: Bool) -> pid_t? {
        if trustAppKit, let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier { return pid }
        return topmostWindow(at: nil)?.pid
    }

    /// The Resolution knob of the pair that runs: Retina normally; points when the software encoder is
    /// carrying the stream. A capture runs at it held to its display's own scale (CaptureScale).
    private var captureScale: CGFloat { useSoftwareEncoder ? min(scale, 1.0) : scale }

    /// The pixels a point the running pipeline captures at: the knob held to its display's own scale.
    private var streamPixelScale: CGFloat { CaptureScale.effective(knob: captureScale, displayScale: streamDisplayScale) }

    /// A filter's display scale as ScreenCaptureKit gives it (`pointPixelScale`: the scale it draws that
    /// content at), nil when it gives none.
    private static func displayScale(of filter: SCContentFilter) -> CGFloat? {
        CaptureScale.displayScale(pointPixelScale: filter.pointPixelScale)
    }

    /// The display scale ScreenCaptureKit has for `w` as it is, in regular mode: its filter's, made afresh.
    private static func displayScale(of w: SCWindow) -> CGFloat? {
        displayScale(of: SCContentFilter(desktopIndependentWindow: w))
    }

    /// The pixels a point a capture of `w` would run at now, in regular mode: the knob held to the
    /// scale ScreenCaptureKit has for the window as it is.
    private func capturePixelScale(of w: SCWindow) -> CGFloat {
        CaptureScale.effective(knob: captureScale, displayScale: Self.displayScale(of: w))
    }

    /// "Safari — Apple Developer" for the app's menu; just the app for an untitled window.
    private static func menuTitle(for w: SCWindow) -> String {
        let app = w.owningApplication?.applicationName ?? "?"
        let title = w.title ?? ""
        return title.isEmpty ? app : "\(app) — \(title)"
    }

    // MARK: A capture macOS stopped, started again (CaptureRestart)

    /// The rule's state: what streamed when the capture stopped, its tries and its words (CaptureRestart).
    private var captureRestart = CaptureRestart()
    /// The look at the displays while the rule waits for a change of them (`watchDisplaysForCapture`).
    private var captureDisplayWatch: Task<Void, Never>?
    /// TEST ONLY (SILL_TEST_CAPTURE_STOP on a --synthetic host): the test pattern's next starts, scripted, read with
    /// its one line at the first start (`readCaptureScript`); each scripted start's number, the scripted stop due for
    /// the running pattern, and why its last start failed (as `WindowCapture.lastStartFailure` says the real one's).
    private var captureScript: CaptureRestart.Script?
    private var captureScriptRead = false
    private var captureScriptStart = 0
    private var captureScriptStop: Task<Void, Never>?
    private var testStartFailure: Error?

    /// The rule's clock.
    private var restartClock: TimeInterval { ProcessInfo.processInfo.systemUptime }

    private var captureContext: CaptureRestart.Context { captureContext(for: captureRestart.wanted) }

    /// The rule's context for `wanted`: the lock stops it only for what the lock withholds (CaptureRestart.lockStops: a
    /// Desktop while this session's lock screen streams is started again).
    private func captureContext(for wanted: CaptureRestart.Wanted?) -> CaptureRestart.Context {
        CaptureRestart.Context(devices: catalog.clientCount,
                               locked: CaptureRestart.lockStops(wanted, locked: lockReading.locked,
                                                                lockScreenStreams: lockReading == .screenLocked && lockAllowed.display),
                               quitting: shuttingDown)
    }

    private static func restartWanted(_ source: StreamSource) -> CaptureRestart.Wanted? {
        switch source {
        case .none: return nil
        case .desktop: return .desktop
        case .window(let id): return .window(id)
        }
    }

    /// What streams, in the rule's lines: "the whole desktop", or the window's title as the menu has it.
    private func captureWords(_ source: StreamSource) -> String {
        if case .window = source { return status.snapshot.stream?.title ?? "the window" }
        return "the whole desktop"
    }

    /// ScreenCaptureKit's stream stopped by itself after it started (or the test pattern's, TEST ONLY): the rule says
    /// whether it starts again; `active` still names what streamed, so the first try is a restart of it in place.
    private func captureStopped(_ error: Error) async {
        let e = error as NSError
        let wanted = placeholderStreams ? nil : Self.restartWanted(active)
        await applyCaptureDecision(captureRestart.stopped(CaptureRestart.cause(domain: e.domain, code: e.code),
                                                          code: CaptureRestart.codeWords(domain: e.domain, code: e.code),
                                                          wanted: wanted, what: captureWords(active), context: captureContext(for: wanted),
                                                          at: restartClock))
    }

    /// A capture's stream started (WindowCapture's, or the test pattern's): the plan ends, said after tries.
    private func captureRestartStarted() {
        readCaptureScript()
        let decision = captureRestart.started(at: restartClock)
        if let line = decision.line { print(line) }
        showCaptureNote()
    }

    /// A device's pick: something else ends the host's own tries (the person chose); the same source is served as a pick.
    private func captureRestartPicked(_ source: StreamSource) {
        captureRestart.picked(Self.restartWanted(source))
        showCaptureNote()
    }

    /// The rule's words under "… Connected" in the menu (StatusText), and nothing of them once it has none.
    private func showCaptureNote() {
        let note = captureRestart.note
        if status.snapshot.captureNote != note { status.update { $0.captureNote = note } }
    }

    /// What the rule decided: its line, the menu's words, nothing selected (after a switch under way), a try due, and
    /// the displays looked at while it waits for a change of them.
    private func applyCaptureDecision(_ decision: CaptureRestart.Decision) async {
        if let line = decision.line { print(line) }
        showCaptureNote()
        if decision.deselect, active != .none, await waitForSwitch(), active != .none, !shuttingDown {
            await select(.none, why: .captureStopped)
        }
        if let delay = decision.tryIn {
            let plan = captureRestart.plan
            Task { @MainActor [weak self] in
                if delay > 0 { try? await Task.sleep(for: .milliseconds(Int(delay * 1000))) }
                await self?.makeCaptureTry(plan: plan)
            }
        }
        watchDisplaysForCapture()
    }

    /// Waits for a switch under way to end (a select's awaits), as the unlock does; true when none is under way.
    private func waitForSwitch(upTo seconds: TimeInterval = 30) async -> Bool {
        let deadline = restartClock + seconds
        while switching, restartClock < deadline { try? await Task.sleep(for: .milliseconds(20)) }
        return !switching
    }

    /// A try's time came (`plan`, the one it was made for): the windows and the displays looked at afresh, a sleeping
    /// display woken, then what streamed started again through the same `select` a pick goes through (a restart in
    /// place while `active` still names it).
    private func makeCaptureTry(plan: Int) async {
        let free = await waitForSwitch()
        let (number, early) = captureRestart.due(plan: plan, context: captureContext, at: restartClock)
        guard number != nil, let wanted = captureRestart.wanted else { await applyCaptureDecision(early); return }
        func outcome(_ o: CaptureRestart.Outcome) async {
            await applyCaptureDecision(captureRestart.tried(o, context: captureContext, at: restartClock))
        }
        guard free else { print("Capture: a switch under way has not ended in 30 s."); await outcome(.failed(.noAnswer, code: nil)); return }
        // One look at the windows and the displays (never waited for past WindowCatalog.lookAnswer, and made even while
        // an earlier one is unanswered); a test host's test pattern needs none.
        if !synthetic {
            await catalog.refreshWindows(evenUnanswered: true)
            guard catalog.lookAnswered else { await outcome(.failed(.noAnswer, code: nil)); return }
        }
        let source: StreamSource
        switch wanted {
        case .window(let id):
            if catalog.window(id: id) == nil, await catalog.resolveWindow(id: id) == nil { await outcome(.gone); return }
            source = .window(id)
        case .desktop:
            // A closing with no real screen: the select makes Sill's display at once (LidLock.Closing), so it is tried.
            if !synthetic, catalog.display == nil, !lidClosing.atOnce(realScreens: displayWatch.real) {
                wakeDisplayForCapture(wanted, noDisplay: true)
                await outcome(.noDisplay)
                return
            }
            source = .desktop
        }
        wakeDisplayForCapture(wanted, noDisplay: false)
        // The select at once after any switch's end, on this turn of the main actor: never refused.
        guard await waitForSwitch() else { await outcome(.failed(.noAnswer, code: nil)); return }
        if let stop = captureRestart.recheck(context: captureContext) { await applyCaptureDecision(stop); return }
        capture.forgetStartFailure()
        testStartFailure = nil
        await select(source, why: .captureBack)
        if active == source { await outcome(.started); return }
        let failure = (synthetic ? testStartFailure : capture.lastStartFailure).map { $0 as NSError }
        await outcome(.failed(failure.map { CaptureRestart.cause(domain: $0.domain, code: $0.code) } ?? .other("Sill", 0),
                              code: failure.flatMap { CaptureRestart.codeWords(domain: $0.domain, code: $0.code) }))
    }

    /// Before a try: a display that reads asleep (the Desktop's, else the main display), or none on at all, is woken as
    /// a key would wake it (DisplayActivity), for the device whose picture the stop took; not while the lock keeps a
    /// device's activity from waking it. A test host declares nothing: it counts `DisplayWake.dryKey`, and reads its
    /// display asleep only while SILL_TEST_DISPLAY_ASLEEP's file exists.
    private func wakeDisplayForCapture(_ wanted: CaptureRestart.Wanted, noDisplay: Bool) {
        let display = wanted == .desktop ? catalog.desktopDisplayID ?? CGMainDisplayID() : CGMainDisplayID()
        let asleep = synthetic ? testDisplayAsleepFile.map { FileManager.default.fileExists(atPath: $0) } ?? false
            : CGDisplayIsAsleep(display) != 0
        guard CaptureRestart.wakesFirst(displayAsleep: asleep, noDisplay: noDisplay, wakeAllowed: lockAllowed.wakeOnActivity) else { return }
        if synthetic {
            Stats.shared.bump(DisplayWake.dryKey)
            print("Capture: the display reads asleep; a test host wakes nothing (\(DisplayWake.dryKey)).")
            return
        }
        displayActivity.declare(for: status.snapshot.devices.first?.name ?? "a device", .captureRestart,
                                display: noDisplay ? nil : display)
    }

    /// While the rule waits for a change of the displays (none on, or the tries spent), the displays macOS has active are
    /// looked at every `CaptureRestart.displayLook` (CoreGraphics, no ScreenCaptureKit call); a change makes one more
    /// try. It ends by itself once the rule waits no more, and with no device left.
    private func watchDisplaysForCapture() {
        guard captureRestart.watchesDisplays, captureDisplayWatch == nil else { return }
        captureDisplayWatch = Task { @MainActor [weak self] in
            var seen = Set(WindowCatalog.activeDisplayIDs())
            while true {
                try? await Task.sleep(for: .milliseconds(Int(CaptureRestart.displayLook * 1000)))
                guard let self else { return }
                if self.catalog.clientCount == 0 { self.captureRestart.devicesLeft(); self.showCaptureNote() }
                guard self.captureRestart.watchesDisplays else { self.captureDisplayWatch = nil; return }
                let now = Set(WindowCatalog.activeDisplayIDs())
                guard now != seen else { continue }
                seen = now
                await self.applyCaptureDecision(self.captureRestart.displaysChanged(context: self.captureContext, at: self.restartClock))
            }
        }
    }

    /// TEST ONLY: SILL_TEST_CAPTURE_STOP read once, with its line (an ignored one on any host but a --synthetic one).
    private func readCaptureScript() {
        guard !captureScriptRead else { return }
        captureScriptRead = true
        let read = CaptureRestart.Script.read(testHost: synthetic, environment: ProcessInfo.processInfo.environment)
        captureScript = read.script
        if let line = read.line { print(line) }
    }

    /// TEST ONLY (SILL_TEST_CAPTURE_STOP): the script's next step, as the test pattern starts (`startPipeline`): the
    /// start fails with the step's code, or never answers (waited for `Script.hangAnswer`), or it runs and stops by
    /// itself later as ScreenCaptureKit's stream does (`captureStopped`), unless a select replaced it first.
    private func scriptedTestStart() async throws {
        readCaptureScript()
        testStartFailure = nil
        captureScriptStart += 1
        let start = captureScriptStart
        captureScriptStop?.cancel()
        captureScriptStop = nil
        switch captureScript?.next() {
        case nil, .run?:
            break
        case .failStart(let code)?:
            let error = NSError(domain: CaptureRestart.streamErrorDomain, code: code,
                                userInfo: [NSLocalizedDescriptionKey: "The start failed (TEST ONLY: \(CaptureRestart.Script.variable))"])
            testStartFailure = error
            throw error
        case .hang?:
            do {
                try await AnswerWithin.wait(seconds: CaptureRestart.Script.hangAnswer, what: "a start (TEST ONLY)") { (_: @escaping (Result<Void, Error>) -> Void) in }
            } catch {
                testStartFailure = error
                throw error
            }
        case .stopAfter(let seconds, let code)?:
            captureScriptStop = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(Int(seconds * 1000)))
                guard let self, !Task.isCancelled, start == self.captureScriptStart, self.active == .desktop,
                      !self.placeholderStreams, !self.switching else { return }
                await self.syntheticCapture.stop()
                guard start == self.captureScriptStart, !self.switching else { return }
                let error = NSError(domain: CaptureRestart.streamErrorDomain, code: code,
                                    userInfo: [NSLocalizedDescriptionKey: "Stopped by the test (TEST ONLY: \(CaptureRestart.Script.variable))"])
                print("Test capture: the test pattern stopped by itself \(AnswerWithin.words(seconds)) in, with \(code).")
                print("Capture stopped: \(error.localizedDescription)")
                await self.captureStopped(error)
            }
        }
        captureRestartStarted()          // the test pattern's start cannot fail past here
    }

    // MARK: Text focus (kind 64)

    private func textFocusFollow() {
        // Synthetic checks must never inspect the person's focused field (a test host has its own made-up ones,
        // TextFocusTestHook), and the lock's placeholder stands for no app: whatever is frontmost behind it is not
        // what the device sees. Nothing is read while no device wants it.
        let running = active != .none && !placeholderStreams && lockAllowed.pointer && !textFocusTakers.isEmpty
            && (!synthetic || textFocus.isTest)
        if !running {
            textFocus.stopped = active == .none ? .nothingStreams : placeholderStreams ? .lockedPicture : !lockAllowed.pointer ? .locked
                : textFocusTakers.isEmpty ? .nobodyAsks : .testHost
            textFocus.running = false
        }
        let pid: pid_t?
        if case .window(let id) = active {
            if virtualDisplay, let placement = stage.placement, placement.windowID == id {
                pid = placement.pid
            } else {
                pid = catalog.window(id: id)?.owningApplication?.processID
                    ?? (streamedPID?.window == id ? streamedPID?.pid : nil)
            }
        } else { pid = nil }
        textFocus.setSource(active, pid: pid)
        textFocus.running = running
    }

    /// A device that takes kind 64 wants it from now on, or no longer (its switch off, or it left): the Mac's focus is
    /// looked at only while one does, and a device that begins hears what is so now.
    private func textFocusWanted(by connection: NWConnection, _ on: Bool, places: Bool) {
        let id = ObjectIdentifier(connection)
        if on { textFocusTakers.insert(id) } else { textFocusTakers.remove(id); textFocus.left(id) }
        if on, places { textPlaceTakers.insert(id) } else { textPlaceTakers.remove(id) }
        textFocusFollow()
        textFocus.places = !textPlaceTakers.isEmpty
        if on { sendTextFocus(to: connection) }
    }

    /// A device's input on its way to the Mac: a click of one that wants the text focus is judged where it lands.
    private func textFocusInput(_ event: InputEvent, in rect: CGRect, from device: ObjectIdentifier) {
        let wanted = textFocusTakers.contains(device)
        guard wanted || textFocus.isTest, case .pointer(let action, let x, let y) = event, action != .move else { return }
        textFocus.input(event, at: InputLanding.point(x: x, y: y, in: rect, displayScale: streamDisplayScale), by: device, wanted: wanted)
    }

    private func sendTextFocus(to connection: NWConnection) {
        guard lockAllowed.pointer else { return }
        // Always send the current state on joining, even false. StreamServer enforces opt-in.
        server.sendTextFocus(textFocus.current, to: connection, why: textFocus.why?.words, joined: true)
    }

    // MARK: The Mac's menus (MenuMirror; docs/menu-bar-plan.md §4.5)
    //
    // Which app's menus a device is shown: the streamed window's, or on the Desktop the frontmost
    // app's (never Sill's own: a device's "Quit Sill" would end the host). The mirror hears of a
    // change only while a device subscribes; with none, `menuTargetChanged` is one comparison.

    /// The app behind the current source, for the menus: nil for nothing streaming and for Sill, and
    /// while this Mac is locked (LockPolicy: a subscriber's top level is then empty).
    private func menuTarget() -> MenuMirror.Target? {
        guard lockAllowed.actsOnWindows else { return nil }      // none in the off-console view either
        switch active {
        case .none:
            return nil
        case .window(let id):
            if virtualDisplay, let p = stage.placement, p.windowID == id {
                return p.pid == WindowCatalog.ownPID ? nil : menuTarget(pid: p.pid, window: id)
            }
            guard let app = catalog.window(id: id)?.owningApplication, app.processID != WindowCatalog.ownPID else { return nil }
            return menuTarget(pid: app.processID, window: id)
        case .desktop:
            return desktopMenuTarget()
        }
    }

    /// The Desktop's: the frontmost app (AppKit's under its loop, else the owner of the topmost
    /// window; see `activePID`). A synthetic host has none, but for the TEST ONLY hook's process.
    private func desktopMenuTarget() -> MenuMirror.Target? {
        if synthetic {
            guard let pid = testMenuPID, MenuReader.alive(pid) else { return nil }
            return menuTarget(pid: pid)
        }
        guard let pid = Self.activePID(trustAppKit: appKitLoop), pid != WindowCatalog.ownPID else { return nil }
        return menuTarget(pid: pid)
    }

    /// One name for an app whichever source names it (the window list's and AppKit's can differ); a helper's menus are those of the
    /// app its windows are listed under (ShownApp).
    private func menuTarget(pid: pid_t, window: CGWindowID? = nil) -> MenuMirror.Target {
        if let its = catalog.helps(pid) { return MenuMirror.Target(pid: pid, app: its.name, bundleID: its.bundleID, window: window) }
        let app = NSRunningApplication(processIdentifier: pid)
        return MenuMirror.Target(pid: pid, app: app?.localizedName ?? "pid \(pid)", bundleID: app?.bundleIdentifier, window: window)
    }

    /// The source, or the Desktop's frontmost app, may have changed.
    private func menuTargetChanged() {
        guard menus.hasSubscribers else { return }
        menus.setTarget(menuTarget())
    }

    /// Every catalog poll (2 s) while a device is connected: the menus, and a window streaming in
    /// regular mode that moved onto a display of another scale. That keeps its size in points, so the
    /// list does not change and `windowsChanged` never hears of it, and its capture would go on at the
    /// old display's scale (from a 2x display onto a 1x one at Retina: the window in the top-left
    /// quarter of the picture). Only the scale is compared here, never the size, which a list read
    /// before a fit landed can still give at its old value; a resize is `windowsChanged`'s.
    private func catalogPolled() {
        menusPolled()
        // Another keyboard layout since the last list: the caps of a device's own keyboard follow it (KeyLegends).
        if !lockReading.locked, injector.keyLegends() != sentLegends { broadcastList() }
        // A swipe on the Mac left the app in its full screen, or came back to it, with no window of the list changed: what the
        // devices' Desktop button does has (DesktopReturn).
        if !switching, !goingBack, (saidReturns != nil) == desktopReturns(catalog.spaces).isEmpty { broadcastList() }
        // The lid, in case its notification never comes (LidWatcher): a change the last look did not see.
        if lidLooks, testHeadlessFile == nil, let seen = lastDisplaysSeen, WindowCatalog.lidClosed() != seen.lidClosed { lidChanged() }
        // Open Apps on the Virtual Desktop: a waited app listed already but whose window Accessibility did not know yet (or
        // whose first was a splash) is looked at again at each poll, not only when the list changes.
        if !desktopLaunches.isEmpty, !switching, !shuttingDown {
            let listed = Set(catalog.infos.map(\.bundleID))
            Task { @MainActor in _ = await self.desktopLaunchesLooked(listed) }
        }
        if !switching, !shuttingDown, case .window(let id) = active, catalog.tabSwaps[id] != nil {
            Task { @MainActor in _ = await self.followTabSwap(for: id) }
            return
        }
        if virtualDisplay, stage.isStaged {
            pendingStageCaptureRefresh = stage.captureGeneration
            Task { @MainActor in await self.refreshStageCaptureIfNeeded() }
            return
        }
        pendingStageCaptureRefresh = nil
        if followsBroughtApp() { return }
        if followsFullScreen() {
            Task { @MainActor in await self.restartForFullScreen() }
            return
        }
        // One in the Mac's full screen has its display's scale, and one no screen shows none to judge by.
        guard !switching, !shuttingDown, case .window(let id) = active, !(virtualDisplay && stage.isStaged),
              asItIs == nil, !catalog.away.contains(id),
              let w = catalog.window(id: id) else { return }
        // Moved to a display of another scale, or of a refresh rate its stream is held to (one off every display, minimized
        // say, keeps the rate it runs at).
        let hz = Self.displayHz(under: id)
        guard capturePixelScale(of: w) != streamPixelScale
                || (hz != nil && DesktopDisplays.rate(effectiveFPS, refreshHz: hz) != fps) else { return }
        Task { @MainActor in
            guard !self.switching, self.active == .window(id) else { return }
            await self.select(.window(id))
        }
    }

    /// A changed allowlist goes through select's stop/start, never a running SCStream update.
    /// Nothing suspends between judging the active stage and entering that serialized path.
    private func refreshStageCaptureIfNeeded() async {
        guard !switching else { return }             // select's defer drains the latest look
        guard let epoch = pendingStageCaptureRefresh else { return }
        pendingStageCaptureRefresh = nil
        guard !shuttingDown, catalog.clientCount > 0, lockAllowed.virtualDisplay,
              virtualDisplay, stage.isStaged, stage.captureGeneration == epoch,
              case .window(let id) = active, stage.placement?.windowID == id,
              stage.captureMembershipChanged else { return }
        await select(.window(id))
    }

    /// Sill's display goes once a real screen has worked two seconds (HeadlessDesktopPolicy.Watch.release), the lid
    /// closed and a device connected too: it exists only while no real screen works. Asked at every display change
    /// (macOS's reconfiguration callback, which fires with no device connected too), when the last device leaves, and
    /// at the end of the two seconds (`scheduleReleaseCheck`). The Desktop restarts on the real screen first, so its
    /// capture never loses the display under it, then Sill's display goes and macOS brings the windows it moved there
    /// back. Removing it is a display change, which macOS may lock a closed-lid Mac on (the reason the rule before
    /// this kept it while a device worked with the lid shut); a real screen works then, so the password typed on a
    /// device works there as in 0.6.1. A display that a device shows as its Virtual Desktop never goes this way: it stays
    /// as that (`headlessStaysAsVirtualDesktop`, #576).
    private func releaseHeadlessDisplayIfDone() {
        // The Virtual Desktop's own rules govern it while it is that (VirtualDesktopLife: a real screen works then).
        guard hasHeadlessDisplay, !releasingHeadless, !shuttingDown, desktopLife.role != .virtualDesktop else { return }
        lookAtDisplays()
        switch displayWatch.release(now: CFAbsoluteTimeGetCurrent()) {
        case .keep:
            releaseCheck?.cancel(); releaseCheck = nil
            return
        case .wait(let until):
            scheduleReleaseCheck(at: until)
            return
        case .release:
            releaseCheck?.cancel(); releaseCheck = nil
        }
        releasingHeadless = true
        Task { @MainActor in
            defer { self.releasingHeadless = false; self.catalog.keepsSills = self.sillsFirst }
            // A switch under way first (a pick, a restart): `select` would return at once, and the display
            // would go from under the capture that switch starts. At most 5 s.
            for _ in 0..<100 where self.switching { try? await Task.sleep(for: .milliseconds(50)) }
            // A device shows it as its Virtual Desktop: it stays, the main place given back to the screen (#576).
            if await self.headlessStaysAsVirtualDesktop() { return }
            // Looked at again after the wait: a screen that went meanwhile keeps the display, and the Desktop on it.
            guard self.releaseStillDue() else { return }
            // Only while the Desktop streams does the capture move to the real screen first; otherwise nothing
            // captures Sill's display.
            if self.active == .desktop {
                self.catalog.keepsSills = false
                // The look first: a fresh one still has the fallback display as the Desktop's (11:38:45, 2026-11-02).
                await self.catalog.refreshWindows()
                for _ in 0..<100 where self.switching { try? await Task.sleep(for: .milliseconds(50)) }
                if self.active == .desktop, self.releaseStillDue() {
                    await self.select(.desktop)
                }
            }
            guard self.hasHeadlessDisplay, self.releaseStillDue() else {
                // Kept after all (the screen went again during the restart): the Desktop goes back to it.
                self.catalog.keepsSills = self.sillsFirst
                for _ in 0..<100 where self.switching { try? await Task.sleep(for: .milliseconds(50)) }
                if self.active == .desktop { await self.catalog.refreshWindows(); await self.select(.desktop) }
                return
            }
            self.removeHeadlessDisplay()
        }
    }

    /// Whether Sill's display comes first among the Desktop's (WindowCatalog.keepsSills): while it exists as a Mac with no
    /// screen's. As the Virtual Desktop, which it can become during its release, it comes after the screens.
    private var sillsFirst: Bool { hasHeadlessDisplay && desktopLife.role != .virtualDesktop }

    /// The release's rule on a fresh look; never for the Virtual Desktop (a device may have stepped onto it meanwhile).
    private func releaseStillDue() -> Bool {
        lookAtDisplays()
        lookAtVirtualDesktop()
        return desktopLife.role != .virtualDesktop && displayWatch.release(now: CFAbsoluteTimeGetCurrent()) == .release
    }

    /// One look at `time`, the end of a real screen's two seconds (`Watch.release`'s wait); a newer ask replaces it.
    private func scheduleReleaseCheck(at time: Double) {
        releaseCheck?.cancel()
        releaseCheck = Task { @MainActor in
            try? await Task.sleep(for: .seconds(max(0, time - CFAbsoluteTimeGetCurrent()) + 0.01))
            guard !Task.isCancelled else { return }
            self.releaseCheck = nil
            self.releaseHeadlessDisplayIfDone()
        }
    }

    private func removeHeadlessDisplay(line: String = "Headless display: a display is online again; removed the virtual Desktop display.") {
        let said = testHeadlessMade && headlessDisplay == nil
        displays.remove(.desktop)
        desktopLife.removed(at: CFAbsoluteTimeGetCurrent())     // a change of the Desktop's display, for the spacing
        headlessHz = nil
        testVirtualDisplay = nil
        testDisplayHDR = nil
        status.update { $0.sillDisplay = nil }
        lookAtDisplays(changed: true)
        print(line + (said ? " (TEST ONLY: none was made.)" : ""))
    }

    /// Sill's display goes at once, not after a real screen's two seconds (`Watch.release`), with `line`, while `still`
    /// holds after a switch under way (at most 5 s); never while its release is under way, which ends it anyway:
    /// - off console (docs/virtual-desktop-plan.md §2 and §10, LockPolicy.makesDesktopDisplay): it would be the displays
    ///   of the user now on the screen, and a Sill in their session would make one of its own beside it, of the same
    ///   identity. Off console the Desktop streams the placeholder, which captures no display; with the off-console view
    ///   it streams the main display, so it starts again, once, on what is left. Back on the console with no screen, the
    ///   Desktop asks for it again and it is made two seconds after the return (`Watch.cameBack`);
    /// - its switch turned off in Settings › Virtual Display (`headlessSwitched`): the Desktop starts again, once, on what
    ///   macOS shows (its stand-in on a Mac with no screen), and none is made until the switch is on again.
    private func removeHeadlessAtOnce(line: String, still: () -> Bool) async {
        for _ in 0..<100 where switching { try? await Task.sleep(for: .milliseconds(50)) }
        // Not the Virtual Desktop: its own rules remove it (off console at once, its switch: `lookAtVirtualDesktop`).
        guard hasHeadlessDisplay, !releasingHeadless, !shuttingDown, desktopLife.role != .virtualDesktop, still() else { return }
        releaseCheck?.cancel(); releaseCheck = nil
        catalog.keepsSills = false
        removeHeadlessDisplay(line: line)
        guard active == .desktop, !placeholderStreams, !switching else { return }
        await catalog.refreshWindows()
        await select(.desktop)
    }

    /// macOS's display changes (the lid opened, a monitor plugged in, back from a user switch), for the darkening first
    /// (rule 13: the black follows the screens before anything here looks; Sill.app's DisplayChanges, PrivacyScreen's
    /// `displaysReconfigured`, nothing on any other host), then for the watch, for `releaseHeadlessDisplayIfDone` and for
    /// the Desktop's display (`followDesktopDisplay`): SillDisplays' one reconfiguration callback, never removed, its
    /// context unretained: safe only while one coordinator (and its SillDisplays) lives as long as the process, which
    /// AppModel and the CLI each make once (the assessment of 2026-11-18, note 11); a second coordinator would need it
    /// undone first.
    private func watchDisplayChanges() {
        displays.watchReconfiguration { [weak self] in
            guard let self else { return }
            self.darken.displaysReconfigured()
            MainWork.began("a change of this Mac's displays")
            self.lookAtDisplays(changed: true)
            self.lookAtWaitingStage()               // the last screen went (StageWait)
            self.numbersChanged()                   // the displays' numbers, once they are quiet (DisplayNumbers)
            self.arrangeMain()                      // put back before the never-main rule reads the main display
            self.lookAtVirtualDesktop()             // its role, the never-main rule (VirtualDesktopLife)
            self.releaseHeadlessDisplayIfDone()
            self.lookAtLid()
            await self.followDesktopDisplay(look: true)
        }
    }

    // MARK: The displays' numbers, and the stage's wait (DisplayNumbers, #357; StageWait, #333)

    /// Whether the stage's display may be there with no window on it now (StageWait).
    private func stageMayWait(desktop: Bool) -> Bool {
        let asksForSills = catalog.virtualDesktopStop && catalog.desktopDisplayUUID == DesktopDisplays.virtualDesktopChoice
        return StageWait.waits(.init(desktop: desktop, devices: catalog.clientCount, allowed: lockAllowed.virtualDisplay,
                                     realScreens: displayWatch.real, sillsDesktop: hasHeadlessDisplay || asksForSills,
                                     shares: displays.sharing(.stage) != nil,
                                     isMain: stage.display.map { $0.displayID != 0 && CGMainDisplayID() == $0.displayID } ?? false))
    }

    /// The stage's display, waiting empty for the next pick, goes at once when something speaks against it now.
    private func lookAtWaitingStage() {
        if stage.waits, !stageMayWait(desktop: (selecting?.target ?? active) == .desktop) { stage.destroyDisplay() }
    }

    /// This Mac's displays changed: their numbers are looked at once they have been quiet for a moment (a dock's monitors
    /// come one after the other).
    private func numbersChanged() {
        guard !synthetic, appKitLoop else { return }
        displaysChangedAt = MainWork.uptime()
        scheduleNumbersLook(in: DisplayNumbers.settles + 0.05)
    }

    private func scheduleNumbersLook(in seconds: Double) {
        numbersLook?.cancel()
        numbersLook = Task { @MainActor in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self.numbersLook = nil
            self.lookAtNumbers()
        }
    }

    /// The numbers in the log while a display of Sill's is there (a line when they changed), and what a number that another
    /// display has now asks for: the streamed window's display is made again, the Virtual Desktop too (VirtualDesktopLife's
    /// `shares`), and an empty one goes (StageWait).
    private func lookAtNumbers() {
        guard !shuttingDown else { return }
        guard !switching else { scheduleNumbersLook(in: 0.5); return }
        if let line = DisplayNumbers.numbersLine(displays.numbers()), line != numbersSaid {
            print(line)
            numbersSaid = line
        }
        lookAtWaitingStage()
        lookAtVirtualDesktop()
        guard Self.isWindow(active), stage.isStaged, let d = stage.display, let other = displays.sharing(.stage) else { return }
        print(DisplayNumbers.cameLine(mine: d.displayID, other: other))
        Task { @MainActor in
            await self.stage.leaveFullScreenIfNeeded()          // the display goes from under a full-screen window otherwise
            await self.select(self.active)
        }
    }

    /// Another display has the Virtual Desktop's number, and this Mac's displays are quiet (`numbersChanged`'s look).
    private var virtualDesktopShares: Bool {
        MainWork.uptime() - displaysChangedAt >= DisplayNumbers.settles && displays.sharing(.desktop) != nil
    }

    /// Another of Sill's displays had its number for a moment, and macOS reads no mode of it since (SillDisplays.unread), on displays
    /// that are quiet.
    private var virtualDesktopUnread: Bool { MainWork.uptime() - displaysChangedAt >= DisplayNumbers.settles && displays.unread(.desktop) }

    // MARK: The closed lid (LidLock; Noah, 2026-12-15)

    /// Whether this host follows the lid: a Mac's own, or a test host's scripted one (SILL_TEST_HEADLESS's `lid closed`);
    /// never a synthetic host without that file, which would read this Mac's own lid.
    private var lidLooks: Bool { !synthetic || testHeadlessFile != nil }

    /// The lid's notification (LidWatcher) and the Lock Screen setting's first reading. Never removed, as
    /// `watchDisplayChanges`.
    private func watchLid() {
        guard lidLooks else { return }
        if testHeadlessFile == nil {
            lidWatcher = LidWatcher { [weak self] in Task { @MainActor in self?.lidChanged() } }
            if lidWatcher == nil { print("Lid: macOS's lid notification is not available; the lid is read every 2 s while a device is connected.") }
        }
        refreshLidPassword()
        lookAtDisplays()
        lookAtLid()                  // the lid at launch: closed already is no closing (LidLock.Watch)
    }

    /// The lid opened or closed. Opening it may change no display (a closed lid's screen can stay online, so macOS's
    /// reconfiguration callback never fires): everything a display change looks at is looked at here, Sill's display
    /// for a Mac with no screen first (Noah's try of 2026-12-15: it stayed after the lid opened until a window was
    /// picked, and the device's Desktop button kept one stop).
    private func lidChanged() {
        guard lidLooks, !shuttingDown else { return }
        lookAtDisplays(changed: true)
        // One line a change: macOS sends the lid's notification at a wake too (22:58:52 and 22:58:59, one closing).
        let closed = lastDisplaysSeen?.lidClosed == true
        if closed != lidSaid { print("Lid: \(closed ? "closed" : "opened").") }
        lidSaid = closed
        if closed { refreshLidPassword() }     // a setting changed since is the next closing's
        if closed { keepPictureThroughLid(.closing) } else { endLidAwake() }
        arrangeMain()
        lookAtVirtualDesktop()
        releaseHeadlessDisplayIfDone()
        lookAtLid()
        Task { @MainActor in await self.followDesktopDisplay(look: true) }
    }

    /// LidLock.Watch's look: the lid as the last look read it, the real screens as #533 counts them, the console and
    /// the Lock Screen setting; a lock goes through the privacy lock's locker (only Sill.app itself locks), a wait
    /// looks again at its end. Also sends the devices' list again when its `lockOnSills` would change.
    private func lookAtLid() {
        guard lidLooks, !shuttingDown, let seen = lastDisplaysSeen else { return }
        let mac: LidLock.Mac
        if !lockGate.established {
            mac = .unknown
        } else {
            switch lockReading {
            case .unlocked: mac = .unlocked
            case .screenLocked: mac = .locked
            case .offConsole: mac = .offConsole
            }
        }
        switch lidLock.look(lidClosed: seen.lidClosed, realScreens: displayWatch.real, mac: mac, password: lidPassword,
                            at: CFAbsoluteTimeGetCurrent()) {
        case .none:
            lidCheck?.cancel(); lidCheck = nil
        case .wait(let until):
            lidCheck?.cancel()
            lidCheck = Task { @MainActor in
                try? await Task.sleep(for: .seconds(max(0, until - CFAbsoluteTimeGetCurrent()) + 0.01))
                guard !Task.isCancelled else { return }
                self.lidCheck = nil
                self.lookAtDisplays()
                self.lookAtLid()
            }
        case .lock(let line):
            lidCheck?.cancel(); lidCheck = nil
            privacy.lockForLid(line)
        }
        if lockOnSillsNow != lockOnSillsSent, catalog.clientCount > 0 { broadcastList() }
    }

    /// `WindowList.lockOnSills` now (LidLock.typesBlind).
    private var lockOnSillsNow: Bool {
        LidLock.typesBlind(screenLocked: lockReading == .screenLocked, desktopOnSills: desktopOnSills(catalog.display?.displayID),
                           realScreens: displayWatch.real)
    }

    /// The person's Lock Screen setting (`sysadminctl -screenLock status`, no privilege), read off the main actor at
    /// launch and at each closing, at most 3 s; a test host's is not known (it locks at once, in its dry run).
    private func refreshLidPassword() {
        guard !synthetic else { return }
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/sbin/sysadminctl")
            p.arguments = ["-screenLock", "status"]
            let pipe = Pipe()
            p.standardOutput = pipe
            p.standardError = pipe
            guard (try? p.run()) != nil else { return }
            let deadline = Date().addingTimeInterval(3)
            while p.isRunning, Date() < deadline { usleep(20_000) }
            if p.isRunning { p.terminate(); return }
            let text = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            let read = LidLock.password(sysadminctl: text)
            Task { @MainActor in
                guard let self else { return }
                if read != self.lidPassword { print(LidLock.passwordLine(read)) }
                self.lidPassword = read
                self.lookAtLid()
            }
        }
    }

    /// LidLock.arrangement: while no real screen works, Sill's Desktop display is made the main display (where the lock
    /// screen's password field goes), for this app only, every display shifted alike; the origins go back as soon as a
    /// real screen works or Sill's display goes. Never on a test host (it has no display of its own to move), never
    /// while Sill's display is being released (its end is a display change, which looks again).
    private func arrangeMain() {
        guard !synthetic, appKitLoop, !shuttingDown else { return }
        let sills = headlessDisplay.flatMap { $0.displayID != 0 && CGDisplayIsOnline($0.displayID) != 0 ? $0.displayID : nil }
        let main = CGMainDisplayID()
        switch LidLock.arrangement(sills: sills, main: main, realScreens: displayWatch.real, madeMain: mainOrigins != nil,
                                   tried: mainTried) {
        case .leave:
            return
        case .restore:
            restoreMain()
        case .makeMain(let id, let was):
            guard !releasingHeadless else { return }
            mainTried = id
            let online = WindowCatalog.onlineDisplayIDs()
            let origins = Dictionary(online.map { ($0, CGDisplayBounds($0).origin) }, uniquingKeysWith: { a, _ in a })
            guard let shifted = LidLock.shifted(origins, to: id) else { return }
            let code = Self.configureOrigins(shifted)
            if code == 0 { mainOrigins = origins }
            print(LidLock.madeMainLine(sills: id, was: was, ok: code == 0, code: code))
        }
    }

    /// The closing's picture (LidLock.keepsPicture): with the lid just closed and no real screen left, or at any wake
    /// after, while a device is shown this Mac, Sill's display is made at once (no settle: `ensureHeadlessDisplayIfNeeded`
    /// reads `lidClosing`) and this Mac held awake for it (`LidAwake`, at most LidLock.awakeCap, ended two seconds after
    /// the display is up, when the lid opens, or at Quit). The Desktop then moves onto it (`followDesktopDisplay`, from
    /// the display change), or its capture's restart selects it (CaptureRestart.lockStops); a window gives way to the
    /// lock screen there as at any lock. A test host with SILL_TEST_HEADLESS says the display, and holds nothing.
    private func keepPictureThroughLid(_ moment: LidLock.Moment) {
        guard lidLooks, !shuttingDown, !lidMaking, !hasHeadlessDisplay,
              lidClosing.atOnce(realScreens: displayWatch.real), catalog.clientCount > 0 else { return }
        let showing = active != .none || placeholderStreams || captureRestart.wanted != nil
        guard LidLock.keepsPicture(atOnce: true, devices: catalog.clientCount, showing: showing, sills: false,
                                   gate: headlessGateAllows(screens: false)) else { return }
        lidMaking = true
        print(LidLock.keepsPictureLine(moment))
        if !synthetic, lidAwake == nil { lidAwake = LidAwake(reason: "Sill: a device's picture moves to Sill's display (the lid closed)") }
        lidAwakeEnd?.cancel()
        lidAwakeEnd = Task { @MainActor in
            try? await Task.sleep(for: .seconds(LidLock.awakeCap))
            guard !Task.isCancelled else { return }
            self.lidAwake = nil
        }
        Task { @MainActor in
            await self.ensureHeadlessDisplayIfNeeded()
            self.lidMaking = false
            if self.lidAwake != nil {
                self.lidAwakeEnd?.cancel()
                self.lidAwakeEnd = Task { @MainActor in
                    try? await Task.sleep(for: .seconds(2))      // the display's own presence holds it from here
                    guard !Task.isCancelled else { return }
                    self.lidAwake = nil
                }
            }
            // The Desktop on its old screen still (its capture not yet stopped, or stopped with no try due): onto Sill's.
            guard self.active == .desktop, !self.switching, !self.placeholderStreams,
                  let made = self.headlessDisplay?.displayID, made != 0, self.desktopStreamDisplay != made else { return }
            await self.select(.desktop)
        }
    }

    /// The hold ends (the lid opened, Quit).
    private func endLidAwake() {
        lidAwakeEnd?.cancel()
        lidAwakeEnd = nil
        lidAwake = nil
    }

    /// The origins from before Sill made its display main, for the displays still online (also at Quit).
    private func restoreMain() {
        guard let recorded = mainOrigins else { return }
        mainOrigins = nil
        mainTried = nil
        let back = LidLock.restored(recorded, online: WindowCatalog.onlineDisplayIDs())
        let code = back.isEmpty ? 0 : Self.configureOrigins(back)
        print(LidLock.restoredLine(main: CGMainDisplayID(), ok: code == 0, code: code))
    }

    /// Each display at its origin, in one configuration for this app only (macOS undoes it when Sill exits, a crash
    /// too), or one that macOS keeps for this set of displays (`remember`: MainDisplay, the Mac's screens where the person
    /// has them). A display that mirrors another is left out: an origin of its own would take it out of its mirror set
    /// (CGDisplayConfiguration.h). CoreGraphics' code, 0 on success.
    private static func configureOrigins(_ origins: [UInt32: CGPoint], remember: Bool = false) -> Int32 {
        var config: CGDisplayConfigRef?
        let begun = CGBeginDisplayConfiguration(&config)
        guard begun == .success else { return begun.rawValue }
        for (id, o) in origins where CGDisplayMirrorsDisplay(id) == kCGNullDirectDisplay {
            let set = CGConfigureDisplayOrigin(config, id, Int32(o.x.rounded()), Int32(o.y.rounded()))
            guard set == .success else { CGCancelDisplayConfiguration(config); return set.rawValue }
        }
        return CGCompleteDisplayConfiguration(config, remember ? .permanently : .forAppOnly).rawValue
    }

    /// A wake (the Mac, or its displays): a failed home listener is tried at once (ListenerRetry); what this session
    /// sees may still be changing, so Sill's display waits
    /// (`Watch.cameBack`). The screens' sleep and wake (macOS's display sleep, NSWorkspace's screensDidSleep and
    /// screensDidWake): Sill's display is never made while they sleep, and the wake asks again (`Watch.make`'s
    /// `.asleep`, `screensWoke`). A test host with SILL_TEST_HEADLESS takes its screens from its file alone, never
    /// from this Mac's. Never removed, as `watchDisplayChanges`.
    private func watchWakes() {
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification, NSWorkspace.screensDidSleepNotification] {
            _ = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                MainWork.began("a wake, or the screens' sleep")
                let sleep = note.name == NSWorkspace.screensDidSleepNotification
                let screens = sleep || note.name == NSWorkspace.screensDidWakeNotification
                let woke = note.name == NSWorkspace.didWakeNotification
                Task { @MainActor in
                    // A home listener that failed around the sleep is tried now (ListenerRetry, issue #318).
                    if woke { self?.server.retryFailedListenerNow() }
                    // Its Bonjour registration is set again shortly (ServiceRefresh: a Mac shown as Remote at home).
                    if woke { self?.server.refreshRegistration(.woke) }
                    guard let self, self.testHeadlessFile == nil else { return }
                    if !sleep { self.displayWatch.cameBack(at: CFAbsoluteTimeGetCurrent()) }
                    // Any wake with the lid closed after a closing: Sill's display at once (LidLock.Closing).
                    if !sleep { self.lookAtDisplays(); self.keepPictureThroughLid(.wake) }
                    guard screens else { return }
                    self.screensSaidAsleep = sleep
                    self.lookAtDisplays()
                }
            }
        }
    }

    /// The screens woke (a look found them awake after asleep: NSWorkspace's screensDidWake, a test host's file). A
    /// Desktop that streams with no real screen and no Sill's display (macOS's stand-in: Sill's display waited for the
    /// wake, `Watch.Make.asleep`) starts again, so Sill's display is made two seconds after the wake if no real screen
    /// came back with it (HeadlessDesktopPolicy.desktopAgainAtWake). Nothing streaming is left to the device's own
    /// requests. A switch under way first, at most 5 s: its select may have judged before the wake.
    private func screensWoke() {
        saidWaitsForWake = false
        Task { @MainActor in
            for _ in 0..<100 where self.switching { try? await Task.sleep(for: .milliseconds(50)) }
            guard !self.switching, !self.shuttingDown, !self.releasingHeadless else { return }
            self.lookAtDisplays()           // after the wait: the displays as they are now
            guard HeadlessDesktopPolicy.desktopAgainAtWake(streamsDesktop: self.active == .desktop, sills: self.hasHeadlessDisplay,
                                                           gate: self.headlessGateAllows()) else { return }
            await self.select(.desktop)
        }
    }

    /// TEST ONLY (SILL_TEST_HEADLESS): a change of the test's file is a display change, as macOS's callback says one
    /// (none fires for a file): read every 0.1 s on a test host that has the file, never on any other.
    private func watchTestHeadless() {
        guard let path = testHeadlessFile else { return }
        // The `screens asleep` line's coming and going are macOS's two notifications (screensDidSleep, screensDidWake):
        // read once now, before the first look, then at each change.
        let initial = HeadlessDesktopPolicy.testHeadlessList((try? String(contentsOfFile: path, encoding: .utf8)) ?? "").screensAsleep
        screensSaidAsleep = initial
        Task { @MainActor in
            var last: String?
            var saidAsleep = initial
            while !self.shuttingDown {
                let text = (try? String(contentsOfFile: path, encoding: .utf8)) ?? ""
                if let last, last != text {
                    let said = HeadlessDesktopPolicy.testHeadlessList(text).screensAsleep
                    if said != saidAsleep { saidAsleep = said; self.screensSaidAsleep = said }
                    self.lookAtDisplays(changed: true)
                    self.lookAtVirtualDesktop()
                    self.releaseHeadlessDisplayIfDone()
                    self.lookAtLid()
                }
                last = text
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    /// Every catalog poll (2 s) while a device is connected.
    private func menusPolled() {
        guard menus.hasSubscribers else { return }
        if active == .desktop { menuTargetChanged() }
        menus.catalogPolled()
    }

    /// A device's click or key on the Desktop can bring another app forward (50–200 ms later): its
    /// menus are looked at again 0.3 s after, at most once per 0.5 s.
    private func desktopInputMayActivate(_ event: InputEvent) {
        guard active == .desktop, menus.hasSubscribers, !menuFrontCheckPending else { return }
        switch event {
        case .pointer(let action, _, _): guard action == .leftDown || action == .rightDown else { return }
        case .key(_, let down, _): guard down else { return }
        case .combination: break
        default: return
        }
        menuFrontCheckPending = true
        let wait = max(0.3, menuFrontCheckAt + 0.5 - CFAbsoluteTimeGetCurrent())
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(wait))
            self.menuFrontCheckPending = false
            self.menuFrontCheckAt = CFAbsoluteTimeGetCurrent()
            if self.active == .desktop { self.menuTargetChanged() }
        }
    }

    /// Under the AppKit loop (Sill.app, the CLI's --virtual-display), while a device subscribes:
    /// the Desktop's menus follow an app activated on the Mac at once, not at the next poll.
    private func watchFrontmostApp(_ on: Bool) {
        guard appKitLoop else { return }
        if on, frontmostObserver == nil {
            frontmostObserver = NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: nil) { [weak self] _ in
                Task { @MainActor in
                    guard let self, self.active == .desktop else { return }
                    self.menuTargetChanged()
                }
            }
        } else if !on, let observer = frontmostObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            frontmostObserver = nil
        }
    }

    /// Before a menu of a window source is read or one of its items pressed: its app active and the
    /// window key, as a click from the device makes them (`raiseIfInteracting`: Accessibility only,
    /// one activation attempt per 2 s, never Launch Services). An inactive app's states differ (its
    /// Copy, Close and Minimize read disabled: the probe), and a press must act on the streamed
    /// window, not another of the app's. No raise: a menu needs the app active, not the window
    /// uncovered. True when the app is frontmost as this returns. The Desktop's app is frontmost
    /// already, and a synthetic host's hook is never activated: true at once for both and for
    /// nothing. During a switch (`active` still names the old source) nothing is activated.
    private func focusForMenus() async -> Bool {
        guard case .window(let id) = active else { return true }
        let staged = virtualDisplay && stage.isStaged
        guard let pid = staged ? stage.placement?.pid : catalog.window(id: id)?.owningApplication?.processID else { return false }
        let frontmost = Self.activePID(trustAppKit: appKitLoop) == pid
        if switching { return frontmost }
        // In a Space no screen shows: its menus act on what its app has in front, so it comes back first.
        if !staged, isAway(id), let w = catalog.window(id: id) { return await bringSpaceForward(w) }
        var answered = true
        if !frontmost {
            let now = CFAbsoluteTimeGetCurrent()
            guard now - lastActivationAt > 2 else { return false }
            lastActivationAt = now
            answered = activate(pid: pid)
        }
        // An app that let the activation run into its timeout gets no more AX calls from here.
        guard answered else { return false }
        if staged, let element = stage.placement?.element {
            WindowSizer.makeKey(element)
        } else if let w = catalog.window(id: id), let element = sizer.element(for: w) {
            WindowSizer.makeKey(element)
        }
        if frontmost { return true }
        let deadline = CFAbsoluteTimeGetCurrent() + Self.activationTimeout
        while CFAbsoluteTimeGetCurrent() < deadline {
            if Self.activePID(trustAppKit: appKitLoop) == pid { return true }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return Self.activePID(trustAppKit: appKitLoop) == pid
    }

    /// TEST ONLY: `SILL_TEST_KEYFRAME_IGNORE=<n>`, honoured only by a --synthetic host, with the one
    /// line `start` prints about it. Nothing, and no line, without it.
    static func keyframeIgnoreHook(synthetic: Bool, environment env: [String: String]) -> (count: Int, line: String?) {
        guard let raw = env["SILL_TEST_KEYFRAME_IGNORE"], !raw.isEmpty else { return (0, nil) }
        let shown = SafeText.label(raw, limit: 32)
        guard synthetic else { return (0, "SILL_TEST_KEYFRAME_IGNORE=\(shown) ignored: only a --synthetic host takes it.") }
        guard let n = Int(raw), n > 0 else { return (0, "SILL_TEST_KEYFRAME_IGNORE=\(shown) ignored: a number of requests, 1 or more.") }
        let which = n == 1 ? "the first keyframe request (kind 44)" : "the first \(n) keyframe requests (kind 44)"
        return (n, "Test keyframes: \(which) ignored, as a Mac from before kind 44 skips every one (SILL_TEST_KEYFRAME_IGNORE).")
    }

    /// TEST ONLY: `SILL_TEST_DESKTOP_FAIL=<n>`, honoured only by a --synthetic host, with the one line
    /// `start` prints about it. Nothing, and no line, without it.
    static func desktopFailHook(synthetic: Bool, environment env: [String: String]) -> (count: Int, line: String?) {
        guard let raw = env["SILL_TEST_DESKTOP_FAIL"], !raw.isEmpty else { return (0, nil) }
        let shown = SafeText.label(raw, limit: 32)
        guard synthetic else { return (0, "SILL_TEST_DESKTOP_FAIL=\(shown) ignored: only a --synthetic host takes it.") }
        guard let n = Int(raw), n > 0 else { return (0, "SILL_TEST_DESKTOP_FAIL=\(shown) ignored: a number of starts, 1 or more.") }
        let which = n == 1 ? "the first start of the Desktop's capture fails" : "the first \(n) starts of the Desktop's capture fail"
        return (n, "Test Desktop: \(which), as ScreenCaptureKit's \"The stream is nil\" did on 2026-10-28 (SILL_TEST_DESKTOP_FAIL).")
    }

    /// TEST ONLY: `SILL_TEST_MAKE_GUARD=<folder>` gives a test host the guard for #380 (DisplayMakeGuard) in a folder of
    /// its own, the count in a file beside the marker, so a gate trips it with a marker it writes there and never
    /// touches Sill.app's; with SILL_TEST_HEADLESS its said display is made inside the marker as Sill.app's would be.
    /// Honoured only by a test host (DoorPolicy.isTestHost); anywhere else one line says it is ignored.
    static func makeGuardHook(environment env: [String: String], testHost: Bool) -> (store: DisplayMakeGuard.Store?, line: String?) {
        guard let raw = env["SILL_TEST_MAKE_GUARD"], !raw.isEmpty else { return (nil, nil) }
        guard testHost else { return (nil, "SILL_TEST_MAKE_GUARD ignored: only a --synthetic test host takes it, never Sill.app.") }
        let store = DisplayMakeGuard.Store.test(folder: URL(fileURLWithPath: raw, isDirectory: true))
        return (store, "Test guard: the guard for #380 keeps its marker and count in \(raw) (SILL_TEST_MAKE_GUARD); "
                    + "\(store.stops) stop\(store.stops == 1 ? "" : "s") in a row\(store.holds ? ": it holds" : "").")
    }

    /// TEST ONLY: `SILL_TEST_MENU_PID`, honoured only by a --synthetic host (which does not
    /// advertise), with the one line `start` prints about it. Nothing, and no line, without it.
    private static func testMenuHook(synthetic: Bool) -> (pid: pid_t?, line: String?) {
        guard let raw = ProcessInfo.processInfo.environment["SILL_TEST_MENU_PID"] else { return (nil, nil) }
        let shown = SafeText.label(raw, limit: 32)
        guard synthetic else { return (nil, "SILL_TEST_MENU_PID=\(shown) ignored: only a --synthetic host takes it.") }
        guard let pid = pid_t(raw), pid > 0, MenuReader.alive(pid) else {
            return (nil, "SILL_TEST_MENU_PID=\(shown) ignored: not a running process.")
        }
        let name = NSRunningApplication(processIdentifier: pid)?.localizedName.map { SafeText.label($0) } ?? "no app name"
        return (pid, "Test menus: the test pattern's menus are pid \(pid)'s (\(name)); read and pressed without activating it.")
    }

    // MARK: The Mac's sound (AudioPipeline; docs/audio-plan.md §4.7)
    //
    // One function decides what the sound is of, from Send Audio, the devices that play it, the
    // source, the display an app's sound is built on, the lock and whether Sill is quitting, and hands
    // it to the pipeline, which keeps the same app's stream through the picture's restarts (on the same
    // display) and starts another for another source. It runs in `active`'s didSet (set on every path
    // of `select`, once the picture has started, or to none), when the count of devices that play it
    // changes, when they have all been muted or away for a while and when one hears it again (AudioIdle),
    // in `adopt` when Send Audio changed outside a select, when the pipeline's own retry is
    // due outside a select (`onRetry`, issue #365), and at quit. The sound adds no device → host kind
    // and no per-connection state here: the server keeps each device's codec and epoch.

    /// What the sound should be of now, and why none when none: the log's reason.
    private func audioKey() -> (AudioKey, String) {
        if shuttingDown { return (.none, "Sill is quitting") }
        guard config.sendAudio else { return (.none, "Send Audio is off") }
        guard audioListeners > 0 else { return (.none, "no connected device plays sound") }
        guard !audioIdle.rests(at: HostClock.now()) else { return (.none, "no connected device can hear it") }
        guard lockAllowed.sound else { return (.none, "this Mac is locked") }
        guard !soundWaitsForPicture else { return (.none, "the picture comes first after an unlock") }
        switch active {
        case .none:
            return (.none, "nothing streams")
        case .desktop:
            // A filter of the same kind as the picture's; a synthetic host's Desktop is the test pattern,
            // and its sound the test tone.
            return (synthetic ? .test : .desktop, "")
        case .window(let id):
            // A synthetic host never captures a real app's sound: its tests hear only the tone.
            if synthetic { return (.none, "a test host sends only its test tone") }
            let pid: pid_t
            if virtualDisplay, let p = stage.placement, p.windowID == id {
                pid = p.pid
            } else if let app = catalog.window(id: id)?.owningApplication {
                pid = app.processID
            } else if let s = streamedPID, s.window == id {
                pid = s.pid    // off the list for a few looks (`windowsChanged`), still streaming
            } else {
                return (.none, "the streamed window's app is not known")
            }
            // Sill's own sound never goes out (and the capture leaves this process out anyway).
            guard pid != WindowCatalog.ownPID else { return (.none, "Sill's own window streams") }
            let name = NSRunningApplication(processIdentifier: pid)?.localizedName
                ?? catalog.window(id: id)?.owningApplication?.applicationName ?? "pid \(pid)"
            return (.app(pid: pid, display: appAudioDisplay?.displayID ?? 0, name: SafeText.label(name)), "")
        }
    }

    /// The display an app's sound filter is built on (issue #365): Sill's virtual display while the
    /// streamed window is staged there (the app may have no window on the main display, and when Sill's
    /// display appears or goes a filter on the main display can fail or end with -3815), else the main
    /// display.
    private var appAudioDisplay: SCDisplay? {
        if case .window(let id) = active, virtualDisplay, stage.isStaged, stage.placement?.windowID == id,
           let d = stage.scDisplay {
            return d
        }
        return catalog.mainDisplay
    }

    /// Hands the pipeline what the sound should be of now.
    private func audioFollow() {
        let (key, reason) = audioKey()
        audio.follow(key, reason: reason) { [weak self] key in
            await self?.makeAudioSource(key) ?? .failed("the host is shutting down")
        }
    }

    /// A device hears the sound now, or none does (each is muted or away): AudioIdle.
    private func audioHeard(_ heard: Bool) {
        audioIdle.heard(heard, at: HostClock.now())
        audioIdleLook()
    }

    /// The capture follows AudioIdle: looked at again once its grace is over. Never during a switch, so no start of the
    /// sound goes ahead of the picture's: the switch's end asks anyway (`active`'s didSet).
    private func audioIdleLook() {
        audioIdleTask?.cancel()
        audioIdleTask = nil
        if let wait = audioIdle.restsIn(at: HostClock.now()) {
            audioIdleTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(wait + 0.05))
                guard !Task.isCancelled else { return }
                self?.audioIdleLook()
            }
        } else if !switching {
            audioFollow()
        }
    }

    /// The source for `key`: ScreenCaptureKit's sound of one app (on Sill's virtual display while its
    /// window is staged there, else on the main display: `appAudioDisplay`), or of every app but Sill's
    /// on the main display whatever stop the Desktop shows, so a step to another stop keeps the sound
    /// running (DesktopDisplays); or a synthetic host's test tone.
    private func makeAudioSource(_ key: AudioKey) async -> AudioPipeline.Made {
        switch key {
        case .none:
            return .failed("nothing to capture")
        case .test:
            return .source(SyntheticAudio(queue: audio.queue), line: "Audio: a test tone (440 Hz at -30 dBFS, a click at each second).")
        case .desktop:
            guard let display = catalog.mainDisplay else { return .failed("no display to capture from") }
            let filter: SCContentFilter
            if let own = catalog.ownApplication {
                filter = SCContentFilter(display: display, excludingApplications: [own], exceptingWindows: [])
            } else {
                filter = SCContentFilter(display: display, excludingWindows: [])   // the CLI: no Sill app to leave out
            }
            return .source(AudioCapture(filter: filter, queue: audio.queue, of: .macSound(display: display.displayID)), line: "Audio: capturing the whole Mac's sound (every app but Sill).")
        case .app(let pid, let displayID, let name):
            // The display the key names while it is still Sill's, else the one `appAudioDisplay` gives now.
            guard let display = (stage.scDisplay.flatMap { $0.displayID == displayID ? $0 : nil }) ?? appAudioDisplay else { return .failed("no display to capture from") }
            let onStage = display.displayID == stage.scDisplay?.displayID ? " on virtual display \(display.displayID)" : ""
            guard let app = await runningApplication(pid) else { return .failed("\(name) is not among the apps ScreenCaptureKit lists") }
            let filter = SCContentFilter(display: display, including: [app], exceptingWindows: [])
            let of = CaptureAsk.Of.appSound(display: display.displayID, sills: display.displayID == stage.scDisplay?.displayID || desktopOnSills(display.displayID))
            return .source(AudioCapture(filter: filter, queue: audio.queue, of: of), line: "Audio: capturing \(name)'s sound (every window of it)\(onStage).")
        }
    }

    /// The app with this pid as ScreenCaptureKit lists it: from the catalog's last look, else from one
    /// bounded look at every window and app (a window staged on the virtual display, or a minimized
    /// app's, can be off the on-screen list).
    private func runningApplication(_ pid: pid_t) async -> SCRunningApplication? {
        if let app = catalog.windows.first(where: { $0.owningApplication?.processID == pid })?.owningApplication { return app }
        guard let all = await WindowCatalog.shareableContent(excludingDesktopWindows: false, onScreenWindowsOnly: false, timeout: 2) else { return nil }
        return all.applications.first { $0.processID == pid }
    }

    /// The Mac's status of the sound, from the pipeline's and the devices' count.
    private func showAudio() {
        let s = audio.status
        status.update {
            $0.audio = s.map { HostStatusSnapshot.Audio(source: $0.source, devices: $0.capturing && $0.problem == nil ? audioListeners : 0,
                                                        problem: $0.problem, leftOff: $0.leftOff) }
        }
    }

    // MARK: Virtual display lifecycle

    /// The window server removed the virtual display (sleep/wake, display arbitration). The stage
    /// has already put the window back; stage it again, or after repeated losses give up on the
    /// virtual display for this run and stream the real window.
    private func stageLost() async {
        stageLosses += 1
        print("The system removed the virtual display; the window is back on a real display.")
        if stageLosses > 2 {
            stage.disabledReason = "the system removed the virtual display \(stageLosses) times"
            status.update { $0.virtualDisplayProblem = stage.disabledReason }
        }
        if case .window = active { await select(active) }
    }

    /// Called by HostShutdown on the main queue just before `exit` (or, for the app's Quit, just
    /// before AppKit exits): every key and button a device holds down on the Mac goes up (a modifier
    /// left down would outlive Sill: the Mac's next click a ⌘-click), every connected device hears why
    /// (kind 22 "quit", at most 0.1 s), then a window Sill sized goes back to its own frame
    /// (`restoreFits`), the staged window home, display gone. Capture and encoder need no stop; the
    /// process is about to end. The CLI without --virtual-display lets go of the keys, puts a sized
    /// window back and dies of the signal with no goodbye (`releaseKeysForExit`): its devices notice
    /// by liveness.
    package func shutdownForExit() {
        privacy.quit()       // nothing locks this Mac from here on (a wait under way says so)
        darken.quit()        // and its screen is lit at once
        files.quit()                 // every transfer stopped, its partial files deleted
        pads.quit()                  // every game controller removed
        nativeTouch.quit()
        appDates.quit()              // when each app was last in front, as far as not written yet
        macKeys.quit()               // a shortcut's command ended, the Mac free to sleep
        injector.releaseAll()
        server.goodbyeAll(Goodbye(reason: Goodbye.quit), within: 0.1)
        shuttingDown = true
        pendingStageCaptureRefresh = nil
        audio.shutdown()   // "Audio stopped: Sill is quitting."
        restoreFits(keeping: nil)
        restoreMain()        // the arrangement as it was (macOS also puts back an app-only change when Sill exits)
        endLidAwake()
        stage.release()
        releaseCheck?.cancel()
        virtualDesktopCheck?.cancel()
        endMirror()          // this Mac's screens their own again, before the windows go to one of them
        // The Virtual Desktop's windows to the main display first, synchronously (a window in full screen left to macOS).
        if desktopLife.role == .virtualDesktop { _ = moveVirtualDesktopWindowsOut(waitsForFullScreen: false) }
        displays.removeAll()             // the Desktop's display (the stage's went with its window, above)
        showOpenedHidden()               // an app Sill opened hidden does not stay so
        displayGuard?.quitting()         // a clean quit while a display was being made is no stop (#380's guard)
    }

    // MARK: The Virtual Desktop (phase 2b of docs/virtual-desktop-plan.md as revised 2026-11-18)
    //
    // A display of Sill's own after the Mac's screens, the Desktop's last stop (DesktopDisplays.candidates' `virtualDesktop`),
    // while its switch is on (HostConfig.virtualDesktop: Settings › Displays, the menu, a paired device's panel) and this Mac
    // can make it. Its rule is VirtualDesktopLife's (made when a device shows its stop, kept while shown and its grace after,
    // kept while locked until the unlock, removed at once off console, switched off or at the grace's end, at most one change
    // of the Desktop's display every 3 s and ten a minute, a real screen beside it the main display: MainDisplay); its size
    // and rate VirtualDesktopSize's (the matched device's room at Retina, followed after a turn the way probe P2 allows:
    // `followWay`); its windows DesktopWindowLedger's. It is Sill's Desktop display (SillDisplays' `.desktop`), the one a Mac
    // with no screen gets: with no real screen it is that display (HeadlessDesktopPolicy.Watch's), and back to the Virtual
    // Desktop when one works while a device shows it. A test host under SILL_TEST_VIRTUAL_DESKTOP only says it makes it, as
    // one more of SILL_TEST_DISPLAYS' stops. Main actor, as every display of Sill's.

    /// Whether this host can make it now, and why not (VirtualDesktopWords.note): the test hook stands for a Mac's AppKit
    /// loop, private API and Screen Recording. The private API is looked up once a run, and only on a host that could use it.
    /// `ownRules`: leave out the guard for #380 and the console, which VirtualDesktopLife weighs itself.
    private func virtualDesktopNote(ownRules: Bool = false) -> String? {
        let real = appKitLoop && !synthetic
        return VirtualDesktopWords.note(testHost: synthetic && !testVirtualDesktop, appKitLoop: appKitLoop || testVirtualDesktop,
                                        apiProblem: real ? virtualDesktopAPIProblem : nil,
                                        screenRecording: testVirtualDesktop || CGPreflightScreenCaptureAccess(),
                                        failure: virtualDesktopFailure, guardHolds: !ownRules && displayGuard?.holds == true,
                                        offConsole: !ownRules && lockReading == .offConsole)
    }

    /// The private CGVirtualDisplay API's problems, looked up once (nil: every class and method is there).
    private lazy var virtualDesktopAPIProblem: String? = {
        let problems = VirtualDisplay.checkPrivateAPI()
        return problems.isEmpty ? nil : problems.joined(separator: "; ")
    }()

    /// The Virtual Desktop's stop and its status, from the switch and whether it can be made now: the catalog lists the stop
    /// (and the window list `desktopVirtual`) while both hold, and Sill.app and kind 16 say why not. Cheap; called at every
    /// change that bears on it (start, a setting, the lock, Try Again, each look and switch).
    private func refreshVirtualDesktop() {
        let note = virtualDesktopNote()
        catalog.virtualDesktopStop = config.virtualDesktop && note == nil
        let shown = virtualDesktopShown && displays.exists(.desktop) && desktopLife.role == .virtualDesktop
        status.update {
            $0.virtualDesktop.available = note == nil
            $0.virtualDesktop.note = note
            $0.virtualDesktop.shown = shown
            $0.hdrAvailable = hdrMacCan
        }
    }

    /// A device streams the Desktop on the Virtual Desktop's stop now: it chose that stop, it is listed, the Desktop streams
    /// (not a locked Mac's placeholder), a device is connected.
    private var virtualDesktopShown: Bool {
        catalog.clientCount > 0 && active == .desktop && !placeholderStreams && !lockReading.locked && catalog.virtualDesktopStop
            && catalog.desktopDisplayUUID == DesktopDisplays.virtualDesktopChoice
    }

    /// The devices connected now, as VirtualDesktopLife.Holders knows them: by its key, or by its session where it has none; not
    /// one the Mac no longer serves, which is about to go. One in the background is connected still, until its session ends.
    private var connectedDevices: Set<VirtualDesktopLife.Holders.Device> {
        Set(routes.compactMap { id, route in revoked.contains(id) ? nil : route.fingerprint.map { .key($0) } ?? .session(id) })
    }

    /// What VirtualDesktopLife sees now (`shown`: the Desktop's select asking for the stop says so itself).
    private func virtualDesktopSeen(shown: Bool? = nil) -> VirtualDesktopLife.Seen {
        var s = VirtualDesktopLife.Seen()
        s.switchOn = config.virtualDesktop
        // A window in full screen on it that streams as it is (FullScreenPick) shows it too: it would be taken out of full
        // screen as the Virtual Desktop goes.
        s.shown = shown ?? (virtualDesktopShown || asItIs?.lands.map { virtualDesktopBounds()?.contains($0) == true } == true)
        s.held = desktopHolders.hold(connectedDevices)
        s.locked = lockReading == .screenLocked
        s.offConsole = lockReading == .offConsole
        s.available = virtualDesktopNote(ownRules: true) == nil      // the guard and the console are the rule's own
        s.guardHolds = displayGuard?.holds ?? false
        s.exists = displays.exists(.desktop)
        s.shares = virtualDesktopShares
        s.unread = virtualDesktopUnread
        s.remakes = HDRPolicy.remakes(hdrSeen())
        s.inPlace = s.remakes && colorInPlace
        s.watched = catalog.clientCount > 0 && !displayWatch.asleep
        // A test host's screens are SILL_TEST_DISPLAYS' stops, unless SILL_TEST_HEADLESS scripts them.
        if testVirtualDesktop, testHeadlessFile == nil, let stops = catalog.testDisplays {
            s.realScreens = stops.filter { $0.role == .screen && $0.online }.count
        } else {
            s.realScreens = displayWatch.real
        }
        // A test host's said display is one more test stop, never its main display (the first stop is) but where
        // SILL_TEST_VD_STEPS' `main` has it come up as that, as macOS did in #576.
        if testVirtualDesktop {
            s.isMain = testMainDisplay?.look(exists: s.exists, screens: s.realScreens) ?? false
        } else {
            // The main one on purpose while the Mac's screens show it too (ScreenMirror): nothing to give back.
            s.isMain = headlessDisplay.map { $0.displayID != 0 && CGMainDisplayID() == $0.displayID && !ScreenMirror.holds(screensNow(), sills: $0.displayID) } ?? false
        }
        return s
    }

    /// The Virtual Desktop's rule now (VirtualDesktopLife.look), and what it says done: a removal, a make (through the
    /// Desktop's select, which builds its capture on it), or a look again later (the grace's end, the spacing's, a real
    /// screen's 2 s). Asked at each display change, lock change, device come or gone, switch, step and switch of source,
    /// and at the time it said. Acts on nothing while a switch or a make or removal is under way (each looks again at its
    /// end), nor at Quit; the role it finds is kept either way (one display in two roles).
    private func lookAtVirtualDesktop() {
        guard !shuttingDown else { return }
        refreshVirtualDesktop()                         // its stop as the switch and this Mac say now
        let roleBefore = desktopLife.role
        let now = CFAbsoluteTimeGetCurrent()
        var seen = virtualDesktopSeen()
        // Who holds it: every device connected while it shows as the Virtual Desktop.
        desktopHolders.look(exists: seen.exists, shown: seen.shown && desktopLife.role == .virtualDesktop, connected: connectedDevices)
        seen.held = desktopHolders.hold(connectedDevices)
        let decision = desktopLife.look(seen, at: now)
        if desktopLife.role != roleBefore { virtualDesktopRoleChanged(from: roleBefore) }
        refreshVirtualDesktop()                         // whether it shows, by the role the look found
        adoptVirtualDesktopDevice()                     // the one it was for left: the device the make's rule names now
        guard !switching, !virtualDesktopChanging, !releasingHeadless else { return }
        var next: Double?
        switch decision {
        case .idle, .headless:
            virtualDesktopWaited = nil
        case .keep(let until):
            virtualDesktopWaited = nil
            next = until
            if desktopRefit.look(due: virtualDesktopRefits, shown: virtualDesktopShown) {
                virtualDesktopChanging = true           // another size than it was made for, shown anew: made again at it
                Task { @MainActor in await self.remakeVirtualDesktop(line: VirtualDesktopLife.refitLine) }
            }
            followVirtualDesktopRate()                  // the rate it should have now, shown or not (Noah, 2026-12-20)
            if !virtualDesktopChanging, mirrorStep() != .none {
                virtualDesktopChanging = true           // the Mac's screens show it too, or no longer (ScreenMirror)
                Task { @MainActor in
                    await self.followMirror()
                    self.virtualDesktopChanging = false
                    guard !self.shuttingDown else { return }
                    self.lookAtVirtualDesktop()
                    await self.followDesktopDisplay(look: true)     // each display's place is another now
                }
            }
            // Its display stays, and the stream alone comes down: a 120 fps device gone for its wait, one that asks 60 of the 120 Hz left.
            if !virtualDesktopChanging, active == .desktop, virtualDesktopShown, !placeholderStreams, streamRate(for: .desktop) != fps {
                Task { @MainActor in
                    guard self.active == .desktop, !self.switching, !self.virtualDesktopChanging, self.streamRate(for: .desktop) != self.fps else { return }
                    await self.select(.desktop)
                }
            }
            // A faster screen that just left stops counting: the look that lowers it.
            if let t = screensLeft.next(after: now, hold: desktopLife.graceSeconds) { next = min(next ?? t, t) }
            // Locked past its grace: kept until the unlock, said once a lock (not while a device holds it: no grace runs).
            if seen.locked, desktopLife.role == .virtualDesktop, !desktopLife.wasShown, let shownAt = desktopLife.lastShown {
                let end = shownAt + desktopLife.graceSeconds
                if now >= end {
                    if !saidVirtualDesktopKept { print(VirtualDesktopLife.lockedLine(grace: desktopLife.graceSeconds)); saidVirtualDesktopKept = true }
                } else {
                    next = end
                }
            }
        case .make:
            // Made inside the Desktop's select, which builds its capture on it (the Desktop shows the stop already: `shown`).
            Task { @MainActor in
                guard self.active == .desktop, !self.switching else { return }
                await self.select(.desktop)
            }
        case .handBack:
            virtualDesktopWaited = nil
            Task { @MainActor in await self.handMainBack() }
        case .remove:
            Task { @MainActor in await self.removeVirtualDesktop() }
        case .swap, .inPlace:
            Task { @MainActor in await self.swapVirtualDesktop() }
        case .spaced(let change, let until):
            noteVirtualDesktopWait(change, now: now)
            next = until
        }
        if let due = followDue(now: now) { next = min(next ?? due, due) }
        if let next { scheduleVirtualDesktopCheck(at: next) } else { virtualDesktopCheck?.cancel(); virtualDesktopCheck = nil }
    }

    /// Darken this Mac's screen, rule 6 (DarkenPolicy: the Virtual Desktop first): whether Sill's Desktop display changes
    /// within `seconds` (a make or removal under way, or its removal due by VirtualDesktopLife's rule: the grace's end, the
    /// spacing's, a real screen's 2 s), or changed less than `DarkenPolicy.displaysReport` ago (macOS reports a display Sill
    /// made or removed over about 0.7 s). Read only: the look is a copy's, and nothing is scheduled or done.
    private func sillDisplayGoes(within seconds: Double) -> Bool {
        let now = CFAbsoluteTimeGetCurrent()
        if virtualDesktopChanging { return true }
        if let last = desktopLife.changes.last, now - last < DarkenPolicy.displaysReport { return true }
        guard displays.exists(.desktop), desktopLife.role == .virtualDesktop else { return false }
        var peek = desktopLife
        switch peek.look(virtualDesktopSeen(), at: now) {
        case .remove, .handBack: return true
        case .swap, .inPlace: return true
        case .spaced(.remove, let until), .spaced(.swap, let until), .spaced(.inPlace, let until), .keep(let until?): return until - now <= seconds
        default: return false
        }
    }

    /// One look at `time`, replacing any other scheduled.
    private func scheduleVirtualDesktopCheck(at time: Double) {
        virtualDesktopCheck?.cancel()
        virtualDesktopCheck = Task { @MainActor in
            try? await Task.sleep(for: .seconds(max(0, time - CFAbsoluteTimeGetCurrent()) + 0.01))
            guard !Task.isCancelled else { return }
            self.virtualDesktopCheck = nil
            self.followVirtualDesktop()
            self.lookAtVirtualDesktop()
        }
    }

    /// A make or a removal the spacing holds back: when it began, for the line once it is done.
    private func noteVirtualDesktopWait(_ change: VirtualDesktopLife.Change, now: Double) {
        guard virtualDesktopWaited == nil else { return }
        let c = desktopLife.changes
        let fullMinute = c.count >= VirtualDesktopLife.perMinute
            && c[c.count - VirtualDesktopLife.perMinute] + VirtualDesktopLife.minute > (c.last ?? -Double.infinity) + VirtualDesktopLife.spacing
        virtualDesktopWaited = (now, fullMinute)
    }

    /// The waited line, once a make or removal the spacing held back is done.
    private func sayVirtualDesktopWaited(_ change: VirtualDesktopLife.Change, now: Double) {
        guard let w = virtualDesktopWaited else { return }
        virtualDesktopWaited = nil
        print(VirtualDesktopLife.waitedLine(change, waited: now - w.since, fullMinute: w.fullMinute))
    }

    /// The Desktop asked for on the Virtual Desktop's stop (a step onto it, its switch turned on from a device, the Desktop
    /// coming back to it within the session span): made now when its rule says so, inside the Desktop's select, so the
    /// capture that follows is built on it. The spacing may hold it back: the Desktop shows the main display meanwhile
    /// (DesktopDisplays.streamed), and the look at the spacing's end makes it and moves the Desktop there.
    private func ensureVirtualDesktop() async {
        guard catalog.virtualDesktopStop, catalog.desktopDisplayUUID == DesktopDisplays.virtualDesktopChoice, !lockReading.locked,
              catalog.clientCount > 0, !virtualDesktopChanging, !shuttingDown else { return }
        let now = CFAbsoluteTimeGetCurrent()
        if !testVirtualDesktop { lookAtDisplays() }     // its real screens now (a test host's are its stops)
        switch desktopLife.look(virtualDesktopSeen(shown: true), at: now) {
        case .make: await makeVirtualDesktop(at: now)
        case .spaced(let change, let until):
            noteVirtualDesktopWait(change, now: now)
            scheduleVirtualDesktopCheck(at: until)
        default: break
        }
    }

    /// Makes the Virtual Desktop (its rule said `.make`): at the matched device's size (VirtualDesktopSize.device: the device
    /// that asked for the Desktop, else the one whose viewport came last, else #200's 1920×1080), at the rate of the fastest screen connected (`rate`),
    /// with the modes P2's way needs (none by default); waited for until it is online and ScreenCaptureKit lists it; the
    /// catalog looked at again, so its stop has its display; the windows Sill moved off it before back in their places. A
    /// make that fails, or a display that never comes up, turns it off for this run (VirtualDesktopWords.failed); an iPhone's
    /// pixel-for-pixel size that macOS would not make, or did not keep, is made again at once at the size that works (the
    /// 800-point floor), one line, and never asked again this run (`notKeptAtMake`). A test host only says it makes it
    /// (SillDisplays.say), as one more of its stops.
    private func makeVirtualDesktop(at now: Double) async {
        virtualDesktopChanging = true
        defer { virtualDesktopChanging = false }
        screensBefore = MainDisplay.before(now: placesNow(), kept: screensBefore)     // where the Mac's screens go back to
        let matched = VirtualDesktopSize.matched(asker: desktopAsker, newest: newestViewport, sent: Set(viewports.keys))
        let vp = matched.flatMap { viewports[$0] }
        let (asked, hz) = virtualDesktopWanted(target: config, viewport: vp)
        let device = vp == nil ? nil : matched.map { deviceName(id: $0) }
        // This device follows its device in place (the probes' way), inside a backing that holds every iPhone's and iPad's
        // space both ways (VirtualDesktopSize.backing); a size the person chose is made as every display Sill makes.
        let follows = VirtualDesktopSize.choice(config.virtualDesktopSize) == .device
        let backing = VirtualDesktopSize.backing(made: asked, follows: follows)
        let space = follows ? vp.map(Self.space) : nil
        // An iPhone's: made pixel for pixel, and the size that works if macOS does not keep that (Noah, 2026-11-24).
        let screen = follows ? vp.flatMap(Self.screen) : nil
        let works = follows ? vp.flatMap(worksSize) : nil
        let pixels = VirtualDesktopSize.pixelWords(asked, space: space, screen: screen)
        // HDR from its first settings, or never in its life (HDRPolicy).
        let hdr = HDRPolicy.displayHDR(hdrSeen(making: true))
        sayVirtualDesktopWaited(.make, now: now)
        // The guard's marker from just before the private calls until Sill has lived with the display, or it failed (#380;
        // SillDisplays).
        displays.willMake(.desktop)
        let t0 = CFAbsoluteTimeGetCurrent()
        if testVirtualDesktop {
            // TEST ONLY: said, never made (SillDisplays.say); one more test stop, at the size and rate a Mac's would be asked for.
            displays.say(.desktop)
            desktopLife.made(.virtualDesktop, at: now)
            testDisplayHDR = hdr
            testVirtualDisplay = VirtualDesktopSize.TestDisplay(made: asked, backing: backing, hz: hz, knobs: testVirtualDesktopKnobs)
            // What it came up at, as Noah's probes P3 and P4 saw macOS make a size (nil: at no mode, as a Mac's that never
            // comes up): an iPhone's not kept is made again at the size that works, as a Mac's.
            let said = testVirtualDisplay?.read(at: now)
            if await notKeptAtMake(asked, came: said, works: works) { return }
            guard let said else {
                displays.remove(.desktop)
                desktopLife.removed(at: CFAbsoluteTimeGetCurrent())
                testVirtualDisplay = nil
                virtualDesktopFailed("it never came up (asked \(asked.widthPt)×\(asked.heightPt) @\(asked.scale)× at \(hz) Hz)")
                return
            }
            addTestVirtualStop(said, hz: hz)
            print(VirtualDesktopLife.madeLine(came: said, asked: asked, hz: hz, id: nil, ms: 0, device: device, space: space, pixels: pixels))
            let screens = virtualDesktopSeen(shown: true).realScreens
            testMainDisplay?.made(screens: screens)     // TEST ONLY: as the main display, where macOS had saved it so
            if desktopLife.handsBackAtMake(virtualDesktopSeen(shown: true)), let line = await giveMainBack() { print(line) }
            virtualDesktopMade(said, hz: hz, asked: hz, backing: backing, device: vp == nil ? nil : matched, name: device, at: now)
            bringTestWindowsBack()                      // TEST ONLY: SILL_TEST_VD_APPS' said windows, as a Mac's below
            return
        }
        let made: VirtualDisplay
        do {
            made = try displays.make(.desktop, widthPt: asked.widthPt, heightPt: asked.heightPt, scale: asked.scale, refreshHz: Double(hz),
                                     backing: (backing.wide, backing.high), hdr: hdr)
        } catch {
            if hdr { await makeWithoutHDR("\(error)"); return }
            if await notKeptAtMake(asked, came: nil, works: works) { return }
            virtualDesktopFailed("\(error)")
            return
        }
        desktopLife.made(.virtualDesktop, at: now)
        // Up, and with a number of its own (DisplayNumbers, #357): the one just made, or another made beside it for that.
        let up = await displays.waitUntilUp(made, as: .desktop, timeout: 3, mayMake: { !lockReading.locked })
        let newDisplay = up.display
        // Removed meanwhile (switched off, off console, Quit, macOS): that removal said so.
        guard headlessDisplay === newDisplay else { return }
        if up.shares != nil {
            // A stream of it would show another display. Locked meanwhile: made again after the unlock, by its rule.
            displays.remove(.desktop)
            desktopLife.removed(at: CFAbsoluteTimeGetCurrent())
            if !lockReading.locked { virtualDesktopFailed(DisplayNumbers.summary) }
            return
        }
        let b = newDisplay.bounds
        guard b.width > 0 else {
            displays.remove(.desktop)
            desktopLife.removed(at: CFAbsoluteTimeGetCurrent())
            if hdr { await makeWithoutHDR("the display never came up"); return }
            if await notKeptAtMake(asked, came: nil, works: works) { return }
            virtualDesktopFailed("it never came up (asked \(asked.widthPt)×\(asked.heightPt) @\(asked.scale)× at \(hz) Hz)")
            return
        }
        let came = VirtualDesktopSize.Size(widthPt: Int(b.width), heightPt: Int(b.height), scale: newDisplay.currentScale)
        if await notKeptAtMake(asked, came: came, works: works) { return }
        if hdr {
            print(HDRPolicy.displayLine("the Virtual Desktop", id: newDisplay.displayID, reference: VirtualDisplay.isReference, room: VirtualStage.room(of: newDisplay.displayID)))
        }
        let cameHz = CGDisplayCopyDisplayMode(newDisplay.displayID).map { Int($0.refreshRate.rounded()) }.flatMap { $0 > 0 ? $0 : nil } ?? hz
        _ = await displays.waitUntilListed(newDisplay, as: .desktop, timeout: 3)
        guard headlessDisplay === newDisplay, !shuttingDown else { return }
        print(VirtualDesktopLife.madeLine(came: came, asked: asked, hz: cameHz, id: newDisplay.displayID,
                                          ms: Int((CFAbsoluteTimeGetCurrent() - t0) * 1000), device: device, space: space, pixels: pixels))
        // On the Mac's screens too, where its switch says so: before the Desktop's capture is built on it.
        mirror.made()
        await followMirror()
        guard headlessDisplay === newDisplay, !shuttingDown else { return }
        // macOS may have brought it up as the main display (#576, #535; MainDisplay): the main place back to the Mac's own
        // screen first, before the Desktop's capture is built on it and the windows come back.
        lookAtDisplays()
        if desktopLife.handsBackAtMake(virtualDesktopSeen(shown: true)) {
            if let line = await giveMainBack() { print(line) }
            guard headlessDisplay === newDisplay, !shuttingDown else { return }
        }
        virtualDesktopMade(came, hz: cameHz, asked: hz, backing: VirtualDesktopSize.Backing(wide: newDisplay.backing.wide, high: newDisplay.backing.high),
                           device: vp == nil ? nil : matched, name: device, at: now)
        // Its stop gets its display: the catalog keeps it beside the real screens and looks again.
        catalog.sillsAsVirtualDesktop = true
        catalog.keepsSills = false
        await catalog.refreshWindows()
        // The windows Sill moved off it before, back in their places (or the same share of its new area).
        bringVirtualDesktopWindowsBack(to: newDisplay.bounds)
    }

    // MARK: HDR (HDRPolicy)

    /// What HDRPolicy's rules see now, of the stream of `source` (what streams, unless said). `making`: the Virtual Desktop is
    /// about to be made, so there is no display yet.
    private func hdrSeen(of source: StreamSource? = nil, making: Bool = false) -> HDRPolicy.Seen {
        let now = CFAbsoluteTimeGetCurrent()
        var s = HDRPolicy.Seen()
        s.choice = config.hdr
        s.macCan = hdrMacCan
        s.refused = hdrRefused
        s.canMake = hdrCanMake && !hdrDisplayRefused
        s.software = useSoftwareEncoder && !testHDR
        s.shown = hdrShown(source ?? active) ?? .none
        s.displayHDR = making ? nil : testVirtualDesktop ? testDisplayHDR : headlessDisplay?.hdr
        s.staysAsMade = hdrStaysAsMade
        s.devices = connections.keys.map { id in
            hdrDevices[id].map { HDRPolicy.takes(helloSaid: $0.said, connectedFor: now - $0.at) } ?? .no
        }
        if testHeadlessMade, !making { s.displayHDR = testDisplayHDR }        // TEST ONLY: one that is only said
        return s
    }

    /// The display that `source` shows; nil while that is not known (a window on no display, a display macOS lists no screen
    /// for yet), when nothing is changed for it.
    private func hdrShown(_ source: StreamSource) -> HDRPolicy.Shown? {
        switch source {
        case .none: return HDRPolicy.Shown.none
        case .desktop:
            if testHDR, testHeadlessFile != nil { return testHeadlessMade ? .sills(hdr: testDisplayHDR == true) : HDRPolicy.Shown.none }
            guard !synthetic || testHDR, let id = desktopStreamDisplay else { return HDRPolicy.Shown.none }
            return hdrShown(on: id)
        case .window(let id):
            guard !synthetic else { return HDRPolicy.Shown.none }
            if let staged = stagedDisplay(of: id) { return .sills(hdr: staged.hdr) }
            return Self.display(under: id).flatMap { hdrShown(on: $0) }
        }
    }

    /// What display `id` is to HDR: Sill's as it was made, one of the Mac's own by what macOS says of it now.
    private func hdrShown(on id: CGDirectDisplayID) -> HDRPolicy.Shown? {
        if desktopOnSills(id) { return .sills(hdr: (testVirtualDesktop ? testDisplayHDR : headlessDisplay?.hdr) == true) }
        if testHDR { return .screen(room: testRooms[id] ?? 1) }
        return VirtualStage.room(of: id).map { .screen(room: $0) }
    }

    /// The display window `id` is staged on now.
    private func stagedDisplay(of id: CGWindowID) -> VirtualDisplay? {
        virtualDisplay && stage.isStaged && stage.placement?.windowID == id ? stage.display : nil
    }

    /// Whether the display window `id` is put on is to be an HDR one: where the screen it came from is (`cameFrom`: its frame
    /// before Sill moved it, for one not staged yet). A screen not known now leaves the display as it is.
    private func stageHDR(for id: CGWindowID, cameFrom frame: CGRect? = nil) -> Bool {
        let made = stage.display.map(\.hdr)
        let from = stage.placement.flatMap { $0.windowID == id ? $0.originalFrame : nil } ?? frame
        guard let home = from.flatMap({ Self.display(under: $0) }).flatMap({ hdrShown(on: $0) }) else { return made ?? false }
        var seen = hdrSeen(of: .window(id))
        seen.displayHDR = made
        return HDRPolicy.stageHDR(seen, home: home)
    }

    /// A device connected: its hello is waited for, and looked at again once it is late.
    private func hdrArrived(_ id: ObjectIdentifier) {
        guard hdrDevices[id] == nil else { return }
        hdrDevices[id] = (nil, CFAbsoluteTimeGetCurrent())
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(HDRPolicy.helloWait + 0.05))
            if let d = self.hdrDevices[id], d.said == nil { self.lookAtHDR() }
        }
    }

    /// While HDR is chosen and something here is HDR (the Virtual Desktop about to show, or a screen), the hellos still on
    /// their way, a second at most: a Virtual Desktop made before them would be an ordinary one, and made anew a moment later,
    /// and a screen's stream would start twice.
    private func hdrHellos() async {
        guard hdrSeen().wanted, catalog.desktopDisplayUUID == DesktopDisplays.virtualDesktopChoice || hdrScreens() else { return }
        let end = CFAbsoluteTimeGetCurrent() + HDRPolicy.helloWait
        while hdrSeen().devices.contains(.waiting), CFAbsoluteTimeGetCurrent() < end, !shuttingDown {
            try? await Task.sleep(for: .milliseconds(20))
        }
    }

    /// Whether any screen of the Mac's own is an HDR one now.
    private func hdrScreens() -> Bool {
        if testHDR { return testRooms.values.contains { HDRPolicy.isHDR(room: $0) } }
        guard !synthetic else { return false }
        return NSScreen.screens.contains { HDRPolicy.isHDR(room: Double($0.maximumPotentialExtendedDynamicRangeColorComponentValue)) }
    }

    /// Once a second while a device is connected: whether what shows went to HDR or back under the stream (High Dynamic Range
    /// turned on or off in System Settings, the window dragged to another screen, a monitor whose modes changed). macOS says none
    /// of it for a window, and its display callback can come before its screens say the new room. The same answer in two looks
    /// running, so that a window on its way across starts nothing.
    private func hdrLook() {
        guard config.hdr.isOn, hdrMacCan, !switching, hdrOwes() else { hdrOwed = false; return }
        guard hdrOwed else { hdrOwed = true; return }
        hdrOwed = false
        lookAtHDR()
    }

    /// The stream runs another way than it should, or its window's display is to be made the other way.
    private func hdrOwes() -> Bool {
        guard active != .none, !placeholderStreams, hdrShown(active) != nil else { return false }
        if case .window(let id) = active, let staged = stagedDisplay(of: id), staged.hdr != stageHDR(for: id) { return true }
        return HDRPolicy.runs(hdrSeen()) != hdrRuns
    }

    /// The choice, a device or a display changed: the Virtual Desktop made anew when it has to be (its own rule, spaced as
    /// every change of it), else the stream started again when it should run the other way. Nothing during a switch, whose end
    /// looks again.
    private func lookAtHDR() {
        guard !shuttingDown else { return }
        publishHDR()
        guard !switching, !virtualDesktopChanging else { return }
        if HDRPolicy.remakes(hdrSeen()), desktopLife.role == .virtualDesktop {
            lookAtVirtualDesktop()
            // Only kept for a device: it waits until one shows it, and what streams now is looked at for itself.
            if active == .desktop, !desktopLife.waitsForHDR(virtualDesktopSeen()) { return }
        }
        if desktopLife.role == .headless, HDRPolicy.remakes(hdrSeen()) { lookAtVirtualDesktop() }
        if desktopLife.role == .headless, displayGuard?.holds == true, !colorInPlace, !connections.isEmpty, !saidNoScreenHDR, let line = HDRPolicy.noScreenLine(hdrSeen()) {
            print(line)
            saidNoScreenHDR = true
        }
        // The last device leaving ends the stream anyway: never started again for that.
        guard !connections.isEmpty, hdrOwes() else { return }
        Task { @MainActor in
            guard !self.connections.isEmpty, !self.switching, !self.virtualDesktopChanging, !self.shuttingDown, self.hdrOwes() else { return }
            await self.select(self.active)      // a restart: nothing comes forward on the Mac
        }
    }

    /// The second the stats line just closed, while HDR streams: whether the encoder holds the rate, told to every device.
    private func hdrSecond(encoded: Int, skipped: Int) {
        guard hdrPace != nil else { return }
        let before = hdrPace?.keepsUpAt
        hdrPace?.second(encoded: encoded, skipped: skipped)
        guard hdrPace?.keepsUpAt != before else { return }
        if let about = hdrPace?.keepsUpAt {
            print("HDR: the encoder holds about \(about) of \(fps) frames a second in \(HDRPolicy.words(hdrRuns)); the devices are told.")
        }
        publishHDR()
    }

    /// Kind 16's `hdr` and Sill for Mac's status, when they changed.
    private func publishHDR() {
        guard hdrMacCan else { return }
        let seen = hdrSeen()
        var state = HDRState(running: hdrRuns.isOn ? hdrRuns.rawValue : nil, keepsUpAt: hdrPace?.keepsUpAt)
        if seen.wanted {
            // The first by name of those that can't; one not named yet only while no other is.
            let now = CFAbsoluteTimeGetCurrent()
            let names = connections.keys.filter { id in
                hdrDevices[id].map { HDRPolicy.takes(helloSaid: $0.said, connectedFor: now - $0.at) == .no } ?? false
            }.map { id in status.snapshot.devices.first { $0.id == id }?.name ?? "" }
            state.without = names.filter { !$0.isEmpty }.min() ?? names.first
        }
        guard state != status.snapshot.hdr else { return }
        status.update { $0.hdr = state }
        publishSettings()
    }

    // MARK: The Virtual Desktop on this Mac's screens too (ScreenMirror)

    /// Its switch is on and nothing stands in its way. Never on a test host, whose displays are only said.
    private var mirrorWanted: Bool {
        !synthetic && appKitLoop && ScreenMirror.wanted(on: config.virtualDesktopMirrored, virtualDesktop: config.virtualDesktop, darkens: config.darkenScreen != .off)
    }

    /// The Mac's own screens that work, and what each mirrors.
    private func screensNow() -> [ScreenMirror.Screen] {
        placesNow().filter(\.screen).map { p in
            let m = CGDisplayMirrorsDisplay(p.id)
            return ScreenMirror.Screen(id: p.id, mirrors: m == kCGNullDirectDisplay ? nil : m)
        }
    }

    private func mirrorStep() -> ScreenMirror.Step {
        let sills = desktopLife.role == .virtualDesktop ? headlessDisplay?.displayID ?? 0 : 0
        guard mirror.ours || (mirrorWanted && sills != 0) else { return .none }     // no look at the displays for a switch that is off
        // Locked or asleep, macOS changes no display (CoreGraphics error 1014, 2026-12-29): the look at the unlock does it.
        guard !lockReading.locked, !displayWatch.asleep else { return .none }
        return mirror.step(wanted: mirrorWanted, screens: screensNow(), sills: sills)
    }

    /// The Mac's screens to show the Virtual Desktop too, or their own desktop again, as the switch says now; read back for a
    /// second at most. The caller sees to it that nothing else changes the display meanwhile.
    private func followMirror() async {
        switch mirrorStep() {
        case .none: return
        case .end: endMirror()
        case .mirror(let ids):
            guard let sills = headlessDisplay?.displayID, sills != 0 else { return }
            for id in ids where mirrorWas[id] == nil {
                let m = CGDisplayMirrorsDisplay(id)
                // Its place from before Sill's display came, which may have moved it.
                mirrorWas[id] = (m == kCGNullDirectDisplay ? nil : m, CGDisplayCopyDisplayMode(id),
                                 screensBefore.first { $0.id == id }?.frame ?? CGDisplayBounds(id))
            }
            mirror.asked()
            let code = Self.configure { config in
                for id in ids {
                    let set = CGConfigureDisplayMirrorOfDisplay(config, id, sills)
                    guard set == .success else { return set }
                }
                return .success
            }
            func took() -> Bool { ids.allSatisfy { CGDisplayMirrorsDisplay($0) == sills } }
            for _ in 0..<20 where code == 0 && !took() { try? await Task.sleep(for: .milliseconds(50)) }
            let done = code == 0 && took()
            if !done { mirror.refused() }
            print(ScreenMirror.line(screens: ids.count, took: done, code: code))
        }
    }

    /// Each screen as it was: what it mirrored, its mode and its place, Sill's display beside them. Synchronous, so Quit and
    /// the signals run it. Nothing when Sill asked for none.
    private func endMirror() {
        guard mirror.ours else { return }
        mirror.ended()
        let online = Set(WindowCatalog.onlineDisplayIDs())
        let was = mirrorWas.filter { online.contains($0.key) }
        mirrorWas = [:]
        guard !was.isEmpty else { return }
        let sills = headlessDisplay.flatMap { online.contains($0.displayID) ? $0.displayID : nil }
        let origins = ScreenMirror.origins(was: was.filter { $0.value.mirrors == nil }.mapValues(\.frame), sills: sills)
        let code = Self.configure { config in
            for (id, w) in was {
                let set = CGConfigureDisplayMirrorOfDisplay(config, id, w.mirrors.flatMap { online.contains($0) ? $0 : nil } ?? kCGNullDirectDisplay)
                guard set == .success else { return set }
                if w.mirrors == nil, let mode = w.mode { CGConfigureDisplayWithDisplayMode(config, id, mode, nil) }
            }
            for (id, o) in origins { CGConfigureDisplayOrigin(config, id, Int32(o.x.rounded()), Int32(o.y.rounded())) }
            return .success
        }
        print(ScreenMirror.endedLine(code: code))
    }

    /// One display configuration for this run of Sill only. CoreGraphics' code, 0 on success.
    private static func configure(_ changes: (CGDisplayConfigRef?) -> CGError) -> Int32 {
        var config: CGDisplayConfigRef?
        let begun = CGBeginDisplayConfiguration(&config)
        guard begun == .success else { return begun.rawValue }
        let set = changes(config)
        guard set == .success else { CGCancelDisplayConfiguration(config); return set.rawValue }
        return CGCompleteDisplayConfiguration(config, .forAppOnly).rawValue
    }

    // MARK: The main display beside the Virtual Desktop (MainDisplay; #576, #535)

    /// The displays online now, as MainDisplay's plan reads them; a test host's stops.
    private func placesNow() -> [MainDisplay.Place] {
        if testVirtualDesktop {
            return (catalog.testDisplays ?? []).map {
                MainDisplay.Place(id: $0.id, uuid: $0.uuid, frame: $0.frame, screen: $0.role == .screen && $0.online, mirrors: $0.mirrors != nil)
            }
        }
        let lidClosed = WindowCatalog.lidClosed()
        let sleepDisabled = lidClosed && WindowCatalog.sleepDisabled()
        return WindowCatalog.onlineDisplayIDs().map { id in
            let builtIn = CGDisplayIsBuiltin(id) != 0
            let uuid = CGDisplayCreateUUIDFromDisplayID(id).map { CFUUIDCreateString(nil, $0.takeRetainedValue()) as String }
            return MainDisplay.Place(id: id, uuid: uuid ?? "display \(id)", frame: CGDisplayBounds(id),
                                     screen: HeadlessDesktopPolicy.kind(catalog.role(of: id), online: true) == .real
                                         && HeadlessDesktopPolicy.countsAsScreen(builtIn: builtIn, lidClosed: lidClosed, sleepDisabled: sleepDisabled),
                                     builtIn: builtIn, mirrors: CGDisplayMirrorsDisplay(id) != kCGNullDirectDisplay)
        }
    }

    /// The main place back to the Mac's own screen, Sill's display beside the screens (MainDisplay.plan), in one display
    /// configuration (`configureOrigins`; it holds its caller about 0.3 s, as a mode's switch does), read back for a second
    /// at most; VirtualDesktopLife hears whether macOS took it. The line for Sill.log; nil with no screen to give it to.
    /// The caller sees to it that nothing else changes the display meanwhile. A test host moves nothing: `testMainDisplay`
    /// says what macOS would do.
    private func giveMainBack() async -> String? {
        let own = testVirtualDesktop ? Self.testVirtualDesktopID : headlessDisplay?.displayID ?? 0
        guard own != 0, let plan = MainDisplay.plan(now: placesNow(), sills: own, before: screensBefore) else {
            desktopLife.handedBack(took: false)
            return nil
        }
        let name = testVirtualDesktop ? catalog.testDisplays?.first { $0.id == plan.main }?.name : VirtualStage.screen(for: plan.main)?.localizedName
        var code: Int32 = 0
        let took: Bool
        if testVirtualDesktop {
            took = testMainDisplay?.handBack(remember: plan.remember) ?? false
        } else {
            code = Self.configureOrigins(plan.origins, remember: plan.remember)
            for _ in 0..<20 where code == 0 && CGMainDisplayID() == own { try? await Task.sleep(for: .milliseconds(50)) }
            took = code == 0 && CGMainDisplayID() != own
        }
        desktopLife.handedBack(took: took)
        return MainDisplay.line(screen: SafeText.label(name ?? "this Mac's screen", limit: 64), remember: plan.remember, took: took, code: code)
            + (testVirtualDesktop ? " (TEST ONLY: no display was moved.)" : "")
    }

    /// The Virtual Desktop is the main display while a device shows it, some time after its make (a follow in place, a
    /// monitor that came, the person): its rule said to give the main place back, and says so still on a fresh look.
    private func handMainBack() async {
        guard !virtualDesktopChanging, !releasingHeadless, !shuttingDown else { return }
        if !testVirtualDesktop { lookAtDisplays() }
        guard desktopLife.look(virtualDesktopSeen(), at: CFAbsoluteTimeGetCurrent()) == .handBack else { return }
        virtualDesktopChanging = true                   // a look meanwhile is left to this end, which looks again
        let line = await giveMainBack()
        virtualDesktopChanging = false
        if let line { print(line) }
        guard !shuttingDown else { return }
        lookAtVirtualDesktop()
        await followDesktopDisplay(look: true)          // each display's place is another now
    }

    /// The headless release is due, but a device shows this display as its Virtual Desktop and only the main place is in the
    /// way (VirtualDesktopLife.staysInstead: a closed lid's monitor went and came back): the main place given back, and the
    /// display stays as the Virtual Desktop, in place of going and being made again under the device. False: released.
    private func headlessStaysAsVirtualDesktop() async -> Bool {
        lookAtDisplays()
        guard desktopLife.staysInstead(virtualDesktopSeen()) else { return false }
        if let line = await giveMainBack() { print(line) }
        guard !shuttingDown else { return true }
        lookAtDisplays()
        lookAtVirtualDesktop()                          // its role now
        guard desktopLife.role == .virtualDesktop else { return false }
        await catalog.refreshWindows()                  // the screens are stops again, before it
        return true
    }

    /// An iPhone's pixel-for-pixel size macOS would not make (`came` nil) or did not keep (it came up at `came`), the size
    /// that works being `works` (VirtualDesktopSize.afterMake): that size never asked again this run (one this Mac has had in it: asked
    /// once more, VirtualDesktopSize.saysNotKept), one line, the display that came up removed (nothing is on it yet), and the Virtual Desktop made again at once at the size that works (the
    /// make's own rule then gives it), so the Desktop never goes without one. False, and nothing done, otherwise: an iPad's,
    /// an older device's or a chosen size keeps what came, as before, and a make that fails at the size that works fails.
    private func notKeptAtMake(_ asked: VirtualDesktopSize.Size, came: VirtualDesktopSize.Size?, works: VirtualDesktopSize.Size?) async -> Bool {
        let after = came.map { VirtualDesktopSize.afterMake(asked: asked, came: $0, works: works) }
            ?? works.flatMap { $0 != asked ? .again($0) : nil }
        guard case .again(let size)? = after, !phoneRefused.contains(VirtualDesktopSize.id(asked)) else { return false }
        let learns = VirtualDesktopSize.saysNotKept(asked, had: virtualDesktopHad)
        virtualDesktopHad.remove(VirtualDesktopSize.id(asked))
        phoneRefused.insert(VirtualDesktopSize.id(asked))               // the make below takes the size that works
        print(VirtualDesktopSize.refusedLine(asked: asked, came: came, works: size, inPlace: false))
        if displays.exists(.desktop) {
            displays.remove(.desktop)
            desktopLife.removed(at: CFAbsoluteTimeGetCurrent())
        }
        testVirtualDisplay = nil
        await makeVirtualDesktop(at: CFAbsoluteTimeGetCurrent())
        if !learns { phoneRefused.remove(VirtualDesktopSize.id(asked)) }
        return true
    }

    /// The HDR display was not made or never came up (`why`): one line, no HDR display until it is chosen again, and the Virtual
    /// Desktop made at once as the ordinary one it always was, so the Desktop never goes without it.
    private func makeWithoutHDR(_ why: String) async {
        print(HDRPolicy.displayRefusedLine("the Virtual Desktop could not be made as an HDR display (\(why))"))
        hdrDisplayRefused = true
        await makeVirtualDesktop(at: CFAbsoluteTimeGetCurrent())
    }

    /// The size that works for viewport `v`'s space when macOS does not keep an iPhone's pixel-for-pixel one: the 800-point
    /// floor (VirtualDesktopSize.device(space:)), which macOS has always kept at 2x.
    private func worksSize(_ v: Viewport) -> VirtualDesktopSize.Size? {
        VirtualDesktopSize.device(space: Self.space(v))
    }

    // MARK: The Virtual Desktop at a chosen size: each device's budget, and what this Mac's encoder carries (part B)

    /// The devices connected that say their screen (Viewport.screen), as the budget counts them (VirtualDesktopBudget): their
    /// names, screens and the rates their viewports ask; one not named yet as "a device".
    private var budgetDevices: [VirtualDesktopBudget.Device] { budgetDevices(named: false) }

    /// `named`: only those whose names are known (a device of Sill's names itself in its hello, before its viewport; an
    /// older one in its stats, a second on), for Sill for Mac, which keeps each device by its name so its Settings knows it.
    private func budgetDevices(named: Bool) -> [VirtualDesktopBudget.Device] {
        viewports.compactMap { id, v -> VirtualDesktopBudget.Device? in
            guard let s = Self.screen(v) else { return nil }
            let name = status.snapshot.devices.first { $0.id == id }?.name
            if named && name == nil { return nil }
            return VirtualDesktopBudget.Device(name: name ?? "a device", pixelWidth: s.pixelWidth, pixelHeight: s.pixelHeight,
                                               phone: s.phone, fps: v.fps ?? 60)
        }.sorted { ($0.name, $0.pixelWidth) < ($1.name, $1.pixelWidth) }
    }

    /// A session's hello or stats named it (docs/names-plan.md): its model description for the card's symbol, and
    /// the name it gives itself, taken only while its key is on the trust list now (DeviceNames.heard) and kept in
    /// its record (RemoteAccess.heard: in memory at once, in the keychain at most once a minute). The card shows
    /// this Mac's name for a paired key (DeviceNames.card), else the model description; `firstOnly`: the hello's,
    /// which names a card only before anything else has.
    private func deviceNamed(_ id: ObjectIdentifier, model: String?, name: String?, firstOnly: Bool) {
        let fp = routes[id]?.fingerprint
        let paired = fp.map { remote?.isPaired($0) ?? false } ?? false
        if let fp, case .named(let own) = DeviceNames.heard(name, paired: paired) {
            remote?.heard(fingerprint: fp, own: own, modelID: model.flatMap(Self.modelID))
        }
        let shown = paired ? fp.flatMap { remote?.shownName($0) } : nil
        let card = shown ?? model
        status.update {
            guard let i = $0.devices.firstIndex(where: { $0.id == id }) else { return }
            if let model { $0.devices[i].model = model }
            if let card, !(firstOnly && $0.devices[i].name != nil && shown == nil) { $0.devices[i].name = card }
        }
        publishBudgetDevices()
    }

    /// "iPad14,1" from "iPad (iPad14,1)": the hardware identifier inside a model description, nil when it has none.
    static func modelID(_ description: String) -> String? {
        guard let open = description.lastIndex(of: "("), description.hasSuffix(")") else { return nil }
        let id = description[description.index(after: open)..<description.index(before: description.endIndex)]
        return id.isEmpty ? nil : String(id)
    }

    /// The Mac's names for its devices changed (a rename here, Use “‹own›”, or a device's own name heard): every
    /// paired session's card follows at once.
    private func renameCards() {
        status.update {
            for i in $0.devices.indices {
                guard let fp = routes[$0.devices[i].id]?.fingerprint, let shown = remote?.shownName(fp) else { continue }
                $0.devices[i].name = shown
            }
        }
        publishBudgetDevices()
    }

    /// Sill for Mac's list of the devices connected that said their screen and their names (HostStatus), anew when it
    /// changed: at each viewport, a device's leaving, and a name's coming.
    private func publishBudgetDevices() {
        let named = budgetDevices(named: true)
        guard named != status.snapshot.virtualDesktop.devices else { return }
        status.update { $0.virtualDesktop.devices = named }
    }

    /// Whether the Virtual Desktop's size is the person's choice (a size of the list or one typed), not one that follows a
    /// device or the main display's.
    private var virtualDesktopChosenSize: Bool {
        if case .fixed? = VirtualDesktopSize.choice(config.virtualDesktopSize) { return true }
        return false
    }

    /// The Desktop's capture of the Virtual Desktop at a chosen size, `width` × `height` pixels at `fps`, held to the
    /// smallest budget among the devices connected that say their screen (part B: the display keeps its size; Sill streams
    /// one picture to every device, so the smallest budget is every device's picture): scaled down evenly to it, its shape
    /// kept (VirtualDesktopBudget.fitted), one line when it is. As it was for any other source, size or device.
    private func virtualDesktopBudgetHold(width: Int, height: Int, fps: Int) -> (width: Int, height: Int) {
        guard virtualDesktopChosenSize, let tightest = budgetDevices.min(by: { VirtualDesktopBudget.budget($0) < VirtualDesktopBudget.budget($1) }),
              let held = VirtualDesktopBudget.fitted(width: width, height: height, fps: fps, budget: VirtualDesktopBudget.budget(tightest)) else {
            budgetHold = nil
            budgetHoldLine = nil
            return (width, height)
        }
        budgetHold = (from: (width: width, height: height), fps: fps, to: held)
        let line = "Virtual Desktop: \(width)×\(height) at \(fps) Hz is more than \(tightest.name) takes "
            + "(\(VirtualDesktopBudget.budget(tightest)) pixels a second): streaming it at \(held.width)×\(held.height)."
        if line != budgetHoldLine { print(line) }
        budgetHoldLine = line
        return held
    }

    /// A device came, left or sent a viewport while the Desktop streams the Virtual Desktop at a chosen size: the picture
    /// the smallest budget now allows differs from the one streaming (a smaller device came, the last one left), so the
    /// Desktop starts again at it (`select`: the same capture, held anew).
    private func lookAtVirtualDesktopBudget() {
        publishBudgetDevices()
        guard virtualDesktopChosenSize, active == .desktop, !switching, !placeholderStreams, !shuttingDown,
              desktopLife.role == .virtualDesktop || (testVirtualDesktop && displays.isSaid(.desktop)),
              desktopOnSills(desktopStreamDisplay) else { return }
        let from = budgetHold?.from ?? (width: encoderAsked.width, height: encoderAsked.height)
        let fps = budgetHold?.fps ?? self.fps
        let tightest = budgetDevices.map(VirtualDesktopBudget.budget).min()
        let want = tightest.flatMap { VirtualDesktopBudget.fitted(width: from.width, height: from.height, fps: fps, budget: $0) } ?? from
        guard want.width != encoderAsked.width || want.height != encoderAsked.height else { return }
        Task { @MainActor in
            guard self.active == .desktop, !self.switching else { return }
            await self.select(.desktop)
        }
    }

    /// What this Mac's encoder carries of the Virtual Desktop's chosen size and rate (part B; Noah's agreed point 2: "Sill
    /// says what this Mac can carry"), for Sill for Mac's Settings and one line: whether its hardware takes a picture that
    /// wide (#295's check, HEVCEncoder.hardwareTakes: a session asked for and let go, a few milliseconds) and, while no
    /// device is connected, the frames a second it encodes that size at (EncoderProbe.throughput: about 0.1 to 0.3 s), each
    /// once a size and rate a run, off the main actor. On the software encoder, that. Never on a test host's hardware: a
    /// test host's are SILL_TEST_ENCODER's, said. Asked at start, at each change of the size or rate, and when the last
    /// device leaves (a measure that waited for it).
    private func lookAtVirtualDesktopEncoder() {
        guard config.virtualDesktop, case .fixed(let size)? = VirtualDesktopSize.choice(config.virtualDesktopSize) else {
            status.update { $0.virtualDesktop.encoder = nil; $0.virtualDesktop.encoderFor = nil }
            return
        }
        let hz = config.virtualDesktopHz
        let key = VirtualDesktopSize.id(size) + ":\(hz)"
        // The Desktop's capture of it: its points at the Resolution knob, held to its own scale (CaptureScale).
        let knob = CaptureScale.effective(knob: config.captureScale, displayScale: CGFloat(size.scale))
        let px = (width: evenPixels(CGFloat(size.widthPt) * knob), height: evenPixels(CGFloat(size.heightPt) * knob))
        func publish(_ e: VirtualDesktopBudget.Encoder) {
            encoderCarried[key] = e
            status.update { $0.virtualDesktop.encoder = e; $0.virtualDesktop.encoderFor = key }
            let note = VirtualDesktopBudget.encoderNote(width: px.width, height: px.height, hz: hz, encoder: e)
            let line = "Virtual Desktop: \(VirtualDesktopSize.words(config.virtualDesktopSize)) at \(VirtualDesktopSize.rateWords(hz)): "
                + (note ?? "this Mac's encoder carries it" + (e.fps == nil && e.widest == nil ? " as far as Sill knows (not measured yet)." : "."))
            if line != encoderCarriedLine { print(line) }
            encoderCarriedLine = line
        }
        if let known = encoderCarried[key], known.fps != nil || synthetic { publish(known); return }
        if synthetic || softwareOnly {
            // TEST ONLY: said, never measured.
            publish(testEncoder ?? VirtualDesktopBudget.Encoder(software: useSoftwareEncoder && !synthetic))
            return
        }
        if useSoftwareEncoder { publish(VirtualDesktopBudget.Encoder(software: true)); return }
        guard !encoderMeasuring else { return }
        let idle = catalog.clientCount == 0 && EncoderProbe.stuckProbes == 0
        encoderMeasuring = true
        Task { @MainActor in
            defer { self.encoderMeasuring = false }
            let result = await withCheckedContinuation { (c: CheckedContinuation<VirtualDesktopBudget.Encoder, Never>) in
                // A GCD thread, as the re-check's own test: the probe waits on a semaphore.
                DispatchQueue.global(qos: .utility).async {
                    var e = VirtualDesktopBudget.Encoder()
                    var size = px
                    if let held = EncoderLimit.held(width: px.width, height: px.height),
                       !HEVCEncoder.hardwareTakes(width: px.width, height: px.height) {
                        e.widest = EncoderLimit.side
                        size = held
                    }
                    if idle {
                        let t = EncoderProbe.throughput(width: size.width, height: size.height)
                        if t.ok { e.fps = t.fps }
                    }
                    c.resume(returning: e)
                }
            }
            guard !self.shuttingDown else { return }
            publish(result)
        }
    }

    /// The space a device's picture has now (VirtualDesktopSize's rule A, Noah 2026-11-24): its viewport's panel, the
    /// rectangle the stage fits a window to (VirtualStage.windowSize), never its room (Full Screen's, whether the controls
    /// show or not), which only tells a turn from a tap (VirtualDesktopSize.cause).
    private static func space(_ v: Viewport) -> CGSize { CGSize(width: v.width, height: v.height) }

    /// The screen a device's picture is on, as its viewport says (Viewport.screen, within ViewportBounds.screen): an
    /// iPhone's has its Virtual Desktop made pixel for pixel (Noah, 2026-11-24); nil from a device that says nothing
    /// (every build before 2026-11-25), sized as before.
    private static func screen(_ v: Viewport) -> VirtualDesktopSize.Screen? {
        guard let s = v.screen.flatMap({ ViewportBounds.screen($0) }) else { return nil }
        return VirtualDesktopSize.Screen(pixelWidth: s.pixelWidth, pixelHeight: s.pixelHeight, scale: s.scale, phone: s.phone == true)
    }

    /// The Virtual Desktop Match the device gives viewport `v`: an iPhone's pixel for pixel (but a size macOS did not keep
    /// this run), an iPad's and an older device's at least 800 points a side (VirtualDesktopSize.device(space:screen:refused:)).
    private func deviceSize(_ v: Viewport) -> VirtualDesktopSize.Size? {
        VirtualDesktopSize.device(space: Self.space(v), screen: Self.screen(v), refused: phoneRefused)
    }

    /// The size and rate the Virtual Desktop has when it is made now, by the person's choice (`t`'s virtualDesktopSize and
    /// virtualDesktopHz; Sill.app's Settings › Displays, the CLI's --virtual-desktop=…): This device's (the space its picture
    /// has, at Retina, VirtualDesktopSize.device, for viewport `vp`; #200's 1920×1080 with none), the main display's mode
    /// (VirtualDesktopSize.main), or a fixed size; the rate the chosen one, else the fastest
    /// connected device's screen's (VirtualDesktopSize.makeRate).
    private func virtualDesktopWanted(target t: HostConfig, viewport vp: Viewport?) -> (size: VirtualDesktopSize.Size, hz: Int) {
        let hz = VirtualDesktopSize.makeRate(choice: t.virtualDesktopHz, screens: deviceScreens, asked: devicesAsk, limit: t.maxFPS, keeps: ratesStay)
        switch VirtualDesktopSize.choice(t.virtualDesktopSize) ?? .device {
        case .device:
            return (vp.flatMap(deviceSize) ?? VirtualDesktopSize.fallback, hz)
        case .fixed(let size):
            return (size, hz)
        case .main:
            let m = mainDisplayMode()
            return (m.flatMap { VirtualDesktopSize.main(points: $0.points, scale: $0.scale) } ?? VirtualDesktopSize.fallback, hz)
        }
    }

    /// The main display's mode as the person set it (its "looks like" points and its pixels a point), for "Same as main
    /// display"; a test host's first stop under SILL_TEST_DISPLAYS. Nil with none.
    private func mainDisplayMode() -> (points: CGSize, scale: Int)? {
        if synthetic {
            guard let first = catalog.testDisplays?.first else { return nil }
            return (first.frame.size, Int(testDisplayScales[first.id] ?? 1))
        }
        guard let mode = CGDisplayCopyDisplayMode(CGMainDisplayID()), mode.width > 0 else { return nil }
        return (CGSize(width: mode.width, height: mode.height), max(1, Int((Double(mode.pixelWidth) / Double(mode.width)).rounded())))
    }

    /// What the Virtual Desktop now is, for following its device, kind 16, Sill.app's card and the Desktop's rate.
    private func virtualDesktopMade(_ size: VirtualDesktopSize.Size, hz: Int, asked: Int, backing: VirtualDesktopSize.Backing,
                                    device: ObjectIdentifier?, name: String?, at now: Double) {
        virtualDesktopNow = VirtualDesktopNow(size: size, hz: hz, askedHz: asked, madeHz: hz, backing: backing, device: device, deviceName: name,
                                              choice: config.virtualDesktopSize)
        virtualDesktopHad.insert(VirtualDesktopSize.id(size))
        desktopFollow = VirtualDesktopSize.Follow(made: size, at: now)
        headlessHz = Double(hz)
        status.update {
            $0.sillDisplay = HostStatusSnapshot.SillDisplay(widthPt: size.widthPt, heightPt: size.heightPt, scale: size.scale, hz: hz,
                                                            device: name, virtualDesktop: true)
        }
    }

    /// A make that failed: one line, no more tries this run until its switch is turned off and on; the stop leaves the cycle
    /// and the Desktop shows the main display.
    private func virtualDesktopFailed(_ why: String) {
        print("Virtual Desktop: could not make it (\(why)); off until it is turned off and on again.")
        virtualDesktopFailure = why
        refreshVirtualDesktop()
    }

    /// The Virtual Desktop goes, when its rule says so on a fresh look once a switch under way is over (a removal asked by an
    /// older look never acts on a newer state): the Desktop off it first, to the stop the catalog shows without it (the main
    /// display), so its capture never loses the display under it; its windows to the main display (DesktopWindowLedger,
    /// through Accessibility; off console none, the screen being another user's); then the display, and one line.
    private func removeVirtualDesktop() async {
        guard !virtualDesktopChanging else { return }
        virtualDesktopChanging = true
        defer {
            virtualDesktopChanging = false
            Task { @MainActor in self.lookAtVirtualDesktop() }
        }
        for _ in 0..<100 where switching { try? await Task.sleep(for: .milliseconds(50)) }
        let now = CFAbsoluteTimeGetCurrent()
        guard displays.exists(.desktop), desktopLife.role == .virtualDesktop, !shuttingDown,
              case .remove(let why) = desktopLife.look(virtualDesktopSeen(), at: now) else { return }
        sayVirtualDesktopWaited(.remove(why), now: now)
        _ = await takeVirtualDesktopAway(movesWindows: why != .offConsole) { moved, said in
            VirtualDesktopLife.removedLine(why, moved: moved.moved, of: moved.of, to: moved.to, grace: self.desktopLife.graceSeconds,
                                           stays: self.desktopLife.stays)
                + (said ? " (TEST ONLY: none was made.)" : "")
        }
    }

    /// The size of the Desktop's display there is: the Virtual Desktop's, or that of a Mac with no screen, which the card has as it came up.
    private var sillDesktopSize: VirtualDesktopSize.Size? {
        guard desktopLife.role == .headless else { return virtualDesktopNow?.size }
        return status.snapshot.sillDisplay.map { VirtualDesktopSize.Size(widthPt: $0.widthPt, heightPt: $0.heightPt, scale: $0.scale) }
    }

    /// Whether the Virtual Desktop there is can change Color as it is (VirtualDesktopColor): never failed to in this run, at the mode it was
    /// asked for, and of a size that lands at once.
    private var colorInPlace: Bool {
        guard !colorInPlaceFailed, let size = sillDesktopSize else { return false }
        if testVirtualDesktop || testHeadlessFile != nil { return testVirtualDisplay.map { VirtualDesktopColor.landsAtOnce(size, made: $0.made) } ?? false }
        guard let d = headlessDisplay, d.scale == size.scale, d.widthPt == size.widthPt, d.heightPt == size.heightPt, d.hasRequestedMode else { return false }
        return VirtualDesktopColor.landsAtOnce(size, made: VirtualDesktopSize.Size(widthPt: d.madeSize.width, heightPt: d.madeSize.height, scale: d.scale))
    }

    /// Drives one change of Color in place (VirtualDesktopColor) on the Desktop's display, or on a test host's said one (`display` nil), looking every
    /// 20 ms; nil when it went meanwhile. `told`: whether Sill's own process is told what Color says, which is what the open apps are told
    /// (measured). The main actor, which each applySettings: holds for about 0.3 s, as a follow's.
    private func driveColor(_ machine: inout VirtualDesktopColor, on display: VirtualDisplay?) async -> VirtualDesktopColor.Action? {
        var said = VirtualDesktopColor.TestTold(hdr: testDisplayHDR == true, size: machine.size, knobs: testVirtualDesktopKnobs)
        let hdr = machine.hdr
        func look() -> (reading: VirtualDesktopSize.Size?, told: Bool) {
            if let d = display {
                let r = d.reading.map { VirtualDesktopSize.Size(widthPt: $0.widthPt, heightPt: $0.heightPt, scale: $0.scale) }
                return (r, VirtualStage.room(of: d.displayID).map { HDRPolicy.isHDR(room: $0) == hdr } ?? false)
            }
            let r = testVirtualDisplay?.read(at: CFAbsoluteTimeGetCurrent())
            said.reads(r)
            return (r, said.told == hdr)
        }
        var action = machine.first
        while !shuttingDown, displays.exists(.desktop), headlessDisplay === display {
            switch action {
            case .apply(let s):
                let answered: Bool
                if let d = display {
                    answered = (try? d.applyModes([VirtualDisplay.ModeSize(width: s.widthPt, height: s.heightPt)], hdr: hdr)) ?? false
                } else {
                    answered = said.apply(hdr: hdr) && testVirtualDisplay?.apply(s, at: CFAbsoluteTimeGetCurrent()) == true
                    if answered { testDisplayHDR = hdr }
                }
                let now = look()
                action = machine.applied(answered, reading: now.reading, told: now.told, at: CFAbsoluteTimeGetCurrent())
            case .wait:
                try? await Task.sleep(for: .milliseconds(20))
                let now = look()
                action = machine.saw(now.reading, told: now.told, at: CFAbsoluteTimeGetCurrent())
            case .done, .swap:
                return action
            }
        }
        return nil
    }

    /// Color changed (VirtualDesktopLife's `.inPlace`, and `.swap` where that cannot be). In place: the Virtual Desktop changes as it is
    /// (`driveColor`), its windows where they are, and the Desktop starts on it once more, in the new Color's picture. Where that
    /// does not come to it, or while a device shows a display that cannot, another display, just like it but
    /// for HDR, is made beside it (SillDisplays.makeInPlace), its windows go over once, the Desktop starts on it, and then the old
    /// one goes. The capture is stopped first, so the devices keep the last picture (a keyframe one asks for is the last frame's):
    /// they see neither the windows go nor, while macOS gives both displays one number (DisplayNumbers), the other one's picture.
    /// The Desktop is never on another display for this. A new one that is no use goes, and the old one is shown again
    /// (`swapEnd`). A pick, a step or the last device leaving goes on as ever meanwhile, and what it left is what starts. A test
    /// host only says it.
    private func swapVirtualDesktop() async {
        guard !virtualDesktopChanging else { return }
        virtualDesktopChanging = true               // a look meanwhile is left to its end, which looks again
        virtualDesktopResizing = true               // and the Desktop's display follower too
        var owed: StreamSource?                     // whose picture stands still, until it is started again
        defer {
            virtualDesktopResizing = false
            virtualDesktopChanging = false
            let left = owed                         // a display that went meanwhile ended this early: never a picture left standing
            Task { @MainActor in
                if let left { await self.startAgainAfterSwap(left) }
                self.lookAtVirtualDesktop()
                self.lookAtHDR()
                await self.followDesktopDisplay()   // a Desktop that showed another display as this began
            }
        }
        await switchOver()
        var now = CFAbsoluteTimeGetCurrent()
        // Beside a working screen, or a Mac's only display (HeadlessDesktopPolicy).
        let role = desktopLife.role ?? .virtualDesktop
        guard !switching, !shuttingDown, !releasingHeadless, displays.exists(.desktop), let size = sillDesktopSize else { return }
        let inPlace: Bool
        switch desktopLife.look(virtualDesktopSeen(), at: now) {
        case .inPlace(let why): inPlace = true; sayVirtualDesktopWaited(.inPlace(why), now: now)
        case .swap(let why): inPlace = false; sayVirtualDesktopWaited(.swap(why), now: now)
        default: return
        }
        let hdr = HDRPolicy.displayHDR(hdrSeen(making: true)), old = headlessDisplay, oldID = old?.displayID ?? 0
        let source = active, held = !placeholderStreams && (source == .desktop ? desktopOnSills(desktopStreamDisplay)
            : asItIs?.lands.map { virtualDesktopBounds()?.contains($0) == true } == true)
        if held { owed = source; await capture.stop(); await syntheticCapture.stop() }
        if inPlace {
            let made = old.map { VirtualDesktopSize.Size(widthPt: $0.madeSize.width, heightPt: $0.madeSize.height, scale: $0.scale) } ?? testVirtualDisplay?.made ?? size
            let backing = old.map { VirtualDesktopSize.Backing(wide: $0.backing.wide, high: $0.backing.high) } ?? testVirtualDisplay?.backing
            let other = backing.flatMap { VirtualDesktopColor.other(than: size, made: made, backing: $0) }
            var machine = VirtualDesktopColor(size: size, other: other, hdr: hdr, at: CFAbsoluteTimeGetCurrent())
            let outcome = await driveColor(&machine, on: old)
            // Gone meanwhile (macOS removed it, switched off, Quit): its own line said so.
            guard let outcome, headlessDisplay === old, !shuttingDown else { return }
            if case .swap(let why, let ms) = outcome {
                print(machine.failedLine(why, ms: ms, headless: role == .headless))
                colorInPlaceFailed = true
                if case .astray(let reads?) = why, role == .virtualDesktop {
                    // Whatever comes next, it is known for what it is, and is followed back to its size.
                    virtualDesktopNow?.size = reads
                    desktopFollow = VirtualDesktopSize.Follow(made: reads, at: CFAbsoluteTimeGetCurrent())
                    desktopFollow?.saw(size, cause: .unknown, at: CFAbsoluteTimeGetCurrent())
                }
                // The picture stands still already: another takes its place at once, by the same rule, asked as if nothing had changed.
                now = CFAbsoluteTimeGetCurrent()
                var seen = virtualDesktopSeen()
                seen.remakes = true
                guard case .swap = desktopLife.look(seen, at: now) else { return }
            } else {
                desktopLife.changedInPlace(at: CFAbsoluteTimeGetCurrent())
                if let old {
                    // ScreenCaptureKit lists a size a moment after CoreGraphics reads it.
                    _ = await displays.waitUntilListed(old, as: .desktop, timeout: 1.5, points: (width: size.widthPt, height: size.heightPt))
                    await catalog.refreshWindows()
                }
                if held { owed = nil; await startAgainAfterSwap(source) }
                print(machine.doneLine(id: old?.displayID, ms: machine.ms(CFAbsoluteTimeGetCurrent()), held: held, headless: role == .headless))
                guard let old, headlessDisplay === old, !shuttingDown else { return }
                if hdr {
                    print(HDRPolicy.displayLine("the Virtual Desktop", id: old.displayID, reference: VirtualDisplay.isReference, room: VirtualStage.room(of: old.displayID)))
                }
                // A size macOS had saved these screens at can bring it back as the main display (MainDisplay).
                if desktopLife.handsBackAtMake(virtualDesktopSeen()), let line = await giveMainBack() { print(line) }
                lookAtDisplays(changed: true)
                return
            }
        }
        screensBefore = MainDisplay.before(now: placesNow(), kept: screensBefore)
        displays.willMake(.desktop)
        guard let old else {
            // TEST ONLY: said, never made (SillDisplays.say): the same stop, HDR or not from here on.
            displays.remove(.desktop)
            displays.say(.desktop)
            testDisplayHDR = hdr
            desktopLife.made(role, at: now)
            desktopLife.swapped(at: now)
            if held { owed = nil; await startAgainAfterSwap(source) }
            print(VirtualDesktopLife.swappedLine(hdr: hdr, ids: nil, ms: Int((CFAbsoluteTimeGetCurrent() - now) * 1000), moved: 0, of: 0, held: held, headless: role == .headless))
            return
        }
        let new: VirtualDisplay
        do {
            new = try displays.makeInPlace(.desktop, size: VirtualDisplay.ModeSize(width: size.widthPt, height: size.heightPt), hdr: hdr)
        } catch {
            virtualDesktopStays(hdr: hdr, why: "\(error)")
            return
        }
        desktopLife.made(role, at: now)
        let up = await displays.waitUntilUp(new, as: .desktop, timeout: 3, mayMake: { !lockReading.locked }), d = up.display
        // macOS took it again: the old one is the role's still (SillDisplays.lost). Gone altogether: that removal said so.
        guard headlessDisplay === d else {
            if headlessDisplay === old, !shuttingDown { virtualDesktopStays(hdr: hdr, why: "macOS removed the new display") }
            return
        }
        let b = d.bounds
        let came = b.width > 0 ? VirtualDesktopSize.Size(widthPt: Int(b.width), heightPt: Int(b.height), scale: d.currentScale) : nil
        let listed = came == nil ? nil : await displays.waitUntilListed(d, as: .desktop, timeout: 3)
        guard headlessDisplay === d, !shuttingDown else { return }
        if case .back(let why) = VirtualDesktopLife.swapEnd(like: size, came: came, shares: up.shares.map { _ in DisplayNumbers.summary },
                                                            listed: listed != nil, locked: lockReading.locked) {
            displays.putBack(.desktop)
            desktopLife.swapped(at: CFAbsoluteTimeGetCurrent())
            virtualDesktopStays(hdr: hdr, why: why)
            return
        }
        if hdr {
            print(HDRPolicy.displayLine("the Virtual Desktop", id: d.displayID, reference: VirtualDisplay.isReference, room: VirtualStage.room(of: d.displayID)))
        }
        // macOS may have brought it up as the main display, as at a make (MainDisplay).
        if desktopLife.handsBackAtMake(virtualDesktopSeen()), let line = await giveMainBack() { print(line) }
        let moved = await moveVirtualDesktopWindows(from: old, to: d)
        displays.turnOver(.desktop)
        if let hz = virtualDesktopNow?.hz { virtualDesktopNow?.madeHz = hz }    // the new one was made at the rate the old one had now
        if virtualDesktopNow?.size != size {                // the old one had gone astray
            virtualDesktopNow?.size = size
            desktopFollow = VirtualDesktopSize.Follow(made: size, at: now)
        }
        // Until the catalog's look has it as the stop: a look can go unanswered, or land after an older one.
        for _ in 0..<15 {
            await catalog.refreshWindows()
            if role == .headless ? catalog.display?.displayID == d.displayID : !catalog.virtualDesktopStop || catalog.desktopCandidates.contains(where: { $0.id == d.displayID }) { break }
            try? await Task.sleep(for: .milliseconds(100))
        }
        if held { owed = nil; await startAgainAfterSwap(source) }
        let ms = Int((CFAbsoluteTimeGetCurrent() - now) * 1000)
        guard headlessDisplay === d, !shuttingDown else { return }
        await displays.oldGoes(.desktop)
        desktopLife.swapped(at: CFAbsoluteTimeGetCurrent())
        guard headlessDisplay === d, !shuttingDown else { return }
        if !moved.full.isEmpty {
            let access = WindowSizer.DesktopWindows(ax: WindowSizer.AXWindows(sizer: sizer))
            for w in moved.full { _ = access.goFullScreen(w) }
        }
        print(VirtualDesktopLife.swappedLine(hdr: hdr, ids: (old: oldID, new: d.displayID), ms: ms, moved: moved.moved, of: moved.of, held: held, headless: role == .headless))
        // macOS arranges the displays anew as the old one goes, too.
        if desktopLife.handsBackAtMake(virtualDesktopSeen()), let line = await giveMainBack() { print(line) }
        lookAtDisplays(changed: true)
    }

    /// A switch under way first, at most 5 s: `select` would return at once.
    private func switchOver() async {
        for _ in 0..<100 where switching { try? await Task.sleep(for: .milliseconds(50)) }
    }

    /// What a swap held starts on the display there is now, if it is what streams still; the Desktop on its stop, whichever a
    /// device has stepped to meanwhile (the display follower waited for this).
    private func startAgainAfterSwap(_ source: StreamSource) async {
        await switchOver()
        guard active == source, !switching, !shuttingDown else { return }
        await select(source)
    }

    /// A swap that came to nothing: `why` for the line, and Color asks no more until it is chosen again; nil: asked again after the
    /// unlock. What was held is shown again at the swap's end.
    private func virtualDesktopStays(hdr: Bool, why: String?) {
        guard let why else { return }
        print(VirtualDesktopLife.swapFailedLine(hdr: hdr, why: why, changed: headlessDisplay?.hdr == hdr))
        hdrStaysAsMade = true
    }

    /// Every window on `old` to the same place on `new` (DesktopWindowLedger.moveAllOut, as they go to the main display), out of
    /// full screen first; then waits until the window server shows them off `old`, a second at most (StageRelease: a display
    /// that goes sooner has macOS move them to the main one). The windows' own homes (VirtualDesktopApps) and the book stay as
    /// they are: they are on the Virtual Desktop still. Without Accessibility none moves, and macOS moves them as `old` goes.
    /// `full`: those that were in full screen there, to go back into it once `old` has gone.
    private func moveVirtualDesktopWindows(from old: VirtualDisplay, to new: VirtualDisplay) async -> (moved: Int, of: Int, full: [WindowSizer.Placement]) {
        let from = old.bounds, to = new.bounds
        guard AXIsProcessTrusted(), !from.isEmpty, !to.isEmpty, let windows = windowsOn(from) else { return (0, 0, []) }
        func area(_ r: CGRect) -> CGRect { WindowSizer.visibleArea(around: r).flatMap { $0.intersects(r) ? $0 : nil } ?? r }
        var access = WindowSizer.DesktopWindows(ax: WindowSizer.AXWindows(sizer: sizer))
        var over = DesktopWindowLedger.Book<WindowSizer.Placement>()
        let full = windows.filter { access.isFullScreen($0.w) }
        let n = DesktopWindowLedger.moveAllOut(windows, area: area(from), mainArea: area(to), on: &access, into: &over, full: Set(full.map { $0.id }))
        let t0 = Date()
        while Date().timeIntervalSince(t0) < StageRelease.commitDeadline, over.items.contains(where: { id, item in
            !StageRelease.leftStage(listed: WindowSizer.liveBounds(of: id), home: item.entry.put, stage: from)
        }) { try? await Task.sleep(for: .seconds(StageRelease.pollInterval)) }
        return (n.moved, n.of, over.takeAll().filter { $0.item.entry.fullScreen }.map { $0.item.handle })
    }

    /// The Virtual Desktop taken away (a removal its rule said, or a follow in place that could not put it back at 2x):
    /// the Desktop off it first, to the stop the catalog shows without it (the main display), so its capture never loses the
    /// display under it; its windows to the main display (`movesWindows`; off console none, the screen being another
    /// user's); then the display, and the line `line` gives for the windows moved (`said`: a test host's, none made).
    /// False when it went meanwhile, or Sill quits. The caller holds `virtualDesktopChanging`.
    private func takeVirtualDesktopAway(movesWindows: Bool, line: ((moved: Int, of: Int, to: String), Bool) -> String) async -> Bool {
        let made = headlessDisplay?.displayID
        endMirror()                     // the Mac's screens their own first: the Desktop and the windows go to one of them
        catalog.sillsAsVirtualDesktop = false
        removeTestVirtualStop()
        if active == .desktop, !placeholderStreams, desktopOnSills(desktopStreamDisplay) {
            await catalog.refreshWindows()
            for _ in 0..<100 where switching { try? await Task.sleep(for: .milliseconds(50)) }
            if active == .desktop, !switching { await select(.desktop) }
            for _ in 0..<100 where switching { try? await Task.sleep(for: .milliseconds(50)) }
        }
        guard displays.exists(.desktop), !shuttingDown, headlessDisplay?.displayID == made else { return false }
        let moved = !movesWindows ? (moved: 0, of: 0, to: "") : moveVirtualDesktopWindowsOut(waitsForFullScreen: true)
        displays.remove(.desktop)
        desktopLife.removed(at: CFAbsoluteTimeGetCurrent())
        virtualDesktopGone()
        print(line(moved, made == nil))
        lookAtDisplays(changed: true)
        refreshVirtualDesktop()
        return true
    }

    /// Forgotten as it goes (removed, or by macOS): what it was, its follow, its rate, its status; an app still waited for to
    /// go on it (Open Apps on the Virtual Desktop) is waited for no more, one line each.
    private func virtualDesktopGone() {
        // Bring Windows to the Desktop's waits stay: their window comes to whichever Desktop shows when it appears.
        for b in desktopLaunches.bundleIDs where bringFills[b] == nil {
            desktopLaunches.took(b)
            print(VirtualDesktopApps.goneBeforeLine(app: appName(b)))
        }
        endMirror()                     // macOS took it: each screen's mode and place as they were
        virtualDesktopNow = nil
        desktopFollow = nil
        testVirtualDisplay = nil
        testDisplayHDR = nil
        hdrStaysAsMade = false
        headlessHz = nil
        catalog.sillsAsVirtualDesktop = false
        status.update { $0.sillDisplay = nil }
    }

    /// The display changed roles (VirtualDesktopLife): the last real screen went while it was the Virtual Desktop, and it is
    /// a Mac with no screen's now (HeadlessDesktopPolicy.Watch's, kept first in the Desktop's pool); or a real screen came
    /// back while a device showed it with the switch on, and it is the Virtual Desktop again, beside the real screens.
    private func virtualDesktopRoleChanged(from before: VirtualDesktopLife.Role?) {
        guard let now = desktopLife.role, before != nil else { return }
        if now == .headless {
            catalog.sillsAsVirtualDesktop = false
            catalog.keepsSills = true
            desktopFollow = nil
            status.update { $0.sillDisplay?.virtualDesktop = false }
            print("Virtual Desktop: no real screen works now; it is this Mac's only display until one does.")
        } else {
            catalog.sillsAsVirtualDesktop = true
            catalog.keepsSills = false
            if let s = status.snapshot.sillDisplay {
                let size = VirtualDesktopSize.Size(widthPt: s.widthPt, heightPt: s.heightPt, scale: s.scale)
                // The headless display was made at its own size alone (2a): its backing is its own pixels, so a size the
                // device asks for later is taken at the next make.
                let own = headlessDisplay?.backing ?? (wide: size.widthPt * size.scale, high: size.heightPt * size.scale)
                virtualDesktopNow = VirtualDesktopNow(size: size, hz: s.hz, askedHz: s.hz, madeHz: s.hz, backing: VirtualDesktopSize.Backing(wide: own.wide, high: own.high),
                                                      device: nil, deviceName: s.device)
                desktopFollow = VirtualDesktopSize.Follow(made: size, at: CFAbsoluteTimeGetCurrent())
            }
            status.update { $0.sillDisplay?.virtualDesktop = true }
            print("Virtual Desktop: a real screen works again; Sill's display stays as the Virtual Desktop, "
                  + (virtualDesktopShown ? "which a device shows." : "whose device is still connected."))
        }
    }

    /// The windows on the Virtual Desktop now, to the main display (DesktopWindowLedger.moveAllOut): each app's window of
    /// layer 0 on screen, not Sill's own, more of it there than on any other display (`isOn`), matched to its Accessibility
    /// window by its app and frame (as the stage finds a stranger on its display), moved to the same share of the main
    /// display's visible area, its size kept, and kept in the book to come back. Synchronous, so Quit and the signals run
    /// it. Without Accessibility none moves: macOS moves them as the display goes. The main display while the Virtual
    /// Desktop is it (the never-main rule): the first real screen. A window brought over for an app picked from a device's
    /// Apps list goes back where it was instead (VirtualDesktopApps.moveAllOut), one line for those. How many of the rest
    /// moved, of how many, and where.
    private func moveVirtualDesktopWindowsOut(waitsForFullScreen: Bool) -> (moved: Int, of: Int, to: String) {
        if testApps != nil { return moveTestWindowsOut() }      // TEST ONLY: a test host's said windows
        guard let d = headlessDisplay, d.displayID != 0 else { return (0, 0, "") }
        let bounds = CGDisplayBounds(d.displayID)
        let target = CGMainDisplayID() != d.displayID ? CGMainDisplayID()
            : (catalog.desktopCandidates.first { $0.role == .screen && $0.id != d.displayID }?.id ?? CGMainDisplayID())
        let name = SafeText.label(VirtualStage.screen(for: target)?.localizedName ?? "the main display", limit: 64)
        let targetBounds = CGDisplayBounds(target)
        // Each display's visible area as AppKit has it, or its bounds where NSScreen does not list it: never another's.
        let area = WindowSizer.visibleArea(around: bounds).flatMap { $0.intersects(bounds) ? $0 : nil } ?? bounds
        guard AXIsProcessTrusted(), !targetBounds.isEmpty, !targetBounds.intersects(bounds) else { return (0, 0, name) }
        let mainArea = WindowSizer.visibleArea(around: targetBounds).flatMap { $0.intersects(targetBounds) ? $0 : nil } ?? targetBounds
        guard var windows = windowsOn(bounds) else { return (0, 0, name) }
        var access = WindowSizer.DesktopWindows(ax: WindowSizer.AXWindows(sizer: sizer), fullScreenWait: waitsForFullScreen ? 2 : 0)
        // Those in full screen there now go back into it when the Virtual Desktop returns (DesktopWindowLedger.Entry).
        let full = windows.filter { access.isFullScreen($0.w) }
        // Under one in full screen no list has the others: it comes out first (each asked once), then all of them go.
        if waitsForFullScreen, !full.isEmpty {
            for f in full { _ = access.leaveFullScreen(f.w) }
            access.fullScreenWait = 0
            windows = VirtualDesktopApps.uncovered(full, then: windowsOn(bounds) ?? [])
        }
        let n = VirtualDesktopApps.moveAllOut(windows, homes: &desktopHomes, area: area, mainArea: mainArea, on: &access, into: &desktopBook,
                                              full: Set(full.map { $0.id }))
        if let line = VirtualDesktopApps.homeLine(n.home) { print(line) }
        return (n.moved, n.of, name)
    }

    /// The windows on the display with these `bounds`, each with what moves it: each app's of layer 0 on screen, not Sill's own, more of
    /// it there than on any other display (`isOn`), matched to its Accessibility window by its app and frame. Nil: no answer.
    private func windowsOn(_ bounds: CGRect) -> [(id: CGWindowID, w: WindowSizer.Placement)]? {
        let screens = WindowSizer.displayFrames()
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return nil }
        var windows: [(id: CGWindowID, w: WindowSizer.Placement)] = []
        for info in list {
            guard (info[kCGWindowLayer as String] as? Int) == 0, (info[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let id = info[kCGWindowNumber as String] as? CGWindowID,
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid != getpid(),
                  let b = info[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: b as CFDictionary),
                  DesktopWindowLedger.isOn(rect, bounds, among: screens),
                  let ax = WindowSizer.axWindow(pid: pid, frame: rect) else { continue }
            AXUIElementSetMessagingTimeout(ax, 1.0)
            // No title: Sill.log names no window (the plan's privacy rule); the app's name alone.
            windows.append((id, WindowSizer.Placement(windowID: id, pid: pid, element: ax, originalFrame: rect,
                                                      appName: (info[kCGWindowOwnerName as String] as? String) ?? "?", title: "")))
        }
        return windows
    }

    /// The windows Sill moved off the Virtual Desktop, back now that it returned (DesktopWindowLedger.bringBack): each still
    /// where Sill put it goes back to its place, scaled into its new area when that changed; one line.
    private func bringVirtualDesktopWindowsBack(to bounds: CGRect) {
        guard !desktopBook.isEmpty, AXIsProcessTrusted() else { return }
        // Its visible area as AppKit has it, or its bounds while NSScreen does not list it yet (just made): never another
        // display's area, which would leave each window where it is and forget it.
        let area = WindowSizer.visibleArea(around: bounds).flatMap { $0.intersects(bounds) ? $0 : nil } ?? bounds
        var access = WindowSizer.DesktopWindows(ax: WindowSizer.AXWindows(sizer: sizer))
        let n = DesktopWindowLedger.bringBack(&desktopBook, area: area, on: &access)
        if let line = DesktopWindowLedger.backLine(n) { print(line) }
    }

    // MARK: Open Apps on the Virtual Desktop (HostConfig.virtualDesktopApps; VirtualDesktopApps)
    //
    // Noah, 2026-11-29: an app picked from a device's Apps list while the stream shows the Virtual Desktop opens there and the
    // devices stay on it; one open already has its window moved over, and back where it was when the Virtual Desktop goes
    // (`moveVirtualDesktopWindowsOut`). The rules are VirtualDesktopApps'; here, what the Mac (or a test host) says of an app's
    // windows, and the moves, through the same Accessibility as the Virtual Desktop's own (WindowSizer.DesktopWindows).

    /// A launch from a device's Apps list (kind 7), on the Virtual Desktop when VirtualDesktopApps.route says so: the app's
    /// window brought there (or forward, on it already), or the app opened as before and its first window waited for; true
    /// then, and nothing is picked. False: as before. Without Accessibility, as before too, with one line.
    private func launchOnVirtualDesktop(_ bundleID: String, asker: ObjectIdentifier) async -> Bool {
        let route = DesktopBring.launchRoute(knows: desktopPickers.contains(asker), appsOn: target.virtualDesktopApps,
                                             shown: virtualDesktopShown, exists: virtualDesktopBounds() != nil)
        // TEST ONLY: a said app picked as before is only said so (no app has its bundle ID: nothing would open anyway).
        if route == .pick, let a = testApps?.app(bundleID) { print(VirtualDesktopApps.TestApps.asBeforeLine(app: a.name)); return true }
        guard route == .virtualDesktop else { return false }
        guard testApps != nil || AXIsProcessTrusted() else {
            print(VirtualDesktopApps.pickedLine(app: appName(bundleID), why: .noAccessibility))
            return false
        }
        gestureChords.forget()              // the app comes forward, which closes a view a gesture opened
        pendingLaunch = nil                 // nothing is picked, an earlier launch's window neither
        desktopLaunches.took(bundleID)      // asked again: waited for afresh below if it still has no window
        let device = deviceName(id: asker)
        // None of its windows on a screen, but one in the Mac's full screen, or on the desktop such an app covers.
        if testApps == nil, let id = reach(window: nil, app: bundleID), let w = catalog.window(id: id) {
            if catalog.fullScreen[id] != nil {
                print(VirtualDesktopApps.pickedLine(app: appName(bundleID), why: .fullScreen))
                await handlePick(.window(id), why: .picked(device: device, fromNothing: false))
                return true
            }
            if isAway(id), await bringSpaceForward(w) { await catalog.refreshWindows() }
        }
        if await bringToVirtualDesktop(bundleID, device: device) { return true }
        // Not running, or no standard window on screen: opened as before, without taking focus, its first window waited for.
        if let t = testApps {
            // TEST ONLY: nothing opened; its first window said to appear after its seconds, as the catalog would list it.
            guard let a = t.app(bundleID) else { return true }
            if a.frame != nil {
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(a.after))
                    guard self.testApps?.appear(bundleID) == true else { return }
                    _ = await self.desktopLaunchesLooked([bundleID])
                }
            }
        } else {
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) ?? catalog.installedAppURL(for: bundleID)
            else { return true }
            let config = NSWorkspace.OpenConfiguration()
            config.activates = false
            NSWorkspace.shared.openApplication(at: url, configuration: config) { _, error in
                if let error { print("Launch failed: \(error.localizedDescription)") }
            }
        }
        desktopLaunches.ask(bundleID, at: CFAbsoluteTimeGetCurrent(), by: device)
        print(VirtualDesktopApps.openingLine(app: appName(bundleID), device: device)
              + (testApps != nil ? " (TEST ONLY: said; nothing opened.)" : ""))
        let wait = testApps?.wait ?? VirtualDesktopApps.Waits.seconds
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(wait + 0.05))
            for b in self.desktopLaunches.expire(at: CFAbsoluteTimeGetCurrent(), seconds: wait) {
                print(self.bringFills.removeValue(forKey: b) != nil ? DesktopBring.expiredLine(app: self.appName(b), seconds: wait)
                                                                    : VirtualDesktopApps.expiredLine(app: self.appName(b), seconds: wait))
            }
        }
        return true
    }

    /// A look at the windows while apps wait to go on the Virtual Desktop (`windowsChanged`: the bundle IDs listed now; a test
    /// host's said window): each with a standard window on screen has it brought over. True when one was picked as before
    /// instead (the caller's look is then over).
    private func desktopLaunchesLooked(_ listed: Set<String>) async -> Bool {
        let start = active
        for bundleID in desktopLaunches.bundleIDs where listed.contains(bundleID) {
            guard let ask = desktopLaunches.asked[bundleID] else { continue }
            // One look at a time for an app: `lookForBrought`'s and the catalog's polls may meet while it answers.
            guard lookedFor.insert(bundleID).inserted else { continue }
            defer { lookedFor.remove(bundleID) }
            if let fill = bringFills[bundleID] {
                // Bring Windows to the Desktop: to the Desktop shown now.
                _ = await bringNow(window: nil, app: bundleID, fill: fill, device: ask.device, waited: true)
            } else if virtualDesktopShown {
                _ = await bringToVirtualDesktop(bundleID, device: ask.device)
            } else if switching {
                continue                        // not known yet what the devices look at: the next look
            } else if active == .desktop {
                // They look at another of the Desktop's stops since: the window comes there, not where none of them looks.
                _ = await bringNow(window: nil, app: bundleID, fill: false, device: ask.device, waited: true)
            } else {
                desktopLaunches.took(bundleID)
                print(VirtualDesktopApps.lookedAwayLine(app: appName(bundleID)))
            }
        }
        // Something picked meanwhile, by a device too: what the caller read before it is stale.
        return active != start
    }

    /// The app's window to the Virtual Desktop now, for `device` (VirtualDesktopApps.choose): on it already, forward there;
    /// on a real screen, moved over and forward; refused, or in full screen, picked as before. One line each; the app waits
    /// no more. False, and nothing done, when it has no standard window on screen (not running, a splash, a panel).
    private func bringToVirtualDesktop(_ bundleID: String, device: String) async -> Bool {
        guard let vd = virtualDesktopBounds() else { return false }
        if testApps != nil {   // TEST ONLY: the said windows through the same rules; nothing moved, picked or activated
            guard let line = testApps?.bring(bundleID, virtualDesktop: vd, screens: catalog.testDisplays?.map(\.frame) ?? [], device: device,
                                             homes: &desktopHomes) else { return false }
            desktopLaunches.took(bundleID)
            print(line)
            return true
        }
        let app = appName(bundleID)
        guard let own = WindowCatalog.running(bundleID)?.processIdentifier else { return false }
        let screens = WindowSizer.displayFrames()
        var pid = own
        var windows: [WindowSizer.AppWindow] = []
        var choice = VirtualDesktopApps.Choice.none
        // The app's own process, then a helper of its that draws its windows (ShownApp): the first with one to bring.
        for process in catalog.processes(of: bundleID, own: own) {
            pid = process
            // Off the main thread: an app still launching may not answer for a second at a time.
            windows = await AppReach.run(on: AppReach.waited) { WindowSizer.appWindows(pid: process) }
            guard virtualDesktopBounds() == vd else { return false }        // gone or resized meanwhile: the next look
            choice = VirtualDesktopApps.choose(windows.map(\.window), virtualDesktop: vd, among: screens)
            if choice != .none { break }
        }
        guard choice != .none else { return false }
        desktopLaunches.took(bundleID)
        func appWindow(_ id: CGWindowID) -> WindowSizer.AppWindow? { windows.first { $0.window.id == id } }
        switch choice {
        case .there(let id):
            forward(pid: pid, element: appWindow(id)?.element)
            print(VirtualDesktopApps.thereLine(app: app, device: device))
        case .move(let id):
            guard let w = appWindow(id), let element = w.element else { return false }
            let area = WindowSizer.visibleArea(around: vd).flatMap { $0.intersects(vd) ? $0 : nil } ?? vd
            let p = WindowSizer.Placement(windowID: id, pid: pid, element: element, originalFrame: w.window.frame, appName: app, title: "")
            var access = WindowSizer.DesktopWindows(ax: WindowSizer.AXWindows(sizer: sizer), fullScreenWait: 0)
            switch VirtualDesktopApps.bring(id, p, virtualDesktop: vd, area: area, screens: screens, on: &access, homes: &desktopHomes) {
            case .moved(let took):
                forward(pid: pid, element: element)
                print(VirtualDesktopApps.movedLine(app: app, from: w.window.frame, to: took,
                                                   fitted: VirtualDesktopApps.fitted(w.window.frame, to: area), device: device))
            case .refused:
                print(VirtualDesktopApps.pickedLine(app: app, why: .refused))
                await handlePick(.window(id), why: .picked(device: device, fromNothing: false))
            case .gone:
                break
            }
        case .fullScreen(let id):
            print(VirtualDesktopApps.pickedLine(app: app, why: .fullScreen))
            await handlePick(.window(id), why: .picked(device: device, fromNothing: false))
        case .none:
            break
        }
        return true
    }

    /// A window on the Virtual Desktop comes forward there for the device that asked: its app made active (Accessibility, as a
    /// pick's in regular mode), the window raised and made key, so the device's keys go to it: on the Desktop they go to the
    /// Mac's active app, and nothing else would bring it forward.
    private func forward(pid: pid_t, element: AXUIElement?) {
        guard activate(pid: pid), let element else { return }
        if WindowSizer.raise(element) { Stats.shared.bump("win.raised") }
        WindowSizer.makeKey(element)
    }

    /// The Virtual Desktop's bounds in global points while it exists in that role: its display's, or a test host's said stop's
    /// (`testVirtualDesktopFrame`); nil otherwise.
    private func virtualDesktopBounds() -> CGRect? {
        guard displays.exists(.desktop), desktopLife.role == .virtualDesktop else { return nil }
        if testVirtualDesktop { return testVirtualDesktopFrame() }
        guard let d = headlessDisplay, d.displayID != 0 else { return nil }
        return CGDisplayBounds(d.displayID)
    }

    /// An app's name for a line: the running app's, the Apps list's, a test app's, else its bundle ID.
    private func appName(_ bundleID: String) -> String {
        if let a = testApps?.app(bundleID) { return a.name }
        let name = WindowCatalog.running(bundleID)?.localizedName
            ?? catalog.installedApps.first { $0.bundleID == bundleID }?.name ?? bundleID
        return SafeText.label(name, limit: 64)
    }

    /// TEST ONLY: the said Virtual Desktop's frame, its test stop's (addTestVirtualStop), and while it goes, after its stop
    /// left the list, where that stop was (to the right of the others, at its size).
    private func testVirtualDesktopFrame() -> CGRect? {
        guard testVirtualDesktop, let stops = catalog.testDisplays else { return nil }
        if let s = stops.first(where: { $0.id == Self.testVirtualDesktopID }) { return s.frame }
        guard let size = virtualDesktopNow?.size else { return nil }
        let right = stops.map(\.frame.maxX).max() ?? 0
        return CGRect(x: right, y: 0, width: CGFloat(size.widthPt), height: CGFloat(size.heightPt))
    }

    /// TEST ONLY: SILL_TEST_VD_APPS' said windows off the said Virtual Desktop as it goes, as a Mac's go (TestApps.goOut).
    private func moveTestWindowsOut() -> (moved: Int, of: Int, to: String) {
        guard let vd = testVirtualDesktopFrame(), let stops = catalog.testDisplays, let main = stops.first,
              let n = testApps?.goOut(virtualDesktop: vd, main: main.frame, screens: stops.map(\.frame), homes: &desktopHomes) else { return (0, 0, "") }
        if let line = n.line { print(line) }
        return (n.moved, n.of, main.name ?? "the main display")
    }

    /// TEST ONLY: SILL_TEST_VD_APPS' said windows back on the said Virtual Desktop as it returns, as a Mac's come back.
    private func bringTestWindowsBack() {
        guard let vd = testVirtualDesktopFrame(), let stops = catalog.testDisplays,
              let line = testApps?.comeBack(virtualDesktop: vd, screens: stops.map(\.frame)) else { return }
        print(line)
    }

    /// The Virtual Desktop's switch turned on or off (`adopt`). On: its stop joins the cycle, and the device that turned it
    /// on is shown it at once (open decision 12 (a)): the Desktop on its stop, which makes it. Off: the stop leaves (a
    /// Desktop on it goes to the main display) and the display goes as its rule says (`.switchedOff`, spaced).
    private func virtualDesktopSwitched(on: Bool) {
        if on { virtualDesktopFailure = nil }          // turned off and on: a failed make is tried again
        refreshVirtualDesktop()
        let shows = showVirtualDesktopTo
        showVirtualDesktopTo = nil
        if on, let id = shows, connections[id] != nil, catalog.virtualDesktopStop, !lockReading.locked {
            desktopAsker = id
            catalog.chooseDesktopDisplay(DesktopDisplays.virtualDesktopChoice)
            print("Desktop: \(VirtualDesktopWords.name), turned on by \(deviceName(id: id)).")
            Task { @MainActor in await self.handlePick(.desktop, why: .picked(device: self.deviceName(id: id), fromNothing: false)) }
            return
        }
        Task { @MainActor in self.lookAtVirtualDesktop() }
    }

    /// A viewport from a device (`before`: its last one, nil for its first): the Virtual Desktop follows the space of the
    /// device it is for while it shows (rule A): the size the space asks for now (VirtualDesktopSize.device), taken at once
    /// for a tap on its controls and after 1 s steady for a turn of the hand (`Follow`, `VirtualDesktopSize.cause`). Never
    /// while it does not show: the phone's arrangement and the Duo's pane follow a window's shape then. And while its switch
    /// is on, each device's own state says the size the Virtual Desktop would have for it (kind 16).
    private func virtualDesktopViewport(_ v: Viewport, before: Viewport?, from id: ObjectIdentifier) {
        if target.virtualDesktop { publishSettings() }
        if before?.screen != v.screen || before?.fps != v.fps { lookAtVirtualDesktopBudget() }   // a chosen size: each device's budget
        // A device come, or one whose screen is another now, may change the display's rate (VirtualDesktopSize.rate: the fastest
        // screen connected), whichever it is for: after the size's follow below.
        defer { if before == nil || before?.fps != v.fps || before?.screen?.hz != v.screen?.hz { followVirtualDesktopRate() } }
        adoptVirtualDesktopDevice()                     // the one it was for left: this device's space may be the one now
        // Only This device follows a device (a size the person chose, or the main display's, stays as chosen).
        guard VirtualDesktopSize.choice(config.virtualDesktopSize) == .device, virtualDesktopShown,
              var follow = desktopFollow, virtualDesktopNow?.device == id, desktopLife.role == .virtualDesktop,
              let size = deviceSize(v) else { return }
        let cause = VirtualDesktopSize.cause(roomBefore: before?.room.map { CGSize(width: $0.width, height: $0.height) },
                                             room: v.room.map { CGSize(width: $0.width, height: $0.height) },
                                             panelBefore: before.map(Self.space), panel: Self.space(v))
        follow.saw(size, cause: cause, at: CFAbsoluteTimeGetCurrent())
        desktopFollow = follow
        followVirtualDesktop()
        if let due = followDue(now: CFAbsoluteTimeGetCurrent()) { scheduleVirtualDesktopCheck(at: due) }
    }

    /// Plan §5's matched device, kept as devices come and go: a device that steps onto the Virtual Desktop's stop
    /// (`stepper`, kind 47) is the one it is for; once the one it was for left, the device the make's own rule names now
    /// (VirtualDesktopSize.matched: the one that asked for the Desktop last, as each device does as it connects, else the
    /// one whose viewport came last), while a device shows it. Its space then feeds the follow (`Follow.saw`, `.device`),
    /// taken in place at once when it fits the backing; the caller's look schedules it. And the one it is for showing it
    /// again (back from a window or another stop): the space it has now (`.shown`), which may have changed meanwhile, taken
    /// after 1 s steady (what streams may still change its arrangement). Only This device follows a device.
    private func adoptVirtualDesktopDevice(stepper: ObjectIdentifier? = nil) {
        guard var vd = virtualDesktopNow, var follow = desktopFollow, desktopLife.role == .virtualDesktop,
              VirtualDesktopSize.choice(config.virtualDesktopSize) == .device else { return }
        let shown = virtualDesktopShown
        let wasShown = vd.shown
        vd.shown = shown
        virtualDesktopNow = vd
        // Whose space it follows now: a device that stepped onto it; else, once the one it was for left, the make's rule's.
        var id = stepper
        if id == nil, vd.device == nil, shown {
            id = VirtualDesktopSize.matched(asker: desktopAsker, newest: newestViewport, sent: Set(viewports.keys))
        }
        if let id, id != vd.device, let v = viewports[id], let size = deviceSize(v) {
            vd.device = id
            vd.deviceName = deviceName(id: id)
            virtualDesktopNow = vd
            follow.saw(size, cause: .device, at: CFAbsoluteTimeGetCurrent())
            desktopFollow = follow
            return
        }
        // The one it is for shows it again: the space it has now.
        guard shown, !wasShown, let mine = vd.device, let v = viewports[mine],
              let size = deviceSize(v) else { return }
        follow.saw(size, cause: .shown, at: CFAbsoluteTimeGetCurrent())
        desktopFollow = follow
    }

    /// When the follow is next due, if one waits (now, if it is due already).
    private func followDue(now: Double) -> Double? {
        switch desktopFollow?.due(now: now) {
        case .wait(let until)?: return until
        case .follow?: return now
        default: return nil
        }
    }

    /// A follow due now (`Follow.due`), the way Noah's probes of 2026-11-23 allow (`VirtualDesktopSize.followStep`): in place
    /// on the live display, inside its backing (`followVirtualDesktopInPlace`, which restarts the Desktop once, at the size
    /// it ends at); else at its next make, with one line (a size beyond the backing). Nothing while the Mac is locked (asked
    /// again at the unlock's look), while it does not show (asked again when it shows), nor while a make, a removal or
    /// another follow is under way (each looks again at its end).
    private func followVirtualDesktop() {
        guard !virtualDesktopChanging, !shuttingDown, var follow = desktopFollow, let vd = virtualDesktopNow,
              desktopLife.role == .virtualDesktop, virtualDesktopShown,
              case .follow(let size, let why) = follow.due(now: CFAbsoluteTimeGetCurrent()) else { return }
        let from = vd.size
        let step = VirtualDesktopSize.followStep(to: size, display: from, backing: vd.backing, way: VirtualDesktopSize.followWay,
                                                 headless: false, locked: lockReading.locked)
        let name = vd.deviceName ?? "its device"
        switch step {
        case .later:
            return
        case .inPlace:
            // The rate it was last asked for, or a lower one it should have now, taken with the size; any other by itself
            // (VirtualDesktopSize.rateWithSize): the look at this follow's end takes it.
            let hz = VirtualDesktopSize.rateWithSize(wanted: virtualDesktopRateWanted, asked: vd.askedHz)
            virtualDesktopChanging = true               // a look meanwhile is left to its end, which looks again
            virtualDesktopResizing = true               // and the Desktop's display follower too
            follow.started(size)                        // a space back at the size it has meanwhile is followed after it
            desktopFollow = follow
            Task { @MainActor in
                await self.followVirtualDesktopInPlace(to: size, from: from, why: why, hz: (to: hz, from: vd.hz), name: name)
            }
        case .nothing, .nextMake, .beyondBacking, .remake:
            // Phase 3's way (removed and made again, its windows kept) is not in 2b: the next make takes the size.
            let done: VirtualDesktopSize.FollowStep = step == .remake ? .nextMake : step
            if let line = VirtualDesktopSize.followLine(device: name, why: why, from: from, to: size, step: done, backing: vd.backing) {
                print(line)
            }
            follow.took(size, at: CFAbsoluteTimeGetCurrent())
            desktopFollow = follow
            // The size it has wanted again: nothing missed; one it could not take, for as long as it stays: `virtualDesktopRefits`.
            virtualDesktopNow?.missed = desktopLife.stays && step != .nothing
        }
    }

    /// It should have another size than it was made for: the person chose another since, or its device's space is one it could
    /// not take in place. The next make takes it, which a display that stays for a whole connection never comes to by itself:
    /// VirtualDesktopLife.Refit, once a device shows it anew.
    private var virtualDesktopRefits: Bool {
        guard let vd = virtualDesktopNow, let choice = vd.choice else { return virtualDesktopNow?.missed ?? false }
        return choice != config.virtualDesktopSize || vd.missed
    }

    /// The follow in place (VirtualDesktopSize.InPlace, P2b's and P2c's way): applySettings: with the size alone, and a
    /// CoreGraphics switch when it lands at 1x, each step read back with a bounded wait; a step refused or late, back to
    /// the size it had, at 2x (the next make takes the new one, as before); and when even that does not land, the display
    /// goes, its windows first to the main display, and the Desktop that still shows its stop makes it again at the new
    /// size. The Desktop's capture restarts once, at the size it ends at (`virtualDesktopResizing` held the display's
    /// follower meanwhile). A test host drives its said display, as the probes measured one (`testVirtualDisplay`).
    /// Threading: the main actor, as every display's make, wait and removal: applySettings: holds it about 0.3 s and the
    /// switch's CGCompleteDisplayConfiguration about 0.33 s (P2b, P2c), twice 0.3 s for a turn, as a make's own calls do.
    /// The private object has only ever been called on the main thread (the probes too), so it stays there.
    private func followVirtualDesktopInPlace(to size: VirtualDesktopSize.Size, from: VirtualDesktopSize.Size, why: VirtualDesktopSize.Cause,
                                             hz: (to: Int, from: Int), name: String) async {
        let display = headlessDisplay
        var machine = VirtualDesktopSize.InPlace(from: from, to: size, at: CFAbsoluteTimeGetCurrent())
        let outcome = await driveInPlace(&machine, display: display, hz: hz)
        virtualDesktopResizing = false
        defer {
            virtualDesktopChanging = false
            Task { @MainActor in self.lookAtVirtualDesktop() }
        }
        // Gone meanwhile (macOS removed it, switched off, Quit): its own line said so.
        guard let outcome, !shuttingDown, displays.exists(.desktop), desktopLife.role == .virtualDesktop, headlessDisplay === display else { return }
        print(machine.traceLine(said: display == nil))
        let now = CFAbsoluteTimeGetCurrent()
        let backing = virtualDesktopNow?.backing
        switch outcome {
        case .done:
            let cameHz = display?.reading?.hz ?? hz.to
            virtualDesktopNow?.size = size
            virtualDesktopHad.insert(VirtualDesktopSize.id(size))
            virtualDesktopNow?.missed = false
            virtualDesktopNow?.hz = cameHz
            virtualDesktopNow?.askedHz = hz.to
            headlessHz = Double(cameHz)
            status.update {
                $0.sillDisplay?.widthPt = size.widthPt
                $0.sillDisplay?.heightPt = size.heightPt
                $0.sillDisplay?.hz = cameHz
                $0.sillDisplay?.device = name
            }
            if testVirtualDesktop { addTestVirtualStop(size, hz: cameHz); testMainDisplay?.followed() }
            if let line = VirtualDesktopSize.followLine(device: name, why: why, from: from, to: size, step: .inPlace, outcome: outcome,
                                                        hz: cameHz, backing: backing, pixelForPixel: pixelForPixel(size)) { print(line) }
            desktopFollow?.took(size, at: now)
            if target.virtualDesktop { publishSettings() }
            await restartDesktopOnVirtualDesktop(size)
        case .fellBack(let failure, _):
            if let line = VirtualDesktopSize.followLine(device: name, why: why, from: from, to: size, step: .inPlace, outcome: outcome,
                                                        backing: backing) { print(line) }
            desktopFollow?.took(size, at: now)
            if desktopLife.stays { virtualDesktopNow?.missed = true }
            phoneSizeNotKept(size, failure: failure, learns: VirtualDesktopSize.saysNotKept(size, outcome: outcome, had: virtualDesktopHad), why: why, at: now)
            // A Mac's display went through other sizes on the way: compared, and restarted only if its size is not the
            // capture's. A test host's said display never changed size.
            if !testVirtualDesktop { await restartDesktopOnVirtualDesktop(from) }
        case .remove:
            // The display's own fault, never the size's (`saysNotKept`): the next one is made at it.
            let line = VirtualDesktopSize.followLine(device: name, why: why, from: from, to: size, step: .inPlace, outcome: outcome,
                                                     backing: backing) ?? ""
            _ = await takeVirtualDesktopAway(movesWindows: true) { moved, said in
                line + (moved.moved > 0 ? " Moved \(moved.moved) of \(moved.of) windows to \(moved.to) first." : "")
                    + (said ? " (TEST ONLY: none was made.)" : "")
            }
        case .apply, .switchTo, .wait:
            break
        }
    }

    /// The rate the Virtual Desktop should have now: the person's chosen rate, else the highest any connected device asks for
    /// (VirtualDesktopSize.rate), one that just left counting against a lower one
    /// (VirtualDesktopSize.rateWanted, ScreensLeft). Nil with no Virtual Desktop, or no device connected and no rate chosen
    /// (it keeps the rate it has).
    private var virtualDesktopRateWanted: Int? {
        guard let vd = virtualDesktopNow else { return nil }
        let left = screensLeft.counting(at: CFAbsoluteTimeGetCurrent(), hold: desktopLife.graceSeconds)
        return VirtualDesktopSize.rateWanted(choice: config.virtualDesktopHz, screens: deviceScreens, left: left, asked: devicesAsk,
                                             limit: config.maxFPS, has: vd.askedHz)
    }

    /// The rate the next one is made at (`virtualDesktopWanted`), for the line of one that goes for its rate.
    private var virtualDesktopNextHz: Int { virtualDesktopWanted(target: config, viewport: virtualDesktopNow?.device.flatMap { viewports[$0] }).hz }

    /// Each connected device's screen's own fastest rate (`screenHz`), as its last viewport says it: what the Virtual Desktop and
    /// a screenless Mac's display are made at (VirtualDesktopSize.fastest).
    private var deviceScreens: [Int?] { viewports.filter { asks($0.key) }.values.map(Self.screenHz) }
    /// The fastest rate those viewports ask, 60 for one that does not say; nil with none.
    private var devicesAsk: Int? { viewports.filter { asks($0.key) }.values.map { $0.fps ?? 60 }.max() }
    /// A device's screen's own fastest rate (ViewportScreen.hz within its bounds); nil from every device before 2026-12-23.
    private static func screenHz(_ v: Viewport) -> Int? { v.screen.flatMap { ViewportBounds.screen($0) }?.hz }

    /// Noah, 2026-12-20: a change of the rate the Virtual Desktop should have reaches the display that exists, shown or not
    /// (VirtualDesktopSize.rateStep). Since 2026-12-23 a limit or a rate a device asks changes it only where it does not
    /// divide the screen's (a limit of 80 on 120 Hz, and back); any other holds the stream alone (EvenCap), so this is mostly a device with a faster screen that comes, that one gone for its wait (ScreensLeft), or the person's
    /// choice of a Refresh Rate; and with a limit of 80 the stream's own rate, 60 in Low Power Mode and away from home. A rate up to the one it was made at
    /// in place (RateInPlace): the same display, its windows where they are, the Desktop's capture restarted only if its rate changes with it or it was
    /// uneven before. A higher one by making it again (`remakeVirtualDesktop`): apps on it would go on drawing at the old rate; and so one that apps
    /// were seen not to follow (`ratesStay`). Nothing while locked, nor while a make, a removal,
    /// a follow or a switch is under way: each end looks again (`lookAtVirtualDesktop`, whose keep calls this).
    private func followVirtualDesktopRate() {
        guard !shuttingDown, let vd = virtualDesktopNow, desktopLife.role == .virtualDesktop, displays.exists(.desktop),
              let wanted = virtualDesktopRateWanted else { return }
        // A size follow due while it shows goes first (`followVirtualDesktop`, a lower rate with it: one change of the
        // display, one restart); its end looks again.
        let sizeDue = virtualDesktopShown && followDue(now: CFAbsoluteTimeGetCurrent()) != nil
        let busy = virtualDesktopChanging || switching || releasingHeadless || sizeDue
        // One that stays though no device shows it waits, with a rate it might have to be made again for, until one does: nothing
        // would make it again.
        switch VirtualDesktopSize.rateStep(wanted: wanted, asked: vd.askedHz, made: vd.madeHz, keeps: ratesStay, locked: lockReading.locked, busy: busy,
                                           waits: desktopLife.stays && !virtualDesktopShown) {
        case .nothing, .later:
            return
        case .inPlace:
            virtualDesktopChanging = true               // a look meanwhile is left to its end, which looks again
            virtualDesktopResizing = true               // and the Desktop's display follower too
            Task { @MainActor in await self.followVirtualDesktopRateInPlace(size: vd.size, hz: (to: wanted, from: vd.askedHz)) }
        case .remake:
            virtualDesktopChanging = true
            virtualDesktopNow?.askedHz = wanted
            Task { @MainActor in
                await self.remakeVirtualDesktop(line: VirtualDesktopSize.remadeRateLine(made: vd.madeHz, to: wanted, next: self.virtualDesktopNextHz))
            }
        }
    }

    /// A rate over the one it was made at, one its apps would not follow, or another size as a device shows it anew (`line` says
    /// which): the display goes, its windows first to the main display, and the Desktop that still shows its stop makes it again at
    /// the rate and size it should have, its windows back in their places (or the next make does), as after a rate it refused.
    private func remakeVirtualDesktop(line: String) async {
        defer {
            virtualDesktopChanging = false
            Task { @MainActor in self.lookAtVirtualDesktop() }
        }
        guard !shuttingDown, displays.exists(.desktop), desktopLife.role == .virtualDesktop else { return }
        _ = await takeVirtualDesktopAway(movesWindows: true) { moved, said in
            line + (moved.moved > 0 ? " Moved \(moved.moved) of \(moved.of) windows to \(moved.to) first." : "")
                + (said ? " (TEST ONLY: none was made.)" : "")
        }
    }

    /// The rate in place (VirtualDesktopSize.RateInPlace): applySettings: with the size it has alone at `hz.to`, read back
    /// every 20 ms, and what an app open on it is told asked of a display link of Sill's own there (`AppsRateListener`, running since before the
    /// change); done, the Desktop restarted at the new rate if it streams it and its rate changes; refused, late,
    /// elsewhere or its apps not told, the display goes, its windows first to the main display, and the Desktop that still shows its stop makes
    /// it again at the rate (or the next make does). A test host drives its said display (`testVirtualDisplay`). The main
    /// actor, as every call to the private object (`followVirtualDesktopInPlace`).
    private func followVirtualDesktopRateInPlace(size: VirtualDesktopSize.Size, hz: (to: Int, from: Int)) async {
        let display = headlessDisplay
        let apps = display.flatMap { AppsRateListener(display: $0.displayID) }
        defer { apps?.end() }
        // It ticks at the old rate first, as an open app's does (0.1 s; the picture goes on meanwhile).
        if let apps { for _ in 0..<15 where apps.hz == nil { try? await Task.sleep(for: .milliseconds(20)) } }
        var machine = VirtualDesktopSize.RateInPlace(size: size, from: hz.from, to: hz.to, asksApps: true, at: CFAbsoluteTimeGetCurrent())
        let outcome = await driveRate(&machine, on: display, selects: false, apps: apps)
        virtualDesktopResizing = false
        defer {
            virtualDesktopChanging = false
            Task { @MainActor in self.lookAtVirtualDesktop() }
        }
        // Gone meanwhile (macOS removed it, switched off, Quit): its own line said so.
        guard let outcome, !shuttingDown, displays.exists(.desktop), desktopLife.role == .virtualDesktop, headlessDisplay === display else { return }
        if case .remake = outcome { ratesStay = true }
        guard let line = VirtualDesktopSize.rateLine(machine, outcome: outcome, next: virtualDesktopNextHz) else { return }
        switch outcome {
        case .done:
            virtualDesktopNow?.hz = hz.to
            virtualDesktopNow?.askedHz = hz.to
            headlessHz = Double(hz.to)
            status.update { $0.sillDisplay?.hz = hz.to }
            if testVirtualDesktop { addTestVirtualStop(size, hz: hz.to) }
            print(line)
            if target.virtualDesktop { publishSettings() }
            await restartDesktopAtVirtualDesktopRate(hz.to)
        case .remake:
            virtualDesktopNow?.askedHz = hz.to
            _ = await takeVirtualDesktopAway(movesWindows: true) { moved, said in
                line + (moved.moved > 0 ? " Moved \(moved.moved) of \(moved.of) windows to \(moved.to) first." : "")
                    + (said ? " (TEST ONLY: none was made.)" : "")
            }
        case .apply, .wait:
            break
        }
    }

    /// After the rate in place: the Desktop's capture once more if it streams the Virtual Desktop and the rate it is held to
    /// changed with the display's (`streamRate`: a 30 Hz display's Desktop streamed at 30 now runs at the devices' rate,
    /// up to `hz`); else it runs on as it is, its size the same. A Mac's catalog is looked at first, for the stop's new rate.
    ///
    /// And once more where the stream's rate is the same but its capture, started while the display was on its way, cannot take the new one's refreshes
    /// evenly (`StreamRate.startsAgain`: the limit from 80 to 60 on a display made at 120). A switch under way is waited for.
    private func restartDesktopAtVirtualDesktopRate(_ hz: Int) async {
        for _ in 0..<100 where switching { try? await Task.sleep(for: .milliseconds(50)) }
        guard active == .desktop, !placeholderStreams, !shuttingDown, !switching else { return }
        if !testVirtualDesktop { await catalog.refreshWindows() }
        guard active == .desktop, !placeholderStreams, !shuttingDown, !switching, desktopOnSills(desktopStreamDisplay) else { return }
        let rate = streamRate(for: .desktop)
        let uneven = StreamRate.startsAgain(rate: rate, from: streamDisplayHz, to: desktopHz(onDisplay: desktopStreamDisplay))
        guard rate != fps || uneven else {
            // A stream that went down first (the Frame Rate limit) read the display at its old rate as it started: its capture's line said that one.
            let now = desktopHz(onDisplay: desktopStreamDisplay)
            if let line = StreamRate.runsOnLine(rate: rate, from: streamDisplayHz, to: now) { print(line) }
            streamDisplayHz = now
            return
        }
        print("Desktop: the Virtual Desktop is at \(hz) Hz now; restarting at \(rate) fps (was \(fps)" + (rate == fps ? ", unevenly" : "") + ").")
        await select(.desktop)
    }

    /// Whether `size` is the device it is for's own pixels (an iPhone's, VirtualDesktopSize.pixelForPixel), for the follow's line.
    private func pixelForPixel(_ size: VirtualDesktopSize.Size) -> Bool {
        guard let id = virtualDesktopNow?.device, let v = viewports[id], let screen = Self.screen(v), screen.phone else { return false }
        return VirtualDesktopSize.pixelForPixel(size, space: Self.space(v), scale: screen.scale)
    }

    /// A follow in place to an iPhone's size `size` that did not land, the display back at the size it had (`failure`; macOS
    /// drawing its line elsewhere than Noah's probes P3 and P4 found it, VirtualDesktopSize.phoneShort): one line, and the size
    /// that works for the device's space now (the 800-point floor) is its next follow, in place, after the spacing. `learns`
    /// (VirtualDesktopSize.saysNotKept): that size is never asked again this run, too. Nothing for an iPad's, an older device's or
    /// a chosen size (the next make takes the new size, as before).
    private func phoneSizeNotKept(_ size: VirtualDesktopSize.Size, failure: VirtualDesktopSize.InPlace.Failure, learns: Bool,
                                  why: VirtualDesktopSize.Cause, at now: Double) {
        guard let id = virtualDesktopNow?.device, let v = viewports[id], Self.screen(v)?.phone == true, let works = worksSize(v),
              works != size, !phoneRefused.contains(VirtualDesktopSize.id(size)) else { return }
        if learns { phoneRefused.insert(VirtualDesktopSize.id(size)) }
        virtualDesktopHad.remove(VirtualDesktopSize.id(size))           // asked once more: not landing again teaches it
        var came: VirtualDesktopSize.Size?
        if case .elsewhere(let s) = failure { came = s }
        print(VirtualDesktopSize.refusedLine(asked: size, came: came, works: works, inPlace: true))
        desktopFollow?.saw(works, cause: why, at: now)
    }

    /// Drives `machine` against the Desktop's display: a Mac's (`display`: VirtualDisplay's applyModes, reading,
    /// listsUsable and switchToListed, `hz.to` asked with the new size and `hz.from` with the way back) or a test host's
    /// said one (`testVirtualDisplay`). Looks every 20 ms. Nil when the display went meanwhile (macOS removed it, switched
    /// off, Quit), whose own line says so.
    private func driveInPlace(_ machine: inout VirtualDesktopSize.InPlace, display: VirtualDisplay?,
                              hz: (to: Int, from: Int)) async -> VirtualDesktopSize.InPlace.Action? {
        func mode(_ s: VirtualDesktopSize.Size) -> VirtualDisplay.ModeSize { VirtualDisplay.ModeSize(width: s.widthPt, height: s.heightPt) }
        func read() -> VirtualDesktopSize.Size? {
            if let d = display {
                return d.reading.map { VirtualDesktopSize.Size(widthPt: $0.widthPt, heightPt: $0.heightPt, scale: $0.scale) }
            }
            return testVirtualDisplay?.read(at: CFAbsoluteTimeGetCurrent())
        }
        var action = machine.first
        while true {
            guard !shuttingDown, displays.exists(.desktop), headlessDisplay === display else { return nil }
            switch action {
            case .apply(let s):
                let rate = s == machine.to ? hz.to : hz.from
                let answered: Bool
                if let d = display {
                    answered = (try? d.applyModes([mode(s)], refreshHz: Double(rate))) ?? false
                } else {
                    answered = testVirtualDisplay?.apply(s, hz: rate, at: CFAbsoluteTimeGetCurrent()) ?? false
                }
                action = machine.applied(answered, reading: read(), at: CFAbsoluteTimeGetCurrent())
            case .switchTo(let s):
                let code = display.map { $0.switchToListed(mode(s)) } ?? testVirtualDisplay?.switchTo(s, at: CFAbsoluteTimeGetCurrent())
                action = machine.switched(code, reading: read(), at: CFAbsoluteTimeGetCurrent())
            case .wait:
                try? await Task.sleep(for: .milliseconds(20))
                let now = read()
                let goal = machine.goal
                let listed = now == machine.goalAtOneX
                    && (display.map { $0.listsUsable(mode(goal)) } ?? testVirtualDisplay?.lists(goal, at: CFAbsoluteTimeGetCurrent()) ?? false)
                action = machine.saw(now, listed: listed, at: CFAbsoluteTimeGetCurrent())
            case .done, .fellBack, .remove:
                return action
            }
        }
    }

    /// After a follow in place: the Desktop's capture once, at the size the display has now (`size`), if the Desktop
    /// streams it. A Mac's display: once ScreenCaptureKit lists it at that size (a moment after CoreGraphics, at most 1.5
    /// s), the display follower compares and restarts it ("Desktop: the display is … now; restarting at its size."). A
    /// test host's said display: its test stop has the new size, and the Desktop on it starts again.
    private func restartDesktopOnVirtualDesktop(_ size: VirtualDesktopSize.Size) async {
        guard active == .desktop, !placeholderStreams, !shuttingDown else { return }
        if testVirtualDesktop {
            guard catalog.desktopDisplayUUID == DesktopDisplays.virtualDesktopChoice, catalog.virtualDesktopStop, !switching else { return }
            await select(.desktop)
            return
        }
        if let d = headlessDisplay {
            _ = await displays.waitUntilListed(d, as: .desktop, timeout: 1.5, points: (width: size.widthPt, height: size.heightPt))
        }
        await followDesktopDisplay(look: true)
    }

    /// TEST ONLY (SILL_TEST_VIRTUAL_DESKTOP): the said Virtual Desktop as one more of SILL_TEST_DISPLAYS' stops, to the right of
    /// the rightmost, at its size, scale and rate, so the test pattern shows it as a Mac's Desktop would show it.
    private func addTestVirtualStop(_ size: VirtualDesktopSize.Size, hz: Int) {
        guard testVirtualDesktop, var stops = catalog.testDisplays else { return }
        stops.removeAll { $0.id == Self.testVirtualDesktopID }
        let right = stops.map(\.frame.maxX).max() ?? 0
        stops.append(DesktopDisplays.Display(id: Self.testVirtualDesktopID, uuid: "TEST-VIRTUAL-DESKTOP",
                                             frame: CGRect(x: right, y: 0, width: CGFloat(size.widthPt), height: CGFloat(size.heightPt)),
                                             role: .sillDesktop, refreshHz: Double(hz), name: SillDisplayRole.desktop.name))
        testDisplayScales[Self.testVirtualDesktopID] = CGFloat(size.scale)
        catalog.testDisplays = stops
    }

    /// TEST ONLY: the said Virtual Desktop's test stop gone with it.
    private func removeTestVirtualStop() {
        guard testVirtualDesktop, let stops = catalog.testDisplays, stops.contains(where: { $0.id == Self.testVirtualDesktopID }) else { return }
        catalog.testDisplays = stops.filter { $0.id != Self.testVirtualDesktopID }
    }

    /// macOS removed Sill's Desktop display on its own (its termination handler; SillDisplays forgot it), in either role:
    /// one line, counted gone, and a Desktop that showed it starts again on what is left (a Mac with no screen gets its
    /// display again as HeadlessDesktopPolicy.Watch says). Its windows are where macOS put them.
    private func desktopDisplayLost() {
        let wasVirtual = desktopLife.role == .virtualDesktop
        desktopLife.removed(at: CFAbsoluteTimeGetCurrent())
        if wasVirtual { virtualDesktopGone() } else { headlessHz = nil; status.update { $0.sillDisplay = nil } }
        catalog.keepsSills = false
        print(wasVirtual ? "Virtual Desktop: macOS removed it; its windows are where macOS put them."
                         : "Headless display: macOS removed Sill's display; the Desktop starts again on what is left.")
        lookAtDisplays(changed: true)
        refreshVirtualDesktop()
        Task { @MainActor in
            for _ in 0..<100 where self.switching { try? await Task.sleep(for: .milliseconds(50)) }
            guard self.active == .desktop, !self.placeholderStreams, !self.switching, !self.shuttingDown else {
                self.lookAtVirtualDesktop()
                return
            }
            await self.catalog.refreshWindows()
            await self.select(.desktop)
        }
    }

    /// The CLI's default path at a signal (HostShutdown.installKeyRelease), just before it dies of it:
    /// every key and button a device holds down on the Mac goes up, and a window Sill sized for a
    /// device goes back to its own frame (a line each, only when a window was sized); nothing else
    /// happens (no goodbye), as before, but that a lock's wait under way ends with its line (only a
    /// --synthetic host with --lock-after-session has one).
    package func releaseKeysForExit() {
        privacy.quit()       // nothing locks this Mac from here on (a wait under way says so)
        darken.quit()        // and its screen is lit at once
        files.quit()
        pads.quit()
        nativeTouch.quit()
        macKeys.quit()
        injector.releaseAll()
        restoreFits(keeping: nil)
    }

    /// Sill.app's Quit began (applicationShouldTerminate, before an update's install step or a full-screen window
    /// makes it wait): Lock this Mac when the last device leaves locks nothing from here on, as at a signal.
    package func quitBegins() {
        privacy.quit()
        darken.quit()
    }

    /// Settings › Devices opened: Lock this Mac when the last device leaves looks again at whether this Mac has a
    /// display to type its password at (a monitor plugged in or out since), for the warning under its switch.
    package func lookAtDisplaysForLock() {
        privacy.lookAtDisplays()
    }

    // MARK: Bring Windows to the Desktop (kind 54; DesktopBring, StreamProtocol's DesktopPick)
    //
    // Noah, 2026-12-15: with a device's own switch on, a window picked from its thumbnails or an app from its Apps list comes
    // to the Desktop it shows, in front and key, filling the display's usable area with Fill the Desktop; on the Virtual
    // Desktop as #452 did for the Apps list. The rules are DesktopBring's; here, what the Mac (or a test host) says of the
    // windows, the moves through WindowSizer.DesktopWindows, and the waits shared with Open Apps on the Virtual Desktop.

    /// Whether a device asked for Sill for Mac itself (OwnApp), which is refused before anything is opened, moved or waited for:
    /// one line, and the Desktop where the ask would have shown it or the device has no picture.
    private func refusesItself(_ bundleID: String, brings: Bool, asker: ObjectIdentifier) async -> Bool {
        guard OwnApp.refuses(bundleID, own: Bundle.main.bundleIdentifier) else { return false }
        let device = deviceName(id: asker)
        print(OwnApp.refusedLine(device: device))
        guard active != .desktop, OwnApp.showsDesktop(brings: brings, streaming: active != .none) else { return true }
        desktopAsker = asker
        await handlePick(.desktop, why: .picked(device: device, fromNothing: active == .none))
        return true
    }

    /// A launch as it always was (kind 7): Launch Services' copy of the app, else the one the Apps list found, such as an app
    /// on another disk Launch Services never registered (#370); its first window then picked for the device.
    private func launchAsBefore(_ bundleID: String) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
                ?? catalog.installedAppURL(for: bundleID) else { return }
        gestureChords.forget()              // the app comes forward, which closes a view a gesture opened
        pendingLaunch = bundleID
        let config = NSWorkspace.OpenConfiguration()
        // The launch itself takes no focus on the Mac. Its first window is then picked for the
        // device (`windowsChanged`), which in regular mode brings it forward like any pick.
        config.activates = false
        NSWorkspace.shared.openApplication(at: url, configuration: config) { _, error in
            if let error { print("Launch failed: \(error.localizedDescription)") }
        }
    }

    /// Kind 54 from a device: the Desktop shown first (the stop it last stepped to; made, for the Virtual Desktop), then the
    /// window brought there (`bringNow`; a hidden app's before it shows); an app with no window on screen opened, asked for
    /// one if it runs, or its window brought back from the Dock, and its first window waited for (`desktopLaunches`, 30 s).
    /// Picked again meanwhile, nothing is opened, shown or asked for twice (DesktopBring.underWay). Without Accessibility, or
    /// with no Desktop to bring it to, the window streams by itself as a pick would, one line.
    private func bringToDesktop(_ req: BringToDesktop, asker: ObjectIdentifier) async {
        let device = deviceName(id: asker), fill = req.fill ?? false
        gestureChords.forget()              // a window comes forward, which closes a view a gesture opened
        guard testApps != nil || AXIsProcessTrusted() else {
            print(DesktopBring.byItselfLine(app: bringName(window: req.window, app: req.app), why: .noAccessibility, device: device))
            await bringAsBefore(req, device: device)
            return
        }
        desktopAsker = asker
        // In the Mac's full screen, its Space shown or not: never moved, so it streams by itself at once, as it is
        // (FullScreenPick), and one on Sill's own display goes on there, still in full screen (issue #456).
        let listed = reach(window: req.window, app: req.app)
        if let id = listed, catalog.fullScreen[id] != nil {
            print(DesktopBring.byItselfLine(app: bringName(window: id, app: req.app), why: .fullScreen, device: device))
            if let bundleID = req.app { pendingLaunch = nil; desktopLaunches.took(bundleID); bringFills[bundleID] = nil }
            await handlePick(.window(id), why: .picked(device: device, fromNothing: active == .none))
            return
        }
        if active != .desktop { await handlePick(.desktop, why: .picked(device: device, fromNothing: active == .none)) }
        // On the desktop an app in full screen covers: that desktop first, for Accessibility moves nothing on it till then.
        if let id = listed, isAway(id), let w = catalog.window(id: id), await bringSpaceForward(w) { await catalog.refreshWindows() }
        // A thumbnail's window in the Dock: out of it, then brought as any.
        if let id = req.window, inDock(id), !(await bringOutOfDock(id)) { return }
        if let bundleID = req.app {
            pendingLaunch = nil             // nothing is picked, an earlier launch's window neither
            // Asked again: waited for afresh below if it still has no window, unless its opening is under way.
            if opening(bundleID) {
                bringFills[bundleID] = fill
            } else {
                desktopLaunches.took(bundleID)
                bringFills[bundleID] = nil
            }
        }
        if await bringNow(window: req.window, app: req.app, fill: fill, device: device) { return }
        guard let bundleID = req.app else {
            print(DesktopBring.goneLine(window: req.window ?? 0, device: device))
            return
        }
        // No standard window on screen: one minimized comes back from the Dock, a running app is asked for one as a click in
        // the Dock asks, else the app is opened, hidden. Its first window then comes (`desktopLaunchesLooked`).
        let target = await desktopTarget()?.name ?? "the Desktop"
        if opening(bundleID) {
            print(DesktopBring.underWayLine(app: appName(bundleID), to: target, device: device)
                  + (testApps != nil ? " (TEST ONLY: said; nothing opened.)" : ""))
            return
        }
        if let t = testApps {
            // TEST ONLY: nothing opened; its first window said to appear after its seconds, as the catalog would list it.
            guard let a = t.app(bundleID) else { return }
            print((a.bare ? DesktopBring.askedLine(app: a.name, to: target, device: device)
                          : DesktopBring.openingLine(app: a.name, to: target, device: device)) + " (TEST ONLY: said; nothing opened.)")
            if a.frame != nil {
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(a.after))
                    guard self.testApps?.appear(bundleID) == true else { return }
                    _ = await self.desktopLaunchesLooked([bundleID])
                }
            }
        } else if let running = WindowCatalog.running(bundleID) {
            if await comesBack(running, bundleID) {
                print(DesktopBring.unminimizedLine(app: appName(bundleID), device: device))
            } else {
                askForWindow(running, bundleID)
                print(DesktopBring.askedLine(app: appName(bundleID), to: target, device: device))
            }
        } else {
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) ?? catalog.installedAppURL(for: bundleID)
            else { return }
            let config = NSWorkspace.OpenConfiguration()
            config.activates = false
            // Opened hidden, and shown once its first window is on the Desktop (DesktopBring.Hidden).
            config.hides = true
            openedHidden[bundleID] = DesktopBring.Hidden(opened: CFAbsoluteTimeGetCurrent())
            NSWorkspace.shared.openApplication(at: url, configuration: config) { _, error in
                if let error { print("Launch failed: \(error.localizedDescription)") }
            }
            print(DesktopBring.openingLine(app: appName(bundleID), to: target, device: device))
        }
        desktopLaunches.ask(bundleID, at: CFAbsoluteTimeGetCurrent(), by: device)
        bringFills[bundleID] = fill
        let wait = testApps?.wait ?? VirtualDesktopApps.Waits.seconds
        if testApps == nil { lookForBrought(bundleID, wait: wait) }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(wait + 0.05))
            for b in self.desktopLaunches.expire(at: CFAbsoluteTimeGetCurrent(), seconds: wait) {
                print(self.bringFills.removeValue(forKey: b) != nil ? DesktopBring.expiredLine(app: self.appName(b), seconds: wait)
                                                                    : VirtualDesktopApps.expiredLine(app: self.appName(b), seconds: wait))
            }
        }
    }

    /// The window a device's pick reaches, by a thumbnail or by its app in the Apps list, when a screen shows none of that
    /// app's: the desktop's that an app in full screen covers, else the one in full screen itself. A thumbnail's is its own.
    private func reach(window: CGWindowID?, app bundleID: String?) -> CGWindowID? {
        guard let bundleID else { return window }
        let its = catalog.infos.filter { $0.bundleID == bundleID }.map(\.id)
        guard its.allSatisfy({ catalog.away.contains($0) || catalog.fullScreen[$0] != nil }) else { return nil }
        return its.first { catalog.fullScreen[$0] == nil } ?? its.first
    }

    /// An app opened or brought back for a device is looked at every DesktopBring.lookEvery seconds (Accessibility's windows,
    /// not the catalog's 2 s poll) until its first window is brought. The looks are taken off this thread (AppReach), where
    /// every device's input runs: an app still launching may not answer for seconds. One opened hidden does not stay so past
    /// the wait, whatever ended it.
    private func lookForBrought(_ bundleID: String, wait: Double) {
        let start = CFAbsoluteTimeGetCurrent(), asked = desktopLaunches.asked[bundleID]?.at
        Task { @MainActor in
            // Asked for afresh meanwhile: that ask has its own looks.
            @MainActor func ours() -> Bool { self.desktopLaunches.asked[bundleID].map { $0.at == asked } ?? true }
            while !self.shuttingDown, ours(),
                  DesktopBring.looksAgain(fill: self.bringFills[bundleID], waited: self.desktopLaunches.asked[bundleID] != nil,
                                          elapsed: CFAbsoluteTimeGetCurrent() - start, wait: wait) {
                try? await Task.sleep(for: .seconds(DesktopBring.lookEvery))
                guard !self.switching, WindowCatalog.running(bundleID) != nil else { continue }
                _ = await self.desktopLaunchesLooked([bundleID])
            }
            if ours(), self.openedHidden[bundleID] != nil { self.showOpened(bundleID) }
        }
    }

    /// Whether the app a device picks is being opened already, or was asked for a window a moment ago (DesktopBring.underWay).
    private func opening(_ bundleID: String) -> Bool {
        guard bringFills[bundleID] != nil, let ask = desktopLaunches.asked[bundleID] else { return false }
        let said = testApps?.app(bundleID)
        return DesktopBring.underWay(asked: CFAbsoluteTimeGetCurrent() - ask.at,
                                     hidden: said.map { !$0.bare } ?? (openedHidden[bundleID] != nil),
                                     running: said != nil || !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty)
    }

    /// A running app asked for a window as a click on its Dock icon asks: opened again, and to the front.
    /// By the copy macOS opens (ShownApp.opens): Steam runs from a directory macOS refuses to.
    private func askForWindow(_ running: NSRunningApplication, _ bundleID: String) {
        let known = [NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID), catalog.installedAppURL(for: bundleID)].map { $0?.path }
        guard let path = ShownApp.opens(running: running.bundleURL?.path, known: known) else { return }
        let url = URL(fileURLWithPath: path)
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: config) { _, error in
            if let error { print("Launch failed: \(error.localizedDescription)") }
        }
    }

    /// A running app with no window to bring for a device that picked it: shown again if hidden (`bringNow` found none to
    /// place first), and a minimized window of its, or of a helper that draws them (ShownApp), brought back from the Dock.
    /// False when it has none there.
    private func comesBack(_ running: NSRunningApplication, _ bundleID: String) async -> Bool {
        if running.isHidden { running.unhide() }
        let pids = catalog.processes(of: bundleID, own: running.processIdentifier)
        return await AppReach.run(on: AppReach.picks) { pids.contains { WindowSizer.unminimize(pid: $0) } }
    }

    /// A look at an app opened hidden that brought nothing (DesktopBring.Hidden).
    private func lookedHidden(_ bundleID: String, _ running: NSRunningApplication, knowsWindow: Bool, onScreen: Bool, device: String) {
        guard var h = openedHidden[bundleID] else { return }
        let step = h.look(at: CFAbsoluteTimeGetCurrent(), hidden: running.isHidden, launched: running.isFinishedLaunching,
                          knowsWindow: knowsWindow, onScreen: onScreen)
        openedHidden[bundleID] = h
        switch step {
        case .wait:
            break
        case .shown:
            openedHidden[bundleID] = nil
        case .show, .showAndAsk:
            showOpened(bundleID)
            print(DesktopBring.shownLine(app: appName(bundleID), device: device))
            if step == .showAndAsk { askForWindow(running, bundleID) }
        }
    }

    /// An app opened hidden shows now, wherever its windows are.
    private func showOpened(_ bundleID: String) {
        openedHidden[bundleID] = nil
        for app in NSRunningApplication.runningApplications(withBundleIdentifier: bundleID) { app.unhide() }
    }

    /// Every app opened hidden shows now (the lock, Quit).
    private func showOpenedHidden() {
        for b in Array(openedHidden.keys) { showOpened(b) }
    }

    /// An app's name for a line: the app's, or the app of a thumbnail's window (a test host's said one), else "An app".
    private func bringName(window: CGWindowID?, app bundleID: String?) -> String {
        if let bundleID { return appName(bundleID) }
        if let window, let a = testApps?.app(window: window) { return a.name }
        let name = window.flatMap { catalog.window(id: $0)?.owningApplication?.applicationName } ?? ""
        return name.isEmpty ? "An app" : SafeText.label(name, limit: 64)
    }

    /// What a kind 54 is without Accessibility or a Desktop: a thumbnail's window picked, an app launched, as before.
    private func bringAsBefore(_ req: BringToDesktop, device: String) async {
        if let id = req.window { await handlePick(.window(id), why: .picked(device: device, fromNothing: active == .none)) }
        else if let b = req.app { launchAsBefore(b) }
    }

    /// The Desktop a window comes to now (DesktopBring.target): the Virtual Desktop's stop by its display once made (waited
    /// for up to 4 s: a step onto it makes it), any other stop by its bounds, else the main display's.
    private func desktopTarget() async -> DesktopBring.Target? {
        let virtual = catalog.desktopDisplayUUID == DesktopDisplays.virtualDesktopChoice
        if virtual {
            for _ in 0..<20 {
                if let t = DesktopBring.target(virtual: true, virtualDesktop: virtualDesktopBounds(), stop: nil, stopName: nil, main: nil) { return t }
                try? await Task.sleep(for: .milliseconds(200))
            }
            return nil
        }
        let stop = catalog.desktopStop
        return DesktopBring.target(virtual: false, virtualDesktop: nil, stop: stop?.frame, stopName: stop?.name,
                                   main: synthetic ? catalog.testDisplays?.first?.frame : CGDisplayBounds(CGMainDisplayID()))
    }

    /// The window (a thumbnail's `window`, or `app`'s own choice) to the Desktop shown now, for `device`: there already,
    /// forward; elsewhere, moved and forward; Fill the Desktop, filling it; in full screen, not one Sill can move, or refused,
    /// it streams by itself (a pick), one line each. False, and nothing done, when there is no such window on screen.
    /// The app is asked, and its window moved and brought forward, off this thread (AppReach.bring): an app that is
    /// launching, or hung, holds up no device's input. `waited`: a look at an app waited for.
    private func bringNow(window: CGWindowID?, app bundleID: String?, fill: Bool, device: String, waited: Bool = false) async -> Bool {
        guard let target = await desktopTarget() else {
            // No Desktop to bring it to (the Virtual Desktop not made within 4 s): as before, by itself.
            print(DesktopBring.byItselfLine(app: bringName(window: window, app: bundleID), why: .noDesktop, device: device))
            if let bundleID { desktopLaunches.took(bundleID); bringFills[bundleID] = nil }
            await bringAsBefore(BringToDesktop(window: window, app: window == nil ? bundleID : nil), device: device)
            return true
        }
        if testApps != nil {   // TEST ONLY: the said windows through the same rules; nothing moved, picked or activated
            guard let said = testApps?.bringToDesktop(window: window, app: bundleID, target: target,
                                                      screens: catalog.testDisplays?.map(\.frame) ?? [], fill: fill,
                                                      device: device, homes: &desktopHomes) else { return false }
            if let b = bundleID ?? window.flatMap({ testApps?.app(window: $0)?.bundleID }) { desktopLaunches.took(b); bringFills[b] = nil }
            print(said.line)
            return true
        }
        let pids: [pid_t]
        var running: NSRunningApplication?
        if let window {
            guard let p = catalog.window(id: window)?.owningApplication?.processID else { return false }
            pids = [p]
        } else if let bundleID, let r = WindowCatalog.running(bundleID) {
            // The app's own process, then a helper of its that draws its windows (ShownApp).
            pids = catalog.processes(of: bundleID, own: r.processIdentifier)
            running = r
        } else {
            return false
        }
        let app = bringName(window: window, app: bundleID)
        let area = WindowSizer.visibleArea(around: target.frame).flatMap { $0.intersects(target.frame) ? $0 : nil } ?? target.frame
        var told = AppReach.Told(choice: .none, brought: nil, knowsWindow: false, onScreen: false)
        var brings = false, byHelper = false, knowsWindow = false, onScreen = false
        for pid in pids where !brings {
            byHelper = running.map { $0.processIdentifier != pid } ?? false
            // Hidden, by Sill as it opened it or by the person: its window is placed first and shown there. A helper is a
            // process of its own, hidden or not by itself.
            let isHidden = (byHelper ? NSRunningApplication(processIdentifier: pid) : running)?.isHidden == true
            let hidden = isHidden || !byHelper && bundleID.map { openedHidden[$0] != nil } ?? false
            let ask = AppReach.Ask(window: window, pid: pid, app: app, openedHidden: hidden, isHidden: isHidden,
                                   target: target.frame, area: area, areas: WindowSizer.visibleAreas(), screens: WindowSizer.displayFrames(), fill: fill)
            told = await AppReach.run(on: waited ? AppReach.waited : AppReach.picks) { AppReach.bring(ask) }
            if waited, let bundleID, desktopLaunches.asked[bundleID] == nil { return true }     // the lock, or another look, meanwhile
            // Nothing to bring yet: no window, or, of an app still hidden or still launching, none that could be moved so far.
            switch told.brought {
            case .moved, .stayed: brings = true
            case .refused: brings = !ask.isHidden
            case .gone: brings = !waited
            case nil: brings = told.choice != .none && !ask.isHidden
            }
            knowsWindow = knowsWindow || told.knowsWindow
            onScreen = onScreen || told.onScreen
        }
        guard brings else {
            if let bundleID, let running { lookedHidden(bundleID, running, knowsWindow: knowsWindow, onScreen: onScreen, device: device) }
            return false
        }
        // A helper's window was brought: the app Sill opened hidden shows too, or it would stay hidden.
        if byHelper, let bundleID, openedHidden[bundleID] != nil { showOpened(bundleID) }
        if let bundleID { desktopLaunches.took(bundleID); bringFills[bundleID] = nil; openedHidden[bundleID] = nil }
        if told.refused { Stats.shared.bump("win.activateRefused") } else if told.brought != nil { Stats.shared.bump("win.activated") }
        if told.timedOut { Stats.shared.bump("win.axTimeout") }
        if told.raised { Stats.shared.bump("win.raised") }
        switch told.choice {
        case .there(let id), .move(let id):
            switch told.brought {
            case .moved(let from, let to):
                // The Virtual Desktop's home, unless it went while the app answered (macOS moved the window then).
                if target.virtual, virtualDesktopBounds() != nil { desktopHomes.brought(id, from: from) }
                print(DesktopBring.movedLine(app: app, to: target.name, from: from, now: to, filled: fill,
                                             ownSize: fill && !DesktopBring.fills(to.size, area),
                                             fitted: VirtualDesktopApps.fitted(from, to: area), device: device))
            case .stayed(let now):
                print(DesktopBring.thereLine(app: app, on: target.name, filled: fill, ownSize: fill && !DesktopBring.fills(now.size, area),
                                             device: device))
            case .refused:
                print(DesktopBring.byItselfLine(app: app, why: .refused, device: device))
                await handlePick(.window(id), why: .picked(device: device, fromNothing: false))
            case .gone, nil:
                break
            }
        case .fullScreen(let id):
            print(DesktopBring.byItselfLine(app: app, why: .fullScreen, device: device))
            await handlePick(.window(id), why: .picked(device: device, fromNothing: false))
        case .cannotMove(let id):
            print(DesktopBring.byItselfLine(app: app, why: .cannotMove, device: device))
            await handlePick(.window(id), why: .picked(device: device, fromNothing: false))
        case .none:
            break
        }
        return true
    }

    // MARK: A window Sill sized goes back (WindowRestore, issue #57)

    /// Puts back every window Sill sized but `keep` (nil: every one) as it stops streaming
    /// (`WindowRestore.Ledger.restore`, which runs `WindowRestore.stop` for each): WindowRestore decides
    /// from its frame now (gone, already home, left as it is because it is full screen or was resized on
    /// the Mac, or restored: its whole original frame, or its own size where it was moved), and it is
    /// moved through the element its first fit matched, as the virtual display's restore moves a window.
    /// A window the virtual display holds goes home with the stage, to the frame `stageHome` gave it:
    /// only when Quit or a signal lands while `select` waits in `prepare`. One line for each window acted
    /// on; none for one gone or already home. Returns whether a window was put back (a restore that
    /// went through), for Aa's Off, after which the stream restarts at the window's own size.
    @discardableResult
    private func restoreFits(keeping keep: CGWindowID?) -> Bool {
        var windows = WindowSizer.AXWindows(sizer: sizer)
        var putBack = false
        for s in fits.restore(keeping: keep, staged: stage.placement?.windowID, on: &windows) {
            if case .restore = s.decision {
                Stats.shared.bump(s.done ? "win.restored" : "win.restoreFailed")
                putBack = putBack || s.done
            }
            if let line = s.line { print(line) }
        }
        return putBack
    }

    /// Where a window Sill sized would go back to now, for the virtual display's stage to keep as its
    /// way home when it takes the window (`VirtualStage.prepare(…, home:)`); nil when it has no
    /// record, or would stay as it is.
    private func stageHome(for id: CGWindowID) -> CGRect? {
        guard let entry = fits.entries[id] else { return nil }
        var windows = WindowSizer.AXWindows(sizer: sizer)
        return WindowRestore.stageHome(entry.handle, entry.record, on: &windows)
    }

    /// An encoder's watchdog fired. A hardware hang is remembered whichever encoder reports it, as
    /// long as that encoder is newer than the last return to the hardware (an older one's report
    /// is stale and must not undo the return), but only the encoder carrying the stream may
    /// restart it: a replaced encoder whose frame is still stuck inside VideoToolbox times out
    /// later, and must not disturb its successor. A hardware hang: switch to the software encoder
    /// and restart the source; the re-check brings it back. If even the software encoder dies
    /// repeatedly, stop streaming rather than loop.
    private func encoderHung(_ enc: HEVCEncoder, attempt: Int = 0) async {
        if !enc.software, !useSoftwareEncoder, enc.serial > returnSerial {
            enterSoftwareFallback(afterHang: true)
        }
        guard enc === encoder, active != .none else { return }
        if switching {
            // Reported in the tail of a switch: `select` would drop it. Try again once it has settled.
            guard attempt < 50 else { print("Encoder hang report could not be applied: a switch never finished."); return }
            try? await Task.sleep(for: .milliseconds(100))
            await encoderHung(enc, attempt: attempt + 1)
            return
        }
        if enc.software {
            let now = CFAbsoluteTimeGetCurrent()
            if now - lastSoftwareHangAt > 60 { softwareRestarts = 0 }   // three hangs within a minute stop the stream
            lastSoftwareHangAt = now
            softwareRestarts += 1
            guard softwareRestarts <= 3 else {
                print("Software encoder hung too; stopping the stream.")
                await select(.none, why: .encoderStopped)
                return
            }
        }
        await select(active)
    }

    // MARK: The software fallback and the way back

    /// From here the software encoder carries every stream, at 1x (its knob is 1 at most: half the
    /// scale each way on a Retina display, the hardware's own on a 1x one) and up to 60 fps: a
    /// hardware session stopped returning frames (`afterHang`), or the launch probe got no
    /// answer. Busy or stuck cannot be told apart yet (a busy engine's frame comes back seconds
    /// later, and the encoder's deinit says so), so both start the re-check. A hang soon after a
    /// return means the busy spell is still on: the next check waits longer.
    private func enterSoftwareFallback(afterHang: Bool) {
        let now = CFAbsoluteTimeGetCurrent()
        if lastReturnAt > 0 {
            let lasted = now - lastReturnAt
            if lasted < Self.returnDidNotLast {
                recheckInterval = min(recheckInterval * 2, Self.recheckMaxInterval)
            } else if lasted >= Self.returnLasted {
                recheckInterval = Self.recheckFirstInterval
            }
        }
        useSoftwareEncoder = true
        status.update { $0.softwareEncoder = true }
        Stats.shared.bump("enc.fallback")
        lastRecheck = now
        recheckDue = now + recheckInterval
        let next = Int(recheckInterval)
        // The scale the software encoder captures at, in the capture line's words ("capturing at 1x"):
        // `captureScale` is its knob from here, held to the stream's display (nothing streams yet at launch).
        let at = CaptureScale.words(knob: captureScale, displayScale: streamDisplayScale)
        if afterHang {
            print("Hardware HEVC encoder is not returning frames (busy or stuck); switching to the software encoder, \(at), until the hardware keeps up again (next check in \(next) s).")
        } else {
            print("The Mac's hardware video encoder is not answering; streaming with the software encoder, \(at), until a check finds it keeping up (every \(next) s while a device is connected).")
        }
        startRecheck()
    }

    /// A device connected (`firstArrived`: the first after none). On the software encoder a check
    /// runs at once if the last one is 30 s old, so a stream that starts now can start on the
    /// hardware, then the re-check goes on while devices stay.
    private func devicesPresent(firstArrived: Bool) {
        guard useSoftwareEncoder else { return }
        if firstArrived {
            recheckDue = min(recheckDue, max(CFAbsoluteTimeGetCurrent(), lastRecheck + Self.recheckFirstInterval))
        }
        startRecheck()
    }

    private func startRecheck() {
        guard useSoftwareEncoder, !softwareOnly, !shuttingDown, recheckTask == nil, catalog.clientCount > 0 else { return }
        recheckToken += 1
        let token = recheckToken
        recheckTask = Task { @MainActor [weak self] in
            await self?.recheckLoop()
            guard let self, self.recheckToken == token else { return }
            self.recheckTask = nil
            // A device that connected while this cancelled loop finished its test or its sleep, a
            // wake (`stalledProbeCameBack`), a fallback that came as it ended; a no-op otherwise.
            self.startRecheck()
        }
    }

    /// The last device left: no hardware session is opened while nobody watches. A test already
    /// running cannot be cut short, so the task stays `recheckTask` until its loop has ended: a
    /// device that connects meanwhile gets no second loop (two tests at once split the engine,
    /// and each backed off for the other), and the ending task's tail starts one for it.
    private func stopRecheck() {
        recheckTask?.cancel()
    }

    /// Main actor. Waits for `recheckDue`, runs a short test of the hardware at the stream's size
    /// off the main actor (`EncoderProbe.throughput`: no line, no counter), and goes back to it when
    /// it keeps up. A check where it does not (no answer, or too slow: busy) prints one line and
    /// doubles the wait. Ends when cancelled (no device), when the hardware is back, or when the
    /// host shuts down. A test running when the loop is cancelled goes on to its end: a return is
    /// still taken, and anything else is dropped without a line when no device is left.
    private func recheckLoop() async {
        while !Task.isCancelled, useSoftwareEncoder, !shuttingDown {
            let wait = recheckDue - CFAbsoluteTimeGetCurrent()
            if wait > 0 {
                try? await Task.sleep(for: .seconds(wait))
                continue      // look again: cancelled, back already, or the due time moved
            }
            let stuck = EncoderProbe.stuckProbes
            if stuck >= Self.maxStuckProbes {
                // Every further probe of a stuck encoder would block one more thread for good. The
                // menu says so: a restart of the Mac, not waiting, fixes this one.
                if !recheckHeldBack {
                    recheckHeldBack = true
                    print("Hardware encoder: \(stuck) checks never got their frame back, so it is stuck, not busy; no more checks until one comes back. Restarting the Mac fixes a stuck encoder.")
                }
                status.update { $0.hardwareEncoderStuck = true }
                recheckDue = CFAbsoluteTimeGetCurrent() + Self.recheckMaxInterval
                continue      // until then, unless a frame comes back first (`stalledProbeCameBack`)
            }
            leaveStuck(cameBackAfter: nil)   // a probe came back while this loop slept: checking again
            // At the size the stream would have on the hardware, and fast enough for it: a small
            // frame answers even while a busy engine starves a stream (EncoderProbe), and a large
            // one is asked no more than a free engine gives at its size (`returnBar`).
            let size = hardwareProbeSize
            let pixels = size.width * size.height
            let needed = EncoderProbe.returnBar(streamFPS: wantedFPS, pixels: pixels, enginePixelRate: enginePixelRate)
            let result = await withCheckedContinuation { (c: CheckedContinuation<(ok: Bool, fps: Double?, ms: Int), Never>) in
                // The probe waits on a semaphore, up to 1 s a frame: a GCD thread, not the main
                // actor or a Swift concurrency thread. Not utility: the software encoder keeps the
                // CPU busy meanwhile, and a late wake-up between frames would count against the engine.
                DispatchQueue.global(qos: .userInitiated).async {
                    c.resume(returning: EncoderProbe.throughput(width: size.width, height: size.height))
                }
            }
            let now = CFAbsoluteTimeGetCurrent()
            lastRecheck = now
            guard useSoftwareEncoder, !shuttingDown else { return }
            if result.ok, let fps = result.fps { enginePixelRate = max(enginePixelRate, fps * Double(pixels)) }
            let measured = result.fps.map { "\(Int($0.rounded())) fps at \(size.width)×\(size.height)" } ?? "answered at \(size.width)×\(size.height)"
            if result.ok, (result.fps ?? .infinity) >= needed {
                // Taken even if the last device left meanwhile: the next stream then starts on it.
                // In a task of its own, which cancelling the re-check cannot reach: the restart's
                // own waits (Task.sleep in the stage and here) must not end early.
                let back = await Task { @MainActor in await self.hardwareIsBack(measured: measured, needed: needed) }.value
                // Back: the loop ends, unless the restart's new session already hung and set the
                // flag and the next check again (then it goes on). A later hang starts a new
                // re-check (startRecheck).
                if !back { recheckDue = CFAbsoluteTimeGetCurrent() + recheckInterval }   // a switch never settled; try later
                continue
            }
            if catalog.clientCount == 0 {
                // The last device left while the test ran (this loop is cancelled): no line and no
                // backoff for a check nobody waits for. The next device's check comes 30 s after
                // this one at the earliest (`devicesPresent`).
                recheckDue = now + recheckInterval
                return
            }
            recheckInterval = min(recheckInterval * 2, Self.recheckMaxInterval)
            recheckDue = now + recheckInterval
            if result.ok {
                print("Hardware encoder answers but is busy (\(measured) in a test, under the \(Int(needed.rounded())) fps a return needs; another app is using it); next check in \(Int(recheckInterval)) s.")
            } else {
                print("Hardware encoder still not answering after \(result.ms) ms; next check in \(Int(recheckInterval)) s.")
            }
        }
    }

    /// `width`×`height`, or held to EncoderLimit when this Mac's hardware encoder makes no session of
    /// that size (#278).
    private static func hardwareFit(_ width: Int, _ height: Int) -> (width: Int, height: Int) {
        guard let held = EncoderLimit.held(width: width, height: height),
              !HEVCEncoder.hardwareTakes(width: width, height: height) else { return (width, height) }
        return held
    }

    /// The size a hardware stream would have now (`hardwareProbeSizeAsked`), as `startPipeline` holds it.
    private var hardwareProbeSize: (width: Int, height: Int) {
        let size = hardwareProbeSizeAsked
        return Self.hardwareFit(size.width, size.height)
    }

    /// The size a hardware stream would ask for now: the running one's at the full capture scale, or
    /// the Desktop's while nothing streams (a device asks for the Desktop first); either held to its
    /// display's own scale (CaptureScale), as the stream would be.
    private var hardwareProbeSizeAsked: (width: Int, height: Int) {
        if let size = Self.testProbeSize { return size }
        if active != .none, let enc = encoder {
            // The software encoder runs at points: the hardware's stream would run at the knob, both
            // held to the display's own scale (on a 1x display the two are one size).
            let hardware = CaptureScale.effective(knob: scale, displayScale: streamDisplayScale)
            let software = CaptureScale.effective(knob: min(scale, 1.0), displayScale: streamDisplayScale)
            let factor = enc.software ? hardware / software : 1
            return (evenPixels(CGFloat(enc.width) * factor), evenPixels(CGFloat(enc.height) * factor))
        }
        if synthetic { return (evenPixels(1512 * scale), evenPixels(949 * scale)) }
        if let d = catalog.display {
            let s = CaptureScale.effective(knob: scale, displayScale: Self.displayScale(of: SCContentFilter(display: d, excludingWindows: [])))
            return (evenPixels(CGFloat(d.width) * s), evenPixels(CGFloat(d.height) * s))
        }
        return (evenPixels(1920 * scale), evenPixels(1080 * scale))
    }

    /// A re-check found the hardware keeping up: the next pipeline uses it, and a running stream
    /// restarts on it now (one restart, like a settings change: Mac focus is left alone). Waits out
    /// a switch in flight first, which may be building a software encoder; false when it never
    /// settled, and the re-check tries again later.
    private func hardwareIsBack(measured: String, needed: Double) async -> Bool {
        var waited = 0
        while switching {
            guard waited < 50 else { return false }
            try? await Task.sleep(for: .milliseconds(100))
            waited += 1
        }
        guard useSoftwareEncoder, !shuttingDown else { return true }
        useSoftwareEncoder = false
        softwareRestarts = 0
        lastReturnAt = CFAbsoluteTimeGetCurrent()
        returnSerial = HEVCEncoder.latestSerial
        recheckHeldBack = false
        status.update { $0.softwareEncoder = false; $0.hardwareEncoderStuck = false }
        Stats.shared.bump("enc.hardwareBack")
        let test = "\(measured) in a test, \(Int(needed.rounded())) needed"
        if active != .none {
            print("Hardware encoder is back (\(test)); restarting the stream on it.")
            await select(active)   // nothing awaited since `switching` read false: this select runs
        } else {
            print("Hardware encoder is back (\(test)); the next stream uses it.")
        }
        return true
    }

    /// Out of "stuck": fewer than `maxStuckProbes` checks are still out, since one's frame came back
    /// (`seconds` after it went in, when the probe said). The menu stops asking for a restart of
    /// the Mac, and the log says so once, as it said "stuck" once.
    private func leaveStuck(cameBackAfter seconds: TimeInterval?) {
        guard recheckHeldBack else { return }
        recheckHeldBack = false
        status.update { $0.hardwareEncoderStuck = false }
        let after = seconds.map { " after \(String(format: "%.1f", $0)) s" } ?? ""
        print("Hardware encoder: a check's frame came back\(after), so it is not stuck; checks resume.")
    }

    /// A check's stalled frame came back (EncoderProbe's hook). While the re-check is held back as
    /// stuck and this brings the count under the limit, the menu stops saying "stuck" now, not when
    /// the held-back loop wakes (up to 300 s later, or never while no device is connected), and a
    /// check runs at once while a device is connected (the next device's first thing otherwise).
    private func stalledProbeCameBack(after seconds: TimeInterval) {
        guard recheckHeldBack, EncoderProbe.stuckProbes < Self.maxStuckProbes else { return }
        leaveStuck(cameBackAfter: seconds)
        recheckDue = CFAbsoluteTimeGetCurrent()
        recheckTask?.cancel()   // ends the held-back loop's sleep; its tail starts a new loop while a device is connected
    }

    private func windowsChanged(_ infos: [WindowInfo]) async {
        // The pointer's rectangle follows the catalog: the Desktop's display, a window's bounds. So does the touchscreen, to the
        // display the window is on now, so it is there before the next finger lands; never under one (it may be dragging the window).
        defer {
            pointer.setGeometry(pointerGeometry(), fps: fps)
            if touching.isEmpty { pushNativeTouch() }
        }
        // Locked, with no window streaming: the devices' list has no windows whatever changed, and no
        // launched app's window is picked (LockPolicy).
        if !lockAllowed.windows, !Self.isWindow(active) { return }
        if let pending = pendingLaunch, let w = infos.first(where: { $0.bundleID == pending && !catalog.away.contains($0.id) })
            ?? reach(window: nil, app: pending).flatMap({ id in infos.first { $0.id == id } }) {      // on no screen: in full screen, say
            pendingLaunch = nil
            await select(.window(w.id), bringForward: true, why: .launched)   // launched from the device to use it: a pick
            return
        }
        // Open Apps on the Virtual Desktop: an app waited for has a window on screen now (a pick, where it cannot go there).
        if !desktopLaunches.isEmpty, await desktopLaunchesLooked(Set(infos.map(\.bundleID))) { return }
        if case .window(let id) = active {
            if await followTabSwap(for: id) { return }
            guard let w = infos.first(where: { $0.id == id }) else {
                // Minimized while it streamed: the Desktop in its place, as a device asked for it by itself while such a
                // window left its list. It is listed still, so no device would ask now (DiscoveryPolicy.autoDesktop).
                if catalog.minimized[id] != nil { missingPolls = 0; await select(.desktop, why: .minimized); return }
                // Alive on the virtual display even if the on-screen list dropped it.
                if virtualDisplay, stage.isStaged, Self.liveBounds(of: id) != nil { broadcastList(); return }
                // Leaving full screen, a window is off every list for a second or two. Give it
                // three polls before calling it closed, then restart so the stage re-places it.
                if virtualDisplay, stage.isStaged, stage.fullScreen {
                    missingPolls += 1
                    if missingPolls <= 3 { broadcastList(); return }
                    missingPolls = 0
                } else if !(virtualDisplay && stage.isStaged) {
                    // In regular mode too: one that was full screen when last listed, or that Sill fitted
                    // and Accessibility says is full screen now, keeps streaming through three looks, so a
                    // fitted window's way back is not decided mid-change (issue #57's review).
                    missingPolls += 1
                    var windows = WindowSizer.AXWindows(sizer: sizer)
                    let pressed = pressedFullScreen.map { $0.window == id && CFAbsoluteTimeGetCurrent() - $0.at < Self.fullScreenChange } == true
                    // One the catalog waited for and gave up, or that closed as it left full screen (FullScreenExit): gone.
                    if catalog.fullScreenExit.lost != id,
                       WindowRestore.keepsStreaming(fits.entries[id]?.handle ?? streamedHandle, looks: missingPolls,
                                                    wasFullScreen: listedFullScreen == id || pressed, on: &windows) {
                        broadcastList(); return
                    }
                    missingPolls = 0
                }
                // Gone from the window server, or only off the list (#346's suspect): the log's line says which.
                await select(.none, why: SourceChange.gone(stillOpen: Self.liveBounds(of: id) != nil)); return
            }
            missingPolls = 0
            if !(virtualDisplay && stage.isStaged), let scw = catalog.window(id: id) {
                listedFullScreen = catalog.fullScreen[id] != nil || WindowRestore.coversDisplay(scw.frame, WindowSizer.displayFrames()) ? id : nil
                // In the Mac's full screen, or in a Space no screen shows: what the picture shows follows at the poll
                // (`followsFullScreen`), never from its frame.
                if asItIs != nil || catalog.fullScreen[id] != nil || catalog.away.contains(id) { broadcastList(); return }
            }
            if virtualDisplay, stage.isStaged {
                // Full screen: the crop is a band of the display, not the window's frame. Stay put
                // while the window still covers the display; restart once it has left full screen.
                if stage.fullScreen {
                    if stage.windowStillFullScreen { broadcastList() } else { await select(active) }
                    return
                }
                // The crop differs from the window's frame, so the encoder-size check below would
                // restart every poll; compare against the display instead.
                if stage.windowLeftDisplay { await select(active); return }   // dragged off (Mission Control): re-place it
                if let live = stage.liveCaptureRect(),
                   abs(live.width - stage.captureRect.width) > 2 || abs(live.height - stage.captureRect.height) > 2 {
                    await select(active); return                              // the app resized itself: same display, new crop
                }
                broadcastList()
                return
            }
            // The encoder is fixed to one size, so a resized window means a fresh pipeline: when the
            // size `select` would ask for it now, at the scale its capture would run at and by the same
            // rounding, is not the encoder's (CaptureScale.windowNeedsRestart: a window whose odd side
            // was rounded up never restarts at every poll; a move to a display of another scale alone
            // is `catalogPolled`'s).
            if let scw = catalog.window(id: id) {
                if CaptureScale.windowNeedsRestart(encoder: encoderAsked, points: scw.frame.size,
                                                   knob: captureScale, displayScale: Self.displayScale(of: scw)) {
                    _ = w
                    await select(active)
                    return
                }
            }
        }
        broadcastList()
    }

    /// Re-targets the stream when the active window (`id`) was replaced in place by another native tab
    /// (#366). Waits while a switch is in flight so `tabSwaps[id]` is not consumed before `select` can
    /// take it (`catalogPolled` picks it up once `!switching`).
    private func followTabSwap(for id: CGWindowID) async -> Bool {
        guard !switching, !shuttingDown, active == .window(id),
              let nextID = catalog.tabSwaps[id], let nextW = catalog.window(id: nextID) else { return false }
        catalog.tabSwaps.removeValue(forKey: id)
        print("Tab switched in \(nextW.owningApplication?.applicationName ?? "?"): window \(id) → \(nextID) (\(nextW.title ?? "")).")
        if virtualDisplay, stage.isStaged, stage.placement?.windowID == id {
            _ = stage.adoptTab(nextW)
        }
        if fits.record(id) != nil, let nextPlacement = sizer.placement(for: nextW) {
            fits.transfer(from: id, to: nextID, handle: nextPlacement)
        }
        await select(.window(nextID), why: .tabMoved)
        return true
    }

    /// The size the running encoder was asked for, before a hardware encoder's limit held it
    /// (EncoderLimit): what a window's new size is compared with, so a held one never restarts at every poll.
    private var encoderAsked = (width: 0, height: 0)

    // MARK: Trackpad gestures

    /// Posts gestures in arrival order, once a switch in flight is done (at most 2 s later): a
    /// gesture made while a window streamed comes right after the device's Desktop pick, the
    /// window may be on its way home from the virtual display, and the view should open over the
    /// Desktop, which is the only source that shows it.
    private func queueGesture(_ gesture: TrackpadGesture, from device: String, id: ObjectIdentifier) {
        pendingGestures.append((gesture, device, id))
        guard gestureDrain == nil else { return }
        gestureDrain = Task { @MainActor [weak self] in
            guard let self else { return }
            let deadline = CFAbsoluteTimeGetCurrent() + 2
            while self.switching, CFAbsoluteTimeGetCurrent() < deadline {
                try? await Task.sleep(for: .milliseconds(20))
            }
            while !self.pendingGestures.isEmpty {
                let next = self.pendingGestures.removeFirst()
                // Its device revoked or gone while the gesture waited for the switch: it acts no more.
                if self.revoked.contains(next.id) || self.routes[next.id] == nil { Stats.shared.bump("in.revoked"); continue }
                // This Mac locked meanwhile: no gesture (LockPolicy).
                if case .refuse(let why) = LockPolicy.decide(.gesture, reading: self.lockReading, paired: true) {
                    self.lockRefusals[why]?.count(why.rawValue)
                    Stats.shared.bump("lock.refused")
                    continue
                }
                self.performGesture(next.gesture, from: next.device, id: next.id)
            }
            self.gestureDrain = nil
        }
    }

    /// One gesture: the Mac's shortcut for it as its Keyboard Shortcuts are now (GestureChords),
    /// one line saying what it did, and the chord posted, behind input held for an activation; on
    /// a host that does not advertise, only counted. Nothing is raised or activated first: these
    /// views act on the whole Mac (App Exposé on the app in front), as they do from its keyboard.
    private func performGesture(_ gesture: TrackpadGesture, from device: String, id: ObjectIdentifier) {
        guard !shuttingDown else { return }
        let outcome = gestureChords.resolve(gesture.gesture, table: hotKeyTable())
        print(GestureChords.line(device: device, gesture: gesture.gesture, fingers: gesture.fingers,
                                 outcome: outcome, dryRun: gesturesDry))
        guard case .chord(_, _, let keyCode, let flags) = outcome else { LostInputs.count(.gestureNothing, from: id); return }
        if gesturesDry {
            Stats.shared.bump("in.gestureDry")
            return
        }
        if !heldInput.isEmpty || CFAbsoluteTimeGetCurrent() < holdUntil {
            heldInput.append(.chord(keyCode: keyCode, flags: flags, device: id))
            return
        }
        injector.chord(keyCode: keyCode, flags: flags)
    }

    /// Whether someone at the device would miss this input if it went nowhere (LostInputs' line): a press, a key, text; never a
    /// move, a scroll or a release.
    private static func isAnAct(_ event: InputEvent) -> Bool {
        switch gestureInput(event) {
        case .buttonDown, .keyDown, .text: return true
        case .pointerMove, .buttonUp, .scroll, .keyUp: return false
        }
    }

    // MARK: The keys the Mac does itself (kind 67; MacKeyPolicy, MacKeyHub, MacKeyDoer)
    //
    // Noah, 2026-12-27, about the key row's new keys: "It can literally be anything that the Mac can do". The hub judges each
    // ask and does what needs no window; here, what does: the window keys (Accessibility, as Sill moves windows anyway), Switch
    // App, the keys that are a shortcut of macOS's, and what a device looks at after a folder or an address opened.

    private var macKeysOffered: [String]? {
        MacKeyPolicy.offered(identity: filesIdentity, appKit: appKitLoop || synthetic, shortcuts: target.shortcutsByDevices,
                             macOS: ProcessInfo.processInfo.operatingSystemVersion.majorVersion, darkMode: macKeys.switchesAppearance)
    }

    private func startMacKeys() {
        if appKitLoop, !macKeys.switchesAppearance {
            let v = ProcessInfo.processInfo.operatingSystemVersion
            print(MacAppearance.missing(macOS: "\(v.majorVersion).\(v.minorVersion)"))
        }
        macKeys.standing = { [weak self] id in
            guard let self, self.routes[id] != nil, !self.revoked.contains(id), !self.shuttingDown else { return nil }
            let dark = self.status.snapshot.privacyDark
            return MacKeyHub.Standing(offered: self.macKeysOffered, paired: self.sessionPaired(id), locked: self.lockReading.locked,
                                      shortcuts: self.target.shortcutsByDevices, dark: dark, silenced: dark && self.target.darkenSilencesSpeakers)
        }
        macKeys.send = { [weak self] answer, id in
            guard let self, let connection = self.connections[id] else { return }
            self.server.send(StreamMessage(kind: .macKey, timestamp: Date().timeIntervalSince1970, isKeyframe: false,
                                           payload: Wire.encode(answer)), to: connection)
        }
        // Nil is done, so a coordinator that went is said apart (`self?.… ??` would read every key done as one that failed).
        macKeys.moveWindow = { [weak self] key in
            guard let self else { return MacKeyPolicy.No(.failed) }
            return await self.macKeyWindow(key)
        }
        macKeys.switchApp = { [weak self] device in
            guard let self else { return MacKeyPolicy.No(.failed) }
            return await self.macKeySwitchApp(device)
        }
        macKeys.pressHotKey = { [weak self] key in
            guard let self else { return MacKeyPolicy.No(.failed) }
            return self.macKeyHotKey(key)
        }
        macKeys.openPanel = { [weak self] key, device in
            guard let self else { return .failure(MacKeyPolicy.No(.failed)) }
            return await self.macKeyPanel(key, for: device)
        }
        macKeys.opened = { [weak self] pid, device in if let pid { await self?.follow(pid, for: device) } }
        macKeys.onStayAwake = { [weak self] device in self?.status.update { $0.stayAwake = device } }
        let folders = macKeys.folders.now
        status.update { $0.openFolders = folders }
        macKeys.folders.changed = { [weak self] seen in self?.status.update { $0.openFolders = seen } }
        macKeys.onFolderOut = { [weak self] out in self?.status.update { $0.folderOut = out } }
    }

    /// Stay Awake turned off in Sill's menu.
    package func endStayAwake() { macKeys.endStayAwake() }

    /// Allow… and Try Again of the folders' row in Settings › Permissions.
    package func openFolder(_ folder: MacFolders.Folder) { Task { await macKeys.openHere(folder) } }

    /// Sill.app only: macOS says when an app comes to the front, for Switch App. One entry in a short list each.
    private func watchRecentApps() {
        let center = NSWorkspace.shared.notificationCenter
        func watch(_ name: Notification.Name, _ then: @escaping @MainActor (StreamCoordinator, Int32) -> Void) {
            recentAppWatch.append(center.addObserver(forName: name, object: nil, queue: nil) { [weak self] note in
                guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication, app.activationPolicy == .regular else { return }
                let pid = app.processIdentifier
                guard pid != getpid() else { return }        // Sill with a window open is regular too: Switch App never brings it forward (OwnApp)
                Task { @MainActor in if let self { then(self, pid) } }
            })
        }
        watch(NSWorkspace.didActivateApplicationNotification) { $0.recentApps.used($1) }
        watch(NSWorkspace.didTerminateApplicationNotification) { $0.recentApps.quit($1) }
    }

    /// Left Half, Right Half, Fill Screen, Next Display: the window that streams, or on the Desktop the one that has the
    /// keyboard, on the display it is on or the next of the Desktop's stops. Nil once it is there.
    private func macKeyWindow(_ key: MacKey) async -> MacKeyPolicy.No? {
        if synthetic { print("Test key: would move the window (\(key.rawValue))."); return nil }
        guard AXIsProcessTrusted() else { return MacKeyPolicy.No(.noAccess) }
        await switchOver()
        guard lockAllowed.actsOnWindows, !switching else { return MacKeyPolicy.No(lockReading.locked ? .locked : .busy) }
        let which: MacKeyWindows.Which
        if case .window(let id) = active {
            // On Sill's own display it is the display's size, and in full screen a Space of its own.
            if virtualDisplay, stage.isStaged { return MacKeyPolicy.No(.stays) }
            guard catalog.fullScreen[id] == nil else { return MacKeyPolicy.No(.stays) }
            guard !isAway(id), !inDock(id), let w = catalog.window(id: id) else { return MacKeyPolicy.No(.nothing) }
            guard let pid = w.owningApplication?.processID else { return MacKeyPolicy.No(.failed) }
            which = .init(pid: pid, window: .init(id: id, title: w.title ?? "", frame: w.frame))
        } else {
            // Never Sill's own window: this thread would be the one to answer.
            guard let pid = Self.activePID(trustAppKit: appKitLoop), pid != getpid() else { return MacKeyPolicy.No(.nothing) }
            which = .init(pid: pid, window: nil)
        }
        // The usable part of each of the Desktop's stops, in the order the Desktop button steps through them.
        let visible = WindowSizer.visibleAreas()
        let areas = catalog.desktopCandidates.compactMap { stop in WindowSizer.area(around: stop.frame, in: visible).flatMap { $0.intersects(stop.frame) ? $0 : nil } }
        // The app answers for its window, a second a question at most: not waited for here. A window of Sill's own is AppKit's in
        // this process, on this thread alone, and needs no other's answer.
        let why = which.pid == getpid() ? MacKeyWindows.move(which, key, areas: areas) : await MacKeyAway.run { MacKeyWindows.move(which, key, areas: areas) }
        if why == nil || why?.why == .failed { gestureChords.forget() }     // it was asked to move
        rectCache = nil
        await catalog.refreshWindows()
        return why
    }

    /// Switch App: the app used before this one comes forward, and a device that watches one window sees that app's.
    private func macKeySwitchApp(_ device: String) async -> MacKeyPolicy.No? {
        if synthetic { print("Test key: would switch to the last app."); return nil }
        guard AXIsProcessTrusted() else { return MacKeyPolicy.No(.noAccess, "Sill needs Accessibility on your Mac to switch apps. It’s in Sill’s settings, under Permissions.") }
        await switchOver()
        guard lockAllowed.actsOnWindows, !switching else { return MacKeyPolicy.No(lockReading.locked ? .locked : .busy) }
        let now: pid_t?
        if case .window(let id) = active { now = catalog.window(id: id)?.owningApplication?.processID } else { now = Self.activePID(trustAppKit: appKitLoop) }
        let running = Set(NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && !$0.isTerminated && $0.processIdentifier != getpid() }.map(\.processIdentifier))
        guard let pid = recentApps.before(now, running: running, front: Self.frontWindows().map(\.pid)) else { return MacKeyPolicy.No(.nothing) }
        gestureChords.forget()
        if let now { recentApps.used(now) }
        recentApps.used(pid)
        // Asked of the app, for a second at most: not waited for here, but for Sill itself (AppKit's, on this thread alone).
        guard pid == getpid() ? Self.bringForward(pid: pid) : await MacKeyAway.run({ Self.bringForward(pid: pid) }) else { return MacKeyPolicy.No(.failed) }
        await follow(pid, for: device)
        return nil
    }

    /// The windows on screen, front to back, with their owners.
    private static func frontWindows() -> [(id: CGWindowID, pid: pid_t)] {
        let all = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return all.compactMap { info in
            guard (info[kCGWindowLayer as String] as? Int) == 0, let id = info[kCGWindowNumber as String] as? CGWindowID,
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t else { return nil }
            return (id, pid)
        }
    }

    /// An app came forward by a key while a window of another streams: its front window streams in its place, as if picked,
    /// once it is there (a page in a browser that was closed takes a moment). The Desktop shows it anyway.
    private func follow(_ pid: pid_t, for device: String) async {
        for look in 0..<12 {
            guard case .window(let id) = active, !shuttingDown, lockAllowed.actsOnWindows else { return }
            if look > 0 { try? await Task.sleep(for: .milliseconds(250)) }
            guard active == .window(id), !switching, catalog.window(id: id)?.owningApplication?.processID != pid else { return }
            await catalog.refreshWindows()
            let listed = Set(catalog.infos.map(\.id))
            guard let front = Self.frontWindows().first(where: { $0.pid == pid && listed.contains($0.id) }) else { continue }
            await handlePick(.window(front.id), why: .picked(device: device, fromNothing: false))
            return
        }
    }

    /// Stage Manager and Quick Note, by the shortcut each has on this Mac now
    /// (MacKeyPolicy.HotKeys), posted as a gesture's is, fn with it. macOS drops what Sill posts without Accessibility.
    private func macKeyHotKey(_ key: MacKey) -> MacKeyPolicy.No? {
        if synthetic { print("Test key: would press \(MacKeyPolicy.name(key))'s shortcut."); return nil }
        guard AXIsProcessTrusted() else { return MacKeyPolicy.No(.noAccess, MacKeyPolicy.HotKeys.noAccess) }
        guard let found = MacKeyPolicy.HotKeys.pick(key, from: SymbolicHotKeys.read(MacKeyPolicy.HotKeys.ids(key))) else { return MacKeyPolicy.No(.noKeys) }
        injector.chord(keyCode: found.keyCode, flags: found.modifiers & GestureChords.deviceIndependentBits)
        return nil
    }

    /// Force Quit's window, Notification Center, Control Center, Game Overlay and Ask Siri (MacPanel): opened by the shortcut it has
    /// on this Mac now, or Force Quit in the Apple menu, and done only once a window of it is on screen. macOS opens it on the
    /// display of the app in front, which need not be the one the device looks at: the Desktop's picture goes there then.
    private func macKeyPanel(_ key: MacKey, for device: String) async -> Result<String?, MacKeyPolicy.No> {
        if synthetic { print("Test key: would open \(MacKeyPolicy.name(key))."); return .success(nil) }
        guard AXIsProcessTrusted() else { return .failure(MacKeyPolicy.No(.noAccess, MacKeyPolicy.HotKeys.noAccessForMenus)) }
        await switchOver()
        guard lockAllowed.actsOnWindows, !switching else { return .failure(MacKeyPolicy.No(lockReading.locked ? .locked : .busy)) }
        var pressed = "", shortcut: HotKey?
        if key != .forceQuit {
            let ids = MacKeyPolicy.HotKeys.ids(key)
            guard let found = MacKeyPolicy.HotKeys.pick(key, from: SymbolicHotKeys.read(ids)) else { return .failure(MacKeyPolicy.No(.noKeys)) }
            shortcut = found
            pressed = "macOS's shortcut (\(GestureChords.describe(keyCode: found.keyCode, flags: found.modifiers)))"
        }
        // The app in front, then Finder, which always runs. Never Sill's own menu.
        let front = Self.activePID(trustAppKit: appKitLoop)
        let result = await MacPanelWatch(look: { await MacKeyAway.run { MacPanelCalls.look() } }).run(key) {
            if let shortcut {
                self.injector.chord(keyCode: shortcut.keyCode, flags: shortcut.modifiers & GestureChords.deviceIndependentBits)
                return nil
            }
            let menu = await MacKeyAway.run { MacPanelCalls.forceQuit(([front] + [MacPanelCalls.finder()]).compactMap { $0 }.filter { $0 != getpid() }) }
            pressed = menu.how
            if !menu.pressed { print("Key from \(device): \(MacKeyPolicy.name(key)), nothing pressed: \(menu.how).") }
            return menu.pressed ? nil : MacKeyPolicy.No(.failed)
        }
        let seen: MacPanelWatch.Seen
        switch result {
        case .success(let s): seen = s
        case .failure(let no): return .failure(no)
        }
        let watched = active == .desktop ? catalog.desktopStop.map { "the device looks at \(Self.displayName($0))" } ?? "no display is known" : "the Desktop does not stream"
        var place = MacPanel.Place.elsewhere
        switch seen.end {
        case .opened(let window): place = await showPanel(window.frame, of: key, for: device)
        case .closed(let window): place = panelPlace(window.frame)
        case .refused, .nothing: place = active == .desktop ? .inPicture : .oneWindow
        }
        print(MacPanel.line(key, pressed: pressed, seen, watched: watched, place, device: device))
        return MacPanel.answer(key, seen.end, place)
    }

    private func panelPlace(_ window: CGRect) -> MacPanel.Place {
        guard active == .desktop else { return .oneWindow }
        guard let stop = catalog.desktopStop else { return .elsewhere }
        return MacPanel.on(stop.frame, window, displays: catalog.desktopCandidates.map(\.frame)) ? .inPicture : .elsewhere
    }

    /// Where a key's window opened, and on the Desktop the picture taken to its display, as a step of the Desktop button would.
    private func showPanel(_ window: CGRect, of key: MacKey, for device: String) async -> MacPanel.Place {
        let place = panelPlace(window), stops = catalog.desktopCandidates
        guard place == .elsewhere, !catalog.mainOnly, !switching, !goingBack, !shuttingDown,
              let at = MacKeyPolicy.Windows.home(of: window, in: stops.map(\.frame)), stops[at].id != catalog.desktopDisplayID else { return place }
        let previous = catalog.desktopDisplayUUID
        catalog.chooseDesktopDisplay(stops[at].uuid)
        return await showDesktop(on: stops[at], previous: previous, why: "where \(MacKeyPolicy.name(key)) opened for \(device)") ? .followed : .elsewhere
    }

    /// A device's input as `GestureChords` weighs it: whether it can close a view a gesture opened.
    static func gestureInput(_ event: InputEvent) -> GestureChords.Input {
        switch event {
        case .pointer(let action, _, _):
            switch action {
            case .move: return .pointerMove
            case .leftDown, .rightDown: return .buttonDown
            case .leftUp, .rightUp: return .buttonUp
            }
        case .scroll, .scrollGesture, .magnify, .rotate: return .scroll
        case .key(_, let down, _): return down ? .keyDown : .keyUp
        case .text: return .text
        // A switch of the input source closes none of them, as Caps Lock at the Mac does not.
        case .inputSource: return .keyUp
        // Mission Control's key closes what a gesture opened, as a key at the Mac does.
        case .specialKey, .combination: return .keyDown
        }
    }

    /// This Mac's Keyboard Shortcuts for the gestures, read now (SymbolicHotKeys); macOS 27's own
    /// when this macOS has no getters for them (said once); a test host's SILL_TEST_HOTKEYS table.
    private func hotKeyTable() -> [Int: HotKey] {
        if let testHotKeys { return testHotKeys }
        if let table = SymbolicHotKeys.read(GestureChords.hotKeyIDs) { return table }
        if !saidHotKeysMissing {
            saidHotKeysMissing = true
            print("Gestures: this macOS does not say what its keyboard shortcuts are; using macOS 27's own.")
        }
        return GestureChords.defaults
    }

    /// TEST ONLY: SILL_TEST_HOTKEYS, read once by a host that does not advertise: "defaults", or
    /// `ID=off` and `ID=KEYCODE:MODIFIERS` entries over them (GestureChords.testTable). A value that
    /// does not parse is ignored with one line.
    private static func testHotKeyTable() -> [Int: HotKey]? {
        guard let raw = ProcessInfo.processInfo.environment["SILL_TEST_HOTKEYS"], !raw.isEmpty else { return nil }
        guard let table = GestureChords.testTable(raw) else {
            print("SILL_TEST_HOTKEYS=\(raw) ignored: \"defaults\", or ID=off and ID=KEYCODE:MODIFIERS entries.")
            return nil
        }
        print("TEST: gestures use SILL_TEST_HOTKEYS=\(raw), not this Mac's keyboard shortcuts.")
        return table
    }

    // MARK: Catalog to clients

    /// The window list as each device is sent it (`broadcastList`, `sendCatalog`): in the off-console view
    /// (docs/off-console-plan.md) `view` is the view's list, with the windows and `offConsoleView`, for a device
    /// whose hello said it shows it, and `plain` the locked list for every other; else `view` is nil.
    private func listMessages() -> (view: StreamMessage?, plain: StreamMessage) {
        let plain = listMessage()
        guard lockGate.offConsoleView, lockReading == .offConsole else { return (nil, plain) }
        return (listMessage(offConsoleView: true), plain)
    }

    private func listMessage(offConsoleView: Bool = false) -> StreamMessage {
        var list = WindowList(macName: macName, windows: catalog.listed, active: active, launchID: launchID,
                              hostVersion: hostVersion, protocol: SillProtocol.current,
                              gestures: TrackpadGesture.generation, clipboard: clipboard.advertised,
                              pencil: PenInput.generation)
        // This host's input source follows a device's keyboard (InputSourceSwitch, issue #482), and whether its own
        // Caps Lock switches it, so that a device's does too.
        list.inputSource = InputSource.generation
        list.capsLockSwitches = injector.inputSources.capsLockSwitches ? true : nil
        // This host presses an Apple keyboard's function row as its icons say (SpecialKeys, issue #297).
        list.specialKeys = SpecialKey.generation
        // What this Mac's layout types with each key, where it is not a US one, for the caps of a device's own keyboard (#403).
        list.keyLegends = injector.keyLegends()
        // And a combination by its key's character, on this Mac's own keyboard layout (CombinationKeys).
        list.combinations = KeyCombination.generation
        // This host takes a two-finger pinch and turn as the Mac's own trackpad gestures (PinchGestures), so a
        // device whose Pinch is Zoom on ‹Mac› sends them.
        list.pinch = Pinch.generation
        // This host sends a device that subscribes its own figures for Stats for Nerds (kind 58, docs/stats-plan.md).
        list.stats = StatsWire.generation
        // This host takes part in a device's Connection Test (kind 62, docs/connection-test-plan.md).
        list.connectionTest = ConnectionTestWire.generation
        // This host stops sending a device what it says it does not take now (kind 65, DeviceTakes), in every list too.
        list.deviceTakes = DeviceTakes.generation
        // This host proves its post-quantum identity and reads a device's (kind 66, QuantumDesk); 0 on a macOS without ML-DSA.
        if remote?.identity != nil { list.pqIdentity = QuantumIdentity.said }
        // This host repeats a device's held key (KeyRepeat), so a device sends it a hardware keyboard's
        // characters as keys.
        list.keyRepeat = KeyRepeat.generation
        // This host types a device's password at its own lock screen itself, deciding by its own witnesses at
        // that moment (kind 51, UnlockTyping), so a device offers its Unlock with Face ID; only with the Mac's own
        // switch on (Let devices unlock this Mac, off by default), else left out and no device offers it. Kept while
        // locked (LockPolicy.list).
        list.unlockTyping = target.unlockByDevices ? UnlockTyping.generation : nil
        // The devices' microphones: 1 while this host takes them, 0 while its switch is off or Sill Microphone is
        // not set up, nothing from a host without a receiver (the CLI); never while locked (LockPolicy.list).
        list.microphone = micAdvertised
        // The devices' cameras: 1 while this host takes them, 0 while its switch is off or Sill Camera is not
        // ready, nothing from a host without a receiver (the CLI); never while locked (LockPolicy.list).
        list.camera = cameraAdvertised
        // This host shows a device's recording of the stream (#284) in its menu and its log, in every
        // list (a locked Mac's too: LockPolicy.list keeps it), so the device's Settings can say so.
        list.recordings = RecordingNotice.generation
        // This host brings a window to the Desktop a device shows (kind 54, DesktopBring), in every list (a locked Mac's
        // too: LockPolicy.list keeps it, and kind 54 is refused while locked), so a device's switch is not dimmed by a lock.
        list.desktopPick = DesktopPick.generation
        // This host starts a device on the Virtual Desktop when its hello asks (startOnVirtualDesktop), in every list too.
        list.desktopStart = DesktopDisplays.startGeneration
        // And takes the Virtual Desktop by its name (showVirtualDesktop).
        list.desktopByName = DesktopDisplays.byNameGeneration
        // This host answers kind 56 (DictatedBreaks.swift, LineBreakField), so a device's dictation may correct
        // words across a dictated line break in a chat box.
        // Also a checked correction from its own keyboard, and a word picked there (CaretCheck).
        list.dictatedBreaks = DictatedBreak.completionGeneration
        // This host says where a device's taps land in text fields and reads its switch (kind 64, TextFocus.swift), in
        // every list (a locked Mac's too: LockPolicy.list keeps it, and nothing of it is sent while locked).
        // Also the kind of place, to a device that asks (TextPlacePolicy).
        list.textFocus = TextFocus.placesGeneration
        // This host says when its apps were last used and updated (kind 63, AppDatesHub); none while locked (LockPolicy.list).
        list.appDates = AppDates.generation
        // The keys of a device's key row that this host does itself now (kind 67, MacKeyHub); none while locked
        // (LockPolicy.list), nor from a host no device can pair with.
        list.macKeys = macKeysOffered
        // The Desktop's stops (DesktopDisplays), with two or more: a device's button reads "Desktop 2" and
        // steps with kind 47, and VoiceOver names the stop. None from a synthetic host, whose Desktop is the
        // test pattern, but under SILL_TEST_DISPLAYS; none while locked or off console (LockPolicy.list).
        // Files (docs/files-plan.md §5.1): 1 while Share files with devices is on, 0 while it is off, and nothing
        // from a host without an identity (no device can pair with the CLI's plain door); none while locked or
        // off console either (LockPolicy.list).
        // 2 where the host also gives files to a device that asks (filesGives).
        if filesIdentity { list.files = target.shareFiles ? (filesGives ? FilePolicy.gives : FilePolicy.takes) : 0 }
        // The Sill Folder (docs/files-sync-plan.md §5, §11): 2 (folders inside it too) while Sync the Sill Folder with
        // Devices is on (or a test host's SILL_TEST_SYNC_DIR; 1 with SILL_TEST_SYNC_FLAT), 0 while off, nothing without an
        // identity; none while locked or off console (LockPolicy.list).
        list.sync = SyncPolicy.listValue(identity: filesIdentity, on: syncOn).map { syncTestFlat ? min($0, SyncPolicy.generation) : $0 }
        // The Mac's battery (MacBattery.swift), `{}` for a Mac without one; a locked Mac's list keeps it (LockPolicy.list).
        list.macBattery = macBattery
        // Game controllers (PadHub, docs/game-controller-plan.md §8.3): 1 while Use iPhone and iPad controllers is on
        // and this build can make one, else 0; nothing from a host without an identity (no device can pair with the
        // CLI's plain door, so its stdout is what it was), and none while locked or off console (LockPolicy.list).
        if filesIdentity { list.gamepads = padsOn && pads.canMake ? Gamepad.generation : 0 }
        // Native touch (NativeTouchHub): nothing unless it is turned on, and none while locked (LockPolicy.list).
        list.nativeTouch = nativeTouchSaid
        let stops = catalog.desktopCandidates
        if !synthetic || catalog.testDisplays != nil, stops.count > 1 {
            list.desktopDisplays = stops.count
            // The stop shown; while nothing streams, the one the Desktop starts on (the Virtual Desktop before it is made).
            list.desktopDisplay = DesktopDisplays.listed(streaming: catalog.desktopDisplayID, idle: active == .none,
                                                         chosen: catalog.desktopDisplayUUID, among: stops, mainOnly: catalog.mainOnly)
            list.desktopDisplayNames = stops.map { SafeText.label($0.name ?? "", limit: 64) }
            // The Virtual Desktop's stop, while it is in the cycle (phase 2b): the button's "Virtual" there.
            list.desktopVirtual = DesktopDisplays.virtualNumber(in: stops)
        }
        // The Desktop button goes back from an app in the Mac's full screen (DesktopReturn): with one stop too.
        saidReturns = !goingBack && !desktopReturns(catalog.spaces).isEmpty ? active : nil
        list.desktopReturns = saidReturns != nil ? true : nil
        // A locked Mac's list: no windows, no clipboard, `locked`, and off console `offConsole`
        // (LockPolicy); unlocked, as it is, byte for byte. Which went last, for `lockChanged`.
        let reading = lockReading
        lockedListSent = reading.locked
        lockSeenSent = lockGate.lockSeen         // after the reading: SessionLock sets it first
        var shown = LockPolicy.list(list, reading: reading, offConsoleView: offConsoleView, lockSeen: lockSeenSent)
        // The lock screen on Sill's own display with no real screen working: a paired device says the password can be
        // typed though its field may not show there (LidLock.typesBlind, LockedMac.blindLine).
        lockOnSillsSent = lockOnSillsNow
        if lockOnSillsSent { shown.lockOnSills = true }
        return StreamMessage(kind: .windowList, timestamp: Date().timeIntervalSince1970, isKeyframe: false,
                             payload: Wire.encode(shown))
    }

    /// The Mac's battery changed (MacBatteryWatch: a whole percent, charging, the battery itself): every device's list
    /// again, which an older device takes as the same list. Nothing before the first reading's own change.
    private func batteryChanged(_ word: MacBattery?) {
        guard word != macBattery else { return }
        macBattery = word
        broadcastList()
    }

    /// The legends the last list to every device had (KeyLegends).
    private var sentLegends: KeyLegends?

    private func broadcastList() {
        sentLegends = injector.keyLegends()
        let lists = listMessages()
        if let view = lists.view { server.broadcastList(view: view, plain: lists.plain) } else { server.broadcast(lists.plain) }
    }

    private func sendCatalog(to connection: NWConnection) {
        let now = Date().timeIntervalSince1970
        // One reading for the whole catalog (the server's gate withholds the icons and apps anyway if the
        // Mac locks before they go).
        let shows = lockAllowed.appsAndIcons
        if shows {
            print("Catalog → \(connection.endpoint): \(catalog.listed.count) windows, \(catalog.allIcons.count) icons, \(catalog.installedApps.count) apps")
        } else {
            print("Catalog → \(connection.endpoint): no windows, icons or apps (this Mac is locked)")
        }
        let lists = listMessages()
        if let view = lists.view { server.sendList(view: view, plain: lists.plain, to: connection) } else { server.send(lists.plain, to: connection) }
        // What the settings are, silently (the line above is the only one printed on connect). An
        // older device skips the kind. Recorded as what this connection was last sent, and only
        // then does it join the publishes: none goes out ahead of its window list, and the catalog
        // keeps its order (2, 16, 18).
        let id = ObjectIdentifier(connection)
        let state = settingsState(for: id)
        server.send(settingsMessage(state), to: connection)
        lastPublished[id] = state
        connections[id] = connection
        hdrArrived(id)
        pushFilesContext()       // before it can offer files: its name and its pairing (FileHub)
        // Who this Mac is and how to reach it from afar (kind 18, signed), on both doors, only from
        // a host with an identity. An older device skips it too.
        if let info = remote?.macInfoMessage() { server.send(info, to: connection) }
        // The icons and the installed apps say what runs and what is installed: none while this Mac is
        // locked (LockPolicy); a device that connected then gets them at the unlock
        // (`sendWithheldAppsAndIcons`).
        if shows {
            appsAndIconsSent.insert(id)
            for (id, png) in catalog.allIcons {
                server.send(StreamMessage(kind: .appIcon, timestamp: now, isKeyframe: false,
                                          payload: ImageBlob.encodeIcon(bundleID: id, png: png)), to: connection)
            }
            server.send(StreamMessage(kind: .appList, timestamp: now, isKeyframe: false,
                                      payload: Wire.encode(catalog.installedApps)), to: connection)
        }
        sendTextFocus(to: connection)
        // The cursor's shape says what is under it: none while locked (the gate withholds it too), and
        // whether it is a standard one (kind 50) just before it.
        if lockAllowed.pointer, let shape = cursorShapes.current {
            server.send(StreamMessage(kind: .cursorKind, timestamp: now, isKeyframe: false,
                                      payload: Wire.encode(CursorKind(standard: cursorShapes.currentIsStandard))), to: connection)
            server.send(StreamMessage(kind: .cursorShape, timestamp: now, isKeyframe: false, payload: shape), to: connection)
        }
    }

    /// A locked Mac's placeholder size: the Desktop's display's shape from the catalog's last look, with no
    /// new ScreenCaptureKit call (LockPolicy.placeholderSize).
    private func placeholderSize() -> (width: Int, height: Int) {
        // A test host's shown stop under SILL_TEST_DISPLAYS (the main display while locked).
        if catalog.testDisplays != nil, let stop = catalog.desktopStop {
            return LockPolicy.placeholderSize(display: (Int(stop.frame.width), Int(stop.frame.height)))
        }
        return LockPolicy.placeholderSize(display: catalog.display.map { ($0.width, $0.height) })
    }

    // MARK: Settings to devices

    /// The last state each connection was sent: at connect (`sendCatalog`) and by each publish.
    /// Answers never touch it.
    private var lastPublished: [ObjectIdentifier: HostSettingsState] = [:]

    /// Connection `id`'s state (docs/remote-bundle-plan.md §5.4): the pair its controls set (the
    /// away quality for a device away), the home and away qualities with which one is the target
    /// (`away`, from a host with an identity, `remote`: SillHost --pairing alone too, where no
    /// connection is ever away), whether its key is paired (`sessionPaired`), the Virtual Desktop as it
    /// sees it, and the rest shared. A pure function of the target, `awayWanted`, the connection's route
    /// and viewport, the status snapshot (its trust list too) and two constants (appKitLoop, whether the
    /// hook is set). The target changes only in `setTarget`, the snapshot only in `HostStatus.update`,
    /// `awayWanted` only in `routesChanged`, which updates the snapshot with it, and the viewport where a
    /// device sends one, which publishes while the Virtual Desktop's switch is on (the state reads it then
    /// alone); all four publish, so no change can be missed and none can stick. Never the
    /// pipeline's `awayRunning`: it changes in `adopt`, which publishes only through a snapshot
    /// change, and none comes while nothing streams.
    private func settingsState(for id: ObjectIdentifier, answering: Int? = nil) -> HostSettingsState {
        let t = target, s = status.snapshot
        let thisAway = routes[id]?.isAway ?? false
        // A report about the bitrate that runs while it is still the target's; one about a bitrate a
        // pick has just replaced is stale (the restart's reset clears it a moment later).
        let link = linkReports[id].flatMap { $0.bitrate == t.effective(away: awayWanted).bitrate ? $0 : nil }
        let away = remote.map { _ in
            AwayQuality(homeBitrate: t.bitrate, homeCaptureScale: Double(t.captureScale),
                        awayBitrate: t.awayBitrate, awayCaptureScale: Double(t.awayCaptureScale),
                        thisConnectionAway: thisAway, awayRunning: awayWanted)
        }
        var state = HostSettingsState(settings: t.streamSettings(away: thisAway),
                                      persistent: onDeviceSettingsChange != nil,
                                      virtualDisplayAvailable: appKitLoop,
                                      virtualDisplayNote: virtualDisplayNote(target: t, snapshot: s),
                                      softwareEncoder: s.softwareEncoder,
                                      stream: s.stream?.wire,
                                      answering: answering,
                                      away: away,
                                      link: link,
                                      audioNote: t.sendAudio ? s.audio?.note : nil,
                                      sessionPaired: sessionPaired(id))
        // The camera's word for this connection (CameraReceiver), while the list says `camera`.
        if cameraAdvertised != nil { state.camera = cameraStates[id] }
        state.virtualDesktopState = virtualDesktopState(target: t, snapshot: s, viewport: viewports[id])
        // HDR, only from a Mac that can: a device shows its row for no other.
        if hdrMacCan {
            state.hdr = s.hdr
            state.hdr?.choices = HDRChoice.offered.map(\.rawValue)
        } else {
            state.settings.hdr = nil
        }
        // Its own rate of the stream, which its screen, its sound and Stats for Nerds go by (DevicePace).
        if let stream = state.stream, let asks = clientFPS[id], encoder?.leavesFrames == true {
            state.stream?.fps = DevicePace.sent(asks: asks, stream: stream.fps, layers: true)
        }
        state.frameRates = SettingsChoices.maxFPS     // 30 (#489), 40 and 80 too: a device offers them only to a Mac that says so
        // The microphone's word for this connection (MicrophoneReceiver), while the list says `microphone`.
        if micAdvertised != nil { state.microphone = micStates[id] }
        state.cameInOn = s.devices.first { $0.id == id }?.route.map(Self.cameIn)
        state.unchosen = unchosenNow()
        return state
    }

    /// The device whose microphone Sill Microphone hears now (nil: none), for the menu.
    private func micInUseChanged(_ id: ObjectIdentifier?) {
        status.update { s in
            for i in s.devices.indices { s.devices[i].microphone = s.devices[i].id == id }
        }
    }

    /// The receiver's kind 16 microphone for the connections whose microphone changed.
    private func micStatesChanged(_ states: [ObjectIdentifier: MicrophoneState?]) {
        for (id, s) in states { micStates[id] = s }
        let refused = Set(micStates.filter { $0.value.state == MicrophoneState.refused }.keys)
        status.update { s in
            for i in s.devices.indices { s.devices[i].microphoneRefused = refused.contains(s.devices[i].id) }
        }
        publishSettings()
    }

    /// The receiver's word for the window list: the devices hear it at once.
    private func micAdvertisedChanged(_ value: Int) {
        guard micAdvertised != value else { return }
        micAdvertised = value
        broadcastList()
        publishSettings()
    }

    /// The Virtual Desktop as connection `id` sees it (kind 16's `virtualDesktopState`, phase 2b): whether this Mac can make
    /// it now and why not, whether the Desktop shows it, and, while its switch is on, the size and rate it has, or would
    /// have for this device (`virtualDesktopWanted`: the person's choice, This device's for its last viewport, none before
    /// it sent one). Pure of the target, the snapshot and the connection's viewport, each of which publishes when it
    /// changes (a viewport while the switch is on: `virtualDesktopViewport`), and for "Same as main display" of the main
    /// display's mode, read then.
    private func virtualDesktopState(target t: HostConfig, snapshot s: HostStatusSnapshot, viewport vp: Viewport?) -> VirtualDesktopState {
        var state = VirtualDesktopState(available: s.virtualDesktop.available, note: s.virtualDesktop.note, shown: s.virtualDesktop.shown)
        guard t.virtualDesktop else { return state }
        state.matchesDevice = (VirtualDesktopSize.choice(t.virtualDesktopSize) ?? .device) == .device
        if let d = s.sillDisplay, d.virtualDesktop {
            state.size = VirtualDesktopState.size(widthPt: d.widthPt, heightPt: d.heightPt, scale: d.scale)
            state.hz = d.hz
        } else if vp != nil || VirtualDesktopSize.choice(t.virtualDesktopSize) != .device {
            let wanted = virtualDesktopWanted(target: t, viewport: vp)
            state.size = VirtualDesktopState.size(widthPt: wanted.size.widthPt, heightPt: wanted.size.heightPt, scale: wanted.size.scale)
            state.hz = wanted.hz
        }
        return state
    }

    /// Sync the Sill Folder with Devices as the host applies it: the switch, or a test host's SILL_TEST_SYNC_DIR.
    private var syncOn: Bool { target.syncFolder || syncTestFolder != nil }

    /// The receiver's kind 16 camera for the connections whose camera changed; the status card's camera line
    /// follows the one in use (HostStatusSnapshot.Device.camera: the app, "" when Sill Camera cannot name it).
    private func cameraStatesChanged(_ states: [ObjectIdentifier: CameraState?]) {
        for (id, s) in states { cameraStates[id] = s }
        status.update { snapshot in
            for i in snapshot.devices.indices {
                guard let changed = states[snapshot.devices[i].id] else { continue }
                let inUse = changed.flatMap { $0.state == CameraState.inUse ? ($0.app ?? "") : nil }
                if snapshot.devices[i].camera != inUse { snapshot.devices[i].camera = inUse }
            }
        }
        publishSettings()
    }

    /// The receiver's word for the window list: the devices hear it at once.
    private func cameraAdvertisedChanged(_ value: Int) {
        guard cameraAdvertised != value else { return }
        cameraAdvertised = value
        broadcastList()
        publishSettings()
    }

    /// What FileHub knows (docs/files-plan.md §7.2): the switch on a host with an identity, the folder, its
    /// words, and each connected session's name and pairing. Sent only when it changed, so it is cheap to call
    /// at every publish.
    /// Use iPhone and iPad controllers as this host applies it: the Mac's switch, or a test host's SILL_TEST_PADS.
    private var padsOn: Bool { pads.testSwitch ?? target.deviceControllers }

    /// What PadHub knows (docs/game-controller-plan.md §7.3): the switch, the lock, and each connected session's name,
    /// pairing, key and hello. Pushed at the same moments as files' context, and at each lock change.
    private func pushPadContext() {
        pads.update(on: target.deviceControllers, lock: lockReading)
        var peers: [ObjectIdentifier: (GamepadHostPolicy.Peer, NWConnection)] = [:]
        for (id, connection) in connections {
            let paired = sessionPaired(id)
            peers[id] = (GamepadHostPolicy.Peer(name: deviceName(connection), paired: paired,
                                                key: paired ? routes[id]?.fingerprint?.base64EncodedString() : nil,
                                                takes: padTakers.contains(id)), connection)
        }
        pads.update(peers: peers)
        pushNativeTouch()
    }

    // MARK: Native touch (kind 57, NativeTouchHub; NativeTouchPolicy's rules)

    /// What NativeTouchHub knows: the switch, the Mac, the sessions, and the display shown. Pushed at the controllers' moments,
    /// as the source changes and as a finger lands. Where it is not offered (NativeTouchPolicy.offered: its switch, this Mac's macOS, this version of Sill),
    /// nothing.
    private func pushNativeTouch() {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        let on = nativeTouch.testHook != nil
            || (isSillApp && NativeTouchPolicy.offered(on: target.nativeTouch, macOS: (v.majorVersion, v.minorVersion), entitled: nativeTouch.canMake))
        guard on || nativeTouchSaid != nil else { return }
        // A lock, an unlock, another user: the touches were taken back, so what lifts after it is no tap of ours.
        if lockReading != nativeTouchLock || lockReading == .offConsole {
            titleBarLetsGo()
            staleFingers.formUnion(touching.keys)
            touching = [:]
        }
        nativeTouchLock = lockReading
        nativeTouch.update(NativeTouchPolicy.Mac(on: on, macOS: synthetic ? NativeTouchPolicy.macOS : (v.majorVersion, v.minorVersion),
                                                 entitled: nativeTouch.canMake, accessibility: synthetic || AXIsProcessTrusted(),
                                                 lock: lockReading, lockRead: lockGate.established, dark: status.snapshot.privacyDark))
        nativeTouch.keep(Set(connections.keys))
        nativeTouch.update(shown: active != .none && !placeholderStreams, target: on ? nativeTouchTarget() : nil)
        if on, nativeTouchSaid == nil { nativeTouchSaid = NativeTouch.not }
        if !on { titleBarLetsGo(); nativeTouchSaid = nil; nativeTouchAsking = []; broadcastList() }
    }

    /// The streamed source's rectangle, as for every input; a test host's is its test pattern's.
    private func nativeTouchRect() -> CGRect? { nativeTouch.testHook != nil ? Self.testPatternRect : currentSourceRect() }

    /// The display that rectangle is on: the Desktop's stop, or the one a window's middle is on (Sill's own for a staged one).
    private func nativeTouchTarget() -> NativeTouchPolicy.Target? {
        guard active != .none, let rect = nativeTouchRect(), !rect.isNull else { return nil }
        if nativeTouch.testHook != nil {
            return NativeTouchPolicy.Target(displayID: 1, uuid: "00000000-0000-0000-0000-000000000001", bounds: Self.testPatternRect)
        }
        var display = active == .desktop ? desktopStreamDisplay ?? 0 : 0
        if display == 0 {
            var count: UInt32 = 0
            guard CGGetDisplaysWithPoint(CGPoint(x: rect.midX, y: rect.midY), 1, &display, &count) == .success, count == 1 else { return nil }
        }
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(display).map({ CFUUIDCreateString(nil, $0.takeRetainedValue()) as String }) else { return nil }
        let mm = CGDisplayScreenSize(display), mode = CGDisplayCopyDisplayMode(display)
        let pixels = mode.map { CGSize(width: $0.pixelWidth, height: $0.pixelHeight) } ?? .zero
        let own = [headlessDisplay, stage.display].compactMap { $0 }.first { $0.displayID == display }
        return NativeTouchPolicy.Target(displayID: display, uuid: uuid, bounds: CGDisplayBounds(display), rotation: CGDisplayRotation(display),
                                        pixels: pixels, backing: own.map { CGSize(width: $0.backing.wide, height: $0.backing.high) } ?? pixels,
                                        widthMM: Double(mm.width), heightMM: Double(mm.height))
    }

    /// Whether another app's window lies over the streamed one where `event` lands. On the stage and in the Mac's full screen
    /// nothing of another app stays in front (raiseIfInteracting).
    private func anotherAppCovers(_ event: InputEvent) -> Bool {
        guard case .window(let id) = active, !(virtualDisplay && stage.isStaged), asItIs == nil,
              let point = injectorProbePoint(event), let cover = Self.topmostWindow(at: point), cover.id != id else { return false }
        return cover.pid != catalog.window(id: id)?.owningApplication?.processID
    }

    /// A device's fingers (kind 57), from a paired device alone: a touchscreen reaches further than a posted click. A finger
    /// that lands goes by kind 8's rules as the press it amounts to: it wakes a display that reads asleep and does no more, it
    /// closes a view a gesture opened, and it brings the window streamed forward. Where another app's window lies over it there,
    /// or it is on its way from another Space, this touch only brings it: a touchscreen's touches land on whatever is in front.
    private func tookTouches(_ frame: TouchFrame, from connection: NWConnection, reading: LockPolicy.Reading) {
        let id = ObjectIdentifier(connection)
        guard nativeTouchSaid != nil, synthetic || sessionPaired(id) else { LostInputs.count(.touchRefused, from: id); return }
        if let on = frame.on {
            if !on { titleBarLetsGo(id) }
            if on ? nativeTouchAsking.insert(id).inserted : nativeTouchAsking.remove(id) != nil {
                print(NativeTouchPolicy.asks(on, device: deviceName(id: id)))
            }
            nativeTouch.asks(on, id)
        }
        guard let fingers = frame.touches else { return }
        let now = CFAbsoluteTimeGetCurrent()
        let first = fingers.first { $0.end == nil }
        defer { if first == nil { staleFingers.remove(id) } }
        if titleBarTouches[id]?.stroke != nil, titleBarTook(fingers, from: id, at: now, connection, reading: reading) { return }
        var top: (choice: NativeTouchTitleBar.Choice, at: CGPoint)?      // a finger alone, which may have landed at a window's top
        if let f = first, touching[id] == nil {
            touching[id] = (now, f.x, f.y, fingers.count == 1)
            let press = InputEvent.pointer(.leftDown, x: f.x, y: f.y)
            let waking = displayWake.pass(press, from: id, at: now, asleep: { pressLandsAsleep(press) }).waking
            deviceActive(waking ? .wakingPress : .message(.input, press), connection, reading: reading)
            if waking {
                Stats.shared.bump(DisplayWake.heldKey)
                nativeTouch.bar(id)
            } else {
                pushNativeTouch()       // where the display is now, and whether it is dark
                gestureChords.input(Self.gestureInput(press))
                let covered = !synthetic && anotherAppCovers(press)
                if !synthetic { raiseIfInteracting(press, from: id) }
                nativeLift += 1         // a move still waiting for an earlier lift is not made under this finger
                let choice = titleBarChoice()
                let away = covered || landsElsewhere()
                if !away, fingers.count == 1, !lockReading.locked, !staleFingers.contains(id), let rect = nativeTouchRect(), !rect.isNull {
                    top = (choice, InputLanding.point(x: f.x, y: f.y, in: rect, displayScale: streamDisplayScale))
                    // As a click it waits for a window on its way forward, as Direct Touch's does (`deliver`).
                    if choice.way == .click, titleBarLanded(choice, at: top?.at ?? .zero, from: id, stroke: TitleBarStroke(f, at: now)) { return }
                }
                if away || !heldInput.isEmpty || now < holdUntil {
                    if landsElsewhere() {
                        LostInputs.count(.away, from: id)
                    } else {
                        Stats.shared.bump("in.away")
                        LostInputs.count(covered ? .touchCovered : .touchHeld, from: id)
                    }
                    nativeTouch.bar(id)
                    top = nil
                    titleBarTouches[id] = nil
                }
            }
        } else if let f = first {
            if fingers.count > 1 { touching[id]?.one = false }
            deviceActive(.message(.input, .pointer(.move, x: f.x, y: f.y)), connection, reading: reading)
        } else if let was = touching.removeValue(forKey: id) {
            let last = fingers.first
            _ = displayWake.pass(.pointer(.leftUp, x: last?.x ?? was.x, y: last?.y ?? was.y), from: id, at: now, asleep: { false })
            pointerFollowsFinger(x: last?.x ?? was.x, y: last?.y ?? was.y, from: id)        // a moment later
            let tap = last?.end == TouchFrame.Finger.up && was.one && now - was.at < 0.5 && hypot((last?.x ?? was.x) - was.x, (last?.y ?? was.y) - was.y) < 0.02
            let title = titleBarTouches.removeValue(forKey: id)
            defer { titleBarLeft(title, was: tap ? .tap : .touch, lifted: was.one && last?.end == TouchFrame.Finger.up, from: id) }
            // A tap, for Keyboard for Text Fields, which asks where a device clicked.
            if tap, let last, let rect = nativeTouchRect() {
                for action in [PointerAction.leftDown, .leftUp] { textFocusInput(.pointer(action, x: last.x, y: last.y), in: rect, from: id) }
                desktopInputMayActivate(.pointer(.leftDown, x: last.x, y: last.y))
            }
        }
        nativeTouch.took(fingers, from: id, in: nativeTouchRect() ?? .null)
        // Looked up once the finger is on its way: a touch waits for nothing.
        if let top, top.choice.way == .touch { _ = titleBarLanded(top.choice, at: top.at, from: id, stroke: nil) }
    }

    // MARK: A finger at a window's top (NativeTouchTitleBar; docs/steps/2026-12-26-native-touch-ghost.md)

    /// The hidden choices now, said in the log when they change.
    private func titleBarChoice() -> NativeTouchTitleBar.Choice {
        let choice = testTitleBar ?? NativeTouchSettings.titleBar
        if choice != titleBarSaid { titleBarSaid = choice; print(choice.line) }
        return choice
    }

    /// Notes a finger that landed alone at the top of the window under it; whether it goes as a click. On one of the window's
    /// own buttons it never does. A test host's window is its test pattern.
    private func titleBarLanded(_ choice: NativeTouchTitleBar.Choice, at place: CGPoint, from id: ObjectIdentifier, stroke: TitleBarStroke?) -> Bool {
        guard let window = synthetic ? .init(id: 1, pid: 0, app: "Test App", frame: Self.testPatternRect) : Self.topmostWindow(at: place),
              let depth = NativeTouchTitleBar.depth(place, in: window.frame, points: choice.points) else { return false }
        let on = choice.way == .touch ? .nothing : NativeTouchTitleBar.on(place, in: window.frame) { synthetic ? testTitleLights : WindowLights.read(window, at: place) }
        let clicks = NativeTouchTitleBar.clicks(choice.way, on: on)
        titleBarTouches[id] = TitleBarTouch(window: window, depth: depth, place: place, choice: choice, on: on,
                                            mouseHeld: !synthetic && CGEventSource.buttonState(.hidSystemState, button: .left), stroke: clicks ? stroke : nil)
        return clicks
    }

    /// The next message of a finger that goes as a click (`Way.click`). False where the fingers go on as touches, or are
    /// barred, which the rest of `tookTouches` then sees to.
    private func titleBarTook(_ fingers: [TouchFrame.Finger], from id: ObjectIdentifier, at now: CFAbsoluteTime, _ connection: NWConnection,
                              reading: LockPolicy.Reading) -> Bool {
        guard var title = titleBarTouches[id], var stroke = title.stroke else { return false }
        guard let rect = nativeTouchRect(), !rect.isNull else { titleBarLetsGo(id); return false }
        let panel = viewports[id].map { CGSize(width: $0.width, height: $0.height) }
        let (events, next) = stroke.took(fingers, at: now, picture: rect.size, slop: TitleBarStroke.slopOnMac(picture: rect.size, panel: panel))
        title.stroke = stroke
        titleBarTouches[id] = title
        let about = "\(NativeTouchTitleBar.whole(title.depth)) pt under \(title.window.app)'s top"
        if !events.isEmpty { pointer.inputArrived(from: id, movesPointer: true) }      // its device moves the pointer, as with kind 8
        for event in events {
            deliver(event, in: rect, from: id)
            textFocusInput(event, in: rect, from: id)
            desktopInputMayActivate(event)
        }
        switch next {
        case .goesOn:
            if let f = fingers.first(where: { $0.end == nil }) { deviceActive(.message(.input, .pointer(.move, x: f.x, y: f.y)), connection, reading: reading) }
            return true
        case .over(let was):
            titleBarTouches[id] = nil
            touching[id] = nil
            nativeLift += 1
            let last = fingers.first
            _ = displayWake.pass(.pointer(.leftUp, x: last?.x ?? 0, y: last?.y ?? 0), from: id, at: now, asleep: { false })
            if let was {
                Stats.shared.bump("touch.titleClick")
                print(NativeTouchTitleBar.went(was, depth: title.depth, app: title.window.app, on: title.on))
            } else {
                Stats.shared.bump("touch.titleNone")        // the device took it back, or no longer names it: nothing was clicked
            }
            titleBarLeft(title, was: was ?? .touch, lifted: was != nil, from: id)
            return true
        case .touches, .barred:
            titleBarTouches[id] = nil
            touching[id]?.one = false
            if next == .barred {
                nativeTouch.bar(id)
                Stats.shared.bump("touch.titleClick")
                print("Native Touch: a finger \(about) went as a drag, which a second finger ended.")
            }
            return false
        }
    }

    /// Whatever ends a finger that goes as a click under it: a drag's button up, and the finger none until it has left.
    /// `only`: one device's; nil: every one's.
    private func titleBarLetsGo(_ only: ObjectIdentifier? = nil) {
        for id in Array(titleBarTouches.keys) where only == nil || only == id {
            guard var title = titleBarTouches.removeValue(forKey: id), title.stroke != nil else { continue }
            for event in title.stroke?.letGo() ?? [] { deliver(event, in: .null, from: id) }
            touching[id]?.one = false
            nativeTouch.bar(id)
        }
        if only == nil || ghostOwed?.device == only { ghostOwed = nil }
    }

    /// A touch is over (`title`: it had landed at a window's top): `NativeTouchTitleBar.after` later, one line of what macOS
    /// says then, for a later build that is to see a window drag with no finger by itself; and the cure, if one is chosen,
    /// once no finger is down.
    private func titleBarLeft(_ title: TitleBarTouch?, was: NativeTouchTitleBar.Was, lifted: Bool, from id: ObjectIdentifier) {
        let said = lifted ? title : nil
        if let said, was == .tap, said.choice.cure != .off { ghostOwed = (said, id) }
        guard said != nil || ghostOwed != nil else { return }
        let lift = nativeLift
        Task { @MainActor [weak self] in
            let before = said.flatMap { self?.frame(of: $0.window) }      // the lift itself is on its way first
            try? await Task.sleep(nanoseconds: UInt64(NativeTouchTitleBar.after * 1_000_000_000))
            guard let self else { return }
            if let said {
                print(NativeTouchTitleBar.line(was, depth: said.depth, app: said.window.app, on: said.on, buttons: self.buttonsDown(), before: before, now: self.frame(of: said.window)))
            }
            guard let owed = self.ghostOwed, self.nativeLift == lift, self.touching.isEmpty else { return }      // the next lift does it
            self.ghostOwed = nil
            await self.cureGhost(owed.touch, from: owed.device)
        }
    }

    /// `window`'s frame now, or nil where it is on no screen. A test host's is its test pattern's.
    private func frame(of window: NativeTouchTitleBar.Window) -> CGRect? {
        if synthetic { return window.frame }
        guard let info = (CGWindowListCopyWindowInfo([.optionIncludingWindow], window.id) as? [[String: Any]])?.first,
              info[kCGWindowIsOnscreen as String] as? Bool == true, let b = info[kCGWindowBounds as String] as? NSDictionary else { return nil }
        return CGRect(dictionaryRepresentation: b as CFDictionary)
    }

    /// The mouse buttons macOS says are down, read three ways, none of which asks for a permission. A test host reads nothing.
    private func buttonsDown() -> NativeTouchTitleBar.Buttons {
        guard !synthetic else { return .init() }
        func down(_ state: CGEventSourceStateID) -> Set<Int> {
            Set([CGMouseButton.left, .right, .center].filter { CGEventSource.buttonState(state, button: $0) }.map { Int($0.rawValue) })
        }
        let mask = NSEvent.pressedMouseButtons
        return .init(session: down(.combinedSessionState), hid: down(.hidSystemState), appKit: Set((0..<8).filter { mask & (1 << $0) != 0 }))
    }

    /// The hidden choice SillNativeTouchGhostCure, after a tap at a window's top that went as a touch, whether macOS began a
    /// window drag or not: nothing yet tells. Never while this Mac is locked, or a button is held.
    private func cureGhost(_ title: TitleBarTouch, from id: ObjectIdentifier) async {
        let about = "\(NativeTouchTitleBar.whole(title.depth)) pt under \(title.window.app)'s top"
        func not(_ why: String) {
            Stats.shared.bump("touch.ghostNot")
            print("Native Touch: nothing done after the tap \(about): \(why).")
        }
        guard !lockReading.locked else { return not("this Mac is locked") }
        guard !title.mouseHeld else { return not("a mouse button was held at the Mac") }
        guard heldInput.isEmpty, CFAbsoluteTimeGetCurrent() >= holdUntil, !injector.isUpOfSomethingDown(.pointer(.leftUp, x: 0, y: 0)) else { return not("a device's input is under way") }
        switch title.choice.cure {
        case .off: return
        case .click:
            var display = Self.testPatternRect
            let spot: NativeTouchTitleBar.Spot
            if synthetic {
                spot = NativeTouchTitleBar.spot(bar: CGRect(x: 0, y: 0, width: 1512, height: 33), menus: [CGRect(x: 10, y: 0, width: 338, height: 33)], notch: nil, menuOpen: false)
            } else {
                var on: CGDirectDisplayID = 0, count: UInt32 = 0
                guard CGGetDisplaysWithPoint(title.place, 1, &on, &count) == .success, count == 1 else { return not("the tap was on no display") }
                guard let front = Self.activePID(trustAppKit: appKitLoop) else { return not("no app is in front") }
                display = CGDisplayBounds(on)
                spot = await EmptyMenuBar.find(on: display, notch: EmptyMenuBar.notch(on: display), front: front)
            }
            // The look at the menu bar took a moment: what came meanwhile comes first.
            guard touching.isEmpty else { if ghostOwed == nil { ghostOwed = (title, id) }; return }
            guard !lockReading.locked, connections[id] != nil else { return not("this Mac is locked, or the device left") }
            guard case .at(let p) = spot else {
                if case .none(let why) = spot { not("no empty place in the menu bar is sure (\(why))") }
                return
            }
            let pointerWas = synthetic ? nil : CGEvent(source: nil)?.location
            let x = Double((p.x - display.minX) / display.width), y = Double((p.y - display.minY) / display.height)
            pointer.inputArrived(from: id, movesPointer: true)
            for action in [PointerAction.leftDown, .leftUp] { injector.apply(.pointer(action, x: x, y: y), in: display, from: id) }
            Stats.shared.bump("touch.ghostClick")
            print("Native Touch: a click in the menu bar at \(Int(p.x)),\(Int(p.y)) after the tap \(about).")
            guard let pointerWas else { return }
            try? await Task.sleep(nanoseconds: UInt64(NativeTouchTitleBar.pause * 1_000_000_000))
            guard touching.isEmpty else { return }
            pointer.sillMoved()
            CGWarpMouseCursorPosition(pointerWas)
        case .activate:
            if synthetic {
                Stats.shared.bump("touch.ghostActivate")
                print("Test touch: would make Finder active, then \(title.window.app) again")
                return
            }
            let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && !$0.isTerminated && !$0.isHidden }
            let finder = apps.first { $0.bundleIdentifier == "com.apple.finder" }?.processIdentifier
            guard let other = NativeTouchTitleBar.other(than: title.window.pid, finder: finder, running: apps.map(\.processIdentifier)) else { return not("no other app is open") }
            guard activate(pid: other) else { return not("the other app does not answer") }
            try? await Task.sleep(nanoseconds: UInt64(NativeTouchTitleBar.pause * 1_000_000_000))
            _ = activate(pid: title.window.pid)
            Stats.shared.bump("touch.ghostActivate")
            print("Native Touch: \(apps.first { $0.processIdentifier == other }?.localizedName ?? "another app") made active and \(title.window.app) again after the tap \(about).")
        }
    }

    /// Whether, and how, the Mac's pointer goes where the last finger lifted. A touchscreen's touches leave the pointer where
    /// it was, and an app that reads the pointer once the touch is over finds it on whatever display it was left on (Noah,
    /// 2026-12-25, a card game on the Virtual Desktop: "pick up a card and decide not to use it, the arrow goes to the right
    /// side"). Three builds that moved it (a posted move at the landing and the lift, then 0.3 s after the lift) went with
    /// taps that no longer clicked in apps that take no touches themselves ("scrolling works in Claude but I cant click on
    /// anything"), and whether the move was the cause is NOT known. So it is a hidden choice, read at every lift and so
    /// changed while Sill runs (NativeTouchSettings.pointerFollow): off, the default, is the first build that worked
    /// (17:52 that day: nothing of the pointer is touched); warp moves it with no input event; move posts a plain move
    /// `NativeTouchPolicy.pointerAfterLift` after the lift. Never a test host's pointer, nor while locked or off console.
    private func pointerFollowsFinger(x: Double, y: Double, from id: ObjectIdentifier) {
        nativeLift += 1
        let mode = NativeTouchSettings.pointerFollow
        if mode != nativeTouchPointerSaid {
            nativeTouchPointerSaid = mode
            print("Native Touch: the pointer after a touch: \(mode.rawValue).")
        }
        guard mode != .off, !synthetic, !lockReading.locked, let rect = nativeTouchRect(), !rect.isNull, rect.width > 0, rect.height > 0 else { return }
        switch mode {
        case .off: return
        case .warp:
            pointer.sillMoved()
            CGWarpMouseCursorPosition(CGPoint(x: rect.minX + CGFloat(InputLanding.unit(x)) * rect.width, y: rect.minY + CGFloat(InputLanding.unit(y)) * rect.height))
        case .move:
            let lift = nativeLift
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(NativeTouchPolicy.pointerAfterLift * 1_000_000_000))
                guard let self, self.nativeLift == lift, self.touching[id] == nil, let rect = self.nativeTouchRect(), !rect.isNull else { return }
                self.deliver(.pointer(.move, x: x, y: y), in: rect, from: id)
            }
        }
    }

    private func pushFilesContext() {
        pushPadContext()         // the same moments: a session's name, pairing and hello, the trust list (PadHub)
        var c = FileHub.Context()
        c.share = filesIdentity && target.shareFiles
        c.gives = c.share && filesGives
        c.folder = filesTestFolder ?? Self.filesFolder(target)
        c.place = filesTestFolder == nil && target.filesFolder == nil ? FilesCopy.defaultPlace : c.folder.lastPathComponent
        c.mac = macName
        c.sync = filesIdentity && syncOn
        c.syncPlaces = syncTestFolder.map(FolderSync.Places.test) ?? .standard
        for (id, connection) in connections {
            c.peers[id] = FileHub.Peer(name: deviceName(connection), paired: sessionPaired(id), takesFiles: filesTakers.contains(id),
                                       away: routes[id]?.isRemote == true, linkBehind: linkReports[id] != nil,
                                       takesSync: syncTakers.contains(id), takesFolders: syncFolderTakers.contains(id) && !syncTestFlat,
                                       key: FolderSync.key(fingerprint: routes[id]?.fingerprint))
        }
        publishFileTargets(share: c.share)
        guard c != filesContext else { return }
        filesContext = c
        files.update(c)
    }

    /// Sill's menu's Send Files to ‹device›… (FilesMenu.targets): the connected devices, in the card's order, that
    /// the Mac would offer files to now, published in the snapshot when they change.
    private func publishFileTargets(share: Bool) {
        let connected = status.snapshot.devices.filter { connections[$0.id] != nil }
        let devices = connected.map { d in
            FilesMenu.Device(name: d.name ?? d.endpoint, helloFiles: filesTakers.contains(d.id) ? FilePolicy.deviceTakes : nil,
                             paired: sessionPaired(d.id))
        }
        let targets = FilesMenu.targets(shareFiles: share, locked: lockReading.locked, devices: devices).compactMap { i in
            routes[connected[i].id]?.fingerprint.map { HostStatusSnapshot.FileTarget(id: connected[i].id, key: $0, name: devices[i].name) }
        }
        if status.snapshot.fileTargets != targets { status.update { $0.fileTargets = targets } }
    }

    /// Sill's menu: the files the Mac's person chose in the Open panel, to `target`'s device (FileHub offers them as
    /// FilePolicy.macOffers allows; the device asks its person unless they turned that off), on whichever connection is
    /// that device's now (FilesMenu.route). A device with none any more: the menu's card and a line say so.
    package func sendFiles(_ urls: [URL], to target: HostStatusSnapshot.FileTarget) {
        guard !urls.isEmpty else { return }
        let made = status.snapshot.devices.filter { connections[$0.id] != nil }.map { (id: $0.id, key: routes[$0.id]?.fingerprint) }
        guard let id = FilesMenu.route(to: target.id, key: target.key, connections: made), let connection = connections[id] else {
            print(FilesCopy.notOfferedLine(FileReason.lost.rawValue, device: target.name))
            fileTransferChanged(target.id, FilesMenu.Transfer(way: .toDevice, device: target.name, names: urls.map { FileNames.clean($0.lastPathComponent) },
                                                              total: 0, state: .stopped(FileReason.lost.rawValue, byPeer: false)))
            return
        }
        files.send(urls, to: connection)
    }

    /// Sill.app's Open panel for device `id`'s pick closed: the files chosen (none: nothing chosen). A pick closed
    /// meanwhile by FileHub (its time, the device, the lock) takes nothing.
    package func answerFilesPick(device id: ObjectIdentifier, transfer: UInt32, urls: [URL]) {
        filesPickOver(id, transfer)
        guard let connection = connections[id] else { return }
        files.pickEnded(connection, transfer: transfer, urls: urls)
    }

    /// Sill.app's Open panel for device `id`'s pick could be seen by nobody (PickPanel's `refuse`: this Mac's screen dark,
    /// the panel in no picture): the device is told at once, in words a device from before `dark` shows as they are.
    package func refuseFilesPick(device id: ObjectIdentifier, transfer: UInt32) {
        filesPickOver(id, transfer)
        guard let connection = connections[id] else { return }
        files.pickEnded(connection, transfer: transfer, urls: nil, reason: .dark,
                        message: FilesCopy.wireLine(.dark, mac: macName))
    }

    /// What the devices are shown now, for a pick's panel (PickPanel.place).
    private var filesPickView: PickPanel.View {
        let stops = catalog.desktopCandidates.filter { $0.id != 0 }
        var view = PickPanel.View(stream: .nothing, stops: stops.map(\.id), dark: status.snapshot.privacyDark)
        switch active {
        case .none:
            break
        case .desktop:
            view.stream = .desktop
            view.desktop = placeholderStreams ? nil : desktopStreamDisplay
        case .window(let id):
            view.stream = .window
            // A window on Sill's own display (Virtual Display) is on none a panel could go to.
            if !(virtualDisplay && stage.isStaged), let frame = Self.liveBounds(of: id) {
                view.window = PickPanel.display(of: frame, among: stops.map { (id: $0.id, frame: $0.frame) })
            }
        }
        return view
    }

    /// Sill.app's Open panel for device `id`'s pick is up, its window `number`, on `display` (PickPanel.place's `picture`): the
    /// Desktop of that display streams with the panel in it, by one restart of its capture, in place of a window or of
    /// nothing until the pick is over (`filesPickOver`). `display` nil, or a Desktop that cannot show it: the panel stays on
    /// this Mac's own screen. The device is told where to look. False when nobody could see it (this Mac's screen dark): the
    /// device has its answer, and the panel must close.
    package func showFilesPick(device id: ObjectIdentifier, transfer: UInt32, window number: Int, display: UInt32?) async -> Bool {
        guard let display else { return leaveFilesPick(id, transfer, .noDisplay) }
        var window: SCWindow?
        if !synthetic {
            window = await catalog.ownWindow(CGWindowID(max(0, number)))
            guard filesPickIs(id, transfer) else { return true }
            guard window != nil else { return leaveFilesPick(id, transfer, .notListed) }
        }
        await settleSwitch()
        guard filesPickIs(id, transfer), let connection = connections[id] else { return true }
        var show = PickShow(device: id, transfer: transfer, window: window, on: display)
        if active == .desktop {
            // Stepped to another display while the panel came up: the restart below takes the panel there (`pickPanelFollows`).
            pickShow = show
        } else {
            guard let stop = catalog.desktopCandidates.first(where: { $0.id == display }) else { return leaveFilesPick(id, transfer, .noDisplay) }
            show.back = active
            if catalog.desktopDisplayUUID != stop.uuid { show.stop = (stop.uuid, catalog.desktopDisplayUUID) }
            pickShow = show
            if show.stop != nil { catalog.chooseDesktopDisplay(stop.uuid) }
            desktopAsker = id
        }
        let back = show.back.map(sourceName)
        await select(.desktop, why: .openPanel(device: deviceName(connection)))
        guard filesPickIs(id, transfer) else { return true }     // over meanwhile: `filesPickOver` puts back what streamed
        guard active == .desktop, !placeholderStreams else {
            endPickShow(id, transfer, failed: true)
            return leaveFilesPick(id, transfer, .noDesktop)
        }
        print(PickPanel.line(device: deviceName(connection), display: desktopStreamDisplay.map(displayWords) ?? "the Desktop", back: back))
        files.pickShown(connection, transfer: transfer, inPicture: true)
        darken.stepped()        // Sill came to the front: the pointer's hide over the black is made again (rule 15)
        return true
    }

    private func filesPickIs(_ id: ObjectIdentifier, _ transfer: UInt32) -> Bool {
        filesPickNow.map { $0.device == id && $0.transfer == transfer } ?? false
    }

    /// A switch under way is waited for (5 s at most).
    private func settleSwitch() async {
        for _ in 0..<100 where switching { try? await Task.sleep(for: .milliseconds(50)) }
    }

    /// The panel is in no picture: on this Mac's own screen the device is told to choose there; on a dark one, that nobody can.
    private func leaveFilesPick(_ id: ObjectIdentifier, _ transfer: UInt32, _ why: PickPanel.Why) -> Bool {
        guard filesPickIs(id, transfer), let connection = connections[id] else { return true }
        let place = PickPanel.left(dark: status.snapshot.privacyDark)
        print(PickPanel.leftLine(device: deviceName(connection), why: why, dark: place == .refuse))
        guard place != .refuse else {
            refuseFilesPick(device: id, transfer: transfer)
            return false
        }
        files.pickShown(connection, transfer: transfer, inPicture: false)
        return true
    }

    /// "display 2 of 3 (DELL P2219H)", for the log.
    private func displayWords(_ id: UInt32) -> String {
        guard let d = catalog.desktopCandidates.first(where: { $0.id == id }), let n = DesktopDisplays.number(of: id, in: catalog.desktopCandidates)
        else { return "display \(id)" }
        return "display \(n) of \(catalog.desktopCandidates.count) (\(Self.displayName(d)))"
    }

    /// The Desktop's capture is built on a display with a pick's panel in it: the panel goes there, or stays.
    private func pickPanelFollows() {
        guard let show = pickShow, let display = desktopStreamDisplay else { return }
        if show.on != display {
            pickShow?.on = display
            print(PickPanel.movedLine(display: displayWords(display)))
        }
        onFilesPickMoved?(show.device, show.transfer, display)
    }

    /// The pick is over, however it ended.
    private func filesPickOver(_ id: ObjectIdentifier, _ transfer: UInt32) {
        guard filesPickIs(id, transfer) else { return }
        filesPickNow = nil
        endPickShow(id, transfer)
    }

    /// The panel is out of the picture: what streamed before it comes back, unless a device picked something else meanwhile
    /// (`failed`: also when the Desktop did not start and nothing streams), and then the Desktop's stop a device had chosen.
    /// With the Desktop streaming already nothing restarts: a window that has closed shows nothing, and the next capture takes
    /// in none of Sill's.
    private func endPickShow(_ id: ObjectIdentifier, _ transfer: UInt32, failed: Bool = false) {
        guard let show = pickShow, show.device == id, show.transfer == transfer else { return }
        pickShow = nil
        guard show.back != nil || show.stop != nil else { return }
        Task { @MainActor in
            await self.settleSwitch()
            guard !self.shuttingDown, self.pickShow == nil else { return }
            if let back = show.back, self.active == .desktop || (failed && self.active == .none), self.catalog.clientCount > 0 {
                await self.select(back, why: .openPanelClosed)
            }
            if let stop = show.stop, self.catalog.desktopDisplayUUID == stop.set { self.catalog.chooseDesktopDisplay(stop.before) }
        }
    }

    /// Sill's menu's Stop Transfer: the transfer with device `id` one way stops, the device told (`cancelled`).
    package func stopFiles(device id: ObjectIdentifier, toDevice: Bool) {
        files.stop(connection: id, toDevice: toDevice, .cancelled)
    }

    /// A transfer's change (FileHub.onTransfer) in the snapshot, in place of that session's earlier one the same way;
    /// its end goes from the snapshot after FilesMenu.endShownFor unless another took its place meanwhile.
    private func fileTransferChanged(_ id: ObjectIdentifier, _ t: FilesMenu.Transfer) {
        let entry = HostStatusSnapshot.FileActivity(id: id, transfer: t)
        status.update { s in
            if let k = s.fileActivity.firstIndex(where: { $0.id == id && $0.transfer.way == t.way }) { s.fileActivity[k] = entry }
            else { s.fileActivity.append(entry) }
        }
        guard t.isOver else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + FilesMenu.endShownFor) { [weak self] in
            Task { @MainActor in
                guard let self, self.status.snapshot.fileActivity.contains(entry) else { return }
                self.status.update { $0.fileActivity.removeAll { $0 == entry } }
            }
        }
    }

    /// A device's hello takes files from the Mac: FileHub may offer it files. TEST ONLY (SILL_TEST_FILES_OFFER, a test
    /// host): its files offered on cue, as Sill's menu would.
    private func filesHello(_ id: ObjectIdentifier) {
        guard connections[id] != nil else { return }
        filesTakers.insert(id)
        pushFilesContext()
        guard let cue = filesTestOffer else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + cue.seconds) { [weak self] in
            guard let self, self.connections[id] != nil, let key = self.routes[id]?.fingerprint else { return }
            self.sendFiles(cue.urls, to: .init(id: id, key: key, name: self.deviceName(id: id)))          // the menu's own way in
        }
    }

    /// A device's pick (its Get Files from ‹Mac›…), which FileHub took: Sill.app shows its Open panel (`onFilesPick`); a test
    /// host has none and answers it itself (`testPick`); any other host answers nothing chosen.
    private func filesPicked(_ connection: NWConnection, transfer: UInt32) {
        let id = ObjectIdentifier(connection)
        filesPickNow = (id, transfer)
        if let urls = filesTestPick {
            testPick(id, transfer, urls)
        } else if let show = onFilesPick {
            show(id, deviceName(connection), transfer, filesPickView)
        } else {
            answerFilesPick(device: id, transfer: transfer, urls: [])
        }
    }

    /// TEST ONLY (SILL_TEST_FILES_PICK on a test host): a pick as Sill.app's Open panel has it, with no panel. One line says
    /// where the panel would be (PickPanel.place, of what streams, or as though SILL_TEST_FILES_PICK_VIEW did). Answered with
    /// the test's files at once; with SILL_TEST_FILES_PICK_WAIT after its seconds, the Desktop shown meanwhile and the device
    /// told, by the calls the app makes.
    private func testPick(_ id: ObjectIdentifier, _ transfer: UInt32, _ urls: [URL]) {
        let real = filesPickView
        let view = filesTestPickView.flatMap { PickPanel.testView($0, stops: real.stops) } ?? real
        let place = PickPanel.place(view)
        switch place {
        case .picture(let display, let shows):
            print("Test files: the Open panel would be on \(displayWords(display)), in the devices' picture\(shows ? ", its Desktop shown for the pick" : "")")
        case .mac: print("Test files: the Open panel would be on this Mac's own screen alone")
        case .refuse: print("Test files: the Open panel would not open: nobody could see it")
        }
        guard let wait = filesTestPickWait else {
            answerFilesPick(device: id, transfer: transfer, urls: urls)
            return
        }
        Task { @MainActor in
            switch place {
            case .refuse:
                self.refuseFilesPick(device: id, transfer: transfer)
                return
            case .mac: guard await self.showFilesPick(device: id, transfer: transfer, window: 0, display: nil) else { return }
            case .picture(let display, _): guard await self.showFilesPick(device: id, transfer: transfer, window: 0, display: display) else { return }
            }
            guard wait < .infinity else { return }
            try? await Task.sleep(for: .seconds(wait))
            guard self.filesPickIs(id, transfer) else { return }
            self.answerFilesPick(device: id, transfer: transfer, urls: urls)
        }
    }

    /// Where files from devices are kept: the folder chosen, else Downloads › Sill.
    package static func filesFolder(_ config: HostConfig) -> URL {
        config.filesFolder.map { URL(fileURLWithPath: $0, isDirectory: true) } ?? FileStore.defaultDestination
    }

    /// Whether connection `id`'s key is on this Mac's trust list now, as the status snapshot lists it
    /// (RemoteAccess publishes every change of the list, and each change publishes the settings): the
    /// one judgement both of what the connection may set (Direct Wireless, `DeviceSettings.accepted`)
    /// and of what its state says (`sessionPaired`, so the device's panel disables what the Mac would
    /// refuse). A pure function of the route and the snapshot, as `settingsState` is. False at the
    /// plain door (no key), for an unpaired key at a door that lets any device in, on a host without
    /// an identity (no list), and for a route not known.
    /// Kind 51 (UnlockTyping, docs/unlock-biometric-plan.md): a device's password, typed at this Mac's own lock
    /// screen only if, at this moment, its own witnesses read fresh say the screen is locked, the settled reading
    /// says so too and nothing is unlocking (`UnlockTyping.decide`). The device's own view of the lock is the
    /// last window list, 2 s behind an unlock (the settle): typing by itself it could land the field's clearing,
    /// the password and Return in the app in front of a Mac unlocked at the Mac meanwhile. Typed in one go
    /// here, so no message of the device's falls between the decision and the keys. Answered to that device
    /// alone; one line each, never the password, nor how long it is or how long its typing took, which says the same.
    private func handleUnlock(_ message: StreamMessage, from connection: NWConnection) {
        guard message.payload.count <= UnlockTyping.maxPayload,
              let request = Wire.decode(UnlockRequest.self, from: message.payload) else {
            LostInputs.count(.undecodable, from: ObjectIdentifier(connection))
            return
        }
        let id = ObjectIdentifier(connection)
        let key = routes[id]?.fingerprint
        let now = CFAbsoluteTimeGetCurrent()
        let reading = lockGate.reading
        // The switch, the pairing and the password itself first (any device may send this, as often as it likes); then the
        // layout's keys, the lock screen and Caps Lock, looked at only for a request that could be typed.
        let refused = UnlockTyping.refusedFirst(allowed: target.unlockByDevices, paired: sessionPaired(id), password: request.password)
        let typing = refused == nil ? UnlockKeys.typing(request.password, table: injector.layoutTable()) : nil   // typed text's table (LayoutKeys)
        let result = refused ?? UnlockTyping.decide(allowed: target.unlockByDevices,
                                         screenLockedNow: SessionLock.shared.lockScreenUpNow(),
                                         locked: reading == .screenLocked, offConsole: reading == .offConsole,
                                         unlocking: lockGate.unlocking, paired: sessionPaired(id),
                                         password: request.password, lastTypedAt: key.flatMap { unlockTypedAt[$0] }, now: now,
                                         typable: typing != nil, capsLock: !injector.dryRun && UnlockLayout.capsLockOn())
        let device = deviceName(connection)
        if result == .typed, let typing {
            if let key { unlockTypedAt[key] = now }
            // Straight to the injector: input is held only for an app coming forward, which a locked Mac never
            // has, and the decision above holds for this moment, not for a queue's. No wait between the keys: the
            // window server takes them in order from its own queue.
            let sent = injector.typeUnlock(typing, from: id)
            darken.deviceInputAtLockedScreen(device)  // the unlock that follows is the device's (rule 8)
            Stats.shared.bump("unlock.typed")
            print("Unlock from \(device): typed its password at this Mac's lock screen.")
            if injector.testLog {      // a test host alone, whose passwords are the gate's own
                print("Test input: the unlock was \(sent) key events in \(String(format: "%.1f", (CFAbsoluteTimeGetCurrent() - now) * 1000)) ms")
            }
        } else {
            Stats.shared.bump("unlock.refused")
            if UnlockTyping.saysRefusal(lastSaidAt: unlockRefusedAt[id]?[result], now: now) {
                unlockRefusedAt[id, default: [:]][result] = now
                print("Unlock from \(device) refused: \(Self.unlockRefusal(result)); nothing typed.")
            }
        }
        let answer = UnlockAnswer(token: request.token, result: result)
        server.send(StreamMessage(kind: .unlockTyping, timestamp: Date().timeIntervalSince1970, isKeyframe: false,
                                  payload: Wire.encode(answer)), to: connection)
        if result == .typed { followUnlock(token: request.token, connection: connection, typedAt: now, device: device) }
    }

    /// After a typing (UnlockTyping.follow): this Mac's own witnesses, read fresh every followEvery seconds, and the
    /// settled reading say what became of it, to that device alone, once: unlocking as soon as one reads unlocked, still
    /// locked only once stillLockedAfter has passed with every one still locked. macOS may take a while to check a
    /// password; the device says "still locked" on this word, not on its own clock. Ends with its connection.
    private func followUnlock(token: Int, connection: NWConnection, typedAt: CFAbsoluteTime, device: String) {
        let id = ObjectIdentifier(connection)
        Task { @MainActor in
            while true {
                try? await Task.sleep(for: .seconds(UnlockTyping.followEvery))
                let up = await SessionLock.shared.lockScreenUp()        // never a wait on the main thread
                guard self.connections[id] != nil, !self.shuttingDown else { return }
                let elapsed = CFAbsoluteTimeGetCurrent() - typedAt
                guard elapsed < UnlockTyping.followFor else { return }
                let reading = self.lockGate.reading
                guard let follow = UnlockTyping.follow(elapsed: elapsed, screenLockedNow: up,
                                                       locked: reading == .screenLocked, unlocking: self.lockGate.unlocking) else { continue }
                print(follow == .stillLocked
                      ? "Unlock from \(device): this Mac is still locked \(Int(UnlockTyping.stillLockedAfter)) s after the typing."
                      : "Unlock from \(device): this Mac is unlocking (\(String(format: "%.1f", elapsed)) s after the typing).")
                self.server.send(StreamMessage(kind: .unlockTyping, timestamp: Date().timeIntervalSince1970, isKeyframe: false,
                                               payload: Wire.encode(UnlockAnswer(token: token, result: .typed, follow: follow))), to: connection)
                return
            }
        }
    }

    private static func unlockRefusal(_ result: UnlockTyping.Result) -> String {
        switch result {
        case .typed: return "typed"
        case .unlocked: return "this Mac's screen is not locked now"
        case .offConsole: return "another user, or nobody, is on this Mac's screen"
        case .notPaired: return "the device is not paired"
        case .invalid: return "the password is empty, too long or has a control character"
        case .tooSoon: return "under \(Int(UnlockTyping.spacing)) s since the last one"
        case .off: return "Let devices unlock this Mac is off"
        case .untypable: return "a character of it has no key on this Mac's keyboard layout"
        case .capsLock: return "Caps Lock is on"
        }
    }

    private func sessionPaired(_ id: ObjectIdentifier) -> Bool {
        let trusted = status.snapshot.remote?.paired.compactMap { Base64URL.decode($0.id) } ?? []
        return DeviceSettings.paired(key: routes[id]?.fingerprint, trusted: trusted)
    }

    /// The Mac's Virtual Display pane in its order (SettingsPanes.swift, `statusText`), without the
    /// permission lines: permissions are polled, not event-driven, and a missing one still reaches
    /// the device as the fallback reason on the next pick.
    private func virtualDisplayNote(target t: HostConfig, snapshot s: HostStatusSnapshot) -> String? {
        if !appKitLoop { return "Start SillHost with --virtual-display to use it." }
        if s.virtualDisplayAPIMissing, let p = s.virtualDisplayProblem { return "Not available on this version of macOS: \(p)" }
        guard t.virtualDisplay else { return nil }
        if let p = s.virtualDisplayProblem { return "Off for this session: \(p). Turn it off and on to try again." }
        if let f = s.lastStageFailure { return "The last window streamed where it is: \(f)" }
        return nil
    }

    private func settingsMessage(_ state: HostSettingsState) -> StreamMessage {
        StreamMessage(kind: .hostSettings, timestamp: Date().timeIntervalSince1970, isKeyframe: false,
                      payload: Wire.encode(state))
    }

    /// To every device whose catalog went out, its own state, when that differs from the last one
    /// it was sent. Prints nothing, so the CLI's output only changes when a device sends a change.
    private func publishSettings() {
        // The camera follows the trust list (a device removed, or paired during its session) as kind 16 does.
        if let camera { camera.syncPaired(Dictionary(uniqueKeysWithValues: connections.keys.map { ($0, sessionPaired($0)) })) }
        pushFilesContext()       // the trust list and the devices' names, which every publish follows
        // The microphone follows the trust list (a device removed, or paired during its session) as kind 16 does.
        if let microphone { microphone.syncPaired(Dictionary(uniqueKeysWithValues: connections.keys.map { ($0, sessionPaired($0)) })) }
        var messages: [(NWConnection, StreamMessage)] = []
        for (id, connection) in connections {
            let state = settingsState(for: id)
            guard state != lastPublished[id] else { continue }
            lastPublished[id] = state
            messages.append((connection, settingsMessage(state)))
        }
        if !messages.isEmpty { server.send(each: messages) }
    }

    /// "iPad (iPad14,1)" once the device has sent its stats, its address until then.
    private func deviceName(_ connection: NWConnection) -> String {
        status.snapshot.devices.first { $0.id == ObjectIdentifier(connection) }?.name ?? "\(connection.endpoint)"
    }

    /// A device's word for its app icon, in its hello and in each report (DeviceIconWatch): handed on when it is new,
    /// and only from a key on the trust list now, so nobody the Mac's user never paired changes its menu bar.
    private func deviceIconSaid(_ id: ObjectIdentifier, _ name: String?) {
        guard let onDeviceIcon, let key = routes[id]?.fingerprint, remote?.isPaired(key) == true,
              let icon = deviceIcons[id, default: DeviceIconWatch()].said(name, now: ProcessInfo.processInfo.systemUptime) else { return }
        onDeviceIcon(RemoteIdentity.shortName(key), icon)
    }

    /// A paired device's widgets show a few of this Mac's apps: their icons once more, larger (SharpIcons), to it alone. Not
    /// while this Mac is locked, when no icon goes out; the device asks again.
    private func sharpIconsAsked(_ asked: [String]?, by connection: NWConnection) {
        let id = ObjectIdentifier(connection)
        guard connections[id] != nil, appsAndIconsSent.contains(id), !catalog.locked,
              let key = routes[id]?.fingerprint, remote?.isPaired(key) == true else { return }
        let apps = SharpIcons.taken(asked, sent: sharpIconsSent[id] ?? [])
        guard !apps.isEmpty else { return }
        sharpIconsSent[id, default: []].formUnion(apps)
        catalog.renderIcons(of: apps, size: SharpIcons.pixels) { [weak self] rendered in
            guard let self, self.connections[id] != nil else { return }
            let now = Date().timeIntervalSince1970
            for (app, png) in rendered {
                self.server.send(StreamMessage(kind: .appIcon, timestamp: now, isKeyframe: false,
                                               payload: ImageBlob.encodeIcon(bundleID: app, png: png)), to: connection)
            }
        }
    }

    /// A device's report of whether it records the stream (`ClientStats.recording`, #284): its line in the
    /// log when that changes, at most one per connection every `RecordingNotice.lineSpacing` (the changes
    /// in between counted in the next). Only for a device still connected: a report handled after its
    /// connection closed starts nothing.
    private func recordingReported(_ connection: NWConnection, _ recording: Bool) {
        let id = ObjectIdentifier(connection)
        guard status.snapshot.devices.contains(where: { $0.id == id }) else { return }
        var lines = recordingLines[id] ?? RecordingNotice.Lines()
        if let line = lines.report(recording: recording, at: ProcessInfo.processInfo.systemUptime) {
            print(RecordingNotice.text(line, device: deviceName(connection)))
        }
        recordingLines[id] = lines
    }
}

extension ClientRoute {
    /// Away from home: the remote door from a VPN, the internet or a relay on this Mac
    /// (AwayPolicy.isAway). Its Quality and Resolution picks set the away quality, which runs while
    /// every connected device is away. Here, not beside ClientRoute in StreamServer.swift, which the
    /// pacing harness compiles without the coordinator's files.
    var isAway: Bool { AwayPolicy.isAway(remoteDoor: isRemote, origin: origin) }
}
