"""Mutants of PickMeanwhile.swift (Sources/SillHost) and of its use in StreamCoordinator.swift, which the check reads as text:
each changes one of them in one place and must make the check (main.swift) fail. A mutant that does not compile is not counted
as caught. usage: mutants.py [R1 C2 …]   (only those, by their first word)"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "pick-meanwhile")
os.makedirs(OUT, exist_ok=True)
RULE = os.path.join(ROOT, "Sources/SillHost/PickMeanwhile.swift")
HOST = os.path.join(ROOT, "Sources/SillHost/StreamCoordinator.swift")      # read by the check as text, never compiled here
MUTANTS = [
    ("R1 the device's own Desktop waits", "rule", "        if desktop, !asked { return .dropped }\n", ""),
    ("R2 a person's Desktop dropped too", "rule", "if desktop, !asked {", "if desktop {"),
    ("R3 the older pick wins", "rule", "return going ? .clears : .waits", "return .waits"),
    ("R4 thrown away, as before", "rule", "return going ? .clears : .waits", "return going ? .clears : .dropped"),
    ("R5 a window dropped too", "rule", "if desktop, !asked {", "if !asked {"),
    ("C1 not asked", "host", "            if keptMeanwhile(source, why: why) { return }\n", ""),
    ("C2 a restart by the new rule", "host", "guard restartOf == nil, startingAgain == nil, let going", "guard let going"),
    ("C3 one that waits not counted", "host", "            picks += 1\n            pickArrivedWhileSwitching = source;", "            pickArrivedWhileSwitching = source;"),
    ("C4 what waited left", "host", "            pickArrivedWhileSwitching = nil; pickArrivedWhy = nil\n        case .dropped:", "        case .dropped:"),
    ("C5 one in a restart not counted", "host", "            if source != .desktop { picks += 1 }\n", ""),
    ("C6 the brought window's Desktop as the device's own", "host", "keptMeanwhile(.desktop, why: toDesktop, asked: true)", "keptMeanwhile(.desktop, why: toDesktop)"),
    ("C7 brought before the Desktop is there", "host", "pickArrivedWhileSwitching == .desktop || switching || active != .desktop,", "pickArrivedWhileSwitching == .desktop,"),
    ("C8 brought though something else came", "host", "            guard (selecting?.target ?? active) == .desktop else { return }\n", ""),
]
if sys.argv[1:]: MUTANTS = [m for m in MUTANTS if m[0].split()[0] in sys.argv[1:]]
caught = 0
for name, key, old, new in MUTANTS:
    path = RULE if key == "rule" else HOST
    src = open(path).read()
    n = src.count(old)
    if n != 1:
        print(f"{name}: NOT APPLIED (pattern found {n} times)"); continue
    rule, host = os.path.join(OUT, "mutant-PickMeanwhile.swift"), os.path.join(OUT, "mutant-text-StreamCoordinator.swift")
    open(rule, "w").write(src.replace(old, new) if key == "rule" else open(RULE).read())
    open(host, "w").write(src.replace(old, new) if key == "host" else open(HOST).read())
    b = subprocess.run(["swiftc", "-O", rule, os.path.join(SP, "main.swift"), "-o", os.path.join(OUT, "mutant")], capture_output=True, text=True)
    if b.returncode != 0:
        print(f"{name}: DOES NOT COMPILE\n{b.stderr[:600]}"); continue
    try:
        r = subprocess.run([os.path.join(OUT, "mutant"), host], capture_output=True, text=True, timeout=60)
        code, failed = r.returncode, [l[5:] for l in r.stdout.splitlines() if l.startswith("FAIL")]
    except subprocess.TimeoutExpired:
        code, failed = -9, ["(never ended)"]
    ok = code != 0
    caught += ok
    print(f"{'caught' if ok else 'MISSED'} {name}: {len(failed)} failing, e.g. {[f[:110] for f in failed[:2]]}")
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
