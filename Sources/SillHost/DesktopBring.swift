import Foundation
import CoreGraphics

/// Bring Windows to the Desktop on the Mac (StreamProtocol's DesktopPick; Noah, 2026-12-15): kind 54 from a device whose
/// switch is on brings a window, or an app's window, to the Desktop it shows, in front and key, filling the display's
/// usable area with Fill the Desktop. Open Apps on the Virtual Desktop (VirtualDesktopApps, #452) is what it grew from and
/// stays for devices that do not say `Hello.desktopPick` (Sill 0.7.x), by the Mac's hidden setting.
///
/// - **When a launch is a plain pick** (`launchRoute`): from a device whose hello says `desktopPick`, always (its own switch
///   decided already: on, it sent kind 54; off, it wants the window by itself, on the Virtual Desktop as on every other
///   Desktop); from any other, as VirtualDesktopApps.route says.
/// - **Where** (`target`): the Desktop's stop as the Mac shows it, or comes back to (the Mac's main display if no device
///   stepped): one of the Mac's displays, its bounds; the Virtual Desktop, its display's once made.
/// - **Which window** (`choose`): a thumbnail's own window, as it is on screen; an app's as VirtualDesktopApps.choose takes it
///   (one on that Desktop already, else its main window, else its frontmost). One in the Mac's own full screen cannot be
///   moved (its own Space): it streams by itself instead, one line. So does one Sill cannot move (no standard window, no
///   Accessibility window, Accessibility refused).
/// - **How** (`spot`, `bring`): there already, it stays where it is; else at the same share of the room as where it was, no
///   larger than the area (VirtualDesktopApps.placed). Fill the Desktop: the whole usable area (`filled`), in whole points,
///   as a double click on its title bar would (Noah, 2026-12-15); a window such a click leaves alone, of one size or with
///   its zoom button off (`takesFill`: a calculator, a small utility), keeps its own size, centred (`centred`), as does one
///   that does not take the size. Judged by where it is read back.
/// - **Without a flash** (`forwardFirst`): a window on the Desktop shown already comes forward before it is filled. Moved
///   first it slid behind the window in front and showed again once raised: on and off (Noah, 2026-12-24).
/// - **Afterwards**: a window brought to one of the Mac's displays stays where it was put, as if dragged there; one brought
///   to the Virtual Desktop keeps #452's rule (`keepsHome`): back where it was when the Virtual Desktop goes.
///
/// Pure (Foundation, CoreGraphics); the moves through DesktopWindowLedger.Access. Tests/checks/desktop-pick.
enum DesktopBring {
    // MARK: When

    /// Where a launch (kind 7) goes: a plain pick from a device that has Bring Windows to the Desktop (`knows`: its hello
    /// says `desktopPick`), whatever the Mac's Open Apps on the Virtual Desktop; for any other device, that setting's route.
    static func launchRoute(knows: Bool, appsOn: Bool, shown: Bool, exists: Bool) -> VirtualDesktopApps.Route {
        knows ? .pick : VirtualDesktopApps.route(appsOn: appsOn, shown: shown, exists: exists)
    }

    // MARK: Where

    /// The Desktop a window comes to.
    struct Target: Equatable {
        /// Its bounds, global CG points.
        var frame: CGRect
        /// Its name for the lines ("DELL U2723QE", "the main display", "the Virtual Desktop").
        var name: String
        /// The Virtual Desktop: a window brought there goes back where it was when it goes.
        var virtual: Bool
    }

    /// The Desktop shown (or come back to): the Virtual Desktop's stop (`virtual`) by its display's bounds once made, nil
    /// until then; any other stop by its bounds (`stop`), else the main display's (`main`); nil without either, or for an
    /// empty frame.
    static func target(virtual: Bool, virtualDesktop: CGRect?, stop: CGRect?, stopName: String?, main: CGRect?) -> Target? {
        if virtual {
            guard let vd = virtualDesktop, !vd.isEmpty else { return nil }
            return Target(frame: vd, name: "the Virtual Desktop", virtual: true)
        }
        if let stop, !stop.isEmpty { return Target(frame: stop, name: stopName.flatMap { $0.isEmpty ? nil : $0 } ?? "the main display", virtual: false) }
        guard let main, !main.isEmpty else { return nil }
        return Target(frame: main, name: "the main display", virtual: false)
    }

    // MARK: Which window

    /// What a kind 54 comes to.
    enum Choice: Equatable {
        /// On the Desktop already: forward there (and filled, with Fill the Desktop).
        case there(CGWindowID)
        /// Elsewhere: moved there.
        case move(CGWindowID)
        /// In the Mac's own full screen: never moved; it streams by itself.
        case fullScreen(CGWindowID)
        /// Not one Sill can move (no standard Accessibility window): it streams by itself.
        case cannotMove(CGWindowID)
        /// No such window on screen (a thumbnail's: closed meanwhile; an app's: none, so it is opened and waited for).
        case none
    }

    /// A thumbnail's window `id` among its app's windows on screen (`windows`), or, with `id` nil, the app's own choice
    /// (VirtualDesktopApps.choose), for the Desktop at `target` among the displays' bounds `screens`.
    static func choose(_ id: CGWindowID?, in windows: [VirtualDesktopApps.Window], target: CGRect, among screens: [CGRect]) -> Choice {
        guard let id else {
            switch VirtualDesktopApps.choose(windows, virtualDesktop: target, among: screens) {
            // In full screen on that Desktop: by itself too, as its thumbnail's is, never filled where it is.
            case .there(let w): return windows.contains { $0.id == w && $0.fullScreen } ? .fullScreen(w) : .there(w)
            case .move(let w): return .move(w)
            case .fullScreen(let w): return .fullScreen(w)
            case .none: return .none
            }
        }
        guard let w = windows.first(where: { $0.id == id }) else { return .none }
        if !w.standard { return .cannotMove(id) }
        if w.fullScreen { return .fullScreen(id) }
        return DesktopWindowLedger.isOn(w.frame, target, among: screens) ? .there(id) : .move(id)
    }

    /// Which of the windows Accessibility has for an app (`windows`) each listed one (`listed`) is, both front to back: its
    /// own, one to one (WindowPairs), for Fill the Desktop gives every window it brings one frame. Until 2026-12-30 each took
    /// the first with its frame, so a pick of an app's second window brought the first forward again. A listed one left with
    /// none, where Accessibility has a single window at its frame, is a layer of that window, or the window under one.
    static func own(_ listed: [WindowPairs.Seen], among windows: [WindowPairs.Seen]) -> [Int?] {
        zip(listed, WindowPairs.match(listed, to: windows)).map { l, at in
            if let at { return at }
            let there = windows.indices.filter { WindowPairs.apart(l.frame, windows[$0].frame) != nil }
            return there.count == 1 ? there[0] : nil
        }
    }

    // MARK: How

    /// The usable area in whole points, inside it: Fill the Desktop's frame.
    static func filled(_ area: CGRect) -> CGRect {
        let x = area.minX.rounded(.up), y = area.minY.rounded(.up)
        return CGRect(x: x, y: y, width: max(0, area.maxX.rounded(.down) - x), height: max(0, area.maxY.rounded(.down) - y))
    }

    /// A window of `size` in the middle of `area`, in whole points; one larger than the area each way at its top or left
    /// edge, so its title bar stays in reach.
    static func centred(_ size: CGSize, in area: CGRect) -> CGRect {
        let x = max(area.minX.rounded(.up), (area.midX - size.width / 2).rounded())
        let y = max(area.minY.rounded(.up), (area.midY - size.height / 2).rounded())
        return CGRect(x: x, y: y, width: size.width, height: size.height)
    }

    /// Where a window at `frame` goes: Fill the Desktop, the area filled; there already (`there`), where it is; else at the
    /// same share of the room as in `from` (its own display's visible area), no larger than `area`.
    static func spot(_ frame: CGRect, from: CGRect, to area: CGRect, fill: Bool, there: Bool) -> CGRect {
        if fill { return filled(area) }
        return there ? frame : VirtualDesktopApps.placed(frame, from: from, to: area)
    }

    /// Two sizes the same, give or take a point (an app rounds what it is given).
    static func sameSize(_ a: CGSize, _ b: CGSize) -> Bool { abs(a.width - b.width) <= 1 && abs(a.height - b.height) <= 1 }

    /// Whether Fill the Desktop sizes a window: not one Accessibility says cannot be sized (`sizeSettable`), nor one whose
    /// zoom button is off (`zoomEnabled`): a double click on its title bar would not fill the screen either. nil: not said
    /// (a window without that button), so it is tried.
    static func takesFill(sizeSettable: Bool?, zoomEnabled: Bool?) -> Bool { sizeSettable != false && zoomEnabled != false }

    /// Whether a window of `size` fills `area`, for its line: nine tenths of it each way (a terminal rounds to its letters).
    static func fills(_ size: CGSize, _ area: CGRect) -> Bool {
        size.width >= area.width * 0.9 && size.height >= area.height * 0.9
    }

    /// Whether a window comes forward before it is placed: one on the Desktop shown already (`there`), on a screen. One
    /// from another display, or of a hidden app, is placed first, so it shows only where it goes.
    static func forwardFirst(_ choice: Choice, hidden: Bool) -> Bool {
        if case .there = choice { return !hidden }
        return false
    }

    /// What became of a window brought to the Desktop.
    enum Brought: Equatable {
        /// Moved there from `from`, now at `to` (read back).
        case moved(from: CGRect, to: CGRect)
        /// There already, now at this frame (filled, or as it was).
        case stayed(CGRect)
        /// Not there: Accessibility refused, or its app kept it where it was.
        case refused
        /// No frame: closed meanwhile, or its app does not answer.
        case gone
    }

    /// One window to the Desktop at `target` (`area` its visible area, `screens` every display's bounds): its frame read, put
    /// at `spot`, read back and judged there as the window server would (DesktopWindowLedger.isOn); with `fill`, one whose
    /// size is not the area's then centred at the size it took. `takesFill` false: never sized, centred at its own size at
    /// once; one there already that takes no other size (its largest, say) the same, so it never jumps to the area's corner
    /// and back. `keepsHome` (the Virtual Desktop): one moved there keeps the frame it had in `homes`, so it goes back there
    /// when the Virtual Desktop goes.
    static func bring<A: DesktopWindowLedger.Access>(_ id: CGWindowID, _ w: A.W, to target: CGRect, area: CGRect, screens: [CGRect],
                                                      fill: Bool, takesFill: Bool = true, keepsHome: Bool, on a: inout A,
                                                      homes: inout VirtualDesktopApps.Homes) -> Brought {
        guard let frame = a.frame(w) else { return .gone }
        let there = DesktopWindowLedger.isOn(frame, target, among: screens)
        let from = a.visibleArea(around: frame).flatMap { $0.intersects(frame) ? $0 : nil } ?? frame
        var want = spot(frame, from: from, to: area, fill: fill, there: there)
        if fill, !takesFill {
            want = centred(frame.size, in: area)
        } else if fill, there, !sameSize(frame.size, want.size) {
            _ = a.setSize(w, want.size)
            if let took = a.frame(w), sameSize(took.size, frame.size) { want = centred(took.size, in: area) }
        }
        if want != frame { _ = a.put(w, at: want) }
        guard var took = a.frame(w), DesktopWindowLedger.isOn(took, target, among: screens) else { return .refused }
        if fill, takesFill, !sameSize(took.size, want.size) {
            let middle = centred(took.size, in: area)
            if middle.origin != took.origin {
                _ = a.put(w, at: middle)
                took = a.frame(w) ?? took
            }
        }
        if there { return .stayed(took) }
        if keepsHome { homes.brought(id, from: frame) }
        return .moved(from: frame, to: took)
    }

    // MARK: The lines (Sill.log: an app's name, never a window's title)

    /// "Desktop: Mail's window moved to DELL U2723QE for iPad mini, from (40,60,1600×1000) to (2560,25,2560×1415), filling it."
    /// `ownSize`: Fill the Desktop asked, and it keeps its own size.
    static func movedLine(app: String, to target: String, from: CGRect, now: CGRect, filled: Bool, ownSize: Bool = false, fitted: Bool, device: String) -> String {
        "Desktop: \(app)'s window moved to \(target) for \(device), from \(WindowRestore.text(from)) to \(WindowRestore.text(now))"
            + (ownSize ? ownSizeWords : filled ? ", filling it." : fitted ? ", made to fit." : ".")
    }

    /// How a line ends for a window that does not fill the Desktop it was to fill.
    static let ownSizeWords = ", in the middle at its own size (it does not fill a screen)."

    /// "Desktop: Mail's window is on the main display already; brought forward for iPad mini, filling it."
    static func thereLine(app: String, on target: String, filled: Bool, ownSize: Bool = false, device: String) -> String {
        "Desktop: \(app)'s window is on \(target) already; brought forward for \(device)"
            + (ownSize ? ownSizeWords : filled ? ", filling it." : ".")
    }

    /// Why a window streams by itself instead.
    enum Why: Equatable {
        case refused, noAccessibility, fullScreen, cannotMove, noDesktop

        var words: String {
            switch self {
            case .refused: return "Accessibility did not move it there"
            case .noAccessibility: return "Sill needs Accessibility to move windows"
            case .fullScreen: return "it is in full screen on this Mac"
            case .cannotMove: return "Sill cannot move that window"
            case .noDesktop: return "the Desktop was not there yet"
            }
        }
    }

    /// "Desktop: Keynote's window stays where it is (it is in full screen on this Mac); it streams by itself for iPad mini."
    static func byItselfLine(app: String, why: Why, device: String) -> String {
        "Desktop: \(app)'s window stays where it is (\(why.words)); it streams by itself for \(device)."
    }

    /// How often an app opened or brought back for a device is looked at until its first window comes (`looksAgain`): a
    /// window that shows on its own screen first (an app running already, or one that does not stay hidden) shows there no
    /// longer than this after Accessibility knows it (the catalog's 2 s poll alone left it there up to 2 s).
    static let lookEvery = 0.1

    /// Whether a waited app is looked at once more: still waited for (`waited`, its `fill` still kept) and within the wait.
    static func looksAgain(fill: Bool?, waited: Bool, elapsed: Double, wait: Double) -> Bool {
        fill != nil && waited && elapsed >= 0 && elapsed < wait
    }

    /// How long a look waits for the app's answer: an app still launching may not answer Accessibility for seconds. The looks
    /// run on AppReach's queues, never on the main thread, so no device's input waits with them. No answer: no window yet,
    /// and it is looked at again.
    static let lookTimeout = 1.0

    /// An app that was not running is opened hidden, its first window put where it goes, and only then shown, so it never
    /// shows on its own screen first. What a look at it comes to while no window of its could be brought. Some apps make no
    /// window while hidden, or only one Sill cannot move (an Open panel, a splash): those are shown as macOS opens them, and
    /// brought as any app is, soon enough that nobody waits for them. One that shows itself is no longer Sill's to show.
    struct Hidden: Equatable {
        /// How long an app that has launched may show no window at all; one it cannot move alone; and an app at most, launched or not.
        static let noWindow = 3.0, otherWindow = 1.0, most = 10.0

        enum Step: Equatable {
            /// Still hidden, looked at again.
            case wait
            /// Shown as it is.
            case show
            /// Shown, and asked for a window as a click on its Dock icon would: it made none while hidden.
            case showAndAsk
            /// It shows already (a window of its on a screen, or shown again by the person on the Mac).
            case shown
        }

        /// When it was opened; when it was first seen launched with no window; when first with a window, none to bring.
        var opened: Double
        private(set) var launched: Double?
        private(set) var other: Double?
        /// Seen hidden once.
        private(set) var wasHidden = false

        init(opened: Double) { self.opened = opened }

        /// A look at `now` that brought nothing: the app `hidden` or not, `launched` (NSRunningApplication's
        /// `isFinishedLaunching`), `knowsWindow` by Accessibility, and a window of its on a screen (`onScreen`).
        ///
        /// macOS says an app has launched a moment before it says it is hidden, so launched and not hidden is not yet
        /// "shows by itself": that takes a window on a screen, or its having been hidden. Taken as shown in that moment, it
        /// was looked for on the screens alone while it stayed hidden for good, until it was picked again (Calculator, 11 s
        /// twice, and Zoom, 30 s, on 2026-12-24).
        mutating func look(at now: Double, hidden: Bool, launched done: Bool, knowsWindow: Bool, onScreen: Bool = false) -> Step {
            if hidden { wasHidden = true } else if done, wasHidden || onScreen { return .shown }
            if now - opened >= Self.most || now < opened { return .show }
            if knowsWindow {
                launched = nil
                if other == nil { other = now }
                return now - (other ?? now) >= Self.otherWindow ? .show : .wait
            }
            other = nil
            guard done else { return .wait }
            if launched == nil { launched = now }
            return now - (launched ?? now) >= Self.noWindow ? .showAndAsk : .wait
        }
    }

    /// How long an app that runs may take with a window it was asked for before another tap asks it again; one not listed as
    /// running yet, before another tap opens it again.
    static let askAgain = 5.0, openAgain = 3.0

    /// Whether another tap on an app finds its opening under way (`asked` seconds ago, nil: not waited for; `hidden`: Sill
    /// opened it hidden and has not shown it): its window comes for the first tap, and nothing is opened, shown or asked for
    /// again.
    static func underWay(asked: Double?, hidden: Bool, running: Bool) -> Bool {
        guard let asked, asked >= 0 else { return false }
        return running ? hidden || asked < askAgain : asked < openAgain
    }

    /// Whether the window server's list (CGWindowListCopyWindowInfo's, on screen) holds a window of the app `pid` that a look
    /// could take: of the normal layer, not see-through. Without one there is nothing to ask the app for.
    static func onScreen(_ pid: pid_t, in list: [[String: Any]]) -> Bool {
        list.contains { ($0[kCGWindowOwnerPID as String] as? pid_t) == pid && ($0[kCGWindowLayer as String] as? Int) == 0
            && ($0[kCGWindowAlpha as String] as? Double ?? 1) > 0 }
    }

    /// "Desktop: opening Notes for iPad mini; its first window comes to the main display when it appears."
    static func openingLine(app: String, to target: String, device: String) -> String {
        "Desktop: opening \(app) for \(device); its first window comes to \(target) when it appears."
    }

    /// How long a window a device picked in the Dock may take to show on a screen (macOS draws it out for half a second).
    static let dockWait = 1.5

    static func outOfDockLine(app: String, ms: Int) -> String { "Dock: \(app)'s minimized window came out for a pick, after \(ms) ms." }

    static func staysInDockLine(app: String) -> String {
        "Dock: \(app)'s minimized window was picked and did not come out (Accessibility is off, or the app said no); nothing changed."
    }

    /// "Desktop: Preview made no window to bring while hidden; shown as macOS opens it for iPad mini."
    static func shownLine(app: String, device: String) -> String {
        "Desktop: \(app) made no window to bring while hidden; shown as macOS opens it for \(device)."
    }

    /// "Desktop: Notes runs without a window; asked it for one for iPad mini, as a click in the Dock does; it comes to the
    /// main display when it appears."
    static func askedLine(app: String, to target: String, device: String) -> String {
        "Desktop: \(app) runs without a window; asked it for one for \(device), as a click in the Dock does; it comes to \(target) when it appears."
    }

    /// "Desktop: Notes picked again by iPad mini while it opens; its first window still comes to the main display."
    static func underWayLine(app: String, to target: String, device: String) -> String {
        "Desktop: \(app) picked again by \(device) while it opens; its first window still comes to \(target)."
    }

    /// A minimized window (and only that): "Desktop: Notes's window back from the Dock for iPad mini; it comes to the Desktop
    /// when it appears."
    static func unminimizedLine(app: String, device: String) -> String {
        "Desktop: \(app)'s window back from the Dock for \(device); it comes to the Desktop when it appears."
    }

    /// "Desktop: Notes showed no window within 30 s; one it opens later stays where macOS puts it."
    static func expiredLine(app: String, seconds: Double) -> String {
        "Desktop: \(app) showed no window within \(Int(seconds.rounded())) s; one it opens later stays where macOS puts it."
    }

    /// "Desktop: window 812 is no longer on screen; nothing brought for iPad mini."
    static func goneLine(window: CGWindowID, device: String) -> String {
        "Desktop: window \(window) is no longer on screen; nothing brought for \(device)."
    }
}

// MARK: TEST ONLY (SILL_TEST_VD_APPS' said apps on a --synthetic host: nothing opened, moved, picked or activated)

extension VirtualDesktopApps.TestApps {
    /// TEST ONLY: the said app with the window `id`.
    func app(window id: CGWindowID) -> App? { apps.first { $0.id == id } }

    /// TEST ONLY: the coordinator's kind 54 for a said window (`window`) or app (`bundleID`) on a test host, to the said
    /// Desktop `target` among the test stops' `screens`: through `choose` and `bring` on the stand-in, the line a Mac would
    /// print, said so, and the window a Mac would stream by itself instead (nil: none); nil when it has no window on screen
    /// (an app is then waited for).
    mutating func bringToDesktop(window: CGWindowID?, app bundleID: String?, target: DesktopBring.Target, screens: [CGRect], fill: Bool,
                                 device: String, homes: inout VirtualDesktopApps.Homes) -> (line: String, byItself: CGWindowID?)? {
        guard let a = window.flatMap({ self.app(window: $0) }) ?? bundleID.flatMap({ self.app($0) }) else { return nil }
        mac.screens = screens
        let area = mac.visibleArea(around: target.frame) ?? target.frame
        let said = " (TEST ONLY: said; nothing moved or activated.)", saidPick = " (TEST ONLY: said; nothing picked.)"
        switch DesktopBring.choose(window, in: windows(a.bundleID), target: target.frame, among: screens) {
        case .none:
            return nil
        case .fullScreen(let id):
            return (DesktopBring.byItselfLine(app: a.name, why: .fullScreen, device: device) + saidPick, id)
        case .cannotMove(let id):
            return (DesktopBring.byItselfLine(app: a.name, why: .cannotMove, device: device) + saidPick, id)
        case .there(let id), .move(let id):
            switch DesktopBring.bring(id, id, to: target.frame, area: area, screens: screens, fill: fill, takesFill: !a.fixed,
                                      keepsHome: target.virtual, on: &mac, homes: &homes) {
            case .moved(let from, let to):
                return (DesktopBring.movedLine(app: a.name, to: target.name, from: from, now: to, filled: fill,
                                               ownSize: fill && !DesktopBring.fills(to.size, area),
                                               fitted: VirtualDesktopApps.fitted(from, to: area), device: device) + said, nil)
            case .stayed(let now):
                return (DesktopBring.thereLine(app: a.name, on: target.name, filled: fill, ownSize: fill && !DesktopBring.fills(now.size, area),
                                               device: device) + said, nil)
            case .refused, .gone:
                return (DesktopBring.byItselfLine(app: a.name, why: .refused, device: device) + saidPick, id)
            }
        }
    }
}
