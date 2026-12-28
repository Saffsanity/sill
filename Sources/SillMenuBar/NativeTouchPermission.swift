import Foundation

/// Every word Sill for Mac shows about native touch (NativeTouchPolicy): Settings › Streaming's switch, its footnote and the
/// line under it, and Settings › Permissions' row (AGENT-RULES rule 16) in each state. Pure (Foundation only); checked by
/// Tests/checks/permission-rows. DebugHooks draws the row and the section in each state.
///
/// Three things must be there, and only the last is a person's to allow: macOS 27.3; Apple's approval, built into Sill as for
/// game controllers; and Accessibility, which Sill has its own row for, and which macOS 27.3 keeps in a list of another name.
/// So the row says that name, and its button opens that list. Before macOS 27.3 there is no row: the switch says why.
enum NativeTouchPermission {
    enum Status: Equatable {
        case allowed
        case words(String)
    }

    // Settings › Permissions

    /// With the switch on or off, as Game Controllers' row.
    static func rowShown(macOSTakesIt: Bool) -> Bool { macOSTakesIt }

    static func status(canMake: Bool, accessibility: Bool) -> Status {
        if !canMake { return .words(notApproved) }
        return accessibility ? .allowed : .words(noAccessibility)
    }

    static func explanation(accessibility: Bool) -> String { accessibility ? kept : how }

    static let title = String(localized: "Native Touch")
    /// The badge after it, on both rows, in the word the device says (TouchMode.experimental; Noah, 2026-12-27).
    static let badge = String(localized: "Experimental")
    /// VoiceOver's, as the device says it.
    static var spoken: String { title + ", " + badge }
    private static let kept = String(localized: "Lets apps on this Mac feel your fingers on an iPhone or iPad as touches, not as a mouse. It needs Apple’s approval, which comes built into Sill, and Accessibility, which this Mac keeps under System & App Protection Override.")
    private static let how = String(localized: "Lets apps on this Mac feel your fingers on an iPhone or iPad as touches, not as a mouse. It needs Apple’s approval, which comes built into Sill, and Accessibility. On this Mac it’s under System & App Protection Override: click +, choose Sill, then Override System Protections.")
    static let notApproved = String(localized: "Not in this version")
    static let noAccessibility = String(localized: "Needs Accessibility")
    static let openSettings = String(localized: "Open System Settings…")

    // Settings › Streaming

    static let footnote = String(localized: "Apps on this Mac feel your fingers on an iPhone or iPad as touches, not as a mouse. Some apps don’t act on touches: for those, choose Direct Touch under Touch Mode in Sill’s settings on the device. Needs macOS 27.3 or later.")

    /// After the footnote: the way out of the drag macOS can begin by itself after a tap at a window's top, which takes every touch
    /// away until a mouse button goes down outside that app (docs/steps/2026-12-27-touch-experimental.md).
    static let whenTouchesStop = String(localized: "If your touches ever stop working, just switch Touch Mode to Trackpad on your iPhone or iPad, click once in this Mac’s menu bar, and then switch back.")

    /// What the switch shows: off and dimmed where macOS is too old, whatever is saved, which counts once macOS is updated.
    static func switchOn(_ on: Bool, macOSTakesIt: Bool) -> Bool { on && macOSTakesIt }

    /// The line under the switch: what is missing, `warns` for the orange triangle. Nil with nothing missing, and with the
    /// switch off.
    static func line(on: Bool, macOSTakesIt: Bool, canMake: Bool, accessibility: Bool) -> (words: String, warns: Bool)? {
        if !macOSTakesIt { return (String(localized: "This Mac’s macOS is too old for it."), false) }
        guard on else { return nil }
        if !canMake { return (String(localized: "This version of Sill can’t make a touchscreen: it needs Apple’s approval (Settings › Permissions)."), true) }
        return accessibility ? nil : (String(localized: "Native Touch needs Accessibility (Settings › Permissions). Until then devices use Direct Touch."), true)
    }
}
