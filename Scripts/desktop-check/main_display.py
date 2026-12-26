#!/usr/bin/env python3
"""TEST ONLY: the Virtual Desktop stays while a device shows it, though macOS made it the main display (#576, #535: a
MacBook with its lid closed and one monitor; until 0.7.0 Sill removed it for that and the device had it made again, every
3 s). Loopback test hosts (the software encoder, no router, no screen) with one stop, the monitor, and the Virtual Desktop
only said (SILL_TEST_VIRTUAL_DESKTOP, its grace SILL_TEST_VD_GRACE=3 s); macOS's side of the main place is said too
(SILL_TEST_VD_STEPS=main, main-kept or main-follow, MainDisplay.TestMac): no display is made, moved or arranged.

- #576's Mac, an LG at 1920×1080, and an iPhone 11 (`main`): one step onto the Virtual Desktop says it once, at 867×540,
  as the main display, and gives the main place back to the LG once; it stays for the 12 s the iPhone shows it, the
  Desktop on it all along. Stepped away it goes its 3 s after; stepped onto again it comes up beside the LG (macOS kept
  the arrangement), with no second hand-back.
- #535's Mac, a BenQ at 3440×1440, and an iPad (`main-kept`: macOS takes no hand-back): said once, asked once, and it
  stays all the same while the iPad shows it; stepped away it goes at once.
- The LG goes and comes back while the iPhone shows the Virtual Desktop (SILL_TEST_HEADLESS's file with `main`): the same
  display all along, a Mac's only one meanwhile; 2 s after the LG is back the main place is given back to it, in place of
  a removal and a new make under the iPhone.
- It comes up beside the LG, and is the main display only once the iPhone's Full Screen has it follow in place to the
  size macOS had saved (`main-follow`): the main place given back 2 s later, the display and the picture staying.

Its hosts have --virtual-desktop-only-while-shown (it goes as the device steps away: stays.py has the other rule).

    Scripts/desktop-check/main_display.py OUT

Needs .build/release/SillHost. Exits 1 when a verdict fails."""
import importlib.util, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("desktop_live", os.path.join(HERE, "live.py"))
live = importlib.util.module_from_spec(_spec); _spec.loader.exec_module(live)
Host, client, verdict, vd_lines, said = live.Host, live.client, live.verdict, live.vd_lines, live.said

ENV = {"SILL_TEST_VIRTUAL_DESKTOP": "1", "SILL_TEST_VD_GRACE": "3"}
LG, BENQ = "LG FULL HD:1920x1080@1:60:0,0", "BenQ PD3420Q:3440x1440@1:60:0,0"
IPHONE = ["desktop", "--fps=60", "--panel=398x248", "--screen=828x1792@2:phone", "--device=iPhone"]
IPAD = ["desktop", "--fps=60", "--panel=1104x656", "--device=iPad"]
MADE_MAIN = r"^Virtual Desktop: macOS made it the main display"


def stops(host, after, before):
    """The Desktop's starts between two times: [(t, the stop's name)]."""
    out = []
    for t, l in host.all(r"^Streaming a synthetic test pattern", after, before):
        m = re.search(r"of display \d of \d \(([^)]*)\)", l)
        if m: out.append((round(t, 1), m.group(1)))
    return out


def only(lines, what):
    return [(round(t, 1), l) for t, k, l in lines if k == what]


def main(out):
    os.makedirs(out, exist_ok=True)
    # #576: onto the Virtual Desktop at 3 on the host's clock, away at 15, onto it again at 21, gone at 26.
    h = Host(out, "main576", {**ENV, "SILL_TEST_DISPLAYS": LG, "SILL_TEST_VD_STEPS": "main"}, args=["--virtual-desktop", "--virtual-desktop-only-while-shown"])
    try:
        a, _ = client(h, out, "main576-a", 25, IPHONE + ["--next-display@2", "--next-display@14", "--next-display@20"], 1)
        a.join()
        h.at(27)
    finally:
        h.stop()
    shown = vd_lines(h, 2, 15)
    verdict(len(only(shown, "made")) == 1 and "867×540 pt @2× at 120 Hz" in only(shown, "made")[0][1],
            f"#576: made (said) once for the iPhone: {only(shown, 'made') or said(h, 2, 15)}")
    verdict(not only(shown, "removed"), f"#576: never removed in the 12 s the iPhone shows it: {only(shown, 'removed')}")
    gave = h.all(MADE_MAIN, 2, 15)
    verdict(len(gave) == 1 and gave[0][1] == "Virtual Desktop: macOS made it the main display; LG FULL HD is the main display again, where it was."
            " (TEST ONLY: no display was moved.)", f"#576: the main place given back to the LG, once: {gave or said(h, 2, 15)}")
    on = stops(h, 2.5, 15)
    verdict(bool(on) and on[-1][1] == "Virtual Desktop" and "LG FULL HD" not in [n for t, n in on if on and t > on[-1][0]] and len(on) <= 2,
            f"#576: the Desktop on it all along, no flip between the two: {on}")
    away = vd_lines(h, 15, 20.5)
    verdict(len(only(away, "removed")) == 1 and "no device has shown it for 3 s; removed it." in only(away, "removed")[0][1],
            f"#576: stepped away: gone its 3 s after: {away or said(h, 15, 20.5)}")
    again = vd_lines(h, 20.5, 26)
    verdict(len(only(again, "made")) == 1 and not only(again, "removed") and not h.all(MADE_MAIN, 15, 26),
            f"#576: onto it again: beside the LG at once, no second hand-back: {said(h, 20.5, 26)}")

    # #535, and a macOS that takes no hand-back: onto it at 3, away at 15, gone at 18.
    h2 = Host(out, "main535", {**ENV, "SILL_TEST_DISPLAYS": BENQ, "SILL_TEST_VD_STEPS": "main-kept"}, args=["--virtual-desktop", "--virtual-desktop-only-while-shown"])
    try:
        b, _ = client(h2, out, "main535-b", 18, IPAD + ["--next-display@2", "--next-display@14"], 1)
        b.join()
        h2.at(20)
    finally:
        h2.stop()
    verdict(bool(h2.all(r"^Test Virtual Desktop: its said display's steps: main-kept \(SILL_TEST_VD_STEPS\)")), "#535: the host says macOS's side is said")
    shown = vd_lines(h2, 2, 15)
    verdict(len(only(shown, "made")) == 1 and "1346×800 pt @2× at 120 Hz" in only(shown, "made")[0][1] and not only(shown, "removed"),
            f"#535: made (said) once for the iPad, never removed in the 12 s it shows it: {shown or said(h2, 2, 15)}")
    refused = h2.all(MADE_MAIN, 2, 15)
    verdict(len(refused) == 1 and "did not take BenQ PD3420Q as the main one again (it answered yes and changed nothing); it stays as it is while a device shows it."
            in refused[0][1], f"#535: macOS takes no hand-back: asked once, said: {refused or said(h2, 2, 15)}")
    gone = only(vd_lines(h2, 15, 20), "removed")
    verdict(len(gone) == 1 and gone[0][0] < 16.5 and "no device shows it, and it was the main display beside a real screen; removed it." in gone[0][1],
            f"#535: stepped away: gone at once, not its 3 s after: {gone or said(h2, 15, 20)}")

    # The LG goes at 7 and is back at 12, the iPhone on the Virtual Desktop from 3 to 21.
    path = os.path.join(out, "displays.txt")
    open(path, "w").write("real\n")
    h3 = Host(out, "mainback", {**ENV, "SILL_TEST_DISPLAYS": LG, "SILL_TEST_VD_STEPS": "main", "SILL_TEST_HEADLESS": path}, args=["--virtual-desktop", "--virtual-desktop-only-while-shown"])
    try:
        c, _ = client(h3, out, "mainback-c", 20, IPHONE + ["--next-display@2"], 1)
        h3.at(7); open(path, "w").write("# no screen\n")
        h3.at(12); open(path, "w").write("real\n")
        c.join()
    finally:
        h3.stop()
    only_one = h3.all(r"^Virtual Desktop: no real screen works now; it is this Mac's only display until one does\.", 6.9, 9)
    verdict(len(only_one) == 1, f"the LG gone: the Mac's only display meanwhile: {only_one or said(h3, 6, 12)}")
    back = h3.all(MADE_MAIN, 12, 16)
    stays = h3.all(r"^Virtual Desktop: a real screen works again; Sill's display stays as the Virtual Desktop, which a device shows\.", 12, 16)
    verdict(len(back) == 1 and "LG FULL HD is the main display again, where it was." in back[0][1] and 13.9 <= back[0][0] <= 15.5 and len(stays) == 1,
            f"the LG back: 2 s later the main display again, and Sill's stays as the Virtual Desktop: {back} {stays or said(h3, 12, 16)}")
    whole = vd_lines(h3, 2, 20.5)
    verdict(len(only(whole, "made")) == 1 and not only(whole, "removed")
            and not h3.all(r"^Headless display: .*removed", 2, 20.5), f"the same display all along: {whole or said(h3, 2, 20.5)}")

    # Full Screen on at 8, the iPhone on the Virtual Desktop from 3 to 16.
    h4 = Host(out, "mainfollow", {**ENV, "SILL_TEST_DISPLAYS": LG, "SILL_TEST_VD_STEPS": "main-follow"}, args=["--virtual-desktop", "--virtual-desktop-only-while-shown"])
    try:
        d, _ = client(h4, out, "mainfollow-d", 15, IPHONE + ["--room=414x808", "--next-display@2", "--view-after=414x808,414x808@7"], 1)
        d.join()
    finally:
        h4.stop()
    followed = h4.all(r"^Virtual Desktop: iPhone hid its controls; followed in place in \d+ ms: 540×1054 pt @2×", 8, 10)
    verdict(len(only(vd_lines(h4, 2, 7.9), "made")) == 1 and not h4.all(MADE_MAIN, 0, 8) and len(followed) == 1,
            f"a follow in place to the saved size: made beside the LG, then followed: {said(h4, 2, 10)}")
    late = h4.all(MADE_MAIN, 8, 15.5)
    verdict(len(late) == 1 and "LG FULL HD is the main display again, where it was." in late[0][1] and bool(followed)
            and 1.9 <= late[0][0] - followed[0][0] <= 3.2, f"…the main display then, for 2 s, and the LG again, once: {late or said(h4, 8, 15.5)}")
    verdict(not only(vd_lines(h4, 2, 15.5), "removed") and len(only(vd_lines(h4, 2, 15.5), "made")) == 1,
            f"…the same display all along: {vd_lines(h4, 2, 15.5)}")
    failed = [w for ok, w in live.verdicts if not ok]
    print(f"{len(live.verdicts) - len(failed)} of {len(live.verdicts)} verdicts held")
    return 0 if not failed else 1


if __name__ == "__main__":
    if len(sys.argv) != 2: raise SystemExit(__doc__)
    sys.exit(main(sys.argv[1]))
