"""Mutants of DeviceNote.swift (Sources/SillHost): each must compile and make device-note/main.swift fail. usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
F = "Sources/SillHost/DeviceNote.swift"
M = [
    ("a device that is not paired", F, "guard paired, let note else", "guard let note else"),
    ("not cleaned", F, "let text = SafeText.label(note, limit: limit)", "let text = String(note.prefix(limit))"),
    ("cut at a label's 64", F, "SafeText.label(note, limit: limit)", "SafeText.label(note)"),
    ("not cut", F, "static let limit = 200", "static let limit = 10_000"),
    ("an empty one said", F, "text.isEmpty ? nil : ", "text.isEmpty && false ? nil : "),
    ("whose it is left out", F, "\"client \\(device) says: \\(text)\"", "\"client says: \\(text)\""),
]
sys.exit(0 if module.mutate("device-note", M, sys.argv[1]) else 1)
