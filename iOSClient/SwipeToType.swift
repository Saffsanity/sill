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
/// - **A wrong word**: the three likeliest show over the keys for a moment (`SwipeShelf`); a tap swaps the word. One delete takes
///   it back, also once they are gone. They have no room of their own (`Place`): the keys and the trackpad are where they were
///   and as large as they were with the switch off (Noah, 2026-12-27: "making trackpad smaller").
/// - **When nothing comes of a finger** the Mac's log says why, once a cause (`SwipeWhy`, `SwipeDiary`).
///
/// Pure: Foundation, CoreGraphics and StreamProtocol, checked in Tests/checks/swipe-typing. SwipeToTypeView.swift is its glue.
enum SwipeToType {
    /// This device's own, under Laptop Keyboard in Settings, never sent.
    static let switchKey = "Sill.swipeToType"
    static let defaultOn = false

    /// Where the three words show, while there are any, in the stream screen's space. Nothing gives way for them.
    struct Place: Equatable {
        static let height: CGFloat = 30
        /// Off the foot of the picture's pane, and what a finger may miss them by upward.
        static let lift: CGFloat = 4
        static let miss: CGFloat = 7
        /// As they are drawn, and all that hears a finger: none of it reaches the picture.
        let row: CGRect
        let touch: CGRect
        /// How much lower than the row's middle the words are.
        let low: CGFloat

        /// In the place of the strip of controls in the crease, whose icons are away meanwhile; `low`: as they are, off the bend.
        init(strip: CGRect, touch: CGRect, low: CGFloat) {
            row = strip
            self.touch = touch
            self.low = low
        }
        /// With no strip: over the lower edge of the picture, just above the keys. `pictureFoot`: the pane's edge; `keys`: where
        /// the keys begin to hear fingers, the fold's lower edge.
        init(width: CGFloat, sides: CGFloat, pictureFoot: CGFloat, keys: CGFloat) {
            row = CGRect(x: sides, y: pictureFoot - Self.lift - Self.height, width: max(0, width - 2 * sides), height: Self.height)
            touch = CGRect(x: 0, y: row.minY - Self.miss, width: width, height: max(row.maxY, keys) - row.minY + Self.miss)
            low = 0
        }
    }

    /// Whether the Mac is asked about its text fields for this, with Keyboard for Text Fields off too: only while Laptop Keyboard
    /// is the keyboard here, so no Mac looks for a folded-away one.
    static func asks(switchOn: Bool, laptopKeyboard: Bool) -> Bool { switchOn && laptopKeyboard }

    /// Why no finger may swipe now, nil when one may. `field`: the Mac's last word; `words`: there is a list.
    static func refusal(switchOn: Bool, field: TextFocus, words: Bool) -> SwipeWhy? {
        if !switchOn { return .off }
        if field.secure { return .password }
        if !field.editable { return .noField }
        return words ? nil : .noWords
    }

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
        static let title = String(localized: "Swipe to Type")
        static let badge = String(localized: "Experimental")
        /// An iPad's own keyboard takes no swipe at its full size, so nothing there is said to be the same.
        static func footnote(iPad: Bool) -> String {
            iPad ? String(localized: "Swipe across the keys to type a whole word. It’s English only for now, and it works in text fields but never in passwords. Not the word you wanted? Tap another one above the keys, or press delete once to take it back.")
                : String(localized: "Swipe across the keys to type a whole word, the same way you can on the iOS keyboard. It’s English only for now, and it works in text fields but never in passwords. Not the word you wanted? Tap another one above the keys, or press delete once to take it back.")
        }
        static let gettingReady = String(localized: "Getting the words ready. This takes a few seconds.")
        static func usable(percent: Int) -> String {
            // As a word of its own, by the language's rules: in the key a bare % before a letter would be read as a format.
            let share = (Double(percent) / 100).formatted(.percent.precision(.fractionLength(0)))
            return String(localized: "You can swipe now. The word list is \(share) done, so less common words may still be missing.")
        }
        /// Where the three words would be, after a swipe before there are any.
        static let waiting = String(localized: "Still getting the words ready")
        static let ready = String(localized: "The word list is ready.")
        static func noEnglish(iPad: Bool) -> String {
            iPad ? String(localized: "This iPad has no English dictionary yet, so there are no words to swipe.")
                : String(localized: "This iPhone has no English dictionary yet, so there are no words to swipe.")
        }
        /// A Debug build's alone.
        static let recorded = "This test build saves the shape of your swipes on this device so they can be measured. Nothing gets sent anywhere."
        static func olderMac(mac: String) -> String { String(localized: "Update Sill on \(mac) to use this.") }
        /// VoiceOver's.
        static func choice(_ word: String, chosen: Bool) -> String { chosen ? String(localized: "\(word), typed") : String(localized: "\(word) instead") }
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
        /// Word Suggestions': what this device typed up to the cursor, for a Mac that looks there first, and what goes where it finds
        /// something else (TapSuggestions.looked).
        var stands = "", otherwise = ""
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

/// The three words as they show: from the lift of the finger that swiped, for `stays` seconds or until the next key, a click or
/// another field. While the next finger may be swiping they stay as they are and hear nothing, so that swiping word after word
/// does not flash what is under them. What one delete or a tap may still do is SwipeTyping's.
struct SwipeShelf: Equatable {
    static let stays = 6.0
    private(set) var words: [String] = []
    private(set) var chosen = 0
    /// A tap on one swaps the word.
    private(set) var live = false
    /// No words, but that they are still being got ready: a finger swiped before there were any.
    private(set) var waiting = false
    /// When they go by themselves.
    private(set) var until: Double?
    private var last = SwipeTyping()
    var shows: Bool { waiting || !words.isEmpty }

    /// `typing`: what may become of the last word; `swiping`: a finger is on its way that may be a word; `news`: what just
    /// happened; `complete`: every word there will be is there.
    mutating func follow(_ typing: SwipeTyping, swiping: Bool, news: [SwipeNews] = [], complete: Bool = true, at time: Double) {
        if news.contains(.landed) { waiting = false }
        if typing.choices.isEmpty {
            live = false
            if !swiping { words = [] }
            if news.contains(.nothing(.noWords)) || !complete && news.contains(.nothing(.noMatch)) {
                (words, waiting, until) = ([], true, time + Self.stays / 2)
            } else if !waiting { until = nil }
        } else if typing != last {
            (words, chosen, live, waiting, until) = (typing.choices, typing.chosen, true, false, time + Self.stays)
        }
        last = typing
    }
    /// The time has come.
    mutating func due(at time: Double) {
        guard let until, time >= until else { return }
        (words, live, waiting, self.until) = ([], false, false, nil)
    }
}

/// Why no word came of a finger, each a place where a swipe can end in nothing.
enum SwipeWhy: String, CaseIterable {
    /// The switch: never said.
    case off
    case noWords, noField, password, noLetters, notALetter, chord, twoFingers, rested, leftKeys, oneLetter, tooLong, taken, cursorMoved, keysGone, noMatch

    var words: String {
        switch self {
        case .off: return "it is off"
        case .noWords: return "the word list is not ready"
        case .noField: return "the Mac says its cursor is in no text field"
        case .password: return "the Mac says its cursor is in a password field"
        case .noLetters: return "the Mac's keyboard layout has not all of a to z"
        case .notALetter: return "it landed on a key that is no letter"
        case .chord: return "ctrl, opt, cmd or fn was on"
        case .twoFingers: return "another finger was on the keys"
        case .rested: return "it stayed on its first key too long"
        case .leftKeys: return "it left the keys downward"
        case .oneLetter: return "it lifted before it came to a second letter"
        case .tooLong: return "its way was too long"
        case .taken: return "iOS took the finger away"
        case .cursorMoved: return "the cursor on the Mac moved meanwhile"
        case .keysGone: return "the keys went away meanwhile"
        case .noMatch: return "no word fits its way"
        }
    }
}

/// What a finger did, for the diary. Never which key or which word.
enum SwipeNews: Equatable {
    case landed, swipes, word
    case nothing(SwipeWhy)
}

/// Swipe to Type's lines for the Mac's log (StreamClient.noteForMac: "client … says: …", a paired Mac's alone), for one showing of
/// the keys: how things stand as they come up, the first of each thing that happens, each cause once, and the counts as they go.
struct SwipeDiary {
    private(set) var open = false
    private var landed = 0, swiped = 0, words = 0
    private var none: [SwipeWhy: Int] = [:]

    static func line(_ what: String) -> String { "Swipe to Type: " + what + "." }

    /// `list`: how many words, nil while there is no list; `missed`: what a finger would touch in the keys' place where it is not the keys.
    mutating func shown(list: Int?, field: TextFocus, missed: [String]) -> String {
        self = SwipeDiary()
        open = true
        return Self.line("the keys are up; " + (list.map { "\($0) words" } ?? "no words yet") + "; the Mac's cursor is in "
                         + (field.secure ? "a password field" : field.editable ? "a text field" : "no text field") + "; "
                         + (missed.isEmpty ? "fingers reach the keys" : "NOT THE KEYS under a finger: " + missed.prefix(2).map { String($0.prefix(40)) }.joined(separator: ", ")))
    }
    mutating func took(_ news: SwipeNews) -> String? {
        guard open else { return nil }
        switch news {
        case .landed:
            landed += 1
            return landed == 1 ? Self.line("a finger landed on the keys") : nil
        case .swipes:
            swiped += 1
            return swiped == 1 ? Self.line("a finger swipes") : nil
        case .word:
            words += 1
            return words == 1 ? Self.line("a word went to the Mac") : nil
        case .nothing(.off): return nil
        case .nothing(let why):
            none[why, default: 0] += 1
            return none[why] == 1 ? Self.line("no word from a finger that left its key: " + why.words) : nil
        }
    }
    /// The keys go.
    mutating func gone() -> String? {
        guard open else { return nil }
        open = false
        let causes = SwipeWhy.allCases.compactMap { why in none[why].map { "\(why.rawValue) \($0)" } }
        return Self.line("the keys are gone; fingers \(landed), swipes \(swiped), words \(words)" + (causes.isEmpty ? "" : "; none: " + causes.joined(separator: ", ")))
    }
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
    /// The fingers on the keys that can swipe no word, and why: said if one leaves its key.
    private var refused: [Int: SwipeWhy] = [:]
    private(set) var news: [SwipeNews] = []
    mutating func takeNews() -> [SwipeNews] {
        defer { news = [] }
        return news
    }

    /// Points, more than any word has: a finger that draws circles swipes nothing.
    static let longest = 4000

    /// A key goes down under a finger: what goes to the Mac before it for the word swiped last, and maybe a swipe's beginning.
    /// `place` on `board`: a finger's; an assistive technology's press has none. `keys` and `latched`: as they are before it.
    /// `refusal`: SwipeToType.refusal.
    mutating func landed(_ touch: Int, on key: LaptopKeyboard.Key, at time: Double, place: CGPoint?, board: LaptopKeyboard.Board?,
                         keys: LaptopKeys, latched: KeyModifiers, legends: LaptopKeyboard.Legends, refusal: SwipeWhy?) -> SwipeTyping.Out {
        news.append(.landed)
        // Another finger: somebody types with two hands.
        if let way { if way.gate.verdict == .swipe { news.append(.nothing(.twoFingers)) } else { refused[way.touch] = .twoFingers } }
        way = nil
        let active = latched.union(keys.held), chord = !active.isDisjoint(with: .shortcutMakers) || keys.functionOn
        let capitals = keys.capitals, shift = active.contains(.shift)
        let out = typing.tapped(Self.kind(key, chord: chord, shift: shift || capitals && Self.isLetter(key, legends), legends: legends))
        guard let place, let board else { return out }
        // Before there are words a finger swipes all the same: its line shows, and as it lifts, why nothing came of it.
        if let refusal, refusal != .noWords {
            refused[touch] = refusal
            return out
        }
        guard case .key(let usage) = key.code, SwipeToType.letter(key, legends) != nil, let pair = legends.pair(usage) else {
            refused[touch] = .notALetter
            return out
        }
        guard let centers = SwipeToType.centers(board, legends) else {
            refused[touch] = .noLetters
            return out
        }
        let alone = keys.pressed.allSatisfy { id in
            if case .modifier(let usage) = LaptopKeyboard.keys[id].code { return LaptopKeyboard.flag(usage) == .shift } else { return false }
        }
        let floor = LaptopKeyboard.keys.first { $0.code == .key(0x2C) }.map { board.frames[$0.id].maxY } ?? LaptopKeyboard.height
        let gate = SwipeGate(cap: board.frames[key.id], letter: true, chord: chord, alone: alone, floor: floor, at: time)
        guard gate.verdict != .never else {
            refused[touch] = chord ? .chord : .twoFingers
            return out
        }
        way = Way(touch: touch, gate: gate,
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
        switch way?.gate.verdict {
        case .swipe? where at.gate.verdict != .swipe: news.append(.swipes)
        case .never?:
            // Held, it says so only if it leaves its key after all.
            if place.y > at.gate.floor { news.append(.nothing(.leftKeys)) } else { refused[touch] = .rested }
            way = nil
        default: break
        }
        if at.points.count >= Self.longest, way != nil {
            news.append(.nothing(.tooLong))
            way = nil
        }
    }

    /// The finger left its key: if it can swipe no word, why.
    mutating func slid(_ touch: Int) {
        if let why = refused.removeValue(forKey: touch) { news.append(.nothing(why)) }
    }

    /// The finger lifted off the keys, having left its first one: its word, if it swiped one and one may be swiped still (`refusal`).
    mutating func lifted(_ touch: Int, at place: CGPoint, time: Double, words: SwipeWords?, refusal: SwipeWhy?) -> SwipeTyping.Out {
        moved(touch, to: place, at: time)
        defer { left(touch) }
        guard follows(touch) else { return SwipeTyping.Out() }
        guard let way = swiping(touch) else {
            news.append(.nothing(.oneLetter))
            return SwipeTyping.Out()
        }
        guard refusal == nil, let words else {
            news.append(.nothing(refusal ?? .noWords))
            return SwipeTyping.Out()
        }
        let matcher = SwipeMatcher(centers: way.centers, pitch: SwipeToType.pitch(way.board))
        // Two more than show: "may" and "May" are one word after a capital.
        let guesses = matcher.match(way.points, in: words, count: SwipeTyping.most + 2).map { words.word($0.word) }
        news.append(guesses.isEmpty ? .nothing(.noMatch) : .word)
        return typing.swiped(guesses, typed: way.typed, capitals: way.capitals)
    }
    /// The finger is gone, whatever became of it.
    mutating func left(_ touch: Int) {
        refused[touch] = nil
        if way?.touch == touch { way = nil }
    }
    /// iOS took it.
    mutating func taken(_ touch: Int) {
        if swiping(touch) != nil { news.append(.nothing(.taken)) }
        left(touch)
    }
    /// The cursor may be anywhere on the Mac, or the keyboard goes (`keysGone`).
    mutating func settled(_ why: SwipeWhy = .cursorMoved) {
        if let way, swiping(way.touch) != nil { news.append(.nothing(why)) }
        way = nil
        typing.settled()
    }

    /// What is drawn under the finger: its way, once it swipes.
    var trace: [CGPoint] { way.flatMap { swiping($0.touch) }?.points ?? [] }
}
