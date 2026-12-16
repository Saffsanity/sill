#!/usr/bin/env python3
"""TEST ONLY (docs/steps/2026-11-29-iso-keys.md): the ISO keyboards' two extra keys on a test host, as it would post
them. One synthetic CLI host on loopback (the software encoder, no router, no screen, this Mac's own lock ignored: never
this Mac's screen, encoder, keyboard or pointer) with the dry run's input log (SILL_TEST_INPUT_LOG) and a scripted
pointer, so a test client's input lands. A test client (sillclient.py) sends what a device sends: ⌥ with Non-US \\ (a
Spanish keyboard's backslash, ⌥º) as keys, as a device of 0.6.2 does, ⌘ with it, ⌥ with Non-US #, and ⌥ held around
a backslash typed as text, as a device of this build sends it to a Mac before. One verdict per rule; the host is
killed at the end; nothing is posted.

    Scripts/iso-keys-check/live.py OUT

Needs .build/release/SillHost. Exits 1 when a verdict fails."""
import os, re, signal, subprocess, sys, threading, time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
HOST = os.path.join(ROOT, ".build/release/SillHost")
CLIENT = os.path.join(ROOT, "Scripts/sillclient.py")
BASE_ENV = {"SILL_TEST_LOOPBACK": "1", "SILL_TEST_SOFTWARE_ENCODER": "1", "SILL_TEST_NO_ROUTER": "1", "SILL_TEST_NO_SCREEN": "1",
            "SILL_TEST_LOCK_IGNORE_MAC": "1", "SILL_TEST_INPUT_LOG": "1"}
OPTION, COMMAND = 1 << 19, 1 << 20
verdicts = []


def verdict(ok, what):
    verdicts.append((ok, what))
    print(("ok   " if ok else "FAIL ") + what, flush=True)


def key(usage, down, modifiers, at):
    return '--input={"key":{"hidUsage":%d,"down":%s,"modifiers":%d}}@%s' % (usage, "true" if down else "false", modifiers, at)


def main(out):
    os.makedirs(out, exist_ok=True)
    path = os.path.join(out, "pointer"); open(path, "w").write("0 756 474\n")
    env = dict(os.environ); env.update(BASE_ENV); env["SILL_TEST_POINTER_PATH"] = path
    p = subprocess.Popen(["nice", "-n", "10", HOST, "--synthetic"], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=env,
                         start_new_session=True, text=True, bufsize=1)
    lines = []
    reader = threading.Thread(target=lambda: [lines.append(l.rstrip("\n")) for l in p.stdout], daemon=True); reader.start()
    port = None
    try:
        for _ in range(100):
            time.sleep(0.1)
            r = subprocess.run(["lsof", "-nP", "-a", "-p", str(p.pid), "-iTCP", "-sTCP:LISTEN"], capture_output=True, text=True)
            if re.findall(r"(\*|\[::\]|0\.0\.0\.0):(\d+) \(LISTEN\)", r.stdout): raise SystemExit("a listener not on loopback")
            ports = re.findall(r"127\.0\.0\.1:(\d+) \(LISTEN\)", r.stdout)
            if ports: port = ports[0]; break
        if port is None: raise SystemExit("no listening port")
        args = [
            # A device of 0.6.2: ⌥º as keys (option's own key around it).
            key(0xE2, True, OPTION, 1.0), key(0x64, True, OPTION, 1.1), key(0x64, False, OPTION, 1.15), key(0xE2, False, 0, 1.2),
            # ⌘ with Non-US \: a shortcut.
            key(0xE3, True, COMMAND, 2.0), key(0x64, True, COMMAND, 2.1), key(0x64, False, COMMAND, 2.15), key(0xE3, False, 0, 2.2),
            # ⌥ with Non-US # (Spanish – ISO's ç key: }).
            key(0xE2, True, OPTION, 3.0), key(0x32, True, OPTION, 3.1), key(0x32, False, OPTION, 3.15), key(0xE2, False, 0, 3.2),
            # This build's device to a Mac before: ⌥'s own key, the backslash as text, ⌥'s up.
            key(0xE2, True, OPTION, 4.0), '--input={"text":{"_0":"\\\\"}}@4.1', key(0xE2, False, 0, 4.3),
        ]
        r = subprocess.run([sys.executable, "-I", CLIENT, port, "6", "desktop", "--hello=0.6.2", *args], capture_output=True, text=True,
                           timeout=60, env={**os.environ, **BASE_ENV})
        client_out = r.stdout + r.stderr
        open(os.path.join(out, "client.log"), "w").write(client_out)
        time.sleep(0.5)
    finally:
        if p.poll() is None:
            os.killpg(p.pid, signal.SIGTERM)
            try: p.wait(3)
            except subprocess.TimeoutExpired: os.killpg(p.pid, signal.SIGKILL); p.wait()
        reader.join(2)
        open(os.path.join(out, "host.log"), "w").write("\n".join(lines) + "\n")
    # Each keyboard event the dry run would post ("key 10 down (option)"), the checks after the ups left out.
    posted = [m.group(1) for l in lines for m in [re.search(r"Test input: (key \d+ (down|up|flags changed|repeat) \(.*\))$", l)] if m]
    print("posted:", posted)
    lists = [l for l in client_out.splitlines() if l.strip().startswith("windowList:")]
    # Generation 2 is what a device of 0.6.2 needs; #534 raised it to 3 (a JIS keyboard's Kana and Eisu), which keeps 2's.
    gens = [int(m.group(1)) for l in lists for m in [re.search(r"keyRepeat=(\d+)", l)] if m]
    verdict(bool(lists) and len(gens) == len(lists) and min(gens) >= 2, f"the window lists say keyRepeat=2 or later: {lists[:1]}")

    def run(want, what):
        """The patterns in `want` match one after the other somewhere in `posted`."""
        n = len(want)
        ok = any(all(re.fullmatch(w, x) for w, x in zip(want, posted[i:i + n])) for i in range(len(posted) - n + 1))
        verdict(ok, f"{what}: {want}")
    MOD = r"(flags changed|down|up)"   # a modifier's own key: a flags-changed event (CoreGraphics makes one for its keycode)
    run([rf"key 58 {MOD} \(option\)", r"key 10 down \(option\)", r"key 10 up \(option\)", rf"key 58 {MOD} \(none\)"],
        "⌥º from a device of 0.6.2: ⌥ and the Mac's key 10 (kVK_ISO_Section; Spanish – ISO's \\) with option, then nothing held")
    run([rf"key 55 {MOD} \(command\)", r"key 10 down \(command\)", r"key 10 up \(command\)", rf"key 55 {MOD} \(none\)"],
        "⌘ with Non-US \\: the Mac's key 10 with command")
    run([rf"key 58 {MOD} \(option\)", r"key 42 down \(option\)", r"key 42 up \(option\)", rf"key 58 {MOD} \(none\)"],
        "⌥ with Non-US #: the Mac's key 42 (\\'s) with option")
    # The backslash's key is this Mac's layout's own since #258 (TypedKeys: 42 on US and ABC), key 0 where no key types
    # it plain or with Shift (German, Spanish: ⌥), or while an input method is this Mac's input source.
    run([rf"key 58 {MOD} \(option\)", rf"key 58 {MOD} \(none\)", r"key (\d+) down \(none\)", r"key (\d+) up \(none\)", rf"key 58 {MOD} \(none\)"],
        "⌥ held around a backslash typed as text: ⌥ let go, the character on its key with no flags, ⌥'s up")
    verdict(not [x for x in posted if x.startswith("key 50 ")], "no key 50 (the grave accent's): Non-US \\ is not swapped with it")
    verdict(len(posted) == 17, f"17 keyboard events (4, 4, 4 and 5), none dropped: {len(posted)}")
    failed = [w for ok, w in verdicts if not ok]
    print(f"{len(verdicts) - len(failed)} of {len(verdicts)} verdicts ok")
    return 1 if failed else 0


if __name__ == "__main__":
    if len(sys.argv) != 2: raise SystemExit(__doc__)
    sys.exit(main(sys.argv[1]))
