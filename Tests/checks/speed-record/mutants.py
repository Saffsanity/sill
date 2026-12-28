"""One-place mutants of Scripts/speed-record/record.py: each must make check.py fail. usage: mutants.py ROOT"""
import os
import shutil
import subprocess
import sys

root = sys.argv[1]
here = os.path.dirname(os.path.abspath(__file__))
copy = os.path.join(root, ".build/checks/speed-record/mutant")
source = open(os.path.join(root, "Scripts/speed-record/record.py"), encoding="utf-8").read()
MUTANTS = [
    ("any message taken for a picture", 'and f[1] == "1": frames', 'and f[1] in "016": frames'),
    ("the first seconds counted", "steady = [f for f in frames if f[0] >= warm]", "steady = frames"),
    ("keyframes counted in a frame's bytes", "[f[2] for f in steady if not f[1]] or", "[] or"),
    ("the host's first seconds counted", "seconds = seconds[int(warm):]", "pass"),
    ("a second without a device counted", 'or not line.endswith("· 1 client")', ""),
    ("the encoder's time not weighed", "sum(s[0] * s[i] for s in seconds) / count", "sum(s[i] for s in seconds) / len(seconds)"),
    ("the way here left out of a frame's age", "mean(2) + float(m[1])", "mean(2)"),
    ("the host's part of the age taken from its time", '"age_ms": mean(2)', '"age_ms": mean(1)'),
    ("the last frame counted twice in the rate", "(len(steady) - 1) /", "len(steady) /"),
    ("the hardware encoder recorded", 'if told[-1][1] != "1":', "if False:"),
    ("the hardware encoder's line let pass", 'if "hardware HEVC" in host:', "if False:"),
    ("the first settings believed", "if int(told[-1][0]) != bitrate:", "if int(told[0][0]) != bitrate:"),
    ("the picture's size left out of the conditions", "{m[1]}x{m[2]} at", "at"),
    ("a busy Mac judged", '"busy" if others > cores * OTHERS_MOST else "ok"', '"ok"'),
    ("a pass on battery judged", "if battery:", "if False:"),
    ("a pass held up judged", "if late:", "if False:"),
    ("a tab written", 'if "\\t" in v or', "if False or"),
    ("a half line read", "if len(f) != len(COLUMNS): raise ValueError", "f = (f + [''] * 13)[:13]"),
    ("a longer line read", "len(f) != len(COLUMNS)", "len(f) < len(COLUMNS)"),
    ("nan read", "not math.isfinite(row[k]) or", ""),
    ("less than nothing read", "or row[k] < 0", ""),
    ("another kind read", 'if row["kind"] not in ("noise", "night"): raise ValueError', "pass"),
    ("what is left out not counted", "except ValueError: bad += 1", "except ValueError: pass"),
    ("the middle of two the higher", "(v[n // 2 - 1] + v[n // 2]) / 2", "v[n // 2]"),
    ("the runs in the table's order", 'return sorted(out.values(), key=lambda r: r["run"])', "return list(out.values())"),
    ("a pass that is not ok counted", 'if r["state"] == "ok":', "if True:"),
    ("one pass enough", "NIGHT_PASSES = 2 ", "NIGHT_PASSES = 1 "),
    ("three passes wanted of a night", "NIGHT_PASSES = 2 ", "NIGHT_PASSES = 3 "),
    ("four passes enough for the noise", "NOISE_PASSES = 5 ", "NOISE_PASSES = 4 "),
    ("the mean for the middle", "return middle([p[key] for p in passes])", "return sum(p[key] for p in passes) / len(passes)"),
    ("the quality's own noise not looked at", "max(MARGIN * own, MARGIN * middle(parts)", "max(0 * own, 0.5 * middle(parts)"),
    ("the plain spread", "MARGIN = 1.25 ", "MARGIN = 1.0 "),
    ("the qualities' middle spread not looked at", "MARGIN * middle(parts) * usual, ", ""),
    ("the widest quality's spread for all", "middle(parts) * usual", "max(parts) * 1.1 * usual"),
    ("no least change", "usual, least, part", "usual, part"),
    ("no least part", ", part * usual)", ")"),
    ("another macOS compared", '[r for r in all_runs[:at] if r["conditions"] == all_runs[at]["conditions"]]', "all_runs[:at]"),
    ("a noise run judged", 'if run["kind"] != "night": return out', "pass"),
    ("the first noise run for good", "before[measured[-1]]; start", "before[measured[0]]; start"),
    ("the nights before the noise run counted", "before[measured[-1] + 1:]", "before"),
    ("every night the usual", "[-USUAL_NIGHTS:]", ""),
    ("last night alone the usual", "([start] + nights)[-USUAL_NIGHTS:]", "([start] + nights)[-1:]"),
    ("a change at the noise told", "abs(now - usual) > most", "abs(now - usual) >= most"),
    ("only more told", "if abs(now - usual) > most", "if now - usual > most"),
    ("a creep not told", "elif abs(now - start) > most:", "elif False:"),
    ("more and less swapped", "metric[5] if by > 0 else metric[6]", "metric[6] if by > 0 else metric[5]"),
    ("bytes in thousands said as they are", 'value / 1000:.1f} kB', 'value:.1f} kB'),
    ("a creep told from the usual", "j['usual'] if j['verdict'] == 'changed' else j['start'])} before", "j['usual'])} before"),
    ("not judged taken for no change", "    if not judged:\n", "    if False:\n"),
    ("another macOS's noise run taken for one", 'r["kind"] == "noise" and r["conditions"] == run["conditions"] and', 'r["kind"] == "noise" and'),
    ("what was left out not said", "if left else []", "if False else []"),
    ("a noise run without its passes called whole", "if full == len(QUALITIES) else", "if True else"),
    ("the page without its warning", "<b>The software encoder only:</b>", ""),
    ("other conditions in the charts", '[r for r in all_runs if r["conditions"] == last["conditions"]][-NIGHTS:]', "all_runs[-NIGHTS:]"),
    ("every number flagged", 'if j and j["verdict"] != "same":', "if j:"),
    ("the table's words not escaped", 'html.escape(r["commit"])}: ', 'r["commit"]}: '),
    ("the lines not read not said", "if bad else", "if False else"),
]
off = [(what, source.count(old)) for what, old, _ in MUTANTS if source.count(old) != 1]
for what, n in off: print(f"{what}: NOT APPLIED (pattern found {n} times)")
if "--patterns" in sys.argv: print(f"{len(MUTANTS) - len(off)} of {len(MUTANTS)} patterns found once"); sys.exit(len(off))
run = lambda folder: subprocess.run([sys.executable, os.path.join(here, "check.py"), folder], capture_output=True, text=True, timeout=60)
if run(os.path.join(root, "Scripts/speed-record")).returncode: sys.exit("the check fails without a mutant: run Tests/checks/speed-record/run.sh first")
caught = 0
for what, old, new in MUTANTS:
    if source.count(old) != 1: continue
    shutil.rmtree(copy, ignore_errors=True); os.makedirs(copy)
    with open(os.path.join(copy, "record.py"), "w", encoding="utf-8") as out: out.write(source.replace(old, new))
    try: r = run(copy); failing = [l for l in r.stdout.splitlines() if l.startswith("FAIL")] or [r.stderr.strip()[-150:]]; missed = r.returncode == 0
    except subprocess.TimeoutExpired: failing, missed = ["past its time limit"], False
    caught += not missed
    print(f"{what}: {'NOT CAUGHT' if missed else 'caught, ' + failing[0][:150]}")
shutil.rmtree(copy, ignore_errors=True)
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
