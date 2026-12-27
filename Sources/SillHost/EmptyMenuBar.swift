import AppKit
import ApplicationServices

/// Finds an empty stretch of a display's menu bar, for the click that ends a window drag macOS may have begun without a
/// finger (NativeTouchTitleBar's `Cure.click`, a trial). What it reads needs no permission Sill for Mac does not have: the
/// window list (is a menu bar on that display, is a menu open) and, through Accessibility, where the menus of the app in
/// front are. Then macOS is asked what is under the place itself and both its sides: only where all three are the menu bar
/// and none of its items is the place sure. The bar's right end is not in the window list since macOS 27, so
/// nothing there is guessed at.
///
/// On a queue of its own: an app that does not answer keeps nobody's input waiting.
enum EmptyMenuBar {
    private static let queue = DispatchQueue(label: "sill.menubarspot", qos: .userInitiated)
    private static let timeout: Float = 0.25

    /// `display`: its rectangle in global points; `front`: the app in front.
    static func find(on display: CGRect, notch: CGRect?, front: pid_t) async -> NativeTouchTitleBar.Spot {
        await withCheckedContinuation { done in
            queue.async { done.resume(returning: look(on: display, notch: notch, front: front)) }
        }
    }

    /// The camera's place at the top of the display, in global points, or nil where it has none.
    @MainActor static func notch(on display: CGRect) -> CGRect? {
        for s in NSScreen.screens {
            guard let id = s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID, CGDisplayBounds(id) == display,
                  let left = s.auxiliaryTopLeftArea, let right = s.auxiliaryTopRightArea, right.minX > left.maxX else { continue }
            return CGRect(x: left.maxX, y: display.minY, width: right.minX - left.maxX, height: s.safeAreaInsets.top)
        }
        return nil
    }

    private static func look(on display: CGRect, notch: CGRect?, front: pid_t) -> NativeTouchTitleBar.Spot {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        var bar: CGRect?, menuOpen = false, windows: [(pid: pid_t, frame: CGRect)] = []
        for info in list {
            if let pid = info[kCGWindowOwnerPID as String] as? pid_t, let b = info[kCGWindowBounds as String] as? NSDictionary,
               let r = CGRect(dictionaryRepresentation: b as CFDictionary) { windows.append((pid, r)) }
            let layer = info[kCGWindowLayer as String] as? Int
            if layer == Int(CGWindowLevelForKey(.popUpMenuWindow)) { menuOpen = true }
            guard layer == Int(CGWindowLevelForKey(.mainMenuWindow)), let b = info[kCGWindowBounds as String] as? NSDictionary,
                  let r = CGRect(dictionaryRepresentation: b as CFDictionary),
                  r.origin == display.origin, r.width == display.width else { continue }
            bar = r
        }
        let menus = bar == nil || menuOpen ? [] : self.menus(of: front)
        let spot = NativeTouchTitleBar.spot(bar: bar, menus: menus, notch: notch, menuOpen: menuOpen)
        guard case .at(let p) = spot else { return spot }
        for probe in NativeTouchTitleBar.probes(p) where !(OwnApp.asksWhatLies(at: probe, windows: windows) && isBar(probe)) { return .none("something else is in the menu bar beside the menus") }
        return spot
    }

    private static func menus(of pid: pid_t) -> [CGRect] {
        guard let app = AppElement.of(pid, timeout: timeout) else { return [] }     // Sill's own menus are never asked for: no place is sure then
        guard let its = value(app, kAXMenuBarAttribute), CFGetTypeID(its) == AXUIElementGetTypeID() else { return [] }
        let bar = its as! AXUIElement
        AXUIElementSetMessagingTimeout(bar, timeout)
        guard let kids = value(bar, kAXChildrenAttribute) as? [AXUIElement] else { return [] }
        var out: [CGRect] = []
        for kid in kids {
            AXUIElementSetMessagingTimeout(kid, timeout)
            var r = CGRect.zero
            // One that says nothing of its place: what is right of the others may be it.
            guard let frame = value(kid, "AXFrame"), CFGetTypeID(frame) == AXValueGetTypeID(), AXValueGetValue(frame as! AXValue, .cgRect, &r) else { return [] }
            out.append(r)
        }
        return out
    }

    /// Whether what macOS has at `p` is a menu bar itself, no item of one and nothing over it.
    private static func isBar(_ p: CGPoint) -> Bool {
        var element: AXUIElement?
        guard AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(p.x), Float(p.y), &element) == .success, let element else { return false }
        AXUIElementSetMessagingTimeout(element, timeout)
        return value(element, kAXRoleAttribute) as? String == kAXMenuBarRole
    }

    private static func value(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var v: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &v) == .success ? v : nil
    }
}
