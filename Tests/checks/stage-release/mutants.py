"""Mutants of StageRelease.swift and StageWait.swift (Sources/SillHost) and of the way out's wiring (VirtualStage.swift, StreamCoordinator.swift):
each changes one file in one place, is compiled with the check (main.swift) and must make it fail. A mutant that does not
compile is not counted as caught. The wiring's mutants change the source the check reads as text, and are put back after.
The check unmutated must pass first: with it failing, every mutant would count as caught (2026-12-22: 54 of 54, 17 of them
caught by a case that failed without them).
usage: mutants.py [NAME...]   (H1 W14 ...: those alone)"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "stage-release")
os.makedirs(OUT, exist_ok=True)
RULE = "Sources/SillHost/StageRelease.swift"
WAIT = "Sources/SillHost/StageWait.swift"
STAGE = "Sources/SillHost/VirtualStage.swift"
COORD = "Sources/SillHost/StreamCoordinator.swift"
SIZER = "Sources/SillHost/WindowSizer.swift"      # its wiring too
HELD = "        if let held, !held.stage, let screen = again(held, then: then, now: now) {\n"
MOVED = "            return .at(read.offsetBy(dx: screen.frame.minX - held.frame.minX, dy: screen.frame.minY - held.frame.minY))\n"
LOST = "              held?.stage == true || stage.frame.origin == .zero || read.intersects(stage.frame),\n"
TWINS = "        return twins.count == 1 && then.filter({ $0.uuid == d.uuid }).count == 1 ? twins[0] : nil\n"
REST = "        return rest == others(last, than: gone) && rest.contains { $0.frame.origin == .zero }\n"
LEFT_NIL = "        guard let listed else { return true }\n        if same(listed, home) { return true }\n"
OVERLAP = "        return overlap.isNull || overlap.width <= 0 || overlap.height <= 0\n"
DECIDE = "        if leftStage(listed: listed, home: home, stage: stage) { return .remove(left: true) }\n        return elapsed >= commitDeadline ? .remove(left: false) : .wait\n"
AFTER = "        guard let listed else { return .gone }\n        return same(listed, settled ?? home) ? .stay : .putBack\n"
MUTANTS = [
    # The home follows its screen (Sill's display the main one)
    (RULE, "H1 the home kept as bare points", MOVED, "            return .at(read)\n"),
    (RULE, "H2 the screen that holds least of it", "        let held = then.filter { share($0) > 0 }.max { share($0) < share($1) }\n",
     "        let held = then.filter { share($0) > 0 }.min { share($0) < share($1) }\n"),
    (RULE, "H3 Sill's display a screen like another", HELD, "        if let held, let screen = again(held, then: then, now: now) {\n"),
    (RULE, "H4 moved sideways only", MOVED, "            return .at(read.offsetBy(dx: screen.frame.minX - held.frame.minX, dy: 0))\n"),
    (RULE, "H5 a screen known by its ID alone", "        if let same = now.first(where: { $0.id == d.id && $0.uuid == d.uuid }) { return same }\n",
     "        if let same = now.first(where: { $0.id == d.id }) { return same }\n"),
    (RULE, "H6 a screen plugged in again not known", TWINS, "        return nil\n"),
    (RULE, "H7 a twin guessed", TWINS, "        return twins.first\n"),
    (RULE, "H8 found on a display of Sill's since made again, left there", LOST,
     "              stage.frame.origin == .zero || read.intersects(stage.frame),\n"),
    (RULE, "H9 the place on Sill's display kept once its monitor went", LOST, "              held?.stage == true || stage.frame.origin == .zero,\n"),
    (RULE, "H14 its monitor gone, shifted points kept", LOST, "              held?.stage == true || read.intersects(stage.frame),\n"),
    (RULE, "H10 the displays believed at once", REST, "        return true\n"),
    (RULE, "H11 believed with no main display among them", REST, "        return rest == others(last, than: gone)\n"),
    (RULE, "H12 believed as they change", REST, "        return rest.contains { $0.frame.origin == .zero }\n"),
    (RULE, "H13 Sill's display's going taken for a change", REST, "        return rest == last && rest.contains { $0.frame.origin == .zero }\n"),
    (RULE, "H15 its resting place noted with Sill's display among them", "{ displays.filter { $0.id != gone } }\n", "{ displays }\n"),
    # The rule
    (RULE, "S1 the display removed at once (the order before 2026-11-12)", "    static let commitDeadline: Double = 1.0\n", "    static let commitDeadline: Double = 0\n"),
    (RULE, "S2 a 5 s deadline", "    static let commitDeadline: Double = 1.0\n", "    static let commitDeadline: Double = 5\n"),
    (RULE, "S3 the list read every 50 ms", "    static let pollInterval: Double = 0.01\n", "    static let pollInterval: Double = 0.05\n"),
    (RULE, "S4 a closed window waited for", LEFT_NIL, "        guard let listed else { return false }\n        if same(listed, home) { return true }\n"),
    (RULE, "S5 home not enough when the home reaches over the display", LEFT_NIL, "        guard let listed else { return true }\n"),
    (RULE, "S6 an edge touching the display counted as on it", OVERLAP, "        return overlap.isNull\n"),
    (RULE, "S7 any frame but home counted as on the display", OVERLAP, "        return false\n"),
    (RULE, "S8 the window never waited for (removed whatever it shows)", DECIDE, "        return .remove(left: leftStage(listed: listed, home: home, stage: stage))\n"),
    (RULE, "S9 the deadline always waited out", DECIDE, "        return elapsed >= commitDeadline ? .remove(left: leftStage(listed: listed, home: home, stage: stage)) : .wait\n"),
    (RULE, "S10 the deadline taken for the window's leaving", DECIDE,
     "        if leftStage(listed: listed, home: home, stage: stage) { return .remove(left: true) }\n        return elapsed >= commitDeadline ? .remove(left: true) : .wait\n"),
    (RULE, "S11 a deadline missed by a hair", DECIDE,
     "        if leftStage(listed: listed, home: home, stage: stage) { return .remove(left: true) }\n        return elapsed > commitDeadline ? .remove(left: false) : .wait\n"),
    (RULE, "S12 a closed window after the removal watched on", AFTER, "        guard let listed else { return .stay }\n        return same(listed, settled ?? home) ? .stay : .putBack\n"),
    (RULE, "S13 expected at its home even when kept elsewhere", AFTER, "        guard let listed else { return .gone }\n        return same(listed, home) ? .stay : .putBack\n"),
    (RULE, "S14 never put back", AFTER, "        guard let listed else { return .gone }\n        return .stay\n"),
    (RULE, "S15 always put back", AFTER, "        guard let listed else { return .gone }\n        return .putBack\n"),
    (RULE, "S16 no look after the removal", "    static let afterLook: Double = 1.5\n", "    static let afterLook: Double = 0\n"),
    (RULE, "S17 a 10 s look after", "    static let afterLook: Double = 1.5\n", "    static let afterLook: Double = 10\n"),
    (RULE, "S18 exact frames only", "    static let tolerance: CGFloat = 2\n", "    static let tolerance: CGFloat = 0\n"),
    (RULE, "S19 a 3 pt tolerance", "    static let tolerance: CGFloat = 2\n", "    static let tolerance: CGFloat = 3\n"),
    (RULE, "S20 height ignored in the same place", "            && abs(a.width - b.width) <= tolerance && abs(a.height - b.height) <= tolerance\n",
     "            && abs(a.width - b.width) <= tolerance\n"),
    # #426: where a stranger goes
    (RULE, "S21 always the main display (#426's loop)", "        if main != stage { return main }\n        return online.first { $0 != stage }\n",
     "        return main\n"),
    (RULE, "S22 never another display", "        return online.first { $0 != stage }\n", "        return nil\n"),
    (RULE, "S23 another display before the main one", "        if main != stage { return main }\n", "        if main != stage { return online.first { $0 != stage } }\n"),
    (RULE, "S24 the stage itself a home", "        return online.first { $0 != stage }\n", "        return online.first\n"),
    # #714: a window that hangs over from another display
    (RULE, "A1 every window over Sill's display a stranger", "        return meets(stage) && others.contains(where: meets)\n", "        return false\n"),
    (RULE, "A2 a window left on Sill's display stays", "        return meets(stage) && others.contains(where: meets)\n", "        return meets(stage)\n"),
    (RULE, "A3 one not over Sill's display counted", "        return meets(stage) && others.contains(where: meets)\n", "        return others.contains(where: meets)\n"),
    (RULE, "A4 a point inside the edge is not enough", "            return !i.isNull && i.width > 0 && i.height > 0\n        }\n        return meets(stage)",
     "            return !i.isNull && i.width > 1 && i.height > 1\n        }\n        return meets(stage)"),
    (RULE, "A5 an edge touching is enough", "            return !i.isNull && i.width > 0 && i.height > 0\n        }\n        return meets(stage)",
     "            return !i.isNull\n        }\n        return meets(stage)"),
    (RULE, "A6 lifted over what lies behind it", "        return front[..<at].filter { w in", "        return front.filter { w in"),
    (RULE, "A7 lifted over what lies beside it", "            return !i.isNull && i.width > 0 && i.height > 0 && hangsOver(", "            return hangsOver("),
    (RULE, "A8 its own sheet pushed aside", " && hangsOver(w.frame, stage: stage, others: others)\n", "\n"),
    (RULE, "A9 a second's wait", "    static let liftWait: Double = 0.3\n", "    static let liftWait: Double = 1\n"),
    (STAGE, "A10 hidden windows moved to the middle of the screen (0.7.0)", "rect.intersects(bounds),\n                  !StageRelease.hangsOver(rect, stage: bounds, others: others) else { continue }",
     "rect.intersects(bounds) else { continue }"),
    (STAGE, "A11 the picked window left under them", "        await liftOver()\n", ""),
    (COORD, "A12 a covered click leaves it under them", "stage.evictForeignWindows(); Task { await stage.liftOver() } }", "stage.evictForeignWindows() }"),
    (STAGE, "A13 raised at every placement", "        guard !over().isEmpty else { return }\n        _ = WindowSizer.raise", "        _ = WindowSizer.raise"),
    (STAGE, "A14 moved aside for good", "            asideGoesBack(id)\n", ""),
    (STAGE, "A15 put back over Sill's next display", "guard let self, self.display == nil else { return }\n            let back", "guard let self else { return }\n            let back"),
    (STAGE, "A16 put back though someone moved it since", ", StageRelease.same(live, w.put) else { continue }", ", !live.isEmpty else { continue }"),
    # The wait for another pick (#333)
    (WAIT, "P1 thirty seconds", "    static let seconds: Double = 10\n", "    static let seconds: Double = 30\n"),
    (WAIT, "P2 five seconds", "    static let seconds: Double = 10\n", "    static let seconds: Double = 5\n"),
    (WAIT, "P3 waits with nothing streaming", "        s.desktop && s.devices > 0", "        s.devices > 0"),
    (WAIT, "P4 waits with nobody there", "s.desktop && s.devices > 0 && s.allowed", "s.desktop && s.allowed"),
    (WAIT, "P5 waits on a locked Mac", " && s.allowed && s.realScreens", " && s.realScreens"),
    (WAIT, "P6 waits as the Mac's only display", " && s.realScreens > 0 && !s.sillsDesktop", " && !s.sillsDesktop"),
    (WAIT, "P7 waits beside the Virtual Desktop (#357)", " && !s.sillsDesktop && !s.shares", " && !s.shares"),
    (WAIT, "P8 waits with a monitor's number (#357)", " && !s.sillsDesktop && !s.shares", " && !s.sillsDesktop"),
    (WAIT, "P8b waits as the main display (#576)", " && !s.shares && !s.isMain", " && !s.shares"),
    (WAIT, "P9 never waits", "        s.desktop && s.devices > 0", "        false && s.desktop && s.devices > 0"),
    # The wiring
    (COORD, "W1 select's Desktop back to removing at once", "                await stage.releaseHome(keepingDisplay: waits)\n                if waits { stage.waitForPick() }\n",
     "                stage.release()\n"),
    (COORD, "W1b kept with nothing to end it", "                if waits { stage.waitForPick() }\n", ""),
    (COORD, "W1c a lock leaves the empty display", "        lookAtWaitingStage()                 // a display that waits, empty, for a pick goes at any lock (StageWait)\n", ""),
    (COORD, "W1d the last screen's going leaves it", "            self.lookAtWaitingStage()               // the last screen went (StageWait)\n", ""),
    (COORD, "W1e the Virtual Desktop's stop not weighed", "sillsDesktop: hasHeadlessDisplay || asksForSills,", "sillsDesktop: hasHeadlessDisplay,"),
    (STAGE, "W1f a pick leaves the wait running", "        endWait()                                             // a display that waited", "        // a display that waited"),
    (STAGE, "W1g the Desktop starting again lengthens the wait", "        guard waiting == nil, display != nil, placement == nil else { return }", "        guard display != nil, placement == nil else { return }"),
    (STAGE, "W1h an empty display macOS took starts the stream again", "        if !waited { onLost?() }", "        onLost?()"),
    (COORD, "W2 Virtual Display off back to removing at once", "await stage.leaveFullScreenIfNeeded(); await stage.releaseHome()\n                if case .window = source",
     "await stage.leaveFullScreenIfNeeded(); stage.release()\n                if case .window = source"),
    (COORD, "W3 Quit waits", "        stage.release()\n        releaseCheck?.cancel()\n", "        Task { await stage.releaseHome() }\n        releaseCheck?.cancel()\n"),
    (COORD, "W4 a pick of another window removes the display", "                    await stage.leaveFullScreenIfNeeded()\n                    await stage.releaseHome(keepingDisplay: catalog.fullScreen[id] == nil)",
     "                    await stage.leaveFullScreenIfNeeded()\n                    await stage.releaseHome()"),
    (STAGE, "W5 releaseWindow forgets the display it left", "            homeward = (p, display?.displayID)", "            homeward = (p, nil)"),
    (STAGE, "W6 the eviction centres on the main display again", "WindowSizer.homeFrame(size: (known?.frame ?? rect).size, on: target)",
     "WindowSizer.homeFrame(size: (known?.frame ?? rect).size)"),
    (STAGE, "W7 nowhere to go, moved all the same", "            if saidNowhereToEvict != d.displayID { print(StageRelease.nowhereToEvictLine); saidNowhereToEvict = d.displayID }\n            return\n",
     "            if saidNowhereToEvict != d.displayID { print(StageRelease.nowhereToEvictLine); saidNowhereToEvict = d.displayID }\n            break\n"),
    (SIZER, "W8 the picked window's home moved onto the stage", "WindowSizer.homeFrame(size: readFrame.size, on: display)", "WindowSizer.homeFrame(size: readFrame.size)"),
    (COORD, "W9 a cover on the stage not lifted over", "                if covered, WindowSizer.raise(element) { Stats.shared.bump(\"win.raised\") }\n            } else if",
     "            } else if"),
    (SIZER, "W10 the frame as it was read, wherever the displays are", "            case .at(let frame): return frame\n", "            case .at: return readFrame\n"),
    (SIZER, "W11 the displays not read with the window's frame", ",\n                         displays: Self.displaysNow())", ")"),
    (SIZER, "W12 another home without its displays", ",\n                                  displays: displays.isEmpty ? [] : StageRelease.others(WindowSizer.displaysNow(), than: gone ?? kCGNullDirectDisplay))", ")"),
    (STAGE, "W13 a picked window found on Sill's display goes back to it", "            p = p.homed(at: home)\n", ""),
    (STAGE, "W14 where it came to rest kept as bare points", "settled = listed.map { w.placement.homed(at: $0, off: d.displayID) }", "settled = w.placement"),
    (STAGE, "W17 where it came to rest noted with Sill's display", "w.placement.homed(at: $0, off: d.displayID)", "w.placement.homed(at: $0)"),
    (STAGE, "W15 the look after judges as the displays move", "            guard StageRelease.atRest(last: last, now: now, gone: gone) else { continue }\n", ""),
    (STAGE, "W16 the displays read once Sill's has gone", "        let displays = WindowSizer.displaysNow(), gone = d.displayID\n", "        let gone = d.displayID\n"),
]
if sys.argv[1:]: MUTANTS = [m for m in MUTANTS if m[1].split()[0] in sys.argv[1:]]
plain = os.path.join(OUT, "unmutated")
subprocess.run(["swiftc", "-O", os.path.join(ROOT, RULE), os.path.join(ROOT, WAIT), os.path.join(SP, "main.swift"), "-o", plain], check=True)
r = subprocess.run([plain], capture_output=True, text=True, timeout=600)
if r.returncode != 0:
    print("the check fails without a mutant, so none is judged:\n" + "\n".join(r.stdout.splitlines()[-5:])); sys.exit(1)
caught = 0
originals = {}
for path, name, old, new in MUTANTS:
    full = os.path.join(ROOT, path)
    orig = originals.setdefault(path, open(full).read())
    if orig.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {orig.count(old)} times)"); continue
    exe = os.path.join(OUT, "mutant")
    if os.path.exists(exe): os.remove(exe)
    pure = path in (RULE, WAIT)
    sources = [os.path.join(ROOT, p) for p in (RULE, WAIT) if p != path]
    try:
        if pure:
            sources.append(os.path.join(OUT, os.path.basename(path)))
            open(sources[-1], "w").write(orig.replace(old, new, 1))
        else:
            open(full, "w").write(orig.replace(old, new, 1))
        c = subprocess.run(["swiftc", "-O", *sources, os.path.join(SP, "main.swift"), "-o", exe], capture_output=True, text=True)
        if c.returncode != 0:
            print(f"{name}: did not compile: {c.stderr.strip().splitlines()[0] if c.stderr.strip() else ''}"); continue
        r = subprocess.run([exe], capture_output=True, text=True, timeout=600)
    finally:
        if not pure: open(full, "w").write(orig)
    failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
    if r.returncode != 0:
        caught += 1
        print(f"{name}: caught ({failed[0][:110] if failed else f'exit {r.returncode}'})")
    else:
        print(f"{name}: NOT CAUGHT")
for f in ("StageRelease.swift", "StageWait.swift"):
    if os.path.exists(os.path.join(OUT, f)): os.remove(os.path.join(OUT, f))
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
