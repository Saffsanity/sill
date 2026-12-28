"""Scripts/trials.py's reading of steps and answers, and the rules that keep Trials out of every build but a test build.
See README.md. usage: rules.py ROOT. SILL_TRIALS_OVERRIDE=REL=PATH reads PATH in place of ROOT/REL (mutants.py)."""
import contextlib, importlib.util, io, json, os, re, sys, tempfile

sys.dont_write_bytecode = True
root = sys.argv[1]
override = dict([os.environ["SILL_TRIALS_OVERRIDE"].split("=", 1)]) if os.environ.get("SILL_TRIALS_OVERRIDE") else {}
failed = passed = 0


def rule(ok, what, detail=""):
    global failed, passed
    passed, failed = passed + bool(ok), failed + (not ok)
    if not ok:
        print(f"FAIL {what}" + (f": {detail}" if detail != "" else ""))


def path(rel):
    return override.get(rel, os.path.join(root, rel))


def read(rel):
    with open(path(rel), encoding="utf-8") as f:
        return f.read()


spec = importlib.util.spec_from_loader("trials", loader=None)
trials = importlib.util.module_from_spec(spec)
trials.__file__ = path("Scripts/trials.py")
exec(compile(read("Scripts/trials.py"), "trials.py", "exec"), trials.__dict__)
fixtures = os.path.join(root, "Tests/checks/trials/fixtures")

# 1. A written step, in the forms people and agents write them.
for raw, title, time, steps, wrong in [
    ("*One minute.* Hold it upright. Right: the same. Wrong: the big trackpad.", "Hold it upright", "One minute", "Right: the same.", "The big trackpad."),
    ("(One minute.) Tap Desktop. Aa goes. Failure: a gap.", "Tap Desktop", "One minute", "Aa goes.", "A gap."),
    ("**A crash (one minute).** Paste the line. It comes back. Failure: no icon, or two.", "A crash", "One minute", "Paste the line. It comes back.", "No icon, or two."),
    ("**Controls**, twice. It opens, then closes. Failure: a check mark.", "Controls", None, "Twice. It opens, then closes.", "A check mark."),
    ("Pair it (about two minutes): tap the Mac. A failure looks like: a code.", "Pair it", "About two minutes", "Tap the Mac.", "A code."),
    ("Pair it (one minute): tap it. What failure looks like: iPhone says no.", "Pair it", "One minute", "Tap it.", "iPhone says no."),
    ("**Look again (two minutes).** Same page. Wrong would be Go Back anywhere else.", "Look again", "Two minutes", "Same page.", "Go Back anywhere else."),
    ("**At most three (optional, five minutes).** Wait. Failure: a fourth.", "At most three", "Optional, five minutes", "Wait.", "A fourth."),
    ("Touch `two` icons, on [purpose](https://x.y). Wrong: a click.", "Touch two icons, on purpose", None, "", "A click."),
    ("Type it. The wrong one stays wrong: look for that.", "Type it", None, "The wrong one stays wrong: look for that.", ""),
    ("Say whether it feels right", "Say whether it feels right", None, "", ""),
    ("Settings › Keyboard and Dictation: turn on Laptop Keyboard, then Use When Open Flat right under it. Wrong: no.",
     "Settings › Keyboard and Dictation", None, "Turn on Laptop Keyboard, then Use When Open Flat right under it.", "No."),
    ("Turn on Laptop Keyboard, fold the Duo like a laptop, and then tap Apps, a window and Settings on the strip, one by one. Wrong: no.",
     "Turn on Laptop Keyboard, fold the Duo like a laptop, and…", None,
     "Turn on Laptop Keyboard, fold the Duo like a laptop, and then tap Apps, a window and Settings on the strip, one by one.", "No."),
]:
    got = trials.step(raw)
    rule(got == {"title": title, "time": time, "steps": steps, "wrong": wrong}, f"the step {raw[:50]!r}", got)

# 2. Where the steps are: a description's own headings, a bold line as one, and nothing else.
body = ("## Defaults to confirm\n\n1. Off.\n\n## Only you can do these\n\n1. *One minute.* Do it. Wrong: no.\n   - and this\n2. Again.\n\nSome words.\n\n"
        "```\n## Steps for Noah\n1. code\n```\n## Changed after the first trial\n\n1. Not a step.\n")
rule([s["title"] for s in trials.from_markdown(body)] == ["Do it", "Again"], "only what is under a heading for Noah", trials.from_markdown(body))
rule(trials.numbered("1. a\n   b\n   - c\n2. d\ne\n") == ["a b\nc", "d"], "a step's own lines stay with it", trials.numbered("1. a\n   b\n   - c\n2. d\ne\n"))
bold = "**Defaults taken**\n\n1. Off.\n\n**Only you can do these** (shortest first)\n\n1. Go. Wrong: no.\n"
rule([s["title"] for s in trials.from_markdown(bold)] == ["Go"], "a bold line is a heading too", trials.from_markdown(bold))
close = "Words.\n\n**For Noah to try**\n1. Go. Wrong: no.\n"
rule([s["title"] for s in trials.from_markdown(close)] == ["Go"], "and one with its steps right under it", trials.from_markdown(close))
listed = trials.from_checklist("## Wave 1 (ten minutes)\n\n**1.1 Rename the Mac** (1 minute)\n- Do: type a name.\n- See: the new one.\n- Wrong: it leaves the list.\n- For: names #12.\n")
rule(listed == [("Wave 1", {"title": "1.1 Rename the Mac", "time": "1 minute", "steps": "Type a name.\nRight: the new one.", "wrong": "It leaves the list."})],
     "VERIFY.md's own form", listed)

# 3. The list, as the device reads it (fixtures/list.json, which main.swift reads); its ids aside, which are digests.
made = trials.of_source(os.path.join(fixtures, "hand-back.json"))
with open(os.path.join(fixtures, "list.json"), encoding="utf-8") as f:
    wanted = json.load(f)["trials"]
strip = lambda ts: [{k: v for k, v in t.items() if k != "id"} for t in ts]
rule(strip(made) == strip(wanted), "a hand-back's noahSteps make the list the device reads", made)
rule(len({t["id"] for t in made}) == 3 and all(re.fullmatch(r"770-[0-9a-f]{10}", t["id"]) for t in made), "each has an id of its own", [t["id"] for t in made])
one = [trials.step("Go. Wrong: no.")]
ids = [trials.finish(one, 7, "A", h)[0]["id"] for h in ("h1", "h1", "h2")]
rule(ids[0] == ids[1] != ids[2], "the same trial on the same head keeps its id; a new head is a new trial", ids)

# 4. The answers, as the device writes them (fixtures/answers.json, which main.swift writes).
with open(os.path.join(fixtures, "answers.json"), encoding="utf-8") as f:
    answers = json.load(f)
with tempfile.TemporaryDirectory() as t:
    def put(name, **change):
        with open(os.path.join(t, name), "w", encoding="utf-8") as f:
            json.dump(dict(answers, **change), f)
    put("Sill Trials a iPhone19,4 1.json", saved="2026-12-28T08:00:00Z", answers=[])
    put("Sill Trials a iPhone19,4 2.json")
    put("Sill Trials b iPad16,1 1.json", device="iPad16,1", saved="2026-12-28T07:00:00Z", answers=answers["answers"][:1])
    put("Sill Trials c.json", tree=dict(answers["tree"], commit="0ld"), saved="2026-12-01T07:00:00Z")
    put("Sill Trials d.json", form=2)
    put("notes.json", saved="2027-01-01T07:00:00Z")
    out, err = io.StringIO(), io.StringIO()
    with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
        sys.argv = ["trials.py", "read", t]
        status = trials.main()
    lines = out.getvalue().splitlines()
    rule(status == 0 and "d.json" in err.getvalue(), "a file in a later form is named, never guessed at", err.getvalue())
    rule(lines == ["test-all-1227g f0924a0d6c, iPhone19,4, iOS 27.1, Sill 0.7.1 (4), sent 2026-12-28T09:23:07Z: 2 of 3 done",
                   "  FAIL  Fold it (#770): The key row flashed once  [2026-12-28T09:21:00Z]", "  note  Say whether it feels right (#770): Not tonight",
                   "  pass  Turn it on (#770)", "test-all-1227g f0924a0d6c, iPad16,1, iOS 27.1, Sill 0.7.1 (4), sent 2026-12-28T07:00:00Z: 1 of 3 done",
                   "  pass  Turn it on (#770)"],
         "the newest file of each device, for the newest tree, failures first", "\n" + out.getvalue())

# 5. No build people get has any of it.
FILES = ["Trials.swift", "TrialsPage.swift", "Trials.json"]


def outside_debug(text):
    """The lines of a Swift file that a build without DEBUG compiles."""
    stack, out = [], []
    for line in text.split("\n"):
        s = line.strip()
        if s.startswith("#if"):
            stack.append(s == "#if DEBUG")
        elif s.startswith(("#else", "#elseif")):
            # What follows `#if DEBUG`'s #else is in Release; any other #else is taken as it is.
            stack[-1] = False
        elif s.startswith("#endif"):
            stack.pop()
        elif not any(stack):
            out.append(line)
    return out


for name in FILES[:2]:
    left = [l for l in outside_debug(read("iOSClient/" + name)) if l.strip()]
    rule(not left, f"{name} is inside #if DEBUG as a whole", left[:3])
uses = re.compile(r"\bTrials(?:Board|Row|Sheet|Page|Sample)?\b")
bad = []
for folder, _, names in os.walk(os.path.join(root, "iOSClient")):
    for n in sorted(names):
        rel = os.path.relpath(os.path.join(folder, n), root)
        if n.endswith(".swift") and n not in FILES:
            bad += [f"{rel}: {l.strip()}" for l in outside_debug(read(rel)) if uses.search(l.split("//")[0])]
rule(not bad, "nothing outside #if DEBUG names Trials", bad[:3])
project = read("iOSClient/Sill.xcodeproj/project.pbxproj")
configs = re.findall(r"/\* (Debug|Release) \*/ = \{\n\t\t\tisa = XCBuildConfiguration;\n(.*?)\n\t\t\};", project, re.S)
app = {kind: text for kind, text in configs if "PRODUCT_BUNDLE_IDENTIFIER = me.saffer.sill;" in text}
excluded = re.search(r'EXCLUDED_SOURCE_FILE_NAMES = "([^"]*)";', app.get("Release", ""))
rule(excluded and set(FILES) <= set(excluded.group(1).split()), "the app's Release configuration leaves all three files out", excluded and excluded.group(1))
rule("EXCLUDED_SOURCE_FILE_NAMES" not in app.get("Debug", "EXCLUDED_SOURCE_FILE_NAMES"), "its Debug configuration does not", "")
kinds = ["Sources", "Sources", "Resources"]
rule(all(project.count(f"/* {n} in {k} */ = {{") == 1 and project.count(f"/* {n} in {k} */,") == 1 for n, k in zip(FILES, kinds)),
     "each is built into the app once, the list as a resource", "")
own = json.loads(read("iOSClient/Trials.json"))
rule(own["trials"] == [] and own["tree"]["commit"] == "", "the repository's own list is empty (Scripts/trials.py make fills an assembled tree's, which is never pushed)", own["tree"])
wire = [os.path.join(d, n) for d, _, ns in os.walk(os.path.join(root, "Sources")) for n in ns if n.endswith(".swift")
        and re.search(r"\bTrials(?:Board|Page)\b|Trials\.json|Sill Trials", open(os.path.join(d, n), encoding="utf-8").read())]
rule(not wire, "nothing in Sources/ knows of it: no kind and no field on the wire", wire[:3])
release = read("Scripts/release-ios.sh")
said = re.search(r'grep -a -q -F "([^"]+)" "\$app/Sill" \|\| fail', release)
rule('[ ! -e "$app/Trials.json" ] || fail' in release and said and said.group(1) in read("iOSClient/Trials.swift"),
     "release-ios.sh refuses an app with the list or the page in it", said and said.group(1))

print(f"{'ok  ' if not failed else 'FAIL'} trials: {passed} of {passed + failed} rules")
sys.exit(1 if failed else 0)
