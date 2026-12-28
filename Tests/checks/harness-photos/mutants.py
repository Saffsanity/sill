"""One-place mutants of Scripts/harness-photos/photos.py: each must make check.py fail. usage: mutants.py ROOT"""
import os
import subprocess
import sys

root = sys.argv[1]
here = os.path.dirname(os.path.abspath(__file__))
source = open(os.path.join(root, "Scripts/harness-photos/photos.py"), encoding="utf-8").read()
copy = os.path.join(root, ".build/checks/harness-photos/photos-mutant.py")
MUTANTS = [
    ("the prefix not asked for", 'if not name.startswith(PREFIX):', 'if False:'),
    ("any runtime taken", 'found = [d for d in found if d["runtime"] == runtime]', 'found = found[:1]'),
    ("the first of two taken", 'if len(found) != 1:', 'if not found:'),
    ("a missing simulator not said", '    if not found:\n        die(f"no simulator named', '    if False:\n        die(f"no simulator named'),
    ("the iPhone on the Duo's runtime", 'SimDeviceType.iPhone-17",\n               "com.apple.CoreSimulator.SimRuntime.iOS-27-3"',
     'SimDeviceType.iPhone-17",\n               "com.apple.CoreSimulator.SimRuntime.iOS-27-1"'),
    ("--device ipad as the mini", '{"ipad": "ipad-pro"}', '{"ipad": "ipad-mini"}'),
    ("its own simulator counted as another", 'd["state"] == "Booted" and d["udid"] != mine', 'd["state"] == "Booted"'),
    ("no other simulator seen", 'd["state"] == "Booted" and d["udid"] != mine', 'False'),
    ("a case without -SillLayout let in", 'if "-SillLayout" not in args:', 'if False:'),
    ("a live session let in", '"-SillLive", "-SillConnect"', '"-SillConnect"'),
    ("a dial let in", '"-SillLive", "-SillConnect"', '"-SillLive"'),
    ("a Duo's size let in", '(layout in DUO_SIZES or "-SillHinge" in args)', '("-SillHinge" in args)'),
    ("a hinge let in", '(layout in DUO_SIZES or "-SillHinge" in args)', '(layout in DUO_SIZES)'),
    ("a name used twice let in", 'if len(set(names)) != len(names):', 'if False:'),
    ("nothing drawn turned", '    if h <= across and w <= down:\n        return True', '    if h <= across and w <= down:\n        return False'),
    ("a screen that fits drawn turned", '    if w <= across and h <= down:\n        return False\n', ''),
    ("a larger screen never turned", 'return min(across / (h + 2), down / (w + 2)) > min(across / (w + 2), down / (h + 2))', 'return False'),
    ("a changed file with its commit's date", '"-rlpgoD", "--checksum"', '"-a", "--checksum"'),
    ("every file dated anew", '"-rlpgoD", "--checksum"', '"-rlpgoD", "--ignore-times"'),
    ("a file of the last commit left there", '"--checksum", "--delete"', '"--checksum"'),
    ("the iPad mini as wide as the Pro", '"ipad-mini": (744, 1133)', '"ipad-mini": (834, 1133)'),
]
caught = 0
for what, old, new in MUTANTS:
    if source.count(old) != 1:
        print(f"{what}: NOT APPLIED (pattern found {source.count(old)} times)")
        continue
    with open(copy, "w", encoding="utf-8") as f:
        f.write(source.replace(old, new))
    r = subprocess.run([sys.executable, os.path.join(here, "check.py"), root, os.path.relpath(copy, root)], capture_output=True, text=True, timeout=120)
    failing = [line for line in r.stdout.splitlines() if line.startswith("FAIL")]
    caught += bool(failing)
    print(f"{what}: {'caught, ' + failing[0][5:] if failing else 'NOT CAUGHT ' + r.stderr[-300:]}")
if os.path.exists(copy):
    os.remove(copy)
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
