#!/usr/bin/env python3
"""TEST ONLY (docs/steps/2026-12-21-laptop-keyboard.md; issue #403): what a Mac says its keyboard layout types with each key, for
the caps of Sill's own keyboard in the iPhone Duo's laptop pose, and that keyboard's keys on a test host, as it would post them.
Synthetic CLI hosts on loopback (the software encoder, no router, no screen: never this Mac's screen, encoder or keyboard), each
told one of macOS's installed layouts to read (SILL_TEST_LAYOUT: read, never selected). run() and the log's reading are
Scripts/keyboard-check/live.py's. One verdict per rule; each host is killed at the end; nothing is posted.

    Scripts/laptop-keyboard-check/live.py OUT

Needs .build/release/SillHost. Exits 1 when a verdict fails."""
import importlib.util, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("keyboard_check", os.path.join(HERE, "..", "keyboard-check", "live.py"))
kb = importlib.util.module_from_spec(spec); spec.loader.exec_module(kb)

US = "abcdefghijklmnopqrstuvwxyz1234567890-=[]\\;'`,./"


def host(out, name, layout, args=(), seconds=3, locked=False):
    """One host with `layout`'s caps: its lines, and what its window list says of them ("" for nothing)."""
    os.environ["SILL_TEST_LAYOUT"] = layout
    if locked: os.environ["SILL_TEST_LOCKED"] = "1"
    try: lines, client = kb.run(out, name, list(args), seconds)
    finally:
        for key in ("SILL_TEST_LAYOUT", "SILL_TEST_LOCKED"): os.environ.pop(key, None)
    m = re.search(r" keyLegends=(\S+)", client)
    return lines, client, m.group(1) if m else ""


def main(out):
    os.makedirs(out, exist_ok=True)
    _, client, said = host(out, "us", "com.apple.keylayout.US")
    kb.verdict("specialKeys=1" in client and said == "", f"a US layout says nothing: {said!r}")
    # French: A and Q, Z and W change places, M is beside L, the figures want shift.
    _, _, said = host(out, "french", "com.apple.keylayout.French")
    bare, _, shifted = said.partition("|")
    at = {c: i for i, c in enumerate(US)}
    kb.verdict(len(bare) == len(US) and len(shifted) == len(US), f"French says all {len(US)} keys: {said}")
    kb.verdict([bare[at[c]] for c in "qwazm;1230"] == list("azqw,m&é\"à"), "with the letters where a French keyboard has them")
    kb.verdict([shifted[at[c]] for c in "qwa120"] == list("AZQ120"), "and its figures with shift")
    # German: Y and Z change places, umlauts, and a dead key's accent as itself.
    _, _, said = host(out, "german", "com.apple.keylayout.German")
    bare = said.partition("|")[0]
    kb.verdict(len(bare) == len(US) and [bare[at[c]] for c in "yz;'["] == list("zyöäü"), f"German: {said}")
    # Russian: every letter another.
    _, _, said = host(out, "russian", "com.apple.keylayout.Russian")
    kb.verdict([said[at[c]] for c in "qwerty"] == list("йцукен"), f"Russian: {said}")
    lines, _, said = host(out, "unknown", "com.apple.keylayout.NoSuch")
    kb.verdict(any("SILL_TEST_LAYOUT ignored" in l for l in lines), "a layout this Mac does not have is said and left out")
    _, client, said = host(out, "locked", "com.apple.keylayout.French", locked=True)
    kb.verdict("locked" in client and said == "", "a locked Mac says nothing of its layout")
    # The keyboard's keys, as LaptopKeys sends them: a rolled pair, ⌘ held for two tabs, a letter with shift latched.
    a, b, tab = 0x04, 0x05, 0x2B
    args = [kb.key(a, True, 0, 1.0), kb.key(b, True, 0, 1.05), kb.key(a, False, 0, 1.1), kb.key(b, False, 0, 1.15),
            kb.key(0xE3, True, kb.COMMAND, 1.5), kb.key(tab, True, kb.COMMAND, 1.52), kb.key(tab, False, kb.COMMAND, 1.6),
            kb.key(tab, True, kb.COMMAND, 1.7), kb.key(tab, False, kb.COMMAND, 1.78), kb.key(0xE3, False, 0, 1.9),
            kb.key(0xE1, True, kb.SHIFT, 2.2), kb.key(a, True, kb.SHIFT, 2.22), kb.key(a, False, kb.SHIFT, 2.3), kb.key(0xE1, False, 0, 2.32)]
    lines, _, _ = host(out, "keys", "com.apple.keylayout.French", args, 4)
    got = [m.group(1) for l in lines for m in [re.search(r"Test input: (key \d+ (?:down|up|flags changed) \(.*?\))$", l)] if m]
    kb.finds(got, [r"key 0 down \(none\)", r"key 11 down \(none\)", r"key 0 up \(none\)", r"key 11 up \(none\)"], "a rolled pair of keys, by their places")
    kb.finds(got, [r"key 55 .*\(command\)", r"key 48 down \(command\)", r"key 48 up \(command\)", r"key 48 down \(command\)", r"key 48 up \(command\)",
                   r"key 55 .*\(none\)"], "⌘ held for two tabs")
    kb.finds(got, [r"key 56 .*\(shift\)", r"key 0 down \(shift\)", r"key 0 up \(shift\)", r"key 56 .*\(none\)"], "a letter with shift")
    failed = sum(1 for ok, _ in kb.verdicts if not ok)
    print(f"{len(kb.verdicts) - failed} of {len(kb.verdicts)} verdicts passed")
    return 1 if failed else 0


if __name__ == "__main__":
    if len(sys.argv) != 2: sys.exit(__doc__)
    sys.exit(main(sys.argv[1]))
