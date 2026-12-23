#!/usr/bin/env python3
"""TEST ONLY: files between a device and the Mac against synthetic test hosts on loopback (docs/files-plan.md §12.2,
gates H3 to H6). Each case starts .build/release/SillHost --synthetic --pairing (a throwaway identity in a folder of
the test's own) with SILL_TEST_LOOPBACK, SILL_TEST_SOFTWARE_ENCODER, SILL_TEST_NO_ROUTER and SILL_TEST_NO_SCREEN, so
nothing touches the hardware encoder, the router, ScreenCaptureKit or this Mac's Downloads (SILL_TEST_FILES_DIR is a
folder under OUT), pairs a test client by the host's link, and drives Scripts/sillclient.py's --send-file, --raw49,
--raw34 and --cancel-files against it, and for the Mac's files to a device (H6) SILL_TEST_FILES_OFFER and
SILL_TEST_FILES_PICK on the host with the client's --accept-files, --decline-files, --pick-files, --cancel-receive and
--receive-pace. Every host runs under a minute. Prints a verdict per rule; exits 1 on any FAIL.

    python3 Scripts/files-check/live.py OUT [send|refuse|hostile|lock|give|pickplace|sync|syncdeep|all]   OUT new or empty, else refused

pickplace (docs/files-plan.md §7.5): on which display a device's Get Files would show the Mac's Open panel, by what the host
logs and tells the device: the Desktop stepped to and stepped on, a window's display and one on Sill's own (said:
SILL_TEST_FILES_PICK_VIEW), the Desktop shown for the pick and what streamed before back after it, a device that leaves,
a lock, no display, a dark screen. No panel is ever opened.
sync (docs/files-sync-plan.md §9): the Sill Folder, a test host's SILL_TEST_SYNC_DIR against the client's --sync-dir,
four runs with the host started anew each time (its index on disk carries) and files changed on both sides between
them, then a hostile device; nothing is read or written outside the two folders and their own .removed and .index. The
client plays a device before folders (--sync-flat): this Mac keeps syncing such a device's top level.
syncdeep (§11): folders inside it, four runs (folders made, renamed, moved and deleted on both sides between them; the
fourth against a host that says sync 1, as a Mac before folders), then a hostile device's paths, 300 folders and offers.
    python3 Scripts/files-check/live.py OUT h2 --base=MAIN_SILLHOST   H2: the CLI's stdout against main's (about 75 s)
    python3 Scripts/files-check/live.py OUT h2 --logs=DIR             H2 judged again on the logs a run saved in DIR"""
import base64, hashlib, json, os, plistlib, random, re, shutil, signal, subprocess, sys, threading, time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
HOST = os.path.join(ROOT, ".build/release/SillHost")
CLIENT = os.path.join(ROOT, "Scripts/sillclient.py")
BASE_ENV = {"SILL_TEST_LOOPBACK": "1", "SILL_TEST_SOFTWARE_ENCODER": "1", "SILL_TEST_NO_ROUTER": "1", "SILL_TEST_NO_SCREEN": "1",
            "SILL_TEST_FILES_LOG": "1"}
verdicts = []


def verdict(ok, what):
    verdicts.append((ok, what))
    print(("ok   " if ok else "FAIL ") + what, flush=True)


class Host:
    """One synthetic --pairing host: its stdout's lines, its port, its files folder."""
    def __init__(self, out, label, env=None, args=()):
        self.out, self.label, self.lines = out, label, []
        self.files = os.path.join(out, label + ".files"); os.makedirs(self.files, exist_ok=True)
        remote = os.path.join(out, label + ".remote"); os.makedirs(remote, exist_ok=True); os.chmod(remote, 0o700)
        e = dict(os.environ); e.update(BASE_ENV); e.update({"SILL_TEST_FILES_DIR": self.files, "SILL_TEST_REMOTE_DIR": remote})
        e.update(env or {})
        self.start = time.time()
        self.p = subprocess.Popen(["nice", "-n", "10", HOST, "--synthetic", "--pairing", *args], stdout=subprocess.PIPE,
                                  stderr=subprocess.STDOUT, env=e, start_new_session=True, text=True, bufsize=1)
        threading.Thread(target=self._read, daemon=True).start()
        self.port = None
        for _ in range(100):
            time.sleep(0.1)
            r = subprocess.run(["lsof", "-nP", "-a", "-p", str(self.p.pid), "-iTCP", "-sTCP:LISTEN"], capture_output=True, text=True)
            if re.findall(r"(\*|\[::\]|0\.0\.0\.0):(\d+) \(LISTEN\)", r.stdout): self.stop(); raise SystemExit(f"{label}: a listener not on loopback")
            ports = re.findall(r"127\.0\.0\.1:(\d+) \(LISTEN\)", r.stdout)
            if ports: self.port = ports[0]; break
        if self.port is None: self.stop(); raise SystemExit(f"{label}: no listening port")

    def _read(self):
        for line in self.p.stdout: self.lines.append((time.time(), line.rstrip("\n")))

    def stop(self):
        if self.p.poll() is None:
            os.killpg(self.p.pid, signal.SIGTERM)
            try: self.p.wait(3)
            except subprocess.TimeoutExpired: os.killpg(self.p.pid, signal.SIGKILL); self.p.wait()
        with open(os.path.join(self.out, self.label + ".host.log"), "w") as f:
            for t, l in self.lines: f.write(f"{t - self.start:8.3f} {l}\n")

    def all(self, pattern):
        rx = re.compile(pattern)
        return [l for _, l in self.lines if rx.search(l)]

    def link(self):
        for _ in range(50):
            for _, l in self.lines:
                m = re.search(r"(sill://pair\S+)", l)
                if m: return m.group(1)
            time.sleep(0.1)
        return None

    def kept(self):
        return sorted(n for n in os.listdir(self.files) if n != ".Sill Incoming")

    def partials(self):
        d = os.path.join(self.files, ".Sill Incoming")
        return sorted(os.listdir(d)) if os.path.isdir(d) else []


def client(host, label, seconds, *args, identity=None):
    r = subprocess.run([sys.executable, "-I", CLIENT, host.port, str(seconds), "none", *args,
                        *( [f"--identity={identity}"] if identity else [])],
                       capture_output=True, text=True, timeout=seconds + 30, env={**os.environ, **BASE_ENV})
    text = r.stdout + r.stderr + f"\nEXIT {r.returncode}\n"
    open(os.path.join(host.out, f"{host.label}-{label}.client.log"), "w").write(text)
    return text, r.returncode


def paired(host, out, name=None):
    """A client paired by the host's link: its identity folder."""
    ident = os.path.join(out, host.label + ".id")
    link = host.link()
    if link is None: verdict(False, f"{host.label}: the host printed no pairing link"); return None
    text, code = client(host, "pair", 1, f"--pair-url={link}", *([f"--device={name}"] if name else []), identity=ident)
    if "PAIR ok" not in text: verdict(False, f"{host.label}: pairing failed: {text[-300:]}"); return None
    return ident


def locked_lists(text):
    """(ok, what) for a client that connected to a host whose lock file already said locked: from the first list that
    says locked=1 on, no list says files= (and at least one does say it). A test host reads its SILL_TEST_LOCKED_FILE
    only once a second while a device is connected (SessionLock's polls) and not at all without one, so the list sent
    as the client connects may still be the unlocked one; the real Mac's witnesses are notifications, read at once."""
    lists = re.findall(r"windowList: .*", text)
    first = next((i for i, l in enumerate(lists) if "locked=1" in l), None)
    after = lists[first:] if first is not None else []
    ok = bool(after) and all("files=" not in l for l in after)
    return ok, f"once the host reads the lock, its lists say locked=1 and no files ({len(after)} of {len(lists)} lists)"


def make(folder, name, size, seed=0):
    path = os.path.join(folder, name)
    rnd = random.Random(seed)
    with open(path, "wb") as f: f.write(bytes(rnd.getrandbits(8) for _ in range(size)) if size < 200_000 else os.urandom(size))
    return path


def sha(path): return hashlib.sha256(open(path, "rb").read()).hexdigest()


def xattr(path, name):
    """An extended attribute's bytes (`xattr -px`: hex, so a binary plist such as Where from reads whole), or None."""
    r = subprocess.run(["xattr", "-px", name, path], capture_output=True, text=True)
    return bytes.fromhex("".join(r.stdout.split())) if r.returncode == 0 else None


def where_from(path):
    """The Where from list Finder's Get Info shows (com.apple.metadata:kMDItemWhereFroms, a binary plist), or None."""
    b = xattr(path, "com.apple.metadata:kMDItemWhereFroms")
    try: return plistlib.loads(b) if b is not None else None
    except Exception: return None


def case_send(out):
    print("== send: files to a paired session, kept whole and marked", flush=True)
    src = os.path.join(out, "send.src"); os.makedirs(src, exist_ok=True)
    sizes = [("empty.txt", 0), ("one.bin", 1), ("chunk.bin", 65536), ("chunk-plus-one.bin", 65537), ("three-mb.bin", 3_000_000)]
    paths = [make(src, n, s, i) for i, (n, s) in enumerate(sizes)]
    h = Host(out, "send")
    try:
        ident = paired(h, out)
        if not ident: return
        text, code = client(h, "send", 20, "--tls", "--stats", f"--send-file={src}@2", "--expect-files=done", identity=ident)
        verdict(code == 0 and "EXPECT-FILES ok" in text, f"the session's transfer is done: {re.findall(r'files done: .*', text)[:1]}")
        verdict(re.search(r"windowList: .* files=1", text) is not None, "the list says files=1 (a host with an identity, the switch on)")
        kept = h.kept()
        verdict(kept == sorted(n for n, _ in sizes), f"every file kept under its name: {kept}")
        same = all(os.path.exists(os.path.join(h.files, n)) and sha(os.path.join(h.files, n)) == sha(p) for (n, _), p in zip(sizes, paths))
        verdict(same, "each byte for byte the source")
        q = xattr(os.path.join(h.files, "three-mb.bin"), "com.apple.quarantine")
        q = q.decode("utf-8", "replace") if q is not None else None
        verdict(q is not None and q.split(";")[0] != "", f"quarantined: {q}")
        wf = where_from(os.path.join(h.files, "three-mb.bin"))
        verdict(isinstance(wf, list) and any(isinstance(w, str) and w.endswith(", through Sill") for w in wf), f"a Where from: {wf}")
        mode = oct(os.stat(os.path.join(h.files, "three-mb.bin")).st_mode & 0o777)
        verdict(mode == "0o644", f"mode 0644: {mode}")
        verdict(h.partials() == [], f"nothing left in .Sill Incoming: {h.partials()}")
        saved = h.all(r"^Files: saved 5 files")
        verdict(bool(saved), f"one saved line, counts and sizes: {saved[:1]}")
        names = [n for n, _ in sizes if n != "one.bin"]
        leaked = [l for _, l in h.lines if any(n in l for n in names)]
        verdict(not leaked, f"no file name in the host's output: {leaked[:2]}")
    finally:
        h.stop()
    # A host of its own for the rest, so each runs under a minute.
    h = Host(out, "send500")
    try:
        ident = paired(h, out)
        if not ident: return
        # 500 files of 1 KB in one transfer; 501 refused tooMany.
        many = os.path.join(out, "send.many"); os.makedirs(many, exist_ok=True)
        for i in range(500): make(many, f"f{i:03}.txt", 1000, i)
        text, code = client(h, "500", 25, "--tls", f"--send-file={many}@1", "--expect-files=done", identity=ident)
        verdict(code == 0, f"500 files of 1 KB: done ({re.findall(r'files done: .*', text)[:1]})")
        verdict(len(h.kept()) == 500, f"500 files kept: {len(h.kept())}")
        make(many, "f500.txt", 1000, 500)
        text, code = client(h, "501", 6, "--tls", f"--send-file={many}@1", "--expect-files=answer:tooMany", identity=ident)
        verdict(code == 0, "501 files: refused tooMany before any byte")
        # The same name again: numbered, never replaced.
        text, code = client(h, "again", 8, "--tls", f"--send-file={os.path.join(many, 'f000.txt')}@1", "--expect-files=done", identity=ident)
        verdict(code == 0 and os.path.exists(os.path.join(h.files, "f000 2.txt")), "the same name again: f000 2.txt")
    finally:
        h.stop()


def case_refuse(out):
    print("== refuse: not paired, the switch off, locked, no room", flush=True)
    src = os.path.join(out, "refuse.src"); os.makedirs(src, exist_ok=True)
    one = make(src, "a.bin", 100_000, 1)
    # Require pairing off: an unpaired key is a session, and its files are refused notPaired.
    h = Host(out, "unpaired", {"SILL_TEST_REQUIRE_PAIRING": "0"})
    try:
        text, code = client(h, "u", 6, "--tls", "--pin=none", f"--send-file={one}@1", "--expect-files=answer:notPaired",
                            identity=os.path.join(out, "unpaired.idU"))
        verdict(code == 0 and "paired=0" in text, "an unpaired session: kind 16 says paired=0, its offer refused notPaired")
        verdict(h.kept() == [] and h.partials() == [], "nothing written")
    finally:
        h.stop()
    h = Host(out, "off", args=["--no-files"])
    try:
        ident = paired(h, out)
        if ident:
            text, code = client(h, "off", 6, "--tls", f"--send-file={one}@1", "--expect-files=answer:off", identity=ident)
            verdict(code == 0 and re.search(r"windowList: .* files=0", text) is not None, "--no-files: the list says files=0, an offer refused off")
    finally:
        h.stop()
    h = Host(out, "noroom", {"SILL_TEST_FILES_FREE": "1000"})
    try:
        ident = paired(h, out)
        if ident:
            text, code = client(h, "noroom", 6, "--tls", f"--send-file={one}@1", "--expect-files=answer:noRoom", identity=ident)
            verdict(code == 0 and h.kept() == [], "1,000 bytes free: refused noRoom, nothing written")
            refused = h.all(r"^Files: refused")
            verdict(bool(refused), f"the refusals' line: {refused[:1]}")
    finally:
        h.stop()
    lock = os.path.join(out, "locked.lockfile"); open(lock, "w").write("0")
    h = Host(out, "locked", {"SILL_TEST_LOCKED_FILE": lock})
    try:
        ident = paired(h, out)
        open(lock, "w").write("1"); time.sleep(1.5)
        if ident:
            text, code = client(h, "locked", 8, "--tls", f"--send-file={one}@3", "--expect-files=answer:locked", identity=ident)
            verdict(code == 0, "a locked Mac: the offer refused locked")
            verdict(*locked_lists(text))
            verdict(h.kept() == [], "nothing written")
    finally:
        h.stop()


def case_lock(out):
    print("== lock: the Mac locks mid-transfer, the device leaves mid-file", flush=True)
    src = os.path.join(out, "lock.src"); os.makedirs(src, exist_ok=True)
    big = make(src, "big.bin", 20_000_000, 3)
    lock = os.path.join(out, "midlock.lockfile"); open(lock, "w").write("0")
    h = Host(out, "midlock", {"SILL_TEST_LOCKED_FILE": lock})
    try:
        ident = paired(h, out)
        if ident:
            # One part at a time (a 1-byte window), so the transfer is still on its way when the Mac locks.
            th = threading.Thread(target=lambda: client(h, "midlock", 12, "--tls", "--files-pace=2000000", f"--send-file={big}@1",
                                                        "--expect-files=cancel:locked", identity=ident))
            th.start(); time.sleep(4); open(lock, "w").write("1"); th.join()
            text = open(os.path.join(out, "midlock-midlock.client.log")).read()
            verdict("EXPECT-FILES ok" in text, f"locked mid-transfer: the device told cancel locked ({re.findall(r'files at .*cancel.*', text)[:1]})")
            verdict(h.kept() == [] and h.partials() == [], f"nothing kept, no partial: {h.kept()} {h.partials()}")
            open(lock, "w").write("0"); time.sleep(3.5)
            text, code = client(h, "after", 4, "--tls", identity=ident)
            verdict(h.kept() == [] and h.partials() == [], "after the unlock nothing acts")
    finally:
        h.stop()
    h = Host(out, "leave")
    try:
        ident = paired(h, out)
        if ident:
            client(h, "leave", 4, "--tls", "--files-pace=2000000", f"--send-file={big}@1", identity=ident)
            time.sleep(1.5)
            verdict(h.partials() == [] and h.kept() == [], f"the device left mid-file: its partial deleted ({h.partials()})")
            stopped = h.all(r"^Files: the transfer from .* stopped \(the connection ended\)")
            verdict(bool(stopped), f"one line: {stopped[:1]}")
    finally:
        h.stop()


def case_give(out):
    print("== give: the Mac's files to a device (H6): offered on cue, a pick, declined, the device's cancel, a lock", flush=True)
    src = os.path.join(out, "give.src"); os.makedirs(src, exist_ok=True)
    files = [make(src, n, s, i) for i, (n, s) in enumerate([("report.pdf", 3_000_000), ("empty.txt", 0), ("one.bin", 1),
                                                          ("chunk-plus-one.bin", 65537)])]
    big = make(src, "big.bin", 20_000_000, 9)
    def got(label):
        d = os.path.join(out, f"{label}.got"); os.makedirs(d, exist_ok=True); return d
    def kept_in(d): return sorted(n for n in os.listdir(d) if n != ".incoming")
    def half_written(d): return sorted(os.listdir(os.path.join(d, ".incoming"))) if os.path.isdir(os.path.join(d, ".incoming")) else []
    # Offered on cue, as Sill's menu would, to each device whose hello takes files; one that takes none, nothing.
    h = Host(out, "give", {"SILL_TEST_FILES_OFFER": "2 " + ":".join(files)})
    try:
        ident = paired(h, out)
        if ident:
            d = got("give")
            text, code = client(h, "give", 10, "--tls", f"--accept-files={d}", "--expect-received=4", identity=ident)
            verdict(code == 0 and "EXPECT-RECEIVED ok" in text, f"offered on cue: 4 files kept whole ({re.findall(r'files received: .*', text)[:1]})")
            verdict(kept_in(d) == sorted(os.path.basename(p) for p in files)
                    and all(sha(os.path.join(d, os.path.basename(p))) == sha(p) for p in files), f"each byte for byte the Mac's: {kept_in(d)}")
            verdict(half_written(d) == [], "nothing left half written on the device")
            verdict(re.search(r"windowList: .* files=1", text) is not None, "a host that answers no pick says files=1")
            sent = h.all(r"^Files: sent 4 files")
            verdict(bool(sent), f"the host's sent line, counts and sizes: {sent[:1]}")
            leaked = [l for _, l in h.lines if any(os.path.basename(p) in l for p in files)]
            verdict(not leaked, f"no file name in the host's output: {leaked[:2]}")
            text, code = client(h, "nofiles", 5, "--tls", identity=ident)
            verdict('"op": "offer"' not in text, "a device whose hello takes no files: nothing offered")
            text, code = client(h, "decline", 6, "--tls", "--decline-files", identity=ident)
            verdict(bool(h.all(r"^Files: .* cancelled \(declined\)")), f"declined: the host's line {h.all(r'cancelled')[-1:]}")
    finally:
        h.stop()
    # A device's pick (Get Files): a test host answers it with its TEST ONLY choice, no Open panel; the list says 2.
    h = Host(out, "pick", {"SILL_TEST_FILES_PICK": ":".join(files[:2])})
    try:
        ident = paired(h, out)
        if ident:
            d = got("pick")
            text, code = client(h, "pick", 8, "--tls", "--pick-files@2", f"--accept-files={d}", "--expect-received=2", identity=ident)
            verdict(code == 0 and "(asked for)" in text, f"the pick answered with its files, taken as asked for: {kept_in(d)}")
            verdict(re.search(r"windowList: .* files=2", text) is not None, "a host that answers picks says files=2")
            verdict(bool(h.all(r"^Files: .* asked for files from this Mac\.")), "the pick in the host's log")
            text, code = client(h, "pick-again", 6, "--tls", "--pick-files@1", "--pick-files@2", f"--accept-files={d}", identity=ident)
            verdict('"reason": "rate"' in text, "a second pick within 5 s of the first's end: rate")
    finally:
        h.stop()
    h = Host(out, "pick-unpaired", {"SILL_TEST_FILES_PICK": files[2], "SILL_TEST_REQUIRE_PAIRING": "0"})
    try:
        text, code = client(h, "u", 6, "--tls", "--pin=none", "--pick-files@2", "--expect-files=cancel:notPaired",
                            identity=os.path.join(out, "pick-unpaired.idU"))
        verdict(code == 0, "an unpaired session's pick: notPaired")
    finally:
        h.stop()
    h = Host(out, "pick-off", {"SILL_TEST_FILES_PICK": files[2]}, args=["--no-files"])
    try:
        ident = paired(h, out)
        if ident:
            text, code = client(h, "off", 6, "--tls", "--pick-files@2", "--expect-files=cancel:off", identity=ident)
            verdict(code == 0 and re.search(r"windowList: .* files=0", text) is not None, "--no-files: the list says files=0, a pick refused off")
    finally:
        h.stop()
    # Mid-file: the device's Cancel, then the Mac locking; the device acknowledges 2 MB a second, so each lasts.
    lock = os.path.join(out, "givestop.lockfile"); open(lock, "w").write("0")
    h = Host(out, "givestop", {"SILL_TEST_FILES_OFFER": "1 " + big, "SILL_TEST_LOCKED_FILE": lock})
    try:
        ident = paired(h, out)
        if ident:
            d = got("givestop")
            text, code = client(h, "cancel", 7, "--tls", f"--accept-files={d}", "--receive-pace=2000000", "--cancel-receive@3", identity=ident)
            verdict("sent receive cancel" in text and kept_in(d) == [] and half_written(d) == [], f"the device's cancel mid-file: nothing kept or left ({kept_in(d)})")
            verdict(bool(h.all(r"^Files: .* cancelled \(its person stopped it\)")), "the host's line for it")
            th = threading.Thread(target=lambda: client(h, "locked", 10, "--tls", f"--accept-files={d}", "--receive-pace=2000000",
                                                        "--expect-files=cancel:locked", identity=ident))
            th.start(); time.sleep(4); open(lock, "w").write("1"); th.join()
            text = open(os.path.join(out, "givestop-locked.client.log")).read()
            verdict("EXPECT-FILES ok" in text and kept_in(d) == [], f"the Mac locked mid-file: the device told locked ({re.findall(r'files at .*cancel.*', text)[:1]})")
            stopped = h.all(r"^Files: the transfer to .* stopped \(locked\)")
            verdict(bool(stopped), f"the host's line: {stopped[:1]}")
    finally:
        h.stop()


PICK_STOPS = "Built-in Retina Display:1512x982@2:60:0,0;DELL P2219H:1920x1080@1:60:1512,0;LEN P24q-20:2560x1440@1:60:3432,0"


def case_pickplace(out):
    print("== pickplace: where a device's Get Files would show the Open panel, and the Desktop shown for it (PickPanel)", flush=True)
    src = os.path.join(out, "pickplace.src"); os.makedirs(src, exist_ok=True)
    chosen = make(src, "chosen.bin", 100_000, 3)
    lock = os.path.join(out, "pickplace.lockfile"); open(lock, "w").write("0")
    def host(label, view=None, wait="3", stops=True):
        e = {"SILL_TEST_FILES_PICK": chosen, "SILL_TEST_FILES_PICK_WAIT": wait, "SILL_TEST_LOCKED_FILE": lock, "SILL_TEST_LOCK_IGNORE_MAC": "1"}
        if view: e["SILL_TEST_FILES_PICK_VIEW"] = view
        if stops: e["SILL_TEST_DISPLAYS"] = PICK_STOPS
        return Host(out, label, e)
    def told(text): return re.findall(r'"op": "picking".*"inPicture": (true|false)', text)
    def run(h, label, seconds, *args):
        ident = paired(h, out)
        if not ident: return None
        d = os.path.join(out, label + ".got"); os.makedirs(d, exist_ok=True)
        text, code = client(h, label, seconds, "--tls", f"--accept-files={d}", *args, identity=ident)
        return text if code == 0 else text + "\nNOT ZERO"

    # The Desktop streams, stepped to the second display: the panel there, in its picture; a step takes it to the third.
    h = host("pickstep", wait="5")
    try:
        text = run(h, "pickstep", 16, "--pick=desktop@1", "--next-display@3", "--pick-files@5", "--next-display@7", "--expect-received=1")
    finally:
        h.stop()
    if text is None: return
    verdict(bool(h.all(r"^Test files: the Open panel would be on display 2 of 3 \(DELL P2219H\), in the devices' picture$")),
            f"the Desktop on display 2: the panel there: {h.all('would be')}")
    verdict(bool(h.all(r"^Files: the Open panel for .* Get Files is on display 2 of 3 \(DELL P2219H\), in the devices' picture\.$")), "and nothing to come back to")
    verdict(told(text) == ["true"], f"the device told it is in the picture, once: {told(text)}")
    verdict(bool(h.all(r"^Files: the Open panel moved to display 3 of 3 \(LEN P24q-20\) with the Desktop\.$")), "a step to display 3: the panel goes along")
    verdict("EXPECT-RECEIVED ok" in text and "NOT ZERO" not in text, "the files chosen come")
    verdict(not [l for l in h.all(r"^Source: ") if "Open panel" in l], f"no other source before or after: {h.all('^Source: ')}")

    # A window on the third display (said), nothing streaming on this host: that display's Desktop for the pick, then as before,
    # the Desktop's own stop too.
    h = host("pickwindow", view="window:103")
    try:
        text = run(h, "pickwindow", 16, "--pick-files@2", "--pick=desktop@9", "--expect-received=1", "--expect=desktopDisplay=1")
    finally:
        h.stop()
    if text is None: return
    verdict(bool(h.all(r"^Test files: the Open panel would be on display 3 of 3 \(LEN P24q-20\), in the devices' picture, its Desktop shown for the pick$")),
            f"a window on display 3: that display's Desktop: {h.all('would be')}")
    moves = [re.sub(r"^Source: ", "", l) for l in h.all(r"^Source: .*Open panel")]
    verdict(len(moves) == 2 and moves[0].startswith("nothing → the Desktop:") and moves[1] == "the Desktop → nothing: the Mac's Open panel is closed.",
            f"the Desktop for the pick, then what streamed before: {moves}")
    verdict(bool(h.all(r"in the devices' picture; the Desktop shows for it, then nothing again\.$")), "the log says so")
    verdict(told(text) == ["true"] and "EXPECT-RECEIVED ok" in text, "the device told, and the files chosen come")
    verdict("EXPECT ok" in text and "NOT ZERO" not in text, "and the Desktop is on the main display again")

    # A window on Sill's own display (said), a panel nobody uses, and the device leaves: the next device's pick is no worse for it.
    h = host("pickstaged", view="staged", wait="none")
    try:
        text = run(h, "pickstaged", 6, "--pick-files@2")
        text2, _ = client(h, "pickstaged-again", 8, "--tls", "--pick-files@3", identity=os.path.join(out, "pickstaged.id"))
    finally:
        h.stop()
    if text is None: return
    verdict(len(h.all(r"^Test files: the Open panel would be on display 1 of 3 .*, its Desktop shown for the pick$")) == 2,
            f"a window on Sill's own display: the main display's Desktop, for each device: {h.all('would be')}")
    verdict(told(text) == ["true"] and told(text2) == ["true"], "the device that left mid-pick leaves the next one's as it should be")
    verdict('"reason": "nothingChosen"' not in text and "EXPECT-RECEIVED" not in text, "nobody chose: nothing comes")

    # The Mac locks with the panel up: the pick ends, and nothing comes back over the lock.
    h = host("picklock", view="window:102", wait="none")
    try:
        th = threading.Timer(7, lambda: open(lock, "w").write("1")); th.start()
        text = run(h, "picklock", 12, "--pick-files@2", "--expect-files=cancel:locked")
        th.cancel()
    finally:
        h.stop(); open(lock, "w").write("0")
    if text is None: return
    verdict(told(text) == ["true"] and "EXPECT-FILES ok" in text, f"locked with the panel up: the device told locked {re.findall(r'EXPECT-FILES.*', text)}")

    # No display to show: this Mac's own screen, and on a dark one nobody could see it.
    for view, label, want in (("nothing", "picknone", "on this Mac's own screen alone"), ("nothing,dark", "pickdark", "would not open")):
        h = host(label, view=view, wait="1", stops=False)
        try:
            text = run(h, label, 7, "--pick-files@2", "--expect-files=cancel:dark" if "dark" in view else "--expect-received=1")
        finally:
            h.stop()
        if text is None: return
        verdict(any(want in l for l in h.all("^Test files: the Open panel would")), f"no display ({view}): {h.all('would')}")
        verdict(told(text) == ([] if "dark" in view else ["false"]) and "NOT ZERO" not in text,
                "dark: refused with its reason" if "dark" in view else "the device told to choose on the Mac, and the files come")


def case_hostile(out):
    print("== hostile: parts with no offer, another total, a gap, an oversized part, an op not known, names, a flood", flush=True)
    h = Host(out, "hostile")
    try:
        ident = paired(h, out)
        if not ident: return
        text, code = client(h, "nooffer", 5, "--tls", "--raw34=7,10,0,00112233@1", identity=ident)
        verdict(h.kept() == [] and h.partials() == [], "parts with no offer: dropped, nothing written")
        offer = lambda t, files: json.dumps({"op": "offer", "transfer": t, "files": files})
        text, code = client(h, "total", 6, "--tls", f"--raw49={offer(11, [{'id': 1, 'name': 'x', 'size': 10}])}@1",
                            "--raw34=1,99,0,0011@2", "--expect-files=cancel:damaged", identity=ident)
        verdict(code == 0 and h.partials() == [], "a part of another total: cancelled damaged, no partial")
        text, code = client(h, "gap", 6, "--tls", f"--raw49={offer(12, [{'id': 1, 'name': 'x', 'size': 10}])}@1",
                            "--raw34=1,10,2,0011@2", "--expect-files=cancel:damaged", identity=ident)
        verdict(code == 0 and h.partials() == [], "a gap: cancelled damaged")
        text, code = client(h, "big", 6, "--tls", f"--raw49={offer(13, [{'id': 1, 'name': 'x', 'size': 600000}])}@1",
                            "--raw34=1,600000,0,r524289@2", "--expect-files=cancel:damaged", identity=ident)
        verdict(code == 0 and h.partials() == [], "a part over 512 KiB: cancelled damaged")
        text, code = client(h, "unknownop", 4, "--tls", '--raw49={"op":"resume","transfer":3}@1', identity=ident)
        verdict(h.p.poll() is None and not [l for l in text.splitlines() if "files at" in l], "an op not known: ignored, the host serving")
        # Hostile names through a whole transfer: the kept names are FileNames.clean's.
        names = ["../escape.txt", "a\nb.txt", ".hidden", "cv‮fdp.exe", "x" * 300 + ".pdf"]
        files = [{"id": i + 1, "name": n, "size": 3} for i, n in enumerate(names)]
        digest = "ungWv48Bz-pBQUDeXa4iI7ADYaOWF3qctBD_YfIAFa0"   # SHA-256 of "abc", base64url
        steps = [f"--raw49={json.dumps({'op': 'offer', 'transfer': 21, 'files': files})}@1"]
        for i in range(len(names)):
            steps += [f"--raw34={i + 1},3,0,616263@{2 + i * 0.3:.1f}",
                      f"--raw49={json.dumps({'op': 'end', 'transfer': 21, 'file': i + 1, 'sha256': digest})}@{2.1 + i * 0.3:.1f}"]
        text, code = client(h, "names", 8, "--tls", *steps, "--expect-files=done", identity=ident)
        kept = h.kept()
        want = ["File..-escape.txt", "ab.txt", "File.hidden", "cvfdp.exe", "x" * 196 + ".pdf"]
        verdict(code == 0 and sorted(want) == sorted(kept), f"hostile names kept cleaned, all inside the folder: {[k[:30] for k in kept]}")
        verdict(not os.path.exists(os.path.join(out, "escape.txt")) and not os.path.exists(os.path.join(os.path.dirname(h.files), "escape.txt")),
                "nothing outside the folder")
        # Ten offers at once: the rate takes two (the first accepted, the second busy), the rest refused rate.
        flood = [f"--raw49={offer(100 + i, [{'id': 1, 'name': 'f', 'size': 5}])}@1" for i in range(10)]
        text, code = client(h, "flood", 5, "--tls", *flood, identity=ident)
        answers = re.findall(r'"op": "answer".*?"reason": "(\w+)"', text) + re.findall(r'"accept": true', text)
        rates = len(re.findall(r'"reason": "rate"', text))
        verdict(rates == 8, f"ten offers at once: eight refused rate ({rates}), the first taken")
        refused = h.all(r"^Files: refused")
        verdict(1 <= len(refused) <= 2, f"the refusals in one or two lines a minute: {refused[:2]}")
        verdict(h.p.poll() is None, "the host still serving")
        fds = subprocess.run(["lsof", "-p", str(h.p.pid)], capture_output=True, text=True).stdout
        part_fds = [l for l in fds.splitlines() if ".part" in l]
        verdict(len(part_fds) <= 1, f"at most one open staging file: {len(part_fds)}")
    finally:
        h.stop()


def case_h2(out, base):
    """H2: the CLI's stdout is what main's was, idle and with a client that picks the Desktop and sends no file.
    BASE is main's .build/release/SillHost (built from `git archive origin/main`)."""
    print("== h2: the CLI's stdout, this branch's against main's", flush=True)
    if not base or not os.path.exists(base): verdict(False, f"h2 needs main's SillHost: --base=PATH (got {base!r})"); return
    def run(binary, label):
        env = dict(os.environ); env.update({k: v for k, v in BASE_ENV.items() if k != "SILL_TEST_FILES_LOG"})
        p = subprocess.Popen(["nice", "-n", "10", binary, "--synthetic"], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=env,
                             start_new_session=True, text=True)
        port = None
        for _ in range(100):
            time.sleep(0.1)
            r = subprocess.run(["lsof", "-nP", "-a", "-p", str(p.pid), "-iTCP", "-sTCP:LISTEN"], capture_output=True, text=True)
            ports = re.findall(r"127\.0\.0\.1:(\d+) \(LISTEN\)", r.stdout)
            if ports: port = ports[0]; break
        time.sleep(20)
        if port: subprocess.run([sys.executable, "-I", CLIENT, port, "15", "desktop"], capture_output=True, text=True, timeout=60,
                                env={**os.environ, **BASE_ENV})
        time.sleep(15)
        os.killpg(p.pid, signal.SIGTERM)
        text = p.communicate(timeout=10)[0]
        open(os.path.join(out, f"h2-{label}.log"), "w").write(text)
        return text
    h2_compare(run(HOST, "branch"), run(base, "main"))


def h2_lines(text):
    """A CLI's stdout as H2 compares it: every line but the per-second counters masked (numbers N, paths PATH), as a set;
    and the per-second counters ([1s] lines) by the names they use, since which counters a second shows is timing's."""
    mask = lambda l: re.sub(r"\d+(\.\d+)?", "N", re.sub(r"(/[^\s]+)+", "PATH", l))
    lines, counters = set(), set()
    for l in text.splitlines():
        if not l.strip(): continue
        if l.startswith("[1s] "): counters |= set(re.findall(r"([A-Za-z][\w.]*) \d", l[5:].split(" · ")[0]))
        else: lines.add(mask(l))
    return lines, counters


def h2_compare(mine_text, theirs_text):
    (mine, mine_c), (theirs, theirs_c) = h2_lines(mine_text), h2_lines(theirs_text)
    extra, missing = sorted(mine - theirs), sorted(theirs - mine)
    verdict(not extra and not missing, f"the same lines, masked: {len(extra)} new ({extra[:2]}), {len(missing)} gone ({missing[:2]})")
    verdict(mine_c <= theirs_c, f"no counter main never prints: {sorted(mine_c - theirs_c)} (main's alone: {sorted(theirs_c - mine_c)})")


def visible(d):
    """A folder's regular files as the Sill Folder syncs them: name → bytes (hidden names, folders and links left out)."""
    out = {}
    for n in sorted(os.listdir(d)):
        p = os.path.join(d, n)
        if n.startswith(".") or os.path.islink(p) or not os.path.isfile(p): continue
        out[n] = open(p, "rb").read()
    return out


def put(d, name, content):
    with open(os.path.join(d, name), "wb") as f: f.write(content if isinstance(content, bytes) else content.encode())


def case_sync(out):
    print("== sync: the Sill Folder kept in sync through a test host, four runs, files changed on both sides between them", flush=True)
    mac = os.path.join(out, "sync.mac"); dev = os.path.join(out, "sync.dev"); outside = os.path.join(out, "sync.outside")
    for d in (mac, dev, outside): os.makedirs(d, exist_ok=True)
    put(outside, "secret.txt", "SECRET")
    big = os.urandom(3_000_000)
    put(mac, "a.txt", "alpha"); put(mac, "same.txt", "same"); put(mac, "big.bin", big); put(mac, "conflict.txt", "mac version")
    put(mac, "both.txt", "both"); put(mac, "edit-vs-delete.txt", "first")
    put(dev, "d.txt", "delta"); put(dev, "same.txt", "same"); put(dev, "conflict.txt", "device version"); put(dev, ".hidden", "hidden")
    os.makedirs(os.path.join(dev, "sub")); put(os.path.join(dev, "sub"), "inner.txt", "inner")
    os.symlink(os.path.join(outside, "secret.txt"), os.path.join(dev, "link.txt"))
    os.symlink(os.path.join(outside, "secret.txt"), os.path.join(mac, "maclink.txt"))
    remote = os.path.join(out, "sync1.remote")

    def run(label, seconds=50):
        h = Host(out, label, env={"SILL_TEST_SYNC_DIR": mac, "SILL_TEST_REMOTE_DIR": remote})
        try:
            ident = os.path.join(out, "sync1.id") if label != "sync1" else paired(h, out)
            if ident is None: return None, ""
            # A device before folders inside it (--sync-flat): this Mac syncs its top level as before.
            text, _ = client(h, label, seconds, "--tls", f"--sync-dir={dev}", "--sync-until-still", "--sync-flat", "--device=Test iPhone", identity=ident)
        finally:
            h.stop()
        return h, text

    def secret_nowhere():
        for d in (mac, dev):
            for n, b in visible(d).items():
                if b == b"SECRET": return False
        return True

    # Run 1: a first sync. Equal files agree, the rest cross, a name with other bytes on each side keeps both.
    h, text = run("sync1")
    if h is None: return
    verdict("SYNC still" in text, "run 1: the client and the host come to rest")
    m, d = visible(mac), visible(dev)
    verdict(m == d, f"run 1: both folders hold the same files ({sorted(m)} vs {sorted(d)})")
    verdict(m.get("conflict.txt") == b"mac version" and any(n.startswith("conflict (") and b == b"device version" for n, b in m.items()),
            "run 1: a name with other bytes on each side: the Mac's keeps the name, the device's is kept beside it")
    verdict(m.get("big.bin") == big and m.get("d.txt") == b"delta", "run 1: a 3 MB file to the device, the device's file to the Mac")
    verdict(".hidden" not in os.listdir(mac) and "sub" not in os.listdir(mac) and not os.path.lexists(os.path.join(mac, "link.txt")),
            "run 1: a hidden file, a folder and a link stay on the device")
    verdict(secret_nowhere() and not os.path.lexists(os.path.join(dev, "maclink.txt")), "run 1: no link followed either way")
    verdict(os.path.isdir(mac + ".index") and any(f.endswith(".json") for f in os.listdir(mac + ".index")), "run 1: the index saved beside the folder (the test host's)")
    conflict_name = next((n for n in m if n.startswith("conflict (")), "conflict (?).txt")

    # Between runs: changes on both sides.
    put(mac, "a.txt", "alpha 2"); os.remove(os.path.join(mac, "same.txt")); put(mac, "m2.txt", "mac two")
    os.rename(os.path.join(mac, "big.bin"), os.path.join(mac, "big-renamed.bin")); put(mac, "both.txt", "both, the Mac's")
    put(mac, "edit-vs-delete.txt", "the Mac's edit")
    put(dev, "d.txt", "delta 2"); put(dev, "d2.txt", "device two"); os.remove(os.path.join(dev, conflict_name))
    put(dev, "both.txt", "both, the device's"); os.remove(os.path.join(dev, "edit-vs-delete.txt"))
    h, text = run("sync2")
    m, d = visible(mac), visible(dev)
    verdict("SYNC still" in text and m == d, f"run 2: in sync again ({sorted(set(m) ^ set(d))} differ)")
    verdict(d.get("a.txt") == b"alpha 2" and d.get("m2.txt") == b"mac two" and m.get("d.txt") == b"delta 2" and m.get("d2.txt") == b"device two",
            "run 2: each side's edit and new file on the other")
    verdict("same.txt" not in d and os.path.exists(os.path.join(dev + ".removed", "same.txt")),
            "run 2: deleted on the Mac, unchanged on the device: removed there into its own folder, not lost")
    verdict(conflict_name not in m and os.path.exists(os.path.join(mac + ".removed", conflict_name)),
            "run 2: deleted on the device: removed on the Mac into the test host's folder (never the Trash)")
    verdict("big.bin" not in d and d.get("big-renamed.bin") == big and not os.path.exists(os.path.join(dev + ".removed", "big.bin")),
            "run 2: a rename on the Mac is a rename on the device (nothing removed, nothing sent again)")
    verdict(any("1 rename" in l for l in h.all("Sync: ")), "run 2: the host's log counts the rename")
    verdict(m.get("both.txt") == b"both, the Mac's" and any(n.startswith("both (") and b == b"both, the device's" for n, b in m.items()),
            "run 2: changed on both sides: both kept")
    verdict(d.get("edit-vs-delete.txt") == b"the Mac's edit", "run 2: deleted on the device but changed on the Mac: it comes back")

    # Run 3: nothing changed: nothing moves.
    h, text = run("sync3", 30)
    verdict("SYNC still" in text and "0 files placed" in text and "offered" not in text and visible(mac) == visible(dev),
            "run 3: nothing changed, nothing moves")
    verdict(any("is in sync with the Sill Folder" in l for l in h.all("Sync:")), "run 3: the host's log says in sync, with no name")
    known = [n for n in visible(mac)]
    verdict(not [l for l in h.all("Sync") for n in known if n in l], "run 3: no file's name in the host's log")

    # Run 4: the device's folder made anew and empty: nothing is removed on the Mac, everything comes back.
    before = visible(mac)
    os.rename(dev, dev + ".old"); os.makedirs(dev)
    h, text = run("sync4")
    verdict(visible(mac) == before and visible(dev) == before, "run 4: a folder made anew deletes nothing; it fills from the Mac")
    verdict(open(os.path.join(outside, "secret.txt")).read() == "SECRET" and sorted(os.listdir(outside)) == ["secret.txt"],
            "nothing outside the folders written")


def case_sync_hostile(out):
    print("== sync-hostile: a device that sends paths, links and offers the plan never asked for", flush=True)
    mac = os.path.join(out, "synch.mac"); dev = os.path.join(out, "synch.dev"); outside = os.path.join(out, "synch.outside")
    for d in (mac, dev, outside): os.makedirs(d, exist_ok=True)
    put(outside, "secret.txt", "SECRET"); put(mac, "m.txt", "mac")
    h = Host(out, "synch", env={"SILL_TEST_SYNC_DIR": mac})
    try:
        ident = paired(h, out)
        if ident is None: return
        sha = lambda b: base64.urlsafe_b64encode(hashlib.sha256(b).digest()).decode().rstrip("=")
        names = ["../escape.txt", "/tmp/sill-escape.txt", "a/b.txt", "..", ".hidden", "x\u0000y", "../synch.outside/secret.txt", "ok.txt"]
        listing = json.dumps({"op": "syncList", "folder": "11111111-2222-3333-4444-555555555555",
                              "entries": [{"name": n, "size": 5, "sha256": sha(b"EVIL!")} for n in names]
                                         + [{"name": "m.txt", "size": 3, "sha256": sha(b"mac")}]})
        offer1 = json.dumps({"op": "offer", "transfer": 77, "sync": True, "files": [{"id": 1, "name": "../escape.txt", "size": 5, "sha256": sha(b"EVIL!")}]})
        offer2 = json.dumps({"op": "offer", "transfer": 78, "sync": True, "files": [{"id": 2, "name": "other.txt", "size": 5, "sha256": sha(b"EVIL!")}]})
        offer3 = json.dumps({"op": "offer", "transfer": 79, "sync": True, "files": [{"id": 3, "name": "ok.txt", "size": 5, "sha256": sha(b"OTHER")}]})
        text, _ = client(h, "hostile", 20, "--tls", f"--sync-dir={dev}", "--device=Test iPhone", f"--raw49={listing}@8", f"--raw49={offer1}@10",
                         f"--raw49={offer2}@11", f"--raw49={offer3}@12", identity=ident)
    finally:
        h.stop()
    rounds = h.all("Test sync: round with")
    verdict(any("device 9 (7 left out)" in l for l in rounds), f"the hostile listing: every path, hidden name and NUL left out ({rounds[-1:] if rounds else 'no round'})")
    refused = []
    for l in text.splitlines():
        m_ = re.match(r"  files at [0-9.]+s: (\{.*\})$", l)
        if not m_: continue
        try: d_ = json.loads(m_.group(1))
        except ValueError: continue
        if d_.get("op") == "answer" and d_.get("transfer") in (77, 78, 79) and d_.get("accept") is False: refused.append((str(d_["transfer"]), d_.get("reason")))
    verdict(sorted(t for t, _ in refused) == ["77", "78", "79"] and all(r_ == "declined" for _, r_ in refused),
            f"offers of a path, of a file not asked for and of other bytes: each refused declined ({refused})")
    verdict(not os.path.lexists(os.path.join(out, "escape.txt")) and not os.path.lexists("/tmp/sill-escape.txt")
            and sorted(os.listdir(outside)) == ["secret.txt"] and open(os.path.join(outside, "secret.txt")).read() == "SECRET",
            "nothing written outside the folder")
    verdict(visible(mac) == {"m.txt": b"mac"}, "the Mac's folder holds only its own file")


def tree(d):
    """A folder as the Sill Folder syncs it, folders inside it too: path → bytes, or None for a folder (hidden items,
    links, packages and what they hold left out)."""
    out = {}
    for dp, dns, fns in os.walk(d):
        rel = os.path.relpath(dp, d)
        level = 0 if rel == "." else rel.count("/") + 1
        keep = []
        for n in sorted(dns):
            p = os.path.join(dp, n)
            if n.startswith(".") or os.path.islink(p) or re.search(r"\.[A-Za-z0-9]*[A-Za-z][A-Za-z0-9]*$", n) or level + 1 > 8: continue
            keep.append(n); out[n if rel == "." else f"{rel}/{n}"] = None
        dns[:] = keep
        for n in sorted(fns):
            p = os.path.join(dp, n)
            if n.startswith(".") or os.path.islink(p) or not os.path.isfile(p): continue
            b = open(p, "rb").read()
            if b[:4] == b"book" and b[8:12] == b"mark": continue
            out[n if rel == "." else f"{rel}/{n}"] = b
    return out


def mkput(d, rel, content):
    os.makedirs(os.path.dirname(os.path.join(d, rel)) or d, exist_ok=True)
    put(d, rel, content)


def case_sync_deep(out):
    print("== syncdeep: folders inside the Sill Folder, four runs, folders made, renamed, moved and deleted on both sides between them", flush=True)
    mac = os.path.join(out, "deep.mac"); dev = os.path.join(out, "deep.dev"); outside = os.path.join(out, "deep.outside")
    for d in (mac, dev, outside): os.makedirs(d, exist_ok=True)
    put(outside, "secret.txt", "SECRET")
    logo = os.urandom(1_500_000)
    mkput(mac, "Projects/Plan.txt", "mac plan"); mkput(mac, "Projects/Assets/logo.bin", logo); os.makedirs(os.path.join(mac, "Empty"))
    mkput(mac, "Projects/Old/notes.txt", "notes"); mkput(mac, "Projects/Old/Deeper/more.txt", "more")
    mkput(mac, "Tool.app/Contents/Info.plist", "package"); os.symlink(outside, os.path.join(mac, "Projects/outside-link"))
    mkput(dev, "Photos/2024/a.jpg", "jpeg a"); mkput(dev, "Photos/2024/b.jpg", "jpeg b"); os.makedirs(os.path.join(dev, "DevEmpty"))
    mkput(dev, "Projects/Plan.txt", "device plan"); mkput(dev, ".git/config", "hidden")
    chain = "/".join(f"L{i}" for i in range(1, 9))
    mkput(dev, chain + "/nine.txt", "9 parts"); mkput(dev, chain + "/L9/ten.txt", "too deep")
    remote = os.path.join(out, "deep1.remote")

    def run(label, seconds=55, extra=()):
        h = Host(out, label, env={"SILL_TEST_SYNC_DIR": mac, "SILL_TEST_REMOTE_DIR": remote})
        try:
            # Paired by the name it then says: a paired device's own record names it (the names work), so also a kept-both copy.
            ident = os.path.join(out, "deep1.id") if label != "deep1" else paired(h, out, "Test iPhone")
            if ident is None: return None, ""
            text, _ = client(h, label, seconds, "--tls", f"--sync-dir={dev}", "--sync-until-still", "--device=Test iPhone", *extra, identity=ident)
        finally:
            h.stop()
        return h, text

    def secret_nowhere():
        return all(b != b"SECRET" for d in (mac, dev) for b in tree(d).values())

    h, text = run("deep1")
    if h is None: return
    m, d = tree(mac), tree(dev)
    verdict("SYNC still" in text and m == d, f"run 1: both trees the same ({sorted(set(m) ^ set(d))} differ)")
    verdict(any("(depth 9)" in l for l in h.all("Test sync: round with")), "run 1: the round has folders (the client said sync 2)")
    verdict(d.get("Projects/Assets/logo.bin") == logo and m.get("Photos/2024/a.jpg") == b"jpeg a" and d.get("Projects/Old/Deeper/more.txt") == b"more",
            "run 1: files in folders, two and three deep, both ways")
    verdict(m.get("Empty", 1) is None and d.get("Empty", 1) is None and m.get("DevEmpty", 1) is None, "run 1: empty folders made on the other side")
    verdict(m.get("Projects/Plan.txt") == b"mac plan" and m.get("Projects/Plan (Test iPhone).txt") == b"device plan",
            "run 1: changed on both sides in a folder: the Mac's keeps the name, the device's beside it")
    verdict(m.get(chain + "/nine.txt") == b"9 parts" and not os.path.exists(os.path.join(mac, chain, "L9")), "run 1: 8 folders deep synced, the 9th left out")
    verdict(not os.path.exists(os.path.join(dev, "Tool.app")) and not os.path.lexists(os.path.join(dev, "Projects/outside-link"))
            and not os.path.exists(os.path.join(mac, ".git")), "run 1: a package, a link and a hidden folder stay where they are")
    verdict(secret_nowhere(), "run 1: no link followed")
    # Between runs: on the Mac a folder renamed, an empty one deleted, a file added; on the device a folder deleted,
    # an empty one moved into another, a file moved between folders.
    os.rename(os.path.join(mac, "Projects/Old"), os.path.join(mac, "Projects/Archive"))
    os.rmdir(os.path.join(mac, "Empty")); mkput(mac, "Projects/Assets/new.txt", "new on the Mac")
    shutil.rmtree(os.path.join(dev, "Photos")); os.rename(os.path.join(dev, "DevEmpty"), os.path.join(dev, "Projects/DevEmpty"))
    os.rename(os.path.join(dev, "Projects/Plan (Test iPhone).txt"), os.path.join(dev, "Projects/Assets/Plan (Test iPhone).txt"))
    h, text = run("deep2")
    m, d = tree(mac), tree(dev)
    verdict("SYNC still" in text and m == d, f"run 2: in sync again ({sorted(set(m) ^ set(d))} differ)")
    verdict(d.get("Projects/Archive/Deeper/more.txt") == b"more" and "Projects/Old" not in d
            and not os.path.exists(os.path.join(dev + ".removed", "Old")), "run 2: a folder renamed on the Mac: renamed on the device, nothing removed")
    verdict(os.path.isfile(os.path.join(mac + ".removed", "Photos/2024/a.jpg")) and "Photos" not in m,
            "run 2: a folder deleted on the device: on the Mac moved whole into the test host's own folder (never the Trash), all it held with it")
    verdict(os.path.isdir(os.path.join(dev + ".removed", "Empty")) and "Empty" not in d, "run 2: an empty folder deleted on the Mac: into the device's removed folder")
    verdict(m.get("Projects/DevEmpty", 1) is None and "DevEmpty" not in m, "run 2: an empty folder moved on the device: moved on the Mac")
    verdict(m.get("Projects/Assets/Plan (Test iPhone).txt") == b"device plan" and "Projects/Plan (Test iPhone).txt" not in m,
            "run 2: a file moved between folders on the device: moved on the Mac")
    renames = [l for l in h.all("Sync: ") if "rename" in l]
    verdict(any("3 renames" in l for l in renames), f"run 2: the host's log counts three renames ({renames[-1:] if renames else 'none'})")
    verdict(any("folder to the Trash" in l for l in h.all("Sync: ")), "run 2: and the folder to the Trash, by count")
    h, text = run("deep3", 30)
    verdict("SYNC still" in text and "0 files placed" in text and "offered" not in text and tree(mac) == tree(dev), "run 3: nothing changed, nothing moves")
    verdict(not [l for l in h.all("Sync") for n in ("Projects", "Archive", "Photos", "logo") if n in l], "run 3: no file's or folder's name in the host's log")
    # Run 4: a Mac before folders (SILL_TEST_SYNC_FLAT: its list says sync 1): the top level alone, nothing in a folder touched.
    mkput(dev, "flat-top.txt", "top"); mkput(dev, "Projects/flat-inner.txt", "inner")
    before_mac = tree(mac)
    h4 = Host(out, "deep4", env={"SILL_TEST_SYNC_DIR": mac, "SILL_TEST_REMOTE_DIR": remote, "SILL_TEST_SYNC_FLAT": "1"})
    try: text, _ = client(h4, "deep4", 40, "--tls", f"--sync-dir={dev}", "--sync-until-still", "--device=Test iPhone", identity=os.path.join(out, "deep1.id"))
    finally: h4.stop()
    m = tree(mac)
    verdict("SYNC still" in text and "sync=1" in text and any("(depth 1)" in l for l in h4.all("Test sync: round with")),
            "run 4: a Mac that says sync 1: the client lists the top level, the round has no folders")
    verdict(m.get("flat-top.txt") == b"top" and "Projects/flat-inner.txt" not in m and all(m.get(k) == v for k, v in before_mac.items()),
            "run 4: the top level synced; nothing in a folder sent, moved or removed")
    verdict(sorted(os.listdir(outside)) == ["secret.txt"] and open(os.path.join(outside, "secret.txt")).read() == "SECRET",
            "nothing outside the folders written")


def case_sync_deep_hostile(out):
    print("== syncdeep-hostile: a device that sends hostile paths, 300 folders and offers into places the plan never named", flush=True)
    mac = os.path.join(out, "deeph.mac"); dev = os.path.join(out, "deeph.dev"); outside = os.path.join(out, "deeph.outside")
    for d in (mac, dev, outside): os.makedirs(d, exist_ok=True)
    put(outside, "secret.txt", "SECRET"); mkput(mac, "Keep/m.txt", "mac")
    os.symlink(outside, os.path.join(mac, "Link"))
    h = Host(out, "deeph", env={"SILL_TEST_SYNC_DIR": mac})
    try:
        ident = paired(h, out)
        if ident is None: return
        sha = lambda b: base64.urlsafe_b64encode(hashlib.sha256(b).digest()).decode().rstrip("=")
        folder = lambda n: {"name": n, "size": 0, "sha256": "", "folder": True}
        fileent = lambda n: {"name": n, "size": 5, "sha256": sha(b"EVIL!")}
        hostile = [fileent(n) for n in ["../escape.txt", "Keep/../../escape.txt", "/tmp/sill-escape.txt", "Link/through.txt", "nofolder/x.txt",
                                        "a//b.txt", "Keep/.hidden", "Keep/x\u0000y"]]
        # "Link" is a folder on the device and a link on the Mac: its files are planned, and never written through the link.
        hostile += [folder(n) for n in ["../up", "Link", "Evil.app", "/abs", ".git"]] + [fileent("Evil.app/x"), fileent("Link/x")]
        hostile += [folder(f"F{i:03d}") for i in range(300)]
        listing = json.dumps({"op": "syncList", "folder": "11111111-2222-3333-4444-555555555555", "depth": 9, "entries": hostile + [folder("Keep"), {"name": "Keep/m.txt", "size": 3, "sha256": sha(b"mac")}]})
        offer1 = json.dumps({"op": "offer", "transfer": 77, "sync": True, "files": [{"id": 1, "name": "Keep/../../escape.txt", "size": 5, "sha256": sha(b"EVIL!")}]})
        offer2 = json.dumps({"op": "offer", "transfer": 78, "sync": True, "files": [{"id": 2, "name": "Link/through.txt", "size": 5, "sha256": sha(b"EVIL!")}]})
        offer3 = json.dumps({"op": "offer", "transfer": 79, "sync": True, "files": [{"id": 3, "name": "Keep/other.txt", "size": 5, "sha256": sha(b"EVIL!")}]})
        text, _ = client(h, "hostile", 25, "--tls", f"--sync-dir={dev}", "--device=Test iPhone", f"--raw49={listing}@8", f"--raw49={offer1}@12",
                         f"--raw49={offer2}@13", f"--raw49={offer3}@14", identity=ident)
    finally:
        h.stop()
    rounds = h.all("Test sync: round with")
    folders = [n for n in os.listdir(mac) if not n.startswith(".") and os.path.isdir(os.path.join(mac, n)) and not os.path.islink(os.path.join(mac, n))]
    verdict(len(folders) == 250 and any("(depth 9)" in l for l in rounds),
            f"300 folders listed: folders made on the Mac up to 250 in all, no more ({len(folders)}; {rounds[-1:] if rounds else 'no round'})")
    refused = []
    for l in text.splitlines():
        m_ = re.match(r"  files at [0-9.]+s: (\{.*\})$", l)
        if not m_: continue
        try: d_ = json.loads(m_.group(1))
        except ValueError: continue
        if d_.get("op") == "answer" and d_.get("transfer") in (77, 79) and d_.get("accept") is False: refused.append((str(d_["transfer"]), d_.get("reason")))
    verdict(sorted(t for t, _ in refused) == ["77", "79"] and all(r_ == "declined" for _, r_ in refused),
            f"offers of a path out of the folder and of a file the plan never asked for: each refused declined ({refused})")
    verdict(not os.path.lexists(os.path.join(out, "escape.txt")) and not os.path.lexists("/tmp/sill-escape.txt")
            and sorted(os.listdir(outside)) == ["secret.txt"] and open(os.path.join(outside, "secret.txt")).read() == "SECRET",
            "nothing written outside the folder, nothing through its link")
    verdict(not os.path.exists(os.path.join(mac, "Evil.app")) and not os.path.exists(os.path.join(mac, ".git")) and tree(mac).get("Keep/m.txt") == b"mac",
            "no package or hidden folder made; the Mac's own file as it was")


def main():
    if len(sys.argv) < 2: raise SystemExit(__doc__)
    out = os.path.abspath(sys.argv[1]); os.makedirs(out, exist_ok=True)
    which = sys.argv[2] if len(sys.argv) > 2 else "all"
    base = next((a.partition("=")[2] for a in sys.argv[3:] if a.startswith("--base=")), None)
    logs = next((a.partition("=")[2] for a in sys.argv[3:] if a.startswith("--logs=")), None)
    if which == "h2" and logs:
        # H2 judged again on the logs an earlier run saved (h2-branch.log, h2-main.log), no host started.
        h2_compare(open(os.path.join(logs, "h2-branch.log")).read(), open(os.path.join(logs, "h2-main.log")).read())
        failed = [w for ok, w in verdicts if not ok]
        print(f"files-check: {len(verdicts) - len(failed)} of {len(verdicts)} rules hold")
        sys.exit(1 if failed else 0)
    if not os.path.exists(HOST): raise SystemExit(f"no {HOST}: swift build -c release first")
    if which != "h2" and os.listdir(out):
        # An earlier run's files in OUT would count as this run's: its kept files turn this run's into "name 2", its
        # send.many holds 501 files (set-070-b, 2026-12-08: a second run into the same OUT read 49 of 56).
        raise SystemExit(f"{out} is not empty: give the gate a new folder")
    for name, case in [("send", case_send), ("refuse", case_refuse), ("hostile", case_hostile), ("lock", case_lock), ("give", case_give), ("pickplace", case_pickplace),
                       ("sync", case_sync), ("sync", case_sync_hostile), ("syncdeep", case_sync_deep), ("syncdeep", case_sync_deep_hostile)]:
        if which in (name, "all"): case(out)
    if which == "h2": case_h2(out, base)
    failed = [w for ok, w in verdicts if not ok]
    print(f"files-check: {len(verdicts) - len(failed)} of {len(verdicts)} rules hold")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
