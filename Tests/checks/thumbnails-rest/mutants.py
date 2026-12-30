"""Mutants of ThumbnailsRest.swift (Sources/SillHost) and of its use in WindowCatalog.swift and StreamCoordinator.swift, which the
check reads as text: each changes one of them in one place and must make the check (main.swift) fail. A mutant that does not
compile is not counted as caught. usage: mutants.py [R1 C2 …]   (only those, by their first word)"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "thumbnails-rest")
os.makedirs(OUT, exist_ok=True)
FILES = {k: os.path.join(ROOT, "Sources/SillHost", f) for k, f in
         (("rule", "ThumbnailsRest.swift"), ("catalog", "WindowCatalog.swift"), ("host", "StreamCoordinator.swift"))}
MUTANTS = [
    ("R1 rests for one that left", "rule", "connected.allSatisfy(lookingAway.contains)", "connected.contains(where: lookingAway.contains)"),
    ("R2 never rests, as before", "rule", "!connected.isEmpty && connected.allSatisfy(lookingAway.contains)", "false"),
    ("R3 rests with no device", "rule", "!connected.isEmpty && ", ""),
    ("R4 rests by a count alone", "rule", "connected.allSatisfy(lookingAway.contains)", "connected.count <= lookingAway.count"),
    ("C1 not asked", "catalog", "        guard !thumbnailsRest() else { return }\n", ""),
    ("C2 the other way round", "catalog", "guard !thumbnailsRest() else", "guard thumbnailsRest() else"),
    ("C3 one back waits for the next pass", "host", "                    self.catalog.thumbnailsLookedAtAgain()\n", ""),
    ("C4 a pass that does nothing", "catalog", "func thumbnailsLookedAtAgain() { lookNow() }", "func thumbnailsLookedAtAgain() {}"),
    ("C5 those with a picture's size alone", "host", "connected: $0.connections.keys, lookingAway: $0.unwatched", "connected: $0.viewports.keys, lookingAway: $0.unwatched"),
]
if sys.argv[1:]: MUTANTS = [m for m in MUTANTS if m[0].split()[0] in sys.argv[1:]]
caught = 0
for name, key, old, new in MUTANTS:
    n = open(FILES[key]).read().count(old)
    if n != 1:
        print(f"{name}: NOT APPLIED (pattern found {n} times)"); continue
    copies = {}
    for k, path in FILES.items():
        text = open(path).read()
        copies[k] = os.path.join(OUT, f"mutant-{k}.swift")
        open(copies[k], "w").write(text.replace(old, new) if k == key else text)
    b = subprocess.run(["swiftc", "-O", copies["rule"], os.path.join(SP, "main.swift"), "-o", os.path.join(OUT, "mutant")], capture_output=True, text=True)
    if b.returncode != 0:
        print(f"{name}: DOES NOT COMPILE\n{b.stderr[:600]}"); continue
    try:
        r = subprocess.run([os.path.join(OUT, "mutant"), copies["catalog"], copies["host"]], capture_output=True, text=True, timeout=60)
        code, failed = r.returncode, [l[5:] for l in r.stdout.splitlines() if l.startswith("FAIL")]
    except subprocess.TimeoutExpired:
        code, failed = -9, ["(never ended)"]
    ok = code != 0
    caught += ok
    print(f"{'caught' if ok else 'MISSED'} {name}: {len(failed)} failing, e.g. {[f[:110] for f in failed[:2]]}")
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
