"""Mutants of the key row's modifiers around a click (iOSClient/KeyChords.swift, ClickModifiers) and of the input view's use of them:
each changes one place and must make the check fail. usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import module
C = "iOSClient/KeyChords.swift"
M = [
    ("before: a click takes nothing with it", C, "            held = latched.subtracting(others)\n", "            held = []\n"),
    ("one held on a keyboard pressed again, and let go", C, "            held = latched.subtracting(others)\n", "            held = latched\n"),
    ("a press beside the picture a click", C, "            guard lands else { return ([], [], false) }\n", ""),
    ("a second button presses them again", C, "            guard buttons.isEmpty else { return ([], [], false) }\n            held", "            held"),
    ("let go with the first button up", C, "            guard buttons.isEmpty else { return ([], [], false) }\n            defer { held = [] }\n", "            defer { held = [] }\n"),
    ("the left button's release forgotten", C, "            buttons.remove(action == .leftUp ? .leftDown : .rightDown)\n", "            buttons.remove(.rightDown)\n"),
    ("the right button's release forgotten", C, "            buttons.remove(action == .leftUp ? .leftDown : .rightDown)\n", "            buttons.remove(.leftDown)\n"),
    ("they go up again with every release", C, "            defer { held = [] }\n            return ([], KeyChord", "            return ([], KeyChord"),
    ("the latch stays", C, "return (KeyChord.modifiersDown(held, over: others), [], true)", "return (KeyChord.modifiersDown(held, over: others), [], false)"),
    ("the latch spent at the release", C, "return ([], KeyChord.modifiersUp(held, over: others), false)", "return ([], KeyChord.modifiersUp(held, over: others), true)"),
    ("a keyboard's own let go before the click", C, "return (KeyChord.modifiersDown(held, over: others), [], true)", "return (KeyChord.modifiersDown(held), [], true)"),
    ("a keyboard's own let go after the click", C, "return ([], KeyChord.modifiersUp(held, over: others), false)", "return ([], KeyChord.modifiersUp(held), false)"),
]
sys.exit(0 if module.mutate("click-modifiers", M, sys.argv[1]) else 1)
