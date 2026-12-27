#!/usr/bin/env python3
"""TEST ONLY (docs/post-quantum-plan.md, step 3): the Mac's side of the post-quantum identity (QuantumDesk), against devices made
up by gate.swift, over a synthetic host's own TLS home door on 127.0.0.1.

    swift build -c release && Scripts/identity-check/build.sh      (through the heavy lock)
    Scripts/identity-check/live.py OUT          (every version against every version: matrix.py)

A synthetic host (SILL_TEST_LOOPBACK, SILL_TEST_SOFTWARE_ENCODER, SILL_TEST_NO_ROUTER, SILL_TEST_NO_SCREEN,
SILL_TEST_LOCK_IGNORE_MAC; --pairing, with its identity and trust list in OUT's own folder, two test devices already in it), under
a minute. Verdicts: the first good proof is pinned; the next session proves the same key, and so does the Mac each time; another
key, a proof replayed from an earlier session, and the Mac's own sent back to it get the goodbye "removed" and the pin stays; the
device itself is then served again, on two connections at once too, one of which stays when the other shows a wrong key; a proof of
a later form changes nothing; a device that says nothing, or 0, gets no kind 66 and is served; a wrong proof without a pin changes nothing; and a
device with a pin whose field was taken out is served, and the log says so. Then a second host whose own key the Secure Enclave refuses,
and which then is gone: served, nothing proved, no other key made by a connection. On a macOS before 26 only that nothing is sent."""
import json, os, re, signal, subprocess, sys, threading, time
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
HOST = os.path.join(ROOT, ".build/release/SillHost")
GATE = os.path.join(ROOT, ".build/identity-check/gate")
OUT = os.path.abspath(sys.argv[1]) if len(sys.argv) > 1 else sys.exit("usage: live.py OUT")
os.makedirs(OUT, exist_ok=True)
verdicts = []
def verdict(ok, what):
    verdicts.append(bool(ok)); print(("ok   " if ok else "FAIL ") + what, flush=True)
for f in (HOST, GATE):
    if not os.access(f, os.X_OK): sys.exit(f"live.py: {f} is not built")

ident = os.path.join(OUT, "host-identity")
subprocess.run(["rm", "-rf", ident], check=True)
os.makedirs(ident, mode=0o700)
subprocess.run([GATE, "keys", ident], check=True)
env = dict(os.environ, SILL_TEST_LOOPBACK="1", SILL_TEST_SOFTWARE_ENCODER="1", SILL_TEST_NO_ROUTER="1", SILL_TEST_NO_SCREEN="1",
           SILL_TEST_LOCK_IGNORE_MAC="1", SILL_TEST_REMOTE_DIR=ident)
class Host:
    """The synthetic host on `ident`, stopped again whatever happens; `name` its log's."""
    def __init__(self, name):
        self.name, self.lines = name, []
        self.p = subprocess.Popen(["nice", "-n", "10", HOST, "--synthetic", "--pairing"], stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                  env=env, start_new_session=True, text=True, bufsize=1)
        self.reader = threading.Thread(target=lambda: [self.lines.append(l.rstrip("\n")) for l in self.p.stdout], daemon=True); self.reader.start()
    def __enter__(self):
        try:
            for _ in range(100):
                time.sleep(0.1)
                r = subprocess.run(["lsof", "-nP", "-a", "-p", str(self.p.pid), "-iTCP", "-sTCP:LISTEN"], capture_output=True, text=True)
                if re.findall(r"(\*|\[::\]|0\.0\.0\.0):(\d+) \(LISTEN\)", r.stdout): sys.exit("live.py: a listener not on loopback")
                if ports := re.findall(r"127\.0\.0\.1:(\d+) \(LISTEN\)", r.stdout): self.port = ports[0]; time.sleep(0.5); return self
            sys.exit("live.py: the host has no listening port")
        except BaseException: self.__exit__(); raise
    def __exit__(self, *_):
        if self.p.poll() is None:
            os.killpg(self.p.pid, signal.SIGTERM)
            try: self.p.wait(3)
            except subprocess.TimeoutExpired: os.killpg(self.p.pid, signal.SIGKILL); self.p.wait()
        self.reader.join(2)
        with open(os.path.join(OUT, self.name + ".log"), "w") as f: f.write("\n".join(self.lines) + "\n")
    def gate(self, what):
        g = subprocess.run([GATE, what, self.port, ident], capture_output=True, text=True, timeout=55)
        if g.returncode != 0: print(g.stderr[-2000:]); verdict(False, f"the gate exited {g.returncode}")
        return g.stdout

with Host("host") as h: out = h.gate("run")
lines = h.lines
with open(os.path.join(OUT, "cases.jsonl"), "w") as f: f.write(out)
c = {d["case"]: d for d in map(json.loads, filter(None, out.splitlines()))}
if "none" in c:
    print("identity-check: no ML-DSA on this macOS; nothing to prove"); sys.exit(0 if all(verdicts) else 1)
log = "\n".join(l for l in lines if "Identity:" in l)
def get(name): return c.get(name, {})
def served(d): return d.get("ready") and d.get("goodbye") is None and not d.get("closed")
e, p = get("enrolls"), get("proves")
verdict(served(e) and e.get("listSays") == 1 and e.get("pin") == e.get("own"), "the first good proof: served, and pinned beside the P-256 key")
verdict(len(e.get("proofs", [])) == 1 and e["proofs"][0].startswith("good "), "the Mac proved its own key, once")
verdict(served(p) and p.get("pin") == p.get("own") and p.get("proofs") == e.get("proofs"), "the next session: the same keys on both sides")
for name, what in (("another key", "another key"), ("replayed", "a proof replayed from an earlier session"),
                   ("mirrored", "the Mac's own proof sent back to it"), ("the wrong one beside it", "another key while the real device is connected")):
    d = get(name)
    verdict(d.get("goodbye") == "removed" and d.get("closed") and d.get("pin") == d.get("own"), f"{what}: the goodbye \"removed\", the session closed, the pin as it was")
verdict(served(get("still itself")), "the device itself is served again after them")
d = get("a later form")
verdict(served(d) and d.get("pin") == d.get("own"), "a proof of a later form: served, the pin as it was")
d, m = get("moving, the old connection"), get("moving, the new connection")
verdict(served(d) and served(m) and d.get("proofs") == m.get("proofs") == e.get("proofs"), "two connections at once, as in a move: each served, the Mac's same key proved on both")
verdict(served(get("beside a wrong one")), "a wrong key beside the real device: the real one goes on")
d = get("an older Sill, never proved")
verdict(served(d) and d.get("proofs") == [] and d.get("listSays") == 1 and d.get("pin") is None, "a device from before: served, sent no kind 66")
d = get("an older iOS")
verdict(served(d) and d.get("proofs") == [] and d.get("pin") is None, "a device whose iOS has no ML-DSA (0): the same")
d = get("wrong, no pin")
verdict(served(d) and d.get("pin") is None, "a wrong proof with no pin: served, nothing pinned")
d = get("taken out")
verdict(served(d) and d.get("proofs") == [] and d.get("pin") == d.get("own") and "Test A didn\u2019t prove the post-quantum key" in log,
        "a device with a pin that sent none: served, and the log says so")
verdict("Test B didn" not in log, "a device without a pin that sent none: nothing said")
# The Mac's key cannot be used, then is gone: a connection makes none in its place (a pairing does: matrix.py, M27 on).
quantum, spoilt = os.path.join(ident, "quantum-key"), b"\x02not a key of this Mac's Secure Enclave"
verdict(os.path.exists(os.path.join(ident, "quantum-note")), "the Mac noted that it has a key")
with open(quantum, "wb") as f: f.write(spoilt)
with Host("host-lost") as h:
    d = [json.loads(h.gate("quiet") or "{}") for _ in range(2)]
    verdict(all(served(x) and x.get("proofs") == [] for x in d) and open(quantum, "rb").read() == spoilt, "the Mac's key refused by the Secure Enclave: each connection served, nothing proved, the key left as it is")
    os.unlink(quantum)
    x = json.loads(h.gate("quiet") or "{}")
    verdict(served(x) and x.get("proofs") == [] and not os.path.exists(quantum), "the Mac's key gone: served, nothing proved, and none made by a connection")
said = [l for l in h.lines if "no post-quantum key this time" in l]
verdict(len(said) == 3 and all("pairing again makes a new one" in l for l in said), "the Mac's log says why each time, and what helps")
log += "\n" + "\n".join(said)
print(log)
print(f"identity-check: {sum(verdicts)} of {len(verdicts)} verdicts ok")
sys.exit(0 if all(verdicts) else 1)
