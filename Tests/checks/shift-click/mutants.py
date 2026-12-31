"""Mutants of a hardware keyboard's Shift around a click (iOSClient/KeyChords.swift, ShiftClick): each changes one place and must make
the check fail. usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import module
C = "iOSClient/KeyChords.swift"
M = [
    ("before: the click goes alone", C, "guard first, !flags.contains(.shift), held() else { break }", "guard false, first, !flags.contains(.shift), held() else { break }"),
    ("every click a shift-click", C, "!flags.contains(.shift), held() else", "!flags.contains(.shift) else"),
    ("pressed though it is down on the Mac", C, "guard first, !flags.contains(.shift), held()", "guard first, held()"),
    ("a second button presses it", C, "guard first, !flags.contains(.shift), held()", "guard !flags.contains(.shift), held()"),
    ("the others let go before the click", C, "modifiers: flags.union(.shift).rawValue)], [])", "modifiers: KeyModifiers.shift.rawValue)], [])"),
    ("the others let go after the click", C, "down: false, modifiers: flags.rawValue)])", "down: false, modifiers: 0)])"),
    ("up with the first button", C, "guard buttons.isEmpty, pressed else { break }", "guard pressed else { break }"),
    ("a hand's own Shift let go by a click", C, "guard buttons.isEmpty, pressed else { break }", "guard buttons.isEmpty else { break }"),
    ("pressed for good", C, "            pressed = false\n            guard down.contains(Self.key)", "            guard down.contains(Self.key)"),
    ("let go twice, once by the text", C, "            guard down.contains(Self.key) else { break }\n", ""),
    ("the right button's release forgotten", C, "buttons.remove(action == .leftUp ? .leftDown : .rightDown) }\n            guard buttons.isEmpty, pressed", "buttons.remove(.leftDown) }\n            guard buttons.isEmpty, pressed"),
    ("text lets go of nothing", C, "        case .text, .combination:\n            down = []\n", "        case .combination:\n            down = []\n"),
    ("a combination lets go of nothing", C, "        case .text, .combination:\n            down = []\n", "        case .text:\n            down = []\n"),
    ("a key lets go of nothing it leaves out", C, "            down = down.filter { $0 == usage || (KeyModifiers.flag(forKey: $0)?.rawValue ?? 0) & said != 0 }\n", ""),
    # Left out as equivalent (2026-12-30, found missed): the filter without `$0 == usage ||`. The line after it puts that key in
    # or takes it out whatever the filter did, and no key that is not a modifier's is ever in `down`.
    ("every key a modifier's", C, "            guard KeyModifiers.flag(forKey: usage) != nil else { break }\n            if isDown", "            if isDown"),
    ("any key held is Shift", C, "guard KeyModifiers.flag(forKey: usage) == .shift else { return }", "guard KeyModifiers.flag(forKey: usage) != nil else { return }"),
    ("Shift never comes up", C, "if isDown { down.insert(usage) } else { down.remove(usage) }\n        }\n        /// The input view", "if isDown { down.insert(usage) }\n        }\n        /// The input view"),
    ("Shift held for good once the keyboard is another's", C, "mutating func letGo() { down = [] }", "mutating func letGo() {}"),
]
sys.exit(0 if module.mutate("shift-click", M, sys.argv[1]) else 1)
