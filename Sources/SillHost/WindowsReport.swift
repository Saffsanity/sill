import AppKit
import CoreGraphics
import Foundation
import StreamProtocol

/// `SillHost --print-windows`: this Mac's windows and Spaces as the window server has them, and what the devices' list makes
/// of each (CatalogWindows): a tile, a tile in full screen, or left out and why (issues #456, #457, #422). Read once and
/// only read: nothing is captured, moved or brought forward, no permission is asked for, and no title is printed, only
/// whether there is one. For a thumbnail that should not be there, or a window that is not: run it while it happens.
package enum WindowsReport {
    package static func lines() -> [String] {
        var out: [String] = []
        if !CGPreflightScreenCaptureAccess() {
            out.append("macOS gives other apps' titles only with Screen Recording, which this program does not have: every window reads as untitled below.")
        }
        let displays = WindowCatalog.onlineDisplayIDs().map { CGDisplayBounds($0) }
        out.append("Displays: " + displays.map(WindowRestore.text).joined(separator: ", "))
        let spaces = SpaceReader.read()
        if let spaces {
            for s in spaces.screens {
                out.append("Spaces of \(s.key.prefix(8)): " + s.spaces.map { space in
                    "\(space.id) \(kind(space))\(space.id == s.shown ? ", showing" : ""), \(space.open.count) open"
                }.joined(separator: "; "))
            }
        } else {
            out.append("Spaces: the window server does not say.")
        }
        let windows = read()
        let shown = windows.filter(\.onScreen).map(\.placed), rest = windows.filter { !$0.onScreen }.map(\.placed)
        let look = CatalogWindows.look(onScreen: shown, all: shown + rest, spaces: spaces, displays: displays,
                                       covered: spaces?.covered(last: [:]) ?? [], streaming: nil)
        for w in windows where w.placed.frame.width > 40 && w.placed.frame.height > 40 && (w.layer == 0 || look.strips.contains(w.placed.id)) {
            let space = spaces?.screens.flatMap(\.spaces).filter { $0.open.contains(w.placed.id) }.map { "\($0.id)" }.joined(separator: ", ") ?? ""
            out.append("\(w.app) #\(w.placed.id), layer \(w.layer), \(WindowRestore.text(w.placed.frame)), "
                       + (w.onScreen ? "on a screen" : space.isEmpty ? "closed or hidden" : "in Space \(space), on no screen")
                       + ", \(w.placed.untitled ? "untitled" : "titled"): " + verdict(w, look))
        }
        return out
    }

    private static func kind(_ s: MacSpaces.Space) -> String { s.fullScreen ? "an app's full screen" : s.desktop ? "a desktop" : "macOS's own" }

    private static func verdict(_ w: Listed, _ look: CatalogWindows.Look) -> String {
        if look.strips.contains(w.placed.id) { return "left out, the toolbar of a window in full screen" }
        guard w.placed.listable else { return "left out, no app's window" }
        guard w.onScreen || look.away.contains(w.placed.id) else { return "left out, not open on a screen" }
        return look.fullScreen[w.placed.id].map { "listed, in full screen with \(WindowRestore.text($0)) of its display" } ?? "listed"
    }

    private struct Listed {
        let app: String
        let layer: Int
        let onScreen: Bool
        let placed: CatalogWindows.Placed
    }

    /// The window server's plain list, front to back, each app's bundle identifier from the running app.
    private static func read() -> [Listed] {
        guard let list = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] else { return [] }
        return list.compactMap { info in
            guard let id = info[kCGWindowNumber as String] as? CGWindowID, let pid = info[kCGWindowOwnerPID as String] as? pid_t,
                  let b = info[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: b as CFDictionary) else { return nil }
            let app = info[kCGWindowOwnerName as String] as? String, title = info[kCGWindowName as String] as? String ?? ""
            let layer = info[kCGWindowLayer as String] as? Int ?? -1
            let plain = CatalogWindows.Window(title: title, appName: app, bundleID: NSRunningApplication(processIdentifier: pid)?.bundleIdentifier,
                                              pid: pid, layer: layer, width: Double(frame.width), height: Double(frame.height))
            return Listed(app: SafeText.label(app ?? "", limit: 40), layer: layer, onScreen: info[kCGWindowIsOnscreen as String] as? Bool ?? false,
                          placed: CatalogWindows.Placed(id: id, pid: pid, title: title, listable: CatalogWindows.lists(plain, ownPID: ProcessInfo.processInfo.processIdentifier),
                                                        frame: frame))
        }
    }
}
