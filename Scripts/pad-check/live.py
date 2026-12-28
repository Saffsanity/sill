#!/usr/bin/env python3
"""TEST ONLY: a device's game controllers against synthetic test hosts on loopback (docs/game-controller-plan.md §13.2).
Each case starts .build/release/SillHost --synthetic --pairing (a throwaway identity in a folder of the test's own) with
SILL_TEST_LOOPBACK, SILL_TEST_SOFTWARE_ENCODER, SILL_TEST_NO_ROUTER, SILL_TEST_NO_SCREEN and SILL_TEST_LOCK_IGNORE_MAC,
so nothing touches the hardware encoder, the router, ScreenCaptureKit or this Mac's lock, and SILL_TEST_PADS, so the
host makes no controller (VirtualPads never makes a device on a synthetic host): with `log` it prints each report it
would hand macOS, in hex, with the wall clock. A test client (Scripts/sillclient.py --pads, --pad, --pad-script,
--pad-list, --raw55) pairs by the host's link and plays scripted states. Every host runs under a minute. Prints a
verdict per rule; exits 1 on any FAIL.

    python3 -I Scripts/pad-check/live.py OUT [intact|rules|combined|rates|all]     OUT new or empty
    SILL_PAD_HOST=PATH runs another build's SillHost (a "before" for `rates`)

intact: 240 states at 120 a second, with taps, from a paired client: every report the host builds is the one this
script computes from the state (XboxReports' layout, written out again here), in order, taps as a down then an up, and
each within 50 ms of its send (the median and the worst printed); the device hears `on` with its player.
rules: the watchdog (a held button let go within 1.1 s of silence, one line), an unpaired client (`unpaired`, no
player), the Mac's switch off (`gamepads=0`, `off`), a build that can't (`gamepads=0`, `notReady`), a locked Mac (no
`gamepads` in its locked lists, no report), a client without --pads (no kind 55 at all), a host without an identity
(no `gamepads` in its list), and junk (oversized, unknown types, bad counts) dropped without closing the session.
combined (2026-12-25): a device with two controllers, two players; then Combine Controllers' list: the first player kept and
named by both, its reports the one state sent. Nothing pressed before: the second player removed at once, and made again when each is
its own. Pressed before, as in a game (2026-12-28): no controller removed, the second at rest, and the same one afterwards.
rates (2026-12-20): 2 s of states at 250 a second (a Bluetooth controller) and at 800 (a wired one, through the device's
1 ms spacing), each state its own report: how many reached a report, and each one's delay from its send (median, worst)."""
import json, os, re, signal, statistics, subprocess, sys, threading, time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
HOST = os.environ.get("SILL_PAD_HOST") or os.path.join(ROOT, ".build/release/SillHost")
CLIENT = os.path.join(ROOT, "Scripts/sillclient.py")
BASE_ENV = {"SILL_TEST_LOOPBACK": "1", "SILL_TEST_SOFTWARE_ENCODER": "1", "SILL_TEST_NO_ROUTER": "1", "SILL_TEST_NO_SCREEN": "1",
            "SILL_TEST_LOCK_IGNORE_MAC": "1"}
verdicts = []


def verdict(ok, what):
    verdicts.append((ok, what))
    print(("ok   " if ok else "FAIL ") + what, flush=True)


class Host:
    """One synthetic host: its stdout's lines with their wall times, its port."""
    def __init__(self, out, label, env=None, args=("--pairing",)):
        self.out, self.label, self.lines = out, label, []
        remote = os.path.join(out, label + ".remote"); os.makedirs(remote, exist_ok=True); os.chmod(remote, 0o700)
        e = dict(os.environ); e.update(BASE_ENV); e.update({"SILL_TEST_REMOTE_DIR": remote}); e.update(env or {})
        self.start = time.time()
        self.p = subprocess.Popen(["nice", "-n", "10", HOST, "--synthetic", *args], stdout=subprocess.PIPE,
                                  stderr=subprocess.STDOUT, env=e, start_new_session=True, text=True, bufsize=1)
        threading.Thread(target=self._read, daemon=True).start()
        self.port = None
        for _ in range(100):
            time.sleep(0.1)
            r = subprocess.run(["lsof", "-nP", "-a", "-p", str(self.p.pid), "-iTCP", "-sTCP:LISTEN"], capture_output=True, text=True)
            if re.findall(r"(\*|\[::\]|0\.0\.0\.0):(\d+) \(LISTEN\)", r.stdout): self.stop(); raise SystemExit(f"{label}: a listener not on loopback")
            ports = re.findall(r"127\.0\.0\.1:(\d+) \(LISTEN\)", r.stdout)
            if ports: self.port = ports[0]; break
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

    def all(self, pattern):
        rx = re.compile(pattern)
        return [l for _, l in self.lines if rx.search(l)]

    def link(self):
        for _ in range(50):
            for _, l in self.lines:
                m = re.search(r"(sill://pair\S+)", l)
                if m: return m.group(1)
            time.sleep(0.1)
        return None


def client(host, label, seconds, *args, identity=None):
    r = subprocess.run([sys.executable, "-I", CLIENT, host.port, str(seconds), "none", *args,
                        *([f"--identity={identity}"] if identity else [])],
                       capture_output=True, text=True, timeout=seconds + 30, env={**os.environ, **BASE_ENV})
    text = r.stdout + r.stderr + f"\nEXIT {r.returncode}\n"
    open(os.path.join(host.out, f"{host.label}-{label}.client.log"), "w").write(text)
    return text, r.returncode


def paired(host, out):
    ident = os.path.join(out, host.label + ".id")
    link = host.link()
    if link is None: verdict(False, f"{host.label}: the host printed no pairing link"); return None
    text, code = client(host, "pair", 1, f"--pair-url={link}", identity=ident)
    if "PAIR ok" not in text: verdict(False, f"{host.label}: pairing failed: {text[-300:]}"); return None
    return ident


# XboxReports' layout (Sources/SillHost/PadIdentity.swift: a synthetic host's controller is always the Xbox one), written out
# again here: report 1; four sticks' axes, 16 bits little endian, 32768 at rest, y downwards; the triggers, 10 bits in two bytes
# each; the D-pad 1 to 8 clockwise from up, 0 for none; 15 buttons; Share.
ORDER = [0, 1, None, 2, 3, None, 4, 5, None, None, 9, 8, 10, 6, 7]     # the wire's bits, button 1 first
SHARE = 1 << 11
UP, DOWN, LEFT, RIGHT = 1 << 12, 1 << 13, 1 << 14, 1 << 15


def report(held, lx, ly, rx, ry, lt, rt):
    bits = 0
    for i, b in enumerate(ORDER):
        if b is not None and held & (1 << b): bits |= 1 << i
    up, down = bool(held & UP) and not held & DOWN, bool(held & DOWN) and not held & UP
    left, right = bool(held & LEFT) and not held & RIGHT, bool(held & RIGHT) and not held & LEFT
    hat = {(1, 0, 0, 0): 1, (1, 1, 0, 0): 2, (0, 1, 0, 0): 3, (0, 1, 1, 0): 4, (0, 0, 1, 0): 5, (0, 0, 1, 1): 6,
           (0, 0, 0, 1): 7, (1, 0, 0, 1): 8}.get((int(up), int(right), int(down), int(left)), 0)
    def x(v): return (0 if v <= -32767 else v + 32768).to_bytes(2, "little")
    def y(v): return x(-max(-32767, v))
    return (bytes([1]) + x(lx) + y(ly) + x(rx) + y(ry) + (lt >> 6).to_bytes(2, "little") + (rt >> 6).to_bytes(2, "little")
            + bytes([hat, bits & 0xFF, bits >> 8, 1 if held & SHARE else 0])).hex()


REST = report(0, 0, 0, 0, 0, 0, 0)
A_HELD = report(1, 0, 0, 0, 0, 0, 0)


def intact(out):
    print("== intact: 240 states at 120 a second, taps among them, each report as computed and in time", flush=True)
    h = Host(out, "intact", {"SILL_TEST_PADS": "log"})
    try:
        ident = paired(h, out)
        if not ident: return
        script = os.path.join(out, "intact.pads")
        want = []      # the reports the host must print, in order
        with open(script, "w") as f:
            for i in range(240):
                t = 2 + i / 120
                held = [0, 1, 1 | UP, 2, UP | RIGHT, 0x30000, 1 << 21, DOWN | UP | LEFT][i % 8]
                tapped = 1 << 3 if i % 10 == 5 else 0
                lx, ly = (i * 137) % 65535 - 32767, -((i * 91) % 32767)
                f.write(f"{t:.4f} 0 {held} {tapped} {lx} {ly} 0 {i} {i * 200} 65535\n")
                if tapped:
                    want.append(report(held | tapped, lx, ly, 0, i, i * 200, 65535))
                    want.append(report(held & ~tapped, lx, ly, 0, i, i * 200, 65535))
                want.append(report(held, lx, ly, 0, i, i * 200, 65535))
            # Then everything let go, so the watchdog has nothing to do.
            f.write("4.2 0 0 0 0 0 0 0 0 0\n")
            want.append(report(0, 0, 0, 0, 0, 0, 0))
        # Collapse what the host skips: a report equal to the one before it.
        expect = [r for k, r in enumerate(want) if k == 0 or r != want[k - 1]]
        text, code = client(h, "play", 6, "--tls", "--pads", "--stats", "--pad-list={\"pads\":[{\"slot\":0,\"kind\":\"xbox\",\"name\":\"Xbox Wireless Controller\"}]}@1.5",
                            f"--pad-script={script}", identity=ident)
        verdict(code == 0, f"the client ran (exit {code})")
        verdict(re.search(r"windowList: .* gamepads=1", text) is not None, "the list says gamepads=1 (a test host that logs)")
        verdict(h.all(r"Test pads: player 1 made \(Sill controller, 045e:0b13, 283-byte descriptor\)") != [] and h.all(r"Controllers: sillclient’s Xbox Wireless Controller is player 1\.") != [],
                "player 1 made, with its line")
        heard = [json.loads(m) for m in re.findall(r"pads: (\{.*\})", text)]
        verdict(any(h.get("state") == "on" and h.get("players") == [{"slot": 0, "player": 1}] for h in heard),
                f"the device hears on, slot 0 as player 1: {heard[-1:] if heard else 'nothing'}")
        got = [(t, m.group(1), float(m.group(2))) for t, l in h.lines for m in [re.search(r"Test pads: player 1 report ([0-9a-f]+) at ([0-9.]+)", l)] if m]
        reports = [g[1] for g in got]
        verdict(reports[:len(expect)] == expect, f"every report as computed, in order: {len(reports)} reports, {len(expect)} wanted"
                + ("" if reports[:len(expect)] == expect else f"; first difference at {next((k for k, (a, b) in enumerate(zip(reports, expect)) if a != b), min(len(reports), len(expect)))}"))
        sent = [float(w) for w in re.findall(r"PADSENT seq=\d+ wall=([0-9.]+)", text)]
        verdict(len(sent) == 241, f"241 states sent ({len(sent)})")
        # Each state's own report is the last of its group (a tap's down and up come first): the first printed
        # report that has it, from where the last match was, is when the state took effect.
        idx, lat, j = 0, [], 0
        for i in range(min(240, len(sent))):
            j += 3 if i % 10 == 5 else 1
            r = want[j - 1]
            while idx < len(got) and got[idx][1] != r: idx += 1
            if idx < len(got): lat.append((got[idx][2] - sent[i]) * 1000); idx += 1
        if lat:
            med, worst = statistics.median(lat), max(lat)
            verdict(len(lat) >= 230 and worst < 50, f"each state's report within 50 ms of its send: median {med:.2f} ms, worst {worst:.2f} ms over {len(lat)}")
        else:
            verdict(False, "no state's report matched its send")
        verdict(h.all(r"heard nothing for 1 s") == [], "no watchdog line while states keep coming")
    finally:
        h.stop()


def rates(out):
    print("== rates: 250 and 800 states a second, each its own report", flush=True)
    for rate in (250, 800):
        h = Host(out, f"rate{rate}", {"SILL_TEST_PADS": "log"})
        try:
            ident = paired(h, out)
            if not ident: continue
            script = os.path.join(out, f"rate{rate}.pads")
            n = rate * 2
            want = []
            with open(script, "w") as f:
                for i in range(n):
                    lx = (i * 7) % 30000 + 1
                    f.write(f"{2 + i / rate:.5f} 0 0 0 {lx} 0 0 0 0 0\n")
                    want.append(report(0, lx, 0, 0, 0, 0, 0))
                f.write(f"{2 + n / rate + 0.3:.5f} 0 0 0 0 0 0 0 0 0\n")
            text, code = client(h, "play", 6, "--tls", "--pads", "--stats",
                                "--pad-list={\"pads\":[{\"slot\":0,\"kind\":\"dualsense\",\"name\":\"DualSense Wireless Controller\"}]}@1.5",
                                f"--pad-script={script}", identity=ident)
            sent = [float(w) for w in re.findall(r"PADSENT seq=\d+ wall=([0-9.]+)", text)]
            got = [(m.group(1), float(m.group(2))) for t, l in h.lines for m in [re.search(r"Test pads: player 1 report ([0-9a-f]+) at ([0-9.]+)", l)] if m]
            idx, lat = 0, []
            for i in range(min(n, len(sent))):
                k = idx
                while k < len(got) and got[k][0] != want[i]: k += 1
                if k < len(got): lat.append((got[k][1] - sent[i]) * 1000); idx = k + 1
            dropped = n - len(lat)
            if lat:
                verdict(dropped == 0, f"{rate} a second: {len(lat)} of {n} states reached a report ({dropped} dropped); "
                        f"send to report median {statistics.median(lat):.2f} ms, worst {max(lat):.2f} ms")
            else:
                verdict(False, f"{rate} a second: no state reached a report (client exit {code})")
        finally:
            h.stop()


def rules(out):
    print("== rules: the watchdog, unpaired, off, unable, locked, older clients, no identity, junk", flush=True)
    h = Host(out, "watchdog", {"SILL_TEST_PADS": "log"})
    try:
        ident = paired(h, out)
        if ident:
            text, code = client(h, "hold", 5, "--tls", "--pads", "--stats", "--pad=0,1,0,0,0,0,0,0,0@1.5", identity=ident)
            held = [t for t, l in h.lines if re.search(f"Test pads: player 1 report {A_HELD}", l)]
            neutral = [t for t, l in h.lines if re.search(f"Test pads: player 1 report {REST}", l) and held and t > held[0]]
            quiet = [t for t, l in h.lines if "heard nothing for 1 s; every button let go." in l]
            ok = bool(held and neutral and quiet) and 0.9 <= neutral[0] - held[0] <= 1.25
            verdict(ok and len(quiet) == 1, f"A held, then silence: let go {neutral[0] - held[0]:.2f} s later, one line" if held and neutral
                    else f"A held, then silence: held {len(held)}, neutral {len(neutral)}, lines {len(quiet)}")
    finally:
        h.stop()
    h = Host(out, "unpaired", {"SILL_TEST_PADS": "log", "SILL_TEST_REQUIRE_PAIRING": "0"})
    try:
        text, code = client(h, "u", 4, "--tls", "--pin=none", "--pads", "--pad=0,1,0,0,0,0,0,0,0@1.5", identity=os.path.join(out, "unpaired.idU"))
        verdict('"state":"unpaired"' in text and h.all(r"player \d+ made") == [] and h.all(r"refused from .*: not paired\.") != [],
                "an unpaired session: unpaired, no player, one line")
    finally:
        h.stop()
    for label, value, state in (("off", "off", "off"), ("cannot", "cannot", "notReady")):
        h = Host(out, label, {"SILL_TEST_PADS": value})
        try:
            ident = paired(h, out)
            if ident:
                text, code = client(h, label, 4, "--tls", "--pads", "--pad=0,1,0,0,0,0,0,0,0@1.5", identity=ident)
                verdict(re.search(r"windowList: .* gamepads=0", text) is not None and f'"state":"{state}"' in text
                        and h.all(r"Test pads: player") == [], f"{label}: the list says gamepads=0, the device hears {state}, no player")
        finally:
            h.stop()
    lock = os.path.join(out, "locked.flag"); open(lock, "w").write("1")
    h = Host(out, "locked", {"SILL_TEST_PADS": "log", "SILL_TEST_LOCKED_FILE": lock})
    try:
        ident = paired(h, out)
        if ident:
            text, code = client(h, "l", 5, "--tls", "--pads", "--pad=0,1,0,0,0,0,0,0,0@3", "--pad=0,2,0,0,0,0,0,0,0@3.5", identity=ident)
            lists = re.findall(r"windowList: .*", text)
            first = next((i for i, l in enumerate(lists) if "locked=1" in l), None)
            after = lists[first:] if first is not None else []
            verdict(bool(after) and all("gamepads=" not in l for l in after), f"locked: its lists say no gamepads ({len(after)} locked lists)")
            verdict(h.all(r"Test pads: player 1 report") == [], "locked: no report")
            verdict('"state":"locked"' in text, "locked: the device hears locked")
    finally:
        h.stop()
    h = Host(out, "older", {"SILL_TEST_PADS": "log"})
    try:
        ident = paired(h, out)
        if ident:
            text, code = client(h, "o", 3, "--tls", "--stats", identity=ident)
            verdict("pads:" not in text and "kind 55" not in text, "a client without --pads gets no kind 55")
    finally:
        h.stop()
    h = Host(out, "plain", {"SILL_TEST_PADS": "log"}, args=())
    try:
        text, code = client(h, "p", 3, "--pads")
        verdict(re.search(r"windowList:", text) is not None and "gamepads=" not in text, "a host without an identity lists no gamepads")
    finally:
        h.stop()
    h = Host(out, "junk", {"SILL_TEST_PADS": "log"})
    try:
        ident = paired(h, out)
        if ident:
            big = "02" + "7b" * 5000
            text, code = client(h, "j", 5, "--tls", "--pads", "--stats", f"--raw55={big}@1.2", "--raw55=0900@1.3", "--raw55=0100010500@1.4",
                                "--raw55=03000000@1.5", "--raw55=@1.6", "--pad=0,1,0,0,0,0,0,0,0@2", identity=ident)
            verdict(code == 0 and h.all(f"Test pads: player 1 report {A_HELD}") != [],
                    "junk dropped (past the cap, unknown and rumble types, a bad count, empty); the session kept, the next state taken")
    finally:
        h.stop()


def combined(out):
    print("== combined: two controllers, then one of both, then two again", flush=True)
    h = Host(out, "combined", {"SILL_TEST_PADS": "log"})
    try:
        ident = paired(h, out)
        if not ident: return
        def pads(*names): return ",".join(json.dumps({"slot": i, "kind": "other", "name": n}, separators=(",", ":")) for i, n in enumerate(names))
        two = '{"pads":[' + pads("Touch Controller", "DualSense") + "]}"
        one = '{"combined":true,"pads":[{"slot":0,"kind":"other","name":"Combined Controllers","parts":["Touch Controller","DualSense"]}]}'
        text, code = client(h, "c", 7, "--tls", "--pads", "--stats", f"--pad-list={two}@1.5", f"--pad-list={one}@2.5", "--pad=0,1,0,0,0,0,0,0,0@3",
                            f"--pad-list={two}@4", identity=ident)
        said = [l for _, l in h.lines if re.search(r"Test pads: player \d (made|removed)|^Controllers: ", l)]
        def at(pattern): return next((i for i, l in enumerate(said) if re.search(pattern, l)), None)
        first, gone, both = at("player 2 made"), at("Test pads: player 2 removed"), at("’s Touch Controller \\+ DualSense is player 1\\.")
        verdict(None not in (first, gone, both) and first < gone < both and len(h.all("Test pads: player 1 made")) == 1,
                "combined: player 2 goes, player 1 stays and is both")
        verdict(h.all(f"Test pads: player 1 report {A_HELD}") != [], "the one state reaches player 1")
        verdict(len(h.all("Test pads: player 2 made")) == 2, "each its own again: player 2 made again")
        answers = [json.loads(a) for a in re.findall(r"pads: (\{.*\})", text)]
        counts = [len(a.get("players") or []) for a in answers if a.get("state") == "on"]
        verdict([c for i, c in enumerate(counts) if i == 0 or c != counts[i - 1]][-3:] == [2, 1, 2], f"the device hears two players, one, two: {counts}")
    finally:
        h.stop()
    h = Host(out, "combined-in-a-game", {"SILL_TEST_PADS": "log"})
    try:
        ident = paired(h, out)
        if not ident: return
        client(h, "c", 7, "--tls", "--pads", "--stats", f"--pad-list={two}@1.5", "--pad=1,1,0,0,0,0,0,0,0@2", f"--pad-list={one}@2.5",
               "--pad=0,1,0,0,0,0,0,0,0@3", f"--pad-list={two}@4", identity=ident)
        # Up to the client's leaving: its players go 10 s after it.
        there = [l for _, l in h.lines]
        there = there[:next((i for i, l in enumerate(there) if re.search(r"^Controllers: .* left; ", l)), len(there))]
        verdict(not any(re.search(r"Test pads: player \d removed", l) for l in there), "combined in a game: no controller disconnects")
        verdict(sum("Test pads: player 2 made" in l for l in there) == 1, "combined in a game, then each its own again: player 2 is the same one")
        verdict(any(re.search(r"^Controllers: player 2 .* has no controller now", l) for l in there), "combined in a game: player 2 is let go")
        verdict(any(f"Test pads: player 1 report {A_HELD}" in l for l in there), "combined in a game: the one state reaches player 1")
    finally:
        h.stop()


if __name__ == "__main__":
    if len(sys.argv) < 2: raise SystemExit(__doc__)
    out = os.path.abspath(sys.argv[1]); os.makedirs(out, exist_ok=True)
    if os.listdir(out): raise SystemExit(f"{out} is not empty")
    which = sys.argv[2] if len(sys.argv) > 2 else "all"
    if not os.path.exists(HOST): raise SystemExit("no .build/release/SillHost: swift build -c release first")
    if which in ("intact", "all"): intact(out)
    if which in ("rules", "all"): rules(out)
    if which in ("combined", "all"): combined(out)
    if which in ("rates", "all"): rates(out)
    failed = [w for ok, w in verdicts if not ok]
    print(f"{len(verdicts) - len(failed)} of {len(verdicts)} verdicts ok" + (f"; FAILED: {failed}" if failed else ""))
    sys.exit(1 if failed else 0)
