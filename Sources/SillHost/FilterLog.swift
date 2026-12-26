import Foundation
import OSLog

/// Reads what FilterSigns judges: the lines macOS's own log has of its network filter's client inside this process (issue
/// #314). An app may read its own process's entries with no entitlement and no permission (OSLogStore's
/// `currentProcessIdentifier` scope); nothing of another process is asked for.
///
/// On a queue of its own: a read takes a moment, and the door's queue carries every device's traffic. Asked only when a
/// run of stalled connections is said (Door), which is once in ten minutes at most. Nothing is printed here and no line
/// of the log leaves: FilterSigns counts.
enum FilterLog {
    private static let queue = DispatchQueue(label: "sill.filter-log", qos: .utility)
    /// The most of those lines one read takes: a log that floods is not read to its end.
    static let most = 5_000

    /// The last `seconds` of this process's log, counted; `then` is called on this type's queue.
    static func read(last seconds: Double, then: @escaping @Sendable (FilterSigns.Reading) -> Void) {
        queue.async {
            let since = Date(timeIntervalSinceNow: -seconds)
            do {
                let store = try OSLogStore(scope: .currentProcessIdentifier)
                // The failures' lines alone: with every line of the subsystem, oldest first, a busy filter's own chatter used
                // up `most` before the newest ones, the failures, were reached.
                let entries = try store.getEntries(at: store.position(date: since), matching: FilterSigns.lines)
                var messages: [String] = []
                // By each line's own date too: a store that starts from its beginning whatever it was asked must not
                // count an older run's failures for this one.
                for case let entry as OSLogEntryLog in entries where entry.date >= since {
                    messages.append(entry.composedMessage)
                    if messages.count >= most { break }
                }
                then(.read(FilterSigns.count(messages)))
            } catch {
                then(.unreadable)
            }
        }
    }
}
