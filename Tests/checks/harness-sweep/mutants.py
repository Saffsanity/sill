"""One-place mutants of the sweep's files (Scripts/harness-photos/): each must make check.py fail. usage: mutants.py ROOT OUT
A mutant has a minute; one that never ends is caught."""
import glob
import os
import shutil
import subprocess
import sys

root, out = sys.argv[1:3]
here = os.path.dirname(os.path.abspath(__file__))
scripts, copy = os.path.join(root, "Scripts/harness-photos"), os.path.join(out, "mutant")
PLAN, SWEEP, REPORT, PICTURES = "sweep_plan.py", "sweep.py", "sweep_report.py", "sweeppic.swift"
MUTANTS = [
    (PLAN, "a size other than the layout's taken", 'if args[:2] != ["-SillLayout", plain[1]]:', 'if False:'),
    (PLAN, "an own simulator of any name", 'fields["own"].startswith("Sill agents ") and ', ''),
    (PLAN, "a screen that says its device", 'if "-SillLayout" in s["args"] or "-SillHinge" in s["args"]:', 'if False:'),
    (PLAN, "one name for two things", 'if any(name in m[k] for k in ("screens", "sets", "texts", "languages")) or', 'if'),
    (PLAN, "an unknown name passed over", '        if not got:\n            raise Wrong(f"{what} {a!r}: there is none")', '        if not got:\n            continue'),
    (PLAN, "a light photo of every screen", 'if any("{look}" in a for a in args) else ("dark",)', 'if True else ("dark",)'),
    (PLAN, "a screen's on= passed over", 'if not matches(f"{device[\'key\']}.{pose[\'pose\']}", screen["on"]):', 'if False:'),
    (PLAN, "what the commit lacks photographed", 'if not there(w)]', 'if False]'),
    (PLAN, "a language the commit lacks photographed", 'if language and not speaks(language):', 'if False:'),
    (PLAN, "a device's own simulator never used", 'own = bool(device["own"]) and device["own"] in made', 'own = False'),
    (PLAN, "the window's own screen on another device's simulator", 'window = pose["real"] and (own or not device["own"])', 'window = pose["real"]'),
    (PLAN, "the Duo folded back and forth", 'p["on"], p["look"], poses.index(f"{p[\'device\']}.{p[\'pose\']}")', 'p["on"], p["look"], p["name"]'),
    (PLAN, "nothing drawn turned", '    if h <= across and w <= down:\n        return True, 1.0', '    if h <= across and w <= down:\n        return False, 1.0'),
    (PLAN, "the cut from the corner", 'round((wide - w) / 2)', '0'),
    (PLAN, "frames turned the other way", 'cx, cy, w, h = cy, -cx, h, w', 'cx, cy, w, h = -cy, cx, h, w'),
    (PLAN, "frames of a smaller drawn screen as they are", 'cx / scale + size[0] / 2', 'cx + size[0] / 2'),
    (PLAN, "the island a change", '+ ([[x - 2, y - 2, w + 4, h + 4]] if w else [])', ''),
    (PLAN, "a drawn screen's corner not compared", 'if not photo["window"] or not report:', 'if not report:'),
    (PLAN, "an empty screen passed over", 'if commonest >= 0.999 or (commonest >= 0.97 and not words):', 'if False:'),
    (PLAN, "few words taken for none", '(commonest >= 0.97 and not words)', '(commonest >= 0.97)'),
    (PLAN, "a sentence that ends in … called cut", '"…" not in whole[at:at + len(start) + 2] and ', ''),
    (PLAN, "cut in the middle of any words that begin so", ' and end in whole[at + len(start):]', ''),
    (PLAN, "nothing off the edge", '(x < -4 or x + ew > w + 4)', '(x < -4)'),
    (PLAN, "a row that moves sideways called off the edge", 'and not scrolls(e, 0):\n            found("off', 'and True:\n            found("off'),
    (PLAN, "a list that moves counted as fixed", 'if not scrolls(e, 0) and not scrolls(e, 1) and', 'if'),
    (PLAN, "every list one that moves", 'if around["content"][axis] > around["frame"][2 + axis] + 1:', 'if True:'),
    (PLAN, "the page round a row not looked at", 'at = around.get("scroll")', 'at = None'),
    (PLAN, "moves taken for an argument", 'elif w == "moves":', 'elif w == "never":'),
    (PLAN, "what a list scrolled away counted", 'shown = e.get("shown", e["frame"])', 'shown = e["frame"]'),
    (PLAN, "a row and the bar over it called an overlap", 'if (a.get("scroll") != b.get("scroll")) or', 'if'),
    (PLAN, "the picture counted as a control", ' and e["frame"][2] * e["frame"][3] < 0.4 * w * h]', ']'),
    (PLAN, "a control that ends at the fold called in it", 'if min(lies) > much and', 'if min(lies) >= 0 and'),
    (PLAN, "a bar across the fold called in it", 'or share > 0.25)', 'or True)'),
    (PLAN, "a list's rows measured by their words", 'if e.get("scroll") is None and min(', 'if min('),
    (PLAN, "a row in no list measured by its words", ' and e["frame"][2] < 8 * e["frame"][3]', ''),
    (PLAN, "iOS's own segments called small", ' and not e.get("segment")', ''),
    (PLAN, "words called a control", 'if e["kind"] in CONTROLS and e.get("label")]', 'if e.get("label")]'),
    (PLAN, "a button in its row called an overlap", '0.15 * small < across * down < 0.9 * small', '0.15 * small < across * down'),
    (PLAN, "two that touch called an overlap", 'if min(across, down) > 6 and 0.15 * small <', 'if min(across, down) > 0 and 0 * small <'),
    (PLAN, "40 points enough", 'and min(e["frame"][2:]) < 43.5', 'and min(e["frame"][2:]) < 30'),
    (PLAN, "English passed over", 'if strings.get(part, part) != part:', 'if False:'),
    (PLAN, "a word that is the same called English", 'if strings.get(part, part) != part:', 'if part in strings:'),
    (PLAN, "known on every photo", 'fnmatch.fnmatchcase(name, k["photo"]) and ', ''),
    (PLAN, "the changed counted without a baseline", 'had = [n for n in taken if n in before]', 'had = taken'),
    (PLAN, "what was there before called new", 'and (f["rule"], f["about"]) not in old(n)]', ']'),
    (PLAN, "the known called new", 'if not f.get("known") and (f["rule"]', 'if (f["rule"]'),
    (SWEEP, "a photo halfway through a fade", '        if now == last:', '        if last:'),
    (SWEEP, "a screen that always moves never taken", 'for _ in range(most):', 'for _ in iter(int, 1):'),
    (SWEEP, "any cache of that name taken", '"Library/Application Support/PRBPosterExtensionDataStore")', '"Library")'),
    (SWEEP, "a device that streams not seen", 'if clients and int(clients[-1]) > 0:', 'if False:'),
    (SWEEP, "the first count taken for the last", 'int(clients[-1]) > 0', 'int(clients[0]) > 0'),
    (SWEEP, "battery passed over", """if "'Battery Power'" in battery""", """if "'No Power'" in battery"""),
    (SWEEP, "--accept takes everything", 'if (patterns and not plan.matches(name, patterns)) or r.get("error"):', 'if r.get("error"):'),
    (SWEEP, "--accept takes a photo that failed", ' or r.get("error"):\n            continue\n        shutil', ':\n            continue\n        shutil'),
    (SWEEP, "--accept forgets the others", 'done, kept, n = results_of(out), baseline(), 0', 'done, kept, n = results_of(out), {}, 0'),
    (REPORT, "what changed left out", 'if total["changed"]:\n        add(f"<h2', 'if False:\n        add(f"<h2'),
    (REPORT, "a name's marks taken for the page's", 'return html.escape(str(s), quote=True)', 'return str(s)'),
    (REPORT, "only the first pose of each screen", 'for x in (x for x in photos if x["screen"] == screen and', 'for x in (x for x in photos[:1] if x["screen"] == screen and'),
    (PICTURES, "every moved edge a change", 'if near(a, b, x, y, tolerance) && near(b, a, x, y, tolerance) { continue }', ''),
    (PICTURES, "looked at one way only", 'near(a, b, x, y, tolerance) && near(b, a, x, y, tolerance)', 'near(b, a, x, y, tolerance)'),
    (PICTURES, "stray pixels a change", 'least = 8', 'least = 1'),
    (PICTURES, "the clock a change", 'if ignore.contains(where:', 'if false && ignore.contains(where:'),
    (PICTURES, "green not looked at", 'abs(one[x, y, 1] - other[u, v, 1]) <= tolerance', 'true'),
    (PICTURES, "turned the other way", 'c.translateBy(x: CGFloat(image.height), y: 0)\n    c.rotate(by: .pi / 2)', 'c.translateBy(x: 0, y: CGFloat(image.width))\n    c.rotate(by: -.pi / 2)'),
    (PICTURES, "the box upside down", 't = min(t, y); b = max(b, y + 1)', 't = min(t, new.height - y - 1); b = max(b, new.height - y)'),
    (PICTURES, "another size compared all the same", 'guard image.width == new.width, image.height == new.height else {', 'guard image.width == new.width || true else {'),
]
caught = 0
for file, what, old, new in MUTANTS:
    source = open(os.path.join(scripts, file), encoding="utf-8").read()
    if source.count(old) != 1:
        print(f"{what}: NOT APPLIED (pattern found {source.count(old)} times)")
        continue
    shutil.rmtree(copy, ignore_errors=True)
    os.makedirs(copy)
    for f in glob.glob(os.path.join(scripts, "*.py")) + glob.glob(os.path.join(scripts, "sweep.*")):
        shutil.copy(f, copy)
    open(os.path.join(copy, file), "w", encoding="utf-8").write(source.replace(old, new))
    tool = os.path.join(out, "sweeppic")
    if file == PICTURES or not os.path.exists(tool):
        built = os.path.join(out, "sweeppic-mutant") if file == PICTURES else tool
        r = subprocess.run(["swiftc", "-O", os.path.join(copy if file == PICTURES else scripts, PICTURES), "-o", built], capture_output=True, text=True)
        if r.returncode != 0:
            print(f"{what}: DOES NOT COMPILE {r.stderr[-300:]}")
            continue
        tool = built
    try:
        r = subprocess.run([sys.executable, os.path.join(here, "check.py"), root, copy, tool], capture_output=True, text=True, timeout=60)
        failing = [l for l in r.stdout.splitlines() if l.startswith("FAIL")] or ([f"FAIL {r.stderr.strip().splitlines()[-1]}"] if r.returncode else [])
    except subprocess.TimeoutExpired:
        failing = ["FAIL it never ended"]
    caught += bool(failing)
    print(f"{what}: {'caught, ' + failing[0][5:160] if failing else 'NOT CAUGHT'}")
shutil.rmtree(copy, ignore_errors=True)
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
