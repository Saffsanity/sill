"""Mutants of where a device's pick shows the Open panel (Sources/SillHost/PickPanel.swift): each changes it in one place,
compiles it with the check (module.txt) and must make pick-panel/main.swift fail. usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
P = "Sources/SillHost/PickPanel.swift"
M = [
    ("the main display whatever the Desktop shows", P, "if let d = v.desktop { return .picture(d, shows: false) }", "if v.desktop != nil, let d = v.stops.first { return .picture(d, shows: false) }"),
    ("a restart to show the Desktop that shows already", P, "return .picture(d, shows: false) }", "return .picture(d, shows: true) }"),
    ("a window's display never asked", P, "            if let d = v.stream == .window ? v.window : nil, v.stops.contains(d) { return .picture(d, shows: true) }\n", ""),
    ("a window's display though it is no stop", P, "v.window : nil, v.stops.contains(d) {", "v.window : nil {"),
    ("nothing streams, a window's display all the same", P, "if let d = v.stream == .window ? v.window : nil,", "if let d = v.window,"),
    ("a window's stream left as it is", P, "if let main = v.stops.first { return .picture(main, shows: true) }", "if let main = v.stops.first { return .picture(main, shows: false) }"),
    ("a dark Mac's panel left waiting", P, "{ dark ? .refuse : .mac }", "{ .mac }"),
    ("never the Mac's own screen", P, "{ dark ? .refuse : .mac }", "{ .refuse }"),
    ("the first display a window touches", P, "guard !on.isNull, on.width * on.height > (best?.area ?? 0) else { continue }", "guard !on.isNull, on.width * on.height > 0, best == nil else { continue }"),
    ("a display a window only touches", P, "on.width * on.height > (best?.area ?? 0) else", "on.width * on.height > (best?.area ?? -1) else"),
    ("the panel's own size on a small display", P, "CGSize(width: min(size.width, area.width), height: min(size.height, area.height))", "size"),
    ("its buttons off a small display", P, "x: size.width > area.width ? area.maxX - size.width : area.midX - size.width / 2", "x: area.midX - size.width / 2"),
    ("its lower edge off a small display", P, "y: size.height > area.height ? area.minY : area.midY - size.height / 2", "y: area.midY - size.height / 2"),
    ("a panel on another display left there", P, "        return frame.maxX <= inside.maxX && frame.minY >= inside.minY\n            && (frame.width", "        return frame.minY >= inside.minY\n            && (frame.width"),
    ("one across the left edge left there", P, "(frame.width > area.width || frame.minX >= inside.minX)", "true"),
    ("one over the menu bar left there", P, "(frame.height > area.height || frame.maxY <= inside.maxY)", "true"),
    ("one off to the left of a small display left there", P, "&& frame.minX < area.maxX && frame.maxX > area.minX", "&& frame.minX < area.maxX"),
    ("the Mac taken back from where somebody went", P, "return sillActive && !otherWindows && runs", "return !otherWindows && runs"),
    ("Sill's Settings put behind", P, "return sillActive && !otherWindows && runs", "return sillActive && runs"),
    ("an app that has quit asked for", P, "return sillActive && !otherWindows && runs", "return sillActive && !otherWindows"),
    ("Sill given back to itself", P, "guard let before, before != own else { return false }", "guard before != nil else { return false }"),
    ("what comes back never said", P, "back.map { \"; the Desktop shows for it, then \\($0) again\" } ?? \"\"", "\"\""),
    ("a said view's dark lost", P, "let dark = parts.last == \"dark\"\n        if dark { parts.removeLast() }", "let dark = false\n        if parts.last == \"dark\" { parts.removeLast() }"),
]
sys.exit(0 if module.mutate("pick-panel", M, sys.argv[1]) else 1)
