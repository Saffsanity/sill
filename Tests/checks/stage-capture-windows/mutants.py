"""Mutants of StageCaptureWindows.swift (issue #331): each changes it in one place, is compiled with the check (and
CatalogWindows.swift, unchanged) and must make it fail. usage: mutants.py WORKTREE"""
import os, subprocess, sys, tempfile
WT = sys.argv[1]; HERE = os.path.dirname(os.path.abspath(__file__))
F = os.path.join(WT, "Sources/SillHost/StageCaptureWindows.swift")
CATALOG = os.path.join(WT, "Sources/SillHost/CatalogWindows.swift")
SPACES = os.path.join(WT, "Sources/SillHost/MacSpaces.swift")          # which CatalogWindows needs
MUTANTS = [
    ("a window with no owner gets the display's capture", "filter = .window(selected.id)", "filter = .display"),
    ("a window with no owner gets an app's filter of pid 0", "filter = .window(selected.id)", "filter = .application(0)"),
    ("an empty bundle identifier groups processes", "let collision = !owner.bundleID.isEmpty && ", "let collision = "),
    ("the windows' owners never reveal a copy", "let owners = applications + windows.compactMap(\\.owner)",
     "let owners = applications"),
    ("LaunchServices' copies never reveal one", "let owners = applications + windows.compactMap(\\.owner)",
     "let owners = windows.compactMap(\\.owner)"),
    ("the process counts as its own copy", "$0.pid != owner.pid && ", ""),
    ("any other process counts as a copy (bundle identifiers not compared)",
     " && $0.bundleID.lowercased() == owner.bundleID.lowercased()", ""),
    ("bundle identifiers compared in their own case",
     "$0.bundleID.lowercased() == owner.bundleID.lowercased()", "$0.bundleID == owner.bundleID"),
    ("a copy keeps the app's filter (the blank picture)", "filter = collision ? .display : .application(owner.pid)",
     "filter = .application(owner.pid)"),
    ("every window gets the display's capture", "filter = collision ? .display : .application(owner.pid)",
     "filter = .display"),
    ("the app's filter names the window's id, not its process", "collision ? .display : .application(owner.pid)",
     "collision ? .display : .application(Int32(selected.id))"),
    ("Sill's own windows shown in the display's capture", "app.pid == ownPID || ", ""),
    ("macOS's own interface shown in the display's capture",
     " || CatalogWindows.systemInterface.contains(app.bundleID.lowercased())", ""),
    ("macOS's own interface matched in its own case",
     "CatalogWindows.systemInterface.contains(app.bundleID.lowercased())",
     "CatalogWindows.systemInterface.contains(app.bundleID)"),
    ("an identifier that starts with macOS's own left out",
     "CatalogWindows.systemInterface.contains(app.bundleID.lowercased())",
     "CatalogWindows.systemInterface.contains { app.bundleID.lowercased().hasPrefix($0) }"),
    ("an identifier that ends with macOS's own left out",
     "CatalogWindows.systemInterface.contains(app.bundleID.lowercased())",
     "CatalogWindows.systemInterface.contains { app.bundleID.lowercased().hasSuffix($0) }"),
    ("everything left out (a black picture)", "app.pid == ownPID || CatalogWindows", "true || CatalogWindows"),
]
caught = 0
for name, old, new in MUTANTS:
    src = open(F).read()
    if src.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {src.count(old)} times)"); continue
    with tempfile.TemporaryDirectory() as t:
        mf = os.path.join(t, "StageCaptureWindows.swift"); open(mf, "w").write(src.replace(old, new, 1))
        exe = os.path.join(t, "c")
        subprocess.run(["swiftc", "-O", mf, CATALOG, SPACES, os.path.join(HERE, "main.swift"), "-o", exe], capture_output=True, text=True)
        if not os.path.exists(exe):
            print(f"{name}: did not compile (caught)"); caught += 1; continue
        try:
            r = subprocess.run([exe], capture_output=True, text=True, timeout=60)
            code, out = r.returncode, r.stdout
        except subprocess.TimeoutExpired:
            code, out = -1, "FAIL timed out"
        if code != 0:
            caught += 1
            failed = [l for l in out.splitlines() if l.startswith("FAIL")]
            print(f"{name}: caught ({failed[0][:90] if failed else f'exit {code}'})")
        else:
            print(f"{name}: NOT CAUGHT")
print(f"mutants caught: {caught} of {len(MUTANTS)}")
sys.exit(0 if caught == len(MUTANTS) else 1)
