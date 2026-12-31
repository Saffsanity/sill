import Foundation
import StreamProtocol

// The key row's modifiers and what is typed (Noah, 2026-12-22, his iPhone Duo: "holding shift button until it shows
// locked, letters were still lowercase. Only when the iOS keyboard became uppercase did any letters show as
// uppercase"). The rule: a modifier latched on the row applies to the next key that goes to the Mac, a locked one to
// every key while it is locked, whatever made the key: the row, the software keyboard, a hardware one, dictation or
// an input method. The whole table: docs/steps/2026-12-22-typing-bugs.md.
//
// Pure: Foundation, StreamProtocol and KeyChords.swift, checked in Tests/checks/row-typing.

/// The USB HID usages the portrait key row sends, plus the small character table a latched
/// ⌘/⌃/⌥ needs: those combinations never reach the software keyboard as text.
enum HIDKey {
    static let escape: UInt16 = 0x29
    static let tab: UInt16 = 0x2B
    static let deleteBackward: UInt16 = 0x2A
    static let rightArrow: UInt16 = 0x4F
    static let leftArrow: UInt16 = 0x50
    static let downArrow: UInt16 = 0x51
    static let upArrow: UInt16 = 0x52

    /// US-layout character → HID usage. Shortcuts are named by the unshifted key (⌘⇧S is the S
    /// key with two modifiers), so the character is lowercased first. Returns nil for anything
    /// outside the table — accented letters, emoji, IME output — which stays on the text path.
    static func usage(for character: Character) -> UInt16? {
        let lowered = character.lowercased()
        guard lowered.count == 1, let ascii = lowered.first?.asciiValue else { return nil }
        switch ascii {
        case 0x61...0x7A: return 0x04 + UInt16(ascii - 0x61)   // a–z
        case 0x31...0x39: return 0x1E + UInt16(ascii - 0x31)   // 1–9
        case 0x30: return 0x27                                  // 0
        case 0x20: return 0x2C                                  // space
        case 0x0A, 0x0D: return 0x28                            // return
        case 0x09: return tab
        case 0x08: return deleteBackward
        case 0x2D: return 0x2D                                  // -
        case 0x3D: return 0x2E                                  // =
        case 0x5B: return 0x2F                                  // [
        case 0x5D: return 0x30                                  // ]
        case 0x5C: return 0x31                                  // \
        case 0x3B: return 0x33                                  // ;
        case 0x27: return 0x34                                  // '
        case 0x60: return 0x35                                  // `
        case 0x2C: return 0x36                                  // ,
        case 0x2E: return 0x37                                  // .
        case 0x2F: return 0x38                                  // /
        default: return nil
        }
    }
}

enum RowTyping {
    /// The characters a US keyboard types with Shift held, by the key's own character.
    static let shifted = KeyCombination.usShifted

    /// The key, and the modifiers it carries, that one character typed on the device goes to the Mac as while `row`
    /// is latched on the key row; nil: it goes as text. With ⌘, ⌃ or ⌥ every character a US keyboard has is its key,
    /// one typed with Shift with Shift too (⌘+, ⌘?). With Shift alone a digit, a mark or a space is its key with
    /// Shift, so the Mac's layout says what it types (1 is "!"); a letter is text (`Capitals`), right on every
    /// layout; a mark typed with Shift already (!) is itself; a Return and a Tab are the input view's
    /// (`SoftNewlines.takesLatchedShift`).
    static func chord(for text: String, row: KeyModifiers) -> (usage: UInt16, modifiers: KeyModifiers)? {
        guard text.count == 1, let character = text.first else { return nil }
        if !row.isDisjoint(with: .shortcutMakers) {
            if let usage = HIDKey.usage(for: character) { return (usage, row) }
            guard let key = shifted[character], let usage = HIDKey.usage(for: key) else { return nil }
            return (usage, row.union(.shift))
        }
        guard row.contains(.shift), !character.isLetter, !character.isNewline, character != "\t", character != "\u{8}",
              let usage = HIDKey.usage(for: character) else { return nil }
        return (usage, row)
    }

    /// The events of `chord`, as they go to the Mac: with ⌘, ⌃ or ⌥ by the character itself, so the Mac presses the key its
    /// own layout has it on (KeyChord.combination).
    /// A character of another alphabet with one of them is `ofItsKey`; `language`: the keyboard it was typed on ("ru-RU").
    static func events(for text: String, row: KeyModifiers, language: String? = nil) -> [InputEvent]? {
        guard let chord = chord(for: text, row: row), let character = text.first else { return ofItsKey(text, row: row, language: language) }
        return KeyChord.combination(typed: character, with: row) ?? KeyChord.press(chord.usage, with: chord.modifiers)
    }

    /// The letters that a Mac's own keyboard types on the keys of A to Z, by the keyboard's language: the key that types с on a
    /// Russian keyboard is ⌘C's, as macOS has it. As macOS 27.3's own layouts have them (Russian, Greek, Hebrew, Arabic;
    /// Tests/checks/combination-keys compares them); a space where the key types a mark.
    static let onLatinKeys: [String: String] = [
        "ru": "фисвуапршолдьтщзйкыегмцчня",
        "el": "αβψδεφγηιξκλμνοπ ρστθωςχυζ",
        "he": "שנבגקכעיןחלךצמםפ רדאוה סטז",
        "ar": "شزذيثبلاهتنمورخحضقسفعدصطغظ",
    ]

    /// With ⌘, ⌃ or ⌥ on the row a character of another alphabet is the shortcut of its key, never text, which would type over
    /// what is selected: ⌘ and с is Copy. By the Latin letter on that key (`onLatinKeys`), which every Mac takes; one that is
    /// not in the table by itself, so a Mac whose own layout has it presses its key and any other presses nothing. Nil, so as text as
    /// ever, for the rest: a word, é, an emoji, what an input method writes.
    private static func ofItsKey(_ text: String, row: KeyModifiers, language: String?) -> [InputEvent]? {
        guard !row.isDisjoint(with: .shortcutMakers), text.count == 1, let small = KeyCombination.read(text),
              let scalar = small.unicodeScalars.first, otherAlphabets.contains(scalar.value) else { return nil }
        let letters = language.flatMap { onLatinKeys[String($0.prefix { $0 != "-" && $0 != "_" })] } ?? ""
        if let place = letters.unicodeScalars.firstIndex(of: scalar),
           let latin = UnicodeScalar(0x61 + letters.unicodeScalars.distance(from: letters.startIndex, to: place)) {
            return KeyChord.combination(typed: Character(latin), with: row)
        }
        return [.combination(character: String(small), modifiers: row.rawValue)]
    }

    /// Greek, Cyrillic, Armenian, Hebrew, Arabic, the scripts of India, Thai, Burmese and Georgian: all between Latin's
    /// accents and Korean's letters.
    private static let otherAlphabets: Range<UInt32> = 0x370..<0x1100

    /// What the row's shift makes of text that goes as text.
    enum Capitals: Equatable {
        /// No shift on the row: as typed.
        case asTyped
        /// Latched for one use: the first character that is no space.
        case first
        /// Locked: every letter.
        case all

        /// `text` as the Mac is typed it, for an input mode of `language` ("tr-TR": i is İ there); a `first` is
        /// spent by it. Always as many characters as `text`, as the backspaces over it are counted there: a letter
        /// whose capital is two (ß) stays.
        mutating func taken(by text: String, language: String?) -> String {
            switch self {
            case .asTyped: return text
            case .all: return String(text.map { Self.capital($0, language: language) })
            case .first:
                guard let at = text.firstIndex(where: { !$0.isWhitespace }) else { return text }
                self = .asTyped
                return String(text[..<at]) + String(Self.capital(text[at], language: language)) + String(text[text.index(after: at)...])
            }
        }

        private static func capital(_ character: Character, language: String?) -> Character {
            let dotted = language.map { $0.hasPrefix("tr") || $0.hasPrefix("az") } ?? false
            let capital = dotted ? String(character).uppercased(with: Locale(identifier: "tr")) : character.uppercased()
            return capital.count == 1 ? Character(capital) : character
        }
    }

    /// What the row's shift makes of text now: `latched` and `locked` as the input view carries them.
    static func capitals(latched: KeyModifiers, locked: KeyModifiers) -> Capitals {
        locked.contains(.shift) ? .all : latched.contains(.shift) ? .first : .asTyped
    }

    /// A hardware keyboard's key going down carries what is latched on the row too (the row's ⌘ and a hardware ←);
    /// a modifier's own key, a key coming up and a key that is the text system's stay as they are.
    static func carrying(_ row: KeyModifiers, _ press: ForwardedKeys.Press) -> ForwardedKeys.Press {
        guard case .send(.key(let usage, true, let modifiers)) = press, KeyModifiers.flag(forKey: usage) == nil else { return press }
        return .send(.key(hidUsage: usage, down: true, modifiers: modifiers | row.rawValue))
    }
}
