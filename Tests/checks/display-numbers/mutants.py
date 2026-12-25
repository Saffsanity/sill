"""Mutants of DisplayNumbers.swift (Sources/SillHost): each changes it in one place and must make the check (main.swift)
fail. usage: mutants.py"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "display-numbers")
os.makedirs(OUT, exist_ok=True)
SRC = os.path.join(ROOT, "Sources/SillHost/DisplayNumbers.swift")
orig = open(SRC).read()
MUTANTS = [
    ("S1 itself counted", "$0.id != mine && $0.number == number", "$0.number == number"),
    ("S2 any other display", "$0.id != mine && $0.number == number", "$0.id != mine"),
    ("S3 never one", "        return online.first { $0.id != mine && $0.number == number && $0.what != .standIn }", "        return nil"),
    ("S4 macOS's stand-in counted", " && $0.what != .standIn }", " }"),
    ("S5 two with no number yet share it", "?.number, number != none else", "?.number else"),
    ("S6 only the Mac's screens counted", " && $0.what != .standIn }", " && $0.what == .screen }"),
    ("M1 two makes at most", "    static let makes = 3\n", "    static let makes = 2\n"),
    ("M2 one more than at most", "{ made < makes }", "{ made <= makes }"),
    ("M3 never made again", "{ made < makes }", "{ false }"),
    ("T1 tried beside the same displays", "{ gaveUpBeside != others }", "{ true }"),
    ("T2 never tried again", "{ gaveUpBeside != others }", "{ gaveUpBeside == nil }"),
    ("Q1 no quiet time", "    static let settles: Double = 2\n", "    static let settles: Double = 0\n"),
    ("L1 the numbers not in order", "online.sorted { ($0.number, $0.id) < ($1.number, $1.id) }", "online.sorted { $0.id > $1.id }"),
    ("L2 Sill's own named as in a sentence", "$0.what == .sills ? \"Sill's\" : $0.words", "$0.words"),
    ("L3 the shared line without the other display", "the number of \\(other.words) (\\(other.number)), and", "a taken number (\\(other.number)), and"),
    ("L4 a line with no display of Sill's there", "        guard online.contains(where: { $0.what == .sills }) else { return nil }\n", ""),
    ("L5 no number read as a number", "$0.number == none ? \"none\" : \"\\($0.number)\"", "\"\\($0.number)\""),
    ("L6 a try too many said", "after \\(made) \\(made == 1 ? \"try\" : \"tries\")", "after \\(makes) tries"),
]
caught = 0
for name, old, new in MUTANTS:
    if orig.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {orig.count(old)} times)"); continue
    src = os.path.join(OUT, "DisplayNumbers.swift")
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
