#!/usr/bin/env python3
"""The speed record: how fast this build's stream is on the SOFTWARE encoder, a table's lines added and its page made again.

A synthetic SillHost for each quality, one after the other, on 127.0.0.1 alone (SILL_TEST_LOOPBACK, SILL_TEST_SOFTWARE_ENCODER,
SILL_TEST_NO_ROUTER, SILL_TEST_NO_SCREEN, SILL_TEST_LOCK_IGNORE_MAC: never the hardware encoder, the router or a screen
recording), about 15 s each, its picture with the square of noise (SILL_TEST_PATTERN=noise), so that its stream follows the
quality. A first sillclient.py sets the quality and leaves; a second connects to a host that streams nothing and measures:
  first_ms     connected to the first picture
  age_ms       a frame's capture to its arrival (the host's enc.age, and the way here)
  encode_ms    in the encoder (the host's enc.ms)
  frame_bytes  a frame that is not a keyframe
  fps          frames that came in a second
and how many of the Mac's cores other programs used meanwhile. The rules, the flags and the page: record.py. Nothing is
recorded unless every pass ends: a run stopped half way leaves the table as it was. Heavy, though short (it encodes): inside
the heavy lock, on a Mac no device streams from. Needs `swift build -c release --product SillHost`.

    Scripts/speed-record/run.py FOLDER            a night: three passes, about 6 minutes
    Scripts/speed-record/run.py FOLDER --noise    five passes, about 9 minutes: how far apart one build comes out. First of
                                                  all, and again after a new macOS, Mac or test picture
    Scripts/speed-record/run.py FOLDER --page     only the page again, and what it says; nothing is run

FOLDER (outside the repository) holds speed.tsv, speed.html and logs/ (the last run's). --passes=N and --qualities=Low,Pro
measure less, to try it. SPEED_HOST=<another build's SillHost> with SPEED_COMMIT=<its commit>. Exits 1 when a measurement
failed, 0 otherwise, a change too: its last lines say so."""
import os, re, shutil, signal, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, HERE)
import record  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(HERE))
HOST = os.environ.get("SPEED_HOST") or os.path.join(ROOT, ".build/release/SillHost")
CLIENT = os.path.join(ROOT, "Scripts/sillclient.py")
ENV = {"SILL_TEST_LOOPBACK": "1", "SILL_TEST_SOFTWARE_ENCODER": "1", "SILL_TEST_NO_ROUTER": "1", "SILL_TEST_NO_SCREEN": "1",
       "SILL_TEST_LOCK_IGNORE_MAC": "1", "SILL_TEST_PATTERN": "noise"}
SECONDS = 9             # a measurement
REST = 2                # between the first client and the second: the stream has stopped
OWN = "VTEncoderXPCService"     # where macOS may run the encoder: this run's own work


def told(*command):
    return subprocess.run(command, capture_output=True, text=True).stdout.strip()


def cpu(pids):
    """The CPU seconds these processes have had, and macOS's encoder's."""
    total = 0.0
    for l in told("ps", "-axo", "pid=,time=,comm=").splitlines():
        pid, spent, name = l.split(None, 2)
        if int(pid) in pids or name.endswith(OWN):
            total += sum(float(p) * 60 ** i for i, p in enumerate(reversed(spent.replace("-", ":").split(":"))))
    return total


def client(port, seconds, log, *args):
    """A sillclient.py on the Desktop, started."""
    return subprocess.Popen([sys.executable, "-I", CLIENT, str(port), str(seconds), "desktop", "--device=speed-record", *args],
                            stdout=log, stderr=subprocess.STDOUT)


def measure(folder, name, rate, cores):
    """One quality once: (its figures and `others`, its conditions, its state)."""
    os.makedirs(folder)
    path = lambda f: os.path.join(folder, f)
    log = open(path("host.log"), "w")
    host = subprocess.Popen(["nice", "-n", "5", HOST, "--synthetic"], stdout=log, stderr=subprocess.STDOUT, env={**os.environ, **ENV},
                            start_new_session=True)
    going = []
    try:
        port = None
        for _ in range(100):
            time.sleep(0.1)
            if host.poll() is not None: raise ValueError("the host ended")
            listens = told("lsof", "-nP", "-a", "-p", str(host.pid), "-iTCP", "-sTCP:LISTEN")
            if re.search(r"(\*|\[::\]|0\.0\.0\.0):\d+ \(LISTEN\)", listens): raise ValueError("a listener not on loopback")
            m = re.search(r"127\.0\.0\.1:(\d+) \(LISTEN\)", listens)
            if m: port = m[1]; break
        if port is None: raise ValueError("no listening port")
        with open(path("quality.log"), "w") as out:
            going.append(client(port, 2, out, f"--set=bitrate={rate}@0.5", f"--expect=bitrate={rate}"))
            if going[-1].wait(20): raise ValueError("the quality was not taken")
        time.sleep(REST)
        begins = os.path.getsize(path("host.log")); began = time.time()
        with open(path("client.log"), "w") as out:
            going.append(client(port, SECONDS, out, f"--dump={path('messages')}"))
            pids = {host.pid, going[-1].pid}; had, since = cpu(pids), time.time()
            # iostat's second line: the Mac's processors over the seconds between.
            going.append(subprocess.Popen(["iostat", "-n", "0", "-w", str(SECONDS - 2), "-c", "2"], stdout=subprocess.PIPE, text=True))
            busy = going[-1].communicate(timeout=60)[0].splitlines()[-1].split()
            own = (cpu(pids) - had) / (time.time() - since)
            others = max(0.0, (100 - float(busy[2])) / 100 * cores - own)
            if going[1].wait(60): raise ValueError("the test device failed")
        late = time.time() - began > SECONDS + 5
    finally:
        for p in going:
            if p.poll() is None: p.kill(); p.wait()
        if host.poll() is None:
            os.killpg(host.pid, signal.SIGTERM)
            try: host.wait(5)
            except subprocess.TimeoutExpired: os.killpg(host.pid, signal.SIGKILL); host.wait()
        log.close()
    said = open(path("host.log"), encoding="utf-8", errors="replace").read()
    with open(path("host.log"), "rb") as f: f.seek(begins); then = f.read().decode("utf-8", "replace")
    heard = open(path("client.log"), encoding="utf-8", errors="replace").read()
    why = record.refused(heard, said, rate)
    if why: raise ValueError(why)
    got = record.figures(open(path("messages/messages.tsv"), encoding="utf-8").read(), heard, then)
    battery = "Battery Power" in told("pmset", "-g", "batt")
    return ({**got, "others": others}, record.conditions(told("sw_vers", "-buildVersion"), told("sysctl", "-n", "hw.model"), said),
            record.state(others, cores, late, battery))


def commit():
    if os.environ.get("SPEED_COMMIT"): return os.environ["SPEED_COMMIT"]
    changed = told("git", "-C", ROOT, "status", "--porcelain", "--untracked-files=no", "--", "Sources", "Package.swift")
    return told("git", "-C", ROOT, "rev-parse", "--short=9", "HEAD") + ("+" if changed else "")


def main():
    flags = [a for a in sys.argv[1:] if a.startswith("--")]; names = [a for a in sys.argv[1:] if not a.startswith("--")]
    options = dict(f[2:].partition("=")[::2] for f in flags)
    wanted = [q for q in record.QUALITIES if q[0] in options.get("qualities", ",".join(q for q, _ in record.QUALITIES)).split(",")]
    if len(names) != 1 or set(options) - {"noise", "page", "passes", "qualities"} or not wanted:
        print(__doc__, file=sys.stderr); return 2
    folder = os.path.abspath(names[0]); table = os.path.join(folder, "speed.tsv")
    if not os.path.isdir(folder): print(f"no folder {folder}", file=sys.stderr); return 2
    if folder == ROOT or folder.startswith(ROOT + os.sep) and not folder.startswith(os.path.join(ROOT, ".build") + os.sep):
        print("the record is kept outside the repository", file=sys.stderr); return 2
    if "page" not in options:
        # Stopped by a signal, the host and the clients still end: `measure`'s finally.
        for s in (signal.SIGTERM, signal.SIGHUP): signal.signal(s, lambda n, _: sys.exit(128 + n))
        noise = "noise" in options; run, build, cores = time.strftime("%Y-%m-%d %H:%M:%S"), commit(), os.cpu_count()
        passes = int(options.get("passes") or (record.NOISE_PASSES if noise else 3)); logs = os.path.join(folder, "logs"); lines = []
        shutil.rmtree(logs, ignore_errors=True)
        for n in range(1, passes + 1):
            for name, rate in wanted:
                try: got, alike, state = measure(os.path.join(logs, f"{n}-{name}"), name, rate, cores)
                except (ValueError, OSError, subprocess.TimeoutExpired) as e:
                    print(f"FAILED {name}, pass {n}: {e}. Nothing is recorded; its logs: {logs}"); return 1
                lines.append(record.line({**got, "run": run, "kind": "noise" if noise else "night", "pass": n, "commit": build,
                                          "conditions": alike, "quality": name, "state": state}))
                print(f"{n} {name}: " + ", ".join(f"{k} {got[k]:.1f}" for k in record.KEYS) + f", others {got['others']:.1f} cores, {state}", flush=True)
        new = not os.path.exists(table) or not os.path.getsize(table)
        whole = new or open(table, "rb").read()[-1:] == b"\n"
        with open(table, "a", encoding="utf-8") as f:
            f.write(("\t".join(record.COLUMNS) + "\n" if new else "" if whole else "\n") + "".join(lines))
    rows, bad = record.read(open(table, encoding="utf-8", errors="replace").read() if os.path.exists(table) else "")
    with open(os.path.join(folder, "speed.html.new"), "w", encoding="utf-8") as f: f.write(record.page(rows, bad))
    os.replace(os.path.join(folder, "speed.html.new"), os.path.join(folder, "speed.html"))
    print("\n".join(record.words(record.runs(rows))))
    return 0


if __name__ == "__main__": sys.exit(main())
