#!/usr/bin/env python3
"""TEST ONLY: what a 120 Hz device gets on each of a Mac's displays, and who holds it when it is less (Noah, 2026-12-22, on
his iPhone Duo: "framerates are surprisingly low? … I feel like this should be locked at 120fps no?"). Loopback test
hosts on the software encoder let run at 120 (SILL_TEST_SOFTWARE_ENCODER=120), no router, no screen; SILL_TEST_DISPLAYS' two
small stops, which it keeps up with, and the Virtual Desktop only said (SILL_TEST_VIRTUAL_DESKTOP); nothing made, moved or
captured.

- An iPhone Duo's inner screen (its viewport asks 120) on the Mac's 120 Hz display: the stream at 120, and at least 110
  frames a second out of the encoder and to the device; the Mac says nothing holds it.
- One step on, a 60 Hz monitor: 60, held by the display. One more, the Virtual Desktop: said at 120 Hz, the Desktop on it
  at 120. The picture's size changes (its bar goes): followed in place, still at 120 Hz and 120 fps.
- Its Frame Rate limit 60: 60 fps, held by the limit, the Virtual Desktop still at 120 Hz (2026-12-23). The limit 120 again:
  120 fps, the display never touched.
- On a USB 2 cable (SILL_TEST_CABLE_MBPS=480, what Noah's Duo links at with each of four cables): the device is told its
  cable, its speed and its own frames, sent and kept back; the Quality is asked as it stands, 300 Mb/s for Extreme at 120.

    Scripts/desktop-check/full-rate.py OUT

Two hosts, 27 s and 10 s. Needs .build/release/SillHost, or another build's in DESKTOP_CHECK_HOST. Exits 1 when a verdict fails."""
import importlib.util, json, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("desktop_live", os.path.join(HERE, "live.py"))
live = importlib.util.module_from_spec(_spec); _spec.loader.exec_module(live)
live.HOST = os.environ.get("DESKTOP_CHECK_HOST") or live.HOST
Host, client, verdict, streams, vd_lines, said = live.Host, live.client, live.verdict, live.streams, live.vd_lines, live.said

STOPS = "Built-in Retina Display:480x300@1:120:0,0;DELL U2723QE:480x300@1:60:480,0"
ENV = {"SILL_TEST_DISPLAYS": STOPS, "SILL_TEST_VIRTUAL_DESKTOP": "1", "SILL_TEST_VD_GRACE": "5", "SILL_TEST_SOFTWARE_ENCODER": "120"}
DUO = ["desktop", "--fps=120", "--panel=935x567", "--room=935x567", "--screen=2007x2853@3:phone:120Hz", "--device=iPhone Duo", "--nerd-stats"]


def per_second(h, key, after, before):
    """A counter of the host's [1s] lines between two times."""
    out = []
    for t, l in h.all(r"^\[1s\]", after, before):
        m = re.search(r"(?:^|\s)" + re.escape(key) + r" (\d+)", l)
        out.append(int(m.group(1)) if m else 0)
    return out


def main(out):
    os.makedirs(out, exist_ok=True)
    h = Host(out, "fullrate", ENV, args=["--virtual-desktop"])
    try:
        # The Duo from 1 s: 5 s on the 120 Hz display; the 60 Hz monitor at 7; the Virtual Desktop at 10; its bar gone at 14
        # (the panel alone, a tap on Full Screen); the limit 60 at 18, 120 at 22; gone at 26.
        a, ra = client(h, out, "fullrate-a", 25, DUO + ["--next-display@6", "--next-display@9", "--view-after=951x669@13",
                                                        "--set=maxFPS=60@17", "--set=maxFPS=120@21"], 1)
        a.join()
        h.at(27)
    finally:
        h.stop()
    text = ra.get("out", "")
    holds = [(float(t), a, b, hz) for t, a, b, hz in re.findall(r"macStats rate at ([\d.]+)s: asked=(\S+) heldBy=(\S+) displayHz=(\S+)", text)]

    def held(at):
        """What the Mac says of the rate `at` the client's seconds (a line is printed at each change)."""
        seen = [x for x in holds if x[0] <= at]
        return seen[-1][1:] if seen else None

    verdict(any("up to 120 fps (SILL_TEST_SOFTWARE_ENCODER)" in l for _, l in h.lines), "full rate: the host says its software encoder may run at 120")
    main_display = streams(h, 1, 7)
    verdict(bool(main_display) and main_display[-1][1:] == ("Built-in Retina Display", "480×300", 120), f"full rate: a 120 Hz display at 120: {main_display}")
    out_fps = per_second(h, "enc.out", 3.2, 6.9)
    sent_fps = per_second(h, "net.sent", 3.2, 6.9)
    verdict(len(out_fps) >= 2 and min(out_fps) >= 110, f"full rate: encoded a second on it: {out_fps}")
    verdict(len(sent_fps) >= 2 and min(sent_fps) >= 110, f"full rate: sent a second on it: {sent_fps}")
    verdict(held(5.9) == ("120", "None", "120"), f"full rate: the Mac says nothing holds it: {holds}")
    monitor = streams(h, 7, 10)
    verdict(bool(monitor) and monitor[-1][1] == "DELL U2723QE" and monitor[-1][3] == 60, f"full rate: a 60 Hz monitor at 60: {monitor}")
    verdict(held(8.9) == ("120", "display", "60"), f"full rate: held by the display: {holds}")
    made = vd_lines(h, 9, 14)
    verdict(len(made) == 1 and made[0][1] == "made" and " at 120 Hz" in made[0][2], f"full rate: the Virtual Desktop made (said) at 120 Hz: {made or said(h, 9, 14)}")
    on = [x for x in streams(h, 9, 14) if x[1] == "Virtual Desktop"]
    verdict(bool(on) and on[-1][3] == 120, f"full rate: the Desktop on it at 120 fps: {on}")
    verdict(held(12.9) == ("120", "None", "120"), f"full rate: nothing holds it there: {holds}")
    follow = [l for _, l in h.all(r"^Virtual Desktop: .*followed in place in \d+ ms", 14, 18)]
    again = [x for x in streams(h, 14, 18) if x[1] == "Virtual Desktop"]
    verdict(len(follow) == 1 and " at 120 Hz" in follow[0], f"full rate: its picture's size changed, followed in place at 120 Hz: {follow or said(h, 14, 18)}")
    verdict(bool(again) and again[-1][3] == 120, f"full rate: the Desktop at the new size at 120 fps: {again}")
    limited = [x for x in streams(h, 18, 22) if x[1] == "Virtual Desktop"]
    low = [l for _, l in h.all(r"^Virtual Desktop: .* Hz (now|from now)", 18, 22)]
    verdict(bool(limited) and limited[-1][3] == 60 and not low, f"full rate: the limit 60: 60 fps, the display left at 120 Hz: {limited} {low}")
    verdict(held(20.9) == ("120", "limit", "120"), f"full rate: held by the limit: {holds}")
    back = [x for x in streams(h, 22, 27) if x[1] == "Virtual Desktop"]
    high = [l for _, l in h.all(r"^Virtual Desktop: .* Hz (now|from now)", 22, 27)]
    verdict(bool(back) and back[-1][3] == 120 and not high and len(limited) == len(back) == 1,
            f"full rate: the limit 120 again: 120 fps, one restart each way, the display never touched: {back} {high}")

    h2 = Host(out, "fullrate-cable", {**ENV, "SILL_TEST_CABLE_MBPS": "480"}, args=["--virtual-desktop"])
    try:
        b, rb = client(h2, out, "fullrate-b", 8, DUO + ["--set=bitrate=150000000@3"], 1)
        b.join()
        h2.at(10)
    finally:
        h2.stop()
    text = rb.get("out", "")
    verdict(any(l == "Test cable: every device counts as on a USB cable at 480 Mb/s (SILL_TEST_CABLE_MBPS)." for _, l in h2.lines), "cable: the host says its test cable")
    extreme = [l for _, l in h2.all(r"^Streaming .* 120 fps, 300 Mbps$", 4, 9)]
    verdict(len(extreme) == 1, f"cable: Extreme at 120 asks its 300 Mb/s, one restart: {[l for _, l in h2.all(r'^Streaming', 0, 9)]}")
    said_link = re.findall(r"macStats rate at [\d.]+s: .* link=(\S+) linkMbps=(\S+) askedMbps=(\S+)", text)
    verdict(bool(said_link) and set(said_link) == {("cable", "480", "None")}, f"cable: the device is told its cable and its speed: {said_link}")
    last = re.search(r"MACSTATS \d+ received at .*; last (\{.*\})", text)
    figures = json.loads(last.group(1)) if last else {}
    verdict(figures.get("sent", 0) >= 60 and figures.get("dropped") == 0, f"cable: and its own frames, sent and kept back: {figures}")
    failed = [w for ok, w in live.verdicts if not ok]
    print(f"{len(live.verdicts) - len(failed)} of {len(live.verdicts)} verdicts held")
    return 0 if not failed else 1


if __name__ == "__main__":
    if len(sys.argv) != 2: raise SystemExit(__doc__)
    sys.exit(main(sys.argv[1]))
