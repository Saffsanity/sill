import Foundation
import StreamProtocol

/// Which way a remote connection went (issue #525: on cellular, Sill's dial of the Mac's Tailscale address never reached
/// the Mac while Safari's did, and nothing on the iPhone said that iOS had sent Sill's outside the VPN): each address a
/// dial tried, over what iOS sent it, how it ended and how long that took. RemoteConnector fills it in; this is what the
/// person reads and can copy:
///
/// - `line`, under the status line after a dial that failed without the Mac's own word: where the connection that the
///   status line speaks of went. "Sill tried 100.101.102.103 over cellular, not through your VPN."
/// - `copied`, what Copy beside it puts on the pasteboard, and Copy on the Settings panel's "Connected through Tailscale."
///   for a connection that worked: every address in order, with this app's version and this device's model and system. For
///   a bug report, so nothing in it says whose it is: no Mac's name, and no address, only what kind each one is.
///
/// Pure: Foundation and StreamProtocol, with RemoteDialPolicy and StatsForNerds' time stamp; checked in
/// Tests/checks/dial-report.
struct DialReport: Equatable {
    /// Why iOS had no way for a connection at all (NWPath.unsatisfiedReason).
    enum Closed: String, CaseIterable { case noNetwork, cellularOff, wifiOff, localNetworkOff, vpnOff }

    /// The way of one connection, as its path says it (RemoteConnector.way).
    struct Way: Equatable {
        /// Nil while iOS has a way for it.
        var closed: Closed?
        /// What it goes over: a tunnel, which is a VPN's, or a network of this device's.
        var tunnel = false
        var cellular = false
        var wifi = false
        var wired = false
        /// Those interfaces' names ("utun4", "pdp_ip0"), for the copied text.
        var names: [String] = []
    }

    /// One address the dial tried.
    struct Attempt: Equatable {
        var candidate: RemoteDialPolicy.Candidate
        /// Nil when iOS had said nothing of its path yet.
        var way: Way?
        var seconds: Double
        /// How it ended; nil while `connected`, and for one Sill let go (another address had connected).
        var end: RemoteDialPolicy.End?
        var connected = false
    }

    var attempts: [Attempt] = []
    /// This device's VPN tunnels that were up as the dial ended (`tunnels(_:)`).
    var tunnels: [String] = []

    /// The dial whose connection came up and then ended as `end` says before the Mac had sent its window list, so it
    /// failed after all (StreamClient.sessionEnded).
    func endingConnected(_ end: RemoteDialPolicy.End) -> DialReport {
        var next = self
        for i in next.attempts.indices where next.attempts[i].connected {
            next.attempts[i].connected = false
            next.attempts[i].end = end
        }
        return next
    }

    // MARK: - What the person reads

    /// Whether a failure leaves the way open to question: silence, a name nobody knows, a stranger's answer or a
    /// refusal, which may be another machine's (100.64.0.0/10, Tailscale's numbers, are some carriers' own too). Never
    /// after the Mac's own word: it answered, so the way was right.
    static func tells(_ failure: RemoteDialPolicy.Failure) -> Bool {
        switch failure {
        case .refused, .vpnOff, .nameNotFound, .localNetwork, .notSill, .noAnswer: return true
        case .wrongMac, .revoked, .remoteOff, .busy, .noAddress: return false
        }
    }

    /// Under the status line of a dial that failed: the way of the address the failure came from (`candidate`), else of the
    /// last one tried. Nil with nothing to say: the Mac's own word, no attempt, or a path iOS said nothing of.
    func line(failure: RemoteDialPolicy.Failure, candidate: RemoteDialPolicy.Candidate?, device: String) -> String? {
        guard Self.tells(failure), let told = attempts.first(where: { $0.candidate == candidate }) ?? attempts.last,
              let way = told.way else { return nil }
        if let closed = way.closed { return Self.words(closed, device: device) }
        guard let how = Self.words(way, to: told.candidate) else { return nil }
        return "Sill tried \(told.candidate.display) \(how)."
    }

    /// "through your VPN", "over cellular, not through your VPN", "over Wi‑Fi": what it did not go through is said of a VPN's
    /// address alone. Nil when the path names nothing a person would know.
    static func words(_ way: Way, to candidate: RemoteDialPolicy.Candidate) -> String? {
        if way.tunnel { return "through your VPN" }
        let over: String
        if way.cellular { over = "over cellular" } else if way.wifi { over = "over Wi\u{2011}Fi" } else if way.wired { over = "over a wired network" } else { return nil }
        return isVPN(candidate) ? "\(over), not through your VPN" : over
    }

    static func words(_ closed: Closed, device: String) -> String {
        switch closed {
        case .noNetwork: return "This \(device) had no network."
        case .cellularOff: return "Cellular data is off for Sill in this \(device)’s Settings."
        case .wifiOff: return "Wi\u{2011}Fi is off for Sill in this \(device)’s Settings."
        case .localNetworkOff: return "Local Network is off for Sill in this \(device)’s Settings."
        case .vpnOff: return "This \(device)’s VPN isn’t connected."
        }
    }

    // MARK: - What Copy takes

    /// This app and this device, as the copied text names them.
    struct About: Equatable {
        /// "iPhone" or "iPad".
        var device: String
        /// "0.7.1 (2721)".
        var version: String
        /// "iPhone (iPhone18,3)", never the device's name.
        var model: String
        /// "iOS 27.1", "iPadOS 27.1".
        var system: String
    }

    /// The whole dial, a line for each address. `result`: "Connected through Tailscale", or "Not connected (vpnOff)".
    func copied(result: String, about: About, at date: Date, timeZone: TimeZone = .current) -> String {
        var lines = ["Sill connection report", StatsForNerds.timestamp(date, timeZone: timeZone),
                     "Sill for \(about.device) \(about.version) · \(about.model) · \(about.system)", "Remote connection: \(result)"]
        for (i, a) in attempts.enumerated() {
            lines.append("\(i + 1). \(Self.kind(a.candidate)): \(Self.way(a)); \(Self.end(a)); \(String(format: "%.1f", max(0, a.seconds))) s")
        }
        if attempts.isEmpty { lines.append("No address tried") }
        lines.append("VPN on this \(about.device): " + (tunnels.isEmpty ? "none seen" : "up (\(tunnels.joined(separator: ", ")))"))
        return lines.joined(separator: "\n") + "\n"
    }

    static func result(connected phrase: String) -> String { "Connected \(phrase)" }
    static func result(_ failure: RemoteDialPolicy.Failure) -> String { "Not connected (\(failure.rawValue))" }

    /// What kind of address it is, never the address: "Tailscale address, IPv4", "Internet name, typed here".
    static func kind(_ c: RemoteDialPolicy.Candidate) -> String {
        let whose: String
        if RemoteDialPolicy.isVPNAddress(c.host) { whose = "Tailscale" } else if c.kind == MacAddress.vpn { whose = "VPN" } else if c.kind == MacAddress.lan { whose = "Home network" } else { whose = "Internet" }
        return "\(whose) " + (c.isName ? "name" : "address, \(c.isIPv6 ? "IPv6" : "IPv4")")
            + (c.port == 7455 ? "" : ", its own port") + (c.typed ? ", typed here" : c.remembered ? ", from an earlier list" : "")
    }

    private static func way(_ a: Attempt) -> String {
        guard let way = a.way else { return "way unknown" }
        if let closed = way.closed { return "no way (\(closed.rawValue))" }
        let names = way.names.isEmpty ? "" : " (\(way.names.joined(separator: ", ")))"
        return (words(way, to: a.candidate) ?? "over another kind of network") + names
    }

    private static func end(_ a: Attempt) -> String {
        if a.connected { return "connected" }
        return a.end.map { words($0) } ?? "let go"
    }

    fileprivate static func words(_ end: RemoteDialPolicy.End) -> String {
        switch end {
        case .timeout: return "no answer"
        case .noWindowList: return "answered, then sent nothing"
        case .notSill: return "not Sill"
        case .posix(let code): return posix(code)
        case .dns(let code): return "its name not found (DNS \(code))"
        case .tls(let status): return "TLS refused (\(status))"
        case .tlsAfterReady(let status): return "TLS ended (\(status))"
        case .goodbye: return "the Mac said goodbye"
        }
    }

    private static func posix(_ code: Int32) -> String {
        switch code {
        case ECONNREFUSED: return "refused (\(code))"
        case ECONNRESET, ECONNABORTED, EPIPE: return "closed at the other end (\(code))"
        case ENETUNREACH, EHOSTUNREACH: return "no route (\(code))"
        case ENETDOWN, EHOSTDOWN: return "no network (\(code))"
        case ETIMEDOUT: return "no answer (\(code))"
        default: return "error \(code)"
        }
    }

    private static func isVPN(_ c: RemoteDialPolicy.Candidate) -> Bool {
        c.kind == MacAddress.vpn || RemoteDialPolicy.isVPNAddress(c.host)
    }

    // MARK: - This device's tunnels

    /// The VPN tunnels that are up, from this device's own addresses (getifaddrs): an interface a VPN app makes (utun…,
    /// ppp…) with an address of its own. iOS keeps utun interfaces for itself all the time, with a link-local IPv6 address and
    /// no other, so that one alone is no VPN; and ipsec interfaces, which a carrier's Wi-Fi calling makes too, are left out.
    static func tunnels(_ own: [(interface: String, address: [UInt8])]) -> [String] {
        var out: [String] = []
        for (name, address) in own where name.hasPrefix("utun") || name.hasPrefix("ppp") {
            let linkLocal = address.count == 16 ? address[0] == 0xFE && address[1] & 0xC0 == 0x80
                : address.count == 4 ? address[0] == 169 && address[1] == 254 : true
            if !linkLocal, !out.contains(name) { out.append(name) }
        }
        return out
    }

    // MARK: - The words around them

    enum Copy {
        static let button = String(localized: "Copy")
        static let copied = String(localized: "Copied")
        /// VoiceOver's name and hint for the button.
        static let spoken = String(localized: "Copy connection report")
        static let hint = String(localized: "For a bug report. It has no names or addresses in it.")
    }
}

/// Dials of a saved Mac at home that came to nothing, one after another, for that Mac's log (issue #572: the iPhone said
/// "didn’t answer", the Mac's log that handshakes timed out, and nothing said what the iPhone had seen of them). At home a
/// dial goes to a Bonjour name, and its failure leaves no trace a person can send. So the last one is kept, in memory
/// alone, and the next session with the same Mac, at home or away, says it once in a line of the Mac's log
/// (ClientStats.note): how many, over what, and how far the last one got (TLSHello.Reach). No address and no name.
///
/// Pure, as DialReport; checked in Tests/checks/dial-report.
struct HomeDials: Equatable {
    struct Dial: Equatable {
        var way: DialReport.Way?
        /// Nil when no connection was made: the name not found, or nobody there.
        var reach: TLSHello.Reach?
        /// TLS was up here, and no window list came.
        var ready = false
        /// What Network.framework said; nil for one given up on in silence.
        var end: RemoteDialPolicy.End?
        var seconds: Double
        /// When it ended, on the clock `line` is asked with.
        var at: Double
    }

    private(set) var macID: String?
    private(set) var count = 0
    private(set) var last: Dial?

    /// Whether a dial that came to nothing is kept: one that got a connection, whoever dialed, or one a person asked for.
    /// The automatic reconnect's to a Mac that sleeps or is gone make no connection, all night, and say nothing.
    static func keeps(_ dial: Dial, tapped: Bool) -> Bool { tapped || dial.ready || dial.reach != nil }

    /// One more came to nothing. Another Mac's start the count again.
    mutating func failed(_ dial: Dial, macID: String) {
        if macID != self.macID { self = HomeDials(); self.macID = macID }
        count += 1
        last = dial
    }

    /// The line for `macID`'s log as a session with it starts, once: the count is over then. Nil with nothing to say, and
    /// for another Mac, whose session leaves the count as it is.
    mutating func line(macID: String?, now: Double) -> String? {
        guard let macID, macID == self.macID, let last else { return nil }
        let n = count
        self = HomeDials()
        let ago = max(0, now - last.at)
        let when = ago < 120 ? "\(Int(ago)) s" : ago < 7200 ? "\(Int(ago / 60)) min" : "\(Int(ago / 3600)) h"
        let over = last.way.flatMap(Self.over).map { " \($0)" } ?? ""
        return "\(n) dial\(n == 1 ? "" : "s") at home came to nothing before this. The last, \(when) ago\(over): \(Self.got(last))"
            + (last.end.map { "; \(DialReport.words($0))" } ?? "") + "; \(String(format: "%.1f", max(0, last.seconds))) s."
    }

    /// "over Wi‑Fi (en0)"; nil while iOS had said nothing of it.
    static func over(_ way: DialReport.Way) -> String? {
        if let closed = way.closed { return "with no way (\(closed.rawValue))" }
        let kind = way.tunnel ? "through a VPN" : way.wired ? "over a wired network" : way.wifi ? "over Wi\u{2011}Fi" : way.cellular ? "over cellular" : nil
        guard let kind else { return way.names.isEmpty ? nil : "over \(way.names.prefix(2).joined(separator: ", "))" }
        return kind + (way.names.isEmpty ? "" : " (\(way.names.prefix(2).joined(separator: ", ")))")
    }

    /// How far it got, in this device's words.
    static func got(_ d: Dial) -> String {
        if d.ready { return "TLS up, no window list" }
        guard let r = d.reach else { return "no connection made" }
        switch (r.heard, r.said) {
        case (.whole, _): return "the Mac answered the hello, TLS not finished"
        case (.some, _): return "connected, part of an answer"
        case (.none, .whole): return "connected, hello sent, nothing back"
        case (.none, _): return "connected, no hello sent"
        }
    }
}

/// A failed remote dial's way as the connect screen shows it, under the status line it belongs to: gone with the next one.
struct DialNote: Equatable {
    /// The status line it explains.
    let status: String
    let line: String
    let copied: String
}
