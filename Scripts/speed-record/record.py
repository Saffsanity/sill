"""The nightly speed record's rules (run.py measures): what a measurement's output says, the table's reading and writing, when a
number has changed, and the page. Pure: text in, text out; Tests/checks/speed-record checks it.

The table is one line of tab-separated text for each pass and quality (COLUMNS), only ever added to. A run is the passes made
under one `run` stamp: `noise` (five passes of one build, how far apart the same thing comes out) or `night`. A run's figure is
the middle of its passes; a pass made while something else used the Mac (`state` other than ok) counts for nothing.

The rule: a night's figure is flagged when it is further from the usual (the middle of the noise run's figure and the last
nights' of the same Mac, macOS, picture and rate) than the noise: MARGIN times the spread of the noise run's five passes, this
quality's or the qualities' middle one, whichever is more, never less than METRICS' least. Five passes alone can fall close
together by chance: with the plain spread of each, 35 numbers that never change raised a flag on 9 nights of 10; so, on 1 of 13
(drawn at random, 2026-12-28), and a step of four times the passes' own scatter is seen at once 3 times of 4. One that is within the noise of the last nights but not of the noise run itself has crept: that is flagged too.
A lasting change is told as changed until most of the last nights have it, then as crept until a new noise run accepts it.
Without a noise run under the same conditions nothing is judged."""
import html, math, re

COLUMNS = ["run", "kind", "pass", "commit", "conditions", "quality", "first_ms", "age_ms", "encode_ms", "frame_bytes", "fps", "others", "state"]
QUALITIES = [("Low", 4_000_000), ("Efficient", 8_000_000), ("Balanced", 15_000_000), ("High", 25_000_000), ("Pro", 40_000_000),
             ("Ultra", 80_000_000), ("Extreme", 150_000_000)]
# key, title, unit, the least change worth telling (absolute, and as a part of the usual), what more and less are called.
METRICS = [("first_ms", "First picture", "ms", 20, 0.05, "slower", "quicker"),
           ("age_ms", "Frame age", "ms", 1, 0.05, "older", "newer"),
           ("encode_ms", "Encode time", "ms", 0.5, 0.05, "slower", "quicker"),
           ("frame_bytes", "Bytes per frame", "B", 100, 0.02, "more", "fewer"),
           ("fps", "Frames a second", "fps", 1, 0.03, "more", "fewer")]
KEYS = [m[0] for m in METRICS]
NOISE_PASSES = 5        # what a noise run needs
NIGHT_PASSES = 2        # the least of a night's three
MARGIN = 1.25           # the noise's spread, times this
USUAL_NIGHTS = 5        # how many nights make the usual
OTHERS_MOST = 1 / 6     # of the Mac's cores: more in other programs' use, and the pass is not judged


# What a measurement's output says

def figures(messages, client, host, warm=2.0):
    """One pass's numbers for one quality, from sillclient.py's messages.tsv and its output, and the host's lines while it was
    connected; the first `warm` seconds count for the first picture alone. A ValueError says what is missing."""
    frames = []
    for line in messages.splitlines():
        f = line.split("\t")
        if len(f) >= 4 and f[1] == "1": frames.append((float(f[0]), int(f[2]), int(f[3])))
    if not frames: raise ValueError("no picture came")
    steady = [f for f in frames if f[0] >= warm]
    if len(steady) < 2: raise ValueError("no frames after the first seconds")
    later = [f[2] for f in steady if not f[1]] or [f[2] for f in steady]      # a keyframe is another size altogether
    m = re.search(r"frame age p50 ([\d.]+)", client)
    if not m: raise ValueError("sillclient.py gave no LINK line")
    seconds = []
    for line in host.splitlines():
        if not line.startswith("[1s] ") or not line.endswith("· 1 client"): continue
        n, ms, age = (re.search(p, line) for p in (r" enc\.out (\d+)", r" enc\.ms ([\d.]+)/", r" enc\.age (-?[\d.]+)/"))
        if n and ms and age: seconds.append((int(n[1]), float(ms[1]), float(age[1])))
    seconds = seconds[int(warm):]
    count = sum(s[0] for s in seconds)
    if not count: raise ValueError("the host printed no encoder times")
    mean = lambda i: sum(s[0] * s[i] for s in seconds) / count
    # A frame's stamp is set as it leaves the encoder (StreamServer), so its whole age is the host's part and the way here.
    return {"first_ms": frames[0][0] * 1000, "age_ms": mean(2) + float(m[1]), "encode_ms": mean(1),
            "frame_bytes": sum(later) / len(later), "fps": (len(steady) - 1) / (steady[-1][0] - steady[0][0])}


def conditions(system, model, host):
    """What two runs must share to be compared: macOS's build, the Mac's model, the picture and its rate."""
    m = re.search(r"^Synthetic capture: (\d+)×(\d+) @(\d+) fps", host, re.M)
    if not m: raise ValueError("the host did not say what it captured")
    return f"macOS {system}, {model}, {m[1]}x{m[2]} at {m[3]}"


def refused(client, host, bitrate):
    """Why this measurement may not be recorded, or None: the hardware encoder's, or another quality's."""
    told = re.findall(r"settings at .*? maxFPS=\S+ bitrate=(\d+) .*? sw=(\S+)", client)
    if not told: return "the host sent no settings"
    if told[-1][1] != "1": return "the host was not on the software encoder"
    if "hardware HEVC" in host: return "the host spoke of the hardware encoder"
    if int(told[-1][0]) != bitrate: return f"the quality was {told[-1][0]}, not {bitrate}"
    return None


def state(others, cores, late, battery):
    """Whether a pass may be judged: ok, or why not."""
    if battery: return "on battery"
    if late: return "held"
    return "busy" if others > cores * OTHERS_MOST else "ok"


# The table

def line(row):
    out = []
    for c in COLUMNS:
        v = row[c]
        v = f"{v:.1f}" if isinstance(v, float) else str(v)
        if "\t" in v or "\n" in v: raise ValueError(f"{c}: a tab or a line break")
        out.append(v)
    return "\t".join(out) + "\n"


def read(text):
    """(rows, how many lines are not one): a half-written line, or one from a later version, is left out and never stops it."""
    rows, bad = [], 0
    for l in text.splitlines():
        if not l.strip() or l.split("\t") == COLUMNS: continue
        f = l.split("\t")
        try:
            if len(f) != len(COLUMNS): raise ValueError
            row = dict(zip(COLUMNS, f)); row["pass"] = int(row["pass"])
            for k in KEYS + ["others"]:
                row[k] = float(row[k])
                if not math.isfinite(row[k]) or row[k] < 0: raise ValueError
            if row["kind"] not in ("noise", "night"): raise ValueError
            rows.append(row)
        except ValueError: bad += 1
    return rows, bad


# The rule

def middle(values):
    v = sorted(values); n = len(v)
    return v[n // 2] if n % 2 else (v[n // 2 - 1] + v[n // 2]) / 2


def runs(rows):
    """The runs in order of their stamp: {run, kind, commit, conditions, passes: {quality: [row of an ok pass]}, left}."""
    out = {}
    for r in rows:
        run = out.setdefault((r["run"], r["kind"], r["commit"], r["conditions"]),
                             {"run": r["run"], "kind": r["kind"], "commit": r["commit"], "conditions": r["conditions"], "passes": {}, "left": []})
        if r["state"] == "ok": run["passes"].setdefault(r["quality"], []).append(r)
        else: run["left"].append(r["state"])
    return sorted(out.values(), key=lambda r: r["run"])


def figure(run, quality, key):
    """The middle of a run's passes, or None: too few of them could be judged."""
    passes = run["passes"].get(quality, [])
    return middle([p[key] for p in passes]) if len(passes) >= (NOISE_PASSES if run["kind"] == "noise" else NIGHT_PASSES) else None


def limit(noise, quality, metric):
    """How far apart the same build comes out (the rule, above)."""
    key, _, _, least, part, _, _ = metric
    of = {q: [p[key] for p in passes] for q, passes in noise["passes"].items() if len(passes) >= NOISE_PASSES}
    parts = [(max(v) - min(v)) / (middle(v) or 1) for v in of.values()]
    own, usual = max(of[quality]) - min(of[quality]), middle(of[quality])
    return max(MARGIN * own, MARGIN * middle(parts) * usual, least, part * usual)


def judge(all_runs, at):
    """The run at index `at` against the ones before it: {(quality, key): {now, usual, limit, verdict, word}}. The verdict is
    same, changed (from the usual) or crept (from the noise run alone); empty where there is no noise run to judge by."""
    run, before = all_runs[at], [r for r in all_runs[:at] if r["conditions"] == all_runs[at]["conditions"]]
    out = {}
    if run["kind"] != "night": return out
    for quality, _ in QUALITIES:
        for metric in METRICS:
            key = metric[0]; now = figure(run, quality, key)
            measured = [i for i, r in enumerate(before) if r["kind"] == "noise" and figure(r, quality, key) is not None]
            if now is None or not measured: continue
            noise = before[measured[-1]]; start = figure(noise, quality, key)
            nights = [f for f in (figure(r, quality, key) for r in before[measured[-1] + 1:] if r["kind"] == "night") if f is not None]
            usual = middle(([start] + nights)[-USUAL_NIGHTS:]); most = limit(noise, quality, metric)
            verdict, by = "same", now - usual
            if abs(now - usual) > most: verdict = "changed"
            elif abs(now - start) > most: verdict, by = "crept", now - start
            out[(quality, key)] = {"now": now, "usual": usual, "start": start, "limit": most, "verdict": verdict,
                                   "word": "" if verdict == "same" else metric[5] if by > 0 else metric[6]}
    return out


def shown(key, value):
    unit = {m[0]: m[2] for m in METRICS}[key]
    if key == "frame_bytes": return f"{value / 1000:.1f} kB"
    return f"{value:.0f} {unit}" if value >= 100 else f"{value:.1f} {unit}"


def words(all_runs):
    """The last run in a few lines: what a queue's board shows."""
    if not all_runs: return ["The table is empty."]
    run = all_runs[-1]; judged = judge(all_runs, len(all_runs) - 1); left = len(run["left"])
    tail = [f"{left} measurements left out: {', '.join(sorted(set(run['left'])))}."] if left else []
    if run["kind"] == "noise":
        full = sum(figure(run, q, "encode_ms") is not None for q, _ in QUALITIES)
        return tail + [f"NOISE measured on {run['commit']}: {full} of {len(QUALITIES)} qualities have their {NOISE_PASSES} passes."
                       + ("" if full == len(QUALITIES) else " Measure it again: the others cannot be judged.")]
    if not judged:
        measured = any(r["kind"] == "noise" and r["conditions"] == run["conditions"] and r["passes"] for r in all_runs)
        return tail + [f"NOT JUDGED {run['commit']}: " + ("too few passes on a Mac at rest." if measured else "NO NOISE RUN under these conditions.")]
    out = [f"{'CHANGED' if j['verdict'] == 'changed' else 'CREPT'} {q}, {title}: {shown(key, j['now'])}, "
           f"{shown(key, j['usual'] if j['verdict'] == 'changed' else j['start'])} before ({j['word']}; the noise is {shown(key, j['limit'])})"
           for (q, key), j in judged.items() if j["verdict"] != "same" for title in [t for k, t, *_ in METRICS if k == key]]
    return tail + out + [f"{len(out)} of {len(judged)} numbers changed on {run['commit']}."]


# The page

CSS = """:root{color-scheme:light dark;--bg:#f5f5f5;--card:#fff;--ink:#191919;--soft:#666;--grid:#e7e7e7;--line:#257de0;--flag:#dc3c3d}
@media(prefers-color-scheme:dark){:root{--bg:#101010;--card:#191919;--ink:#efefef;--soft:#9c9c9c;--grid:#303030;--line:#338ced}}
body{margin:0;background:var(--bg);color:var(--ink);font:15px/1.45 -apple-system,system-ui,sans-serif}main{max-width:1120px;margin:0 auto;padding:32px 20px}
h1{font-size:26px;margin:0 0 4px}p{margin:4px 0;color:var(--soft)}.say{color:var(--ink);font-size:17px;margin:6px 0}.say:first-of-type{margin-top:16px}
.card{background:var(--card);border-radius:14px;padding:8px 16px;margin:16px 0;overflow-x:auto}table{border-collapse:collapse;width:100%}
th{text-align:left;font-weight:600;padding:8px}td{padding:8px;border-top:1px solid var(--grid);vertical-align:top;font-variant-numeric:tabular-nums;white-space:nowrap}
.now{font-weight:600}.sub{color:var(--soft);font-size:12px}.flag{border:1px solid var(--flag);border-radius:6px;padding:0 5px;font-size:12px}
svg{display:block;margin:4px 0;overflow:visible}.band{fill:var(--grid)}.path{fill:none;stroke:var(--line);stroke-width:2;stroke-linejoin:round}
.dot{fill:var(--line);stroke:var(--card);stroke-width:2}.hit{fill:transparent}.hit:hover{fill:var(--line);fill-opacity:.25}summary{cursor:pointer;padding:8px}"""
W, H, NIGHTS = 150, 36, 30


def chart(points, verdict, key):
    """One number's nights, oldest first, over the band the last one is judged by. `points`: [(run, value)]."""
    values = [v for _, v in points]; low, high = min(values), max(values)
    if verdict: low, high = min(low, verdict["usual"] - verdict["limit"]), max(high, verdict["usual"] + verdict["limit"])
    span = (high - low) or 1
    x = lambda i: W * (i / (len(points) - 1) if len(points) > 1 else 0.5)
    y = lambda v: H - H * (v - low) / span
    out = [f'<svg width="{W}" height="{H}" role="img" aria-label="{len(points)} runs, the last {shown(key, values[-1])}">']
    if verdict:
        top = y(verdict["usual"] + verdict["limit"])
        out.append(f'<rect class="band" x="0" y="{top:.1f}" width="{W}" height="{y(verdict["usual"] - verdict["limit"]) - top:.1f}"/>')
    out.append('<polyline class="path" points="' + " ".join(f"{x(i):.1f},{y(v):.1f}" for i, v in enumerate(values)) + '"/>')
    out.append(f'<circle class="dot" cx="{x(len(values) - 1):.1f}" cy="{y(values[-1]):.1f}" r="4"/>')
    out += [f'<circle class="hit" cx="{x(i):.1f}" cy="{y(v):.1f}" r="8"><title>{html.escape(r["run"])}, {html.escape(r["commit"])}: {shown(key, v)}</title></circle>'
            for i, (r, v) in enumerate(points)]
    return "".join(out) + "</svg>"


def page(rows, bad=0):
    all_runs = runs(rows); e = html.escape
    out = ["<!DOCTYPE html><html lang=\"en\"><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width\"><title>Sill speed record</title>",
           f"<style>{CSS}</style><main><h1>Sill speed record</h1>",
           "<p>A test host on this Mac streams a moving test picture with a square of noise to a test device on this Mac. "
           "<b>The software encoder only:</b> these numbers show a change from one night to the next, not how fast Sill is with the Mac's own video encoder or over Wi-Fi.</p>"]
    if not all_runs: return "".join(out) + '<p class="say">Nothing is measured yet.</p></main></html>\n'
    last = all_runs[-1]; judged = judge(all_runs, len(all_runs) - 1)
    alike = [r for r in all_runs if r["conditions"] == last["conditions"]][-NIGHTS:]
    out += [f'<p class="say">{e(w)}</p>' for w in words(all_runs)]
    out.append(f"<p>{e(last['run'])}, {e(last['conditions'])}. Each chart has its own scale; the grey band is the noise around the usual. "
               "Only runs under these conditions are shown.</p><div class=\"card\"><table><tr><th>Quality</th>" + "".join(f"<th>{m[1]}</th>" for m in METRICS) + "</tr>")
    for quality, rate in QUALITIES:
        out.append(f'<tr><td><span class="now">{quality}</span><div class="sub">{rate // 1_000_000} Mbit/s</div></td>')
        for key in KEYS:
            points = [(r, f) for r, f in ((r, figure(r, quality, key)) for r in alike) if f is not None]
            j = judged.get((quality, key))
            if not points: out.append('<td class="sub">not measured</td>'); continue
            flag = ""
            if j and j["verdict"] != "same":
                up = j["now"] > (j["usual"] if j["verdict"] == "changed" else j["start"])
                flag = f' <span class="flag">{"▲" if up else "▼"} {j["word"]}{"" if j["verdict"] == "changed" else ", crept"}</span>'
            old = "" if points[-1][0] is last else '<div class="sub">not from the last run</div>'
            out.append(f'<td><span class="now">{shown(key, points[-1][1])}</span>{flag}{chart(points, j, key)}'
                       + (f'<div class="sub">usual {shown(key, j["usual"])} ± {shown(key, j["limit"])}</div>' if j else "") + old + "</td>")
        out.append("</tr>")
    out.append("</table></div><details class=\"card\"><summary>The last runs' measurements</summary><table><tr>" + "".join(f"<th>{e(c)}</th>" for c in COLUMNS) + "</tr>")
    for r in rows[-(3 * len(QUALITIES) * 5):][::-1]:
        out.append("<tr>" + "".join(f"<td>{e(f'{r[c]:.1f}' if isinstance(r[c], float) else str(r[c]))}</td>" for c in COLUMNS) + "</tr>")
    return "".join(out) + "</table></details>" + (f"<p>{bad} lines of the table could not be read.</p>" if bad else "") + "</main></html>\n"
