import Foundation
import AppKit
import ApplicationServices
import Carbon.HIToolbox

/// The field that has the Mac's keyboard, as `LineBreakField` needs it (kind 56): the frontmost app's bundle
/// identifier and the focused element's role and subrole by Accessibility, which Sill for Mac already has to
/// post a device's keys, and whether secure input is on. Never the element's value, title or text; nothing of
/// it is logged. Read only when a device asks, on the main actor, each call held to `timeout` so an app that
/// does not answer costs no more.
@MainActor
final class FocusedField {
    /// The longest one Accessibility call may take.
    static let timeout: Float = 0.1

    private var element: AXUIElement?
    private var numbers = LineBreakField.Numbers()

    /// The field's number and whether it takes ⇧Return as a new line; nil when nothing could be read
    /// (Accessibility not granted, no frontmost app, no focused element).
    func read() -> (field: Int, takesNewLine: Bool)? {
        guard AXIsProcessTrusted(), let app = NSWorkspace.shared.frontmostApplication else { return nil }
        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(appElement, Self.timeout)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXFocusedUIElementAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else {
            element = nil
            return nil
        }
        let focused = value as! AXUIElement
        AXUIElementSetMessagingTimeout(focused, Self.timeout)
        let same = element.map { CFEqual($0, focused) } ?? false
        element = focused
        let reading = LineBreakField.Reading(bundleID: app.bundleIdentifier,
                                             role: Self.string(focused, kAXRoleAttribute),
                                             subrole: Self.string(focused, kAXSubroleAttribute),
                                             secureInput: IsSecureEventInputEnabled())
        return (numbers.number(same: same), LineBreakField.takesNewLine(reading))
    }

    private static func string(_ element: AXUIElement, _ attribute: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value as? String
    }
}
