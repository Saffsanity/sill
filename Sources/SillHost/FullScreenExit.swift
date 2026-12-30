import CoreGraphics
import Foundation

/// The window a device watches leaves the Mac's own full screen, or goes from one Space to another there: what the
/// catalog and the coordinator make of the second or two macOS takes for it.
///
/// Found 2026-12-24 in Noah's own log, five times of five since midnight (docs/steps/2026-12-24-fullscreen-exit.md). As
/// Google Chrome, Safari and Claude left full screen, one look had the window on no list and, in its place, an untitled
/// window of the same app at the same frame, new, which was gone again within 2.4 s: "Tab switched in Claude: window
/// 93 → 7599 ()." Sill took it for another tab of the window (`CatalogWindows.tabSwaps`, #366), streamed it, macOS refused
/// ("The stream is nil"), and the device fell to the Desktop, though the window it watched was there all along.
///
/// So, of a window that was in full screen at the last look:
/// - **Another tab** (`sift`) is one with a title that is itself in a full-screen Space that shows (`tabs`): followed at
///   once, as an ordinary window's. macOS's own window had no title in any of the ten exits in the log. Of anything else,
///   one that stays: with a title for `tabHolds`, without one for `untitledHolds`, longer than macOS's own window was ever
///   seen. Until then nothing follows it, and an untitled one is no tile (`hidden`).
/// - **The window itself** (`follow`) stays listed, as one no screen shows, for as long as the window server has it, at
///   most `longest`: its picture goes on, and nothing is chosen in its place. Closed, it goes at once, as before; so it
///   does when its app is hidden, for no slide brings a hidden app's window back.
/// - **The catalog looks sooner** meanwhile (`looksSoon`), so the picture is made again within a moment of its return.
/// - **Its picture is made again** once it rests (`Rest`): out of full screen by Accessibility, and where it was a moment
///   before.
///
/// A window streaming from Sill's own display is given the same wait since 2026-12-30, whether it was in full screen or not
/// (`putAway`): until then the catalog kept one no screen shows listed for as long as the window server knew its number,
/// which is true of a closed window its app keeps, a hidden and a minimized one, and the device had an empty picture.
///
/// `Again` is the other half: a window whose capture does not start is tried again before anything is given up.
///
/// Pure (Foundation, CoreGraphics), the clock the caller's (seconds): `Tests/checks/full-screen-exit`.
struct FullScreenExit: Equatable {
    /// How long a titled window has to stay in the place of one in full screen to be its next tab.
    static let tabHolds = 1.0
    /// The same for one without a title: macOS's own was gone within 2.4 s in the three of the five the log can tell.
    static let untitledHolds = 3.0
    /// How long the watched window may be on no list before it counts as gone.
    static let longest = 4.0
    /// How long one on Sill's display that leaves full screen may be unknown to the window server itself: as long as its
    /// staging waits for one so (VirtualStage.prepare, 5c; seen for up to a second on 2026-09-23).
    static let unknown = 1.5
    /// The catalog's looks meanwhile, and how long they go on after the window came back.
    static let look = 0.25
    static let after = 1.5

    /// What took the place of a window in full screen, and since when.
    struct Owed: Equatable {
        var to: UInt32
        var since: Double
        var titled: Bool
    }
    private(set) var owed: [UInt32: Owed] = [:]
    /// The watched window, on no list since.
    private(set) var leaving: (window: UInt32, since: Double)?
    /// The watched window that is gone, or did not come back in time: nothing waits for it any more.
    private(set) var lost: UInt32?
    private var backAt: Double?

    static func == (a: Self, b: Self) -> Bool {
        a.owed == b.owed && a.leaving?.window == b.leaving?.window && a.leaving?.since == b.leaving?.since && a.lost == b.lost && a.backAt == b.backAt
    }

    // MARK: Another tab, or macOS's own window

    /// The windows of one look that are an app's own in full screen, and not macOS's for its slide: with a title (`titled`),
    /// `filling` their display as one in full screen does, and open in a full-screen Space that shows. None where the Spaces
    /// cannot be read: then only time tells.
    static func tabs(titled: Set<UInt32>, filling: Set<UInt32>, spaces: MacSpaces?) -> Set<UInt32> {
        guard let spaces else { return [] }
        return titled.intersection(filling).filter { id in spaces.fullScreenShown.contains { $0.contains(id) } }
    }

    /// The tab switches of one look (`CatalogWindows.tabSwaps`) that are followed now. `fullScreen`: the windows in full
    /// screen at the last look; `onScreen`: this look's, `titled` those of them with a title, `tabs` those that are surely a
    /// window of the app's own there.
    mutating func sift(_ swaps: [UInt32: UInt32], fullScreen: Set<UInt32>, onScreen: Set<UInt32>, titled: Set<UInt32>, tabs: Set<UInt32>,
                       now: Double) -> [UInt32: UInt32] {
        var out = swaps
        // One waited for already whose own place another took since: that one, from now.
        for (old, held) in owed {
            if let next = swaps[held.to] { owed[old] = Owed(to: next, since: now, titled: titled.contains(next)) }
        }
        // At the next looks the window is in no full screen any more, and macOS's own, no tile, counts as new again.
        for (old, new) in swaps where fullScreen.contains(old) || owed[old] != nil || leaving?.window == old {
            out[old] = nil
            if owed[old]?.to != new { owed[old] = Owed(to: new, since: now, titled: titled.contains(new)) }
        }
        for (old, var held) in owed {
            guard !onScreen.contains(old), onScreen.contains(held.to) else { owed[old] = nil; continue }
            held.titled = titled.contains(held.to)
            owed[old] = held
            if tabs.contains(held.to) || now - held.since >= (held.titled ? Self.tabHolds : Self.untitledHolds) {
                owed[old] = nil
                out[old] = held.to
            }
        }
        return out
    }

    /// The windows that are no tiles while they wait: macOS's own, by all that can be told of them.
    var hidden: Set<UInt32> { Set(owed.values.filter { !$0.titled }.map(\.to)) }

    // MARK: The watched window

    /// Whether the watched window, on Sill's own display (`staged`: there and on no screen by this look, no other tab in its
    /// place), was put away and not only left out of ScreenCaptureKit's list: the window server has it on no screen either
    /// (`onScreen`) and open in no Space, as one closed, hidden or minimized is (MacSpaces.Space.open). One open somewhere is
    /// well, and stays listed for as long as it is; so does any where the Spaces cannot be read, and one a pick is still
    /// bringing there, which nothing streams yet.
    static func putAway(staged: UInt32?, watched: UInt32?, onScreen: Bool, spaces: MacSpaces?) -> Bool {
        guard let staged, staged == watched, !onScreen, let spaces else { return false }
        return !spaces.open.contains(staged)
    }

    /// Whether this look needs every window there is, to find the watched one: it is on no screen, and was in full screen
    /// at the last look, is on its way out of it, or was put away from Sill's display (`putAway`).
    func asks(watched: UInt32?, fullScreen: Set<UInt32>, onScreen: Set<UInt32>, putAway: Bool = false) -> Bool {
        guard let watched, !onScreen.contains(watched) else { return false }
        return fullScreen.contains(watched) || leaving?.window == watched || putAway
    }

    enum Said: Equatable {
        case left
        case back(Double)
        case hidden
        case gaveUp
    }

    /// One look at the watched window. `listed`: the look has it by itself (on a screen, in a Space, in the Dock);
    /// `wasFullScreen`: in full screen at the last look; `exists`: the window server has it; `hidden`: its app is
    /// hidden (Command-H), which also ends its full screen. `keeps`: it is listed all the same, as one no screen shows.
    /// `followed`: a tab that took its place is followed now. `putAway`: it was on Sill's display (`putAway` above), and is
    /// waited for though it was in no full screen: macOS takes as long to put one into it.
    mutating func follow(watched: UInt32?, listed: Bool, wasFullScreen: Bool, exists: Bool, hidden: Bool, followed: Bool,
                         putAway: Bool = false, now: Double) -> (keeps: Bool, said: Said?) {
        guard let watched else { leaving = nil; lost = nil; backAt = nil; return (false, nil) }
        if let l = leaving, l.window != watched { leaving = nil }
        if lost != watched { lost = nil }
        if listed {
            lost = nil
            guard let l = leaving else { return (false, nil) }
            leaving = nil
            backAt = now
            return (false, .back(now - l.since))
        }
        if followed { leaving = nil; return (false, nil) }
        let sliding = putAway && (wasFullScreen || leaving != nil) && lost == nil && now - (leaving?.since ?? now) < Self.unknown
        if hidden || !exists && !sliding {
            let was = leaving != nil || wasFullScreen || putAway
            if was { lost = watched }
            leaving = nil
            return (false, was && exists ? .hidden : nil)
        }
        if let l = leaving {
            if now - l.since < Self.longest { return (true, nil) }
            leaving = nil
            lost = watched
            return (false, .gaveUp)
        }
        guard wasFullScreen || putAway, lost == nil else { return (false, nil) }
        leaving = (watched, now)
        return (true, .left)
    }

    /// Whether the next look comes after `look`, not the catalog's two seconds.
    func looksSoon(now: Double) -> Bool {
        leaving != nil || !owed.isEmpty || backAt.map { now - $0 < Self.after } == true
    }

    // MARK: Its picture made again

    /// The window is back on a screen: whether it rests, asked every `every` seconds.
    struct Rest {
        static let every = 0.1
        /// Then it is taken as it is.
        static let longest = 1.5
        private var last: CGRect?

        /// `fullScreen`: Accessibility says it is in full screen still.
        mutating func rests(frame: CGRect?, fullScreen: Bool, elapsed: Double) -> Bool {
            defer { last = frame }
            if elapsed >= Self.longest { return true }
            guard !fullScreen, let frame, let last else { return false }
            return WindowRestore.same(frame, last)
        }
    }

    // MARK: A window whose capture does not start

    enum Again {
        /// The waits before each further try: macOS's slide takes about a second.
        static let waits = [0.3, 0.6, 1.0]

        /// CoreGraphics' answer for a window it has nothing to show of now: "Start stream failed", "The stream is nil."
        static func passes(domain: String, code: Int) -> Bool { domain == "CoreGraphicsErrorDomain" && code == 1003 }

        /// The wait before try `tries` + 1 of a window whose start failed `tries` times; nil: given up. `open`: the window
        /// server still has it; `picked`: a device picked something else meanwhile.
        static func wait(tries: Int, passes: Bool, open: Bool, picked: Bool) -> Double? {
            guard passes, open, !picked, tries >= 1, tries <= waits.count else { return nil }
            return waits[tries - 1]
        }

        static func line(_ describe: String, error: String, wait: Double, tries: Int) -> String {
            "Could not start streaming \(describe): \(error). Trying again in \(AnswerWithin.words(wait)) (\(tries) of \(waits.count))."
        }
    }

    // MARK: The lines (Sill.log: an app's name, never a window's title)

    static func line(_ said: Said, app: String, window: UInt32, onSills: Bool = false) -> String {
        if onSills {
            switch said {
            case .left: return "Sill's display: \(app)'s window \(window) is on no screen and in no Space; its picture stays \(AnswerWithin.words(longest)) at most."
            case .back(let s): return "Sill's display: \(app)'s window \(window) is back after \(Int((s * 1000).rounded())) ms."
            case .hidden: return "Sill's display: \(app) was hidden, and its window \(window) with it."
            case .gaveUp: return "Sill's display: \(app)'s window \(window) did not come back in \(AnswerWithin.words(longest)): closed, though \(app) keeps it."
            }
        }
        switch said {
        case .left: return "Full screen: \(app)'s window \(window) left every list as the Mac's full screen changed; its picture stays until a screen shows it again."
        case .back(let s): return "Full screen: \(app)'s window \(window) is back after \(Int((s * 1000).rounded())) ms."
        case .hidden: return "Full screen: \(app) was hidden, and its window \(window) in full screen with it."
        case .gaveUp: return "Full screen: \(app)'s window \(window) did not come back in \(AnswerWithin.words(longest))."
        }
    }

    static func notATab(app: String, window: UInt32, by other: UInt32, titled: Bool) -> String {
        "Full screen: \(app)'s window \(other)\(titled ? "" : ", untitled,") is where window \(window) was; not followed as its next tab unless it stays."
    }
}
