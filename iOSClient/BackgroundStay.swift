import Foundation

/// Stay Connected in the Background (PR #448 by dahda-app; Settings › Connection and Security): whether Sill asks iOS for
/// time as the person leaves it with a session, so a short trip away comes back to the same window. This device's own,
/// stored under `Sill.keepInBackground`, never sent.
///
/// On unless turned off since 2026-12-22 (Noah, after trying it: "Works as expected, should be on by default."); off
/// unless turned on before that. Only "never set" changed: a switch turned on or off by hand keeps its choice, since the
/// panel stores a choice alone, never the default.
///
/// What it costs while Sill is away, at most as long as iOS gives an app that asks once (about 30 seconds, less when iOS is
/// short of memory or power): the connection and its pings. The picture and the sound's data stop `settle` after Sill left
/// (kind 65, DeviceTakes), and the Mac encodes none while no other device takes them; the picture comes back with a full
/// frame as Sill does. A Mac from before that sends them all along, over cellular away from Wi-Fi. The sound is silent as
/// Sill leaves (PictureInPicturePolicy.soundHeard), so no audio session or background mode keeps Sill running (but in a call, LiveActivities.hearsMac). Nothing is
/// asked for while Picture in Picture keeps Sill running anyway. As the time runs out the session ends from this side, the
/// Mac stops at once, and Sill connects again on the return.
///
/// Pure: Foundation only (Tests/checks/background-stay). StreamClient's `beginBackgroundGrace` carries it out.
enum BackgroundStay {
    static let key = "Sill.keepInBackground"
    static let defaultOn = true

    /// The switch as UserDefaults holds it (`object(forKey: key)`): the panel's Bool, or a launch argument's string
    /// (`-Sill.keepInBackground 0`), read as UserDefaults reads a string as a Bool; never set, `defaultOn`.
    static func on(stored: Any?) -> Bool {
        switch stored {
        case let flag as Bool: return flag
        case let text as String: return NSString(string: text).boolValue
        default: return defaultOn
        }
    }

    /// Whether to ask iOS for time as Sill goes to the background: the switch on, a session to keep, nothing else keeping
    /// Sill running (Picture in Picture), and not asked already.
    static func asks(switchOn: Bool, connected: Bool, runsAnyway: Bool, asked: Bool) -> Bool {
        switchOn && connected && !runsAnyway && !asked
    }

    /// How long Sill has been away, with nothing keeping it running, when the picture and the sound stop: a glance at
    /// another app costs no full frame on the return, and Picture in Picture has said by then that it shows the picture.
    static let settle: Double = 3

    // MARK: Words

    static let title = String(localized: "Stay Connected in the Background")
    /// Under the switch: what it keeps, how long, what happens then, and what it costs.
    static func footnote(mac: String) -> String {
        String(localized: "Go to the Home Screen or another app for a moment and you come back to the same window at once. \(mac) keeps your session while you’re away, for about 30 seconds at most. After that the session ends, and Sill connects again when you’re back. This uses some battery, and cellular data when you’re not on Wi‑Fi.")
    }
}
