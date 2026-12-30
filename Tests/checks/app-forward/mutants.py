"""Mutants of AppForward.swift (Sources/SillHost) and of its use in StreamCoordinator.swift, which the check reads as text:
each changes one of them in one place and must make the check (main.swift) fail. A mutant that does not compile is not counted
as caught. usage: mutants.py [R1 C2 …]   (only those, by their first word)"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "app-forward")
os.makedirs(OUT, exist_ok=True)
RULE = os.path.join(ROOT, "Sources/SillHost/AppForward.swift")
HOST = os.path.join(ROOT, "Sources/SillHost/StreamCoordinator.swift")      # read by the check as text, never compiled here
MUTANTS = [
    ("R1 asked though nobody wants it", "rule", "        guard wanted.still else { return came }\n", ""),
    ("R2 asked on after no answer", "rule", "guard came.answered, !steps.isEmpty, wanted.still,", "guard !steps.isEmpty, wanted.still,"),
    ("R3 its window looked for though another streams", "rule", "!steps.isEmpty, wanted.still, let w", "!steps.isEmpty, let w"),
    ("R4 raised over the new source", "rule", "for step in steps where wanted.still {", "for step in steps {"),
    ("R5 the raise not told", "rule", "came.raised = raise(w)", "_ = raise(w)"),
    ("R6 on the caller's thread", "rule", "            queue.async {\n", "            do {\n"),
    ("R7 no end to an app that never answers", "rule", "                guard open.end() else { return }\n                wanted.end()", "                return; ()\n                wanted.end()"),
    ("R8 a late answer still acts", "rule", "                wanted.end()\n", ""),
    ("R9 an end after half a second", "rule", "longest: TimeInterval = 5", "longest: TimeInterval = 0.5"),
    ("R10 wanted for ever", "rule", "defer { on = false; lock.unlock() }; return on", "defer { lock.unlock() }; return on"),
    ("C1 a click asks on the main thread, as before", "host", "            let did = await self.bringForward(steps,", "            if notActive { _ = self.activate(pid: pid) }\n            let did = await self.bringForward(steps,"),
    ("C2 a pick does", "host", "        let came = await bringForward([.raise, .key], pid: known.pid,", "        _ = activate(pid: known.pid)\n        let came = await bringForward([.raise, .key], pid: known.pid,"),
    ("C3 a menu does", "host", "        let came = await bringForward([.key], pid: frontmost ? nil : pid,", "        if let e = sizer.element(for: w) { WindowSizer.makeKey(e) }\n        let came = await bringForward([.key], pid: frontmost ? nil : pid,"),
    ("C4 Close does", "host", "return await pressed(cmd.action, element: p.element)", "return WindowSizer.perform(cmd.action, element: p.element)"),
    ("C5 a button's press does", "host", "        await AppReach.run(on: AppReach.waited) { WindowSizer.perform(action, element: element) }", "        WindowSizer.perform(action, element: element)"),
    ("C6 the hold ends before the app has answered", "host", "holdUntil = now + AppForward.longest + 0.5", "holdUntil = now + Self.activationTimeout"),
    ("C7 asked again while it has not answered", "host", "guard now - lastActivationAt > 2, forwarding == nil else { LostInputs", "guard now - lastActivationAt > 2 else { LostInputs"),
    ("C8 never asked again", "host", "            if self.forwarding === wanted { self.forwarding = nil }\n", ""),
    ("C9 lets go of another source's hold", "host", "            guard self.heldReleases == turn else { return }\n", ""),
    ("C10 an old window's app goes on", "host", "        forwarding?.end()  ", "        // forwarding?.end()  "),
    ("C11 captured though locked meanwhile", "host", "                    if !lockAllowed.windows { await lockedMidSwitch(source); return }       // locked while its app was asked\n", ""),
    ("C12 asked for its size after no answer", "host", "if acts, answers, lockAllowed", "if acts, lockAllowed"),
    ("C13 held on for an app that did not answer", "host", "                LostInputs.count(.forwardLate, from: device)\n                self.releaseHeldInput()\n", "                LostInputs.count(.forwardLate, from: device)\n"),
]
if sys.argv[1:]: MUTANTS = [m for m in MUTANTS if m[0].split()[0] in sys.argv[1:]]
caught = 0
for name, key, old, new in MUTANTS:
    path = RULE if key == "rule" else HOST
    src = open(path).read()
    n = src.count(old)
    if n != 1:
        print(f"{name}: NOT APPLIED (pattern found {n} times)"); continue
    rule, host = os.path.join(OUT, "mutant-AppForward.swift"), os.path.join(OUT, "mutant-text-StreamCoordinator.swift")
    open(rule, "w").write(src.replace(old, new) if key == "rule" else open(RULE).read())
    open(host, "w").write(src.replace(old, new) if key == "host" else open(HOST).read())
    b = subprocess.run(["swiftc", "-O", rule, os.path.join(SP, "main.swift"), "-o", os.path.join(OUT, "mutant")], capture_output=True, text=True)
    if b.returncode != 0:
        print(f"{name}: DOES NOT COMPILE\n{b.stderr[:600]}"); continue
    try:
        r = subprocess.run([os.path.join(OUT, "mutant"), host], capture_output=True, text=True, timeout=60)
        code, failed = r.returncode, [l[5:] for l in r.stdout.splitlines() if l.startswith("FAIL")]
    except subprocess.TimeoutExpired:
        code, failed = -9, ["(never ended)"]
    ok = code != 0
    caught += ok
    print(f"{'caught' if ok else 'MISSED'} {name}: {len(failed)} failing, e.g. {[f[:110] for f in failed[:2]]}")
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
