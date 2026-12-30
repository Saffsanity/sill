"""Each mutant changes one place of PlayerStart.swift, or of where AudioOutput.swift and SillMicrophoneFeed.swift use it (its
pattern found exactly once in all three), and must fail the check. usage: mutants.py WORKTREE"""
import os, subprocess, sys, tempfile
WT = sys.argv[1]
HERE = os.path.dirname(os.path.abspath(__file__))
FILES = {"PlayerStart.swift": "Sources/SillAudio/PlayerStart.swift", "AudioOutput.swift": "iOSClient/AudioOutput.swift",
         "SillMicrophoneFeed.swift": "Sources/SillHost/SillMicrophoneFeed.swift"}
NAMES = list(FILES)
MUTANTS = [
    ("play() itself, as it was", "            try player.playAudio()\n", "            player.play()\n"),
    ("play() after a look at the engine, as the microphone's was", "        if #available(iOS 27, macOS 27, *) { return asked(player, on: engine) }\n", ""),
    ("the engine never looked at before iOS 27", "        guard engine.isRunning else { return stopped }\n", ""),
    ("the look alone, and no player started", "        guard engine.isRunning else { return stopped }\n        player.play()\n", "        guard engine.isRunning else { return stopped }\n"),
    ("the error swallowed", "return engine.isRunning ? \"the player, error \\((error as NSError).code)\" : stopped", "return nil"),
    ("a stopped engine told as a player's error", "return engine.isRunning ? \"the player, error \\((error as NSError).code)\" : stopped", "return \"the player, error \\((error as NSError).code)\""),
    ("the device's sound starts its player itself", "            if voiceMode { engine.inputNode.removeTap(onBus: 0) }\n            engine.stop()\n",
     "            player.play()\n            if voiceMode { engine.inputNode.removeTap(onBus: 0) }\n            engine.stop()\n"),
    ("the Mac's feed starts its player itself", "        if let failed = PlayerStart.play(player, on: engine) {\n            print(\"Microphone: could not play into Sill Microphone: \\(failed).\")\n            engine.stop()\n            return false\n        }\n",
     "        player.play()\n"),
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
