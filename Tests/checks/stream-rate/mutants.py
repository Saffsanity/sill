#!/usr/bin/env python3
"""Mutants of StreamRate.swift (Sources/SillHost): each changes it in one place, is compiled with the check (main.swift)
and must make it fail. A mutant that does not compile is not counted as caught.
usage: mutants.py"""
import os, subprocess, sys
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(ROOT, ".build", "checks", "stream-rate")
os.makedirs(OUT, exist_ok=True)
SRC = os.path.join(ROOT, "Sources/SillHost/StreamRate.swift")
src = open(SRC).read()
RATE = "        let rate = min(asked, limit, display ?? asked, software ?? asked)\n"
HELD = "heldBy: rate == limit ? .limit : rate == display ? .display : .software)"
HALF = "        if let hz = usable(displayHz), every(rate: rate, displayHz: hz, sills: sills) != nil { return 0.5 / hz }\n"
STEP = "        return abs(steps - whole) <= 0.005 * whole ? Int(whole) : nil\n"
MUTANTS = [
    ("the software encoder asked for 120", "static let softwareMost = 60", "static let softwareMost = 120"),
    ("no floor of 24", "static let least = 24, unsaid = 60", "static let least = 1, unsaid = 60"),
    ("120 before a device has said", "static let least = 24, unsaid = 60", "static let least = 24, unsaid = 120"),
    ("the limit under 24 kept", "let asked = max(least, asked ?? unsaid), limit = max(least, limit)", "let asked = max(least, asked ?? unsaid), limit = limit"),
    ("the limit ignored", RATE, "        let rate = min(asked, display ?? asked, software ?? asked)\n"),
    ("the display ignored", RATE, "        let rate = min(asked, limit, software ?? asked)\n"),
    ("the software encoder ignored", RATE, "        let rate = min(asked, limit, display ?? asked)\n"),
    ("a 59.94 Hz display at 59", "max(least, Int($0.rounded()))", "max(least, Int($0))"),
    ("a display under 24 Hz not floored", "max(least, Int($0.rounded()))", "Int($0.rounded())"),
    ("a hold named at the rate asked", "        guard rate < asked else { return Ruling(rate: rate, asked: asked, heldBy: nil) }\n", ""),
    ("the display named before the limit", HELD, "heldBy: rate == display ? .display : rate == limit ? .limit : .software)"),
    ("the software encoder named before the display", HELD, "heldBy: rate == limit ? .limit : rate == software ? .software : .display)"),
    ("the capture asked as before: one frame's time", "static let late = 0.001", "static let late = 0.0"),
    ("twice what the capture adds taken off", "static let late = 0.001", "static let late = 0.002"),
    ("a whole refresh asked for", HALF, "        if let hz = usable(displayHz), every(rate: rate, displayHz: hz, sills: sills) != nil { return 1 / hz }\n"),
    ("the display's rate not used", HALF, ""),
    ("half a refresh on any faster display", HALF, "        if let hz = usable(displayHz) { return 0.5 / hz }\n"),
    ("a faster display that the rate divides asked for the rate, as until 2026-12-23", HALF, "        if let hz = usable(displayHz), hz < Double(rate) + 0.5 { return 0.5 / hz }\n"),
    ("a display slower than the stream has no step", "        if hz < Double(rate) + 0.5 { return 1 }\n", ""),
    ("a rate that does not divide the display's rounded", STEP, "        return Int(whole)\n"),
    ("119.88 Hz no multiple of 60", STEP, "        return steps == whole ? Int(whole) : nil\n"),
    ("a step loosely whole", STEP, "        return abs(steps - whole) <= 0.3 * whole ? Int(whole) : nil\n"),
    ("the refreshes taken not said", "        return n == 1 ? of : of + ", "        return n >= 1 ? of : of + "),
    ("a faster display's rate not said", ' + ", for \\(rate) a second"', ""),
    ("the Mac's own displays asked for every refresh too", "        guard sills else { return nil }\n", ""),
    ("Sill's own displays not asked for every refresh", "        guard sills else { return nil }\n", "        guard !sills else { return nil }\n"),
    ("the Mac's own display at the stream's rate asked for a frame's time", "        if hz < Double(rate) + 0.5 { return 1 }\n        guard sills else { return nil }\n",
     "        guard sills else { return nil }\n        if hz < Double(rate) + 0.5 { return 1 }\n"),
    ("nothing left of the wait at an absurd rate", "min(late, frame / 4)", "late"),
    ("a rate of 0 divides", "let frame = 1 / Double(max(1, rate))", "let frame = 1 / Double(rate)"),
    ("a display that reports 0 Hz taken at its word", "guard let hz, hz > 0, hz < 1000 else { return nil }", "guard let hz, hz >= 0, hz < 1000 else { return nil }"),
    ("nonsense taken for a refresh rate", "guard let hz, hz > 0, hz < 1000 else { return nil }", "guard let hz, hz > 0 else { return nil }"),
    ("an uneven capture runs on as the display changes", "        return (every(rate: rate, displayHz: to, sills: true) ?? 1) > 1\n", "        return false\n"),
    ("one already at its rate started again", "        return (every(rate: rate, displayHz: to, sills: true) ?? 1) > 1\n", "        return every(rate: rate, displayHz: to, sills: true) != nil\n"),
    ("an even one started again", "guard let from = usable(from), every(rate: rate, displayHz: from, sills: true) == nil else { return false }", "guard usable(from) != nil else { return false }"),
    ("one whose display was not known started again", "guard let from = usable(from), every(rate: rate, displayHz: from, sills: true) == nil else { return false }", "guard every(rate: rate, displayHz: from, sills: true) == nil else { return false }"),
    ("a capture that runs on says the old rate", "is at \\(Int(to.rounded())) Hz now", "is at \\(Int(from.rounded())) Hz now"),
    ("it says what one begun now would ask", "captureInterval(rate: rate, displayHz: from, sills: true))", "captureInterval(rate: rate, displayHz: to, sills: true))"),
    ("its line with no change", ", from.rounded() != to.rounded() else { return nil }", " else { return nil }"),
    ("asked by the rate the display is leaving", "every(rate: rate, displayHz: wanted, sills: true) == 1 else { return now }\n        return wanted", "every(rate: rate, displayHz: wanted, sills: true) == 1 else { return now }\n        return now"),
    ("asked by any rate it goes to", ",\n              every(rate: rate, displayHz: wanted, sills: true) == 1 else { return now }", " else { return now }"),
    ("by the coming one though this one's refreshes can be counted", "wanted < hz, every(rate: rate, displayHz: hz, sills: true) == nil,", "wanted < hz,"),
    ("by one it goes up to", "wanted < hz, every(rate", "every(rate"),
    ("the line in tenths of a tenth", "* 10_000).rounded() / 10", "* 1_000).rounded() / 10"),
    ("the line without its display", '" of a \\(Int(hz.rounded())) Hz display"', '""'),
]
only = sys.argv[1:]
caught = 0
for i, (name, old, new) in enumerate(MUTANTS, 1):
    if src.count(old) != 1:
        print(f"M{i:02} BAD      {name}: pattern found {src.count(old)} times"); continue
    d = os.path.join(OUT, f"m{i:02}"); os.makedirs(d, exist_ok=True)
    open(os.path.join(d, "StreamRate.swift"), "w").write(src.replace(old, new))
    b = subprocess.run(["swiftc", "-O", os.path.join(d, "StreamRate.swift"), os.path.join(HERE, "main.swift"), "-o", os.path.join(d, "check")],
                       capture_output=True, text=True)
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
