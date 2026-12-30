#!/usr/bin/env python3
"""What the streams in a Sill.log really ran at: for each picture size and rate asked, the seconds in full motion (the capture
had a new picture at every tick but two), and in them the frames a second captured, encoded and dropped for the encoder, with
the time a frame took in the encoder, waited for it (enc.ms and enc.wait) and was behind the Mac's own screen as it left (enc.age,
from the refresh it is for; the log has no enc.wait, and an age below 0 as 0, from a Sill before 2026-12-30). It reads the log
only.

usage: rates.py [--since 'YYYY-MM-DD HH:MM[:SS]'] [--until …] [--least N] [LOG …]    (default ~/Library/Logs/Sill/Sill.log)
  --least N   leave out a size with fewer than N such seconds (default 5)

A second's figures are read as "captured 118 of 120": the median over those seconds, with the lowest and highest tenth.
"idle" allows two ticks without a change: a page that scrolls by itself, a video as wide as the screen or a window dragged
in circles gives such seconds; typing does not."""
import os, re, sys

args, logs, opt = sys.argv[1:], [], {"--since": "", "--until": "~", "--least": "5"}
while args:
    a = args.pop(0)
    if a in opt: opt[a] = args.pop(0)
    elif a in ("-h", "--help"): print(__doc__); sys.exit(0)
    else: logs.append(a)
logs = logs or [os.path.expanduser("~/Library/Logs/Sill/Sill.log")]
START = re.compile(r"Capture started: (\d+×\d+) @(\d+) fps")
SECOND = re.compile(r"\[1s\] (.*) · \d+ client")
seconds, rows, seg, skip = {}, {}, None, 0
for path in logs:
    for line in open(path, errors="replace"):
        when = line[:23]
        m = START.search(line)
        if m: seg, skip = (m.group(1), int(m.group(2))), 1; continue
        m = SECOND.search(line)
        if not m or seg is None: continue
        if skip: skip = 0; continue                     # the second the stream started in
        if not opt["--since"] <= when <= opt["--until"]: continue
        n = {k: int(v) for k, v in re.findall(r"(\S+) (\d+)(?= |$)", m.group(1))}
        t = {k: (float(a), float(b)) for k, a, b in re.findall(r"(\S+) (-?[\d.]+)/(-?[\d.]+)", m.group(1))}
        seconds[seg] = seconds.get(seg, 0) + 1
        captured = n.get("cap.complete", 0)
        if n.get("cap.idle", 0) <= 2 and captured >= 0.5 * seg[1]:
            rows.setdefault(seg, []).append((captured, n.get("enc.out", 0), n.get("enc.mailboxDrop", 0), t.get("enc.ms"), t.get("enc.wait"), t.get("enc.age")))


def at(values, p): v = sorted(values); return v[min(len(v) - 1, int(p * len(v)))]


print("%-11s %5s %8s %8s  %-22s %-14s %7s  %-16s %-16s %s" % ("picture", "asked", "seconds", "motion", "captured (10/50/90%)", "encoded", "dropped", "encoder ms", "waited ms", "after the refresh ms"))
for seg in sorted(rows, key=lambda s: -len(rows[s])):
    r = rows[seg]
    if len(r) < int(opt["--least"]): continue
    c, e = [x[0] for x in r], [x[1] for x in r]
    def ms(i):
        v = [x[i] for x in r if x[i]]
        return "%.1f, worst %.1f" % (at([x[0] for x in v], .5), at([x[1] for x in v], .9)) if v else "–"
    print("%-11s %5d %8d %8d  %3d/%3d/%3d (%3.0f%%)     %3d/%3d/%3d    %7d  %-16s %-16s %s" % (
        seg[0], seg[1], seconds[seg], len(r), at(c, .1), at(c, .5), at(c, .9), 100 * at(c, .5) / seg[1], at(e, .1), at(e, .5), at(e, .9),
        at([x[2] for x in r], .5), ms(3), ms(4), ms(5)))
if not any(len(v) >= int(opt["--least"]) for v in rows.values()): print("no size has that many seconds in full motion")
