import ApplicationServices
import Foundation

/// Where the standard buttons of the window under a finger are, for `NativeTouchTitleBar.on`: a finger on one stays a touch
/// while a window's top goes as the mouse. By Accessibility, which Sill for Mac has already.
///
/// On the main thread, before the finger goes on: a touch cannot be taken for a click once it landed, nor the other way
/// round. So it is asked only for a finger near a window's side, each question waits a tenth of a second at most, and the
/// first left without an answer, or `patience` in all, ends it. On Noah's Mac it took 20 to 40 ms (2026-12-26).
enum WindowLights {
    private static let timeout: Float = 0.1
    private static let patience: CFAbsoluteTime = 0.2
    private static let names: [(NativeTouchTitleBar.Light, String)] = [
        (.close, kAXCloseButtonAttribute), (.minimize, kAXMinimizeButtonAttribute), (.zoom, kAXZoomButtonAttribute), (.fullScreen, kAXFullScreenButtonAttribute)]

    /// The buttons `window` has, in global points, or nil where that could not be read. In the Mac's full screen the bar that
    /// comes down is a window of its own, which Accessibility does not list: its app's window in full screen there has them.
    static func read(_ window: NativeTouchTitleBar.Window, at place: CGPoint) -> [NativeTouchTitleBar.Light: CGRect]? {
        let end = CFAbsoluteTimeGetCurrent() + patience
        guard let app = AppElement.of(window.pid, timeout: timeout) else { return nil }     // never a window of Sill's own
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value) == .success, let all = value as? [AXUIElement] else { return nil }
        var its: AXUIElement?, full: AXUIElement?
        for w in all {
            guard CFAbsoluteTimeGetCurrent() < end else { return nil }
            AXUIElementSetMessagingTimeout(w, timeout)
            guard let f = WindowSizer.frame(of: w) else { continue }
            if NativeTouchTitleBar.same(f, window.frame) { its = w; break }
            if full == nil, f.contains(place), WindowSizer.isFullScreen(w) { full = w }
        }
        guard let its = its ?? full else { return nil }
        var out: [NativeTouchTitleBar.Light: CGRect] = [:]
        for (light, name) in names {
            guard CFAbsoluteTimeGetCurrent() < end else { return nil }
            var button: CFTypeRef?
            switch AXUIElementCopyAttributeValue(its, name as CFString, &button) {
            case .success: break
            case .noValue, .attributeUnsupported: continue      // a window without that button
            default: return nil
            }
            guard let button, CFGetTypeID(button) == AXUIElementGetTypeID() else { continue }
            AXUIElementSetMessagingTimeout(button as! AXUIElement, timeout)
            guard let f = WindowSizer.frame(of: button as! AXUIElement) else { return nil }
            out[light] = f
        }
        return out
    }
}
