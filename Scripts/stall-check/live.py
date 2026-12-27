#!/usr/bin/env python3
"""TEST ONLY (docs/steps/2026-12-21-fix-host-stall.md): the hang of 2026-12-21 on a test host, and what the fix says and
does. Each case is one synthetic host on loopback (the software encoder, no router, no screen, this Mac's own lock
ignored), under a minute, killed at the end:

  cli     the main queue held for 8 s (SILL_TEST_MAIN_STALL): the watch says so once, with what Sill is in, and that it
          answers again; a device that says hello meanwhile is logged and gets nothing until then, as on 2026-12-21
  app     the same in the bare SillMenuBar binary (Sill.app's code under AppKit, never Sill.app): the main thread's calls
          too, read from its own process
  camera  Sill Camera's feed through a user switch (the bare binary's dry run: no CoreMediaIO): stopped as the account
          leaves the screen, asked for again as it is back, whatever the main thread is doing
  unlock  the CLI with no device: a lock and an unlock posted as loginwindow posts them (each under its own name, the
          test's own names) are both said at once, while the main queue is held
  reopen  (2026-12-22) the CLI stuck for good in every one of its lives, a device connected in the first, with
          SILL_TEST_REOPEN: it ends and starts itself again, the new one answers a device's hello and takes the lock the
          first one owed over (a dry run), and the fourth stays as it is
  again   the same once in the bare SillMenuBar binary, its log file's last lines read; then with -SillReopenWhenStuck NO,
          which stays as it is

    Scripts/stall-check/live.py OUT [cli|app|camera|unlock|reopen|again|all]

Needs .build/release/SillHost and .build/release/SillMenuBar. Nothing is captured, posted, locked or switched. Exits 1
when a verdict fails."""
import ctypes, os, re, signal, ssl, subprocess, sys, threading, time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
CLI = os.path.join(ROOT, ".build/release/SillHost")
APP = os.path.join(ROOT, ".build/release/SillMenuBar")
CLIENT = os.path.join(ROOT, "Scripts/sillclient.py")
# The bare binary's home door speaks TLS 1.3, which the system's own python3 has not (LibreSSL): python.org's then.
PYTHON = sys.executable if ssl.HAS_TLSv1_3 else "/usr/local/bin/python3"
BASE_ENV = {"SILL_TEST_LOOPBACK": "1", "SILL_TEST_SOFTWARE_ENCODER": "1", "SILL_TEST_NO_ROUTER": "1", "SILL_TEST_NO_SCREEN": "1",
            "SILL_TEST_LOCK_IGNORE_MAC": "1"}
verdicts = []


def verdict(ok, what):
    verdicts.append(bool(ok))
    print(("ok   " if ok else "FAIL ") + what, flush=True)


class Host:
    """One synthetic host: its stdout's lines with the time each was read, counted from its start, and its port."""
    def __init__(self, out, label, env, binary=CLI, args=()):
        self.lines, self.out, self.label, self.binary = [], out, label, binary
        self.start = time.time()
        self.p = subprocess.Popen(["nice", "-n", "10", binary, "--synthetic", *args], stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                  env={**os.environ, **BASE_ENV, **env}, start_new_session=True, text=True, bufsize=1)
        self.reader = threading.Thread(target=self._read, daemon=True); self.reader.start()
        self.listening(self.p.pid)

    def listening(self, pid):
        """The port process `pid` (this host, or a later life of it) listens at, on loopback alone."""
        self.port = None
        for _ in range(100):
            time.sleep(0.1)
            r = subprocess.run(["lsof", "-nP", "-a", "-p", str(pid), "-iTCP", "-sTCP:LISTEN"], capture_output=True, text=True)
            if re.findall(r"(\*|\[::\]|0\.0\.0\.0):(\d+) \(LISTEN\)", r.stdout): self.stop(); raise SystemExit(f"{self.label}: a listener not on loopback")
            ports = re.findall(r"127\.0\.0\.1:(\d+) \(LISTEN\)", r.stdout)
            if ports: self.port = ports[0]; return
        self.stop(); raise SystemExit(f"{self.label}: no listening port")

    def lives(self):
        """(when, pid) of each process of a host that starts itself again, the first included."""
        return [(t, int(re.search(r"process (\d+)", l).group(1))) for t, l in self.all(r"^Test watch: process \d+ starts itself again")]

    def life(self, n, seconds):
        """The n-th life's pid, waited for."""
        end = time.time() + seconds
        while time.time() < end:
            if len(self.lives()) >= n: return self.lives()[n - 1][1]
            time.sleep(0.05)
        self.stop(); raise SystemExit(f"{self.label}: no life {n} within {seconds} s")

    def _read(self):
        for line in self.p.stdout: self.lines.append((time.time() - self.start, line.rstrip("\n")))

    def at(self, t):
        d = self.start + t - time.time()
        if d > 0: time.sleep(d)

    def stop(self):
        if self.p.poll() is None:
            os.killpg(self.p.pid, signal.SIGTERM)
            try: self.p.wait(4)
            except subprocess.TimeoutExpired: os.killpg(self.p.pid, signal.SIGKILL); self.p.wait()
        for _, pid in self.lives():          # each later life is its own process group's; only one that is this binary
            r = subprocess.run(["ps", "-ww", "-p", str(pid), "-o", "comm="], capture_output=True, text=True)
            if r.stdout.strip() == self.binary: os.kill(pid, signal.SIGKILL)
        self.reader.join(2)
        with open(os.path.join(self.out, self.label + ".host.log"), "w") as f:
            for t, l in self.lines: f.write(f"{t:8.3f} {l}\n")

    def held(self):
        """When the main queue's hold begins: its line says how long after it."""
        for _ in range(100):
            found = self.all(r"^Test watch: the main queue is held for \d+ s in \d+ s ")
            if found: return found[0][0] + int(re.search(r" in (\d+) s ", found[0][1]).group(1))
            time.sleep(0.1)
        self.stop(); raise SystemExit(f"{self.label}: no hold")

    def all(self, pattern): return [(t, l) for t, l in self.lines if re.search(pattern, l)]
    def times(self, pattern): return [t for t, _ in self.all(pattern)]


def client(h, label, start, seconds, *args):
    """A device's session from `start` on, in a thread: it says hello, over TLS to the bare binary; what it received in OUT/label."""
    if h.binary == APP: args = (*args, "--tls", f"--identity={h.out}/{label}.id", "--pin=none")
    def run():
        h.at(start)
        r = subprocess.run([PYTHON, "-I", CLIENT, h.port, str(seconds), *args, "--hello=0.7.1", f"--dump={h.out}/{label}"], capture_output=True,
                           text=True, timeout=seconds + 20, env={**os.environ, **BASE_ENV})
        open(os.path.join(h.out, label + ".client.log"), "w").write(r.stdout + r.stderr + f"\nEXIT {r.returncode}\n")
    th = threading.Thread(target=run); th.start()
    return th


def lists(h, label):
    """When each window list (kind 2) reached the device, counted from the host's start."""
    at, t0 = [], None
    for line in open(os.path.join(h.out, label, "messages.tsv")):
        if line.startswith("# t0 "): t0 = float(line.split()[2]) - h.start; continue
        p = line.rstrip("\n").split("\t")
        if p[1] == "2": at.append(float(p[0]) + (t0 or 0))
    return at


def held(h, begin, label):
    """The verdicts the two binaries share: the main queue held from `begin` on for 8 s, asked every second, said at 4 s."""
    said = h.all(r"^Watch: Sill's main thread has not answered for \d+ s")
    verdict(len(said) == 1, f"the hang said once: {[(round(t, 1), l[:70]) for t, l in said]}")
    if not said: return
    t, line = said[0]
    n = int(re.search(r"for (\d+) s", line).group(1))
    verdict(4 <= n <= 6, f"4 s after its last answer, within a tick or two: {n} s, at {t:.1f} s")
    verdict(line.endswith("s.") and "Sill is in the test's own hold there, for " in line, f"it names what Sill is in: …{line[-60:]}")
    verdict(re.search(r"it last did at \d\d:\d\d:\d\d", line), "when it last answered")
    verdict(len(h.all(r"^Watch: only Sill\.app opens itself again; ")) == 1, "it isn't Sill.app: it stays as it is, said once")
    back = h.all(r"^Watch: Sill's main thread answers again, after (\d+) s\.$")
    verdict(len(back) == 1 and back[0][0] > t, f"and that it answers again, once: {[(round(a, 1), l) for a, l in back]}")
    hello = h.times(r"^Client hello: ")
    got = lists(h, label)
    end = back[0][0] if back else 0
    verdict(bool(hello) and begin < hello[0] < end, f"a device's hello during the hang is logged ({hello[:1]}, held from {begin:.1f} s), as on 2026-12-21")
    verdict(bool(got) and got[0] >= end - 0.5, f"its first window list only once the main queue runs: {got[0]:.1f} s, back at {end:.1f} s" if got else "no window list at all")
    status = [a for a in h.times(r"^\[(1|30)s\] ") if begin + 0.3 < a < end - 0.3]
    verdict(not status, f"no status line meanwhile: {status}")


def case_cli(out):
    print("== cli: the main queue held, the CLI", flush=True)
    h = Host(out, "cli", {"SILL_TEST_MAIN_WATCH": "1 4", "SILL_TEST_MAIN_STALL": "5 8"})
    try:
        begin = h.held()
        c = client(h, "cli-device", begin + 1.5, 9, "none"); c.join()
        h.at(begin + 11)
    finally: h.stop()
    held(h, begin, "cli-device")
    verdict(not h.all(r"^Watch: the main thread's calls|^Watch:   \d"), "no calls: the CLI's main queue is no one thread's")


def case_app(out):
    print("== app: the main thread held, Sill.app's code in the bare binary", flush=True)
    h = Host(out, "app", {"SILL_TEST_MAIN_WATCH": "1 4", "SILL_TEST_MAIN_STALL": "5 8"}, binary=APP,
             args=("-SillLogFile", os.path.join(out, "app.app.log"), "-requirePairing", "NO", "-SillQuitAfter", "25"))
    try:
        begin = h.held()
        c = client(h, "app-device", begin + 1.5, 9, "none"); c.join()
        h.at(begin + 11)
    finally: h.stop()
    held(h, begin, "app-device")
    calls = [l for _, l in h.all(r"^Watch:   \d+ ")]
    verdict(5 <= len(calls) <= 24 and bool(h.all(r"^Watch: the main thread's calls, the innermost first:$")), f"the main thread's calls, one a line: {len(calls)}")
    verdict(bool(calls) and " libsystem_kernel.dylib " in calls[0], f"the innermost is the kernel's wait: {calls[0] if calls else None}")
    verdict(any(" SillMenuBar " in l for l in calls), "Sill's own call among them")
    verdict(any(" AppKit " in l or " HIToolbox " in l or " CoreFoundation " in l for l in calls), "out to the app's own loop")
    for l in calls: print("       " + l[:150], flush=True)


def case_camera(out):
    print("== camera: Sill Camera's feed through a user switch (dry run), the second one with the main thread held", flush=True)
    flag = os.path.join(out, "camera.lock")
    with open(flag, "w") as f: f.write("0")
    h = Host(out, "camera", {"SILL_TEST_LOCKED_FILE": flag, "SILL_TEST_MAIN_WATCH": "1 4", "SILL_TEST_MAIN_STALL": "17 7"}, binary=APP,
             args=("-SillLogFile", os.path.join(out, "camera.app.log"), "-requirePairing", "NO", "-deviceCamera", "1", "-SillQuitAfter", "40"))
    left, back = r"^Camera: this account is no longer on the Mac's screen; Sill stops feeding Sill Camera until it is back\.$", r"^Camera: this account is back on the Mac's screen; Sill feeds Sill Camera again in 3 s\.$"
    try:
        # A device keeps the lock's once-a-second look going, which reads the test's file.
        begin = h.held()                                                          # about 18 s, for 7
        c = client(h, "camera-device", 2.5, 30, "none")
        def put(at, word):
            h.at(at)
            with open(flag, "w") as f: f.write(word)
            return time.time() - h.start
        a = put(6, "2"); b = put(12, "0")
        d = put(begin + 2, "2")
        put(begin + 9.5, "0")
        c.join()
    finally: h.stop()
    off, on = h.times(left), h.times(back)
    verdict(len(off) == 2 and len(on) == 2, f"each leaving and each return said once: {[round(x, 1) for x in off]}, {[round(x, 1) for x in on]}")
    if len(off) == 2 and len(on) == 2:
        verdict(0 <= off[0] - a < 1.4 and 0 <= on[0] - b < 1.4, f"within a look of the change: {off[0] - a:.2f} s, {on[0] - b:.2f} s")
        gone = h.times(r"^Locked: another user, or the login window, is on this Mac's screen")
        verdict(bool(gone) and off[0] <= gone[0] + 0.01, f"the camera is told no later than the log: {off[0]:.3f} s, the lock's line {gone[0] if gone else None} s")
        hold = h.times(r"^Watch: Sill's main thread answers again")
        verdict(bool(hold) and 0 <= off[1] - d < 1.4 and off[1] < hold[0], f"with the main thread held too: {off[1] - d:.2f} s after the second leaving, the main thread back at {hold[0] if hold else None} s")
    verdict(len(h.all(r"^Camera \(dry run\): Sill would look for Sill Camera's device")) == 1, "the feed's dry run said what it would do, once")


def case_unlock(out):
    print("== unlock: a lock and an unlock posted under loginwindow's two names (the test's own), no device, the main queue held", flush=True)
    lib = ctypes.CDLL("/usr/lib/libSystem.B.dylib")
    name = f"me.saffer.sill.test.stallcheck.{os.getpid()}".encode()
    token = ctypes.c_int(0)
    assert lib.notify_register_check(name, ctypes.byref(token)) == 0
    lib.notify_set_state(token, ctypes.c_uint64(0))
    h = Host(out, "unlock", {"SILL_TEST_LOCK_NOTIFY": name.decode(), "SILL_TEST_MAIN_WATCH": "1 4", "SILL_TEST_MAIN_STALL": "4 10"})
    try:
        begin = h.held()
        h.at(begin + 1.5); lib.notify_set_state(token, ctypes.c_uint64(1)); lib.notify_post(name); a = time.time() - h.start
        # As loginwindow unlocks: the state set back, posted under the other name alone.
        h.at(begin + 4.5); lib.notify_set_state(token, ctypes.c_uint64(0)); lib.notify_post(name + b".unlocked"); b = time.time() - h.start
        h.at(begin + 12)
    finally:
        h.stop(); lib.notify_cancel(token)
    locked, unlocked = h.times(r"^Locked: this Mac's screen is locked"), h.times(r"^Unlocked: ")
    hold = h.times(r"^Watch: Sill's main thread answers again")
    verdict(len(locked) == 1 and 0 <= locked[0] - a < 0.1, f"the lock at once: posted at {a:.2f} s, said at {locked}")
    verdict(len(unlocked) == 1 and 2.0 <= unlocked[0] - b <= 2.6, f"the unlock after its settle: posted at {b:.2f} s, said at {unlocked}")
    verdict(bool(hold) and bool(unlocked) and unlocked[0] < hold[0], f"before the main queue runs again ({hold})")


def up(pid):
    """Whether process `pid` still runs; one that ended and that nobody has waited for yet (a zombie) does not."""
    state = subprocess.run(["ps", "-o", "stat=", "-p", str(pid)], capture_output=True, text=True).stdout.strip()
    return bool(state) and not state.startswith("Z")


def case_reopen(out):
    print("== reopen: stuck for good in every life, a device connected in the first (the CLI)", flush=True)
    folder = os.path.join(out, "reopen-count")
    if os.path.exists(os.path.join(folder, "reopenings")): os.remove(os.path.join(folder, "reopenings"))
    h = Host(out, "reopen", {"SILL_TEST_MAIN_WATCH": "0.5 3", "SILL_TEST_MAIN_STALL": "5 120", "SILL_TEST_REOPEN": folder}, args=("--lock-after-session",))
    try:
        c1 = client(h, "reopen-device1", time.time() - h.start, 20, "none")
        second = h.life(2, 20)
        h.listening(second)
        c2 = client(h, "reopen-device2", time.time() - h.start, 3, "none"); c2.join()
        answered = time.time() - h.start
        fourth = h.life(4, 30)
        time.sleep(11)
        lives = h.lives()
        alive = [up(pid) for _, pid in lives]
        code = h.p.poll()
        c1.join()
    finally: h.stop()
    first = lives[0][1]
    go = h.all(r"^Watch: Sill quits and opens itself again now, ")
    verdict([re.search(r"\((\d) of at most 3 in an hour\)", l).group(1) for _, l in go] == ["1", "2", "3"], f"opened again three times, counted: {[round(t, 1) for t, _ in go]}")
    hung = h.times(r"^Watch: Sill's main thread has not answered for [34] s")
    verdict(len(hung) == 4 and all(a <= b[0] < a + 0.5 for a, b in zip(hung, go)), f"each right after the line that says it is stuck: {[round(t, 1) for t in hung]}")
    verdict(code == 70 and first == h.p.pid, f"the stuck one ended by itself: {code}")
    verdict(len(lives) == 4 and alive == [False, False, False, True], f"four lives, only the last still there: {alive}")
    bound = h.all(r"^Watch: Sill has opened itself again 3 times in the last hour, ")
    verdict(len(bound) == 1 and bound[0][0] > lives[3][0], f"stuck a fourth time: it stays as it is, said once: {[l[:80] for _, l in bound]}")
    got = lists(h, "reopen-device2")
    verdict(bool(got) and lives[1][0] < got[0] < answered, f"the new one answers a device's hello with its window list: {got[:1]}, started at {lives[1][0]:.1f} s")
    opened = h.all(r"^Watch: Sill opened itself again because its main thread had stopped answering \((\d) of ")
    verdict(len(opened) == 3 and all(0 <= t - s[0] < 0.5 for (t, _), s in zip(opened, lives[1:])), "each new one says why it started")
    verdict(0 <= lives[1][0] - go[0][0] < 3, f"the device waits for {lives[1][0] - go[0][0]:.2f} s from the line to the next life")
    # The host's own wait is 30 s here, a dropped device's too: the line is the plain one (PrivacyPolicy.Words.lastLeft).
    # It comes at the second life's start, before any device is there, and ends with the device that is.
    owed = h.times(r"^Privacy: the last device left; this Mac locks in 30 s unless one connects again\.$")
    back = h.times(r"^Privacy: a device connected again within 30 s; this Mac won.t be locked\.$")
    verdict(bool(owed) and 0 <= owed[0] - lives[1][0] < 0.5 and len(back) == 1 and owed[0] < back[0] < answered,
            f"the lock the first one owed is taken over as the second starts: {owed[:1]}, and called off by the device that is back: {back}")
    count = open(os.path.join(folder, "reopenings")).read().splitlines()
    verdict(len(count) == 3 and count[0].endswith("stuck home") and all(" stuck " in l for l in count), f"the count on the disk: {count}")


def case_again(out):
    print("== again: the same once in Sill.app's code (the bare binary), its log file; then turned off for the run", flush=True)
    folder, log = os.path.join(out, "again-count"), os.path.join(out, "again.app.log")
    for f in (os.path.join(folder, "reopenings"), log):
        if os.path.exists(f): os.remove(f)
    env = {"SILL_TEST_MAIN_WATCH": "0.5 3", "SILL_TEST_MAIN_STALL": "5 120", "SILL_TEST_REOPEN": folder}
    h = Host(out, "again", env, binary=APP, args=("-SillLogFile", log, "-requirePairing", "NO"))
    try:
        second = h.life(2, 20)
        h.listening(second)
        client(h, "again-device", time.time() - h.start, 3, "none").join()
        answered = time.time() - h.start
    finally: h.stop()
    lives = h.lives()
    got = lists(h, "again-device")
    verdict(bool(got) and lives[1][0] < got[0] < answered, f"the new one answers a device's hello with its window list: {got[:1]}, started at {lives[1][0]:.1f} s")
    text = open(log).read().splitlines()
    at = [i for i, l in enumerate(text) if "Watch: Sill quits and opens itself again now" in l][:1]
    before = text[:at[0]] if at else []
    verdict(bool(at) and any("has not answered for" in l for l in before) and sum("Watch:   " in l for l in before) >= 5,
            f"in the log's file before it ended: the hang, its calls, and that it opens itself again (line {at} of {len(text)})")
    verdict(bool(at) and any("Watch: Sill opened itself again because" in l for l in text[at[0]:]), "then the new one's own, in the same file")

    h = Host(out, "off", env, binary=APP, args=("-SillLogFile", os.path.join(out, "off.app.log"), "-requirePairing", "NO", "-SillReopenWhenStuck", "NO"))
    try:
        h.at(13)
        alive = h.p.poll() is None
    finally: h.stop()
    verdict(alive and len(h.lives()) == 1 and len(h.all(r"^Watch: Sill doesn't open itself again in this run \(SillReopenWhenStuck is off\)")) == 1,
            "turned off for the run: said once, and it stays as it is")


if __name__ == "__main__":
    if len(sys.argv) < 2: raise SystemExit(__doc__)
    out, which = os.path.abspath(sys.argv[1]), (sys.argv[2] if len(sys.argv) > 2 else "all")
    os.makedirs(out, exist_ok=True)
    cases = {"cli": case_cli, "app": case_app, "camera": case_camera, "unlock": case_unlock, "reopen": case_reopen, "again": case_again}
    if which not in ("all", *cases): raise SystemExit(__doc__)
    for name, run in cases.items():
        if which in ("all", name): run(out)
    print(f"{sum(verdicts)} of {len(verdicts)} verdicts hold", flush=True)
    sys.exit(0 if all(verdicts) else 1)
