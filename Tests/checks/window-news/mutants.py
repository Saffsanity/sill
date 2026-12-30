"""Mutants of WindowNews.swift (Sources/SillHost) and of its use in WindowCatalog.swift and StreamCoordinator.swift, which the
check reads as text: each changes one of them in one place and must make the check (main.swift) fail. A mutant that does not
compile is not counted as caught. usage: mutants.py [R1 C2 …]   (only those, by their first word)"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "window-news")
os.makedirs(OUT, exist_ok=True)
FILES = {k: os.path.join(ROOT, "Sources/SillHost", f) for k, f in
         (("rule", "WindowNews.swift"), ("catalog", "WindowCatalog.swift"), ("host", "StreamCoordinator.swift"))}
MUTANTS = [
    ("R1 never watched, as before", "rule", "until = max(until, now + seconds)", "_ = seconds"),
    ("R2 watched for good", "rule", "{ now < until }", "{ until > 0 }"),
    ("R3 a click cuts an opened app's time short", "rule", "until = max(until, now + seconds)", "until = now + seconds"),
    ("R4 looked at on the move", "rule", "!held, seen == last, seen != looked", "!held, seen != looked"),
    ("R5 a look at every reading", "rule", "seen == last, seen != looked", "seen == last"),
    ("R6 under a held button", "rule", "let looked, !held, seen", "let looked, seen"),
    ("R7 again and again for one that is gone", "rule", "        return looked.contains { $0.id == watched }\n", "        _ = watched\n        return true\n"),
    ("R8 no look for the Desktop", "rule", "guard let watched else { return true }", "guard let watched else { return false }"),
    ("R9 the last reading forgotten", "rule", "        defer { last = seen }\n", ""),
    ("R10 every tenth of a second", "rule", "static let every = 0.25", "static let every = 0.1"),
    ("R11 a use in the middle wakes it each time", "rule", "let began = !watches(now: now)", "let began = true"),
    ("C1 nothing to go by", "catalog", "            news.looks(await Self.onScreenNow())\n", ""),
    ("C2 four times a second at rest too", "catalog", "watches ? min(left, .seconds(WindowNews.every)) : left", "min(left, .seconds(WindowNews.every))"),
    ("C3 out of full screen too", "catalog", "watching: !soon)", "watching: true)"),
    ("C4 read on the main thread", "catalog", "            newsQueue.async {\n", "            DispatchQueue.main.async {\n"),
    ("C5 a pass owed waits", "catalog", "        while !Task.isCancelled, !passOwed {\n            let left", "        while !Task.isCancelled {\n            let left"),
    ("C6 clicks say nothing", "host", "            if Self.changesWindows(event) { catalog.expectsNews() }     // before it lands: what it changes comes after\n", ""),
    ("C7 every move of the pointer does", "host", "case .text, .pointerMove, .scroll, .keyUp: return false\n        }\n    }\n\n    /// Whether someone", "case .text, .pointerMove, .scroll, .keyUp: return true\n        }\n    }\n\n    /// Whether someone"),
    ("C8 an app opened says nothing", "host", "            catalog.expectsNews(for: WindowNews.afterLaunch)\n", ""),
]
if sys.argv[1:]: MUTANTS = [m for m in MUTANTS if m[0].split()[0] in sys.argv[1:]]
caught = 0
for name, key, old, new in MUTANTS:
    n = open(FILES[key]).read().count(old)
    if n != 1:
        print(f"{name}: NOT APPLIED (pattern found {n} times)"); continue
    copies = {}
    for k, path in FILES.items():
        text = open(path).read()
        copies[k] = os.path.join(OUT, f"mutant-{k}.swift")
        open(copies[k], "w").write(text.replace(old, new) if k == key else text)
    b = subprocess.run(["swiftc", "-O", copies["rule"], os.path.join(SP, "main.swift"), "-o", os.path.join(OUT, "mutant")], capture_output=True, text=True)
    if b.returncode != 0:
        print(f"{name}: DOES NOT COMPILE\n{b.stderr[:600]}"); continue
    try:
        r = subprocess.run([os.path.join(OUT, "mutant"), copies["catalog"], copies["host"]], capture_output=True, text=True, timeout=60)
        code, failed = r.returncode, [l[5:] for l in r.stdout.splitlines() if l.startswith("FAIL")]
    except subprocess.TimeoutExpired:
        code, failed = -9, ["(never ended)"]
    ok = code != 0
    caught += ok
    print(f"{'caught' if ok else 'MISSED'} {name}: {len(failed)} failing, e.g. {[f[:110] for f in failed[:2]]}")
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
