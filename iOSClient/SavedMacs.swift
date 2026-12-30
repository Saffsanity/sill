import Foundation
import StreamProtocol

/// A Mac this device paired with (docs/remote-access-plan.md §7.2): what it needs to recognise the
/// Mac on a network (the recognition key resolves its Bonjour TXT tag) and to reach it from afar
/// (its pin, port and addresses). Saved only after a pairing whose proof_M checked; refreshed only
/// by a kind 18 that verifies against the pin. Keyed by Mac ID, never by name: two Macs can share
/// a name, and a stranger's Mac can take one.
struct SavedMac: Codable, Hashable, Identifiable {
    /// 16 Crockford characters; always `MacID.make(fingerprint)`.
    var macID: String
    /// base64url SHA-256 of the Mac's SPKI: the pin.
    var fingerprint: String
    /// From kind 20, then from each verified kind 18.
    var name: String
    /// base64url, 32 bytes, from kind 20: resolves the TXT tag.
    var recognitionKey: String
    /// From the link or the typed address, then kind 18.
    var remotePort: Int
    /// The Mac's own list (the link's, then kind 18's), in its dial order.
    var addresses: [MacAddress]
    /// Addresses typed on this device: kept when kind 18 refreshes the Mac's own.
    var typedAddresses: [MacAddress]?
    /// The newest kind 18 taken (seconds since 1970); an older or equal one is ignored.
    var infoIssuedAt: Double
    /// The service name of the last network or Direct connection to it (a host without the tag).
    var bonjourName: String?
    /// "host|port" of the address that last won a remote dial: dialed first next time.
    var lastWorked: String?
    var pairedAt: Date
    /// "qr" or "code".
    var method: String
    /// When this device last had a session with it, at home or away (before 2026-12-25: away only).
    var lastConnectedAt: Date?
    /// "Tailscale", "your VPN", "the internet" or "by address".
    var lastRoute: String?
    /// This device has seen the Mac's home door speak TLS: a TXT record with `p`, or a TLS session
    /// at home (docs/home-pairing-plan.md §7.3). Its rows are then dialed only over TLS, in DEBUG
    /// too, and a row of it without `p` reads "Update Sill" (no downgrade: its own Sill never goes
    /// back to plain, and someone may be replaying its tag). Kept by a new pairing with the same
    /// Mac (`SavedMacs.adding`). Optional, so a record from before it decodes.
    var homeTLS: Bool?
    /// The Mac removed this device (goodbye `removed`), or refused its key on a pinned home dial
    /// (-9825, -9829): no automatic reconnect, its row reads "Not paired" ("Wired" on the cable),
    /// and a tap asks, pinned to this record's key. Cleared by the next pairing, whose record
    /// replaces this one. Optional, so a record from before it decodes.
    var revoked: Bool?
    /// Another key answered as this Mac on a pinned home dial (-9808) and no other row of it was
    /// left (DiscoveryPolicy.afterPinRefused): the Mac was set up again (Noah, 2026-09-27: Sill for
    /// Mac 0.4.0 made a new key). No automatic reconnect, its rows read "Not paired", and a tap
    /// asks with any key, the Mac proving itself with its code; the pairing that follows replaces
    /// this record (`replacingNewKey`). Optional, so a record from before it decodes.
    var newKey: Bool?
    /// When the Mac last listed `addresses`, by this device's clock (seconds since 1970): set by each
    /// kind 18 that replaces them (`SavedMacs.refreshed`), and what a VPN address of them carries into
    /// `rememberedAddresses` once a later list lacks it. Nil on a record from before 2026-11-11 and on
    /// one no kind 18 has replaced the addresses of yet (`SavedMacs.listedAt` reads its kind 18's time
    /// or its pairing's). Optional, so a record from before it decodes, and an older build reads a
    /// record with it (the key is ignored, and dropped if that build writes the list again).
    var addressesListedAt: Double?
    /// The VPN addresses an earlier list of the Mac's had and its latest one lacks (its VPN was off
    /// while this device connected at home), each with when the Mac last listed it, newest first:
    /// dialed after `addresses` and the typed ones (RemoteDialPolicy.order), for `SavedMacs.rememberFor`
    /// after the Mac last listed them, at most `SavedMacs.rememberCap`. A list that has one again takes
    /// it back into `addresses`. Never trusted for being remembered: the dial is pinned to this record's
    /// key, and goes with the record (Forget, a pairing with another key in its place). Optional.
    var rememberedAddresses: [RememberedAddress]?
    /// What kind of Mac it is, in MacKind's words, from its verified kind 18: the shape drawn for it (MacIcon). Nil until
    /// it has said so, and from a Mac with an older Sill, which never does. Optional, so a record from before it decodes.
    var kind: String?
    /// The pin of the Mac's post-quantum key (docs/post-quantum-plan.md, step 3; QuantumIdentity): base64url of the SHA-256 of
    /// its ML-DSA-65 public key, from its first good proof on a session of this record's P-256 key. From then on a wrong proof
    /// ends the session. A new pairing's record has none, so a Mac whose key was made again pairs again. Optional, so a record
    /// from before it decodes; an older build drops it.
    var quantumPin: String?
    /// This Mac answered what the first-time setup picked for it (SetupCarry): taken, or kept its own choice. It is asked once; a new
    /// pairing with the same Mac keeps it (`SavedMacs.adding`). Optional, so a record from before it decodes.
    var setupSettled: Bool?

    var id: String { macID }
    var fingerprintData: Data? { Base64URL.decode(fingerprint).flatMap { $0.count == 32 ? $0 : nil } }
    var recognitionKeyData: Data? { Base64URL.decode(recognitionKey).flatMap { $0.count == 32 ? $0 : nil } }
    /// The Mac's addresses and the typed ones: the first group a dial tries (the remembered ones,
    /// SavedMacs.remembered, come after it).
    var allAddresses: [MacAddress] { addresses + (typedAddresses ?? []) }
}

/// A VPN address the Mac listed once and no longer lists (SavedMac.rememberedAddresses), with when it
/// last listed it, by this device's clock (seconds since 1970).
struct RememberedAddress: Codable, Hashable {
    var address: MacAddress
    var listedAt: Double
}

/// The saved Macs' rules, pure (checked on their own with swiftc): storage, merging, refresh,
/// the cap, what is never saved, the VPN addresses a later list lacks, names for display, and
/// recognising a TXT tag.
enum SavedMacs {
    /// UserDefaults key, JSON text. `-Sill.savedMacs '<JSON>'` seeds a run (the argument domain is
    /// never written); `'[]'` empties it.
    static let defaultsKey = "Sill.savedMacs"
    static let cap = 16
    /// How long a VPN address the Mac no longer lists is still dialed, from when the Mac last listed
    /// it: 90 days, a season. A VPN keeps a machine's addresses while the machine stays in it
    /// (Tailscale keeps a machine's IP addresses and its name), so an address remembered from a VPN
    /// that was off on the Mac for a while is still the Mac's; one from a VPN the Mac has left, or a
    /// name it no longer has, stops being dialed within a season. Dialed after the Mac's own list,
    /// one that no longer answers holds back nothing of that list, and costs a failing dial at most
    /// one stagger (a second) before any address after it.
    static let rememberFor: Double = 90 * 24 * 3600
    /// At most this many remembered addresses per Mac, those the Mac listed last first: Tailscale
    /// lists three (its name, an IPv4 and an IPv6 address), so four keep one VPN's set and one more.
    static let rememberCap = 4
    /// At most this many typed addresses per Mac (`addingTyped`): a VPN's address and a forwarded
    /// one or two, while a list that can only grow would slow every dial.
    static let typedCap = 8

    /// What laying a typed address on a saved Mac's record found (`addingTyped`).
    enum TypedAdd: Equatable {
        /// The list with the address as the record's last typed one.
        case added([SavedMac])
        /// The destination (host at its effective port) is dialed already: one of the Mac's own
        /// list, another typed one, or a remembered address still within `rememberFor`.
        case alreadyDialed
        /// The record already has `typedCap` typed addresses.
        case full
        /// Link-local, zone-scoped or (in Release) loopback (`keepable`): never saved.
        case notKeepable
        /// No record with that Mac ID (Forgotten while the card was up).
        case missing
    }

    /// A typed address laid on `macID`'s record without a pairing (Add an Address… on its row):
    /// appended to its `typedAddresses`, dialed after the Mac's own list (`allAddresses`) for as
    /// long as the record lives (Forget, a pairing with another key in its place). Nothing is
    /// trusted for being typed: every dial stays pinned to the record's key, so a wrong address or
    /// another machine there only fails to connect. One destination (host at
    /// `address.port ?? remotePort`) once, in the record's own words for the check a refresh makes
    /// of it; a record that already dials it is not given a second copy.
    static func addingTyped(_ address: MacAddress, to macID: String, in list: [SavedMac],
                            allowLoopback: Bool, now: Double) -> TypedAdd {
        guard let i = list.firstIndex(where: { $0.macID == macID }) else { return .missing }
        guard keepable(address.host, allowLoopback: allowLoopback) else { return .notKeepable }
        let mac = list[i]
        func destination(_ a: MacAddress) -> String { "\(a.host.lowercased())|\(a.port ?? mac.remotePort)" }
        let dialable = Set(mac.allAddresses.map(destination) + remembered(mac, now: now).map(destination))
        if dialable.contains(destination(address)) { return .alreadyDialed }
        var typed = mac.typedAddresses ?? []
        guard typed.count < typedCap else { return .full }
        typed.append(address)
        var next = mac
        next.typedAddresses = typed
        var out = list
        out[i] = next
        return .added(out)
    }

    static func decode(_ text: String?) -> [SavedMac] {
        guard let text, let data = text.data(using: .utf8) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        guard let list = try? decoder.decode([SavedMac].self, from: data) else { return [] }
        // A record whose Mac ID is not its key's is damaged or forged: it would pin one Mac and
        // name another.
        return list.filter { mac in mac.fingerprintData.map { MacID.make(fingerprint: $0) == mac.macID } ?? false }
    }

    static func encode(_ list: [SavedMac]) -> String {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(list)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
    }

    /// Link-local and zone-scoped addresses only work on the network they came from, and loopback
    /// only on the Mac itself; none is ever saved (loopback stays in DEBUG builds, for the
    /// simulator's tests against a host on the same Mac).
    static func keepable(_ host: String, allowLoopback: Bool) -> Bool {
        // Classify the parsed host, not a prefix shared by DNS names ("fearless.ts.net").
        // The parser also normalizes expanded and IPv4-mapped IPv6 before these checks.
        guard case .success(let address) = AddressParser.parse(host), address.port == nil else { return false }
        let h = address.host.lowercased()
        switch address.kind {
        case .ipv4:
            if h.hasPrefix("169.254.") { return false }
            if h.hasPrefix("127.") { return allowLoopback }
        case .ipv6:
            if ["fe8", "fe9", "fea", "feb"].contains(where: { h.hasPrefix($0) }) { return false }
            if h == "::1" { return allowLoopback }
        case .name:
            if h == "localhost" || h == "localhost." { return allowLoopback }
        }
        return true
    }

    static func filtered(_ addresses: [MacAddress], allowLoopback: Bool) -> [MacAddress] {
        addresses.filter { keepable($0.host, allowLoopback: allowLoopback) }
    }

    /// After a pairing: replaces the record with the same Mac ID, then keeps at most `cap`,
    /// dropping the one used longest ago (`lastConnectedAt ?? pairedAt`). The record it replaces
    /// is the same Mac (the Mac ID is its key's), so what this device has seen of its home door
    /// stays (`homeTLS`): a pairing from away after a removal must not let a plain row of that Mac
    /// be dialed again. So do the VPN addresses the old record had that the new one's list lacks
    /// (`remembering`, as a kind 18 lacking them would leave them: a pairing made while the Mac's VPN
    /// is off), aged against the new pairing's time, and what kind of Mac it is, until its next kind 18 says it again. That it
    /// answered the first-time setup stays too, and so do the addresses typed on this device for that Mac
    /// (`keepingTyped`). `revoked` goes with the old record.
    static func adding(_ mac: SavedMac, to list: [SavedMac]) -> [SavedMac] {
        var mac = mac
        if list.contains(where: { $0.macID == mac.macID && $0.homeTLS == true }) { mac.homeTLS = true }
        if list.contains(where: { $0.macID == mac.macID && $0.setupSettled == true }) { mac.setupSettled = true }
        if let old = list.first(where: { $0.macID == mac.macID }) {
            mac.kind = mac.kind ?? old.kind
            mac.typedAddresses = keepingTyped(from: old, in: mac)
            let at = mac.pairedAt.timeIntervalSince1970
            let kept = remembering(outgoing: old.addresses, outgoingAt: listedAt(old),
                                   kept: (old.rememberedAddresses ?? []) + (mac.rememberedAddresses ?? []),
                                   current: mac.addresses, remotePort: mac.remotePort, now: at)
            mac.rememberedAddresses = kept.isEmpty ? nil : kept
        }
        var next = list.filter { $0.macID != mac.macID }
        next.append(mac)
        while next.count > cap {
            guard let oldest = next.indices.min(by: { (next[$0].lastConnectedAt ?? next[$0].pairedAt) < (next[$1].lastConnectedAt ?? next[$1].pairedAt) })
            else { break }
            next.remove(at: oldest)
        }
        return next
    }

    /// The typed addresses of `mac`, a new pairing's record, once it takes the place of `old`, the same Mac's (one key):
    /// those of `old`, which last as long as the Mac stays saved (`addingTyped`), then the one this pairing was typed with.
    /// Until 2026-12-30 the old ones went: a Mac paired again could no longer be reached at the one address that worked from
    /// away, and nothing said so. An address without a port stays without one and is dialed at the Mac's port, as after a kind
    /// 18 that changes the port (`refreshed`). One destination once: of two typed alike the new pairing's stays. One the Mac's
    /// own list names too is kept all the same, since that list may lose it (the dial goes there once, RemoteDialPolicy.order).
    /// At most `typedCap`: beyond it the one typed first goes, never the one just used. Nil when neither has any.
    static func keepingTyped(from old: SavedMac, in mac: SavedMac) -> [MacAddress]? {
        func destination(_ a: MacAddress, _ m: SavedMac) -> String { "\(a.host.lowercased())|\(a.port ?? m.remotePort)" }
        let new = mac.typedAddresses ?? []
        let have = Set(new.map { destination($0, mac) })
        let all = (old.typedAddresses ?? []).filter { !have.contains(destination($0, old)) } + new
        return all.isEmpty ? nil : Array(all.suffix(typedCap))
    }

    /// A verified kind 18 laid over `mac` at `now` (this device's clock, seconds since 1970): nil
    /// unless the signing key is the pin, the Mac ID is the saved one and it is newer than the last
    /// taken. Refreshes the name, the port and the Mac's addresses; typed addresses and the one that
    /// last worked stay. An empty list, or one from a Mac with Remote Access off, leaves the saved
    /// addresses alone: the Mac sends none while off (and none before its first look at its
    /// networks), and a device that took that at home had nothing to dial once away, after Remote
    /// Access came back on. A list that replaces them keeps the VPN addresses the old one had and it
    /// lacks (`remembering`): Noah's iPad, 2026-11-11, connected at home while Tailscale was off on the
    /// Mac for ten minutes, took a list of the Mac's Wi‑Fi address alone, and away from home had
    /// nothing it could reach, Tailscale on again or not.
    static func refreshed(_ mac: SavedMac, info: MacInfo, fingerprint: Data, allowLoopback: Bool, now: Double) -> SavedMac? {
        guard mac.fingerprintData == fingerprint, info.macID == mac.macID, info.issuedAt > mac.infoIssuedAt else { return nil }
        var next = mac
        let clean = SafeText.label(info.name)
        if !clean.isEmpty { next.name = clean }
        // A Mac that says nothing of its kind (an older Sill on it again) is still the Mac it was.
        if let kind = MacKind.clean(info.kind) { next.kind = kind }
        if (1...65535).contains(info.remotePort) { next.remotePort = info.remotePort }
        let addresses = filtered(info.addresses, allowLoopback: allowLoopback)
        let replace = info.remoteAccess && !addresses.isEmpty
        // A list kept as it is still ages what is remembered (nothing outgoing).
        let kept = remembering(outgoing: replace ? mac.addresses : [], outgoingAt: listedAt(mac),
                               kept: mac.rememberedAddresses, current: replace ? addresses : mac.addresses,
                               remotePort: next.remotePort, now: now)
        next.rememberedAddresses = kept.isEmpty ? nil : kept
        if replace {
            next.addresses = addresses
            next.addressesListedAt = now
        }
        next.infoIssuedAt = info.issuedAt
        return next
    }

    /// When the Mac last listed `mac.addresses`: the time the kind 18 that set them was taken, by this
    /// device's clock (`addressesListedAt`); for a record whose addresses no kind 18 has replaced yet
    /// (one from before 2026-11-11, or one just paired, whose addresses came with its link), the later
    /// of its newest kind 18's time (the Mac's clock) and its pairing's. `remembering` reads a time
    /// after its `now` as `now`.
    static func listedAt(_ mac: SavedMac) -> Double {
        mac.addressesListedAt ?? max(mac.infoIssuedAt, mac.pairedAt.timeIntervalSince1970)
    }

    /// The remembered addresses once the Mac's list `current` replaces `outgoing`, which it last listed
    /// at `outgoingAt`, over those remembered before (`kept`): the VPN addresses (kind "vpn", the Mac's
    /// own word: Tailscale's name and addresses, another VPN's address; never a LAN, router or
    /// internet address, which a list replacing them is right to drop) of `outgoing` and `kept` that
    /// `current` lacks. One destination (host and effective port) once, with its newest time; none
    /// last listed more than `rememberFor` before `now` (a time after `now` read as `now`); the newest
    /// first, ties in the order given (`outgoing` in the Mac's order, then `kept`); at most
    /// `rememberCap`.
    static func remembering(outgoing: [MacAddress], outgoingAt: Double, kept: [RememberedAddress]?, current: [MacAddress],
                            remotePort: Int, now: Double) -> [RememberedAddress] {
        func destination(_ a: MacAddress) -> String { "\(a.host.lowercased())|\(a.port ?? remotePort)" }
        let listed = Set(current.map(destination))
        let offered = outgoing.map { RememberedAddress(address: $0, listedAt: outgoingAt) } + (kept ?? [])
        var newest: [String: RememberedAddress] = [:]
        var order: [String] = []
        for item in offered where item.address.kind == MacAddress.vpn {
            let key = destination(item.address)
            let at = min(item.listedAt, now)
            guard !listed.contains(key), now - at <= rememberFor else { continue }
            if let have = newest[key] {
                if at > have.listedAt { newest[key] = RememberedAddress(address: item.address, listedAt: at) }
            } else {
                newest[key] = RememberedAddress(address: item.address, listedAt: at)
                order.append(key)
            }
        }
        // Newest first, ties kept in their order (a sort by time and position: Swift's sort is not stable).
        let byTime = order.enumerated().compactMap { i, key in newest[key].map { (i, $0) } }
            .sorted { ($0.1.listedAt, -$0.0) > ($1.1.listedAt, -$1.0) }
        return Array(byTime.map(\.1).prefix(rememberCap))
    }

    /// The remembered addresses a dial of `mac` tries after its own list and the typed ones
    /// (RemoteDialPolicy.order): those the Mac last listed no more than `rememberFor` before `now`
    /// (this device's clock, seconds since 1970).
    static func remembered(_ mac: SavedMac, now: Double) -> [MacAddress] {
        (mac.rememberedAddresses ?? []).filter { now - $0.listedAt <= rememberFor }.map(\.address)
    }

    /// Whether this device has any address of `mac`'s to dial from away: its own list, a typed one, or one still
    /// remembered. None for a Mac paired at home whose Remote Access has been off since: it sends its addresses only
    /// while that is on (`refreshed`). The automatic reconnect then waits for its row and dials nothing, and a tap says
    /// what is missing (RemoteDialPolicy.Failure.noAddress).
    static func hasAddress(_ mac: SavedMac, now: Double) -> Bool {
        !mac.allAddresses.isEmpty || !remembered(mac, now: now).isEmpty
    }

    /// `address` taken out of `macID`'s typed addresses (Remove, on the Add an Address card): the
    /// list without it, by destination (host folded, at `address.port ?? the record's port`), like
    /// `addingTyped` compares them. A record that no longer has one goes as it was; so does a list
    /// no record has. The typed list goes away with its last address, so a record someone cleaned
    /// up reads exactly as one that never had a typed address, to an older build too.
    static func removingTyped(_ address: MacAddress, from macID: String, in list: [SavedMac]) -> [SavedMac] {
        guard let i = list.firstIndex(where: { $0.macID == macID }) else { return list }
        let mac = list[i]
        let key = "\(address.host.lowercased())|\(address.port ?? mac.remotePort)"
        guard let typed = mac.typedAddresses,
              typed.contains(where: { "\($0.host.lowercased())|\($0.port ?? mac.remotePort)" == key }) else { return list }
        var next = mac
        let kept = typed.filter { "\($0.host.lowercased())|\($0.port ?? mac.remotePort)" != key }
        next.typedAddresses = kept.isEmpty ? nil : kept
        var out = list
        out[i] = next
        return out
    }

    /// What each row calls its Mac: the saved name, and "Mac mini (2)" for the second one of that
    /// name by pairing date.
    static func displayNames(_ list: [SavedMac]) -> [String: String] {
        var out: [String: String] = [:]
        var seen: [String: Int] = [:]
        for mac in list.sorted(by: { ($0.pairedAt, $0.macID) < ($1.pairedAt, $1.macID) }) {
            let n = (seen[mac.name] ?? 0) + 1
            seen[mac.name] = n
            out[mac.macID] = n == 1 ? mac.name : "\(mac.name) (\(n))"
        }
        return out
    }

    /// A session with `id` began at `at`: the Mac used last from now on. Nil when it is not saved.
    static func used(_ id: String, at: Date, in list: [SavedMac]) -> [SavedMac]? {
        guard let i = list.firstIndex(where: { $0.macID == id }) else { return nil }
        var next = list
        next[i].lastConnectedAt = at
        return next
    }

    /// `homeTLS` set on the Macs of `ids`: seen with `p`, or a TLS session at home with them ran
    /// (docs/home-pairing-plan.md §7.3). Nil when none changes, so a caller writes only a change.
    static func seenOverTLS(_ ids: Set<String>, in list: [SavedMac]) -> [SavedMac]? {
        guard list.contains(where: { ids.contains($0.macID) && $0.homeTLS != true }) else { return nil }
        return list.map { mac in
            guard ids.contains(mac.macID) else { return mac }
            var next = mac
            next.homeTLS = true
            return next
        }
    }

    /// `revoked` set on `id`: the Mac removed this device (goodbye `removed`), or refused its key on
    /// a pinned home dial (§7.6). Nil when `id` is not saved or is revoked already.
    static func revoking(_ id: String, in list: [SavedMac]) -> [SavedMac]? {
        guard list.contains(where: { $0.macID == id && $0.revoked != true }) else { return nil }
        return list.map { mac in
            guard mac.macID == id else { return mac }
            var next = mac
            next.revoked = true
            return next
        }
    }

    /// `key` (its fingerprint) pinned as the post-quantum key of `id`: only where there is none yet. Nil when nothing changes.
    static func pinningQuantum(_ key: Data, on id: String, in list: [SavedMac]) -> [SavedMac]? {
        guard key.count == 32, let i = list.firstIndex(where: { $0.macID == id }), QuantumIdentity.pin(list[i].quantumPin) == nil else { return nil }
        var next = list
        next[i].quantumPin = Base64URL.encode(key)
        return next
    }

    /// `newKey` set on `id` (SavedMac.newKey). Nil when `id` is not saved or is marked already.
    static func markingNewKey(_ id: String, in list: [SavedMac]) -> [SavedMac]? {
        guard list.contains(where: { $0.macID == id && $0.newKey != true }) else { return nil }
        return list.map { mac in
            guard mac.macID == id else { return mac }
            var next = mac
            next.newKey = true
            return next
        }
    }

    /// After a pairing that the re-pairing of `old` started (a tap on a row of a Mac marked
    /// `newKey`): `old` is gone once the Mac it paired with is saved as `new`, another Mac ID (its
    /// new key), since the person paired that Mac, by its code, in its place. Nothing changes when
    /// `old` is not marked or is `new` itself (the same key answered after all: `adding` replaced
    /// it already). `old`'s remembered addresses go with it: they were another key's.
    static func replacingNewKey(old: String, new: String, in list: [SavedMac]) -> [SavedMac] {
        guard old != new, list.contains(where: { $0.macID == new }),
              list.contains(where: { $0.macID == old && $0.newKey == true }) else { return list }
        return list.filter { $0.macID != old }
    }

    /// After a dial of `old` completed its handshake with `new`'s key at `proof` ("host|port", one of
    /// `old`'s addresses; RemoteDialPolicy.successors said `new` may answer there): `old` is gone,
    /// since the Mac it named now holds `new`'s key. `new` keeps what `old` knew that it lacks: the
    /// typed addresses (at their original effective ports), `homeTLS`, and `proof` as the address
    /// that last worked; never `old`'s remembered addresses, another key's lists (`new` remembers
    /// from its own). Nothing changes when either is not saved or they are the same record.
    static func superseding(old: String, by new: String, proof: String, in list: [SavedMac]) -> [SavedMac] {
        guard old != new, let o = list.first(where: { $0.macID == old }), list.contains(where: { $0.macID == new }) else { return list }
        return list.compactMap { mac in
            if mac.macID == old { return nil }
            guard mac.macID == new else { return mac }
            var next = mac
            var have = Set(next.allAddresses.map { "\($0.host.lowercased())|\($0.port ?? next.remotePort)" })
            let carried = (o.typedAddresses ?? []).compactMap { address -> MacAddress? in
                var address = address
                // A missing port belongs to the old record. Moving it unchanged would dial the
                // new record's port, and could also mistake a different destination for a duplicate.
                if address.port == nil, o.remotePort != next.remotePort { address.port = o.remotePort }
                let key = "\(address.host.lowercased())|\(address.port ?? next.remotePort)"
                return have.insert(key).inserted ? address : nil
            }
            if !carried.isEmpty { next.typedAddresses = (next.typedAddresses ?? []) + carried }
            if o.homeTLS == true { next.homeTLS = true }
            next.lastWorked = proof
            return next
        }
    }

    /// The Remote rows' order: by pairing date, except that the records of one name go together,
    /// newest first, so that while an old record of a Mac set up again is still saved (it goes the
    /// first time it is dialed where `superseding` can prove it), the one that works leads.
    static func remoteOrder(_ list: [SavedMac]) -> [SavedMac] {
        let byDate = list.sorted { ($0.pairedAt, $0.macID) < ($1.pairedAt, $1.macID) }
        var out: [SavedMac] = []
        var done = Set<String>()
        for mac in byDate where done.insert(mac.name).inserted {
            out += byDate.filter { $0.name == mac.name }.reversed()
        }
        return out
    }

    /// DEBUG `-SillForgetHomeTLS 1` (§3.4, §7.9): `homeTLS` cleared on every saved Mac, so a DEBUG
    /// build dials an older Sill.app (another branch's) plainly again.
    static func forgettingHomeTLS(_ list: [SavedMac]) -> [SavedMac] {
        list.map { mac in
            var next = mac
            next.homeTLS = nil
            return next
        }
    }

    /// The saved Mac whose recognition key made `tag`, if any.
    static func recognize(tag: String?, in list: [SavedMac]) -> String? {
        guard let tag, !tag.isEmpty else { return nil }
        return list.first { mac in mac.recognitionKeyData.map { RecognitionTag.matches(tag, recognitionKey: $0) } ?? false }?.macID
    }

    /// The pairing link's addresses and port on a record just paired at the home door (#140): that
    /// record has none until the session's first kind 18, so a person who scanned a code whose link
    /// lists addresses (a window opened from the Mac's menu, with Remote Access on) and left before
    /// it came had a Remote row with nothing to dial, at the default port. The link is the code the
    /// person scanned, pinned to the key that answered, as the remote path's `paired` saves it. A
    /// record a verified kind 18 has refreshed (`infoIssuedAt`) keeps what the Mac said.
    static func applyingLink(_ addresses: [MacAddress], port: Int, to mac: SavedMac, allowLoopback: Bool) -> SavedMac {
        guard mac.infoIssuedAt == 0 else { return mac }
        var next = mac
        let kept = filtered(addresses, allowLoopback: allowLoopback)
        if !kept.isEmpty { next.addresses = kept }
        if (1...65535).contains(port) { next.remotePort = port }
        return next
    }
}

/// The device key's rules (#140), pure (checked by Tests/checks/remote-rules, whose `launch.swift`
/// models a launch, a pairing, a SIGKILL and the next launch with each way the Keychain and
/// UserDefaults can fail): what the Keychain's answer about the key under a tag means at launch
/// for the saved Macs, at a pairing or a TLS dial, and right after a key is made. DeviceIdentity
/// asks the Keychain and carries them out. A saved Mac is only as good as this key: the Mac knows
/// the key it paired, so a record whose key the next launch cannot find is useless, and the
/// launch clears it.
enum DeviceKeyPolicy {
    /// The Keychain's answer to the key query under one tag: a key, errSecItemNotFound, or another
    /// status (-25308 while the device is locked, -34018 when the Keychain refuses for a moment).
    enum Answer: Equatable {
        case found, notFound
        case failed(Int32)
    }

    /// errSecItemNotFound, said when a key made now is not given back and the add said nothing else.
    static let itemNotFound: Int32 = -25300

    /// At launch: the saved Macs are cleared only when every tag this build uses says there is no
    /// key (a restore from another device's backup, where the key, ThisDeviceOnly, did not travel).
    /// Any other answer (the Keychain not readable yet, a DEBUG run whose Secure Enclave tag alone
    /// had none) is no proof, and clearing on it would lose pairings the key still serves.
    static func clearsSavedMacs(_ answers: [Answer]) -> Bool {
        !answers.isEmpty && answers.allSatisfy { $0 == .notFound }
    }

    enum Load: Equatable {
        case use, make
        case fail(Int32)
    }

    /// At a pairing or a TLS dial (`loadOrCreate`), with no key in memory yet: the key found is
    /// used; a key is made only when the Keychain says there is none. Any other answer fails that
    /// pairing or dial with its status: a read that failed for a moment used to put a second key
    /// under the tag, and a later read takes either one while the Mac knows only one.
    static func load(_ answer: Answer) -> Load {
        switch answer {
        case .found: return .use
        case .notFound: return .make
        case .failed(let status): return .fail(status)
        }
    }

    enum Made: Equatable {
        case use, add
        case fail(Int32)
    }

    /// Right after a key is made: used once the Keychain gives back this very key under the tag
    /// (`readBack`), as the next launch looks for it; not given back, added once by itself
    /// (`added`, nil before that add, its status after); still not given back, the pairing fails
    /// with the Keychain's status. A key the next launch cannot find would serve this launch alone:
    /// at the next launch the saved Mac goes (`clearsSavedMacs`), the person scans the code again, a
    /// new key is made, and the Mac lists this device once more for every launch (#140).
    static func made(readBack: Answer, added: Int32?) -> Made {
        if readBack == .found { return .use }
        guard let added else { return .add }
        if case .failed(let status) = readBack { return .fail(status) }
        return .fail(added != 0 ? added : itemNotFound)
    }
}
