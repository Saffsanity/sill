import Foundation

/// Pairing over the USB cable with a Mac that asks its person first (the record's `c`, CableTXT): when this device asks by
/// itself, what it makes of the Mac's answers, and the words on the connect screen. A Mac without `c` pairs as before, by a
/// tap, and nothing here applies to it.
///
/// Pure (Foundation), checked on its own in Tests/checks/cable-ask with the Mac's side. StreamClient+Home does what it says.
enum CableAskPolicy {
    /// The device's own ask as it is plugged in, once each time: the Mac's question then comes up without a tap here. The
    /// connection still waits for one.
    struct PlugIn: Equatable {
        struct Row: Equatable {
            var id: String
            /// Its Mac is at the other end of a USB cable, whatever this device knows of that Mac.
            var cable: Bool
            /// The Mac asks its person (`c`), and a tap on the row would ask to pair with any key or that Mac's own.
            var asks: Bool
        }
        /// Rows on the cable that have had their ask since they were plugged in.
        private(set) var spent: Set<String> = []

        /// A look at the connect screen's rows. The row to ask now, which then has had its ask; nil for none. `idle`:
        /// nothing else is under way here (a session, another ask, a reconnect, the app in the background).
        mutating func look(_ rows: [Row], idle: Bool) -> String? {
            spent.formIntersection(rows.filter(\.cable).map(\.id))
            guard idle, let row = rows.first(where: { $0.cable && $0.asks && !spent.contains($0.id) }) else { return nil }
            spent.insert(row.id)
            return row.id
        }
        /// A tap asked there, or the Mac removed this device while it was plugged in: the next one is a tap's, or the next
        /// plug-in's.
        mutating func spend(_ ids: [String]) { spent.formUnion(ids) }
        /// The wait was cut off here (Sill went to the background, the device slept) with the cable in: ask again, which
        /// also hears of an Allow clicked meanwhile.
        mutating func again(_ id: String) { spent.remove(id) }
    }

    /// The Mac's answers that are the question's own; any other is DiscoveryPolicy.askAnswer's.
    enum Answer: Equatable {
        /// Its person has yet to click Allow, or to unlock the Mac first: another answer follows on this connection.
        case waiting(locked: Bool)
        /// Don't Allow; `later`: too often, so the Mac does not ask again for a while.
        case declined(later: Bool)
    }

    static func answer(ok: Bool, reason: String?, waiting: Bool?, retryAfter: Double?) -> Answer? {
        guard !ok else { return nil }
        if waiting == true { return .waiting(locked: reason == "locked") }
        return reason == "declined" ? .declined(later: retryAfter != nil) : nil
    }

    /// Whether the last answer's words show. After the device's own ask only once its person saw it wait: plugged into a Mac
    /// that said no, or that cannot be reached, an open Sill says nothing.
    static func speaks(plugged: Bool, waited: Bool) -> Bool { !plugged || waited }

    enum Copy {
        static func waiting(mac: String, device: String, locked: Bool) -> String {
            locked ? String(localized: "Unlock \(mac) to pair this \(device).") : String(localized: "Click Allow on \(mac) to pair this \(device).")
        }
        static func declined(mac: String, device: String, later: Bool) -> String {
            later ? String(localized: "\(mac) didn\u{2019}t allow this \(device). It can ask again in a few minutes.")
                  : String(localized: "\(mac) didn\u{2019}t allow this \(device). To ask again, unplug it and plug it back in.")
        }
        /// Allowed after the device asked by itself: the connection waits for a tap.
        static func paired(mac: String) -> String { String(localized: "Paired with \(mac) over the cable. Tap it to connect.") }
        /// VoiceOver's hint for the row.
        static func hint(mac: String) -> String { String(localized: "Pairs when you click Allow on \(mac), then connects.") }
        /// Under the code field, for a Mac nobody can see (DiscoveryPolicy.HomeCopy.cantSeeScreen for one that does not ask).
        static func cantSeeScreen(mac: String, device: String) -> String {
            String(localized: "Can\u{2019}t see \(mac)\u{2019}s screen? Connect this \(device) to it with a cable, then click Allow on the Mac through Screen Sharing.")
        }
    }
}
