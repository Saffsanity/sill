#!/usr/bin/env python3
"""What the Mac's text focus and input did, read afterwards from macOS's own log and Sill's, on one clock with the device's record
of its keyboard (README.md here; docs/steps/2026-12-26-log-readers.md).

    python3 -I Scripts/keyboard-check/macos.py                 the last 15 minutes, as a timeline
    python3 -I Scripts/keyboard-check/macos.py --last 2h       or any time; --start "2026-12-26 02:20:00" --end "2026-12-26 02:21:00"
    python3 -I Scripts/keyboard-check/macos.py --device FILE   with the device's record (keyboard-flash.log of a development build)
    python3 -I Scripts/keyboard-check/macos.py --around 10     only the 10 s on each side of the record's marks
    python3 -I Scripts/keyboard-check/macos.py --counts        the counts alone
    python3 -I Scripts/keyboard-check/macos.py --save FILE     keep the lines read (macOS drops its own after some hours); --from FILE reads them
    python3 -I Scripts/keyboard-check/macos.py --selftest      the reader against a log made here (Tests/checks/mac-log)

A key is counted, never named: neither log says which it was. The reader lists facts and names no cause."""
import argparse
import os
import re
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import maclog  # noqa: E402
from maclog import length, middle, say  # noqa: E402

PREDICATE = " OR ".join([
    '(process == "launchservicesd" AND eventMessage BEGINSWITH "SETFRONT")',
    '(process == "WindowServer" AND category == "EventDelivery" AND (eventMessage BEGINSWITH "destinations for Keyboard event" OR eventMessage CONTAINS "] setRules:forPID("))',
    '(process == "CursorUIViewService" AND (eventMessage CONTAINS "setTextCursorIsActive:" OR eventMessage CONTAINS "CursorUIViewService.peer["))'])
FRONT = re.compile(r"^SETFRONT: pid=(\d+) .*foreground=(\d)")
RULE = re.compile(r"<keyboardFocus; ([^;<>]+?):0x[0-9a-f]+-0x[0-9a-f]+> -> <pid: (\d+)>")
THIEF = re.compile(r"<keyboardFocus; <keythief>> -> <pid: (\d+)>")
KEY = re.compile(r"^destinations for Keyboard event: \(<keyboardFocus; (.*?)\.(\d+)[;>]")
PEER = re.compile(r"activating connection.*CursorUIViewService\.peer\[(\d+)\]")
CURSOR = re.compile(r"setTextCursorIsActive:\]: (YES|NO)")
SILLS = re.compile(r"^(Text focus: |Client (connected|left)|Source: |Settings.*[Kk]eyboard)|^\[1s\] .*\bin\.(key|text|specialKey) \d")
# What Sill told a device, and since 2026-12-26 why (TextFocusWhy).
TOLD = re.compile(r"^Text focus: (editable|none|a tap in a text field)(?:: (.+))?$")
TYPED = re.compile(r"\bin\.(?:key|text|specialKey) (\d+)")
RECORD = re.compile(r"^(\d\d)-(\d\d) (\d\d):(\d\d):(\d\d)\.(\d{3}) (.*)$")
SETTLED = 0.1       # s: a field left for another is an off and an on this close together
NEAR = 1.0          # s: Sill looks every half second, and a few times after a click
MOVED = 1.5         # s: a change of macOS's this long before a word of Sill's goes with it
FLIP = 2.0          # s: told one thing, then the other
MANY = 24           # so many times are listed
PAIR = 2.0          # s: an event of both sides, by two clocks


def wanted(text):
    return bool(SILLS.search(text))


def record(path, year):
    """The device's record: (when, by its own clock; what). A refresh's line (`f …`) is Scripts/keyboard-record.py's."""
    with open(path, encoding="utf-8", errors="replace") as file: return recorded(file.read().split("\n"), year)


def recorded(lines, year):
    out = []
    for line in lines:
        found = RECORD.match(line)
        if not found or found[7].startswith("f "): continue
        month, day, hour, minute, second, milli = (int(found[i]) for i in range(1, 7))
        try: out.append((maclog.datetime(year, month, day, hour, minute, second, milli * 1000), found[7]))
        except ValueError: pass
    return out


def clocks(device, sill):
    """How far the device's clock is ahead of the Mac's: (at least, at most) in seconds, either None. What the Mac tells is
    heard after it was sent, and what the device does is heard of after it was done: each pair bounds it from one side."""
    def nearest(times, at):
        near = [t for t in times if abs((t - at).total_seconds()) <= PAIR]
        return min(near, key=lambda t: abs((t - at).total_seconds())) if near else None
    taps = [e.at for e in sill if e.text == "Text focus: a tap in a text field"]
    left = [e.at for e in sill if e.text.startswith("Client left")]
    most = [(at - m).total_seconds() for at, text in device if text.startswith("a text field on the Mac") for m in [nearest(taps, at)] if m]
    least = [(at - m).total_seconds() for at, text in device if text.startswith("scene") and text.endswith("in the background") for m in [nearest(left, at)] if m]
    return max(least) if least else None, min(most) if most else None, len(least) + len(most)


class Reading:
    def __init__(self):
        self.lines, self.names = [], {}                 # (when, whose, what)
        self.why = {}                                   # (when, the word): Sill's reason
        self.begin = self.first = None
        self.front, self.cursor, self.told, self.typed, self.keys, self.joined, self.sources = [], [], [], [], [], [], []


def read(entries, uid):
    r = Reading()
    peer, front, thief = None, None, None
    for e in entries:                                   # names first: a rule names a process after it came to the front
        for name, pid in RULE.findall(e.text) if e.process == "WindowServer" else []: r.names[int(pid)] = name
        key = KEY.match(e.text) if e.process == "WindowServer" else None
        if key: r.names[int(key[2])] = key[1]
    name = lambda pid: r.names.get(pid, f"process {pid}")
    for e in entries:
        r.begin = r.begin or e.at
        if not e.process:
            typed = sum(int(n) for n in TYPED.findall(e.text))
            if e.text.startswith("[1s]"): r.typed.append((e.at, typed)); continue
            told_ = TOLD.match(e.text)
            if told_:
                r.told.append((e.at, told_[1]))
                if told_[2]: r.why[(e.at, told_[1])] = told_[2]
            elif e.text.startswith("Client connected"): r.joined.append(e.at)
            elif e.text.startswith("Source: "): r.sources.append(e.at)
            r.lines.append((e.at, "Sill", f"told the device: {told_[1]}" + (f" ({told_[2]})" if told_[2] else "") if told_ else e.text[:160]))
            continue
        if e.process == "launchservicesd":
            found = FRONT.match(e.text)
            r.first = r.first or e.at
            if found and int(found[1]) != front:
                front = int(found[1]); r.front.append((e.at, front))
                r.lines.append((e.at, "Mac", f"in front: {name(front)}"))
        elif e.process == "WindowServer":
            key = KEY.match(e.text)
            r.first = r.first or e.at
            if key: r.keys.append((e.at, int(key[2]))); continue
            if not RULE.search(e.text): continue        # an app's own rules, not the window server's
            taken = THIEF.search(e.text)
            now = int(taken[1]) if taken else None
            if now != thief:
                r.lines.append((e.at, "Mac", f"the keyboard goes to {name(now)}, not to the app in front" if now else "the keyboard goes to the app in front again"))
                thief = now
        elif e.process == "CursorUIViewService" and (uid is None or e.uid == uid):
            found = PEER.search(e.text)
            if found: peer = int(found[1]); continue
            state = CURSOR.search(e.text)
            if state: r.first = r.first or e.at; r.cursor.append((e.at, state[1] == "YES", peer))
    # The cursor's state as it settles: off and on again in a moment is another field, said once, by when it first was so.
    state, i = None, 0
    while i < len(r.cursor):
        j = i
        while j + 1 < len(r.cursor) and (r.cursor[j + 1][0] - r.cursor[j][0]).total_seconds() < SETTLED: j += 1
        on, whose, k = r.cursor[j][1], r.cursor[j][2], j
        while k > i and r.cursor[k - 1][1] == on: k -= 1
        i = j + 1
        if (on, whose if on else None) == state: continue
        state = (on, whose if on else None)
        r.lines.append((r.cursor[k][0], "Mac", f"text cursor {'on, in ' + name(whose) if on and whose else 'on' if on else 'off'}"))
    # Keys, each a press and a release, as runs to one app.
    i = 0
    while i < len(r.keys):
        j = i
        while j + 1 < len(r.keys) and r.keys[j + 1][1] == r.keys[i][1] and (r.keys[j + 1][0] - r.keys[j][0]).total_seconds() < 3: j += 1
        a, b, count = r.keys[i][0], r.keys[j][0], j - i + 1
        sills = sum(n for at, n in r.typed if a <= at and (at - b).total_seconds() <= NEAR)
        r.lines.append((a, "Mac", f"{count} key event{'s' * (count > 1)} to {name(r.keys[i][1])}, until {say(b, False)}" + (f"; Sill typed in those seconds ({sills} of a device's messages)" if sills else "")))
        i = j + 1
    return r


def waits(r):
    """From macOS's cursor coming on to Sill's word of it: (each wait, how many words had no such line before them)."""
    ons = [at for at, on, _ in r.cursor if on]
    out, alone = [], 0
    for at, what in r.told:
        if what != "editable": continue
        before = [(at - on).total_seconds() for on in ons if 0 <= (at - on).total_seconds() <= NEAR]
        if before: out.append(max(before))
        elif r.first and r.first <= at: alone += 1
    return out, alone


def flips(r):
    """A device that joins is told what is so at once, before Sill has looked: that word is not counted as the first of two."""
    greeting = lambda at: any(0 <= (at - j).total_seconds() <= SETTLED for j in r.joined)
    states = [(at, what) for at, what in r.told if what in ("editable", "none") and not greeting(at)]
    return [(a[0], a[1], b[1], (b[0] - a[0]).total_seconds()) for a, b in zip(states, states[1:]) if a[1] != b[1] and (b[0] - a[0]).total_seconds() <= FLIP]


def against(r):
    """Sill's "none" while macOS's own text cursor was on, with nothing of macOS's to go with it: (when, how long until
    "editable" again or None, the app). Which of the two was right neither log says."""
    out = []
    for at, what in r.told:
        if what != "none" or not r.first or at < r.first: continue
        lately = lambda times: any(0 <= (at - t).total_seconds() <= MOVED for t in times)
        if lately(r.joined) or lately(r.sources) or lately(t for t, _ in r.front) or lately(t for t, on, _ in r.cursor if not on): continue
        before = [c for c in r.cursor if c[0] <= at]
        if not before or not before[-1][1]: continue
        back = next(((t - at).total_seconds() for t, word in r.told if t > at and word != "none"), None)
        out.append((at, back if back is not None and back <= FLIP else None, r.names.get(before[-1][2])))
    return out


def reasons(r, word):
    """Sill's reasons for a word, the one it gave most first: (how often, the reason without how long it had been so)."""
    many = {}
    for (at, what), why in r.why.items():
        if what == word: short = re.split(r"; (?:so for|\d+ looks? before|last found)", why)[0]; many[short] = many.get(short, 0) + 1
    return sorted(((n, why) for why, n in many.items()), key=lambda m: (-m[0], m[1]))


def told(r, device=(), around=None, counts=False):
    if r.begin is None and not device: return ["Nothing of the keyboard in either log for that time."]
    out, lines, marks = list(r.lines), [], []
    if device:
        least, most, pairs = clocks(device, [maclog.Entry(at, ("Text focus: " + what)) for at, what in r.told] + [maclog.Entry(at, text) for at, who, text in r.lines if who == "Sill" and text.startswith("Client left")])
        if least is not None and most is not None and least > most: lines.append(f"The two clocks: {pairs} pairs of events do not agree (at least {least * 1000:.0f} ms, at most {most * 1000:.0f} ms); the device's times stand as they are."); ahead = 0.0
        elif pairs:
            known = [b for b in (least, most) if b is not None]
            ahead = sum(known) / len(known)
            lines.append("The device's clock less the Mac's: " + (f"between {least * 1000:.0f} and {most * 1000:.0f} ms" if len(known) == 2 else f"at {'least' if most is None else 'most'} {known[0] * 1000:.0f} ms") + f" ({pairs} pairs of events); its times below are moved by {-ahead * 1000:.0f} ms, onto the Mac's.")
        else: ahead = 0.0; lines.append("No event on both sides to match the clocks by: the device's times stand as they are.")
        for at, text in device:
            at -= maclog.timedelta(seconds=ahead)
            if text.startswith("MARK"): marks.append(at)
            if re.match(r"report (Did|WillChange)", text): continue      # the show or the hide beside it says the same
            out.append((at, "DEVICE", text[:170]))
    out.sort(key=lambda o: o[0])
    if around is not None:
        out = [o for o in out if any(abs((o[0] - m).total_seconds()) <= around for m in marks)]
        if not marks: lines.append("The record holds no MARK in this time.")
    if not counts: lines += [f"{say(at)}  {who:<7}{text}" for at, who, text in out]
    lines.append("")
    took, alone = waits(r)
    lines.append(f"macOS's lines reach back to {say(r.first)}." if r.first else "macOS's log holds no line of the keyboard for this time any more: only Sill's.")
    if r.first:
        ons = sum(on for _, on, _ in r.cursor)
        lines.append(f"The app in front changed {len(r.front)} times. macOS's text cursor: on {ons}, off {len(r.cursor) - ons}. {len(r.keys)} key events; Sill typed in {sum(n > 0 for _, n in r.typed)} seconds.")
    n = lambda what: sum(w == what for _, w in r.told)
    lines.append(f"Sill told a device: editable {n('editable')}, none {n('none')}, a tap in a text field {n('a tap in a text field')}.")
    if took or alone: lines.append(f"“Editable” after macOS's cursor came on: {len(took)} times" + (f", {length(middle(took))} after as a rule, {length(max(took))} at most" if took else "") + f"; with no such line in the second before: {alone}.")
    still = against(r)
    if r.first:
        brief = [b for b in still if b[1] is not None]
        lines.append(f"“None” while macOS's cursor was on and nothing of macOS's had moved: {len(still)}, with “editable” or a tap again within {length(FLIP)}: {len(brief)}" + ("." if not still else ": " + ", ".join(
            say(at) + (f" (back after {length(back)}" if back is not None else " (not back") + (f", {app}" if app else "") + (f"; {r.why[(at, 'none')]}" if (at, "none") in r.why else "") + ")" for at, back, app in still[:MANY]) + ("…" if len(still) > MANY else "")))
    for word in ("none", "editable"):
        why = reasons(r, word)
        if why: lines.append(f"Why Sill said “{word}”: " + "; ".join(f"{n} × {text}" for n, text in why[:MANY]) + ("; …" if len(why) > MANY else "") + ".")
    turned = flips(r)
    lines.append(f"One word and then the other within {length(FLIP)}: {len(turned)}" + ("." if not turned else ": " + ", ".join(f"{say(at)} {a} → {b} after {length(s)}" for at, a, b, s in turned[:MANY]) + ("…" if len(turned) > MANY else "")))
    return lines


# MARK: The reader against a log made here

def selftest():
    import json
    zero, lines = maclog.datetime(2026, 1, 2, 3, 0, 0), []
    stamp = lambda ms: (zero + maclog.timedelta(milliseconds=ms)).strftime("%Y-%m-%d %H:%M:%S.%f")
    def add(ms, process, text, uid=501, category="EventDelivery"):
        lines.append(json.dumps({"timestamp": stamp(ms) + "-0500", "eventMessage": text, "processImagePath": "/x/" + process, "senderImagePath": "/y/z",
                                 "userID": uid, "processID": 1, "threadID": 1, "category": category}))
    sill = lambda ms, text: lines.append("sill: " + stamp(ms)[:-3] + " " + text)
    front = lambda ms, pid, old: add(ms, "launchservicesd", f"SETFRONT: pid={pid} asn=0x-0x1 foreground=1 oldFrontPid={old} oldFrontASN=0x-0x2", uid=0)
    def rules(ms, name, pid, thief=None):
        steal = f"[630-9]; <keyboardFocus; <keythief>> -> <pid: {thief}>; reason: outbound to keyThief,\n    " if thief else ""
        add(ms, "WindowServer", f"[<keyboardFocus> 0x79] setRules:forPID(630) generation: 7: [\n    {steal}[630-3]; <keyboardFocus; {name}:0x0-0x1a> -> <pid: {pid}>; reason: frontmost PSN --> outbound target,\n    [630-2]; <keyboardFocus; <frontmost>> -> <token: {name}:0x0-0x1a; pid: 630>; reason: frontmost PSN]", uid=88)
    key = lambda ms, name, pid: add(ms, "WindowServer", f"destinations for Keyboard event: (<keyboardFocus; {name}.{pid}; token: viewbridge-key-window>)", uid=88)
    def cursor(ms, on, pid=None, uid=501):
        if pid: add(ms - 5, "CursorUIViewService", f"[0x1] activating connection: mach=false listener=false peer=true name=com.apple.TextInputUI.xpc.CursorUIViewService.peer[{pid}].0x1", uid)
        add(ms, "CursorUIViewService", f"-[TUICursorUIViewService setTextCursorIsActive:]: {'YES' if on else 'NO'}", uid)
    front(0, 11, 10); rules(2, "Some Notes 2.0", 11)
    cursor(1000, True, 11); cursor(1050, True); sill(1090, "Text focus: editable")
    sill(1500, "Text focus: a tap in a text field: what has the keyboard takes text (AXTextArea, its value can be set); the tap is on it")
    for ms in (2000, 2060, 2500, 2560): key(ms, "Some Notes 2.0", 11)
    sill(2900, "[1s] cap.complete 4  in.key 2  in.pointer 3  in.text 1 · 1 client")
    cursor(5000, False); cursor(5040, True, 11)                              # another field of the same app
    cursor(6000, False); sill(6400, "Text focus: none"); sill(7000, "Text focus: editable")
    cursor(20000, True, 12); sill(22000, "Text focus: none: what has the keyboard takes no text (AXGroup, its value can't be set); so for 130 ms"); sill(22300, "Text focus: editable"); front(24000, 11, 12); sill(24100, "Text focus: none")
    cursor(30000, False); sill(33000, "Text focus: none: what has the keyboard takes no text (AXGroup, its value can't be set); so for 500 ms; 2 looks before it had no answer in time")                    # no more than macOS says
    cursor(6500, True, 99, uid=502)                                          # the other account's
    rules(8000, "Some Notes 2.0", 11, thief=12); rules(8200, "Some Notes 2.0", 11)
    add(8100, "WindowServer", "[<keyboardFocus> 0x79] setRules:forPID(11) generation: 8: []", uid=88)          # an app's own rules
    front(8300, 12, 11); front(8301, 12, 11)
    key(9000, "Search.app", 12)
    sill(11000, "Client connected: x"); sill(11050, "Text focus: none: a device begins to ask; nothing is found yet"); sill(11300, "Text focus: editable"); sill(11900, "Text focus: none")
    sill(12000, "Client left: x"); sill(12001, "Streaming the whole desktop")
    device = recorded(["==== Sill opened", "01-02 03:00:01.560 a text field on the Mac: automatic → own; make it the person's",
                       "01-02 03:00:01.700 report WillChangeFrame: begin 0,0 0×0", "01-02 03:00:01.701 report WillShow: begin 0,0 0×0, end 0,428 951×241, 383 ms",
                       "01-02 03:00:05.000 f 12.0 #3 | a=b", "01-02 03:00:11.000 MARK 1 (uptime 12.5)", "01-02 03:00:11.980 scene (951×669): in the background", "13-45 99:00:00.000 no"], 2026)
    entries = maclog.ordered([x for x in (maclog.sill_entry(l[6:]) if l.startswith("sill: ") else maclog.mac_entry(l) for l in lines) if x])
    r = read([e for e in entries if e.process or wanted(e.text)], 501)
    said, near = told(r, device), told(r, device, around=0.01)
    has = lambda text, among=said: any(text in line for line in among)
    count = lambda text: sum(text in line for line in said)
    return maclog.checked("keyboard-check/macos.py", [
        (has("03:00:00.000  Mac    in front: Some Notes 2.0"), "an app's name with a dot and a space"),
        (count("in front: ") == 3 and has("in front: Search.app"), "each app in front once"),
        (count("text cursor on, in Some Notes 2.0") == 1 and count("text cursor on, in Search.app") == 1 and count("text cursor off") == 2, "the cursor on once through two fields, then off"),
        (has("03:00:01.000  Mac    text cursor on") and has("03:00:06.000  Mac    text cursor off"), "when the cursor first was so"),
        (not has("process 99"), "the other account's cursor stays out"),
        (has("4 key events to Some Notes 2.0, until 03:00:02.560; Sill typed in those seconds (3 of a device's messages)"), "a run of keys, and Sill's among them"),
        (has("1 key event to Search.app, until 03:00:09.000") and not has("Search.app, until 03:00:09.000;"), "a key that was not Sill's"),
        (has("the keyboard goes to Search.app, not to the app in front") and has("03:00:08.200  Mac    the keyboard goes to the app in front again"), "the keyboard taken from the app in front"),
        (has("Sill   told the device: a tap in a text field (what has the keyboard takes text (AXTextArea, its value can be set); the tap is on it)"), "Sill's own word and why"),
        (has("03:00:01.090  Sill   told the device: editable") and not has("editable ("), "a word of a Sill that gives no reason"),
        (has("Why Sill said “none”: 2 × what has the keyboard takes no text (AXGroup, its value can't be set); 1 × a device begins to ask; nothing is found yet.") and not has("Why Sill said “editable”"), "how often each reason"),
        (not has("Streaming the whole desktop"), "Sill's other lines stay out"),
        (has("less the Mac's: between -20 and 60 ms (2 pairs of events); its times below are moved by -20 ms"), "the two clocks, bounded from both sides"),
        (has("03:00:01.681  DEVICE report WillShow") and not has("WillChangeFrame"), "the device's report on the Mac's clock, once"),
        (not has("f 12.0") and has("DEVICE MARK 1"), "a mark, and no refresh"),
        (len([l for l in near if l.startswith("01-02")]) == 1, "the time round a mark alone"),
        (has("macOS's text cursor: on 4, off 3. 5 key events; Sill typed in 1 seconds."), "the counts"),
        (has("editable 4, none 6, a tap in a text field 1."), "what the device was told"),
        (has("came on: 1 times, 90 ms after as a rule, 90 ms at most; with no such line in the second before: 3."), "how long after macOS Sill said it"),
        (has("within 2.0 s: 4: 01-02 03:00:06.400 none → editable after 600 ms, 01-02 03:00:11.300 editable → none after 600 ms, 01-02 03:00:22.000 none → editable after 300 ms, 01-02 03:00:22.300 editable → none after 1.8 s"), "a word and then the other, the one at a connection aside"),
        (has("had moved: 1, with “editable” or a tap again within 2.0 s: 1: 01-02 03:00:22.000 (back after 300 ms, Search.app; what has the keyboard takes no text (AXGroup, its value can't be set); so for 130 ms)"), "none, against macOS's cursor"),
        (has("macOS's lines reach back to 01-02 03:00:00.000."), "how far back macOS's lines go"),
        (clocks([(zero, "a text field on the Mac: x")], [maclog.Entry(zero + maclog.timedelta(seconds=9), "Text focus: a tap in a text field")])[2] == 0, "no pair out of reach"),
        (has("No event on both sides", told(r, device[2:3])), "a record with nothing to match"),
        (has("do not agree", told(r, [(zero + maclog.timedelta(milliseconds=1000), "a text field on the Mac"), (zero + maclog.timedelta(milliseconds=12100), "scene: in the background")])), "clocks that do not agree"),
        (told(read([], 501)) == ["Nothing of the keyboard in either log for that time."], "an empty log"),
        (len(told(r, counts=True)) < 9, "the counts alone"),
    ])


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    maclog.add_arguments(p)
    p.add_argument("--device", metavar="FILE"); p.add_argument("--around", type=float, metavar="SECONDS"); p.add_argument("--counts", action="store_true")
    a = p.parse_args()
    if a.selftest: return selftest()
    if a.around is not None and not a.device: raise SystemExit("--around goes with --device: the marks are in the device's record")
    entries = maclog.gather(a, PREDICATE, wanted)
    begin, end = (entries[0].at, entries[-1].at) if a.kept and not a.start and entries else maclog.span(a)
    slack = maclog.timedelta(seconds=PAIR)
    device = [d for d in record(a.device, end.year) if begin - slack <= d[0] <= end + slack] if a.device else []
    print("\n".join(told(read(entries, os.getuid() if a.uid is None else a.uid), device, a.around, a.counts)))
    return 0


if __name__ == "__main__": sys.exit(main())
