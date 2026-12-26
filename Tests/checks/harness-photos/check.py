"""Scripts/harness-photos/photos.py's rules (README.md). usage: check.py ROOT PHOTOS.PY"""
import contextlib
import glob
import importlib.util
import io
import os
import re
import sys
import tempfile

sys.dont_write_bytecode = True
root = sys.argv[1]
spec = importlib.util.spec_from_file_location("photos", os.path.join(root, sys.argv[2]))
p = importlib.util.module_from_spec(spec)
spec.loader.exec_module(p)
failed = passed = 0


def ok(what, holds, detail=""):
    global failed, passed
    if holds:
        passed += 1
        print(f"ok   {what}")
    else:
        failed += 1
        print(f"FAIL {what}" + (f": {detail}" if detail else ""))


def refusal(act):
    """What `act` says as it stops the run, or None when it goes on."""
    said = io.StringIO()
    try:
        with contextlib.redirect_stderr(said), contextlib.redirect_stdout(io.StringIO()):
            act()
    except SystemExit:
        return said.getvalue()
    except Exception as e:      # stopped, but not by a rule
        return repr(e)
    return None


# The simulators.
RUNTIME = "com.apple.CoreSimulator.SimRuntime.iOS-"
want = {"duo": ("Sill agents Duo", "27-1", None), "ipad-mini": ("Sill agents iPad mini", "27-3", (744, 1133)),
        "ipad-pro": ("Sill agents iPad Pro", "27-3", (834, 1210)), "iphone": ("Sill agents iPhone", "27-3", (402, 874))}
ok("the agents' four simulators: their names, runtimes and screens",
   {k: (v[0], v[2].replace(RUNTIME, ""), p.SCREENS.get(k)) for k, v in p.DEVICES.items()} == want, repr(p.DEVICES))
ok("--device ipad is the iPad Pro", p.ALIASES == {"ipad": "ipad-pro"}, repr(p.ALIASES))


def sim(name, runtime, udid, state="Shutdown"):
    return {"name": name, "runtime": RUNTIME + runtime, "udid": udid, "state": state, "isAvailable": True}


ours = [sim(name, runtime, key) for key, (name, runtime, _) in want.items()]
noahs = sim("Sill duo (Noah)", "27-1", "his")


def picked(key, listed):
    p.devices = lambda: listed
    return p.agent_simulator(key)["udid"]


ok("each device is its own simulator", [picked(k, ours + [noahs]) for k in want] == list(want))
for key in want:
    others = [d for d in ours if d["udid"] != key]
    ok(f"{key}: refused while it is not made", "no simulator named" in (refusal(lambda: picked(key, others)) or ""))
    away = sim(want[key][0], "27-0", "old")
    ok(f"{key}: refused on another runtime", "must be one simulator" in (refusal(lambda: picked(key, others + [away])) or ""))
    ok(f"{key}: refused when there are two", "must be one simulator" in (refusal(lambda: picked(key, ours + [sim(*want[key][:2], "two")])) or ""))
kept = p.DEVICES["duo"]
p.DEVICES["duo"] = ("Sill duo (Noah)", *kept[1:])
ok("a simulator Noah made is refused by its name", "does not start with" in (refusal(lambda: picked("duo", ours + [noahs])) or ""))
p.DEVICES["duo"] = kept
p.devices = lambda: ours + [dict(noahs, state="Booted")]
ok("another booted simulator is seen", [d["udid"] for d in p.others_booted("iphone")] == ["his"])
p.devices = lambda: [dict(d, state="Booted") for d in ours if d["udid"] == "iphone"]
ok("its own booted simulator is no other", p.others_booted("iphone") == [])


# The shared source folder, from one commit to another of the same second.
with tempfile.TemporaryDirectory() as t:
    def tree(name, files):
        for f, text in files.items():
            path = os.path.join(t, name, f)
            os.makedirs(os.path.dirname(path), exist_ok=True)
            open(path, "w").write(text)
            os.utime(path, (1_700_000_000, 1_700_000_000))
        return os.path.join(t, name)
    src = os.path.join(t, "src")
    os.makedirs(src)
    p.lay(tree("one", {"same.swift": "a", "in/other.swift": "one", "gone.swift": "g"}), src)
    for f in ("same.swift", "in/other.swift"):
        os.utime(os.path.join(src, f), (1_700_000_000, 1_700_000_000))
    p.lay(tree("two", {"same.swift": "a", "in/other.swift": "two", "new.swift": "n"}), src)
    date = lambda f: os.path.getmtime(os.path.join(src, f))
    ok("the next commit's tree: its files and no others", sorted(os.path.relpath(os.path.join(d, f), src) for d, _, fs in os.walk(src) for f in fs)
       == ["in/other.swift", "new.swift", "same.swift"] and open(os.path.join(src, "in/other.swift")).read() == "two")
    ok("a changed file has a new date, also between two commits of the same second", date("in/other.swift") > 1_700_000_000)
    ok("an unchanged one keeps its own", date("same.swift") == 1_700_000_000)


# The cases.
def read(text, device):
    with tempfile.NamedTemporaryFile("w", suffix=".cases") as f:
        f.write(text)
        f.flush()
        return p.read_cases(f.name, 4, device)


for what, text, device, word in [
        ("no -SillLayout", "a -SillSettings 1", "iphone", "no -SillLayout"),
        ("an argument that dials", "a -SillLayout device -SillConnect 127.0.0.1:1", "iphone", "would dial"),
        ("a live session", "a -SillLayout device -SillLive 1", "ipad-mini", "would dial"),
        ("a Duo's size on the iPhone", "a -SillLayout 466x678", "iphone", "a Duo size"),
        ("a Duo's size on an iPad", "a -SillLayout 951x669", "ipad-pro", "a Duo size"),
        ("a hinge on an iPad", "a -SillLayout device -SillHinge flat", "ipad-mini", "a Duo size"),
        ("a pose on the iPhone", "a -SillLayout device --pose=book", "iphone", "--pose is the Duo's"),
        ("a fold on the iPhone", "a -SillLayout device --then=1:laptop", "iphone", "--then is the Duo's"),
        ("a turn on an iPad", "a -SillLayout device --then=orient:portrait", "ipad-pro", "--then is the Duo's"),
        ("a name used twice", "a -SillLayout device\na -SillLayout device", "iphone", "share a name"),
        ("no case", "# nothing", "iphone", "no cases")]:
    said = refusal(lambda: read(text, device))
    ok(f"refused: {what}", word in (said or ""), repr(said))
ok("a Duo's size, hinge and pose go on the Duo", refusal(lambda: read("a -SillLayout 951x669 -SillHinge half --pose=book", "duo")) is None)

# Which fake screens are drawn a quarter turn round (LayoutHarness.Fit).
for device, layout, turned in [
        ("ipad-mini", "1133x744", True), ("ipad-mini", "744x1133", False), ("ipad-mini", "device", False), ("ipad-mini", "561x744", False),
        ("ipad-pro", "1210x834", True), ("ipad-pro", "1133x744", True), ("ipad-pro", "600x834", False),
        ("ipad-pro", "1376x1032", True), ("ipad-pro", "1032x1376", False), ("iphone", "874x402", True), ("iphone", "402x874", False),
        ("iphone", "1133x744", True), ("iphone", "744x1133", False), ("duo", "951x669", False)]:
    ok(f"{layout} on {device}: {'turned' if turned else 'upright'}", p.turned(["-SillLayout", layout], device) == turned)

# Every cases file.
source = "".join(open(f, encoding="utf-8").read() for f in glob.glob(os.path.join(root, "iOSClient/*.swift"))
                 + glob.glob(os.path.join(root, "Sources/**/*.swift"), recursive=True))
IOS = {"-AppleTextDirection", "-NSForceRightToLeftWritingDirection", "-UIPreferredContentSizeCategoryName", "-AppleLanguages", "-AppleLocale"}
files = sorted(glob.glob(os.path.join(root, "Scripts/harness-photos/*.cases")))
wrong, unknown = [], set()
for path in files:
    named = re.search(r"--device[ =]([a-z-]+)", open(path, encoding="utf-8").read())
    device = p.ALIASES.get(named.group(1), named.group(1)) if named else "duo"
    cases = []
    said = refusal(lambda: cases.extend(p.read_cases(path, 4, device))) if device in p.DEVICES else f"no device {device}"
    if said:
        wrong.append(said.strip())
    for case in cases:
        unknown |= {f"{os.path.basename(path)}: {w}" for w in case[1]
                    if re.match(r"-[A-Za-z]", w) and w not in IOS and f'"{w[1:]}"' not in source}
ok(f"each of the {len(files)} cases files reads for the device its comment names", files and not wrong, "; ".join(wrong))
ok("every argument in them is one the app reads", not unknown, ", ".join(sorted(unknown)))

print(f"harness-photos: {passed} of {passed + failed} hold")
sys.exit(1 if failed else 0)
