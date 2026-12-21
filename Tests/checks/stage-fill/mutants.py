"""Mutants of Fill the Picture's rule and words (issue #518): each changes one checked file in one place, is compiled with
the check as one module (../module.py) and must make the check fail.
usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import module

F = "Sources/SillHost/StageFill.swift"
W = "Sources/StreamProtocol/FillPictureWords.swift"
M = [
    # What is asked next.
    ("Q1 an answer larger than the picture left at its bars", F, "            if !kept { return Self.size(picture: picture, holding: took, most: most).map { go(.filled, $0) } }\n", "            if !kept { return nil }\n"),
    ("Q2 a kept size taken for the app's least at once", F, "            if !kept { return Self.size(", "            if kept || !kept { return Self.size("),
    ("Q3 a kept size left at its bars", F, "            return Self.size(picture: picture, holding: took, most: probe).map { go(.probe, $0) }\n", "            return nil\n"),
    ("Q4 a probe may ask for a new display", F, "holding: took, most: probe).map { go(.probe, $0) }", "holding: took, most: most).map { go(.probe, $0) }"),
    ("Q5 an app that took the probe left there", F, "return kept ? go(.last, picture) : go(.again, picture)", "return kept ? go(.last, picture) : nil"),
    ("Q6 one that answered nothing left asked for the probe", F, "return kept ? go(.last, picture) : go(.again, picture)", "return kept ? nil : go(.again, picture)"),
    ("Q7 the probe again and again", F, "            guard ask == .picture else { return nil }                 // it kept the probe's size, the picture's shape already\n", ""),
    ("Q8 no second try of the filled size", F, "            return kept && !Self.same(took, asked) ? go(.retry, asked) : nil\n", "            return nil\n"),
    ("Q9 a second try of a size it has", F, "return kept && !Self.same(took, asked) ? go(.retry, asked) : nil", "return kept ? go(.retry, asked) : nil"),
    ("Q10 a filled size asked for without end", F, "            return kept && !Self.same(took, asked) ? go(.retry, asked) : nil\n        case .retry, .last:\n            return nil\n",
     "            return kept && !Self.same(took, asked) ? go(.retry, asked) : nil\n        case .retry:\n            return Self.same(took, asked) ? nil : go(.retry, asked)\n        case .last:\n            return nil\n"),
    ("Q11 the size asked never kept", F, "        self.ask = ask\n        asked = size\n", "        self.ask = ask\n"),
    ("Q12 no longer look at a kept size", F, "ask == .picture && Self.same(had, took) && Self.size(", "false && Self.same(had, took) && Self.size("),
    ("Q13 a longer look at every size", F, "        ask == .picture && Self.same(had, took) && Self.size(picture: picture, holding: took, most: probe) != nil\n", "        true\n"),
    # The filled size.
    ("Z1 a size smaller on a side counts as a least", F, "guard window.width > picture.width + tolerance || window.height > picture.height + tolerance,\n              let filled", "guard !same(window, picture),\n              let filled"),
    ("Z2 only a least width", F, "guard window.width > picture.width + tolerance || window.height > picture.height + tolerance,\n              let filled", "guard window.width > picture.width + tolerance,\n              let filled"),
    ("Z3 only a least height", F, "guard window.width > picture.width + tolerance || window.height > picture.height + tolerance,\n              let filled", "guard window.height > picture.height + tolerance,\n              let filled"),
    ("Z4 no tolerance", F, "static let tolerance: CGFloat = 2", "static let tolerance: CGFloat = 0"),
    ("Z5 a wide tolerance", F, "static let tolerance: CGFloat = 2", "static let tolerance: CGFloat = 20"),
    ("Z6 past the room there is", F, "              filled.width <= most.width, filled.height <= most.height, !same(filled, window) else { return nil }\n", "              !same(filled, window) else { return nil }\n"),
    ("Z7 past its height", F, "filled.width <= most.width, filled.height <= most.height, ", "filled.width <= most.width, "),
    ("Z8 the picture's shape asked for again", F, ", !same(filled, window) else { return nil }", " else { return nil }"),
    ("Z9 any larger window fills", F, "        return same(shape, size)\n", "        return true\n"),
    ("Z10 a window of the picture's size fills by being larger", F, "        guard size.width > picture.width + tolerance || size.height > picture.height + tolerance,\n              let shape", "        guard size.width > 0,\n              let shape"),
    # The hold.
    ("H1 lost forever, filled forever", F, "            return lost < Self.most\n", "            return true\n"),
    ("H2 given up at the first loss", F, "static let most = 2", "static let most = 1"),
    ("H3 a loss long after counts", F, "lost = now - since < Self.soon ? lost + 1 : 0", "lost += 1"),
    ("H4 losses never add up", F, "lost = now - since < Self.soon ? lost + 1 : 0", "lost = now - since < Self.soon ? 1 : 0"),
    ("H5 a restart starts its time again", F, "            if filled == nil || left == nil || !StageFill.same(left!, filled!) { since = now }\n", "            since = now\n"),
    ("H6 another picture held too", F, "guard window == self.window, StageFill.same(picture, self.picture) else { return true }", "guard window == self.window else { return true }"),
    ("H7 another window held too", F, "guard window == self.window, StageFill.same(picture, self.picture) else { return true }", "guard StageFill.same(picture, self.picture) else { return true }"),
    ("H8 the line at every restart", F, "gaveUp = lost == Self.most", "gaveUp = lost >= 0"),
    ("H9 a size that does not fill counts as given", F, "let filled = StageFill.fills(size, picture: picture) ? size : nil", "let filled: CGSize? = size"),
    # The room.
    ("R1 no room left", F, "holding: CGSize(width: min(window.width, commonLeast.width), height: min(window.height, commonLeast.height)),", "holding: picture,"),
    ("R2 room round a large window whole", F, "holding: CGSize(width: min(window.width, commonLeast.width), height: min(window.height, commonLeast.height)),", "holding: window,"),
    ("R3 a smaller common least", F, "static let commonLeast = CGSize(width: 800, height: 600)", "static let commonLeast = CGSize(width: 640, height: 480)"),
    # The words.
    ("W1 no word on the text's size", W, "to fill it. The text stays the same size.\"", "to fill it.\""),
    ("W2 the switch off says what on does", W, "        on ? ", "        !on ? "),
    ("W3 a straight apostrophe", W, "your device’s picture", "your device's picture"),
    ("W4 title case on the Mac", W, "macSwitch = \"Fill the picture\"", "macSwitch = \"Fill the Picture\""),
    ("W5 the log without the app", F, "\"Fill the Picture: \\(app) is at least", "\"Fill the Picture: the window is at least"),
]
sys.exit(0 if module.mutate("stage-fill", M, sys.argv[1]) else 1)
