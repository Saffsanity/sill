import CoreGraphics
import Foundation

/// Which of ScreenCaptureKit's on-screen windows the catalog lists: the tiles in a device's window
/// strip (WindowCatalog.refreshWindows). Pure, on plain values, so `Tests/checks/catalog-windows`
/// holds it.
///
/// An app's window is one whose owner has a name (the window server's own windows, the menu bar's
/// and the wallpaper's backstops, have none), on the normal layer 0 (the wallpaper, the desktop's
/// icons and its widgets sit below it; the menu bar, the Dock and panels above), larger than
/// 100 × 100 points, and not this process's (Sill's Settings, its log, the pairing window with its
/// code). Of those, a helper's window (`Helper`) is left out too: it has no picture of its own, and
/// a device showed it as a blank tile that nothing could bring forward (issue #114).
///
/// Beside the windows on the screen, the ones an app's full screen would take from the list: `look`, at the end.
enum CatalogWindows {
    /// One window as ScreenCaptureKit lists it: an SCWindow and its owningApplication, in plain values.
    struct Window: Equatable {
        var title: String?
        /// The owner's name: nil without an owning application, empty for the window server's own
        /// windows (macOS 27 lists those under an owner with no name and no bundle identifier).
        var appName: String?
        /// The owner's bundle identifier: empty for a process with no bundle (a tool run from a
        /// shell, whose windows macOS lists under its executable's name).
        var bundleID: String?
        var pid: Int32
        var layer: Int
        var width: Double
        var height: Double
    }

    /// Why a window that passes `isAppWindow` is still no app's window.
    enum Helper: Equatable {
        /// "LayerProbeParent": AppKit and SwiftUI make one for themselves when a display appears (an
        /// off-screen window that probes layer backing on the new screen). It carries the app's name
        /// and no content, showed up as a duplicate tile with a blank thumbnail, and the window server
        /// drops it onto a real display when a virtual display goes away.
        case layerProbe
        /// A window of macOS's own interface (`systemInterface`), whatever its title: Stage Manager's
        /// strip and, from macOS 27, the wallpaper (WindowManager), the Dock and Mission Control,
        /// Control Center, the menu bar's extras, notifications and widgets, the screenshot tools.
        /// None is an app's window, and WindowManager, SystemUIServer, Notification Center and the
        /// screenshot tools have no icon of their own, so a device showed macOS's generic app icon on
        /// a blank tile (issue #114).
        case systemInterface
        /// An untitled window of a process with no bundle identifier: a tool's overlay or helper (a
        /// window border, a highlight), with no title or icon to show it by.
        case untitledWithoutBundle
    }

    /// The owners whose windows are macOS's own interface, lowercased (bundle identifiers compare
    /// without regard to case). The same owners ScreenCaptureKit recorders leave out of their
    /// window pickers. Not the open and save panel service (`com.apple.appkit.xpc.*`): apps' Open and
    /// Save panels are its windows (ordinary apps' too: Chrome's and Keychain Access's on macOS 27.0.1,
    /// the verification of 2026-10-29), and they are windows someone works in.
    static let systemInterface: Set<String> = [
        "com.apple.windowmanager",          // Stage Manager, window tiling; the wallpaper from macOS 27
        "com.apple.dock",                   // the Dock, Mission Control, the wallpaper before macOS 27
        "com.apple.controlcenter",
        "com.apple.systemuiserver",
        "com.apple.notificationcenterui",
        "com.apple.screencaptureui",
    ]

    /// The catalog's filter before issue #114: an app's window by its owner, layer, size and process.
    static func isAppWindow(_ w: Window, ownPID: Int32) -> Bool {
        guard let name = w.appName, !name.isEmpty else { return false }
        return w.layer == 0 && w.width > 100 && w.height > 100 && w.pid != ownPID
    }

    /// Which helper's window this is, if any (judged on its own, not only for an app's window).
    static func helper(_ w: Window) -> Helper? {
        if (w.title ?? "").lowercased().contains("layerprobe") { return .layerProbe }
        let id = (w.bundleID ?? "").lowercased()
        if systemInterface.contains(id) { return .systemInterface }
        let untitled = (w.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if untitled && id.isEmpty { return .untitledWithoutBundle }
        return nil
    }

    /// Whether a device's window strip gets this window.
    static func lists(_ w: Window, ownPID: Int32) -> Bool {
        isAppWindow(w, ownPID: ownPID) && helper(w) == nil
    }

    /// The lines the catalog prints for the windows one look left out that the filter before issue
    /// #114 would have listed: one per owner for as long as the host runs (`named` keeps which), so
    /// Sill.log names what a device no longer sees. LayerProbeParent's windows were left out before
    /// and print nothing.
    static func leftOutLines(_ windows: [Window], ownPID: Int32, named: inout Set<String>) -> [String] {
        var lines: [String] = []
        for w in windows where isAppWindow(w, ownPID: ownPID) {
            guard let kind = helper(w), kind != .layerProbe else { continue }
            let name = w.appName ?? "", id = w.bundleID ?? ""
            guard named.insert("\(id) \(name)").inserted else { continue }
            lines.append(kind == .systemInterface
                ? "Catalog: leaving out the windows of \(name) (\(id)): they are macOS's own, not an app's."
                : "Catalog: leaving out the untitled windows of \(name) (no bundle identifier): a helper's, not an app's.")
        }
        return lines
    }

    // MARK: Native tab switches (#366)

    /// An on-screen window's identity and frame, for spotting a macOS native tab switch (issue #366):
    /// in a group of macOS's own window tabs (Ghostty's, the issue's; any app that uses them) each tab
    /// is its own NSWindow with its own CGWindowID, and only the active tab is on screen, at the same
    /// frame. A browser that draws its own tabs (Chrome) keeps one window and needs none of this.
    struct Tab: Equatable {
        var id: UInt32
        var pid: Int32
        var x: Double
        var y: Double
        var width: Double
        var height: Double

        func sameFrame(as other: Tab) -> Bool {
            abs(x - other.x) <= 2 && abs(y - other.y) <= 2
                && abs(width - other.width) <= 2 && abs(height - other.height) <= 2
        }
    }

    /// Native tab switches between two looks (`oldID -> newID`, issue #366): an on-screen window that
    /// left the list while a new on-screen window of the same process appeared at the same frame
    /// (±2 pt). Paired one-to-one in list order. Not one still open in a Space that does not show, or put
    /// aside by Stage Manager (`away`, MacSpaces): another window of its app at its frame, two in full
    /// screen say, only shows in its place, and a tab behind another is open nowhere.
    static func tabSwaps(from previous: [Tab], to current: [Tab], away: Set<UInt32> = []) -> [UInt32: UInt32] {
        let currentIDs = Set(current.map(\.id))
        let previousIDs = Set(previous.map(\.id))
        let gone = previous.filter { !currentIDs.contains($0.id) && !away.contains($0.id) }
        let arrived = current.filter { !previousIDs.contains($0.id) }
        var used = Set<UInt32>()
        var swaps: [UInt32: UInt32] = [:]
        for old in gone {
            if let next = arrived.first(where: { !used.contains($0.id) && $0.pid == old.pid && $0.sameFrame(as: old) }) {
                swaps[old.id] = next.id
                used.insert(next.id)
            }
        }
        return swaps
    }

    /// The bar's window order (`seenOrder`) updated for `currentIDs`, keeping a swapped tab in the
    /// slot its previous tab held (#366) and appending genuinely new windows at the end.
    static func orderedIDs(seenOrder: [UInt32], currentIDs: [UInt32], swaps: [UInt32: UInt32]) -> [UInt32] {
        let live = Set(currentIDs)
        var replaced: [UInt32] = []
        for id in seenOrder {
            let mapped = swaps[id] ?? id
            if live.contains(mapped), !replaced.contains(mapped) {
                replaced.append(mapped)
            }
        }
        for id in currentIDs where !replaced.contains(id) {
            replaced.append(id)
        }
        return replaced
    }

    /// The tab switches still to follow after a look (`old -> newest`), from those the coordinator has
    /// not taken (`existing`) and this look's (`next`). A chain leads to the tab that shows now (`A -> B`
    /// then `B -> C`: `A -> C`, and `B -> C` for a device that picked B meanwhile); a switch back is the
    /// switch it is (`A -> B` then `B -> A`: `B -> A`, so a device that streams B follows it to A), and
    /// none goes from a tab to itself. One is kept only while its new tab is on the screen (`onScreen`,
    /// this look's: one closed or minimized is nothing to follow) and its old window off it, but for the
    /// window that streams (`streaming`), whose switch is owed to it while a switch in flight holds the
    /// coordinator back. A window on the screen again that streams nothing was not replaced after all (a
    /// tab moved into a window of its own): a device that picks it later must not follow a switch from
    /// before. A switch owed stands against a later one of the same window, which it can make only once it
    /// is on the screen again: when the tab it switched to was moved into a window of its own, the person
    /// went with that tab, not with the group the window shows in again. Without these, a switch made
    /// while another window streamed lost the one back to it (`A -> B` then `B -> A` came to nothing), and
    /// a window picked after it was moved out of its tabs followed the switch made before (#368's review).
    static func mergedSwaps(existing: [UInt32: UInt32], next: [UInt32: UInt32], onScreen: Set<UInt32>,
                            streaming: UInt32?) -> [UInt32: UInt32] {
        var out: [UInt32: UInt32] = [:]
        for (old, mid) in existing { out[old] = next[mid] ?? mid }
        for (old, new) in next where out[old] == nil { out[old] = new }
        return out.filter { $0.key != $0.value && onScreen.contains($0.value) && ($0.key == streaming || !onScreen.contains($0.key)) }
    }

    // MARK: The Mac's full screen, and windows in a Space that does not show (#456, #457, #422)

    /// A window as these rules judge it: whose it is, its title, whether it could be a tile (`lists`; a toolbar's window
    /// shorter than a tile counts for the window it belongs to), and where it is.
    struct Placed: Equatable {
        var id: UInt32
        var pid: Int32
        var title: String
        var listable: Bool
        var frame: CGRect

        var untitled: Bool { title.allSatisfy(\.isWhitespace) }
    }

    /// What one look at the windows makes of full screen.
    struct Look: Equatable {
        /// The windows in the Mac's own full screen, on the screen or in a Space that does not show, each with what of its
        /// display is its own: the window with its toolbar's.
        var fullScreen: [UInt32: CGRect] = [:]
        /// Their apps' second windows (`isStrip`): never tiles.
        var strips: Set<UInt32> = []
        /// The windows to list though no screen shows them.
        var away: Set<UInt32> = []
    }

    /// How far apart two edges may be and still be the same (the window server's and an app's rounding).
    static let edge: CGFloat = 2

    /// Whether `w` is the second window an app shows beside its window `v` in full screen: its toolbar, as macOS keeps it
    /// there, in a window of its own. Issue #456's white thumbnail, as Sill's own log had it (macOS 27.2.1, 2026-11-29):
    /// Google Chrome in full screen on a 1512 × 979-point display is a titled window from y 122 to the display's bottom,
    /// and an untitled one, 1512 × 158, from the display's top to just under that window's; eight more in the logs, 115 to
    /// 158 points tall. So: no title (or the window's own), the same app, exactly as wide and at the same left edge,
    /// starting no lower than the window and reaching it, and less tall; one as tall or taller only untitled beside a
    /// titled window, so of two alike neither goes.
    static func isStrip(_ w: Placed, of v: Placed) -> Bool {
        guard w.id != v.id, w.pid == v.pid, w.untitled || w.title == v.title,
              abs(w.frame.minX - v.frame.minX) <= edge, abs(w.frame.width - v.frame.width) <= edge,
              w.frame.minY <= v.frame.minY + edge, w.frame.maxY >= v.frame.minY - edge else { return false }
        return w.frame.height < v.frame.height - edge || w.untitled && !v.untitled
    }

    /// One look: `onScreen` the windows on the screen, `all` every window there is where the look asked for them
    /// (`asksForAll`; empty otherwise), `spaces` the Mac's Spaces (nil where the window server does not say), `displays`
    /// their bounds, `covered` the windows of the desktops that apps in full screen cover (MacSpaces.covered) and
    /// `streaming` the window a device watches.
    ///
    /// - **In full screen**: the windows of a full-screen Space that fill it (`filling`). Without the Spaces, a window that
    ///   covers a display from its very top edge, where no ordinary window can be: the menu bar is there.
    /// - **Listed though no screen shows them**: a window in full screen whose Space does not show (#422); while an app's
    ///   full screen shows, the windows of the desktop it covers, which are where they were; and the window a device
    ///   watches, for as long as it is open (#346).
    /// - **A Space that slides away** (`sliding`): the window server names the Space that will show as the slide begins,
    ///   and for the 0.7 s it lasts the screen still has the windows of the one that goes, at places that are not their
    ///   own. A full-screen Space's are judged together then as at rest, so its toolbar's window is no tile for that
    ///   moment either and its window stays one in full screen (issue #456 again, Sill's own log of 2026-12-24 01:55:06:
    ///   Chrome's toolbar, 1,834 points from its place, was listed at the look a swipe set off, and tapped).
    static func look(onScreen: [Placed], all: [Placed], spaces: MacSpaces?, displays: [CGRect], covered: Set<UInt32>,
                     streaming: UInt32?) -> Look {
        var out = Look()
        let shown = Set(onScreen.map(\.id))
        let away = all.filter { !shown.contains($0.id) }
        // A Space the window server says shows, with none of its windows on the screen: it does not say what holds what.
        if let spaces, spaces.fullScreenShown.allSatisfy({ !$0.isDisjoint(with: shown) }) {
            for open in spaces.fullScreenShown { out.add(filling(onScreen.filter { open.contains($0.id) }, displays)) }
        } else {
            out.add(covering(onScreen, displays))
        }
        guard let spaces else {
            let hidden = covering(away.filter { w in w.listable || w.untitled }, displays)
            out.add(hidden)
            out.away = Set(hidden.windows.keys).filter { id in away.contains { $0.id == id && $0.listable && !$0.untitled } }
            out.fullScreen = out.fullScreen.filter { shown.contains($0.key) || out.away.contains($0.key) }
            return out
        }
        var hidden: Set<UInt32> = []
        for open in spaces.fullScreenAway {
            // Its windows that no screen shows; with none of them so, those the screen still has while it slides away.
            let its = sliding(open, onScreen: onScreen, away: away)
            // A Space that says none of its windows: by their places, as above.
            let f = its.isEmpty ? covering(away.filter { $0.listable || $0.untitled }, displays) : filling(its, displays)
            out.add(f)
            hidden.formUnion(f.windows.keys)
        }
        let open = spaces.open
        out.away = Set(away.filter { w in
            w.listable && !out.strips.contains(w.id)
                && (hidden.contains(w.id) || covered.contains(w.id) || w.id == streaming && open.contains(w.id))
        }.map(\.id))
        return out
    }

    /// The windows of a full-screen Space that does not show (`open`: the ones the window server says are open in it), for
    /// `filling` to judge together: those no screen shows (`away`); with none of them so, those the screen still has, which
    /// is the Space sliding away after the window server named the next one. Some off the screen and some on it is no
    /// slide (a window kept on every Space is open in each): the ones off it alone, as before.
    static func sliding(_ open: Set<UInt32>, onScreen: [Placed], away: [Placed]) -> [Placed] {
        let hidden = away.filter { open.contains($0.id) }
        return hidden.isEmpty ? onScreen.filter { open.contains($0.id) } : hidden
    }

    /// Whether a look needs every window there is, not only those on the screen (one more ScreenCaptureKit call): a
    /// full-screen Space does not show, an app in full screen covers a desktop with windows, or the window a device watches
    /// is on no screen but still open.
    static func asksForAll(onScreen: Set<UInt32>, spaces: MacSpaces, covered: Set<UInt32>, streaming: UInt32?) -> Bool {
        if !spaces.fullScreenAway.isEmpty || !covered.isSubset(of: onScreen) { return true }
        guard let streaming, !onScreen.contains(streaming) else { return false }
        return spaces.open.contains(streaming)
    }

    /// The same without the Spaces: `all` (the window server's plain list) has a titled window off the screen that covers a
    /// display as one in full screen does.
    static func asksForAll(onScreen: Set<UInt32>, all: [Placed], displays: [CGRect]) -> Bool {
        let away = all.filter { !onScreen.contains($0.id) }
        return covering(away, displays).windows.keys.contains { id in away.contains { $0.id == id && $0.listable && !$0.untitled } }
    }

    /// Of one full-screen Space's windows, the ones in full screen, each with its area, and their strips. In full screen: as
    /// tall as the display but for a toolbar or a MacBook's camera above it, down to its bottom edge; two side by side are
    /// two. None so (an app that holds its window smaller there): the largest.
    static func filling(_ its: [Placed], _ displays: [CGRect]) -> (windows: [UInt32: CGRect], strips: Set<UInt32>) {
        let strips = Set(its.filter { w in its.contains { isStrip(w, of: $0) } }.map(\.id))
        let rest = its.filter { !strips.contains($0.id) && $0.listable }
        var full = rest.filter { w in
            displays.contains { d in
                abs(w.frame.maxY - d.maxY) <= edge && w.frame.height >= d.height * 0.75
                    && w.frame.minX >= d.minX - edge && w.frame.maxX <= d.maxX + edge
            }
        }
        if full.isEmpty, let largest = rest.max(by: { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }) { full = [largest] }
        return (Dictionary(uniqueKeysWithValues: full.map { ($0.id, area($0, among: its)) }), strips)
    }

    /// Of `windows`, wherever they are, those that cover a display with their strips, and those strips.
    static func covering(_ windows: [Placed], _ displays: [CGRect]) -> (windows: [UInt32: CGRect], strips: Set<UInt32>) {
        var full: [UInt32: CGRect] = [:]
        var strips: Set<UInt32> = []
        for w in windows where w.listable && !windows.contains(where: { isStrip(w, of: $0) && covers(area($0, among: windows), displays) }) {
            let whole = area(w, among: windows)
            guard covers(whole, displays) else { continue }
            full[w.id] = whole
            strips.formUnion(windows.filter { isStrip($0, of: w) }.map(\.id))
        }
        return (full, strips)
    }

    /// What of its display a window in full screen has: itself with its strips, whichever their height.
    static func area(_ v: Placed, among windows: [Placed]) -> CGRect {
        windows.filter { isStrip($0, of: v) }.reduce(v.frame) { $0.union($1.frame) }
    }

    /// Whether `area` is all of one display, to its very edges.
    static func covers(_ area: CGRect, _ displays: [CGRect]) -> Bool {
        displays.contains { d in
            abs(area.minX - d.minX) <= edge && abs(area.minY - d.minY) <= edge
                && abs(area.maxX - d.maxX) <= edge && abs(area.maxY - d.maxY) <= edge
        }
    }

    // MARK: Windows minimized to the Dock (Noah, 2026-12-23: "If an app is minimized it should still show in the menu launcher")

    /// Of the windows the window server calls minimized (`marked`, MacSpaces.minimized), the ones a device's list has, marked
    /// so (`WindowInfo.minimized`): an app's window (`lists`) that no screen shows, one on its way into the Dock or out of it
    /// being the screen's still. `all`: every window there is.
    static func minimized(_ marked: Set<UInt32>, onScreen: Set<UInt32>, all: [Placed]) -> Set<UInt32> {
        Set(all.filter { $0.listable && marked.contains($0.id) && !onScreen.contains($0.id) }.map(\.id))
    }

    /// Whether a look needs every window there is for them (one more ScreenCaptureKit call): one was minimized that no look
    /// has asked for yet (`asked`), so a window left in the Dock costs that call once, not at every look.
    static func asksForAll(minimized marked: Set<UInt32>, asked: Set<UInt32>) -> Bool { !marked.isSubset(of: asked) }

    /// The line for an app's strip left out: once per app for as long as the host runs (`named`), so Sill.log says what a
    /// device no longer sees, and where it was.
    static func stripLines(_ look: Look, _ windows: [Placed], names: [UInt32: String], named: inout Set<String>) -> [String] {
        windows.filter { look.strips.contains($0.id) && $0.listable }.compactMap { w in
            let name = names[w.id] ?? "an app"
            guard named.insert("full screen \(name)").inserted else { return nil }
            let f = w.frame
            return "Catalog: leaving out \(name)'s window \(w.id), untitled, \(Int(f.width))×\(Int(f.height)) at \(Int(f.minX)),\(Int(f.minY)): the toolbar of its window in full screen, not a window."
        }
    }
}

private extension CatalogWindows.Look {
    mutating func add(_ found: (windows: [UInt32: CGRect], strips: Set<UInt32>)) {
        fullScreen.merge(found.windows) { _, new in new }
        strips.formUnion(found.strips)
    }
}
