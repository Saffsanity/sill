import CoreGraphics
import Foundation

/// Trackpad Only's switch, widths and copy. The switch is one for the running session (`key`); what each Mac was last
/// used as is kept beside it, so a plain tap on a Mac brings back that Mac's own choice, not the last one made for any.
/// Pure, checked by Tests/checks/trackpad-only-duo.
enum TrackpadOnlyMode {
    static let key = "Sill.trackpadOnly"
    static var stored: Bool { UserDefaults.standard.bool(forKey: key) }
    /// The last choice by Mac: `[String: Bool]`, the saved Mac's identity to whether it was used without its picture.
    static let perMacKey = "Sill.trackpadOnlyMacs"

    /// What a connection starts as: what was asked for (the menu's Connect and Use as Trackpad), else that Mac's last
    /// choice, else with its picture.
    static func choice(for mac: String?, asked: Bool?, in saved: [String: Bool]) -> Bool {
        asked ?? mac.flatMap { saved[$0] } ?? false
    }

    static func remember(_ on: Bool, for mac: String?, in saved: [String: Bool]) -> [String: Bool] {
        guard let mac else { return saved }
        var next = saved
        next[mac] = on
        return next
    }

    /// A connection to `mac` begins: the switch set to its choice, which is remembered if it was asked for now. True if
    /// the switch changed.
    static func begin(mac: String?, asked: Bool?, defaults: UserDefaults = .standard) -> Bool {
        let on = choice(for: mac, asked: asked, in: saved(defaults))
        let changed = defaults.bool(forKey: key) != on
        if asked != nil { set(on, mac: mac, defaults: defaults) } else { defaults.set(on, forKey: key) }
        return changed
    }

    /// The switch turned during a session, or asked for as one begins: `mac`'s choice from now on.
    static func set(_ on: Bool, mac: String?, defaults: UserDefaults = .standard) {
        defaults.set(on, forKey: key)
        if mac != nil { defaults.set(remember(on, for: mac, in: saved(defaults)), forKey: perMacKey) }
    }

    private static func saved(_ defaults: UserDefaults) -> [String: Bool] {
        defaults.dictionary(forKey: perMacKey) as? [String: Bool] ?? [:]
    }

    static func wideKeys(width: CGFloat) -> Bool { width >= 600 }

    static let title = "Trackpad Only"
    static let connectAction = "Use as Trackpad"
    static let showPicture = "Show Picture"
    static let hint = "Drag to move the pointer. Tap to click, two fingers to scroll."
    /// Mac Tracking Speed's footnote. The curve is Sill's, set by feel under Apple's own, so it never says "the Mac's own speed".
    static let macTrackingFootnote = "In \(title): the pointer speeds up with your finger, as on a Mac’s trackpad, a little slower than macOS itself. Trackpad Speed scales it."
    static let tapDragFootnote = "In \(title): how fast the second tap must follow the first to start a drag. Shorter (left) is stricter and avoids accidental drags; longer (right) is easier to trigger."
    /// After Hold, Then Drag's footnote while Trackpad Only is on: the pad has its own drags.
    static let holdThenDragNote = "Not used in \(title): there a double tap that you hold and move drags."

    static func footnote(mac: String, device: String, macTakes: Bool) -> String {
        macTakes ? "Turns this \(device) into a trackpad and keyboard for \(mac), with no picture: for when you can see \(mac)’s own screen, such as on a TV."
                 : "Update Sill on \(mac) to use this \(device) as its trackpad with no picture."
    }
}
