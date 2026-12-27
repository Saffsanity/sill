#!/usr/bin/env python3
"""TEST ONLY (docs/steps/2026-12-22-typing-bugs.md): what the key row's modifiers make of typing, on a test host.
The device's own rule (iOSClient/RowTyping.swift, through Tests/checks/row-typing's `events`) makes the messages of a
scripted session: shift locked, "abc 1-"; let go, "de"; shift tapped, "fg"; ⌘ locked, "+z". One synthetic CLI host on
loopback (as live.py beside this: the software encoder, no router, no screen, nothing posted) logs the keys it would
post for them, and each is judged. "abc" arriving as "abc" is what Noah saw on 2026-12-22.

    Scripts/typed-keys-check/row.py OUT

Needs Tests/checks/row-typing/run.sh run before it, and .build/release/SillHost (or SILL_KEYS_HOST: another build's).
Exits 1 when a verdict fails."""
import json, os, re, signal, subprocess, sys, threading, time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
HOST = os.environ.get("SILL_KEYS_HOST") or os.path.join(ROOT, ".build/release/SillHost")
CLIENT = os.path.join(ROOT, "Scripts/sillclient.py")
CHECK = os.path.join(ROOT, ".build/checks/row-typing/check")
ENV = {"SILL_TEST_LOOPBACK": "1", "SILL_TEST_SOFTWARE_ENCODER": "1", "SILL_TEST_NO_ROUTER": "1", "SILL_TEST_NO_SCREEN": "1",
       "SILL_TEST_LOCK_IGNORE_MAC": "1", "SILL_TEST_INPUT_LOG": "1"}


def main(out):
    os.makedirs(out, exist_ok=True)
    events = subprocess.run([CHECK, "events"], capture_output=True, text=True, check=True).stdout.split("\n")
    events = [e for e in events if e]
    path = os.path.join(out, "pointer"); open(path, "w").write("0 756 474\n")
    env = {**os.environ, **ENV, "SILL_TEST_POINTER_PATH": path}
    p = subprocess.Popen(["nice", "-n", "10", HOST, "--synthetic"], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=env,
                         start_new_session=True, text=True, bufsize=1)
    lines = []
    reader = threading.Thread(target=lambda: [lines.append(l.rstrip("\n")) for l in p.stdout], daemon=True); reader.start()
    port = None
    try:
        for _ in range(100):
            time.sleep(0.1)
            r = subprocess.run(["lsof", "-nP", "-a", "-p", str(p.pid), "-iTCP", "-sTCP:LISTEN"], capture_output=True, text=True)
            if re.findall(r"(\*|\[::\]|0\.0\.0\.0):(\d+) \(LISTEN\)", r.stdout): raise SystemExit("a listener not on loopback")
            ports = re.findall(r"127\.0\.0\.1:(\d+) \(LISTEN\)", r.stdout)
            if ports: port = ports[0]; break
        if port is None: raise SystemExit("no listening port")
        args = ["--input=%s@%.2f" % (e, 1 + i * 0.03) for i, e in enumerate(events)]
        r = subprocess.run([sys.executable, "-I", CLIENT, port, "4", "desktop", *args], capture_output=True, text=True, timeout=60,
                           env={**os.environ, **ENV})
        open(os.path.join(out, "client.log"), "w").write(r.stdout + r.stderr)
        time.sleep(0.5)
    finally:
        if p.poll() is None:
            os.killpg(p.pid, signal.SIGTERM)
            try: p.wait(3)
            except subprocess.TimeoutExpired: os.killpg(p.pid, signal.SIGKILL); p.wait()
        reader.join(2)
        open(os.path.join(out, "host.log"), "w").write("\n".join(lines) + "\n")
    # Every key down but a modifier's own: the string on it, its key number and its modifiers. Text is judged by its
    # string (the key is this Mac's layout's), a key by its number (its string is made without the modifiers).
    got, typing = [], None
    for line in lines:
        m = re.search(r'Test input: typing "(.*)"$', line)
        if m: typing = m.group(1); continue
        m = re.search(r"Test input: key (\d+) (down|up|flags changed|repeat) \((.*)\)$", line)
        if not m: continue
        key, what, flags = int(m.group(1)), m.group(2), m.group(3)
        if what == "down" and key not in (54, 55, 56, 58, 59, 60, 61, 62):
            got.append((typing, key, flags))
        typing = None
    with open(os.path.join(out, "posted.txt"), "w") as f:
        for what, key, flags in got: f.write(f"{what!r} key {key} ({flags})\n")
    want = [("A", None), ("B", None), ("C", None), (49, "shift"), (18, "shift"), (27, "shift"), ("d", "none"), ("e", "none"),
            ("F", None), ("g", "none"), (24, "command+shift"), (6, "command")]
    names = ["a locked", "b locked", "c locked", "space locked", "1 locked", "- locked", "d", "e", "f, shift tapped", "g after it", "⌘+", "⌘z"]
    ok = len(got) == len(want)
    print(("ok   " if ok else "FAIL ") + f"{len(got)} keys typed, {len(want)} expected")
    bad = 0 if ok else 1
    for name, w, g in zip(names, want, got):
        same = g[0 if isinstance(w[0], str) else 1] == w[0] and (w[1] is None or set(re.split(r"[^a-z]+", g[2])) == set(w[1].split("+")))
        bad += 0 if same else 1
        print(("ok   " if same else "FAIL ") + f"{name}: {g[0]!r} key {g[1]} ({g[2]})")
    last = [l for l in lines if re.search(r"Test input: key \d+ (down|up|flags changed) \(", l)][-1:]
    clean = bool(last) and last[0].endswith("(none)")
    print(("ok   " if clean else "FAIL ") + f"nothing left held: {last}")
    return 1 if bad or not clean else 0


if __name__ == "__main__":
    if len(sys.argv) != 2: raise SystemExit(__doc__)
    sys.exit(main(sys.argv[1]))
