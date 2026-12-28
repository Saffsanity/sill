#!/usr/bin/env python3
"""TEST ONLY: Automatic Frame Rate on the Mac (docs/auto-frame-rate-plan.md), the real StreamCoordinator on loopback test hosts: the software encoder
let run at 120 (SILL_TEST_SOFTWARE_ENCODER=120), no router, no screen, a pattern of noise that fills its bits, two said displays and a said Virtual
Desktop (SILL_TEST_DISPLAYS, SILL_TEST_VIRTUAL_DESKTOP), a made-up slow link of 4 Mbit/s (SILL_TEST_LINK). What a real network, a hardware encoder
or a device's picture does is not here.

- apart: a device that does not ask, on that link: not one step, 120 throughout. One that asks, on no such link: no step either.
- steps: one that asks goes from 120 to 60 to 30, the log says each, kind 16 the rate that runs, Stats for Nerds "link"; it turns: the rate stays; the
  person picks 60: 60 at once, and nothing moves it any more.
- limit: the Mac's Frame Rate set to 80 by hand while it is held: 80 at once, then 40, never 30. Another Quality: the rate stays, judged again.
- desktop: on the Virtual Desktop: the display is made once, at 120 Hz, and the steps leave it alone; a turn of the device is followed as ever.
- up: on 4.7 Mbit/s, which carries 30 of these pictures and not 40: 40 tried after 30 good seconds, and back.
- recording: no step while the device records; one after.
- two: a device at a fixed 120 beside it: the stream they share never restarts for a step.
  (Low, on 1 Mbit/s: at Balanced the software encoder makes 16 frames a second of that much noise, and under 30 a step would save nothing, so none is taken.)
- busy: turns, steps to the next display and settings for 40 seconds, some at the very second a step is due: no step begins in another restart, the
  last word stands, and the device leaves: nothing streams afterwards.

    Scripts/auto-rate-check/live.py OUT [CASE...]

Nine hosts, under a minute each, two at a time. Needs .build/release/SillHost. Exits 1 when a verdict fails."""
import importlib.util, os, re, sys, threading

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("desktop_live", os.path.join(HERE, "../desktop-check/live.py"))
live = importlib.util.module_from_spec(_spec); _spec.loader.exec_module(live)
Host, client, verdict = live.Host, live.client, live.verdict
STOPS = "Built-in Retina Display:640x400@1:120:0,0;DELL U2723QE:640x400@1:60:640,0"
LINK = {"SILL_TEST_LINK": "down=4,delay=40"}
ENV = {"SILL_TEST_DISPLAYS": STOPS, "SILL_TEST_VIRTUAL_DESKTOP": "1", "SILL_TEST_VD_GRACE": "5", "SILL_TEST_SOFTWARE_ENCODER": "120",
       "SILL_TEST_PATTERN": "noise"}
DUO = ["desktop", "--fps=120", "--panel=935x567", "--room=935x567", "--screen=2007x2853@3:phone:120Hz", "--device=iPhone Duo", "--nerd-stats", "--ping=0.25"]
AUTO = DUO + ["--auto-rate"]
PICKS = '{"width":935,"height":567,"fps":%d,"room":{"width":935,"height":567}}'      # a viewport without Automatic


def steps(h, after=0, before=1e9):
    return [(round(t, 1), int(m[1]), int(m[2]), m[3]) for t, l in h.all(r"^Frame Rate: ", after, before)
            for m in [re.match(r"Frame Rate: (\d+) → (\d+) fps for .*? \((.*)\)\.$", l)] if m]


def rates(h, after=0, before=1e9):
    """The stream's starts: [(when, fps)]."""
    return [(round(t, 1), int(re.search(r", (\d+) fps, ", l)[1])) for t, l in h.all(r"^Streaming .*, \d+ fps, ", after, before)]


def case_apart(out):
    a = Host(out, "apart-old", {**ENV, **LINK}, args=["--virtual-desktop"]); b = Host(out, "apart-good", ENV, args=["--virtual-desktop"])
    try:
        ca, ra = client(a, out, "apart-old", 30, DUO, 1); cb, _ = client(b, out, "apart-good", 30, AUTO, 1); ca.join(); cb.join()
    finally: a.stop(); b.stop()
    short = a.all(r"^Link to .*cannot carry")
    verdict(bool(short), f"apart: the made-up link is too slow for 120 ({len(short)} of the Mac's own lines)")
    verdict(not steps(a) and rates(a)[-1][1] == 120 and rates(a)[-1][0] < 2, f"apart: a device that does not ask: no step, {rates(a)}")
    verdict("auto frame rate True" in ra.get("out", ""), "apart: the Mac says it can")
    verdict(not steps(b) and rates(b)[-1][1] == 120 and rates(b)[-1][0] < 2, f"apart: one that asks, on a good connection: no step, {rates(b)}")


def case_steps(out):
    h = Host(out, "steps", {**ENV, **LINK}, args=["--virtual-desktop"])
    try:
        c, r = client(h, out, "steps", 46, AUTO + ["--view-after=567x935,567x935@24", f"--raw9={PICKS % 60}@32"], 1); c.join(); h.at(48)
    finally: h.stop()
    s = steps(h)
    verdict([x[1:3] for x in s[:2]] == [(120, 60), (60, 30)], f"steps: 120 to 60 to 30: {s}")
    verdict(bool(s) and 6 <= s[0][0] <= 14 and all("seconds late" in x[3] for x in s[:2]), "steps: the first about 8 s after the first picture, for late seconds")
    after = [next(((round(t - x[0], 2), f) for t, f in rates(h, x[0] - 0.05, x[0] + 3)), None) for x in s[:2]]
    verdict([a and a[1] for a in after] == [60, 30], f"steps: the stream starts again at each, after (s, fps): {after}")
    text = r.get("out", "")
    verdict(re.search(r"asked=120 heldBy=link", text) is not None, f"steps: Stats says what holds it: {re.findall(r'asked=.* heldBy=.*', text)}")
    turned = rates(h, 24.5, 32.5)
    verdict(all(f == 30 for _, f in turned) and not steps(h, 24.5, 28), f"steps: a turn keeps the rate: {turned}")
    verdict([f for _, f in rates(h, 32.8, 35)] == [60] and not steps(h, 32.9), f"steps: 60 picked: 60 at once and for good: {rates(h, 32.8)} {steps(h, 32.9)}")


def case_limit(out):
    h = Host(out, "limit", {**ENV, **LINK}, args=["--virtual-desktop"])
    try:
        c, _ = client(h, out, "limit", 50, AUTO + ["--set=maxFPS=80@14", "--set=bitrate=8000000@36"], 1); c.join()
    finally: h.stop()
    first, later = steps(h, 0, 15), steps(h, 15)
    verdict(bool(first) and first[0][1:3] == (120, 60), f"limit: held to 60 first: {first}")
    at = rates(h, 14.8, 16.5)
    verdict(bool(at) and at[-1][1] == 80, f"limit: the Mac's Frame Rate set to 80: 80 at once: {at}")
    verdict(bool(later) and later[0][1:3] == (80, 40) and all(x[2] in (40, 80) for x in later), f"limit: then 40, never 30: {later}")
    q = rates(h, 36.8, 38.5); before = [f for _, f in rates(h, 0, 36.8)][-1:]
    verdict(bool(q) and [q[0][1]] == before, f"limit: another Quality keeps the rate: {before} then {q}")


def case_desktop(out):
    h = Host(out, "desktop", {**ENV, **LINK, "SILL_TEST_PATTERN_HZ": "display"}, args=["--virtual-desktop"])
    try:
        c, _ = client(h, out, "desktop", 44, AUTO + ["--next-display@20", "--next-display@20.2", "--view-after=567x935,567x935@30", f"--raw9={PICKS % 120}@37"], 1); c.join()
    finally: h.stop()
    s = steps(h, 0, 20)
    verdict([x[1:3] for x in s[:2]] == [(120, 60), (60, 30)], f"desktop: held to 30 on another display first: {s}")
    made = [l for _, l in h.all(r"^Virtual Desktop \d+×\d+ pt .*: said, never made")]
    verdict(len(made) == 1 and "at 120 Hz" in made[0], f"desktop: made once, at 120 Hz whatever is held: {made}")
    got = [int(m[1]) for _, l in h.all(r"^\[1s\]", 23, 30) for m in [re.search(r"cap\.complete (\d+)", l)] if m]
    verdict(bool(got) and all(28 <= x <= 32 for x in got), f"desktop: every fourth refresh of it captured: {got}")
    turned = [l for _, l in h.all(r"followed in place", 30, 36)]
    verdict(len(turned) == 1 and {f for _, f in rates(h, 31, 37.5)} == {30}, f"desktop: a turn is followed in place, still at 30: {turned} {rates(h, 31, 37.5)}")
    at = rates(h, 37.8)
    verdict(bool(at) and at[0][0] < 38.5 and {f for _, f in at} == {120}, f"desktop: 120 picked: 120 at once, the display as it was: {rates(h, 37.8)}")
    verdict(not h.all(r"Virtual Desktop: .*(removed|made again)", 4, 44), "desktop: never removed or made again meanwhile")


def case_up(out):
    h = Host(out, "up", {**ENV, "SILL_TEST_LINK": "down=4.7,delay=40"}, args=["--virtual-desktop"])
    try:
        c, _ = client(h, out, "up", 56, AUTO, 1); c.join()
    finally: h.stop()
    s = steps(h)
    verdict([x[1:3] for x in s[:4]] == [(120, 60), (60, 30), (30, 40), (40, 30)], f"up: 30 fits and 40 does not: down, 40 tried, back: {s}")
    verdict(len(s) >= 4 and 29 <= s[2][0] - s[1][0] <= 36 and s[3][0] - s[2][0] <= 6, "up: tried half a minute later, and back within 6 s")
    verdict([f for _, f in rates(h) if _ > 5] == [x[2] for x in s], f"up: one start of the stream for each: {rates(h)}")


def case_recording(out):
    h = Host(out, "recording", {**ENV, **LINK}, args=["--virtual-desktop"])
    try:
        c, _ = client(h, out, "recording", 40, AUTO + ["--stats", "--recording@2", "--recording-off@24"], 1); c.join()
    finally: h.stop()
    verdict(not steps(h, 0, 25) and {f for _, f in rates(h, 0, 25)} == {120}, f"recording: no step while it records: {steps(h, 0, 25)}")
    verdict([x[1:3] for x in steps(h, 25)][:1] == [(120, 60)], f"recording: one after: {steps(h, 25)}")


def case_two(out):
    h = Host(out, "two", {**ENV, **LINK}, args=["--virtual-desktop"])
    try:
        b, _ = client(h, out, "two-fixed", 36, ["desktop", "--fps=120", "--device=iPad Pro", "--ping=0.25"], 1); a, r = client(h, out, "two-auto", 30, AUTO, 3); a.join(); b.join()
    finally: h.stop()
    verdict({f for _, f in rates(h)} == {120} and len(rates(h, 4, 33)) == 0, f"two: the stream beside a device at 120 never restarts: {rates(h)}")
    verdict(all(x[1] >= 60 and x[2] >= 60 for x in steps(h)) or not steps(h), f"two: what the log says of the one on Automatic: {steps(h)}")


def case_busy(out):
    h = Host(out, "busy", {**ENV, **LINK}, args=["--virtual-desktop"])
    turns = [f"--view-after={'567x935,567x935' if k % 2 else '935x567,935x567'}@{4 + k * 2.3:.1f}" for k in range(16)]
    picks = [f"--next-display@{t}" for t in (8.0, 8.04, 21.1, 21.2, 21.3, 33.0)] + ["--set=bitrate=8000000@8.1", "--set=bitrate=15000000@16.05", "--set=maxFPS=80@30.2", "--set=maxFPS=120@31.1"]
    try:
        c, _ = client(h, out, "busy", 43, AUTO + turns + picks + ["--set=maxFPS=60@41.6"], 1); c.join(); h.at(49)
        alive = h.p.poll() is None
    finally: h.stop()
    verdict(alive, "busy: the host is well")
    verdict(len(h.all(r"^Client left|client left|0 clients")) > 0 and not rates(h, 45), f"busy: the device left: nothing streams after it: {rates(h, 45)}")
    at = {t: f for t, f in rates(h)}
    verdict(bool(steps(h)), "busy: steps were taken among all that")
    for t, _, to, _ in steps(h):
        after = [f for x, f in sorted(at.items()) if t - 0.05 <= x <= t + 4]
        if after and after[0] != to and min(to, 60) != after[0]: verdict(False, f"busy: a step to {to} at {t} s, and the stream started at {after[0]}")
    last = rates(h)[-1:]
    verdict(bool(last) and last[0][1] <= 60, f"busy: the last word, the Mac's 60, stands: {last}")
    verdict(True, f"busy: {len(at)} starts of the stream, {len(steps(h))} steps among them: {steps(h)}")


CASES = {n[5:]: f for n, f in list(globals().items()) if n.startswith("case_")}


def main(out, names):
    os.makedirs(out, exist_ok=True)
    todo = [n for n in CASES if not names or n in names]
    def work():
        while todo:
            n = todo.pop(0)
            try: CASES[n](out)
            except (Exception, SystemExit) as e: verdict(False, f"{n}: did not run through: {e!r}")
    ts = [threading.Thread(target=work) for _ in range(2)]
    for t in ts: t.start()
    for t in ts: t.join()
    bad = [w for ok, w in live.verdicts if not ok]
    print(f"{len(live.verdicts) - len(bad)} of {len(live.verdicts)} verdicts ok")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1], sys.argv[2:]))
