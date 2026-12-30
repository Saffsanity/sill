import Foundation
import AppKit
import IOKit
import ScreenCaptureKit
import ImageIO
import UniformTypeIdentifiers
import StreamProtocol

/// Knows what is on the Mac: the on-screen windows, a small JPEG thumbnail of each, app icons,
/// and the installed apps for the drawer. Everything here runs on the main actor; callbacks fire
/// there too and the coordinator forwards to the network.
///
/// Idle means idle: with no client connected nothing here runs on a timer. The window list is
/// read once at startup (the coordinator's `refreshWindows()`, so the CLI can print a count) and
/// then only while at least one client is connected, every `pollInterval`, together with the
/// thumbnails. The installed-app scan runs at startup, off the main thread, and looks at the Mac's
/// other volumes when a device connects, again when they changed (`lookAtVolumesIfDue`, #370). So
/// after a spell with no client the last look can be hours old and its display gone: the coordinator
/// looks again before it builds a capture from it (CatalogLook, `lookAge`).
@MainActor
final class WindowCatalog {
    private(set) var windows: [SCWindow] = []
    private(set) var infos: [WindowInfo] = []
    /// `infos` with the windows minimized to the Dock among them, each in the place it had (Noah, 2026-12-23): what a device's
    /// list has. Nothing here that streams, launches or restores a window goes by these: a minimized one is on no screen and
    /// has to come out of the Dock first (`minimized`, the coordinator's `bringOutOfDock`).
    private(set) var listed: [WindowInfo] = [] {
        didSet {
            // A device forgets the thumbnail of a window that left its list: one that comes back needs it anew.
            let ids = Set(listed.map(\.id))
            for id in thumbStamps.keys where !ids.contains(id) { thumbStamps[id] = nil }
            thumbsSent.formIntersection(ids)
        }
    }
    /// The minimized windows of `listed`, as ScreenCaptureKit gave them when they were first seen so.
    private(set) var minimized: [CGWindowID: SCWindow] = [:]
    /// The minimized windows a look asked ScreenCaptureKit for, listed or not (CatalogWindows.asksForAll).
    private var minimizedAsked: Set<CGWindowID> = []
    /// The Mac's Spaces at the last look (nil where the window server does not say), and which displays' full screen a device
    /// picked: what the Desktop button goes back from (DesktopReturn).
    private(set) var spaces: MacSpaces?
    var desktopReturn = DesktopReturn()
    private(set) var display: SCDisplay?
    /// The successful raw look, before the thumbnail policy drops menus, sheets and small windows: what a
    /// window staged on the virtual display is judged by (StageCaptureWindows, issue #331).
    /// A failed read leaves the previous snapshot intact; it never means an empty allowlist.
    struct CaptureSnapshot {
        let windows: [SCWindow]
        let startedAt: ContinuousClock.Instant

        static func plain(_ window: SCWindow) -> StageCaptureWindows.Window {
            StageCaptureWindows.Window(id: window.windowID, owner: window.owningApplication.map(plain))
        }

        static func plain(_ app: SCRunningApplication) -> StageCaptureWindows.Application {
            StageCaptureWindows.Application(pid: app.processID, bundleID: app.bundleIdentifier)
        }

        /// Every running copy of `window`'s app, as LaunchServices lists them: the same answer at staging (a look
        /// at every window) and at each poll (a look at the on-screen ones), whatever the copies show. Not the
        /// look's own `applications`, which follow its windows: an app with nothing on screen can be missing from
        /// an on-screen look (`resolveOwnApplication`), and with the other copy hidden or minimized the two
        /// judgements would disagree at every poll, a restart of the capture every 2 s.
        static func copies(of window: SCWindow) -> [StageCaptureWindows.Application] {
            guard let id = window.owningApplication?.bundleIdentifier, !id.isEmpty else { return [] }
            return NSRunningApplication.runningApplications(withBundleIdentifier: id).map {
                StageCaptureWindows.Application(pid: $0.processIdentifier, bundleID: id)
            }
        }

        func membership(for selected: SCWindow) -> StageCaptureWindows {
            // Preparation reads the full list; polling usually reads only on-screen windows. Judge
            // both alike, or an off-screen auxiliary window would cause a restart every poll.
            StageCaptureWindows(selected: Self.plain(selected), applications: Self.copies(of: selected),
                                windows: windows.filter { $0.isOnScreen }.map(Self.plain))
        }
    }
    private(set) var captureSnapshot: CaptureSnapshot?
    /// Sill's fallback display exists and is not being released: the Desktop's display is it, before a real one, so
    /// the Desktop stays on it through a real screen's two seconds (HeadlessDesktopPolicy.Watch) and moves once, when
    /// it goes (the coordinator's).
    var keepsSills = false
    private(set) var installedApps: [AppInfo] = []
    /// This process as ScreenCaptureKit lists it, from the last look: the Desktop stream leaves it
    /// out, so Sill's own windows (the pairing code above all) never reach a device. Nil when it
    /// is not listed (the CLI has no windows; see `resolveOwnApplication`).
    private(set) var ownApplication: SCRunningApplication?
    /// When the last look (`refreshWindows`) landed, on the clock that keeps counting while the Mac
    /// sleeps. Nil before the first. A capture is built from the look only while it will do
    /// (CatalogLook, the coordinator's `lookAgainIfStale`): after a spell with no device it can be a
    /// day old, its display gone (the black screen of 2026-10-28).
    private(set) var lookedAt: ContinuousClock.Instant?
    /// Seconds since the last look, nil before the first.
    var lookAge: TimeInterval? { lookedAt.map { CatalogLook.seconds(ContinuousClock.now - $0) } }

    /// Fires when the window list changes (new, closed, retitled, resized, reordered).
    var onWindowsChanged: (([WindowInfo]) -> Void)?
    /// Fires after every poll's window-list read (each `pollInterval` while a client is connected),
    /// changed or not: the Desktop's menus follow the frontmost app, and an app's menus that did
    /// not answer are read again (StreamCoordinator's `menusPolled`).
    var onPolled: (@MainActor () -> Void)?
    /// A fresh thumbnail for one window.
    var onThumbnail: ((UInt32, Data) -> Void)?
    /// An icon we have not announced yet (running or installed app). Only fires while a client is
    /// connected; with none it is just stored, and `allIcons` hands it to the next client.
    var onNewIcon: ((String, Data) -> Void)?
    /// The installed-app scan finished (it runs in the background after launch). A client that
    /// connected before this saw an empty "All apps" list; the coordinator re-sends it. Again when a
    /// later look changed the list: the volumes read, or a volume mounted or gone (#370).
    var onInstalledAppsReady: (([AppInfo]) -> Void)?

    /// Thumbnails cost a screenshot per window; only take them while someone is looking. They are
    /// taken inside the client-driven poll, so with `clientCount == 0` none are taken regardless.
    /// Setting this to true (even when already true) means "someone new is looking": the next
    /// pass re-sends every thumbnail, and it runs right away. The coordinator sets it in its
    /// client-connected callback, i.e. once the connection is ready and just before it sends the
    /// catalog, so the new client gets the list and icons first and then every thumbnail.
    var thumbnailsWanted = false {
        didSet { if thumbnailsWanted && clientCount > 0 { resendAllThumbnails() } }
    }

    /// This Mac's screen is locked (the coordinator's reading; LockPolicy, docs/locked-mac-plan.md): no
    /// thumbnail is taken, and none that a capture under way brings back is sent, no new icon goes out
    /// and the installed apps are not sent when their scan ends (`allIcons` and `installedApps` keep
    /// them for the unlock, which the coordinator sends). The window list is still read, so the unlock
    /// finds the windows as they are. Unlocked again: every thumbnail is taken and sent afresh.
    var locked = false {
        didSet { if oldValue && !locked { resendAllThumbnails() } }
    }
    /// The lock's gate now (SessionLock's, set on its own queue the moment a witness says locked): asked
    /// before each thumbnail, so none is taken after the lock even before the coordinator has set `locked`.
    var isLocked: () -> Bool = { false }
    /// Locked by either: what this catalog withholds by.
    private var withholding: Bool { locked || isLocked() }
    /// What `locked` withheld from the devices that were connected: the icons announced meanwhile, and
    /// whether the installed apps' scan ended meanwhile (`takeWithheld`).
    private var withheldIcons: [String] = []
    private var appsWithheld = false

    /// What was withheld while locked, once: the coordinator sends it at the unlock to the devices that
    /// were connected before the lock (one that connected while locked gets every icon and the apps).
    func takeWithheld() -> (icons: [(bundleID: String, png: Data)], apps: Bool) {
        defer { withheldIcons = []; appsWithheld = false }
        return (withheldIcons.compactMap { id in icons[id].map { (id, $0) } }, appsWithheld)
    }

    /// Connected clients, from the server. 0→N starts polling (with an immediate pass); N→0 stops
    /// it, so an idle host makes no ScreenCaptureKit calls at all.
    ///
    /// Ordering on connect: the server reports the new count when it admits the connection (at
    /// ready, once its origin passed), just before the coordinator's `sendCatalog` runs. The pass
    /// started here awaits `SCShareableContent` (tens of ms), so it usually finishes after
    /// `sendCatalog` has already sent the list as of the last look. That is fine: when the fresh
    /// list differs, `onWindowsChanged` fires and the coordinator broadcasts it, so the client is
    /// at most one round trip stale, never a poll interval. If the refresh lands before ready,
    /// `sendCatalog` simply sends the fresh list. New icons found by that pass are broadcast, and
    /// also stored first, so `allIcons` covers a client that was not ready for the broadcast.
    var clientCount = 0 {
        didSet {
            guard clientCount != oldValue else { return }
            Stats.shared.activeClients = clientCount
            if oldValue == 0 && clientCount > 0 {
                devicesArrived()
                startPolling()
            } else if oldValue > 0 && clientCount == 0 {
                devicesLeftAt = .now
                stopPolling()
            } else if clientCount > oldValue {
                resendAllThumbnails()      // another client joined; it has no thumbnails yet
            }
        }
    }

    /// The window being streamed, if the coordinator tells us. Its thumbnail refreshes every pass
    /// because its contents are the ones changing. Nil is fine: it is then treated like any other.
    var activeWindowID: UInt32?

    /// The Desktop's stop a device stepped to (kind 47, DesktopDisplays), by its UUID: kept across sleeps,
    /// where a display's ID can change, while a device is connected and for DesktopDisplays.choiceGrace
    /// after the last one left (`clientCount`), so a reconnect or a move to the cable comes back to it and a
    /// later session begins on the main display. Nil until a device steps; while its display is unplugged
    /// the Desktop is on the main display, and back on it when it returns.
    private(set) var desktopDisplayUUID: String?
    /// When the last device left, on the clock that keeps counting while the Mac sleeps: the choice's span.
    private var devicesLeftAt: ContinuousClock.Instant?
    /// The Desktop's stops from the last look, in the cycle's order (DesktopDisplays.candidates: the main
    /// display first, never Sill's own display or macOS's stand-in, one per mirror set): the window list's
    /// `desktopDisplays`, `desktopDisplay` and `desktopDisplayNames`.
    private(set) var desktopCandidates: [DesktopDisplays.Display] = []
    /// The stop the Desktop shows, or comes back to while a window streams: `display`'s ID, or a test
    /// host's stop's (`testDisplays`). Nil with no display at all.
    private(set) var desktopDisplayID: UInt32?
    /// The displays the last look listed, which the stops are chosen among (where PR #200 puts its pool:
    /// a real display, else Sill's, else macOS's stand-in; never the stage's display, nor one gone, by role:
    /// HeadlessDesktopPolicy.pool and `headlessKind`).
    private var lookedDisplays: [SCDisplay] = []
    /// The Desktop on the main display alone (DesktopDisplays.resolve's `mainOnly`): this Mac locked, or
    /// another user on its screen (the coordinator's lock reading). The choice is kept, and the Desktop
    /// goes back to it when this is cleared.
    var mainOnly = false {
        didSet { if mainOnly != oldValue { resolveDesktopDisplay() } }
    }
    /// The displays the stage made this run (VirtualStage: a picked window's own display), by ID: never one of the
    /// Desktop's stops, also once one has gone and reads no monitor (vendor 0xFFFFFFFF) while an old look still lists it
    /// (DesktopDisplays.role). Kept for the run; an ID that now reads another display's identity is that display.
    var stageDisplayIDs: Set<CGDirectDisplayID> = []
    /// Of two displays Sill's Desktop has for a moment, the one that is not its stop (SillDisplays.makeInPlace: Color changed): the new
    /// one until its windows are on it, then the old one, gone or not. None of the Desktop's displays. Kept for the run.
    var setAside: Set<CGDirectDisplayID> = []
    /// TEST ONLY (SILL_TEST_DISPLAYS on a --synthetic host, DesktopDisplaysHook): the stops a test host
    /// lists in place of this Mac's displays, the first its main display. Nil on every other host.
    var testDisplays: [DesktopDisplays.Display]? {
        didSet { resolveDesktopDisplay() }
    }
    /// The Virtual Desktop's stop (phase 2b, the coordinator's: its switch on and this Mac able to make it): the stops end
    /// with it (DesktopDisplays.candidates' `virtualDesktop`), listed before its display exists; a step onto it makes it.
    var virtualDesktopStop = false {
        didSet { if virtualDesktopStop != oldValue { resolveDesktopDisplay() } }
    }
    /// Sill's display is the Virtual Desktop (VirtualDesktopLife's role, the coordinator's): a look keeps it beside the real
    /// screens among the displays the Desktop may stream (HeadlessDesktopPolicy.pool's `virtualDesktop`), so its stop has
    /// its display from the next look on.
    var sillsAsVirtualDesktop = false
    /// The Desktop's stops, which one it shows, or their names changed: the list goes out again, and a
    /// Desktop streaming another display restarts on the one it shows now.
    var onDesktopDisplaysChanged: (() -> Void)?

    /// `--virtual-display`: the window the coordinator has moved onto the virtual display. Set right
    /// after a successful placement, cleared on release. If ScreenCaptureKit stops treating it as
    /// on-screen there (unverified), it is fetched from the full window list so its tile stays in
    /// the client's bar and the coordinator can still find it.
    var stagedWindowID: CGWindowID?

    /// A window in the plain values CatalogWindows judges it by.
    static func plain(_ w: SCWindow) -> CatalogWindows.Window {
        CatalogWindows.Window(title: w.title, appName: w.owningApplication?.applicationName,
                              bundleID: w.owningApplication?.bundleIdentifier,
                              pid: w.owningApplication?.processID ?? -1, layer: w.windowLayer,
                              width: Double(w.frame.width), height: Double(w.frame.height))
    }

    /// A window as the rules of full screen judge it (CatalogWindows.look).
    static func placed(_ w: SCWindow) -> CatalogWindows.Placed {
        CatalogWindows.Placed(id: w.windowID, pid: w.owningApplication?.processID ?? -1, title: w.title ?? "",
                              listable: CatalogWindows.lists(plain(w), ownPID: ownPID), frame: w.frame)
    }

    /// Every window the window server has, on a screen or not, as those rules judge it: where the Spaces cannot be read
    /// (SpaceReader), whether one in full screen is on no screen, before ScreenCaptureKit is asked for them all.
    static func everyWindow() -> [CatalogWindows.Placed] {
        guard let list = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return [] }
        return list.compactMap { info in
            guard let id = info[kCGWindowNumber as String] as? CGWindowID, let pid = info[kCGWindowOwnerPID as String] as? pid_t,
                  let b = info[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: b as CFDictionary) else { return nil }
            let title = info[kCGWindowName as String] as? String ?? ""
            // The window server's list has no bundle identifier: a helper's window it lets through is judged again by
            // ScreenCaptureKit's (`placed`).
            let plain = CatalogWindows.Window(title: title, appName: info[kCGWindowOwnerName as String] as? String, bundleID: "unknown",
                                              pid: pid, layer: info[kCGWindowLayer as String] as? Int ?? -1,
                                              width: Double(frame.width), height: Double(frame.height))
            return CatalogWindows.Placed(id: id, pid: pid, title: title, listable: CatalogWindows.lists(plain, ownPID: ownPID), frame: frame)
        }
    }

    /// The windows in the Mac's own full screen, each with its part of its display (global points), and those listed
    /// though no screen shows them, from the last look (CatalogWindows.look): a window in full screen while another Space
    /// shows, the windows of a desktop an app in full screen covers, and the one a device watches while its Space does not
    /// show. A window's own Space may have come or gone since: `Self.isOnScreen` asks now.
    private(set) var fullScreen: [CGWindowID: CGRect] = [:]
    private(set) var away: Set<CGWindowID> = []
    /// The desktop each display showed last (MacSpaces.desktops): the one an app's full screen covers.
    private(set) var lastDesktops: [String: UInt64] = [:]
    /// Every display of the last look, Sill's own too: where a window in full screen is.
    private var everyDisplay: [SCDisplay] = []
    /// The last thumbnail taken of each window: sent again for one no screen shows, which draws nothing new meanwhile.
    private var pictures: [CGWindowID: Data] = [:]

    /// A device picked `window`, in the Mac's full screen (the coordinator's `select`), its Space not brought yet: read now, as
    /// the last look can be two seconds old, which desktop its display shows and its windows there, front to back.
    func openingFullScreen(_ window: CGWindowID) {
        guard !Self.screenless, let now = SpaceReader.read() else { return }
        spaces = now
        lastDesktops = now.desktops(after: lastDesktops)
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let front = list.filter { $0[kCGWindowLayer as String] as? Int == 0 }.compactMap { $0[kCGWindowNumber as String] as? CGWindowID }
        desktopReturn.picked(window, in: now, front: front)
    }

    /// The windows of `window`'s app on `display`, menus, sheets and its toolbar in full screen included, and no other
    /// app's: how the stage shows a staged window on Sill's display (VirtualStage.captureFilter), for one in the Mac's own
    /// full screen on a screen of the Mac's. With another copy of the app running (issue #331), the whole display but
    /// Sill's windows and macOS's own, for the app's filter goes by the bundle identifier; in full screen no other app has
    /// a window there.
    func appFilter(for window: SCWindow, on display: SCDisplay) async -> SCContentFilter {
        let look = captureSnapshot ?? CaptureSnapshot(windows: [], startedAt: .now)
        if look.membership(for: window).filter == .display,
           let content = await Self.shareableContent(excludingDesktopWindows: false, onScreenWindowsOnly: false, timeout: 3) {
            return Self.wholeDisplay(display, content).filter
        }
        return window.owningApplication.map { SCContentFilter(display: display, including: [$0], exceptingWindows: []) }
            ?? SCContentFilter(display: display, including: [window])
    }

    /// All of `display` but this process's windows and macOS's own interface (StageCaptureWindows.leavesOut), from
    /// `content`, a look at every app; how many apps that leaves out.
    static func wholeDisplay(_ display: SCDisplay, _ content: SCShareableContent) -> (filter: SCContentFilter, leftOut: Int) {
        // This process's own windows are left out by its application, which its status item or any window of it
        // lists (`resolveOwnApplication`'s two places); the CLI has none to leave out.
        var apps = content.applications
        if let own = content.windows.first(where: { isOwn($0) })?.owningApplication,
           !apps.contains(where: { $0.processID == own.processID }) { apps.append(own) }
        let leftOut = apps.filter { StageCaptureWindows.leavesOut(.init(pid: $0.processID, bundleID: $0.bundleIdentifier), ownPID: ownPID) }
        return (SCContentFilter(display: display, excludingApplications: leftOut, exceptingWindows: []), leftOut.count)
    }

    /// The display with most of `rect` on it, from the last look.
    func display(holding rect: CGRect) -> SCDisplay? {
        func share(_ d: SCDisplay) -> CGFloat { let i = d.frame.intersection(rect); return i.isNull ? 0 : i.width * i.height }
        return everyDisplay.max { share($0) < share($1) }.flatMap { share($0) > 0 ? $0 : nil }
    }

    /// Whether a screen shows the window now (the window server's word; about 0.1 ms).
    nonisolated static func isOnScreen(_ id: CGWindowID) -> Bool { PointerWatch.windowState(of: id)?.onScreen ?? false }

    /// A window's identity and frame for spotting a macOS native tab switch (#366).
    static func tab(_ w: SCWindow) -> CatalogWindows.Tab {
        CatalogWindows.Tab(id: w.windowID, pid: w.owningApplication?.processID ?? -1,
                           x: Double(w.frame.origin.x), y: Double(w.frame.origin.y),
                           width: Double(w.frame.width), height: Double(w.frame.height))
    }

    /// The last look's windows, and the native tab switches still to follow (`oldID -> newID`, #366):
    /// each while its new tab is on the screen and its old window off it, or streams (CatalogWindows.
    /// mergedSwaps). The coordinator takes the streamed window's (`followTabSwap`).
    private var lastTabs: [CatalogWindows.Tab] = []
    var tabSwaps: [CGWindowID: CGWindowID] = [:]
    /// The window a device watches on its way out of the Mac's full screen, and what macOS shows in its place meanwhile.
    private(set) var fullScreenExit = FullScreenExit()

    /// The MacBook's own screen in points, as the last look that saw it had it, kept in the preferences so a relaunch
    /// with the lid already closed still knows it (#200's). Sill's display for a Mac with no working screen is the
    /// device's size since 2026-11-18 (VirtualDesktopSize); this is kept for phase 3's choice "Same as this Mac's
    /// screen", and written only by Sill.app (`remembersBuiltIn`), never into the CLI's defaults (the assessment's
    /// defect 10).
    static var lastBuiltIn: (widthPt: Int, heightPt: Int)? {
        guard let a = UserDefaults.standard.array(forKey: builtInKey) as? [Int], a.count == 2 else { return nil }
        return (a[0], a[1])
    }
    private static let builtInKey = "lastBuiltInDisplayPoints"
    private static func rememberBuiltIn(widthPt: Int, heightPt: Int) {
        guard widthPt > 0, heightPt > 0, lastBuiltIn.map({ $0 == (widthPt, heightPt) }) != true else { return }
        UserDefaults.standard.set([widthPt, heightPt], forKey: builtInKey)
    }
    /// Whether a look writes `lastBuiltIn` (Sill.app's coordinator sets it; the CLI never does).
    var remembersBuiltIn = false
    /// The owners whose left-out windows Sill.log has named (CatalogWindows.leftOutLines): once each.
    private var leftOutNamed: Set<String> = []

    /// Window list and thumbnails, while a client is connected.
    static let pollInterval: Duration = .seconds(2)
    /// A window whose `WindowInfo` (title, app, size) has not changed since its last thumbnail,
    /// and which is not the active source, is re-shot only this often. Most windows on a Mac are
    /// static; re-screenshotting them every pass is the bulk of the catalog's cost in use.
    static let staticThumbnailInterval: Duration = .seconds(6)

    private var seenOrder: [UInt32] = []
    private var icons: [String: Data] = [:]
    private var announcedIcons: Set<String> = []
    private var started = false

    private var pollTask: Task<Void, Never>?
    /// The poll loop's current sleep, separate so a kick can end it early without cancelling the loop.
    private var sleeper: Task<Void, Never>?
    /// Set by a kick that arrives mid-pass: run another pass instead of sleeping.
    private var passOwed = false
    /// What each window looked like when its thumbnail was last taken, and when.
    private var thumbStamps: [UInt32: (info: WindowInfo, at: ContinuousClock.Instant, media: CFTimeInterval)] = [:] {
        didSet { if thumbStamps.isEmpty { thumbsSent = [] } }
    }
    /// The windows whose newest thumbnail (`pictures`) every device has: forgotten with the stamps, as a device joins.
    private var thumbsSent: Set<UInt32> = []
    /// When the streamed picture last changed (CACurrentMediaTime; HEVCEncoder.repaintedAt); nil when nothing tells.
    var streamRepaintedAt: (() -> CFTimeInterval?)?
    /// Refreshes can overlap (startup call plus the first poll); only the newest result applies.
    private var refreshSeq = 0
    private var appliedSeq = 0
    /// A look at the windows is waited for at most `lookAnswer` (AnswerWithin; CaptureRestart): a capture service that
    /// stopped answering left every look, and the switch that awaited one, waiting for good. While one is unanswered past
    /// its wait, no other is asked for `lookQuiet` (its late answer, if it comes, ends that sooner), so unanswered calls
    /// do not pile up two seconds apart. `lookAnswered`: the last look answered (false while one is unanswered).
    static let lookAnswer: TimeInterval = 5
    static let lookQuiet: TimeInterval = 30
    private var lookUnansweredSince: ContinuousClock.Instant?
    private(set) var lookAnswered = true

    static let ownPID = ProcessInfo.processInfo.processIdentifier

    /// TEST ONLY (SILL_TEST_NO_SCREEN=1 on a --synthetic host, set by the coordinator): the catalog
    /// never touches ScreenCaptureKit: no window list (it stays empty), no thumbnails, no display
    /// lookup, so a test host that an agent runs with a client connected asks macOS for no screen
    /// recording (every ScreenCaptureKit call is checked against the responsible app's grant, and
    /// macOS reminds the person about it once a month and after every rebuilt binary). The Desktop
    /// is the test pattern anyway. Read off the main actor by the bounded lookup below.
    nonisolated(unsafe) static var screenless = false

    /// Starts the installed-app scan, and polling if a client is already connected. `volumes`: the
    /// scan also reads the volumes of one's own (InstalledApps) once a device connects, not on a test
    /// host. Does not read the window list itself: the coordinator awaits `refreshWindows()` right after.
    func start(volumes: Bool) {
        guard !started else { return }
        started = true
        scanInstalledApps(volumes: volumes)
        if clientCount > 0 { startPolling() }
    }

    func window(id: UInt32) -> SCWindow? { windows.first { $0.windowID == id } }

    /// `window(id:)`, else one look at every window the system knows (on-screen or not). The
    /// coordinator uses it for the staged window, whose SCWindow must be fresh after the move: the
    /// probe refetched too before capturing on the virtual display. Never one of Sill's own
    /// windows, as in the catalog: a device may name any window ID in a pick, and one just above
    /// the newest it knows could be the pairing window with its code.
    func resolveWindow(id: UInt32) async -> SCWindow? {
        if let w = window(id: id) { return w }
        guard let all = await Self.shareableContent(excludingDesktopWindows: false, onScreenWindowsOnly: false, timeout: 3) else { return nil }
        return all.windows.first { $0.windowID == id && !Self.isOwn($0) }
    }

    /// `ownApplication`, else one look at every window (on screen or not) for this process. The
    /// on-screen look can miss Sill while it shows nothing on screen: its status item's window
    /// leaves the list while a full-screen app hides the menu bar, and a Desktop stream started
    /// then would leave nothing out, so a pairing window opened later would reach the devices. Nil
    /// when this process has no window at all (the CLI).
    func resolveOwnApplication() async -> SCRunningApplication? {
        if let own = ownApplication { return own }
        guard let all = await Self.shareableContent(excludingDesktopWindows: false, onScreenWindowsOnly: false, timeout: 3) else { return nil }
        return all.applications.first { $0.processID == Self.ownPID }
            ?? all.windows.first { Self.isOwn($0) }?.owningApplication
    }

    /// One of this process's own windows (Settings, the log, the pairing window with its code).
    static func isOwn(_ w: SCWindow) -> Bool { w.owningApplication?.processID == ownPID }

    /// This process's own window `number`, on screen: a device's Get Files' Open panel, the one window of Sill's a Desktop's
    /// capture ever takes in (PickPanel). Looked for until `seconds` have passed, as a panel's window comes up a moment after
    /// it opens; nil when macOS does not list it.
    func ownWindow(_ number: CGWindowID, within seconds: TimeInterval = 2) async -> SCWindow? {
        guard number != 0, !Self.screenless else { return nil }
        let start = ContinuousClock.now
        while true {
            if let all = await Self.shareableContent(excludingDesktopWindows: false, onScreenWindowsOnly: true, timeout: 2),
               let w = all.windows.first(where: { $0.windowID == number && Self.isOwn($0) }) { return w }
            guard CatalogLook.seconds(ContinuousClock.now - start) < seconds else { return nil }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    /// The displays macOS has active now (connected, awake, drawable; Sill's own virtual display too
    /// while it exists), by ID: what the last look's display is judged against before a capture is
    /// built from it (CatalogLook). No ScreenCaptureKit call. Empty when the call fails.
    nonisolated static func activeDisplayIDs() -> [UInt32] {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &ids, &count) == .success else { return [] }
        return Array(ids.prefix(Int(count)))
    }

    /// The displays macOS has online now: the active ones and those asleep (a display asleep is online, not
    /// active), by ID. No ScreenCaptureKit call. Empty when the call fails.
    nonisolated static func onlineDisplayIDs() -> [UInt32] {
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetOnlineDisplayList(count, &ids, &count) == .success else { return [] }
        return Array(ids.prefix(Int(count)))
    }

    /// Whether a MacBook's lid is closed, by the lid's own sensor (IOPMrootDomain's AppleClamshellState): false with
    /// it open, and on a Mac with no lid, which has no such property. About 10 µs a read.
    nonisolated static func lidClosed() -> Bool { rootDomainFlag("AppleClamshellState") }

    /// Whether macOS may not sleep this Mac at all (`pmset disablesleep 1`: IOPMrootDomain's SleepDisabled), the one
    /// case where a closed lid's own screen keeps working (HeadlessDesktopPolicy.countsAsScreen, #517). False when the
    /// property is missing.
    nonisolated static func sleepDisabled() -> Bool { rootDomainFlag("SleepDisabled") }

    /// A yes-or-no property of IOPMrootDomain, false when it or the property is missing.
    private nonisolated static func rootDomainFlag(_ key: String) -> Bool {
        let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard root != 0 else { return false }
        defer { IOObjectRelease(root) }
        return (IORegistryEntryCreateCFProperty(root, key as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue() as? Bool) ?? false
    }

    /// The displays as `LockPolicy.displaysLine` counts them, read now ("Sill's": the stage's and the Desktop's, by their
    /// identities; off the main actor, so not by the IDs the stage made, which only a gone display needs).
    nonisolated static func displaysLine() -> String {
        let online = onlineDisplayIDs()
        let kinds = online.map { HeadlessDesktopPolicy.kind(role(of: $0, madeByStage: false), online: true) }
        return LockPolicy.displaysLine(online: online.count, active: activeDisplayIDs().count,
                                       asleep: online.filter { CGDisplayIsAsleep($0) != 0 }.count,
                                       sills: kinds.filter { $0 == .sills || $0 == .stage }.count,
                                       standIn: kinds.filter { $0 == .standIn }.count)
    }

    /// A display's role (DesktopDisplays.role) by what CoreGraphics reads of its ID now: its vendor and product, and
    /// `madeByStage`, whether the stage made this ID this run (a display it removed reads no monitor, 0xFFFFFFFF).
    nonisolated static func role(of id: CGDirectDisplayID, madeByStage: Bool) -> DesktopDisplays.Role {
        DesktopDisplays.role(vendor: CGDisplayVendorNumber(id), product: CGDisplayModelNumber(id), madeByStage: madeByStage)
    }

    /// A display's role, with the IDs the stage made this run (`stageDisplayIDs`).
    func role(of id: CGDirectDisplayID) -> DesktopDisplays.Role {
        Self.role(of: id, madeByStage: stageDisplayIDs.contains(id))
    }

    /// What Sill's Desktop display rules make of a display (HeadlessDesktopPolicy.kind): by its role, and nothing of
    /// one that has gone (a gone display's ID reads online -1).
    func headlessKind(of id: CGDirectDisplayID) -> HeadlessDesktopPolicy.Kind {
        HeadlessDesktopPolicy.kind(role(of: id), online: CGDisplayIsOnline(id) > 0 && !setAside.contains(id))
    }

    /// `SCShareableContent`, but never for longer than `timeout`. Measured 2026-09-22: in a process
    /// without Screen Recording the call never returned once a virtual display existed (it returns
    /// promptly, with no windows, without one). The virtual-display paths use this so a hang there
    /// costs seconds and a fallback, not the coordinator's `switching` flag for good. The default
    /// path's `refreshWindows` keeps the plain call it always had.
    nonisolated static func shareableContent(excludingDesktopWindows: Bool, onScreenWindowsOnly: Bool, timeout: TimeInterval) async -> SCShareableContent? {
        if screenless { return nil }                 // TEST ONLY: ScreenCaptureKit never asked
        final class Once: @unchecked Sendable {
            private let lock = NSLock(); private var done = false
            func first() -> Bool { lock.lock(); defer { lock.unlock() }; if done { return false }; done = true; return true }
        }
        let once = Once()
        return await withCheckedContinuation { (c: CheckedContinuation<SCShareableContent?, Never>) in
            SCShareableContent.getExcludingDesktopWindows(excludingDesktopWindows, onScreenWindowsOnly: onScreenWindowsOnly) { content, _ in
                if once.first() { c.resume(returning: content) }
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) {
                if once.first() { c.resume(returning: nil) }   // the late answer, if any, is dropped
            }
        }
    }

    /// Every icon we know, for a client that just connected.
    var allIcons: [(bundleID: String, png: Data)] { icons.map { ($0.key, $0.value) } }

    // MARK: Polling (only while a client is connected)

    private func startPolling() {
        guard started, pollTask == nil else { return }
        thumbStamps = [:]
        // A look from before a spell with no device is none to judge a tab switch by: anything happened
        // meanwhile (a tab moved out and another shown where it was read as a switch, #368's review), so
        // the first look after it sees none. The switches held from before are judged by that look
        // (CatalogWindows.mergedSwaps), as at every look.
        lastTabs = []
        pollTask = Task { @MainActor [weak self] in await self?.pollLoop() }
    }

    private func stopPolling() {
        pollTask?.cancel()
        sleeper?.cancel()
        pollTask = nil
        thumbStamps = [:]
    }

    /// One pass right away, then one every `pollInterval`, until cancelled. A pass is a window
    /// list refresh followed by whichever thumbnails are due.
    private func pollLoop() async {
        while !Task.isCancelled {
            passOwed = false
            news.looks(await Self.onScreenNow())
            await refreshWindows()
            if Task.isCancelled { break }
            onPolled?()
            if thumbnailsWanted && !withholding { await refreshThumbnails() }
            if Task.isCancelled { break }
            if passOwed { continue }
            // The watched window is on its way out of the Mac's full screen: looked for sooner (FullScreenExit).
            let soon = fullScreenExit.looksSoon(now: ProcessInfo.processInfo.systemUptime)
            await nap(soon ? .seconds(FullScreenExit.look) : Self.pollInterval, watching: !soon)
        }
    }

    /// The wait between two passes. It ends early with `lookNow`, or when a device did something and a window changed since
    /// (WindowNews).
    private func nap(_ length: Duration, watching: Bool) async {
        let end = ContinuousClock.now + length
        while !Task.isCancelled, !passOwed {
            let left = end - .now, watches = watching && news.watches(now: ProcessInfo.processInfo.systemUptime)
            guard left > .zero else { return }
            let nap = Task { _ = try? await Task.sleep(for: watches ? min(left, .seconds(WindowNews.every)) : left) }
            sleeper = nap
            await nap.value
            if sleeper == nap { sleeper = nil }
            if watches, !Task.isCancelled, !passOwed, news.reads(await Self.onScreenNow(), watched: activeWindowID, held: buttonHeld()) {
                Stats.shared.bump("win.news")
                return
            }
        }
    }

    private var news = WindowNews()
    /// Whether a device holds a mouse button down (the coordinator's to say).
    var buttonHeld: () -> Bool = { false }

    /// A device clicked, pressed a key or opened an app: its windows are watched for `seconds`.
    func expectsNews(for seconds: Double = WindowNews.afterUse) {
        // Asleep for the whole 2 s: up, to watch for the rest of them.
        if news.expects(for: seconds, now: ProcessInfo.processInfo.systemUptime) { sleeper?.cancel() }
    }

    /// The apps' windows on the screens now, by the window server, off the main thread: no title, no picture. Nil where it does
    /// not say, and on a test host that asks nothing of the screen.
    private nonisolated static func onScreenNow() async -> Set<WindowNews.Seen>? {
        if screenless { return nil }
        return await withCheckedContinuation { done in
            newsQueue.async {
                let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
                done.resume(returning: list.map { list in
                    Set(list.compactMap { w -> WindowNews.Seen? in
                        guard (w[kCGWindowLayer as String] as? Int) == 0, (w[kCGWindowOwnerPID as String] as? pid_t) != ownPID,
                              let id = w[kCGWindowNumber as String] as? CGWindowID, let bounds = w[kCGWindowBounds as String] as? NSDictionary,
                              let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary) else { return nil }
                        return .init(id: id, frame: frame)
                    })
                })
            }
        }
    }
    private nonisolated static let newsQueue = DispatchQueue(label: "sill.catalog.news", qos: .userInitiated)

    /// Forget which thumbnails were sent and run a pass now (or right after the current one).
    private func resendAllThumbnails() {
        guard pollTask != nil else { return }
        thumbStamps = [:]
        lookNow()
    }

    // MARK: Windows

    /// `evenUnanswered`: ask even while a look is unanswered (`lookQuiet`): CaptureRestart's tries, a few and spaced,
    /// each look afresh, so a capture service that answers again is found at the next try.
    func refreshWindows(evenUnanswered: Bool = false) async {
        refreshSeq += 1
        let seq = refreshSeq
        let startedAt = ContinuousClock.now
        guard !Self.screenless else { return }      // TEST ONLY: ScreenCaptureKit never asked
        guard let content = await lookAtWindows(evenUnanswered: evenUnanswered) else { return }
        // An app's own windows only (CatalogWindows): no widgets, wallpaper or backstop, nothing of
        // Sill's, and no helper's window (LayerProbeParent, macOS's own interface, a tool's overlay).
        let plain = content.windows.map(Self.plain)
        // The Mac's Spaces (nil where the window server does not say): what is in full screen, and what an app's full
        // screen takes off the screen though it is open still.
        let spaces = SpaceReader.read()
        let shown = content.windows.map(Self.placed)
        let shownIDs = Set(shown.map(\.id))
        let displays = content.displays.map(\.frame)
        let desktops = spaces?.desktops(after: lastDesktops) ?? lastDesktops
        let covered = spaces?.covered(last: desktops) ?? []
        // Its toolbar's window is no tile (issue #456).
        let there = CatalogWindows.look(onScreen: shown, all: [], spaces: spaces, displays: displays, covered: [], streaming: nil)
        let strips = there.strips
        var visible = zip(content.windows, shown).filter { $1.listable && !strips.contains($1.id) }.map(\.0)
        let currentTabs = visible.map(Self.tab)
        let onScreen = Set(currentTabs.map(\.id))
        // One minimized is still its own window, none another took the place of.
        let marked = spaces?.minimized ?? []
        let seenSwaps = CatalogWindows.tabSwaps(from: lastTabs, to: currentTabs, away: (spaces?.open ?? away).union(marked).subtracting(shownIDs))
        // What takes the place of a window in full screen is macOS's own window for its slide until it stays, or is seen to be
        // the app's own in full screen (FullScreenExit).
        // Kept once this look is applied, below: a newer one may land during the awaits.
        let now = ProcessInfo.processInfo.systemUptime
        let wasFullScreen = Set(fullScreen.keys)
        var exit = fullScreenExit
        let titled = Set(shown.filter { !$0.untitled }.map(\.id))
        let swaps = exit.sift(seenSwaps, fullScreen: wasFullScreen, onScreen: onScreen, titled: titled,
                              tabs: FullScreenExit.tabs(titled: titled, filling: Set(there.fullScreen.keys), spaces: spaces), now: now)
        // The staged window, if the on-screen list dropped it without another tab of its window taking its
        // place, in this look or one the coordinator has not followed yet (#366): one extra
        // SCShareableContent call per poll, and only then. Fetched before the sequence check so its await
        // cannot let an older refresh overwrite a newer one.
        var pinned: SCWindow? = nil
        var captureContent = content
        var captureReadSucceeded = true
        var staged = stagedWindowID
        if let id = staged, shownIDs.contains(id)
            || CatalogWindows.mergedSwaps(existing: tabSwaps, next: swaps, onScreen: onScreen, streaming: activeWindowID)[id] != nil { staged = nil }
        // The windows on no screen that are listed all the same (CatalogWindows.look): the same call, and only while an app
        // is in full screen or the window a device watches is in a Space that does not show.
        let asksForAll = spaces.map { CatalogWindows.asksForAll(onScreen: shownIDs, spaces: $0, covered: covered, streaming: activeWindowID) }
            ?? CatalogWindows.asksForAll(onScreen: shownIDs, all: Self.everyWindow(), displays: displays)
        let asksForLeaving = exit.asks(watched: activeWindowID, fullScreen: wasFullScreen, onScreen: shownIDs)
        let asksForMinimized = CatalogWindows.asksForAll(minimized: marked, asked: minimizedAsked)
        var every: [SCWindow] = []
        var sawEvery = false
        if staged != nil || asksForAll || asksForLeaving || asksForMinimized {
            if let all = await Self.shareableContent(excludingDesktopWindows: false, onScreenWindowsOnly: false, timeout: 3) {
                every = all.windows
                sawEvery = true
                if let id = staged {
                    captureContent = all
                    if stagedWindowID == id { pinned = all.windows.first { $0.windowID == id && !Self.isOwn($0) } }
                    if pinned != nil { print("Catalog: the staged window \(id) is not in the on-screen list; pinned it from the full list.") }
                }
            } else {
                if staged != nil { captureReadSucceeded = false }
                // No answer: the ones listed so stay as they were for this look.
                every = windows.filter { away.contains($0.windowID) || fullScreen[$0.windowID] != nil }
            }
        }
        guard seq > appliedSeq else { return }      // a newer refresh already landed; don't go backwards
        appliedSeq = seq
        let look = CatalogWindows.look(onScreen: shown, all: every.map(Self.placed), spaces: spaces, displays: displays,
                                       covered: covered, streaming: activeWindowID)
        lastDesktops = desktops
        self.spaces = spaces
        if let spaces { desktopReturn.looked(spaces) }
        everyDisplay = content.displays
        if captureReadSucceeded {
            captureSnapshot = CaptureSnapshot(windows: captureContent.windows, startedAt: startedAt)
        }
        lookedAt = .now
        ownApplication = content.applications.first { $0.processID == Self.ownPID }
        if remembersBuiltIn, let b = content.displays.first(where: { CGDisplayIsBuiltin($0.displayID) != 0 }) {
            Self.rememberBuiltIn(widthPt: b.width, heightPt: b.height)
        }
        lookedDisplays = HeadlessDesktopPolicy.pool(content.displays, kind: { self.headlessKind(of: $0.displayID) }, sillsFirst: keepsSills,
                                                    virtualDesktop: sillsAsVirtualDesktop)
        resolveDesktopDisplay()
        // Merged again after the await above: the coordinator may have followed one meanwhile.
        tabSwaps = CatalogWindows.mergedSwaps(existing: tabSwaps, next: swaps, onScreen: onScreen, streaming: activeWindowID)
        for line in CatalogWindows.leftOutLines(plain, ownPID: Self.ownPID, named: &leftOutNamed) { print(line) }
        if !look.strips.isEmpty {
            let names = Dictionary(content.windows.map { ($0.windowID, $0.owningApplication?.applicationName ?? "an app") }, uniquingKeysWith: { a, _ in a })
            for line in CatalogWindows.stripLines(look, shown, names: names, named: &leftOutNamed) { print(line) }
        }
        if let pinned, !visible.contains(where: { $0.windowID == pinned.windowID }) { visible.append(pinned) }
        let listed = Set(visible.map(\.windowID))
        visible += every.filter { look.away.contains($0.windowID) && !listed.contains($0.windowID) }
        fullScreen = look.fullScreen
        away = look.away.subtracting(listed)
        // The watched window, off every list as it leaves full screen: listed still, as one no screen shows.
        for (old, held) in exit.owed where fullScreenExit.owed[old]?.to != held.to {
            let app = content.windows.first { $0.windowID == held.to }?.owningApplication?.applicationName ?? "an app"
            print(FullScreenExit.notATab(app: app, window: old, by: held.to, titled: held.titled))
        }
        let hidden = exit.hidden
        visible.removeAll { hidden.contains($0.windowID) }
        let watched = activeWindowID
        let leaver = watched.flatMap { id in every.first { $0.windowID == id } ?? windows.first { $0.windowID == id } }
        // Hidden (Command-H): asked of macOS only for one off every screen that was in full screen, or is on its way out.
        let hiddenApp = asksForLeaving && leaver?.owningApplication.map { NSRunningApplication(processIdentifier: $0.processID)?.isHidden == true } ?? false
        let (keeps, said) = exit.follow(watched: watched, listed: watched.map { id in marked.contains(id) || visible.contains { $0.windowID == id } } ?? false,
                                        wasFullScreen: watched.map(wasFullScreen.contains) ?? false,
                                        exists: watched.map { PointerWatch.windowState(of: $0) != nil } ?? false, hidden: hiddenApp,
                                        followed: watched.map { swaps[$0] != nil } ?? false, now: now)
        if keeps, let leaver {
            visible.append(leaver)
            away.insert(leaver.windowID)
        }
        if let said, let watched { print(FullScreenExit.line(said, app: leaver?.owningApplication?.applicationName ?? "an app", window: watched)) }
        fullScreenExit = exit
        lastTabs = visible.map(Self.tab)
        // The system's order is not front-to-back and shuffles between polls. The brief wants a
        // fixed order in the bar, so keep first-seen order (a native tab taking its previous tab's
        // slot, #366) and append newcomers.
        // The windows in the Dock keep the slot they had too. Known from the look that first saw them so, for as long as
        // the window server calls them minimized.
        if sawEvery { minimizedAsked = marked } else { minimizedAsked.formIntersection(marked) }
        let inDock = CatalogWindows.minimized(marked, onScreen: Set(visible.map(\.windowID)), all: (sawEvery ? every : Array(minimized.values)).map(Self.placed))
        minimized = WindowsByID.first((sawEvery ? every : Array(minimized.values)).filter { inDock.contains($0.windowID) }, id: \.windowID)
        let byID = WindowsByID.first(visible + minimized.values, id: \.windowID)
        // One new to the list and in the Dock already goes after the ones a screen shows, in the order they were opened.
        seenOrder = CatalogWindows.orderedIDs(seenOrder: seenOrder, currentIDs: visible.map(\.windowID) + inDock.sorted(), swaps: swaps)
        let everyListed = seenOrder.compactMap { byID[$0] }
        let apps = shownApps(of: everyListed)
        let newListed = everyListed.map { w in
            let app = w.owningApplication.flatMap { apps[$0.processID] }
            var info = WindowInfo(id: w.windowID,
                                  title: w.title ?? "",
                                  appName: app?.name ?? "",
                                  bundleID: app?.bundleID ?? "",
                                  width: Int(w.frame.width), height: Int(w.frame.height))
            if look.fullScreen[w.windowID] != nil { info.fullScreen = true }
            if inDock.contains(w.windowID) { info.minimized = true }
            return info
        }
        windows = everyListed.filter { !inDock.contains($0.windowID) }
        Stats.shared.windowCount = windows.count
        for w in everyListed { announceIconIfNeeded(for: w.owningApplication, as: w.owningApplication.flatMap { apps[$0.processID] }) }
        if newListed != self.listed {
            self.listed = newListed
            infos = newListed.filter { $0.minimized != true }
            onWindowsChanged?(infos)
        }
    }

    /// `refreshWindows`' one ScreenCaptureKit call, waited for at most `lookAnswer`, and not made while an unanswered
    /// one is younger than `lookQuiet` (but `evenUnanswered`); nil when it failed, did not answer, or was not made
    /// (`lookAnswered` says which).
    private func lookAtWindows(evenUnanswered: Bool) async -> SCShareableContent? {
        if !evenUnanswered, let since = lookUnansweredSince, CatalogLook.seconds(ContinuousClock.now - since) < Self.lookQuiet {
            lookAnswered = false
            return nil
        }
        lookUnansweredSince = nil
        do {
            let content: SCShareableContent = try await AnswerWithin.wait(seconds: Self.lookAnswer, what: "a look at the windows") { answer in
                SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: true) { content, error in
                    if let content { answer(.success(content)) } else { answer(.failure(error ?? (CancellationError() as Error))) }
                }
            } late: { [weak self] _, behind in
                Task { @MainActor in
                    print("Catalog: ScreenCaptureKit answered a look at the windows \(AnswerWithin.words(CaptureRestart.tenths(behind))) late.")
                    self?.lookUnansweredSince = nil
                }
            }
            lookAnswered = true
            return content
        } catch let noAnswer as AnswerWithin.NoAnswer {
            lookAnswered = false
            lookUnansweredSince = .now
            print("Catalog: \(noAnswer.description); no other look for \(AnswerWithin.words(Self.lookQuiet)) unless it answers.")
            return nil
        } catch {
            lookAnswered = true      // it answered, with an error (as the plain call's `try?` took it)
            return nil
        }
    }

    /// Steps the Desktop to the stop after the one it shows (kind 47), from the last look: kept by its
    /// UUID, and `display` at once. Nil with fewer than two stops, or while only the main display shows.
    func chooseNextDesktopDisplay() -> DesktopDisplays.Display? {
        guard !mainOnly, let next = DesktopDisplays.next(after: desktopDisplayID, in: desktopCandidates) else { return nil }
        chooseDesktopDisplay(next.uuid)
        return next
    }

    /// The Desktop's stop by UUID (nil: none chosen, the main display), and `display` from the last look
    /// at once.
    func chooseDesktopDisplay(_ uuid: String?) {
        desktopDisplayUUID = uuid
        resolveDesktopDisplay()
    }

    /// The stop the Desktop shows now, if it is one.
    var desktopStop: DesktopDisplays.Display? { desktopCandidates.first { $0.id == desktopDisplayID } }

    /// The main display as the last look has it, whatever the Desktop shows: the Desktop's sound is built
    /// on it (the coordinator's `makeAudioSource`), so a step never restarts the sound. Else macOS's first.
    var mainDisplay: SCDisplay? { lookedDisplays.first { $0.displayID == CGMainDisplayID() } ?? lookedDisplays.first }

    /// A device is connected again after none was: a choice older than its span is forgotten, so the
    /// session begins on the main display (DesktopDisplays.keepsChoice); and the Apps list looks at the
    /// volumes when that is due.
    private func devicesArrived() {
        lookAtVolumesIfDue()                // the Apps list's second look, when it is due (#370)
        defer { devicesLeftAt = nil }
        guard desktopDisplayUUID != nil, let left = devicesLeftAt else { return }
        let gone = CatalogLook.seconds(ContinuousClock.now - left)
        if !DesktopDisplays.keepsChoice(devices: 0, leftAt: 0, now: gone) { chooseDesktopDisplay(nil) }
    }

    /// `display` from the last look (DesktopDisplays.resolve): the main display while `mainOnly`; else the
    /// stop a device stepped to while it is connected; else the main display, with Virtual Display on or
    /// off (issue #345). With no stop at all (every display Sill's own or macOS's stand-in): the main
    /// display, else macOS's first, as before. The Virtual Desktop's stop before its display exists: the main
    /// display meanwhile (DesktopDisplays.streamed).
    private func resolveDesktopDisplay() {
        let before = (desktopCandidates.map(\.id), desktopCandidates.map(\.name), desktopDisplayID)
        let stops = testDisplays ?? lookedDisplays.map(described)
        desktopCandidates = DesktopDisplays.candidates(stops, main: testDisplays?.first?.id ?? CGMainDisplayID(),
                                                       virtualDesktop: virtualDesktopStop)
        let id = DesktopDisplays.streamed(chosen: desktopDisplayUUID, among: desktopCandidates, mainOnly: mainOnly)?.id
        display = lookedDisplays.first { $0.displayID == id } ?? mainDisplay
        desktopDisplayID = testDisplays != nil ? id : display?.displayID
        if before != (desktopCandidates.map(\.id), desktopCandidates.map(\.name), desktopDisplayID) {
            onDesktopDisplaysChanged?()
        }
    }

    /// A display as DesktopDisplays judges it: its UUID, frame, what it is (the stage's by the IDs the stage made, or
    /// by its identity read now: DesktopDisplays.role), whether it is there now, the display it mirrors, its refresh
    /// rate and its name.
    private func described(_ d: SCDisplay) -> DesktopDisplays.Display {
        let id = d.displayID
        let uuid = CGDisplayCreateUUIDFromDisplayID(id).map { CFUUIDCreateString(nil, $0.takeRetainedValue()) as String }
        let mirrors = CGDisplayMirrorsDisplay(id)
        let refresh = CGDisplayCopyDisplayMode(id).map { $0.refreshRate }
        return DesktopDisplays.Display(id: id, uuid: uuid ?? "display \(id)", frame: d.frame,
                                       role: role(of: id), online: CGDisplayIsOnline(id) > 0,   // a gone display's ID reads -1
                                       mirrors: mirrors == kCGNullDirectDisplay ? nil : mirrors,
                                       refreshHz: refresh.flatMap { $0 > 0 ? $0 : nil },
                                       name: VirtualStage.screen(for: id)?.localizedName)
    }

    /// Thumbnail cadence, per window (CatalogLook.takesThumbnail): every pass (2 s) if its `WindowInfo` changed
    /// since its last thumbnail or it is the active source and moves; otherwise every `staticThumbnailInterval` (6 s), which
    /// still catches content changing inside a window of fixed size and title. A window is
    /// stamped before the capture, so one that fails to capture also backs off to 6 s. One that is byte for byte the
    /// last is not sent again (CatalogLook.sendsThumbnail), but to devices that need every one (`thumbStamps` emptied).
    private func refreshThumbnails() async {
        guard !Self.screenless else { return }      // TEST ONLY: no captures either
        // 2× the 104×66 pt tile in the client's bar. Fit each window's aspect inside that box.
        let box = CGSize(width: 208, height: 132)
        let now = ContinuousClock.now
        let infoByID = WindowsByID.first(listed, id: \.id)
        thumbStamps = thumbStamps.filter { infoByID[$0.key] != nil }      // forget closed windows
        pictures = pictures.filter { infoByID[$0.key] != nil }
        // In the Dock a window draws nothing: its last picture, to whoever has not had it; one never seen on a screen has none,
        // and a device shows its app's icon.
        for id in minimized.keys where thumbStamps[id] == nil {
            guard let info = infoByID[id], let last = pictures[id] else { continue }
            thumbStamps[id] = (info, now, CACurrentMediaTime())
            sendThumbnail(id, last)
        }
        for w in windows {
            if Task.isCancelled || withholding { return }   // locked meanwhile: no more captures
            guard let info = infoByID[w.windowID] else { continue }
            // On no screen: the one it had there last, once to whoever asks (a device that came since), never a new one of
            // a window that draws nothing now; one never seen on a screen is taken as it is, once.
            if away.contains(w.windowID) {
                if thumbStamps[w.windowID] != nil { continue }
                if let last = pictures[w.windowID] {
                    thumbStamps[w.windowID] = (info, now, CACurrentMediaTime())
                    sendThumbnail(w.windowID, last)
                    continue
                }
            }
            let stamp = thumbStamps[w.windowID], streamed = w.windowID == activeWindowID
            guard CatalogLook.takesThumbnail(age: stamp.map { CatalogLook.seconds(now - $0.at) }, changed: stamp.map { $0.info != info } ?? true,
                                             interval: CatalogLook.seconds(Self.staticThumbnailInterval), streamed: streamed,
                                             repaintedAt: streamed ? streamRepaintedAt?() : nil, takenAt: stamp?.media ?? 0) else { continue }
            thumbStamps[w.windowID] = (info, now, CACurrentMediaTime())
            let sf = min(box.width / w.frame.width, box.height / w.frame.height)
            let config = SCStreamConfiguration()
            config.width = max(2, Int(w.frame.width * sf))
            config.height = max(2, Int(w.frame.height * sf))
            config.showsCursor = false
            let filter = SCContentFilter(desktopIndependentWindow: w)
            guard let image = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config),
                  let jpeg = Self.jpeg(image, quality: 0.6) else { continue }
            // Locked while it was taken: dropped (the unlock takes every thumbnail afresh).
            if withholding { return }
            let last = pictures.updateValue(jpeg, forKey: w.windowID)
            guard CatalogLook.sendsThumbnail(jpeg, last: last, first: !thumbsSent.contains(w.windowID)) else { Stats.shared.bump("thumb.same"); continue }
            sendThumbnail(w.windowID, jpeg)
        }
    }

    private func sendThumbnail(_ id: UInt32, _ jpeg: Data) {
        thumbsSent.insert(id)
        Stats.shared.bump("thumb.sent")
        onThumbnail?(id, jpeg)
    }

    // MARK: The app a window is listed under (ShownApp)

    /// Each listed window's process with what its windows are listed under, from the last look; read again when anything
    /// ShownApp goes by changed (a helper that took a place in the Dock, a process ID used again).
    private var shown: [pid_t: (owner: ShownApp.Owner, as: ShownApp.Identity)] = [:]
    /// The processes the listed windows belong to, in the list's order, each with the bundle ID it is listed under.
    private var listedOwners: [(pid: pid_t, bundleID: String)] = []
    /// The helpers Sill.log named already (ShownApp.line), by their bundle's place on disk.
    private var helpersNamed: Set<String> = []

    /// What the windows of each of these windows' processes are listed under.
    private func shownApps(of listed: [SCWindow]) -> [pid_t: ShownApp.Identity] {
        var now: [pid_t: (owner: ShownApp.Owner, as: ShownApp.Identity)] = [:]
        listedOwners = []
        for app in listed.compactMap(\.owningApplication) where now[app.processID] == nil {
            let running = NSRunningApplication(processIdentifier: app.processID)
            let owner = ShownApp.Owner(name: app.applicationName, bundleID: app.bundleIdentifier, bundlePath: running?.bundleURL?.path,
                                       regular: running?.activationPolicy == .regular)
            let kept = shown[app.processID].flatMap { $0.owner == owner ? $0.as : nil }
            let identity = kept ?? ShownApp.identity(of: owner, bundle: Self.bundle(at:))
            if identity.enclosing != nil, helpersNamed.insert(owner.bundlePath ?? owner.bundleID).inserted {
                print(ShownApp.line(owner: owner, as: identity))
            }
            now[app.processID] = (owner, identity)
            listedOwners.append((app.processID, identity.bundleID))
        }
        shown = now
        return now.mapValues(\.as)
    }

    /// A directory read as a bundle, its Info.plist alone (ShownApp.Bundle): the running app's own name where it runs.
    nonisolated private static func bundle(at path: String) -> ShownApp.Bundle? {
        let file = URL(fileURLWithPath: path).appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: file),
              let info = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any] else { return nil }
        let id = info["CFBundleIdentifier"] as? String ?? ""
        let running = id.isEmpty ? nil : Self.running(id).flatMap { $0.activationPolicy == .regular ? $0.localizedName : nil }
        return ShownApp.Bundle(isApp: info["CFBundlePackageType"] as? String == "APPL", bundleID: id,
                               name: running ?? ShownApp.name(display: info["CFBundleDisplayName"] as? String,
                                                              bundle: info["CFBundleName"] as? String, path: path))
    }

    /// The running app with this bundle ID (ShownApp.lead: not a second process of its that has no place in the Dock).
    nonisolated static func running(_ bundleID: String) -> NSRunningApplication? {
        let all = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
        return ShownApp.lead(all.map { $0.activationPolicy == .regular }).map { all[$0] }
    }

    /// The app in use while `app` is in front (ShownApp.used), for the Apps list's Last Used.
    nonisolated static func used(_ app: NSRunningApplication) -> String? {
        ShownApp.used(ShownApp.Owner(name: app.localizedName ?? "", bundleID: app.bundleIdentifier ?? "", bundlePath: app.bundleURL?.path,
                                     regular: app.activationPolicy == .regular), bundle: bundle(at:))
    }

    /// The app that the helper `pid` draws windows for, from the last look; nil for a process listed as itself, or not at all.
    func helps(_ pid: pid_t) -> ShownApp.Identity? { shown[pid].flatMap { $0.as.enclosing == nil ? nil : $0.as } }

    /// The processes asked for the windows of the app `bundleID`, whose own is `own` (ShownApp.processes): a helper that
    /// draws them for it is among them once the list has one of its windows.
    func processes(of bundleID: String, own: pid_t?) -> [pid_t] {
        ShownApp.processes(own: own, owners: listedOwners.filter { $0.bundleID == bundleID }.map(\.pid))
    }

    // MARK: Icons

    /// The icon of the app a window is listed under: the process's own, or, for a helper's window, the enclosing app's: its
    /// bundle's where that is called "….app" (macOS draws a folder for one that is not, as Steam's), else the copy macOS or
    /// the Apps list knows, else the running app's.
    private func announceIconIfNeeded(for app: SCRunningApplication?, as shown: ShownApp.Identity?) {
        guard let app, let shown else { return }
        let id = shown.bundleID
        guard !id.isEmpty, !announcedIcons.contains(id) else { return }
        let image: NSImage
        if let outer = shown.enclosing {
            let known = [NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)?.path, installedPaths[id]]
            let file = ShownApp.opens(running: outer, known: known).flatMap { $0.hasSuffix(".app") ? $0 : nil }
            image = file.map { NSWorkspace.shared.icon(forFile: $0) } ?? Self.running(id)?.icon ?? NSWorkspace.shared.icon(forFile: outer)
        } else {
            image = NSRunningApplication(processIdentifier: app.processID)?.icon
                ?? NSWorkspace.shared.icon(forFile: NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)?.path ?? "")
        }
        guard let png = Self.png(image, size: 64) else { return }
        announce(bundleID: id, png: png)
    }

    private func announce(bundleID: String, png: Data) {
        icons[bundleID] = png
        announcedIcons.insert(bundleID)
        // With nobody connected a broadcast reaches no one; `allIcons` carries it to the next client.
        // While locked it waits for the unlock (`takeWithheld`).
        if clientCount > 0 && !withholding { onNewIcon?(bundleID, png) } else if withholding { withheldIcons.append(bundleID) }
    }

    // MARK: Installed apps

    /// At startup: this Mac's own disk, at once. The second look, with the volumes of one's own too
    /// (InstalledApps, #370), waits for a device (`lookAtVolumesIfDue`), and a test host never takes it:
    /// macOS would ask the app that runs it (Terminal, an agent's) whether it may read a removable volume.
    private func scanInstalledApps(volumes: Bool) {
        readsVolumes = volumes
        lookAtApps(volumes: false, cause: nil)
        lookAtVolumesIfDue()
    }

    /// The second look, when it is due (InstalledApps.secondLookDue): a device is connected, and the
    /// volumes of one's own are not the ones the last second look was asked with. So macOS's question
    /// whether Sill may read a removable volume comes when a device connects, never at a login. The
    /// mount table and the I/O Registry: nothing on a volume is read here.
    private func lookAtVolumesIfDue() {
        guard readsVolumes else { return }
        let own = InstalledApps.volumes(InstalledApps.mounted())
        guard InstalledApps.secondLookDue(devices: clientCount, own: own, asked: volumesAsked) else { return }
        let cause: String? = volumesAsked == nil ? nil : "the volumes changed"
        volumesAsked = own
        lookAtApps(volumes: true, cause: cause)
    }

    /// The looks run here, one after another, in the order asked. A queue of its own rather than the
    /// cooperative pool: a look at a removable volume can wait for as long as macOS's question whether
    /// Sill may read it goes unanswered (the first look reads no other volume, so the Mac's own apps
    /// never wait for it).
    nonisolated private static let appsQueue = DispatchQueue(label: "me.saffer.sill.installed-apps", qos: .utility)
    /// The bundle IDs whose icons a look has rendered: a later look renders only new ones. On `appsQueue` alone.
    nonisolated(unsafe) private static var iconsRendered: Set<String> = []
    /// Each look's number, and the newest one that landed: a look that lands after a newer one is dropped.
    private var appsLooks = 0
    private var appsLookLanded = 0
    /// Where each listed app is, from the look that landed: a launch's way to an app Launch Services
    /// does not know (one on another disk it never registered, #370).
    /// And where a read of its dates looks (AppDatesHub, kind 63).
    private(set) var installedPaths: [String: String] = [:]
    /// This host takes the second look (`start(volumes:)`): not a test host.
    private var readsVolumes = false
    /// The volumes of one's own (InstalledApps.volumes) when the newest look at them was asked for, nil
    /// before one was: a change that leaves them as they were brings no look, also while a look waits
    /// on macOS's question (Time Machine mounts its snapshots every hour).
    private var volumesAsked: [String]?
    private var volumeObservers: [NSObjectProtocol] = []
    private var volumesSettle: Task<Void, Never>?
    /// How long after a volume mounts, unmounts or is renamed the volumes are looked at: a disk with
    /// several volumes mounts them one by one.
    static let volumesSettleTime: Duration = .seconds(2)

    /// This Mac's applications folders, read by every look in this order (the first bundle with an ID wins).
    /// Both Utilities folders are read twice, as a folder inside /Applications or /System/Applications and as
    /// given: harmless, since the first bundle with an ID wins and the second read finds the same ones.
    nonisolated private static var applicationFolders: [String] {
        ["/Applications", "/Applications/Utilities", "/System/Applications", "/System/Applications/Utilities",
         FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications").path]
    }

    /// One look, off the main thread: listing ~100 bundles and rendering their icons takes 150–300 ms,
    /// which on the main actor would hold up startup and the first window refresh, so all of it runs on
    /// `appsQueue` and only the results hop back. Without `volumes` it reads this Mac's own disk alone;
    /// with them, also the Applications folder at the top of each volume of one's own, and what a link
    /// or an alias points at there. `cause`: why it looks again, nil for the first look of each kind.
    private func lookAtApps(volumes: Bool, cause: String?) {
        appsLooks += 1
        let look = appsLooks
        Self.appsQueue.async { [weak self] in
            let t0 = Date()
            let own = volumes ? InstalledApps.volumes(InstalledApps.mounted()) : nil
            let read = InstalledApps.applicationFolders(on: own ?? [])
            let found = InstalledApps.find(in: Self.applicationFolders + read, reach: InstalledApps.Reach(volumes: own))
            let t1 = Date()
            let rendered = Self.renderIcons(found)
            let t2 = Date()
            let took = "\(Int(t1.timeIntervalSince(t0) * 1000)) ms (+ icons \(Int(t2.timeIntervalSince(t1) * 1000)) ms"
            if let own {
                // Only with a volume of one's own, or after a change: a Mac with none prints what it always did.
                if !own.isEmpty || cause != nil {
                    let listed: [String] = read.map { folder -> String in
                        "\(folder): \(found.filter { InstalledApps.inside($0.path, folder) }.count)"
                    }
                    let with: String = own.isEmpty ? "no other volume" : own.joined(separator: ", ")
                    let why: String = cause.map { " (\($0))" } ?? ""
                    let from: String = listed.isEmpty ? "" : "; listed from " + listed.joined(separator: ", ")
                    print("installed apps with \(with)\(why): \(found.count) in \(took))\(from)")
                }
            } else {
                print("installed apps: \(found.count) in \(took), off the main thread)")
            }
            Task { @MainActor in self?.installedAppsFound(found, icons: rendered, look: look) }
        }
    }

    /// The icons of the apps no earlier look rendered, 64 pixels square. On `appsQueue` alone.
    nonisolated private static func renderIcons(_ found: [InstalledApps.App]) -> [(bundleID: String, png: Data)] {
        var rendered: [(bundleID: String, png: Data)] = []
        for app in found where !iconsRendered.contains(app.bundleID) {
            iconsRendered.insert(app.bundleID)
            if let icon = png(NSWorkspace.shared.icon(forFile: app.path), size: 64) { rendered.append((app.bundleID, icon)) }
        }
        return rendered
    }

    private func installedAppsFound(_ all: [InstalledApps.App], icons rendered: [(bundleID: String, png: Data)], look: Int) {
        let found = all.filter { !SillItself.isIt($0.bundleID) }     // Sill never opens itself for a device (OwnApp)
        // A running app's icon, announced by a window refresh meanwhile, wins over the file icon. A look's
        // icons count even when a newer look landed first: that one renders none of them again.
        for (id, png) in rendered where !announcedIcons.contains(id) { announce(bundleID: id, png: png) }
        guard look > appsLookLanded else { return }
        let first = appsLookLanded == 0
        appsLookLanded = look
        let apps = found.map { AppInfo(name: $0.name, bundleID: $0.bundleID) }
        let changed = apps != installedApps
        installedApps = apps
        installedPaths = Dictionary(found.map { ($0.bundleID, $0.path) }, uniquingKeysWith: { kept, _ in kept })
        // The first look always goes out (a device that connected before it saw an empty list), a later
        // one when it changed the list.
        guard first || changed else { return }
        if clientCount > 0 && !withholding { onInstalledAppsReady?(apps) } else if withholding { appsWithheld = true }   // the unlock sends them
    }

    /// The icons of these apps at another size, for one device (SharpIcons), rendered off the main thread; an app this Mac
    /// does not find gives none. Nothing is kept.
    func renderIcons(of apps: [String], size: Int, _ done: @escaping @MainActor ([(bundleID: String, png: Data)]) -> Void) {
        let paths = apps.compactMap { app -> (String, String)? in
            (installedPaths[app] ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: app)?.path).map { (app, $0) }
        }
        Self.appsQueue.async {
            var out: [(bundleID: String, png: Data)] = []
            for (app, path) in paths {
                if let png = Self.png(NSWorkspace.shared.icon(forFile: path), size: size) { out.append((app, png)) }
            }
            let rendered = out
            Task { @MainActor in done(rendered) }
        }
    }

    /// Where the Apps list found the app with this bundle ID, if it did: a launch's way to an app Launch
    /// Services does not know (one on another disk it never registered, #370).
    func installedAppURL(for bundleID: String) -> URL? {
        installedPaths[bundleID].map { URL(fileURLWithPath: $0) }
    }

    /// Under the AppKit loop (Sill.app; the CLI's dispatchMain never delivers these): a volume mounted,
    /// unmounted or renamed brings a look at the volumes again, `volumesSettleTime` after the last of a
    /// burst, when it is due (`lookAtVolumesIfDue`): while a device is connected, and when the volumes of
    /// one's own are not the ones the newest look was asked for with. A disk image, a share or Recovery
    /// coming and going brings none; a change with no device connected waits for the next one.
    func watchVolumes() {
        guard volumeObservers.isEmpty else { return }
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification, NSWorkspace.didRenameVolumeNotification] {
            volumeObservers.append(center.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in
                Task { @MainActor in self?.volumesChanged() }
            })
        }
    }

    /// Under the AppKit loop (Sill.app; the CLI's dispatchMain never delivers it): another Space shows on some display, by a
    /// swipe on the Mac, an app in front, or Sill's own doing. Looked at now and once more when the slide is over, not at
    /// the next poll, so the devices' list and a window streamed from the Mac's full screen follow at once.
    func watchSpaces() {
        guard spacesObserver == nil else { return }
        spacesObserver = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification,
                                                                           object: nil, queue: nil) { [weak self] _ in
            Task { @MainActor in
                self?.lookNow()
                try? await Task.sleep(for: Self.spaceSlide)
                self?.lookNow()
            }
        }
    }
    private var spacesObserver: NSObjectProtocol?
    /// macOS slides from one Space to the next for about 0.7 s.
    static let spaceSlide: Duration = .milliseconds(800)

    /// A pass now rather than when the poll's sleep ends; none with no device connected.
    private func lookNow() {
        guard pollTask != nil else { return }
        passOwed = true
        sleeper?.cancel()
    }

    private func volumesChanged() {
        volumesSettle?.cancel()
        volumesSettle = Task { @MainActor [weak self] in
            try? await Task.sleep(for: Self.volumesSettleTime)
            guard !Task.isCancelled, let self else { return }
            self.lookAtVolumesIfDue()
        }
    }

    // MARK: Image encoding (thread-safe)

    nonisolated private static func jpeg(_ image: CGImage, quality: CGFloat) -> Data? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        return CGImageDestinationFinalize(dest) ? data as Data : nil
    }

    /// Draws into its own bitmap context, so it is safe off the main thread.
    nonisolated private static func png(_ image: NSImage, size: Int) -> Data? {
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        rep.size = NSSize(width: size, height: size)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(in: NSRect(x: 0, y: 0, width: size, height: size), from: .zero, operation: .copy, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])
    }
}
