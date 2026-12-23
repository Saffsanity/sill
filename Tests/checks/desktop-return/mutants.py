"""Mutants of the Desktop button's way back from the Mac's full screen (DesktopReturn): each changes one place and must make
the check fail. usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import module

R = "Sources/SillHost/DesktopReturn.swift"
M = [
    ("P1 any Space marked", R, "guard let s = spaces.screen(fullScreen: window), let its = s.spaces.first(where: { $0.fullScreen && $0.open.contains(window) }) else { return }",
     "guard let s = spaces.screens.first, let its = s.spaces.first(where: { $0.open.contains(window) }) ?? s.spaces.first else { return }"),
    ("P2 the desktop not kept", R, "opened[s.key] = Opened(spaces: [its.id], desktop: now.id,", "opened[s.key] = Opened(spaces: [its.id], desktop: nil,"),
    ("P3 the front windows of every display", R, "front.filter(now.open.contains))", "front)"),
    ("P4 one app from another forgets the desktop", R, "opened[s.key, default: Opened(spaces: [])].spaces.insert(its.id)", "opened[s.key] = Opened(spaces: [its.id])"),
    ("P5 picked while it showed: not marked", R, "            opened[s.key, default: Opened(spaces: [])].spaces.insert(its.id)\n", "            opened[s.key]?.spaces.insert(its.id)\n"),
    ("P6 picked again from a desktop: the old one's stay", R, "        if let now = s.showing, now.desktop {", "        if let now = s.showing, now.desktop, opened[s.key] == nil {"),
    ("L1 marked for good", R, "s.key == key && s.spaces.contains { o.spaces.contains($0.id) }", "s.key == key"),
    ("L2 marked while any display is there", R, "s.key == key && s.spaces.contains { o.spaces.contains($0.id) }", "s.spaces.contains { o.spaces.contains($0.id) } || s.key != key"),
    ("L3 gone with one of two apps", R, "s.key == key && s.spaces.contains { o.spaces.contains($0.id) }", "s.key == key && o.spaces.isSubset(of: s.spaces.map(\\.id))"),
    ("B1 from an app no device picked", R, "guard let o = opened[s.key], s.covered(last: nil) != nil else { return false }", "guard s.covered(last: nil) != nil else { return false }\n            let o = opened[s.key] ?? Opened(spaces: [s.shown])"),
    ("B2 while a desktop shows", R, "guard let o = opened[s.key], s.covered(last: nil) != nil else { return false }", "guard let o = opened[s.key] else { return false }"),
    ("B3 the streamed app not asked", R, "            if let window, s.spaces.contains(where: { $0.fullScreen && $0.open.contains(window) }) { return true }\n", ""),
    ("B4 any streamed window", R, "if let window, s.spaces.contains(where: { $0.fullScreen && $0.open.contains(window) }) { return true }", "if window != nil { return true }"),
    ("B5 whichever display the Desktop is on", R, "(s.key == stop || s.key == Self.together) && o.spaces.contains(s.shown)", "o.spaces.contains(s.shown)"),
    ("B6 the Spaces together not known", R, "(s.key == stop || s.key == Self.together)", "s.key == stop"),
    ("B7 another app's full screen on the stop", R, "(s.key == stop || s.key == Self.together) && o.spaces.contains(s.shown)", "(s.key == stop || s.key == Self.together)"),
    ("B8 never done", R, "mutating func done(_ key: String) { opened[key] = nil }", "mutating func done(_ key: String) { }"),
    ("W1 the first desktop, not the one shown last", R, "let to = s.covered(last: last[key]) else", "let to = s.covered(last: nil) else"),
    ("W2 the first desktop of all", R, "let to = s.covered(last: last[key]) else", "s.covered(last: nil) != nil, let to = s.spaces.first(where: \\.desktop) else"),
    ("W3 a window on every desktop asked", R, "to.open.subtracting(elsewhere).intersection(listed)", "to.open.intersection(listed)"),
    ("W4 a window no list has asked", R, "to.open.subtracting(elsewhere).intersection(listed)", "to.open.subtracting(elsewhere)"),
    ("W5 the front ones not first", R, "Array((front + listed.filter { its.contains($0) && !front.contains($0) }).prefix(Going.mostWindows))", "Array(listed.filter { its.contains($0) }.prefix(Going.mostWindows))"),
    ("W6 only the front ones", R, "(front + listed.filter { its.contains($0) && !front.contains($0) })", "front"),
    ("W7 every window there tried", R, "static let mostWindows = 2", "static let mostWindows = 9"),
    ("W8 one twice", R, "its.contains($0) && !front.contains($0)", "its.contains($0)"),
    ("G1 not seen to be there", R, "            if s.shown == desktop { return .here }\n", ""),
    ("G2 its desktop gone: never back", R, "                if s.showing?.desktop == true { return .here }\n", ""),
    ("G3 its desktop gone: back though the app shows", R, "                if s.showing?.desktop == true { return .here }\n", "                return .here\n"),
    ("G4 a refused shortcut asked on", R, "                guard steps == 0 else { return .givenUp }\n", ""),
    ("G5 a refused window waited for", R, "                from = nil\n", ""),
    ("G6 no patience", R, "static let patience = 1.2", "static let patience = 0.5"),
    ("G7 all the patience there is", R, "static let patience = 1.2", "static let patience = 5.0"),
    ("G8 the windows not tried", R, "if steps == 0, !windows.isEmpty {", "if steps == 0, windows.count > 9 {"),
    ("G9 a window again between the steps", R, "if steps == 0, !windows.isEmpty {", "if !windows.isEmpty {"),
    ("G10 the other way", R, "return to < at ? .left : .right", "return to < at ? .right : .left"),
    ("G11 without end", R, "guard steps < Self.mostSteps, let at", "guard let at"),
    ("G12 a shortcut that does nothing pressed again", R, "(steps == 0 ? shortcut(s, to) : .givenUp)", "shortcut(s, to)"),
    ("N1 the full-screen Spaces counted", R, "?.spaces.filter(\\.desktop) ?? []", "?.spaces ?? []"),
    ("N2 numbered from nought", R, "($0 + 1, desktops.count)", "($0, desktops.count)"),
    ("N3 the shortcut said as a window", R, 'byShortcut ? "the Mac\'s shortcut for a space" : "a window there came forward"', 'byShortcut ? "a window there came forward" : "the Mac\'s shortcut for a space"'),
]
ok = module.mutate("desktop-return", M, sys.argv[1])
if ok:
    print(f"{len(M)} of {len(M)} mutants caught")
sys.exit(0 if ok else 1)
