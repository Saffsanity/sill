import Foundation
import AppKit
import ApplicationServices

/// An app's windows on screen as the window server and Accessibility see them, for Open Apps on the Virtual Desktop
/// (VirtualDesktopApps.choose, the coordinator's `bringToVirtualDesktop`). Main actor, as WindowSizer: every Accessibility
/// call is synchronous IPC into the app, each element with a short timeout, so a hung app costs a second, not the host.
extension WindowSizer {
    /// One of the app's windows, with the element that moves it (nil: no Accessibility window has its frame).
    struct AppWindow {
        let window: VirtualDesktopApps.Window
        let element: AXUIElement?
    }

    /// How far apart the window server's frame and Accessibility's may be and still be one window (WindowSizer's own 4).
    private static let appFrameTolerance: CGFloat = 4

    /// The app `pid`'s windows on screen of the normal layer, front to back as the window server orders them, each matched
    /// once to its Accessibility window by its frame (as the stage finds a stranger), with what that says: the app's main
    /// window, a standard window (AXStandardWindow: not a panel, sheet, dialog or splash), in full screen. A window with no
    /// Accessibility window to match, or none at all without Accessibility, is not standard: Sill cannot move it.
    ///
    /// The window server first (`DesktopBring.onScreen`): an app without a window on screen is not asked at all, since one
    /// still launching may not answer Accessibility for seconds, and nothing it says could add a window. `timeout`: how long
    /// the app may hold the main thread for its answer (`DesktopBring.lookTimeout` for an app waited for).
    static func appWindows(pid: pid_t, timeout: Double = 1.0) -> [AppWindow] {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
            return []
        }
        guard DesktopBring.onScreen(pid, in: list) else { return [] }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, Float(timeout))
        var value: CFTypeRef?
        let candidates = AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value) == .success
            ? (value as? [AXUIElement] ?? []) : []
        for c in candidates { AXUIElementSetMessagingTimeout(c, Float(min(0.5, timeout))) }
        let framed = candidates.compactMap { c in frame(of: c).map { (element: c, frame: $0) } }
        var out: [AppWindow] = []
        for info in list {   // front to back
            guard (info[kCGWindowOwnerPID as String] as? pid_t) == pid, (info[kCGWindowLayer as String] as? Int) == 0,
                  (info[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let id = info[kCGWindowNumber as String] as? CGWindowID,
                  let b = info[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: b as CFDictionary) else { continue }
            let element = framed.first { f in
                abs(f.frame.minX - rect.minX) <= appFrameTolerance && abs(f.frame.minY - rect.minY) <= appFrameTolerance
                    && abs(f.frame.width - rect.width) <= appFrameTolerance && abs(f.frame.height - rect.height) <= appFrameTolerance
            }?.element
            var w = VirtualDesktopApps.Window(id: id, frame: rect, standard: false)
            if let element {
                w.main = flag(element, kAXMainAttribute)
                w.standard = text(element, kAXSubroleAttribute) == kAXStandardWindowSubrole
                w.fullScreen = isFullScreen(element)
            }
            if let element, timeout < 0.5 { AXUIElementSetMessagingTimeout(element, 0.5) }   // the move's own time: a resize may take longer
            out.append(AppWindow(window: w, element: element))
        }
        return out
    }

    /// Bring Windows to the Desktop (DesktopBring): one of the app `pid`'s minimized standard windows back from the Dock, its
    /// main one if minimized, else the first Accessibility lists. True when one was asked to come back; it then appears on
    /// screen as macOS restores it, and is brought to the Desktop when it does.
    static func unminimize(pid: pid_t) -> Bool {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 1.0)
        let minimized = minimizedWindows(of: app).filter { text($0, kAXSubroleAttribute) == kAXStandardWindowSubrole }
        guard let w = minimized.first(where: { flag($0, kAXMainAttribute) }) ?? minimized.first else { return false }
        return AXUIElementSetAttributeValue(w, kAXMinimizedAttribute as CFString, kCFBooleanFalse) == .success
    }

    /// The app's windows in the Dock, as Accessibility lists them.
    static func minimizedWindows(of app: AXUIElement) -> [AXUIElement] {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value) == .success,
              let candidates = value as? [AXUIElement] else { return [] }
        for c in candidates { AXUIElementSetMessagingTimeout(c, 0.5) }
        return candidates.filter { flag($0, kAXMinimizedAttribute) }
    }

    private static func flag(_ element: AXUIElement, _ attribute: String) -> Bool {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return false }
        return (value as? Bool) ?? false
    }

    private static func text(_ element: AXUIElement, _ attribute: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value as? String
    }
}
