"""The rules that keep branches out of each other's way (2026-11-12, branch `tooling-speedup`): every
check folder describes itself, no table or list of the checks is kept by hand, CI reads the checks
with mutants from the folders, and the notes of a piece of work go in its own docs/steps file, not
back into CLAUDE.md; CLAUDE.md stays lean (2026-11-18, branch `lean-claude-md`); no property list
in git names a key twice in one dict (2026-12-08, branch `permissions-removable-volumes`); and no Xcode
project gives one number to two things (2026-12-25, branch `settings-swipe-back`). Prints `ok` or
`FAIL` per rule, exits 1 on any FAIL. usage: rules.py ROOT"""
import glob
import importlib.util
import json
import os
import re
import subprocess
import sys
import xml.etree.ElementTree as ET

sys.dont_write_bytecode = True      # importing mutant-checks.py leaves no __pycache__ behind
root = sys.argv[1]
checks = os.path.join(root, "Tests/checks")
failed = passed = 0


def rule(ok, what, detail=""):
    global failed, passed
    if ok:
        passed += 1
        print(f"ok   {what}")
    else:
        failed += 1
        print(f"FAIL {what}" + (f": {detail}" if detail else ""))


def read(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


# 1. Each check describes itself: README.md, its name as the heading, **Checks:** and **Compiles:**.
folders = sorted(d for d in os.listdir(checks) if os.path.isfile(os.path.join(checks, d, "run.sh")))
bad = []
for name in folders:
    path = os.path.join(checks, name, "README.md")
    if not os.path.isfile(path):
        bad.append(f"{name} (no README.md)")
        continue
    text = read(path)
    if not text.startswith(f"# `{name}`\n"):
        bad.append(f"{name} (README.md does not start with \"# `{name}`\")")
    if "\n**Checks:** " not in text:
        bad.append(f"{name} (no **Checks:** paragraph)")
    if "\n**Compiles:** " not in text:
        bad.append(f"{name} (no **Compiles:** paragraph)")
rule(not bad, f"each of the {len(folders)} check folders says what it checks in its own README.md",
     "; ".join(bad) + " (Tests/checks/README.md, \"Adding a check\")")

# 2. No table of the checks kept by hand in Tests/checks/README.md (it is printed by list.sh).
rows = [l for l in read(os.path.join(checks, "README.md")).split("\n") if re.match(r"^\| `[^`]+` \|", l)]
rule(not rows, "Tests/checks/README.md keeps no table of the checks (list.sh prints one)",
     f"{len(rows)} table rows, first: {rows[0][:80] if rows else ''}")

# 3. CI's mutants matrix is read from the folders, never listed by hand, and checked before it runs.
ci = read(os.path.join(root, ".github/workflows/ci.yml"))
static = [l.strip() for l in ci.split("\n") if re.match(r"^\s*check: \[", l)]
rule(not static, "ci.yml lists no checks by hand", static[0][:80] if static else "")
rule("check: ${{ fromJSON(needs.mutant-checks.outputs.checks) }}" in ci
     and "Tests/checks/mutant-checks.py --github-output" in ci,
     "ci.yml's mutants matrix comes from Tests/checks/mutant-checks.py, which checks it first",
     "the mutants job must take `check: ${{ fromJSON(needs.mutant-checks.outputs.checks) }}` from the "
     "mutant-checks job, whose step runs `python3 Tests/checks/mutant-checks.py --github-output`")

# 3b. A newer push cancels the older commit's run on a pull request, never on main; and no workflow that
#     signs, uploads or publishes ever cancels a run of its own (GitHub's `concurrency`, one a file).
def concurrency(text):
    """The `group` and `cancel-in-progress` of the workflow's own `concurrency`, or None twice."""
    m = re.search(r"^concurrency:\n((?:[ \t]+.*\n|[ \t]*#.*\n)+)", text, re.M)
    found = dict(re.findall(r"^  (group|cancel-in-progress): (.+?)\s*$", m.group(1), re.M)) if m else {}
    return found.get("group"), found.get("cancel-in-progress")

rule(concurrency(ci) == ("ci-${{ github.event_name }}-${{ github.event_name == 'push' && github.run_id || github.ref }}",
                         "${{ github.event_name != 'push' }}"),
     "ci.yml: a newer push cancels a pull request's older run, and never one of main",
     f"its concurrency is {concurrency(ci)}: a push (main) needs a group of its own, a pull request its ref's")
others = sorted(p for p in glob.glob(os.path.join(root, ".github/workflows/*.y*ml")) if os.path.basename(p) != "ci.yml")
cancelling = [f"{os.path.basename(p)}: {concurrency(read(p))}" for p in others
              if concurrency(read(p))[1] != "false" or read(p).count("cancel-in-progress:") != 1]
rule(others and not cancelling, f"the other {len(others)} workflows (they sign, upload or publish) never cancel a run",
     "; ".join(cancelling) + " (each needs its own `concurrency` with `cancel-in-progress: false`)")

# 4. The listing CI uses: every folder with a run.sh and a mutants.py, as JSON that reads back, and
#    the guard passing on it (an untracked mutants.py is only a warning here: CI never sees one).
spec = importlib.util.spec_from_file_location("mutant_checks", os.path.join(checks, "mutant-checks.py"))
mc = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mc)
listed = mc.listing()
walked = sorted(os.path.basename(os.path.dirname(p)) for p in glob.glob(os.path.join(checks, "*", "mutants.py"))
                if os.path.isfile(os.path.join(os.path.dirname(p), "run.sh")))
text = json.dumps(listed, separators=(",", ":"))
rule(listed == walked and json.loads(text) == walked and listed,
     f"mutant-checks.py lists the {len(walked)} folders with a mutants.py, as JSON that reads back",
     f"listed {len(listed)}, found {len(walked)}")
problems, _ = mc.verify(text)
untracked = subprocess.run(["git", "-C", root, "ls-files", "--others", "--exclude-standard", "--",
                            "Tests/checks/*/mutants.py"], capture_output=True, text=True).stdout.split()
untracked_names = {p.split("/")[2] for p in untracked if p.count("/") == 3}
real = [p for p in problems if not (p.startswith("not a folder with a mutants.py in git")
                                    and set(p.split(": ", 1)[1].split(", ")) <= untracked_names)]
for name in sorted(untracked_names):
    print(f"note Tests/checks/{name}/mutants.py is not in git yet: CI runs its mutants once it is committed")
rule(not real, "mutant-checks.py's guard passes on that list", "; ".join(real))

# 4b. A draft pull request is checked only when asked (2026-12-26, branch `ci-on-request`), shows that it was not
#     checked, and everything else is checked as before. draft.yml's token may write on a branch of this
#     repository, so it fetches and runs nothing of the pull request's; on a fork's it may not, so its jobs
#     skip those. No workflow asks for pull_request_target, which GitHub does not start here (2026-12-27).
def job(text, name):
    """One job of a workflow, its comment lines left out, each run of spaces one space."""
    m = re.search(rf"^  {name}:\n((?:(?:    .*)?\n)+)", re.sub(r"^ *#.*\n", "", text, flags=re.M), re.M)
    return re.sub(r"\s+", " ", m.group(1)) if m else ""

draft_path = os.path.join(root, ".github/workflows/draft.yml")
draft = read(draft_path) if os.path.isfile(draft_path) else ""
rule("    types: [opened, synchronize, reopened, ready_for_review]\n" in ci
     and all(" if: github.event_name != 'pull_request' || !github.event.pull_request.draft runs-on:" in job(ci, part) for part in ("mac", "checks", "ios"))
     and " if: always() && (github.event_name != 'pull_request' || !github.event.pull_request.draft) runs-on:" in job(ci, "build"),
     "ci.yml checks a pull request that is not a draft at every push, and a draft when it is marked ready",
     "its pull_request types, or the `if` of one of its jobs mac, checks, ios and build")
ignored = re.findall(r"^    paths-ignore: (.*)$", ci + draft, re.M)
rule(len(ignored) == 3 and len(set(ignored)) == 1, "ci.yml and draft.yml leave out the same files", str(ignored))
waits, asked = job(draft, "not-checked"), job(draft, "asked")
by_hand, answered = job(ci, "asked"), job(ci, "answered")
ours = "github.event.pull_request.head.repo.full_name == github.repository"
status = lambda text, state: f'-f state={state} -f context="Check asked for"' in text
said = lambda state, words: ('gh api --silent "repos/$REPO/statuses/$SHA" -f state=%s -f context="Check asked for" \\ '
                             '-f description="%s') % (state, words)
rule("types: [opened, synchronize, reopened, labeled, ready_for_review]" in draft
     and f"if: >- {ours} && github.event.pull_request.draft && contains(fromJSON('[\"opened\", \"synchronize\", \"reopened\"]'), github.event.action) runs-on:" in waits
     and '(.description | startswith("NOT CHECKED") | not))] | length' in waits
     and status(waits, "pending") and "NOT CHECKED" in waits and not status(waits, "success"),
     "a push to a draft leaves a status that waits, never a green tick alone", "draft.yml's not-checked job")
rule(f"if: >- {ours} && (github.event.action == 'ready_for_review' || (github.event.action == 'labeled' && "
     "github.event.label.name == 'run-checks' && github.event.pull_request.draft)) runs-on:" in asked and "actions/workflows/ci.yml/dispatches" in asked
     and "if: github.event.action == 'labeled' run: | " + said("pending", "Asked for: ") in asked
     and "if: github.event.action == 'ready_for_review' run: | " + said("success", "Asked for. ") in asked
     and asked.count("state=") == 2,
     "asking (ready, or the label run-checks, which starts ci.yml) ends that wait", "the asked job of draft.yml")
by_hand_only = "if: %sgithub.event_name == 'workflow_dispatch' && github.ref != 'refs/heads/main' runs-on:"
rule(by_hand_only % "" in by_hand and said("pending", "Asked for: ") in by_hand and by_hand.count("state=") == 1
     and "needs: [asked, mac, checks, ios, build] " + by_hand_only % "always() && " in answered
     and "RESULT: ${{ needs.build.result }}" in answered and 'case "$RESULT, $PARTS" in success,*) state=success; ' in answered
     and "failure,*failure*) state=failure; " in answered and "*) state=pending; " in answered
     and answered.count("state=success") == 1 and '-f state="$state" -f context="Check asked for"' in answered,
     "a check asked for by hand or by the label shows as passed only when it has passed",
     "ci.yml's jobs asked and answered (GitHub leaves such a run out of the pull request's own list)")
writes = [name for name in re.findall(r"^  ([\w-]+):\n    name:", ci, re.M) if ": write" in job(ci, name)]
rule(writes == ["asked", "answered"] and ci.count(": write") == 2
     and not re.search(r"\buses:|secrets\.|\bgit |contents:", by_hand + answered)
     and not any("${{" in text.split("run: |", 1)[-1] for text in (by_hand, answered)),
     "ci.yml's token may write only in its two jobs that fetch and run nothing of the branch's", str(writes))
runs = re.findall(r"^( +)run: \|\n((?:\1  .*\n|\n)+)", draft, re.M)
code = re.sub(r"^ *#.*\n", "", draft, flags=re.M)
rule(code.count("run: ") == len(runs) > 0 and not any("${{" in body for _, body in runs)
     and not re.search(r"\buses:|secrets|\bgit |gh pr checkout|contents:", code) and "\npermissions: {}\n" in code,
     "draft.yml fetches and runs nothing of a pull request's (its token may write)",
     "no `uses:`, no checkout, no `${{ }}` inside a script, no permission but its jobs'")
flows = sorted(glob.glob(os.path.join(root, ".github/workflows/*.y*ml")))
target = [os.path.basename(p) for p in flows if "pull_request_target" in re.sub(r"#.*", "", read(p))]
rule("\non:\n  pull_request:\n" in code and flows and not target,
     "draft.yml starts at a pull_request, and no workflow at a pull_request_target (GitHub starts none here)",
     ", ".join(target) or "draft.yml's `on:`")

# 5. The notes: CLAUDE.md keeps the pointer and no step entries; docs/steps holds them, well named.
claude = read(os.path.join(root, "CLAUDE.md"))
lines = claude.split("\n")
rule("## Steps" in lines, "CLAUDE.md has its \"Steps\" section (where the notes are, and how to add one)")
entry = re.compile(r"^\*\*[^*]*20\d\d-\d\d-\d\d")
entries = [l for l in lines if entry.match(l) or l == "## Current step" or l.startswith("## Milestone ")]
rule(not entries, "CLAUDE.md holds no step entry (each is docs/steps/<date>-<branch>.md)",
     f"{len(entries)} entry lines, first: {entries[0][:90] if entries else ''} "
     "(move it to its own file: python3 Scripts/migrate-notes.py --move-entries; a branch opened "
     "before 2026-11-12 runs python3 Scripts/migrate-notes.py once, right after merging main)")
steps = os.path.join(root, "docs/steps")
names = sorted(f for f in os.listdir(steps) if f.endswith(".md") and f != "README.md")
badnames = [f for f in names if not re.match(r"^\d{4}-\d{2}-\d{2}-[a-z0-9][a-z0-9.-]*\.md$", f)]
rule(names and not badnames, f"docs/steps' {len(names)} files are named <date>-<branch>.md",
     ", ".join(badnames))
empty = [f for f in names if not read(os.path.join(steps, f)).strip()]
rule(not empty, "no step file is empty", ", ".join(empty))

# 6. CLAUDE.md stays lean (Noah, 2026-11-18): every turn of every agent reads it whole, so it keeps
#    rules and pointers only, and what it knows of files, commands, test hooks and the wire lives in
#    the docs it points to (its Layout, Build and run and Compatibility floor moved there that day).
LEAN_LIMIT = 12_000
size = os.path.getsize(os.path.join(root, "CLAUDE.md"))
rule(size <= LEAN_LIMIT, f"CLAUDE.md stays lean: {size:,} bytes, at most {LEAN_LIMIT:,}",
     "every turn of every agent reads it, so it keeps rules and pointers only (Noah, 2026-11-18). "
     "Move the rest where it belongs: what a file, folder or type does to docs/LAYOUT.md; a command, "
     "test hook or harness argument to docs/BUILD-AND-RUN.md; a rule of the wire to "
     "docs/COMPATIBILITY.md; what a piece of work did to its step file (Scripts/steps.sh new)")

# 7. No property list in git names a key twice in one dict (2026-12-08, branch
#    `permissions-removable-volumes`): set B's merge left iOSClient/Info.plist and Info-Debug.plist
#    with UIFileSharingEnabled and LSSupportsOpeningDocumentsInPlace twice each. plutil and Xcode take
#    the last one without a word, so a later edit of the first changes nothing and nobody sees why.
#    Every dict on its own, at any depth (a key may well recur in two dicts of one array).
def doubled_keys(text):
    """Each key named twice in one dict of the XML property list `text`, "dict path: key"."""
    found = []

    def walk(node, where):
        if node.tag == "dict":
            seen = set()
            children = list(node)
            for i, child in enumerate(children):
                if child.tag != "key":
                    continue
                key = child.text or ""
                if key in seen:
                    found.append(f"{where or 'top'}: {key}")
                seen.add(key)
                if i + 1 < len(children):
                    walk(children[i + 1], f"{where}/{key}" if where else key)
        else:
            for n, child in enumerate(node):
                walk(child, f"{where}[{n}]" if node.tag == "array" else where)

    walk(ET.fromstring(text), "")
    return found


# The rule finds what it is for: a doubled key at the top, one in a nested dict, and none across
# two dicts of one array.
SAMPLE = ("<plist><dict><key>A</key><true/><key>B</key><array><dict><key>C</key><string/></dict>"
          "<dict><key>C</key><string/><key>D</key><dict><key>E</key><true/><key>E</key><false/></dict>"
          "</dict></array><key>A</key><false/></dict></plist>")
rule(doubled_keys(SAMPLE) == ["B[1]/D: E", "top: A"],
     "the doubled-key rule finds a doubled key at the top and in a nested dict, and none across two dicts",
     repr(doubled_keys(SAMPLE)))
lists = subprocess.run(["git", "-C", root, "ls-files", "--", "*.plist", "*.entitlements", "*.xcprivacy"],
                       capture_output=True, text=True).stdout.split()
doubled, unread = [], []
for rel in lists:
    with open(os.path.join(root, rel), "rb") as f:
        data = f.read()
    if data.startswith(b"bplist"):
        unread.append(f"{rel} (binary)")
        continue
    # Comments out first: plutil takes "--" inside one (ExportOptions-appstore.plist's "--upload"),
    # which XML does not.
    data = re.sub(rb"<!--.*?-->", b"", data, flags=re.S)
    try:
        doubled += [f"{rel} ({d})" for d in doubled_keys(data)]
    except ET.ParseError as e:
        unread.append(f"{rel} ({e})")
rule(lists and not doubled and not unread,
     f"none of the {len(lists)} property lists in git names a key twice in one dict",
     "; ".join(doubled + unread) + " (keep one of each: macOS and iOS take the last without a word)")

# 8. No Xcode project gives one number to two things (2026-12-25, branch `settings-swipe-back`). The app's
#    project is kept by hand, a new file four lines with two numbers of its own choosing. Two branches that
#    choose the same numbers for different files merge without a conflict, each line being its own, and
#    Xcode then builds one of the two files and not the other: settings-swipe-back and pad-trackpad both
#    took A7D1, A7D2, F7D1 and F7D2. A number is a thing's own where it is defined, at the objects' depth.
def doubled_numbers(text):
    """Each number an Xcode project `text` defines twice, "A7D1: this, that" (its last four letters)."""
    seen, found = {}, []
    for m in re.finditer(r"^\t\t([0-9A-F]{24})(?: /\* (.*?) \*/)? = \{", text, re.M):
        number, what = m.group(1), m.group(2) or "no name"
        if number in seen:
            found.append(f"{number[-4:]}: {seen[number]}, {what}")
        seen.setdefault(number, what)
    return found


# The rule finds what it is for: a number given to two files, and none in a number used where its file is listed.
PROJECT = ("\t\tAAAAAAAAAAAAAAAAAAAAA7D1 /* A.swift in Sources */ = {isa = PBXBuildFile; fileRef = AAAAAAAAAAAAAAAAAAAAF7D1 /* A.swift */; };\n"
           "\t\tAAAAAAAAAAAAAAAAAAAAA7D1 /* B.swift in Sources */ = {isa = PBXBuildFile; fileRef = AAAAAAAAAAAAAAAAAAAAF7D2 /* B.swift */; };\n"
           "\t\tAAAAAAAAAAAAAAAAAAAAF7D1 /* A.swift */ = {isa = PBXFileReference; path = A.swift; };\n"
           "\t\tAAAAAAAAAAAAAAAAAAAAF7D2 /* B.swift */ = {isa = PBXFileReference; path = B.swift; };\n"
           "\t\tAAAAAAAAAAAAAAAAAAAAE001 /* Sources */ = {\n\t\t\tfiles = (\n\t\t\t\tAAAAAAAAAAAAAAAAAAAAA7D1 /* A.swift in Sources */,\n\t\t\t);\n\t\t};\n"
           "\t\t\t\t\tAAAAAAAAAAAAAAAAAAAAE001 = {\n\t\t\t\t\t\tCreatedOnToolsVersion = 27.0;\n\t\t\t\t\t};\n")
rule(doubled_numbers(PROJECT) == ["A7D1: A.swift in Sources, B.swift in Sources"],
     "the doubled-number rule finds a number given to two files, and none where a number is only used",
     repr(doubled_numbers(PROJECT)))
projects = subprocess.run(["git", "-C", root, "ls-files", "--", "*.pbxproj"], capture_output=True, text=True).stdout.split()
twice = [f"{rel} ({d})" for rel in projects for d in doubled_numbers(read(os.path.join(root, rel)))]
rule(projects and not twice, f"none of the {len(projects)} Xcode projects in git gives one number to two things",
     "; ".join(twice) + " (give one of the two new numbers that no branch has: all four of its lines)")

print(f"repo-rules: {passed} of {passed + failed} rules hold")
sys.exit(1 if failed else 0)
