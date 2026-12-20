#!/usr/bin/env python3
"""TEST ONLY: the Virtual Desktop keeps no rate it was made with (Noah, 2026-12-20: made at 30 fps, it stayed at 30 once he
chose 120, until it was removed and made again). Loopback test hosts (the software encoder, which streams 60 at most, no
router, no screen), SILL_TEST_DISPLAYS' two stops and the Virtual Desktop only said (SILL_TEST_VIRTUAL_DESKTOP, its grace
SILL_TEST_VD_GRACE=5 s); nothing made, moved or captured.

- An iPad mini sets the Frame Rate limit to 30 (kind 17) and steps onto the Virtual Desktop: said at 1218×800 at 30 Hz, the
  Desktop on it at 30 fps. The limit 60: 60 Hz in place (about 320 ms, the said display as the probes measured one), the
  Desktop restarted once at 60 fps, nothing made or removed. The limit 30 again: the settings' own restart at 30 fps, then
  30 Hz in place, no second restart. Stepped away, the limit 60 while no device shows it: 60 Hz in place, the Desktop on
  the main display untouched by it; stepped back within the grace: the same display, at 60 fps. The iPad asks 30 fps of
  its own (a viewport): 30 Hz in place.
- A host whose said display refuses a rate (SILL_TEST_VD_STEPS=rate-refused): the limit 60 removes it, said, and the
  Desktop that still shows its stop makes it again at 60 Hz once the spacing's 3 s allow, at 60 fps.

    Scripts/desktop-check/rate.py OUT

Needs .build/release/SillHost. Exits 1 when a verdict fails."""
import importlib.util, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("desktop_live", os.path.join(HERE, "live.py"))
live = importlib.util.module_from_spec(_spec); _spec.loader.exec_module(live)
Host, client, verdict, streams, vd_lines, said = live.Host, live.client, live.verdict, live.streams, live.vd_lines, live.said

ENV = {"SILL_TEST_DISPLAYS": live.VD_STOPS, "SILL_TEST_VIRTUAL_DESKTOP": "1", "SILL_TEST_VD_GRACE": "5"}
IPAD = ["desktop", "--fps=60", "--panel=1133x744", "--room=1133x744", "--device=iPad mini"]


def on_vd(h, after, before):
    return [x for x in streams(h, after, before) if x[1] == "Virtual Desktop"]


def rate_lines(h, after, before):
    return [l for _, l in h.all(r"^Virtual Desktop: \d+ Hz now \(was \d+ Hz\), in place in \d+ ms", after, before)]


def main(out):
    os.makedirs(out, exist_ok=True)
    h = Host(out, "vdrate", ENV, args=["--virtual-desktop"])
    try:
        # The iPad from 1 s: the limit 30 at 1.5; onto the Virtual Desktop at 2 and 3 (two steps); the limit 60 at 8, 30 at
        # 12; away at 15 (the main display), the limit 60 at 16; back at 18 and 19 (within the 5 s grace); 30 fps of its own
        # at 22; gone at 26.
        a, ra = client(h, out, "vdrate-a", 25, IPAD + ["--set=maxFPS=30@0.5", "--next-display@1", "--next-display@2",
                                                       "--set=maxFPS=60@7", "--set=maxFPS=30@11", "--next-display@14",
                                                       "--set=maxFPS=60@15", "--next-display@17", "--next-display@18",
                                                       "--fps-after=30@21"], 1)
        a.join()
        h.at(27)
    finally:
        h.stop()
    made = vd_lines(h, 2, 7)
    verdict(len(made) == 1 and made[0][1] == "made" and "1218×800 pt @2× at 30 Hz" in made[0][2],
            f"rate: made (said) at the limit's 30 Hz: {made or said(h, 2, 7)}")
    first = on_vd(h, 2, 8)
    verdict(bool(first) and first[-1][3] == 30, f"rate: the Desktop on it at 30 fps: {first}")
    up = rate_lines(h, 8, 12)
    m = re.search(r"in place in (\d+) ms: 1218×800 pt @2×\.$", up[0]) if len(up) == 1 else None
    verdict(m is not None and "60 Hz now (was 30 Hz)" in up[0] and 250 <= int(m.group(1)) <= 900,
            f"rate: the limit 60: 60 Hz in place, the same display: {up or said(h, 8, 12)}")
    restart = h.all(r"^Desktop: the Virtual Desktop is at 60 Hz now; restarting at 60 fps \(was 30\)\.$", 8, 12)
    up_vd = on_vd(h, 8, 12)
    verdict(len(restart) == 1 and len(up_vd) == 1 and up_vd[0][3] == 60 and up_vd[0][2] == "2436×1600",
            f"rate: the Desktop restarted once, at 60 fps, its size the same: {restart} {up_vd}")
    down = rate_lines(h, 12, 15)
    down_vd = on_vd(h, 12, 15)
    verdict(len(down) == 1 and "30 Hz now (was 60 Hz)" in down[0] and len(down_vd) == 1 and down_vd[0][3] == 30
            and not h.all(r"^Desktop: the Virtual Desktop is at", 12, 15),
            f"rate: the limit 30: the settings' restart at 30 fps, then 30 Hz in place, no second restart: {down} {down_vd}")
    away = rate_lines(h, 16, 18)
    verdict(len(away) == 1 and "60 Hz now (was 30 Hz)" in away[0] and not on_vd(h, 16, 18) and not h.all(r"^Desktop: the Virtual Desktop is at", 16, 18),
            f"rate: no device shows it: 60 Hz in place all the same, the Desktop elsewhere untouched: {away or said(h, 16, 18)}")
    back = on_vd(h, 19, 22)
    verdict(bool(back) and back[-1][3] == 60 and back[-1][2] == "2436×1600", f"rate: back on it within its grace: at 60 fps: {back}")
    own = rate_lines(h, 22, 26)
    verdict(len(own) == 1 and "30 Hz now (was 60 Hz)" in own[0], f"rate: the iPad asks 30 fps of its own: 30 Hz in place: {own or said(h, 22, 26)}")
    verdict(len([x for x in vd_lines(h, 0, 26) if x[1] == "made"]) == 1 and not [x for x in vd_lines(h, 0, 26) if x[1] == "removed"],
            f"rate: made once, never removed while it was used: {vd_lines(h, 0, 26)}")

    env = dict(ENV); env["SILL_TEST_VD_STEPS"] = "rate-refused"
    h2 = Host(out, "vdrate-refused", env, args=["--virtual-desktop"])
    try:
        b, rb = client(h2, out, "vdrate-b", 15, IPAD + ["--set=maxFPS=30@0.5", "--next-display@1", "--next-display@2",
                                                        "--set=maxFPS=60@7"], 1)
        b.join()
        h2.at(17)
    finally:
        h2.stop()
    verdict(bool(h2.all(r"^Test Virtual Desktop: its said display's steps: rate-refused \(SILL_TEST_VD_STEPS\)")),
            "rate refused: the host says its said display's steps")
    gone = [x for x in vd_lines(h2, 8, 12) if x[1] == "removed"]
    verdict(len(gone) == 1 and gone[0][2].startswith("Virtual Desktop: did not take 60 Hz in place (applySettings: answered NO, after ")
            and "removed it: the next one is made at 60 Hz." in gone[0][2] and "(TEST ONLY: none was made.)" in gone[0][2],
            f"rate refused: removed, said: {gone or said(h2, 8, 12)}")
    again = [x for x in vd_lines(h2, 8, 16) if x[1] == "made"]
    verdict(len(again) == 1 and bool(gone) and again[0][0] - gone[0][0] >= 2.9 and "1218×800 pt @2× at 60 Hz" in again[0][2],
            f"rate refused: made again at 60 Hz by the Desktop that shows its stop, the spacing kept: {again or said(h2, 8, 16)}")
    after = on_vd(h2, 11, 16)
    verdict(bool(after) and after[-1][3] == 60, f"rate refused: the Desktop on it at 60 fps: {after}")
    failed = [w for ok, w in live.verdicts if not ok]
    print(f"{len(live.verdicts) - len(failed)} of {len(live.verdicts)} verdicts held")
    return 0 if not failed else 1


if __name__ == "__main__":
    if len(sys.argv) != 2: raise SystemExit(__doc__)
    sys.exit(main(sys.argv[1]))
