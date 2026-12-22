#!/usr/bin/env python3
"""TEST ONLY: what a Mac says of its Ethernet, as a device reads it, on loopback test hosts (Noah, 2026-12-22: "Sill should
prefer Ethernet by itself"). The address is said by SILL_TEST_ETHERNET's script, so nothing of this Mac's own network is
read, and nothing of it is ever changed: 127.0.0.1 stands for its Ethernet, coming and going on cue.

Host A (`--pairing`, registered under the test type _silltest._tcp, which no device looks for) says none, then 127.0.0.1,
none again, and 127.0.0.1 again; `dns-sd -L` watches its Bonjour record as a device's browser does, and a test client pairs
by its link:

- before: the record as every device knows it, `r`, `p` and `v`, with no `e`; while it is said, `e` too, within a second;
  then none again; each time under a fresh tag;
- `e` opens to 127.0.0.1 and the home door's own port with the paired device's key, and to nothing with another key, or
  under another record's tag;
- a session at the place it says is told that it came in on this Mac's Ethernet (kind 16's `cameInOn`), one while it says
  none is told nothing;
- Sill.app's log lines for both, on the test host.

Host B says it from its start, before it has a port or a registration, as a docked Mac's Sill does: the record carries it once
Bonjour has the service, with the port, under the name it asked for, registered once.

Host C says nothing: no `e`, no line, no `cameInOn`: a Mac as it was.

Then the dial itself, as StreamClient makes one: the address's bytes with an interface, for 127.0.0.1 and for a link-local
address (lo0's own fe80::1), against a socket here.

    Scripts/ethernet-check/live.py OUT

Needs .build/release/SillHost. Exits 1 when a verdict fails."""
import importlib.util, json, os, re, socket, subprocess, sys, threading, time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
    return m


privacy = load("privacy_live", os.path.join(ROOT, "Scripts/privacy-check/live.py"))
Host, client, verdict = privacy.Host, privacy.client, privacy.verdict
TYPE = "_silltest._tcp"
SAID, GONE, AGAIN = 10.0, 20.0, 30.0


class Record:
    """A test host's Bonjour record, as `dns-sd -L` hears it: each (seconds in, {key: value}) as it changes."""
    def __init__(self, host):
        self.host = host; self.seen = []; self.lines = []
        self.p = subprocess.Popen(["dns-sd", "-L", f"Sill test {host.p.pid}", TYPE, "local"], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, bufsize=1)
        threading.Thread(target=self._read, daemon=True).start()

    def _read(self):
        for line in self.p.stdout:
            self.lines.append(f"{self.host.now():8.3f} {line.rstrip()}")
            pairs = dict(re.findall(r"(?:^|\s)([a-z]{1,2})=(\S*)", line))
            if "r" in pairs and (not self.seen or self.seen[-1][1] != pairs): self.seen.append((self.host.now(), pairs))

    def at(self, t):
        """The record as it was `t` seconds in."""
        return next((pairs for when, pairs in reversed(self.seen) if when <= t), None)

    def stop(self, out, label):
        self.p.terminate(); self.p.wait(5)
        open(os.path.join(out, label + ".record.log"), "w").write("\n".join(self.lines) + "\n")


def tool(out):
    exe = os.path.join(out, "ethernet")
    files = ["Sources/StreamProtocol/EthernetTXT.swift", "Sources/StreamProtocol/Pairing.swift", "Scripts/ethernet-check/main.swift"]
    subprocess.run(["swiftc", "-O", *[os.path.join(ROOT, f) for f in files], "-o", exe], check=True)
    return lambda *args: subprocess.run([exe, *args], capture_output=True, text=True, timeout=10).stdout.strip()


def session(host, out, label, at, ident, port):
    client(host, out, label, at, 2, port=port, args=("none", "--tls", f"--identity={ident}")).join()
    log = open(os.path.join(out, label + ".client.log")).read()
    return log, re.findall(r" in=(\S+)", log)


def saying(out, run):
    remote = os.path.join(out, "remote"); os.makedirs(remote, exist_ok=True); os.chmod(remote, 0o700)
    h = Host(out, "said", {"SILL_TEST_REMOTE_DIR": remote, "SILL_TEST_SERVICE_TYPE": TYPE,
                           "SILL_TEST_ETHERNET": f"none@0,127.0.0.1@{SAID:g},none@{GONE:g},127.0.0.1@{AGAIN:g}"}, args=("--pairing",))
    record = Record(h)
    try:
        rx = re.compile(r"(sill://pair\S+)")
        h.wait_for(rx.pattern, timeout=5)
        url = next((m.group(1) for _, l in h.lines for m in [rx.search(l)] if m), None)
        if url is None: verdict(False, "the host printed no pairing link"); return
        ident = os.path.join(out, "identity"); os.makedirs(ident, exist_ok=True)
        client(h, out, "pair", h.now() + 0.2, 1, args=("none", f"--identity={ident}", f"--pair-url={url}"), port=h.port).join()
        verdict("PAIR ok" in open(os.path.join(out, "pair.client.log")).read(), "a test device paired by the link")
        key = json.load(open(os.path.join(ident, "mac.json")))["recognitionKey"]
        h.at(SAID - 1)
        before = record.at(h.now())
        verdict(before is not None and set(before) >= {"r", "p"} and "e" not in before, f"before: the record every device knows, {sorted(before or {})}, and no e")
        h.at(SAID + 2)
        during = record.at(h.now()) or {}
        when = next((t for t, p in record.seen if "e" in p), None)
        verdict("e" in during and when is not None and when - SAID < 1.5, f"said {when - SAID:.2f} s after it came" if when else "never said")
        verdict({k: v for k, v in during.items() if k not in ("e", "r")} == {k: v for k, v in (before or {}).items() if k != "r"} and during.get("r") != (before or {}).get("r"),
                "the rest of the record as it was, under a fresh tag")
        e, r = during.get("e", ""), during.get("r", "")
        opened = run("open", key, r, e)
        verdict(opened == f"7f000001 {h.port} - not usable loopback", f"the paired device's key opens it: 127.0.0.1 at the home door's port {h.port} ({opened}); "
                "a real device takes no loopback address")
        verdict(run("open", "A" * 43, r, e) == "none", "another key opens nothing")
        verdict(run("open", key, (before or {}).get("r", ""), e) == "none", "nor this key under another record's tag")
        verdict("127" not in e and len(e) == 30, f"30 characters that show no address: {e}")
        log, said = session(h, out, "ethernet", h.now() + 0.2, ident, h.port)
        verdict("LIST" in log.upper() and set(said) == {"ethernet"}, f"a session at the place it says is told it came in on this Mac's Ethernet: in={sorted(set(said))}")
        h.at(GONE + 2)
        after = record.at(h.now()) or {}
        gone = next((t for t, p in record.seen if t > GONE and "e" not in p), None)
        verdict("e" not in after and gone is not None and gone - GONE < 1.5, f"gone from the record {gone - GONE:.2f} s after it went" if gone else "still said after it went")
        log, said = session(h, out, "gone", h.now() + 0.2, ident, h.port)
        verdict("LIST" in log.upper() and said == [], f"a session while it says none is told nothing: in={said}")
        h.at(AGAIN + 2)
        again = record.at(h.now()) or {}
        verdict("e" in again and again["e"] != e and run("open", key, again.get("r", ""), again["e"]) == opened, "back: said again, under another tag, the same place")
        lines = [l for _, l in h.lines if l.startswith("Ethernet: ")]
        verdict(lines == ["Ethernet: devices come in on test (127.0.0.1) first, not on this Mac’s Wi\u2011Fi.",
                          "Ethernet: this Mac no longer has it beside its Wi\u2011Fi; devices come in as they find it.",
                          "Ethernet: devices come in on test (127.0.0.1) first, not on this Mac’s Wi\u2011Fi."], f"the log's lines: {len(lines)}")
    finally:
        record.stop(out, "said"); h.stop()


def early(out, run):
    remote = os.path.join(out, "remote-early"); os.makedirs(remote, exist_ok=True); os.chmod(remote, 0o700)
    h = Host(out, "early", {"SILL_TEST_REMOTE_DIR": remote, "SILL_TEST_SERVICE_TYPE": TYPE, "SILL_TEST_ETHERNET": "127.0.0.1"}, args=("--pairing",))
    record = Record(h)
    try:
        rx = re.compile(r"(sill://pair\S+)")
        h.wait_for(rx.pattern, timeout=5)
        url = next((m.group(1) for _, l in h.lines for m in [rx.search(l)] if m), None)
        ident = os.path.join(out, "identity-early"); os.makedirs(ident, exist_ok=True)
        client(h, out, "pair-early", h.now() + 0.2, 1, args=("none", f"--identity={ident}", f"--pair-url={url}"), port=h.port).join()
        key = json.load(open(os.path.join(ident, "mac.json")))["recognitionKey"]
        h.at(max(h.now(), 6))
        now = record.at(h.now()) or {}
        opened = run("open", key, now.get("r", ""), now.get("e", ""))
        registered = [l for _, l in h.lines if l.startswith("Test service registered as")]
        verdict(opened.startswith(f"7f000001 {h.port} "), f"said from the start: in the record with the port the listener got ({opened}), {len(record.seen)} records seen")
        verdict(len(registered) == 1 and f'"Sill test {h.p.pid}"' in registered[0], f"registered once, under its own name: {registered}")
    finally:
        record.stop(out, "early"); h.stop()


def silent(out):
    remote = os.path.join(out, "remote-b"); os.makedirs(remote, exist_ok=True); os.chmod(remote, 0o700)
    h = Host(out, "silent", {"SILL_TEST_REMOTE_DIR": remote, "SILL_TEST_SERVICE_TYPE": TYPE}, args=("--pairing",))
    record = Record(h)
    try:
        rx = re.compile(r"(sill://pair\S+)")
        h.wait_for(rx.pattern, timeout=5)
        url = next((m.group(1) for _, l in h.lines for m in [rx.search(l)] if m), None)
        ident = os.path.join(out, "identity-b"); os.makedirs(ident, exist_ok=True)
        client(h, out, "pair-b", h.now() + 0.2, 1, args=("none", f"--identity={ident}", f"--pair-url={url}"), port=h.port).join()
        log, said = session(h, out, "silent", h.now() + 0.2, ident, h.port)
        h.at(max(h.now(), 7))
        seen = [p for _, p in record.seen]
        verdict(bool(seen) and all("e" not in p for p in seen) and said == [] and not [l for _, l in h.lines if l.startswith("Ethernet")],
                f"a Mac with none beside its Wi-Fi: no e in {len(seen)} records, no line, a session told nothing (in={said})")
    finally:
        record.stop(out, "silent"); h.stop()


def dials(run):
    lo = socket.if_nametoindex("lo0")
    for family, address, raw in [(socket.AF_INET, ("127.0.0.1", 0), "7f000001"),
                                 (socket.AF_INET6, ("fe80::1", 0, 0, lo), "fe80" + "00" * 13 + "01")]:
        s = socket.socket(family, socket.SOCK_STREAM); s.bind(address); s.listen(4)
        port = s.getsockname()[1]
        threading.Thread(target=lambda: [s.accept() for _ in range(1)], daemon=True).start()
        said = run("dial", raw, str(port))
        verdict(said.startswith("ready to "), f"dialled as the app dials it, {address[0]}: {said}")
        s.close()
    said = run("dial", "7f000001", "1")
    verdict(said.startswith(("waiting", "failed")), f"a port where nothing listens is refused at once, so the row as listed follows: {said}")


def main(out):
    os.makedirs(out, exist_ok=True)
    run = tool(out)
    saying(out, run)
    early(out, run)
    silent(out)
    dials(run)
    bad = [w for ok, w in privacy.verdicts if not ok]
    print(f"{len(privacy.verdicts) - len(bad)} of {len(privacy.verdicts)} verdicts hold")
    return 1 if bad else 0


if __name__ == "__main__":
    if len(sys.argv) != 2: print(__doc__); sys.exit(64)
    sys.exit(main(os.path.abspath(sys.argv[1])))
