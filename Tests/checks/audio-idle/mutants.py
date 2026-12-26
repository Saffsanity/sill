"""Each mutant changes one place of AudioIdle.swift, or of where StreamServer.swift and StreamCoordinator.swift use it (its
pattern found exactly once in all three), and must fail the check. usage: mutants.py WORKTREE"""
import os, subprocess, sys, tempfile
WT = sys.argv[1]
HERE = os.path.dirname(os.path.abspath(__file__))
NAMES = ["AudioIdle.swift", "StreamServer.swift", "StreamCoordinator.swift"]
RESTS = "unheardSince.map { now - $0 >= Self.grace } ?? false"
SAID = "if on { unheardSince = nil } else if unheardSince == nil { unheardSince = now }"
MUTANTS = [
    ("one muted device is enough", "playing == 0 || hearing > 0", "playing == hearing"),
    ("no device that plays it counts as unheard", "playing == 0 || hearing > 0", "hearing > 0"),
    ("no grace", "static let grace: TimeInterval = 5", "static let grace: TimeInterval = 0"),
    ("a grace of 6 s", "static let grace: TimeInterval = 5", "static let grace: TimeInterval = 6"),
    ("it never rests", RESTS, "false"),
    ("a moment past the grace", RESTS, "unheardSince.map { now - $0 > Self.grace } ?? false"),
    ("it rests while heard", RESTS, "unheardSince.map { now - $0 >= Self.grace } ?? true"),
    ("each word starts the grace again", SAID, "if on { unheardSince = nil } else { unheardSince = now }"),
    ("heard again changes nothing", SAID, "if !on, unheardSince == nil { unheardSince = now }"),
    ("looked at again while it rests", "guard let unheardSince, !rests(at: now) else { return nil }", "guard let unheardSince else { return nil }"),
    ("a clock behind lengthens the grace", "Self.grace - max(0, now - unheardSince)", "Self.grace - (now - unheardSince)"),
    ("the whole grace again at each look", "Self.grace - max(0, now - unheardSince)", "Self.grace"),
    ("the server counts for itself", "AudioIdle.heard(playing: listeners.count, hearing: hearing.count)", "listeners.count == hearing.count"),
    ("heard told before the count", "        let n = listeners.count\n        if n != audioListeners { audioListeners = n; onAudioListenersChanged?(n) }\n        let heard = AudioIdle.heard(playing: listeners.count, hearing: hearing.count)\n        if heard != audioHeard { audioHeard = heard; onAudioHeardChanged?(heard) }\n",
     "        let n = listeners.count\n        let heard = AudioIdle.heard(playing: listeners.count, hearing: hearing.count)\n        if heard != audioHeard { audioHeard = heard; onAudioHeardChanged?(heard) }\n        if n != audioListeners { audioListeners = n; onAudioListenersChanged?(n) }\n"),
    ("the coordinator is never told", "            Task { @MainActor in self?.audioHeard(heard) }   // the capture, after a grace\n", ""),
    ("captured while it rests", "        guard !audioIdle.rests(at: HostClock.now()) else { return (.none, \"no connected device can hear it\") }\n", ""),
    ("a sound start during a switch", "        } else if !switching {\n            audioFollow()\n", "        } else {\n            audioFollow()\n"),
    ("the grace's end never looked at", "                self?.audioIdleLook()\n", ""),
]
texts = {n: open(os.path.join(WT, "Sources/SillHost", n)).read() for n in NAMES}
caught = 0
with tempfile.TemporaryDirectory() as t:
    def run(changed, text):
        paths = []
        for n in NAMES:
            paths.append(os.path.join(t, n))
            open(paths[-1], "w").write(text if n == changed else texts[n])
        exe = os.path.join(t, "check")
        if changed == NAMES[0] or not os.path.exists(exe):
            if os.path.exists(exe): os.remove(exe)
            c = subprocess.run(["swiftc", "-O", paths[0], os.path.join(WT, "Sources/SillHost/AudioSourceRule.swift"),
                                os.path.join(HERE, "main.swift"), "-o", exe], capture_output=True, text=True)
            if c.returncode != 0: return None, c.stderr
        r = subprocess.run([exe, *paths[1:]], capture_output=True, text=True, timeout=60)
        return r.returncode, r.stdout
    ordered = [m for m in MUTANTS if m[1] not in texts[NAMES[0]]] + [m for m in MUTANTS if m[1] in texts[NAMES[0]]]
    for name, old, new in ordered:      # the ones that only read a source first: one build serves them all
        found = [n for n in NAMES for _ in range(texts[n].count(old))]
        if len(found) != 1: print(f"{name}: NOT APPLIED (pattern found {len(found)} times)"); continue
        code, said = run(found[0], texts[found[0]].replace(old, new, 1))
        if code is None: print(f"{name}: did not compile\n{said[:400]}"); continue
        failed = [l for l in said.splitlines() if l.startswith("FAIL")]
        if code != 0: caught += 1; print(f"{name}: caught ({failed[0][:100] if failed else f'exit status {code}'})")
        else: print(f"{name}: NOT CAUGHT")
print(f"mutants caught: {caught} of {len(MUTANTS)}")
sys.exit(0 if caught == len(MUTANTS) else 1)
