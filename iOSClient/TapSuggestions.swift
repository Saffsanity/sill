import CoreGraphics
import Foundation
import StreamProtocol

/// Word Suggestions (Noah, 2026-12-27: "It should only activate when the user is tapping keys without modifiers, as well as is
/// inside of a text field … Otherwise, just show the menu bar"): while letters are tapped on Laptop Keyboard, three words stand
/// where Swipe to Type shows its three. It only offers: nothing typed changes but by a tap on one of them, which puts it in the
/// place of the letters, with a space.
///
/// - **When.** The Mac says that its cursor is in a text field (kind 64, TextFocus), and a letter was just tapped with no ctrl,
///   opt, cmd or fn. Shift and caps are part of writing. A text field is a text field: a password's, a terminal's and a code
///   editor's are no others here (Noah, the same night: "Just treat all text fields as text fields").
/// - **What it knows** (`TapWord`): the letters of the word being tapped, on this device, until the word ends. Nothing else is
///   kept, nothing is stored or logged, and only the keys and the word that was picked go to the Mac.
/// - **Where the cursor is** the Mac does not say, so whatever may have moved it ends the word: a click, a shortcut, an arrow,
///   a window picked, a key held until it repeats.
/// - **The Mac looks first** (`looked`): one that can replaces the letters only where they still stand before its cursor, and
///   takes away what the field put behind them by itself. Where something else stands there nothing is replaced, and the words
///   go at once (`TapSession.refused`). To an older Mac the same goes as backspaces and text, unchecked.
/// - **The controls come back** (`TapShelf`) at once with ctrl, opt, cmd or fn, as the cursor leaves the field, and by the X
///   beside the words, until the next letter; and by themselves when nobody taps for a while.
///
/// Pure: Foundation, CoreGraphics and StreamProtocol with the files of Laptop Keyboard and Swipe to Type, checked in
/// Tests/checks/tap-suggestions. SwipeToTypeView.swift is its glue, as it is Swipe to Type's.
enum TapSuggestions {
    /// This device's own, under Swipe to Type in Settings, never sent.
    static let switchKey = "Sill.tapSuggestions"

    /// `stored`: what UserDefaults has for it, the switch's Bool or a launch argument's string. Never touched, it goes with
    /// Swipe to Type (`swipe`), whose strip and whose words these are.
    static func on(stored: Any?, swipe: Bool) -> Bool {
        switch stored {
        case let flag as Bool: return flag
        case let text as String: return NSString(string: text).boolValue
        default: return swipe
        }
    }

    /// Whether what is tapped now may be looked at. `field`: the Mac's last word.
    static func allows(switchOn: Bool, field: TextFocus) -> Bool { switchOn && field.editable }

    /// Whether the Mac looks at what stands before its cursor before it puts a suggestion there, by its window list's `dictatedBreaks`.
    static func macLooks(_ dictatedBreaks: Int?) -> Bool { (dictatedBreaks ?? 0) >= DictatedBreak.completionGeneration }

    /// `out` as the one checked edit such a Mac makes of it (kind 56); nil for what needs no look, a swiped word's among it. One
    /// character at least is taken back, as the Mac asks of a checked edit: where none has to go, the last one goes and comes again.
    static func looked(_ out: SwipeTyping.Out) -> DictatedBreak? {
        guard let last = out.stands.last else { return nil }
        let edit = DictatedBreak(backspaces: max(out.back, 1), text: (out.back == 0 ? String(last) : "") + out.text, after: out.stands,
                                 otherwise: out.otherwise.isEmpty ? nil : out.otherwise, blind: true)
        return edit.isChecked ? edit : nil
    }

    /// For each letter a to z, those a finger hits in its place, a bit each. `centers`: SwipeToType.centers.
    static func beside(_ centers: [CGPoint], pitch: CGFloat) -> [UInt32] {
        centers.map { a in
            centers.enumerated().reduce(0) { bits, b in
                let far = hypot(a.x - b.element.x, a.y - b.element.y) / pitch
                return far > 0.1 && far <= reach ? bits | 1 << UInt32(b.offset) : bits
            }
        }
    }
    /// In keys, from one middle to the other: the six around a letter.
    static let reach: CGFloat = 1.35

    enum Copy {
        static let title = String(localized: "Word Suggestions")
        static let footnote = String(localized: "Three words show up above the keys while you type in a text field. Tap one to finish your word or fix a typo, and press delete once if you want your own letters back. Nothing changes unless you tap. It’s English only for now.")
        /// While Swipe to Type is off, whose own lines say this otherwise.
        static func usable(percent: Int) -> String { String(localized: "Suggestions work now. The word list is \(percent)% done, so less common words may still be missing.") }
        static func noEnglish(iPad: Bool) -> String {
            iPad ? String(localized: "This iPad has no English dictionary yet, so there are no words to suggest.")
                : String(localized: "This iPhone has no English dictionary yet, so there are no words to suggest.")
        }
        /// VoiceOver's.
        static func suggestion(_ word: String) -> String { String(localized: "\(word), suggestion") }
        static let hide = String(localized: "Hide suggestions")
    }
}

/// The word being tapped, as far as this device can know it.
struct TapWord: Equatable {
    enum State: Equatable {
        /// Its letters so far, exactly as they were typed; none at a word's beginning.
        case word(String)
        /// A suggestion and its space stand where `tapped` was.
        case placed(String, tapped: String)
        /// What stands before the cursor is not known: nothing is suggested until a new word begins.
        case unknown
    }
    /// A key, as it matters here.
    enum Key: Equatable {
        case letter(String)
        /// Any other character.
        case mark(String)
        case space, newline, tab, delete
        /// With ctrl or cmd: a new note, a paste, everything selected.
        case shortcut
        /// Shift, caps: nothing by itself.
        case still
        /// Ctrl, opt, cmd or fn goes down: the controls are wanted, the letters stay.
        case aside
        /// An arrow, escape, a character made with opt.
        case other
    }
    /// What becomes of the words over the keys.
    enum Step: Equatable { case word, between, gone, still }

    private(set) var state = State.word("")
    /// Caps Lock's capitals, as of the last letter.
    private(set) var capitals = false
    /// The space before the word, where this device typed it right after another word: the Mac looks for it too, so a short word's
    /// letters are not taken for the end of a longer one. Not after a mark, where an app may make something else of a space (a list).
    private var lead = ""
    private var last = -Double.infinity
    /// The keys under fingers that a hold repeats on the Mac, and since when.
    private var down: [Int: Double] = [:]

    /// macOS repeats a held key after 0.225 s at the soonest (Settings, Keyboard).
    static let repeats = 0.22
    /// Longer without a tap, and somebody may have been at the Mac meanwhile.
    static let forgets = 30.0
    /// A word may begin right after these.
    static let opens: Set<String> = ["(", "[", "{", "<", "\"", "'", "-", "“", "‘", "¿", "¡"]

    /// The letters to suggest for, if any.
    var letters: String { if case .word(let s) = state { return s } else { return "" } }

    /// What `key` is with `active` held or latched. `switches`: Caps Lock changes the Mac's input source.
    static func kind(_ key: LaptopKeyboard.Key, active: KeyModifiers, fn: Bool, capitals: Bool, switches: Bool = false, legends: LaptopKeyboard.Legends) -> Key {
        switch key.code {
        case .modifier(let usage): return LaptopKeyboard.flag(usage) == .shift ? .still : .aside
        case .fn: return .aside
        case .capsLock: return switches ? .other : .still
        case .keyboard: return .still
        case .key(let usage):
            if (0x4F...0x52).contains(usage) || usage == 0x29 { return .other }
            if !active.isDisjoint(with: [.command, .control]) { return .shortcut }
            if active.contains(.option) || fn { return .other }
            switch usage {
            case 0x2A: return .delete
            case 0x2C: return .space
            case 0x28: return .newline
            case 0x2B: return .tab
            default: break
            }
            guard let pair = legends.pair(usage) else { return .other }
            let text = active.contains(.shift) || capitals && legends.isLetter(usage) ? pair.shifted : pair.bare
            return SwipeToType.letter(key, legends) != nil ? .letter(text) : .mark(text)
        }
    }

    /// A key goes down under the finger `touch`: what goes to the Mac before it or in its place, and what becomes of the words.
    /// `allowed`: TapSuggestions.allows. `swiped`: what Swipe to Type did with the key, for the word swiped last.
    mutating func landed(_ touch: Int, _ key: Key, capitals: Bool, allowed: Bool, swiped: SwipeTyping.Out = .init(), at time: Double) -> (out: SwipeTyping.Out, step: Step) {
        guard allowed else {
            self = TapWord()
            state = .unknown
            return (.init(), .gone)
        }
        if key == .still { return (.init(), .still) }
        if key == .aside { return (.init(), .gone) }
        if time - last > Self.forgets, state != .word("") { state = .unknown }
        last = time
        let (out, step) = took(key, swiped: swiped)
        if case .letter = key { self.capitals = capitals }
        if out.key, swiped.key {
            switch key {
            case .letter, .mark, .delete: down[touch] = time
            default: break
            }
        }
        return (out, step)
    }

    private mutating func took(_ key: Key, swiped: SwipeTyping.Out) -> (SwipeTyping.Out, Step) {
        var out = SwipeTyping.Out()
        // The word put there has its space: what closes up to it takes that away, as after a swiped one.
        if case .placed(let word, let tapped) = state {
            let stands = lead + word + " "
            switch key {
            case .space: (out.key, out.stands, out.otherwise) = (false, stands, " ")
            case .newline, .tab: (out.back, out.stands) = (1, stands)
            case .mark(let s) where SwipeTyping.closes.contains(s):
                (out.back, out.stands) = (1, stands)
                state = s == "'" ? .word(word) : .unknown
            case .delete:
                // Back to the person's own letters.
                let same = Self.same(word, tapped)
                state = .word(tapped)
                return (.init(back: word.count - same + 1, text: String(tapped.dropFirst(same)), key: false, stands: stands, otherwise: "\u{8}"), .word)
            default: (state, lead) = (.word(""), " ")
            }
        }
        switch key {
        case .letter(let s):
            guard case .word(let before) = state else { return (out, .gone) }
            state = .word(before + s)
            return (out, .word)
        case .mark("'") where !letters.isEmpty:
            state = .word(letters + "'")
            return (out, .word)
        case .mark(let s):
            state = Self.opens.contains(s) && swiped.back == 0 && out.back == 0 && state != .unknown ? .word("") : .unknown
            lead = ""
            return (out, .between)
        case .space, .newline, .tab:
            lead = key == .space && (!letters.isEmpty || !out.key) ? " " : ""
            state = .word("")
            return (out, .between)
        case .delete:
            if !swiped.key { (state, lead) = (.word(""), ""); return (out, .gone) }      // the swiped word went whole
            guard !letters.isEmpty else { state = .unknown; return (out, .gone) }
            state = .word(String(letters.dropLast()))
            return (out, letters.isEmpty ? .between : .word)
        case .shortcut:
            moved()
            return (out, .gone)
        case .other, .still, .aside:
            state = .unknown
            return (out, .gone)
        }
    }

    /// The finger left its key: one held so long that the Mac typed it again leaves a word nobody knows.
    mutating func lifted(_ touch: Int, at time: Double) -> Step {
        guard let since = down.removeValue(forKey: touch), time - since >= Self.repeats else { return .still }
        state = .unknown
        return .gone
    }

    /// `word`, a suggestion, is tapped.
    mutating func choose(_ word: String, at time: Double) -> SwipeTyping.Out {
        guard !letters.isEmpty, down.values.allSatisfy({ time - $0 < Self.repeats }) else { return .init() }
        let tapped = letters, same = Self.same(word, tapped)
        state = .placed(word, tapped: tapped)
        last = time
        return .init(back: tapped.count - same, text: word.dropFirst(same) + " ", stands: lead + tapped)
    }
    private static func same(_ a: String, _ b: String) -> Int { zip(a, b).prefix { $0 == $1 }.count }

    /// A swiped word and its space went to the Mac.
    mutating func swiped() { (state, down, lead) = (.word(""), [:], " ") }

    /// The person put the cursor somewhere: a click, another window, a shortcut. What they type next begins a word.
    mutating func moved() { (state, down, lead) = (.word(""), [:], "") }
    /// The Mac says that its cursor is elsewhere now. That word can come late, after the first letters there were tapped: how they
    /// stand to the cursor is not known then.
    mutating func settled() { if letters.isEmpty { moved() } else { state = .unknown } }
    /// The Mac looked, and something else stands before its cursor: what does is not known here.
    mutating func refused() { (state, down) = (.unknown, [:]) }
}

/// The three words as they show. Between two words they stay as they were, faded and deaf, so that the controls do not flash
/// up at every space.
struct TapShelf: Equatable {
    /// After the last letter: long enough to stop, read three words and take one.
    static let reads = 4.0
    /// After a word ended: longer than the gap between two words of somebody who goes on typing.
    static let between = 1.5
    private(set) var words: [String] = []
    /// A tap on one puts it there.
    private(set) var live = false
    /// When the controls come back by themselves.
    private(set) var until: Double?
    var shows: Bool { !words.isEmpty }

    /// `found`: the suggestions, asked for only where there are letters.
    mutating func follow(_ step: TapWord.Step, _ found: () -> [String], at time: Double) {
        switch step {
        case .word:
            let words = found()
            self = words.isEmpty ? TapShelf() : TapShelf(words: words, live: true, until: time + Self.reads)
        case .between: if shows { (live, until) = (false, time + Self.between) }
        case .gone: self = TapShelf()
        case .still: break
        }
    }
    /// The time has come.
    mutating func due(at time: Double) { if let until, time >= until { self = TapShelf() } }
}

/// Word Suggestions at work: the word being tapped and the three words for it, step by step. SwipeDesk asks it beside
/// SwipeSession, which has the swipes, and shows `shelf`.
struct TapSession {
    /// The words for letters as they were typed, in capitals or not (SwipeWords.suggestions); none while there is no list.
    typealias Find = (_ letters: String, _ capitals: Bool) -> [String]
    private(set) var word = TapWord()
    private(set) var shelf = TapShelf()
    /// A letter whose finger may be swiping yet: its suggestions wait until it lifts, so none flash up under a swipe.
    private var waits = false
    /// Something went that the Mac may say no to, and it has not.
    private var asked = false

    /// A key goes down (TapWord.landed). `maySwipe`: its finger may be swiping a word.
    mutating func landed(_ touch: Int, _ key: TapWord.Key, capitals: Bool, allowed: Bool, swiped: SwipeTyping.Out = .init(), maySwipe: Bool,
                         at time: Double, _ find: Find) -> SwipeTyping.Out {
        let mine = word.landed(touch, key, capitals: capitals, allowed: allowed, swiped: swiped, at: time)
        if mine.step == .word, maySwipe { waits = true } else { show(mine.step, at: time, find) }
        // Never both: a word is the last one swiped or the last one suggested.
        guard swiped == SwipeTyping.Out() else { return swiped }
        if !mine.out.stands.isEmpty { asked = true }
        return mine.out
    }
    private mutating func show(_ step: TapWord.Step, at time: Double, _ find: Find) {
        guard step != .still else { return }
        waits = false
        shelf.follow(step, { find(word.letters, word.capitals) }, at: time)
    }
    /// The finger that might have swiped is gone, or can swipe no more.
    mutating func noSwipe(at time: Double, _ find: Find) { if waits { show(.word, at: time, find) } }
    /// It swiped a word.
    mutating func swiped() { word.swiped(); gone() }
    /// The finger left its key, lifted or slid off.
    mutating func lifted(_ touch: Int, at time: Double) { if word.lifted(touch, at: time) == .gone { gone() } }

    /// One of the three is tapped: the only thing that ever changes what was typed.
    mutating func choose(_ place: Int, allowed: Bool, at time: Double) -> SwipeTyping.Out {
        guard allowed, shelf.live, shelf.words.indices.contains(place) else { return .init() }
        let out = word.choose(shelf.words[place], at: time)
        if out == .init() { gone() } else { asked = true; show(.between, at: time) { _, _ in [] } }
        return out
    }
    /// The Mac put nothing there, as something else stands before its cursor: the words go at once, the letters are as they were, and
    /// nothing is suggested until a new word begins. Whether that was about a suggestion, for the hand to feel.
    mutating func refused() -> Bool {
        guard asked else { return false }
        asked = false
        word.refused()
        gone()
        return true
    }
    /// The X: the controls are back, until the next letter is tapped.
    mutating func putAway() { gone() }
    mutating func moved() { word.moved(); gone() }
    mutating func settled() { word.settled(); gone() }
    mutating func due(at time: Double) { shelf.due(at: time) }
    private mutating func gone() { (shelf, waits) = (TapShelf(), false) }
}

extension SwipeWords {
    /// What a slip costs beside how rare a word is, in bits, how much more one in the first letter, which few miss, and each
    /// letter still to come.
    private static let slip = 5.0, start = 3.0, letter = 0.35

    /// The likeliest words for `tapped`, letters and apostrophes as they were typed, best first: it finished, and one slip in it
    /// mended (a key beside the right one, a letter left out, one too many, two swapped). Never what stands there already.
    /// `beside`: TapSuggestions.beside; none, no neighbours.
    func suggestions(for tapped: String, capitals: Bool, beside: [UInt32], count: Int = 3) -> [String] {
        let a = tapped.lowercased().utf8.compactMap { (0x61...0x7A).contains($0) ? UInt8($0 - 0x61) : nil }
        guard let first = a.first, a.count <= 24 else { return [] }
        let loud = capitals || a.count > 1 && tapped == tapped.uppercased()
        var best: [(word: Int, cost: Double)] = [], isWord = false
        /// The words from letter `x` on, each its cost by `match`: what is left to type and the slip's price, nil for no match.
        func look(_ x: Int, _ match: (ArraySlice<UInt8>) -> Double?) {
            for bucket in buckets[(x * 26)..<(x * 26 + 26)] {
                for w in bucket {
                    let rare = Double(rarity[w]) / 4
                    // Two more than show: one may be what stands there, two the same once in capitals.
                    if best.count == count + 2, rare >= best[count + 1].cost { break }       // from common to rare
                    guard let more = match(key(w)) else { continue }
                    let cost = rare + more
                    let at = best.firstIndex { cost < $0.cost } ?? best.count
                    guard at < count + 2 else { continue }
                    best.insert((w, cost), at: at)
                    if best.count > count + 2 { best.removeLast() }
                }
            }
        }
        look(Int(first)) { k in
            guard k.starts(with: a) else { return nil }
            if k.count == a.count { isWord = true }
            return Double(k.count - a.count) * Self.letter
        }
        // Two letters are any word's, and a word that is one was meant.
        if a.count > 2, !isWord {
            var firsts: UInt32 = 1 << UInt32(first) | 1 << UInt32(a[1])
            if beside.count == 26 { firsts |= beside[Int(first)] }
            for x in 0..<26 where firsts & 1 << UInt32(x) != 0 {
                look(x) { k in Self.slipped(a, k, beside).map { Self.slip + (x == Int(first) ? 0 : Self.start) + Double($0) * Self.letter } }
            }
        }
        var out: [String] = []
        for one in best {
            let word = SwipeTyping.cased(self.word(one.word), typed: tapped, capitals: loud)
            if word != tapped, !out.contains(word), out.count < count { out.append(word) }
        }
        return out
    }

    /// How many letters of `k` are left to type after `a` with one slip in it, the slip that leaves the fewest; nil when it takes
    /// none or more than one.
    static func slipped(_ a: [UInt8], _ k: ArraySlice<UInt8>, _ beside: [UInt32]) -> Int? {
        let k0 = k.startIndex, i = zip(a, k).prefix { $0 == $1 }.count
        guard i < a.count else { return nil }
        /// Whether `a` from `x` on is how `k` goes on from `y`.
        func goesOn(_ x: Int, _ y: Int) -> Bool { a.count - x <= k.count - y && a[x...].elementsEqual(k[(k0 + y)..<(k0 + y + a.count - x)]) }
        var left: [Int] = []
        if i < k.count {
            let right = k[k0 + i]
            if i + 1 < a.count, i + 1 < k.count, a[i] == k[k0 + i + 1], a[i + 1] == right, goesOn(i + 2, i + 2) { left.append(k.count - a.count) }
            if beside.count == 26, beside[Int(right)] & 1 << UInt32(a[i]) != 0, goesOn(i + 1, i + 1) { left.append(k.count - a.count) }
            if goesOn(i, i + 1) { left.append(k.count - a.count - 1) }
        }
        // One too many: as the last letter only the one before it again, or every longer word would offer the shorter one in it.
        if goesOn(i + 1, i), i + 1 < a.count || i == k.count && a[i] == k.last { left.append(k.count - a.count + 1) }
        return left.min()
    }
}
