"""Mutants of LaunchedApp.swift and of where StreamCoordinator.swift goes by it (read as text by the check): each changes one of
them in one place and must make the check (main.swift) fail. usage: mutants.py"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "launched-app")
os.makedirs(OUT, exist_ok=True)
A, C = "LaunchedApp.swift", "StreamCoordinator.swift"
orig = {f: open(os.path.join(ROOT, "Sources/SillHost", f)).read() for f in (A, C)}
MUTANTS = [
    ("R1 no end", A, "now - at >= Self.seconds", "false"),
    ("R2 a moment longer", A, "now - at >= Self.seconds", "now - at > Self.seconds"),
    ("R3 a pick ends nothing", A, "picked >= at && (streams || !desktop)", "false"),
    ("R4 an older pick ends it", A, "picked >= at && (streams || !desktop)", "(streams || !desktop)"),
    ("R5 the device's own ask for the Desktop ends it", A, "picked >= at && (streams || !desktop)", "picked >= at"),
    ("R6 the Desktop never ends it", A, "picked >= at && (streams || !desktop)", "picked >= at && !desktop"),
    ("R7 a window during a change lost", A, "return switching ? .later : .streams", "return .streams"),
    ("R8 not looked at again after a change", A, "heldBack = switching", "heldBack = false"),
    ("R9 the poll always looks", A, "heldBack || over(at: now) }", "true }"),
    ("R10 the poll never sees its end", A, "heldBack || over(at: now) }", "heldBack }"),
    ("R11 taken after its end", A, "        if over(at: now) { return .over }\n", ""),
    ("R12 its end asked after its window", A, "        if over(at: now) { return .over }\n        guard listed else { return .waits }\n",
     "        guard listed else { return .waits }\n        if over(at: now) { return .over }\n"),
    ("C1 a pick ends nothing in the coordinator", C, "        if pendingLaunch?.ends(picked: asked, desktop: source == .desktop, streams: active != .none) == true { pendingLaunch = nil }\n", ""),
    ("C2 the last device's leaving ends nothing", C, "                if count == 0 { self.pendingLaunch = nil } ", "                "),
    ("C3 a kept pick judged as made now", C, "await self.handlePick(pick, why: pickWhy, asked: pickAt)", "await self.handlePick(pick, why: pickWhy)"),
    ("C4 a failed launch ends nothing", C, "            Task { @MainActor in if self?.pendingLaunch?.bundleID == bundleID { self?.pendingLaunch = nil } }\n", ""),
    ("C5 no look at the poll", C, "        if let app = pendingLaunch, app.looksAgain(now: CFAbsoluteTimeGetCurrent()) {", "        if let app = pendingLaunch, false {"),
    ("C6 a change under way not asked", C, "look(listed: w != nil, switching: switching, now:", "look(listed: w != nil, switching: false, now:"),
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
