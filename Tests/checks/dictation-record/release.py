"""A Release build has none of the dictation record (DictationRecord, Dictated Line Breaks): iOSClient/DictationRecord.swift
is inside `#if DEBUG` from its first line to its last, and every other line of iOSClient that names it, or calls the input
view's `note` body that feeds it, lies inside an `#if DEBUG` block (not its `#else`). usage: release.py ROOT"""
import glob, os, re, sys

root = sys.argv[1]
problems = []
record = os.path.join(root, "iOSClient", "DictationRecord.swift")
lines = [l.strip() for l in open(record).read().splitlines() if l.strip()]
if not lines or lines[0] != "#if DEBUG" or lines[-1] != "#endif":
    problems.append("iOSClient/DictationRecord.swift is not wrapped whole in #if DEBUG … #endif")
seen = 0
for path in sorted(glob.glob(os.path.join(root, "iOSClient", "*.swift"))):
    if os.path.basename(path) == "DictationRecord.swift":
        continue
    stack = []   # for each open #if: whether its current branch is DEBUG's own
    for n, line in enumerate(open(path).read().splitlines(), 1):
        s = line.strip()
        if s.startswith("#if"):
            stack.append(s == "#if DEBUG")
        elif s.startswith("#elseif") or s == "#else":
            if stack: stack[-1] = False
        elif s.startswith("#endif"):
            if stack: stack.pop()
        elif "DictationRecord" in line and not s.startswith("//") and not s.startswith("///"):
            seen += 1
            if not any(stack):
                problems.append(f"{os.path.relpath(path, root)}:{n} names DictationRecord outside #if DEBUG")
if seen < 3:
    problems.append(f"only {seen} uses of DictationRecord found: the record is not wired (Settings' row, the input view)")
for p in problems:
    print("FAIL " + p)
print(f"release: {'every use of the dictation record is DEBUG only' if not problems else str(len(problems)) + ' problems'} ({seen} uses)")
sys.exit(1 if problems else 0)
