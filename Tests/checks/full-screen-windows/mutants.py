"""Mutants of the rules for windows in the Mac's full screen and in Spaces no screen shows (issues #456, #457, #422, #346):
each changes one file in one place and must make the check fail. A rule's file is compiled with the check as one module
(../module.py); the three the check only reads (TEXTS) are read by it from a copy with the change. usage: mutants.py ROOT"""
import os, shutil, subprocess, sys, tempfile
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import module

S = "Sources/SillHost/MacSpaces.swift"
C = "Sources/SillHost/CatalogWindows.swift"
P = "Sources/SillHost/FullScreenPick.swift"
H = "Sources/SillHost/StreamCoordinator.swift"
W = "Sources/SillHost/WindowCatalog.swift"
V = "Sources/SillHost/VirtualStage.swift"
TEXTS = (H, W, V)
M = [
    # The toolbar's window (#456).
    ("T1 another app's taken for it", C, "guard w.id != v.id, w.pid == v.pid, ", "guard w.id != v.id, "),
    ("T2 any title taken for it", C, "w.untitled || w.title == v.title,", "true,"),
    ("T3 only an untitled one", C, "w.untitled || w.title == v.title,", "w.untitled,"),
    ("T4 the left edge not asked", C, "abs(w.frame.minX - v.frame.minX) <= edge, abs(w.frame.width - v.frame.width) <= edge,", "abs(w.frame.width - v.frame.width) <= edge,"),
    ("T5 the width not asked", C, "abs(w.frame.minX - v.frame.minX) <= edge, abs(w.frame.width - v.frame.width) <= edge,", "abs(w.frame.minX - v.frame.minX) <= edge,"),
    ("T6 one lower than the window", C, "w.frame.minY <= v.frame.minY + edge, ", ""),
    ("T7 one that does not reach the window", C, ", w.frame.maxY >= v.frame.minY - edge else { return false }", " else { return false }"),
    ("T8 of two alike both go", C, "return w.frame.height < v.frame.height - edge || w.untitled && !v.untitled", "return w.frame.height <= v.frame.height || w.untitled && !v.untitled"),
    ("T9 only a shorter one", C, "return w.frame.height < v.frame.height - edge || w.untitled && !v.untitled", "return w.frame.height < v.frame.height - edge"),
    ("T10 no tolerance at an edge", C, "static let edge: CGFloat = 2", "static let edge: CGFloat = 1"),
    ("T11 3 points are the same edge", C, "static let edge: CGFloat = 2", "static let edge: CGFloat = 3"),
    # What is in full screen.
    ("F1 a window kept smaller is in none", C, "        if full.isEmpty, let largest = ", "        if false, let largest = "),
    ("F2 the smallest of them", C, "$0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }) { full = [largest] }", "$0.frame.width * $0.frame.height > $1.frame.width * $1.frame.height }) { full = [largest] }"),
    ("F3 a palette is in full screen too", C, "&& w.frame.height >= d.height * 0.75\n", "\n"),
    ("F4 half the height will do", C, "w.frame.height >= d.height * 0.75", "w.frame.height >= d.height * 0.7"),
    ("F5 one that ends above the bottom edge", C, "abs(w.frame.maxY - d.maxY) <= edge && w.frame.height >=", "w.frame.height >="),
    ("F6 one past the display's side", C, "                    && w.frame.minX >= d.minX - edge && w.frame.maxX <= d.maxX + edge\n", ""),
    ("F7 the window alone, without its toolbar", C, "windows.filter { isStrip($0, of: v) }.reduce(v.frame) { $0.union($1.frame) }", "v.frame"),
    ("F8 a toolbar's window for a window in full screen", C, "let rest = its.filter { !strips.contains($0.id) && $0.listable }", "let rest = its.filter { $0.listable }"),
    ("F9 a window too small for a tile", C, "let rest = its.filter { !strips.contains($0.id) && $0.listable }", "let rest = its.filter { !strips.contains($0.id) }"),
    ("F10 a display covered but for its top", C, "abs(area.minX - d.minX) <= edge && abs(area.minY - d.minY) <= edge\n", "abs(area.minX - d.minX) <= edge\n"),
    ("F11 a display covered but for its right", C, "&& abs(area.maxX - d.maxX) <= edge && abs(area.maxY - d.maxY) <= edge\n", "&& abs(area.maxY - d.maxY) <= edge\n"),
    ("F12 a display covered but for its bottom", C, "&& abs(area.maxX - d.maxX) <= edge && abs(area.maxY - d.maxY) <= edge\n", "&& abs(area.maxX - d.maxX) <= edge\n"),
    ("F13 without the Spaces, the toolbar's window counted", C, "for w in windows where w.listable && !windows.contains(where: { isStrip(w, of: $0) && covers(area($0, among: windows), displays) }) {", "for w in windows where w.listable {"),
    # What is listed.
    ("L1 a window in full screen gone with its Space (#422)", C, "&& (hidden.contains(w.id) || covered.contains(w.id) || w.id == streaming && open.contains(w.id))", "&& (covered.contains(w.id) || w.id == streaming && open.contains(w.id))"),
    ("L2 the covered desktop gone", C, "&& (hidden.contains(w.id) || covered.contains(w.id) || w.id == streaming && open.contains(w.id))", "&& (hidden.contains(w.id) || w.id == streaming && open.contains(w.id))"),
    ("L3 the watched window gone (#346)", C, "&& (hidden.contains(w.id) || covered.contains(w.id) || w.id == streaming && open.contains(w.id))", "&& (hidden.contains(w.id) || covered.contains(w.id))"),
    ("L4 the watched window kept once closed", C, "w.id == streaming && open.contains(w.id)", "w.id == streaming"),
    ("L5 what is no tile listed", C, "            w.listable && !out.strips.contains(w.id)\n", "            !out.strips.contains(w.id)\n"),
    ("L6 a hidden toolbar's window listed", C, "            w.listable && !out.strips.contains(w.id)\n", "            w.listable\n"),
    ("L7 a window on a screen counted as away", C, "let away = all.filter { !shown.contains($0.id) }\n        // A Space", "let away = all\n        // A Space"),
    ("L8 an untitled window that covers a display listed", C, "out.away = Set(hidden.windows.keys).filter { id in away.contains { $0.id == id && $0.listable && !$0.untitled } }", "out.away = Set(hidden.windows.keys)"),
    ("L9 what is not listed still marked", C, "            out.fullScreen = out.fullScreen.filter { shown.contains($0.key) || out.away.contains($0.key) }\n", ""),
    ("L10 a Space whose windows are elsewhere believed", C, "if let spaces, spaces.fullScreenShown.allSatisfy({ !$0.isDisjoint(with: shown) }) {", "if let spaces {"),
    ("L11 a toolbar too short for a tile not seen without the Spaces", C, "covering(away.filter { w in w.listable || w.untitled }, displays)", "covering(away.filter { w in w.listable }, displays)"),
    ("L12 a hidden Space that says none of its windows believed", C, "let f = its.isEmpty ? covering(away.filter { $0.listable || $0.untitled }, displays) : filling(its, displays)", "let f = filling(its, displays)"),
    # A full-screen Space that slides away (#456 again, 2026-12-24).
    ("S1 a Space that slides away not judged: its toolbar a tile for that look", C, "return hidden.isEmpty ? onScreen.filter { open.contains($0.id) } : hidden", "return hidden"),
    ("S2 the screen's windows of a Space judged with the ones off it", C, "return hidden.isEmpty ? onScreen.filter { open.contains($0.id) } : hidden", "return hidden + onScreen.filter { open.contains($0.id) }"),
    ("S3 any window on the screen taken for the sliding Space's", C, "return hidden.isEmpty ? onScreen.filter { open.contains($0.id) } : hidden", "return hidden.isEmpty ? onScreen : hidden"),
    ("S4 the windows off the screen never asked of the Space", C, "let its = sliding(open, onScreen: onScreen, away: away)", "let its = sliding(open, onScreen: onScreen, away: [])"),
    ("S5 the screen's windows never asked of the Space", C, "let its = sliding(open, onScreen: onScreen, away: away)", "let its = sliding(open, onScreen: [], away: away)"),
    ("S6 a window of another Space taken for one off the screen", C, "let hidden = away.filter { open.contains($0.id) }\n        return hidden.isEmpty", "let hidden = away\n        return hidden.isEmpty"),
    ("A1 every window never asked for", C, "        if !spaces.fullScreenAway.isEmpty || !covered.isSubset(of: onScreen) { return true }\n", ""),
    ("A2 a covered desktop not asked for", C, "if !spaces.fullScreenAway.isEmpty || !covered.isSubset(of: onScreen) { return true }", "if !spaces.fullScreenAway.isEmpty { return true }"),
    ("A3 the watched window asked for wherever it is", C, "guard let streaming, !onScreen.contains(streaming) else { return false }", "guard let streaming else { return false }"),
    ("A4 a closed one asked for at every look", C, "        return spaces.open.contains(streaming)\n", "        return true\n"),
    ("A5 without the Spaces, an untitled one asked for", C, "contains { id in away.contains { $0.id == id && $0.listable && !$0.untitled } }\n    }\n\n    /// Of one", "contains { id in away.contains { $0.id == id } }\n    }\n\n    /// Of one"),
    ("A6 without the Spaces, one on a screen asked for", C, "let away = all.filter { !onScreen.contains($0.id) }", "let away = all"),
    ("W1 the log's line at every look", C, 'guard named.insert("full screen \\(name)").inserted else { return nil }', 'named.insert("full screen \\(name)")'),
    ("W2 a line for a toolbar that was never a tile", C, "windows.filter { look.strips.contains($0.id) && $0.listable }.compactMap", "windows.filter { look.strips.contains($0.id) }.compactMap"),
    ("B1 a window only away taken for a tab that was replaced", C, "!currentIDs.contains($0.id) && !away.contains($0.id)", "!currentIDs.contains($0.id)"),
    # The Spaces.
    ("S1 another desktop than the one shown last", S, "            return spaces.first { $0.id == last && $0.desktop }\n                ?? spaces[..<at]", "            return spaces[..<at]"),
    ("S2 the nearest on its right", S, "?? spaces[..<at].last { $0.desktop }", "?? spaces[at...].first { $0.desktop }"),
    ("S3 only one on its left", S, "\n                ?? spaces.first { $0.desktop }\n", "\n"),
    ("S4 a desktop covered by a desktop", S, "spaces[at].fullScreen else { return nil }", "true else { return nil }"),
    ("S5 an app's Space shown last", S, "if let now = s.showing, now.desktop { out[s.key] = now.id }", "if let now = s.showing { out[s.key] = now.id }"),
    ("S6 the desktop shown last forgotten", S, "        var out = last\n", "        var out: [String: UInt64] = [:]\n"),
    ("S7 every full-screen Space taken for one that shows", S, "$0.fullScreen && ($0.id == s.shown) == shown", "$0.fullScreen"),
    ("S8 a desktop taken for an app's Space", S, "static let desktopType: UInt64 = 0, fullScreenType: UInt64 = 4", "static let desktopType: UInt64 = 4, fullScreenType: UInt64 = 0"),
    ("S9 macOS's own Space taken for a desktop", S, "desktop: type == desktopType,", "desktop: type != fullScreenType,"),
    ("S10 a full-screen Space asked without its tiles", S, 'open([id] + tiles(s["TileLayoutManager"]))', "open([id])"),
    ("S11 the first tile only", S, "if let a = v as? [Any] { return a.flatMap { tiles($0) } }", "if let a = v as? [Any] { return a.prefix(1).flatMap { tiles($0) } }"),
    ("S12 a half answer believed", S, "                if windows == nil, type == fullScreenType { return nil }\n", ""),
    ("S13 no answer at all believed", S, "return screens.isEmpty ? nil : MacSpaces(screens: screens)", "return MacSpaces(screens: screens)"),
    ("S14 a desktop's silence taken for none at all", S, "                if windows == nil, type == fullScreenType { return nil }\n", "                if windows == nil { return nil }\n"),
    # Windows in the Dock.
    ("K1 any window on no screen", C, "$0.listable && marked.contains($0.id) && !onScreen.contains($0.id)", "$0.listable && !onScreen.contains($0.id)"),
    ("K2 a helper's too", C, "$0.listable && marked.contains($0.id) && !onScreen.contains($0.id)", "marked.contains($0.id) && !onScreen.contains($0.id)"),
    ("K3 one a screen shows", C, "$0.listable && marked.contains($0.id) && !onScreen.contains($0.id)", "$0.listable && marked.contains($0.id)"),
    ("K4 asked for at every look", C, "!marked.isSubset(of: asked)", "!marked.isEmpty"),
    ("K5 asked for once in all", C, "!marked.isSubset(of: asked)", "!marked.isEmpty && asked.isEmpty"),
    ("K6 no mark in the list", W, "            if inDock.contains(w.windowID) { info.minimized = true }\n", ""),
    ("K7 one in the Dock streams as any", W, "infos = newListed.filter { $0.minimized != true }", "infos = newListed"),
    ("K8 the devices' list without them", H, "windows: catalog.listed,", "windows: catalog.infos,"),
    ("K9 minimized while it streams: nothing", H, "if catalog.minimized[id] != nil { missingPolls = 0; await select(.desktop, why: .minimized); return }", ""),
    ("K10 a later pick loses", H, "guard await bringOutOfDock(id), picks == mine else { return }", "guard await bringOutOfDock(id) else { return }"),
    # The way (Noah's option A).
    ("N1 taken onto Sill's display (what was)", P, "        if fullScreen, !onSills { return .asItIs }\n", ""),
    ("N2 as it is only with Virtual Display on", P, "if fullScreen, !onSills { return .asItIs }", "if fullScreen, !onSills, stages { return .asItIs }"),
    ("N3 the stage's own window taken from it", P, "if fullScreen, !onSills { return .asItIs }", "if fullScreen { return .asItIs }"),
    ("N4 an ordinary window never staged", P, "return stages ? .stage : .window", "return .window"),
    ("N5 every window staged", P, "return stages ? .stage : .window", "return .stage"),
    ("N6 asked nowhere", H, "let way = FullScreenPick.way(fullScreen: catalog.fullScreen[id] != nil, onSills: onSills,\n                                         stages: ", "let way: FullScreenPick.Way = !("),
    ("N7 taken out of full screen", H, "                if virtualDisplay { await stage.releaseHome() }\n                if comeForward, !shuttingDown, lockAllowed.actsOnWindows { _ = await activateAndRaise(window: w) }\n", "                if virtualDisplay { await stage.leaveFullScreenIfNeeded() }\n                if comeForward, !shuttingDown, lockAllowed.actsOnWindows { _ = await activateAndRaise(window: w) }\n"),
    ("N8 sized by a viewport", H, "        if asItIs != nil { return }\n", ""),
    ("N9 the lights by the list alone (#457)", H, "        if found == nil { found = await catalog.resolveWindow(id: cmd.id) }\n", ""),
    ("N10 the Desktop first for a tapped thumbnail", H, "if let id = listed, catalog.fullScreen[id] != nil {", "if let id = listed, stage.fullScreen {"),
    ("N11 the toolbar's window in the list (#456)", W, "filter { $1.listable && !strips.contains($1.id) }", "filter { $1.listable }"),
    ("N12 no mark in the list", W, "            if look.fullScreen[w.windowID] != nil { info.fullScreen = true }\n", ""),
    ("N13 a display of Sill's made for it", V, "        if placement?.windowID != p.windowID, WindowSizer.isFullScreen(p.element) { throw Failure.inFullScreen }\n", ""),
    # The picture.
    ("P1 the display while another Space shows", P, "guard let area = seen.area, seen.onScreen else { return .window }", "guard let area = seen.area else { return .window }"),
    ("P2 a crop of the whole display", P, "        if whole.width >= display.width - 2, whole.height >= display.height - 2 { return (nil, display) }\n", ""),
    ("P3 any width is the whole display", P, "if whole.width >= display.width - 2, whole.height >= display.height - 2 {", "if whole.width >= display.width - 2 {"),
    ("P4 the crop in the Mac's own points", P, "return (at.offsetBy(dx: -display.minX, dy: -display.minY), at)", "return (at, at)"),
    ("P5 a half pixel at the edge", P, "CGFloat(evenPixels(whole.width * scale)) / scale", "whole.width"),
    ("P6 past the display", P, "let whole = area.intersection(display)", "let whole = area"),
    ("P7 a scale of none", P, "whole.width >= 2, whole.height >= 2, scale > 0 else", "whole.width >= 2, whole.height >= 2 else"),
    ("P8 a part a point wide", P, "whole.width >= 2, whole.height >= 2, scale > 0 else", "whole.width >= 1, whole.height >= 1, scale > 0 else"),
    # When it is made again.
    ("R1 never on the way out of full screen", P, "                return running != nil && seen.onScreen\n", "                return false\n"),
    ("R2 before a screen shows it again", P, "                return running != nil && seen.onScreen\n", "                return running != nil\n"),
    ("R3 an ordinary window made again at every look", P, "                return running != nil && seen.onScreen\n", "                return seen.onScreen\n"),
    ("R4 never when its Space comes or goes", P, "                return running != FullScreenPick.picture(seen)\n", "                return running == nil\n"),
    ("R5 at the first look that has another part", P, "            return moved.map { WindowRestore.same($0, area) } == true\n", "            return true\n"),
    ("R6 never for another part", P, "            return moved.map { WindowRestore.same($0, area) } == true\n", "            return false\n"),
    ("R7 a part seen before the one now counts", P, "!Self.underMenuBar(area, was) else { moved = nil; return false }", "!Self.underMenuBar(area, was) else { return false }"),
    ("R8 any two other parts will do", P, "            return moved.map { WindowRestore.same($0, area) } == true\n", "            return moved != nil\n"),
    ("R9 the menu bar makes the picture again", P, "guard !WindowRestore.same(was, area), !Self.underMenuBar(area, was) else", "guard !WindowRestore.same(was, area) else"),
    ("R10 a menu bar gone never does", P, "&& abs(area.maxY - was.maxY) <= tolerance && area.minY > was.minY\n", "&& abs(area.maxY - was.maxY) <= tolerance\n"),
    ("R11 lower and shorter is the menu bar's too", P, "&& abs(area.maxY - was.maxY) <= tolerance && area.minY > was.minY\n", "&& area.minY > was.minY\n"),
    ("R12 lower and narrower on the left is the menu bar's too", P, "return abs(area.minX - was.minX) <= tolerance && abs(area.maxX - was.maxX) <= tolerance\n", "return abs(area.maxX - was.maxX) <= tolerance\n"),
    ("R13 lower and narrower on the right is the menu bar's too", P, "return abs(area.minX - was.minX) <= tolerance && abs(area.maxX - was.maxX) <= tolerance\n", "return abs(area.minX - was.minX) <= tolerance\n"),
    ("R14 the menu bar left out of the picture", H, "            if #available(macOS 14.2, *) { filter.includeMenuBar = true }\n", ""),
    # A Space comes back.
    ("C1 the window server first always", P, "named ? [.accessibility, .windowServer] : [.windowServer, .accessibility]", "[.windowServer, .accessibility]"),
    ("C2 Accessibility first always", P, "named ? [.accessibility, .windowServer] : [.windowServer, .accessibility]", "[.accessibility, .windowServer]"),
    ("C3 the other never asked", P, "if asked.count < order.count, asked.isEmpty || refused || elapsed >= Self.first {", "if asked.isEmpty {"),
    ("C4 both at once", P, "if asked.count < order.count, asked.isEmpty || refused || elapsed >= Self.first {", "if asked.count < order.count {"),
    ("C5 a no waits its second", P, "asked.isEmpty || refused || elapsed >= Self.first {", "asked.isEmpty || elapsed >= Self.first {"),
    ("C6 never given up", P, "return elapsed >= Self.all || refused ? .givenUp : .wait", "return .wait"),
    ("C7 two noes wait out the time", P, "return elapsed >= Self.all || refused ? .givenUp : .wait", "return elapsed >= Self.all ? .givenUp : .wait"),
    ("C8 asked though it is there", P, "            if onScreen { return .here }\n", ""),
    ("C9 given up a second early", P, "static let all = 2.5", "static let all = 1.5"),
    ("C10 the other asked sooner", P, "static let first = 1.0", "static let first = 0.3"),
    # An app in full screen that brings another one forward (2026-12-25).
    ("H1 5 s after the input", P, "static let within = 4.0", "static let within = 5.0"),
    ("H2 whatever the input's age", P, "guard let input, came - input <= Self.within else", "guard let input else"),
    ("H3 the switch ignored", P, "            guard on else { return .stays(other.window, .off) }\n", ""),
    ("H4 on another display", P, "$0.pid != watched.pid && $0.display == display", "$0.pid != watched.pid"),
    ("H5 another window of the same app", P, "$0.pid != watched.pid && $0.display == display", "$0.display == display"),
    ("H6 beside the one that shows still", P, "            if watched.onScreen {\n                shown =", "            if watched.onScreen, others.isEmpty {\n                shown ="),
    ("H7 judged at every look", P, "            shown = nil; untitled = nil\n            judged = watched.window\n", ""),
    ("H8 never judged again", P, "                judged = nil; untitled = nil\n", "                untitled = nil\n"),
    ("H8b an untitled one remembered over the app's return", P, "                judged = nil; untitled = nil\n", "                judged = nil\n"),
    ("H9 one that never came", P, "guard watched.pictured, judged != watched.window else { return nil }", "guard judged != watched.window else { return nil }"),
    ("H10 only one a look had on a screen", P, "guard watched.pictured, judged != watched.window else { return nil }", "return nil"),
    ("H11 a desktop between ends it at once", P, "if let shown, now - shown.at > Self.within {", "if let shown, now > shown.at {"),
    ("H12 a desktop between never ends it", P, "if let shown, now - shown.at > Self.within {", "if let shown, now < shown.at {"),
    ("H13 macOS's own window followed", P, "            if !other.titled {\n", "            if false {\n"),
    ("H14 an untitled one timed from its second look", P, "                came = seen.at\n", "                _ = seen.at\n"),
    ("H15 the one in front not asked", P, "if (a.pid == front) != (b.pid == front) { return b.pid == front }", ""),
    ("H16 the smaller of two", P, ": a.size < b.size\n", ": a.size > b.size\n"),
    ("H17 out of full screen, and judged", P, "guard let watched, let display = watched.display else {", "guard let watched, let display = watched.display ?? others.first?.display else {"),
    ("H18 raised by Sill", H, "await select(.window(id), why: .broughtForward(", "await select(.window(id), bringForward: true, why: .broughtForward("),
    ("H19 the first one's picture made again first", H, "        if followsBroughtApp() { return }\n", ""),
    ("H20 a move of the pointer is input", H, "case .buttonDown, .buttonUp, .keyDown, .text: pressedAt[device]", "case .pointerMove, .buttonDown, .buttonUp, .keyDown, .text: pressedAt[device]"),
    ("H21 while a button in another Space is pressed", H, "!goingBack, !pressingElsewhere, lockAllowed.windows", "!goingBack, lockAllowed.windows"),
]


def read_mutants(mutants, root):
    """The check, built once as it is, run beside a copy of the three files it reads with one of them changed."""
    caught = 0
    with tempfile.TemporaryDirectory() as t:
        exe = os.path.join(t, "m")
        ok, log = module.build("full-screen-windows", root, exe)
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
ok = module.mutate("full-screen-windows", compiled, sys.argv[1])
if ok:
    print(f"{len(compiled) + caught} of {len(M)} mutants caught")
sys.exit(0 if ok and caught == len(read) else 1)
