"""Mutants of RemovableVolumesPermission.swift (AGENT-RULES rule 16): each changes it in one place, is
compiled with the check by build.sh and must make it fail. usage: mutants.py WORKTREE"""
import os, subprocess, sys, tempfile
WT = sys.argv[1]; HERE = os.path.dirname(os.path.abspath(__file__))
F = os.path.join(WT, "Sources/SillMenuBar/RemovableVolumesPermission.swift")
MUTANTS = [
    # TCC's preflight.
    ("no preflight read as not asked", "guard let preflight else { return .unknown }", "guard let preflight else { return .notAsked }"),
    ("no preflight read as allowed", "guard let preflight else { return .unknown }", "guard let preflight else { return .allowed }"),
    ("0 read as refused", "case 0: return .allowed", "case 0: return .denied"),
    ("1 read as allowed", "case 1: return .denied", "case 1: return .allowed"),
    ("1 read as not asked", "case 1: return .denied", "case 1: return .notAsked"),
    ("anything else read as refused", "default: return .notAsked", "default: return .denied"),
    ("anything else read as allowed", "default: return .notAsked", "default: return .allowed"),
    # The row's states.
    ("refused shows Allowed", "case .denied: return .button(openSettings, warning: true)", "case .denied: return .allowed"),
    ("refused without the triangle", "case .denied: return .button(openSettings, warning: true)",
     "case .denied: return .button(openSettings, warning: false)"),
    ("not asked offers the button", "case .notAsked: return .words(notAsked)", "case .notAsked: return .button(openSettings, warning: false)"),
    ("not asked warns", "case .notAsked: return .words(notAsked)", "case .notAsked: return .button(openSettings, warning: true)"),
    ("not asked shows Allowed", "case .notAsked: return .words(notAsked)", "case .notAsked: return .allowed"),
    ("no answer warns", "case .unknown: return .button(openSettings, warning: false)",
     "case .unknown: return .button(openSettings, warning: true)"),
    ("no answer shows words", "case .unknown: return .button(openSettings, warning: false)", "case .unknown: return .words(notAsked)"),
    ("allowed shows the button", "case .allowed: return .allowed", "case .allowed: return .button(openSettings, warning: false)"),
    # The words and the place.
    ("another title", 'static let title = String(localized: "Removable Volumes")', 'static let title = String(localized: "External Drives")'),
    ("straight quote", "save files from devices to a folder on one.", "save files from devices to a folder on one's drive."),
    ("three dots", 'static let openSettings = String(localized: "Open System Settings…")', 'static let openSettings = String(localized: "Open System Settings...")'),
    ("another not-asked word", 'static let notAsked = String(localized: "Not asked yet")', 'static let notAsked = String(localized: "Not allowed")'),
    ("another pane", 'static let anchor = "Privacy_FilesAndFolders"', 'static let anchor = "Privacy_AllFiles"'),
    # Another disk.
    ("any path on another disk", 'guard let path, path.hasPrefix("/Volumes/") else { return false }',
     "guard let path else { return false }"),
    ("/Volumes without its slash", 'guard let path, path.hasPrefix("/Volumes/") else { return false }',
     'guard let path, path.hasPrefix("/Volumes") else { return false }'),
    ("/Volumes/ itself on another disk", 'return !path.dropFirst("/Volumes/".count).isEmpty', "return true"),
    ("a contains test", 'guard let path, path.hasPrefix("/Volumes/") else { return false }',
     'guard let path, path.contains("/Volumes/") else { return false }'),
    # The files warning.
    ("warns whatever the answer", "guard access == .denied, onAnotherDisk(folderPath) else { return nil }",
     "guard onAnotherDisk(folderPath) else { return nil }"),
    ("warns whatever the folder", "guard access == .denied, onAnotherDisk(folderPath) else { return nil }",
     "guard access == .denied else { return nil }"),
    ("warns while not asked too", "guard access == .denied, onAnotherDisk(folderPath) else { return nil }",
     "guard access == .denied || access == .notAsked, onAnotherDisk(folderPath) else { return nil }"),
    ("never warns", "        return filesRefused\n", "        return nil\n"),
    ("the warning names no row", "Allow Removable Volumes in Settings › Permissions.", "Allow it in System Settings."),
]
# Game Controllers' words (ControllerPermission.swift), compiled in its place by build.sh's NAME=PATH.
CF = os.path.join(WT, "Sources/SillMenuBar/ControllerPermission.swift")
CONTROLLER = [
    ("a version that can't reads Allowed", "canMake ? .allowed : .words(notApproved)", ".allowed"),
    ("the row's words changed", 'static let notApproved = String(localized: "Not in this version")', 'static let notApproved = "Not allowed"'),
    ("the button goes to Privacy", "com.apple.Game-Controller-Settings.extension", "com.apple.settings.PrivacySecurity.extension"),
    ("a line with the switch off", "        guard on else { return nil }\n", ""),
    ("no word of the missing approval", "        guard canMake else {", "        guard canMake || true else {"),
    ("a line with nobody playing", "        guard !players.isEmpty else { return nil }\n", ""),
    ("Players for one", 'players.count == 1 ? String(localized: "Player \\(list).") : ', ''),
    ("the warning with the switch off", "static func lineWarns(on: Bool, canMake: Bool) -> Bool { on && !canMake }", "static func lineWarns(on: Bool, canMake: Bool) -> Bool { !canMake }"),
]
# Native Touch's words (NativeTouchPermission.swift), the same way.
NF = os.path.join(WT, "Sources/SillMenuBar/NativeTouchPermission.swift")
NATIVE = [
    ("native touch: a version that can't reads Allowed", "        if !canMake { return .words(notApproved) }\n", ""),
    ("native touch: no Accessibility reads Allowed", "accessibility ? .allowed : .words(noAccessibility)", ".allowed"),
    ("native touch: Accessibility before the approval", "        if !canMake { return .words(notApproved) }\n        return accessibility",
     "        if !accessibility { return .words(noAccessibility) }\n        if !canMake { return .words(notApproved) }\n        return accessibility"),
    ("native touch: a row on an older macOS", "static func rowShown(macOSTakesIt: Bool) -> Bool { macOSTakesIt }", "static func rowShown(macOSTakesIt: Bool) -> Bool { true }"),
    ("native touch: the steps once it is allowed", "{ accessibility ? kept : how }", "{ how }"),
    ("native touch: no steps while it is not", "{ accessibility ? kept : how }", "{ kept }"),
    ("native touch: the switch reads on on an older macOS", "{ on && macOSTakesIt }", "{ on }"),
    ("native touch: the switch always on", "{ on && macOSTakesIt }", "{ macOSTakesIt }"),
    ("native touch: no word of an older macOS", "        if !macOSTakesIt { return (", "        if on, !macOSTakesIt { return ("),
    ("native touch: an older macOS as a warning", "macOS is too old for it.\"), false)", "macOS is too old for it.\"), true)"),
    ("native touch: a line with the switch off", "        guard on else { return nil }\n", ""),
    ("native touch: no word of the missing approval", "        if !canMake { return (", "        if false { return ("),
    ("native touch: no word of the missing Accessibility", "return accessibility ? nil : (", "return true ? nil : ("),
    ("native touch: another word on the badge", 'static let badge = String(localized: "Experimental")', 'static let badge = String(localized: "Beta")'),
    ("native touch: the badge not said", '{ title + ", " + badge }', "{ title }"),
    ("native touch: the way out by a mode that is no mouse", "just switch Touch Mode to Trackpad on", "just switch Touch Mode to Native Touch on"),
    ("native touch: no way back in the footnote", "choose Direct Touch under Touch Mode", "choose Trackpad under Touch Mode"),
]
# SettingsPanes.swift, which the check reads as text.
PANES = os.path.join(WT, "Sources/SillMenuBar/SettingsPanes.swift")
DRAWN = [
    ("native touch: the switch without its badge", "{ NativeTouchName() }", "{ Text(NativeTouchPermission.title) }"),
    ("native touch: Permissions' row without its badge", "            NativeTouchName()\n            Text(", "            Text(NativeTouchPermission.title)\n            Text("),
    ("native touch: a name alone", "            Text(NativeTouchPermission.badge)\n", "            Text(NativeTouchPermission.title)\n"),
    ("the panes: Virtual Display by another name", 'Toggle("Virtual Display", isOn', 'Toggle("Stream from a virtual display", isOn'),
    ("the panes: the heading over the camera alone", "        } footer: {\n            VStack(alignment: .leading, spacing: 8) {\n                Footnote(CameraExtensionPolicy.Copy.footnote)",
     "        } header: {\n            Text(CameraExtensionPolicy.Copy.header)\n        } footer: {\n            VStack(alignment: .leading, spacing: 8) {\n                Footnote(CameraExtensionPolicy.Copy.footnote)"),
    ("the panes: nothing recorded anywhere", "Nothing is recorded or saved on this Mac; ", "Nothing is recorded or saved; "),
    ("native touch: no way out under the switch", "                if macOSTakesIt { Footnote(NativeTouchPermission.whenTouchesStop) }\n", ""),
]
caught = 0
with tempfile.TemporaryDirectory() as t:
    exe = os.path.join(t, "c"); mf = os.path.join(t, "SettingsPanes.swift"); src = open(PANES, encoding="utf-8").read()
    subprocess.run([os.path.join(HERE, "build.sh"), WT, exe], capture_output=True, text=True)
    for name, old, new in DRAWN:
        if src.count(old) != 1:
            print(f"{name}: NOT APPLIED (pattern found {src.count(old)} times)"); continue
        open(mf, "w", encoding="utf-8").write(src.replace(old, new, 1))
        r = subprocess.run([exe, mf], capture_output=True, text=True, timeout=300)
        caught += r.returncode != 0
        print(f"{name}: {'caught' if r.returncode else 'NOT CAUGHT'}")
for CF, name, old, new in [(CF, *m) for m in CONTROLLER] + [(NF, *m) for m in NATIVE]:
    src = open(CF).read()
    if src.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {src.count(old)} times)"); continue
    with tempfile.TemporaryDirectory() as t:
        exe = os.path.join(t, "c"); mf = os.path.join(t, os.path.basename(CF))
        open(mf, "w").write(src.replace(old, new, 1))
        subprocess.run([os.path.join(HERE, "build.sh"), WT, exe, f"{os.path.basename(CF)}={mf}"], capture_output=True, text=True)
        if not os.path.exists(exe):
            print(f"{name}: did not compile"); continue
        r = subprocess.run([exe, PANES], capture_output=True, text=True, timeout=300)
        if r.returncode != 0:
            caught += 1
            failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
            print(f"{name}: caught ({failed[0][:100] if failed else f'exit {r.returncode}'})")
        else:
            print(f"{name}: NOT CAUGHT")
for name, old, new in MUTANTS:
    src = open(F).read()
    if src.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {src.count(old)} times)"); continue
    with tempfile.TemporaryDirectory() as t:
        mf = os.path.join(t, "RemovableVolumesPermission.swift"); open(mf, "w").write(src.replace(old, new, 1))
        exe = os.path.join(t, "c")
        subprocess.run([os.path.join(HERE, "build.sh"), WT, exe, mf], capture_output=True, text=True)
        if not os.path.exists(exe):
            print(f"{name}: did not compile (caught)"); caught += 1; continue
        r = subprocess.run([exe, PANES], capture_output=True, text=True, timeout=300)
        if r.returncode != 0:
            caught += 1
            failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
            print(f"{name}: caught ({failed[0][:100] if failed else f'exit {r.returncode}'})")
        else:
            print(f"{name}: NOT CAUGHT")
total = len(MUTANTS) + len(CONTROLLER) + len(NATIVE) + len(DRAWN)
print(f"mutants caught: {caught} of {total}")
sys.exit(0 if caught == total else 1)
