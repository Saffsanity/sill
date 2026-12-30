import Foundation
import StreamProtocol
import AppKit
import ApplicationServices
import ScreenCaptureKit

/// Milestone 3's fallback scaling: instead of a virtual display per device, resize the real window
/// through Accessibility so it fits the client's panel at the text scale the client asked for.
///
/// Main actor, like the coordinator that calls it. The AX calls are synchronous IPC into the target
/// app, so each app element *and* the matched window element get a short messaging timeout (a
/// timeout set on one element covers that element only, per AXUIElement.h): a hung app costs a
/// second per call, not the host.
@MainActor
final class WindowSizer {
    /// AX refuses everything while the host is untrusted; say so once, not on every viewport.
    private var warnedUntrusted = false

    /// How far apart (in points) the SCWindow's frame and an AX window's frame may be and still be
    /// the same window. Covers rounding between the two APIs, not a window that moved.
    nonisolated private static let frameTolerance: CGFloat = 4

    /// What `resize` did, for the window's way back (WindowRestore, issue #57): the window's element,
    /// matched once, with the frame it had before this resize (`placement.originalFrame`), and the
    /// frame the app took (Accessibility's, read back: an app enforces a minimum, snaps to a grid).
    struct Fit {
        let placement: Placement
        let after: CGRect
        /// The size went unanswered: the app is busy, and may still take it.
        var timedOut = false
        var before: CGRect { placement.originalFrame }
    }

    /// Resizes `window` to `size` in Mac points (top-left anchored), nudging it back onto its
    /// display if the new size would hang off the edge (WindowRestore.fit, the sequence). Returns what
    /// it did (`Fit`: the size the app actually took is `after.size`; apps enforce minimums and some
    /// snap to a grid; for a size that went unanswered, the frame it had, in case it takes the size
    /// later), or nil if Accessibility is off, the window cannot be found through AX, it is in full
    /// screen (left alone: nothing written, nothing to record), or the app refused the size; a nudge
    /// made for a refused or unanswered size is put back at once.
    func resize(window: SCWindow, to size: CGSize) -> Fit? {
        guard AXIsProcessTrusted() else {
            if !warnedUntrusted {
                warnedUntrusted = true
                print("Window sizing needs Accessibility permission (the same one input needs); leaving windows at their size.")
            }
            return nil
        }
        guard let pid = window.owningApplication?.processID else { return nil }
        guard let app = AppElement.of(pid, timeout: 1.0) else { return nil }
        guard let ax = Self.axWindow(matching: window, in: app) else {
            print("Window sizing: no Accessibility window matches \"\(window.title ?? "")\"; not resizing.")
            return nil
        }
        AXUIElementSetMessagingTimeout(ax, 1.0)
        // The frame before is read in the sequence: the AX frame is live; the SCWindow's (the fallback)
        // can be two seconds stale.
        let p = Placement(windowID: window.windowID, pid: pid, element: ax, originalFrame: .null,
                          appName: window.owningApplication?.applicationName ?? "?", title: window.title ?? "")
        var windows = AXWindows(sizer: self)
        switch WindowRestore.fit(p, to: size, fallback: Self.liveBounds(of: window.windowID) ?? window.frame, on: &windows) {
        case .fullScreen:
            print("Window sizing: \(windows.name(p)) is full screen; not resizing.")
            return nil
        case .refused(let code):
            print("Window sizing: AX refused the size (error \(code)).")
            return nil
        case .fitted(let before, let after, let timedOut):
            if timedOut { print("Window sizing: \(windows.name(p)) did not answer the size in time; if it takes it later, it still goes back.") }
            return Fit(placement: p.homed(at: before), after: after, timedOut: timedOut)
        }
    }

    /// WindowRestore's reads and writes through Accessibility (a fit, a fitted window's way back),
    /// on the element a placement holds. The window server says whether the window is still listed.
    @MainActor struct AXWindows: @MainActor WindowRestore.Access {
        let sizer: WindowSizer
        func frame(_ p: Placement) -> CGRect? { WindowSizer.frame(of: p.element) }
        func isFullScreen(_ p: Placement) -> Bool { WindowSizer.isFullScreen(p.element) }
        func isListed(_ p: Placement) -> Bool { WindowSizer.liveBounds(of: p.windowID) != nil }
        func visibleArea(around r: CGRect) -> CGRect? { WindowSizer.visibleArea(around: r) }
        func setPosition(_ p: Placement, _ origin: CGPoint) -> WindowRestore.Write { WindowSizer.write(WindowSizer.set(p.element, position: origin)) }
        func setSize(_ p: Placement, _ size: CGSize) -> WindowRestore.Write { WindowSizer.write(WindowSizer.set(p.element, size: size)) }
        func put(_ p: Placement, at frame: CGRect) -> Bool { sizer.restore(p.homed(at: frame)) }
        func name(_ p: Placement) -> String { WindowRestore.name(app: p.appName, title: p.title) }
    }

    /// The Virtual Desktop's window moves (DesktopWindowLedger.Access, phase 2b): AXWindows' reads and writes, and a window
    /// taken out of full screen first, waiting at most `fullScreenWait` for it to be a normal window again (2 s, as the
    /// stage's `leaveFullScreenIfNeeded`), on the main actor; with none (Quit and the signals, which cannot wait), a window
    /// in full screen is left to macOS. The waits block the main actor, so they happen only as the Virtual Desktop goes.
    @MainActor struct DesktopWindows: @MainActor DesktopWindowLedger.Access {
        let ax: AXWindows
        var fullScreenWait: TimeInterval = 2
        func frame(_ p: Placement) -> CGRect? { ax.frame(p) }
        func isFullScreen(_ p: Placement) -> Bool { ax.isFullScreen(p) }
        func isListed(_ p: Placement) -> Bool { ax.isListed(p) }
        func visibleArea(around r: CGRect) -> CGRect? { ax.visibleArea(around: r) }
        func setPosition(_ p: Placement, _ origin: CGPoint) -> WindowRestore.Write { ax.setPosition(p, origin) }
        func setSize(_ p: Placement, _ size: CGSize) -> WindowRestore.Write { ax.setSize(p, size) }
        func put(_ p: Placement, at frame: CGRect) -> Bool { ax.put(p, at: frame) }
        func name(_ p: Placement) -> String { ax.name(p) }
        func leaveFullScreen(_ p: Placement) -> Bool {
            guard fullScreenWait > 0 else { return false }
            _ = WindowSizer.perform(.fullScreen, element: p.element)
            let deadline = Date().addingTimeInterval(fullScreenWait)
            while Date() < deadline {
                if !WindowSizer.isFullScreen(p.element), WindowSizer.liveBounds(of: p.windowID) != nil { return true }
                usleep(100_000)
            }
            return !WindowSizer.isFullScreen(p.element)
        }
        func goFullScreen(_ p: Placement) -> Bool {
            WindowSizer.isFullScreen(p.element) || WindowSizer.perform(.fullScreen, element: p.element) == .done
        }
    }

    /// An Accessibility write's answer as WindowRestore takes it: cannotComplete is what a messaging
    /// timeout returns (a busy app, which may still apply the write).
    nonisolated static func write(_ e: AXError) -> WindowRestore.Write {
        switch e {
        case .success: return .done
        case .cannotComplete: return .timedOut
        default: return .refused(e.rawValue)
        }
    }

    // MARK: Placing a window on the virtual display (--virtual-display)

    /// A window the host has taken hold of through Accessibility, with where it came from. The
    /// element is resolved once, at placement time: matching by title/frame again after the move
    /// would fail (the frame changed) and the element stays valid as long as the window exists.
    struct Placement {
        let windowID: CGWindowID
        let pid: pid_t
        let element: AXUIElement
        /// Where the window was before the host touched it, in CG global points as they were read.
        private let readFrame: CGRect
        /// The displays as they were then (`displaysNow`); empty: the frame stands as it was read.
        private let displays: [StageRelease.Display]
        let appName: String
        let title: String
        var positionOnly = false
        var restoresSize = true

        init(windowID: CGWindowID, pid: pid_t, element: AXUIElement, originalFrame: CGRect, appName: String, title: String,
             displays: [StageRelease.Display] = []) {
            self.windowID = windowID
            self.pid = pid
            self.element = element
            self.readFrame = originalFrame
            self.displays = displays
            self.appName = appName
            self.title = title
        }

        /// Where the window was before the host touched it, in the global points of now: macOS moves every display when
        /// Sill's becomes the main one, and again as it goes (StageRelease.home).
        var originalFrame: CGRect {
            switch home {
            case .at(let frame): return frame
            case .onto(let display): return WindowSizer.homeFrame(size: readFrame.size, on: display)
            }
        }

        /// `originalFrame`, and whether that place is still there.
        var home: StageRelease.Home {
            guard !displays.isEmpty else { return .at(readFrame) }
            return StageRelease.home(readFrame, then: displays, now: WindowSizer.displaysNow(), main: CGMainDisplayID())
        }

        /// The same window with `frame`, in the global points of now, as its way home: the virtual display staging
        /// a window Sill had fitted, and a fitted window going back (WindowRestore). `gone`: Sill's display, when the
        /// window has just left it (StageRelease.others).
        func homed(at frame: CGRect, off gone: CGDirectDisplayID? = nil) -> Placement {
            var other = Placement(windowID: windowID, pid: pid, element: element, originalFrame: frame, appName: appName, title: title,
                                  displays: displays.isEmpty ? [] : StageRelease.others(WindowSizer.displaysNow(), than: gone ?? kCGNullDirectDisplay))
            other.positionOnly = positionOnly
            other.restoresSize = restoresSize
            return other
        }
    }

    /// The Accessibility window of `pid` whose frame is `rect` (a stranger found on the virtual
    /// display through the window list), or nil.
    static func axWindow(pid: pid_t, frame rect: CGRect) -> AXUIElement? {
        guard let app = AppElement.of(pid, timeout: 0.5) else { return nil }
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value) == .success,
              let candidates = value as? [AXUIElement] else { return nil }
        for c in candidates { AXUIElementSetMessagingTimeout(c, 0.5) }
        return candidates.first { c in
            guard let f = frame(of: c) else { return false }
            return abs(f.minX - rect.minX) <= frameTolerance && abs(f.minY - rect.minY) <= frameTolerance
                && abs(f.width - rect.width) <= frameTolerance && abs(f.height - rect.height) <= frameTolerance
        }
    }

    /// The window of `pid` that has the keyboard, else its main one: a standard window or a dialog, never a sheet, a panel or
    /// a menu. For a key that moves "the window" while the Desktop streams.
    nonisolated static func focusedWindow(of pid: pid_t) -> AXUIElement? {
        guard let app = AppElement.of(pid, timeout: 1.0) else { return nil }
        for attribute in [kAXFocusedWindowAttribute, kAXMainWindowAttribute] {
            var value: CFTypeRef?
            guard AXUIElementCopyAttributeValue(app, attribute as CFString, &value) == .success, let value,
                  CFGetTypeID(value) == AXUIElementGetTypeID() else { continue }
            let window = value as! AXUIElement
            AXUIElementSetMessagingTimeout(window, 1.0)
            if [kAXStandardWindowSubrole, kAXDialogSubrole].contains(string(of: window, kAXSubroleAttribute) ?? "") { return window }
        }
        return nil
    }

    /// Moves a window's top-left corner (CG global points).
    static func setPosition(_ element: AXUIElement, _ origin: CGPoint) -> AXError { set(element, position: origin) }

    /// A frame of `size` centred below the menu bar of `display` (the main one unless said): home for a window
    /// whose real home is unknown or was itself on a virtual display.
    nonisolated static func homeFrame(size: CGSize, on display: CGDirectDisplayID = CGMainDisplayID()) -> CGRect {
        let main = CGDisplayBounds(display)
        let menuBar: CGFloat = 33
        let w = min(size.width, main.width), h = min(size.height, main.height - menuBar)
        return CGRect(x: (main.midX - w / 2).rounded(), y: (main.minY + menuBar + (main.height - menuBar - h) / 2).rounded(), width: w, height: h)
    }

    /// What a window command came to, for the coordinator's "Window 123 close: …" line.
    enum CommandOutcome: Equatable {
        /// The app did it.
        case done
        /// No such window or button, or the app said no.
        case refused
        /// The app did not answer within the element's timeout (Close's button: 1 s): it is busy, or,
        /// for a close, asking about unsaved changes in an alert of its own. The command may still take
        /// effect.
        case noAnswer

        init(_ e: AXError) { self = e == .success ? .done : e == .cannotComplete ? .noAnswer : .refused }

        /// The words after "Window 123 close: ". Only a close asks about unsaved changes.
        func words(for action: WindowCommand.Action) -> String {
            switch (self, action) {
            case (.done, _): return "done"
            case (.refused, _): return "refused"
            case (.noAnswer, .close): return "no answer in time (the app is busy, or asking about unsaved changes); it may still act"
            case (.noAnswer, .minimize): return "no answer in time (the app is busy); it may still minimize the window"
            case (.noAnswer, .fullScreen): return "no answer in time (the app is busy); it may still take the window in or out of full screen"
            }
        }
    }

    /// Close, minimize or toggle full screen on a window, as its own traffic lights would. On the
    /// main actor, so every element here has a timeout.
    static func perform(_ action: WindowCommand.Action, element: AXUIElement) -> CommandOutcome {
        switch action {
        case .close:
            var button: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element, kAXCloseButtonAttribute as CFString, &button) == .success,
                  let button, CFGetTypeID(button) == AXUIElementGetTypeID() else { return .refused }
            // The button is a new element, on the system's default timeout: an app whose close runs a
            // modal alert would hold the main actor that long.
            let press = button as! AXUIElement
            AXUIElementSetMessagingTimeout(press, 1.0)
            return CommandOutcome(AXUIElementPerformAction(press, kAXPressAction as CFString))
        case .minimize:
            return CommandOutcome(AXUIElementSetAttributeValue(element, kAXMinimizedAttribute as CFString, kCFBooleanTrue))
        case .fullScreen:
            let leaving = isFullScreen(element)
            return CommandOutcome(AXUIElementSetAttributeValue(element, "AXFullScreen" as CFString, leaving ? kCFBooleanFalse : kCFBooleanTrue))
        }
    }

    /// `perform` for a window known only by its ScreenCaptureKit description.
    func perform(_ action: WindowCommand.Action, on window: SCWindow) -> CommandOutcome {
        guard AXIsProcessTrusted(), let pid = window.owningApplication?.processID else { return .refused }
        guard let app = AppElement.of(pid, timeout: 1.0) else { return .refused }
        guard let ax = Self.axWindow(matching: window, in: app) else { return .refused }
        return Self.perform(action, element: ax)
    }

    /// Whether the window is in a full-screen Space (the AXFullScreen attribute AppKit windows expose).
    nonisolated static func isFullScreen(_ element: AXUIElement) -> Bool {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, "AXFullScreen" as CFString, &value) == .success else { return false }
        return (value as? Bool) ?? false
    }

    /// Makes an app window its app's main and key window (Accessibility), so a click into it acts
    /// instead of merely focusing it. Cheap: two attribute writes on an element already matched.
    nonisolated static func makeKey(_ element: AXUIElement) {
        AXUIElementSetAttributeValue(element, kAXMainAttribute as CFString, kCFBooleanTrue)
        AXUIElementSetAttributeValue(element, kAXFocusedAttribute as CFString, kCFBooleanTrue)
    }

    /// Brings a window to the front of its app's windows (Accessibility raise; activating the app
    /// is the coordinator's job). Regular path only: when a pick brings the window forward, and
    /// when another window covers the spot the device clicked or scrolled (otherwise the event
    /// lands on the cover, and a covered window stops repainting anyway).
    nonisolated static func raise(_ element: AXUIElement) -> Bool {
        AXUIElementPerformAction(element, kAXRaiseAction as CFString) == .success
    }

    /// The AX element of a window known only by its ScreenCaptureKit description, for `raise` and
    /// `makeKey`. Matched once for both: each match (see `axWindow`) is synchronous IPC into the
    /// app, a second when it hangs. Nil if Accessibility is off or no window matches.
    func element(for window: SCWindow) -> AXUIElement? {
        guard AXIsProcessTrusted(), let pid = window.owningApplication?.processID else { return nil }
        guard let app = AppElement.of(pid, timeout: 1.0) else { return nil }
        return Self.axWindow(matching: window, in: app)
    }

    /// The Accessibility element of a window minimized to the Dock: among its app's minimized windows (Accessibility lists
    /// them, whichever desktop shows) by title, else frame, else the only one there is.
    func minimizedElement(for window: SCWindow) -> AXUIElement? {
        guard AXIsProcessTrusted(), let pid = window.owningApplication?.processID else { return nil }
        guard let app = AppElement.of(pid, timeout: 1.0) else { return nil }
        let its = Self.minimizedWindows(of: app)
        return Self.axWindow(matching: window, among: its) ?? (its.count == 1 ? its[0] : nil)
    }

    /// Out of the Dock, as a click on it there. False when the app says no; one too busy to answer may still do it.
    static func unminimize(_ element: AXUIElement) -> Bool {
        CommandOutcome(AXUIElementSetAttributeValue(element, kAXMinimizedAttribute as CFString, kCFBooleanFalse)) != .refused
    }

    /// Resolves `window` to its AX element and records its current frame, without moving it.
    /// Nil if Accessibility is off or the window cannot be matched (see `axWindow`).
    func placement(for window: SCWindow) -> Placement? {
        guard AXIsProcessTrusted() else {
            if !warnedUntrusted {
                warnedUntrusted = true
                print("Window sizing needs Accessibility permission (the same one input needs); leaving windows at their size.")
            }
            return nil
        }
        guard let pid = window.owningApplication?.processID else { return nil }
        guard let app = AppElement.of(pid, timeout: 1.0) else { return nil }
        guard let ax = Self.axWindow(matching: window, in: app) else {
            print("Window placement: no Accessibility window matches \"\(window.title ?? "")\"; not moving it.")
            return nil
        }
        // Every later move/restore (and the atexit emergency restore) goes through this element.
        AXUIElementSetMessagingTimeout(ax, 1.0)
        // The AX frame is live; the SCWindow's can be two seconds stale (the catalog's poll).
        let original = Self.frame(of: ax) ?? Self.liveBounds(of: window.windowID) ?? window.frame
        return Placement(windowID: window.windowID, pid: pid, element: ax, originalFrame: original,
                         appName: window.owningApplication?.applicationName ?? "?", title: window.title ?? "",
                         displays: Self.displaysNow())
    }

    /// Moves and resizes the window to `frame`, wherever that is: no on-screen clamping here, the
    /// destination is off the real displays by design. Position, size, position: an app that
    /// clamps the size may shift the origin (the probe's order). Returns the first AX error.
    @discardableResult
    func move(_ p: Placement, to frame: CGRect) -> AXError { Self.move(p.element, to: frame) }

    /// `move`'s writes, from any thread (AppReach).
    nonisolated static func move(_ element: AXUIElement, to frame: CGRect) -> AXError {
        var first = AXError.success
        func note(_ e: AXError) { if first == .success, e != .success { first = e } }
        note(set(element, position: frame.origin))
        note(set(element, size: frame.size))
        note(set(element, position: frame.origin))
        return first
    }

    /// A failed capability query leaves the answer unknown.
    func stageSizeWritable(_ p: Placement) -> Bool? {
        var writable = DarwinBoolean(false)
        guard AXUIElementIsAttributeSettable(p.element, kAXSizeAttribute as CFString, &writable) == .success else {
            return nil
        }
        return writable.boolValue
    }

    @discardableResult
    func stageSize(_ p: Placement, to size: CGSize) -> AXError {
        Self.set(p.element, size: size)
    }

    @discardableResult
    func stagePosition(_ p: Placement, to position: CGPoint) -> AXError {
        Self.set(p.element, position: position)
    }

    /// Puts the window back where `placement(for:)` found it. True when it is back, or there is
    /// nothing left to restore (window closed, app quit). Never leaves a live window off every
    /// real display: if its original display has gone meanwhile, it is nudged onto the main one.
    @discardableResult
    func restore(_ p: Placement) -> Bool {
        func putBack() -> AXError {
            guard p.restoresSize else {
                return Self.set(p.element, position: p.originalFrame.origin)
            }
            return move(p, to: p.originalFrame)
        }
        var err = putBack()
        if err == .invalidUIElement { return true }   // gone: nothing to restore
        if err == .cannotComplete {
            // Also what a messaging timeout returns, so ask the window server whether the window
            // still exists before treating it as gone; a busy app gets one more try.
            guard Self.liveBounds(of: p.windowID) != nil else { return true }
            err = putBack()
        }
        if let live = Self.liveBounds(of: p.windowID), !Self.onAnyScreen(live),
           let area = Self.visibleArea(around: CGDisplayBounds(CGMainDisplayID())) {
            // The original display was unplugged while the window was away: keep it reachable.
            let origin = WindowRestore.keep(live, in: area)
            _ = Self.set(p.element, position: origin)
            print("Window placement: \(p.appName)'s original display is gone; moved it onto the main display at \(Int(origin.x)),\(Int(origin.y)).")
        }
        return err == .success
    }

    /// AXError for the log.
    nonisolated static func axErrorName(_ e: AXError) -> String {
        switch e {
        case .success: return "success"
        case .apiDisabled: return "apiDisabled (Accessibility not granted)"
        case .cannotComplete: return "cannotComplete"
        case .attributeUnsupported: return "attributeUnsupported"
        case .illegalArgument: return "illegalArgument"
        case .invalidUIElement: return "invalidUIElement"
        case .notImplemented: return "notImplemented"
        case .failure: return "failure"
        default: return "AXError \(e.rawValue)"
        }
    }

    /// Does `rect` touch any display NSScreen knows (CG coordinates)? The virtual display counts
    /// while it exists, which is what `restore` wants: a stale read of the window still on it is
    /// not "off every screen".
    private static func onAnyScreen(_ rect: CGRect) -> Bool {
        guard let primaryHeight = NSScreen.screens.first?.frame.height else { return true }
        return NSScreen.screens.contains { screen in
            let f = screen.frame
            return CGRect(x: f.minX, y: primaryHeight - f.maxY, width: f.width, height: f.height).intersects(rect)
        }
    }

    // MARK: Finding the AX window

    /// There is no public way to go from a CGWindowID to its AXUIElement (`_AXUIElementGetWindow`
    /// is private), so match on what both APIs can see, the title and the frame (WindowOwn):
    ///
    /// 1. Title. If exactly one of the app's windows on the screen has the window's title, and exactly
    ///    one of its AX windows, that is it.
    /// 2. Otherwise ("Untitled", a browser's two windows on the same page, no title) every window of the
    ///    app on the screen gets its own AX window, one to one, and this one is among them; one that no
    ///    screen shows is looked for in what they leave, for AX may not list it at all.
    /// 3. One in the Dock: among the AX windows there (`docked`).
    /// 4. Otherwise nil: closing or resizing the wrong window is worse than not doing it.
    private static func axWindow(matching window: SCWindow, in app: AXUIElement) -> AXUIElement? {
        axWindow(titled: window.title ?? "", id: window.windowID, frame: window.frame, in: app)
    }

    /// The same for a window known by its number, title and last frame, from any thread.
    nonisolated static func axWindow(titled title: String, id: CGWindowID, frame: CGRect, in app: AXUIElement) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value) == .success,
              let candidates = value as? [AXUIElement], !candidates.isEmpty else { return nil }
        for c in candidates { AXUIElementSetMessagingTimeout(c, 0.5) }
        var pid: pid_t = 0
        guard AXUIElementGetPid(app, &pid) == .success,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
            return axWindow(titled: title, id: id, frame: frame, among: candidates)
        }
        let its = list.filter { ($0[kCGWindowOwnerPID as String] as? pid_t) == pid }       // front to back
        let target = its.firstIndex { ($0[kCGWindowNumber as String] as? CGWindowID) == id }
        if target == nil, isInDock(id) {
            let there = minimizedWindows(of: app)
            return axWindow(titled: title, id: id, frame: frame, among: there) ?? (there.count == 1 ? there[0] : nil)
        }
        let listed = its.enumerated().map { i, w -> WindowPairs.Seen in
            let name = w[kCGWindowName as String] as? String ?? ""
            return WindowPairs.Seen(frame: (w[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) } ?? .null,
                                    title: name.isEmpty && i == target ? title : name)
        }
        let titles = candidates.map { string(of: $0, kAXTitleAttribute) ?? "" }
        if let target, let at = WindowOwn.byTitle(listed[target].title, listed: listed.map(\.title), windows: titles) { return candidates[at] }
        // One in the Dock still says the frame it had: after the others, and none of them for a window that is not there.
        let docked = candidates.indices.filter { bool(of: candidates[$0], kAXMinimizedAttribute) }
        let order = candidates.indices.filter { !docked.contains($0) } + (target == nil ? [] : docked)
        let theirs = order.compactMap { i in Self.frame(of: candidates[i]).map { (element: candidates[i], seen: WindowPairs.Seen(frame: $0, title: titles[i])) } }
        let at = target.map { WindowOwn.onScreen($0, listed: listed, windows: theirs.map(\.seen)) }
            ?? WindowOwn.offScreen(WindowPairs.Seen(frame: liveBounds(of: id) ?? frame, title: title), listed: listed, windows: theirs.map(\.seen))
        return at.map { theirs[$0].element }
    }

    /// The same by the title, else the frame, alone: among windows all of which Accessibility lists (the Dock's).
    private static func axWindow(matching window: SCWindow, among candidates: [AXUIElement]) -> AXUIElement? {
        axWindow(titled: window.title ?? "", id: window.windowID, frame: window.frame, among: candidates)
    }

    nonisolated private static func axWindow(titled title: String, id: CGWindowID, frame known: CGRect, among candidates: [AXUIElement]) -> AXUIElement? {
        guard !candidates.isEmpty else { return nil }
        // The timeout on `app` does not carry over to its windows: a busy app would otherwise hold
        // the main thread for the ~1.5 s default per candidate.
        for c in candidates { AXUIElementSetMessagingTimeout(c, 0.5) }

        let titled = title.isEmpty ? [] : candidates.filter { string(of: $0, kAXTitleAttribute) == title }
        if titled.count == 1 { return titled[0] }

        let bounds = liveBounds(of: id) ?? known
        let pool = titled.isEmpty ? candidates : titled
        return pool.first { candidate in
            guard let f = frame(of: candidate) else { return false }
            return abs(f.minX - bounds.minX) <= frameTolerance && abs(f.minY - bounds.minY) <= frameTolerance
                && abs(f.width - bounds.width) <= frameTolerance && abs(f.height - bounds.height) <= frameTolerance
        }
    }

    /// The window server's current bounds (CG global, top-left origin — the same space AX uses).
    nonisolated static func liveBounds(of id: CGWindowID, owner: pid_t? = nil) -> CGRect? {
        guard let list = CGWindowListCopyWindowInfo([.optionIncludingWindow], id) as? [[String: Any]],
              let record = list.first,
              owner == nil || record[kCGWindowOwnerPID as String] as? pid_t == owner,
              let bounds = record[kCGWindowBounds as String] as? NSDictionary else { return nil }
        return CGRect(dictionaryRepresentation: bounds as CFDictionary)
    }

    // MARK: Staying on screen

    /// The active displays' frames (CG global points, the virtual display's while it exists), for
    /// telling a full-screen window from its listed frame (WindowRestore.coversDisplay).
    static func displayFrames() -> [CGRect] {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &ids, &count) == .success else { return [] }
        return ids.prefix(Int(count)).map { CGDisplayBounds($0) }
    }

    /// The displays online now, in the order of their IDs, for a window's way home (StageRelease.home).
    nonisolated static func displaysNow() -> [StageRelease.Display] {
        WindowCatalog.onlineDisplayIDs().sorted().map { id in
            let uuid = CGDisplayCreateUUIDFromDisplayID(id).map { CFUUIDCreateString(nil, $0.takeRetainedValue()) as String }
            return StageRelease.Display(id: id, uuid: uuid ?? "display \(id)", frame: CGDisplayBounds(id),
                                        stage: WindowCatalog.role(of: id, madeByStage: false) == .stage)
        }
    }

    /// The visible frame (menu bar and Dock excluded) of the display holding most of `rect`, in
    /// CG global coordinates. NSScreen is bottom-left based on the primary display; flip it. Also
    /// the area a moved window's way back is kept in (StreamCoordinator.restoreFits).
    static func visibleArea(around rect: CGRect) -> CGRect? { area(around: rect, in: visibleAreas()) }

    /// Every display's visible frame, in CG global coordinates.
    static func visibleAreas() -> [CGRect] {
        guard let primaryHeight = NSScreen.screens.first?.frame.height else { return [] }
        return NSScreen.screens.map { screen -> CGRect in
            let v = screen.visibleFrame
            return CGRect(x: v.minX, y: primaryHeight - v.maxY, width: v.width, height: v.height)
        }
    }

    /// The one of `areas` holding most of `rect`.
    nonisolated static func area(around rect: CGRect, in areas: [CGRect]) -> CGRect? {
        let overlap = { (area: CGRect) -> CGFloat in
            let i = area.intersection(rect)
            return i.isNull ? 0 : i.width * i.height
        }
        return areas.max { overlap($0) < overlap($1) }
    }

    // MARK: AX attribute plumbing

    nonisolated private static func string(of element: AXUIElement, _ attribute: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value as? String
    }

    nonisolated private static func bool(of element: AXUIElement, _ attribute: String) -> Bool {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success && value as? Bool == true
    }

    nonisolated private static func position(of element: AXUIElement) -> CGPoint? {
        var point = CGPoint.zero
        guard let value = axValue(of: element, kAXPositionAttribute),
              AXValueGetValue(value, .cgPoint, &point) else { return nil }
        return point
    }

    nonisolated private static func size(of element: AXUIElement) -> CGSize? {
        var size = CGSize.zero
        guard let value = axValue(of: element, kAXSizeAttribute),
              AXValueGetValue(value, .cgSize, &size) else { return nil }
        return size
    }

    /// The window's AX frame (CG global points). It reads a move as soon as the app accepted it,
    /// before the window list shows it (VirtualStage's settle loop and eviction scan rely on that).
    nonisolated static func frame(of element: AXUIElement) -> CGRect? {
        guard let origin = position(of: element), let size = size(of: element) else { return nil }
        return CGRect(origin: origin, size: size)
    }

    nonisolated private static func axValue(of element: AXUIElement, _ attribute: String) -> AXValue? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        return (value as! AXValue)
    }

    /// To `frame` from any thread, for an end that cannot ask the main one (LeftBehind).
    nonisolated static func put(_ element: AXUIElement, at frame: CGRect) -> Bool {
        _ = set(element, position: frame.origin)
        let sized = set(element, size: frame.size)
        return set(element, position: frame.origin) == .success && sized == .success
    }

    nonisolated static func set(_ element: AXUIElement, position: CGPoint) -> AXError {
        var point = position
        guard let value = AXValueCreate(.cgPoint, &point) else { return .failure }
        return AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, value)
    }

    nonisolated static func set(_ element: AXUIElement, size: CGSize) -> AXError {
        var s = size
        guard let value = AXValueCreate(.cgSize, &s) else { return .failure }
        return AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, value)
    }
}
