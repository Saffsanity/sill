#!/usr/bin/env python3
"""TEST ONLY: the menu bar icon that matches the app icon of the device that connected last (issue #495), from a device's
hello to Sill for Mac's status item, on loopback. Two test clients are paired with .build/release/SillHost --synthetic
--pairing (a throwaway identity in a folder of the test's own), then the bare .build/release/SillMenuBar --synthetic runs
on the same folder and the clients connect to it with Scripts/sillclient.py's --app-icon. Judged by the app's own log
("Menu bar icon: …", a line for each change of the drawing) and by what it keeps in its defaults (the domain
SillMenuBar, deleted before and after: never Sill.app's). Nothing reaches the encoder, the router, a screen capture or
any network but loopback; the app's status item shows in this Mac's menu bar while it runs (under 30 s each time).
Prints a verdict per rule; exits 1 on any FAIL. Needs a Python whose OpenSSL has TLS 1.3 (not macOS's /usr/bin/python3).

    /usr/local/bin/python3 Scripts/menu-icon-check/live.py OUT      OUT new or empty, else refused"""
import os, re, signal, subprocess, sys, threading, time

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
HOST, APP = (os.path.join(ROOT, ".build/release", n) for n in ("SillHost", "SillMenuBar"))
CLIENT = os.path.join(ROOT, "Scripts/sillclient.py")
ENV = {"SILL_TEST_LOOPBACK": "1", "SILL_TEST_SOFTWARE_ENCODER": "1", "SILL_TEST_NO_ROUTER": "1", "SILL_TEST_NO_SCREEN": "1",
       "SILL_TEST_LOCK_IGNORE_MAC": "1"}
verdicts = []


def verdict(ok, what):
    verdicts.append(ok)
    print(("ok   " if ok else "FAIL ") + what, flush=True)


class Run:
    """The host or the bare app on the test's identity folder: its lines, its port."""
    def __init__(self, out, label, *command):
        self.out, self.label, self.lines = out, label, []
        env = {**os.environ, **ENV, "SILL_TEST_REMOTE_DIR": os.path.join(out, "remote")}
        self.p = subprocess.Popen(["nice", "-n", "10", *command], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=env,
                                  start_new_session=True, text=True, bufsize=1)
        threading.Thread(target=lambda: self.lines.extend(iter(self._line, None)), daemon=True).start()
        self.port = None
        for _ in range(150):
            time.sleep(0.1)
            r = subprocess.run(["lsof", "-nP", "-a", "-p", str(self.p.pid), "-iTCP", "-sTCP:LISTEN"], capture_output=True, text=True)
            if re.search(r"(\*|\[::\]|0\.0\.0\.0):\d+ \(LISTEN\)", r.stdout): self.stop(); raise SystemExit(f"{label}: a listener not on loopback")
            ports = re.findall(r"127\.0\.0\.1:(\d+) \(LISTEN\)", r.stdout)
            if ports: self.port = ports[0]; break
        if self.port is None: self.stop(); raise SystemExit(f"{label}: no listening port")

    def _line(self):
        line = self.p.stdout.readline()
        return line.rstrip("\n") if line else None

    def stop(self):
        if self.p.poll() is None:
            os.killpg(self.p.pid, signal.SIGTERM)
            try: self.p.wait(5)
            except subprocess.TimeoutExpired: os.killpg(self.p.pid, signal.SIGKILL); self.p.wait()
        open(os.path.join(self.out, self.label + ".log"), "w").write("\n".join(self.lines) + "\n")

    def icons(self): return [m.group(1) for l in list(self.lines) if (m := re.search(r"Menu bar icon: (.*)$", l))]

    def said(self, words, seconds=4):
        """The last "Menu bar icon:" line is `words` within `seconds`."""
        for _ in range(int(seconds * 10)):
            if self.icons()[-1:] == [words]: return True
            time.sleep(0.1)
        return False


def client(run, who, seconds, *args, wait=True):
    p = subprocess.Popen([sys.executable, "-I", CLIENT, run.port, str(seconds), "none", "--tls", f"--identity={run.out}/{who}", *args],
                         stdout=open(os.path.join(run.out, f"{run.label}-{who}-{len(verdicts)}.client.log"), "w"), stderr=subprocess.STDOUT,
                         env={**os.environ, **ENV})
    if wait: p.wait(seconds + 20)
    return p


def pair(out, who):
    """`who` paired through the test host's link (one link a run), named `who`."""
    host = Run(out, f"pair-{who}", HOST, "--synthetic", "--pairing")
    try:
        link = None
        for _ in range(60):
            link = next((m.group(1) for l in list(host.lines) if (m := re.search(r"(sill://pair\S+)", l))), None)
            if link: break
            time.sleep(0.1)
        r = subprocess.run([sys.executable, "-I", CLIENT, host.port, "1", "none", f"--pair-url={link}", f"--identity={out}/{who}", f"--device={who}"],
                           capture_output=True, text=True, timeout=30, env={**os.environ, **ENV})
        ok = link is not None and "PAIR ok" in r.stdout
        if not ok: print(r.stdout[-600:] + r.stderr[-600:])
        verdict(ok, f"{who} is paired with the test Mac")
    finally: host.stop()


def kept(key):
    r = subprocess.run(["defaults", "read", "SillMenuBar", key], capture_output=True, text=True)
    return re.findall(r'"([^"]+)"', r.stdout) if r.returncode == 0 else None


def app(out, label, *args): return Run(out, label, APP, "--synthetic", "-SillLogFile", os.path.join(out, label + ".sill.log"), *args)


def main():
    if len(sys.argv) != 2: raise SystemExit(__doc__)
    out = os.path.abspath(sys.argv[1])
    os.makedirs(out, exist_ok=True)
    if os.listdir(out): raise SystemExit(f"{out} is not empty")
    os.makedirs(os.path.join(out, "remote"), mode=0o700)
    forget = lambda: subprocess.run(["defaults", "delete", "SillMenuBar"], capture_output=True)
    forget()
    runs = []
    try:
        pair(out, "iPhone"); pair(out, "iPad")

        a = app(out, "follows", "-requirePairing", "NO", "-SillUnpairAfter", "26"); runs.append(a)
        time.sleep(1)
        verdict(a.icons() == [], "the switch on and no device yet: the original, as ever, and no line")
        phone = client(a, "iPhone", 14, "--app-icon=retroBlue,houseplant@4", wait=False)
        verdict(a.said("Sill Blue, as on iPhone."), "a paired device connects with Sill Blue: the menu bar shows it")
        verdict(a.said("Houseplant, as on iPhone.", 7), "it picks Houseplant during its session: the menu bar follows with its next report")
        client(a, "iPad", 3, "--app-icon=windowsill")
        verdict(a.said("Windowsill, as on iPad.", 1), "another paired device connects: its icon now, the first still connected")
        client(a, "iPhone", 2)                                       # a device from before the field
        client(a, "stranger", 3, "--pin=none", "--app-icon=glassPhone")
        client(a, "iPad", 2, "--app-icon=wind%20owsill")             # no name: nothing said
        phone.wait(30)
        n = len(a.icons())
        verdict(a.icons()[-1:] == ["Windowsill, as on iPad."] and n == 3,
                f"an older device, one that is not paired and a word that is no name change nothing ({n} lines in all)")
        saved = kept("deviceIcons")
        verdict(saved is not None and len(saved) == 2 and saved[0].endswith(" houseplant") and saved[1].endswith(" windowsill"),
                f"kept by device, the last at the end: {saved}")
        time.sleep(max(0, 26.5 - 1 - 14 - 1))
        verdict(a.said("Original, until a paired device says its own.", 12) and not kept("deviceIcons"),
                "both devices removed: the original again, nothing kept")
        a.stop()

        subprocess.run(["defaults", "write", "SillMenuBar", "deviceIcons", "-array", saved[0], saved[1]] if saved else ["true"])
        b = app(out, "again"); runs.append(b)
        verdict(b.said("Windowsill, as on the device that connected last."), "Sill opened again: the last device's icon from the start")
        b.stop()

        c = app(out, "chosen", "-menuBarIconFollows", "0", "-menuBarIcon", "laptopFold"); runs.append(c)
        verdict(c.said("Laptop Fold, chosen on this Mac."), "the switch off: the icon chosen in Settings")
        c.stop()
    finally:
        for r in runs: r.stop()
        forget()
    print(f"{sum(verdicts)} of {len(verdicts)} verdicts passed")
    sys.exit(0 if all(verdicts) else 1)


main()
