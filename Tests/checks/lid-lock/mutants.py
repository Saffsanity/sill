"""Mutants of LidLock.swift (Sources/SillHost) and of its wiring (StreamCoordinator.swift, PrivacyLock.swift): each changes
one file in one place, is compiled with the check (main.swift) and must make it fail. A mutant that does not compile is
not counted as caught. The wiring's mutants change the source the check reads as text, and are put back after.
usage: mutants.py"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "lid-lock")
os.makedirs(OUT, exist_ok=True)
RULE = "Sources/SillHost/LidLock.swift"
COORD = "Sources/SillHost/StreamCoordinator.swift"
PRIV = "Sources/SillHost/PrivacyLock.swift"
RESTART = "Sources/SillHost/CaptureRestart.swift"
WAIT = "Sources/SillHost/AnswerWithin.swift"
WATCHER = "Sources/SillHost/LidWatcher.swift"
COMPILED = [RULE, RESTART, WAIT]
MUTANTS = [
    # The lock
    (RULE, "L1 no settle (a lock macOS makes is not waited for)", "    static let settle: Double = 1\n", "    static let settle: Double = 0\n"),
    (RULE, "L2 a lid closed at launch counts as a closing",
     "            guard let was = lidClosed else {\n                spent = true            // closed at launch: no closing of Sill's to lock for\n                return .none\n            }\n",
     "            let was = lidClosed ?? false\n"),
    (RULE, "L3 locked again and again in one closing", "            spent = true\n            return .lock(", "            return .lock("),
    (RULE, "L4 a lock by anyone does not spend the closing", "            case .locked:\n                spent = true ", "            case .locked:\n                spent = false "),
    (RULE, "L5 locked with a real screen working", "            guard realScreens == 0 else { return .none }", "            guard realScreens >= 0 else { return .none }"),
    (RULE, "L6 locked when the setting never asks", "            case .never: return .none ", "            case .never: delay = 0 "),
    (RULE, "L7 the setting's delay ignored", "            case .after(let s): delay = max(s, 0)", "            case .after: delay = 0"),
    (RULE, "L8 an unreadable setting never locks", "            case .unknown: delay = 0", "            case .unknown: return .none"),
    (RULE, "L9 a new closing keeps the last one spent", "                closedAt = now          // a new closing\n                spent = false\n", "                closedAt = now          // a new closing\n"),
    (RULE, "L10 off read as not known", '            if l.contains("screenlock is off") { return .never }', '            if l.contains("screenlock is off") { return .unknown }'),
    (RULE, "L11 immediately read as not known", '            if rest.hasPrefix("immediate") { return .after(0) }', '            if rest.hasPrefix("immediate") { return .unknown }'),
    (RULE, "L12 waited out off console", "            case .offConsole, .unknown:\n                return .none", "            case .offConsole, .unknown:\n                break"),
    # The main display
    (RULE, "M1 never put back for a real screen", "            return realScreens > 0 || sills == nil ? .restore : .leave", "            return sills == nil ? .restore : .leave"),
    (RULE, "M2 never put back when Sill's display goes", "            return realScreens > 0 || sills == nil ? .restore : .leave", "            return realScreens > 0 ? .restore : .leave"),
    (RULE, "M3 made main beside a real screen", "        guard realScreens == 0, let sills, sills != 0, main != sills, tried != sills else", "        guard let sills, sills != 0, main != sills, tried != sills else"),
    (RULE, "M4 a refusal tried again in a loop", "        guard realScreens == 0, let sills, sills != 0, main != sills, tried != sills else", "        guard realScreens == 0, let sills, sills != 0, main != sills else"),
    (RULE, "M5 only Sill's display moved", "        return origins.mapValues { CGPoint(x: $0.x - o.x, y: $0.y - o.y) }", "        var m = origins; m[id] = .zero; return m"),
    (RULE, "M6 a gone display put back too", "        recorded.filter { online.contains($0.key) }", "        recorded"),
    # The words
    (RULE, "B1 said with a real screen working", "        screenLocked && desktopOnSills && realScreens == 0", "        screenLocked && desktopOnSills"),
    (RULE, "B2 said off Sill's display", "        screenLocked && desktopOnSills && realScreens == 0", "        screenLocked && realScreens == 0"),
    # The wiring
    (COORD, "W1 the lid's opening releases nothing (the Desktop button's stale stop)", "        arrangeMain()\n        lookAtVirtualDesktop()\n        releaseHeadlessDisplayIfDone()\n        lookAtLid()\n        Task { @MainActor in await self.followDesktopDisplay(look: true) }",
     "        arrangeMain()\n        lookAtVirtualDesktop()\n        lookAtLid()\n        Task { @MainActor in await self.followDesktopDisplay(look: true) }"),
    (COORD, "W2 an unlock releases nothing", "        if !now.locked {\n            lookAtDisplays()\n            arrangeMain()\n            releaseHeadlessDisplayIfDone()\n        }",
     "        if !now.locked {\n            lookAtDisplays()\n            arrangeMain()\n        }"),
    (COORD, "W3 no poll of the lid", "        if lidLooks, testHeadlessFile == nil, let seen = lastDisplaysSeen, WindowCatalog.lidClosed() != seen.lidClosed { lidChanged() }\n", ""),
    (COORD, "W4 put back after the never-main rule", "            self.arrangeMain()                      // put back before the never-main rule reads the main display\n            self.lookAtVirtualDesktop()             // its role, the never-main rule (VirtualDesktopLife)\n",
     "            self.lookAtVirtualDesktop()             // its role, the never-main rule (VirtualDesktopLife)\n            self.arrangeMain()                      // put back before the never-main rule reads the main display\n"),
    (COORD, "W5 Quit leaves the arrangement", "        restoreMain()        // the arrangement as it was", "        // restoreMain()        // the arrangement as it was"),
    (COORD, "W6 the arrangement for the session (kept after a crash)", "        return CGCompleteDisplayConfiguration(config, remember ? .permanently : .forAppOnly).rawValue", "        return CGCompleteDisplayConfiguration(config, remember ? .permanently : .forSession).rawValue"),
    (COORD, "W6b the lid's arrangement kept by macOS", "            let code = Self.configureOrigins(shifted)\n", "            let code = Self.configureOrigins(shifted, remember: true)\n"),
    (COORD, "W6c its way back kept by macOS", "Self.configureOrigins(back)\n", "Self.configureOrigins(back, remember: true)\n"),
    (COORD, "W6d kept unless said otherwise", "[UInt32: CGPoint], remember: Bool = false) -> Int32 {", "[UInt32: CGPoint], remember: Bool = true) -> Int32 {"),
    (COORD, "W7 a lock or unlock not looked at by the lid's rule", "        // The closed lid's lock: a lock by anyone spends the closing, so the unlock that follows stands (LidLock).\n        lookAtLid()\n",
     "        // The closed lid's lock: a lock by anyone spends the closing, so the unlock that follows stands (LidLock).\n"),
    (COORD, "W8 the lock not asked", "            privacy.lockForLid(line)", "            print(line)"),
    (COORD, "W9 the list's field never set", "        if lockOnSillsSent { shown.lockOnSills = true }", "        if lockOnSillsSent { shown.lockOnSills = nil }"),
    (COORD, "W10 a synthetic host reads this Mac's lid", "    private var lidLooks: Bool { !synthetic || testHeadlessFile != nil }", "    private var lidLooks: Bool { true }"),
    (PRIV, "W11 the lid's lock not through the locker", "        locker.lock { [locker] call in", "        ({ (done: @escaping @Sendable (PrivacyPolicy.Call) -> Void) in done(.made) })({ call in"),
    # The closing's picture (Noah's third try, 23:01:47)
    (RULE, "N1 a closing with a monitor counts", "            noScreen = realScreens == 0\n            return true", "            noScreen = true\n            return true"),
    (RULE, "N2 at once with a monitor working now", "        func atOnce(realScreens: Int) -> Bool { noScreen && realScreens == 0 }", "        func atOnce(realScreens: Int) -> Bool { noScreen }"),
    (RULE, "N3 a lid closed at launch is a closing", "            guard let was = lidClosed, !was else { return false }   // closed at launch, or no change", "            guard lidClosed != true else { return false }"),
    (RULE, "N4 the opening keeps it", "                noScreen = false            // opened: the next closing starts afresh\n", ""),
    (RULE, "N5 made with no device", "        atOnce && devices > 0 && showing && !sills && gate", "        atOnce && showing && !sills && gate"),
    (RULE, "N6 made for a device shown nothing", "        atOnce && devices > 0 && showing && !sills && gate", "        atOnce && devices > 0 && !sills && gate"),
    (RULE, "N7 made past the switch", "        atOnce && devices > 0 && showing && !sills && gate", "        atOnce && devices > 0 && showing && !sills"),
    (RULE, "N8 nothing made at the closing", "        atOnce && devices > 0 && showing && !sills && gate", "        false"),
    (COORD, "W12 the settle waited at a closing", "            if !lidClosing.atOnce(realScreens: displayWatch.real) {\n                guard await headlessDisplaySettled() else { return }\n            }",
     "            guard await headlessDisplaySettled() else { return }"),
    (COORD, "W13 nothing at the closing", "        if closed { keepPictureThroughLid(.closing) } else { endLidAwake() }", "        if !closed { endLidAwake() }"),
    (COORD, "W14 the lid's line at every notification", "        if closed != lidSaid { print(", "        if true { print("),
    (COORD, "W15 nothing at a wake", "                    if !sleep { self.lookAtDisplays(); self.keepPictureThroughLid(.wake) }\n", ""),
    (COORD, "W16 nothing at a tap", "        keepPictureThroughLid(.tap)          // a tap's wake with the lid closed (LidLock.Closing)\n", ""),
    (COORD, "W17 the look that sees the closing does nothing", "        if newClosing { keepPictureThroughLid(.closing) }       // whichever look saw it first (LidLock.Closing)\n", ""),
    (COORD, "W18 the restart stopped by any lock", "                               locked: CaptureRestart.lockStops(wanted, locked: lockReading.locked,",
     "                               locked: lockReading.locked || CaptureRestart.lockStops(wanted, locked: lockReading.locked,"),
    (COORD, "W19 a closing's try waits for a display", "            if !synthetic, catalog.display == nil, !lidClosing.atOnce(realScreens: displayWatch.real) {", "            if !synthetic, catalog.display == nil {"),
    (COORD, "W20 Quit keeps the hold", "        restoreMain()        // the arrangement as it was (macOS also puts back an app-only change when Sill exits)\n        endLidAwake()\n",
     "        restoreMain()        // the arrangement as it was (macOS also puts back an app-only change when Sill exits)\n"),
    (WATCHER, "W21 the hold of the wrong kind", "        guard IOPMAssertionCreateWithName(\"NetworkClientActive\" as CFString,", "        guard IOPMAssertionCreateWithName(\"PreventUserIdleSystemSleep\" as CFString,"),
]
originals = {}
caught = 0
for path, name, old, new in MUTANTS:
    full = os.path.join(ROOT, path)
    orig = originals.setdefault(path, open(full).read())
    if orig.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {orig.count(old)} times)"); continue
    exe = os.path.join(OUT, "mutant")
    if os.path.exists(exe): os.remove(exe)
    srcs = [os.path.join(ROOT, f) for f in COMPILED]
    try:
        if path in COMPILED:
            src = os.path.join(OUT, os.path.basename(path))
            open(src, "w").write(orig.replace(old, new, 1))
            srcs[COMPILED.index(path)] = src
        else:
            open(full, "w").write(orig.replace(old, new, 1))
        c = subprocess.run(["swiftc", "-O"] + srcs + [os.path.join(SP, "main.swift"), "-o", exe], capture_output=True, text=True)
        if c.returncode != 0:
            print(f"{name}: did not compile: {c.stderr.strip().splitlines()[0] if c.stderr.strip() else ''}"); continue
        r = subprocess.run([exe, ROOT], capture_output=True, text=True, timeout=600)
    finally:
        if path not in COMPILED: open(full, "w").write(orig)
    failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
    if r.returncode != 0:
        caught += 1
        print(f"{name}: caught ({failed[0][:110] if failed else f'exit {r.returncode}'})")
    else:
        print(f"{name}: NOT CAUGHT")
for f in COMPILED:
    if os.path.exists(os.path.join(OUT, os.path.basename(f))): os.remove(os.path.join(OUT, os.path.basename(f)))
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
