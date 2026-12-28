"""Mutants of TrackpadStroke.swift and TrackpadPalmGuard.swift: each changes one place and must make the check fail.
usage: mutants.py ROOT"""
import os, subprocess, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
WT = sys.argv[1]
S, G = "TrackpadStroke.swift", "TrackpadPalmGuard.swift"
SRC = {f: open(os.path.join(WT, "iOSClient", f), encoding="utf-8").read() for f in (S, G)}
MUTANTS = [
    (S, "a second finger keeps the candidate", "            candidate = nil     // a second finger", "            _ = 0     // a second finger"),
    (S, "any finger ends the drag", "guard dragger == id else { return .nothing }", "guard dragger != nil else { return .nothing }"),
    (S, "the gap ignored", "time - lastTap <= dragGap", "time - lastTap <= 9"),
    (S, "a tap never used up", "            lastTap = nil\n", ""),
    (S, "a drag's tap clicks again", "var tapClicks: Bool { !decides }", "var tapClicks: Bool { true }"),
    (S, "a drag for good", "            dragged = false\n", ""),
    (S, "UIKit's tap silenced for good", "            decides = false\n", ""),
    (S, "a second finger keeps UIKit's tap silent", "            decides = false     // UIKit's again", "            // UIKit's again"),
    (S, "a drifting second tap moves the pointer", "static var dragTravel: CGFloat { 8 }", "static var dragTravel: CGFloat { 2 }"),
    (S, "a drag only after a long way", "static var dragTravel: CGFloat { 8 }", "static var dragTravel: CGFloat { 12 }"),
    (S, "pressed while held back", "guard let id = candidate, !holdsBack else", "guard let id = candidate else"),
    (S, "a click past the drag's distance", "if candidate == id, holdsBack, let time {", "if candidate == id, let time {"),
    (S, "a second click counts for no drag", "            lastTap = time\n", ""),
    (S, "a scroll for good", "            hasScrolled = false\n", ""),
    (S, "a scroll right-clicks", "!hasScrolled && ", ""),
    (S, "a drag right-clicks", "!dragged && ", ""),
    (S, "travel forgotten", "farthest = max(farthest, ", "farthest = max(0, "),
    (S, "travel for good", "            farthest = 0\n", ""),
    (G, "rejected mid-drag", "!holdingButton, ", ""),
    (G, "the right edge open", "point.x > bounds.maxX - edgeInset", "false"),
    (G, "the bottom edge open", "point.y > bounds.maxY - edgeInset", "false"),
    (G, "an empty pad rejects", ", !bounds.isEmpty", ""),
]
caught = 0
for file, name, old, new in MUTANTS:
    if SRC[file].count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {SRC[file].count(old)} times)"); continue
    with tempfile.TemporaryDirectory() as t:
        paths = {}
        for f in (S, G):
            paths[f] = os.path.join(t, f)
            open(paths[f], "w", encoding="utf-8").write(SRC[f].replace(old, new, 1) if f == file else SRC[f])
        exe = os.path.join(t, "c")
        b = subprocess.run([os.path.join(HERE, "build.sh"), WT, exe, paths[S], paths[G]], capture_output=True, text=True)
        if not os.path.exists(exe): print(f"{name}: did not compile\n{b.stderr[:400]}"); continue
        r = subprocess.run([exe], capture_output=True, text=True, timeout=300)
        failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
        if r.returncode != 0:
            caught += 1
            print(f"{name}: caught ({failed[0][:110] if failed else f'exit status {r.returncode}'})")
        else:
            print(f"{name}: SURVIVED")
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
