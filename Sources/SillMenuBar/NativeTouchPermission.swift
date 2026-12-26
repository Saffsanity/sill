import Foundation

/// Every word Sill for Mac shows about native touch (NativeTouchPolicy): Settings › Permissions' row (AGENT-RULES rule 16),
/// only while native touch is turned on (NativeTouchPolicy.key, hidden and off). Pure (Foundation only); checked by
/// Tests/checks/permission-rows. DebugHooks draws the row in each state.
///
/// Three things must be there, and only the last is a switch a person turns: Apple's approval, built into Sill as for game
/// controllers; macOS 27.3; and Accessibility, which Sill has its own row for. The row says the first that is missing, and
/// its button opens Accessibility's place in System Settings.
enum NativeTouchPermission {
    enum Status: Equatable {
        case allowed
        case words(String)
    }

    static func status(canMake: Bool, macOSTakesIt: Bool, accessibility: Bool) -> Status {
        if !canMake { return .words(notApproved) }
        if !macOSTakesIt { return .words(oldMacOS) }
        return accessibility ? .allowed : .words(noAccessibility)
    }

    static let title = String(localized: "Native Touch")
    static let explanation = String(localized: "Lets apps on this Mac feel your fingers on an iPhone or iPad as touches, not as a mouse. It needs Apple’s approval, which comes built into Sill, and Accessibility.")
    static let notApproved = String(localized: "Not in this version")
    static let oldMacOS = String(localized: "Needs a newer macOS")
    static let noAccessibility = String(localized: "Needs Accessibility")
    static let openSettings = String(localized: "Open System Settings…")
}
