"""KeyEventFlags.swift's mutants: each must compile and make key-flags/main.swift fail. usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
F = "Sources/SillHost/KeyEventFlags.swift"
POSTING = "return withSides(stroke.flags) | (stroke.down ? Self.own(stroke.virtualKey) : 0)"
M = [
    ("the arrows without fn (⌃← no shortcut of the Mac's, 0.7.0's)", F, "case 123, 124, 125, 126: return fn | numericPad", "case 123, 124, 125, 126: return numericPad"),
    ("the arrows without the numeric pad", F, "case 123, 124, 125, 126: return fn | numericPad", "case 123, 124, 125, 126: return fn"),
    ("one arrow left out", F, "case 123, 124, 125, 126: return fn | numericPad", "case 123, 124, 125: return fn | numericPad"),
    ("F11 without fn", F, "case 122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111: return fn", "case 122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 111: return fn"),
    ("F3's keycode mistyped", F, "case 122, 120, 99, 118,", "case 122, 120, 98, 118,"),
    ("Home without fn", F, "case 115, 116, 117, 119, 121: return fn", "case 116, 117, 119, 121: return fn"),
    ("fn on every key", F, "        default: return 0\n", "        default: return fn\n"),
    ("a key's own flags on its up too (fn left in the table for the next click)", F, POSTING, "return withSides(stroke.flags) | Self.own(stroke.virtualKey)"),
    ("no own flags at all", F, POSTING, "return withSides(stroke.flags)"),
    ("no sides at all", F, POSTING, "return stroke.flags | (stroke.down ? Self.own(stroke.virtualKey) : 0)"),
    ("left and right ⌘ swapped", F, "55: (0x0000_0008, KeyStrokes.command), 54: (0x0000_0010, KeyStrokes.command)", "55: (0x0000_0010, KeyStrokes.command), 54: (0x0000_0008, KeyStrokes.command)"),
    ("right ⌃'s bit mistyped", F, "62: (0x0000_2000, KeyStrokes.control)", "62: (0x0000_0080, KeyStrokes.control)"),
    ("left ⇧'s and left ⌥'s bits swapped", F, ["56: (0x0000_0002, KeyStrokes.shift)", "58: (0x0000_0020, KeyStrokes.option)"], ["56: (0x0000_0020, KeyStrokes.shift)", "58: (0x0000_0002, KeyStrokes.option)"]),
    ("a modifier's key never let go", F, "if stroke.down { down.insert(stroke.virtualKey) } else { down.remove(stroke.virtualKey) }", "if stroke.down { down.insert(stroke.virtualKey) }"),
    ("a side without its flag", F, "guard let side = Self.sides[key], flags & side.flag != 0 else { return held }", "guard let side = Self.sides[key] else { return held }"),
    ("only one side at a time", F, "return held | side.bit", "return flags | side.bit"),
    ("a repeat without its own flags", F, "{ withSides(flags) | Self.own(virtualKey) }", "{ withSides(flags) }"),
    ("a repeat without the sides", F, "{ withSides(flags) | Self.own(virtualKey) }", "{ flags | Self.own(virtualKey) }"),
    ("fn's mask mistyped", F, "package static let fn: UInt64 = 0x80_0000", "package static let fn: UInt64 = 0x40_0000"),
    ("the log says nothing of the keypad", F, "        if flags & numericPad != 0 { said.append(\"keypad\") }\n", ""),
    ("the log's sides swapped", F, "(55, \"left command\"), (54, \"right command\")", "(54, \"left command\"), (55, \"right command\")"),
    ("no words as empty words", F, "return said.isEmpty ? nil : said.joined(separator: \", \")", "return said.joined(separator: \", \")"),
]
sys.exit(0 if module.mutate("key-flags", M, sys.argv[1]) else 1)
