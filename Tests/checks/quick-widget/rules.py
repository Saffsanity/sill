"""What the widget extension's sources keep to, which no compiled check sees. usage: rules.py [ROOT]"""
import glob, os, plistlib, re, sys
root = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..")
base = os.path.join(root, "iOSClient")
def read(p): return open(os.path.join(base, p), encoding="utf-8").read()
def code(t): return "\n".join(re.sub(r"(^|\s)//.*", "", l) for l in t.split("\n"))
own = {f: code(read("SillWidgets/" + f)) for f in ("SillWidgets.swift", "Choices.swift", "Widgets.swift", "OpenMacControl.swift")}
shared = {f: code(read(f)) for f in ("MacIcon.swift", "QuickOpen.swift", "QuickWidget.swift", "QuickWidgetViews.swift", "OpenMacIntent.swift")}
# Sill's Live Activity, in the same extension: what it keeps to is Tests/checks/live-activities' to say.
live = {"SillLiveActivity.swift", "LiveFace.swift", "SillActivity.swift", "LiveActivityViews.swift"}
views, widgets = shared["QuickWidgetViews.swift"], own["Widgets.swift"]
drawn = views[:views.index("#if DEBUG")]
everything = "\n".join(list(own.values()) + list(shared.values()))
project = open(os.path.join(base, "Sill.xcodeproj", "project.pbxproj"), encoding="utf-8").read()
rules = []
def rule(ok, name): rules.append(bool(ok)); print(("ok   " if ok else "FAIL ") + name)

# What the extension is made of: exactly these files, so that nothing else of the app's comes into it unseen.
sources = project[project.index("A10000010000000000005741 /* Sources */ = {"):]
sources = set(re.findall(r"/\* (\S+) in Sources \*/", sources[:sources.index("};")]))
rule(sources == set(own) | set(shared) | live, f"the extension compiles these files alone: {sorted(sources)}")
rule(set(re.findall(r"^import (\w+)", everything, re.M)) == {"AppIntents", "Foundation", "SwiftUI", "UIKit", "WidgetKit"}, "Apple's drawing and intents alone, and none of Sill's packages")
rule(not re.search(r"SecItem|kSec|UserDefaults|URLSession|NWConnection|NWBrowser|Network|recognitionKey|fingerprint|addresses|Pasteboard", everything.replace('UserDefaults.standard.string(forKey: "SillWidgetGallery")', "")),
     "no Keychain, settings, network, pin or address")
rule(everything.count("QuickOpen.read(") == 1 and everything.count("contentsOfFile:") == 1 and "contentsOfFile: file.path" in own["Choices.swift"]
     and "QuickOpen.iconFile(name)" in own["Choices.swift"] and "write(" not in everything, "it reads the shelf and its icons, and writes nothing")
rule(not re.search(r"thumbnail|preview(Picture|Image)|macPreviews", everything, re.I), "no picture of a Mac's screen")
# Battery.
rule(everything.count("policy:") == 1 and "policy: waits ? .after(date.addingTimeInterval(15 * 60)) : .never" in widgets, "a timeline never ends by a clock, but while the shelf cannot be read yet")
rule(not re.search(r"TimelineView|\.timer|\.relative|withAnimation|\.animation\(", "\n".join(own.values()) + drawn), "nothing on it moves or counts")
# The Lock Screen.
for head in ("struct QuickRound: View {", "struct QuickLine: View {"):
    part = drawn[drawn.index(head):]; part = part[:part.index("\n}\n")]
    rule(not re.search(r"\bmark\b|QuickAppIcon|icons", part), f"no app's icon on the Lock Screen: {head[7:-8]}")
names = [l.strip()[:60] for l in (drawn + widgets).split("\n") if re.search(r"\bText\((face|row\.head|tile)\.|Label\(face\.name", l) and ".privacySensitive()" not in l]
names = [l for l in names if not l.startswith("Text(face.name).font(.system(.footnote")]      # its modifiers go on for another line
rule(not names and ".multilineTextAlignment(.leading).privacySensitive()" in drawn and re.search(r"\.privacySensitive\(\)\n\s*\.accessibilityHidden\(true\)", drawn),
     f"iOS covers every name on a locked device where the person asked it to: {names}")
rule(drawn.count(".accessibilityLabel(") == 1 and 'accessibilityLabel(covered.contains(.privacy) ? "Sill" : words)' in drawn, "and VoiceOver does not say what is covered")
# Three wide ones, all offered.
for name in ("MacWidget()", "MacAppsWidget()", "MacPlacesWidget()", "MacsWidget()", "OpenMacControl()"):
    rule(name in own["SillWidgets.swift"], f"offered: {name}")
rule(widgets.count(".supportedFamilies([.systemMedium])") == 3 and ".supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular, .accessoryInline])" in widgets, "their sizes")
rule('.favorites: "Favorites", .recent: "Used Last"' in own["Choices.swift"] and widgets.count('@Parameter(title: "Apps", default: .favorites)') == 2, "Favorites or Used Last, on both that show apps")
rule("background = hex(dark ? 0x16181C : 0xFFFFFF)" in views, "white in Light")
rule("MacIcon.symbol(" in shared["QuickWidget.swift"] and not re.search(r'"(desktopcomputer|macbook|macmini|macstudio|macpro)', "\n".join(own.values()) + shared["QuickWidget.swift"] + drawn), "a Mac is drawn by its kind")
# The larger icons.
host = code(open(os.path.join(root, "Sources", "SillHost", "StreamCoordinator.swift"), encoding="utf-8").read())
ask = host[host.index("private func sharpIconsAsked("):]; ask = ask[:ask.index("\n    }\n")]
rule("appsAndIconsSent.contains(id), !catalog.locked," in ask and "let key = routes[id]?.fingerprint, remote?.isPaired(key) == true else { return }" in ask,
     "larger icons go to a paired device alone, and not while the Mac is locked")
rule("sharpIconsSent[id] = nil" in host and "guard SharpIcons.replaces(had, with:" in code(read("StreamClient.swift")), "forgotten with the connection; the device keeps the larger")
# The button.
intent = shared["OpenMacIntent.swift"]
rule("static let isDiscoverable = false" in intent and "if let request = QuickWidget.request(word: target.id) { QuickOpenDoor.open(request) }" in intent
     and "OpenURLIntent" not in everything and "openURL" not in everything, "the button's action runs in Sill, with no link")
rule("if let request = waiting, taker?(request) == true { waiting = nil }" in intent and "waiting = taker?(request) == true ? nil : request" in intent,
     "a press no window took waits for the next window")
# Every intent of Sill's that iOS can run, in the app or the extension, asks for this device to be unlocked first; the one that
# stops the microphone alone says that it asks for nothing, and it only stops (live-activities' rules). A widget's or a
# control's form only holds its choices (its `perform` gives Never), so it is one of these only with a `perform` of its own.
forms, acting = {"WidgetConfigurationIntent", "ControlConfigurationIntent"}, {}
def body(text, at):
    depth = 0
    for i in range(at, len(text)):
        depth += {"{": 1, "}": -1}.get(text[i], 0)
        if depth == 0: return text[at:i + 1]
    return text[at:]
for path in sorted(glob.glob(os.path.join(base, "**", "*.swift"), recursive=True)):
    text = code(open(path, encoding="utf-8").read())
    for m in re.finditer(r"\b(?:struct|class|actor|enum|extension)\s+([\w.]+)\s*(?:<[^>{]*>)?\s*:([^{]*)\{", text):
        kinds = set(re.findall(r"\b\w*Intent\b", m[2]))
        its = body(text, m.end() - 1)
        if kinds - forms or (kinds and re.search(r"\bfunc\s+perform\b", its)): acting[m[1]] = its
anytime = {"StopMicrophoneIntent"}
says = {n: re.findall(r"^    static let authenticationPolicy: IntentAuthenticationPolicy = \.(\w+)$", its, re.M) for n, its in acting.items()}
bare = [n for n in acting if says[n] != ["alwaysAllowed" if n in anytime else "requiresLocalDeviceAuthentication"]]
rule({"OpenMacIntent"} | anytime <= set(acting) and not bare, f"every action asks for this device to be unlocked first, but the microphone's stop, which asks for nothing: {sorted(acting)}, not so: {bare}")
run = re.findall(r"\b(?:action|intent):\s*(\w+)\(", "\n".join(own.values()) + drawn)
rule(run == ["OpenMacIntent"], f"and the button runs that one, the widgets none: {run}")
# A tap on an app. iOS drops a Link that holds a picture in another accented mode, and the widget's own link, the Desktop, opens
# in its place (Apple's forums, 763804): 2026-12-27, on a real iPhone. Over all of iOSClient, whatever draws in the extension next.
modes = [m for path in glob.glob(os.path.join(base, "**", "*.swift"), recursive=True)
         for m in re.findall(r"widgetAccentedRenderingMode\(([^)]*)\)", code(open(path, encoding="utf-8").read()))]
rule(modes and set(modes) == {".fullColor"}, f"a tap on an app is the app's: no picture in a mode that takes its Link away: {modes}")
rule("Image(uiImage: paint.own ? image : Self.grey(image))" in drawn, "its colours are taken away here, in Tinted and Clear alone")
rule(drawn.count("Link(destination: url) { look }") == 2 and "paint.link(tile.request)" in drawn and "paint.link(face.request)" in drawn, "each part of a wide one is a Link of its own")
# What Apple reads.
group = ["group.me.saffer.sill"]
for path in ("Sill.entitlements", "SillWidgets/SillWidgets.entitlements"):
    rule(plistlib.load(open(os.path.join(base, path), "rb")) == {"com.apple.security.application-groups": group}, f"the App Group and nothing more: {path}")
rule(f'static let group = "{group[0]}"' in shared["QuickOpen.swift"], "the same group in the code")
rule(plistlib.load(open(os.path.join(base, "SillWidgets/Info.plist"), "rb")) == {"NSExtension": {"NSExtensionPointIdentifier": "com.apple.widgetkit-extension"}}, "a widget extension")
rule(plistlib.load(open(os.path.join(base, "SillWidgets/PrivacyInfo.xcprivacy"), "rb")) == {"NSPrivacyAccessedAPITypes": [], "NSPrivacyCollectedDataTypes": [], "NSPrivacyTracking": False, "NSPrivacyTrackingDomains": []},
     "its privacy manifest: nothing collected, no API that needs a reason")
versions = {k: re.findall(rf"\b{k} = ([^;]+);", project) for k in ("MARKETING_VERSION", "CURRENT_PROJECT_VERSION")}
rule(all(len(v) == 4 and len(set(v)) == 1 for v in versions.values()), f"the extension has the app's version and build: {versions}")
rule(project.count("CODE_SIGN_ENTITLEMENTS = Sill.entitlements;") == 2 and project.count("CODE_SIGN_ENTITLEMENTS = SillWidgets/SillWidgets.entitlements;") == 2, "both are signed with it")
print(f"rules: {sum(rules)} passed, {len(rules) - sum(rules)} failed")
sys.exit(0 if all(rules) else 1)
