#!/usr/bin/env python3
"""TEST ONLY (docs/steps/2026-12-21-text-focus.md): Keyboard for Text Fields end to end on the Mac's side (kind 64). One
synthetic CLI host on loopback (the software encoder, no router, no screen, this Mac's own lock ignored) with a made-up app
of text fields on its test pattern (SILL_TEST_TEXT_FOCUS: nothing of this Mac's focus is read, nothing is posted), a scripted
pointer so clicks land, and a lock file for the locked part. Test clients (sillclient.py) click with kind 8:

  a  says textFocus 1 and clicks: in a field, in it again, on nothing, in a password field, on a read-only one, in one of an
     app that says nothing; its switch off (nothing more, whatever it clicks) and on again (what is so now, then a tap)
  b  says textFocus 1 and never clicks: the states, never a tap
  c  says nothing of textFocus (every device before): no kind 64 at all, though it clicks in a field
  d  while the Mac is locked: nothing of it; after the unlock, the state afresh

The app moves the cursor to a field by itself once: the state for a and b, a tap for nobody. One verdict per promise; the
host is killed at the end.

    Scripts/focus-check/live.py OUT

Needs .build/release/SillHost. Exits 1 when a verdict fails."""
import json, os, re, signal, subprocess, sys, threading, time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
HOST = os.path.join(ROOT, ".build/release/SillHost")
CLIENT = os.path.join(ROOT, "Scripts/sillclient.py")
BASE_ENV = {"SILL_TEST_LOOPBACK": "1", "SILL_TEST_SOFTWARE_ENCODER": "1", "SILL_TEST_NO_ROUTER": "1", "SILL_TEST_NO_SCREEN": "1",
            "SILL_TEST_LOCK_IGNORE_MAC": "1"}
# The made-up fields, as fractions of the picture.
FIELDS = "field 0.1,0.1,0.4,0.05;password 0.1,0.3,0.4,0.05;readonly 0.1,0.5,0.4,0.05;silent 0.1,0.7,0.4,0.05"
FIELD, PASSWORD, READONLY, SILENT, NOTHING = "0.2,0.12", "0.2,0.32", "0.2,0.52", "0.2,0.72", "0.8,0.9"
TEXT, SECURE, NONE = {"editable": True, "secure": False}, {"editable": True, "secure": True}, {"editable": False, "secure": False}
verdicts = []


def tap(state): return dict(state, tap=True)


def verdict(ok, what):
    verdicts.append((ok, what))
    print(("ok   " if ok else "FAIL ") + what, flush=True)


class Host:
    def __init__(self, out, name, fields, lock=None):
        self.log = os.path.join(out, name + "-host.log")
        path = os.path.join(out, "pointer"); open(path, "w").write("0 756 474\n")
        env = dict(os.environ); env.update(BASE_ENV); env["SILL_TEST_POINTER_PATH"] = path; env["SILL_TEST_TEXT_FOCUS"] = fields
        env["SILL_TEST_INPUT_LOG"] = "1"
        if lock: env["SILL_TEST_LOCKED_FILE"] = lock
        self.began = time.time()
        self.p = subprocess.Popen(["nice", "-n", "10", HOST, "--synthetic"], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=env,
                                  start_new_session=True, text=True, bufsize=1)
        self.lines = []
        self.reader = threading.Thread(target=lambda: [self.lines.append(l.rstrip("\n")) for l in self.p.stdout], daemon=True); self.reader.start()
        self.port = None
        for _ in range(100):
            time.sleep(0.1)
            r = subprocess.run(["lsof", "-nP", "-a", "-p", str(self.p.pid), "-iTCP", "-sTCP:LISTEN"], capture_output=True, text=True)
            if re.findall(r"(\*|\[::\]|0\.0\.0\.0):(\d+) \(LISTEN\)", r.stdout): self.end(); raise SystemExit("a listener not on loopback")
            ports = re.findall(r"127\.0\.0\.1:(\d+) \(LISTEN\)", r.stdout)
            if ports: self.port = ports[0]; break
        if self.port is None: self.end(); raise SystemExit("no listening port")

    def end(self):
        if self.p.poll() is None:
            os.killpg(self.p.pid, signal.SIGTERM)
            try: self.p.wait(3)
            except subprocess.TimeoutExpired: os.killpg(self.p.pid, signal.SIGKILL); self.p.wait()
        self.reader.join(2)
        open(self.log, "w").write("\n".join(self.lines) + "\n")


def client(out, name, port, seconds, *args, select="desktop"):
    """A client in the background; `.result()` gives what it heard of kind 64, [[seconds, JSON]], and its whole output."""
    f = open(os.path.join(out, name + ".log"), "w")
    p = subprocess.Popen([sys.executable, "-I", CLIENT, port, str(seconds), select, *args], stdout=f, stderr=subprocess.STDOUT,
                         text=True, env={**os.environ, **BASE_ENV})

    def result():
        p.wait(timeout=90); f.close()
        text = open(f.name).read()
        m = re.search(r"^TEXTFOCUS (.*)$", text, re.M)
        return (json.loads(m.group(1)) if m else []), text
    p.result = result
    return p


def between(heard, lo, hi): return [j for t, j in heard if lo <= t < hi]


def session(out):
    # The app moves the cursor to the field by itself at 21 s of its own clock, and away at 23 s.
    host = Host(out, "session", FIELDS + ";@21 1;@23 0")
    try:
        lag = time.time() - host.began      # how far the host's clock is ahead of the clients'
        b = client(out, "b", host.port, 26, "--text-focus")
        time.sleep(0.5)
        a = client(out, "a", host.port, 25, "--text-focus", "--no-select",
                   f"--tap={FIELD}@2", f"--tap={FIELD}@4", f"--tap={NOTHING}@5.5", f"--tap={PASSWORD}@7", f"--tap={READONLY}@8.5",
                   f"--tap={SILENT}@10.5", f"--tap={NOTHING}@13", "--text-focus-off@14.5", f"--tap={FIELD}@15", "--text-focus-on@16.5",
                   f"--tap={FIELD}@17.5", f"--tap={NOTHING}@19")
        c = client(out, "c", host.port, 6, "--no-select", f"--tap={FIELD}@3")
        (heardA, textA), (heardB, _), (heardC, textC) = a.result(), b.result(), c.result()
    finally:
        host.end()
    print("a heard", json.dumps(heardA)); print("b heard", json.dumps(heardB)); print("c heard", json.dumps(heardC))
    verdict("textFocus=2" in textA, "the window list says textFocus 2")
    verdict(between(heardA, 0, 2) == [NONE], "a device that takes it hears what is so as it joins: no field")
    w = between(heardA, 2, 4)
    verdict(w == [tap(TEXT)], f"its click in a field: a tap, once ({w})")
    first = next((t for t, j in heardA if j.get("tap")), 99)
    verdict(2.1 <= first <= 2.6, f"within half a second of the click, the app's own 0.1 s among it ({first:.2f} s for a click at 2 s)")
    w = between(heardA, 4, 5.5)
    verdict(w == [tap(TEXT)], f"its click in the field that has the cursor already: a tap again ({w})")
    w = between(heardA, 5.5, 7)
    verdict(w == [NONE], f"its click on nothing: the cursor left, no tap ({w})")
    w = between(heardA, 7, 8.5)
    verdict(w == [tap(SECURE)], f"in a password field: a tap, and that it is one ({w})")
    w = between(heardA, 8.5, 10.5)
    verdict(w == [NONE], f"on a read-only one: no field, no tap ({w})")
    w = between(heardA, 10.5, 13)
    verdict(w == [tap(TEXT)], f"in the text of an app that says nothing: a tap, by the Mac's text cursor ({w})")
    silent = next((t for t, j in heardA if t >= 10.5 and j.get("tap")), 99)
    verdict(12.1 <= silent <= 12.6, f"once the app had its time to say more ({silent:.2f} s for a click at 10.5 s)")
    w = between(heardA, 13, 14.5)
    verdict(w == [NONE], f"and a click elsewhere in it takes the cursor away ({w})")
    w = between(heardA, 14.5, 16.5)
    verdict(w == [], f"its switch off: nothing more, though it clicks in a field ({w})")
    w = between(heardA, 16.5, 17.5)
    verdict(w == [TEXT], f"on again: what is so now, the cursor in the field ({w})")
    w = between(heardA, 17.5, 19)
    verdict(w == [tap(TEXT)], f"and its click there is a tap again ({w})")
    states = [j for _, j in heardB]
    verdict(all("tap" not in j for j in states), "a device that did not click never hears a tap")
    # The last two are the app's own moves; the one before them is a's click while its switch is off: the cursor moves all the same.
    verdict(states == [NONE, TEXT, NONE, SECURE, NONE, TEXT, NONE, TEXT, NONE, TEXT, NONE], f"it hears each state once ({states})")
    own = [(t, j) for t, j in heardB if t + lag >= 20.5]
    verdict([j for _, j in own] == [TEXT, NONE], f"the app moving the cursor by itself: the state for every device ({own})")
    verdict(not any(j.get("tap") for t, j in heardA if t >= 19), "and a tap for nobody")
    verdict(heardC == [] and "textfocus" not in textC.replace("textFocus=", ""), "a device that does not say it takes it gets no kind 64, though it clicks in a field")
    verdict(any("made-up field" in l for l in host.lines), "the host said its fields are made up")


def locked(out):
    lock = os.path.join(out, "locked"); open(lock, "w").write("0\n")
    host = Host(out, "locked", FIELDS, lock=lock)
    try:
        d = client(out, "d", host.port, 14, "--text-focus", f"--tap={FIELD}@2", f"--tap={FIELD}@6", f"--tap={FIELD}@12")
        time.sleep(4); open(lock, "w").write("1\n"); time.sleep(4); open(lock, "w").write("0\n")
        heard, _ = d.result()
    finally:
        host.end()
    print("d heard", json.dumps(heard))
    verdict(tap(TEXT) in between(heard, 2, 4), "before the lock: a tap")
    w = between(heard, 4.6, 8)
    verdict(w == [], f"while the Mac is locked: nothing, though it clicks ({w})")
    w = between(heard, 8, 14)
    verdict(w and "tap" not in w[0] and w[-1] == tap(TEXT), f"unlocked: the state afresh, then a tap again ({w})")


def corrections(out):
    """Autocorrect and Suggestions (docs/steps/2026-12-27-ios-suggestions.md): the kind of place, only to the device that asks,
    and a checked correction, typed only where what stands before the cursor is what the device typed."""
    fields = "field 0.1,0.1,0.4,0.05;mends 0.1,0.3,0.4,0.05;code 0.1,0.5,0.4,0.05;search 0.1,0.7,0.4,0.05;password 0.6,0.1,0.3,0.05"
    host = Host(out, "corrections", fields)
    def typed(text, at): return "--input=" + json.dumps({"text": {"_0": text}}) + f"@{at}"
    def correct(after, back, text, otherwise, at):
        return "--correct=" + json.dumps({"after": after, "backspaces": back, "text": text, "otherwise": otherwise}) + f"@{at}"
    try:
        other = client(out, "f", host.port, 16, "--text-focus")
        time.sleep(0.5)
        e = client(out, "e", host.port, 15, "--text-focus", "--no-select", "--text-places@1", f"--tap={FIELD}@2",
                   typed("I saw teh", 3), correct(" teh", 2, "he ", " ", 3.01), typed("cat", 3.02),       # straight behind the keys
                   correct(" dog", 3, "og ", ".", 4.5), typed("!", 4.51),                                 # something else stands there
                   "--tap=0.2,0.32@6", typed("teh ", 7), correct("teh ", 3, "he ", "", 8),                # the app corrected it first
                   "--tap=0.2,0.52@9.5", "--tap=0.2,0.72@11", "--tap=0.7,0.12@12.5")
        (heard, text), (heardOther, _) = e.result(), other.result()
    finally:
        host.end()
    print("e heard", json.dumps(heard)); print("f heard", json.dumps(heardOther))
    backs = sum("Test input: key 51 down" in l for l in host.lines)
    verdict("textFocus=2" in text, "the window list says textFocus 2")
    w = between(heard, 2, 3)
    verdict(w == [dict(tap(TEXT), place="text", empty=True)], f"its click in an empty field: writing, and empty ({w})")
    w = between(heard, 3, 6)
    verdict(w == [dict(TEXT, place="text")], f"once something is written: no longer empty, once ({w})")
    drops = [float(t) for t in re.findall(r'kind 56 at ([0-9.]+)s: \{"dropped":0\}', text)]
    verdict(len(drops) == 2 and 4.7 <= drops[0] <= 5 and 8.2 <= drops[1] <= 8.5, f"the first correction is typed, the two whose word is gone are not, said within 0.3 s ({drops})")
    verdict(backs == 2, f"two backspaces in all: nothing taken back for a correction that was dropped ({backs})")
    kinds = [next((j.get("place") for _, j in heard if lo <= _ < lo + 1.4 and j.get("tap")), "none said") for lo in (9.5, 11)]
    verdict(kinds == ["code", "search"], f"in code and in a search box: their kinds ({kinds})")
    w = between(heard, 12.5, 15)
    verdict(w and w[0] == tap(SECURE), f"in a password field: that it is one, and no kind ({w})")
    verdict(all("place" not in j and "empty" not in j for _, j in heardOther) and len(heardOther) > 2, "a device that did not ask hears no kind")
    states = [j for _, j in heardOther]
    verdict(all(a != b for a, b in zip(states, states[1:])), f"nor a state again because the kind changed ({states})")


def picks(out):
    """Word Suggestions (docs/steps/2026-12-28-tap-suggestions-mac.md): a word picked on the device, put in by the Mac after a look:
    the field's own completion goes first, a second edit straight behind waits its turn, a letter typed at the Mac itself (by
    the host's own clock, at 10 s) stops it, and a field that cannot be read takes it unchecked."""
    fields = "completes 0.1,0.1,0.4,0.05;field 0.1,0.3,0.4,0.05;silent 0.1,0.7,0.4,0.05;+10 p"
    host = Host(out, "picks", fields)
    def typed(text, at): return "--input=" + json.dumps({"text": {"_0": text}}) + f"@{at}"
    def pick(after, back, text, at, **more):
        return "--correct=" + json.dumps(dict({"after": after, "backspaces": back, "text": text, "blind": True}, **more)) + f"@{at}"
    def backs(): return sum("Test input: key 51 down" in l for l in host.lines)
    counts = {}
    try:
        g = client(out, "g", host.port, 20, "--text-focus", f"--tap={FIELD}@2", typed("hel", 3), pick("hel", 2, "at ", 4),
                   pick("hat ", 1, "", 4.01), typed(",", 4.02),                         # a comma straight behind it closes up
                   "--tap=0.2,0.32@6", typed("hel", 7), pick("hel", 1, "llo ", 13.5),   # a letter came at the Mac meanwhile
                   "--tap=0.2,0.72@15", typed("hel", 16), pick("hel", 1, "llo ", 17), pick("hel", 1, "llo ", 18, blind=False))
        began = time.time()
        for name, at in (("bar", 5.5), ("note", 14.5)):
            time.sleep(max(0, began + at - time.time())); counts[name] = backs()
        heard, text = g.result()
    finally:
        host.end()
    counts["all"] = backs()
    print("g heard", json.dumps(heard)); print("backspaces", counts)
    verdict("dictatedBreaks=3" in text, "the window list says dictatedBreaks 3")
    verdict(counts["bar"] == 4, f"in an address bar: one backspace for its completion, two for the letters, one for the comma behind it ({counts['bar']})")
    drops = [float(t) for t in re.findall(r'kind 56 at ([0-9.]+)s: \{"dropped":0\}', text)]
    verdict(counts["note"] == counts["bar"] and any(13.7 <= t <= 14 for t in drops), f"a letter typed at the Mac: nothing taken back, and said so ({counts['note']}, {drops})")
    verdict(counts["all"] == counts["note"] + 1, f"a field that cannot be read: typed unchecked when picked, not as a correction ({counts['all']})")
    verdict(len(drops) == 2 and 18 <= drops[-1] <= 18.3, f"two noes in all, the last at once ({drops})")


def main(out):
    os.makedirs(out, exist_ok=True)
    corrections(out)
    picks(out)
    session(out)
    locked(out)
    bad = [w for ok, w in verdicts if not ok]
    print(f"{len(verdicts) - len(bad)} of {len(verdicts)} verdicts" + ("" if not bad else "; FAILED: " + "; ".join(bad)))
    return 1 if bad else 0


if __name__ == "__main__":
    if len(sys.argv) != 2: raise SystemExit(__doc__)
    sys.exit(main(os.path.abspath(sys.argv[1])))
