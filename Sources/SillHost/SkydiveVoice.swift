import AppKit
import ApplicationServices

/// The launcher can be live while iOS has only sent its format. Publish Listening
/// only after decoded samples reach the virtual device, and expire on a stalled link.
struct SkydiveDelivery {
    private var scheduledAt: Double?

    mutating func scheduled(at now: Double) { scheduledAt = now }

    func status(_ launcher: String?, at now: Double) -> String? {
        guard launcher == "listening" else { return launcher }
        guard let scheduledAt, now - scheduledAt < 2 else { return "starting" }
        return "listening"
    }
}

/// Decisions are separate from Accessibility so the checks never send real keys or touch a mic.
struct SkydiveTurn {
    enum Control { case unavailable, hidden, idle, connecting, live }
    enum Action: Equatable { case summon, press, wait, listening, failed, finished }
    private var summoned = false
    private(set) var engaged = false
    private var quietSince: Double?
    private var wasLive = false

    mutating func step(_ control: Control, stopping: Bool, elapsed: Double) -> Action {
        if stopping {
            guard engaged else { return .finished }
            switch control {
            case .live, .connecting:
                quietSince = nil
                return .press
            case .idle:
                if quietSince == nil { quietSince = elapsed }
                return elapsed - (quietSince ?? elapsed) >= 0.6 ? .finished : .wait
            default:
                quietSince = nil
                return .wait
            }
        }
        if control == .live {
            engaged = true
            wasLive = true
            return .listening
        }
        guard !wasLive, elapsed < 8, control != .unavailable else { return .failed }
        if control == .hidden && !summoned && !engaged {
            summoned = true
            return .summon
        }
        if control == .idle && !engaged {
            engaged = true
            return .press
        }
        if control == .connecting { engaged = true }
        return .wait
    }
}

/// One serial Accessibility worker. The receiver invalidates the turn synchronously on loss of
/// ownership. Never block audio delivery on a slow or unresponsive Accessibility server.
final class SkydiveVoice: @unchecked Sendable {
    private let worker = DispatchQueue(label: "sill.skydive")
    private let lock = NSLock()
    private var cancelled = false
    private var turn = SkydiveTurn()
    private var previous = ""
    private var target: NSRunningApplication?
    private let began = ProcessInfo.processInfo.systemUptime
    private var stoppingAt: Double?
    private let report: (String) -> Void

    init(report: @escaping (String) -> Void) {
        self.report = report
        worker.async { self.poll() }
    }

    func stop() { lock.withLock { cancelled = true } }

    private func poll() {
        if target == nil {
            target = NSRunningApplication.runningApplications(withBundleIdentifier: "com.openai.sky.dive").first
        }
        // Never operate on a later instance after a quit or relaunch.
        if target?.isTerminated == true { report("finished"); return }
        let (control, button) = Self.inspect(target, starting: !turn.engaged)
        let now = ProcessInfo.processInfo.systemUptime
        let stopping = lock.withLock { cancelled }
        if stopping && stoppingAt == nil { stoppingAt = now }
        let elapsed = now - (stoppingAt ?? began)
        if previous.isEmpty { print("Skydive: initial launcher control \(control).") }
        let action = turn.step(control, stopping: stopping, elapsed: elapsed)
        var status = stopping ? (elapsed > 4 ? "check" : "stopping") : "starting"
        switch action {
        case .finished: report("finished"); return
        case .failed:
            status = "failed"
            stop()
        case .listening: status = "listening"
        case .summon:
            if !lock.withLock({ cancelled }), let down = CGEvent(keyboardEventSource: nil, virtualKey: 49, keyDown: true),
               let up = CGEvent(keyboardEventSource: nil, virtualKey: 49, keyDown: false) {
                for event in [down, up] {
                    event.flags = .maskControl
                    event.post(tap: .cghidEventTap)
                }
            }
        case .press:
            // Once we tell the user to check manually, observe only.
            if let button, stopping ? elapsed <= 4 : !lock.withLock({ cancelled }) {
                AXUIElementPerformAction(button, kAXPressAction as CFString)
            }
        case .wait: break
        }
        if previous != status { previous = status; report(status) }
        let delay = status == "check" ? 2.0 : (status == "listening" ? 0.75 : 0.2)
        worker.asyncAfter(deadline: .now() + delay) { self.poll() }
    }

    private static func inspect(_ app: NSRunningApplication?, starting: Bool) -> (SkydiveTurn.Control, AXUIElement?) {
        guard AXIsProcessTrusted(), let app else { return (.unavailable, nil) }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 0.3)
        func read<T>(_ node: AXUIElement, _ key: String) -> T? {
            var result: CFTypeRef?
            guard AXUIElementCopyAttributeValue(node, key as CFString, &result) == .success else { return nil }
            return result as? T
        }
        guard let windows: [AXUIElement] = read(root, kAXWindowsAttribute) else { return (.unavailable, nil) }
        if starting, windows.contains(where: { read($0, kAXIdentifierAttribute) == "SkydiveOnboarding" }) {
            return (.unavailable, nil)
        }
        var stack = windows.filter { read($0, kAXTitleAttribute) == "Skydive Launcher" }
        guard !stack.isEmpty else { return (.hidden, nil) }
        var idle: AXUIElement?
        for _ in 0..<256 {
            guard let node = stack.popLast() else { break }
            if read(node, kAXRoleAttribute) == kAXButtonRole {
                let labels: [String] = [kAXTitleAttribute, kAXDescriptionAttribute, kAXHelpAttribute].compactMap { read(node, $0) }
                if labels.contains("Mute microphone") { return (.live, node) }
                if labels.contains("Cancel voice connection") { return (.connecting, node) }
                if labels.contains("Speak to Skydive") || labels.contains("Unmute microphone") { idle = node }
            }
            if let children: [AXUIElement] = read(node, kAXChildrenAttribute) { stack.append(contentsOf: children) }
        }
        return (idle == nil ? .hidden : .idle, idle)
    }
}
