import Foundation
#if canImport(StreamProtocol)
import StreamProtocol
#endif

/// Autocorrect and Suggestions (Noah, 2026-12-27; docs/steps/2026-12-27-ios-suggestions.md): iOS's own keyboard suggests
/// words and corrects as in any text field, for a text that stands on the Mac. Off unless turned on; off, nothing here acts.
/// Four things make that harder than in an app of the device's own, and each has its rule:
///
/// - **A correction comes after the word was typed**, so the Mac has it already. What the keyboard changes in one turn goes
///   as one edit (`Turn`), only over what was typed since the Mac's caret last moved (`TextComposition`), and to a Mac that
///   can look (`DictatedBreak.after`) only while the text before its caret still ends with what this device typed.
/// - **Places where it is wrong.** The Mac says the kind of place that has its keyboard (`TextFocus.place`), and the keyboard
///   takes its traits from that (`traits`): no corrections in a terminal, a code editor, a search box or a place the Mac
///   cannot read; in a password field iOS's own password keyboard, and nothing typed is kept.
/// - **The Mac's app corrects too.** Then what stands there is no longer what was typed, and the correction is dropped.
/// - **Capitals.** iOS makes one at the start of a text, and this side's text starts anew at every click, in the middle of
///   a sentence as often as not. So it is told of a text that goes on (`SentenceLead`), but in a field the Mac says is
///   empty: capitals come there and after a sentence typed here, and nowhere else.
///
/// Never with a hardware keyboard: its keys are the Mac's (KeyTyping).
/// Pure: Foundation, StreamProtocol and TextComposition's Output, checked in Tests/checks/system-suggestions.
/// SystemSuggestionsLink and InputOverlayView are the glue.
enum SystemSuggestions {
    /// UserDefaults' key of the switch, this device's own (`-Sill.systemSuggestions 1` turns it on for one run).
    static let key = "Sill.systemSuggestions"
    static let defaultOn = false

    /// The switch as UserDefaults holds it: the pane's Bool, or a launch argument's string.
    static func on(stored: Any?) -> Bool {
        switch stored {
        case let flag as Bool: return flag
        case let text as String: return NSString(string: text).boolValue
        default: return defaultOn
        }
    }

    // MARK: The place

    enum Place: Equatable {
        /// A Mac from before it said the kind of place.
        case unknown
        /// No text field has the Mac's keyboard, or the Mac has not said yet.
        case none
        case text, search, code
        /// The Mac cannot read what stands before its caret there; also a word this device does not know.
        case closed
        case secure

        /// `says`: the Mac's window list says it tells the kind of place. `focus`: its last word.
        static func of(_ focus: TextFocus?, says: Bool) -> Place {
            guard says else { return .unknown }
            guard let focus, focus.editable else { return .none }
            if focus.secure { return .secure }
            switch focus.place {
            case TextPlace.text: return .text
            case TextPlace.search: return .search
            case TextPlace.code: return .code
            default: return .closed
            }
        }
    }

    /// What the keyboard is asked for.
    struct Traits: Equatable {
        /// Suggestions over the keys, and corrections.
        var corrects = false
        /// A capital at a sentence's start.
        var capitals = false
        /// iOS's password keyboard: it learns nothing from what is typed.
        var secure = false

        /// Sill's own keyboard, as with the switch off.
        static let bare = Traits()

        /// Which of a language's keyboards it is, as far as its height goes (DuoPosture.keyboardHintKey): one with the
        /// suggestions over it is taller.
        var height: String { corrects ? "+bar" : secure ? "+secure" : "" }
    }

    static func traits(on: Bool, hardwareKeyboard: Bool, place: Place) -> Traits {
        guard on, !hardwareKeyboard else { return .bare }
        switch place {
        case .text, .unknown: return Traits(corrects: true, capitals: true)
        case .secure: return Traits(secure: true)
        case .none, .search, .code, .closed: return .bare
        }
    }

    /// How long the keyboard on screen keeps the traits it has, in seconds: only where the caret merely left a text field
    /// (from one field to the next, a button pressed between), so the keyboard does not shrink and grow for it.
    static let leaves = 0.6
    static func wait(from now: Traits, to next: Traits, place: Place) -> Double {
        now.corrects && next == .bare && place == .none ? leaves : 0
    }

    /// Whether what the keyboard types in `language` goes through a `Turn`: an alphabet typed as it is. An input method
    /// (Korean's syllables, a Chinese or Japanese one's choice, Vietnamese's tones) revises at each key and has its own way
    /// (TextComposition), as ever.
    static func gathers(_ traits: Traits, language: @autoclosure () -> String?, dictating: @autoclosure () -> Bool) -> Bool {
        guard traits.corrects, !dictating(), let language = language(), !KeyTyping.composesLatin(language) else { return false }
        return ["Latn", "Cyrl", "Grek"].contains(Locale.Language(identifier: language).script?.identifier ?? "")
    }

    /// What to ask of the Mac: the kind of place, while the switch is on and the Mac can say it.
    static func asksPlaces(on: Bool, listTextFocus: Int?) -> Bool { on && TextFocus.hostSaysPlaces(listTextFocus) }
    /// Whether the Mac takes a checked correction.
    static func macChecks(_ dictatedBreaks: Int?) -> Bool { (dictatedBreaks ?? 0) >= DictatedBreak.checkedGeneration }

    /// The words, in Settings › Keyboard and Dictation.
    enum Copy {
        static let title = String(localized: "Autocorrect and Suggestions")
        static func footnote(mac: String, device: String) -> String {
            String(localized: "Your \(device)’s keyboard suggests words and fixes typos when you type on \(mac), just like in your other apps. You’ll see a word change on \(mac) right after you type it, and the keyboard gets a little taller. It stays off for passwords, search boxes, Terminal, and code, and with a keyboard connected.")
        }
        static func olderMac(mac: String) -> String {
            String(localized: "\(mac) has an older Sill that can’t tell where you’re typing, so this is on for passwords, Terminal, and code too. Update Sill on \(mac) to fix that.")
        }
    }
}

// MARK: - One turn's edits as one

extension SystemSuggestions {
    /// What the text system did to what was typed in one turn of the main run loop, as one edit for the Mac. iOS mends a
    /// word by replacing it, or by deleting it letter by letter and typing it again, and types the space that was pressed
    /// after it: all of that is one correction here, from the first letter that differs.
    struct Turn: Equatable {
        /// What leaves for the Mac.
        enum Sent: Equatable {
            case text(String)
            case backspaces(Int)
            /// Unchecked: to a Mac that cannot look, or a backspace past what was typed here, which is the person's own.
            case rewrite(backspaces: Int, text: String)
            /// `DictatedBreak`'s checked correction.
            case checked(after: String, backspaces: Int, text: String, otherwise: String)
            /// The correction does not go; what the person pressed with it does. What was typed is to be forgotten.
            case refused(otherwise: String)
        }

        /// What this device typed since the Mac's caret last moved, as it went there: its last `keep` characters.
        private(set) var onMac: String
        static let keep = 1_000
        private var deleted = 0
        /// The text that came right after the deletion, and what came after that.
        private var mended = ""
        private var typed = ""

        init(onMac: String = "") { self.onMac = String(onMac.suffix(Self.keep)) }

        var isEmpty: Bool { deleted == 0 && mended.isEmpty && typed.isEmpty }

        mutating func take(_ output: TextComposition.Output) {
            switch output {
            case .backspaces(let count):
                for _ in 0..<max(count, 0) {
                    if !typed.isEmpty { typed.removeLast() } else if !mended.isEmpty { mended.removeLast() } else { deleted += 1 }
                }
            case .text(let text):
                if deleted > 0, mended.isEmpty, typed.isEmpty { mended = text } else { typed += text }
            }
        }

        /// The turn is over. `checks`: the Mac takes a checked correction; `allowed`: the place still takes corrections.
        mutating func flush(checks: Bool, allowed: Bool) -> Sent? {
            guard !isEmpty else { return nil }
            defer { deleted = 0; mended = ""; typed = "" }
            let new = mended + typed
            let known = min(deleted, onMac.count)
            let old = String(onMac.suffix(known))
            let before = String(onMac.dropLast(known))
            onMac = String((before + new).suffix(Self.keep))
            guard !new.isEmpty else { return .backspaces(deleted) }     // the person's own
            let same = zip(old, new).prefix { $0 == $1 }.count
            let gone = deleted - same, text = String(new.dropFirst(same))
            guard gone > 0 else { return .text(text) }      // typed, or a word finished
            // The keyboard corrects only what it was told of (TextComposition), all of it typed here.
            guard deleted == known else { return .rewrite(backspaces: gone, text: text) }
            let pressed = (Self.ending(old).isEmpty ? Self.ending(mended) : "") + typed
            guard allowed else { return .refused(otherwise: pressed) }
            guard checks else { return .rewrite(backspaces: gone, text: text) }
            let after = Self.after(before + old, gone)
            guard after.count <= DictatedBreak.maxAfter else { return .refused(otherwise: pressed) }
            return .checked(after: after, backspaces: gone, text: text, otherwise: pressed)
        }

        /// An edit that went another way (a dictated line break, a guarded edit).
        mutating func went(backspaces: Int, text: String) {
            onMac = String((String(onMac.dropLast(min(backspaces, onMac.count))) + text).suffix(Self.keep))
        }

        /// The end of `sent` to compare with the Mac's: the `gone` characters to be deleted, back to the start of their word,
        /// and the character before it.
        static func after(_ sent: String, _ gone: Int) -> String {
            let all = Array(sent)
            var from = max(0, all.count - gone)
            while from > 0, isWord(all[from - 1]), all.count - from < DictatedBreak.maxAfter - 1 { from -= 1 }
            if from > 0 { from -= 1 }
            return String(all[from...])
        }

        /// What `text` ends with after its last letter or digit: a space, a full stop, a Return.
        static func ending(_ text: String) -> String { String(text.reversed().prefix { !isWord($0) }.reversed()) }

        private static func isWord(_ c: Character) -> Bool { c.isLetter || c.isNumber || c == "'" || c == "\u{2019}" }
    }
}

// MARK: - A text that goes on

/// Two characters iOS is told stand before what was typed here, so that it takes the start of this side's text for the
/// middle of a sentence and makes no capital there. Never sent, never deleted, and none while the switch is off. The offsets
/// the text system uses count them; TextComposition's do not.
struct SentenceLead: Equatable {
    static let text = ", "
    var on = false

    var shown: String { on ? Self.text : "" }
    var length: Int { on ? Self.text.utf16.count : 0 }

    /// Whether a text that begins now goes on from another. `empty`: the Mac says nothing is written in the field.
    static func wanted(_ traits: SystemSuggestions.Traits, empty: Bool) -> Bool { traits.capitals && !empty }

    func toSystem(_ range: NSRange) -> NSRange { NSRange(location: range.location + length, length: range.length) }

    /// The range of what was typed that a range of the text system's covers.
    func fromSystem(_ range: NSRange) -> NSRange {
        let from = max(range.location - length, 0), to = max(range.location + range.length - length, 0)
        return NSRange(location: from, length: to - from)
    }

    /// A deletion that lies wholly in these characters: a backspace of the person's past what was typed here.
    func isBackspace(_ range: NSRange, with text: String) -> Bool {
        on && text.isEmpty && range.length > 0 && range.location + range.length <= length
    }

    /// A replacement for a range that starts in these characters, without what it says of them again.
    func own(_ text: String, for range: NSRange) -> String {
        guard range.location < length else { return text }
        let again = String(Self.text.dropFirst(range.location))
        return text.hasPrefix(again) ? String(text.dropFirst(again.count)) : text
    }
}
