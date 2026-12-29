#!/usr/bin/env python3
"""H7 (docs/trackpad-gestures-plan.md §9.4): the touch rig's logs judged.

usage: compare.py BASE.log NEW.log [OFF.log]
       compare.py --all BASE.log NEW.log     every stroke both logs have but the EDGE ones: the same events
       compare.py --pad NEW.log              Trackpad mode (TouchMode, #178), within the one log: the trackpad laid over
                                             the picture (PADOVER), against the left edge. PADOVER REVEAL strokes (the
                                             swipe in listening, a swipe in from the band) bring the controls and send
                                             nothing; PADOVER REVEALOFF strokes (listening, anything else) send what their
                                             PADOVER ON twin (nothing listening) sends, places included: each starts at
                                             the frame's middle, so a held stroke's pointer must carry its travel, and the
                                             strokes after one the swipe in held must still be answered (the pad's finger
                                             counter, made to wait, kept it from resetting); and the picture under the pad
                                             sends nothing in any of them
       compare.py --padzoom NEW.log          Zoom from the Trackpad (#508), within the one log
       compare.py --edge BASE.log NEW.log    full screen at the left edge (docs/full-screen-plan.md): EDGE ON strokes
                                             (the controls shown, nothing of full screen's listening) send exactly
                                             what main's surfaces send; EDGE REVEAL strokes (hidden, a swipe in from
                                             the band) bring the controls and send nothing; EDGE REVEALOFF strokes
                                             (hidden, anything else) go on whole and in order (runs of moves by where
                                             they end, of scroll deltas by their sum, not by their count: a stroke
                                             held while the swipe in judged it sends its first steps as one)

BASE is the surfaces before the gestures, NEW this branch's with the device's switch on, OFF the same
with it off. A run's events are compared with their times left out; runs of pointer moves and of
scroll deltas are compared by their count and their last move or their sum, and a coast's steps
(between momentumBegan and momentumEnded, paced by the display) only as being there.
  - One- and two-finger strokes, and a third finger that joins a scroll late: NEW's events are BASE's.
  - Every other stroke of three to five fingers (placed slowly, beside a resting thumb, led by the
    thumb, with a brief extra contact): from three fingers down, nothing but its one gesture (and a
    scroll it had begun, closed at once without a coast), and the gesture expected, or nothing.
  - A one- or two-finger stroke made right after a gesture on the same surface: its events are the
    same stroke's made fresh (pointer moves by their count: the trackpad's pointer is relative).
  - OFF: NEW's events, less the gesture going out: nothing else at all.
Hold, Then Drag (#292): on in the rig as on a fresh install (Noah, 2026-11-20), off with RIG_HOLD=off; a log
whose overlay asks it says which ("RIG hold:"), and one of surfaces from before it holds as with it off. A
picture's hold that moves on past the slop (HOLD_MOVES) drags while it is on, by design, so in every mode it is
judged only between two logs that agree on the switch, and noted otherwise.
Exits 1 on any failure."""
import re, sys

def load(path):
    runs, cur = {}, None
    for line in open(path, errors="replace"):
        line = line.rstrip("\n")
        if line.startswith("=== "):
            cur = line[4:]; runs[cur] = []; continue
        m = re.match(r"\s*-?\d+ (.*)$", line)
        if cur is not None and m: runs[cur].append(m.group(1))
    return runs

def normal(events):
    """The events a surface sent, times and touch lines gone; runs of moves by count and last
    position, live scroll deltas by count and sum, a coast's steps only as being there (the display
    paces them)."""
    out, coasting = [], False
    for e in events:
        if e.startswith("[touch]") or e.startswith("[edge]") or e.startswith("[measure]") or e.startswith("[pad]"): continue
        if re.match(r"\s*\[[TOWBP]\.", e): continue     # RIG_TRACE's recognizer states, not events
        who, _, what = e.partition(" send ")
        who = who.strip()
        if not what:
            out.append(" ".join(e.split())); continue
        if what.startswith("scrollGesture.momentumBegan"): coasting = True
        if what.startswith("scrollGesture.momentumEnded"): coasting = False
        m = re.match(r"(pointer\.move|scroll)\(([-\d.]+),([-\d.]+)\)", what)
        if m:
            kind, x, y = m.group(1), float(m.group(2)), float(m.group(3))
            key = f"{who} {kind}" + (" (coast)" if coasting and kind == "scroll" else "")
            if out and isinstance(out[-1], list) and out[-1][0] == key:
                run = out[-1]; run[1] += 1
                if kind == "scroll": run[2] += x; run[3] += y
                else: run[2], run[3] = x, y
            else:
                out.append([key, 1, x, y])
            continue
        out.append(f"{who} {what}")
    shown = []
    for o in out:
        if isinstance(o, list):
            key, n, x, y = o
            shown.append(f"{key} ×{n} → ({x:.3f},{y:.3f})" if "(coast)" not in key else f"{key}")
        else:
            shown.append(o)
    return shown

def sends(events):
    return normal(events)

def after_third(events):
    """What the surface sent after the touch line that brought three fingers down."""
    for i, e in enumerate(events):
        m = re.search(r"^\[touch\].*→ (\d+) down", e)
        if m and int(m.group(1)) >= 3:
            return normal(events[i + 1:])
    return []

EXPECT = {   # scenario → the one gesture after the third finger (None: nothing)
    "3-finger swipe up, landing 16 ms apart": "swipeUp fingers 3",
    "3-finger swipe up, landing together": "swipeUp fingers 3",
    "3-finger swipe left, landing 16 ms apart": "swipeLeft fingers 3",
    "3-finger swipe right, landing 16 ms apart": "swipeRight fingers 3",
    "3-finger swipe down, landing 50 ms apart": "swipeDown fingers 3",
    "3-finger pinch in (to 0.45)": "pinch fingers 3",
    "3-finger spread (to 1.8)": "spread fingers 3",
    "3-finger rest 0.6 s, then swipe up": "swipeUp fingers 3",
    "3-finger tap": None,
    "3-finger swipe up, first finger moves 12 pt before the others land": "swipeUp fingers 3",
    "3 fingers move 60, one lifts, two move 120 more": "swipeUp fingers 3",
    "4-finger swipe up, landing 16 ms apart": "swipeUp fingers 4",
    "5-finger swipe up, landing 16 ms apart": None,
    "3-finger swipe up then cancelled mid-way": None,
    # The review's (2026-09-27).
    "3-finger pinch in (to 0.45), landing 100 ms apart": None,
    "3-finger swipe up 180, landing 100 ms apart": None,
    "a thumb resting 0.3 s, then three fingers swipe up 180": "swipeUp fingers 3",
    "a thumb resting 0.3 s, then three fingers pinch in (to 0.45)": "pinch fingers 3",
    "2 fingers resting 0.5 s, a 3rd lands, all swipe up 180": None,
    "thumb-led pinch: the thumb up 130 to two still fingers": "pinch fingers 3",
    "thumb-led spread: the thumb down 150 from two still fingers": "spread fingers 3",
    "4-finger pinch, the thumb landing last (the Mac's pinch)": "pinch fingers 4",
    "slow 3-finger swipe up 120 with a brief 4th contact lifting 25 pt in": "swipeUp fingers 3",
    "slow 3-finger swipe up 120": "swipeUp fingers 3",
}
AFTER = {    # a stroke half a second after a gesture on the same surface → (the same stroke made fresh, the gesture)
    "after a 3-finger swipe up whose first finger moved 12 pt first: 1-finger drag right 120": ("1-finger drag right 120", "swipeUp fingers 3"),
    "after a 3-finger swipe up: 2-finger scroll up 150 (flick)": ("2-finger scroll up 150 (flick)", "swipeUp fingers 3"),
    "after a 3-finger pinch in (to 0.45): 1-finger tap": ("1-finger tap", "pinch fingers 3"),
    "after a 3-finger swipe up: 2-finger tap": ("2-finger tap", "swipeUp fingers 3"),
    "after a thumb-led pinch: 1-finger tap": ("1-finger tap", "pinch fingers 3"),
}

def unplaced(events, surface):
    """normal(), but on the trackpad without the pointer's position (a run of moves by its count): its
    pointer is relative, so where it is depends on the strokes before."""
    out = normal(events)
    if surface != "TRACKPAD": return out
    out = [re.sub(r"(pointer\.move ×\d+) → \([-\d.]+,[-\d.]+\)", r"\1", e) for e in out]
    return [re.sub(r"(pointer\.\w+)\([-\d.]+,[-\d.]+\)", r"\1", e) for e in out]
# The picture's holds that move on past the slop: what Hold, Then Drag changes (TouchHold, #292). Held in place they send
# the same right click either way (at the lift with it on), so only these differ between a log with it and one without.
HOLD_MOVES = ("1-finger hold 0.6 s, then move 60 and lift", "1-finger hold 0.6 s, move 60, then cancelled")

def hold_drags(path):
    """Whether the log's overlay had Hold, Then Drag on: its "RIG hold:" line, printed where the overlay asks it."""
    for line in open(path, errors="replace"):
        if line.startswith("RIG hold: Hold, Then Drag "):
            return line.startswith("RIG hold: Hold, Then Drag on")
    return False

def by_design(title, a_drags, b_drags):
    """A picture's hold that moves, between two logs that disagree on Hold, Then Drag: different by design."""
    return a_drags != b_drags and title.startswith("OVERLAY ") and title.endswith(HOLD_MOVES)

def note_hold(title):
    print(f"note {title}: Hold, Then Drag (#292) on in one log only, so it drags there; judged only between logs that agree (RIG_HOLD)")

UNCHANGED = ["1-finger tap", "1-finger drag right 120", "1-finger hold 0.6 s, then move 60 and lift",
             "2-finger scroll up 150 (flick)", "2-finger scroll down 90, slowly", "2-finger tap",
             "2 fingers scroll 60, a 3rd lands 133 ms after the first, all move 120 more"]

NUMBER = re.compile(r"-?\d+\.\d+")

def collapsed(events, surface=None):
    """normal() without the counts of runs (a held stroke's first steps come as one), and on the trackpad after a
    hide without its pointer's place (`surface` given: the relative pointer did not move during the hide)."""
    out = [re.sub(r" ×\d+", "", e) for e in normal(events)]
    if surface == "TRACKPAD":
        out = [re.sub(r"(pointer\.\w+)\s*(→ )?\([-\d.]+,[-\d.]+\)", r"\1", e) for e in out]
    return out

def same(a, b, tolerance=0.002):
    """The same events, numbers within `tolerance` (a fraction of the frame)."""
    if len(a) != len(b): return False
    for x, y in zip(a, b):
        if NUMBER.sub("#", x) != NUMBER.sub("#", y): return False
        if any(abs(float(p) - float(q)) > tolerance for p, q in zip(NUMBER.findall(x), NUMBER.findall(y))): return False
    return True

def edge_main(base, new):
    fails = checks = 0
    def check(ok, what):
        nonlocal fails, checks
        checks += 1
        if not ok: fails += 1
        print(("ok   " if ok else "FAIL ") + what)
    def differ(a, b):
        for x, y in zip(a + ["-"] * (len(b) - len(a)), b + ["-"] * (len(a) - len(b))):
            print(f"       main's: {x}\n       now:    {y}")
    titles = [t for t in new if " EDGE " in t]
    shown = [t for t in titles if " EDGE ON " in t]
    hidden = [t for t in titles if " EDGE REVEAL" in t]
    check(len(hidden) >= 13 and (not shown or len(shown) >= 28), f"the EDGE strokes ran ({len(shown)} shown, {len(hidden)} hidden)")
    for t in titles:
        surface = t.split(" ", 1)[0]
        events = new[t]
        began = any(e.strip().startswith("[edge] reveal began") for e in events)
        if " EDGE ON " in t:
            # The controls shown: nothing of full screen's listens, so the stroke is main's exactly, counts and all.
            a, b = normal(base.get(t, [])), normal(events)
            quiet = t in base and not a
            if quiet: print(f"note {t}: main's surfaces send nothing for it")
            ok = t in base and not began and same(a, b) and (len(a) > 0 or quiet)
            check(ok, f"{t}: exactly main's events ({len(b)})")
            if not ok: differ(a, b)
        elif " EDGE REVEAL " in t:
            ended = any(e.strip().startswith("[edge] reveal ended") for e in events)
            sent = sends(events)
            check(began and ended and not sent and len(sends(base.get(t, []))) > 0,
                  f"{t}: the swipe in, nothing sent (main's surfaces sent {len(sends(base.get(t, [])))})")
            for e in sent: print(f"       sent: {e}")
        else:
            # Hidden, not a swipe in: let go, and main's events, in order (the first steps of a stroke held while
            # the swipe in judged it come as one).
            a, b = collapsed(base.get(t, []), surface), collapsed(events, surface)
            quiet = t in base and not a
            if quiet: print(f"note {t}: main's surfaces send nothing for it")
            ok = t in base and not began and same(a, b) and (len(a) > 0 or quiet)
            check(ok, f"{t}: not a swipe in, main's events in order ({len(b)})")
            if not ok: differ(a, b)
    print(f"{checks} checks, {fails} failed")
    sys.exit(1 if fails else 0)

def all_main(base, new, drags=(False, False)):
    fails = checks = 0
    titles = [t for t in base if t in new and " EDGE " not in t and not t.startswith("PADOVER ")]
    for t in titles:
        if by_design(t, *drags):
            note_hold(t); continue
        a, b = sends(base[t]), sends(new[t])
        checks += 1
        if a != b:
            fails += 1
            print(f"FAIL {t}")
            for x, y in zip(a + ["-"] * (len(b) - len(a)), b + ["-"] * (len(a) - len(b))):
                if x != y: print(f"       main's: {x}\n       now:    {y}")
        else:
            print(f"ok   {t} ({len(b)})")
    missing = [t for t in base if t not in new and " EDGE " not in t and not t.startswith("PADOVER ")]
    for t in missing: print(f"FAIL {t}: not in the new log")
    print(f"{checks} strokes compared, {fails} differ, {len(missing)} missing")
    sys.exit(1 if fails or missing or checks == 0 else 0)

def pad_main(log):
    """Trackpad mode's pad over the picture (PADOVER strokes), judged within one log."""
    fails = checks = 0
    def check(ok, what):
        nonlocal fails, checks
        checks += 1
        if not ok: fails += 1
        print(("ok   " if ok else "FAIL ") + what)
    def differ(a, b):
        for x, y in zip(a + ["-"] * (len(b) - len(a)), b + ["-"] * (len(a) - len(b))):
            print(f"       unheld: {x}\n       held:   {y}")
    titles = [t for t in log if t.startswith("PADOVER ")]
    shown = [t for t in titles if t.startswith("PADOVER ON ")]
    hidden = [t for t in titles if t.startswith("PADOVER REVEAL")]
    check(len(shown) >= 12 and len(hidden) >= 15, f"the PADOVER strokes ran ({len(shown)} shown, {len(hidden)} hidden)")
    # The one hidden stroke whose twin is another stroke: after a swipe in, which sends nothing, a tap and a drag.
    twins = {"PADOVER REVEALOFF after a swipe in: a tap and a drag right in the middle": "PADOVER ON a tap and a drag right in the middle"}
    for t in titles:
        events = log[t]
        sent = normal(events)
        began = any(e.strip().startswith("[edge] reveal began") for e in events)
        check(not any(e.startswith("overlay ") for e in sent), f"{t}: nothing reaches the picture under the pad")
        if t.startswith("PADOVER ON "):
            check(not began and any(e.startswith("padover ") for e in sent), f"{t}: the pad's events ({len(sent)})")
        elif t.startswith("PADOVER REVEAL "):
            ended = any(e.strip().startswith("[edge] reveal ended") for e in events)
            check(began and ended and not sent, f"{t}: the swipe in, nothing sent")
            for e in sent: print(f"       sent: {e}")
        else:
            twin = twins.get(t, "PADOVER ON " + t[len("PADOVER REVEALOFF "):])
            a, b = collapsed(log.get(twin, [])), collapsed(events)
            ok = twin in log and len(a) > 0 and same(a, b) and (began == (t in twins))
            check(ok, f"{t}: what the same stroke sends unheld, its places too ({len(b)})")
            if not ok: differ(a, b)
    print(f"{checks} checks, {fails} failed")
    sys.exit(1 if fails or checks == 0 else 0)

def padzoom_main(log):
    """Zoom from the Trackpad (#508; TRACKPAD ZOOM strokes), judged within one log."""
    T = "TRACKPAD ZOOM "
    fails = 0
    def check(ok, what):
        nonlocal fails
        fails += not ok
        print(("ok   " if ok else "FAIL ") + what)
    def zooms(t): return [float(m.group(1)) for e in log.get(T + t, []) if (m := re.match(r"zoom: ([\d.]+)x", e))]
    def sent(t): return [e for e in log.get(T + t, []) if " send " in e]
    def scrolled(t): return any("scrollGesture.began" in e for e in sent(t)) and any(" scroll(" in e or "scrollGesture.ended" in e for e in sent(t))
    t = "on, at 1x: 2-finger spread to 2.5"
    check(zooms(t)[-1:] and 2.2 < zooms(t)[-1] < 2.8 and not sent(t), f"{t}: the picture zooms, nothing sent ({zooms(t)}, {sent(t)[:3]})")
    t = "on, zoomed 2x: 2-finger scroll up 150"
    check(zooms(t) == [2.0] and scrolled(t), f"{t}: the Mac scrolls, the zoom stays ({zooms(t)}, {len(sent(t))} sent)")
    t = "on, at 2.5x: 2-finger pinch in to 0.3"
    check(zooms(t) == [1.0] and not sent(t), f"{t}: the whole picture, nothing sent ({zooms(t)}, {sent(t)[:3]})")
    t = "on, zoomed 2x: 2-finger tap"
    check(zooms(t) == [2.0] and any("rightDown" in e for e in sent(t)), f"{t}: a right click, the zoom stays ({zooms(t)})")
    t = "on, zoomed 2x: a spread, then a third finger"
    check(len(zooms(t)) == 2 and zooms(t)[0] > 2.1 and zooms(t)[1] == 2.0, f"{t}: the zoom back as it was ({zooms(t)})")
    t = "on, zoomed 2x: a spread, another window, then a third finger"
    check(len(zooms(t)) == 2 and zooms(t)[0] > 2.1 and zooms(t)[1] == 1.0, f"{t}: the other window's stays whole ({zooms(t)})")
    t = "off, at 1x: 2-finger spread to 2.5"
    check(zooms(t) == [1.0], f"{t}: no zoom ({zooms(t)})")
    print(f"7 checks, {fails} failed")
    sys.exit(1 if fails else 0)

def main():
    if len(sys.argv) == 3 and sys.argv[1] == "--padzoom": padzoom_main(load(sys.argv[2]))
    if len(sys.argv) == 3 and sys.argv[1] == "--pad":
        pad_main(load(sys.argv[2]))
    if len(sys.argv) == 4 and sys.argv[1] in ("--edge", "--all"):
        base, new = load(sys.argv[2]), load(sys.argv[3])
        if sys.argv[1] == "--edge": edge_main(base, new)
        all_main(base, new, (hold_drags(sys.argv[2]), hold_drags(sys.argv[3])))
    if len(sys.argv) not in (3, 4):
        print(__doc__); sys.exit(2)
    base, new = load(sys.argv[1]), load(sys.argv[2])
    off = load(sys.argv[3]) if len(sys.argv) == 4 else None
    base_drags, new_drags = hold_drags(sys.argv[1]), hold_drags(sys.argv[2])
    off_drags = hold_drags(sys.argv[3]) if off is not None else new_drags
    fails = checks = 0
    def check(ok, what):
        nonlocal fails, checks
        checks += 1
        if not ok: fails += 1
        print(("ok   " if ok else "FAIL ") + what)
    for surface in ("TRACKPAD", "OVERLAY"):
        for s in UNCHANGED:
            t = f"{surface} {s}"
            if by_design(t, base_drags, new_drags):
                note_hold(t); continue
            a, b = sends(base.get(t, [])), sends(new.get(t, []))
            # The overlay has no two-finger tap: nothing, before and now.
            empty = surface == "OVERLAY" and s == "2-finger tap"
            check(t in base and t in new and a == b and (len(a) > 0 or empty), f"{t}: the same events as before ({len(b)})")
            if a != b:
                for x, y in zip(a + ["-"] * (len(b) - len(a)), b + ["-"] * (len(a) - len(b))):
                    print(f"       before: {x}\n       now:    {y}")
        for s, want in EXPECT.items():
            t = f"{surface} {s}"
            after = after_third(new.get(t, []))
            gestures = [e for e in after if " gesture " in e]
            others = [e for e in after if " gesture " not in e]
            # A scroll the stroke had begun before its third finger is closed at arming, no coast.
            closed = [e for e in others if e.endswith("scrollGesture.ended")]
            stray = [e for e in others if not e.endswith("scrollGesture.ended")]
            got = gestures[0].split(" gesture ", 1)[1] if gestures else None
            ok = t in new and len(gestures) == (1 if want else 0) and got == want and not stray and len(closed) <= 1
            check(ok, f"{t}: {'one gesture, ' + want if want else 'no gesture'}; nothing else from three fingers down"
                      + (f" (a scroll closed as it went silent)" if closed else ""))
            if not ok:
                for e in after: print(f"       {e}")
            if closed:
                check(not any("momentum" in e for e in after), f"{t}: the closed scroll does not coast")
            if off is not None:
                o = sends(off.get(t, []))
                n = [e.replace(" (switch off: not sent)", "") for e in sends(new.get(t, []))]
                o = [e.replace(" (switch off: not sent)", "") for e in o]
                check(o == n, f"{t}, the switch off: the same stroke, the gesture refused, nothing else")
        for s, (fresh, want) in AFTER.items():
            t = f"{surface} {s}"
            events = new.get(t, [])
            at = next((i for i, e in enumerate(events) if " gesture " in e), None)
            got = events[at].split(" gesture ", 1)[1] if at is not None else None
            later = unplaced(events[at + 1:], surface) if at is not None else None
            alone = unplaced(new.get(f"{surface} {fresh}", []), surface)
            empty = surface == "OVERLAY" and fresh == "2-finger tap"
            ok = t in new and got == want and later == alone and (len(alone) > 0 or empty)
            check(ok, f"{t}: {want}, then the same events as the stroke made fresh ({len(alone)})")
            if not ok:
                print(f"       gesture: {got}")
                for x, y in zip((later or []) + ["-"] * max(0, len(alone) - len(later or [])), alone + ["-"] * max(0, len(later or []) - len(alone))):
                    print(f"       after: {x}\n       fresh: {y}")
            if off is not None:
                o = [e.replace(" (switch off: not sent)", "") for e in sends(off.get(t, []))]
                n = [e.replace(" (switch off: not sent)", "") for e in sends(new.get(t, []))]
                check(o == n, f"{t}, the switch off: the same strokes, the gesture refused")
    if off is not None:
        for surface in ("TRACKPAD", "OVERLAY"):
            for s in UNCHANGED:
                t = f"{surface} {s}"
                if by_design(t, new_drags, off_drags):
                    note_hold(t); continue
                check(sends(off.get(t, [])) == sends(new.get(t, [])), f"{t}, the switch off: the same events")
    print(f"{checks} checks, {fails} failed")
    sys.exit(1 if fails else 0)

main()
