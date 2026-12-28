#!/usr/bin/env python3
"""TEST ONLY: what a new person picked in the first-time setup, on its way to a Mac (SetupCarry; docs/first-run-setup-plan.md), on
three loopback test hosts with --pairing (Require pairing off), the software encoder, no router, no screen: SILL_TEST_DISPLAYS' two stops,
the Virtual Desktop only said (SILL_TEST_VIRTUAL_DESKTOP), and SILL_TEST_UNCHOSEN standing for what Sill for Mac never saved. The CLI
saves nothing, so what is saved is the check's (Tests/checks/setup-carry) and Noah's to see.

- Nobody chose: kind 16 says so to every device; an unpaired device's answer is refused by name and nothing is chosen; a paired
  one's is taken, its line says it is a first setup's, the frame rate and Direct Wireless it carries too are not taken, the
  Virtual Desktop is shown to it at once, and every device hears that it is chosen; another answer, off, is not taken, and said.
- The first answer is off: recorded though nothing changes, and a second device's on is not taken.
- A Mac from before (no SILL_TEST_UNCHOSEN): no kind 16 says `unchosen`, so a device sends it nothing; one that did all the same changes nothing.

    /usr/local/bin/python3 Scripts/desktop-check/setup.py OUT

Needs .build/release/SillHost, and a python3 whose TLS is 1.3 (macOS's own is not). Exits 1 when a verdict fails."""
import importlib.util, json, os, re, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("desktop_live", os.path.join(HERE, "live.py"))
live = importlib.util.module_from_spec(_spec); _spec.loader.exec_module(live)
Host, client, verdict = live.Host, live.client, live.verdict
ENV = {"SILL_TEST_DISPLAYS": live.VD_STOPS, "SILL_TEST_VIRTUAL_DESKTOP": "1", "SILL_TEST_VD_GRACE": "3", "SILL_TEST_REQUIRE_PAIRING": "0"}
IPAD = ["--fps=60", "--panel=1133x744", "--room=1133x744"]


def answer(on, t, **more):
    return f"--raw17={json.dumps({'firstSetup': True, 'token': 1, 'virtualDesktop': on, **more}, separators=(',', ':'))}@{t:g}"


def host(out, label, env):
    """A host and the identity of a device paired with it."""
    remote = os.path.join(out, label + ".remote"); os.makedirs(remote, exist_ok=True); os.chmod(remote, 0o700)
    h = Host(out, label, {**ENV, **env, "SILL_TEST_REMOTE_DIR": remote}, args=["--pairing"])
    h.at(1.0)
    link = next((re.search(r"(sill://pair\S+)", l).group(1) for _, l in h.lines if re.search(r"sill://pair\S+", l)), None)
    paired = os.path.join(out, label + ".id")
    if link:
        r = subprocess.run([sys.executable, "-I", live.CLIENT, h.port, "2", "none", f"--pair-url={link}", f"--identity={paired}", "--device=Paired iPad"],
                           capture_output=True, text=True, timeout=30, env={**os.environ, **live.BASE_ENV})
        open(os.path.join(out, label + "-pair.client.log"), "w").write(r.stdout + r.stderr)
    verdict(bool(link), f"{label}: the host printed its link")
    return h, paired


def said(result):
    """Each kind 16's word for what nobody chose, as sillclient prints it, in order; None where a state has none."""
    states = [l for l in result.get("out", "").splitlines() if "paired=" in l and "vd" in l.lower()]
    return [m.group(1) if (m := re.search(r"unchosen:([A-Za-z+]+)", l)) else None for l in states]


def nobody_chose(out):
    h, paired = host(out, "setup-open", {"SILL_TEST_UNCHOSEN": "virtualDesktop"})
    try:
        u, ru = client(h, out, "setup-u", 14, ["none", "--tls", f"--identity={os.path.join(out, 'setup-u.id')}", "--pin=none", "--device=Unpaired iPad", answer(True, 1)], 4)
        p, rp = client(h, out, "setup-p", 9, ["none", "--tls", f"--identity={paired}", *IPAD, "--device=Paired iPad", answer(True, 1, maxFPS=30, directWireless=True), answer(False, 5)], 7)
        u.join(); p.join()
    finally:
        h.stop()
    verdict(said(ru)[:1] == ["virtualDesktop"], f"open: every device hears that nobody chose: {said(ru)}")
    verdict(bool(h.all(r"^Settings from Unpaired iPad refused: virtual desktop \(only a paired device\)$")), "open: an unpaired device's answer refused, named")
    verdict(said(rp)[:1] == ["virtualDesktop"], f"open: and nothing was chosen by it: {said(rp)}")
    taken = h.all(r"^Settings from Paired iPad: (?!its first setup)")
    verdict([l for _, l in taken] == ["Settings from Paired iPad: virtual desktop off → on (its first setup)"], f"open: a paired device's taken, and only the desktop of it: {taken}")
    verdict(bool(h.all(r"^Desktop: Virtual Desktop, turned on by Paired iPad\.$")) is False, "open: not shown over the other device's stream")
    verdict(said(ru)[-1:] == ["none"] and said(rp)[-1:] == ["none"], "open: every device hears that it is chosen now")
    verdict(len(h.all(r"^Settings from Paired iPad: its first setup’s virtual desktop not taken: chosen here already\.$")) == 1 and not h.all(r"virtual desktop on → off"), "open: another answer is not taken, and said")


def alone(out):
    h, paired = host(out, "setup-alone", {"SILL_TEST_UNCHOSEN": "virtualDesktop"})
    try:
        p, rp = client(h, out, "setup-alone-p", 7, ["none", "--tls", f"--identity={paired}", *IPAD, "--device=Paired iPad", answer(True, 1)], 4)
        p.join()
    finally:
        h.stop()
    verdict(bool(h.all(r"^Desktop: Virtual Desktop, turned on by Paired iPad\.$")), "alone: the Virtual Desktop shown at once to the device it came from")


def off_first(out):
    h, paired = host(out, "setup-off", {"SILL_TEST_UNCHOSEN": "virtualDesktop"})
    try:
        p, rp = client(h, out, "setup-off-p", 7, ["none", "--tls", f"--identity={paired}", *IPAD, "--device=Paired iPad", answer(False, 1), answer(True, 4)], 4)
        p.join()
    finally:
        h.stop()
    verdict(bool(h.all(r"^Settings from Paired iPad: virtual desktop off, as it was \(its first setup\)$")) and said(rp)[-1:] == ["none"], f"off: recorded though nothing changed: {said(rp)}")
    verdict(not h.all(r"virtual desktop off → on") and len(h.all(r"not taken: chosen here already")) == 1, "off: a later on is not taken")


def before(out):
    h, paired = host(out, "setup-before", {})
    try:
        p, rp = client(h, out, "setup-before-p", 5, ["none", "--tls", f"--identity={paired}", *IPAD, "--device=Paired iPad", answer(True, 2)], 4)
        p.join()
    finally:
        h.stop()
    verdict(bool(said(rp)) and set(said(rp)) == {None}, f"before: no state says what nobody chose, so a device sends nothing: {said(rp)}")
    verdict(not h.all(r"virtual desktop off → on"), "before: and nothing changes")


def main(out):
    os.makedirs(out, exist_ok=True)
    nobody_chose(out); alone(out); off_first(out); before(out)
    failed = [w for ok, w in live.verdicts if not ok]
    print(f"{len(live.verdicts) - len(failed)} of {len(live.verdicts)} verdicts held")
    return 0 if not failed else 1


if __name__ == "__main__":
    if len(sys.argv) != 2: raise SystemExit(__doc__)
    raise SystemExit(main(sys.argv[1]))
