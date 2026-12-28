import CoreGraphics
import Foundation
import StreamProtocol

/// Sill's own text fields typed on Laptop Keyboard (Noah, 2026-12-28: "I open that apps button and I go to type in laptop mode, it
/// pulls up the system keyboard instead of using the laptop mode keyboard ... So if laptop mode is enabled and the keyboard is
/// shown, then use the laptop mode keyboard. If the keyboard's not shown but laptop mode is enabled, then show the laptop keyboard.
/// Obviously, if laptop mode is not enabled, everything should work as it usually does").
///
/// - **When.** Exactly where Laptop Keyboard is the keyboard (`LaptopKeyboard.Situation.takesPlace`): its switch on, in the laptop
///   pose or with Use When Open Flat, no hardware keyboard and no touch controller. Anywhere else a field is as it always was.
/// - **What.** A field that gets the cursor brings no keyboard of iOS's. The same keys stand where they stand over the stream, on
///   top of whatever is open, and type into the field. They go as the cursor leaves it, and what the person had is there again: the
///   keyboard shown, or put away.
/// - **Nothing typed there reaches the Mac** (`Route`), and a key the Mac has down still comes up there.
/// - **iOS's keyboard stays one hold away**, as over the stream: a finger held on the Keyboard key brings it for this field alone
///   (emoji, dictation, other languages, a saved password). The keys of Sill's go then, so there are never two. A tap on that key
///   leaves the field.
/// - **Digits** (the pairing code): the number row types its digit with shift or without, on every Mac's layout; other keys nothing.
///   **A password**: no key lights up under the finger, nothing can be copied out of it, and a word's jump tells no word's end.
/// - **Swipe to Type is off here**: its words are English words with a space after each, and these fields want names, addresses and
///   codes; its three words would lie over what a search found.
///
/// Pure (Foundation, CoreGraphics, StreamProtocol, KeyChords, LaptopKeyboard and CreaseStrip): Tests/checks/own-field-keys.
/// OwnFieldKeyboard.swift is the glue.
enum OwnField {
    enum Kind: Equatable { case text, digits, secret }

    struct Situation: Equatable {
        /// Laptop Keyboard is the keyboard here (LaptopKeyboard.Situation.takesPlace).
        var takesPlace = false
        /// The field of Sill's own that has the cursor; nil: none.
        var field: Kind?
        /// The person held the Keyboard key in this field.
        var systemAsked = false

        /// A field of Sill's has the cursor where Laptop Keyboard is the keyboard, whichever keyboard types into it.
        var typing: Bool { takesPlace && field != nil }
        /// Laptop Keyboard types into the field, over whatever is open.
        var shows: Bool { typing && !systemAsked }
        /// iOS's keyboard types into it: Laptop Keyboard under it makes way.
        var systemShows: Bool { typing && systemAsked }
        /// Whether a field that gets the cursor now brings iOS's keyboard, as every field does without Laptop Keyboard.
        var bringsSystem: Bool { !takesPlace || systemAsked }
    }

    /// Whether the Apps list opens over the picture, not hanging from the bar over the lower half: there Laptop Keyboard's keys are, or
    /// come as its search field gets the cursor. With the keys put away and no cursor in it, it hangs from the bar as ever.
    static func listOverBend(keys: LaptopKeyboard.Situation, field: Situation) -> Bool { keys.shows || field.typing }

    // MARK: Who gets a key

    /// Where what the stream screen's own Laptop Keyboard makes goes, while a field of Sill's may have the cursor.
    struct Route: Equatable {
        enum To: Equatable { case mac, field, nobody }
        /// The keys the Mac has down by this keyboard.
        private(set) var down: Set<UInt16> = []

        mutating func to(_ event: InputEvent, typing: Bool) -> To {
            guard case .key(let usage, let isDown, _) = event else { return typing ? .field : .mac }
            if isDown {
                guard !typing else { return .field }
                down.insert(usage)
                return .mac
            }
            // Down on the Mac before the field had the cursor: it comes up there, or it would repeat there for good.
            if down.remove(usage) != nil { return .mac }
            return typing ? .field : .nobody
        }
    }

    // MARK: What a key does in a field

    enum Way: Equatable { case back, on }
    enum Unit: Equatable { case letter, word, all }

    enum Edit: Equatable {
        case insert(String)
        case delete(Way, Unit)
        case move(Way, Unit, select: Bool)
        case selectAll, copy, cut, paste, undo, redo
        /// The field's own return.
        case submit
        /// The cursor leaves the field.
        case leave
    }

    /// The keys that go on while they are held, as a Mac repeats them: those that move and delete. A held letter types once.
    static let repeats: Set<UInt16> = [0x2A, 0x4C, 0x4F, 0x50, 0x51, 0x52]
    static let firstRepeat = 0.45
    static let nextRepeat = 0.06

    /// What a key going down does in a field of `kind`; nil for nothing. `modifiers`: as the event says them.
    static func edit(_ usage: UInt16, _ modifiers: KeyModifiers, kind: Kind, legends: LaptopKeyboard.Legends) -> Edit? {
        let shift = modifiers.contains(.shift)
        guard modifiers.isDisjoint(with: .control) else { return nil }
        let command = modifiers.contains(.command), option = modifiers.contains(.option)
        let unit: Unit = command ? .all : option ? (kind == .secret ? .all : .word) : .letter
        switch usage {
        case 0x28: return command || option ? nil : .submit
        case 0x29: return .leave
        case 0x2A: return .delete(.back, unit)
        case 0x4C: return .delete(.on, unit)
        case 0x50: return .move(.back, unit, select: shift)
        case 0x4F: return .move(.on, unit, select: shift)
        // One line: up and home are its start, down and end its end, as in a Mac's own field.
        case 0x52, 0x4A: return .move(.back, .all, select: shift)
        case 0x51, 0x4D: return .move(.on, .all, select: shift)
        default: break
        }
        if command { return option ? nil : shortcut(usage, shift: shift, kind: kind, legends: legends) }
        guard !option else { return nil }
        if kind == .digits { return digit(usage).map(Edit.insert) }
        if usage == 0x2C { return .insert(" ") }
        guard let pair = legends.pair(usage) else { return nil }
        return .insert(shift ? pair.shifted : pair.bare)
    }

    /// The digit on a key of the number row, whatever the layout has beside it.
    static func digit(_ usage: UInt16) -> String? {
        (0x1E...0x27).contains(usage) ? String((usage - 0x1D) % 10) : nil
    }

    /// ⌘ with a letter, by what stands on the key, as a Mac's shortcuts go; by a US keyboard's where the layout has no such letters.
    private static func shortcut(_ usage: UInt16, shift: Bool, kind: Kind, legends: LaptopKeyboard.Legends) -> Edit? {
        let own = legends.pair(usage)?.bare ?? ""
        let latin = own.utf8.count == 1
        switch (latin ? own : KeyLegends.us[usage]?.bare ?? "", shift) {
        case ("a", false): return .selectAll
        case ("c", false): return kind == .secret ? nil : .copy
        case ("x", false): return kind == .secret ? nil : .cut
        case ("v", false): return .paste
        case ("z", false): return .undo
        case ("z", true): return .redo
        default: return nil
        }
    }

    /// Laptop Keyboard's events made a field's edits: a key as it goes down, and again while one that repeats is held.
    struct Typing: Equatable {
        private var held: UInt16?
        private var again: Edit?
        /// When the held key does its work once more; nil: nothing held repeats.
        private(set) var next: Double?

        mutating func took(_ event: InputEvent, kind: Kind, legends: LaptopKeyboard.Legends, at time: Double) -> Edit? {
            switch event {
            case .text(let text): return text.isEmpty ? nil : .insert(text)
            case .key(let usage, true, let modifiers):
                guard KeyModifiers.flag(forKey: usage) == nil else { return nil }
                rest()
                let edit = OwnField.edit(usage, KeyModifiers(rawValue: modifiers), kind: kind, legends: legends)
                if let edit, OwnField.repeats.contains(usage) { (held, again, next) = (usage, edit, time + OwnField.firstRepeat) }
                return edit
            case .key(let usage, false, _):
                if usage == held { rest() }
                return nil
            // A Mac's own keys (brightness, its input source …) are nobody's while a field here has the cursor.
            default: return nil
            }
        }

        mutating func due(at time: Double) -> Edit? {
            guard let at = next, time >= at - 0.001 else { return nil }
            next = max(at, time) + OwnField.nextRepeat
            return again
        }

        mutating func rest() { (held, again, next) = (nil, nil, nil) }
    }

    // MARK: The cursor

    /// The selection as it is made: from where it began to where the cursor is. UIKit says only its two ends.
    struct Caret: Equatable {
        /// In UTF-16, as UIKit counts.
        var from: Int
        var at: Int
        var range: Range<Int> { min(from, at)..<max(from, at) }

        init(from: Int, at: Int) { self.from = from; self.at = at }
        /// `selected`, as the field says it: `last`'s while it is the same, so shift and an arrow go on from the end that moved.
        init(selected: Range<Int>, last: Caret?) {
            if let last, last.range == selected { self = last } else { self.init(from: selected.lowerBound, at: selected.upperBound) }
        }

        func moved(_ way: Way, _ unit: Unit, select: Bool, in text: String) -> Caret {
            // An arrow alone on a selection goes to its end on that side.
            if !select, unit == .letter, !range.isEmpty {
                let end = way == .back ? range.lowerBound : range.upperBound
                return Caret(from: end, at: end)
            }
            let to = OwnField.place(way, unit, from: at, in: text)
            return Caret(from: select ? from : to, at: to)
        }

        /// What a delete takes: the selection, or from the cursor on.
        func deletes(_ way: Way, _ unit: Unit, in text: String) -> Range<Int> {
            range.isEmpty ? Caret(from: at, at: OwnField.place(way, unit, from: at, in: text)).range : range
        }
    }

    /// One letter, word or everything on from `from`, whole characters: an emoji is one, and nothing stops inside it.
    static func place(_ way: Way, _ unit: Unit, from: Int, in text: String) -> Int {
        var stops = [0]
        let letters = Array(text)
        for letter in letters { stops.append(stops[stops.count - 1] + String(letter).utf16.count) }
        guard let end = stops.last, from >= 0, from <= end else { return way == .back ? 0 : stops[stops.count - 1] }
        // Inside a character: from its near side.
        var i = way == .back ? stops.firstIndex { $0 >= from } ?? 0 : stops.lastIndex { $0 <= from } ?? 0
        func word(_ c: Character) -> Bool { c.isLetter || c.isNumber }
        switch (way, unit) {
        case (.back, .all): i = 0
        case (.on, .all): i = letters.count
        case (.back, .letter): i = max(0, i - 1)
        case (.on, .letter): i = min(letters.count, i + 1)
        case (.back, .word):
            while i > 0, !word(letters[i - 1]) { i -= 1 }
            while i > 0, word(letters[i - 1]) { i -= 1 }
        case (.on, .word):
            while i < letters.count, !word(letters[i]) { i += 1 }
            while i < letters.count, word(letters[i]) { i += 1 }
        }
        return stops[i]
    }

    // MARK: Where it stands

    /// Where the keys are over a field, in the window: where they are over the stream, so nothing jumps as a field gets the cursor.
    struct Place: Equatable {
        /// The board's own (LaptopKeyboard.Board).
        let keys: CGRect
        /// All that is the keyboard's: black under and around the keys. With the Apps list, which lies over the picture, the keys'
        /// alone, so the trackpad under them stays in view; else down to the foot of the screen, over what is open there.
        let ground: CGRect
        /// A key's height: larger on an iPad (LaptopKeyboard.keyHeight).
        let keyHeight: CGFloat

        /// `screen`: the screen of Sill's, in the window; `fold`: its band across it, in the screen's own space, or where an iPad's
        /// would be (LaptopScreen.place); `below`: from the keys to the trackpad and under it; `strip`: Controls in the Crease is on
        /// (the stream's), and the keys begin under it, moved as it is for a try (CreaseStrip.Trial).
        init(screen: CGRect, fold: CGRect, sides: CGFloat, below: CGFloat, strip: Bool, trial: CreaseStrip.Trial = .init(), keysOnly: Bool) {
            let edge = min(screen.height, max(0, fold.maxY.rounded(.up)))
            let under = CreaseStrip.Place(line: fold.midY, width: screen.width, sides: sides, pictureFoot: 0, trial: trial).keysTop
            let top = strip ? under : edge + LaptopKeyboard.top
            let start = strip ? under - CreaseStrip.toKeys / 2 : edge
            let across = max(0, screen.width - 2 * sides)
            keyHeight = LaptopKeyboard.keyHeight(width: across, room: screen.height - top - below)
            keys = CGRect(x: screen.minX + sides, y: screen.minY + top, width: across, height: LaptopKeyboard.height(keys: keyHeight))
            let foot = keysOnly ? keys.maxY + Self.under : max(keys.maxY + Self.under, screen.maxY)
            ground = CGRect(x: screen.minX, y: screen.minY + start, width: screen.width, height: foot - screen.minY - start)
        }
        /// Under the keys, half way to the trackpad.
        static let under: CGFloat = 5
    }

    /// Between a field, or the box it is in, and the keys.
    static let gap: CGFloat = 12
    /// How far up something from `top` to `foot` goes to be clear of keys that begin at `keys`, and never past `least`: a name's box
    /// in the middle of the screen, a row far down a list. All in the window.
    static func lift(top: CGFloat, foot: CGFloat, keys: CGFloat, least: CGFloat) -> CGFloat {
        max(0, min(foot + gap - keys, top - least))
    }
}
