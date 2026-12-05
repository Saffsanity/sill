import AppKit
import ApplicationServices
import StreamProtocol

/// Reads right-hand status items independently of the frontmost app's menu bar.
final class MenuBarExtraReader: @unchecked Sendable {
    struct App: Sendable {
        let pid: pid_t
        let name: String
        let bundleID: String?
    }

    struct Target: @unchecked Sendable {
        let element: AXUIElement
        let title: String?
        let role: String
    }

    struct Extra: Sendable {
        let info: MenuBarExtra
        let target: Target
    }

    struct Command: Sendable {
        let info: MenuBarExtraCommand
        let target: Target
    }

    private let queue = DispatchQueue(label: "sill.menu-bar-extras", qos: .userInitiated)

    func extras(_ apps: [App], gate: LockGate) async -> [Extra]? {
        await perform {
            guard !gate.locked, AXIsProcessTrusted() else { return nil }
            let until = ProcessInfo.processInfo.systemUptime + 2
            var extras: [(position: CGPoint?, value: Extra)] = []
            let appsByPID = Dictionary(uniqueKeysWithValues: apps.map { ($0.pid, $0) })
            func append(_ item: AXUIElement, for fallbackApp: App?) {
                guard extras.count < 64, !gate.locked,
                      let role = Self.value(item, kAXRoleAttribute) as? String,
                      [kAXMenuBarItemRole, kAXMenuItemRole, kAXButtonRole].contains(role) else { return }
                let position = Self.position(item)
                if let position, extras.contains(where: { entry in
                    guard let other = entry.position else { return false }
                    return abs(other.x - position.x) < 2 && abs(other.y - position.y) < 2
                }) { return }
                var pid: pid_t = 0
                _ = AXUIElementGetPid(item, &pid)
                let owner = appsByPID[pid]
                let app = owner?.bundleID == "com.apple.MenuBarAgent" ? fallbackApp : owner ?? fallbackApp
                guard let name = Self.text(Self.value(item, kAXDescriptionAttribute)) ?? Self.title(item) ?? app?.name else { return }
                let info = MenuBarExtra(id: UUID(), name: SafeText.label(name, limit: 120), bundleID: app?.bundleID)
                extras.append((position, Extra(info: info, target: Target(element: item, title: nil, role: role))))
            }
            // Newer systems can expose the visible items through MenuBarAgent rather than their apps.
            if let agent = apps.first(where: { $0.bundleID == "com.apple.MenuBarAgent" }) {
                let element = AXUIElementCreateApplication(agent.pid)
                let windows = Self.value(element, kAXWindowsAttribute) as? [AXUIElement] ?? []
                for window in windows.prefix(8) {
                    var level = Array(Self.children(window).prefix(64))
                    for _ in 0..<3 {
                        var nested: [AXUIElement] = []
                        for item in level.prefix(128) {
                            guard !gate.locked, ProcessInfo.processInfo.systemUptime < until else { break }
                            if Self.value(item, kAXRoleAttribute) as? String == kAXGroupRole {
                                nested.append(contentsOf: Self.children(item).prefix(16))
                            } else {
                                append(item, for: nil)
                            }
                        }
                        level = nested
                    }
                }
            }
            for app in apps.prefix(160) {
                guard !gate.locked else { return nil }
                guard ProcessInfo.processInfo.systemUptime < until, extras.count < 64 else { break }
                let element = AXUIElementCreateApplication(app.pid)
                guard let bar = Self.element(Self.value(element, kAXExtrasMenuBarAttribute)) else { continue }
                for item in Self.children(bar).prefix(16) {
                    guard ProcessInfo.processInfo.systemUptime < until else { break }
                    append(item, for: app)
                }
            }
            return extras.sorted {
                let left = $0.position?.x ?? .greatestFiniteMagnitude
                let right = $1.position?.x ?? .greatestFiniteMagnitude
                return left == right ? $0.value.info.name < $1.value.info.name : left < right
            }.map(\.value)
        }
    }

    func commands(_ target: Target, gate: LockGate) async -> [Command]? {
        await perform {
            guard !gate.locked, Self.current(target) else { return nil }
            guard let menu = Self.menu(of: target.element) else { return [] }
            let until = ProcessInfo.processInfo.systemUptime + 1
            var commands: [Command] = []
            for element in Self.children(menu).prefix(100) {
                guard !gate.locked else { return nil }
                guard ProcessInfo.processInfo.systemUptime < until else { break }
                guard Self.value(element, kAXRoleAttribute) as? String == kAXMenuItemRole,
                      let title = Self.title(element) else { continue }
                let info = MenuBarExtraCommand(id: UUID(), title: SafeText.label(title, limit: 160),
                                               enabled: Self.value(element, kAXEnabledAttribute) as? Bool ?? true,
                                               submenu: Self.menu(of: element) != nil,
                                               mark: Self.text(Self.value(element, kAXMenuItemMarkCharAttribute)))
                commands.append(Command(info: info, target: Target(element: element, title: title, role: kAXMenuItemRole)))
            }
            return commands
        }
    }

    func position(_ target: Target, gate: LockGate) async -> CGPoint? {
        await perform {
            guard !gate.locked, Self.current(target) else { return nil }
            return Self.position(target.element)
        }
    }

    /// A real click also works for status buttons whose AXPress reports success without opening a panel.
    func clickPoint(_ target: Target, gate: LockGate) async -> CGPoint? {
        await perform {
            guard !gate.locked, Self.current(target), let origin = Self.position(target.element),
                  let raw = Self.value(target.element, kAXSizeAttribute), CFGetTypeID(raw) == AXValueGetTypeID() else { return nil }
            var size = CGSize.zero
            guard AXValueGetValue(raw as! AXValue, .cgSize, &size), size.width > 0, size.height > 0 else { return nil }
            let point = CGPoint(x: origin.x + size.width / 2, y: origin.y + size.height / 2)
            guard point.x.isFinite, point.y.isFinite else { return nil }
            let system = AXUIElementCreateSystemWide()
            AXUIElementSetMessagingTimeout(system, 0.15)
            var hit: AXUIElement?
            guard AXUIElementCopyElementAtPosition(system, Float(point.x), Float(point.y), &hit) == .success else { return nil }
            for _ in 0..<4 {
                guard let item = hit else { return nil }
                if CFEqual(item, target.element) { return point }
                hit = Self.element(Self.value(item, kAXParentAttribute))
            }
            return nil
        }
    }

    func press(_ target: Target, gate: LockGate) async -> Bool {
        await perform {
            guard !gate.locked, Self.current(target),
                  Self.value(target.element, kAXEnabledAttribute) as? Bool != false,
                  !gate.locked else { return false }
            let result = AXUIElementPerformAction(target.element, kAXPressAction as CFString)
            // An AppKit menu or modal panel can run before AXPress returns.
            return result == .success || result == .cannotComplete
        }
    }

    private func perform<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: work()) }
        }
    }

    private static func current(_ target: Target) -> Bool {
        guard value(target.element, kAXRoleAttribute) as? String == target.role else { return false }
        return target.title.map { title(target.element) == $0 } ?? true
    }

    private static func menu(of element: AXUIElement) -> AXUIElement? {
        if let shown = Self.element(value(element, kAXShownMenuUIElementAttribute)),
           value(shown, kAXRoleAttribute) as? String == kAXMenuRole { return shown }
        return children(element).first { value($0, kAXRoleAttribute) as? String == kAXMenuRole }
    }

    private static func position(_ item: AXUIElement) -> CGPoint? {
        guard let raw = value(item, kAXPositionAttribute), CFGetTypeID(raw) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero
        guard AXValueGetValue(raw as! AXValue, .cgPoint, &point), point.x.isFinite, point.y.isFinite else { return nil }
        return point
    }

    private static func element(_ raw: CFTypeRef?) -> AXUIElement? {
        guard let raw, CFGetTypeID(raw) == AXUIElementGetTypeID() else { return nil }
        return (raw as! AXUIElement)
    }

    private static func title(_ element: AXUIElement) -> String? { text(value(element, kAXTitleAttribute)) }
    private static func children(_ element: AXUIElement) -> [AXUIElement] {
        value(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
    }

    private static func text(_ raw: CFTypeRef?) -> String? {
        guard let text = (raw as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return text
    }

    private static func value(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        AXUIElementSetMessagingTimeout(element, 0.15)
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success ? value : nil
    }
}
