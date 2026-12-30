"""Mutants of ForwardWait.swift (Sources/SillHost) and of its use in StreamCoordinator.swift, which the check reads as text:
each changes one of them in one place and must make the check (main.swift) fail. A mutant that does not compile is not counted
as caught. usage: mutants.py [R1 C2 …]   (only those, by their first word)"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "forward-wait")
os.makedirs(OUT, exist_ok=True)
RULE = os.path.join(ROOT, "Sources/SillHost/ForwardWait.swift")
HOST = os.path.join(ROOT, "Sources/SillHost/StreamCoordinator.swift")      # read by the check as text, never compiled here
MUTANTS = [
    ("R1 a key waits for a window under it, as before", "rule", "(staged || !pointed || onTop())", "(staged || (pointed && onTop()))"),
    ("R2 a click goes with another window under it", "rule", "(staged || !pointed || onTop())", "(staged || !pointed || true)"),
    ("R3 typed into the app that is in front", "rule", "front && (staged || !pointed || onTop())", "(front || !pointed) && (staged || !pointed || onTop())"),
    ("R4 Sill's own display as the Mac's", "rule", "(staged || !pointed || onTop())", "(!pointed || onTop())"),
    ("R5 the list read for every look", "rule", "front && (staged || !pointed || onTop())", "onTop() && front || front && (staged || !pointed)"),
    ("C1 every input as a click", "host", "pointed: point != nil,", "pointed: true,"),
    ("C2 the app not asked for", "host", "ForwardWait.over(front: active,", "ForwardWait.over(front: true,"),
    ("C3 any app's window under it", "host", "?.pid == pid) { came = true; break }", "?.pid != nil) { came = true; break }"),
]
if sys.argv[1:]: MUTANTS = [m for m in MUTANTS if m[0].split()[0] in sys.argv[1:]]
caught = 0
for name, key, old, new in MUTANTS:
    path = RULE if key == "rule" else HOST
    src = open(path).read()
    n = src.count(old)
    if n != 1:
        print(f"{name}: NOT APPLIED (pattern found {n} times)"); continue
    rule, host = os.path.join(OUT, "mutant-ForwardWait.swift"), os.path.join(OUT, "mutant-text-StreamCoordinator.swift")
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
