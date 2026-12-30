"""Mutants of FinderKeys.swift and of where StreamCoordinator.swift goes by it (read as text by the check): each changes one of
them in one place and must make the check (main.swift) fail. usage: mutants.py"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "finder-keys")
os.makedirs(OUT, exist_ok=True)
A, C = "FinderKeys.swift", "StreamCoordinator.swift"
orig = {f: open(os.path.join(ROOT, "Sources/SillHost", f)).read() for f in (A, C)}
MUTANTS = [
    ("R1 AirDrop's forgotten", A, '["r", "."]', '["."]'),
    ("R2 Hidden Files' forgotten", A, '["r", "."]', '["r"]'),
    ("R3 any letter", A, '["r", "."].contains(character) && ', ""),
    ("R4 a third modifier let through", A, "modifiers & makers == shift | command", "modifiers & (shift | command) == shift | command"),
    ("R5 Caps Lock in the way", A, "modifiers & makers == shift | command", "modifiers == shift | command"),
    ("R6 any device's", A, "o.by == device, ", ""),
    ("R7 for ever", A, "now - o.at < Self.within, ", ""),
    ("R8 a moment longer", A, "now - o.at < Self.within, ", "now - o.at <= Self.within, "),
    ("R9 twice", A, "        opened = nil\n        return true", "        return true"),
    ("R10 another app opened since", A, " else if opened?.by == device { opened = nil }", ""),
    ("R11 another device's app ends it", A, " else if opened?.by == device { opened = nil }", " else { opened = nil }"),
    ("R12 any app opened", A, "if bundleID == Self.finder { opened", "if !bundleID.isEmpty { opened"),
    ("R13 too short for the device", A, "static var within: Double { 3 }", "static var within: Double { 1 }"),
    ("C1 not noted", C, "            finderKeys.opened(req.bundleID, by: ObjectIdentifier(connection), at: CFAbsoluteTimeGetCurrent())\n", ""),
    ("C2 pressed whatever is in front", C, "        guard came else { LostInputs.count(.finderLate, from: device); return }\n", ""),
    ("C3 Finder not asked", C, "            if !came { _ = await MacKeyAway.run { Self.bringForward(pid: finder) } }\n", ""),
    ("C4 on to the app in front as well", C, "                await pressInFinder(event, from: device)\n                return\n", "                await pressInFinder(event, from: device)\n"),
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
        r = subprocess.run([exe, os.path.join(OUT, C), os.path.join(ROOT, "iOSClient/KeyRowKeys.swift")], capture_output=True, text=True, timeout=60)
        failed, ok = [l for l in r.stdout.splitlines() if l.startswith("FAIL")], r.returncode != 0
    except subprocess.TimeoutExpired:
        failed, ok = ["it never ended"], True
    caught += ok
    print(f"{'caught' if ok else 'SURVIVED'} {name}: {failed[0][:140] if failed else ''}")
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
