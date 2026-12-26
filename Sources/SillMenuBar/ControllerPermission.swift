import Foundation

/// Every word Sill for Mac shows about devices' game controllers (docs/game-controller-plan.md §11): Settings ›
/// Streaming's switch, its footnote and its line, and Settings › Permissions' row (AGENT-RULES rule 16) in each
/// state. Pure (Foundation only); checked by Tests/checks/permission-rows. DebugHooks draws the row and the section in
/// each state.
///
/// What the row is for: a game controller on the Mac is a virtual HID device, which macOS lets an app make only when
/// its signature carries Apple's HID Virtual Device entitlement (IOKit's IOHIDUserDevice.h). That is Apple's
/// approval of Sill, built into each version, not a switch a person turns in System Settings; so the row says
/// whether this version has it, and its button opens System Settings › Game Controllers, where macOS lists the
/// controllers games see.
enum ControllerPermission {
    /// What the row shows at its right.
    enum Status: Equatable {
        /// The other rows' "Allowed" with a green check.
        case allowed
        /// Plain words, and the button to Game Controllers.
        case words(String)
    }

    static func status(canMake: Bool) -> Status { canMake ? .allowed : .words(notApproved) }

    // Settings › Permissions, the row in the form of Screen Recording's and Accessibility's
    static let title = String(localized: "Game Controllers")
    static let explanation = String(localized: "Lets games on this Mac see a controller connected to your iPhone or iPad. It needs Apple’s approval, which comes built into Sill; there is nothing to turn on here.")
    static let notApproved = String(localized: "Not in this version")
    static let openSettings = String(localized: "Open System Settings…")
    /// System Settings › Game Controllers (the extension's identifier, as `x-apple.systempreferences:` takes it).
    static let settingsURL = "x-apple.systempreferences:com.apple.Game-Controller-Settings.extension"

    // Settings › Streaming
    static let toggle = String(localized: "Use iPhone and iPad controllers (beta)")
    static let footnote = String(localized: "Beta. A controller connected to a paired iPhone or iPad appears on this Mac as a game controller while that device streams, for games and other apps that read controllers. Never while this Mac is locked.")

    /// The line under the switch: what is missing, or who plays. Nil with the switch off, and on with nobody playing.
    static func line(on: Bool, canMake: Bool, players: [String]) -> String? {
        guard on else { return nil }
        guard canMake else { return String(localized: "This version of Sill can’t make game controllers: it needs Apple’s approval (Settings › Permissions).") }
        guard !players.isEmpty else { return nil }
        let list = players.joined(separator: "; ")
        return players.count == 1 ? String(localized: "Player \(list).") : String(localized: "Players \(list).")
    }

    /// Whether the line is a warning (the orange triangle) rather than plain words.
    static func lineWarns(on: Bool, canMake: Bool) -> Bool { on && !canMake }
}
