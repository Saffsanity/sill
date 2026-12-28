"""Scripts/maclog.py with a log made here, then both readers' --selftest. usage: check.py SCRIPTS (the folder, or a mutant's copy)"""
import argparse
import contextlib
import io
import json
import os
import shlex
import subprocess
import sys
import tempfile

scripts = os.path.abspath(sys.argv[1])
sys.path.insert(0, scripts)
import maclog  # noqa: E402

at = maclog.datetime(2026, 1, 2, 3, 0, 0)
stamp = lambda seconds: (at + maclog.timedelta(seconds=seconds)).strftime("%Y-%m-%d %H:%M:%S.%f")
line = lambda seconds, text: json.dumps({"timestamp": stamp(seconds) + "-0500", "eventMessage": text, "processImagePath": "/usr/libexec/replayd",
                                         "senderImagePath": "/x/SkyLight", "userID": 501, "processID": 9, "threadID": 3, "category": "default"}) + "\n"


class Log:
    """`log show`'s stand-in: more than was asked for, a line that is none, a count at the end."""
    stdout = [line(-1, "too early"), line(1, "one"), "Timestamp\n", line(3, "three"), line(99, "too late"), '{"count": 4}\n']
    def wait(self): return 0


def arguments(*words):
    p = argparse.ArgumentParser(); maclog.add_arguments(p)
    return p.parse_args(words)


asked = []
maclog.show = lambda predicate, begin, end: asked.append((predicate, begin, end)) or Log()
wanted = lambda text: "drop" not in text
with tempfile.TemporaryDirectory() as folder:
    mine, kept = os.path.join(folder, "Sill.log"), os.path.join(folder, "kept")
    with open(mine, "w", encoding="utf-8") as f:
        f.write(f"{stamp(2)[:-3]} two\n  and its second line\n{stamp(2.5)[:-3]} drop this\n{stamp(50)[:-3]} later\n")
    time = ("--start", "2026-01-02 03:00", "--end", "2026-01-02 03:00:10", "--sill", mine)
    first = maclog.gather(arguments(*time, "--save", kept), "p", wanted)
    again = maclog.gather(arguments("--from", kept), "p", wanted)
    part = maclog.gather(arguments("--from", kept, "--start", "2026-01-02 03:00:02.5", "--end", "2026-01-02 03:00:09"), "p", wanted)
    fewer = maclog.gather(arguments("--from", kept), "p", lambda text: False)
    try: maclog.gather(arguments(*time, "--save", kept), "p", wanted); over = True
    except FileExistsError: over = False
texts = lambda entries: [e.text for e in entries]
now = maclog.datetime(2026, 1, 2, 12, 0, 0)
begin, end = maclog.span(arguments("--last", "2h"), now)


def refused(call):
    try: call()
    except SystemExit: return True
    return False


def printed(*words):
    text = io.StringIO()
    with contextlib.redirect_stdout(text):
        done = refused(lambda: maclog.gather(arguments("--command", *words), 'process == "a b" AND x == "it\'s"', wanted))
    return done and shlex.split(text.getvalue())


failed = maclog.checked("maclog.py", [
    (texts(first) == ["one", "two", "three"], f"both logs' lines of the time asked for, in order: {texts(first)}"),
    ([e.process for e in first] == ["replayd", "", "replayd"], "whose each line is"),
    ((first[0].sender, first[0].uid, first[0].pid, first[0].thread) == ("SkyLight", 501, 9, 3), "who wrote it"),
    (texts(again) == texts(first) and [e.at for e in again] == [e.at for e in first], "a kept file reads the same"),
    (texts(part) == ["three"], "a part of a kept file"),
    (texts(fewer) == ["one", "three"], "a kept file's lines of Sill's go through the reader's own choice"),
    (not over, "a kept file is never written over"),
    (asked[0][1:] == (at, at + maclog.timedelta(seconds=10)) and len(asked) == 1, "macOS's log asked for the time, and not with --from or over a kept file"),
    (printed()[1:4] == ["show", "--last", "15m"] and printed()[8:10] == ["--predicate", 'process == "a b" AND x == "it\'s"'], "the command for another Mac"),
    (printed(*time)[2:6] == ["--start", "2026-01-02 03:00:00", "--end", "2026-01-02 03:00:10"], "the command with a time"),
    ((end - begin).total_seconds() == 7200 and end == now, "--last"),
    (refused(lambda: maclog.span(arguments("--last", "soon"))) and refused(lambda: maclog.moment("yesterday")), "a time that is none"),
    ([maclog.length(s) for s in (0.0071, 1.62, 58.6, 372.5)] == ["7 ms", "1.6 s", "58.6 s", "6 min 12 s"], "how long, in words"),
    (maclog.middle([3, 1, 2]) == 2 and maclog.middle([]) is None, "the middle one"),
])
for reader in ("capture-check", "keyboard-check"):
    r = subprocess.run([sys.executable, "-I", os.path.join(scripts, reader, "macos.py"), "--selftest"], capture_output=True, text=True)
    print((r.stdout + r.stderr[-600:]).rstrip())
    if r.returncode: failed = 1; print(f"FAIL {reader}/macos.py --selftest: exit {r.returncode}")
sys.exit(failed)
