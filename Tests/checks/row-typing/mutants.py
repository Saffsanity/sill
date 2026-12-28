"""Mutants of the key row's modifiers on what is typed (iOSClient/RowTyping.swift): each must fail the check."""
import os, sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module

R = "iOSClient/RowTyping.swift"

MUTANTS = [
    ("before 2026-12-22: the row's shift ignored in text", R,
     "locked.contains(.shift) ? .all : latched.contains(.shift) ? .first : .asTyped", ".asTyped"),
    ("a lock capitalizes one letter", R, "locked.contains(.shift) ? .all :", "locked.contains(.shift) ? .first :"),
    ("a tap capitalizes every letter", R, "latched.contains(.shift) ? .first : .asTyped", "latched.contains(.shift) ? .all : .asTyped"),
    ("⌘ capitalizes", R, "locked.contains(.shift) ? .all", "!locked.isEmpty ? .all"),
    ("before: a digit with shift is text", R, "        guard row.contains(.shift), !character.isLetter,", "        guard false, !character.isLetter,"),
    ("a letter with shift is a US key", R, "        guard row.contains(.shift), !character.isLetter,", "        guard row.contains(.shift),"),
    ("a voice keyboard's \\r\\n is a key", R, "!character.isNewline, ", ""),
    ("keys with no shift latched", R, "        guard row.contains(.shift), !character", "        guard !character"),
    ("before: ⌘+ typed as text", R, "            guard let key = shifted[character], let usage = HIDKey.usage(for: key) else { return nil }\n            return (usage, row.union(.shift))",
     "            return nil"),
    ("⌘+ sent as ⌘=", R, "return (usage, row.union(.shift))", "return (usage, row)"),
    ("a mark on the wrong key", "Sources/StreamProtocol/Input.swift", '"+": "="', '"+": "-"'),
    ("words read by their first character", R, "        guard text.count == 1, let character = text.first else { return nil }\n        if", "        guard let character = text.first else { return nil }\n        if"),
    ("a capital of two characters", R, "return capital.count == 1 ? Character(capital) : character", "return capital.first ?? character"),
    ("Turkish i is I", R, 'language.map { $0.hasPrefix("tr") || $0.hasPrefix("az") } ?? false', "false"),
    ("every i is İ", R, 'language.map { $0.hasPrefix("tr") || $0.hasPrefix("az") } ?? false', "true"),
    ("a tapped shift spent on the space before a word", R, "text.firstIndex(where: { !$0.isWhitespace })", "text.indices.first"),
    ("a tapped shift never spent within an edit", R, "                self = .asTyped\n                return", "                return"),
    ("the row's modifiers never ride a hardware key", R, "modifiers: modifiers | row.rawValue))", "modifiers: modifiers))"),
    ("the row's modifiers in place of the keyboard's", R, "modifiers: modifiers | row.rawValue))", "modifiers: row.rawValue))"),
    ("they ride a modifier's own key", R, "= press, KeyModifiers.flag(forKey: usage) == nil else", "= press else"),
]

sys.exit(0 if module.mutate("row-typing", MUTANTS, sys.argv[1]) else 1)
