#!/usr/bin/env python3
"""TEST ONLY (docs/steps/2026-12-21-fix-door.md): the Mac's network side on a test host, measured. Each case is one synthetic
CLI host on loopback (the software encoder, no router, no screen, this Mac's own lock ignored), under a minute, killed at the
end:

  stalls   connections that never finish their TLS handshake, one after another (StallRun, issue #314; SILL_TEST_STALLS counts
           this Mac's as a device's): the third says so with where they came from, the listener is replaced once on its own port,
           a device gets in on it, a second run within the hour leaves the listener alone; three more after a replacement say it
           did not help; a client that is connected keeps a run from being said
  catalog  the picture before the icons at the remote door (CatalogHold, issues #427 and #484): no icon or thumbnail before the
           first keyframe, everything else before it, every icon after it; at the home door the icons first, as ever
  idle     the same with nothing streaming: the icons after CatalogHold.pictureWait
  lock     the Mac locks while the icons wait: none goes, and the unlock sends them

  reached  how far a handshake that never finished had got (DoorPolicy.Reached, issue #572), in the minute's line: no byte, part of
           a hello, a whole one this Mac answered

    Scripts/door-check/live.py OUT [stalls|reached|catalog|idle|lock|all]

Needs .build/release/SillHost and a python3 whose OpenSSL has TLS 1.3. Nothing is captured, posted or locked, and this Mac's
firewall is never asked or changed. Exits 1 when a verdict fails."""
import os, re, signal, socket, ssl, subprocess, sys, threading, time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
HOST = os.path.join(ROOT, ".build/release/SillHost")
CLIENT = os.path.join(ROOT, "Scripts/sillclient.py")
BASE_ENV = {"SILL_TEST_LOOPBACK": "1", "SILL_TEST_SOFTWARE_ENCODER": "1", "SILL_TEST_NO_ROUTER": "1", "SILL_TEST_NO_SCREEN": "1",
            "SILL_TEST_LOCK_IGNORE_MAC": "1"}
verdicts = []


def verdict(ok, what):
    verdicts.append(bool(ok))
    print(("ok   " if ok else "FAIL ") + what, flush=True)


class Host:
    """One synthetic host: its stdout's lines with the time each was read, counted from its start, and its ports."""
    def __init__(self, out, label, env, args=()):
        self.lines, self.out, self.label = [], out, label
        self.start = time.time()
        self.p = subprocess.Popen(["nice", "-n", "10", HOST, "--synthetic", *args], stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                  env={**os.environ, **BASE_ENV, **env}, start_new_session=True, text=True, bufsize=1)
        self.reader = threading.Thread(target=self._read, daemon=True); self.reader.start()
        self.remote = None
        want = 2 if "--remote" in args else 1
        for _ in range(100):
            time.sleep(0.1)
            if len(self.ports()) >= want: break
        else: self.stop(); raise SystemExit(f"{label}: no listening port")
        if "--remote" in args:
            t, line = self.wait(r"^Remote access: listening on port (\d+)")
            self.remote = re.search(r"port (\d+)", line).group(1)
        self.port = next(p for p in self.ports() if p != self.remote)

    def ports(self):
        r = subprocess.run(["lsof", "-nP", "-a", "-p", str(self.p.pid), "-iTCP", "-sTCP:LISTEN"], capture_output=True, text=True)
        if re.findall(r"(\*|\[::\]|0\.0\.0\.0):(\d+) \(LISTEN\)", r.stdout): self.stop(); raise SystemExit(f"{self.label}: a listener not on loopback")
        return re.findall(r"127\.0\.0\.1:(\d+) \(LISTEN\)", r.stdout)

    def _read(self):
        for line in self.p.stdout: self.lines.append((time.time() - self.start, line.rstrip("\n")))

    def now(self): return time.time() - self.start
    def at(self, t):
        d = self.start + t - time.time()
        if d > 0: time.sleep(d)

    def all(self, pattern, after=0.0): return [(t, l) for t, l in self.lines if t >= after and re.search(pattern, l)]

    def wait(self, pattern, after=0.0, limit=12.0):
        """The first line that matches, waiting for it up to `limit` seconds: (seconds in, line), or (None, "")."""
        end = time.time() + limit
        while True:
            found = self.all(pattern, after)
            if found: return found[0]
            if time.time() > end: return None, ""
            time.sleep(0.05)

    def stop(self):
        if self.p.poll() is None:
            os.killpg(self.p.pid, signal.SIGTERM)
            try: self.p.wait(4)
            except subprocess.TimeoutExpired: os.killpg(self.p.pid, signal.SIGKILL); self.p.wait()
        self.reader.join(2)
        with open(os.path.join(self.out, self.label + ".host.log"), "w") as f:
            for t, l in self.lines: f.write(f"{t:8.3f} {l}\n")


# MARK: Clients

def silent(host, n, hold=6.0):
    """`n` connections that say nothing until the door closes them (at most two wait per source): when each was closed."""
    ends = []
    def one():
        s = socket.create_connection(("127.0.0.1", int(host.port)), timeout=5); s.settimeout(hold)
        try: s.recv(1)
        except OSError: pass
        ends.append(host.now()); s.close()
    left = n
    while left > 0:
        threads = [threading.Thread(target=one) for _ in range(min(2, left))]
        for t in threads: t.start()
        for t in threads: t.join()
        left -= len(threads)
    return ends


def unfinished(host, part=None, hold=6.0):
    """One connection that sends a real ClientHello (tls-hello's captured one; its first `part` bytes) and nothing after it:
    the bytes the Mac answered with before the door closed it."""
    text = open(os.path.join(ROOT, "Tests/checks/tls-hello/captured.txt")).read()
    hello = bytes.fromhex(re.search(r"^client ([0-9a-f]+)$", text, re.M).group(1))
    got = b""
    with socket.create_connection(("127.0.0.1", int(host.port)), timeout=5) as s:
        s.settimeout(hold); s.sendall(hello[:part])
        try:
            while True:
                more = s.recv(65536)
                if not more: break
                got += more
        except OSError: pass
    return len(got)


def identity(out):
    d = os.path.join(out, "id"); os.makedirs(d, exist_ok=True)
    key, crt = os.path.join(d, "key.pem"), os.path.join(d, "cert.pem")
    if not os.path.exists(crt):
        subprocess.run(["/usr/bin/openssl", "ecparam", "-name", "prime256v1", "-genkey", "-noout", "-out", key], check=True, capture_output=True)
        subprocess.run(["/usr/bin/openssl", "req", "-x509", "-new", "-key", key, "-subj", "/CN=door-check", "-days", "30", "-out", crt], check=True, capture_output=True)
    return key, crt


def dial(host, out, hold=0.5):
    """One whole TLS session with a key of its own (Require pairing is off): whether the Mac sent anything."""
    key, crt = identity(out)
    ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT); ctx.minimum_version = ssl.TLSVersion.TLSv1_3
    ctx.check_hostname = False; ctx.verify_mode = ssl.CERT_NONE; ctx.load_cert_chain(crt, key); ctx.set_alpn_protocols(["sill/1"])
    try:
        with socket.create_connection(("127.0.0.1", int(host.port)), timeout=5) as raw, ctx.wrap_socket(raw, server_hostname="sill") as s:
            s.settimeout(3); got = s.recv(14); time.sleep(hold); return len(got) > 0
    except (OSError, ssl.SSLError) as e:
        print(f"  dial: {e}"); return False


def session(host, port, out, label, seconds, args):
    """A sillclient session: its messages, [(seconds since it connected, kind, keyframe, bytes)], and its output."""
    d = os.path.join(out, label)
    r = subprocess.run([sys.executable, "-I", CLIENT, port, str(seconds), *args, f"--dump={d}"], capture_output=True, text=True,
                       timeout=seconds + 30, env={**os.environ, **BASE_ENV})
    open(os.path.join(out, label + ".client.log"), "w").write(r.stdout + r.stderr + f"\nEXIT {r.returncode}\n")
    rows = []
    path = os.path.join(d, "messages.tsv")
    for line in open(path) if os.path.exists(path) else []:
        if line.startswith("#"): continue
        p = line.rstrip("\n").split("\t"); rows.append((float(p[0]), int(p[1]), p[2] == "1", int(p[3])))
    return rows, r.stdout


def link(host): return re.search(r"(sill://pair\S+)", host.wait(r"sill://pair")[1]).group(1)


def catalog(rows):
    """Of a session's messages: when the first keyframe came, and the icons, thumbnails and app lists before and after it."""
    first = next((t for t, k, key, _ in rows if k == 1 and key), None)
    early = [k for t, k, _, _ in rows if first is None or t < first]
    late = [k for t, k, _, _ in rows if first is not None and t >= first]
    return first, early, late


# MARK: The cases

def stalls(out):
    print("== stalls: the home door, connections that never finish their handshake", flush=True)
    h = Host(out, "stalls", {"SILL_TEST_STALLS": "1", "SILL_TEST_REQUIRE_PAIRING": "0"}, ["--pairing"])
    port = h.port
    silent(h, 3)
    t, line = h.wait(r"^Home door: 3 connections in a row never finished")
    verdict(t is not None and "from 127.0.0.1 on lo0" in line and line.endswith("Replacing the listener once, on its own port."), f"the third in a row says it, with where they came from: {line}")
    t2, line2 = h.wait(r"^Listener: listening on port \d+ again", t or 0)
    verdict(t2 is not None and f"port {port} " in line2, f"the listener is back on its own port, {port}: {line2}")
    # What macOS's own log has of its network filter inside the host (FilterSigns): one line, whatever it found. On a Mac
    # whose filter works it has none; the one that says it failed is issue #314's, which no test host can make.
    tf, linef = h.wait(r"^Home door: macOS’s own log ", t or 0, limit=30)       # the first read of the log took 8 s
    verdict(tf is not None and (" has no failure of its network filter inside Sill in the last 10 minutes, of the three kinds known from issue 314." in linef or " has its network filter failing inside Sill" in linef
                                or " could not be read" in linef), f"…and what macOS's own log has of its network filter is said after it: {linef}")
    verdict(h.ports() == [port], f"…and alone: {h.ports()}")
    summary = h.all(r"in the last minute never finished")
    verdict(bool(summary) and "came from 127.0.0.1 on lo0." in summary[0][1], f"the minute's line names them too: {summary[0][1] if summary else None}")
    verdict(bool(summary) and "How far it got: no byte came. A firewall" in summary[0][1], "…and that no byte came of it (issue #572)")
    verdict(dial(h, out), "a device gets in on the new listener")
    t3, line3 = h.wait(r"^Home door: a device got in again")
    verdict(t3 is not None and "after the listener was replaced, so that may have helped." in line3, f"…and the log says so: {line3}")
    silent(h, 3)
    t4, line4 = h.wait(r"^Home door: 3 connections in a row", t3 or 0)
    verdict(t4 is not None and "Replacing" not in line4, f"a second run within the hour leaves the listener alone: {line4}")
    verdict(len(h.all(r"^Home door: macOS’s own log ")) == 2 or h.wait(r"^Home door: macOS’s own log ", t4 or 0, limit=30)[0] is not None, "…and has its own line of macOS's log, once a run")
    dial(h, out); _, line5 = h.wait(r"^Home door: a device got in again", t4 or 0)
    verdict(line5 == "Home door: a device got in again.", f"…and its end names no replacement: {line5}")
    verdict(not h.all(r"unpaired|backed off"), "none counted as unpaired, nobody backed off")
    h.stop()

    h = Host(out, "stalls-on", {"SILL_TEST_STALLS": "1", "SILL_TEST_REQUIRE_PAIRING": "0"}, ["--pairing"])
    silent(h, 3)
    # Between the old listener's end and the new one's bind the port refuses: the next three only once it says it listens again.
    t0, _ = h.wait(r"^Listener: listening on port \d+ again")
    if t0 is not None: silent(h, 3)
    t, line = h.wait(r"^Home door: 3 more connections never finished", t0 or 0)
    verdict(t is not None and len(h.all(r"^Home door: 3 connections in a row")) == 1, f"three more after the replacement: it did not help, said once: {line}")
    verdict(len(h.all(r"^Listener: listening on port \d+ again")) == 1, "…and the listener was replaced once")
    h.stop()

    h = Host(out, "stalls-real", {"SILL_TEST_REQUIRE_PAIRING": "0"}, ["--pairing"])
    silent(h, 4)
    verdict(not h.all(r"in a row|^Listener:") and bool(h.all(r"never finished")), "without the hook this Mac's own connections are only counted, as ever")
    h.stop()


def reached(out):
    print("== reached: how far a handshake that never finished had got (DoorPolicy.Reached, issue #572)", flush=True)
    for label, part, words in [("reached-part", 40, "How far it got: part of a hello came. A firewall or a content filter on this Mac may be holding it."),
                               ("reached-answered", None, "How far it got: a whole hello came and this Mac answered it. So no firewall or content filter on this Mac held it on the way in.")]:
        h = Host(out, label, {"SILL_TEST_REQUIRE_PAIRING": "0"}, ["--pairing"])
        n = unfinished(h, part)
        t, line = h.wait(r"in the last minute never finished")
        verdict(t is not None and line.endswith(words), f"{'part of' if part else 'a whole'} hello, then silence ({n} bytes came back): {line}")
        verdict((n > 0) == (part is None), "…and the Mac answered a whole one alone")
        h.stop()


def pictures(out):
    print("== catalog: the picture before the icons at the remote door, the icons first at home", flush=True)
    h = Host(out, "catalog", {}, ["--remote"])
    time.sleep(2)           # the installed apps' scan
    ident = os.path.join(out, "paired")
    rows, text = session(h, h.remote, out, "catalog-away", 12, ["desktop", "--stats", "--ping=0.25", f"--pair-url={link(h)}", f"--identity={ident}"])
    _, sent = h.wait(r"^Catalog → .* windows, ", limit=1)
    icons = int(re.search(r"(\d+) icons", sent).group(1)) if sent else 0
    first, early, late = catalog(rows)
    verdict(first is not None and icons > 5, f"a session away: its first keyframe {first} s after it connected; the host has {icons} icons")
    verdict(4 not in early and 3 not in early, f"no icon or thumbnail before it ({early.count(4)} and {early.count(3)})")
    verdict({2, 16, 18, 5} <= set(early), f"the window list, the settings, this Mac's identity and the apps before it: kinds {sorted(set(early))}")
    verdict(late.count(4) >= icons, f"every icon after it: {late.count(4)} of {icons}, the last {max((t for t, k, _, _ in rows if k == 4), default=0) - (first or 0):.2f} s later")
    _, line = h.wait(r"^Catalog → .*: the last of ", limit=2)
    verdict(f"the last of {icons} icon" in line, f"the log says when they were across: {line}")
    rows, _ = session(h, h.port, out, "catalog-home", 5, ["desktop", "--stats"])
    first, early, late = catalog(rows)
    order = [k for _, k, _, _ in rows if k in (4, 5)]
    verdict(early.count(4) >= icons and order[-1:] == [5], f"at home the icons go at once, before the apps, as ever: {early.count(4)} before the first keyframe ({first} s)")
    h.stop()


def idle(out):
    print("== idle: a device away with nothing streaming", flush=True)
    h = Host(out, "idle", {}, ["--remote"])
    time.sleep(2)
    rows, _ = session(h, h.remote, out, "idle-away", 12, ["none", "--stats", "--ping=0.25", f"--pair-url={link(h)}", f"--identity={os.path.join(out, 'paired-idle')}"])
    came = [t for t, k, _, _ in rows if k == 4]
    apps = [t for t, k, _, _ in rows if k == 5]
    verdict(bool(came) and 2.8 <= came[0] <= 3.8, f"nothing streams: the first icon {came[0] if came else None} s after it connected (3 s)")
    verdict(bool(apps) and apps[0] < 1, f"…the apps' names at once ({apps[0] if apps else None} s)")
    verdict(len(came) > 5 and came[-1] < 11, f"…and all {len(came)} by {came[-1] if came else None} s")
    h.stop()


def lock(out):
    print("== lock: the Mac locks while the icons wait", flush=True)
    path = os.path.join(out, "lock.state"); open(path, "w").write("0")
    h = Host(out, "lock", {"SILL_TEST_LOCKED_FILE": path}, ["--remote"])
    time.sleep(2)
    flips = {}
    def flip():
        h.wait(r"^Remote client connected", limit=20)
        time.sleep(1); open(path, "w").write("1"); flips["lock"] = time.time()
        time.sleep(6); open(path, "w").write("0"); flips["unlock"] = time.time()
    th = threading.Thread(target=flip); th.start()
    rows, _ = session(h, h.remote, out, "lock-away", 20, ["none", "--stats", "--ping=0.25", f"--pair-url={link(h)}", f"--identity={os.path.join(out, 'paired-lock')}"])
    th.join()
    t0 = next((float(l.split()[2]) for l in open(os.path.join(out, "lock-away", "messages.tsv")) if l.startswith("# t0 ")), 0)
    t_unlock, _ = h.wait(r"^Unlocked:", limit=1)
    unlocked = (t_unlock or 0) + h.start - t0
    came = [t for t, k, _, _ in rows if k in (3, 4)]
    _, sent = h.wait(r"^Catalog → .* windows, ", limit=1)
    icons = int(re.search(r"(\d+) icons", sent).group(1)) if sent else 0
    verdict(t_unlock is not None and flips["lock"] - t0 < 3, f"locked {flips['lock'] - t0:.1f} s after it connected, before its icons were due; unlocked at {unlocked:.1f} s")
    verdict(not [t for t in came if t < unlocked - 0.1], f"no icon or thumbnail until the unlock: {len([t for t in came if t < unlocked - 0.1])}")
    after = [t for t, k, _, _ in rows if k == 4 and t >= unlocked - 0.1]
    verdict(icons > 5 and len(after) >= icons, f"…then every one: {len(after)} of {icons}, from {after[0] if after else None} s")
    h.stop()


CASES = {"stalls": stalls, "reached": reached, "catalog": pictures, "idle": idle, "lock": lock}
if len(sys.argv) < 2: sys.exit(__doc__)
out, which = sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else "all"
if which != "all" and which not in CASES: sys.exit(__doc__)
os.makedirs(out, exist_ok=True)
for name, run in CASES.items():
    if which in ("all", name): run(out)
print(f"door-check: {sum(verdicts)} of {len(verdicts)} ok")
sys.exit(0 if all(verdicts) else 1)
