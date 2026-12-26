"""Mutants of Dictated Line Breaks' "each line once" (iOSClient/DictatedLines.swift, and what SoftNewlines.swift and
TextComposition.swift do for it): each must fail the check."""
import os, sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module

D = "iOSClient/DictatedLines.swift"
S = "iOSClient/SoftNewlines.swift"
T = "iOSClient/TextComposition.swift"

MUTANTS = [
    ("the removal refused as before: ABAB", S,
     "            if enabled, rewrites(range, with: text, taken: taken, in: composition) {", "            if false {"),
    ("dictation's finished text typed whole after a removal", S,
     "if composition.marked == nil, composition.selection == nil, let from = lines.takenBack(in: composition) {\n                // The finished text",
     "if false, let from = lines.takenBack(in: composition) {\n                // The finished text"),
    ("the switch off goes by the new rule too", S,
     "            if enabled, rewrites(range, with: text, taken: taken, in: composition) {",
     "            if rewrites(range, with: text, taken: taken, in: composition) {"),
    ("what was taken back goes at once", S,
     "                takenBackAt = now\n                return []", "                return bringUpToDate(&composition)"),
    ("what was taken back never goes by itself", S,
     "pendingReturnAt.map { $0 + SoftNewlines.coalesceWindow } ?? takenBackAt.map { $0 + DictatedLines.wait }",
     "pendingReturnAt.map { $0 + SoftNewlines.coalesceWindow }"),
    ("the wait's end sends nothing", S,
     "            catchUp(in: &composition) + release(soft: false, in: &composition)", "            release(soft: false, in: &composition)"),
    ("a click forgets what the Mac has of the phrase", S,
     "            lines = DictatedLines(left: phrase, generation: composition.generation)\n", "            lines = DictatedLines()\n"),
    ("a chat box's open lines not kept open by the finished text", S,
     "            if open { openedTo = fence }\n", ""),
    ("the finished text across open lines typed unguarded, its breaks final", S,
     "                if TextInputRules.carriesReturnOrTab(String(before.suffix(backspaces))) {", "                if false {"),
    ("the space before the finished text typed on its own", S,
     "            if takenBackAt != nil, composition.selection == nil, DictatedLines.isBlank(text),",
     "            if false, DictatedLines.isBlank(text),"),
    ("the fence left where the document's old lines ended", D,
     "        return (document, from + cut)\n", "        return (document, min(fence, document.utf16.count))\n"),
    ("the lines on the Mac forgotten once the document has not all of them", D,
     '        (onMac, began, upTo) = whole ? ("", 0, 0) : (lines, from, from + cut)\n', '        (onMac, began, upTo) = ("", 0, 0)\n'),
    ("a key typed after a click: the finished text still read as the phrase left", D,
     "    mutating func typed(_ text: String, in composition: TextComposition) {\n        follow(composition)\n        takenBack = nil\n",
     "    mutating func typed(_ text: String, in composition: TextComposition) {\n        follow(composition)\n"),
    ("capitals compared", D, "key: character.lowercased()", "key: String(character)"),
    ("punctuation compared", D, "} else if character.isWhitespace || character.isPunctuation {", "} else if character.isWhitespace {"),
    ("an apostrophe ends a word, and stays to be typed", D,
     "                continue                    // inside a word (don't) it does not end it\n",
     "                out.append(Mark(key: \"'\", weight: 1, startsWord: true, isBreak: false, start: start, end: at)); inWord = false\n"),
    ("a line break counts as a letter", D, 'key: "\\n", weight: 7', 'key: "\\n", weight: 0'),
    ("cut inside a word", D, "            guard j + 1 == b.count || b[j + 1].startsWord else { continue }\n", ""),
    ("cut with nothing shared", D, "        guard cut > 0 else { return 0 }\n", "        guard cut > 0 else { return text.utf16.count }\n"),
    ("the first line heard differently is typed again", D,
     "            let likeness = 2 * (shared + (j < same ? 0 : found[j + 1 - same])) - read",
     "            let likeness = 2 * shared - read"),
    ("a word's own full stop typed again", D, "            at += character.utf16.count\n        }\n        return at", "        }\n        return at"),
    ("the space after a word swallowed", D, "let spaced = lines.last?.isWhitespace ?? false", "let spaced = true"),
    ("Chinese read as one long word", D, "startsWord: alone || !inWord", "startsWord: !inWord"),
    ("the Mac thought to have the new document at once", T,
     "        let old = Array(behind ?? String(", "        let old = Array(String("),
    ("the Mac's text not remembered while it is behind", T, "        behind = afterFence\n", "        behind = nil\n"),
    ("behind for good", T, "        behind = nil\n        var common = 0", "        var common = 0"),
]

sys.exit(0 if module.mutate("dictated-lines", MUTANTS, sys.argv[1]) else 1)
