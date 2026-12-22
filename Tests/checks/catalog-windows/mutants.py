"""Mutants of CatalogWindows.swift (issues #114 and #366): each changes it in one place, is compiled with the check
and must make it fail. usage: mutants.py WORKTREE"""
import os, subprocess, sys, tempfile
WT = sys.argv[1]; HERE = os.path.dirname(os.path.abspath(__file__))
F = os.path.join(WT, "Sources/SillHost/CatalogWindows.swift")
BY_ID = os.path.join(WT, "Sources/StreamProtocol/WindowsByID.swift")      # a mutant of it names it as its fourth part
MUTANTS = [
    ("the window server's own windows listed (the owner's name not asked)",
     "guard let name = w.appName, !name.isEmpty else { return false }", "guard w.appName != nil else { return false }"),
    ("every layer from 0 up listed", "w.layer == 0 &&", "w.layer >= 0 &&"),
    ("every layer from 0 down listed", "w.layer == 0 &&", "w.layer <= 0 &&"),
    ("100 points wide listed", "w.width > 100", "w.width >= 100"),
    ("100 points tall listed", "w.height > 100", "w.height >= 100"),
    ("Sill's own windows listed", " && w.pid != ownPID", ""),
    ("LayerProbeParent listed",
     'if (w.title ?? "").lowercased().contains("layerprobe") { return .layerProbe }', ""),
    ("LayerProbeParent only in lower case",
     '(w.title ?? "").lowercased().contains("layerprobe")', '(w.title ?? "").contains("layerprobe")'),
    ("macOS's own interface listed", "if systemInterface.contains(id) { return .systemInterface }", ""),
    ("Stage Manager's WindowManager not in the list", '"com.apple.windowmanager",', ""),
    ("the Dock not in the list", '"com.apple.dock",', ""),
    ("Control Center not in the list", '"com.apple.controlcenter",', ""),
    ("the menu bar's extras not in the list", '"com.apple.systemuiserver",', ""),
    ("Notification Center not in the list", '"com.apple.notificationcenterui",', ""),
    ("the screenshot tools not in the list", '"com.apple.screencaptureui",', ""),
    ("bundle identifiers compared in their own case", 'let id = (w.bundleID ?? "").lowercased()', 'let id = w.bundleID ?? ""'),
    ("an identifier that starts with a listed one matched",
     "systemInterface.contains(id)", "systemInterface.contains { id.hasPrefix($0) }"),
    ("an identifier that ends with a listed one matched",
     "systemInterface.contains(id)", "systemInterface.contains { id.hasSuffix($0) }"),
    ("a tool's untitled window listed", "if untitled && id.isEmpty { return .untitledWithoutBundle }", ""),
    ("every untitled window left out (an app's too)", "if untitled && id.isEmpty", "if untitled"),
    ("every window of a tool with no bundle left out (a titled one too)", "if untitled && id.isEmpty", "if id.isEmpty"),
    ("a title of spaces counts as a title",
     '(w.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty', '(w.title ?? "").isEmpty'),
    ("a title of a newline and a tab counts as a title",
     ".trimmingCharacters(in: .whitespacesAndNewlines).isEmpty", ".trimmingCharacters(in: .whitespaces).isEmpty"),
    ("the helpers' windows listed", "isAppWindow(w, ownPID: ownPID) && helper(w) == nil", "isAppWindow(w, ownPID: ownPID)"),
    ("a line for LayerProbeParent",
     "guard let kind = helper(w), kind != .layerProbe else { continue }", "guard let kind = helper(w) else { continue }"),
    ("a line at every look", 'guard named.insert("\\(id) \\(name)").inserted else { continue }', 'named.insert("\\(id) \\(name)")'),
    ("one line for every tool with no bundle (keyed by the identifier alone)",
     'named.insert("\\(id) \\(name)")', "named.insert(id)"),
    ("a line for windows that were never tiles",
     "for w in windows where isAppWindow(w, ownPID: ownPID) {", "for w in windows {"),
    ("the two lines' words swapped", "lines.append(kind == .systemInterface", "lines.append(kind != .systemInterface"),
    # Native tab switches (#366).
    ("another app's window at the same frame taken for a tab (#366)", "$0.pid == old.pid && $0.sameFrame(as: old)", "$0.sameFrame(as: old)"),
    ("any new window of the app taken for a tab regardless of frame", "$0.pid == old.pid && $0.sameFrame(as: old)", "$0.pid == old.pid"),
    ("a swapped tab sent to the end of the bar", "let mapped = swaps[id] ?? id", "let mapped = id"),
    ("one new tab taken for two windows", "!used.contains($0.id) && ", ""),
    ("a window that stayed taken for a new one", "let arrived = current.filter { !previousIDs.contains($0.id) }", "let arrived = current"),
    ("a window still there taken for one gone", "let gone = previous.filter { !currentIDs.contains($0.id) }", "let gone = previous"),
    ("2 pt across is not the same frame", "abs(x - other.x) <= 2", "abs(x - other.x) < 2"),
    ("2 pt down is not the same frame", "abs(y - other.y) <= 2", "abs(y - other.y) < 2"),
    ("2 pt wider is not the same frame", "abs(width - other.width) <= 2", "abs(width - other.width) < 2"),
    ("2 pt taller is not the same frame", "abs(height - other.height) <= 2", "abs(height - other.height) < 2"),
    # The switches still to follow (#368's review).
    ("a chain not followed to the tab that shows now", "for (old, mid) in existing { out[old] = next[mid] ?? mid }",
     "for (old, mid) in existing { out[old] = mid }"),
    ("a look's own switches left out", "for (old, new) in next where out[old] == nil { out[old] = new }", ""),
    ("a later switch of the window that streams wins over the one owed to it",
     "for (old, new) in next where out[old] == nil { out[old] = new }", "for (old, new) in next { out[old] = new }"),
    ("a switch from a tab to itself kept", "$0.key != $0.value && ", ""),
    ("a switch to a tab no longer on the screen kept", "onScreen.contains($0.value) && ", ""),
    ("a window on the screen again keeps its switch (the review's second defect)",
     "($0.key == streaming || !onScreen.contains($0.key))", "true"),
    ("the window that streams loses the switch owed to it", "$0.key == streaming || ", ""),
    # A window listed twice (#380).
    ("a window listed twice ends Sill", "Dictionary(windows.map { (id($0), $0) }, uniquingKeysWith: { first, _ in first })",
     "Dictionary(uniqueKeysWithValues: windows.map { (id($0), $0) })", BY_ID),
    ("the second of two", "{ first, _ in first }", "{ _, last in last }", BY_ID),
]
caught = 0
for name, old, new, *rest in MUTANTS:
    path = rest[0] if rest else F
    other = F if rest else BY_ID
    src = open(path).read()
    if src.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {src.count(old)} times)"); continue
    with tempfile.TemporaryDirectory() as t:
        mf = os.path.join(t, os.path.basename(path)); open(mf, "w").write(src.replace(old, new, 1))
        exe = os.path.join(t, "c")
        subprocess.run(["swiftc", "-O", mf, other, os.path.join(HERE, "main.swift"), "-o", exe], capture_output=True, text=True)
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
