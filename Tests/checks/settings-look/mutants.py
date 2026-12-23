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
         "stream": "iOSClient/StreamScreen.swift", "pace": "iOSClient/SettingsPace.swift", "client": "iOSClient/StreamClient.swift"}
S, L, G, P, W, R, C = "place", "look", "pager", "panel", "stream", "pace", "client"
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
    ("C11 nothing forgotten for another page", S, "{ self = SettingsPlaceMemory() }", "{ }"),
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
    ("D11 every device's note left off", L, "return (parts + [applies]).joined(separator: \" \")", "return parts.joined(separator: \" \")"),
    ("D12 the rate said where this device does not show it", L, "if fps > 60, showsNote == nil {", "if fps > 60 {"),
    ("D13 the cable's note always", L, "if fastLink { parts.append(fastLinkNote) }", "parts.append(fastLinkNote)"),
    ("D14 a line where there is nothing to say", L, "        guard !items.isEmpty else { return [] }\n        switch self {\n        case .current", "        if items.isEmpty { return [\"\"] }\n        switch self {\n        case .current"),
    ("D15 Full Screen's one line in every look", L, "{ self == .c ? Self.fullScreenLine : whole }", "{ Self.fullScreenLine }"),
    ("D16 the test build's second note gone", L, "case .current: return [.quality, .applies]", "case .current: return [.quality]"),
    ("D17 the test build's line cut to what fits", L, "        case .current: return [SettingsMenus.line(items)]\n        case .a, .b: return []\n        case .c: return",
     "        case .a, .b: return []\n        case .current, .c: return"),
    # The pager.
    ("E1 the first screen made anew at every move", G, "            first\n                .still()", "            first\n                .id(open)\n                .still()"),
    ("E2 the first screen's insides animated by the slide", G, "            first\n                .still()\n", "            first\n"),
    ("E3 the page's insides animated by the slide", G, "                    .scrollDisabled(pull > 0)\n                    .still()\n", "                    .scrollDisabled(pull > 0)\n"),
    ("E4 the page reaching for the safe area as it goes", G, ".background { Palette.bar.ignoresSafeArea(edges: .vertical) }", ".background { Palette.bar.ignoresSafeArea() }"),
    ("E5 the first screen touched under a page", G, "                .allowsHitTesting(!open)\n", ""),
    ("E6 the first screen read under a page", G, "                .accessibilityHidden(open)\n", ""),
    ("E7 a slide under Reduce Motion", G, "        if fades { return .opacity }\n", ""),
    ("E8 the rows scrolling under the finger that draws the page", G, "                    .scrollDisabled(pull > 0)\n", ""),
    ("E9 the page not drawn by the finger", G, "moved: { pull = CGFloat($0) }", "moved: { _ in }"),
    ("E16 the next page drawn back as the last was left", G, "        .onChange(of: open) { _, open in if !open { pull = 0 } }\n", ""),
    ("E17 a page let go sent past the screen's edge", G, "Standing(x: width - SettingsMotion.page(width: width, pull: drawn))", "Standing(x: width)"),
    ("E10 a place not restored in another size", G, "            .onChange(of: screen.layout) { _, layout in screen.place.restore(reader, in: layout) }\n", ""),
    ("E11 a place not restored in a view made anew", G, "onAppear { screen.place.restore(reader, in: screen.layout) }", "onAppear { }"),
    ("E12 the place kept into another connection", G, "if let kept = sessions[id], kept.connected == client.connectedAt { return kept.keeper }", "if let kept = sessions[id] { return kept.keeper }"),
    ("E13 the title's gap by hand", G, "private var gap = SettingsPane.titleGap", "private var gap: CGFloat = 2"),
    ("E14 the title cut to one line", G, ".lineLimit(2)\n                .fixedSize(horizontal: false, vertical: true)", ".lineLimit(1)"),
    # A move is drawn, not laid out: the rows and their ground as one (2026-12-23).
    ("G1 a page moved by its layout", G, "content.modifier(MovedWhole(x: layoutDirection == .rightToLeft ? -x : x, y: 0).ignoredByLayout())", "content.padding(.leading, x).padding(.trailing, -x)"),
    ("G2 a page coming in by its layout", G, "insertion: .modifier(active: Standing(x: width), identity: Standing(x: 0)),", "insertion: .move(edge: .trailing),"),
    ("G3 a page from the wrong side, right to left", G, "layoutDirection == .rightToLeft ? -x : x", "x"),
    ("G4 a move with no frames between its ends", G, "        set { x = newValue.first; y = newValue.second }", "        set { }"),
    ("G5 the pane laid out again at each frame", G, "MovedWhole(x: 0, y: travel).ignoredByLayout(), identity: MovedWhole(x: 0, y: 0).ignoredByLayout()", "MovedWhole(x: 0, y: travel), identity: MovedWhole(x: 0, y: 0)"),
    ("G6 Settings opened by its layout, its ground after its rows", W, "reduceMotion ? .opacity : MovedWhole.rising(SettingsPane.travel(height: height, topInset: topInset))", "reduceMotion ? .opacity : .move(edge: .bottom)"),
    ("G7 Settings sliding under Reduce Motion", W, "reduceMotion ? .opacity : MovedWhole.rising(", "MovedWhole.rising("),
    # The screen at its full rate while Settings moves or is used (2026-12-23).
    ("H1 let go before it stands still", S, "static let settles = 2.0", "static let settles = 1.0"),
    ("H2 the screen kept at its full rate long after", S, "static let settles = 2.0", "static let settles = 4.0"),
    ("H3 a shorter move ending a longer one", S, "movesUntil = max(movesUntil, now + seconds * Self.settles)", "movesUntil = now + seconds * Self.settles"),
    ("H4 nothing asked while a finger is on it", S, "{ draws(at: now) || now - usedAt < Self.linger }", "{ draws(at: now) }"),
    ("H5 nothing asked while it moves", S, "{ draws(at: now) || now - usedAt < Self.linger }", "{ now - usedAt < Self.linger }"),
    ("H6 the screen never at rest again", S, "static let linger = 0.5", "static let linger = 5.0"),
    ("H7 the opening at whatever rate iOS gives", W, "        settingsPace.moves(.open)\n", ""),
    ("H8 the closing too", W, "        settingsPace.moves(.close)\n", ""),
    ("H9 a page too", P, "        pace.moves(.page)\n", ""),
    ("H10 going back too", P, "        pace.moves(.back)\n", ""),
    ("H11 a page let go too", G, "        pace.moves(.settle)\n", ""),
    ("H12 a scroll not told", G, "                screen.pace.scrolled()\n", ""),
    ("H13 only the stream's rate asked for", R, "FramePace.ask(stream: fastest, screen: fastest)", "FramePace.ask(stream: client.wantedFPS, screen: fastest)"),
    ("H14 the screen at 120 and SwiftUI still at 60", R, "        #else\n        if rate.draws(at: now) { beat.count &+= 1 }\n        #endif\n", "        #endif\n"),
    ("H15 the link never let go", R, "        if !rate.asks(at: now) { stop() }\n", ""),
    ("H16 the beat read by nothing", W, "        .modifier(SettingsPaced(pace: settingsPace, client: client, open: settingsOpen))\n", ""),
    ("H17 the watch of the touches in the rows' way", R, "func canPrevent(_ other: UIGestureRecognizer) -> Bool { false }", "func canPrevent(_ other: UIGestureRecognizer) -> Bool { true }"),
    ("H18 every second drawing the screen under Settings", C, "if !underSettings || remoteRoute != nil { objectWillChange.send() }", "objectWillChange.send()"),
    ("H19 every window's picture too", C, "if underSettings { waitingThumbnails[window] = image } else { thumbnails[window] = image }", "thumbnails[window] = image"),
    ("H20 the pictures that came meanwhile lost", C, "if !came.isEmpty { thumbnails.merge(came) { $1 } }", ""),
    ("H21 the screen left stale after Settings", R, "                if self?.open != true { client?.underSettings = false }\n", ""),
    # The panel.
    ("F1 a scroll view finding its width where it is", P, "            .frame(width: scroll.width)\n            .padding(.leading, scroll.minX - page.minX)\n            .padding(.trailing, page.maxX - scroll.maxX)\n",
     "            .ignoresSafeArea(edges: .horizontal)\n"),
    ("F2 the rows' width found", P, "                    .frame(width: column.width, alignment: .leading)\n", ""),
    ("F3 the pager short of the screen's edges", P, "back: goBack, held: heldPull)\n                .ignoresSafeArea(edges: .horizontal)\n", "back: goBack, held: heldPull)\n"),
    ("F4 a menu's place not noted", P, "        firstPlace.opens(p)\n", ""),
    ("F5 the page before's place kept for this one", P, "        pagePlace.forget()\n", ""),
    ("F6 a row's press left to act at the swipe's lift", P, "                takeStroke(from: pan, in: view)\n", ""),
    ("F7 the menus' group known as one row", P, ".modifier(SettingsMark(row == .menus ? nil : .row(row)))", ".modifier(SettingsMark(.row(row)))"),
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
        c = subprocess.run(["swiftc", "-O", paths["menus"], paths[S], paths[L], os.path.join(SP, "main.swift"), "-o", exe],
                           capture_output=True, text=True)
        if c.returncode != 0:
            print(f"{name}: did not compile: {c.stderr.strip().splitlines()[0] if c.stderr.strip() else ''}"); continue
        built_from_sources = which not in (S, L)
    elif not built_from_sources:
        os.remove(exe)
        subprocess.run(["swiftc", "-O", paths["menus"], paths[S], paths[L], os.path.join(SP, "main.swift"), "-o", exe], check=True)
        built_from_sources = True
    r = subprocess.run([exe, paths[G], paths[P], paths[W], paths[R], paths[C]], capture_output=True, text=True, timeout=600)
    failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
    if r.returncode != 0:
        caught += 1
        print(f"{name}: caught ({len(failed)} FAIL lines; first: {failed[0][:150] if failed else 'exit ' + str(r.returncode)})")
    else:
        print(f"{name}: SURVIVED")
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
