import AppKit
import ApplicationServices
import StreamProtocol

/// Like CursorShapeWatcher, lifecycle and state belong to the main actor. AXObserver's source is
/// on the main run loop (common modes); its C callback and workspace notifications hop with Task,
/// never assumeIsolated, because the CLI can drain the main queue on a worker thread. Dispatch
/// timers also work under the CLI's dispatchMain, where the AX run-loop source may not be serviced.
/// AX reads are bounded to 0.25 s per call; only metadata is read, never the field's value.
@MainActor
final class TextFocusWatcher {
    var onChange: ((TextFocus) -> Void)?
    var frontmostPID: () -> pid_t? = { NSWorkspace.shared.frontmostApplication?.processIdentifier }
    /// The coordinator's live lock gate, checked before every AX read, including delayed ones.
    var mayRead: () -> Bool = { false }
    private(set) var current = TextFocus(editable: false)
    private var source: StreamSource = .none
    private var windowPID: pid_t?
    var running = false {
        didSet {
            guard running != oldValue else { return }
            if running { start() } else { stop() }
        }
    }

    private var observer: AXObserver?
    private var application: AXUIElement?
    private var observedPID: pid_t?
    private var activation: NSObjectProtocol?
    private var timer: DispatchSourceTimer?
    private var settle: DispatchSourceTimer?
    private var debounce = TextFocusDebouncer()
    private var loggedUntrusted = false

    deinit {
        timer?.cancel()
        settle?.cancel()
        if let activation { NSWorkspace.shared.notificationCenter.removeObserver(activation) }
        if let observer {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }
    }

    func setSource(_ source: StreamSource, pid: pid_t?) {
        guard self.source != source || windowPID != pid else { return }
        self.source = source
        windowPID = pid
        disarm()
        // Forget the previous source's candidate, and its state for a device that joins meanwhile
        // (devices already told keep it until the new source's reading settles).
        debounce = TextFocusDebouncer()
        current = TextFocus(editable: false)
        if running { poll() }
    }

    private func start() {
        activation = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: nil
        ) { [weak self] _ in
            Task { @MainActor in self?.poll() }
        }
        let t = DispatchSource.makeTimerSource(queue: .main)
        t.schedule(deadline: .now(), repeating: .milliseconds(500), leeway: .milliseconds(50))
        t.setEventHandler { [weak self] in self?.poll() }
        timer = t
        t.resume()
    }

    private func stop() {
        timer?.cancel(); timer = nil
        settle?.cancel(); settle = nil
        if let activation { NSWorkspace.shared.notificationCenter.removeObserver(activation) }
        activation = nil
        disarm()
        debounce = TextFocusDebouncer()
        current = TextFocus(editable: false)
        onChange?(current) // the network gate withholds this too while locked
    }

    private func disarm() {
        if let observer {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }
        observer = nil
        application = nil
        observedPID = nil
    }

    private func arm(_ pid: pid_t?) {
        guard pid != observedPID else { return }
        disarm()
        guard let pid else { return }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.25)
        application = app
        observedPID = pid
        var made: AXObserver?
        let result = AXObserverCreate(pid, { _, _, _, context in
            guard let context else { return }
            let watcher = Unmanaged<TextFocusWatcher>.fromOpaque(context).takeUnretainedValue()
            Task { @MainActor [weak watcher] in watcher?.poll() }
        }, &made)
        guard result == .success, let made else { return } // polling still works
        observer = made
        let context = Unmanaged.passUnretained(self).toOpaque()
        AXObserverAddNotification(made, app, kAXFocusedUIElementChangedNotification as CFString, context)
        AXObserverAddNotification(made, app, kAXFocusedWindowChangedNotification as CFString, context)
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(made), .commonModes)
    }

    private func poll() {
        guard running else { return }
        let next: TextFocus
        if !mayRead() {
            // A lock between the coordinator's calls: read nothing, and keep the timer, since an unlock
            // that settles back before lockChanged runs may never call textFocusFollow again.
            disarm()
            next = TextFocus(editable: false)
        } else if AXIsProcessTrusted() {
            let front = frontmostPID()
            let pid: pid_t?
            switch source {
            case .none: pid = nil
            case .desktop: pid = front
            case .window: pid = windowPID == front ? windowPID : nil
            }
            arm(pid)
            next = readFocus(pid: pid)
        } else {
            disarm()
            if !loggedUntrusted {
                HostLog.shared.append("Text focus: Accessibility is not allowed")
                loggedUntrusted = true
            }
            next = TextFocus(editable: false)
        }
        let now = ProcessInfo.processInfo.systemUptime
        if let value = debounce.sample(next, at: now) {
            current = value
            onChange?(value)
        }
        settle?.cancel(); settle = nil
        if let remaining = debounce.remaining(at: now) {
            let t = DispatchSource.makeTimerSource(queue: .main)
            t.schedule(deadline: .now() + max(0.001, remaining))
            t.setEventHandler { [weak self] in self?.poll() } // re-read before committing the candidate
            settle = t
            t.resume()
        }
    }

    private func readFocus(pid: pid_t?) -> TextFocus {
        guard let pid, let application,
              let raw = attribute(application, kAXFocusedUIElementAttribute),
              CFGetTypeID(raw) == AXUIElementGetTypeID() else { return TextFocus(editable: false) }
        let element = unsafeBitCast(raw, to: AXUIElement.self)
        AXUIElementSetMessagingTimeout(element, 0.25)
        // No owner-pid check: the app's own focused element is the source's, and a web field's element
        // can come from a WebKit helper process with another pid.
        let role = attribute(element, kAXRoleAttribute) as? String
        let subrole = attribute(element, kAXSubroleAttribute) as? String
        var settable: DarwinBoolean = false
        AXUIElementIsAttributeSettable(element, kAXValueAttribute as CFString, &settable)
        let editable = attribute(element, "AXEditable") as? Bool
        // The app may have lost the foreground while an AX call waited on it.
        return TextFocusPolicy.focused(role: role, subrole: subrole, valueSettable: settable.boolValue,
                                       axEditable: editable, belongsToSource: frontmostPID() == pid && mayRead())
    }

    private func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }
}
