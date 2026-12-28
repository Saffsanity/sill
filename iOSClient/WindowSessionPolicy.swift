import Foundation

/// One window, one session (issue #359): what a Sill window's session does when the window goes out of sight, or for
/// good, while Sill runs on. Every Sill window has its own `StreamClient`, and until 2026-12-21 a session heard only of
/// the whole *app* going to the background. With a second Sill window in front (an iPad, the iPhone Duo, Sill for iPad on
/// a Mac), a window that was closed kept its session and its automatic reconnect for as long as Sill ran, with nobody
/// able to see it or end it: a Mac counted a device for each, and five came back at once when Sill for Mac opened.
///
/// - A window that is *gone* (closed, or let go by iOS: its scene disconnected) ends its session at once and starts
///   nothing again. The same window opened later is a new one, with a client of its own.
/// - A *hidden* window (its scene in the background: another Space, another stage, behind Sill's other window on the
///   Duo) keeps to the rules the app has for the background: its session goes on for `hiddenGrace`, so a quick look at
///   another window loses nothing, then ends from this side, and its reconnect waits until the window is seen again, as
///   `endSessionInBackground` has it for the app. Three things keep it, as long as they last (`keeps`): its picture in
///   Picture in Picture, Stay Connected in the Background, and a transfer of files the person started.
/// - A hidden window dials nothing by itself (`dials`) and starts no nearby search (`searchesNearby`: that one takes the
///   radio off its Wi-Fi channel under the window that streams). Seen again, it goes on where it was, the time it was
///   out of sight not counted against its reconnect (`lostAt`).
///
/// The whole app in the background is every window hidden, and nothing changes there: iOS suspends Sill within seconds,
/// before `hiddenGrace` is over, and a look that comes late says so (`lateBy`) and ends nothing. Where iOS lets Sill run on
/// (another window's Picture in Picture, a Mac), a hidden window's session ends as above.
///
/// `Life` is one window's story; StreamClient+Window carries out what it answers. Pure: Foundation only, checked in
/// Tests/checks/window-session. Times are systemUptime.
enum WindowSessionPolicy {
    /// Where a window is: on screen (in front, or beside something else), out of sight, or closed for good.
    enum Place: String, CaseIterable { case shown, hidden, gone }

    /// A hidden window's session goes on this long: about what a session lasts with the whole app put away (iOS lets Sill
    /// run some 5 s, and the Mac lets a silent device go 4 s later, 8 s away from home), so a glance at another window
    /// costs no reconnect.
    static let hiddenGrace: Double = 10
    /// A look this much later than it was due: iOS had Sill suspended meanwhile. The window may be on its way back that
    /// very moment (its notification still to come), so nothing ends on that look; the next is `settle` later.
    static let lateBy: Double = 2
    static let settle: Double = 1

    /// What of the window's runs, and what keeps it while nobody can see it.
    struct Session: Equatable {
        /// A session with a Mac is up (StreamClient.connected).
        var connected = false
        /// Something else of the window's runs: a dial, a pairing, the search nearby.
        var busy = false
        /// The window's picture is in Picture in Picture, paused or not.
        var pictureInPicture = false
        /// This device's Stay Connected in the Background.
        var staysConnected = false
        /// A transfer of files runs over this session.
        var transferring = false
        /// Its microphone goes on under a Live Activity, or waits for a call's end (LiveActivities).
        var microphone = false

        /// Nothing runs: no look is needed.
        var idle: Bool { !connected && !busy }
    }

    /// Whether something keeps a hidden window's session, for as long as it lasts.
    static func keeps(_ s: Session) -> Bool { s.pictureInPicture || s.staysConnected || s.transferring || s.microphone }

    /// Whether a window dials by itself (the automatic reconnect): only while it is seen, or its picture is in Picture in
    /// Picture, which counts as the foreground (PictureInPicturePolicy.running). A tap's dial asks nothing here.
    static func dials(_ place: Place, pictureInPicture: Bool) -> Bool {
        switch place {
        case .shown: return true
        case .hidden: return pictureInPicture
        case .gone: return false
        }
    }

    /// Whether a window may start the search for Macs nearby (peer-to-peer Wi-Fi).
    static func searchesNearby(_ place: Place) -> Bool { place == .shown }

    /// A reconnect's loss, once its window is seen again at `now` after going out of sight at `hiddenSince`: the time out of
    /// sight counts for nothing (it dialed nothing then), so what was left of its tries is left still; a session lost, or
    /// ended, while the window was hidden is lost now. A window never hidden changes nothing.
    static func lostAt(_ lostAt: Double, hiddenSince: Double?, now: Double) -> Double {
        guard let hiddenSince, now > hiddenSince else { return lostAt }
        return now - max(0, hiddenSince - lostAt)
    }

    // MARK: - One window over time

    /// One window from its first moment on: where it is, since when nothing keeps its session, and what each event asks of
    /// StreamClient+Window, which only carries the answers out.
    struct Life: Equatable {
        private(set) var place = Place.shown
        /// When it went out of sight; nil while it is seen.
        private(set) var hiddenSince: Double?
        /// Since when nothing keeps the hidden window's session: the end is `hiddenGrace` after it.
        private var unkeptSince: Double?
        /// When the next look is due.
        private(set) var due: Double?

        /// What StreamClient does after an event.
        struct Effects: Equatable {
            /// End what runs: the session, its reconnect held until the window is seen, and the search nearby.
            var end = false
            /// The window is gone: end everything, for good.
            var retire = false
            /// The window is seen again after `hiddenSince`: what waited for it goes on.
            var resume = false
            var hiddenSince: Double?
            /// Look again at this time (`look`).
            var lookAt: Double?

            static let none = Effects()
        }

        /// The window went out of sight. A second word of it changes nothing.
        mutating func hid(_ s: Session, now: Double) -> Effects {
            guard place == .shown else { return .none }
            place = .hidden
            hiddenSince = now
            unkeptSince = nil
            due = nil
            return look(s, now: now)
        }

        /// The window is on screen: one seen already changes nothing, and one gone lives again (iOS gave its views another
        /// window, which nothing promises it never does), so a window somebody looks at is never left dead.
        mutating func seen() -> Effects {
            guard place != .shown else { return .none }
            let since = hiddenSince
            self = Life()
            return Effects(resume: true, hiddenSince: since)
        }

        /// The window is gone.
        mutating func went() -> Effects {
            guard place != .gone else { return .none }
            self = Life()
            place = .gone
            return Effects(retire: true)
        }

        /// A look at a hidden window: as it hides, when one is due, and when what runs or keeps it changed (a session came
        /// up, Picture in Picture ended). Idle, it needs no other; kept, it is looked at again after `hiddenGrace`, since a
        /// transfer's end or the switch says nothing here.
        mutating func look(_ s: Session, now: Double) -> Effects {
            guard place == .hidden, !s.idle else {
                unkeptSince = nil
                due = nil
                return .none
            }
            if let due, now > due + lateBy {
                return next(now + settle)
            }
            guard !keeps(s) else {
                unkeptSince = nil
                return next(now + hiddenGrace)
            }
            let since = unkeptSince ?? now
            unkeptSince = since
            guard now >= since + hiddenGrace else { return next(since + hiddenGrace) }
            // What a look cannot end (a tap's dial, which has limits of its own) is looked at again.
            var effects = next(now + hiddenGrace)
            effects.end = true
            return effects
        }

        private mutating func next(_ at: Double) -> Effects {
            due = at
            return Effects(lookAt: at)
        }
    }

    // MARK: - Words

    enum Copy {
        /// Added to Stay Connected in the Background's footnote on a device that opens several Sill windows.
        static let staysConnected = sentenceGap + String(localized: "With several Sill windows, one you can’t see stays connected while you use another.")
    }
}

/// Between two sentences joined into one footnote: a space in English, none in Chinese and Japanese.
private var sentenceGap: String {
    String(localized: "SentenceGap", defaultValue: " ", comment: "Between two sentences joined into one footnote: a space in English; empty in Chinese.")
}
