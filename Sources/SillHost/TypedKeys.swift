import Foundation

/// The keyboard events a device's typed text becomes on the Mac, in order (#257, #258 by mrandika): what
/// InputInjector posts for kind 8's `.text`, after KeyStrokes.text has let go of the device's own modifier keys.
///
/// - Return ("\n", "\r", "\r\n"), Tab and Delete are their own keys (36, 48, 51) with no flags (TypedText).
/// - With `.keys`, a character the layout types plain or with Shift (LayoutKeys.typingPress) is that key, down and
///   up, with its Unicode string on both: AppKit types the string, and what reads the keycode gets the right key.
///   Shift is its own key (56, a flags-changed event, as a person's) pressed before the first character that needs
///   it and let go before the first that does not, before Return, Tab and Delete (⇧Return sends a chat's line
///   break, ⇧Tab goes back), and at the end: a run of capitals is one Shift. The characters under it carry Shift,
///   and no other modifier.
/// - Every other character (one behind Option or a dead key, emoji, Chinese, any character with `.text`) is key 0
///   with its string and no flags, as main always posted it.
///
/// So every key that goes down comes up, and the last event leaves no modifier in the HID state table: the next
/// click is a plain click. Pure: Foundation only (with TypedText and LayoutKeys), checked by Tests/checks/typed-keys.
package enum TypedKeys {
    /// One keyboard event: a key down or up, the flags it carries (CGEventFlags bits) and the string set on it
    /// (empty: none, for Return, Tab, Delete and Shift).
    package struct Event: Equatable, Sendable {
        package var virtualKey: UInt16
        package var down: Bool
        package var flags: UInt64
        package var units: [UInt16]
        package init(_ virtualKey: UInt16, down: Bool, flags: UInt64 = 0, units: [UInt16] = []) {
            self.virtualKey = virtualKey; self.down = down; self.flags = flags; self.units = units
        }
    }

    /// kVK_Shift (the left Shift key), kVK_Return, kVK_Tab, kVK_Delete; key 0, the string's.
    package static let shiftKey: UInt16 = 56
    package static let returnKey: UInt16 = 36
    package static let tabKey: UInt16 = 48
    package static let deleteKey: UInt16 = 51
    package static let stringKey: UInt16 = 0
    /// CGEventFlags' Shift (KeyStrokes.shift).
    package static let shiftFlag: UInt64 = 0x02_0000

    package static func events(for string: String, table: [Character: LayoutKeys.Press],
                               typing: LayoutKeys.Typing) -> [Event] {
        var out: [Event] = []
        var shiftDown = false
        func shift(_ down: Bool) {
            guard shiftDown != down else { return }
            shiftDown = down
            out.append(Event(shiftKey, down: down, flags: down ? shiftFlag : 0))
        }
        func tap(_ key: UInt16, flags: UInt64 = 0, units: [UInt16] = []) {
            out.append(Event(key, down: true, flags: flags, units: units))
            out.append(Event(key, down: false, flags: flags, units: units))
        }
        for character in string {
            switch TypedText.step(for: character) {
            case .returnKey: shift(false); tap(returnKey)
            case .tabKey: shift(false); tap(tabKey)
            case .backspaceKey: shift(false); tap(deleteKey)
            case .unicode(let units):
                if typing == .keys, let press = LayoutKeys.typingPress(for: character, in: table) {
                    shift(press.shift)
                    tap(press.virtualKey, flags: press.shift ? shiftFlag : 0, units: units)
                } else {
                    shift(false)
                    tap(stringKey, units: units)
                }
            }
        }
        shift(false)
        return out
    }
}
