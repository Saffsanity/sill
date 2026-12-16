#!/usr/bin/env python3
"""TEST ONLY (docs/steps/2026-12-15-typed-keys.md): a device's typed text as a test host would post it (TypedKeys, #258).
One synthetic CLI host on loopback (the software encoder, no router, no screen, this Mac's own lock ignored: never this
Mac's screen, encoder, keyboard or pointer) with the dry run's input log (SILL_TEST_INPUT_LOG) and a scripted pointer,
so a test client's text lands. A test client (sillclient.py) sends kind 8 text: "Hello, World! é 你好 😀 @#€", "WORD",
"A" then Return then "b", and "x" typed while the device holds ⌘. The host reads this Mac's own layout and input source
(a read; nothing is changed): the key numbers in the log are this Mac's layout's, and on an input method every
character is key 0. One verdict per rule; the host is killed at the end; nothing is posted.

    Scripts/typed-keys-check/live.py OUT

Needs .build/release/SillHost. Exits 1 when a verdict fails."""
import json, os, re, signal, subprocess, sys, threading, time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
HOST = os.path.join(ROOT, ".build/release/SillHost")
CLIENT = os.path.join(ROOT, "Scripts/sillclient.py")
BASE_ENV = {"SILL_TEST_LOOPBACK": "1", "SILL_TEST_SOFTWARE_ENCODER": "1", "SILL_TEST_NO_ROUTER": "1", "SILL_TEST_NO_SCREEN": "1",
            "SILL_TEST_LOCK_IGNORE_MAC": "1", "SILL_TEST_INPUT_LOG": "1"}
COMMAND = 1 << 20
BRIEF = "Hello, World! é 你好 😀 @#€"
TEXTS = [(BRIEF, 1.0), ("WORD", 2.0), ("A\nb", 3.0)]
verdicts = []


def verdict(ok, what):
    verdicts.append((ok, what))
    print(("ok   " if ok else "FAIL ") + what, flush=True)


def text(s, at):
    return "--input=" + json.dumps({"text": {"_0": s}}, ensure_ascii=False) + "@%s" % at


def key(usage, down, modifiers, at):
    return '--input={"key":{"hidUsage":%d,"down":%s,"modifiers":%d}}@%s' % (usage, "true" if down else "false", modifiers, at)


def main(out):
    os.makedirs(out, exist_ok=True)
    path = os.path.join(out, "pointer"); open(path, "w").write("0 756 474\n")
    env = dict(os.environ); env.update(BASE_ENV); env["SILL_TEST_POINTER_PATH"] = path
    p = subprocess.Popen(["nice", "-n", "10", HOST, "--synthetic"], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=env,
                         start_new_session=True, text=True, bufsize=1)
    lines = []
    reader = threading.Thread(target=lambda: [lines.append((time.time(), l.rstrip("\n"))) for l in p.stdout], daemon=True); reader.start()
    port = None
    t0 = time.time()
    try:
        for _ in range(100):
            time.sleep(0.1)
            r = subprocess.run(["lsof", "-nP", "-a", "-p", str(p.pid), "-iTCP", "-sTCP:LISTEN"], capture_output=True, text=True)
            if re.findall(r"(\*|\[::\]|0\.0\.0\.0):(\d+) \(LISTEN\)", r.stdout): raise SystemExit("a listener not on loopback")
            ports = re.findall(r"127\.0\.0\.1:(\d+) \(LISTEN\)", r.stdout)
            if ports: port = ports[0]; break
        if port is None: raise SystemExit("no listening port")
        args = [text(s, at) for s, at in TEXTS]
        # ⌘ held on a hardware keyboard, then "x" typed as text: ⌘ let go first, x with no flags.
        args += [key(0xE3, True, COMMAND, 4.0), text("x", 4.1), key(0xE3, False, 0, 4.3)]
        t0 = time.time()
        r = subprocess.run([sys.executable, "-I", CLIENT, port, "6", "desktop", *args], capture_output=True, text=True,
                           timeout=60, env={**os.environ, **BASE_ENV})
        open(os.path.join(out, "client.log"), "w").write(r.stdout + r.stderr)
        time.sleep(0.5)
    finally:
        if p.poll() is None:
            os.killpg(p.pid, signal.SIGTERM)
            try: p.wait(3)
            except subprocess.TimeoutExpired: os.killpg(p.pid, signal.SIGKILL); p.wait()
        reader.join(2)
        open(os.path.join(out, "host.log"), "w").write("\n".join(l for _, l in lines) + "\n")
    # Each keyboard event the dry run would post, with what a key down types ("typing "H"" before it), by when it came.
    posted = []
    for t, l in lines:
        m = re.search(r"Test input: (key (\d+) (down|up|flags changed|repeat) \((.*)\))$", l)
        if m: posted.append({"t": t - t0, "key": int(m.group(2)), "what": m.group(3), "flags": m.group(4), "typing": None}); continue
        m = re.search(r'Test input: typing "(.*)"$', l)
        if m: posted.append({"t": t - t0, "typing": m.group(1)})
    events = []
    pending = None
    for e in posted:
        if e.get("typing") is not None and "key" not in e: pending = e["typing"]; continue
        if e["what"] == "down" and pending is not None: e["typing"] = pending
        pending = None
        events.append(e)
    with open(os.path.join(out, "posted.txt"), "w") as f:
        for e in events: f.write(f'{e["t"]:6.2f} key {e["key"]} {e["what"]} ({e["flags"]})' + (f' "{e["typing"]}"' if e["typing"] else "") + "\n")

    def window(lo, hi): return [e for e in events if lo <= e["t"] < hi]
    for s, at in TEXTS:
        w = window(at, at + 0.9)
        shown = " ".join((f'{e["key"]}{"⇧" if "shift" in e["flags"] else ""}' + (f'"{e["typing"]}"' if e["typing"] else "")) if e["what"] == "down"
                         else ("⇧↓" if e["key"] == 56 and e["what"] != "up" and "shift" in e["flags"] else "⇧↑" if e["key"] == 56 else "")
                         for e in w if e["what"] == "down" or e["key"] == 56).split()
        print(f"{s!r}: {len(w)} events: {' '.join(shown)}")
        typed = "".join(e["typing"] for e in w if e["what"] == "down" and e["typing"] and e["key"] not in (36, 48, 51))
        want = s.replace("\n", "")
        verdict(typed == want, f"{s!r}: every character's string goes, whole and in order ({typed!r})")
        downs = [e for e in w if e["what"] == "down" and e["key"] != 56]
        ups = [e for e in w if e["what"] == "up" and e["key"] != 56]
        verdict(sorted(e["key"] for e in downs) == sorted(e["key"] for e in ups), f"{s!r}: every key that went down came up")
        shifts = [e for e in w if e["key"] == 56]
        verdict(len(shifts) % 2 == 0 and all(("shift" in e["flags"]) == (i % 2 == 0) for i, e in enumerate(shifts)),
                f"{s!r}: Shift's own key down and up in pairs, down with Shift, up with none ({len(shifts)} events)")
        verdict(bool(w) and w[-1]["flags"] == "none", f"{s!r}: the last event leaves no flag ({w[-1]['flags'] if w else None})")
        for e in downs:
            if e["typing"] and e["typing"].isupper() != ("shift" in e["flags"]) and e["key"] != 0 and e["typing"].isalpha():
                verdict(False, f"{s!r}: {e['typing']} on key {e['key']} with ({e['flags']})"); break
        ret = [e for e in w if e["key"] == 36]
        verdict(all(e["flags"] == "none" for e in ret), f"{s!r}: Return with no flag (never ⇧Return)")
    caps = [e for e in window(2.0, 2.9) if e["key"] == 56]
    print(f"'WORD': {len(caps)} Shift events (one Shift around the run: 2; on an input method: 0)")
    verdict(len(caps) in (0, 2), "'WORD': one Shift around the run, or none on an input method")
    x = [e for e in window(4.0, 4.25) if e["what"] == "down" and e.get("typing") == "x"]
    verdict(len(x) == 1 and x[0]["flags"] == "none", f"'x' with ⌘ held on the device: ⌘ let go first, x with no flags ({x[0]['flags'] if x else None})")
    verdict(not [l for _, l in lines if "Keys: a quarter of a second after" in l], "no key's up left a modifier set")
    failed = [w for ok, w in verdicts if not ok]
    print(f"{len(verdicts) - len(failed)} of {len(verdicts)} verdicts ok")
    return 1 if failed else 0


if __name__ == "__main__":
    if len(sys.argv) != 2: raise SystemExit(__doc__)
    sys.exit(main(sys.argv[1]))
