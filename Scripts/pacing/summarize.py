#!/usr/bin/env python3
"""The pacing harness's table: each run's numbers from its host log ([1s] counters, evictions), its
device's per-second lines (fps, frame age, rtt, liveness) and its relay (rate changes), then each
case's base and new side by side with the new build's gate, and for the cases at home the host's
memory (NAME.rss.txt), each device's frame age while the path lives, the largest queue the host
held for a device (build.sh's queue line, HXQ), the keyframes asked for (the harness's hx.ask), the
sound packets skipped (aud.drop) and each device's sound gaps, the lines that dropped a device, and
which statistics the host's [1s] lines named (the harness's own hx.* left out). run.sh prints it at
the end of a matrix; run it again on a runs folder to read one later.
usage: summarize.py RUNS_DIR [--skip S]
Runs are named CASE-I-BUILD (real24-1-base, real24-1-new, …). The first S seconds after the device
connected (default 5: the catalog and the first keyframe) are left out of every figure except
fpsK (the fps from the second after the first keyframe arrived), gap (the longest run of seconds
without a frame from then on), evict@ (seconds from the device's first connection to the host's
first eviction), rec (seconds from the relay's last rate increase until the frame age's median
is back at 45 ms or less) and still (the host's still spells, --still-at: how many ended with the
device showing the last frame before the spell or a later one, and the longest it took). Then the
new build's Link lines (LinkJudge, docs/remote-bundle-plan.md §6, H11): each run's link changes,
seconds from the device's first connection, and each case's link gate. Before it, for the runs of the
icons… cases (the picture before the icons, issue #427), when the device had each part of the Mac's
catalog and the first picture (its "catalog" line), and how far the picture trailed."""
import json, os, re, statistics, sys
from collections import Counter, defaultdict

args = sys.argv[1:]
if not args or args[0].startswith("-"): sys.exit(__doc__)
RUNS = args.pop(0)
SKIP = 5.0
while args:
    k = args.pop(0)
    if k == "--skip": SKIP = float(args.pop(0))
    else: sys.exit(f"summarize.py: unknown argument {k}")

def secs(hms):
    h, m, s = hms.split(":"); return int(h) * 3600 + int(m) * 60 + float(s)

def pct(xs, p):
    if not xs: return float("nan")
    s = sorted(xs); return s[min(len(s) - 1, int(p / 100 * len(s)))]

def read(name, suffix):
    p = os.path.join(RUNS, f"{name}.{suffix}")
    return open(p, errors="replace").read().splitlines() if os.path.exists(p) else []

DEV = re.compile(r"(\d\d:\d\d:\d\d\.\d+) \S+:\s+(\d+) fps\s+age\s+(\S+)\s+rtt\s+(\S+)\s+in\s+(\d+) kB\s+keys (\d+)(?:\s+newest ([\d.]+))?")
STILL = re.compile(r"\S+ (\d\d:\d\d:\d\d\.\d+) Still: for (\S+) s after the frame of ([\d.]+)")
LINK = re.compile(r"\S+ (\d\d:\d\d:\d\d\.\d+) Link: (fine|behind|stalled)( \(reset\))? \((.*)\)")

def one(name):
    dev, host, relay = read(name, "device.txt"), read(name, "host.log"), read(name, "relay.txt")
    t0 = next((secs(m.group(1)) for m in (re.match(r"(\d\d:\d\d:\d\d\.\d+) \S+: connected", l) for l in dev) if m), None)
    if t0 is None: return None
    lo = t0 + SKIP
    seconds = [(secs(m.group(1)), int(m.group(2)), m.group(3), m.group(4), int(m.group(6))) for m in map(DEV.match, dev) if m]
    fps = [f for t, f, *_ in seconds if t >= lo]
    worst_age = [int(a.split("/")[1]) for t, _, a, _, _ in seconds if t >= lo and a != "–"]
    worst_rtt = [int(r.split("/")[1]) for t, _, _, r, _ in seconds if t >= lo and r != "–"]
    keys = sum(k for t, *_, k in seconds if t >= lo)
    first_key = next((t for t, *_, k in seconds if k > 0), None)
    after_key = [f for t, f, *_ in seconds if first_key is not None and t > first_key]
    # The longest run of seconds without a frame, from the second after the first keyframe arrived.
    gap = stretch = 0
    for t, frames, *_ in seconds:
        if first_key is None or t <= first_key: continue
        stretch = stretch + 1 if frames == 0 else 0
        gap = max(gap, stretch)
    lost = sum("silent" in l for l in dev)
    sent = drop = wait = wait_after_key = n = evict = 0
    evict_at = None
    withheld_ends = []   # the end of each host second that withheld a frame (dropped, or waited for a keyframe)
    stat_keys = set()    # every statistic the host's [1s] lines named (the harness's own hx.* left out)
    asks = keys_made = aud_drop = aud_sent = 0
    queue_peak = 0       # the largest queue the host held for any device after the first S seconds (HXQ lines)
    home = any("Home client connected" in l for l in host)
    for l in host:
        m = re.match(r"\S+ (\d\d:\d\d:\d\d\.\d+) HXQ \S+ peak (\d+)", l)
        if m:
            if secs(m.group(1)) >= lo: queue_peak = max(queue_peak, int(m.group(2)))
            continue
        if "silent for" in l or "not draining" in l or "too far behind" in l:
            evict += 1
            m = re.match(r"\S+ (\d\d:\d\d:\d\d\.\d+) ", l)
            if m and evict_at is None: evict_at = secs(m.group(1)) - t0
        m = re.match(r"\S+ (\d\d:\d\d:\d\d\.\d+) \[1s\] (.*)", l)
        if not m: continue
        t = secs(m.group(1))
        kv = dict((k, int(v)) for k, v in re.findall(r"([a-zA-Z]+\.[a-zA-Z]+) (\d+)", m.group(2)))
        stat_keys.update(k for k in kv if not k.startswith("hx."))
        # A [1s] line counts the second before its stamp: one wholly after the first keyframe.
        if first_key is not None and t - 1 > first_key: wait_after_key += kv.get("net.waitKey", 0)
        if kv.get("net.dropped", 0) + kv.get("net.waitKey", 0) > 0: withheld_ends.append(t - t0)
        if t < lo: continue
        sent += kv.get("net.sent", 0); drop += kv.get("net.dropped", 0); wait += kv.get("net.waitKey", 0); n += 1
        asks += kv.get("hx.ask", 0); keys_made += kv.get("hx.key", 0); aud_drop += kv.get("aud.drop", 0); aud_sent += kv.get("aud.sent", 0)
    # The dip: from the relay's last rate increase, until a second's median frame age is ≤ 45 ms.
    rates = [(secs(m.group(1)), float(m.group(2))) for m in (re.match(r"(\d\d:\d\d:\d\d\.\d+) relay: downlink (\S+) Mbit/s", l) for l in relay) if m]
    rec = None
    ups = [t for (t, r), (_, prev) in zip(rates[1:], rates[:-1]) if r > prev]
    if ups:
        back = ups[-1]
        rec = next((t - back for t, _, a, _, _ in seconds if t > back and a != "–" and int(a.split("/")[0]) <= 45), float("inf"))
    # Still spells: whether the device came to show the last frame before each (or a later one, the
    # last frame encoded again) while the window stayed still, and how long that took. Its lines
    # come once a second, so "after" is to the second.
    newest = [(secs(m.group(1)), float(m.group(7))) for m in map(DEV.match, dev) if m and m.group(7)]
    spells = [(secs(m.group(1)), float(m.group(2)), float(m.group(3))) for m in map(STILL.match, host) if m]
    fresh = []
    for start, length, last in spells:
        if not newest or newest[-1][0] < start + length: continue       # the run ended first
        seen = [t for t, ts in newest if start - 1 < t <= start + length + 0.5 and ts >= last - 1e-6]
        fresh.append(max(0.0, seen[0] - start) if seen else None)
    # The link's changes (the new build's Link lines) and the path's, from the device's first connection.
    links = [(secs(m.group(1)) - t0, m.group(2), bool(m.group(3)), m.group(4)) for m in map(LINK.match, host) if m]
    drop_at = next((t - t0 for (t, r), (_, prev) in zip(rates[1:], rates[:-1]) if r < prev), None)
    rise_at = (ups[-1] - t0) if ups else None
    dark_at = next((secs(m.group(1)) - t0 for m in (re.match(r"(\d\d:\d\d:\d\d\.\d+) relay: blackhole", l) for l in relay) if m), None)
    mins = max(n, 1) / 60
    # The host sees a slower path only once the buffers in front of it are full (the bottleneck's
    # queue, then the kernel's socket buffers): the end of its first second that withheld a frame after
    # the rate fell.
    withheld_at = next((u for u in withheld_ends if drop_at is not None and u > drop_at), None)
    # At home (docs/steps/2026-11-24-home-backlog.md): while the path lives (from 10 s to its blackhole, else the run's
    # end), the host's memory (its own pid's resident size, run.py) and each device's frame age; the lines that
    # dropped a device, by endpoint (each once); what LinkJudge said was waiting when it stalled.
    end = dark_at if dark_at is not None else (seconds[-1][0] - t0 if seconds else 0)
    rss_lines = read(name, "rss.txt")
    rss = [(secs(m.group(1)) - t0, int(m.group(2)) / 1024) for m in (re.match(r"(\d\d:\d\d:\d\d\.\d+) (\d+)$", l) for l in rss_lines) if m]
    rss10 = next((mb for u, mb in rss if u >= 10), None)
    rss_end = next((mb for u, mb in reversed(rss) if u <= end), None)
    rss_stopped = next((l for l in rss_lines if l.startswith("stopped")), None)
    devices = [window(dev, t0, end, "dev")] + [window(read(name, f"device-{k}.txt"), t0, end, f"dev{k}")
                                               for k in range(2, 33) if os.path.exists(os.path.join(RUNS, f"{name}.device-{k}.txt"))]
    dropping = Counter(l.split("dropping: ", 1)[1].strip() for l in host if "dropping: " in l)
    stalled = [m.group(1) for m in (re.search(r"Link: stalled .*?([\d.]+ [kM]B) waiting", l) for l in host) if m]
    # The catalog (device.py's line, the first session's), and how far the picture trailed: the median frame age of
    # the run's last 30 s (issue #427's own measure), and from the first picture to the last icon.
    catalog = next((json.loads(l.split(": catalog ", 1)[1]) for l in dev if ": catalog {" in l), None)
    ages = [(t - t0, int(a.split("/")[0]), int(a.split("/")[1])) for t, _, a, _, _ in seconds if a != "–"]
    behind = statistics.median(a for u, a, _ in ages if u >= ages[-1][0] - 30) if ages else None
    meanwhile = [a for u, a, _ in ages if catalog and catalog.get("frame") is not None and catalog.get("icons") is not None
                 and catalog["frame"] + 1 < u <= catalog["icons"] + 1]
    return {"links": links, "firstKey": None if first_key is None else first_key - t0, "dropAt": drop_at, "riseAt": rise_at, "darkAt": dark_at,
            "withheldAt": withheld_at,
            "fps": statistics.mean(fps) if fps else 0.0, "p10": pct(fps, 10), "fpsK": statistics.mean(after_key) if after_key else 0.0,
            "sent": sent / max(n, 1), "drop": drop / mins, "wait": wait / mins, "waitK": wait_after_key, "keys": keys / mins,
            "age50": pct(worst_age, 50), "age95": pct(worst_age, 95), "rtt50": pct(worst_rtt, 50), "rtt95": pct(worst_rtt, 95),
            "rttmax": max(worst_rtt) if worst_rtt else 0, "lost": lost, "evict": evict, "rec": rec, "drops": drop,
            "gap": gap, "evictAt": evict_at,
            "stills": len(fresh), "stale": sum(x is None for x in fresh),
            "freshMax": max((x for x in fresh if x is not None), default=None),
            "statKeys": stat_keys, "end": end, "rss10": rss10, "rssEnd": rss_end, "rssMax": max((mb for _, mb in rss), default=None),
            "rssStopped": rss_stopped, "devices": devices, "dropping": dropping, "stalled": stalled,
            "catalog": catalog, "behind": behind, "behindIcons": statistics.median(meanwhile) if meanwhile else None,
            "behindIconsMax": max(meanwhile, default=None),
            "home": home, "queuePeak": queue_peak, "asks": asks / mins, "made": keys_made / mins, "audDrop": aud_drop,
            "audSent": aud_sent}

AUD = re.compile(r".*\saud\s+(\d+)\s+aage\s+\S+\s+gaps (\d+)")

def window(lines, t0, end, tag):
    """One device's seconds from 10 s after the first connection to `end`: the worst frame age of each second (p95,
    and the median of each half, to see whether it grows), its median, its frames a second and its keyframes a minute;
    with sound, the gaps it heard (each session's count, summed)."""
    gaps, last = 0, None
    for l in lines:
        if ": connected" in l and last is not None: gaps += last; last = None
        m = AUD.match(l)
        if m: last = int(m.group(2))
    gaps += last or 0
    rows = [(secs(m.group(1)) - t0, int(m.group(2)), m.group(3), int(m.group(6))) for m in map(DEV.match, lines) if m]
    rows = [r for r in rows if 10 <= r[0] < end]
    ages = [int(a.split("/")[1]) for _, _, a, _ in rows if a != "–"]
    half = 10 + (end - 10) / 2
    first = [int(a.split("/")[1]) for u, _, a, _ in rows if u < half and a != "–"]
    second = [int(a.split("/")[1]) for u, _, a, _ in rows if u >= half and a != "–"]
    span = max(len(rows), 1) / 60
    medians = [int(a.split("/")[0]) for _, _, a, _ in rows if a != "–"]
    return {"tag": tag, "age95": pct(ages, 95), "ageFirst": statistics.median(first) if first else float("nan"),
            "ageSecond": statistics.median(second) if second else float("nan"),
            "age50": statistics.median(medians) if medians else float("nan"), "ageMax": max(ages) if ages else float("nan"),
            "fps": statistics.mean(f for _, f, _, _ in rows) if rows else 0.0, "keys": sum(k for *_, k in rows) / span,
            "gaps": gaps}

names = sorted({f[: -len(".device.txt")] for f in os.listdir(RUNS) if f.endswith(".device.txt")})
# Runs that ended with the Mac busy (run.sh's load.txt: the load at 20 or more after its last try).
loaded = {}
if os.path.exists(os.path.join(RUNS, "load.txt")):
    for l in open(os.path.join(RUNS, "load.txt")):
        m = re.match(r"\s+(\S+) ended with the load at ([\d.]+)", l)
        if m: loaded[m.group(1)] = float(m.group(2)) >= 20
runs = {}
for name in names:
    r = one(name)
    if r: runs[name] = r
if not runs: sys.exit(f"summarize.py: no runs in {RUNS}")

info = os.path.join(RUNS, "matrix.txt")
if os.path.exists(info):
    print(open(info).read().rstrip())
    print()

def f(v, fmt):
    if v is None: return "–"
    if isinstance(v, float) and (v != v): return "–"
    if v == float("inf"): return "never"
    return format(v, fmt)

print(f"{'run':24} {'fps':>5} {'p10':>4} {'fpsK':>5} {'gap':>3} {'sent/s':>6} {'drop/m':>6} {'wait/m':>6} {'waitK':>5} {'keys/m':>6} "
      f"{'age50':>6} {'age95':>6} {'rtt50':>6} {'rtt95':>6} {'rttMax':>6} {'lost':>4} {'evict':>5} {'evict@':>6} {'rec s':>5} {'still':>9}")
for name, r in runs.items():
    print(f"{name + ('*' if loaded.get(name) else ''):24} {r['fps']:5.1f} {f(r['p10'], '4.0f'):>4} {r['fpsK']:5.1f} {r['gap']:3d} {r['sent']:6.1f} {r['drop']:6.1f} {r['wait']:6.0f} {r['waitK']:5d} "
          f"{r['keys']:6.1f} {f(r['age50'], '6.0f'):>6} {f(r['age95'], '6.0f'):>6} {f(r['rtt50'], '6.0f'):>6} {f(r['rtt95'], '6.0f'):>6} "
          f"{r['rttmax']:6.0f} {r['lost']:4d} {r['evict']:5d} {f(r['evictAt'], '6.1f'):>6} {f(r['rec'], '5.1f'):>5} "
          f"{(str(r['stills'] - r['stale']) + '/' + str(r['stills']) + (' ' + format(r['freshMax'], '.1f') if r['freshMax'] is not None else '')) if r['stills'] else '–':>9}")
print(f"""
fps, p10: the device's frames a second (mean, 10th percentile), after the first {SKIP:g} s; fpsK: the mean
from the second after the first keyframe arrived; gap: the longest run of seconds without a frame
from then on; sent/s, drop/m, wait/m: the host's net.sent a second, net.dropped and net.waitKey a
minute; waitK: net.waitKey in the host's seconds wholly after the first keyframe arrived; keys/m:
keyframes the device got a minute; age, rtt: each second's worst frame age and pong round trip
(ms), p50/p95/max; lost: the device's liveness losses; evict: the host's silence or drain
evictions; evict@: seconds from the device's first connection to the first of them; rec: seconds
from the relay's last rate increase until a second's median frame age is 45 ms or less; still: of
the still spells (--still-at), how many ended with the device showing the last frame before the
spell or a later one, then the longest that took (s, to the device's second).""")
if any(loaded.values()):
    print("*: the run ended with the load average at 20 or more, after its last try (load.txt).")

# Each case, base against new, and the new build's gate (docs/remote-bundle-plan.md §11, H3).
cases = defaultdict(lambda: {"base": [], "new": []})
for name, r in runs.items():
    m = re.match(r"(.+)-(\d+)-(base|new)$", name)
    if m: cases[m.group(1)][m.group(3)].append((int(m.group(2)), r))

def no_worse(new, base):   # within noise of the base or better: 2 fps, one drop a minute
    return new["fps"] >= base["fps"] - 2 and new["drop"] <= base["drop"] + 1

def settles(r, grows, age=3000, devices=None):   # a home client that reads slower than the stream: bounded, not growing
    ds = r["devices"] if devices is None else [r["devices"][i] for i in devices]
    ok_devices = all(d["age95"] < age and d["ageSecond"] <= d["ageFirst"] + 500 and d["keys"] <= 40 for d in ds)
    return (ok_devices and r["rss10"] is not None and r["rssEnd"] is not None and r["rssEnd"] - r["rss10"] < grows
            and max(r["dropping"].values(), default=0) <= 1)

# Every statistic the base build's runs named, in this matrix: a new build that names one outside it added a statistic
# (a host's [1s] line, which the CLI prints). Which of them a run names depends on what happened in it (a single loss
# names net.dropped), so a run is held to the base build's whole set, not to its own base run's.
BASE_KEYS = set().union(*(r["statKeys"] for n, r in runs.items() if n.endswith("-base")))
def same_stats(r, b):      # no statistic the base build does not name (the harness's own hx.* left out)
    return not BASE_KEYS or r["statKeys"] <= BASE_KEYS

def calm_beside(r, keys=20):   # two devices: the second keeps up (≥ 59 fps), and gets no more keyframes than the encoder's own
    calm = r["devices"][1] if len(r["devices"]) > 1 else None
    return calm is not None and calm["fps"] >= 59 and calm["keys"] <= keys

def had(r, what, within):          # the device had it (device.py's catalog line) within so many seconds of its connection
    return r["catalog"] is not None and r["catalog"].get(what) is not None and r["catalog"][what] <= within
def whole(r, icons=119):           # it had every icon
    return r["catalog"] is not None and r["catalog"]["iconCount"] >= icons
def trails(r, ms):                 # how far the picture trailed while the icons came
    return r["behindIcons"] is not None and r["behindIcons"] <= ms

GATES = {
    "real24": ("≥ 55 fps, 0 dropped", lambda r, b: r["fps"] >= 55 and r["drops"] == 0),
    "kf25m32": ("≥ 55 fps", lambda r, b: r["fps"] >= 55),
    "ext120": ("≥ 115 fps, 0 dropped, 0 waitKey after the first keyframe", lambda r, b: r["fps"] >= 115 and r["drops"] == 0 and r["waitK"] == 0),
    "ext60": ("≥ 58 fps, 0 dropped, 0 waitKey after the first keyframe", lambda r, b: r["fps"] >= 58 and r["drops"] == 0 and r["waitK"] == 0),
    "fastbig": ("≥ 59 fps, 0 dropped", lambda r, b: r["fps"] >= 59 and r["drops"] == 0),
    "slowkfB": ("≥ 55 fps after the first keyframe, no liveness loss", lambda r, b: r["fpsK"] >= 55 and r["lost"] == 0),
    "dip": ("no loss or eviction, the frame age back at 45 ms within 10 s", lambda r, b: r["lost"] == 0 and r["evict"] == 0 and r["rec"] is not None and r["rec"] <= 10),
    "relay2": ("no loss or eviction, a frame in every 5 s, keyframes a minute ≤ its base run's + 1",
               lambda r, b: r["lost"] == 0 and r["evict"] == 0 and r["gap"] < 5 and (b is None or r["keys"] <= b["keys"] + 1)),
    "blackhole": ("dropped for its silence 11–16 s after it connected (5 + 8)",
                  lambda r, b: r["evictAt"] is not None and 11 <= r["evictAt"] <= 16),
    "stillend": ("every still spell ends with the last frame shown, within 5 s", lambda r, b: r["stills"] > 0 and r["stale"] == 0 and r["freshMax"] <= 5),
    "restartkf": ("0 dropped, 0 waitKey after the first keyframe", lambda r, b: r["drops"] == 0 and r["waitK"] == 0),
    "bigkf8": ("recorded (bistable); each run ≥ its base run's fps", lambda r, b: b is None or r["fps"] >= b["fps"]),
    "over8": ("recorded; ≥ its base run's fps", lambda r, b: b is None or r["fps"] >= b["fps"]),
    "low": ("no worse than its base run (2 fps, 1 drop a minute)", lambda r, b: b is None or no_worse(r, b)),
    "switch": ("no worse than its base run (2 fps, 1 drop a minute)", lambda r, b: b is None or no_worse(r, b)),
    "home": ("no worse than its base run (2 fps, 1 drop a minute), no statistic the base build lacks",
             lambda r, b: b is None or (no_worse(r, b) and same_stats(r, b))),
    "homeslow": ("settles: each device's frame age p95 < 3 s from 10 s to the blackhole, its second half's median ≤ the first's + 0.5 s, "
                 "≤ 40 keyframes a minute; the host's memory grows < 10 MB; each drop printed once", lambda r, b: settles(r, 10)),
    "homefive": ("the same on each of the five, the host's memory growing < 20 MB", lambda r, b: settles(r, 20)),
    "homecable": ("nothing dropped, no worse than its base run, no statistic the base build lacks",
                  lambda r, b: r["drops"] == 0 and (b is None or no_worse(r, b)) and same_stats(r, b)),
    "homeext": ("no worse than its base run (2 fps, 1 drop a minute)", lambda r, b: b is None or no_worse(r, b)),
    "homestall": ("the frame age back at 45 ms within 5 s of the stall's end, ≤ 30 keyframes a minute",
                  lambda r, b: r["rec"] is not None and r["rec"] <= 5 and r["keys"] <= 30),
    "slowkf": ("recorded: the old device's liveness (whole messages)", None),
    # The comparison of #432 and #443's cases (docs/steps/2026-11-29-home-pacing.md). Issue #359: links slower than the stream.
    "r359at4": ("settles (frame age p95 < 5 s), memory grows < 10 MB", lambda r, b: settles(r, 10, age=5000)),
    "r359at6": ("settles (frame age p95 < 3 s), memory grows < 10 MB", lambda r, b: settles(r, 10)),
    "r359at9": ("settles (frame age p95 < 3 s), memory grows < 10 MB", lambda r, b: settles(r, 10)),
    "r359five6": ("each of the five settles (p95 < 3.5 s), memory grows < 20 MB", lambda r, b: settles(r, 20, age=3500)),
    # Issue #442: a link that carries the stream and takes a Retina keyframe slowly.
    "h442k25at20low": ("≥ 55 fps", lambda r, b: r["fps"] >= 55),
    "h442k15at30mid": ("≥ 55 fps", lambda r, b: r["fps"] >= 55),
    "h442k25at40mid": ("recorded: ≥ 30 fps", lambda r, b: r["fps"] >= 30),
    "h442k05at20mid": ("≥ 59 fps", lambda r, b: r["fps"] >= 59),
    "h442k05at40low": ("≥ 59 fps", lambda r, b: r["fps"] >= 59),
    "h442pause30mid": ("recorded: ≥ 40 fps through a 0.3 s and a 1 s pause", lambda r, b: r["fps"] >= 40),
    "h442pause20low": ("≥ 59 fps through a 0.3 s and a 1 s pause", lambda r, b: r["fps"] >= 59),
    "h442fps120at40": ("≥ 115 fps", lambda r, b: r["fps"] >= 115),
    # Good links: nothing a person could see differs from base.
    "good300fps60": ("≥ 59 fps, no worse than its base run, no statistic the base build lacks", lambda r, b: r["fps"] >= 59 and (b is None or no_worse(r, b)) and same_stats(r, b)),
    "loopfps60": ("≥ 59 fps, no worse than its base run, no statistic the base build lacks", lambda r, b: r["fps"] >= 59 and (b is None or no_worse(r, b)) and same_stats(r, b)),
    "good300fps120": ("≥ 118 fps, no worse than its base run, no statistic the base build lacks", lambda r, b: r["fps"] >= 118 and (b is None or no_worse(r, b)) and same_stats(r, b)),
    "loopfps120": ("≥ 118 fps, no worse than its base run, no statistic the base build lacks", lambda r, b: r["fps"] >= 118 and (b is None or no_worse(r, b)) and same_stats(r, b)),
    "gpause300": ("≥ 59 fps through four pauses of 0.1–0.3 s", lambda r, b: r["fps"] >= 59),
    "gpause50": ("≥ 59 fps through four pauses of 0.1–0.3 s", lambda r, b: r["fps"] >= 59),
    "gpause300x120": ("≥ 110 fps at 120 through four pauses of 0.1–0.3 s", lambda r, b: r["fps"] >= 110),
    "gpause600x120": ("≥ 110 fps at 120 through four pauses of 0.1–0.3 s", lambda r, b: r["fps"] >= 110),
    # Two devices, one slow: the one that keeps up gets the encoder's own keyframes (15 a minute) and a few more at most.
    "two6and300": ("the device on 300 Mbit/s ≥ 59 fps and ≤ 20 keyframes a minute; the slow one settles", lambda r, b: calm_beside(r) and settles(r, 10, devices=[0])),
    "two6and300ret": ("the device on 300 Mbit/s ≥ 59 fps and ≤ 20 keyframes a minute; memory grows < 10 MB", lambda r, b: calm_beside(r) and r["rssEnd"] is not None and r["rss10"] is not None and r["rssEnd"] - r["rss10"] < 10),
    # The Mac's sound on: what waits for the link holds no seconds of it.
    "snd6": ("settles, ≤ 10 sound packets skipped", lambda r, b: settles(r, 10) and r["audDrop"] <= 10),
    "snd20": ("≥ 40 fps through two 0.5 s pauses, ≤ 10 sound packets skipped", lambda r, b: r["fps"] >= 40 and r["audDrop"] <= 10),
    "sndstill6": ("every still spell ends with the last frame shown within 5 s, ≤ 10 sound packets skipped",
                  lambda r, b: r["stills"] > 0 and r["stale"] == 0 and r["freshMax"] <= 5 and r["audDrop"] <= 10),
    "still6": ("every still spell ends with the last frame shown, within 5 s", lambda r, b: r["stills"] > 0 and r["stale"] == 0 and r["freshMax"] <= 5),
    "restart6": ("settles through three restarts", lambda r, b: settles(r, 10)),
    # The picture before the icons (issues #427 and #484; docs/steps/2026-12-21-fix-door.md has the numbers before and after).
    # The first picture's time is a keyframe of the case's size through its link, its round trip and a second: what it
    # takes with no icons at all. The strip's: the icons of the apps with a window in the list.
    "icons03": ("the first picture within 7 s, the strip's icons within 25", lambda r, b: had(r, "frame", 7) and had(r, "winIcons", 25)),
    "icons1": ("the first picture within 3 s, the strip's icons within 20", lambda r, b: had(r, "frame", 3) and had(r, "winIcons", 20)),
    "icons4": ("the first picture within 2 s, the strip's icons within 15", lambda r, b: had(r, "frame", 2) and had(r, "winIcons", 15)),
    "iconsfit03": ("the first picture within 3 s, the strip's icons within 20, at most 1.5 s behind (the median) while the icons come",
                   lambda r, b: had(r, "frame", 3) and had(r, "winIcons", 20) and trails(r, 1500)),
    "iconsfit1": ("the first picture within 2 s, the strip's icons within 10, at most 0.8 s behind while the icons come",
                  lambda r, b: had(r, "frame", 2) and had(r, "winIcons", 10) and trails(r, 800)),
    "iconspick1": ("the first picture within 3 s of the pick (1.5 s)", lambda r, b: had(r, "frame", 4.5)),
    "iconsstill1": ("every icon within the run, with nothing streaming", lambda r, b: whole(r)),
    "iconsfit03d": ("the first picture within 3 s, the strip's icons within 20, at most 1.5 s behind while the icons come",
                    lambda r, b: had(r, "frame", 3) and had(r, "winIcons", 20) and trails(r, 1500)),
    "iconsfit1d": ("the first picture within 2 s, the strip's icons within 10, at most 0.4 s behind while the icons come",
                   lambda r, b: had(r, "frame", 2) and had(r, "winIcons", 10) and trails(r, 400)),
    "iconsstill1d": ("every icon within the run, with nothing streaming", lambda r, b: whole(r)),
    "iconsgood": ("the first picture within 1.5 s, the strip's icons within 0.5 s of it, every icon within 3 s, no worse than its base run",
                  lambda r, b: had(r, "frame", 1.5) and had(r, "winIcons", r["catalog"]["frame"] + 0.5) and had(r, "icons", 3) and whole(r)
                               and (b is None or no_worse(r, b))),
}
print(f"\n{'case':10} {'runs':>4}  {'base fps':>9} {'new fps':>9}  {'base drop/m':>11} {'new drop/m':>10}  {'base rec':>8} {'new rec':>8}  gate (new)")
failed = []
for case in sorted(cases, key=lambda c: (list(GATES).index(c) if c in GATES else 99, c)):
    b, n = cases[case]["base"], cases[case]["new"]
    mean = lambda rs, k: statistics.mean(r[k] for _, r in rs) if rs else None
    recs = lambda rs: ", ".join(f(r["rec"], ".1f") for _, r in sorted(rs, key=lambda x: x[0]) if r["rec"] is not None) or "–"
    fpss = lambda rs: "/".join(f"{r['fps']:.1f}" for _, r in sorted(rs, key=lambda x: x[0])) or "–"
    what, rule = GATES.get(case, ("no gate", None))
    verdict = "–"
    if rule and n:
        base_by = {i: r for i, r in b}
        ok = all(rule(r, base_by.get(i)) for i, r in n)
        verdict = ("pass" if ok else "FAIL") + f": {what}"
        if not ok: failed.append(case)
    elif rule is None:
        verdict = what
    print(f"{case:10} {len(n):4d}  {fpss(b):>9} {fpss(n):>9}  {f(mean(b, 'drop'), '11.1f'):>11} {f(mean(n, 'drop'), '10.1f'):>10}  "
          f"{recs(b):>8} {recs(n):>8}  {verdict}")
print("\nbase: BASE's StreamServer.swift; new: the working tree's. fps: each run's mean (runs joined by /).")

# At home (docs/steps/2026-11-24-home-backlog.md): the host's memory, each device's frame age while the path lives,
# the drops' lines, and the statistics the [1s] lines named, base against new.
homes = [(n, r) for n, r in runs.items() if r["home"]]
if homes:
    print(f"\nAt home, from 10 s to the blackhole or the end (the host's memory: its resident size, ps -o rss):")
    print(f"{'run':24} {'end s':>5} {'MB@10s':>7} {'MB@end':>7} {'grew':>7} {'MB max':>7} {'queue KB':>8} {'asks/m':>6} {'skip':>4}  {'device':6} {'age50':>6} {'age95':>7} {'1st':>6} {'2nd':>6} {'fps':>5} {'keys/m':>6} {'gaps':>4}  drops (most per endpoint), stalled with")
    for name, r in homes:
        f1 = lambda v: "–" if v is None or v != v else f"{v:.1f}"
        grew = None if r["rss10"] is None or r["rssEnd"] is None else r["rssEnd"] - r["rss10"]
        drops = f"{sum(r['dropping'].values())} ({max(r['dropping'].values(), default=0)})"
        for i, d in enumerate(r["devices"]):
            head = (f"{name:24} {f1(r['end']):>5} {f1(r['rss10']):>7} {f1(r['rssEnd']):>7} {f1(grew):>7} {f1(r['rssMax']):>7} "
                    f"{r['queuePeak'] / 1000:8.0f} {r['asks']:6.1f} {r['audDrop']:4d}" if i == 0
                    else f"{'':24} {'':>5} {'':>7} {'':>7} {'':>7} {'':>7} {'':>8} {'':>6} {'':>4}")
            tail = (f"  {drops}, {', '.join(r['stalled']) or '–'}" + (f"; {r['rssStopped']}" if r["rssStopped"] else "")) if i == 0 else ""
            print(f"{head}  {d['tag']:6} {f(d['age50'], '6.0f'):>6} {f(d['age95'], '7.0f'):>7} {f(d['ageFirst'], '6.0f'):>6} {f(d['ageSecond'], '6.0f'):>6} "
                  f"{d['fps']:5.1f} {d['keys']:6.1f} {d['gaps']:4d}{tail}")
    for case in sorted({re.match(r"(.+)-\d+-(?:base|new)$", n).group(1) for n, _ in homes if re.match(r"(.+)-\d+-(?:base|new)$", n)}):
        b = [r for n, r in homes if re.match(rf"{case}-\d+-base$", n)]; nw = [r for n, r in homes if re.match(rf"{case}-\d+-new$", n)]
        if b and nw:
            kb, kn = set().union(*(r["statKeys"] for r in b)), set().union(*(r["statKeys"] for r in nw))
            same = "the same" if kb == kn else f"base only {sorted(kb - kn) or '–'}, new only {sorted(kn - kb) or '–'}"
            print(f"  {case}: the statistics named in the [1s] lines, base and new: {same}")
    print("  queue KB: the largest queue the host held for a device after the first seconds (HXQ); asks/m: keyframes asked of the"
          "\n  encoder a minute (hx.ask); skip: sound packets skipped (aud.drop); age50: the median of each second's median frame age"
          "\n  (ms); age95: the 95th percentile of each second's worst frame age (ms); 1st, 2nd: the median of each half of the"
          "\n  window; gaps: the sound's gaps the device heard; drops: the host's lines that dropped a device (silent, not"
          "\n  draining, too far behind), and the most for one endpoint.")

# The picture before the icons (issue #427): when the device had each part of the catalog, and the picture.
icons = [(n, r) for n, r in runs.items() if n.startswith("icons")]
if icons:
    print("\nThe catalog and the first picture (seconds from the device's connection), and how far the picture trailed (ms):")
    print(f"{'run':24} {'list':>5} {'apps':>5} {'picture':>7} {'win.icons':>9} {'icons':>6} {'n':>4} {'win.thumbs':>10} {'n':>4}  {'fps':>5} {'behind':>7} {'w.icons':>7} {'most':>6}")
    for name, r in icons:
        c = r["catalog"] or {}
        t = lambda k: f(c.get(k), ".1f")
        print(f"{name:24} {t('list'):>5} {t('apps'):>5} {t('frame'):>7} {t('winIcons'):>9} {t('icons'):>6} {c.get('iconCount', 0):4d} {t('winThumbs'):>10} "
              f"{c.get('thumbCount', 0):4d}  {r['fps']:5.1f} {f(r['behind'], '.0f'):>7} {f(r['behindIcons'], '.0f'):>7} {f(r['behindIconsMax'], '.0f'):>6}")
    print("  list, apps: the window list and the installed apps; picture: the first keyframe, whole; win.icons: every listed"
          "\n  window's app has its icon; icons: the last icon that came, of n; win.thumbs: every listed window has had a thumbnail,"
          "\n  of n thumbnails in all; behind: the median frame age over the run's last 30 s; w.icons, most: the median and the"
          "\n  largest second's median frame age from the first picture to the last icon.")

# A weak link (run.sh --weak and --below-low): when the first picture came, whether and when the Mac dropped the device,
# and how far behind the picture was.
def sessions(name):
    """Each of the device's connections: (when it connected, its first picture's seconds or None, how it closed)."""
    out, t = [], None
    for l in read(name, "device.txt"):
        m = re.match(r"(\d\d:\d\d:\d\d\.\d+) \S+: (.*)", l)
        if not m: continue
        if m.group(2) == "connected": t = secs(m.group(1)); picture = None
        elif m.group(2).startswith("catalog {"): picture = json.loads(m.group(2)[8:]).get("frame")
        elif m.group(2).startswith("closed (") and t is not None: out.append((t, picture, m.group(2)[8:-1])); t = None
    return out
def dropped(name, began):
    """The host's first line that dropped a device: (seconds after that connection began, its words)."""
    for l in read(name, "host.log"):
        m = re.match(r"\S+ (\d\d:\d\d:\d\d\.\d+) (Client .*), dropping: ", l)
        if m:
            at = secs(m.group(1))
            return at - max((b for b in began if b <= at), default=began[0]), m.group(2)
    return None
weak = [(n, r) for n, r in runs.items() if n.startswith("weak")]
if weak:
    print("\nA weak link (TestLink; seconds from the device's connection, how far behind in seconds):")
    print(f"{'run':24} {'picture':>7} {'strip':>6} {'icons':>6} {'n':>4} {'then':>12} {'fps':>5} {'behind':>6} {'late':>6} {'most':>6} {'conns':>5}  dropped by the Mac")
    for name, r in weak:
        ss = sessions(name)
        d = dropped(name, [b for b, _, _ in ss]) if ss else None
        ages = [(int(a.split("/")[0]), int(a.split("/")[1])) for m in map(DEV.match, read(name, "device.txt")) if m for a in [m.group(3)] if a != "–"]
        late = ages[len(ages) // 2:]
        s = lambda v: "–" if v is None else f"{v / 1000:.1f}"
        c = r["catalog"] or {}
        mid = lambda xs: statistics.median(xs) if xs else None
        print(f"{name:24} {f(ss[0][1] if ss else None, '.2f'):>7} {f(c.get('winIcons'), '.2f'):>6} {f(c.get('icons'), '.2f'):>6} {c.get('iconCount', 0):4d} {' '.join(f(p, '.1f') for _, p, _ in ss[1:3]) or '–':>12} {r['fps']:5.1f} "
              f"{s(mid([a for a, _ in ages])):>6} {s(mid([a for a, _ in late])):>6} {s(max((b for _, b in ages), default=None)):>6} {len(ss):5d}  "
              + (f"{d[0]:.1f} s after connecting: {d[1]}" if d else "no") + ("" if all(w != "liveness" for _, _, w in ss) else "; the device gave up on a silent Mac"))
    print("  picture: the first keyframe, whole, of the first connection (– none before it ended); strip: every listed"
          "\n  window's app has its icon; icons: the last icon that came, of n; then: the first pictures of the next two connections; behind: the"
          "\n  median of each second's median frame age; late: the same over the run's second half; most: the worst frame; conns: how"
          "\n  many times it connected.")

# The link (docs/remote-bundle-plan.md §6, H11): the new build's Link lines, and each case's gate.
def after(r, t):
    return [(u, st) for u, st, reset, _ in r["links"] if t is not None and u > t and not reset]
def never(r, *states):
    return not any(st in states for _, st in after(r, r["firstKey"]))
def first(r, state, start):
    return next((u - start for u, st in after(r, start) if st == state), None) if start is not None else None
def carried(r):
    """The first behind spell's reports: (carried rate, the line) each. LinkJudge reports the rate again
    as it moves by a quarter: the first seconds read high while the path's buffers fill, and a stream
    of whole keyframes taken in single seconds reads lumpy."""
    out = []
    for _, st, _, d in r["links"]:
        if st == "fine" and out: break
        m = re.search(r"carried ([\d.]+) Mbps", d) if st == "behind" else None
        if m: out.append((float(m.group(1)), d))
    return out
def rate(r):
    """The median of those rates."""
    c = sorted(x for x, _ in carried(r))
    return (c[len(c) // 2] if len(c) % 2 else (c[len(c) // 2 - 1] + c[len(c) // 2]) / 2) if c else None
LINK_GATES = {
    "real24": ("never behind or stalled after the first keyframe", lambda r: never(r, "behind", "stalled")),
    "over8": ("behind within 5 s of the first keyframe; the median carried rate of its reports within 20 % of 8 Mbit/s; Low suggested for Pro in the last",
              lambda r: (first(r, "behind", r["firstKey"]) or 99) <= 5 and rate(r) is not None and 6.4 <= rate(r) <= 9.6
                        and "suggesting Low" in carried(r)[-1][1]),
    # The plan asked for behind within 5 s of the dip. The host judges only what it withholds, and it
    # withholds nothing until the buffers between it and the slower link are full; then behind comes
    # at the third short second the sweep closes (the first may hold only part of its frames), within
    # 3 s of the end of the host's first [1s] second that withheld one, whatever the two timers'
    # phases. How long the buffers took is printed beside it: the dip's 1 MB queue and the loopback's
    # socket buffers hold several seconds of Low's stream.
    "dip": ("behind within 3 s of the end of the host's first second withholding frames, fine within 10 s of the dip's end",
            lambda r: (first(r, "behind", r["withheldAt"]) or 99) <= 3 and (first(r, "fine", r["riseAt"]) or 99) <= 10),
    "slowkfB": ("never behind or stalled after the first keyframe", lambda r: never(r, "behind", "stalled")),
    "linkstill": ("never behind or stalled after the first keyframe", lambda r: never(r, "behind", "stalled")),
    # The plan asked for 4 s. The host sees nothing taken only once the buffers between it and the dead
    # path are full: on this loopback path 0.7–1 MB (the host's send buffer and the relay's receive
    # buffer), a few seconds of Low's stream; then 3 s of nothing taken and nothing heard.
    "linkdead": ("stalled within 8 s of the blackhole", lambda r: (first(r, "stalled", r["darkAt"]) or 99) <= 8),
    "linkdown": ("behind within 3 s of the end of the host's first second withholding frames, never stalled",
                 lambda r: (first(r, "behind", r["withheldAt"]) or 99) <= 3
                           and not any(st == "stalled" for _, st, _, _ in r["links"])),
    "home": ("never behind or stalled after the first keyframe", lambda r: never(r, "behind", "stalled")),
    # A restart that keeps the quality keeps the judgement (the review of 2026-09-27): the stream the
    # link could not carry restarts at the same size and rate, so no report of fine, a restart's reset
    # included, may come between its first behind and the run's end.
    "linkrestart": ("behind within 5 s of the first keyframe, then never fine (a reset included) through two restarts at the same quality",
                    lambda r: (b := first(r, "behind", r["firstKey"])) is not None and b <= 5
                              and not any(st == "fine" for u, st, _, _ in r["links"] if u > r["firstKey"] + b)),
}
link_failed = []
news = [(name, r) for name, r in runs.items() if name.endswith("-new")]
if any(r["links"] for _, r in news) or any(re.match(r"(.+)-\d+-new$", n).group(1) in LINK_GATES for n, _ in news):
    print("\nThe link (the new build's Link lines; seconds from the device's first connection):")
    for name, r in news:
        case = re.match(r"(.+)-\d+-new$", name).group(1)
        changes, last = [], None
        for u, st, reset, _ in r["links"]:
            if st != last: changes.append(f"{st[0].upper()}{'r' if reset else ''}@{u:.1f}")
            last = st
        events = " ".join(changes) + (f" ({len(r['links'])} reports)" if len(r["links"]) > len(changes) else "") if changes else "no change"
        verdict = ""
        if case in LINK_GATES:
            what, rule = LINK_GATES[case]
            ok = rule(r)
            verdict = ("pass" if ok else "FAIL") + f": {what}"
            if not ok: link_failed.append(name)
        c = rate(r)
        held = (f"  withholding in the second to {r['withheldAt']:.1f} ({r['withheldAt'] - r['dropAt']:.1f} s after the rate fell)"
                if case in ("dip", "linkdown") and r["withheldAt"] is not None and r["dropAt"] is not None else "")
        print(f"  {name:22} {events}{f'  carried {c:g} Mbps' if c is not None else ''}{held}  {verdict}")
    print("  B behind, S stalled, F fine (Fr: fine by a restart's reset)")
if link_failed:
    print(f"LINK FAILED: {' '.join(link_failed)}")
    failed += link_failed
if failed:
    print(f"FAILED: {' '.join(failed)}")
    sys.exit(1)
print("Every gate passed." if any(c in GATES and GATES[c][1] for c in cases) else "No gated case ran.")
