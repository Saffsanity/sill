import Foundation

/// Sill's Live Activities (docs/live-activities-plan.md; Noah, 2026-12-26: "I would like it to be a switch in settings
/// and there to be a checkbox menu or something along those lines that allows users to decide which live activities they
/// want to use instead of having them all, but by default enable them all. Enable live activities by default."): the one
/// switch and the list under it, which kinds this device has, what each lets go on once Sill has left the screen, and
/// every word of theirs in Settings. The device's own, never sent to a Mac.
///
/// A kind is more than a card: it is what lets the thing under it go on. Unticked, or with the switch off, nothing of it
/// runs and the thing ends as it did before there were Live Activities: a transfer after iOS's 30 seconds.
///
/// Pure: Foundation only (Tests/checks/live-activities). ContinuedTransfer and StreamClient+LiveActivities carry it out.
enum LiveActivities {
    /// Each kind, in the order of the list.
    enum Kind: String, CaseIterable, Hashable, Sendable {
        /// Files and photos to and from the Mac, to their end. The card is iOS's own (BGContinuedProcessingTask).
        case files
    }

    // MARK: The switch and the ticks

    static let key = "Sill.liveActivities"
    static let defaultOn = true
    static func tickKey(_ kind: Kind) -> String { "Sill.liveActivity." + kind.rawValue }

    /// What the person chose: on and every kind ticked unless they said otherwise. The ticks keep while the switch is off.
    struct Choice: Equatable {
        var on = LiveActivities.defaultOn
        var unticked: Set<Kind> = []

        func wants(_ kind: Kind) -> Bool { on && !unticked.contains(kind) }
    }

    /// The choice as UserDefaults holds it (`stored`, its `object(forKey:)`): only what was set by hand is there. A launch
    /// argument's string is read as UserDefaults reads one.
    static func choice(_ stored: (String) -> Any?) -> Choice {
        func flag(_ key: String) -> Bool {
            switch stored(key) {
            case let flag as Bool: return flag
            case let text as String: return NSString(string: text).boolValue
            default: return defaultOn
            }
        }
        return Choice(on: flag(key), unticked: Set(Kind.allCases.filter { !flag(tickKey($0)) }))
    }

    // MARK: Which kinds a device has

    /// `system`: iOS's major version. The iPad app on a Mac has none: nothing there leaves the screen this way.
    static func kinds(system: Int, onMac: Bool) -> [Kind] {
        guard !onMac else { return [] }
        return Kind.allCases.filter { $0 != .files || system >= 26 }
    }

    // MARK: Files on their way

    /// One transfer as its card tells it: how many files, how far. Never a name: anyone can read a Lock Screen.
    struct Transfer: Equatable {
        /// Its bytes go out; else they come in.
        var out: Bool
        var files: Int
        var moved: UInt64
        var total: UInt64
        /// Before its first byte: the words the chip in Sill has then (the Mac is asked, the files are read).
        var waits: String?
        /// The person began it here, by a tap: Send, Accept, Get Files. iOS lets nothing else go on (Apple: "only in
        /// response to someone’s action"), so files that come unasked keep iOS's 30 seconds.
        var byPerson = true
    }

    /// Whether iOS is asked to let the transfers that run go on: the kind wanted here, one the person began, and Sill not
    /// in the background, where iOS starts none.
    static func asks(wanted: Bool, transfers: [Transfer], inBackground: Bool) -> Bool {
        wanted && !inBackground && transfers.contains { $0.byPerson }
    }

    /// Whether a transfer stops as iOS's 30 seconds in the background are up: not while its card carries it.
    static func stopsAtLimit(carried: Bool) -> Bool { !carried }

    /// What iOS's card says, and its bar. One card for both ways: a second would say the same twice.
    struct Words: Equatable {
        var title: String
        var detail: String
        var moved: Int64
        var total: Int64
    }

    static func words(_ transfers: [Transfer], mac: String) -> Words? {
        guard let first = transfers.first else { return nil }
        let files = transfers.reduce(0) { $0 + $1.files }
        let moved = transfers.reduce(UInt64(0)) { $0 &+ min($1.moved, $1.total) }, total = transfers.reduce(UInt64(0)) { $0 &+ $1.total }
        let count = files == 1 ? "1 file" : "\(files) files", mac = mac.isEmpty ? "your Mac" : mac
        let both = transfers.contains { $0.out != first.out }
        let title = both ? "\(count) on their way" : first.out ? "Sending \(count) to \(mac)" : "Receiving \(count) from \(mac)"
        let waits = moved == 0 ? transfers.compactMap(\.waits).first : nil
        let share = total == 0 ? 0 : Int((Double(moved) / Double(total) * 100).rounded(.down))
        return Words(title: title, detail: waits ?? "\(share)% · \(size(moved, of: total))",
                     moved: Int64(clamping: moved), total: max(1, Int64(clamping: total)))
    }

    /// "1.2 GB of 2.9 GB": decimal, as Finder and the chip count.
    static func size(_ moved: UInt64, of total: UInt64) -> String { "\(size(moved)) of \(size(total))" }

    private static func size(_ bytes: UInt64) -> String {
        for (scale, unit) in [(1e12, "TB"), (1e9, "GB"), (1e6, "MB"), (1e3, "KB")] where Double(bytes) >= scale {
            let v = Double(bytes) / scale
            return v < 9.95 ? String(format: "%.1f", v) + " " + unit : "\(Int(v.rounded())) \(unit)"
        }
        return bytes == 1 ? "1 byte" : "\(bytes) bytes"
    }

    /// iOS's card is told at most this often, however fast the bytes go: each word to it costs.
    static let tellEvery = 1.0

    /// Whether to tell it `new` now: at once where the title turned, else a change of words a second after the last.
    static func tells(_ new: Words, last: Words?, at: Double, now: Double) -> Bool {
        guard let last, new.title == last.title else { return true }
        return new != last && now - at >= tellEvery
    }

    // MARK: What keeps the session

    /// Sill has left the screen and something with a card of its own keeps it running: the session goes on past iOS's 30
    /// seconds, without its picture. Files, while iOS carries them.
    static func keepsSession(filesCarried: Bool) -> Bool { filesCarried }

    // MARK: Words in Settings

    enum Copy {
        static let title = "Live Activities"

        static func name(_ kind: Kind) -> String {
            switch kind {
            case .files: return "Files on Their Way"
            }
        }

        /// The one sentence under a kind's name.
        static func line(_ kind: Kind) -> String {
            switch kind {
            case .files:
                return "Files and photos you send or get go on to the end after you leave Sill, and you see how far they are."
            }
        }

        /// Under the card. On: what they are, and what they cost. Off: what happens without them.
        static func footnote(on: Bool, device: String, kinds: [Kind]) -> String {
            guard on else { return "Turned off, \(without(kinds))." }
            let place = device == "iPhone" ? "See on your Lock Screen, and in the Dynamic Island if your iPhone has one," : "See on your Lock Screen"
            return "\(place) what goes on after you leave Sill. Each one uses battery only while it goes on."
        }

        private static func without(_ kinds: [Kind]) -> String {
            kinds.contains(.files) ? "files stop about 30 seconds after you leave Sill" : "nothing shows after you leave Sill"
        }

        /// What VoiceOver says of a kind's row after its name and sentence.
        static func spoken(ticked: Bool) -> String { ticked ? "On" : "Off" }
    }
}
