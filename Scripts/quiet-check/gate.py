#!/usr/bin/env python3
"""What the Mac no longer sends, on loopback (run.sh): its messages counted by a device of this script's own, second by
second. Every host is a synthetic SillHost on 127.0.0.1 alone (SILL_TEST_LOOPBACK, SILL_TEST_SOFTWARE_ENCODER,
SILL_TEST_NO_ROUTER, SILL_TEST_NO_SCREEN, SILL_TEST_LOCK_IGNORE_MAC), whose test tone falls silent for a while
(SILL_TEST_AUDIO_SILENT: chunks of zeros go on coming, as from an app that plays nothing).
  1  a device that takes a rest of the sound (the hello's soundRests): the silence is sent for 10 s, then nothing; the tone's
     first chunk comes at once, a segment's start behind one packet of silence, the seqs unbroken. Then it takes no sound,
     and none comes; everything, and it is back; no picture, and no frame comes and none is encoded; everything, and a
     keyframe comes within half a second.
  2  an older device beside such a one: both get every packet of the silence. The older one leaves: the other's rest begins.
     What the older one is sent in ten silent seconds is what every device was sent before.
The exit status is the number of failed gates. usage: gate.py ROOT OUT"""
import json, os, re, signal, socket, struct, subprocess, sys, threading, time

ROOT, OUT = sys.argv[1], sys.argv[2]
os.makedirs(OUT, exist_ok=True)
HOST = os.environ.get("QUIET_CHECK_HOST") or os.path.join(ROOT, ".build/release/SillHost")
ENV = {"SILL_TEST_LOOPBACK": "1", "SILL_TEST_SOFTWARE_ENCODER": "1", "SILL_TEST_NO_ROUTER": "1", "SILL_TEST_NO_SCREEN": "1",
       "SILL_TEST_LOCK_IGNORE_MAC": "1"}
FRAME, LIST, TICK, AUDIO, TAKES = 1, 2, 13, 43, 65
failures = 0


def gate(name, ok, detail=""):
    global failures
    print(("ok   " if ok else "FAIL ") + name + (f": {detail}" if detail != "" and not ok else ""), flush=True)
    if not ok: failures += 1


class Host:
    def __init__(self, name, extra):
        self.path = os.path.join(OUT, f"{name}.log")
        self.log = open(self.path, "w")
        e = dict(os.environ); e.update(ENV); e.update(extra)
        self.p = subprocess.Popen(["nice", "-n", "10", HOST, "--synthetic", "--audio"], stdout=self.log, stderr=subprocess.STDOUT,
                                  env=e, start_new_session=True)
        self.port = None
        for _ in range(150):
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
    """Connects, says hello, picks the Desktop and keeps every message's time, kind, size and, of the sound, its packets."""
    def __init__(self, port, name, rests):
        self.s = socket.create_connection(("127.0.0.1", port))
        self.lock = threading.Lock()
        self.got = []       # (wall time, kind, bytes with the header, keyframe)
        self.sound = []     # (wall time, stamp, epoch, seq, segment start)
        self.lists = []
        self.open = True
        hello = {"appVersion": "0.7.1", "protocol": 1, "device": name, "audio": ["aac-eld"]}
        if rests: hello["soundRests"] = 1
        self.send(23, hello)
        self.send(6, {"desktop": {}})
        threading.Thread(target=self.read, daemon=True).start()
        threading.Thread(target=self.ping, daemon=True).start()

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
                kind, stamp, key, n = struct.unpack(">BdBI", self.exactly(14))
                body, now = self.exactly(n), time.time()
                self.got.append((now, kind, 14 + n, key == 1))
                if kind == LIST: self.lists.append(json.loads(body))
                if kind == AUDIO and body[0] == 2:
                    epoch, seq, flags, count = struct.unpack(">HIBB", body[1:9])
                    self.sound.append((now, stamp, epoch, seq, flags & 1 == 1))
        except OSError:
            self.open = False

    def close(self):
        self.open = False
        try: self.s.shutdown(socket.SHUT_RDWR)
        except OSError: pass
        self.s.close()

    def count(self, a, b, *kinds): return sum(1 for g in self.got if a <= g[0] < b and g[1] in kinds)
    def bytes(self, a, b, *kinds): return sum(g[2] for g in self.got if a <= g[0] < b and (not kinds or g[1] in kinds))
    def packets(self, a, b): return [p for p in self.sound if a <= p[0] < b]


def until(t): time.sleep(max(0, t - time.time()))


# 1: a device that takes a rest.
host = Host("rests", {"SILL_TEST_AUDIO_SILENT": "20@3"})
try:
    d = Device(host.port, "quiet-new", True)
    while not d.sound and d.open and time.time() - d.got[0][0] < 10 if d.got else True: time.sleep(0.02)
    t0 = d.sound[0][1]                  # the tone's start by its stamps, give or take the codec's 5 ms
    until(t0 + 26); d.send(TAKES, {"sound": False}); muted = time.time()
    until(muted + 3); d.send(TAKES, {}); back = time.time()
    until(back + 2); d.send(TAKES, {"picture": False, "sound": False}); left = time.time()
    until(left + 4); d.send(TAKES, {}); returned = time.time()
    until(returned + 3); end = time.time()
    d.close()
finally:
    host.stop()
log = host.text()
gate("its window list says deviceTakes 1", bool(d.lists) and d.lists[-1].get("deviceTakes") == 1)
gate("the tone's first three seconds come", len(d.packets(t0 + 0.5, t0 + 2.5)) in range(190, 211), len(d.packets(t0 + 0.5, t0 + 2.5)))
gate("ten seconds of the silence come", len(d.packets(t0 + 3.5, t0 + 12.5)) in range(885, 916), len(d.packets(t0 + 3.5, t0 + 12.5)))
gate("then no sound at all", len(d.packets(t0 + 13.3, t0 + 22.9)) == 0, len(d.packets(t0 + 13.3, t0 + 22.9)))
woke = d.packets(t0 + 13.3, t0 + 26)
before = d.packets(t0, t0 + 13.3)
gate("the tone is back", len(woke) > 250, len(woke))
if woke:
    first = woke[0]
    gate("…with a segment's start", first[4] and not any(p[4] for p in woke[1:]))
    # A packet of silence and the codec's 5 ms before the chunk the tone starts in (480 frames each, on whole hundredths).
    gate("…from before its first frame", -0.0251 <= first[1] - (t0 + 0.005 + 23) <= -0.0101, first[1] - t0 - 23.005)
    gate("…at once", first[0] - (t0 + 0.005 + 23) < 0.040, first[0] - t0 - 23.005)
    gate("…in the same epoch, the seqs unbroken", first[2] == before[-1][2] and first[3] == before[-1][3] + 1
         and all(b[3] == a[3] + 1 for a, b in zip(woke, woke[1:])))
gate("the host's log says it rests, once", log.count("nothing is sent until the next sound") == 1, log.count("nothing is sent until the next sound"))
gate("taking no sound: none comes", len(d.packets(muted + 0.2, back)) == 0, len(d.packets(muted + 0.2, back)))
gate("…while the picture goes on", d.count(muted + 0.2, back, FRAME) > 20)
again = d.packets(back, left)
gate("taking it again: it is back within a quarter second", bool(again) and again[0][0] - back < 0.25, again[0][0] - back if again else "none")
gate("taking no picture: no frame comes", d.count(left + 0.3, returned, FRAME) == 0, d.count(left + 0.3, returned, FRAME))
gate("…no sound, and no tick", len(d.packets(left + 0.3, returned)) == 0 and d.count(left + 0.3, returned, TICK) == 0)
rest = [int(m) for m in re.findall(r"enc\.rest (\d+)", log)]
gate("…and none is encoded", sum(rest) > 40, rest)
frames = [g for g in d.got if g[0] >= returned and g[1] == FRAME]
gate("taking it again: a keyframe first", bool(frames) and frames[0][3])
gate("…within half a second", bool(frames) and frames[0][0] - returned < 0.5, frames[0][0] - returned if frames else "none")
gate("…and the picture goes on", len(frames) > 30, len(frames))
if frames: print(f"     the picture was back {1000 * (frames[0][0] - returned):.0f} ms after it was asked for, the sound {1000 * (again[0][0] - back) if again else -1:.0f} ms")
quiet = d.bytes(t0 + 13.3, t0 + 22.9, AUDIO) / 9.6, d.count(t0 + 13.3, t0 + 22.9, AUDIO) / 9.6
awayAfter = d.bytes(left + 0.3, returned) / (returned - left - 0.3)
awayBefore = d.bytes(back + 0.3, left) / (left - back - 0.3)

# 2: an older device beside one that takes a rest.
host = Host("older", {"SILL_TEST_AUDIO_SILENT": "40@1"})
try:
    old = Device(host.port, "quiet-old", False)
    new = Device(host.port, "quiet-new", True)
    while not old.sound and old.open: time.sleep(0.02)
    t0 = old.sound[0][1]
    until(t0 + 23); old.close(); gone = time.time()
    until(gone + 4); new.close()
finally:
    host.stop()
gate("an older device: the silence comes to the end", len(old.packets(t0 + 12, t0 + 22)) in range(980, 1021), len(old.packets(t0 + 12, t0 + 22)))
gate("…and to the other beside it", len(new.packets(t0 + 12, t0 + 22)) in range(980, 1021), len(new.packets(t0 + 12, t0 + 22)))
gate("…with no segment started", not any(p[4] for p in old.packets(t0 + 1, t0 + 22)))
gate("it leaves: the other's rest begins at once", len(new.packets(gone + 0.5, gone + 4)) == 0, len(new.packets(gone + 0.5, gone + 4)))
was = old.bytes(t0 + 12, t0 + 22, AUDIO) / 10, len(old.packets(t0 + 12, t0 + 22)) / 10
for name in ("rests", "older"):
    gate(f"{name}: the host never used the hardware encoder", "hardware HEVC" not in open(os.path.join(OUT, f"{name}.log")).read())
print(f"A silent minute's sound: {60 * was[1]:.0f} messages and {60 * was[0] / 1000:.0f} kB before, {60 * quiet[1]:.0f} and {60 * quiet[0] / 1000:.0f} kB now.")
print(f"A device whose person left: {awayBefore / 1000:.1f} kB/s before, {awayAfter / 1000:.2f} kB/s now (the test pattern's picture and tone).")
print(f"{failures} gates failed")
sys.exit(failures)
