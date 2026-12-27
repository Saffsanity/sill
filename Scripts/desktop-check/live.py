#!/usr/bin/env python3
"""TEST ONLY (docs/virtual-desktop-plan.md, phase 1's live gate): the Desktop's stops on a test host, measured.
One synthetic CLI host on loopback (the software encoder, no router, no screen: never this Mac's screen,
displays, encoder or pointer) lists SILL_TEST_DISPLAYS' three stops in place of this Mac's: the main one,
"Built-in Retina Display", 1512x982 @2 at 120 Hz at the origin; "DELL U2723QE", 2560x1440 @1 at 60 Hz to
its right; "LG HDR 4K", 1920x1080 @2 at 30 Hz to its left (30, not 60: the software encoder streams 60 at
most, so a 60 Hz stop would not show the stop's rate at work). Test clients (sillclient.py) step it with
kind 47, tap it (the dry run's log, SILL_TEST_INPUT_LOG, shows where each tap lands) and read its window
lists; the lock is the test's file (SILL_TEST_LOCKED_FILE, with SILL_TEST_LOCK_IGNORE_MAC so this Mac's own
lock never counts). One verdict per rule. A second host without the stops checks that nothing changes there.
Then the Virtual Desktop (phase 2b): a host with --virtual-desktop, two stops and SILL_TEST_VIRTUAL_DESKTOP (said, never
made; its grace SILL_TEST_VD_GRACE=3 s): the stop after the screens, a step onto it (said, at the space the device's
picture has, its panel: an iPad mini with Full Screen on, 1218×800), following its turn in place as Noah's probes P2b
and P2c measured a display (the said display: 1x first, then the switch, the Desktop restarted once at 800×1218; back in
one step; nothing for a turn back within the settle), stepped away and its grace, made again, kept while locked and back
after the unlock, removed off console, the span after the device left; a --pairing host with Require pairing off: an
unpaired client's "on" refused, a paired one's shown at once, the switch flipped four times a second making at most one
change of the display every 3 s, and off; a host whose said display refuses every switch (SILL_TEST_VD_STEPS=
switch-refused): a turn falls back to the room at 2x and waits for the next make, the iPad leaves and the iPhone that
comes takes it over in place (one applySettings:, no switch), then a device whose space is beyond the backing (4096 px)
waits for the next make; one whose way back never lands either (switch-refused,stuck): removed, and made again at the
turned size by the Desktop that still shows its stop. And rule A (Noah, 2026-11-24: "as large as the available space"):
made at the space with the controls showing (an iPad mini's 1117×618 pane: 1446×800), Full Screen on and off followed
in place at once (1218×800 and back), a turn with the controls showing after 1 s (its upright pane, 1089×800), Full
Screen on upright (800×1218: 1x, then the switch), two changes close together ending at the right size with no make,
the iPhone held upright with Full Screen after the iPad (800×1614 pt, past run 4's 3072 px backing: in place now), and
the iPhone back on it within its grace after a change while away (its space then, 1 s steady). An iPhone that says its
screen (Noah, 2026-11-24): pixel for pixel upright and on its side with Full Screen, and with its controls grown to the
least macOS keeps at 2x (P3 and P4, 2026-11-26: 1297×540 on its side, 866×540 upright, the latter at 1x first and
then the switch, as P4 saw); and on a host whose said display draws its line at 744 points (short-1x), the make and a
follow falling back to the size that works. A size of the person's own (part B): said at its size, held to an encoder
said to take no more than 4096 pixels (SILL_TEST_ENCODER), scaled for an iPhone SE's budget while it shows it too, and
the CLI refusing one over the largest current iPad's budget. Its wait (2026-11-29; Noah: "a choice in Settings of 5 or 30
seconds, with 5 as the default"): a host without SILL_TEST_VD_GRACE takes Settings' 5 s; a step away and back within
it keeps it, one past it removes it 5 s after ("no device has shown it for 5 s; removed it."), and a step back onto it
2 s after that makes it again once the spacing's 3 s allow; with Darken this Mac's screen on (its dry run), the last
device leaving while it shows the Virtual Desktop holds the dark until it has gone, and the screen lights a second
later, never before it; with --virtual-desktop-wait=30 it is kept past 5 s.
Every host here has --virtual-desktop-only-while-shown (Settings' Remove it when no device shows it), the rule until
2026-12-24: that the Virtual Desktop stays while a device that showed it is connected is stays.py's.
Each host is killed at the end; nothing is posted, warped or captured.

    Scripts/desktop-check/live.py OUT

Needs .build/release/SillHost. Exits 1 when a verdict fails."""
import os, re, signal, subprocess, sys, threading, time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
HOST = os.path.join(ROOT, ".build/release/SillHost")
CLIENT = os.path.join(ROOT, "Scripts/sillclient.py")
BASE_ENV = {"SILL_TEST_LOOPBACK": "1", "SILL_TEST_SOFTWARE_ENCODER": "1", "SILL_TEST_NO_ROUTER": "1", "SILL_TEST_NO_SCREEN": "1",
            "SILL_TEST_LOCK_IGNORE_MAC": "1", "SILL_TEST_INPUT_LOG": "1"}
STOPS = "Built-in Retina Display:1512x982@2:120:0,0;DELL U2723QE:2560x1440@1:60:1512,0;LG HDR 4K:1920x1080@2:30:-1920,-200"
NAMES = '["Built-in Retina Display", "DELL U2723QE", "LG HDR 4K"]'
verdicts = []


def verdict(ok, what):
    verdicts.append((ok, what))
    print(("ok   " if ok else "FAIL ") + what, flush=True)


class Host:
    """One synthetic host: its output's lines with the time each was read, and its port (loopback only)."""
    def __init__(self, out, label, env, args=()):
        self.lines, self.out, self.label = [], out, label
        e = dict(os.environ); e.update(BASE_ENV); e.update(env)
        self.start = time.time()
        self.p = subprocess.Popen(["nice", "-n", "10", HOST, "--synthetic", *args], stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                  env=e, start_new_session=True, text=True, bufsize=1)
        self.reader = threading.Thread(target=self._read, daemon=True); self.reader.start()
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

    def at(self, t):
        d = self.start + t - time.time()
        if d > 0: time.sleep(d)

    def stop(self):
        if self.p.poll() is None:
            os.killpg(self.p.pid, signal.SIGTERM)
            try: self.p.wait(3)
            except subprocess.TimeoutExpired: os.killpg(self.p.pid, signal.SIGKILL); self.p.wait()
        self.reader.join(2)
        with open(os.path.join(self.out, self.label + ".host.log"), "w") as f:
            for t, l in self.lines: f.write(f"{t - self.start:8.3f} {l}\n")

    def all(self, pattern, after=0.0, before=1e9):
        rx = re.compile(pattern)
        return [(t - self.start, l) for t, l in self.lines if after <= t - self.start < before and rx.search(l)]


def client(host, out, label, seconds, args, start):
    """A sillclient run `start` seconds after the host's start, in a thread; its output saved and returned."""
    result = {}
    def run():
        host.at(start)
        r = subprocess.run([sys.executable, "-I", CLIENT, host.port, str(seconds), *args], capture_output=True, text=True,
                           timeout=seconds + 30, env={**os.environ, **BASE_ENV})
        result["out"] = r.stdout + r.stderr; result["exit"] = r.returncode
        open(os.path.join(out, label + ".client.log"), "w").write(r.stdout + r.stderr + f"\nEXIT {r.returncode}\n")
    th = threading.Thread(target=run); th.start()
    return th, result


def lists(text):
    """A client's window lists: [(desktopDisplays, desktopDisplay, names, locked)] in order."""
    out = []
    for l in text.splitlines():
        if not l.strip().startswith("windowList:"): continue
        n = re.search(r"desktopDisplays=(\d+)", l); d = re.search(r"desktopDisplay=(\d+)", l); m = re.search(r"names=(\[.*\])", l)
        out.append((int(n.group(1)) if n else None, int(d.group(1)) if d else None, m.group(1) if m else None, "locked=1" in l))
    return out


def lands(host, after, before):
    """Where the dry run's left presses landed between two times: [(x, y)]."""
    return [tuple(int(v) for v in m.groups()) for _, l in host.all(r"Test input: left mouse down", after, before)
            for m in [re.search(r"at (-?\d+),(-?\d+)", l)] if m]


def streams(host, after, before):
    """The Desktop's starts between two times: [(which stop's words, size, fps)]."""
    out = []
    for _, l in host.all(r"^Streaming a synthetic test pattern", after, before):
        m = re.search(r"of display (\d) of 3 \(([^)]*)\).* at (\d+)×(\d+), (\d+) fps", l)
        if m: out.append((int(m.group(1)), m.group(2), f"{m.group(3)}×{m.group(4)}", int(m.group(5))))
    return out


def main(out):
    os.makedirs(out, exist_ok=True)
    lock = os.path.join(out, "lock"); open(lock, "w").write("0")
    h = Host(out, "stops", {"SILL_TEST_DISPLAYS": STOPS, "SILL_TEST_LOCKED_FILE": lock})
    try:
        verdict(bool(h.all(r"^Test displays: 3 in place of this Mac's")), "the host says it lists three test stops")
        # A: steps through the three and back, a tap on each; then a step locked, and the unlock.
        a, ra = client(h, out, "a", 25, ["desktop", "--fps=120", "--tap=0.5,0.5@3", "--next-display@4", "--tap=0.5,0.5@6",
                                          "--next-display@7", "--tap=0.5,0.5@9", "--next-display@10", "--tap=0.5,0.5@12",
                                          "--next-display@13", "--next-display@17", "--tap=0.25,0.25@22"], 1)
        h.at(16); open(lock, "w").write("1")
        h.at(18.5); open(lock, "w").write("0")
        a.join()
        # B: back within the span (6 s after A left): the stop A chose. C: after the span: the main display.
        b, rb = client(h, out, "b", 4, ["desktop", "--expect=desktopDisplay=2,desktopDisplays=3"], 30)
        b.join()
        c, rc = client(h, out, "c", 4, ["desktop", "--expect=desktopDisplay=1,desktopDisplays=3"], 67)
        c.join()
    finally:
        h.stop()
    t0 = 1.0
    s = streams(h, 0, 1e9)
    print("streams:", s)
    first = streams(h, 0, 4.5)
    verdict(bool(first) and first[0][:2] == (1, "Built-in Retina Display") and first[0][2] == "1512×982",
            f"the session starts on the main display, Desktop 1, at its own size: {first[:1]}")
    verdict(bool(first) and first[0][3] == 60, f"the main display's 120 Hz under the software encoder's 60: 60 fps: {first[:1]}")
    steps = h.all(r"^Desktop: display \d of 3")
    want_steps = ["Desktop: display 2 of 3 (DELL U2723QE)", "Desktop: display 3 of 3 (LG HDR 4K)", "Desktop: display 1 of 3 (Built-in Retina Display)",
                  "Desktop: display 2 of 3 (DELL U2723QE)"]
    verdict([l.split(", asked by")[0] for _, l in steps] == want_steps,
            f"four steps: right, the leftmost, back to the main display, right again: {[l for _, l in steps]}")
    verdict(all(", asked by " in l for _, l in steps), "each step names the device that asked")
    dell = streams(h, 4, 6.5); lg = streams(h, 7, 9.5); main_again = streams(h, 10, 12.5)
    verdict(bool(dell) and dell[0][1:] == ("DELL U2723QE", "2560×1440", 60), f"on the 60 Hz stop: its size, 60 fps: {dell}")
    verdict(bool(lg) and lg[0][1:] == ("LG HDR 4K", "1920×1080", 30), f"on the 30 Hz stop, with a 120 Hz client: 30 fps: {lg}")
    verdict(bool(main_again) and main_again[0][:2] == (1, "Built-in Retina Display"), f"the wrap: back to the main display: {main_again}")
    taps = lands(h, 0, 14.5)
    verdict(taps == [(756, 491), (2792, 720), (-960, 340), (756, 491)],
            f"each tap lands at the centre of the stop it shows, in its own space: {taps}")
    locked = streams(h, 16, 18.5)
    verdict(bool(locked) and locked[0][:2] == (1, "Built-in Retina Display"),
            f"locked on Desktop 2: the Desktop moves to the main display (its lock screen): {locked}")
    verdict(not h.all(r"^Desktop: display", 16.5, 18.5), "a step while locked: refused, no step")
    unlocked = streams(h, 18.5, 26)
    verdict(bool(unlocked) and unlocked[-1][:2] == (2, "DELL U2723QE"), f"unlocked: the stop chosen comes back: {unlocked}")
    late_tap = lands(h, 19.5, 26.5)
    verdict(late_tap == [(2152, 360)], f"a tap after the unlock lands on Desktop 2 again: {late_tap}")
    la = lists(ra.get("out", ""))
    verdict(any(l[:3] == (3, 1, NAMES) for l in la), "A's lists say three stops, Desktop 1, and their names")
    verdict(any(l[3] and l[0] is None and l[1] is None and l[2] is None for l in la), "a locked list says no stops and no names")
    verdict(any(l[:2] == (3, 2) and not l[3] for l in la[-3:]), "after the unlock the lists say Desktop 2 again")
    verdict(rb.get("exit") == 0 and "EXPECT ok" in rb.get("out", ""), "B, 4 s after A left: Desktop 2, the stop chosen (the span)")
    verdict(rc.get("exit") == 0 and "EXPECT ok" in rc.get("out", ""), "C, 33 s after B left: Desktop 1, the main display (the span over)")
    verdict(bool(streams(h, 66, 72)) and streams(h, 66, 72)[0][:2] == (1, "Built-in Retina Display"), "C's Desktop streams the main display")
    verdict(not h.all(r"CGWarp|warp", 0, 1e9), "nothing warped")

    # Without the stops: no list fields, kind 47 ignored, the test pattern as before.
    h2 = Host(out, "plain", {})
    try:
        d, rd = client(h2, out, "d", 6, ["desktop", "--fps=120", "--next-display@3", "--expect=desktopDisplay=none,desktopDisplays=none"], 1)
        d.join()
    finally:
        h2.stop()
    verdict(rd.get("exit") == 0 and "EXPECT ok" in rd.get("out", ""), "a host without the stops: no desktopDisplays or desktopDisplay")
    verdict(not h2.all(r"^Desktop: display"), "a host without the stops ignores kind 47")
    verdict(bool(h2.all(r"^Streaming a synthetic test pattern( \(software encoder\))? at 1512×94\d, 60 fps")), "a host without the stops streams the plain test pattern")
    verdict(not h2.all(r"^Test displays"), "a host without the stops says nothing of them")
    virtual(out)
    the_wait(out)
    failed = [w for ok, w in verdicts if not ok]
    print(f"{len(verdicts) - len(failed)} of {len(verdicts)} verdicts held")
    return 0 if not failed else 1


VD_STOPS = "Built-in Retina Display:1512x982@2:120:0,0;DELL U2723QE:2560x1440@1:60:1512,0"
VD_NAMES = '["Built-in Retina Display", "DELL U2723QE", "Virtual Desktop"]'


def vd_lines(host, after=0.0, before=1e9):
    """The Virtual Desktop's makes and removals between two times: [(t, "made"|"removed", line)]."""
    out = []
    for t, l in host.all(r"^Virtual Desktop ", after, before):
        if "said, never made" in l: out.append((t, "made", l))
    for t, l in host.all(r"^Virtual Desktop: .*removed it", after, before):
        out.append((t, "removed", l))
    return sorted(out)


def said(host, after=0.0, before=1e9):
    """Every line the host printed about the Virtual Desktop between two times, for a verdict's words when its own
    reading finds nothing (another build's line in between, a device's name, the window)."""
    return [(round(t, 2), l[:160]) for t, l in host.all(r"^Virtual Desktop", after, before)]


def virtual(out):
    """The Virtual Desktop on two test hosts (phase 2b), nothing made: see the docstring."""
    lock = os.path.join(out, "vd.lock"); open(lock, "w").write("0")
    env = {"SILL_TEST_DISPLAYS": VD_STOPS, "SILL_TEST_VIRTUAL_DESKTOP": "1", "SILL_TEST_VD_GRACE": "3", "SILL_TEST_LOCKED_FILE": lock}
    h = Host(out, "vd", env, args=["--virtual-desktop", "--virtual-desktop-only-while-shown"])
    try:
        verdict(bool(h.all(r"^Test Virtual Desktop: this host can have it .* its grace 3 s\.")), "VD: the host says the hook and its 3 s grace")
        verdict(bool(h.all(r"^Virtual Desktop on for this run \(Resolution: Match the device, Refresh Rate: Automatic\): ")),
                "VD: --virtual-desktop's line, the device's size and rate")
        # A: two steps (DELL, then the Virtual Desktop), its turn held (a line after 1 s), back (nothing: the display has
        # that size), a turn and back within the settle (no line), a step away (its grace), back onto it (made again), a
        # lock and unlock, off console.
        # Full Screen on throughout (the panel is the room): its space turns with it.
        a, ra = client(h, out, "vd-a", 41, ["desktop", "--fps=60", "--panel=1133x744", "--room=1133x744", "--device=iPad mini",
                                            "--next-display@2", "--next-display@4", "--view-after=744x1133,744x1133@7",
                                            "--view-after=1133x744,1133x744@10", "--view-after=744x1133,744x1133@13",
                                            "--view-after=1133x744,1133x744@13.5", "--next-display@15",
                                            "--next-display@20", "--next-display@21"], 1)
        h.at(23); open(lock, "w").write("1")
        h.at(29); open(lock, "w").write("0")
        h.at(35); open(lock, "w").write("2")
        h.at(38); open(lock, "w").write("0")
        a.join()
        # B, 4 s after A left: the Desktop back on the Virtual Desktop's stop (the span), made again; then none for its grace.
        b, rb = client(h, out, "vd-b", 6, ["desktop", "--fps=60", "--panel=1133x744", "--room=1133x744", "--device=iPad mini",
                                           "--expect=desktopVirtual=3,desktopDisplay=3,virtualDesktop=1,virtualDesktopShown=1"], 46)
        b.join()
        h.at(57)
    finally:
        h.stop()
    la = lists(ra.get("out", ""))
    verdict(any(re.search(r"desktopDisplays=3 desktopDisplay=1 desktopVirtual=3 names=" + re.escape(VD_NAMES), l)
                for l in ra.get("out", "").splitlines()), "VD: the list says three stops, the Virtual Desktop the third")
    steps = [l.split(", asked by")[0] for _, l in h.all(r"^Desktop: display \d of 3", 0, 23)]
    verdict(steps[:2] == ["Desktop: display 2 of 3 (DELL U2723QE)", "Desktop: display 3 of 3 (Virtual Desktop)"],
            f"VD: a step past the screens lands on it: {steps[:2]}")
    made = vd_lines(h, 4.5, 6.5)
    verdict(len(made) == 1 and made[0][1] == "made" and "1218×800 pt @2× at 120 Hz" in made[0][2]
            and "for iPad mini (its picture: 1133×744 pt)" in made[0][2],
            f"VD: made (said) at the device's space (Full Screen's) grown to 800 points, 120 Hz: {made or said(h, 4.5, 6.5)}")
    on_vd = streams(h, 4.5, 7)
    # Its size in points, as every test stop's test pattern (the capture scale's 1× on a test host; probe of 6329077e).
    verdict(bool(on_vd) and on_vd[0][:2] == (3, "Virtual Desktop") and on_vd[0][2] == "1218×800" and on_vd[0][3] == 60,
            f"VD: the Desktop on it, at its size, 60 fps: {on_vd}")
    # The turn held 1 s: in place (Noah's probes P2b and P2c, 2026-11-23), the said display as they measured one: its
    # pixels at 1x, then the switch to 800×1218 at 2x, about 650 ms; the Desktop restarted once, at the turn. Turned back
    # 3 s later: in place in one step (the made orientation), about 320 ms, 1 s steady (its spacing, 1 s from the first's
    # end, passed already). A turn and back within the settle: nothing.
    follows = h.all(r"^Virtual Desktop: iPad mini (turned|hid|showed|shows|'s picture)", 5, 15.5)
    def took(l):
        m = re.search(r"followed in place in (\d+) ms: (\d+×\d+) pt @2× at 120 Hz\.$", l)
        return (int(m.group(1)), m.group(2)) if m else None
    got = [(round(t, 1), took(l)) for t, l in follows]
    verdict(len(follows) == 2 and 8.8 <= follows[0][0] <= 10.8 and took(follows[0][1]) is not None and took(follows[0][1])[1] == "800×1218"
            and 600 <= took(follows[0][1])[0] <= 1200 and follows[0][1].startswith("Virtual Desktop: iPad mini turned; "),
            f"VD: a turn held 1 s: followed in place, 1x then the switch, in about 650 ms: {got or said(h, 5, 15.5)}")
    verdict(len(follows) == 2 and 11.9 <= follows[1][0] <= 13.6 and took(follows[1][1]) is not None and took(follows[1][1])[1] == "1218×800"
            and 250 <= took(follows[1][1])[0] <= 900 and follows[1][1].startswith("Virtual Desktop: iPad mini turned; "),
            f"VD: turned back 3 s later: in place in one step, about 320 ms, after its 1 s settle: {got or said(h, 5, 15.5)}")
    detail = h.all(r"^Virtual Desktop: in place \(TEST ONLY: said, the display as the probes measured it\): applySettings: with 800×1218 alone", 5, 10.8)
    verdict(len(detail) == 1 and "at 1600×2436 @1×" in detail[0][1] and "switch to 800×1218 @2×: complete 0" in detail[0][1],
            f"VD: its steps said before it, TEST ONLY: {detail}")
    turned = streams(h, 8.8, 12)
    verdict(bool(turned) and turned[0][:3] == (3, "Virtual Desktop", "800×1218") and len([x for x in streams(h, 7.5, 12) if x[1] == "Virtual Desktop"]) == 1,
            f"VD: the Desktop restarted once, at the turn: {streams(h, 7.5, 12)}")
    lying = streams(h, 12.2, 13.6)
    verdict(bool(lying) and lying[-1][:3] == (3, "Virtual Desktop", "1218×800"), f"VD: and once at the room again: {lying}")
    verdict(not h.all(r"^Virtual Desktop: iPad mini", 13.6, 15.5), "VD: a turn and back within the settle: nothing")
    gone = vd_lines(h, 15, 20)
    verdict(len(gone) == 1 and gone[0][1] == "removed" and 17.5 <= gone[0][0] <= 19.8 and "no device has shown it for 3 s" in gone[0][2]
            and "(TEST ONLY: none was made.)" in gone[0][2], f"VD: stepped away, removed after its 3 s grace: {gone}")
    again = vd_lines(h, 20, 23)
    verdict(len(again) == 1 and again[0][1] == "made", f"VD: stepped onto again: made again: {again}")
    locked = streams(h, 23, 26)
    verdict(bool(locked) and locked[0][:2] == (1, "Built-in Retina Display"), f"VD: locked, the Desktop on the main display: {locked}")
    verdict(not vd_lines(h, 23, 29), "VD: kept while locked, past its grace")
    verdict(bool(h.all(r"^Virtual Desktop: kept while this Mac is locked; it goes 3 s after the unlock", 25, 29.5)),
            "VD: the kept-while-locked line, once its grace had passed")
    back = streams(h, 29, 35)
    verdict(bool(back) and back[-1][:2] == (3, "Virtual Desktop"), f"VD: unlocked, back on it: {back}")
    off = vd_lines(h, 35, 38)
    verdict(len(off) == 1 and off[0][1] == "removed" and "this session is off the console" in off[0][2] and off[0][0] < 36.5,
            f"VD: off console, removed at once: {off}")
    verdict(any(l[3] for l in la), "VD: a locked list (no stop fields)")
    verdict(not any(l[3] and "desktopVirtual" in raw for l, raw in zip(la, [x for x in ra.get("out", "").splitlines() if x.strip().startswith("windowList:")])),
            "VD: no locked list says desktopVirtual")
    span = [x for x in vd_lines(h, 46, 52) if x[1] == "made"]
    verdict(rb.get("exit") == 0 and "EXPECT ok" in rb.get("out", "") and len(span) == 1,
            f"VD: B within the span: back on its stop, made again, shown: {span}")
    end = [x for x in vd_lines(h, 52, 58) if x[1] == "removed"]
    verdict(len(end) == 1 and "no device has shown it for 3 s" in end[0][2], f"VD: B gone: removed after its grace: {end}")
    changes = [t for t, _, _ in vd_lines(h)]
    verdict(all(b2 - b1 >= 2.95 for b1, b2 in zip(changes, changes[1:])), f"VD: never two changes within 3 s: {[round(t, 1) for t in changes]}")

    # The switch from a device: --pairing, Require pairing off; P paired by the host's link, U not.
    remote = os.path.join(out, "vdp.remote"); os.makedirs(remote, exist_ok=True); os.chmod(remote, 0o700)
    env = {"SILL_TEST_DISPLAYS": VD_STOPS, "SILL_TEST_VIRTUAL_DESKTOP": "1", "SILL_TEST_VD_GRACE": "3", "SILL_TEST_REMOTE_DIR": remote,
           "SILL_TEST_REQUIRE_PAIRING": "0"}
    h2 = Host(out, "vdp", env, args=["--pairing"])
    try:
        h2.at(1.0)
        link = next((re.search(r"(sill://pair\S+)", l).group(1) for _, l in h2.lines if re.search(r"sill://pair\S+", l)), None)
        idp, idu = os.path.join(out, "vdp.idP"), os.path.join(out, "vdp.idU")
        if link:
            pair = subprocess.run([sys.executable, "-I", CLIENT, h2.port, "2", "none", f"--pair-url={link}", f"--identity={idp}", "--device=Paired iPad"],
                                  capture_output=True, text=True, timeout=30, env={**os.environ, **BASE_ENV})
            open(os.path.join(out, "vdp-pair.client.log"), "w").write(pair.stdout + pair.stderr)
        # U (from 3.2 s, after the pairing above, for 2 s) leaves before P turns it on (at 6 s): the switch is the Mac's, so
        # U's last answer would be P's otherwise.
        u, ru = client(h2, out, "vdp-u", 2, ["none", "--tls", f"--identity={idu}", "--pin=none", "--device=Unpaired iPad",
                                             "--set=virtualDesktop=1@0.8", "--expect=virtualDesktop=0,sessionPaired=0"], 3.2)
        flips = [f"--set=virtualDesktop={1 if i % 2 else 0}@{6 + 0.25 * i:g}" for i in range(8)]
        pc, rp = client(h2, out, "vdp-p", 18, ["desktop", "--tls", f"--identity={idp}", "--fps=60", "--panel=1133x744", "--room=1133x744",
                                               "--device=Paired iPad",
                                               "--set=virtualDesktop=1@2", *flips, "--set=virtualDesktop=0@14",
                                               "--expect=virtualDesktop=0,sessionPaired=1,virtualDesktopAvailable=1"], 4)
        u.join(); pc.join()
        h2.at(24)
    finally:
        h2.stop()
    verdict(bool(link), "VD: the --pairing host printed its link")
    verdict(ru.get("exit") == 0 and "EXPECT ok" in ru.get("out", "")
            and bool(h2.all(r"^Settings from Unpaired iPad refused: virtual desktop \(only a paired device\)")),
            "VD: an unpaired device's on: refused, named, its switch back off")
    shown = h2.all(r"^Desktop: Virtual Desktop, turned on by Paired iPad\.", 5, 7)
    first = vd_lines(h2, 5, 7)
    verdict(bool(shown) and len(first) == 1 and first[0][1] == "made" and "for Paired iPad (its picture: 1133×744 pt)" in first[0][2],
            f"VD: a paired device's on: shown to it at once, made at its space: {first or said(h2, 5, 7)}")
    pstreams = streams(h2, 5, 8)
    verdict(any(x[:2] == (3, "Virtual Desktop") for x in pstreams), f"VD: the Desktop on it: {pstreams}")
    churn = vd_lines(h2, 6, 14)
    ct = [t for t, _, _ in vd_lines(h2)]
    verdict(len(churn) <= 3 and all(b2 - b1 >= 2.95 for b1, b2 in zip(ct, ct[1:])),
            f"VD: the switch flipped four times a second: at most one change every 3 s: {[(round(t, 1), k) for t, k, _ in vd_lines(h2)]}")
    verdict(rp.get("exit") == 0 and "EXPECT ok" in rp.get("out", ""), "VD: the paired device's last word (off) stands, and it says available")
    last = vd_lines(h2)
    verdict(bool(last) and last[-1][1] == "removed", f"VD: off at the end: removed: {last[-1:] if last else last}")
    in_place(out)


def in_place(out):
    """The follow in place where a step fails, another device, the backing (TEST ONLY knobs: SILL_TEST_VD_STEPS)."""
    env = {"SILL_TEST_DISPLAYS": VD_STOPS, "SILL_TEST_VIRTUAL_DESKTOP": "1", "SILL_TEST_VD_GRACE": "3",
           "SILL_TEST_VD_STEPS": "switch-refused"}
    h = Host(out, "vd-in", env, args=["--virtual-desktop", "--virtual-desktop-only-while-shown"])
    try:
        # P, an iPad mini with Full Screen on: onto it (made at 1218×800, its backing 4096×4096), turned at 7 (the switch
        # refused: back to the room), gone at 10. Q, an iPhone with Full Screen on its side, at 11: its Desktop back on the
        # stop, the Virtual Desktop its own in place (no switch needed). Q gone at 16; R, a window 2200×800 pt wide (as
        # Stage Manager can make on an iPad), at 17: beyond.
        p, rp = client(h, out, "vdin-p", 9, ["desktop", "--fps=60", "--panel=1133x744", "--room=1133x744", "--device=iPad mini",
                                             "--next-display@1", "--next-display@3", "--view-after=744x1133,744x1133@6"], 1)
        p.join()
        q, rq = client(h, out, "vdin-q", 5, ["desktop", "--fps=120", "--panel=735x393", "--room=735x393", "--device=iPhone"], 11)
        q.join()
        r, rr = client(h, out, "vdin-r", 4, ["desktop", "--fps=60", "--panel=2200x800", "--room=2200x800", "--device=Wide iPad"], 17)
        r.join()
        h.at(22)
    finally:
        h.stop()
    verdict(bool(h.all(r"^Test Virtual Desktop: its said display's steps: switch-refused \(SILL_TEST_VD_STEPS\)")),
            "VD in place: the host says its said display's steps")
    made = vd_lines(h, 3, 6)
    verdict(len(made) == 1 and made[0][1] == "made" and "1218×800 pt @2× at 120 Hz" in made[0][2],
            f"VD in place: made for the iPad mini: {made or said(h, 3, 6)}")
    back = h.all(r"^Virtual Desktop: iPad mini turned; ", 6, 11)
    verdict(len(back) == 1 and "not followed in place: macOS refused the switch to its 2x mode (complete 1001); back at 1218×800 pt @2× in " in back[0][1]
            and back[0][1].endswith("; the next one is made at 800×1218 pt."),
            f"VD in place: a turn whose switch is refused: back to the room at 2x, the next make: {back or said(h, 6, 11)}")
    steps = h.all(r"^Virtual Desktop: in place \(TEST ONLY", 6, 11)
    verdict(len(steps) == 1 and "switch to 800×1218 @2×: complete 1001" in steps[0][1] and "applySettings: with 1218×800 alone answered YES" in steps[0][1],
            f"VD in place: its steps said, the way back by applySettings: with the room alone: {steps}")
    verdict(not [x for x in streams(h, 6, 11) if x[2] == "800×1218"], "VD in place: no picture at the turn it did not take")
    iphone = h.all(r"^Virtual Desktop: iPhone shows it now; ", 11, 16.5)
    m = re.search(r"followed in place in (\d+) ms: 1496×800 pt @2× at (60|120) Hz\.$", iphone[0][1]) if len(iphone) == 1 else None
    verdict(m is not None and 250 <= int(m.group(1)) <= 900,
            f"VD in place: the iPad gone, the iPhone that comes takes it over in place, one step: {iphone or said(h, 11, 16.5)}")
    verdict(not [l for _, l in h.all(r"^Virtual Desktop: in place \(TEST ONLY", 11, 16.5) if "switch to" in l],
            "VD in place: the iPhone's size of the same orientation: no switch")
    on_q = [x for x in streams(h, 11, 16.5) if x[1] == "Virtual Desktop"]
    verdict(bool(on_q) and on_q[-1][2] == "1496×800", f"VD in place: the Desktop at the iPhone's size: {on_q}")
    wide = h.all(r"^Virtual Desktop: Wide iPad shows it now; ", 17, 22)
    verdict(len(wide) == 1 and wide[0][1] == "Virtual Desktop: Wide iPad shows it now; 2200×800 pt @2× is beyond the backing it was made with "
            "(4096×4096 px); the next one is made at 2200×800 pt.", f"VD in place: a space beyond the backing: the next make: {wide or said(h, 17, 22)}")
    verdict(not [x for x in streams(h, 17, 22) if x[2] == "2200×800"], "VD in place: no picture at a size it did not take")
    verdict(len([x for x in vd_lines(h) if x[1] == "made"]) == 1, f"VD in place: made once, never again: {vd_lines(h)}")

    env = dict(env); env["SILL_TEST_VD_STEPS"] = "switch-refused,stuck"
    h = Host(out, "vd-stuck", env, args=["--virtual-desktop", "--virtual-desktop-only-while-shown"])
    try:
        p, rp = client(h, out, "vdstuck-p", 16, ["desktop", "--fps=60", "--panel=1133x744", "--room=1133x744", "--device=iPad mini",
                                                 "--next-display@1", "--next-display@3", "--view-after=744x1133,744x1133@6"], 1)
        p.join()
        h.at(21)
    finally:
        h.stop()
    gone = [x for x in vd_lines(h, 6, 13) if x[1] == "removed"]
    verdict(len(gone) == 1 and "not followed in place: macOS refused the switch to its 2x mode (complete 1001), and it did not come back to "
            "1218×800 pt @2×; removed it: the next one is made at 800×1218 pt." in gone[0][2] and "(TEST ONLY: none was made.)" in gone[0][2],
            f"VD stuck: the way back never landed: removed, never left at 1x: {gone or said(h, 6, 13)}")
    again = [x for x in vd_lines(h, 6, 18) if x[1] == "made"]
    verdict(len(again) == 1 and bool(gone) and again[0][0] - gone[0][0] >= 2.95 and "800×1218 pt @2× at 120 Hz" in again[0][2],
            f"VD stuck: made again at the turn by the Desktop that shows its stop, 3 s after: {again}")
    on_up = [x for x in streams(h, 12, 18) if x[1] == "Virtual Desktop"]
    verdict(bool(on_up) and on_up[-1][2] == "800×1218", f"VD stuck: the Desktop on it, upright: {on_up}")
    the_space(out)


def the_space(out):
    """Rule A (Noah, 2026-11-24): the space the device's picture has, with its controls and without, at the make and as it
    changes; and the iPhone held upright after the iPad (rule B: the backing holds it)."""
    env = {"SILL_TEST_DISPLAYS": VD_STOPS, "SILL_TEST_VIRTUAL_DESKTOP": "1", "SILL_TEST_VD_GRACE": "3"}
    h = Host(out, "vd-space", env, args=["--virtual-desktop", "--virtual-desktop-only-while-shown"])
    try:
        # P, an iPad mini on its side with its controls showing (its pane under the bar, 1117×618; its room, the screen,
        # 1133×744): onto it at 3 (made at 1446×800); Full Screen on at 6 (the panel is the room: 1218×800) and off at 8;
        # turned upright at 10, the controls showing (the upper half's pane, 728×535: 1089×800, the same lie); Full Screen
        # on upright at 13.5 (800×1218: a turn of the display, 1x then the switch); Full Screen off at 16 and turned on its
        # side 0.3 s later, while that follow runs (two changes close together); gone at 21.
        p, rp = client(h, out, "vdspace-p", 21, ["desktop", "--fps=60", "--panel=1117x618", "--room=1133x744", "--device=iPad mini",
                                                 "--next-display@1", "--next-display@3", "--view-after=1133x744@6", "--view-after=1117x618@8",
                                                 "--view-after=728x535,744x1133@10", "--view-after=744x1133@13.5",
                                                 "--view-after=728x535@16", "--view-after=1117x618,1133x744@16.3"], 1)
        p.join()
        # Q, the iPhone 15 Pro held upright with Full Screen on (393×793), 1 s after P left: its Desktop back on the stop
        # (the span), the Virtual Desktop its own in place (800×1614 pt, 3228 px: past run 4's backing, inside 4096); then its
        # controls back at 3 (its 16:10 pane, 377×235: 1283×800). Then away from it at 4 (onto the main display), Full Screen
        # on while away at 4.5 (nothing: it does not show), back onto it at 5 and 5.6 within its 3 s grace: shown again, its
        # space then (800×1614) after 1 s steady.
        q, rq = client(h, out, "vdspace-q", 10, ["desktop", "--fps=120", "--panel=393x793", "--room=393x793", "--device=iPhone",
                                                 "--view-after=377x235@3", "--next-display@4", "--view-after=393x793@4.5",
                                                 "--next-display@5", "--next-display@5.6"], 23)
        q.join()
        h.at(34)
    finally:
        h.stop()
    def took(l, size):
        m = re.search(r"followed in place in (\d+) ms: " + re.escape(size) + r" pt @2× at (60|120) Hz\.$", l)
        return int(m.group(1)) if m else None
    made = vd_lines(h, 3, 6)
    verdict(len(made) == 1 and made[0][1] == "made" and "1446×800 pt @2× at 120 Hz" in made[0][2]
            and "for iPad mini (its picture: 1117×618 pt)" in made[0][2],
            f"VD space: made at the space with the controls showing, no bars (1117×618 → 1446×800): {made or said(h, 3, 6)}")
    on = [x for x in streams(h, 3, 6.9) if x[1] == "Virtual Desktop"]
    verdict(bool(on) and on[-1][2] == "1446×800", f"VD space: the Desktop on it at that size: {on}")
    hid = h.all(r"^Virtual Desktop: iPad mini hid its controls; ", 6.9, 8.9)
    verdict(len(hid) == 1 and hid[0][0] <= 7.9 and took(hid[0][1], "1218×800") is not None and 250 <= took(hid[0][1], "1218×800") <= 900,
            f"VD space: Full Screen on: followed in place at once, one step (1218×800): {hid or said(h, 6.9, 8.9)}")
    showed = h.all(r"^Virtual Desktop: iPad mini showed its controls; ", 8.9, 10.9)
    verdict(len(showed) == 1 and showed[0][0] <= 9.9 and took(showed[0][1], "1446×800") is not None,
            f"VD space: Full Screen off: back at once (1446×800): {showed or said(h, 8.9, 10.9)}")
    turned = h.all(r"^Virtual Desktop: iPad mini turned; ", 10.9, 13.5)
    verdict(len(turned) == 1 and 11.8 <= turned[0][0] <= 13.0 and took(turned[0][1], "1089×800") is not None,
            f"VD space: turned with the controls showing: after 1 s steady, the upright pane's 1089×800 (one step): {turned or said(h, 10.9, 13.5)}")
    upright = h.all(r"^Virtual Desktop: iPad mini hid its controls; ", 14.4, 16.9)
    steps = h.all(r"^Virtual Desktop: in place \(TEST ONLY.*: applySettings: with 800×1218 alone", 14.4, 16.9)
    verdict(len(upright) == 1 and upright[0][0] <= 15.6 and took(upright[0][1], "800×1218") is not None and 600 <= took(upright[0][1], "800×1218") <= 1200
            and len(steps) == 1 and "at 1600×2436 @1×" in steps[0][1] and "switch to 800×1218 @2×: complete 0" in steps[0][1],
            f"VD space: Full Screen on upright: at once, 1x then the switch (800×1218): {upright or said(h, 14.4, 16.9)}")
    pair = h.all(r"^Virtual Desktop: iPad mini (showed its controls|turned); followed in place", 16.9, 21.5)
    verdict([took(l, sz) is not None for (_, l), sz in zip(pair, ["1089×800", "1446×800"])] == [True, True] and len(pair) == 2
            and pair[0][1].startswith("Virtual Desktop: iPad mini showed its controls; ") and pair[1][1].startswith("Virtual Desktop: iPad mini turned; ")
            and pair[1][0] - pair[0][0] >= 0.95,
            f"VD space: two changes close together (Full Screen off, a turn 0.3 s later): each in place, in order, the turn 1 s after: "
            f"{[(round(t, 1), l[:90]) for t, l in pair] or said(h, 16.9, 21.5)}")
    last = [x for x in streams(h, 16.9, 22) if x[1] == "Virtual Desktop"]
    verdict(bool(last) and last[-1][2] == "1446×800", f"VD space: …ending at the right size: {last}")
    iphone = h.all(r"^Virtual Desktop: iPhone shows it now; ", 23, 25.5)
    verdict(len(iphone) == 1 and took(iphone[0][1], "800×1614") is not None,
            f"VD space: the iPhone held upright after the iPad: followed in place, inside the backing (800×1614): {iphone or said(h, 23, 25.5)}")
    phone_up = [x for x in streams(h, 23, 26) if x[1] == "Virtual Desktop"]
    verdict(bool(phone_up) and phone_up[-1][2] == "800×1614", f"VD space: the Desktop on it upright: {phone_up}")
    controls = h.all(r"^Virtual Desktop: iPhone showed its controls; ", 26, 27.9)
    verdict(len(controls) == 1 and took(controls[0][1], "1283×800") is not None,
            f"VD space: the iPhone's controls back: its 16:10 pane's 1283×800: {controls or said(h, 26, 27.9)}")
    away = h.all(r"^Virtual Desktop: iPhone ", 27.9, 29.5)
    verdict(not away, f"VD space: away from it (the main display), Full Screen on changes nothing: {away}")
    again = h.all(r"^Virtual Desktop: iPhone shows it again; ", 29.5, 33)
    verdict(len(again) == 1 and again[0][0] >= 29.9 and took(again[0][1], "800×1614") is not None,
            f"VD space: back on it within its grace: its space then (800×1614), after 1 s steady: {again or said(h, 27.9, 33)}")
    verdict(not h.all(r"beyond the backing", 0, 1e9), f"VD space: nothing beyond the backing: {said(h)}")
    verdict(len([x for x in vd_lines(h) if x[1] == "made"]) == 1, f"VD space: made once, never again: {vd_lines(h)}")
    the_iphone(out)


PRO15 = "--screen=1179x2556@3:phone"   # an iPhone 15 Pro's screen: 393×852 points at 3x


def the_iphone(out):
    """An iPhone, pixel for pixel (Noah, 2026-11-24: "middle one for iPhones, and leaving iPads as they are"): an iPhone 15
    Pro that says its screen (Viewport.screen) gets its picture's space counted in its own pixels, made as a 2x desktop of
    that many pixels, upright and on its side with Full Screen; with its controls showing grown evenly to the least macOS
    keeps at 2x (default 47, from probes P3 and P4: 540 points a side, 800 on the longer), 1297×540 on its side and 866×540
    upright, the latter landing at 1x first and taking the switch as P4 saw it; then a host whose said display draws its
    line at 744 points (short-1x, a Mac where macOS draws it elsewhere): the make falls back to the size that works at
    once, one line, and a follow in place too."""
    env = {"SILL_TEST_DISPLAYS": VD_STOPS, "SILL_TEST_VIRTUAL_DESKTOP": "1", "SILL_TEST_VD_GRACE": "3"}
    h = Host(out, "vd-phone", env, args=["--virtual-desktop", "--virtual-desktop-only-while-shown"])
    try:
        # P, an iPhone 15 Pro held upright with Full Screen (393×793, 1179×2379 px), from 1 s on the host's clock: onto it at
        # 3 (589×1189); on its side with Full Screen at 7 (734×393: 1101×589 after 1 s, in one step, as P3 saw it on a
        # display made upright); its controls back at 10.5 (718×299: grown to 1297×540, at once); upright with its controls
        # at 13 (377×235: grown to 866×540 after 1 s, at 1x first, then the switch, as P4 saw); Full Screen on upright at 16
        # (589×1189 at once); gone at 19.
        p, rp = client(h, out, "vdphone-p", 18, ["desktop", "--fps=120", "--panel=393x793", "--room=393x793", PRO15, "--device=iPhone",
                                                 "--next-display@1", "--next-display@2", "--view-after=734x393,734x393@6",
                                                 "--view-after=718x299@9.5", "--view-after=377x235,393x793@12", "--view-after=393x793@15"], 1)
        p.join()
        h.at(21)
    finally:
        h.stop()
    def took(l, size, own):
        m = re.search(r"followed in place in (\d+) ms: " + re.escape(size) + r" pt @2× at 120 Hz" + (", pixel for pixel" if own else "") + r"\.$", l)
        return int(m.group(1)) if m else None
    # A test host's Desktop streams its said display's points at 1x on the software encoder, each side rounded down to
    # even (589×1189 → 588×1188); a Mac's at Retina is its pixels, 1178×2378.
    made = vd_lines(h, 3, 7)
    verdict(len(made) == 1 and "589×1189 pt @2× at 120 Hz" in made[0][2] and "(its picture: 393×793 pt, 1179×2379 px; pixel for pixel)" in made[0][2],
            f"VD iPhone: upright with Full Screen, made pixel for pixel (393×793 pt, 1179×2379 px → 589×1189 @2×): {made or said(h, 3, 7)}")
    on = [x for x in streams(h, 3, 7) if x[1] == "Virtual Desktop"]
    verdict(bool(on) and on[-1][2] == "588×1188", f"VD iPhone: the Desktop on it at that size (the test host's 1x, even): {on}")
    side = h.all(r"^Virtual Desktop: iPhone turned; ", 7.5, 10.5)
    verdict(len(side) == 1 and 7.9 <= side[0][0] <= 9.6 and took(side[0][1], "1101×589", True) is not None,
            f"VD iPhone: on its side with Full Screen after 1 s, in place, pixel for pixel (734×393 → 1101×589): {side or said(h, 7.5, 10.5)}")
    side_steps = h.all(r"^Virtual Desktop: in place \(TEST ONLY: said, the display as the probes measured it\): applySettings: with 1101×589 ", 7.5, 10.5)
    verdict(len(side_steps) == 1 and "switch" not in side_steps[0][1] and "at 1101×589 @2×" in side_steps[0][1],
            f"VD iPhone: …in one step, no switch (P3: a size lying down on a display made upright): {side_steps or said(h, 7.5, 10.5)}")
    controls = h.all(r"^Virtual Desktop: iPhone showed its controls; ", 10.5, 13)
    verdict(len(controls) == 1 and controls[0][0] <= 11.6 and took(controls[0][1], "1297×540", False) is not None,
            f"VD iPhone: its controls on its side at once, grown to 540 tall (718×299 → 1297×540, P4's), not pixel for pixel: {controls or said(h, 10.5, 13)}")
    pane = h.all(r"^Virtual Desktop: iPhone turned; ", 13, 16)
    verdict(len(pane) == 1 and pane[0][0] >= 13.9 and took(pane[0][1], "866×540", False) is not None,
            f"VD iPhone: upright with its controls, the 16:10 pane grown to 866×540 (P4's), not pixel for pixel: {pane or said(h, 13, 16)}")
    pane_steps = h.all(r"^Virtual Desktop: in place \(TEST ONLY: said, the display as the probes measured it\): applySettings: with 866×540 ", 13, 16)
    verdict(len(pane_steps) == 1 and "at 1732×1080 @1×" in pane_steps[0][1] and "switch to 866×540 @2×: complete 0" in pane_steps[0][1],
            f"VD iPhone: …at 1732×1080 @1× first, then the switch, as P4 saw it: {pane_steps or said(h, 13, 16)}")
    back = h.all(r"^Virtual Desktop: iPhone hid its controls; ", 16, 19)
    verdict(len(back) == 1 and back[0][0] <= 17.4 and took(back[0][1], "589×1189", True) is not None,
            f"VD iPhone: Full Screen upright again at once, pixel for pixel (589×1189): {back or said(h, 16, 19)}")
    last = [x for x in streams(h, 16, 19.5) if x[1] == "Virtual Desktop"]
    verdict(bool(last) and last[-1][2] == "588×1188", f"VD iPhone: …the Desktop on it at that size: {last}")
    verdict(len([x for x in vd_lines(h) if x[1] == "made"]) == 1 and not h.all(r"macOS did not keep|beyond the backing", 0, 1e9),
            f"VD iPhone: made once, every change in place, nothing refused: {said(h)}")
    the_iphone_refused(out)


def the_iphone_refused(out):
    """macOS drawing its line elsewhere (SILL_TEST_VD_STEPS=short-1x: no size kept at 2x with a shorter side under 744
    points, P1's least, in place of P4's 540; a size not kept then does what P3 and P4 saw one do): the make falls back
    to the size that works at once, and a follow in place to another such size lands at 1x, its 2x mode never listed,
    falls back, then follows the size that works; never without a desktop."""
    env = {"SILL_TEST_DISPLAYS": VD_STOPS, "SILL_TEST_VIRTUAL_DESKTOP": "1", "SILL_TEST_VD_GRACE": "3", "SILL_TEST_VD_STEPS": "short-1x"}
    h = Host(out, "vd-phone-1x", env, args=["--virtual-desktop", "--virtual-desktop-only-while-shown"])
    try:
        # Q, the iPhone upright with Full Screen: onto it at 3 (589×1189 asked, came up at its pixels, 1178×2378 @1×: made
        # again at 800×1614); on its side with Full Screen at 7 (1101×589 asked in place after 1 s: at 2202×1178 @1×, its 2x
        # mode never listed, back after 1 s more; then 1494×800 1 s later); gone at 13.
        q, rq = client(h, out, "vdphone1x-q", 12, ["desktop", "--fps=120", "--panel=393x793", "--room=393x793", PRO15, "--device=iPhone",
                                                    "--next-display@1", "--next-display@3", "--view-after=734x393,734x393@6"], 1)
        q.join()
        h.at(15)
    finally:
        h.stop()
    refused = h.all(r"^Virtual Desktop: macOS did not keep 589×1189 pt @2× \(it came up at 1178×2378 pt @1×\); made it at 800×1614 pt @2×, the size that works", 3, 6)
    made = vd_lines(h, 3, 6)
    verdict(len(refused) == 1 and len(made) == 1 and "800×1614 pt @2× at 120 Hz" in made[0][2]
            and "at least 800 pt a side: macOS did not keep it pixel for pixel" in made[0][2] and made[0][0] >= refused[0][0],
            f"VD iPhone refused: the make falls back to the size that works at once, one line: {said(h, 3, 6)}")
    on = [x for x in streams(h, 3, 6) if x[1] == "Virtual Desktop"]
    verdict(bool(on) and on[-1][2] == "800×1614", f"VD iPhone refused: the Desktop on it at the size that works: {on}")
    back = h.all(r"^Virtual Desktop: iPhone turned; not followed in place: macOS did not list its 2x mode as usable; back at 800×1614 pt @2×", 6.5, 11.5)
    then = h.all(r"^Virtual Desktop: macOS did not keep 1101×589 pt @2× in place; following at 1494×800 pt @2×, the size that works", 6.5, 11.5)
    follow = h.all(r"^Virtual Desktop: iPhone turned; followed in place in \d+ ms: 1494×800 pt @2× at 120 Hz\.$", 7, 13)
    verdict(len(back) == 1 and len(then) == 1 and len(follow) == 1 and follow[0][0] - then[0][0] >= 0.9,
            f"VD iPhone refused: in place, back, then the size that works 1 s later: {said(h, 6.5, 11)}")
    verdict(len([x for x in vd_lines(h) if x[1] == "made"]) == 1, f"VD iPhone refused: made once (the refused one said, never streamed): {vd_lines(h)}")
    custom_sizes(out)


def custom_sizes(out):
    """Part B (Noah, 2026-11-24: custom sizes "up to 2x native resolution of device panel and 120Hz"): a test host with a
    size of its own (--virtual-desktop=5120x2880@1:60) whose encoder is said to take no picture wider than 4096 pixels and
    to carry it at 31 fps (SILL_TEST_ENCODER): it says what it would make, its encoder's note at start, the picture held to
    4096 × 2304 for the encoder (#295's EncoderLimit); an iPhone SE joining (its budget, 480,240,000 pixels a second, under
    5120 × 2880 at 60 Hz) gets the picture scaled to its budget, the display keeping its size, and once it leaves the picture
    is the encoder's again; and the CLI refusing a size over the largest current iPad's budget with its sentence."""
    r = subprocess.run([HOST, "--synthetic", "--virtual-desktop=3840x2160@2:120"], capture_output=True, text=True, timeout=30,
                       env={**os.environ, **BASE_ENV})
    verdict(r.returncode == 2 and "That’s more than Sill sends to iPad Pro 13-inch: up to 5504 × 4128 at 120 Hz" in r.stderr and not r.stdout,
            f"VD custom: the CLI refuses 7680 × 4320 at 120 Hz with the ceiling's sentence: exit {r.returncode}, {r.stderr.strip()[:200]!r}")
    env = {"SILL_TEST_DISPLAYS": VD_STOPS, "SILL_TEST_VIRTUAL_DESKTOP": "1", "SILL_TEST_VD_GRACE": "3", "SILL_TEST_ENCODER": "widest=4096,fps=31"}
    h = Host(out, "vd-custom", env, args=["--virtual-desktop=5120x2880@1:60", "--virtual-desktop-only-while-shown"])
    try:
        # P, an iPad Pro 13-inch (its screen 2064×2752 at 2x) from 1 s: onto the Virtual Desktop at 3; Q, an iPhone SE (750×1334
        # at 2x, 60 Hz) from 8 to 14, showing the same Desktop; P gone at 19. Each names itself in its hello first, as a device
        # of this build does (the budget's line names the device).
        p, rp = client(h, out, "vdcustom-p", 18, ["desktop", "--hello=0.6.3", "--fps=120", "--panel=1376x1032", "--room=1376x1032",
                                                  "--screen=2064x2752@2", "--device=iPad Pro", "--next-display@1", "--next-display@2"], 1)
        q, rq = client(h, out, "vdcustom-q", 6, ["desktop", "--hello=0.6.3", "--fps=60", "--panel=667x375", "--room=667x375",
                                                 "--screen=750x1334@2:phone", "--device=iPhone SE"], 8)
        p.join(); q.join()
        h.at(20)
    finally:
        h.stop()
    verdict(bool(h.all(r"^Virtual Desktop on for this run \(Resolution: Custom: 5120 × 2880 pixels, Refresh Rate: 60 Hz\): ", 0, 2)),
            "VD custom: --virtual-desktop's line names the size of its own and its rate")
    verdict(bool(h.all(r"^Test encoder: widest=4096,fps=31 \(SILL_TEST_ENCODER\)", 0, 2))
            and bool(h.all(r"^Virtual Desktop: Custom: 5120 × 2880 pixels at 60 Hz: This Mac’s video encoder takes at most 4096 pixels a side: "
                           r"Sill streams this scaled down to 4096 × 2304, at about 31 frames a second\.$", 0, 2)),
            f"VD custom: what this Mac's encoder carries, said at start: {said(h, 0, 2)}")
    made = vd_lines(h, 2, 6)
    verdict(len(made) == 1 and "Virtual Desktop 5120×2880 pt @1× at 60 Hz: said, never made" in made[0][2] and "its picture" not in made[0][2],
            f"VD custom: made (said) at its own size, 5120 × 2880 at 1x, 60 Hz: {made or said(h, 2, 6)}")
    held = h.all(r"^This Mac's hardware video encoder doesn’t take 5120×2880: streaming .* at 4096×2304, scaled down\.", 2, 7)
    on = [x for x in streams(h, 2, 7) if x[1] == "Virtual Desktop"]
    verdict(bool(held) and bool(on) and on[-1][2] == "4096×2304", f"VD custom: over the encoder's widest: the picture 4096 × 2304, the display 5120 × 2880: {held} {on}")
    budget = h.all(r"^Virtual Desktop: 5120×2880 at 60 Hz is more than iPhone SE takes \(480240000 pixels a second\): streaming it at 3772×2120\.$", 8, 13)
    on_q = [x for x in streams(h, 8, 13.5) if x[1] == "Virtual Desktop"]
    verdict(len(budget) == 1 and bool(on_q) and on_q[-1][2] == "3772×2120",
            f"VD custom: the iPhone SE joins: the picture scaled to its budget (3772 × 2120 at 60 Hz), the display kept: {budget} {on_q}")
    after = [x for x in streams(h, 14, 19) if x[1] == "Virtual Desktop"]
    verdict(bool(after) and after[-1][2] == "4096×2304", f"VD custom: the iPhone SE gone: the encoder's picture again (4096 × 2304): {after}")
    verdict(len([x for x in vd_lines(h) if x[1] == "made"]) == 1 and not h.all(r"followed in place|turned|beyond the backing", 0, 1e9),
            f"VD custom: made once, never followed (a size of its own keeps its size): {said(h)}")


def the_wait(out):
    """Settings' wait (HostConfig.virtualDesktopWait, the CLI's --virtual-desktop-wait), no SILL_TEST_VD_GRACE: see the
    docstring. One host at the default 5 s with --darken=any's dry run (one made-up screen to cover), one at 30 s."""
    env = {"SILL_TEST_DISPLAYS": VD_STOPS, "SILL_TEST_VIRTUAL_DESKTOP": "1", "SILL_TEST_PRIVACY_DISPLAYS": "1"}
    h = Host(out, "vdwait", env, args=["--virtual-desktop", "--virtual-desktop-only-while-shown", "--darken=any"])
    try:
        # A: onto it (two steps), away at 8 and back at 12 (within 5 s), away at 16 for good (removed 5 s later), back onto
        # it at 23 (2 s after the removal: the spacing's 3 s), and gone at 30 while it shows the Virtual Desktop.
        a, ra = client(h, out, "vdwait-a", 30, ["desktop", "--fps=60", "--panel=1133x744", "--room=1133x744", "--device=iPad mini",
                                                "--next-display@2", "--next-display@4", "--next-display@8", "--next-display@11",
                                                "--next-display@12", "--next-display@16", "--next-display@22.5", "--next-display@23"], 1)
        a.join()
        h.at(41)
    finally:
        h.stop()
    verdict(bool(h.all(r"^Test Virtual Desktop: this host can have it .* its grace 5 s\.")),
            "VD wait: without SILL_TEST_VD_GRACE the host takes Settings' 5 s, and says so")
    first = vd_lines(h, 4, 7.5)
    verdict(len(first) == 1 and first[0][1] == "made", f"VD wait: made (said) when stepped onto: {first or said(h, 4, 7.5)}")
    verdict(not vd_lines(h, 7.5, 16.5), f"VD wait: away at 9, back at 13, inside its 5 s: kept, nothing made or removed: {said(h, 7.5, 16.5)}")
    gone = [x for x in vd_lines(h, 16.5, 23.8) if x[1] == "removed"]
    verdict(len(gone) == 1 and 21.4 <= gone[0][0] <= 23.4 and "Virtual Desktop: no device has shown it for 5 s; removed it." in gone[0][2]
            and "(TEST ONLY: none was made.)" in gone[0][2], f"VD wait: away at 17 for good: removed 5 s later: {gone or said(h, 16.5, 23.8)}")
    again = [x for x in vd_lines(h, 23.8, 28) if x[1] == "made"]
    waited = h.all(r"^Virtual Desktop: waited \d+\.\d s before making it \(3 s since the last change\)\.", 23.8, 28)
    verdict(len(again) == 1 and bool(gone) and again[0][0] - gone[0][0] >= 2.9 and len(waited) == 1,
            f"VD wait: back onto it 2 s after the removal: made again 3 s after it, the wait said: {again} {waited}")
    left = h.all(r"^Privacy: the last device left; this Mac’s screen stays dark for 5 s in case it comes back", 29.5, 34)
    end = [x for x in vd_lines(h, 34, 42) if x[1] == "removed"]
    hold = h.all(r"^Privacy: this Mac’s screen stays dark while the Virtual Desktop goes, until its displays settle\.$", 34, 42)
    lit = h.all(r"^Privacy \(dry run\): would light this Mac’s screen again", 30, 42)
    verdict(len(left) == 1 and len(end) == 1 and "no device has shown it for 5 s" in end[0][2] and 4.5 <= end[0][0] - left[0][0] <= 6.2,
            f"VD wait: the last device gone while it shows it: both 5 s waits start, the Virtual Desktop goes 5 s later: {left} {end or said(h, 34, 42)}")
    verdict(len(hold) == 1 and len(lit) == 1 and len(end) == 1 and 0.9 <= lit[0][0] - end[0][0] <= 2.1 and lit[0][0] - left[0][0] <= 7.8,
            f"VD wait: the dark holds while it goes, and lights a second after, never before: {hold} {end} {lit}")
    changes = [t for t, _, _ in vd_lines(h)]
    verdict(all(b2 - b1 >= 2.95 for b1, b2 in zip(changes, changes[1:])), f"VD wait: never two changes within 3 s: {[round(t, 1) for t in changes]}")

    h2 = Host(out, "vdwait30", {"SILL_TEST_DISPLAYS": VD_STOPS, "SILL_TEST_VIRTUAL_DESKTOP": "1"},
              args=["--virtual-desktop", "--virtual-desktop-only-while-shown", "--virtual-desktop-wait=30"])
    try:
        b, rb = client(h2, out, "vdwait30-b", 12, ["desktop", "--fps=60", "--panel=1133x744", "--room=1133x744", "--device=iPad mini",
                                                   "--next-display@2", "--next-display@3", "--next-display@5"], 1)
        b.join()
        h2.at(16)
    finally:
        h2.stop()
    verdict(bool(h2.all(r"^Test Virtual Desktop: this host can have it .* its grace 30 s\.")), "VD wait: --virtual-desktop-wait=30 says 30 s")
    made30 = vd_lines(h2, 3, 6)
    verdict(len(made30) == 1 and made30[0][1] == "made" and not [x for x in vd_lines(h2) if x[1] == "removed"],
            f"VD wait: 30 s: made, and still there 10 s after the step away: {said(h2)}")


if __name__ == "__main__":
    if len(sys.argv) != 2: raise SystemExit(__doc__)
    sys.exit(main(sys.argv[1]))
