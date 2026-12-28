import ApplicationServices

/// The one place where the host makes an app's Accessibility element: never this process's (OwnApp). Nil: it is Sill itself, and
/// the caller goes on as for an app without windows. Tests/checks/own-app holds every other file to it.
enum AppElement {
    /// The app `pid`'s element, each question to it held to `timeout` seconds.
    static func of(_ pid: pid_t, timeout: Float) -> AXUIElement? {
        guard let app = OwnApp.element(pid, AXUIElementCreateApplication) else { return nil }
        AXUIElementSetMessagingTimeout(app, timeout)
        return app
    }

    /// Whether `element` is one of Sill's own: read from the element, nobody is asked.
    static func isOwn(_ element: AXUIElement) -> Bool {
        var pid: pid_t = 0
        return AXUIElementGetPid(element, &pid) == .success && pid == getpid()
    }
}
