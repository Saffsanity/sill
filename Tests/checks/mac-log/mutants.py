"""One-place mutants of Scripts/maclog.py and the two readers: each must make check.py fail. usage: mutants.py ROOT"""
import os
import shutil
import subprocess
import sys

root = sys.argv[1]
here = os.path.dirname(os.path.abspath(__file__))
copy = os.path.join(root, ".build/checks/mac-log/mutant")
FILES = ["maclog.py", "capture-check/macos.py", "keyboard-check/macos.py"]
sources = {f: open(os.path.join(root, "Scripts", f), encoding="utf-8").read() for f in FILES}
L, C, K = FILES
MUTANTS = [
    (L, "lines out of the time asked for", "return ordered([e for e in entries if e is not None and begin <= e.at <= end])", "return ordered([e for e in entries if e is not None])"),
    (L, "lines out of the time kept", "if entry is None or not begin <= entry.at <= end: continue", "if entry is None: continue"),
    (L, "the lines not in order", "return sorted(entries, key=lambda entry: entry.at)", "return entries"),
    (L, "a kept file written over", 'open(arguments.save, "x"', 'open(arguments.save, "w"'),
    (L, "a kept file's lines not chosen again", "if e is None or e.process or wanted(e.text)]", "if True]"),
    (L, "Sill's lines not kept", 'if keep: keep.write("sill: " + line)', "pass"),
    (L, "macOS's lines not kept", 'if keep: keep.write(line if line.endswith("\\n") else line + "\\n")', "pass"),
    (L, "hours taken for minutes", '"h": 3600', '"h": 60'),
    (L, "a path for a name", '.rsplit("/", 1)[-1]', ""),
    (L, "the command's words not kept whole", "{shlex.quote(predicate)}", "{predicate}"),
    (C, "a wait of 60 s let pass", "HELD = 1.0 ", "HELD = 60.0 "),
    (C, "late display news not seen", "LATE_NEWS = 1.0 ", "LATE_NEWS = 99.0 "),
    (C, "every account's lines", "if uid is not None and e.uid != uid: continue", "pass"),
    (C, "the second stretch not joined to the first", "                bound[place] = s\n        found", "                pass\n        found"),
    (C, "the newest start joined, not the oldest", "s = ready[0]; between.remove(s)", "s = ready[-1]; between.remove(s)"),
    (C, "an answered start still open", 'if meaning == "answered": bound.pop(place, None)', 'if meaning == "answered": s.steps.pop()'),
    (C, "a stream that was not made taken for one", '"stream = 0x0" in text', "False"),
    (C, "the first line of two counted", 'if stream[1] == "init" and "stream = " not in text: continue', "pass"),
    (C, "Sill's 5 s forgotten", "float(late[1]) + 5)", "float(late[1]))"),
    (C, "the sound sign counted twice", "> SMALL: r.marks.append", ">= 0: r.marks.append"),
    (C, "an unanswered start not held", "if over is None and not self.refused:", "if False:"),
    (C, "a start with sound not told", 'if s is not None and "audioEnabled=1" in text: s.sound = True', "pass"),
    (C, "who asked not told", "if s is not None and CLIENT.search(text): s.client", "if False: s.client"),
    (C, "an arrival alone not told", "r.waiting = [at for at, _ in arrivals]", "r.waiting = []"),
    (C, "an arrival at another service", "mine = [x for x in arrivals if x[1] == e.pid]", "mine = arrivals[:]"),
    (C, "a stop done taken for an open one", "if open_: open_[0][1] = e.at; stops.remove(open_[0])", "if open_: stops.remove(open_[0])"),
    (C, "the quiet lines let in", "return bool(SILLS.search(text)) and not QUIET.search(text)", "return True"),
    (C, "the sound service's end not told", 'if how == "ClientDied"', 'if how == "Gone"'),
    (C, "what went through not told", "if others: out.append", "if False: out.append"),
    (C, "Sill's ask with no answer not told", "elif o.over is None: out.append", "elif False: out.append"),
    (C, "an ask of an earlier launch answered twice", "if found[2]: open_[number] = Own(", "if found[2] and number not in [o.number for o in out]: open_[number] = Own("),
    (C, "an ask left out dated by its next line", "Own(number, e.at - maclog.timedelta(seconds=after), found[7])", "Own(number, e.at, found[7])"),
    (C, "a failed ask taken for an answered one", 'elif found[4] == "failed": o.failed', 'elif found[4] == "never": o.failed'),
    (C, "Sill's lines told twice", "        if OWN.match(e.text): continue\n", ""),
    (C, "a start without Sill's number", "s.ask = near[-1].number; free.remove(near[-1])", "pass"),
    (C, "a start with the next ask's number", "-0.002 <= (s.first - o.at).total_seconds() < NEAR", "True"),
    (K, "Sill's reason not told", 'if told_[2]: r.why[(e.at, told_[1])] = told_[2]', "pass"),
    (K, "a reason with its time counted by itself", r"(?:so for|\d+ looks? before|last found)", r"(?:last found)"),
    (K, "a word with a reason not counted", r"(?:: (.+))?$", "$"),
    (K, "the other account's cursor", "and (uid is None or e.uid == uid):", "and True:"),
    (K, "each off and on told", "SETTLED = 0.1 ", "SETTLED = 0.0 "),
    (K, "the cursor by its last line", "while k > i and r.cursor[k - 1][1] == on: k -= 1", "pass"),
    (K, "an app in front told twice", "if found and int(found[1]) != front:", "if found:"),
    (K, "a name cut at its first dot", r"<keyboardFocus; (.*?)\.(\d+)[;>]", r"<keyboardFocus; ([^.]*)\.(\d+)[;>]"),
    (K, "an app's own rules taken for the window server's", "if not RULE.search(e.text): continue ", "if False: continue "),
    (K, "Sill's keys not told", "for at, n in r.typed if a <= at", "for at, n in r.typed if False"),
    (K, "the clocks added the wrong way", "at -= maclog.timedelta(seconds=ahead)", "at += maclog.timedelta(seconds=ahead)"),
    (K, "the clocks' bounds swapped", "return max(least) if least else None, min(most) if most else None", "return min(most) if most else None, max(least) if least else None"),
    (K, "pairs out of reach", "<= PAIR]\n", "<= 99]\n"),
    (K, "clocks that do not agree believed", "and least > most:", "and False:"),
    (K, "a refresh's line let in", 'or found[7].startswith("f ")', "or False"),
    (K, "the greeting counted as a flip", 'if what in ("editable", "none") and not greeting(at)]', 'if what in ("editable", "none")]'),
    (K, "a none that another app explains", "or lately(t for t, _ in r.front)", ""),
    (K, "a none at a cursor that is off", "if not before or not before[-1][1]: continue", "if not before: continue"),
    (K, "Sill's word before macOS's cursor", "for on in ons if 0 <= (at - on).total_seconds() <= NEAR]", "for on in ons if (at - on).total_seconds() <= NEAR]"),
    (K, "the whole time round a mark", "<= around for m in marks)]", "<= 99 for m in marks)]"),
]
if subprocess.run([sys.executable, os.path.join(here, "check.py"), os.path.join(root, "Scripts")], capture_output=True).returncode:
    sys.exit("the check fails without a mutant: run Tests/checks/mac-log/run.sh first")
caught = 0
for file, what, old, new in MUTANTS:
    what = f"{file}: {what}"
    if sources[file].count(old) != 1:
        print(f"{what}: NOT APPLIED (pattern found {sources[file].count(old)} times)")
        continue
    shutil.rmtree(copy, ignore_errors=True)
    for f, text in sources.items():
        path = os.path.join(copy, f); os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w", encoding="utf-8") as out: out.write(text.replace(old, new) if f == file else text)
    r = subprocess.run([sys.executable, os.path.join(here, "check.py"), copy], capture_output=True, text=True, timeout=120)
    failing = [line for line in r.stdout.splitlines() if line.startswith("FAIL")]
    caught += r.returncode != 0
    print(f"{what}: {'caught, ' + (failing or [r.stderr.strip()[-160:]])[0][:150] if r.returncode else 'NOT CAUGHT'}")
shutil.rmtree(copy, ignore_errors=True)
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
