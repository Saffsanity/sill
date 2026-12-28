#!/usr/bin/env python3
"""Mutants of DevicePace.swift (Sources/SillHost): each changes it in one place, is compiled with the check (main.swift) and must make it fail. A
mutant that does not compile is not counted as caught; one that never ends is.
usage: mutants.py"""
import os, subprocess, sys
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(ROOT, ".build", "checks", "device-pace")
os.makedirs(OUT, exist_ok=True)
src = open(os.path.join(ROOT, "Sources/SillHost/DevicePace.swift")).read()
MUTANTS = [
    ("a pace for a device that gets every frame", "guard stream > 0, asks < stream else { return nil }", "guard stream > 0, asks <= stream else { return nil }"),
    ("a pace with no stream", "guard stream > 0, asks < stream else", "guard asks < stream || stream == 0 else"),
    ("fewer said where none can be left out", "        guard layers, asks < stream else { return stream }", "        guard asks < stream else { return stream }"),
    ("more said than there are", "        guard layers, asks < stream else { return stream }", "        guard layers else { return stream }"),
    ("less than half promised", "        return max(asks, (stream + 1) / 2)", "        return asks"),
    ("layers for devices all alike", "asks.contains { $0 < stream }", "asks.contains { $0 <= stream }"),
    ("layers for a faster device", "asks.contains { $0 < stream }", "asks.contains { $0 != stream }"),
    ("a frame a later one needs left out", "        guard leavable, owed < Self.whole else {", "        guard owed < Self.whole else {"),
    ("nothing ever left out", "        guard leavable, owed < Self.whole else {", "        guard leavable, owed < -2 else {"),
    ("one owed all but a tenth not sent", "static let whole = 0.9", "static let whole = 1.1"),
    ("one owed by half sent", "static let whole = 0.9", "static let whole = 0.5"),
    ("a burst after a pause", "static let most = 1.5", "static let most = 9.0"),
    ("nothing kept over", "static let most = 1.5", "static let most = 1.0"),
    ("a keyframe left out", "        guard let last, !key, pts > last else {", "        guard let last, pts > last else {"),
    ("another clock waited out", "        guard let last, !key, pts > last else {", "        guard let last, !key else {"),
    ("the count not begun again at a keyframe", "            self.last = pts\n            owed = 0\n", "            self.last = pts\n"),
    ("counted from the last one sent alone", "        self.last = pts\n        guard leavable", "        guard leavable"),
    ("by count, not by time", "(pts - last) * Double(rate))", "Double(rate) / Double(stream))"),
    ("a frame sent not counted", "            owed = max(-1, owed - 1)\n            return true\n", "            return true\n"),
    ("a debt without end", "            owed = max(-1, owed - 1)\n            return true\n", "            owed -= 1\n            return true\n"),
    ("the kept one not counted", "    mutating func keptGoes() { owed = max(-1, owed - 1) }", "    mutating func keptGoes() { }"),
    ("the kept one's debt without end", "    mutating func keptGoes() { owed = max(-1, owed - 1) }", "    mutating func keptGoes() { owed -= 1 }"),
    ("the kept one waits for one frame alone", "2 / Double(stream) }", "1 / Double(stream) }"),
]
caught = 0
for i, (name, old, new) in enumerate(MUTANTS, 1):
    if src.count(old) != 1:
        print(f"M{i:02} BAD      {name}: pattern found {src.count(old)} times"); continue
    d = os.path.join(OUT, f"m{i:02}"); os.makedirs(d, exist_ok=True)
    open(os.path.join(d, "DevicePace.swift"), "w").write(src.replace(old, new))
    b = subprocess.run(["swiftc", "-O", os.path.join(d, "DevicePace.swift"), os.path.join(HERE, "main.swift"), "-o", os.path.join(d, "check")], capture_output=True, text=True)
    if b.returncode:
        print(f"M{i:02} NOBUILD  {name}: {(b.stderr.strip().splitlines() or ['?'])[0]}"); continue
    try:
        r = subprocess.run([os.path.join(d, "check")], capture_output=True, text=True, timeout=60)
        failed = r.returncode != 0
        first = next((l for l in r.stdout.splitlines() if l.startswith("FAIL")), "it crashed")
    except subprocess.TimeoutExpired:
        failed, first = True, "it never ended"
    if failed: caught += 1; print(f"M{i:02} CAUGHT   {name}: {first[:140]}")
    else: print(f"M{i:02} MISSED   {name}")
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
