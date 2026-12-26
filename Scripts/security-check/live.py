#!/usr/bin/env python3
"""TEST ONLY: a hostile paired (or unpaired) device against synthetic test hosts on loopback, for what the security review of
2026-12-21 found on the Mac's side (docs/steps/2026-12-21-security-fixes-071.md): each case starts .build/release/SillHost
--synthetic --pairing (a throwaway identity in a folder of the test's own) with SILL_TEST_LOOPBACK, SILL_TEST_SOFTWARE_ENCODER,
SILL_TEST_NO_ROUTER, SILL_TEST_NO_SCREEN and SILL_TEST_LOCK_IGNORE_MAC, so nothing touches the hardware encoder, the router,
ScreenCaptureKit, this Mac's lock, camera, microphone or files; pairs a client by the host's link (Scripts/sillclient.py), and
then speaks for it over TLS 1.3 itself, as no device of Sill's would. Every host runs under a minute. Prints a verdict per
rule; exits 1 on any FAIL. The other half, a Mac that lies to a device, is Tests/checks/mac-trust's, over the same TLS.

    /usr/local/bin/python3 Scripts/security-check/live.py OUT [unlock|size|listings|names|all]   OUT new or empty, else refused
    SILL_SECURITY_HOST=PATH …   another build's SillHost, for a "before"

Needs a Python whose ssl speaks TLS 1.3 (python.org's; not macOS's own).
unlock    kind 51: megabytes of capitals, from a paired and an unpaired device, cost the Mac nothing; a real request after them is
          answered at once; the log says neither how many keys a password had nor how long they took
size      kind 46: a camera format whose parameter sets make pictures of another size is refused: nothing is decoded
listings  kind 49: a full listing of the Sill Folder over and over: a round a second at most, another device's session going on
          beside it, the newest listing planned after them, and the costliest one there is in a moment
names     kind 12: another name in every report: a line and a change in ten seconds"""
import base64, hashlib, json, os, re, select, signal, socket, ssl, struct, subprocess, sys, threading, time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
HOST = os.environ.get("SILL_SECURITY_HOST") or os.path.join(ROOT, ".build/release/SillHost")
CLIENT = os.path.join(ROOT, "Scripts/sillclient.py")
BASE_ENV = {"SILL_TEST_LOOPBACK": "1", "SILL_TEST_SOFTWARE_ENCODER": "1", "SILL_TEST_NO_ROUTER": "1", "SILL_TEST_NO_SCREEN": "1",
            "SILL_TEST_LOCK_IGNORE_MAC": "1"}
verdicts = []


def verdict(ok, what):
    verdicts.append((ok, what))
    print(("ok   " if ok else "FAIL ") + what, flush=True)


class Host:
    """One synthetic --pairing host: its stdout's lines, its port."""
    def __init__(self, out, label, env=None, args=()):
        self.out, self.label, self.lines = out, label, []
        remote = os.path.join(out, label + ".remote"); os.makedirs(remote, exist_ok=True); os.chmod(remote, 0o700)
        e = {**os.environ, **BASE_ENV, "SILL_TEST_REMOTE_DIR": remote, **(env or {})}
        self.start = time.time()
        self.p = subprocess.Popen(["nice", "-n", "10", HOST, "--synthetic", "--pairing", *args], stdout=subprocess.PIPE,
                                  stderr=subprocess.STDOUT, env=e, start_new_session=True, text=True, bufsize=1)
        threading.Thread(target=self._read, daemon=True).start()
        self.port = None
        for _ in range(150):
            time.sleep(0.1)
            r = subprocess.run(["lsof", "-nP", "-a", "-p", str(self.p.pid), "-iTCP", "-sTCP:LISTEN"], capture_output=True, text=True)
            if re.findall(r"(\*|\[::\]|0\.0\.0\.0):(\d+) \(LISTEN\)", r.stdout): self.stop(); raise SystemExit(f"{label}: a listener not on loopback")
            ports = re.findall(r"127\.0\.0\.1:(\d+) \(LISTEN\)", r.stdout)
            if ports: self.port = int(ports[0]); break
        if self.port is None: self.stop(); raise SystemExit(f"{label}: no listening port")

    def _read(self):
        for line in self.p.stdout: self.lines.append((time.time(), line.rstrip("\n")))

    def stop(self):
        if self.p.poll() is None:
            os.killpg(self.p.pid, signal.SIGTERM)
            try: self.p.wait(3)
            except subprocess.TimeoutExpired: os.killpg(self.p.pid, signal.SIGKILL); self.p.wait()
        with open(os.path.join(self.out, self.label + ".host.log"), "w") as f:
            for t, l in self.lines: f.write(f"{t - self.start:8.3f} {l}\n")

    def all(self, pattern, since=0.0):
        rx = re.compile(pattern)
        return [l for t, l in self.lines if t >= since and rx.search(l)]

    def count(self, key):
        """A counter summed over every [1s] line."""
        return sum(int(m) for _, l in self.lines for m in re.findall(rf"(?:^|\s){re.escape(key)} (\d+)", l) if l.startswith("[1s]"))

    def cpu(self):
        r = subprocess.run(["ps", "-o", "time=", "-p", str(self.p.pid)], capture_output=True, text=True).stdout.strip()
        parts = [float(x) for x in r.replace("-", ":").split(":")] if r else [0.0]
        total = 0.0
        for x in parts: total = total * 60 + x
        return total

    def pair(self, name):
        """A client paired by the host's newest link: its identity folder."""
        ident = os.path.join(self.out, f"{self.label}.{name}.id")
        seen = getattr(self, "paired_lines", 0)
        for _ in range(60):
            links = [m.group(1) for _, l in self.lines[seen:] for m in [re.search(r"(sill://pair\S+)", l)] if m]
            if links: break
            time.sleep(0.1)
        else: raise SystemExit(f"{self.label}: the host printed no pairing link")
        self.paired_lines = len(self.lines)
        r = subprocess.run([sys.executable, "-I", CLIENT, str(self.port), "1", "none", f"--pair-url={links[-1]}", f"--device={name}", f"--identity={ident}"],
                           capture_output=True, text=True, timeout=40, env={**os.environ, **BASE_ENV})
        if "PAIR ok" not in r.stdout: raise SystemExit(f"{self.label}: pairing {name} failed: {(r.stdout + r.stderr)[-300:]}")
        time.sleep(0.5)
        return ident


def stranger(out, name):
    """An identity no Mac has paired with."""
    d = os.path.join(out, name + ".id"); os.makedirs(d, mode=0o700, exist_ok=True)
    key, cert = os.path.join(d, "key.pem"), os.path.join(d, "cert.pem")
    subprocess.run(["/usr/bin/openssl", "ecparam", "-name", "prime256v1", "-genkey", "-noout", "-param_enc", "named_curve", "-out", key], check=True, capture_output=True)
    subprocess.run(["/usr/bin/openssl", "req", "-x509", "-new", "-key", key, "-subj", "/CN=stranger", "-days", "30", "-out", cert], check=True, capture_output=True)
    return d


class Device:
    """A session (ALPN sill/1) with an identity, that says what it is told to: every message it reads is kept, with when."""
    def __init__(self, host, ident, hello):
        ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT)
        ctx.minimum_version = ssl.TLSVersion.TLSv1_3
        ctx.check_hostname = False; ctx.verify_mode = ssl.CERT_NONE       # a throwaway host of this test's own, on loopback
        ctx.load_cert_chain(os.path.join(ident, "cert.pem"), os.path.join(ident, "key.pem"))
        ctx.set_alpn_protocols(["sill/1"])
        self.s = ctx.wrap_socket(socket.create_connection(("127.0.0.1", host.port), timeout=10), server_hostname="sill")
        self.s.setblocking(False)      # one thread writes, one reads; the socket's TLS is touched by one at a time (`lock`)
        self.got, self.over = [], False
        self.lock = threading.Lock()
        self.send(23, json.dumps(hello).encode())
        threading.Thread(target=self._read, daemon=True).start()

    def send(self, kind, payload=b"", key=False):
        data = memoryview(struct.pack(">BdBI", kind, time.time(), 1 if key else 0, len(payload)) + payload)
        while data:
            try:
                with self.lock: data = data[self.s.send(data[:65536]):]
            except ssl.SSLWantWriteError: select.select([], [self.s], [], 0.05)
            except ssl.SSLWantReadError: time.sleep(0.002)

    def _exact(self, n):
        b = bytearray()
        while len(b) < n:
            try:
                with self.lock: c = self.s.recv(n - len(b))
            except (ssl.SSLWantReadError, ssl.SSLWantWriteError):
                try: select.select([self.s], [], [], 0.05); continue
                except (OSError, ValueError): return None        # closed meanwhile (`close`)
            except (OSError, ValueError): return None
            if not c: return None
            b += c
        return bytes(b)

    def _read(self):
        while True:
            h = self._exact(14)
            if h is None: break
            kind, _, _, ln = struct.unpack(">BdBI", h)
            p = self._exact(ln) if ln else b""
            if p is None: break
            self.got.append((time.time(), kind, p))
        self.over = True

    def json(self, kind, since=0.0):
        out = []
        for t, k, p in list(self.got):
            if k == kind and t >= since:
                try: out.append((t, json.loads(p)))
                except ValueError: pass
        return out

    def wait(self, what, seconds):
        end = time.time() + seconds
        while time.time() < end:
            r = what()
            if r: return r
            time.sleep(0.01)
        return what()

    def pong(self, seconds=5):
        """How long a ping takes to come back, or None."""
        mark = os.urandom(8); t = time.time(); self.send(10, mark)
        r = self.wait(lambda: [a for a, k, p in list(self.got) if k == 11 and p == mark], seconds)
        return r[0] - t if r else None

    def close(self):
        try: self.s.close()
        except OSError: pass


def case_unlock(out):
    print("== unlock: megabytes for a password, paired and not", flush=True)
    lock = os.path.join(out, "unlock.lock"); open(lock, "w").write("1")
    h = Host(out, "unlock", {"SILL_TEST_LOCKED_FILE": lock, "SILL_TEST_REQUIRE_PAIRING": "0", "SILL_TEST_INPUT_LOG": "1"}, ["--let-devices-unlock"])
    try:
        paired, other = h.pair("Test iPad"), stranger(out, "stranger")
        for name, ident, want in (("paired", paired, "typed"), ("unpaired", other, "notPaired")):
            d = Device(h, ident, {"device": "Test iPad", "unlockTyping": 1})
            d.wait(lambda: d.json(16), 5)
            cpu0, n = h.cpu(), 12
            for i in range(n): d.send(51, json.dumps({"password": "A" * 1_000_000, "token": i + 1}).encode())
            t0 = time.time(); d.send(51, json.dumps({"password": "Test-Pa55 word!", "token": 999}).encode())
            answer = d.wait(lambda: [(t, a) for t, a in d.json(51) if a.get("token") == 999], 40)
            took = answer[0][0] - t0 if answer else None
            cpu = h.cpu() - cpu0
            verdict(answer and answer[0][1].get("result") == want and took < 2, f"{name}: a real request after {n} of a megabyte is answered {want} in {took and round(took, 2)} s (the host worked {cpu:.1f} s)")
            verdict(not [a for _, a in d.json(51) if a.get("token") != 999], f"{name}: the megabytes get no answer")
            verdict(d.pong() is not None and not d.over, f"{name}: its session goes on")
            if name == "unpaired":
                since = time.time()
                for i in range(300): d.send(51, json.dumps({"password": "pw", "token": 2000 + i}).encode())
                got = d.wait(lambda: len([1 for _, a in d.json(51) if a.get("token", 0) >= 2000]) == 300, 10)
                lines = h.all(r"^Unlock from .* refused", since)
                verdict(got and len(lines) <= 1, f"300 requests refused, each answered, and {len(lines)} lines in the log")
            d.close(); time.sleep(0.3)
        said = h.all(r"^Unlock from .*: typed its password")
        verdict(said == [l for l in said if l.endswith("typed its password at this Mac's lock screen.")] and len(said) == 1, f"the log says that it typed, and no more: {said}")
        verdict(not [l for _, l in h.lines if "Pa55" in l], "the password is nowhere in the log")
        counters = h.all(r"stats:.*\bin\.(key|text)\b")
        verdict(not counters, f"no counter of keys at the locked screen: {counters[:1]}")
    finally: h.stop()


def fixture():
    raw = open(os.path.join(ROOT, "Scripts/camera/fixture-640x360.bin"), "rb").read()
    w, h, fps, n = struct.unpack(">HHHH", raw[8:16]); off = 16
    (pl,) = struct.unpack(">I", raw[off:off + 4]); ps = raw[off + 4:off + 4 + pl]; off += 4 + pl
    frames = []
    for _ in range(n):
        (fl,) = struct.unpack(">I", raw[off + 1:off + 5]); frames.append((raw[off] == 1, raw[off + 5:off + 5 + fl])); off += 5 + fl
    return w, h, fps, ps, frames


def case_size(out):
    print("== size: a camera format that lies about its picture", flush=True)
    w, hh, fps, ps, frames = fixture()
    for label, (fw, fh), fine in (("true", (w, hh), True), ("larger", (1280, 720), False), ("smaller", (320, 180), False)):
        h = Host(out, f"size-{label}", {"SILL_TEST_CAMERA": "count", "SILL_TEST_CAMERA_DEMAND": "1 on 640x360@30"})
        try:
            d = Device(h, h.pair("Test iPad"), {"device": "Test iPad", "camera": 1})
            d.wait(lambda: d.json(16), 5)
            d.send(46, b"\x01" + json.dumps({"position": "front", "claim": True}).encode())
            asked = d.wait(lambda: [1 for _, k, _ in list(d.got) if k == 46], 8)
            for epoch in (1, 2, 3):
                d.send(46, b"\x01" + json.dumps({"position": "front", "codec": "hevc", "width": fw, "height": fh, "fps": fps, "epoch": epoch,
                                                 "parameterSets": base64.b64encode(ps).decode(), "bitrate": 400000}).encode())
                for i, (k, f) in enumerate(frames[:20]):
                    d.send(46, b"\x02" + struct.pack(">HI", epoch, i) + f, k); time.sleep(0.02)
            time.sleep(1.5)
            decoded, live = h.count("cam.decoded"), h.all(r"^Camera: .* is live")
            if fine: verdict(asked and decoded > 10 and live, f"a true format: its pictures decoded ({decoded}): {live[:1]}")
            else: verdict(asked and decoded == 0 and not live, f"a format of {fw}×{fh} for pictures of {w}×{hh}: nothing decoded ({decoded}, {h.count('cam.decoderFailed')} refused)")
            verdict(d.pong() is not None and not d.over, "the session goes on")
            d.close()
        finally: h.stop()


def case_listings(out):
    print("== listings: a full listing, over and over", flush=True)
    folder = os.path.join(out, "listings.mac"); os.makedirs(folder)
    sha = lambda s: base64.urlsafe_b64encode(hashlib.sha256(s.encode()).digest()).decode().rstrip("=")
    for i in range(240):
        os.makedirs(os.path.join(folder, f"gone{i:03d}"))
        for part in "ab": open(os.path.join(folder, f"gone{i:03d}", part), "w").write(f"{part}{i}")
    h = Host(out, "listings", {"SILL_TEST_SYNC_DIR": folder, "SILL_TEST_FILES_LOG": "1"})
    try:
        ident, beside = h.pair("Test iPad"), h.pair("Test iPhone")
        d = Device(h, ident, {"device": "Test iPad", "files": 1, "sync": 2})
        e = Device(h, beside, {"device": "Test iPhone", "files": 1})
        d.wait(lambda: d.json(16), 5)
        def listing(name): return lambda extra=(): json.dumps({"op": "syncList", "folder": "0123456789abcdef", "depth": 9, "skipped": 0,
            "entries": [x for i in range(240) for x in ({"name": f"{name}{i:03d}", "size": 0, "sha256": "", "folder": True},
                        *({"name": f"{name}{i:03d}/{p}", "size": 1, "sha256": sha(f"{'x' if name != 'gone' else ''}{p}{i}")} for p in "ab"))] + list(extra)}).encode()
        plans = lambda since=0.0: [(t, m) for t, m in d.json(49, since) if m.get("op") == "syncPlan"]
        # What both sides agree on first: the Mac's own folder, whole.
        d.send(49, listing("gone")())
        d.wait(lambda: plans(), 15)
        since = time.time()
        for i in range(60): d.send(49, listing("gone")()); time.sleep(0.05)
        slow = max([x for x in (e.pong(20) for _ in range(5)) if x is not None], default=None)
        time.sleep(5)
        answered = [t for t, m in plans(since) if m.get("steps") is not None]
        gaps = [b - a for a, b in zip(answered, answered[1:])]
        verdict(answered and len(answered) <= 10 and all(g > 0.9 for g in gaps), f"60 listings in 3 s: {len(answered)} planned, {round(min(gaps), 2) if gaps else 'no'} s apart at the least")
        verdict(slow is not None and slow < 1, f"another device's ping comes back in {slow and round(slow, 3)} s meanwhile")
        # Then every folder gone and as many new ones in their place, each with other files: the costliest to plan.
        t0 = time.time(); d.send(49, listing("new")(({"name": "last.txt", "size": 4, "sha256": sha("last")},)))
        last = d.wait(lambda: [t for t, m in plans(t0) if any(s.get("name") == "last.txt" for s in m.get("steps") or [])], 40)
        lines = h.all(r"^Test sync: round with", t0)
        verdict(last and last[0] - t0 < 5, f"the newest listing, of 240 other folders, is planned and done in {last and round(last[0] - t0, 2)} s ({lines[-1][:150] if lines else 'no round'})")
        d.close(); e.close()
    finally: h.stop()


def case_names(out):
    print("== names: another name in every report", flush=True)
    h = Host(out, "names")
    try:
        d = Device(h, h.pair("Test iPad"), {"device": "iPad", "name": "Name 0"})
        d.wait(lambda: d.json(16), 5)
        t0 = time.time(); n = 0
        while time.time() - t0 < 12:
            n += 1; d.send(12, json.dumps({"device": "iPad", "name": f"Name {n}", "fps": 60, "frameAgeMs": 0, "rttMs": 0}).encode()); time.sleep(0.05)
        time.sleep(1)
        lines = h.all(r"now calls itself", t0)
        verdict(1 <= len(lines) <= 2, f"{n} names in 12 s: {len(lines)} counted ({lines[-1:]})")
        verdict(d.pong() is not None and not d.over, "the session goes on")
        d.close()
    finally: h.stop()


CASES = {"unlock": case_unlock, "size": case_size, "listings": case_listings, "names": case_names}

if __name__ == "__main__":
    if len(sys.argv) < 2 or sys.argv[1].startswith("-"): print(__doc__); sys.exit(2)
    out = os.path.abspath(sys.argv[1]); which = sys.argv[2:] or ["all"]
    if os.path.isdir(out) and os.listdir(out): print(f"{out} is not empty"); sys.exit(2)
    if not os.path.exists(HOST): print(f"no {HOST}: swift build -c release first"); sys.exit(2)
    os.makedirs(out, exist_ok=True)
    for w in (CASES if which == ["all"] else which): CASES[w](out)
    bad = [w for ok, w in verdicts if not ok]
    print(f"security-check: {len(verdicts) - len(bad)} of {len(verdicts)} verdicts pass"); sys.exit(1 if bad else 0)
