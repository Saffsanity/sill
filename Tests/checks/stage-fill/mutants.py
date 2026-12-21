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
    ("Q1 an answer larger than the picture left at its bars", F, "            if answered { return Self.size(picture: picture, holding: took, most: most).map { go(.filled, $0) } }\n            guard ask == .picture, kept", "            guard ask == .picture, kept"),
    ("Q2 a kept size taken for the app's least at once", F, "            if answered { return Self.size(picture: picture, holding: took, most: most).map { go(.filled, $0) } }\n            guard ask == .picture, kept", "            if answered || kept { return Self.size(picture: picture, holding: took, most: most).map { go(.filled, $0) } }\n            guard ask == .picture, kept"),
    ("Q3 a kept size left at its bars", F, "            return Self.probe(picture: picture, kept: took, room: probe).map { go(.probe, $0) }\n", "            return nil\n"),
    ("Q4 any change taken for an answer", F, "        !same(had, took) && took.width <= max(had.width, picture.width) + tolerance && took.height <= max(had.height, picture.height) + tolerance\n", "        !same(had, took)\n"),
    ("Q5 an app that took the probe left there", F, "            return go(.again, picture)\n", "            return nil\n"),
    ("Q6 one that answered nothing left asked for the probe", F, "            if kept { return go(.last, picture) }\n", "            if kept { return nil }\n"),
    ("Q7 a late answer to the probe's ask taken for the probe's", F, "            if answered { return Self.size(picture: picture, holding: took, most: most).map { go(.filled, $0) } ?? go(.last, picture) }\n", ""),
    ("Q8 no second try of the filled size", F, "            return kept && !Self.same(took, asked) ? go(.retry, asked) : nil\n", "            return nil\n"),
    ("Q9 a second try of a size it has", F, "return kept && !Self.same(took, asked) ? go(.retry, asked) : nil", "return kept ? go(.retry, asked) : nil"),
    ("Q10 the last word's answer left at its bars", F, "        case .picture, .again, .last:\n            if answered {", "        case .picture, .again, .last:\n            if answered, ask != .last {"),
    ("Q11 the size asked never kept", F, "        self.ask = ask\n        asked = size\n", "        self.ask = ask\n"),
    ("Q12 no longer look at a kept size", F, "ask == .picture && Self.same(had, took) && Self.probe(", "false && Self.same(had, took) && Self.probe("),
    ("Q13 a longer look at every size", F, "        ask == .picture && Self.same(had, took) && Self.probe(picture: picture, kept: took, room: probe) != nil\n", "        true\n"),
    ("Q14 the picture's size no last word where the probe is on its way", F, " ?? go(.last, picture) }", " }"),
    # Placed again.
    ("P1 a late answer asked again", F, "let size = Self.size(picture: picture, holding: found, most: room) { _ = go(.filled, size) }", "let size = Self.size(picture: picture, holding: found, most: room) { _ = size }"),
    ("P2 a late probe taken for a least", F, "            if !Self.same(at, picture), Self.answered(picture: picture, had: at, took: found),\n", "            if !Self.same(at, picture),\n"),
    ("P3 a person's change taken for an answer", F, "            if !Self.same(at, picture), Self.answered(", "            if Self.answered("),
    ("P4 a filled size come late asked again from the picture's", F, "            if Self.fills(found, picture: picture) { _ = go(.filled, found) }\n", "            break\n"),
    ("P5 any size after the filled one taken as it", F, "            if Self.fills(found, picture: picture) { _ = go(.filled, found) }\n", "            _ = go(.filled, found)\n"),
    ("P6 only the last word can be answered late", F, "        case .last, .again:\n            if !Self.same(at", "        case .last:\n            if !Self.same(at"),
    # The probe.
    ("O1 a probe may ask for a new display", F, "            let held = CGSize(width: min(size.width, max(room.width, kept.width)), height: min(size.height, max(room.height, kept.height)))\n", "            let held = size\n"),
    ("O2 no probe where only a little fits", F, "for size in [filled, CGSize(width: kept.width + slack, height: kept.height + slack)] {", "for size in [filled] {"),
    ("O3 a probe of the size it has", F, "            if !same(held, kept) { return held }\n", "            return held\n"),
    # The filled size.
    ("Z1 a size smaller on a side counts as a least", F, "guard window.width > picture.width + tolerance || window.height > picture.height + tolerance, !fills(", "guard !same(window, picture), !fills("),
    ("Z2 only a least width", F, "guard window.width > picture.width + tolerance || window.height > picture.height + tolerance, !fills(", "guard window.width > picture.width + tolerance, !fills("),
    ("Z3 only a least height", F, "guard window.width > picture.width + tolerance || window.height > picture.height + tolerance, !fills(", "guard window.height > picture.height + tolerance, !fills("),
    ("Z4 no tolerance", F, "static let tolerance: CGFloat = 2", "static let tolerance: CGFloat = 0"),
    ("Z5 a wide tolerance", F, "static let tolerance: CGFloat = 2", "static let tolerance: CGFloat = 20"),
    ("Z6 past the room there is", F, "              filled.width <= most.width, filled.height <= most.height else { return nil }\n        return filled\n", "              filled.width > 0 else { return nil }\n        return filled\n"),
    ("Z7 past its height", F, "filled.width <= most.width, filled.height <= most.height else", "filled.width <= most.width else"),
    ("Z8 the picture's shape asked for again", F, "window.height > picture.height + tolerance, !fills(window, picture: picture),", "window.height > picture.height + tolerance,"),
    ("Z9 any larger window fills", F, "        return same(CGSize(width: picture.width * scale, height: picture.height * scale), size)\n", "        return scale > 0\n"),
    ("Z10 a window of the picture's size fills by being larger", F, "guard size.width > picture.width + tolerance || size.height > picture.height + tolerance, picture.width > 0, picture.height > 0 else { return false }", "guard picture.width > 0, picture.height > 0 else { return false }"),
    # The hold.
    ("H1 lost forever, filled forever", F, "private var gives: Bool { lost < Self.most && moved < Self.mostMoves }", "private var gives: Bool { moved < Self.mostMoves }"),
    ("H2 given up at the first loss", F, "static let most = 2", "static let most = 1"),
    ("H3 a loss long after counts", F, "lost = soon ? lost + 1 : 0", "lost += 1"),
    ("H4 losses never add up", F, "lost = soon ? lost + 1 : 0", "lost = soon ? 1 : 0"),
    ("H5 a restart starts its time again", F, "            } else if changed {\n                since = now", "            } else {\n                since = now"),
    ("H6 another picture held too", F, "guard window == self.window, StageFill.same(picture, self.picture) else { return StageFill(picture: picture) }", "guard window == self.window else { return StageFill(picture: picture) }"),
    ("H7 another window held too", F, "guard window == self.window, StageFill.same(picture, self.picture) else { return StageFill(picture: picture) }", "guard StageFill.same(picture, self.picture) else { return StageFill(picture: picture) }"),
    ("H8 the line at every restart", F, "            gaveUp = gave && !gives\n", "            gaveUp = !gives\n"),
    ("H9 a window never at rest filled forever", F, "private var gives: Bool { lost < Self.most && moved < Self.mostMoves }", "private var gives: Bool { lost < Self.most }"),
    ("H10 a move long after counts", F, "moved = soon ? moved + 1 : 0", "moved += 1"),
    # The room.
    ("R1 no room left for the filled size", F, "max(room.width, filled.width, window.width + slack)", "max(room.width, window.width + slack)"),
    ("R2 room round a large window whole", F, "let least = CGSize(width: min(window.width, commonLeast.width), height: min(window.height, commonLeast.height))", "let least = window"),
    ("R3 a smaller common least", F, "static let commonLeast = CGSize(width: 800, height: 600)", "static let commonLeast = CGSize(width: 640, height: 480)"),
    ("R4 no slack over the window", F, "static let slack: CGFloat = 40", "static let slack: CGFloat = 0"),
    ("R5 room for a window that goes that small", F, "window.height > picture.height + tolerance else { return room }", "window.height > 0 else { return room }"),
    # The words.
    ("W1 no word on the text's size", W, "to fill it. The text stays the same size.\"", "to fill it.\""),
    ("W2 the switch off says what on does", W, "        on ? ", "        !on ? "),
    ("W3 a straight apostrophe", W, "your device’s picture", "your device's picture"),
    ("W4 title case on the Mac", W, "macSwitch = \"Fill the picture\"", "macSwitch = \"Fill the Picture\""),
    ("W5 the log without the app", F, "\"Fill the Picture: \\(app) is at least", "\"Fill the Picture: the window is at least"),
]
sys.exit(0 if module.mutate("stage-fill", M, sys.argv[1]) else 1)
