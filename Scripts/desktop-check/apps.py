#!/usr/bin/env python3
"""TEST ONLY: Open Apps on the Virtual Desktop (Noah, 2026-11-29; Sources/SillHost/VirtualDesktopApps.swift) on loopback test
hosts, nothing opened, moved, picked or activated. Each host is a synthetic CLI host (the software encoder, no router, no
screen) with SILL_TEST_DISPLAYS' two stops, the Virtual Desktop only said (SILL_TEST_VIRTUAL_DESKTOP, its grace 3 s) and
test apps only said (SILL_TEST_VD_APPS: bundle IDs me.saffer.sill.test.<name>, which no app has; their windows a stand-in
the host's own rules move): Notes, not running, its first window 1.5 s after a launch; Mail, open, larger than the Virtual
Desktop; Pages, which never shows a window (the wait 3 s); Keynote, whose window refuses to move; Numbers, in full screen.

- The apps host (--virtual-desktop, and --virtual-desktop-only-while-shown so that it goes as the iPad steps away): an iPad mini steps onto the Virtual Desktop and opens each from its Apps list (kind 7):
  Notes opened there, its window moved onto it when it comes; Mail's moved over and made to fit; Keynote's and Numbers's
  picked as before, said; Mail again: on it already, forward; Pages: no window within its wait, said; nothing picked, the
  Desktop on the Virtual Desktop throughout. Stepped away: Notes picked as before (the device shows another stop); the
  Virtual Desktop goes after its grace, Notes and Mail back where they were; stepped onto again: made, both back on it,
  Mail on it already.
- The CLI word (--no-virtual-desktop-apps): its line, kind 16 says off, and a launch on the Virtual Desktop is picked as before.
- A --pairing host with Require pairing off: kind 16 says on by default; an unpaired device's off refused, named, its switch
  back on; a paired device's off taken (its line), a launch on the Virtual Desktop then picked as before, and on again: moved.

    Scripts/desktop-check/apps.py OUT

Needs .build/release/SillHost. Exits 1 when a verdict fails."""
import importlib.util, os, re, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("desktop_live", os.path.join(HERE, "live.py"))
live = importlib.util.module_from_spec(_spec); _spec.loader.exec_module(live)
Host, client, verdict, streams = live.Host, live.client, live.verdict, live.streams

APPS = ("Notes:closed:1100x700@200,150:1.5;Mail:open:1600x1000@40,60;Pages:closed:never;"
        "Keynote:open:1280x800@100,100:refuses;Numbers:open:1512x982@0,0:full;wait=3")
ENV = {"SILL_TEST_DISPLAYS": live.VD_STOPS, "SILL_TEST_VIRTUAL_DESKTOP": "1", "SILL_TEST_VD_GRACE": "3", "SILL_TEST_VD_APPS": APPS}
IPAD = ["--fps=60", "--panel=1133x744", "--room=1133x744"]
# The Virtual Desktop as the host says it: right of the two stops (1512 + 2560), at an iPad mini's 1218 × 800 with Full Screen.
VD = (4072, 0, 1218, 800)


def launch(app, t):
    return f'--raw7={{"bundleID":"me.saffer.sill.test.{app.lower()}"}}@{t:g}'


def frame(text):
    """(x, y, w, h) from "(4129,64,1100×700)"."""
    m = re.fullmatch(r"\((-?\d+),(-?\d+),(\d+)×(\d+)\)", text)
    return tuple(int(v) for v in m.groups()) if m else None


def on_vd(f):
    return f is not None and VD[0] <= f[0] and f[0] + f[2] <= VD[0] + VD[2] and VD[1] <= f[1] and f[1] + f[3] <= VD[1] + VD[3]


def moved(host, app, after=0.0, before=1e9):
    """Each "moved onto it" line for `app`: [(t, from, to, fitted)]."""
    out = []
    for t, l in host.all(rf"^Virtual Desktop: {app}'s window moved onto it for ", after, before):
        m = re.search(r"from (\([^)]*\)) to (\([^)]*\))(, made to fit)?\. \(TEST ONLY: said; nothing moved or activated\.\)$", l)
        if m: out.append((round(t, 2), frame(m.group(1)), frame(m.group(2)), bool(m.group(3))))
    return out


def restarts(host, after=0.0, before=1e9):
    """Every stream that started between two times: a pick (a window's) or a restart of the Desktop."""
    return host.all(r"^Streaming ", after, before)


def main(out):
    os.makedirs(out, exist_ok=True)
    apps_host(out)
    cli_word(out)
    from_a_device(out)
    failed = [w for ok, w in live.verdicts if not ok]
    print(f"{len(live.verdicts) - len(failed)} of {len(live.verdicts)} verdicts held")
    return 0 if not failed else 1


def apps_host(out):
    h = Host(out, "apps", ENV, args=["--virtual-desktop", "--virtual-desktop-only-while-shown"])
    c = 1.0   # the client starts 1 s after the host: its times below are the host's less this
    try:
        a, ra = client(h, out, "apps-a", 30, ["desktop", *IPAD, "--device=iPad mini", "--next-display@2", "--next-display@4",
                                              launch("Notes", 6), launch("Mail", 9), launch("Keynote", 11), launch("Numbers", 12),
                                              launch("Mail", 13), launch("Pages", 14), "--next-display@18", launch("Notes", 19.5),
                                              "--next-display@24", "--next-display@25", launch("Mail", 27.5),
                                              "--expect=virtualDesktopApps=1,desktopDisplay=3,desktopVirtual=3"], c)
        a.join()
        h.at(33)
    finally:
        h.stop()
    verdict(bool(h.all(r"^Test apps: Notes \(closed\), Mail \(open\), Pages \(closed\), Keynote \(open\), Numbers \(open\) said, never opened, "
                       r"moved or activated \(SILL_TEST_VD_APPS\); the wait for a first window 3 s\.$")), "apps: the host says the hook")
    made = [l for _, l in h.all(r"^Virtual Desktop 1218×800 pt @2× at 120 Hz: said, never made", c + 4, c + 6)]
    verdict(len(made) == 1, f"apps: the Virtual Desktop made (said) for the iPad mini: {made or live.said(h, c + 4, c + 6)}")
    opening = h.all(r"^Virtual Desktop: opening Notes there for iPad mini; its first window goes onto it when it appears\. "
                    r"\(TEST ONLY: said; nothing opened\.\)$", c + 6, c + 7)
    verdict(len(opening) == 1, f"apps: Notes, not running, opened there: {opening or live.said(h, c + 6, c + 7)}")
    notes = moved(h, "Notes", c + 7, c + 9)
    verdict(len(notes) == 1 and c + 7.3 <= notes[0][0] <= c + 8.5 and notes[0][1] == (200, 150, 1100, 700) and on_vd(notes[0][2])
            and notes[0][2][2:] == (1100, 700) and not notes[0][3],
            f"apps: its first window, 1.5 s later, moved onto it at its size: {notes or live.said(h, c + 6, c + 9)}")
    mail = moved(h, "Mail", c + 9, c + 10)
    verdict(len(mail) == 1 and mail[0][1] == (40, 60, 1600, 1000) and mail[0][2] == (4072, 33, 1218, 767) and mail[0][3],
            f"apps: Mail, open and larger than it: moved over, made to fit its visible area: {mail or live.said(h, c + 9, c + 10)}")
    keynote = h.all(r"^Virtual Desktop: Keynote's window stays where it is \(Accessibility did not move it there\); picked it as before\. "
                    r"\(TEST ONLY: said; nothing picked\.\)$", c + 11, c + 12)
    verdict(len(keynote) == 1, f"apps: Keynote, whose window refuses: picked as before, said: {keynote or live.said(h, c + 11, c + 12)}")
    numbers = h.all(r"^Virtual Desktop: Numbers's window stays where it is \(its window is in full screen\); picked it as before\.", c + 12, c + 13)
    verdict(len(numbers) == 1, f"apps: Numbers, in full screen: never moved, picked as before: {numbers or live.said(h, c + 12, c + 13)}")
    there = h.all(r"^Virtual Desktop: Mail's window is on it already; brought forward for iPad mini\. \(TEST ONLY: said; nothing activated\.\)$",
                  c + 13, c + 14)
    verdict(len(there) == 1, f"apps: Mail again: on it already, brought forward: {there or live.said(h, c + 13, c + 14)}")
    pages = h.all(r"^Virtual Desktop: opening Pages there", c + 14, c + 15)
    expired = h.all(r"^Virtual Desktop: Pages showed no window within 3 s; one it opens later stays where macOS puts it\.$", c + 16.9, c + 18)
    verdict(len(pages) == 1 and len(expired) == 1, f"apps: Pages, which shows no window: its wait ended, said: {pages} {expired}")
    on = [x for x in streams(h, c + 3.5, c + 18) if x[1] == "Virtual Desktop"]
    verdict(not restarts(h, c + 5.5, c + 18) and len(on) == 1,
            f"apps: nothing picked: the Desktop on the Virtual Desktop throughout, one stream: {restarts(h, c + 3.5, c + 18)}")
    picked = h.all(r"^Test apps: Notes picked as before: its first window would stream alone \(TEST ONLY: nothing opened or picked\)\.$",
                   c + 19.5, c + 20.5)
    verdict(len(picked) == 1, f"apps: the device on another stop: Notes picked as before: {picked or live.said(h, c + 19.5, c + 20.5)}")
    home = h.all(r"^Virtual Desktop: 2 windows opened on it from a device went back where they were\. \(TEST ONLY: said; nothing moved\.\)$",
                 c + 20, c + 23)
    gone = h.all(r"^Virtual Desktop: no device has shown it for 3 s; removed it\. \(TEST ONLY: none was made\.\)$", c + 20, c + 23)
    verdict(len(home) == 1 and len(gone) == 1 and home[0][0] <= gone[0][0],
            f"apps: the Virtual Desktop gone after its grace: Notes and Mail back where they were, then removed: {home} {gone or live.said(h, c + 20, c + 23)}")
    again = [l for _, l in h.all(r"^Virtual Desktop 1218×800 pt @2× at 120 Hz: said, never made", c + 24.5, c + 27)]
    back = h.all(r"^Virtual Desktop: 2 windows back in their places\. \(TEST ONLY: said; nothing moved\.\)$", c + 24.5, c + 27)
    verdict(len(again) == 1 and len(back) == 1, f"apps: stepped onto again: made, both back on it: {back or live.said(h, c + 24.5, c + 27)}")
    again_there = h.all(r"^Virtual Desktop: Mail's window is on it already; brought forward for iPad mini\.", c + 27.5, c + 28.5)
    verdict(len(again_there) == 1, f"apps: Mail, back on it, on it already: {again_there or live.said(h, c + 27.5, c + 28.5)}")
    verdict(ra.get("exit") == 0 and "EXPECT ok" in ra.get("out", ""), "apps: the device's last state: on, its list on the Virtual Desktop's stop")
    verdict(not h.all(r"Launch failed|CGWarp|warp", 0, 1e9), "apps: nothing launched or warped")


def cli_word(out):
    h = Host(out, "apps-off", ENV, args=["--virtual-desktop", "--no-virtual-desktop-apps"])
    try:
        b, rb = client(h, out, "apps-off-b", 8, ["desktop", *IPAD, "--device=iPad mini", "--next-display@2", "--next-display@3.5",
                                                 launch("Mail", 5.5), "--expect=virtualDesktopApps=0,desktopDisplay=3"], 1)
        b.join()
    finally:
        h.stop()
    verdict(bool(h.all(r"^Open apps on the Virtual Desktop off for this run: an app picked from a device's Apps list is picked as before, "
                       r"its window streaming alone\.$")), "CLI: --no-virtual-desktop-apps says so")
    verdict(bool(h.all(r"^Test apps: Mail picked as before", 6, 8)) and not moved(h, "Mail"),
            f"CLI: off, a launch on the Virtual Desktop is picked as before: {live.said(h, 4, 8)}")
    verdict(rb.get("exit") == 0 and "EXPECT ok" in rb.get("out", ""), "CLI: kind 16 says it off")


def from_a_device(out):
    remote = os.path.join(out, "apps.remote"); os.makedirs(remote, exist_ok=True); os.chmod(remote, 0o700)
    env = dict(ENV); env.update({"SILL_TEST_REMOTE_DIR": remote, "SILL_TEST_REQUIRE_PAIRING": "0"})
    h = Host(out, "apps-pair", env, args=["--pairing", "--virtual-desktop"])
    try:
        h.at(1.0)
        link = next((re.search(r"(sill://pair\S+)", l).group(1) for _, l in h.lines if re.search(r"sill://pair\S+", l)), None)
        idp, idu = os.path.join(out, "apps.idP"), os.path.join(out, "apps.idU")
        if link:
            pair = subprocess.run([sys.executable, "-I", live.CLIENT, h.port, "2", "none", f"--pair-url={link}", f"--identity={idp}", "--device=Paired iPad"],
                                  capture_output=True, text=True, timeout=30, env={**os.environ, **live.BASE_ENV})
            open(os.path.join(out, "apps-pair.client.log"), "w").write(pair.stdout + pair.stderr)
        u, ru = client(h, out, "apps-u", 2, ["none", "--tls", f"--identity={idu}", "--pin=none", "--device=Unpaired iPad",
                                             "--set=virtualDesktopApps=0@0.8", "--expect=virtualDesktopApps=1,sessionPaired=0"], 3.2)
        u.join()
        p, rp = client(h, out, "apps-p", 12, ["desktop", "--tls", f"--identity={idp}", *IPAD, "--device=Paired iPad", "--next-display@1.5",
                                              "--next-display@3", "--set=virtualDesktopApps=0@5", launch("Mail", 6.5),
                                              "--set=virtualDesktopApps=1@8", launch("Mail", 9.5), "--expect=virtualDesktopApps=1,sessionPaired=1"], 5.5)
        p.join()
    finally:
        h.stop()
    verdict(bool(link), "device: the --pairing host printed its link")
    verdict(ru.get("exit") == 0 and "EXPECT ok" in ru.get("out", "")
            and bool(h.all(r"^Settings from Unpaired iPad refused: apps on the virtual desktop \(only a paired device\)$")),
            "device: an unpaired device's off: refused, named, its switch back on (on by default)")
    verdict(bool(h.all(r"^Settings from Paired iPad: apps on the virtual desktop on → off$", 10, 11.5)), "device: a paired device's off taken, its line")
    verdict(bool(h.all(r"^Test apps: Mail picked as before", 11.9, 13)) and not moved(h, "Mail", 11.9, 13),
            f"device: off, a launch on the Virtual Desktop picked as before: {live.said(h, 11.5, 13)}")
    verdict(bool(h.all(r"^Settings from Paired iPad: apps on the virtual desktop off → on$", 13, 14.5)) and len(moved(h, "Mail", 14.9, 16)) == 1,
            f"device: on again: Mail moved over: {moved(h, 'Mail') or live.said(h, 13, 16)}")
    verdict(rp.get("exit") == 0 and "EXPECT ok" in rp.get("out", ""), "device: the paired device's last word (on) stands")


if __name__ == "__main__":
    if len(sys.argv) != 2: raise SystemExit(__doc__)
    sys.exit(main(sys.argv[1]))
