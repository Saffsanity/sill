"""Mutants of a key row of one's own, which main.swift must catch, and of the places the app hangs on it, which rules.py must.
Each run of the check stops itself at 120 s or 2 GB (its watchdog), and module.py at LIMIT. usage: mutants.py ROOT"""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.dirname(HERE), HERE]
import module, rules
module.LIMIT = 150
L, K, S, C = ("iOSClient/KeyRow%s.swift" % n for n in ("Layout", "Keys", "Store", "Copy"))
M = [
    ("a key a point wider", L, "static let key: Double = 45", "static let key: Double = 46"),
    ("keys closer", L, "static let least: Double = 4\n", "static let least: Double = 3\n"),
    ("gaps wider", L, "static let most: Double = 24", "static let most: Double = 30"),
    ("half the row pinned", L, "max(0, (n + 1) / 2 - 1)", "max(0, n / 2)"),
    ("Wide a third wider", L, "case regular = 1, wide = 1.5, extraWide = 2", "case regular = 1, wide = 1.25, extraWide = 2"),
    ("the gap not in a wide key", L, "width.rawValue * (key + least) - least", "width.rawValue * key"),
    ("the arrows one key", L, "key == Self.arrows ? 4 : 1", "key == Self.arrows ? 1 : 1"),
    ("those by the corner give way", L, "{ out.append(kept.removeFirst()) }", "{ out.append(kept.removeLast()) }"),
    ("those that gave way are lost", L, "let swiped = out + list", "let swiped = [Item]() + list"),
    ("the second line as long as the first", L, "[Double(n), Double(n) - pinned]", "[Double(n), Double(n)]"),
    ("a hidden key is drawn", L, "let swiped = out + list.enumerated().filter { !hidden($0.element) }", "let swiped = out + list.enumerated().filter { _ in true }"),
    ("a wide row of arrows stays wide", L, "item.size > smallest { item.width = .regular }", "item.size > smallest { item.width = .wide }"),
    ("an empty page at each end", L, "if !empty { fresh(item.index) }", "fresh(item.index)"),
    ("the last page is spread", L, "!(pages.count > 1 && page == pages.count - 1)", "!(pages.count > 1 && page == pages.count)"),
    ("a line spreads whatever its gap", L, "open > KeyRowLayout.most ? gap : open", "open"),
    ("room under the pinned keys", L, "line == caps.count - 1 ? width - pinnedPoints : width", "width"),
    ("no Wide to start with", L, "used + made.list[i].size / 2 <= room {", "used + made.list[i].size / 2 < 0 {"),
    ("esc widened first", L, '["cmd", "shift", "opt", "ctrl", "tab", "esc"]', '["esc", "tab", "ctrl", "opt", "shift", "cmd"]'),
    ("Keyboard never Wide", L, "made.pins[i].width = .wide\n", "made.pins[i].width = .regular\n"),
    ("two keys of one number", L, "entries[i].id <= 0 || !seen.insert(entries[i].id).inserted", "entries[i].id < 0"),
    ("a move one place on", L, "from == to && at > index ? at - 1 : at", "at"),
    ("Pinned takes one more", L, "return to == .pins && !made.pinsFit(limit, hidden) ? nil : made\n    }\n\n    /// The entry", "return made\n    }\n\n    /// The entry"),
    ("a wider pinned key past the limit", L, "from == .pins && width.rawValue > was.rawValue && !made.pinsFit", "from == .list && width.rawValue > was.rawValue && !made.pinsFit"),
    ("a page's end pinned", L, "!(to == .pins && entries(from)[index].isBreak) else", "true else"),
    ("a step onto a hidden key", L, "while entries.indices.contains(i), hidden(entries[i]) { i += way }", ""),
    ("the pinned ones on the left run as on the right", L, "side == .left ? -by : by", "side == .left ? by : by"),
    ("a switch puts in twice", L, "guard !lacks.isEmpty else { return self }\n            return changed { $0.list += lacks", "return changed { $0.list += keys"),
    ("Keyboard on the front screen", L, "if keyboard { made.pins.append(own) }", "made.pins.append(own)"),
    ("a drop after the key", L, "if next < items.count, items[next].source == .list { return items[next].index }", "if next < items.count, items[next].source == .list { return items[next].index + 1 }"),
    ("a drop among the left pins as on the right", L, "if lead { return", "if !lead { return"),
    ("Redo is Undo", K, 'word: "Redo"), chord("z", [.shift, .command])', 'word: "Redo"), chord("z", .command)'),
    ("Close quits", K, 'word: "Close"), chord("w", .command)', 'word: "Close"), chord("q", .command)'),
    ("Page Up is Page Down", K, "pageUp: UInt16 = 0x4B, forwardDelete: UInt16 = 0x4C, end: UInt16 = 0x4D, pageDown: UInt16 = 0x4E", "pageUp: UInt16 = 0x4E, forwardDelete: UInt16 = 0x4C, end: UInt16 = 0x4D, pageDown: UInt16 = 0x4B"),
    ("a key only the Mac can do is offered", K, "case .mac(let name): return macDoes.contains(name)", "case .mac: return true"),
    ("a key a later Sill knows is drawn", K, "guard let key = KeyRowKeys.byID[entry.key] else { return true }", "guard let key = KeyRowKeys.byID[entry.key] else { return false }"),
    ("Mic without a Mac that takes it", K, "case .toggle(let toggle): return toggles.contains(toggle)", "case .toggle: return true"),
    ("a key twice in More Keys", K, "($0.own || !used.contains($0.id))", "true"),
    ("a preset with a key the Mac cannot do", K, "list: keys.filter(can).map", "list: keys.map"),
    ("what is latched left off", K, "return KeyChord.press(usage, with: modifiers.union(latched))\n        case .text", "return KeyChord.press(usage, with: modifiers)\n        case .text"),
    ("a capital without its shift", K, "return [.text(capitals.taken(by: text, language: nil))]", "_ = capitals.taken(by: text, language: nil); return [.text(text)]"),
    ("Function Keys forgotten", K, "if switches.functionKeys { keys += KeyRowKeys.functionKeys }", ""),
    ("Arrow Keys always on", K, "if !here.halves && !switches.arrowKeys", "if here.halves && !switches.arrowKeys"),
    ("Switch App leaves cmd down", K, "return KeyChord.modifiersUp(.command)", "return []"),
    ("a key not set up looks ready", K, "case .combo: return own?.usage == nil", "case .combo: return false"),
    ("a hold and a tap", K, "if held { return ended(at: time) }", ""),
    ("? without Shift", K, ".map { ($0, .shift) }", ".map { ($0, []) }"),
    ("the modifiers out of order", K, '[(KeyModifiers.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]', '[(KeyModifiers.command, "⌘"), (.option, "⌥"), (.shift, "⇧"), (.control, "⌃")]'),
    ("one screen's row is both's", S, '"Sill.keyRow." + slot.rawValue', '"Sill.keyRow"'),
    ("Undo forgets to save", S, "layouts = last\n        save()", "layouts = last"),
    ("Reset leaves it behind", S, "defaults.removeObject(forKey: Self.key(slot))", "_ = slot"),
    ("what a later Sill saved is erased", S, "else { unread.insert(slot) }", "else { unread.remove(slot) }"),
    ("nothing changed, one more to undo", S, "guard layouts[slot] != layout else { return }", ""),
    ("Undo without an end", S, "if past.count > Self.mostPast { past.removeFirst() }", ""),
    ("Arrow Keys turns the inner screen's", S, "for slot in slots { changed[slot]", "for slot in Slot.allCases { changed[slot]"),
    ("one F key is all of them", S, "keys.allSatisfy", "keys.contains"),
    ("the hint after a tap", L, "tapped ? .none : reduceMotion", "reduceMotion"),
    ("the hint moves with Reduce Motion", L, "reduceMotion ? .words : .moves", "reduceMotion ? .moves : .moves"),
    ("the hint plays on", L, "static let times = 2", "static let times = 20"),
    ("the hint on the arrows", L, ".filter { $0.entry.count == 1 }", ".filter { $0.entry.count >= 1 }"),
    ("the box off the picture's top", L, "y: (box.minY - at.minY) * y", "y: box.minY * y"),
    ("a box drawn upwards has no size", L, "height: abs(a.y - b.y)", "height: b.y - a.y"),
    ("half a key said as none", C, '(whole > 0 ? "\\(whole)" : "") + "½"', '"\\(whole)"'),
    ("several said as one", C, "static func hidden(_ names: [String]) -> String {\n        names.count > 1", "static func hidden(_ names: [String]) -> String {\n        names.count > 9"),
]
P, O, E, H = "iOSClient/PortraitStreamScreen.swift", "iOSClient/KeyRowOwn.swift", "iOSClient/KeyRowEditor.swift", "iOSClient/HostSettingsPanel.swift"
R = [
    ("a key held as the row is covered", P, "if now { heldCap.releaseAll().forEach(send); stopHolds(); stopFunctions(); stopOwn() } }", "if now { heldCap.releaseAll().forEach(send); stopHolds(); stopFunctions() } }"),
    ("Sill's Own kept as a layout", E, "guard preset.id != KeyRowPreset.own else { return change(to: nil) }\n", ""),
    ("Sound Key turns Sill's own row alone", H, "Toggle(isOn: rowSwitch($soundKey, KeyRowKeys.soundKey))", "Toggle(isOn: $soundKey)"),
    ("the row draws what this Mac cannot do", O, "hidden: here.hides)", "hidden: { _ in false })"),
    ("a tap that leaves the hint", E, "        tapped = true\n", ""),
    ("a tapped key's menu without what the key does", E, 'does: KeyRowKeys.byID[entry.key]?.does ?? "", choices: choices)', 'does: "", choices: choices)'),
    ("an empty Pinned draws three spots at the most", E, "        let slots = Int(room.rounded(.down))\n", "        let slots = min(Int(room.rounded(.down)), 3)\n"),
    ("two files with one entry", "iOSClient/Sill.xcodeproj/project.pbxproj", "A100000100000000F1227070 /* KeyRowCopyText.swift */ = ", "A100000100000000F1227050 /* KeyRowCopyText.swift */ = "),
    ("a file left out of the project", "iOSClient/Sill.xcodeproj/project.pbxproj", "/* KeyRowOwn.swift in Sources */,", "/* gone */,"),
]
ok, caught = module.mutate("key-row-layout", M, sys.argv[1]), 0
for name, path, old, new in R:
    def read(p, path=path, old=old, new=new):
        text = open(os.path.join(sys.argv[1], p)).read()
        if p != path: return text
        assert text.count(old) == 1, f"{name}: found {text.count(old)} times"
        return text.replace(old, new)
    bad = rules.failures(read)
    caught += bool(bad)
    print(f"{'caught' if bad else 'MISSED'} {name}: {bad[0] if bad else ''}", flush=True)
print(f"{(len(M) if ok else 0) + caught} of {len(M) + len(R)} mutants caught")
sys.exit(0 if ok and caught == len(R) else 1)
