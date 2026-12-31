"""Mutants of a device's input's way (lost-input). SCAN: one change to a file scan.py reads as text, which must then fail.
MODULE: one change to a file main.swift is compiled with. usage: mutants.py ROOT; MUTANTS_TEXT=1 only says whether each
pattern still matches."""
import os, subprocess, sys, tempfile
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
ROOT = sys.argv[1]; HERE = os.path.dirname(os.path.abspath(__file__))
S, D = "Sources/SillHost/", "iOSClient/"
C, I, T, L, O = S + "StreamCoordinator.swift", S + "InputInjector.swift", S + "NativeTouchPolicy.swift", S + "LostInput.swift", D + "InputOverlay.swift"
SCAN = [
    # A new way out that says nothing
    ("a new guard in the coordinator says nothing", C, "            cursorShapes.used()\n", "            cursorShapes.used()\n            guard !switching else { return }\n"),
    ("a new early return as a touch comes", C, "        guard let fingers = frame.touches else { return }\n", "        if shuttingDown { return }\n        guard let fingers = frame.touches else { return }\n"),
    ("a new continue among the held input", C, "        for (n, item) in held.enumerated() {\n", "        for (n, item) in held.enumerated() {\n            if switching { continue }\n"),
    ("a new guard in the injector", I, "        if !dryRun { countTyped(\"in.text\", string.count) }\n", "        guard !string.isEmpty else { return }\n        if !dryRun { countTyped(\"in.text\", string.count) }\n"),
    ("a new way out of Native Touch's rules", T, "        heardAt = now\n        var next", "        heardAt = now\n        if fingers.count > 5 { return [] }\n        var next"),
    ("a second one like a line that is passed", C, "            guard let self else { return }\n            let deadline = CFAbsoluteTimeGetCurrent() + 2\n", "            guard let self else { return }\n            guard let self else { return }\n            let deadline = CFAbsoluteTimeGetCurrent() + 2\n"),
    ("a new silent guard on the device", O, "        setOwnPointer(nil, .none)\n        guard sendPointer(.move, at: point, clamped: false) != nil else { UnsentInput.note(.offPicture); return }\n        forgetTyped()\n        sendPointer(.leftDown",
     "        guard !momentumRuns else { return }\n        guard sendPointer(.move, at: point, clamped: false) != nil else { UnsentInput.note(.offPicture); return }\n        forgetTyped()\n        sendPointer(.leftDown"),
    # One that says something, silent again
    ("a key's guard silent again", I, "            LostInputs.count(.unknownKey, from: device, person: down)\n", ""),
    ("nothing streams, silent again", C, "                    LostInputs.count(.noPlace, from: device, person: Self.isAnAct(event))\n", ""),
    ("the fingers that count for nothing, silent again", T, "            lose(.touchBarred, session)\n", ""),
    ("a comment is no count", T, "            lose(.touchBarred, session)\n", "            // lose(.touchBarred, session)\n"),
    ("a count in a block beside it is none", C, "                gestureDrops.count(\"gestures\")\n                LostInputs.count(.gestureTooMany, from: id)\n", "                if shuttingDown { LostInputs.count(.gestureTooMany, from: id) }\n"),
    ("another case's count is none", C, "guard let req = Wire.decode(LaunchApp.self, from: message.payload) else { LostInputs.count(.undecodable, from: sender); return }",
     "if message.payload.isEmpty { return }\n            guard let req = Wire.decode(LaunchApp.self, from: message.payload) else { LostInputs.count(.undecodable, from: sender); return }"),
    ("the touchscreen gone, silent again", S + "VirtualTouchscreen.swift", "guard let device else { LostInputs.count(.touchNoScreen); return }", "guard let device else { return }"),
    ("a tap off the picture, silent again", O, "        guard let at = sendPointer(.move, at: point, clamped: false) else { UnsentInput.note(.offPicture); return }\n", "        guard let at = sendPointer(.move, at: point, clamped: false) else { return }\n"),
    # Those with no way out of their own
    ("the app that came too late, not counted", C, "            if !came { LostInputs.count(.forwardLate, from: device) }\n", ""),
    ("the app that never answered, not counted", C, "                LostInputs.count(.forwardLate, from: device)\n                self.releaseHeldInput()\n                return\n", "                self.releaseHeldInput()\n                return\n"),
    ("no session, not said", D + "StreamClient.swift", "        link.onUnsent = { kind in if [8, 28, 45, 57].contains(kind) { UnsentInput.note(.noSession) } }\n", ""),
    ("a touch taken back, not counted", T, "        if !down.isEmpty { lose(.touchTakenBack, owner) }\n", ""),
    # The names
    ("a counter the table does not have", L, '= "touch.barred"', '= "touch.out"'),
    ("a case nothing uses", L, '    case touchSame =', '    case touchLate = "touch.late"\n    case touchSame ='),
    ("a new counter on the way the table does not have", I, 'Stats.shared.bump("in.scrollPhase")', 'Stats.shared.bump("in.scrollPhase"); Stats.shared.bump("in.scrolling")'),
    ("a row twice", "docs/BUILD-AND-RUN.md", "| `touch.same` |", "| `touch.same` | Again. |\n| `touch.same` |"),
    ("a row for a counter there is not", "docs/BUILD-AND-RUN.md", "| `touch.same` |", "| `touch.late` | Too late. |\n| `touch.same` |"),
    ("a function the scan no longer finds", I, "    private func switchInputSource(_ said", "    private func switchSource(_ said"),
    ("a counter named by hand that is gone", S + "DisplayWake.swift", 'heldKey = "disp.heldPress"', 'heldKey = "disp.held"'),
    ("a Release build that says it", D + "UnsentInput.swift", "        #if DEBUG\n        let words", "        #if !NEVER\n        let words"),
]
MODULE = [
    ("a line a touch", L, "said[session, default: []].insert(why).inserted else", "{ said[session, default: []].insert(why); return true }() else"),
    ("one session's word is every session's", L, "said[session, default: []].insert(why)", "said[nil, default: []].insert(why)"),
    ("a new session hears nothing", L, "{ said[session] = nil }", "{ }"),
    ("not counted once it is said", S + "LostInputs.swift", "        Stats.shared.bump(why.rawValue)\n        guard person else { return }\n", "        guard person else { return }\n        Stats.shared.bump(why.rawValue)\n"),
    ("a move says it too", S + "LostInputs.swift", "        guard person else { return }\n", ""),
    ("fingers at rest have a line", L, ".forwardUnlooked, .touchSame, .touchTakenBack:\n            return nil", ".forwardUnlooked, .touchTakenBack:\n            return nil\n        case .touchSame: return \"Native Touch: the same.\""),
    ("the touchscreen not ready, silent", T, "            lose(.touchNotReady, session)\n", ""),
    ("another device's fingers, silent", T, "            lose(.touchOtherDevice, session)\n", ""),
    ("off the display taken for the same again", T, "            off = off || outside.contains(f.id)\n", ""),
    ("a landing off the display, silent", T, "                    off = true\n", ""),
    ("the same again, silent", T, "            if !off, !unknown { lose(.touchSame, session) }\n", ""),
    ("a finger that never landed taken for one at rest", T, "        if unknown { lose(.touchNeverLanded, session) }\n", ""),
    ("a finger off the display said to have never landed", T, "} else if !outside.contains(f.id) {", "} else {"),
    ("taken back with nothing down", T, "        if !down.isEmpty { lose(.touchTakenBack, owner) }\n", "        lose(.touchTakenBack, owner)\n"),
    ("told twice", T, "        defer { lost = [] }\n", ""),
    ("the first one draws beside itself", S + "PenTablet.swift", "tipDown && owner != nil && owner != device }", "tipDown && owner != nil }"),
    ("a lifted pen still draws", S + "PenTablet.swift", "tipDown && owner != nil && owner != device }", "owner != nil && owner != device }"),
    ("the device says it each time", D + "UnsentInput.swift", "        if new { print(words) }", "        print(words)"),
    ("the device's next session hears nothing", D + "UnsentInput.swift", "        said = []\n", ""),
]
text = {rel: open(os.path.join(ROOT, rel), encoding="utf-8").read() for _, rel, _, _ in SCAN + MODULE}
if os.environ.get("MUTANTS_TEXT"):
    off = [f"{name}: {text[rel].count(old)}" for name, rel, old, _ in SCAN + MODULE if text[rel].count(old) != 1]
    print("\n".join(off) or f"all {len(SCAN + MODULE)} patterns match once"); sys.exit(1 if off else 0)
caught = 0
with tempfile.TemporaryDirectory() as t:
    for name, rel, old, new in SCAN:
        if text[rel].count(old) != 1: print(f"NOT APPLIED {name}: pattern found {text[rel].count(old)} times", flush=True); continue
        path = os.path.join(t, os.path.basename(rel))
        open(path, "w", encoding="utf-8").write(text[rel].replace(old, new))
        r = subprocess.run([sys.executable, "-I", os.path.join(HERE, "scan.py"), ROOT, f"{rel}={path}"], capture_output=True, text=True)
        fails = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
        hit = r.returncode == 1 and bool(fails)
        caught += hit
        print(f"{'caught' if hit else 'MISSED'} {name}{': ' + fails[0][5:115] if fails else ' ' + r.stderr[-300:]}", flush=True)
every = module.mutate("lost-input", MODULE, ROOT)
print(f"{caught + len(MODULE) if every else caught} of {len(SCAN + MODULE)} mutants caught")
sys.exit(0 if every and caught == len(SCAN) else 1)
