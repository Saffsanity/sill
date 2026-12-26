#!/usr/bin/env python3
"""Stats for Nerds' loopback gate (docs/stats-plan.md): kind 58 goes to a device that said it takes it and asked, and to
no other. One synthetic SillHost on 127.0.0.1 alone (SILL_TEST_LOOPBACK, SILL_TEST_SOFTWARE_ENCODER, SILL_TEST_NO_ROUTER,
SILL_TEST_NO_SCREEN, SILL_TEST_LOCK_IGNORE_MAC: never the hardware encoder, the router or a screen recording, under a
minute), four sillclient.py devices at once against it:
  on       the hello says stats 1 and it asks: its window list says stats=1, and a kind 58 about once a second, each
           with the software encoder, the macOS version, the model and no field it should not have
  off      the same, and a stop 4 s in: some before, none from 5 s on
  unasked  asks without the hello's stats (a device that never said it takes it): none
  old      no hello at all, as a device before it: none
The exit status is the number of failed gates. Needs `swift build -c release` first (the host).
usage: gate.py ROOT OUT"""
import json, os, re, signal, subprocess, sys, time

ROOT, OUT = sys.argv[1], sys.argv[2]
os.makedirs(OUT, exist_ok=True)
HOST = os.path.join(ROOT, ".build/release/SillHost")
CLIENT = os.path.join(ROOT, "Scripts/sillclient.py")
ENV = {"SILL_TEST_LOOPBACK": "1", "SILL_TEST_SOFTWARE_ENCODER": "1", "SILL_TEST_NO_ROUTER": "1", "SILL_TEST_NO_SCREEN": "1",
       "SILL_TEST_LOCK_IGNORE_MAC": "1"}
SECONDS = 9
failures = 0


def gate(name, ok, detail=""):
    global failures
    print(("ok   " if ok else "FAIL ") + name + (f": {detail}" if detail and not ok else ""))
    if not ok: failures += 1


e = dict(os.environ); e.update(ENV)
log = open(os.path.join(OUT, "host.log"), "w")
host = subprocess.Popen(["nice", "-n", "10", HOST, "--synthetic"], stdout=log, stderr=subprocess.STDOUT, env=e, start_new_session=True)
port = None
try:
    for _ in range(150):
        time.sleep(0.1)
        r = subprocess.run(["lsof", "-nP", "-a", "-p", str(host.pid), "-iTCP", "-sTCP:LISTEN"], capture_output=True, text=True)
        if re.findall(r"(\*|\[::\]|0\.0\.0\.0):(\d+) \(LISTEN\)", r.stdout):
            raise SystemExit("a listener not on loopback")
        ports = re.findall(r"127\.0\.0\.1:(\d+) \(LISTEN\)", r.stdout)
        if ports: port = ports[0]; break
    if port is None: raise SystemExit("no listening port")
    cases = {
        "on": ["--nerd-stats", "--device=stats-on"],
        "off": ["--nerd-stats", "--nerd-stats-off@4", "--device=stats-off"],
        "unasked": ["--hello=0.7.1", "--nerd-stats-ask", "--device=stats-unasked"],
        "old": ["--nerd-stats-ask", "--device=stats-old"],
    }
    procs = {}
    for name, args in cases.items():
        out = open(os.path.join(OUT, f"{name}.log"), "w")
        procs[name] = (subprocess.Popen([sys.executable, CLIENT, port, str(SECONDS), "desktop", *args], stdout=out,
                                        stderr=subprocess.STDOUT), out)
    for name, (p, out) in procs.items():
        try: p.wait(SECONDS + 30)
        except subprocess.TimeoutExpired: p.kill(); p.wait()
        out.close()
finally:
    if host.poll() is None:
        os.killpg(host.pid, signal.SIGTERM)
        try: host.wait(5)
        except subprocess.TimeoutExpired: os.killpg(host.pid, signal.SIGKILL); host.wait()
    log.close()


def read(name):
    text = open(os.path.join(OUT, f"{name}.log")).read()
    m = re.search(r"^MACSTATS (\d+) received at \[([^\]]*)\]; last (.*)$", text, re.M)
    times = [float(t) for t in m.group(2).split(",") if t.strip()] if m else []
    last = json.loads(m.group(3)) if m and m.group(3) not in ("None", "") else None
    lists = re.findall(r"windowList:.*", text)
    return text, times, last, lists


text, times, last, lists = read("on")
gate("on: its window list says stats=1", any("stats=1" in l for l in lists), lists[:1])
gate(f"on: about one kind 58 a second ({len(times)} in {SECONDS} s)", SECONDS - 3 <= len(times) <= SECONDS + 1, times)
gaps = [b - a for a, b in zip(times, times[1:])]
gate("on: never two within half a second", all(g >= 0.5 for g in gaps), gaps)
gate("on: the figures say the software encoder", last is not None and last.get("encoder") == "software", last)
gate("on: macOS and the model said", last is not None and re.fullmatch(r"\d+\.\d+(\.\d+)?", last.get("macOS", "")) is not None
     and bool(last.get("model")), last)
gate("on: only MacStats' fields, none naming the Mac",
     last is not None and set(last) <= {"macOS", "model", "encoder", "captured", "encoded", "skipped", "encodeMs", "encodeMaxMs",
                                             "asked", "heldBy", "ageMs", "ageMaxMs", "sent", "dropped", "link", "linkMbps"}, last)
gate("on: its own frames, sent and kept back", last is not None and isinstance(last.get("sent"), int) and last["sent"] > 0
     and last.get("dropped") == 0, last)
gate("on: the synthetic host counts no capture (left out, not 0)", last is not None and "captured" not in last, last)
gate("on: frames encoded in the second", last is not None and isinstance(last.get("encoded"), int) and last["encoded"] > 0, last)
gate("on: the encode time is a number to a tenth", last is not None and isinstance(last.get("encodeMs"), (int, float))
     and abs(last["encodeMs"] * 10 - round(last["encodeMs"] * 10)) < 1e-6, last)

_, times, _, _ = read("off")
gate("off: figures came before the stop", any(t < 4 for t in times), times)
gate("off: none from a second after the stop", not any(t >= 5 for t in times), times)

for name in ("unasked", "old"):
    text, times, _, lists = read(name)
    gate(f"{name}: no kind 58", len(times) == 0 and "kinds={" in text and "'macstats'" not in text.split("kinds=")[-1], times)
    gate(f"{name}: served (frames came)", re.search(r"TOTAL (\d+) frames", text) is not None
         and int(re.search(r"TOTAL (\d+) frames", text).group(1)) > 0)

hostlog = open(os.path.join(OUT, "host.log")).read()
gate("the host never used the hardware encoder", "hardware HEVC" not in hostlog)
print(f"{failures} gates failed")
sys.exit(failures)
