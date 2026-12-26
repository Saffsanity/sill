#!/usr/bin/env python3
"""TEST ONLY: High Frame Rate Away on a session that counts as away (#561; Noah, 2026-12-22), measured on one loopback test
host: what the device's rule asks for with the switch off and on, and what the Mac makes of it.

The rates sent are the device's own rule's: main.swift here, built with the app's StreamFrameRate.swift, says what an
iPad Pro's 120 Hz screen asks for through a VPN. A synthetic host (`--remote --virtual-desktop`, the software encoder, no
router, no screen, 127.0.0.1 alone) whose remote door counts loopback as a VPN (SILL_TEST_REMOTE_ORIGIN=vpn) pairs a test
client by its link and serves it a session through that door. The software encoder may stream 120 (SILL_TEST_SOFTWARE_ENCODER=120),
and what the host heard and what it makes of it are read from its own word for Stats for Nerds (kind 58: the rate asked, what
holds it) and from the rate its stream runs at. The Virtual Desktop (said, never made: SILL_TEST_VIRTUAL_DESKTOP) is at 120 Hz
throughout (2026-12-23):

- the switch off: 60 asked for, a stream at 60, and the Mac says this connection is away;
- turned on: 120 asked for, the stream at 120;
- the Mac's Frame Rate set to 60: 60, held by the limit, whatever the device asks for; back to 120: 120;
- Low Power Mode on: 60 asked for with the switch still on: 60; off again: 120;
- the switch off again: 60.

    Scripts/away-rate-check/live.py OUT

Needs .build/release/SillHost. Exits 1 when a verdict fails."""
import importlib.util, os, re, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
    return m


privacy = load("privacy_live", os.path.join(ROOT, "Scripts/privacy-check/live.py"))
desktop = load("desktop_live", os.path.join(ROOT, "Scripts/desktop-check/live.py"))
Host, client, verdict = privacy.Host, privacy.client, privacy.verdict
ENV = {"SILL_TEST_REMOTE_ORIGIN": "vpn", "SILL_TEST_DISPLAYS": desktop.VD_STOPS, "SILL_TEST_VIRTUAL_DESKTOP": "1",
       "SILL_TEST_VD_GRACE": "5", "SILL_TEST_LOCK_IGNORE_MAC": "1", "SILL_TEST_SOFTWARE_ENCODER": "120"}


def rule(out):
    """The device's rule as a program: (low power, switch on) → the rate asked for through a VPN on a 120 Hz screen."""
    exe = os.path.join(out, "rate")
    files = ["Sources/StreamProtocol/StreamRate.swift", "Sources/StreamProtocol/HostSettings.swift", "iOSClient/RemoteRoute.swift",
             "iOSClient/StreamFrameRate.swift", "Scripts/away-rate-check/main.swift"]
    subprocess.run(["swiftc", "-O", *[os.path.join(ROOT, f) for f in files], "-o", exe], check=True)
    return lambda low, on, route="vpn": int(subprocess.run([exe, "120", "low" if low else "full", route, "on" if on else "off"],
                                                           capture_output=True, text=True, check=True).stdout)


def main(out):
    os.makedirs(out, exist_ok=True)
    asks = rule(out)
    off, on, low = asks(False, False), asks(False, True), asks(True, True)
    verdict((off, on, low, asks(False, False, "home")) == (60, 120, 60, 120),
            f"the device's rule through a VPN: {off} with the switch off, {on} on, {low} on in Low Power Mode; {asks(False, False, 'home')} at home")
    remote = os.path.join(out, "remote"); os.makedirs(remote, exist_ok=True); os.chmod(remote, 0o700)
    h = Host(out, "away-rate", {**ENV, "SILL_TEST_REMOTE_DIR": remote}, args=("--remote", "--virtual-desktop"), want_ports=2)
    try:
        rx = re.compile(r"^Remote access for this run on port (\d+) .*Pair with .* or (sill://pair\S+)$")
        h.wait_for(rx.pattern, timeout=5)
        m = next((rx.match(l) for _, l in h.lines if rx.match(l)), None)
        if m is None or m.group(1) not in h.ports:
            verdict(False, f"the remote door's port and link ({m and m.group(1)}, listening {h.ports})"); return 1
        port, url = m.group(1), m.group(2)
        ident = os.path.join(out, "identity"); os.makedirs(ident, exist_ok=True)
        client(h, out, "pair", h.now() + 0.2, 1, args=("none", f"--identity={ident}", f"--pair-url={url}"), port=port).join()
        verdict("PAIR ok" in open(os.path.join(out, "pair.client.log")).read(), "paired by the link at the remote door")
        t = h.now() + 0.5
        # Onto the Virtual Desktop at 1 and 2 s; the switch on at 7; the Mac's Frame Rate 60 at 10 and 120 at 13; Low Power
        # Mode on at 16 and off at 19; the switch off at 22; gone at 25.
        client(h, out, "away", t, 25, port=port, args=(
            "desktop", "--tls", f"--identity={ident}", "--device=iPad Pro", "--panel=1133x744", "--room=1133x744", "--nerd-stats", f"--fps={off}",
            "--next-display@1", "--next-display@2", f"--fps-after={on}@7", "--set=maxFPS=60@10", "--set=maxFPS=120@13",
            f"--fps-after={low}@16", f"--fps-after={on}@19", f"--fps-after={off}@22")).join()
        h.at(h.now() + 1)
    finally:
        h.stop()
    log = open(os.path.join(out, "away.client.log")).read()
    away = re.findall(r"away=h:\S+,a:(\d+)/\S+,this=(\d),run=(\d)", log)
    verdict(bool(away) and all(a[1:] == ("1", "1") for a in away), f"the Mac says this connection is away and runs its away quality: {sorted(set(away))}")
    verdict(bool(h.all(r"through your VPN")), "… and its log says it came through a VPN")

    said_rates = [(float(at), asked, by) for at, asked, by in re.findall(r"macStats rate at ([\d.]+)s: asked=(\S+) heldBy=(\S+)", log)]

    def heard(at):
        """What the Mac says of the rate `at` the client's seconds (a line is printed at each change)."""
        seen = [x for x in said_rates if x[0] <= at]
        return seen[-1][1:] if seen else None

    def rates(a, b):
        return [x[3] for x in desktop.streams(h, t + a, t + b) if x[1] == "Virtual Desktop"]
    made = [l for _, k, l in desktop.vd_lines(h, t, t + 6.5) if k == "made"]
    verdict(len(made) == 1 and "at 120 Hz" in made[0] and rates(0, 7)[-1:] == [off] and heard(6.5) == (str(off), "None"),
            f"the switch off: {off} asked for and streamed, the Virtual Desktop at 120 Hz: {heard(6.5)} {rates(0, 7)} {made or desktop.said(h, t, t + 7)}")
    for a, b, want, says, what in [(7, 10, on, (str(on), "None"), "turned on: 120 asked for and taken"),
                                   (10, 13, 60, (str(on), "limit"), "the Mac's Frame Rate set to 60 holds it"),
                                   (13, 16, on, (str(on), "None"), "… and back at 120 lets it go"),
                                   (16, 19, low, (str(low), "None"), "Low Power Mode holds it with the switch on"),
                                   (19, 22, on, (str(on), "None"), "… and off again: 120"),
                                   (22, 25, off, (str(off), "None"), "the switch off again: 60")]:
        got = rates(a, b)
        verdict(got == [want] and heard(b - 0.2) == says, f"{what}: {got} fps, the Mac says {heard(b - 0.2)}")
    verdict(not h.all(r"^Virtual Desktop: .* Hz (now|from now)"), "the Virtual Desktop's own rate never changed")
    failed = [w for ok, w in privacy.verdicts if not ok]
    print(f"{len(privacy.verdicts) - len(failed)} of {len(privacy.verdicts)} verdicts held")
    return 0 if not failed else 1


if __name__ == "__main__":
    if len(sys.argv) != 2: raise SystemExit(__doc__)
    sys.exit(main(sys.argv[1]))
