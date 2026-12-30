"""Swipe to Type's mutants (SwipeWords, SwipeMatcher, SwipeToType, SwipeRecorder): each must compile and make swipe-typing/main.swift fail.
usage: mutants.py ROOT [WORDS of a mutant's name]"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
W, M, T, R = ("iOSClient/Swipe%s.swift" % n for n in ("Words", "Matcher", "ToType", "Recorder"))
MUTANTS = [
    # The words
    ("accents not folded", W, "[.diacriticInsensitive, .caseInsensitive]", "[.caseInsensitive]"),
    ("one letter is a word", W, "return out.count >= 2 ? out : nil", "return out.isEmpty ? nil : out"),
    ("rare before common", W, "$0.count != $1.count ? $0.count > $1.count : $0.word < $1.word }\n        letters", "$0.count != $1.count ? $0.count < $1.count : $0.word < $1.word }\n        letters"),
    ("written as it is swiped", W, "{ written[i] = k.word }", "{ }"),
    ("a count below nothing", W, "let count = Double(part[1]), count > 0 else", "let count = Double(part[1]) else"),
    ("three letters under every two", W, "depth == 1 || words.count >= Self.full", "depth == 1 || words.count >= 0"),
    ("no two letters after a short answer", W, "depth == 1 || words.count >= Self.full", "words.count >= Self.full"),
    ("the place says nothing", W, "/ pow(6, Double(depth)) / Double(place + 1)", "/ pow(6, Double(depth))"),
    ("the length says nothing", W, "1e9 / pow(6, Double(depth)) / Double(place + 1)", "1e9 / Double(place + 1)"),
    ("Or for or", W, "            words[word] = nil\n", ""),
    ("or as rare as it was", W, "words[small] = max(twin, count)", "words[small] = twin"),
    ("no Friday", W, "{ words[word] = 1e9 / pow(6, 3) / 2 }", "{ }"),
    # The matcher
    ("the ways not compared", M, "cost += tuning.way * apart", "cost += 0 * apart"),
    # Not here since 2026-12-30: "the letters not looked for" (cost += row.min() ?? 0 taken out). No case can tell: without it the
    # hands' first guesses are right 97.8, 91.6 and 80.1 % of the time against 98.0, 91.2 and 79.3 %, and among three 100.0, 99.0
    # and 93.9 % against 100.0, 99.3 and 94.0 %. Whether that part of the cost earns its place is for real swipes to say.
    ("the letters in any order", M, "least = min(least, row[j]); row[j] = least", "least = min(least, row[j]); row[j] = row[0]"),
    ("how common is not counted", M, "/ 4 * tuning.rarity", "/ 4 * 0"),
    ("only the key it landed on", M, "let firsts = near(points[0]), lasts", "let firsts = Array(near(points[0]).sorted { hypot(centers[$0].x - points[0].x, centers[$0].y - points[0].y) < hypot(centers[$1].x - points[0].x, centers[$1].y - points[0].y) }.prefix(1)), lasts"),
    ("the best last", M, "best.firstIndex { cost < $0.cost }", "best.firstIndex { cost > $0.cost }"),
    # Swipe or slip
    ("a slip is a swipe", M, "static let off: CGFloat = 14", "static let off: CGFloat = 2"),
    ("a swipe from any distance off", M, "static let off: CGFloat = 14", "static let off: CGFloat = 60"),
    ("the trackpad is the keyboard", M, "        if point.y > floor { verdict = .never; return }\n", ""),
    ("a shortcut swipes", M, "letter && !chord && alone", "letter && alone"),
    ("two hands swipe", M, "letter && !chord && alone", "letter && !chord"),
    ("any key swipes", M, "letter && !chord && alone", "!chord && alone"),
    ("a held key swipes", M, "            if time - landed > Self.start { verdict = .never }\n", ""),
    ("no letter needed", M, "        if letter { verdict = .swipe }", "        verdict = .swipe"),
    ("another finger changes nothing", M, "mutating func another() { verdict = .never }", "mutating func another() { }"),
    # The rules
    ("on by itself", T, "static let defaultOn = false", "static let defaultOn = true"),
    ("without the switch", T, "        if !switchOn { return .off }\n", ""),
    ("in a password", T, "        if field.secure { return .password }\n", ""),
    ("outside a field", T, "        if !field.editable { return .noField }\n", ""),
    ("no word that there are no words", T, "return words ? nil : .noWords", "return nil"),
    # Where the words show
    ("the words under the pane's foot", T, "y: pictureFoot - Self.lift - Self.height", "y: pictureFoot - Self.lift"),
    ("a miss reaches the picture", T, "height: max(row.maxY, keys) - row.minY + Self.miss", "height: Self.height"),
    ("they never go", T, "(words, live, waiting, self.until) = ([], false, false, nil)", ""),
    ("they come back by themselves", T, "} else if typing != last {", "} else {"),
    ("they flash between two swipes", T, "            if !swiping { words = [] }\n", "            words = []\n"),
    ("they stay after the next key", T, "            if !swiping { words = [] }\n", ""),
    ("a tap on the old ones", T, "            live = false\n", ""),
    # What the Mac's log is told
    ("a cause at every finger", T, "return none[why] == 1 ? Self", "return true ? Self"),
    ("every finger a line", T, "return landed == 1 ? Self", "return true ? Self"),
    ("no counts", T, 'none[why].map { "\\(why.rawValue) \\($0)" }', 'none[why].map { _ in why.rawValue }'),
    ("a tap is a cause", T, "            refused[touch] = refusal\n", "            refused[touch] = refusal\n            slid(touch)\n"),
    ("a slip says nothing", T, "if let why = refused.removeValue(forKey: touch) { news.append(.nothing(why)) }", "refused[touch] = nil"),
    ("no word is a word", T, "guesses.isEmpty ? .nothing(.noMatch) : .word", ".word"),
    ("iOS's taking is silent", T, "if swiping(touch) != nil { news.append(.nothing(.taken)) }", ""),
    ("a click is silent", T, "if let way, swiping(way.touch) != nil { news.append(.nothing(why)) }", ""),
    ("one letter is silent", T, "            news.append(.nothing(.oneLetter))\n", ""),
    ("the trackpad is a rest", T, "if place.y > at.gate.floor { news.append(.nothing(.leftKeys)) } else { refused", "if place.y < 0 { news.append(.nothing(.leftKeys)) } else { refused"),
    ("a second finger is silent", T, "if way.gate.verdict == .swipe { news.append(.nothing(.twoFingers)) } else { refused[way.touch] = .twoFingers }", "if way.gate.verdict == .swipe { news.append(.nothing(.twoFingers)) }"),
    # How fast the words are asked for
    ("the list waits while he tries", W, "static let afterKey = 0.15", "static let afterKey = 1.0"),
    ("a typist holds it for ever", W, "guard now < until, now - from < Self.longest else", "guard now < until else"),
    ("a key waits for a question", W, "until = max(until, time + Self.afterKey)", "until = time"),
    ("the list takes the main thread", W, "min(0.5, max(0.008, took * 2))", "0.001"),
    ("the everyday words come as slowly as the rare", W, "min(0.5, max(0.008, took * 2))", "min(0.5, max(0.02, took * 6))"),
    ("the rare ones in a hurry", W, "min(0.5, max(0.02, took * 6)) :", "min(0.5, max(0.008, took * 2)) :"),
    ("a to z whatever they begin", W, "(commonest(next), [], 0)", "(next, [], 0)"),
    ("the rarest first", W, "$0.1 != $1.1 ? $0.1 > $1.1", "$0.1 != $1.1 ? $0.1 < $1.1"),
    ("used only as a round ends", W, "return asked == 100 || asked == 250 || percent / 10 > tenth }", "return false }"),
    ("used at every answer", W, "return asked == 100 || asked == 250 || percent / 10 > tenth }", "return true }"),
    ("done before it is", W, "prefix == nil ? 100 : min(99, asked * 100 / max(1, total))", "min(100, asked * 100 / 4000)"),
    ("a swipe before the words is silent", T, "if let refusal, refusal != .noWords {", "if let refusal {"),
    ("nothing says the words are coming", T, "news.contains(.nothing(.noWords)) || !complete", "!complete"),
    ("no such word, wait for ever", T, "!complete && news.contains(.nothing(.noMatch))", "news.contains(.nothing(.noMatch))"),
    ("it says so for good", T, "(words, live, waiting, self.until) = ([], false, false, nil)", "(words, live, self.until) = ([], false, nil)"),
    ("it says so under the next finger", T, "        if news.contains(.landed) { waiting = false }\n", ""),
    ("the Mac asked while the Duo is flat", T, "{ switchOn && laptopKeyboard }", "{ switchOn }"),
    ("a letter missing", T, "all.count == 26 ? all : nil", "all"),
    ("every key a letter", T, "(0x61...0x7A).contains(c) else", "c > 0 else"),
    # What goes to the Mac
    ("no capitals after shift", T, "guard let first = typed.first, first.isUppercase else { return word }", "return word"),
    ("caps make one capital", T, "if capitals { return word.uppercased() }", ""),
    ("the same word twice", T, "if !words.contains(word), words.count", "if words.count"),
    ("a wrong letter stays", T, "Out(back: typed.count, text: word + \" \")", "Out(text: word + \" \")"),
    ("the letter typed twice", T, "Out(text: word.dropFirst(typed.count) + \" \")", "Out(text: word + \" \")"),
    ("a choice leaves the space", T, "Out(back: old.count - same + 1,", "Out(back: old.count - same,"),
    ("a choice forgets which", T, "        chosen = place\n", ""),
    ("a comma keeps the space", T, "Self.closes.contains(s) ? 1 : 0", "0"),
    ("every key closes up", T, "Self.closes.contains(s) ? 1 : 0", "1"),
    ("the space bar adds one", T, "case .types(\" \"): return Out(key: false)", "case .types(\" \"): return Out()"),
    ("a delete leaves the space's letter", T, "Out(back: word.count + 1, key: false)", "Out(back: word.count, key: false)"),
    ("a delete deletes one more", T, "Out(back: word.count + 1, key: false)", "Out(back: word.count + 1)"),
    ("shift ends the word", T, "guard let word = last, key != .modifier else", "guard let word = last else"),
    ("the word open for good", T, "        settled()\n        switch key {", "        switch key {"),
    ("backspaces after the text", T, 'String(repeating: "\\u{8}", count: back) + text', 'text + String(repeating: "\\u{8}", count: back)'),
    # The fingers
    ("a finger beside it swipes on", T, "        way = nil\n        let active", "        let active"),
    ("a shortcut's delete takes the word", T, "            if chord { return .other }\n", ""),
    ("fn is no chord", T, " || keys.functionOn\n", "\n"),
    ("shift held is another finger", T, "return LaptopKeyboard.flag(usage) == .shift }", "return LaptopKeyboard.flag(usage) == .command }"),
    ("any finger may be down", T, "let alone = keys.pressed.allSatisfy { id in", "let alone = keys.pressed.isEmpty || keys.pressed.contains { id in _ = id; return true } || keys.pressed.allSatisfy { id in"),
    ("not asked again as it lifts", T, "guard refusal == nil, let words else", "guard let words else"),
    ("circles for ever", T, "if at.points.count >= Self.longest, way != nil {", "if at.points.isEmpty {"),
    ("shift's letter is small", T, "typed: shift || capitals ? pair.shifted : pair.bare", "typed: pair.bare"),
    ("the line before it swipes", T, "way?.touch == touch && way?.gate.verdict == .swipe ? way : nil", "way?.touch == touch ? way : nil"),
    # The recorder
    ("the meant word lost", R, "func meant(_ word: String) { last?.meant = word }", "func meant(_ word: String) { }"),
    ("nothing says it was undone", R, "        last?.undone = true\n", ""),
    ("the time of day in it", R, "(($0 - start) * 1000)", "($0 * 1000)"),
    # Not here since 2026-12-30: "in every build" (the recorder's #if DEBUG made #if true). main.swift reads the recorder's file
    # as text, from the tree; a mutant is compiled from a changed copy, which that reading never sees. The case itself stands
    # ("the recorder is in no build people get").
    ("a device's swipes not under its lock", R, "Data.WritingOptions = .completeFileProtection", "Data.WritingOptions = []"),
]
if len(sys.argv) > 2: MUTANTS = [m for m in MUTANTS if " ".join(sys.argv[2:]) in m[0]]
sys.exit(0 if module.mutate("swipe-typing", MUTANTS, sys.argv[1]) else 1)
