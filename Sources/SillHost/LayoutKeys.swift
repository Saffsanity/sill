import Foundation

/// Which key of the Mac's keyboard layout types a character, and with which modifiers (#257, #258 by mrandika).
///
/// Text from a device's keyboard used to be posted as virtual key 0 with a Unicode string. AppKit's text system
/// reads the string, but whatever reads the keycode and the modifier keys instead (the iOS Simulator, a virtual
/// machine, a game, a remote desktop, a web page's `event.code`, the lock screen's password field as people report
/// it) saw key 0, `a`, for every character, and no Shift. So a character a key of the layout types on its own or
/// with Shift goes out as that key (TypedKeys), the string still on the event for the apps that read it.
///
/// The table is made from the layout's own translations (`table(translate:)`: UCKeyTranslate in LayoutReader, a
/// fixture in the check), for every key outside the keypad, plain, with Shift, with Option, with both: a character
/// gets the key that needs the fewest modifiers, the first found among equals (plain, then Shift, then Option). A
/// dead key's accent (it would wait for the next key), a control character and anything longer than one UTF-16
/// unit are left out. Typed text uses only the plain and Shift entries (`typingPress`): a character behind Option
/// keeps the string, since Option is Alt to a Windows guest and a menu's key to some apps.
///
/// Pure: Foundation only, checked by Tests/checks/typed-keys. The table is meant for every path that types with the
/// layout's own keys (the unlock's password of draft #553 builds the same table from the same translations).
package enum LayoutKeys {
    /// A key of the layout and the modifiers it types a character with.
    package struct Press: Equatable, Hashable, Sendable {
        package var virtualKey: UInt16
        package var shift: Bool
        package var option: Bool
        package init(virtualKey: UInt16, shift: Bool = false, option: Bool = false) {
            self.virtualKey = virtualKey; self.shift = shift; self.option = option
        }
        /// How many modifiers it takes: a character two keys type is typed with the fewer.
        package var modifiers: Int { (shift ? 1 : 0) + (option ? 1 : 0) }
    }

    /// How a device's typed characters go out: as the layout's own keys, or as main had them, key 0 and the string.
    package enum Typing: Equatable, Sendable { case keys, text }

    /// The keypad's keycodes (kVK_ANSI_Keypad…), left out: the main block types the same characters.
    package static let keypad: Set<UInt16> = [65, 67, 69, 71, 75, 76, 78, 81, 82, 83, 84, 85, 86, 87, 88, 89, 91, 92]
    /// The keycodes read: kVK_ANSI_A (0) to kVK_UpArrow (126), the keypad aside.
    package static let keyRange: Range<UInt16> = 0..<127

    /// The order the modifiers are tried in: plain, Shift, Option, both.
    package static let modifierOrder: [(shift: Bool, option: Bool)] = [(false, false), (true, false), (false, true), (true, true)]

    /// The table's entry for a character found on `press`: kept when there is none yet or it takes fewer modifiers.
    package static func better(_ press: Press, than old: Press?) -> Bool {
        guard let old else { return true }
        return press.modifiers < old.modifiers
    }

    /// The character a key's translation types, or nil when it is none the table takes: nothing (a dead key, an
    /// error), more than one UTF-16 unit, or a control character (Return's "\r", Tab, Delete, Escape, Forward Delete).
    package static func typable(_ translation: String?) -> Character? {
        guard let translation, translation.utf16.count == 1, let character = translation.first,
              let scalar = character.unicodeScalars.first, scalar.value >= 0x20, scalar.value != 0x7F else { return nil }
        return character
    }

    /// The whole table of a layout from its translations: `translate(key, shift, option)` is what that key types
    /// with those modifiers, nil for a dead key.
    package static func table(translate: (_ key: UInt16, _ shift: Bool, _ option: Bool) -> String?) -> [Character: Press] {
        var out: [Character: Press] = [:]
        for (shift, option) in modifierOrder {
            for key in keyRange where !keypad.contains(key) {
                guard let character = typable(translate(key, shift, option)) else { continue }
                let press = Press(virtualKey: key, shift: shift, option: option)
                if better(press, than: out[character]) { out[character] = press }
            }
        }
        return out
    }

    /// The key typed text takes for a character: the table's, plain or with Shift; nil (the string alone) for one
    /// that needs Option, or that no key types.
    package static func typingPress(for character: Character, in table: [Character: Press]) -> Press? {
        guard let press = table[character], !press.option else { return nil }
        return press
    }

    /// Keys or the string, by the Mac's input source now. An input method in use on the Mac (Japanese, Chinese,
    /// Korean, Vietnamese…: any input source that is not a plain keyboard layout) would take a real key and compose
    /// with it, where the string is typed as it is: the device has already composed what it sends, so the string
    /// stays. At the lock screen (`locked`) no input method composes (a password field types with the layout), and
    /// the keys go.
    package static func typing(inputMethod: Bool, locked: Bool) -> Typing {
        inputMethod && !locked ? .text : .keys
    }
}
