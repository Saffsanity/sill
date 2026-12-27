#!/usr/bin/env python3
"""TEST ONLY: Start on the Virtual Desktop (Noah, 2026-12-22: "Go with the switch"; StreamProtocol's DesktopDisplays,
the host's startOnVirtualDesktop) on five loopback test hosts, under half a minute each, nothing made. Each is a synthetic
CLI host (the software encoder, no router, no screen) with SILL_TEST_DISPLAYS' two stops (Built-in Retina Display, DELL
U2723QE) and the Virtual Desktop only said (SILL_TEST_VIRTUAL_DESKTOP, its grace 3 s). A device whose switch is on is a
client whose hello says desktopStart 1 (--start-virtual); no real window, screen or display is touched.

- first: an iPad mini with the switch on: its first stream is the Virtual Desktop's, at its own size, and no stream of
  another stop before it; the list says stop 3 from the ask on, before the display is made. It leaves; back a second after
  the Virtual Desktop went (its grace over, the spacing's 3 s not), it waits for the spacing and starts there again, the
  main display never streamed meanwhile. A step goes to the main display (the stop after it); it leaves, and back within
  the 30 s it is on that screen, not the Virtual Desktop.
- joins: an iPad without the switch starts on the main display, as before; one with it joins: the main display stays.
  Both leave with nothing chosen: the one with the switch alone starts on the Virtual Desktop.
- locked: the Mac locked as it connects: the main display; unlocked: the Virtual Desktop.
- off: the Virtual Desktop's switch off: the main display, and nothing said of a start.
- refused: a Mac that cannot make it (SILL_TEST_VD_STEPS=make-refused): the main display, once.

    Scripts/desktop-check/start.py OUT

Needs .build/release/SillHost. Exits 1 when a verdict fails."""
import importlib.util, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("desktop_live", os.path.join(HERE, "live.py"))
live = importlib.util.module_from_spec(_spec); _spec.loader.exec_module(live)
Host, client, verdict, lists = live.Host, live.client, live.verdict, live.lists

ENV = {"SILL_TEST_DISPLAYS": live.VD_STOPS, "SILL_TEST_VIRTUAL_DESKTOP": "1", "SILL_TEST_VD_GRACE": "3"}
IPAD = ["desktop", "--fps=60", "--panel=1133x744", "--room=1133x744"]
ON = ["--device=iPad mini", "--start-virtual"]
START = r"^Desktop: starting on the Virtual Desktop, as .* asks\.$"


def shown(h, after=0.0, before=1e9):
    """Every start of the Desktop's stream between two times, by its stop's name (whatever the number of stops)."""
    return [(round(t, 2), re.search(r"of display \d of \d \(([^)]*)\)", l).group(1), l)
            for t, l in h.all(r"^Streaming a synthetic test pattern of display", after, before)]


def names(h, after=0.0, before=1e9): return [n for _, n, _ in shown(h, after, before)]


def first(out):
    h = Host(out, "first", ENV, args=["--virtual-desktop"])
    try:
        a, ra = client(h, out, "first-a", 4, [*IPAD, *ON, "--expect=desktopDisplay=3,desktopVirtual=3"], 1); a.join()
        gone = None
        for _ in range(80):
            gone = next((t for t, w, _ in live.vd_lines(h, 5) if w == "removed"), None)
            if gone: break
            h.at(live.time.time() - h.start + 0.1)
        back = (gone or 9) + 0.6
        b, rb = client(h, out, "first-b", 7, [*IPAD, *ON, "--next-display@5", "--expect=desktopDisplay=1,desktopVirtual=3"], back); b.join()
        c, rc = client(h, out, "first-c", 3, [*IPAD, *ON, "--expect=desktopDisplay=1,desktopVirtual=3"], back + 9); c.join()
    finally:
        h.stop()
    a1 = shown(h, 0, 5.5)
    verdict(bool(a1) and a1[0][1] == "Virtual Desktop" and "1218×800" in a1[0][2] and {n for _, n, _ in a1} == {"Virtual Desktop"},
            f"first: straight to the Virtual Desktop, at the iPad's size, no other stop before it: {[(t, n) for t, n, _ in a1]}")
    verdict(len(h.all(START, 0, 5.5)) == 1 and len([1 for _, w, _ in live.vd_lines(h, 0, 5.5) if w == "made"]) == 1,
            f"first: one start said, the display made once: {live.said(h, 0, 5.5)}")
    la = lists(ra.get("out", ""))
    said3 = [d for _, d, _, _ in la]
    verdict(ra.get("exit") == 0 and "EXPECT ok" in ra.get("out", "") and 3 in said3 and all(d == 3 for d in said3[said3.index(3):]),
            f"first: once the list says the Virtual Desktop it never says another stop: {said3}")
    idle3 = [l for l in ra.get("out", "").splitlines() if "windowList:" in l and "none" in l and "desktopDisplay=3" in l]
    verdict(bool(idle3), "first: a list says it before anything streams (the button says Virtual meanwhile)")
    verdict("desktopStart=1" in ra.get("out", ""), "first: the list says desktopStart 1")
    b1 = shown(h, back, back + 4.9)
    made = [t for t, w, _ in live.vd_lines(h, back) if w == "made"]
    verdict(gone is not None and bool(b1) and {n for _, n, _ in b1} == {"Virtual Desktop"} and bool(made) and made[0] - gone >= 2.95,
            f"first: back 0.6 s after it went: the spacing waited out ({made and round(made[0] - (gone or 0), 2)} s), the main display never shown: {[(t, n) for t, n, _ in b1]}")
    verdict(names(h, back + 4.9, back + 7.5) == ["Built-in Retina Display"] and rb.get("exit") == 0 and "EXPECT ok" in rb.get("out", ""),
            f"first: a tap from it: the main display: {names(h, back + 4.9, back + 7.5)}")
    verdict(names(h, back + 8.5) == ["Built-in Retina Display"] and not h.all(START, back + 8.5) and "EXPECT ok" in rc.get("out", ""),
            f"first: back within the 30 s after choosing the main display: that screen: {names(h, back + 8.5)}")


def joins(out):
    h = Host(out, "joins", ENV, args=["--virtual-desktop"])
    try:
        a, ra = client(h, out, "joins-a", 6, [*IPAD, "--device=Old iPad", "--expect=desktopDisplay=1"], 1)
        b, rb = client(h, out, "joins-b", 3, [*IPAD, *ON, "--expect=desktopDisplay=1"], 3)
        a.join(); b.join()
        c, rc = client(h, out, "joins-c", 3, [*IPAD, *ON, "--expect=desktopDisplay=3"], 10); c.join()
    finally:
        h.stop()
    verdict({*names(h, 0, 9.5)} == {"Built-in Retina Display"} and not h.all(START, 0, 9.5) and not live.vd_lines(h, 0, 9.5),
            f"joins: without the switch the main display; a device with it joins that: {names(h, 0, 9.5)}")
    verdict(all("EXPECT ok" in r.get("out", "") for r in (ra, rb, rc)), "joins: each device's last list as expected")
    verdict({*names(h, 9.5)} == {"Virtual Desktop"} and len(h.all(START, 9.5)) == 1,
            f"joins: alone, nothing chosen before: the Virtual Desktop: {names(h, 9.5)}")


def locked(out):
    lock = os.path.join(out, "start.lock"); open(lock, "w").write("1")
    h = Host(out, "locked", {**ENV, "SILL_TEST_LOCKED_FILE": lock}, args=["--virtual-desktop"])
    try:
        a, ra = client(h, out, "locked-a", 9, [*IPAD, *ON, "--expect=desktopDisplay=3"], 1)
        h.at(5); open(lock, "w").write("0")
        a.join()
    finally:
        h.stop()
    before = names(h, 0, 5)
    verdict("Virtual Desktop" not in before and not live.vd_lines(h, 0, 5), f"locked: the main display alone, nothing made: {before}")
    after = names(h, 5)
    verdict(bool(after) and after[-1] == "Virtual Desktop" and "EXPECT ok" in ra.get("out", ""), f"locked: at the unlock, the Virtual Desktop: {after}")
    verdict("Built-in Retina Display" not in after, f"locked: not by way of the unlocked main display: {after}")


def off(out):
    h = Host(out, "off", ENV)
    try:
        a, ra = client(h, out, "off-a", 4, [*IPAD, *ON, "--expect=desktopDisplay=1,desktopDisplays=2"], 1); a.join()
    finally:
        h.stop()
    verdict(names(h) == ["Built-in Retina Display"] and not h.all(START) and "EXPECT ok" in ra.get("out", ""),
            f"off: the Virtual Desktop's switch off: the main display, as before: {names(h)}")


def refused(out):
    h = Host(out, "refused", {**ENV, "SILL_TEST_VD_STEPS": "make-refused"}, args=["--virtual-desktop"])
    try:
        a, ra = client(h, out, "refused-a", 6, [*IPAD, *ON, "--expect=desktopDisplay=1,desktopDisplays=2"], 1); a.join()
    finally:
        h.stop()
    verdict(names(h) == ["Built-in Retina Display"] and len(h.all(r"^Virtual Desktop: could not make it")) == 1 and "EXPECT ok" in ra.get("out", ""),
            f"refused: it cannot be made: the main display, once: {names(h)} {live.said(h)}")


def main(out):
    os.makedirs(out, exist_ok=True)
    for run in (first, joins, locked, off, refused): run(out)
    failed = [w for ok, w in live.verdicts if not ok]
    print(f"{len(live.verdicts) - len(failed)} of {len(live.verdicts)} verdicts held")
    return 0 if not failed else 1


if __name__ == "__main__":
    if len(sys.argv) != 2: raise SystemExit(__doc__)
    sys.exit(main(sys.argv[1]))
