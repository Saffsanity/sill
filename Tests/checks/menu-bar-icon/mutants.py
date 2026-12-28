"""Mutants of the menu bar icon's rules and drawings (issue #495): each changes one checked file in one place, is compiled
with the check as one module (../module.py) and must make the check fail.
usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import module

I = "Sources/SillMenuBar/MenuBarIcon.swift"
G = "Sources/SillMenuBar/StatusGlyph.swift"
D = "Sources/SillHost/DeviceIconWatch.swift"
C = "Sources/StreamProtocol/Compatibility.swift"
M = [
    # The names.
    ("N1 one drawing too few", I, "    case houseplant\n    case pointAndTouch\n", "    case houseplant\n    case pointAndTouch = \"pointandtouch\"\n"),
    ("N2 two titles swapped", I, 'case .retroBlue: return String(localized: "Sill Blue")', 'case .retroBlue: return "Sunshine"'),
    ("N3 an unknown name draws another", I, "init(name: String) { self = MenuBarIcon(rawValue: name) ?? Self.standard }",
     "init(name: String) { self = MenuBarIcon(rawValue: name) ?? .community }"),
    ("N4 the standard is another", I, "static let standard = MenuBarIcon.original", "static let standard = MenuBarIcon.community"),
    # Which one shows.
    ("S1 follows whatever the switch says", I, "        guard follows else { return chosen ?? standard }\n", ""),
    ("S2 the switch the wrong way round", I, "guard follows else { return chosen ?? standard }", "guard !follows else { return chosen ?? standard }"),
    ("S3 a choice here ignored", I, "guard follows else { return chosen ?? standard }", "guard follows else { return standard }"),
    # What each device said.
    ("L1 the first to connect decides", I, "var latest: Entry? { entries.last }", "var latest: Entry? { entries.first }"),
    ("L2 a device back does not move up", I, "        entries.removeAll { $0.key == key || !paired.contains($0.key) }\n        entries.append(Entry(key: key, icon: icon))\n",
     "        if let i = entries.firstIndex(where: { $0.key == key }) { entries[i].icon = icon } else { entries.append(Entry(key: key, icon: icon)) }\n"),
    ("L3 a device is there twice", I, "entries.removeAll { $0.key == key || !paired.contains($0.key) }", "entries.removeAll { !paired.contains($0.key) }"),
    ("L4 a key no longer paired stays", I, "entries.removeAll { $0.key == key || !paired.contains($0.key) }", "entries.removeAll { $0.key == key }"),
    ("L5 every word counts as a change", I, "        return entries != before\n    }\n\n    /// The device of `key` was removed", "        return true\n    }\n\n    /// The device of `key` was removed"),
    ("L6 removed, it still decides", I, "        let before = entries.count\n        entries.removeAll { $0.key == key }\n", "        let before = entries.count\n"),
    ("L7 the oldest kept past the most", I, "if entries.count > Self.most { entries.removeFirst(entries.count - Self.most) }", "if entries.count > Self.most { entries.removeLast(entries.count - Self.most) }"),
    ("L8 no most", I, "        if entries.count > Self.most { entries.removeFirst(entries.count - Self.most) }\n", ""),
    ("L9 a saved list read from its start", I, "for line in saved.suffix(Self.most)", "for line in saved.prefix(Self.most)"),
    ("L10 a damaged line taken", I, "guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty else { continue }", "guard parts.count == 2 else { continue }"),
    ("L11 a key saved twice keeps both", I, "            entries.removeAll { $0.key == parts[0] }\n", ""),
    ("L12 saved the wrong way round", I, 'entries.map { "\\($0.key) \\($0.icon)" }', 'entries.map { "\\($0.icon) \\($0.key)" }'),
    # The words.
    ("W1 no word on several devices", I, " With more than one, the one that connected last decides.", ""),
    ("W2 nothing said, and no word on it", I, 'guard let said else { return rule + sentenceGap + String(localized: "It changes the next time one connects.") }', 'guard let said else { return rule }'),
    ("W3 an unknown icon with no word", I, '            guard MenuBarIcon(rawValue: said) != nil else {\n                return rule + sentenceGap + String(localized: "This version', '            guard !said.isEmpty else {\n                return rule + sentenceGap + String(localized: "This version'),
    ("W4 the switch off, the rule still told", I, 'guard follows else { return String(localized: "The icon Sill shows in this Mac’s menu bar.") }', ""),
    ("W5 nobody named", I, 'device.map { String(localized: "\\(icon.title), from \\($0)") } ?? icon.title', "icon.title"),
    ("W6 the log names no device", I, 'return "Menu bar icon: \\(icon.title), as on \\(whose)."', 'return "Menu bar icon: \\(icon.title)."'),
    ("W7 a choice here logged as a device's", I, 'guard follows else { return "Menu bar icon: \\(icon.title), chosen on this Mac." }', ""),
    ("W8 a straight apostrophe", I, "this Mac’s menu bar.", "this Mac's menu bar."),
    # The wire's names.
    ("C1 any text is a name", C, "guard let said, (1...limit).contains(said.utf8.count),\n              said.utf8.allSatisfy({ (0x30...0x39).contains($0) || (0x41...0x5A).contains($0) || (0x61...0x7A).contains($0) }) else { return nil }",
     "guard let said, (1...limit).contains(said.utf8.count) else { return nil }"),
    ("C2 no longest", C, "guard let said, (1...limit).contains(said.utf8.count),", "guard let said, said.utf8.count >= 1,"),
    ("C3 an empty name", C, "guard let said, (1...limit).contains(said.utf8.count),", "guard let said, (0...limit).contains(said.utf8.count),"),
    ("C4 no digits", C, "(0x30...0x39).contains($0) || ", ""),
    ("C5 no capitals", C, "(0x41...0x5A).contains($0) || ", ""),
    # One connection's word.
    ("D1 the same name handed on each second", D, "said != name, ", ""),
    ("D2 no spacing", D, ", now - at >= Self.spacing else", " else"),
    ("D3 a spacing past a second", D, "static let spacing: Double = 0.9", "static let spacing: Double = 1.5"),
    ("D4 the time never kept", D, "        at = now\n", ""),
    ("D5 the name never kept", D, "        name = said\n", ""),
    ("D6 taken as it came", D, "guard let said = AppIconName.clean(raw), ", "guard let said = raw, "),
    # The drawings.
    ("G1 no badge", G, "        if state == .attention {\n            let d", "        if state == .attention, icon == .original {\n            let d"),
    ("G2 the badge not cut out", G, "            ctx.setBlendMode(.clear)\n            ctx.fillEllipse(in: dot.insetBy(dx: -1.5, dy: -1.5))\n", ""),
    ("G4 two icons share a drawing", G, "case .retroSunshine: drawSunshine(state, pen)", "case .retroSunshine: drawSillBlue(state, pen)"),
    ("G5 the pointer missing", G, "        pen.cut(pointer, margin: 1.1)\n        pen.fill(pointer)\n", "        _ = pointer\n"),
    ("G6 a connected device shows nothing on ten of them", G, "case .connected: fill(disc(x, y, dot / 2))", "case .connected: break"),
    ("G7 streaming shows nothing on them", G, "case .streaming: fill(window)", "case .streaming: break"),
    ("G8 the cat's window never lit", G, "        if state == .streaming {\n            pen.fill(pen.box(3.9, 5.4, 13.2, 7.4, 0.5))\n", "        if state == .streaming {\n"),
    ("G9 the plant's window never lit", G, "        if state == .streaming { pen.fill(pen.box(3.2, 6.5, 10.6, 5.9, 0.5)) }\n", ""),
    ("G10 the cat's window: no dot", G, "            if state == .connected { pen.fill(pen.disc(7.6, 9.6, 1.35)) }\n", ""),
    ("G11 the plant's window: no dot", G, "        if state == .connected { pen.fill(pen.disc(7.2, 9.4, 1.35)) }\n", ""),
    ("G12 not a template", G, "        image.isTemplate = true\n        image.accessibilityDescription = \"Sill\"\n        return image\n    }\n\n    private static func draw(",
     "        image.accessibilityDescription = \"Sill\"\n        return image\n    }\n\n    private static func draw("),
    ("G13 an iPad cut off at the edge", G, "pen.stroke(pen.box(1.25, 2.25, 18.5, 13.5, 2.3), 1.5)", "pen.stroke(pen.box(0.25, 2.25, 20.5, 13.5, 2.3), 1.5)"),
    ("G14 the phone's lines a trace", G, "pen.stroke(pen.box(-4.2, -7.2, 8.4, 14.4, 2.2), 1.6)", "pen.stroke(pen.box(-4.2, -7.2, 8.4, 14.4, 2.2), 0.4)"),
    ("G16 no player beside the retro computers", G, "        pen.cut(body, margin: 1)\n        pen.fill(body)\n", "        _ = body\n"),
    ("G17 the player stays under the badge", G, "        guard state != .attention else { return }\n        let x: CGFloat = 14", "        let x: CGFloat = 14"),
    ("G18 no phone in front of the Mac", G, "        pen.cut(phone, margin: 1.6)\n        pen.stroke(phone, 1.2)\n", "        _ = phone\n"),
    ("G15 grey ink", G, "        ctx.setFillColor(NSColor.black.cgColor)\n", "        ctx.setFillColor(NSColor.darkGray.cgColor)\n"),
]
sys.exit(0 if module.mutate("menu-bar-icon", M, sys.argv[1]) else 1)
