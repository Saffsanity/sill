// Favorites on Settings' first screen (docs/settings-pane-plan.md, "Favorites"; Noah, 2026-12-25: "a favorites list that starts
// empty with a button that says add a favorite … a search menu pops up. You search for the thing you want to favorite, you click it,
// and it gets added … as many favorites as you want … a button that allows you to rearrange them and delete them").
// SettingsMenus.Setting and SettingsFavorites from iOSClient/SettingsFavorites.swift, SettingsSearch from
// iOSClient/SettingsSearch.swift; then HostSettingsPanel.swift, SettingsFavoritesView.swift and SettingsSearchView.swift (the three
// arguments) as text.
//   swiftc -O iOSClient/SettingsMenus.swift iOSClient/SettingsFavorites.swift iOSClient/SettingsSearch.swift Tests/checks/settings-favorites/main.swift -o .build/checks/settings-favorites/check
import CoreGraphics
import Foundation

typealias M = SettingsMenus
typealias Setting = SettingsMenus.Setting
typealias Row = SettingsMenus.Row
typealias Page = SettingsMenus.Page
typealias List = SettingsFavorites
var fails = 0, passes = 0
func check(_ name: String, _ ok: Bool) { if !ok { fails += 1; print("FAIL", name) } else { passes += 1; print("ok  ", name) } }

// MARK: - The names, for good

// Every name a released Sill has kept favorites by. A new setting adds its own; none is ever taken out or changed. One whose row
// is gone from Settings moves to `gone`, so that no other setting is ever given it.
let names: Set<String> = [
    "quality", "resolution", "frameRate", "fullScreen",
    "virtualDisplay", "fillPicture", "virtualDesktop", "virtualDesktopApps", "hdr", "prioritizeSpeed", "startOnVirtual", "bringWindows",
    "fillDesktop", "smoothing", "evenMotion", "largerPicture", "startInFullScreen", "shake", "pictureInPicture", "statsForNerds",
    "sendAudio", "mute", "camera", "cameraPosition", "cameraMirror", "microphone",
    "touchMode", "trackpadSpeed", "holdThenDrag", "reverseScrolling", "followPointer", "thumbnailHold", "gestures", "pinch", "rotate",
    "textFields", "suggestions", "hideThumbnails", "clipboard", "pasteRightAway", "clipboardImages", "paste", "laptopKeyboard", "laptopFlat", "creaseStrip", "swipeToType", "wordSuggestions", "arrowKeys", "functionKeys",
    "standardFunctionKeys", "soundKey", "appsKeyboard", "holdToLock", "dictatedLineBreaks", "macKeyCommands", "optionAsCommand", "capsLock",
    "gameController", "touchController", "controllerTrackpad", "combineControllers", "pencil", "pencilIgnoresFingers", "pencilSmoothing", "pencilOutline",
    "sendFiles", "sendPhotos", "getFiles", "askBeforeReceiving", "savePhotos", "syncFolder", "syncNotices", "syncOwnNotices",
    "recording", "recordSound", "connectionTest", "directWireless", "pairDevice", "highFrameRateAway", "startOnLastWindow", "name", "keepInBackground",
    "liveActivities", "unlock", "appIcon", "cameraCorner", "hingeDown", "hideAa", "language", "tour", "settingsTour", "whatsNew", "setUpAgain", "tips", "thanks",
    "keyRow",
]
let gone: Set<String> = []
let now = Setting.allCases.map(\.rawValue)
check("every setting by the name it was released with", Set(now) == names.subtracting(gone))
check("no two with one name, none with a name that went", Set(now).count == now.count && Set(now).isDisjoint(with: gone))
check("a name is letters alone, so a comma parts two", now.allSatisfy { !$0.isEmpty && $0.allSatisfy(\.isLetter) })
check("where they are kept", List.key == "Sill.settingsFavorites")
// Known by its group's name: that group's.
for s in Setting.allCases { if let row = Row(rawValue: s.rawValue) { check("\(s.rawValue): in the group of its name", s.row == row) } }

// MARK: - Every row of a menu's

for page in Page.allCases {
    let rows = M.rows(page).filter { $0.kind == .setting }
    for row in rows { check("\(row.rawValue): a setting for its row", Setting.allCases.contains { $0.row == row }) }
    check("\(page.rawValue): its settings in its rows' order",
          Setting.allCases.filter { $0.menu == page }.map(\.row).reduce(into: [Row]()) { if $0.last != $1 { $0.append($1) } } == rows)
}
check("the first screen's own are never favorites, every other setting can be",
      Setting.allCases.filter { !$0.canBeFavorite } == [.quality, .resolution, .frameRate, .fullScreen])
check("App Icon and Around the Camera open their pictures", Setting.allCases.filter(\.pictures) == [.appIcon, .cameraCorner])
check("three betas", Setting.allCases.filter(\.beta) == [.sendAudio, .camera, .microphone])

// Bar and Keys (2026-12-27) took eight settings of other pages' and made none of them another: a favorite kept before it is the same
// setting, and its row and a search's open it there. Laptop Keyboard's five are the keyboard's and stayed;
// Start in Full Screen and Shake to Show Controls went back to Picture and Display the same day (Noah).
let moved = "arrowKeys,functionKeys,standardFunctionKeys,soundKey,holdToLock,hideAa,thumbnailHold,hideThumbnails"
check("favorites kept before Bar and Keys: every one still there, each on it", List(stored: moved).shown { _ in true }.map(\.rawValue) == List(stored: moved).names
      && List(stored: moved).shown { _ in true }.allSatisfy { $0.menu == .bar } && Setting.allCases.filter { $0.menu == .bar }.count == 9)
check("Start in Full Screen and Shake to Show Controls: Picture and Display's, a favorite kept before too",
      List(stored: "startInFullScreen,shake").shown { _ in true } == [.startInFullScreen, .shake] && [Setting.startInFullScreen, .shake].allSatisfy { $0.menu == .picture })
check("Laptop Keyboard, Use When Open Flat, Controls in the Crease, Swipe to Type and Word Suggestions stay with the keyboard, together",
      [Setting.laptopKeyboard, .laptopFlat, .creaseStrip, .swipeToType, .wordSuggestions].allSatisfy { $0.menu == .keyboard && $0.row == .laptopKeys }
      && Setting.allCases.filter { $0.row == .laptopKeys }.count == 5)

// MARK: - What shows here

var all = M.Here()
all.macSettings = true; all.virtualDesktop = true; all.hdr = true; all.directWireless = true; all.awayFromHome = true; all.macHasSound = true
all.microphone = true; all.iPad = true; all.pencilRowsUnder = true; all.pictureInPicture = true; all.largerPicture = true
all.hideThumbnails = true; all.arrowKeys = true; all.macKeyCommands = true; all.touchMode = true; all.clipboard = true
all.sendFiles = true; all.getFiles = true; all.syncFolder = true; all.camera = true; all.unlock = true; all.fullScreen = true
all.appIcon = true; all.duo = true; all.laptopKeyboard = true; all.aroundCamera = true; all.fastScreen = true; all.language = true
all.fillPicture = true; all.virtualDesktopApps = true; all.fillDesktop = true; all.cameraRowsUnder = true; all.rotate = true
all.clipboardRowsUnder = true; all.clipboardImages = true; all.standardFunctionKeys = true; all.optionAsCommand = true; all.capsLock = true
all.remembersWindows = true; all.syncNotices = true; all.syncOwnNotices = true; all.pairsHere = true; all.controllerTrackpad = true; all.laptopKeyboardRowsUnder = true; all.tips = true; all.setup = true; all.liveActivities = true
check("everything: every setting", M.settings(all) == Setting.allCases)
/// What goes with one thing of the Mac's or the device's.
func without(_ change: (inout M.Here) -> Void) -> Set<Setting> { var h = all; change(&h); return Set(Setting.allCases).subtracting(M.settings(h)) }
let goes: [(String, Set<Setting>, Set<Setting>)] = [
    ("Fill the Picture", without { $0.fillPicture = false }, [.fillPicture]),
    ("Open Apps on the Virtual Desktop", without { $0.virtualDesktopApps = false }, [.virtualDesktopApps]),
    ("the Virtual Desktop", without { $0.virtualDesktop = false }, [.virtualDesktop, .virtualDesktopApps, .startOnVirtual]),
    ("Bring Windows' second", without { $0.fillDesktop = false }, [.fillDesktop]),
    ("the Mac's sound", without { $0.macHasSound = false }, [.mute, .recordSound]),
    ("the camera's two", without { $0.cameraRowsUnder = false }, [.cameraPosition, .cameraMirror]),
    ("the camera", without { $0.camera = false }, [.camera, .cameraPosition, .cameraMirror]),
    ("Rotate", without { $0.rotate = false }, [.rotate]),
    ("a build that remembers no windows", without { $0.remembersWindows = false }, [.startOnLastWindow]),
    ("Share Clipboard off", without { $0.clipboardRowsUnder = false }, [.pasteRightAway, .clipboardImages, .paste]),
    ("images", without { $0.clipboardImages = false }, [.clipboardImages]),
    ("the arrows", without { $0.arrowKeys = false }, [.arrowKeys]),
    ("Standard Function Keys", without { $0.standardFunctionKeys = false }, [.standardFunctionKeys]),
    ("not on a Mac", without { $0.macKeyCommands = false }, [.macKeyCommands]),
    ("no hardware keyboard", without { $0.optionAsCommand = false; $0.capsLock = false }, [.optionAsCommand, .capsLock]),
    ("Caps Lock on a Mac", without { $0.capsLock = false }, [.capsLock]),
    ("the Pencil's three", without { $0.pencilRowsUnder = false }, [.pencilIgnoresFingers, .pencilSmoothing, .pencilOutline]),
    ("an iPhone", without { $0.iPad = false }, [.pencil, .pencilIgnoresFingers, .pencilSmoothing, .pencilOutline]),
    ("Touch Controller off", without { $0.controllerTrackpad = false }, [.controllerTrackpad]),
    ("the folder's notices", without { $0.syncNotices = false }, [.syncNotices, .syncOwnNotices]),
    ("this device's own among them", without { $0.syncOwnNotices = false }, [.syncOwnNotices]),
    ("paired", without { $0.pairsHere = false }, [.pairDevice]),
    ("another device than the Duo, no Dynamic Island", without { $0.duo = false; $0.aroundCamera = false }, [.cameraCorner, .hingeDown, .laptopFlat]),
    ("an iPhone with a Dynamic Island", without { $0.duo = false }, [.hingeDown, .laptopFlat]),
    ("neither a Duo nor an iPad", without { $0.laptopKeyboard = false }, [.laptopKeyboard, .laptopFlat, .creaseStrip, .swipeToType, .wordSuggestions]),
    ("Laptop Keyboard off", without { $0.laptopKeyboardRowsUnder = false }, [.laptopFlat, .creaseStrip, .swipeToType, .wordSuggestions]),
    ("no kind of Live Activity here", without { $0.liveActivities = false }, [.liveActivities]),
    ("no tips on sale here", without { $0.tips = false }, [.tips]),
    ("the iPad app on a Mac: no first-time setup", without { $0.setup = false }, [.setUpAgain]),
]
for (what, went, expected) in goes { check("\(what): \(expected.map(\.rawValue).sorted().joined(separator: ", ")) alone go", went == expected) }
var older = M.Here(); older.macSettings = false
check("a Mac whose settings have not come: none of its settings", M.settings(older).allSatisfy { !$0.row.macs })

// MARK: - The list

func list(_ stored: String) -> List { List(stored: stored) }
let anywhere: (Setting) -> Bool = { _ in true }
check("it starts empty", list("").names.isEmpty && list("").shown(anywhere).isEmpty && list("").stored == "")
var three = list("")
for s in [Setting.touchMode, .mute, .appIcon] { three.toggle(s) }
check("one added goes to the end", three.shown(anywhere) == [.touchMode, .mute, .appIcon] && three.stored == "touchMode,mute,appIcon")
check("kept and read again the same", list(three.stored) == three)
var two = three; two.toggle(.mute)
check("picked again it is out, the rest as they were", two.shown(anywhere) == [.touchMode, .appIcon] && !two.contains(.mute) && two.contains(.appIcon))
var long = list("")
for s in Setting.allCases { long.toggle(s) }
check("as long as the person wants: every setting there is but the first screen's", long.shown(anywhere) == Setting.allCases.filter(\.canBeFavorite)
      && long.names.count == names.count - 4)
check("never one of the first screen's own", list("quality,mute,fullScreen").shown(anywhere) == [.mute])
check("a name twice, a blank, a space: once", list("mute,,mute, touchMode ,").names == ["mute", "touchMode"])
// Not there now: not shown, its place kept.
let here = list("touchMode,rotate,mute,cameraCorner,appIcon")
check("a setting without a row here is not shown", here.shown { $0 != .rotate && $0 != .cameraCorner } == [.touchMode, .mute, .appIcon])
check("and is there again in its place when its row is", here.shown(anywhere) == [.touchMode, .rotate, .mute, .cameraCorner, .appIcon])
var turned = here; turned.order([.appIcon, .touchMode, .mute])
check("rearranged, what is not shown keeps its place", turned.names == ["appIcon", "rotate", "touchMode", "cameraCorner", "mute"])
var future = list("fromTheFuture,mute,another,touchMode")
check("a name this Sill does not know is not shown", future.shown(anywhere) == [.mute, .touchMode])
future.toggle(.appIcon); future.toggle(.mute); future.order([.appIcon, .touchMode])
check("and is kept, whatever is done to the rest", future.names == ["fromTheFuture", "another", "appIcon", "touchMode"]
      && future.stored == "fromTheFuture,another,appIcon,touchMode")
var odd = here; odd.order([.appIcon, .mute, .mute]); check("an order with one twice changes nothing", odd == here)
odd.order([.microphone, .appIcon]); check("nor one with a setting that is no favorite", odd == here)
check("one moved down and up, the others closing up", List.moved([.mute, .pinch, .hdr, .tour], from: 0, to: 2) == [.pinch, .hdr, .mute, .tour]
      && List.moved([.mute, .pinch, .hdr, .tour], from: 3, to: 1) == [.mute, .tour, .pinch, .hdr] && List.moved([.mute], from: 0, to: 1) == [.mute])

// MARK: - The drag

func carried(_ by: CGFloat, from: Int = 2, of count: Int = 5, height: CGFloat = 44) -> FavoriteDrag { FavoriteDrag(from: from, heights: Array(repeating: height, count: count), by: by) }
check("taken, it is where it was", carried(0).to == 2 && carried(0).offset == 0 && (0..<5).allSatisfy { carried(0).aside($0) == 0 })
check("past the middle of the next it takes its place", carried(21).to == 2 && carried(23).to == 3 && carried(-23).to == 1 && carried(67).to == 4)
check("those it passes make room, the others stay", (0..<5).map { carried(88).aside($0) } == [0, 0, 0, -44, -44] && (0..<5).map { carried(-88).aside($0) } == [44, 44, 0, 0, 0])
check("past an end it gives a little and is the last or the first", carried(900).offset == 94 && carried(900).to == 4 && carried(-900).offset == -94 && carried(-900).to == 0)
check("a line between any two of the others, none beside the place it is over", (0..<5).map { carried(0).line(over: $0) } == [false, true, false, false, true]
      && (0..<5).map { carried(88).line(over: $0) } == [false, true, false, true, true] && (0..<5).map { carried(-88).line(over: $0) } == [false, true, false, true, true]
      && (0..<5).map { carried(88, from: 0).line(over: $0) } == [false, false, true, false, true])
check("let go, it lands on its place", carried(60).landing == 44 && carried(900).landing == 88 && carried(10).landing == 0)
for by in stride(from: CGFloat(-200), through: 200, by: 7) {
    let d = carried(by), order = List.moved([.mute, .pinch, .hdr, .tour, .thanks], from: d.from, to: d.to)
    // What is drawn as it lands is the new order laid out, so nothing jumps.
    let before: [Setting] = [.mute, .pinch, .hdr, .tour, .thanks]
    check("carried \(by): the new order stands where it was drawn", before.enumerated().allSatisfy { i, s in
        CGFloat(i) * 44 + (i == d.from ? d.landing : d.aside(i)) == CGFloat(order.firstIndex(of: s)!) * 44 })
}
// Rows of several heights (the largest type, a name with its Beta tag): the place is by the rows it passes, not by its own height.
for from in 0..<5 {
    for by in stride(from: CGFloat(-330), through: 330, by: 7) {
        let tall: [CGFloat] = [44, 60, 52, 90, 44], d = FavoriteDrag(from: from, heights: tall, by: by)
        let order = List.moved([.mute, .pinch, .hdr, .tour, .thanks], from: d.from, to: d.to), before: [Setting] = [.mute, .pinch, .hdr, .tour, .thanks]
        func top(_ s: Setting) -> CGFloat { order[..<order.firstIndex(of: s)!].reduce(0) { $0 + tall[before.firstIndex(of: $1)!] } }
        check("row \(from) of several heights carried \(by): the new order stands where it was drawn", before.enumerated().allSatisfy { i, s in
            tall[..<i].reduce(0, +) + (i == from ? d.landing : d.aside(i)) == top(s) })
    }
}
let tall = FavoriteDrag(from: 1, heights: [44, 60, 90, 44])
check("half of the row it passes is its way there, tall or not", { var d = tall; d.by = 44; let a = d.to; d.by = 46; let b = d.to; d.by = -21; let c = d.to; d.by = -23
    return a == 1 && b == 2 && c == 1 && d.to == 0 }() && tall.reach == (44, 134))
check("no rows, no place", carried(50, from: 0, of: 0).to == 0 && carried(50, height: 0).offset == 0)
func speed(_ y: CGFloat, taken: CGFloat = 200, room: CGFloat = 400) -> CGFloat { FavoriteDrag.scroll(at: y, taken: taken, room: room) }
let speeds = stride(from: CGFloat(0), through: 400, by: 10).map { speed($0) }
check("the page goes along near its ends alone, faster nearer them", speeds.first == -FavoriteDrag.fastest && speeds.last == FavoriteDrag.fastest
      && speeds == speeds.sorted() && speed(200) == 0 && speed(89) == 0 && speed(351) == 0 && speed(380) > 0)
check("no room, no scrolling", speed(10, room: 0) == 0 && speed(10, room: 30) == 0)
check("a row taken near an end: the page rests until the finger goes on toward that end", speed(366, taken: 366) == 0 && speed(362, taken: 366) == 0
      && speed(372, taken: 366) == 0 && speed(300, taken: 366) == 0 && speed(380, taken: 366) > 0
      && speed(60, taken: 60) == 0 && speed(66, taken: 60) == 0 && speed(54, taken: 60) == 0 && speed(45, taken: 60) < 0)
/// A finger that takes a row at `y` of a page 400 pt high, rests, goes on to `to` at 150 pt a second and rests there, the page scrolling
/// as the handle has it: how far the page went, and whether the row was at every refresh where the finger was among the rows.
func finger(_ d: FavoriteDrag, at y: CGFloat, to: CGFloat, rests: Int = 60, stays: Int = 0, top: CGFloat = FavoriteDrag.heading) -> (drag: FavoriteDrag, page: CGFloat, under: Bool, first: CGFloat?) {
    var d = d, now = y, page: CGFloat = 0, under = true, first: CGFloat?
    let steps = Int(abs(to - y) / 1.25)
    for i in 0..<(rests + steps + stays) {
        if i >= rests { now = i < rests + steps ? now + (to > y ? 1.25 : -1.25) : to }
        page += d.way(1 / 120, at: now, taken: y, grab: 0, room: 400, top: top)
        d.by = now - y + page
        if d.to != d.from, first == nil { first = abs(now - y) }
        if d.by > -d.reach.up, d.by < d.reach.down, d.offset != d.by { under = false }
    }
    return (d, page, under, first)
}
// A row near the page's foot, as most are on the Duo's cover on its side (Noah, 2026-12-25): half a row's way, and it is a place up.
let up = finger(carried(0, from: 4), at: 366, to: 366 - 70)
check("a row taken at the page's foot: each place up is one row of the finger's way", up.page == 0 && up.drag.to == 2 && up.under && (up.first ?? 99) < 24)
let top = finger(carried(0, from: 0), at: 60, to: 130)
check("and the first, taken at its top", top.page == 0 && top.drag.to == 2 && (top.first ?? 99) < 24)
let far = finger(carried(0, from: 1, of: 20), at: 200, to: 390, stays: 600)
check("held near the page's foot, it goes on to the last place, whole in sight, and the page no further", far.drag.to == 19 && far.under
      && far.drag.offset == far.drag.reach.down + FavoriteDrag.give && abs(far.page - (18 * 44 + 22 + 12 - 10 - 190)) < 0.01)
let back = finger(carried(0, from: 18, of: 20), at: 200, to: 50, stays: 600)
check("near its top, to the first, clear of the heading", back.drag.to == 0 && back.under && abs(back.page + (18 * 44 + 12 - 150)) < 0.01)
let large = finger(carried(0, from: 18, of: 20), at: 200, to: 50, stays: 600, top: 72)
check("clear of a taller heading too, with large text", large.drag.to == 0 && abs(large.page + (18 * 44 + 72 + 22 - 200)) < 0.01)
check("a page that has gone as far as the row can takes no step", far.drag.page(9, at: 390, grab: 0, room: 400) < 0.01 && back.drag.page(-9, at: 50, grab: 0, room: 400) > -0.01)
check("where the row was taken off its middle is counted", carried(88).page(100, at: 380, grab: -10, room: 400) == 24 && carried(88).page(100, at: 380, grab: 10, room: 400) == 4)
check("the menu goes when pulled down far, or a little and fast", List.pulledAway(by: 111, speed: 0) && !List.pulledAway(by: 110, speed: 0)
      && List.pulledAway(by: 25, speed: 701) && !List.pulledAway(by: 20, speed: 2000) && !List.pulledAway(by: 60, speed: 300))
check("up it does not go", List.pull(-30) == 0 && List.pull(30) == 30)
// The keyboard (an iPad mini's window on its side): the rows end at one that stands at the foot, a hardware keyboard's bar too,
// whose rest is under the screen; one that floats ends nothing, wherever it is put, nor one that has gone.
let window = CGRect(x: 0, y: 0, width: 1133, height: 744)
check("the rows end where a keyboard at the screen's foot begins", List.keyboardTop(CGRect(x: 0, y: 344, width: 1133, height: 400), in: window) == 344
      && List.keyboardTop(CGRect(x: 0, y: 689, width: 1133, height: 420), in: window) == 689
      && List.keyboardTop(CGRect(x: -200, y: 500, width: 1500, height: 400), in: window) == 500)
check("a keyboard that floats ends nothing, at the top or near the foot; nor one that has gone",
      List.keyboardTop(CGRect(x: 700, y: 60, width: 320, height: 290), in: window) == nil
      && List.keyboardTop(CGRect(x: 40, y: 420, width: 320, height: 290), in: window) == nil
      && List.keyboardTop(CGRect(x: 0, y: 744, width: 1133, height: 400), in: window) == nil && List.keyboardTop(.zero, in: window) == nil)

// MARK: - The search

let mac = SettingsSearch.naming("Noah’s MacBook Pro")       // as the panel puts it into the words
typealias Entry = SettingsSearch.Entry
let entries: [Entry] = [
    Entry(setting: .quality, title: "Quality", choices: ["Low", "Balanced"], notes: ["Applies to every device streaming from \(mac). The stream restarts for a moment."]),
    Entry(setting: .frameRate, title: "Frame Rate", choices: ["30 fps", "60 fps"]),
    Entry(setting: .hdr, title: "Color", choices: ["SDR", "HDR"], notes: ["HDR shows brighter highlights in HDR videos, photos and games."]),
    Entry(setting: .statsForNerds, title: "Stats for Nerds", notes: ["Shows the stream’s figures over the picture: frames a second, round trip."]),
    Entry(setting: .sendAudio, title: "Send Audio", notes: ["Beta. Turn this on to hear what streams on every connected device; \(mac) keeps playing it too."]),
    Entry(setting: .mute, title: "Mute"),
    Entry(setting: .touchMode, title: "Touch Mode", choices: ["Direct Touch", "Trackpad"], notes: ["Direct Touch: tap what you want to click. Trackpad: the whole picture works as \(mac)’s trackpad. Drag two fingers to scroll."]),
    Entry(setting: .trackpadSpeed, title: "Trackpad Speed", notes: ["How far the pointer moves when you drag on the trackpad."]),
    Entry(setting: .reverseScrolling, title: "Reverse Scrolling", notes: ["Turns a finger’s drag and the trackpad’s two-finger scroll around."]),
    Entry(setting: .paste, title: "Paste on \(mac)"),
    Entry(setting: .highFrameRateAway, title: "High Frame Rate Away", notes: ["Away from home, this iPhone asks for up to 120 fps instead of 60."]),
    Entry(setting: .appIcon, title: "App Icon", choices: ["Original", "Sunshine"]),
    Entry(setting: .cameraCorner, title: "Around the Camera"),
    Entry(setting: .whatsNew, title: "What’s New"),
]
let search = SettingsSearch(entries)
func finds(_ typed: String) -> [Setting] { search.hits(typed).map(\.setting) }
func marked(_ text: String, _ typed: String) -> [String] { SettingsSearch.marks(text, typed).map { String(text[$0]) } }
check("nothing typed, nothing found", finds("").isEmpty && finds("  ").isEmpty && finds("…").isEmpty)
check("a name's word by its first letters, small or not", finds("rev") == [.reverseScrolling] && finds("REVERSE") == [.reverseScrolling])
check("names first, then the everyday words, then the menu's name, then the notes", finds("scroll") == [.reverseScrolling, .touchMode]
      && search.hits("scroll").map(\.place) == [.title, .note])
check("mouse, volume: words people have for it", finds("mouse") == [.touchMode, .trackpadSpeed, .reverseScrolling] && finds("volume") == [.sendAudio, .mute])
check("a choice", finds("sunshine") == [.appIcon] && search.hits("sunshine").first?.place == .plain && finds("hdr").first == .hdr)
check("a menu's name finds what is in it", Set(finds("camera micro")) == [.sendAudio, .mute] && search.hits("sound").allSatisfy { $0.place <= .menu })
check("every word typed must be there", finds("trackpad sp") == [.trackpadSpeed] && finds("trackpad pizza").isEmpty && finds("pizza").isEmpty)
check("not the middle of a word", !finds("oll").contains(.reverseScrolling))
check("a note from three letters on", finds("ro").contains(.statsForNerds) == false && finds("rou") == [.statsForNerds])
check("the sentence that matched, where only it did", search.hits("round").first?.line == "Shows the stream’s figures over the picture: frames a second, round trip."
      && search.hits("reverse").first?.line == nil)
check("the Mac's name is no word of a setting's", finds("macbook").isEmpty && finds("noah").isEmpty && finds("paste mac") == [.paste])
check("without its apostrophe or its accent", finds("whats") == [.whatsNew] && finds("pasté") == [.paste])
// A Mac with a short name: its letters are in many words, and only where they stand as its name are they the Mac's.
let m = SettingsSearch.naming("M"), desktop = SettingsSearch.naming("Desktop")
let short = SettingsSearch([Entry(setting: .mute, title: "Mute"), Entry(setting: .cameraMirror, title: "Mirror Camera", notes: ["What \(m) sees is turned left to right."]),
                            Entry(setting: .paste, title: "Paste on \(m)")])
check("a Mac's short name is no part of a longer word: its settings are still found by their names", short.hits("mute").map(\.setting) == [.mute]
      && short.hits("mirror").map(\.setting) == [.cameraMirror] && short.hits("paste mac").map(\.setting) == [.paste] && short.hits("sees").map(\.setting) == [.cameraMirror])
check("nor is it marked as the name inside one", marked("Mute", "mu") == ["Mu"] && marked("Paste on \(m)", "m").isEmpty)
// A Mac whose whole name is a word of settings' (#681's known defect, until 2026-12-28): the word stays theirs, the name the Mac's.
let named = SettingsSearch([Entry(setting: .virtualDesktop, title: "Virtual Desktop", notes: ["Gives this iPhone a Desktop of its own on \(desktop)."]),
                            Entry(setting: .bringWindows, title: "Bring Windows to the Desktop"), Entry(setting: .paste, title: "Paste on \(desktop)"),
                            Entry(setting: .hdr, title: "Color", notes: ["What \(desktop) can show."])])
check("a Mac called as a setting's word hides no setting", named.hits("desktop").filter { $0.place == .title }.map(\.setting) == [.virtualDesktop, .bringWindows])
check("and is still no word itself", !named.hits("desktop").map(\.setting).contains(.paste) && !named.hits("desktop").map(\.setting).contains(.hdr)
      && named.hits("paste mac").map(\.setting) == [.paste])
check("the word marked in the settings' names, not in the Mac's", marked("Virtual Desktop", "desk") == ["Desk"] && marked("Paste on \(desktop)", "desk").isEmpty
      && marked("A Desktop of its own on \(desktop)’s Desktop", "desktop") == ["Desktop", "Desktop"])
check("the marks round it are never read", SettingsSearch.shown("Paste on \(desktop) Right Away") == "Paste on Desktop Right Away" && named.hits("paste").first?.entry.shown == "Paste on Desktop"
      && SettingsSearch.shown("Mute") == "Mute" && SettingsSearch.words("on \(desktop)’s") == ["on", "desktop", "s"])
let jr = SettingsSearch.naming("Mac Jr. No. 2")
check("a stop in the Mac's name ends no sentence", SettingsSearch.sentences("Shows \(jr) here. And on \(jr). Then on.") == ["Shows \(jr) here.", "And on \(jr).", "Then on."])
check("cut within the name, what is left of it is still the name's", SettingsSearch.names(in: "2\(jr.last!) and").count == 1 && SettingsSearch.names(in: "on \(jr.dropLast(3))").count == 1
      && marked("No. 2\(jr.last!) and", "no 2") == [] && marked("on \(jr.dropLast(3))", "mac jr") == [])
let groups = search.groups("trackpad")
check("under their menus' names, in their places, the best menu first", groups.map(\.menu) == [.touch] && groups.first?.hits.map(\.setting) == [.trackpadSpeed, .touchMode, .reverseScrolling])
check("the first screen's own by the Mac's name", search.groups("frame").map(\.menu) == [nil, .connection, .picture])
check("a menu whose own name was typed first", search.groups("sound").first?.menu == .sound
      && search.groups("camera").map(\.menu) == [.sound, .look] && search.hits("camera").first?.setting == .cameraCorner)
check("every hit in one group", ["frame", "sound", "mouse", "hdr"].allSatisfy { t in search.groups(t).flatMap(\.hits).count == search.hits(t).count })
check("everyday words for every setting, small ones", Setting.allCases.allSatisfy { !(SettingsSearch.everyday[$0] ?? "").isEmpty }
      && SettingsSearch.everyday.values.allSatisfy { $0 == $0.lowercased() })
// What is marked.
check("the letters typed, of each word that begins so", marked("Reverse Scrolling", "scroll") == ["Scroll"] && marked("Trackpad: the trackpad", "tr") == ["Tr", "tr"])
check("the longer of two that fit", marked("Trackpad Speed", "t track") == ["Track"])
check("an apostrophe in between is marked along", marked("What’s New", "whats") == ["What’s"])
check("never in the Mac's name", marked("Paste on \(mac)", "pas mac") == ["Pas"])
check("nothing typed, nothing marked", marked("Mute", "").isEmpty)
let long1 = "Lets apps on \(mac), such as FaceTime or Zoom, use this iPhone’s camera as “Sill Camera” while one of them runs."
let cut = SettingsSearch.excerpt(long1, "camera")
check("a long sentence begins near what was found and ends at a word", cut.hasPrefix("… ") && cut.contains("camera as") && SettingsSearch.shown(cut).count <= SettingsSearch.longest + 2)
let ended = SettingsSearch.excerpt("Lets apps on it, such as FaceTime or Zoom, use this iPhone’s camera and more of it.", "lets")
check("one found at its start is cut at its end alone", ended == "Lets apps on it, such as FaceTime or Zoom, use this iPhone’s …")
check("a short one whole", SettingsSearch.excerpt("Off until you tap it.", "tap") == "Off until you tap it.")
check("a note's sentences", SettingsSearch.sentences("One. Two? Up to 6.8 at most! And on") == ["One.", "Two?", "Up to 6.8 at most!", "And on"])
let clip = "Text you copy is ready. With Paste on Mac Right Away off, Paste only puts it there. With Include Images on, images come too."
let four = ["Share Clipboard", "Paste on Mac Right Away", "Include Images", "Paste on Mac"]
check("a note of four rows, each its own sentences, the rest the first's", four.map { SettingsSearch.about($0, in: clip, titles: four).count } == [1, 1, 1, 0]
      && SettingsSearch.about(four[0], in: clip, titles: four) == ["Text you copy is ready."])

// The search's keyboard through a turn or a fold.
do {
    var k = SettingsSearch.Keyboard()
    check("nothing typed in: none comes back", !k.comesBack(at: 0) && !k.comesBack(at: 100))
    k.changed(false, at: 1)
    check("a field that never had it lost nothing", !k.comesBack(at: 1))
    k.changed(true, at: 2)
    check("it has it: the next layout's field too, however long after", k.comesBack(at: 2) && k.comesBack(at: 900))
    k.changed(false, at: 900)
    check("lost to the fold's first layout, it comes back in the second", k.comesBack(at: 900) && k.comesBack(at: 900.6))
    k.changed(false, at: 900.9)
    check("counted from when it was lost, not from the last word of it", !k.comesBack(at: 901.7) && k.comesBack(at: 901))
    k.changed(true, at: 901); k.changed(false, at: 950)
    check("gone a while before the fold, it stays away", !k.comesBack(at: 952))
    k.changed(true, at: 960); k.putAway(); k.changed(false, at: 960.1)
    check("put away for a menu that opened, it stays away through a fold right after", !k.comesBack(at: 960.2))
    k.changed(true, at: 961)
    check("and is itself again when the field is tapped", k.comesBack(at: 970))
}

// MARK: - The words

typealias Copy = SettingsFavorites.Copy
check("the section's", Copy.title == "Favorites" && Copy.add == "Add a Favorite" && Copy.edit == "Edit" && Copy.done == "Done")
check("the menu's", Copy.adding == "Add Favorites" && Copy.search == "Search settings" && Copy.none(" pizza ") == "No settings match “pizza”."
      && Copy.always("Quality") == "Quality is always on the first page.")
check("what a list being edited offers", Copy.delete == "Delete" && Copy.up == "Move Up" && Copy.down == "Move Down" && Copy.place("Mute", 2, of: 5) == "Mute, 2 of 5")

// MARK: - The panel and the views

let args = CommandLine.arguments
func source(_ n: Int, _ path: String) -> String { (try? String(contentsOfFile: args.count > n ? args[n] : path, encoding: .utf8)) ?? "" }
let panel = source(1, "iOSClient/HostSettingsPanel.swift"), views = source(2, "iOSClient/SettingsFavoritesView.swift")
let found = source(3, "iOSClient/SettingsSearchView.swift")
check("the sources read", panel.count > 50_000 && views.count > 10_000 && found.count > 5_000)
check("what the first rows' note says of frames is found as Frame Rate's", panel.contains("filter { $0.contains(\" fps\") == (setting == .frameRate) }"))
check("a menu opened at a setting goes to that row alone, not to the one of the same name in Favorites", panel.contains(".id(Landing.Place(setting: setting))")
      && panel.components(separatedBy: "reader.scrollTo(landing.place, anchor: Self.landingAnchor)").count == 3 && !panel.contains("scrollTo(landing.setting"))
check("the newest favorite followed as it is added", panel.contains(".onChange(of: favoritesAdded) { DispatchQueue.main.async { reader.scrollTo(FavoritesSection.foot) } }"))
check("Add a Favorite kept whole over the keyboard as it comes up with the menu", panel.contains("if addingFavorites, top != nil { DispatchQueue.main.async { reader.scrollTo(FavoritesSection.foot) } }"))
check("a cut line marks the first word found alone: a mark out of sight would show on its “…”",
      views.contains("excerpt(line, typed), typed: typed, once: true)")
      && found.contains("excerpt(line, typed), typed: typed, once: true)")
      && found.contains("marks(text, typed).prefix(once ? 1 : .max)"))
/// A declaration's text, to the line that closes it.
func part(_ text: String, _ from: String) -> String {
    guard let a = text.range(of: from), let b = text.range(of: "\n    }\n", range: a.upperBound..<text.endIndex) else { return "" }
    return String(text[a.lowerBound..<b.upperBound])
}
func times(_ text: String, _ what: String) -> Int { text.components(separatedBy: what).count - 1 }
let control = part(panel, "private func control(_ setting: SettingsMenus.Setting) -> AnyView {")
for s in Setting.allCases {
    check("\(s.rawValue): one row, wherever it is drawn", times(control, "        case .\(s.rawValue): return ") == 1)
    check("\(s.rawValue): its menu, or the first screen, draws that one, once", times(panel, "one(.\(s.rawValue))") + times(panel, "pencilRow(.\(s.rawValue),") == 1)
}
check("a favorite is that row too, its pictures' a way to them", panel.contains("if setting.pictures { return AnyView(picturesRow(setting)) }")
      && panel.contains("guard let refusal = refusal(setting) else { return control(setting) }") && panel.contains("open(menu, at: setting)"))
// The names a search looks through are the rows' own.
let titles = part(panel, "private func title(_ setting: SettingsMenus.Setting, mac: String) -> String {")
let literal = try! NSRegularExpression(pattern: #"case \.(\w+): return "([^"]+)""#)
for m in literal.matches(in: titles, range: NSRange(titles.startIndex..., in: titles)) {
    let name = String(titles[Range(m.range(at: 1), in: titles)!]), title = String(titles[Range(m.range(at: 2), in: titles)!])
    check("\(name): called as its row is", times(panel, "\"\(title)\"") >= 2)
}
check("kept on this device, for every Mac", panel.contains("@AppStorage(SettingsFavorites.key) private var storedFavorites = \"\"") && !part(panel, "private func keep(").contains("client.send"))
check("a row let go is in its new place in the change that lets it go", part(panel, "private func keep(").contains("changedFavorites = list.stored\n        storedFavorites = list.stored")
      && panel.contains("SettingsFavorites(stored: changedFavorites ?? storedFavorites)") && panel.contains(".onChange(of: storedFavorites) { changedFavorites = nil }"))
check("shown where its row is here", panel.contains("return favoritesKept.shown { SettingsMenus.shows($0, h) }"))
check("what a controller's switch does goes with it, not with its menu", panel.contains("RowName(GamepadPolicy.title).foregroundStyle(Palette.text)\n        }\n        .rowFrame()\n        .onChange(of: gameControllerOn)"))
check("another page takes neither the menu to add from nor Edit along", times(panel, "        leaveFavorites()\n") == 4)
check("nor the keyboard of a row's own field, which would stay up over the page that opens",
      part(panel, "    private func leaveFavorites() {").contains("        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)\n"))
check("the page follows the newest above the keyboard, its rows never laid out anew for it", panel.contains("DispatchQueue.main.async { reader.scrollTo(FavoritesSection.foot) }")
      && panel.contains("ClearOfKeyboard(top: addingFavorites ? keysTop : ownFields.top)") && panel.contains(".frame(minHeight: addingFavorites ? 100_000 : nil)"))
check("Add a Favorite last and always there, but for Edit", views.contains("ForEach(Array(shown.enumerated()), id: \\.element) { i, setting in cell(i, setting) }\n                if !editing { addRow }\n"))
check("Edit only when there is something to edit, waiting while favorites are added", views.contains("            if !shown.isEmpty {\n") && views.contains(".disabled(adding)"))
check("the menu opens with the keyboard", views.contains(".onAppear { DispatchQueue.main.async { focused = true } }"))
check("scrolling it puts the keyboard away", views.contains(".scrollDismissesKeyboard(.immediately)"))
check("a tap in the menu leaves it open", views.contains("return Button { toggle(setting) } label: {"))
check("VoiceOver: a line picked is selected; a row in Edit has Delete, Move Up and Move Down", views.contains(".accessibilityAddTraits(on ? .isSelected : [])")
      && views.contains("Button(SettingsFavorites.Copy.delete) { delete(setting) }") && views.contains("{ step(i, -1) }") && views.contains("{ step(i, 1) }"))
check("the page's scroll waits for the handle", views.contains("shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {\n            other.view is UIScrollView\n"))
check("the finger's way is counted among the rows, whatever the page scrolls, and the page asks the drag how far it goes",
      views.contains("private var among: CGFloat { page?.convert(finger, from: nil).y ?? finger.y }") && views.contains("parent.moved(among - start)")
      && views.contains("parent.goes(seconds, high, taken, grab, page.bounds.height)")
      && views.contains("goes: { drag?.way($0, at: $1, taken: $2, grab: $3, room: $4, top: heights.heading) ?? 0 }"))
check("the lines between the rows are the drag's while one is carried", views.contains("RowDivider().opacity(drag?.line(over: i) ?? true ? 1 : 0)"))
check("the heading measured where it stays in sight", views.contains("action: { heights.heading = Self.under + $0 }"))
check("every row's height is known, whether or not Edit changed it", views.contains("action: { heights.of[setting] = $0 }")
      && views.contains("heights: shown.map { heights.of[$0] ?? 44 }"))
let take = part(views, "    private func take(_ setting: Setting) {"), landed = part(views, "    @discardableResult private func landed() -> [Setting] {")
check("a row taken while one still lands is taken, from the list as that one leaves it", take.contains("guard drag == nil || lands else { return }\n        let shown = landed()\n")
      && take.contains("takenFrom = shown") && landed.contains("if list != takenFrom { order(list) }\n            letGo()\n") && landed.contains("return list")
      && views.contains("now != takenFrom { letGo() }") && views.contains("guard !Task.isCancelled else { return }\n            landed()") && views.contains("landing?.cancel()"))
check("Done tapped as a row lands leaves it in its new place", views.contains("            landed()\n            letGo()\n        }\n        .onChange(of: shown)"))
check("a second finger on another handle neither takes nor drops the row carried", views.contains("dropped: { if taken == setting { drop($0) } })"))
check("the pane asks that rule where the keyboard is", views.contains("        return SettingsFavorites.keyboardTop(here, in: window.bounds)\n"))
check("the page goes along only while it can", views.contains("guard way(1) != 0 else { stop(); return }") && views.contains("guard next != page.contentOffset.y else { stop(); return }"))
check("a turn or a fold between one list and two pages leaves the search its keyboard",
      panel.contains("                .onChange(of: layout.arrangement) {\n                    guard searchKeyboard.comesBack(at: ProcessInfo.processInfo.systemUptime) else { return }\n                    if layout.arrangement == .oneColumn { uncoverSearch() }\n                    seeking = false\n                    DispatchQueue.main.async { seeking = true }\n")
      && panel.contains("                .onChange(of: seeking) { _, has in\n                    searchKeyboard.changed(has, at: ProcessInfo.processInfo.systemUptime)\n"))
check("folded to one list, no menu's page lies over the search that is typed in", part(panel, "    private func uncoverSearch() {").contains("        withTransaction(still) { page = nil }\n")
      && part(panel, "    private func uncoverSearch() {").contains("if !deep.isEmpty { client.connectionTester.stop(); deep = [] }"))
check("a menu opened by hand keeps the keyboard down through the next fold", part(panel, "    private func leaveFavorites() {").contains("        searchKeyboard.putAway()\n"))
check("nothing moves under Reduce Motion", panel.contains("private var favoritesMotion: Animation? { reduceMotion ? nil : .easeOut(duration: 0.28) }"))

// The search over the list of menus (Noah, 2026-12-25: "a search bar that actually surfaces the toggle instead of just a link to the
// toggle").
check("it finds the rows themselves, the pictures in one row", panel.contains("row: foundRow, open: open)") && panel.contains("guard setting.pictures else { return favoriteRow(setting) }")
      && panel.contains("if setting == .appIcon { AppIconPicker(oneRow: true) } else { control(setting) }"))
check("in every setting there is here, the first page's own too", panel.contains("soughtKept.groups(entries(SettingsMenus.settings(here)), typed: sought)"))
check("the Mac's name goes into the words with its marks, by the very functions the rows draw with, and is read without them",
      part(panel, "    private func entries(_ settings: [SettingsMenus.Setting]) -> [SettingsSearch.Entry] {").contains("        var named = self\n        named.macInWords = SettingsSearch.naming(mac)\n        return settings.map(named.entry)\n")
      && panel.contains("    private var mac: String { macInWords ?? (client.macName.isEmpty") && times(panel, "macInWords = ") == 1
      && !part(panel, "    private func notes(_ setting: SettingsMenus.Setting) -> [String] {").contains("mac: client.macName")
      && panel.contains("client.microphoneRow(mac: mac) { return [footnote] }") && !part(panel, "    private var recordingNote: String {").contains(": client.macName,")
      && !views.contains("Text(entry.title") && views.contains("Copy.always($0.entry.shown)"))
check("a row that has the Mac's name in its own is marked as the search knows it", found.contains("MarkedText(text: sought.named[text] ?? text, typed: sought.typed)")
      && found.contains("($0.entry.shown, $0.entry.title)"))
check("a menu's name opens it at the first setting found in it", found.contains("Button { open(menu, group.hits.first?.setting) } label: {"))
check("the sentence that matched under a row, read whole", found.contains("if let line = hit.line {") && found.contains(".accessibilityLabel(SettingsSearch.shown(line))"))
check("nothing found says so", found.contains("if groups.isEmpty {") && found.contains("Text(SettingsFavorites.Copy.none(typed))"))
check("no row goes while its switch is turned: the same typed, the same found", found.contains("if let last, last.typed == typed, last.settings == settings { return (last.hits, last.groups) }"))
check("a menu opened puts the keyboard away and leaves what is typed", part(panel, "private func leaveFavorites() {").contains("seeking = false") && !part(panel, "private func leaveFavorites() {").contains("sought"))
check("both searches are one field and one rule", found.contains("struct SettingsSearchField: View {") && times(views, "SettingsSearchField(") == 1 && times(panel, "SettingsSearchField(") == 1
      && times(panel, "SettingsSearch(") == 0 && times(views, "SettingsSearch(") == 0)
check("every row's name can be marked", times(control, "AnyView(") >= Setting.allCases.count 
      && times(panel, "Text(GamepadPolicy") == times(panel, "Text(GamepadPolicy.listTitle)")      // a heading, no row
      && !panel.contains("Text(StatsForNerds.Copy.title)"))

print("\(passes) passed, \(fails) failed")
exit(fails == 0 ? 0 : 1)
