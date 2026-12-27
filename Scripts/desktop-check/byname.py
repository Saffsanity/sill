#!/usr/bin/env python3
"""TEST ONLY: the Virtual Desktop by name (Noah, 2026-12-27: a widget's Virtual "only works from Desktop 2"; DesktopDisplays.ask,
the host's showVirtualDesktop) on two loopback test hosts, under half a minute each, nothing made: start.py's hosts, with two
screens and the Virtual Desktop only said. A widget's Virtual is a client that sends kind 47 with the name (--show-virtual@T),
or, as it connects, a hello that says desktopStart 2 (--start-outright).

- states: from display 1, the Virtual Desktop not made yet: straight there, display 2 never shown; asked again there:
  nothing changes; stepped to display 1, then 2, asked from 2: there; asked in the same moment as a step, whose picture is
  still changing: there in the end, not lost.
- stands: a device steps to display 2 and leaves; back within the 30 s with the hello's 2: the Virtual Desktop, no other
  first (with 1, start.py's `first` holds, it is on the screen it left). It leaves; the Virtual Desktop goes after its grace;
  a device without the hello starts on the Mac's choice and asks by name: there.

    Scripts/desktop-check/byname.py OUT

Needs .build/release/SillHost. Exits 1 when a verdict fails."""
import importlib.util, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("desktop_start", os.path.join(HERE, "start.py"))
start = importlib.util.module_from_spec(_spec); _spec.loader.exec_module(start)
live, Host, client, verdict, names, ENV, IPAD = start.live, start.Host, start.client, start.verdict, start.names, start.ENV, start.IPAD
ONE, TWO, VD = "Built-in Retina Display", "DELL U2723QE", "Virtual Desktop"


def states(out):
    h = Host(out, "states", ENV, args=["--virtual-desktop"])
    try:
        a, ra = client(h, out, "states-a", 19, [*IPAD, "--device=iPad mini", "--show-virtual@2", "--show-virtual@5", "--next-display@7", "--next-display@9",
                                               "--show-virtual@11", "--next-display@14", "--show-virtual@14", "--expect=desktopDisplay=3,desktopVirtual=3"], 1)
        a.join()
    finally:
        h.stop()
    print("     every start:", start.shown(h))
    out_ = ra.get("out", "")
    verdict("desktopByName=1" in out_ and "EXPECT ok" in out_, "states: the list says desktopByName 1, and the Virtual Desktop shows in the end")
    verdict(names(h, 0, 2.8) == [ONE] and set(names(h, 2.8, 5.8)) == {VD}, f"states: from display 1, not made yet: straight there: {names(h, 0, 5.8)}")
    verdict(not names(h, 5.8, 7.8) and len(h.all(r"^Desktop: iPad mini asks for the Virtual Desktop: it shows already\.$", 5, 7.8)) == 1, f"states: asked where it shows: nothing: {names(h, 5.8, 7.8)}")
    verdict([n for i, n in enumerate(names(h, 7.8, 11.8)) if i == 0 or n != names(h, 7.8, 11.8)[i - 1]] == [ONE, TWO], f"states: the button steps as before: {names(h, 7.8, 11.8)}")
    # Left at 7, its display went after the 3 s of grace, and is made again 3 s after that: display 2 stays meanwhile.
    verdict(set(names(h, 11.8, 15.4)) == {VD}, f"states: from display 2, its display gone a second ago: that one stays till it is made, no main display in between: {names(h, 11.8, 15.4)}")
    last = names(h, 15.4)
    verdict(bool(last) and last[-1] == VD and len(h.all(r"^Desktop: the Virtual Desktop, as iPad mini asks\.$")) >= 2, f"states: asked while a step changes the picture: not lost: {last}")


def stands(out):
    h = Host(out, "stands", ENV, args=["--virtual-desktop"])
    try:
        a, _ = client(h, out, "stands-a", 3, [*IPAD, "--device=iPad mini", "--next-display@1.5"], 1); a.join()
        b, rb = client(h, out, "stands-b", 3, [*IPAD, "--device=iPad mini", "--start-outright", "--expect=desktopDisplay=3"], 6); b.join()
        c, rc = client(h, out, "stands-c", 8, [*IPAD, "--device=iPad mini", "--next-display@1", "--show-virtual@6", "--expect=desktopDisplay=3"], 10); c.join()
    finally:
        h.stop()
    print("     every start:", start.shown(h)); print("     the display:", live.vd_lines(h))
    verdict(names(h, 0, 5.8)[-1:] == [TWO], f"stands: left on display 2: {names(h, 0, 5.8)}")
    verdict(set(names(h, 5.8, 9.9)) == {VD} and "EXPECT ok" in rb.get("out", ""), f"stands: a quick launch as it connects: the Virtual Desktop and nothing before it: {names(h, 5.8, 9.9)}")
    gone = [t for t, w, _ in live.vd_lines(h, 10) if w == "removed"]
    after = names(h, 16.8)
    verdict(bool(gone) and gone[0] < 16.8 and bool(after) and after[-1] == VD and TWO not in after and "EXPECT ok" in rc.get("out", ""),
            f"stands: removed meanwhile ({gone}), asked from display 1: made again and shown: {after}")


def main(out):
    os.makedirs(out, exist_ok=True)
    for run in (states, stands): run(out)
    failed = [w for ok, w in live.verdicts if not ok]
    print(f"{len(live.verdicts) - len(failed)} of {len(live.verdicts)} verdicts held")
    return 0 if not failed else 1


if __name__ == "__main__":
    if len(sys.argv) != 2: raise SystemExit(__doc__)
    sys.exit(main(sys.argv[1]))
