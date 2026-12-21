"""screenless-lock's mutants: the rules the lock on a Mac with no screen rests on, each changed in one place, and their
wiring (StreamCoordinator.swift and PrivacyLock.swift, which the check reads as text); each must make main.swift fail.
Each rule has mutants of its own in its own check (privacy, virtual-display-api, lock-policy, display-wake,
virtual-desktop); these are the ones that would leave a Mac with no screen locked with nobody able to get in, or
unlocked with everything there. usage: mutants.py ROOT"""
import os, sys, tempfile
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
CHECK = "screenless-lock"
PRIVACY = "Sources/SillHost/PrivacyPolicy.swift"
LOCK = "Sources/SillHost/LockPolicy.swift"
DISPLAY = "Sources/SillHost/VirtualDisplay.swift"
WAKE = "Sources/SillHost/DisplayWake.swift"
GUARD = "Sources/SillHost/DisplayMakeGuard.swift"
COORD = "Sources/SillHost/StreamCoordinator.swift"
GLUE = "Sources/SillHost/PrivacyLock.swift"
RULES = [
    # When Sill locks it.
    ("a Mac with no screen never locked (as before 2026-12-21)", PRIVACY, "return roles.contains(.sillDesktop) ? .sills : .nowhere(.notThere)", "return .nowhere(.notThere)"),
    ("locked though Sill's display isn't there", PRIVACY, "return roles.contains(.sillDesktop) ? .sills : .nowhere(.notThere)", "return .sills"),
    ("locked whatever a device lacks", PRIVACY, "        if let missing = back().missing { return .nowhere(missing) }\n", ""),
    ("locked with Sill's display turned off", PRIVACY, "            if !switchOn { return .switchedOff }\n", ""),
    ("locked while the guard for #380 holds", PRIVACY, "            if held { return .held }\n", ""),
    ("locked with no Screen Recording", PRIVACY, "            if !screenRecording { return .noScreenRecording }\n", ""),
    ("locked with no Accessibility", PRIVACY, "            if !accessibility { return .noAccessibility }\n", ""),
    ("locked with no device paired any more", PRIVACY, "            return paired ? nil : .unpaired\n", "            return nil\n"),
    ("locked after a visit of a device that isn't paired", PRIVACY, "shows == .sills && !pairedSeen ? NoDisplay.unpaired : shows.why", "shows.why"),
    ("a Mac with a monitor asked for a paired device too", PRIVACY, "shows == .sills && !pairedSeen ?", "shows.why == nil && !pairedSeen ?"),
    # Sill's display stays, and is made again.
    ("Sill's display goes with the last device", DISPLAY, "            guard real > 0 else { return .keep }\n", "            guard real > 0 else { return .release }\n"),
    ("never made again at a locked screen", LOCK, "static func makesDesktopDisplay(_ r: Reading) -> Bool { r != .offConsole }", "static func makesDesktopDisplay(_ r: Reading) -> Bool { r == .unlocked }"),
    ("never made again once the screens slept", DISPLAY, "static func screensAsleep(said: Bool, active: Int) -> Bool { said && active == 0 }", "static func screensAsleep(said: Bool, active: Int) -> Bool { active == 0 }"),
    ("made again too late", DISPLAY, "        static let settleCap: Double = 3\n", "        static let settleCap: Double = 30\n"),
    ("a wake waited out for long", DISPLAY, "        static let hysteresis: Double = 2\n", "        static let hysteresis: Double = 20\n"),
    ("made with the person's switch off", DISPLAY, "        !hasDisplay && clientCount > 0 && appKitLoop && !synthetic && apiAvailable && screenRecording && onConsole && !guardHolds\n            && switchOn",
     "        !hasDisplay && clientCount > 0 && appKitLoop && !synthetic && apiAvailable && screenRecording && onConsole && !guardHolds"),
    ("the guard never holds", GUARD, "static func holds(stops: Int) -> Bool { stops >= tripAt }", "static func holds(stops: Int) -> Bool { false }"),
    # The device that comes back.
    ("a connection wakes no locked Mac", LOCK, "                           wakeOnConnect: lockScreenStreams, wakeOnActivity: true)", "                           wakeOnConnect: false, wakeOnActivity: true)"),
    ("a connection declares nothing", WAKE, "        case .connect:\n            return .connect\n", "        case .connect:\n            return nil\n"),
    ("the lock screen never streams", LOCK, "    static let lockScreenStreams = true\n", "    static let lockScreenStreams = false\n"),
    ("the Desktop refused at a locked screen", LOCK, "        case .pick: return .take\n", "        case .pick: return .refuse(.pick)\n"),
    ("nobody types at a locked screen", LOCK, "        case .paired: return paired\n", "        case .paired: return false\n"),
]
WIRING = [
    ("the way back in never asked", COORD, "        privacy.wayBack = { [weak self] in self?.wayBackIn() ?? PrivacyPolicy.WayBack() }\n", ""),
    ("the person's switch not read", COORD, "switchOn: config.headlessDisplay, held: displayGuard?.holds ?? false,", "held: displayGuard?.holds ?? false,"),
    ("the guard not read", COORD, "switchOn: config.headlessDisplay, held: displayGuard?.holds ?? false,", "switchOn: config.headlessDisplay,"),
    ("Accessibility not read", COORD, "                                     accessibility: scripted || AXIsProcessTrusted(),\n", ""),
    ("the paired devices not read", COORD, "                                     paired: status.snapshot.remote?.paired.isEmpty == false)", "                                     paired: true)"),
    ("every device told as paired", COORD, "paired: self.sessionPaired(ObjectIdentifier(connection)))", "paired: true)"),
    ("the last device takes Sill's display with it", COORD, "                    if self.catalog.clientCount == 0 { self.releaseHeadlessDisplayIfDone() }\n                }\n                // The Virtual Desktop",
     "                    if self.catalog.clientCount == 0 { self.removeHeadlessDisplay() }\n                }\n                // The Virtual Desktop"),
    ("the glue takes the way back in for granted", GLUE, "back: wayBack())", "back: PrivacyPolicy.WayBack())"),
    ("the glue reads the active displays alone", GLUE, "WindowCatalog.onlineDisplayIDs().map", "WindowCatalog.activeDisplayIDs().map"),
]

root = os.path.abspath(sys.argv[1])
caught = 0


def judge(name, exe):
    code, out = module.run(exe, CHECK, root)
    failed = [l[5:] for l in out.splitlines() if l.startswith("FAIL")]
    print(f"{'caught' if code != 0 else 'MISSED'} {name}: {len(failed)} failing{f', e.g. {failed[0][:120]}' if failed else f' (exit {code})'}", flush=True)
    return code != 0


def changed(name, rel, old, new):
    text = open(os.path.join(root, rel), encoding="utf-8").read()
    if text.count(old) != 1:
        print(f"NOT APPLIED {name}: pattern found {text.count(old)} times", flush=True)
        return None
    return text.replace(old, new)


with tempfile.TemporaryDirectory() as t:
    exe = os.path.join(t, "m")
    for name, rel, old, new in RULES:
        text = changed(name, rel, old, new)
        if text is None: continue
        ok, log = module.build(CHECK, root, exe, {rel: text})
        if not ok:
            print(f"DOES NOT COMPILE {name}: {log[:400]}", flush=True)
            continue
        caught += judge(name, exe)
    # The wiring: the check as it is, reading a copy of the two files with one of them changed.
    ok, log = module.build(CHECK, root, exe)
    if not ok: raise SystemExit(log)
    folder = os.path.join(t, "text")
    os.makedirs(os.path.join(folder, "Sources/SillHost"))
    os.environ["SILL_CHECK_TEXT"] = folder
    for name, rel, old, new in WIRING:
        text = changed(name, rel, old, new)
        if text is None: continue
        for f in (COORD, GLUE):
            open(os.path.join(folder, f), "w", encoding="utf-8").write(text if f == rel else open(os.path.join(root, f), encoding="utf-8").read())
        caught += judge(name, exe)
total = len(RULES) + len(WIRING)
print(f"{caught} of {total} mutants caught")
sys.exit(0 if caught == total else 1)
