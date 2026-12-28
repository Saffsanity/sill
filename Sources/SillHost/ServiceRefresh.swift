import Foundation

/// The home listener's Bonjour registration set again when it went and no new one came, and after
/// the Mac wakes or its network changes (asked for by mail, 2026-12-20: a Mac on home Wi-Fi showed
/// as Remote on the device after about a day, until Sill was quit and reopened). A device lists a Mac
/// at home only while its Bonjour registration lasts; the remote listener answers whatever happens
/// to it, so without one the device shows the Mac as Remote. NWListener's `.remove` only set the
/// status back to "Registering", and nothing but `start()` set the service again.
///
/// So Sill.app (the CLI, whose stdout stays as it was, never), and a test host that asks with
/// SILL_TEST_REGISTRATION, run a short series of tries: a cause starts it, each try waits longer
/// than the one before, the first sets the service on the running listener again, the later ones
/// replace the listener (the replacement Direct Wireless and ListenerRetry use, which registers
/// afresh), a registration ends it, and after the last it stops until the next cause: never a
/// loop. A wake or a network change sets the service again once even while it is registered (the
/// registration may have gone without a word); a listener that failed is ListenerRetry's, not
/// this. The remote listener is never touched. Pure: Foundation alone, checked by
/// Tests/checks/service-refresh.
package enum ServiceRefresh {
    /// What starts a series of tries.
    package enum Cause: String, Equatable, CaseIterable {
        /// Bonjour removed the registration (NWListener's `.remove`).
        case removed
        /// The Mac woke from sleep (NSWorkspace's didWake).
        case woke
        /// The Mac's network changed (another Wi-Fi or wired network, or one came back).
        case network

        /// How the log names it.
        package var words: String {
            switch self {
            case .removed: return "the registration was removed"
            case .woke: return "the Mac woke"
            case .network: return "the network changed"
            }
        }
    }

    /// What a try does.
    package enum Step: Equatable {
        /// Sets the running listener's service again (a fresh TXT record, as `updateService`).
        case setService
        /// Replaces the listener (StreamServer's replacement), which makes a new registration.
        case replaceListener
    }

    /// The waits before each try, from the cause or the try before, in seconds: 5 s (a removal that
    /// Bonjour undoes by itself, a network still settling after a wake, has come back by then), then
    /// 15 s, a minute, 5 minutes and 15 minutes. Five tries in all, about 22 minutes, then none until
    /// the next cause.
    package static let delays: [TimeInterval] = [5, 15, 60, 300, 900]

    /// The wait before try `n` (1 for the first), or nil past the last: the series stops.
    package static func delay(beforeTry n: Int) -> TimeInterval? {
        guard n >= 1, n <= delays.count else { return nil }
        return delays[n - 1]
    }

    /// What try `n` does: the first sets the service again, the later ones replace the listener.
    package static func step(try n: Int) -> Step {
        n <= 1 ? .setService : .replaceListener
    }

    /// Whether Bonjour's `.remove` of `name` is the loss of the registration: not of a name a rename gave up (`retired`),
    /// and not of any name but the one registered now. A Mac registered as "Kitchen (2)" that gets "Kitchen" back is told
    /// of the new name and then of the old one's going, which until 2026-12-25 read as the new one's: the menu said
    /// "Registering…", and the listener was replaced 20 s later, off the devices' lists for a moment. With nothing
    /// registered a removal starts a series as before.
    package static func loses(_ name: String?, retired: Set<String>, registered: String?) -> Bool {
        guard let name else { return true }
        if retired.contains(name) { return false }
        return registered == nil || registered == name
    }

    /// Whether a cause starts a series now. Not while one runs (it keeps its waits, so causes that
    /// come often never make the tries come faster), not while the listener has failed
    /// (ListenerRetry tries it again, and its registration ends that), and a removal only while
    /// nothing is registered (a `.remove` of a name an `.add` already replaced is no loss).
    package static func starts(_ cause: Cause, running: Bool, listenerFailing: Bool, registered: Bool) -> Bool {
        if running || listenerFailing { return false }
        return cause == .removed ? !registered : true
    }

    /// Whether try `n` of a series `cause` started is still to be made when it is due: never while
    /// the listener has failed; the first try of a wake or a network change even while registered
    /// (the registration may have gone without a `.remove`), any other only while nothing is.
    package static func tryNeeded(_ cause: Cause, try n: Int, registered: Bool, listenerFailing: Bool) -> Bool {
        if listenerFailing { return false }
        if n <= 1, cause != .removed { return true }
        return !registered
    }

    /// The network as a change is judged: whether it is usable, its Wi-Fi and wired interfaces and
    /// its gateways. Another VPN, peer-to-peer or cellular interface coming and going is no change.
    package struct Network: Equatable {
        package var satisfied: Bool
        package var interfaces: [String]
        package var gateways: [String]

        package init(satisfied: Bool, interfaces: [String], gateways: [String]) {
            self.satisfied = satisfied
            self.interfaces = interfaces.sorted()
            self.gateways = gateways.sorted()
        }
    }

    /// Whether an interface counts for the network: Wi-Fi or wired, and never peer-to-peer Wi-Fi (awdl, llw),
    /// which comes and goes with Direct Wireless and AirDrop.
    package static func homeInterface(name: String, wifiOrWired: Bool) -> Bool {
        wifiOrWired && !name.hasPrefix("awdl") && !name.hasPrefix("llw")
    }

    /// Whether the network changed in a way that starts a series: a usable network that differs
    /// from the last one seen. The first one seen (at launch) is none, and one that is not usable is
    /// none (the next usable one is).
    package static func networkChanged(from old: Network?, to new: Network) -> Bool {
        guard let old else { return false }
        return new.satisfied && new != old
    }

    /// What the status shows when the listener says it is ready: the name Bonjour registered while
    /// that registration lasts (a listener back from waiting keeps it, and no new `.add` comes, so
    /// "Registering on the local network…" would stay while devices see the Mac), else nil:
    /// registering.
    package static func nameAtReady(registered name: String?) -> String? { name }

    // MARK: The log's lines (Sill.app's log: Sill menu › Show Log…), which tell the next report what happened

    /// A registration went: which name.
    package static func removedLine(name: String?) -> String {
        "Bonjour: the registration" + (name.map { " as “\($0)”" } ?? "") + " was removed."
    }

    /// A series starts, or its next try waits.
    package static func waitLine(_ cause: Cause, try n: Int) -> String {
        guard let d = delay(beforeTry: n) else { return stopLine(cause) }
        return "Bonjour: \(cause.words); \(n == 1 ? "setting the service again" : "trying again") in \(Int(d)) s (try \(n) of \(delays.count))."
    }

    /// A try is made.
    package static func stepLine(_ step: Step, try n: Int) -> String {
        switch step {
        case .setService: return "Bonjour: setting the service again (try \(n))."
        case .replaceListener: return "Bonjour: no registration yet; replacing the listener (try \(n))."
        }
    }

    /// The series ended with a registration.
    package static func registeredLine(name: String) -> String {
        "Bonjour: registered as “\(name)” again."
    }

    /// The series ended without one, after the last try.
    package static func stopLine(_ cause: Cause) -> String {
        "Bonjour: still not registered after \(delays.count) tries (\(cause.words)); trying again at the next wake or network change."
    }

    // MARK: TEST ONLY: SILL_TEST_REGISTRATION

    /// SILL_TEST_REGISTRATION's events, "drop@3,wake@30,network@45": at each second after the
    /// listener's first registration, a test host acts as though Bonjour removed it (`drop`), the
    /// Mac woke or its network changed. Anything else is left out; nil when nothing is left.
    package static func testEvents(_ text: String) -> [(cause: Cause, at: TimeInterval)]? {
        var events: [(cause: Cause, at: TimeInterval)] = []
        for item in text.split(separator: ",") {
            let parts = item.split(separator: "@", omittingEmptySubsequences: false)
            guard parts.count == 2, let at = TimeInterval(parts[1].trimmingCharacters(in: .whitespaces)), at >= 0, at.isFinite else { continue }
            switch parts[0].trimmingCharacters(in: .whitespaces) {
            case "drop": events.append((.removed, at))
            case "wake": events.append((.woke, at))
            case "network": events.append((.network, at))
            default: continue
            }
        }
        return events.isEmpty ? nil : events.sorted { $0.at < $1.at }
    }
}
