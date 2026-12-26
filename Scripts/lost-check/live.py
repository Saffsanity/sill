#!/usr/bin/env python3
"""TEST ONLY: a device's input that goes nowhere (LostInput; docs/BUILD-AND-RUN.md, "Where input goes nowhere") against
synthetic test hosts on loopback: each way a test host can drop something is played, its counter must say how often in the
log's one line a second, and its line must come once. Each case starts .build/release/SillHost --synthetic with
SILL_TEST_LOOPBACK, SILL_TEST_SOFTWARE_ENCODER, SILL_TEST_NO_ROUTER, SILL_TEST_NO_SCREEN and SILL_TEST_LOCK_IGNORE_MAC: it
posts nothing, makes no touchscreen and runs under half a minute. Prints a verdict per rule; exits 1 on any FAIL.

    python3 -I Scripts/lost-check/live.py OUT      OUT new or empty

keys: what cannot be read, a kind and a key nobody knows, the rest of a pinch that never began, gestures, a keyboard's language,
a Pencil's lift without its landing, and touches to a Mac without Native Touch.
nowhere: nothing streams: moves are counted alone, a click says so.
asleep: a press on a display asleep, and its release.
touch: fingers before the touchscreen is there, at rest, taken back as they go quiet; two unreadable messages.
two: another device's Pencil and fingers while one draws and touches.

What no test host can drop, and Tests/checks/lost-input alone holds: whatever needs a real window (in.away, in.switched, every
win.forward…, touch.covered, touch.held), macOS itself (in.noEvent, in.noAccessibility, touch.noScreen, touch.reportFailed,
pad.noDevice, pad.reportFailed), a finger off the test pattern (touch.outside), a number JSON cannot carry (in.notFinite) and
five controllers (pad.tooMany)."""
import json, os, re, signal, subprocess, sys, threading, time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
HOST = os.path.join(ROOT, ".build/release/SillHost")
CLIENT = os.path.join(ROOT, "Scripts/sillclient.py")
BASE_ENV = {"SILL_TEST_LOOPBACK": "1", "SILL_TEST_SOFTWARE_ENCODER": "1", "SILL_TEST_NO_ROUTER": "1", "SILL_TEST_NO_SCREEN": "1",
            "SILL_TEST_LOCK_IGNORE_MAC": "1"}
verdicts = []


def verdict(ok, what):
    verdicts.append(ok)
    print(("ok   " if ok else "FAIL ") + what, flush=True)


def pointer(out, label):
    """What gives a synthetic host a place for input: a scripted pointer, at rest on the test pattern. The dry run logs what it would post."""
    path = os.path.join(out, label + "-pointer"); open(path, "w").write("0 756 474\n")
    return {"SILL_TEST_POINTER_PATH": path, "SILL_TEST_INPUT_LOG": "1"}


def play(out, label, seconds, clients, env=None):
    """One host and its clients at once, each (source, arguments). The host's lines, and its counters summed."""
    lines = []
    e = {**{k: v for k, v in os.environ.items() if not k.startswith("SILL_")}, **BASE_ENV, **(env or {})}
    host = subprocess.Popen(["nice", "-n", "10", HOST, "--synthetic"], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=e,
                            start_new_session=True, text=True, bufsize=1)
    threading.Thread(target=lambda: lines.extend(l.rstrip("\n") for l in host.stdout), daemon=True).start()
    said = []
    try:
        port = None
        for _ in range(100):
            time.sleep(0.1)
            r = subprocess.run(["lsof", "-nP", "-a", "-p", str(host.pid), "-iTCP", "-sTCP:LISTEN"], capture_output=True, text=True).stdout
            if re.search(r"(\*|\[::\]|0\.0\.0\.0):\d+ \(LISTEN\)", r): raise SystemExit(f"{label}: a listener not on loopback")
            found = re.findall(r"127\.0\.0\.1:(\d+) \(LISTEN\)", r)
            if found: port = found[0]; break
        if port is None: raise SystemExit(f"{label}: no listening port: {lines[-5:]}")
        running = [subprocess.Popen([sys.executable, "-I", CLIENT, port, str(seconds), source, *args], stdout=subprocess.PIPE,
                                    stderr=subprocess.STDOUT, text=True, env=e) for source, args in clients]
        for c in running: said.append(c.communicate(timeout=seconds + 30)[0])
        time.sleep(2.5)         # the last second's line
    finally:
        os.killpg(host.pid, signal.SIGTERM)
        try: host.wait(3)
        except subprocess.TimeoutExpired: os.killpg(host.pid, signal.SIGKILL); host.wait()
    open(os.path.join(out, label + ".host.log"), "w").write("\n".join(lines) + "\n")
    for i, text in enumerate(said): open(os.path.join(out, f"{label}.client{i}.log"), "w").write(text)
    counts = {}
    for l in lines:
        m = re.search(r"\[1s\] (.*) · \d+ clients?$", l)
        for name, n in re.findall(r"(\S+) (\d+)(?=  |$)", m.group(1)) if m else []: counts[name] = counts.get(name, 0) + int(n)
    return lines, counts


def expect(label, lines, counts, wanted):
    """`wanted`: counter: (how often, or None for at least once; how its line begins, or None for no line)."""
    for name, (n, head) in wanted.items():
        got = counts.get(name, 0)
        times = sum(head in l for l in lines) if head else 0
        verdict((got == n if n is not None else got > 0) and (not head or times == 1),
                f"{label}: {name} {got}" + (f" (wanted {n})" if n is not None and got != n else "") + (f", said {times} time{'' if times == 1 else 's'}" if head else ""))


def f(i, x, y, end=None): return {"id": i, "x": x, "y": y, **({"end": end} if end else {})}
def fingers(t, *list): return f"--raw57={json.dumps({'touches': [*list]}).encode().hex()}@{t}"
def asks(t): return f"--raw57={json.dumps({'on': True}).encode().hex()}@{t}"
def event(t, e): return f"--input={json.dumps(e)}@{t}"
def pen(t, phase, *at): return f"--raw45={json.dumps({'phase': phase, **({'samples': [{'x': at[0], 'y': at[1]}]} if at else {})})}@{t}"


def main():
    if len(sys.argv) != 2: raise SystemExit(__doc__)
    out = sys.argv[1]; os.makedirs(out, exist_ok=True)

    odd = {"hidUsage": 0xFFF0, "modifiers": 0}
    lines, counts = play(out, "keys", 8, [("desktop", [
        "--junk", event(2.0, {"nonsense": {}}), event(2.1, {"nonsense": {}}),
        event(2.2, {"key": {**odd, "down": True}}), event(2.3, {"key": {**odd, "down": False}}),
        event(2.4, {"magnify": {"_0": "changed", "x": .5, "y": .5, "amount": .1}}),
        event(2.6, {"inputSource": {"language": "en"}}), pen(2.7, "up", .5, .5),
        '--raw28={"gesture":"spin","fingers":3}@3.0',
        *[f'--raw28={{"gesture":"spin","fingers":3}}@{t}' for t in (5.0, 5.05, 5.1, 5.15, 5.2, 5.25)],
        fingers(6.0, f(1, .5, .5)), fingers(6.1, f(1, .5, .5, "up"))])], pointer(out, "keys"))
    expect("keys", lines, counts, {
        "in.unknownKind": (2, None), "in.undecodable": (2, "Input: a device sent something this Mac could not read"),
        "in.unknownKey": (2, "Keys: a device sent a key"), "in.pinchClosed": (1, "Pinch: the rest of a pinch"),
        "in.inputSourceNothing": (1, None), "in.penNothing": (1, None), "in.gestureNothing": (5, None), "in.gestureTooMany": (2, None),
        "touch.refused": (2, "Native Touch: a device’s touches are refused")})

    lines, counts = play(out, "nowhere", 6, [("none", ["--move=0.4,0.4@2", "--move=0.5,0.5@2.5", "--tap=0.5,0.5@3.5"])])
    before = [l for l in lines[:next((i for i, l in enumerate(lines) if "nothing streams right now" in l), 0)] if "in.noPlace" in l]
    expect("nowhere", lines, counts, {"in.noPlace": (None, "Input: nothing streams right now")})
    verdict(len(before) >= 1, "nowhere: the moves before it were counted and said nothing")

    flag = os.path.join(out, "asleep.flag"); open(flag, "w").write("1")
    lines, counts = play(out, "asleep", 5, [("desktop", ["--tap=0.5,0.5@3"])], {"SILL_TEST_DISPLAY_ASLEEP": flag})
    expect("asleep", lines, counts, {"disp.heldPress": (1, None), "disp.heldRelease": (1, None)})

    log = {"SILL_TEST_NATIVE_TOUCH": "log"}
    junk = json.dumps({"touches": [f(77, .1, .1)]}).encode().hex()
    lines, counts = play(out, "touch", 8, [("desktop", [
        fingers(2.0, f(1, .5, .5)), fingers(2.1, f(1, .6, .5)), fingers(2.2, f(1, .6, .5, "up")), asks(2.5),
        fingers(4.0, f(2, .5, .5)), fingers(4.1, f(2, .5, .5)), fingers(4.2, f(2, .5, .5, "up")),
        f"--raw57={junk}@4.5", f"--raw57={junk}@4.6", fingers(5.0, f(3, .5, .5))])], log)
    expect("touch", lines, counts, {
        "touch.frames": (7, None), "touch.notReady": (1, "Native Touch: touches are held back: the touchscreen for this display is not ready yet."),
        "touch.barred": (2, "Native Touch: a touch counts for nothing until"), "touch.same": (1, None),
        "touch.skipped": (2, "Native Touch: a device’s touches could not be read"), "touch.takenBack": (1, None)})

    hold = [fingers(round(4.0 + .3 * k, 1), f(1, .3, .3)) for k in range(8)]
    lines, counts = play(out, "two", 9, [
        ("desktop", [asks(2.5), *hold, pen(4.0, "down", .3, .3), pen(6.8, "up", .3, .3)]),
        ("desktop", [asks(2.5), fingers(5.0, f(1, .7, .7)), fingers(5.1, f(1, .7, .7, "up")), pen(5.0, "down", .7, .7), pen(5.1, "up", .7, .7)])], {**log, **pointer(out, "two")})
    expect("two", lines, counts, {"touch.otherDevice": (1, "Native Touch: another device has its fingers down"), "touch.barred": (None, None),
                                  "in.penOther": (2, "Apple Pencil: another device is drawing")})

    print(f"{sum(verdicts)} of {len(verdicts)} ok")
    return 0 if all(verdicts) else 1


sys.exit(main())
