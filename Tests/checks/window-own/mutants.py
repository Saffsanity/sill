"""Mutants of WindowOwn.swift and WindowPairs.swift (Sources/SillHost), and of WindowSizer.swift, which the check reads as
text: each changes one of them in one place and must make the check (main.swift) fail. A mutant that does not compile is not
counted as caught. usage: mutants.py [O1 P2 …]   (only those, by their first word)"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "window-own")
os.makedirs(OUT, exist_ok=True)
FILES = {"own": os.path.join(ROOT, "Sources/SillHost/WindowOwn.swift"), "pairs": os.path.join(ROOT, "Sources/SillHost/WindowPairs.swift")}
SIZER = os.path.join(ROOT, "Sources/SillHost/WindowSizer.swift")      # read by the check as text, never compiled here
MUTANTS = [
    ("O1 two of a title on the screen taken by it", "own", "guard !title.isEmpty, listed.filter({ $0 == title }).count == 1 else", "guard !title.isEmpty else"),
    ("O2 no title taken as one", "own", "guard !title.isEmpty, listed", "guard listed"),
    ("O3 the first of a title", "own", "return its.count == 1 ? its[0] : nil", "return its.first"),
    ("O4 its own not looked at", "own", "        if let at = own[target] { return at }\n", ""),
    ("O5 one on the move lost", "own", "        if titled.count == 1 { return titled[0] }\n", ""),
    ("O6 one on the move, another's taken", "own", "!its.title.isEmpty && !taken.contains($0) && windows", "!its.title.isEmpty && windows"),
    ("O7 a layer left with none", "own", "windows[$0].frame) != nil }\n        return there.count == 1 ? there[0] : nil\n    }\n\n    /// `its`, a window on no screen",
     "windows[$0].frame) != nil }\n        return there.isEmpty ? there[0] : nil\n    }\n\n    /// `its`, a window on no screen"),
    ("O8 those on the screen not taken out", "own", "let left = windows.indices.filter { !taken.contains($0) }", "let left = Array(windows.indices)"),
    ("O9 a twin on the move taken for it", "own", ", !unsure {", " {"),
    ("O10 its title not asked for, off the screen", "own", "(titled.isEmpty ? left : titled).filter", "left.filter"),
    ("O11 the first that could be it", "own", "        return there.count == 1 ? there[0] : nil\n    }\n}", "        return there.first\n    }\n}"),
    ("O12 a hidden app's by its frame alone", "own", "        if titled.count == 1, !its.title.isEmpty, !unsure { return titled[0] }\n", ""),
    ("P1 a window taken stays for the others", "pairs", "out[i] = free.remove(at: best.at)", "out[i] = free[best.at]"),
    ("P2 any frame", "pairs", "        return off <= tolerance ? off : nil\n", "        return off\n"),
    ("P3 the last of its frame", "pairs", "off < best!.off", "off <= best!.off"),
    ("S1 one in the Dock among the others", "sizer", "if target == nil, isInDock(id) {", "if false {"),
    ("S2 one in the Dock for a window that is not there", "sizer", "(target == nil ? [] : docked)", "docked"),
    ("S3 the title alone for any window", "sizer", "if let target, let at = WindowOwn.byTitle(", "if let at = WindowOwn.byTitle("),
    ("S4 the first of its title again", "sizer", "        axWindow(titled: window.title ?? \"\", id: window.windowID, frame: window.frame, in: app)\n",
     "        axWindow(titled: window.title ?? \"\", id: window.windowID, frame: window.frame, among: [])\n"),
]
if sys.argv[1:]: MUTANTS = [m for m in MUTANTS if m[0].split()[0] in sys.argv[1:]]
caught = 0
for name, key, old, new in MUTANTS:
    src = open(FILES.get(key, SIZER)).read()
    n = src.count(old)
    if n != 1:
        print(f"{name}: NOT APPLIED (pattern found {n} times)"); continue
    paths = []
    for k, f in FILES.items():
        p = os.path.join(OUT, "mutant-" + os.path.basename(f))
        open(p, "w").write(src.replace(old, new) if k == key else open(f).read())
        paths.append(p)
    text = os.path.join(OUT, "mutant-text-WindowSizer.swift")
    open(text, "w").write(src.replace(old, new) if key == "sizer" else open(SIZER).read())
    b = subprocess.run(["swiftc", "-O", *paths, os.path.join(SP, "main.swift"), "-o", os.path.join(OUT, "mutant")], capture_output=True, text=True)
    if b.returncode != 0:
        print(f"{name}: DOES NOT COMPILE\n{b.stderr[:600]}"); continue
    try:
        r = subprocess.run([os.path.join(OUT, "mutant"), text], capture_output=True, text=True, timeout=60)
        code, failed = r.returncode, [l[5:] for l in r.stdout.splitlines() if l.startswith("FAIL")]
    except subprocess.TimeoutExpired:
        code, failed = -9, ["(never ended)"]
    ok = code != 0
    caught += ok
    print(f"{'caught' if ok else 'MISSED'} {name}: {len(failed)} failing, e.g. {[f[:110] for f in failed[:2]]}")
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
