"""Mutants of StagePlacementWait.swift (Sources/SillHost, PR #497): each changes it in one place, is compiled with the
check (main.swift) and must make it fail (a precondition stops it). A mutant that does not compile is not counted as
caught. usage: mutants.py"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "stage-placement")
os.makedirs(OUT, exist_ok=True)
SRC = os.path.join(ROOT, "Sources/SillHost/StagePlacementWait.swift")
orig = open(SRC).read()
MUTANTS = [
    # The wait for the window server (`wait`)
    ("W1 the size AX took ignored", "        let taken = axSize.flatMap { size in\n            before.map { !sameSize(size, $0.size) } == true ? size : nil\n        }\n",
     "        let taken: CGSize? = nil\n"),
    ("W2 half a second for an AX-accepted size too", ".milliseconds(taken == nil ? 500 : 1000)", ".milliseconds(500)"),
    ("W3 the old size counted while the new one is pending",
     "let pending = taken != nil && before.map { sameSize(live.size, $0.size) } == true", "let pending = false"),
    ("W4 AX's size accepted only at the target's origin", "taken.map({ sameSize(live.size, $0) }) == true",
     "taken.map({ close(live, CGRect(origin: target.origin, size: $0)) }) == true"),
    ("W5 a refit's stillness without its 160 ms", "!refitting || sampledAt - stableSince >= .milliseconds(160)", "true"),
    ("W6 a window gone from the list waited for", "                if same >= 3 { return (nil, false) }\n", ""),
    ("W7 stillness after one read", "if !pending, same >= 3,", "if !pending, same >= 1,"),
    ("W8 the target's size alone settles a first placement",
     "(refitting && sameSize(live.size, target.size)) ||", "sameSize(live.size, target.size) ||"),
    # The move onto the stage (`cross`)
    ("C1 one try at the move", "for _ in 0..<2 where !inside(live) {", "for _ in 0..<1 where !inside(live) {"),
    ("C2 ten reads a try", "            for sample in 0...25 {", "            for sample in 0...10 {"),
    ("C3 a window already on the stage moved again", "for _ in 0..<2 where !inside(live) {", "for _ in 0..<2 {"),
    # The hold on a window's choice (`StageSelectionHold`)
    ("H1 the owner ignored", "self.window == window && self.owner == owner", "self.window == window"),
    ("H2 a restored window held off the stage", "        if case .moveRefused = reason { return true }\n        return false\n",
     "        return true\n"),
    ("H3 a restored window never fitted again", "case .restored(let fit): return fit.map { StagePlacementWait.sameSize($0, size) } == true",
     "case .restored: return true"),
    ("H4 a refused move never fitted", "        case .moveRefused: return false\n        case .restored(let fit)",
     "        case .moveRefused: return true\n        case .restored(let fit)"),
    ("H5 a fit ends a refused move's hold", "var endsWithFit: Bool { !blocksStaging }", "var endsWithFit: Bool { true }"),
    ("H6 a fit never ends a restored window's hold", "var endsWithFit: Bool { !blocksStaging }", "var endsWithFit: Bool { false }"),
]
caught = 0
for name, old, new in MUTANTS:
    if orig.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {orig.count(old)} times)"); continue
    path = os.path.join(OUT, "StagePlacementWait.swift")
    exe = os.path.join(OUT, "mutant")
    if os.path.exists(exe): os.remove(exe)
    open(path, "w").write(orig.replace(old, new, 1))
    b = subprocess.run(["swiftc", "-O", path, os.path.join(SP, "main.swift"), "-o", exe], capture_output=True, text=True)
    if b.returncode != 0:
        print(f"{name}: did not compile: {b.stderr.strip().splitlines()[0] if b.stderr.strip() else ''}"); continue
    try:
        r = subprocess.run([exe], capture_output=True, text=True, timeout=120)
        code = r.returncode
        why = (r.stderr.strip().splitlines() or [f"exit {code}"])[-1][:120]
    except subprocess.TimeoutExpired:
        code, why = -1, "ran past 120 s"
    if code != 0:
        caught += 1
        print(f"{name}: caught ({why})")
    else:
        print(f"{name}: NOT CAUGHT")
if os.path.exists(os.path.join(OUT, "StagePlacementWait.swift")): os.remove(os.path.join(OUT, "StagePlacementWait.swift"))
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
