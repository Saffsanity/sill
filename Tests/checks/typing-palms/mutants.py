"""TypingPalms.swift's mutants: each must compile and make typing-palms/main.swift fail.
usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
F = "iOSClient/TypingPalms.swift"
TYPING = "let typing = last.map { time >= $0.at && time - $0.at < ($0.inRun ? Self.after : Self.afterOne) } ?? false"
M = [
    ("a shorter while after typing", F, "static let after = 0.5", "static let after = 0.3"),
    ("a click after one key lost for longer", F, "static let afterOne = 0.25", "static let afterOne = 0.5"),
    ("any two keys a run", F, "static let run = 1.0", "static let run = 10.0"),
    ("a palm's roll moves the pointer", F, "static let means: CGFloat = 14", "static let means: CGFloat = 5"),
    ("a thumb is a palm", F, "static let widest: CGFloat = 42", "static let widest: CGFloat = 28"),
    # Landing
    ("typing never counts", F, TYPING, "let typing = false"),
    ("typing always counts", F, TYPING, "let typing = last != nil"),
    ("a key by itself like a run", F, TYPING, TYPING.replace("($0.inRun ? Self.after : Self.afterOne)", "Self.after")),
    ("a touch of before the key a hand at it", F, TYPING, TYPING.replace("time >= $0.at && ", "")),
    ("a palm lands as a finger", F, "radius > Self.widest ? .rests : typing ? .waits : .finger", "typing ? .waits : .finger"),
    ("a hand at the keys lands as a finger", F, "radius > Self.widest ? .rests : typing ? .waits : .finger", "radius > Self.widest ? .rests : .finger"),
    ("a palm after a key only waits", F, "radius > Self.widest ? .rests : typing ? .waits : .finger", "typing ? .waits : radius > Self.widest ? .rests : .finger"),
    # Moving
    ("never told where it is", F, "        touch.at = point\n", ""),
    ("across alone counts", F, "hypot(point.x - touch.landed.x, point.y - touch.landed.y) >= Self.means", "abs(point.x - touch.landed.x) >= Self.means"),
    ("back where it began it has gone nowhere", F, ">= Self.means { touch.travelled = true }", ">= Self.means { touch.travelled = true } else { touch.travelled = false }"),
    ("a palm that settles stays a finger", F, "case .finger: if radius > Self.widest, !touch.travelled, !dragging { touch.verdict = .rests }", "case .finger: break"),
    ("a finger at work that broadens stops", F, "if radius > Self.widest, !touch.travelled, !dragging {", "if radius > Self.widest, !dragging {"),
    ("a drag's finger that broadens stops", F, "if radius > Self.widest, !touch.travelled, !dragging {", "if radius > Self.widest, !touch.travelled {"),
    ("a waiting palm that settles moves the pointer", F, "touch.verdict = radius > Self.widest ? .rests : touch.travelled ? .moves : .waits", "touch.verdict = touch.travelled ? .moves : .waits"),
    ("a waiting finger never means it", F, "touch.verdict = radius > Self.widest ? .rests : touch.travelled ? .moves : .waits", "touch.verdict = radius > Self.widest ? .rests : .waits"),
    ("a waiting finger that means it is a finger again", F, "touch.travelled ? .moves : .waits", "touch.travelled ? .finger : .waits"),
    ("what became of it forgotten", F, "        touches[id] = touch\n        return touch.verdict", "        return touch.verdict"),
    ("a finger gone is still counted", F, "mutating func lifted(_ id: Int) { touches[id] = nil }", "mutating func lifted(_ id: Int) { }"),
    # A key
    ("a key never told", F, "        last = (time, last.map { time - $0.at < Self.run } ?? false)\n", ""),
    ("every key by itself", F, "last.map { time - $0.at < Self.run } ?? false)", "false)"),
    ("every key in a run", F, "last.map { time - $0.at < Self.run } ?? false)", "true)"),
    ("a finger at work rests", F, "let still = own.filter { !$0.value.travelled }", "let still = own.filter { _ in true }"),
    ("a still finger is at work", F, "let atWork = own.filter(\\.value.travelled)", "let atWork = own.filter { _ in true }"),
    ("a drag's finger rests", F, "guard !dragging, !still.isEmpty, atWork.count < 2 else", "guard !still.isEmpty, atWork.count < 2 else"),
    ("a scroll broken off", F, "guard !dragging, !still.isEmpty, atWork.count < 2 else", "guard !dragging, !still.isEmpty else"),
    ("a lone finger at work loses its clicks", F, "guard !dragging, !still.isEmpty, atWork.count < 2 else", "guard !dragging, atWork.count < 2 else"),
    ("a still finger told to rest and not resting", F, "        for id in still { touches[id]?.verdict = .rests }\n", ""),
    ("the finger at work beside a palm a finger still", F, "        if let id = atWork.first { touches[id]?.verdict = .moves }\n", ""),
    ("nobody told that it goes on", F, "return Rest(rest: still, goesOn: atWork.first)", "return Rest(rest: still, goesOn: nil)"),
]
sys.exit(0 if module.mutate("typing-palms", M, sys.argv[1]) else 1)
