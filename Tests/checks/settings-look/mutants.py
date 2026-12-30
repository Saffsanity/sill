"""Mutants of iOSClient/SettingsPlace.swift, SettingsLook.swift, SettingsPager.swift and of the panel's text
(docs/settings-pane-plan.md, "Menus"): each changes one of them in one place and must make the check (main.swift) fail.
usage: mutants.py [NAME…]   only the mutants whose names begin so"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "settings-look")
os.makedirs(OUT, exist_ok=True)
FILES = {"place": "iOSClient/SettingsPlace.swift", "look": "iOSClient/SettingsLook.swift", "pager": "iOSClient/SettingsPager.swift",
         "panel": "iOSClient/HostSettingsPanel.swift", "menus": "iOSClient/SettingsMenus.swift",
         "stream": "iOSClient/StreamScreen.swift", "client": "iOSClient/StreamClient.swift", "book": "iOSClient/SettingsBook.swift"}
S, L, G, P, W, C, B = "place", "look", "pager", "panel", "stream", "client", "book"
MUTANTS = [
    # The motion.
    ("A1 the first screen left where it is under a page", S, "open ? -under * width * (1 - share(pull)) : 0", "0"),
    ("A2 the first screen gone the whole width (a gap as it goes)", S, "static let under: CGFloat = 0.3", "static let under: CGFloat = 1.2"),
    ("A3 the first screen not coming with the finger", S, "open ? -under * width * (1 - share(pull)) : 0", "open ? -under * width : 0"),
    ("A4 the page not coming with the finger", S, "{ width * share(pull) }", "{ 0 }"),
    ("A5 the page drawn past its end", S, "{ min(max(pull, 0), 1) }", "{ pull }"),
    ("A6 the first screen dark with no page", S, "{ open ? shade * Double(1 - share(pull)) : 0 }", "{ shade * Double(1 - share(pull)) }"),
    ("A7 the first screen as clear under a page", S, "static let shade: Double = 0.35", "static let shade: Double = 0"),
    # A place.
    ("B1 a row cut at the top taken", S, "var whole: Bool { top >= -0.5 && top + height <= room + 0.5 }", "var whole: Bool { top + height <= room + 0.5 }"),
    ("B2 a row cut at the bottom taken", S, "var whole: Bool { top >= -0.5 && top + height <= room + 0.5 }", "var whole: Bool { top >= -0.5 }"),
    ("B3 the last whole row, not the first", S, ".sorted { $0.value.from < $1.value.from }", ".sorted { $0.value.from > $1.value.from }"),
    ("B4 a place at the top too", S, "$0.value.room > 0 && $0.value.scrolled > 0.5", "$0.value.room > 0"),
    ("B5 a place where nothing scrolls", S, "$0.value.room > 0 && $0.value.scrolled > 0.5", "$0.value.scrolled > 0.5"),
    ("B6 the share of the room alone, not less the row", S, "min(max(top / (room - height), 0), 1)", "min(max(top / room, 0), 1)"),
    ("B7 a share past the ends", S, "min(max(top / (room - height), 0), 1)", "top / (room - height)"),
    ("B8 a group taller than the room by its share", S, "{ SettingsPlace(mark: $0.key, share: 0) }", "{ SettingsPlace(mark: $0.key, share: 1) }"),
    ("B9 nowhere when no row is whole", S, "return scrolled.first { $0.value.top + $0.value.height > 0 }.map { SettingsPlace(mark: $0.key, share: 0) }", "return nil"),
    ("B10 a menu tapped at the top held where it stood", S, "at.room > 0, at.scrolled > 0.5 else { return SettingsPlace(mark: mark, share: nil) }",
     "at.room > 0 else { return SettingsPlace(mark: mark, share: nil) }"),
    ("B11 a menu tapped only ever brought into view", S, "        return SettingsPlace(mark: mark, share: at.share)\n    }\n}", "        return SettingsPlace(mark: mark, share: nil)\n    }\n}"),
    # The memory.
    ("C1 a new layout's own scrolling taken for the person's", S, "guard moved, time - laidOutAt >= Self.settle else { return }", "guard moved else { return }"),
    ("C2 the person's never taken", S, "guard moved, time - laidOutAt >= Self.settle else { return }", "return"),
    ("C3 no time to settle", S, "static let settle: Double = 0.6", "static let settle: Double = 0"),
    ("C4 a menu's place outliving the next scroll", S, "        opened = nil\n        if leftIn", "        if leftIn"),
    ("C5 a menu's place lost at once", S, "var place: SettingsPlace? { opened ?? SettingsPlace.left(left) }", "var place: SettingsPlace? { SettingsPlace.left(left) }"),
    ("C6 the scroll's place lost", S, "var place: SettingsPlace? { opened ?? SettingsPlace.left(left) }", "var place: SettingsPlace? { opened }"),
    ("C7 an older layout's marks kept in the newer's place", S, "            left = now\n", ""),
    ("C8 an older layout's marks standing in the newer", S, "        before.merge(now) { $1 }\n        now = [:]\n", ""),
    ("C9 a row a layout did not tell again forgotten", S, "{ now[mark] ?? before[mark] }", "{ now[mark] }"),
    ("C10 rows that fit taken for the top", S, "        guard seen.room > 0 else { return }          // the rows fit: nothing scrolls, so nothing was left anywhere\n", ""),
    ("C22 a deleted favorite still a place", S, "        left[mark] = nil\n", ""),
    ("C11 nothing forgotten for another page", S, "{ self = SettingsPlaceMemory() }", "{ }"),
    # Opened again as it was closed.
    ("C12 every opening at its top", S, "same = opening != self.opening && shape == self.shape", "same = false"),
    ("C13 begun as another shape stood", S, "same = opening != self.opening && shape == self.shape", "same = opening != self.opening"),
    ("C14 begun again as it is used", S, "        guard opening != self.opening || shape != self.shape else { return }\n", ""),
    ("C15 an opening's own scrolling in its start", S, "        closed = same ? now : [:]\n        now = [:]\n", "        closed = same ? now : [:]\n"),
    ("C16 a distance taken for a share", S, "return min(rows.scrolled / furthest, 1)", "return min(rows.scrolled, 1)"),
    ("C17 past the rows' end", S, "return min(rows.scrolled / furthest, 1)", "return rows.scrolled / furthest * 1.1"),
    ("C18 rows never known to scroll, so made twice each time", S, "{ same && (closed[part]?.furthest ?? 0) > 0.5 }", "{ false }"),
    ("C19 rows that fit taken for ones that scroll", S, "{ same && (closed[part]?.furthest ?? 0) > 0.5 }", "{ same }"),
    ("C20 one place for both sides of a fold", S, "mutating func stands(_ part: AnyHashable, scrolled: CGFloat) { now[part", "mutating func stands(_ part: AnyHashable, scrolled: CGFloat) { now[\"cover\""),
    ("C21 a layout that is going heard", S, "{ opening == self.opening && shape == self.shape }", "{ opening == self.opening }"),
    # The looks.
    ("D1 a look Noah has not picked", L, "static let standard: SettingsLook = .c", "static let standard: SettingsLook = .b"),
    ("D2 a menu in no subject", L, "[.files, .recording], [.connection, .look, .about]]", "[.files, .recording], [.connection, .about]]"),
    ("D3 a menu in two", L, "[.files, .recording], [.connection, .look, .about]]", "[.files, .recording], [.connection, .look, .about, .files]]"),
    ("D4 the menus' order changed", L, "[[.picture, .sound], [.touch,", "[[.sound, .picture], [.touch,"),
    ("D5 an empty card left", L, "Self.subjects.map { subject in menus.filter(subject.contains) }.filter { !$0.isEmpty }", "Self.subjects.map { subject in menus.filter(subject.contains) }"),
    ("D6 the summaries in every look", L, "        case .a, .b: return []\n", "        case .a, .b: return [SettingsMenus.line(items)]\n"),
    ("D7 the heading gone from the test build's look", L, "var heading: Bool { self == .current || self == .c }", "var heading: Bool { self == .c }"),
    ("D8 c's line only ever whole", L, "(1...items.count).reversed().map { SettingsMenus.line(Array(items.prefix($0))) }", "[SettingsMenus.line(items)]"),
    ("D9 Full Screen in the card in c too", L, "var fullScreenInCard: Bool { self == .b }", "var fullScreenInCard: Bool { self == .b || self == .c }"),
    ("D10 c's shortest line first", L, "(1...items.count).reversed().map", "(1...items.count).map"),
    ("D11 every device's note left off", L, "return (parts + [applies]).joined(separator: sentenceGap)", "return parts.joined(separator: sentenceGap)"),
    ("D31 a rate over the Mac's limit not said to raise it", L, "guard let limit else {", "guard let limit, limit < 0 else {"),
    ("D32 Picture and Display's note names Frame Rate", P, "            Footnote(text: SettingsLook.appliesAbove(mac: mac))\n", "            Footnote(text: appliesToEveryDevice)\n"),
    ("D33 the limit said where no rate is over it", P, "limit.flatMap { l in client.frameRates.contains { $0 > l } ? l : nil }", "limit"),
    ("D34 Fill the Picture silent while windows come to the Desktop", P, "Footnote(text: fillPictureNote(on: fills), top: 0)", "Footnote(text: FillPictureWords.footnote(on: fills), top: 0)"),
    ("D30 80 fps said to take twice", L, "fps == 120 ? String(", "fps >= 80 ? String("),
    ("D12 the rate said where this device does not show it", L, "if fps > 60, showsNote == nil {", "if fps > 60 {"),
    ("D13 the cable's note always", L, "if fastLink { parts.append(fastLinkNote) }", "parts.append(fastLinkNote)"),
    ("D14 a line where there is nothing to say", L, "        guard !items.isEmpty else { return [] }\n        switch self {\n        case .current", "        if items.isEmpty { return [\"\"] }\n        switch self {\n        case .current"),
    ("D15 Full Screen's one line in every look", L, "{ self == .c ? Self.fullScreenLine : whole }", "{ Self.fullScreenLine }"),
    ("D16 the test build's second note gone", L, "case .current: return [.quality, .applies]", "case .current: return [.quality]"),
    ("D17 the test build's line cut to what fits", L, "        case .current: return [SettingsMenus.line(items)]\n        case .a, .b: return []\n        case .c: return",
     "        case .a, .b: return []\n        case .current, .c: return"),
    # The pager.
    ("E1 the first screen made anew at every move", G, "            first\n                .still(!moves)", "            first\n                .id(open)\n                .still(!moves)"),
    ("E2 the first screen's insides animated by the slide", G, "            first\n                .still(!moves)\n", "            first\n"),
    ("E2b a page's swipe back taken by the one under it too", G, "active: open && !covered,", "active: open,"),
    ("E2c a nested page never slides", P, "nests: page == .connection || page == .bar,", "nests: false,"),
    ("E3 the page's insides animated by the slide", G, "                    .scrollDisabled(pull > 0)\n                    .still(!nests)\n", "                    .scrollDisabled(pull > 0)\n"),
    ("E4 the page reaching for the safe area as it goes", G, ".background { Palette.bar.ignoresSafeArea(edges: .vertical) }", ".background { Palette.bar.ignoresSafeArea() }"),
    ("E5 the first screen touched under a page", G, "                .allowsHitTesting(!open)\n", ""),
    ("E6 the first screen read under a page", G, "                .accessibilityHidden(open)\n", ""),
    ("E7 a slide under Reduce Motion", G, "        if fades { return .opacity.lettingGo }\n", ""),
    ("E8 the rows scrolling under the finger that draws the page", G, "                    .scrollDisabled(pull > 0)\n", ""),
    ("E9 the page not drawn by the finger", G, "moved: { pull = CGFloat($0) }", "moved: { _ in }"),
    ("E16 the next page drawn back as the last was left", G, "        .onChange(of: open) { _, open in if !open { pull = 0 } }\n", ""),
    ("E17 a page let go sent past the screen's edge", G, "Standing(x: width - SettingsMotion.page(width: width, pull: drawn))", "Standing(x: width)"),
    ("E10 a place not restored in another size", G, "            .onChange(of: screen.layout) { _, layout in screen.place.restore(reader, in: layout) }\n", ""),
    ("E11 a place not restored in a view made anew", G, "onAppear { screen.place.restore(reader, in: screen.layout) }", "onAppear { }"),
    ("E21 the rows scrolled to their place as Settings comes up", G, "        if Self.canBegin, starts.begins { return }\n", ""),
    ("E22 the scroll view not made at its place", P, "            .settingsStart(screen)\n", ""),
    ("E23 the rows made twice at each opening", P, "if offersTour || screen.place.start(screen.scrolling(scroll)).scrolls {", "if false {"),
    ("E12 the place kept into another connection", G, "if let kept = sessions[id], kept.connected == client.connectedAt { return kept.keeper }", "if let kept = sessions[id] { return kept.keeper }"),
    ("E13 the title's gap by hand", G, "private var gap = SettingsPane.titleGap", "private var gap: CGFloat = 2"),
    ("E14 the title cut to one line", G, ".lineLimit(2)\n                    .fixedSize(horizontal: false, vertical: true)", ".lineLimit(1)"),
    ("E18 a page gone back from keeping the first screen's touches", G, "identity: Standing(x: 0))).lettingGo", "identity: Standing(x: 0)))"),
    ("E19 a page that goes on for a second after it looks still", G, "return .settling(duration: SettingsPane.openSeconds)", "return .spring(duration: SettingsPane.openSeconds, bounce: 0)"),
    ("E20 a page's own motion, not the pane's", P, "reduceMotion ? .easeOut(duration: 0.2) : .settingsMove }", "reduceMotion ? .easeOut(duration: 0.2) : .easeInOut(duration: 0.35) }"),
    # Two pages side by side (2026-12-25).
    ("K1 the pages jumping to their places", S, "{ (level - at) * turn }", "{ 0 }"),
    ("K2 the pages from the other side", S, "{ (level - at) * turn }", "{ (at - level) * turn }"),
    ("K3 the pages half as far as the finger", S, "share(pull * width / turn)", "share(pull)"),
    ("K4 a page's controls animated by the slide", B, "                    .still()\n", ""),
    ("K5 the pages laid out again at each frame", B, "turn: fades ? 0 : turn).ignoredByLayout())", "turn: fades ? 0 : turn))"),
    ("K6 the slide the wrong way, right to left", B, "turn: fades ? 0 : turn)", "turn: fades ? 0 : -turn)"),
    ("K7 a slide under Reduce Motion", B, "        if fades { return .opacity.lettingGo }\n", ""),
    ("K8 a gray bar over the middle as they go", B, "                .zIndex(100)\n", "                .zIndex(100)\n            Palette.bar.frame(width: 40)\n"),
    ("K9 the page gone past the edge still touched", B, "                    .allowsHitTesting(i >= level)\n", ""),
    ("K10 a page that went keeping its touches", B, "identity: Standing(x: 0))).lettingGo", "identity: Standing(x: 0)))"),
    ("K11 a page from beside Connection's, over the menus, on a way of two", B, "Standing(x: CGFloat(jump) * turn)", "Standing(x: turn)"),
    ("K12 a page let go sent too far", B, "Standing(x: (1 - drawn) * turn)", "Standing(x: turn)"),
    ("K13 what a finger drew kept a page back", B, "let drawn = pull.level == level ? pull.share : 0", "let drawn = pull.share"),
    ("K14 no swipe back on two pages", B, "SettingsBackSwipe(active: level > 0 && !covered,", "SettingsBackSwipe(active: false,"),
    ("K14b both pages go back under the editor's own swipe", B, "SettingsBackSwipe(active: level > 0 && !covered,", "SettingsBackSwipe(active: level > 0,"),
    ("K15 one list everywhere", P, "        if l.arrangement == .twoColumns {\n", "        if false {\n"),
    ("K21 one list fading over two pages at a turn", P, "                .transaction(value: layout.arrangement) { $0.animation = nil }\n", ""),
    ("K16 a slide from menu to menu", P, "        guard page == nil else { page = p; return }\n", ""),
    ("K17 the open menu not marked", P, "                        .modifier(OpenRow(open: page == p, first: p == card.first, last: p == card.last))\n", ""),
    ("K18 a row marked in one list, under its page", B, "let shown = open && marks\n", "let shown = open\n"),
    ("K19 Stop slid away with the first page", P, "                .opacity(on ? 1 : 0)\n", "                .opacity(leaf == .first ? 1 : 0)\n"),
    ("K20 a page's place lost as it moves to the left", G, "let at = opened ?? scroll\n", "let at = scroll\n"),
    ("K26 a chevron that points one way in every language", G, "\"chevron.backward\"", "\"chevron.left\""),
    ("K22 the pages on the wrong sides, right to left", B, ".offset(x: page.x)", ".offset(x: layoutDirection == .rightToLeft ? -page.x : page.x)"),
    ("K23 the list of menus half a page down", P, "focus: .unseen).opacity(0).allowsHitTesting(false).accessibilityHidden(true)", "focus: .unseen).hidden()"),
    ("K24 a header as tall as it is let", P, "        .fixedSize(horizontal: false, vertical: true)\n    }\n\n    private func leafName(", "    }\n\n    private func leafName("),
    ("K25 the way back over the Mac's name", G, ".delay(0.14)", ""),
    # A move is drawn, not laid out: the rows and their ground as one (2026-12-23).
    ("G1 a page moved by its layout", G, "content.modifier(MovedWhole(x: x, y: 0).ignoredByLayout())", "content.padding(.leading, x).padding(.trailing, -x)"),
    ("G2 a page coming in by its layout", G, "insertion: .modifier(active: Standing(x: width), identity: Standing(x: 0)),", "insertion: .move(edge: .trailing),"),
    ("G3 a page from the wrong side, right to left", G, "MovedWhole(x: x, y: 0)", "MovedWhole(x: layoutDirection == .rightToLeft ? -x : x, y: 0)"),
    ("G4 a move with no frames between its ends", G, "        set { x = newValue.first; y = newValue.second }", "        set { }"),
    ("G5 the pane laid out again at each frame", G, "MovedWhole(x: 0, y: travel).ignoredByLayout(), identity: MovedWhole(x: 0, y: 0).ignoredByLayout()", "MovedWhole(x: 0, y: travel), identity: MovedWhole(x: 0, y: 0)"),
    ("G6 Settings opened by its layout, its ground after its rows", W, "MovedWhole.rising(SettingsPane.travel(height: height, topInset: topInset))", ".move(edge: .bottom)"),
    ("G7 Settings sliding under Reduce Motion", W, "(reduceMotion ? AnyTransition.opacity : MovedWhole.rising(", "(MovedWhole.rising("),
    # Nothing drawn anew under Settings (2026-12-23); its rate is Tests/checks/full-rate's.
    ("H18 every second drawing the screen under Settings", C, "        set { linkSecond.stats = newValue }\n", "        set { objectWillChange.send(); linkSecond.stats = newValue }\n"),
    ("H19 every window's picture too", C, "if underSettings { waitingThumbnails[window] = image } else { thumbnails[window] = image }", "thumbnails[window] = image"),
    ("H20 the pictures that came meanwhile lost", C, "if !came.isEmpty { thumbnails.merge(came) { $1 } }", ""),
    ("H21 the screen left stale after Settings", G, "{ if opening == left { client.underSettings = false } }", "{ }"),
    ("H22 the client not told", W, "        .modifier(SettingsCovers(client: client, open: settingsOpen, quickOpened: quickOpenShown))\n", ""),
    ("H23 told only once Settings has gone, a frame late", G, "static let gone = 2.0", "static let gone = 0.0"),
    # The panel.
    ("F1 a scroll view finding its width where it is", P, "            .frame(width: scroll.width)\n            .padding(.leading, scroll.minX - page.minX)\n            .padding(.trailing, page.maxX - scroll.maxX)\n",
     "            .ignoresSafeArea(edges: .horizontal)\n"),
    ("F2 the rows' width found", P, "                    .frame(width: column.width, alignment: .leading)\n", ""),
    ("F3 the pager short of the screen's edges", P, "topInset: geo.safeAreaInsets.top) }\n                .ignoresSafeArea(edges: .horizontal)\n", "topInset: geo.safeAreaInsets.top) }\n"),
    ("F4 a menu's place not noted", P, "        firstPlace.opens(p)\n", ""),
    ("F5 the page before's place kept for this one", P, "        firstPlace.opens(p)\n        pagePlace.forget()\n", "        firstPlace.opens(p)\n"),
    ("F7 the menus' group known as one row", P, ".modifier(SettingsMark(row == .menus || row == .favorites ? nil : .row(row)))", ".modifier(SettingsMark(.row(row)))"),
    ("F8 the rows' place not kept", P, "            .settingsPlace(screen, reader)\n", ""),
    ("F9 a menu's row without its mark", P, "                        .modifier(SettingsMark(.menu(p)))\n", ""),
    ("F10 a menu's line kept as an older text size had it", P, "ForEach(lines, id: \\.self) { Text($0) } }.id(typeSize)", "ForEach(lines, id: \\.self) { Text($0) } }"),
    ("F11 a cut line read as it is cut", P, "                            .accessibilityLabel(whole)\n", ""),
    ("F12 Full Screen's words whatever the look", P, "SettingsLook.shown.fullScreenNote(whole: FullScreenPolicy.Copy.footnote)", "FullScreenPolicy.Copy.footnote"),
]
wanted = sys.argv[1:]
if wanted: MUTANTS = [m for m in MUTANTS if any(m[0].startswith(w + " ") or m[0] == w for w in wanted)]
originals = {k: open(os.path.join(ROOT, v), encoding="utf-8").read() for k, v in FILES.items()}
exe = os.path.join(OUT, "mutant")
if os.path.exists(exe): os.remove(exe)
caught, built_from_sources = 0, False
for name, which, old, new in MUTANTS:
    text = originals[which]
    n = text.count(old)
    if n != 1:
        print(f"{name}: NOT APPLIED (pattern found {n} times)"); continue
    paths = {}
    for k in FILES:
        p = os.path.join(OUT, os.path.basename(FILES[k]))
        open(p, "w", encoding="utf-8").write(text.replace(old, new, 1) if k == which else originals[k])
        paths[k] = p
    # A mutant of the two files read as text needs no compile of its own: the check built from the sources reads it.
    if which in (S, L) or not os.path.exists(exe):
        if os.path.exists(exe): os.remove(exe)
        c = subprocess.run(["swiftc", "-O", paths["menus"], os.path.join(ROOT, "iOSClient/SettingsFavorites.swift"), paths[S], paths[L], os.path.join(SP, "main.swift"), "-o", exe],
                           capture_output=True, text=True)
        if c.returncode != 0:
            print(f"{name}: did not compile: {c.stderr.strip().splitlines()[0] if c.stderr.strip() else ''}"); continue
        built_from_sources = which not in (S, L)
    elif not built_from_sources:
        os.remove(exe)
        subprocess.run(["swiftc", "-O", paths["menus"], os.path.join(ROOT, "iOSClient/SettingsFavorites.swift"), paths[S], paths[L], os.path.join(SP, "main.swift"), "-o", exe], check=True)
        built_from_sources = True
    r = subprocess.run([exe, paths[G], paths[P], paths[W], paths[C], paths[B]], capture_output=True, text=True, timeout=600)
    failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
    if r.returncode != 0:
        caught += 1
        print(f"{name}: caught ({len(failed)} FAIL lines; first: {failed[0][:150] if failed else 'exit ' + str(r.returncode)})")
    else:
        print(f"{name}: SURVIVED")
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
