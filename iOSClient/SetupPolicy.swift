import Foundation

// Sill's first-time setup on an iPhone and an iPad (Noah, 2026-12-26: "spin up a first-time setup for the app, not the
// device, for the app, that asks you about which you would prefer and sets those settings"; docs/first-run-setup-plan.md):
// who sees it, its pages, where each starts, and what Continue stores. It asks for this device's own preferences and pairs
// nothing: it ends at the connect screen as it always was.
//
// Pure: Foundation and the settings' own rules, so Tests/checks/setup plays it. The words are SetupCopy's, the places
// SetupLayout's; SetupScreen draws it and SetupMemory reads and writes what is kept.

/// The setup's pages, in their order.
enum SetupPage: String, CaseIterable, Equatable, Hashable, Sendable {
    case welcome, touch, keyboard, sound, desktop, icon, camera, find
}

enum SetupPolicy {
    // MARK: Who sees it

    /// What is kept of it (UserDefaults): `owed` from a new person's first launch until the setup ends, then `version`, which
    /// is also what a device that already had Sill gets at once. A setup left by quitting is owed still, and starts again
    /// at Welcome; what was confirmed with Continue by then stays.
    static let key = "Sill.setup"
    /// `later` is a setup put off: something from outside opened Sill before its questions were asked (`gaveWay`).
    static let owed = 0
    static let version = 1
    static let later = -1
    /// Every setting of Sill's that the setup asks for, and every one a device that has used Sill holds, begins so.
    static let prefix = "Sill"

    /// What a launch does: whether the setup is shown, and what of `key` is written before anything else runs.
    struct Launch: Equatable {
        var shows: Bool
        var write: Int?
    }

    /// A new person is a device on which Sill has stored nothing: no key of its own that begins with `prefix`, and no saved Mac
    /// (Noah: anyone who already uses Sill keeps what they have and never sees it). `stored` is `key`, `keys` the names Sill's
    /// own defaults hold, never a launch argument's. A device the setup is owed on that has a saved Mac all the same used an
    /// older Sill meanwhile, which knows no setup: not new any more. One it was put off on (`later`) sees it at this launch, whatever
    /// that first session stored and paired. Never on a Mac that runs the iPad app (`onMac`).
    static func launch(stored: Int?, keys: [String], savedMac: Bool, onMac: Bool) -> Launch {
        if onMac { return Launch(shows: false, write: nil) }
        if let stored, stored > owed { return Launch(shows: false, write: nil) }
        if stored == later { return Launch(shows: true, write: nil) }
        if savedMac { return Launch(shows: false, write: version) }
        if stored != nil { return Launch(shows: true, write: nil) }
        return keys.contains { $0.hasPrefix(prefix) } ? Launch(shows: false, write: version) : Launch(shows: true, write: owed)
    }

    /// Someone who already used Sill, at their first launch of a build with a setup: `launch` passed them with nothing kept before
    /// (`stored`). True at that one launch, which is when a setting that is on for new people alone is stored off for them
    /// (DesktopPick.start). A device that holds any word of the setup's ran such a build already, and nothing changes under it.
    static func usedBefore(stored: Int?, launch: Launch) -> Bool { stored == nil && launch.write == version }

    /// A new person's search for a Mac waits for the page that says why iOS asks; one put off let it go then, and iOS has asked.
    static func holdsSearch(stored: Int?) -> Bool { stored != later }

    // MARK: Put off

    /// A pairing code scanned with the Camera, or a file, opened Sill while the setup was on screen: what it came for goes first,
    /// untouched, and the setup is put off to the next opening. Not for someone who had every question already (`asked`: they came
    /// to the last page, Continue or Not Now): Find your Mac sends them to that very code, and it is over.
    static func gaveWay(asked: Bool) -> Int { asked ? version : later }

    /// Whether `page` has every question behind it.
    static func asked(at page: SetupPage) -> Bool { page == .find }

    /// The next opening is the next launch (`launch`), or Sill coming back to the front after `awayLeast` seconds out of sight: less
    /// is a glance at another app. Never over a session, a connection or a pairing in any of Sill's windows, nor over a link or a
    /// file that waits (`busy`): then the opening after that.
    static func opens(stored: Int?, away: Double?, busy: Bool) -> Bool {
        guard stored == later, !busy, let away else { return false }
        return away >= awayLeast
    }
    static let awayLeast = 60.0

    // MARK: The pages

    /// The Desktop page asks for a setting of the Mac's, which waits on this device until a Mac takes it (SetupCarry,
    /// StreamClient+Setup). `false` hides the page but in the harness.
    static let desktopOffered = true
    /// Its answer, kept on this device (UserDefaults, a Bool): true for A Virtual Desktop, false for Just Your Mac’s Screens; nothing
    /// after Not Now. It stays there once a Mac took it: a Mac paired later is asked the same.
    static let desktopKey = "Sill.setupDesktop"

    /// The pages here: the icon's where iOS can change it, the camera's where Settings offers Around the Camera, the desktop's where
    /// a Mac can take it; run again from Settings (`again`), without Welcome and Find Your Mac, the desktop's where this Mac's switch can
    /// be turned (`desktopNow`).
    static func pages(icon: Bool, camera: Bool, desktop: Bool = desktopOffered, again: Bool) -> [SetupPage] {
        SetupPage.allCases.filter { page in
            switch page {
            case .welcome, .find: return !again
            case .desktop: return desktop
            case .icon: return icon
            case .camera: return camera
            case .touch, .keyboard, .sound: return true
            }
        }
    }

    /// Set Up Sill Again's Desktop page sets this session's Mac, so it is there where Settings' own switch can be turned: the Mac says
    /// whether its Virtual Desktop is on (`on`; nil on one without it, and until its settings came), this device is paired with it, and
    /// it can make one, or has it on already (`available`, as the Mac says).
    static func desktopNow(on: Bool?, paired: Bool, available: Bool?) -> Bool {
        guard let on, paired else { return false }
        return on || available != false
    }

    /// The page to be on when the pages changed under `page` (iOS says what a Duo is a moment after the launch): itself, or the
    /// nearest one before it that is still there.
    static func settled(_ page: SetupPage, in pages: [SetupPage]) -> SetupPage {
        if pages.contains(page) { return page }
        let all = SetupPage.allCases
        let at = all.firstIndex(of: page) ?? 0
        return all[..<at].last { pages.contains($0) } ?? pages.first ?? page
    }
}

/// What Find your Mac says.
enum SetupFinds: Equatable {
    /// Sill looks for a Mac, and iOS asks for the local network as it starts.
    case asks
    /// It looks, and iOS asked before: the setup was put off.
    case looks
    /// Found already: the Macs this device is paired with, the last used first.
    case known([String])

    static func of(macs: [String], holdsSearch: Bool) -> SetupFinds {
        macs.isEmpty ? (holdsSearch ? .asks : .looks) : .known(macs)
    }
    var knows: Bool { if case .known = self { return true } else { return false } }
}

/// What the pages ask, as picked: a new person's, each page starting on its first choice (Noah, 2026-12-26, of the touch, the
/// desktop and the keyboard page: the one selected is "the top option"). Only Continue stores it, so Not Now leaves every setting
/// at Sill's own default, which for the keyboard is another (`TextFieldKeyboard.defaultOn`).
struct SetupPicks: Equatable {
    var touch = TouchMode.direct
    /// Keyboard for Text Fields: the keyboard comes up by itself.
    var keyboardByItself = true
    /// Mute, this device's own.
    var muted = false
    /// The Mac's Virtual Desktop, on; else its own screens alone.
    var ownDesktop = true
    var icon = AppIconChoice.standard
    var camera = CameraCorner.defaultStyle

    init() {}

    /// What every page starts on, from what is stored. `again`, a run from Settings: what this device does now. A new person's
    /// first run: what they confirmed already (they quit and came back), else the page's first choice. Native Touch chosen shows as
    /// chosen, whatever the Mac offers; nothing chosen is what Touch Mode then is, with a Mac that says `mac` of native touch.
    init(touch: String?, mac: Int?, keyboard: Any?, muted: Bool, desktop: Bool?, iconName: String?, camera: String?, again: Bool) {
        self.touch = touch.flatMap(TouchMode.init(rawValue:)) ?? TouchMode.stored(touch, mac: mac)
        keyboardByItself = keyboard == nil && !again || TextFieldKeyboard.on(stored: keyboard)
        self.muted = muted
        ownDesktop = desktop ?? true
        icon = AppIconChoice.current(alternateIconName: iconName)
        self.camera = CameraCorner.stored(camera)
    }

    /// `page`'s pick is `other`'s again.
    mutating func take(_ page: SetupPage, from other: SetupPicks) {
        switch page {
        case .touch: touch = other.touch
        case .keyboard: keyboardByItself = other.keyboardByItself
        case .sound: muted = other.muted
        case .desktop: ownDesktop = other.ownDesktop
        case .icon: icon = other.icon
        case .camera: camera = other.camera
        case .welcome, .find: break
        }
    }
}

/// What a page's Continue stores, each in the setting's own place.
enum SetupWrite: Equatable {
    case touch(TouchMode)
    case keyboard(Bool)
    case mute(Bool)
    /// For the Mac, once one takes it (`SetupPolicy.desktopKey`); from Settings, for this session's Mac now.
    case desktop(own: Bool)
    case icon(AppIconChoice)
    case camera(CameraCorner.Style)
}

/// The questions passed over with Not Now, which the tour of Settings lists on its last card (SettingsTourPolicy; Noah, 2026-12-28:
/// "If someone skipped the setup, one extra card listing what they skipped"). Kept by the pages' names; nobody who had Sill before
/// there was a setup has any.
enum SetupSkips {
    static let key = "Sill.setupSkipped"
    /// The pages that ask something, in the setup's order.
    static let questions: [SetupPage] = [.touch, .keyboard, .sound, .desktop, .icon, .camera]

    /// From the names stored; one this build does not know is let go.
    static func read(_ names: [String]?) -> [SetupPage] {
        let known = Set((names ?? []).compactMap(SetupPage.init(rawValue:)))
        return questions.filter(known.contains)
    }

    /// After a page's button: Continue takes its question out; Not Now puts it in, on Welcome every one of `pages`. In a run from
    /// Settings Not Now leaves what is there, which is what the person already does.
    static func after(_ skipped: [SetupPage], _ page: SetupPage, continued: Bool, pages: [SetupPage], again: Bool) -> [SetupPage] {
        var now = Set(skipped)
        if continued { now.remove(page) } else if !again { now.formUnion(page == .welcome ? pages : [page]) }
        return questions.filter(now.contains)
    }
}

/// One run of the setup: the page it is on and the picks.
struct SetupRun: Equatable {
    private(set) var page: SetupPage
    /// From Settings' Set Up Sill Again.
    let again: Bool
    var picks: SetupPicks
    /// What Continue stored, else what the pages started on: where Not Now leaves a page's pick.
    private(set) var kept: SetupPicks
    /// The questions passed over (SetupSkips), those of earlier runs with them.
    private(set) var skipped: [SetupPage]

    /// Where a button goes.
    enum Next: Equatable {
        case page(SetupPage)
        /// The search for a Mac starts, so iOS asks for the local network with the reason still on screen; then the setup is over.
        case search
        case over(done: Bool)
    }

    init(page: SetupPage, again: Bool, picks: SetupPicks, skipped: [SetupPage] = []) {
        self.page = page
        self.again = again
        self.picks = picks
        kept = picks
        self.skipped = skipped
    }

    mutating func go(to page: SetupPage) { self.page = page }

    /// What Continue on this page stores; nil on a page that asks nothing, and in a run from Settings on a Mac's desktops left as they
    /// are: the switch is the Mac's, for all its devices, and nothing is turned by passing it.
    var write: SetupWrite? {
        switch page {
        case .welcome, .find: return nil
        case .touch: return .touch(picks.touch)
        case .keyboard: return .keyboard(picks.keyboardByItself)
        case .sound: return .mute(picks.muted)
        case .desktop: return again && picks.ownDesktop == kept.ownDesktop ? nil : .desktop(own: picks.ownDesktop)
        case .icon: return .icon(picks.icon)
        case .camera: return .camera(picks.camera)
        }
    }

    /// Continue: `write` was stored.
    mutating func confirmed(in pages: [SetupPage]) -> Next {
        kept.take(page, from: picks)
        skipped = SetupSkips.after(skipped, page, continued: true, pages: pages, again: again)
        if page == .find { return .search }
        return after(in: pages) ?? .over(done: true)
    }

    /// Not Now: nothing is stored, and the page's pick is what is stored again. On Welcome it ends the setup.
    mutating func declined(in pages: [SetupPage]) -> Next {
        picks.take(page, from: kept)
        skipped = SetupSkips.after(skipped, page, continued: false, pages: pages, again: again)
        if page == .welcome { return .over(done: false) }
        return after(in: pages) ?? .over(done: false)
    }

    /// Back: the page before; nil on the first.
    func back(in pages: [SetupPage]) -> SetupPage? {
        guard let at = pages.firstIndex(of: page), at > 0 else { return nil }
        return pages[at - 1]
    }

    private func after(in pages: [SetupPage]) -> Next? {
        guard let at = pages.firstIndex(of: page), at + 1 < pages.count else { return nil }
        return .page(pages[at + 1])
    }
}
