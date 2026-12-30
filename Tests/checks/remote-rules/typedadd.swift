// An address typed onto a saved Mac's record without pairing (Add an Address… on its row,
// 2026-11-27, branch `typed-address-without-repairing`; docs/remote-access-plan.md §7.2): what
// SavedMacs.addingTyped adds and refuses, where the added address sits in the record and in the
// dial, and what survives after it (a kind 18's refresh, the record's encoding). A function
// main.swift calls.
import Foundation
#if canImport(Darwin)
import Darwin
#endif

func typedAdd() {
    let day = 86_400.0
    let t0 = 1_794_000_000.0
    let fp = Data((0..<32).map { UInt8($0 &+ 41) })
    let id = MacID.make(fingerprint: fp)
    let wifi = MacAddress(host: "192.168.1.20", kind: MacAddress.lan, via: "Wi‑Fi")
    let tsName = MacAddress(host: "mac-mini.tail1234.ts.net", kind: MacAddress.vpn, via: "Tailscale")
    /// A typed address as RemoteDialPolicy.address(for:) makes one: a port-forwarded name.
    let forwarded = MacAddress(host: "mac.example.net", port: 7456, kind: MacAddress.internet, via: "")
    let hotspot: [(address: [UInt8], prefix: Int)] = [([172, 20, 10, 2], 28)]
    func record(_ typed: [MacAddress]?, remembered: [RememberedAddress]? = nil) -> SavedMac {
        SavedMac(macID: id, fingerprint: Base64URL.encode(fp), name: "Mac mini",
                 recognitionKey: Base64URL.encode(Data(repeating: 9, count: 32)), remotePort: 7455,
                 addresses: [tsName, wifi], typedAddresses: typed, infoIssuedAt: 0, bonjourName: nil,
                 lastWorked: nil, pairedAt: Date(timeIntervalSince1970: t0), method: "qr",
                 lastConnectedAt: nil, lastRoute: nil, homeTLS: nil, revoked: nil, newKey: nil,
                 addressesListedAt: t0, rememberedAddresses: remembered)
    }
    func info(_ list: [MacAddress], issued: Double) -> MacInfo {
        MacInfo(macID: id, name: "Mac mini", issuedAt: issued, remoteAccess: true, remotePort: 7455,
                internet: false, addresses: list)
    }
    /// The dial a tap on the Remote row makes (StreamClient+Remote.dialSaved): the Mac's own list,
    /// then the typed addresses, then the remembered ones.
    func dial(_ m: SavedMac, at now: Double) -> [R.Candidate] {
        R.order(m.addresses, typed: m.typedAddresses ?? [], remembered: SavedMacs.remembered(m, now: now),
                remotePort: m.remotePort, lastWorked: m.lastWorked, localIPv4: hotspot)
    }
    func keys(_ cs: [R.Candidate]) -> [String] { cs.map(\.key) }
    /// The destination `addingTyped` compares: host at its effective port.
    func key(_ host: String, _ port: Int? = nil) -> String { "\(host.lowercased())|\(port ?? 7455)" }

    // MARK: Added

    var list = [record(nil)]
    var add = SavedMacs.addingTyped(forwarded, to: id, in: list, allowLoopback: false, now: t0)
    guard case .added(let added) = add else { print("FAIL typed add: a new address is added"); fails += 1; return }
    check("typed add: one typed address, last in the record",
          added[0].typedAddresses == [forwarded] && added[0].addresses == [tsName, wifi])
    check("typed add: the record's list is what changed, in place",
          added.count == 1 && added[0].macID == id)
    check("typed add: the record decodes with it",
          SavedMacs.decode(SavedMacs.encode(added)) == added)
    check("typed add: it is dialed, at its own port",
          keys(dial(added[0], at: t0)).contains(key("mac.example.net", 7456)))
    list = added

    // The second one goes after the first, so a list someone grows keeps its order.
    let second = MacAddress(host: "100.101.102.103", kind: MacAddress.vpn, via: "Tailscale")
    add = SavedMacs.addingTyped(second, to: id, in: list, allowLoopback: false, now: t0)
    check("typed add: a second one goes after the first",
          { if case .added(let l) = add { return l[0].typedAddresses == [forwarded, second] }; return false }())

    // MARK: The dial: after the Mac's own list, and spoken of as a remembered address is

    check("typed add: the dial puts the Mac's own list first and the typed ones after it",
          keys(dial(list[0], at: t0)) == [key("mac-mini.tail1234.ts.net"), key("192.168.1.20"), key("mac.example.net", 7456)])
    // The typed VPN name would sort before the Mac's own list as one group (VPN names first); as a
    // group of its own it never does.
    var typedList = list
    typedList[0].typedAddresses = [MacAddress(host: "mac-mini.tail9999.ts.net", kind: MacAddress.vpn, via: "Tailscale"),
                                   MacAddress(host: "203.0.113.9", kind: MacAddress.internet, via: "")]
    check("typed add: a typed VPN name stays after every address the Mac lists",
          keys(dial(typedList[0], at: t0)).suffix(2) == [key("mac-mini.tail9999.ts.net"), key("203.0.113.9")])
    /// A typed candidate as the dial builds one: marked, and holding an address that may be another
    /// machine's by now.
    var typedCandidate = R.Candidate(host: "mac.example.net", port: 7456, kind: MacAddress.internet, via: "")
    typedCandidate.typed = true
    check("typed add: the dial's last candidate is the typed one, marked",
          dial(list[0], at: t0).last.map { $0.typed && !$0.remembered && $0.key == key("mac.example.net", 7456) } == true)
    // Another key at a typed address may be another machine's: it counts for nothing, as at a
    // remembered one, and it takes no other saved Mac's key (successors), so it never retires a
    // record nor stops the automatic redials.
    check("typed add: another key at a typed address counts for nothing",
          R.classify(.tls(-9808), candidate: typedCandidate, usedTunnel: false) == nil)
    check("typed add: a name that no longer resolves there counts for nothing",
          R.classify(.dns(R.dnsNoSuchName), candidate: typedCandidate, usedTunnel: false) == nil)
    check("typed add: the Mac's own refusals still count there",
          R.classify(.tls(-9825), candidate: typedCandidate, usedTunnel: false) == .revoked)
    let newer = SavedMac(macID: MacID.make(fingerprint: Data(repeating: 7, count: 32)),
                         fingerprint: Base64URL.encode(Data(repeating: 7, count: 32)), name: "Mac mini",
                         recognitionKey: Base64URL.encode(Data(repeating: 8, count: 32)), remotePort: 7455,
                         addresses: [wifi], typedAddresses: nil, infoIssuedAt: 0, bonjourName: nil, lastWorked: nil,
                         pairedAt: Date(timeIntervalSince1970: t0 + day), method: "qr", lastConnectedAt: nil, lastRoute: nil)
    check("typed add: no other saved Mac's key is taken at a typed address",
          R.successors(of: list[0], at: typedCandidate, in: [list[0], newer], allowLoopback: false).isEmpty)
    let listedCandidate = R.Candidate(host: tsName.host, port: 7455, kind: MacAddress.vpn, via: "Tailscale")
    check("typed add: at the Mac's own list it still is, as before",
          !R.successors(of: list[0], at: listedCandidate, in: [list[0], newer], allowLoopback: false).isEmpty)

    // MARK: The address that last worked goes first wherever it came from (Noah, 2026-11-29)

    var lastWorked = list[0]
    lastWorked.lastWorked = key("mac.example.net", 7456)
    check("typed add: a typed address that last worked goes first, before the Mac's own list",
          dial(lastWorked, at: t0).first?.key == key("mac.example.net", 7456)
              && dial(lastWorked, at: t0).first?.typed == true)
    var rememberedLastWorked = list[0]
    rememberedLastWorked.rememberedAddresses = [RememberedAddress(
        address: MacAddress(host: "100.101.102.103", kind: MacAddress.vpn, via: "Tailscale"), listedAt: t0)]
    rememberedLastWorked.lastWorked = key("100.101.102.103")
    check("typed add: a remembered address that last worked goes first too, still marked",
          dial(rememberedLastWorked, at: t0).first?.key == key("100.101.102.103")
              && dial(rememberedLastWorked, at: t0).first?.remembered == true)

    // MARK: One destination once

    check("typed add: the same address again is refused",
          SavedMacs.addingTyped(forwarded, to: id, in: list, allowLoopback: false, now: t0) == .alreadyDialed)
    check("typed add: the host's case is not a new destination",
          SavedMacs.addingTyped(MacAddress(host: "MAC.example.net", port: 7456, kind: MacAddress.internet, via: ""),
                                to: id, in: list, allowLoopback: false, now: t0) == .alreadyDialed)
    // A host without a port dials the record's own port (§7.5): with one typed at another port, it
    // is a destination of its own, and the second one of it is refused.
    let portless = MacAddress(host: "mac.example.net", kind: MacAddress.internet, via: "")
    var addPortless = SavedMacs.addingTyped(portless, to: id, in: list, allowLoopback: false, now: t0)
    check("typed add: a host without a port is a destination of its own, the record's",
          { if case .added(let l) = addPortless { return l[0].typedAddresses?.count == 2 }; return false }())
    if case .added(let l) = addPortless {
        check("typed add: the same destination again, without a port",
              SavedMacs.addingTyped(portless, to: id, in: l, allowLoopback: false, now: t0) == .alreadyDialed)
    }
    check("typed add: the same host at another port is added",
          SavedMacs.addingTyped(MacAddress(host: "mac.example.net", port: 7457, kind: MacAddress.internet, via: ""),
                                to: id, in: list, allowLoopback: false, now: t0) != .alreadyDialed)
    check("typed add: one of the Mac's own list is refused",
          SavedMacs.addingTyped(MacAddress(host: "192.168.1.20", kind: MacAddress.lan, via: "Wi‑Fi"),
                                to: id, in: list, allowLoopback: false, now: t0) == .alreadyDialed)
    check("typed add: a remembered address still within its season is refused",
          SavedMacs.addingTyped(MacAddress(host: "100.101.102.103", kind: MacAddress.vpn, via: "Tailscale"),
                                to: id, in: [record([forwarded], remembered: [RememberedAddress(
                                    address: MacAddress(host: "100.101.102.103", kind: MacAddress.vpn, via: "Tailscale"),
                                    listedAt: t0 - SavedMacs.rememberFor + day)])],
                                allowLoopback: false, now: t0) == .alreadyDialed)
    check("typed add: a remembered address past its season is added",
          SavedMacs.addingTyped(MacAddress(host: "100.101.102.103", kind: MacAddress.vpn, via: "Tailscale"),
                                to: id, in: [record([forwarded], remembered: [RememberedAddress(
                                    address: MacAddress(host: "100.101.102.103", kind: MacAddress.vpn, via: "Tailscale"),
                                    listedAt: t0 - SavedMacs.rememberFor - 1)])],
                                allowLoopback: false, now: t0) != .alreadyDialed)

    // MARK: Never saved

    check("typed add: a link-local IPv4 address is refused",
          SavedMacs.addingTyped(MacAddress(host: "169.254.100.5", kind: MacAddress.lan, via: ""),
                                to: id, in: list, allowLoopback: false, now: t0) == .notKeepable)
    check("typed add: a link-local IPv6 address is refused",
          SavedMacs.addingTyped(MacAddress(host: "fe80::1234", kind: MacAddress.lan, via: ""),
                                to: id, in: list, allowLoopback: false, now: t0) == .notKeepable)
    check("typed add: loopback is refused in Release",
          SavedMacs.addingTyped(MacAddress(host: "127.0.0.1", kind: MacAddress.lan, via: ""),
                                to: id, in: list, allowLoopback: false, now: t0) == .notKeepable)
    check("typed add: loopback is kept in DEBUG, for the simulator's hosts",
          SavedMacs.addingTyped(MacAddress(host: "127.0.0.1", kind: MacAddress.lan, via: ""),
                                to: id, in: list, allowLoopback: true, now: t0) != .notKeepable)

    // MARK: The cap

    let seven = (0..<7).map { MacAddress(host: "host\($0).example.net", kind: MacAddress.internet, via: "") }
    var capped = SavedMacs.addingTyped(MacAddress(host: "mac.example.net", kind: MacAddress.internet, via: ""),
                                       to: id, in: [record(seven)], allowLoopback: false, now: t0)
    check("typed add: the eighth typed address is added",
          { if case .added(let l) = capped { return l[0].typedAddresses?.count == 8 }; return false }())
    capped = SavedMacs.addingTyped(MacAddress(host: "another.example.net", kind: MacAddress.internet, via: ""),
                                   to: id, in: [record(seven + [forwarded])], allowLoopback: false, now: t0)
    check("typed add: the ninth is refused", capped == .full)

    // MARK: No such Mac, other records untouched

    check("typed add: a Mac ID no record has is missing",
          SavedMacs.addingTyped(forwarded, to: MacID.make(fingerprint: Data(repeating: 1, count: 32)),
                                in: list, allowLoopback: false, now: t0) == .missing)
    let other = SavedMac(macID: MacID.make(fingerprint: Data(repeating: 2, count: 32)),
                         fingerprint: Base64URL.encode(Data(repeating: 2, count: 32)), name: "Studio",
                         recognitionKey: Base64URL.encode(Data(repeating: 3, count: 32)), remotePort: 7455,
                         addresses: [wifi], typedAddresses: nil, infoIssuedAt: 0, bonjourName: nil, lastWorked: nil,
                         pairedAt: Date(timeIntervalSince1970: t0), method: "qr", lastConnectedAt: nil, lastRoute: nil)
    add = SavedMacs.addingTyped(forwarded, to: id, in: [other, record(nil)], allowLoopback: false, now: t0)
    check("typed add: another record in the list is untouched",
          { if case .added(let l) = add { return l[0] == other && l[1].typedAddresses?.count == 1 }; return false }())

    // MARK: What survives after it

    /// A kind 18 at `now`, with the Mac's own list as it gives it.
    func refresh(_ m: SavedMac, _ macList: [MacAddress], at now: Double) -> SavedMac {
        SavedMacs.refreshed(m, info: info(macList, issued: now - 7), fingerprint: fp,
                            allowLoopback: false, now: now) ?? m
    }
    var refreshed = refresh(list[0], [wifi], at: t0 + day)
    check("typed add: a kind 18's refresh keeps the typed address",
          refreshed.typedAddresses == [forwarded] && refreshed.addresses == [wifi])
    // The dial's own order (RemoteDialPolicy) puts the internet name before the LAN address this
    // hotspot does not share; both are there.
    let afterRefresh = keys(dial(refreshed, at: t0 + day))
    check("typed add: the dial after the refresh still has it, with the Mac's own list",
          afterRefresh.contains(key("192.168.1.20")) && afterRefresh.contains(key("mac.example.net", 7456)))

    // MARK: Taken back out (Remove, on the card), so a typo costs a tap

    let typedTwo = list[0]
    let cleared = SavedMacs.removingTyped(forwarded, from: id, in: [typedTwo])
    check("typed remove: the address goes, another typed one stays, the record in place",
          { if case .added(let l) = SavedMacs.addingTyped(second, to: id, in: [typedTwo], allowLoopback: false, now: t0) {
                return SavedMacs.removingTyped(forwarded, from: id, in: l)[0].typedAddresses == [second]
            }; return false }())
    check("typed remove: it is the destination that goes, the host's case folded",
          SavedMacs.removingTyped(MacAddress(host: "MAC.example.net", port: 7456, kind: MacAddress.internet, via: ""),
                                  from: id, in: [typedTwo])[0].typedAddresses == nil)
    var upper = typedTwo
    upper.typedAddresses = [MacAddress(host: "Mac.Example.net", port: 7456, kind: MacAddress.internet, via: "")]
    check("typed remove: a typed host kept in capitals goes for the same name in any case",
          SavedMacs.removingTyped(MacAddress(host: "mac.example.NET", port: 7456, kind: MacAddress.internet, via: ""),
                                  from: id, in: [upper])[0].typedAddresses == nil)
    check("typed remove: a port-less address is not another port's destination",
          SavedMacs.removingTyped(MacAddress(host: "mac.example.net", kind: MacAddress.internet, via: ""),
                                  from: id, in: [typedTwo]) == [typedTwo])
    var portlessOnly = typedTwo
    portlessOnly.typedAddresses = [MacAddress(host: "mac.example.net", kind: MacAddress.internet, via: "")]
    check("typed remove: a port-less typed address goes by the record's own port",
          SavedMacs.removingTyped(MacAddress(host: "mac.example.net", kind: MacAddress.internet, via: ""),
                                  from: id, in: [portlessOnly])[0].typedAddresses == nil)
    check("typed remove: the last one leaves no list at all",
          cleared[0].typedAddresses == nil)
    check("typed remove: the record still decodes, as one that never had a typed address",
          SavedMacs.decode(SavedMacs.encode(cleared)) == cleared)
    check("typed remove: a Mac ID no record has, and a destination it does not have, change nothing",
          SavedMacs.removingTyped(forwarded, from: MacID.make(fingerprint: Data(repeating: 1, count: 32)),
                                  in: [typedTwo]) == [typedTwo]
              && SavedMacs.removingTyped(MacAddress(host: "elsewhere.example.net", kind: MacAddress.internet, via: ""),
                                         from: id, in: [typedTwo]) == [typedTwo])

    // MARK: The same Mac paired again keeps them (2026-12-30)

    /// The record a new pairing makes, before it is laid in the list: no typed address of its own unless it was typed.
    func again(_ typed: [MacAddress]?, port: Int = 7455, listed: [MacAddress] = [wifi], key: UInt8 = 41) -> SavedMac {
        let print = Data((0..<32).map { UInt8($0) &+ key })
        return SavedMac(macID: MacID.make(fingerprint: print), fingerprint: Base64URL.encode(print), name: "Mac mini",
                        recognitionKey: Base64URL.encode(Data(repeating: 9, count: 32)), remotePort: port, addresses: listed,
                        typedAddresses: typed, infoIssuedAt: 0, bonjourName: nil, lastWorked: nil,
                        pairedAt: Date(timeIntervalSince1970: t0 + day), method: "qr", lastConnectedAt: nil, lastRoute: nil)
    }
    let typedAt = MacAddress(host: "studio.example.net", port: 8443, kind: MacAddress.internet, via: "")
    let before = record([forwarded, second])
    let afterCode = SavedMacs.adding(again(nil), to: [before])
    check("paired again by its code: every typed address stays, in its order",
          afterCode.count == 1 && afterCode[0].typedAddresses == [forwarded, second])
    check("paired again: the dial from away still tries them",
          keys(dial(afterCode[0], at: t0 + day)).contains(key("mac.example.net", 7456)))
    check("paired again at an address just typed: that one last, the others before it",
          SavedMacs.adding(again([typedAt]), to: [before])[0].typedAddresses == [forwarded, second, typedAt])
    check("paired again at one of them: once, the host's case folded",
          SavedMacs.adding(again([MacAddress(host: "MAC.example.net", port: 7456, kind: MacAddress.internet, via: "")]), to: [before])[0]
              .typedAddresses?.map(\.host) == ["100.101.102.103", "MAC.example.net"])
    check("paired again: one the Mac's own list names now is kept too, and dialed once",
          { let m = SavedMacs.adding(again(nil, listed: [wifi, second]), to: [before])[0]
            return m.typedAddresses == [forwarded, second] && keys(dial(m, at: t0 + day)).filter { $0 == key("100.101.102.103") }.count == 1 }())
    // A pairing typed at a forwarded port saves that port as the Mac's until its first kind 18: the same host without a port
    // was the Mac's own port, another way in.
    let atForward = MacAddress(host: "mac.example.net", port: 8443, kind: MacAddress.internet, via: "")
    check("paired again at another port of one of them: both stay",
          SavedMacs.adding(again([atForward], port: 8443), to: [record([portless])])[0].typedAddresses == [portless, atForward])
    let full = (0..<8).map { MacAddress(host: "host\($0).example.net", kind: MacAddress.internet, via: "") }
    check("paired again with eight and a ninth just typed: the first typed goes, the new one stays",
          SavedMacs.adding(again([typedAt]), to: [record(full)])[0].typedAddresses == Array(full.dropFirst()) + [typedAt])
    check("paired again: a Mac that never had one has no list at all", SavedMacs.adding(again(nil), to: [record(nil)])[0].typedAddresses == nil)
    check("another Mac's pairing takes none of them, and leaves them",
          { let l = SavedMacs.adding(again(nil, key: 77), to: [before]); return l.count == 2 && l[0] == before && l[1].typedAddresses == nil }())
}
