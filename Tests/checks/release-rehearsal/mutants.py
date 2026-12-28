"""Mutants of the release rehearsal's rules and script: each changes one of them in one place, in a copy, and check.py runs
against the copy, which must fail. usage: mutants.py ROOT [--parse: only that every pattern is found once and still compiles]"""
import os
import subprocess
import sys
import tempfile
HERE, ROOT = os.path.dirname(os.path.abspath(__file__)), sys.argv[1]
R, S = "Scripts/release-rehearsal/rehearse.py", "Scripts/release-rehearsal.sh"
OPTION = {R: "--rules", S: "--script"}
MUTANTS = [
    ("the version asked for not compared", R, "    elif wanted and mac != wanted:", "    elif False:"),
    ("the Mac's version not compared", R, "    if [mac] != device:", "    if len(device) != 1:"),
    ("different builds pass", R, "    if len(builds) != 1:", "    if len(builds) > 2:"),
    ("the card's version not read", R, '    if card and card.group(1) != ".".join(now.split(".")[:2]):', "    if False:"),
    ("an extension of any name", R, '        if not one.startswith(app + "."):', "        if False:"),
    ("Sill Camera's service not compared", R, "        if not any(service.startswith(g) for g in groups):", "        if not groups:"),
    ("the App Group not asked for", R, "        if extensions(tree) and GROUP not in", "        if False and GROUP not in"),
    ("get-task-allow passes", R, '        if "Debug" not in path and (', "        if False and ("),
    ("an unsandboxed camera passes", R, 'camera.get("com.apple.security.app-sandbox") is not True', 'camera.get("com.apple.security.app-sandbox") is None'),
    ("an export that uploads passes", R, '    if options.get("destination", "export") != "export":', "    if False:"),
    ("an empty sentence counts", R, 'not (said.get(key) or "").strip():', "key not in said:"),
    ("make-app.sh's sentences not read", R, '("Sill for Mac", "Packaging/Info.plist", later,', '("Sill for Mac", "Packaging/Info.plist", {},'),
    ("only languages with an entry looked at", R, "            if lacks:\n                found.append((WARNING, \"%s's %s has", "            if lacks == LANGUAGES:\n                found.append((WARNING, \"%s's %s has"),
    ("an old translation passes", R, "            elif source != english:", "            elif False:"),
    ("drafts not told", R, "        if max(drafts.values()):", "        if False:"),
    ("a new sentence counts as translated", R, "lacks[l] += '\"value\"' not in have", "lacks[l] += '\"state\"' not in have"),
    ("comments read as code", R, '    text = re.sub(r"/\\*.*?\\*/", " ", text, flags=re.S)\n', ""),
    ("DEBUG code read as a release's", R, '"DEBUG": False', '"DEBUG": True'),
    ("the Mac's code read as the device's", R, '"os(macOS)": not device', '"os(macOS)": True'),
    ("#else after a taken branch kept", R, "stack[-1] = [False if taken else (True if before is False else None), taken]", "stack[-1] = [True if before is False else None, taken]"),
    ("the files the widgets share not read", R, 'files(tree, folder + "/**/*.swift") + shared', 'files(tree, folder + "/**/*.swift")'),
    ("an undeclared API passes", R, "        for category in sorted(set(used) - set(declared)):", "        for category in []:"),
    ("file times not known", R, '    ("FileTimestamp",', '    ("UserDefaults",'),
    ("a manifest that collects passes", R, ' or manifest.get("NSPrivacyCollectedDataTypes"):', ":"),
    ("the page's comments read as words", R, 'r"<!--.*?-->|<[^>]+>"', 'r"<[^>]+?>|<!--|-->"'),
    ("the page behind Share Camera passes", R, 're.search(r"only to scan", page)', "False"),
    ("a limit off by one", R, "        if size > limit:", "        if size > limit + 1:"),
    ("the keywords counted in characters", R, '("Keywords", "### Keywords", 100, "bytes")', '("Keywords", "### Keywords", 100, "characters")'),
    ("the newest What's New whatever its version", R, "    return kept[-1][1], False", "    return kept[-1][1], True"),
    ("the last block of the notes taken", R, "        return kept[0][1], True", "        return kept[-1][1], True"),
    ("a version of iOS counts as Sill's", R, '("iOS", "iPadOS", "macOS", "TLS", "License", "Apache", "USB")', '("macOS",)'),
    ("old review notes pass", R, "            if old:", "            if False:"),
    ("an alpha channel passes", R, "data[25] in (4, 6)", "data[25] in (4,)"),
    ("only upright pictures counted", R, "if (min(w, h), max(w, h)) in accepted]", "if (w, h) in accepted]"),
    ("iPhone Duo never asked for", R, "        elif needed and today < needed:", "        elif needed:"),
    ("warnings first", R, 'for level, heading in [(BLOCKER, "BLOCKERS"), (WARNING, "WARNINGS"),', 'for level, heading in [(WARNING, "WARNINGS"), (BLOCKER, "BLOCKERS"),'),
    ("a blocker exits 0", R, "sys.exit(1 if any(f[1] == BLOCKER for f in findings) else 0)", "sys.exit(0)"),
    ("the notary's name passed on", S, "unset SILL_NOTARY_PROFILE SILL_RELEASE_REPO", "unset SILL_RELEASE_REPO"),
    ("GitHub's token passed on", S, " GH_TOKEN GITHUB_TOKEN", " GITHUB_TOKEN"),
    ("a real release in place of the rehearsal", S, "Scripts/release.sh --dry-run; then", "Scripts/release.sh; then"),
    ("the archive signed unasked", S, "Scripts/release-ios.sh --unsigned --build-number", "Scripts/release-ios.sh --build-number"),
    ("a failed check passes", S, '            note BLOCKER Checks "$check fails', '            note ok Checks "$check fails'),
    ("Gatekeeper's reason not read", S, "    if grep -q '^source=Unnotarized Developer ID'", "    if grep -q '^source='"),
    ("the built app left behind", S, '        rm -rf "$app" .build', "        rm -rf .build"),
    ("the ref's worktree left behind", S, ' worktree remove --force "$work/tree"', ' worktree list'),
    ("a changed checkout built", S, '    stop "--heavy builds a commit, and this checkout has changes"', "    :"),
    ("a failed build's log thrown away", S, "        keep_logs=1\n", ""),
]
caught = 0
parse = "--parse" in sys.argv
for name, path, old, new in MUTANTS:
    text = open(os.path.join(ROOT, path)).read()
    if text.count(old) != 1:
        print("STALE (pattern found %d times): %s" % (text.count(old), name)); continue
    with tempfile.TemporaryDirectory() as t:
        copy = os.path.join(t, os.path.basename(path)); open(copy, "w").write(text.replace(old, new))
        if parse:
            command = ["bash", "-n", copy] if path == S else [sys.executable, "-c", "import ast, sys; ast.parse(open(sys.argv[1]).read())", copy]
            good = subprocess.run(command).returncode == 0
            caught += good
            if not good: print("DOESN'T COMPILE: %s" % name)
            continue
        try:
            r = subprocess.run([sys.executable, os.path.join(HERE, "check.py"), ROOT, OPTION[path], copy], capture_output=True, text=True, timeout=60)
        except subprocess.TimeoutExpired:
            caught += 1; print("caught: %s (never ended)" % name); continue
    fails = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
    if r.returncode != 0 and fails: caught += 1; print("caught: %s (%s)" % (name, fails[0][:140]))
    else: print("MISSED: %s %s" % (name, r.stderr[-200:]))
print("%d of %d %s" % (caught, len(MUTANTS), "patterns found once, and compile" if parse else "mutants caught"))
sys.exit(0 if caught == len(MUTANTS) else 1)
