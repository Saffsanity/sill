"""Mutants of DictationRecord.swift (iOSClient) and of the DEBUG walls around its uses: each must make the check
fail. The first are compiled with the check as one module (../module.py); the last change a copy of iOSClient that
release.py then reads. usage: mutants.py ROOT"""
import os, shutil, subprocess, sys, tempfile
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import module

R = "iOSClient/DictationRecord.swift"
M = [
    ("the text itself kept in the line", R, '        var parts = [e.ms.map { "+\\($0)ms" } ?? "start", e.call + (e.repeats > 1 ? " ×\\(e.repeats)" : "")]',
     '        var parts = [e.ms.map { "+\\($0)ms" } ?? "start", e.call + (e.mode == "en-US" && e.count > 0 ? " Q你👋Ж" : "")]'),
    ("characters by scalar", R, "return (text.count, breaks, text.count == 1 && breaks == 1)",
     "return (text.unicodeScalars.count, breaks, text.count == 1 && breaks == 1)"),
    ("\\r\\n not a break", R, 'let breaks = text.filter { $0 == "\\n" || $0 == "\\r" || $0 == "\\r\\n" }.count',
     'let breaks = text.filter { $0 == "\\n" || $0 == "\\r" }.count'),
    ("no cap", R, "        if entries.count > capacity { entries.removeFirst(entries.count - capacity) }\n", ""),
    ("the newest dropped at the cap", R, "entries.removeFirst(entries.count - capacity)", "entries.removeLast(entries.count - capacity)"),
    ("reads never folded", R, "        if text == nil, let last = entries.last, last.call == call, last.range == range, last.count == 0 {",
     "        if false, let last = entries.last, last.call == call {"),
    ("text folded too", R, "        if text == nil, let last = entries.last, last.call == call, last.range == range, last.count == 0 {",
     "        if let last = entries.last, last.call == call, last.range == range {"),
    ("the time never kept", R, "        lastAt = now\n", ""),
    ("clear keeps the time", R, "        entries = []\n        lastAt = nil\n", "        entries = []\n"),
    ("a line sent again not seen after the one between", R, "$0.hash == said.suffix($0.count).hashValue", "$0.hash == said[...].hashValue"),
    ("a line sent again never seen", R, "again = before.count", "_ = before.count"),
    ("short lines too", R, "static let shortestLine = 6", "static let shortestLine = 1"),
    ("backspaces not counted", R, "        line.removeLast(min(max(erased, 0), line.count))\n", ""),
    ("lines kept for good", R, "        ended.removeAll { now - $0.at > againWithin }\n", ""),
    ("capitals make another line", R, "Array(line.lowercased().filter", "Array(line.filter"),
    ("clear keeps the lines", R, "        line = \"\"\n        ended = []\n", ""),
]
ok = module.mutate("dictation-record", M, sys.argv[1])

root = sys.argv[1]
WALLS = [
    ("Settings' row outside DEBUG", "iOSClient/HostSettingsPanel.swift",
     "        #if DEBUG\n        // DEBUG ONLY (DictationRecord)", "        // DEBUG ONLY (DictationRecord)"),
    ("the input view's note outside DEBUG", "iOSClient/InputOverlay.swift",
     "        #if DEBUG\n        guard SoftNewlines.isEnabled() else { return }\n        DictationRecord.note(",
     "        guard SoftNewlines.isEnabled() else { return }\n        DictationRecord.note("),
    ("the file not wrapped", R, "#if DEBUG\nimport Foundation\n", "import Foundation\n"),
]
caught = 0
for name, rel, old, new in WALLS:
    with tempfile.TemporaryDirectory() as t:
        shutil.copytree(os.path.join(root, "iOSClient"), os.path.join(t, "iOSClient"),
                        ignore=shutil.ignore_patterns("*.xcodeproj", "*.xcassets", "*.lproj"))
        path = os.path.join(t, rel)
        src = open(path).read()
        if src.count(old) != 1:
            print(f"NOT APPLIED {name}: pattern found {src.count(old)} times", flush=True)
            continue
        open(path, "w").write(src.replace(old, new))
        r = subprocess.run([sys.executable, os.path.join(os.path.dirname(os.path.abspath(__file__)), "release.py"), t],
                           capture_output=True, text=True)
        hit = r.returncode != 0
        caught += hit
        print(f"{'caught' if hit else 'MISSED'} {name}", flush=True)
print(f"{caught} of {len(WALLS)} release mutants caught")
sys.exit(0 if ok and caught == len(WALLS) else 1)
