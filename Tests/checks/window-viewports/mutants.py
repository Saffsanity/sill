"""Mutants of WindowViewports.swift and of where StreamCoordinator.swift goes by it (read as text by the check): each changes one of
them in one place and must make the check (main.swift) fail. usage: mutants.py"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "window-viewports")
os.makedirs(OUT, exist_ok=True)
A, C = "WindowViewports.swift", "StreamCoordinator.swift"
orig = {f: open(os.path.join(ROOT, "Sources/SillHost", f)).read() for f in (A, C)}
MUTANTS = [
    ("R1 the first that sent one leads", A, "        leads = id\n", "        leads = leads ?? id\n"),
    ("R2 one that sent again keeps its old place", A, "        order.removeAll { $0 == id }\n        order.append(id)\n", "        if !order.contains(id) { order.append(id) }\n"),
    ("R3 one that left stays in the row", A, "        order.removeAll { $0 == id }\n        guard", "        guard"),
    ("R4 any leaving passes it on", A, "        guard leads == id else { return nil }\n", ""),
    ("R5 nobody after it", A, "leads = order.last(where: looks) ?? order.last", "leads = nil"),
    ("R6 the first of those that stay", A, "leads = order.last(where: looks) ?? order.last", "leads = order.first(where: looks) ?? order.first"),
    ("R7 one nobody looks at", A, "leads = order.last(where: looks) ?? order.last", "leads = order.last"),
    ("R8 nobody when none is looked at", A, "leads = order.last(where: looks) ?? order.last", "leads = order.last(where: looks)"),
    ("C1 a viewport not counted", C, "viewport = v; windowViewports.sent(id)", "viewport = v"),
    ("C2 the window kept as it was", C, "                if let next { self.viewport = next }\n", ""),
    ("C3 not sized again", C, "                if let next, let nextID { await self.viewportPassed(from: sizedFor, to: next, of: nextID) }\n", ""),
    ("C4 a text size that left stays on the window", C, "        if TextScale.endsFit(from: before?.scale, to: now.scale), restoreFits(keeping: nil) { await catalog.refreshWindows() }\n", ""),
    ("C5 the last one's leaving remembers", C, "self.windowViewports = WindowViewports(); ", ""),
]
caught = 0
for name, file, old, new in MUTANTS:
    if orig[file].count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {orig[file].count(old)} times)"); continue
    for f, src in orig.items():
        open(os.path.join(OUT, f), "w").write(src.replace(old, new) if f == file else src)
    exe = os.path.join(OUT, "mutant")
    if os.path.exists(exe): os.remove(exe)
    c = subprocess.run(["swiftc", "-O", os.path.join(OUT, A), os.path.join(SP, "main.swift"), "-o", exe], capture_output=True, text=True)
    if c.returncode != 0:
        print(f"{name}: DOES NOT COMPILE: {c.stderr.strip().splitlines()[0] if c.stderr.strip() else ''}"); continue
    try:
        r = subprocess.run([exe, os.path.join(OUT, C)], capture_output=True, text=True, timeout=60)
        failed, ok = [l for l in r.stdout.splitlines() if l.startswith("FAIL")], r.returncode != 0
    except subprocess.TimeoutExpired:
        failed, ok = ["it never ended"], True
    caught += ok
    print(f"{'caught' if ok else 'SURVIVED'} {name}: {failed[0][:140] if failed else ''}")
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
