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

    /// The twelve menus, in their order on the first screen. Bar and Keys (Noah, 2026-12-27: "this and any other specifically
    /// menu related items should now reside in a new menu"): all that is only about Sill's bar and its row of keys.
    enum Page: String, CaseIterable, Equatable, Hashable {
        case picture, sound, touch, bar, keyboard, controllers, pencil, files, recording, connection, look, about

        /// The menu's name, and its page's title.
        var title: String {
            switch self {
            case .picture: return String(localized: "Picture and Display")
            case .sound: return String(localized: "Sound, Camera and Microphone")
            case .touch: return String(localized: "Touch and Trackpad")
            case .bar: return String(localized: "Bar and Keys")
            case .keyboard: return String(localized: "Keyboard and Dictation")
            case .controllers: return String(localized: "Game Controllers")
            case .pencil: return String(localized: "Apple Pencil")
            case .files: return String(localized: "Files and Photos")
            case .recording: return String(localized: "Recording (Settings page)", defaultValue: "Recording", comment: "The title of the page with Start Recording and Record Sound")
            case .connection: return String(localized: "Connection and Security")
            case .look: return String(localized: "Look")
            case .about: return String(localized: "About and Help")
            }
        }
    }

    /// The first screen's heading over the menus.
    static let moreSettings = String(localized: "More Settings")
    /// A page's way back, at its top: the first screen's name.
    static let back = String(localized: "Settings")
    /// VoiceOver's hint on a menu: where it goes.
    static let menuHint = String(localized: "Opens its settings.")
    /// VoiceOver's hint on the way back.
    static let backHint = String(localized: "Goes back to the first page of Settings.")

    /// Pages under a menu's (Connection Test, docs/connection-test-plan.md): the test over Connection and Security, and every
    /// figure over the test. Each slides over the one before it, as a menu's page does over the first screen.
    enum Deep: String, CaseIterable, Equatable, Hashable {
        case test, figures

        var title: String { self == .test ? String(localized: "Connection Test") : String(localized: "All Figures") }
        /// The way back, by the page it goes to, and VoiceOver's hint on it.
        var back: String { self == .test ? String(localized: "Connection") : String(localized: "Test") }
        var backHint: String { self == .test ? String(localized: "Goes back to Connection and Security.") : String(localized: "Goes back to the test.") }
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
        /// Which rows every device shares (SettingsLook.applies): after the Mac's rows.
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
        case touchMode, trackpadSpeed, holdThenDrag, reverseScrolling, followPointer, gestures, pinch
        // Bar and Keys.
        /// Key Row, which opens its editor (KeyRowEditor); then the row's switches: Arrow Keys, Function Keys and Standard Function
        /// Keys, Sound Key, Hold to Lock Modifiers.
        case keyRow, rowKeys
        /// Hide Aa When It Can’t Be Used (AaButton; Noah, 2026-12-23), every device's.
        case hideAa
        /// Hold to Show Window Controls, and Hide Thumbnails While Typing (an iPhone's): the bar's thumbnails.
        case thumbnailHold, hideThumbnails
        // Keyboard and Dictation.
        /// Keyboard for Text Fields (TextFieldKeyboard).
        case textFields
        /// Autocorrect and Suggestions (SystemSuggestions).
        case suggestions
        case clipboard
        /// Laptop Keyboard and, while it is on, Controls in the Crease and Swipe to Type under it (an iPhone Duo's): the keyboard's, not
        /// the bar's, so they stay here in a section of their own.
        case laptopKeys
        /// Keyboard When Apps Opens (AppsKeyboard), Dictated Line Breaks and its record, Send ⌘ Shortcuts, a hardware keyboard's keys.
        case keys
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
        case startOnLastWindow, name, keepInBackground
        /// Live Activities (LiveActivities; Noah, 2026-12-26): the switch, and under it each kind with its tick.
        case liveActivities
        case unlock
        // Look.
        /// Hinge Down When Sideways (CoverTurning) after Around the Camera, both the iPhone Duo's; then Language (AppLanguage; Noah,
        /// 2026-12-25), the one row here that leaves Sill, for iOS's own page.
        case appIcon, cameraCorner, hingeDown, language
        // About and Help: Take the Tour, Settings Tour, What's New and Set Up Sill Again, the Tip Jar (TipJar, while the App Store sells
        // tips here), then Sponsors and Contributors.
        case tour, tips, thanks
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
        case .touch: return [.touchMode, .trackpadSpeed, .holdThenDrag, .reverseScrolling, .followPointer, .gestures, .pinch]
        // The keys, then the bar's buttons and thumbnails. Start in Full Screen and Shake to Show Controls stay on Picture and
        // Display, where they were (Noah, 2026-12-27).
        case .bar: return [.keyRow, .rowKeys, .hideAa, .thumbnailHold, .hideThumbnails]
        case .keyboard: return [.textFields, .suggestions, .clipboard, .laptopKeys, .keys]
        case .controllers: return [.gameController]
        case .pencil: return [.pencil]
        case .files: return [.sendFiles, .getFiles, .syncFolder]
        case .recording: return [.recording]
        case .connection: return [.connectionTest, .directWireless, .sillHostNote, .awayFromHome, .highFrameRateAway, .startOnLastWindow, .name, .keepInBackground, .liveActivities, .unlock]
        case .look: return [.appIcon, .cameraCorner, .hingeDown, .language]
        case .about: return [.tour, .tips, .thanks]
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
        /// Controls in the Crease and Swipe to Type, under Laptop Keyboard while that is on.
        var laptopKeyboardRowsUnder = false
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
        /// An iPhone Duo (Hinge Down When Sideways, Use When Open Flat).
        var duo = false
        /// Laptop Keyboard and what hangs on it (an iPhone Duo's and an iPad's: LaptopScreen.offered).
        var laptopKeyboard = false
        /// Around the Camera: an iPhone Duo, or an iPhone whose Dynamic Island iOS reports (CameraCorner.offers).
        var aroundCamera = false
        /// Sill has more than one language (AppLanguage), on an iPhone or iPad: iOS's page for it is not on a Mac.
        var language = false
        /// Sill keeps what was watched on a Mac (StreamClient+QuickOpen), which a build without the App Group does not.
        var remembersWindows = false
        /// The Tip Jar (TipStore.offered): its switch is on and the App Store returned a tip.
        var tips = false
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
             .pinch, .textFields, .suggestions, .keyRow, .rowKeys, .keys, .gameController, .recording,
             .name, .keepInBackground, .tour, .thanks, .statsForNerds, .hideAa:
            return true
        case .evenMotion: return h.fastScreen
        case .largerPicture: return h.largerPicture
        case .pictureInPicture: return h.pictureInPicture
        case .highFrameRateAway: return h.fastScreen
        case .startOnLastWindow: return h.remembersWindows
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
        case .laptopKeys: return h.laptopKeyboard
        case .language: return h.language
        case .tips: return h.tips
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
    static func line(_ items: [String]) -> String { capitalized(items.joined(separator: listSeparator)) }

    private static var listSeparator: String {
        String(localized: "ListSeparator", defaultValue: ", ", comment: "Between the items of a list but the last two")
    }

    /// What a menu's page holds here, in its order. New words for people (Noah reads them in the pull request).
    static func summaryItems(_ page: Page, _ h: Here, device: String) -> [String] {
        var items: [String] = []
        func add(_ item: String, _ when: Bool = true) { if when { items.append(item) } }
        switch page {
        case .picture:
            add(String(localized: "Virtual Display"), h.macSettings)
            add(String(localized: "Virtual Desktop"), h.macSettings && h.virtualDesktop)
            add(String(localized: "encoding speed"), h.macSettings)
            add(String(localized: "smoothing (the picture)", defaultValue: "smoothing", comment: "In the line under Picture and Display: Picture Smoothing"))
            add(String(localized: "Even Motion"), h.fastScreen)
            add(String(localized: "Larger Picture"), h.largerPicture)
            add(String(localized: "full screen"), h.fullScreen)
            add(String(localized: "Picture in Picture"), h.pictureInPicture)
            add(String(localized: "Stats for Nerds"))
        case .sound:
            add(String(localized: "Send Audio"), h.macSettings)
            add(String(localized: "Mute"), h.macSettings && h.macHasSound)
            switch (h.camera, h.microphone) {
            case (true, true): add(String(localized: "the camera and microphone"))
            case (true, false): add(String(localized: "the camera"))
            case (false, true): add(String(localized: "the microphone"))
            case (false, false): break
            }
        case .touch:
            add(String(localized: "Touch Mode"), h.touchMode)
            add(String(localized: "Trackpad Speed"))
            add(String(localized: "Hold, Then Drag"))
            add(String(localized: "scrolling", comment: "In the line under Touch and Trackpad: Reverse Scrolling"))
            add(String(localized: "gestures", comment: "In the line under Touch and Trackpad: Three-Finger Gestures"))
            add(String(localized: "pinch", comment: "In the line under Touch and Trackpad: what Pinch does"))
        case .bar:
            add(String(localized: "your keys"))
            add(String(localized: "arrow keys"), h.arrowKeys)
            add(String(localized: "function keys"))
            add(String(localized: "the Sound key"))
            add(String(localized: "modifier keys"))
            add(String(localized: "the Aa button"))
            add(String(localized: "thumbnails", comment: "In the line under Bar and Keys: Hold to Show Window Controls, Hide Thumbnails While Typing"))
        case .keyboard:
            add(String(localized: "text fields"))
            add(String(localized: "autocorrect"))
            add(String(localized: "the clipboard"), h.clipboard)
            add(String(localized: "Laptop Keyboard"), h.laptopKeyboard)
            add(String(localized: "the Apps list"))
            add(String(localized: "dictated line breaks"))
            add(String(localized: "⌘ shortcuts"), h.macKeyCommands)
        case .controllers:
            add(String(localized: "a connected controller"))
            add(String(localized: "the touch controller"))
        case .pencil:
            add(String(localized: "pressure and tilt"), h.iPad)
            add(String(localized: "Ignore Fingers"), h.iPad && h.pencilRowsUnder)
            add(String(localized: "smoothing (Apple Pencil’s lines)", defaultValue: "smoothing", comment: "In the line under Apple Pencil: Smooth Pencil Lines"), h.iPad && h.pencilRowsUnder)
        case .files:
            switch (h.sendFiles, h.getFiles) {
            case (true, true): add(String(localized: "send and get files and photos"))
            case (true, false): add(String(localized: "send files and photos"))
            case (false, true): add(String(localized: "get files and photos"))
            case (false, false): break
            }
            add(String(localized: "the Sill Folder"), h.syncFolder)
        case .recording:
            add(String(localized: "Start Recording"))
            add(String(localized: "its sound"), h.macHasSound)
        case .connection:
            add(String(localized: "a connection test"))
            add(String(localized: "direct wireless"), h.macSettings && h.directWireless)
            add(String(localized: "away from home"), h.macSettings && h.awayFromHome)
            add(String(localized: "this \(device)’s name"))
            add(String(localized: "the background"))
            add(String(localized: "Live Activities"), h.liveActivities)
            add(String(localized: "Unlock"), h.unlock)
        case .look:
            add(String(localized: "App Icon"), h.appIcon)
            add(String(localized: "Around the Camera"), h.aroundCamera)
            add(String(localized: "turning sideways"), h.duo)
            add(String(localized: "language"), h.language)
        case .about:
            add(String(localized: "the tour"))
            add(String(localized: "What’s New"))
            add(String(localized: "setup", comment: "In the line under About and Help: Set Up Sill Again"), h.setup)
            add(String(localized: "the Tip Jar"), h.tips)
            add(String(localized: "Sponsors and Contributors"))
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
        case "commands", "dictation": return .keys
        case "hold": return .thumbnailHold
        case "textfields": return .textFields
        case "suggestions": return .suggestions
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
        case "keys": return .rowKeys
        case "keyrow": return .keyRow
        case "shake": return .shake
        case "laptop": return .laptopKeys
        case "camera": return .camera
        case "cameracorner": return .cameraCorner
        case "hinge": return .hingeDown
        case "aa": return .hideAa
        case "language": return .language
        case "appicon": return .appIcon
        case "recording": return .recording
        case "pencil": return .pencil
        case "files": return .sendFiles
        case "getfiles": return .getFiles
        case "sync": return .syncFolder
        case "tips": return .tips
        case "thanks": return .thanks
        case "name": return .name
        case "gamepad": return .gameController
        case "mic": return .microphone
        case "unlock": return .unlock
        case "background": return .keepInBackground
        case "last": return .startOnLastWindow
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
                             "clipboard", "clipboardgroup", "pinch", "pip", "holddrag", "fullscreen", "vdesk", "hdr", "fill", "start", "bring", "keys", "keyrow", "shake", "laptop", "dictation",
                             "camera", "cameracorner", "hinge", "aa", "language", "appicon", "recording", "pencil", "files", "getfiles", "sync", "tips", "thanks",
                             "name", "gamepad", "mic", "unlock", "background", "live", "direct", "test", "away", "awayrate", "smoothing", "evenmotion", "tour",
                             "setup", "stats"]

    /// DEBUG `-SillSettingsPage <page>` (a Page's raw value): Settings opens on that page, for a harness photo; else the
    /// page of `-SillSettingsScroll`'s row; else the first screen, as Settings always opens.
    static func startPage(page: String?, scroll: String?) -> Page? {
        if let page, let p = Page(rawValue: page) { return p }
        return scroll.flatMap(anchor).flatMap { self.page(of: $0) }
    }
}
