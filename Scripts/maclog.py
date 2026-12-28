"""What the readers of macOS's own log share (Scripts/capture-check/macos.py, Scripts/keyboard-check/macos.py): the time asked for,
`log show`, Sill's own log beside it, and one file that keeps both. Nothing is changed on the Mac, nothing is sent, no permission
is asked. Python 3.9."""
import glob
import json
import os
import re
import shlex
import subprocess
from datetime import datetime, timedelta

SILL_LOGS = os.path.expanduser("~/Library/Logs/Sill")
STAMP = re.compile(r"^(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d\.\d{3}) (.*)$")
UNITS = {"s": 1, "m": 60, "h": 3600, "d": 86400}


class Entry:
    """One line of either log. `process` is "" for a line of Sill's own log."""
    __slots__ = ("at", "process", "sender", "category", "uid", "pid", "thread", "text")

    def __init__(self, at, text, process="", sender="", category="", uid=None, pid=None, thread=None):
        self.at, self.text, self.process, self.sender, self.category = at, text, process, sender, category
        self.uid, self.pid, self.thread = uid, pid, thread


def moment(text):
    """A time as a person types it: "2026-12-25 02:46:30", with or without seconds and their fraction."""
    for form in ("%Y-%m-%d %H:%M:%S.%f", "%Y-%m-%d %H:%M:%S", "%Y-%m-%d %H:%M", "%Y-%m-%d"):
        try: return datetime.strptime(text, form)
        except ValueError: pass
    raise SystemExit("not a time: " + text + ' (write "2026-12-25 02:46:30")')


def add_arguments(parser):
    parser.add_argument("--last", default="15m", help="the last 15m (the default), 2h, 3d")
    parser.add_argument("--start", help='"2026-12-25 02:46:00"')
    parser.add_argument("--end")
    parser.add_argument("--sill", action="append", metavar="FILE", help="Sill's log, if not ~/Library/Logs/Sill's (may be given twice)")
    parser.add_argument("--save", metavar="FILE", help="keep the lines read, macOS's and Sill's, in a new file")
    parser.add_argument("--from", dest="kept", metavar="FILE", help="read a file --save made, not this Mac's logs")
    parser.add_argument("--command", action="store_true", help="only print the log(1) command that keeps these lines on another Mac, for --from")
    parser.add_argument("--uid", type=int, help="the account whose lines count (this one)")
    parser.add_argument("--selftest", action="store_true", help="the reader against a log made here (Tests/checks/mac-log)")


def span(arguments, now=None):
    """The time asked for, as (from, to)."""
    now = now or datetime.now()
    if arguments.start:
        return moment(arguments.start), moment(arguments.end) if arguments.end else now
    found = re.match(r"^(\d+)([smhd])$", arguments.last)
    if not found: raise SystemExit("--last takes 15m, 2h or 3d")
    return now - timedelta(seconds=int(found[1]) * UNITS[found[2]]), now


def mac_entry(line):
    """One line of `log show --style ndjson`, or None."""
    try: raw = json.loads(line)
    except ValueError: return None
    if not isinstance(raw, dict) or not raw.get("eventMessage") or not raw.get("timestamp"): return None
    name = lambda key: (raw.get(key) or "").rsplit("/", 1)[-1]
    try: at = datetime.strptime(raw["timestamp"][:26], "%Y-%m-%d %H:%M:%S.%f")
    except ValueError: return None
    return Entry(at, raw["eventMessage"], name("processImagePath"), name("senderImagePath"), raw.get("category") or "",
                 raw.get("userID"), raw.get("processID"), raw.get("threadID"))


def sill_entry(line):
    """One line of Sill.log, or None (a line of several goes on without a time: only its first counts)."""
    found = STAMP.match(line.rstrip("\n"))
    return Entry(datetime.strptime(found[1], "%Y-%m-%d %H:%M:%S.%f"), found[2]) if found else None


def command(predicate, words):
    """The command that keeps macOS's lines on a Mac without this repository, to paste into its Terminal."""
    return f"/usr/bin/log show {words} --info --debug --style ndjson --predicate {shlex.quote(predicate)} > ~/Desktop/mac-log.ndjson"


def show(predicate, begin, end):
    """macOS's lines. log(1) takes whole seconds, so it is asked for a little more than is wanted."""
    clock = "%Y-%m-%d %H:%M:%S"
    return subprocess.Popen(["/usr/bin/log", "show", "--start", begin.strftime(clock), "--end", (end + timedelta(seconds=1)).strftime(clock),
                             "--info", "--debug", "--style", "ndjson", "--predicate", predicate],
                            stdout=subprocess.PIPE, text=True, encoding="utf-8", errors="replace")


def gather(arguments, predicate, wanted):
    """Both logs' lines of the time asked for, in order of time. `wanted`: which of Sill's own lines the reader looks at."""
    if arguments.command:
        begin, end = span(arguments)
        clock = "%Y-%m-%d %H:%M:%S"
        print(command(predicate, f'--start "{begin.strftime(clock)}" --end "{end.strftime(clock)}"' if arguments.start else f"--last {arguments.last}"))
        raise SystemExit(0)
    if arguments.kept:
        begin, end = (span(arguments) if arguments.start else (datetime.min, datetime.max))
        with open(arguments.kept, encoding="utf-8", errors="replace") as file: lines = file.read().split("\n")
        entries = [sill_entry(line[6:]) if line.startswith("sill: ") else mac_entry(line) for line in lines]
        entries = [e for e in entries if e is None or e.process or wanted(e.text)]
    else:
        begin, end = span(arguments)
        keep = open(arguments.save, "x", encoding="utf-8") if arguments.save else None
        entries, log = [], show(predicate, begin, end)
        for line in log.stdout:
            entry = mac_entry(line)
            if entry is None or not begin <= entry.at <= end: continue
            entries.append(entry)
            if keep: keep.write(line if line.endswith("\n") else line + "\n")
        if log.wait() != 0: raise SystemExit("log show failed")
        for path in arguments.sill or sorted(glob.glob(os.path.join(SILL_LOGS, "Sill*.log"))):
            with open(path, encoding="utf-8", errors="replace") as file:
                for line in file:
                    entry = sill_entry(line)
                    if entry is None or not begin <= entry.at <= end or not wanted(entry.text): continue
                    entries.append(entry)
                    if keep: keep.write("sill: " + line)
        if keep: keep.close()
    return ordered([e for e in entries if e is not None and begin <= e.at <= end])


def ordered(entries):
    return sorted(entries, key=lambda entry: entry.at)


def say(at, day=True):
    return at.strftime("%m-%d %H:%M:%S.%f" if day else "%H:%M:%S.%f")[:-3]


def length(seconds):
    """How long, as a person reads it: 7 ms, 1.6 s, 58.6 s, 6 min 12 s."""
    if seconds < 1: return f"{seconds * 1000:.0f} ms"
    if seconds < 120: return f"{seconds:.1f} s"
    return f"{int(seconds // 60)} min {seconds % 60:.0f} s"


def middle(values):
    values = sorted(values)
    return values[len(values) // 2] if values else None


def checked(name, checks):
    """A selftest's end: each (true or not, what it is)."""
    for right, what in checks:
        if not right: print(f"FAIL {name}: {what}")
    wrong = sum(not right for right, _ in checks)
    if not wrong: print(f"ok   {name}: {len(checks)} checks")
    return 1 if wrong else 0
