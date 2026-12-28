"""One command that photographs the app on every device and pose and says what changed and what looks wrong
(harness-photos.sh --sweep, 2026-12-28). It is photos.py's harness, simulators and rules (the heavy lock, one simulator at
a time, nothing that reaches a Mac), with one list kept in the repository instead of a cases file per piece of work:
sweep.devices (the devices and their poses) and sweep.matrix (the app's screens, and which of them on what).

    Scripts/harness-photos.sh --sweep [quick|full|languages]      photograph, compare, report
        --only 'settings*,*.duo.*'   only the photos so named (SCREEN.DEVICE.POSE[.set][.text][.language][.light])
        --commit REV --repo DIR      as photos.py's: the committed tree is built, once, never the working tree's changes
        --out DIR                    default <repo>/.build/harness-photos/sweep-<name>-<commit>
        --list                       say which photos, and stop: nothing is built or booted
        --again                      take every photo again (else a run that was stopped goes on where it was)
        --report                     only write the report again, from the pictures there
        SILL_SWEEP_LABEL=KEY         what the heavy lock's queue calls it
        --anyway                     also while a device streams from this Mac or it is on battery
    Scripts/harness-photos.sh --sweep [NAME] --accept [PATTERNS]  these pictures are right: they become the baseline

The report is <out>/index.html: what changed since the baseline first (old, new, the difference marked), then what looks
wrong and is new, then every screen across the devices, side by side; <out>/sheets has that as a picture per screen.
The baseline is outside the repository: ~/Library/Application Support/Sill agents/sweep-baseline (SILL_SWEEP_BASELINE).

Each simulator's photos are a hold of the heavy lock of their own, so others get their turn between them, and it stops at
the next photo when a device starts to stream from this Mac (Sill's own log says so) or the Mac goes on battery: what is
done is kept, and the same command goes on from there. How a photo is timed: the app itself says when its screen is at
rest, and what is on it (-SillScreenReport, iOSClient/ScreenReport.swift); a commit without that waits four seconds."""
import fnmatch
import json
import os
import queue
import re
import shutil
import struct
import subprocess
import sys
import threading
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import photos as p          # noqa: E402
import sweep_plan as plan   # noqa: E402
import sweep_report         # noqa: E402

BASELINE = os.path.expanduser(os.environ.get("SILL_SWEEP_BASELINE", "~/Library/Application Support/Sill agents/sweep-baseline"))
MAC_LOG = os.path.expanduser(os.environ.get("SILL_SWEEP_LOG", "~/Library/Logs/Sill/Sill.log"))
PER_POINT = 1.5             # the pictures kept, in pixels a point: 13-point text still reads
TOLERANCE = 24
STREAMS = 75                # the exit status of a part that stopped because the Mac is in use
SECONDS = {"photo": 8.0, "boot": 15}        # what one costs, for --list's estimate (measured: docs/steps/2026-12-28-screens-sweep.md)


def in_use(log=None, battery=None):
    """Why nothing heavy may run on this Mac now, or None: a device streams from it, or it is on battery."""
    if log is None:
        try:
            if time.time() - os.path.getmtime(MAC_LOG) < 90:       # else Sill is not running
                with open(MAC_LOG, "rb") as f:
                    f.seek(max(0, os.path.getsize(MAC_LOG) - 65536))
                    log = f.read().decode(errors="replace")
        except OSError:
            pass
    clients = re.findall(r"· (\d+) clients?\b", log or "")
    if clients and int(clients[-1]) > 0:
        return "a device streams from this Mac"
    if battery is None:
        battery = subprocess.run(["pmset", "-g", "batt"], capture_output=True, text=True).stdout
    return "this Mac is on battery" if "'Battery Power'" in battery else None


def read(name):
    return open(os.path.join(p.HERE, name), encoding="utf-8").read()


def commit_has(repo, sha):
    """Whether that commit's app reads a launch argument, or has a name; and whether it speaks a language."""
    out = p.run(["git", "-C", repo, "grep", "-h", "-o", "-E", r'"Sill[A-Za-z.]*"', sha, "--", "iOSClient", "Sources"], check=False).stdout
    quoted = set(re.findall(r'"([^"]+)"', out))
    words = {}

    def there(word):
        if word.startswith("Sill"):
            return word in quoted
        if word not in words:
            words[word] = subprocess.run(["git", "-C", repo, "grep", "-q", "-w", word, sha, "--", "iOSClient"], capture_output=True).returncode == 0
        return words[word]
    shown = subprocess.run(["git", "-C", repo, "show", f"{sha}:iOSClient/Localizable.xcstrings"], capture_output=True, text=True)
    catalogue = json.loads(shown.stdout) if shown.returncode == 0 else {}
    tables = {}

    def table(code):
        if code not in tables:
            tables[code] = plan.table(catalogue, code)
        return tables[code]
    return there, lambda code: bool(table(code)), table


def results_of(out):
    """{name: result}: the last line of each photo in results.jsonl."""
    found = {}
    try:
        for line in open(os.path.join(out, "results.jsonl"), encoding="utf-8"):
            r = json.loads(line)
            found[r["name"]] = r
    except OSError:
        pass
    return found


def baseline():
    try:
        return json.load(open(os.path.join(BASELINE, "baseline.json"), encoding="utf-8"))
    except OSError:
        return {}


def accept(out, patterns):
    """The pictures of a run become the baseline: those named, or all of them. Others of the baseline stay."""
    done, kept, n = results_of(out), baseline(), 0
    os.makedirs(os.path.join(BASELINE, "pictures"), exist_ok=True)
    run = json.load(open(os.path.join(out, "run.json"), encoding="utf-8"))
    for name, r in sorted(done.items()):
        if (patterns and not plan.matches(name, patterns)) or r.get("error"):
            continue
        shutil.copyfile(os.path.join(out, "pictures", f"{name}.png"), os.path.join(BASELINE, "pictures", f"{name}.png"))
        kept[name] = {"commit": run["commit"], "when": run["when"], "findings": r["findings"]}
        n += 1
    part = os.path.join(BASELINE, "baseline.json.new")
    json.dump(kept, open(part, "w", encoding="utf-8"), indent=1, sort_keys=True, ensure_ascii=False)
    os.replace(part, os.path.join(BASELINE, "baseline.json"))
    p.say(f"{n} pictures accepted; the baseline has {len(kept)} ({p.size_of(BASELINE) / 1e6:.0f} MB, {BASELINE})")


# ---------------------------------------------------------------------------------- one simulator

def pixels_of(path):
    with open(path, "rb") as f:
        head = f.read(24)
    return struct.unpack(">II", head[16:24])


class Reader(threading.Thread):
    """Reads each photo while the next one is taken: written small, compared, its words read, what looks wrong."""

    def __init__(self, out, matrix, table):
        super().__init__(daemon=True)
        self.out, self.matrix, self.table, self.queue = out, matrix, table, queue.Queue()
        self.tool = subprocess.Popen([p.swift_tool("sweeppic")], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
        self.start()

    def run(self):
        while True:
            job = self.queue.get()
            if job is None:
                break
            try:
                self.one(*job)
            except Exception as e:      # one photo's fault is that photo's, not the run's
                self.result(job[0], {"error": f"{type(e).__name__}: {e}", "findings": []})
        self.tool.stdin.close()
        self.tool.wait(timeout=60)

    def result(self, photo, r):
        with open(os.path.join(self.out, "results.jsonl"), "a", encoding="utf-8") as f:
            f.write(json.dumps(dict(r, name=photo["name"], args=photo["args"]), ensure_ascii=False) + "\n")
        said = "BLANK or failed: " + r["error"] if r.get("error") else ", ".join(
            ([f"changed ({r['changedPixels']} px)"] if r.get("changedPixels") else []) + [f"{f['rule']}: {f['about'][:60]}" for f in r["findings"] if not f.get("known")][:3])
        p.say(f"  {photo['name']}" + (f": {said}" if said else ""))

    def one(self, photo, raw, room, report, alive, still):
        name, size = photo["name"], photo["size"]
        ask = {"photo": raw, "small": os.path.join(self.out, "pictures", f"{name}.png"), "points": size, "perPoint": PER_POINT, "read": True, "tolerance": TOLERANCE}
        if not photo["window"] and not photo["duo"]:
            ask["turned"] = plan.fit(size, room)[0]
            ask["crop"] = plan.crop(size, room, pixels_of(raw))
        ask["ignore"] = plan.ignored(photo, report)
        old = os.path.join(BASELINE, "pictures", f"{name}.png")
        if os.path.exists(old) and not photo["moves"]:
            ask.update(before=old, difference=os.path.join(self.out, "differences", f"{name}.png"))
        self.tool.stdin.write(json.dumps(ask) + "\n")
        self.tool.stdin.flush()
        r = json.loads(self.tool.stdout.readline())
        os.remove(raw)
        if report:
            for thing in report["elements"] + report["scrolls"] if not (photo["window"] or photo["duo"]) else []:
                for key in ("frame", "shown"):
                    if key in thing:
                        thing[key] = plan.on_screen(thing[key], size, room)
            json.dump(report, open(os.path.join(self.out, "reports", f"{name}.json"), "w", encoding="utf-8"), ensure_ascii=False)
        if r.get("changedPixels") or r.get("otherSize"):
            shutil.copyfile(old, os.path.join(self.out, "before", f"{name}.png"))
        words = r.pop("words", [])
        strings = self.table(photo["language"]) if photo["language"] else None
        r["findings"] = plan.findings(photo, report, words, r.get("commonest", 0), strings)
        if not alive:
            r["findings"].insert(0, {"rule": "not there", "about": "the app was gone when its photo was taken (a crash?)", "frame": None})
        for f in r["findings"]:
            why = plan.known(f, name, self.matrix)
            if why:
                f["known"] = why
        r["elements"] = len(report["elements"]) if report else None
        r["still"] = still
        self.result(photo, r)


def report_of(path, word, longest):
    """The app's own report of this launch, waited for; None when it does not come."""
    until = time.time() + longest
    while time.time() < until:
        try:
            r = json.load(open(path, encoding="utf-8"))
            if r.get("word") == word:
                return r
        except (OSError, ValueError):
            pass
        time.sleep(0.1)
    return None


def settled(shoot, path, most=6):
    """Photographs until two photos in a row are the same picture, so that nothing is caught halfway through a fade (the app
    knows only that its layout is at rest). True when they were; a screen that always moves is taken as it is."""
    last = None
    for _ in range(most):
        shoot(path)
        with open(path, "rb") as f:
            now = f.read()
        if now == last:
            return True
        last = now
        time.sleep(0.15)
    return False


def tidy(data):
    """iOS's own cache of wallpaper pictures in a simulator that is off, by its data folder: it grew to gigabytes in the
    agents' (2026-12-26), and iOS makes what it needs of it again. Nothing else there is touched."""
    top = os.path.join(data, "Library/Application Support/PRBPosterExtensionDataStore")
    found = [os.path.join(at, "SnapshotCache.cachedb") for at, folders, _ in os.walk(top) if "SnapshotCache.cachedb" in folders]
    for cache in found:
        shutil.rmtree(cache, ignore_errors=True)
    return len(found)


def part(out, key):
    """One simulator's photos, inside the heavy lock: run by sweep() as a process of its own."""
    p.in_heavy_lock([os.path.abspath(__file__), "--part", out, key], f"{os.environ.get('SILL_SWEEP_LABEL', 'harness-photos')} sweep {key}")
    run = json.load(open(os.path.join(out, "run.json"), encoding="utf-8"))
    done = results_of(out)
    todo = [x for x in run["photos"] if x["on"] == key and done.get(x["name"], {}).get("args") != x["args"]]
    if not todo:
        return 0
    held = None if run["anyway"] else in_use()
    if held:
        p.say(f"{held}: not now")
        return STREAMS
    made = [k for k in p.DEVICES if k == key]
    if not made:                    # a device's own simulator, by its name
        d = next(d for d in run["devices"].values() if d["own"] == key)
        p.DEVICES[key] = (d["own"], f"com.apple.CoreSimulator.SimDeviceType.{d['type']}", f"com.apple.CoreSimulator.SimRuntime.{d['runtime']}")
        room = next(x["size"] for x in d["poses"].values() if x["real"])
    else:
        room = p.SCREENS.get(key)
    app = p.build(run["repo"], run["commit"], p.xcode_build_version())
    sim = p.agent_simulator(key)
    udid = sim["udid"]
    others = p.others_booted(udid)
    if others:
        p.die("refused: another simulator is booted: " + ", ".join(f"{d['name']} ({d['udid']})" for d in others))
    empty = p.size_of(os.path.dirname(sim.get("dataPath", "/nonexistent"))) < 200e6
    if sim["state"] != "Booted" and empty:
        p.need_disk(f"the first boot of {sim['name']}", p.FIRST_BOOT_GB)
    else:
        p.need_disk("a sweep's photos")
    there, _, table = commit_has(run["repo"], run["commit"])
    says = there("SillScreenReport")
    reader = Reader(out, run["matrix"], table)
    raws = os.path.join(out, "raw")
    look, status, started = None, 0, time.time()
    accessibility = ["xcrun", "simctl", "spawn", udid, "defaults"]
    try:
        if sim["state"] != "Booted":
            p.say(f"booting {sim['name']} ({udid}) for {len(todo)} photos")
            p.run(["xcrun", "simctl", "boot", udid])
        p.run(["xcrun", "simctl", "bootstatus", udid, "-b"], timeout=1200)
        booted = time.time() - started
        look = p.appearance(udid)
        # The elements of a SwiftUI screen are made only for something that reads them (StreamScreen.accessibilityDump).
        p.run([*accessibility, "write", "com.apple.Accessibility", "ApplicationAccessibilityEnabled", "-bool", "true"], check=False)
        p.software_keyboard(udid)
        p.status_bar(udid, p.STATUS_BATTERY)
        p.run(["xcrun", "simctl", "uninstall", udid, p.BUNDLE], check=False)
        p.run(["xcrun", "simctl", "install", udid, app])
        data = p.run(["xcrun", "simctl", "get_app_container", udid, p.BUNDLE, "data"]).stdout.strip()
        folded, shown = None, look
        for i, x in enumerate(todo):
            held = None if run["anyway"] else in_use()
            if held:
                p.say(f"{held}: stopped after {i} of {len(todo)}; the same command goes on from here")
                status = STREAMS
                break
            if x["look"] != shown:
                p.run(["xcrun", "simctl", "ui", udid, "appearance", x["look"]])
                shown = x["look"]
            word = f"{i}-{int(started)}"
            launch = ["xcrun", "simctl", "launch", "--terminate-running-process", udid, p.BUNDLE, *x["args"]]
            if x["duo"] and x["duo"] != folded:
                p.run(launch)       # the app in front before the Duo folds: closed over the Home Screen it goes to sleep
                p.set_pose(udid, x["duo"])
                folded = x["duo"]
            said = p.run([*launch, "-SillScreenReport", word, "-SillScreenReportAfter", str(x["wait"])] if says else launch).stdout
            report = report_of(os.path.join(data, "tmp/screen-report.json"), word, x["wait"] + 14) if says else None
            time.sleep(0.2 if report else max(4.0, x["wait"] + 2))
            raw = os.path.join(raws, f"{x['name']}.png")
            still = settled(lambda path: p.shoot(udid, path, x["duo"]), raw, 1 if x["moves"] else 6)
            pid = said.strip().rsplit(":", 1)[-1].strip()
            alive = pid.isdigit() and subprocess.run(["ps", "-p", pid], capture_output=True).returncode == 0
            reader.queue.put((x, raw, room, report, alive, still))
        else:
            i = len(todo)
        took = time.time() - started - booted
        run_seconds = {"photos": i, "boot": round(booted), "seconds": round(took)}
        json.dump(run_seconds, open(os.path.join(out, f"seconds-{key.replace(' ', '-')}.json"), "w"))
        p.say(f"{sim['name']}: {i} photos in {took:.0f} s ({took / max(1, i):.1f} s each), after {booted:.0f} s to boot")
    finally:
        p.run([*accessibility, "delete", "com.apple.Accessibility", "ApplicationAccessibilityEnabled"], check=False)
        if look and p.appearance(udid) != look:
            subprocess.run(["xcrun", "simctl", "ui", udid, "appearance", look], capture_output=True)
        subprocess.run(["xcrun", "simctl", "shutdown", udid], capture_output=True)
        p.say(f"{sim['name']} shut down")
        if sim.get("dataPath"):
            tidy(sim["dataPath"])
        if empty and p.free_gb() < p.FLOOR_GB + 4:
            subprocess.run(["xcrun", "simctl", "erase", udid], capture_output=True)
            p.say(f"{sim['name']} erased: it was empty before, and the disk has little room")
        reader.queue.put(None)
        reader.join(timeout=600)
    return status


# ---------------------------------------------------------------------------------- the whole sweep

def floor():
    """The day's disk floor: SILL_DISK_FLOOR_GB, else the orchestrator's file beside heavy.sh, else photos.py's."""
    if "SILL_DISK_FLOOR_GB" not in os.environ:
        try:
            gb = -(-int(open(os.path.join(os.path.dirname(p.HEAVY), "DISK-FLOOR.txt")).read().split()[0]) // 1024)
            os.environ["SILL_DISK_FLOOR_GB"] = str(gb)
            p.FLOOR_GB = gb
        except (OSError, ValueError, IndexError):
            pass


def sweep(argv):
    opts = {"--only": None, "--commit": "HEAD", "--repo": None, "--out": None, "--accept": None}
    flags, name, rest = set(), None, list(argv)
    while rest:
        a = rest.pop(0)
        if a in ("-h", "--help"):
            print(__doc__)
            return 0
        if a == "--accept":
            opts[a] = rest.pop(0) if rest and not rest[0].startswith("-") else "*"
        elif a in opts:
            if not rest:
                p.die(f"{a} needs a value", 2)
            opts[a] = rest.pop(0)
        elif a in ("--list", "--again", "--report", "--anyway"):
            flags.add(a)
        elif a.startswith("-") or name:
            p.die(f"unknown option {a} (--sweep --help)", 2)
        else:
            name = a
    name = name or "quick"
    repo = os.path.abspath(opts["--repo"] or p.run(["git", "rev-parse", "--show-toplevel"]).stdout.strip())
    sha = p.resolve(repo, opts["--commit"])
    out = os.path.abspath(opts["--out"] or os.path.join(repo, ".build/harness-photos", f"sweep-{name}-{sha[:12]}"))
    if opts["--accept"]:
        if not os.path.exists(os.path.join(out, "run.json")):
            p.die(f"no sweep in {out}: run it first, or say --out")
        accept(out, opts["--accept"].split(","))
        return 0
    try:
        devices = plan.read_devices(read("sweep.devices"), list(p.DEVICES))
        matrix = plan.read_matrix(read("sweep.matrix"))
        there, speaks, _ = commit_has(repo, sha)
        exist = {d["name"] for d in p.devices()} if any(d["own"] for d in devices.values()) else set()
        photos, left = plan.plan(devices, matrix, name, there, speaks, exist, (opts["--only"] or "").split(",") if opts["--only"] else ())
    except plan.Wrong as e:
        p.die(str(e), 2)
    few = lambda names: ", ".join(names[:6]) + (f" and {len(names) - 6} more" if len(names) > 6 else "")
    if not photos:
        p.die("no photo is so named" + "".join(f"; {why}: {few(names)}" for why, names in left.items()))
    keys = list(dict.fromkeys(x["on"] for x in photos))
    minutes = (len(photos) * SECONDS["photo"] + len(keys) * SECONDS["boot"]) / 60
    p.say(f"sweep {name} of {sha[:12]}: {len(photos)} photos on {len(keys)} simulators, about {minutes:.0f} minutes and a build")
    for why, names in left.items():
        p.say(f"left out, {why}: {few(names)}")
    if "--list" in flags:
        print("\n".join(x["name"] for x in photos))
        return 0
    floor()
    folders = ("pictures", "differences", "before", "reports", "raw", "sheets")
    if "--again" in flags and os.path.exists(os.path.join(out, "run.json")):       # a sweep's folder: only what a sweep puts there
        for folder in folders:
            shutil.rmtree(os.path.join(out, folder), ignore_errors=True)
        open(os.path.join(out, "results.jsonl"), "w").close()
    for folder in folders:
        os.makedirs(os.path.join(out, folder), exist_ok=True)
    if "--report" not in flags:
        run = {"sweep": name, "commit": sha, "subject": p.run(["git", "-C", repo, "log", "-1", "--format=%s", sha]).stdout.strip(), "repo": repo,
               "when": time.strftime("%Y-%m-%d %H:%M"), "photos": photos, "left": left, "devices": devices, "matrix": matrix, "anyway": "--anyway" in flags}
        json.dump(run, open(os.path.join(out, "run.json"), "w", encoding="utf-8"), ensure_ascii=False)
    status = 0
    for key in keys if "--report" not in flags else []:
        status = subprocess.run([sys.executable, os.path.abspath(__file__), "--part", out, key]).returncode or status
        if status:
            break
    shutil.rmtree(os.path.join(out, "raw"), ignore_errors=True)
    run = json.load(open(os.path.join(out, "run.json"), encoding="utf-8"))
    results = results_of(out)
    total = plan.summary(run["photos"], results, baseline())
    sweep_report.sheets(run, results, out, p)
    sweep_report.write(run, results, total, out)
    p.say(f"{total['taken']} of {total['asked']} photos; changed: {len(total['changed'])} of {total['compared']} compared; new faults: "
          f"{sum(map(len, total['fresh'].values()))}; {p.size_of(out) / 1e6:.0f} MB; {os.path.join(out, 'index.html')}")
    return status


if __name__ == "__main__":
    if sys.argv[1:2] == ["--part"]:
        floor()
        sys.exit(part(*sys.argv[2:4]))
    sys.exit(sweep(sys.argv[1:]))
