#!/usr/bin/env python3
"""How the app's picture meets the screen, measured in the agents' own iPhone Duo simulator (docs/frame-pace-plan.md):
the frame test (-SillFrameTest: no Mac, no network) and sessions with a stand-in Mac on this Mac's loopback (feed.swift:
software-encoded once, then streamed from memory at 60 or 120 frames a second).

    Scripts/frame-check/run.py OUT [--repo DIR] [--commit REV] [--app PATH] [case ...]

Only inside slot A of the heavy lock (SILL_HEAVY_SLOT=A heavy.sh …), as every simulator run is; only "Sill agents Duo",
never beside another booted simulator, shut down at the end. The app is built from the commit (HEAD) as harness-photos
builds it, and kept with those builds. It looks only for a test service type, so no real Mac is ever listed or dialled;
the feed listens on 127.0.0.1 alone. Never the Mac's hardware encoder: feed and the app's own encoder both refuse it in
a simulator. Everything goes to OUT: each case's console, the feed's, a still photo of the overlay, and summary.txt.

A simulator's screen is a 60 Hz one and its decoder is this Mac's: it proves what is counted and what becomes of the
frames, never how fast a device is. It cannot say when a drawable was on the screen: "shown" of Sill's renderer is there
when the picture was drawn (MetalStreamRenderer)."""
import os
import queue
import re
import subprocess
import sys
import threading
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(os.path.dirname(HERE), "harness-photos"))
import photos  # noqa: E402  the agents' simulator, the lock, the build of a commit

# name: (kind, what it runs, the app's own arguments[, the Duo's poses while it runs: (seconds from the first report, pose)])
SCREEN = ["-SillScreenFPS", "120"]      # the simulator's 60 Hz screen stands in for a 120 Hz one: the stream asked at 120
CASES = {
    # The app's own test: iOS's layer and Sill's renderer at 120 and 60 on this 60 Hz screen.
    "test-duo": ("test", "duo", SCREEN),
    "test-count": ("test", "1734x1080@60,1734x1080@120,1734x1080@120/stamped,1734x1080@60/stamped,1734x1080@60/own,1734x1080@60/own/3,1734x1080@120/own/3", SCREEN),
    # Whether asking the screen for more costs a frame any time on its way: the same case asked and not, three times each.
    "test-asked": ("test", ",".join(["2804x1700@120/own/none", "2804x1700@120/own"] * 3 + ["1734x1080@120/none", "1734x1080@120"] * 3), SCREEN),
    # Even Motion (docs/frame-pacing-plan.md) without and with it: frames that come unevenly at this screen's own rate. And 120 on
    # this screen of 60, without times and with them: half can never show, which iOS's count says of the second alone.
    "test-even": ("test", ",".join("1734x1080@" + c for c in ("60/wifi/bare", "60/wifi", "60/wifi/even", "60/wifi/even/lead12", "60/own/wifi", "60/own/wifi/even", "60/wifi/look",
                                               "60/wifi/even/look", "120/bare", "120", "60", "60/even")), SCREEN),
    # The screen at the stream's rate: 60 and 30 on a screen that could do more, as asked for, without Even Motion and with it; 30
    # shown at 60 for the difference; and the hand's 60 in between, which must cost nothing.
    "test-rates": ("test", ",".join("1734x1080@" + c for c in ("60/wifi", "60/wifi/even", "30/wifi", "30/wifi/even", "30/wifi/even/look", "30/wifi/even/ask60", "30/wifi/even/hand",
                                                "30/wifi/even/hand/look", "60/own/wifi/even", "30/own/wifi/even")), SCREEN),
    # A session with the stand-in Mac.
    "feed-60": ("feed", "2804x1700 60 20", []),      # on a screen of 60 itself: nothing asked, nothing held
    "feed-60-asked": ("feed", "2804x1700 60 20", SCREEN),
    "feed-30-asked": ("feed", "2804x1700 30 20", SCREEN),
    # Even Motion is on by default: off, for the difference.
    "feed-120-uneven": ("feed", "2804x1700 120 20", SCREEN + ["-Sill.evenMotion", "0"]),
    "feed-120": ("feed", "2804x1700 120 20", SCREEN),
    "feed-120-notasked": ("feed", "2804x1700 120 20", SCREEN + ["-SillScreenAsk", "0"]),
    "feed-120-smoothing": ("feed", "2804x1700 120 20", SCREEN + ["-Sill.pictureSmoothing", "low"]),
    "feed-60-smoothing": ("feed", "2804x1700 60 20", ["-Sill.pictureSmoothing", "low"]),
    "feed-120-pad": ("feed", "2732x2048 120 20", SCREEN),
    "feed-limit": ("feed", "2804x1700 60 14 --limit 60 --still-after 6", SCREEN),
    # Folded shut in a session, and opened again: the clock goes on with the display the app is on.
    "feed-fold": ("feed", "2804x1700 120 26", SCREEN, [(4, "closed-upright"), (13, "flat-landscape")]),
}


def say(text):
    print(f"frame-check: {text}", flush=True)


class Follow:
    """A process whose lines are kept in a file and can be waited for."""

    def __init__(self, cmd, log, env=None):
        self.p = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL, text=True, errors="replace",
                                  env=dict(os.environ, **(env or {})))
        self.lines, self.fresh, self.log = [], queue.Queue(), open(log, "w")
        threading.Thread(target=self._read, daemon=True).start()

    def _read(self):
        for line in self.p.stdout:
            line = line.rstrip("\r\n")
            self.lines.append(line)
            self.log.write(line + "\n")
            self.log.flush()
            self.fresh.put(line)
        self.fresh.put(None)

    def wait_for(self, pattern, timeout):
        end = time.time() + timeout
        while time.time() < end:
            try:
                line = self.fresh.get(timeout=max(0.05, end - time.time()))
            except queue.Empty:
                return None
            if line is None:
                return None
            m = re.search(pattern, line)
            if m:
                return m
        return None

    def stop(self):
        if self.p.poll() is None:
            self.p.terminate()
            try:
                self.p.wait(10)
            except subprocess.TimeoutExpired:
                self.p.kill()


def ctl(*args, timeout=300, check=True):
    r = subprocess.run(["xcrun", "simctl", *args], capture_output=True, text=True, timeout=timeout)
    if check and r.returncode:
        photos.die(f"simctl {' '.join(args[:3])}: {(r.stderr or r.stdout).strip()[:300]}")
    return r.stdout


def launch(udid, log, *args):
    return Follow(["xcrun", "simctl", "launch", "--console-pty", "--terminate-running-process", udid, photos.BUNDLE,
                   "-SillServiceType", "_silltest._tcp", *args], log)


def app_pid(udid):
    """The app's process in the simulator (simctl's own "BUNDLE: PID" does not come through its console)."""
    r = subprocess.run(["pgrep", "-f", f"/{udid}/.*/Sill.app/Sill"], capture_output=True, text=True)
    pids = r.stdout.split()
    return int(pids[-1]) if pids else None


def cpu(pid, seconds):
    """The app's share of a core over some seconds."""
    a, t = photos.cpu_seconds(pid), time.time()
    time.sleep(seconds)
    b = photos.cpu_seconds(pid)
    return None if a is None or b is None else 100 * (b - a) / (time.time() - t)


def numbers(lines, pattern):
    return [m.groups() for m in (re.search(pattern, l) for l in lines) if m]


def middle(values):
    v = sorted(values)
    return v[len(v) // 2] if v else None


def main():
    argv = sys.argv[1:]
    opts = {"--repo": None, "--commit": "HEAD", "--app": None}
    rest = []
    while argv:
        a = argv.pop(0)
        if a in ("-h", "--help"):
            print(__doc__)
            return 0
        if a in opts:
            opts[a] = argv.pop(0)
        else:
            rest.append(a)
    if not rest:
        print(__doc__)
        return 2
    out, names = os.path.abspath(rest[0]), rest[1:] or list(CASES)
    unknown = [n for n in names if n not in CASES]
    if unknown:
        photos.die(f"no case {', '.join(unknown)} (one of {', '.join(CASES)})", 2)
    if not photos.lock_held_above():
        photos.die("refused: a simulator runs only inside slot A of the heavy lock (SILL_HEAVY_SLOT=A heavy.sh …)")
    repo = os.path.abspath(opts["--repo"] or photos.TOOL_ROOT)
    os.makedirs(out, exist_ok=True)
    app = opts["--app"] or photos.build(repo, photos.resolve(repo, opts["--commit"]), photos.xcode_build_version())
    feed = os.path.join(repo, ".build/frame-check/feed")
    if any(CASES[n][0] == "feed" for n in names) and not os.path.exists(feed):
        photos.run([os.path.join(HERE, "build.sh")])
    sim = photos.agent_simulator("duo")
    udid = sim["udid"]
    others = photos.others_booted(udid)
    if others:
        photos.die("refused: another simulator is booted: " + ", ".join(d["name"] for d in others))
    summary = []
    try:
        if sim["state"] != "Booted":
            ctl("boot", udid)
        ctl("bootstatus", udid, "-b", timeout=600)
        ctl("uninstall", udid, photos.BUNDLE, check=False)
        ctl("install", udid, app)
        # Open flat, so the app is on the inner display; the first launch puts the app in front before it unfolds.
        first = launch(udid, os.path.join(out, "first.console.txt"))
        time.sleep(4)
        photos.set_pose(udid, "flat-landscape")
        time.sleep(1)
        first.stop()
        for name in names:
            kind, what, more, *poses = CASES[name]
            log = os.path.join(out, f"{name}.console.txt")
            say(f"{name}: {what} {' '.join(more)}")
            if kind == "test":
                c = launch(udid, log, "-SillFrameTest", what, *more)
                c.wait_for(r"frametest: Done", 600)
                lines = [l.split("frametest: ", 1)[1] for l in c.lines if re.search(r"frametest: ([A-Z] |\d+x|Done|.*Hz at most)", l)]
                ctl("io", udid, "screenshot", "--type=png", "--display=primary-1", os.path.join(out, f"{name}.png"), check=False)
                c.stop()
            else:
                f = Follow([feed, "0", *what.split()], os.path.join(out, f"{name}.feed.txt"))
                m = f.wait_for(r"listening on 127\.0\.0\.1:(\d+)", 300)
                if not m:
                    say(f"{name}: the feed never listened: {f.lines[-1:]}")
                    f.stop()
                    continue
                c = launch(udid, log, "-SillConnect", f"127.0.0.1:{m.group(1)}", "-SillFrameLog", "1", "-SillStats", "full", *more)
                if not f.wait_for(r"the device: ", 40):
                    say(f"{name}: the device reported nothing")
                began, share = time.time(), None
                pid = app_pid(udid)
                for at, pose in (poses[0] if poses else []):
                    time.sleep(max(0, began + at - time.time()))
                    c.log.write(f"-- {pose}\n")
                    c.lines.append(f"-- {pose}")
                    photos.set_pose(udid, pose)
                if not poses:
                    time.sleep(4)
                    share = cpu(pid, 6) if pid else None
                ctl("io", udid, "screenshot", "--type=png", "--display=primary-1", os.path.join(out, f"{name}.png"), check=False)
                f.wait_for(r"frames sent in", 120)
                time.sleep(0.5)
                c.stop()
                f.stop()
                lines = [l[6:] for l in f.lines if re.search(r"KB \(|frames sent|viewport", l)]
                # The seconds in the middle of the session, as the app's console and the feed's both have them.
                app_lines = [l for l in c.lines if l.startswith("frames: ")][2:-1]
                device = [l for l in f.lines if "the device: " in l][2:-1]
                if app_lines:
                    lines.append(f"the app, {len(app_lines)} seconds, one of the middle: {app_lines[len(app_lines) // 2]}")
                    if poses:
                        lines += [f"  {l}" for l in c.lines if l.startswith(("-- ", "frames: ", "screen clock: "))]
                    for label, pattern in (("came", r"frames: (\d+) came"), ("shown", r", (\d+) shown"), ("dropped", r", (\d+) dropped"), ("overtaken", r", (\d+) overtaken"), ("repeated", r", (\d+) repeated"), ("held", r", (\d+) held"),
                                           ("screen Hz", r"screen (\d+) Hz"), ("decoded in ms", r"decoded in ([\d.]+) ms"), ("decoded worst", r"decoded in [\d.]+ ms \(worst ([\d.]+)"),
                                           ("arriving to shown ms", r"shown in ([\d.]+) ms"), ("arriving to shown worst", r"shown in [\d.]+ ms \(worst ([\d.]+)")):
                        v = [float(g[0]) for g in numbers(app_lines, pattern)]
                        if v:
                            lines.append(f"  {label}: median {middle(v):g}, low {min(v):g}, high {max(v):g}")
                if device:
                    lines.append(f"the last report: {device[-1][6:]}")
                if share is not None:
                    lines.append(f"the app's CPU: {share:.1f}% of a core")
            for l in lines:
                say(f"  {l}")
            summary += [name] + [f"  {l}" for l in lines]
    finally:
        subprocess.run(["xcrun", "simctl", "shutdown", udid], capture_output=True, timeout=120)
        say("the simulator is shut down")
        with open(os.path.join(out, "summary.txt"), "w") as s:
            s.write("\n".join(summary) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
