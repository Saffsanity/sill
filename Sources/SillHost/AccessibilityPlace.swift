import Foundation

/// Where System Settings › Privacy & Security keeps Accessibility, by the macOS it runs on. The permission, its link
/// (`Privacy_Accessibility`) and AXIsProcessTrusted are the same on each; the list's name is not. macOS 27.3 also has a
/// list called Accessibility, but only for assistive apps: Sill is never in it. Pure but for `current`
/// (Tests/checks/menus).
package enum AccessibilityPlace: Equatable, Sendable {
    /// Up to macOS 26.
    case accessibility
    /// macOS 27.0 to 27.2.
    case deviceControl
    /// macOS 27.3 and later.
    case protectionOverride

    package static func on(major: Int, minor: Int) -> AccessibilityPlace {
        if (major, minor) >= (27, 3) { return .protectionOverride }
        return (major, minor) >= (27, 0) ? .deviceControl : .accessibility
    }

    /// This Mac's.
    package static let current: AccessibilityPlace = {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return on(major: v.majorVersion, minor: v.minorVersion)
    }()

    /// The list's name, as macOS gives it in English.
    package var pane: String {
        switch self {
        case .accessibility: "Accessibility"
        case .deviceControl: "Device Control and Data Access"
        case .protectionOverride: "System & App Protection Override"
        }
    }

    package var path: String { "System Settings › Privacy & Security › \(pane)" }

    /// Under Accessibility's row in Settings › Permissions while it is not allowed: nil where the list has the row's own
    /// name. From macOS 27.3 an app that asked is not in the list until it is added with +, and Choose Apps there would let
    /// Sill control only the apps picked.
    package var rowHint: String? {
        switch self {
        case .accessibility: nil
        case .deviceControl: "On this Mac it’s under \(pane)."
        case .protectionOverride: "On this Mac it’s under \(pane): click +, choose Sill, then Override System Protections."
        }
    }
}
