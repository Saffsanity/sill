import Foundation
import StreamProtocol

/// Which key of this Mac a combination presses that a device names by its character (`InputEvent.combination`): ⌘Z is wherever
/// Z is on this Mac's keyboard layout, as its menus have it. A device sent the key in the US place before, so on a French
/// keyboard Undo was ⌘W, which closes the window (found 2026-12-27 with the key row's new keys; a latched ⌘ and a letter from
/// the device's keyboard did the same).
///
/// - **The key** is the one that has the character while ⌘ is down, where the combination has ⌘: a Russian or Greek layout
///   has its Latin letters only then, and Dvorak – QWERTY ⌘ moves them. Else the one that types it (LayoutKeys' table).
/// - **Shift and Option** are added where the layout needs them for the character: "?" is ⇧ß on a German keyboard, "[" is ⌥5.
///   Never for a digit: a combination with 4 is the 4 key's, though a French keyboard types "'" with it, and ⇧⌘4 would be
///   another combination than ⌘4.
/// - **macOS's own two** (`macOS`): the next window (⌘`) and Look Up (⌃⌘D) are no menu's but macOS's own shortcuts, which it
///   knows by the key's place and which a person can change, so the one set on this Mac is pressed.
/// - **A character no key of the layout has** (a dead key's accent) is the key in the US place, as every device sent it before.
///   So is one whose Shift would make it a screenshot: "+" is ⇧4 on a Turkish keyboard, and ⇧⌘4 is macOS's.
///
/// Pure (Foundation, StreamProtocol's KeyCombination, LayoutKeys, KeyStrokes, HotKey). Tests/checks/combination-keys.
package enum CombinationKeys {
    /// A keyboard layout, as far as a combination asks.
    package struct Layout: Equatable, Sendable {
        /// What types each character, Option's among them (LayoutKeys.table).
        package var typed: [Character: LayoutKeys.Press]
        /// The key that has a character while ⌘ is down and nothing else.
        package var command: [Character: UInt16]

        package init(typed: [Character: LayoutKeys.Press] = [:], command: [Character: UInt16] = [:]) {
            self.typed = typed
            self.command = command
        }

        /// From the layout's own translations: `translate(key, shift, option, command)`, nil for a dead key.
        package init(translate: (_ key: UInt16, _ shift: Bool, _ option: Bool, _ command: Bool) -> String?) {
            typed = LayoutKeys.table { translate($0, $1, $2, false) }
            command = LayoutKeys.table { $1 || $2 ? nil : translate($0, false, false, true) }.mapValues(\.virtualKey)
        }
    }

    /// macOS's own shortcuts that a device's key stands for, by their number in its table, as a US Mac comes with them.
    package static let macOS: [Int: (character: Character, modifiers: UInt64)] = [
        27: ("`", KeyStrokes.command),                              // Move focus to next window
        70: ("d", KeyStrokes.control | KeyStrokes.command),         // Look up in Dictionary
    ]

    package enum Press: Equatable, Sendable {
        /// One of macOS's own, by the key and the flags it has on this Mac now.
        case macOS(keyCode: UInt16, flags: UInt64)
        /// A key, by the usage a device would name it with, and everything held with it.
        case key(usage: UInt16, modifiers: UInt64)
    }

    /// `modifiers`: the device's, Caps Lock and anything else but the four left out. Nil: no key of this Mac, nor of a US one.
    package static func press(_ character: Character, modifiers said: UInt64, layout: Layout, hotKeys: [Int: HotKey] = [:]) -> Press? {
        let modifiers = said & four
        if let own = macOS.first(where: { $0.value.character == character && $0.value.modifiers == modifiers })?.key,
           let key = hotKeys[own], key.enabled, key.keyCode != HotKey.unbound {
            return .macOS(keyCode: key.keyCode, flags: key.modifiers & GestureChords.deviceIndependentBits)
        }
        if let found = find(character, command: modifiers & KeyStrokes.command != 0, in: layout), let usage = usages[found.virtualKey] {
            let digit = character.isASCII && character.isNumber
            let all = modifiers | (found.shift && !digit ? KeyStrokes.shift : 0) | (found.option ? KeyStrokes.option : 0)
            if digit || all & ~KeyStrokes.control != KeyStrokes.shift | KeyStrokes.command || !screenshots.contains(found.virtualKey) {
                return .key(usage: usage, modifiers: all)
            }
        }
        return KeyCombination.usKey(character).map { .key(usage: $0.usage, modifiers: modifiers | ($0.shift ? KeyStrokes.shift : 0)) }
    }

    private static func find(_ character: Character, command: Bool, in layout: Layout) -> LayoutKeys.Press? {
        let typed = layout.typed[character]
        guard command else { return typed ?? layout.command[character].map { LayoutKeys.Press(virtualKey: $0) } }
        if let key = layout.command[character] { return LayoutKeys.Press(virtualKey: key) }
        // Typed with Shift: on the key that has, while ⌘ is down, what that key types without it.
        if let typed, typed.shift, !typed.option,
           let plain = layout.typed.first(where: { $0.value == LayoutKeys.Press(virtualKey: typed.virtualKey) })?.key,
           let key = layout.command[plain] { return LayoutKeys.Press(virtualKey: key, shift: true) }
        return typed
    }

    /// The keys of ⇧⌘3 to ⇧⌘6, by their place, as macOS knows them.
    private static let screenshots: Set<UInt16> = [20, 21, 23, 22]

    /// Shift, control, option and command.
    private static let four = KeyStrokes.shift | KeyStrokes.control | KeyStrokes.option | KeyStrokes.command

    /// The usage of each Mac key that types a character (KeyStrokes.virtualKeys the other way round; \ and Non-US # are one key).
    private static let usages: [UInt16: UInt16] = Dictionary(
        KeyStrokes.virtualKeys.filter { KeyStrokes.modifierKeys[$0.key] == nil }.map { ($0.value, $0.key) }, uniquingKeysWith: min)

    /// The keys of one press in the order a keyboard sends them, for KeyStrokes: each modifier's own down, the key down and up,
    /// the modifiers' up in reverse, each with what is held once it went (the device's KeyChord.press).
    package static func strokes(usage: UInt16, modifiers: UInt64) -> [(usage: UInt16, down: Bool, modifiers: UInt64)] {
        let own: [(usage: UInt16, flag: UInt64)] = [(0xE0, KeyStrokes.control), (0xE1, KeyStrokes.shift), (0xE2, KeyStrokes.option), (0xE3, KeyStrokes.command)]
            .filter { modifiers & $0.flag != 0 }
        var out: [(usage: UInt16, down: Bool, modifiers: UInt64)] = [], held: UInt64 = 0
        for key in own { held |= key.flag; out.append((key.usage, true, held)) }
        out += [(usage, true, held), (usage, false, held)]
        for key in own.reversed() { held &= ~key.flag; out.append((key.usage, false, held)) }
        return out
    }
}
