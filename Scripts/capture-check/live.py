#!/usr/bin/env python3
"""TEST ONLY (CaptureRestart): when macOS stops the screen capture by itself, the host starts again what streamed, on test
hosts. Each case starts a synthetic CLI host on loopback (the software encoder, no router, no screen: never this Mac's
screen, capture or encoder) whose test pattern's starts follow the TEST ONLY SILL_TEST_CAPTURE_STOP script (a stop by
itself after so many seconds with ScreenCaptureKit's code, a start that fails, one that never answers), and a test
client (Scripts/sillclient.py) that streams its Desktop and saves what arrives when (--dump). This Mac's lock is ignored
(SILL_TEST_LOCK_IGNORE_MAC); the cases `locked` and `away` lock the test host alone (SILL_TEST_LOCKED_FILE). Nothing here captures,
posts input, wakes or sleeps a display. Each host lives under 60 s.

    Scripts/capture-check/live.py OUT [system|person|refused|stopping|hang|recovers|wake|locked|away|all]

Prints one verdict per rule and exits 1 when one fails. Needs .build/release/SillHost."""
import os, re, signal, subprocess, sys, threading, time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
HOST = os.path.join(ROOT, ".build/release/SillHost")
CLIENT = os.path.join(ROOT, "Scripts/sillclient.py")
BASE_ENV = {"SILL_TEST_LOOPBACK": "1", "SILL_TEST_SOFTWARE_ENCODER": "1", "SILL_TEST_NO_ROUTER": "1", "SILL_TEST_NO_SCREEN": "1",
            "SILL_TEST_LOCK_IGNORE_MAC": "1"}
DELAYS = [0.25, 1, 2, 4, 8, 15]

verdicts = []


def verdict(ok, what):
    verdicts.append((ok, what))
    print(("ok   " if ok else "FAIL ") + what, flush=True)


class Host:
    """One synthetic host: its stdout's lines with the time each was read (seconds since its start), and its port."""
    def __init__(self, out, label, env):
        self.lines = []
        self.out = out; self.label = label
        e = dict(os.environ); e.update(BASE_ENV); e.update(env)
        self.start = time.time()
        self.p = subprocess.Popen(["nice", "-n", "10", HOST, "--synthetic"], stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                  env=e, start_new_session=True, text=True, bufsize=1)
        self.reader = threading.Thread(target=self._read, daemon=True); self.reader.start()
        self.port = None
        for _ in range(100):
            time.sleep(0.1)
            r = subprocess.run(["lsof", "-nP", "-a", "-p", str(self.p.pid), "-iTCP", "-sTCP:LISTEN"], capture_output=True, text=True)
            if re.findall(r"(\*|\[::\]|0\.0\.0\.0):(\d+) \(LISTEN\)", r.stdout): self.stop(); raise SystemExit(f"{label}: a listener not on loopback")
            ports = sorted(set(re.findall(r"127\.0\.0\.1:(\d+) \(LISTEN\)", r.stdout)))
            if ports: self.port = ports[0]; break
        if self.port is None: self.stop(); raise SystemExit(f"{label}: no listening port")

    def _read(self):
        for line in self.p.stdout:
            self.lines.append((time.time() - self.start, line.rstrip("\n")))

    def stop(self):
        if self.p.poll() is None:
            os.killpg(self.p.pid, signal.SIGTERM)
            try: self.p.wait(5)
            except subprocess.TimeoutExpired: os.killpg(self.p.pid, signal.SIGKILL); self.p.wait()
        self.reader.join(2)
        with open(os.path.join(self.out, self.label + ".host.log"), "w") as f:
            for t, l in self.lines: f.write(f"{t:8.3f} {l}\n")

    def all(self, pattern, after=0.0, before=1e9):
        rx = re.compile(pattern)
        return [(t, l) for t, l in list(self.lines) if after <= t < before and rx.search(l)]

    def first(self, pattern, after=0.0):
        found = self.all(pattern, after)
        return found[0][0] if found else None


class Client:
    """A sillclient session streaming the Desktop, started `at` seconds after the host's start, `seconds` long, in a
    thread; its output and its --dump (what arrived when) saved under OUT/<label>.client."""
    def __init__(self, host, out, label, at, seconds, extra=()):
        self.dir = os.path.join(out, label + ".client"); os.makedirs(self.dir, exist_ok=True)
        self.host = host; self.at = at; self.out = ""
        def run():
            d = host.start + at - time.time()
            if d > 0: time.sleep(d)
            self.t0 = time.time() - host.start
            r = subprocess.run([sys.executable, "-I", CLIENT, host.port, str(seconds), "desktop", f"--dump={self.dir}", *extra],
                               capture_output=True, text=True, timeout=seconds + 30, env={**os.environ, **BASE_ENV})
            self.out = r.stdout + r.stderr + f"\nEXIT {r.returncode}\n"
            open(os.path.join(out, label + ".client.log"), "w").write(self.out)
        self.th = threading.Thread(target=run); self.th.start()

    def join(self):
        self.th.join()

    def frames(self):
        """(host seconds, frames) for each of the client's seconds."""
        return [(self.t0 + float(t), int(n)) for t, n in re.findall(r"t=\s*([\d.]+)s frames=\s*(\d+)", self.out)]

    def lists(self):
        """(host seconds, active) for each window list that arrived."""
        out = []
        try:
            for row in open(os.path.join(self.dir, "messages.tsv")):
                f = row.rstrip("\n").split("\t")
                if len(f) > 1 and f[1] == "2":
                    m = re.search(r"active=(.*)$", row)
                    out.append((self.t0 + float(f[0]), (m.group(1) if m else "").strip()))
        except OSError:
            pass
        return out

    def frames_between(self, a, b):
        return sum(n for t, n in self.frames() if a <= t < b)


def run_case(out, label, script, seconds, extra_env=None, client_extra=(), during=None):
    env = {"SILL_TEST_CAPTURE_STOP": script}
    env.update(extra_env or {})
    host = Host(out, label, env)
    try:
        client = Client(host, out, label, 0.3, seconds, client_extra)
        if during: during(host)
        client.join()
    finally:
        host.stop()
    return host, client


START = r"^Synthetic capture: "
STOPPED = r"^Test capture: the test pattern stopped by itself"


def starts(host, after=0.0):
    return [t for t, _ in host.all(START, after)]


def nothing(active):
    """A window list's `active` says nothing streams: Swift's Codable writes StreamSource.none as {"none":{}}."""
    return active.replace(" ", "").startswith('{"none"')


# A list's host time is the client's start plus the client's own seconds, which begin at its connection, a little
# after its start: a list sent at a stop can read up to this much before the stop's line.
SKEW = 0.5


def case_system(out):
    """−3821 once, 3 s in: started again in place 0.25 s later, the devices told nothing, the picture back."""
    host, client = run_case(out, "system", "3:-3821", 10)
    stop = host.first(STOPPED)
    verdict(stop is not None and 2.5 < stop < 5, f"system: the test pattern stopped by itself 3 s into its stream (at {stop})")
    line = host.first(r"^Capture: macOS stopped it \(SCStreamErrorDomain -3821\); starting the whole desktop again in 0\.25 s \(try 1 of 6\)\.$")
    verdict(line is not None, "system: said, with the code, the wait and the try's number")
    again = [t for t in starts(host) if stop is not None and t > stop]
    verdict(bool(again) and 0.2 <= again[0] - stop < 1.5, f"system: the test pattern started again {again[0] - stop if again else None} s after the stop (0.25 s and the start)")
    back = host.first(r"^Capture: the whole desktop streams again, [\d.]+ s after the capture stopped \(try 1 of 6\)\.$")
    verdict(back is not None, "system: its return said")
    verdict(not host.all(r"^Capture: gave up|didn’t start again"), "system: no failed try, no giving up")
    nones = [t for t, a in client.lists() if nothing(a) and stop is not None and t > stop - SKEW]
    verdict(not nones, f"system: the device never told nothing streams (a restart in place): {nones}")
    verdict(stop is not None and client.frames_between(stop + 1.5, stop + 6) > 30, f"system: frames again after the restart ({client.frames_between(stop + 1.5, stop + 6) if stop else 0} in 4.5 s)")


def case_person(out):
    """−3817 (a person's stop at the Mac): not started again, the device told nothing streams; its pick brings it back."""
    host, client = run_case(out, "person", "3:-3817", 12, client_extra=("--pick=desktop@8",))
    stop = host.first(STOPPED)
    verdict(stop is not None, f"person: stopped 3 s in (at {stop})")
    verdict(host.first(r"^Capture: stopped on this Mac, not by macOS \(SCStreamErrorDomain -3817\); Sill won’t start it again until a device picks something\.$") is not None,
            "person: said, not started again")
    early = [t for t in starts(host) if stop is not None and stop < t < 8.1]
    verdict(not early, f"person: no start by the host itself after the stop ({early})")
    nones = [t for t, a in client.lists() if nothing(a) and stop is not None and t > stop - SKEW]
    verdict(bool(nones) and nones[0] - stop < 1, f"person: the device told nothing streams ({nones[:1]})")
    picked = [t for t in starts(host) if t > 8.1]
    verdict(bool(picked), f"person: the device's pick 8 s in started it again ({picked[:1]})")
    verdict(client.frames_between(9.5, 12) > 20, "person: frames after the pick")


def case_refused(out):
    """−3801 (macOS withdraws Screen Recording, #505): the device is told so once nothing streams, and still after an ask of its
    own that macOS refuses the same way; a capture that starts takes it back."""
    host, client = run_case(out, "refused", "3:-3801,start:-3801,start:-3801,ok", 12, client_extra=("--pick=desktop@5", "--pick=desktop@8"))
    stop = host.first(STOPPED)
    said = [(client.t0 + float(t), "screenRecordingOff" in rest) for t, rest in re.findall(r"^  settings at ([\d.]+)s (.*)$", client.out, re.M)]
    verdict(stop is not None and bool(said) and not any(off for t, off in said if t < stop - SKEW), f"refused: nothing said while the picture came (stopped at {stop})")
    told = [t for t, off in said if off]
    verdict(stop is not None and bool(told) and told[0] - stop < 1, f"refused: the device told within a second ({told[:1]})")
    verdict(len(starts(host)) >= 2 and not any(not off for t, off in said if told and told[0] < t < 7.5), "refused: still so after the ask macOS refused")
    verdict(bool(said) and not said[-1][1], f"refused: taken back once a capture starts ({said[-1:]})")
    verdict(client.frames_between(9.5, 12) > 20, "refused: frames after it")


def case_stopping(out):
    """A capture macOS stops 1 s after every start: six tries spaced 0.25, 1, 2, 4, 8 and 15 s, then giving up, said."""
    host, client = run_case(out, "stopping", "1:-3821*7", 46)
    stops = [t for t, _ in host.all(STOPPED)]
    st = starts(host)
    verdict(len(stops) == 7, f"stopping: seven stops: the first stream's and six tries' ({len(stops)})")
    gaps = []
    for i, s in enumerate(stops[:6]):
        nxt = [t for t in st if t > s]
        gaps.append(round(nxt[0] - s, 2) if nxt else None)
    ok = all(g is not None and DELAYS[i] - 0.05 <= g < DELAYS[i] + 1.2 for i, g in enumerate(gaps))
    verdict(ok, f"stopping: each try after its wait, 0.25, 1, 2, 4, 8 and 15 s: {gaps}")
    tries = [l for _, l in host.all(r"^Capture: macOS stopped it .*\(try (\d) of 6\)\.$")]
    nums = [int(re.search(r"\(try (\d) of 6\)", l).group(1)) for l in tries]
    verdict(nums == [1, 2, 3, 4, 5, 6], f"stopping: the tries counted on, each stop within 10 s of its start ({nums})")
    gave = host.all(r"^Capture: gave up on the whole desktop after 6 tries in [\d.]+ s: macOS keeps stopping it\. A pick on a device tries again\.$")
    verdict(len(gave) == 1, f"stopping: gave up after the sixth, said ({gave[:1]})")
    if gave:
        after = [t for t in st if t > gave[0][0]]
        verdict(not after, f"stopping: nothing started after giving up ({after})")
        nones = [t for t, a in client.lists() if nothing(a) and t > gave[0][0] - 0.1]
        verdict(bool(nones), "stopping: the device told nothing streams")
        verdict(gave[0][0] - stops[0] < 40, f"stopping: given up {gave[0][0] - stops[0]:.1f} s after the first stop (the waits' 30.25 s and the six runs)")


def case_hang(out):
    """−3805, then starts that never answer (each waited 1 s on a test host): six tries, then quit and reopen Sill, said."""
    host, client = run_case(out, "hang", "2:-3805,hang*12", 52)
    verdict(host.first(r"^Capture: its connection to macOS’s screen capture was interrupted \(SCStreamErrorDomain -3805\); starting the whole desktop again in 0\.25 s \(try 1 of 6\)\.$") is not None,
            "hang: −3805 said, a try in 0.25 s")
    unanswered = host.all(r"macOS’s screen capture didn’t answer a start \(TEST ONLY\) in 1 s")
    verdict(len(unanswered) >= 12, f"hang: each start waited for 1 s and given up on ({len(unanswered)} lines)")
    failed = [int(m) for _, l in host.all(r"^Capture: the whole desktop didn’t start again \(macOS’s screen capture didn’t answer\); trying again in [\d.]+ s \(try (\d) of 6\)\.$")
              for m in re.findall(r"\(try (\d) of 6\)", l)]
    verdict(failed == [2, 3, 4, 5, 6], f"hang: each failed try said, the next one's number ({failed})")
    gave = host.first(r"^Capture: gave up on the whole desktop after 6 tries in [\d.]+ s: macOS’s screen capture isn’t answering Sill\. Quit and reopen Sill to stream again\.$")
    verdict(gave is not None, f"hang: gave up, told to quit and reopen Sill (at {gave})")
    verdict(gave is not None and gave < 50, "hang: within the host's minute")
    verdict(not host.all(r"Capture stream stopped|switch under way"), "hang: no switch left waiting")


def case_recovers(out):
    """−3805, a try whose start and one more try fail, then one that streams: try 2, said."""
    host, client = run_case(out, "recovers", "2:-3805,start:-3805*2", 10)
    verdict(host.first(r"^Capture: the whole desktop didn’t start again \(its connection to macOS’s screen capture was interrupted, SCStreamErrorDomain -3805\); trying again in 1 s \(try 2 of 6\)\.$") is not None,
            "recovers: the failed try said, the next in 1 s")
    back = host.first(r"^Capture: the whole desktop streams again, [\d.]+ s after the capture stopped \(try 2 of 6\)\.$")
    verdict(back is not None and back < 5, f"recovers: streams again at try 2 (at {back})")
    verdict(back is not None and client.frames_between(back + 1, back + 4) > 20, "recovers: frames again")


def case_wake(out):
    """A display that reads asleep at the try: a test host wakes nothing, it counts what it would declare."""
    asleep = os.path.join(out, "wake.asleep"); open(asleep, "w").write("1")
    host, client = run_case(out, "wake", "3:-3821", 8, extra_env={"SILL_TEST_DISPLAY_ASLEEP": asleep})
    stop = host.first(STOPPED)
    woke = host.first(r"^Capture: the display reads asleep; a test host wakes nothing \(disp\.wakeDry\)\.$")
    verdict(stop is not None and woke is not None and stop < woke < stop + 1, f"wake: the display read asleep before the try, nothing woken (at {woke})")
    verdict(host.first(r"^Capture: the whole desktop streams again") is not None, "wake: streams again")


def lock_after_second_try(out, label, value):
    """Tries that fail, and as soon as the second has, the test host's lock file says `value`: the third is due 2 s later,
    the lock read within 1 s. Every start of the test pattern fails from the first stop on (a try makes two, in place, then
    anew, and the lock screen's own start is one too)."""
    lock = os.path.join(out, label + ".lock"); open(lock, "w").write("0")
    locked_at = []
    def during(host):
        end = time.time() + 20
        while time.time() < end and host.first(r"trying again in 2 s \(try 3 of 6\)\.$") is None: time.sleep(0.02)
        open(lock, "w").write(value)
        locked_at.append(time.time() - host.start)
    host, client = run_case(out, label, "2:-3821,start:-3821*12", 12, extra_env={"SILL_TEST_LOCKED_FILE": lock}, during=during)
    verdict(host.first(r"trying again in 2 s \(try 3 of 6\)\.$") is not None, f"{label}: two tries failed before the lock")
    return host, locked_at[0] if locked_at else None


LOCK_DECIDES = r"^Capture: not starting it again: this Mac is locked or another user is on its screen, and the lock decides what streams\.$"


def case_locked(out):
    """Tries that fail, then this Mac's screen locks: its lock screen is the Desktop's picture, so the tries go on
    (CaptureRestart.lockStops, #533: a lid closed under the Desktop)."""
    host, at = lock_after_second_try(out, "locked", "1")
    fourth = host.first(r"\(try 4 of 6\)\.$")
    verdict(at is not None and fourth is not None and fourth > at, f"locked: the third try made all the same, the fourth due (at {fourth}, locked at {at})")
    verdict(not host.all(LOCK_DECIDES), "locked: the lock does not end the tries")


def case_away(out):
    """Tries that fail, then another user takes this Mac's screen: the try at its time is not made, the lock decides (its placeholder)."""
    host, at = lock_after_second_try(out, "away", "2")
    line = host.first(LOCK_DECIDES)
    verdict(line is not None and at is not None and line > at, f"away: the try at its time not made, said (at {line}, away at {at})")
    verdict(not host.all(r"\(try 4 of 6\)"), "away: no fourth try")


CASES = {"system": case_system, "person": case_person, "refused": case_refused, "stopping": case_stopping, "hang": case_hang,
         "recovers": case_recovers, "wake": case_wake, "locked": case_locked, "away": case_away}

if __name__ == "__main__":
    if len(sys.argv) < 2: raise SystemExit(__doc__)
    out = os.path.abspath(sys.argv[1]); os.makedirs(out, exist_ok=True)
    if not os.access(HOST, os.X_OK): raise SystemExit(f"no {HOST}: swift build -c release first")
    which = sys.argv[2:] or ["all"]
    names = list(CASES) if "all" in which else which
    for n in names:
        if n not in CASES: raise SystemExit(f"no case {n}")
        print(f"== {n}", flush=True)
        CASES[n](out)
    bad = [w for ok, w in verdicts if not ok]
    print(f"{len(verdicts) - len(bad)} of {len(verdicts)} verdicts ok", flush=True)
    sys.exit(1 if bad else 0)
