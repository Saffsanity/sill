import Foundation

/// The keys this Mac types a device's password with at its own lock screen (kind 51, UnlockTyping;
/// docs/unlock-biometric-plan.md). Real keys of the Mac's keyboard layout, each with the Shift and Option it needs
/// pressed around it as those keys themselves, and the character on the event too: a password sent as one text
/// event lost its capitals at the lock screen (#257). The way #258 (mrandika) types text as the layout's own keys,
/// for this one path only: ordinary typing from a device is as main has it.
///
/// A password with a character no key of the layout types (Shift and Option at most, no dead key) is not typed at
/// all (`presses` gives nil, UnlockTyping.Result.untypable): typed as text it might arrive wrong, and macOS counts a
/// wrong password. Only the Mac can know this, since only it has the layout. Pure; the layout's table is read by
/// UnlockLayout (Text Input Sources). Checked by Tests/checks/unlock-typing.
enum UnlockKeys {
    /// A key of the layout and the modifiers it types a character with.
    struct Press: Equatable, Hashable, Sendable {
        var virtualKey: UInt16
        var shift: Bool
        var option: Bool
        init(virtualKey: UInt16, shift: Bool = false, option: Bool = false) {
            self.virtualKey = virtualKey; self.shift = shift; self.option = option
        }
        /// How many modifiers it takes: a character two keys type is typed with the fewer.
        var modifiers: Int { (shift ? 1 : 0) + (option ? 1 : 0) }
    }

    /// One keyboard event to post: a key down or up with the flags it carries, and the character it types (nil for
    /// a modifier's own key, ⌘A, Delete and Return), which is set on the event as its string as well.
    struct Event: Equatable, Sendable {
        var virtualKey: UInt16
        var down: Bool
        var flags: UInt64
        var character: Character?
    }

    /// kVK_Shift, kVK_Option, kVK_Command, kVK_Delete, kVK_Return; kVK_ANSI_A, ⌘A's key when the layout has no "a".
    static let shiftKey: UInt16 = 56
    static let optionKey: UInt16 = 58
    static let commandKey: UInt16 = 55
    static let deleteKey: UInt16 = 51
    static let returnKey: UInt16 = 36
    static let ansiA: UInt16 = 0
    /// CGEventFlags: Shift, Option, Command (KeyStrokes' bits).
    static let shiftFlag: UInt64 = 0x02_0000
    static let optionFlag: UInt64 = 0x08_0000
    static let commandFlag: UInt64 = 0x10_0000

    /// The keypad's keycodes (kVK_ANSI_Keypad…), left out of the table: the main block types the same characters.
    static let keypad: Set<UInt16> = [65, 67, 69, 71, 75, 76, 78, 81, 82, 83, 84, 85, 86, 87, 88, 89, 91, 92]

    /// The table's entry for a character found on `press`: kept when there is none yet or it takes more modifiers.
    static func better(_ press: Press, than old: Press?) -> Bool {
        guard let old else { return true }
        return press.modifiers < old.modifiers
    }

    /// The press of each character in turn, or nil when any character has no key in `table`.
    static func presses(for password: String, table: [Character: Press]) -> [Press]? {
        var out: [Press] = []
        for character in password {
            guard let press = table[character] else { return nil }
            out.append(press)
        }
        return out
    }

    /// Everything typed, in order: the field cleared first (⌘A with the layout's own "a" key, then Delete, so a
    /// wrong try's leftovers never join this one), each character's key with Shift and Option down around it, then
    /// Return. Every key that goes down comes up, and the last event leaves no flag in the Mac's HID table.
    static func events(for presses: [Press], selectAllKey: UInt16, characters: [Character]) -> [Event] {
        var out: [Event] = [
            Event(virtualKey: commandKey, down: true, flags: commandFlag, character: nil),
            Event(virtualKey: selectAllKey, down: true, flags: commandFlag, character: nil),
            Event(virtualKey: selectAllKey, down: false, flags: commandFlag, character: nil),
            Event(virtualKey: commandKey, down: false, flags: 0, character: nil),
            Event(virtualKey: deleteKey, down: true, flags: 0, character: nil),
            Event(virtualKey: deleteKey, down: false, flags: 0, character: nil),
        ]
        for (i, press) in presses.enumerated() {
            let character = i < characters.count ? characters[i] : nil
            var flags: UInt64 = 0
            if press.shift {
                flags |= shiftFlag
                out.append(Event(virtualKey: shiftKey, down: true, flags: flags, character: nil))
            }
            if press.option {
                flags |= optionFlag
                out.append(Event(virtualKey: optionKey, down: true, flags: flags, character: nil))
            }
            out.append(Event(virtualKey: press.virtualKey, down: true, flags: flags, character: character))
            out.append(Event(virtualKey: press.virtualKey, down: false, flags: flags, character: character))
            if press.option {
                flags &= ~optionFlag
                out.append(Event(virtualKey: optionKey, down: false, flags: flags, character: nil))
            }
            if press.shift {
                flags &= ~shiftFlag
                out.append(Event(virtualKey: shiftKey, down: false, flags: flags, character: nil))
            }
        }
        out.append(Event(virtualKey: returnKey, down: true, flags: 0, character: nil))
        out.append(Event(virtualKey: returnKey, down: false, flags: 0, character: nil))
        return out
    }

    /// The whole typing for `password`, or nil when a character has no key (nothing is typed then). ⌘A takes the
    /// layout's own "a" (on AZERTY that is kVK_ANSI_Q's key; kVK_ANSI_A there would be ⌘Q), else kVK_ANSI_A.
    static func typing(_ password: String, table: [Character: Press]) -> [Event]? {
        guard let presses = presses(for: password, table: table) else { return nil }
        let selectAll = table["a"].flatMap { $0.modifiers == 0 ? $0.virtualKey : nil } ?? ansiA
        return events(for: presses, selectAllKey: selectAll, characters: Array(password))
    }
}
