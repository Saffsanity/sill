"""Each mutant changes one place of SoundTries.swift, or of where AudioOutput.swift uses it (its pattern found exactly once in
both), and must fail the check. usage: mutants.py WORKTREE"""
import os, subprocess, sys, tempfile
WT = sys.argv[1]
HERE = os.path.dirname(os.path.abspath(__file__))
FILES = {"SoundTries.swift": "Sources/SillAudio/SoundTries.swift", "AudioOutput.swift": "iOSClient/AudioOutput.swift"}
NAMES = list(FILES)
WAIT = "return failures <= Self.soon ? Self.settle * pow(2, Double(failures - 1)) : Self.later"
MUTANTS = [
    ("tried at once", WAIT, "return 0"),
    ("the waits never grow", WAIT, "return failures <= Self.soon ? Self.settle : Self.later"),
    ("the waits grow for good", WAIT, "return Self.settle * pow(2, Double(failures - 1))"),
    ("15 s from the start", WAIT, "return Self.later"),
    ("four soon tries", "public static let soon = 5", "public static let soon = 4"),
    ("a minute between the later ones", "public static let later = 15.0", "public static let later = 60.0"),
    ("no failure counted", "        failures += 1\n", ""),
    ("never afresh", "public mutating func afresh() { failures = 0 }", "public mutating func afresh() {}"),
    ("every try of a call said", "failures <= Self.soon + 1 }", "true }"),
    ("one failure is the end", "                soundAgain(reason)\n", "                activationBlocked = true\n                updateSilence()\n"),
    ("the wait lifts nothing", "            self.soundNext = nil\n            self.activationBlocked = false\n", "            self.soundNext = nil\n"),
    ("the wait starts the engine itself", "            self.soundNext = nil\n            self.activationBlocked = false\n            self.updateSilence()\n",
     "            self.soundNext = nil\n            self.activationBlocked = false\n            self.updateSilence()\n            self.startEngine()\n"),
    ("a wait lifts an interruption", "            activationBlocked = true\n            cancelSoundAgain()\n", "            activationBlocked = true\n"),
    ("an interruption's end without a resume stops the tries", "            } else if soundNext == nil {\n", "            } else {\n                cancelSoundAgain()\n"),
    ("a start that worked is forgotten", "            soundTries.afresh()\n            cancelSoundAgain()\n", ""),
    ("Sill in front again changes nothing", "            self?.queue.async { self?.soundFree() }\n", ""),
    ("a new session waits the old one's wait", "            if soundNext != nil { soundFree() }\n", ""),
]
texts = {n: open(os.path.join(WT, p), encoding="utf-8").read() for n, p in FILES.items()}
caught = 0
with tempfile.TemporaryDirectory() as t:
    def run(changed, text):
        paths = []
        for n in NAMES:
            paths.append(os.path.join(t, n))
            open(paths[-1], "w", encoding="utf-8").write(text if n == changed else texts[n])
        exe = os.path.join(t, "check")
        if changed == NAMES[0] or not os.path.exists(exe):
            if os.path.exists(exe): os.remove(exe)
            c = subprocess.run(["swiftc", "-O", paths[0], os.path.join(HERE, "main.swift"), "-o", exe], capture_output=True, text=True)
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
