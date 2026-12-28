import Foundation

/// What the host streams. The client decides; the host only ever streams one source.
public enum StreamSource: Codable, Hashable {
    case none
    case window(UInt32)   // CGWindowID, stable for the life of the window
    case desktop          // one of the Mac's displays: the main one unless a device stepped to another (kind 47)
}

/// One on-screen Mac window, as the client sees it. WindowList order is stable: first seen first.
public struct WindowInfo: Codable, Hashable, Identifiable {
    public var id: UInt32
    public var title: String
    public var appName: String
    public var bundleID: String
    public var width: Int      // points
    public var height: Int
    /// True while the window is in the Mac's own full screen, in a Space of its own that may not be the one its display
    /// shows (issues #422, #457): a device's green light then says that it leaves it. Left out otherwise, and by every host
    /// before 2026-12-22, whose list has such a window only while its Space shows; an older device skips it. Set after the
    /// initializer, as `WindowList.keyRepeat`.
    public var fullScreen: Bool?
    /// True while the window is minimized to the Mac's Dock (Noah, 2026-12-23): no screen shows it, its thumbnail is the last
    /// picture the Mac took of it, if any, and a pick brings it out of the Dock first. Left out otherwise, and by every host
    /// before, whose list has no such window; an older device skips it, shows the window as any other, and its tap brings
    /// the window back all the same. Set after the initializer, as `fullScreen`.
    public var minimized: Bool?

    public init(id: UInt32, title: String, appName: String, bundleID: String, width: Int, height: Int) {
        self.id = id; self.title = title; self.appName = appName; self.bundleID = bundleID
        self.width = width; self.height = height
    }
}

/// The words and the picture of a window's green light on a device (its thumbnail's menu), as macOS has them: a window in
/// the Mac's full screen leaves it. Pure; `Tests/checks/compatibility`, with the field it goes by.
public enum FullScreenLight {
    public static func label(_ window: WindowInfo) -> String { window.fullScreen == true ? String(localized: "Exit Full Screen") : String(localized: "Full Screen") }
    public static func symbol(_ window: WindowInfo) -> String {
        window.fullScreen == true ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right"
    }
    /// VoiceOver's action on the thumbnail.
    public static func action(_ window: WindowInfo) -> String { window.fullScreen == true ? String(localized: "Exit full screen") : String(localized: "Full screen") }
    /// VoiceOver's words for the thumbnail: its app and title, that it is in full screen or minimized, that it shows now.
    public static func spoken(_ window: WindowInfo, active: Bool) -> String {
        [String(localized: "\(window.appName) window: \(window.title)"), window.fullScreen == true ? String(localized: "in full screen") : nil,
         window.minimized == true ? String(localized: "minimized") : nil, active ? String(localized: "showing now") : nil]
            .compactMap { $0 }.joined(separator: ", ")
    }
}

/// A window minimized to the Mac's Dock, on a device (`WindowInfo.minimized`): its mark, its yellow light, which brings it
/// back, and its app's row in the Apps list. Pure; `Tests/checks/compatibility`, with the field it goes by.
public enum MinimizedWindow {
    /// Over its thumbnail.
    public static let symbol = "dock.arrow.down.rectangle"

    /// The yellow light's words and picture: a window in the Dock comes back, as a tap on its thumbnail brings it.
    public static func light(_ window: WindowInfo) -> (label: String, symbol: String, action: String) {
        window.minimized == true ? (String(localized: "Bring Back"), "plus", String(localized: "Bring back from the Dock")) : (String(localized: "Minimize"), "minus", String(localized: "Minimize window"))
    }

    /// The Apps list's words beside an open app: how many windows it has; with none but minimized ones, that they are.
    public static func count(_ windows: [WindowInfo]) -> String {
        let n = windows.count, inDock = windows.allSatisfy { $0.minimized == true }
        if inDock, n > 0 { return n == 1 ? String(localized: "Minimized") : String(localized: "\(n) minimized") }
        return n == 1 ? String(localized: "1 window") : String(localized: "\(n) windows")
    }

    /// The window an app's row in the Apps list shows: its first, or the one after the one that streams; never one in the
    /// Dock while another is not, so going through an app's windows brings nothing out of the Dock by the way.
    public static func next(of windows: [WindowInfo], streaming: UInt32?) -> WindowInfo? {
        let open = windows.filter { $0.minimized != true }, its = open.isEmpty ? windows : open
        guard let at = its.firstIndex(where: { $0.id == streaming }) else { return its.first }
        return its[(at + 1) % its.count]
    }
}

/// An installed app, for the drawer's "All apps" section.
public struct AppInfo: Codable, Hashable, Identifiable {
    public var id: String { bundleID }
    public var name: String
    public var bundleID: String

    public init(name: String, bundleID: String) { self.name = name; self.bundleID = bundleID }
}

public struct WindowList: Codable {
    public var macName: String
    public var windows: [WindowInfo]
    public var active: StreamSource
    /// Random, picked once per launch of the host and the same in every list to every device: two
    /// connections whose lists carry the same one reach the same running host. A name cannot tell
    /// that (two Macs can share one, and mDNS renames neither when they share no link), and a
    /// device moving its session from AWDL to the network must not land on another Mac. Optional:
    /// nil from a host older than 2026-09-24, and an older device ignores the key.
    public var launchID: String?
    /// The host's version: Sill.app's CFBundleShortVersionString ("0.4.0"); nil from SillHost (no
    /// bundle) and from hosts before 2026-09-25. For later devices: which Mac to update, and to what
    /// (docs/update-notice-plan.md §14).
    public var hostVersion: String?
    /// The host's SillProtocol.current; nil from hosts before 2026-09-25, which speak 1. The JSON key
    /// is "protocol".
    public var `protocol`: Int?
    /// Which trackpad gestures this host takes (kind 28, Gesture.swift): 1 is the six of
    /// `TrackpadGesture.names`, each turned into the Mac's own shortcut. Nil from every host before
    /// 2026-09-27, to which a device sends no kind 28. A later generation of gestures says 2 and
    /// goes only to a host that says so.
    public var gestures: Int?
    /// Whether this host takes a two-finger pinch and turn as the Mac's own trackpad gestures
    /// (`InputEvent.magnify` and `InputEvent.rotate`, PinchGestures): 1 (`Pinch.generation`) takes both.
    /// Nil from every host before it: a device sends it neither, and its pinch zooms the picture there
    /// whatever its Pinch says. Not kind 28's four-finger `pinch` (TrackpadGesture), which `gestures`
    /// covers. A later generation says 2 and goes only to a host that says so. Set after the initializer,
    /// as `keyRepeat`.
    public var pinch: Int?
    /// What this host takes and sends of the clipboard (kind 32, Clipboard.swift): 1 is text
    /// (`ClipboardPolicy.generation`). Nil from every host before 2026-10-14, and from one whose Share
    /// clipboard with devices is off: a device sends no kind 32 to either. A later generation
    /// (images) says 2, and a device sends images only to a host that says so. An Int, as `gestures`:
    /// pull request #66's `Bool` (never released) does not decode here and becomes an Int as it
    /// rebases.
    public var clipboard: Int?
    /// Whether this host's input source follows a device's hardware keyboard (`InputEvent.inputSource`, issue #482): 1
    /// (`InputSource.generation`) takes the case. Nil from every host before it, which could not decode it, so a device
    /// sends it none. Left out while the Mac is locked or another user is on its screen (LockPolicy.list): the login
    /// window has input sources of its own. Set after the initializer, as `keyRepeat`.
    public var inputSource: Int?
    /// True while this Mac's own Caps Lock switches its input source ("Use the Caps Lock key to switch to and from
    /// ABC"), so a device with one keyboard sends its Caps Lock as that (`InputEvent.inputSource` with no language)
    /// and types no capitals with it, as at the Mac. Left out otherwise, by every host before, and while locked, where
    /// Caps Lock types a password's capitals. Set after the initializer, as `keyRepeat`.
    public var capsLockSwitches: Bool?
    /// Whether this host takes a press of an Apple keyboard's function row as its icons say (`InputEvent.specialKey`, issue
    /// #297): 1 (`SpecialKey.generation`) takes the case. Nil from every host before it, which could not decode it: a device
    /// sends that one the plain F1 to F12. Left out while the Mac is locked or another user is on its screen
    /// (LockPolicy.list). Set after the initializer, as `keyRepeat`.
    public var specialKeys: Int?
    /// What this Mac's keyboard layout types with each key, where that is not a US keyboard's (`KeyLegends`, issue #403), for
    /// the caps of a keyboard a device draws itself. Left out for a US layout, by every host before, and while the Mac is
    /// locked; an older device skips it. Set after the initializer, as `keyRepeat`.
    public var keyLegends: KeyLegends?
    /// Whether this host takes a combination by its key's character (`InputEvent.combination`): 1 (`KeyCombination.generation`)
    /// takes the case and presses the key that has it on this Mac's keyboard layout. Nil from every host before it, which could
    /// not decode it: a device sends that one the key in the US place, as it always did. Left out while the Mac is locked or
    /// another user is on its screen (LockPolicy.list). Set after the initializer, as `keyRepeat`.
    public var combinations: Int?
    /// Whether this host repeats a device's key held down (KeyRepeat, #162): 1 is a key repeated between
    /// its down and its up, after the Mac's own Delay Until Repeat and at its Key Repeat Rate, each repeat
    /// the key's down again with the autorepeat flag. Nil from every host before 2026-10-29: a device then
    /// types a hardware keyboard's characters through iPadOS's text system, as it always did (iPadOS
    /// repeats Delete and Space itself; sent as keys, a Mac that repeats none would type each once), and
    /// sends them as keys only to a host that says so (the device's KeyTyping). 2 (from 2026-11-29): as 1,
    /// and the ISO keyboards' two extra keys are keys this host has (ISOKeys), so a device sends ⌥ with one
    /// of them as a key only to a host that says 2 or more; an older device reads 2 as 1. Set after the
    /// initializer, whose parameters stay as they were: `list.keyRepeat = KeyRepeat.generation`.
    public var keyRepeat: Int?

    /// 1 from a host that sends a device its own figures for Stats for Nerds (kind 58, MacStats.swift;
    /// docs/stats-plan.md): a device whose switch is on subscribes with a kind 58, and only to such a host. Left out by
    /// every host before, and an older device skips it. Set after the initializer, as `keyRepeat`.
    public var stats: Int?
    /// 1 from a host that takes part in a device's Connection Test (kind 62, ConnectionTestWire.swift): a device sends it the
    /// test's steps, and only to such a host; with any other it tests its own side alone. Set after the initializer, as `stats`.
    public var connectionTest: Int?
    /// What this host does when a device records the stream (#284, docs/recording-plan.md): 1 is its menu
    /// and its log saying that the device is recording, from the device's `ClientStats.recording`
    /// (`RecordingNotice.generation`). In every list, a locked Mac's too. Nil from every host before it,
    /// whose menu says nothing: a device records anyway, and its Settings say that Mac won't show it. Set
    /// after the initializer, as `keyRepeat`.
    public var recordings: Int?
    /// How many stops the Desktop has (DesktopDisplays: the Mac's displays, never Sill's own nor macOS's
    /// stand-in, one per mirror set), 2 or more, and which of them it shows, or comes back to while a
    /// window streams, counting from 1 in the cycle's order: 1 is the main display, then each display to
    /// its right as they sit, wrapping round (issue #91, docs/virtual-desktop-plan.md §1). A device's
    /// Desktop button then reads "Desktop 2", with a dot per stop while the Desktop streams, and a tap
    /// then sends kind 47 for the next. Left out with one stop, while the Mac is locked or another user
    /// is on its screen, and by every host before this, to which a device sends no kind 47. Set after the
    /// initializer, as `keyRepeat`.
    public var desktopDisplays: Int?
    public var desktopDisplay: Int?
    /// Each stop's name in that order (NSScreen's, "DELL U2723QE"; empty when it has none), for
    /// VoiceOver's value ("Display 2 of 3, DELL U2723QE") and, later, a list to choose from (PR #296's).
    /// With `desktopDisplays` only.
    public var desktopDisplayNames: [String]?
    /// The Virtual Desktop's stop number among `desktopDisplays` while it is in the cycle (phase 2b of
    /// docs/virtual-desktop-plan.md as revised 2026-11-18): the last stop, after the Mac's screens, while its switch is on
    /// and this Mac can make it, listed before its display exists. A device's Desktop button shows `rectangle.dashed` and
    /// "Virtual" on it, and VoiceOver "Virtual Desktop, 3 of 3". With `desktopDisplays` only, so never while the Mac is
    /// locked or another user is on its screen; left out by every host before 2b, and an older device skips it (it shows
    /// "Desktop 3", with its name from `desktopDisplayNames`). Set after the initializer, as `keyRepeat`.
    public var desktopVirtual: Int?
    /// True while the Desktop button's press takes this Mac back from an app in its full screen, to the desktop it was
    /// picked from (the host's DesktopReturn; Noah, 2026-12-23): the app streams, or the Desktop shows it. A device then
    /// sends kind 47 for its button, with one stop too and while a window streams, and the host goes back and shows the
    /// Desktop; its own picks of the Desktop (kind 6), and those before a gesture, go back nowhere. Left out otherwise, while
    /// locked, and by every host before; an older device skips it and picks the Desktop, which leaves the Mac where it is, as
    /// it did. Set after the initializer, as `keyRepeat`.
    public var desktopReturns: Bool?
    /// The hardware address of the adapter a paired device on this network reached the Mac at ("02:1A:2B:3C:4D:5E"), for that
    /// device's Wake Mac (WakeOnLAN.swift in the iOS app). In its first list alone; left out for every other device, over
    /// Remote Access, by a synthetic host and by every host before. Set after the initializer, as `keyRepeat`.
    public var wakeOnLANAddress: String?
    /// This Mac shows nothing of itself to devices (the host's LockPolicy, docs/locked-mac-plan.md): its
    /// screen is locked, or another user, the login window or nobody is on its console. True, with no
    /// windows and no `clipboard` in the list, while the host streams a placeholder (a black frame) and
    /// sends no thumbnail, icon, app list, sound, clipboard, pointer or cursor shape. Left out otherwise,
    /// and by every host before 2026-10-31, whose lists are what they were. A device covers its stream
    /// and says why (`LockedMac`). Set after the initializer, as `keyRepeat`.
    public var locked: Bool?
    /// With `locked`: true while this Mac's console is not this session's (another user's session, the
    /// login window, or none), left out while its own screen is locked. A device words its cover by it:
    /// nothing typed reaches the Mac then (`LockedMac.Why`).
    public var offConsole: Bool?
    /// With `locked` and `offConsole`: true while the Mac shows this session anyway, its user's switch Show
    /// this account while another user is on the screen on (docs/off-console-plan.md, issue #316): the list
    /// has its windows, the Mac streams this session's own desktop or a window picked, to look at, and nothing
    /// a device sends acts on it. Sent only to a device whose hello said it shows it (`Hello.offConsoleView`),
    /// left out otherwise and by every host before. A device keeps the picture, covers nothing and says what it
    /// is (`LockedMac.viewLine`).
    public var offConsoleView: Bool?
    /// With `locked` and not `offConsole`: true while the lock screen streams from Sill's own display because no real
    /// screen works (a MacBook's lid closed with no monitor), where macOS may draw the password field on the closed lid's
    /// screen instead (Noah's try of 2026-12-15: "Typing blind unlocked it, the field never appeared"). A paired device
    /// says the password can be typed anyway (`LockedMac.blindLine`). Left out otherwise and by every host before; an
    /// older device skips it and shows the lock screen as before. Set after the initializer, as `keyRepeat`.
    public var lockOnSills: Bool?
    /// What this host takes of a device's microphone (kind 48, Microphone.swift; #191's field): 1 is
    /// generation 1 (`MicrophoneCodec.generation`: AAC-ELD mono, the three types' layouts), from paired
    /// sessions, answered by kind 16's `microphone`; 0 is a Mac that has the receiving side with its Use iPhone
    /// and iPad microphones off or Sill Microphone not set up, to which a device sends no kind 48 but whose row
    /// says why. Left out by every host before, by the CLI (which cannot feed Sill Microphone), and while the
    /// Mac is locked or another user is on its screen (`LockPolicy.list`): a device sends no kind 48 to any of
    /// them. A later generation says 2 and goes only to a device that says so. Set after the initializer, as
    /// `keyRepeat`.
    public var microphone: Int?
    /// What this host takes of a device's camera (kind 46, Camera.swift; #193's field): 1 is generation 1
    /// (`CameraCodec.generation`: HEVC Main, 8-bit 4:2:0, each side even and 16 to 1920, 1 to 30 fps, the
    /// layouts of types 1 to 3), from paired sessions, answered by kind 16's `camera` and type 3; 0 is a Mac
    /// that has Sill Camera with its Use iPhone and iPad cameras off or Sill Camera not ready, to which a
    /// device sends no kind 46 but whose row says why. Left out by every host before, by the CLI (which
    /// cannot host Sill Camera), and while the Mac is locked or another user is on its screen
    /// (`LockPolicy.list`): a device sends no kind 46 to any of them. A later generation says 2 and goes
    /// only to a device that says so. Set after the initializer, as `keyRepeat`.
    public var camera: Int?
    /// What this host does with files (kinds 34 and 49, Files.swift; docs/files-plan.md): 0, it has them but
    /// its Share files with devices is off; 1, it takes files from a paired device (`FilePolicy.takes`); 2,
    /// and gives files to one (`FilePolicy.gives`: the Open panel, the menu). A device offers files only to a
    /// host that says 1 or more, and asks for its files only at 2. Left out by every host before, by a host
    /// without an identity (the CLI's plain door, where no device can pair), and while the Mac is locked or
    /// another user is on its screen (LockPolicy.list, as `clipboard`). An Int, as `clipboard`: #66's and
    /// #189's `fileDrop: Bool?` is not used. Set after the initializer, as `keyRepeat`.
    public var files: Int?
    /// Whether this host brings a window to the Desktop a device shows (kind 54, `BringToDesktop`; DesktopPick): 1
    /// (`DesktopPick.generation`) takes kind 54, and a launch (kind 7) from a device whose hello says `desktopPick` 1 is a
    /// plain pick, never Open Apps on the Virtual Desktop. In every list, a locked Mac's too (kind 54 is refused while
    /// locked, as a launch). Nil from every host before it: a device sends it no kind 54, and shows its Bring Windows to
    /// the Desktop dimmed. Set after the initializer, as `keyRepeat`.
    public var desktopPick: Int?
    /// Whether this host starts a device on the Virtual Desktop when its hello asks (`Hello.desktopStart`,
    /// DesktopDisplays.startsOnVirtual): 1 (`DesktopDisplays.startGeneration`), in every list, a locked Mac's too. Nil from
    /// every host before it: a device shows its Start on the Virtual Desktop dimmed, and its Desktop button counts from the
    /// main display. Set after the initializer, as `keyRepeat`.
    public var desktopStart: Int?
    /// Whether this host takes the Virtual Desktop by name in kind 47 (`DesktopDisplays.ask`): 1
    /// (`DesktopDisplays.byNameGeneration`), in every list, a locked Mac's too. Nil from every host before it, which would
    /// step to the next stop: a device sends it the empty kind 47 alone. Set after the initializer, as `keyRepeat`.
    public var desktopByName: Int?
    /// The Sill Folder (docs/files-sync-plan.md §5): 1, this host syncs it with a device that lists its own
    /// (SyncPolicy.generation: Sync the Sill Folder with Devices on); 0, the switch is off. Left out by every host
    /// before, by a host without an identity, and while the Mac is locked or another user is on its screen
    /// (LockPolicy.list, as `files`). A device sends `syncList` only at 1 or more. 2 (SyncPolicy.folders, §11): folders
    /// inside it sync too, with a device whose hello said 2. Set after the initializer, as `files`.
    public var sync: Int?

    /// Whether this host takes kind 56 (DictatedBreaks.swift): 1 (`DictatedBreak.generation`) answers a device's
    /// ask after a dictated line break's ⇧Return with whether that field takes it as a new line, and types a
    /// correction across such a break only while that field still has the keyboard. Nil from every host before
    /// it, to which a device sends no kind 56: its dictated line breaks go as ⇧Return, and no correction crosses
    /// one. Set after the initializer, as `keyRepeat`.
    public var dictatedBreaks: Int?

    /// Whether this host says where a device's taps land in text fields (kind 64, TextFocus.swift): 1
    /// (`TextFocus.generation`) sends a device that takes it the state and its own taps in a field, and reads the device's
    /// `TextFocusAsk`. In every list, a locked Mac's too (nothing of it is sent while locked). Nil from every host before
    /// it: a device sends it no kind 64, and shows its Keyboard for Text Fields dimmed. Set after the initializer, as
    /// `keyRepeat`.
    public var textFocus: Int?

    /// Whether this host says when its apps were last used and last updated (kind 63, AppDates.swift): 1
    /// (`AppDates.generation`) answers a device's ask. Nil from every host before it, whose Last Used and Last Updated a
    /// device shows dimmed, and left out while the Mac is locked or another user is on its screen (LockPolicy.list). Set
    /// after the initializer, as `keyRepeat`.
    public var appDates: Int?

    /// Whether this host reads what a device takes of the stream (kind 65, DeviceTakes.swift): 1 (`DeviceTakes.generation`)
    /// stops a device's sound or picture while the device says so. In every list, a locked Mac's too. Nil from every host
    /// before it: a device sends it no kind 65, and gets both all the time. Set after the initializer, as `keyRepeat`.
    public var deviceTakes: Int?

    /// Whether this host proves a post-quantum identity on each connection and reads a device's proof (kind 66,
    /// QuantumIdentity.swift): 1; 0 on a macOS without ML-DSA (before 26). In every list, a locked Mac's too. Nil from every
    /// host before it. A device sends kind 66 only to one that says 1 or more. Set after the initializer, as `keyRepeat`.
    public var pqIdentity: Int?
    /// What this host does itself for a key of a device's key row (kind 67, MacKeys.swift): the names of `MacKey` it does
    /// now, so a device offers those alone and asks for no other. Nil from every host before it, from one no device can pair
    /// with, and while the Mac is locked or another user is on its screen (LockPolicy.list). `shortcut` is in it only while
    /// the Mac's Devices Can Run Your Shortcuts is on. Set after the initializer, as `keyRepeat`.
    public var macKeys: [String]?

    /// Whether this host takes an Apple Pencil as a pen (kind 45, Pen.swift): 1 is `PenInput`'s six
    /// phases, posted with a tablet pen's pressure and tilt. Nil from every host before
    /// 2026-10-13, to which a device sends the Pencil as kind 8, the mouse. A later generation says
    /// 2 and goes only to a host that says so.
    public var pencil: Int?

    /// Whether this host types a device's kind 51 at its own lock screen (UnlockTyping): 1 decides at the moment
    /// it types, by its own witnesses read fresh. Nil from every host before, which a device unlocks nothing on
    /// (typing as kind 8 could land in an app if the Mac unlocked meanwhile). Kept while locked (LockPolicy.list).
    /// Set after the initializer, as `keyRepeat`.
    public var unlockTyping: Int?

    /// The Mac's battery (MacBattery.swift): its percent and whether it charges, `{}` for a Mac without one, in every
    /// list from a host from 2026-12-20 on (a locked Mac's too: it shows nothing of the Mac's contents), which sends
    /// the list again when it changes. Left out by every host before, and an older device skips it. A device offers its
    /// Mac Battery style around the iPhone Duo's camera only while a Mac says it has one. Set after the initializer, as
    /// `keyRepeat`.
    public var macBattery: MacBattery?

    /// Whether this host makes a game controller of a device's (kind 55, Gamepad.swift): 1, it takes
    /// generation 1's states from a paired device and games on the Mac see a controller; 0, it has them but its
    /// Use iPhone and iPad controllers is off or it cannot make one (the device's type 4 says which). A device
    /// sends types 1 and 2 only to a host that says 1. Left out by every host before 2026-12-15, by a host without
    /// an identity (the CLI's plain door, where no device can pair), and while the Mac is locked or another user
    /// is on its screen (LockPolicy.list, as `files`). Set after the initializer, as `keyRepeat`.
    public var gamepads: Int?

    /// Native touch (kind 57, NativeTouch.swift): 0, this host has it but not now, for what streams (its log says why);
    /// 1, it can make a touchscreen for the display shown, for a device that asks; 2, the touchscreen is there, and that
    /// device's fingers may go as fingers. A device offers Native Touch in Touch Mode only while its Mac says this at all, and
    /// uses Direct Touch at anything but 2. Left out by every host before 2026-12-25, by one whose native touch is not turned
    /// on (the host's NativeTouchPolicy.offered), and while another user is on its screen (LockPolicy.list).
    /// Set after the initializer, as `keyRepeat`.
    public var nativeTouch: Int?

    public init(macName: String, windows: [WindowInfo], active: StreamSource, launchID: String? = nil,
                hostVersion: String? = nil, protocol: Int? = nil, gestures: Int? = nil, clipboard: Int? = nil,
                pencil: Int? = nil) {
        self.macName = macName; self.windows = windows; self.active = active; self.launchID = launchID
        self.hostVersion = hostVersion; self.protocol = `protocol`; self.gestures = gestures
        self.clipboard = clipboard
        self.pencil = pencil
    }
}

/// A locked Mac on the device (`WindowList.locked`, `offConsole`; docs/locked-mac-plan.md): why, the one
/// line the Apps drawer and the Settings panel's header show where the Mac's windows would be, and the
/// cover over the stream (`Shade`) with its words, which VoiceOver reads as they are. Pure; checked with
/// the host's rule (Tests/checks/lock-policy).
public enum LockedMac {
    /// Why a Mac's list says `locked`: its own screen is locked, or it is switched to another user (or
    /// to the login window).
    public enum Why: Equatable, Sendable { case screenLocked, otherUser }

    /// Why `list` says locked; nil for a list that does not (every host before 2026-10-31's).
    public static func why(_ list: WindowList) -> Why? {
        guard list.locked == true else { return nil }
        return list.offConsole == true ? .otherUser : .screenLocked
    }

    /// What covers the stream: the Mac locked, then, after the unlock, until its picture comes back.
    public enum Shade: Equatable, Sendable {
        case locked(Why)
        case unlocking
    }

    /// The cover after a window list that says `why` (nil: not locked): the Mac switched to another user
    /// while it says so; this session's own screen locked shows no cover, since the Mac streams its lock
    /// screen (`LockPolicy.lockScreenStreams`); after a cover, "Unlocking…" until the next keyframe
    /// (`shade(_:frameIsKeyframe:)`, the lock screen's or the window's); else none.
    public static func shade(_ was: Shade?, list why: Why?) -> Shade? {
        if why == .otherUser { return .locked(.otherUser) }
        return was == nil ? nil : .unlocking
    }

    /// The cover after a frame: a keyframe ends "Unlocking…" (the picture is back); nothing else does.
    public static func shade(_ was: Shade?, frameIsKeyframe: Bool) -> Shade? {
        was == .unlocking && frameIsKeyframe ? nil : was
    }

    /// How long "Unlocking…" waits for the picture at most before it goes anyway.
    public static let unlockingTimeout: Double = 4

    // MARK: The off-console view (docs/off-console-plan.md)

    /// What this device says in its hello (`Hello.offConsoleView`): it shows a Mac's off-console view.
    public static let viewGeneration = 1

    /// Whether `list` is the off-console view's: this session's own desktop and windows, to look at.
    public static func view(_ list: WindowList) -> Bool {
        list.locked == true && list.offConsole == true && list.offConsoleView == true
    }

    /// Whether the stream is covered (and its picture cleared once, as it comes): only for a Mac off console
    /// that shows nothing of itself; the off-console view's picture is live.
    public static func covers(_ why: Why?, view: Bool) -> Bool { why == .otherUser && !view }

    /// The cover after a window list, the off-console view's included: none for it (its picture is live),
    /// else as `shade(_:list:)`.
    public static func shade(_ was: Shade?, list why: Why?, view: Bool) -> Shade? {
        if view, why == .otherUser { return nil }
        return shade(was, list: why)
    }

    /// The line over the stream while the off-console view lasts (where the link's line goes), three lines at
    /// most; VoiceOver hears it once as it comes.
    public static var viewLine: String { String(localized: "Your account’s own desktop, not this Mac’s screen. Taps and keys reach it once your account is back on the screen.") }

    /// The Settings panel's header and the Apps drawer, above its open apps, in the off-console view.
    public static var viewPanelLine: String { String(localized: "Another user is on this Mac’s screen. You’re seeing your account’s own desktop and windows, not the screen. Taps, keys and opening apps wait until your account is back on it.") }

    /// Whether `list` says its lock screen streams from Sill's own display, with no real screen working
    /// (`WindowList.lockOnSills`): this session's own screen locked, never off console.
    public static func blind(_ list: WindowList) -> Bool {
        why(list) == .screenLocked && list.lockOnSills == true
    }

    /// The line over the stream (where the link's line goes) while `blind` says so, to a paired device alone (only its
    /// keys reach a locked screen), and nothing is open over the stream; VoiceOver hears it once as it comes. It covers
    /// nothing: the lock screen stays in view.
    public static let blindLine = String(localized: "The password field may not show here. Type the Mac’s password and press Return to unlock it.")

    /// What VoiceOver hears after a dimmed Aa's name and value in the off-console view (no window is sized).
    public static var viewTextScaleHint: String { String(localized: "Available once your account is back on this Mac’s screen.") }

    /// The Apps drawer's and the Settings panel's line, where the Mac's windows would be. Another user's
    /// is the cover's title and line together, in Noah's words (2026-11-02), with no Mac's name in them.
    public static func line(mac: String, why: Why) -> String {
        switch why {
        case .screenLocked: return String(localized: "\(name(mac)) is locked. Unlock it to see its windows.")
        case .otherUser: return String(localized: "Another user started controlling this Mac. Log in to your account to reactivate screen sharing with Sill.")
        }
    }

    /// The cover's title. Another user's is Noah's words (2026-11-02: "Keep the current overlay, change the
    /// text to …"), with no Mac's name in them.
    public static func title(mac: String, shade: Shade) -> String {
        switch shade {
        case .locked(.screenLocked): return String(localized: "\(name(mac)) is locked")
        case .locked(.otherUser): return String(localized: "Another user started controlling this Mac.")
        case .unlocking: return String(localized: "Unlocking…")
        }
    }

    /// The cover's line under its title. `paired`: this session's key is the Mac's (its settings state's
    /// `sessionPaired`; nil before it has said): only then do keys typed here reach a locked screen.
    /// Another user's, Noah's words too, is the same either way: nothing typed here reaches that session.
    public static func detail(shade: Shade, paired: Bool?) -> String? {
        switch shade {
        case .locked(.screenLocked):
            return paired == true ? String(localized: "To unlock it from here, type its password and press Return. Its windows come back once it is unlocked.")
                                  : String(localized: "Its windows come back once it is unlocked.")
        case .locked(.otherUser):
            return String(localized: "Log in to your account to reactivate screen sharing with Sill.")
        case .unlocking:
            return nil
        }
    }

    private static func name(_ mac: String) -> String { mac.isEmpty ? String(localized: "The Mac") : mac }
}

public struct LaunchApp: Codable {
    public var bundleID: String
    public init(bundleID: String) { self.bundleID = bundleID }
}

/// Client → host: what the bar's long-press menu asks of a window, the three traffic lights.
public struct WindowCommand: Codable {
    public enum Action: String, Codable { case close, minimize, fullScreen }
    public var id: UInt32
    public var action: Action
    public init(id: UInt32, action: Action) { self.id = id; self.action = action }
}

/// JSON payloads. Everything here is small and infrequent; frames never go through JSON.
public enum Wire {
    public static func encode<T: Encodable>(_ value: T) -> Data {
        (try? JSONEncoder().encode(value)) ?? Data()
    }
    public static func decode<T: Decodable>(_ type: T.Type, from data: Data) -> T? {
        try? JSONDecoder().decode(type, from: data)
    }
}

/// Binary image payloads: a key, then the image bytes.
public enum ImageBlob {
    /// windowID(4, BE) + JPEG
    public static func encodeThumbnail(windowID: UInt32, jpeg: Data) -> Data {
        var d = Data(capacity: 4 + jpeg.count)
        d.appendBigEndian(windowID)
        d.append(jpeg)
        return d
    }
    public static func decodeThumbnail(_ d: Data) -> (windowID: UInt32, jpeg: Data)? {
        guard d.count > 4 else { return nil }
        return (d.readBigEndian(UInt32.self, at: 0), d.subdata(in: (d.startIndex + 4)..<d.endIndex))
    }

    /// bundleIDLength(2, BE) + bundleID UTF-8 + PNG
    public static func encodeIcon(bundleID: String, png: Data) -> Data {
        let id = Data(bundleID.utf8)
        var d = Data(capacity: 2 + id.count + png.count)
        d.appendBigEndian(UInt16(id.count))
        d.append(id)
        d.append(png)
        return d
    }
    public static func decodeIcon(_ d: Data) -> (bundleID: String, png: Data)? {
        guard d.count > 2 else { return nil }
        let len = Int(d.readBigEndian(UInt16.self, at: 0))
        guard d.count > 2 + len else { return nil }
        let idStart = d.startIndex + 2
        guard let id = String(data: d.subdata(in: idStart..<(idStart + len)), encoding: .utf8) else { return nil }
        return (id, d.subdata(in: (idStart + len)..<d.endIndex))
    }
}
