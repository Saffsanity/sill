import AppKit
import ApplicationServices
import CoreGraphics
import Darwin
import Foundation

/// MacPanel's calls to macOS. Each may wait on another process, so each is made off the main thread (MacKeyAway).
enum MacPanelCalls {
    /// The windows on screen and the displays, as macOS tells them to any app: no permission, and nothing asked of an app.
    static func look() -> (windows: [MacPanel.Window], displays: [CGRect]) {
        let all = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        var owners: [pid_t: String] = [:]
        let windows = all.compactMap { info -> MacPanel.Window? in
            guard let id = info[kCGWindowNumber as String] as? UInt32, let pid = info[kCGWindowOwnerPID as String] as? pid_t,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary, let frame = CGRect(dictionaryRepresentation: bounds) else { return nil }
            let owner = owners[pid] ?? program(pid)
            owners[pid] = owner
            return MacPanel.Window(id: id, owner: owner, layer: info[kCGWindowLayer as String] as? Int ?? 0, frame: frame)
        }
        var ids = [CGDirectDisplayID](repeating: 0, count: 32), count: UInt32 = 0
        CGGetActiveDisplayList(32, &ids, &count)
        return (windows, ids.prefix(Int(count)).map(CGDisplayBounds))
    }

    /// A program of macOS's own by its name, the same in every language; "" for any other. Those places are sealed: no other app is there.
    private static func program(_ pid: pid_t) -> String {
        var path = [CChar](repeating: 0, count: 4096)
        guard proc_pidpath(pid, &path, UInt32(path.count)) > 0 else { return "" }
        let full = String(cString: path)
        return full.hasPrefix("/System/") || full.hasPrefix("/usr/") && !full.hasPrefix("/usr/local/") ? (full as NSString).lastPathComponent : ""
    }

    static func finder() -> pid_t? { NSRunningApplication.runningApplications(withBundleIdentifier: MacOpening.finder).first?.processIdentifier }

    /// How long an app may take for one question, and all of them together.
    private static let timeout: Float = 0.5
    private static let budget = 2.0

    /// "Force Quit…" chosen in the Apple menu of the first of `apps` that has it, without the menu opening. A posted ⌥⌘esc does
    /// nothing: macOS gives it to loginwindow, which drops it (docs/steps/2026-12-27-system-keys.md). Said back: whose menu, or
    /// what was in the way.
    static func forceQuit(_ apps: [pid_t]) -> (pressed: Bool, how: String) {
        let until = ContinuousClock.now + .seconds(budget)
        var said: [String] = []
        for pid in apps {
            let who = "the Apple menu of process \(pid)"
            guard let items = appleMenu(pid) else { said.append("\(who): not read"); continue }
            var escapes: [Int?] = []
            for item in items {
                guard ContinuousClock.now < until else { return (false, (said + ["\(who): too slow"]).joined(separator: "; ")) }
                guard let raw = read(item) else { continue }
                if MacPanel.isEscape(raw) { escapes.append(raw.modifiers) }
                guard MacPanel.isForceQuit(raw) else { continue }
                let e = AXUIElementPerformAction(item, kAXPressAction as CFString)
                // An app that answers only once the item's work is done has done it: what is on screen says so.
                if e == .success || e == .cannotComplete { return (true, "Force Quit in \(who)") }
                said.append("\(who): not pressed (\(e.rawValue))")
            }
            if said.last?.hasPrefix(who) != true { said.append("\(who): \(items.count) items, none with ⌥⌘esc (with esc: \(escapes.map { $0.map(String.init) ?? "?" }))") }
        }
        return (false, said.isEmpty ? "no app has an Apple menu" : said.joined(separator: "; "))
    }

    /// The Apple menu's items: the first of the bar's (MenuReader). Never Sill's own (AppElement): nil then, and the next app is asked.
    private static func appleMenu(_ pid: pid_t) -> [AXUIElement]? {
        var bar: CFTypeRef?
        guard let app = AppElement.of(pid, timeout: timeout), AXUIElementCopyAttributeValue(app, kAXMenuBarAttribute as CFString, &bar) == .success, let bar, CFGetTypeID(bar) == AXUIElementGetTypeID(),
              let apple = children(bar as! AXUIElement)?.first, let menu = children(apple)?.first else { return nil }
        return children(menu)
    }

    private static func children(_ element: AXUIElement) -> [AXUIElement]? {
        AXUIElementSetMessagingTimeout(element, timeout)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &value) == .success else { return nil }
        return value as? [AXUIElement]
    }

    private static func read(_ item: AXUIElement) -> RawMenuItem? {
        AXUIElementSetMessagingTimeout(item, timeout)
        let names = [kAXEnabledAttribute, "AXMenuItemCmdChar", "AXMenuItemCmdModifiers", "AXMenuItemCmdVirtualKey", "AXMenuItemCmdGlyph"]
        var values: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(item, names as CFArray, AXCopyMultipleAttributeOptions(), &values) == .success,
              let v = values as? [AnyObject], v.count == names.count else { return nil }
        return RawMenuItem(enabled: v[0] as? Bool, char: v[1] as? String, modifiers: (v[2] as? NSNumber)?.intValue, virtualKey: (v[3] as? NSNumber)?.intValue,
                           glyph: (v[4] as? NSNumber)?.intValue)
    }
}
