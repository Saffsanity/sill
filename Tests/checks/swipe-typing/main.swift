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
func score(_ test: [String], _ list: SwipeWords, _ hand: Hand, seed: UInt64, by matcher: SwipeMatcher = matcher) -> Score {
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
var hunt = SwipeWordHunt(), rounds: [Int] = [], questions: [String] = [], uses: [Int] = [], shares: [Int] = []
func answer(_ prefix: String) -> [String] { Array(sorted.lazy.filter { $0.lowercased().hasPrefix(prefix) }.prefix(SwipeWordHunt.full)) }
/// How many of the everyday sentences' words are among those found.
func everydayShare(_ hunt: SwipeWordHunt) -> Double {
    let have = Set(hunt.list.map { $0.word.lowercased() })
    return Double(everyday.filter { have.contains($0) }.count) / Double(everyday.count)
}
var early = 0.0, everydayWords = 0.0
while let prefix = hunt.prefix, questions.count < 25_000 {
    questions.append(prefix)
    let round = hunt.depth, use = hunt.took(answer(prefix))
    shares.append(hunt.percent)
    if use { uses.append(questions.count) }
    if hunt.depth > round { rounds.append(questions.count) }
    if use, questions.count == 26 { early = everydayShare(hunt) }
    if hunt.hasEveryday, everydayWords == 0 { everydayWords = everydayShare(hunt) }
}
check(early > 0.5 && everydayWords > 0.8, "after the 26 letters \(early) of what people write, after two letters \(everydayWords)")
check(uses.prefix(3) == [26, 100, 250] && uses.contains(702) && uses.last == questions.count && uses.count <= 16, "taken into use as they come, not at every one: \(uses)")
check(zip(shares, shares.dropFirst()).allSatisfy { $0 <= $1 } && shares.last == 100 && !shares.dropLast().contains(100), "how far it is only grows, and is 100 at the end alone")
check(questions.firstIndex(of: "th")! < 60 && questions.firstIndex(of: "zz")! > 400 && questions.firstIndex(of: "the")! < 900, "the beginnings of the commonest words first")
// Interrupted anywhere, kept and gone on with: nothing asked twice, nothing lost.
for stop in [1, 26, 27, 400, 702, 1500] {
    var one = SwipeWordHunt(), asked: [String] = []
    while let prefix = one.prefix, asked.count < 25_000 {
        if asked.count == stop { one = try! JSONDecoder().decode(SwipeWordHunt.self, from: JSONEncoder().encode(one)) }
        asked.append(prefix)
        _ = one.took(answer(prefix))
    }
    check(asked == questions && one.list.map(\.word) == hunt.list.map(\.word), "interrupted after \(stop)")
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
// How common a word is decides between ways that lie close: without it the first guess is right about two points less often
// (2026-12-30, of 2056 swipes: the usual hand's 91.2 % against 89.4 %, the sloppy one's 79.3 % against 77.3 %; of these 514 it is
// 12 and 5 swipes, and half of that is asked for). Held against each other, not against a number: the numbers above leave room for tuning, and this
// one fault hid in that room.
var deaf = matcher
deaf.tuning.rarity = 0
for (hand, more) in [(Hand.usual, 6), (.sloppy, 2)] {
    let with = score(everyday + everyday, listed, hand, seed: 5), without = score(everyday + everyday, listed, hand, seed: 5, by: deaf)
    check(with.first >= without.first + more, "\(hand.name): how common a word is counts: \(with.first) of \(with.n) right at first, without it \(without.first)")
}

// How long the words take where a question takes four times what it did on the Mac (2026-12-27: 7.7 ms for a letter, 3.7 after), a finger
// landing every `every` seconds: until the first are there, until the everyday ones are.
func asking(every: Double) -> (first: Double, everyday: Double) {
    var t = 0.0, landing = 0.0, pace = SwipeHuntPace(), first = 0.0
    for n in 0..<702 {
        while true {
            while landing <= t { pace.key(at: landing); landing += every }
            guard let wait = pace.wait(at: t) else { break }
            t += max(0.02, wait)
            if t > 600 { return (first, t) }
        }
        let took = n < 26 ? 0.031 : 0.015
        t += took + SwipeHuntPace.pause(after: took, everyday: false)
        if n == 25 { first = t }
    }
    return (first, t)
}
let still = asking(every: 1e9), trying = asking(every: 1), quick = asking(every: 0.12)
check(still.first < 3 && still.everyday < 35, "nobody types: \(still)")
check(trying.first < 3.5 && trying.everyday < 42, "somebody tries to swipe all the time: \(trying)")
check(quick.everyday < 600, "somebody types without end: \(quick)")
check(SwipeHuntPace.pause(after: 0.03, everyday: false) >= 0.06 && SwipeHuntPace.pause(after: 0.03, everyday: true) >= 0.18 && SwipeHuntPace.pause(after: 9, everyday: false) <= 0.5
      && SwipeHuntPace.pause(after: 0, everyday: true) == 0.02, "a third of the main thread at most, a seventh once the everyday words are there")
var held = SwipeHuntPace()
held.key(at: 10)
check(held.wait(at: 10.05).map { abs($0 - 0.1) < 1e-9 } == true && held.wait(at: 10.16) == nil, "a moment after a key")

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
func refusal(_ on: Bool, _ field: TextFocus, _ words: Bool = true) -> SwipeWhy? { T.refusal(switchOn: on, field: field, words: words) }
check(refusal(true, field) == nil && refusal(false, field) == .off && refusal(false, nothing, false) == .off, "by the switch")
check(refusal(true, secret) == .password && refusal(true, nothing) == .noField, "never in a password, nor outside a field")
check(refusal(true, field, false) == .noWords && refusal(true, nothing, false) == .noField, "nor before there are words")
check(T.asks(switchOn: true, laptopKeyboard: true) && !T.asks(switchOn: false, laptopKeyboard: true) && !T.asks(switchOn: true, laptopKeyboard: false),
      "the Mac looks at its fields for it only while Laptop Keyboard is there")
// Where the words show: nothing gives way for them. On the Duo folded like a laptop: the pane's foot at 456, the keys from 482.
let over = T.Place(width: 669, sides: 14, pictureFoot: 456, keys: 482)
check(over.row == CGRect(x: 14, y: 422, width: 641, height: 30), "over the lower edge of the picture, as wide as the keys: \(over.row)")
check(over.touch == CGRect(x: 0, y: 415, width: 669, height: 67), "and down to the keys all of it is theirs: \(over.touch)")
let strip = CGRect(x: 14, y: 460, width: 641, height: 49), room = CGRect(x: 0, y: 456, width: 669, height: 55.5)
let inStrip = T.Place(strip: strip, touch: room, low: 8)
check(inStrip.row == strip && inStrip.touch == room && inStrip.low == 8 && over.low == 0, "in the strip's own place with a strip")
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
for words in [T.Copy.title, T.Copy.badge, T.Copy.footnote(iPad: false), T.Copy.footnote(iPad: true), T.Copy.gettingReady, T.Copy.usable(percent: 40), T.Copy.waiting, T.Copy.ready, T.Copy.noEnglish(iPad: false), T.Copy.noEnglish(iPad: true), T.Copy.recorded, T.Copy.olderMac(mac: "Studio")] {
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
    var refusal: SwipeWhy? { T.refusal(switchOn: on, field: field, words: words.count > 0) }
    var news: [SwipeNews] = []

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
        news = []
        let f = board.frames[key.id], first = swipe.landed(touch, on: key, at: at, place: place ?? CGPoint(x: f.midX, y: f.midY), board: board, keys: keys,
                                                          latched: latched, legends: legends, refusal: refusal)
        news += swipe.takeNews()
        if !first.typed.isEmpty { send(.text(first.typed)) }
        if first.key { apply { $0.down(touch, on: key, at: at, $1) } } else { apply { keys, _ in keys.silent(touch, on: key, at: at) } }
        return touch
    }
    mutating func up(_ touch: Int) { time += 0.05; let at = time; apply { $0.up(touch, at: at, $1) }; swipe.left(touch); news += swipe.takeNews() }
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
            if !slid, !board.holds(key, at: p) { swipe.slid(touch); apply { keys, _ in keys.slid(touch) }; slid = true }
        }
        defer { news += swipe.takeNews() }
        guard lifts else { return }
        if slid {
            let out = swipe.lifted(touch, at: path.last!, time: time, words: words, refusal: refusal)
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
// The landing's capital is on the Mac already, so the word above comes out right whatever the swipe thinks it typed; the other
// choices are written new, and have their capital only by what the landing typed.
d = desk { $0.tap(code: shift); $0.swipe("there") }
check(d.swipe.typing.choices.count == 3 && d.swipe.typing.choices.allSatisfy { $0.first?.isUppercase == true }, "and each of the choices has it: \(d.swipe.typing.choices)")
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
    let out = d.swipe.lifted(t, at: path.last!, time: d.time, words: listed, refusal: d.refusal)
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
_ = session.landed(1, on: key(19), at: 0, place: nil, board: nil, keys: LaptopKeys(), latched: [], legends: us, refusal: nil)
check(session.way == nil, "no place, no swipe")

// Every way a swipe ends in nothing says which it was, a tap says nothing.
func news(_ change: (inout Desk) -> Void) -> [SwipeNews] { desk(change).news }
func path(_ word: String) -> [CGPoint] { var r = Rng(s: 3); return straight.swipe(letters(word), &r) }
check(news { $0.swipe("there") } == [.landed, .swipes, .word], "a word: \(news { $0.swipe("there") })")
check(news { $0.tap(0x17) } == [.landed] && news { $0.on = false; $0.tap(0x17) } == [.landed], "a tap")
check(news { $0.on = false; $0.swipe("there") } == [.landed, .nothing(.off)], "off")
check(news { $0.words = SwipeWords([]); $0.swipe("there") } == [.landed, .swipes, .nothing(.noWords)], "no list yet")
check(news { $0.words = SwipeWords([]); $0.tap(0x17) } == [.landed], "a tap before there is a list")
check(desk { $0.words = SwipeWords([]); $0.swipe("there") }.text == "t", "the letter stays")
check(news { $0.field = nothing; $0.swipe("there") } == [.landed, .nothing(.noField)], "no field")
check(news { $0.field = secret; $0.swipe("there") } == [.landed, .nothing(.password)], "a password")
check(news { $0.legends = greek; $0.swipe("there") } == [.landed, .nothing(.noLetters)] || news { $0.legends = greek; $0.swipe("there") } == [.landed, .nothing(.notALetter)], "a Greek layout")
check(news { $0.legends = greek; $0.swipe("so") } == [.landed, .nothing(.noLetters)], "a letter on a Greek layout: \(news { $0.legends = greek; $0.swipe("so") })")
check(news { d in let f = board.frames[key(UInt16(0x1E)).id]; d.swipe([CGPoint(x: f.midX, y: f.midY)] + path("there")) } == [.landed, .nothing(.notALetter)], "from 1")
check(news { $0.tap(code: cmd); $0.swipe("there") } == [.landed, .nothing(.chord)] && news { $0.tap(code: .fn); $0.swipe("there") } == [.landed, .nothing(.chord)], "with cmd, with fn")
check(news { let a = $0.down(key(0)); $0.swipe("there"); _ = a } == [.landed, .nothing(.twoFingers)], "another finger was there")
check(news { d in
    let p = path("there"), t = d.down(key(19), at: p[0]), o = d.down(key(14))
    d.move(t, along: p, from: key(19)); _ = o
} == [.landed, .nothing(.twoFingers)], "another lands before it leaves its key")
check(news { d in
    let p = path("there"), t = d.down(key(19), at: p[0])
    d.move(t, along: Array(p.prefix(p.count / 2)), from: key(19), lifts: false)
    _ = d.down(key(14))
} == [.landed, .nothing(.twoFingers)] || news { d in
    let p = path("there"), t = d.down(key(19), at: p[0])
    d.move(t, along: Array(p.prefix(p.count / 2)), from: key(19), lifts: false)
    _ = d.down(key(14))
} == [.landed, .nothing(.twoFingers), .landed], "another lands while it swipes")
check(news { $0.swipe(Array(repeating: path("there")[0], count: 400) + path("there")) } == [.landed, .nothing(.rested)], "it stayed on its key first")
check(news { d in let t = d.down(key(19)); d.move(t, along: Array(repeating: centers[19], count: 9), from: key(19), seconds: 2) } == [.landed], "a key only held")
check(news { $0.swipe(path("there") + [CGPoint(x: 200, y: floor + 30)]) } == [.landed, .swipes, .nothing(.leftKeys)], "to the trackpad")
check(news { $0.swipe([centers[0], CGPoint(x: caps[16].minX - 20, y: 60), CGPoint(x: 5, y: 150)]) } == [.landed, .nothing(.oneLetter)], "no second letter")
check(news { $0.words = few; $0.swipe("jump") } == [.landed, .swipes, .nothing(.noMatch)], "no word like it")
check(news { d in
    let c = centers[19], t = d.down(key(19))
    d.move(t, along: (0..<(SwipeSession.longest + 50)).map { CGPoint(x: c.x + 80 * cos(Double($0) / 9), y: c.y + 40 + 40 * sin(Double($0) / 9)) }, from: key(19))
} == [.landed, .swipes, .nothing(.tooLong)], "circles")
for (how, why) in [("taken", SwipeWhy.taken), ("moved", .cursorMoved), ("gone", .keysGone)] {
    let said = news { d in
        let p = path("there"), t = d.down(key(19), at: p[0])
        d.move(t, along: p, from: key(19), lifts: false)
        if how == "taken" { d.swipe.taken(t) } else { d.swipe.settled(why) }
        d.move(t, along: [p.last!], from: key(19))
    }
    check(said == [.landed, .swipes, .nothing(why)], "\(how): \(said)")
}
check(news { d in
    let p = path("there"), t = d.down(key(19), at: p[0])
    d.move(t, along: p, from: key(19), lifts: false)
    d.field = secret
    _ = d.swipe.lifted(t, at: p.last!, time: d.time, words: listed, refusal: d.refusal)
    d.news += d.swipe.takeNews()
} == [.landed, .swipes, .nothing(.password)], "a password by the lift")
check(news { $0.swipe("there"); $0.swipe.settled(); $0.news += $0.swipe.takeNews() } == [.landed, .swipes, .word], "a click after a word is no cause")

// The lines of it: how it stands, the first of each, each cause once, the counts.
var diary = SwipeDiary()
check(diary.took(.landed) == nil && diary.gone() == nil, "nothing before the keys are up")
let upLine = diary.shown(list: 29768, field: field, missed: [])
check(upLine == "Swipe to Type: the keys are up; 29768 words; the Mac's cursor is in a text field; fingers reach the keys." && diary.open, upLine)
check(diary.took(.landed) != nil && diary.took(.landed) == nil && diary.took(.swipes) != nil && diary.took(.swipes) == nil && diary.took(.word) != nil && diary.took(.word) == nil, "the first of each")
check(diary.took(.nothing(.off)) == nil && diary.took(.nothing(.rested)) == "Swipe to Type: no word from a finger that left its key: it stayed on its first key too long." && diary.took(.nothing(.rested)) == nil
      && diary.took(.nothing(.noMatch)) != nil, "each cause once, the switch never")
let goneLine = diary.gone()
check(goneLine == "Swipe to Type: the keys are gone; fingers 2, swipes 2, words 2; none: rested 2, noMatch 1." && diary.gone() == nil && !diary.open, goneLine ?? "nil")
let bareLine = diary.shown(list: nil, field: nothing, missed: ["q _UIHostingView<SomethingWithAVeryLongNameOfItsOwnThatGoesOn>", "g X", "z Y"])
check(bareLine.contains("no words yet") && bareLine.contains("in no text field") && bareLine.contains("NOT THE KEYS under a finger: q _UI") && bareLine.contains(", g X") && !bareLine.contains("z Y") && bareLine.count <= 200, bareLine)
check(diary.gone() == "Swipe to Type: the keys are gone; fingers 0, swipes 0, words 0.", "no finger is news too")
check(diary.shown(list: 1, field: secret, missed: []).contains("in a password field"), "a password field")
for why in SwipeWhy.allCases {
    var one = SwipeDiary()
    _ = one.shown(list: 1, field: field, missed: [])
    check((one.took(.nothing(why)) ?? "").count <= 200, "a line the Mac cuts: \(why)")
}
check(Set(SwipeWhy.allCases.map(\.words)).count == SwipeWhy.allCases.count, "no two causes alike")

// The three words as they show.
var shelf = SwipeShelf(), typed = SwipeTyping()
shelf.follow(typed, swiping: true, at: 0)
check(shelf == SwipeShelf(), "nothing swiped, nothing shows")
_ = typed.swiped(["so", "do", "go"], typed: "s", capitals: false)
shelf.follow(typed, swiping: true, at: 10); shelf.follow(typed, swiping: false, at: 11)
check(shelf.words == ["so", "do", "go"] && shelf.chosen == 0 && shelf.live && shelf.until == 10 + SwipeShelf.stays, "from the lift, for \(SwipeShelf.stays) s")
_ = typed.choose(2)
shelf.follow(typed, swiping: false, at: 14)
check(shelf.chosen == 2 && shelf.until == 14 + SwipeShelf.stays, "a tap on one, and the time again")
var gone = shelf
gone.due(at: 19.9)
check(gone == shelf, "not before its time")
gone.due(at: 20)
check(gone.words.isEmpty && !gone.live && gone.until == nil, "then what is under them comes back")
gone.follow(typed, swiping: false, at: 21)
check(gone.words.isEmpty && typed.last == "go", "and they stay away, though one delete still takes the word")
_ = typed.tapped(.types("a"))
var next = shelf
next.follow(typed, swiping: true, at: 15)
check(next.words == ["so", "do", "go"] && !next.live && next.until == nil, "still there under the next swipe, deaf")
next.follow(typed, swiping: false, at: 15.1)
check(next.words.isEmpty, "a tap was all it was")
shelf.follow(typed, swiping: false, at: 15)
check(shelf.words.isEmpty && !shelf.live, "a click, another field, another key: gone at once")
_ = typed.swiped(["so"], typed: "s", capitals: false)
next.follow(typed, swiping: true, at: 16)
check(next.words == ["so"] && next.live, "the next word")

// A swipe before there are words says so where they would be, a slip or a tap does not.
var wait = SwipeShelf()
wait.follow(SwipeTyping(), swiping: false, news: [.landed, .nothing(.rested)], complete: false, at: 0)
check(!wait.shows, "no swipe, no word of it")
wait.follow(SwipeTyping(), swiping: true, news: [.nothing(.noWords)], complete: false, at: 1)
wait.follow(SwipeTyping(), swiping: false, news: [], complete: false, at: 1)
check(wait.shows && wait.waiting && wait.words.isEmpty && wait.until == 4, "still getting the words ready")
var over3 = wait
over3.due(at: 4)
check(!over3.shows && !over3.waiting, "for three seconds")
over3 = wait
over3.follow(SwipeTyping(), swiping: true, news: [.landed], complete: false, at: 2)
check(!over3.shows, "or until the next finger")
over3 = wait
over3.follow(typed, swiping: false, news: [.word], complete: false, at: 2)
check(over3.words == ["so"] && !over3.waiting && over3.live, "a word takes its place")
var match = SwipeShelf()
match.follow(SwipeTyping(), swiping: false, news: [.nothing(.noMatch)], complete: true, at: 0)
check(!match.shows, "no word like it, with every word there: nothing to wait for")
match.follow(SwipeTyping(), swiping: false, news: [.nothing(.noMatch)], complete: false, at: 0)
check(match.waiting, "with more to come: they are still coming")
check(T.Copy.waiting == "Still getting the words ready", "the words of it")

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
// A Mac writes no file under complete protection while its screen is locked (Cocoa's 513 over EPERM, seen 2026-12-30 as
// the checks ran by night), so this recorder takes none; what a device's own takes is said apart.
check(SwipeRecorder.protection == .completeFileProtection, "a device's swipes are kept under its lock")
let kept = scratch.appendingPathComponent("swipes.jsonl"), recorder = SwipeRecorder(file: kept, options: [])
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
check(view.contains("SwipeToType.refusal(switchOn: link.swipes(), field: link.field(), words: SwipeWordBook.shared.words != nil)") && portrait.contains("field: { client.textField }"), "a swipe asks the Mac's last word")
check(client.contains("textField = TextFocus(editable: false)\n        textFocusPlaces = false\n        textFocusStopped = false") && client.contains("textFocusStopped = false\n        textField = TextFocus(editable: false)"),
      "a new connection and a new Mac have said nothing yet")
check(link.contains("switchOn: Self.textFieldKeyboardOn || swipeAsksTextFocus || places,") && link.contains("self.textField = focus.state") && link.contains("textField = TextFocus(editable: false)      // until"),
      "the Mac is asked for it, and told to stop only when neither wants it")
check(view.contains("SwipeToType.asks(switchOn: swipeOn, laptopKeyboard: now.takesPlace), initial: true)") && stream.contains("swipeAsks: { client.swipeAsksTextFocus = $0; client.updateTextFocusAsk() }"),
      "while the Duo is folded like a laptop")
check(link.components(separatedBy: "caretMoved()").count == 4 && portrait.contains("overlay.textFields.caretMoved = { [weak typing] in typing?.swipe.settled() }"), "a click, Spotlight and leaving the field end the word")
check(view.contains("swipe.gone()\n        keys.releaseAll()") && glue.contains("over(.keysGone)\n        show(SwipeShelf())"), "and so does the keyboard going")
check(panel.contains("Rows { one(.swipeToType) }.padding(.top, 10)\n                SwipeToTypeNotes(offered: TextFocus.hostSays(client.hostTextFocus), mac: mac)") && panel.contains("        #if DEBUG\n        if on { Footnote(text: SwipeToType.Copy.recorded) }\n        #endif"),
      "its row under Laptop Keyboard, and a test build says that it records")
check(glue.contains("actions = [\"path\": NSNull()") && portrait.contains(".frame(height: laptop ? LaptopKeyboard.height(keys: key) : nil, alignment: .top)") && portrait.contains("return LaptopKeyboardView(typing: typing"),
      "the keys and the trackpad are where they are without it")
check(portrait.components(separatedBy: "SwipeWordsOver(desk: typing.swipe").count == 2 && glue.contains("DragGesture(minimumDistance: 0)") && glue.contains("guard shelf.live else { return SwipeTyping.Out() }"),
      "the words over them, and a miss is nobody's")
// The Mac's log is told.
check(portrait.contains("note: { client.noteForMac($0) })") && stream.contains("note: { [weak client] in client?.noteForMac($0) }") && view.contains("SwipeWordBook.shared.tell = note") && view.contains("typing.swipe.tell = link.note"),
      "the lines go to the Mac's log")
check(view.contains("hit === self ? nil") && view.components(separatedBy: "tellUp()").count == 4 && view.contains("typing?.swipe.taken(finger.id)") && view.contains("swipe.slid(touch)\n"), "how things stand as the keys come up, and at a finger")
check(panel.contains("case .usable(let percent) = book.state { Footnote(text: SwipeToType.Copy.usable(percent: percent)) }"), "Settings says how far it is")
// The words are kept on the way: with every part taken into use, when the switch goes off, and gone on with.
check(glue.contains("Self.keep(sofar, in: part)") && glue.contains("Self.keep(hunt.now, in: hunt.file)") && glue.contains("from: kept.part ?? SwipeWordHunt()") && glue.contains("self.hunt = nil                 // one owner"),
      "what is found is kept through an interruption")
check(glue.contains("refusal == nil || refusal == .noWords, let way = record") && glue.components(separatedBy: "SwipeRecorder.shared.over()").count == 3, "a test build keeps the swipes from before there were words too")
for state in ["gettingReady", "ready", "noEnglish"] { check(panel.contains("book.state == .\(state) { Footnote(text: SwipeToType.Copy.\(state)"), "Settings says \(state)") }

print(failures == 0 ? "swipe-typing: \(checks) checks passed" : "swipe-typing: \(failures) of \(checks) checks FAILED")
exit(failures == 0 ? 0 : 1)
