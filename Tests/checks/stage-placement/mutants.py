"""Mutants of StagePlacementWait.swift (Sources/SillHost, PR #497): each changes it in one place, is compiled with the
check (main.swift) and must make it fail (a precondition stops it). A mutant that does not compile is not counted as
caught. The wiring's (WIRING) change StreamCoordinator.swift, which the check reads as text, and are put back after.
usage: mutants.py"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "stage-placement")
os.makedirs(OUT, exist_ok=True)
SRC = os.path.join(ROOT, "Sources/SillHost/StagePlacementWait.swift")
orig = open(SRC).read()
MUTANTS = [
    # The wait for the window server (`wait`)
    ("W1 the size AX took ignored", "        let taken = axSize.flatMap { size in\n            before.map { !sameSize(size, $0.size) } == true ? size : nil\n        }\n",
     "        let taken: CGSize? = nil\n"),
    ("W2 half a second for an AX-accepted size too", ".milliseconds(taken == nil ? 500 : 1000)", ".milliseconds(500)"),
    ("W3 the old size counted while the new one is pending",
     "let pending = taken != nil && before.map { sameSize(live.size, $0.size) } == true", "let pending = false"),
    ("W4 AX's size accepted only at the target's origin", "taken.map({ sameSize(live.size, $0) }) == true",
     "taken.map({ close(live, CGRect(origin: target.origin, size: $0)) }) == true"),
    ("W5 a refit's stillness without its 160 ms", "!refitting || sampledAt - stableSince >= .milliseconds(160)", "true"),
    ("W6 a window gone from the list waited for", "                if same >= 3 { return (nil, false) }\n", ""),
    ("W7 stillness after one read", "if !pending, same >= 3,", "if !pending, same >= 1,"),
    ("W8 the target's size alone settles a first placement",
     "(refitting && sameSize(live.size, target.size)) ||", "sameSize(live.size, target.size) ||"),
    # The move onto the stage (`cross`)
    ("C1 one try at the move", "for _ in 0..<2 where !inside(live) {", "for _ in 0..<1 where !inside(live) {"),
    ("C2 ten reads a try", "            for sample in 0...25 {", "            for sample in 0...10 {"),
    ("C3 a window already on the stage moved again", "for _ in 0..<2 where !inside(live) {", "for _ in 0..<2 {"),
    # The hold on a window's choice (`StageSelectionHold`)
    ("H1 the owner ignored", "self.window == window && self.owner == owner", "self.window == window"),
    ("H2 a restored window held off the stage", "        case .restored: return false\n", "        case .restored: return true\n"),
    ("H3 a restored window never fitted again", "case .restored(let fit): return fit.map { StagePlacementWait.sameSize($0, size) } == true",
     "case .restored: return true"),
    ("H4 a refused move never fitted", "        case .moveRefused: return false\n        case .takenBack: return true\n",
     "        case .moveRefused: return true\n        case .takenBack: return true\n"),
    ("H5 a fit ends a refused move's hold", "var endsWithFit: Bool { !blocksStaging }", "var endsWithFit: Bool { true }"),
    ("H6 a fit never ends a restored window's hold", "var endsWithFit: Bool { !blocksStaging }", "var endsWithFit: Bool { false }"),
    # A window something else keeps taking back (`StagePull`, #714)
    ("T1 put back without end", "        return times.count >= Self.most\n", "        return false\n"),
    ("T2 let go at the second", "    static let most = 3\n", "    static let most = 2\n"),
    ("T3 let go only at the fourth", "    static let most = 3\n", "    static let most = 4\n"),
    ("T4 only a quick manager counts", "    static let within: TimeInterval = 60\n", "    static let within: TimeInterval = 10\n"),
    ("T5 one now and then adds up", "        times = times.filter { now - $0 <= Self.within } + [now]\n", "        times += [now]\n"),
    ("T6 a minute to the second is too long", "now - $0 <= Self.within", "now - $0 < Self.within"),
    ("T7 two windows counted as one", "        if window != self.window || owner != self.owner { times = [] }\n", ""),
    ("T8 a reused window number counted on", "        if window != self.window || owner != self.owner { times = [] }\n",
     "        if window != self.window { times = [] }\n"),
    ("T9 let go, and put back on the stage", "        case .moveRefused, .takenBack: return true\n        case .restored: return false\n",
     "        case .moveRefused: return true\n        case .restored, .takenBack: return false\n"),
    ("T10 let go, and sized all the same", "        case .takenBack: return true\n        case .restored(let fit)", "        case .takenBack: return false\n        case .restored(let fit)"),
    ("T11 any new size is a taking back", "        !StagePlacementWait.sameSize(from, fitted) && StagePlacementWait.sameSize(from, now)\n",
     "        !StagePlacementWait.sameSize(from, fitted) && !StagePlacementWait.sameSize(fitted, now)\n"),
    ("T12 a fit that changed nothing counts", "        !StagePlacementWait.sameSize(from, fitted) && StagePlacementWait.sameSize(from, now)\n",
     "        StagePlacementWait.sameSize(from, now)\n"),
]
COORD = os.path.join(ROOT, "Sources/SillHost/StreamCoordinator.swift")
WIRING = [
    ("C1w off Sill's display, not counted", "if stage.windowLeftDisplay { takenBack(id); await select(active); return }", "if stage.windowLeftDisplay { await select(active); return }"),
    ("C2w sized back in place, not counted", "?.size ?? scw.frame.size) { takenBack(id) }", "?.size ?? scw.frame.size) {}"),
    ("C3w the fit's sizes not noted", "        defer { fitFrom = (window.windowID, from, fit.after.size) }\n", ""),
    ("C4w let go in words only", "        stageHold = StageSelectionHold(window: id, owner: owner, reason: .takenBack)\n", ""),
    ("C5w a pick does not count anew", "{ stageHold = nil; stagePull = StagePull(); fitFrom = nil }", "{ stageHold = nil }"),
    ("C6w let go and left on Sill's display", "            if letGo {\n                await stage.releaseHome()\n", "            if letGo {\n"),
    ("C7w home behind other windows", "if comeForward || letGo, !shuttingDown, acts", "if comeForward, !shuttingDown, acts"),
]
caught = 0
exe = os.path.join(OUT, "wiring")
subprocess.run(["swiftc", "-O", SRC, os.path.join(SP, "main.swift"), "-o", exe], check=True)
if subprocess.run([exe], capture_output=True, cwd=ROOT, timeout=120).returncode != 0:
    print("the check fails without a mutant, so none is judged"); sys.exit(1)
coord = open(COORD).read()
for name, old, new in WIRING:
    if coord.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {coord.count(old)} times)"); continue
    try:
        open(COORD, "w").write(coord.replace(old, new, 1))
        code = subprocess.run([exe], capture_output=True, cwd=ROOT, timeout=120).returncode
    finally:
        open(COORD, "w").write(coord)
    caught += code != 0
    print(f"{name}: {'caught' if code != 0 else 'NOT CAUGHT'}")
for name, old, new in MUTANTS:
    if orig.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {orig.count(old)} times)"); continue
    path = os.path.join(OUT, "StagePlacementWait.swift")
    exe = os.path.join(OUT, "mutant")
    if os.path.exists(exe): os.remove(exe)
    open(path, "w").write(orig.replace(old, new, 1))
    b = subprocess.run(["swiftc", "-O", path, os.path.join(SP, "main.swift"), "-o", exe], capture_output=True, text=True)
    if b.returncode != 0:
        print(f"{name}: did not compile: {b.stderr.strip().splitlines()[0] if b.stderr.strip() else ''}"); continue
    try:
        r = subprocess.run([exe], capture_output=True, text=True, cwd=ROOT, timeout=120)
        code = r.returncode
        why = (r.stderr.strip().splitlines() or [f"exit {code}"])[-1][:120]
    except subprocess.TimeoutExpired:
        code, why = -1, "ran past 120 s"
    if code != 0:
        caught += 1
        print(f"{name}: caught ({why})")
    else:
        print(f"{name}: NOT CAUGHT")
if os.path.exists(os.path.join(OUT, "StagePlacementWait.swift")): os.remove(os.path.join(OUT, "StagePlacementWait.swift"))
total = len(MUTANTS) + len(WIRING)
print(f"{caught} of {total} mutants caught")
sys.exit(0 if caught == total else 1)
