import Foundation

/// Every sentence of the first-time setup (SetupPolicy), as Noah approved them on 2026-12-26; `device` is "iPhone" or "iPad"
/// (an iPhone Duo is an iPhone). Pure, checked word for word by Tests/checks/setup.
enum SetupCopy {
    /// What asks for the local network: iPadOS on an iPad, as Settings names it.
    static func system(_ device: String) -> String { device == "iPad" ? "iPadOS" : "iOS" }

    // MARK: The pages

    static func title(_ page: SetupPage, device: String, finds: SetupFinds = .asks) -> String {
        switch page {
        case .welcome: return String(localized: "Welcome to Sill")
        case .touch: return String(localized: "How do you want to touch your Mac?")
        case .keyboard: return String(localized: "When should the keyboard come up?")
        case .sound: return String(localized: "Play your Mac’s sound here?")
        case .desktop: return String(localized: "Which desktop for this \(device)?")
        case .icon: return String(localized: "Choose Sill’s icon")
        case .camera: return String(localized: "Pick a style around the camera")
        case .find:
            if case .known(let macs) = finds { return macs.count == 1 ? String(localized: "Sill found your Mac") : String(localized: "Sill found your Macs") }
            return String(localized: "Find your Mac")
        }
    }

    /// Under the title, on the two pages that ask nothing and on the desktop's.
    static func body(_ page: SetupPage, device: String, finds: SetupFinds = .asks) -> String? {
        switch page {
        case .welcome:
            return String(localized: "Your Mac’s windows, on this \(device). A few choices first. They take about a minute, and you can change each one later in Settings.")
        case .desktop: return String(localized: "Single windows work either way.")
        case .find:
            switch finds {
            case .asks: return String(localized: "Sill looks for your Mac on your Wi‑Fi network. \(system(device)) asks you to allow that next.")
            case .looks: return String(localized: "Sill looks for your Mac on your Wi‑Fi network.")
            case .known(let macs): return macs.count == 1 ? String(localized: "Tap it on the next screen to connect.") : String(localized: "Tap one on the next screen to connect.")
            }
        default: return nil
        }
    }

    /// The large button: `last`, the run from Settings' last page.
    static func go(_ page: SetupPage, last: Bool, again: Bool) -> String {
        if page == .welcome { return String(localized: "Set Up Sill") }
        return again && last ? String(localized: "Done") : String(localized: "Continue")
    }

    static let notNow = String(localized: "Not Now")
    static let back = String(localized: "Back (to the page before)", defaultValue: "Back", comment: "The first-time setup's button to the page before; \"Back\" alone is the back camera")
    /// The progress mark, for VoiceOver.
    static func step(_ at: Int, of count: Int) -> String { String(localized: "Step \(at) of \(count)") }

    // MARK: The choices

    enum Badge {
        case recommended, experimental
        var title: String { self == .recommended ? String(localized: "Recommended") : String(localized: "Experimental") }
    }

    /// A choice: its name, its sentence, its badge, and the line under the choices while it is picked.
    struct Choice: Equatable {
        var name: String
        var sentence: String
        var badge: Badge? = nil
        var note: String

        /// The line under the choices; with `whole` its sentence too, where the cards have the names alone (SetupLayout.Fit).
        func line(whole: Bool) -> String { whole ? sentence + sentenceGap + note : note }

        /// VoiceOver's: the name, the badge and the sentence.
        var spoken: String { ([name, badge?.title].compactMap { $0 }.joined(separator: ", ")) + ". " + sentence }
    }

    /// Native Touch's sentence, Noah's own (2026-12-26).
    static let nativeTouch = String(localized: "Uses Apple’s limited touchscreen APIs to allow pinching inside of apps.")
    /// The Touch page's, in its order.
    static let touchOrder: [TouchMode] = [.direct, .native, .trackpad]
    static func touch(_ mode: TouchMode) -> Choice {
        switch mode {
        case .direct:
            return Choice(name: mode.title, sentence: String(localized: "Tap, drag, and pinch to zoom the entire screen. Three-finger gestures also supported."),
                          badge: .recommended, note: String(localized: "Drag to scroll. Touch and hold to right-click."))
        case .native:
            return Choice(name: mode.title, sentence: nativeTouch + sentenceGap + String(localized: "Where your Mac offers it."), badge: .experimental,
                          note: String(localized: "It needs macOS 27.3 or later on your Mac, and some apps don’t act on touches. Where your Mac doesn’t offer it, Sill uses Direct Touch."))
        case .trackpad:
            return Choice(name: mode.title, sentence: String(localized: "The picture is your Mac’s trackpad."),
                          note: String(localized: "Drag to move the pointer and tap to click. Drag two fingers to scroll."))
        }
    }

    static func keyboard(byItself: Bool) -> Choice {
        byItself
            ? Choice(name: String(localized: "By Itself"), sentence: String(localized: "When you tap a text field on your Mac."),
                     note: String(localized: "It goes away when you leave the field. Not in Full Screen or with a keyboard connected."))
            : Choice(name: String(localized: "When I Ask"), sentence: String(localized: "You bring it up with the Keyboard button."), note: String(localized: "The keyboard stays away until you ask for it."))
    }

    static func sound(muted: Bool, device: String) -> Choice {
        muted
            ? Choice(name: String(localized: "Keep It Quiet"), sentence: String(localized: "Only your Mac plays it."), note: String(localized: "This turns on Mute for this \(device) alone."))
            : Choice(name: String(localized: "Play It Here"), sentence: String(localized: "You hear what you stream on this \(device)."),
                     note: String(localized: "Your Mac keeps playing it too. Sound from your Mac is in beta."))
    }

    /// The desktop's: the Virtual Desktop first (Noah, 2026-12-26: it "should be the default option and on the top selected"). It shows
    /// first, since Continue also turns on this device's Start on the Virtual Desktop; `first` false, from Settings alone, where it is on
    /// already and this device starts on the Mac's screens.
    static func desktop(own: Bool, device: String, first: Bool = true) -> Choice {
        own
            ? Choice(name: String(localized: "A Virtual Desktop"), sentence: String(localized: "An extra desktop, sized for this \(device). Your Mac’s screens don’t show it."),
                     note: first ? String(localized: "It shows first. Tap Desktop again for your Mac’s screens. All your devices can use it.")
                         : String(localized: "Tap Desktop to go between it and your Mac’s screens. All your devices can use it."))
            : Choice(name: String(localized: "Just Your Mac’s Screens"), sentence: String(localized: "What’s on your Mac, made smaller to fit."), note: String(localized: "Tap Desktop to see them."))
    }
    /// Under the two: the setting is the Mac's. `again`: from Settings, this session's Mac; `knows`: a Mac is paired already.
    static func desktopWaits(again: Bool, knows: Bool) -> String {
        again ? String(localized: "Your Mac changes when you continue.")
            : knows ? String(localized: "Your Mac takes this when you next connect.") : String(localized: "Your Mac takes this when you first connect.")
    }

    /// Under the icons: the picked one's name (`name` in bold where it is drawn) and what follows.
    static func iconNote(_ icon: AppIconChoice) -> (name: String, rest: String) {
        (icon.title, (icon.credit.map { " · \($0)" } ?? "") + ". "
            + (icon == .standard ? String(localized: "Sill’s own icon.") : String(localized: "Your Home Screen changes when you continue.")))
    }

    static func cameraNote(_ style: CameraCorner.Style) -> String {
        switch style {
        case .none: return String(localized: "Nothing is drawn around the camera.")
        case .macBattery: return String(localized: "Your Mac’s charge. It never moves. With a Mac that has no battery, Dots shows instead.")
        case .ripples, .dots, .sunRays: return String(localized: "It moves only while your Mac’s picture is on screen, and stands still in Low Power Mode.")
        }
    }

    /// Find your Mac's row, and the line under it.
    enum Mac {
        static let name = String(localized: "Sill for Mac")
        static var sentence: String { String(localized: "Free at \(SillLinks.siteName). Your Mac needs it too.") }
        static let send = String(localized: "Send Link")
        static let tour = String(localized: "When your Mac’s picture first shows, a short tour points out the controls.")
        /// The row where this device is paired with a Mac already: the last used one's name, and what it is.
        static func known(_ macs: [String], device: String) -> (name: String, sentence: String) {
            (macs.first ?? "", macs.count < 2 ? String(localized: "Paired with this \(device).") : String(localized: "And \(macs.count - 1) more paired with this \(device)."))
        }
    }

    // MARK: A Mac that kept its own desktops

    /// Once, on the first connection after the tour, only where A Virtual Desktop was picked and somebody had chosen none at that Mac.
    enum Kept {
        static func title(mac: String) -> String { mac.isEmpty ? String(localized: "Your Mac kept its own setting") : String(localized: "\(mac) kept its own setting") }
        static func body(device: String) -> String {
            String(localized: "Someone already chose the desktops there, so this \(device) has no extra one. To add it, turn on Virtual Desktop in Settings.")
        }
        static let close = String(localized: "Close")
    }

    // MARK: The pictures, for VoiceOver

    static func picture(_ page: SetupPage, _ picks: SetupPicks, device: String) -> String {
        switch page {
        case .welcome: return String(localized: "Picture: a window moves from a Mac to this \(device).")
        case .touch:
            switch picks.touch {
            case .direct: return String(localized: "Picture: a finger taps a button in a Mac window.")
            case .native: return String(localized: "Picture: two fingers spread on a photo in a Mac window, and the photo grows.")
            case .trackpad: return String(localized: "Picture: a finger moves, and your Mac’s pointer moves with it.")
            }
        case .keyboard:
            return picks.keyboardByItself ? String(localized: "Picture: a tap in a text field, and the keyboard comes up.")
                                          : String(localized: "Picture: a tap in a text field, and the Keyboard button waits.")
        case .sound: return picks.muted ? String(localized: "Picture: your Mac plays, this \(device) is quiet.") : String(localized: "Picture: your Mac and this \(device) play.")
        case .desktop: return picks.ownDesktop ? String(localized: "Picture: an extra desktop beside your Mac’s screen shows on this \(device).")
                                               : String(localized: "Picture: your Mac’s screen shows on this \(device), smaller.")
        case .icon: return String(localized: "Picture: \(picks.icon.title) on the Home Screen.")
        case .camera: return String(localized: "Picture: \(picks.camera.name) around the camera.")
        case .find: return String(localized: "Picture: this \(device) finds your Mac.")
        }
    }

    // MARK: Settings

    /// Settings › About and Help, under Take the Tour and What’s New, and VoiceOver's hint on it.
    static let settingsTitle = String(localized: "Set Up Sill Again")
    static func settingsHint(device: String) -> String { String(localized: "Asks Sill’s first questions for this \(device) again.") }
    /// Under the four rows.
    static func settingsFootnote(device: String) -> String {
        String(localized: "Short tours of Sill’s controls and Settings on this \(device), what’s new, and Sill’s first questions again.")
    }
}

/// Between two sentences joined into one line: a space in English, none in Japanese or Chinese (the same key as
/// HostSettingsPanel's).
private var sentenceGap: String {
    String(localized: "SentenceGap", defaultValue: " ", comment: "Between two sentences joined into one footnote: a space in English; empty in Chinese.")
}
