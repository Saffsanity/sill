#!/usr/bin/env python3
"""TEST ONLY: the Virtual Desktop stays while a device that showed it is connected (Noah, 2026-12-24: "Otherwise, you just
get random stuff warping to your desktop 30 seconds later"; VirtualDesktopLife's `stays`, `Holders` and `Refit`), and
--virtual-desktop-only-while-shown, Settings' Remove it when no device shows it, is the rule before. Loopback test hosts
(the software encoder, no router, no screen), SILL_TEST_DISPLAYS' two stops and the Virtual Desktop only said
(SILL_TEST_VIRTUAL_DESKTOP, its grace SILL_TEST_VD_GRACE=3 s): no display is made, moved or arranged, no window moved.

- An iPad steps onto it, away to another stop for 5 s and back: the same display, made once. Then nothing of the Desktop
  streams for 5 s (as with a window picked), and back; then away, the Mac locked for 5 s and unlocked: still there, with no
  kept-while-locked line. It disconnects: gone 3 s later, by a line that says its devices have been gone for 3 s.
- Two devices: an iPhone that joins once the iPad has stepped away never showed it, and does not hold it: the iPad gone,
  it goes 3 s later. On a second host the iPhone is there while the iPad shows it: the iPad gone, it stays for the
  iPhone's 6 s more, and goes 3 s after that one left.
- A paired iPad that looks at another stop drops, and is back 1.5 s later on another connection: it holds it still.
- A paired iPad at the remote door (loopback counted as a VPN, SILL_TEST_REMOTE_ORIGIN) goes silent, as one gone from the
  network: the Mac drops it after 8 s, and it holds it no more: gone 3 s after that. (At home a stopped reader is never found
  on loopback: the kernel's buffers take its frames for minutes, Scripts/privacy-check/darken.py.)
- The switch on (--virtual-desktop-only-while-shown): stepped away, gone 3 s later though the iPad stays, in the words before.
- A rate and a size that ask for another display wait until a device shows it anew: a 120 Hz iPhone joins while the iPad
  looks elsewhere: nothing goes; the iPad back on it: made again at 120 Hz. A turn macOS refuses in place (SILL_TEST_VD_STEPS=
  switch-refused) falls back; away and back: made again at the turned size.
- Its monitor goes and comes back while the iPhone looks at that monitor's stop (SILL_TEST_HEADLESS, with `main`): the
  main place given back, the same display kept.
- An app opened on it (Open Apps on the Virtual Desktop) whose window comes once the iPad looks at another stop: brought to
  that stop, not to the Virtual Desktop.

    /usr/local/bin/python3 Scripts/desktop-check/stays.py OUT     # a python3 whose OpenSSL has TLS 1.3 (the paired iPad)

Needs .build/release/SillHost. A case that fails while its host's software encoder stalled (a busy Mac: "returned nothing for",
and a tap in that restart is ignored, as a second quick one is) runs once more, said so. Exits 1 when a verdict fails."""
import importlib.util, os, re, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("desktop_live", os.path.join(HERE, "live.py"))
live = importlib.util.module_from_spec(_spec); _spec.loader.exec_module(live)
client, verdict, streams, vd_lines, said = live.client, live.verdict, live.streams, live.vd_lines, live.said

ENV = {"SILL_TEST_DISPLAYS": live.VD_STOPS, "SILL_TEST_VIRTUAL_DESKTOP": "1", "SILL_TEST_VD_GRACE": "3"}
ROOM = ["--fps=60", "--panel=1133x744", "--room=1133x744"]
IPAD = ["desktop", *ROOM, "--device=iPad mini"]
IPHONE = ["none", "--no-select", "--fps=60", "--panel=935x567", "--room=935x567", "--device=iPhone Duo"]
GONE = "Virtual Desktop: the devices that showed it have been gone for 3 s; removed it. (TEST ONLY: none was made.)"


def step(*times):
    """The Desktop button's taps: with two screens, main → DELL → the Virtual Desktop → main."""
    return [f"--next-display@{t:g}" for t in times]


class Host(live.Host):
    """live.py's host, which says whether the software encoder stalled in a case (main runs that one once more)."""
    def stop(self):
        super().stop()
        if self.all(r"^Encoder .* returned nothing for"): live.busy = True


def made(h, after=0.0, before=1e9): return [(round(t, 1), l) for t, w, l in vd_lines(h, after, before) if w == "made"]
def gone(h, after=0.0, before=1e9): return [(round(t, 1), l) for t, w, l in vd_lines(h, after, before) if w == "removed"]


def main(out):
    os.makedirs(out, exist_ok=True)
    for case in (one, two, drops, silent, only_while_shown, waits_for_it, monitor, apps):
        before, live.busy = len(live.verdicts), False
        case(out)
        if live.busy and not all(ok for ok, _ in live.verdicts[before:]):
            print(f"note {case.__name__}: its encoder stalled on a busy Mac; once more", flush=True)
            del live.verdicts[before:]
            case(out)
    failed = [w for ok, w in live.verdicts if not ok]
    print(f"{len(live.verdicts) - len(failed)} of {len(live.verdicts)} verdicts held")
    return 0 if not failed else 1


def one(out):
    lock = os.path.join(out, "stays.lock"); open(lock, "w").write("0")
    h = Host(out, "stays", {**ENV, "SILL_TEST_LOCKED_FILE": lock}, args=["--virtual-desktop"])
    try:
        # The client is 1 s behind the host's clock. Onto it at 3; away at 5, back at 11; nothing streams from 13, back at 19;
        # away at 21; locked 23 to 28; gone at 33.
        a, _ = client(h, out, "stays-a", 32, IPAD + step(1, 2, 4, 9.5, 10) + ["--pick=none@12", "--pick=desktop@18"] + step(20), 1)
        h.at(23); open(lock, "w").write("1")
        h.at(28); open(lock, "w").write("0")
        a.join()
        h.at(38)
    finally:
        h.stop()
    first = made(h, 2, 5)
    verdict(len(first) == 1, f"stays: made (said) as the iPad steps onto it: {first or said(h, 2, 5)}")
    seen = [x[1] for x in streams(h, 2, 12.9)]
    verdict("Built-in Retina Display" in seen[1:] and seen[-1:] == ["Virtual Desktop"], f"stays: away to the main display for 5 s, and back on it: {seen}")
    verdict(not gone(h, 0, 32.9) and len(made(h)) == 1,
            f"stays: the same display through a step away, 5 s of nothing streaming and a lock, 28 s in all: {said(h, 5, 32.9)}")
    verdict(not h.all(r"^Virtual Desktop: kept while this Mac is locked"), "stays: no kept-while-locked line: no wait runs for a device that is connected")
    end = gone(h, 32.9, 38)
    verdict(len(end) == 1 and end[0][1] == GONE and 35.3 <= end[0][0] <= 37.5, f"stays: the iPad gone: removed 3 s later, in its words: {end or said(h, 32.9, 38)}")


def two(out):
    h = Host(out, "stays-late", ENV, args=["--virtual-desktop"])
    try:
        # The iPad on it at 3, away at 5, gone at 13; the iPhone from 8 to 20.
        a, _ = client(h, out, "stays-late-a", 12, IPAD + step(1, 2, 4), 1)
        b, _ = client(h, out, "stays-late-b", 12, IPHONE, 8)
        a.join(); b.join()
        h.at(21)
    finally:
        h.stop()
    end = gone(h)
    verdict(len(end) == 1 and end[0][1] == GONE and 15.3 <= end[0][0] <= 17.5,
            f"two: the iPhone never showed it: the iPad gone, removed 3 s later: {end or said(h)}")
    h2 = Host(out, "stays-both", ENV, args=["--virtual-desktop"])
    try:
        # The iPhone there from 1.5 to 20; the iPad on it at 4, gone at 9.
        a, _ = client(h2, out, "stays-both-a", 8, IPAD + step(2, 3) + step(5), 1)
        b, _ = client(h2, out, "stays-both-b", 18.5, IPHONE, 1.5)
        a.join(); b.join()
        h2.at(25)
    finally:
        h2.stop()
    end = gone(h2)
    verdict(len(made(h2)) == 1 and len(end) == 1 and end[0][1] == GONE and 22.3 <= end[0][0] <= 24.5,
            f"two: the iPhone saw it too: it stays for it, and goes 3 s after it left: {end or said(h2)}")


def drops(out):
    remote = os.path.join(out, "stays.remote"); os.makedirs(remote, exist_ok=True); os.chmod(remote, 0o700)
    h = Host(out, "stays-drops", {**ENV, "SILL_TEST_REMOTE_DIR": remote, "SILL_TEST_REQUIRE_PAIRING": "0"}, args=["--pairing", "--virtual-desktop"])
    ident = os.path.join(out, "stays.id")
    tls = ["--tls", f"--identity={ident}", "--device=Paired iPad"]
    try:
        h.at(1.0)
        link = next((re.search(r"(sill://pair\S+)", l).group(1) for _, l in h.lines if re.search(r"sill://pair\S+", l)), None)
        if link:
            pair = subprocess.run([sys.executable, "-I", live.CLIENT, h.port, "2", "none", f"--pair-url={link}", f"--identity={ident}", "--device=Paired iPad"],
                                  capture_output=True, text=True, timeout=30, env={**os.environ, **live.BASE_ENV})
            open(os.path.join(out, "stays-pair.client.log"), "w").write(pair.stdout + pair.stderr)
        # On it at about 7.5, away at 8.5, dropped at 10.5; back from 12 to 20, looking at what the Desktop shows; gone.
        a, _ = client(h, out, "stays-drops-a", 5.5, ["desktop", *ROOM, *tls, *step(1.5, 2.5, 3.5)], 5)
        a.join()
        left = live.time.time() - h.start
        b, rb = client(h, out, "stays-drops-b", 8, ["desktop", *ROOM, *tls], left + 1.5)
        b.join()
        back = live.time.time() - h.start
        h.at(back + 5)
    finally:
        h.stop()
    verdict(bool(link) and len(made(h)) == 1, f"drops: a paired iPad on it, once made: {made(h) or said(h)}")
    end = gone(h)
    verdict(not streams(h, left + 1, back) or streams(h, left + 1, back)[-1][1] != "Virtual Desktop", f"drops: back, it shows another stop: {streams(h, left + 1, back)}")
    verdict(len(end) == 1 and end[0][1] == GONE and back + 1.8 <= end[0][0] <= back + 4.5,
            f"drops: back 1.5 s later on another connection, it holds it still; gone for good at {back:.1f}: removed 3 s after: {end or said(h)}")


def silent(out):
    remote = os.path.join(out, "silent.remote"); os.makedirs(remote, exist_ok=True); os.chmod(remote, 0o700)
    h = Host(out, "stays-silent", {**ENV, "SILL_TEST_REMOTE_DIR": remote, "SILL_TEST_REMOTE_ORIGIN": "vpn"}, args=["--remote", "--virtual-desktop"])
    ident = os.path.join(out, "silent.id")
    door = None
    try:
        for _ in range(50):
            h.at(live.time.time() - h.start + 0.1)
            door = next((m for _, l in list(h.lines) for m in [re.match(r"Remote access for this run on port (\d+) .*Pair with .* or (sill://pair\S+)$", l)] if m), None)
            if door: break
        if door:
            pair = subprocess.run([sys.executable, "-I", live.CLIENT, door.group(1), "1", "none", f"--identity={ident}", f"--pair-url={door.group(2)}"],
                                  capture_output=True, text=True, timeout=30, env={**os.environ, **live.BASE_ENV})
            open(os.path.join(out, "silent-pair.client.log"), "w").write(pair.stdout + pair.stderr)
            # On it 2 s into its session, away at 5; from 6 it neither reads nor pings; the client itself would stay until 30.
            h.port = door.group(1)
            a, _ = client(h, out, "stays-silent-a", 30, IPAD + ["--tls", f"--identity={ident}"] + step(1, 2, 5) + ["--stop-ping@6", "--stop-read@6"],
                          live.time.time() - h.start + 0.5)
            a.join()
    finally:
        h.stop()
    end, dropped = gone(h), h.all(r"^Client silent for \d+ s, dropping")
    verdict(bool(door) and len(made(h)) == 1 and len(dropped) == 1, f"silent: a paired iPad at the remote door, on it once, dropped as silent: {made(h) or said(h)} {dropped}")
    verdict(len(dropped) == 1 and len(end) == 1 and end[0][1] == GONE and dropped[0][0] + 1.8 <= end[0][0] <= dropped[0][0] + 4.5,
            f"silent: a device the Mac drops holds it no more: gone 3 s after that: {end or said(h)}")


def only_while_shown(out):
    h = Host(out, "only-shown", ENV, args=["--virtual-desktop", "--virtual-desktop-only-while-shown"])
    try:
        # On it at 3, away at 7; back on it at 14, gone at 18.
        a, _ = client(h, out, "only-shown-a", 17, IPAD + step(1, 2, 6, 12, 13), 1)
        a.join()
        h.at(23)
    finally:
        h.stop()
    verdict(bool(h.all(r"^The Virtual Desktop goes when no device shows it, for this run, though its device stays connected\.$")), "the switch on: the CLI says so")
    ends = gone(h)
    words = "Virtual Desktop: no device has shown it for 3 s; removed it. (TEST ONLY: none was made.)"
    verdict(len(ends) == 2 and ends[0][1] == words and 9.3 <= ends[0][0] <= 11.8 and ends[1][1] == words and 20.3 <= ends[1][0] <= 22.8 and len(made(h)) == 2,
            f"the switch on: gone 3 s after the step away though the iPad stays, made again as it is back, and gone after it left: {ends or said(h)}")


def waits_for_it(out):
    h = Host(out, "stays-rate", ENV, args=["--virtual-desktop"])
    try:
        # The iPad (its screen 60 Hz) on it at 3, away at 5; the iPhone (120 Hz) from 7 to 24; the iPad back on it at 13.
        a, _ = client(h, out, "stays-rate-a", 23, IPAD + ["--screen=1488x2266@2:60Hz"] + step(1, 2, 4, 11.5, 12), 1)
        b, _ = client(h, out, "stays-rate-b", 17, IPHONE + ["--screen=2007x2853@3:phone:120Hz"], 7)
        a.join(); b.join()
    finally:
        h.stop()
    first = made(h, 2, 6)
    verdict(len(first) == 1 and " at 60 Hz" in first[0][1], f"waits: made at the iPad's 60 Hz: {first or said(h, 2, 6)}")
    verdict(not gone(h, 5, 12.5), f"waits: a 120 Hz iPhone joins while no device shows it: nothing goes, no window moves: {gone(h, 5, 12.5)}")
    up, again = gone(h, 12.5, 24), made(h, 12.5, 24)
    verdict(len(up) == 1 and up[0][1].startswith("Virtual Desktop: 120 Hz from now on") and len(again) == 1 and " at 120 Hz" in again[0][1],
            f"waits: the iPad on it again: made again at 120 Hz: {up} {again or said(h, 12.5, 24)}")

    h2 = Host(out, "stays-size", {**ENV, "SILL_TEST_VD_STEPS": "switch-refused"}, args=["--virtual-desktop"])
    try:
        # On it at 3; turned at 6 (refused, back at its size); away at 11, back at 14; gone at 24.
        c, _ = client(h2, out, "stays-size-c", 23, IPAD + step(1, 2) + ["--view-after=744x1133,744x1133@5"] + step(10, 12.5, 13), 1)
        c.join()
    finally:
        h2.stop()
    verdict(len(made(h2, 2, 13)) == 1 and not gone(h2, 0, 13.5), f"waits: a turn refused in place: it stays at its size, away from it too: {said(h2, 2, 13.5)}")
    refit = gone(h2, 13.5, 24)
    again = made(h2, 13.5, 24)
    verdict(len(refit) == 1 and refit[0][1].startswith("Virtual Desktop: it should have another size since it was made; removed it: the next one is made at that size.")
            and len(again) == 1 and "800×1218 pt" in again[0][1] and again[0][0] - refit[0][0] >= 2.9,
            f"waits: back on it: made again at the turned size, once: {refit} {again or said(h2, 13.5, 24)}")


def monitor(out):
    path = os.path.join(out, "stays-displays.txt")
    open(path, "w").write("real\n")
    h = Host(out, "stays-monitor", {**ENV, "SILL_TEST_DISPLAYS": "LG FULL HD:1920x1080@1:60:0,0", "SILL_TEST_VD_STEPS": "main", "SILL_TEST_HEADLESS": path},
             args=["--virtual-desktop"])
    try:
        # On it at 3, back on the LG's stop at 5; the LG gone at 7 and back at 12; the iPad gone at 20.
        a, _ = client(h, out, "stays-monitor-a", 19, IPAD + step(2, 4), 1)
        h.at(7); open(path, "w").write("# no screen\n")
        h.at(12); open(path, "w").write("real\n")
        a.join()
    finally:
        h.stop()
    lone = h.all(r"^Virtual Desktop: no real screen works now; it is this Mac's only display until one does\.", 6.9, 9)
    kept = h.all(r"^Virtual Desktop: a real screen works again; Sill's display stays as the Virtual Desktop, whose device is still connected\.", 12, 17)
    verdict(len(lone) == 1 and len(kept) == 1, f"monitor: gone and back while the iPad looks at its stop: the Virtual Desktop again: {lone} {kept or said(h, 6, 17)}")
    verdict(len(made(h, 0, 19.5)) == 1 and not gone(h, 0, 19.5) and not h.all(r"^Headless display: .*removed", 0, 19.5),
            f"monitor: the same display all along: {said(h, 0, 19.5)}")


def apps(out):
    notes = "Notes:closed:1100x700@200,150:3;wait=6"
    h = Host(out, "stays-apps", {**ENV, "SILL_TEST_VD_APPS": notes}, args=["--virtual-desktop"])
    try:
        # On it at 3; Notes opened there at 5, its window at 8; the iPad on the main display from 6.
        a, _ = client(h, out, "stays-apps-a", 11, IPAD + step(1, 2) + ['--raw7={"bundleID":"me.saffer.sill.test.notes"}@4'] + step(5), 1)
        a.join()
    finally:
        h.stop()
    opening = h.all(r"^Virtual Desktop: opening Notes there for iPad mini", 4.5, 6)
    there = h.all(r"^Desktop: Notes's window is on (Built-in Retina Display|the main display) already; brought forward for iPad mini", 7.5, 9.5)
    verdict(len(opening) == 1 and len(there) == 1 and not h.all(r"^Virtual Desktop: Notes's window moved onto it"),
            f"apps: opened on it, its window comes once the iPad looks at the main display: there, not on the Virtual Desktop: {opening} {there or h.all(r'Notes', 4, 12)}")


if __name__ == "__main__":
    if len(sys.argv) != 2: raise SystemExit(__doc__)
    sys.exit(main(sys.argv[1]))
