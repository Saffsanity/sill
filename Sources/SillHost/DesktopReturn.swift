import Foundation

/// The Desktop button takes the Mac back from an app in its full screen (Noah, 2026-12-23: "clicking the desktop button
/// gets you back to the original desktop you launched it from. Right now, you need to do a 3 finger swipe back to the
/// desktop even if you cycle the button").
///
/// - A device's pick of a window in the Mac's full screen (FullScreenPick) takes its display to that app's Space. The
///   display is marked (`picked`): Sill took it there, or left it there for a device.
/// - While that shows, the Desktop button's press goes back first (`returns`), to the very desktop the display showed last
///   (MacSpaces.covered: the third of four, not the first; removed meanwhile, the nearest on the app's left). A press after
///   that steps through the displays as ever. An app in full screen no device picked is the Mac's own affair: the button
///   steps past it as before.
/// - Two devices: the mark is the display's, so whichever presses goes back. One app picked from another: the desktop
///   before both. An app that left full screen or quit: a desktop shows, and the press has nothing to undo.
/// - How (`Going`): a window of that desktop is brought forward (SpaceReader.bringForward, as for a pick): the one that was
///   in front there as the app was picked, else any. A desktop with no window: the Mac's own shortcuts Move left and Move
///   right a space, one Space at a time, as a device's three-finger swipe (GestureChords). No call that sets a display's
///   Space is used: the window server has one, but the Dock keeps the Spaces and is not told.
/// - Only the button. A device picks the Desktop by itself too, and before a gesture made over a window: a swipe left of an
///   app in full screen must go one Space left, not one left of the desktop. So the window list says that the button goes
///   back (`WindowList.desktopReturns`) and a device that knows it sends kind 47 then; an older one picks the Desktop as before.
///
/// Pure, on plain values: `Tests/checks/desktop-return`.
struct DesktopReturn: Equatable {
    /// What a pick left of one display.
    struct Opened: Equatable {
        /// The full-screen Spaces picked on it, since a desktop showed there.
        var spaces: Set<UInt64>
        /// The desktop that showed as the first was picked (nil: an app's full screen did already), and its windows then,
        /// front to back.
        var desktop: UInt64?
        var front: [UInt32] = []
    }

    /// By the window server's name of the display (MacSpaces.Screen.key).
    private(set) var opened: [String: Opened] = [:]

    /// The window server's name for all the displays together ("Displays have separate Spaces" off).
    static let together = "Main"

    /// A device picked `window`, in the Mac's full screen; `spaces` as they are before its Space is brought, `front` the
    /// windows on the screens, front to back.
    mutating func picked(_ window: UInt32, in spaces: MacSpaces, front: [UInt32]) {
        guard let s = spaces.screen(fullScreen: window), let its = s.spaces.first(where: { $0.fullScreen && $0.open.contains(window) }) else { return }
        if let now = s.showing, now.desktop {
            opened[s.key] = Opened(spaces: [its.id], desktop: now.id, front: front.filter(now.open.contains))
        } else {
            opened[s.key, default: Opened(spaces: [])].spaces.insert(its.id)
        }
    }

    /// At each look: a display that is gone, or on which none of the picked apps is in full screen any more, is marked no
    /// longer.
    mutating func looked(_ spaces: MacSpaces) {
        opened = opened.filter { key, o in
            spaces.screens.contains { s in s.key == key && s.spaces.contains { o.spaces.contains($0.id) } }
        }
    }

    /// The displays a press of the Desktop button takes back now: the one a device picked the streamed app's full screen on
    /// (`leaving`: the window that streams as it is, FullScreenPick), whichever app's shows there now; and the one the
    /// Desktop shows (`stop`, its name), while a picked app's shows on it.
    func returns(_ spaces: MacSpaces, stop: String?, leaving window: UInt32?) -> [String] {
        spaces.screens.filter { s in
            guard let o = opened[s.key], s.covered(last: nil) != nil else { return false }
            if let window, s.spaces.contains(where: { $0.fullScreen && $0.open.contains(window) }) { return true }
            return (s.key == stop || s.key == Self.together) && o.spaces.contains(s.shown)
        }.map(\.key)
    }

    /// It went back, or cannot: the next press steps.
    mutating func done(_ key: String) { opened[key] = nil }

    // MARK: The way back

    /// Where display `key` goes back to, and the windows that can bring it: the front one there as the app was picked first,
    /// then any other a device's list has (`listed`), each open on that desktop alone (one on every desktop brings none).
    func way(_ key: String, in spaces: MacSpaces, last: [String: UInt64], listed: [UInt32]) -> Going? {
        guard let s = spaces.screens.first(where: { $0.key == key }), let to = s.covered(last: last[key]) else { return nil }
        let elsewhere = spaces.screens.flatMap(\.spaces).filter { $0.id != to.id }.reduce(into: Set<UInt32>()) { $0.formUnion($1.open) }
        let its = to.open.subtracting(elsewhere).intersection(listed)
        let front = (opened[key].flatMap { $0.desktop == to.id ? $0.front : nil } ?? []).filter(its.contains)
        return Going(key: key, desktop: to.id, windows: Array((front + listed.filter { its.contains($0) && !front.contains($0) }).prefix(Going.mostWindows)))
    }

    /// One display on its way back, asked again until it is there.
    struct Going: Equatable {
        enum Step: Equatable {
            /// Bring this window forward, wait for it, and say whether it came (`came`).
            case window(UInt32)
            /// Press the Mac's shortcut Move left, or right, a space.
            case left, right
            case wait
            /// The desktop shows.
            case here
            case givenUp
        }

        /// A window that does not come takes 2.5 s to say so (FullScreenPick.Coming.all): one other is tried.
        static let mostWindows = 2
        /// How long after a step the display may take to show another Space (macOS slides for about 0.7 s).
        static let patience = 1.2
        static let look = 0.05
        /// More Spaces than this apart is no way to go by shortcut (macOS has 16 desktops at most).
        static let mostSteps = 24

        let key: String
        let desktop: UInt64
        private(set) var windows: [UInt32]
        private var steps = 0
        /// The Space that showed as the last step was made; nil before one, and after a window that did not come.
        private var from: UInt64?

        init(key: String, desktop: UInt64, windows: [UInt32]) { self.key = key; self.desktop = desktop; self.windows = windows }

        /// `spaces` now; `elapsed` seconds since the last step was made; `refused`: that step could not be (its window did
        /// not come, its shortcut is off).
        mutating func next(_ spaces: MacSpaces?, elapsed: Double, refused: Bool = false) -> Step {
            guard let s = spaces?.screens.first(where: { $0.key == key }) else { return .givenUp }
            // That desktop was removed meanwhile: any other that shows is back.
            guard let to = s.spaces.firstIndex(where: { $0.id == desktop }) else {
                if s.showing?.desktop == true { return .here }
                return from != nil && elapsed < Self.patience ? .wait : .givenUp
            }
            if s.shown == desktop { return .here }
            if refused {
                guard steps == 0 else { return .givenUp }
                from = nil
            }
            // The last step is still on its way.
            if let from, from == s.shown { return elapsed < Self.patience ? .wait : (steps == 0 ? shortcut(s, to) : .givenUp) }
            if steps == 0, !windows.isEmpty {
                from = s.shown
                return .window(windows.removeFirst())
            }
            return shortcut(s, to)
        }

        private mutating func shortcut(_ s: MacSpaces.Screen, _ to: Int) -> Step {
            guard steps < Self.mostSteps, let at = s.spaces.firstIndex(where: { $0.id == s.shown }) else { return .givenUp }
            steps += 1
            from = s.shown
            return to < at ? .left : .right
        }
    }

    // MARK: The lines (Sill.log)

    /// Desktop `id`'s number among its display's desktops, as Mission Control numbers them, and how many there are.
    static func number(of id: UInt64, on key: String, in spaces: MacSpaces) -> (number: Int, of: Int)? {
        let desktops = spaces.screens.first { $0.key == key }?.spaces.filter(\.desktop) ?? []
        return desktops.firstIndex { $0.id == id }.map { ($0 + 1, desktops.count) }
    }

    static func backLine(_ n: (number: Int, of: Int)?, device: String, ms: Int, byShortcut: Bool) -> String {
        "Desktop: back from the full-screen app to desktop \(n.map { "\($0.number) of \($0.of)" } ?? "?") after \(ms) ms "
            + "(\(byShortcut ? "the Mac's shortcut for a space" : "a window there came forward")), asked by \(device)."
    }

    static func stayedLine(device: String) -> String {
        "Desktop: \(device) asked to go back from the full-screen app, and this Mac's screen stayed on it (no window on the desktop came forward, and Move left a space and Move right a space did nothing)."
    }
}
