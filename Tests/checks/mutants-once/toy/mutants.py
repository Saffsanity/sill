"""Mutants of Toy.swift, one of each sort: see EXPECTED in ../check.py."""
import os, subprocess, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
SOURCE = open(os.path.join(HERE, "Toy.swift")).read()
MUTANTS = [
    ("a body of one expression", "x * times }", "x + times }"),
    ("a first value", "limit = 10", "limit = 4"),
    ("a value nobody checks", "spare = 3", "spare = 4"),
    ("a default", "times: Int = 2", "times: Int = 5"),
    ("a loop not left", "found = x; break", "found = x"),
    ("two statements for one expression", "{ min(x, limit) }", "{ let y = x; return y }"),
    ("code nobody runs", "{ x + 1 }", "{ x + 2 }"),
    ("an enum's raw value", 'high = "high"', 'high = "top"'),
    ("a signature", "_ most: Int) -> Int? {", "_ least: Int) -> Int? { let most = least + 4"),
    ("no such name", "return sum", "return summ"),
    ("never ends", "i += 1; sum += i", "sum = i"),
]
caught = 0
for name, old, new in MUTANTS:
    if SOURCE.count(old) != 1: sys.exit(f"error: {name}: its pattern is there {SOURCE.count(old)} times")
    with tempfile.TemporaryDirectory() as t:
        path, exe = os.path.join(t, "Toy.swift"), os.path.join(t, "check")
        open(path, "w").write(SOURCE.replace(old, new))
        built = subprocess.run(["swiftc", "-Onone", path, os.path.join(HERE, "main.swift"), "-o", exe], capture_output=True, text=True)
        if built.returncode != 0: print(f"{name}: DOES NOT COMPILE"); continue
        try: r = subprocess.run([exe], capture_output=True, text=True, timeout=5)
        except subprocess.TimeoutExpired: caught += 1; print(f"{name}: caught (timed out)"); continue
        caught += r.returncode != 0
        print(f"{name}: " + (f"caught ({'; '.join(l for l in r.stdout.splitlines() if l.startswith('FAIL'))})" if r.returncode else "SURVIVED"))
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
