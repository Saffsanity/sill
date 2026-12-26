import Foundation

/// A home listener that failed is built again (issue #318). Sill for Mac said "Not Visible on the
/// Network" with "-65563: ServiceNotRunning. Quit and reopen Sill to try again." until it was
/// reopened (the reporter's menu, 2026-11-06): DNS-SD's ServiceNotRunning is what a listener's
/// Bonjour registration fails with when mDNSResponder goes away under it (it restarts, around a
/// sleep or a network change), and a failed NWListener never recovers by itself. Nothing tried
/// again; quitting and reopening did, with a new listener.
///
/// So Sill.app, which keeps running when its listener fails, replaces it (StreamServer's
/// replacement, the one Direct Wireless uses) after a short wait that grows with each failure in a
/// row, and at once when the Mac wakes. A listener whose service registers, or one with no
/// service that is ready, ends the run of failures. The CLI exits on a failed listener, as it always
/// has: it never tries again. Pure: Foundation alone, checked by Tests/checks/listener-retry.
package enum ListenerRetry {
    /// The waits before each try, in seconds: the first try 2 s after the failure (mDNSResponder
    /// is back within a second or two of a restart), then longer, and every 30 s from the fourth on,
    /// as the remote door's own retry.
    package static let delays: [TimeInterval] = [2, 5, 15, 30]

    /// The wait before the next try, after `failures` failures in a row (1 for the first).
    package static func delay(afterFailures failures: Int) -> TimeInterval {
        delays[min(max(failures, 1), delays.count) - 1]
    }

    /// Whether the run of failures ends: the listener's service registered, or, with no service to
    /// register (a host that does not advertise), the listener is ready.
    package static func recovered(ready: Bool, registered: Bool, advertises: Bool) -> Bool {
        advertises ? registered : ready
    }

    /// The log's line when a try is due: the wait in whole seconds and which try it is.
    package static func waitLine(failures: Int) -> String {
        "Listener: trying again in \(Int(delay(afterFailures: failures))) s (try \(failures))."
    }

    /// The log's line once a try is listening, on its port when known.
    package static func backLine(port: UInt16?, advertised: Bool) -> String {
        "Listener: listening" + (port.map { " on port \($0)" } ?? "") + " again" + (advertised ? ", advertised again." : ".")
    }

    /// The status menu's subtitle under "Not Visible on the Network": the failure, and that Sill
    /// tries again by itself (it used to say to quit and reopen it).
    package static func subtitle(error: String) -> String {
        String(localized: "\(error). Sill is trying again.")
    }
}
