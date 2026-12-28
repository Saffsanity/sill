import Foundation

/// Settings' first screen and its menus (Noah, 2026-12-21: "there are way too many settings in the app. Is there anyway
/// we could add a menu inside of settings except for the key settings that need to be toggled constantly like frame
/// rate, link speed, resolution, and full screen mode?"; of the second mockup, "settings looks good go for it";
/// docs/settings-pane-plan.md, "Menus"). The first screen keeps the four rows changed most, Quality, Resolution and
/// Frame Rate in one card and the Full Screen button, then "More Settings", a card of menus, each opening a page of
/// its own inside the pane with today's rows on it, unchanged, then the version and Disconnect.
///
/// This is where every group of rows goes (`Row`, each on exactly one page or the first screen), in which order,
/// which menus show on this device and Mac (`Here`), what each menu's summary says, and where each harness argument
/// `-SillSettingsScroll` lands. HostSettingsPanel draws what it says: a row's view behind its own `AnyView`, so no
/// view's type grows with the rows (the iOS 27.3 crash, docs/steps/2026-12-20-build-b.md).
///
/// Pure (Foundation), so Tests/checks/settings-menus compiles it alone.
enum SettingsMenus {
    // MARK: - The menus

    /// The eleven menus, in their order on the first screen.
    enum Page: String, CaseIterable, Equatable, Hashable {
        case picture, sound, touch, keyboard, controllers, pencil, files, recording, connection, look, about

        /// The menu's name, and its page's title.
        var title: String {
            switch self {
            case .picture: return "Picture and Display"
            case .sound: return "Sound, Camera and Microphone"
            case .touch: return "Touch and Trackpad"
            case .keyboard: return "Keyboard and Dictation"
            case .controllers: return "Game Controllers"
            case .pencil: return "Apple Pencil"
            case .files: return "Files and Photos"
            case .recording: return "Recording"
            case .connection: return "Connection and Security"
            case .look: return "Look"
            case .about: return "About and Help"
            }
        }
    }

    /// The first screen's heading over the menus.
    static let moreSettings = "More Settings"
    /// A page's way back, at its top: the first screen's name.
    static let back = "Settings"
    /// VoiceOver's hint on a menu: where it goes.
    static let menuHint = "Opens its settings."
    /// VoiceOver's hint on the way back.
    static let backHint = "Goes back to the first page of Settings."

    /// Pages under a menu's (Connection Test, docs/connection-test-plan.md): the test over Connection and Security, and every
    /// figure over the test. Each slides over the one before it, as a menu's page does over the first screen.
    enum Deep: String, CaseIterable, Equatable, Hashable {
        case test, figures

        var title: String { self == .test ? "Connection Test" : "All Figures" }
        /// The way back, by the page it goes to, and VoiceOver's hint on it.
        var back: String { self == .test ? "Connection" : "Test" }
        var backHint: String { self == .test ? "Goes back to Connection and Security." : "Goes back to the test." }
        /// Its groups of rows, in order.
        var rows: [Row] { self == .test ? [.testTop, .testParts, .testMore] : [.figuresFirst, .figuresRest] }
        var content: Content { Content(mac: [], device: rows) }
    }

    // MARK: - Two pages side by side

    /// What a page holds where Settings has two side by side (SettingsPane.Layout's `twoColumns`; Noah, 2026-12-25: "have the
    /// important settings on the left and the settings menu on the right … when you open a menu, that menu on the right side
    /// moves to the left and the new window opens on the right, and then when you go in reverse, it's vice versa").
    enum Leaf: Hashable {
        /// The important settings: the Mac's name, Quality, Resolution, Frame Rate, Full Screen, Favorites, and Disconnect, there alone.
        case first
        /// "More Settings" and the version.
        case menus
        /// A menu's page, all its rows, the Mac's before this device's.
        case page(Page)
        case deep(Deep)
    }

    /// The pages in a row, from the important settings to the one opened last. The screen shows the last two.
    static func leaves(_ page: Page?, _ deep: [Deep]) -> [Leaf] {
        [.first, .menus] + (page.map { [.page($0)] + deep.map { .deep($0) } } ?? [])
    }

    /// A page's rows, in the order one list has them.
    static func rows(_ leaf: Leaf, _ h: Here) -> [Row] {
        switch leaf {
        case .first: return firstScreen(h).mac
        case .menus: return firstScreen(h).device
        case .page(let page):
            let all = content(page, h)
            return all.mac + all.device
        case .deep(let deep): return deep.rows
        }
    }

    /// The way back, named for the page that comes back in on the left: over Connection Test the list of menus, "Settings",
    /// since Connection and Security is in view.
    static func back(_ leaves: [Leaf]) -> String {
        guard leaves.count > 3 else { return back }
        switch leaves[leaves.count - 3] {
        case .first, .menus: return back
        case .page: return Deep.test.back
        case .deep: return Deep.figures.back
        }
    }

    /// VoiceOver's hint on it: what it goes back to from the page opened last.
    static func backHint(_ leaves: [Leaf]) -> String {
        if case .deep(let deep)? = leaves.last { return deep.backHint }
        return backHint
    }

    // MARK: - The rows

    /// Every group of Settings' rows: a row (or a few that hang together, a switch and those under it) with its
    /// footnotes, as HostSettingsPanel draws it. A `setting` is on exactly one page or on the first screen; a `notice`
    /// or a heading goes where `content` puts it.
    enum Row: String, CaseIterable, Equatable, Hashable {
        // The first screen.
        /// The encoder's, a refused change's and the link's callouts, over Quality (the Mac's).
        case notices
        /// Quality, Resolution and Frame Rate in one card, their footnotes under it (the Mac's).
        case stream
        /// The Full Screen button and its footnote.
        case fullScreen
        /// The person's own list (SettingsFavorites; Noah, 2026-12-25: "a section under full screen that holds favorites").
        case favorites
        /// "More Settings" and the card of menus.
        case menus
        /// "Sill 0.7.1 (4)".
        case version
        // Where the Mac's rows go while they cannot show, and over them while they do.
        /// "Loading settings…", or "Update Sill on ‹Mac› to change these from here.".
        case macStatus
        /// A refused change's callout, over the Mac's rows wherever they show.
        case problem
        /// "This iPad" ("This iPhone") over this device's rows on a page that has the Mac's first.
        case deviceHeading
        // Picture and Display.
        case virtualDisplay, virtualDesktop
        /// Color: SDR or HDR (HDRWords), right under the Virtual Desktop.
        case hdr
        case prioritizeSpeed
        /// "Applies to every device streaming from ‹Mac›. The stream restarts for a moment.": after the Mac's rows.
        case appliesNote
        case startOnVirtual, bringWindows, smoothing
        /// Even Motion (docs/frame-pacing-plan.md; Noah, 2026-12-22): this device's switch, under Picture Smoothing.
        case evenMotion
        case largerPicture, startInFullScreen, shake, pictureInPicture
        /// Stats for Nerds (docs/stats-plan.md): this device's switch, last on the page.
        case statsForNerds
        // Sound, Camera and Microphone (Noah, 2026-12-22: "I want Sound, Camera and Microphone grouped please, leaving the
        // other section as Files and Photos").
        /// Send Audio, with Mute under it; Share Camera, with Front | Back and Mirror Camera under it; Share Microphone.
        case sendAudio, camera, microphone
        // Touch and Trackpad.
        case touchMode, trackpadSpeed, holdThenDrag, reverseScrolling, followPointer, thumbnailHold, gestures, pinch
        // Keyboard and Dictation.
        /// Keyboard for Text Fields (TextFieldKeyboard).
        case textFields
        /// The Keys group: Arrow Keys, Function Keys, Keyboard When Apps Opens (AppsKeyboard), Hold to Lock Modifiers, Dictated
        /// Line Breaks and its record, Send ⌘ Shortcuts.
        case hideThumbnails, clipboard, keys
        // Game Controllers: Game Controller, then Touch Controller.
        case gameController
        // Apple Pencil: Pencil Pressure and Tilt and the three under it.
        case pencil
        // Files and Photos.
        case sendFiles, getFiles, syncFolder
        // Recording: Start Recording and Record Sound.
        case recording
        // Connection and Security.
        /// Connection Test's row (Noah, 2026-12-23), first on the page.
        case connectionTest
        case directWireless
        /// "SillHost keeps these until it quits.": after Direct Wireless.
        case sillHostNote
        /// Away from home: Paired, or Pair This iPad….
        case awayFromHome
        /// High Frame Rate Away: this device's, right under it (#561).
        case highFrameRateAway
        /// This device's name.
        case name, keepInBackground
        /// Live Activities (LiveActivities; Noah, 2026-12-26): the switch, and under it each kind with its tick.
        case liveActivities
        case unlock
        // Look.
        /// Hinge Down When Sideways (CoverTurning) after Around the Camera, both the iPhone Duo's; then Hide Aa When It Can’t
        /// Be Used (AaButton; Noah, 2026-12-23), every device's.
        case appIcon, cameraCorner, hingeDown, hideAa
        // About and Help: Take the Tour, What's New and Set Up Sill Again, then Sponsors and Contributors.
        case tour, thanks
        // Connection Test's own pages (`Deep`).
        case testTop, testParts, testMore, figuresFirst, figuresRest

        enum Kind: Equatable { case setting, notice, structure }

        var kind: Kind {
            switch self {
            case .notices, .problem, .appliesNote, .sillHostNote, .macStatus: return .notice
            case .favorites, .menus, .version, .deviceHeading, .testTop, .testParts, .testMore, .figuresFirst, .figuresRest: return .structure
            default: return .setting
            }
        }

        /// The Mac's (set for every device that streams from it, or about the Mac itself), shown only while the Mac's
        /// settings do; the rest are this device's own.
        var macs: Bool {
            switch self {
            case .notices, .stream, .problem, .virtualDisplay, .virtualDesktop, .hdr, .prioritizeSpeed, .appliesNote,
                 .startOnVirtual, .bringWindows, .sendAudio, .directWireless, .sillHostNote, .awayFromHome:
                return true
            default:
                return false
            }
        }
    }

    /// The first screen's rows: the Mac's four (Quality, Resolution and Frame Rate, then Full Screen), Favorites, then the menus
    /// and the version. Full Screen is this device's, but goes with the Mac's card (Noah, 2026-11-12: after Frame Rate).
    static let firstScreenRows: [Row] = [.notices, .stream, .fullScreen, .favorites, .menus, .version]

    /// Each page's rows in order (Noah, 2026-12-21, as told him): the page's main switch or mode first; a row that
    /// depends on another directly under it, as today; otherwise today's order; the Mac's rows (for every device)
    /// before this device's.
    static func rows(_ page: Page) -> [Row] {
        switch page {
        case .picture:
            // Stats for Nerds last, after Picture in Picture (the brief of 2026-12-21).
            return [.virtualDisplay, .virtualDesktop, .hdr, .prioritizeSpeed, .appliesNote, .startOnVirtual, .bringWindows,
                    .smoothing, .evenMotion, .largerPicture, .startInFullScreen, .shake, .pictureInPicture, .statsForNerds]
        // In the order its name says them.
        case .sound: return [.sendAudio, .camera, .microphone]
        case .touch: return [.touchMode, .trackpadSpeed, .holdThenDrag, .reverseScrolling, .followPointer, .thumbnailHold, .gestures, .pinch]
        case .keyboard: return [.textFields, .hideThumbnails, .clipboard, .keys]
        case .controllers: return [.gameController]
        case .pencil: return [.pencil]
        case .files: return [.sendFiles, .getFiles, .syncFolder]
        case .recording: return [.recording]
        case .connection: return [.connectionTest, .directWireless, .sillHostNote, .awayFromHome, .highFrameRateAway, .name, .keepInBackground, .liveActivities, .unlock]
        case .look: return [.appIcon, .cameraCorner, .hingeDown, .hideAa]
        case .about: return [.tour, .thanks]
        }
    }

    /// A row that hangs under another and follows it on its page (Start on the Virtual Desktop and Bring Windows to the
    /// Desktop under the Virtual Desktop, after the note that closes the Mac's rows, whose "every device" is not true of
    /// them).
    static let hangsUnder: [Row: Row] = [.startOnVirtual: .virtualDesktop, .bringWindows: .virtualDesktop]

    /// The page a row is on; nil for the first screen's and for what `content` places.
    static func page(of row: Row) -> Page? {
        Page.allCases.first { rows($0).contains(row) }
    }

    // MARK: - What shows here

    /// What this device and this Mac have now, which decides which rows show, so which menus and what their summaries
    /// say. The panel fills it from the same tests its rows make.
    struct Here: Equatable {
        /// The Mac's settings have come (an older Mac's never do: "Update Sill").
        var macSettings = true
        /// The Mac has the Virtual Desktop's setting.
        var virtualDesktop = false
        /// The Mac can stream HDR and this device's screen shows it.
        var hdr = false
        /// The Mac has Direct Wireless Connection's.
        var directWireless = false
        /// The Mac said whether this device is paired (Away from home).
        var awayFromHome = false
        /// The Mac has sound (Mute's row, Record Sound's).
        var macHasSound = false
        var microphone = false
        var iPad = false
        /// The three switches under Pencil Pressure and Tilt.
        var pencilRowsUnder = false
        /// The touch controller's Trackpad, while Touch Controller is on.
        var controllerTrackpad = false
        var pictureInPicture = false
        /// This device's screen shows more than 60 fps (High Frame Rate Away, Even Motion; EvenMotion.offered).
        var fastScreen = false
        var largerPicture = false
        /// Hide Thumbnails While Typing (an iPhone's).
        var hideThumbnails = false
        /// Arrow Keys (an iPhone's).
        var arrowKeys = false
        /// Send ⌘ Shortcuts to ‹Mac› (the iPad app on a Mac).
        var macKeyCommands = false
        /// Touch Mode (not on a Mac).
        var touchMode = true
        /// Set Up Sill Again, in the tour's group (not on a Mac that runs the iPad app, which has no first-time setup).
        var setup = false
        var clipboard = false
        var sendFiles = false
        var getFiles = false
        var syncFolder = false
        var camera = false
        var unlock = false
        /// This device has a kind of Live Activity (LiveActivities.kinds).
        var liveActivities = false
        /// Full Screen's rows (the stream screen gives them).
        var fullScreen = true
        var appIcon = false
        /// An iPhone Duo (Hinge Down When Sideways).
        var duo = false
        /// Around the Camera: an iPhone Duo, or an iPhone whose Dynamic Island iOS reports (CameraCorner.offers).
        var aroundCamera = false
        // The rows in a group that hang on the Mac, or on another switch among them (`shows(_ setting:)`).
        /// Fill the Picture under Virtual Display; Open Apps on the Virtual Desktop under it, from an older Mac; Fill the Desktop
        /// under Bring Windows to the Desktop.
        var fillPicture = false, virtualDesktopApps = false, fillDesktop = false
        /// Camera: Front | Back and Mirror Camera; Rotate on ‹Mac› under Pinch.
        var cameraRowsUnder = false, rotate = false
        /// The rows under Share Clipboard, Include Images among them where the Mac takes images.
        var clipboardRowsUnder = false, clipboardImages = false
        /// Standard Function Keys; a hardware keyboard's Use Option as ⌘ and Caps Lock.
        var standardFunctionKeys = false, optionAsCommand = false, capsLock = false
        /// Show Sync Notices under Sync the Sill Folder, and Include This ‹device›’s Changes under that.
        var syncNotices = false, syncOwnNotices = false
        /// Pair This ‹device›…, while it is not paired.
        var pairsHere = false

        init() {}
    }

    /// Whether `row` shows anything here.
    static func shows(_ row: Row, _ h: Here) -> Bool {
        switch row {
        case .notices, .problem, .appliesNote, .sillHostNote: return h.macSettings
        case .macStatus: return !h.macSettings
        case .stream, .virtualDisplay, .prioritizeSpeed, .bringWindows, .sendAudio: return h.macSettings
        case .virtualDesktop, .startOnVirtual: return h.macSettings && h.virtualDesktop
        case .hdr: return h.macSettings && h.hdr
        case .directWireless: return h.macSettings && h.directWireless
        case .awayFromHome: return h.macSettings && h.awayFromHome
        case .fullScreen, .startInFullScreen, .shake: return h.fullScreen
        case .favorites, .menus, .version, .deviceHeading, .testTop, .testParts, .testMore, .figuresFirst, .figuresRest, .connectionTest: return true
        case .smoothing, .trackpadSpeed, .holdThenDrag, .reverseScrolling, .followPointer, .thumbnailHold, .gestures,
             .pinch, .textFields, .keys, .gameController, .recording,
             .name, .keepInBackground, .tour, .thanks, .statsForNerds, .hideAa:
            return true
        case .evenMotion: return h.fastScreen
        case .largerPicture: return h.largerPicture
        case .pictureInPicture: return h.pictureInPicture
        case .highFrameRateAway: return h.fastScreen
        case .microphone: return h.microphone
        case .touchMode: return h.touchMode
        case .hideThumbnails: return h.hideThumbnails
        case .clipboard: return h.clipboard
        case .pencil: return h.iPad
        case .sendFiles: return h.sendFiles
        case .getFiles: return h.getFiles
        case .syncFolder: return h.syncFolder
        case .camera: return h.camera
        case .unlock: return h.unlock
        case .liveActivities: return h.liveActivities
        case .appIcon: return h.appIcon
        case .cameraCorner: return h.aroundCamera
        case .hingeDown: return h.duo
        }
    }

    /// The menus that show here, in order: a page with no row here does not (Apple Pencil on an iPhone). A page with the Mac's rows shows while they load, or for a Mac that
    /// cannot send them, where its first line says so.
    static func menus(_ h: Here) -> [Page] {
        Page.allCases.filter { page in
            rows(page).contains { $0.kind == .setting && (shows($0, h) || ($0.macs && !h.macSettings)) }
        }
    }

    /// What a screen shows, in two parts for SettingsPane.Layout: the Mac's (`mac`, under the header) and this
    /// device's (`device`). One column runs them together; in the Duo's book pose each has its page.
    struct Content: Equatable {
        var mac: [Row]
        var device: [Row]
        /// The two parts around a fold (the book pose's): the Mac's on the leading page, this device's on the other;
        /// a page with no Mac's rows is read as a book is, its first half (the odd one more) on the leading page and
        /// the rest on the other, so neither page stands empty.
        var aroundFold: (leading: [Row], trailing: [Row]) {
            guard mac.isEmpty else { return (mac, device) }
            let half = (device.count + 1) / 2
            return (Array(device.prefix(half)), Array(device.dropFirst(half)))
        }

        static func == (a: Content, b: Content) -> Bool { a.mac == b.mac && a.device == b.device }
    }

    /// The first screen here: the callouts (a refused change's among them) and the card, or, while the Mac's settings
    /// do not show, the line that says why; Full Screen; Favorites; then the menus and the version.
    static func firstScreen(_ h: Here) -> Content {
        let mac: [Row] = (h.macSettings ? [.notices, .stream] : [.macStatus]) + (h.fullScreen ? [.fullScreen] : []) + [.favorites]
        return Content(mac: mac, device: [.menus, .version])
    }

    /// `page` here: the Mac's rows that show (after a refused change's callout; or the line that says why they do not),
    /// then, where there are both, "This iPad" over this device's.
    static func content(_ page: Page, _ h: Here) -> Content {
        let all = rows(page)
        var mac = all.filter { $0.macs && shows($0, h) }
        let hasMacs = all.contains { $0.macs && $0.kind == .setting }
        if hasMacs { mac = h.macSettings ? [.problem] + mac : [.macStatus] }
        // Connection Test is about both, and leads its page whoever's rows follow.
        if all.contains(.connectionTest) { mac = [.connectionTest] + mac }
        let device = all.filter { !$0.macs && $0 != .connectionTest && shows($0, h) }
        return Content(mac: mac, device: mac.isEmpty || device.isEmpty ? device : [.deviceHeading] + device)
    }

    // MARK: - The summaries

    /// The line under a menu's name: what its page holds here (`summaryItems`).
    static func summary(_ page: Page, _ h: Here, device: String) -> String { line(summaryItems(page, h, device: device)) }

    /// Some of it as a line: between commas, the first word a capital.
    static func line(_ items: [String]) -> String { capitalized(items.joined(separator: ", ")) }

    /// What a menu's page holds here, in its order. New words for people (Noah reads them in the pull request).
    static func summaryItems(_ page: Page, _ h: Here, device: String) -> [String] {
        var items: [String] = []
        func add(_ item: String, _ when: Bool = true) { if when { items.append(item) } }
        switch page {
        case .picture:
            add("Virtual Display", h.macSettings)
            add("Virtual Desktop", h.macSettings && h.virtualDesktop)
            add("encoding speed", h.macSettings)
            add("smoothing")
            add("Even Motion", h.fastScreen)
            add("Larger Picture", h.largerPicture)
            add("full screen", h.fullScreen)
            add("Picture in Picture", h.pictureInPicture)
            add("Stats for Nerds")
        case .sound:
            add("Send Audio", h.macSettings)
            add("Mute", h.macSettings && h.macHasSound)
            switch (h.camera, h.microphone) {
            case (true, true): add("the camera and microphone")
            case (true, false): add("the camera")
            case (false, true): add("the microphone")
            case (false, false): break
            }
        case .touch:
            add("Touch Mode", h.touchMode)
            add("Trackpad Speed")
            add("Hold, Then Drag")
            add("scrolling")
            add("gestures")
            add("pinch")
        case .keyboard:
            add("text fields")
            add("the clipboard", h.clipboard)
            add("arrow keys", h.arrowKeys)
            add("function keys")
            add("the Apps list")
            add("modifier keys")
            add("dictated line breaks")
            add("⌘ shortcuts", h.macKeyCommands)
        case .controllers:
            add("a connected controller")
            add("the touch controller")
        case .pencil:
            add("pressure and tilt", h.iPad)
            add("Ignore Fingers", h.iPad && h.pencilRowsUnder)
            add("smoothing", h.iPad && h.pencilRowsUnder)
        case .files:
            switch (h.sendFiles, h.getFiles) {
            case (true, true): add("send and get files and photos")
            case (true, false): add("send files and photos")
            case (false, true): add("get files and photos")
            case (false, false): break
            }
            add("the Sill Folder", h.syncFolder)
        case .recording:
            add("Start Recording")
            add("its sound", h.macHasSound)
        case .connection:
            add("a connection test")
            add("direct wireless", h.macSettings && h.directWireless)
            add("away from home", h.macSettings && h.awayFromHome)
            add("this \(device)’s name")
            add("the background")
            add("Live Activities", h.liveActivities)
            add("Unlock", h.unlock)
        case .look:
            add("App Icon", h.appIcon)
            add("Around the Camera", h.aroundCamera)
            add("turning sideways", h.duo)
            add("the Aa button")
        case .about:
            add("the tour")
            add("What’s New")
            add("setup", h.setup)
            add("Sponsors and Contributors")
        }
        return items
    }

    /// The first letter a capital: "the tour, …" starts "The tour, …"; "⌘ shortcuts" and a name stay as they are.
    static func capitalized(_ line: String) -> String {
        guard let first = line.first else { return line }
        return first.uppercased() + line.dropFirst()
    }

    // MARK: - Opening at a row

    /// DEBUG `-SillSettingsScroll <key>`: the row it opens Settings at (its page, scrolled to it), for a harness photo.
    /// Every key that went to a row before the menus goes to the row's group now.
    static func anchor(_ key: String) -> Row? {
        switch key {
        case "gestures": return .gestures
        case "sound": return .sendAudio
        case "mute": return .sendAudio
        case "reverse": return .reverseScrolling
        case "follow": return .followPointer
        case "touch": return .touchMode
        case "speed": return .trackpadSpeed
        case "commands": return .keys
        case "hold": return .thumbnailHold
        case "textfields": return .textFields
        case "typing": return .hideThumbnails
        case "clipboard", "clipboardgroup": return .clipboard
        case "pinch": return .pinch
        case "pip": return .pictureInPicture
        case "holddrag": return .holdThenDrag
        case "fullscreen": return .fullScreen
        case "vdesk": return .virtualDesktop
        case "hdr": return .hdr
        case "fill": return .virtualDisplay         // Fill the Picture, under Virtual Display (issue #518)
        case "start": return .startOnVirtual
        case "bring": return .bringWindows
        case "keys": return .keys
        case "camera": return .camera
        case "cameracorner": return .cameraCorner
        case "hinge": return .hingeDown
        case "aa": return .hideAa
        case "appicon": return .appIcon
        case "recording": return .recording
        case "pencil": return .pencil
        case "files": return .sendFiles
        case "getfiles": return .getFiles
        case "sync": return .syncFolder
        case "thanks": return .thanks
        case "name": return .name
        case "gamepad": return .gameController
        case "mic": return .microphone
        case "unlock": return .unlock
        case "background": return .keepInBackground
        case "live": return .liveActivities
        case "direct": return .directWireless
        case "test": return .connectionTest
        case "away": return .awayFromHome
        case "awayrate": return .highFrameRateAway
        case "smoothing": return .smoothing
        case "evenmotion": return .evenMotion
        case "tour", "setup": return .tour          // Set Up Sill Again is in the tour's group
        case "stats": return .statsForNerds
        default: return nil
        }
    }

    /// Every key `anchor` takes, for the check and docs/BUILD-AND-RUN.md.
    static let anchorKeys = ["gestures", "sound", "mute", "reverse", "follow", "touch", "speed", "commands", "hold", "textfields", "typing",
                             "clipboard", "clipboardgroup", "pinch", "pip", "holddrag", "fullscreen", "vdesk", "hdr", "fill", "start", "bring", "keys",
                             "camera", "cameracorner", "hinge", "aa", "appicon", "recording", "pencil", "files", "getfiles", "sync", "thanks",
                             "name", "gamepad", "mic", "unlock", "background", "live", "direct", "test", "away", "awayrate", "smoothing", "evenmotion", "tour",
                             "setup", "stats"]

    /// DEBUG `-SillSettingsPage <page>` (a Page's raw value): Settings opens on that page, for a harness photo; else the
    /// page of `-SillSettingsScroll`'s row; else the first screen, as Settings always opens.
    static func startPage(page: String?, scroll: String?) -> Page? {
        if let page, let p = Page(rawValue: page) { return p }
        return scroll.flatMap(anchor).flatMap { self.page(of: $0) }
    }
}
