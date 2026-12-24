import Foundation

/// Whether the field that has the Mac's keyboard takes ⇧Return as a new line and nothing more (a chat box's
/// message field), so that a device's dictation may correct words on the lines before a dictated line break
/// it sent there (kind 56, DictatedBreaks.swift; the device's Dictated Line Breaks, `SoftNewlines`). Anything
/// else, and anything not known, says no: Terminal and every other app where ⇧Return runs or sends what came
/// before it, a password field, a spreadsheet, a single-line field, and every app not in `chatApps`. Then no
/// correction crosses the break, as before.
///
/// Read from what Accessibility already gives Sill for Mac (`FocusedField`): the frontmost app's bundle
/// identifier, the focused element's role and subrole, and whether any process has secure input on. Never the
/// field's text, its title or its value, and nothing of it goes to the device but a number (`Numbers`) or is
/// written to the log. Pure: Tests/checks/line-break-field.
package enum LineBreakField {
    /// Apps whose message field starts a new line at ⇧Return and sends at Return, as they ship: Slack, Discord,
    /// Microsoft Teams (both), WhatsApp and Signal. Messages and Telegram are not here: Option-Return is
    /// their new line, so ⇧Return may send there.
    package static let chatApps: Set<String> = [
        "com.tinyspeck.slackmacgap",
        "com.hnc.Discord",
        "com.microsoft.teams2",
        "com.microsoft.teams",
        "net.whatsapp.WhatsApp",
        "org.whispersystems.signal-desktop",
    ]

    /// Accessibility's role of a multi-line text field: a chat box's message field is one.
    package static let textArea = "AXTextArea"
    /// Accessibility's subrole of a password field.
    package static let secureField = "AXSecureTextField"

    /// What Accessibility says of the field that has the keyboard, and nothing more.
    package struct Reading: Equatable, Sendable {
        package var bundleID: String?
        package var role: String?
        package var subrole: String?
        /// Some process has secure input on (a password being typed anywhere).
        package var secureInput: Bool
        package init(bundleID: String?, role: String?, subrole: String?, secureInput: Bool) {
            self.bundleID = bundleID; self.role = role; self.subrole = subrole; self.secureInput = secureInput
        }
    }

    /// Whether ⇧Return in this field is a new line and nothing more: a multi-line field of an app in
    /// `chatApps`, no password field, no secure input anywhere.
    package static func takesNewLine(_ reading: Reading) -> Bool {
        guard !reading.secureInput, reading.subrole != secureField, reading.role == textArea,
              let app = reading.bundleID else { return false }
        return chatApps.contains(app)
    }

    /// The Mac's number for the field that has the keyboard: the same while one element keeps it, a new one
    /// at each change, never one used before in this run.
    package struct Numbers: Equatable, Sendable {
        package private(set) var current = 0
        package init() {}
        /// The number for the element read now, `same` when it is the one read last.
        package mutating func number(same: Bool) -> Int {
            if !same || current == 0 { current += 1 }
            return current
        }
    }

    /// What a host answers to an ask: the field's number while it takes ⇧Return as a new line, nil otherwise
    /// or when nothing was read (input held back, a synthetic host, Accessibility not granted).
    package static func answer(_ read: (field: Int, takesNewLine: Bool)?) -> Int? {
        guard let read, read.takesNewLine else { return nil }
        return read.field
    }

    /// Whether a guarded edit for `field` is typed: what has the keyboard now (`read`) is that field and still
    /// takes ⇧Return as a new line. Anything else drops it whole.
    package static func types(edit field: Int, read: (field: Int, takesNewLine: Bool)?) -> Bool {
        guard let read else { return false }
        return read.field == field && read.takesNewLine
    }
}
