"""Mutants of the watched window's way out of full screen (FullScreenExit): each changes one file in one place and must make
the check fail. The rule's file is compiled with the check (../module.py); the two the check only reads (TEXTS) are read
by it from a copy with the change. usage: mutants.py ROOT"""
import os, shutil, subprocess, sys, tempfile
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import module

X = "Sources/SillHost/FullScreenExit.swift"
H = "Sources/SillHost/StreamCoordinator.swift"
W = "Sources/SillHost/WindowCatalog.swift"
TEXTS = (H, W)
M = [
    # Another tab, or macOS's own window.
    ("T1 macOS's own followed at once (the fault)", X, "            out[old] = nil\n            if owed[old]?.to != new", "            if owed[old]?.to != new"),
    ("T2 followed at the second look", X, "for (old, new) in swaps where fullScreen.contains(old) || owed[old] != nil || leaving?.window == old {", "for (old, new) in swaps where fullScreen.contains(old) {"),
    ("T3 only what waits already", X, "|| owed[old] != nil || leaving?.window == old {", "|| owed[old] != nil {"),
    ("T4 only the watched one", X, "|| owed[old] != nil || leaving?.window == old {", "|| leaving?.window == old {"),
    ("T5 an ordinary window's tab waits too", X, "for (old, new) in swaps where fullScreen.contains(old) || owed[old] != nil || leaving?.window == old {", "for (old, new) in swaps {"),
    ("T6 counted afresh at every look", X, "if owed[old]?.to != new { owed[old] =", "if true { owed[old] ="),
    ("T7 a third in its place not taken", X, "            if let next = swaps[held.to] { owed[old] = Owed(to: next, since: now, titled: titled.contains(next)) }\n", ""),
    ("T8 a third counted from the first", X, "if let next = swaps[held.to] { owed[old] = Owed(to: next, since: now,", "if let next = swaps[held.to] { owed[old] = Owed(to: next, since: held.since,"),
    ("T9 followed though the window is back", X, "guard !onScreen.contains(old), onScreen.contains(held.to) else", "guard onScreen.contains(held.to) else"),
    ("T10 followed though it is gone", X, "guard !onScreen.contains(old), onScreen.contains(held.to) else", "guard !onScreen.contains(old) else"),
    ("T11 its title never looked at again", X, "            held.titled = titled.contains(held.to)\n", "            held.titled = held.titled || false\n"),
    ("T19 a tab in full screen waits its second", X, "if tabs.contains(held.to) || now - held.since", "if now - held.since"),
    ("T20 sure without a title", X, "return titled.intersection(filling).filter", "return filling.filter"),
    ("T21 sure though it fills nothing", X, "return titled.intersection(filling).filter", "return titled.filter"),
    ("T22 sure in any Space", X, "spaces.fullScreenShown.contains { $0.contains(id) }", "_ = spaces.fullScreenShown; return true"),
    ("T23 sure in a Space that does not show", X, "spaces.fullScreenShown.contains { $0.contains(id) }", "(spaces.fullScreenShown + spaces.fullScreenAway).contains { $0.contains(id) }"),
    ("T24 sure without the Spaces", X, "guard let spaces else { return [] }", "guard let spaces else { return titled.intersection(filling) }"),
    ("T12 no title makes no difference", X, "now - held.since >= (held.titled ? Self.tabHolds : Self.untitledHolds)", "now - held.since >= Self.tabHolds"),
    ("T13 a title makes none", X, "now - held.since >= (held.titled ? Self.tabHolds : Self.untitledHolds)", "now - held.since >= Self.untitledHolds"),
    ("T14 never let go", X, "                owed[old] = nil\n                out[old] = held.to\n", "                out[old] = held.to\n"),
    ("T15 shorter than macOS's own lasts", X, "static let untitledHolds = 3.0", "static let untitledHolds = 2.0"),
    ("T16 a tab waits two seconds", X, "static let tabHolds = 1.0", "static let tabHolds = 2.0"),
    ("T17 macOS's own is a tile", X, "Set(owed.values.filter { !$0.titled }.map(\\.to))", "[]"),
    ("T18 a tab is none", X, "Set(owed.values.filter { !$0.titled }.map(\\.to))", "Set(owed.values.map(\\.to))"),
    # The watched window.
    ("W1 asked for though it is on a screen", X, "guard let watched, !onScreen.contains(watched) else { return false }", "guard let watched else { return false }"),
    ("W2 not asked for at the first look", X, "return fullScreen.contains(watched) || leaving?.window == watched", "return leaving?.window == watched"),
    ("W3 nor at the next", X, "return fullScreen.contains(watched) || leaving?.window == watched", "return fullScreen.contains(watched)"),
    ("W4 none watched, the last one kept in mind", X, "guard let watched else { leaving = nil; lost = nil; backAt = nil; return (false, nil) }", "guard let watched else { return (false, nil) }"),
    ("W5 another watched, the last one waited for", X, "        if let l = leaving, l.window != watched { leaving = nil }\n", ""),
    ("W6 another watched, the last one lost", X, "        if lost != watched { lost = nil }\n", ""),
    ("W7 listed again and still lost", X, "        if listed {\n            lost = nil\n", "        if listed {\n"),
    ("W8 never seen back", X, "            leaving = nil\n            backAt = now\n", "            backAt = now\n"),
    ("W9 the usual pace at once", X, "            backAt = now\n", ""),
    ("W10 its next tab followed, and it is waited for", X, "        if followed { leaving = nil; return (false, nil) }\n", ""),
    ("W11 closed, and waited for", X, "        if hidden || !exists && !sliding {\n", "        if hidden {\n"),
    ("W12 closed, and held by the old looks", X, "            if was { lost = watched }\n", ""),
    ("W13 closed at the first look, held by the old looks", X, "let was = leaving != nil || wasFullScreen", "let was = leaving != nil"),
    ("W14 an ordinary one closed is lost too", X, "let was = leaving != nil || wasFullScreen", "let was = true"),
    ("W23 its app hidden, and waited for", X, "        if hidden || !exists && !sliding {\n", "        if !exists && !sliding {\n"),
    ("W24 hidden, and not a word", X, "return (false, was && exists ? .hidden : nil)", "return (false, nil)"),
    ("W25 a closed one said to be hidden", X, "return (false, was && exists ? .hidden : nil)", "return (false, was ? .hidden : nil)"),
    ("W26 an ordinary one hidden said too", X, "return (false, was && exists ? .hidden : nil)", "return (false, exists ? .hidden : nil)"),
    ("W15 waited for as long as it takes", X, "if now - l.since < Self.longest { return (true, nil) }", "if true { return (true, nil) }"),
    ("W16 given up without a word to the coordinator", X, "            lost = watched\n            return (false, .gaveUp)\n", "            return (false, .gaveUp)\n"),
    ("W17 an ordinary window waited for", X, "guard wasFullScreen || putAway, lost == nil else { return (false, nil) }", "guard lost == nil else { return (false, nil) }"),
    ("W18 waited for a second time", X, "guard wasFullScreen || putAway, lost == nil else { return (false, nil) }", "guard wasFullScreen || putAway else { return (false, nil) }"),
    ("W19 two seconds", X, "static let longest = 4.0", "static let longest = 2.0"),
    ("W20 the usual pace while it is away", X, "        leaving != nil || !owed.isEmpty ||", "        !owed.isEmpty ||"),
    ("W21 the usual pace while something waits", X, "        leaving != nil || !owed.isEmpty ||", "        leaving != nil ||"),
    ("W22 the quick pace for good", X, "backAt.map { now - $0 < Self.after } == true", "backAt != nil"),
    # A window on Sill's own display.
    ("S1 never put away (the fault)", X, "        return !spaces.open.contains(staged)\n", "        return spaces.open.contains(staged) && false\n"),
    ("S2 put away though it is open in a Space", X, "        return !spaces.open.contains(staged)\n", "        _ = spaces; return true\n"),
    ("S3 put away though a screen shows it", X, "guard let staged, staged == watched, !onScreen, let spaces else", "guard let staged, staged == watched, let spaces else"),
    ("S4 one a pick still brings", X, "guard let staged, staged == watched, !onScreen,", "guard let staged, !onScreen,"),
    ("S5 put away where the Spaces cannot be read", X, "!onScreen, let spaces else { return false }\n", "!onScreen else { return false }\n        guard let spaces else { return true }\n"),
    ("S6 not asked for", X, "|| leaving?.window == watched || putAway\n", "|| leaving?.window == watched\n"),
    ("S7 gone at the first look, whatever slides", X, "guard wasFullScreen || putAway, lost == nil", "guard wasFullScreen, lost == nil"),
    ("S8 hidden, and held by the coordinator", X, "|| wasFullScreen || putAway\n", "|| wasFullScreen\n"),
    ("S9 unknown to the window server: gone at once", X, "if hidden || !exists && !sliding {", "if hidden || !exists {"),
    ("S10 unknown for four seconds", X, "now - (leaving?.since ?? now) < Self.unknown", "now - (leaving?.since ?? now) < Self.longest"),
    ("S11 a second", X, "static let unknown = 1.5", "static let unknown = 1.0"),
    ("S12 an ordinary window closed waits", X, "putAway && (wasFullScreen || leaving != nil) && lost == nil", "putAway && lost == nil"),
    ("S13 a window in the Mac's own full screen closed waits", X, "let sliding = putAway && (wasFullScreen", "let sliding = (wasFullScreen"),
    ("S14 said as the Mac's full screen", X, "        if onSills {\n", "        if onSills, false {\n"),
    # It rests.
    ("R1 the first look will do", X, "guard !fullScreen, let frame, let last else { return false }", "guard !fullScreen, let frame else { return false }\n            guard let last else { return true }"),
    ("R2 in full screen still", X, "guard !fullScreen, let frame, let last else { return false }", "guard let frame, let last else { return false }"),
    ("R3 on the move", X, "return WindowRestore.same(frame, last)", "_ = (frame, last); return true"),
    ("R4 waited for as long as it takes", X, "            if elapsed >= Self.longest { return true }\n", ""),
    ("R5 a second", X, "static let longest = 1.5", "static let longest = 1.0"),
    # A start tried again.
    ("A1 any error", X, 'domain == "CoreGraphicsErrorDomain" && code == 1003', 'domain == "CoreGraphicsErrorDomain"'),
    ("A2 any domain", X, 'domain == "CoreGraphicsErrorDomain" && code == 1003', "code == 1003"),
    ("A3 whatever the error", X, "guard passes, open, !picked,", "guard open, !picked,"),
    ("A4 a window that is gone", X, "guard passes, open, !picked,", "guard passes, !picked,"),
    ("A5 past a device's pick", X, "guard passes, open, !picked,", "guard passes, open,"),
    ("A6 one try fewer", X, "tries <= waits.count else", "tries < waits.count else"),
    ("A7 the waits all short", X, "static let waits = [0.3, 0.6, 1.0]", "static let waits = [0.3, 0.3, 0.3]"),
    # The host goes by it.
    ("H17 pinned for as long as there is one (the fault)", W, "if stagedWindowID == id, !putAway { pinned", "if stagedWindowID == id { pinned"),
    ("H18 whether it was put away not handed on", W, "putAway: putAway && stagedWindowID == watched, now: now)", "now: now)"),
    ("H19 a screen that shows it not asked", W, "onScreen: staged.map(Self.isOnScreen) ?? false, spaces", "onScreen: false, spaces"),
    ("H20 held for as long as the window server knows it (the fault)", H, "if catalog.fullScreenExit.lost != id, Self.liveBounds(of: id) != nil {", "if Self.liveBounds(of: id) != nil {"),
    ("H21 one put away during a switch stays", H, "case .window(let id) = active, catalog.fullScreenExit.lost == id || catalog.minimized[id] != nil {", "case .window(let id) = active, catalog.minimized[id] != nil {"),
    ("H22 staged again while the window server does not know it", H, "if stage.windowStillFullScreen || Self.liveBounds(of: id) == nil {", "if stage.windowStillFullScreen {"),
    ("H1 the catalog follows what it sees", W, "let swaps = exit.sift(seenSwaps, fullScreen: wasFullScreen,", "let swaps = seenSwaps; _ = exit.sift(seenSwaps, fullScreen: wasFullScreen,"),
    ("H14 no window surely a tab", W, "tabs: FullScreenExit.tabs(titled: titled, filling: Set(there.fullScreen.keys), spaces: spaces), now: now)", "tabs: [], now: now)"),
    ("H15 whether its app is hidden not handed on", W, "hidden: hiddenApp,", "hidden: false,"),
    ("H16 any window's app asked", W, "let hiddenApp = asksForLeaving && leaver", "let hiddenApp = leaver"),
    ("H2 macOS's own a tile", W, "        visible.removeAll { hidden.contains($0.windowID) }\n", ""),
    ("H3 the window not marked as away", W, "            away.insert(leaver.windowID)\n", ""),
    ("H4 nothing kept from one look to the next", W, "        fullScreenExit = exit\n", ""),
    ("H5 not looked for among every window", W, "|| asksForLeaving ||", "||"),
    ("H6 the usual pace", W, "soon ? .seconds(FullScreenExit.look) : Self.pollInterval", "Self.pollInterval"),
    ("H7 held by the old looks", H, "                    if catalog.fullScreenExit.lost != id,\n                       WindowRestore", "                    if WindowRestore"),
    ("H8 made again in the middle of the slide", H, "            await restsOutOfFullScreen(id)\n", ""),
    ("H9 made again though it is in full screen", H, "!catalog.away.contains(id), catalog.fullScreen[id] == nil else { return }", "!catalog.away.contains(id) else { return }"),
    ("H10 a failed start given up at once", H, "                await startWindowAgain(id, after: error, describe: describe, title: title)\n", "                active = .none\n"),
    ("H11 the lock not asked after the wait", H, "            if !lockAllowed.windows { await lockedMidSwitch(.window(id)); return }\n            guard let w = await", "            guard let w = await"),
    ("H12 a pick meanwhile dropped", H, "if let r = restartOf ?? startingAgain, source != r", "if let r = restartOf, source != r"),
    ("H13 a touch raises it in the middle of the slide", H, "while self.catalog.fullScreenExit.leaving?.window == w.windowID, self.active", "while false, self.active"),
]


def read_mutants(mutants, root):
    """The check, built once as it is, run beside a copy of the files it reads with one of them changed."""
    caught = 0
    with tempfile.TemporaryDirectory() as t:
        exe = os.path.join(t, "m")
        ok, log = module.build("full-screen-exit", root, exe)
        if not ok:
            raise SystemExit(log)
        for name, rel, old, new in mutants:
            src = open(os.path.join(root, rel)).read()
            if src.count(old) != 1:
                print(f"NOT APPLIED {name}: pattern found {src.count(old)} times", flush=True)
                continue
            for f in TEXTS:
                os.makedirs(os.path.join(t, os.path.dirname(f)), exist_ok=True)
                shutil.copyfile(os.path.join(root, f), os.path.join(t, f))
            open(os.path.join(t, rel), "w").write(src.replace(old, new))
            r = subprocess.run([exe], capture_output=True, text=True, timeout=module.LIMIT, cwd=t)
            failed = [l[5:] for l in r.stdout.splitlines() if l.startswith("FAIL")]
            caught += r.returncode != 0
            print(f"{'caught' if r.returncode else 'MISSED'} {name}: {len(failed)} failing{', e.g. ' + failed[0][:110] if failed else ''}", flush=True)
    return caught


compiled, read = [m for m in M if m[1] not in TEXTS], [m for m in M if m[1] in TEXTS]
caught = read_mutants(read, sys.argv[1])
ok = module.mutate("full-screen-exit", compiled, sys.argv[1])
if ok:
    print(f"{len(compiled) + caught} of {len(M)} mutants caught")
sys.exit(0 if ok and caught == len(read) else 1)
