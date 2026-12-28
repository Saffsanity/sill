import Foundation

/// What macOS's own log of this process says of its network filter, read when devices' connections stall (issue #314,
/// and probably #572). On the reporters' Macs every connection of a device's stopped inside Sill before TLS, and it was
/// macOS's log, not Sill's, that said why: the filter's client, which macOS runs inside every app that listens with
/// Network.framework, failed there ("Got an error on the XPC connection when sending a new flow message: Connection
/// interrupted", "Received invalid reply from , dropping", "Filter failed to retrieve client crypto key"), so the firewall
/// was never asked about the connection. Seeing that took `log show` with a predicate in Terminal, twice, by people who
/// knew how. Now, when a run of stalls is said (StallRun), Sill reads those lines of its own process (FilterLog) and says
/// in one line of Sill.log whether they are there. It says what was counted and no more: one of those reporters had the
/// first line beside a connection that went through all the same (#314, 2026-11-12), so a line is no proof that a
/// connection stopped there, and a filter can fail in a way none of the three tells.
///
/// Only counts leave here, never a line of macOS's log itself, which may name an address. Pure (Foundation alone):
/// Tests/checks/filter-signs.
package enum FilterSigns {
    /// The subsystem the filter's client logs under.
    package static let subsystem = "com.apple.networkextension"

    /// One kind of failure, in the order the line names them.
    package enum Sign: Int, CaseIterable, Sendable {
        /// "Got an error on the XPC connection when sending a new flow message": the filter was not reached.
        case unasked
        /// "Received invalid reply from , dropping": what came back was no verdict.
        case unanswered
        /// "Filter failed to retrieve client crypto key": the client has no key to ask with.
        case noKey

        /// The words of macOS's line that tell it, lowercased; no other line of the subsystem has them.
        var telling: String {
            switch self {
            case .unasked: return "when sending a new flow message"
            case .unanswered: return "received invalid reply"
            case .noKey: return "failed to retrieve client crypto key"
            }
        }

        /// In the line: what happened, so many times.
        func words(_ n: Int) -> String {
            let times = n == 1 ? "once" : "\(n) times"
            switch self {
            case .unasked: return "it could not ask about a new connection \(times)"
            case .unanswered: return "the answer it got was none \(times)"
            case .noKey: return "it had no key for the filter \(times)"
            }
        }
    }

    /// What macOS's log is asked for: the lines of the subsystem that have a failure's telling words, in any case.
    static var lines: NSPredicate {
        NSPredicate(format: "subsystem == %@ AND (" + Sign.allCases.map { _ in "composedMessage CONTAINS[c] %@" }.joined(separator: " OR ") + ")",
                    argumentArray: [subsystem] + Sign.allCases.map(\.telling))
    }

    /// Which failure one line of the subsystem tells, if any: by its telling words, in any case.
    package static func sign(_ message: String) -> Sign? {
        let m = message.lowercased()
        return Sign.allCases.first { m.contains($0.telling) }
    }

    /// How often each failure is among `messages`.
    package static func count(_ messages: [String]) -> [Sign: Int] {
        messages.reduce(into: [:]) { counts, m in if let s = sign(m) { counts[s, default: 0] += 1 } }
    }

    /// What a read of the log came to.
    package enum Reading: Equatable, Sendable {
        case read([Sign: Int])
        /// macOS would not hand the log over.
        case unreadable
    }

    /// Sill.log's line, a moment after the one that says the run (StallRun.sayLine), for the same door.
    package static func line(door: String, _ reading: Reading, minutes: Int) -> String {
        guard case .read(let counts) = reading else {
            return "\(door): macOS’s own log could not be read, so whether its network filter fails inside Sill is not known."
        }
        let found = Sign.allCases.compactMap { s in counts[s].flatMap { $0 > 0 ? s.words($0) : nil } }
        guard !found.isEmpty else {
            return "\(door): macOS’s own log has no failure of its network filter inside Sill in the last \(minutes) minutes, of the three kinds known from issue 314."
        }
        return "\(door): macOS’s own log has its network filter failing inside Sill in the last \(minutes) minutes: \(found.joined(separator: ", ")). "
            + "Each can hold a connection before the firewall is asked about Sill (issue 314)."
    }
}
