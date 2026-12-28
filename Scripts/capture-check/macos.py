#!/usr/bin/env python3
"""What macOS's capture service did with each start and stop it was asked for, read afterwards from macOS's own log and Sill's on
this Mac (README.md here; docs/steps/2026-12-26-log-readers.md).

    python3 -I Scripts/capture-check/macos.py                  the last 15 minutes: what was held, unanswered or refused, and the counts
    python3 -I Scripts/capture-check/macos.py --last 8h        or any time; --start "2026-12-25 02:46:00" --end "2026-12-25 02:48:00"
    python3 -I Scripts/capture-check/macos.py --all            a line for every start and stop
    python3 -I Scripts/capture-check/macos.py --steps          where the time of a start goes, step by step
    python3 -I Scripts/capture-check/macos.py --save FILE      keep the lines read (macOS drops its own after some hours); --from FILE reads them
    python3 -I Scripts/capture-check/macos.py --selftest       the reader against a log made here (Tests/checks/mac-log)

It lists facts: what was asked, when, and when the next line about it came. It names no cause."""
import argparse
import os
import re
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import maclog  # noqa: E402
from maclog import length, say  # noqa: E402

HELD = 1.0          # s: an ordinary start is through in a few tenths of a second
LATE_NEWS = 1.0     # s: display news the service hears this much later than another process does
SMALL = 0.05        # s: Sill's ask and its arrival in the service
NEAR = 0.5          # s: Sill's line of an ask and the first line of it in the service

# A start's way through the service (replayd), in its order: the text of the line, and what it means. The first stretch is on one
# thread; after the privacy check the second begins, often on another, and stays on it to the end.
TURN = "-[RPRecordingManager startCapture:"
SECOND = "-[SCReporting initWithClientBundleID:"
STEPS = [
    (TURN, "taken up"),
    ("-[RPClient presentPrivacyAlertIfRequired", "the privacy check done"),
    (SECOND, "allowed"),
    ("-[SLContentStream initWithFilter:", "the window server's stream made"),
    ("-[SCCaptureSession updateAudioSessionConfigFromConfiguration:]", "its sound setting read"),
    ("+[SCProcessUtility applicationProcessIdListForProcessId:", "the app's processes listed"),
    ("-[SCCaptureSession setupAudioSession]", "sound being set up"),
    ("excluding avcPid=", "the sound tap made"),
    ("audio device for default audio clock", "the sound device's clock made"),
    ("-[SCCaptureSession setupClocks]:506", "the clocks set"),
    ("-[SLContentStream start:]", "the window server's stream started"),
    ("-[SCAudioCaptureSession start]:228", "the sound asked to start"),
    ("starting IO deviceID=", "the sound device asked to start"),
    ("AudioDeviceStart (err", "the sound device answered"),
    ("-[SCAudioCaptureSession start]:277", "the sound started"),
    ("-[RPClientProxy streamDidStartWithConfiguration:", "answered"),
]
ARRIVED = "-[RPConnectionManager startCapture:"
CLIENT = re.compile(r"clientProcessPID=(\d+)")
SELF = re.compile(r"self = (0x[0-9a-f]+)")
FILTER = re.compile(r"-\[SLContentFilter init.*?(?:displayID = (0x[0-9a-f]+)|windowID = (0x[0-9a-f]+))", re.S)
STREAM = re.compile(r"-\[SLContentStream (init|start:|stop:|dealloc)")
STOPS = [("-[RPConnectionManager stop:transactionID:", "asked"), ("-[RPClient stop:transactionID:", "taken up")]
STOPPED = "Success stopping stream"
SEED = re.compile(r"display system state seed \d+ -> (\d+)")
TAP = re.compile(r'coreaudiod\.(\d+) (Released|ClientDied) PreventUserIdleSystemSleep "com\.apple\.audio\.AudioTap-([0-9A-F]{8}).*age:(\d+):(\d+):(\d+)')
ASK = "-[SCStream startCaptureWithCompletionHandler:]"
TESTED = ("Sill", "SillHost")

PREDICATE = " OR ".join([
    '(process == "replayd" AND (' + " OR ".join(f'eventMessage CONTAINS "{t}"' for t in
        [t for t, _ in STEPS] + [ARRIVED, "clientProcessPID=", "SLContentFilter init", "SLContentStream", STOPPED, "accepted client connection"] + [t for t, _ in STOPS]) + "))",
    '((process == "Sill" OR process == "SillHost") AND sender == "ScreenCaptureKit" AND eventMessage CONTAINS "startCaptureWithCompletionHandler")',
    '((process == "replayd" OR process == "WindowManager") AND eventMessage CONTAINS "display system state seed")',
    '(process == "WindowServer" AND eventMessage CONTAINS "system audio recording")',
    '(process == "powerd" AND eventMessage CONTAINS "com.apple.audio.AudioTap")'])

NO_ANSWER = re.compile(r"didn’t answer a (start|stop) in ([\d.]+) s|did not (start|stop) within (\d+) s")
LATE = re.compile(r"answered a start ([\d.]+) s late; (.*)")
# Sill's own word on each ask (CaptureAsks, 2026-12-26): a number, then what was asked, or what came of it and what was asked.
OWN = re.compile(r"^Capture ask (\d+): (?:((?:start|restart|stop) the .+)|answered after ([\d.]+) s|(failed|no answer yet) after ([\d.]+) s(?:, (.+?))? \((.+)\))\.$")
SILLS = re.compile(r"^(Capture asks?[ :]|Capture started|Capture:|Capture stream stopped|Capture stopped|Audio|Could not start|Catalog: (macOS|Screen))|didn’t answer|^(Locked|Unlocked):")
QUIET = re.compile(r"^(Audio encoder|Audio: (first|silent for)|Capture: (first frame|queue depth))")


def wanted(text):
    return bool(SILLS.search(text)) and not QUIET.search(text)


class Start:
    def __init__(self, at, uid, pid):
        self.at, self.uid, self.pid = at, uid, pid
        self.steps = []                   # (when, which of STEPS)
        self.ask = None                   # the number of Sill's own line
        self.asked = self.client = self.what = self.made = self.began = self.ended = None
        self.arrived = None               # nil: the line is not kept that long
        self.sound = self.refused = False

    def step(self, at, index):
        if not any(i == index for _, i in self.steps): self.steps.append((at, index))

    @property
    def answered(self): return next((at for at, i in self.steps if STEPS[i][1] == "answered"), None)
    @property
    def first(self): return self.asked or self.arrived or self.at
    @property
    def whole(self): return self.arrived is not None or any(i == 0 for _, i in self.steps)

    def longest(self, until):
        """The longest wait of this start: (seconds, after which step, before which: None if nothing came)."""
        points = [(self.first, None)] + [(at, STEPS[i][1]) for at, i in self.steps]
        waits = [((b[0] - a[0]).total_seconds(), a, b[1]) for a, b in zip(points, points[1:])]
        over = self.answered or (None if self.whole else self.began)
        if over is None and not self.refused: waits.append((((self.ended or until) - points[-1][0]).total_seconds(), points[-1], None))
        return max(waits, key=lambda w: w[0]) if waits else (0.0, points[0], None)

    def name(self):
        return ("a sound start" if self.sound else "a start") + (f" of {self.what}" if self.what else "")


class Own:
    """One ask by Sill's own lines. `at` is worked out where the ask's line was left out of a busy minute."""
    def __init__(self, number, at, what):
        self.number, self.at, self.what = number, at, what
        self.answered = self.failed = self.stood = None

    @property
    def over(self): return self.answered or self.failed and self.failed[0]


class Reading:
    def __init__(self):
        self.own = []
        self.starts, self.stops, self.news, self.taps, self.marks, self.sill, self.waiting = [], [], [], [], [], [], []
        self.services, self.first_whole, self.begin, self.until = [], None, None, None
        self.asks = 0


def read(entries, uid):
    """Both logs' lines, in order of time, as starts, stops and the rest."""
    r = Reading()
    arrivals, between, bound, streams, filters, stops, seeds, asks = [], [], {}, {}, {}, [], {}, []
    for e in entries:
        r.begin = r.begin or e.at
        r.until = e.at
        if not e.process: r.sill.append(e); continue
        if e.process == "powerd":
            tap = TAP.search(e.text)
            if tap: r.taps.append((e.at, tap[2], tap[3], int(tap[4]) * 3600 + int(tap[5]) * 60 + int(tap[6])))
            continue
        if e.process == "WindowServer":
            # Written twice, a moment apart.
            word = "on" if e.text.endswith("added") else "off"
            if not r.marks or r.marks[-1][1] != word or (e.at - r.marks[-1][0]).total_seconds() > SMALL: r.marks.append((e.at, word))
            continue
        if uid is not None and e.uid != uid: continue
        seed = SEED.search(e.text)
        if seed:
            n = int(seed[1])
            if e.process == "replayd":
                if n in seeds: r.news.append((e.at, (e.at - seeds.pop(n)).total_seconds()))
            else: seeds.setdefault(n, e.at)
            continue
        if e.process in TESTED:
            if ASK in e.text: asks.append(e); r.asks += 1
            continue
        if e.process != "replayd": continue
        if not r.services or r.services[-1][1] != e.pid: r.services.append((e.at, e.pid))
        place, text = (e.pid, e.thread), e.text
        if ARRIVED in text and "_block_invoke" not in text:
            arrivals.append((e.at, e.pid)); r.first_whole = r.first_whole or e.at
            continue
        if TURN in text:
            s = Start(e.at, e.uid, e.pid)
            mine = [x for x in arrivals if x[1] == e.pid]                    # in the order they came
            if mine: s.arrived = mine[0][0]; arrivals.remove(mine[0])
            near = [a for a in asks if 0 <= (s.first - a.at).total_seconds() < 5]
            if near: s.asked, s.client = near[0].at, near[0].pid; asks.remove(near[0])
            s.step(e.at, 0); r.starts.append(s); bound[place] = s; between.append(s)
            continue
        if SECOND in text:
            ready = [s for s in between if s.pid == e.pid]
            if ready:
                s = ready[0]; between.remove(s)
                for k in [k for k, v in bound.items() if v is s]: del bound[k]
                bound[place] = s
        found = FILTER.search(text)
        if found:
            filters[place] = f"display {int(found[1], 16)}" if found[1] else f"window {int(found[2], 16)}"
            continue
        stream = STREAM.search(text)
        if stream:
            if stream[1] == "init" and "stream = " not in text: continue     # its first line of two
            itself = SELF.search(text)
            key = (e.pid, itself[1]) if itself else None
            if stream[1] == "init":
                s = bound.get(place)
                if s is None or s.made:
                    s = Start(e.at, e.uid, e.pid); r.starts.append(s)        # the service's own lines are not kept that long
                s.made, s.what, s.refused = e.at, filters.pop(place, None), "stream = 0x0" in text
                streams[key] = s
            elif key in streams:
                s = streams[key]
                if stream[1] == "start:": s.began = s.began or e.at
                else: s.ended = s.ended or e.at
                if stream[1] == "dealloc": del streams[key]
            if stream[1] in ("stop:", "dealloc") or key not in streams: continue
            s = streams[key]
        else:
            s = bound.get(place)
        for index, (mark, meaning) in enumerate(STEPS):
            if s is not None and mark in text:
                s.step(e.at, index)
                if meaning == "answered": bound.pop(place, None)
        if s is not None and "audioEnabled=1" in text: s.sound = True
        if s is not None and CLIENT.search(text): s.client = int(CLIENT.search(text)[1])
        if STOPS[0][0] in text and "_block_invoke" not in text: stops.append([e.at, None, e.pid]); r.stops.append(stops[-1])
        elif STOPPED in text:
            open_ = [x for x in stops if x[2] == e.pid and x[1] is None]
            if open_: open_[0][1] = e.at; stops.remove(open_[0])
    r.waiting = [at for at, _ in arrivals]
    r.unmatched = [a.at for a in asks]
    r.own = owns(r.sill)
    # A start of the service's goes with Sill's ask right before it.
    free = [o for o in r.own if not o.what.startswith("stop")]
    for s in r.starts:
        near = [o for o in free if -0.002 <= (s.first - o.at).total_seconds() < NEAR]
        if near and (s.client is None or s.asked): s.ask = near[-1].number; free.remove(near[-1])
    return r


def owns(lines):
    """Sill's asks by its own lines. The numbers begin again at each launch."""
    out, open_ = [], {}
    for e in lines:
        found = OWN.match(e.text)
        if not found: continue
        number = int(found[1])
        if found[2]: open_[number] = Own(number, e.at, found[2]); out.append(open_[number]); continue
        after = float(found[3] or found[5])
        o = open_.get(number)
        if o is None:
            if not found[7]: continue                       # its answer alone: what was asked is not in this time
            o = open_[number] = Own(number, e.at - maclog.timedelta(seconds=after), found[7]); out.append(o)
        if found[3]: o.answered = e.at
        elif found[4] == "failed": o.failed = (e.at, found[6] or "")
        else: o.stood = after
        if o.over: del open_[number]
    return out


def sills_asks(r):
    """Sill's own word on a start or a stop with no answer: (when it asked, when it was answered or None, what it said)."""
    out, waits = [], []
    for e in r.sill:
        late = LATE.search(e.text)
        if late:
            # "53.7 s late" counts from the end of the 5 s Sill waits for a picture's start (WindowCapture.startAnswer).
            asked = e.at - maclog.timedelta(seconds=float(late[1]) + 5)
            out.append((asked, e.at, "a picture start; the late answer: " + late[2]))
    for e in r.sill:
        none = NO_ANSWER.search(e.text)
        if none: waits.append((e.at, none[1] or none[3], float(none[2] or none[4])))
    return out, waits


def told(r, every=False, steps=False):
    if r.begin is None: return ["Nothing of a capture in either log for that time."]
    out, held, whole = [], [], [s for s in r.starts if s.whole]
    for s in r.starts:
        wait, after, before = s.longest(r.until)
        who = (f", asked by process {s.client}" if s.client else "") + (f", Sill's ask {s.ask}" if s.ask else "")
        if s.refused: out.append((s.first, f"REFUSED: {s.name()}{who}: the window server made no stream of it"))
        if wait >= HELD:
            held.append(s)
            behind = f"after “{after[1]}”" if after[1] else "before the service took it up"
            then = f"then “{before}” at {say(before_at(s, before), False)}" if before else "nothing more of it came" + (f" until it was ended at {say(s.ended, False)}" if s.ended else "")
            out.append((s.first, f"HELD {length(wait)}: {s.name()}{who}, {behind} ({say(after[0], False)}); {then}"))
        elif every:
            took = (s.answered - s.first).total_seconds() if s.answered else None
            out.append((s.first, f"{s.name()}{who}: " + (f"answered in {length(took)}" if took is not None else
                       "" if s.refused else f"the window server's stream started {length((s.began - s.made).total_seconds())} after it was made" if s.began and s.made else "made, never started")))
        if len(held) and held[-1] is s:
            others = [o for o in r.starts if o is not s and o.began and s.first < o.first and o.began < (before_at(s, before) if before else s.ended or r.until) and o.longest(r.until)[0] < HELD]
            if others: out.append((s.first, f"  meanwhile {len(others)} other start{'s' * (len(others) > 1)} went through, the first at {say(others[0].first, False)}"))
    for at in r.waiting: out.append((at, "NEVER TAKEN UP: a start reached the service and nothing more of it came"))
    for at in r.unmatched: out.append((at, "a start Sill asked for that did not reach the service in this time"))
    slow = [s for s in r.stops if s[1] is None or (s[1] - s[0]).total_seconds() >= HELD]
    for a, b, _ in slow: out.append((a, "HELD: a stop, " + (f"done after {length((b - a).total_seconds())}" if b else "nothing more of it came")))
    if every:
        for a, b, _ in r.stops:
            if b and (b - a).total_seconds() < HELD: out.append((a, f"a stop: done in {length((b - a).total_seconds())}"))
        for at, word in r.marks: out.append((at, f"macOS's sound recording sign {word}"))
        for at, _, tap, age in r.taps: out.append((at, f"coreaudiod let go of sound tap {tap}, {length(age)} old"))
    for at, how, tap, age in r.taps:
        if how == "ClientDied": out.append((at, f"coreaudiod ENDED with sound tap {tap} open, {length(age)} old"))
    late = [n for n in r.news if n[1] >= LATE_NEWS]
    if late: out.append((late[0][0], f"the service heard of {len(late)} display change{'s' * (len(late) > 1)} up to {length(max(n[1] for n in late))} after WindowManager had"))
    for a, b in zip(r.services, r.services[1:]): out.append((b[0], f"the service is another process now: {a[1]} → {b[1]}"))
    asked, waits = sills_asks(r)
    mine = [o for o in r.own if (o.over or r.until) and ((o.over or r.until) - o.at).total_seconds() >= HELD]
    for o in r.own:
        what = f"Sill's ask {o.number} to {o.what}"
        took = length(((o.over or r.until) - o.at).total_seconds())
        if o.failed: out.append((o.at, f"FAILED: {what}, after {took}: {o.failed[1]}"))
        elif o.over is None: out.append((o.at, f"NO ANSWER: {what}: nothing came of it in the {took} to the end of this time"))
        elif o in mine: out.append((o.at, f"HELD {took}: {what}; answered at {say(o.over, False)}"))
        elif every: out.append((o.at, f"{what}: answered in {took}"))
    asked = [a for a in asked if not any(abs((a[0] - o.at).total_seconds()) < NEAR for o in r.own)]
    for a, b, what in asked: out.append((a, f"Sill asked for {what} It came at {say(b, False)}, {length((b - a).total_seconds())} after the ask"))
    for e in r.sill:
        if OWN.match(e.text): continue
        if every or not re.match(r"^(Capture started|Audio: (capturing|first minute)|Audio stopped)", e.text): out.append((e.at, "Sill: " + e.text[:200]))
    lines = [f"{say(at)}  {text}" for at, text in sorted(out, key=lambda o: o[0])]
    answered = [(s.answered - s.first).total_seconds() for s in whole if s.answered]
    old = [s for s in r.starts if not s.whole]
    lines.append("")
    if whole:
        lines.append(f"The service's own lines, from {say(r.first_whole)}: {len(whole)} starts ({sum(s.sound for s in whole)} with sound), {len(answered)} answered"
                     + (f", in {length(maclog.middle(answered))} as a rule and {length(max(answered))} at most" if answered else "") + f"; {len(r.stops)} stops, {len(slow)} held.")
    if old:
        gaps = [(s.began - s.made).total_seconds() for s in old if s.began and s.made]
        lines.append(f"{'Before that, only' if whole else 'Only'} the window server's lines inside it: {len(old)} streams made, {len(gaps)} started"
                     + (f", {length(maclog.middle(gaps))} after as a rule and {length(max(gaps))} at most" if gaps else "") + ".")
    if r.news: lines.append(f"Display changes the service heard of: {len(r.news)}, {length(max(0, maclog.middle([n[1] for n in r.news])))} after WindowManager as a rule, {length(max(n[1] for n in r.news))} at most.")
    lines.append(f"Held {length(HELD)} or longer: {len(held)}. Refused: {sum(s.refused for s in r.starts)}. Sill's log: {len(waits)} waits given up on, {len(asked)} late answers.")
    if r.own:
        took = [(o.answered - o.at).total_seconds() for o in r.own if o.answered]
        stops = sum(o.what.startswith("stop") for o in r.own)
        lines.append(f"Sill's own asks: {len(r.own) - stops} starts and {stops} stops; {len(took)} answered"
                     + (f", in {length(maclog.middle(took))} as a rule and {length(max(took))} at most" if took else "")
                     + f"; {sum(bool(o.failed) for o in r.own)} failed, {sum(o.over is None for o in r.own)} without an answer in this time.")
    if steps: lines += where(whole)
    return lines


def before_at(s, meaning):
    return next(at for at, i in s.steps if STEPS[i][1] == meaning)


def where(starts):
    """Each step of an answered start: how long after the step before it."""
    took = {}
    for s in starts:
        points = [(s.first, -1)] + s.steps
        if not s.answered: continue
        for a, b in zip(points, points[1:]): took.setdefault((b[1], s.sound), []).append((b[0] - a[0]).total_seconds())
    lines = ["", "A step, and how long after the one before it: as a rule, at most, how many"]
    for sound in (False, True):
        some = sorted(k for k in took if k[1] is sound)
        if some: lines.append("  a start with sound:" if sound else "  a start without sound:")
        for k in some: lines.append(f"    {STEPS[k[0]][1]:<40}{length(maclog.middle(took[k])):>8}{length(max(took[k])):>9}{len(took[k]):>6}")
    return lines


# MARK: The reader against a log made here

def selftest():
    import json
    zero, lines = maclog.datetime(2026, 1, 2, 3, 0, 0), []
    def add(ms, text, process="replayd", thread=1, pid=9, uid=501, sender="replayd"):
        at = zero + maclog.timedelta(milliseconds=ms)
        lines.append(json.dumps({"timestamp": at.strftime("%Y-%m-%d %H:%M:%S.%f") + "-0500", "eventMessage": text, "processImagePath": "/x/" + process,
                                 "senderImagePath": "/y/" + sender, "userID": uid, "processID": pid, "threadID": thread, "category": ""}))
    def sill(ms, text): lines.append("sill: " + (zero + maclog.timedelta(milliseconds=ms)).strftime("%Y-%m-%d %H:%M:%S.%f")[:-3] + " " + text)
    def made(ms, itself, thread, display=5, stream="0x77", **more):
        add(ms, f"-[SLContentFilter initWithDisplay:shareAll:]: self = 0x1, displayID = 0x{display:08x}, shareAll = NO", thread=thread, **more)
        add(ms + 1, f"-[SLContentStream initWithFilter:properties:]: self = {itself}, properties = <private>", thread=thread, **more)
        add(ms + 1, f"-[SLContentStream initWithFilter:properties:]: self = {itself}, stream = {stream}, filter = 0x1", thread=thread, **more)
    def start(ms, itself, one, two, sound=False, held=0, ends=True):
        add(ms, "-[SCStream startCaptureWithCompletionHandler:]:939 0x1", "Sill", pid=70)
        add(ms + 1, "-[RPConnectionManager startCapture:withContentFilter:]:1197", thread=90)
        add(ms + 2, TURN + "withContentFilter:]:1635", thread=one)
        add(ms + 20, "-[RPClient presentPrivacyAlertIfRequiredForStreamConfig:]:1493 skipping", thread=one)
        add(ms + 21, "-[RPConnectionManager startCapture:withContentFilter:]_block_invoke:1204 complete", thread=one)
        add(ms + 30, SECOND + "]:115", thread=two)
        made(ms + 40, itself, two)
        add(ms + 42, "-[SCCaptureSession hasScreenCaptureBackgroundMode:]:1332 clientProcessPID=70 hasScreenCapture=0", thread=two)
        add(ms + 43, f"-[SCCaptureSession updateAudioSessionConfigFromConfiguration:]:580 audioEnabled={int(sound)}", thread=two)
        if not ends: return
        add(ms + 60 + held, f"-[SLContentStream start:]: self = {itself}", thread=two)
        if sound: add(ms + 70 + held, "aqmeio@0x1, device 9 (AudioTap-1), AudioDeviceStart (err 0)", thread=two)
        add(ms + 100 + held, "-[RPClientProxy streamDidStartWithConfiguration:contentFilter:]:205", thread=two)
    made(0, "0xa0", 3); add(20, "-[SLContentStream start:]: self = 0xa0", thread=3); add(500, "-[SLContentStream stop:]: self = 0xa0", thread=4); add(501, "-[SLContentStream dealloc]: self = 0xa0", thread=4)
    made(1000, "0xa1", 3)                                                   # an older line's stream, held 58.6 s; another goes through meanwhile
    made(2000, "0xa2", 4); add(2003, "-[SLContentStream start:]: self = 0xa2", thread=4)
    add(3000, "display system state seed 7 -> 8", "WindowManager"); add(3000, "display system state seed 7 -> 8", "Sill")
    add(59000, "display system state seed 7 -> 8")
    add(59500, "display system state seed 8 -> 9", "WindowManager"); add(59512, "display system state seed 8 -> 9")
    add(59601, "-[SLContentStream start:]: self = 0xa1", thread=3)
    made(59700, "0xa3", 3, stream="0x0")                                    # refused
    made(59800, "0xa1", 3, uid=502, pid=8)                                  # the other account's
    sill(66000, "Could not start streaming the whole desktop: macOS’s screen capture didn’t answer a start in 5 s")
    sill(71000, "Capture: ScreenCaptureKit answered a start 5.0 s late; that stream was stopped.")
    sill(71001, "Capture: first frame 10×10")
    start(100000, "0xb0", 11, 12); start(101000, "0xb1", 11, 11, sound=True)
    start(102000, "0xb2", 12, 13, held=4000); start(110000, "0xb3", 13, 11, ends=False)
    add(103000, "-[RPConnectionManager stop:transactionID:streamData:]:1209"); add(103020, "-[RPClient stop:transactionID:]_block_invoke:1755 " + STOPPED)
    add(104000, "-[RPConnectionManager stop:transactionID:streamData:]:1209"); add(106500, "-[RPClient stop:transactionID:]_block_invoke:1755 " + STOPPED)
    add(105000, "0[outside of RPC]: system audio recording added", "WindowServer", uid=88); add(105000, "0[outside of RPC]: system audio recording added", "WindowServer", uid=88)
    add(107000, 'Process coreaudiod.796 ClientDied PreventUserIdleSystemSleep "com.apple.audio.AudioTap-956B6F5B-8265-44FE.context" age:00:01:03  id:1', "powerd", uid=0)
    add(111000, "-[RPConnectionManager startCapture:withContentFilter:]:1197", thread=90)
    # Another app's two starts, the second taken up before the first is allowed: each keeps its own.
    for ms, itself, one, two, display in ((112000, "0xc0", 21, 23, 61), (112001, "0xc1", 22, 24, 62)):
        add(ms, "-[RPConnectionManager startCapture:withContentFilter:]:1197", thread=90, pid=8); add(ms + 2, TURN + "withContentFilter:]:1635", thread=one, pid=8)
        add(ms + 100, SECOND + "]:115", thread=two, pid=8); made(ms + 200, itself, two, display=display, pid=8)
        add(ms + 210, "-[SCCaptureSession hasScreenCaptureBackgroundMode:]:1332 clientProcessPID=71 hasScreenCapture=0", thread=two, pid=8)
        add(ms + (3000 if display == 61 else 300), "-[RPClientProxy streamDidStartWithConfiguration:contentFilter:]:205", thread=two, pid=8)
    add(120000, "accepted client connection PID: 1", pid=8)
    # Sill's own lines: ask 4 goes with the first whole start; 5 failed; 6 stood; 7's line was left out; then another launch.
    window = "the picture of a window on Sill's display 5"
    sill(99999, f"Capture ask 4: start {window}."); sill(100100, "Capture ask 4: answered after 0.101 s.")
    sill(113000, "Capture ask 5: stop the sound of the whole Mac, display 5."); sill(113020, "Capture ask 5: failed after 0.020 s, com.x -3805 (stop the sound of the whole Mac, display 5).")
    sill(114000, f"Capture ask 6: restart {window}."); sill(115000, f"Capture ask 6: no answer yet after 1.000 s (restart {window})."); sill(116500, "Capture ask 6: answered after 2.500 s.")
    sill(116600, f"Capture ask 7: no answer yet after 1.000 s (stop {window})."); sill(116700, "Capture asks: 3 before this one not written (at most 30 a minute are).")
    sill(117000, f"Capture ask 4: stop {window}."); sill(117030, "Capture ask 4: answered after 0.030 s."); sill(117100, "Capture ask 9: answered after 0.030 s.")
    lines += ["not a line", '{"count": 3}']
    entries = maclog.ordered([x for x in (maclog.sill_entry(l[6:]) if l.startswith("sill: ") else maclog.mac_entry(l) for l in lines) if x])
    r = read([e for e in entries if e.process or wanted(e.text)], 501)
    said, full = told(r), told(r, every=True, steps=True)
    has = lambda text, among=said: any(text in line for line in among)
    whole = [s for s in r.starts if s.whole]
    return maclog.checked("capture-check/macos.py", [
        (len(r.starts) == 10, f"how many starts: {len(r.starts)}"),
        (len(whole) == 6 and [bool(s.answered) for s in whole] == [True, True, True, False, True, True], "which starts were answered"),
        ([s.sound for s in whole] == [False, True, False, False, False, False], "which had sound"),
        ([s.client for s in whole] == [70] * 4 + [71] * 2 and [bool(s.asked) for s in whole] == [True] * 4 + [False] * 2, "who asked"),
        ([(s.what, round((s.answered - s.first).total_seconds(), 3)) for s in whole[4:]] == [("display 61", 3.0), ("display 62", 0.3)], "two starts at once, each its own"),
        (all(s.arrived for s in whole), "when each arrived"),
        (has("HELD 58.6 s: a start of display 5, after “the window server's stream made” (03:00:01.001); then “the window server's stream started” at 03:00:59.601"), "a start held in the older lines"),
        (has("meanwhile 1 other start went through, the first at 03:00:02"), "what went through meanwhile"),
        (has("HELD 4.0 s: a start of display 5, asked by process 70, after “its sound setting read”"), "a start held in the whole lines"),
        (has("HELD 10.0 s: a start of display 5, asked by process 70, after “its sound setting read” (03:01:50.043); nothing more of it came"), "a start never answered"),
        (has("NEVER TAKEN UP"), "a start that only arrived"),
        (sum("REFUSED" in l for l in said) == 1, "a stream the window server did not make"),
        (has("HELD: a stop, done after 2.5 s") and not has("a stop: done"), "a stop held"),
        (has("a stop: done in 20 ms", full), "every stop with --all"),
        (has("the service heard of 1 display change up to 56.0 s after WindowManager had"), "display news that came late"),
        (has("01-02 03:01:01.000  Sill asked for a picture start; the late answer: that stream was stopped. It came at 03:01:11.000, 10.0 s after the ask"), "Sill's ask, worked out from its late answer"),
        (has("coreaudiod ENDED with sound tap 956B6F5B open, 63.0 s old"), "the sound service's end"),
        (sum("sound recording sign on" in l for l in full) == 1, "the sound sign, said twice, once"),
        (has("6 starts (1 with sound), 5 answered, in 300 ms as a rule and 4.1 s at most; 2 stops, 1 held."), "the counts of the whole lines"),
        (has("Before that, only the window server's lines inside it: 4 streams made, 3 started, 19 ms after as a rule and 58.6 s at most."), "the counts of the older lines"),
        (has("Held 1.0 s or longer: 4. Refused: 1. Sill's log: 1 waits given up on, 1 late answers."), "the end's counts"),
        (not has("first frame", full), "Sill's quiet lines stay out"),
        (len(r.own) == 5 and [s.ask for s in whole] == [4, None, None, None, None, None], "Sill's own asks, and the start that one goes with"),
        (has("01-02 03:01:53.000  FAILED: Sill's ask 5 to stop the sound of the whole Mac, display 5, after 20 ms: com.x -3805"), "an ask that failed"),
        (has("HELD 2.5 s: Sill's ask 6 to restart the picture of a window on Sill's display 5; answered at 03:01:56.500"), "an ask that stood"),
        (has("01-02 03:01:55.600  NO ANSWER: Sill's ask 7 to stop the picture of a window on Sill's display 5: nothing came of it in the 4.4 s"), "an ask without its answer, whose own line was left out"),
        (not has("Sill's ask 4 to") and has("Sill's ask 4 to stop the picture of a window on Sill's display 5: answered in 30 ms", full), "an ordinary ask with --all, its number used again by another launch"),
        (has("Sill: Capture asks: 3 before this one not written") and not has("Sill: Capture ask 6"), "what Sill left out"),
        (has("Sill's own asks: 2 starts and 3 stops; 3 answered, in 101 ms as a rule and 2.5 s at most; 1 failed, 1 without an answer in this time."), "their counts"),
        (has("a start of display 5, asked by process 70, Sill's ask 4: answered in 100 ms", full), "a start with Sill's number"),
        (has("    the sound device answered", full) and has("a start without sound:", full), "where the time goes"),
        (told(read([], 501)) == ["Nothing of a capture in either log for that time."], "an empty log"),
        (maclog.moment("2026-12-25 02:46").minute == 46 and maclog.length(372.5) == "6 min 12 s", "times"),
    ])


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    maclog.add_arguments(p)
    p.add_argument("--all", action="store_true"); p.add_argument("--steps", action="store_true")
    a = p.parse_args()
    if a.selftest: return selftest()
    print("\n".join(told(read(maclog.gather(a, PREDICATE, wanted), os.getuid() if a.uid is None else a.uid), a.all, a.steps)))
    return 0


if __name__ == "__main__": sys.exit(main())
