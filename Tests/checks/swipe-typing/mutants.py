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
    ("the letters not looked for", M, "cost += row.min() ?? 0", "cost += 0"),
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
    ("without the switch", T, "{ switchOn && field.editable && !field.secure }", "{ field.editable && !field.secure }"),
    ("in a password", T, "{ switchOn && field.editable && !field.secure }", "{ switchOn && field.editable }"),
    ("outside a field", T, "{ switchOn && field.editable && !field.secure }", "{ switchOn && !field.secure }"),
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
    ("a finger beside it swipes on", T, "        way = nil                                           // another", "        // another"),
    ("a shortcut's delete takes the word", T, "            if chord { return .other }\n", ""),
    ("fn is no chord", T, " || keys.functionOn\n", "\n"),
    ("shift held is another finger", T, "return LaptopKeyboard.flag(usage) == .shift }", "return LaptopKeyboard.flag(usage) == .command }"),
    ("any finger may be down", T, "let alone = keys.pressed.allSatisfy { id in", "let alone = keys.pressed.isEmpty || keys.pressed.contains { id in _ = id; return true } || keys.pressed.allSatisfy { id in"),
    ("not asked again as it lifts", T, "guard allowed, let way = swiping(touch)", "guard let way = swiping(touch)"),
    ("circles for ever", T, "if at.points.count >= Self.longest || way", "if way"),
    ("shift's letter is small", T, "typed: shift || capitals ? pair.shifted : pair.bare", "typed: pair.bare"),
    ("the line before it swipes", T, "way?.touch == touch && way?.gate.verdict == .swipe ? way : nil", "way?.touch == touch ? way : nil"),
    # The recorder
    ("the meant word lost", R, "func meant(_ word: String) { last?.meant = word }", "func meant(_ word: String) { }"),
    ("nothing says it was undone", R, "        last?.undone = true\n", ""),
    ("the time of day in it", R, "(($0 - start) * 1000)", "($0 * 1000)"),
    ("in every build", R, "#if DEBUG\nimport CoreGraphics", "#if true\nimport CoreGraphics"),
]
if len(sys.argv) > 2: MUTANTS = [m for m in MUTANTS if " ".join(sys.argv[2:]) in m[0]]
sys.exit(0 if module.mutate("swipe-typing", MUTANTS, sys.argv[1]) else 1)
