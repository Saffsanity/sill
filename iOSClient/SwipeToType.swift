import CoreGraphics
import Foundation
import StreamProtocol

/// Swipe to Type (Noah, 2026-12-27: "it would be really nice if you could swipe across this keyboard to type the same way that
/// you can on the iOS keyboard"): a finger that goes from letter to letter over Laptop Keyboard types the word. A trial.
///
/// - **Where.** On Laptop Keyboard alone, with its switch on, and only while the Mac says that its cursor stands in a text
///   field that is no password's (kind 64, TextFocus): in a game or a password a stray word would be a row of keys.
/// - **A tap is a tap.** The first letter goes to the Mac as the finger lands, as every key does; waiting to see whether a finger
///   will swipe would make all typing late. The word goes on from that letter, or takes it back where the finger landed one off.
/// - **What is no swipe** (SwipeGate): one from another key than a letter, with ctrl, opt, cmd or fn, with another finger on the
///   keys, one that rests on its key first, and one that leaves the keys for the trackpad. Then the letter stays, as without this.
/// - **A wrong word**: the three likeliest stand over the keys until the next key; a tap swaps the word. One delete takes it back.
///
/// Pure: Foundation, CoreGraphics and StreamProtocol, checked in Tests/checks/swipe-typing. SwipeToTypeView.swift is its glue.
enum SwipeToType {
    /// This device's own, under Laptop Keyboard in Settings, never sent.
    static let switchKey = "Sill.swipeToType"
    static let defaultOn = false

    /// The three words' row over the keys, and what is free under it. It keeps its place while the switch is on, so the keys
    /// never move under a hand; the trackpad gives the room.
    static let rowHeight: CGFloat = 30
    static let rowGap: CGFloat = 7
    static let room = rowHeight + rowGap

    /// Whether the Mac is asked about its text fields for this, with Keyboard for Text Fields off too: only while Laptop Keyboard
    /// is the keyboard here, so no Mac looks for a folded-away one.
    static func asks(switchOn: Bool, laptopKeyboard: Bool) -> Bool { switchOn && laptopKeyboard }

    /// Whether a finger may swipe now. `field`: the Mac's last word.
    static func allowed(switchOn: Bool, field: TextFocus) -> Bool { switchOn && field.editable && !field.secure }

    /// Where the letters a to z stand on `board`, by what the Mac's layout types; nil where one of them is on no key (a Russian
    /// or a Greek layout): no English word can be swiped there.
    static func centers(_ board: LaptopKeyboard.Board, _ legends: LaptopKeyboard.Legends) -> [CGPoint]? {
        var places: [String: CGPoint] = [:]
        for key in LaptopKeyboard.keys {
            guard case .key(let usage) = key.code, let bare = legends.pair(usage)?.bare, places[bare] == nil else { continue }
            places[bare] = CGPoint(x: board.frames[key.id].midX, y: board.frames[key.id].midY)
        }
        let all = "abcdefghijklmnopqrstuvwxyz".compactMap { places[String($0)] }
        return all.count == 26 ? all : nil
    }
    /// From one letter's middle to the next on `board`.
    static func pitch(_ board: LaptopKeyboard.Board) -> CGFloat { (board.width + LaptopKeyboard.gap) / LaptopKeyboard.units }

    /// The letter a key types bare, a to z; nil for every other key.
    static func letter(_ key: LaptopKeyboard.Key, _ legends: LaptopKeyboard.Legends) -> String? {
        guard case .key(let usage) = key.code, let bare = legends.pair(usage)?.bare, bare.utf8.count == 1,
              let c = bare.utf8.first, (0x61...0x7A).contains(c) else { return nil }
        return bare
    }

    enum Copy {
        static let title = "Swipe to Type"
        static let badge = "Experimental"
        static let footnote = "Swipe across the keys to type a whole word, the same way you can on the iOS keyboard. It’s English only for now, and it works in text fields but never in passwords. Not the word you wanted? Tap another one above the keys, or press delete once to take it back."
        static let gettingReady = "Getting the word list ready. This takes a few minutes the first time."
        static let noEnglish = "This iPhone has no English dictionary yet, so there are no words to swipe."
        /// A Debug build's alone.
        static let recorded = "This test build saves the shape of your swipes on this iPhone so they can be measured. Nothing gets sent anywhere."
        static func olderMac(mac: String) -> String { "Update Sill on \(mac) to use this." }
        /// VoiceOver's.
        static func choice(_ word: String, chosen: Bool) -> String { chosen ? "\(word), typed" : "\(word) instead" }
    }
}

/// What goes to the Mac for swiped words, and what may still become of the last one. Its space goes with it, so the next word's
/// first letter stands where it belongs at once; a comma or a full stop typed next closes up to the word.
struct SwipeTyping: Equatable {
    /// Backspaces, then text. `key`: the tapped key itself goes to the Mac as ever.
    struct Out: Equatable {
        var back = 0
        var text = ""
        var key = true
        /// As one message: the Mac types a backspace for each U+0008 (TypedText).
        var typed: String { String(repeating: "\u{8}", count: back) + text }
    }
    /// A key as it is tapped after a word.
    enum Key: Equatable {
        /// What it types, shift and capitals counted; "\n" and "\t" for return and tab.
        case types(String)
        case delete
        /// Shift, caps, fn: nothing by itself.
        case modifier
        /// An arrow, escape, a shortcut: the cursor may be anywhere after it.
        case other
    }

    /// The three likeliest for the word swiped last, as they would be typed, best first; none once anything else was typed.
    private(set) var choices: [String] = []
    private(set) var chosen = 0
    var last: String? { choices.isEmpty ? nil : choices[chosen] }

    static let most = 3
    /// What closes up to the word before it.
    static let closes: Set<String> = [".", ",", ";", ":", "!", "?", ")", "]", "'", "\n", "\t"]

    /// A word swiped with a capital first (`typed`, what the landing's key typed, is one) or all in capitals.
    static func cased(_ word: String, typed: String, capitals: Bool) -> String {
        if capitals { return word.uppercased() }
        guard let first = typed.first, first.isUppercase else { return word }
        return word.prefix(1).uppercased() + word.dropFirst()
    }

    /// A swipe ended: `guesses` for it, best first; `typed` went to the Mac as the finger landed. Without a guess nothing
    /// changes there.
    mutating func swiped(_ guesses: [String], typed: String, capitals: Bool) -> Out {
        var words: [String] = []
        for guess in guesses {
            let word = Self.cased(guess, typed: typed, capitals: capitals)
            if !words.contains(word), words.count < Self.most { words.append(word) }
        }
        choices = words
        chosen = 0
        guard let word = last else { return Out() }
        return word.hasPrefix(typed) ? Out(text: word.dropFirst(typed.count) + " ") : Out(back: typed.count, text: word + " ")
    }

    /// Another of the three is tapped.
    mutating func choose(_ place: Int) -> Out {
        guard let old = last, choices.indices.contains(place), place != chosen else { return Out() }
        chosen = place
        let word = choices[place], same = zip(old, word).prefix { $0 == $1 }.count
        return Out(back: old.count - same + 1, text: word.dropFirst(same) + " ")
    }

    /// A key goes down: what goes to the Mac before it, and whether the key itself goes. The space bar's space is there
    /// already; one delete takes the whole word and its space.
    mutating func tapped(_ key: Key) -> Out {
        guard let word = last, key != .modifier else { return Out() }
        settled()
        switch key {
        case .types(" "): return Out(key: false)
        case .types(let s): return Out(back: Self.closes.contains(s) ? 1 : 0)
        case .delete: return Out(back: word.count + 1, key: false)
        case .modifier, .other: return Out()
        }
    }

    /// A click, another field, the keyboard put away: the word is the Mac's from now on.
    mutating func settled() { choices = []; chosen = 0 }
}

/// Laptop Keyboard's fingers as Swipe to Type sees them: the one that may be swiping, its way over the keys, and the word that
/// came of the last one. LaptopTyping asks it beside LaptopKeys, which has the keys themselves.
struct SwipeSession {
    struct Way {
        let touch: Int
        var gate: SwipeGate
        let board: LaptopKeyboard.Board
        let legends: LaptopKeyboard.Legends
        let centers: [CGPoint]
        /// What the landing's key typed on the Mac.
        let typed: String
        let capitals: Bool
        var points: [CGPoint]
        var times: [Double]
    }
    private(set) var way: Way?
    var typing = SwipeTyping()

    /// Points, more than any word has: a finger that draws circles swipes nothing.
    static let longest = 4000

    /// A key goes down under a finger: what goes to the Mac before it for the word swiped last, and maybe a swipe's beginning.
    /// `place` on `board`: a finger's; an assistive technology's press has none. `keys` and `latched`: as they are before it.
    /// `allowed`: SwipeToType.allowed, and there are words.
    mutating func landed(_ touch: Int, on key: LaptopKeyboard.Key, at time: Double, place: CGPoint?, board: LaptopKeyboard.Board?,
                         keys: LaptopKeys, latched: KeyModifiers, legends: LaptopKeyboard.Legends, allowed: Bool) -> SwipeTyping.Out {
        way = nil                                           // another finger: somebody types with two hands
        let active = latched.union(keys.held), chord = !active.isDisjoint(with: .shortcutMakers) || keys.functionOn
        let capitals = keys.capitals, shift = active.contains(.shift)
        let out = typing.tapped(Self.kind(key, chord: chord, shift: shift || capitals && Self.isLetter(key, legends), legends: legends))
        guard allowed, let place, let board, case .key(let usage) = key.code, SwipeToType.letter(key, legends) != nil,
              let pair = legends.pair(usage), let centers = SwipeToType.centers(board, legends) else { return out }
        let alone = keys.pressed.allSatisfy { id in
            if case .modifier(let usage) = LaptopKeyboard.keys[id].code { return LaptopKeyboard.flag(usage) == .shift } else { return false }
        }
        let floor = LaptopKeyboard.keys.first { $0.code == .key(0x2C) }.map { board.frames[$0.id].maxY } ?? LaptopKeyboard.height
        way = Way(touch: touch, gate: SwipeGate(cap: board.frames[key.id], letter: true, chord: chord, alone: alone, floor: floor, at: time),
                  board: board, legends: legends, centers: centers, typed: shift || capitals ? pair.shifted : pair.bare, capitals: capitals,
                  points: [place], times: [time])
        return out
    }

    private static func isLetter(_ key: LaptopKeyboard.Key, _ legends: LaptopKeyboard.Legends) -> Bool {
        if case .key(let usage) = key.code { return legends.isLetter(usage) } else { return false }
    }

    static func kind(_ key: LaptopKeyboard.Key, chord: Bool, shift: Bool, legends: LaptopKeyboard.Legends) -> SwipeTyping.Key {
        switch key.code {
        case .modifier, .capsLock, .fn: return .modifier
        case .keyboard: return .other
        case .key(let usage):
            if chord { return .other }
            switch usage {
            case 0x2A: return .delete
            case 0x2C: return .types(" ")
            case 0x28: return .types("\n")
            case 0x2B: return .types("\t")
            default: return legends.pair(usage).map { .types(shift ? $0.shifted : $0.bare) } ?? .other
            }
        }
    }

    /// Whether `touch` swipes, or may yet.
    func follows(_ touch: Int) -> Bool { way?.touch == touch && way?.gate.verdict != .never }
    /// Its way, once it swipes.
    func swiping(_ touch: Int) -> Way? { way?.touch == touch && way?.gate.verdict == .swipe ? way : nil }

    mutating func moved(_ touch: Int, to place: CGPoint, at time: Double) {
        guard follows(touch), let at = way else { return }
        let over = at.gate.verdict == .notYet && SwipeToType.letter(at.board.key(at: place), at.legends) != nil
        way?.gate.moved(to: place, letter: over, at: time)
        way?.points.append(place)
        way?.times.append(time)
        if at.points.count >= Self.longest || way?.gate.verdict == .never { way = nil }
    }

    /// The finger lifted off the keys: its word, if it swiped one and the cursor still stands in a text field (`allowed`).
    mutating func lifted(_ touch: Int, at place: CGPoint, time: Double, words: SwipeWords, allowed: Bool) -> SwipeTyping.Out {
        moved(touch, to: place, at: time)
        defer { left(touch) }
        guard allowed, let way = swiping(touch) else { return SwipeTyping.Out() }
        let matcher = SwipeMatcher(centers: way.centers, pitch: SwipeToType.pitch(way.board))
        // Two more than show: "may" and "May" are one word after a capital.
        let guesses = matcher.match(way.points, in: words, count: SwipeTyping.most + 2).map { words.word($0.word) }
        return typing.swiped(guesses, typed: way.typed, capitals: way.capitals)
    }
    /// The finger is gone, whatever became of it.
    mutating func left(_ touch: Int) { if way?.touch == touch { way = nil } }
    /// The cursor may be anywhere on the Mac, or the keyboard goes.
    mutating func settled() {
        way = nil
        typing.settled()
    }

    /// What is drawn under the finger: its way, once it swipes.
    var trace: [CGPoint] { way.flatMap { swiping($0.touch) }?.points ?? [] }
}
