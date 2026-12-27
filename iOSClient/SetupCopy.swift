import Foundation

/// Every sentence of the first-time setup (SetupPolicy), as Noah approved them on 2026-12-26; `device` is "iPhone" or "iPad"
/// (an iPhone Duo is an iPhone). Pure, checked word for word by Tests/checks/setup.
enum SetupCopy {
    /// What asks for the local network: iPadOS on an iPad, as Settings names it.
    static func system(_ device: String) -> String { device == "iPad" ? "iPadOS" : "iOS" }

    // MARK: The pages

    static func title(_ page: SetupPage, device: String, finds: SetupFinds = .asks) -> String {
        switch page {
        case .welcome: return "Welcome to Sill"
        case .touch: return "How do you want to touch your Mac?"
        case .keyboard: return "When should the keyboard come up?"
        case .sound: return "Play your Mac’s sound here?"
        case .desktop: return "Which desktop for this \(device)?"
        case .icon: return "Choose Sill’s icon"
        case .camera: return "Pick a style around the camera"
        case .find:
            if case .known(let macs) = finds { return macs.count == 1 ? "Sill found your Mac" : "Sill found your Macs" }
            return "Find your Mac"
        }
    }

    /// Under the title, on the two pages that ask nothing and on the desktop's.
    static func body(_ page: SetupPage, device: String, finds: SetupFinds = .asks) -> String? {
        switch page {
        case .welcome:
            return "Your Mac’s windows, on this \(device). A few choices first. They take about a minute, and you can change each one later in Settings."
        case .desktop: return "Single windows work either way."
        case .find:
            switch finds {
            case .asks: return "Sill looks for your Mac on your Wi‑Fi network. \(system(device)) asks you to allow that next."
            case .looks: return "Sill looks for your Mac on your Wi‑Fi network."
            case .known(let macs): return "Tap \(macs.count == 1 ? "it" : "one") on the next screen to connect."
            }
        default: return nil
        }
    }

    /// The large button: `last`, the run from Settings' last page.
    static func go(_ page: SetupPage, last: Bool, again: Bool) -> String {
        if page == .welcome { return "Set Up Sill" }
        return again && last ? "Done" : "Continue"
    }

    static let notNow = "Not Now"
    static let back = "Back"
    /// The progress mark, for VoiceOver.
    static func step(_ at: Int, of count: Int) -> String { "Step \(at) of \(count)" }

    // MARK: The choices

    enum Badge: String {
        case recommended = "Recommended"
        case experimental = "Experimental"
    }

    /// A choice: its name, its sentence, its badge, and the line under the choices while it is picked.
    struct Choice: Equatable {
        var name: String
        var sentence: String
        var badge: Badge? = nil
        var note: String

        /// The line under the choices; with `whole` its sentence too, where the cards have the names alone (SetupLayout.Fit).
        func line(whole: Bool) -> String { whole ? sentence + " " + note : note }

        /// VoiceOver's: the name, the badge and the sentence.
        var spoken: String { ([name, badge?.rawValue].compactMap { $0 }.joined(separator: ", ")) + ". " + sentence }
    }

    /// Native Touch's sentence, Noah's own (2026-12-26).
    static let nativeTouch = "Uses Apple’s limited touchscreen APIs to allow pinching inside of apps."
    /// The Touch page's, in its order.
    static let touchOrder: [TouchMode] = [.direct, .native, .trackpad]
    static func touch(_ mode: TouchMode) -> Choice {
        switch mode {
        case .direct:
            return Choice(name: mode.title, sentence: "Tap, drag, and pinch to zoom the entire screen. Three-finger gestures also supported.",
                          badge: .recommended, note: "Drag to scroll. Touch and hold to right-click.")
        case .native:
            return Choice(name: mode.title, sentence: nativeTouch + " Where your Mac offers it.", badge: .experimental,
                          note: "It needs macOS 27.3 or later on your Mac, and some apps don’t act on touches. Where your Mac doesn’t offer it, Sill uses Direct Touch.")
        case .trackpad:
            return Choice(name: mode.title, sentence: "The picture is your Mac’s trackpad.",
                          note: "Drag to move the pointer and tap to click. Drag two fingers to scroll.")
        }
    }

    static func keyboard(byItself: Bool) -> Choice {
        byItself
            ? Choice(name: "By Itself", sentence: "When you tap a text field on your Mac.",
                     note: "It goes away when you leave the field. Not in Full Screen or with a keyboard connected.")
            : Choice(name: "When I Ask", sentence: "You bring it up with the Keyboard button.", note: "The keyboard stays away until you ask for it.")
    }

    static func sound(muted: Bool, device: String) -> Choice {
        muted
            ? Choice(name: "Keep It Quiet", sentence: "Only your Mac plays it.", note: "This turns on Mute for this \(device) alone.")
            : Choice(name: "Play It Here", sentence: "You hear what you stream on this \(device).",
                     note: "Your Mac keeps playing it too. Sound from your Mac is in beta.")
    }

    /// The desktop's: the Virtual Desktop first (Noah, 2026-12-26: it "should be the default option and on the top selected"). It shows
    /// first, since Continue also turns on this device's Start on the Virtual Desktop; `first` false, from Settings alone, where it is on
    /// already and this device starts on the Mac's screens.
    static func desktop(own: Bool, device: String, first: Bool = true) -> Choice {
        own
            ? Choice(name: "A Virtual Desktop", sentence: "An extra desktop, sized for this \(device). Your Mac’s screens don’t show it.",
                     note: (first ? "It shows first. Tap Desktop again for your Mac’s screens." : "Tap Desktop to go between it and your Mac’s screens.")
                        + " All your devices can use it.")
            : Choice(name: "Just Your Mac’s Screens", sentence: "What’s on your Mac, made smaller to fit.", note: "Tap Desktop to see them.")
    }
    /// Under the two: the setting is the Mac's. `again`: from Settings, this session's Mac; `knows`: a Mac is paired already.
    static func desktopWaits(again: Bool, knows: Bool) -> String {
        again ? "Your Mac changes when you continue." : "Your Mac takes this when you \(knows ? "next" : "first") connect."
    }

    /// Under the icons: the picked one's name (`name` in bold where it is drawn) and what follows.
    static func iconNote(_ icon: AppIconChoice) -> (name: String, rest: String) {
        (icon.title, (icon.credit.map { " · \($0)" } ?? "") + ". "
            + (icon == .standard ? "Sill’s own icon." : "Your Home Screen changes when you continue."))
    }

    static func cameraNote(_ style: CameraCorner.Style) -> String {
        switch style {
        case .none: return "Nothing is drawn around the camera."
        case .macBattery: return "Your Mac’s charge. It never moves. With a Mac that has no battery, Dots shows instead."
        case .ripples, .dots, .sunRays: return "It moves only while your Mac’s picture is on screen, and stands still in Low Power Mode."
        }
    }

    /// Find your Mac's row, and the line under it.
    enum Mac {
        static let name = "Sill for Mac"
        static var sentence: String { "Free at \(SillLinks.siteName). Your Mac needs it too." }
        static let send = "Send Link"
        static let tour = "When your Mac’s picture first shows, a short tour points out the controls."
        /// The row where this device is paired with a Mac already: the last used one's name, and what it is.
        static func known(_ macs: [String], device: String) -> (name: String, sentence: String) {
            (macs.first ?? "", macs.count < 2 ? "Paired with this \(device)." : "And \(macs.count - 1) more paired with this \(device).")
        }
    }

    // MARK: A Mac that kept its own desktops

    /// Once, on the first connection after the tour, only where A Virtual Desktop was picked and somebody had chosen none at that Mac.
    enum Kept {
        static func title(mac: String) -> String { "\(mac.isEmpty ? "Your Mac" : mac) kept its own setting" }
        static func body(device: String) -> String {
            "Someone already chose the desktops there, so this \(device) has no extra one. To add it, turn on Virtual Desktop in Settings."
        }
        static let close = "Close"
    }

    // MARK: The pictures, for VoiceOver

    static func picture(_ page: SetupPage, _ picks: SetupPicks, device: String) -> String {
        switch page {
        case .welcome: return "Picture: a window moves from a Mac to this \(device)."
        case .touch:
            switch picks.touch {
            case .direct: return "Picture: a finger taps a button in a Mac window."
            case .native: return "Picture: two fingers spread on a photo in a Mac window, and the photo grows."
            case .trackpad: return "Picture: a finger moves, and your Mac’s pointer moves with it."
            }
        case .keyboard:
            return picks.keyboardByItself ? "Picture: a tap in a text field, and the keyboard comes up."
                                          : "Picture: a tap in a text field, and the Keyboard button waits."
        case .sound: return picks.muted ? "Picture: your Mac plays, this \(device) is quiet." : "Picture: your Mac and this \(device) play."
        case .desktop: return picks.ownDesktop ? "Picture: an extra desktop beside your Mac’s screen shows on this \(device)."
                                               : "Picture: your Mac’s screen shows on this \(device), smaller."
        case .icon: return "Picture: \(picks.icon.title) on the Home Screen."
        case .camera: return "Picture: \(picks.camera.name) around the camera."
        case .find: return "Picture: this \(device) finds your Mac."
        }
    }

    // MARK: Settings

    /// Settings › About and Help, under Take the Tour and What’s New, and VoiceOver's hint on it.
    static let settingsTitle = "Set Up Sill Again"
    static func settingsHint(device: String) -> String { "Asks Sill’s first questions for this \(device) again." }
    /// Under the three rows.
    static func settingsFootnote(device: String) -> String {
        "A short tour of Sill’s controls on this \(device), what’s new, and Sill’s first questions again."
    }
}
