#!/usr/bin/env python3
"""What macOS made of Native Touch's fingers, read afterwards from macOS's own log on this Mac (docs/steps/2026-12-26-native-touch-stops.md).

    python3 -I Scripts/touch-check/macos.py                     the last 15 minutes
    python3 -I Scripts/touch-check/macos.py --last 2h           or any time log(1) takes
    python3 -I Scripts/touch-check/macos.py --start "2026-12-26 02:18:00" --end "2026-12-26 02:21:00"
    python3 -I Scripts/touch-check/macos.py --all               a line for each touch, not only for each run of them
    python3 -I Scripts/touch-check/macos.py --selftest          the reader against a log made here (Tests/checks/native-touch)

It reads (`log show`, no permission asked, nothing changed, nothing sent) three things the window server writes there:
each finger's landing and leaving on Sill's touchscreen; "Cancelling", which it says a millisecond or two after a landing it
takes away from the app under it; and its packed event records, of which only a window drag's begin and end, a mouse button's
press and release, and the window a touch was given to are looked at. The packed form is not documented: it was read off on
macOS 27.3.1 (2026-12-26), and an update may change it, in which case the landings and "Cancelling" still tell.

What it is for: a tap in a window's title bar can begin a window drag just AFTER the finger has lifted. macOS then waits for
a finger that is not there, and takes every touch away from every app until a mouse button is pressed outside that app's
window. Such a drag is a GHOST here. A tap that works makes no mouse press anywhere outside its app, so a monitor of mouse
clicks would see none for any tap; this log is what can tell."""
import argparse, bisect, json, re, struct, subprocess, sys
from datetime import datetime, timedelta

PREDICATE = ('process == "WindowServer" AND ((category == "TouchEvents" AND (eventMessage CONTAINS "presence:" OR eventMessage BEGINSWITH "digitizer detached"))'
             ' OR (category == "SystemGestures" AND eventMessage BEGINSWITH "Cancelling") OR category == "EventLogBinary")')
CONTACT = re.compile(r"\[([0-9A-F]+)\] contact (\d+) presence: (\w+)")
GONE = re.compile(r"^digitizer detached \(sender ([0-9A-F]+)\)")
PACKED = re.compile(r"(evB?) '([0-9A-Fa-f ]+)'")
DRAG = re.compile(rb"\x0d\x30(..)[\x00-\x0f\x40-\x4f\x60-\x6f].{0,24}?\x10\x00{12}([\x14\x15])\x00{3}", re.S)
BUTTON = re.compile(rb"([\x01\x02])\x11(..)\x05(....)(....)[\x01\x02]\xc0", re.S)
GIVEN = re.compile(rb"\x12\x30(..)[\x0d\x2d](....)(....)(....)", re.S)
HEARD = re.compile(rb"\x12\xe0(..)", re.S)
TICKS = 24000.0              # mach ticks a millisecond on Apple silicon
UNIT = 1000                  # a record's own time: thousands of ticks after its batch began
SLACK = 1.0                  # ms: two clocks' rounding
AFTER = 2.5                  # ms after a lift from which a drag is without its finger: the two clocks are matched to about 1 ms
SLEPT = 1500                 # ms: more than this between two batches' delays and the Mac slept meanwhile


def unpacked(source):
    """One LZ4 block."""
    out, i = bytearray(), 0
    def more(n):
        nonlocal i
        while True:
            b = source[i]; i += 1; n += b
            if b != 255: return n
    while i < len(source):
        token = source[i]; i += 1
        n = more(15) if token >> 4 == 15 else token >> 4
        out += source[i:i + n]; i += n
        if i >= len(source): break
        back = source[i] | source[i + 1] << 8; i += 2
        n = (more(15) if token & 15 == 15 else token & 15) + 4
        for _ in range(n): out.append(out[-back])
    return bytes(out)


def records(message):
    """(mach time, kind, what) of one packed line, on the packed clock, its batch's beginning first; a line it cannot read
    gives none."""
    m = PACKED.search(message)
    if not m: return []
    try:
        b = bytes.fromhex(m[2])
        if m[1] == "evB":
            if b[:4] != b"bv41": return []
            b = unpacked(b[12:12 + struct.unpack("<I", b[8:12])[0]])
        base = struct.unpack("<Q", b[2:10])[0]
    except (ValueError, IndexError, struct.error):
        return []
    at = lambda off: base + struct.unpack("<H", off)[0] * UNIT
    out = [(base, "batch", None)] + [(at(h[1]), "heard", None) for h in HEARD.finditer(b)]
    out += [(at(d[1]), "drag began" if d[2] == b"\x14" else "drag ended", None) for d in DRAG.finditer(b)]
    out += [(at(p[2]), "press" if p[1] == b"\x01" else "release", struct.unpack("<I", p[4])[0]) for p in BUTTON.finditer(b)]
    out += [(at(g[1]), "given", struct.unpack("<I", g[3])[0:1] + struct.unpack("<hh", g[4])) for g in GIVEN.finditer(b)]
    return out


def matched(batches, contacts):
    """The batches' records on the log's clock. The packed clock stands still while the Mac sleeps and the log's does not, and a
    batch is written some time after what it tells: so between two sleeps the fingers' own records are laid over the log's lines
    about the same fingers, at the distance most of them agree on."""
    out, i = [], 0
    while i < len(batches):
        least, j = batches[i][0] - batches[i][1][0][0], i + 1
        while j < len(batches):
            late = batches[j][0] - batches[j][1][0][0]
            if abs(late - least) > SLEPT * TICKS: break
            least = min(least, late); j += 1
        part = batches[i:j]
        heard = sorted(at + least for _, rs in part for at, kind, _ in rs if kind == "heard")
        votes = {}
        for c in contacts:
            k = bisect.bisect_left(heard, c - 60 * TICKS)
            while k < len(heard) and heard[k] < c + 600 * TICKS:
                votes.setdefault(round((c - heard[k]) / TICKS), []).append(c - heard[k]); k += 1
        # Two neighbours together: the agreed distance can lie on the edge between two milliseconds.
        best = max(votes, key=lambda v: len(votes[v]) + len(votes.get(v + 1, [])), default=None)
        shift = 0 if best is None else sorted(votes[best] + votes.get(best + 1, []))[(len(votes[best]) + len(votes.get(best + 1, []))) // 2]
        out += [(at + least + shift, kind, what) for _, rs in part for at, kind, what in rs if kind not in ("batch", "heard")]
        i = j
    return out


def read(lines):
    """The log's lines (ndjson) as touches and drags, in order of time."""
    events, batches, clock = [], [], []
    for line in lines:
        try: entry = json.loads(line)
        except ValueError: continue
        text, mach = entry.get("eventMessage") or "", entry.get("machTimestamp")
        if not text or not mach: continue
        clock.append((mach, datetime.strptime(entry["timestamp"][:26], "%Y-%m-%d %H:%M:%S.%f")))
        contact = CONTACT.search(text)
        if contact: events.append((mach, "landed" if contact[3] == "touching" else "left", (contact[1], contact[2])))
        elif GONE.match(text): events.append((mach, "gone", GONE.match(text)[1]))
        elif text.startswith("Cancelling"): events.append((mach, "taken", None))
        else:
            found = records(text)
            if found: batches.append((mach, found))
    events += matched(batches, sorted(e[0] for e in events if e[1] in ("landed", "left")))
    events.sort(key=lambda e: e[0])
    touches, drags, down, button = [], [], {}, False
    lifted = None
    for mach, kind, what in events:
        if kind == "landed":
            touch = {"at": mach, "left": None, "taken": None, "given": None}
            down[what] = touch; touches.append(touch)
        elif kind == "left":
            if what in down: down.pop(what)["left"] = mach
            lifted = mach
        elif kind == "gone":
            # A touchscreen removed under a finger: macOS never says that the finger left.
            for finger in [f for f in down if f[0] == what]: down.pop(finger); lifted = mach
        elif kind == "taken":
            if touches and mach - touches[-1]["at"] < 50 * TICKS: touches[-1]["taken"] = mach
        elif kind == "given":
            # Its own time is that of the finger's event, a moment before the landing's line.
            near = [t for t in touches[-3:] if t["at"] <= mach + 10 * TICKS]
            if near and near[-1]["given"] is None: near[-1]["given"] = what
        elif kind in ("press", "release"): button = kind == "press"
        elif kind == "drag began":
            # With no finger's lift before it in the log nothing says that it had none: macOS drops the fingers' lines first (all of
            # 2026-12-25's were gone on the 28th, its drags were not), and every drag read as a ghost.
            drags.append({"at": mach, "ended": None, "ghost": not down and not button and lifted is not None and mach - lifted > AFTER * TICKS, "after": None if lifted is None else (mach - lifted) / TICKS})
        elif drags and drags[-1]["ended"] is None: drags[-1]["ended"] = mach
    return touches, drags, sorted(clock)


def when(clock, mach):
    """`mach` as a time of day, by the log's nearest line: the two clocks drift. `clock` is sorted."""
    near = clock[min(bisect.bisect_left(clock, (mach,)), len(clock) - 1)]
    return near[1] + timedelta(milliseconds=(mach - near[0]) / TICKS)


def told(touches, drags, clock, every):
    if not clock: return ["Nothing of a touch in macOS's log for that time."]
    say = lambda mach: when(clock, mach).strftime("%m-%d %H:%M:%S.%f")[:-3]
    out = []
    for d in drags:
        if not d["ghost"]: continue
        after = f", {d['after']:.0f} ms after the last finger lifted" if d["after"] is not None and d["after"] < 1000 else ""
        out.append((d["at"], f"{say(d['at'])}  GHOST: a window drag began with no finger down{after}"))
        if d["ended"]: out.append((d["ended"], f"{say(d['ended'])}  the ghost drag ended, after {(d['ended'] - d['at']) / TICKS / 1000:.1f} s"))
    if every:
        for t in touches:
            held = f"held {(t['left'] - t['at']) / TICKS:.0f} ms" if t["left"] else "no end seen"
            to = "" if t["given"] is None else " to window {} at {},{}".format(*t["given"])
            fate = f"TAKEN AWAY by macOS {(t['taken'] - t['at']) / TICKS:.0f} ms after it landed" if t["taken"] else "given" + to
            out.append((t["at"], f"{say(t['at'])}  a touch, {held}: {fate}"))
    else:
        i = 0
        while i < len(touches):
            j = i
            while j + 1 < len(touches) and bool(touches[j + 1]["taken"]) == bool(touches[i]["taken"]): j += 1
            fate = "TAKEN AWAY by macOS" if touches[i]["taken"] else "given to the app under them"
            out.append((touches[i]["at"], f"{say(touches[i]['at'])}  to {when(clock, touches[j]['at']).strftime('%H:%M:%S')}: {j - i + 1} touches {fate}"))
            i = j + 1
    lines = [text for _, text in sorted(out, key=lambda e: e[0])]
    ghosts = [d for d in drags if d["ghost"]]
    taken = [t for t in touches if t["taken"]]
    inside = [t for t in taken if any(g["at"] <= t["at"] and (g["ended"] is None or t["at"] <= g["ended"]) for g in ghosts)]
    lines.append(f"{len(touches)} touches, {len(taken)} taken away by macOS, {len(inside)} of them during a ghost drag; "
                 f"{len(drags)} window drags, {len(ghosts)} ghosts" + ("" if touches else " (macOS has no finger's line of that time, or no longer: whether a drag had one is not known)") + (", the last still open at the log's end" if ghosts and ghosts[-1]["ended"] is None and drags[-1] is ghosts[-1] else ""))
    return lines


# MARK: The reader against a log made here

def selftest():
    start, lines, slept = 10_000_000_000, [], 7_000_000_000
    def add(ms, text): lines.append(json.dumps({"timestamp": "2026-01-01 00:00:00.000000-0500", "machTimestamp": int(start + ms * TICKS), "eventMessage": text}))
    def batch(ms, *parts, packed=False):
        b = b"\x01\x01" + struct.pack("<Q", int(start - slept + ms * TICKS)) + b"".join(parts)
        if not packed: return add(ms + 300, "ev '" + b.hex(" ").upper() + "'")
        # One literal run, then a match three back: what an LZ4 block can hold, both lengths past fifteen.
        body = b + b"\x07\x08\x09" * 12
        block, n = b"", len(b) + 3
        extra, rest = b"", n - 15
        while rest >= 255: extra += b"\xff"; rest -= 255
        extra += bytes([rest])
        block = bytes([0xff]) + extra + body[:n] + b"\x03\x00" + bytes([33 - 4 - 15])
        assert unpacked(block) == body
        add(ms + 300, "evB '" + (b"bv41" + struct.pack("<II", len(body), len(block)) + block).hex(" ") + "'")
    off = lambda ms: struct.pack("<H", int(ms * TICKS / UNIT))
    drag = lambda ms, end=False: b"\x0d\x30" + off(ms) + b"\x4f" + bytes(4) + b"\x11\x22\x33\x00\x44\x55\x00\x00" + b"\x02\x03\x04\x00" + b"\x10" + bytes(12) + (b"\x15" if end else b"\x14") + bytes(3)
    button = lambda ms, up=False: bytes([2 if up else 1]) + b"\x11" + off(ms) + b"\x05\x11\x22\x33\x00\x66\x55\x00\x00" + bytes([2 if up else 1]) + b"\xc0"
    heard = lambda *ms: b"".join(b"\x12\xe0" + off(m) + bytes(2) for m in ms)
    given = lambda ms, x, y: b"\x12\x30" + off(ms) + b"\x0d\x11\x22\x33\x00" + struct.pack("<I", 77) + struct.pack("<hh", x, y)
    def finger(n, ms, held, taken=False):
        add(ms, f"[10AF] contact {n} presence: touching")
        if taken: add(ms + 2, "Cancelling <private>")
        add(ms + held, f"[10AF] contact {n} presence: none")
    finger(1, 0, 80); batch(0, heard(0, 80), given(0, 820, 65))                       # a tap that is given to its window
    finger(2, 1000, 900); batch(1000, heard(0, 900), drag(100), drag(910, end=True))   # a drag by a finger: no ghost
    finger(3, 3000, 80); batch(3000, heard(0, 80), drag(90), packed=True)             # its drag begins 10 ms after the lift
    finger(4, 4000, 60, taken=True); finger(5, 5000, 60, taken=True)
    add(5200, "[10B0] contact 1 presence: touching"); add(5300, "digitizer detached (sender 10B0) builtIn:0")
    batch(6000, button(0), drag(1, end=True), button(5, up=True))       # a press elsewhere ends it
    finger(6, 7000, 60); batch(7000, heard(0, 60))
    add(7100, "[10B1] contact 1 presence: touching"); add(7200, "digitizer detached (sender 10B1) builtIn:0")
    batch(7300, drag(0), drag(100, end=True))                           # begun after the touchscreen went from under a finger
    slept += int(20_000 * TICKS)                                        # the Mac sleeps: the packed clock falls behind
    batch(8000, button(0), drag(20), drag(200, end=True), button(201, up=True))      # a drag by the mouse: no ghost
    finger(7, 9000, 70); batch(9000, heard(0, 70), given(0, 12, 34))
    add(8500, "ev '01 zz'"); add(8501, "evB '62 76 34 31 01'"); lines.append("not a line")
    touches, drags, clock = read(lines)
    said = told(touches, drags, clock, False); full = told(touches, drags, clock, True)
    wrong = []
    def check(ok, what):
        if not ok: wrong.append(what)
    check([bool(t["taken"]) for t in touches] == [False, False, False, True, True, False, False, False, False], "which touches were taken")
    check([d["ghost"] for d in drags] == [False, True, True, False], f"which drag is a ghost: {drags}")
    check(len(drags) == 4 and drags[1]["after"] is not None and abs(drags[1]["after"] - 10) < SLACK, "how long after the lift")
    check(all(d["ended"] for d in drags), "every end")
    check(touches[0]["given"] == (77, 820, 65), f"where a touch went: {touches[0]['given']}")
    check(touches[-1]["given"] == (77, 12, 34), f"where one went after a sleep: {touches[-1]['given']}")
    check(said[-1] == "9 touches, 2 taken away by macOS, 2 of them during a ghost drag; 4 window drags, 2 ghosts", said[-1])
    check(any("GHOST: a window drag began with no finger down, 10 ms after" in l for l in said) and any("ended, after 2.9 s" in l for l in said), "the ghost's lines")
    check(any("held 80 ms: given to window 77 at 820,65" in l for l in full) and any("TAKEN AWAY by macOS 2 ms" in l for l in full), "a line a touch")
    lines, old = [], lines
    batch(0, drag(10), drag(900, end=True)); alone = read(lines); lines = old
    check([d["ghost"] for d in alone[1]] == [False] and "no longer" in told(*alone, False)[-1], "a drag with no finger's line anywhere is no ghost")
    check(told(*read([]), False) == ["Nothing of a touch in macOS's log for that time."], "an empty log")
    for w in wrong: print("FAIL macos.py: " + w)
    if not wrong: print("ok   macos.py: the reader of macOS's touch log, 11 checks")
    return 1 if wrong else 0


def main():
    p = argparse.ArgumentParser(); p.add_argument("--last", default="15m"); p.add_argument("--start"); p.add_argument("--end")
    p.add_argument("--all", action="store_true"); p.add_argument("--selftest", action="store_true")
    a = p.parse_args()
    if a.selftest: return selftest()
    span = (["--start", a.start] + (["--end", a.end] if a.end else [])) if a.start else ["--last", a.last]
    log = subprocess.Popen(["/usr/bin/log", "show", *span, "--info", "--debug", "--style", "ndjson", "--predicate", PREDICATE],
                           stdout=subprocess.PIPE, text=True, errors="replace")
    print("\n".join(told(*read(log.stdout), a.all)))
    return log.wait()


if __name__ == "__main__": sys.exit(main())
