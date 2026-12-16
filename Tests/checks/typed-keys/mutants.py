"""Mutants of Sources/SillHost/LayoutKeys.swift and Sources/SillHost/TypedKeys.swift (the typed-keys check)."""
import os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
import module

L = "Sources/SillHost/LayoutKeys.swift"
T = "Sources/SillHost/TypedKeys.swift"

MUTANTS = [
    # The table.
    ("the keypad read too", L,
     "for key in keyRange where !keypad.contains(key) {", "for key in keyRange {"),
    ("the keypad's 0 not left out", L, "[65, 67, 69, 71, 75, 76, 78, 81, 82, 83,", "[65, 67, 69, 71, 75, 76, 78, 81, 83,"),
    ("the last of the table wins (a later key or more modifiers)", L,
     "return press.modifiers < old.modifiers", "return press.modifiers <= old.modifiers"),
    ("the first entry is never replaced, more modifiers kept", L,
     "        guard let old else { return true }\n        return press.modifiers < old.modifiers",
     "        guard let old else { return true }\n        return false && press.modifiers < old.modifiers"),
    ("Shift tried before plain", L,
     "[(false, false), (true, false), (false, true), (true, true)]", "[(true, false), (false, false), (false, true), (true, true)]"),
    ("Option tried before Shift", L,
     "[(false, false), (true, false), (false, true), (true, true)]", "[(false, false), (false, true), (true, false), (true, true)]"),
    ("control characters kept", L, "scalar.value >= 0x20, scalar.value != 0x7F", "scalar.value != 0x7F"),
    ("Forward Delete's DEL kept", L, "scalar.value >= 0x20, scalar.value != 0x7F", "scalar.value >= 0x20"),
    ("two units kept", L, "translation.utf16.count == 1,", "translation.utf16.count <= 2,"),
    ("the last key read (126) left out", L, "0..<127", "0..<126"),
    ("an Option key typed by typed text", L,
     "guard let press = table[character], !press.option else { return nil }", "guard let press = table[character] else { return nil }"),
    ("keys with an input method on the Mac", L, "inputMethod && !locked ? .text : .keys", ".keys"),
    ("the string at the lock screen too", L, "inputMethod && !locked ? .text : .keys", "inputMethod ? .text : .keys"),
    ("the string always (main's)", L, "inputMethod && !locked ? .text : .keys", ".text"),
    # The events.
    ("Shift never pressed", T, "                    shift(press.shift)\n", "                    shift(false)\n"),
    ("the character's flags without Shift", T,
     "tap(press.virtualKey, flags: press.shift ? shiftFlag : 0, units: units)", "tap(press.virtualKey, flags: 0, units: units)"),
    ("Shift's down carries no flag", T, "flags: down ? shiftFlag : 0))", "flags: 0))"),
    ("Shift's up carries Shift", T, "flags: down ? shiftFlag : 0))", "flags: shiftFlag))"),
    ("Shift left down at the end", T, "        shift(false)\n        return out", "        return out"),
    ("Shift still down at Return", T, "case .returnKey: shift(false); tap(returnKey)", "case .returnKey: tap(returnKey)"),
    ("Shift still down at Tab", T, "case .tabKey: shift(false); tap(tabKey)", "case .tabKey: tap(tabKey)"),
    ("Shift still down at Delete", T, "case .backspaceKey: shift(false); tap(deleteKey)", "case .backspaceKey: tap(deleteKey)"),
    ("Shift still down at a string's key 0", T,
     "                    shift(false)\n                    tap(stringKey, units: units)", "                    tap(stringKey, units: units)"),
    ("a Shift a character (the run not kept)", T,
     "            guard shiftDown != down else { return }\n",
     "            if down && shiftDown { out.append(Event(shiftKey, down: false)) }\n            guard shiftDown != down || down else { return }\n"),
    ("the string left off the key", T,
     "tap(press.virtualKey, flags: press.shift ? shiftFlag : 0, units: units)", "tap(press.virtualKey, flags: press.shift ? shiftFlag : 0)"),
    ("the up without the string", T,
     "out.append(Event(key, down: false, flags: flags, units: units))", "out.append(Event(key, down: false, flags: flags))"),
    ("the up before the down", T,
     "            out.append(Event(key, down: true, flags: flags, units: units))\n            out.append(Event(key, down: false, flags: flags, units: units))",
     "            out.append(Event(key, down: false, flags: flags, units: units))\n            out.append(Event(key, down: true, flags: flags, units: units))"),
    ("the typing ignored (keys for an input method)", T, "if typing == .keys, let press", "if let press"),
    ("the string's key not key 0", T, "package static let stringKey: UInt16 = 0", "package static let stringKey: UInt16 = 12"),
    ("Shift's key is the right Shift", T, "package static let shiftKey: UInt16 = 56", "package static let shiftKey: UInt16 = 60"),
    ("Return on Enter's key", T, "package static let returnKey: UInt16 = 36", "package static let returnKey: UInt16 = 76"),
]

sys.exit(0 if module.mutate("typed-keys", MUTANTS, sys.argv[1]) else 1)
