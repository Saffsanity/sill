#!/usr/bin/env python3
"""TEST ONLY: the Virtual Desktop keeps no rate it was made with (Noah, 2026-12-20: made at 30 fps, it stayed at 30 once he
chose 120, until it was removed and made again). Loopback test hosts (the software encoder, which streams 60 at most, no
router, no screen), SILL_TEST_DISPLAYS' two stops and the Virtual Desktop only said (SILL_TEST_VIRTUAL_DESKTOP, its grace
SILL_TEST_VD_GRACE=5 s); nothing made, moved or captured.

- An iPad mini asking 30 fps (its viewport; a device's Frame Rate limit is 60 or 120) steps onto the Virtual Desktop: said
  at 1218×800 at 30 Hz, the Desktop on it at 30 fps. It asks 60: 60 Hz in place (about 320 ms, the said display as the
  probes measured one), the Desktop restarted once at 60 fps, nothing made or removed. It asks 120: 120 Hz in place, the
  Desktop not restarted (the software encoder streams 60 at most). Its Frame Rate limit 60 (kind 17): 60 Hz in place.
  Stepped away, the limit 120 while no device shows it: 120 Hz in place, the Desktop on the main display untouched by it;
  stepped back within the grace: the same display. It asks 30 again: 30 Hz in place, one restart at 30 fps.
- A host whose said display refuses a rate (SILL_TEST_VD_STEPS=rate-refused): the iPad asking 60 removes it, said, and
  the Desktop that still shows its stop makes it again at 60 Hz once the spacing's 3 s allow, at 60 fps.

    Scripts/desktop-check/rate.py OUT

Needs .build/release/SillHost. Exits 1 when a verdict fails."""
import importlib.util, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("desktop_live", os.path.join(HERE, "live.py"))
live = importlib.util.module_from_spec(_spec); _spec.loader.exec_module(live)
Host, client, verdict, streams, vd_lines, said = live.Host, live.client, live.verdict, live.streams, live.vd_lines, live.said

ENV = {"SILL_TEST_DISPLAYS": live.VD_STOPS, "SILL_TEST_VIRTUAL_DESKTOP": "1", "SILL_TEST_VD_GRACE": "5"}
IPAD = ["desktop", "--fps=30", "--panel=1133x744", "--room=1133x744", "--device=iPad mini"]


def on_vd(h, after, before):
    return [x for x in streams(h, after, before) if x[1] == "Virtual Desktop"]


def rate_lines(h, after, before):
    return [l for _, l in h.all(r"^Virtual Desktop: \d+ Hz now \(was \d+ Hz\), in place in \d+ ms", after, before)]


def main(out):
    os.makedirs(out, exist_ok=True)
    h = Host(out, "vdrate", ENV, args=["--virtual-desktop"])
    try:
        # The iPad from 1 s, asking 30 fps: onto the Virtual Desktop at 2 and 3 (two steps); 60 fps at 8, 120 at 12; the
        # limit 60 at 14; away at 16 (the main display), the limit 120 at 17; back at 19 and 20 (within the 5 s grace); 30
        # fps at 23; gone at 27.
        a, ra = client(h, out, "vdrate-a", 26, IPAD + ["--next-display@1", "--next-display@2", "--fps-after=60@7",
                                                       "--fps-after=120@11", "--set=maxFPS=60@13", "--next-display@15",
                                                       "--set=maxFPS=120@16", "--next-display@18", "--next-display@19",
                                                       "--fps-after=30@22"], 1)
        a.join()
        h.at(28)
    finally:
        h.stop()
    made = vd_lines(h, 2, 7)
    verdict(len(made) == 1 and made[0][1] == "made" and "1218×800 pt @2× at 30 Hz" in made[0][2],
            f"rate: made (said) at the iPad's 30 Hz: {made or said(h, 2, 7)}")
    first = on_vd(h, 2, 8)
    verdict(bool(first) and first[-1][3] == 30, f"rate: the Desktop on it at 30 fps: {first}")
    up = rate_lines(h, 8, 12)
    m = re.search(r"in place in (\d+) ms: 1218×800 pt @2×\.$", up[0]) if len(up) == 1 else None
    verdict(m is not None and "60 Hz now (was 30 Hz)" in up[0] and 250 <= int(m.group(1)) <= 900,
            f"rate: it asks 60: 60 Hz in place, the same display: {up or said(h, 8, 12)}")
    restart = h.all(r"^Desktop: the Virtual Desktop is at 60 Hz now; restarting at 60 fps \(was 30\)\.$", 8, 12)
    up_vd = on_vd(h, 8, 12)
    verdict(len(restart) == 1 and len(up_vd) == 1 and up_vd[0][3] == 60 and up_vd[0][2] == "1218×800",
            f"rate: the Desktop restarted once, at 60 fps, its size the same: {restart} {up_vd}")
    high = rate_lines(h, 12, 14)
    verdict(len(high) == 1 and "120 Hz now (was 60 Hz)" in high[0] and not on_vd(h, 12, 14),
            f"rate: it asks 120: 120 Hz in place, the Desktop (60 at most here) not restarted: {high or said(h, 12, 14)} {on_vd(h, 12, 14)}")
    limit = rate_lines(h, 14, 16)
    verdict(len(limit) == 1 and "60 Hz now (was 120 Hz)" in limit[0] and h.all(r"^Settings from iPad mini: frame rate limit 120 → 60 fps", 14, 16),
            f"rate: the limit 60 from the device: 60 Hz in place: {limit or said(h, 14, 16)}")
    away = rate_lines(h, 17, 19)
    verdict(len(away) == 1 and "120 Hz now (was 60 Hz)" in away[0] and not on_vd(h, 16, 19) and not h.all(r"^Desktop: the Virtual Desktop is at", 16, 19),
            f"rate: no device shows it: 120 Hz in place all the same, the Desktop elsewhere untouched: {away or said(h, 16, 19)}")
    back = on_vd(h, 20, 23)
    verdict(bool(back) and back[-1][3] == 60 and back[-1][2] == "1218×800", f"rate: back on it within its grace, the same display: {back}")
    own = rate_lines(h, 23, 27)
    low_vd = on_vd(h, 23, 27)
    verdict(len(own) == 1 and "30 Hz now (was 120 Hz)" in own[0] and len(low_vd) == 1 and low_vd[0][3] == 30,
            f"rate: it asks 30: 30 Hz in place, one restart at 30 fps: {own or said(h, 23, 27)} {low_vd}")
    verdict(len([x for x in vd_lines(h, 0, 27) if x[1] == "made"]) == 1 and not [x for x in vd_lines(h, 0, 27) if x[1] == "removed"],
            f"rate: made once, never removed while it was used: {vd_lines(h, 0, 27)}")

    env = dict(ENV); env["SILL_TEST_VD_STEPS"] = "rate-refused"
    h2 = Host(out, "vdrate-refused", env, args=["--virtual-desktop"])
    try:
        b, rb = client(h2, out, "vdrate-b", 15, IPAD + ["--next-display@1", "--next-display@2", "--fps-after=60@7"], 1)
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
