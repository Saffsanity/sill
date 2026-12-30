import Foundation
import AppKit
import ApplicationServices

/// An app's windows on screen as the window server and Accessibility see them, for Open Apps on the Virtual Desktop
/// (VirtualDesktopApps.choose, the coordinator's `bringToVirtualDesktop`) and Bring Windows to the Desktop (`AppReach.bring`).
/// Every Accessibility call is synchronous IPC into the app and an app still launching may not answer for seconds, so both
/// run these on AppReach's queues, never on the main thread, where every device's input runs.
extension WindowSizer {
    /// One of the app's windows, with the element that moves it (nil: no Accessibility window has its frame).
    struct AppWindow {
        let window: VirtualDesktopApps.Window
        let element: AXUIElement?
    }

    /// How far apart the window server's frame and Accessibility's may be and still be one window (WindowSizer's own 4).
    nonisolated private static let appFrameTolerance: CGFloat = 4

    /// The app `pid`'s windows on screen of the normal layer, front to back as the window server orders them, each matched
    /// once to its Accessibility window by its frame (as the stage finds a stranger), with what that says: the app's main
    /// window, a standard window (AXStandardWindow: not a panel, sheet, dialog or splash), in full screen. A window with no
    /// Accessibility window to match, or none at all without Accessibility, is not standard: Sill cannot move it.
    ///
    /// The window server first (`DesktopBring.onScreen`): an app without a window on screen is not asked at all, since
    /// nothing it says could add a window. `hidden`: an app Sill opened hidden (DesktopBring.Hidden), whose windows are on
    /// no screen; AppKit then calls each of them a dialog (AXDialog) until it shows, so one with a minimize button counts as
    /// standard (seen on macOS 27.3 with an app of our own). One in the Dock does not: it would stay there as its app shows.
    nonisolated static func appWindows(pid: pid_t, hidden: Bool = false) -> [AppWindow] {
        let which: CGWindowListOption = hidden ? [.optionAll, .excludeDesktopElements] : [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(which, kCGNullWindowID) as? [[String: Any]] else {
            return []
        }
        guard DesktopBring.onScreen(pid, in: list) else { return [] }
        guard let app = AppElement.of(pid, timeout: Float(DesktopBring.lookTimeout)) else { return [] }
        var value: CFTypeRef?
        let candidates = AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value) == .success
            ? (value as? [AXUIElement] ?? []) : []
        for c in candidates { AXUIElementSetMessagingTimeout(c, 0.5) }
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
                w.standard = hidden ? has(element, kAXMinimizeButtonAttribute) && !flag(element, kAXMinimizedAttribute)
                                    : text(element, kAXSubroleAttribute) == kAXStandardWindowSubrole
                w.fullScreen = isFullScreen(element)
            }
            out.append(AppWindow(window: w, element: element))
        }
        return out
    }

    /// Bring Windows to the Desktop (DesktopBring): one of the app `pid`'s minimized standard windows back from the Dock, its
    /// main one if minimized, else the first Accessibility lists. True when one was asked to come back; it then appears on
    /// screen as macOS restores it, and is brought to the Desktop when it does.
    nonisolated static func unminimize(pid: pid_t) -> Bool {
        guard let app = AppElement.of(pid, timeout: 1.0) else { return false }
        let minimized = minimizedWindows(of: app).filter { text($0, kAXSubroleAttribute) == kAXStandardWindowSubrole }
        guard let w = minimized.first(where: { flag($0, kAXMainAttribute) }) ?? minimized.first else { return false }
        return AXUIElementSetAttributeValue(w, kAXMinimizedAttribute as CFString, kCFBooleanFalse) == .success
    }

    /// Whether the window server has the window `id` in the Dock; false too where it does not say.
    nonisolated static func isInDock(_ id: CGWindowID) -> Bool { SpaceReader.read()?.minimized.contains(id) == true }

    /// The app's windows in the Dock, as Accessibility lists them.
    nonisolated static func minimizedWindows(of app: AXUIElement) -> [AXUIElement] {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value) == .success,
              let candidates = value as? [AXUIElement] else { return [] }
        for c in candidates { AXUIElementSetMessagingTimeout(c, 0.5) }
        return candidates.filter { flag($0, kAXMinimizedAttribute) }
    }

    nonisolated private static func flag(_ element: AXUIElement, _ attribute: String) -> Bool {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return false }
        return (value as? Bool) ?? false
    }

    nonisolated private static func text(_ element: AXUIElement, _ attribute: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value as? String
    }

    nonisolated private static func has(_ element: AXUIElement, _ attribute: String) -> Bool {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success && value != nil
    }

    /// Whether Fill the Desktop sizes this window (DesktopBring.takesFill): what Accessibility says of its size and of its
    /// zoom button, the green one.
    nonisolated static func takesFill(_ element: AXUIElement) -> Bool {
        var settable = DarwinBoolean(false)
        let sized: Bool? = AXUIElementIsAttributeSettable(element, kAXSizeAttribute as CFString, &settable) == .success ? settable.boolValue : nil
        var button: CFTypeRef?, enabled: CFTypeRef?
        var zoom: Bool?
        if AXUIElementCopyAttributeValue(element, kAXZoomButtonAttribute as CFString, &button) == .success, let button,
           CFGetTypeID(button) == AXUIElementGetTypeID(),
           AXUIElementCopyAttributeValue(button as! AXUIElement, kAXEnabledAttribute as CFString, &enabled) == .success {
            zoom = enabled as? Bool
        }
        return DesktopBring.takesFill(sizeSettable: sized, zoomEnabled: zoom)
    }
}

/// Bring Windows to the Desktop's talk with an app, off the main thread: an app launching or hung may take seconds to answer
/// Accessibility, and every device's taps, typing and picks run on the main thread (review-071-host, 1).
enum AppReach {
    /// What a person picked, one after the other, so two picks come in the order they were made.
    static let picks = DispatchQueue(label: "sill.app.picks", qos: .userInitiated)
    /// The looks at apps waited for (`StreamCoordinator.lookForBrought`), side by side: one busy launch holds up no other.
    static let waited = DispatchQueue(label: "sill.app.waited", qos: .userInitiated, attributes: .concurrent)

    /// `body` on `queue`, awaited without holding the caller's thread.
    static func run<T>(on queue: DispatchQueue, _ body: @escaping () -> T) async -> T {
        await withCheckedContinuation { done in
            queue.async {
                dispatchPrecondition(condition: .notOnQueue(.main))
                done.resume(returning: body())
            }
        }
    }

    /// What there is to do: which window of which app, to where.
    struct Ask {
        var window: CGWindowID?
        var pid: pid_t
        var app: String
        /// Opened hidden by Sill (DesktopBring.Hidden), or hidden now, by whomever: shown once its window is where it goes.
        var openedHidden: Bool
        var isHidden: Bool
        var target: CGRect
        /// The visible area of the display `target` is on, and of every display (NSScreen's, read on the main thread).
        var area: CGRect
        var areas: [CGRect]
        var screens: [CGRect]
        var fill: Bool
    }

    /// What came of it.
    struct Told {
        var choice: DesktopBring.Choice
        /// Of a window moved, or there already.
        var brought: DesktopBring.Brought?
        /// Whether Accessibility knows any window of the app.
        var knowsWindow: Bool
        /// Whether a window of its is on a screen.
        var onScreen: Bool
        /// Its app did not come to the front, and whether for want of an answer.
        var refused = false, timedOut = false
        var raised = false
    }

    /// One look at the app and, where it has the window, that window brought to the Desktop and forward: its app shown if it
    /// is hidden, made active, the window raised and made key, as `StreamCoordinator.forward` does; before it is placed, for
    /// one on that Desktop already (`DesktopBring.forwardFirst`). A hidden app is shown only for a window that is where it
    /// goes; any other case is left to `DesktopBring.Hidden`.
    static func bring(_ ask: Ask) -> Told {
        let windows = WindowSizer.appWindows(pid: ask.pid, hidden: ask.isHidden)
        var told = Told(choice: DesktopBring.choose(ask.window, in: windows.map(\.window), target: ask.target, among: ask.screens),
                        knowsWindow: windows.contains { $0.element != nil }, onScreen: !ask.isHidden && !windows.isEmpty)
        let id: CGWindowID
        switch told.choice {
        case .there(let w), .move(let w): id = w
        case .fullScreen, .cannotMove, .none: return told
        }
        guard let w = windows.first(where: { $0.window.id == id }), let element = w.element else {
            told.choice = .none
            return told
        }
        let p = WindowSizer.Placement(windowID: id, pid: ask.pid, element: element, originalFrame: w.window.frame, appName: ask.app, title: "")
        var access = Windows(areas: ask.areas)
        var homes = VirtualDesktopApps.Homes()      // the coordinator keeps the home itself
        let first = DesktopBring.forwardFirst(told.choice, hidden: ask.isHidden)
        if first { forward(ask, element, &told) }
        told.brought = DesktopBring.bring(id, p, to: ask.target, area: ask.area, screens: ask.screens, fill: ask.fill,
                                          takesFill: !ask.fill || WindowSizer.takesFill(element), keepsHome: false, on: &access, homes: &homes)
        switch told.brought {
        case .moved, .stayed: break
        case .refused, .gone, nil: return told
        }
        if !first { forward(ask, element, &told) }
        return told
    }

    /// Its app shown if need be and made active, the window raised and made key.
    private static func forward(_ ask: Ask, _ element: AXUIElement, _ told: inout Told) {
        if ask.openedHidden { show(pid: ask.pid) }
        (told.refused, told.timedOut, told.raised) = forward(pid: ask.pid, element)
    }

    /// The app made active, its window raised and made key: whether it refused, whether for want of an answer, and whether
    /// the window was raised. Never Sill itself (AppElement).
    private static func forward(pid: pid_t, _ element: AXUIElement) -> (refused: Bool, timedOut: Bool, raised: Bool) {
        guard let app = AppElement.of(pid, timeout: 1.0) else { return (false, false, false) }
        let front = AXUIElementSetAttributeValue(app, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        guard front != .cannotComplete else { return (true, true, false) }
        let raised = WindowSizer.raise(element)
        WindowSizer.makeKey(element)
        return (front != .success, false, raised)
    }

    /// The Full Screen button of a window while a device is shown the Desktop at `ask.target` (FullScreenWhere): on another
    /// display, it is moved there and made full screen, then brought to the front, so its Space shows there and the device's
    /// typing reaches it. Nil: the window's own button does it where the window is.
    static func fullScreen(_ ask: Ask) -> FullScreenWhere.Came? {
        guard let id = ask.window else { return nil }
        let w = WindowSizer.appWindows(pid: ask.pid).first { $0.window.id == id }
        switch FullScreenWhere.way(frame: w?.window.frame ?? WindowSizer.liveBounds(of: id, owner: ask.pid), fullScreen: w?.window.fullScreen == true,
                                   movable: w?.element != nil, shown: ask.target, among: ask.screens) {
        case .whereItIs: return nil
        case .cannot: return .stayed(.notMoved)
        case .toShown: break
        }
        guard let w, let element = w.element else { return .stayed(.notMoved) }
        AXUIElementSetMessagingTimeout(element, 1.0)
        let p = WindowSizer.Placement(windowID: id, pid: ask.pid, element: element, originalFrame: w.window.frame, appName: ask.app, title: "")
        var access = Windows(areas: ask.areas)
        let came = FullScreenWhere.bring(id, p, to: ask.target, area: ask.area, screens: ask.screens, on: &access)
        if case .shown = came { _ = forward(pid: ask.pid, element) }
        return came
    }

    /// A hidden app shows, waited for at most half a second.
    private static func show(pid: pid_t) {
        guard let app = NSRunningApplication(processIdentifier: pid) else { return }
        app.unhide()
        for _ in 0..<50 where app.isHidden { usleep(10_000) }
    }

    /// DesktopWindowLedger's reads and writes on any thread: WindowSizer.DesktopWindows' without NSScreen (the displays'
    /// visible areas read before) and without a way out of full screen (a window in full screen is never brought).
    struct Windows: FullScreenWhere.Access {
        let areas: [CGRect]
        func frame(_ p: WindowSizer.Placement) -> CGRect? { WindowSizer.frame(of: p.element) }
        func isFullScreen(_ p: WindowSizer.Placement) -> Bool { WindowSizer.isFullScreen(p.element) }
        func isListed(_ p: WindowSizer.Placement) -> Bool { WindowSizer.liveBounds(of: p.windowID) != nil }
        func visibleArea(around r: CGRect) -> CGRect? { WindowSizer.area(around: r, in: areas) }
        func setPosition(_ p: WindowSizer.Placement, _ origin: CGPoint) -> WindowRestore.Write { WindowSizer.write(WindowSizer.set(p.element, position: origin)) }
        func setSize(_ p: WindowSizer.Placement, _ size: CGSize) -> WindowRestore.Write { WindowSizer.write(WindowSizer.set(p.element, size: size)) }
        func put(_ p: WindowSizer.Placement, at frame: CGRect) -> Bool {
            var err = WindowSizer.move(p.element, to: frame)
            // Also what a timeout returns: a busy app gets one more try, as `WindowSizer.restore`.
            if err == .cannotComplete, isListed(p) { err = WindowSizer.move(p.element, to: frame) }
            return err == .success
        }
        func name(_ p: WindowSizer.Placement) -> String { WindowRestore.name(app: p.appName, title: p.title) }
        func leaveFullScreen(_ p: WindowSizer.Placement) -> Bool { false }
        func goFullScreen(_ p: WindowSizer.Placement) -> Bool { false }
        func takesFullScreen(_ p: WindowSizer.Placement) -> Bool? {
            var writable = DarwinBoolean(false)
            switch AXUIElementIsAttributeSettable(p.element, "AXFullScreen" as CFString, &writable) {
            case .success: return writable.boolValue
            case .attributeUnsupported, .noValue: return false
            default: return nil
            }
        }
        func enterFullScreen(_ p: WindowSizer.Placement) -> FullScreenWhere.Answer {
            switch AXUIElementSetAttributeValue(p.element, "AXFullScreen" as CFString, kCFBooleanTrue) {
            case .success: return .done
            case .cannotComplete: return .noAnswer
            default: return .refused
            }
        }
        func now() -> Double { ProcessInfo.processInfo.systemUptime }
        func pause(_ seconds: Double) { usleep(useconds_t(seconds * 1_000_000)) }
    }
}
