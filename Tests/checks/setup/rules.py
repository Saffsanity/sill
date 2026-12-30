"""The first-time setup in the app's text (docs/first-run-setup-plan.md): what SetupPolicy decides is asked at the right moment and
carried out. Prints `ok` or `FAIL` per rule; exits 1 on any FAIL. usage: rules.py iOSClient"""
import os
import re
import sys

folder = sys.argv[1]
failed = passed = 0


def rule(ok, what, detail=""):
    global failed, passed
    passed, failed = passed + bool(ok), failed + (not ok)
    print(f"ok   {what}" if ok else f"FAIL {what}: {detail}")


def text(name):
    path = os.path.join(folder, name)
    return open(path, encoding="utf-8").read() if os.path.exists(path) else ""


app, content, client, screen, stream, panel, picture, corner, camera, drawing = map(text, [
    "SillApp.swift", "ContentView.swift", "StreamClient.swift", "SetupScreen.swift", "StreamScreen.swift", "HostSettingsPanel.swift",
    "SetupPicture.swift", "CameraCorner.swift", "SetupCameraPicture.swift", "CameraCornerView.swift"])
init = re.search(r"    init\(\) \{\n(.*?)\n    \}\n", app, re.S)
first = [l.strip() for l in (init.group(1) if init else "").split("\n") if l.strip() and not l.strip().startswith("//")][:1]
rule(first == ["_ = SetupMemory.shared"], "who sees it is decided before anything else of Sill's runs", "SillApp.init's first line")
memory = screen[screen.find("final class SetupMemory"):screen.find("extension DuoEnvironment")]
rule("defaults.persistentDomain(forName:)" in memory and "let before = own[SetupPolicy.key] as? Int\n" in memory and "stored: before, keys: Array(own.keys)" in memory
     and "SavedMacs.decode(own[SavedMacs.defaultsKey] as? String)" in memory, "from Sill's own stored settings, not iOS's nor the launch arguments'", "SetupMemory.init")
rule("onMac: ProcessInfo.processInfo.isiOSAppOnMac" in memory, "and not on a Mac", "SetupMemory.init")
own = """        if let off = DesktopPick.start(usedBefore: SetupPolicy.usedBefore(stored: before, launch: launch), stored: own[DesktopPick.switchKey] as? Bool) {
            defaults.set(off, forKey: DesktopPick.switchKey)
            defaults.set(true, forKey: DesktopPick.seededKey)
        }
"""
rule(own in memory and memory.find("let before =") < memory.find("defaults.set(write, forKey: SetupPolicy.key)") < memory.find(own),
     "Bring Windows to the Desktop stored off for someone who used Sill before, by that one decision and what was stored before it", "SetupMemory.init")
rule(memory.count(".set(") == 4 and memory.count("forKey: SetupPolicy.key)") == 2 and memory.count("close(") == 3,
     "it writes its own key and that one: nothing else of an existing person's changes", "SetupMemory")
seeding = client[client.find("        if !macUnproven,"):][:600]
rule("""DesktopPick.seed(seeded: d.bool(forKey: DesktopPick.seededKey),
                                          now: d.object(forKey: DesktopPick.switchKey) as? Bool ?? DesktopPick.defaultOn,
                                          macApps: state.settings.virtualDesktopApps) {""" in seeding,
     "a Mac's old setting is laid on the switch as it is, so it can only turn it off", "StreamClient")
debug = memory[memory.find("#if DEBUG"):memory.find("#endif")]
rule("argumentDomain" in debug and "writes = false" in debug and "SetupHarness.asked != nil && !harness" in debug and memory.count("argumentDomain") == 1,
     "no harness photo and no gate meets it unasked, in a Debug build alone", "SetupMemory.init's #if DEBUG")
start = client[client.find("    func startBrowsing() {"):][:200]
rule("guard !browsing, !SetupMemory.shared.holdsSearch else { return }" in start, "no search for a Mac while it holds it, so iOS does not ask", "StreamClient.startBrowsing")
rule(".onChange(of: setup.holdsSearch) { _, holds in if !holds { client.startBrowsing() } }" in content, "the search starts as it lets go", "ContentView")
rule(re.search(r"private func close\(_ kept: Int\) \{\n        guard shows else \{ return \}\n.*?\n        startSearch\(\)\n        shows = false\n", memory, re.S), "and however it ends", "SetupMemory.close")
rule("if client.connected {\n                StreamScreen(client: client)\n            } else if setup.shows {\n                SetupScreen(client: client, again: false)" in content,
     "it stands where the connect screen does", "ContentView")
rule("            setup.giveWay()\n            client.handleOpenURL($0)" in content, "a link or a file from outside goes before it, and does what it always did", "ContentView's onOpenURL")
rule("func giveWay() { close(SetupPolicy.gaveWay(asked: asked)) }" in memory and "func end() { close(SetupPolicy.version) }" in memory and content.count("setup.end()") == 1
     and "if !again, SetupPolicy.asked(at: page) { SetupMemory.shared.askedAll() }" in screen, "it is put off then, unless every question was asked", "SetupMemory.giveWay, SetupScreen.body")
rule("holdsSearch = launch.shows && SetupPolicy.holdsSearch(stored: kept)" in memory, "one put off holds no search: iOS asked as it gave way", "SetupMemory.init")
back = memory[memory.find("    private func cameBack() {"):memory.find("    /// The last page came")]
rule("SetupPolicy.opens(stored: stored," in back and "busy: clients.allObjects.contains { $0.busyForSetup })" in back and back.count("shows = true") == 1 and memory.count("shows = true") == 1
     and "UIApplication.didEnterBackgroundNotification" in memory and "UIApplication.didBecomeActiveNotification" in memory and "setup.watch(client)" in content,
     "it comes back at an opening of Sill's own, with nothing going on in any window", "SetupMemory.cameBack")
carry = text("StreamClient+Setup.swift")
busy = carry[carry.find("    var busyForSetup: Bool {"):carry.find("    /// The Macs this device is paired with")]
rule(all(w in busy for w in ["connected ||", "session != nil", "reconnect != nil", "reconnectAtReturn != nil", "remoteDial != nil", "pairingDial != nil", "pairing != .idle", "homeAsk != nil",
                             "pendingLink != nil", "filesShared != nil"]), "a session, one being made or got back, a pairing, a link and a file each count as going on", "StreamClient+Setup.busyForSetup")
rule("macs: SetupHarness.macs ?? client.macsForSetup, holdsSearch: SetupMemory.shared.holdsSearch || SetupHarness.mock" in screen and "$0.revoked != true && $0.newKey != true" in carry
     and "guard finds == .asks else { finish(done: true); return }" in screen, "a Mac this device is paired with shows as found, one that has to be paired again does not", "SetupScreen.init, StreamClient+Setup.macsForSetup")
asking = screen[screen.find("        case .search:"):screen.find("    private func finish(done: Bool)")]
rule("SetupMemory.shared.startSearch()" in asking and "if asking, askShown { finish(done: true) }" in screen and "if asking, !askShown { finish(done: true) }" in asking,
     "iOS asks over the page that says why, and its answer ends the setup", "SetupScreen.follow")

# The camera's page: the very question of Settings' group, on the Duo and on an iPhone whose island iOS reports.
rule("var offersAroundCamera: Bool { CameraCorner.offers(duo: hinge != .unknown, island: island) }" in screen
     and "private var aroundCamera: Bool { CameraCorner.offers(duo: duoEnvironment.hinge != .unknown, island: duoEnvironment.island) }" in panel
     and re.search(r"var cameraCorner: some View \{\n        if aroundCamera \{", panel), "the camera's page is offered where Settings offers Around the Camera",
     "DuoEnvironment.offersAroundCamera and HostSettingsPanel.aroundCamera ask two questions")
rule("camera: duoEnvironment.offersAroundCamera || cameraOffered || SetupHarness.camera" in screen and "icon: AppIconPicker.offered" in screen, "and the icon's where Settings offers App Icon", "SetupScreen.pages")
rule("@State private var cameraOffered = false" in screen and "initial: true) { _, offered in if offered { cameraOffered = true } }" in screen,
     "Around the Camera's page, once offered, stays while the iPhone turns", "SetupScreen.cameraOffered")

store = screen[screen.find("    private func store("):screen.find("    /// The icon changes once, here")]
for line, what in [("case .touch(let mode): defaults.set(mode.rawValue, forKey: TouchMode.defaultsKey)", "Touch Mode"),
                   ("case .keyboard(let on):\n            defaults.set(on, forKey: TextFieldKeyboard.key)", "Keyboard for Text Fields"),
                   ("case .mute(let on): client.setSoundMuted(on)", "Mute"),
                   ("defaults.set(own, forKey: SetupPolicy.desktopKey)", "the desktop picked, for the Mac,"),
                   ("if own || defaults.bool(forKey: SetupPolicy.desktopKey) { client.setStartsOnVirtualDesktop(own) }", "Start on the Virtual Desktop with it"),
                   ("case .camera(let style): defaults.set(style.rawValue, forKey: CameraCorner.key)", "Around the Camera")]:
    rule(line in store, f"{what} stored in its own place", "SetupScreen.store")
rule("            client.updateTextFocusAsk() " in store[store.find("case .keyboard(let on):"):store.find("case .mute(let on):")] and panel.count(".onChange(of: textFieldKeyboard) { _, _ in client.updateTextFocusAsk() }") == 1,
     "Keyboard for Text Fields set over a stream is told to the Mac at once, as Settings' own switch is", "SetupScreen.store")
again = store[store.find("case .desktop(let own) where again:"):store.find("        case .desktop(let own):\n")]
rule("client.changeSettings(HostSettingsChange(virtualDesktop: own))\n" in again and "if own { client.setStartsOnVirtualDesktop(true) }" in again
     and "if StreamClient.setupDesktop != nil { defaults.set(own, forKey: SetupPolicy.desktopKey) }" in again and store.count("changeSettings(") == 1,
     "from Settings the desktop picked is this Mac's own switch, at once, and no other Mac's unless the first run left an answer", "SetupScreen.store")
rule("(again ? macTakesDesktop && client.takesDesktopNow : SetupPolicy.desktopOffered)" in screen and "desktop: again ? client.settings.displayed?.virtualDesktop : defaults" in screen
     and ".disabled(!paired || unavailable)" in panel and "let unavailable = vstate?.available == false && !vdesk" in panel, "asked where Settings' own switch can be turned, on what the Mac has now", "SetupScreen.pages, init")
rule(store.count(".set(") == 5 and store.count("client.set") == 3 and "if SetupHarness.mock { return }" in store and screen.count("store(write)") == 1, "and nothing else, nor anything in the harness", "SetupScreen.store")
later = screen[screen.find("    private func notNow()"):screen.find("    private func follow(")]
rule("store(" not in later and "change(to" not in later and ".set(" not in later, "Not Now and Back store nothing", "SetupScreen.notNow, back")
rule(screen.count("setAlternateIconName(") == 1 and "if case .icon(let icon)? = run.write { change(to: icon); return }" in screen and screen.count("change(to: ") == 1,
     "the icon changes at Continue alone, once", "SetupScreen.go")
for key in ["TouchMode.defaultsKey", "TextFieldKeyboard.key", "CameraCorner.key"]:
    rule(key in panel, f"Settings reads {key} too", "HostSettingsPanel.swift")

# The camera's page: the app's own drawing of each style (Noah, 2026-12-26: "exactly what's in the app"), never one made to resemble it.
own = drawing[drawing.find("struct CameraCornerPicture: View"):drawing.find("/// Settings' Around the Camera group")]
rule(all(f"{part}(" in own and drawing.count(f"{part}(") >= 2 for part in ["BatteryOutline", "BatteryRing", "CornerAnimation", "PercentUnder", "PercentBeside"]) and "                percentText(percent)\n" in own,
     "a style in the setup is made of the very views the cover shows", "CameraCornerView.swift, CameraCornerPicture")
rule("CameraCornerPicture(style: style, place: shown.place, battery: battery, moves: moves)" in camera and "CameraCornerPreview(style: style, battery: SetupHarness.battery)" in screen
     and "halo: place.halo" in own and "beyond: place.beyond" in own and "SetupCameraPicture(camera: camera, style: run.picks.camera" in screen, "both ways, closer and in the tiles", "SetupCameraPicture.screen, SetupScreen.styles")
rule(not re.search(r"ripple[A-Z]|haloDots|dotSpacing|ray[A-Z]|batteryOut|ringWidth", picture + camera), "and none is drawn by the setup itself", "SetupPicture.swift, SetupCameraPicture.swift")

# The pictures show the device in the hand, and nothing is cut off at the bottom.
rule("pad: pad, hand: hand(size))" in screen and all(f"{s}" in screen for s in ["return .welcome(device)", "muted, on: device)", "ownDesktop, on: device)", "return .find(device)", "let scene = scene(l.device)"]),
     "each picture with a device draws this one, as it is held", "SetupScreen.scene")
rule("for part in face.parts {" in picture and "for p in face.glass.map(mine)" in picture and "                cut(all, to: mine(face.body.glassPath), shows)\n            }\n            crease(face)" in picture
     and "ForEach(Array(shown.device.face.body.parts.enumerated())" in camera and ".clipShape(Drawn(path: Path(shown.device.face.body.glassPath)))" in camera,
     "every iPhone Duo in the pictures is the one shared body, its screen cut to its own corners", "SetupPicture.device, SetupCameraPicture.phone")
column = screen[screen.find("    private func column(_ l: SetupLayout)"):screen.find("    /// The words as large as the page")]
rule(-1 < column.find("ScrollView(.vertical)") < column.find("            foot(l)\n") and column.count("foot(l)") == 1, "the words scroll, the buttons stay under them", "SetupScreen.column")

fitted = screen[screen.find("    @ViewBuilder private func fitted("):screen.find("    private func words(_ l: SetupLayout, _ fit")]
rule("if typeSize > .large {\n            ViewThatFits(in: .vertical) { words(l, .full); words(l, .snug) }\n" in fitted and "ViewThatFits(in: .vertical) { words(l, .full); words(l, .snug); words(l, .brief); words(l, .least) }" in fitted
     and "fitted(l)" in column and "words(l" not in column, "no page scrolls at the ordinary text size: the first form that fits", "SetupScreen.fitted")
words = screen[screen.find("    private func words(_ l: SetupLayout, _ fit"):screen.find("    @ViewBuilder private func choices(")]
rule(words.rstrip().endswith("        .fixedSize(horizontal: false, vertical: true)\n    }"), "with the largest text a page scrolls: its words are never pressed into the room, one over the other", "SetupScreen.words")
rule("Balanced(least: Balanced.widest(title, size: titleSize * min(titleScale, 1.8)))" in screen and "var low = min(width, max(width / 2, least)), high = width" in screen,
     "a title is balanced between its words, never inside one", "SetupScreen.Balanced")
badge = screen[screen.find("    private func badgeFace("):screen.find("    // MARK: The icons and the styles")]
rule("recommended ? Color(hex: look.light ? 0x1A6638 : 0x84DDA3) : Color(hex: look.light ? 0x8A4B00 : 0xFFC46B)" in badge and "Capsule().strokeBorder(ink.opacity(0.62), lineWidth: 1)" in badge
     and "recommended ? Color(hex: 0x50DC82, opacity: 0.15) : Color(hex: 0xFFB450, opacity: 0.15)" in badge and "Palette" not in badge,
     "Recommended is green in Experimental's form, as beside Touch Mode in Settings", "SetupScreen.badgeFace")
rule(".padding(.horizontal, -l.spills)" in column, "what scrolls shows as far as the picture reaches", "SetupScreen.column")
mac = screen[screen.find("    private func macRow("):screen.find("    // MARK: The line under the choices")]
rule("let under = typeSize.isAccessibilitySize" in mac and "under ? AnyLayout(VStackLayout" in mac, "and Find your Mac's button goes under its words", "SetupScreen.macRow")
parts = screen[screen.find("private struct PageParts: Layout {"):]
rule("ProposedViewSize(width: width, height: max(0, room - wordsFrom))" in parts and parts.count("words(width)") == 1 and "proposal: words(bounds.width))" in parts, "asked in the room it has", "SetupScreen.PageParts")

# Battery: what moves comes to an end.
rule(not re.search(r"repeatForever|\.infinity\b(?!\))|TimelineView|CADisplayLink|Timer\b", picture + camera), "no picture and no light moves for ever", "SetupPicture.swift")
rule("moves: moves && !SetupHarness.still, turn: turn)" in screen and "private var moves: Bool { !reduceMotion && !lowPower }" in screen,
     "nothing moves under Reduce Motion or in Low Power Mode", "SetupScreen.moves")
rule("static func dismantleUIView(_ view: SetupPictureView, coordinator: ()) { view.clear() }" in picture, "a picture that goes takes its layers along", "SetupPicture")

# From Settings, over the stream.
rule("tourButton(SetupCopy.settingsTitle, hint: SetupCopy.settingsHint(device: device), action: setUpAgain)" in panel
     and -1 < panel.find("action: whatsNew)") < panel.find("action: setUpAgain)") < panel.find("whatsNewHint, action: whatsNew)") + 400
     and "            one(.whatsNew)\n            if !Self.onAMac {\n                RowDivider()\n                one(.setUpAgain)\n" in panel, "Set Up Sill Again under What's New, in the tour's group", "HostSettingsPanel.tour")
rule(stream.count(".allowsHitTesting(!overlayShown && tour == nil && !settingsOpen && !setupAgain)") == 2 and "client.inputPaused = on || tourCard != nil" in stream
     and "client.inputPaused = card != nil || setupAgain" in stream and "if tour != nil || setupAgain { takers.insert(.tour) }" in stream, "nothing it takes reaches the Mac", "StreamScreen")
rule("SetupScreen(client: client, again: true, bottomInset: bottomInset)" in stream and "showSetup(false)\n        openSettings(at: .tour)" in stream, "and it ends back in Settings", "StreamScreen.setupOver")
rule("                setupLayer(bottomInset: insets.bottom)\n" in stream and "bottom: max(e.bottom, bottomInset), trailing: e.trailing)" in screen and "        self.bottomInset = bottomInset\n" in screen,
     "its buttons stand as high as in the first run: it is told the home bar's room, which the stream screen does not report", "StreamScreen.setupLayer, SetupScreen.body")
print(f"setup rules: {passed} of {passed + failed} hold")
sys.exit(1 if failed else 0)
