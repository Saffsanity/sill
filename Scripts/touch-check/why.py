#!/usr/bin/env python3
"""Native Touch stopped clicking: where the taps went, from Sill's log and macOS's own together, read afterwards on this Mac
(docs/steps/2026-12-28-touch-click-log.md).

    python3 -I Scripts/touch-check/why.py --last 30m            where each lost touch was lost, and what shows it
    python3 -I Scripts/touch-check/why.py --start "2026-12-28 04:38:00" --end "2026-12-28 04:42:00"
    python3 -I Scripts/touch-check/why.py --last 30m --save FILE   keeps the lines read (macOS drops the fingers' within two days); --from FILE reads them
    python3 -I Scripts/touch-check/why.py --selftest            the reader against logs made here (Tests/checks/native-touch)

It only reads, asks no permission and sends nothing. A tap can be lost in five places, and each has its own sign:
  1. macOS takes it away: "Cancelling" in macOS's log. In a window drag that macOS began with no finger down, all of them go
     until a mouse button is pressed outside that app (macos.py; docs/steps/2026-12-26-native-touch-stops.md).
  2. Sill drops it: a counter of LostInput in Sill's log, touch.barred and the like (docs/BUILD-AND-RUN.md, the table).
  3. Sill hands it to macOS and macOS never hears of it: more in touch.landed than fingers in macOS's log.
  4. The device takes it back: touch.cancelled. The device or iOS did, not the person.
  5. It never was a touch: touch.asPointer, a click from a device that asks for Native Touch.
None of these, and the finger reached the app: then the app did nothing with it."""
import argparse
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import maclog  # noqa: E402
import macos  # noqa: E402
from maclog import say  # noqa: E402

COUNT = re.compile(r"\b((?:touch|in|disp|win)\.[A-Za-z]+) (\d+)")
# Sill's own ways of dropping a finger, and what bars one. in.away and disp.heldPress count clicks too: only beside touches.
DROPS = ["touch.barred", "touch.notReady", "touch.takenBack", "touch.otherDevice", "touch.outside", "touch.neverLanded", "touch.covered",
         "touch.held", "touch.noScreen", "touch.reportFailed", "touch.refused", "touch.skipped"]
BESIDE = ["in.away", "disp.heldPress"]
SECOND = maclog.timedelta(seconds=1.1)      # a line of counts is of the second before it


def wanted(text):
    return text.startswith("Native Touch: ") or (text.startswith("[1s]") and ("touch." in text or "in.pointer" in text))


def stretch(times):
    return f"{say(times[0])}" + (f" to {say(times[-1], day=False)}" if len(times) > 1 else "")


def told(sill, touches, drags, clock):
    """What both logs say, in lines. `sill`: (when, text) of Sill's; the rest as macos.read gives it."""
    counts, times, said = {}, {}, [(at, text) for at, text in sill if text.startswith("Native Touch: ")]
    beside = {}
    for at, text in sill:
        if not text.startswith("[1s]"): continue
        found = {name: int(n) for name, n in COUNT.findall(text)}
        near = any(name.startswith("touch.") for name in found)
        for name, n in found.items():
            if name in BESIDE and not near: continue
            counts[name] = counts.get(name, 0) + n
            times.setdefault(name, []).append(at)
    n = lambda name: counts.get(name, 0)
    if not n("touch.frames") and not touches and not n("touch.asPointer"):
        return ["No finger came as a touch in that time" + (", and no device asked for Native Touch." if not said else ":")] + [f"  {say(at)}  {text}" for at, text in said]
    given = [t for t in touches if not t["taken"]]
    out = [f"Sill told macOS of {n('touch.landed')} fingers: {n('touch.lifted')} lifted, {n('touch.cancelled')} were taken back. "
           + (f"macOS heard {len(touches)}: {len(given)} went to an app, {len(touches) - len(given)} it took away." if clock and touches else "macOS's log has none of them (or no longer).")]
    out += [f"  {say(at)}  {text}" for at, text in said]
    lost = []
    wall = lambda mach: macos.when(clock, mach)
    taken = [t for t in touches if t["taken"]]
    free = list(taken)
    for d in drags:
        inside = [t for t in free if d["at"] <= t["at"] and (d["ended"] is None or t["at"] <= d["ended"])]
        if not d["ghost"] or not inside: continue
        free = [t for t in free if t not in inside]
        began = wall(d["at"])
        tap = next((text for at, text in reversed(said) if "after a " in text and " under " in text and 0 <= (at - began).total_seconds() + 0.5 <= 1.5), None)
        lost.append(f"1. macOS took {len(inside)} touches away, {stretch([wall(t['at']) for t in inside])}: a window drag it began at {say(began, day=False)} with no finger down"
                    + (f", {d['after']:.0f} ms after one lifted" if d["after"] is not None and d["after"] < 1000 else "")
                    + (f"; it ended at {say(wall(d['ended']), day=False)}." if d["ended"] else "; it has no end in the log.") + (f"\n     Sill's line then: {tap}" if tap else ""))
    if free: lost.append(f"1. macOS took {len(free)} touches away, {stretch([wall(t['at']) for t in free])}, in no such drag: a cause not seen before.")
    drops = [name for name in DROPS if n(name)]
    if drops: lost.append("2. Sill dropped fingers itself: " + "; ".join(f"{name} {n(name)} ({stretch(times[name])})" for name in drops + [b for b in BESIDE if n(b)]) + ".")
    if touches and n("touch.landed") > len(touches):
        lost.append(f"3. {n('touch.landed') - len(touches)} fingers Sill handed to macOS are not in macOS's log. At the edges of the time asked for that means nothing.")
    # What Sill takes back itself is a cancel too: only those beyond it are the device's.
    device = sum("was cancelled by the device" in text for _, text in said)
    if device: lost.append(f"4. The device took back {device} touches: no tap of those.")
    if n("touch.asPointer"): lost.append(f"5. {n('touch.asPointer')} presses came as clicks, not touches, from a device that asked for Native Touch ({stretch(times['touch.asPointer'])}).")
    if lost: return out + ["Lost:"] + ["  " + l for l in lost]
    if not touches: return out + ["Nothing lost in Sill. macOS's side is not known: read it the same day."]
    return out + ["Nothing lost: every finger went to an app. Where a tap did nothing, the app did nothing with it."]


def gather(arguments):
    """(Sill's lines, macOS's raw lines) of the time asked for: macos.py needs macOS's own clock, which maclog's entries leave out."""
    if arguments.command: maclog.gather(arguments, macos.PREDICATE, wanted)      # prints it and ends
    if arguments.kept:
        begin, end = (maclog.span(arguments) if arguments.start else (maclog.datetime.min, maclog.datetime.max))
        with open(arguments.kept, encoding="utf-8", errors="replace") as file: lines = file.read().split("\n")
        mine, theirs = [l[6:] for l in lines if l.startswith("sill: ")], [l for l in lines if l.startswith("{")]
    else:
        begin, end = maclog.span(arguments)
        log = maclog.show(macos.PREDICATE, begin, end)
        theirs = [l.rstrip("\n") for l in log.stdout if l.startswith("{")]
        if log.wait() != 0: raise SystemExit("log show failed")
        mine = []
        for path in arguments.sill or sorted(maclog.glob.glob(os.path.join(maclog.SILL_LOGS, "Sill*.log"))):
            with open(path, encoding="utf-8", errors="replace") as file: mine += [l.rstrip("\n") for l in file]
    entries = [e for e in map(maclog.sill_entry, mine) if e and begin <= e.at <= end + SECOND and wanted(e.text)]
    if arguments.save:
        with open(arguments.save, "x", encoding="utf-8") as file:
            for l in theirs: file.write(l + "\n")
            for e in entries: file.write(f"sill: {e.at.strftime('%Y-%m-%d %H:%M:%S.%f')[:-3]} {e.text}\n")
    return [(e.at, e.text) for e in maclog.ordered(entries)], theirs


def selftest():
    zero, tick = maclog.datetime(2026, 1, 1), macos.TICKS
    at = lambda ms: zero + maclog.timedelta(milliseconds=ms)
    finger = lambda ms, taken=False: {"at": ms * tick, "left": (ms + 80) * tick, "taken": (ms + 2) * tick if taken else None, "given": None}
    drag = lambda ms, end=None, ghost=True: {"at": ms * tick, "ended": end and end * tick, "ghost": ghost, "after": 9.0}
    clock = [(ms * tick, at(ms)) for ms in range(0, 20001, 1000)]
    counted = lambda ms, text: (at(ms), "[1s] cap.complete 3  " + text + " · 1 client")
    run = lambda sill, touches=(), drags=(): told(sill, list(touches), list(drags), clock if touches or drags else [])
    fine = counted(1500, "touch.frames 9  touch.landed 2  touch.lifted 2  touch.same 4")
    two = [finger(1000), finger(1300)]
    well = run([fine], two)
    top = (at(2150), "Native Touch: after a tap 20 pt under A's top: macOS says buttons down: none (session), none (HID), none (AppKit); the window stays.")
    ghost = run([fine, top, counted(5000, "touch.frames 6  touch.landed 3  touch.lifted 3")], two + [finger(2000), finger(4000, True), finger(4500, True)], [drag(2089, 9000)])
    still = run([fine], [finger(1000), finger(4000, True)], [drag(2089)])
    odd = run([fine], [finger(1000, True), finger(1300)], [drag(500, 700), drag(900, None, ghost=False)])
    dropped = run([counted(1500, "in.away 1  touch.barred 3  touch.covered 1  touch.frames 4"), counted(3000, "in.away 7  in.pointer 2")])
    unheard = run([counted(1500, "touch.frames 9  touch.landed 5  touch.lifted 5")], two)
    back = run([(at(900), "Native Touch: a touch from A was cancelled by the device, so macOS makes no click of it."), counted(1500, "touch.cancelled 1  touch.frames 3  touch.landed 2  touch.lifted 1")], two)
    click = run([(at(100), "Native Touch: A asks for it."), counted(1500, "in.pointer 3  touch.asPointer 1")])
    none, asked = run([counted(1500, "in.pointer 3")]), run([(at(100), "Native Touch: A asks for it.")])
    gone = run([fine])
    text = "\n".join
    numbers = lambda lines: [l.strip()[0] for l in lines if re.match(r"  \d\. ", l)]
    return maclog.checked("why.py", [
        (numbers(well) == [] and well[-1].startswith("Nothing lost: every finger went to an app"), f"all well: {well}"),
        ("Sill told macOS of 2 fingers: 2 lifted, 0 were taken back. macOS heard 2: 2 went to an app, 0 it took away." == well[0], well[0]),
        (numbers(ghost) == ["1"] and "took 2 touches away" in text(ghost) and "at 00:00:02.089 with no finger down, 9 ms after one lifted; it ended at 00:00:09.000" in text(ghost), f"a drag of macOS's own: {ghost}"),
        ("Sill's line then: Native Touch: after a tap 20 pt under A's top" in text(ghost), "with the tap before it"),
        ("took 1 touches away" in text(still) and "it has no end in the log" in text(still), f"a drag still open: {still}"),
        (numbers(odd) == ["1"] and "in no such drag" in text(odd), f"taken away in no drag without a finger: {odd}"),
        (numbers(dropped) == ["2"] and "touch.barred 3" in text(dropped) and "touch.covered 1" in text(dropped) and "in.away 1 " in text(dropped), f"Sill's own, and clicks' counts left out: {dropped}"),
        (numbers(unheard) == ["3"] and "3. 3 fingers" in text(unheard), f"handed over and not heard: {unheard}"),
        (numbers(back) == ["4"], f"the device's cancel: {back}"),
        (numbers(click) == ["5"], f"a click in a touch's place: {click}"),
        (none == ["No finger came as a touch in that time, and no device asked for Native Touch."], f"no touch at all: {none}"),
        (len(asked) == 2 and "asks for it" in asked[1], f"asked for, not used: {asked}"),
        ("read it the same day" in gone[-1] and "none of them (or no longer)" in gone[0] and numbers(gone) == [], f"macOS's lines gone: {gone}"),
        (wanted("Native Touch: off.") and wanted("[1s] touch.same 1") and not wanted("[1s] cap.idle 3") and not wanted("Client left"), "which of Sill's lines are read"),
    ])


def main():
    p = argparse.ArgumentParser()
    maclog.add_arguments(p)
    a = p.parse_args()
    if a.selftest: return selftest()
    sill, theirs = gather(a)
    print("\n".join(told(sill, *macos.read(theirs))))
    return 0


if __name__ == "__main__": sys.exit(main())
