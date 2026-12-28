import Foundation

/// A device that is only the Mac's trackpad and keyboard, with no picture asked for, sent or shown (issue #551):
/// the Mac is on a TV or across the desk, and its own screen is what the person looks at.
///
/// Carried on kind 65 (`DeviceTakes.trackpadOnly`) and in `Hello.trackpadOnly` (for initial connect intent),
/// gated by `WindowList.trackpad` (`generation = 1`). While it is on, the host sends this device no frames,
/// thumbnails, sound, cursor shapes or pointer updates, stops capturing when no other device shows a picture,
/// goes on sending it the window list (its taskbar), and lands the device's input where the Mac's own pointer is, on whichever display that is: its `x` and `y`
/// are replaced by that place, and the pointer moves by `InputEvent.nudge`, in widths of the main display.
public enum TrackpadOnly {
    /// `WindowList.trackpad` from a host that takes `DeviceTakes.trackpadOnly`, `Hello.trackpadOnly`,
    /// `WindowCommand.Action.focus` and `InputEvent.nudge`.
    public static let generation = 1

    /// Whether a host whose window list says `trackpad` supports Trackpad Only mode.
    public static func takes(_ trackpad: Int?) -> Bool { (trackpad ?? 0) >= generation }

    /// Whether a device's hello asks to start in Trackpad Only mode.
    public static func asked(_ helloTrackpadOnly: Int?) -> Bool { (helloTrackpadOnly ?? 0) >= generation }
}

/// Customizable Mac shortcut actions shown on the iPhone Duo laptop-pose Trackpad Deck, configured
/// in Sill for Mac Settings and synced live via `HostSettingsState.trackpadDeck`.
public struct TrackpadShortcut: Identifiable, Hashable, Sendable {
    public let id: String
    public let label: String
    public let systemImage: String

    public init(id: String, label: String, systemImage: String) {
        self.id = id
        self.label = label
        self.systemImage = systemImage
    }

    public static let all: [TrackpadShortcut] = [
        TrackpadShortcut(id: "dictation", label: "Dictation", systemImage: "mic.fill"),
        TrackpadShortcut(id: "spotlight", label: "Spotlight", systemImage: "magnifyingglass"),
        TrackpadShortcut(id: "missionControl", label: "Mission Control", systemImage: "rectangle.3.group"),
        TrackpadShortcut(id: "showDesktop", label: "Desktop", systemImage: "macwindow"),
        TrackpadShortcut(id: "appSwitcher", label: "Switch App", systemImage: "square.stack.3d.up"),
        TrackpadShortcut(id: "playPause", label: "Play / Pause", systemImage: "playpause.fill"),
        TrackpadShortcut(id: "mute", label: "Mute", systemImage: "speaker.slash.fill"),
        TrackpadShortcut(id: "volumeDown", label: "Vol −", systemImage: "speaker.wave.1.fill"),
        TrackpadShortcut(id: "volumeUp", label: "Vol +", systemImage: "speaker.wave.3.fill"),
        TrackpadShortcut(id: "brightnessDown", label: "Dim", systemImage: "sun.min.fill"),
        TrackpadShortcut(id: "brightnessUp", label: "Bright", systemImage: "sun.max.fill"),
        TrackpadShortcut(id: "screenshot", label: "Screenshot", systemImage: "camera.viewfinder"),
        TrackpadShortcut(id: "copy", label: "Copy", systemImage: "doc.on.doc"),
        TrackpadShortcut(id: "paste", label: "Paste", systemImage: "doc.on.clipboard"),
        TrackpadShortcut(id: "undo", label: "Undo", systemImage: "arrow.uturn.backward"),
        TrackpadShortcut(id: "lockScreen", label: "Lock Mac", systemImage: "lock.fill"),
    ]

    public static let defaultIDs: [String] = [
        "dictation", "spotlight", "missionControl", "playPause", "volumeDown", "volumeUp"
    ]

    private static let byID: [String: TrackpadShortcut] = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    /// Resolves wire/stored shortcut IDs into valid ordered shortcuts, ignoring unknown IDs so future
    /// hosts remain backwards-compatible with older iOS clients.
    public static func resolved(_ ids: [String]?) -> [TrackpadShortcut] {
        guard let ids else { return defaultIDs.compactMap { byID[$0] } }
        var seen = Set<String>()
        return ids.compactMap { id in
            guard seen.insert(id).inserted else { return nil }
            return byID[id]
        }
    }
}
