"""Mutants of SystemSuggestions.swift (iOSClient): each changes it in one place, is compiled with the check as one module
(../module.py) and must make the check fail.
usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import module

S = "iOSClient/SystemSuggestions.swift"
M = [
    ("on by default", S, "static let defaultOn = false", "static let defaultOn = true"),
    ("a launch argument's 0 is on", S, "        case let text as String: return NSString(string: text).boolValue\n", "        case is String: return true\n"),
    ("the key renamed", S, '"Sill.systemSuggestions"', '"Sill.suggestions"'),
    # The place.
    ("an older Mac is no text field", S, "guard says else { return .unknown }", "guard says else { return .none }"),
    ("no field taken for one", S, "guard let focus, focus.editable else { return .none }", "guard let focus else { return .none }"),
    ("a password field by its word", S, "            if focus.secure { return .secure }\n", ""),
    ("a later word is writing", S, "            default: return .closed\n", "            default: return .text\n"),
    ("the switch ignored", S, "guard on, !hardwareKeyboard else { return .bare }", "guard !hardwareKeyboard else { return .bare }"),
    ("corrections with a hardware keyboard", S, "guard on, !hardwareKeyboard else { return .bare }", "guard on else { return .bare }"),
    ("nothing for an older Mac", S, "case .text, .unknown: return Traits(corrects: true, capitals: true)", "case .text: return Traits(corrects: true, capitals: true)\n        case .unknown: return .bare"),
    ("no capitals", S, "case .text, .unknown: return Traits(corrects: true, capitals: true)", "case .text, .unknown: return Traits(corrects: true)"),
    ("a password corrected", S, "case .secure: return Traits(secure: true)", "case .secure: return Traits(corrects: true, secure: true)"),
    ("a password on Sill's keyboard", S, "case .secure: return Traits(secure: true)", "case .secure: return .bare"),
    ("code corrected", S, "case .none, .search, .code, .closed: return .bare", "case .code: return Traits(corrects: true)\n        case .none, .search, .closed: return .bare"),
    ("a search box corrected", S, "case .none, .search, .code, .closed: return .bare", "case .search: return Traits(corrects: true)\n        case .none, .code, .closed: return .bare"),
    ("a closed place corrected", S, "case .none, .search, .code, .closed: return .bare", "case .closed: return Traits(corrects: true)\n        case .none, .search, .code: return .bare"),
    ("one height for all", S, 'corrects ? "+bar" : secure', 'false ? "+bar" : secure'),
    ("into a terminal late", S, "now.corrects && next == .bare && place == .none ? leaves : 0", "now.corrects && next == .bare ? leaves : 0"),
    ("out of a field at once", S, "now.corrects && next == .bare && place == .none ? leaves : 0", "0"),
    ("Korean gathered", S, '["Latn", "Cyrl", "Grek"]', '["Latn", "Cyrl", "Grek", "Kore"]'),
    ("Russian not", S, '["Latn", "Cyrl", "Grek"]', '["Latn", "Grek"]'),
    ("Vietnamese gathered", S, ", !KeyTyping.composesLatin(language) else", " else"),
    ("dictation gathered", S, "guard traits.corrects, !dictating(), let", "guard traits.corrects, let"),
    ("gathered without corrections", S, "guard traits.corrects, !dictating(), let", "guard !dictating(), let"),
    ("the place asked with the switch off", S, "{ on && TextFocus.hostSaysPlaces(listTextFocus) }", "{ TextFocus.hostSaysPlaces(listTextFocus) }"),
    ("the place asked of an older Mac", S, "{ on && TextFocus.hostSaysPlaces(listTextFocus) }", "{ on }"),
    ("an older Mac checks", S, ">= DictatedBreak.checkedGeneration", ">= DictatedBreak.generation"),
    # A turn.
    ("backspaces eat what the Mac has first", S, "if !typed.isEmpty { typed.removeLast() } else if !mended.isEmpty", "if !mended.isEmpty"),
    ("what is typed after belongs to the word", S, "if deleted > 0, mended.isEmpty, typed.isEmpty { mended = text } else { typed += text }", "if deleted > 0 { mended += text } else { typed += text }"),
    ("typed text a correction", S, "            guard deleted > 0 else { return .text(new) }\n", ""),
    ("the person's backspace checked", S, "            guard !new.isEmpty else { return .backspaces(deleted) }     // the person's own\n", ""),
    ("the whole word again", S, "let same = zip(old, new).prefix { $0 == $1 }.count", "let same = 0"),
    ("a word finished is a correction", S, "            guard gone > 0 else { return .text(text) }\n", ""),
    ("the space lost with the word", S, '(Self.ending(old).isEmpty ? Self.ending(mended) : "") + typed', "typed"),
    ("the end of the word twice", S, '(Self.ending(old).isEmpty ? Self.ending(mended) : "") + typed', "Self.ending(mended) + typed"),
    ("what came after lost", S, '(Self.ending(old).isEmpty ? Self.ending(mended) : "") + typed', '(Self.ending(old).isEmpty ? Self.ending(mended) : "")'),
    ("past what was typed a correction", S, "            guard deleted == known else { return .rewrite(backspaces: gone, text: text) }\n", ""),
    ("corrected where none is taken", S, "            guard allowed else { return .refused(otherwise: pressed) }\n", ""),
    ("unchecked", S, "guard checks else { return .rewrite", "guard false else { return .rewrite"),
    ("checked by a Mac that cannot", S, "guard checks else { return .rewrite", "guard true else { return .rewrite"),
    ("more than the wire takes", S, "            guard after.count <= DictatedBreak.maxAfter else { return .refused(otherwise: pressed) }\n", ""),
    ("only the letters deleted compared", S, "while from > 0, isWord(all[from - 1]), all.count - from < DictatedBreak.maxAfter - 1 { from -= 1 }", "while false { from -= 1 }"),
    ("a word without an end", S, ", all.count - from < DictatedBreak.maxAfter - 1 { from", " { from"),
    ("the character before it left out", S, "            if from > 0 { from -= 1 }\n", ""),
    ("what the Mac has not followed", S, "onMac = String((before + new).suffix(Self.keep))", "onMac = String((before + old).suffix(Self.keep))"),
    ("a turn sent twice", S, 'defer { deleted = 0; mended = ""; typed = "" }', 'defer { deleted = 0; mended = "" }'),
    ("an edit another way not followed", S, "onMac = String((String(onMac.dropLast(min(backspaces, onMac.count))) + text).suffix(Self.keep))", "onMac = String((onMac + text).suffix(Self.keep))"),
    ("all kept", S, "init(onMac: String = \"\") { self.onMac = String(onMac.suffix(Self.keep)) }", "init(onMac: String = \"\") { self.onMac = onMac }"),
    ("an apostrophe ends a word", S, " || c == \"'\" || c == \"\\u{2019}\" }", " }"),
    # The lead.
    ("a capital after every click", S, "{ traits.capitals && !empty }", "{ false }"),
    ("no capital in an empty field", S, "{ traits.capitals && !empty }", "{ traits.capitals }"),
    ("a lead without capitals", S, "{ traits.capitals && !empty }", "{ !empty }"),
    ("a lead that ends a sentence", S, 'static let text = ", "', 'static let text = ". "'),
    ("the offsets not moved", S, "NSRange(location: range.location + length, length: range.length) }", "range }"),
    ("the offsets not moved back", S, "let from = max(range.location - length, 0), to", "let from = max(range.location, 0), to"),
    ("a deletion before it swallowed", S, "on && text.isEmpty && range.length > 0 && range.location + range.length <= length", "false"),
    ("a deletion across it a backspace", S, "range.length > 0 && range.location + range.length <= length", "range.length > 0 && range.location < length"),
    ("a replacement there a backspace", S, "on && text.isEmpty && range.length > 0", "on && range.length > 0"),
    ("the lead typed on the Mac", S, "return text.hasPrefix(again) ? String(text.dropFirst(again.count)) : text", "return text"),
    ("its characters cut from any text", S, "        guard range.location < length else { return text }\n", ""),
]
sys.exit(0 if module.mutate("system-suggestions", M, sys.argv[1]) else 1)
