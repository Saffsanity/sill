"""Where Sill for Mac asks for the pointer it shows (NSCursor.currentSystem, a question to the window server that can take
hundreds of milliseconds): never on the main queue, where every device's input is handled.
usage: scan.py ROOT [REL=FILE ...]   (FILE stands for REL: the mutants)"""
import glob, os, re, sys
root, over = sys.argv[1], dict(a.split("=", 1) for a in sys.argv[2:])
rels = sorted(os.path.relpath(p, root) for d in ("SillHost", "SillMenuBar", "SillHostCLI") for p in glob.glob(os.path.join(root, "Sources", d, "*.swift")))
code = {r: "\n".join(line.split("//")[0] for line in open(over.get(r, os.path.join(root, r)), encoding="utf-8").read().split("\n")) for r in rels}
WATCHER, READER = "Sources/SillHost/CursorShapeWatcher.swift", "Sources/SillHost/TextFocusReader.swift"
wrong = 0
def check(right, what):
    global wrong
    wrong += not right
    print(("ok   " if right else "FAIL ") + what)

def bodies(rel, start):
    """The functions of `rel` whose first line matches `start`, each to the brace that closes it at the same indent."""
    return [m[0] for m in re.finditer(r"^( *)" + start + r".*?^\1}$", code[rel], re.S | re.M)]

asked = [(r, n) for r in rels if (n := code[r].count("currentSystem"))]
inside = [b for name in ("readShape", "showsTextCursor") for b in bodies(WATCHER, r"(?:private )?nonisolated static func " + name + r"\(")]
check(asked == [(WATCHER, 2)] and len(inside) == 2 and all(b.count("currentSystem") == 1 for b in inside),
      f"asked for in two places, neither of them the main actor's: {asked}")
used = [(r, l.strip()) for r in rels for l in code[r].split("\n") if "readShape(" in l and "func readShape" not in l]
check(len(used) == 1 and used[0][1].startswith("init(read:"), f"the watcher's read is the one it runs on its queue: {used}")
polls = bodies(WATCHER, r"private func poll\(")
check(len(polls) == 1 and polls[0].count("read(lastHash)") == 1 and -1 < polls[0].find("queue.async { [weak self, read,") < polls[0].find("read(lastHash)"), "and nowhere else")
order = [polls[0].find(s) for s in ("guard !reading else { return Stats.shared.bump(\"cursor.waits\") }", "pace.reads(", "reading = true")] if polls else [-1]
check(-1 not in order and order == sorted(order), "a look skipped for a slow read is counted, and the pace (CursorPace) does not take it for a read")
rests = polls[0].find("let rests = pace.rests(") if polls else -1
used = bodies(WATCHER, r"func used\(")
check(-1 < rests < order[1] and "if rests != resting { look(resting: rests) }" in polls[0] and len(used) == 1 and "if resting { look(resting: false, from: .now()) }" in used[0],
      "the timer rests once the pace does, and a use wakes it at once")
check(code["Sources/SillHost/StreamCoordinator.swift"].count("pointer.onSetsOff = { [weak self] in Task { @MainActor in self?.cursorShapes.used() } }") == 1, "the Mac's own mouse wakes it too")
used = [(r, l.strip()) for r in rels for l in code[r].split("\n") if "showsTextCursor()" in l and "func showsTextCursor" not in l]
looks = bodies(READER, r"func look\(")
check(len(used) == 1 and used[0][0] == READER and len(looks) == 1 and -1 < looks[0].find("dispatchPrecondition(condition: .onQueue(queue))") < looks[0].find("showsTextCursor()"),
      f"whether it is the text cursor is asked in a look for a click, on the reader's queue: {used}")
sys.exit(1 if wrong else 0)
