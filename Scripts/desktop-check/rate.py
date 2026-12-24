#!/usr/bin/env python3
"""TEST ONLY: the Virtual Desktop's own refresh rate (Noah, 2026-12-22: an app on a display made at 30 Hz and raised to 120
goes on drawing at 30): the fastest connected device's screen's own (Noah, 2026-12-23), 120 Hz for a device that does not say
it, whatever the devices ask and the Frame Rate limit says, lowered in place, made again to be higher. Loopback test hosts (the software encoder, which streams 60 at most, no router, no screen), SILL_TEST_DISPLAYS' two
stops and the Virtual Desktop only said (SILL_TEST_VIRTUAL_DESKTOP, its grace SILL_TEST_VD_GRACE=5 s); nothing made, moved or
captured.

- An iPad mini asking 30 fps (its viewport) steps onto the Virtual Desktop: said at 1218×800 at 120 Hz, the Desktop on it at
  30 fps. It asks 60: the Desktop restarted once at 60 fps, the display untouched. It asks 120: nothing (the software encoder
  streams 60 at most). Its Frame Rate limit 60, then 120 while no device shows it, back within the grace, 30 asked again: the
  display never changes, is never removed, and only the Desktop starts again, at 30.
- An iPad on an external screen of 100 Hz, which does not divide 120: made at 100. That screen at 75: 75 Hz in place (about
  320 ms, the said display as the probes measured one). Back on its own, 120: never raised in place: removed, said, and the
  Desktop that still shows its stop makes it again at 120 Hz once the spacing's 3 s allow.
- An iPad mini that says its 60 Hz screen: made at 60, untouched by a limit of 30 and 120. An iPhone Duo in Low Power Mode, asking 60
  and saying its 120 Hz screen, joins: removed and made again at 120. It leaves: nothing for the grace's 5 s, then 60 in place.
- An iPhone Duo's 120 Hz screen, the Frame Rate at 90 (2026-12-24), which does not divide 120: the display from 120 to 90 in place, the
  Desktop at 90 fps with one restart; the limit 60: made again at 120, the Desktop at 60; 90 again: 90 in place. (The software
  encoder let run at 120, SILL_TEST_SOFTWARE_ENCODER=120; only the rates asked for are read, not the frames a second.)
- A host whose said display refuses a rate (SILL_TEST_VD_STEPS=rate-refused): 100 to 75 the same way, made again at 75.

Its hosts have --virtual-desktop-only-while-shown (a higher rate that waits for a device to show it is stays.py's).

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


def touched(h, after, before):
    """Every line of a change of the display's rate, or of its going."""
    return [l for _, l in h.all(r"^Virtual Desktop: (\d+ Hz (now|from now)|did not take)", after, before)] \
        + [x for x in vd_lines(h, after, before) if x[1] == "removed"]


def main(out):
    os.makedirs(out, exist_ok=True)
    h = Host(out, "vdrate", ENV, args=["--virtual-desktop", "--virtual-desktop-only-while-shown"])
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
    verdict(len(made) == 1 and made[0][1] == "made" and "1218×800 pt @2× at 120 Hz" in made[0][2],
            f"rate: made (said) at 120 Hz for an iPad that asks 30: {made or said(h, 2, 7)}")
    first = on_vd(h, 2, 8)
    verdict(bool(first) and first[-1][3] == 30, f"rate: the Desktop on it at 30 fps: {first}")
    up_vd = on_vd(h, 8, 12)
    verdict(len(up_vd) == 1 and up_vd[0][3] == 60 and up_vd[0][2] == "1218×800", f"rate: it asks 60: the Desktop restarted once, at 60 fps: {up_vd}")
    verdict(not on_vd(h, 12, 16), f"rate: it asks 120, and the limit 60 (60 at most here): the Desktop not restarted: {on_vd(h, 12, 16)}")
    verdict(bool(h.all(r"^Settings from iPad mini: frame rate limit 120 → 60 fps", 14, 16)), f"rate: the limit was taken: {said(h, 14, 16)}")
    back = on_vd(h, 20, 23)
    verdict(bool(back) and back[-1][3] == 60 and back[-1][2] == "1218×800", f"rate: back on it within its grace, the same display: {back}")
    low_vd = on_vd(h, 23, 27)
    verdict(len(low_vd) == 1 and low_vd[0][3] == 30, f"rate: it asks 30: one restart at 30 fps: {low_vd}")
    verdict(not touched(h, 0, 27) and len([x for x in vd_lines(h, 0, 27) if x[1] == "made"]) == 1,
            f"rate: the display made once and its rate never touched by any of it: {touched(h, 0, 27)}")

    external = ["desktop", "--fps=100", "--panel=1133x744", "--room=1133x744", "--device=iPad mini"]
    h2 = Host(out, "vdrate-external", ENV, args=["--virtual-desktop", "--virtual-desktop-only-while-shown"])
    try:
        # On it at 2 and 3; 75 at 8; 120 at 12; gone at 21.
        b, rb = client(h2, out, "vdrate-b", 20, external + ["--next-display@1", "--next-display@2", "--fps-after=75@7", "--fps-after=120@11"], 1)
        b.join()
        h2.at(22)
    finally:
        h2.stop()
    made = [x for x in vd_lines(h2, 2, 7) if x[1] == "made"]
    verdict(len(made) == 1 and "1218×800 pt @2× at 100 Hz" in made[0][2], f"external: a screen of 100 Hz: made at 100, which its frames divide: {made or said(h2, 2, 7)}")
    down = rate_lines(h2, 8, 12)
    m = re.search(r"in place in (\d+) ms: 1218×800 pt @2×\.$", down[0]) if len(down) == 1 else None
    verdict(m is not None and "75 Hz now (was 100 Hz)" in down[0] and 250 <= int(m.group(1)) <= 900, f"external: 75: lower, in place, the same display: {down or said(h2, 8, 12)}")
    gone = [x for x in vd_lines(h2, 12, 16) if x[1] == "removed"]
    verdict(len(gone) == 1 and not rate_lines(h2, 12, 21) and gone[0][2].startswith("Virtual Desktop: 120 Hz from now on (it is at 75 Hz, which its apps would keep drawing at); "
            "removed it: the next one is made at 120 Hz.") and "(TEST ONLY: none was made.)" in gone[0][2],
            f"external: 120: higher, never in place: removed, said: {gone or said(h2, 12, 16)}")
    again = [x for x in vd_lines(h2, 12, 21) if x[1] == "made"]
    verdict(len(again) == 1 and bool(gone) and again[0][0] - gone[0][0] >= 2.9 and "1218×800 pt @2× at 120 Hz" in again[0][2],
            f"external: made again at 120 Hz by the Desktop that shows its stop, the spacing kept: {again or said(h2, 12, 21)}")
    after = on_vd(h2, 15, 21)
    verdict(bool(after) and after[-1][3] == 60, f"external: the Desktop on it again: {after}")

    h4 = Host(out, "vdrate-screens", ENV, args=["--virtual-desktop", "--virtual-desktop-only-while-shown"])
    try:
        # The iPad on it at 2 and 3; the limit 30 at 6, 120 at 7; the iPhone from 8 to 17 (it only watches); gone at 28.
        d, rd = client(h4, out, "vdrate-d", 27, ["desktop", "--fps=60", "--panel=1133x744", "--room=1133x744", "--screen=1488x2266@2:60Hz",
                                                 "--device=iPad mini", "--next-display@1", "--next-display@2", "--set=maxFPS=30@5",
                                                 "--set=maxFPS=120@6"], 1)
        e, re_ = client(h4, out, "vdrate-e", 9, ["none", "--no-select", "--fps=60", "--panel=935x567", "--room=935x567",
                                                 "--screen=2007x2853@3:phone:120Hz", "--device=iPhone Duo"], 8)
        d.join(); e.join()
        h4.at(29)
    finally:
        h4.stop()
    made = [x for x in vd_lines(h4, 2, 7.9) if x[1] == "made"]
    verdict(len(made) == 1 and "1218×800 pt @2× at 60 Hz" in made[0][2], f"screens: an iPad mini's 60 Hz screen: made at 60: {made or said(h4, 2, 7)}")
    verdict(not touched(h4, 0, 7.9), f"screens: the limit 30, then 120: the display never touched: {touched(h4, 0, 7.9)}")
    gone = [x for x in vd_lines(h4, 8, 12) if x[1] == "removed"]
    verdict(len(gone) == 1 and gone[0][2].startswith("Virtual Desktop: 120 Hz from now on (it is at 60 Hz, which its apps would keep drawing at); "),
            f"screens: a 120 Hz iPhone in Low Power Mode joins: removed, said: {gone or said(h4, 8, 12)}")
    again = [x for x in vd_lines(h4, 8, 17) if x[1] == "made"]
    verdict(len(again) == 1 and bool(gone) and again[0][0] - gone[0][0] >= 2.9 and " at 120 Hz" in again[0][2],
            f"screens: made again at 120 Hz, the spacing kept: {again or said(h4, 8, 17)}")
    early = touched(h4, 13, 21); down = rate_lines(h4, 21, 25)
    verdict(not early, f"screens: the iPhone gone: nothing within the wait: {early}")
    verdict(len(down) == 1 and "60 Hz now (was 120 Hz)" in down[0], f"screens: then 60 Hz in place: {down or said(h4, 21, 27)}")

    h5 = Host(out, "vdrate-90", {**ENV, "SILL_TEST_SOFTWARE_ENCODER": "120"}, args=["--virtual-desktop"])
    try:
        # On it at 2 and 3; the limit 90 at 8, 60 at 13, 90 again at 21; gone at 27.
        f, rf = client(h5, out, "vdrate-f", 26, ["desktop", "--fps=120", "--panel=935x567", "--room=935x567", "--screen=2007x2853@3:phone:120Hz",
                                                 "--device=iPhone Duo", "--next-display@1", "--next-display@2", "--set=maxFPS=90@7",
                                                 "--set=maxFPS=60@12", "--set=maxFPS=90@20"], 1)
        f.join()
        h5.at(28)
    finally:
        h5.stop()
    made = [x for x in vd_lines(h5, 2, 7.9) if x[1] == "made"]
    verdict(len(made) == 1 and " at 120 Hz" in made[0][2], f"90: made at 120 for a 120 Hz screen, the limit at 120: {made or said(h5, 2, 7)}")
    down = rate_lines(h5, 8, 13)
    verdict(len(down) == 1 and "90 Hz now (was 120 Hz)" in down[0], f"90: the limit 90: 90 Hz in place: {down or said(h5, 8, 13)}")
    got = on_vd(h5, 8, 13)
    verdict(len(got) == 1 and got[0][3] == 90, f"90: …the Desktop restarted once, at 90 fps: {got}")
    gone = [x for x in vd_lines(h5, 13, 17) if x[1] == "removed"]
    verdict(len(gone) == 1 and gone[0][2].startswith("Virtual Desktop: 120 Hz from now on (it is at 90 Hz, which its apps would keep drawing at); "),
            f"90: the limit 60, every second refresh of 120: removed, said: {gone or said(h5, 13, 17)}")
    again = [x for x in vd_lines(h5, 13, 21) if x[1] == "made"]
    verdict(len(again) == 1 and " at 120 Hz" in again[0][2], f"90: …made again at 120: {again or said(h5, 13, 21)}")
    slow = on_vd(h5, 13, 21)
    verdict(bool(slow) and slow[-1][3] == 60, f"90: …the Desktop on it at 60 fps: {slow}")
    down, got = rate_lines(h5, 21, 27), on_vd(h5, 21, 27)
    verdict(len(down) == 1 and "90 Hz now (was 120 Hz)" in down[0] and bool(got) and got[-1][3] == 90, f"90: 90 again: in place, 90 fps: {down} {got}")

    env = dict(ENV); env["SILL_TEST_VD_STEPS"] = "rate-refused"
    h3 = Host(out, "vdrate-refused", env, args=["--virtual-desktop", "--virtual-desktop-only-while-shown"])
    try:
        c, rc = client(h3, out, "vdrate-c", 15, external + ["--next-display@1", "--next-display@2", "--fps-after=75@7"], 1)
        c.join()
        h3.at(17)
    finally:
        h3.stop()
    verdict(bool(h3.all(r"^Test Virtual Desktop: its said display's steps: rate-refused \(SILL_TEST_VD_STEPS\)")),
            "rate refused: the host says its said display's steps")
    gone = [x for x in vd_lines(h3, 8, 12) if x[1] == "removed"]
    verdict(len(gone) == 1 and gone[0][2].startswith("Virtual Desktop: did not take 75 Hz in place (applySettings: answered NO, after ")
            and "removed it: the next one is made at 75 Hz." in gone[0][2] and "(TEST ONLY: none was made.)" in gone[0][2],
            f"rate refused: removed, said: {gone or said(h3, 8, 12)}")
    again = [x for x in vd_lines(h3, 8, 16) if x[1] == "made"]
    verdict(len(again) == 1 and bool(gone) and again[0][0] - gone[0][0] >= 2.9 and "1218×800 pt @2× at 75 Hz" in again[0][2],
            f"rate refused: made again at 75 Hz, the spacing kept: {again or said(h3, 8, 16)}")
    failed = [w for ok, w in live.verdicts if not ok]
    print(f"{len(live.verdicts) - len(failed)} of {len(live.verdicts)} verdicts held")
    return 0 if not failed else 1


if __name__ == "__main__":
    if len(sys.argv) != 2: raise SystemExit(__doc__)
    sys.exit(main(sys.argv[1]))
