import Foundation
#if canImport(Darwin)
import Darwin
#endif
import StreamProtocol

/// How the device dials a saved Mac from afar (docs/remote-access-plan.md §7.5): the order of its
/// addresses, what ended each attempt, and which failure the status line words when every attempt
/// failed. Pure logic, Foundation only: checked on its own with swiftc, and fed by RemoteConnector.
enum RemoteDialPolicy {
    /// Attempts start this far apart, or at once when the one before fails.
    static let stagger = 1.0
    /// The whole dial gives up after this.
    static let wholeDial = 20.0
    /// The winner (pinned, `.ready`) must deliver a window list within this, or the dial failed as
    /// "didn't answer": with TLS 1.3 the device is ready before the Mac has judged its certificate.
    static let firstListDeadline = 10.0
    /// A pairing's connection must be ready within this, or the next of the code's addresses is tried: TCP's own limit
    /// (RemoteTLS.dialTimeout) and two seconds for the handshake, as pairing at home waits (HomeDialer).
    static let pairingAttempt = 12.0
    /// A pairing connection's kind 20 must follow its kind 19 within this.
    static let pairingReplyDeadline = 15.0

    /// Whether a code the scanner read starts a pairing (StreamClient.scanned). The scanner reports
    /// a code each time it finds it (a scanner shown again finds the one still in view) and each
    /// time the person taps its highlight. Never while a pairing runs or has just succeeded
    /// (`busy`): a second dial, once the first's kind 19 had spent the code, left the Mac listing
    /// a device that saved nothing. After a failure the same code (`secret` is the last one
    /// scanned) starts again only from a tap: found again by itself, it failed again and again
    /// until the Mac's door kept this device out for five minutes. Another code starts at once.
    static func scanStartsPairing(busy: Bool, failed: Bool, secret: Data, lastScanned: Data?, tapped: Bool) -> Bool {
        if busy { return false }
        return !(failed && !tapped && secret == lastScanned)
    }

    /// One address to dial.
    struct Candidate: Hashable {
        /// A name, an IPv4 address or an IPv6 address without brackets.
        var host: String
        var port: Int
        /// "vpn", "lan" or "internet" (MacAddress's kinds).
        var kind: String
        /// "Tailscale", "Wi‑Fi"…; "" for an address with no service name (typed, or from a link).
        var via: String
        /// An address the Mac no longer lists (SavedMac.rememberedAddresses): dialed after its own
        /// list (`order`), where only the Mac's own answers and silence count (`classify`) and no other
        /// saved Mac's key is taken (`successors`).
        var remembered = false
        /// An address typed on this device (SavedMac.typedAddresses, Add an Address…): dialed after
        /// the Mac's own list (`order`), and talked about as `remembered` is (`classify`,
        /// `successors`): it names a machine that may be another's now, not the Mac's own word.
        var typed = false

        /// "host|port", how `SavedMac.lastWorked` names the address that won.
        var key: String { "\(host)|\(port)" }
        var isName: Bool { IPv4.parse(host) == nil && !host.contains(":") }
        var isIPv6: Bool { host.contains(":") }
        /// "100.101.102.103", or "[fd7a::1]:7460" with a port other than the usual one: as the
        /// copy shows it.
        var display: String {
            port == 7455 ? host : "\(isIPv6 ? "[\(host)]" : host):\(port)"
        }
    }

    /// The dial order: first `addresses`, the Mac's own list; then `typed`, the addresses typed on
    /// this device (SavedMac.typedAddresses); then `remembered`, the VPN addresses an earlier list
    /// of the Mac's had (SavedMacs.remembered). The typed and remembered groups never go before the
    /// Mac's own list, and each is marked so (`Candidate.typed`, `Candidate.remembered`). Each group
    /// in this order: VPN names, VPN IPv4, VPN IPv6; LAN addresses in a subnet this device shares
    /// (it is at home, and Bonjour failed); internet names, then internet addresses; the other LAN
    /// addresses (reached through a VPN into the home network). Duplicates (same host and port) are
    /// dialed once, in the first group that has them. The address that last worked goes first
    /// whatever group it is from (Noah, 2026-11-29: a port-forward typed at pairing served last
    /// time must not wait behind the Mac's own list), its group's rules still applying there
    /// (`classify`, `successors`). `localIPv4` is this device's own IPv4 networks (address and
    /// prefix length).
    ///
    /// A loopback address goes before all of a group's: only a test host lists one (127.0.0.1, "This
    /// Mac", first in its list so the simulator on the same Mac reaches it that way), and it either
    /// is this very machine or nothing answers at once.
    static func order(_ addresses: [MacAddress], typed: [MacAddress] = [], remembered: [MacAddress] = [],
                      remotePort: Int, lastWorked: String?,
                      localIPv4: [(address: [UInt8], prefix: Int)]) -> [Candidate] {
        let later = group(typed, remotePort: remotePort, localIPv4: localIPv4).map { c -> Candidate in
            var c = c
            c.typed = true
            return c
        } + group(remembered, remotePort: remotePort, localIPv4: localIPv4).map { c -> Candidate in
            var c = c
            c.remembered = true
            return c
        }
        var seen = Set<String>()
        var ordered = (group(addresses, remotePort: remotePort, localIPv4: localIPv4) + later)
            .filter { seen.insert($0.key.lowercased()).inserted }
        if let lastWorked, let i = ordered.firstIndex(where: { $0.key == lastWorked }), i > 0 {
            ordered.insert(ordered.remove(at: i), at: 0)
        }
        return ordered
    }

    /// One group of `order`, in its order, duplicates not yet dropped. The address that last worked
    /// is not read here: `order` lifts it, wherever it is.
    private static func group(_ addresses: [MacAddress], remotePort: Int,
                              localIPv4: [(address: [UInt8], prefix: Int)]) -> [Candidate] {
        let all = addresses.map { Candidate(host: $0.host, port: $0.port ?? remotePort, kind: $0.kind, via: $0.via) }
        func vpn(_ c: Candidate) -> Bool { c.kind == MacAddress.vpn || isVPNAddress(c.host) }
        func shared(_ c: Candidate) -> Bool {
            guard let a = IPv4.parse(c.host) else { return false }
            return localIPv4.contains { IPv4.sameNetwork(a, $0.address, prefix: $0.prefix) }
        }
        let vpns = all.filter(vpn)
        let lans = all.filter { !vpn($0) && $0.kind == MacAddress.lan }
        let internet = all.filter { !vpn($0) && $0.kind != MacAddress.lan }
        func loopback(_ c: Candidate) -> Bool { c.host.hasPrefix("127.") || c.host == "::1" }
        var ordered = all.filter(loopback)
        ordered += vpns.filter(\.isName) + vpns.filter { !$0.isName && !$0.isIPv6 } + vpns.filter(\.isIPv6)
        ordered += lans.filter { shared($0) && !loopback($0) }
        ordered += internet.filter(\.isName) + internet.filter { !$0.isName }
        ordered += lans.filter { !shared($0) && !loopback($0) }
        return ordered
    }

    /// Tailscale's shapes: 100.64/10, fd7a:115c:a1e0::/48, a .ts.net name. An address with one of
    /// them is a VPN address whatever kind it was saved with.
    static func isVPNAddress(_ host: String) -> Bool {
        if let a = IPv4.parse(host) { return a[0] == 100 && a[1] & 0xC0 == 64 }
        if host.lowercased().hasPrefix("fd7a:115c:a1e0:") { return true }
        return isTailscaleName(host)
    }

    /// The saved Macs whose key a dial of `old` at `candidate` takes in its place (Noah, 2026-09-28:
    /// Sill for Mac 0.4.0 made the Mac a new key, the device paired it again, and the old record
    /// stayed as a dead "‹Mac›" Remote row beside the working "‹Mac› (2)"). Only when the key that
    /// answers is one of these, and the handshake completes with it (TLS 1.3's CertificateVerify:
    /// the Mac holds that key), is `old` superseded (`SavedMacs.superseding`). Never on the name
    /// alone: all of these must hold.
    /// - Another record, not revoked or marked `newKey`, whose key is readable.
    /// - The same name (a Mac set up again keeps its name; two Macs of one name at home and at the
    ///   office are told apart by the rest).
    /// - Paired after `old` was last reached (`lastConnectedAt ?? pairedAt`): a record reached
    ///   since the other was paired is a Mac in use, not one set up again.
    /// - An address that names one machine wherever this device is: Tailscale's shapes, or an
    ///   internet address or name. A private or `.local` address can be another Mac on another
    ///   network (the home Mac's 192.168.1.10 is the office Mac's at the office), and a pin refused
    ///   there is no wrong Mac either (`classify`). Loopback only with `allowLoopback` (DEBUG: the
    ///   simulator's test hosts on this Mac).
    /// - An address the Mac still lists: never a remembered one (`Candidate.remembered`), which may be
    ///   another machine's by now and proves nothing about who holds which key.
    static func successors(of old: SavedMac, at candidate: Candidate, in list: [SavedMac], allowLoopback: Bool) -> [SavedMac] {
        guard !candidate.remembered, !candidate.typed else { return [] }
        let h = candidate.host.lowercased()
        let loopback = h.hasPrefix("127.") || h == "::1" || h == "localhost"
        let unique = isVPNAddress(h) || (candidate.kind != MacAddress.lan && kind(ofHost: h) == MacAddress.internet)
        guard unique || (loopback && allowLoopback) else { return [] }
        let lastReached = old.lastConnectedAt ?? old.pairedAt
        return list.filter { mac in
            mac.macID != old.macID && mac.revoked != true && mac.newKey != true && mac.fingerprintData != nil
                && mac.name == old.name && mac.pairedAt > lastReached
        }
    }

    static func isTailscaleName(_ host: String) -> Bool {
        let h = host.lowercased()
        return h.hasSuffix(".ts.net") || h.hasSuffix(".ts.net.")
    }

    /// The kind of an address that came without one (typed, or from a pairing link): Tailscale's
    /// shapes are "vpn", private and link-local ranges "lan" (loopback too: "This Mac" in the
    /// tests), anything else "internet".
    static func kind(ofHost host: String) -> String {
        if isVPNAddress(host) { return MacAddress.vpn }
        if let a = IPv4.parse(host) {
            let lan = a[0] == 10 || (a[0] == 172 && a[1] & 0xF0 == 16) || (a[0] == 192 && a[1] == 168)
                || (a[0] == 169 && a[1] == 254) || a[0] == 127
            return lan ? MacAddress.lan : MacAddress.internet
        }
        let h = host.lowercased()
        if h.contains(":") {
            let lan = h.hasPrefix("fc") || h.hasPrefix("fd") || h.hasPrefix("fe8") || h == "::1"
            return lan ? MacAddress.lan : MacAddress.internet
        }
        return h.hasSuffix(".local") || h == "localhost" ? MacAddress.lan : MacAddress.internet
    }

    /// A MacAddress for an address that came without a kind or a name.
    static func address(for parsed: ParsedAddress) -> MacAddress {
        let kind = kind(ofHost: parsed.host)
        let via = isVPNAddress(parsed.host) ? String(localized: "Tailscale") : (parsed.host.hasPrefix("127.") ? String(localized: "This Mac") : "")
        return MacAddress(host: parsed.host, port: parsed.port, kind: kind, via: via)
    }

    // MARK: Failures

    /// What ended one attempt (RemoteConnector reads it off Network.framework).
    enum End: Equatable {
        /// A TLS error before `.ready` (the attempt waited or failed with it).
        case tls(Int32)
        /// The first read after `.ready` failed with this TLS error (the Mac refused our key).
        case tlsAfterReady(Int32)
        case posix(Int32)
        case dns(Int32)
        /// The 10 s connect timeout.
        case timeout
        /// A wrong application protocol, or a message no Sill sends (oversized, not decodable).
        case notSill
        /// Kind 22 before the first window list.
        case goodbye(String)
        /// Ready, but no window list within `firstListDeadline`.
        case noWindowList
    }

    /// Why a dial failed, for the status line (§7.8), most telling first in `priority`.
    enum Failure: String, CaseIterable, Equatable {
        case wrongMac, revoked, remoteOff, busy, refused, vpnOff, nameNotFound, localNetwork, notSill, noAnswer
        /// Nothing was dialed: this device has no address of the Mac's (`failed`; SavedMacs.hasAddress).
        case noAddress
    }

    /// Wrong Mac first (the pin failed: acting on anything else would be wrong), then the Mac's own
    /// answers, then what this device can fix, then silence. A dial with no address has no other failure.
    static let priority: [Failure] = [.wrongMac, .revoked, .remoteOff, .busy, .refused, .vpnOff, .nameNotFound, .localNetwork, .notSill, .noAnswer,
                                      .noAddress]

    static func worst(_ failures: [Failure]) -> Failure? {
        priority.first { failures.contains($0) }
    }

    /// A dial every attempt of which failed (RemoteConnector): its most telling failure, no answer
    /// when none counted, and the address that failure came from (the first attempt that ended so;
    /// with none, the first address dialed), for the status line (RemoteCopy.dialFailure). A dial with
    /// nothing to dial never asked the Mac anything, so it must not say that the Mac didn't answer: a Mac
    /// paired at home while its Remote Access was off has given this device no address (2026-12-21).
    static func failed(_ results: [(Failure, Candidate)], candidates: [Candidate]) -> (failure: Failure, candidate: Candidate?) {
        guard !candidates.isEmpty else { return (.noAddress, nil) }
        let failure = Self.worst(results.map(\.0)) ?? .noAnswer
        return (failure, results.first { $0.0 == failure }?.1 ?? candidates.first)
    }

    static let dnsNoSuchName: Int32 = -65538
    static let dnsNoSuchRecord: Int32 = -65554
    static let dnsPolicyDenied: Int32 = -65570

    /// One attempt's end as a failure; nil for one that does not count (another machine answered
    /// at a LAN address: only a stranger at that number, not a wrong Mac). `usedTunnel`: whether
    /// the attempt's path went through a tunnel interface (nil when unknown).
    ///
    /// At a remembered address (`Candidate.remembered`), which the Mac no longer lists and may be
    /// another machine's by now, an answer that is not the Mac's own counts for nothing either:
    /// another key (the pin refused), a TLS that is not Sill's, a name that no longer resolves (the
    /// addresses beside it still say whether a VPN is off). The Mac's own answers (our key refused
    /// after the pin, a goodbye; a refusal by its door, as at any address) and silence (no answer,
    /// this device's VPN off) count as anywhere, so the words still say a VPN may be off (#309).
    static func classify(_ end: End, candidate: Candidate, usedTunnel: Bool?) -> Failure? {
        let vpnAddress = candidate.kind == MacAddress.vpn || isVPNAddress(candidate.host)
        if candidate.remembered || candidate.typed {
            switch end {
            case .tls(-9825), .tls(-9829), .tls(-9816), .tls(-9806): break
            case .tls, .dns: return nil
            default: break
            }
        }
        switch end {
        case .tls(-9808):
            return candidate.kind == MacAddress.lan && !isVPNAddress(candidate.host) ? nil : .wrongMac
        case .tls(-9825), .tls(-9829), .tlsAfterReady(-9825), .tlsAfterReady(-9829), .goodbye(Goodbye.removed):
            return .revoked
        case .goodbye(Goodbye.remoteOff): return .remoteOff
        case .goodbye(Goodbye.busy): return .busy
        case .goodbye(Goodbye.internetOff): return .refused
        case .goodbye: return .refused
        // The Mac closed it before or during TLS: over its limits, a source it holds off, or an
        // origin its internet switch refuses.
        case .tls(-9816), .tls(-9806), .posix(ECONNREFUSED), .posix(ECONNRESET), .posix(ECONNABORTED), .posix(EPIPE):
            return .refused
        case .dns(dnsNoSuchName), .dns(dnsNoSuchRecord):
            return isTailscaleName(candidate.host) ? .vpnOff : .nameNotFound
        case .dns(dnsPolicyDenied):
            return candidate.kind == MacAddress.lan ? .localNetwork : .noAnswer
        case .dns:
            return .nameNotFound
        case .tls, .tlsAfterReady, .notSill:
            return .notSill
        case .timeout, .noWindowList, .posix(ETIMEDOUT), .posix(ENETUNREACH), .posix(EHOSTUNREACH),
             .posix(ENETDOWN), .posix(EHOSTDOWN), .posix(EADDRNOTAVAIL):
            return vpnAddress && usedTunnel == false ? .vpnOff : .noAnswer
        case .posix:
            return .noAnswer
        }
    }

    // MARK: IPv4 helpers

    enum IPv4 {
        /// Four decimal octets, nothing else.
        static func parse(_ s: String) -> [UInt8]? {
            let parts = s.split(separator: ".", omittingEmptySubsequences: false)
            guard parts.count == 4 else { return nil }
            var out: [UInt8] = []
            for p in parts {
                guard !p.isEmpty, p.count <= 3, p.allSatisfy({ $0.isASCII && $0.isNumber }), let v = UInt8(p) else { return nil }
                out.append(v)
            }
            return out
        }

        static func sameNetwork(_ a: [UInt8], _ b: [UInt8], prefix: Int) -> Bool {
            guard a.count == 4, b.count == 4, (1...32).contains(prefix) else { return false }
            var bits = prefix
            for i in 0..<4 {
                let n = min(8, max(0, bits))
                let mask: UInt8 = n == 0 ? 0 : UInt8(truncatingIfNeeded: 0xFF << (8 - n))
                if a[i] & mask != b[i] & mask { return false }
                bits -= 8
            }
            return true
        }
    }
}

/// The status line's words for a remote dial that failed and for a goodbye (§7.8).
enum RemoteCopy {
    /// `onlyIPv6`: the dial had no way in from the internet but IPv6 addresses (`onlyIPv6(_:)`).
    static func dialFailure(_ failure: RemoteDialPolicy.Failure, mac: String, candidate: RemoteDialPolicy.Candidate?,
                            vpnName: String?, device: String, onlyIPv6: Bool = false) -> String {
        let at = candidate?.display ?? String(localized: "its address")
        switch failure {
        case .wrongMac:
            return String(localized: "This isn’t the \(mac) this \(device) paired with. If Sill was set up again on it, forget it here and pair again.")
        case .revoked:
            return String(localized: "\(mac) no longer accepts this \(device). Pair it again from Sill’s Settings on the Mac.")
        case .remoteOff:
            return String(localized: "\(mac) turned off Remote Access.")
        case .busy:
            return String(localized: "\(mac) is already serving 8 devices.")
        case .refused:
            return String(localized: "\(mac) answered, but Sill isn’t accepting remote connections there. Check that Sill is open and Remote Access is on. If you changed its port, connect at home once.")
        case .vpnOff:
            // Either end's VPN may be the one off (#309): a lookup or a dial that fails tells the device no more.
            let name = candidate.flatMap { vpnLabel($0) } ?? String(localized: "Your VPN")
            return String(localized: "\(name) looks off on this \(device) or on \(mac). Turn it on for both, then tap \(mac).")
        case .nameNotFound:
            let host = candidate?.host ?? String(localized: "its name")
            return RemoteDialPolicy.isTailscaleName(host) ? String(localized: "This \(device) can’t look up \(host). Is Tailscale on, here and on \(mac)?")
                                                        : String(localized: "This \(device) can’t look up \(host).")
        case .localNetwork:
            return String(localized: "To reach \(at), allow Local Network for Sill in Settings.")
        case .notSill:
            return String(localized: "Something answered at \(at), but it isn’t Sill. Your home’s internet address may have changed.")
        case .noAnswer:
            if let c = candidate, c.kind == MacAddress.internet, !c.isName {
                // The Mac's own IPv6 address and nothing else: its router did not say its internet address and nobody
                // typed one (issue #511). Most routers let nothing in from outside to such an address, and a port
                // forward opens the router's other one, which this device was never given. Or the router did say, and
                // the Mac gives no device that address: a provider's that many homes share, which no forward opens
                // (HostStatus.Router.carrierNAT), or another router's. This device is not told which.
                if c.isIPv6, onlyIPv6 {
                    return String(localized: "\(mac) didn’t answer at \(at). Most routers let nothing in to an address like this. In Sill’s Settings on the Mac, enter your home’s internet address as the address name, then connect at home once. If your provider shares that address among homes, use a VPN instead.")
                }
                return String(localized: "\(mac) didn’t answer at \(at). If your home’s internet address changed, connect at home once to update it, or add an address name on the Mac.")
            }
            return vpnName.map { String(localized: "\(mac) didn’t answer. It may be asleep, or \($0) may be off on the Mac.") } ?? String(localized: "\(mac) didn’t answer. It may be asleep.")
        case .noAddress:
            // The Mac tells a device its addresses while Remote Access is on, over any connection at home (kind 18).
            return String(localized: "This \(device) has no address for \(mac) away from home. Turn on Remote Access in Sill’s Settings on the Mac, then connect once at home.")
        }
    }

    /// Whether the only ways in from the internet among `addresses` (every address the dial had: the Mac's list and the
    /// typed ones) are IPv6 addresses: no name and no IPv4 address, which is what a Mac tells whose Address name is
    /// empty and whose router did not say its internet address (issue #511), or said one that many homes share or that is
    /// another router's. False with no internet address at all. A VPN's and a
    /// home network's addresses are no way in from the internet, whatever kind they were saved with.
    static func onlyIPv6(_ addresses: [MacAddress]) -> Bool {
        let internet = addresses.filter { $0.kind == MacAddress.internet && !RemoteDialPolicy.isVPNAddress($0.host) }
        return !internet.isEmpty && internet.allSatisfy { $0.host.contains(":") }
    }

    /// The VPN that a dial's "didn't answer" names on the Mac ("…or Tailscale may be off on the
    /// Mac"): the first of `addresses` with a VPN service name. The dial passes every address it had:
    /// the Mac's list, the typed ones and the remembered ones (SavedMacs.remembered), so a VPN that
    /// was off on the Mac while this device connected at home is still named.
    static func vpnName(_ addresses: [MacAddress]) -> String? {
        addresses.lazy.compactMap { vpnLabel(RemoteDialPolicy.Candidate(host: $0.host, port: $0.port ?? 7455, kind: $0.kind, via: $0.via)) }.first
    }

    /// A VPN address's service name when it carries one ("Tailscale", "Home WireGuard").
    static func vpnLabel(_ c: RemoteDialPolicy.Candidate) -> String? {
        guard c.kind == MacAddress.vpn || RemoteDialPolicy.isVPNAddress(c.host) else { return nil }
        if !c.via.isEmpty, !c.via.hasPrefix("VPN ("), !["Router", "Address name", "IPv6", "This Mac"].contains(c.via) { return c.via }
        return RemoteDialPolicy.isVPNAddress(c.host) ? "Tailscale" : nil
    }
}
