#!/usr/bin/env python3
"""Mutants of EvenCap.swift (Sources/SillHost): each changes it in one place, is compiled with the check (main.swift) and
StreamRate.swift and must make it fail. A mutant that does not compile is not counted as caught.
usage: mutants.py"""
import os, subprocess, sys
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(ROOT, ".build", "checks", "even-cap")
os.makedirs(OUT, exist_ok=True)
SRC = os.path.join(ROOT, "Sources/SillHost/EvenCap.swift")
src = open(SRC).read()
TAKE = "        guard every > 1, passed < Double(every) - Self.early, passed > -Double(every) - 1 else {\n"
WAIT = "        return .hold(wait: (Double(every) - max(0, passed) + Self.grace) * refresh)"
SLOT = "        last = slot\n"
MOVE = "        if let before = filled, abs((shown - before) / refresh - Double(every)) < Self.early, slot - (moved ?? -.infinity) >= 1 {\n"
MUTANTS = [
    ("every frame taken (no cap)", TAKE, "        guard every > 1000, passed < Double(every) - Self.early, passed > -Double(every) - 1 else {\n"),
    ("one refresh more waited for", TAKE, "        guard every > 1, passed < Double(every) + 1 - Self.early, passed > -Double(every) - 1 else {\n"),
    ("one refresh too soon", TAKE, "        guard every > 1, passed < Double(every) - 1 - Self.early, passed > -Double(every) - 1 else {\n"),
    ("a frame a hair early held", "    static let early = 1.0 / 3\n", "    static let early = 0.0\n"),
    ("half a refresh early taken", "    static let early = 1.0 / 3\n", "    static let early = 0.6\n"),
    ("every frame of a display it does not divide held", TAKE, "        guard passed < Double(every) - Self.early, passed > -Double(every) - 1 else {\n"),
    ("held for days after another clock", TAKE, "        guard every > 1, passed < Double(every) - Self.early else {\n"),
    ("a held frame waits for its slot alone", "    static let grace = 0.5\n", "    static let grace = 0.0\n"),
    ("a held frame waits a refresh too long", "    static let grace = 0.5\n", "    static let grace = 1.5\n"),
    ("a held frame waits the whole slot", WAIT, "        return .hold(wait: (Double(every) + Self.grace) * refresh)"),
    ("one older than the slot waits longer", WAIT, "        return .hold(wait: (Double(every) - passed + Self.grace) * refresh)"),
    ("counted from the first frame of all", "            self.last = pts\n            waiting = nil\n", "            waiting = nil\n"),
    ("the slot of a held frame not counted", SLOT, ""),
    ("a held frame's slot half a refresh late", SLOT, "        last = slot + refresh / 2\n"),
    ("the gap of a held one not said as the slot's", "        return gap\n    }\n}\n", "        return 0\n    }\n}\n"),
    ("the first frame of all said as after one", "self.last = pts; return .take(gap: nil)", "self.last = pts; return .take(gap: 0)"),
    ("the first frame forgotten", "self.last = pts; return .take(gap: nil)", "return .take(gap: nil)"),
    ("the stream's step, whatever the display", "        every = StreamRate.every(rate: rate, displayHz: displayHz, sills: sills) ?? 1\n", "        every = 2\n"),
    ("a refresh of the stream's, not the display's", "        refresh = 1 / (StreamRate.usable(displayHz) ?? Double(max(1, rate)))\n", "        refresh = 1 / Double(max(1, rate))\n"),
    ("the Mac's own display held evenly too", "displayHz: displayHz, sills: sills) ?? 1\n", "displayHz: displayHz, sills: true) ?? 1\n"),
    ("the slots never moved to an app beside them", MOVE, "        if false, let before = filled {\n"),
    ("the slots moved at the first held frame", MOVE, "        if slot - (moved ?? -.infinity) >= 1 {\n"),
    ("the slots moved whatever the held frames' distance", MOVE, "        if let before = filled, before < shown, slot - (moved ?? -.infinity) >= 1 {\n"),
    ("the slots moved again and again", MOVE, "        if let before = filled, abs((shown - before) / refresh - Double(every)) < Self.early {\n"),
    ("the slots moved in full motion", "        if let newest, (pts - newest) / refresh < 1.5 { filled = nil }", "        if let newest, newest < 0 { filled = nil }"),
]
caught = 0
for i, (name, old, new) in enumerate(MUTANTS, 1):
    if src.count(old) != 1:
        print(f"M{i:02} BAD      {name}: pattern found {src.count(old)} times"); continue
    d = os.path.join(OUT, f"m{i:02}"); os.makedirs(d, exist_ok=True)
    open(os.path.join(d, "EvenCap.swift"), "w").write(src.replace(old, new))
    b = subprocess.run(["swiftc", "-O", os.path.join(d, "EvenCap.swift"), os.path.join(ROOT, "Sources/SillHost/StreamRate.swift"), os.path.join(HERE, "main.swift"),
                        "-o", os.path.join(d, "check")], capture_output=True, text=True)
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
