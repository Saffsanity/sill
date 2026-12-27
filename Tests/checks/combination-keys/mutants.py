"""Mutants of a combination by its key's character, on the device and on the Mac: each changes one place, is compiled with the check as
one module (../module.py) and must make it fail. The check stops itself at 60 s or 2 GB. usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import module
module.LIMIT = 90
H, I, C, R = "Sources/SillHost/CombinationKeys.swift", "Sources/StreamProtocol/Input.swift", "iOSClient/KeyChords.swift", "iOSClient/RowTyping.swift"
M = [
    ("before: every key in the US place", H, "if let found = find(character, command: modifiers & KeyStrokes.command != 0, in: layout), let", "if false, let found = find(character, command: true, in: layout), let"),
    ("the letters as they are without cmd", H, "        if let key = layout.command[character] { return LayoutKeys.Press(virtualKey: key) }\n", ""),
    ("a mark's Shift key as it is without cmd", H, "let key = layout.command[plain] { return LayoutKeys.Press(virtualKey: key, shift: true) }", "false { return LayoutKeys.Press(virtualKey: 0, shift: true) }"),
    ("ctrl by the plain layout alone", H, "return typed ?? layout.command[character].map { LayoutKeys.Press(virtualKey: $0) }", "return typed"),
    ("ctrl by what cmd has", H, "guard command else {", "guard command || true else {"),
    ("no Shift where the layout needs one", H, "(found.shift && !digit ? KeyStrokes.shift : 0)", "0"),
    ("Shift added to a digit", H, "found.shift && !digit ?", "found.shift ?"),
    ("no Option where the layout needs one", H, " | (found.option ? KeyStrokes.option : 0)", ""),
    ("Zoom In a screenshot", H, "[20, 21, 23, 22]", "[20, 23, 22]"),
    ("a screenshot is none", H, "if digit || all", "if all"),
    ("Caps Lock held with it", H, "let modifiers = said & four", "let modifiers = said"),
    ("macOS's own by the layout", H, "return .macOS(keyCode: key.keyCode, flags: key.modifiers & GestureChords.deviceIndependentBits)", "_ = key"),
    ("macOS's own though it is off", H, "key.enabled, key.keyCode != HotKey.unbound", "key.keyCode != HotKey.unbound"),
    ("macOS's own with no key", H, "key.enabled, key.keyCode != HotKey.unbound", "key.enabled"),
    ("the window server's own bits posted", H, "key.modifiers & GestureChords.deviceIndependentBits", "key.modifiers"),
    ("any cmd D is Look Up", H, " && $0.value.modifiers == modifiers", ""),
    ("the plain layout read with cmd", H, "translate($0, $1, $2, false)", "translate($0, $1, $2, true)"),
    ("a shortcut's marks with Shift among those with cmd", H, "{ $1 || $2 ? nil : translate($0, false, false, true) }", "{ translate($0, false, $2, !$1) }"),
    ("a character with no key pressed by none", H, "return KeyCombination.usKey(character).map { .key(usage: $0.usage, modifiers: modifiers | ($0.shift ? KeyStrokes.shift : 0)) }", "return nil"),
    ("cmd left down", H, "for key in own.reversed() { held &= ~key.flag;", "for key in own.dropLast().reversed() { held &= ~key.flag;"),
    ("the modifiers up in the order they went down", H, "for key in own.reversed()", "for key in own"),
    ("the key's down without them", H, "out += [(usage, true, held)", "out += [(usage, true, 0)"),
    ("taken by a Mac that says nothing", I, "public static func macTakes(_ generation: Int?) -> Bool { (generation ?? 0) >= 1 }\n\n    /// The characters", "public static func macTakes(_ generation: Int?) -> Bool { (generation ?? 1) >= 1 }\n\n    /// The characters"),
    ("two digits swapped", I, '("1234567890", 0x1E)', '("1234567809", 0x1E)'),
    ("? on the wrong key", I, '"?": "/"', '"?": "."'),
    ("a capital read as it is", I, "small.first, let", "text.first, let"),
    ("several characters read", I, "small.utf16.count == 1", "small.utf16.count >= 1"),
    ("Space a combination's character", I, "scalar.value > 0x20", "scalar.value >= 0x20"),
    ("the case renamed", I, "case combination(character: String", "case combo(character: String"),
    ("an older Mac's key without its Shift", C, "key.shift ? modifiers.union(.shift) : modifiers", "modifiers"),
    ("Zoom In is cmd =", C, '["=": "+", "/": "?", ";": ":"]', '["/": "?", ";": ":"]'),
    ("Shift told twice", C, "with: modifiers.subtracting(.shift))", "with: modifiers)"),
    ("a key with Shift alone a combination", C, "guard !modifiers.isDisjoint(with: .shortcutMakers), let small", "guard !modifiers.isEmpty, let small"),
    ("Paste in the US place", C, "= combination(ClipboardPolicy.pasteKey", "= press(ClipboardPolicy.pasteKey"),
    ("a combination leaves the latch", C, "case .key(_, true, _), .combination: return true", "case .key(_, true, _): return true"),
    ("a latched cmd in the US place", R, "return KeyChord.combination(typed: character, with: row) ?? KeyChord.press", "return KeyChord.press"),
    ("a mark typed with Shift by its key", R, "KeyChord.combination(typed: character, with: row)", "KeyChord.combination(typed: Self.shifted[character] ?? character, with: chord.modifiers)"),
    ("the list's word not on the wire", "Sources/StreamProtocol/Switcher.swift", "    public var combinations: Int?\n", "    public var combinations: Int? { get { nil } set {} }\n"),
]
sys.exit(0 if module.mutate("combination-keys", M, sys.argv[1]) else 1)
