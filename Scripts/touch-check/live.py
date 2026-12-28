#!/usr/bin/env python3
"""TEST ONLY: a device's fingers (native touch, kind 57) against synthetic test hosts on loopback. Each case starts
.build/release/SillHost --synthetic with SILL_TEST_LOOPBACK, SILL_TEST_SOFTWARE_ENCODER, SILL_TEST_NO_ROUTER,
SILL_TEST_NO_SCREEN and SILL_TEST_LOCK_IGNORE_MAC, and SILL_TEST_NATIVE_TOUCH, so the host makes no touchscreen
(VirtualTouchscreen never does on a synthetic host): it prints each report it would hand macOS. The test client
(Scripts/sillclient.py --raw57) shows the test pattern and plays fingers. Every host runs under a minute. Prints a verdict
per rule; exits 1 on any FAIL.

    python3 -I Scripts/touch-check/live.py OUT      OUT new or empty

fingers: the list says 1, then 2 once a device asks; a tap, a pinch, a finger taken back and one never lifted (the Mac takes
it back after 0.7 s) reach the touchscreen as the rules say; it goes when the device stops asking.
gone: the device leaves with a finger down: taken back, then the touchscreen removed.
refuse: macOS turns the touchscreen away: the list says 0, the log says why, and no report is made.
cannot: a build that can't: 0 and why.
off: without the hook, as every Mac today: the list says nothing, and kind 57 changes nothing and is said to be refused, once.
locked: at the lock screen native touch stays (Noah, 2026-12-25): the lists still say it, and the finger down as the lock
comes is taken back.
top, topclick, toplights, topunread, topcure, topactivate: a finger at a window's top (SILL_TEST_TITLE_BAR; the test pattern is the window), for each
hidden choice: a touch as any other and a line of what macOS says after it; a mouse's press, drag, right click and release
instead (posted nowhere: SILL_TEST_INPUT_LOG prints them), and two fingers still touches; the window's own three buttons still
touches with that choice, and clicks where they could not be read; a click in the menu bar after the
tap; another app made active, which is only printed."""
import json, os, re, signal, subprocess, sys, threading, time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
HOST = os.path.join(ROOT, ".build/release/SillHost")
CLIENT = os.path.join(ROOT, "Scripts/sillclient.py")
BASE_ENV = {"SILL_TEST_LOOPBACK": "1", "SILL_TEST_SOFTWARE_ENCODER": "1", "SILL_TEST_NO_ROUTER": "1", "SILL_TEST_NO_SCREEN": "1",
            "SILL_TEST_LOCK_IGNORE_MAC": "1"}
verdicts = []


def asked(said):
    """What the lists said from the first 1 on: before anything streams a list says 0 (nothing is shown yet), which the
    gate's first run, 2026-12-25, showed and its first expectations had left out."""
    return said[said.index(1):] if 1 in said else said


def verdict(ok, what):
    verdicts.append(ok)
    print(("ok   " if ok else "FAIL ") + what, flush=True)


def play(out, label, seconds, frames, env, during=None, more=()):
    """One host and one client showing the test pattern; `frames`: (T, TouchFrame). The host's lines and the client's text."""
    lines = []
    e = {**{k: v for k, v in os.environ.items() if not k.startswith("SILL_")}, **BASE_ENV, **env}
    host = subprocess.Popen(["nice", "-n", "10", HOST, "--synthetic"], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=e,
                            start_new_session=True, text=True, bufsize=1)
    threading.Thread(target=lambda: lines.extend(l.rstrip("\n") for l in host.stdout), daemon=True).start()
    try:
        port = None
        for _ in range(100):
            time.sleep(0.1)
            r = subprocess.run(["lsof", "-nP", "-a", "-p", str(host.pid), "-iTCP", "-sTCP:LISTEN"], capture_output=True, text=True).stdout
            if re.search(r"(\*|\[::\]|0\.0\.0\.0):\d+ \(LISTEN\)", r): raise SystemExit(f"{label}: a listener not on loopback")
            found = re.findall(r"127\.0\.0\.1:(\d+) \(LISTEN\)", r)
            if found: port = found[0]; break
        if port is None: raise SystemExit(f"{label}: no listening port: {lines[-5:]}")
        args = [f"--raw57={json.dumps(f).encode().hex()}@{t}" for t, f in frames] + list(more)
        if during: threading.Thread(target=during, daemon=True).start()
        c = subprocess.run([sys.executable, "-I", CLIENT, port, str(seconds), "desktop", *args], capture_output=True, text=True,
                           timeout=seconds + 30, env=e)
        time.sleep(1)
    finally:
        os.killpg(host.pid, signal.SIGTERM)
        try: host.wait(3)
        except subprocess.TimeoutExpired: os.killpg(host.pid, signal.SIGKILL); host.wait()
    text = c.stdout + c.stderr
    open(os.path.join(out, label + ".host.log"), "w").write("\n".join(lines) + "\n")
    open(os.path.join(out, label + ".client.log"), "w").write(text)
    said = [int(v) for v in re.findall(r"nativeTouch=(\d)", text)]
    said = [v for i, v in enumerate(said) if i == 0 or v != said[i - 1]]
    return lines, text, said


def refused(l): return "Native Touch: a device’s touches are refused" in l
def reports(lines): return [m.group(1) for l in lines for m in [re.search(r"Test touch: report \[(.*)\]", l)] if m]
def f(i, x, y, end=None): return {"id": i, "x": x, "y": y, **({"end": end} if end else {})}


def main():
    if len(sys.argv) != 2: raise SystemExit(__doc__)
    out = sys.argv[1]; os.makedirs(out, exist_ok=True)
    log = {"SILL_TEST_NATIVE_TOUCH": "log"}

    tap = [(3.0, {"touches": [f(1, .25, .5)]}), (3.08, {"touches": [f(1, .25, .5, "up")]})]
    pinch = [(3.5, {"touches": [f(2, .4, .5)]}), (3.55, {"touches": [f(2, .4, .5), f(3, .6, .5)]}), (3.6, {"touches": [f(2, .45, .5), f(3, .55, .5)]}),
             (3.65, {"touches": [f(2, .45, .5, "up"), f(3, .55, .5)]}), (3.7, {"touches": [f(3, .55, .5, "up")]})]
    back = [(4.0, {"touches": [f(4, .1, .1)]}), (4.1, {"touches": [f(4, .1, .1, "cancel")]})]
    left = [(4.5, {"touches": [f(5, .9, .9)]})]
    junk = [(4.2, {"touches": [f(1, .1, .1), f(1, .2, .2)]}), (4.25, {"touches": [f(77, .1, .1)]}), (4.3, {})]
    lines, text, said = play(out, "fingers", 8, [(2.0, {"on": True})] + tap + pinch + back + junk + left + [(6.5, {"on": False})], log, more=["--tap=0.5,0.5@5.8"])
    verdict(asked(said) == [1, 2, 1], f"fingers: the list says 1 once something streams, then 2 once asked, then 1: {said}")
    want = ["1 down 0.2500,0.5000", "1 lifted 0.2500,0.5000",
            "2 down 0.4000,0.5000", "2 down 0.4000,0.5000; 3 down 0.6000,0.5000", "2 down 0.4500,0.5000; 3 down 0.5500,0.5000",
            "2 lifted 0.4500,0.5000; 3 down 0.5500,0.5000", "3 lifted 0.5500,0.5000",
            "4 down 0.1000,0.1000", "4 cancelled 0.1000,0.1000", "4 lifted 0.1000,0.1000",
            "5 down 0.9000,0.9000", "5 cancelled 0.9000,0.9000", "5 lifted 0.9000,0.9000"]
    got = reports(lines)
    verdict(got == want, f"fingers: {len(got)} reports as the rules say" + ("" if got == want else f": {got}"))
    verdict(all(l.endswith("64 bytes") for l in lines if "Test touch: report" in l), "fingers: each report 64 bytes")
    verdict(any("went quiet with a finger down" in l for l in lines), "fingers: the one never lifted is taken back, with a line")
    said_cancelled = [l for l in lines if "was cancelled by the device, so macOS makes no click of it" in l]
    verdict(len(said_cancelled) == 1, f"fingers: the one the device cancelled is said, once, and no other: {said_cancelled}")
    verdict(sum("Test touch: touchscreen for display" in l for l in lines) == 1 and sum("Test touch: touchscreen removed" in l for l in lines) == 1, "fingers: one touchscreen, made and removed")

    asks = [l.split("Native Touch: ", 1)[1] for l in lines if re.search(r"Native Touch: .* asks for it|Native Touch: the touchscreen is gone", l)]
    verdict(len(asks) == 3 and asks[0].endswith(" asks for it.") and "no longer asks for it" in asks[1] and asks[2] == "the touchscreen is gone: no device asks for it now.",
            f"fingers: the log says who asks, who no longer does, and that the touchscreen is gone, once each: {asks}")
    clicks = sum(int(n) for l in lines for n in re.findall(r"touch\.asPointer (\d+)", l))
    verdict(clicks == 1, f"fingers: a click sent as the mouse's while it asks is counted: {clicks}")

    lines, text, said = play(out, "gone", 4, [(2.0, {"on": True}), (3.8, {"touches": [f(1, .5, .5)]})], log)
    got = reports(lines); order = [l for l in lines if l.startswith("Test touch: report") or l.startswith("Test touch: touchscreen removed")]
    verdict(got == ["1 down 0.5000,0.5000", "1 cancelled 0.5000,0.5000", "1 lifted 0.5000,0.5000"] and order[-1:] == ["Test touch: touchscreen removed"],
            f"gone: taken back, then the touchscreen removed: {got}")

    lines, text, said = play(out, "refuse", 5, [(2.0, {"on": True}), (3.0, {"touches": [f(1, .5, .5)]}), (3.1, {"touches": [f(1, .5, .5, "up")]})], {"SILL_TEST_NATIVE_TOUCH": "refuse"})
    verdict(asked(said) == [1, 0] and reports(lines) == [], f"refuse: the list says 1, then 0, and no report is made: {said}")
    verdict(sum("macOS did not take the touchscreen" in l for l in lines) == 1, "refuse: the log says why, once")

    lines, text, said = play(out, "cannot", 4, [(2.0, {"on": True})], {"SILL_TEST_NATIVE_TOUCH": "cannot"})
    verdict(said == [0] and any("does not carry Apple" in l for l in lines), f"cannot: the list says 0, and the log why: {said}")

    lines, text, said = play(out, "off", 5, [(2.0, {"on": True}), (3.0, {"touches": [f(1, .5, .5)]})], {})
    verdict(said == [] and not any("touch" in l.lower() and "Test hook" not in l for l in lines if ("Test touch" in l or "Native Touch" in l) and not refused(l)), "off: nothing said, nothing made")
    verdict(sum(map(refused, lines)) == 1, "off: the log says once that the touches are refused")
    verdict("windowList" in text or "list" in text, "off: the session goes on")

    flag = os.path.join(out, "locked.flag")
    def lock(): time.sleep(5.2); open(flag, "w").write("1")
    held = [(round(3.0 + .1 * k, 2), {"touches": [f(1, .5, .5)]}) for k in range(50)]
    lines, text, said = play(out, "locked", 9, [(2.0, {"on": True})] + held, {**log, "SILL_TEST_LOCKED_FILE": flag}, during=lock)
    lists = [l for l in text.splitlines() if "locked=1" in l]
    got = reports(lines)
    verdict(bool(lists) and all("nativeTouch=" in l for l in lists), f"locked: its lists still say it ({len(lists)} locked lists)")
    verdict(got == ["1 down 0.5000,0.5000", "1 cancelled 0.5000,0.5000", "1 lifted 0.5000,0.5000"],
            f"locked: the finger down as the lock comes is taken back, and counts for nothing until it leaves: {got}")

    def mouse(lines): return [re.sub(r" delta .*", "", m.group(1)) for l in lines for m in [re.search(r"Test input: ((?:left|right) mouse .*)", l)] if m]
    def lines_of(lines, text): return [l for l in lines if text in l]
    top = [(3.0, {"touches": [f(1, .5, .02)]}), (3.08, {"touches": [f(1, .5, .02, "up")]})]
    below = [(3.6, {"touches": [f(2, .5, .5)]}), (3.68, {"touches": [f(2, .5, .5, "up")]})]
    touched = ["1 down 0.5000,0.0200", "1 lifted 0.5000,0.0200"]; under = ["2 down 0.5000,0.5000", "2 lifted 0.5000,0.5000"]
    keys = {**log, "SILL_TEST_INPUT_LOG": "1"}

    lines, text, said = play(out, "top", 6, [(2.0, {"on": True})] + top + below, keys)
    verdict(reports(lines) == touched + under and mouse(lines) == [], f"top: with nothing set a tap there is a touch, and nothing is clicked: {reports(lines)} {mouse(lines)}")
    said_after = lines_of(lines, "Native Touch: after a ")
    verdict(len(said_after) == 1 and "after a tap 19 pt under Test App's top: macOS says buttons down: none (session)" in said_after[0], f"top: one line of what macOS says after it, none for the tap below: {said_after}")
    verdict(len(lines_of(lines, "in the top 52 pt of a window: touch; after a tap there: off.")) == 1, "top: the choices are said once")

    drag = [(4.2, {"touches": [f(3, .5, .02)]}), (4.3, {"touches": [f(3, .6, .1)]}), (4.4, {"touches": [f(3, .6, .1, "up")]})]
    hold = [(4.8, {"touches": [f(4, .4, .02)]}), (5.4, {"touches": [f(4, .4, .02, "up")]})]
    two = [(5.8, {"touches": [f(5, .4, .02)]}), (5.85, {"touches": [f(5, .4, .02), f(6, .6, .02)]}), (5.95, {"touches": [f(5, .4, .02, "up"), f(6, .6, .02, "up")]})]
    lines, text, said = play(out, "topclick", 8, [(2.0, {"on": True})] + top + below + drag + hold + two, {**keys, "SILL_TEST_TITLE_BAR": "click"})
    verdict(reports(lines) == under + ["5 down 0.4000,0.0200; 6 down 0.6000,0.0200", "5 lifted 0.4000,0.0200; 6 lifted 0.6000,0.0200"],
            f"topclick: only the tap below and the two fingers are touches: {reports(lines)}")
    want = ["left mouse down (none) at 756,19", "left mouse up (none) at 756,19", "left mouse down (none) at 756,19", "left mouse drag (none) at 907,95",
            "left mouse up (none) at 907,95", "right mouse down (none) at 605,19", "right mouse up (none) at 605,19"]
    verdict(mouse(lines) == want, "topclick: a tap, a drag and a hold are the mouse's" + ("" if mouse(lines) == want else f": {mouse(lines)}"))
    went = [l.split("went as a ")[1] for l in lines_of(lines, "went as a ")]
    verdict(went == ["click.", "drag.", "right click."], f"topclick: a line for each: {went}")

    # The test pattern's three buttons are Chrome's: 16 points wide at 12, 35 and 58 across and 12.5 down.
    spots = [round(x / 1512, 4) for x in (20, 43, 66, 100)]
    taps = [t for i, x in enumerate(spots) for t in [(3.0 + .5 * i, {"touches": [f(i + 1, x, .02)]}), (3.08 + .5 * i, {"touches": [f(i + 1, x, .02, "up")]})]]
    lines, text, said = play(out, "toplights", 7, [(2.0, {"on": True})] + taps, {**keys, "SILL_TEST_TITLE_BAR": "click,52,off,buttons"})
    want = [f"{i + 1} {w} {x:.4f},0.0200" for i, x in enumerate(spots[:3]) for w in ("down", "lifted")]
    verdict(reports(lines) == want, f"toplights: a tap on each of the three buttons is a touch, the one beside them is not: {reports(lines)}")
    verdict(mouse(lines) == ["left mouse down (none) at 100,19", "left mouse up (none) at 100,19"], f"toplights: which is a click, the only one: {mouse(lines)}")
    named = [m.group(1) for l in lines for m in [re.search(r"after a tap 19 pt under Test App's top, on its (\S+) button: macOS says", l)] if m]
    verdict(named == ["close", "minimize", "zoom"], f"toplights: the line after each says which: {named}")

    lines, text, said = play(out, "topunread", 5, [(2.0, {"on": True})] + taps[:2], {**keys, "SILL_TEST_TITLE_BAR": "click,52,off,unread"})
    verdict(reports(lines) == [] and mouse(lines) == ["left mouse down (none) at 20,19", "left mouse up (none) at 20,19"] and
            len(lines_of(lines, "went as a click; where the window's buttons are could not be read.")) == 1, f"topunread: buttons that could not be read: a click, and the log says so: {mouse(lines)}")

    lines, text, said = play(out, "topcure", 6, [(2.0, {"on": True})] + top + below, {**keys, "SILL_TEST_TITLE_BAR": "touch,52,click"})
    verdict(reports(lines) == touched + under and mouse(lines) == ["left mouse down (none) at 380,17", "left mouse up (none) at 380,17"],
            f"topcure: the tap is a touch, then one click in the menu bar, none after the tap below: {mouse(lines)}")
    verdict(len(lines_of(lines, "a click in the menu bar at 380,17 after the tap 19 pt under Test App's top")) == 1, "topcure: and its line")

    lines, text, said = play(out, "topactivate", 6, [(2.0, {"on": True})] + top + below, {**keys, "SILL_TEST_TITLE_BAR": "touch,52,activate"})
    verdict(reports(lines) == touched + under and mouse(lines) == [] and len(lines_of(lines, "would make Finder active, then Test App again")) == 1, "topactivate: the tap is a touch, and no click")

    print(f"{sum(verdicts)} of {len(verdicts)} ok")
    return 0 if all(verdicts) else 1


sys.exit(main())
