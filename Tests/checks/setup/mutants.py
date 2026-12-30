"""Mutants of the first-time setup. RULES change one file of iOSClient/ as text, and rules.py must refuse it; CODE changes a rule, a
word or a place, is compiled with the check as one module (../module.py) and must make it fail.
usage: mutants.py [rules]   with `rules`, the text ones alone (seconds, nothing compiled)"""
import contextlib, io, os, re, subprocess, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, ".."))
import module
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
APP = os.path.join(ROOT, "iOSClient")
S, W, H, U = "SetupScreen.swift", "StreamScreen.swift", "HostSettingsPanel.swift", "StreamClient+Setup.swift"
RULES = [
    ("decided after the camera's switch is reset", "SillApp.swift", "        _ = SetupMemory.shared\n", "        StreamClient.resetShareCameraAtLaunch()\n        _ = SetupMemory.shared\n"),
    ("every default counts, iOS's and the arguments'", S, "defaults.persistentDomain(forName:)", "{ _ in defaults.dictionaryRepresentation() }"),
    ("shown on a Mac", S, "onMac: ProcessInfo.processInfo.isiOSAppOnMac", "onMac: false"),
    ("Bring Windows to the Desktop on for everybody again", S, "            defaults.set(off, forKey: DesktopPick.switchKey)\n", "            _ = off\n"),
    ("a Mac may set it after all", S, "            defaults.set(true, forKey: DesktopPick.seededKey)\n", ""),
    ("told from what this launch wrote", S, "usedBefore(stored: before, launch: launch)", "usedBefore(stored: defaults.object(forKey: SetupPolicy.key) as? Int, launch: launch)"),
    ("a value kept is not looked at", S, "stored: own[DesktopPick.switchKey] as? Bool)", "stored: nil)"),
    ("a Mac's old setting turns it on", "StreamClient.swift", "now: d.object(forKey: DesktopPick.switchKey) as? Bool ?? DesktopPick.defaultOn,", "now: true,"),
    ("a setting of an existing person's written", S, "        shows = launch.shows\n", "        shows = launch.shows\n        defaults.set(\"direct\", forKey: TouchMode.defaultsKey)\n"),
    ("over every harness photo", S, "SetupHarness.asked != nil && !harness", "true"),
    ("iOS asks at the launch as before", "StreamClient.swift", "guard !browsing, !SetupMemory.shared.holdsSearch else", "guard !browsing else"),
    ("the search never starts", "ContentView.swift", "if !holds { client.startBrowsing() }", "if holds { client.startBrowsing() }"),
    ("Not Now on Welcome leaves it held", S, "        startSearch()\n        shows = false\n", "        shows = false\n"),
    ("over a stream", "ContentView.swift", "            if client.connected {\n                StreamScreen(client: client)\n            } else if setup.shows {", "            if setup.shows {"),
    ("a link waits behind it", "ContentView.swift", "            setup.giveWay()\n            client.handleOpenURL($0)", "            client.handleOpenURL($0)"),
    ("a pairing code ends it for good", "ContentView.swift", "            setup.giveWay()\n", "            setup.end()\n"),
    ("put off by everybody who finishes", S, "func end() { close(SetupPolicy.version) }", "func end() { giveWay() }"),
    ("put off though every question was asked", S, "if !again, SetupPolicy.asked(at: page) { SetupMemory.shared.askedAll() }", "_ = page"),
    ("the search held again at the next opening", S, "launch.shows && SetupPolicy.holdsSearch(stored: kept)", "launch.shows"),
    ("over a session in another window", S, "busy: clients.allObjects.contains { $0.busyForSetup })", "busy: false)"),
    ("no window counts", "ContentView.swift", "            setup.watch(client)\n", ""),
    ("over a connection being got back", U, "|| reconnect != nil", ""),
    ("over a pairing", U, "        return pairing != .idle || homeAsk", "        return homeAsk"),
    ("over a link that waits", U, " || pendingLink != nil", ""),
    ("a Mac that removed this device is found", U, "$0.revoked != true && ", ""),
    ("the Mac known is looked for", S, "macs: SetupHarness.macs ?? client.macsForSetup", "macs: SetupHarness.macs ?? []"),
    ("a wait for a question that never comes", S, "            guard finds == .asks else { finish(done: true); return }\n", ""),
    ("from Settings the Mac waits for the next connection", S, "            client.changeSettings(HostSettingsChange(virtualDesktop: own))\n", ""),
    ("from Settings every other Mac is asked too", S, "            if StreamClient.setupDesktop != nil { defaults", "            do { defaults"),
    ("from Settings a Mac that cannot is asked", S, "(again ? macTakesDesktop && client.takesDesktopNow : SetupPolicy.desktopOffered)", "SetupPolicy.desktopOffered"),
    ("from Settings on the first card, whatever the Mac has", S, "again ? client.settings.displayed?.virtualDesktop : defaults.object", "defaults.object"),
    ("iOS asks after the page has gone", S, "            SetupMemory.shared.startSearch()\n            Task", "            Task"),
    ("the camera's page left as the iPhone turns", S, "offersAroundCamera || cameraOffered || ", "offersAroundCamera || "),
    ("the camera's page never kept", S, "if offered { cameraOffered = true }", "if offered { cameraOffered = false }"),
    ("the camera's page on every iPhone", S, "var offersAroundCamera: Bool { CameraCorner.offers(duo: hinge != .unknown, island: island) }", "var offersAroundCamera: Bool { true }"),
    ("no page for an island", S, "island: island) }", "island: nil) }"),
    ("the halo round an island as the Duo's", "CameraCornerView.swift", "                                              beyond: place.beyond, animates: moves))", "                                              animates: moves))"),
    ("Recommended filled blue again", S, "Capsule().fill(recommended ? Color(hex: 0x50DC82, opacity: 0.15)", "Capsule().fill(recommended ? Palette.accent"),
    ("the icon's page where iOS cannot change it", S, "icon: AppIconPicker.offered", "icon: true"),
    ("Touch Mode in another place", S, "forKey: TouchMode.defaultsKey)\n        case .keyboard", "forKey: \"Sill.touch\")\n        case .keyboard"),
    ("the Mac not told of the keyboard's switch", S, "            client.updateTextFocusAsk()     // run again", "            // run again"),
    ("the desktop picked not kept", S, "            defaults.set(own, forKey: SetupPolicy.desktopKey)\n", ""),
    ("the Mac's main screen first all the same", S, "            if own || defaults.bool(forKey: SetupPolicy.desktopKey) { client.setStartsOnVirtualDesktop(own) }\n", ""),
    ("Mute behind the client's back", S, "client.setSoundMuted(on)", "defaults.set(on, forKey: StreamClient.soundMutedKey)"),
    ("the harness stores", S, "        if SetupHarness.mock { return }\n", ""),
    ("Not Now stores", S, "        follow(run.declined(in: pages))", "        if let write = run.write { store(write) }\n        follow(run.declined(in: pages))"),
    ("the icon changes at a tap", S, "        iconFailed = false\n        turn += 1\n", "        iconFailed = false\n        change(to: run.picks.icon)\n        turn += 1\n"),
    ("a style drawn anew for the setup", "CameraCornerView.swift", "                percentText(percent)\n", ""),
    ("the setup's battery its own ring", "SetupCameraPicture.swift", "            CameraCornerPicture(style: style, place: shown.place, battery: battery, moves: moves)\n", "            Circle().stroke(Color(hex: 0x30D158, opacity: 1), lineWidth: 4)\n"),
    ("the tiles an illustration", S, "CameraCornerPreview(style: style, battery: SetupHarness.battery)", "Circle().stroke(.white)"),
    ("the pictures' Duo another than the camera page's", "SetupPicture.swift", "for part in face.parts {", "for part in [DeviceBody.Part]() {"),
    ("the camera page's Duo its own", "SetupCameraPicture.swift", "ForEach(Array(shown.device.face.body.parts.enumerated())", "ForEach(Array([DeviceBody.Part]().enumerated())"),
    ("the picture past the Duo's round corners", "SetupPicture.swift", "cut(all, to: mine(face.body.glassPath), shows)\n            }", "shows()\n            }"),
    ("an iPhone in every hand", S, "case .find: return .find(device)", "case .find: return .find(.iPhone(.island, .upright))"),
    ("an iPad always upright", S, "pad: pad, hand: hand(size))", "pad: pad)"),
    ("the buttons scroll with the words", S, "            foot(l)\n        }\n    }\n\n    /// The words as large", "        }\n    }\n\n    /// The words as large"),
    ("one form alone, which scrolls", S, "fitted(l)\n                        if l.picture == nil", "words(l, .full)\n                        if l.picture == nil"),
    ("larger words pressed into the room", S, "        .fixedSize(horizontal: false, vertical: true)\n    }\n\n    @ViewBuilder private func choices(", "    }\n\n    @ViewBuilder private func choices("),
    ("the mask as narrow as the words", S, "-l.spills", "-60"),
    ("a title broken inside a word", S, "min(width, max(width / 2, least))", "width / 2"),
    ("Send Link beside the largest words", S, "let under = typeSize.isAccessibilitySize", "let under = false"),
    ("the words asked without their room", S, "ProposedViewSize(width: width, height: max(0, room - wordsFrom))", "ProposedViewSize(width: width, height: nil)"),
    ("a picture without end", "SetupPicture.swift", "Float(max(1, times))", ".infinity"),
    ("moving under Reduce Motion", S, "{ !reduceMotion && !lowPower }", "{ !lowPower }"),
    ("the row left out of Settings", H, "                one(.setUpAgain)\n", ""),
    ("the stream takes its touches", W, " && !settingsOpen && !setupAgain)", " && !settingsOpen)"),
    ("keys go to the Mac under it", W, "client.inputPaused = on || tourCard != nil", "client.inputPaused = tourCard != nil"),
    ("its buttons ten points lower over the stream", W, "setupLayer(bottomInset: insets.bottom)", "setupLayer(bottomInset: 0)"),
    ("what it is told of the home bar unused", S, "bottom: max(e.bottom, bottomInset), trailing", "bottom: e.bottom, trailing"),
    ("it ends on the stream", W, "        showSetup(false)\n        openSettings(at: .tour)", "        showSetup(false)"),
]
P, C, L, D, B = "iOSClient/SetupPolicy.swift", "iOSClient/SetupCopy.swift", "iOSClient/SetupLayout.swift", "iOSClient/SetupDevice.swift", "iOSClient/DeviceBody.swift"
CODE = [
    # Who sees it.
    ("everybody is new", P, "keys.contains { $0.hasPrefix(prefix) } ?", "false ?"),
    ("nobody is", P, "keys.contains { $0.hasPrefix(prefix) } ?", "true ?"),
    ("iOS's keys count", P, "$0.hasPrefix(prefix)", "!$0.isEmpty"),
    ("a saved Mac does not", P, "        if savedMac { return Launch(shows: false, write: version) }\n", ""),
    ("left by quitting, gone for good", P, "if stored != nil { return Launch(shows: true, write: nil) }", "if stored != nil { return Launch(shows: false, write: version) }"),
    ("owed is not kept", P, "Launch(shows: true, write: owed)", "Launch(shows: true, write: nil)"),
    ("passed is not kept", P, "? Launch(shows: false, write: version) :", "? Launch(shows: false, write: nil) :"),
    ("shown again when done", P, "if let stored, stored > owed {", "if let stored, stored > version {"),
    ("shown on a Mac", P, "        if onMac { return Launch(shows: false, write: nil) }\n", ""),
    # Bring Windows to the Desktop's start.
    ("everybody used Sill before", P, "{ stored == nil && launch.write == version }", "{ true }"),
    ("nobody used it before", P, "{ stored == nil && launch.write == version }", "{ false }"),
    ("a new person used it before", P, "{ stored == nil && launch.write == version }", "{ stored == nil }"),
    ("someone owed the setup with a Mac used it before", P, "{ stored == nil && launch.write == version }", "{ launch.write == version }"),
    # Put off.
    ("put off and gone", P, "        if stored == later { return Launch(shows: true, write: nil) }\n", ""),
    ("a code first counts as done", P, "{ asked ? version : later }", "{ version }"),
    ("put off after the last page too", P, "{ asked ? version : later }", "{ later }"),
    ("asked by the first page", P, "{ page == .find }", "{ page != .welcome }"),
    ("put off holds the search", P, "{ stored != later }", "{ true }"),
    ("nobody's search held", P, "{ stored != later }", "{ false }"),
    ("over whatever goes on", P, "guard stored == later, !busy, let away", "guard stored == later, let away"),
    ("whoever comes back sees it", P, "guard stored == later, !busy, let away", "guard !busy, let away"),
    ("a glance at another app is an opening", P, "return away >= awayLeast", "return true"),
    ("an opening after a minute is none", P, "return away >= awayLeast", "return away > awayLeast"),
    ("a Mac that is known is looked for", P, "macs.isEmpty ? (holdsSearch ? .asks : .looks) : .known(macs)", "holdsSearch ? .asks : .looks"),
    ("iOS asks twice", P, "(holdsSearch ? .asks : .looks)", ".asks"),
    ("Settings' run turns what it passes", P, "again && picks.ownDesktop == kept.ownDesktop ? nil : ", ""),
    ("the first run's Continue keeps no desktop it began on", P, "again && picks.ownDesktop == kept.ownDesktop ? nil", "picks.ownDesktop == kept.ownDesktop ? nil"),
    ("the desktops asked of a Mac without them", P, "guard let on, paired else { return false }", "guard paired else { return false }\n        let on = on ?? false"),
    ("asked of an unpaired session", P, "guard let on, paired else", "guard let on else"),
    ("asked where the Mac cannot make one", P, "return on || available != false", "return true"),
    ("not where it is on and cannot be made again", P, "return on || available != false", "return available != false"),
    ("not where the Mac says nothing of it", P, "return on || available != false", "return on || available == true"),
    ("another key", P, 'static let key = "Sill.setup"', 'static let key = "setup.done"'),
    # The pages.
    ("Welcome in a run from Settings", P, "case .welcome, .find: return !again", "case .welcome: return true\n            case .find: return !again"),
    ("Find your Mac in a run from Settings", P, "case .welcome, .find: return !again", "case .find: return true\n            case .welcome: return !again"),
    ("the camera's page everywhere", P, "case .camera: return camera", "case .camera: return true"),
    ("the icon's page everywhere", P, "case .icon: return icon", "case .icon: return true"),
    ("another order", P, "case welcome, touch, keyboard, sound, desktop, icon, camera, find", "case welcome, keyboard, touch, sound, desktop, icon, camera, find"),
    ("the Desktop page last of the choices", P, "sound, desktop, icon, camera, find", "sound, icon, camera, desktop, find"),
    ("the Desktop page hidden", P, "static let desktopOffered = true", "static let desktopOffered = false"),
    ("no Desktop page in a run from Settings", P, "case .desktop: return desktop\n", "case .desktop: return desktop && !again\n"),
    ("the Mac's screens at the start", P, "ownDesktop = desktop ?? true", "ownDesktop = desktop ?? false"),
    ("Continue keeps no desktop", P, "? nil : .desktop(own: picks.ownDesktop)", "? nil : nil"),
    ("one Mac found, said as several", C, 'macs.count == 1 ? String(localized: "Sill found', 'macs.count == 0 ? String(localized: "Sill found'),
    ("the one to tap is it, of three", C, 'macs.count == 1 ? String(localized: "Tap it', 'true ? String(localized: "Tap it'),
    ("two more are three", C, "macs.count - 1) more", "macs.count) more"),
    ("the Mac takes it later, from Settings", C, 'again ? String(localized: "Your Mac changes', 'false ? String(localized: "Your Mac changes'),
    ("first though it connected before", C, 'knows ? String(', 'false ? String('),
    ("it shows first where it does not", C, "note: first ?", "note: true ?"),
    ("the desktop the wrong way round", P, ".desktop(own: picks.ownDesktop)", ".desktop(own: !picks.ownDesktop)"),
    ("Not Now keeps the desktop picked", P, "        case .desktop: ownDesktop = other.ownDesktop\n", "        case .desktop: break\n"),
    ("a page that went is the first again", P, "return all[..<at].last { pages.contains($0) } ?? pages.first ?? page", "return pages.first ?? page"),
    ("a page that stays moves", P, "        if pages.contains(page) { return page }\n", ""),
    # Where each starts.
    ("a new person starts in Trackpad", P, "var touch = TouchMode.direct", "var touch = TouchMode.trackpad"),
    ("Native Touch chosen shows as Direct Touch", P, "touch.flatMap(TouchMode.init(rawValue:)) ?? TouchMode.stored(touch, mac: mac)", "TouchMode.stored(touch, mac: mac)"),
    ("nothing chosen is always Direct Touch", P, "?? TouchMode.stored(touch, mac: mac)", "?? .direct"),
    ("the keyboard's switch not read", P, "        keyboardByItself = keyboard == nil && !again || TextFieldKeyboard.on(stored: keyboard)\n", ""),
    ("When I Ask selected at the start", P, "keyboardByItself = keyboard == nil && !again || TextFieldKeyboard.on(stored: keyboard)", "keyboardByItself = TextFieldKeyboard.on(stored: keyboard)"),
    ("Settings' run starts on By Itself too", P, "keyboard == nil && !again ||", "keyboard == nil ||"),
    ("a confirmed When I Ask forgotten", P, "keyboard == nil && !again ||", "!again ||"),
    ("Mute not read", P, "        self.muted = muted\n", ""),
    ("the icon not read", P, "        icon = AppIconChoice.current(alternateIconName: iconName)\n", ""),
    ("the camera's page opens on None", P, "self.camera = CameraCorner.stored(camera)", "self.camera = camera == nil ? .none : CameraCorner.stored(camera)"),
    ("Continue keeps no style nobody touched", P, "case .camera: return .camera(picks.camera)", "case .camera: return picks.camera == kept.camera ? nil : .camera(picks.camera)"),
    ("the style not read", P, "        self.camera = CameraCorner.stored(camera)\n", ""),
    # The buttons.
    ("Continue stores nothing on the touch page", P, "case .welcome, .find: return nil\n        case .touch: return .touch(picks.touch)", "case .welcome, .find, .touch: return nil"),
    ("Continue stores the keyboard's the wrong way", P, "return .keyboard(picks.keyboardByItself)", "return .keyboard(!picks.keyboardByItself)"),
    ("Continue mutes what plays", P, "return .mute(picks.muted)", "return .mute(!picks.muted)"),
    ("Continue does not keep", P, "        kept.take(page, from: picks)\n", ""),
    ("Not Now keeps the pick", P, "        picks.take(page, from: kept)\n", ""),
    ("Not Now takes them all back", P, "        picks.take(page, from: kept)\n", "        picks = kept\n"),
    ("Continue keeps them all", P, "        kept.take(page, from: picks)\n", "        kept = picks\n"),
    ("Not Now on Welcome goes on", P, "        if page == .welcome { return .over(done: false) }\n", ""),
    ("no search at the end", P, "        if page == .find { return .search }\n", ""),
    ("Not Now at the end is done", P, "after(in: pages) ?? .over(done: false)", "after(in: pages) ?? .over(done: true)"),
    ("Done is not done", P, "after(in: pages) ?? .over(done: true)", "after(in: pages) ?? .over(done: false)"),
    ("Back two pages", P, "return pages[at - 1]", "return pages[max(0, at - 2)]"),
    ("Back on the first", P, "at > 0 else { return nil }", "at >= 0 else { return nil }\n        if at == 0 { return page }"),
    ("a page left out", P, "return .page(pages[at + 1])", "return .page(pages[min(at + 2, pages.count - 1)])"),
    # The words.
    ("Recommended on Native Touch", C, 'Where your Mac offers it."), badge: .experimental', 'Where your Mac offers it."), badge: .recommended'),
    ("no word of where it is offered", C, 'nativeTouch + sentenceGap + String(localized: "Where your Mac offers it.")', "nativeTouch"),
    ("Native Touch's sentence not as Noah wrote it", C, "Apple’s limited touchscreen APIs", "Apple’s touchscreen APIs"),
    ("Native Touch first", C, "[.direct, .native, .trackpad]", "[.native, .direct, .trackpad]"),
    ("this iPhone on an iPad", C, "You hear what you stream on this \\(device).", "You hear what you stream on this iPhone."),
    ("iOS asks on an iPad", C, 'device == "iPad" ? "iPadOS" : "iOS"', '"iOS"'),
    ("Continue on the last page from Settings", C, 'return again && last ? String(localized: "Done") : String(localized: "Continue")', 'return String(localized: "Continue")'),
    ("Done on every page from Settings", C, "return again && last ?", "return again ?"),
    ("Mute turned round", C, "        muted\n            ? Choice", "        !muted\n            ? Choice"),
    ("no author", C, 'icon.credit.map { " · \\($0)" }', 'icon.credit.map { _ in "" }'),
    ("the desktop by its other name", C, '"A Virtual Desktop"', '"A Virtual Display"'),
    ("the Mac's screens without Just", C, "Just Your Mac’s Screens", "Your Mac’s Screens"),
    ("the original changes too", C, "icon == .standard ?", "false ?"),
    ("the badge not spoken", C, "[name, badge?.title].compactMap { $0 }", "[name]"),
    ("the battery moves", C, "It never moves.", "It moves."),
    ("the picture not said", C, "switch picks.touch {\n            case .direct: return", "switch TouchMode.native {\n            case .direct: return"),
    # The places.
    ("the open Duo's picture over its fold", L, "width: middle - 26 - left", "width: middle - left"),
    ("the open Duo's words over its fold", L, "column = CGRect(x: middle + 30,", "column = CGRect(x: middle + 10,"),
    ("the laptop pose's words over its fold", L, "y: middle + 28, width: w - 2 * left", "y: middle + 8, width: w - 2 * left"),
    ("the laptop pose's picture over its fold", L, "height: middle - 24 - y - 56", "height: middle - y - 56"),
    ("the fold taken for the middle of the screen's height", L, "fold.map(\\.midX) ?? w / 2", "fold.map(\\.midY) ?? w / 2"),
    ("the marks under the camera", L, "width: w - 28 - column84, height", "width: w - 28, height"),
    ("the picture under the camera", L, "pictureTrailing = atLeading ? 0 : 74", "pictureTrailing = 0"),
    ("the words under the camera", L, "wordsFrom = max(0, Self.pillEnd + 6 - column.minY)", "wordsFrom = 0"),
    ("the camera at one side alone", L, "let atLeading = cover && safe.leading > safe.trailing", "let atLeading = false"),
    ("the closed Duo as any phone", L, "case .closedUpright: kind = .cover", "case .closedUpright: kind = .phone"),
    ("an iPhone on its side upright", L, "h < Self.low ? .side : .book", ".book"),
    ("an iPad as a phone", L, "w < Self.narrow ? .phone : .tall", ".phone"),
    ("under the status bar", L, "let y = max(cover ? 20 : 12, safe.top)", "let y: CGFloat = cover ? 20 : 12"),
    ("under an iPhone's island on its side", L, "right = max(60, safe.trailing + 8)", "right: CGFloat = 40"),
    ("Not Now under the button on a short screen", L, "beside = short || kind == .tall || kind == .side", "beside = kind == .tall || kind == .side"),
    ("a picture however small", L, "return left >= leastPicture ? left : 0", "return max(0, left)"),
    ("the words' room taken twice", L, "        let left = room - words\n", "        let left = room - 2 * words\n"),
    ("six icons on a narrow page", L, " && column.width >= 320 ? 6 : 4", " ? 6 : 4"),
    ("four on a wide low one", L, "? 6 : 4 }", "? 4 : 4 }"),
    ("sentences on a low screen", L, "var sentences: Bool { kind != .side }", "var sentences: Bool { true }"),
    ("the picture keeps its half over longer words", L, "        let y = max(0, room - words), picture = y - splitGap / 2\n", "        let y = split, picture = split - splitGap\n"),
    ("short words at the foot", L, "if words <= room - split { return (max(0, split - splitGap), split + (room - split - words) / 2) }", ""),
    ("the laptop pose's words over its fold when longer", L, "if pose == .laptop {", "if false {"),
    ("the Duo open upright halved for good", L, "if pose == .laptop {", "if true {"),
    ("the buttons lower than the mockup's over the home bar", L, "max(14, safe.bottom - 4)", "max(14, safe.bottom - 14)"),
    ("the names alone and nothing said of the picked one", L, "var note: Bool { self != .least }", "var note: Bool { sentences }"),
    ("larger text loses its sentences", L, "static let scrolls: [Fit] = [.full, .snug]", "static let scrolls: [Fit] = [.full, .snug, .brief]"),
    ("the sentence lost with the cards'", C, 'whole ? sentence + sentenceGap + note : note', "note"),
    ("the lower button past the bottom", L, "stacked ? buttonHeight + 44 : buttonHeight", "buttonHeight"),
    ("a picture smaller than a thumb", L, "leastPicture: CGFloat = 64", "leastPicture: CGFloat = 40"),
    # The device in the hand.
    ("an iPad is an iPhone", D, "if isPad { return .iPad(pad(hand), hand.hold) }", ""),
    ("an iPad's window says how it is held", D, ".iPad(pad(hand), hand.hold)", ".iPad(pad(hand), size.width > size.height ? .topLeft : .upright)"),
    ("the closed Duo drawn open", D, "case .closedUpright: return .cover", "case .closedUpright: return .openUpright"),
    ("the laptop drawn flat", D, "case .laptop: return .laptop\n", "case .laptop: return .openUpright\n"),
    ("a notch for an island", D, "islandFrom: CGFloat = 55", "islandFrom: CGFloat = 65"),
    ("an island for a notch", D, "islandFrom: CGFloat = 55", "islandFrom: CGFloat = 45"),
    ("on its side its camera not looked for", D, "sideways ? max(safe.leading, safe.trailing) : safe.top", "safe.top"),
    ("a button over the next", D, "Span(x: a + CGFloat($0) * (w + gap), width: w)", "Span(x: a + CGFloat($0) * w, width: w)"),
    ("the device over the Mac", D, "wide > 1.2 ? 176 :", "wide > 1.2 ? 230 :"),
    ("off Welcome's edge", D, "x: 352 - (s.width", "x: 380 - (s.width"),
    ("every desktop as wide as a Mac's", D, "return a > 1.4 ? CGSize(width: 112, height: 112 / a) :", "return a > 1.4 ? CGSize(width: 112, height: 63) :"),
    ("the laptop's trackpad where a flat one is", D, "let at = device.face.seen(CGPoint(x: pad.midX, y: pad.midY))", "let at = CGPoint(x: pad.midX, y: pad.midY)"),
    # The iPhone Duo's own shape.
    ("the closed Duo's corners all round", B, "shell: Corners(topLeft: 2, topRight: 73, bottomRight: 73, bottomLeft: 2)", "shell: Corners(topLeft: 73, topRight: 73, bottomRight: 73, bottomLeft: 73)"),
    ("its screen's corners all round", B, "glass: Corners(topLeft: 8, topRight: 59, bottomRight: 59, bottomLeft: 8)", "glass: Corners(topLeft: 59, topRight: 59, bottomRight: 59, bottomLeft: 59)"),
    ("round where the hinge is", B, "shell: Corners(topLeft: 2, topRight: 73, bottomRight: 73, bottomLeft: 2)", "shell: Corners(topLeft: 73, topRight: 2, bottomRight: 2, bottomLeft: 73)"),
    ("no spine", B, "spine: CGRect(x: -25, y: -9, width: 11, height: 696)", "spine: nil"),
    ("the corners not turned with it", B, "shell: turn(shell),", "shell: shell,"),
    ("the camera not turned with it", B, "lens: lens.map { turn($0) }", "lens: lens"),
    ("the open Duo's corners square", B, "shell: all(69)", "shell: all(4)"),
    ("on its side the hinge at the top", D, "Face(body: .closed(hinge: .bottom)", "Face(body: .closed(hinge: .top)"),
    ("its other side drawn as the first", D, "safe.trailing > safe.leading ? .coverSideHingeUp : .coverSide", "false ? .coverSideHingeUp : .coverSide"),
    ("the book drawn flat", D, "case .book: return .book", "case .book: return .open"),
    ("the book's halves turned away", D, "1 / (1 - abs(x - fold) * sin(leafTurn) / leafFrom)", "1 / (1 + abs(x - fold) * sin(leafTurn) / leafFrom)"),
    ("an iPad with the Duo's body", D, "Self.pad(.iPad(pad).held(hold)", "Self.pad(.open(sideways: hold != .upright)"),
    ("every iPad a mini", D, "abs($0.short - short) + abs($0.long - long) < abs($1.short", "abs($0.short - short) + abs($0.long - long) > abs($1.short"),
    ("the iPad Pro of 2017 without its Home button", D, 'if generation(hand.model, "iPad") == 7 { return .home }', ""),
    ("one notch for all", D, "<= lastWideNotch ? .wideNotch : .notch", "<= lastWideNotch ? .notch : .notch"),
    ("the wide notch on an iPhone 13", D, "lastWideNotch = 13", "lastWideNotch = 14"),
    ("its top always at the left", D, "hand.hold == .topRight ? .topRight : .topLeft", ".topLeft"),
    ("an iPhone with rounder corners", B, "CGSize(width: 402, height: 874), corner: 62", "CGSize(width: 402, height: 874), corner: 73"),
    ("an iPad mini with half its front", B, "corner: 21.5, side: 60", "corner: 21.5, side: 28"),
    ("an iPhone SE without its forehead and chin", B, "side: 28, cap: 111", "side: 28, cap: 75"),
    ("no island", B, "body.island = CGRect(", "_ = CGRect("),
    ("no notch", B, "body.notch = notch(", "_ = notch("),
    ("no Home button", B, "body.home = CGRect(x: 154.5", "_ = CGRect(x: 154.5"),
    ("an iPad's Home button not drawn", B, "[(Part.Kind.home, home), (.slot, slot)", "[(.slot, slot)"),
    ("the Home button in the screen", B, "CGRect(x: 154.5, y: 689", "CGRect(x: 154.5, y: 600"),
    ("the island not turned with it", B, "island: island.map { turn($0) }", "island: island"),
    ("the notch not turned with it", B, "return notch.copy(using: &t) ?? notch", "_ = t; t = .identity; return notch"),
    ("the Home button not turned with it", B, "home: home.map { turn($0) }", "home: home"),
    ("held the other way its top at the left", B, "case .topRight: return turnedLeft.turnedLeft.turnedLeft", "case .topRight: return turnedLeft"),
    ("an iPhone's buttons on the other sides", B, "left.map { CGRect(x: shell.minX - 3", "left.map { CGRect(x: shell.maxX - 3"),
    ("the mini's volume beside the screen", B, "outer: 81, top: [(22, 65), (98, 65), (611, 111)]", "outer: 81, right: [(22, 65), (98, 65)], top: [(611, 111)]"),
    ("the same windows on every iPad", D, "Int((first - from) / step)", "3"),
    # Around the camera.
    ("a large iPad's picture cut at its sides", L, "{ 60 + pictureOver }", "{ 60 }"),
    ("upright the style ends at iOS's pill", D, "freeTo: device == .cover ? face.picture.maxY : nil", "freeTo: nil"),
    ("on its side past the bar", D, "bottom: device == .coverSide ? face.picture.minY : nil", "bottom: nil"),
    ("a Duo on every iPhone", D, "case .iPhone(.island, _): return island", "case .iPhone(.island, _): return duo"),
    ("the island's band over the picture", D, "pictureTop: edge == .top ? face.picture.minY : nil", "pictureTop: edge == .top ? 200 : nil"),
    ("the island's strip under the bar", D, "safe: 62, foot: 21,", "safe: 40, foot: 21,"),
    ("one way alone", D, "let sideways = shown(.coverSide,", "let sideways = shown(.cover,"),
    ("the camera behind the phone in front", D, "shown(.cover, CGPoint(x: 149, y: 7))", "shown(.cover, CGPoint(x: 60, y: 100))"),
    ("the closer view no larger", D, "closerScale: 1, from: .zero", "closerScale: 0.4, from: .zero"),
    ("the mark beside its place", D, "y: sideways.at.y + from.y * sideways.scale,", "y: sideways.at.y + from.y * sideways.scale - 20,"),
]


def rules():
    caught = 0
    with tempfile.TemporaryDirectory() as t:
        for name in os.listdir(APP):
            if name.endswith(".swift"):
                os.symlink(os.path.join(APP, name), os.path.join(t, name))
        for name, file, old, new in RULES:
            text = open(os.path.join(APP, file), encoding="utf-8").read()
            if old not in text:
                print(f"NOT APPLIED {name}: pattern not found in {file}")
                continue
            path = os.path.join(t, file)
            os.remove(path)
            with open(path, "w", encoding="utf-8") as f:
                f.write(text.replace(old, new, 1))
            r = subprocess.run([sys.executable, os.path.join(HERE, "rules.py"), t], capture_output=True, text=True)
            os.remove(path)
            os.symlink(os.path.join(APP, file), path)
            failed = [l[5:] for l in r.stdout.splitlines() if l.startswith("FAIL")]
            hit = r.returncode == 1 and bool(failed)
            caught += hit
            print(f"{'caught' if hit else 'MISSED'} {name}{': ' + failed[0][:140] if failed else ''}", flush=True)
    print(f"text: {caught} of {len(RULES)}")
    return caught


def code():
    """module.mutate, its count added to the text ones' (one last line for run_mutants)."""
    class Tee(io.StringIO):
        def write(self, s):
            if "mutants caught" not in s: sys.__stdout__.write(s); sys.__stdout__.flush()
            return super().write(s)
    out = Tee()
    with contextlib.redirect_stdout(out):
        module.mutate("setup", CODE, ROOT)
    return int(re.search(r"(\d+) of \d+ mutants caught", out.getvalue()).group(1))


text_only = sys.argv[1:] == ["rules"]
caught, all_of_them = rules(), len(RULES)
if not text_only:
    caught, all_of_them = caught + code(), all_of_them + len(CODE)
print(f"\n{caught} of {all_of_them} mutants caught")
sys.exit(0 if caught == all_of_them else 1)
