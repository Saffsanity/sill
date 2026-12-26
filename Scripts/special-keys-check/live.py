#!/usr/bin/env python3
"""TEST ONLY (docs/steps/2026-12-21-function-keys.md; issue #297): an Apple keyboard's function row from a device, as its icons
say, on a test host, as it would post it. Synthetic CLI hosts on loopback (the software encoder, no router, no screen: never
this Mac's screen, encoder, keyboard or sound) with the dry run's input log; run() and the log's reading are
Scripts/keyboard-check/live.py's. A test client (sillclient.py) presses each of the twelve, ⇧⌥ around the volume, ⌘ around
Mission Control, a plain F5 and a name nobody knows; a second host is locked: its list offers none and it posts none. One
verdict per rule; each host is killed at the end; nothing is posted.

    Scripts/special-keys-check/live.py OUT

Needs .build/release/SillHost. Exits 1 when a verdict fails."""
import importlib.util, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("keyboard_check", os.path.join(HERE, "..", "keyboard-check", "live.py"))
kb = importlib.util.module_from_spec(spec); spec.loader.exec_module(kb)

KEYS = [("brightnessDown", 145), ("brightnessUp", 144), ("missionControl", 160), ("spotlight", 177), ("dictation", 176), ("doNotDisturb", 178)]
BUTTONS = [("rewind", 20), ("playPause", 16), ("fastForward", 19), ("mute", 7), ("volumeDown", 1), ("volumeUp", 0)]


def special(name, at, modifiers=0):
    return kb.event({"specialKey": {"name": name, "modifiers": modifiers}}, at)


def posted(lines):
    """Each key's or button's event in order, a key's with what a keyboard's has beside the modifiers."""
    out, own = [], None
    for l in lines:
        m = re.search(r"Test input: the next key as a keyboard's: (.*)$", l)
        if m: own = m.group(1); continue
        m = re.search(r"Test input: ((?:key|button) \d+ (?:down|up|flags changed) \(.*?\))$", l)
        if m: out.append(m.group(1) + (f" [{own}]" if own else "")); own = None
    return out


def main(out):
    os.makedirs(out, exist_ok=True)
    # 1. Each of the twelve once.
    args, at = [], 1.0
    for name, _ in KEYS + BUTTONS:
        args.append(special(name, round(at, 2))); at += 0.1
    # 2. ⌘ with Mission Control and ⇧⌥ with the volume, their own keys around it, as a latched modifier goes out.
    SHIFT, OPTION, COMMAND = kb.SHIFT, kb.OPTION, kb.COMMAND
    args += [kb.key(0xE3, True, COMMAND, 3.0), special("missionControl", 3.05, COMMAND), kb.key(0xE3, False, 0, 3.1)]
    args += [kb.key(0xE1, True, SHIFT, 3.5), kb.key(0xE2, True, SHIFT | OPTION, 3.52), special("volumeUp", 3.55, SHIFT | OPTION),
             kb.key(0xE2, False, SHIFT, 3.6), kb.key(0xE1, False, 0, 3.62)]
    # 3. A plain F5, as a long press sends it, and a name no Sill knows.
    args += [kb.key(0x3E, True, 0, 4.0), kb.key(0x3E, False, 0, 4.05), special("keyboardLight", 4.2)]
    lines, client = kb.run(out, "keys", args, 6)
    got = posted(lines)
    print("posted:", got)
    want = []
    for _, code in KEYS: want += [f"key {code} down (none) [fn]", f"key {code} up (none)"]
    for _, code in BUTTONS: want += [f"button {code} down (none)", f"button {code} up (none)"]
    kb.verdict(got[:24] == want, "the twelve icons, each down and up as an Apple keyboard's" if got[:24] == want else f"the twelve icons: wanted {want}, got {got[:24]}")
    kb.finds(got, [r"key 55 .*\(command\) \[left command\]", r"key 160 down \(command\) \[fn, left command\]", r"key 160 up \(command\) \[left command\]",
                   r"key 55 .*\(none\)"], "⌘ with Mission Control: ⌘'s own key around it, and nothing left after")
    kb.finds(got, [r"key 56 .*\(shift\).*", r"key 58 .*\(option \+ shift\).*", r"button 0 down \(option \+ shift\)", r"button 0 up \(option \+ shift\)",
                   r"key 58 .*\(shift\).*", r"key 56 .*\(none\)"], "⇧⌥ with the volume, a quarter of a step")
    kb.finds(got, [r"key 96 down \(none\) \[fn\]", r"key 96 up \(none\)"], "a plain F5 is the F5 key")
    kb.verdict(len(got) == 24 + 4 + 6 + 2, f"and the name nobody knows presses nothing ({len(got)} events)")
    kb.verdict("specialKeys=1" in client, "the window list says specialKeys=1")
    # 4. A locked Mac: none offered, none pressed.
    os.environ["SILL_TEST_LOCKED"] = "1"
    try: lines, client = kb.run(out, "locked", [special("spotlight", 1.0), special("volumeUp", 1.2)], 3)
    finally: del os.environ["SILL_TEST_LOCKED"]
    kb.verdict("locked" in client and "specialKeys" not in client, "a locked Mac's list says it is locked and offers none")
    kb.verdict(posted(lines) == [], f"and a press there posts nothing: {posted(lines)}")
    failed = sum(1 for ok, _ in kb.verdicts if not ok)
    print(f"{len(kb.verdicts) - failed} of {len(kb.verdicts)} verdicts passed")
    return 1 if failed else 0


if __name__ == "__main__":
    if len(sys.argv) != 2: sys.exit(__doc__)
    sys.exit(main(sys.argv[1]))
