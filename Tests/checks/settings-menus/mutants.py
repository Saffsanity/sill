"""Mutants of iOSClient/SettingsMenus.swift and SettingsBackDrag.swift, of the panel's text and of the project's stack size (docs/settings-pane-plan.md,
"Menus"): each changes one of them in one place and must make the check (main.swift) fail. usage: mutants.py"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "settings-menus")
os.makedirs(OUT, exist_ok=True)
FILES = {"model": "iOSClient/SettingsMenus.swift", "panel": "iOSClient/HostSettingsPanel.swift",
         "project": "iOSClient/Sill.xcodeproj/project.pbxproj", "pager": "iOSClient/SettingsPager.swift",
         "recording": "iOSClient/RecordingPolicy.swift", "stream": "iOSClient/StreamScreen.swift",
         "drag": "iOSClient/SettingsBackDrag.swift", "swipe": "iOSClient/SettingsBackSwipe.swift"}
M, P, X, G, R, D, W, S = "model", "panel", "project", "pager", "recording", "drag", "swipe", "stream"
MUTANTS = [
    # Which page, and the first screen.
    ("A1 a row on two pages", M, "case .sound: return [.sendAudio, .camera, .microphone]", "case .sound: return [.sendAudio, .camera, .microphone, .pinch]"),
    ("A2 a row on none", M, "case .controllers: return [.gameController]", "case .controllers: return []"),
    ("A3 a row on the first screen too", M, "static let firstScreenRows: [Row] = [.notices, .stream, .fullScreen, .favorites, .menus, .version]",
     "static let firstScreenRows: [Row] = [.notices, .stream, .fullScreen, .favorites, .smoothing, .menus, .version]"),
    ("A4 a row moved to another page", M, "case .look: return [.appIcon, .cameraCorner, .hingeDown, .language]", "case .look: return [.appIcon, .cameraCorner, .hingeDown, .language, .name]"),
    ("A5 Full Screen off the first screen", M, "static let firstScreenRows: [Row] = [.notices, .stream, .fullScreen, .favorites, .menus, .version]",
     "static let firstScreenRows: [Row] = [.notices, .stream, .favorites, .menus, .version]"),
    ("A6 the camera with the files, as before 2026-12-22", M,
     "case .sound: return [.sendAudio, .camera, .microphone]\n", "case .sound: return [.sendAudio, .microphone]\n",
     "case .files: return [.sendFiles, .getFiles, .syncFolder]", "case .files: return [.sendFiles, .getFiles, .syncFolder, .camera]"),
    ("A7 the microphone before the camera", M, "case .sound: return [.sendAudio, .camera, .microphone]", "case .sound: return [.sendAudio, .microphone, .camera]"),
    # The menus.
    ("B1 two menus the other way round", M, "case picture, sound, touch, bar, keyboard,", "case sound, picture, touch, bar, keyboard,"),
    ("B2 a menu renamed", M, 'case .look: return String(localized: "Look")', 'case .look: return "Appearance"'),
    ("B3 the heading renamed", M, 'static let moreSettings = String(localized: "More Settings")', 'static let moreSettings = "More"'),
    ("B4 the camera's menu by its old name", M, 'case .sound: return String(localized: "Sound, Camera and Microphone")', 'case .sound: return "Sound and Microphone"'),
    ("B5 the files' menu by its old name", M, 'case .files: return String(localized: "Files and Photos")', 'case .files: return "Files, Photos and Camera"'),
    # The order rules.
    ("C1 this device's row before the Mac's", M, "case .connection: return [.connectionTest, .directWireless, .sillHostNote, .awayFromHome, .highFrameRateAway, .name,",
     "case .connection: return [.connectionTest, .name, .directWireless, .sillHostNote, .awayFromHome, .highFrameRateAway,"),
    ("C2 Picture in Picture not next to last", M, ".smoothing, .evenMotion, .largerPicture, .startInFullScreen, .shake, .pictureInPicture, .statsForNerds]",
     ".smoothing, .evenMotion, .largerPicture, .pictureInPicture, .startInFullScreen, .shake, .statsForNerds]"),
    ("C6 Stats for Nerds before Picture in Picture", M, ".shake, .pictureInPicture, .statsForNerds]", ".shake, .statsForNerds, .pictureInPicture]"),
    ("C7 Stats for Nerds counted the Mac's", M, "                 .startOnVirtual, .bringWindows, .sendAudio, .directWireless, .sillHostNote, .awayFromHome:",
     "                 .startOnVirtual, .bringWindows, .sendAudio, .directWireless, .sillHostNote, .awayFromHome, .statsForNerds:"),
    ("C9 Even Motion over Picture Smoothing", M, ".smoothing, .evenMotion, .largerPicture, .startInFullScreen", ".evenMotion, .smoothing, .largerPicture, .startInFullScreen"),
    ("C10 Even Motion counted the Mac's", M, "                 .startOnVirtual, .bringWindows, .sendAudio, .directWireless, .sillHostNote, .awayFromHome:",
     "                 .startOnVirtual, .bringWindows, .sendAudio, .directWireless, .sillHostNote, .awayFromHome, .evenMotion:"),
    ("D11 Even Motion on a screen of 60", M, "        case .evenMotion: return h.fastScreen\n", "        case .evenMotion: return true\n"),
    ("E8 Even Motion in the summary where it is not", M, 'add(String(localized: "Even Motion"), h.fastScreen)', 'add(String(localized: "Even Motion"))'),
    ("F6 the evenmotion key dropped", M, 'case "evenmotion": return .evenMotion\n', ''),
    ("G10 Even Motion's switch tells no picture", P, "            FrameClock.setEven(on)\n", ""),
    ("G20 the badge of one mode whatever is chosen", P, "badge: TouchModeBadge(mode: touchMode,", "badge: TouchModeBadge(mode: .native,"),
    ("G21 Direct Touch's badge in amber", P, "if choice == .direct { RecommendedBadge(", "if choice == .direct { ExperimentalBadge("),
    ("G25 every badge at once", P, ".opacity(choice == mode ? 1 : 0)", ".opacity(1)"),
    ("G22 the way out only while Native Touch is chosen", P, "            if TouchMode.offersNative(client.hostNativeTouch) { Footnote(text: TouchMode.whenTouchesStop", "            if touchMode == .native { Footnote(text: TouchMode.whenTouchesStop"),
    ("G23 VoiceOver not told", P, ".accessibilityHidden(mode.badge == nil)", ".accessibilityHidden(true)"),
    ("G24 the badge never under its title", P, "                        VStack(alignment: .leading, spacing: 4) { name; badge }\n", ""),
    ("G26 a tap on the badge does nothing", P, "Button { open = true } label: {\n            ZStack(alignment: .leading)", "Button { } label: {\n            ZStack(alignment: .leading)"),
    ("G27 Trackpad's empty place takes a tap", P, "        .allowsHitTesting(mode.badge != nil)\n", ""),
    ("G28 a tap beside the card does nothing", P, "                        .onTapGesture(perform: why.close)\n", ""),
    ("G29 Esc closes all of Settings under the card", P, "                .background(EscapeKey(action: why.close))\n", ""),
    ("G30 VoiceOver's escape leaves the card", P, "        .accessibilityAction(.escape, why.close)\n", ""),
    ("G31 the card at the wrong side right to left", P, "layout.onScreen(space[why.badge])", "space[why.badge]"),
    ("G11 Even Motion's words not said to VoiceOver", P, "Footnote(text: EvenMotion.footnote).accessibilityLabel(EvenMotion.footnoteSpoken)", "Footnote(text: EvenMotion.footnote)"),
    ("C8 Stats for Nerds on another page", M, ".shake, .pictureInPicture, .statsForNerds]", ".shake, .pictureInPicture]"),
    ("C3 Touch Mode not first", M, "case .touch: return [.touchMode, .trackpadSpeed,", "case .touch: return [.trackpadSpeed, .touchMode,"),
    ("C4 Bring Windows before what it hangs under", M,
     "return [.virtualDisplay, .virtualDesktop, .hdr, .prioritizeSpeed, .appliesNote, .startOnVirtual, .bringWindows,",
     "return [.virtualDisplay, .bringWindows, .virtualDesktop, .hdr, .prioritizeSpeed, .appliesNote, .startOnVirtual,"),
    ("C5 Bring Windows counted this device's", M, "                 .startOnVirtual, .bringWindows, .sendAudio, .directWireless, .sillHostNote, .awayFromHome:",
     "                 .startOnVirtual, .sendAudio, .directWireless, .sillHostNote, .awayFromHome:"),
    ("C9 Start on the Virtual Desktop after Bring Windows", M, ".appliesNote, .startOnVirtual, .bringWindows,", ".appliesNote, .bringWindows, .startOnVirtual,"),
    ("C10 Start on the Virtual Desktop over the note that says every device", M, ".prioritizeSpeed, .appliesNote, .startOnVirtual,",
     ".prioritizeSpeed, .startOnVirtual, .appliesNote,"),
    ("C11 Start on the Virtual Desktop counted this device's", M, "                 .startOnVirtual, .bringWindows, .sendAudio,", "                 .bringWindows, .sendAudio,"),
    # What shows.
    ("D1 Apple Pencil on an iPhone", M, "case .pencil: return h.iPad", "case .pencil: return true"),
    ("D2d Laptop Keyboard named on every device", M, 'add(String(localized: "Laptop Keyboard"), h.laptopKeyboard)', 'add(String(localized: "Laptop Keyboard"))'),
    ("D2e Laptop Keyboard named on the Duo alone", M, 'add(String(localized: "Laptop Keyboard"), h.laptopKeyboard)', 'add(String(localized: "Laptop Keyboard"), h.duo)'),
    ("D2 Around the Camera off the Duo", M, "case .cameraCorner: return h.aroundCamera", "case .cameraCorner: return true"),
    ("D11 Hinge Down When Sideways off the Duo", M, "case .hingeDown: return h.duo", "case .hingeDown: return true"),
    ("D15 the Aa button not in Bar and Keys' summary", M, '            add(String(localized: "the Aa button"))\n', ""),
    ("D16 Hide Aa on the Duo alone", M, ".thanks, .statsForNerds, .hideAa:\n            return true", ".thanks, .statsForNerds:\n            return true\n        case .hideAa: return h.duo"),
    ("C12 Hide Aa back on Look", M, "[.appIcon, .cameraCorner, .hingeDown, .language]", "[.appIcon, .cameraCorner, .hingeDown, .hideAa, .language]",
     ".rowKeys, .hideAa, .thumbnailHold", ".rowKeys, .thumbnailHold"),
    ("C13 the shake left out of every page", M, ".startInFullScreen, .shake, .pictureInPicture,", ".startInFullScreen, .pictureInPicture,"),
    ("C16 Start in Full Screen on Bar and Keys", M, ".largerPicture, .startInFullScreen, .shake, .pictureInPicture, .statsForNerds]\n", ".largerPicture, .shake, .pictureInPicture, .statsForNerds]\n",
     ".thumbnailHold, .hideThumbnails]", ".thumbnailHold, .hideThumbnails, .startInFullScreen]"),
    ("C14 Key Row not first on Bar and Keys", M, "case .bar: return [.keyRow, .rowKeys,", "case .bar: return [.rowKeys, .keyRow,"),
    ("C15 Bar and Keys renamed", M, 'case .bar: return String(localized: "Bar and Keys")', 'case .bar: return "Menu Bar"'),
    ("C16 Laptop Keyboard gone with the bar's", M, "[.textFields, .clipboard, .laptopKeys, .keys]", "[.textFields, .clipboard, .keys]",
     "case .bar: return [.keyRow, .rowKeys,", "case .bar: return [.keyRow, .rowKeys, .laptopKeys,"),
    ("C17 its section on every device", M, "case .laptopKeys: return h.laptopKeyboard", "case .laptopKeys: return true"),
    ("C18 the editor beside a page of two", P, "SettingsPager(page: keyRowPage, first: AnyView(book(l)), over: keyRowEditor(l),", "SettingsPager(page: keyRowPage, first: AnyView(book(l)), over: nil,"),
    ("C19 two swipes back over two pages", P, "covered: keyRowShown || tourRun != nil, back: goBack) { shows in", "covered: false, back: goBack) { shows in"),
    ("L1 Language over App Icon", M, "[.appIcon, .cameraCorner, .hingeDown, .language]", "[.language, .appIcon, .cameraCorner, .hingeDown]"),
    ("L2 Language while Sill has one", M, "        case .language: return h.language\n", "        case .language: return true\n"),
    ("L3 Language named where it does not show", M, 'add(String(localized: "language"), h.language)', 'add(String(localized: "language"))'),
    ("L4 Language not named under Look", M, '            add(String(localized: "language"), h.language)\n', ""),
    ("L5 the language key dropped", M, '        case "language": return .language\n', ""),
    ("F8 the aa key dropped", M, '        case "aa": return .hideAa\n', ""),
    ("G18 one column without this device's rows, or the two apart", P, "                        rows(content.mac)\n                        rows(content.device)\n", "                        rows(content.mac)\n"),
    ("G13 Hide Aa without its words", P, "        Footnote(text: AaButton.Copy.footnote)\n", ""),
    ("G18 the bar's own default", S, "private var hidesAa = AaButton.defaultOn", "private var hidesAa = false"),
    ("G19 Settings' own default", P, "private var hidesAa = AaButton.defaultOn", "private var hidesAa = false"),
    ("G20 the bar deaf to the switch", S, "AaButton.inBar(hides: hidesAa,", "AaButton.inBar(hides: AaButton.defaultOn,"),
    ("D2b Around the Camera on the Duo alone", M, "case .cameraCorner: return h.aroundCamera", "case .cameraCorner: return h.duo"),
    ("D2c its summary on the Duo alone", M, 'add(String(localized: "Around the Camera"), h.aroundCamera)', 'add(String(localized: "Around the Camera"), h.duo)'),
    ("D12 turning sideways not in Look's summary", M, '            add(String(localized: "turning sideways"), h.duo)\n', ""),
    ("D13 the row's key lands on Around the Camera", M, 'case "hinge": return .hingeDown', 'case "hinge": return .cameraCorner'),
    ("D3 Files' menu without its rows", M, "case .syncFolder: return h.syncFolder", "case .syncFolder: return true"),
    ("D3b Share Camera whatever the Mac", M, "case .camera: return h.camera", "case .camera: return true"),
    ("D4 the Mac's pages hidden for an older Mac", M, "rows(page).contains { $0.kind == .setting && (shows($0, h) || ($0.macs && !h.macSettings)) }",
     "rows(page).contains { $0.kind == .setting && shows($0, h) }"),
    ("D5 the Virtual Desktop whatever the Mac", M, "case .virtualDesktop, .startOnVirtual: return h.macSettings && h.virtualDesktop",
     "case .virtualDesktop, .startOnVirtual: return h.macSettings"),
    ("DH1 HDR whatever the device's screen", M, "case .hdr: return h.macSettings && h.hdr", "case .hdr: return h.macSettings"),
    ("DH2 HDR only with the Virtual Desktop", M, "case .hdr: return h.macSettings && h.hdr", "case .hdr: return h.macSettings && h.virtualDesktop && h.hdr"),
    ("D11 Start on the Virtual Desktop beside a Mac without it", M, "case .virtualDesktop, .startOnVirtual: return h.macSettings && h.virtualDesktop",
     "case .startOnVirtual: return h.macSettings\n        case .virtualDesktop: return h.macSettings && h.virtualDesktop"),
    ("D6 This iPad over a page of its own rows", M, "device: mac.isEmpty || device.isEmpty ? device : [.deviceHeading] + device",
     "device: device.isEmpty ? device : [.deviceHeading] + device"),
    ("D7 no line while the Mac's rows load", M, "if hasMacs { mac = h.macSettings ? [.problem] + mac : [.macStatus] }",
     "if hasMacs { mac = h.macSettings ? [.problem] + mac : mac }"),
    ("D8 a device-only page all on the trailing page", M, "guard mac.isEmpty else { return (mac, device) }",
     "return (mac, device)"),
    ("D8b a device-only page's odd row on the trailing page", M, "let half = (device.count + 1) / 2", "let half = device.count / 2"),
    ("D8c a device-only page all on the leading page", M, "return (Array(device.prefix(half)), Array(device.dropFirst(half)))",
     "return (device, [])"),
    ("D11 High Frame Rate Away on a 60 Hz screen", "model", "        case .highFrameRateAway: return h.fastScreen\n", "        case .highFrameRateAway: return true\n"),
    ("D10 Stats for Nerds on an iPad alone", M, ".name, .keepInBackground, .tour, .thanks, .statsForNerds, .hideAa:\n            return true",
     ".name, .keepInBackground, .tour, .thanks, .hideAa:\n            return true\n        case .statsForNerds: return h.iPad"),
    ("D9 Full Screen without the stream screen's", M,
     "let mac: [Row] = (h.macSettings ? [.notices, .stream] : [.macStatus]) + (h.fullScreen ? [.fullScreen] : []) + [.favorites]",
     "let mac: [Row] = (h.macSettings ? [.notices, .stream] : [.macStatus]) + [.fullScreen, .favorites]"),
    ("D9b no Favorites on the first screen", M, "(h.fullScreen ? [.fullScreen] : []) + [.favorites]", "(h.fullScreen ? [.fullScreen] : [])"),
    # Two pages side by side (Noah, 2026-12-25).
    ("P1 a menu's page in the menus' place", M, "[.first, .menus] + (page.map", "[.first] + (page.map"),
    ("P2 Connection Test in its menu's place", M, "{ [.page($0)] + deep.map { .deep($0) } }", "{ deep.isEmpty ? [.page($0)] : deep.map { .deep($0) } }"),
    ("P3 this device's rows left off a menu's page", M, "return all.mac + all.device", "return all.mac.isEmpty ? all.device : all.mac"),
    ("P4 this device's rows before the Mac's", M, "return all.mac + all.device", "return all.device + all.mac"),
    ("P5 the way back named for the page in view", M, "switch leaves[leaves.count - 3] {", "switch leaves[leaves.count - 2] {"),
    ("P6 the way back always Settings", M, "        case .page: return Deep.test.back\n", "        case .page: return back\n"),
    ("P7 the hint of another page's", M, "if case .deep(let deep)? = leaves.last { return deep.backHint }", "if leaves.count > 3 { return Deep.test.backHint }"),
    ("P8 the menus on the first page", M, "case .first: return firstScreen(h).mac\n", "case .first: return firstScreen(h).mac + firstScreen(h).device\n"),
    ("P10 the two pages given no way back", P, "covered: keyRowShown || tourRun != nil, back: goBack) { shows in", "covered: keyRowShown || tourRun != nil, back: {}) { shows in"),
    ("P11 no search on two pages", P, "            if leaf == .menus { searchField.inColumn(x: column.minX - page.minX, width: column.width) }\n", ""),
    ("P12 what is found under the menus' page alone", P, "            if leaf == .menus, finds {\n", "            if leaf == .first, finds {\n"),
    ("P9 Disconnect on every page of two", P, "rowsWithFoot(leaf == .first, footBottom:", "rowsWithFoot(true, footBottom:"),
    # The summaries.
    ("E1 Larger Picture named where it is not", M, 'add(String(localized: "Larger Picture"), h.largerPicture)', 'add(String(localized: "Larger Picture"))'),
    ("E2 a summary's word changed", M, 'case (true, true): add(String(localized: "the camera and microphone"))', 'case (true, true): add("Share Camera, Share Microphone")'),
    ("E2b the microphone named where it is not", M, 'case (true, false): add(String(localized: "the camera"))', 'case (true, false): add("the camera and microphone")'),
    ("E3 no capital", M, "{ capitalized(items.joined(separator: listSeparator)) }", "{ items.joined(separator: listSeparator) }"),
    ("E4 joined with and", M, "{ capitalized(items.joined(separator: listSeparator)) }", "{ capitalized(items.joined(separator: \" and \")) }"),
    ("E5 the Pencil's rows named while hidden", M, 'add(String(localized: "Ignore Fingers"), h.iPad && h.pencilRowsUnder)', 'add(String(localized: "Ignore Fingers"), h.iPad)'),
    ("E6 files: get alone said as send", M, 'case (false, true): add(String(localized: "get files and photos"))', 'case (false, true): add("send files and photos")'),
    ("E7 Stats for Nerds left out of the summary", M, '            add(String(localized: "Stats for Nerds"))\n', ''),
    # Opening at a row.
    ("F1 a key on the wrong row", M, 'case "mic": return .microphone', 'case "mic": return .sendAudio'),
    ("F2 a key dropped", M, 'case "gamepad": return .gameController\n', ''),
    ("C9 Keyboard for Text Fields not first on its page", M, "case .keyboard: return [.textFields, .suggestions,",
     "case .keyboard: return [.suggestions, .textFields,"),
    ("D11 Keyboard for Text Fields counted the Mac's", M, "                 .startOnVirtual, .bringWindows, .sendAudio, .directWireless, .sillHostNote, .awayFromHome:",
     "                 .startOnVirtual, .bringWindows, .sendAudio, .directWireless, .sillHostNote, .awayFromHome, .textFields:"),
    ("E8 text fields left out of the summary", M, '            add(String(localized: "text fields"))\n', ''),
    ("F6 the text fields' key on another row", M, 'case "textfields": return .textFields', 'case "textfields": return .keys'),
    ("C10 no word of Autocorrect and Suggestions on the menu", M, '            add("autocorrect")\n', ''),
    ("F7 its key on another row", M, 'case "suggestions": return .suggestions', 'case "suggestions": return .textFields'),
    ("F5 the stats key dropped", M, 'case "stats": return .statsForNerds\n', ''),
    ("E9 function keys left out of the summary", M, '            add(String(localized: "function keys"))\n', ''),
    ("E9b the Sound key left out of the summary", M, '            add(String(localized: "the Sound key"))\n', ''),
    ("F3 the page argument ignored", M, "if let page, let p = Page(rawValue: page) { return p }", ""),
    ("F4 the scroll's page ignored", M, "return scroll.flatMap(anchor).flatMap { self.page(of: $0) }", "return nil"),
    # The panel.
    ("G1 a row drawn without its AnyView", P, "case .pinch: return AnyView(pinchRows)", "case .pinch: return AnyView(gesturesRows)"),
    ("G2 Disconnect on every page", P, "let foot = page == nil", "let foot = true"),
    ("G3 the first screen's rows by hand", P, "let content = deep?.content ?? page.map { SettingsMenus.content($0, here) } ?? SettingsMenus.firstScreen(here)",
     "let content = SettingsMenus.firstScreen(here)"),
    ("G4 the swipe in holding the scroll back", W, "pan.cancelsTouchesInView = false", "pan.cancelsTouchesInView = true"),
    ("G5 VoiceOver's escape closing from a page", P, ".accessibilityAction(.escape) { if page != nil, !showsConnection { goBack() } else { escape() } }",
     ".accessibilityAction(.escape, close)"),
    ("G5b Esc closing Settings under the connection's card", P, "if showsConnection { closeConnection() } else if addingFavorites", "if addingFavorites"),
    ("G6 the summary left off", P, "MenuRow(title: p.title, lines: look.lines(SettingsMenus.summaryItems(p, h, device: device))) { open(p) }",
     "MenuRow(title: p.title, lines: []) { open(p) }"),
    ("G10 no ⌘[ back", G, "        .keyboardShortcut(\"[\", modifiers: .command)\n", ""),
    ("G11 no swipe back", G, "        .background(SettingsBackSwipe(active: open && !covered, moved:", "        .background(SettingsBackSwipe(active: false, moved:"),
    ("G12 the pager given no way back", P, "motion: pageMotion, back: goBack, held: heldPull", "motion: pageMotion, back: {}, held: heldPull"),
    ("G7 the swipe in by another rule", W, "return !sheet && pan.drag.begins", "return !sheet"),
    ("S1 judged by the pan's own travel, 10 pt short, as before 2026-12-25", W, "let at = sample.location(in: view)", "let at = translation(in: view)"),
    ("S2 told of a place only after UIKit has decided", W, "        if state == .possible, let finger, touches.contains(finger), let view {", "        super.touchesMoved(touches, with: event)\n        if state == .possible, let finger, touches.contains(finger), let view {",
     "            }\n        }\n        super.touchesMoved(touches, with: event)\n", "            }\n        }\n"),
    ("S3 the last stroke's answer kept", W, "        drag = SettingsBackDrag()\n        finger = nil\n", "        finger = nil\n"),
    ("S4 always back at the lift", W, "if goes { back() } else { settle() }", "back()"),
    ("S5 a slant at the pan's start refused", D, "return last.x > landing.x && abs(last.y - landing.y) <= last.x - landing.x", "return false"),
    ("S6 any slant at the pan's start taken", D, "return last.x > landing.x && abs(last.y - landing.y) <= last.x - landing.x", "return true"),
    ("S7 a refused stroke begins all the same", D, "case .notASwipe: return false", "case .notASwipe: return true"),
    ("S8 a swipe never begins", D, "case .swipe: return true", "case .swipe: return false"),
    ("S9 the safe area at the edge left out", D, "EdgeSwipe.reach(leftInset: inset)", "EdgeSwipe.band"),
    ("S10 a finger beside another", D, "alone: alone))", "alone: true))"),
    ("S11 any lift goes back", D, "EdgeReveal.finishes(translation: travel, velocity: velocity, width: width)", "true"),
    ("S12 the lift's speed left out", D, "velocity: velocity, width: width)\n", "velocity: 0, width: width)\n"),
    ("S13 the page not with the finger", D, "{ EdgeReveal.progress(translation: travel, width: width) }", "{ 0 }"),
    ("S14 a refusal not said", D, "if case .notASwipe = verdict { return false }", ""),
    ("S15 a row's press left to act at the swipe's lift", W, "                takeStroke(from: pan, in: view)\n", ""),
    ("S16 Connection Test's pages given no way back", P, "motion: pageMotion, back: goBack,\n                                  held: heldPull, nests: nests,",
     "motion: pageMotion, back: {},\n                                  held: heldPull, nests: nests,"),
    ("G8 Stats for Nerds' switch tells the client nothing", P, ".onChange(of: statsForNerds) { _, _ in client.noteAction() }", ""),
    ("G9 Stats for Nerds' footnote dropped", P, "        Footnote(text: StatsForNerds.Copy.footnote(device: device))\n", ""),
    ("G13 Recording's footnote naming the menu as it was", R, "turn on Send Audio under Sound, Camera and Microphone.", "turn on Send Audio under Sound and Microphone."),
    ("G14 Mirror Camera's row gone", P, "                    RowDivider()\n                    one(.cameraMirror)\n", ""),
    ("G15 Mirror Camera tells the camera nothing", P, "            client.cameraMirrorChanged()\n", ""),
    ("G16 Mirror Camera on by default", P, "private var cameraMirrored = CameraPolicy.mirrorDefaultOn", "private var cameraMirrored = true"),
    ("G17 Mirror Camera's line shown with the switch off", P, "            if cameraRowsUnder {\n                Footnote(", "            if row == .enabled {\n                Footnote("),
    # The Tip Jar (docs/tip-jar-plan.md).
    ("I1 the Tip Jar's row without anything to sell", M, "case .tips: return h.tips", "case .tips: return true"),
    ("I2 its name said where it does not show", M, 'add(String(localized: "the Tip Jar"), h.tips)', 'add(String(localized: "the Tip Jar"))'),
    ("I3 the Tip Jar after Sponsors and Contributors", M, "case .about: return [.tour, .tips, .thanks]", "case .about: return [.tour, .thanks, .tips]"),
    ("I4 the panel never asks the App Store's side", P, "            tipStore.settingsOpened()", "            // tipStore."),
    # The stack.
    ("L1 Live Activities where no kind is", M, "case .liveActivities: return h.liveActivities", "case .liveActivities: return true"),
    ("L2 Live Activities away from Stay Connected", M, ".name, .keepInBackground, .liveActivities, .unlock]", ".name, .liveActivities, .keepInBackground, .unlock]"),
    ("L3 the menu does not name it", M, '            add(String(localized: "Live Activities"), h.liveActivities)\n', ""),
    ("T1 Connection Test not first", M, "if all.contains(.connectionTest) { mac = [.connectionTest] + mac }", "if all.contains(.connectionTest) { mac += [.connectionTest] }"),
    ("T2 the test runs on behind another page", P, "            if top == .test { client.connectionTester.stop() }\n", ""),
    ("T3 All Figures goes back to Connection", M, "self == .test ? String(localized: \"Connection\") : String(localized: \"Test\")", "String(localized: \"Connection\")"),
    ("H1 the 16 MB stack gone from one build", X, '"-Wl,-stack_size,0x1000000",', '"-Wl,-dead_strip",'),
    # Set Up Sill Again.
    ("D17 the setup not in About and Help's summary", M, '            add(String(localized: "setup", comment: "In the line under About and Help: Set Up Sill Again"), h.setup)\n', ""),
    ("D18 the setup in it on a Mac too", M, 'Set Up Sill Again"), h.setup)', 'Set Up Sill Again"))'),
    ("D19 the setup's key lands nowhere", M, 'case "tour", "setup": return .tour', 'case "tour": return .tour'),
]
originals = {k: open(os.path.join(ROOT, v), encoding="utf-8").read() for k, v in FILES.items()}
exe = os.path.join(OUT, "mutant")
caught = 0
for name, which, *changes in MUTANTS:
    text, missing = originals[which], None
    for old, new in zip(changes[::2], changes[1::2]):       # one change, or a few that only together are a mistake
        n = text.count(old)
        if n < 1 or (n != 1 and which != X): missing = n
        text = text.replace(old, new, 1)
    if missing is not None:
        print(f"{name}: NOT APPLIED (pattern found {missing} times)"); continue
    paths = {}
    for k in FILES:
        p = os.path.join(OUT, "mutant-" + os.path.basename(FILES[k]))
        open(p, "w", encoding="utf-8").write(text if k == which else originals[k])
        paths[k] = p
    compiled = [os.path.join(ROOT, "iOSClient", f) for f in ("FullScreenPolicy.swift", "DuoPosture.swift", "PhonePortraitLayout.swift", "SettingsPane.swift")]
    for k in (M, D):
        compiled.append(os.path.join(OUT, os.path.basename(FILES[k])))
        open(compiled[-1], "w", encoding="utf-8").write(open(paths[k], encoding="utf-8").read())
    if os.path.exists(exe): os.remove(exe)
    c = subprocess.run(["swiftc", "-O", *compiled, os.path.join(SP, "main.swift"), "-o", exe], capture_output=True, text=True)
    if c.returncode != 0:
        print(f"{name}: did not compile: {c.stderr.strip().splitlines()[0] if c.stderr.strip() else ''}"); continue
    r = subprocess.run([exe, paths[P], paths[X], paths[G], paths[R], paths[W], paths[S]], capture_output=True, text=True, timeout=600)
    failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
    if r.returncode != 0:
        caught += 1
        print(f"{name}: caught ({len(failed)} FAIL lines; first: {failed[0][:150] if failed else 'exit ' + str(r.returncode)})")
    else:
        print(f"{name}: SURVIVED")
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
