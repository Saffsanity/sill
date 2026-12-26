"""Mutants of the rule, the guard and where they are used: each changes one place and must make the check fail.
usage: mutants.py ROOT. The repository is never changed: a temporary tree holds the files the check reads."""
import os, shutil, subprocess, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.abspath(sys.argv[1])
RULE, GUARD = "Sources/SillHost/DeviceKeys.swift", "Sources/SillMenuBar/DeviceKeyGuard.swift"
INPUT, APP = "Sources/SillHost/InputInjector.swift", "Sources/SillMenuBar/AppDelegate.swift"
FOCUS, PANELS = "Sources/SillHost/TextFocusReader.swift", "Sources/SillMenuBar/FilePanels.swift"
FILES = [RULE, GUARD, INPUT, APP, FOCUS, PANELS, "Sources/SillMenuBar/MainMenu.swift", "Sources/SillHost/DarkenPolicy.swift"]
MUTANTS = [
    ("R1 a device's key reaches Sill", RULE, "guard userData == DarkenPolicy.eventTag else", "guard false else"),
    ("R2 the Mac's own keyboard turned away too", RULE, "guard userData == DarkenPolicy.eventTag else", "guard true else"),
    ("R3 every tagged key taken for a device's", RULE, "guard userData == DarkenPolicy.eventTag else", "guard userData != 0 else"),
    ("P1 the panel a device is shown takes no key", RULE, "return !inPickPanel || (", "return true || ("),
    ("P2 Sill's commands go through in the panel", RULE, "return !inPickPanel || (command", "return !inPickPanel || (false && command"),
    ("P3 a letter of a name taken for a command", RULE, "(command && key.contains", "(key.contains"),
    ("P4 a capital Q is no Q", RULE, "$0?.lowercased() ?? \"\"", "$0 ?? \"\""),
    ("P5 ⌘W left out", RULE, "[\",\", \"q\", \"m\", \"w\"]", "[\",\", \"q\", \"m\"]"),
    ("P6 the panel never known", GUARD, "guard picks.anyObject != nil else { return false }", "return false"),
    ("P7 every window taken for the panel", GUARD, "guard picks.anyObject != nil else { return false }", "return true"),
    ("P8 the line said of the panel too", GUARD, "guard !said, !inPick else", "guard !said else"),
    ("P9 the panel not put in", PANELS, "        DeviceKeyGuard.picks.add(panel) ", "        // "),
    ("P10 the panel not taken out as the host closes it", PANELS, "        DeviceKeyGuard.picks.remove(panel)\n        panel.cancel(nil)", "        panel.cancel(nil)"),
    ("R4 an open menu not seen", RULE, "mode == trackingMode && !locked", "false"),
    ("R5 held back at the lock screen", RULE, "mode == trackingMode && !locked", "mode == trackingMode"),
    ("R6 another mode's name", RULE, "\"NSEventTrackingRunLoopMode\"", "\"NSModalPanelRunLoopMode\""),
    ("R7 a held key's up held back", RULE, "menuTakes && (down || !upOfSomethingDown)", "menuTakes"),
    ("R8 the up of a key held back let through", RULE, "menuTakes && (down || !upOfSomethingDown)", "menuTakes && down"),
    ("R9 text let through to the menu", RULE, "case .text: return menuTakes", "case .text: return false"),
    ("R10 a click held back", RULE, "default: return false", "default: return menuTakes"),
    ("G1 the guard sees but lets it by", GUARD, "return away ? nil : event", "return event"),
    ("G2 key downs not watched", GUARD, "[.keyDown, .keyUp, .flagsChanged]", "[.keyUp, .flagsChanged]"),
    ("G3 ups counted too", GUARD, "        guard down else { return }\n", ""),
    ("G4 said at every key", GUARD, "guard !said, !inPick else", "guard !inPick else"),
    ("G5 ups and modifiers let by", GUARD, "[.keyDown, .keyUp, .flagsChanged]", "[.keyDown]"),
    ("G6 modifiers let by", GUARD, "[.keyDown, .keyUp, .flagsChanged]", "[.keyDown, .keyUp]"),
    ("W1 the injector does not ask", INPUT, "        if heldFromOwnMenu(event) { return }\n", ""),
    ("W2 a held key repeats into the menu", INPUT, "ownMenuTakesKeys() ? .nowhere : ", ""),
    ("W3 the lock not read", INPUT, "currentMode?.rawValue, locked: lockReading?().locked == true)", "currentMode?.rawValue, locked: false)"),
    ("W4 events without the tag", INPUT, "        source?.userData = DarkenPolicy.eventTag\n", ""),
    ("W5 Sill.app never starts the guard", APP, "        DeviceKeyGuard.start() ", "        // "),
    ("W6 a field of Sill's own raises a device's keyboard", FOCUS, "owner != getpid() else", "true else"),
]
caught = 0
for name, rel, old, new in MUTANTS:
    text = open(os.path.join(ROOT, rel)).read()
    if text.count(old) != 1:
        print(f"NOT APPLIED {name}: pattern found {text.count(old)} times"); continue
    with tempfile.TemporaryDirectory() as t:
        for f in FILES:
            os.makedirs(os.path.dirname(os.path.join(t, f)), exist_ok=True)
            shutil.copy(os.path.join(ROOT, f), os.path.join(t, f))
        shutil.copytree(os.path.join(ROOT, "Sources/StreamProtocol"), os.path.join(t, "Sources/StreamProtocol"))
        open(os.path.join(t, rel), "w").write(text.replace(old, new))
        exe = os.path.join(t, "m")
        built = subprocess.run([os.path.join(HERE, "build.sh"), t, exe], capture_output=True, text=True)
        if not os.path.exists(exe):
            print(f"DOES NOT COMPILE {name}: {built.stdout[:300]}"); continue
        try:
            r = subprocess.run([exe, t], capture_output=True, text=True, timeout=60)
            code, out = r.returncode, r.stdout
        except subprocess.TimeoutExpired:
            code, out = -9, ""
        failed = [l[5:] for l in out.splitlines() if l.startswith("FAIL")]
        caught += code != 0
        print(f"{'caught' if code else 'MISSED'} {name}: {len(failed)} failing{', e.g. ' + failed[0][:110] if failed else ''}")
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
