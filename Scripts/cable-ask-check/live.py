#!/usr/bin/env python3
"""Pairing over the USB cable, live on a loopback test host (CableAsk): with the switch on, as it always was (docs/home-pairing-plan.md, H7);
with it off, asked on the Mac, whose answer SILL_TEST_CABLE_ANSWER gives in the window's place.

    /usr/local/bin/python3 Scripts/cable-ask-check/live.py OUT [HOST]     HOST: a built SillHost (.build/release/SillHost)

lo0 stands in for the cable (SILL_TEST_CABLE_INTERFACE=lo0), so every host listens on fe80::1%lo0 alone: nothing leaves this
Mac. Needs a Python with TLS 1.3. Each host runs under a minute; OUT gets each host's log and each client's output."""
import json, os, re, shutil, subprocess, sys, time

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
if len(sys.argv) < 2: sys.exit(__doc__)
OUT = os.path.abspath(sys.argv[1]); HOST = sys.argv[2] if len(sys.argv) > 2 else os.path.join(ROOT, ".build/release/SillHost")
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
ENV = dict(os.environ, SILL_TEST_LOOPBACK="1", SILL_TEST_SOFTWARE_ENCODER="1", SILL_TEST_NO_ROUTER="1", SILL_TEST_NO_SCREEN="1",
           SILL_TEST_LOCK_IGNORE_MAC="1", SILL_TEST_CABLE_INTERFACE="lo0", SILL_TEST_ASK_FROM_THIS_MAC="1")
fails = passes = 0

def check(name, ok):
    global fails, passes
    print(("ok   " if ok else "FAIL ") + name, flush=True)
    if ok: passes += 1
    else: fails += 1

class Host:
    """`SillHost --synthetic --pairing` with `args`, its identity in a folder of its own, stopped at the end of the `with`."""
    def __init__(self, name, *args, **env):
        self.name, self.args = name, list(args)
        self.store = os.path.join(OUT, name + "-store"); os.makedirs(self.store, mode=0o700)
        self.log = os.path.join(OUT, name + ".log")
        self.env = dict(ENV, SILL_TEST_REMOTE_DIR=self.store, **env)
    def __enter__(self):
        self.p = subprocess.Popen([HOST, "--synthetic", "--pairing", *self.args], env=self.env, stdout=open(self.log, "w"), stderr=subprocess.STDOUT)
        self.port = None
        for _ in range(100):
            r = subprocess.run(["/usr/sbin/lsof", "-nP", "-a", "-p", str(self.p.pid), "-iTCP", "-sTCP:LISTEN"], capture_output=True, text=True)
            if re.search(r"(\*|\[::\]|0\.0\.0\.0):\d+ \(LISTEN\)", r.stdout): self.__exit__(); raise SystemExit(f"{self.name}: a listener not on loopback")
            m = re.findall(r":(\d+) \(LISTEN\)", r.stdout)
            if m: self.port = int(m[0]); break
            time.sleep(0.1)
        if not self.port: check(f"{self.name}: a host with a port", False)
        return self
    def __exit__(self, *_):
        self.p.terminate()
        try: self.p.wait(5)
        except subprocess.TimeoutExpired: self.p.kill(); self.p.wait()
    def text(self): return open(self.log, errors="replace").read()
    def client(self, who, *flags, wait=True, seconds=0):
        """One sillclient run as device `who` (its key is kept between runs): its output, or the running process."""
        d = os.path.join(OUT, f"{self.name}-{who}"); os.makedirs(d, mode=0o700, exist_ok=True)
        cmd = [sys.executable, os.path.join(ROOT, "Scripts/sillclient.py"), str(self.port), str(seconds), "none", "--host=fe80::1%lo0", f"--identity={d}",
               f"--device={who}", *flags]
        p = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        if not wait: return p
        out = p.communicate(timeout=60)[0]
        open(os.path.join(OUT, f"{self.name}-clients.txt"), "a").write(f"== {who} {' '.join(flags)}\n{out}\n")
        return out
    def paired(self):
        f = os.path.join(self.store, "paired.json")
        return json.load(open(f)) if os.path.exists(f) else []
    def questions(self): return len(re.findall(r"^.*Cable question: Allow", self.text(), re.M))

CABLE = "--pair-ask=cable"
def last(out): return (re.findall(r"^  pairResult: (.*)$", out, re.M) or ["{}"])[-1]
def answer(out): r = json.loads(last(out)); return r.get("method") if r.get("ok") else r.get("reason")
def waited(out): return re.findall(r"^ASK waiting: (\S+)$", out, re.M)

# The switch on (--pair-cable): H7 of docs/home-pairing-plan.md, as it was.
with Host("on", "--pair-cable", SILL_TEST_CABLE_ANSWER="none") as h:
    out = h.client("first", CABLE); r = json.loads(last(out))
    check("on: the cable pairs by itself, ok with method cable, no proof, a 32-byte recognition key", r.get("ok") is True and r.get("method") == "cable" and "proof" not in r
          and "waiting" not in r and len(r.get("recognitionKey", "")) == 43)
    check("on: its line and its record, with the device and no serial", "over the USB cable (fe80::1%lo0)." in h.text() and [d["method"] for d in h.paired()] == ["cable"]
          and len(h.paired()[0].get("cableDevice", "")) == 22 and "TEST" not in json.dumps(h.paired()))
    check("on: then its session runs", "TLS refused" not in h.client("first", "--tls", seconds=2) and "Client connected" in h.text())
    check("on: without the claim, the code", answer(h.client("second", "--pair-ask")) == "shown")
    check("on: another key of the same device, the code", answer(h.client("second", CABLE)) == "shown")
    check("on: the first key again, ok, and no second line", answer(h.client("first", CABLE)) == "cable" and h.text().count("over the USB cable (fe80") == 1)
    check("on: a device that waits is answered at once, the same way", answer(h.client("first", CABLE, "--pair-waits=5")) == "cable")
    check("on: a device that asks with no tap pairs nothing", answer(h.client("third", CABLE, "--pair-plugged", "--pair-waits=5")) == "closed" and len(h.paired()) == 1)
    check("on: nobody at the Mac was asked", h.questions() == 0)
with Host("on-locked", "--pair-cable", SILL_TEST_LOCKED="1") as h:
    check("on, the Mac locked: locked, nothing saved", answer(h.client("first", CABLE)) == "locked" and h.paired() == [])

# Off, nobody answers.
with Host("off-nobody", SILL_TEST_CABLE_ANSWER="none") as h:
    r = json.loads(last(h.client("older", CABLE)))
    check("off: a device from before is told once what to do", sorted(r) == ["message", "ok", "reason"] and r["reason"] == "asking"
          and re.fullmatch(r"Click Allow on (.+), then tap \1 again\.", r["message"]) is not None)
    out = h.client("older", CABLE, "--pair-waits=4")
    check("off: asked again while the question is up, the same question; a device that waits hears it is up", waited(out) == ["asking"] and h.questions() == 1)
    check("off: another key of that device meanwhile gets the code", answer(h.client("other", CABLE)) == "shown")
    check("off: nothing is paired while nobody answers", h.paired() == [])
    h.client("older", "--pair-cancel")
    check("off: the device needs it no longer: the question goes", "no longer needs an answer; no longer asking." in h.text() and "Cable question: gone" in h.text())

# Off, Allow.
with Host("off-allow", SILL_TEST_CABLE_ANSWER="allow:1.5") as h:
    out = h.client("first", CABLE, "--pair-waits=15")
    check("off, Allow: the device waits, then ok with method cable", waited(out) == ["asking"] and answer(out) == "cable" and [d["method"] for d in h.paired()] == ["cable"])
    check("off, Allow: then its session runs", "TLS refused" not in h.client("first", "--tls", seconds=2) and "Client connected" in h.text())
    check("off: already paired, answered at once, tapped or not, and not asked about", answer(h.client("first", CABLE)) == "cable"
          and answer(h.client("first", CABLE, "--pair-plugged", "--pair-waits=5")) == "cable" and h.questions() == 1 and len(h.paired()) == 1)
with Host("off-allow-older", SILL_TEST_CABLE_ANSWER="allow:1") as h:
    one = answer(h.client("older", CABLE)); time.sleep(2)
    check("off, Allow, a device from before: asking, then ok at its second tap", one == "asking" and answer(h.client("older", CABLE)) == "cable" and len(h.paired()) == 1)

# Off, Don't Allow.
with Host("off-deny", SILL_TEST_CABLE_ANSWER="deny:1") as h:
    out = h.client("first", CABLE, "--pair-plugged", "--pair-waits=15")
    check("off, Don't Allow: the device waits, then declined, nothing paired", waited(out) == ["asking"] and answer(out) == "declined" and h.paired() == [])
    out = h.client("first", CABLE, "--pair-waits=5"); older = json.loads(last(h.client("older", CABLE)))
    check("off: declined at once from then on, any key of that device, with words for one from before", waited(out) == [] and answer(out) == "declined"
          and older.get("reason") == "declined" and "unplug it and plug it back in" in older.get("message", "") and h.questions() == 1)

# Off, the Mac locked as the device asks, then unlocked.
flag = os.path.join(OUT, "locked"); open(flag, "w").write("1")
with Host("off-locked", SILL_TEST_CABLE_ANSWER="allow:0.5", SILL_TEST_LOCKED_FILE=flag, SILL_TEST_LOCK_NOTE="9 com.apple.screenIsUnlocked") as h:
    started = time.time()
    check("off, locked: a device from before gets locked, and nothing is asked yet", answer(h.client("first", CABLE)) == "locked" and h.questions() == 0)
    p = h.client("first", CABLE, "--pair-waits=25", wait=False)
    time.sleep(max(0, 7 - (time.time() - started))); open(flag, "w").write("0")
    out = p.communicate(timeout=60)[0]
    check("off, locked: the question comes up at the unlock, the device hears each step, and Allow pairs", waited(out)[:1] == ["locked"] and "asking" in waited(out)
          and answer(out) == "cable" and h.questions() == 1 and len(h.paired()) == 1)
    if fails: print(out)

# A host that cannot ask (SillHost by itself): the code, and never a pairing by itself.
with Host("off-cli") as h:
    check("off, a host with no way to ask: the code", answer(h.client("first", CABLE)) == "shown" and h.paired() == []
          and "this Mac doesn’t pair over the cable by itself" in h.text())

print(f"ALL PASS ({passes})" if not fails else f"{fails} FAIL, {passes} pass")
sys.exit(1 if fails else 0)
