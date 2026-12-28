#!/usr/bin/env python3
"""TEST ONLY: Bring Windows to the Desktop (Noah, 2026-12-15; Sources/SillHost/DesktopBring.swift, kind 54) on one loopback
test host, nothing opened, moved, picked or activated. A synthetic CLI host (the software encoder, no router, no screen)
with SILL_TEST_DISPLAYS' two stops (Built-in Retina Display, DELL U2723QE), the Virtual Desktop only said
(SILL_TEST_VIRTUAL_DESKTOP, its grace 3 s) and test apps only said (SILL_TEST_VD_APPS: bundle IDs me.saffer.sill.test.<name>,
which no app has; their windows a stand-in the host's own rules move): Mail, open on the main display; Notes, not running,
its first window 1.5 s after it is asked for; Calculator, not running, of one size, its window 2 s after; Safari, running
without a window, one 1 s after it is asked; Keynote, whose window refuses to move; Numbers, in full screen.

- An iPad mini whose hello says desktopPick 1 (a device with the switch) is told desktopPick 1 in its list. On the main
  display it brings Mail (filling): on it already, filled there. Stepped to the DELL: Mail's thumbnail (its own size) moves
  there at its share; Keynote's app is refused and Numbers's thumbnail is in full screen, each said to stream by itself;
  Notes, not running, is opened and its first window comes to the DELL, filling it. Stepped onto the Virtual Desktop: Mail
  (its own size) is moved there, made to fit. Its launch of Mail there is a plain pick (Open Apps on the Virtual Desktop
  is not this device's any more). Nothing is picked throughout: the Desktop streams, one stream per stop.
- An older iPad (no desktopPick in its hello, as Sill 0.7.x) launches Notes on the Virtual Desktop: Open Apps on the
  Virtual Desktop moves it over as before.
- An iPhone on the DELL opens Calculator and picks it twice more while it opens: opened once, the other two said so; its
  window comes there in the middle at its own size, never filling it, and picked again stays there. Safari, running without
  a window, is asked for one, never said to come back from the Dock.
- Both leave: the Virtual Desktop goes after its grace, Mail and Notes back where they were (the DELL).
- itself: Sill for Mac asked for by its own name: refused, the Desktop shown where nothing did (2026-12-27).

    Scripts/desktop-check/bring.py OUT

Needs .build/release/SillHost. Exits 1 when a verdict fails."""
import importlib.util, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("desktop_live", os.path.join(HERE, "live.py"))
live = importlib.util.module_from_spec(_spec); _spec.loader.exec_module(live)
Host, client, verdict, streams = live.Host, live.client, live.verdict, live.streams

APPS = "Mail:open:1600x1000@40,60;Notes:closed:1100x700@200,150:1.5;Keynote:open:1280x800@100,100:refuses;Numbers:open:1512x982@0,0:full;Calculator:closed:230x408@200,150:2:fixed;Safari:bare:1100x700@200,150:1;wait=3"
ENV = {"SILL_TEST_DISPLAYS": live.VD_STOPS, "SILL_TEST_VIRTUAL_DESKTOP": "1", "SILL_TEST_VD_GRACE": "3", "SILL_TEST_VD_APPS": APPS}
IPAD = ["--fps=60", "--panel=1133x744", "--room=1133x744"]
SAID = r" \(TEST ONLY: said; nothing moved or activated\.\)$"
PICK = r" \(TEST ONLY: said; nothing picked\.\)$"


def bring(t, window=None, app=None, fill=True):
    body = (f'"window":{window}' if window is not None else f'"app":"me.saffer.sill.test.{app.lower()}"') + f',"fill":{"true" if fill else "false"}'
    return f"--raw54={{{body}}}@{t:g}"


def launch(app, t):
    return f'--raw7={{"bundleID":"me.saffer.sill.test.{app.lower()}"}}@{t:g}'


def taps(out):
    """Noah's Calculator, 2026-12-24: picked again while it opens, of one size, and an app running without a window."""
    h = Host(out, "taps", ENV, args=["--virtual-desktop"])
    c = 1.0
    try:
        a, ra = client(h, out, "taps-a", 14, ["desktop", *IPAD, "--device=iPhone", "--desktop-pick", "--next-display@1.5",
                                              bring(3, app="Calculator"), bring(3.6, app="Calculator"), bring(4.2, app="Calculator"),
                                              bring(6.5, app="Calculator"), bring(8, app="Safari"), bring(8.4, app="Safari"),
                                              bring(10.5, app="Safari")], c)
        a.join()
    finally:
        h.stop()

    def count(n, pattern, after, before, what):
        got = h.all(pattern, c + after, c + before)
        verdict(len(got) == n, f"{what}: {got or [l for _, l in h.all(r'^Desktop: ', c + after - 0.5, c + before + 0.5)][:4]}")

    own = r", in the middle at its own size \(it does not fill a screen\)\."
    opened = r" \(TEST ONLY: said; nothing opened\.\)$"
    count(1, r"^Desktop: opening Calculator for iPhone; its first window comes to DELL U2723QE when it appears\." + opened, 3, 12, "Calculator opened once")
    count(2, r"^Desktop: Calculator picked again by iPhone while it opens; its first window still comes to DELL U2723QE\." + opened, 3.5, 5, "two more taps, each said so")
    count(1, r"^Desktop: Calculator's window moved to DELL U2723QE for iPhone, from \(200,150,230×408\) to \(\d+,\d+,230×408\)" + own + SAID, 4.5, 6, "its window: there once, at its own size")
    count(1, r"^Desktop: Calculator's window is on DELL U2723QE already; brought forward for iPhone" + own + SAID, 6.4, 7.5, "picked once it is there: forward, as it is")
    count(1, r"^Desktop: Safari runs without a window; asked it for one for iPhone, as a click in the Dock does; it comes to DELL U2723QE when it appears\." + opened, 8, 12, "Safari asked for a window once")
    count(1, r"^Desktop: Safari picked again by iPhone while it opens", 8.3, 9.2, "and picked again meanwhile: said so")
    count(1, r"^Desktop: Safari's window moved to DELL U2723QE for iPhone, .* filling it\." + SAID, 8.8, 10.2, "its window: there, filling it")
    count(1, r"^Desktop: Safari's window is on DELL U2723QE already; brought forward for iPhone, filling it\." + SAID, 10.4, 11.5, "picked once more: forward")
    count(0, r"back from the Dock|showed no window", 0, 1e9, "nothing said to come from the Dock, no wait ended without its window")
    verdict(ra.get("exit") == 0, "the iPhone's session ends cleanly")


def itself(out):
    """Sill for Mac asked for by its own name (2026-12-27: it moved a window of its own and crashed)."""
    h = Host(out, "itself", ENV, args=["--virtual-desktop"])
    ask = '--raw54={"app":"me.saffer.sill.mac","fill":true}@'
    try:
        a, ra = client(h, out, "itself-a", 7, ["none", *IPAD, "--device=iPhone", "--desktop-pick", ask + "2", ask + "4", "--next-display@5"], 1.0)
        a.join()
    finally:
        h.stop()
    refused = h.all(r"^Sill itself was asked for by iPhone: not opened and not moved\.")
    verdict(len(refused) == 2 and not h.all(r"^Desktop: (opening|Sill|.* runs without a window)"), f"itself: refused each time, nothing opened or looked for: {[l for _, l in refused]}")
    starts = [t for t, _ in h.all(r"^Streaming a synthetic test pattern of display")]
    verdict(ra.get("exit") == 0 and not [t for t in starts if t < 2.9] and len([t for t in starts if 2.9 <= t < 4.9]) >= 1 and not [t for t in starts if 4.9 <= t < 5.9]
            and [t for t in starts if t >= 5.9], f"itself: the Desktop where nothing showed, no change where it did, and the next tap is served: {[round(t, 2) for t in starts]}")


def main(out):
    os.makedirs(out, exist_ok=True)
    h = Host(out, "bring", ENV, args=["--virtual-desktop"])
    c = 1.0   # the new device starts 1 s after the host: its times below are the host's less this
    try:
        a, ra = client(h, out, "bring-a", 24, ["desktop", *IPAD, "--device=iPad mini", "--desktop-pick",
                                               bring(1.5, app="Mail"), "--next-display@3", bring(4.5, window=9001, fill=False),
                                               bring(6, app="Keynote"), bring(7, window=9004), bring(8, app="Notes"),
                                               "--next-display@11", bring(13, app="Mail", fill=False), launch("Mail", 15),
                                               "--expect=desktopDisplay=3,desktopVirtual=3"], c)
        b, rb = client(h, out, "bring-b", 6, ["desktop", *IPAD, "--device=Old iPad", launch("Notes", 2)], c + 16)
        a.join(); b.join()
        h.at(c + 31)
    finally:
        h.stop()

    def one(pattern, after, before, what):
        got = h.all(pattern, c + after, c + before)
        verdict(len(got) == 1, f"{what}: {got or [l for _, l in h.all(r'^(Desktop|Virtual Desktop|Test apps)', c + after - 0.5, c + before + 0.5)][:4]}")
        return got

    verdict(bool(h.all(r"^Test apps: Mail \(open\), Notes \(closed\), Keynote \(open\), Numbers \(open\), Calculator \(closed\), Safari \(without a window\) said")), "the host says the hook")
    verdict("desktopPick=1" in ra.get("out", ""), "the list says desktopPick 1")
    one(r"^Desktop: Mail's window is on (Built-in Retina Display|the main display) already; brought forward for iPad mini, filling it\." + SAID, 1.5, 2.5,
        "Mail on the main display already: forward, filled")
    one(r"^Desktop: Mail's window moved to DELL U2723QE for iPad mini, from \(0,33,1512×949\) to \(1512,33,1512×949\)\." + SAID, 4.5, 5.5,
        "Mail's thumbnail on the DELL, its own size: moved at its share")
    one(r"^Desktop: Keynote's window stays where it is \(Accessibility did not move it there\); it streams by itself for iPad mini\." + PICK, 6, 7,
        "Keynote refuses: by itself")
    one(r"^Desktop: Numbers's window stays where it is \(it is in full screen on this Mac\); it streams by itself for iPad mini\." + PICK, 7, 8,
        "Numbers in full screen: by itself")
    one(r"^Desktop: opening Notes for iPad mini; its first window comes to DELL U2723QE when it appears\. \(TEST ONLY: said; nothing opened\.\)$",
        8, 9, "Notes, not running: opened")
    one(r"^Desktop: Notes's window moved to DELL U2723QE for iPad mini, from \(200,150,1100×700\) to \(1512,33,2560×1407\), filling it\." + SAID,
        9.3, 10.8, "Notes's first window, 1.5 s later: on the DELL, filling it")
    one(r"^Desktop: Mail's window moved to the Virtual Desktop for iPad mini, from \(1512,33,1512×949\) to \(4072,33,1218×767\), made to fit\." + SAID,
        13, 14, "Mail to the Virtual Desktop, its own size: made to fit")
    one(r"^Test apps: Mail picked as before: its first window would stream alone", 15, 16,
        "a launch from the device with the switch, on the Virtual Desktop: a plain pick")
    verdict(not h.all(r"^Virtual Desktop: (opening|.*moved onto it).*for iPad mini", 0, 1e9),
            "Open Apps on the Virtual Desktop never acts for the device with the switch")
    one(r"^Virtual Desktop: Notes's window moved onto it for Old iPad, from \(1512,33,2560×1407\)", 17.5, 19,
        "the older iPad's launch on the Virtual Desktop: Open Apps on the Virtual Desktop as before")
    one(r"^Virtual Desktop: 2 windows opened on it from a device went back where they were\. \(TEST ONLY: said; nothing moved\.\)$", 24, 30,
        "the Virtual Desktop goes: Mail and Notes back where they were")
    stops = [x[1] for x in streams(h, c, c + 15.5)]
    verdict(len(stops) == 3 and not h.all(r"^Streaming (a window|.*window)", c, c + 24),
            f"nothing picked: the Desktop streams throughout, one stream per stop: {stops}")
    verdict(ra.get("exit") == 0 and "EXPECT ok" in ra.get("out", ""), "the device's last list: on the Virtual Desktop's stop")
    verdict(rb.get("exit") == 0, "the older iPad's session ends cleanly")
    verdict(not h.all(r"Launch failed|CGWarp|warp", 0, 1e9), "nothing launched or warped")
    taps(out)
    itself(out)
    failed = [w for ok, w in live.verdicts if not ok]
    print(f"{len(live.verdicts) - len(failed)} of {len(live.verdicts)} verdicts held")
    return 0 if not failed else 1


if __name__ == "__main__":
    if len(sys.argv) != 2: raise SystemExit(__doc__)
    sys.exit(main(sys.argv[1]))
