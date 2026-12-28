"""Mutants of OwnApp and SillItself, and of the places in the host that use them (R: judged by rules.py): each changes one file in one
place, in a copy, and must make the check fail. Each run ends after 60 s. usage: mutants.py [--text]   --text: only the patterns."""
import os, shutil, subprocess, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
O, I = "Sources/SillHost/OwnApp.swift", "Sources/StreamProtocol/SillItself.swift"
E, F, C, W, K = (f"Sources/SillHost/{n}.swift" for n in ("AppElement", "TextFocusReader", "StreamCoordinator", "WindowCatalog", "TextFocusWatcher"))
Y = "Sources/SillHost/EmptyMenuBar.swift"
Z, M, P = "Sources/SillHost/WindowSizer.swift", "Sources/SillHost/MenuReader.swift", "Sources/SillMenuBar/FilePanels.swift"
MUTANTS = [
    ("another app's name", I, '"me.saffer.sill.mac"', '"me.saffer.sill"'),
    ("only in the case it is written", I, "bundleID.lowercased() == Self.bundleID", "bundleID == Self.bundleID"),
    ("all that begins like it", I, "bundleID.lowercased() == Self.bundleID", "bundleID.lowercased().hasPrefix(Self.bundleID)"),
    ("never refused by its name", O, "SillItself.isIt(bundleID) || own", "own"),
    ("this process under another name taken", O, " || own.map { $0.lowercased() == bundleID.lowercased() } ?? false", ""),
    ("every app refused by a host with no name", O, "} ?? false\n", "} ?? true\n"),
    ("no Desktop after an ask to bring", O, "{ brings || !streaming }", "{ !streaming }"),
    ("no Desktop where nothing shows", O, "{ brings || !streaming }", "{ brings }"),
    ("a picture taken away", O, "{ brings || !streaming }", "{ true }"),
    ("the own process asked", O, "pid == own ? nil : make(pid)", "make(pid)"),
    ("asked, then forgotten", O, "pid == own ? nil : make(pid)", "[make(pid)].first { _ in pid != own }"),
    ("only the own process asked", O, "pid == own ? nil : make(pid)", "pid != own ? nil : make(pid)"),
    ("the focus asked with Sill in front", O, "{ front != own && !ownKey }", "{ !ownKey }"),
    ("the focus asked while Sill has the keyboard", O, "{ front != own && !ownKey }", "{ front != own }"),
    ("what lies there asked over Sill's window", O, "!windows.contains { $0.pid == own && $0.frame.contains(point) }", "true"),
    ("only Sill's front window counts", O, "!windows.contains { $0.pid == own && $0.frame.contains(point) }", "windows.first { $0.frame.contains(point) }?.pid != own"),
    ("asked nowhere while Sill has a window", O, "$0.pid == own && $0.frame.contains(point)", "$0.pid == own"),
    ("R: the element made without asking", E, "guard let app = OwnApp.element(pid, AXUIElementCreateApplication) else { return nil }", "let app = AXUIElementCreateApplication(pid)"),
    ("R: a way round in WindowSizer", Z, "guard let app = AppElement.of(pid, timeout: 0.5) else { return nil }", "let app = AXUIElementCreateApplication(pid)"),
    ("R: a way round in MenuReader", M, "guard let app = AppElement.of(pid, timeout: Self.timeout) else { return .failure(.noMenuBar) }", "let app = AXUIElementCreateApplication(pid)"),
    ("R: a second system-wide element", M, "guard let app = AppElement.of(pid, timeout: Self.timeout) else { return .failure(.noMenuBar) }", "let app = AXUIElementCreateSystemWide()"),
    ("R: the focus asked at once", F, "guard OwnApp.asksFocus(front: ask.app, ownKey: ask.ownKey), let app", "guard let app"),
    ("R: Sill's own field asked on", F, "focused = AppElement.isOwn(e) ? nil : e", "focused = e"),
    ("R: what lies there asked at once", F, "OwnApp.asksWhatLies(at: point, windows: Self.onScreen()) ? [system, app] : [app]", "[system, app]"),
    ("R: the menu bar asked over Sill's window", Y, "OwnApp.asksWhatLies(at: probe, windows: windows) && isBar(probe)", "isBar(probe)"),
    ("R: Sill's own menus read", Y, "guard let app = AppElement.of(pid, timeout: timeout) else { return [] }", "let app = AXUIElementCreateApplication(pid)"),
    ("R: Sill's key window not said", K, "ownKey: NSApp?.keyWindow != nil", "ownKey: false"),
    ("R: Sill opened for a device", C, "            if await refusesItself(req.bundleID, brings: false, asker: ObjectIdentifier(connection)) { return }\n", ""),
    ("R: Sill brought for a device", C, "            if let app = req.app, await refusesItself(app, brings: true, asker: ObjectIdentifier(connection)) { return }\n", ""),
    ("R: refused by one name alone", C, "OwnApp.refuses(bundleID, own: Bundle.main.bundleIdentifier)", "(bundleID == Bundle.main.bundleIdentifier)"),
    ("R: Switch App goes to Sill", C, "!$0.isTerminated && $0.processIdentifier != getpid()", "!$0.isTerminated"),
    ("R: a way round for the window keys", Z, "guard let app = AppElement.of(pid, timeout: 1.0) else { return nil }\n        for attribute in [kAXFocused", "let app = AXUIElementCreateApplication(pid)\n        for attribute in [kAXFocused"),
    ("R: Sill in the Apps list", W, "all.filter { !SillItself.isIt($0.bundleID) }", "all"),
    ("R: Sill.app asks itself off the main thread", P, "        AXUIElementSetAttributeValue(app, kAXFrontmostAttribute as CFString, kCFBooleanTrue)\n",
     "        DispatchQueue.global().async { AXUIElementSetAttributeValue(app, kAXFrontmostAttribute as CFString, kCFBooleanTrue) }\n"),
]
def text(f): return open(os.path.join(ROOT, f), encoding="utf-8").read()
for name, f, old, new in MUTANTS:
    if text(f).count(old) != 1 or old == new:
        sys.exit(f"error: {name}: its pattern is in {f} {text(f).count(old)} times")
print(f"{len(MUTANTS)} patterns match")
if "--text" in sys.argv: sys.exit(0)

def fails(f, old, new):
    with tempfile.TemporaryDirectory() as t:
        if f not in (O, I):
            shutil.copytree(os.path.join(ROOT, "Sources/SillHost"), os.path.join(t, "Sources/SillHost"))
            os.makedirs(os.path.join(t, "Sources/SillMenuBar"))
            shutil.copy(os.path.join(ROOT, P), os.path.join(t, P))
            open(os.path.join(t, f), "w", encoding="utf-8").write(text(f).replace(old, new))
            return subprocess.run([sys.executable, os.path.join(HERE, "rules.py"), t], capture_output=True, timeout=60).returncode == 1
        for g in (O, I):
            s = text(g).replace(old, new) if g == f else text(g)
            open(os.path.join(t, os.path.basename(g)), "w", encoding="utf-8").write(s.replace("import StreamProtocol\n", ""))
        shutil.copy(os.path.join(HERE, "main.swift"), t)
        built = subprocess.run(["swiftc", "-Onone", "-package-name", "sill", "SillItself.swift", "OwnApp.swift", "main.swift", "-o", "check"], cwd=t, capture_output=True, text=True)
        if built.returncode != 0:
            print(built.stderr[:600]); return None
        try: return subprocess.run(["./check"], cwd=t, capture_output=True, timeout=60).returncode != 0
        except subprocess.TimeoutExpired: return True
caught = 0
for name, f, old, new in MUTANTS:
    r = fails(f, old, new)
    caught += r is True
    print(f"{name}: " + ("caught" if r else "DOES NOT COMPILE" if r is None else "SURVIVED"), flush=True)
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
