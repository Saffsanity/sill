"""Mutants of BackgroundStay.swift (iOSClient): each changes it in one place and must make the check (main.swift) fail.
A mutant that does not compile counts as not caught. usage: mutants.py"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "background-stay")
os.makedirs(OUT, exist_ok=True)
orig = open(os.path.join(ROOT, "iOSClient/BackgroundStay.swift")).read()
ASKS = "        switchOn && connected && !runsAnyway && !asked\n"
MUTANTS = [
    ("off by default, as before", "static let defaultOn = true", "static let defaultOn = false"),
    ("the key renamed: every choice lost", '"Sill.keepInBackground"', '"Sill.stayConnected"'),
    ("a choice ignored", "        case let flag as Bool: return flag\n", "        case is Bool: return defaultOn\n"),
    ("off by hand read as never set", "        case let flag as Bool: return flag\n", "        case let flag as Bool: return flag || defaultOn\n"),
    ("a launch argument ignored", "        case let text as String: return NSString(string: text).boolValue\n", ""),
    ("asked with the switch off", ASKS, "        connected && !runsAnyway && !asked\n"),
    ("asked without a session", ASKS, "        switchOn && !runsAnyway && !asked\n"),
    ("asked under Picture in Picture", ASKS, "        switchOn && connected && !asked\n"),
    ("asked twice", ASKS, "        switchOn && connected && !runsAnyway\n"),
    ("how long left out", ", for about 30 seconds at most.", "."),
    ("the picture stopped at once", "static let settle: Double = 3", "static let settle: Double = 0"),
    ("the picture never stopped", "static let settle: Double = 3", "static let settle: Double = 40"),
    ("the cost left out", '            + "This uses some battery, and cellular data when you’re not on Wi‑Fi."\n', ""),
]
caught = 0
for name, old, new in MUTANTS:
    if orig.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {orig.count(old)} times)"); continue
    src, exe = os.path.join(OUT, "BackgroundStay.swift"), os.path.join(OUT, "mutant")
    open(src, "w").write(orig.replace(old, new, 1))
    if os.path.exists(exe): os.remove(exe)
    c = subprocess.run(["swiftc", src, os.path.join(SP, "main.swift"), "-o", exe], capture_output=True, text=True)
    if c.returncode != 0:
        print(f"{name}: did not compile: {c.stderr.strip()[:200]}"); continue
    r = subprocess.run([exe], capture_output=True, text=True, timeout=120)
    if r.returncode != 0: caught += 1
    print(f"{name}: {'caught' if r.returncode != 0 else 'SURVIVED'}")
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
