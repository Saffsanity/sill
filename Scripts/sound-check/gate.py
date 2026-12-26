#!/usr/bin/env python3
"""TEST ONLY (issue #706, AudioNoAnswer): what the host does with a sound start that macOS never answers. Every host is a
synthetic SillHost on 127.0.0.1 alone (SILL_TEST_LOOPBACK, SILL_TEST_SOFTWARE_ENCODER, SILL_TEST_NO_ROUTER,
SILL_TEST_NO_SCREEN, SILL_TEST_LOCK_IGNORE_MAC) with Send Audio on, whose test tone answers its starts as
SILL_TEST_AUDIO_ANSWER says; the device is a socket of this script's own that plays the sound.
  never   the first start is never answered, the picture's capture stops by itself at 4 s and is started again, and the
          device picks the Desktop again at 7 s: frames go on, one sound start in all for that connection, the log and the
          device's settings say why; a second device connects at 15 s, and the sound is asked for once more and comes.
  late    the first start is answered after 4 s, a busy Mac: said in the log, no sound from it, tried again 10 s after it was
          asked for, and the sound comes.
  hung    the first start is answered after 14 s, as one that hung: said in the log, and not tried again.
  switch  the first start is never answered, and the device turns Send Audio off and on: asked for once more, and it comes.
  refused the first start fails with an answer: tried again 10 s after, as before, and the sound comes.
  unlock  the Mac locked by another user and unlocked again: the picture is started before the sound is asked for.
What this cannot show: macOS itself holding a picture's start behind a sound's. The exit status is the number of failed gates.
usage: gate.py ROOT OUT [never|late|hung|switch|refused|unlock ...]"""
import json, os, re, signal, socket, struct, subprocess, sys, threading, time

ROOT, OUT, CASES = sys.argv[1], sys.argv[2], sys.argv[3:] or ["never", "late", "hung", "switch", "refused", "unlock"]
os.makedirs(OUT, exist_ok=True)
HOST = os.environ.get("SOUND_CHECK_HOST") or os.path.join(ROOT, ".build/release/SillHost")
ENV = {"SILL_TEST_LOOPBACK": "1", "SILL_TEST_SOFTWARE_ENCODER": "1", "SILL_TEST_NO_ROUTER": "1", "SILL_TEST_NO_SCREEN": "1",
       "SILL_TEST_LOCK_IGNORE_MAC": "1"}
FRAME, SETTINGS, CHANGE, AUDIO = 1, 16, 17, 43
START = "Audio: a test tone"                 # printed as each start is asked for
GAVE_UP = "Audio: macOS did not answer when Sill asked for the test tone (waited 2 s). Sound stays off until a device connects again"
NOTE = "Couldn’t get the sound: macOS didn’t answer. It’s off until a device connects again."
failures = 0


def gate(name, ok, detail=""):
    global failures
    print(("ok   " if ok else "FAIL ") + name + (f": {detail}" if detail != "" and not ok else ""), flush=True)
    if not ok: failures += 1


class Host:
    """One synthetic host: its lines with the time each was read, and its port."""
    def __init__(self, name, extra):
        self.name, self.lines, self.port = name, [], None
        e = dict(os.environ); e.update(ENV); e.update(extra)
        self.p = subprocess.Popen(["nice", "-n", "10", HOST, "--synthetic", "--audio"], stdout=subprocess.PIPE,
                                  stderr=subprocess.STDOUT, env=e, start_new_session=True, text=True, bufsize=1)
        self.reader = threading.Thread(target=self.read, daemon=True); self.reader.start()
        for _ in range(150):
            time.sleep(0.1)
            r = subprocess.run(["lsof", "-nP", "-a", "-p", str(self.p.pid), "-iTCP", "-sTCP:LISTEN"], capture_output=True, text=True)
            if re.findall(r"(\*|\[::\]|0\.0\.0\.0):(\d+) \(LISTEN\)", r.stdout): self.stop(); raise SystemExit("a listener not on loopback")
            ports = re.findall(r"127\.0\.0\.1:(\d+) \(LISTEN\)", r.stdout)
            if ports: self.port = int(ports[0]); break
        if self.port is None: self.stop(); raise SystemExit("no listening port")

    def read(self):
        for line in self.p.stdout: self.lines.append((time.time(), line.rstrip("\n")))

    def stop(self):
        if self.p.poll() is None:
            os.killpg(self.p.pid, signal.SIGTERM)
            try: self.p.wait(5)
            except subprocess.TimeoutExpired: os.killpg(self.p.pid, signal.SIGKILL); self.p.wait()
        self.reader.join(2)
        with open(os.path.join(OUT, f"{self.name}.log"), "w") as f:
            for t, line in self.lines: f.write(f"{t:.3f} {line}\n")

    def times(self, text, after=0.0): return [t for t, line in list(self.lines) if text in line and t >= after]


class Device:
    """Connects, says it plays the sound, picks the Desktop, and keeps when each message came and the settings' words."""
    def __init__(self, port, name):
        self.s = socket.create_connection(("127.0.0.1", port))
        self.lock, self.got, self.notes, self.open = threading.Lock(), [], [], True
        self.send(23, {"appVersion": "0.7.1", "protocol": 1, "device": name, "audio": ["aac-eld"]})
        self.pick()
        threading.Thread(target=self.read, daemon=True).start()
        threading.Thread(target=self.ping, daemon=True).start()

    def pick(self): self.send(6, {"desktop": {}})

    def send(self, kind, body):
        data = body if isinstance(body, bytes) else json.dumps(body).encode()
        with self.lock: self.s.sendall(struct.pack(">BdBI", kind, time.time(), 0, len(data)) + data)

    def ping(self):
        while self.open:
            try: self.send(10, struct.pack(">d", time.time()))
            except OSError: return
            time.sleep(0.25)

    def exactly(self, n):
        parts = []
        while n:
            d = self.s.recv(min(n, 1 << 20))
            if not d: raise OSError("closed")
            parts.append(d); n -= len(d)
        return b"".join(parts)

    def read(self):
        try:
            while True:
                kind, _, _, n = struct.unpack(">BdBI", self.exactly(14))
                body, now = self.exactly(n), time.time()
                self.got.append((now, kind))
                if kind == SETTINGS: self.notes.append((now, json.loads(body).get("audioNote")))
        except OSError:
            self.open = False

    def close(self):
        self.open = False
        try: self.s.shutdown(socket.SHUT_RDWR)
        except OSError: pass
        self.s.close()

    def first(self, kind, limit=10):
        end = time.time() + limit
        while time.time() < end:
            t = next((g[0] for g in list(self.got) if g[1] == kind), None)
            if t is not None: return t
            time.sleep(0.02)
        raise SystemExit(f"no message of kind {kind} within {limit} s")

    def count(self, kind, a, b): return sum(1 for g in list(self.got) if g[1] == kind and a <= g[0] < b)

    def quiet(self, kind, a, b):
        """The longest time without a message of `kind` between a and b."""
        times = [a] + [g[0] for g in list(self.got) if g[1] == kind and a <= g[0] < b] + [b]
        return max(y - x for x, y in zip(times, times[1:]))


def until(t): time.sleep(max(0, t - time.time()))


def never():
    host = Host("never", {"SILL_TEST_AUDIO_ANSWER": "never,ok", "SILL_TEST_CAPTURE_STOP": "4:-3821,ok"})
    try:
        one = Device(host.port, "sound-one")
        t0 = one.first(FRAME)
        until(t0 + 7); one.pick()
        until(t0 + 15); two = Device(host.port, "sound-two"); t1 = time.time()
        until(t1 + 6); end = time.time()
        one.close(); two.close()
    finally:
        host.stop()
    starts = host.times(START)
    gate("never: the sound start is given up on after 2 s, and the log says why, once",
         len(host.times(GAVE_UP)) == 1 and 1.5 < host.times(GAVE_UP)[0] - starts[0] < 3, host.times(GAVE_UP))
    gate("never: frames come while the start hangs", one.count(FRAME, t0, t0 + 3) > 60, one.count(FRAME, t0, t0 + 3))
    gate("never: the picture's capture stopped by itself and came back", one.quiet(FRAME, t0 + 3, t0 + 7) < 2, one.quiet(FRAME, t0 + 3, t0 + 7))
    gate("never: frames go on to the end", one.quiet(FRAME, t0 + 8, end) < 1.5, one.quiet(FRAME, t0 + 8, end))
    gate("never: one sound start in all for that connection", len([t for t in starts if t < t1]) == 1, [round(t - t0, 2) for t in starts])
    gate("never: and no sound", one.count(AUDIO, t0, t1) == 0, one.count(AUDIO, t0, t1))
    said = [n for t, n in one.notes if t < t1]
    gate("never: the device's settings say why", bool(said) and said[-1] == NOTE, said[-3:])
    gate("never: a second device connects: asked for once more", len([t for t in starts if t >= t1]) == 1, [round(t - t1, 2) for t in starts])
    gate("never: …and both hear it", one.count(AUDIO, t1 + 2, end) > 200 and two.count(AUDIO, t1 + 2, end) > 200,
         (one.count(AUDIO, t1 + 2, end), two.count(AUDIO, t1 + 2, end)))
    gate("never: …and the settings no longer say it", bool(two.notes) and two.notes[-1][1] is None, two.notes[-1:])


def late():
    host = Host("late", {"SILL_TEST_AUDIO_ANSWER": "4"})
    try:
        d = Device(host.port, "sound-late")
        t0 = d.first(FRAME)
        until(t0 + 15); d.close()
    finally:
        host.stop()
    said, starts = answered_late(host), host.times(START)
    gate("late: the late answer is in the log, once", len(said) == 1 and bool(re.search(r"answered a sound start 2(\.\d)? s late; that capture was stopped", said[0])), said)
    gate("late: tried again 10 s after the first start, once", len(starts) == 2 and 9.9 < starts[1] - starts[0] < 11.5, [round(t - starts[0], 2) for t in starts])
    gate("late: no sound from the first, and from the second it comes", d.count(AUDIO, t0, starts[-1]) == 0 and d.count(AUDIO, t0 + 12.5, t0 + 15) > 150,
         (d.count(AUDIO, t0, starts[-1]), d.count(AUDIO, t0 + 12.5, t0 + 15)))
    gate("late: the device's settings no longer say it is off", bool(d.notes) and d.notes[-1][1] is None, d.notes[-3:])
    gate("late: frames go on", d.quiet(FRAME, t0, t0 + 15) < 1.5, d.quiet(FRAME, t0, t0 + 15))


def answered_late(host): return [line for _, line in host.lines if "Audio: macOS answered a sound start" in line]


def hung():
    host = Host("hung", {"SILL_TEST_AUDIO_ANSWER": "14"})
    try:
        d = Device(host.port, "sound-hung")
        t0 = d.first(FRAME)
        until(t0 + 28); d.close()
    finally:
        host.stop()
    said = answered_late(host)
    gate("hung: the late answer is in the log, once", len(said) == 1 and bool(re.search(r"answered a sound start 12(\.\d)? s late; that capture was stopped", said[0])), said)
    gate("hung: not tried again, and no sound", len(host.times(START)) == 1 and d.count(AUDIO, t0, t0 + 28) == 0, len(host.times(START)))
    gate("hung: the device's settings still say why", bool(d.notes) and d.notes[-1][1] == NOTE, d.notes[-3:])


def switch():
    host = Host("switch", {"SILL_TEST_AUDIO_ANSWER": "never"})
    try:
        d = Device(host.port, "sound-switch")
        t0 = d.first(FRAME)
        until(t0 + 4); d.send(CHANGE, {"sendAudio": False, "token": 1})
        until(t0 + 6); d.send(CHANGE, {"sendAudio": True, "token": 2}); on = time.time()
        until(on + 4); d.close()
    finally:
        host.stop()
    starts = host.times(START)
    gate("switch: Send Audio off and on asks once more", len(starts) == 2 and 0 <= starts[1] - on < 1, [round(t - on, 2) for t in starts])
    gate("switch: …and the sound comes", d.count(AUDIO, on + 1, on + 4) > 200, d.count(AUDIO, on + 1, on + 4))


def refused():
    host = Host("refused", {"SILL_TEST_AUDIO_END": "0"})
    try:
        d = Device(host.port, "sound-refused")
        t0 = d.first(FRAME)
        until(t0 + 14); d.close()
    finally:
        host.stop()
    starts = host.times(START)
    gate("refused: a start that failed with an answer is tried again 10 s after", len(starts) == 2 and 9.9 < starts[1] - starts[0] < 11.5,
         [round(t - starts[0], 2) for t in starts])
    gate("refused: …and the sound comes", d.count(AUDIO, t0 + 11.5, t0 + 14) > 150, d.count(AUDIO, t0 + 11.5, t0 + 14))
    gate("refused: nothing says the sound is left off", not host.times("Sound stays off"))


def unlock():
    lock = os.path.join(OUT, "unlock.lock")
    def say(v): open(lock, "w").write(v)
    say("0")
    host = Host("unlock", {"SILL_TEST_LOCKED_FILE": lock})
    try:
        d = Device(host.port, "sound-unlock")
        t0 = d.first(FRAME)
        until(t0 + 3); say("2")
        until(t0 + 6); say("0"); back = time.time()
        until(t0 + 13); end = time.time(); d.close()
    finally:
        host.stop()
    unlocked = host.times("Unlocked:", back)
    gate("unlock: the Mac was locked, and unlocked again", len(unlocked) >= 1 and bool(host.times("Audio stopped: this Mac is locked")), len(unlocked))
    if not unlocked: return
    gate("unlock: the picture is started before the sound is asked for", order(host, unlocked[0]) == ["picture", "sound"],
         order(host, unlocked[0]))
    gate("unlock: both are back", d.count(FRAME, end - 2, end) > 30 and d.count(AUDIO, end - 2, end) > 150,
         (d.count(FRAME, end - 2, end), d.count(AUDIO, end - 2, end)))


def order(host, after):
    """The picture's start and the sound's, in the log's own order, from `after` on."""
    return ["picture" if line.startswith("Streaming ") else "sound" for t, line in host.lines
            if t >= after and (line.startswith("Streaming ") or START in line)]


for case in CASES: {"never": never, "late": late, "hung": hung, "switch": switch, "refused": refused, "unlock": unlock}[case]()
for case in CASES:
    gate(f"{case}: the host never used the hardware encoder", "hardware HEVC" not in open(os.path.join(OUT, f"{case}.log")).read())
print(f"{failures} gates failed")
sys.exit(failures)
