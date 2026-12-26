#!/usr/bin/env python3
"""The loopback gate of kind 63, when the Mac's apps were last used and updated (AppDatesHub). One synthetic SillHost on 127.0.0.1
alone, three sillclient.py devices against it:
  asks    asks for both dates: each answered once, with dates of this Mac's own apps (read only: nothing of them is changed),
          macOS's own apps named for "updated" alone; a word the host does not know is answered nothing; the same date asked
          again within 2 s is answered from the same read
  quiet   never asks: gets none
  locked  a second host that reads its Mac as locked (SILL_TEST_LOCKED) answers nothing
Between them the host reads its apps' dates twice in all, never by itself. The exit status is the number of failed gates.
usage: gate.py ROOT OUT"""
import os, re, signal, subprocess, sys, time

ROOT, OUT = sys.argv[1], sys.argv[2]
os.makedirs(OUT, exist_ok=True)
CLIENT = os.path.join(ROOT, "Scripts/sillclient.py")
failures = 0


def gate(name, ok, detail=""):
    global failures
    print(("ok   " if ok else "FAIL ") + name + (f": {detail}" if detail and not ok else ""))
    if not ok: failures += 1


def run(label, devices, seconds, **more):
    """One host and its devices at once: the host's log, and each device's."""
    env = dict(os.environ, SILL_TEST_LOOPBACK="1", SILL_TEST_SOFTWARE_ENCODER="1", SILL_TEST_NO_ROUTER="1", SILL_TEST_NO_SCREEN="1", **more)
    log = os.path.join(OUT, f"{label}-host.log")
    host = subprocess.Popen(["nice", "-n", "10", os.path.join(ROOT, ".build/release/SillHost"), "--synthetic"], stdout=open(log, "w"),
                            stderr=subprocess.STDOUT, env=env, start_new_session=True)
    said = {}
    try:
        port = None
        for _ in range(150):
            time.sleep(0.1)
            r = subprocess.run(["lsof", "-nP", "-a", "-p", str(host.pid), "-iTCP", "-sTCP:LISTEN"], capture_output=True, text=True)
            found = re.findall(r"127\.0\.0\.1:(\d+) \(LISTEN\)", r.stdout)
            if found: port = found[0]; break
        if port is None: raise SystemExit(f"{label}: no listening port")
        time.sleep(1.5)     # its look at the apps lands
        started = {n: subprocess.Popen([sys.executable, CLIENT, port, str(seconds), "desktop", f"--device={n}", *a], stdout=subprocess.PIPE,
                                       stderr=subprocess.STDOUT, text=True) for n, a in devices.items()}
        for n, p in started.items():
            said[n] = p.communicate(timeout=seconds + 30)[0]
            open(os.path.join(OUT, f"{label}-{n}.log"), "w").write(said[n])
    finally:
        if host.poll() is None:
            os.killpg(host.pid, signal.SIGTERM)
            try: host.wait(5)
            except subprocess.TimeoutExpired: os.killpg(host.pid, signal.SIGKILL); host.wait()
    return open(log, errors="replace").read(), said


ASKS = ["--app-dates=used@1", "--app-dates=used@1.8", "--app-dates=opened@2.5", "--app-dates=updated@3"]
log, said = run("open", {"asks": ASKS, "quiet": []}, 6, SILL_TEST_LOCK_IGNORE_MAC="1")
heard = re.findall(r"appDates at [\d.]+s: of=(\w+) (\d+) dates, (\d+) system", said["asks"])
reads = re.findall(r"App dates \((\w+)\): (\d+) of (\d+) apps", log)
gate("three answers, none to a word the host does not know", [h[0] for h in heard] == ["used", "used", "updated"], str(heard))
gate("the host read each date once", [r[0] for r in reads] == ["used", "updated"], str(reads))
gate("updated: nearly every app has a date, and some are macOS's own",
     any(r[0] == "updated" and int(r[1]) >= int(r[2]) * 0.9 > 0 for r in reads) and any(h[0] == "updated" and int(h[2]) > 0 for h in heard), str((reads, heard)))
gate("used: no app is named as macOS's", all(h[2] == "0" for h in heard if h[0] == "used"), str(heard))
gate("a device that never asks gets none", "appDates at" not in said["quiet"])
log, said = run("locked", {"asks": ["--app-dates=used@1", "--app-dates=updated@2"]}, 4, SILL_TEST_LOCK_IGNORE_MAC="1", SILL_TEST_LOCKED="1")
gate("a locked Mac answers nothing and reads nothing", "appDates at" not in said["asks"] and "App dates (" not in log, said["asks"][-300:])
print(f"{failures} failed; logs in {OUT}")
sys.exit(failures)
