#!/usr/bin/env python3
"""Mutants of KeyframeRhythm.swift (Sources/SillHost): each changes it in one place, is compiled with the check (main.swift) and must make it fail. A
mutant that does not compile is not counted as caught; one that never ends is.
usage: mutants.py"""
import os, subprocess, sys
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(ROOT, ".build", "checks", "keyframe-rhythm")
os.makedirs(OUT, exist_ok=True)
src = open(os.path.join(ROOT, "Sources/SillHost/KeyframeRhythm.swift")).read()
MUTANTS = [
    ("the encoder's own every 4 s again", "ownSeconds = 30", "ownSeconds = 4"),
    ("the encoder's own every 60 s", "ownSeconds = 30", "ownSeconds = 60"),
    ("leaned on every 8 s", "leanedSeconds = 4", "leanedSeconds = 8"),
    ("a wait of 8 s before it leans", "patience: TimeInterval = 3.5", "patience: TimeInterval = 8"),
    ("one that waited exactly 3.5 s left", "now - $0 >= patience", "now - $0 > patience"),
    ("a device that cannot ask forgotten", "!asks || recording ||", "recording ||"),
    ("a recording forgotten", "!asks || recording ||", "!asks ||"),
    ("a device that waits forgotten", "waitsSince.map { now - $0 >= patience } ?? false", "false"),
    ("a frame late", "since >= fps * Self.leanedSeconds", "since > fps * Self.leanedSeconds"),
    ("in frames at 60 whatever the rate", "since >= fps * Self.leanedSeconds", "since >= 60 * Self.leanedSeconds"),
    ("one asked for passed over", "asked || (leaned &&", "(leaned &&"),
    ("leaned on by nobody, made all the same", "(leaned && since >=", "(since >="),
    ("the count not begun again by one forced", "        since = 0\n        return true", "        return true"),
    ("the count not begun again by the encoder's own", "mutating func came() { since = 0 }", "mutating func came() {}"),
    ("frames not counted", "        since += 1\n", "        since += 0\n"),
]
caught = 0
for i, (name, old, new) in enumerate(MUTANTS, 1):
    if src.count(old) != 1:
        print(f"M{i:02} BAD      {name}: pattern found {src.count(old)} times"); continue
    d = os.path.join(OUT, f"m{i:02}"); os.makedirs(d, exist_ok=True)
    open(os.path.join(d, "KeyframeRhythm.swift"), "w").write(src.replace(old, new))
    b = subprocess.run(["swiftc", "-O", "-package-name", "sill", os.path.join(d, "KeyframeRhythm.swift"), os.path.join(HERE, "main.swift"), "-o", os.path.join(d, "check")], capture_output=True, text=True)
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
