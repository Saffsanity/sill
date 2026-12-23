import Foundation

/// The Mac's Spaces as the window server keeps them (SpaceReader reads them), and what the window list makes of them
/// (issues #422, #346). An app in the Mac's own full screen has a Space of its own: while another Space shows, its window
/// is on no screen and was in no list of Sill's; while it shows, the windows of the desktop it covers were not.
///
/// Pure, on plain values: `Tests/checks/full-screen-windows`.
struct MacSpaces: Equatable {
    /// One Space.
    struct Space: Equatable {
        var id: UInt64
        /// The Space of an app in the Mac's full screen, of one window or of two side by side.
        var fullScreen = false
        /// An ordinary desktop. Neither: one of macOS's own.
        var desktop = false
        /// The windows open in it, whether it shows or not: never one closed, minimized or hidden, nor a window's tab
        /// behind the one that shows.
        var open: Set<UInt32> = []
    }

    /// The Spaces of one display, or of them all together with "Displays have separate Spaces" off.
    struct Screen: Equatable {
        /// The window server's name for the display (its UUID, or "Main"): the same for as long as it is there.
        var key: String
        /// The one that shows.
        var shown: UInt64
        /// Left to right, as Mission Control has them.
        var spaces: [Space]

        var showing: Space? { spaces.first { $0.id == shown } }

        /// The desktop an app's full screen on this display covers: the one that showed `last`, else the nearest on its
        /// left (macOS puts an app's Space to the right of the desktop it came from), else the first. Nil while a desktop
        /// shows.
        func covered(last: UInt64?) -> Space? {
            guard let at = spaces.firstIndex(where: { $0.id == shown }), spaces[at].fullScreen else { return nil }
            return spaces.first { $0.id == last && $0.desktop }
                ?? spaces[..<at].last { $0.desktop }
                ?? spaces.first { $0.desktop }
        }
    }

    var screens: [Screen]
    /// The windows minimized to the Dock, whichever desktop they come back to: open in none of the Spaces above.
    var minimized: Set<UInt32> = []

    /// The display with `window` in full screen.
    func screen(fullScreen window: UInt32) -> Screen? {
        screens.first { $0.spaces.contains { $0.fullScreen && $0.open.contains(window) } }
    }

    // MARK: What the list asks

    /// Every window open in some Space: on a screen, in a Space that does not show, or put aside by Stage Manager.
    var open: Set<UInt32> { screens.reduce(into: []) { all, s in for space in s.spaces { all.formUnion(space.open) } } }

    /// The windows open in each full-screen Space that shows, and in each that does not.
    var fullScreenShown: [Set<UInt32>] { fullScreen(shown: true) }
    var fullScreenAway: [Set<UInt32>] { fullScreen(shown: false) }

    private func fullScreen(shown: Bool) -> [Set<UInt32>] {
        screens.flatMap { s in s.spaces.filter { $0.fullScreen && ($0.id == s.shown) == shown }.map(\.open) }
    }

    /// The windows of the desktops that apps in full screen cover now (`last`: the desktop each display showed last).
    func covered(last: [String: UInt64]) -> Set<UInt32> {
        screens.reduce(into: []) { all, s in all.formUnion(s.covered(last: last[s.key])?.open ?? []) }
    }

    /// The desktop each display showed last: the one that shows now, else the one it was (`last`).
    func desktops(after last: [String: UInt64]) -> [String: UInt64] {
        var out = last
        for s in screens { if let now = s.showing, now.desktop { out[s.key] = now.id } }
        return out
    }

    // MARK: Reading

    /// The window server's kinds of Space that matter here (its other kinds are macOS's own).
    static let desktopType: UInt64 = 0, fullScreenType: UInt64 = 4

    /// What the window server answers for the displays' Spaces (an array of dictionaries), read. `open`: the windows open
    /// in the Spaces with these numbers, nil when it did not say. Nil when nothing in the answer is a display's Spaces, or
    /// it does not say what a full-screen Space holds: the list then goes by the windows' places alone.
    static func read(_ raw: [[String: Any]], open: ([UInt64]) -> Set<UInt32>?) -> MacSpaces? {
        var screens: [Screen] = []
        for d in raw {
            guard let key = d["Display Identifier"] as? String, let now = d["Current Space"] as? [String: Any],
                  let shown = number(now["id64"]), let listed = d["Spaces"] as? [[String: Any]] else { continue }
            var spaces: [Space] = []
            for s in listed {
                guard let id = number(s["id64"]), let type = number(s["type"]) else { continue }
                // A full-screen Space holds its windows in tiles, each with a number of its own (one, or two side by side):
                // asked by the Space's number and its tiles', whichever the windows are kept under.
                let windows = open([id] + tiles(s["TileLayoutManager"]))
                if windows == nil, type == fullScreenType { return nil }
                spaces.append(Space(id: id, fullScreen: type == fullScreenType, desktop: type == desktopType, open: windows ?? []))
            }
            if !spaces.isEmpty { screens.append(Screen(key: key, shown: shown, spaces: spaces)) }
        }
        return screens.isEmpty ? nil : MacSpaces(screens: screens)
    }

    private static func number(_ v: Any?) -> UInt64? { (v as? NSNumber)?.uint64Value }

    /// Every Space's number inside a full-screen Space's tiles, however deep they are kept.
    private static func tiles(_ v: Any?) -> [UInt64] {
        if let d = v as? [String: Any] { return (number(d["id64"]).map { [$0] } ?? []) + d.keys.sorted().flatMap { tiles(d[$0]) } }
        if let a = v as? [Any] { return a.flatMap { tiles($0) } }
        return []
    }
}
