#!/usr/bin/env python3
"""The latency test (docs/latency-plan.md) held against the truth, in the agents' own iPhone Duo simulator: the app's own test
(-SillLatency) in a session with a stand-in Mac on this Mac's loopback (feed.swift) that draws the code live and whose delays and
clock are known.

    Scripts/latency/run.py OUT [--repo DIR] [--commit REV] [--app PATH] [case ...]

Only inside slot A of the heavy lock, as every simulator run is (Scripts/frame-check/run.py, whose parts it uses, says the rest).
It proves the arithmetic, the code's reading and the hooks; the milliseconds themselves are a simulator's and say nothing of a
device's. Everything goes to OUT: each case's console, the feed's, a still of the result, and summary.txt with a verdict a line."""
import importlib.util
import os
import re
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("frame_check_run", os.path.join(os.path.dirname(HERE), "frame-check", "run.py"))
fc = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fc)
photos = fc.photos

# name: (hold ms, wire ms, skew s)
CASES = {
    "plain": (40, 0, 0),
    "far": (40, 6, 4321.5),          # a clock over an hour ahead, 6 ms each way
    "behind": (60, 2, -86400.25),
}


def say(text):
    print(f"latency-check: {text}", flush=True)


def judge(lines, feed, hold, wire, taps):
    """[(passed, words)] for the test's lines against the feed's last."""
    text, out = "\n".join(lines), []

    def want(ok, words):
        out.append((bool(ok), words))

    def num(pattern, where=text):
        m = re.search(pattern, where)
        return float(m.group(1)) if m else None
    truth = num(r"drawn to stamped ([\d.]+) ms", feed)
    error = num(r"known to ±([\d.]+) ms")
    want(error is not None and error <= wire + 2.5, f"the clocks' error ±{error} ms for {wire} ms each way")
    want("clocks moved" not in text, "the clocks did not move")
    error = (error or 0) + 0.5
    own = re.search(r"Sill’s renderer: ([\d.]+) ms from drawn to shown.*?; (\d+) pictures(?:, (\d+) not read)?\)\n(.*)", text)
    want(own, "Sill's renderer measured")
    if own:
        whole, count, unread, parts = float(own.group(1)), int(own.group(2)), int(own.group(3) or 0), own.group(4)
        refresh, mac, way = (num(p, parts) for p in (r"refresh ([\d.]+)", r"encoded ([\d.]+)", r"on its way (-?[\d.]+)"))
        decode, screen = num(r"decoded ([\d.]+)", parts), num(r"to the screen ([\d.]+)", parts)
        want(count >= 100 and unread == 0, f"{count} pictures, {unread} not read")
        want(refresh == 4.0, f"to the refresh {refresh} (true 4.0)")
        want(mac is not None and truth is not None and abs(mac + 4 - truth) <= 0.6, f"captured and encoded {mac} (true {None if truth is None else round(truth - 4, 1)})")
        want(way is not None and -error <= way - wire <= error + 3, f"on its way {way} (true {wire} and the loopback's)")
        want("(7.0 of it from capture to encoded)" in parts, "the Mac's own figure beside it")
        if None not in (refresh, mac, way, decode, screen):
            total = refresh + mac + way + decode + screen
            want(abs(total - whole) <= 6, f"the whole {whole}, its parts {total:.1f} together")
    layer = re.search(r"iOS’s layer: ([\d.]+) ms from drawn to shown", text)
    said = "iOS did not say" in text
    want(layer or said, f"iOS's layer: {layer.group(1) + ' ms' if layer else 'the simulator does not say what it shows, and the test says so'}")
    tap = re.search(r"A tap: ([\d.]+) ms.*?; (\d+) taps\).*\n(.*)", text)
    want(tap and int(tap.group(2)) >= taps - 1, f"taps: {tap.group(2) if tap else 'none'} of {taps}")
    if tap:
        click, drawn = num(r"to the click on the Mac (-?[\d.]+)", tap.group(3)), num(r"to the answer drawn ([\d.]+)", tap.group(3))
        want(-error <= click - wire <= error + 8, f"to the click {click} (true {wire} and the loopback's)")
        said = num(r"each drawn after ([\d.]+)", feed)
        want(drawn <= 20, f"to the answer drawn {drawn} (the feed says {said})")
    return out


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
    feed = os.path.join(repo, ".build/latency/feed")
    if not os.path.exists(feed):
        photos.run([os.path.join(HERE, "build.sh"), "feed"])
    udid_of = photos.agent_simulator("duo")
    udid = udid_of["udid"]
    others = photos.others_booted(udid)
    if others:
        photos.die("refused: another simulator is booted: " + ", ".join(d["name"] for d in others))
    summary, failed = [], 0
    try:
        if udid_of["state"] != "Booted":
            fc.ctl("boot", udid)
        fc.ctl("bootstatus", udid, "-b", timeout=600)
        fc.ctl("uninstall", udid, photos.BUNDLE, check=False)
        fc.ctl("install", udid, app)
        first = fc.launch(udid, os.path.join(out, "first.console.txt"))     # in front before it unfolds
        time.sleep(4)
        photos.set_pose(udid, "flat-landscape")
        time.sleep(1)
        first.stop()
        for name in names:
            hold, wire, skew = CASES[name]
            taps = 6
            f = fc.Follow([feed, "0", "1402x850", "60", "75", "--hold", str(hold), "--wire", str(wire), "--skew", str(skew)], os.path.join(out, f"{name}.feed.txt"))
            m = f.wait_for(r"listening on 127\.0\.0\.1:(\d+)", 120)
            if not m:
                say(f"{name}: the feed never listened: {f.lines[-1:]}")
                f.stop()
                failed += 1
                continue
            c = fc.launch(udid, os.path.join(out, f"{name}.console.txt"), "-SillConnect", f"127.0.0.1:{m.group(1)}",
                          "-SillLatency", "1", "-SillLatencySeconds", "5", "-SillLatencyTaps", str(taps))
            done = c.wait_for(r"latency: Done", 90)
            time.sleep(1)
            fc.ctl("io", udid, "screenshot", "--type=png", "--display=primary-1", os.path.join(out, f"{name}.png"), check=False)
            f.wait_for(r"feed: \d+ pictures sent", 90)
            time.sleep(0.5)
            c.stop()
            f.stop()
            lines = [l.split("latency: ", 1)[1] for l in c.lines if "latency: " in l]
            verdicts = judge(lines, "\n".join(f.lines), hold, wire, taps) if done else [(False, "the test never finished")]
            summary.append(f"{name}: hold {hold} ms, {wire} ms each way, the Mac's clock {skew:+} s")
            summary += [f"  {l}" for l in lines] + [f"  {l}" for l in f.lines if "pictures sent" in l]
            summary += [f"  {'pass' if ok else 'FAIL'}  {w}" for ok, w in verdicts]
            failed += sum(not ok for ok, _ in verdicts)
    finally:
        fc.subprocess.run(["xcrun", "simctl", "shutdown", udid], capture_output=True, timeout=120)
        summary.append(f"latency-check: {'every verdict passed' if not failed else f'{failed} FAILED'}")
        with open(os.path.join(out, "summary.txt"), "w") as s:
            s.write("\n".join(summary) + "\n")
        print("\n".join(summary), flush=True)
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
