import CoreGraphics
import Foundation

/// Favorites, a list of the person's own on Settings' first screen (Noah, 2026-12-25: "What I want actually is a favorites list
/// that starts empty with a button that says add a favorite … And next to the word favorites, there's a button that allows you to
/// rearrange them and delete them. … Also, I want this list to be as long as the user wants."; docs/settings-pane-plan.md,
/// "Favorites"): every single setting by a name that stays (`SettingsMenus.Setting`), the list kept on this device
/// (`SettingsFavorites`), and the sums of a drag that rearranges it (`FavoriteDrag`). SettingsFavoritesView.swift draws them,
/// HostSettingsPanel the settings' own rows.
///
/// Pure (Foundation, CoreGraphics), so Tests/checks/settings-favorites compiles it with SettingsMenus.swift.
extension SettingsMenus {
    /// Every single setting: a row with a control or a value, one that does something, one that opens a page. A group of rows
    /// (`Row`) holds one or a few of them; a setting that is its group's one row, or its main one, has the group's name.
    ///
    /// The raw value is the setting's name for good: Favorites are kept by it, so it is never changed and never given to
    /// another setting, whatever the row is called, wherever it goes and whatever its case here is renamed to (then write the
    /// raw value out). A new setting is a case of its own; one that goes takes its name with it, into the check's list of names
    /// that were (Tests/checks/settings-favorites holds every name ever released).
    enum Setting: String, CaseIterable, Hashable, Sendable {
        // The first screen's own, always there, so never in Favorites; found by a search.
        case quality, resolution, frameRate, fullScreen
        // Picture and Display.
        case virtualDisplay, fillPicture, virtualDesktop, virtualDesktopApps, hdr, prioritizeSpeed, startOnVirtual, bringWindows, fillDesktop
        case smoothing, evenMotion, largerPicture, startInFullScreen, shake, pictureInPicture, statsForNerds
        // Sound, Camera and Microphone.
        case sendAudio, mute, camera, cameraPosition, cameraMirror, microphone
        // Touch and Trackpad.
        case touchMode, trackpadSpeed, holdThenDrag, reverseScrolling, followPointer, gestures, pinch, trackpadZooms, rotate
        // Bar and Keys. All but Key Row were on other pages before it (Noah, 2026-12-27), by these names.
        case keyRow, arrowKeys, functionKeys, standardFunctionKeys, soundKey, holdToLock
        case hideAa, thumbnailHold, hideThumbnails
        // Keyboard and Dictation.
        case textFields, suggestions, clipboard, pasteRightAway, clipboardImages, paste
        case laptopKeyboard, laptopFlat, creaseStrip, swipeToType, wordSuggestions
        case appsKeyboard, dictatedLineBreaks, macKeyCommands, optionAsCommand, capsLock
        // Game Controllers, Apple Pencil.
        case gameController, touchController, controllerTrackpad, combineControllers
        case pencil, pencilIgnoresFingers, pencilSmoothing, pencilOutline
        // Files and Photos, Recording.
        case sendFiles, sendPhotos, getFiles, askBeforeReceiving, savePhotos, syncFolder, syncNotices, syncOwnNotices
        case recording, recordSound
        // Connection and Security.
        case connectionTest, directWireless, pairDevice, highFrameRateAway, name, keepInBackground, liveActivities, unlock
        // Look, About and Help.
        case appIcon, cameraCorner, hingeDown, language
        case tour, settingsTour, whatsNew, setUpAgain, tips, thanks

        /// The group its row is in.
        var row: Row {
            switch self {
            case .quality, .resolution, .frameRate: return .stream
            case .fullScreen: return .fullScreen
            case .virtualDisplay, .fillPicture: return .virtualDisplay
            case .virtualDesktop, .virtualDesktopApps: return .virtualDesktop
            case .hdr: return .hdr
            case .prioritizeSpeed: return .prioritizeSpeed
            case .startOnVirtual: return .startOnVirtual
            case .bringWindows, .fillDesktop: return .bringWindows
            case .smoothing: return .smoothing
            case .evenMotion: return .evenMotion
            case .largerPicture: return .largerPicture
            case .startInFullScreen: return .startInFullScreen
            case .shake: return .shake
            case .pictureInPicture: return .pictureInPicture
            case .statsForNerds: return .statsForNerds
            case .sendAudio, .mute: return .sendAudio
            case .camera, .cameraPosition, .cameraMirror: return .camera
            case .microphone: return .microphone
            case .touchMode: return .touchMode
            case .trackpadSpeed: return .trackpadSpeed
            case .holdThenDrag: return .holdThenDrag
            case .reverseScrolling: return .reverseScrolling
            case .followPointer: return .followPointer
            case .thumbnailHold: return .thumbnailHold
            case .gestures: return .gestures
            case .pinch, .trackpadZooms, .rotate: return .pinch
            case .textFields: return .textFields
            case .suggestions: return .suggestions
            case .hideThumbnails: return .hideThumbnails
            case .clipboard, .pasteRightAway, .clipboardImages, .paste: return .clipboard
            case .keyRow: return .keyRow
            case .arrowKeys, .functionKeys, .standardFunctionKeys, .soundKey, .holdToLock: return .rowKeys
            case .laptopKeyboard, .laptopFlat, .creaseStrip, .swipeToType, .wordSuggestions: return .laptopKeys
            case .appsKeyboard, .dictatedLineBreaks, .macKeyCommands, .optionAsCommand, .capsLock: return .keys
            case .gameController, .touchController, .controllerTrackpad, .combineControllers: return .gameController
            case .pencil, .pencilIgnoresFingers, .pencilSmoothing, .pencilOutline: return .pencil
            case .sendFiles, .sendPhotos: return .sendFiles
            case .getFiles, .askBeforeReceiving, .savePhotos: return .getFiles
            case .syncFolder, .syncNotices, .syncOwnNotices: return .syncFolder
            case .recording, .recordSound: return .recording
            case .connectionTest: return .connectionTest
            case .directWireless: return .directWireless
            case .pairDevice: return .awayFromHome
            case .highFrameRateAway: return .highFrameRateAway
            case .name: return .name
            case .keepInBackground: return .keepInBackground
            case .liveActivities: return .liveActivities
            case .unlock: return .unlock
            case .appIcon: return .appIcon
            case .cameraCorner: return .cameraCorner
            case .hingeDown: return .hingeDown
            case .hideAa: return .hideAa
            case .language: return .language
            case .tour, .settingsTour, .whatsNew, .setUpAgain: return .tour
            case .tips: return .tips
            case .thanks: return .thanks
            }
        }

        /// The menu it is in; nil for the first screen's own.
        var menu: Page? { SettingsMenus.page(of: row) }

        /// Any setting of a menu's can be a favorite; the first screen's own are in view beside them.
        var canBeFavorite: Bool { menu != nil }

        /// Its row has the Beta tag.
        var beta: Bool { self == .sendAudio || self == .camera || self == .microphone }

        /// Its choices are pictures, too tall for a list of rows: in Favorites a row that opens them in their menu.
        var pictures: Bool { self == .appIcon || self == .cameraCorner }
    }

    /// Whether `setting`'s row is there here: its group is, and in it what the row needs, another switch on among it.
    static func shows(_ setting: Setting, _ h: Here) -> Bool {
        guard shows(setting.row, h) else { return false }
        switch setting {
        case .fillPicture: return h.fillPicture
        case .virtualDesktopApps: return h.virtualDesktopApps
        case .fillDesktop: return h.fillDesktop
        case .mute, .recordSound: return h.macHasSound
        case .cameraPosition, .cameraMirror: return h.cameraRowsUnder
        case .rotate: return h.rotate
        case .trackpadZooms: return h.trackpadZooms
        case .pasteRightAway, .paste: return h.clipboardRowsUnder
        case .clipboardImages: return h.clipboardRowsUnder && h.clipboardImages
        case .laptopFlat: return h.duo && h.laptopKeyboardRowsUnder
        case .creaseStrip, .swipeToType, .wordSuggestions: return h.laptopKeyboardRowsUnder
        case .arrowKeys: return h.arrowKeys
        case .standardFunctionKeys: return h.standardFunctionKeys
        case .macKeyCommands: return h.macKeyCommands
        case .optionAsCommand: return h.optionAsCommand
        case .capsLock: return h.capsLock
        case .controllerTrackpad: return h.controllerTrackpad
        case .pencilIgnoresFingers, .pencilSmoothing, .pencilOutline: return h.pencilRowsUnder
        case .syncNotices: return h.syncNotices
        case .syncOwnNotices: return h.syncNotices && h.syncOwnNotices
        case .pairDevice: return h.pairsHere
        case .setUpAgain: return h.setup
        default: return true
        }
    }

    /// The settings there are here, in their menus' order.
    static func settings(_ h: Here) -> [Setting] { Setting.allCases.filter { shows($0, h) } }
}

/// The favorites: this device's own, one list for every Mac (Noah, 2026-12-25: "Favorites are this device's own"), in the order the
/// person gave them, as many as they like. Kept by name, and never sent to a Mac. A favorite whose row is not there now (the Mac
/// connected does not have it, a switch it hangs under is off) is not shown and keeps its place; so does a name this Sill does not
/// know, from a newer one or of a setting that went, for the day it is known.
struct SettingsFavorites: Equatable {
    typealias Setting = SettingsMenus.Setting

    /// Where the names are kept, in one string, a comma between two.
    static let key = "Sill.settingsFavorites"

    private(set) var names: [String]

    init(stored: String) {
        var seen: Set<String> = []
        names = stored.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    var stored: String { names.joined(separator: ",") }

    func contains(_ setting: Setting) -> Bool { names.contains(setting.rawValue) }

    /// Those with a row here, in the person's order.
    func shown(_ there: (Setting) -> Bool) -> [Setting] {
        names.compactMap(Setting.init(rawValue:)).filter { $0.canBeFavorite && there($0) }
    }

    /// In, at the end; or out.
    mutating func toggle(_ setting: Setting) {
        guard setting.canBeFavorite else { return }
        if contains(setting) { names.removeAll { $0 == setting.rawValue } } else { names.append(setting.rawValue) }
    }

    /// The favorites that show, in the order `now`; every other name stays where it is among them.
    mutating func order(_ now: [Setting]) {
        let moved = Set(now.map(\.rawValue))
        guard moved.count == now.count, moved.isSubset(of: names) else { return }
        var next = now.makeIterator()
        names = names.map { moved.contains($0) ? next.next()?.rawValue ?? $0 : $0 }
    }

    /// `shown` with the one at `from` taken to `to`, the others closing up and making room.
    static func moved(_ shown: [Setting], from: Int, to: Int) -> [Setting] {
        guard shown.indices.contains(from), shown.indices.contains(to) else { return shown }
        var next = shown
        next.insert(next.remove(at: from), at: to)
        return next
    }

    /// The words of Favorites, its menu and its rows as a person and VoiceOver meet them.
    enum Copy {
        static let title = String(localized: "Favorites"), edit = String(localized: "Edit (a button)", defaultValue: "Edit", comment: "Settings' button that edits the favorites; \"Edit\" alone is the Mac's menu"), done = String(localized: "Done")
        static let editSpoken = String(localized: "Edit favorites"), doneSpoken = String(localized: "Done editing favorites")
        static let add = String(localized: "Add a Favorite"), adding = String(localized: "Add Favorites")
        static let addHint = String(localized: "Opens a list of every setting to add from.")
        static let search = String(localized: "Search settings"), clear = String(localized: "Clear text")
        static let delete = String(localized: "Delete"), up = String(localized: "Move Up"), down = String(localized: "Move Down")
        static func deleteSpoken(_ title: String) -> String { String(localized: "Delete \(title)") }
        static func moveSpoken(_ title: String) -> String { String(localized: "Move \(title)") }
        static let pickHint = String(localized: "Adds it to Favorites."), pickedHint = String(localized: "Takes it out of Favorites.")
        static func none(_ typed: String) -> String { let typed = typed.trimmingCharacters(in: .whitespaces); return String(localized: "No settings match “\(typed)”.") }
        /// For a setting of the first screen's own, looked for in the menu favorites are added from.
        static func always(_ title: String) -> String { String(localized: "\(title) is always on the first page.") }
        /// Said as one is moved by its handle: "Mute, 2 of 5".
        static func place(_ title: String, _ at: Int, of count: Int) -> String { String(localized: "\(title), \(at) of \(count)") }
    }

    // MARK: - The menu favorites are added from

    /// Let go after being pulled down by its title, the menu closes: pulled this far, or a shorter way at a flick's speed.
    static func pulledAway(by: CGFloat, speed: CGFloat) -> Bool { by > 110 || by > 24 && speed > 700 }
    static func pull(_ by: CGFloat) -> CGFloat { max(0, by) }

    // MARK: - The keyboard

    /// Where the pane's rows end for a keyboard whose frame is `keyboard`, both in the window's own space: its top edge, while it
    /// stands at the window's foot. Nil for none on the screen, and for one that floats (an iPad's small keyboard, put wherever
    /// its owner likes): it lies over a corner of the rows, which go on beside and under it, as iOS's own lists do. Taken for one
    /// at the foot, it ended the rows wherever it floated, and near the screen's top left them no room at all.
    static func keyboardTop(_ keyboard: CGRect, in window: CGRect) -> CGFloat? {
        guard keyboard.height > 0, keyboard.minY < window.maxY - 1, keyboard.maxY >= window.maxY - 1 else { return nil }
        return keyboard.minY
    }
}

/// A favorite carried by its handle, while Edit is on: the row follows the finger, those it passes make room, and near an end of
/// the page the page goes along.
struct FavoriteDrag: Equatable {
    /// Which row was taken, and how tall each is.
    let from: Int
    let heights: [CGFloat]
    /// How far the finger has gone, what the page scrolled under it in it.
    var by: CGFloat = 0

    /// Past either end the row follows this much further, to be seen to end there.
    static let give: CGFloat = 6

    private var height: CGFloat { heights.indices.contains(from) ? heights[from] : 0 }

    /// How far it is to the first place and to the last: the rows over it, and those under it.
    var reach: (up: CGFloat, down: CGFloat) {
        guard height > 0 else { return (0, 0) }
        return (heights[..<from].reduce(0, +), heights[(from + 1)...].reduce(0, +))
    }

    /// How far from its place the row is drawn: where the finger is, to the point, but for either end.
    var offset: CGFloat {
        guard height > 0 else { return 0 }
        return min(max(by, -reach.up - Self.give), reach.down + Self.give)
    }

    /// The place it is over: past the middle of a row is past that row.
    var to: Int {
        guard height > 0 else { return from }
        var place = from, way = abs(offset)
        let next = offset > 0 ? 1 : -1
        while heights.indices.contains(place + next), way >= heights[place + next] / 2 {
            place += next
            way -= heights[place]
        }
        return place
    }

    /// How far the row at `i` stands aside.
    func aside(_ i: Int) -> CGFloat {
        if i > from, i <= to { return -height }
        if i < from, i >= to { return height }
        return 0
    }

    /// Whether the line over the row at `i` shows: between any two of the others as they stand aside, not over the first of them, and
    /// not under the place the row is over.
    func line(over i: Int) -> Bool {
        let place = i > from ? i - 1 : i
        return i != from && place > 0 && place != to
    }

    /// The row's own way to the place it is over.
    var landing: CGFloat {
        let to = to
        return to > from ? heights[(from + 1)...to].reduce(0, +) : -heights[to..<max(to, from)].reduce(0, +)
    }

    /// Points a second the page scrolls with the finger at `y` of a room from 0 to `room`: none in the middle, faster the nearer
    /// an end, up and down. The heading stands over the first `top` points.
    ///
    /// `taken`: where the finger took the row. Near an end already, it goes along only once the finger has gone on toward that end:
    /// on the Duo's cover most of the rows stand near one, and a page that ran on as a handle was touched took the row down while
    /// the finger took it up (Noah, 2026-12-25: "you have to move your finger a lot to just move an element up one or two levels").
    static func scroll(at y: CGFloat, taken: CGFloat, room: CGFloat, top: CGFloat = heading) -> CGFloat {
        let near = min(edge, max(0, (room - top) / 3))
        guard near > 0 else { return 0 }
        let up = min(top + near, taken - slack), down = max(room - near, taken + slack)
        if y < up { return -fastest * min(1, (up - y) / near) }
        if y > down { return fastest * min(1, (y - down) / near) }
        return 0
    }
    static let edge: CGFloat = 48
    static let fastest: CGFloat = 540
    /// A finger that only rests moves less than this.
    static let slack: CGFloat = 8
    /// How far down the heading reaches (at the usual text size: FavoritesSection measures it), and the fade's height over the
    /// page's foot.
    static let heading: CGFloat = 40, foot: CGFloat = 12

    /// How far the page goes along in this many seconds, the finger at `y`: at its speed there, for as long as the row has places left.
    func way(_ seconds: CGFloat, at y: CGFloat, taken: CGFloat, grab: CGFloat, room: CGFloat, top: CGFloat) -> CGFloat {
        let speed = Self.scroll(at: y, taken: taken, room: room, top: top)
        return speed == 0 ? 0 : page(speed * seconds, at: y, grab: grab, room: room, top: top)
    }

    /// How much of `step` the page goes, the finger at `y` of its room and `grab` below the row's middle: no further than takes the
    /// row to the first place or the last, and there into sight. Scrolled on past that, the page took the rows from under the
    /// finger, which had all of that way to go back before the row came along again.
    func page(_ step: CGFloat, at y: CGFloat, grab: CGFloat, room: CGFloat, top: CGFloat = heading) -> CGFloat {
        let middle = y - grab
        if step > 0 { return min(step, max(0, reach.down + max(0, middle + height / 2 + Self.foot - room) - by)) }
        return max(step, min(0, -reach.up - max(0, top + height / 2 - middle) - by))
    }
}
