import CoreGraphics
import Foundation

// Word Suggestions on Laptop Keyboard (TapSuggestions): when the three words show, which they are, what a tap on one sends, and
// what forgets the letters. The Mac here is the check's own: a page with a cursor in it, typed on through the keyboard's own
// fingers (LaptopKeys) and beside Swipe to Type's (SwipeSession), as SwipeDesk and LaptopTyping do it. Compiled by ../module.py.

var failures = 0, checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; if failures <= 40 { print("FAIL (line \(line)): \(what())") } }
}
typealias B = LaptopKeyboard
typealias T = TapSuggestions

struct Rng {
    var s: UInt64
    mutating func next() -> UInt64 {
        s &+= 0x9E37_79B9_7F4A_7C15
        var z = s
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9; z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func below(_ n: Int) -> Int { Int(next() % UInt64(n)) }
}

func read(_ path: String) -> String { (try? String(contentsOfFile: path, encoding: .utf8)) ?? "" }
let swipes = "Tests/checks/swipe-typing/"
let counted = SwipeWords.list(read(swipes + "words.txt")), listed = SwipeWords(counted)
let everyday = read(swipes + "everyday.txt").split(whereSeparator: \.isWhitespace).map(String.init).filter { $0.count >= 2 }
let board = B.Board(width: 641), us = B.Legends()
let beside = T.beside(SwipeToType.centers(board, us)!, pitch: SwipeToType.pitch(board))
func number(_ c: Character) -> Int { Int(c.asciiValue!) - 0x61 }

// MARK: How good they are

/// The word with one slip in it, at a letter past the first: a key beside the right one, one left out, two swapped, one twice.
func slip(_ word: String, _ kind: Int, _ rng: inout Rng) -> String? {
    var a = Array(word)
    guard a.count >= 4, a.allSatisfy({ $0.isASCII && $0.isLowercase }) else { return nil }
    let at = 1 + rng.below(a.count - 2)
    switch kind {
    case 0:
        let near = (0..<26).filter { beside[number(a[at])] & 1 << UInt32($0) != 0 }
        a[at] = Character(UnicodeScalar(UInt8(near[rng.below(near.count)] + 0x61)))
    case 1: a.remove(at: at)
    case 2: a.swapAt(at, at + 1)
    default: a.insert(a[at], at: at)
    }
    return String(a) == word ? nil : String(a)
}
struct Score { var words = 0, letters = 0, needed = 0, never = 0, slips = 0, mended = 0, first = 0, ms = 0.0, worst = 0.0, asked = 0 }
func score(_ list: SwipeWords) -> Score {
    var s = Score(), rng = Rng(s: 11)
    let have = Set((0..<list.count).map { list.word($0).lowercased() })
    func ask(_ t: String) -> [String] {
        let at = DispatchTime.now().uptimeNanoseconds, out = list.suggestions(for: t, capitals: false, beside: beside)
        let ms = Double(DispatchTime.now().uptimeNanoseconds - at) / 1e6
        s.ms += ms; s.worst = max(s.worst, ms); s.asked += 1
        return out.map { $0.lowercased() }
    }
    for word in everyday where have.contains(word) && word.count >= 4 {
        s.words += 1; s.letters += word.count
        if let n = (1..<word.count).first(where: { ask(String(word.prefix($0))).contains(word) }) { s.needed += n } else { s.needed += word.count; s.never += 1 }
        for kind in 0..<4 {
            guard let wrong = slip(word, kind, &rng), !have.contains(wrong) else { continue }
            let got = ask(wrong)
            s.slips += 1; s.mended += got.contains(word) ? 1 : 0; s.first += got.first == word ? 1 : 0
        }
    }
    return s
}
let arguments = CommandLine.arguments
if arguments.count > 1, arguments[1] == "--numbers" {
    let own = arguments.count > 2 ? SwipeWords(SwipeWords.list(read(arguments[2]))) : listed, s = score(own)
    print("\(own.count) words; \(s.words) words of four letters and more from everyday sentences")
    print(String(format: "  among the three after %.1f of %.1f letters; never before the last in %.0f of 100", Double(s.needed) / Double(s.words), Double(s.letters) / Double(s.words), 100 * Double(s.never) / Double(s.words)))
    print(String(format: "  one slip in the whole word: mended among the three %.1f %%, first %.1f %% (%d slips)", 100 * Double(s.mended) / Double(s.slips), 100 * Double(s.first) / Double(s.slips), s.slips))
    print(String(format: "  %.2f ms a letter, %.2f at worst", s.ms / Double(s.asked), s.worst))
    for t in ["t", "th", "hel", "teh", "helo", "becuase", "tomorow", "dont", "frirnd", "Hel", "HEL"] { print("  \(t): " + own.suggestions(for: t, capitals: false, beside: beside).joined(separator: ", ")) }
    exit(0)
}
let s = score(listed)
check(Double(s.needed) < 0.62 * Double(s.letters), "a word is there after \(s.needed) of \(s.letters) letters")
check(Double(s.mended) > 0.9 * Double(s.slips) && Double(s.first) > 0.7 * Double(s.slips), "slips mended: \(s.mended) among the three, \(s.first) first, of \(s.slips)")
check(s.ms / Double(s.asked) < 3, "\(s.ms / Double(s.asked)) ms a letter")

// MARK: Which words

func find(_ t: String, _ list: SwipeWords, capitals: Bool = false, _ near: [UInt32] = beside) -> [String] { list.suggestions(for: t, capitals: capitals, beside: near) }
let few = SwipeWords([("the", 1000), ("there", 300), ("then", 200), ("they", 150), ("hello", 90), ("help", 80), ("held", 9), ("don't", 70), ("Friday", 40), ("were", 60), ("we're", 50), ("friend", 30), ("fried", 2)])
check(find("th", few) == ["the", "there", "then"], "finished, the commonest first: \(find("th", few))")
check(find("the", few) == ["there", "then", "they"], "never the word that stands there already: \(find("the", few))")
check(find("hel", few) == ["help", "hello", "held"] || find("hel", few) == ["hello", "help", "held"], "\(find("hel", few))")
check(find("teh", few).first == "the" && find("helllo", few).first == "hello" && find("helo", few).first == "hello" && find("jello", few).first == "hello", "swapped, one too many, one left out, one beside, the first letter among them")
check(find("frirnd", few).first == "friend" && find("frirnd", few, []) != ["friend"], "a neighbour by where the keys are")
check(find("frpend", few).isEmpty && find("fdirnd", few).isEmpty, "a letter from across the board is no slip, nor are two slips")
check(find("frien", few).first == "friend" && find("tehr", few).first == "there", "a slip in a word not finished: \(find("tehr", few))")
check(find("dont", few) == ["don't"] && find("friday", few) == ["Friday"] && find("were", few) == ["we're"], "written as it should be")
check(find("don't", few).isEmpty && find("don'", few) == ["don't"], "an apostrophe typed: \(find("don'", few))")
check(find("Th", few) == ["The", "There", "Then"] && find("T", few).first == "The" && find("TH", few).first == "THE" && find("t", few, capitals: true).first == "THE", "capitals as they were typed")
check(find("bold", SwipeWords([("gold", 100), ("bild", 60)])) == ["bild", "gold"], "a slip in the first letter comes last")
check(find("Ma", SwipeWords([("may", 9), ("May", 8), ("mayor", 1)])) == ["May", "Mayor"], "may and May are one after a capital")
check(find("te", few).isEmpty && find("xq", few).isEmpty && find("", few).isEmpty && find("'", few).isEmpty, "two letters mend nothing, nor does nothing")
check(find("fried", few) == [] || !find("fried", few).contains("friend"), "a word that is one was meant: \(find("fried", few))")
check(find(String(repeating: "a", count: 25), listed).isEmpty, "no word is so long")
check(find("peopel", listed).first == "people", "\(find("peopel", listed))")
check(find("thee", few).contains("the") && !find("ther", few).contains("the"), "a last letter twice is a slip, any other goes on: \(find("ther", few))")
check(!find("ther", few).contains("then"), "another last letter from across the board is no slip")
for t in ["t", "wh", "som", "abou"] {
    let got = find(t, listed)
    check(got.count == 3 && Set(got).count == 3 && !got.contains(t), "three, each once: \(got)")
}
check(find("he", SwipeWords([])).isEmpty, "no list yet, no words")
let near = (0..<26).filter { beside[number("g")] & 1 << UInt32($0) != 0 }.map { Character(UnicodeScalar(UInt8($0 + 0x61))) }
check(Set(near) == ["f", "h", "t", "y", "v", "b"], "around g: \(String(near))")
check((0..<26).allSatisfy { a in (0..<26).allSatisfy { b in (beside[a] & 1 << UInt32(b) != 0) == (beside[b] & 1 << UInt32(a) != 0) } && beside[a] & 1 << UInt32(a) == 0 }, "each other's, never its own")

// MARK: The switch, and where

check(!T.on(stored: nil, swipe: false) && T.on(stored: nil, swipe: true), "untouched it goes with Swipe to Type")
for swipe in [false, true] {
    check(T.on(stored: true, swipe: swipe) && !T.on(stored: false, swipe: swipe) && T.on(stored: "1", swipe: swipe) && !T.on(stored: "0", swipe: swipe), "touched, or a launch argument's, it is its own")
}
let field = TextFocus(editable: true), secret = TextFocus(editable: true, secure: true), nothing = TextFocus(editable: false)
check(T.allows(switchOn: true, field: field) && T.allows(switchOn: true, field: secret), "a text field is a text field, a password's too (Noah, 2026-12-27)")
check(!T.allows(switchOn: true, field: nothing) && !T.allows(switchOn: false, field: field), "never outside one, nor with the switch off")

// MARK: A page on a Mac

/// LaptopTyping and SwipeDesk with a page: text before and after the cursor.
struct Desk {
    var keys = LaptopKeys(), swipe = SwipeSession(), tap = TapSession(), latched: KeyModifiers = [], locked: KeyModifiers = []
    var field = TextFocus(editable: true), on = true, swipes = false, words = few, switches = false
    var text = "", after = "", sent: [InputEvent] = [], time = 100.0, next = 0
    /// The Mac looks first (kind 56, generation 3), at a field it can read or not; its answers come at once or when asked for (`hear`).
    var looks = false, reads = true, late = false, noes = 0, unheard = 0, edits: [DictatedBreak] = []
    /// An address bar: what it completes by itself, and what of it stands selected behind the cursor.
    var site = "", added = ""
    var rules: LaptopKeys.Rules { var r = LaptopKeys.Rules(); r.capsLockSwitches = switches; return r }
    var allowed: Bool { T.allows(switchOn: on, field: field) }
    var shown: [String] { tap.shelf.live ? tap.shelf.words : [] }
    var find: TapSession.Find { { [words] in words.suggestions(for: $0, capitals: $1, beside: beside) } }

    /// A character goes into the field, whoever typed it.
    mutating func write(_ s: String) {
        for c in s {
            if c == "\u{8}" { if added.isEmpty { text = String(text.dropLast()) } else { added = "" }; continue }
            text.append(c)
            added = site.hasPrefix(text) ? String(site.dropFirst(text.count)) : ""
        }
    }
    mutating func put(_ out: SwipeTyping.Out) {
        guard looks, let edit = T.looked(out) else { if !out.typed.isEmpty { send(.text(out.typed)) }; return }
        let came = Wire.decode(DictatedBreak.self, from: Wire.encode(edit))!
        edits.append(came)
        let there = String(text.suffix(came.after!.count))
        let verdict = CaretCheck.judge(!reads ? .unreadable : added.isEmpty ? .text(there) : .completed(there), after: came.after!, blind: came.blind == true, last: true)
        for event in came.checkedEvents(matches: verdict != .no, completed: verdict == .completed) { send(event) }
        if verdict == .no { noes += 1; unheard += 1; if !late { hear() } }
    }
    /// The Mac's noes reach the device: what the hand felt.
    @discardableResult mutating func hear() -> Int { var felt = 0; while unheard > 0 { unheard -= 1; if tap.refused() { felt += 1 } }; return felt }

    mutating func send(_ event: InputEvent) {
        sent.append(event)
        switch event {
        case .text(let s): write(s)
        case .key(let usage, true, let flags):
            let m = KeyModifiers(rawValue: flags)
            if usage == 0x50 { if let c = text.popLast() { after = String(c) + after }; return }
            if usage == 0x4F { if !after.isEmpty { text.append(after.removeFirst()) }; return }
            guard m.isDisjoint(with: .shortcutMakers), KeyModifiers.flag(forKey: usage) == nil else { return }
            switch usage {
            case 0x2A: write("\u{8}")
            case 0x4C: after = String(after.dropFirst())
            case 0x2C: write(" ")
            case 0x28: write("\n")
            case 0x2B: write("\t")
            default: if let p = us.pair(usage) { write(m.contains(.shift) ? p.shifted : p.bare) }
            }
        default: break
        }
    }
    mutating func apply(_ step: (inout LaptopKeys, LaptopKeys.Rules) -> LaptopKeys.Out) {
        keys.latched = latched; keys.locked = locked
        let out = step(&keys, rules)
        out.events.forEach { send($0) }
        (latched, locked) = (keys.latched, keys.locked)
    }
    mutating func down(_ key: B.Key) -> Int {
        next += 1; time += 0.05
        let touch = next, at = time, f = board.frames[key.id]
        let first = swipe.landed(touch, on: key, at: at, place: CGPoint(x: f.midX, y: f.midY), board: board, keys: keys, latched: latched, legends: us,
                                 refusal: SwipeToType.refusal(switchOn: swipes, field: field, words: words.count > 0))
        let kind = TapWord.kind(key, active: latched.union(keys.held), fn: keys.functionOn, capitals: keys.capitals, switches: switches, legends: us)
        let out = tap.landed(touch, kind, capitals: keys.capitals, allowed: allowed, swiped: first, maySwipe: swipe.way != nil, at: at, find)
        put(out)
        if out.key { apply { $0.down(touch, on: key, at: at, $1) } } else { apply { keys, _ in keys.silent(touch, on: key, at: at) } }
        return touch
    }
    mutating func up(_ touch: Int, held: Double = 0.05) {
        time += held
        let at = time
        tap.lifted(touch, at: at)
        apply { $0.up(touch, at: at, $1) }
        swipe.left(touch)
        if swipe.way == nil { tap.noSwipe(at: at, find) }
    }
    mutating func press(_ key: B.Key, held: Double = 0.05) { up(down(key), held: held) }
    mutating func press(_ usage: UInt16, held: Double = 0.05) { press(B.keys.first { $0.code == .key(usage) }!, held: held) }
    mutating func press(code: B.Code) { press(B.keys.first { $0.code == code }!) }
    /// Capitals with shift tapped first, each.
    mutating func type(_ s: String) {
        for c in s {
            if c == " " { press(0x2C); continue }
            if let k = KeyLegends.us.first(where: { $0.value.bare == String(c) }) { press(k.key); continue }
            press(code: .modifier(0xE1)); press(KeyLegends.us.first { $0.value.shifted == String(c) }!.key)
        }
    }
    mutating func choose(_ n: Int) { put(tap.choose(n, allowed: allowed, at: time)) }
    mutating func choose(_ word: String) { if let n = tap.shelf.words.firstIndex(of: word) { choose(n) } else { check(false, "\(word) is not there: \(tap.shelf.words)") } }
    mutating func click(_ before: String, _ after: String = "") { tap.moved(); tap.settled(); (text, self.after) = (before, after) }
    mutating func swipe(_ word: String) {
        let c = SwipeToType.centers(board, us)!, stops = SwipeWords.swiped(word)!.map { c[Int($0)] }, key = board.key(at: stops[0]), t = down(key)
        var slid = false, path: [CGPoint] = []
        for (a, b) in zip(stops, stops.dropFirst()) { for k in 1...20 { path.append(CGPoint(x: a.x + (b.x - a.x) * Double(k) / 20, y: a.y + (b.y - a.y) * Double(k) / 20)) } }
        for p in path {
            time += 0.4 / Double(path.count)
            swipe.moved(t, to: p, at: time)
            if !slid, !board.holds(key, at: p) { tap.lifted(t, at: time); swipe.slid(t); apply { keys, _ in keys.slid(t) }; slid = true }
        }
        let out = swipe.lifted(t, at: path.last!, time: time, words: words, refusal: SwipeToType.refusal(switchOn: swipes, field: field, words: words.count > 0))
        if out != SwipeTyping.Out() { tap.swiped() }
        put(out)
        swipe.left(t)
        if swipe.way == nil { tap.noSwipe(at: time, find) }
    }
}
func desk(_ change: (inout Desk) -> Void) -> Desk { var d = Desk(); change(&d); return d }
let cmd = B.Code.modifier(0xE3), ctrl = B.Code.modifier(0xE0), opt = B.Code.modifier(0xE2), shift = B.Code.modifier(0xE1)

// It only offers: whatever shows, nothing typed changes without a tap on it.
var d = desk { $0.type("teh helo dont frirnd ") }
check(d.text == "teh helo dont frirnd " && !d.sent.contains { if case .text = $0 { return true } else { return false } }, "it corrects nothing by itself: \(d.text)")
d = desk { $0.type("the") }
check(d.shown == ["there", "then", "they"] && d.text == "the", "three words as the letters come: \(d.shown)")
d.choose("then")
check(d.text == "then " && d.sent.last == .text("n ") && !d.tap.shelf.live, "a tap finishes it, with a space, in one message: \(d.text.debugDescription)")
d.type("he"); d.choose("help")
check(d.text == "then help ", "and the next: \(d.text)")
d = desk { $0.type("so teh") }
d.choose("the")
check(d.text == "so the " && d.sent.last == .text("\u{8}\u{8}he "), "a slip mended, only what differs typed again: \(d.sent.last!)")
d.press(0x2A)
check(d.text == "so teh" && d.shown.first == "the", "one delete brings the own letters back, and the words: \(d.text)")
d.press(0x2A)
check(d.text == "so te", "the next one letter")
d = desk { $0.type("Dont"); $0.choose("Don't") }
check(d.text == "Don't ", "a capital kept: \(d.text)")
d = desk { $0.press(code: .capsLock); $0.type("hel"); $0.choose("HELLO") }
check(d.text == "HELLO ", "caps: \(d.text)")
// The space is there: the space bar adds none, what closes up closes up.
for (keys, want) in [(" ", "the "), ("  ", "the  "), (",", "the,"), (". so", "the. so"), ("'s", "the's"), ("?", "the?"), ("so", "the so"), ("-", "the -"), ("(so", "the (so")] {
    d = desk { $0.type("teh"); $0.choose("the"); $0.type(keys) }
    check(d.text == want, "then \(keys.debugDescription): \(d.text.debugDescription)")
}
d = desk { $0.type("teh"); $0.choose("the"); $0.type("'s") }
check(d.tap.word.letters == "the's", "the word goes on after its apostrophe: \(d.tap.word)")
d = desk { $0.type("teh"); $0.choose("the"); $0.press(0x28) }
check(d.text == "the\n", "a return closes up")
d = desk { $0.type("teh"); $0.choose("the"); $0.press(0x2B) }
check(d.text == "the\t", "a tab too")
d = desk { $0.type("the"); $0.choose(1); $0.choose(1); $0.choose(9) }
check(d.text == "then ", "a second tap on words that are over does nothing")
d = desk { $0.words = SwipeWords([]); $0.type("the"); $0.choose(0) }
check(d.text == "the" && !d.tap.shelf.shows, "before there is a list nothing shows, and the letters go as ever")

// A Mac that looks first: the same page from the same taps, each suggestion and what follows it one checked edit.
check(!T.macLooks(nil) && !T.macLooks(1) && !T.macLooks(2) && T.macLooks(3) && T.macLooks(4), "only a Mac that says it takes a word picked here")
d = desk { $0.type("so teh"); $0.choose("the") }
check(d.edits.isEmpty && d.sent.last == .text("\u{8}\u{8}he "), "an older Mac is sent what it was sent before")
d = desk { $0.looks = true; $0.type("so teh"); $0.choose("the") }
check(d.text == "so the " && d.edits == [DictatedBreak(backspaces: 2, text: "he ", after: " teh", blind: true)] && d.noes == 0, "a slip mended, as one edit, with the space before the word: \(d.edits)")
d.press(0x2A)
check(d.text == "so teh" && d.edits.last == DictatedBreak(backspaces: 3, text: "eh", after: " the ", otherwise: "\u{8}", blind: true) && d.shown.first == "the", "one delete right after: the own letters and the words are back: \(d.edits.last!)")
d = desk { $0.looks = true; $0.type("the"); $0.choose("then") }
check(d.text == "then " && d.edits == [DictatedBreak(backspaces: 1, text: "en ", after: "the", blind: true)], "a word finished: its last letter goes and comes again: \(d.edits)")
for (keys, want) in [(" ", "the "), ("  ", "the  "), (",", "the,"), (". so", "the. so"), ("'s", "the's"), ("?", "the?"), ("so", "the so"), ("-", "the -"), ("(so", "the (so"), ("\n", "the\n"), ("\t", "the\t")] {
    for reads in [true, false] {
        d = desk { $0.looks = true; $0.reads = reads; $0.type("teh"); $0.choose("the"); if keys == "\n" { $0.press(0x28) } else if keys == "\t" { $0.press(0x2B) } else { $0.type(keys) } }
        check(d.text == want && d.noes == 0, "looked at, then \(keys.debugDescription): \(d.text.debugDescription)")
    }
}
d = desk { $0.looks = true; $0.type("Dont"); $0.choose("Don't"); $0.text = "Don\u{2019}t "; $0.type(",") }
check(d.text == "Don\u{2019}t,", "the Mac's own curly apostrophe is the one that was typed: \(d.text)")
// A field that completes what is typed.
d = desk { $0.site = "tehran.example"; $0.type("teh"); $0.choose("the") }
check(d.text == "tehe ", "to an older Mac one letter stays behind: the known fault")
d = desk { $0.looks = true; $0.site = "tehran.example"; $0.type("teh"); check($0.added == "ran.example", "it completes"); $0.choose("the") }
check(d.text == "the " && d.added.isEmpty && d.noes == 0, "looked at, its completion goes first and no letter stays: \(d.text.debugDescription) \(d.added)")
d.press(0x2A)
check(d.text == "teh", "and one delete brings the own letters back there: \(d.text)")
d = desk { $0.looks = true; $0.site = "the west.example"; $0.type("teh"); $0.choose("the"); check($0.added == "west.example", "it completes the word put there"); $0.press(0x2A) }
check(d.text == "teh" && d.added.isEmpty, "a completion of the word that was put there goes with it: \(d.text) \(d.added)")
d = desk { $0.looks = true; $0.site = "the west.example"; $0.type("teh"); $0.choose("the"); $0.type(",") }
check(d.text == "the,", "nor is it in the comma's way: \(d.text)")
// Something else stands there: typed or clicked at the Mac itself.
d = desk { $0.looks = true; $0.type("so hel"); $0.write("p"); $0.choose("hello") }
check(d.text == "so help" && d.noes == 1 && !d.tap.shelf.shows && d.tap.word.state == .unknown, "a letter typed at the Mac: nothing is replaced, and the words go at once: \(d.text)")
d.type("e")
check(!d.tap.shelf.shows, "nothing is suggested for the rest of it")
d.type(" teh"); d.choose("the")
check(d.text == "so helpe the ", "the next word is one again: \(d.text)")
let short = SwipeWords([("and", 100), ("art", 50)])
d = desk { $0.looks = true; $0.words = short; $0.type("so a"); $0.text = "a banana"; $0.choose("and") }
check(d.text == "a banana" && d.noes == 1, "a click at the Mac behind a word that ends the same: its letter stays: \(d.text)")
d = desk { $0.looks = true; $0.words = short; $0.type("- a"); $0.text = "a"; $0.choose("and") }
check(d.text == "and " && d.noes == 0, "a list's mark the app made something else of is not looked for: \(d.text)")
d = desk { $0.looks = true; $0.words = short; $0.type("so "); $0.click("banan"); $0.type("a"); $0.choose("and") }
check(d.text == "banan" + "and " && d.noes == 0, "nor a space from before a click: \(d.text)")
// What follows before the Mac's no is heard eats nothing either.
for (keys, want) in [(" ", "help "), (",", "help,"), ("s", "helps"), (". so", "help. so")] {
    d = desk { $0.looks = true; $0.late = true; $0.type("hel"); $0.write("p"); $0.choose("hello"); $0.type(keys) }
    check(d.text == want, "a no not heard yet, then \(keys.debugDescription): \(d.text.debugDescription)")
    check(d.hear() >= 1 && d.tap.word.state == .unknown && !d.tap.shelf.shows, "and once it is, the word is not known")
}
d = desk { $0.looks = true; $0.late = true; $0.type("hel"); $0.write("p"); $0.choose("hello"); $0.press(0x2A) }
check(d.text == "hel", "a delete then is a delete: \(d.text)")
d = desk { $0.looks = true; $0.type("teh"); $0.choose("the"); $0.write("!"); $0.press(0x2A) }
check(d.text == "the " && d.noes == 1, "typed at the Mac after the word: one delete takes that alone: \(d.text)")
d = desk { $0.looks = true; $0.type("hel") }
check(!d.tap.refused() && d.tap.word.letters == "hel" && d.shown.count > 0, "a no about nothing of these changes nothing")
d.write("p"); d.late = true; d.choose("hello")
check(d.hear() == 1 && !d.tap.refused(), "one no, felt once")
// A field the Mac cannot read: as ever.
d = desk { $0.looks = true; $0.reads = false; $0.type("so teh"); $0.choose("the") }
check(d.text == "so the " && d.noes == 0, "a field that cannot be read: as every device before: \(d.text)")
d.press(0x2A)
check(d.text == "so teh", "the delete after too")
check(T.looked(.init(back: 2, text: "he ")) == nil && T.looked(.init(back: 1, text: "", stands: String(repeating: "a", count: 201))) == nil && T.looked(.init()) == nil, "a swiped word's, one too long to compare and nothing go as ever")

// Where: a text field's, whichever; not elsewhere, and nothing is kept there.
d = desk { $0.field = secret; $0.type("teh") }
check(d.shown.first == "the", "a password's field is one")
d = desk { $0.field = nothing; $0.type("teh") }
check(!d.tap.shelf.shows && d.text == "teh" && d.tap.word.letters.isEmpty, "in no field: none, and no letter is kept")
d.field = field; d.type("e")
check(!d.tap.shelf.shows && d.tap.word.letters.isEmpty, "a field that comes in the middle of a word: not for its rest")
d.type(" the")
check(d.shown.count == 3, "but for the next word")
d = desk { $0.on = false; $0.type("the") }
check(!d.tap.shelf.shows && d.tap.word.letters.isEmpty, "the switch off: none, and no letter is kept")
d = desk { $0.type("the"); $0.field = nothing; $0.choose(0) }
check(d.text == "the", "the cursor left the field before the tap: nothing goes")
d = desk { $0.type("the"); $0.tap.settled() }
check(!d.tap.shelf.shows, "the Mac says the field is gone: the controls are back at once")

// A modifier: the controls at once, and a letter with one is no word's.
for code in [cmd, ctrl, opt, .fn] {
    d = desk { $0.type("the"); _ = $0.down(B.keys.first { $0.code == code }!) }
    check(!d.tap.shelf.shows && d.tap.word.letters == "the", "\(code) down: the controls, the letters stay")
    d = desk { $0.type("th"); $0.press(code: code); $0.press(code: code); $0.type("e") }
    check(d.shown.count == 3 && d.text == "the", "\(code) tapped on and off again: the word goes on")
    d = desk { $0.press(code: code); $0.type("t") }
    check(!d.tap.shelf.shows, "a letter with \(code) suggests nothing")
}
d = desk { let k = $0.down(B.keys.first { $0.code == cmd }!); $0.type("the"); $0.up(k); $0.type("th") }
check(d.tap.word.letters == "th" && d.shown.first == "the", "after a shortcut a word begins: \(d.tap.word)")
d = desk { $0.type("th"); $0.press(code: opt); $0.type("e"); $0.type("re") }
check(!d.tap.shelf.shows && d.tap.word.state == .unknown, "a character made with opt: not known")
d = desk { let k = $0.down(B.keys.first { $0.code == shift }!); $0.type("t"); $0.up(k); $0.type("h") }
check(d.shown.first == "The", "shift is writing, held too: \(d.shown)")
d = desk { $0.type("the"); $0.press(code: shift) }
check(d.shown.count == 3, "and takes nothing away")
d = desk { $0.switches = true; $0.type("th"); $0.press(code: .capsLock); $0.type("e") }
check(!d.tap.shelf.shows && d.tap.word.letters.isEmpty, "Caps Lock that switches the Mac's keyboard: another one's letters")

// The cursor moved: the word so far is forgotten, and never the wrong thing replaced.
d = desk { $0.type("wer"); $0.click("some hel"); $0.type("th") }
check(d.shown.first == "the" && d.tap.word.letters == "th", "a click: a new word")
d.choose("the")
check(d.text == "some helthe ", "only what was tapped since is replaced: \(d.text)")
for (name, usage) in [("left", UInt16(0x50)), ("right", 0x4F), ("up", 0x52), ("down", 0x51), ("esc", 0x29)] {
    d = desk { $0.after = "x"; $0.type("hel"); $0.press(usage); $0.type("p") }
    check(!d.tap.shelf.shows && d.tap.word.letters.isEmpty, "\(name): forgotten, and not begun in the middle of something")
    d.type(" hel")
    check(d.shown.count == 3, "until a new word begins")
}
d = desk { $0.type("hel"); $0.tap.settled(); $0.type("p") }
check(!d.tap.shelf.shows && d.tap.word.letters.isEmpty, "the Mac's word that the field changed comes after the first letters: they are not taken for a whole word")
d = desk { $0.type("hel"); $0.press(code: .modifier(0xE3)); $0.press(0x19); $0.type("th") }
check(d.tap.word.letters == "th", "a paste")
d = desk { $0.type("the"); $0.press(0x2A); $0.press(0x2A) }
check(d.tap.word.letters == "t" && d.shown.first == "the", "deletes take letters")
d.press(0x2A)
check(d.tap.word.letters.isEmpty && !d.shown.contains("the") && d.text == "", "the last one too")
d.press(0x2A); d.type("he")
check(!d.tap.shelf.shows && d.tap.word.letters.isEmpty, "one more, and the cursor is in what stood before")
d = desk { $0.type("he"); $0.press(0x0F, held: 0.6); $0.type("p") }
check(!d.tap.shelf.shows && d.tap.word.state == .unknown, "a key held until the Mac repeats it")
d = desk { d in d.type("he"); let l = d.down(B.keys.first { $0.code == .key(0x0F) }!); d.time += 0.4; d.choose(0); d.up(l) }
check(d.text == "hel", "nor is a word put there while one is held")
d = desk { $0.type("hel"); $0.press(0x2C, held: 0.6); $0.type("th") }
check(d.shown.first == "the", "a space held is still a space")
d = desk { $0.type("hel"); $0.time += 40; $0.type("p") }
check(!d.tap.shelf.shows && d.tap.word.letters.isEmpty, "after half a minute somebody may have been at the Mac")
d = desk { $0.type("hel"); $0.time += 20; $0.type("p") }
check(d.tap.word.letters == "help", "after a short rest the word goes on")
for (typed, letters) in [("so. th", "th"), ("(th", "th"), ("well-th", "th"), ("a.th", ""), ("3rd", ""), ("me@th", ""), ("/th", ""), ("\"th", "th"), ("don't", "don't"), ("'th", "th"), ("a_th", "")] {
    d = desk { $0.type(typed) }
    check(d.tap.word.letters == letters, "\(typed): suggests for \(d.tap.word.letters.debugDescription)")
}
d = desk { $0.type("the"); $0.tap = TapSession() }
check(d.tap.word.letters.isEmpty && !d.tap.shelf.shows, "the keyboard away: nothing is kept")

// The controls come back by themselves, and by the X.
d = desk { $0.type("the") }
let at = d.time
check((3...6).contains(TapShelf.reads) && (1...2.5).contains(TapShelf.between), "the pauses")
check(d.tap.shelf.until.map { abs($0 - (at - 0.05) - TapShelf.reads) < 0.001 } == true, "from the last letter: \(d.tap.shelf.until ?? 0)")
d.tap.due(at: at + TapShelf.reads - 0.2)
check(d.shown.count == 3, "not before its time")
d.tap.due(at: at + TapShelf.reads)
check(!d.tap.shelf.shows && d.tap.shelf.until == nil && d.tap.word.letters == "the", "then the controls are back, with nothing left to wait for")
d.press(0x2A)
check(d.shown.first == "the", "and the word goes on with the next tap")
d = desk { $0.type("the "); }
check(d.tap.shelf.shows && !d.tap.shelf.live && d.tap.shelf.words == ["there", "then", "they"], "between two words they stay, deaf: no flash of the controls")
let faded = d.tap.shelf
d.choose(0)
check(d.text == "the " && d.tap.shelf == faded, "a tap on one then does nothing: nothing typed, and the controls do not flash up")
d.tap.due(at: d.time + TapShelf.between)
check(!d.tap.shelf.shows, "for a moment only")
d = desk { $0.type("the"); $0.tap.putAway() }
check(!d.tap.shelf.shows && d.tap.shelf.until == nil, "the X: the controls")
d.type("r")
check(d.shown.first == "there", "until the next letter: \(d.shown)")
d = desk { $0.type("xqz") }
check(!d.tap.shelf.shows && d.tap.shelf.until == nil, "no words for it: the controls")

// Beside Swipe to Type.
d = desk { $0.swipes = true; $0.words = listed; let t = $0.down(B.keys.first { $0.code == .key(0x17) }!); check(!$0.tap.shelf.shows, "a finger that may be swiping: they wait"); $0.up(t) }
check(d.shown.count == 3, "until it lifts")
d = desk { $0.swipes = true; $0.words = listed; $0.swipe("there") }
check(d.text == "there " && !d.tap.shelf.shows && d.tap.word.state == .word(""), "a swiped word has its own three: \(d.text)")
d.type("agai"); d.choose("again")
check(d.text == "there again ", "then a tapped one: \(d.text)")
d = desk { $0.swipes = true; $0.words = listed; $0.swipe("there"); $0.press(0x2A); $0.type("the") }
check(d.text == "the" && d.shown.count == 3, "a swiped word taken back whole: a word begins")
d = desk { $0.swipes = true; $0.words = listed; $0.swipe("there"); $0.type("'s") }
check(d.text == "there's" && !d.tap.shelf.shows, "what follows a swiped word's apostrophe is no word: \(d.text)")
d = desk { $0.swipes = true; $0.words = listed; $0.swipe("there"); $0.type(" so"); }
check(d.text == "there so" && d.tap.word.letters == "so", "its space bar: \(d.text)")
d = desk { $0.swipes = true; $0.words = few; $0.swipe("quiz"); $0.type("e") }
check(d.text == "qe" && (d.tap.word.letters == "qe" || d.tap.word.state == .unknown), "a swipe that was no word leaves its letter: \(d.text) \(d.tap.word)")

// Any hands: the page is always what was typed, and a suggestion replaces the word before the cursor alone.
var kept = 0
for scene in 0..<600 {
    var rng = Rng(s: UInt64(700 + scene)), d = Desk(), other = false
    d.words = listed
    d.looks = scene % 4 > 1
    d.reads = scene % 8 != 7
    d.swipes = scene % 2 == 0
    for _ in 0..<60 {
        let was = (d.text, d.after), letters = d.tap.word.letters
        // Somebody typed at the Mac in the middle of the word: a Mac that reads the field says no, and nothing is replaced.
        if letters.isEmpty { other = false }
        if !letters.isEmpty, d.looks, d.reads, rng.below(12) == 0 { d.write("z"); other = true; continue }
        if !letters.isEmpty, !other { check(d.text.hasSuffix(letters), "scene \(scene): \(letters) stands before the cursor in \(d.text.debugDescription)") }
        switch rng.below(22) {
        case 0...10: d.type(String(UnicodeScalar(UInt8(0x61 + rng.below(26)))))
        case 11, 12: d.press(0x2C)
        case 13: d.press(0x2A)
        case 14: d.press(rng.below(2) == 0 ? 0x50 : 0x4F)
        case 15: d.type([",", ".", "'", "-", "3", "("][rng.below(6)])
        case 16: d.press(code: [cmd, opt, .fn, shift, .capsLock][rng.below(5)])
        case 17: d.click("words before ", " and after")
        case 18: d.time += Double(rng.below(50)); d.tap.due(at: d.time)
        case 19: d.press(0x28)
        default:
            guard d.tap.shelf.live else { continue }
            let n = rng.below(d.tap.shelf.words.count)
            let word = d.tap.shelf.words[n]
            d.choose(n)
            if other {
                kept += 1
                check(d.text == was.0 && d.after == was.1 && !d.tap.shelf.shows && d.tap.word.state == .unknown, "scene \(scene): typed at the Mac, and \(word) not put there: \(d.text.debugDescription)")
                continue
            }
            check(d.text == String(was.0.dropLast(letters.count)) + word + " " && d.after == was.1, "scene \(scene): \(word) for \(letters): \(d.text.debugDescription) from \(was.0.debugDescription)")
            if rng.below(3) == 0, d.latched.isEmpty, !d.keys.functionOn { d.press(0x2A); check(d.text == was.0, "scene \(scene): and one delete back") }
        }
        check(d.tap.shelf.shows == (d.tap.shelf.until != nil), "scene \(scene): a wait only while they show")
    }
}

check(kept > 20, "somebody at the Mac in the middle of a word, \(kept) times")

// MARK: The words people read

for words in [T.Copy.title, T.Copy.footnote, T.Copy.usable(percent: 40), T.Copy.noEnglish(iPad: false), T.Copy.noEnglish(iPad: true), T.Copy.suggestion("so"), T.Copy.hide] {
    check(!words.isEmpty && !words.contains("—") && !words.contains("'"), "the words: \(words)")
}
check(T.Copy.title == "Word Suggestions" && T.Copy.footnote.contains("Nothing changes unless you tap."), "its name and its promise")

// MARK: The wiring, as text

func source(_ name: String) -> String { read("iOSClient/" + name) }
let view = source("LaptopKeyboardView.swift"), glue = source("SwipeToTypeView.swift"), panel = source("HostSettingsPanel.swift")
let link = source("TextFieldKeyboardLink.swift"), portrait = source("PortraitStreamScreen.swift"), stream = source("StreamScreen.swift"), rules = source("TapSuggestions.swift")
check(view.contains("TapSuggestions.allows(switchOn: link.suggests(), field: link.field())") && portrait.contains("return TapSuggestions.on(stored: defaults.object(forKey: TapSuggestions.switchKey), swipe: defaults.bool(forKey: SwipeToType.switchKey))"),
      "the switch and the Mac's last word, asked at each tap")
check(view.contains("let swipeOn = swipeSwitch || TapSuggestions.on("), "the Mac is asked, and the words got, for it alone too")
check(view.contains("func caretMayMove() { if !sending { swipe.moved() } }") && view.contains("typing.link = typing.marking(link)") && portrait.contains("overlay.textFields.personMoves = { [weak typing] in typing?.caretMayMove() }")
      && stream.contains("proxy?.textFields.personMoves()") && link.contains("personMoves()       // a Pencil's"), "every click, pick and key from elsewhere forgets the word, its own keys do not")
check(glue.contains("tap { $0.settled() }") && glue.contains("tap { $0 = TapSession() }") && glue.contains("if !shelf.shows { return tap { $0.choose("), "the field gone, the keyboard gone, a tap on one")
let client = source("StreamClient.swift")
check(view.contains("if link.looks(), let edit = TapSuggestions.looked(out) { link.check(edit) } else if !out.typed.isEmpty { link.send(.text(out.typed)) }") && !view.contains("word.typed")
      && portrait.contains("looks: { TapSuggestions.macLooks(client.hostDictatedBreaks) }") && portrait.contains("check: { client.dictatedBreakLink.send($0) }"), "one way out: checked by a Mac that can, else as ever")
check(client.contains("if message.dropped == DictatedBreak.checkedDropped { self?.onTextField?(.refused) }") && link.contains("case .refused: refused()") && portrait.contains("overlay.textFields.refused = { [weak typing] in typing?.refused() }")
      && view.contains("func refused() { if swipe.refused() { warning.notificationOccurred(.warning) } }") && glue.contains("func refused() -> Bool { tap { $0.refused() } }"), "the Mac's no reaches the words and the hand")
let host = read("Sources/SillHost/StreamCoordinator.swift"), looker = read("Sources/SillHost/TextFocusWatcher.swift"), reader = read("Sources/SillHost/TextFocusReader.swift")
check(host.contains("list.dictatedBreaks = DictatedBreak.completionGeneration") && host.contains("textFocus.check(after: b.after ?? \"\", blind: b.blind == true)")
      && host.contains("b.checkedEvents(matches: matches, completed: verdict == .completed)") && host.contains("heldInput = Array(held[(n + 1)...])\n                return lookThenType(b, from: connection)"), "the Mac says so, looks, takes a completion away, and a second one waits its turn")
check(looker.contains("if isTerminal(app), blind { return .unreadable }") && looker.contains("case .app(let app) = appToAsk(), OwnApp.asksFocus(front: app, ownKey: NSApp?.keyWindow != nil) else { return .noAnswer }") && reader.contains("CaretCheck.isCompletion(role: role")
      && reader.contains("return selected.length > 0 ? .completed(text) : .text(text)"), "a terminal is not read, another app in front is not typed into")
check(glue.contains("tapsTimer = next.until.map") && glue.components(separatedBy: "tapsTimer = ").count == 2 && !rules.contains("Timer") && !rules.contains("Task"), "one wait, and only while they show")
for name in ["print(", "UserDefaults.", "write(", "note(", "Log"] { check(!rules.contains(name), "the letters are never stored nor logged: \(name)") }
check(panel.contains("Rows { one(.wordSuggestions) }.padding(.top, 10)\n                TapSuggestionsNotes()") && panel.contains("SwipeWordBook.shared.want(now || swipe)")
      && panel.contains("swipe: now) || now)\n"), "its row, and the words stay while either wants them")

print(failures == 0 ? "tap-suggestions: \(checks) checks passed" : "tap-suggestions: \(failures) of \(checks) checks FAILED")
exit(failures == 0 ? 0 : 1)
