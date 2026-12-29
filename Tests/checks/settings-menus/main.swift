// iOSClient/SettingsMenus.swift on its own (docs/settings-pane-plan.md, "Menus"; Noah, 2026-12-21): Settings' first
// screen and its twelve menus. Every group of rows on exactly one page or the first screen, and the first screen's only
// settings Quality, Resolution and Frame Rate (one card) and Full Screen; the menus' order and names; each page's order
// (its main row first, the Mac's rows before this device's, a row that hangs under another after it, Picture in Picture
// then Stats for Nerds last on Picture and Display, the sound, the camera and the microphone as their menu's name says
// them); which menus show on an iPhone, an iPad, the Duo, a Mac running the iPad app, an older
// Mac; the summaries' words, naming only what shows; each harness key's page. Then HostSettingsPanel.swift (its path the
// first argument) as text: every row drawn behind its own AnyView by one getter each, the one-builder parts gone, the
// screen's rows from SettingsMenus, Disconnect on the first screen alone, the harness keys through SettingsMenus; the way
// back in it and in SettingsPager.swift (the third argument); Recording's footnote (RecordingPolicy.swift, the fourth),
// which names a menu, naming it as it is called; the swipe back from a page (SettingsBackDrag.swift, played stroke by
// stroke, and SettingsBackSwipe.swift, the fifth, as text); and the
// Xcode project (the second argument) keeping the 16 MB main-thread stack in Debug and Release (the iOS 27.3 crash).
//   swiftc -O iOSClient/SettingsMenus.swift iOSClient/SettingsBackDrag.swift … (run.sh) Tests/checks/settings-menus/main.swift -o .build/checks/settings-menus/check
import Foundation

typealias M = SettingsMenus
typealias Row = SettingsMenus.Row
typealias Page = SettingsMenus.Page
var fails = 0, passes = 0
func check(_ name: String, _ ok: Bool) { if !ok { fails += 1; print("FAIL", name) } else { passes += 1; print("ok  ", name) } }

// MARK: - The menus, their order and names

check("twelve menus, in Noah's order, Bar and Keys (2026-12-27) before the keyboard", Page.allCases == [.picture, .sound, .touch, .bar, .keyboard, .controllers, .pencil, .files,
                                                          .recording, .connection, .look, .about])
check("their names", Page.allCases.map(\.title) == ["Picture and Display", "Sound, Camera and Microphone", "Touch and Trackpad",
      "Bar and Keys", "Keyboard and Dictation", "Game Controllers", "Apple Pencil", "Files and Photos", "Recording",
      "Connection and Security", "Look", "About and Help"])
check("the heading and the way back", M.moreSettings == "More Settings" && M.back == "Settings")
check("the hints", M.menuHint == "Opens its settings." && M.backHint == "Goes back to the first page of Settings.")

// MARK: - Every row on exactly one page

let settings = Row.allCases.filter { $0.kind == .setting }
for row in settings {
    let pages = Page.allCases.filter { M.rows($0).contains(row) }
    let first = M.firstScreenRows.contains(row)
    check("\(row.rawValue): on exactly one page or the first screen (pages \(pages.map(\.rawValue)), first screen \(first))",
          pages.count + (first ? 1 : 0) == 1)
    check("\(row.rawValue): once where it is", Page.allCases.allSatisfy { p in M.rows(p).filter { $0 == row }.count <= 1 })
}
check("the first screen's settings: Quality, Resolution and Frame Rate (one card) and Full Screen, nothing else",
      M.firstScreenRows.filter { $0.kind == .setting } == [.stream, .fullScreen])
check("the first screen: the callouts, the card, Full Screen, Favorites, the menus, the version", M.firstScreenRows == [.notices, .stream, .fullScreen, .favorites, .menus, .version])
check("fifty-seven settings in all: the fifty-one, the Keys group in three, Key Row, Autocorrect and Suggestions, the Tip Jar, and Use the Mac's Pointer", settings.count == 57)
check("no page lists what the screens place themselves (the menus, the version, This iPad, the problem, the line while loading)",
      Page.allCases.allSatisfy { p in !M.rows(p).contains { [.favorites, .menus, .version, .deviceHeading, .problem, .macStatus, .notices].contains($0) } })
check("page(of:) agrees", settings.allSatisfy { r in M.page(of: r).map { M.rows($0).contains(r) } ?? M.firstScreenRows.contains(r) })

// Which page each is on, as the brief groups them (a row it did not name: where its subject is).
let expected: [Page: [Row]] = [
    .picture: [.virtualDisplay, .virtualDesktop, .hdr, .prioritizeSpeed, .appliesNote, .startOnVirtual, .bringWindows, .smoothing,
               .evenMotion, .largerPicture, .startInFullScreen, .shake, .pictureInPicture, .statsForNerds],
    .sound: [.sendAudio, .camera, .microphone],
    .touch: [.touchMode, .trackpadSpeed, .holdThenDrag, .reverseScrolling, .followPointer, .gestures, .pinch, .mousePointer],
    .bar: [.keyRow, .rowKeys, .hideAa, .thumbnailHold, .hideThumbnails],
    .keyboard: [.textFields, .suggestions, .clipboard, .laptopKeys, .keys],
    .controllers: [.gameController],
    .pencil: [.pencil],
    .files: [.sendFiles, .getFiles, .syncFolder],
    .recording: [.recording],
    .connection: [.connectionTest, .directWireless, .sillHostNote, .awayFromHome, .highFrameRateAway, .name, .keepInBackground, .liveActivities, .unlock],
    .look: [.appIcon, .cameraCorner, .hingeDown, .language],
    .about: [.tour, .tips, .thanks],
]
for p in Page.allCases { check("\(p.rawValue): its rows in order", M.rows(p) == expected[p]) }

// MARK: - Connection Test (docs/connection-test-plan.md)

check("the test's pages: over Connection and Security, All Figures over it", M.Deep.allCases.map(\.title) == ["Connection Test", "All Figures"]
      && M.Deep.allCases.map(\.back) == ["Connection", "Test"] && M.Deep.allCases.map(\.backHint) == ["Goes back to Connection and Security.", "Goes back to the test."])
check("their rows are theirs alone", M.Deep.test.rows == [.testTop, .testParts, .testMore] && M.Deep.figures.rows == [.figuresFirst, .figuresRest]
      && Page.allCases.allSatisfy { p in !M.rows(p).contains { M.Deep.test.rows.contains($0) || M.Deep.figures.rows.contains($0) } })
check("around a fold the answer and the parts lead", M.Deep.test.content.aroundFold.leading == [.testTop, .testParts] && M.Deep.test.content.aroundFold.trailing == [.testMore]
      && M.Deep.figures.content.aroundFold.leading == [.figuresFirst])
check("its row shows with any Mac, first, over the line while the Mac's settings load", M.shows(.connectionTest, M.Here())
      && M.content(.connection, { var h = M.Here(); h.macSettings = false; return h }()).mac == [.connectionTest, .macStatus])
check("its key", M.anchor("test") == .connectionTest)

// MARK: - The order rules

for p in Page.allCases {
    let rows = M.rows(p)
    // The Mac's (every device's) first.
    // Connection Test, about both, leads its own page.
    if let lastMac = rows.lastIndex(where: { $0.macs }), let firstDevice = rows.firstIndex(where: { !$0.macs && $0 != .connectionTest }) {
        check("\(p.rawValue): the Mac's rows before this device's", lastMac < firstDevice)
    }
    for (child, parent) in M.hangsUnder where rows.contains(child) {
        check("\(p.rawValue): \(child.rawValue) after \(parent.rawValue)", (rows.firstIndex(of: parent) ?? .max) < (rows.firstIndex(of: child) ?? -1))
    }
}
let mains: [Page: Row] = [.picture: .virtualDisplay, .sound: .sendAudio, .touch: .touchMode, .bar: .keyRow, .controllers: .gameController,
                          .pencil: .pencil, .files: .sendFiles, .recording: .recording, .connection: .connectionTest,
                          .look: .appIcon, .about: .tour]
for (p, r) in mains { check("\(p.rawValue): \(r.rawValue), its main row, first", M.rows(p).first == r) }
check("Stats for Nerds last on Picture and Display, Picture in Picture just before it",
      M.rows(.picture).suffix(2) == [.pictureInPicture, .statsForNerds])
check("Stats for Nerds always shows, whatever the device or the Mac", M.shows(.statsForNerds, M.Here())
      && M.shows(.statsForNerds, { var h = M.Here(); h.macSettings = false; h.fullScreen = false; return h }()))
check("Even Motion right under Picture Smoothing, this device's, only on a screen faster than 60 Hz", {
    let rows = M.rows(.picture), at = rows.firstIndex(of: .smoothing)!
    var fast = M.Here(); fast.fastScreen = true
    return rows[at + 1] == .evenMotion && !Row.evenMotion.macs && !M.shows(.evenMotion, M.Here()) && M.shows(.evenMotion, fast)
}())
check("the note that says every device after the Mac's shared rows, Bring Windows (this device's) after it",
      M.rows(.picture).firstIndex(of: .appliesNote)! > M.rows(.picture).firstIndex(of: .prioritizeSpeed)!
      && M.rows(.picture).firstIndex(of: .appliesNote)! < M.rows(.picture).firstIndex(of: .bringWindows)!)
check("the Mac's rows", Row.allCases.filter(\.macs) == [.notices, .stream, .problem, .virtualDisplay, .virtualDesktop, .hdr,
      .prioritizeSpeed, .appliesNote, .startOnVirtual, .bringWindows, .sendAudio, .directWireless, .sillHostNote, .awayFromHome])
check("Start on the Virtual Desktop and Bring Windows hang under the Virtual Desktop, nothing else hangs",
      M.hangsUnder == [.startOnVirtual: .virtualDesktop, .bringWindows: .virtualDesktop])
check("Start on the Virtual Desktop (this device's) after the note that says every device, right above Bring Windows", {
    let rows = M.rows(.picture), start = rows.firstIndex(of: .startOnVirtual)!
    return rows[start - 1] == .appliesNote && rows[start + 1] == .bringWindows
}())
check("no Start on the Virtual Desktop beside a Mac without the Virtual Desktop", !M.shows(.startOnVirtual, M.Here())
      && M.shows(.startOnVirtual, { var h = M.Here(); h.virtualDesktop = true; return h }()))
// Color (HDR): only beside a Mac that can and on a screen that can, the Virtual Desktop there or not.
check("HDR right under the Virtual Desktop, among the Mac's rows", {
    let rows = M.rows(.picture); return rows[rows.firstIndex(of: .hdr)! - 1] == .virtualDesktop && Row.hdr.macs }())
check("HDR where both the Mac and the device can, whatever the Virtual Desktop", [false, true].allSatisfy { mac in
    [false, true].allSatisfy { vd in [false, true].allSatisfy { can in
        var h = M.Here(); h.macSettings = mac; h.virtualDesktop = vd; h.hdr = can
        return M.shows(.hdr, h) == (mac && can)
    } }
})
// Noah, 2026-12-22: "I want Sound, Camera and Microphone grouped please, leaving the other section as Files and Photos".
check("the sound, the camera and the microphone on one page, the camera off the files'",
      [Row.sendAudio, .camera, .microphone].allSatisfy { M.page(of: $0) == .sound } && !M.rows(.files).contains(.camera))
let said = ["Sound", "Camera", "Microphone"].compactMap { Page.sound.title.range(of: $0)?.lowerBound }
check("in the order its name says them", M.rows(.sound) == [.sendAudio, .camera, .microphone] && said.count == 3 && said == said.sorted())

// MARK: - What shows here

var all = M.Here()
all.setup = true; all.mousePointer = true
all.macSettings = true; all.virtualDesktop = true; all.hdr = true; all.directWireless = true; all.awayFromHome = true; all.macHasSound = true
all.microphone = true; all.iPad = true; all.pencilRowsUnder = true; all.pictureInPicture = true; all.largerPicture = true
all.hideThumbnails = true; all.arrowKeys = true; all.macKeyCommands = true; all.touchMode = true; all.clipboard = true
all.sendFiles = true; all.getFiles = true; all.syncFolder = true; all.camera = true; all.unlock = true; all.liveActivities = true; all.fullScreen = true
all.appIcon = true; all.duo = true; all.laptopKeyboard = true; all.aroundCamera = true; all.fastScreen = true; all.language = true; all.tips = true
check("everything: every row shows but the line while loading", Row.allCases.allSatisfy { M.shows($0, all) == ($0 != .macStatus) })

// An iPhone on a new Mac: no Pencil, no Look but the icon, no Mac key commands.
var phone = M.Here()
phone.virtualDesktop = true; phone.directWireless = true; phone.awayFromHome = true; phone.macHasSound = true
phone.microphone = true; phone.pictureInPicture = true; phone.largerPicture = true; phone.hideThumbnails = true
phone.arrowKeys = true; phone.clipboard = true; phone.sendFiles = true; phone.getFiles = true; phone.camera = true
phone.unlock = true; phone.liveActivities = true; phone.appIcon = true
check("an iPhone: every menu but Apple Pencil", M.menus(phone) == Page.allCases.filter { $0 != .pencil })
var pad = phone; pad.iPad = true; pad.largerPicture = false; pad.hideThumbnails = false; pad.arrowKeys = false; pad.laptopKeyboard = true
check("an iPad: all twelve", M.menus(pad) == Page.allCases)
var duo = phone; duo.duo = true; duo.laptopKeyboard = true; duo.aroundCamera = true; duo.appIcon = false
check("a Duo where iOS cannot change the icon: Look for Around the Camera", M.menus(duo).contains(.look))
var bare = phone; bare.appIcon = false; bare.duo = false
check("neither the icon nor the Duo: no Look; Aa is with the bar", !M.menus(bare).contains(.look) && M.content(.bar, bare).device.contains(.hideAa))
var noFiles = phone; noFiles.sendFiles = false; noFiles.getFiles = false; noFiles.syncFolder = false; noFiles.camera = false
check("nothing of files or photos here: no such menu, camera or not", !M.menus(noFiles).contains(.files)
      && !M.menus({ var h = noFiles; h.camera = true; return h }()).contains(.files))
for only in ["send", "get", "sync"] {
    var h = noFiles
    switch only { case "send": h.sendFiles = true; case "get": h.getFiles = true; default: h.syncFolder = true }
    check("files' menu for \(only) alone", M.menus(h).contains(.files))
}
var older = phone; older.macSettings = false
check("an older Mac (no settings): the menus with the Mac's rows still show, their line saying why",
      M.menus(older).contains(.picture) && M.menus(older).contains(.sound) && M.menus(older).contains(.connection))
var olderNoMic = older; olderNoMic.microphone = false; olderNoMic.camera = false
check("an older Mac, no camera and no microphone: Sound, Camera and Microphone still shows, only its line saying why",
      M.menus(olderNoMic).contains(.sound) && M.content(.sound, olderNoMic) == M.Content(mac: [.macStatus], device: []))
check("menus keep their order", M.menus(phone) == Page.allCases.filter { M.menus(phone).contains($0) })

// MARK: - A screen's two parts

let firstAll = M.firstScreen(all)
check("the first screen: the callouts, the card, Full Screen and Favorites in the first part, the menus and the version in the other",
      firstAll.mac == [.notices, .stream, .fullScreen, .favorites] && firstAll.device == [.menus, .version])
var noFull = all; noFull.fullScreen = false
check("no Full Screen where the stream screen gives none", M.firstScreen(noFull).mac == [.notices, .stream, .favorites])
check("loading, or an older Mac, with no Full Screen: the line that says why, and Favorites", M.firstScreen({ var h = older; h.fullScreen = false; return h }()).mac == [.macStatus, .favorites])
var olderFull = older; olderFull.fullScreen = true
check("and with Full Screen", M.firstScreen(olderFull).mac == [.macStatus, .fullScreen, .favorites])
let picture = M.content(.picture, all)
check("Picture and Display: a refused change's callout over the Mac's rows, then This iPad over this device's",
      picture.mac == [.problem, .virtualDisplay, .virtualDesktop, .hdr, .prioritizeSpeed, .appliesNote, .startOnVirtual, .bringWindows]
      && picture.device == [.deviceHeading, .smoothing, .evenMotion, .largerPicture, .startInFullScreen, .shake, .pictureInPicture, .statsForNerds])
check("Stats for Nerds this device's, under This iPad on its page", !Row.statsForNerds.macs
      && M.content(.picture, all).device.last == .statsForNerds && M.content(.picture, all).device.first == .deviceHeading)
check("Picture and Display loading: the line, then This iPad's rows", M.content(.picture, older).mac == [.macStatus]
      && M.content(.picture, older).device.first == .deviceHeading)
check("Touch and Trackpad: this device's alone, no heading", M.content(.touch, all).mac.isEmpty
      && M.content(.touch, all).device == M.rows(.touch))
check("Sound, Camera and Microphone: the Mac's sound, This iPad over the camera and the microphone",
      M.content(.sound, all).mac == [.problem, .sendAudio] && M.content(.sound, all).device == [.deviceHeading, .camera, .microphone])
var noMic = all; noMic.microphone = false; noMic.camera = false
check("the same with neither: no heading over nothing", M.content(.sound, noMic).device.isEmpty
      && M.content(.sound, noMic).mac == [.problem, .sendAudio])
check("one of them alone, under the heading", M.content(.sound, { var h = noMic; h.camera = true; return h }()).device == [.deviceHeading, .camera]
      && M.content(.sound, { var h = noMic; h.microphone = true; return h }()).device == [.deviceHeading, .microphone])
check("Connection: the Mac's, This iPad, High Frame Rate Away, the name, the background, Unlock", M.content(.connection, all).mac
      == [.connectionTest, .problem, .directWireless, .sillHostNote, .awayFromHome] && M.content(.connection, all).device == [.deviceHeading, .highFrameRateAway, .name, .keepInBackground, .liveActivities, .unlock])
check("High Frame Rate Away: only where the screen shows more than 60 fps", !M.shows(.highFrameRateAway, phone)
      && !M.content(.connection, phone).device.contains(.highFrameRateAway) && M.shows(.highFrameRateAway, all))
// MARK: - Two pages side by side (Noah, 2026-12-25)

check("at the start the important settings on the left, the menus on the right", M.leaves(nil, []) == [.first, .menus])
for p in Page.allCases {
    let open = M.leaves(p, [])
    check("\(p.rawValue) open: the menus on the left, its page on the right; back is Settings", Array(open.suffix(2)) == [.menus, .page(p)] && open.count == 3
          && M.back(open) == "Settings" && M.backHint(open) == M.backHint)
    for h in [phone, pad, duo, older] {
        let c = M.content(p, h)
        check("\(p.rawValue): every row of one list, in its order, on the one page", M.rows(.page(p), h) == c.mac + c.device)
    }
}
let testOpen = M.leaves(.connection, [.test]), figuresOpen = M.leaves(.connection, [.test, .figures])
check("Connection Test open: the menu it came from on the left; back brings the list of menus in", Array(testOpen.suffix(2)) == [.page(.connection), .deep(.test)]
      && M.back(testOpen) == "Settings" && M.backHint(testOpen) == "Goes back to Connection and Security.")
check("All Figures open: the test on the left; back brings the connection's page in", Array(figuresOpen.suffix(2)) == [.deep(.test), .deep(.figures)]
      && M.back(figuresOpen) == "Connection" && M.backHint(figuresOpen) == "Goes back to the test.")
check("a page goes from the right to the left as the next opens, and back", [M.leaves(nil, []), M.leaves(.connection, []), testOpen, figuresOpen].enumerated()
      .allSatisfy { i, l in l.count == i + 2 && Array(figuresOpen.prefix(l.count)) == l })
check("no menu, no page of Connection Test's", M.leaves(nil, [.test]) == [.first, .menus])
for h in [phone, pad, duo, older] {
    check("the first page has the Mac's rows and Full Screen, the second the menus and the version", M.rows(.first, h) == M.firstScreen(h).mac
          && M.rows(.menus, h) == [.menus, .version])
}
check("Connection Test's own pages whole", M.rows(.deep(.test), phone) == M.Deep.test.rows && M.rows(.deep(.figures), phone) == M.Deep.figures.rows)

var noVD = all; noVD.virtualDesktop = false
check("a row that does not show is left out", !M.content(.picture, noVD).mac.contains(.virtualDesktop))
check("around a fold: the Mac's leading, this device's trailing", picture.aroundFold.leading == picture.mac
      && picture.aroundFold.trailing == picture.device)
for p in Page.allCases where M.content(p, all).mac.isEmpty {
    let c = M.content(p, all), sides = c.aroundFold
    check("around a fold, a page of this device's alone (\(p)): its first half leading, the rest trailing, in order",
          sides.leading + sides.trailing == c.device && sides.leading.count == (c.device.count + 1) / 2)
}
// A fold is an iPhone's, which has no row for a mouse (Use the Mac's Pointer).
let touchFold = M.content(.touch, { var h = all; h.mousePointer = false; return h }()).aroundFold
check("around a fold, Touch and Trackpad's seven: four and three", touchFold.leading == Array(M.rows(.touch).prefix(4))
      && touchFold.trailing == Array(M.rows(.touch)[4..<7]))
// Noah, 2026-12-27: "this and any other specifically menu related items should now reside in a new menu".
check("Bar and Keys: this device's alone, on every device and with any Mac, Key Row first", [all, phone, pad, duo, bare, older].allSatisfy { h in
    M.menus(h).contains(.bar) && M.content(.bar, h).mac.isEmpty && M.content(.bar, h).device.first == .keyRow && M.shows(.rowKeys, h) })
check("what only shows in the bar stays where its subject is", [Row.camera, .microphone, .sendAudio].allSatisfy { M.page(of: $0) == .sound }
      && M.page(of: .cameraCorner) == .look && M.page(of: .largerPicture) == .picture && M.page(of: .keys) == .keyboard && M.firstScreenRows.contains(.fullScreen))
check("around a fold, one row alone: on the leading page", M.content(.recording, all).aroundFold.leading == [.recording]
      && M.content(.recording, all).aroundFold.trailing.isEmpty)
for p in Page.allCases {
    let c = M.content(p, all)
    check("\(p.rawValue): every row shown once, on its page", (c.mac + c.device).filter { $0.kind == .setting }
          == M.rows(p).filter { $0.kind == .setting && M.shows($0, all) })
}

// MARK: - The summaries

check("Picture and Display, everything", M.summary(.picture, all, device: "iPad")
      == "Virtual Display, Virtual Desktop, encoding speed, smoothing, Even Motion, Larger Picture, full screen, Picture in Picture, Stats for Nerds")
check("Picture and Display on an iPad with an older Mac", M.summary(.picture, { var h = older; h.largerPicture = false; h.pictureInPicture = false; return h }(), device: "iPad")
      == "Smoothing, full screen, Stats for Nerds")
check("Sound, Camera and Microphone", M.summary(.sound, all, device: "iPad") == "Send Audio, Mute, the camera and microphone")
check("the same with the camera or the microphone alone", M.summary(.sound, { var h = all; h.microphone = false; return h }(), device: "iPad")
      == "Send Audio, Mute, the camera"
      && M.summary(.sound, { var h = all; h.camera = false; return h }(), device: "iPad") == "Send Audio, Mute, the microphone")
check("the same without the Mac's sound, a camera or a microphone", M.summary(.sound, { var h = noMic; h.macHasSound = false; return h }(), device: "iPad")
      == "Send Audio")
check("Touch and Trackpad", M.summary(.touch, all, device: "iPad") == "Touch Mode, Trackpad Speed, Hold, Then Drag, scrolling, gestures, pinch")
check("Touch and Trackpad on a Mac (no Touch Mode)", M.summary(.touch, { var h = all; h.touchMode = false; return h }(), device: "iPad")
      == "Trackpad Speed, Hold, Then Drag, scrolling, gestures, pinch")
check("Keyboard and Dictation", M.summary(.keyboard, all, device: "iPad") 
      == "Text fields, autocorrect, the clipboard, Laptop Keyboard, the Apps list, dictated line breaks, ⌘ shortcuts")
check("Keyboard and Dictation: Laptop Keyboard on an iPhone Duo and an iPad", M.summary(.keyboard, duo, device: "iPhone").contains("Laptop Keyboard")
      && !M.summary(.keyboard, phone, device: "iPhone").contains("Laptop Keyboard") && M.summary(.keyboard, pad, device: "iPad").contains("Laptop Keyboard"))
check("Laptop Keyboard's section stays with the keyboard, on a Duo and an iPad", M.page(of: .laptopKeys) == .keyboard && M.shows(.laptopKeys, duo) && !M.shows(.laptopKeys, phone)
      && M.shows(.laptopKeys, pad) && !Row.laptopKeys.macs)
// Start in Full Screen and Shake to Show Controls are Picture and Display's again (Noah, 2026-12-27): nothing of full screen here.
check("Bar and Keys", M.summary(.bar, all, device: "iPhone") == "Your keys, arrow keys, function keys, the Sound key, modifier keys, the Aa button, thumbnails"
      && M.summary(.bar, pad, device: "iPad") == "Your keys, function keys, the Sound key, modifier keys, the Aa button, thumbnails"
      && M.page(of: .startInFullScreen) == .picture && M.page(of: .shake) == .picture)
check("Keyboard and Dictation on an iPad without the clipboard", M.summary(.keyboard, pad, device: "iPad").hasPrefix("Text fields, autocorrect, the clipboard, Laptop Keyboard, the Apps list")
      && M.summary(.keyboard, { var h = pad; h.clipboard = false; return h }(), device: "iPad")
      == "Text fields, autocorrect, Laptop Keyboard, the Apps list, dictated line breaks")
check("Keyboard for Text Fields on every device and Mac, an older one too", [all, phone, pad, duo, older].allSatisfy { h in
    [Row.textFields, .suggestions].allSatisfy { M.shows($0, h) && !$0.macs && $0.kind == .setting } })
check("Game Controllers", M.summary(.controllers, all, device: "iPad") == "A connected controller, the touch controller")
check("Apple Pencil", M.summary(.pencil, all, device: "iPad") == "Pressure and tilt, Ignore Fingers, smoothing")
check("Apple Pencil, the rows under it hidden", M.summary(.pencil, pad, device: "iPad") == "Pressure and tilt")
check("Files and Photos", M.summary(.files, all, device: "iPad") == "Send and get files and photos, the Sill Folder")
check("Files: sending alone, getting alone", M.summary(.files, { var h = noFiles; h.sendFiles = true; return h }(), device: "iPad") == "Send files and photos"
      && M.summary(.files, { var h = noFiles; h.getFiles = true; return h }(), device: "iPad") == "Get files and photos")
check("Recording", M.summary(.recording, all, device: "iPad") == "Start Recording, its sound"
      && M.summary(.recording, { var h = all; h.macHasSound = false; return h }(), device: "iPad") == "Start Recording")
check("Connection and Security", M.summary(.connection, all, device: "iPhone")
      == "A connection test, direct wireless, away from home, this iPhone’s name, the background, Live Activities, Unlock")
check("Connection and Security, an older Mac and no Unlock", M.summary(.connection, { var h = older; h.unlock = false; return h }(), device: "iPad")
      == "A connection test, this iPad’s name, the background, Live Activities")
check("Look", M.summary(.look, all, device: "iPhone") == "App Icon, Around the Camera, turning sideways, language" && M.summary(.look, phone, device: "iPhone") == "App Icon"
      && M.summary(.look, duo, device: "iPhone") == "Around the Camera, turning sideways")
check("Hide Aa When It Can’t Be Used on every device and Mac, this device's own, with the bar", [all, phone, pad, duo, bare, older].allSatisfy { M.shows(.hideAa, $0) }
      && !Row.hideAa.macs && Row.hideAa.kind == .setting && M.page(of: .hideAa) == .bar)
check("Language only while Sill has more than one (AppLanguage), last on Look, this device's own, the Mac's settings or not", [phone, pad, duo, bare, older].allSatisfy {
      var h = $0; let without = !M.shows(.language, h) && !M.summary(.look, h, device: "iPhone").lowercased().contains("language")
      h.language = true
      return without && M.shows(.language, h) && M.content(.look, h).device.last == .language && M.summary(.look, h, device: "iPhone").lowercased().hasSuffix("language") }
      && !Row.language.macs && Row.language.kind == .setting)
check("Live Activities only where this device has a kind of one", { var h = phone; h.liveActivities = false; return !M.shows(.liveActivities, h) && !M.content(.connection, h).device.contains(.liveActivities) }())
var islandPhone = bare; islandPhone.aroundCamera = true
check("an iPhone with a Dynamic Island: Around the Camera, not the hinge's row", M.shows(.cameraCorner, islandPhone) && !M.shows(.hingeDown, islandPhone)
      && !M.shows(.cameraCorner, phone) && !M.shows(.cameraCorner, pad) && M.summary(.look, islandPhone, device: "iPhone") == "Around the Camera")
check("Hinge Down When Sideways on the Duo alone", M.shows(.hingeDown, duo) && !M.shows(.hingeDown, phone) && !M.shows(.hingeDown, pad))
check("About and Help, the setup in it but on a Mac that runs the iPad app", M.summary(.about, all, device: "iPad") == "The tour, What’s New, setup, the Tip Jar, Sponsors and Contributors"
      && M.summary(.about, { var h = all; h.setup = false; return h }(), device: "iPad") == "The tour, What’s New, the Tip Jar, Sponsors and Contributors" && !M.Here().setup)
check("the Tip Jar only where the App Store sells tips, whatever the Mac, and unsaid where it does not", [phone, pad, duo, bare, older].allSatisfy {
    !M.shows(.tips, $0) && !M.content(.about, $0).device.contains(.tips) } && M.shows(.tips, all) && !Row.tips.macs && !M.Here().tips
      && M.summary(.about, phone, device: "iPhone") == "The tour, What’s New, Sponsors and Contributors")
for p in Page.allCases {
    check("\(p.rawValue): its summary is its words as a line", M.summary(p, all, device: "iPad") == M.line(M.summaryItems(p, all, device: "iPad"))
          && M.summaryItems(p, all, device: "iPad").count > 0)
}
check("a capital first, the rest as it is", M.capitalized("the tour, What’s New") == "The tour, What’s New" && M.capitalized("") == ""
      && M.capitalized("⌘ shortcuts") == "⌘ shortcuts")
for h in [all, phone, pad, duo, older] {
    for p in M.menus(h) where !(p == .sound && !h.macSettings && !h.microphone && !h.camera) {
        check("\(p.rawValue): a summary wherever its menu shows", !M.summary(p, h, device: "iPad").isEmpty)
    }
}

// MARK: - Opening at a row

// Every key the panel took before the menus still lands, on its row's page.
let oldKeys = ["gestures", "sound", "mute", "reverse", "follow", "touch", "speed", "commands", "hold", "typing", "camera",
               "clipboard", "pinch", "clipboardgroup", "pip", "holddrag", "fullscreen", "vdesk", "fill", "bring", "keys", "appicon",
               "recording", "pencil", "files", "thanks", "name", "gamepad", "mic", "stats"]
check("every key from before the menus still taken", oldKeys.allSatisfy { M.anchorKeys.contains($0) && M.anchor($0) != nil })
check("every key listed is taken, and once", M.anchorKeys.allSatisfy { M.anchor($0) != nil } && Set(M.anchorKeys).count == M.anchorKeys.count)
check("an unknown key: nothing", M.anchor("nothing") == nil && M.anchor("") == nil)
for key in M.anchorKeys {
    guard let row = M.anchor(key) else { continue }
    let page = M.startPage(page: nil, scroll: key)
    check("\(key): opens on \(row.rawValue)'s page", page == M.page(of: row) && (page.map { M.rows($0).contains(row) } ?? M.firstScreenRows.contains(row)))
}
let landings: [String: Row] = ["touch": .touchMode, "thanks": .thanks, "tips": .tips, "mic": .microphone, "gamepad": .gameController,
                               "mute": .sendAudio, "pip": .pictureInPicture, "vdesk": .virtualDesktop, "fill": .virtualDisplay, "commands": .keys,
                               "fullscreen": .fullScreen, "name": .name, "files": .sendFiles, "camera": .camera, "typing": .hideThumbnails,
                               "stats": .statsForNerds, "textfields": .textFields, "suggestions": .suggestions, "keys": .rowKeys, "keyrow": .keyRow, "laptop": .laptopKeys, "dictation": .keys, "shake": .shake, "hinge": .hingeDown, "aa": .hideAa, "language": .language, "setup": .tour, "evenmotion": .evenMotion]
for (key, row) in landings { check("\(key) lands on \(row.rawValue)", M.anchor(key) == row) }
check("Full Screen's key: the first screen", M.startPage(page: nil, scroll: "fullscreen") == nil)
check("-SillSettingsPage names a page, and wins", M.startPage(page: "look", scroll: "touch") == .look
      && Page.allCases.allSatisfy { M.startPage(page: $0.rawValue, scroll: nil) == $0 })
check("nothing named: the first screen", M.startPage(page: nil, scroll: nil) == nil && M.startPage(page: "nope", scroll: nil) == nil)

// MARK: - HostSettingsPanel draws what SettingsMenus says

let args = CommandLine.arguments
let panel = (try? String(contentsOfFile: args.count > 1 ? args[1] : "iOSClient/HostSettingsPanel.swift", encoding: .utf8)) ?? ""
let project = (try? String(contentsOfFile: args.count > 2 ? args[2] : "iOSClient/Sill.xcodeproj/project.pbxproj", encoding: .utf8)) ?? ""
let pager = (try? String(contentsOfFile: args.count > 3 ? args[3] : "iOSClient/SettingsPager.swift", encoding: .utf8)) ?? ""
let stream = (try? String(contentsOfFile: args.count > 6 ? args[6] : "iOSClient/StreamScreen.swift", encoding: .utf8)) ?? ""
let recording = (try? String(contentsOfFile: args.count > 4 ? args[4] : "iOSClient/RecordingPolicy.swift", encoding: .utf8)) ?? ""
check("the panel's source read, the pager's and Recording's", panel.count > 10_000 && pager.count > 5_000 && recording.count > 5_000)
// rowView: one case per row, each its own getter behind its own AnyView.
var getters: [String: String] = [:]
let pattern = try! NSRegularExpression(pattern: #"case \.([A-Za-z]+): return AnyView\(([A-Za-z]+)\)"#)
let rowView = panel.range(of: "private func rowView(").flatMap { a in panel.range(of: "\n    }\n", range: a.upperBound..<panel.endIndex).map { String(panel[a.lowerBound..<$0.upperBound]) } } ?? ""
for m in pattern.matches(in: rowView, range: NSRange(rowView.startIndex..., in: rowView)) {
    let r = Range(m.range(at: 1), in: rowView)!, g = Range(m.range(at: 2), in: rowView)!
    getters[String(rowView[r])] = String(rowView[g])
}
check("rowView: a case for every row (\(getters.count) of \(Row.allCases.count))", Set(getters.keys) == Set(Row.allCases.map(\.rawValue)))
check("rowView: a getter of its own for each", Set(getters.values).count == getters.count)
for (row, getter) in getters {
    check("\(row)'s getter \(getter) is there", panel.contains("var \(getter): some View"))
}
check("the parts of one builder are gone (thisDevice1…8, macPart, devicePart)",
      !panel.contains("thisDevice1") && !panel.contains("var macPart") && !panel.contains("var devicePart") && !panel.contains("var thisDevice:"))
check("the screen's rows come from SettingsMenus", panel.contains("let content = deep?.content ?? page.map { SettingsMenus.content($0, here) } ?? SettingsMenus.firstScreen(here)"))
check("Disconnect on the first screen alone", panel.contains("let foot = page == nil") && panel.contains("if foot {\n            withDisconnect("))
check("on two pages side by side, each page's rows SettingsMenus' too, in one list, Disconnect under the first alone",
      panel.contains("let leaves = SettingsMenus.leaves(page, deep), level = leaves.count - 2")
      && panel.contains("let list = SettingsMenus.rows(leaf, here)") && panel.contains("rowsWithFoot(leaf == .first, footBottom:")
      && panel.contains("way: SettingsMenus.back(leaves), hint: SettingsMenus.backHint(leaves)")
      && panel.contains("motion: pageMotion, held: keyRowShown ? nil : heldPull,\n                            covered: keyRowShown || tourRun != nil, back: goBack) { shows in"))
check("in one list the Mac's rows, then this device's", panel.contains("                        rows(content.mac)\n                        rows(content.device)\n"))
check("no two parts by hand anywhere in the panel", !panel.contains("aroundFold"))
check("the search over the list of menus on two pages, under the header in one list, what it finds in the list's place, no Disconnect with it",
      panel.contains("if leaf == .menus { searchField.inColumn(") && panel.contains("            if leaf == .menus, finds {\n                results(l, column: column,")
      && panel.components(separatedBy: "if foot { searchField.inColumn(").count == 2 && panel.components(separatedBy: "if foot, finds {\n").count == 2)
check("the harness's keys through SettingsMenus", panel.contains("UserDefaults.standard.string(forKey: \"SillSettingsScroll\").flatMap(SettingsMenus.anchor)")
      && panel.contains("SettingsMenus.startPage(page: UserDefaults.standard.string(forKey: \"SillSettingsPage\")"))
check("the Tip Jar's row: the panel asks the App Store's side as Settings opens", panel.contains("h.tips = tipStore.offered") && panel.contains("tipStore.settingsOpened()"))
check("the menus card from SettingsMenus, with each summary where the look has them (SettingsLook)", panel.contains("let shown = SettingsMenus.menus(h)")
      && panel.contains("ForEach(look.cards(shown), id: \\.self) { card in")
      && panel.contains("MenuRow(title: p.title, lines: look.lines(SettingsMenus.summaryItems(p, h, device: device))) { open(p) }"))
check("Share Camera on: Camera: Front | Back, then Mirror Camera, off unless turned on, told to the camera, its line last",
      panel.contains("                if cameraRowsUnder {\n                    RowDivider()\n                    one(.cameraPosition)\n                    RowDivider()\n                    one(.cameraMirror)\n                }\n")
      && panel.contains("private var cameraRowsUnder: Bool { cameraShared && cameraRow == .enabled }")
      && panel.contains("case .cameraMirror: return AnyView(cameraMirrorRow)")
      && panel.contains("@AppStorage(StreamClient.cameraMirroredKey) private var cameraMirrored = CameraPolicy.mirrorDefaultOn")
      && panel.contains("Toggle(isOn: $cameraMirrored) {\n            RowName(CameraPolicy.Copy.mirror)")
      && panel.contains(".onChange(of: cameraMirrored) { _, _ in\n            client.noteAction()\n            client.cameraMirrorChanged()")
      && panel.contains("            if cameraRowsUnder {\n                Footnote(text: CameraPolicy.Copy.mirrorFootnote(mac: mac))"))
check("Recording's footnote names Send Audio's menu as it is called",
      recording.contains("turn on Send Audio under \(M.page(of: .sendAudio)?.title ?? "?").\"") && !recording.contains("Sound and Microphone"))
check("each group of rows one view, known by its Row, for the harness's scroll and its place", panel.contains("VStack(alignment: .leading, spacing: 0) { rowView(row) }")
      && panel.contains("                .id(row)\n"))
check("a page's way back: the button, ⌘[, the swipe in, VoiceOver's escape",
      panel.contains("back: goBack) { doneButton }") && panel.contains("if let top = deep.last {\n            if top == .test { client.connectionTester.stop() }") && pager.components(separatedBy: "Button(action: back)").count == 2
      && pager.contains(".keyboardShortcut(\"[\", modifiers: .command)")
      && pager.contains(".background(SettingsBackSwipe(active: open && !covered, moved:") && panel.contains("motion: pageMotion, back: goBack, held:")
      && panel.contains(".accessibilityAction(.escape) { if page != nil, !showsConnection { goBack() } else { escape() } }")
      && panel.contains("if showsConnection { closeConnection() } else if addingFavorites { closeAdding() } else if seeking, !sought.isEmpty { sought = \"\" } else { close() }")
      && panel.contains("Button(action: { addingFavorites ? closeAdding() : close() }) {\n            Text(\"Done\")"))
check("the connection's card closes before anything under it: VoiceOver's escape, Esc", panel.contains(".background(EscapeKey(action: escape))")
      && panel.contains("private func escape() {\n        if showsConnection { closeConnection() } else"))

// MARK: - The swipe back

/// A stroke, its places from its landing, until UIKit's pan would begin (10 pt from the landing) or it is refused: whether it begins.
func begins(from x: Double, inset: Double = 0, alone: Bool = true, by step: (x: Double, y: Double), rests: Int = 0, first: [(Double, Double)] = []) -> Bool {
    var drag = SettingsBackDrag()
    guard drag.landed(x: x, y: 300, inset: inset, alone: alone) else { return false }
    for _ in 0..<rests { guard drag.moved(x: x, y: 300) else { return false } }
    for p in first { guard drag.moved(x: x + p.0, y: 300 + p.1) else { return false } }
    let from = first.last ?? (0, 0)
    for i in 1...200 {
        let dx = from.0 + step.x * Double(i), dy = from.1 + step.y * Double(i)
        guard drag.moved(x: x + dx, y: 300 + dy) else { return false }
        if (dx * dx + dy * dy).squareRoot() >= 10 { return drag.begins }
    }
    return false
}
for speed in [0.25, 1, 3, 9.9, 10, 40] {
    check("a finger from the edge, \(speed) pt a sample, goes back", begins(from: 3, by: (speed, 0)))
}
for x in [0.0, 5, 14.5, 20, 24] { check("landed \(x) pt in, on the band", begins(from: x, by: (2, 0.3))) }
for x in [24.5, 40, 200] { check("landed \(x) pt in, off it: the rows'", !begins(from: x, by: (2, 0))) }
check("the band as wide as the safe area at that edge (the Duo's cover, 84 pt)", begins(from: 84, inset: 84, by: (2, 0)) && !begins(from: 85, inset: 84, by: (2, 0)))
for slant in [0.0, 20, 40, 44, 46, 60, 90, 135, 180] {
    let a = slant * Double.pi / 180
    for up in [1.0, -1] {
        for speed in [0.2, 1, 6, 12] {
            check("\(slant)° \(up > 0 ? "down" : "up") at \(speed) pt a sample: \(slant < 45 ? "back" : "the rows' own")",
                  begins(from: 6, by: (cos(a) * speed, up * sin(a) * speed)) == (slant < 45))
        }
    }
}
check("a finger that rests at the edge first may still go back", begins(from: 6, by: (1, 0), rests: 300))
check("a scroll that turns toward the middle stays a scroll", !begins(from: 6, by: (3, 0), first: [(0, 4), (0, 9)]))
check("beside another finger, none", !begins(from: 6, alone: false, by: (3, 0)))
var pair = SettingsBackDrag()
check("a second finger ends it", pair.landed(x: 6, y: 300, inset: 0, alone: true) && !pair.another() && !pair.moved(x: 30, y: 300) && !pair.begins)
check("nothing begins at the landing", { var d = SettingsBackDrag(); return !d.begins && d.landed(x: 6, y: 300, inset: 0, alone: true) && !d.begins }())
for width in [200.0, 390, 744, 1133] {
    let far = min(width / 3, 80)
    check("\(width) pt wide: past \(Int(far)) pt it goes back, short of it not", SettingsBackDrag.goesBack(travel: far + 1, velocity: 0, width: width)
          && !SettingsBackDrag.goesBack(travel: far - 1, velocity: 0, width: width))
    check("\(width) pt wide: a flick goes back, one toward the edge never", SettingsBackDrag.goesBack(travel: 15, velocity: 500, width: width)
          && !SettingsBackDrag.goesBack(travel: far + 40, velocity: -400, width: width))
    check("\(width) pt wide: the page with the finger, and no further", SettingsBackDrag.drawn(travel: width / 4, width: width) == 0.25
          && SettingsBackDrag.drawn(travel: -9, width: width) == 0 && SettingsBackDrag.drawn(travel: width * 2, width: width) == 1)
}
// A slider at its least stands at the start of its row: clear of the band, so the swipe never takes it.
check("no row's own control stands in the band", panel.contains("minHeight: 44, alignment: .leading).padding(.horizontal, 14)")
      && Double(SettingsPane.margin) + 14 > EdgeSwipe.band)
let swipe = (try? String(contentsOfFile: args.count > 5 ? args[5] : "iOSClient/SettingsBackSwipe.swift", encoding: .utf8)) ?? ""
check("the pan asks that rule, told of the finger and not of the pan's travel", swipe.contains("return !sheet && pan.drag.begins")
      && swipe.contains("if !drag.moved(x: edge.x(at.x), y: Double(at.y)) { state = .failed; break }\n            }\n        }\n        super.touchesMoved(touches, with: event)")
      && swipe.contains("landing = touch.location(in: view)") && swipe.components(separatedBy: "translation(in:").count == 2)
check("and at the lift, and draws the page by it", swipe.contains("let goes = SettingsBackDrag.goesBack(travel: travel, velocity: velocity, width: width)")
      && swipe.contains("if goes { back() } else { settle() }") && swipe.components(separatedBy: "moved(SettingsBackDrag.drawn(travel: travel, width: width))").count == 3)
check("the swipe in holds nothing back", swipe.contains("pan.cancelsTouchesInView = false")
      && swipe.contains("shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {\n            true"))
check("a finger's stroke, once a swipe, is nothing else", swipe.contains("                takeStroke(from: pan, in: view)\n") && swipe.contains("other.isEnabled = false\n                    other.isEnabled = true"))
check("a stroke starts afresh", swipe.contains("        drag = SettingsBackDrag()\n        finger = nil\n"))
// Connection Test's own pagers: the way back, and the harness's held finger, as the first screen's pager has them. On its own
// line since 2026-12-25: beside `back:` it made the first pager's words stand twice, and the mutant that takes its way back
// away (G12) was no longer applied.
check("Connection Test's pages are given the way back too", panel.contains("motion: pageMotion, back: goBack,\n                                  held: heldPull, nests: nests, covered: deep.count > i + 1))")
      && panel.components(separatedBy: "motion: pageMotion, back: goBack, held: heldPull").count == 2)
check("the key row's editor over Bar and Keys in one list, over both pages where there are two, each way back its own",
      panel.contains("SettingsPager(page: keyRowPage, first: AnyView(spanned(l, page)), over: keyRowEditor(l),")
      && panel.contains("SettingsPager(page: keyRowPage, first: AnyView(book(l)), over: keyRowEditor(l),") && panel.contains("nests: true, covered: tourRun != nil, moves: true)")
      && panel.components(separatedBy: "motion: pageMotion, back: goBack, held: keyRowShown ? heldPull : nil").count == 3
      && panel.contains("withAnimation(pageMotion) { page = .bar; deep = []; keyRowShown = true }"))

check("Settings opens on its first screen (no page stored anywhere)", panel.contains("@State private var page: SettingsMenus.Page? = HostSettingsPanel.pageAtStart")
      && panel.contains("#else\n        return nil\n        #endif\n    }\n\n") && !panel.contains("@AppStorage(\"Sill.settingsPage"))
check("Stats for Nerds' switch, its .onChange and its footnote as the test build has them",
      panel.contains("Toggle(isOn: $statsForNerds) {\n            RowName(StatsForNerds.Copy.title).foregroundStyle(Palette.text)")
      && panel.contains(".onChange(of: statsForNerds) { _, _ in client.noteAction() }")
      && panel.contains("Footnote(text: StatsForNerds.Copy.footnote(device: device))"))
check("Touch Mode: the chosen mode's badge after its title and no line under its choices; what to do when touches stop under its footnote, in every mode, with a Mac that offers Native Touch",
      panel.contains("badge: TouchModeBadge(mode: touchMode, choices: TouchMode.choices(mac: client.hostNativeTouch), mac: mac))") && !panel.contains("TouchModeBadgeRow")
      && panel.contains("                .opacity(choice == mode ? 1 : 0)\n")
      && panel.contains("            if TouchMode.offersNative(client.hostNativeTouch) { Footnote(text: TouchMode.whenTouchesStop, top: 0) }\n")
      && panel.contains("if choice == .direct { RecommendedBadge(text: choice.badge ?? \"\") } else { ExperimentalBadge(text: choice.badge ?? \"\") }"))
check("the badge read with the title by VoiceOver, never cut by large text",
      panel.contains(".accessibilityLabel([String(localized: \"Touch Mode\"), mode.badge].compactMap { $0 }.joined(separator: \", \"))\n        .accessibilityHint(TouchMode.whyHint)\n        .accessibilityFocused($heard)\n        .accessibilityHidden(mode.badge == nil)\n")
      && panel.contains("RowTitle(title: title, since: since).accessibilityHidden(true)")
      && panel.contains("                        HStack(spacing: 8) { name; badge }.fixedSize()\n                        VStack(alignment: .leading, spacing: 4) { name; badge }\n")
      && panel.contains("                BadgedTitle(title: title, since: since, badge: badge, stacks: true)\n"))
check("a tap on the badge opens why, for the mode chosen and this Mac, and Trackpad's empty place opens nothing",
      panel.contains("        Button { open = true } label: {\n            ZStack(alignment: .leading) {\n                ForEach(choices.filter { $0.badge != nil }")
      && panel.contains("guard open, let why = mode.why(mac: mac) else { return nil }") && panel.contains(".allowsHitTesting(mode.badge != nil)")
      && panel.contains(".onChange(of: mode) { open = false }"))
check("the card is the pane's own, over every row, never a system popover; it closes by its X, a tap beside it, Esc and VoiceOver's escape",
      panel.contains(".overlayPreferenceValue(BadgeWhy.Key.self, alignment: .topLeading) { AnyView(BadgeCardPlace(why: $0, layout: layout)) }") && !panel.contains(".popover(")
      && panel.contains(".noticeCard(largest: .accessibility3, ground: 1, close: why.close, label: TouchMode.whyClose)") && panel.contains(".onTapGesture(perform: why.close)")
      && panel.contains(".background(EscapeKey(action: why.close))") && panel.contains(".accessibilityAction(.escape, why.close)"))
check("the card is placed by the badge right to left too", panel.contains("badge: layout.onScreen(space[why.badge])"))
check("Hide Aa When It Can’t Be Used: its switch, its words", panel.contains("@AppStorage(AaButton.key) private var hidesAa = AaButton.defaultOn")
      && panel.contains("Toggle(isOn: $hidesAa) {\n            RowName(AaButton.Copy.title).foregroundStyle(Palette.text)")
      && panel.contains("Footnote(text: AaButton.Copy.footnote)"))
check("the bar reads that switch as Settings does: the same key, the same default",
      stream.contains("@AppStorage(AaButton.key) private var hidesAa = AaButton.defaultOn")
      && stream.contains("AaButton.inBar(hides: hidesAa, use: client.aaUse, held: aaHeld, rulerOpen: scaleOpen)"))
check("Even Motion's switch, its words, the pictures told at once",
      panel.contains("Toggle(isOn: $evenMotion) {\n            RowName(EvenMotion.title).foregroundStyle(Palette.text)")
      && panel.contains(".onChange(of: evenMotion) { _, on in\n            FrameClock.setEven(on)")
      && panel.contains("Footnote(text: EvenMotion.footnote).accessibilityLabel(EvenMotion.footnoteSpoken)")
      && panel.contains("h.fastScreen = offersHighFrameRateAway\n")
      && panel.contains("_ = frameRateRevision\n        return EvenMotion.offered(screen: StreamClient.screenMaximumFPS())"))
// The iOS 27.3 crash: the 16 MB main-thread stack in both configurations.
check("the app's main thread keeps its 16 MB stack in Debug and Release",
      project.components(separatedBy: "\"-Wl,-stack_size,0x1000000\",").count == 3)

print("\(passes) passed, \(fails) failed")
exit(fails == 0 ? 0 : 1)
