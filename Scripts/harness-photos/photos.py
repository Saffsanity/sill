#!/usr/bin/env python3
"""Harness photos on the agents' own simulators: the iOS app's DEBUG layout harness (-SillLayout and
the mock's arguments, ContentView's contract) photographed for a list of cases, for one commit and,
if asked, a baseline commit, compared pixel by pixel. For agents and Noah: four shared simulators
instead of a new one per agent, one build per commit, one simulator booted at a time.

    Scripts/agent-simulators.sh create            once: the four of DEVICES below, whichever is missing,
                                                  left shut down
    Scripts/agent-simulators.sh list              them, their state and their size on disk
    Scripts/harness-photos.sh CASES [options]     photograph each case of the CASES file
    Scripts/harness-photos.sh --sweep [NAME]      the app's screens on every device, what changed and what looks
                                                  wrong, from one list in the repository (sweep.py; --sweep --help)

Options of harness-photos.sh:
    --commit REV      the commit to photograph (default HEAD). Its committed tree is built, never the
                      working tree's changes: commit them first (a WIP commit will do)
    --baseline REV    also photograph REV with the same cases and compare each pair pixel by pixel
    --device KEY      the agents' simulator to use (larger fake screens are drawn scaled down there):
                        duo        "Sill agents Duo", iPhone Duo, iOS 27.1 (the default): every pose of the Duo
                        ipad-mini  "Sill agents iPad mini", iPad mini (A17 Pro), iOS 27.3, 744x1133: Noah's iPad
                        ipad-pro   "Sill agents iPad Pro", iPad Pro 11-inch (M5), iOS 27.3, 834x1210: a larger iPad
                                   (`ipad` means this one: the 13-inch on iOS 27.0 went with that runtime)
                        iphone     "Sill agents iPhone", iPhone 17, iOS 27.3, 402x874: an ordinary iPhone
                      A case at one of the Duo's sizes, or with -SillHinge, runs on the Duo only (Noah,
                      2026-10-27: every Duo photo on iOS 27.1)
    --repo DIR        the repository (default the one the current folder is in: an agent can run
                      this script from another checkout against its own branch)
    --sheet           contact sheets too, in --out: contact-1.png, contact-2.png, ... with twelve photos each,
                      in the cases' order, each under its name (contactsheet.swift)
    --out DIR         photos, differences and report.txt (default <repo>/.build/harness-photos/<run>)
    --wait S          seconds from a launch to its photo (default 4; a case can say its own)
    --tolerance N     a channel difference up to N counts as the same (default 0: exact)

A CASES file has one photo a line: a name, then the app's launch arguments, as a shell would split
them; `--wait=S` among them sets that photo's wait, `--pose=NAME` the Duo's pose (Tests/duorig's:
flat-portrait by default, so the inner display shows the app at 669x951 points; closed-upright and
closed-side photograph the cover, closed-side-hinge-up the cover on its other side, the hinge at the top),
`--then=STEP[,STEP...]` what is done to the Duo after that with the app running, each step a pose or orient:O or hinge:DEG
(Tests/duorig's), three seconds apart, the photo after the last, and `--appearance=light|dark` the simulator's appearance for that
photo and the ones after it (`simctl ui appearance`; the one it had is put back at the end), none passed
on; `--then=S:WHAT`, as many as a sequence takes and in their order, what happens to the Duo while that launch goes on:
S seconds after the step before, a pose (`--then=5:laptop`, Tests/duorig's, which settles for 3 s), a hinge angle
(`--then=1:hinge=179`, 174 as an app reads it), `do=keyboard|fullscreen|swipe`, what a finger would do on the mock's
stream screen (HarnessDo: a notification inside the simulator, no touch), or `photo`, a photo between (NAME.1.png,
NAME.2.png, ...; not compared), the case's own photo `--wait` seconds after the last step, with `-SillLayout device` so that the app sees the hinge and
the turns; `--log` the app's console beside the photo (NAME.log);
`--battery=20[,charging|charged|discharging]` the battery iOS draws in its status bar;
`--cpu=S`, after the photo, the app's CPU time over the next S seconds as a share of one core (`ps`'s
cumulative time of the app's process, read twice: Stats for Nerds' overlay against the switch off, docs/stats-plan.md),
a line "NAME: CPU P% of a core over S s" in the output; `#` starts a comment. With a case that has
-SillHardwareKeyboard 0 the simulator is first told that it has no hardware keyboard, so its software keyboard shows.
Scripts/harness-photos/example.cases has some.

    duo-landscape-drawer  -SillLayout 951x669 -SillHinge flat -SillDrawer 1
    duo-bent-and-back     -SillLayout device --then=2:do=fullscreen --then=1:laptop --then=1:flat-portrait --then=1:do=swipe --log

The rules it keeps itself (and refuses to run otherwise):
- It runs inside the heavy lock: through ~/Downloads/sill-handoff/tools/heavy.sh (SILL_HEAVY to name
  another) unless a process above it already holds that lock; without heavy.sh it says so and goes on.
- Only the agents' simulators: a name that does not start with "Sill agents " is refused, and so is
  one on another runtime than its own (the Duo iOS 27.1, the iPads and the iPhone iOS 27.3).
- Never beside another simulator: it refuses while any simulator but its own is booted, and shuts
  its own down when it ends, whatever happens.
- It never taps or types: launch arguments and `simctl io screenshot` only. Every case must have
  -SillLayout (the mock harness) and none of the arguments that dial a host or send input (-SillLive,
  -SillConnect, -SillInputScript, ...), so no photo ever reaches a Mac: Scripts/encoder-check/no-
  device.sh is not needed (no host, no encoder; a screenshot is a still picture, never a recording).
- Disk: it refuses to build, to boot a simulator for the first time, or to create one while `df -g /`
  shows less than 25 GB free (SILL_DISK_FLOOR_GB=N for the day's floor, as DISK-FLOOR.txt gives it).
- On the iPads and the iPhone, which stay upright, a screen on its side is drawn a quarter turn round; its
  photo is turned back, so every photo there reads upright. `-SillLayout device` is that simulator's own
  screen upright, with the status bar, safe area and home indicator iOS gives it.
- A photo of one colour is a photo of a display the app was not on (or had not drawn): the report says
  BLANK and the run fails, so an empty comparison never passes as "identical".

Where things are: ~/Library/Caches/SillAgents/ (SILL_AGENTS_CACHE): apps/<commit>-<Xcode build>/Sill.app,
the builds kept (the newest 8), DerivedData (one, shared by every build), src (the tree being built)
and bin/ (pixeldiff, contactsheet). The photos and report go to --out.
"""
import json
import os
import re
import shlex
import shutil
import subprocess
import sys
import tempfile
import time

PREFIX = "Sill agents "
# Each by what `--device` calls it: its name, its device type and its one runtime. The Duo stays on iOS 27.1 (Noah,
# 2026-10-27), whose runtimes take only the Duo; the others are on iOS 27.3 since 2026-12-24. What each is for is above.
DEVICES = {
    "duo": ("Sill agents Duo", "com.apple.CoreSimulator.SimDeviceType.iPhone-Duo",
            "com.apple.CoreSimulator.SimRuntime.iOS-27-1"),
    "ipad-mini": ("Sill agents iPad mini", "com.apple.CoreSimulator.SimDeviceType.iPad-mini-A17-Pro",
                  "com.apple.CoreSimulator.SimRuntime.iOS-27-3"),
    "ipad-pro": ("Sill agents iPad Pro", "com.apple.CoreSimulator.SimDeviceType.iPad-Pro-11-inch-M5-12GB",
                 "com.apple.CoreSimulator.SimRuntime.iOS-27-3"),
    "iphone": ("Sill agents iPhone", "com.apple.CoreSimulator.SimDeviceType.iPhone-17",
               "com.apple.CoreSimulator.SimRuntime.iOS-27-3"),
}
# The cases files written for the 13-inch iPad say --device ipad.
ALIASES = {"ipad": "ipad-pro"}
# Their screens upright, in points: which fake screens the harness draws a quarter turn round there (LayoutHarness.Fit).
SCREENS = {"ipad-mini": (744, 1133), "ipad-pro": (834, 1210), "iphone": (402, 874)}
DUO_SIZES = {"951x669", "669x951", "466x678", "678x466"}
# The Duo's poses (Tests/duorig) and the display each shows: the cover is "primary", the inner "primary-1".
DUO_POSES = {"closed-upright": "primary", "closed-side": "primary", "closed-side-hinge-up": "primary", "flat-portrait": "primary-1",
             "flat-landscape": "primary-1", "laptop": "primary-1", "book": "primary-1"}
DUO_DEFAULT_POSE = "flat-portrait"
HARNESS_DOES = {"keyboard", "fullscreen", "swipe"}         # HarnessDo's (iOSClient/HarnessDevice.swift)
DUO_STEP = re.compile(r"orient:(portrait|pud|landscape-left|landscape-right|faceup|facedown)|hinge:(\d{1,2}|1[0-7]\d|180)")
BUNDLE = "me.saffer.sill"
# The disk floor: 25 GB unless SILL_DISK_FLOOR_GB says the day's (the orchestrator's DISK-FLOOR.txt, which Noah sets).
FLOOR_GB = int(os.environ.get("SILL_DISK_FLOOR_GB", "25"))
FIRST_BOOT_GB = 3          # a simulator's first boot writes about 2.4 GB of its own
KEEP_BUILDS = 8
CACHE = os.path.expanduser(os.environ.get("SILL_AGENTS_CACHE", "~/Library/Caches/SillAgents"))
HEAVY = os.path.expanduser(os.environ.get("SILL_HEAVY", "~/Downloads/sill-handoff/tools/heavy.sh"))
HERE = os.path.dirname(os.path.abspath(__file__))
TOOL_ROOT = os.path.dirname(os.path.dirname(HERE))      # the repository this script is in (Tests/duorig)
# Arguments that make the app dial a host, pair, or send input: never in a harness photo.
NETWORK_ARGS = {
    "-SillLive", "-SillConnect", "-SillInputScript", "-SillInputTest", "-SillPairURL", "-SillPairCode",
    "-SillPairAddress", "-SillDialSaved", "-SillTapRow", "-SillHomeLink", "-SillHomeCode",
    "-SillOverlayCode", "-SillMoveTest", "-SillWiredTest", "-SillPathTest", "-SillServiceType",
    "-SillSettingsScript", "-SillMoveHomeTest", "-SillCableTest", "-SillHomeDoor",
}


def say(msg):
    print(f"harness-photos: {msg}", flush=True)


def die(msg, code=1):
    print(f"harness-photos: {msg}", file=sys.stderr, flush=True)
    sys.exit(code)


def run(cmd, check=True, **kw):
    r = subprocess.run(cmd, capture_output=True, text=True, **kw)
    if check and r.returncode != 0:
        die(f"{' '.join(shlex.quote(c) for c in cmd)} failed ({r.returncode}): {(r.stderr or r.stdout).strip()[:600]}")
    return r


def free_gb():
    out = run(["df", "-g", "/"]).stdout.split("\n")[1].split()
    return int(out[3])


def need_disk(what, extra=0):
    gb = free_gb()
    if gb < FLOOR_GB + extra:
        die(f"refused: {gb} GB free on /, under the {FLOOR_GB} GB floor{f' + {extra} GB' if extra else ''} "
            f"for {what}. Clean your own build products first (rm -rf {CACHE}/DerivedData is this tool's).")
    return gb


# ------------------------------------------------------------------------------------- the lock

def lock_held_above():
    """Whether a process above this one holds heavy.sh's lock (an agent ran us under heavy.sh)."""
    lock = os.path.join(os.path.dirname(HEAVY), ".heavy.lock.d")
    try:
        holder = int(open(os.path.join(lock, "pid")).read().strip())
    except (OSError, ValueError):
        return False
    pid = os.getpid()
    for _ in range(64):
        if pid == holder:
            return True
        r = subprocess.run(["ps", "-o", "ppid=", "-p", str(pid)], capture_output=True, text=True)
        try:
            pid = int(r.stdout.strip())
        except ValueError:
            return False
        if pid <= 1:
            return False
    return False


def in_heavy_lock(argv, label):
    """Re-runs this command under heavy.sh unless the lock is held above us already."""
    if os.environ.get("SILL_HARNESS_PHOTOS_LOCKED") == "1" or lock_held_above():
        return
    if not os.path.exists(HEAVY):
        say(f"no {HEAVY}: running without the heavy lock (one heavy job at a time is the rule on Noah's Mac)")
        return
    env = dict(os.environ, SILL_HARNESS_PHOTOS_LOCKED="1")
    os.execve("/bin/zsh", ["/bin/zsh", HEAVY, label, "--", sys.executable, *argv], env)


# ---------------------------------------------------------------------------------- simulators

def devices():
    data = json.loads(run(["xcrun", "simctl", "list", "devices", "-j"]).stdout)
    out = []
    for runtime, devs in data["devices"].items():
        for d in devs:
            out.append(dict(d, runtime=runtime))
    return out


def agent_simulator(key):
    name, _, runtime = DEVICES[key]
    if not name.startswith(PREFIX):
        die(f"refused: {name} does not start with \"{PREFIX}\"")
    found = [d for d in devices() if d["name"] == name]
    if not found:
        die(f"no simulator named \"{name}\": run Scripts/agent-simulators.sh create (once)")
    found = [d for d in found if d["runtime"] == runtime]
    if len(found) != 1:
        die(f"refused: \"{name}\" must be one simulator on {runtime.rsplit('.', 1)[-1]}; found {len(found)} there")
    if not found[0].get("isAvailable", True):
        die(f"\"{name}\" is not available: {found[0].get('availabilityError', '')}")
    return found[0]


def size_of(path):
    r = subprocess.run(["du", "-sk", path], capture_output=True, text=True)
    try:
        return int(r.stdout.split()[0]) * 1024
    except (ValueError, IndexError):
        return 0


def simulators(argv):
    cmd = argv[0] if argv else "list"
    if cmd == "create":
        made = []
        for key, (name, devtype, runtime) in DEVICES.items():
            if [d for d in devices() if d["name"] == name and d["runtime"] == runtime]:
                say(f"{name}: there already, kept")
                continue
            need_disk(f"creating {name}")
            udid = run(["xcrun", "simctl", "create", name, devtype, runtime]).stdout.strip()
            made.append(name)
            say(f"{name}: created, {udid}, {runtime.rsplit('.', 1)[-1]}, shut down (about 20 MB until its "
                "first boot, about 2.4 GB after)")
        return 0
    if cmd == "list":
        for key, (name, _, _) in DEVICES.items():
            found = [d for d in devices() if d["name"] == name]
            if not found:
                print(f"{name:22} not created (Scripts/agent-simulators.sh create)")
            for d in found:
                path = d.get("dataPath", "")
                size = size_of(os.path.dirname(path)) if path else 0
                print(f"{name:22} {d['udid']}  {d['state']:9} {d['runtime'].rsplit('.', 1)[-1]:10} "
                      f"{size / 1e9:.2f} GB")
        builds = os.path.join(CACHE, "apps")
        if os.path.isdir(builds):
            print(f"builds: {len(os.listdir(builds))} in {builds}, {size_of(builds) / 1e9:.2f} GB; "
                  f"DerivedData {size_of(os.path.join(CACHE, 'DerivedData')) / 1e9:.2f} GB")
        return 0
    if cmd == "create-sweep":
        # The sweep's devices that have no simulator of their own yet (sweep.devices' own=). About 2.4 GB each once booted:
        # on Noah's word alone, as every simulator on this Mac is.
        if "--noah-said-yes" not in argv:
            die("refused: a new simulator is Noah's to allow. With his yes: Scripts/agent-simulators.sh create-sweep --noah-said-yes", 2)
        sys.path.insert(0, HERE)
        import sweep_plan
        wanted = [d for d in sweep_plan.read_devices(open(os.path.join(HERE, "sweep.devices")).read(), list(DEVICES)).values() if d["own"]]
        missing = [d for d in wanted if not [s for s in devices() if s["name"] == d["own"]]]
        need_disk(f"{len(missing)} simulators", FIRST_BOOT_GB * len(missing))
        for d in missing:
            udid = run(["xcrun", "simctl", "create", d["own"], f"com.apple.CoreSimulator.SimDeviceType.{d['type']}",
                        f"com.apple.CoreSimulator.SimRuntime.{d['runtime']}"]).stdout.strip()
            say(f"{d['own']}: created, {udid}, {d['runtime']}, shut down")
        return 0
    die("usage: Scripts/agent-simulators.sh create|list|create-sweep", 2)


def others_booted(mine):
    return [d for d in devices() if d["state"] == "Booted" and d["udid"] != mine]


# ------------------------------------------------------------------------------------ the build

def xcode_build_version():
    out = run(["xcodebuild", "-version"]).stdout.split()
    return out[-1] if out else "unknown"


def resolve(repo, rev):
    return run(["git", "-C", repo, "rev-parse", "--verify", f"{rev}^{{commit}}"]).stdout.strip()


def lay(tree, src):
    """Makes the shared source folder this commit's tree. Only a file whose bytes changed gets a new date, and that is now:
    with its commit's own (rsync's -a), two commits of the same second gave every file the date it had, Xcode saw nothing to
    build, and the app of the one was photographed as the other's (2026-12-26)."""
    run(["rsync", "-rlpgoD", "--checksum", "--delete", f"{tree}/", f"{src}/"])


def build(repo, sha, xcode):
    """The app at a commit, from the cache or built from that commit's tree (never the working tree's)."""
    apps = os.path.join(CACHE, "apps")
    key = f"{sha[:12]}-{xcode}"
    app = os.path.join(apps, key, "Sill.app")
    if os.path.exists(os.path.join(apps, key, "done")):
        os.utime(os.path.join(apps, key))
        say(f"{sha[:12]}: built before ({app})")
        return app
    need_disk(f"building {sha[:12]}")
    src = os.path.join(CACHE, "src")
    os.makedirs(src, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=CACHE) as t:
        archive = subprocess.run(["git", "-C", repo, "archive", sha], capture_output=True)
        if archive.returncode != 0:
            die(f"git archive {sha[:12]} failed: {archive.stderr.decode()[:300]}")
        subprocess.run(["tar", "-x", "-C", t], input=archive.stdout, check=True)
        lay(t, src)
    log = os.path.join(CACHE, "logs", f"build-{key}.log")
    os.makedirs(os.path.dirname(log), exist_ok=True)
    say(f"{sha[:12]}: building the app for the simulator (Debug, arm64, Xcode {xcode}); log {log}")
    started = time.time()
    with open(log, "w") as f:
        r = subprocess.run(["xcodebuild", "-project", os.path.join(src, "iOSClient/Sill.xcodeproj"),
                            "-scheme", "Sill", "-configuration", "Debug",
                            "-destination", "generic/platform=iOS Simulator",
                            "-derivedDataPath", os.path.join(CACHE, "DerivedData"),
                            "ARCHS=arm64", "CODE_SIGN_IDENTITY=-", "build"], stdout=f, stderr=subprocess.STDOUT)
    if r.returncode != 0:
        die(f"{sha[:12]}: the build failed; the end of {log}:\n" +
            "".join(open(log, errors="replace").readlines()[-25:]))
    product = os.path.join(CACHE, "DerivedData/Build/Products/Debug-iphonesimulator/Sill.app")
    staging = os.path.join(apps, key + ".tmp")
    shutil.rmtree(staging, ignore_errors=True)
    os.makedirs(staging)
    run(["ditto", product, os.path.join(staging, "Sill.app")])
    open(os.path.join(staging, "done"), "w").write(f"{sha}\n{xcode}\n{time.ctime()}\n")
    shutil.rmtree(os.path.join(apps, key), ignore_errors=True)
    os.rename(staging, os.path.join(apps, key))
    say(f"{sha[:12]}: built in {time.time() - started:.0f} s")
    kept = sorted((os.path.getmtime(os.path.join(apps, k)), k) for k in os.listdir(apps) if not k.endswith(".tmp"))
    for _, old in kept[:-KEEP_BUILDS]:
        shutil.rmtree(os.path.join(apps, old), ignore_errors=True)
    return app


# ------------------------------------------------------------------------------------ the cases

def read_cases(path, default_wait, device):
    cases = []
    for n, line in enumerate(open(path), 1):
        words = shlex.split(line, comments=True)
        if not words:
            continue
        name, args, wait, pose, look, cpu, battery = words[0], [], default_wait, None, None, None, None
        steps, log = [], False
        for w in words[1:]:
            if w.startswith("--wait="):
                wait = float(w.split("=", 1)[1])
            elif w.startswith("--cpu="):
                cpu = float(w.split("=", 1)[1])
                if not 1 <= cpu <= 120:
                    die(f"{path}:{n}: {name}: --cpu is 1 to 120 seconds")
            elif w.startswith("--battery="):
                level, _, state = w.split("=", 1)[1].partition(",")
                battery = (level, state or "discharging")
                if not level.isdigit() or not 0 <= int(level) <= 100 or battery[1] not in ("charging", "charged", "discharging"):
                    die(f"{path}:{n}: {name}: --battery is 0 to 100, then ,charging or ,charged or ,discharging")
            elif w.startswith("--appearance="):
                look = w.split("=", 1)[1]
                if look not in ("light", "dark"):
                    die(f"{path}:{n}: {name}: --appearance is light or dark, not {look!r}")
            elif w.startswith("--then=") and not re.match(r"--then=[\d.]+:", w):
                # The short form: poses, orient:O and hinge:DEG with commas, one after the other, the first 2 s in.
                then = w.split("=", 1)[1].split(",")
                bad = [t for t in then if t not in DUO_POSES and not DUO_STEP.fullmatch(t)]
                if bad or device != "duo":
                    die(f"{path}:{n}: {name}: --then is the Duo's, of poses, orient:O and hinge:DEG, not {bad}")
                steps += [(0 if i else 2, "step:" + t) for i, t in enumerate(then)]
            elif w.startswith("--then="):
                after, _, what = w.split("=", 1)[1].partition(":")
                try:
                    after = float(after)
                except ValueError:
                    after = -1
                angle = what[len("hinge="):] if what.startswith("hinge=") else None
                does = what[len("do="):] if what.startswith("do=") else None
                if not 0 <= after <= 60 or not (what in DUO_POSES or what == "photo" or does in HARNESS_DOES
                                               or (angle is not None and angle.isdigit() and int(angle) <= 180)):
                    die(f"{path}:{n}: {name}: --then is SECONDS: and a pose, hinge=DEGREES, photo or "
                        f"do={'|'.join(sorted(HARNESS_DOES))}, not {w!r}")
                if device != "duo":
                    die(f"{path}:{n}: {name}: --then is the Duo's")
                steps.append((after, what))
            elif w in ("--log", "--log=1"):
                log = True
            elif w.startswith("--pose="):
                pose = w.split("=", 1)[1]
                if pose not in DUO_POSES:
                    die(f"{path}:{n}: {name}: no pose {pose!r} (one of {', '.join(DUO_POSES)})")
                if device != "duo":
                    die(f"{path}:{n}: {name}: --pose is the Duo's")
            else:
                args.append(w)
        if not all(c.isalnum() or c in "-_." for c in name):
            die(f"{path}:{n}: a case's name is letters, digits, - _ and . only: {name!r}")
        if "-SillLayout" not in args:
            die(f"{path}:{n}: {name}: refused: no -SillLayout, so the normal app would start, browse and "
                "could dial a Mac. Every harness photo has -SillLayout WxH")
        bad = [a for a in args if a in NETWORK_ARGS]
        if bad:
            die(f"{path}:{n}: {name}: refused: {' '.join(bad)} would dial a host, pair or send input; a "
                "harness photo never does")
        layout = args[args.index("-SillLayout") + 1].lower() if args.index("-SillLayout") + 1 < len(args) else ""
        if device != "duo" and (layout in DUO_SIZES or "-SillHinge" in args):
            die(f"{path}:{n}: {name}: refused on {DEVICES[device][0]}: a Duo size or -SillHinge is photographed "
                "on the Duo, iOS 27.1, only (Noah, 2026-10-27): --device duo")
        if log and cpu:
            die(f"{path}:{n}: {name}: --cpu and --log are not for one case (the console holds the launch)")
        cases.append((name, args, wait, pose or (DUO_DEFAULT_POSE if device == "duo" else None), look, cpu, battery, steps, log))
    if not cases:
        die(f"{path}: no cases")
    names = [c[0] for c in cases]
    if len(set(names)) != len(names):
        die(f"{path}: two cases share a name")
    return cases


# ---------------------------------------------------------------------------------- the photos

def turned(args, device):
    """Whether the harness draws this case's screen a quarter turn round on that device, as LayoutHarness.Fit does. The
    Duo is turned itself, by its pose: never there."""
    m = re.fullmatch(r"(\d+)x(\d+)", args[args.index("-SillLayout") + 1].lower())
    if device not in SCREENS or not m:
        return False
    (w, h), (across, down) = map(int, m.groups()), SCREENS[device]
    if w <= across and h <= down:
        return False
    if h <= across and w <= down:
        return True
    return min(across / (h + 2), down / (w + 2)) > min(across / (w + 2), down / (h + 2))


def rig(udid, *command):
    tool = os.path.join(TOOL_ROOT, "Tests/duorig/run.sh")
    if not os.path.exists(tool):
        die(f"no {tool}: the Duo's poses need Tests/duorig")
    run([tool, udid, *command], timeout=120)


def set_pose(udid, pose):
    """The Duo folded or opened with Tests/duorig (the tool's own copy), which waits for it to settle."""
    rig(udid, "pose", pose)


def shoot(udid, path, pose):
    """A photo of the display that pose shows."""
    display = ["--display=" + DUO_POSES[pose]] if pose else []
    run(["xcrun", "simctl", "io", udid, "screenshot", "--type=png", *display, path])


STATUS_BATTERY = ("100", "charged")


def status_bar(udid, battery):
    """The simulator's status bar: 9:41, Wi-Fi, and iOS's battery at (level, state)."""
    run(["xcrun", "simctl", "status_bar", udid, "override", "--time", "9:41", "--batteryState",
         battery[1], "--batteryLevel", battery[0], "--wifiBars", "3"], check=False)


def do_step(udid, step, pose):
    """One step of --then's short form, and a pose that shows the display it leaves lit: the cover when closed (duorig's
    hinge 0), else the inner."""
    if step in DUO_POSES:
        set_pose(udid, step)
        return step
    what, value = step.split(":")
    rig(udid, what, value)
    time.sleep(3)
    return pose if what == "orient" else ("closed-upright" if value == "0" else "flat-portrait")


def photograph(udid, app, cases, folder, blank, device):
    os.makedirs(folder, exist_ok=True)
    run(["xcrun", "simctl", "uninstall", udid, BUNDLE], check=False)     # fresh data for each commit
    run(["xcrun", "simctl", "install", udid, app])
    exe = swift_tool("pixeldiff")
    current = None
    shown = STATUS_BATTERY
    for name, args, wait, pose, look, cpu, battery, steps, log in cases:
        # iOS's own battery in the status bar, as this case says it (else full on its charger, as every photo has it).
        if (battery or STATUS_BATTERY) != shown:
            shown = battery or STATUS_BATTERY
            status_bar(udid, shown)
        # The appearance before the launch, so the app starts in it (it stays for the cases after this one).
        if look and look != appearance(udid):
            run(["xcrun", "simctl", "ui", udid, "appearance", look])
        launch = ["xcrun", "simctl", "launch", "--terminate-running-process", udid, BUNDLE, *args]
        console = None
        if log:
            # The app's console in a terminal of its own (its lines come as they are printed), into a file.
            console = subprocess.Popen([*launch[:3], "--console-pty", *launch[3:]], stdin=subprocess.DEVNULL,
                                       stdout=open(os.path.join(folder, f"{name}.log"), "w"), stderr=subprocess.STDOUT)
            time.sleep(1.5)
        else:
            launched = run(launch)
        # The app is in front before the Duo folds: closing over the Home Screen puts it to sleep.
        if pose and pose != current:
            set_pose(udid, pose)
            current = pose
        # The sequence: the Duo folded, bent or turned while this launch goes on.
        between = 0
        for after, what in steps:
            time.sleep(after)
            if what == "photo":
                between += 1
                shoot(udid, os.path.join(folder, f"{name}.{between}.png"), pose)
            elif what.startswith("do="):
                run(["xcrun", "simctl", "spawn", udid, "notifyutil", "-p", "me.saffer.sill.harness." + what.split("=", 1)[1]])
            elif what.startswith("hinge="):
                rig(udid, "hinge", what.split("=", 1)[1])
                current = None
            elif what.startswith("step:"):
                # The pose whose display is lit after it: the cover's when closed, else the inner's.
                pose = do_step(udid, what[len("step:"):], pose)
                current = None
            else:
                set_pose(udid, what)
                current = pose = what
        time.sleep(wait)
        path = os.path.join(folder, f"{name}.png")
        shoot(udid, path, pose)
        if turned(args, device):
            run(["sips", "-r", "270", path])
        if subprocess.run([exe, "--uniform", path], capture_output=True).returncode == 0:
            blank.append(path)
            say(f"  {name}: {path}: BLANK (one colour: the app was not on that display, or not drawn yet)")
        else:
            say(f"  {name}: {path}" + (f" ({pose})" if pose else "") + (f" ({look})" if look else ""))
        if cpu:
            say(f"  {name}: CPU {cpu_share(launched.stdout, cpu)}")
        if console:
            run(["xcrun", "simctl", "terminate", udid, BUNDLE], check=False)
            try:
                console.wait(timeout=10)
            except subprocess.TimeoutExpired:
                console.kill()
    run(["xcrun", "simctl", "terminate", udid, BUNDLE], check=False)


def cpu_seconds(pid):
    """The process's cumulative CPU time in seconds (`ps -o time=`, [[dd-]hh:]mm:ss.cc), or None."""
    r = subprocess.run(["ps", "-o", "time=", "-p", str(pid)], capture_output=True, text=True)
    text = r.stdout.strip()
    if r.returncode != 0 or not text:
        return None
    days, _, rest = text.rpartition("-")
    seconds = 0.0
    for part in rest.split(":"):
        seconds = seconds * 60 + float(part)
    return seconds + (int(days) * 86400 if days else 0)


def cpu_share(launch_output, seconds):
    """The app's CPU over the next `seconds`, from `simctl launch`'s "BUNDLE: PID"."""
    try:
        pid = int(launch_output.strip().rsplit(":", 1)[1])
    except (IndexError, ValueError):
        return "not measured (no pid in simctl's answer)"
    before, t0 = cpu_seconds(pid), time.time()
    time.sleep(seconds)
    after, t1 = cpu_seconds(pid), time.time()
    if before is None or after is None:
        return "not measured (the process went)"
    return f"{100 * (after - before) / (t1 - t0):.2f}% of a core over {t1 - t0:.0f} s"



def software_keyboard(udid):
    """The booted simulator draws its software keyboard again, as a fresh one does: once iOS there has seen a hardware
    keyboard (Tests/keyrig's keys, Device Hub) it keeps every software keyboard off the screen for good, and a case that
    asks for one (-SillHardwareKeyboard 0) showed the button lit over no keyboard (2026-12-21)."""
    for key in ("HardwareKeyboardLastSeen", "AutomaticMinimizationEnabled"):
        run(["xcrun", "simctl", "spawn", udid, "defaults", "write", "com.apple.keyboard.preferences", key, "-bool", "false"], check=False)


def appearance(udid):
    """The booted simulator's appearance, light or dark (simctl ui), or None when it says neither."""
    out = run(["xcrun", "simctl", "ui", udid, "appearance"], check=False).stdout.strip()
    return out if out in ("light", "dark") else None


def swift_tool(name):
    """pixeldiff.swift or contactsheet.swift compiled, once for each text of it."""
    src = os.path.join(HERE, f"{name}.swift")
    digest = run(["shasum", "-a", "256", src]).stdout.split()[0][:16]
    exe = os.path.join(CACHE, "bin", f"{name}-{digest}")
    if not os.path.exists(exe):
        os.makedirs(os.path.dirname(exe), exist_ok=True)
        run(["xcrun", "swiftc", "-O", src, "-o", exe])
        for old in os.listdir(os.path.dirname(exe)):         # the copies of older sources
            if old.startswith(f"{name}-") and old != os.path.basename(exe):
                os.remove(os.path.join(os.path.dirname(exe), old))
    return exe


def contact_sheets(cases, folder, out, title):
    """contact-1.png, contact-2.png, ... in `out`: the photos of `folder`, twelve to a sheet, in the cases' order."""
    for old in os.listdir(out):
        if re.fullmatch(r"contact-\d+\.png", old):
            os.remove(os.path.join(out, old))
    made = [os.path.join(folder, f"{c[0]}.png") for c in cases]
    made = [p for p in made if os.path.exists(p)]
    for i in range(0, len(made), 12):
        sheet = os.path.join(out, f"contact-{i // 12 + 1}.png")
        run([swift_tool("contactsheet"), sheet, f"{title}, sheet {i // 12 + 1} of {-(-len(made) // 12)}", *made[i:i + 12]])
        say(f"contact sheet: {sheet}")


def compare(cases, base_dir, new_dir, out, tolerance):
    exe = swift_tool("pixeldiff")
    lines, same = [], 0
    for name, *_ in cases:
        a, b = os.path.join(base_dir, f"{name}.png"), os.path.join(new_dir, f"{name}.png")
        diff = os.path.join(out, "differences", f"{name}.png")
        os.makedirs(os.path.dirname(diff), exist_ok=True)
        r = subprocess.run([exe, a, b, diff, "--tolerance", str(tolerance)], capture_output=True, text=True)
        try:
            d = json.loads(r.stdout)
        except ValueError:
            lines.append(f"{name}: could not compare: {r.stderr.strip()}")
            continue
        if not d.get("sameSize"):
            lines.append(f"{name}: DIFFERENT SIZE {d['base']['width']}x{d['base']['height']} against "
                         f"{d['new']['width']}x{d['new']['height']}")
        elif d["differingPixels"] == 0:
            same += 1
            lines.append(f"{name}: identical ({d['totalPixels']} pixels)")
        else:
            box = d["box"]
            lines.append(f"{name}: {d['differingPixels']} of {d['totalPixels']} pixels differ "
                         f"({100 * d['differingPixels'] / d['totalPixels']:.3f} %), the largest channel by "
                         f"{d['maxChannelDelta']} (mean {d['meanChannelDelta']:.1f}), within "
                         f"{box['width']}x{box['height']} at {box['x']},{box['y']}; {diff}")
    return lines, same


def photos(argv):
    opts = {"--commit": "HEAD", "--baseline": None, "--device": "duo", "--repo": None, "--out": None,
            "--wait": "4", "--tolerance": "0"}
    cases_path, rest, sheet = None, list(argv), False
    while rest:
        a = rest.pop(0)
        if a in ("-h", "--help"):
            print(__doc__)
            return 0
        if a == "--sheet":
            sheet = True
        elif "=" in a and a.split("=", 1)[0] in opts:
            k, v = a.split("=", 1)
            opts[k] = v
        elif a in opts:
            if not rest:
                die(f"{a} needs a value", 2)
            opts[a] = rest.pop(0)
        elif a.startswith("-"):
            die(f"unknown option {a} (--help)", 2)
        elif cases_path is None:
            cases_path = a
        else:
            die("one CASES file", 2)
    if cases_path is None:
        die("usage: Scripts/harness-photos.sh CASES [--commit REV] [--baseline REV] [--device duo|ipad-mini|ipad-pro|iphone] "
            "[--repo DIR] [--out DIR] [--sheet] [--wait S] [--tolerance N]", 2)
    opts["--device"] = ALIASES.get(opts["--device"], opts["--device"])
    if opts["--device"] not in DEVICES:
        die(f"--device is one of {', '.join(DEVICES)}", 2)
    cases_path = os.path.abspath(cases_path)
    repo = opts["--repo"] or run(["git", "rev-parse", "--show-toplevel"]).stdout.strip()
    repo = os.path.abspath(repo)
    cases = read_cases(cases_path, float(opts["--wait"]), opts["--device"])
    sha = resolve(repo, opts["--commit"])
    base = resolve(repo, opts["--baseline"]) if opts["--baseline"] else None
    sim = agent_simulator(opts["--device"])
    say("no-device.sh is not needed here: every case runs the DEBUG harness's mock (-SillLayout, no "
        "-SillLive and nothing that dials or sends input), so no photo reaches a Mac or its encoder, and "
        "simctl io screenshot takes a still picture, never a recording")
    # Everything from here waits for, and holds, the heavy lock.
    in_heavy_lock([os.path.abspath(__file__), *sys.argv[1:]], f"harness-photos {sha[:7]}")
    status = run(["git", "-C", repo, "status", "--porcelain", "--untracked-files=no"]).stdout
    if status and opts["--commit"] == "HEAD":
        say(f"note: the working tree has changes that are not committed; the photos are of {sha[:12]} as committed")
    xcode = xcode_build_version()
    apps = [(sha, build(repo, sha, xcode))] + ([(base, build(repo, base, xcode))] if base else [])
    udid = sim["udid"]
    sim = agent_simulator(opts["--device"])
    others = others_booted(udid)
    if others:
        die("refused: another simulator is booted: " + ", ".join(f"{d['name']} ({d['udid']})" for d in others)
            + ". One at a time: try again once it is shut down")
    if sim["state"] != "Booted" and size_of(os.path.dirname(sim.get("dataPath", "/nonexistent"))) < 200e6:
        need_disk(f"the first boot of {sim['name']}", FIRST_BOOT_GB)
    run_name = sha[:12] + (f"-vs-{base[:12]}" if base else "")
    out = os.path.abspath(opts["--out"] or os.path.join(repo, ".build/harness-photos", run_name))
    os.makedirs(out, exist_ok=True)
    started = time.time()
    blank = []
    look = None
    try:
        if sim["state"] != "Booted":
            say(f"booting {sim['name']} ({udid})")
            run(["xcrun", "simctl", "boot", udid])
        run(["xcrun", "simctl", "bootstatus", udid, "-b"], timeout=1200)
        if others_booted(udid):
            die("refused: another simulator booted meanwhile; stopping")
        # The appearance the simulator had, put back at the end when a case changed it.
        look = appearance(udid) if any(c[4] for c in cases) else None
        if any("-SillHardwareKeyboard 0" in " ".join(c[1]) for c in cases):
            software_keyboard(udid)
        status_bar(udid, STATUS_BATTERY)
        for commit, app in apps:
            say(f"photographing {commit[:12]} on {sim['name']}")
            photograph(udid, app, cases, os.path.join(out, commit[:12]), blank, opts["--device"])
    finally:
        if look and appearance(udid) != look:
            subprocess.run(["xcrun", "simctl", "ui", udid, "appearance", look], capture_output=True)
        subprocess.run(["xcrun", "simctl", "shutdown", udid], capture_output=True)
        say(f"{sim['name']} shut down")
    report = [f"harness photos of {sha} on {sim['name']} ({udid}, {sim['runtime'].rsplit('.', 1)[-1]}), Xcode {xcode}, "
              f"{len(cases)} cases from {cases_path}, {time.time() - started:.0f} s with the simulator"]
    if base:
        lines, same = compare(cases, os.path.join(out, base[:12]), os.path.join(out, sha[:12]), out,
                              int(opts["--tolerance"]))
        report += [f"against {base}: {same} of {len(cases)} identical" +
                   (f" (a channel difference up to {opts['--tolerance']} counted as the same)" if int(opts["--tolerance"]) else "")]
        report += lines
    if sheet:
        contact_sheets(cases, os.path.join(out, sha[:12]), out, f"{sim['name']}, {sim['runtime'].rsplit('.', 1)[-1]}, {sha[:9]}")
    if blank:
        report += [f"BLANK: {len(blank)} photo(s) of one colour, so they prove nothing: " + ", ".join(blank)]
    text = "\n".join(report) + "\n"
    open(os.path.join(out, "report.txt"), "w").write(text)
    print(text, end="")
    say(f"photos and report in {out}")
    return 1 if blank else 0


if __name__ == "__main__":
    if len(sys.argv) > 1 and sys.argv[1] == "simulators":
        sys.exit(simulators(sys.argv[2:]))
    if "--sweep" in sys.argv[1:]:
        sys.path.insert(0, HERE)
        import sweep
        sys.exit(sweep.sweep([a for a in sys.argv[1:] if a != "--sweep"]))
    sys.exit(photos(sys.argv[1:]))
