"""Mutants of DisplayFacts.swift (Sources/SillHost): each changes it in one place and must make the check (main.swift)
fail. usage: mutants.py"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "display-facts")
os.makedirs(OUT, exist_ok=True)
SRC = os.path.join(ROOT, "Sources/SillHost/DisplayFacts.swift")
orig = open(SRC).read()
MUTANTS = [
    ("W1 a screen gone not said", "                lines.append(\"Displays: “\\(was.name)” (\\(was.mode)) is no longer one of this Mac's, \\(when).\")\n", ""),
    ("W2 one that came not said", "        for now in after where !before.contains(where: { $0.uuid == now.uuid }) {", "        for now in after where false {"),
    ("W3 every one there said", "        for now in after where !before.contains(where: { $0.uuid == now.uuid }) {", "        for now in after {"),
    ("W4 asleep not said", "            if now.asleep, !was.asleep {", "            if false {"),
    ("W5 asleep all along said", "            if now.asleep, !was.asleep {", "            if now.asleep {"),
    ("W6 awake again said as asleep", "            if now.asleep, !was.asleep {", "            if now.asleep != was.asleep {"),
    ("W7 another mode not said", "            if now.mode != was.mode {", "            if false {"),
    ("W8 the mode every time", "            if now.mode != was.mode {", "            if true {"),
    ("W9 the same screen by its name", "after.first(where: { $0.uuid == was.uuid })", "after.first(where: { $0.name == was.name })"),
    ("M1 the scale left out", "\\(scale > 1 ? \" @\\(scale)×\" : \"\")", ""),
    ("M2 the rate left out", "\\(hz > 0 ? \" at \\(hz) Hz\" : \"\")", ""),
    ("M3 a rate of 0 said", "\\(hz > 0 ? \" at \\(hz) Hz\" : \"\")", " at \\(hz) Hz"),
    ("L1 the change the other way", "after Sill's display \\(change.rawValue)\"", "after Sill's display \\(change == .came ? \"went\" : \"came\")\""),
    ("L2 one look", "static let looks: [Double] = [1.5, 6]", "static let looks: [Double] = [1.5]"),
    ("L3 a whole second as a fraction", "seconds == seconds.rounded() ? \"\\(Int(seconds))\" : \"\\(seconds)\"", "\"\\(seconds)\""),
]
caught = 0
for name, old, new in MUTANTS:
    if orig.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {orig.count(old)} times)"); continue
    src = os.path.join(OUT, "DisplayFacts.swift")
    open(src, "w").write(orig.replace(old, new, 1))
    exe = os.path.join(OUT, "mutant")
    if os.path.exists(exe): os.remove(exe)
    c = subprocess.run(["swiftc", "-O", src, os.path.join(SP, "main.swift"), "-o", exe], capture_output=True, text=True)
    if c.returncode != 0:
        print(f"{name}: did not compile: {c.stderr.strip().splitlines()[0] if c.stderr.strip() else ''}"); continue
    try:
        r = subprocess.run([exe], capture_output=True, text=True, timeout=60)
        code, failed = r.returncode, [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
    except subprocess.TimeoutExpired:
        code, failed = -9, ["(never ended)"]
    if code != 0:
        caught += 1
        print(f"{name}: caught ({len(failed)} FAIL lines; first: {failed[0][:150] if failed else 'exit ' + str(code)})")
    else:
        print(f"{name}: SURVIVED")
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
