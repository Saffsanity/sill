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
