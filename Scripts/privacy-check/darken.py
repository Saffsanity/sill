#!/usr/bin/env python3
"""TEST ONLY (docs/privacy-mode-plan.md, part 2; G4's first cases): Darken this Mac's screen on synthetic test hosts on
loopback, the darkening a dry run, as on every host but Sill.app itself (DarkenPolicy.darkensForReal: PrivacyScreen's
DryCurtain, lines and never a window; the Mac's own input from the SILL_TEST_PRIVACY_INPUT file, never an event
monitor; the lock ScreenLocker's dry run). Each host runs on 127.0.0.1 alone with the software encoder, no router and
no screen (SILL_TEST_LOCK_IGNORE_MAC: the lock's reading is the test's own file, never this Mac's), lives under 30 s
and is killed at the end. One verdict per rule:

  order     the black is up (\"would darken\") before the connect's display wake is counted (rule 5), both stamped
  home      --darken=away and a device at home: nothing darkens; the start line says the switch, and a dry run
  away      --darken=away and a paired device at the remote door: away from a relay on this Mac, it darkens; at home
            (SILL_TEST_REMOTE_ORIGIN=lan), it does not
  wait      --darken=any: dark at the connect, the wait's line at the departure, a return within it, lit at its end
  keys      a pointer move only shows the hint; Sill's own (tagged) key nothing; a key locks (dry), unconfirmed after
            3 s: the ⌃⌘Q hint, and a second key asks no lock
  pass      --darken-keys=pass: a key only shows the ⌃⌘Q hint
  takeback  locked and unlocked at the Mac with no device's input (the lock file): lit, and stays lit
  hold      with --lock-after-session: the dark holds through the lock's wait and its confirmation, lit only after
  quit      SIGTERM while dark: lit before the host exits
  watchdog  SILL_TEST_PRIVACY_STALL=12 while dark: the main thread stops 12 s, the watchdog's dry run says once, 10 s
            into it, that it would quit Sill, and the host goes on after the stall (rule 12; Sill.app itself would end)
  switch    Sill.app's own code for the switches and its Quit, in the bare SillMenuBar binary as a synthetic test host
            (not Sill.app, so the dry run; -requirePairing NO, -virtualDisplay 0, a TLS test client at home): Darken
            this Mac's screen turned on, off (lit at once), on, to only away with the device at home and keys passing
            (lit at once), on again (the ⌃⌘Q hint), the wait to 30 s and the pointer shown while dark (it would show
            it), then Sill's own Quit while dark (lit, then its line); HostSettings saves the five keys in the bare
            binary's defaults domain (SillMenuBar), which the case reads and removes
  pointer   rule 15 (run 6): the dry run would hide the pointer once the black is up (and finds the two private calls
            by name, never calling them), would show it for the lock screen, before the black lifts at the Mac's own
            unlock and at SIGTERM; with --darken-pointer=show it never touches it, and the start line says so
  waits     Settings' wait (run 6), no SILL_TEST_PRIVACY_GRACE: 5 s by default and 30 s with --darken-wait=30, in the
            departure's line, the wait's hint and the start line, and lit that long after the last device left
  keyleft   a key 1 s after the last device left: lit at once, nothing locks; a device back after it: dark again at
            once; a device back inside the next wait: dark goes on; with --lock-after-session a key in the wait locks
            at once, as before, and lights nothing
  renew     rule 15 renewed (run 7): while dark with the pointer hidden, the test host's screens change (`displays N` in
            its input file) and a test client steps the Desktop between SILL_TEST_DISPLAYS' two stops (kind 47): the
            hide made again after each, whatever the dry run reads, each cause's line once per read; with `pointer
            showing` the look hides it again twice and then says once that it still shows; nothing with the pointer
            shown (--darken-pointer=show), and nothing after the black comes down
  drop      run 9 (PR #400's known defect 1), no SILL_TEST_PRIVACY_GRACE: a device silent for 4 s before its connection
            ends (it stopped pinging and reading, then closed: an end after silence) is a drop, and the black stays the
            drop's 30 s, said so; with --darken-drops=wait it waits 5 s, said as a leave. (The Mac's own drops, silent
            away or not draining at home, are DarkenPolicy's check's: on loopback the kernel's buffers take a stopped
            reader's frames for minutes, so a test host never finds it not draining.)
  rawunlock run 9 (defect 7): unlocked at the Mac (the lock file): lit at the raw unlock, before the gate's settled
            "Unlocked" line; locked again before it settled (written as soon as the lift is seen): dark again, said so
  unlockhere run 9 (defect 3), with --lock-after-session: a visit unlocked at the Mac is not locked when the last device
            leaves (its line, no "would lock"); with --lock-after-session=afterunlock it is, as main's
  unlockcarry (Noah's test of 2026-12-08), with --lock-after-session: locked and unlocked at the Mac in the wait after
            the last device left: lit, said with no device kept, and the next device to connect darkens the screen again
  clicks    run 9 (defect 6): the black would take the Mac's own clicks once no device is connected (the wait), would let
            them through again when one comes back, and a click in the wait lights the screen
  voiceover run 9 (defect 12): VoiceOver turning on while dark (the input file's `voiceover on`) locks (dry), not when a
            device's input came just before (a test client's key), not with --darken-voiceover=pass
  hiddenkey run 9 (defect 5): with secure input on (`secure on`), a rise of the key count no observer saw (`hidden key`)
            locks (dry), with its line; Sill's own (`hidden key tagged`) and one with secure input off do nothing
  speakers  run 9 (defect 2): with --darken-speakers=silence, the speakers would be silenced at the raise and play again at
            the lift, each said once (dry: no tap is ever made); without it, never a word of them

Every time is counted from the host's first line on its stdout (run 7): the bare SillMenuBar binary's -SillSetAfter and
-SillQuitAfter count from its launch, which can come 1.6 s after the spawn while other work runs on this Mac (2026-11-25:
three verdicts of `switch` failed for that alone), and a test's own writes and clients wait on the same clock.

    Scripts/privacy-check/darken.py OUT [order|home|away|wait|keys|pass|takeback|hold|quit|watchdog|switch|pointer|waits|keyleft|renew|
                                         drop|rawunlock|unlockhere|unlockcarry|clicks|voiceover|hiddenkey|speakers|vddrop|all]

Needs .build/release/SillHost (and .build/release/SillMenuBar for switch). Exits 1 when a verdict fails."""
import os, re, signal, subprocess, sys, threading, time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
HOST = os.path.join(ROOT, ".build/release/SillHost")
APP = os.path.join(ROOT, ".build/release/SillMenuBar")
APP_KEYS = ("darkenScreen", "darkenOnlyAway", "darkenKeysLock", "darkenWait", "darkenHidesPointer")
CLIENT = os.path.join(ROOT, "Scripts/sillclient.py")
BASE_ENV = {"SILL_TEST_LOOPBACK": "1", "SILL_TEST_SOFTWARE_ENCODER": "1", "SILL_TEST_NO_ROUTER": "1", "SILL_TEST_NO_SCREEN": "1",
            "SILL_TEST_LOCK_IGNORE_MAC": "1", "SILL_TEST_PRIVACY_DISPLAYS": "1"}
DARK = "Privacy (dry run): would darken 1 display; nothing is drawn."
LIGHT = "Privacy (dry run): would light this Mac’s screen again; nothing was drawn."
HINT_LOCK = "Privacy (dry run): would show “This Mac is in use from another device. Press any key or click to lock it.”"
HINT_PASS = "Privacy (dry run): would show “This Mac is in use from another device. To use it here, press Control-Command-Q, then unlock it.”"
DRY_CURTAIN = ("Privacy (dry run): would darken", "Privacy (dry run): would light", "Privacy (dry run): would show")
DRY_START = " A dry run here (only Sill.app itself darkens a Mac’s screen): it says what it would do."
LOCK_DRY = "Privacy (dry run): would lock this Mac now; nothing is locked."
POINTER_HIDE = ("Privacy (dry run): would hide this Mac’s pointer (CGSMainConnectionID and CGSSetConnectionProperty found, and CGCursorIsVisible "
                "to look at it); it stays visible.")
POINTER_ANY_HIDE = "Privacy (dry run): would hide this Mac’s pointer ("
POINTER_RENEW = "Privacy (dry run): would hide this Mac’s pointer again"
STOPS = "Built-in Retina Display:1512x982@2:60:0,0;Virtual Desktop:1920x1080@2:60:1512,0"
DISPLAYS_SETTLE = 0.25   # DarkenPolicy.displaysSettle
POINTER_SHOW = "Privacy (dry run): would show this Mac’s pointer again; it was never hidden."
LIT_KEY = "Privacy: someone pressed a key or clicked on this Mac after the last device left; its screen is lit again, and nothing locks."
UNLOCKED = "Unlocked: this Mac's screen is unlocked; devices see its windows again."
TAKEN_BACK = "Privacy: unlocked on this Mac itself; its screen stays lit until every device has left."
TAKEN_BACK_NONE = "Privacy: unlocked on this Mac itself with no device connected; its screen is lit again."
CLICKS_TAKEN = "Privacy (dry run): would take this Mac’s own clicks on the black, so none reaches an app; nothing is drawn."
CLICKS_LET = "Privacy (dry run): would let clicks through the black again; nothing is drawn."
DROPPED = "Privacy: the last device’s connection dropped; this Mac’s screen stays dark for 30 s in case it comes back, or until a key or click on it."
WATCHDOG_DRY = ("Privacy (dry run): Sill’s main thread hasn’t answered for 10 s while this Mac’s screen was dark; would quit Sill and open "
                "it again; nothing quits.")

verdicts = []


def verdict(ok, what):
    verdicts.append((ok, what))
    print(("ok   " if ok else "FAIL ") + what, flush=True)


def write(path, text):
    with open(path, "w") as f: f.write(text)


class Host:
    """One synthetic host: its stdout's lines with the time each was read, its port. `binary`: SillHost (the CLI), or
    the bare SillMenuBar binary, whose port is the one its "Status: Test Pattern Mode" line names (`port_line`). Its clock
    (`start`: every line's time, and `at`) starts at its first line, the host's own start as it says it (run 7: the bare
    binary's -SillSetAfter counts from its launch, up to 1.6 s after the spawn on a busy Mac); `lag` is the spawn's lead."""
    def __init__(self, out, label, env, args=(), binary=HOST, port_line=None):
        self.lines, self.out, self.label = [], out, label
        e = dict(os.environ); e.update(BASE_ENV); e.update(env)
        self.spawned = time.time()
        self.start = None
        self.said = threading.Event()
        self.p = subprocess.Popen(["nice", "-n", "10", binary, "--synthetic", *args], stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                  env=e, start_new_session=True, text=True, bufsize=1)
        threading.Thread(target=self._read, daemon=True).start()
        # The first line, within 15 s, else the spawn (a host that says nothing fails its verdicts anyway).
        if not self.said.wait(15): self.start = self.spawned
        self.lag = self.start - self.spawned
        self.port = None
        for _ in range(100):
            time.sleep(0.1)
            r = subprocess.run(["lsof", "-nP", "-a", "-p", str(self.p.pid), "-iTCP", "-sTCP:LISTEN"], capture_output=True, text=True)
            if re.findall(r"(\*|\[::\]|0\.0\.0\.0):(\d+) \(LISTEN\)", r.stdout): self.stop(); raise SystemExit(f"{label}: a listener not on loopback")
            ports = re.findall(r"127\.0\.0\.1:(\d+) \(LISTEN\)", r.stdout)
            if port_line:
                named = [m.group(1) for _, l in list(self.lines) for m in [re.search(port_line, l)] if m]
                if named and named[0] in ports: self.port = named[0]; break
            elif ports: self.port = ports[0]; break
        if self.port is None: self.stop(); raise SystemExit(f"{label}: no listening port")

    def _read(self):
        for line in self.p.stdout:
            now = time.time()
            if self.start is None: self.start = now; self.said.set()
            self.lines.append((now - self.start, line.rstrip("\n")))

    def at(self, t):
        d = self.start + t - time.time()
        if d > 0: time.sleep(d)

    def stop(self, signal_=signal.SIGTERM):
        if self.p.poll() is None:
            os.killpg(self.p.pid, signal_)
            try: self.p.wait(5)
            except subprocess.TimeoutExpired: os.killpg(self.p.pid, signal.SIGKILL); self.p.wait()
        time.sleep(0.2)
        with open(os.path.join(self.out, self.label + ".host.log"), "w") as f:
            f.write(f"# times from the host's first line, {self.lag:.3f} s after the spawn\n")
            for t, l in self.lines: f.write(f"{t:8.3f} {l}\n")

    def find(self, text, after=0.0):
        """Every line containing `text` read at or after `after` s: [(seconds in, index, line)]."""
        return [(t, i, l) for i, (t, l) in enumerate(self.lines) if t >= after and text in l]

    def first(self, text, after=0.0):
        f = self.find(text, after)
        return f[0] if f else (None, None, None)


def client(host, label, seconds, start, extra=()):
    """A sillclient session `start` s after the host's start, for `seconds`, in a thread."""
    def run():
        host.at(start)
        r = subprocess.run([sys.executable, "-I", CLIENT, host.port, str(seconds), "desktop", *extra], capture_output=True, text=True,
                           timeout=seconds + 20, env={**os.environ, **BASE_ENV})
        open(os.path.join(host.out, label + ".client.log"), "w").write(r.stdout + r.stderr + f"\nEXIT {r.returncode}\n")
    th = threading.Thread(target=run); th.start()
    return th


def case_order(out):
    print("== order: the black up before the connect's display wake (rule 5)", flush=True)
    h = Host(out, "order", {"SILL_TEST_PRIVACY_LOG": "1", "SILL_TEST_PRIVACY_GRACE": "2"}, ["--darken=any"])
    c = client(h, "order", 3, 1.0)
    c.join(); h.at(7); h.stop()
    _, dark_i, dark = h.first(DARK)
    _, wake_i, wake = h.first("disp.wakeDry for")
    verdict(dark_i is not None and wake_i is not None and dark_i < wake_i,
            f"the black is up before the wake is counted: {dark!r} (line {dark_i}) before {wake!r} (line {wake_i})")
    verdict(bool(h.find("Privacy: this Mac’s screen is dark while a device is connected (1 display).")), "the dark's line")
    verdict(bool(h.find("(test: ")) and bool(re.search(r"Test privacy: [\d.]+ s disp\.wakeDry", wake or "")), "both stamped")


def case_home(out):
    print("== home: only away, a device at home", flush=True)
    h = Host(out, "home", {}, ["--darken=away"])
    c = client(h, "home", 3, 1.0)
    c.join(); h.at(5); h.stop()
    start = h.find("Privacy: Darken this Mac’s screen is on: while a device away from home is connected and for 5 s after the last one leaves "
                   "(30 s after a dropped connection); a key or click on this Mac locks it, and so does starting VoiceOver; the pointer is hidden on the black.")
    verdict(bool(start), "the start line says the switch")
    verdict(len(start) == 1 and start[0][2].endswith(DRY_START), "and that it is a dry run here (only Sill.app itself darkens a Mac's screen)")
    dark = [x for p in DRY_CURTAIN for x in h.find(p)]
    verdict(not dark, f"a device at home darkens nothing under only away: {dark[:1]}")


def case_wait(out):
    print("== wait: dark at the connect, the wait, a return, lit at its end", flush=True)
    h = Host(out, "wait", {"SILL_TEST_PRIVACY_GRACE": "3"}, ["--darken=any"])
    c1 = client(h, "wait-1", 2, 1.0)
    c1.join()
    c2 = client(h, "wait-2", 2, 4.5)
    c2.join(); h.at(11); h.stop()
    left = h.find("Privacy: the last device left; this Mac’s screen stays dark for 3 s in case it comes back, or until a key or click on it.")
    back = h.find("Privacy: a device came back; this Mac’s screen stays dark.")
    lit = h.find("Privacy: this Mac’s screen is lit again.")
    verdict(len(h.find(DARK)) == 1, f"darkened once, the return kept it dark: {len(h.find(DARK))} raises")
    verdict(len(left) == 2 and len(back) == 1, f"the wait's line at each departure ({len(left)}), the return's once ({len(back)})")
    gone2 = left[1][0] if len(left) == 2 else None
    verdict(len(lit) == 1 and gone2 is not None and 2.9 <= lit[0][0] - gone2 <= 3.9,
            f"lit 3 s after the last departure: {[round(t - (gone2 or 0), 2) for t, _, _ in lit]}")
    _, light_i, _ = h.first(LIGHT)
    verdict(light_i is not None and light_i > lit[0][1], "and the dry curtain lifts after the line")


def case_keys(out):
    print("== keys: the pointer, Sill's own key, a key that locks (dry) and does not confirm", flush=True)
    f = os.path.join(out, "keys.input")
    h = Host(out, "keys", {"SILL_TEST_PRIVACY_INPUT": f}, ["--darken=any"])
    c = client(h, "keys", 14, 1.0)
    h.at(3.0); write(f, "move")
    h.at(4.5); write(f, "key tagged")
    h.at(6.0); write(f, "key")
    h.at(11.0); write(f, "key")
    c.join(); h.at(16); h.stop()
    hints = h.find(HINT_LOCK, after=2.9)
    verdict(any(3.0 <= t < 4.4 for t, _, _ in hints), f"a pointer move shows the hint: {[round(t, 2) for t, _, _ in hints]}")
    early = [x for x in h.find(LOCK_DRY) if x[0] < 6.0]
    verdict(not early, f"neither the move nor Sill's own key locks: {early[:1]}")
    tagged = h.find("(tagged: Sill’s own)")
    verdict(bool(tagged), "Sill's own key was read (and did nothing)")
    locking = h.find("Privacy: locking this Mac: someone pressed a key or clicked on it.")
    locks = h.find(LOCK_DRY)
    verdict(len(locking) == 1 and len(locks) == 1 and 6.0 <= locks[0][0] < 7.0, f"a key locks once (dry): {[round(t, 2) for t, _, _ in locks]}")
    failed = h.find("Privacy: couldn’t lock this Mac (it still read unlocked 3 s later); its screen now says to press Control-Command-Q.")
    verdict(len(failed) == 1 and 2.9 <= failed[0][0] - locks[0][0] <= 3.9 if locks else False,
            f"unconfirmed 3 s later: {[round(t, 2) for t, _, _ in failed]}")
    passes = h.find(HINT_PASS, after=9.0)
    verdict(len(passes) >= 2, f"the hint says ⌃⌘Q then, and at the next key: {[round(t, 2) for t, _, _ in passes]}")


def case_pass(out):
    print("== pass: --darken-keys=pass", flush=True)
    f = os.path.join(out, "pass.input")
    h = Host(out, "pass", {"SILL_TEST_PRIVACY_INPUT": f}, ["--darken=any", "--darken-keys=pass"])
    c = client(h, "pass", 6, 1.0)
    h.at(4.0); write(f, "key")
    c.join(); h.at(8); h.stop()
    verdict(bool(h.find("; keys and clicks on this Mac reach its apps, and starting VoiceOver locks it;")), "the start line says keys pass (and VoiceOver locks)")
    verdict(bool(h.find(HINT_PASS, after=3.9)) and not h.find(LOCK_DRY), "a key only shows the ⌃⌘Q hint, no lock")


def case_takeback(out):
    print("== takeback: locked and unlocked at the Mac, no device typed", flush=True)
    lock = os.path.join(out, "takeback.lock"); write(lock, "0")
    h = Host(out, "takeback", {"SILL_TEST_LOCKED_FILE": lock}, ["--darken=any"])
    c = client(h, "takeback", 13, 1.0)
    h.at(3.5); write(lock, "1")
    h.at(6.0); write(lock, "0")
    c.join(); h.at(15); h.stop()
    lifts = h.find(LIGHT)
    verdict(not [x for x in lifts if x[0] < 6.0], "the lock alone lifts nothing (the black sits under the lock screen)")
    back = h.find("Privacy: unlocked on this Mac itself; its screen stays lit until every device has left.")
    verdict(len(back) == 1 and back[0][0] >= 6.0, f"the unlock is the Mac's own: {[round(t, 2) for t, _, _ in back]}")
    unlocked = h.find(UNLOCKED, after=6.0)
    verdict(bool(lifts) and bool(unlocked) and 6.0 <= lifts[0][0] <= 7.6 and lifts[0][0] < unlocked[0][0] - 1.5,
            f"lit at the raw unlock (run 9), {round(lifts[0][0] - 6.0, 2) if lifts else None} s after it was written, "
            f"{round(unlocked[0][0] - lifts[0][0], 2) if lifts and unlocked else None} s before the gate's settled unlock")
    verdict(len(lifts) == 1 and len(h.find(DARK)) == 1, f"lit once, and not darkened again while the device stays ({len(lifts)} lifts)")


def case_hold(out):
    print("== hold: the dark holds through the lock's wait and confirmation", flush=True)
    h = Host(out, "hold", {"SILL_TEST_PRIVACY_GRACE": "3"}, ["--darken=any", "--lock-after-session"])
    c = client(h, "hold", 2, 1.0)
    c.join(); h.at(12); h.stop()
    asked, _, _ = h.first("Privacy (dry run): would lock this Mac now")
    outcome, _, _ = h.first("Privacy: couldn’t lock this Mac (it still read unlocked 3 s later); its display sleeps instead.")
    lit, _, _ = h.first(LIGHT)
    verdict(asked is not None and outcome is not None and lit is not None and lit >= outcome >= asked,
            f"the lock asked at {asked}, its outcome at {outcome}, and only then lit at {lit}")
    verdict(lit is not None and asked is not None and lit - asked <= 3 + 1.5, "lit within the confirmation and a tick")


def case_away(out):
    print("== away: only away, a paired device at the remote door (from a relay on this Mac: away; SILL_TEST_REMOTE_ORIGIN=lan: home)", flush=True)
    for origin, away in (("", True), ("lan", False)):
        label = "away" if away else "away-lan"
        d = os.path.join(out, label + ".remote"); os.makedirs(d, exist_ok=True); os.chmod(d, 0o700)
        env = {"SILL_TEST_REMOTE_DIR": d}
        if origin: env["SILL_TEST_REMOTE_ORIGIN"] = origin
        h = Host(out, label, env, ["--remote", "--darken=away"])
        h.at(1.5)
        _, _, door = h.first("Remote access: listening on port")
        _, _, offer = h.first("sill://pair")
        port = re.search(r"port (\d+)", door or "")
        link = re.search(r"(sill://pair\S+)", offer or "")
        if not port or not link:
            h.stop(); verdict(False, f"{label}: no remote door or pairing link ({door!r}, {offer!r})"); continue
        ident = os.path.join(out, label + ".id")
        pair = subprocess.run([sys.executable, "-I", CLIENT, port.group(1), "2", "none", f"--pair-url={link.group(1)}", f"--identity={ident}"],
                              capture_output=True, text=True, timeout=30, env={**os.environ, **BASE_ENV})
        open(os.path.join(out, label + "-pair.client.log"), "w").write(pair.stdout + pair.stderr + f"\nEXIT {pair.returncode}\n")
        session = subprocess.run([sys.executable, "-I", CLIENT, port.group(1), "3", "desktop", "--tls", f"--identity={ident}"],
                                 capture_output=True, text=True, timeout=30, env={**os.environ, **BASE_ENV})
        open(os.path.join(out, label + ".client.log"), "w").write(session.stdout + session.stderr + f"\nEXIT {session.returncode}\n")
        h.at(time.time() - h.start + 1.0); h.stop()
        # The pairing client stays for its 2 s as a session of its own: away too, so the dark comes with it, and the
        # session after it comes back within the wait.
        dark = h.find(DARK)
        line = h.find("Privacy: this Mac’s screen is dark while a device away from home is connected (1 display).")
        back = h.find("Privacy: a device came back; this Mac’s screen stays dark.")
        if away:
            verdict(len(dark) == 1 and bool(line) and bool(back),
                    f"a paired device at the remote door from a relay on this Mac (away) darkens it: {len(dark)} raise, its session back within the wait")
        else:
            verdict(not dark and not line, f"the same device from this network (at home) darkens nothing: {len(dark)} raises")


def case_quit(out):
    print("== quit: SIGTERM while dark", flush=True)
    h = Host(out, "quit", {}, ["--darken=any"])
    c = client(h, "quit", 10, 1.0)
    h.at(3.5); h.stop()
    c.join()
    q = h.find("Privacy: Sill is quitting; this Mac’s screen is lit again.")
    lit = h.find(LIGHT)
    verdict(bool(q) and bool(lit) and lit[0][1] < q[0][1], f"lit, then its line, as the host quits: {len(lit)} lifts, {len(q)} lines")


def case_watchdog(out):
    print("== watchdog: the main thread stops 12 s while dark (SILL_TEST_PRIVACY_STALL)", flush=True)
    h = Host(out, "watchdog", {"SILL_TEST_PRIVACY_STALL": "12", "SILL_TEST_PRIVACY_GRACE": "2"}, ["--darken=any"])
    c = client(h, "watchdog", 20, 1.0)
    c.join(); h.at(26); h.stop()
    dark, _, _ = h.first(DARK)
    stops, _, _ = h.first("Test privacy: the main thread stops for 12 s in 1 s (SILL_TEST_PRIVACY_STALL).")
    goes, _, _ = h.first("Test privacy: the main thread goes on after 12 s (SILL_TEST_PRIVACY_STALL).")
    dog = h.find(WATCHDOG_DRY)
    verdict(dark is not None and stops is not None and stops >= dark, f"the black up at {dark}, the stall announced at {stops}")
    into = [round(t - (stops + 1), 2) for t, _, _ in dog] if stops is not None else []
    # The last beat comes up to a second before the stall, and the watchdog looks once a second: 9 to 11 s into it.
    verdict(len(dog) == 1 and 8.5 <= into[0] <= 12.5, f"the watchdog's dry run says once, 10 s after the last beat: {into} s into the stall")
    verdict(goes is not None and bool(dog) and goes > dog[0][0], f"the stall ends after it ({goes}) and nothing quits: the host goes on")
    left = h.find("Privacy: the last device left;")
    verdict(bool(left) and goes is not None and left[0][0] > goes and bool(h.find(LIGHT)),
            "the device's departure after the stall starts the wait and the screen is lit: the host still runs")


def app_defaults():
    """The darkening's keys the bare binary has saved in its defaults domain (SillMenuBar): {key: value}."""
    out = {}
    for k in APP_KEYS:
        r = subprocess.run(["defaults", "read", "SillMenuBar", k], capture_output=True, text=True)
        if r.returncode == 0: out[k] = r.stdout.strip()
    return out


def case_switch(out):
    print("== switch: Settings' switches and Sill's own Quit, in the bare SillMenuBar binary (a synthetic test host: the dry run)", flush=True)
    if not os.path.exists(APP):
        verdict(False, f"no {APP}: swift build -c release first"); return
    before = app_defaults()
    if before:
        verdict(False, f"the bare binary's defaults already hold {before} (another run's?): left alone, case not run"); return
    steps = ("2 darkenScreen=any; 8 darkenScreen=off; 10 darkenScreen=any; 13 darkenScreen=away,darkenKeysLock=0; 16 darkenScreen=any; "
             "17.5 darkenWait=30,darkenHidesPointer=0")
    try:
        h = Host(out, "switch", {}, ["-requirePairing", "NO", "-virtualDisplay", "0", "-SillLogFile", os.path.join(out, "switch.sill.log"),
                                     "-SillSetAfter", steps, "-SillQuitAfter", "19"], binary=APP, port_line=r"test clients connect to port (\d+)")
    except SystemExit as e:
        verdict(False, f"the bare binary as a test host: {e}")
        h = None
    if h is not None:
        c = client(h, "switch", 16, 4.0, ["--tls", "--identity=" + os.path.join(out, "switch.id"), "--pin=none"])
        h.at(23); h.stop(); c.join()
    saved = app_defaults()
    for k in saved: subprocess.run(["defaults", "delete", "SillMenuBar", k], capture_output=True)
    left = app_defaults()
    if h is None: return
    set_lines = h.find("SillSetAfter ")
    verdict(len(set_lines) == 6, f"the bare binary took the six changes (not Sill.app, which ignores them): {len(set_lines)}")
    dark = h.find(DARK)
    verdict(len(dark) == 3 and dark[0][0] >= 4.0, f"dark at the connect, and again at each switch back on: {[round(t, 2) for t, _, _ in dark]}")
    off_t, off_i, _ = h.first("Privacy: Darken this Mac’s screen is off; this Mac’s screen is lit again.")
    _, off_lit_i, _ = h.first(LIGHT, after=off_t or 0)
    verdict(off_t is not None and 8.0 <= off_t < 9.5 and off_lit_i is not None and off_lit_i > off_i,
            f"turned off: lit at once, its line, then the dry curtain lifts ({off_t})")
    scope_t, scope_i, _ = h.first("Privacy: Darken this Mac’s screen changed, and no device it darkens for is connected; this Mac’s screen is lit again.")
    _, scope_lit_i, _ = h.first(LIGHT, after=scope_t or 0)
    verdict(scope_t is not None and 13.0 <= scope_t < 14.5 and scope_lit_i is not None and scope_lit_i > scope_i,
            f"only away with the device at home: lit at once, with its line ({scope_t})")
    verdict(bool(h.find(HINT_PASS, after=15.9)), "keys passing: the hint at the next dark says ⌃⌘Q")
    quit_t, quit_i, _ = h.first("Privacy: Sill is quitting; this Mac’s screen is lit again.")
    _, quit_lit_i, _ = h.first(LIGHT, after=17.5)
    verdict(quit_t is not None and quit_t >= 19.0 and quit_lit_i is not None and quit_lit_i < quit_i,
            f"Sill's own Quit while dark: lit first, then its line ({quit_t})")
    verdict(len(h.find(LIGHT)) == 3, f"lit three times in all: {[round(t, 2) for t, _, _ in h.find(LIGHT)]}")
    shows = h.find(POINTER_SHOW, after=17.0)
    verdict(bool(shows) and shows[0][0] < 19.0 and not h.find(POINTER_ANY_HIDE, after=17.0),
            f"Hide the pointer too off while dark: it would show the pointer at once, and hides it no more ({[round(t, 2) for t, _, _ in shows]})")
    verdict(saved == {"darkenScreen": "1", "darkenOnlyAway": "0", "darkenKeysLock": "0", "darkenWait": "30", "darkenHidesPointer": "0"},
            f"HostSettings saved the switches as Settings would (on; whenever, so only away off; keys passing; 30 s; the pointer shown): {saved}")
    verdict(not left, f"and the case removed them from the bare binary's defaults: {left}")


def case_pointer(out):
    print("== pointer: hidden after the black, shown for the lock screen, before the lift and at SIGTERM; never with it off", flush=True)
    lock = os.path.join(out, "pointer.lock"); write(lock, "0")
    h = Host(out, "pointer", {"SILL_TEST_LOCKED_FILE": lock}, ["--darken=any"])
    c = client(h, "pointer", 12, 1.0)
    h.at(3.5); write(lock, "1")
    h.at(6.0); write(lock, "0")
    c.join(); h.at(15); h.stop()
    _, dark_i, _ = h.first(DARK)
    hides = h.find(POINTER_ANY_HIDE)
    verdict(dark_i is not None and len(hides) == 1 and hides[0][1] > dark_i,
            f"the pointer hidden once, after the black is up: {[round(t, 2) for t, _, _ in hides]}")
    verdict(len(hides) == 1 and hides[0][2].startswith(POINTER_HIDE),
            f"the two private calls found by name on this Mac, never called: {hides[0][2] if hides else None!r}")
    shows = h.find(POINTER_SHOW)
    lit = h.find(LIGHT)
    verdict(len(shows) == 1 and 3.4 <= shows[0][0] < 6.0, f"shown for the lock screen, the black staying under it: {[round(t, 2) for t, _, _ in shows]}")
    verdict(len(lit) == 1 and lit[0][0] >= 6.0 and bool(shows) and shows[0][1] < lit[0][1],
            "lit at the Mac's own unlock, the pointer shown before it and not hidden again")
    q = Host(out, "pointer-quit", {}, ["--darken=any"])
    cq = client(q, "pointer-quit", 10, 1.0)
    q.at(3.5); q.stop()
    cq.join()
    _, qshow, _ = q.first(POINTER_SHOW)
    _, qlit, _ = q.first(LIGHT)
    _, qquit, _ = q.first("Privacy: Sill is quitting; this Mac’s screen is lit again.")
    verdict(None not in (qshow, qlit, qquit) and qshow < qlit < qquit, "SIGTERM while dark: the pointer shown, then lit, then the quit's line")
    v = Host(out, "pointer-off", {}, ["--darken=any", "--darken-pointer=show"])
    cv = client(v, "pointer-off", 3, 1.0)
    cv.join(); v.at(11); v.stop()
    verdict(bool(v.find(DARK)) and bool(v.find(LIGHT)) and not v.find(POINTER_ANY_HIDE) and not v.find(POINTER_SHOW),
            "--darken-pointer=show: dark and lit, the pointer never touched")
    verdict(bool(v.find("; the pointer stays visible on the black.")), "and the start line says so")


def case_waits(out):
    print("== waits: Settings' wait, 5 s by default and 30 s with --darken-wait=30 (no SILL_TEST_PRIVACY_GRACE)", flush=True)
    for wait, args in ((5, []), (30, ["--darken-wait=30"])):
        label = f"waits-{wait}"
        h = Host(out, label, {}, ["--darken=any", *args])
        c = client(h, label, 2, 1.0)
        c.join(); h.at(1.0 + 2 + wait + 3); h.stop()
        left = h.find(f"Privacy: the last device left; this Mac’s screen stays dark for {wait} s in case it comes back, or until a key or click on it.")
        hint = h.find(f"Privacy (dry run): would show “This Mac’s screen comes back within {wait} seconds. Press any key or click to bring it back now.”")
        lit = h.find("Privacy: this Mac’s screen is lit again.")
        start = h.find(f"while a device is connected and for {wait} s after the last one leaves" + (" (30 s after a dropped connection);" if wait == 5 else ";"))
        verdict(len(start) == 1, f"{wait} s: the start line says the wait")
        verdict(len(left) == 1 and len(hint) == 1 and hint[0][0] >= left[0][0], f"{wait} s: the departure's line, then the wait's hint, say it")
        gap = round(lit[0][0] - left[0][0], 2) if lit and left else None
        verdict(len(lit) == 1 and gap is not None and wait - 0.1 <= gap <= wait + 1.0, f"lit {wait} s after the last device left: {gap} s")


def case_keyleft(out):
    print("== keyleft: a key after the last device left lights the screen at once and locks nothing; a device back", flush=True)
    f = os.path.join(out, "keyleft.input")
    h = Host(out, "keyleft", {"SILL_TEST_PRIVACY_INPUT": f}, ["--darken=any"])
    c1 = client(h, "keyleft-1", 2, 1.0)
    c1.join()
    h.at(4.0); write(f, "key")
    c2 = client(h, "keyleft-2", 2, 6.0)
    c2.join()
    c3 = client(h, "keyleft-3", 2, 9.5)
    c3.join(); h.at(18.5); h.stop()
    left = h.find("Privacy: the last device left;")
    lit_key = h.find(LIT_KEY)
    verdict(len(lit_key) == 1 and bool(left) and 0 < lit_key[0][0] - left[0][0] < 2.0,
            f"a key 1 s after the last device left: lit at once ({[round(t - left[0][0], 2) for t, _, _ in lit_key] if left else None} s after)")
    verdict(not h.find(LOCK_DRY) and not h.find("Privacy: locking this Mac"), "and nothing locks, then or after")
    darks = h.find(DARK)
    verdict(len(darks) == 2 and darks[1][0] >= 6.0, f"a device back after the key: dark again at once ({[round(t, 2) for t, _, _ in darks]})")
    back = h.find("Privacy: a device came back; this Mac’s screen stays dark.")
    verdict(len(back) == 1 and back[0][0] >= 9.5, f"a device back inside the next wait: dark goes on ({[round(t, 2) for t, _, _ in back]})")
    lifts = h.find(LIGHT)
    verdict(len(lifts) == 2 and lifts[0][0] < 5.0 and lifts[1][0] > 14.0, f"lit twice: at the key, and 5 s after the last device left ({[round(t, 2) for t, _, _ in lifts]})")
    f2 = os.path.join(out, "keyleft-lock.input")
    g = Host(out, "keyleft-lock", {"SILL_TEST_PRIVACY_INPUT": f2, "SILL_TEST_PRIVACY_GRACE": "6"}, ["--darken=any", "--lock-after-session"])
    c4 = client(g, "keyleft-lock", 2, 1.0)
    c4.join()
    g.at(4.0); write(f2, "key")
    g.at(14); g.stop()
    gleft = g.find("Privacy: the last device left;")
    locking = g.find("Privacy: locking this Mac: someone pressed a key or clicked on it.")
    verdict(bool(gleft) and len(locking) == 1 and 0 < locking[0][0] - gleft[0][0] < 2.0 and not g.find(LIT_KEY),
            "with --lock-after-session a key in the wait locks at once, as before, and lights nothing")
    verdict(bool(gleft) and "and then while a lock is under way" in gleft[0][2], "the departure's line says a lock may follow")


def renew_line(cause, showing):
    """DarkenPolicy.Words.pointerRenewed: the line Sill.app and the dry run say once per cause and read in a raise."""
    when = {"displays": "after the displays changed", "step": "after a device stepped to another display",
            "warp": "after Sill moved it to another display", "look": "on the black"}[cause]
    return (f"Privacy: this Mac’s pointer was showing again {when}; hidden again." if showing
            else f"Privacy: this Mac’s pointer hidden again {when}, to be sure.")


def stats_total(h, key):
    """The sum of `key`'s counts in the host's [1s] lines."""
    return sum(int(m.group(1)) for _, _, l in h.find("[1s]") for m in [re.search(r"\b" + re.escape(key) + r" (\d+)", l)] if m)


def case_renew(out):
    print("== renew: the pointer's hide made again while dark (rule 15, run 7): the displays changed, a step, the look", flush=True)
    f = os.path.join(out, "renew.input")
    h = Host(out, "renew", {"SILL_TEST_PRIVACY_INPUT": f, "SILL_TEST_DISPLAYS": STOPS}, ["--darken=any"])
    c = client(h, "renew", 11, 1.0, ["--next-display@2", "--next-display@4.5", "--next-display@7.5"])
    h.at(2.0); write(f, "displays 2")
    h.at(4.0); write(f, "pointer showing")
    h.at(6.5); write(f, "displays 1")
    h.at(7.8); write(f, "pointer hidden")
    c.join(); h.at(19.5); h.stop()
    print(f"   (the host's first line {h.lag:.2f} s after its spawn; every time below counts from it)", flush=True)
    _, hide_i, _ = h.first(POINTER_ANY_HIDE)
    said = [x for x in h.find("Privacy: this Mac’s pointer ") if "hidden again" in x[2]]
    verdict(hide_i is not None and bool(said) and all(i > hide_i for _, i, _ in said),
            f"every renewal after the pointer's hide ({len(said)} lines, the hide at line {hide_i})")
    steps = [x for x in h.find("Desktop: display ") if " of 2 (" in x[2]]
    verdict(len(steps) == 3, f"three steps between the two stops reached the host: {[round(t, 2) for t, _, _ in steps]}")
    t2, _, _ = h.first("Test privacy: this Mac’s screens to cover are now 2")
    d1 = h.find(renew_line("displays", False))
    verdict(t2 is not None and len(d1) == 1 and DISPLAYS_SETTLE - 0.05 <= d1[0][0] - t2 < DISPLAYS_SETTLE + 1.0,
            f"the displays changed (it reads nothing): hidden again {round(d1[0][0] - t2, 2) if d1 and t2 else None} s later, once")
    s1 = h.find(renew_line("step", False))
    verdict(len(steps) >= 1 and len(s1) == 1 and 0 <= s1[0][0] - steps[0][0] < 1.0,
            f"the first step: hidden again {round(s1[0][0] - steps[0][0], 2) if s1 and steps else None} s after it, its line once")
    ts, _, _ = h.first("Test privacy: this Mac’s pointer reads as showing from now on")
    look = h.find(renew_line("look", True))
    verdict(ts is not None and len(look) == 1 and 0 <= look[0][0] - ts <= 0.5,
            f"reading as showing: the look hides it again within a tenth of a second and the file's read ({round(look[0][0] - ts, 2) if look and ts else None} s), its line once")
    still = h.find("Privacy: this Mac’s pointer still showed after Sill hid it again twice; it may stay visible on the black.")
    verdict(len(still) == 1 and bool(look) and 0.1 <= still[0][0] - look[0][0] <= 1.0,
            f"two looks later (ten a second since run 9), once, that it still shows ({round(still[0][0] - look[0][0], 2) if still and look else None} s after)")
    s2 = h.find(renew_line("step", True))
    verdict(len(steps) >= 2 and len(s2) == 1 and 0 <= s2[0][0] - steps[1][0] < 1.0,
            "the second step while it reads showing: its line says it was showing")
    t1, _, _ = h.first("Test privacy: this Mac’s screens to cover are now 1")
    d2 = h.find(renew_line("displays", True))
    verdict(t1 is not None and len(d2) == 1 and DISPLAYS_SETTLE - 0.05 <= d2[0][0] - t1 < DISPLAYS_SETTLE + 1.0,
            "the displays changed again while it reads showing: its line says it was showing")
    dry = {cause: h.find(f"{POINTER_RENEW} {when} (a show and a hide at once); it stays visible.")
           for cause, when in (("displays", "after the displays changed"), ("step", "after a device stepped to another display"),
                               ("look", "on the black"), ("warp", "after Sill moved it to another display"))}
    counts = {k: len(v) for k, v in dry.items()}
    verdict(counts == {"displays": 2, "step": 3, "look": 2, "warp": 0},
            f"the dry run would make it again twice for the displays, at each of the three steps (the third's line said already), "
            f"twice at the look and never for a warp (a test host warps nothing): {counts}")
    keys = {k: stats_total(h, "priv.renew" + k.capitalize()) for k in ("displays", "step", "look", "warp")}
    verdict(keys == counts, f"each counted by its cause's key in the stats lines: {keys}")
    lit, lit_i, _ = h.first(LIGHT)
    _, show_i, _ = h.first(POINTER_SHOW)
    late = [x for x in h.find("Privacy (dry run): would hide this Mac’s pointer") if lit_i is not None and x[1] > lit_i]
    verdict(lit_i is not None and show_i is not None and show_i < lit_i and not late,
            f"lit after the last device left, the pointer shown before it, nothing made again after ({len(late)} lines after)")
    v = Host(out, "renew-off", {"SILL_TEST_PRIVACY_INPUT": f + "-off", "SILL_TEST_DISPLAYS": STOPS}, ["--darken=any", "--darken-pointer=show"])
    cv = client(v, "renew-off", 5, 1.0, ["--next-display@2"])
    v.at(2.0); write(f + "-off", "displays 2")
    cv.join(); v.at(7.5); v.stop()
    verdict(bool(v.find(DARK)) and len([x for x in v.find("Desktop: display ") if " of 2 (" in x[2]]) == 1 and bool(v.find("Test privacy: this Mac’s screens to cover are now 2"))
            and not v.find("Privacy (dry run): would hide this Mac’s pointer") and not [x for x in v.find("Privacy: this Mac’s pointer ")],
            "with Hide the pointer too off: dark, a step and a display change, and the pointer never touched")


def case_drop(out):
    print("== drop: a device silent 4 s before its end keeps the 30 s cover; --darken-drops=wait waits 5 s (run 9)", flush=True)
    h = Host(out, "drop", {}, ["--darken=any"])
    c = client(h, "drop", 6, 1.0, ["--stop-ping@2", "--stop-read@2"])
    h.at(40); h.stop(); c.join()
    _, _, gone = h.first("Client left:")
    dropped = h.find(DROPPED)
    lit = h.find("Privacy: this Mac’s screen is lit again.")
    verdict(gone is not None and len(dropped) == 1, f"its end after 4 s of silence and the darkening said a drop: {gone!r}, {len(dropped)}")
    verdict(not h.find("Privacy: the last device left;"), "never said as a leave")
    gap = round(lit[0][0] - dropped[0][0], 2) if lit and dropped else None
    verdict(len(lit) == 1 and gap is not None and 29.9 <= gap <= 31.0, f"lit 30 s after the drop: {gap} s")
    w = Host(out, "drop-wait", {}, ["--darken=any", "--darken-drops=wait"])
    cw = client(w, "drop-wait", 6, 1.0, ["--stop-ping@2", "--stop-read@2"])
    w.at(15); w.stop(); cw.join()
    wleft = w.find("Privacy: the last device left; this Mac’s screen stays dark for 5 s")
    wlit = w.find("Privacy: this Mac’s screen is lit again.")
    wgap = round(wlit[0][0] - wleft[0][0], 2) if wlit and wleft else None
    verdict(bool(w.find("Client left:")) and len(wleft) == 1 and not w.find(DROPPED) and wgap is not None and 4.9 <= wgap <= 6.0,
            f"--darken-drops=wait: the same drop waits 5 s, said as a leave: {wgap} s")


def case_rawunlock(out):
    print("== rawunlock: lit at the raw unlock; locked again before the settle: dark again (run 9)", flush=True)
    lock = os.path.join(out, "rawunlock.lock"); write(lock, "0")
    h = Host(out, "rawunlock", {"SILL_TEST_LOCKED_FILE": lock}, ["--darken=any"])
    c = client(h, "rawunlock", 16, 1.0)
    h.at(3.5); write(lock, "1")
    h.at(5.0); write(lock, "0")
    # Locked again as soon as the lift is seen: within the gate's 2 s settle, whatever the poll's phase.
    seen = None
    for _ in range(80):
        if h.find(LIGHT): seen = time.time() - h.start; break
        time.sleep(0.05)
    write(lock, "1")
    h.at(11.0); write(lock, "0")
    c.join(); h.at(18.5); h.stop()
    lifts = h.find(LIGHT)
    darks = h.find(DARK)
    again = h.find("Privacy: this Mac locked again right after it was unlocked; its screen is dark again.")
    verdict(seen is not None and 5.0 <= seen <= 6.7, f"lit at the raw unlock: {round(seen, 2) if seen else None} s (written at 5.0)")
    verdict(len(again) == 1 and len(darks) == 2 and darks[1][0] > lifts[0][0], f"locked again before the settle: dark again, said so ({len(again)}, {len(darks)} raises)")
    first_unlocked = h.find(UNLOCKED, after=4.0)
    verdict(not [x for x in first_unlocked if x[0] < 11.0], "the gate never settled on the first unlock (the devices' view never moved)")
    verdict(len(lifts) == 2 and lifts[1][0] >= 11.0 and bool(first_unlocked) and lifts[1][0] < first_unlocked[0][0],
            f"the next unlock: lit again at its raw moment, before its settled line ({[round(t, 2) for t, _, _ in lifts]})")


def case_unlockhere(out):
    print("== unlockhere: a visit unlocked at the Mac is not locked when the last device leaves (run 9)", flush=True)
    for args, spared in ((["--lock-after-session"], True), (["--lock-after-session=afterunlock"], False)):
        label = "unlockhere" if spared else "unlockhere-off"
        lock = os.path.join(out, label + ".lock"); write(lock, "0")
        h = Host(out, label, {"SILL_TEST_LOCKED_FILE": lock, "SILL_TEST_PRIVACY_GRACE": "3"}, ["--darken=any", *args])
        c = client(h, label, 8, 1.0)
        h.at(3.0); write(lock, "1")
        h.at(4.5); write(lock, "0")
        c.join(); h.at(17); h.stop()
        spare = h.find("Privacy: the last device left; this Mac was unlocked here at the Mac meanwhile, so it won’t be locked.")
        would = h.find(LOCK_DRY)
        if spared:
            verdict(bool(h.find(TAKEN_BACK)) and len(spare) == 1 and not would, f"unlocked at the Mac during the visit: no lock at its end ({len(spare)}, {len(would)})")
        else:
            verdict(not spare and len(would) == 1, f"--lock-after-session=afterunlock: locked as main's ({len(would)} would lock)")


def case_unlockcarry(out):
    print("== unlockcarry: an unlock at the Mac with no device connected keeps nothing for the next one (2026-12-08)", flush=True)
    lock = os.path.join(out, "unlockcarry.lock"); write(lock, "0")
    # With no device connected nothing polls the lock file: loginwindow's notifications, delivered on cue, make the looks.
    h = Host(out, "unlockcarry", {"SILL_TEST_LOCKED_FILE": lock, "SILL_TEST_LOCK_NOTE": "5.6 screenIsLocked; 7.1 screenIsUnlocked"},
             ["--darken=any", "--lock-after-session"])
    c = client(h, "unlockcarry", 3, 1.0)
    c.join()
    h.at(5.5); write(lock, "1")
    h.at(7.0); write(lock, "0")
    c2 = client(h, "unlockcarry-2", 3, 11.0)
    c2.join(); h.at(16); h.stop()
    gone = h.find("Client left:")
    none = h.find(TAKEN_BACK_NONE)
    darks = h.find(DARK)
    locked = h.find("Locked: this Mac's screen is locked")
    verdict(bool(locked) and 5.5 <= locked[0][0] <= 6.5, f"locked by the file and the note: {[round(t, 2) for t, _, _ in locked]}")
    verdict(bool(gone) and gone[0][0] < 5.5 and len(none) == 1 and none[0][0] >= 7.0 and not h.find(TAKEN_BACK),
            f"unlocked at the Mac in the wait, no device connected: said so, nothing kept ({len(none)}, {bool(h.find(TAKEN_BACK))})")
    verdict(len(darks) == 2 and darks[1][0] >= 11.0, f"the next device darkens the screen again: raises at {[round(t, 2) for t, _, _ in darks]}")


def case_clicks(out):
    print("== clicks: the black would take the Mac's own clicks once no device is connected (run 9)", flush=True)
    f = os.path.join(out, "clicks.input")
    h = Host(out, "clicks", {"SILL_TEST_PRIVACY_INPUT": f}, ["--darken=any"])
    c1 = client(h, "clicks-1", 2, 1.0)
    c1.join()
    c2 = client(h, "clicks-2", 2, 4.5)
    c2.join()
    h.at(8.0); write(f, "click")
    h.at(10.5); h.stop()
    taken = h.find(CLICKS_TAKEN)
    let = h.find(CLICKS_LET)
    left = h.find("Privacy: the last device left;")
    verdict(len(taken) == 2 and len(left) == 2 and all(abs(t - l) < 0.5 for (t, _, _), (l, _, _) in zip(taken, left)),
            f"taken at each departure: {[round(t, 2) for t, _, _ in taken]}")
    verdict(not [x for x in taken if x[0] < 2.9], "never while the device was connected")
    verdict(len(let) == 2 and let[0][0] >= 4.4, f"let through when a device came back, and before the lift: {[round(t, 2) for t, _, _ in let]}")
    lit_key = h.find(LIT_KEY)
    _, light_i, _ = h.first(LIGHT, after=8.0)
    verdict(len(lit_key) == 1 and lit_key[0][0] >= 8.0 and bool(let) and light_i is not None and lit_key[0][1] < let[-1][1] < light_i,
            "a click in the wait lights the screen, the clicks let through before the black comes down")


def case_voiceover(out):
    print("== voiceover: VoiceOver turning on while dark locks (dry), not after a device's input, not with pass (run 9)", flush=True)
    f = os.path.join(out, "voiceover.input")
    # A synthetic host's Desktop takes a device's input only with a scripted pointer to land on (currentSourceRect):
    # without one the device's key is dropped before InputInjector, so it is never Sill's own (run 9's first try).
    path = os.path.join(out, "voiceover.path"); write(path, "0.0 300 200\n")
    h = Host(out, "voiceover", {"SILL_TEST_PRIVACY_INPUT": f, "SILL_TEST_POINTER_PATH": path, "SILL_TEST_INPUT_LOG": "1"}, ["--darken=any"])
    # A device's key at 2.5 s (the client's 1.5 s in), VoiceOver on 0.2 s later: the device's doing; again at 5.0 s: a person's.
    c = client(h, "voiceover", 8, 1.0, ["--key=4@1.5"])
    h.at(2.7); write(f, "voiceover on")
    h.at(5.0); write(f, "voiceover on")
    c.join(); h.at(10); h.stop()
    locking = h.find("Privacy: locking this Mac: VoiceOver started on it, and it would read the covered windows aloud.")
    locks = h.find(LOCK_DRY)
    seen = h.find("VoiceOver turned on")
    verdict(bool(h.find("Test input: key")), "the device's key reached InputInjector (dry), as Sill's own post")
    verdict(len(seen) == 2 and not [x for x in locking if x[0] < 5.0], f"VoiceOver on just after a device's key: no lock (the device turned it on), {len(seen)} read")
    verdict(len(locking) == 1 and 5.0 <= locking[0][0] < 6.0 and len(locks) == 1, f"VoiceOver on while dark, no input of Sill's just before: locks (dry): {[round(t, 2) for t, _, _ in locking]}")
    p = Host(out, "voiceover-pass", {"SILL_TEST_PRIVACY_INPUT": f + "-pass"}, ["--darken=any", "--darken-voiceover=pass"])
    cp = client(p, "voiceover-pass", 4, 1.0)
    p.at(3.0); write(f + "-pass", "voiceover on")
    cp.join(); p.at(6); p.stop()
    verdict(bool(p.find("VoiceOver turned on")) and not p.find(LOCK_DRY), "--darken-voiceover=pass: nothing")


def case_hiddenkey(out):
    print("== hiddenkey: a key a password field kept from the observer, from the key count (run 9)", flush=True)
    f = os.path.join(out, "hiddenkey.input")
    h = Host(out, "hiddenkey", {"SILL_TEST_PRIVACY_INPUT": f}, ["--darken=any"])
    c = client(h, "hiddenkey", 14, 1.0)
    h.at(2.5); write(f, "hidden key")
    h.at(3.5); write(f, "secure on")
    h.at(4.5); write(f, "hidden key tagged")
    h.at(7.5); write(f, "hidden key")
    c.join(); h.at(16); h.stop()
    line = h.find("Privacy: a key was pressed on this Mac while a password field had the keyboard")
    locks = h.find(LOCK_DRY)
    verdict(not [x for x in locks if x[0] < 7.5], "secure input off, and Sill's own key under it: nothing")
    verdict(len(line) == 1 and len(locks) == 1 and 7.5 <= locks[0][0] < 8.6, f"a person's key under secure input locks (dry), with its line: {[round(t, 2) for t, _, _ in locks]}")


def case_speakers(out):
    print("== speakers: Silence this Mac's speakers too, dry: silenced at the raise, back at the lift (run 9)", flush=True)
    silence = "Privacy (dry run): would silence this Mac’s speakers"
    play = "Privacy (dry run): would let this Mac’s speakers play again"
    h = Host(out, "speakers", {}, ["--darken=any", "--darken-speakers=silence"])
    c = client(h, "speakers", 3, 1.0)
    c.join(); h.at(11); h.stop()
    _, raise_i, _ = h.first("Privacy (dry run): would darken")
    _, lift_i, _ = h.first("Privacy (dry run): would light this Mac’s screen again")
    s, p = h.find(silence), h.find(play)
    verdict(len(s) == 1 and len(p) == 1 and raise_i is not None and lift_i is not None and raise_i < s[0][1] < lift_i < p[0][1],
            f"silenced once at the raise, back once at the lift: {len(s)}, {len(p)}")
    o = Host(out, "speakers-off", {}, ["--darken=any"])
    co = client(o, "speakers-off", 3, 1.0)
    co.join(); o.at(11); o.stop()
    verdict(bool(o.find("Privacy (dry run): would darken")) and not o.find("speakers"), "off by default: never a word of the speakers")


VD_STOPS = "Built-in Retina Display:1512x982@2:120:0,0;DELL U2723QE:2560x1440@1:60:1512,0"   # desktop-check's
VD_HOLD = "Privacy: this Mac’s screen stays dark while the Virtual Desktop goes, until its displays settle."


def case_vddrop(out):
    print("== vddrop: the Virtual Desktop first (#460) after a drop's 30 s: lit only once it has gone (run 9, 2026-12-08)", flush=True)
    env = {"SILL_TEST_DISPLAYS": VD_STOPS, "SILL_TEST_VIRTUAL_DESKTOP": "1"}
    for vd in (5, 30):
        label = f"vddrop-{vd}"
        h = Host(out, label, env, ["--virtual-desktop", "--darken=any", f"--virtual-desktop-wait={vd}"])
        # Onto the Virtual Desktop (two steps), then silent from 4.5 s and gone at 8: a drop, 3.5 s unheard at its end.
        c = client(h, label, 8, 1.0, ["--fps=60", "--panel=1133x744", "--room=1133x744", "--device=iPad mini",
                                      "--next-display@1", "--next-display@2.5", "--stop-ping@4.5", "--stop-read@4.5"])
        c.join(); h.at(46); h.stop()
        made = [(t, l) for t, _, l in h.find("Virtual Desktop ") if "said, never made" in l]
        gone = [(t, l) for t, _, l in h.find("Virtual Desktop: ") if re.search(r"removed it", l)]
        dropped = h.find(DROPPED)
        hold = h.find(VD_HOLD)
        lit = h.find(LIGHT)
        verdict(len(made) == 1 and len(dropped) == 1 and not h.find("Privacy: the last device left;"),
                f"{vd} s: made when stepped onto, and the end a drop: {len(made)} made, {len(dropped)} drop lines")
        d = dropped[0][0] if dropped else None
        g = round(gone[0][0] - d, 2) if gone and d is not None else None
        verdict(len(gone) == 1 and g is not None and vd - 0.6 <= g <= vd + 1.6, f"{vd} s: the Virtual Desktop removed {vd} s after the drop: {g} s")
        gap = round(lit[0][0] - d, 2) if lit and d is not None else None
        if vd == 5:
            verdict(len(lit) == 1 and gap is not None and 29.9 <= gap <= 31.0 and not hold,
                    f"5 s: gone 25 s before the drop's 30 s end: lit at it, with no hold: {gap} s, {len(hold)} hold lines")
        else:
            after = round(lit[0][0] - gone[0][0], 2) if lit and gone else None
            verdict(len(hold) == 1 and len(lit) == 1 and after is not None and 0.9 <= after <= 2.1 and gap is not None and gap <= 33.5,
                    f"30 s: both end together: the dark holds while it goes and lights a second after, never before: "
                    f"{len(hold)} hold lines, lit {after} s after the removal, {gap} s after the drop")


CASES = {"order": case_order, "home": case_home, "away": case_away, "wait": case_wait, "keys": case_keys, "pass": case_pass,
         "takeback": case_takeback, "hold": case_hold, "quit": case_quit, "watchdog": case_watchdog, "switch": case_switch,
         "pointer": case_pointer, "waits": case_waits, "keyleft": case_keyleft, "renew": case_renew,
         "drop": case_drop, "rawunlock": case_rawunlock, "unlockhere": case_unlockhere, "unlockcarry": case_unlockcarry, "clicks": case_clicks, "voiceover": case_voiceover,
         "hiddenkey": case_hiddenkey, "speakers": case_speakers, "vddrop": case_vddrop}


if __name__ == "__main__":
    if len(sys.argv) < 2: raise SystemExit(__doc__)
    out = os.path.abspath(sys.argv[1]); os.makedirs(out, exist_ok=True)
    names = sys.argv[2:] or ["all"]
    if names == ["all"]: names = list(CASES)
    if not os.path.exists(HOST): raise SystemExit(f"no {HOST}: swift build -c release first")
    for n in names: CASES[n](out)
    bad = [w for ok, w in verdicts if not ok]
    print(f"darken live: {len(verdicts) - len(bad)} of {len(verdicts)} verdicts ok")
    sys.exit(1 if bad else 0)
