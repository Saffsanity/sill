import Foundation

/// Every sentence that names the Virtual Desktop to a person (docs/virtual-desktop-plan.md, "Every sentence shown to a
/// person", as revised 2026-11-18; phase 2b), for both apps and for kind 16's note, so a rename is one edit here (Noah,
/// 2026-11-12: "We can workshop the name but for now its a good placeholder"; "Virtual Display" stays the name of the
/// windows' setting). Sill.log's lines are the host's own (VirtualDesktopLife, VirtualDesktopSize).
///
/// Pure (Foundation); checked by Tests/checks/virtual-desktop.
public enum VirtualDesktopWords {
    /// Its name: the Mac's Settings and menu, a device's Settings panel, the stop's name among the Desktop's stops.
    public static var name: String { String(localized: "Virtual Desktop") }

    // MARK: Why this Mac cannot make it now (kind 16's `virtualDesktopState.note`; Sill for Mac's Settings › Displays)

    /// The CLI without the AppKit loop, which every display Sill makes needs.
    public static let needsLoop = "Start SillHost with --virtual-desktop to use it."
    /// A synthetic test host: its Desktop is a test pattern.
    public static let testHost = "Not on a test host."
    /// The private CGVirtualDisplay API is missing or changed (`problem`: VirtualDisplay.checkPrivateAPI's words).
    public static func apiMissing(_ problem: String) -> String { "Not available on this version of macOS: \(problem)" }
    /// No Screen Recording: Sill makes no display without it (VirtualStage.prepare's rule).
    public static let needsScreenRecording = "Needs Screen Recording."
    /// The guard for #380 holds (DisplayMakeGuard): Sill stopped while making a display two runs in a row.
    public static let guardHolds = "Off for now: Sill stopped while making a display, twice in a row."
    /// Another user, or the login window, has this Mac's screen: a display made now would be theirs.
    public static let offConsole = "Not while another user is on this Mac’s screen."
    /// A make failed this run (`why`: the error, or that it never came up): no more tries until the switch is turned off
    /// and on, as the stage's own failures.
    public static func failed(_ why: String) -> String { "Off for this session: \(why). Turn it off and on to try again." }

    /// Why this Mac cannot make it now: the first of these that applies, in this order, or nil when it can. A test host
    /// (`testHost`); no AppKit loop (the CLI without its flag); the private API missing (`apiProblem`); no Screen Recording;
    /// a make that failed this run (`failure`); the guard for #380; this session off the console. A locked screen is no
    /// reason: the switch and the stop wait for the unlock.
    public static func note(testHost: Bool, appKitLoop: Bool, apiProblem: String?, screenRecording: Bool, failure: String?,
                            guardHolds: Bool, offConsole: Bool) -> String? {
        if testHost { return Self.testHost }
        if !appKitLoop { return needsLoop }
        if let apiProblem { return apiMissing(apiProblem) }
        if !screenRecording { return needsScreenRecording }
        if let failure { return failed(failure) }
        if guardHolds { return Self.guardHolds }
        if offConsole { return Self.offConsole }
        return nil
    }

    // MARK: A device's Settings panel (the Mac's group, after Virtual Display; #393's pane puts it in its Mac part)

    /// The footnote under the switch: off, what it is and that turning it on shows it (open decision 12 (a)); on, how to
    /// reach it and that it goes by itself (when is the Mac's own setting, which no device is told); then its size and rate when the Mac says them (`size`: kind 16's
    /// `VirtualDesktopState.size` as `VirtualDesktopState.parse` reads it; `hz`).
    public static func panelFootnote(on: Bool, mac: String, size: (widthPt: Int, heightPt: Int)?, hz: Int?) -> String {
        let what = on ? String(localized: "Tap Desktop to step to it. It goes away once your devices no longer need it.")
                      : String(localized: "A desktop of its own for your devices, after \(mac)’s screens. Turning it on shows it.")
        guard on, let size else { return what }
        return what + gapBetween + sizeLine(widthPt: size.widthPt, heightPt: size.heightPt, hz: hz)
    }

    /// "Its size: 1218 × 800 at 60 Hz."
    public static func sizeLine(widthPt: Int, heightPt: Int, hz: Int?) -> String {
        let w = String(widthPt), h = String(heightPt)
        return hz.map { String(localized: "Its size: \(w) × \(h) at \(String($0)) Hz.") } ?? String(localized: "Its size: \(w) × \(h).")
    }

    /// The switch on a session the Mac does not say is paired: disabled, and why.
    public static func unpaired(mac: String) -> String { String(localized: "Only a device paired with \(mac) can change this.") }

    // MARK: Start on the Virtual Desktop (DesktopDisplays; Noah, 2026-12-22), a device's own switch, off by default

    /// The switch, after "Applies to every device…" and above Bring Windows to the Desktop (Title Case, as the panel's rows).
    public static let startRow = String(localized: "Start on the Virtual Desktop")
    /// Its footnote: what it does with the Virtual Desktop's switch on (`virtualDesktopOn`); dimmed while that is off, what
    /// it needs.
    public static func startFootnote(virtualDesktopOn on: Bool, mac: String) -> String {
        on ? String(localized: "Connecting goes straight to the Virtual Desktop instead of \(mac)’s main screen. If it can’t be made, the main screen shows.")
           : String(localized: "With Virtual Desktop on, connecting can go straight to it instead of \(mac)’s main screen.")
    }

    // MARK: Sill for Mac (Settings › Displays, the status menu, the card)

    /// Settings › Displays' switch.
    public static var macSwitch: String { String(localized: "Add a desktop for your devices") }
    /// Its footnote, with the wait in force (`seconds`: HostConfig.virtualDesktopWait, 5 or 30) and what it counts from
    /// (`onlyShown`: HostConfig.virtualDesktopOnlyWhileShown).
    public static func macFootnote(seconds: Int, onlyShown: Bool) -> String {
        let wait = waitChoice(seconds: seconds)
        return onlyShown
            ? String(localized: "Your iPhone or iPad gets a desktop of its own after this Mac’s screens: tap Desktop on the device to step to it. It is the size of the device that shows it, unless you choose another, and is here only while a device shows it. Windows you leave on it move to your main screen \(wait) after no device shows it, and go back when it returns. Your devices can turn it on from their Settings too.")
            : String(localized: "Your iPhone or iPad gets a desktop of its own after this Mac’s screens: tap Desktop on the device to step to it. It is the size of the device that shows it, unless you choose another, and stays until that device disconnects. Windows you leave on it move to your main screen \(wait) after that, and go back when it returns. Your devices can turn it on from their Settings too.")
    }
    /// The switch back to the rule before 2026-12-24 (HostConfig.virtualDesktopOnlyWhileShown), off by default (Noah), above the
    /// wait it changes the start of; and what it says under its title, which holds on and off.
    public static var onlyShownMacSwitch: String { String(localized: "Remove it when no device shows it") }
    public static var onlyShownMacNote: String { String(localized: "Off, it stays while your device is connected, so windows on it don’t move to this Mac’s screens when you look at something else.") }
    /// Show it on this Mac's screens too (HostConfig.virtualDesktopMirrored), off by default, and what it says under its title;
    /// `darkens`: Darken this Mac's screen is on, which it gives way to.
    public static var mirroredMacSwitch: String { String(localized: "Show it on this Mac’s screens too") }
    public static func mirroredMacNote(darkens: Bool) -> String {
        darkens ? String(localized: "Not while Darken this Mac’s screen is on, in Devices.")
                : String(localized: "This Mac and your device show one desktop, at your device’s shape, with everything you have open. A screen of another shape has black bars.")
    }
    /// The wait's picker under the switches (HostConfig.virtualDesktopWait; Noah, 2026-11-29: "a choice in Settings of 5 or
    /// 30 seconds"; 30 by default since 2026-12-26), in the form of Settings › Devices' Stay dark after the last device leaves: it says
    /// what the wait counts from (`onlyShown`, as macFootnote's). The Mac's alone: a device's panel shows no wait.
    public static func waitMacPicker(onlyShown: Bool) -> String {
        onlyShown ? String(localized: "Keep it after no device shows it") : String(localized: "Keep it after your device disconnects")
    }
    /// Its choices: "5 seconds", "30 seconds".
    public static func waitChoice(seconds: Int) -> String { seconds == 1 ? String(localized: "1 second") : String(localized: "\(seconds) seconds") }
    /// Under the Resolution and Refresh Rate pickers.
    public static let pickersFootnote = String(localized: "A new size applies the next time a device steps to the Virtual Desktop. A higher refresh rate makes it again, which takes a few seconds. Automatic is your device’s own: 120 Hz with a ProMotion iPhone or iPad, 60 Hz with any other, and the faster when two are connected. Your frame rate limit holds what Sill sends, not the Virtual Desktop, except at 80 fps: there it refreshes at 80 Hz too, so the frames stay even, unless a faster device is connected. Larger sizes and 120 fps may not keep their full frame rate on every Mac: Sill drops frames rather than letting the picture fall behind. 80 fps needs a ProMotion iPhone, 120 fps a ProMotion iPhone or iPad.")
    /// Beside a size more than 4096 pixels wide.
    public static var wideFootnote: String { String(localized: "Some Macs’ video encoders take no picture wider than 4096 pixels; on those Sill streams it scaled down, or more slowly.") }
    /// Its status while it can be made and nothing shows it.
    public static var available: String { String(localized: "Available") }
    /// Without Accessibility: it works, but Sill moves no window off it or back.
    public static var withoutAccessibility: String { String(localized: "Without Accessibility, windows left on it go where macOS puts them") }

    /// "Showing on iPad mini: 1218 × 800, 60 Hz" (Settings › Displays' status), or while it exists and no device shows it
    /// "1218 × 800, 60 Hz, for iPad mini, until its devices have been gone for 30 seconds" (`seconds`: the wait in force), or
    /// with `onlyShown` "…, until no device has shown it for 30 seconds".
    public static func status(widthPt: Int, heightPt: Int, hz: Int, device: String?, shown: Bool, seconds: Int, onlyShown: Bool) -> String {
        let size = String(localized: "\(String(widthPt)) × \(String(heightPt)), \(String(hz)) Hz")
        if shown { return device.map { String(localized: "Showing on \($0): \(size)") } ?? String(localized: "Showing: \(size)") }
        let wait = waitChoice(seconds: seconds)
        if onlyShown {
            return device.map { String(localized: "\(size), for \($0), until no device has shown it for \(wait)") }
                ?? String(localized: "\(size), until no device has shown it for \(wait)")
        }
        return device.map { String(localized: "\(size), for \($0), until its devices have been gone for \(wait)") }
            ?? String(localized: "\(size), until its devices have been gone for \(wait)")
    }

    /// The status menu's item.
    public static var menuItem: String { String(localized: "Virtual Desktop") }
    /// Its subtitle: off; on, not made; made and not shown (`size` with no device); shown ("On iPad mini: 1218 × 800, 60 Hz"); or why it cannot be made.
    public static func menuSubtitle(on: Bool, note: String?, shownOn device: String?, size: (widthPt: Int, heightPt: Int)?, hz: Int?) -> String {
        guard on else { return String(localized: "A desktop for your devices, after your screens") }
        if let note { return note }
        if let size, let hz, let device { return String(localized: "On \(device): \(String(size.widthPt)) × \(String(size.heightPt)), \(String(hz)) Hz") }
        if size != nil { return String(localized: "Not shown now: tap Desktop on your device to go back to it") }
        return String(localized: "Tap Desktop on your device to step to it")
    }

    /// The card's title for the Desktop on it: "Virtual Desktop · 1218×800".
    public static func cardTitle(widthPt: Int, heightPt: Int) -> String { "\(name) · \(String(widthPt))×\(String(heightPt))" }

    // MARK: Open Apps on the Virtual Desktop (the host's VirtualDesktopApps; Noah, 2026-11-29), on by default; for 0.7.x Macs

    /// The switch on a device's Settings panel, beside the Virtual Desktop's own (Title Case, as the panel's rows).
    public static var appsRow: String { String(localized: "Open Apps on the Virtual Desktop") }
    /// Its footnote there: what it does while the Virtual Desktop's switch is on (`on`), and that it needs it while off.
    public static func appsPanelFootnote(virtualDesktopOn on: Bool) -> String {
        on ? String(localized: "An app you open from the Apps list while you’re on the Virtual Desktop opens there. One that’s open already moves its window over, and back when the Virtual Desktop goes.")
           : String(localized: "With Virtual Desktop on, an app you open from the Apps list while you’re on it opens there.")
    }
    // Sill for Mac's own row and footnote for it went on 2026-12-15: Bring Windows to the Desktop, a device's own switch,
    // took its place (StreamProtocol's DesktopPick). These two stay for a device with a Mac on Sill 0.7.x.
}

/// Between two sentences joined into one footnote: a space in English, none in Chinese and Japanese. By this name, for
/// PrivacyPolicy.swift has a `sentenceGap` the whole package sees, and some checks compile the two together (as in SyncPlanner.swift).
private var gapBetween: String {
    String(localized: "SentenceGap", defaultValue: " ", comment: "Between two sentences joined into one footnote: a space in English; empty in Chinese.")
}
