#!/usr/bin/env python3
"""TEST ONLY (docs/steps/2026-12-20-game-touch.md): what the Mac would post for a device's touches, and when. One
synthetic CLI host on loopback (the software encoder, no router, no screen, this Mac's own lock ignored: never this
Mac's screen, encoder, keyboard or pointer) with the dry run's input log (SILL_TEST_INPUT_LOG) and a scripted pointer,
so a test client's input lands. A test client (sillclient.py) sends what a device sends, each gesture at its own
second: a Direct Touch tap as a device before this branch sends it (move, down and up together, as the finger lifts)
and as this branch's sends it (a move as the finger lands, then the tap 100 ms later), a Trackpad tap (down and up
together), a latched modifier around a Trackpad tap, Hold, Then Drag (the hold's move, then the down and the first
drag together, three drags, the lift), a hold lifted in place (a right click at the lift), a double tap, and a quick
touch-and-drag (a scroll). Prints each gesture's events with their milliseconds from its first, read from the host's
own lines (each "Test input:" line's ", +N ms", the time since the event before it, where the host prints one; else
the time the line was read), then one verdict per rule of ButtonHold and PointerDelta. Nothing is posted; the host is
killed at the end, under a minute after it started.

    Scripts/click-check/live.py OUT [HOST]

HOST is .build/release/SillHost unless given (a build of main shows what the Mac posted before). Exits 1 when a
verdict fails."""
import os, re, signal, subprocess, sys, threading, time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
CLIENT = os.path.join(ROOT, "Scripts/sillclient.py")
BASE_ENV = {"SILL_TEST_LOOPBACK": "1", "SILL_TEST_SOFTWARE_ENCODER": "1", "SILL_TEST_NO_ROUTER": "1", "SILL_TEST_NO_SCREEN": "1",
            "SILL_TEST_LOCK_IGNORE_MAC": "1", "SILL_TEST_INPUT_LOG": "1"}
verdicts = []


def verdict(ok, what):
    verdicts.append((ok, what))
    print(("ok   " if ok else "FAIL ") + what, flush=True)


def ptr(action, x, y, at):
    return '--input={"pointer":{"_0":"%s","x":%s,"y":%s}}@%s' % (action, x, y, at)


def key(usage, down, modifiers, at):
    return '--input={"key":{"hidUsage":%d,"down":%s,"modifiers":%d}}@%s' % (usage, "true" if down else "false", modifiers, at)


SHIFT = 1 << 17
# Each gesture: its name, its first second (the client's clock), and what the device sends.
GESTURES = [
    ("tap, a device before", 1.0, ["--tap=0.30,0.30@1.0"]),
    ("tap, this branch's device", 2.0, ["--move=0.50,0.50@2.0", "--tap=0.50,0.50@2.1"]),
    ("trackpad tap", 3.0, [ptr("leftDown", 0.5, 0.5, 3.0), ptr("leftUp", 0.5, 0.5, 3.0)]),
    ("trackpad shift-tap (latched)", 4.0, [key(0xE1, True, SHIFT, 4.0), ptr("leftDown", 0.5, 0.5, 4.0), ptr("leftUp", 0.5, 0.5, 4.0),
                                            key(0xE1, False, 0, 4.0)]),
    ("hold, then drag", 5.0, ["--move=0.20,0.60@5.0", ptr("leftDown", 0.20, 0.60, 5.45), ptr("move", 0.21, 0.60, 5.45),
                              ptr("move", 0.25, 0.55, 5.5), ptr("move", 0.30, 0.50, 5.55), ptr("move", 0.35, 0.45, 5.6),
                              ptr("leftUp", 0.35, 0.45, 5.65)]),
    ("hold lifted in place", 6.0, ["--move=0.70,0.70@6.0", ptr("rightDown", 0.70, 0.70, 6.6), ptr("rightUp", 0.70, 0.70, 6.6)]),
    ("double tap", 7.0, ["--tap=0.40,0.40@7.0", "--tap=0.40,0.40@7.15"]),
    ("quick touch-and-drag", 8.0, ['--input={"scrollGesture":{"_0":"began","x":0.5,"y":0.5}}@8.0',
                                   '--input={"scroll":{"x":0.5,"y":0.5,"dx":0,"dy":0.02}}@8.02',
                                   '--input={"scroll":{"x":0.5,"y":0.5,"dx":0,"dy":0.03}}@8.04',
                                   '--input={"scrollGesture":{"_0":"ended","x":0.5,"y":0.5}}@8.06']),
]


def main(out, host):
    os.makedirs(out, exist_ok=True)
    path = os.path.join(out, "pointer"); open(path, "w").write("0 756 474\n")
    env = dict(os.environ); env.update(BASE_ENV); env["SILL_TEST_POINTER_PATH"] = path
    p = subprocess.Popen(["nice", "-n", "10", host, "--synthetic"], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=env,
                         start_new_session=True, text=True, bufsize=1)
    lines = []
    reader = threading.Thread(target=lambda: [lines.append((time.time(), l.rstrip("\n"))) for l in p.stdout], daemon=True); reader.start()
    port = None
    client_t0 = None
    try:
        for _ in range(100):
            time.sleep(0.1)
            r = subprocess.run(["lsof", "-nP", "-a", "-p", str(p.pid), "-iTCP", "-sTCP:LISTEN"], capture_output=True, text=True)
            if re.findall(r"(\*|\[::\]|0\.0\.0\.0):(\d+) \(LISTEN\)", r.stdout): raise SystemExit("a listener not on loopback")
            ports = re.findall(r"127\.0\.0\.1:(\d+) \(LISTEN\)", r.stdout)
            if ports: port = ports[0]; break
        if port is None: raise SystemExit("no listening port")
        args = [a for _, _, sends in GESTURES for a in sends]
        client_t0 = time.time()
        r = subprocess.run([sys.executable, "-I", CLIENT, port, "10", "desktop", *args], capture_output=True, text=True,
                           timeout=60, env={**os.environ, **BASE_ENV})
        open(os.path.join(out, "client.log"), "w").write(r.stdout + r.stderr)
        time.sleep(0.5)
    finally:
        if p.poll() is None:
            os.killpg(p.pid, signal.SIGTERM)
            try: p.wait(3)
            except subprocess.TimeoutExpired: os.killpg(p.pid, signal.SIGKILL); p.wait()
        reader.join(2)
        open(os.path.join(out, "host.log"), "w").write("".join(f"{t - (client_t0 or t):8.3f} {l}\n" for t, l in lines))
    # The client's clock starts as it connects; the first input line tells where gesture 1 fell on the host's.
    posted = [(t, l) for t, l in lines if l.startswith("Test input: ")]
    if not posted:
        verdict(False, "the host printed what it would post"); return 1
    # Each posted line's time: chained from the host's own "+N ms" where it prints one, else the time it was read.
    times, prev = [], None
    for t, l in posted:
        m = re.search(r", \+([\d.]+) ms$", l)
        times.append(prev + float(m.group(1)) / 1000 if (m and prev is not None) else t)
        prev = times[-1]
    stamped = any(re.search(r", \+[\d.]+ ms$", l) for _, l in posted)
    base = posted[0][0] - 1.0     # gesture 1's first event is the client's second 1.0 (read time)
    groups = []
    for name, start, _ in GESTURES:
        g = [(round((tm - base - start) * 1000, 1), re.sub(r"^Test input: ", "", l)) for tm, (_, l) in zip(times, posted)
             if start - 0.2 <= tm - base < start + 0.85]
        groups.append((name, g))
        print(f"\n{name}:")
        for ms, l in g: print(f"  {ms:7.1f} ms  {l}")
    print(f"\n(times from the host's own {'+N ms' if stamped else 'read times'})\n")

    def events(g, word): return [(ms, l) for ms, l in g if word in l]
    def held(g, down, up):
        d, u = events(g, down), events(g, up)
        return (u[0][0] - d[0][0]) if d and u else None
    def deltas(g): return [tuple(map(int, m.groups())) for _, l in g for m in [re.search(r"delta (-?\d+),(-?\d+)", l)] if m]
    G = dict(groups)
    for name in ("tap, a device before", "tap, this branch's device", "trackpad tap", "double tap"):
        h = held(G[name], "left mouse down", "left mouse up")
        verdict(h is not None and h >= 49.5, f"{name}: the left button down at least 50 ms: {h} ms")
    g = G["tap, a device before"]
    mv, dn = events(g, "pointer move"), events(g, "left mouse down")
    verdict(bool(mv) and bool(dn) and dn[0][0] - mv[0][0] < 5, f"tap, a device before: the press goes with its move, never later (move {mv[:1]}, down {dn[:1]})")
    g = G["tap, this branch's device"]
    mv, dn = events(g, "pointer move"), events(g, "left mouse down")
    verdict(len(mv) >= 1 and bool(dn) and dn[0][0] - mv[0][0] >= 90, f"tap, this branch's device: the move a tap's length (100 ms) ahead of the press: {dn[0][0] - mv[0][0] if mv and dn else None} ms")
    verdict(bool(dn) and 90 <= dn[0][0] < 115, f"tap, this branch's device: the press as soon as the tap's lift arrives (100 ms in): {dn[0][0] if dn else None} ms")
    g = G["trackpad shift-tap (latched)"]
    order = [l.split(" (")[0] for _, l in g]
    up_i = next((i for i, l in enumerate(order) if l == "left mouse up"), None)
    shift_up = [i for i, l in enumerate(order) if l.startswith("key 56") and i > 0]
    verdict(up_i is not None and shift_up and shift_up[-1] > up_i, f"trackpad shift-tap: shift's up after the click's up: {order}")
    h = held(g, "left mouse down", "left mouse up")
    verdict(h is not None and h >= 49.5, f"trackpad shift-tap: the button down at least 50 ms: {h} ms")
    verdict(any("left mouse up (shift)" in l for _, l in g), "trackpad shift-tap: the click's up still carries shift")
    g = G["hold, then drag"]
    d = deltas([(ms, l) for ms, l in g if "left mouse drag" in l])
    verdict(len(d) >= 3 and all(x != (0, 0) for x in d), f"hold, then drag: every drag carries its travel: {d}")
    mv = deltas([(ms, l) for ms, l in g if "pointer move" in l])
    verdict(bool(mv), f"hold, then drag: the hold's move carries its travel: {mv}")
    dn, up = events(g, "left mouse down"), events(g, "left mouse up")
    verdict(bool(dn) and 445 <= dn[0][0] < 470, f"hold, then drag: the press as it arrives (450 ms in): {dn[0][0] if dn else None} ms")
    verdict(bool(up) and 645 <= up[0][0] < 670, f"hold, then drag: the lift as it arrives (650 ms in), no later: {up[0][0] if up else None} ms")
    g = G["hold lifted in place"]
    h = held(g, "right mouse down", "right mouse up")
    verdict(h is not None and h >= 49.5, f"hold lifted in place: the right button down at least 50 ms: {h} ms")
    g = G["double tap"]
    dn = events(g, "left mouse down")
    verdict(len(dn) == 2 and 145 <= dn[1][0] < 170, f"double tap: the second press as it arrives (150 ms in): {[x for x, _ in dn]} ms")
    g = G["quick touch-and-drag"]
    verdict(g and all("scroll" in l for _, l in g), f"quick touch-and-drag: a scroll, no button: {[l.split(' (')[0] for _, l in g]}")
    failed = [w for ok, w in verdicts if not ok]
    print(f"{len(verdicts) - len(failed)} of {len(verdicts)} verdicts ok")
    return 1 if failed else 0


if __name__ == "__main__":
    if len(sys.argv) not in (2, 3): raise SystemExit(__doc__)
    sys.exit(main(sys.argv[1], sys.argv[2] if len(sys.argv) == 3 else os.path.join(ROOT, ".build/release/SillHost")))
