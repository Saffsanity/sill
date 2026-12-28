"""Mutants of LineBreakField.swift (Sources/SillHost) and DictatedBreaks.swift (Sources/StreamProtocol): each changes
it in one place, is compiled with the check as one module (../module.py) and must make the check fail.
usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import module

L = "Sources/SillHost/LineBreakField.swift"
D = "Sources/StreamProtocol/DictatedBreaks.swift"
M = [
    ("secure input ignored", L, "guard !reading.secureInput, reading.subrole", "guard reading.subrole"),
    ("a password field allowed", L, "reading.subrole != secureField, ", ""),
    ("any role allowed", L, "reading.role == textArea,", "reading.role != nil,"),
    ("any app allowed", L, "        return chatApps.contains(app)\n", "        return !app.isEmpty\n"),
    ("Terminal added", L, '        "com.hnc.Discord",\n', '        "com.hnc.Discord",\n        "com.apple.Terminal",\n'),
    ("Messages added", L, '        "com.hnc.Discord",\n', '        "com.hnc.Discord",\n        "com.apple.MobileSMS",\n'),
    ("Slack left out", L, '        "com.tinyspeck.slackmacgap",\n', ''),
    ("a new number for the same element", L, "if !same || current == 0 { current += 1 }", "current += 1"),
    ("the first read numbered 0", L, "if !same || current == 0 { current += 1 }", "if !same { current += 1 }"),
    ("an answer in any field", L, "        guard let read, read.takesNewLine else { return nil }", "        guard let read else { return nil }"),
    ("an edit for another field typed", L, "return read.field == field && read.takesNewLine", "return read.takesNewLine"),
    ("an edit where it no longer takes it typed", L, "return read.field == field && read.takesNewLine", "return read.field == field"),
    ("kind 250", "Sources/StreamProtocol/StreamMessage.swift", "case dictatedBreak = 56", "case dictatedBreak = 250"),
    ("generation 2", D, "public static let generation = 1", "public static let generation = 2"),
    ("no limit on backspaces", D, "count >= 0 && count <= Self.maxEdit && length", "count >= 0 && length"),
    ("negative backspaces an edit", D, "count >= 0 && count <= Self.maxEdit", "count <= Self.maxEdit"),
    ("an empty edit is one", D, " && (count > 0 || length > 0)", ""),
    ("a drop is an edit", D, "guard field != nil, ask == nil, answer == nil, dropped == nil else", "guard field != nil, ask == nil, answer == nil else"),
    ("\\r typed as text", D, 'if character == "\\n" || character == "\\r" || character == "\\r\\n" {', 'if character == "\\n" || character == "\\r\\n" {'),
    ("the backspaces after the text", D, "var out: [InputEvent] = Array(repeating: .text(\"\\u{8}\"), count: backspaces ?? 0)",
     "var out: [InputEvent] = []"),
    ("shift left down", D, "        .key(hidUsage: 0xE1, down: false, modifiers: 0),\n", ""),
    ("the window list key renamed", "Sources/StreamProtocol/Switcher.swift", "    public var dictatedBreaks: Int?\n", "    public var lineBreaks: Int?\n    public var dictatedBreaks: Int? { get { lineBreaks } set { lineBreaks = newValue } }\n"),
]
sys.exit(0 if module.mutate("line-break-field", M, sys.argv[1]) else 1)
