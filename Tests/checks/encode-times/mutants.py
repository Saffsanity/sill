"""Mutants of EncodeTimes.swift, CappedFrames.swift and Stats.adding: each must compile and make encode-times/main.swift fail.
usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
E, C, S = ("Sources/SillHost/" + f for f in ("EncodeTimes.swift", "CappedFrames.swift", "Stats.swift"))
M = [
    ("T1 captured to encoded from the refresh, as before", E, "whole: back - handed,", "whole: back - refresh,"),
    ("T2 the age never below 0, as before", E, "age: back - refresh)", "age: max(0, back - refresh))"),
    ("T3 the age from the handing over", E, "age: back - refresh)", "age: back - handed)"),
    ("T4 the turn counted as a wait", E, "wait: back - turn - handed", "wait: back - handed"),
    ("T5 the wait from the refresh", E, "wait: back - turn - handed", "wait: back - turn - refresh"),
    ("T6 one encoded once more counted as captured", E, "        guard let parts else { return }\n        wholes += 1; wholeSum += parts.whole; wholeMost = max(wholeMost, parts.whole)\n",
     "        wholes += 1; wholeSum += parts?.whole ?? turn; wholeMost = max(wholeMost, parts?.whole ?? turn)\n"),
    ("T7 one encoded once more not counted at all", E, "        turns += 1; turnSum += turn; turnMost = max(turnMost, turn)\n        guard let parts else { return }\n",
     "        guard let parts else { return }\n        turns += 1; turnSum += turn; turnMost = max(turnMost, turn)\n"),
    ("T8 counting never starts again", E, "        self = EncodeTimes()\n", ""),
    ("T9 the longest left out", E, "t.wholes > 0 ? t.wholeMost * 1000 : nil", "t.wholes > 0 ? t.wholeSum * 1000 : nil"),
    ("T10 the encoder's longest an average", E, "t.turnMost * 1000", "t.turnSum / Double(t.turns) * 1000"),
    ("C1 a held frame handed over as it goes", C, "handed: frame.handed, gap:", "handed: Self.uptime(), gap:"),
    ("C2 the refresh for the handing over", C, "taken(buffer, pts, handed: now, gap: gap)", "taken(buffer, pts, handed: pts.seconds, gap: gap)"),
    ("C3 when it is due for when it came", C, "held = (buffer, pts, now, now + wait)", "held = (buffer, pts, now + wait, now + wait)"),
    ("S1 the longest from 0", S, "guard let t else { return (1, seconds, seconds) }", "guard let t else { return (1, seconds, max(0, seconds)) }"),
    ("S2 the shortest for the longest", S, "max(t.longest, seconds))", "min(t.longest, seconds))"),
]
sys.exit(0 if module.mutate("encode-times", M, sys.argv[1]) else 1)
