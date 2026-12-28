#!/usr/bin/env python3
"""TEST ONLY (docs/steps/2026-12-21-fix-071-keys-2.md; issues #481, #482, #549 and #513): what a device's pointer and hardware
keyboard are on a test host, as it would post them. Synthetic CLI hosts on loopback (the software encoder, no router, no
screen, this Mac's own lock ignored: never this Mac's screen, encoder, keyboard, pointer or input source) with the dry
run's input log (SILL_TEST_INPUT_LOG), a scripted pointer so a test client's input lands, and input sources of their own
(SILL_TEST_INPUT_SOURCES). A test client (sillclient.py) sends what a device sends: a hover and a drag, ⌃←, right ⌥Space
as ⌘Space, Hyper K, and the iPad's keyboard switched to English and to Chinese, with what is typed right behind each; then,
in each of Caps Lock's four choices, a P held for a second and a half after a Caps Lock that made capitals and after a
switch to English, as the scripted iPad of Tests/checks/keyboard-switch sends it, and as it did before (#534's wait), with
how often the host repeated it; and a sideways swipe with its coast, as the fingers go and with
Reverse Scrolling (issue #334). One verdict per rule; each host is killed at the end; nothing is posted and nothing of this
Mac's is changed.

    Scripts/keyboard-check/live.py OUT [part…]      (parts: pointer, keys, switch, select, held, swipe; all when none is named)

Needs .build/release/SillHost, and for `held` the check's binary (Tests/checks/keyboard-switch/run.sh builds it). Exits 1
when a verdict fails."""
import json, os, re, signal, subprocess, sys, threading, time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
HOST = os.path.join(ROOT, ".build/release/SillHost")
CLIENT = os.path.join(ROOT, "Scripts/sillclient.py")
PAD = os.path.join(ROOT, ".build/checks/keyboard-switch/check")
BASE_ENV = {"SILL_TEST_LOOPBACK": "1", "SILL_TEST_SOFTWARE_ENCODER": "1", "SILL_TEST_NO_ROUTER": "1", "SILL_TEST_NO_SCREEN": "1",
            "SILL_TEST_LOCK_IGNORE_MAC": "1", "SILL_TEST_INPUT_LOG": "1"}
SHIFT, CONTROL, OPTION, COMMAND = 1 << 17, 1 << 18, 1 << 19, 1 << 20
HYPER = SHIFT | CONTROL | OPTION | COMMAND
ABC = {"id": "abc", "name": "ABC", "languages": ["en"], "latin": True}
RUSSIAN = {"id": "russian", "name": "Russian", "languages": ["ru"], "latin": False}
PINYIN = {"id": "pinyin", "name": "Pinyin", "languages": ["zh-Hans"], "latin": False, "method": True}
HIRAGANA = {"id": "hiragana", "name": "Hiragana", "languages": ["ja"], "latin": False, "method": True}
verdicts = []


def verdict(ok, what):
    verdicts.append((ok, what))
    print(("ok   " if ok else "FAIL ") + what, flush=True)


def event(payload, at):
    return "--input=" + json.dumps(payload, ensure_ascii=False) + "@%s" % at


def key(usage, down, modifiers, at):
    return event({"key": {"hidUsage": usage, "down": down, "modifiers": modifiers}}, at)


def switch(language, at):
    return event({"inputSource": {"language": language} if language else {}}, at)


def pointer(action, x, y, at):
    return event({"pointer": {"_0": action, "x": x, "y": y}}, at)


def swipe(at, dx, reversed_=False):
    """Three deltas of a two-finger swipe across and its coast, each beginning saying that Reverse Scrolling turned it around, if so."""
    more = {"reversed": True} if reversed_ else {}
    def gesture(phase, t, **extra): return event({"scrollGesture": {"_0": phase, "x": 0.5, "y": 0.5, **extra}}, t)
    def delta(t): return event({"scroll": {"x": 0.5, "y": 0.5, "dx": dx, "dy": 0}}, round(t, 2))
    return [gesture("began", at, **more), delta(at + 0.05), delta(at + 0.1), gesture("ended", round(at + 0.15, 2)),
            gesture("momentumBegan", round(at + 0.2, 2), **more), delta(at + 0.25), gesture("momentumEnded", round(at + 0.3, 2))]


def run(out, name, args, seconds, sources=None):
    """One host, one client: (the host's lines, the client's output)."""
    path = os.path.join(out, name + "-pointer"); open(path, "w").write("0 756 474\n")
    env = dict(os.environ); env.update(BASE_ENV); env["SILL_TEST_POINTER_PATH"] = path
    if sources: env["SILL_TEST_INPUT_SOURCES"] = json.dumps(sources, ensure_ascii=False)
    p = subprocess.Popen(["nice", "-n", "10", HOST, "--synthetic"], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=env,
                         start_new_session=True, text=True, bufsize=1)
    lines = []
    reader = threading.Thread(target=lambda: [lines.append(l.rstrip("\n")) for l in p.stdout], daemon=True); reader.start()
    port, client_out = None, ""
    try:
        for _ in range(100):
            time.sleep(0.1)
            r = subprocess.run(["lsof", "-nP", "-a", "-p", str(p.pid), "-iTCP", "-sTCP:LISTEN"], capture_output=True, text=True)
            if re.findall(r"(\*|\[::\]|0\.0\.0\.0):(\d+) \(LISTEN\)", r.stdout): raise SystemExit("a listener not on loopback")
            ports = re.findall(r"127\.0\.0\.1:(\d+) \(LISTEN\)", r.stdout)
            if ports: port = ports[0]; break
        if port is None: raise SystemExit("no listening port")
        r = subprocess.run([sys.executable, "-I", CLIENT, port, str(seconds), "desktop", *args], capture_output=True, text=True,
                           timeout=60, env={**os.environ, **BASE_ENV})
        client_out = r.stdout + r.stderr
        time.sleep(0.5)
    finally:
        if p.poll() is None:
            os.killpg(p.pid, signal.SIGTERM)
            try: p.wait(3)
            except subprocess.TimeoutExpired: os.killpg(p.pid, signal.SIGKILL); p.wait()
        reader.join(2)
        open(os.path.join(out, name + "-host.log"), "w").write("\n".join(lines) + "\n")
        open(os.path.join(out, name + "-client.log"), "w").write(client_out)
    return lines, client_out


def keys_posted(lines):
    """Each keyboard event as "key 123 down (control) [fn, keypad, left control]", and each switch's line, in order."""
    posted, own = [], None
    for l in lines:
        m = re.search(r"Test input: the next key as a keyboard's: (.*)$", l)
        if m: own = m.group(1); continue
        m = re.search(r"Test input: (key \d+ (?:down|up|flags changed) \(.*?\))$", l)
        if m: posted.append(m.group(1) + (f" [{own}]" if own else "")); own = None; continue
        m = re.search(r"(Input source: .*)$", l)
        if m: posted.append(m.group(1))
    return posted


def finds(posted, want, what):
    """The patterns in `want` match one after the other somewhere in `posted`."""
    n = len(want)
    ok = any(all(re.fullmatch(w, x) for w, x in zip(want, posted[i:i + n])) for i in range(len(posted) - n + 1))
    verdict(ok, what if ok else f"{what}: wanted {want} in {posted}")


CHOICES = ["automatic", "mac", "hyper", "device"]


def held(out, name, scenes, before=False):
    """One host, the scripted iPad's scenes one after the other, each three seconds and an Escape before it: for each
    (choice, scene), the P's and the J's downs and repeats there, texts typed, and the Input source lines."""
    args = ["--ping=0.25"]
    for i, (choice, scene) in enumerate(scenes):
        at = 1.0 + 3 * i
        args += [key(0x29, True, 0, "%.2f" % at), key(0x29, False, 0, "%.2f" % (at + 0.02))]
        r = subprocess.run([PAD, "--script", choice, scene] + (["before"] if before else []), capture_output=True, text=True, check=True)
        for line in r.stdout.splitlines():
            t, e = line.split("\t")
            args.append("--input=%s@%.3f" % (e, at - 0.7 + float(t)))
    lines, _ = run(out, name, args, 3 + 3 * len(scenes), {"sources": [ABC, PINYIN], "current": "pinyin", "shortcut": "off"})
    parts, timing = held_parts(lines)
    return dict(zip(scenes, parts)), timing


def held_parts(lines):
    """What each scene of `held` came to in a host's lines, and how a held key repeats. A key the device pressed is followed
    by the line that says how it repeats; typed text is not, whether it went out on its characters' own keys (since #258) or
    on key 0 (what this Mac's layout has no key for)."""
    parts, timing = [], None
    for i, l in enumerate(lines):
        m = re.search(r"Test input: key 35 repeats after ([\d.]+) s, every ([\d.]+) s", l)
        if m: timing = (float(m.group(1)), float(m.group(2)))
        if re.search(r"Test input: key 53 down ", l): parts.append({"P": 0, "again": 0, "J": 0, "text": 0, "source": []})
        if not parts: continue
        m = re.search(r"Test input: key (0|35|38) down ", l)
        if m:
            pressed = any(re.search(rf"Test input: key {m.group(1)} repeats after ", x) for x in lines[i + 1:i + 3])   # two: a second's report may come between
            parts[-1][{"35": "P", "38": "J"}.get(m.group(1), "text") if pressed else "text"] += 1
        if re.search(r"Test input: key 35 repeat ", l): parts[-1]["again"] += 1
        m = re.search(r"Input source: (.*)$", l)
        if m: parts[-1]["source"].append(m.group(1))
    return parts, timing


def main(out, only=()):
    os.makedirs(out, exist_ok=True)
    MOD = r"(flags changed|down|up)"   # a modifier's own key: a flags-changed event (CoreGraphics makes one for its keycode)
    wants = lambda part: not only or part in only

    if wants("pointer"): pointer_part(out)
    if wants("keys"): keys_part(out, MOD)
    if wants("switch"): switch_part(out, MOD)
    if wants("select"): select_part(out)
    if wants("held"): held_part(out)
    if wants("swipe"): swipe_part(out)
    failed = [w for ok, w in verdicts if not ok]
    print(f"{len(verdicts) - len(failed)} of {len(verdicts)} verdicts ok")
    return 1 if failed else 0


def held_part(out):
    # 5. A held key after Caps Lock, or after a switch (#534's defect, #513): how often this Mac repeats it, before and after.
    # In this order the host's input source is Pinyin before each switch to English that it is told of.
    scenes = [("automatic", "capitals"), ("hyper", "capitals"), ("device", "capitals"), ("automatic", "toLatin"),
              ("mac", "capitals"), ("hyper", "toLatin"), ("mac", "toLatin"), ("device", "toLatin")]
    was, timing = held(out, "held-before", scenes, before=True)
    now, timing = held(out, "held-after", scenes + [(c, "toChinese") for c in CHOICES if c != "mac"])
    if not timing: raise SystemExit("no key repeated at all: this Mac's Key Repeat Rate may be off")
    due = round((1.49 - timing[0]) / timing[1])
    print(f"a P held 1.49 s, repeated after {timing[0]} s, every {timing[1]} s: {due} repeats are due")
    print("%-10s %-10s %22s %22s" % ("Caps Lock", "before P", "before: P, repeats, text", "after: P, repeats, text"))
    for s in scenes: print("%-10s %-10s %22s %22s" % (s[0], s[1], (was[s]["P"], was[s]["again"], was[s]["text"]), (now[s]["P"], now[s]["again"], now[s]["text"])))
    full = lambda p: p["P"] == 1 and p["text"] == 0 and due - 2 <= p["again"] <= due + 1
    none = lambda p: p["P"] == 0 and p["again"] == 0 and p["text"] == 1
    for c in CHOICES:
        verdict(full(now[(c, "capitals")]), f"{c}: Caps Lock for capitals, then P held: {now[(c, 'capitals')]['again']} repeats")
        verdict((none if c in ("automatic", "device") else full)(was[(c, "capitals")]), f"{c}: before: {was[(c, 'capitals')]['again']}")
        verdict(full(now[(c, "toLatin")]), f"{c}: a switch to English, then P held: {now[(c, 'toLatin')]['again']} repeats")
        verdict((full if c == "mac" else none)(was[(c, "toLatin")]), f"{c}: before: {was[(c, 'toLatin')]['again']}")
        if c != "mac": verdict(now[(c, "toChinese")]["J"] == 0 and now[(c, "toChinese")]["text"] == 1, f"{c}: the first key after a switch to Chinese is the iPad's: {now[(c, 'toChinese')]}")
        if c in ("automatic", "hyper"): verdict(now[(c, "toLatin")]["source"][:1] == ["a device's keyboard is now en-US: ABC (selected)"] and len(now[(c, "toLatin")]["source"]) == 1,
                                                f"{c}: and the Mac's input source changed once: {now[(c, 'toLatin')]['source']}")


def pointer_part(out):
    # 1. A hover, then a drag (#481): each move says how far it took the pointer.
    lines, _ = run(out, "pointer", [pointer("move", 0.5, 0.5, 1.0), pointer("move", 0.51, 0.5, 1.05), pointer("move", 0.51, 0.52, 1.1),
                                    pointer("leftDown", 0.51, 0.52, 1.5), pointer("move", 0.52, 0.53, 1.55), pointer("move", 0.6, 0.5, 1.6),
                                    pointer("leftUp", 0.6, 0.5, 1.7), pointer("move", 0.6, 0.5, 2.5)], 4)
    motion = [(m.group(1), int(m.group(2)), int(m.group(3))) for l in lines
              for m in [re.search(r"Test input: (pointer move|left mouse drag) .*delta (-?\d+),(-?\d+)$", l)] if m]
    print("motion:", motion)
    hover = [m for m in motion if m[0] == "pointer move"]; drag = [m for m in motion if m[0] == "left mouse drag"]
    verdict(len(hover) == 4 and len(drag) == 2, f"four hover moves and two of a drag, each with its travel: {len(hover)} and {len(drag)}")
    verdict(len(hover) == 4 and hover[1][1] > 0 and hover[1][2] == 0 and hover[2][1] == 0 and hover[2][2] > 0, f"a hover right, then down: {hover[1:3]}")
    verdict(len(drag) == 2 and drag[0][1] > 0 and drag[0][2] > 0 and drag[1][1] > 0 and drag[1][2] < 0, f"a drag down and right, then up and right: {drag}")
    verdict(len(hover) == 4 and hover[3][1:] == (0, 0), f"a move to where the pointer is: none ({hover[3:]})")
    downs = [l for l in lines if re.search(r"Test input: left mouse (down|up) ", l)]
    verdict(len(downs) == 2 and not any("delta" in l for l in downs), "the button says none, as a mouse's does")


def keys_part(out, MOD):
    # 2. Keys as a keyboard's: ⌃← (the Mac's own shortcut wants its fn), right ⌥ as ⌘ around Space, and Hyper K.
    lr = [(0xE0, CONTROL), (0xE1, CONTROL | SHIFT), (0xE2, CONTROL | SHIFT | OPTION), (0xE3, HYPER)]
    hyper = [key(u, True, f, 3.0 + i / 100) for i, (u, f) in enumerate(lr)] + [key(0x0E, True, HYPER, 3.1), key(0x0E, False, HYPER, 3.15)] \
        + [key(u, False, f, 3.2 + i / 100) for i, (u, f) in enumerate([(0xE3, CONTROL | SHIFT | OPTION), (0xE2, CONTROL | SHIFT), (0xE1, CONTROL), (0xE0, 0)])]
    lines, client = run(out, "keys", [key(0xE0, True, CONTROL, 1.0), key(0x50, True, CONTROL, 1.05), key(0x50, False, CONTROL, 1.1), key(0xE0, False, 0, 1.15),
                                      key(0xE7, True, COMMAND, 2.0), key(0x2C, True, COMMAND, 2.05), key(0x2C, False, COMMAND, 2.1), key(0xE7, False, 0, 2.15), *hyper], 5)
    posted = keys_posted(lines)
    print("keys:", posted)
    finds(posted, [rf"key 59 {MOD} \(control\) \[left control\]", r"key 123 down \(control\) \[fn, keypad, left control\]",
                   r"key 123 up \(control\) \[left control\]", rf"key 59 {MOD} \(none\)"], "⌃←: fn and the keypad on the arrow's down, none of it left")
    finds(posted, [rf"key 54 {MOD} \(command\) \[right command\]", r"key 49 down \(command\) \[right command\]", r"key 49 up \(command\) \[right command\]",
                   rf"key 54 {MOD} \(none\)"], "right ⌥Space from the iPad, sent as right ⌘Space")
    finds(posted, [r"key 40 down \(control \+ option \+ shift \+ command\) \[left control, left option, left shift, left command\]"], "Hyper K: all four, and which keys they are")
    verdict(bool(posted) and posted[-1].endswith("(none)"), f"nothing held after it: {posted[-1:]}")
    first = next((l for l in client.splitlines() if l.strip().startswith("windowList:")), "")
    verdict("inputSource=1" in first and "capsLockSwitches" not in first, f"a Mac without a Caps Lock switch says inputSource=1 alone: {first.strip()}")


def switch_part(out, MOD):
    # 3. The iPad's keyboard switched while the Mac was left on Pinyin (#482): ⌃Space to ABC, and what comes right behind
    # it typed there. Chinese is composed on the iPad, so ABC stays under its text; Caps Lock alone is the Mac's own.
    A = lambda at: [key(0x04, True, 0, at), key(0x04, False, 0, at + 0.02)]
    two = {"sources": [ABC, PINYIN], "current": "pinyin", "capsLock": True, "shortcut": "49:0x40000"}
    lines, client = run(out, "switch", [switch("en-US", 1.0), *A(1.0), switch("zh-Hans", 1.6), event({"text": {"_0": "你a"}}, 1.6), switch(None, 2.2), *A(2.2),
                                        switch("zh-Hans", 2.9), event({"text": {"_0": "好"}}, 2.9), event({"inputSource": {"language": "not a tag"}}, 4.0)], 6, two)
    posted = keys_posted(lines)
    print("switch:", posted)
    chord = [rf"key 59 {MOD} \(control\) \[left control\]", r"key 49 down \(control\) \[left control\]", r"key 49 up \(control\) \[left control\]", rf"key 59 {MOD} \(none\)"]
    letter = [r"key 0 down \(none\)", r"key 0 up \(none\)"]
    finds(posted, [r"Input source: a device's keyboard is now en-US: ABC \(key 49, control\)", *chord, *letter],
          "to English, the Mac on Pinyin: ⌃Space as a keyboard presses it, and the first letter after it")
    finds(posted, [r"Input source: a device's keyboard is now zh-Hans: already ABC, as the device sends the text itself", *letter, *letter],
          "to Chinese, which the iPad composes: nothing pressed, and its text typed on ABC")
    finds(posted, [r"Input source: a device pressed Caps Lock: Pinyin \(key 49, control\)", *chord, *letter], "Caps Lock alone, as this Mac's own, and the first letter after it")
    finds(posted, [r"Input source: a device's keyboard is now zh-Hans: ABC \(key 49, control\), as the device sends the text itself", *chord, *letter],
          "to Chinese, the Mac on Pinyin: one of the two composes, so ABC first and then the text")
    verdict(len([l for l in posted if l.startswith("Input source")]) == 4, "what is no language tag is not answered")
    first = next((l for l in client.splitlines() if l.strip().startswith("windowList:")), "")
    verdict("inputSource=1" in first and "capsLockSwitches=1" in first, f"the window list says both: {first.strip()}")


def select_part(out):
    # 4. Three sources and the shortcut off: selected, and a fifth switch in a second is dropped, and a sixth.
    three = {"sources": [ABC, RUSSIAN, HIRAGANA], "current": "hiragana", "capsLock": False, "shortcut": "off"}
    lines, client = run(out, "select", [switch("ja-JP", 1.0), switch("ru", 1.05), switch("en", 1.1), switch("ru", 1.15), switch("en", 1.2), switch("en", 1.25), switch(None, 3.0)], 5, three)
    said = [l for l in keys_posted(lines) if l.startswith("Input source")]
    print("select:", said)
    verdict(said[:4] == ["Input source: a device's keyboard is now ja-JP: ABC (selected), as the device sends the text itself", "Input source: a device's keyboard is now ru: Russian (selected)",
                         "Input source: a device's keyboard is now en: ABC (selected)", "Input source: a device's keyboard is now ru: Russian (selected)"], "the shortcut off: each source selected")
    verdict(len(said) == 5 and said[4] == "Input source: a device pressed Caps Lock: ABC (selected)", f"four a second at most, and Caps Lock where the Mac's own does not switch: {said[4:]}")
    verdict(not [l for l in keys_posted(lines) if l.startswith("key ")], "and no key pressed for them")
    verdict("capsLockSwitches" not in client, "nor said to")


def swipe_part(out):
    # 6. A sideways swipe (#334): every event of it and of its coast says that it follows the fingers, unless the device
    # turned it around; a wheel's delta says nothing.
    lines, _ = run(out, "swipe", swipe(1.0, -0.02) + swipe(2.0, 0.02, reversed_=True) + swipe(3.0, -0.02)
                   + [event({"scroll": {"x": 0.5, "y": 0.5, "dx": 0, "dy": 0.02}}, 4.0)], 6)
    scrolls = [m.group(1) for l in lines for m in [re.search(r"Test input: scroll (dy .*?) \(none\)", l)] if m]
    print("swipes:", scrolls)
    verdict(len(scrolls) == 16, f"three swipes of five events each, and a wheel's: {len(scrolls)}")
    ways = ["against the fingers" in s for s in scrolls]
    verdict(ways == [False] * 5 + [True] * 5 + [False] * 6, "the one Reverse Scrolling turned around says so, in its coast too, and no other")


if __name__ == "__main__":
    if len(sys.argv) < 2: raise SystemExit(__doc__)
    sys.exit(main(sys.argv[1], sys.argv[2:]))
