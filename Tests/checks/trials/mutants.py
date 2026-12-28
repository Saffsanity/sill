"""Mutants of Trials.swift (compiled with main.swift, through module.py and its limits), and of Scripts/trials.py and what
keeps Trials out of Release (read by rules.py, nothing compiled). Each must fail the check. usage: mutants.py ROOT"""
import os, subprocess, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
import module
ROOT = sys.argv[1]
F, PAGE, PY = "iOSClient/Trials.swift", "iOSClient/TrialsPage.swift", "Scripts/trials.py"
PROJECT, LIST, RELEASE, PANEL = "iOSClient/Sill.xcodeproj/project.pbxproj", "iOSClient/Trials.json", "Scripts/release-ios.sh", "iOSClient/HostSettingsPanel.swift"
SWIFT = [
    ("an empty list shows a page", F, "book.form == form, !book.trials.isEmpty,", "book.form == form,"),
    ("a later form read", F, "book.form == form, !book.trials.isEmpty,", "!book.trials.isEmpty,"),
    ("an id twice", F, "              Set(book.trials.map(\\.id)).count == book.trials.count else", "              true else"),
    ("the number before the words", F, "[t.about, t.draft.map { \"#\\($0)\" }]", "[t.draft.map { \"#\\($0)\" }, t.about]"),
    ("each trial a group of its own", F, "if let i = out.firstIndex(where: { $0.id == id }) {", "if let i = out.firstIndex(where: { $0.id == id && false }) {"),
    ("the next in the list's order, not the page's", F, "let shown = groups(trials).flatMap(\\.trials)", "let shown = trials"),
    ("always from the top", F, ".map { $0 + 1 } ?? 0", ".map { _ in 0 } ?? 0"),
    ("never round again", F, "(shown[from...] + shown[..<from])", "(shown[from...] + [])"),
    ("the same button keeps it", F, "was?.verdict == verdict ? nil : verdict", "verdict"),
    ("a verdict drops the note", F, "nil : verdict, was?.note ?? \"\", trial, now)", "nil : verdict, \"\", trial, now)"),
    ("a note drops the verdict", F, "put(was?.verdict, text, trial, now)", "put(nil, text, trial, now)"),
    ("the same note is a change", F, "            guard text != was?.note ?? \"\" else { return }\n", ""),
    ("an empty answer kept", F, "let new = verdict == nil && blank ? nil", "let new = false ? nil"),
    ("a change not counted", F, "            changes += 1\n", ""),
    ("kept counts all said since", F, "max(sent, min(count, changes))", "changes"),
    ("kept goes back", F, "max(sent, min(count, changes))", "min(count, changes)"),
    ("kept past what was said", F, "max(sent, min(count, changes))", "max(sent, count)"),
    ("a note counts as done", F, "answers.filter { $0.verdict != nil }.count }", "answers.count }"),
    ("a record of a later form", F, "record.form == form else", "true else"),
    ("times as numbers", F, "e.dateEncodingStrategy = .iso8601", "e.dateEncodingStrategy = .secondsSince1970"),
    ("a field renamed", F, ["        var saved: Date\n", "self.saved = saved", "from: results.saved)"], ["        var savedAt: Date\n", "self.savedAt = saved", "from: results.savedAt)"]),
    ("the total left out", F, "            total = record.total\n", "            total = record.answers.count + 1\n"),
    ("a file's name by the minute", F, "\"yyyy-MM-dd HH.mm.ss\"", "\"yyyy-MM-dd HH.mm\""),
    ("a slash in a file's name", F, "\" .,-_\".unicodeScalars", "\" .,-_/\".unicodeScalars"),
    ("a name of any length", F, ".prefix(40)", ".prefix(80)"),
    ("failures not said", F, "failed > 0 ? \", \\(failed) failed\" : \"\"", "\"\""),
    ("a Mac that takes none said to", F, "return sends ? \"Close", "return true ? \"Close"),
]
TEXT = [
    ("the page in Release", PAGE, "#if DEBUG\nimport Combine", "#if true\nimport Combine"),
    ("the model in Release", F, "#if DEBUG\nimport Foundation", "import Foundation\n#if DEBUG"),
    ("the row outside DEBUG", PANEL, "        #if DEBUG\n        TrialsRow()\n        #endif\n", "        TrialsRow()\n"),
    ("the row in the other branch", PANEL, "        #if DEBUG\n        TrialsRow()\n        #endif\n", "        #if DEBUG\n        #else\n        TrialsRow()\n        #endif\n"),
    ("the list built into Release", PROJECT, "\"Trials.swift TrialsPage.swift Trials.json\"", "\"Trials.swift TrialsPage.swift\""),
    ("Release leaves nothing out", PROJECT, "\t\t\t\tEXCLUDED_SOURCE_FILE_NAMES = \"Trials.swift TrialsPage.swift Trials.json\";\n", ""),
    ("the list not in the app at all", PROJECT, "\t\t\t\tA1000001000000000000B7B3 /* Trials.json in Resources */,\n", ""),
    ("a real list in the repository", LIST, "\"commit\": \"\"", "\"commit\": \"f0924a0d6c\""),
    ("release-ios.sh passes the list", RELEASE, "[ ! -e \"$app/Trials.json\" ] || fail", "true || fail"),
    ("release-ios.sh looks for other words", RELEASE, "grep -a -q -F \"Nobody wrote down", "grep -a -q -F \"Nobody has written"),
    ("Wrong: not read", PY, "(?:(?:a )?failure|wrong|it failed if", "(?:(?:a )?failure|it failed if"),
    ("wrong in the middle of a sentence", PY, " and m.group(0)[0].isupper():", ":"),
    ("a time left in the title", PY, "            time, title = time or m.group(1), (title[:m.start()] + title[m.end():]).strip()\n", "            time = time or m.group(1)\n"),
    ("steps of any heading", PY, "if (whole or HEADING.search(heading))", "if (True)"),
    ("steps in a code block", PY, "    text = re.sub(r\"^```.*?^```\\s*$\", \"\", text, flags=re.S | re.M)\n", ""),
    ("bold headings not seen", PY, "\"#### \", text)", "\"\", text)"),
    ("IPhone", PY, "return text if re.match(r\"[a-z]+[A-Z]\", text) else ", "return "),
    ("a new head keeps the id", PY, "json.dumps([head, about,", "json.dumps([about,"),
    ("See not read", PY, "(Do|See|Wrong|For)", "(Do|Wrong|For)"),
    ("the oldest file counts", PY, "key=lambda r: r[\"saved\"], reverse=True)", "key=lambda r: r[\"saved\"])"),
    ("one device hides another", PY, "k = (r[\"tree\"][\"commit\"], r[\"device\"])", "k = r[\"tree\"][\"commit\"]"),
    ("a later form of answers read", PY, "r.get(\"form\") == FORM and ", ""),
    ("failures last", PY, "[(\"fail\", \"FAIL\"), (None, \"note\"), (\"skip\", \"skip\"), (\"pass\", \"pass\")]", "[(None, \"note\"), (\"skip\", \"skip\"), (\"pass\", \"pass\"), (\"fail\", \"FAIL\")]"),
]


def text_mutants():
    caught = 0
    with tempfile.TemporaryDirectory() as t:
        for name, rel, old, new in TEXT:
            src = open(os.path.join(ROOT, rel), encoding="utf-8").read()
            if src.count(old) != 1:
                print(f"NOT APPLIED {name}: pattern found {src.count(old)} times", flush=True)
                continue
            p = os.path.join(t, os.path.basename(rel))
            open(p, "w", encoding="utf-8").write(src.replace(old, new))
            try:
                r = subprocess.run([sys.executable, os.path.join(HERE, "rules.py"), ROOT], capture_output=True, text=True, timeout=60,
                                   env=dict(os.environ, SILL_TRIALS_OVERRIDE=f"{rel}={p}"))
                code, failed = r.returncode, [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
            except subprocess.TimeoutExpired:
                code, failed = -9, []
            caught += code != 0
            print(f"{'caught' if code else 'MISSED'} {name}: {failed[0][:120] if failed else f'exit {code}'}", flush=True)
    return caught


# --text: only those that compile nothing.
swift = "--text" in sys.argv or module.mutate("trials", SWIFT, ROOT)
n = text_mutants()
total = len(TEXT) + (0 if "--text" in sys.argv else len(SWIFT))
print(f"{n + (len(SWIFT) if swift and '--text' not in sys.argv else 0)} of {total} mutants caught" + ("" if swift else " (and those above)"))
sys.exit(0 if swift and n == len(TEXT) else 1)
