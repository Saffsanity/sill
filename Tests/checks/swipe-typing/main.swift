import CoreGraphics
import Foundation

// Swipe to Type on Laptop Keyboard (SwipeWords, SwipeMatcher, SwipeToType): the words, a finger's way against theirs, swipe or
// slip, and what goes to the Mac, read by a Mac of the check's own through the keyboard's own fingers (LaptopKeys). Swipes are made
// here from words, with a hand's faults put in (`Hand`): no person made one. Compiled by ../module.py.

var failures = 0, checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; if failures <= 40 { print("FAIL (line \(line)): \(what())") } }
}
typealias B = LaptopKeyboard
typealias T = SwipeToType

struct Rng {
    var s: UInt64
    mutating func next() -> UInt64 {
        s &+= 0x9E37_79B9_7F4A_7C15
        var z = s
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9; z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
    mutating func below(_ n: Int) -> Int { Int(next() % UInt64(n)) }
    mutating func bell() -> Double { (-2 * log(max(unit(), 1e-12))).squareRoot() * cos(2 * .pi * unit()) }
}

// MARK: The board, as wide as on the iPhone Duo folded like a laptop

let board = B.Board(width: 641), us = B.Legends()
let centers = T.centers(board, us)!, pitch = T.pitch(board)
func key(_ usage: UInt16) -> B.Key { B.keys.first { $0.code == .key(usage) }! }
func key(_ letter: Int) -> B.Key { key(UInt16(0x04 + letter)) }
func letter(at p: CGPoint) -> Int? { T.letter(board.key(at: p), us).map { Int($0.utf8.first!) - 0x61 } }
func letters(_ s: String) -> [Int] { SwipeWords.swiped(s)!.map(Int.init) }

/// A hand: how far it passes a letter by, how far the whole swipe lies off, how far round it cuts its corners (all in keys, one sigma).
struct Hand {
    var name: String, aim: Double, off: Double, round: Double
    static let careful = Hand(name: "careful", aim: 0.15, off: 0.08, round: 0.10)
    static let usual = Hand(name: "usual", aim: 0.27, off: 0.14, round: 0.20)
    static let sloppy = Hand(name: "sloppy", aim: 0.38, off: 0.20, round: 0.30)

    /// The way a finger takes over `word`, a point every 1/120 s or so.
    func swipe(_ word: [Int], _ rng: inout Rng) -> [CGPoint] {
        let ox = rng.bell() * off, oy = rng.bell() * off
        var stops: [CGPoint] = []
        for (i, c) in word.enumerated() where i == 0 || word[i - 1] != c {
            // The landing is a tap's; what is passed on the way is aimed at less well.
            let s = i == 0 ? aim * 0.8 : i == word.count - 1 ? aim : aim * 1.1
            stops.append(CGPoint(x: centers[c].x / pitch + ox + rng.bell() * s, y: centers[c].y / pitch + oy + rng.bell() * s))
        }
        if stops.count == 1 { stops.append(CGPoint(x: stops[0].x + 0.35, y: stops[0].y)) }
        // From stop to stop, slow at each and quick between.
        var line: [CGPoint] = [stops[0]]
        for (a, b) in zip(stops, stops.dropFirst()) {
            let steps = max(4, Int(hypot(b.x - a.x, b.y - a.y) * 5 + 4))
            for k in 1...steps { let t = Double(k) / Double(steps), e = t * t * (3 - 2 * t); line.append(CGPoint(x: a.x + (b.x - a.x) * e, y: a.y + (b.y - a.y) * e)) }
        }
        // Corners cut: each point drawn to its neighbours along the way, but the ends.
        let turns = Int(round * 40)
        for _ in 0..<turns where line.count > 2 {
            let old = line
            for i in 1..<(line.count - 1) { line[i] = CGPoint(x: (old[i - 1].x + 2 * old[i].x + old[i + 1].x) / 4, y: (old[i - 1].y + 2 * old[i].y + old[i + 1].y) / 4) }
        }
        return line.map { CGPoint(x: ($0.x + rng.bell() * 0.012) * pitch, y: ($0.y + rng.bell() * 0.012) * pitch) }
    }
}

let straight = Hand(name: "straight", aim: 0, off: 0, round: 0)

// MARK: The words: 3,000 counted in Sill's own documents, and the everyday sentences'

let folder = "Tests/checks/swipe-typing/"
func read(_ path: String) -> String { (try? String(contentsOfFile: path, encoding: .utf8)) ?? "" }
let counted = SwipeWords.list(read(folder + "words.txt")), everyday = read(folder + "everyday.txt").split(whereSeparator: \.isWhitespace).map(String.init).filter { $0.count >= 2 }
let listed = SwipeWords(counted)
let matcher = SwipeMatcher(centers: centers, pitch: pitch)

struct Score { var first = 0, three = 0, n = 0, ms = 0.0, worst = 0.0
    var one: Double { 100 * Double(first) / Double(max(1, n)) }
    var among: Double { 100 * Double(three) / Double(max(1, n)) }
    var text: String { String(format: "first %5.1f %%, among three %5.1f %% (%d swipes; %.2f ms each, %.2f at worst)", one, among, n, ms / Double(max(1, n)), worst) }
}
let days: Set = ["thursday", "friday"]             // right as Thursday and Friday
func score(_ test: [String], _ list: SwipeWords, _ hand: Hand, seed: UInt64) -> Score {
    var rng = Rng(s: seed), s = Score()
    for word in test {
        let path = hand.swipe(letters(word), &rng), t = DispatchTime.now().uptimeNanoseconds
        let words = matcher.match(path, in: list).map { list.word($0.word) }
        let ms = Double(DispatchTime.now().uptimeNanoseconds - t) / 1e6
        s.n += 1; s.ms += ms; s.worst = max(s.worst, ms)
        func right(_ w: String) -> Bool { w == word || days.contains(word) && w.lowercased() == word }
        if words.first.map(right) == true { s.first += 1 }
        if words.contains(where: right) { s.three += 1 }
    }
    return s
}

let arguments = CommandLine.arguments
if arguments.count > 1, arguments[1] == "--numbers" {
    let own = arguments.count > 2 ? SwipeWords(SwipeWords.list(read(arguments[2]))) : listed
    let test = Array(repeating: everyday, count: 8).flatMap { $0 }, have = Set((0..<own.count).map { days.contains(own.word($0).lowercased()) ? own.word($0).lowercased() : own.word($0) })
    print(String(format: "board: 641 pt wide, %.1f pt from letter to letter, %.0f from row to row, q to p %.0f", pitch, centers[0].y - centers[16].y, centers[15].x - centers[16].x))
    print("\(own.count) words, \(own.bytes / 1024) KB; without \(Set(everyday).subtracting(have).sorted()) of the everyday sentences' \(everyday.count)")
    for hand in [Hand.careful, .usual, .sloppy] { print("  \(hand.name.padding(toLength: 8, withPad: " ", startingAt: 0)) \(score(test, own, hand, seed: 21).text)") }
    var rng = Rng(s: 41), wrong = 0
    for w in test { let k = letters(w); if letter(at: Hand.usual.swipe(k, &rng)[0]) != k[0] { wrong += 1 } }
    print(String(format: "  the usual hand lands beside the first letter in %.1f %% of swipes: that letter is taken back", 100 * Double(wrong) / Double(test.count)))
    exit(0)
}
if arguments.count > 3, arguments[1] == "--recording" {
    // A person's: only the swipes whose word is known, each on the board it was made on.
    let all = SwipeRecord.read(read(arguments[2])), own = SwipeWords(SwipeWords.list(read(arguments[3])))
    var s = Score()
    for r in all where r.centers.count == 26 {
        guard let meant = r.meant?.lowercased() else { continue }
        let m = SwipeMatcher(centers: r.centers, pitch: r.centers[22].x - r.centers[16].x)
        let words = m.match(r.points, in: own).map { own.word($0.word).lowercased() }
        s.n += 1; s.first += words.first == meant ? 1 : 0; s.three += words.contains(meant) ? 1 : 0
        if words.first != meant { print("  \(meant): \(words.joined(separator: ", "))") }
    }
    print("\(all.count) swipes, \(all.filter { $0.undone == true }.count) taken back, \(s.n) with their word: \(s.text)")
    exit(0)
}

// MARK: - The words

check(SwipeWords.swiped("don't")! == SwipeWords.swiped("dont")! && SwipeWords.swiped("don’t")! == SwipeWords.swiped("dont")!, "an apostrophe is not swiped")
check(SwipeWords.swiped("naïve")! == SwipeWords.swiped("naive")! && SwipeWords.swiped("Friday")! == SwipeWords.swiped("friday")!, "accents and capitals")
check(SwipeWords.swiped("I") == nil && SwipeWords.swiped("3rd") == nil && SwipeWords.swiped("日本") == nil && SwipeWords.swiped("New York") == nil, "nothing to swipe")
let few = SwipeWords([("don't", 50), ("dint", 5), ("to", 90), ("too", 30), ("the", 100), ("tee", 1), ("Friday", 3), ("a", 900), ("x2", 9)])
check(few.count == 7 && Set((0..<few.count).map(few.word)) == ["don't", "dint", "to", "too", "the", "tee", "Friday"], "every word as it is written")
check(few.buckets[19 * 26 + 4].map(few.word) == ["the", "tee"], "a bucket goes from common to rare")
for r in listed.buckets { check(zip(r, r.dropFirst()).allSatisfy { listed.rarity[$0] <= listed.rarity[$1] }, "common before rare in \(r)") }
check(listed.count == counted.count && listed.bytes < 120_000, "\(listed.count) words in \(listed.bytes) bytes")
let again = SwipeWords.list(SwipeWords.text([("don't", 50.4), ("Friday", 0.2), ("the", 1e18)]))
check(again.map(\.word) == ["don't", "Friday", "the"] && again.map(\.count) == [50, 1, 1e15], "kept and read again: \(again)")
check(SwipeWords.list("the\nto\tx\nif\t-3\n\nis\t4").map(\.word) == ["is"], "a broken line is left out")

// Asked of a checker that completes: one with every counted word, the common ones first.
let sorted = counted.map(\.word)
var hunt = SwipeWordHunt(), rounds: [Int] = [], questions: [String] = []
while let prefix = hunt.prefix, questions.count < 25_000 {
    questions.append(prefix)
    if hunt.took(Array(sorted.lazy.filter { $0.lowercased().hasPrefix(prefix) }.prefix(SwipeWordHunt.full))) { rounds.append(questions.count) }
}
let calendar: Set = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday", "January", "February", "March", "April",
                     "June", "July", "August", "September", "October", "November", "December"]
let hunted = Set(hunt.list.map(\.word))
check(rounds.count == 3 && rounds[0] == 26 && rounds[1] == 26 + 26 * 26 && questions.count < 5_000, "one letter, two under every one, three only under a full answer: \(rounds)")
check(Set(questions).count == questions.count && questions.allSatisfy { $0.count <= 3 }, "no beginning asked twice")
let added = hunted.subtracting(sorted)
check(hunted.count - added.count == hunt.count && Double(hunted.count) > 0.9 * Double(counted.count) && added.count >= 10 && added.isSubset(of: calendar), "\(hunted.count) of \(counted.count) words found")
check(hunt.list.first.map { sorted.prefix(26).contains($0.word) } == true && zip(hunt.list, hunt.list.dropFirst()).allSatisfy { $0.count >= $1.count }, "the commonest first")
var capital = SwipeWordHunt()
_ = capital.took(["Or", "Jack", "or", "I'm", "march"])
let small = capital.list
check(small.first?.word == "or" && !small.contains { $0.word == "Or" } && small.contains { $0.word == "Jack" } && small.contains { $0.word == "I'm" }, "a word found both ways is written small, as common as the commoner: \(small.prefix(4))")
check(small.contains { $0.word == "Friday" } && small.contains { $0.word == "October" } && !small.contains { $0.word == "March" }, "the days and months, but one that is there small")
let guessed = Dictionary(uniqueKeysWithValues: hunt.list.map { ($0.word, $0.count) })
check(guessed["the"]! > guessed["this"]! && guessed["this"]! > guessed["thumb"] ?? 0, "how short a beginning gave it, and how far up it stood")
var none = SwipeWordHunt(), empties = 0
while none.prefix != nil, empties < 2_000 { _ = none.took([]); empties += 1 }
check(empties == 26 + 676 && none.count == 0 && none.took(["x"]) == false, "a checker that knows nothing is asked \(empties) times, then no more")
var odd = SwipeWordHunt()
_ = odd.took(["and", "a b", "a1", "A", "Anna"])
check(Set(odd.list.map(\.word)).subtracting(calendar) == ["and", "Anna"], "only what can be swiped: \(odd.list)")

// MARK: - The matcher

let bent = SwipeMatcher.resampled([CGPoint(x: 0, y: 0), CGPoint(x: 3, y: 0), CGPoint(x: 3, y: 4)], 8)
check(bent.length == 7 && bent.points.count == 8 && bent.points[3] == CGPoint(x: 3, y: 0) && bent.points[7] == CGPoint(x: 3, y: 4), "seven steps of one: \(bent)")
check(SwipeMatcher.resampled([CGPoint(x: 1, y: 1)], 4).points.count == 4 && SwipeMatcher.resampled([], 4).points.count == 4, "one point, none")
var rng = Rng(s: 1)
func way(_ w: String) -> [Int] { letters(w).reduce(into: []) { if $0.last != $1 { $0.append($1) } } }
for word in sorted.prefix(1500) {
    let out = matcher.match(straight.swipe(letters(word), &rng), in: listed)
    check(out.contains { listed.word($0.word) == word || way(listed.word($0.word)) == way(word) }, "\(word), swiped straight: \(out.map { listed.word($0.word) })")
}
check(few.word(matcher.match(straight.swipe(letters("too"), &rng), in: few)[0].word) == "to", "the commoner of two with one way")
check(matcher.match(straight.swipe(letters("dont"), &rng), in: few).first.map { few.word($0.word) } == "don't", "swiped dont, written don't")
check(matcher.match([], in: listed).isEmpty && matcher.match([.zero], in: listed).isEmpty, "no way, no word")
check(matcher.match([CGPoint(x: -4000, y: 0), CGPoint(x: -4100, y: 9)], in: listed).isEmpty, "off the board, no word")
let guesses = matcher.match(Hand.usual.swipe(letters("tomorrow"), &rng), in: listed, count: 5)
check(guesses.count == 5 && zip(guesses, guesses.dropFirst()).allSatisfy { $0.cost <= $1.cost }, "as many as asked for, best first")
// Beside the first letter: r for t.
let beside = straight.swipe(letters("there"), &rng).enumerated().map { $0.offset < 6 ? CGPoint(x: $0.element.x - pitch * 0.7 * CGFloat(6 - $0.offset) / 6, y: $0.element.y) : $0.element }
check(letter(at: beside[0]) == 17 && matcher.match(beside, in: listed).contains { listed.word($0.word) == "there" }, "a landing one key off still finds the word")

// A hand's: what was measured on 2026-12-27, less a few points.
for (hand, one, three) in [(Hand.careful, 94.0, 98.0), (.usual, 87.0, 95.0), (.sloppy, 72.0, 88.0)] {
    let s = score(everyday + everyday, listed, hand, seed: 5)
    check(s.one >= one && s.among >= three, "\(hand.name): \(s.text)")
    check(s.ms / Double(s.n) < 20, "\(hand.name): slow, \(s.text)")
}

// MARK: - Swipe or slip

let caps = (0..<26).map { board.frames[key($0).id] }, floor = board.frames[key(UInt16(0x2C)).id].maxY
func gate(_ path: [CGPoint], letter on: Int, chord: Bool = false, alone: Bool = true, seconds: Double = 0.2) -> SwipeGate {
    var g = SwipeGate(cap: caps[on], letter: true, chord: chord, alone: alone, floor: floor, at: 50)
    for (n, p) in path.enumerated() { g.moved(to: p, letter: letter(at: p) != nil, at: 50 + seconds * Double(n) / Double(max(1, path.count - 1))) }
    return g
}
for _ in 0..<5000 {
    let c = rng.below(26), at = CGPoint(x: caps[c].minX + rng.unit() * caps[c].width, y: caps[c].minY + rng.unit() * 40), a = rng.unit() * 2 * .pi
    let slip = (0...6).map { CGPoint(x: at.x + cos(a) * 14 * Double($0) / 6, y: at.y + sin(a) * 14 * Double($0) / 6) }
    check(gate(slip, letter: c).verdict == .notYet, "a tap on \(c) that slips 14 points is a tap")
}
var missed = 0
for word in sorted.prefix(3000) where way(word).count > 1 {
    let key = letters(word)
    if gate(Hand.careful.swipe(key, &rng), letter: key[0]).verdict != .swipe { missed += 1 }
}
check(missed < 60, "\(missed) of 3000 words are no swipe to the gate")
let hello = straight.swipe(letters("hello"), &rng)
check(gate(hello, letter: 7).verdict == .swipe, "hello is a swipe")
check(gate(hello, letter: 7, chord: true).verdict == .never, "with cmd held it is a shortcut")
check(gate(hello, letter: 7, alone: false).verdict == .never, "with another finger down it is typing")
check(gate(hello + [CGPoint(x: 300, y: floor + 1)], letter: 7).verdict == .never, "out to the trackpad: none")
check(gate(hello + [CGPoint(x: 300, y: floor - 1)], letter: 7).verdict == .swipe, "over the space bar is still over the keys")
check(gate([hello[0], CGPoint(x: caps[16].minX - 20, y: 60), CGPoint(x: 5, y: 150)], letter: 7).verdict == .notYet, "onto tab, onto shift: no letter reached")
check(gate([hello[0], hello[0], hello[0]] + hello, letter: 7, seconds: 6).verdict == .never, "a key held first repeats: none")
check(gate(hello, letter: 7, seconds: 3).verdict == .swipe, "a slow swipe that left its key in time")
var two = gate(hello, letter: 7)
two.another()
check(two.verdict == .never, "another finger lands: none")
check(SwipeGate(cap: caps[0], letter: false, chord: false, alone: true, floor: floor, at: 0).verdict == .never, "from another key: none")
check(SwipeGate.off == B.Board.slide, "a finger that holds its key swipes nothing")

// MARK: - The rules

check(!T.defaultOn && T.switchKey == "Sill.swipeToType", "off unless turned on")
let field = TextFocus(editable: true), secret = TextFocus(editable: true, secure: true), nothing = TextFocus(editable: false)
check(T.allowed(switchOn: true, field: field) && !T.allowed(switchOn: false, field: field), "by the switch")
check(!T.allowed(switchOn: true, field: secret) && !T.allowed(switchOn: true, field: nothing), "never in a password, nor outside a field")
check(T.asks(switchOn: true, laptopKeyboard: true) && !T.asks(switchOn: false, laptopKeyboard: true) && !T.asks(switchOn: true, laptopKeyboard: false),
      "the Mac looks at its fields for it only while Laptop Keyboard is there")
check(T.room == T.rowHeight + T.rowGap && T.rowHeight == 30, "the row's room")
func center(_ usage: UInt16) -> CGPoint { let f = board.frames[key(usage).id]; return CGPoint(x: f.midX, y: f.midY) }
check(centers[0] == center(0x04) && centers[25] == center(0x1D) && abs(centers[22].x - centers[16].x - pitch) < 0.01, "a to z where the caps are")
check(abs(pitch - 646 / 14.5) < 0.01 && centers[0].y - centers[16].y == 46 && centers[25].y - centers[0].y == 46, "a key's pitch \(pitch)")
func layout(_ change: [String: String]) -> B.Legends {
    B.Legends(mac: KeyLegends.read { usage, shift in KeyLegends.us[usage].map { p in let b = change[p.bare] ?? p.bare; return shift ? b.uppercased() : b } })
}
let french = layout(["q": "a", "a": "q", "w": "z", "z": "w", ";": "m", "m": ","]), greek = layout(["e": "ε", "a": "α"])
let fr = T.centers(board, french)
check(fr?[0] == center(0x14) && fr?[12] == center(0x33) && T.letter(key(UInt16(0x33)), french) == "m" && T.letter(key(UInt16(0x33)), us) == nil, "on a French layout the letters stand where its caps say")
check(T.centers(board, greek) == nil, "no English on a Greek one")
check(T.letter(B.keys.first { $0.code == .modifier(0xE1) }!, us) == nil && T.letter(key(UInt16(0x1E)), us) == nil && T.letter(key(UInt16(0x2C)), us) == nil, "shift, 1 and space are no letters")
for words in [T.Copy.title, T.Copy.badge, T.Copy.footnote, T.Copy.gettingReady, T.Copy.noEnglish, T.Copy.recorded, T.Copy.olderMac(mac: "Studio")] {
    check(!words.isEmpty && !words.contains("—") && !words.contains("'") && !words.contains("Claude"), "the words: \(words)")
}
check(T.Copy.title == "Swipe to Type" && T.Copy.badge == "Experimental" && T.Copy.choice("so", chosen: true) == "so, typed" && T.Copy.choice("so", chosen: false) == "so instead", "names")

// MARK: - What goes to the Mac

check(SwipeTyping.cased("friday", typed: "F", capitals: false) == "Friday" && SwipeTyping.cased("don't", typed: "D", capitals: true) == "DON'T"
      && SwipeTyping.cased("Friday", typed: "f", capitals: false) == "Friday" && SwipeTyping.cased("so", typed: "", capitals: false) == "so", "capitals")
check(SwipeTyping.Out(back: 2, text: "so ").typed == "\u{8}\u{8}so ", "backspaces first")

/// The keyboard and a Mac of the check's own: what LaptopTyping does with a finger, and what a text field makes of the events.
struct Desk {
    var keys = LaptopKeys(), swipe = SwipeSession(), latched: KeyModifiers = [], locked: KeyModifiers = []
    var legends = B.Legends(), field = TextFocus(editable: true), on = true, words = listed
    var text = "", sent: [InputEvent] = [], time = 100.0, next = 0
    var rules: LaptopKeys.Rules { var r = LaptopKeys.Rules(); r.legends = legends; return r }
    var allowed: Bool { T.allowed(switchOn: on, field: field) }

    mutating func send(_ event: InputEvent) {
        sent.append(event)
        switch event {
        case .text(let s): for c in s { if c == "\u{8}" { text = String(text.dropLast()) } else { text.append(c) } }
        case .key(let usage, true, let flags):
            let m = KeyModifiers(rawValue: flags)
            guard m.isDisjoint(with: .shortcutMakers), KeyModifiers.flag(forKey: usage) == nil else { return }
            switch usage {
            case 0x2A: text = String(text.dropLast())
            case 0x2C: text.append(" ")
            case 0x28: text.append("\n")
            default: if let p = legends.pair(usage) { text += m.contains(.shift) ? p.shifted : p.bare }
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
    /// A finger lands: LaptopTyping.down.
    mutating func down(_ key: B.Key, at place: CGPoint? = nil) -> Int {
        next += 1; time += 0.05
        let touch = next, at = time
        let f = board.frames[key.id], first = swipe.landed(touch, on: key, at: at, place: place ?? CGPoint(x: f.midX, y: f.midY), board: board, keys: keys,
                                                          latched: latched, legends: legends, allowed: allowed)
        if !first.typed.isEmpty { send(.text(first.typed)) }
        if first.key { apply { $0.down(touch, on: key, at: at, $1) } } else { apply { keys, _ in keys.silent(touch, on: key, at: at) } }
        return touch
    }
    mutating func up(_ touch: Int) { time += 0.05; let at = time; apply { $0.up(touch, at: at, $1) }; swipe.left(touch) }
    mutating func tap(_ key: B.Key) { up(down(key)) }
    mutating func tap(_ usage: UInt16) { tap(B.keys.first { $0.code == .key(usage) }!) }
    mutating func tap(code: B.Code) { tap(B.keys.first { $0.code == code }!) }
    mutating func type(_ s: String) { for c in s { tap(KeyLegends.us.first { $0.value.bare == String(c) }!.key) } }
    /// A finger goes along `path` and lifts: the surface's steps.
    mutating func move(_ touch: Int, along path: [CGPoint], from key: B.Key, seconds: Double = 0.4, lifts: Bool = true) {
        var slid = false
        for p in path {
            time += seconds / Double(path.count)
            swipe.moved(touch, to: p, at: time)
            if !slid, !board.holds(key, at: p) { apply { keys, _ in keys.slid(touch) }; slid = true }
        }
        guard lifts else { return }
        if slid {
            let out = swipe.lifted(touch, at: path.last!, time: time, words: words, allowed: allowed)
            if !out.typed.isEmpty { send(.text(out.typed)) }
        } else { up(touch) }
        swipe.left(touch)
    }
    mutating func swipe(_ path: [CGPoint]) {
        let key = board.key(at: path[0]), touch = down(key, at: path[0])
        move(touch, along: path, from: key)
    }
    mutating func swipe(_ word: String) { var r = Rng(s: 3); swipe(straight.swipe(letters(word), &r)) }
    mutating func choose(_ n: Int) { let out = swipe.typing.choose(n); if !out.typed.isEmpty { send(.text(out.typed)) } }
}
func desk(_ change: (inout Desk) -> Void) -> Desk { var d = Desk(); change(&d); return d }

var d = desk { $0.swipe("there") }
check(d.text == "there " && d.swipe.typing.last == "there" && d.swipe.typing.choices.count == 3 && d.swipe.typing.chosen == 0, "a word and its space: \(d.text) of \(d.swipe.typing.choices)")
check(d.sent == [.key(hidUsage: 0x17, down: true, modifiers: 0), .key(hidUsage: 0x17, down: false, modifiers: 0), .text("here ")], "the letter as the finger lands, the rest as it lifts: \(d.sent)")
d.swipe("again")
check(d.text == "there again ", "word after word: \(d.text)")
let others = d.swipe.typing.choices
d.choose(1)
check(d.text == "there \(others[1]) " && d.swipe.typing.last == others[1] && d.swipe.typing.choices == others, "another of the three: \(d.text)")
d.choose(0)
check(d.text == "there again ", "and back")
d.choose(0); d.choose(7)
check(d.text == "there again ", "the one that is there, one that is not")
d.tap(0x2A)
check(d.text == "there " && d.swipe.typing.last == nil && d.sent.last == .text("\u{8}\u{8}\u{8}\u{8}\u{8}\u{8}"), "one delete takes the word back: \(d.text)")
d.tap(0x2A)
check(d.text == "there", "the next one letter: \(d.text)")
d = desk { $0.swipe("there"); $0.tap(0x36); $0.tap(0x2C); $0.swipe("again"); $0.tap(0x37); $0.tap(0x28); $0.type("so") }
check(d.text == "there, again.\nso", "a comma and a full stop close up: \(d.text.debugDescription)")
d = desk { $0.swipe("there"); $0.tap(0x2C); $0.type("a"); $0.tap(0x2C); $0.tap(0x2C) }
check(d.text == "there a  ", "the space bar after a word adds none, later ones do: \(d.text.debugDescription)")
d = desk { $0.swipe("there"); $0.tap(0x34); $0.type("s") }
check(d.text == "there's", "an apostrophe closes up: \(d.text)")
d = desk { $0.swipe("there"); $0.type("is") }
check(d.text == "there is" && d.swipe.typing.last == nil, "letters go on after the space: \(d.text)")
let shift = B.Code.modifier(0xE1), cmd = B.Code.modifier(0xE3), alt = B.Code.modifier(0xE2)
d = desk { $0.tap(code: shift); $0.swipe("there"); $0.swipe("again") }
check(d.text == "There again " && d.latched.isEmpty, "shift tapped first: one capital: \(d.text)")
d = desk { let s = $0.down(B.keys.first { $0.code == shift }!); $0.swipe("there"); $0.up(s) }
check(d.text == "There ", "shift held: \(d.text)")
d = desk { $0.tap(code: .capsLock); $0.swipe("there"); $0.tap(0x36); $0.tap(code: .capsLock); $0.swipe("again") }
check(d.text == "THERE,again ", "caps: \(d.text)")
d = desk { $0.swipe("there"); $0.tap(code: shift); $0.tap(0x38) }
check(d.text == "there?", "shift alone settles nothing, ? closes up: \(d.text)")
d = desk { $0.swipe("there"); $0.tap(code: alt); $0.tap(0x2A) }
check(d.text == "there " && d.sent.contains(.key(hidUsage: 0x2A, down: true, modifiers: KeyModifiers.option.rawValue)) && d.swipe.typing.last == nil, "⌥⌫ is the Mac's own: \(d.sent.suffix(4))")
d = desk { $0.swipe("there"); $0.tap(0x50); $0.tap(0x2A) }
check(d.text == "there" && d.swipe.typing.last == nil, "after an arrow a delete is a delete")
d = desk { $0.swipe("there"); $0.tap(code: .fn); $0.tap(0x2A) }
check(d.text == "there " && d.sent.contains(.key(hidUsage: 0x4C, down: true, modifiers: 0)), "with fn it deletes forward")
d = desk { $0.swipe("there"); $0.swipe.settled(); $0.choose(1); $0.tap(0x2A) }
check(d.text == "there", "after a click the word is the Mac's")
// What is no word.
d = desk { $0.on = false; $0.swipe("there") }
check(d.text == "t" && d.swipe.typing.last == nil && d.swipe.trace.isEmpty, "off: the letter, as ever: \(d.text)")
d = desk { $0.field = secret; $0.swipe("there"); $0.field = nothing; $0.swipe("there") }
check(d.text == "tt", "nothing in a password, nothing outside a field: \(d.text)")
d = desk { d in
    var r = Rng(s: 3)
    let path = straight.swipe(letters("there"), &r), t = d.down(key(19), at: path[0])
    d.move(t, along: path, from: key(19), lifts: false)
    check(d.swipe.follows(t) && d.swipe.trace.count == path.count + 1 && !d.swipe.follows(t + 1), "the line under the finger")
    d.field = secret
    let out = d.swipe.lifted(t, at: path.last!, time: d.time, words: listed, allowed: d.allowed)
    check(out == SwipeTyping.Out() && d.swipe.trace.isEmpty, "the cursor came to a password before the finger lifted")
}
d = desk { $0.tap(code: cmd); $0.swipe("there") }
check(d.text == "" && d.swipe.typing.last == nil, "with cmd it is a shortcut")
d = desk { $0.tap(code: .fn); $0.swipe("there") }
check(d.text == "t", "with fn none")
d = desk { let a = $0.down(key(0)); $0.swipe("there"); $0.up(a) }
check(d.text == "at", "another finger on the keys: typing: \(d.text)")
d = desk { d in
    var r = Rng(s: 3)
    let path = straight.swipe(letters("there"), &r), t = d.down(key(19), at: path[0])
    d.move(t, along: Array(path.prefix(path.count / 2)), from: key(19), lifts: false)
    let o = d.down(key(14))
    d.move(t, along: Array(path.suffix(path.count / 2)), from: key(19))
    d.up(o)
}
check(d.text == "to", "a finger that lands meanwhile: \(d.text)")
for from in [B.Code.key(0x21), shift, .key(0x2C), .key(0x2B)] {
    d = desk { d in
        let k = B.keys.first { $0.code == from }!, f = board.frames[k.id]
        var r = Rng(s: 3)
        d.swipe([CGPoint(x: f.midX, y: f.midY)] + straight.swipe(letters("there"), &r))
    }
    check(d.swipe.typing.last == nil && !d.sent.contains { if case .text = $0 { return true } else { return false } }, "from \(from): \(d.text.debugDescription)")
}
d = desk { var r = Rng(s: 3); $0.swipe(straight.swipe(letters("there"), &r) + [CGPoint(x: 200, y: floor + 30)]) }
check(d.text == "t", "toward the trackpad: \(d.text)")
d = desk { d in
    let t = d.down(key(19)), c = centers[19], around = (0..<(SwipeSession.longest + 50)).map { CGPoint(x: c.x + 80 * cos(Double($0) / 9), y: c.y + 40 + 40 * sin(Double($0) / 9)) }
    d.move(t, along: around, from: key(19))
}
check(d.text == "t", "circles: \(d.text)")
d = desk { $0.words = few; $0.swipe("jump") }
check(d.text == "j" && d.swipe.typing.last == nil, "no word like it: the letter stays: \(d.text)")
d = desk { $0.words = SwipeWords([("may", 9), ("May", 8), ("mat", 1)]); $0.tap(code: shift); $0.swipe("may") }
check(d.text == "May " && Set(d.swipe.typing.choices).count == d.swipe.typing.choices.count, "one choice for may and May: \(d.swipe.typing.choices)")
d = desk { d in d.legends = french; d.swipe("again".unicodeScalars.map { fr![Int($0.value) - 0x61] }.flatMap { [$0, $0] }) }
check(d.text == "again ", "on a French Mac by its own caps: \(d.text)")
d = desk { $0.legends = greek; $0.swipe("there") }
check(d.text == "t" && d.swipe.typing.last == nil, "a layout without the letters: taps alone")
// An assistive technology's press begins none.
var session = SwipeSession()
_ = session.landed(1, on: key(19), at: 0, place: nil, board: nil, keys: LaptopKeys(), latched: [], legends: us, allowed: true)
check(session.way == nil, "no place, no swipe")

// Any hands: words with a hand's faults, choices, taps, deletes; the page is always what was meant to be there.
for scene in 0..<400 {
    var d = Desk(), want = "", mine = Rng(s: UInt64(9000 + scene))
    for _ in 0..<(2 + mine.below(8)) {
        let before = want, path = Hand.usual.swipe(letters(sorted[mine.below(600)]), &mine)
        guard letter(at: path[0]) != nil else { continue }       // it landed on caps or tab: no word, as any tap there
        d.swipe(path)
        guard let first = d.swipe.typing.last else { want = d.text; continue }
        want = before + first + " "
        check(d.text == want, "scene \(scene): \(want.debugDescription), not \(d.text.debugDescription)")
        if mine.below(3) == 0, d.swipe.typing.choices.count > 1 {
            let n = mine.below(d.swipe.typing.choices.count)
            d.choose(n); want = before + d.swipe.typing.choices[n] + " "
        }
        switch mine.below(5) {
        case 0: d.tap(0x37); d.tap(0x2C); want = want.dropLast() + ". "
        case 1: d.tap(0x2C)
        case 2: d.tap(0x2A); want = before
        case 3: d.type("ok"); d.tap(0x2C); want += "ok "
        default: break
        }
        check(d.text == want, "scene \(scene): \(want.debugDescription), not \(d.text.debugDescription)")
    }
    check(d.keys.pressed.isEmpty && d.swipe.way == nil, "scene \(scene): nothing left down")
}

// MARK: - A Debug build's recorder

let scratch = URL(fileURLWithPath: ProcessInfo.processInfo.environment["SILL_CHECK_SCRATCH"] ?? NSTemporaryDirectory() + "swipe-typing-\(getpid())")
try? FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
let kept = scratch.appendingPathComponent("swipes.jsonl"), recorder = SwipeRecorder(file: kept)
recorder.meant("nobody"); recorder.undone(); recorder.over()
for n in 0..<3 {
    recorder.swiped([CGPoint(x: 1.234, y: 2), CGPoint(x: 30, y: 40)], [77.5, 77.7501], centers: centers)
    if n == 1 { recorder.meant("there") }
    if n == 2 { recorder.undone() }
}
recorder.over(); recorder.flush()
let lines = SwipeRecord.read(read(kept.path))
check(lines.count == 3 && lines[0].meant == nil && lines[0].undone == nil && lines[1].meant == "there" && lines[2].undone == true && lines[2].meant == nil, "a line a swipe, its word only where it was said: \(lines.count)")
check(lines.first.map { $0.at == [0, 0.25] && $0.x == [1.2, 30] && $0.y == [2, 40] && $0.centers.count == 26 && $0.points[1] == CGPoint(x: 30, y: 40) } == true, "from the landing, on the board: \(lines.first?.at ?? [])")
check(!read(kept.path).contains("nobody"), "nothing without a swipe")

// MARK: - The wiring, as text

func source(_ name: String) -> String { read("iOSClient/" + name) }
let view = source("LaptopKeyboardView.swift"), glue = source("SwipeToTypeView.swift"), panel = source("HostSettingsPanel.swift"), client = source("StreamClient.swift")
let link = source("TextFieldKeyboardLink.swift"), portrait = source("PortraitStreamScreen.swift"), stream = source("StreamScreen.swift")
check(source("SwipeRecorder.swift").hasPrefix("#if DEBUG\n") && source("SwipeRecorder.swift").hasSuffix("#endif\n"), "the recorder is in no build people get")
check(view.contains("SwipeToType.allowed(switchOn: link.swipes(), field: link.field())") && portrait.contains("field: { client.textField }"), "a swipe asks the Mac's last word")
check(client.contains("textField = TextFocus(editable: false)\n        textFocusStopped = false") && client.contains("textFocusStopped = false\n        textField = TextFocus(editable: false)"),
      "a new connection and a new Mac have said nothing yet")
check(link.contains("switchOn: Self.textFieldKeyboardOn || swipeAsksTextFocus,") && link.contains("self.textField = focus.state") && link.contains("textField = TextFocus(editable: false)      // until"),
      "the Mac is asked for it, and told to stop only when neither wants it")
check(view.contains("SwipeToType.asks(switchOn: swipeOn, laptopKeyboard: now.takesPlace), initial: true)") && stream.contains("swipeAsks: { client.swipeAsksTextFocus = $0; client.updateTextFocusAsk() }"),
      "while the Duo is folded like a laptop")
check(link.components(separatedBy: "caretMoved()").count == 4 && portrait.contains("overlay.textFields.caretMoved = { [weak typing] in typing?.swipe.settled() }"), "a click, Spotlight and leaving the field end the word")
check(view.contains("swipe.settled()\n        keys.releaseAll()"), "and so does the keyboard going")
check(panel.contains("if laptopKeyboard { SwipeToTypeRows(offered: TextFocus.hostSays(client.hostTextFocus), mac: mac) }") && panel.contains("        #if DEBUG\n        if on { Footnote(text: SwipeToType.Copy.recorded) }\n        #endif"),
      "its row under Laptop Keyboard, and a test build says that it records")
check(glue.contains("actions = [\"path\": NSNull()") && portrait.contains("(swipeRow ? SwipeToType.room : 0)"), "the line and the row")

print(failures == 0 ? "swipe-typing: \(checks) checks passed" : "swipe-typing: \(failures) of \(checks) checks FAILED")
exit(failures == 0 ? 0 : 1)
