#!/usr/bin/env python3
"""The keys the Mac does itself (kind 67, MacKeyHub) over real sessions on loopback: synthetic hosts that no key does anything on
(RecordedMacKeys: each says in its log what it was asked), one at a time, and sillclient.py's devices, paired and not. Needs
`swift build -c release` and a python3 with TLS 1.3 (/usr/local/bin/python3). About a minute, inside the heavy lock.

  keys     a paired device: every list names them all; every key pressed is asked of the stand-in once and answered; a look does
           nothing; the shortcuts by name; nothing but an address or a folder opened; junk skipped; the log names no shortcut and
           no address
  waiting  a folder macOS holds behind a question for 8 s: its device hears so after 5, a second press begins nothing, the other keys
           go on, and the end is a line in the log
  two      a second connection hears of Stay Awake turned on by the first, and only one that asked about it does
  unpaired a device that is not paired (Require pairing off): refused, nothing asked of the stand-in
  off      --no-device-shortcuts: `shortcut` in no list, its list and a run refused, the other keys as before
  locked   a locked Mac: no list names a key, every ask answered "locked", nothing asked of the stand-in
  plain    a host no device can pair with: no list names a key
  old      a device from before kind 67 (one that never sends it): it is sent none, and its session is as it was
usage: live.py OUT [case …]"""
import json, os, re, signal, subprocess, sys, threading, time

HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.dirname(os.path.dirname(HERE))
HOST, CLIENT = os.path.join(ROOT, ".build/release/SillHost"), os.path.join(ROOT, "Scripts/sillclient.py")
BASE_ENV = {"SILL_TEST_LOOPBACK": "1", "SILL_TEST_SOFTWARE_ENCODER": "1", "SILL_TEST_NO_ROUTER": "1", "SILL_TEST_NO_SCREEN": "1",
            "SILL_TEST_LOCK_IGNORE_MAC": "1"}
ALL = ["shortcut", "soundOutput", "muteMic", "switchApp", "leftHalf", "rightHalf", "fill", "nextDisplay", "open", "stayAwake", "ejectDisks",
       "pickColor", "sleep", "stageManager", "quickNote", "notificationCenter", "controlCenter",
       "forceQuit", "gameOverlay", "askSiri", "darkMode"]
MADE = "11111111-2222-3333-4444-555555555555"
verdicts = []


def verdict(ok, what, detail=""):
    verdicts.append(bool(ok))
    print(("ok   " if ok else "FAIL ") + what + ("" if ok or not detail else f"\n     {detail}"), flush=True)


class Host:
    """One synthetic host: its log's lines, its port on 127.0.0.1."""
    def __init__(self, out, label, env=None, args=("--pairing",)):
        self.out, self.label, self.lines = out, label, []
        remote = os.path.join(out, label + ".remote"); os.makedirs(remote, exist_ok=True); os.chmod(remote, 0o700)
        e = {**os.environ, **BASE_ENV, "SILL_TEST_REMOTE_DIR": remote, **(env or {})}
        self.p = subprocess.Popen(["nice", "-n", "10", HOST, "--synthetic", *args], stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                  env=e, start_new_session=True, text=True, bufsize=1)
        threading.Thread(target=lambda: [self.lines.append(l.rstrip("\n")) for l in self.p.stdout], daemon=True).start()
        self.port = None
        for _ in range(150):
            time.sleep(0.1)
            r = subprocess.run(["lsof", "-nP", "-a", "-p", str(self.p.pid), "-iTCP", "-sTCP:LISTEN"], capture_output=True, text=True)
            if re.findall(r"(\*|\[::\]|0\.0\.0\.0):(\d+) \(LISTEN\)", r.stdout): self.stop(); raise SystemExit(f"{label}: a listener not on loopback")
            ports = re.findall(r"127\.0\.0\.1:(\d+) \(LISTEN\)", r.stdout)
            if ports: self.port = ports[0]; break
        if self.port is None: self.stop(); raise SystemExit(f"{label}: no listening port")

    def stop(self):
        if self.p.poll() is None:
            os.killpg(self.p.pid, signal.SIGTERM)
            try: self.p.wait(3)
            except subprocess.TimeoutExpired: os.killpg(self.p.pid, signal.SIGKILL); self.p.wait()
        open(os.path.join(self.out, self.label + ".host.log"), "w").write("\n".join(self.lines) + "\n")

    def all(self, pattern): return [l for l in list(self.lines) if re.search(pattern, l)]

    def start(self, label, seconds, *args, identity=None):
        p = subprocess.Popen([sys.executable, "-I", CLIENT, self.port, str(seconds), "none", *args, *([f"--identity={identity}"] if identity else [])],
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, env={**os.environ, **BASE_ENV})
        return label, seconds, p

    def end(self, started):
        label, seconds, p = started
        try: text = p.communicate(timeout=seconds + 30)[0]
        except subprocess.TimeoutExpired: p.kill(); text = p.communicate()[0]
        open(os.path.join(self.out, f"{self.label}-{label}.client.log"), "w").write(text)
        return text

    def run(self, label, seconds, *args, identity=None): return self.end(self.start(label, seconds, *args, identity=identity))

    def pair(self, name="a"):
        """A paired device's identity, by the host's own link."""
        for _ in range(50):
            links = [m.group(1) for l in list(self.lines) if (m := re.search(r"(sill://pair\S+)", l))]
            if links: break
            time.sleep(0.1)
        identity = os.path.join(self.out, f"{self.label}-{name}.id")
        text = self.run(f"pair-{name}", 1, f"--pair-url={links[-1]}", identity=identity)
        if "PAIR ok" not in text: raise SystemExit(f"{self.label}: pairing failed: {text[-300:]}")
        return identity


def answers(text): return [json.loads(a) for a in re.findall(r"macKey at [\d.]+s: (\{.*\})", text)]
def by_number(text): return {a["n"]: a for a in answers(text) if "n" in a}
def lists(text): return [m.group(1).split(",") if (m := re.search(r" macKeys=(\S+)", l)) else None for l in text.splitlines() if "windowList:" in l]
def timed(asks, start=1.0, step=0.2): return [f"--mac-key={a}@{start + i * step:.1f}" for i, a in enumerate(asks)]


def keys(out):
    h = Host(out, "keys")
    try:
        identity = h.pair()
        asks = ["shortcut?", "soundOutput?", "soundOutput", "muteMic", "switchApp", "leftHalf", "rightHalf", "fill", "nextDisplay", "open=getsill.app",
                "open=~/Downloads", "open=file:///etc/passwd", "stayAwake=on", "stayAwake?", "ejectDisks", "pickColor", "stageManager", "quickNote", "notificationCenter",
                "controlCenter", "forceQuit", "gameOverlay", "askSiri", "darkMode", f"shortcut={MADE}", "shortcut=--help", "fold", "sleep"]
        text = h.run("a", 8, "--tls", *timed(asks), "--raw67=6e6f@6.2", "--raw67=@6.3", "--mac-key=fill@6.5", identity=identity)
        got = by_number(text)
        verdict(lists(text) and all(l == ALL for l in lists(text)), "every window list names the keys", str(lists(text)[:2]))
        verdict(sorted(got) == list(range(1, len(asks) + 2)), "every ask answered once, junk not at all and the session goes on", str(sorted(got)))
        names = {i + 1: a for i, a in enumerate(asks)}
        n = {a: i for i, a in names.items()}
        verdict([i["name"] for i in got[n["shortcut?"]].get("items", [])] == ["My Day", "Lights Off (All)"], "the shortcuts, by name", str(got.get(1)))
        verdict(got[n["soundOutput?"]].get("say") == "MacBook Pro Speakers" and got[n["soundOutput"]].get("say") == "Studio Display", "the speaker that plays, then the next")
        done = ["soundOutput", "muteMic", "switchApp", "leftHalf", "rightHalf", "fill", "nextDisplay", "open=getsill.app", "open=~/Downloads", "stayAwake=on",
                "pickColor", "stageManager", "quickNote", "notificationCenter", "controlCenter", "forceQuit", "gameOverlay", "askSiri", "darkMode", f"shortcut={MADE}", "sleep"]
        verdict(all(got[n[a]].get("done") is True for a in done), "every key done", str([a for a in done if got[n[a]].get("done") is not True]))
        verdict(got[n["ejectDisks"]].get("done") is False and "Backup" in got[n["ejectDisks"]].get("say", ""), "a disk in use is said")
        verdict([got[n[a]].get("why") for a in ("open=file:///etc/passwd", "shortcut=--help", "fold")] == ["notThat", "notThat", "unknown"], "what is refused, and why")
        verdict(got[n["stayAwake?"]].get("on") is True and got[n["muteMic"]].get("on") is True, "the toggles say how they stand")
        said = [l for l in h.all(r"^Test key: would ") if "list the shortcuts" not in l]
        # The twenty-two of `asks` that reach it, and the one pressed after the junk.
        verdict(len(said) == 23 and not any("passwd" in l or "--help" in l for l in said), "the stand-in was asked for each once, for a look for nothing", "\n     ".join(said))
        begun = h.all(r"^Key from .*, taken\.$")
        # Every press but the two refused before they begin (a shortcut that is none, a key it does not know), and the one after the junk.
        verdict(len(begun) == sum(not a.endswith("?") for a in asks) - 2 + 1, "a line as each press begins", "\n     ".join(begun))
        log = [l for l in h.all(r"^Key from ") if l not in begun]
        verdict(len(log) == len(asks) + 1 and not any(w in l for l in log for w in ("My Day", MADE, "getsill", "Downloads", "fold")), "a line in the log for each, with nothing of the person's",
                "\n     ".join(log))
    finally: h.stop()


def waiting(out):
    """A folder that macOS holds for 8 s behind a question."""
    h = Host(out, "waiting", {"SILL_TEST_KEY_HOLD": "8"})
    try:
        text = h.run("a", 13, "--tls", "--mac-key=open=~/Documents@1", "--mac-key=open=~/Documents@2", "--mac-key=open=getsill.app@2.5", "--mac-key=fill@3",
                     "--mac-key=open=~/Documents@7", identity=h.pair())
        got = by_number(text)
        at = {json.loads(a)["n"]: float(t) for t, a in re.findall(r"macKey at ([\d.]+)s: (\{.*\})", text) if "n" in json.loads(a)}
        verdict([got.get(i, {}).get("why") for i in range(1, 6)] == ["waiting", "busy", None, None, "busy"], "waiting: the folder said as not opened yet, pressed again as still waiting, the other keys done", str(got))
        verdict("take a look at its screen" in got.get(1, {}).get("say", "") and 5.5 <= at.get(1, 0) <= 7.5, "waiting: five seconds after the press, with where to look", str(at))
        verdict(all(at.get(i, 99) < 4 for i in (2, 3, 4)), "waiting: nothing else waits with it", str(at))
        verdict(len(h.all(r"^Test key: would open the folder")) == 1, "waiting: begun once")
        verdict(len(h.all(r"^Key from .*: Open, done in the end, [89] s after it was taken\.$")) == 1, "waiting: its end is in the log", str(h.all(r"^Key from ")))
    finally: h.stop()


def two(out):
    h = Host(out, "two")
    try:
        a = h.pair("a")
        first = h.start("a", 5, "--tls", "--mac-key=stayAwake@2.5", identity=a)
        asked = h.start("b", 5, "--tls", "--mac-key=stayAwake?@1", identity=a)
        silent = h.start("c", 5, "--tls", identity=a)
        x, y, z = h.end(first), h.end(asked), h.end(silent)
        verdict([p for p in answers(y) if "n" not in p] == [{"key": "stayAwake", "on": True}], "a connection that asked about Stay Awake hears that it is on", str(answers(y)))
        verdict(answers(z) == [] and len(answers(x)) == 1, "one that did not hears nothing, and the one that pressed hears once", str((answers(x), answers(z))))
    finally: h.stop()


def refused(out, label, why, args, env=None, client=("--tls",), pairs=True, names=None):
    h = Host(out, label, env, args)
    try:
        identity = h.pair() if pairs else os.path.join(out, label + "-none.id")
        text = h.run("a", 4, *client, *timed(["shortcut?", "fill", "sleep", f"shortcut={MADE}"]), identity=identity)
        got = by_number(text)
        verdict(len(got) == 4 and all(g.get("why") == why and not g.get("done") and "items" not in g for g in got.values()), f"{label}: every ask answered with {why}", str(got))
        verdict(not h.all(r"^Test key: "), f"{label}: nothing asked of the stand-in", str(h.all(r"^Test key: ")))
        verdict(all(l == names for l in lists(text)) and lists(text), f"{label}: the list names {'the keys' if names else 'none'}", str(lists(text)[:2]))
    finally: h.stop()


def unpaired(out):
    refused(out, "unpaired", "notPaired", ("--pairing",), {"SILL_TEST_REQUIRE_PAIRING": "0"}, client=("--tls", "--pin=none"), pairs=False, names=ALL)


def locked(out): refused(out, "locked", "locked", ("--pairing",), {"SILL_TEST_LOCKED": "1"})


def off(out):
    h = Host(out, "off", args=("--pairing", "--no-device-shortcuts"))
    try:
        text = h.run("a", 3, "--tls", *timed(["shortcut?", f"shortcut={MADE}", "fill"]), identity=h.pair())
        got = by_number(text)
        verdict(lists(text) and all(l == ALL[1:] for l in lists(text)), "off: `shortcut` is in no list")
        verdict([got.get(i, {}).get("why") for i in (1, 2, 3)] == ["off", "off", None] and got[3].get("done") is True, "off: no list and no run, the other keys as before", str(got))
        verdict(h.all(r"^Test key: ") == ["Test key: would move the window (fill)."], "off: the stand-in was asked for the other key alone")
    finally: h.stop()


def plain(out):
    h = Host(out, "plain", args=())
    try: verdict(lists(t := h.run("a", 2)) and all(l is None for l in lists(t)), "a host no device can pair with names no key")
    finally: h.stop()


def old(out):
    h = Host(out, "old")
    try:
        text = h.run("a", 3, "--tls", identity=h.pair())
        verdict("macKey at" not in text and lists(text) and "EXIT" not in text, "a device from before the keys is sent none of it, and its session is as it was")
    finally: h.stop()


CASES = {"keys": keys, "waiting": waiting, "two": two, "unpaired": unpaired, "off": off, "locked": locked, "plain": plain, "old": old}
if __name__ == "__main__":
    out = os.path.abspath(sys.argv[1]); os.makedirs(out, exist_ok=True)
    for name in sys.argv[2:] or list(CASES): CASES[name](out)
    print(f"{verdicts.count(False)} of {len(verdicts)} failed; logs in {out}")
    sys.exit(verdicts.count(False))
