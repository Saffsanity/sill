"""Mutants of ChipCorner.swift (iOSClient): each must compile and make chip-corner/main.swift fail. usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
F = "iOSClient/ChipCorner.swift"
M = [
    ("over the recording's light", F, "&& width < sideBySide ? recordingLight + gap : inset", "&& width < sideBySide ? inset : inset"),
    ("past the light everywhere", F, "        recording && (landscape || linkLineShown) && width < sideBySide ?", "        recording && width < sideBySide ?"),
    ("past the light on a wide picture", F, "(landscape || linkLineShown) && width < sideBySide ?", "(landscape || linkLineShown) ?"),
    ("moved with nothing recording", F, "        recording && (landscape", "        (landscape"),
    ("the light taken for smaller", F, "static let recordingLight: CGFloat = 36", "static let recordingLight: CGFloat = 20"),
    ("only on a device's side", F, "(landscape || linkLineShown)", "landscape"),
]
sys.exit(0 if module.mutate("chip-corner", M, sys.argv[1]) else 1)
