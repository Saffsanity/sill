"""Mutants of WindowsByID.swift (Sources/StreamProtocol): each changes it in one place and must make the check (main.swift)
fail. usage: mutants.py"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "windows-by-id")
os.makedirs(OUT, exist_ok=True)
SRC = os.path.join(ROOT, "Sources/StreamProtocol/WindowsByID.swift")
orig = open(SRC).read()
MUTANTS = [
    ("a window listed twice ends the program", "Dictionary(windows.map { (id($0), $0) }, uniquingKeysWith: { first, _ in first })", "Dictionary(uniqueKeysWithValues: windows.map { (id($0), $0) })"),
    ("the second of the two", "{ first, _ in first }", "{ _, last in last }"),
]
caught = 0
for name, old, new in MUTANTS:
    if orig.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {orig.count(old)} times)"); continue
    src = os.path.join(OUT, "WindowsByID.swift")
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
