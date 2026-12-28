"""Reads MacKeyDoer.swift and the coordinator's part of the keys as text: a call that another process, a disk or a person has to
answer is made off the main thread, through MacKeyAway.run (the main thread stood behind one of LaunchServices' on 2026-12-27).
And the files of Settings › Permissions' row for Documents, Desktop and Downloads: what Sill saw is kept, and showing it looks at
no folder and asks macOS nothing, for that alone would put its question on the screen.
usage: calls.py ROOT"""
import os, re, sys

DOER, COORDINATOR = "Sources/SillHost/MacKeyDoer.swift", "Sources/SillHost/StreamCoordinator.swift"
FOLDERS, ROW, PANES = "Sources/SillHost/MacFolders.swift", "Sources/SillMenuBar/OpenFoldersRow.swift", "Sources/SillMenuBar/SettingsPanes.swift"
PANELS = "Sources/SillHost/MacPanelCalls.swift"
FILES = (DOER, COORDINATOR, FOLDERS, ROW, PANES, PANELS)
# What waits on LaunchServices, Finder, the clipboard's service, a disk, power management or another app.
WAITS = r"NSWorkspace|NSRunningApplication|NSPasteboard|FileManager|fileExists|resourceValues|IOPMAssertion(?:Create|Release)|IOPMSleep|IOPMFind|IOServiceClose|" \
        r"AXUIElement|DispatchSemaphore|\.wait\(|waitUntilExit|usleep|Thread\.sleep|Process\(\)"
APPS = r"sizer\.element|WindowSizer\.(?:frame|move|set|focusedWindow|isFullScreen|axWindow)\b|[^.]\bactivate\(pid|AXUIElement"


def block(text, start):
    """From `start` to the brace that closes its first."""
    at = text.index(start)
    depth = 0
    for i in range(text.index("{", at), len(text)):
        depth += {"{": 1, "}": -1}.get(text[i], 0)
        if depth == 0:
            return text[at:i + 1]
    raise SystemExit(f"calls.py: no end of {start}")


def looks(doer, folders, row, panes):
    """A look at a folder or a question to macOS where the row is drawn, and the folders' memory not kept."""
    out = []
    for text in (folders, row):
        for line in text.split("\n"):
            if re.search(WAITS + r"|TCC|dlopen|\.path\(|contentsOf|attributesOf|checkResource|opendir|onAppear|\.task\b|openHere|openFolder\(", line): out.append(f"the row looks: {line.strip()}")
    # Its button alone has a folder opened.
    if row.count("allow(") != 1 or "Button(button) { allow(folder) }" not in row: out.append("a folder is opened by more than the row's button")
    if panes.count("openFolder(") != 1 or "allow: { model.coordinator?.openFolder($0) })" not in panes: out.append("the pane opens a folder by itself")
    if "MacFolderMemory(kept: defaults?.dictionary(forKey: Self.foldersKey)) { defaults?.set($0, forKey: Self.foldersKey) }" not in doer: out.append("what was seen is not kept")
    if "opening.open(place) { folders.saw($0, $1) }" not in doer: out.append("what a key's folder came to is not seen")
    return out


def faults(doer, coordinator, folders, row, panes, panels):
    bare = lambda t: re.sub(r"//.*", "", t)
    out = looks(*map(bare, (doer, folders, row, panes)))
    doer = bare(doer)
    rest = doer
    for part in ("private enum Calls {", "enum MacKeyWindows {"):
        rest = rest.replace(block(doer, part), "")
    rest = rest[:rest.index("final class RecordedMacKeys")]     # a test host's, which asks nothing of this Mac
    opening = re.search(r"private let opening = MacOpening\(.*?\n\n", rest, re.S).group(0)
    for line in rest.replace(opening, "\n").split("\n"):
        if re.search(WAITS, line): out.append(f"on the main thread: {line.strip()}")
        if "Calls." in line and "MacKeyAway.run" not in line: out.append(f"a call that waits, not away: {line.strip()}")
    if re.search(WAITS, opening): out.append("Open's calls are not in Calls")
    keys = bare(coordinator[coordinator.index("// MARK: The keys the Mac does itself"):])
    keys = keys[:keys.index("static func gestureInput")]
    for line in keys.split("\n"):
        if "MacPanelCalls." in line and "await MacKeyAway.run {" not in line: out.append(f"macOS's windows or an app's menu asked, not away: {line.strip()}")
        if re.search(APPS, line): out.append(f"an app asked on the main thread: {line.strip()}")
        for call in ("MacKeyWindows.move(", "Self.bringForward("):
            if call in line and not re.search(r"pid == getpid\(\) \? .*: await MacKeyAway\.run", line): out.append(f"an app asked, not away: {line.strip()}")
    if keys.count("MacKeyWindows.move(") != 2 or keys.count("Self.bringForward(") != 2: out.append("the window keys or Switch App ask in another way than this check reads")
    if keys.count("MacPanelCalls.look()") != 1 or keys.count("MacPanelCalls.forceQuit(") != 1: out.append("the keys that open something of macOS's look in another way than this check reads")
    # The one press of a menu's item is Force Quit's: right after the rule that knows it from the one that quits the app in front.
    panels = [l.strip() for l in bare(panels).split("\n")]
    presses = [i for i, l in enumerate(panels) if "AXUIElementPerformAction" in l]
    if len(presses) != 1 or panels[presses[0] - 1] != "guard MacPanel.isForceQuit(raw) else { continue }": out.append("an item of the Apple menu pressed without its rule")
    if any(re.search(r"AXUIElementSetAttributeValue|CGEvent\b|\.post\(|kCGWindowName|CGWindowListCreateImage", l) for l in panels): out.append("the panels' calls do more than look and choose Force Quit")
    return out


if __name__ == "__main__":
    found = faults(*(open(os.path.join(sys.argv[1], f)).read() for f in FILES))
    for f in found: print("FAIL: " + f)
    print(f"calls that wait, and looks at a folder: {len(found)} where they may not be")
    sys.exit(1 if found else 0)
