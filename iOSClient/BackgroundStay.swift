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
/// short of memory or power): the connection, its pings and the picture's data go on, so the Mac keeps capturing and
/// encoding and the device's radio stays up; away from Wi-Fi the picture's data is cellular. The sound stops as Sill leaves
/// (PictureInPicturePolicy.soundHeard), so no audio session or background mode keeps Sill running. Nothing is asked for
/// while Picture in Picture keeps Sill running anyway. As the time runs out the session ends from this side, the Mac stops
/// at once, and Sill connects again on the return.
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

    // MARK: Words

    static let title = "Stay Connected in the Background"
    /// Under the switch: what it keeps, how long, what happens then, and what it costs.
    static func footnote(mac: String) -> String {
        "Go to the Home Screen or another app for a moment and you come back to the same window at once. "
            + "\(mac) keeps streaming while you’re away, for about 30 seconds at most. After that the session ends, and Sill connects again when you’re back. "
            + "This uses some battery, and cellular data when you’re not on Wi‑Fi."
    }
}
