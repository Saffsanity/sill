#!/usr/bin/env python3
"""TEST ONLY: Full Screen from a device goes to the display it is shown (Noah, 2026-12-24; Sources/SillHost/
FullScreenWhere.swift, kind 15) on one loopback test host, nothing moved, made full screen or activated. A synthetic CLI
host (the software encoder, no router, no screen) with SILL_TEST_DISPLAYS' two stops (Built-in Retina Display, DELL
U2723QE), the Virtual Desktop only said (its grace 3 s) and test apps only said (SILL_TEST_VD_APPS), each on the built-in:
Mail; Keynote, whose window refuses to move; Numbers, in full screen; Alert, without full screen; Pages, which says yes to
it and never goes, as under a sheet.

- The main display shown: Mail in full screen where it is, and out again.
- Stepped to the DELL: Keynote is refused and left; Numbers leaves full screen where it is, on the built-in, and asked
  again goes to the DELL and into full screen there; Alert is refused, never moved; Pages goes back where it was, refused.
- Stepped onto the Virtual Desktop, as Noah's iPhone Duo was: Mail goes there and into full screen; out of it, it stays
  there; in again where it is. One stream per stop throughout: the Desktop never gives way to a window.
- The device leaves: the Virtual Desktop goes after its grace, Mail out of full screen and back where it was.

    Scripts/desktop-check/fullscreen.py OUT

Needs .build/release/SillHost. Exits 1 when a verdict fails (~35 s)."""
import importlib.util, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("desktop_live", os.path.join(HERE, "live.py"))
live = importlib.util.module_from_spec(_spec); _spec.loader.exec_module(live)
Host, client, verdict, streams = live.Host, live.client, live.verdict, live.streams

APPS = ("Mail:open:1300x800@40,60;Keynote:open:1280x800@100,100:refuses;Numbers:open:1512x982@0,0:full;"
        "Alert:open:400x300@50,50:nofull;Pages:open:900x700@60,60:stays")
MAIL, KEYNOTE, NUMBERS, ALERT, PAGES = range(9001, 9006)
ENV = {"SILL_TEST_DISPLAYS": live.VD_STOPS, "SILL_TEST_VIRTUAL_DESKTOP": "1", "SILL_TEST_VD_GRACE": "3", "SILL_TEST_VD_APPS": APPS}
IPAD = ["--fps=60", "--panel=1133x744", "--room=1133x744"]
SAID = r" \(TEST ONLY: said; nothing moved or made full screen\.\)$"


def full(window, t):
    return f'--raw15={{"id":{window},"action":"fullScreen"}}@{t:g}'


def main(out):
    os.makedirs(out, exist_ok=True)
    h = Host(out, "fullscreen", ENV, args=["--virtual-desktop"])
    c = 1.0   # the device starts 1 s after the host: its times below are the host's less this
    try:
        a, ra = client(h, out, "fullscreen-a", 20, ["desktop", *IPAD, "--device=iPad mini", "--desktop-pick",
                                                    full(MAIL, 1.5), full(MAIL, 2.5), "--next-display@3.5",
                                                    full(KEYNOTE, 5), full(NUMBERS, 6), full(ALERT, 7), full(PAGES, 8), full(NUMBERS, 9),
                                                    "--next-display@11", full(MAIL, 14), full(MAIL, 15), full(MAIL, 16)], c)
        a.join()
        h.at(c + 29)
    finally:
        h.stop()
    # The device's times count from when it connected. On a busy Mac that is later than it was started (1.14 s later in a run of
    # 2026-12-24 beside another heavy job, and every verdict below looked a second too early): the host says when.
    came = h.all(r"^Client connected", c - 0.5, c + 10)
    if came: c = came[0][0] - 0.2   # a fifth of a second of room before each time, four fifths after

    def one(pattern, at, what, window=None, came="done"):
        got = h.all(pattern, c + at, c + at + 1)
        verdict(len(got) == 1, f"{what}: {got or [l for _, l in h.all(r'^(Full screen|Window|Desktop|Virtual Desktop)', c + at - 0.5, c + at + 1.5)][:4]}")
        if window: verdict(len(h.all(rf"^Window {window} fullScreen: {came}$", c + at, c + at + 1)) == 1, f"{what}: the command says {came}")

    one(r"^Full screen: Mail's window in full screen where it is, at \(40,60,1300×800\)\." + SAID, 1.5, "Mail, on the main display shown: in full screen there", MAIL)
    one(r"^Full screen: Mail's window out of full screen where it is" + r".*" + SAID, 2.5, "and out again", MAIL)
    one(r"^Full screen: Keynote's window stays where it was, not in full screen on DELL U2723QE for iPad mini \(Accessibility did not move it there\)\." + SAID, 5,
        "Keynote refuses to move", KEYNOTE, "refused")
    one(r"^Full screen: Numbers's window out of full screen where it is, at \(0,0,1512×982\)\." + SAID, 6, "Exit Full Screen, on another display", NUMBERS)
    one(r"^Full screen: Alert's window stays where it was, .*\(its app has no full screen for it\)\." + SAID, 7, "Alert has none", ALERT, "refused")
    one(r"^Full screen: Pages's window stays where it was, .*\(it did not go into full screen\)\." + SAID, 8, "Pages does not go: undone", PAGES, "refused")
    one(r"^Full screen: Numbers's window, moved from \(0,0,1512×982\) to DELL U2723QE for iPad mini, is in full screen there\." + SAID, 9,
        "Numbers to the DELL shown", NUMBERS)
    one(r"^Full screen: Mail's window, moved from \(40,60,1300×800\) to the Virtual Desktop for iPad mini, is in full screen there\." + SAID, 14,
        "Mail to the Virtual Desktop shown", MAIL)
    one(r"^Full screen: Mail's window out of full screen where it is, at \(4\d\d\d," + r".*" + SAID, 15, "Exit Full Screen: it stays on the Virtual Desktop", MAIL)
    one(r"^Full screen: Mail's window in full screen where it is, at \(4\d\d\d," + r".*" + SAID, 16, "in again, where it is", MAIL)
    verdict(len(h.all(r"^Virtual Desktop: 1 window opened on it from a device went back where it was\. \(TEST ONLY", c + 20, c + 27)) == 1,
            "the Virtual Desktop goes: Mail back where it was")
    stops = [x[1] for x in streams(h, c, c + 19.5)]
    verdict(len(stops) == 3 and not h.all(r"^Streaming (a window|.*window)|streams by itself", c, c + 20),
            f"the Desktop streams throughout, one stream per stop: {stops}")
    verdict(ra.get("exit") == 0, "the device's session ends cleanly")
    verdict(not h.all(r"Launch failed|CGWarp|warp", 0, 1e9), "nothing launched or warped")
    failed = [w for ok, w in live.verdicts if not ok]
    print(f"{len(live.verdicts) - len(failed)} of {len(live.verdicts)} verdicts held")
    return 0 if not failed else 1


if __name__ == "__main__":
    if len(sys.argv) != 2: raise SystemExit(__doc__)
    sys.exit(main(sys.argv[1]))
