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
- An iPad mini that says its 60 Hz screen: made at 60, untouched by a limit of 30 and 120. An iPhone Duo that asks 120
  joins: removed and made again at 120. It leaves: nothing for the grace's 5 s, then 60 in place.
- An iPhone Duo's 120 Hz screen, the Frame Rate at 80 (2026-12-24), which does not divide 120: the display from 120 to 80 in place, the
  Desktop at 80 fps with one restart; the limit 60: 60 in place, the Desktop at 60; 80 again: 80 in place, for it was made at 120. (The software
  encoder let run at 120, SILL_TEST_SOFTWARE_ENCODER=120; only the rates asked for are read, not the frames a second.)
- Made at 80 (Noah, 2026-12-27: "lower the virtual desktop to 90 Hertz and send all the frames"): the Duo's Low Power Mode on and off, and away and
  home (it asks 60, then 120): 60 Hz and 80 in place, the Desktop at the same, the main display never shown. The limit 120, over the rate it was made at: made again.
- Two devices (Noah, 2026-12-27: "render at 120 and only set 90 to 90 and send the full 120 to 120"): the Duo at 120, then an iPad set to 80 that steps
  onto it last: the display and the stream stay at 120. The Duo gone: nothing for the grace, then 80 in place and 80 fps. The Duo back: 120 in place.
  The log says whether this encoder makes frames that can be left out for the iPad (the software one does not: it gets every frame).
- The same as Low Power Mode's where the apps on it stay at the rate it was made at (SILL_TEST_VD_STEPS=apps-keep): the first Low Power Mode has it made again, at 60, said why,
  and the next change is made that way at once, never tried in place again.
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
    m = re.search(r"in place in (\d+) ms: 1218×800 pt @2×; the apps on it are told 75 Hz\.$", down[0]) if len(down) == 1 else None
    verdict(m is not None and "75 Hz now (was 100 Hz)" in down[0] and 250 <= int(m.group(1)) <= 900, f"external: 75: lower, in place, the same display: {down or said(h2, 8, 12)}")
    gone = [x for x in vd_lines(h2, 12, 16) if x[1] == "removed"]
    verdict(len(gone) == 1 and not rate_lines(h2, 12, 21) and gone[0][2].startswith("Virtual Desktop: 120 Hz from now on (it was made at 100 Hz, which its apps would keep drawing at); "
            "removed it: the next one is made at 120 Hz.") and "(TEST ONLY: none was made.)" in gone[0][2],
            f"external: 120: higher than it was made at, never in place: removed, said: {gone or said(h2, 12, 16)}")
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
        e, re_ = client(h4, out, "vdrate-e", 9, ["none", "--no-select", "--fps=120", "--panel=935x567", "--room=935x567",
                                                 "--screen=2007x2853@3:phone:120Hz", "--device=iPhone Duo"], 8)
        d.join(); e.join()
        h4.at(29)
    finally:
        h4.stop()
    made = [x for x in vd_lines(h4, 2, 7.9) if x[1] == "made"]
    verdict(len(made) == 1 and "1218×800 pt @2× at 60 Hz" in made[0][2], f"screens: an iPad mini's 60 Hz screen: made at 60: {made or said(h4, 2, 7)}")
    verdict(not touched(h4, 0, 7.9), f"screens: the limit 30, then 120: the display never touched: {touched(h4, 0, 7.9)}")
    gone = [x for x in vd_lines(h4, 8, 12) if x[1] == "removed"]
    verdict(len(gone) == 1 and gone[0][2].startswith("Virtual Desktop: 120 Hz from now on (it was made at 60 Hz, which its apps would keep drawing at); "),
            f"screens: an iPhone that asks 120 joins: removed, said: {gone or said(h4, 8, 12)}")
    again = [x for x in vd_lines(h4, 8, 17) if x[1] == "made"]
    verdict(len(again) == 1 and bool(gone) and again[0][0] - gone[0][0] >= 2.9 and " at 120 Hz" in again[0][2],
            f"screens: made again at 120 Hz, the spacing kept: {again or said(h4, 8, 17)}")
    early = touched(h4, 13, 21); down = rate_lines(h4, 21, 25)
    verdict(not early, f"screens: the iPhone gone: nothing within the wait: {early}")
    verdict(len(down) == 1 and "60 Hz now (was 120 Hz)" in down[0], f"screens: then 60 Hz in place: {down or said(h4, 21, 27)}")

    h5 = Host(out, "vdrate-80", {**ENV, "SILL_TEST_SOFTWARE_ENCODER": "120"}, args=["--virtual-desktop"])
    try:
        # On it at 2 and 3; the limit 80 at 8, 60 at 13, 80 again at 21; gone at 27.
        f, rf = client(h5, out, "vdrate-f", 26, ["desktop", "--fps=120", "--panel=935x567", "--room=935x567", "--screen=2007x2853@3:phone:120Hz",
                                                 "--device=iPhone Duo", "--next-display@1", "--next-display@2", "--set=maxFPS=80@7",
                                                 "--set=maxFPS=60@12", "--set=maxFPS=80@20"], 1)
        f.join()
        h5.at(28)
    finally:
        h5.stop()
    made = [x for x in vd_lines(h5, 2, 7.9) if x[1] == "made"]
    verdict(len(made) == 1 and " at 120 Hz" in made[0][2], f"80: made at 120 for a 120 Hz screen, the limit at 120: {made or said(h5, 2, 7)}")
    down = rate_lines(h5, 8, 13)
    verdict(len(down) == 1 and "80 Hz now (was 120 Hz)" in down[0], f"80: the limit 80: 80 Hz in place: {down or said(h5, 8, 13)}")
    got = on_vd(h5, 8, 13)
    verdict(len(got) == 1 and got[0][3] == 80, f"80: …the Desktop restarted once, at 80 fps: {got}")
    up = rate_lines(h5, 13, 21)
    verdict(len(up) == 1 and "60 Hz now (was 80 Hz)" in up[0] and up[0].endswith("; the apps on it are told 60 Hz."),
            f"80: the limit 60: 60 in place: {up or said(h5, 13, 21)}")
    changed = [x for x in vd_lines(h5, 8, 27) if x[1] in ("removed", "made")]
    verdict(not changed, f"80: …the display never removed: {changed}")
    slow = on_vd(h5, 13, 21)
    verdict(bool(slow) and slow[-1][3] == 60, f"80: …the Desktop on it at 60 fps: {slow}")
    down, got = rate_lines(h5, 21, 27), on_vd(h5, 21, 27)
    verdict(len(down) == 1 and "80 Hz now (was 60 Hz)" in down[0] and bool(got) and got[-1][3] == 80, f"80: 80 again: in place, 80 fps: {down} {got}")

    phone = ["desktop", "--fps=120", "--panel=935x567", "--room=935x567", "--screen=2007x2853@3:phone:120Hz", "--device=iPhone Duo"]
    h6 = Host(out, "vdrate-lowpower", {**ENV, "SILL_TEST_SOFTWARE_ENCODER": "120"}, args=["--virtual-desktop"])
    try:
        # The Duo's limit 80 at 1.3, on it at 2.5 and 3.5; it asks 60 at 8 and 120 at 12; the limit 120 at 26; gone at 33.
        g, rg = client(h6, out, "vdrate-g", 32, phone + ["--set=maxFPS=80@0.3", "--next-display@1.5", "--next-display@2.5", "--fps-after=60@7", "--fps-after=120@11", "--set=maxFPS=120@25"], 1)
        g.join()
        h6.at(34)
    finally:
        h6.stop()
    made = [x for x in vd_lines(h6, 2, 7.9) if x[1] == "made"]
    verdict(len(made) == 1 and " at 80 Hz" in made[0][2], f"low power: the limit 80: made at 80: {made or said(h6, 2, 7)}")
    down, got = rate_lines(h6, 8, 12), on_vd(h6, 8, 12)
    verdict(len(down) == 1 and "60 Hz now (was 80 Hz)" in down[0] and down[0].endswith("; the apps on it are told 60 Hz."), f"low power: on: 60 Hz in place: {down or said(h6, 8, 12)}")
    verdict(len(got) == 1 and got[0][3] == 60, f"low power: …the Desktop restarted once, at 60 fps: {got}")
    up, got = rate_lines(h6, 12, 20), on_vd(h6, 12, 20)
    verdict(len(up) == 1 and "80 Hz now (was 60 Hz)" in up[0] and up[0].endswith("; the apps on it are told 80 Hz."), f"low power: off: 80 Hz in place: {up or said(h6, 12, 20)}")
    verdict(len(got) == 1 and got[0][3] == 80, f"low power: …the Desktop restarted once, at 80 fps: {got}")
    shown = [x for x in streams(h6, 4, 25.9) if x[1] != "Virtual Desktop"]
    verdict(not shown and not [x for x in vd_lines(h6, 4, 25.9) if x[1] in ("removed", "made")], f"low power: the Mac's own screens never shown, the display never removed: {shown}")
    gone = [x for x in vd_lines(h6, 26, 30) if x[1] == "removed"]
    again = [x for x in vd_lines(h6, 26, 33) if x[1] == "made"]
    verdict(len(gone) == 1 and gone[0][2].startswith("Virtual Desktop: 120 Hz from now on (it was made at 80 Hz, which its apps would keep drawing at); ")
            and len(again) == 1 and " at 120 Hz" in again[0][2], f"low power: the limit 120, over the rate it was made at: made again: {gone} {again}")

    h7 = Host(out, "vdrate-two", {**ENV, "SILL_TEST_SOFTWARE_ENCODER": "120"}, args=["--virtual-desktop"])
    try:
        # The Duo on it at 2.5 and 3.5, gone at 15; the iPad (120 Hz, set to 80) from 6 steps once round the three stops, on it at 9, gone at 33; the Duo
        # again from 26 to 31, only watching.
        i, ri = client(h7, out, "vdrate-i", 14, phone + ["--next-display@1.5", "--next-display@2.5"], 1)
        j, rj = client(h7, out, "vdrate-j", 27, ["desktop", "--fps=80", "--panel=1210x834", "--room=1210x834", "--screen=1668x2420@2:120Hz", "--device=iPad Pro",
                                                 "--next-display@1", "--next-display@2", "--next-display@3"], 6)
        k, rk = client(h7, out, "vdrate-k2", 5, ["none", "--no-select"] + phone[1:], 26)
        i.join(); j.join(); k.join()
        h7.at(34)
    finally:
        h7.stop()
    made = [x for x in vd_lines(h7, 2, 14.9) if x[1] == "made"]
    verdict(len(made) == 1 and " at 120 Hz" in made[0][2], f"two: the Duo at 120: made at 120: {made or said(h7, 2, 9)}")
    verdict(not touched(h7, 5, 19.5), f"two: the iPad at 80 steps onto it last, and the Duo gone within the wait: the display stays at 120: {touched(h7, 5, 19.5)}")
    got = on_vd(h7, 9, 19.5)
    verdict(all(x[3] == 120 for x in got), f"two: ...the stream at 120 all the while: {got}")
    said_layers = h7.all(r"^Encoder: devices at different frame rates: this encoder makes no frames that can be left out \(-\d+, -\d+\)", 5, 15)
    verdict(len(said_layers) == 1, f"two: the software encoder makes no frames that can be left out, said once: {said_layers}")
    down, got = rate_lines(h7, 19.5, 25.9), on_vd(h7, 19.5, 25.9)
    verdict(len(down) == 1 and "80 Hz now (was 120 Hz)" in down[0], f"two: the iPad alone after the wait: 80 Hz in place: {down or said(h7, 19.5, 25.9)}")
    verdict(len(got) == 1 and got[0][3] == 80, f"two: ...the Desktop restarted once, at 80 fps: {got}")
    up, got = rate_lines(h7, 26, 31), on_vd(h7, 26, 31)
    verdict(len(up) == 1 and "120 Hz now (was 80 Hz)" in up[0] and bool(got) and got[-1][3] == 120, f"two: the Duo back: 120 in place, 120 fps: {up or said(h7, 26, 31)} {got}")
    verdict(not [x for x in vd_lines(h7, 5, 31) if x[1] in ("removed", "made")], "two: the display never removed")

    h8 = Host(out, "vdrate-keep", {**ENV, "SILL_TEST_SOFTWARE_ENCODER": "120", "SILL_TEST_VD_STEPS": "apps-keep"}, args=["--virtual-desktop"])
    try:
        # The limit 80 at 1.3, on it at 2.5 and 3.5; 60 asked at 8, 120 at 15; gone at 23.
        k, rk = client(h8, out, "vdrate-k", 22, phone + ["--set=maxFPS=80@0.3", "--next-display@1.5", "--next-display@2.5", "--fps-after=60@7", "--fps-after=120@14"], 1)
        k.join()
        h8.at(24)
    finally:
        h8.stop()
    gone = [x for x in vd_lines(h8, 8, 11) if x[1] == "removed"]
    again = [x for x in vd_lines(h8, 8, 14.9) if x[1] == "made"]
    verdict(len(gone) == 1 and gone[0][2].startswith("Virtual Desktop: did not take 60 Hz in place (the apps open on it would go on drawing at 80 Hz, after ")
            and "removed it: the next one is made at 60 Hz." in gone[0][2], f"apps keep: 80 on 60 Hz would be uneven: removed, said why: {gone or said(h8, 8, 11)}")
    verdict(len(again) == 1 and " at 60 Hz" in again[0][2], f"apps keep: …made again at 60: {again or said(h8, 8, 15)}")
    gone = [x for x in vd_lines(h8, 15, 18) if x[1] == "removed"]
    again = [x for x in vd_lines(h8, 15, 23) if x[1] == "made"]
    verdict(len(gone) == 1 and "80 Hz from now on (it was made at 60 Hz" in gone[0][2] and len(again) == 1 and " at 80 Hz" in again[0][2] and not rate_lines(h8, 8, 23),
            f"apps keep: 80 again: made again at once, no more tried in place: {gone} {again}")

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
