import Foundation

/// Direct Wireless Connection rests while it cannot be needed (Noah, 2026-12-23: "maybe we should just detect that problem
/// and automatically turn off Direct Connect?"). While it is offered the Mac's one radio leaves its Wi-Fi channel for up to
/// ~100 ms about twice a second, whether or not a device uses it: the Bonjour registration that includes peer-to-peer Wi-Fi
/// is what holds AWDL up (docs/steps/2026-09-22-trackpad-stutter.md), and so does an open connection on it. So, with the
/// setting on:
///
/// - **It rests** while a device is connected another way (Ethernet, Wi-Fi through the router, the cable, from away) and
///   none is connected directly: the listener is replaced by one without peer-to-peer Wi-Fi (StreamServer), which every
///   connection outlives.
/// - **It is offered again** once no device is connected, so one that shares no network with the Mac still finds it.
/// - **It never rests under a device connected directly**: that device's own connection holds AWDL up, so resting would
///   gain nothing and only hide the Mac.
/// - **The waits**: `restAfter`, so a device that comes and goes moves nothing, and `offerAfter`, longer, so one that drops
///   and comes back finds the listener as it left it.
///
/// Resting is never the setting turned off: the setting reads on to the Mac, to its devices and in what is saved, and nobody
/// is disconnected for it. StreamServer carries it out on its queue. Pure (Foundation only), checked by
/// Tests/checks/direct-rest.
package struct DirectRest: Equatable, Sendable {
    /// How long a device has been connected another way before it rests.
    package static let restAfter: TimeInterval = 2
    /// How long no device has been connected before it is offered again.
    package static let offerAfter: TimeInterval = 10

    /// The devices connected now, by how they came.
    package struct Devices: Equatable, Sendable {
        package var direct: Int
        package var other: Int
        package init(direct: Int = 0, other: Int = 0) { self.direct = direct; self.other = other }
    }

    /// What the server does about its one timer after a change of devices.
    package enum Step: Equatable, Sendable {
        /// Things are as they should be: a wait under way ends.
        case stay
        /// They are not: look again after this long, unless a wait is under way already.
        case wait(TimeInterval)
    }

    /// The setting (HostConfig.directWireless).
    package private(set) var on = false
    /// The setting is on and the Mac does not offer it now.
    package private(set) var resting = false
    /// What the listener is built with.
    package var offered: Bool { on && !resting }

    package init() {}

    /// Whether these devices let it rest.
    package static func rests(_ d: Devices) -> Bool { d.direct == 0 && d.other > 0 }

    /// The setting changed (or was given at launch): judged at once. Turned on beside a device on the network it rests from
    /// the start, so the listener is never replaced for it.
    package mutating func set(on: Bool, devices: Devices) {
        self.on = on
        resting = on && Self.rests(devices)
    }

    /// A device came, left or changed its way.
    package func changed(_ devices: Devices) -> Step {
        let rest = on && Self.rests(devices)
        return rest == resting ? .stay : .wait(rest ? Self.restAfter : Self.offerAfter)
    }

    /// The wait ended: judged again as it is now. True when it changed, and the listener with it.
    package mutating func waited(_ devices: Devices) -> Bool {
        let rest = on && Self.rests(devices)
        guard rest != resting else { return false }
        resting = rest
        return true
    }

    /// The word of the log's "Direct wireless …" lines.
    package var word: String { !on ? "off" : resting ? "resting" : "on" }

    /// The log's line when the setting changes and the listener need not (it rests, or rested until now).
    package var unchangedLine: String {
        resting ? "Direct wireless resting: a device is connected another way; offered again when none is." : "Direct wireless \(word)."
    }
}

/// The one-time hint for a Mac that offers Direct Wireless Connection and never uses it (Noah, 2026-12-23: "people like me,
/// using Wi-Fi with Direct Connect on and almost never used"): resting costs nothing while a device is connected, but with
/// none connected the Mac's Wi-Fi still pays. So after `days` with it on and no device connected directly, Sill for Mac says
/// so, with a button that turns it off and one that keeps it. Nothing changes by itself, and once it was answered (a button,
/// the switch turned off, a direct connection while it showed) it never comes again.
///
/// Sill.app keeps it in its defaults (HostSettings). Before this version nothing was noted, so the days start at its first
/// launch. Pure, checked by Tests/checks/direct-rest.
package struct DirectUse: Equatable, Sendable {
    package static let days = 14
    package static let wait = TimeInterval(days) * 86_400

    /// Since when it has been on without a direct connection; nil while it is off.
    package var unusedSince: Date?
    /// The hint was answered: never again.
    package var answered: Bool

    package init(unusedSince: Date? = nil, answered: Bool = false) { self.unusedSince = unusedSince; self.answered = answered }

    /// The setting, at launch and at each change. Turned off while the hint shows, that is its answer.
    package mutating func setting(on: Bool, now: Date) {
        guard on else {
            if hintDue(now: now) { answered = true }
            unusedSince = nil
            return
        }
        // None noted yet, or a clock that was set back since.
        if unusedSince.map({ $0 > now }) ?? true { unusedSince = now }
    }

    /// A device connected directly: the days start again; while the hint shows, that is its answer.
    package mutating func used(now: Date) {
        if hintDue(now: now) { answered = true }
        if unusedSince != nil { unusedSince = now }
    }

    package func hintDue(now: Date) -> Bool {
        guard !answered, let unusedSince else { return false }
        return now.timeIntervalSince(unusedSince) >= Self.wait
    }
}

/// What Sill for Mac says of Direct Wireless Connection. Title case in the menu, sentences in Settings.
package enum DirectWirelessWords {
    /// Under the switch in Settings › General: what it does, that it rests, what it costs, who can find this Mac.
    package static let footnote = String(localized: "Lets your iPhone and iPad connect when they’re near this Mac, even without a shared Wi\u{2011}Fi network, the way AirDrop does. It rests while a device is connected another way, so it doesn’t slow your stream; no other device can connect directly until that one leaves. While no device is connected, this Mac’s Wi\u{2011}Fi pauses for a moment about twice a second. Anyone nearby with Sill can find this Mac; only devices you paired can connect, unless Require pairing is off.")

    /// Under the menu's item. One line: a menu's subtitle does not wrap.
    package static func menuSubtitle(resting: Bool) -> String {
        resting ? String(localized: "Resting while a device is connected another way") : String(localized: "No shared network needed; can slow this Mac’s Wi\u{2011}Fi")
    }

    // The hint.
    package static let hintTitle = String(localized: "Direct Wireless Connection Isn’t Used")
    package static let hintSubtitle = String(localized: "No device connected that way in the last two weeks")
    package static let hint = String(localized: "No device connected this way in the last two weeks. If you don’t need it, turn it off: this Mac’s Wi\u{2011}Fi then stays at full speed. You can turn it on again here.")
    package static let turnOff = String(localized: "Turn Off")
    package static let keepOn = String(localized: "Keep On")
}
