#!/usr/bin/env python3
"""TEST ONLY: HDR (the host's HDRPolicy) on eight loopback test hosts, under
half a minute each, nothing made or captured. Each is a synthetic CLI host (the software encoder, no router, no screen) with
SILL_TEST_DISPLAYS' two stops, the Virtual Desktop only said (SILL_TEST_VIRTUAL_DESKTOP) and SILL_TEST_HDR: it says it can, and
encodes its test pattern in 10 bits. A device whose screen shows HDR is a client whose hello says hdr 1 (--hdr); each client
reads the profile (main, main10) from the parameter sets it was sent.

- toggles: such a device starts on the Virtual Desktop with HDR off: today's picture. HLG sent, which no Mac offers
  (a test build's device may): SDR, so nothing changes. HDR chosen (PQ): the Virtual Desktop becomes an HDR display in place,
  by way of another size since its said apps are not told of the plain change, and the picture is 10-bit, within three seconds. HLG sent then: SDR, in place, today's picture. No
  other display is said to be made and the Mac's own screens never stream in between.
- told: the same where macOS tells the apps of the plain change (SILL_TEST_VD_STEPS=color-told): one step.
- refused, untold: where macOS answers NO, or never tells the open apps: another display takes its place at once, the picture 10-bit, the main screen never streamed;
  and back to SDR another at once, in place not tried again.
- mixed: HDR chosen, an HDR device there: 10-bit. One whose hello says nothing of HDR joins: every device gets today's picture,
  the display stays, the joiner is sent no 10-bit parameter set, and both are told who is in the way. It leaves: 10-bit again.
- without: a device that can't show it, alone: today's picture on an ordinary display.
- screens: like for like, the Virtual Desktop off and HDR chosen. The first said screen is an HDR one: 10-bit from its first
  stream. A step to the second, an ordinary one: today's picture; back: 10-bit. Its High Dynamic Range turned off: today's
  picture within three seconds, the device having done nothing; on again: 10-bit.
- cannot: a host that can't (no SILL_TEST_HDR), HDR chosen: nothing said of HDR in its settings, today's picture.

    Scripts/desktop-check/hdr.py OUT

Needs .build/release/SillHost. Exits 1 when a verdict fails."""
import importlib.util, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("desktop_live", os.path.join(HERE, "live.py"))
live = importlib.util.module_from_spec(_spec); _spec.loader.exec_module(live)
Host, client, verdict = live.Host, live.client, live.verdict

ENV = {"SILL_TEST_DISPLAYS": live.VD_STOPS, "SILL_TEST_VIRTUAL_DESKTOP": "1", "SILL_TEST_VD_GRACE": "3"}
IPAD = ["desktop", "--fps=30", "--panel=1133x744", "--room=1133x744", "--start-virtual"]


def streamed(h, after=0.0, before=1e9):
    """Every start of the Desktop's stream: [(t, the stop's name, "HLG" | "PQ" | "8-bit")]."""
    out = []
    for t, l in h.all(r"^Streaming a synthetic test pattern of display", after, before):
        m = re.search(r"HDR \((HLG|PQ), 10-bit\)", l)
        out.append((round(t, 1), re.search(r"of display \d of \d \(([^)]*)\)", l).group(1), m.group(1) if m else "8-bit"))
    return out


def profiles(r): return re.findall(r"profile at [\d.]+s: (\w+)", r.get("out", ""))
def swaps(h, after=0.0, before=1e9):
    """The Virtual Desktop made anew in its own place (VirtualDesktopLife's swap): [(t, "swapped", line)]."""
    return [(t, "swapped", l) for t, l in h.all(r"^Virtual Desktop: Color changed, so an? .* took its place", after, before)] \
        + [(t, "in place", l) for t, l in h.all(r"^Virtual Desktop: Color changed, so it is an? .* display now, in place", after, before)]


def changes(h, after=0.0, before=1e9): return [w for _, w, _ in sorted(live.vd_lines(h, after, before) + swaps(h, after, before))]


def toggles(out):
    h = Host(out, "hdr-toggles", {**ENV, "SILL_TEST_HDR": "hlg@4,pq@6,hlg@14"}, args=["--virtual-desktop"])
    try:
        a, ra = client(h, out, "hdr-toggles-a", 22, [*IPAD, "--device=iPhone Duo", "--hdr", "--expect=hdr=off,hdrRunning=none,profile=main"], 1); a.join()
    finally:
        h.stop()
    s = streamed(h)
    before = streamed(h, 0, 6)
    verdict({x[1:] for x in before} == {("Virtual Desktop", "8-bit")} and changes(h, 0, 6) == ["made"] and streamed(h, 4, 6) == [],
            f"toggles: off, and HLG, not offered, turns nothing on: today's picture, no restart: {before}")
    pq = streamed(h, 6, 14)
    verdict(pq and [x[1:] for x in pq] == [("Virtual Desktop", "PQ")] and pq[0][0] <= 9 and changes(h, 6, 14) == ["in place"],
            f"toggles: PQ: in place, 10-bit from its one start: {pq} {live.said(h, 6, 14)}")
    off = streamed(h, 14)
    verdict(off and off[0][1:] == ("Virtual Desktop", "8-bit") and off[0][0] <= 17 and changes(h, 14)[:1] == ["in place"], f"toggles: HLG again: SDR, in place, today's picture: {off}")
    verdict({stop for _, stop, _ in s} == {"Virtual Desktop"}, f"toggles: the Mac's own screens never streamed: {s}")
    verdict(profiles(ra) == ["main", "main10", "main"] and "EXPECT ok" in ra.get("out", ""), f"toggles: what the device was sent: {profiles(ra)}")
    t = [x for x, _, _ in sorted(live.vd_lines(h) + swaps(h))]
    verdict(all(b - a >= 2.95 for a, b in zip(t, t[1:])), f"toggles: never two changes of the display within 3 s: {[round(x, 1) for x in t]}")


def other_ways(out):
    """The plain change told of, refused, and never told of: what is done instead, the picture the same."""
    for name, step, want, tries in (("told", "color-told", ["in place", "in place"], 0), ("refused", "color-refused", ["swapped", "swapped"], 1),
                                    ("untold", "color-untold", ["swapped", "swapped"], 1)):
        h = Host(out, "hdr-" + name, {**ENV, "SILL_TEST_HDR": "pq@4,off@12", "SILL_TEST_VD_STEPS": step}, args=["--virtual-desktop"])
        try:
            a, ra = client(h, out, f"hdr-{name}-a", 17, [*IPAD, "--device=iPhone Duo", "--hdr", "--expect=hdrWithout=none,profile=main"], 1); a.join()
        finally:
            h.stop()
        s, did = streamed(h), [w for w in changes(h) if w in ("swapped", "in place")]
        verdict(did == want and [x[2] for x in s if x[0] > 3] == ["PQ", "8-bit"], f"{name}: {want}, one start each: {did} {s}")
        verdict({stop for _, stop, _ in s} == {"Virtual Desktop"} and changes(h).count("made") == 1, f"{name}: the Mac's own screens never streamed: {s}")
        failed = [l for _, l in h.all(r"^Virtual Desktop: Color could not be changed in place")]
        verdict(len(failed) == tries, f"{name}: in place failed {tries} time(s) and is not tried again: {failed}")
        verdict(profiles(ra) == ["main", "main10", "main"] and "EXPECT ok" in ra.get("out", ""), f"{name}: what the device was sent: {profiles(ra)}")
        if name == "told":
            verdict(all(l.count("YES") == 1 for _, _, l in swaps(h)), f"told: one step: {[l for _, _, l in swaps(h)]}")


def mixed(out):
    h = Host(out, "hdr-mixed", {**ENV, "SILL_TEST_HDR": "1"}, args=["--virtual-desktop", "--hdr=hdr"])
    try:
        a, ra = client(h, out, "hdr-mixed-a", 20, [*IPAD, "--device=iPhone Duo", "--hdr", "--expect=hdr=pq,hdrRunning=pq,hdrWithout=none,profile=main10"], 1)
        b, rb = client(h, out, "hdr-mixed-b", 6, ["desktop", "--no-select", "--fps=30", "--hello=0.7.1", "--device=iPad mini",
                                                  "--expect=hdr=pq,hdrRunning=none,hdrWithout=iPad mini,profile=main"], 8)
        a.join(); b.join()
    finally:
        h.stop()
    verdict(streamed(h, 0, 8) and {x[1:] for x in streamed(h, 0, 8)} == {("Virtual Desktop", "PQ")} and changes(h, 0, 8) == ["made"],
            f"mixed: alone: 10-bit from its first stream, the display made once: {streamed(h, 0, 8)}")
    joined = streamed(h, 8, 14)
    verdict(joined and joined[-1][2] == "8-bit" and profiles(rb) == ["main"] and "EXPECT ok" in rb.get("out", ""),
            f"mixed: the iPad mini joins: today's picture for all, and nothing 10-bit was sent to it: {joined} {profiles(rb)}")
    verdict(streamed(h, 14)[-1:] and streamed(h, 14)[-1][2] == "PQ" and changes(h) .count("made") == 1, f"mixed: it leaves: 10-bit again, the display never made anew: {streamed(h, 14)}")
    verdict(profiles(ra) == ["main10", "main", "main10"] and "EXPECT ok" in ra.get("out", ""), f"mixed: what the first device was sent: {profiles(ra)}")


def without(out):
    h = Host(out, "hdr-without", {**ENV, "SILL_TEST_HDR": "1"}, args=["--virtual-desktop", "--hdr=hdr"])
    try:
        a, ra = client(h, out, "hdr-without-a", 7, [*IPAD, "--device=iPad mini", "--expect=hdr=pq,hdrRunning=none,hdrWithout=iPad mini,profile=main"], 1); a.join()
    finally:
        h.stop()
    verdict({x[1:] for x in streamed(h)} == {("Virtual Desktop", "8-bit")} and changes(h)[:1] == ["made"] and "EXPECT ok" in ra.get("out", ""),
            f"without: alone: today's picture, told why: {streamed(h)}")


def screens(out):
    h = Host(out, "hdr-screens", {**ENV, "SILL_TEST_HDR": "screen1=16@0,screen1=1@13,screen1=16@18"}, args=["--hdr=hdr"])
    try:
        a, ra = client(h, out, "hdr-screens-a", 23, ["desktop", "--fps=30", "--device=iPhone Duo", "--hdr", "--next-display@5", "--next-display@9",
                                                     "--expect=hdr=pq,hdrRunning=pq,hdrWithout=none,profile=main10"], 1); a.join()
    finally:
        h.stop()
    one, two = "Built-in Retina Display", "DELL U2723QE"
    first = streamed(h, 0, 5.5)
    verdict([x[1:] for x in first] == [(one, "PQ")], f"screens: an HDR screen: 10-bit, from its first stream: {first}")
    # The device's own clock starts at 1 s, so its steps come at about 6 and 10.
    ways = [x[1:] for x in streamed(h, 5.5, 13)]
    verdict(ways == [(two, "8-bit"), (one, "PQ")], f"screens: a step to an ordinary one, and back: {streamed(h, 5.5, 13)}")
    off, on = streamed(h, 13, 18), streamed(h, 18)
    verdict([x[1:] for x in off] == [(one, "8-bit")] and off[0][0] <= 16.5, f"screens: its High Dynamic Range off: {off}")
    verdict([x[1:] for x in on] == [(one, "PQ")] and on[0][0] <= 21.5, f"screens: and on: {on}")
    verdict(changes(h) == [], f"screens: no display made: {changes(h)}")
    verdict(bool(h.all(r"^HDR: macOS says this screen goes to 16\.00 times white: sent in PQ\.")) and bool(h.all(r"^HDR: macOS says this screen goes to 1\.00 times white: sent in SDR, as it shows\.")),
            "screens: a line for each")
    verdict(profiles(ra) == ["main10", "main", "main10", "main", "main10"] and "EXPECT ok" in ra.get("out", ""), f"screens: what the device was sent: {profiles(ra)}")


def cannot(out):
    h = Host(out, "hdr-cannot", ENV, args=["--virtual-desktop", "--hdr=hdr"])
    try:
        a, ra = client(h, out, "hdr-cannot-a", 6, [*IPAD, "--device=iPhone Duo", "--hdr", "--expect=profile=main"], 1); a.join()
    finally:
        h.stop()
    verdict({x[2] for x in streamed(h)} == {"8-bit"} and "hdr=" not in ra.get("out", "").replace("EXPECT", "") and "EXPECT ok" in ra.get("out", ""),
            f"cannot: nothing said of HDR, today's picture: {streamed(h)}")


def main(out):
    os.makedirs(out, exist_ok=True)
    for run in (toggles, other_ways, mixed, without, screens, cannot): run(out)
    failed = [w for ok, w in live.verdicts if not ok]
    print(f"{len(live.verdicts) - len(failed)} of {len(live.verdicts)} verdicts held")
    return 0 if not failed else 1


if __name__ == "__main__":
    if len(sys.argv) != 2: raise SystemExit(__doc__)
    sys.exit(main(sys.argv[1]))
