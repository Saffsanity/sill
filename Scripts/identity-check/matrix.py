#!/usr/bin/env python3
"""TEST ONLY (docs/post-quantum-plan.md, step 3): the post-quantum identity with every version on the other side. Hosts of several
versions of Sill against devices of several versions (device.swift, built by old.sh with each version's own StreamProtocol), over
their own TLS home doors on 127.0.0.1, through a relay that reads the key exchange off the wire.

    /usr/local/bin/python3 Scripts/identity-check/matrix.py OUT BIN [GROUP ...]      (a python with OpenSSL 3; in the heavy lock)

BIN holds host-VERSION (that version's SillHost) and device-VERSION (old.sh's program), VERSION 0.4.0, 0.6.1, 0.7.0, main or head;
"head" is the build under test, and is the only one that must be there. GROUPs: versions, moments, systems, roads (all without).
Every host is synthetic (SILL_TEST_LOOPBACK and the rest) with an identity of its own in OUT, and lives under a minute. One
verdict line a case ("ok   ID what | proof"); OUT/table.md is the table, OUT/results.json the same with everything each device saw."""
import base64, hashlib, json, os, re, shutil, signal, socket, ssl, struct, subprocess, sys, threading, time
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.dirname(os.path.dirname(HERE))
if len(sys.argv) < 3: sys.exit("usage: matrix.py OUT BIN [GROUP ...]")
OUT, BIN = os.path.abspath(sys.argv[1]), os.path.abspath(sys.argv[2])
GROUPS = sys.argv[3:] or ["versions", "moments", "systems", "roads"]
if ssl.OPENSSL_VERSION_INFO < (1, 1, 1) or "LibreSSL" in ssl.OPENSSL_VERSION: sys.exit(f"matrix.py: {ssl.OPENSSL_VERSION} has no TLS 1.3; use another python3")
os.makedirs(OUT, exist_ok=True)
def versions(kind):
    # The programs alone: BIN also holds what built them left beside them (device-0.3.0.commit).
    have = [m.group(1) for f in os.listdir(BIN) if (m := re.fullmatch(kind + r"-(\d+(?:\.\d+)+|main|head)", f))]
    return sorted(have, key=lambda v: (v == "head", v == "main", v))
HOSTS, DEVICES = versions("host"), versions("device")
if "head" not in HOSTS or "head" not in DEVICES: sys.exit(f"matrix.py: no host-head or device-head in {BIN}")
HYBRID = "X25519MLKEM768"
MACOS = int(subprocess.run(["sw_vers", "-productVersion"], capture_output=True, text=True).stdout.split(".")[0])
if MACOS < 26: sys.exit("matrix.py: this macOS has no ML-DSA; nothing to prove")
def number(v): return "0.8.0" if v in ("head", "main") else v

rows = []
def case(cid, ok, what, proof, seen=None):
    proof = re.sub(r"\s+", " ", str(proof)).replace("|", "/")[:220]
    rows.append({"id": cid, "ok": bool(ok), "what": what, "proof": proof, "seen": seen})
    print(("ok   " if ok else "FAIL ") + f"{cid} {what} | {proof}", flush=True)
    if not ok and seen is not None: print("     " + json.dumps(seen)[:900], flush=True)
    return ok

# ---- the relay: which key exchange each connection used, from its ServerHello
def group_of(server, client):
    """(the group's name, whether the client offered the hybrid) from the first bytes each way."""
    names = {0x11EC: HYBRID, 0x001D: "X25519", 0x0017: "P-256"}
    def extensions(b, is_server):
        i = 5 + 4 + 2 + 32; i += 1 + b[i]
        if is_server: i += 3
        else: i += 2 + struct.unpack(">H", b[i:i + 2])[0]; i += 1 + b[i]
        end = i + 2 + struct.unpack(">H", b[i:i + 2])[0]; i += 2
        while i + 4 <= end:
            t, n = struct.unpack(">HH", b[i:i + 4]); yield t, b[i + 4:i + 4 + n]; i += 4 + n
    try:
        chosen = next(struct.unpack(">H", d[:2])[0] for t, d in extensions(server, True) if t == 51)
        offered = any(t == 10 and any(struct.unpack(">H", d[j:j + 2])[0] == 0x11EC for j in range(2, len(d), 2)) for t, d in extensions(client, False))
        return names.get(chosen, hex(chosen)), offered
    except (StopIteration, IndexError, struct.error): return None, None

class Relay:
    def __init__(self, port):
        self.to, self.seen = port, []
        self.s = socket.create_server(("127.0.0.1", 0)); self.port = self.s.getsockname()[1]
        threading.Thread(target=self.accept, daemon=True).start()
    def accept(self):
        while True:
            try: a, _ = self.s.accept()
            except OSError: return
            try: b = socket.create_connection(("127.0.0.1", self.to), 5)
            except OSError: a.close(); continue
            b.settimeout(None)
            rec = {"up": b"", "down": b""}; self.seen.append(rec)
            for x, y, k in ((a, b, "up"), (b, a, "down")): threading.Thread(target=self.pump, args=(x, y, rec, k), daemon=True).start()
    @staticmethod
    def pump(x, y, rec, k):
        try:
            while d := x.recv(65536):
                if len(rec[k]) < 4096: rec[k] += d
                y.sendall(d)
        except OSError: pass
        for s in (x, y):
            try: s.shutdown(socket.SHUT_RDWR)
            except OSError: pass
    def last(self): return group_of(self.seen[-1]["down"], self.seen[-1]["up"]) if self.seen else (None, None)
    def stop(self): self.s.close()

# ---- hosts
class Host:
    count = 0
    def __init__(self, version, identity, *flags, env=None):
        Host.count += 1
        self.version, self.identity, self.lines = version, identity, []
        os.makedirs(identity, mode=0o700, exist_ok=True)
        e = dict(os.environ, SILL_TEST_LOOPBACK="1", SILL_TEST_SOFTWARE_ENCODER="1", SILL_TEST_NO_ROUTER="1", SILL_TEST_NO_SCREEN="1",
                 SILL_TEST_LOCK_IGNORE_MAC="1", SILL_TEST_REMOTE_DIR=identity, **(env or {}))
        self.p = subprocess.Popen(["nice", "-n", "10", os.path.join(BIN, "host-" + version), "--synthetic", "--pairing", *flags],
                                  stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=e, start_new_session=True, text=True, bufsize=1, errors="replace")
        live.append(self)
        self.reader = threading.Thread(target=lambda: [self.lines.append(l.rstrip("\n")) for l in self.p.stdout], daemon=True); self.reader.start()
        want, ports = 2 if "--remote" in flags else 1, []
        for _ in range(150):
            time.sleep(0.1)
            r = subprocess.run(["lsof", "-nP", "-a", "-p", str(self.p.pid), "-iTCP", "-sTCP:LISTEN"], capture_output=True, text=True).stdout
            if re.search(r"(\*|\[::\]|0\.0\.0\.0):\d+ \(LISTEN\)", r): self.stop(); sys.exit(f"matrix.py: host {version} listens beyond loopback: stopped")
            ports = [int(x) for x in re.findall(r"127\.0\.0\.1:(\d+) \(LISTEN\)", r)]
            if len(ports) >= want and (want == 1 or self.find(r"for this run on port (\d+)")): break
            if self.p.poll() is not None: self.stop(); sys.exit(f"matrix.py: host {version} ended: " + " / ".join(self.lines[-3:]))
        else: self.stop(); sys.exit(f"matrix.py: host {version} never listened")
        away = self.find(r"for this run on port (\d+)")
        self.away = Relay(int(away.group(1))) if want == 2 else None
        self.home = Relay(next(x for x in ports if want == 1 or x != int(away.group(1))))
        time.sleep(0.4)
    def find(self, pattern, start=0):
        for l in self.lines[start:]:
            if m := re.search(pattern, l): return m
    def wait(self, pattern, seconds=3, start=0):
        end = time.time() + seconds
        while time.time() < end:
            if m := self.find(pattern, start): return m
            time.sleep(0.05)
    def said(self, pattern, start=0):
        """The first log line with `pattern`, whole; "" for none."""
        return next((l for l in self.lines[start:] if re.search(pattern, l)), "")
    def code(self):
        for l in reversed(list(self.lines)):
            if m := re.search(r"(?:Pair with|code) ((?:\d{4} ){2}\d{4}) or", l): return m.group(1).replace(" ", "")
        sys.exit("matrix.py: the host said no code")
    def record(self, name):
        try: return next((d for d in json.load(open(os.path.join(self.identity, "paired.json"))) if d["name"] == name), None)
        except FileNotFoundError: return None
    def stop(self):
        if self in live: live.remove(self)
        if self.p.poll() is None:
            os.killpg(self.p.pid, signal.SIGTERM)
            try: self.p.wait(3)
            except subprocess.TimeoutExpired: os.killpg(self.p.pid, signal.SIGKILL); self.p.wait()
        self.reader.join(2)
        for r in (getattr(self, "home", None), getattr(self, "away", None)):
            if r: r.stop()
        with open(os.path.join(OUT, "hosts.log"), "a") as f: f.write(f"==== host {self.version} {os.path.basename(self.identity)}\n" + "\n".join(self.lines) + "\n")
    def __enter__(self): return self
    def __exit__(self, *_): self.stop()
live = []

# ---- devices
class Seen(dict):
    """What a device saw; None for what it did not say, so a case that fails leaves the ones after it to run."""
    def __missing__(self, key): return None
class Device:
    def __init__(self, version, name, folder):
        os.makedirs(folder, exist_ok=True)
        self.version, self.name, self.file = version, name, os.path.join(folder, re.sub(r"\W", "-", name) + ".json")
    def run(self, *args, timeout=40):
        r = subprocess.run([os.path.join(BIN, "device-" + self.version), args[0], str(args[1]), self.file, *map(str, args[2:])], capture_output=True, text=True, timeout=timeout)
        try: return Seen(json.loads(r.stdout.strip().splitlines()[-1]))
        except (IndexError, ValueError): return Seen(crashed=r.returncode, stderr=r.stderr[-300:])
    def pair(self, host):
        before = len(host.lines); d = self.run("pair", host.home.port, host.code(), self.name, number(self.version))
        d["group"], d["offered"] = host.home.last(); host.wait(r"Pairing: new code", 2, before)
        return d
    def session(self, host, seconds=2.0, relay=None, said=None):
        relay = relay or host.home
        d = self.run("session", relay.port, seconds, number(self.version), *([f"said={said}"] if said is not None else []))
        d["wire"], d["wireOffered"] = relay.last()
        return d
    def record(self): return json.load(open(self.file)) if os.path.exists(self.file) else {}
    def change(self, **fields):
        r = self.record()
        for k, v in fields.items():
            if v is None: r.pop(k, None)
            else: r[k] = v
        json.dump(r, open(self.file, "w"))
def served(d): return bool(d.get("ready") and d.get("listRead") and d.get("frames") and not d.get("closed") and not d.get("goodbye"))
def proofs(d): return (d.get("kinds") or {}).get("66", 0)
def pin(host, name): return (host.record(name) or {}).get("quantumPin")
def pins(host, name):
    """Every record's pin under `name`, of which two devices may share one (M19's twin)."""
    return sorted(d.get("quantumPin") or "none" for d in json.load(open(os.path.join(host.identity, "paired.json"))) if d["name"] == name)
def at_once(*calls, apart=0.0):
    """All at the same time, each begun `apart` seconds after the one before it."""
    out = [None] * len(calls)
    def one(i): time.sleep(i * apart); out[i] = calls[i]()
    ts = [threading.Thread(target=one, args=(i,)) for i in range(len(calls))]
    for t in ts: t.start()
    for t in ts: t.join()
    return out
SPOILT = b"\x02not a key of this Mac's Secure Enclave"
def read(path):
    try: return open(path, "rb").read()
    except FileNotFoundError: return None
def folder(name):
    p = os.path.join(OUT, "ids", name); shutil.rmtree(p, ignore_errors=True); os.makedirs(p, mode=0o700); return p

# ---- every version of the Mac with every version of the device: paired, connected, a picture
def group_versions():
    for hv in HOSTS:
        with Host(hv, folder("versions-" + hv)) as h:
            for dv in DEVICES:
                d = Device(dv, "Test " + dv, os.path.join(OUT, "ids", "devices-" + hv))
                p = d.pair(h); s = d.session(h)
                both = hv == "head" and dv == "head"
                ok = p.get("ok") and p["group"] == HYBRID and served(s) and s["wire"] == HYBRID
                if both: ok = ok and proofs(s) == 1 and s["verdict"] == "enroll" and s["standing"] == "proved" and pin(h, d.name) == s["ownKey"]
                else: ok = ok and proofs(s) == 0 and not s.get("proofSent") and pin(h, d.name) is None and (dv != "head" or s["standing"] == "none")
                what = f"Mac {hv}, device {dv}: paired with the code, connected, a picture; quantum-safe; " + ("both newer keys enrolled" if both else "no newer key sent or asked for")
                case(f"V {hv} x {dv}", ok, what, f"wire {s.get('wire')}, picture after {s.get('firstFrame', 0) or 0:.2f} s, Mac says pqIdentity {s.get('listSays')}, kind 66 x{proofs(s)}, pin on the Mac {pin(h, d.name) or 'none'}", s)
            if hv == "head":
                case("V observer", len([l for l in h.lines if "Home door: key exchange " + HYBRID in l]) == 2 * len(DEVICES), "the Mac's own line about each connection's key exchange says the same as the wire", h.said("Home door: key exchange"))

# ---- what happens over time
def group_moments():
    old = "0.7.0" if "0.7.0" in HOSTS and "0.7.0" in DEVICES else HOSTS[0]
    mac, devs = folder("moments"), os.path.join(OUT, "ids", "moments-devices")
    shutil.rmtree(devs, ignore_errors=True)
    a = Device(old, "Test A", devs)
    def as_(version): a.version = version; return a
    def paired_again_nowhere(h): return not h.said(r"^Paired ")
    with Host(old, mac) as h:
        p, s = a.pair(h), a.session(h)
        case("M1", p.get("ok") and served(s), f"both on {old}: paired once", h.said(r"^Paired "), s)
        s = as_("head").session(h)
        case("M2", served(s) and s["listSays"] is None and s["standing"] == "none" and not s.get("proofSent"), "only the device updated: served as before, nothing of the newer key sent", f"Mac says pqIdentity {s.get('listSays')}, standing {s.get('standing')}, wire {s.get('wire')}", s)
    with Host("head", mac) as h:
        s = as_(old).session(h)
        case("M3", served(s) and proofs(s) == 0 and pin(h, a.name) is None, "only the Mac updated: served as before, no kind 66", f"kinds {s.get('kinds')}", s)
        e = as_("head").session(h); key, macs = e.get("ownKey"), e.get("macKey")
        case("M4", served(e) and e["verdict"] == "enroll" and pin(h, a.name) == key and e["pin"] == macs and paired_again_nowhere(h), "both updated: the first connection enrolls both newer keys, nobody pairs again", h.said("proved a post-quantum key"), e)
        s = a.session(h)
        case("M5", served(s) and s["verdict"] == "proved" and s["macKey"] == macs and s["ownKey"] == key and h.said("proved its post-quantum key"), "every later connection proves the same two keys", h.said("proved its post-quantum key"), s)
        n = len(h.lines); one, two = at_once(lambda: a.session(h, 4), lambda: (time.sleep(1.5), a.session(h, 2.5))[1])
        case("M6", served(one) and served(two) and one["verdict"] == two["verdict"] == "proved" and len([l for l in h.lines[n:] if "proved its post-quantum key" in l]) == 2,
             "a session that moves to another network: two connections at once, each proves itself anew", f"{one.get('verdict')}, {two.get('verdict')}; the Mac said it twice", [one, two])
    with Host("head", mac) as h:
        s = a.session(h)
        case("M7", served(s) and s["verdict"] == "proved" and s["macKey"] == macs and h.said(r"key \(ML-DSA-65.*read"), "Sill for Mac opened again: the same key, read and not made", h.said(r"this Mac.s post-quantum key"), s)
    with Host(old, mac) as h:
        s = a.session(h, 11)
        case("M8", served(s) and s["standing"] == "missing" and s["pin"] == macs, "the Mac goes back to an older Sill: served, the device says the newer key is missing, and keeps what it knew", f"standing {s.get('standing')} after 11 s, the pin kept", s)
        b = Device(old, "Test B", devs); b.pair(h)      # the older Mac writes its list: what it does not know is gone from it
        dropped = pin(h, a.name) is None
    with Host("head", mac) as h:
        s = a.session(h)
        case("M9", served(s) and s["verdict"] == "proved" and s["macKey"] == macs and pin(h, a.name) == key, "the Mac comes forward again: the same two keys hold, without pairing",
             f"the older Sill {'dropped' if dropped else 'kept'} the device's pin; " + h.said(r"proved (a|its) post-quantum key"), s)
        n = len(h.lines); s, b2 = at_once(lambda: as_(old).session(h, 11.5), lambda: b.session(h, 11.5))
        missing = [l for l in h.lines[n:] if "prove the post-quantum key this Mac knows" in l]
        case("M10", served(s) and proofs(s) == 0 and pin(h, a.name) == key and len(missing) == 1 and "Test A" in missing[0], "the device goes back to an older Sill: served, the Mac says so once, and keeps what it knew", (missing or [""])[0], s)
        case("M11", served(b2) and pin(h, b.name) is None and not any("Test B" in l for l in missing), "beside it an older device that never had a newer key: nothing said of it", f"kinds {b2.get('kinds')}", b2)
        a.change(pin=None)                               # an older app writes its Macs without the field
        s = as_("head").session(h)
        case("M12", served(s) and s["verdict"] == "enroll" and s["macKey"] == macs and s["ownKey"] == key and pin(h, a.name) == key, "the device comes forward again, its record without the pin: both keys as before", f"verdict {s.get('verdict')}, the Mac's key {'the same' if s.get('macKey') == macs else 'ANOTHER'}", s)
        s = a.session(h, 2, said=0)
        case("M13", served(s) and proofs(s) == 0 and pin(h, a.name) == key, "the device's system says it has no such key any more (0): served, the pin kept", f"said 0; kinds {s.get('kinds')}", s)
    # The Mac's key lost and made anew: the device must end the session.
    kept = open(os.path.join(mac, "quantum-key"), "rb").read()
    for f in ("quantum-key", "quantum-note"): os.unlink(os.path.join(mac, f))     # without its note, as a Mac whose key somebody else holds
    with Host("head", mac) as h:
        s = a.session(h, 4)
        case("M14", s.get("ready") and s["verdict"] == "refuse" and s["pin"] == macs, "another newer key on the Mac: the device ends the session and keeps the key it knew", f"verdict {s.get('verdict')}; " + h.said(r"this Mac.s post-quantum key"), s)
        p = a.pair(h); s = a.session(h)
        case("M15", p.get("ok") and served(s) and s["verdict"] == "enroll" and s["pin"] == s["macKey"] != macs, "paired again with the Mac's code: the Mac's new key is taken", h.said(r"^Paired "), s)
        c = Device("head", "Test C", devs); c.pair(h); knew = c.session(h).get("macKey")
    # The Mac's key cannot be read: nothing proved, nothing replaced, the device served.
    with open(os.path.join(mac, "quantum-key"), "wb") as f: f.write(SPOILT)
    with Host("head", mac) as h:
        s = a.session(h, 11)
        case("M16", served(s) and s["standing"] == "missing" and proofs(s) == 0 and h.said("no post-quantum key this time") and read(os.path.join(mac, "quantum-key")) == SPOILT,
             "the Mac's newer key cannot be used: served, the device says it is missing, the key left as it is", h.said("no post-quantum key this time"), s)
        # Paired again by a person: now a new one is made, and the Mac's other devices are asked to pair once more.
        p = a.pair(h); s = a.session(h); new = s.get("macKey")
        case("M27", p.get("ok") and served(s) and s["verdict"] == "enroll" and new and new != knew and read(os.path.join(mac, "quantum-key")) != SPOILT and h.said("could not be used any more"),
             "...then a device pairs again with the code: the Mac makes a new key and the device takes it", h.said("could not be used any more"), s)
        s = c.session(h, 4)
        case("M28", s.get("ready") and s["verdict"] == "refuse" and s["pin"] == knew and s["macKey"] == new, "...the Mac's other device ends its next session, keeps the key it knew and asks to pair once more", f"verdict {s.get('verdict')}", s)
        p = c.pair(h); s = c.session(h)
        case("M29", p.get("ok") and served(s) and s["verdict"] == "enroll" and s["pin"] == s["macKey"] == new, "...and once it has paired, both hold again; no further key is made", h.said("could not be used any more"), s)
    os.unlink(os.path.join(mac, "quantum-key"))          # its note stays
    with Host("head", mac) as h:
        s = a.session(h); none = read(os.path.join(mac, "quantum-key")) is None
        p = a.pair(h); t = a.session(h)
        case("M30", served(s) and proofs(s) == 0 and none and p.get("ok") and served(t) and t["verdict"] == "enroll" and t["macKey"] not in (None, new),
             "the Mac's newer key is gone: a connection is served and makes none; a pairing with the code does", h.said("no post-quantum key this time"), [s, t])
    with open(os.path.join(mac, "quantum-key"), "wb") as f: f.write(kept)
    a.change(pin=macs)
    # The device's key lost and made anew, its P-256 key the same: the Mac must end the session.
    with Host("head", mac) as h:
        before = a.session(h)
        a.change(quantum=None, quantumNote=None)
        s = a.session(h, 4)
        case("M17", served(before) and s.get("goodbye") == "removed" and s["closed"] and pin(h, a.name) == key and h.said("showed a post-quantum key that is not its own"), "another newer key on the device: the Mac ends the session, says why, and keeps the key it knew",
             h.said("showed a post-quantum key that is not its own") + f" (to the device: {s.get('goodbyeWords')})", s)
        p = a.pair(h); again = a.session(h)
        case("M18", p.get("ok") and served(again) and again["verdict"] == "enroll" and pin(h, a.name) == again["ownKey"] != key, "paired again with the code: the device's new key is taken", h.said("proved a post-quantum key"), again)
        twin = Device("head", a.name, devs + "-twin"); p = twin.pair(h); s = twin.session(h); s2 = a.session(h)
        names = [d["name"] for d in json.load(open(os.path.join(mac, "paired.json")))]
        twins = s["ownKey"]
        case("M19", p.get("ok") and served(s) and served(s2) and pins(h, a.name) == sorted([str(twins), str(s2["ownKey"])]) and s2["verdict"] == "proved", "a second device of the same name: its own two keys, the first one's untouched", f"the Mac's list: {names}", [s, s2])
    # Removed on the Mac, by its list; and a device whose backup brought its Macs but no keys.
    listed = json.load(open(os.path.join(mac, "paired.json")))
    json.dump([d for d in listed if d.get("quantumPin") != again["ownKey"]], open(os.path.join(mac, "paired.json"), "w"))
    with Host("head", mac) as h:
        s = a.session(h, 3)
        case("M20", not served(s) and not s.get("frames") and proofs(s) == 0, "removed on the Mac: not served, no proof sent to it", f"ready {s.get('ready')}, closed {s.get('closed')}, {s.get('goodbye') or s.get('error') or 'ended before any message'}", s)
        p = a.pair(h); s = a.session(h)
        case("M21", p.get("ok") and served(s) and s["verdict"] == "enroll" and pins(h, a.name) == sorted([str(twins), str(s["ownKey"])]), "paired again after Remove: both newer keys enrolled anew, the twin's as it was", h.said("proved a post-quantum key"), s)
        new = Device("head", "Test new", devs); new.change(mac=a.record()["mac"], pin=a.record().get("pin"))
        s = new.session(h, 3)
        case("M22", not served(s) and proofs(s) == 0 and not s.get("frames"), "a new device from the old one's backup (its Macs, no keys): not served until it pairs", f"ready {s.get('ready')}, closed {s.get('closed')}, {s.get('goodbye') or s.get('error') or 'ended before any message'}", s)
        p = new.pair(h); s = new.session(h)
        case("M23", p.get("ok") and served(s) and s["verdict"] == "enroll", "…and once it has: its own newer key enrolled", f"pin on the Mac {pin(h, new.name)}", s)
    with Host("head", mac, env={"SILL_TEST_REQUIRE_PAIRING": "0"}) as h:
        x = Device("head", "Test unpaired", devs); x.change(mac=a.record()["mac"])
        s = x.session(h, 2.5)
        case("M24", served(s) and proofs(s) == 0 and h.record("Test unpaired") is None and not h.said("Test unpaired.*(proved|post-quantum)"), "an unpaired device on a Mac that lets any in: served, the Mac proves nothing to it and keeps nothing of its proof", f"it sent a proof: {bool(s.get('proofSent'))}; kinds {s.get('kinds')}", s)
    # One device with two Macs of different versions, one Mac with devices of every version, at once.
    with Host(old, folder("moments-second-mac")) as o, Host("head", mac) as h:
        there = Device("head", "Test A", devs + "-there"); shutil.copy(a.file, there.file); there.change(mac=None, pin=None); p = there.pair(o)
        s, t = at_once(lambda: a.session(h, 3), lambda: there.session(o, 3))
        case("M25", p.get("ok") and served(s) and s["verdict"] == "proved" and served(t) and t["standing"] == "none", f"one device with two Macs, one on {old}: each as its own version, at once", f"head: {s.get('verdict')}; {old}: standing {t.get('standing')}", [s, t])
    # The device's own key cannot be used (erased and restored from its own backup, say), and it knows two Macs.
    with Host("head", folder("moments-lost-one")) as h, Host("head", folder("moments-lost-two")) as o:
        d = Device("head", "Test lost", devs + "-lost"); d.pair(h); key = d.session(h).get("ownKey")
        there = Device("head", "Test lost", devs + "-lost-there"); shutil.copy(d.file, there.file); there.change(mac=None, pin=None); there.pair(o); there.session(o)
        spoilt = base64.b64encode(SPOILT).decode(); d.change(quantum=spoilt)
        s = d.session(h, 11.5)
        case("M31", served(s) and not s.get("proofSent") and d.record().get("quantum") == spoilt and pin(h, d.name) == key and h.said("prove the post-quantum key this Mac knows"),
             "the device's newer key cannot be used: served, the Mac says it was not shown, the key left as it is", h.said("prove the post-quantum key this Mac knows"), s)
        p = d.pair(h); s = d.session(h); new = s.get("ownKey")
        case("M32", p.get("ok") and p.get("renewed") == new and served(s) and s["verdict"] == "enroll" and new != key and pin(h, d.name) == new,
             "...then it pairs again with the code: it makes a new key and the Mac takes it", f"{p.get('renewedFor')}; " + h.said("proved a post-quantum key"), [p, s])
        there.change(quantum=d.record()["quantum"]); s = there.session(o, 4)
        case("M33", s.get("goodbye") == "removed" and "has a new key since it paired with" in str(s.get("goodbyeWords")) and pin(o, d.name) == key, "...its other Mac ends its next session, says why and keeps the key it knew", s.get("goodbyeWords"), s)
        p = there.pair(o); s = there.session(o)
        case("M34", p.get("ok") and not p.get("renewed") and served(s) and s["ownKey"] == new and pin(o, d.name) == new, "...and once paired with that one too, the same new key holds on both", f"pin on both Macs: {pin(h, d.name) == pin(o, d.name)}", [p, s])
        d.change(quantum=None); s = d.session(h); none = "quantum" not in d.record(); p = d.pair(h); t = d.session(h)
        case("M35", served(s) and not s.get("proofSent") and none and p.get("renewed") and served(t) and pin(h, d.name) == p.get("renewed") != new, "the device's newer key is gone: a connection is served and makes none; a pairing does", p.get("renewedFor"), [s, p, t])
    with Host("head", folder("moments-many")) as h:
        many = [Device(v, "Test " + v, devs + "-many") for v in DEVICES]
        for d in many: d.pair(h)
        # Half a second apart, all six here together for the last three: every test device dials from 127.0.0.1, and the door lets two
        # connections of one address wait for their admission at once (DoorPolicy.placesPerSource). Real devices have an address each.
        got = at_once(*[lambda d=d: d.session(h, 6) for d in many], apart=0.5)
        case("M26", all(served(s) for s in got) and all((proofs(s) == 1) == (d.version == "head") for s, d in zip(got, many)) and [d.version for d in many if pin(h, d.name)] == ["head"],
             "one Mac with devices of every version at once: all served, only the newest one's key taken", ", ".join(f"{d.version}: kind 66 x{proofs(s)}" for s, d in zip(got, many)), got)

# ---- a side whose system is from before iOS 26 or macOS 26: OpenSSL without the hybrid stands in for its TLS
def pem_identity(d):
    os.makedirs(d, exist_ok=True); key, cert = os.path.join(d, "key.pem"), os.path.join(d, "cert.pem")
    subprocess.run(["/usr/bin/openssl", "ecparam", "-name", "prime256v1", "-genkey", "-noout", "-param_enc", "named_curve", "-out", key], check=True, capture_output=True)
    subprocess.run(["/usr/bin/openssl", "req", "-x509", "-new", "-key", key, "-subj", "/CN=matrix", "-days", "2", "-out", cert], check=True, capture_output=True)
    point = subprocess.run(["/usr/bin/openssl", "ec", "-in", key, "-pubout", "-outform", "DER"], check=True, capture_output=True).stdout
    return key, cert, base64.urlsafe_b64encode(hashlib.sha256(point).digest()).decode().rstrip("=")
def wire(kind, payload): return struct.pack(">BdBI", kind, time.time(), 0, len(payload)) + payload
def exactly(s, n):
    b = b""
    while len(b) < n:
        c = s.recv(n - len(b))
        if not c: return None
        b += c
    return b
def next_message(s):
    h = exactly(s, 14)
    if h is None: return None, None
    kind, _, _, n = struct.unpack(">BdBI", h); return kind, exactly(s, n)
def old_system_device(relay, d, hello, seconds=2.0):
    """A paired device whose TLS has no hybrid, with `hello`: what it saw."""
    ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT); ctx.minimum_version = ssl.TLSVersion.TLSv1_3
    ctx.check_hostname = False; ctx.verify_mode = ssl.CERT_NONE
    ctx.load_cert_chain(os.path.join(d, "cert.pem"), os.path.join(d, "key.pem")); ctx.set_alpn_protocols(["sill/1"])
    out = Seen(kinds={}, frames=0)
    try:
        with ctx.wrap_socket(socket.create_connection(("127.0.0.1", relay.port), 5), server_hostname="sill") as s:
            out["ready"] = True; s.sendall(wire(23, json.dumps(hello).encode())); end = time.time() + seconds
            while time.time() < end:
                s.settimeout(max(0.05, end - time.time())); kind, payload = next_message(s)
                if kind is None: out["closed"] = True; break
                out["kinds"][str(kind)] = out["kinds"].get(str(kind), 0) + 1
                if kind == 2 and "listSays" not in out:
                    out["listSays"] = json.loads(payload).get("pqIdentity"); out["listRead"] = True; s.sendall(wire(6, b'{"desktop":{}}'))
                if kind == 1: out["frames"] += 1
                if kind == 22: out["goodbye"] = json.loads(payload).get("reason")
    except TimeoutError: pass
    except (OSError, ssl.SSLError) as e: out["error"] = str(e)
    out["wire"], out["wireOffered"] = relay.last()
    return out
class OldSystemMac:
    """A Mac whose TLS has no hybrid: its handshake and one window list, no more. `said`: its list's pqIdentity, None for none."""
    def __init__(self, d, said):
        self.key, self.cert, self.fingerprint = pem_identity(d); self.said, self.kinds, self.hello = said, [], {}
        self.ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); self.ctx.minimum_version = ssl.TLSVersion.TLSv1_3
        self.ctx.load_cert_chain(self.cert, self.key); self.ctx.set_alpn_protocols(["sill/1"])
        self.s = socket.create_server(("127.0.0.1", 0)); self.relay = Relay(self.s.getsockname()[1])
        threading.Thread(target=self.serve, daemon=True).start()
    def serve(self):
        try:
            a, _ = self.s.accept(); a.settimeout(20)
            with self.ctx.wrap_socket(a, server_side=True) as s:
                l = {"macName": "Old Mac", "windows": [], "active": {"none": {}}}
                if self.said is not None: l["pqIdentity"] = self.said
                s.sendall(wire(2, json.dumps(l).encode()))
                while True:
                    kind, payload = next_message(s)
                    if kind is None: return
                    self.kinds.append(kind)
                    if kind == 23: self.hello = json.loads(payload)
        except (OSError, ssl.SSLError): pass
def group_systems():
    d = os.path.join(OUT, "ids", "old-system"); shutil.rmtree(d, ignore_errors=True)
    key, cert, fp = pem_identity(d)
    for hv in [v for v in HOSTS if v in ("0.7.0", "main", "head")]:
        mac = folder("systems-" + hv)
        json.dump([{"fingerprint": fp, "name": "Test old system", "pairedAt": 1790000000, "method": "code"}], open(os.path.join(mac, "paired.json"), "w")); os.chmod(os.path.join(mac, "paired.json"), 0o600)
        with Host(hv, mac) as h:
            for word, hello in (("the newest Sill", {"appVersion": "0.8.0", "protocol": 1, "device": "Test", "pqIdentity": 0}), ("Sill 0.7.0", {"appVersion": "0.7.0", "protocol": 1, "device": "Test"})):
                s = old_system_device(h.home, d, hello)
                case(f"S {hv} {'new' if 'pqIdentity' in hello else '0.7.0'} app", served(s) and s["wire"] == "X25519" and s["wireOffered"] is False and "66" not in s["kinds"] and pin(h, "Test old system") is None,
                     f"a device on a system before iOS 26 with {word}, Mac {hv}: encrypted, not quantum-safe; served, no newer key", h.said("Home door: key exchange") or f"wire {s['wire']}, frames {s['frames']}", s)
    for said, word in ((0, "the newest Sill"), (None, "an older Sill")):
        m = OldSystemMac(os.path.join(OUT, "ids", f"old-mac-{said}"), said)
        x = Device("head", "Test A", os.path.join(OUT, "ids", f"old-mac-device-{said}")); json.dump({"mac": m.fingerprint}, open(x.file, "w"))
        r = x.run("session", m.relay.port, 2, "0.8.0"); time.sleep(0.2); w, offered = m.relay.last()
        case(f"S old Mac {said}", r.get("ready") and r["listRead"] and w == "X25519" and offered and r["group"] == "X25519" and r["quantumSafe"] is False and 66 not in m.kinds and m.hello.get("pqIdentity") == 1 and r["standing"] == "none",
             f"a Mac on a system before macOS 26 with {word}, the newest device: encrypted, not quantum-safe, no retry; no newer key sent", f"the device's own reading: {r.get('group')}, offered the hybrid {r.get('offered')}; the Mac got kinds {sorted(set(m.kinds))}", r)
        m.s.close(); m.relay.stop()

# ---- the roads
def group_roads():
    mac, devs = folder("roads"), os.path.join(OUT, "ids", "roads-devices"); shutil.rmtree(devs, ignore_errors=True)
    a = Device("head", "Test A", devs); o = Device("0.7.0" if "0.7.0" in DEVICES else DEVICES[0], "Test old", devs)
    for origin, flags in (("vpn", ("--remote",)), ("internet", ("--remote", "--internet"))):
        with Host("head", mac, *flags, env={"SILL_TEST_REMOTE_ORIGIN": origin}) as h:
            if origin == "vpn":
                a.pair(h); o.pair(h)
                s = a.session(h, relay=h.away)
                case("R1", served(s) and s["wire"] == HYBRID and s["verdict"] == "enroll" and pin(h, a.name) == s["ownKey"], "through a VPN, the first connection of all: quantum-safe, both newer keys enrolled at the remote door", h.said("Remote door: key exchange"), s)
                t = a.session(h)
                case("R2", served(t) and t["verdict"] == "proved" and t["macKey"] == s["macKey"], "then at home: the same two keys hold", h.said("proved its post-quantum key"), t)
            else:
                s = a.session(h, relay=h.away)
                case("R3", served(s) and s["wire"] == HYBRID and s["verdict"] == "proved", "over the internet: quantum-safe, the same two keys hold", h.said("Remote door: key exchange"), s)
            t = o.session(h, relay=h.away)
            case(f"R4 {origin}", served(t) and proofs(t) == 0 and t["wire"] == HYBRID, f"an older device the same way ({origin}): served as before", f"kinds {t.get('kinds')}", t)
            if origin == "internet":
                a.change(quantum=None, quantumNote=None)
                s = a.session(h, 4, relay=h.away)
                case("R5", s.get("goodbye") == "removed" and s["closed"] and "Settings on the Mac" in str(s.get("goodbyeWords")), "a wrong newer key from away: ended there too, and the words send the person to the Mac, for a tap cannot pair from there",
                     f"{s.get('goodbyeWords')}", s)

def finish(*_): sys.exit(143)
signal.signal(signal.SIGTERM, finish)
open(os.path.join(OUT, "hosts.log"), "w").close()
try:
    for g in GROUPS:
        print(f"== {g}", flush=True)
        try: {"versions": group_versions, "moments": group_moments, "systems": group_systems, "roads": group_roads}[g]()
        except (KeyError, TypeError, AttributeError, ValueError, OSError, StopIteration, subprocess.TimeoutExpired) as e:
            import traceback; traceback.print_exc(file=sys.stdout); case(f"{g} stopped", False, "the group did not come to its end", f"{type(e).__name__}: {e}")
finally:
    for h in list(live): h.stop()
    json.dump(rows, open(os.path.join(OUT, "results.json"), "w"), indent=1)
    with open(os.path.join(OUT, "table.md"), "w") as f:
        f.write("| Case | Verdict | What must happen | The line that proves it |\n|---|---|---|---|\n")
        for r in rows: f.write(f"| {r['id']} | {'ok' if r['ok'] else 'FAIL'} | {r['what']} | {r['proof']} |\n")
bad = [r["id"] for r in rows if not r["ok"]]
print(f"matrix: {len(rows) - len(bad)} of {len(rows)} cases ok, {Host.count} hosts" + (f"; not: {', '.join(bad)}" if bad else ""))
sys.exit(1 if bad or not rows else 0)
