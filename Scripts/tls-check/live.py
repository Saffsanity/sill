#!/usr/bin/env python3
"""TEST ONLY (docs/post-quantum-plan.md, step 1(a)): which key-exchange group a Sill session's TLS
negotiates, read on the wire between a test client and a synthetic host on 127.0.0.1, and what the
host's own observer (TLSGroupObserver, below TLS on its home door) logged for each connection.

    swift build -c release && Scripts/tls-check/build.sh      (through the heavy lock)
    Scripts/tls-check/live.py OUT [N]                          (N connections a case, default 20)

One synthetic host (SILL_TEST_LOOPBACK, SILL_TEST_SOFTWARE_ENCODER, SILL_TEST_NO_ROUTER,
SILL_TEST_NO_SCREEN, SILL_TEST_LOCK_IGNORE_MAC; --pairing, so its home door speaks TLS; its identity in
OUT's own folder; Require pairing off, so any key may open a session; the backoff a millisecond, so a
client that closes at once is never turned away), under a minute. .build/tls-check/gate relays to it
and dials it: RemoteTLS's client as the device makes it, then `openssl s_client` (OpenSSL 3.5 or later,
if there is one at OPENSSL or /opt/homebrew/bin/openssl; its key made with /usr/bin/openssl) offering
other groups. Verdicts: every RemoteTLS connection completed; on macOS 26 or later X25519MLKEM768, no
retry, an X25519 share beside it; the client's observer matched the wire each time; the host logged
one "key exchange" line per connection, its group the wire's. The gate's summary and the connections
(OUT/connections.jsonl) are what docs/post-quantum-plan.md's step 1 results quote."""
import json, os, platform, re, signal, subprocess, sys, threading, time
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
HOST = os.path.join(ROOT, ".build/release/SillHost")
GATE = os.path.join(ROOT, ".build/tls-check/gate")
OUT = os.path.abspath(sys.argv[1]) if len(sys.argv) > 1 else sys.exit("usage: live.py OUT [N]")
N = int(sys.argv[2]) if len(sys.argv) > 2 else 20
os.makedirs(OUT, exist_ok=True)
verdicts = []
def verdict(ok, what):
    verdicts.append(ok); print(("ok   " if ok else "FAIL ") + what, flush=True)

for f in (HOST, GATE):
    if not os.access(f, os.X_OK): sys.exit(f"live.py: {f} is not built")

openssl = os.environ.get("OPENSSL", "/opt/homebrew/bin/openssl")
ossl = None
if os.access(openssl, os.X_OK):
    v = subprocess.run([openssl, "version"], capture_output=True, text=True).stdout
    m = re.match(r"OpenSSL (\d+)\.(\d+)", v)
    if m and (int(m.group(1)), int(m.group(2))) >= (3, 5):
        key, cert = os.path.join(OUT, "client-key.pem"), os.path.join(OUT, "client-cert.pem")
        subprocess.run(["/usr/bin/openssl", "ecparam", "-name", "prime256v1", "-genkey", "-noout", "-out", key], check=True, capture_output=True)
        subprocess.run(["/usr/bin/openssl", "req", "-x509", "-new", "-key", key, "-subj", "/CN=tls-check", "-days", "1", "-out", cert], check=True, capture_output=True)
        ossl = (openssl, cert, key)
        print(f"openssl: {v.strip()}")
if not ossl: print("openssl: none of 3.5 or later; the classical client's cases are skipped")

ident = os.path.join(OUT, "host-identity"); os.makedirs(ident, mode=0o700, exist_ok=True)
env = dict(os.environ, SILL_TEST_LOOPBACK="1", SILL_TEST_SOFTWARE_ENCODER="1", SILL_TEST_NO_ROUTER="1", SILL_TEST_NO_SCREEN="1",
           SILL_TEST_LOCK_IGNORE_MAC="1", SILL_TEST_REMOTE_DIR=ident, SILL_TEST_REQUIRE_PAIRING="0", SILL_TEST_BACKOFF_SECONDS="0.001")
lines = []
host = subprocess.Popen(["nice", "-n", "10", HOST, "--synthetic", "--pairing"], stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                        env=env, start_new_session=True, text=True, bufsize=1)
reader = threading.Thread(target=lambda: [lines.append(l.rstrip("\n")) for l in host.stdout], daemon=True); reader.start()
def stop_host():
    if host.poll() is None:
        os.killpg(host.pid, signal.SIGTERM)
        try: host.wait(3)
        except subprocess.TimeoutExpired: os.killpg(host.pid, signal.SIGKILL); host.wait()
    reader.join(2)
    with open(os.path.join(OUT, "host.log"), "w") as f: f.write("\n".join(lines) + "\n")

port = None
try:
    for _ in range(100):
        time.sleep(0.1)
        r = subprocess.run(["lsof", "-nP", "-a", "-p", str(host.pid), "-iTCP", "-sTCP:LISTEN"], capture_output=True, text=True)
        if re.findall(r"(\*|\[::\]|0\.0\.0\.0):(\d+) \(LISTEN\)", r.stdout): sys.exit("live.py: a listener not on loopback")
        ports = re.findall(r"127\.0\.0\.1:(\d+) \(LISTEN\)", r.stdout)
        if ports: port = ports[0]; break
    if port is None: sys.exit("live.py: the host has no listening port")
    time.sleep(0.5)
    cmd = [GATE, port, OUT, str(N)] + (list(ossl) if ossl else [])
    g = subprocess.run(cmd, capture_output=True, text=True, timeout=50)
    print(g.stdout, end="")
    if g.returncode != 0: print(g.stderr[-2000:]); verdict(False, f"the gate exited {g.returncode}")
    time.sleep(1)
finally:
    stop_host()

conns = [json.loads(l) for l in open(os.path.join(OUT, "connections.jsonl")) if l.strip()]
apple = [c for c in conns if c.get("client") == "RemoteTLS"]
major = int(platform.mac_ver()[0].split(".")[0])
verdict(len(apple) == 2 * N and all(c.get("ready") for c in apple), f"RemoteTLS's client: {sum(1 for c in apple if c.get('ready'))} of {2 * N} ready, both ALPNs")
if major >= 26:
    verdict(all(c.get("group") == "0x11EC" and c.get("retry") is False for c in apple),
            f"macOS {major}: every one X25519MLKEM768 (0x11EC) at once, no retry")
    verdict(all("X25519" in c.get("shares", []) for c in apple), "every ClientHello also carries an X25519 share")
verdict(all(c.get("observerMatches") and c.get("observerReports") == 1 for c in apple), "the client's observer reported once and matched the wire, each time")
hostlines = [l for l in lines if "Home door: key exchange" in l]
known = [c for c in conns if c.get("line")]
verdict(len(hostlines) == len(known), f"the host logged {len(hostlines)} key-exchange lines for {len(known)} connections")
wire = sorted(c.get("groupName", "unknown") for c in known)
logged = sorted((re.search(r"key exchange (\S+)", l).group(1) if "unknown" not in l else "unknown") for l in hostlines)
verdict(wire == logged, f"…their groups the wire's ({', '.join(sorted(set(logged)))})")
if hostlines: print("  the host's first line: " + hostlines[0])
if ossl:
    for asked, want in (("X25519", "X25519"), ("P-256", "P-256"), ("X25519MLKEM768", "X25519MLKEM768")):
        cs = [c for c in conns if c.get("groupsAsked") == asked]
        verdict(cs and all(c.get("groupName") == want for c in cs), f"a client offering only {asked}: the host takes {want}, {sum(1 for c in cs if c.get('retry'))} retries")
print(f"tls-check: {sum(verdicts)} of {len(verdicts)} verdicts ok")
sys.exit(0 if all(verdicts) else 1)
