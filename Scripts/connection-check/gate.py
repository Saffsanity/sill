#!/usr/bin/env python3
"""Connection Test's loopback gate (docs/connection-test-plan.md): kind 62 between a device and the Mac, on a synthetic
SillHost on 127.0.0.1 alone (SILL_TEST_LOOPBACK, SILL_TEST_SOFTWARE_ENCODER, SILL_TEST_NO_ROUTER, SILL_TEST_NO_SCREEN,
SILL_TEST_LOCK_IGNORE_MAC: never the hardware encoder, the router or a screen recording; a synthetic host pings no router
and reads no Wi-Fi). Two hosts, one after the other, each under a minute:
  whole    a device runs the whole test: its window list says connectionTest 1; the Mac's own side; the speed down (padding
           alone for 2 s, no frame meanwhile, then an answer); the speed up; the moving picture at the stream's rate, with the
           encoder's figures; the frames back from a keyframe after each; the result heard; and frames after the end
  rules    a device whose hello does not say it gets no kind 62; padding nobody asked for ends the test; more padding than it
           may send too; a stop in the middle of a burst ends it at once; a second device: no speeds, no picture, and one that
           comes in the middle of a test ends it
The exit status is the number of failed gates. Needs `swift build -c release` first (the host).
usage: gate.py ROOT OUT"""
import json, os, re, signal, socket, struct, subprocess, sys, time

ROOT, OUT = sys.argv[1], sys.argv[2]
os.makedirs(OUT, exist_ok=True)
HOST = os.path.join(ROOT, ".build/release/SillHost")
ENV = {"SILL_TEST_LOOPBACK": "1", "SILL_TEST_SOFTWARE_ENCODER": "1", "SILL_TEST_NO_ROUTER": "1", "SILL_TEST_NO_SCREEN": "1",
       "SILL_TEST_LOCK_IGNORE_MAC": "1"}
FRAME, LIST, TEST = 1, 2, 62
failures = 0


def gate(name, ok, detail=""):
    global failures
    print(("ok   " if ok else "FAIL ") + name + (f": {detail}" if detail != "" and not ok else ""), flush=True)
    if not ok: failures += 1


class Host:
    def __init__(self, name):
        self.path = os.path.join(OUT, name + ".log")
        self.log = open(self.path, "w")
        e = dict(os.environ); e.update(ENV)
        self.p = subprocess.Popen(["nice", "-n", "10", HOST, "--synthetic"], stdout=self.log, stderr=subprocess.STDOUT, env=e, start_new_session=True)
        self.port = None
        for _ in range(200):
            time.sleep(0.1)
            r = subprocess.run(["lsof", "-nP", "-a", "-p", str(self.p.pid), "-iTCP", "-sTCP:LISTEN"], capture_output=True, text=True)
            if re.findall(r"(\*|\[::\]|0\.0\.0\.0):(\d+) \(LISTEN\)", r.stdout): self.stop(); raise SystemExit("a listener not on loopback")
            ports = re.findall(r"127\.0\.0\.1:(\d+) \(LISTEN\)", r.stdout)
            if ports: self.port = int(ports[0]); break
        if self.port is None: self.stop(); raise SystemExit("no listening port")

    def stop(self):
        if self.p.poll() is None:
            os.killpg(self.p.pid, signal.SIGTERM)
            try: self.p.wait(5)
            except subprocess.TimeoutExpired: os.killpg(self.p.pid, signal.SIGKILL); self.p.wait()
        self.log.close()

    def text(self): return open(self.path).read()


class Device:
    """A device on a plain loopback door: its hello, the Desktop picked, every message kept with its time."""
    def __init__(self, port, takes=True, select=True):
        self.s = socket.create_connection(("127.0.0.1", port), 5)
        self.s.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
        self.buffer = bytearray()
        self.lists, self.frames, self.answers, self.padding = [], [], [], []
        hello = {"appVersion": "0.8.0", "device": "iPhone (iPhone19,4)"}
        if takes: hello["connectionTest"] = 1
        self.send(23, json.dumps(hello).encode())
        if select: self.send(6, json.dumps({"desktop": {}}).encode())

    def send(self, kind, payload=b""):
        self.s.sendall(struct.pack(">BdBI", kind, time.time(), 0, len(payload)) + payload)

    def ask(self, step, test=7, **more): self.send(TEST, b"\x01" + json.dumps({"test": test, "step": step, **more}).encode())

    def read(self, seconds, until=None):
        """Reads for `seconds`, or until `until()` says so."""
        end = time.time() + seconds
        while time.time() < end and not (until and until()):
            self.s.settimeout(max(0.01, min(0.1, end - time.time())))
            try: data = self.s.recv(1 << 18)
            except socket.timeout: continue
            except OSError: return False
            if not data: return False
            self.buffer += data
            while len(self.buffer) >= 14:
                kind, _, key, size = struct.unpack(">BdBI", self.buffer[:14])
                if len(self.buffer) < 14 + size: break
                payload = bytes(self.buffer[14:14 + size]); del self.buffer[:14 + size]
                now = time.time()
                if kind == FRAME: self.frames.append((now, key == 1, size))
                elif kind == LIST: self.lists.append(json.loads(payload))
                elif kind == TEST:
                    if payload[0] == 2: self.answers.append((now, json.loads(payload[1:])))
                    elif payload[0] == 3: self.padding.append((now, 14 + size))
        return True

    def answer(self, to, seconds, count=1):
        self.read(seconds, lambda: sum(a.get("to") == to for _, a in self.answers) >= count)
        found = [(t, a) for t, a in self.answers if a.get("to") == to]
        return found[count - 1] if len(found) >= count else (None, None)

    def close(self): self.s.close()


PIECE = b"\x03" + os.urandom(64 * 1024 - 15)

# MARK: A whole test

host = Host("whole")
try:
    d = Device(host.port)
    d.read(10, lambda: len(d.frames) > 30)
    gate("whole: the window list says connectionTest 1", any(l.get("connectionTest") == 1 for l in d.lists))
    gate("whole: frames come before it", len(d.frames) > 30, len(d.frames))
    d.ask("start")
    _, a = d.answer("start", 6)
    mac = (a or {}).get("mac", {})
    gate("whole: the Mac's side, its system, model, heat and whether it is online", re.fullmatch(r"\d+\.\d+(\.\d+)?", mac.get("system", "")) is not None
         and re.fullmatch(r"[A-Za-z]+\d+,\d+", mac.get("model", "")) is not None and mac.get("heat") in ("normal", "fair", "serious", "critical")
         and isinstance(mac.get("online"), bool), mac)
    gate("whole: a synthetic host asked no router and read no Wi-Fi", not {"router", "signal", "band"} & set(mac), mac)
    gate("whole: nothing named in it", not {"name", "ssid", "address"} & set(mac), mac)
    gate("whole: nothing skipped, and the stream's own figures", a is not None and "speedSkip" not in a and "pictureSkip" not in a
         and a.get("picture", {}).get("mbps", 0) > 0 and a["picture"].get("software") is True, a)

    began = time.time()
    d.ask("down")
    t, a = d.answer("down", 15)
    size = sum(n for _, n in d.padding)
    gate("whole: the speed down answered", a is not None and "speedSkip" not in a, a)
    span = (d.padding[-1][0] - d.padding[0][0]) if d.padding else 0
    gate(f"whole: padding for 2 s or 100 MB ({size / 1e6:.0f} MB in {span:.2f} s)", 0 < size <= 100_000_000 and (size > 99_000_000 or 1.5 <= span <= 4), (size, span))
    gate("whole: the answer after the last of it", t is not None and t >= d.padding[-1][0])
    # What was on its way as it began may still come.
    gate("whole: no frame while it ran", not [f for f in d.frames if began + 0.5 < f[0] < (t or 0)], len([f for f in d.frames if began + 0.5 < f[0] < (t or 0)]))
    gate("whole: the share sent again is a percentage", a is not None and ("resent" not in a or 0 <= a["resent"] <= 100), a)

    d.ask("up")
    t, a = d.answer("up", 3)
    gate("whole: the Mac takes the speed up", a is not None and "speedSkip" not in a, a)
    began, sent = time.time(), 0
    d.s.settimeout(10)
    while time.time() - began < 2 and sent + 65536 <= 100_000_000:
        d.send(TEST, PIECE); sent += 14 + len(PIECE)
    took = time.time() - began
    d.ask("upEnd")
    before = len(d.frames)
    t, a = d.answer("upEnd", 12)
    mine = sent * 8 / took / 1e6
    gate(f"whole: the speed up as the Mac saw it ({(a or {}).get('mbps')} Mbps; sent at {mine:.0f})", a is not None and mine / 4 < a.get("mbps", 0) < mine * 4, a)
    d.read(3, lambda: len(d.frames) > before + 5)
    after = d.frames[before:]
    gate("whole: the picture back, from a keyframe", len(after) > 5 and after[0][1], after[:2])

    d.ask("picture")
    t0, a = d.answer("picture", 4)
    seconds = (a or {}).get("seconds", 0)
    gate("whole: the picture begins, and says for how long", a is not None and seconds == 8, a)
    before = len(d.frames)
    t1, a = d.answer("picture", seconds + 5, count=2)
    p = (a or {}).get("picture", {})
    gate(f"whole: it ends in time ({(t1 or 0) - (t0 or 0):.1f} s)", t1 is not None and seconds - 1 < t1 - t0 < seconds + 2)
    gate("whole: what the Mac put in, about the stream's rate", p.get("fps") and 0.7 * p["fps"] <= p.get("sent", 0) <= 1.05 * p["fps"], p)
    gate("whole: the encoder's time a frame", 0 < p.get("encodeMs", 0) <= p.get("encodeMaxMs", 0), p)
    gate(f"whole: what its encoder made in the steady seconds, no more than went in ({p.get('encoded')} of {p.get('sent')})", 0 < p.get("encoded", 0) <= p.get("sent", 0), p)
    gate("whole: the first second's time apart, and the settings that advice looks at", p.get("firstMs", 0) > 0 and isinstance(p.get("standard"), bool) and p.get("prioritized") is True, p)
    came = len([f for f in d.frames[before:] if f[0] <= t1]) / max(t1 - t0, 1) if t1 else 0
    gate(f"whole: its frames came ({came:.0f} a second)", came > 5, came)
    report = {"at": 0, "device": {"model": "Someone's iPhone", "link": "wifi"}, "between": {"down": 400, "trips": {"middle": 1, "most": 1, "worst": 2, "jitter": 0, "sent": 50, "lost": 0}},
              "picture": p, "mac": mac}
    d.ask("result", report=report)
    d.ask("end")
    before = len(d.frames)
    d.read(2)
    gate("whole: the stream goes on", len(d.frames) - before > 10, len(d.frames) - before)
    gate("whole: the connection was never dropped", d.read(0.2))
    d.close()
finally:
    host.stop()
log = host.text()
gate("whole: the Mac heard the result", re.search(r"^Connection test: .*: (Good|Fair|Poor)", log, re.M) is not None, re.findall(r"^Connection test.*$", log, re.M))
gate("whole: never the hardware encoder", "hardware HEVC" not in log)

# MARK: The rules

host = Host("rules")
try:
    old = Device(host.port, takes=False)
    old.read(8, lambda: len(old.frames) > 10)
    old.ask("start"); old.ask("down"); old.read(1.5)
    gate("rules: a device that never said it gets no kind 62", not old.answers and not old.padding and len(old.frames) > 10, (old.answers, len(old.padding)))

    second = Device(host.port)
    second.read(3, lambda: len(second.frames) > 5)
    second.ask("start")
    _, a = second.answer("start", 6)
    gate("rules: with another device there, no speeds and no picture, and why", a is not None and a.get("speedSkip") == "streaming" and a.get("pictureSkip") == "streaming" and "mac" in a, a)
    second.ask("down"); second.ask("picture")
    _, no = second.answer("down", 3); _, nopicture = second.answer("picture", 3)
    gate("rules: and asked anyway, neither", no is not None and "speedSkip" in no and not second.padding and nopicture is not None and "pictureSkip" in nopicture, (no, nopicture))
    second.ask("end")
    old.close(); second.read(1)

    # Alone now.
    d = second
    d.answers.clear()
    d.ask("start", test=8); d.answer("start", 6)
    d.send(TEST, PIECE)
    _, a = d.answer("end", 3)
    gate("rules: padding nobody asked for ends the test", a is not None and a.get("speedSkip") == "other", d.answers)

    d.answers.clear()
    d.ask("start", test=9, away=True); d.answer("start", 6)
    d.ask("up", test=9); d.answer("up", 3)
    for _ in range(90): d.send(TEST, PIECE)          # 5.9 MB of the 5 it may send away from home
    _, a = d.answer("end", 5)
    gate("rules: more than it may send ends it too", a is not None and a.get("test") == 9, d.answers)
    gate("rules: and the device is still served", d.read(0.5))

    d.answers.clear(); d.padding.clear()
    d.ask("start", test=10); d.answer("start", 6)
    d.ask("down", test=10); d.read(0.6)
    d.ask("end", test=10); stopped = time.time()
    before = len(d.frames)
    d.read(2.5)
    late = [t for t, _ in d.padding if t > stopped + 1]
    gate("rules: a stop in the middle of a burst ends it at once", d.padding and not late, len(late))
    gate("rules: and the picture is back", len(d.frames) > before + 5, len(d.frames) - before)

    d.answers.clear()
    d.ask("start", test=11); d.answer("start", 6)
    d.ask("picture", test=11); d.answer("picture", 4)
    third = Device(host.port)
    _, a = d.answer("end", 4)
    gate("rules: another device's coming ends a test", a is not None and a.get("pictureSkip") == "streaming", d.answers)
    third.read(3, lambda: len(third.frames) > 5)
    gate("rules: and it gets the stream", len(third.frames) > 5, len(third.frames))
    third.close(); d.close()
finally:
    host.stop()

print(f"{failures} gates failed")
sys.exit(failures)
