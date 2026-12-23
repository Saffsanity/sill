#!/usr/bin/env python3
"""TEST ONLY: a stream slower than its display takes the display's refreshes evenly (EvenCap; Noah, 2026-12-22: "rock solid
frametimes, framerates and consistency with lowest latency reasonable"). One loopback test host on the software encoder let
run at 120 (SILL_TEST_SOFTWARE_ENCODER=120), no router, no screen, on a small 120 Hz stop whose test pattern is drawn at 120
Hz with something moving on every refresh (SILL_TEST_PATTERN_HZ=120), through the same CappedFrames as a real capture's;
nothing made, moved or captured. The Frame Rate limit goes 120, 60, 30 and 60 (kind 17), the pattern's rate never.

Read from each full second of the host's stats line: `cap.complete`, the frames taken (the limit's number, one more or less
as the second's edges fall), `cap.leftOut` (the rest of the 120), `cap.held` (none or next to none in motion) and `cap.gap`,
the time between two taken by the display's clock, its longest within a millisecond of its average.

    Scripts/desktop-check/even.py OUT

One host, 34 s. Needs .build/release/SillHost, or another build's in DESKTOP_CHECK_HOST. Exits 1 when a verdict fails."""
import importlib.util, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("desktop_live", os.path.join(HERE, "live.py"))
live = importlib.util.module_from_spec(_spec); _spec.loader.exec_module(live)
live.HOST = os.environ.get("DESKTOP_CHECK_HOST") or live.HOST
Host, client, verdict = live.Host, live.client, live.verdict
ENV = {"SILL_TEST_DISPLAYS": "Built-in Retina Display:480x300@1:120:0,0", "SILL_TEST_SOFTWARE_ENCODER": "120", "SILL_TEST_PATTERN_HZ": "120"}


def seconds(h, after, before):
    """(taken, left out, held, gap average, gap longest, encoded) of each stats line between two times."""
    out = []
    for _, l in h.all(r"^\[1s\]", after, before):
        n = lambda key: int((re.search(r"(?:^|\s)" + re.escape(key) + r" (\d+)(?= |$)", l) or [0, 0])[1])
        g = re.search(r"cap\.gap ([\d.]+)/([\d.]+)", l)
        out.append((n("cap.complete"), n("cap.leftOut"), n("cap.held"), float(g[1]) if g else 0, float(g[2]) if g else 0, n("enc.out")))
    return out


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
        rows = " ".join(f"{t}+{l}({k} held) {avg}/{top}" for t, l, k, avg, top, _ in got)
        verdict(len(got) >= 3 and all(abs(t - rate) <= 1 for t, *_ in got), f"even: {rate} a second taken in every second: {rows}")
        verdict(len(got) >= 3 and all(abs(t + l - 120) <= 3 for t, l, *_ in got), f"even: {rate}: the rest of the 120 left out")
        verdict(len(got) >= 3 and all(abs(avg - want) <= 0.3 and top - avg <= 1 for *_, avg, top, _ in got), f"even: {rate}: {want:.1f} ms apart, the longest as the average")
        verdict(len(got) >= 3 and all(e >= t - 2 for t, *_, e in got), f"even: {rate}: each encoded: {[e for *_, e in got]}")
    failed = [w for ok, w in live.verdicts if not ok]
    print(f"{len(live.verdicts) - len(failed)} of {len(live.verdicts)} verdicts held")
    return 0 if not failed else 1


if __name__ == "__main__":
    if len(sys.argv) != 2: raise SystemExit(__doc__)
    sys.exit(main(sys.argv[1]))
