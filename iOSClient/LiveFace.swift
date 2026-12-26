import Foundation

/// What Sill's one Live Activity card shows, and in which words (docs/live-activities-plan.md): the app hands it to iOS and the
/// widget extension draws it, on the Lock Screen and in the Dynamic Island. Whoever can see the Lock Screen can read it, so it
/// holds the Mac's name and nothing else of the person's.
///
/// Pure: Foundation only, in both targets (Tests/checks/live-activities).
struct LiveFace: Codable, Hashable, Sendable {
    enum What: String, Codable, CaseIterable, Sendable {
        /// An app on the Mac listens to this device's microphone.
        case hears
        /// It wants to, and a call on this device has the microphone.
        case paused
        /// Sill was left, and the Mac still keeps the session (Stay Connected in the Background).
        case held
        /// That time is up.
        case ended
    }

    var what: What
    /// The Mac's name, and its kind (MacIcon.symbol).
    var mac: String
    var kind: String?
    /// "iPhone" or "iPad".
    var device: String
    /// Since when; iOS draws the clock.
    var since: Date
    /// `held`: until when, once iOS has said how long it lets Sill run.
    var until: Date?

    private var macWord: String { mac.isEmpty ? String(localized: "Your Mac") : mac }

    /// Its two lines. `stale`: Sill has not said for a while that it is still so (it was closed, or it crashed), and iOS itself
    /// turns the card to that, so it never goes on claiming what may have stopped. Each a whole sentence in String(localized:), which
    /// finds it in the catalog of the program that draws the card: the extension's own.
    func words(stale: Bool) -> (title: String, detail: String) {
        switch stale ? (held ? .ended : nil) : Optional(what) {
        case nil: return (String(localized: "Not up to date"), String(localized: "Tap to open Sill."))
        case .hears?: return (String(localized: "\(macWord) hears you"), String(localized: "This \(device)’s microphone"))
        case .paused?: return (String(localized: "Microphone paused"), String(localized: "Paused during the call on this \(device)."))
        case .held?: return (String(localized: "Connected to \(macWord)"), String(localized: "Tap to go back"))
        case .ended?: return (String(localized: "Your session has ended"), String(localized: "Tap to go back to \(mac.isEmpty ? String(localized: "your Mac") : mac)"))
        }
    }

    /// The way back's: the session waits, or has ended.
    var held: Bool { what == .held || what == .ended }

    static let stop = String(localized: "Stop Microphone")
    func stops(stale: Bool) -> Bool { !stale && what == .hears }

    /// The clock beside the words: only while it counts something true.
    func clock(stale: Bool) -> ClosedRange<Date>? {
        !stale && what == .hears ? since...since.addingTimeInterval(Self.longest) : nil
    }

    /// The ring that empties as the session's time runs out.
    func ring(stale: Bool) -> ClosedRange<Date>? {
        guard !stale, what == .held, let until, until > since else { return nil }
        return since...until
    }

    /// iOS ends every Live Activity after eight hours.
    static let longest: Double = 8 * 3600

    /// The sign for what it is about, small in the island.
    func symbol(stale: Bool) -> String {
        if stale || held { return MacIcon.symbol(kind) }
        return what == .paused ? "mic.slash.fill" : "mic.fill"
    }
}
