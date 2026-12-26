import Foundation
import CoreGraphics

/// Which display a window goes into the Mac's full screen on, asked from a device (kind 15's `fullScreen`: the Full Screen
/// button of a held thumbnail). Noah, 2026-12-24: "the "Fullscreen" toggle should fullscreen on the display that is being
/// shown to the user, not the display the window is currently on."
///
/// macOS makes a window full screen on the display it is on, and moves none that is in full screen. So:
/// - **The Desktop shows** (a Mac screen's stop or the Virtual Desktop), the window on another display: it is moved there
///   first, as picking it there moves it (`DesktopBring.bring`, its own size, made to fit), then made full screen. The
///   device goes on showing that Desktop, where the window now has a Space of its own. On the Virtual Desktop it keeps its
///   home (VirtualDesktopApps.Homes), so it goes back where it was as the Virtual Desktop goes.
/// - **On that display already, or in full screen anywhere** (Exit Full Screen): the button where the window is, as ever.
/// - **One window shows by itself**: the button where the window is, as ever.
/// - **Not moved, or no full screen** (an app without it, a sheet up): nothing half done. The window goes back where it was,
///   and the command's outcome says so.
/// - The Mac shows every device the same source, so with two of them the display shown is the asker's too.
///
/// Pure (Foundation, CoreGraphics), the moves through `Access`: Tests/checks/full-screen-where.
enum FullScreenWhere {
    // MARK: Where

    enum Way: Equatable {
        /// The window's own button, where it is.
        case whereItIs
        /// To the display shown first.
        case toShown
        /// Elsewhere, and Sill cannot move it: left as it is, rather than in full screen where the device does not look.
        case cannot
    }

    /// The way for a window at `frame` (nil: no such window; its button then says no by itself), `fullScreen` now,
    /// `movable` through Accessibility, while the display at `shown` shows among the displays' bounds `screens`.
    static func way(frame: CGRect?, fullScreen: Bool, movable: Bool, shown: CGRect, among screens: [CGRect]) -> Way {
        guard !fullScreen, let frame, !DesktopWindowLedger.isOn(frame, shown, among: screens) else { return .whereItIs }
        return movable ? .toShown : .cannot
    }

    // MARK: How

    /// What an app said to being asked for full screen (WindowSizer.CommandOutcome's three).
    enum Answer: Equatable { case done, refused, noAnswer }

    protocol Access: DesktopWindowLedger.Access {
        /// Whether the app lets the window be asked for full screen; nil when it does not say.
        func takesFullScreen(_ w: W) -> Bool?
        mutating func enterFullScreen(_ w: W) -> Answer
        /// Seconds, on a clock that only goes forward.
        func now() -> Double
        mutating func pause(_ seconds: Double)
    }

    /// Why a window is not in full screen on the display shown.
    enum Why: Equatable {
        /// Closed meanwhile.
        case gone
        /// Its app has no full screen for it.
        case noFullScreen
        /// Accessibility did not move it there, or cannot.
        case notMoved
        /// Asked, and it said no or did not go (a sheet up, a window that cannot be resized).
        case didNotGo
        /// Its app did not answer: it is busy.
        case noAnswer

        var words: String {
            switch self {
            case .gone: return "it closed"
            case .noFullScreen: return "its app has no full screen for it"
            case .notMoved: return "Accessibility did not move it there"
            case .didNotGo: return "it did not go into full screen"
            case .noAnswer: return "its app did not answer"
            }
        }
    }

    /// What came of it.
    enum Came: Equatable {
        /// In full screen on the display shown; it was at `from`.
        case shown(from: CGRect)
        /// Not, and where it was.
        case stayed(Why)
        /// Not, and its app did not put it back: it is at `at`.
        case left(Why, at: CGRect)
    }

    /// How long a window may take from the ask until it says it is in full screen (macOS's slide is about a second).
    static let patience = 3.0
    static let look = 0.05

    /// One window from another display to the one at `target` (`area` its visible area), then into full screen there. An
    /// app that says at once it has none is not moved at all.
    static func bring<A: Access>(_ id: CGWindowID, _ w: A.W, to target: CGRect, area: CGRect, screens: [CGRect], on a: inout A) -> Came {
        guard let was = a.frame(w) else { return .stayed(.gone) }
        if a.takesFullScreen(w) == false { return .stayed(.noFullScreen) }
        var homes = VirtualDesktopApps.Homes()      // the coordinator keeps the home, once it is in full screen
        switch DesktopBring.bring(id, w, to: target, area: area, screens: screens, fill: false, keepsHome: false, on: &a, homes: &homes) {
        case .moved, .stayed: break
        case .refused, .gone: return back(w, to: was, why: .notMoved, on: &a)
        }
        let answer = a.enterFullScreen(w), asked = a.now()
        if answer != .refused {
            while true {
                if a.isFullScreen(w) { return .shown(from: was) }
                guard a.now() - asked < patience else { break }
                a.pause(look)
            }
        }
        return back(w, to: was, why: answer == .noAnswer ? .noAnswer : .didNotGo, on: &a)
    }

    /// Back where it was, judged by where it is read then: nothing half done.
    private static func back<A: Access>(_ w: A.W, to was: CGRect, why: Why, on a: inout A) -> Came {
        if let now = a.frame(w), !WindowRestore.same(now, was) { _ = a.put(w, at: was) }
        guard let at = a.frame(w) else { return .stayed(a.isListed(w) ? .noAnswer : .gone) }
        // It went after all, as it was being put back.
        if a.isFullScreen(w) { return .shown(from: was) }
        return WindowRestore.same(at.origin, was.origin) ? .stayed(why) : .left(why, at: at)
    }

    // MARK: The lines (Sill.log: an app's name, never a window's title)

    /// "Full screen: Claude's window, moved from (0,33,1400×900) to the Virtual Desktop for iPhone Duo, is in full screen there."
    static func shownLine(app: String, from: CGRect, to target: String, device: String) -> String {
        "Full screen: \(app)'s window, moved from \(WindowRestore.text(from)) to \(target) for \(device), is in full screen there."
    }

    /// "Full screen: Claude's window stays where it was, not in full screen on the Virtual Desktop for iPhone Duo (…)."
    static func stayedLine(app: String, why: Why, on target: String, device: String) -> String {
        "Full screen: \(app)'s window stays where it was, not in full screen on \(target) for \(device) (\(why.words))."
    }

    /// "Full screen: Claude's window is not in full screen on the Virtual Desktop for iPhone Duo (…), and did not go back from (…)."
    static func leftLine(app: String, why: Why, at: CGRect, on target: String, device: String) -> String {
        "Full screen: \(app)'s window is not in full screen on \(target) for \(device) (\(why.words)), and did not go back from \(WindowRestore.text(at))."
    }

    static func line(_ came: Came, app: String, on target: String, device: String) -> String {
        switch came {
        case .shown(let from): return shownLine(app: app, from: from, to: target, device: device)
        case .stayed(let why): return stayedLine(app: app, why: why, on: target, device: device)
        case .left(let why, let at): return leftLine(app: app, why: why, at: at, on: target, device: device)
        }
    }

    /// The command's own outcome.
    static func answer(_ came: Came) -> Answer {
        switch came {
        case .shown: return .done
        case .stayed(.noAnswer), .left(.noAnswer, _): return .noAnswer
        case .stayed, .left: return .refused
        }
    }
}

// MARK: TEST ONLY (SILL_TEST_VD_APPS' said apps on a --synthetic host: nothing moved or made full screen)

extension VirtualDesktopApps.Said: FullScreenWhere.Access {
    func takesFullScreen(_ w: CGWindowID) -> Bool? { !noFullScreen.contains(w) }
    mutating func enterFullScreen(_ w: CGWindowID) -> FullScreenWhere.Answer {
        if noFullScreen.contains(w) { return .refused }
        if !stays.contains(w) { fullScreen.insert(w) }      // one that `stays` says yes and never goes, as under a sheet
        return .done
    }
    func now() -> Double { clock }
    mutating func pause(_ seconds: Double) { clock += seconds }
}

extension VirtualDesktopApps.TestApps {
    /// TEST ONLY: the Full Screen button of the said window `id`, while the Desktop at `target` shows (nil: a window by
    /// itself), through the rules above on the stand-in: the command's answer, and the line a Mac would print, said so.
    /// Nil: no such window on screen.
    mutating func pressFullScreen(_ id: CGWindowID, target: DesktopBring.Target?, screens: [CGRect], device: String,
                                  homes: inout VirtualDesktopApps.Homes) -> (answer: FullScreenWhere.Answer, line: String?)? {
        guard let a = app(window: id), let frame = mac.frames[id] else { return nil }
        mac.screens = screens
        let said = " (TEST ONLY: said; nothing moved or made full screen.)"
        let full = mac.isFullScreen(id)
        let way = target.map { FullScreenWhere.way(frame: frame, fullScreen: full, movable: true, shown: $0.frame, among: screens) } ?? .whereItIs
        guard way == .toShown, let target else {
            let answer: FullScreenWhere.Answer = full ? (mac.leaveFullScreen(id) ? .done : .refused) : mac.enterFullScreen(id)
            return (answer, "Full screen: \(a.name)'s window \(mac.isFullScreen(id) ? "in" : "out of") full screen where it is, at \(WindowRestore.text(frame))." + said)
        }
        let area = mac.visibleArea(around: target.frame) ?? target.frame
        let came = FullScreenWhere.bring(id, id, to: target.frame, area: area, screens: screens, on: &mac)
        if case .shown(let from) = came, target.virtual { homes.brought(id, from: from) }
        return (FullScreenWhere.answer(came), FullScreenWhere.line(came, app: a.name, on: target.name, device: device) + said)
    }
}
