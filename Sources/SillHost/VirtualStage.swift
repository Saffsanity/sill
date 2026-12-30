import Foundation
import AppKit
import ApplicationServices
import ScreenCaptureKit
import StreamProtocol

/// `--virtual-display`: the one owner of the window moved onto Sill's display for it, and of what
/// that display is for (its size, its menu bar, when it is made again); the display itself is made,
/// listed and removed by SillDisplays, as every display of Sill's.
///
/// Why: ScreenCaptureKit only delivers frames when a window repaints, and macOS stops repainting
/// a window that is fully covered, so a streamed window buried on the Mac froze on the device. A
/// window alone on its own display is never covered. The stage has that display made (private
/// `CGVirtualDisplay`, see VirtualDisplay.swift, through SillDisplays), moves the picked window onto it with
/// Accessibility (no activation: AX position/size writes do not raise or focus anything), and
/// hands the coordinator a display filter plus the crop rectangle of the window on it. On
/// deselect, switch, last client leaving, loss of the display or exit it puts the window back
/// exactly where it was and removes the display.
///
/// Geometry: the display is not sized to the client's panel but to an *envelope* — a square whose
/// side is the panel's longer edge ÷ 0.5 (the smallest Aa scale), 800 points at least (an iPhone's
/// 754 came up at 1x: VirtualDisplaySize), plus the menu bar — and reused as long as the wanted
/// window fits, so a rotation or an Aa step only re-places the window and
/// restarts the pipeline; no display is recreated and nothing flashes on the Mac. The encoded
/// frame is always exactly the window's rectangle (`sourceRect`), so the envelope is invisible on
/// the device. To get the task's literal "display sized to the panel", make `envelope` return
/// `windowSize`. Aa "Off" is treated as 1.0 here: the window is off the user's screen and goes
/// back on deselect, and 1.0 is the only scale that maps device points 1:1 to Mac points.
///
/// Threading: main actor throughout, like the coordinator. The teardown calls are synchronous with
/// no awaits, so the signal handler can run them at any main-actor suspension point.
@MainActor
final class VirtualStage {
    /// What the coordinator needs to start the pipeline on the staged window.
    struct Prepared {
        let filter: SCContentFilter
        /// The window's rectangle in the display's own points (origin at its top-left).
        let sourceRect: CGRect
        let describe: String
        /// Encode at this size (points × capture scale) instead of the crop's: full screen's band
        /// is the whole display wide, twice what the panel can show.
        var outputSize: CGSize? = nil
    }

    /// Every way staging can fail. Each is a reason to stream the real window as before.
    enum Failure: Error, CustomStringConvertible {
        case disabled(String)
        case accessibilityOff
        case screenRecordingOff
        case axWindowNotFound
        case displayCreate(Error)
        case neverOnline
        case notListedBySCK
        case moveRefused(AXError)
        case notOnDisplay(CGRect)
        case windowMissing
        case captureContentUnavailable
        /// In the Mac's own full screen, on a screen of the Mac's: never moved (FullScreenPick, which streams it as it is; here
        /// only one the window list did not know so), and no display is made for it. It streams where it is.
        case inFullScreen
        /// This Mac read locked as the display was about to be made (LockPolicy: no virtual display while
        /// locked). Never counted as a creation failure; the coordinator streams nothing of the window.
        case locked
        /// The guard for #380 holds (DisplayMakeGuard): Sill stopped while making a display two runs in a row, and
        /// makes none by itself until Try Again. Never counted as a creation failure; the window streams where it is.
        case guarded
        /// Every display macOS made for Sill had the number of another one (DisplayNumbers, issue #357): a stream of it
        /// would show that one. Never counted as a creation failure; tried again once this Mac's displays have changed.
        case sharesNumber(String)

        var description: String {
            switch self {
            case .locked: return "locked (this Mac is locked: no virtual display is made)"
            case .guarded: return "guarded (\(DisplayMakeGuard.stageSummary), so it makes none by itself until Try Again)"
            case .sharesNumber(let other): return "sharesNumber (macOS gives Sill's display the number of \(other), which a stream of it would show)"
            case .disabled(let why): return "virtual display disabled: \(why)"
            case .accessibilityOff: return "accessibilityOff (Accessibility permission is needed to move the window)"
            case .screenRecordingOff: return "screenRecordingOff (Screen Recording is needed to capture the display; without it ScreenCaptureKit also hangs while a virtual display exists)"
            case .axWindowNotFound: return "axWindowNotFound (no Accessibility window matches the picked one)"
            case .displayCreate(let e): return "displayCreate: \(e)"
            case .neverOnline: return "neverOnline (the virtual display never came up)"
            case .notListedBySCK: return "notListedBySCK (ScreenCaptureKit never listed the virtual display)"
            case .moveRefused(let e): return "moveRefused (\(WindowSizer.axErrorName(e)))"
            case .notOnDisplay(let r): return String(format: "notOnDisplay (the window stayed at %.0f,%.0f %.0f×%.0f; fullscreen Space or clamped origin?)", r.minX, r.minY, r.width, r.height)
            case .windowMissing: return "windowMissing (the window vanished while being staged)"
            case .captureContentUnavailable: return "captureContentUnavailable (could not read the apps to leave out of the display's capture)"
            case .inFullScreen: return "inFullScreen (it is in the Mac's own full screen, where Sill moves nothing)"
            }
        }

        /// A few words for the app's menu, after "real window (virtual display: …)".
        var summary: String {
            switch self {
            case .disabled(let why): return why
            case .accessibilityOff: return "needs Accessibility"
            case .screenRecordingOff: return "needs Screen Recording"
            case .axWindowNotFound: return "the window wasn’t found through Accessibility"
            case .displayCreate: return "the display couldn’t be created"
            case .neverOnline: return "the display never came up"
            case .notListedBySCK: return "ScreenCaptureKit didn’t list the display"
            case .moveRefused: return "the app refused the move"
            case .notOnDisplay: return "the window didn’t move"
            case .windowMissing: return "the window went away"
            case .captureContentUnavailable: return "the apps on the display could not be read"
            case .inFullScreen: return "it’s in the Mac’s full screen"
            case .locked: return "this Mac is locked"
            case .guarded: return DisplayMakeGuard.stageSummary
            case .sharesNumber: return DisplayNumbers.summary
            }
        }
    }

    // MARK: State

    /// Every display Sill makes (SillDisplays): the stage's own is its `.stage` role's, made, listed, lost and removed
    /// there; what goes on it, and when it is made again, stay here.
    let displays: SillDisplays
    /// The stage's display (SillDisplays' `.stage`), and ScreenCaptureKit's listing of it once it has one.
    var display: VirtualDisplay? { displays.display(.stage) }
    var scDisplay: SCDisplay? { displays.listed(.stage) }
    private(set) var placement: WindowSizer.Placement?
    /// The size the window actually took on the display, and the size that was asked for.
    private(set) var placedSize: CGSize?
    private var askedSize: CGSize?
    /// The rectangle that size was asked as (global points): fitted into the display's usable
    /// area, which the Dock changes while the request stays the same. See `prepare` step (6).
    private var askedDest: CGRect?
    /// Whether that placement filled the picture (HostConfig.fillPicture): a restart with the switch the other way finds
    /// the window where it was left, and places it again.
    private var askedFills = true
    /// A window whose app does not keep the filled size (StageFill.Hold).
    private var fillHold = StageFill.Hold()
    /// The staged window is in a full-screen Space on the display (a video made full screen): it
    /// fills the display and refuses moves and sizes, so the display is captured as it is.
    private(set) var fullScreen = false
    /// Whether the staged window covers the whole display, menu-bar strip included (a normal window
    /// filling the area below the menu bar covers 98 % of a display and must not count).
    var windowCoversDisplay: Bool {
        guard let d = display, let p = placement, let live = WindowSizer.liveBounds(of: p.windowID) else { return false }
        let bounds = CGDisplayBounds(d.displayID)
        return live.minY <= bounds.minY + 1 && Self.fraction(of: bounds, inside: live) >= 0.98
    }

    /// Whether the staged window is still in its full-screen Space: AppKit's word first (the frame
    /// it reports mid-transition sits a little short of the display), else 90 % coverage.
    var windowStillFullScreen: Bool {
        guard let p = placement else { return false }
        if WindowSizer.isFullScreen(p.element) { return true }
        guard let d = display, let live = WindowSizer.liveBounds(of: p.windowID) else { return false }
        return Self.fraction(of: CGDisplayBounds(d.displayID), inside: live) >= 0.9
    }

    /// The window's rectangle in display-local points, trimmed to even output pixels.
    private(set) var captureRect: CGRect = .zero
    /// The room at the display's top for the menu bar macOS draws there (VirtualDisplaySize.menuRoom): the same at every
    /// make, unless a bar measured taller needs more.
    private var menuInset = VirtualDisplaySize.menuRoom(macOS: ProcessInfo.processInfo.operatingSystemVersion.majorVersion)
    /// The bar itself, measured from NSScreen once the first display is up, then kept for the process; nil before.
    private var menuBar: CGFloat?
    /// Set when staging must not be attempted again this run (API missing, repeated failures).
    var disabledReason: String?
    private var creationFailures = 0
    /// A preparation or release invalidates queued membership work, even for A → B → A on the
    /// same display. The coordinator never carries a catalog refresh into another capture.
    private(set) var captureGeneration = 0
    private var captureMembership: (policy: StageCaptureWindows, selected: SCWindow, startedAt: ContinuousClock.Instant)?
    /// Where the Mac cursor was before the host first drove it onto the virtual display.
    private var cursorBefore: CGPoint?
    /// The window `releaseWindow` last sent home. The window list shows an AX move only once the
    /// app has committed it, a few to tens of ms after the AX writes return, while the AX frame
    /// reads home at once. The eviction scan right after a switch saw the window still listed on
    /// the display, found no AX window at that frame and warned about a window already on its way
    /// home (System Settings, twice, 2026-09-23), so `evictForeignWindows` asks this element instead.
    private var lastReleased: (windowID: CGWindowID, element: AXUIElement)?
    /// The display `StageRelease.nowhereToEvictLine` was last said for, so it is said once a display (#426).
    private var saidNowhereToEvict: CGDirectDisplayID?
    /// Windows of the Mac's own screens that hung over the picked one and would not go under it (`liftOver`): each with its
    /// place, and where it was put. They go back as Sill's display goes.
    private var aside: [(home: WindowSizer.Placement, put: CGRect)] = []
    /// The displays no display of Sill's got a number of its own beside, and whose it got last (DisplayNumbers): none is
    /// made beside the same ones again.
    private var gaveUpBeside: Set<UInt32>?
    private var gaveUpWith = ""
    /// The empty display's wait for the next pick (StageWait), while it lasts.
    private var waiting: Task<Void, Never>?
    /// The window `releaseWindow` last sent home, and the display it left: `releaseHome` removes that display only once the
    /// window server shows the window off it (StageRelease), so macOS never moves it to the main display as the display goes.
    private var homeward: (placement: WindowSizer.Placement, from: CGDirectDisplayID?)?
    private var homeCorrection: (window: CGWindowID, task: Task<Void, Never>)?
    private var returnGeneration = 0
    /// The window server tore the display down on its own (sleep, display arbitration). Main actor.
    var onLost: (() -> Void)?
    /// Called just before the stage warps the cursor home (`releaseWindow`): that motion is Sill's,
    /// not the Mac's user taking over the pointer (PointerWatch.sillMoved). Before the warp, never
    /// after, for the reason InputInjector's `watch` gives. Main actor.
    var onWarp: (() -> Void)?
    /// The coordinator's lock (LockPolicy, docs/locked-mac-plan.md): no display is made while it says
    /// locked (`Failure.locked`), and the cursor is never warped while `mayWarp` says no (off console the
    /// cursor is the console's, another user's). Unset: as ever. The guard for #380 is SillDisplays'
    /// (`displays.makeGuard`): its marker around every display made here, and none made while it holds
    /// (`Failure.guarded`).
    var mayMakeDisplay: (() -> Bool)?
    var mayWarp: (() -> Bool)?

    let sizer: WindowSizer
    let catalog: WindowCatalog

    /// Fixed identity, so System Settings › Displays keeps one remembered "Sill" entry across runs
    /// (the probe used serial 0xF00D and does not collide): the stage role's (SillDisplayRole).
    nonisolated static let vendorID: UInt32 = SillDisplayRole.stage.vendor, productID: UInt32 = SillDisplayRole.stage.product,
                           serialNum: UInt32 = SillDisplayRole.stage.serial

    init(sizer: WindowSizer, catalog: WindowCatalog, displays: SillDisplays) {
        self.sizer = sizer
        self.catalog = catalog
        self.displays = displays
        displays.onLost[.stage] = { [weak self] in self?.displayLost() }
    }

    var isStaged: Bool { display != nil && placement != nil }

    /// The refresh rate of the stage's display as CoreGraphics reads it (it is made at the stream's: `prepare`); nil with none.
    var displayHz: Double? { (display?.reading?.hz).map(Double.init) }

    /// Only a successful look begun after preparation can change the running filter: a second copy of the app
    /// started or quit (StageCaptureWindows' `.application` against `.display`). The copy's own windows coming and
    /// going change nothing: the display's capture shows them as they are drawn.
    var captureMembershipChanged: Bool {
        guard let current = captureMembership, let snapshot = catalog.captureSnapshot,
              snapshot.startedAt > current.startedAt, placement?.windowID == current.selected.windowID,
              let display, display.isAlive else { return false }
        let selected = snapshot.windows.first { $0.windowID == current.selected.windowID } ?? current.selected
        return snapshot.membership(for: selected) != current.policy
    }

    /// What ScreenCaptureKit may show of the staged window (StageCaptureWindows, issue #331), for normal and
    /// full-screen staging alike, judged as each catalog poll judges it afterwards (`captureMembershipChanged`).
    /// One copy of the app running, the usual case, or a window with no owner: exactly main's filter, from the
    /// catalog's window with no look of its own, so a staged switch costs no ScreenCaptureKit call. Another copy
    /// running (the same bundle identifier): the app's filter left this copy's windows out (a blank picture), so
    /// the capture is Sill's whole display but this process's and macOS's own interface (`leavesOut`), from a
    /// bounded look at every app, so whatever the copy opens shows the moment macOS draws it.
    private func captureFilter(window: SCWindow) async throws -> SCContentFilter {
        let windowID = window.windowID
        guard let d = display, d.isAlive, placement?.windowID == windowID else { throw Failure.windowMissing }
        let epoch = captureGeneration
        let last = catalog.captureSnapshot ?? WindowCatalog.CaptureSnapshot(windows: [], startedAt: ContinuousClock.now)
        let judged = last.membership(for: window)
        if judged.filter != .display {
            let fresh = await catalog.resolveWindow(id: windowID) ?? window
            guard captureGeneration == epoch, display === d, d.isAlive, placement?.windowID == windowID,
                  let scDisplay, scDisplay.displayID == d.displayID else { throw Failure.notListedBySCK }
            captureMembership = (judged, fresh, last.startedAt)
            return fresh.owningApplication.map { SCContentFilter(display: scDisplay, including: [$0], exceptingWindows: []) }
                ?? SCContentFilter(display: scDisplay, including: [fresh])
        }
        let startedAt = ContinuousClock.now
        let content = await WindowCatalog.shareableContent(excludingDesktopWindows: false, onScreenWindowsOnly: false, timeout: 3)
        guard captureGeneration == epoch, display === d, d.isAlive, placement?.windowID == windowID,
              let scDisplay, scDisplay.displayID == d.displayID else { throw Failure.notListedBySCK }
        guard let content else { throw Failure.captureContentUnavailable }
        guard let selected = content.windows.first(where: { $0.windowID == windowID && !WindowCatalog.isOwn($0) }) else {
            throw Failure.windowMissing
        }
        let snapshot = WindowCatalog.CaptureSnapshot(windows: content.windows, startedAt: startedAt)
        let policy = snapshot.membership(for: selected)
        let filter: SCContentFilter
        if policy.filter == .display, let owner = selected.owningApplication {
            let whole = WindowCatalog.wholeDisplay(scDisplay, content)
            filter = whole.filter
            print("Virtual display \(d.displayID): another copy of \(owner.applicationName) is running, so window \(windowID) "
                  + "is captured with the whole display but Sill's and macOS's own windows (\(whole.leftOut) apps left out), not by its app")
        } else {
            // The other copy quit meanwhile: the app's filter, or a window with no owner alone, as main.
            filter = selected.owningApplication.map { SCContentFilter(display: scDisplay, including: [$0], exceptingWindows: []) }
                ?? SCContentFilter(display: scDisplay, including: [selected])
        }
        captureMembership = (policy, selected, startedAt)
        return filter
    }

    /// True when `windowID` is the staged window and `size` is what was last asked for it (±2 pt),
    /// so a repeated viewport needs no restart. Compared against the asked size, not the size the
    /// app took: an app that enforces a minimum would otherwise restart on every re-sent viewport.
    func matches(windowID: CGWindowID, size: CGSize) -> Bool {
        guard let p = placement, p.windowID == windowID, let d = display, d.isAlive, let asked = askedSize else { return false }
        if p.positionOnly && !fullScreen { return true }
        return StagePlacementWait.sameSize(asked, size)
    }

    /// The captured rectangle in global screen coordinates: what the device's touch fractions map
    /// onto. Nil when nothing is staged.
    var captureRectOnScreen: CGRect? {
        guard isStaged, let d = display, captureRect != .zero else { return nil }
        let b = CGDisplayBounds(d.displayID)
        return captureRect.offsetBy(dx: b.minX, dy: b.minY)
    }

    /// The staged window's current rectangle on the display, in display-local points. Nil when
    /// nothing is staged or the window is gone.
    func liveCaptureRect() -> CGRect? {
        guard let p = placement, let d = display, d.isAlive, let live = WindowSizer.liveBounds(of: p.windowID) else { return nil }
        let db = CGDisplayBounds(d.displayID)
        let i = live.intersection(db)
        guard !i.isNull, i.width > 0, i.height > 0 else { return nil }
        return i.offsetBy(dx: -db.minX, dy: -db.minY)
    }

    /// The user dragged the staged window off the virtual display (Mission Control, a Space
    /// change): less than 90 % of it is on the display. False when the window is gone.
    var windowLeftDisplay: Bool {
        guard let p = placement, let d = display, d.isAlive, let live = WindowSizer.liveBounds(of: p.windowID) else { return false }
        return Self.fraction(of: live, inside: CGDisplayBounds(d.displayID)) < 0.9
    }

    // MARK: Geometry (pure; the numbers in CLAUDE.md come from these)

    /// The size the window should have on the virtual display, in Mac points: the client's panel
    /// divided by its text scale (Aa Off or a bad scale count as 1.0), each side held to 1…65536, the
    /// most a host takes, so a full-screen window's crop keeps the panel's shape (VirtualDisplaySize,
    /// pure, where the rule and its reasons are), or the window's own size when no viewport has
    /// arrived yet. The placement fits it to the display (`dest` in `prepare`).
    static func windowSize(for v: Viewport?, own: CGSize) -> CGSize {
        VirtualDisplaySize.windowSize(panel: v.map { CGSize(width: $0.width, height: $0.height) },
                                      scale: v?.scale.map { CGFloat($0) }, own: own)
    }

    /// The display size (without the menu bar) that fits this panel at every Aa scale and in both
    /// orientations: a square of the longer edge ÷ 0.5 (the slider's smallest step), every side 800
    /// to 4096 points (VirtualDisplaySize, pure, where the rule and its reasons are). No viewport →
    /// the window's own size, held the same way.
    static func envelope(for v: Viewport?, windowSize: CGSize) -> CGSize {
        VirtualDisplaySize.envelope(panel: v.map { CGSize(width: $0.width, height: $0.height) }, windowSize: windowSize)
    }

    /// The NSScreen for a display ID, as the area below its menu bar in CG (top-left) coordinates.
    /// Nil until AppKit has noticed the display (it learns about it through the run loop).
    static func usableArea(of id: CGDirectDisplayID) -> CGRect? {
        guard let screen = screen(for: id), let primaryHeight = NSScreen.screens.first?.frame.height else { return nil }
        let v = screen.visibleFrame
        return CGRect(x: v.minX, y: primaryHeight - v.maxY, width: v.width, height: v.height)
    }

    static func screen(for id: CGDirectDisplayID) -> NSScreen? {
        NSScreen.screens.first { ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID) == id }
    }

    /// How many times white macOS says a display goes to at most (HDRPolicy.isHDR); nil while it lists no screen for it.
    static func room(of id: CGDirectDisplayID) -> Double? {
        screen(for: id).map { Double($0.maximumPotentialExtendedDynamicRangeColorComponentValue) }
    }

    /// The largest rectangle of the panel's aspect centred in a full-screen display: where an app
    /// letterboxes a video, and what the device shows edge to edge.
    static func fullScreenCrop(in size: CGSize, panel: CGSize) -> CGRect {
        guard panel.width > 0, panel.height > 0, size.width > 0, size.height > 0 else { return CGRect(origin: .zero, size: size) }
        let aspect = panel.width / panel.height
        if size.width / aspect <= size.height {
            let h = size.width / aspect
            return CGRect(x: 0, y: ((size.height - h) / 2).rounded(.down), width: size.width, height: h)
        } else {
            let w = size.height * aspect
            return CGRect(x: ((size.width - w) / 2).rounded(.down), y: 0, width: w, height: size.height)
        }
    }

    /// How much of `rect` lies inside `area`, 0…1.
    static func fraction(of rect: CGRect, inside area: CGRect) -> CGFloat {
        let i = rect.intersection(area)
        guard !i.isNull, rect.width > 0, rect.height > 0 else { return 0 }
        return (i.width * i.height) / (rect.width * rect.height)
    }

    private static func fmt(_ r: CGRect) -> String {
        String(format: "(%.0f,%.0f,%.0f×%.0f)", r.minX, r.minY, r.width, r.height)
    }

    private static func ms(since t: Date) -> Int { Int(Date().timeIntervalSince(t) * 1000) }

    private func waitForPlacement(_ p: WindowSizer.Placement, from before: CGRect?, to dest: CGRect,
                                  refitting: Bool) async -> (frame: CGRect?, settled: Bool) {
        await StagePlacementWait.wait(before: before, target: dest, axSize: WindowSizer.frame(of: p.element)?.size,
                                      refitting: refitting, read: { WindowSizer.liveBounds(of: p.windowID, owner: p.pid) })
    }

    // MARK: Staging

    /// Puts `window` on the virtual display at `wanted` points (creating or growing the display to
    /// `envelope` if needed) and returns the filter and crop to capture it with. Fails fast before
    /// touching anything if Accessibility is off or the window cannot be matched; every later
    /// failure undoes what it did (window restored, a display that never worked destroyed) so the
    /// coordinator can fall back to plain window capture.
    /// `refreshHz` is the stream's rate: the display is made at it (a 120 Hz display for a
    /// ProMotion device), and recreated when it changes. `home`: the way home for a window the
    /// coordinator had sized in regular mode (the virtual display turned on while it streamed), the
    /// frame it would have gone back to (WindowRestore), not the size the device gave it; nil takes
    /// the window's frame as it is found. Only a window not already staged takes it. `fills`: Fill the Picture
    /// (HostConfig.fillPicture), for a window whose app will not make it as small as `wanted` (StageFill).
    func prepare(window: SCWindow, wanted: CGSize, envelope: CGSize, captureScale: CGFloat, refreshHz: Int = 60,
                 home: CGRect? = nil, explicitPick: Bool = false, fills: Bool = false) async throws -> Prepared {
        captureGeneration += 1
        captureMembership = nil
        self.refreshHz = refreshHz
        endWait()                                             // a display that waited has its window, or goes with a failure
        if homeCorrection?.window == window.windowID {
            homeCorrection?.task.cancel()
            homeCorrection = nil
        }
        // (1) A run-level decision already made.
        if let why = disabledReason { throw Failure.disabled(why) }

        // (2) Nothing created yet: check the parts that need no display first. Screen Recording is
        // checked here on purpose: measured 2026-09-22, SCShareableContent never returns in an
        // unauthorized process once a virtual display exists, so never create one without it.
        guard AXIsProcessTrusted() else { throw Failure.accessibilityOff }
        guard CGPreflightScreenCaptureAccess() else { throw Failure.screenRecordingOff }
        var p: WindowSizer.Placement
        if let current = placement, current.windowID == window.windowID, current.pid == window.owningApplication?.processID {
            p = current                                       // same window: keep its original frame
        } else if let fresh = sizer.placement(for: window) {
            p = home.map { fresh.homed(at: $0) } ?? fresh
            // An earlier fit in regular mode may already owe the user their original size.
            p.restoresSize = home.map { !StagePlacementWait.sameSize($0.size, fresh.originalFrame.size) } == true
        } else {
            throw Failure.axWindowNotFound
        }
        if placement?.windowID != p.windowID, WindowSizer.isFullScreen(p.element) { throw Failure.inFullScreen }

        // (3) A→B: A goes home first; the display stays for B.
        if let other = placement, other.windowID != p.windowID || other.pid != p.pid {
            await releaseHome(keepingDisplay: true)
        }
        let retryKnownFixed = explicitPick && p.positionOnly
        if explicitPick || !p.positionOnly { p.positionOnly = sizer.stageSizeWritable(p) == false }

        // (4) The display.
        let homeBefore = p.originalFrame
        try await ensureDisplay(atLeast: envelope)
        guard let d = display else { throw Failure.neverOnline }

        // (4b) A home on the virtual display is no home (a window left there by an earlier run
        // would be "restored" right back): give it one on the main display instead. When Sill's display
        // is the Mac's only one (no monitor: macOS's stand-in went as it came, #426), the frame was on
        // that stand-in, which comes back at the same origin: it stays the home. Judged by the screen the
        // window was on, not by its points: Sill's display may be the main one now, and every other
        // display's points shifted (StageRelease.home).
        if case .onto = p.home {
            let home = p.originalFrame
            print("\(p.appName) — \(p.title) was found on the virtual display; its home is now \(Self.fmt(home))")
            p = p.homed(at: home)
        } else if p.originalFrame != homeBefore {
            print("macOS moved the Mac's displays as Sill's came\(CGMainDisplayID() == d.displayID ? ", which is the main one now" : ""): "
                  + "\(p.appName) — \(p.title)'s home, \(Self.fmt(homeBefore)), is at \(Self.fmt(p.originalFrame)) while it is up.")
        }

        // (4c) Nothing else may sit on the display: a stranger there covers the staged window and
        // takes its clicks (a Claude window left behind by an earlier run did, 2026-09-23).
        evictForeignWindows(keeping: p.windowID)

        // (5) From here on the host owns the window. Record that *before* the first move: the
        // settle loop and the grow path below suspend (up to seconds), and a teardown that runs
        // there — Ctrl-C's `shutdownForExit`, the display-lost callback, the coordinator's catch —
        // only restores what `placement` names. The sizes are recorded once the move has settled.
        homeward = nil
        placement = p
        EmergencySnapshot.set((p.element, p.originalFrame, p.restoresSize))
        catalog.stagedWindowID = p.windowID

        // (5b) Full screen. A window the user put in a full-screen Space (a video made full screen,
        // 2026-09-23) fills the display and refuses moves and sizes; treating that as a misplaced
        // window fell back and even tore the display down under the Space. Capture the display as
        // it is, cropped to the panel's aspect around its middle, where the app letterboxes its
        // content. Normal placement resumes when it leaves full screen (the catalog's next poll).
        // Only for a window that is already on this display: one that is full screen on a real
        // display cannot be moved here and must stream as the real window (the coordinator's
        // fallback), not as an empty virtual display.
        let wasFullScreen = fullScreen        // set by the last prepare; step (6) must not read its sizes as a placement's
        if let d = display,
           let live = WindowSizer.liveBounds(of: p.windowID), live.intersects(CGDisplayBounds(d.displayID)),
           windowCoversDisplay || WindowSizer.isFullScreen(p.element) {
            let bounds = CGDisplayBounds(d.displayID)
            var crop = Self.fullScreenCrop(in: bounds.size, panel: wanted)
            let outW = evenPixels(crop.width * captureScale), outH = evenPixels(crop.height * captureScale)
            crop.size = CGSize(width: CGFloat(outW) / captureScale, height: CGFloat(outH) / captureScale)
            captureRect = crop
            placedSize = bounds.size
            askedSize = wanted
            fullScreen = true
            Stats.shared.bump("vd.fullScreen")
            let filter = try await captureFilter(window: window)
            // No releaseWindow here: a full-screen window cannot be put back mid-Space anyway.
            guard let alive = display, alive.isAlive else { throw Failure.notListedBySCK }
            print("\(p.appName) — \(p.title) is full screen on virtual display \(alive.displayID); capturing \(Self.fmt(crop)) of it")
            // The band is the display's width, twice the panel's: encode at the panel's size.
            let output = CGSize(width: min(crop.width, wanted.width), height: min(crop.height, wanted.height))
            return Prepared(filter: filter, sourceRect: crop,
                            describe: "\(p.appName) — \(p.title) full screen on virtual display \(alive.displayID)",
                            outputSize: output)
        }
        fullScreen = false

        // (5c) A window between Spaces (leaving full screen) is off every list for up to a second:
        // wait for it rather than call it gone and tear the stage down.
        if WindowSizer.liveBounds(of: p.windowID) == nil {
            let deadline = Date().addingTimeInterval(1.5)
            while Date() < deadline, WindowSizer.liveBounds(of: p.windowID) == nil {
                try? await Task.sleep(for: .milliseconds(100))
            }
            guard WindowSizer.liveBounds(of: p.windowID) != nil else { releaseWindow(); throw Failure.windowMissing }
        }

        // (6) Place the window: at the picture's size, and with Fill the Picture on at the size StageFill asks an app for
        // that will not go that small. The display grows once at most, for the app's minimum and the filled size together.
        var live = CGRect.zero
        var displayBounds = CGRect.zero
        var pictureDest = CGRect.zero
        var fill: StageFill?                                  // from the first try's rectangle, once the display is known
        var askedAll = false, grew = false
        if explicitPick { fillHold = StageFill.Hold() }
        for attempt in 0..<8 {
            guard let d = display else { releaseWindow(); throw Failure.neverOnline }
            displayBounds = CGDisplayBounds(d.displayID)
            let usable = Self.usableArea(of: d.displayID) ?? displayBounds.divided(atDistance: menuInset, from: .minYEdge).remainder
            pictureDest = CGRect(origin: usable.origin,
                                 size: CGSize(width: min(wanted.width, usable.width), height: min(wanted.height, usable.height)))
            let before = WindowSizer.liveBounds(of: p.windowID, owner: p.pid)
            // The most there may be room for: the largest display once, where one may be made now; else the one there is.
            let mayGrow = !grew && (mayMakeDisplay?() ?? true) && !displays.guardHolds
            let most = mayGrow ? CGSize(width: VirtualDisplaySize.maxSide, height: VirtualDisplaySize.maxSide - menuInset) : usable.size
            if attempt == 0, fills, let before {
                fill = fillHold.begin(p.windowID, picture: pictureDest.size, found: before.size, room: most,
                                      now: ProcessInfo.processInfo.systemUptime)
                if fillHold.gaveUp { print(StageFill.lostLine(app: p.appName)) }
                // Its answer to the picture's size came after the last placement: the filled size round it, at once.
                if let f = fill, f.ask == .filled, !StageFill.same(f.asked, before.size) {
                    print(StageFill.line(app: p.appName, least: "\(ViewportBounds.whole(before.size))", filled: "\(ViewportBounds.whole(f.asked))",
                                         picture: "\(ViewportBounds.whole(pictureDest.size))"))
                }
            }
            var sizeBefore = before?.size                     // what it had when it was asked, for StageFill
            let asked = fill?.asked ?? pictureDest.size
            if mayGrow, fill != nil, asked.width > usable.width + 2 || asked.height > usable.height + 2 {
                // Room for the filled size: one new display, for the app's minimum and it together.
                grew = true
                try await growDisplay(to: asked, for: p)
                continue
            }
            let lastWord = fill?.ask == .last                 // written even where the window is: earlier sizes may be on their way
            let dest = CGRect(origin: usable.origin, size: CGSize(width: min(asked.width, usable.width), height: min(asked.height, usable.height)))
            // Where the last placement left the window, if it asked for this same rectangle. An app
            // that clamps (System Settings' fixed width, a minimum) never reaches `dest`, so a restart
            // finds it there with nothing left to move or wait for. Keyed on the rectangle, not the
            // request: `dest` also follows the usable area, which a Dock moving onto or off the
            // display changes, and the window must then be fitted again. Only on the first try, and
            // not after a full-screen capture (its sizes are the display's): on the grow path's
            // second try the first try's move is the last placement, and a display `ensureDisplay`
            // reused still holds the previous prepare's sizes.
            var leftAt: CGRect?
            if attempt == 0, !wasFullScreen, !retryKnownFixed, askedFills == fills, let placedSize, let askedDest,
               StagePlacementWait.close(askedDest, dest) {
                leftAt = CGRect(origin: dest.origin, size: placedSize)
            }
            if let before, !lastWord, StagePlacementWait.close(before, dest) || leftAt.map({ StagePlacementWait.close(before, $0) }) == true,
               Self.fraction(of: before, inside: displayBounds) >= 0.9 {
                live = before                                 // already there (encoder hang, keyframe restart, a clamped size): no flicker
                // Where the last placement left it, filled or at the size its app takes: nothing more to ask.
                if !StagePlacementWait.close(before, dest) { askedAll = true }
            } else {
                if cursorBefore == nil { cursorBefore = CGEvent(source: nil)?.location }
                let t0 = Date()
                guard let before else { throw Failure.windowMissing }
                let withinStage: (CGRect) -> Bool = { frame in
                    let required = frame.width > displayBounds.width + 2 || frame.height > displayBounds.height + 2 ? 0.5 : 0.9
                    return Self.fraction(of: frame, inside: displayBounds) >= required
                        && displayBounds.contains(frame.origin)
                }
                func readPlacement() throws -> CGRect {
                    guard display === d, d.isAlive, placement?.windowID == p.windowID,
                          placement?.pid == p.pid, !Task.isCancelled else { throw Failure.neverOnline }
                    guard let frame = WindowSizer.liveBounds(of: p.windowID, owner: p.pid) else { throw Failure.windowMissing }
                    return frame
                }
                func position() throws {
                    let error = sizer.stagePosition(p, to: dest.origin)
                    switch error {
                    case .success, .failure, .attributeUnsupported, .notImplemented, .cannotComplete: break
                    case .invalidUIElement: throw Failure.windowMissing
                    case .apiDisabled: throw Failure.accessibilityOff
                    default: throw Failure.moveRefused(error)
                    }
                }
                func size() throws -> AXError {
                    let frame = try readPlacement()
                    guard withinStage(frame) else { throw Failure.notOnDisplay(frame) }
                    // A busy application can commit an unanswered write after Sill leaves.
                    p.restoresSize = true
                    placement = p
                    EmergencySnapshot.set((p.element, p.originalFrame, true))
                    return sizer.stageSize(p, to: dest.size)
                }
                let crossed = try await StagePlacementWait.cross(before, inside: withinStage, read: readPlacement) {
                    _ = try readPlacement()
                    try position()
                }
                guard withinStage(crossed) else { throw Failure.notOnDisplay(crossed) }
                let refitting = attempt == 0 && !wasFullScreen
                    && askedDest.map { !StagePlacementWait.sameSize($0.size, dest.size) } == true
                var result: (frame: CGRect?, settled: Bool) = (crossed, true)
                if !p.positionOnly, lastWord || !StagePlacementWait.sameSize(crossed.size, dest.size) {
                    let owedSize = p.restoresSize
                    let error = try size()
                    switch error {
                    case .success, .cannotComplete:
                        // An app that kept its size once may be slow to answer: a probe and what follows it, and the
                        // filled size once more, get the longer look too.
                        result = await waitForPlacement(p, from: crossed, to: dest, refitting: refitting
                                                        || [.probe, .again, .retry].contains(fill?.ask))
                    case .attributeUnsupported, .notImplemented, .failure:
                        result = await waitForPlacement(p, from: crossed, to: dest, refitting: refitting)
                        if result.settled, let frame = result.frame, StagePlacementWait.sameSize(frame.size, crossed.size) {
                            _ = try readPlacement()
                            p.positionOnly = true
                            p.restoresSize = owedSize
                            placement = p
                            EmergencySnapshot.set((p.element, p.originalFrame, owedSize))
                        }
                    case .invalidUIElement: throw Failure.windowMissing
                    case .apiDisabled: throw Failure.accessibilityOff
                    default: throw Failure.moveRefused(error)
                    }
                    if refitting, !p.positionOnly, let frame = result.frame,
                       !StagePlacementWait.sameSize(frame.size, dest.size) {
                        _ = try size()
                        result = await waitForPlacement(p, from: frame, to: dest, refitting: true)
                    }
                }
                guard result.frame != nil else { throw Failure.windowMissing }
                let current = try readPlacement()
                if !StagePlacementWait.close(current, CGRect(origin: dest.origin, size: current.size)) {
                    try position()
                    result = await waitForPlacement(p, from: current, to: CGRect(origin: dest.origin, size: current.size),
                                                    refitting: false)
                    guard result.frame != nil else { throw Failure.windowMissing }
                }
                live = try readPlacement()
                // It kept its size at the first ask: at its smallest already, or slow to answer. A longer look, which a
                // turned window has had, before it is asked for another (StageFill).
                if let f = fill, !refitting, !p.positionOnly, f.looksAgain(had: crossed.size, took: live.size, probe: usable.size) {
                    _ = await waitForPlacement(p, from: live, to: dest, refitting: true)
                    live = try readPlacement()
                }
                sizeBefore = crossed.size
                // "from" is where this move started: a re-place of the staged window starts on the
                // virtual display, not at the home frame `placement` keeps for the way back.
                print("Moved \(p.appName) — \(p.title) from \(Self.fmt(before)) to \(Self.fmt(live)) in \(Self.ms(since: t0)) ms (asked \(Self.fmt(dest)))"
                      + (result.settled ? "" : "; not settled by the deadline"))
            }
            // Fill the Picture: an app that will not go as small as the picture is asked for a size of the picture's shape
            // (StageFill), with one new display at most and never for a probe, which asks only for what fits this one.
            if !askedAll, !p.positionOnly, let had = sizeBefore, var next = fill {
                let size = next.next(had: had, took: live.size, most: most, probe: usable.size)
                fill = next
                if let size {
                    if next.ask == .filled {
                        print(StageFill.line(app: p.appName, least: "\(ViewportBounds.whole(live.size))", filled: "\(ViewportBounds.whole(size))",
                                             picture: "\(ViewportBounds.whole(pictureDest.size))"))
                        Stats.shared.bump("vd.filled")
                    }
                    continue
                }
            }
            let oversized = live.width > usable.width + 2 || live.height > usable.height + 2
            if oversized, !grew {
                // The app took a bigger size than asked (its minimum). Grow the display to it once;
                // the window lands on a real display for a moment while the display is recreated.
                print("\(p.appName) insists on \(ViewportBounds.whole(live.size)) pt (asked \(ViewportBounds.whole(wanted))); growing the virtual display.")
                grew = true
                try await growDisplay(to: live.size, for: p)
                continue
            }
            let inside = Self.fraction(of: live, inside: displayBounds)
            guard inside >= (oversized ? 0.5 : 0.9) else {
                releaseWindow()
                throw Failure.notOnDisplay(live)
            }
            break
        }

        // (7) Record the sizes and the rectangle asked, and hand over.
        placedSize = live.size
        askedSize = wanted
        askedDest = pictureDest
        askedFills = fills
        // Found where it was left: what it was asked last stands.
        if !askedAll {
            fillHold.placed(p.windowID, picture: pictureDest.size, size: live.size, ask: fill?.ask, now: ProcessInfo.processInfo.systemUptime)
        }
        var crop = live.intersection(displayBounds).offsetBy(dx: -displayBounds.minX, dy: -displayBounds.minY)
        // Trim to whole, even output pixels so ScreenCaptureKit never resamples a fractional crop.
        let outW = evenPixels(crop.width * captureScale), outH = evenPixels(crop.height * captureScale)
        crop.size = CGSize(width: CGFloat(outW) / captureScale, height: CGFloat(outH) / captureScale)
        captureRect = crop
        Stats.shared.bump("vd.placed")
        await liftOver()

        let filter = try await captureFilter(window: window)
        // The grow path may have replaced the display, so read `display` again here rather than
        // the one step (4) produced (that one is destroyed by then).
        guard let d = display, d.isAlive else {
            releaseWindow()
            throw Failure.notListedBySCK
        }
        print("Capturing \(Self.fmt(crop)) of virtual display \(d.displayID) for \(p.appName) — \(p.title)")
        let describe = "\(p.appName) — \(p.title) on virtual display \(d.displayID) (\(d.widthPt)×\(d.heightPt) pt @\(d.scale)×)"
        // Menus, popovers, sheets and tooltips are separate windows: captureFilter shows the whole app on
        // this display (Messages' filter popover, 2026-09-23), or, with another copy of the app running,
        // the whole display but Sill's and macOS's own windows (issue #331). Nothing else lives on the
        // virtual display; whatever lies outside the window's rectangle is still cut by the crop.
        return Prepared(filter: filter, sourceRect: crop, describe: describe)
    }

    /// The display made again with room for `size`, in the middle of placing `p`; throws with the window sent home.
    private func growDisplay(to size: CGSize, for p: WindowSizer.Placement) async throws {
        do {
            try await ensureDisplay(atLeast: size)
        } catch {
            releaseWindow()      // the old display is already gone; the window server dumped the window
            throw error
        }
        // ensureDisplay sent the window home and forgot it while the display was replaced.
        // Record it again before the next placement, or the next switch would leave it
        // on the virtual display and a later select would take that spot for its home.
        placement = p
        EmergencySnapshot.set((p.element, p.originalFrame, p.restoresSize))
        catalog.stagedWindowID = p.windowID
    }

    /// The refresh rate the next display is made at; see `prepare`.
    private var refreshHz = 60

    /// Whether the next display is made as an HDR one (HDRPolicy.stageHDR), set by the coordinator before `prepare`: a display
    /// is one from its first settings or never, so one made the other way is made anew.
    var hdr = false
    /// An HDR display was not made, or never came up: said, and an ordinary one is made at once in its place.
    var onHDRRefused: (@MainActor () -> Void)?

    private func withoutHDR(_ why: String) {
        print(HDRPolicy.displayRefusedLine("a window's display could not be made as an HDR one (\(why))"))
        hdr = false
        onHDRRefused?()
    }

    /// Reuses the current display if `env` fits below its menu bar, its refresh rate and HDR match and no other
    /// display has its number (DisplayNumbers), else (re)creates it, waits for it to come online at 2× with
    /// a number of its own, measures the menu bar once, and
    /// waits for ScreenCaptureKit to list it. A recreate never shrinks below the current display,
    /// so one grown to an app's minimum is not grown a second time after a rate change. Throws
    /// with the display destroyed if it never came up, has another's number or SCK never saw it.
    private func ensureDisplay(atLeast env: CGSize) async throws {
        var env = VirtualDisplaySize.clamp(env)
        env.height = min(env.height, VirtualDisplaySize.maxSide - menuInset)   // the menu bar counts toward the 8192 px ceiling
        if let d = display, d.isAlive, scDisplay != nil, Int(d.refreshHz) == refreshHz, displays.sharing(.stage) == nil, d.hdr == hdr,
           CGFloat(d.widthPt) >= env.width, CGFloat(d.heightPt) - menuInset >= env.height {
            Stats.shared.bump("vd.reused")
            return
        }
        if let d = display {
            env = VirtualDisplaySize.clamp(CGSize(width: max(env.width, CGFloat(d.widthPt)), height: max(env.height, CGFloat(d.heightPt) - menuInset)))
        }
        // Recreating under a staged window (rate change, envelope grew) would let the window server
        // dump it anywhere on a real display until the new one is up: send it home first. prepare
        // re-records the placement and re-places the window once the new display is listed.
        if placement != nil { releaseWindow() }
        // A locked Mac makes no display: off console one joined the console's display set (2026-10-31). Two runs in a
        // row ended while making a display (#380): none until Try Again. Beside the very displays the last one shared a
        // number with to the end: none either (DisplayNumbers). Otherwise the guard's marker from just before
        // the old display goes (#380's stops came right after "Removed virtual display N", a remake) until Sill has lived
        // with the new one for a while, or it failed (SillDisplays: `make`'s throw, `waitUntilUp`).
        let mayMake = mayMakeDisplay?() ?? true, guarded = displays.guardHolds, others = displays.otherIDs()
        let tries = DisplayNumbers.tries(gaveUpBeside: gaveUpBeside, others: others)
        if mayMake, !guarded, tries { displays.willMake(.stage) }
        destroyDisplay()
        if !mayMake { throw Failure.locked }
        if guarded { throw Failure.guarded }
        if !tries { throw Failure.sharesNumber(gaveUpWith) }
        let t0 = Date()
        let made: VirtualDisplay
        do {
            // Made where every display of Sill's is (SillDisplays): the stage's identity, its lost callback (`displayLost`),
            // its ID among the catalog's stage displays, never one of the Desktop's stops even once gone.
            made = try displays.make(.stage, widthPt: Int(env.width), heightPt: Int(env.height + menuInset), scale: 2,
                                     refreshHz: Double(refreshHz), hdr: hdr)
        } catch {
            if hdr { withoutHDR("\(error)"); return try await ensureDisplay(atLeast: env) }
            creationFailures += 1
            if creationFailures >= 2 { disabledReason = "creating the display failed \(creationFailures) times (\(error))" }
            throw Failure.displayCreate(error)
        }
        creationFailures = 0
        let created = Self.ms(since: t0)

        // Up, and with a number of its own (DisplayNumbers): the one just made, or another made beside it for that.
        let up = await displays.waitUntilUp(made, as: .stage, timeout: 3, mayMake: { mayMakeDisplay?() ?? true })
        let d = up.display
        if let other = up.shares {
            (gaveUpBeside, gaveUpWith) = (others, other.words)
            destroyDisplay()
            throw Failure.sharesNumber(other.words)
        }
        gaveUpBeside = nil
        let onlineMs = Self.ms(since: t0)
        if !up.online {
            if d.bounds.width == 0 {
                destroyDisplay()
                if hdr { withoutHDR("it never came up"); return try await ensureDisplay(atLeast: env) }
                throw Failure.neverOnline
            }
            // Up, but not at the requested mode: occlusion-free beats crisp. "Capture started …
            // scale 1.0" in the log gives it away.
            print("Virtual display is online but not at \(d.widthPt)×\(d.heightPt) @2×: backing \(d.pixelSize.width)×\(d.pixelSize.height) px. Modes: \(d.availableModes().joined(separator: "; "))")
        }

        // The menu bar: AppKit learns the new screen through the run loop, usually within a frame.
        if menuBar == nil {
            let deadline = Date().addingTimeInterval(1)
            while Self.screen(for: d.displayID) == nil, Date() < deadline { try? await Task.sleep(for: .milliseconds(50)) }
            if let s = Self.screen(for: d.displayID) {
                let measured = s.frame.maxY - s.visibleFrame.maxY
                let room = menuInset
                menuBar = measured
                menuInset = max(room, measured)
                if CGFloat(d.heightPt) - menuInset < env.height {
                    // Taller than the room made for it: once more with the measured bar, so the window fits.
                    print("Virtual display menu bar is \(Int(measured)) pt, not \(Int(room)); recreating the display to fit.")
                    return try await ensureDisplay(atLeast: env)
                }
            }
        }

        // ScreenCaptureKit lists new displays a little after CoreGraphics does (SillDisplays.waitUntilListed, 3 s at most:
        // without Screen Recording this call has been seen to never return while a virtual display exists).
        let t1 = Date()
        guard await displays.waitUntilListed(d, as: .stage, timeout: 3) != nil else {
            destroyDisplay()
            throw Failure.notListedBySCK
        }
        Stats.shared.bump("vd.created")
        // The mode it came up at, not the one asked for: a display macOS kept at 1x read "@2×" here
        // until 2026-10-27 (the line before this one said so, "online but not at …").
        let b = d.bounds
        print("Virtual display \(Int(b.width))×\(Int(b.height)) pt @\(d.currentScale)× id \(d.displayID): created \(created) ms, online \(onlineMs) ms, "
              + "listed by ScreenCaptureKit after \(Self.ms(since: t1)) ms, menu bar \(Int(menuBar ?? menuInset)) pt\(menuBar == nil ? " (assumed)" : "")")
        if d.hdr { print(HDRPolicy.displayLine("a window's display", id: d.displayID, reference: VirtualDisplay.isReference, room: Self.room(of: d.displayID))) }
    }

    /// Every other display's frame, for a window that hangs over from one of them (StageRelease.hangsOver).
    private func otherDisplays(than stage: CGDirectDisplayID) -> [CGRect] {
        WindowCatalog.onlineDisplayIDs().filter { $0 != stage }.map { CGDisplayBounds($0) }
    }

    /// The ordinary windows on screen, front to back, by the size an eviction goes by.
    private static func onScreen() -> [(id: CGWindowID, pid: pid_t, app: String, frame: CGRect)] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return list.compactMap { info in
            guard (info[kCGWindowLayer as String] as? Int) == 0, (info[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let id = info[kCGWindowNumber as String] as? CGWindowID, let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid != getpid(),
                  let b = info[kCGWindowBounds as String] as? NSDictionary, let rect = CGRect(dictionaryRepresentation: b as CFDictionary),
                  rect.width >= 100, rect.height >= 100 else { return nil }
            return (id, pid, info[kCGWindowOwnerName as String] as? String ?? "?", rect)
        }
    }

    /// The staged window comes over the ones that hang over Sill's display from another (`evictForeignWindows` leaves them
    /// where they are): raised, with nothing activated. One it does not come over within `StageRelease.liftWait` would keep it
    /// from drawing and take its clicks: that one is moved aside, and goes back as Sill's display goes (`asideGoesBack`).
    func liftOver() async {
        guard let d = display, let p = placement else { return }
        func over() -> [(id: CGWindowID, pid: pid_t, app: String, frame: CGRect)] {
            let front = Self.onScreen()
            let ids = StageRelease.over(p.windowID, in: front.map { ($0.id, $0.frame) }, stage: CGDisplayBounds(d.displayID),
                                        others: otherDisplays(than: d.displayID))
            return front.filter { ids.contains($0.id) }
        }
        guard !over().isEmpty else { return }
        _ = WindowSizer.raise(p.element)
        let deadline = Date().addingTimeInterval(StageRelease.liftWait)
        while !over().isEmpty, Date() < deadline { try? await Task.sleep(for: .milliseconds(20)) }
        guard display === d, d.isAlive, placement?.windowID == p.windowID,
              let target = StageRelease.homeDisplay(stage: d.displayID, main: CGMainDisplayID(), online: WindowCatalog.onlineDisplayIDs()) else { return }
        for w in over() {
            guard let ax = WindowSizer.axWindow(pid: w.pid, frame: w.frame), !WindowSizer.isFullScreen(ax) else { continue }
            var home = WindowSizer.Placement(windowID: w.id, pid: w.pid, element: ax, originalFrame: w.frame, appName: w.app, title: "",
                                             displays: StageRelease.others(WindowSizer.displaysNow(), than: d.displayID))
            home.restoresSize = false
            let put = WindowSizer.homeFrame(size: w.frame.size, on: target)
            let err = WindowSizer.setPosition(ax, put.origin)
            print("\(p.appName)'s window did not come over a \(w.app) window that reaches onto Sill's display from \(Self.fmt(w.frame)); "
                  + "that one is at \(Self.fmt(put)) until Sill's display goes (\(WindowSizer.axErrorName(err)))")
            Stats.shared.bump("vd.aside")
            if err == .success, !aside.contains(where: { $0.home.windowID == w.id }) { aside.append((home, put)) }
        }
    }

    /// Sill's display (`gone`) went: what `liftOver` moved aside goes back to its place, once macOS has the displays at rest,
    /// unless it was moved again meanwhile. Not when another display of the stage's came at once (one made anew).
    private func asideGoesBack(_ gone: CGDirectDisplayID) {
        guard !aside.isEmpty else { return }
        Task { @MainActor [weak self] in
            var last = WindowSizer.displaysNow()
            let deadline = Date().addingTimeInterval(StageRelease.commitDeadline)
            while Date() < deadline {
                try? await Task.sleep(for: .milliseconds(Int(StageRelease.afterPoll * 1000)))
                let now = WindowSizer.displaysNow()
                if !now.contains(where: { $0.id == gone }), StageRelease.atRest(last: last, now: now, gone: gone) { break }
                last = now
            }
            guard let self, self.display == nil else { return }
            let back = self.aside
            self.aside = []
            for w in back {
                guard let live = WindowSizer.liveBounds(of: w.home.windowID, owner: w.home.pid), StageRelease.same(live, w.put) else { continue }
                let ok = self.sizer.restore(w.home)
                print((ok ? "Put" : "Could not put") + " a \(w.home.appName) window back at \(Self.fmt(w.home.originalFrame)).")
            }
        }
    }

    /// Sends every window that is not `keeping` off the virtual display to the main display (another one when
    /// the stage's is main), but one that hangs over from another display (StageRelease.hangsOver), which `liftOver` lifts
    /// the staged one over. Full-screen strangers cannot be moved and are only reported; the system's probe windows
    /// and anything too small to be a real window are ignored. With no other display (#426) nothing is moved, and
    /// one line says so for each display.
    func evictForeignWindows(keeping: CGWindowID? = nil) {
        guard let d = display else { return }
        guard let target = StageRelease.homeDisplay(stage: d.displayID, main: CGMainDisplayID(),
                                                    online: WindowCatalog.onlineDisplayIDs()) else {
            if saidNowhereToEvict != d.displayID { print(StageRelease.nowhereToEvictLine); saidNowhereToEvict = d.displayID }
            return
        }
        let bounds = CGDisplayBounds(d.displayID), others = otherDisplays(than: d.displayID)
        let keep = keeping ?? placement?.windowID
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return }
        let stagedOnScreen = placement.map { p in
            list.contains { ($0[kCGWindowNumber as String] as? CGWindowID) == p.windowID }
        } ?? false
        // The staged window in full screen has its toolbar beside it in a window of its own (CatalogWindows.isStrip): the
        // picture's, not a stranger.
        let stagedPlace = (placement?.windowID).flatMap { id in WindowSizer.liveBounds(of: id).map { frame in
            CatalogWindows.Placed(id: id, pid: placement?.pid ?? -1, title: placement?.title ?? "", listable: true, frame: frame)
        } }
        for info in list {
            guard (info[kCGWindowLayer as String] as? Int) == 0,
                  (info[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let id = info[kCGWindowNumber as String] as? CGWindowID, id != keep,
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid != getpid(),
                  let b = info[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: b as CFDictionary),
                  rect.width >= 100, rect.height >= 100, rect.intersects(bounds),
                  !StageRelease.hangsOver(rect, stage: bounds, others: others) else { continue }
            // When the staged window went off screen because the user clicked another native tab of the
            // same app (#366), that tab is the staged window now, not a stranger to evict.
            if keeping == nil, !stagedOnScreen, let p = placement, pid == p.pid { continue }
            let name = (info[kCGWindowName as String] as? String) ?? ""
            if name.lowercased().contains("layerprobe") { continue }
            if let staged = stagedPlace,
               CatalogWindows.isStrip(.init(id: id, pid: pid, title: name, listable: true, frame: rect), of: staged) { continue }
            let owner = (info[kCGWindowOwnerName as String] as? String) ?? "?"
            // The window just sent home may still be listed at its staged frame (see `lastReleased`):
            // judge it by its own element's live frame, not by matching the listed one.
            var known: (element: AXUIElement, frame: CGRect)?
            if let r = lastReleased, r.windowID == id, let f = WindowSizer.frame(of: r.element) {
                if !f.intersects(bounds) { continue }   // on its way home; the window list has not caught up
                known = (r.element, f)                  // still overlaps (the app kept a larger size): evict it
            }
            guard let ax = known?.element ?? WindowSizer.axWindow(pid: pid, frame: rect) else {
                // Which window, so a real stranger can be identified from the log.
                print("A \(owner) window sits on the virtual display and could not be matched to move it (window \(id) at \(Self.fmt(rect)))")
                continue
            }
            if WindowSizer.isFullScreen(ax) {
                print("A \(owner) window is full screen on the virtual display; it cannot be moved from here")
                continue
            }
            // Centre it by its live size: a stale listed rect would carry the staged size.
            let home = WindowSizer.homeFrame(size: (known?.frame ?? rect).size, on: target)
            let err = WindowSizer.setPosition(ax, home.origin)
            print("Moved a \(owner) window off the virtual display to \(Self.fmt(home)) (\(WindowSizer.axErrorName(err)))")
            Stats.shared.bump("vd.evicted")
        }
    }

    /// A full-screen window cannot be put back where it was: take it out of full screen first and
    /// wait (bounded) for it to be a normal window again. For the switch and deselect paths; the
    /// synchronous teardowns (Ctrl-C) cannot wait and let the window server place the window.
    func leaveFullScreenIfNeeded() async {
        guard let p = placement, WindowSizer.isFullScreen(p.element) else { return }
        _ = WindowSizer.perform(.fullScreen, element: p.element)
        let deadline = Date().addingTimeInterval(2.0)
        while Date() < deadline {
            if !WindowSizer.isFullScreen(p.element), WindowSizer.liveBounds(of: p.windowID) != nil { break }
            try? await Task.sleep(for: .milliseconds(100))
        }
        fullScreen = false
    }

    /// The staged window switched to another native tab (`window`, issue #366): same app, already on
    /// this virtual display at the staged frame. Adopts the new tab's window ID and element while
    /// keeping the tab group's original home frame on the real display, so the group is neither sent
    /// home nor re-moved.
    func adoptTab(_ window: SCWindow) -> Bool {
        guard let current = placement, let d = display, d.isAlive,
              let fresh = sizer.placement(for: window) else { return false }
        var adopted = fresh.homed(at: current.originalFrame)
        adopted.positionOnly = sizer.stageSizeWritable(adopted).map { !$0 } ?? current.positionOnly
        adopted.restoresSize = current.restoresSize
        placement = adopted
        EmergencySnapshot.set((adopted.element, adopted.originalFrame, adopted.restoresSize))
        catalog.stagedWindowID = adopted.windowID
        return true
    }

    // MARK: Teardown (synchronous, idempotent; the signal handler calls these)

    /// Puts the staged window back where it was and forgets it. The display stays.
    func releaseWindow() {
        captureGeneration += 1
        captureMembership = nil
        if let p = placement {
            returnGeneration &+= 1
            let ok = sizer.restore(p)
            print(ok ? "Requested restore of \(p.appName) — \(p.title) to \(Self.fmt(p.originalFrame))"
                     : "Could not restore \(p.appName) — \(p.title) to \(Self.fmt(p.originalFrame)); position not confirmed")
            Stats.shared.bump("vd.restored")
            lastReleased = (p.windowID, p.element)   // for the eviction scan that may follow at once
            homeward = (p, display?.displayID)        // for `releaseHome`: the display waits for it to leave
        }
        // The Mac cursor followed the device onto the virtual display: bring it back where it was
        // (or to the middle of the main display) so it is not stranded on a screen about to vanish.
        if mayWarp?() ?? true, let d = display, d.isAlive, let here = CGEvent(source: nil)?.location, CGDisplayBounds(d.displayID).contains(here) {
            let main = CGDisplayBounds(CGMainDisplayID())
            onWarp?()
            CGWarpMouseCursorPosition(cursorBefore ?? CGPoint(x: main.midX, y: main.midY))
        }
        cursorBefore = nil
        fullScreen = false
        placement = nil
        placedSize = nil
        askedSize = nil
        askedDest = nil
        captureRect = .zero
        catalog.stagedWindowID = nil
        EmergencySnapshot.set(nil)
    }

    /// Removes the display. Call `releaseWindow()` first while both displays exist, so the window
    /// goes exactly where it was instead of wherever the window server dumps it; `releaseHome` also
    /// waits for the window to have left. `note` ends the line ("Google Chrome home after 38 ms").
    func destroyDisplay(note: String? = nil) {
        endWait()
        captureGeneration += 1
        captureMembership = nil
        if let id = displays.remove(.stage) {
            print("Removed virtual display \(id)" + (note.map { " (\($0))" } ?? ""))
            asideGoesBack(id)
        }
    }

    /// Whether the display waits, empty, for the next pick.
    var waits: Bool { waiting != nil && display != nil && placement == nil }

    /// The window went home for the Desktop (`releaseHome(keepingDisplay: true)`): its display waits for the next one
    /// (StageWait), then goes. A wait under way goes on as it was: the Desktop starting again lengthens none.
    func waitForPick() {
        guard waiting == nil, display != nil, placement == nil else { return }
        waiting = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(StageWait.seconds))
            guard !Task.isCancelled, let self, self.waits else { return }
            self.destroyDisplay(note: "no window for \(Int(StageWait.seconds)) s")
        }
    }

    private func endWait() {
        waiting?.cancel()
        waiting = nil
    }

    /// Window home, then display gone, in one go: the teardowns (Quit, the signals, a shutdown mid-switch), which cannot
    /// wait. The ways out that go on running take `releaseHome`.
    func release() {
        releaseWindow()
        returnGeneration &+= 1
        homeward = nil
        homeCorrection?.task.cancel()
        homeCorrection = nil
        destroyDisplay()
    }

    /// Window home, then the display gone once the window server shows the window off it (StageRelease): the ways out
    /// that go on running (the Desktop or nothing picked, Virtual Display turned off, a staging or a capture that failed,
    /// the off-console view, a lock mid-switch). A window sent home from this display just before (a staging that failed
    /// sends it home itself) is waited for too. The display waits at most `StageRelease.commitDeadline`; once it has gone
    /// the window is watched for `StageRelease.afterLook` and put back once if macOS moved it. A teardown during the wait
    /// (Quit, a signal) removes the display itself, and this way out ends there. A pick of another window keeps the
    /// display when the first window has actually left it.
    func releaseHome() async { await releaseHome(keepingDisplay: false) }

    func releaseHome(keepingDisplay: Bool) async {
        homeCorrection?.task.cancel()
        homeCorrection = nil
        releaseWindow()
        guard let d = display, d.isAlive, let w = homeward, w.from == d.displayID else {
            if !keepingDisplay { destroyDisplay() }
            return
        }
        let generation = returnGeneration
        let p = w.placement
        let stageBounds = CGDisplayBounds(d.displayID)
        let t0 = Date()
        var settled: WindowSizer.Placement?      // where it came to rest, on its screen: the points may shift as the display goes
        var left = false
        while true {
            let listed = WindowSizer.liveBounds(of: p.windowID, owner: p.pid)
            let decision = StageRelease.decide(elapsed: Date().timeIntervalSince(t0), listed: listed,
                                               home: w.placement.originalFrame, stage: stageBounds)
            if case .remove(let off) = decision {
                left = off
                if off { settled = listed.map { w.placement.homed(at: $0, off: d.displayID) } }
                break
            }
            try? await Task.sleep(for: .milliseconds(Int(StageRelease.pollInterval * 1000)))
            // A teardown removed the display meanwhile (it is gone, or no longer this one), or a staging holds it again.
            guard display === d, d.isAlive, returnGeneration == generation, placement == nil,
                  !Task.isCancelled else { return }
        }
        let keep = keepingDisplay && left
        let displays = WindowSizer.displaysNow(), gone = d.displayID
        if !keep {
            destroyDisplay(note: left ? "\(p.appName) left after \(Self.ms(since: t0)) ms"
                                      : "\(p.appName) was still on it after \(Self.ms(since: t0)) ms")
            // Sill's display may have been the main one: macOS then moves the others back as it goes, and the home is read
            // once they are at rest (at once when it was not).
            var last = displays
            let t1 = Date()
            while Date().timeIntervalSince(t1) < StageRelease.commitDeadline {
                let now = WindowSizer.displaysNow()
                if StageRelease.atRest(last: last, now: now, gone: gone) { break }
                last = now
                try? await Task.sleep(for: .milliseconds(Int(StageRelease.afterPoll * 1000)))
            }
            guard returnGeneration == generation, placement == nil, !Task.isCancelled else { return }
        }
        let home = p.originalFrame
        func readHome() -> CGRect? {
            guard returnGeneration == generation, placement == nil, homeward?.placement.windowID == p.windowID,
                  !Task.isCancelled, !WindowSizer.isFullScreen(p.element),
                  let frame = WindowSizer.liveBounds(of: p.windowID, owner: p.pid),
                  !keep || StageRelease.leftStage(listed: frame, home: home, stage: stageBounds) else { return nil }
            let physicalDisplays = WindowSizer.displayFrames().filter { !keep || $0 != stageBounds }
            guard physicalDisplays.contains(where: { $0.intersects(home) }),
                  physicalDisplays.contains(where: { $0.intersects(frame) }) else { return nil }
            return frame
        }
        let restored = await StageRelease.confirmHome(home, restoreSize: p.restoresSize, read: readHome,
            size: { sizer.stageSize(p, to: $0) }, position: { sizer.stagePosition(p, to: $0) })
        guard returnGeneration == generation, placement == nil, !Task.isCancelled else { return }
        if let restored {
            settled = p.homed(at: restored, off: gone)
            print("Stage home for \(p.appName): asked \(Self.fmt(home)), read \(Self.fmt(restored))")
        }
        homeward = nil
        if !keep {
            let rested = settled, seen = WindowSizer.displaysNow()
            homeCorrection = (p.windowID, Task { @MainActor [weak self] in await self?.lookAfterRemoval(p, settled: rested, displays: seen, gone: gone) })
        }
    }

    /// After its display was removed, the window that left it is watched for `StageRelease.afterLook` and put back once if
    /// macOS moved it (or it never left in time). Not once it streams again (staged, or picked in regular mode, which may
    /// size it for a device) or is closed; another window staged meanwhile does not stop it. `displays`, as they were
    /// just before the display (`gone`) went: nothing is judged while macOS moves them (StageRelease.atRest).
    private func lookAfterRemoval(_ p: WindowSizer.Placement, settled: WindowSizer.Placement?, displays: [StageRelease.Display],
                                  gone: CGDirectDisplayID) async {
        let t0 = Date()
        var last = displays
        while Date().timeIntervalSince(t0) < StageRelease.afterLook {
            try? await Task.sleep(for: .milliseconds(Int(StageRelease.afterPoll * 1000)))
            if Task.isCancelled || placement?.windowID == p.windowID || catalog.stagedWindowID == p.windowID
                || catalog.activeWindowID == p.windowID || WindowSizer.isFullScreen(p.element) { return }
            let now = WindowSizer.displaysNow()
            defer { last = now }
            guard StageRelease.atRest(last: last, now: now, gone: gone) else { continue }
            let listed = WindowSizer.liveBounds(of: p.windowID, owner: p.pid)
            switch StageRelease.afterRemoval(listed: listed, settled: settled?.originalFrame, home: p.originalFrame) {
            case .stay: continue
            case .gone: return
            case .putBack:
                let ok = sizer.restore(p)
                print((ok ? "Put \(p.appName) — \(p.title) back at \(Self.fmt(p.originalFrame))"
                          : "Could not put \(p.appName) — \(p.title) back at \(Self.fmt(p.originalFrame))")
                      + ": macOS had moved it to \(listed.map(Self.fmt) ?? "?") as Sill's display went.")
                Stats.shared.bump("vd.putBack")
                return
            }
        }
    }

    /// The window server tore the display down (sleep, another display arriving): SillDisplays has forgotten it (its
    /// lost callback, for the stage's newest display alone: `destroy()` fires it too, and that is ignored there). The
    /// object is dead; the window is already on some real display, so put it where it belongs.
    private func displayLost() {
        let waited = waiting != nil          // empty, for the next pick (StageWait): nothing streamed from it, so nothing starts again
        endWait()
        releaseWindow()
        Stats.shared.bump("vd.lost")
        asideGoesBack(kCGNullDirectDisplay)
        if !waited { onLost?() }
    }

    /// Last resort from `atexit`, on any thread, with no main-actor state: the window's element and
    /// original frame were snapshotted when it was placed. The display dies with the process.
    nonisolated static func emergencyRestore() {
        guard let snapshot = EmergencySnapshot.take() else { return }
        let (element, frame, restoresSize) = snapshot
        var origin = frame.origin, size = frame.size
        guard let pos = AXValueCreate(.cgPoint, &origin) else { return }
        AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, pos)
        guard restoresSize, let sz = AXValueCreate(.cgSize, &size) else { return }
        AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, sz)
        AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, pos)
    }
}

/// The staged window's way home, readable from any thread at exit. Not on the main actor on
/// purpose: `atexit` handlers run wherever `exit` was called.
private enum EmergencySnapshot {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var value: (AXUIElement, CGRect, Bool)?

    static func set(_ v: (AXUIElement, CGRect, Bool)?) { lock.lock(); value = v; lock.unlock() }
    static func take() -> (AXUIElement, CGRect, Bool)? { lock.lock(); defer { value = nil; lock.unlock() }; return value }
}
