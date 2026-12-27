#!/usr/bin/env python3
"""The one measurement of what resting is for (DirectRest): does this Mac's Wi-Fi stop pausing while Direct Wireless Connection
rests? TURNS THIS MAC'S AWDL ON for about 25 s, which slows its Wi-Fi meanwhile: only with Noah's knowledge and with no device
connected to Sill.app, and with Sill.app's own Direct Wireless Connection off (else its service holds AWDL up throughout).

Pings the Wi-Fi's own router ten times a second, over the Wi-Fi interface alone, for 95 s: 10 s with nothing; then a
synthetic host with --direct-wireless, registered under the test type _silltest._tcp, which no device looks for: 15 s offered
with no device; then a test client on 127.0.0.1 for 50 s, under which it rests (2 s, and 1.5 s more to advertise); then 20 s
after it left, offered again after 11.5 s. Prints, for each 5 s, how many pings took over 20 ms and the slowest.

What to expect if resting does its work: "offered" windows with about one ping in six over 20 ms, up to ~100 ms, and the
kernel's count of AWDL services (ValidSvc, from the system log) up by 2; "resting" windows like the first 10 s, at the latest
~35 s after it began (the kernel let go of AWDL about half a minute after its last use on 2026-09-24), the count back down.
Offered windows as calm as the first 10 s with the count unmoved say that a listener held to 127.0.0.1 registers nothing on
AWDL: the run then says nothing about resting, and --dns-sd is the one to run: the same phases with the system's own dns-sd
registering and dropping a service that includes AWDL, which is what Sill's listener does as it rests, and no host at all.

    Scripts/direct-check/hop.py OUT [en0] [--dns-sd]

Needs .build/release/SillHost and Wi-Fi on. Receives nothing from and sends nothing to anything but the router."""
import datetime, os, re, subprocess, sys, threading, time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.join(ROOT, "Scripts/privacy-check"))
import live as privacy

args = [a for a in sys.argv[1:] if a != "--dns-sd"]; plain = "--dns-sd" in sys.argv
if not args: raise SystemExit(__doc__)
out = args[0]; wifi = args[1] if len(args) > 1 else "en0"; os.makedirs(out, exist_ok=True)
router = subprocess.run(["ipconfig", "getoption", wifi, "router"], capture_output=True, text=True).stdout.strip()
if not router: raise SystemExit(f"{wifi} has no router: Wi-Fi is off, or another interface is the Wi-Fi's (name it).")
START = time.time(); sent = []


def ping():
    p = subprocess.Popen(["ping", "-n", "-i", "0.1", "-c", "950", "-b", wifi, router], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, bufsize=1)
    for line in p.stdout:
        m = re.search(r"icmp_seq=(\d+) .*time=([\d.]+) ms", line)
        if m: sent.append((int(m.group(1)) * 0.1, float(m.group(2))))
        elif "timeout" in line and (m := re.search(r"icmp_seq (\d+)", line)): sent.append((int(m.group(1)) * 0.1, 1000.0))


t = threading.Thread(target=ping); t.start()
marks = [(0.0, "nothing")]


def until(at): time.sleep(max(0, START + at - time.time()))


if plain:
    register = ["dns-sd", "-includeAWDL", "-R", "Sill hop", "_silltest._tcp", "local", "9"]
    until(10); p = subprocess.Popen(register, stdout=subprocess.DEVNULL); marks.append((10.0, "offered"))
    until(28); p.terminate(); p.wait(); marks.append((28.0, "resting"))
    until(77); p = subprocess.Popen(register, stdout=subprocess.DEVNULL); marks.append((77.0, "offered again"))
    until(95); p.terminate(); p.wait()
else:
    until(10)
    host = privacy.Host(out, "hop", {"SILL_TEST_SERVICE_TYPE": "_silltest._tcp"}, args=("--direct-wireless",))
    born = host.start - START; marks.append((born, "offered"))
    privacy.client(host, out, "hop-c", 15, 50).join()
    host.at(85); host.stop()
    for pattern, word in ((r"^Direct wireless resting: ", "resting"), (r"^Direct wireless on: ", "offered again")):
        at = host.first(pattern)
        if at is None: print(f"no line “{pattern}”: read {out}/hop.host.log")
        else: marks.append((born + at, word))
t.join()

# The kernel's count of services that hold AWDL up, once a second.
counts = []
log = subprocess.run(["/usr/bin/log", "show", "--last", "3m", "--style", "compact", "--predicate",
                      'process == "kernel" AND eventMessage CONTAINS "BonJourTrig"'], capture_output=True, text=True).stdout
for line in log.splitlines():
    m = re.match(r"(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d\.\d+).*ValidSvc\D*(\d+)", line)
    if m: counts.append((datetime.datetime.strptime(m.group(1), "%Y-%m-%d %H:%M:%S.%f").timestamp() - START, int(m.group(2))))

print(f"router {router} over {wifi}; {len(sent)} answers")
for k in range(0, 95, 5):
    got = [ms for at, ms in sent if k <= at < k + 5]
    word = [w for at, w in marks if at <= k + 0.01][-1]
    if got: print(f"{k:3d}–{k + 5:<3d}s {word:14s} over 20 ms: {sum(ms > 20 for ms in got):2d} of {len(got):2d}   slowest {max(got):6.1f} ms"
                  f"   ValidSvc {sorted({n for at, n in counts if k <= at < k + 5}) or '–'}")
