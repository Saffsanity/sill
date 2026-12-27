"""InputSourceSwitch.swift's mutants (issue #482): each must compile and make input-source-switch/main.swift fail.
usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
F = "Sources/SillHost/InputSourceSwitch.swift"
KEYDOWN = "steps.append(Step(KeyStroke(virtualKey: keyCode, down: true, flags: flags), wait: gap))"
KEYUP = "steps.append(Step(KeyStroke(virtualKey: keyCode, down: false, flags: now), wait: gap))"
M = [
    # What a source is
    ("the Vietnamese layout is a plain Latin one", F, "return latin && !InputSourceSwitch.composesLatin(language) && (", "return latin && ("),
    ("every source is plain Latin", F, "return latin && !InputSourceSwitch.composesLatin(language)", "return !InputSourceSwitch.composesLatin(language)"),
    ("an input method that says it types ASCII is a plain Latin one", F, " && (!method || InputSourceSwitch.typesLatin(language))", ""),
    ("a layout for no language is not Latin", F, "(!method || InputSourceSwitch.typesLatin(language))", "InputSourceSwitch.typesLatin(language)"),
    ("Romaji composes", F, "package var composes: Bool { method && !plainLatin }", "package var composes: Bool { method }"),
    ("a layout composes", F, "package var composes: Bool { method && !plainLatin }", "package var composes: Bool { !plainLatin }"),
    # Which
    ("already on it, and changed all the same", F, "            if wanted.id == table.current { return .already(wanted) }\n", ""),
    ("the last Latin one not asked for", F, "table.source(table.lastLatin).flatMap { $0.plainLatin ? $0 : nil } ?? table.sources.first { $0.plainLatin }", "table.sources.first { $0.plainLatin }"),
    ("the last ASCII one taken though it composes", F, "table.source(table.lastLatin).flatMap { $0.plainLatin ? $0 : nil }", "table.source(table.lastLatin)"),
    ("no first Latin one", F, "table.source(table.lastLatin).flatMap { $0.plainLatin ? $0 : nil } ?? table.sources.first { $0.plainLatin }", "table.source(table.lastLatin).flatMap { $0.plainLatin ? $0 : nil }"),
    ("Caps Lock only where the Mac's own switches", F, "        guard let language else {\n", "        guard let language else {\n            guard table.capsLockSwitches else { return .failure(Why(words: \"\")) }\n"),
    ("Caps Lock from ABC goes to ABC", F, "if current?.plainLatin == true {", "if current?.plainLatin == false {"),
    ("Caps Lock: the last other one not asked for", F, "table.source(table.lastOther).flatMap { $0.plainLatin ? nil : $0 } ?? table.sources.first { !$0.plainLatin }", "table.sources.first { !$0.plainLatin }"),
    ("Caps Lock: a stale last one taken", F, "table.source(table.lastOther).flatMap { $0.plainLatin ? nil : $0 }", "table.source(table.lastOther)"),
    ("one Latin layout swapped for another", F, "            if let current, current.plainLatin { return .success(current) }\n", ""),
    ("a Latin iPad leaves any source alone", F, "if let current, current.plainLatin { return .success(current) }", "if let current { return .success(current) }"),
    ("composed on the iPad, and again on the Mac", F, "{ !source.composes && isFor(language, source) }", "{ isFor(language, source) }"),
    ("one Russian layout swapped for another", F, "            if let current, types(current) { return .success(current) }\n", ""),
    ("the one used last for the language not asked for", F, "            if let last = table.source(table.lastForLanguage), types(last) { return .success(last) }\n", ""),
    ("the one used last taken for any language", F, "if let last = table.source(table.lastForLanguage), types(last) {", "if let last = table.source(table.lastForLanguage) {"),
    ("no layout for the language looked for", F, "            if let first = table.sources.first(where: types) { return .success(first) }\n", ""),
    ("a layout that leaves the text alone left for ABC", F, "            if let current, !current.composes { return .success(current) }\n", ""),
    ("the Mac's input method stays under the iPad's text", F, "if let current, !current.composes { return .success(current) }", "if let current { return .success(current) }"),
    ("a source's second language counts as its first", F, "source.languages.first.map { same($0, language) } ?? false", "source.languages.contains { same($0, language) }"),
    # How
    ("pressed though the shortcut is off", F, "guard let key = table.shortcut, key.enabled, key.keyCode != HotKey.unbound,", "guard let key = table.shortcut, key.keyCode != HotKey.unbound,"),
    ("pressed though it has no key", F, "key.enabled, key.keyCode != HotKey.unbound,", "key.enabled,"),
    ("pressed wherever it goes", F, "key.keyCode != HotKey.unbound, table.before == wanted else { return .select }", "key.keyCode != HotKey.unbound else { return .select }"),
    ("never pressed", F, "        guard let key = table.shortcut, key.enabled,", "        guard false, let key = table.shortcut, key.enabled,"),
    ("its stored bits unmasked", F, "flags: key.modifiers & GestureChords.deviceIndependentBits)", "flags: key.modifiers)"),
    ("two sources: only the one seen before", F, "        if sources.count == 2, let current, source(current) != nil { return sources.first { $0.id != current }?.id }\n", ""),
    ("the other of three", F, "if sources.count == 2, let current", "if sources.count >= 2, let current"),
    ("the other, though the selected one is not among them", F, "if sources.count == 2, let current, source(current) != nil {", "if sources.count == 2, let current {"),
    ("the hot key mistyped", F, "package static let hotKeyID = 60", "package static let hotKeyID = 61"),
    ("Vietnamese is English", F, "== \"Latn\" && !composesLatin(language)", "== \"Latn\""),
    ("Hawaiian is English", F, "[\"vi\", \"haw\"].contains(", "[\"vi\"].contains("),
    ("Simplified is Traditional", F, "        return x.script?.identifier == y.script?.identifier\n", "        return true\n"),
    ("Cantonese is no Chinese", F, "$0.identifier == \"yue\" ? \"zh\" : $0.identifier", "$0.identifier"),
    ("one script, one language", F, "guard let p = family(x), let q = family(y), p == q else { return false }", "guard family(x) != nil, family(y) != nil else { return false }"),
    ("Space up at once (macOS switches twice)", F, KEYDOWN, KEYDOWN.replace(", wait: gap", "")),
    ("⌃ up with Space (macOS switches twice)", F, KEYUP, KEYUP.replace(", wait: gap", "")),
    ("no gap to speak of", F, "package static let gap = 0.02", "package static let gap = 0.001"),
    ("a gap a hand would notice", F, "package static let gap = 0.02", "package static let gap = 0.2"),
    ("a modifier the device holds pressed again", F, "modifierKeys.filter { flags & $0.flag != 0 && held & $0.flag == 0 }", "modifierKeys.filter { flags & $0.flag != 0 }"),
    ("modifiers the shortcut has not", F, "modifierKeys.filter { flags & $0.flag != 0 && held & $0.flag == 0 }", "modifierKeys.filter { held & $0.flag == 0 }"),
    ("the key with what a device holds too", F, KEYDOWN, KEYDOWN.replace("flags: flags", "flags: flags | now")),
    ("the key's up with the shortcut's own flags", F, KEYUP, KEYUP.replace("flags: now", "flags: flags")),
    ("the modifiers let go in the order pressed", F, "for key in keys.reversed() {", "for key in keys {"),
    ("a modifier's up with its own flag", F, "            now &= ~key.flag\n", ""),
    ("left ⌃'s key mistyped", F, "(59, KeyStrokes.control), (56, KeyStrokes.shift)", "(62, KeyStrokes.control), (56, KeyStrokes.shift)"),
    ("the line says no way", F, "return asked + source.name + \" (selected)\" + why(source)", "return asked + source.name + why(source)"),
    ("the line: no word of why it is ABC", F, "return \", as the device sends the text itself\"", "return \"\""),
    ("the line: why said of a Latin keyboard too", F, "guard let language, !typesLatin(language), !isFor(language, source) else", "guard let language, !isFor(language, source) else"),
    ("the line: why said of the language's own layout", F, "guard let language, !typesLatin(language), !isFor(language, source) else", "guard let language, !typesLatin(language) else"),
    ("the line: Caps Lock said as a language", F, "?? \"a device pressed Caps Lock\"", "?? \"a device's keyboard changed\""),
    ("a TEST ONLY input method taken for a layout", F, "method: $0.method ?? false", "method: false"),
    ("a TEST ONLY table whose current one is not in it", F, "              s.sources.contains(where: { $0.id == s.current }) else { return nil }", "              true else { return nil }"),
    ("a TEST ONLY shortcut that does not parse taken as none", F, "?[hotKeyID] else { return nil }\n            shortcut = key", "?[hotKeyID] else { return MacInputSourceTable(sources: [], current: nil) }\n            shortcut = key"),
]
sys.exit(0 if module.mutate("input-source-switch", M, sys.argv[1]) else 1)
