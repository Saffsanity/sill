"""Mutants of iOSClient/SettingsFavorites.swift, SettingsSearch.swift, and of the panel's and the views' text (docs/settings-pane-plan.md,
"Favorites"): each changes one of them in one place and must make the check (main.swift, or for RULES rules.py) fail.
usage: mutants.py [NAME…]   only the mutants whose names begin so
       mutants.py rules     only those of rules.py, the panel's text: nothing is compiled"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "settings-favorites")
os.makedirs(OUT, exist_ok=True)
FILES = {"list": "iOSClient/SettingsFavorites.swift", "search": "iOSClient/SettingsSearch.swift",
         "panel": "iOSClient/HostSettingsPanel.swift", "views": "iOSClient/SettingsFavoritesView.swift",
         "found": "iOSClient/SettingsSearchView.swift"}
F, S, P, V, W = "list", "search", "panel", "views", "found"
MUTANTS = [
    # The names.
    ("A1 a name changed", F, "case sendAudio, mute,", 'case sendAudio, mute = "silence",'),
    ("A2 a setting in another group", F, "case .sendAudio, .mute: return .sendAudio", "case .sendAudio, .mute: return .camera"),
    ("A3 the menus' order left", F, "case touchMode, trackpadSpeed, holdThenDrag,", "case trackpadSpeed, touchMode, holdThenDrag,"),
    ("A4 the first screen's own can be favorites", F, "var canBeFavorite: Bool { menu != nil }", "var canBeFavorite: Bool { true }"),
    ("A5 a beta without its tag", F, "self == .sendAudio || self == .camera || self == .microphone", "self == .sendAudio || self == .camera"),
    ("A6 a favorite of Arrow Keys sent back to the keyboard's page", F, "case .arrowKeys, .functionKeys, .standardFunctionKeys, .soundKey, .holdToLock: return .rowKeys", "case .arrowKeys, .functionKeys, .standardFunctionKeys, .soundKey, .holdToLock: return .keys"),
    ("A7 Swipe to Type with the bar's", F, "case .laptopKeyboard, .laptopFlat, .creaseStrip, .swipeToType, .wordSuggestions: return .laptopKeys", "case .swipeToType: return .rowKeys\n            case .laptopKeyboard, .laptopFlat, .creaseStrip, .wordSuggestions: return .laptopKeys"),
    # What shows.
    ("B1 a row whatever its group", F, "        guard shows(setting.row, h) else { return false }\n", ""),
    ("B2 Mute beside a Mac without sound", F, "case .mute, .recordSound: return h.macHasSound", "case .recordSound: return h.macHasSound"),
    ("B3 Include Images with the clipboard off", F, "return h.clipboardRowsUnder && h.clipboardImages", "return h.clipboardImages"),
    ("B4 a notice's own with the notices off", F, "return h.syncNotices && h.syncOwnNotices", "return h.syncOwnNotices"),
    ("B5 Pair This iPhone while paired", F, "        case .pairDevice: return h.pairsHere\n", ""),
    # The list.
    ("C1 kept under another key", F, 'static let key = "Sill.settingsFavorites"', 'static let key = "Sill.favorites"'),
    ("C2 a new one first", F, "names.append(setting.rawValue)", "names.insert(setting.rawValue, at: 0)"),
    ("C3 at most twelve", F, "        guard setting.canBeFavorite else { return }\n        if contains", "        guard setting.canBeFavorite, names.count < 12 else { return }\n        if contains"),
    ("C4 a name twice", F, "!$0.isEmpty && seen.insert($0).inserted", "!$0.isEmpty"),
    ("C5 unknown names dropped", F, "    var stored: String { names", "    var stored: String { names.filter { Setting(rawValue: $0) != nil }"),
    ("C6 a setting not here shown", F, "filter { $0.canBeFavorite && there($0) }", "filter { $0.canBeFavorite }"),
    ("C7 those not shown moved to the end", F, "names = names.map { moved.contains($0) ? next.next()?.rawValue ?? $0 : $0 }", "names = now.map(\\.rawValue) + names.filter { !moved.contains($0) }; _ = next.next()"),
    ("C8 any order taken", F, "        guard moved.count == now.count, moved.isSubset(of: names) else { return }\n", ""),
    # The drag.
    ("D1 past a row at its edge", F, "way >= heights[place + next] / 2 {", "way >= heights[place + next] {"),
    ("D2 those passed stay", F, "if i > from, i <= to { return -height }", "if i > from, i < to { return -height }"),
    ("D3 no end to it", F, "return min(max(by, -reach.up - Self.give), reach.down + Self.give)", "return by"),
    ("D4 the page goes along in the middle", F, "        if y > down { return fastest", "        if y > room / 2 { return fastest"),
    ("D5 the page goes the other way", F, "return -fastest * min(1, (up - y) / near)", "return fastest * min(1, (up - y) / near)"),
    ("D9 the page runs on as a row near its foot is touched", F, "down = max(room - near, taken + slack)", "down = room - near"),
    ("D10 and near its top", F, "let up = min(top + near, taken - slack)", "let up = top + near"),
    ("D11 the page goes on past the last place", F, "return min(step, max(0, reach.down + max(0, middle + height / 2 + Self.foot - room) - by))", "return step"),
    ("D12 and past the first", F, "return max(step, min(0, -reach.up - max(0, top + height / 2 - middle) - by))", "return step"),
    ("D13 the last place half under the page's foot", F, "reach.down + max(0, middle + height / 2 + Self.foot - room) - by", "reach.down - by"),
    ("D15 the first place under a tall heading", F, "grab: grab, room: room, top: top)\n", "grab: grab, room: room)\n"),
    ("D16 a line missing where the row was taken", F, "place > 0 && place != to", "place > 0 && place != from"),
    ("D14 every row as tall as the one carried", F, "way >= heights[place + next] / 2 {", "way >= height / 2 {"),
    ("G13 a row's height known only where Edit changed it", V, "action: { heights.of[setting] = $0 }", "action: { if editing { heights.of[setting] = $0 } }"),
    ("G14 a row that still lands keeps the next from being taken", V, "guard drag == nil || lands else { return }", "guard drag == nil else { return }"),
    ("G15 any finger's lift drops the row carried", V, "dropped: { if taken == setting { drop($0) } })", "dropped: drop)"),
    ("G16 the next drag ended by the landing before it", V, "        landing?.cancel()\n", ""),
    ("G17 Done as a row lands puts it back", V, "            landed()\n            letGo()\n        }\n        .onChange", "            letGo()\n        }\n        .onChange"),
    ("G12 the page's own way not counted", V, "parent.moved(among - start)", "parent.moved(finger.y - start)"),
    ("D7 a keyboard that floats ends the rows where it floats", F, "keyboard.minY < window.maxY - 1, keyboard.maxY >= window.maxY - 1 else", "keyboard.minY < window.maxY - 1 else"),
    ("D8 a keyboard under the screen ends the rows at the screen's foot", F, "guard keyboard.height > 0, keyboard.minY < window.maxY - 1, ", "guard keyboard.height > 0, "),
    ("D6 any pull closes the menu", F, "by > 110 || by > 24 && speed > 700", "by > 24"),
    # The search.
    ("E1 the middle of a word", S, "words.contains { $0.hasPrefix(word) }", "words.contains { $0.contains(word) }"),
    ("E2 one word of several enough", S, "            } else {\n                return nil\n            }", "            } else {\n                continue\n            }"),
    ("E3 the notes before the names", S, "case title, plain, menu, note", "case note, title, plain, menu"),
    ("E4 notes from the first letter", S, "else if word.count > 2, let found", "else if let found"),
    ("E5 the Mac's name a word", S, 'title: Self.words(without(e.title, "the Mac"))', "title: Self.words(e.title)"),
    ("E6 an accent another letter", S, "[.caseInsensitive, .diacriticInsensitive, .widthInsensitive]", "[.caseInsensitive, .widthInsensitive]"),
    ("E7 the best word's place, not the worst's", S, "worst = max(worst, place)", "worst = min(worst, place)"),
    ("E8 a typed menu no better", S, "return (named ? 0 : ", "return ("),
    ("E9 the Mac's name marked", S, "!names.contains(where: { $0.overlaps(at..<end) }),", "names.count >= 0,"),
    ("E10 the first of two marked", S, ".map(\\.count).max() {", ".map(\\.count).min() {"),
    ("E11 a long sentence from its start", S, "shown(line[..<first]).count > 34 {", "shown(line[..<first]).count > 3400 {"),
    ("E12 a sentence cut in a word", S, "cut.lastIndex(of: \" \").map { String(cut[..<$0]) } ?? String(cut)", "String(cut)"),
    ("E13 a sentence the shorter name's", S, ".max { $0.count < $1.count }", ".min { $0.count < $1.count }"),
    ("E16 a Mac called Desktop hides Virtual Desktop, as until 2026-12-28", S, "for name in Self.names(in: text) {", "for name in Self.names(in: text) + text.ranges(of: \"Desktop\").prefix(Self.names(in: text).isEmpty ? 1 : 0) {"),
    ("E17 the marks round the name read", S, "String(text.filter { $0 != opens && $0 != closes })", "String(text)"),
    ("E18 a stop in the name ends a sentence", S, ", now.lastIndex(of: opens) ?? now.startIndex <= now.lastIndex(of: closes) ?? now.startIndex {", " {"),
    ("E19 a name cut at its start a word", S, "(from ?? text.startIndex)..<text.index(after: i)", "(from ?? i)..<text.index(after: i)"),
    ("E20 a name cut at its end a word", S, "return from.map { out + [$0..<text.endIndex] } ?? out", "return out"),
    ("E21 the panel's words without the name's marks", P, "        named.macInWords = SettingsSearch.naming(mac)\n", ""),
    ("E22 a row marked by its letters alone", W, "sought.named[text] ?? text", "text"),
    ("E23 the microphone's sentence without the marks", P, "client.microphoneRow(mac: mac) { return [footnote] }", "client.microphoneRow { return [footnote] }"),
    ("E14 a setting without everyday words", S, '.mute: "sound volume silence quiet audio",', ''),
    # The panel and the views.
    ("F1 a second row for a favorite", P, "guard let refusal = refusal(setting) else { return control(setting) }", "guard let refusal = refusal(setting) else { return AnyView(EmptyView()) }"),
    ("F2 a row called otherwise in the search", P, 'case .mute: return String(localized: "Mute")', 'case .mute: return String(localized: "Mute Sound")'),
    ("F8 a row's field keeping the keyboard over the page that opens", P, "    private func leaveFavorites() {\n        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)\n", "    private func leaveFavorites() {\n"),
    ("F3 the menu to add from left open under another page", P, "        leaveFavorites()\n        landing = nil\n", "        landing = nil\n"),
    ("F9 Favorites scrolling along as a menu opens at one of them", P, "            .id(Landing.Place(setting: setting))\n", "            .id(setting)\n"),
    ("F4 the newest not followed", P, ".onChange(of: favoritesAdded) { DispatchQueue.main.async { reader.scrollTo(FavoritesSection.foot) } }", ".onChange(of: favoritesAdded) { }"),
    ("F5 Game Controller's effect in its menu alone", P, "        .onChange(of: gameControllerOn) { _, _ in client.gamepadsChanged() }\n", ""),
    ("F7 a row let go back in its old place for a moment", P, "        changedFavorites = list.stored\n", ""),
    ("F6 moving under Reduce Motion", P, "Animation? { reduceMotion ? nil : .easeOut(duration: 0.28) }", "Animation? { .easeOut(duration: 0.28) }"),
    ("G1 Add a Favorite gone once there is one", V, "if !editing { addRow }", "if shown.isEmpty { addRow }"),
    ("G2 Edit with nothing to edit", V, "            if !shown.isEmpty {\n", "            if true {\n"),
    ("G3 no keyboard as the menu opens", V, ".onAppear { DispatchQueue.main.async { focused = true } }", ""),
    ("G4 the menu closes at the first pick", V, "return Button { toggle(setting) } label: {", "return Button { toggle(setting); close() } label: {"),
    ("G5 no Move Up for VoiceOver", V, "{ step(i, -1) }", "{ }"),
    ("G6 the page scrolls with the handle", V, "            other.view is UIScrollView\n", "            false\n"),
    ("H1 a link to App Icon's pictures, not the pictures", P, "guard setting.pictures else { return favoriteRow(setting) }", "guard false else { return favoriteRow(setting) }"),
    ("H2 the menu opened at its top", W, "open(menu, group.hits.first?.setting)", "open(menu, nil)"),
    ("H3 a row gone as its switch turns", W, "        if let last, last.typed == typed, last.settings == settings { return (last.hits, last.groups) }\n", ""),
    ("H5 the search's keyboard gone as the device turns", P, "                    seeking = false\n                    DispatchQueue.main.async { seeking = true }\n", ""),
    ("H6 a menu's page over the search as two pages fold to one list", P, "                    if layout.arrangement == .oneColumn { uncoverSearch() }\n", ""),
    ("H7 Connection Test runs on under a page that is gone", P, "        if !deep.isEmpty { client.connectionTester.stop(); deep = [] }\n", ""),
    ("H8 a menu opened by hand, and the next fold brings the keyboard over it", P, "        searchKeyboard.putAway()\n", ""),
    ("H9 the panel never says that the field has the keyboard", P, "                    searchKeyboard.changed(has, at: ProcessInfo.processInfo.systemUptime)\n", ""),
    ("K1 the keyboard back however long it was gone", S, "lostAt.map { time - $0 <= Self.fold } ?? false", "lostAt != nil"),
    ("K2 lost in a fold's first layout, gone in its second", S, "{ has || lostAt.map { time - $0 <= Self.fold } ?? false }", "{ has }"),
    ("K3 put away for a menu, and back with the fold", S, "mutating func putAway() { has = false; lostAt = nil }", "mutating func putAway() { lostAt = nil }"),
    ("K4 every word of its going counts anew", S, "if has, !now { lostAt = time }", "if !now { lostAt = time }"),
    ("K5 gone from a field that has it", S, "{ has || lostAt", "{ !has && lostAt"),
    ("H4 the keyboard over the menu that opens", P, "        seeking = false\n        searchKeyboard.putAway()\n", "        searchKeyboard.putAway()\n"),
    ("G11 the pane by the keyboard's frame wherever it floats", V, "        return SettingsFavorites.keyboardTop(here, in: window.bounds)\n", "        return here.height > 0 && here.minY < window.bounds.maxY - 1 ? here.minY : nil\n"),
    ("G7 a link that never rests", V, "guard next != page.contentOffset.y else { stop(); return }", ""),
    ("G10 Quality found by the frames its note names", P, "filter { ($0 != QualityPreset.veryLowNote && $0.contains(\" fps\")) == (setting == .frameRate) }", "filter { _ in setting == .quality }"),
    ("G9 Add a Favorite half under the keyboard", P, "if addingFavorites, top != nil { DispatchQueue.main.async", "if false { DispatchQueue.main.async"),
    ("G8 every word found marked in a cut line", W, ".prefix(once ? 1 : .max)", ""),
]
# The panel's text against rules.py: a switch that Settings draws and neither the search nor Favorites knows.
RULES = [
    ("R1 a switch written into its menu's group, as rows were until 2026-12-25", P, "        Rows {\n            one(.statsForNerds)\n        }\n",
     "        Rows {\n            one(.statsForNerds)\n            RowDivider()\n            Toggle(isOn: $statsForNerds) { Text(\"Every Figure\") }.rowFrame()\n        }\n"),
    ("R2 a setting's getter that control(_:) does not draw", P, "case .mute: return AnyView(muteControl)", "case .mute: return AnyView(EmptyView())"),
    ("R4 Native Touch among the choices with every Mac", P, "ForEach(TouchMode.choices(mac: client.hostNativeTouch), id: \\.self)", "ForEach(TouchMode.allCases, id: \\.self)"),
    ("R5 Touch Mode said without the Mac", P, "case .touchMode: return touchMode.title", "case .touchMode: return TouchMode.stored(touchModeRaw).title"),
    ("R3 a switch in a view of the file's own that no setting draws", P, "    var top: CGFloat = 6\n    var body: some View {\n",
     "    var top: CGFloat = 6\n    var body: some View {\n        Toggle(\"Notes\", isOn: .constant(true))\n"),
]
originals = {k: open(os.path.join(ROOT, v), encoding="utf-8").read() for k, v in FILES.items()}
exe = os.path.join(OUT, "mutant")
text_only = sys.argv[1:] == ["rules"]
named = lambda m: len(sys.argv) < 2 or any(m[0].startswith(a) for a in sys.argv[1:])
picked = [] if text_only else [m for m in MUTANTS if named(m)]
rules = [m for m in RULES if text_only or named(m)]
caught = 0
for name, which, old, new in picked:
    text = originals[which]
    if text.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {text.count(old)} times)"); continue
    paths = {}
    for k, v in FILES.items():
        paths[k] = os.path.join(OUT, "mutant-" + os.path.basename(v))
        open(paths[k], "w", encoding="utf-8").write(text.replace(old, new) if k == which else originals[k])
    if os.path.exists(exe): os.remove(exe)
    c = subprocess.run(["swiftc", "-O", os.path.join(ROOT, "iOSClient/SettingsMenus.swift"), paths[F], paths[S], os.path.join(SP, "main.swift"), "-o", exe],
                       capture_output=True, text=True)
    if c.returncode != 0:
        print(f"{name}: did not compile: {c.stderr.strip().splitlines()[0] if c.stderr.strip() else ''}"); continue
    r = subprocess.run([exe, paths[P], paths[V], paths[W]], capture_output=True, text=True, timeout=600)
    failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
    if r.returncode != 0:
        caught += 1
        print(f"{name}: caught ({len(failed)} FAIL lines; first: {failed[0][:150] if failed else 'exit ' + str(r.returncode)})")
    else:
        print(f"{name}: SURVIVED")
for name, which, old, new in rules:
    text = originals[which]
    if text.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {text.count(old)} times)"); continue
    path = os.path.join(OUT, "mutant-" + os.path.basename(FILES[which]))
    open(path, "w", encoding="utf-8").write(text.replace(old, new))
    r = subprocess.run([sys.executable, os.path.join(SP, "rules.py"), path], capture_output=True, text=True)
    failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
    if r.returncode == 1 and failed:
        caught += 1
        print(f"{name}: caught ({len(failed)} FAIL lines; first: {failed[0][:150]})")
    else:
        print(f"{name}: SURVIVED")
print(f"{caught} of {len(picked) + len(rules)} mutants caught")
sys.exit(0 if caught == len(picked) + len(rules) else 1)
