"""Mutants of Sill's widgets and their button: each changes one file in one place, in a copy, and must make the check
(main.swift, or rules.py for the sources around it) fail. A pattern that is not in its file exactly once is an error.
usage: mutants.py [--text]   --text: only that every pattern still matches."""
import os, shutil, subprocess, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
W, V, I, A = "QuickWidget.swift", "QuickWidgetViews.swift", "OpenMacIntent.swift", "SillActivity.swift"
Z, H = "../Sources/StreamProtocol/SharpIcons.swift", "../Sources/SillHost/StreamCoordinator.swift"
C, G, B, P, E, S = ("SillWidgets/Choices.swift", "SillWidgets/Widgets.swift", "SillWidgets/SillWidgets.swift", "Sill.xcodeproj/project.pbxproj", "Sill.entitlements",
                    "SillWidgets/OpenMacControl.swift")
MUTANTS = [
    ("large icons asked for again", Z, "wide < SharpIcons.pixels, ", "wide > 0, "),
    ("asked for without end", Z, "asked[app, default: 0] < SharpIcons.tries else", "asked[app, default: 0] < 99 else"),
    ("an ask without end of apps", Z, "out.count < SharpIcons.most && !out.contains(app)", "!out.contains(app)"),
    ("asked for before it came", Z, "guard let wide = width(app), wide", "guard case let wide = width(app) ?? 0, wide"),
    ("sent again and again", Z, " && !sent.contains(app) && !out.contains(app)", " && !out.contains(app)"),
    ("sent twice in one", Z, " && !sent.contains(app) && !out.contains(app)", " && !sent.contains(app)"),
    ("no end to what a connection gets", Z, "out.count + sent.count < most", "out.count < most"),
    ("any text an app's ID", Z, "(1...155).contains(app.utf8.count) && ", ""),
    ("the small one back in its place", Z, "new >= (now ?? 0)", "new > 0"),
    ("R: sent to anybody", H, "let key = routes[id]?.fingerprint, remote?.isPaired(key) == true else { return }\n        let apps = SharpIcons", "routes[id] != nil else { return }\n        let apps = SharpIcons"),
    ("R: sent while locked", H, "appsAndIconsSent.contains(id), !catalog.locked,", "appsAndIconsSent.contains(id),"),
    ("a forgotten Mac gives way to another", W, "return shelf.macs.first { $0.id == id }\n    }\n\n    /// A Mac's apps", "return shelf.macs.first { $0.id == id } ?? shelf.macs.first\n    }\n\n    /// A Mac's apps"),
    ("the first Mac, not the last used", W, "chosen ?? shelf.last else", "chosen else"),
    ("Used Last shows the favorites", W, "let first = choice == .favorites ? mac.favorites : mac.recent", "let first = mac.favorites"),
    ("an app twice", W, "second.filter { app in !first.contains { $0.id == app.id } }", "second"),
    ("the other list never fills", W, "(first + second.filter { app in !first.contains { $0.id == app.id } })", "(first)"),
    ("no end to the apps", W, ".prefix(count))", ".prefix(max(count, 9)))"),
    ("an app's name not kept", W, 'return "app:\\(id):\\(name)"', 'return "app:\\(id):"'),
    ("a widget set to Sill still opens it", W, "QuickOpen.isSill(parts[1]) ? .desktop : .app(", "false ? .desktop : .app("),
    ("a colon ends a name", W, 'split(separator: ":", maxSplits: 2', 'split(separator: ":", maxSplits: 3'),
    ("any app ID", W, ', QuickOpen.isAppID(parts[1]) else', " else"),
    ("a word that is not an app's", W, 'parts[0] == "app", ', ""),
    ("the Virtual Desktop opens the Desktop", W, "case .virtualDesktop: return .virtualDesktop\n            case .lastWindow: return .lastWindow", "case .virtualDesktop: return .desktop\n            case .lastWindow: return .lastWindow"),
    ("the apps not offered", W, "(mac.map { apps($0, .favorites, atMost: .max) } ?? [])", "(mac.map { apps($0, .favorites, atMost: 0) } ?? [])"),
    ("every Mac an iMac", W, "Face(symbol: MacIcon.symbol(mac.kind), name: mac.name", 'Face(symbol: "desktopcomputer", name: mac.name'),
    ("no mark for the Virtual Desktop", W, "case .virtualDesktop: face.mark = .symbol(virtualSymbol)", "case .virtualDesktop: break"),
    ("no mark for the last window", W, "case .lastWindow: face.mark = .symbol(windowSymbol)", "case .lastWindow: break"),
    ("an app's old name", W, "face.detail = app.name", "face.detail = name"),
    ("an app looked for among the favorites alone", W, "let app = (mac.favorites + mac.recent).first { $0.id == id } ??", "let app = mac.recent.first { $0.id == id } ??"),
    ("no Mac says it opens one", W, 'detail: String(localized: "Pair a Mac"))', 'detail: String(localized: "Desktop"))'),
    ("waiting says to pair", W, 'static let waiting = Face(symbol: MacIcon.unknown, name: "Sill", detail: String(localized: "Open a Mac"))', "static let waiting = pair"),
    ("the Desktop's tile an iMac", W, "Tile(picture: .symbol(MacIcon.symbol(mac.kind)), title: String(localized: \"Desktop\")", "Tile(picture: .symbol(\"desktopcomputer\"), title: String(localized: \"Desktop\")"),
    ("the places swapped", W, 'title: String(localized: "Virtual"), spoken: String(localized: "Virtual Desktop on \\(mac.name)"), request: .init(macID: mac.id, target: .virtualDesktop)', 'title: String(localized: "Virtual"), spoken: String(localized: "Virtual Desktop on \\(mac.name)"), request: .init(macID: mac.id, target: .desktop)'),
    ("four apps after the places", W, "atMost: across - places.count", "atMost: across"),
    ("a tile without its app", W, "request: .init(macID: mac.id, target: .app(app.id)))", "request: .init(macID: mac.id, target: .desktop))"),
    ("no word before any app is known", W, 'hint: tiles.isEmpty ? String(localized: "Apps you open on this Mac will show here.") : nil', "hint: nil"),
    ("five Macs", W, "static let across = 4", "static let across = 5"),
    ("a Mac twice", W, "chosen.filter { seen.insert($0).inserted }", "chosen"),
    ("others in place of forgotten ones", W, "return its.prefix(across)", "return (its.isEmpty ? shelf.macs : its).prefix(across)"),
    ("the button without a Mac", W, "QuickOpen.isMacID(parts[0]), let place", "let place"),
    ("the button opens the Desktop", W, "return .init(macID: parts[0], target: place.target)", "return .init(macID: parts[0], target: .desktop)"),
    ("a widget renamed", W, 'apps = "me.saffer.sill.apps"', 'apps = "me.saffer.sill.app"'),
    ("R: redrawn by the hour", G, ": .never)", ": .after(date.addingTimeInterval(3600)))"),
    ("R: grey in Light", V, "0x16181C : 0xFFFFFF", "0x16181C : 0xF2F2F7"),
    ("R: an app's icon on the Lock Screen", V, "            QuickSymbol(name: face.symbol, size: 24)\n        }", "            QuickSymbol(name: face.symbol, size: face.mark == .none ? 24 : 20)\n        }"),
    ("R: a Mac's name never covered", V, "Text(face.name).font(.headline).lineLimit(2).minimumScaleFactor(0.8).privacySensitive()", "Text(face.name).font(.headline).lineLimit(2).minimumScaleFactor(0.8)"),
    ("R: the line above the clock never covered", G, "Label(face.name, systemImage: face.symbol).privacySensitive()", "Label(face.name, systemImage: face.symbol)"),
    ("R: an app's icon never covered", V, "        .privacySensitive()\n        .accessibilityHidden(true)\n", "        .accessibilityHidden(true)\n"),
    ("R: VoiceOver says what is covered", V, 'covered.contains(.privacy) ? "Sill" : words', "words"),
    ("R: a press before a window is lost", I, "waiting = taker?(request) == true ? nil : request", "_ = taker?(request)"),
    ("R: one of the wide ones not offered", B, "        MacPlacesWidget()\n", ""),
    ("R: no choice on one of them", G, '"Four apps on a Mac, each one tap.")\n\n    @Parameter(title: "Mac") var mac: MacEntity?\n    @Parameter(title: "Apps", default: .favorites) var apps', '"Four apps on a Mac, each one tap.")\n\n    @Parameter(title: "Mac") var mac: MacEntity?\n    @Parameter(title: "Apps", default: .recent) var apps'),
    ("R: it reads the app's settings", C, "guard let file = QuickOpen.file else { return (nil, false) }", 'guard let file = QuickOpen.file, UserDefaults(suiteName: "x") != nil else { return (nil, false) }'),
    ("R: more of the app in the extension", P, "\t\t\t\tA10000010000000000005794 /* MacIcon.swift in Sources */,\n", "\t\t\t\tA10000010000000000005794 /* MacIcon.swift in Sources */,\n\t\t\t\tA1000001000000000000A016 /* SavedMacs.swift in Sources */,\n"),
    ("R: the button in Shortcuts", I, "isDiscoverable = false", "isDiscoverable = true"),
    ("R: the button's action without a word on unlocking", I, "    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication\n", ""),
    ("R: that word a comment", I, "    static let authenticationPolicy", "    // static let authenticationPolicy"),
    ("R: the button's action at any time", I, ".requiresLocalDeviceAuthentication", ".alwaysAllowed"),
    ("R: another device unlocked is enough", I, ".requiresLocalDeviceAuthentication", ".requiresAuthentication"),
    ("R: a second action without it", S, "@available(iOS 18.0, *)\nstruct OpenMacControl: ControlWidget {", "struct OtherIntent: AppIntent {\n    func perform() async throws -> some IntentResult { .result() }\n}\n\n@available(iOS 18.0, *)\nstruct OpenMacControl: ControlWidget {"),
    ("R: an action made by an extension", C, "struct MacEntity: AppEntity {", "extension Shelf: LiveActivityIntent {}\n\nstruct MacEntity: AppEntity {"),
    ("R: the microphone's stop waits for the unlock", A, ".alwaysAllowed", ".requiresLocalDeviceAuthentication"),
    ("R: the microphone's stop says nothing of it", A, "    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed\n", ""),
    ("R: another action on the card at any time", A, "struct StopMicrophoneIntent: LiveActivityIntent {", "struct OtherIntent: LiveActivityIntent {\n    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed\n}\n\nstruct StopMicrophoneIntent: LiveActivityIntent {"),
    ("R: a widget's form that acts", G, '    @Parameter(title: "Macs", size: 4) var macs: [MacEntity]?\n', '    @Parameter(title: "Macs", size: 4) var macs: [MacEntity]?\n    func perform() async throws -> some IntentResult { .result() }\n'),
    ("R: the button runs another action", S, "action: OpenMacIntent(word: value.word)", "action: OtherIntent(word: value.word)"),
    ("R: iOS takes an app's Link away", V, "widgetAccentedRenderingMode(.fullColor)", "widgetAccentedRenderingMode(.desaturated)"),
    ("R: so does its other mode", V, "widgetAccentedRenderingMode(.fullColor)", "widgetAccentedRenderingMode(.accentedDesaturated)"),
    ("R: colours in Tinted and Clear", V, "paint.own ? image : Self.grey(image)", "image"),
    ("R: the four apps are drawn, not Links", V, "if let url = paint.link(tile.request) { Link(destination: url) { look } } else { look }", "look"),
    ("R: the app without its App Group", E, "group.me.saffer.sill", "group.me.saffer.other"),
]
KEEP = [Z, H, "StreamClient.swift", "QuickOpen.swift", "MacIcon.swift", W, V, I, A, C, G, B, P, E, S, "SillWidgets/SillWidgets.entitlements", "SillWidgets/Info.plist", "SillWidgets/PrivacyInfo.xcprivacy"]
sources = {f: open(os.path.join(ROOT, "iOSClient", f), encoding="utf-8").read() for f in KEEP}
for name, f, old, new in MUTANTS:
    if sources[f].count(old) != 1 or old == new:
        sys.exit(f"error: {name}: its pattern is in {f} {sources[f].count(old)} times")
print(f"{len(MUTANTS)} patterns match")
if "--text" in sys.argv: sys.exit(0)

def fails(name, f, old, new):
    with tempfile.TemporaryDirectory() as t:
        for g, text in sources.items():
            os.makedirs(os.path.dirname(os.path.join(t, "iOSClient", g)), exist_ok=True)
            open(os.path.join(t, "iOSClient", g), "w", encoding="utf-8").write(text.replace(old, new) if g == f else text)
        if f not in (W, Z):
            return subprocess.run([sys.executable, os.path.join(HERE, "rules.py"), t], capture_output=True).returncode == 1
        shutil.copy(os.path.join(HERE, "main.swift"), t)
        shutil.copy(os.path.join(ROOT, "iOSClient", "QuickOpenPolicy.swift"), os.path.join(t, "iOSClient"))     # as it is: quick-open has its mutants
        built = subprocess.run(["swiftc", "-Onone", "iOSClient/QuickOpen.swift", "iOSClient/QuickOpenPolicy.swift", "iOSClient/MacIcon.swift", f"iOSClient/{W}", f"iOSClient/{Z}", "main.swift", "-o", "check"], cwd=t, capture_output=True, text=True)
        if built.returncode != 0:
            print(built.stderr[:600]); return None
        try: return subprocess.run(["./check"], cwd=t, capture_output=True, timeout=60).returncode != 0
        except subprocess.TimeoutExpired: return True
caught = 0
for m in MUTANTS:
    r = fails(*m)
    caught += r is True
    print(f"{m[0]}: " + ("caught" if r else "DOES NOT COMPILE" if r is None else "SURVIVED"), flush=True)
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
