"""SpecialKeys.swift's and SpecialKey.swift's mutants: each must compile and make special-keys/main.swift fail. usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
F = "Sources/SillHost/SpecialKeys.swift"
W = "Sources/StreamProtocol/SpecialKey.swift"
KEYS = "KeyStroke(virtualKey: code, down: true, flags: flags | KeyEventFlags.fn)"
M = [
    ("a name changed on the wire", W, "case rewind, playPause, fastForward, mute, volumeDown, volumeUp", "case rewind, playPause = \"play\", fastForward, mute, volumeDown, volumeUp"),
    ("two names in another order (F1's and F2's icons swapped)", W, "case brightnessDown, brightnessUp,", "case brightnessUp, brightnessDown,"),
    ("generation 2", W, "public static let generation = 1", "public static let generation = 2"),
    ("a Mac that says nothing is sent them", W, "(generation ?? 0) >= 1", "(generation ?? 1) >= 1"),
    ("a later Mac is sent none", W, "(generation ?? 0) >= 1", "generation == 1"),
    ("brightness the wrong way round", F, ["case .brightnessDown: return .key(145)", "case .brightnessUp: return .key(144)"],
     ["case .brightnessDown: return .key(144)", "case .brightnessUp: return .key(145)"]),
    ("Mission Control by the Launchpad key", F, "case .missionControl: return .key(160)", "case .missionControl: return .key(131)"),
    ("Spotlight's and dictation's keys swapped", F, ["case .spotlight: return .key(177)", "case .dictation: return .key(176)"],
     ["case .spotlight: return .key(176)", "case .dictation: return .key(177)"]),
    ("Do Not Disturb by the Globe key", F, "case .doNotDisturb: return .key(178)", "case .doNotDisturb: return .key(179)"),
    ("rewind by the track before", F, "case .rewind: return .button(20)", "case .rewind: return .button(18)"),
    ("play by the next button", F, "case .playPause: return .button(16)", "case .playPause: return .button(17)"),
    ("fast forward by the next track", F, "case .fastForward: return .button(19)", "case .fastForward: return .button(17)"),
    ("mute by the power key", F, "case .mute: return .button(7)", "case .mute: return .button(6)"),
    ("the volume the wrong way round", F, ["case .volumeDown: return .button(1)", "case .volumeUp: return .button(0)"],
     ["case .volumeDown: return .button(0)", "case .volumeUp: return .button(1)"]),
    ("no fn on the key", F, KEYS, "KeyStroke(virtualKey: code, down: true, flags: flags)"),
    ("fn left after the key's up", F, "KeyStroke(virtualKey: code, down: false, flags: held)", "KeyStroke(virtualKey: code, down: false, flags: held | KeyEventFlags.fn)"),
    ("the chord's modifiers left after the key's up", F, "KeyStroke(virtualKey: code, down: false, flags: held)", "KeyStroke(virtualKey: code, down: false, flags: flags)"),
    ("the chord's modifiers left after the button's up", F, "Button(type: type, down: false, flags: held)", "Button(type: type, down: false, flags: flags)"),
    ("the button never up", F, "Button(type: type, down: false, flags: held)", "Button(type: type, down: true, flags: held)"),
    ("Caps Lock held with it", F, "KeyStrokes.flags(fromDevice: modifiers) & ~KeyStrokes.capsLock | held", "KeyStrokes.flags(fromDevice: modifiers) | held"),
    ("what is held not on it", F, "KeyStrokes.flags(fromDevice: modifiers) & ~KeyStrokes.capsLock | held", "KeyStrokes.flags(fromDevice: modifiers) & ~KeyStrokes.capsLock"),
    ("what the device says not on it", F, "KeyStrokes.flags(fromDevice: modifiers) & ~KeyStrokes.capsLock | held", "held"),
    ("down and up the other way round", F, "private var state: Int { down ? 0xA : 0xB }", "private var state: Int { down ? 0xB : 0xA }"),
    ("the button a byte off in its data", F, "package var data1: Int { type << 16 | state << 8 }", "package var data1: Int { type << 8 | state << 16 }"),
    ("no modifiers in the event's flags", F, "package var eventFlags: UInt64 { flags | UInt64(state) << 8 }", "package var eventFlags: UInt64 { UInt64(state) << 8 }"),
    ("no state in the event's flags", F, "package var eventFlags: UInt64 { flags | UInt64(state) << 8 }", "package var eventFlags: UInt64 { flags }"),
    ("a tablet's subtype", F, "package static let subtype: Int16 = 8", "package static let subtype: Int16 = 1"),
    ("the log reads every button as down", F, "data1 >> 8 & 0xFF == 0xA)", "data1 >> 8 & 0xFF != 0)"),
    ("every key brings the window's app in front", F, "{ key == .dictation }", "{ _ = key; return true }"),
    ("dictation without its app in front", F, "{ key == .dictation }", "{ _ = key; return false }"),
]
sys.exit(0 if module.mutate("special-keys", M, sys.argv[1]) else 1)
