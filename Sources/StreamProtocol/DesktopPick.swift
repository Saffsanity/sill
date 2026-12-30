import Foundation

/// Bring Windows to the Desktop (Noah, 2026-12-15; the host's DesktopBring): a device's own switch, on by default for
/// a new person, with a sub-switch, Fill the Desktop, on by default too. Noah, whole: "I want to add a PR that adds a toggle to the iOS
/// settings, where when toggled on, when you click on an app in the Sill switcher, it moves it to the current selected
/// Desktop (if it isnt on the current desktop already) and focuses it (like how using the app button does for Sill
/// virtual display). This toggle being on essentially replaces/removes the virtual window feature. Also add another sub
/// toggle that can be enabled if this is enabled to have the app maximize (like double tapping top of window)." And on
/// the defaults: "I want both toggles enabled by default, and for virtual desktop, if the toggle is off, I want it to
/// follow the behavior of all the other desktop screens where it then triggers a virtual window instead of the current
/// behavior that is being repurposed into this feature."
///
/// - **With it on** a tap on a window's thumbnail, and an app picked from the Apps list (All apps and Open now), sends
///   kind 54 (`BringToDesktop`) in place of a pick (kind 6) or a launch (kind 7): the Mac shows the Desktop this device
///   last stepped to (its main display if it never stepped; the Virtual Desktop included), moves the window there unless
///   it is there already, brings it to the front and makes it key. With Fill the Desktop on it then fills that display's
///   usable area (the menu bar and the Dock left in view), as a double-click on a title bar set to Fill does; one that
///   cannot resize keeps its size, centred.
/// - **With it off** every pick is what it was on every Desktop, the Virtual Desktop included: the window streams by
///   itself (in its own frame, or on its own display when Virtual Display is on).
/// - **The wire** (docs/COMPATIBILITY.md): kind 54 goes only to a host whose window list says `desktopPick` 1 or more
///   (`WindowList.desktopPick`); a device whose hello says `desktopPick` 1 (`Hello.desktopPick`) has its launches (kind 7)
///   taken as plain picks by such a host, which keeps Open Apps on the Virtual Desktop (#452, kind 16's
///   `virtualDesktopApps`) for every device that does not say it: Sill 0.7.0 and 0.7.1 keep what they do today. With a Mac
///   that does not say `desktopPick` (Sill for Mac 0.7.x and older) the two switches show dimmed with one line, and the
///   device does what it does today with that Mac (its Open Apps on the Virtual Desktop row included).
/// - **Who starts with it on**: a new person alone (Noah, 2026-12-30: "on by default for new users but not for existing
///   users"). A device that used Sill before the first-time setup came keeps what it had: the switch is stored off as the
///   app first starts (`start`; SetupPolicy.usedBefore tells the two apart, once).
/// - **Carried over**: the first time a Mac says its Open Apps on the Virtual Desktop (`seed`), a person who had turned
///   that off finds this off. It never turns this on.
///
/// Pure (Foundation). Checked by Tests/checks/desktop-pick with the host's rules.
public enum DesktopPick {
    /// What a host says in its window list (`WindowList.desktopPick`) and a device in its hello (`Hello.desktopPick`): 1 is
    /// kind 54 as `BringToDesktop` says, and a device's launches (kind 7) are plain picks. A later generation says 2 and
    /// goes only to a peer that says so.
    public static let generation = 1

    // MARK: The switches (a device's own, never sent as settings)

    /// UserDefaults keys on the device.
    public static let switchKey = "bringWindowsToDesktop"
    public static let fillKey = "bringWindowsFill"
    /// Set once the switch has its first value: the person's, an existing person's (`start`), or the Mac's old setting
    /// carried over (`seed`).
    public static let seededKey = "bringWindowsToDesktopSeeded"
    /// Both on by default (Noah, 2026-12-15: "I want both toggles enabled by default"), which is a new person's start: an
    /// existing one's switch is stored off (`start`).
    public static let defaultOn = true
    public static let fillDefaultOn = true

    /// The host takes kind 54: its window list says `desktopPick` 1 or more. Else the switches show dimmed.
    public static func offered(host: Int?) -> Bool { (host ?? 0) >= generation }

    /// A pick sends kind 54: the switch is on and the host takes it.
    public static func brings(on: Bool, host: Int?) -> Bool { on && offered(host: host) }

    /// Open Apps on the Virtual Desktop as Sill 0.7 did it on the device (the Apps list closes at once and an app under
    /// Open now goes as a launch): only with a Mac that does not take kind 54, while it says it opens apps there
    /// (`HostSettingsState.opensAppsOnVirtualDesktop`). A Mac that takes kind 54 treats this device's launches as picks.
    public static func legacyOpensThere(host: Int?, opensAppsOnVirtualDesktop: Bool) -> Bool {
        !offered(host: host) && opensAppsOnVirtualDesktop
    }

    /// What the app's first start with a setup stores of the switch: off for someone who already used Sill (`usedBefore`,
    /// SetupPolicy's), whose picks stream by themselves as they did. Nil: nothing to store, for a new person, and for
    /// anyone whose switch holds a value (`stored`), which stays.
    public static func start(usedBefore: Bool, stored: Bool?) -> Bool? {
        usedBefore && stored == nil ? false : nil
    }

    /// The switch after a Mac says its Open Apps on the Virtual Desktop (kind 16's `virtualDesktopApps`) for the first
    /// time: off where the person had turned that off, else as it is (`now`), never turned on. Nil: nothing to store
    /// (seeded already, by the person, `start` or a Mac before, or this Mac does not say it).
    public static func seed(seeded: Bool, now: Bool, macApps: Bool?) -> Bool? {
        guard !seeded, let macApps else { return nil }
        return now && macApps
    }

    // MARK: The words (the device's Settings panel; Sill for Mac's Settings › Displays)

    /// The switch, after the Mac's settings and their "Applies to every device" footnote (Title Case, as the panel's rows).
    public static let row = String(localized: "Bring Windows to the Desktop")
    /// Under it, shown only while it is on.
    public static let fillRow = String(localized: "Fill the Desktop")

    /// The footnote under the two: what a pick does now, and what the other way does.
    public static func footnote(on: Bool, fill: Bool) -> String {
        guard on else { return String(localized: "A window or app you pick shows by itself. Turn this on to bring it to the Desktop you’re showing instead.") }
        return fill ? String(localized: "A window or app you pick comes to the Desktop you’re showing, in front and filling it; the menu bar and Dock stay in view.")
                    : String(localized: "A window or app you pick comes to the Desktop you’re showing, in front, at its own size.")
    }

    /// The line under the dimmed switches for a Mac that does not take it.
    public static func needsNewerMac(mac: String) -> String { String(localized: "Needs a newer Sill for Mac on \(mac.isEmpty ? String(localized: "the Mac") : mac).") }

    /// Sill for Mac's footnote in Settings › Displays' Virtual Desktop section, where Open apps on the Virtual Desktop was.
    public static let macFootnote = String(localized: "A device with Bring Windows to the Desktop on (in its own Settings) brings a window it picks to the Desktop it shows, this Mac’s screens or the Virtual Desktop, and makes it fill it with Fill the Desktop on. One brought to the Virtual Desktop goes back where it was when the Virtual Desktop goes.")
}

/// Device → host (kind 54, `StreamMessageKind.bringToDesktop`): bring a window, or an app's window, to the Desktop this
/// device shows (DesktopPick). Only to a host whose window list says `desktopPick` 1 or more. Exactly one of `window` and
/// `app`; a payload with neither, or both, is dropped.
public struct BringToDesktop: Codable, Hashable, Sendable {
    /// A window's thumbnail: its ID as the window list gives it.
    public var window: UInt32?
    /// An app from the Apps list: its bundle ID. Its main window comes (else its frontmost); one not running is opened and
    /// its first window comes when it appears.
    public var app: String?
    /// Fill the Desktop: it then fills the display's usable area. Nil is false.
    public var fill: Bool?

    public init(window: UInt32? = nil, app: String? = nil, fill: Bool? = nil) {
        self.window = window; self.app = app; self.fill = fill
    }

    /// Exactly one of `window` and `app`, an app's bundle ID not empty and at most 255 characters: else nil.
    public func checked() -> BringToDesktop? {
        switch (window, app) {
        case (.some, nil): return self
        case (nil, .some(let a)) where !a.isEmpty && a.count <= 255: return self
        default: return nil
        }
    }
}
