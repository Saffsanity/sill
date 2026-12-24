#!/usr/bin/env python3
"""TEST ONLY: a stream slower than the Virtual Desktop takes its refreshes evenly (EvenCap; Noah, 2026-12-22: "rock solid
frametimes, framerates and consistency with lowest latency reasonable"). One loopback test host on the software encoder let
run at 120 (SILL_TEST_SOFTWARE_ENCODER=120), no router, no screen, on a small 120 Hz stop whose test pattern is drawn at 120
Hz as Sill's own display is, with something moving on every refresh (SILL_TEST_PATTERN_HZ=120), through the same CappedFrames as a real capture's;
nothing made, moved or captured. The Frame Rate limit goes 120, 60, 30 and 60 (kind 17), the pattern's rate never.

Read from each full second of the host's stats line: `cap.complete`, the frames taken (the limit's number, one more or less
as the second's edges fall), `cap.leftOut` (the rest of the 120), `cap.held` (none or next to none in motion) and `cap.gap`,
the time between two taken by the display's clock, its longest within a millisecond of its average. A second in which the
pattern itself missed a refresh (`syn.missed`: a busy Mac ran the test's timer late, so no frame of it ever came) is printed
and not judged for its gaps; three others of each limit must be there. A frame the host itself lost or held up still fails.

Then the Mac's own displays (Noah, 2026-12-23: "This should only be true on the virtual display. If a display is 60Hz, 75Hz, etc,
the display should run at 75Hz and so should the stream and Sill"), the pattern drawn at the rate of the display shown and given
as the capture is asked for it (SILL_TEST_PATTERN_HZ=display), for a device that asks 120:
- a 75 Hz monitor and the Virtual Desktop (said, never made), stepped between twice: "@75 fps", "@120 fps", each time; 75 taken a
  second on the monitor; the device told 75 and 120 each time (kind 16's running stream, and kind 58's word of what holds it);
  then the limit 60 on the monitor: 60 asked for and no more.
- the Mac's own 120 Hz screen: 120, and with the limit 60 the capture asked for 60, not for every refresh.

    Scripts/desktop-check/even.py OUT

Three hosts, 34, 31 and 15 s. Needs .build/release/SillHost, or another build's in DESKTOP_CHECK_HOST. Exits 1 when a verdict fails."""
import importlib.util, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("desktop_live", os.path.join(HERE, "live.py"))
live = importlib.util.module_from_spec(_spec); _spec.loader.exec_module(live)
live.HOST = os.environ.get("DESKTOP_CHECK_HOST") or live.HOST
Host, client, verdict = live.Host, live.client, live.verdict
ENV = {"SILL_TEST_DISPLAYS": "Built-in Retina Display:480x300@1:120:0,0", "SILL_TEST_SOFTWARE_ENCODER": "120", "SILL_TEST_PATTERN_HZ": "120"}


def seconds(h, after, before):
    """(taken, left out, held, gap average, gap longest, encoded, missed by the pattern) of each stats line between two times."""
    out = []
    for _, l in h.all(r"^\[1s\]", after, before):
        n = lambda key: int((re.search(r"(?:^|\s)" + re.escape(key) + r" (\d+)(?= |$)", l) or [0, 0])[1])
        g = re.search(r"cap\.gap ([\d.]+)/([\d.]+)", l)
        out.append((n("cap.complete"), n("cap.leftOut"), n("cap.held"), float(g[1]) if g else 0, float(g[2]) if g else 0, n("enc.out"), n("syn.missed")))
    return out


def starts(h):
    """Each start of the pattern: (when, its fps, how its capture is asked for)."""
    rx = re.compile(r"^Synthetic capture: \S+ @(\d+) fps.*\(SILL_TEST_PATTERN_HZ\), (.*)$")
    return [(t, int(m[1]), m[2]) for t, l in h.all(r"^Synthetic capture: ") for m in [rx.search(l)] if m]


def told(text):
    """The running stream's rate as the device was told it (kind 16), and what holds it (kind 58): each change, with when."""
    rates, holds = [], []
    for t, fps in re.findall(r"settings at ([\d.]+)s answering=.* stream=\d+x\d+@(\d+)/", text):
        if not rates or rates[-1][1] != int(fps): rates.append((float(t), int(fps)))
    for t, held, hz in re.findall(r"macStats rate at ([\d.]+)s: asked=120 heldBy=(\S+) displayHz=(\S+)", text):
        if not holds or holds[-1][1:] != (held, hz): holds.append((float(t), held, hz))
    return rates, holds


OWN_75, SILLS_120 = "asked every 6.7 ms of a 75 Hz display", "asked every 4.2 ms of a 120 Hz display"


def own_displays(out):
    small = ["desktop", "--fps=120", "--panel=480x300", "--device=iPhone Duo", "--nerd-stats"]
    h = Host(out, "own-75", {**ENV, "SILL_TEST_DISPLAYS": "DELL U2723QE:480x300@1:75:0,0", "SILL_TEST_PATTERN_HZ": "display",
                             "SILL_TEST_VIRTUAL_DESKTOP": "1", "SILL_TEST_VD_GRACE": "30"}, args=["--virtual-desktop"])
    try:
        # The monitor from 1 s; the Virtual Desktop at 6, the monitor at 11, the Virtual Desktop at 16, the monitor at 21; the limit 60 at 26.
        c, r = client(h, out, "own-75", 29, small + ["--next-display@5", "--next-display@10", "--next-display@15", "--next-display@20",
                                                     "--set=maxFPS=60@25"], 1)
        c.join()
    finally:
        h.stop()
    got = starts(h)
    want = [(75, OWN_75), (120, SILLS_120), (75, OWN_75), (120, SILLS_120), (75, OWN_75), (60, "asked every 15.7 ms of a 75 Hz display, for 60 a second")]
    verdict([x[1:] for x in got] == want, f"own displays: a 75 Hz monitor, the Virtual Desktop, and both again: 75 and 120 each time, then 60 of 75: {got}")
    for a, b, rate in [(3.5, 5.9, 75), (13, 15.9, 75), (23, 25.9, 75), (28, 29.9, 60)]:
        rows = seconds(h, a, b)
        verdict(len(rows) >= 1 and all(abs(t - rate) <= 2 and l == 0 and k == 0 for t, l, k, *_ in rows), f"own displays: {rate} a second taken from the monitor, none left out: {rows}")
    rates, holds = told(r.get("out", ""))
    verdict([x for _, x in rates][-6:] == [75, 120, 75, 120, 75, 60], f"own displays: the device told the stream's rate at each (kind 16): {rates}")
    steps = [t for t, _ in rates][-5:]
    verdict(len(steps) == 5 and all(0 <= t - s <= 2 for t, s in zip(steps, [5, 10, 15, 20, 25])), f"own displays: …within 2 s of each step: {steps}")
    verdict([x[1:] for x in holds][-6:] == [("display", "75"), ("None", "120"), ("display", "75"), ("None", "120"), ("display", "75"), ("limit", "75")],
            f"own displays: and what holds it (kind 58): {holds}")

    h2 = Host(out, "own-120", {**ENV, "SILL_TEST_PATTERN_HZ": "display"})
    try:
        c, r = client(h2, out, "own-120", 13, small + ["--set=maxFPS=60@6"], 1)
        c.join()
    finally:
        h2.stop()
    got = starts(h2)
    verdict([x[1:] for x in got] == [(120, SILLS_120), (60, "asked every 15.7 ms of a 120 Hz display, for 60 a second")],
            f"own displays: the Mac's own 120 Hz screen: 120, then the limit 60: 60 asked for, never every refresh: {got}")
    rows = seconds(h2, 9, 13.9)
    verdict(len(rows) >= 3 and all(abs(t - 60) <= 2 and l == 0 and k == 0 for t, l, k, *_ in rows), f"own displays: 60 a second taken from it, none left out: {rows}")


def main(out):
    os.makedirs(out, exist_ok=True)
    h = Host(out, "even", ENV)
    try:
        c, _ = client(h, out, "even", 32, ["desktop", "--fps=120", "--panel=480x300", "--device=iPhone Duo", "--set=maxFPS=60@7",
                                           "--set=maxFPS=30@15", "--set=maxFPS=60@23"], 1)
        c.join()
    finally:
        h.stop()
    words = [l for _, l in h.all(r"^Synthetic capture: ")]
    verdict(any("one refresh in 2 taken (every 16.7 ms)" in l for l in words) and any("one refresh in 4 taken (every 33.3 ms)" in l for l in words),
            f"even: the host says of how many refreshes it takes one: {words}")
    # Each limit's seconds, from 2 s after it was set (the restart's own second left out) to the next.
    for a, b, rate in [(3, 7.9, 120), (10, 15.9, 60), (18, 23.9, 30), (26, 31.9, 60)]:
        got, want = seconds(h, a, b), 1000 / rate
        rows = " ".join(f"{t}+{l}({k} held) {avg}/{top}" + (f" (the pattern missed {m})" if m else "") for t, l, k, avg, top, _, m in got)
        whole = [r for r in got if not r[-1]]
        verdict(len(got) >= 3 and all(abs(t - rate) <= 1 for t, *_ in got), f"even: {rate} a second taken in every second: {rows}")
        verdict(len(got) >= 3 and all(abs(t + l - 120) <= 3 for t, l, *_ in got), f"even: {rate}: the rest of the 120 left out")
        verdict(len(whole) >= 3 and all(abs(avg - want) <= 0.3 and top - avg <= 1 for *_, avg, top, _, _ in whole), f"even: {rate}: {want:.1f} ms apart, the longest as the average")
        verdict(len(got) >= 3 and all(e >= t - 2 for t, *_, e, _ in got), f"even: {rate}: each encoded: {[e for *_, e, _ in got]}")
    own_displays(out)
    failed = [w for ok, w in live.verdicts if not ok]
    print(f"{len(live.verdicts) - len(failed)} of {len(live.verdicts)} verdicts held")
    return 0 if not failed else 1


if __name__ == "__main__":
    if len(sys.argv) != 2: raise SystemExit(__doc__)
    sys.exit(main(sys.argv[1]))
