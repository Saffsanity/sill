import AppKit
import ApplicationServices
import Carbon.HIToolbox

/// Accessibility's reads for the text focus (TextFocusWatcher), each on `queue`: never on the main actor, where every
/// device's input and the window list would wait behind an app that hangs. Roles, one flag, a frame and what lies under a
/// click are read; never a value, a title or a selection. The log is told a role, that flag and macOS's answer (TextFocusWhy).
/// While a device asks for the kind of place (`Ask.places`) also whether the field says where its cursor is and whether it is
/// empty, two numbers; and for a device's checked correction or a word picked there (`before`), as many characters before the
/// cursor as the device says it typed there, compared (CaretCheck) and let go: not kept, not logged, not sent.
///
/// A page in a browser, or in an app built on one, builds no accessibility until something asks what its view is. Current
/// Chromium, and Electron with it, wakes it at that question, as for Voice Control (`-[RenderWidgetHostViewCocoa
/// accessibilityRole]`, read in the installed frameworks: Electron 43 to 45, Chromium 143 to 159), and a look at a click
/// asks it of the page that was clicked, no other. The attribute older Electron wants, AXManualAccessibility, is never set:
/// it tells the app that a screen reader runs, and Visual Studio Code then asks about it and changes its editor. An app
/// that stays silent goes by the Mac's text cursor instead (TextFocusPolicy.tap).
final class TextFocusReader: @unchecked Sendable {
    let queue = DispatchQueue(label: "sill.textfocus", qos: .userInitiated)
    /// The most one question may take, set on every element asked; never on the system-wide one, where it would change
    /// every other part of Sill's.
    static let timeout: Float = 0.25

    struct Ask: Sendable {
        /// The app in front.
        var app: pid_t
        /// Whatever has the keyboard is meant, a panel over the app in front too (Spotlight's); else the app's own alone.
        var anyApp: Bool
        /// A window of Sill's own has the keyboard: nobody is asked (OwnApp.asksFocus).
        var ownKey: Bool
        var terminal: Bool
        var secureInput: Bool
        /// The click to judge, in global points.
        var click: CGPoint?
        /// A device asks for the kind of place, in this app.
        var places = false
        var bundle: String?
    }

    /// The focus moved, or a window took it, in the app observed: on the main run loop, which a host without AppKit's may
    /// not run (the watcher's own look goes on every half second there).
    var onMoved: (@Sendable () -> Void)?

    // On `queue`.
    private let system = AXUIElementCreateSystemWide()
    private var observer: AXObserver?
    private var observed: pid_t?

    deinit { drop() }

    // MARK: One look

    func look(_ ask: Ask) -> TextFocusLook {
        dispatchPrecondition(condition: .onQueue(queue))
        // The text cursor is asked for here and not by the watcher: on a Mac whose window server is slow to say, every
        // click's looks would hold the devices' input (CursorShapeWatcher).
        var look = TextFocusLook(terminal: ask.terminal, secureInput: ask.secureInput,
                                 textCursor: ask.click != nil && CursorShapeWatcher.showsTextCursor())
        guard OwnApp.asksFocus(front: ask.app, ownKey: ask.ownKey), let app = AppElement.of(ask.app, timeout: Self.timeout) else {
            look.notAsked = .sillItself
            return look
        }
        var focused: AXUIElement?
        switch element(app, kAXFocusedUIElementAttribute) {
        case .noAnswer:
            look.focus = .noAnswer
            return look
        case .none(let answer): look.answer = answer
        case .some(let e): focused = e
        }
        if ask.anyApp {
            // The system-wide element answers for whatever has the keyboard. No answer: this process has no connection to
            // the window server (a host without AppKit), so the app in front speaks for itself.
            switch element(system, kAXFocusedUIElementAttribute) {
            case .noAnswer: break
            case .none(let answer): (look.answer, look.appNamedOne, focused) = (answer, focused != nil, nil)
            case .some(let e): focused = AppElement.isOwn(e) ? nil : e       // Sill took the keyboard as it was asked
            }
        }
        // Asked at every look for a click, whatever has the keyboard: these questions wake a page's accessibility.
        var hit: AXUIElement?
        var hitRole: String?
        if let click = ask.click {
            _ = string(app, kAXRoleAttribute)
            hit = under(click, app: app)
            hitRole = hit.flatMap { string($0, kAXRoleAttribute) }
        }
        if ask.places { look.details = TextFocusLook.Details(app: ask.bundle) }
        // A field of Sill's own (its Settings): out of the picture, and it takes no key from a device (DeviceKeys), so no
        // device is told to bring its keyboard up for it.
        var owner: pid_t = 0
        guard let focused, AXUIElementGetPid(focused, &owner) != .success || owner != getpid() else { return look }
        var settable: DarwinBoolean = false
        AXUIElementIsAttributeSettable(focused, kAXValueAttribute as CFString, &settable)
        var e = TextFocusLook.Element(role: string(focused, kAXRoleAttribute), subrole: string(focused, kAXSubroleAttribute),
                                      valueSettable: settable.boolValue)
        if ask.click != nil {
            e.frame = frame(focused)
            look.under = TextFocusPolicy.under(role: hitRole, isField: hit.map { inside($0, focused) } ?? false)
        }
        if ask.places {
            if e.frame == nil { e.frame = frame(focused) }
            var pid: pid_t = 0
            if AXUIElementGetPid(focused, &pid) == .success, pid != ask.app,
               NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == TextPlacePolicy.spotlight {
                look.details?.app = TextPlacePolicy.spotlight
            }
            look.details?.caretReadable = selection(focused) != nil
            look.details?.empty = number(focused, kAXNumberOfCharactersAttribute) == 0
            if case .some = element(focused, "AXHighestEditableAncestor") { look.details?.inPage = true }
        }
        look.focus = .element(e)
        return look
    }

    /// What has the keyboard, as `look` finds it: the app's own focus, or with `anyApp` whatever has it, a panel over the app in
    /// front too.
    private func keyboard(_ app: AXUIElement, anyApp: Bool) -> Answer {
        let own = element(app, kAXFocusedUIElementAttribute)
        if case .noAnswer = own { return own }
        guard anyApp else { return own }
        // The system-wide element answers for whatever has the keyboard. No answer: this process has no connection to
        // the window server (a host without AppKit), so the app in front speaks for itself.
        let any = element(system, kAXFocusedUIElementAttribute)
        if case .noAnswer = any { return own }
        return any
    }

    /// As many characters (UTF-16 units) before the cursor as `count`, fewer where the field begins sooner, for a checked
    /// correction or a word picked on the device; before the field's own completion where it selected one (CaretCheck.isCompletion).
    /// `bundle`: the app's identifier.
    func before(_ count: Int, app pid: pid_t, anyApp: Bool, bundle: String?) -> CaretCheck.Read {
        dispatchPrecondition(condition: .onQueue(queue))
        guard !IsSecureEventInputEnabled() else { return .unreadable }
        // Never Sill itself, nor a field of its own (OwnApp).
        guard let app = AppElement.of(pid, timeout: Self.timeout) else { return .noAnswer }
        let focused: AXUIElement
        switch keyboard(app, anyApp: anyApp) {
        case .noAnswer: return .noAnswer
        case .none: return .unreadable
        case .some(let e):
            guard !AppElement.isOwn(e) else { return .noAnswer }
            focused = e
        }
        guard string(focused, kAXSubroleAttribute) != "AXSecureTextField", let selected = selection(focused),
              !TextPlacePolicy.isHidden(frame(focused)) else { return .unreadable }
        if selected.length > 0 {
            let role = string(focused, kAXRoleAttribute)
            var inPage = false
            if case .some = element(focused, "AXHighestEditableAncestor") { inPage = true }
            guard CaretCheck.isCompletion(role: role, from: selected.location, count: selected.length, length: number(focused, kAXNumberOfCharactersAttribute),
                                          addressBar: TextPlacePolicy.isAddressBar(app: bundle, role: role, inPage: inPage)) else { return .selection }
        }
        let from = max(0, selected.location - count)
        var range = CFRange(location: from, length: selected.location - from)
        guard range.length > 0 else { return .text("") }
        guard let asked = AXValueCreate(.cfRange, &range) else { return .unreadable }
        var value: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(focused, kAXStringForRangeParameterizedAttribute as CFString, asked, &value) == .success,
              let text = value as? String else { return .unreadable }
        return selected.length > 0 ? .completed(text) : .text(text)
    }

    /// What lies at `point`: the topmost app's element, or the app in front's where a window of Sill's own is (the black it
    /// lays over a darkened screen): there macOS is not asked, for the question would come to Sill (OwnApp).
    private func under(_ point: CGPoint, app: AXUIElement) -> AXUIElement? {
        for asked in OwnApp.asksWhatLies(at: point, windows: Self.onScreen()) ? [system, app] : [app] {
            var e: AXUIElement?
            guard AXUIElementCopyElementAtPosition(asked, Float(point.x), Float(point.y), &e) == .success, let e else { continue }
            if AppElement.isOwn(e) { continue }
            AXUIElementSetMessagingTimeout(e, Self.timeout)
            return e
        }
        return nil
    }

    /// The windows on screen and whose they are: a click's look alone reads them.
    private static func onScreen() -> [(pid: pid_t, frame: CGRect)] {
        (CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []).compactMap { info in
            guard let pid = info[kCGWindowOwnerPID as String] as? pid_t, let b = info[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: b as CFDictionary) else { return nil }
            return (pid, frame)
        }
    }

    /// Whether `e` is `field` or inside it: a page's element names the field it is part of; elsewhere up its parents, a
    /// few at most.
    private func inside(_ e: AXUIElement, _ field: AXUIElement) -> Bool {
        if CFEqual(e, field) { return true }
        if case .some(let editable) = element(e, "AXHighestEditableAncestor") { return CFEqual(editable, field) }
        var at = e
        for _ in 0..<6 {
            guard case .some(let parent) = element(at, kAXParentAttribute) else { return false }
            if CFEqual(parent, field) { return true }
            at = parent
        }
        return false
    }

    // MARK: The focus moving

    /// Hears of the focus moving in `pid`, and of no other app's; nil for none.
    func observe(_ pid: pid_t?) {
        dispatchPrecondition(condition: .onQueue(queue))
        guard pid != observed else { return }
        drop()
        observed = pid
        guard let pid, let app = AppElement.of(pid, timeout: Self.timeout) else { return }      // Sill hears of no focus of its own
        var made: AXObserver?
        let result = AXObserverCreate(pid, { _, _, _, context in
            guard let context else { return }
            Unmanaged<TextFocusReader>.fromOpaque(context).takeUnretainedValue().onMoved?()
        }, &made)
        guard result == .success, let made else { return }       // the look every half second goes on
        let context = Unmanaged.passUnretained(self).toOpaque()
        AXObserverAddNotification(made, app, kAXFocusedUIElementChangedNotification as CFString, context)
        AXObserverAddNotification(made, app, kAXFocusedWindowChangedNotification as CFString, context)
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(made), .commonModes)
        observer = made
    }

    private func drop() {
        if let observer {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }
        observer = nil
        observed = nil
    }

    // MARK: One question

    private enum Answer {
        case some(AXUIElement), noAnswer
        /// macOS's answer: an AXError, or success with something that is no element.
        case none(Int32)
    }

    private func element(_ e: AXUIElement, _ name: String) -> Answer {
        var value: CFTypeRef?
        let answer = AXUIElementCopyAttributeValue(e, name as CFString, &value)
        switch answer {
        case .success:
            guard let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return .none(answer.rawValue) }
            let found = value as! AXUIElement
            AXUIElementSetMessagingTimeout(found, Self.timeout)
            return .some(found)
        case .cannotComplete:
            return .noAnswer
        default:
            return .none(answer.rawValue)
        }
    }

    private func string(_ e: AXUIElement, _ name: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(e, name as CFString, &value) == .success else { return nil }
        return value as? String
    }

    private func number(_ e: AXUIElement, _ name: String) -> Int? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(e, name as CFString, &value) == .success else { return nil }
        return value as? Int
    }

    /// Where the cursor is and how much is selected, numbers alone.
    private func selection(_ e: AXUIElement) -> CFRange? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(e, kAXSelectedTextRangeAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var range = CFRange()
        guard AXValueGetValue(value as! AXValue, .cfRange, &range), range.location >= 0, range.location != kCFNotFound else { return nil }
        return range
    }

    private func frame(_ e: AXUIElement) -> CGRect? {
        var place: CFTypeRef?, size: CFTypeRef?
        guard AXUIElementCopyAttributeValue(e, kAXPositionAttribute as CFString, &place) == .success,
              AXUIElementCopyAttributeValue(e, kAXSizeAttribute as CFString, &size) == .success,
              let place, CFGetTypeID(place) == AXValueGetTypeID(), let size, CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
        var frame = CGRect.zero
        guard AXValueGetValue(place as! AXValue, .cgPoint, &frame.origin),
              AXValueGetValue(size as! AXValue, .cgSize, &frame.size) else { return nil }
        return frame
    }
}
