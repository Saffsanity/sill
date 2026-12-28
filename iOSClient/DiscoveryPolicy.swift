import Foundation

/// When the device also looks for Macs over peer-to-peer Wi-Fi (AWDL), how a nearby result is told
/// from a network one, the word each row shows for how its Mac is reachable and the one the
/// Settings panel shows for the session's own connection, which interface a "Wired" row is dialled
/// on, when a reconnect may take a Direct row, when a session over AWDL moves to the network,
/// when a live session at home moves to the cable that came or off the one that went (`pathPlan`),
/// and, for the Macs this device paired with, when they show as Remote rows and when a lost one is
/// dialed away from home; at home, the TXT record a row is read with, what a row of a Mac whose
/// door speaks TLS says and what a tap on it does, whether a connection runs over the USB cable as
/// this device sees it, the key each connection of a session at home is pinned to and what its end
/// means, what the Mac's answer to an ask means, where a pairing link goes, and the words for all
/// of it.
/// AWDL takes the radio off its Wi-Fi channel (CLAUDE.md, trackpad stutter), so the device asks for
/// it only when a Mac it has seen with Direct Wireless Connection on is missing from the network,
/// or when the user taps Search Nearby, never while connected, and leaves it once the network lists
/// that Mac again.
///
/// Pure logic, Foundation only: it is checked on its own with swiftc (H13 in
/// docs/direct-wireless-plan.md), and StreamClient feeds it what its two browsers see.
enum DiscoveryPolicy {
    /// A Mac on the LAN answers mDNS well within this: the network gets the first word, so at home
    /// the nearby search never starts.
    static let networkFirst = 3.0
    /// Macs remembered with Direct Wireless on, most recent first.
    static let memoryCap = 16

    // An automatic reconnect and a direct session, against a network view that blinks. What the
    // network browser lists at one moment is not enough to choose AWDL on: turning Direct Wireless
    // on or off replaces the Mac's listener, which drops its Bonjour registration and makes it
    // again 1.5 s later, so its network row can go for a few seconds (the goodbye, the new
    // registration, and the announcement's own delay and loss); multicast on Wi-Fi is lost to a
    // dozing or hopping radio; and a Mac back on the network registers there and over AWDL
    // together, the nearby browser sometimes first. On 2026-09-24 the iPad twice reconnected over
    // AWDL at home (15:37:25 and 15:43:17, 23 s and 12 s after the Mac dropped its Wi-Fi
    // connection), which happens only while the network browser lists no such Mac, and stayed on
    // AWDL for minutes: rtt ~75 ms typical, the worst of each report ~265 ms typical and up to 2.4 s.

    /// An automatic reconnect takes a Direct row only once it has stayed Direct this long: past a
    /// listener swap's blink and a lost announcement or two (mDNS repeats an announcement 1 s later,
    /// then at doubling intervals).
    static let directWait = 6.0
    /// Nor within this long of the network browser last listing that Mac: a Mac the network listed
    /// moments ago is taken to be coming back there.
    static let networkGrace = 10.0
    /// After the Mac said it quit (goodbye `quit`), a row listed since before the goodbye is left
    /// alone for this long (`reconnectRow`): it is the registration that is going. A receiver keeps
    /// a record about 1 s past its goodbye packet (RFC 6762 §10.1), so the row outlives the
    /// connection, which closes at once (a stand-in for Sill.app's Quit, browsed on the Mac itself:
    /// the row went 1.05–1.22 s after the connection ended, 11 of 11). After this long such a row
    /// counts as usual: a Sill relaunched within that second renews the record, so its row never
    /// leaves, and a goodbye packet can be lost.
    static let quitWait = 3.0
    /// A session over AWDL moves to the network once the network has listed the same Mac this long
    /// without a break (a blink restarts it).
    static let moveAfter = 2.0
    /// After a move that did not complete (its last network connection failed, had not shown its
    /// host within 5 s, or reached another Mac; a move to a row that says Wired tries its wired
    /// interface first, StreamClient.move), the wait before the next try, counted from the
    /// move's start.
    static let moveRetry = 10.0

    struct Input: Equatable {
        /// ProcessInfo.systemUptime.
        var now: Double
        /// A connection is ready, over either route.
        var connected: Bool
        /// The names the network browser lists.
        var onNetwork: Set<String>
        /// Macs whose last state on this device said Direct Wireless is on.
        var remembered: Set<String>
        /// Launch, or the last connection ending.
        var searchingSince: Double
        /// Search Nearby tapped since the last connection.
        var askedNearby: Bool
        /// The nearby browser runs; sticky until a connection is ready.
        var nearbyRunning: Bool
        /// Rows on the connect screen.
        var listed: Int
        /// The network browser reports Local Network access denied. Every Bonjour browse is then
        /// refused, the nearby one too (TN3179), so there is nothing to look for, and the hint's
        /// advice about the network would send the user to the wrong fix: the status line says what
        /// to do instead.
        var localNetworkDenied = false
    }

    struct Output: Equatable {
        var browseNearby: Bool
        /// The hint sentence; its Search Nearby button shows only while `!browseNearby`.
        var showHint: Bool
        /// When to decide again (the network's 3 s mark), or nil when nothing changes by itself.
        var recheckAt: Double?
    }

    static func decide(_ i: Input) -> Output {
        if i.connected || i.localNetworkDenied { return Output(browseNearby: false, showHint: false, recheckAt: nil) }
        let due = i.searchingSince + networkFirst
        let missing = !i.remembered.subtracting(i.onNetwork).isEmpty
        // Sticky once started: rows found nearby must not vanish because another Mac turned up.
        let browse = i.askedNearby || i.nearbyRunning || (missing && i.now >= due)
        return Output(browseNearby: browse, showHint: i.listed == 0 && i.now >= due,
                      recheckAt: i.now < due ? due : nil)
    }

    /// awdl0 and llw0 report the interface type .wifi like en0; only the name tells them apart.
    static func isPeerToPeer(_ interfaceName: String) -> Bool {
        interfaceName.hasPrefix("awdl") || interfaceName.hasPrefix("llw")
    }

    /// The connect screen's rows, in order: every network name (reached over the network even when
    /// the nearby browser sees it too), then each nearby name seen on peer-to-peer interfaces alone.
    /// A nearby result also on a network interface is left out: the network browser lists it a
    /// moment later, and a Mac at home must never be reached over AWDL (an automatic reconnect
    /// waits for that moment: `reconnectRow`). One with no interface reported is left out too:
    /// nothing says it is direct.
    static func rows(network: [String], nearby: [(name: String, interfaces: [String])]) -> [(name: String, direct: Bool)] {
        var seen = Set<String>()
        var out: [(name: String, direct: Bool)] = []
        for name in network where seen.insert(name).inserted {
            out.append((name, false))
        }
        for n in nearby where !n.interfaces.isEmpty && n.interfaces.allSatisfy(isPeerToPeer) && seen.insert(n.name).inserted {
            out.append((n.name, true))
        }
        return out
    }

    /// An interface a Bonjour result was seen on, as NWInterface gives it: its name (en0, awdl0) and
    /// its type, spelled here so that this file needs Foundation only (StreamClient maps
    /// NWInterface.InterfaceType case for case, a type newer than this code as `other`).
    struct Interface: Equatable {
        enum Kind: Equatable { case wifi, wiredEthernet, cellular, loopback, other }
        var name: String
        var type: Kind
    }

    /// How a row's Mac is reachable: the one word at the end of its row.
    enum Method: Hashable {
        /// `ethernet`: the Mac's own Ethernet, reached over this device's Wi-Fi ("The Mac's Ethernet", below): a way a
        /// session runs and moves (`pathPlan`), never a row's word nor the session's, which name this device's own link.
        case wired, ethernet, wifi, direct

        var word: String {
            switch self {
            case .wired: return String(localized: "Wired")
            case .ethernet: return "Ethernet"
            case .wifi: return String(localized: "Wi\u{2011}Fi")   // a non-breaking hyphen: never "Wi-" and "Fi" on two lines
            case .direct: return String(localized: "Direct", comment: "How a device reaches the Mac: a direct connection")
            }
        }

        /// The order a session prefers its paths in (`pathPlan`; Noah, 2026-12-22: "USB > Ethernet > Wi-Fi > Direct >
        /// VPN"): the cable, the Mac's Ethernet, its Wi-Fi, Direct. A remote session (a VPN, the internet) is none of
        /// these: it is only dialled while no row lists the Mac.
        var rank: Int {
            switch self {
            case .wired: return 3
            case .ethernet: return 2
            case .wifi: return 1
            case .direct: return 0
            }
        }
    }

    /// A row's method, from the interfaces its own browser saw its Mac on (Noah, 2026-09-24). A
    /// Direct row is Direct: seen over peer-to-peer Wi-Fi alone, the one kind connected with it. A
    /// network row takes the best of the network browser's interfaces: Wired for a wired Ethernet
    /// one (an Ethernet adapter, and the USB cable to the Mac, whose ends iPadOS names anpi0 and en2
    /// and types so, 2026-09-25: the DEBUG console's "discovery:" lines show what it reports),
    /// else Wi-Fi for a Wi-Fi one that is not peer-to-peer (awdl0 and llw0 report .wifi too), else
    /// nothing: a VPN, loopback, cellular, a type this code does not know, or no interface
    /// reported. A row says nothing rather than something it cannot tell. A Mac seen on several
    /// paths shows one word, Wired over Wi-Fi over Direct: a Mac the network lists is a network
    /// row (`rows`), so a network row is never Direct, whatever the nearby browser sees (its tap
    /// connects without peer-to-peer), and the nearby browser only ever makes Direct rows. The
    /// word names the kind of link, never the Wi-Fi network: reading the network's name (SSID)
    /// needs the Access Wi-Fi Information entitlement and Location access, and Sill asks for
    /// neither.
    static func method(direct: Bool, interfaces: [Interface]) -> Method? {
        if direct { return .direct }
        let network = interfaces.filter { !isPeerToPeer($0.name) }
        if network.contains(where: { $0.type == .wiredEthernet }) { return .wired }
        if network.contains(where: { $0.type == .wifi }) { return .wifi }
        return nil
    }

    /// A wired dial (`dialInterface`) not ready within this long is cancelled, and the row dialled
    /// unconstrained instead, once; one that cannot go on (it fails, or waits) gives way at once.
    /// Over the cable one was ready in 8–134 ms (Noah's iPad, 2026-09-25).
    static let wiredWait = 2.5

    /// The interface a row's Mac is dialled on, by a tap, an automatic reconnect or a session's move
    /// to the network (Noah, 2026-09-25: a row that says Wired connects over the cable): the first
    /// wired Ethernet interface its browser saw it on, so exactly when `method` says Wired, else nil,
    /// and the row is dialled as listed, the system picking the link. Unconstrained, with the cable
    /// and Wi-Fi both up, the same tap went either way (the Mac saw the iPad on %en0 at 7 ms, or on
    /// %en14 at 1 ms). Over the cable iPadOS lists the Mac on anpi0 and en2, both wired Ethernet,
    /// and either reaches it at 1–2 ms (the Mac sees %anri0 or %en14). A Direct row never: it is
    /// dialled peer-to-peer, as listed.
    static func dialInterface(direct: Bool, interfaces: [Interface]) -> String? {
        guard !direct else { return nil }
        return interfaces.first { $0.type == .wiredEthernet && !isPeerToPeer($0.name) }?.name
    }

    /// The interface a network row's Mac is dialled on when a session over the cable loses it
    /// (`pathPlan`'s move to Wi-Fi): the first Wi-Fi interface its browser saw it on that is not
    /// peer-to-peer (awdl0 and llw0 report .wifi too), nil for none and for a Direct row. Pinned
    /// there, as a Wired row's dial is pinned to the cable, rather than dialled as listed while
    /// what the system knows of the Mac may still include the cable that just went.
    static func wifiInterface(direct: Bool, interfaces: [Interface]) -> String? {
        guard !direct else { return nil }
        return interfaces.first { $0.type == .wifi && !isPeerToPeer($0.name) }?.name
    }

    /// How the session's own connection reaches the Mac: the word the Settings panel's readout
    /// ends in (Noah, 2026-09-24), where a row's `method` says where the browser saw the Mac. A
    /// session can run over another link than its row's word (a Wired row's dial is pinned to the
    /// cable, `dialInterface`, but the unconstrained dial it can give way to may take Wi-Fi, and a
    /// session made before the cable came is on Wi-Fi until it moves, `pathPlan`), so this reads
    /// the connection's path:
    /// the interface the Mac's address is scoped to when it is a link-local one, which is all the
    /// USB cable and AWDL carry (over the cable this device sees the Mac's address on en2, and the
    /// Mac logs the device's on en14 or anri0; over AWDL the Mac logs "fe80::…%awdl0"), else the
    /// path's interfaces when they all say the same, else nothing: the simulator's path to its own
    /// Mac lists lo0 alone, and a word for a path that says two things would be a guess. Which
    /// readings count, and this device's own address as a witness between the two: `sessionRoute`.
    /// The Mac's card names its own side by the same rule (ClientLink.route), so the two can
    /// differ: this device on Wi-Fi, the Mac on Ethernet.
    static func route(scope: Interface?, path: [Interface]) -> Method? {
        if let scope { return method(of: scope) }
        let each = path.map(method(of:))
        guard let first = each.first, each.allSatisfy({ $0 == first }) else { return nil }
        return first
    }

    /// Whether a reading of the session connection's path describes that connection, and so may
    /// change the session's word (`sessionRoute`): the reading taken when the connection becomes
    /// ready or takes a move's session over (`fresh`) always does, a later path update only when it
    /// is satisfied and names the Mac by its IP address. A connection to a Bonjour row also gets
    /// updates that describe the service's resolution instead: they name the service, not an
    /// address, and list the interfaces it resolves on, each twice, "en0 (wifi), en0 (wifi)" (the
    /// device's default route) after the connection is ready (Noah's iPad, 2026-09-25). That day,
    /// on the cable with Wi-Fi on, the first reading said Wired (the Mac's address on en2) and such
    /// updates then made it Wi-Fi, while the connection stayed on en2 for its whole life (the Mac
    /// saw it on en14 at 1–3 ms throughout). An update naming nothing is ignored the same way.
    static func describesFlow(fresh: Bool, hasAddress: Bool, satisfied: Bool) -> Bool {
        fresh || (hasAddress && satisfied)
    }

    /// The session's word after one reading of its connection's path: `current` when the reading
    /// does not describe the connection (`describesFlow`), else `route` over it whatever `current`
    /// was (a move's hand-over replaces the direct connection's word, with none if it must). The
    /// witness is the interface the Mac's address is scoped to, else the one this device's own
    /// address is on (`local`: an IPv4 connection's remote address carries no scope), else the
    /// path's interfaces.
    static func sessionRoute(current: Method?, scope: Interface?, local: Interface?, path: [Interface], describesFlow: Bool) -> Method? {
        guard describesFlow else { return current }
        return route(scope: scope ?? local, path: path)
    }

    /// One interface's word: Direct for peer-to-peer Wi-Fi (by name: awdl0 and llw0 report .wifi),
    /// Wired for wired Ethernet (the USB cable to the Mac, which iPadOS names anpi0 and en2, and an
    /// adapter), Wi-Fi for the rest of Wi-Fi, and nothing for loopback, cellular, a VPN or an
    /// unknown type.
    static func method(of interface: Interface) -> Method? {
        if isPeerToPeer(interface.name) { return .direct }
        switch interface.type {
        case .wiredEthernet: return .wired
        case .wifi: return .wifi
        case .cellular, .loopback, .other: return nil
        }
    }

    /// When each Direct row was first seen as one: kept for a row that is still Direct, `now` for a
    /// new one, dropped for one that is gone or that the network lists now, so a row that comes
    /// back Direct starts again.
    static func directSince(_ previous: [String: Double], rows: [(name: String, direct: Bool)], now: Double) -> [String: Double] {
        var next: [String: Double] = [:]
        for row in rows where row.direct { next[row.name] = previous[row.name] ?? now }
        return next
    }

    /// What the network browser has shown of each Mac, for the decisions that must not trust one
    /// moment's view of it: by Bonjour name for a reconnect's Direct row and the move
    /// (StreamClient.sightings), by Mac ID for a saved Mac's remote dial (StreamClient.savedSightings).
    struct NetworkSightings: Equatable {
        /// Listed now, each since when without a break.
        var since: [String: Double] = [:]
        /// Not listed now: when each was last listed, which is the moment it went. Kept for
        /// `networkGrace`, after which it no longer matters.
        var leftAt: [String: Double] = [:]
    }

    /// The sightings after the network browser's list changed (or was looked at again) at `now`.
    static func sightings(_ previous: NetworkSightings, listed: Set<String>, now: Double) -> NetworkSightings {
        var next = NetworkSightings()
        for name in listed { next.since[name] = previous.since[name] ?? now }
        for name in previous.since.keys where !listed.contains(name) { next.leftAt[name] = now }
        for (name, at) in previous.leftAt where !listed.contains(name) && next.leftAt[name] == nil && now - at < networkGrace {
            next.leftAt[name] = at
        }
        return next
    }

    /// The row an automatic reconnect takes now, or when to look again. The Mac's network row at
    /// once, whenever there is one; its Direct row only once that row has stayed Direct for
    /// `directWait` and the network last listed the Mac at least `networkGrace` ago (never listed:
    /// no wait for it, the café case). Taking the Direct row while the Mac is on the network would
    /// run the session at home over AWDL; if it happens anyway (the network stayed silent longer),
    /// `moveToNetwork` brings the session back. A tap on a Direct row is the user's choice and is
    /// not held back.
    /// After a goodbye `quit` (`quitAt`, the moment the session ended), a row listed since then or
    /// before (`networkSince`, `directSince`) is the Mac's old registration, which outlives the
    /// goodbye by about a second: it is not taken until `quitWait` has passed, so the words "‹Mac›
    /// quit Sill…" stay instead of a dial to a Mac that is going. A row listed again since the quit
    /// (Sill is back) is taken by the rules above.
    static func reconnectRow<Row>(network: Row?, networkSince: Double? = nil, direct: Row?, directSince: Double?, networkLeftAt: Double?,
                                  quitAt: Double? = nil, now: Double) -> (take: Row?, recheckAt: Double?) {
        if let quitAt, now < quitAt + quitWait {
            let fresh = { (since: Double?) -> Bool in since.map { $0 > quitAt } ?? false }
            let choice = reconnectRow(network: fresh(networkSince) ? network : nil, direct: fresh(directSince) ? direct : nil,
                                      directSince: directSince, networkLeftAt: networkLeftAt, now: now)
            let heldBack = (network != nil && !fresh(networkSince)) || (direct != nil && !fresh(directSince))
            guard choice.take == nil, heldBack else { return choice }
            return (nil, min(choice.recheckAt ?? .infinity, quitAt + quitWait))
        }
        if let network { return (network, nil) }
        guard let direct, let since = directSince else { return (nil, nil) }
        var due = since + directWait
        if let left = networkLeftAt { due = max(due, left + networkGrace) }
        return now >= due ? (direct, nil) : (nil, due)
    }

    /// While this device's session runs over AWDL: whether to move it now to the same Mac's network
    /// row, listed since `listedSince` (nil: not listed), or when to look again. Once the network
    /// has listed the Mac for `moveAfter` without a break, and not within `moveRetry` of a try that
    /// did not complete. The device is then on the Mac's network, where AWDL only costs: both
    /// radios leave the channel, and over it the stream's worst rtt per report was ~265 ms
    /// typical against ~11 ms on the LAN with AWDL off. Never again for a listing that turned out
    /// to be another Mac (`refusedListing`, the `listedSince` it had; see `sameHost`): each try
    /// would connect to that Mac and fetch its whole catalog. A new listing (the row went and came
    /// back) is tried afresh.
    static func moveToNetwork(listedSince: Double?, lastAttempt: Double?, refusedListing: Double?, now: Double) -> (move: Bool, recheckAt: Double?) {
        guard let since = listedSince, since != refusedListing else { return (false, nil) }
        var due = since + moveAfter
        if let last = lastAttempt { due = max(due, last + moveRetry) }
        return now >= due ? (true, nil) : (false, due)
    }

    /// While this device's session runs through the remote door (docs/remote-bundle-plan.md §7): whether
    /// to move it home now, to the saved Mac's network row listed since `listedSince` (nil: not
    /// listed), or when to look again. Once the network has listed that Mac (by its Mac ID, never its
    /// name) for `moveAfter` without a break; after `failures` moves in a row to this listing that did
    /// not complete, not before `upWait(failures:)` from the last one's start (10, 20, 40, then 60 s).
    /// A new listing (every row of the Mac went and one came back) is tried afresh: the caller counts
    /// `failures` for this listing only. Which row, never one found not to be the Mac, is
    /// `moveHomeRow`'s: a refusal is a row's, not the listing's (the merge's review, 2026-10-08).
    static func moveHome(listedSince: Double?, lastAttempt: Double?, failures: Int, now: Double) -> (move: Bool, recheckAt: Double?) {
        guard let since = listedSince else { return (false, nil) }
        var due = since + moveAfter
        if let last = lastAttempt, failures > 0 { due = max(due, last + upWait(failures: failures)) }
        return now >= due ? (true, nil) : (false, due)
    }

    /// What a remote session's moves home have learnt of the network rows that carry its saved Mac's
    /// tag (the merge's review, 2026-10-08). By row, never by the Mac's listing: the tag is public on
    /// the network, so anyone there can copy it onto a row of their own, at another key or with no
    /// `p`, and the browser lists rows in no fixed order; a row that is not the Mac must not keep the
    /// session from one that is (a look-alike refused first held the Mac's own row back for as long as
    /// any row of it stayed listed). Forgotten with the session, and a row's with the row
    /// (`keeping(listed:)`): listed again, it is tried afresh.
    struct HomeRows: Equatable {
        /// The moves home started to each row while it stays listed.
        var tries: [String: Int] = [:]
        /// The rows found not to be this session's Mac: another key at the pin (-9808), another launch
        /// of Sill, a kind 18 not the Mac's or older than the session's, a goodbye. Never dialed again
        /// while listed.
        var refused: Set<String> = []

        /// What is kept of the rows still listed (`listed`: the network rows' ids).
        func keeping(listed: Set<String>) -> HomeRows {
            HomeRows(tries: tries.filter { listed.contains($0.key) }, refused: refused.intersection(listed))
        }
    }

    /// The row a move home dials, and its trust (the merge's review, 2026-10-08): among the network
    /// rows whose tag resolves to the session's saved Mac (`rows`: each row's id and home door, in the
    /// connect screen's order), those not refused (`known.refused`) whose door a pinned dial takes
    /// (`moveHomeTrust`: a plain door is passed over, not the end of the look), the fewest tries
    /// first, then that order: a row whose moves did not complete gives the next try to another. Nil:
    /// no move; the session stays remote.
    static func moveHomeRow(rows: [(id: String, door: HomeDoor)], known: HomeRows, revoked: Bool, newKey: Bool,
                            savedPin: Data?) -> (id: String, trust: HomeTrust)? {
        var best: (id: String, trust: HomeTrust, tries: Int)?
        for row in rows where !known.refused.contains(row.id) {
            guard let trust = moveHomeTrust(door: row.door, revoked: revoked, newKey: newKey, savedPin: savedPin) else { continue }
            let tries = known.tries[row.id] ?? 0
            if best == nil || tries < best!.tries { best = (row.id, trust, tries) }
        }
        return best.map { (id: $0.id, trust: $0.trust) }
    }

    /// The move home's second look at its Mac (docs/remote-bundle-plan.md §7.3; the merge's review,
    /// 2026-10-08): the home door's kind 18, signed by the saved key for the session's Mac ID (the
    /// caller checks both), must be at least as new as the newest one this remote session had when
    /// the move started (`floor`), not as the newest one when the probe is judged (`latest`): a kind
    /// 18 the Mac broadcasts meanwhile (its addresses changed) reaches the remote connection too, and
    /// read there between the home door's catalog and the probe's verdict it is newer than the one
    /// that catalog carried, so the Mac's own row would be refused. A capture from before this session
    /// is still refused: the floor is at least the session's first kind 18.
    struct HomeMoveInfo: Equatable {
        /// The newest `issuedAt` of the verified kind 18s on the remote connection; nil before the first.
        var latest: Double?
        /// `latest` as the move under way started; nil while no move home is under way.
        var floor: Double?

        /// A verified kind 18 from the saved Mac on the remote connection. One read late never lowers
        /// the newest.
        mutating func remote(_ issuedAt: Double) { latest = max(latest ?? issuedAt, issuedAt) }
        /// A move home starts: its kind 18 is held to the newest one so far.
        mutating func moveStarted() { floor = latest }
        /// The move ended, either way.
        mutating func moveEnded() { floor = nil }
        /// Whether the move's kind 18, issued at `issuedAt`, is new enough. Nothing is, with no move.
        func accepts(_ issuedAt: Double) -> Bool { floor.map { issuedAt >= $0 } ?? false }
    }

    /// How the move home dials the saved Mac's network row (since pairing at home,
    /// docs/home-pairing-plan.md §7.2): TLS `sill/1` pinned to the saved Mac's key, the key the
    /// session through the remote door is pinned to, and the trust a tap's dial of that row takes
    /// (`homeDial`'s `.pinned`). Nil, and no move, for a row a tap would not dial pinned: a plain
    /// door (an older Sill, the CLI without --pairing: never a plain dial, which a Release build never
    /// makes and a session over TLS never steps down to, DEBUG or not), a Mac that removed this device
    /// (`revoked`), or one to pair with again (`newKey`); or no pin. The session then stays remote.
    static func moveHomeTrust(door: HomeDoor, revoked: Bool, newKey: Bool, savedPin: Data?) -> HomeTrust? {
        guard homeDial(door: door, saved: true, revoked: revoked, homeTLS: true, debug: false, tap: false, newKey: newKey) == .pinned
        else { return nil }
        return sessionTrust(.pinned, savedPin: savedPin)
    }

    /// Whether the network connection a move opened reaches the host this session runs on: both
    /// window lists carry the same `WindowList.launchID`, a random ID a host picks at launch. The
    /// Bonjour name the move went by cannot tell: two Macs can share one when they share no link
    /// (one reached over AWDL, the other on the network), and mDNS then renames neither. Hosts from
    /// before the ID (nil and nil) are taken at their name, as before; one with and one without are
    /// two hosts.
    static func sameHost(_ session: String?, _ network: String?) -> Bool {
        session == network
    }

    // MARK: The Mac's Ethernet

    // A Mac on Ethernet and Wi-Fi at once is one row, and its Bonjour name resolves to the addresses of both, so a dial of
    // the row took either: with Noah's Mac docked, his devices came in over its Wi-Fi 10 times and over its Ethernet 26
    // times in six hours (2026-12-21). From this side the two look alike: the browser says on which of this device's
    // interfaces the Mac is seen, never on which of the Mac's. So the Mac says it: the address of its Ethernet, while that is
    // on the same network as its Wi-Fi, in its record (`e`, EthernetTXT, sealed for the devices paired with it). The device
    // dials that address first, for a second, then the row as listed, and a session on the Mac's Wi-Fi moves to it
    // (`pathPlan`). One radio then carries the picture instead of two on the same channel.

    /// Where a network row's Mac is dialled on its own Ethernet: its address on the network (4 or 16 bytes), its link-local
    /// IPv6 one when its record says one (`EthernetMisses.address` picks), the port, and this device's interface on that network.
    struct EthernetDial: Hashable {
        var address: [UInt8]
        var link: [UInt8]? = nil
        var port: UInt16
        var interface: String
    }

    /// The dial of the Mac's Ethernet for a row, from the place its record says (nil for none: an older Mac, one with no
    /// Ethernet beside its Wi-Fi, one not paired with this device): its address on the network, the port, and its link-local
    /// address. Only on this device's own network, over an interface the
    /// browser saw the Mac on: its own Ethernet adapter before its Wi-Fi (`networks`: this device's addresses with their
    /// prefix lengths). So an address on another network is never dialled, wherever the record came from, nor one of this
    /// device's own. Never for a Direct row, nor over peer-to-peer Wi-Fi.
    static func ethernetDial(place: (address: [UInt8], port: UInt16, link: [UInt8]?)?, direct: Bool, interfaces: [Interface],
                             networks: [(interface: String, address: [UInt8], prefix: Int)]) -> EthernetDial? {
        guard !direct, let place, place.port > 0, !networks.contains(where: { $0.address == place.address }) else { return nil }
        let own = interfaces.filter { !isPeerToPeer($0.name) }
        let mine = own.filter { $0.type == .wiredEthernet } + own.filter { $0.type == .wifi }
        let reached = mine.first { i in
            networks.contains { $0.interface == i.name && sameNetwork($0.address, place.address, prefix: $0.prefix) }
        }
        return reached.map { EthernetDial(address: place.address, link: place.link, port: place.port, interface: $0.name) }
    }

    /// Whether two addresses of one kind share their first `prefix` bits (1 or more). Link-local ones never: every network
    /// has the same.
    static func sameNetwork(_ a: [UInt8], _ b: [UInt8], prefix: Int) -> Bool {
        guard a.count == b.count, prefix > 0, prefix <= a.count * 8, !isLinkLocal(a), !isLinkLocal(b) else { return false }
        for i in 0..<a.count {
            let bits = min(8, max(0, prefix - i * 8))
            let mask = UInt8(truncatingIfNeeded: 0xFF00 >> bits)
            if a[i] & mask != b[i] & mask { return false }
        }
        return true
    }

    /// Whether `interface` is the USB cable to the Mac, for the order alone: it has no address yet, only link-local ones, or
    /// this device's own as it shares its connection over the cable (172.20.10.1, Personal Hotspot over USB). Any other
    /// address is a network's, so it is an Ethernet adapter. What pairs without a code asks more (`onCable`).
    static func isUSB(_ interface: String, own: [(interface: String, address: [UInt8])]) -> Bool {
        own.filter { $0.interface == interface }.allSatisfy { isLinkLocal($0.address) || $0.address == [172, 20, 10, 1] }
    }

    /// What a network row's Mac is dialled on first, by a tap, an automatic reconnect and every move to the network; the row
    /// as listed is the fallback of each.
    enum FirstDial: Equatable {
        /// The USB cable (`dialInterface`).
        case usb
        /// The Mac's Ethernet (`EthernetDial`), over this device's adapter or its Wi-Fi.
        case ethernet
        /// This device's own Ethernet adapter, wherever the Mac answers there.
        case adapter
        /// The row as listed, the system picking.
        case listed
    }

    /// `wired`: the row says Wired, and `usb`: over the cable (`isUSB`); `ethernet`: the Mac's Ethernet can be dialled, and
    /// did not just fail to answer (`EthernetMisses.held`).
    static func firstDial(wired: Bool, usb: Bool, ethernet: Bool) -> FirstDial {
        if wired, usb { return .usb }
        if ethernet { return .ethernet }
        return wired ? .adapter : .listed
    }

    /// A dial of the Mac's Ethernet not ready within this long gives way to the row as listed: on the same network a session
    /// is ready in milliseconds, and one whose first packet was lost sends the next after a second, by which time the row
    /// answers. Never a connect that hangs.
    static let ethernetWait = 1.0
    /// A Mac's Ethernet that did not answer is not dialled first again for this long, so a network whose Wi-Fi cannot reach
    /// its cables costs one second once, not at every connect. A session there still tries it now and then (`pathPlan`).
    static let ethernetHold = 600.0

    /// The Mac's Ethernets that did not answer this device, since Sill opened: how many times in a row, and when the last dial
    /// started. One that answers is forgotten. The oldest goes past 16.
    ///
    /// Which of its two addresses is dialled: the link-local one first, what nearly every session at home has run on (300 of
    /// 307 in one Mac's log): reached and answered on that link alone, and taken by no VPN. A network whose Wi-Fi does not
    /// carry IPv6 to its cables never answers there, so the next try, and every second one, goes to the network's own address;
    /// a place that answered there is dialled there first from then on.
    struct EthernetMisses: Equatable {
        struct Miss: Equatable {
            var count: Int
            var at: Double
        }
        private(set) var each: [EthernetDial: Miss] = [:]
        private(set) var plain: Set<EthernetDial> = []

        func address(_ dial: EthernetDial) -> [UInt8] {
            let second = (each[dial]?.count ?? 0) % 2 == 1
            return plain.contains(dial) == second ? dial.link ?? dial.address : dial.address
        }
        mutating func missed(_ dial: EthernetDial, at: Double) {
            each[dial] = Miss(count: (each[dial]?.count ?? 0) + 1, at: at)
            if each.count > 16, let oldest = each.min(by: { $0.value.at < $1.value.at }) { each[oldest.key] = nil }
        }
        mutating func answered(_ dial: EthernetDial) {
            let atLink = address(dial) == dial.link
            if plain.count > 16 { plain = [] }
            if atLink { plain.remove(dial) } else if dial.link != nil { plain.insert(dial) }
            each[dial] = nil
        }
        /// Whether a tap or a reconnect leaves it out now.
        func held(_ dial: EthernetDial, now: Double) -> Bool { each[dial].map { now - $0.at < ethernetHold } ?? false }
    }

    /// The Mac's Ethernet of each network row that has one, by Bonjour name, and since when the row has said that very one
    /// without a break.
    struct EthernetSightings: Equatable {
        var dial: [String: EthernetDial] = [:]
        var since: [String: Double] = [:]
    }

    /// The sightings after the rows changed (or were looked at again) at `now`: another address, port or interface is another
    /// sighting; a record made again with the same is not.
    static func ethernetSightings(_ previous: EthernetSightings, rows: [(name: String, dial: EthernetDial?)], now: Double) -> EthernetSightings {
        var next = EthernetSightings()
        for row in rows {
            guard let dial = row.dial, next.dial[row.name] == nil else { continue }
            next.dial[row.name] = dial
            next.since[row.name] = previous.dial[row.name] == dial ? previous.since[row.name] ?? now : now
        }
        return next
    }

    /// What a session runs on, for `pathPlan`: `route`, this device's own link, but for one over its Wi-Fi to the Mac's
    /// Ethernet. `onEthernet`: it came in at the address the Mac's row says, or the Mac says it came in on its Ethernet
    /// (`HostSettingsState.cameInOn`); `offered`: the row has said one this session, so there is another way than this one. A
    /// Mac with Ethernet alone says none, and its sessions stay where they are.
    static func pathRoute(_ route: Method?, onEthernet: Bool, offered: Bool) -> Method? {
        route == .wifi && onEthernet && offered ? .ethernet : route
    }

    // MARK: Following the best path

    // An established connection keeps the interface it was made on for life: TCP does not move.
    // Noah's tests on 2026-09-25: a session made over Wi-Fi stayed there after he plugged the cable
    // in, until he disconnected and connected again, and one over the cable, unplugged, hung a
    // while, fell to the connect screen and came back over Wi-Fi. A live session now follows the
    // best path its Mac is reachable on, the cable over the Mac's Ethernet over its Wi-Fi over Direct
    // (`Method.rank`), with the
    // make-before-break hand-over of the move from AWDL (StreamClient.followBestPath): up to the
    // cable once the network browser has listed the Mac on it for `cableSettle`, or to the Mac's
    // Ethernet once its row has said one for as long (since 2026-12-22), down to the network at
    // once when the cable's path is gone, and to the Mac's Wi-Fi when its Ethernet has. Never from
    // Wi-Fi to the same Wi-Fi, never off a cable that works
    // (a connection the Mac closed while the cable stays listed is made again over the cable),
    // never off a Direct session but to the network (`moveToNetwork`), never a remote session (the
    // plan keeps it where it is; `moveHome` brings it home once the network lists its Mac), and
    // at most one move per `pathHysteresis` each way; a cable listing that reaches another Mac is not
    // tried again, and one whose moves do not complete is tried less and less often (`upWait`).

    /// A wired interface must stay listed this long before a session over Wi-Fi moves to it: a
    /// cable comes up in steps (iPadOS brings up anpi0 and en2, and the Mac's records follow on
    /// each). A move off the cable starts the wait again, for a browser that still lists a cable
    /// whose path is gone.
    static let cableSettle = 2.0
    /// At most one move per this long each way, up to the cable and down to Wi-Fi, counted from the
    /// start of the last move that way: a loose cable cannot make the session flap.
    static let pathHysteresis = 5.0
    /// How long the network browser's last listing of the Mac on Wi-Fi still counts once it is gone:
    /// a Mac's result can drop and come back while the cable's interfaces leave.
    static let wifiFresh = 5.0
    /// Over the cable, once the network browser no longer lists the Mac on a wired interface, a
    /// connection that has brought back no pong for this long has lost its path, whatever iOS says
    /// of it: a ping goes every 0.25 s, and over the cable its pong is back in 1–2 ms.
    static let pongSilence = 1.0
    /// On the Mac's Ethernet, while its row still says one, a connection that has brought back no pong for this long has lost
    /// it: the Mac's word that it went may be late or lost, and iOS cannot know (this device's own Wi-Fi is fine). Longer
    /// than `pongSilence`, which counts once the word is there: this device's Wi-Fi can fall silent for a second or two by
    /// itself. Half of what ends a session (the 6 s of StreamClient's liveness), which then never comes to it.
    static let ethernetSilence = 3.0
    /// The longest wait between two moves up to one listing of the cable (`upWait`).
    static let upBackoffCap = 60.0

    /// How long after the last move up the next may start, when the last `failures` moves up to this
    /// listing of the cable in a row did not complete (the wired dial not ready within `wiredWait`,
    /// waiting or failing, or no window list within 5 s): `pathHysteresis`, doubled for each, up to
    /// `upBackoffCap` (5, 10, 20, 40, then 60 s). A cable the browser lists but that does not carry
    /// the Mac is then not dialled every 5 s for as long as it stays in; a move up that completes,
    /// or a new listing (the cable out and in again), starts again at `pathHysteresis`.
    static func upWait(failures: Int) -> Double {
        min(pathHysteresis * Double(1 << min(max(failures, 0), 4)), upBackoffCap)
    }

    /// What the network browser has shown of each Mac's paths, by Bonjour name.
    struct PathSightings: Equatable {
        /// Listed on a wired interface now: the first one (`dialInterface`), and since when one has
        /// been listed without a break.
        var wired: [String: String] = [:]
        var wiredSince: [String: Double] = [:]
        /// Listed on Wi-Fi now: the first Wi-Fi interface (`wifiInterface`).
        var wifi: [String: String] = [:]
        /// Not on Wi-Fi now: the interface it was last listed on and the moment it went, kept for
        /// `wifiFresh`.
        var wifiLeft: [String: WifiLeft] = [:]

        struct WifiLeft: Equatable {
            var interface: String
            var at: Double
        }
    }

    /// The sightings after the network browser's list changed (or was looked at again) at `now`:
    /// each name with the interfaces its result lists, the first result of a name counting, as in
    /// `rows`.
    static func pathSightings(_ previous: PathSightings, network: [(name: String, interfaces: [Interface])], now: Double) -> PathSightings {
        var next = PathSightings()
        var seen = Set<String>()
        for entry in network where seen.insert(entry.name).inserted {
            if let wired = dialInterface(direct: false, interfaces: entry.interfaces) {
                next.wired[entry.name] = wired
                next.wiredSince[entry.name] = previous.wiredSince[entry.name] ?? now
            }
            if let wifi = wifiInterface(direct: false, interfaces: entry.interfaces) {
                next.wifi[entry.name] = wifi
            }
        }
        for (name, wifi) in previous.wifi where next.wifi[name] == nil {
            next.wifiLeft[name] = PathSightings.WifiLeft(interface: wifi, at: now)
        }
        for (name, left) in previous.wifiLeft where next.wifi[name] == nil && next.wifiLeft[name] == nil && now - left.at < wifiFresh {
            next.wifiLeft[name] = left
        }
        return next
    }

    /// The Wi-Fi interface a session that lost the cable dials its Mac on: the one the network
    /// browser lists it on now, else the one it listed it on within `wifiFresh`; nil for neither.
    static func freshWifi(_ s: PathSightings, name: String, now: Double) -> String? {
        if let wifi = s.wifi[name] { return wifi }
        if let left = s.wifiLeft[name], now - left.at < wifiFresh { return left.interface }
        return nil
    }

    /// The session as `pathPlan` reads it.
    struct PathInput: Equatable {
        /// ProcessInfo.systemUptime.
        var now: Double
        /// The path the session runs on: its word (`sessionRoute`), Direct while it is connected
        /// over AWDL, and Ethernet over Wi-Fi to the Mac's (`pathRoute`); nil when its path does not say,
        /// and then it never moves.
        var route: Method?
        /// The session's connection failed or closed.
        var dead = false
        /// iOS says the connection's path is gone: not viable, back to waiting, or a path update
        /// that is not satisfied and names the Mac's address (`describesFlow`'s kind).
        var pathReported = false
        /// A path update that is not satisfied but names the service instead of an address: it
        /// describes the service's resolution (`describesFlow`), so it counts only beside the
        /// network browser's word that the cable is gone.
        var pathHinted = false
        /// When the connection last brought back a pong, or became the session's.
        var lastPong: Double
        /// The session's Mac as the network browser lists it (`PathSightings`): the first wired
        /// interface and since when one has been listed (nil while none is), and the Wi-Fi interface
        /// listed now or within `wifiFresh` (`freshWifi`).
        var wired: String?
        var wiredSince: Double?
        var wifi: String?
        /// When this session's last move up (to the cable; one from AWDL counts, and so does a
        /// reconnect over the cable) and down (to Wi-Fi) started.
        var lastUp: Double?
        var lastDown: Double?
        /// The listing of the cable (its `wiredSince`) a move up found to reach another Mac, or
        /// another launch of Sill: not tried again while it lasts, as `moveToNetwork`'s
        /// `refusedListing`. A new listing (the cable out and in again) is tried afresh.
        var refusedCable: Double? = nil
        /// Moves up to the listing of the cable now listed that did not complete, in a row (`upWait`).
        var upFailures = 0
        /// The session runs through the remote door (a saved Mac dialed away from home): it never
        /// moves here, whatever its path and the browser say, as a Direct session does not; it
        /// moves only home, once the network lists its Mac (`moveHome`, docs/remote-bundle-plan.md
        /// §7), and its end is the remote reconnect's (StreamClient+Remote).
        var remote = false
        /// The Mac's Ethernet as its row says it now (`EthernetSightings`): this device's interface to it and
        /// since when, nil while the row says none, or none this device can dial.
        var ethernet: String? = nil
        var ethernetSince: Double? = nil
        /// The sighting of it a move found to reach another Mac, or another launch of Sill (as `refusedCable`).
        var refusedEthernet: Double? = nil
        /// Dials of it in a row that did not answer, and when the last one started (`EthernetMisses`).
        var ethernetFailures = 0
        var lastEthernetMiss: Double? = nil
        /// When this connection became the session's: the Mac's word on which of its links it came in on
        /// (kind 16) comes right after, and a session on its Ethernet already is not moved there.
        var sessionSince: Double? = nil
    }

    /// Why a session stays on its path, for the DEBUG console's "kept: …".
    enum Keep: Equatable {
        case routeUnknown, direct, remote, cable, cableUnlisted, wifi, cableSettling, upTooSoon, cableFailing, cableRefused, noWifi, downTooSoon, lost
        case ethernet, ethernetUnlisted, ethernetSettling, ethernetTooSoon, ethernetFailing, ethernetRefused

        var text: String {
            switch self {
            case .routeUnknown: return "the session's path is not known"
            case .direct: return "over Direct, the session moves only to the network"
            case .remote: return "a remote session moves only home, once the network lists its Mac"
            case .cable: return "on the cable"
            case .cableUnlisted: return "on the cable, which the network no longer lists; its pongs say it works"
            case .wifi: return "on Wi\u{2011}Fi, and the Mac is on no cable"
            case .cableSettling: return "the cable appeared; waiting for it to settle"
            case .upTooSoon: return "the cable is up, but the last move to it was under 5 s ago"
            case .cableFailing: return "the cable is up, but the last move to it did not complete; the next waits longer"
            case .cableRefused: return "the cable reaches another Mac, or another launch of Sill; not tried again until it is plugged in again"
            case .noWifi: return "the cable went away, and the Mac is not on Wi\u{2011}Fi"
            case .downTooSoon: return "the path went away, but the last move off one was under 5 s ago"
            case .lost: return "Wi\u{2011}Fi's path is gone, and there is no cable"
            case .ethernet: return "on the Mac's Ethernet"
            case .ethernetUnlisted: return "on the Mac's Ethernet, which it no longer says it has; its pongs say it works"
            case .ethernetSettling: return "the Mac's Ethernet appeared; waiting for it to settle"
            case .ethernetTooSoon: return "the Mac's Ethernet is up, but the last move was under 5 s ago"
            case .ethernetFailing: return "the Mac's Ethernet is up, but did not answer the last time; the next try waits longer"
            case .ethernetRefused: return "the Mac's Ethernet reaches another Mac, or another launch of Sill; not tried again while it lasts"
            }
        }
    }

    enum PathPlan: Equatable {
        /// Keep the session where it is, and look again at `recheckAt` (nil: when something changes).
        case stay(Keep, recheckAt: Double?)
        /// Dial the Mac on `interface` beside the session and hand the session over: up to the
        /// cable, or from Wi-Fi to the Mac's Ethernet (`.ethernet`), with the fence; down from the
        /// cable, or from the Mac's Ethernet, without one (nothing on the old path comes back): to the
        /// Mac's Ethernet while its row says one, else to its Wi-Fi.
        case moveTo(Method, interface: String)
        /// The connection is dead, and it ran over the cable: dial the Mac now, not after the
        /// reconnect's retry timer. Over the cable again on `interface` (`.wired`: the browser still
        /// lists it and nothing said its path went, so the Mac closed the connection, the row as
        /// listed as the fallback, as a tap on a Wired row), or on the network on `interface` (the
        /// Mac's Ethernet, else `.wifi`). Or it ran to the Mac's Ethernet, which the Mac no longer says it
        /// has: on its Wi-Fi.
        case reconnectNow(Method, interface: String)
    }

    /// Whether the session connection's path is gone: it is dead, iOS says so (`pathReported`), or,
    /// over the cable, the network browser no longer lists the Mac on a wired interface and either
    /// iOS hints it (`pathHinted`) or no pong has come back for `pongSilence`; or, on the Mac's
    /// Ethernet, no pong has come back for that long since its row stopped saying one, or for
    /// `ethernetSilence` while it still does. A browser that stops
    /// listing a working cable for a moment never takes the session off it: its pongs keep coming.
    static func pathGone(_ i: PathInput) -> Bool {
        if i.dead || i.pathReported { return true }
        let silence = i.now - i.lastPong
        if i.route == .ethernet { return silence >= (i.ethernet == nil ? pongSilence : ethernetSilence) }
        guard i.route == .wired, i.wired == nil else { return false }
        return i.pathHinted || silence >= pongSilence
    }

    /// What a live session does about its path now (Noah, 2026-09-25): move up to the cable, down to
    /// Wi-Fi, reconnect at once, or stay. Up, from Wi-Fi only, once the cable has been listed for
    /// `cableSettle` (counted again from a move off it) and not within `upWait` of the last move up
    /// (`pathHysteresis`, longer after moves up that did not complete), never to a listing found to
    /// reach another Mac (`refusedCable`); the connection's own state does not matter, as the cable
    /// is better either way, unless it is dead. Down, from the cable only, and only once its path is
    /// gone (`pathGone`), to the Wi-Fi the Mac is listed on now or was within `wifiFresh`, not within
    /// `pathHysteresis` of the last move down. A dead connection over the cable is made again at
    /// once instead: over the cable when the browser still lists it and iOS said nothing of the
    /// path (the Mac closed it: it evicts a device that stops reading, one suspended in the
    /// background, say; over Wi-Fi the session would be back on the cable 2 s later), else over
    /// Wi-Fi. Nothing ever moves a session to Direct or off it (the reconnect and `moveToNetwork`
    /// do), from Wi-Fi to Wi-Fi, or off a cable that works, and nothing here moves a remote session
    /// (`remote`), whatever its path says.
    ///
    /// The Mac's Ethernet (2026-12-22) is a path between the two. Up to it from the Mac's Wi-Fi, once the row has said it
    /// for `cableSettle` (and the session has run as long, or the last move down is as old), `pathHysteresis` after the last
    /// move up and `upWait` after dials of it that did not answer; a cable on its way goes first, one that fails or is
    /// refused leaves it its turn. From it up to the cable, as from Wi-Fi. Down from the cable to it, rather than to
    /// Wi-Fi, unless it failed or was refused. Down from it to the Mac's Wi-Fi once its path is gone (`pathGone`), not
    /// within `pathHysteresis` of the last move down; not when this device's own path went, which no other address of the
    /// Mac's helps. A dead connection on it is made again on the Mac's Wi-Fi at once only when the Mac no longer says it has
    /// Ethernet; while it does, the Mac closed it, and it ends as one on Wi-Fi does (the reconnect dials the row).
    static func pathPlan(_ i: PathInput) -> PathPlan {
        if i.remote { return .stay(.remote, recheckAt: nil) }
        guard let route = i.route else { return .stay(.routeUnknown, recheckAt: nil) }
        if route == .direct { return .stay(.direct, recheckAt: nil) }
        if route == .ethernet, pathGone(i) { return offEthernet(i) }
        // Up: the cable, then the Mac's Ethernet, each only over a lesser path.
        var cable: PathPlan?
        if !i.dead, Method.wired.rank > route.rank, let wired = i.wired, let since = i.wiredSince {
            if since == i.refusedCable {
                cable = .stay(.cableRefused, recheckAt: nil)
            } else {
                let settled = max(since, i.lastDown ?? since) + cableSettle
                let due = max(settled, (i.lastUp ?? -.infinity) + upWait(failures: i.upFailures))
                if i.now >= due { return .moveTo(.wired, interface: wired) }
                cable = .stay(due > settled ? (i.upFailures > 0 ? .cableFailing : .upTooSoon) : .cableSettling, recheckAt: due)
            }
        }
        let cableComes = cable != nil && i.upFailures == 0 && i.wiredSince != i.refusedCable
        if !i.dead, !i.pathReported, !cableComes, Method.ethernet.rank > route.rank, let up = ethernetPlan(i) {
            guard case .stay(let why, let at) = up else { return up }
            // Beside a cable that fails or was refused: its reason, and whichever is due first.
            guard case .stay(let first, let due)? = cable else { return .stay(why, recheckAt: at) }
            return .stay(first, recheckAt: [due, at].compactMap { $0 }.min())
        }
        if route == .ethernet {
            // Its silence is watched, beside a cable on its way, that fails or was refused too: whichever look comes first.
            let look = i.lastPong + (i.ethernet == nil ? pongSilence : ethernetSilence)
            guard case .stay(let first, let due)? = cable else { return .stay(i.ethernet == nil ? .ethernetUnlisted : .ethernet, recheckAt: look) }
            return .stay(first, recheckAt: min(due ?? look, look))
        }
        if let cable { return cable }
        let gone = pathGone(i)
        if route == .wifi { return .stay(gone ? .lost : .wifi, recheckAt: nil) }
        guard gone else {
            // Over the cable, which the browser no longer lists: its pongs decide, at the silence mark.
            if i.wired == nil { return .stay(.cableUnlisted, recheckAt: i.lastPong + pongSilence) }
            return .stay(.cable, recheckAt: nil)
        }
        if i.dead, !i.pathReported, let wired = i.wired { return .reconnectNow(.wired, interface: wired) }
        // Down: the Mac's Ethernet while it is said, and answered when last dialled, else its Wi-Fi.
        let ethernet = i.ethernetFailures == 0 && i.ethernetSince != i.refusedEthernet ? i.ethernet : nil
        guard let interface = ethernet ?? i.wifi else { return .stay(.noWifi, recheckAt: nil) }
        let next: Method = ethernet == nil ? .wifi : .ethernet
        if i.dead { return .reconnectNow(next, interface: interface) }
        if let last = i.lastDown, i.now < last + pathHysteresis {
            return .stay(.downTooSoon, recheckAt: last + pathHysteresis)
        }
        return .moveTo(next, interface: interface)
    }

    /// The Mac's Ethernet, a session's path, is gone (`pathGone`): to its Wi-Fi.
    private static func offEthernet(_ i: PathInput) -> PathPlan {
        // This device's own Wi-Fi went: nothing of the Mac's is nearer. (Checked first: a report stands for a dead one too.)
        guard !i.pathReported, let wifi = i.wifi else { return .stay(.lost, recheckAt: nil) }
        if i.dead { return i.ethernet == nil ? .reconnectNow(.wifi, interface: wifi) : .stay(.lost, recheckAt: nil) }
        if let last = i.lastDown, i.now < last + pathHysteresis { return .stay(.downTooSoon, recheckAt: last + pathHysteresis) }
        return .moveTo(.wifi, interface: wifi)
    }

    /// Up from the Mac's Wi-Fi to its Ethernet: the move, or why not yet and when to look again; nil while its row says none.
    private static func ethernetPlan(_ i: PathInput) -> PathPlan? {
        guard let interface = i.ethernet, let since = i.ethernetSince else { return nil }
        if since == i.refusedEthernet { return .stay(.ethernetRefused, recheckAt: nil) }
        let settled = max(since, i.lastDown ?? since, i.sessionSince ?? since) + cableSettle
        let afterUp = (i.lastUp ?? -.infinity) + pathHysteresis
        let afterMiss = i.ethernetFailures > 0 ? (i.lastEthernetMiss ?? -.infinity) + upWait(failures: i.ethernetFailures) : -.infinity
        let due = max(settled, afterUp, afterMiss)
        if i.now >= due { return .moveTo(.ethernet, interface: interface) }
        return .stay(due == settled ? .ethernetSettling : due == afterMiss ? .ethernetFailing : .ethernetTooSoon, recheckAt: due)
    }

    // MARK: After the background, and a Mac whose row stays listed (issue #69)

    // iOS takes away the mDNSResponder connection of an app it suspends (kDNSServiceErr_DefunctConnection,
    // -65569; Apple DTS): a browser made before then goes on listing what it listed then, or fails, and
    // nothing made one again but a relaunch of the app (#69, 2026-10-13: "close and restart the app on
    // my iPad before it would reconnect"). A Bonjour Sleep Proxy (an Apple TV, a HomePod) answers for a
    // sleeping Mac, so its row stays listed while nothing answers a dial, and no browse event comes when
    // the Mac wakes: the automatic reconnect dialled such a row twice, let each go after 5 s and waited
    // for good under "Reconnecting…".

    /// The waits before a browser that failed is made again, after 1, 2, 3… failures in a row.
    static let browserRetry: [Double] = [1, 2, 4, 8, 16, 30]
    /// A browser that ran this long before it failed counts as the first failure in a row.
    static let browserStable = 30.0
    /// How long a browser made again shows the results of the browser it replaced beside its own: the
    /// network's first word (`networkFirst`). Cached answers come in milliseconds, and a Mac on the
    /// LAN answers a query well within it, so a Mac that stays listed never leaves the rows, and the
    /// times its sightings keep (`NetworkSightings`, `PathSightings`, `directSince`) and the
    /// reconnect's count of dials of its listing (`redialRow`) are not reset by a rebuild. A Mac that
    /// went leaves this long after the rebuild.
    static let rebuildSettle = networkFirst

    /// The wait before a browser is made again after `failures` failures in a row: 1, 2, 4, 8, 16,
    /// then 30 s.
    static func browserRetryDelay(afterFailures failures: Int) -> Double {
        browserRetry[min(max(failures, 1), browserRetry.count) - 1]
    }

    /// Failures in a row once a browser made at `startedAt` fails at `now`, `previous` before it: one
    /// that ran `browserStable` or longer is the first.
    static func browserFailures(previous: Int, startedAt: Double, now: Double) -> Int {
        now - startedAt >= browserStable ? 1 : max(previous, 0) + 1
    }

    /// Whether to make a browser again now, or when to look again. At once on the app's return from
    /// the background (`cameForward`), failed or not: one made before the suspension may hold a
    /// connection iOS made defunct and has not said so yet. One that failed (`failedAt`, its
    /// `failures` in a row) once `browserRetryDelay` has passed since, and only in the foreground: one
    /// made in the background would be suspended with the app, and the return makes it anyway. One
    /// that runs is left alone.
    static func rebuildBrowser(failedAt: Double?, failures: Int, cameForward: Bool, foreground: Bool,
                               now: Double) -> (rebuild: Bool, recheckAt: Double?) {
        if cameForward { return (true, nil) }
        guard foreground, let failedAt else { return (false, nil) }
        let due = failedAt + browserRetryDelay(afterFailures: failures)
        return now >= due ? (true, nil) : (false, due)
    }

    // A Mac at home shown as Remote after about a day (asked for by mail, 2026-12-20): a network browser
    // NWBrowser left `.waiting` (any error but Local Network's PolicyDenied) was never made again, only a
    // failed one was; and the one made at the return from the background is made at willEnterForeground,
    // before the app is active and perhaps before Wi-Fi is back. Whether iOS ever moves such a browser to
    // `.ready` by itself is not known; if it does not, the Mac's row stays unlisted until Sill is relaunched.

    /// How long the network browser may wait (`.waiting`, any error but PolicyDenied) in the foreground
    /// before it counts as failed, and is made again after `browserRetryDelay` as a failed one is.
    static let browserWaitLimit = 5.0

    /// Whether a network browser waiting since `waitingSince` counts as failed now, or when to look again:
    /// `browserWaitLimit` after it began to wait, and at once when the app becomes active (`becameActive`),
    /// only in the foreground (one in the background is made again at the return anyway). One that does
    /// not wait (nil) is left alone.
    static func waitingBrowserFails(waitingSince: Double?, foreground: Bool, becameActive: Bool,
                                    now: Double) -> (fails: Bool, recheckAt: Double?) {
        guard foreground, let waitingSince else { return (false, nil) }
        if becameActive { return (true, nil) }
        let due = waitingSince + browserWaitLimit
        return now >= due ? (true, nil) : (false, due)
    }

    /// Whether the browser made at the return from the background (`madeAtReturn`, not yet looked at) is
    /// watched as a waiting one from the moment the app becomes active: it has not said it is ready by then
    /// (it may have been made before Wi-Fi was back), so unless it does within `browserWaitLimit` it counts as
    /// failed and is made again. Once per return. Not made again at once: its ready may be on its way.
    static func watchAtActive(madeAtReturn: Bool, ready: Bool) -> Bool {
        madeAtReturn && !ready
    }

    /// What a browser's rows are read from: while a browser made again settles (before `settleEnds`),
    /// its own results (`fresh`), then those of the browser it replaced (`kept`) whose names it does
    /// not list yet; after that, its own alone. A name in both is the new browser's.
    static func browserResults<R>(kept: [R], fresh: [R], name: (R) -> String, settleEnds: Double?, now: Double) -> [R] {
        guard let settleEnds, now < settleEnds else { return fresh }
        let listed = Set(fresh.map(name))
        return fresh + kept.filter { !listed.contains(name($0)) }
    }

    /// The waits between the automatic reconnect's dials of one listing of its Mac's row that do not
    /// connect, counted from the last dial's start: 5, 10, 20, then 30 s. A dial not ready in
    /// `reconnectDialWait` (StreamClient: 5 s) is let go, so the second follows the first at once.
    static let reconnectRetry: [Double] = [5, 10, 20, 30]
    /// After this many dials of a listing that did not connect, the status line says the Mac may be
    /// asleep (`reconnectLine`): about 20 s after the loss.
    static let reconnectQuietAfter = 3
    /// After this many the dials of that listing stop (about 4.6 minutes): each dial through a sleep
    /// proxy may wake the Mac (Wake on Demand; untested). The row listed afresh, the app's return
    /// from the background, or a tap starts again.
    static let reconnectDials = 12

    /// Whether the automatic reconnect dials its Mac's listed row now, or when to look again, after
    /// `failed` dials of this listing that did not connect, the last of them started at `lastDialAt`:
    /// the first at once; each next `reconnectRetry` after the last started; none after
    /// `reconnectDials`; none in the background, whose end looks again. Which row, and when a
    /// Direct row or a row after a goodbye `quit` may be taken at all, is `reconnectRow`'s.
    static func redialRow(failed: Int, lastDialAt: Double?, foreground: Bool, now: Double) -> (dial: Bool, recheckAt: Double?) {
        guard foreground, failed < reconnectDials else { return (false, nil) }
        guard failed > 0, let last = lastDialAt else { return (true, nil) }
        let due = last + reconnectRetry[min(failed, reconnectRetry.count) - 1]
        return now >= due ? (true, nil) : (false, due)
    }

    /// The status line while the automatic reconnect dials its Mac's listed row (`failed`: the dials
    /// of this listing that did not connect, a dial under way not counted): "Reconnecting to ‹Mac›…",
    /// after `reconnectQuietAfter` that the Mac may be asleep, through every later dial (VoiceOver
    /// hears it once), and after `reconnectDials` that the dials stopped, in the words the remote
    /// path's end uses.
    static func reconnectLine(mac: String, failed: Int, direct: Bool) -> String {
        if failed >= reconnectDials { return String(localized: "Stopped trying to reach \(mac). Tap it to try again.") }
        if failed >= reconnectQuietAfter {
            return String(localized: "\(mac) isn\u{2019}t answering. It may be asleep. Sill keeps trying, or tap it to try now.")
        }
        return direct ? String(localized: "Reconnecting to \(mac) directly\u{2026}") : String(localized: "Reconnecting to \(mac)\u{2026}")
    }

    /// What this device watched when a window list says nothing streams (`autoDesktop`).
    enum Watched: Equatable {
        /// Nothing: the connection's first list, or a pick that never started streaming.
        case nothing
        case desktop
        /// A window, and whether the list still has it.
        case window(listed: Bool)
    }

    /// What the device does about a window list that says nothing streams.
    enum AutoDesktop: Equatable {
        /// Asks for the Desktop now.
        case ask
        /// Asks for it once the closed window's wait has passed (two seconds and the worst recent round
        /// trip), unless the person picked or launched something meanwhile (StreamClient).
        case askAfterWait
        /// Asks for it again in this many seconds, when the spacing since the last automatic request
        /// ends: that request brought no stream that lasted (the Mac could not start the Desktop, the
        /// black screen of 2026-10-28, or stopped it within the spacing) and the person chose nothing
        /// since. One re-check, which StreamClient keeps and `autoDesktopRecheck` judges when it comes due.
        case askIn(Double)
        /// Nothing.
        case leave
    }

    /// The automatic Desktop requests are at least this far apart, so a Mac that cannot start the
    /// Desktop is not asked again and again.
    static let autoDesktopSpacing = 10.0

    /// A window list said nothing streams: the device starts on the Desktop, never on an empty panel.
    /// At once when it watched nothing; at once when it watched the Desktop and the Mac stopped it
    /// (ScreenCaptureKit stopped the capture, and the host selected nothing: issue #69; before, the
    /// Desktop came back only with the host's next window list, which a Mac left alone may never
    /// send); after the closed window's wait when a window it watched has left the list (a window can
    /// leave it for a second or two: a Space change, full screen); never when that window is still
    /// listed, a pick that failed, which is the person's to retry. Never within `autoDesktopSpacing` of
    /// the last automatic request (`sinceLastAuto`): within it, watching nothing or the Desktop, the
    /// device asks again once the spacing ends (`askIn`), when the person chose nothing since that
    /// request (`choseSinceLastAuto`: a pick, a launch, or a pick made again after a move). On
    /// 2026-10-28 the Mac could not start the Desktop the device asked for on its first list, its
    /// next lists came within the spacing, and nothing asked again: the panel stayed black until the
    /// person left. A clock set back waits the spacing, never longer.
    static func autoDesktop(watched: Watched, sinceLastAuto: Double, choseSinceLastAuto: Bool) -> AutoDesktop {
        let spaced = sinceLastAuto > autoDesktopSpacing
        switch watched {
        case .nothing, .desktop:
            if spaced { return .ask }
            return choseSinceLastAuto ? .leave : .askIn(min(autoDesktopSpacing, autoDesktopSpacing - sinceLastAuto))
        case .window(let listed):
            guard spaced else { return .leave }
            return listed ? .leave : .askAfterWait
        }
    }

    /// The re-check `askIn` set, come due: the Desktop again only while nothing streams still, the
    /// person chose nothing since it was set, and no other automatic request went out (each starts its
    /// own spacing, and its own re-check). So a Desktop that failed is asked for once more 10 s after,
    /// and a Mac that keeps failing every 10 s, never faster.
    static func autoDesktopRecheck(nothingStreams: Bool, choseSince: Bool, askedSince: Bool) -> Bool {
        nothingStreams && !choseSince && !askedSince
    }

    /// The memory after a state from `mac`: true moves it to the front, false removes it, nil (an
    /// older host) keeps the list; capped at `memoryCap`; an empty name changes nothing.
    static func remember(_ list: [String], mac: String, directWireless: Bool?) -> [String] {
        guard !mac.isEmpty, let on = directWireless else { return list }
        var next = list.filter { $0 != mac }
        if on { next.insert(mac, at: 0) }
        return Array(next.prefix(memoryCap))
    }

    // MARK: Saved Macs away from home (docs/remote-access-plan.md §7.3–7.4)

    /// A saved Mac that no browser lists shows as a Remote row once the network has had this long.
    static let remoteWait = 3.0
    /// After a session ends by itself, automatic remote dials stop this long after the loss.
    static let redialWindow = 120.0
    /// A failed automatic remote dial is tried again after 2, 4, 8, then every 10 s.
    static let remoteRetry: [Double] = [2, 4, 8, 10]

    /// The Remote rows: saved Macs that neither browser lists, in the order given, once the
    /// network has had its `networkFirst` seconds, or at once when Local Network access is denied
    /// (then they are the only route left).
    static func remoteRows(saved: [(macID: String, name: String)], listedIDs: Set<String>, now: Double,
                           searchingSince: Double, localNetworkDenied: Bool) -> [(macID: String, name: String)] {
        guard localNetworkDenied || now >= searchingSince + networkFirst else { return [] }
        return saved.filter { !listedIDs.contains($0.macID) }
    }

    /// Whether an automatic remote dial of a lost saved Mac is due now, or when to look again. Never
    /// while a network or Direct row lists it (the row takes it), never once `redialWindow` has
    /// passed. Due `remoteWait` after the loss (`directWait`, the wait an automatic reconnect gives
    /// a Direct row, for a Mac remembered with Direct Wireless on), and not within `networkGrace` of
    /// the network last listing it, the moment its row went (`NetworkSightings.leftAt`; a Mac the
    /// network listed moments ago is taken to be blinking, not gone) unless this device's path
    /// changed since the loss (it left home, or Wi‑Fi became cellular).
    static func remoteDialDue(listed: Bool, lostAt: Double, networkLeftAt: Double?, rememberedDirect: Bool,
                              pathChangedSinceLoss: Bool, now: Double) -> (dial: Bool, recheckAt: Double?) {
        guard !listed, now < lostAt + redialWindow else { return (false, nil) }
        var due = lostAt + (rememberedDirect ? directWait : remoteWait)
        if !pathChangedSinceLoss, let left = networkLeftAt { due = max(due, left + networkGrace) }
        return now >= due ? (true, nil) : (false, due)
    }

    /// The wait before the next automatic remote dial after `failures` failed ones.
    static func remoteRetryDelay(afterFailures failures: Int) -> Double {
        remoteRetry[min(max(failures, 1), remoteRetry.count) - 1]
    }

    // MARK: Pairing at home (docs/home-pairing-plan.md §7.3–7.5)

    /// A home door as its Bonjour TXT record's `p` says (HomeDoorTXT.Door, spelled here so that this
    /// file needs Foundation only; StreamClient maps it case for case): no `p` is a plain door,
    /// "0" a TLS door open to any device, anything else a TLS door for paired devices only.
    enum HomeDoor: Hashable { case plain, pairingRequired, open }

    /// A Bonjour result's TXT record as its row reads it (§7.3): the recognition tag (`r`, nil for
    /// none) and the home door (`p`). StreamClient.record(of:) reads it from the result's metadata,
    /// and a result whose metadata is not `.bonjour`, or whose record holds no entry, carries none
    /// (nil). A Sill with an identity always advertises `r` (HostIdentity.txtRecord), so its own
    /// record is never empty; a plain door without one (an older Sill.app, the CLI) registers none.
    struct RowRecord: Hashable {
        var tag: String?
        var door: HomeDoor
        /// The Mac's version of Sill (`v`, VersionTXT.shown, #496): nil from a Mac before 0.7.1, or a value not in its form.
        var version: String? = nil
        /// Where the Mac's Ethernet answers (`e`, EthernetTXT), as it is in the record: sealed for the devices paired with that
        /// Mac, under this record's tag.
        var ethernet: String? = nil
        /// The Mac asks its person before it pairs a device over the USB cable (`c`, CableTXT).
        var cableAsks = false
    }

    /// What a kept record belongs to (`rowRecords`): one browser's result for one service.
    /// `browser` is the browser that delivered it: StreamClient numbers each browser it makes, so one
    /// made again after the background or a failure (issue #69) is another browser, and the DEBUG
    /// harness's test rows, which no browser lists, take 0. `name` and `domain` are the service's
    /// Bonjour name and domain: a browser that lists a name in two domains has two results, and each
    /// row is read with the record of the result it is built from.
    struct RowRecordKey: Hashable {
        var browser: Int
        var name: String
        var domain: String
    }

    /// The record each result shown is read with: its own, else the last record that result
    /// (`RowRecordKey`: this browser, this name and domain) carried while its browser has listed it
    /// without a break, forgotten once it leaves the browser's results (`previous`: the records
    /// after the last look; `listed`: each result shown now, with its key and its own record).
    /// Noah's iPad, 2026-10-27, on the connect screen with the USB cable in: the Mac was listed on
    /// anpi0, en2 and en0 with its record (p=1); with the cable pulled the same result came back on
    /// en2 and en0, then on en0 alone, with no record at all, so its row was taken by its name
    /// alone and read as a plain door, "Update Sill" by the no-downgrade rule (`rowWord`), and a
    /// tap dialed nothing, and it stayed so. A record that comes replaces the kept one, whatever it
    /// says: it is the Mac's own word (a new tag, Require pairing turned off, `p` gone). A browser
    /// made again is a break: its own results are read with what it delivers itself, which a fresh
    /// browse resolves again (on the simulator a browser listed a new name only once its TXT record
    /// answered), and the results of the browser it replaced, shown beside them while it settles
    /// (`browserResults`), keep theirs only while they are shown. The replaced browser reported
    /// nothing once it was suspended (iOS may have made its connection defunct without a word), so
    /// a Mac whose registration went meanwhile, its name taken by another service with no record
    /// (an older Sill, the CLI), would otherwise have been read as that Mac by its old tag (the
    /// review of #232). So a row never gains a door that no record gave it: what is kept is a
    /// record this very browser delivered for that result, and a tap dials as that record says
    /// (`homeDial`: pinned to the saved Mac's key over TLS, never plain). A Mac that really went
    /// back to a plain door reads "Update Sill" again once its name is listed afresh: the browser's
    /// removal of the name (about a second after its Sill's goodbye) is the break, with no timer,
    /// and another Sill's registration comes after it. While one browser keeps listing a result
    /// without a break, though, a removal it never reported (a lost goodbye, a removal and a
    /// registration in one report) leaves whatever service now answers under that name read with
    /// the old record: as the Mac its tag names, whose Remote row is then hidden and whose
    /// automatic remote dial is held back while it is listed, dialed pinned, and marked newKey by a
    /// TLS answer with another key when no other row of that Mac is listed (`afterPinRefused`, as
    /// for a refused tag-named row). A result never listed with a record reads as a plain door, as
    /// before (`rowWord`, `homeDial`). A key listed twice is read by its first entry.
    static func rowRecords(_ previous: [RowRecordKey: RowRecord], listed: [(key: RowRecordKey, record: RowRecord?)]) -> [RowRecordKey: RowRecord] {
        var next: [RowRecordKey: RowRecord] = [:], seen = Set<RowRecordKey>()
        for item in listed where seen.insert(item.key).inserted {
            next[item.key] = item.record ?? previous[item.key]
        }
        return next
    }

    /// The saved Mac a network or Direct row is (§7.3): the one its TXT tag names (`tagged`, the
    /// tag this device resolved), else, for a row that carries no tag at all (`carriesTag` false),
    /// the saved Mac last reached under the row's Bonjour name (`saved`: each saved Mac's ID and that
    /// name, most recently used first), taken by name alone (`tagNamed` false). The automatic
    /// reconnect has always taken such a row as that Mac, dialed pinned to its key; a tap does the
    /// same (the security review, 2026-09-27: a tap dialed a tagless look-alike with any key, or in
    /// plain TCP in DEBUG, while its row read exactly like the paired Mac's). A host with an
    /// identity always advertises its tag (whatever Require pairing, Remote Access or its paired
    /// devices, HostIdentity.txtRecord), so a TLS row under a saved Mac's name without one is a
    /// stranger's until its key says otherwise: its pin then fails (-9808), and nothing of this
    /// device reaches it. The price: another Mac of the same name, reached only while the saved one
    /// is not listed, cannot be tapped until the saved one is forgotten.
    ///
    /// The tag and whether there is one come from the record the row is read with (`rowRecords`):
    /// its result's own, else the last one that result carried while its browser listed it.
    ///
    /// A row whose tag names no saved Mac is not one, by its name or otherwise (Noah, 2026-09-27:
    /// Sill for Mac 0.4.0 made the Mac a new key and a new recognition key, its row read the saved
    /// Mac's "Wi‑Fi", and a tap dialed the old key for ever). It is a Mac this device has not
    /// paired with (a Mac set up again, whose tag no saved record resolves), and a tap asks
    /// (`rowDoor`).
    static func rowMac(tagged: String?, carriesTag: Bool, name: String,
                       saved: [(macID: String, bonjourName: String?)]) -> (macID: String, tagNamed: Bool)? {
        if let tagged { return (tagged, true) }
        guard !carriesTag else { return nil }
        return saved.first { $0.bonjourName == name }.map { ($0.macID, false) }
    }

    /// Whether a row carries a tag that names no saved Mac under a saved Mac's Bonjour name: the
    /// Mac set up again with a new key (its tag is its new recognition key's), or a look-alike that
    /// made up a tag to shed the name rule (`rowMac`).
    static func otherTagUnderSavedName(tagged: String?, carriesTag: Bool, name: String,
                                       saved: [(macID: String, bonjourName: String?)]) -> Bool {
        tagged == nil && carriesTag && saved.contains { $0.bonjourName == name }
    }

    /// The door a row is dialed by: its record's, except that a row `otherTagUnderSavedName` on an
    /// open door (`p=0`) is dialed as one that requires pairing, so a tap asks and the Mac proves
    /// itself with its code. Any key there would hand a look-alike that took a saved Mac's name,
    /// and any tag, the session a tap meant for that Mac (the security review's finding again).
    static func rowDoor(_ door: HomeDoor, otherTagUnderSavedName: Bool) -> HomeDoor {
        otherTagUnderSavedName && door == .open ? .pairingRequired : door
    }

    /// The automatic reconnect's match for a network or Direct row (`reconnectIfListed`): the saved
    /// Mac it looks for (`savedID`) by the row's tag, else by the Bonjour name it was reached under;
    /// never a row whose tag names no saved Mac while it looks for a saved one (`rowMac`).
    static func reconnectMatches(savedID: String?, bonjourName: String?, rowMacID: String?, rowName: String,
                                 rowCarriesTag: Bool) -> Bool {
        if let savedID, let rowMacID { return rowMacID == savedID }
        if savedID != nil, rowCarriesTag { return false }
        return bonjourName == rowName
    }

    /// What a network or Direct row of a Mac at home ends in, and what VoiceOver says for it (§7.3).
    enum RowWord: Hashable {
        /// How the Mac is reachable (`method`), as before: a saved Mac on a TLS door, a plain door
        /// in a DEBUG build. Nil when its interfaces do not say.
        case method(Method?)
        /// Not saved (or it removed this device) and pairing is required: a tap asks, and the Mac
        /// shows a code.
        case notPaired
        /// Not saved, on an open door (`p=0`: the Mac's Require pairing is off): a tap connects
        /// without pairing, with any Mac key. "Not paired" too, so it never reads like a paired
        /// Mac's row (the security review, 2026-09-27: it read "Wi‑Fi" as the paired Mac's did).
        case openDoor
        /// The same over the USB cable: a tap asks, and the Mac pairs this device by itself. Its
        /// word is "Wired".
        case pairsOverCable
        /// No `p`: the Mac's Sill is from before pairing at home, and this build (a Release one, or
        /// one that has seen that Mac over TLS) dials no plain door. Nothing is dialed.
        case updateSill

        /// The word says how the device reaches the Mac ("Wired", "Wi‑Fi", "Direct"), so the Mac's version goes beside it
        /// (#496, VersionTXT.beside); never beside "Not paired" or "Update Sill".
        var saysRoute: Bool {
            switch self {
            case .method(let m): return m != nil
            case .pairsOverCable: return true
            case .notPaired, .openDoor, .updateSill: return false
            }
        }

        /// The word at the end of the row.
        var word: String? {
            switch self {
            case .method(let m): return m?.word
            case .notPaired, .openDoor: return String(localized: "Not paired")
            case .pairsOverCable: return Method.wired.word
            case .updateSill: return String(localized: "Update Sill")
            }
        }

        /// VoiceOver's label: "Mac mini, Wired", "Mac mini, not paired"; the name alone without a word.
        func label(name: String) -> String {
            if self == .notPaired || self == .openDoor { return String(localized: "\(name), not paired") }
            return word.map { "\(name), \($0)" } ?? name
        }

        /// VoiceOver's hint; `device` is this device's kind ("iPad"). A row that says how its Mac
        /// is reachable keeps the hint it had ("" but for a Direct row).
        func hint(name: String, device: String, direct: Bool) -> String {
            switch self {
            case .method: return direct ? String(localized: "Connects without a shared Wi\u{2011}Fi network") : ""
            case .notPaired: return String(localized: "Pairs with a code \(name) shows, then connects.")
            case .openDoor: return String(localized: "Connects without pairing: \(name) lets any device in.")
            case .pairsOverCable: return String(localized: "Pairs over the USB cable, then connects.")
            case .updateSill: return String(localized: "\(name)\u{2019}s Sill is too old for this \(device).")
            }
        }
    }

    /// A row's word (§7.3). `saved`: the row is a saved Mac (`rowMac`: its TXT tag named one, or,
    /// without a tag of a saved Mac's, its Bonjour name did); `revoked`: that Mac removed this device or refused
    /// its key (SavedMac.revoked); `newKey`: another key answered as that Mac (SavedMac.newKey), so
    /// it is paired again as a Mac never seen; `homeTLS`: this device has seen that Mac's home door speak TLS
    /// (SavedMac.homeTLS; false for an unsaved Mac); `debug`: a DEBUG build, the only kind that
    /// dials a plain door; `cable`: the row's wired interface carries only link-local addresses on
    /// this device (`carriesOnlyLinkLocal`), which counts only for a row that says Wired.
    static func rowWord(door: HomeDoor, saved: Bool, revoked: Bool, homeTLS: Bool, debug: Bool,
                        method: Method?, cable: Bool, newKey: Bool = false) -> RowWord {
        switch door {
        case .plain:
            // No downgrade: once a Mac was seen over TLS, a row of it without `p` is not dialed.
            return debug && !homeTLS ? .method(method) : .updateSill
        case .pairingRequired, .open:
            if saved && !revoked && !newKey { return .method(method) }
            if !saved && door == .open { return .openDoor }
            return method == .wired && cable ? .pairsOverCable : .notPaired
        }
    }

    /// What a connection to a Mac at home is (§7.4).
    enum HomeDial: Equatable {
        /// `sill/1`, pinned to the saved Mac's key; connected at its first window list.
        case pinned
        /// `sill/1` taking any Mac key: an unsaved Mac on an open door (`p=0`). Nothing is saved.
        case anyKey
        /// The ask (`sill-pair/1`, kind 19 "ask"): pinned to the saved key for a saved Mac that
        /// removed this device (only its trust in this device changed, so no look-alike can answer
        /// and a typed code goes only to the real Mac), else taking any key and remembering it.
        case ask(pinned: Bool)
        /// Plain TCP, as before pairing at home: a DEBUG build, a Mac never seen over TLS.
        case plain
        /// Nothing dialed: the Mac's Sill is too old for this build (`updateSillStatus`).
        case updateSill
        /// Nothing dialed: an automatic reconnect never asks; an ask is a tap's.
        case waitForTap
    }

    /// A tap on a row (`tap`), or an automatic reconnect of it, which follows the same table but
    /// never asks: a saved Mac that removed this device, and an unsaved one that requires pairing,
    /// wait for a tap. A saved Mac another key answered as (`newKey`) is asked with any key: its
    /// old key cannot answer any more, and the code the Mac shows is what proves it.
    static func homeDial(door: HomeDoor, saved: Bool, revoked: Bool, homeTLS: Bool, debug: Bool, tap: Bool,
                         newKey: Bool = false) -> HomeDial {
        switch door {
        case .plain:
            return debug && !homeTLS ? .plain : .updateSill
        case .pairingRequired, .open:
            if saved && newKey { return tap ? .ask(pinned: false) : .waitForTap }
            if saved { return revoked ? (tap ? .ask(pinned: true) : .waitForTap) : .pinned }
            if door == .open { return .anyKey }
            return tap ? .ask(pinned: false) : .waitForTap
        }
    }

    /// How the automatic reconnect ends at a row that waits for a tap (§7.6): it never asks, so an
    /// unsaved Mac whose door requires pairing (Require pairing turned on while this device was away
    /// or its end came without a goodbye, or a Mac whose Sill now pairs at home) and a saved one that
    /// removed this device would otherwise wait for a tap for ever under "…reconnects when it's
    /// back" (the security review, 2026-09-27). The reconnect ends there with the words the goodbye
    /// would have brought.
    enum ReconnectEnd: Equatable {
        /// "‹Mac› now asks devices to pair. Tap it to pair this ‹iPad›."
        case pairingRequired
        /// "‹Mac› removed this ‹iPad›. Tap it to pair again."
        case removed
        /// "‹Mac› has a new key since this ‹iPad› paired. Tap it to pair again."
        case newKey
    }

    /// Nil unless `dial` (the reconnect's `homeDial`, `tap` false) waits for a tap; `saved`: the
    /// row is a saved Mac (and so one that removed this device, the other way to wait).
    static func reconnectEnd(_ dial: HomeDial, saved: Bool, newKey: Bool = false) -> ReconnectEnd? {
        guard dial == .waitForTap else { return nil }
        return saved ? (newKey ? .newKey : .removed) : .pairingRequired
    }

    /// The status line after a tap that dialed nothing because the Mac's Sill is too old.
    static func updateSillStatus(mac: String) -> String {
        String(localized: "\(mac) runs an older Sill. Update Sill on the Mac to connect.")
    }

    /// Whether this device's connection runs over the USB cable to the Mac, as this device sees it
    /// (§7.5): what the ask's `cable: true` says. All of: the Mac's address is IPv6 link-local
    /// (IPv4 never counts, 169.254/16 included, as on the Mac) and scoped to a wired interface
    /// (the iPad saw the Mac on en2, 2026-09-25); it is none of this device's own addresses
    /// (another app here, listening on this device's own en2 address behind a look-alike row,
    /// would otherwise be "the Mac"); and that interface carries no address but link-local ones:
    /// the USB link to a Mac has only those, while a USB Ethernet adapter on the LAN, which iPadOS
    /// also types as wired Ethernet and whose row also says Wired, has the network's DHCP or SLAAC
    /// address, and a look-alike Mac on that LAN could otherwise be pinned without a code. So could
    /// an iPhone sharing its connection over USB, whose end carries 172.20.10.1. `mac` is the
    /// Mac's address (4 or 16 bytes); `scope` the interface it is scoped to; `own` this device's
    /// addresses (getifaddrs), each with its interface.
    static func onCable(mac: [UInt8], scope: Interface?, own: [(interface: String, address: [UInt8])]) -> CableCheck {
        guard mac.count == 16, isLinkLocal(mac) else {
            return CableCheck(cable: false, console: "cable: no, the Mac\u{2019}s address \(addressText(mac)) is not IPv6 link-local")
        }
        guard let scope else {
            return CableCheck(cable: false, console: "cable: no, the Mac\u{2019}s address names no interface")
        }
        guard scope.type == .wiredEthernet, !isPeerToPeer(scope.name) else {
            return CableCheck(cable: false, console: "cable: no, \(scope.name) is not wired Ethernet")
        }
        let m = unscoped(mac)
        guard !own.contains(where: { unscoped($0.address) == m }) else {
            return CableCheck(cable: false, console: "cable: no, \(addressText(mac)) is this device\u{2019}s own address")
        }
        let mine = own.filter { $0.interface == scope.name }.map(\.address)
        guard !mine.isEmpty else {
            return CableCheck(cable: false, console: "cable: no, \(scope.name) has no address")
        }
        if let routable = mine.first(where: { !isLinkLocal($0) }) {
            return CableCheck(cable: false, console: "cable: no, \(scope.name) has \(addressText(routable))")
        }
        return CableCheck(cable: true, console: "cable: yes, \(scope.name) carries only link-local addresses")
    }

    /// `onCable`'s answer, with what it read for the DEBUG console ("cable: yes, en2 carries only
    /// link-local addresses"; "cable: no, en3 has 10.128.0.52").
    struct CableCheck: Equatable {
        var cable: Bool
        var console: String
    }

    /// Whether `interface` carries addresses on this device and only link-local ones: a row that
    /// says Wired over such an interface pairs over the cable (`rowWord`'s `cable`); over a USB
    /// Ethernet adapter on the LAN it does not.
    static func carriesOnlyLinkLocal(_ interface: String, own: [(interface: String, address: [UInt8])]) -> Bool {
        let mine = own.filter { $0.interface == interface }.map(\.address)
        return !mine.isEmpty && mine.allSatisfy(isLinkLocal)
    }

    /// fe80::/10 or 169.254/16; anything but 4 or 16 bytes is not.
    static func isLinkLocal(_ a: [UInt8]) -> Bool {
        if a.count == 4 { return a[0] == 169 && a[1] == 254 }
        if a.count == 16 { return a[0] == 0xFE && a[1] & 0xC0 == 0x80 }
        return false
    }

    /// An IPv6 link-local address without the scope the kernel embeds in bytes 2–3 of the ones
    /// getifaddrs returns; any other address as it is.
    static func unscoped(_ a: [UInt8]) -> [UInt8] {
        guard a.count == 16, isLinkLocal(a) else { return a }
        var b = a
        b[2] = 0; b[3] = 0
        return b
    }

    /// "10.128.0.52", "fe80::1c0f:2a:6e1:9b3": for the console only.
    static func addressText(_ a: [UInt8]) -> String {
        var buffer = [CChar](repeating: 0, count: 64)
        if a.count == 4 {
            var v4 = in_addr()
            withUnsafeMutableBytes(of: &v4) { $0.copyBytes(from: a) }
            return inet_ntop(AF_INET, &v4, &buffer, socklen_t(buffer.count)).map { String(cString: $0) } ?? "?"
        }
        guard a.count == 16 else { return "?" }
        var v6 = in6_addr()
        withUnsafeMutableBytes(of: &v6) { $0.copyBytes(from: unscoped(a)) }
        return inet_ntop(AF_INET6, &v6, &buffer, socklen_t(buffer.count)).map { String(cString: $0) } ?? "?"
    }

    // MARK: Sessions and pairing at home over TLS (docs/home-pairing-plan.md §7.2, §7.5–7.7)

    /// What a session at home trusts, which decides how every connection it opens is dialed (§7.2):
    /// its first, and each move's (from AWDL, up to the cable, down to Wi-Fi, a reconnect over the
    /// cable), so no hop of the session ever lands on another key.
    enum HomeTrust: Equatable {
        /// A plain door (`homeDial`'s `.plain`: a DEBUG build, a Mac never seen with `p`): no TLS.
        case plain
        /// A saved Mac: every connection `sill/1`, pinned to its key.
        case saved(pin: Data)
        /// An unsaved Mac on an open door (`p=0`): the session's first connection takes any key,
        /// and every later one pins the key that one saw (`seen`), its automatic reconnect's too
        /// (`reconnectTrust`).
        case open(seen: Data?)

        /// The session speaks TLS: connected at its first window list, not at `.ready`, since with
        /// TLS 1.3 a connection is ready before the Mac has judged this device's key.
        var tls: Bool { self != .plain }
    }

    /// What a new connection of a session checks the Mac's key against (`pin`).
    enum Pin: Equatable {
        /// Plain TCP: no key at all.
        case plainTCP
        /// Any P-256 key.
        case anyKey
        /// This key only.
        case key(Data)
    }

    /// The pin of the session's next connection.
    static func pin(_ trust: HomeTrust) -> Pin {
        switch trust {
        case .plain: return .plainTCP
        case .saved(let pin): return .key(pin)
        case .open(let seen?): return .key(seen)
        case .open(nil): return .anyKey
        }
    }

    /// The session a tap starts (§7.4), and the automatic reconnect's but at an open door
    /// (`reconnectTrust`): the trust `homeDial`'s answer gives it; nil when that answer dials no
    /// session (the ask, a Mac too old for this build, a reconnect that waits for a tap) or a saved
    /// Mac's pin cannot be read.
    static func sessionTrust(_ dial: HomeDial, savedPin: Data?) -> HomeTrust? {
        switch dial {
        case .pinned: return savedPin.map { .saved(pin: $0) }
        case .anyKey: return .open(seen: nil)
        case .plain: return .plain
        case .ask, .updateSill, .waitForTap: return nil
        }
    }

    /// The session the automatic reconnect starts at a row (§7.4): `sessionTrust`'s, except at an
    /// unsaved Mac on an open door (`homeDial`'s `.anyKey`), which it dials pinned to the key its
    /// lost session saw (`seen`, `reconnectKey`). With any key there the session, and with it what
    /// this device types and its clipboard, went with no tap to whatever took the lost Mac's
    /// Bonjour name with `p=0` (the security scan's finding 3, 2026-10-29): the reconnect finds an
    /// unsaved Mac by its name alone, and anyone on the network can advertise any name and any `p`.
    /// Another key answering ends the reconnect (`homeEnd`'s `.otherKey`), and a tap connects with
    /// any key, as a tap on an open door always has. A lost session that never saw a key (a tap's
    /// dial that ended before its handshake) is reconnected pinned to the key this device's last
    /// session under that name saw (`reconnectKey`'s `earlier`), and with none, as that tap was,
    /// with any key. A saved Mac, pinned to its saved key, is unchanged. Nor is a plain door (no
    /// `p`) under the name dialed once the lost session saw a key (`homeDial`'s `.plain`, a DEBUG
    /// build's: Release dials none): with no key to check, whatever advertised the name without `p`
    /// got the session, as a tap of a DEBUG build's would (the review of #255, 2026-10-29). The
    /// reconnect looks past it, as Release does, and a tap still dials it.
    static func reconnectTrust(_ dial: HomeDial, savedPin: Data?, seen: Data?) -> HomeTrust? {
        if dial == .anyKey, let seen { return .open(seen: seen) }
        if dial == .plain, seen != nil { return nil }
        return sessionTrust(dial, savedPin: savedPin)
    }

    /// The key a lost session at home saw, which its automatic reconnect pins (`reconnectTrust`): an
    /// open session's, once its first connection was ready (`trust(_:readyWith:)`). An open one that
    /// never saw a key (a tap's dial that ended before its handshake) takes `earlier`, the key this
    /// device's last session under that Bonjour name saw (StreamClient's `openKeys`): a tap clears the
    /// reconnect and dials any key, so one tap that did not connect, as the reconnect's own words
    /// invite while the Mac is away ("…Sill keeps trying, or tap it to try now."), left a reconnect
    /// that took any key under that name (the review of #255, 2026-10-29). Nil for any other: a saved
    /// Mac's (its reconnect pinned to its saved key), a plain door's, a remote session's (no home
    /// trust), and an open one that never saw a key under a name no session of this device saw one.
    static func reconnectKey(lost trust: HomeTrust?, earlier: Data? = nil) -> Data? {
        if case .open(nil) = trust { return earlier }
        if case .open(let seen?) = trust { return seen }
        return nil
    }

    /// The trust once the session's first connection is ready: an open session keeps the key that
    /// connection saw for the rest of the session. Any other trust, and an open session that has
    /// seen a key already, is unchanged.
    static func trust(_ trust: HomeTrust, readyWith fingerprint: Data?) -> HomeTrust {
        if case .open(nil) = trust, let fingerprint { return .open(seen: fingerprint) }
        return trust
    }

    /// How a session at home ended (§7.6), from its trust, the goodbye the Mac sent (Goodbye's
    /// `reason`: "removed", "pairingRequired"…) and the TLS status its end carried.
    enum HomeEnd: Equatable {
        /// The Mac removed this device: goodbye `removed`, or a saved Mac's key refused right after
        /// `.ready` (-9825, -9829). The saved Mac is revoked, nothing reconnects, and a tap asks.
        case removed
        /// Require pairing turned on while this unpaired device was connected: goodbye
        /// `pairingRequired`, or an open session's key refused (its TXT record was stale). Nothing
        /// reconnects; the row reads Not paired once the Mac's new record arrives.
        case pairingRequired
        /// Another key answered as the saved Mac (-9808: this device's pin refused it): the other
        /// rows its tag names are dialed, pinned, before any words; never a plain retry. With none
        /// left the Mac is paired again (`afterPinRefused`: SavedMac.newKey, a tap asks).
        case wrongKey
        /// Another key answered the automatic reconnect of an unsaved Mac on an open door, pinned to
        /// the key its lost session saw (-9808, `reconnectTrust`): another Mac under its Bonjour
        /// name, or the same Mac with a new key, which this device cannot tell apart. The reconnect
        /// ends with its words (`HomeCopy.otherKey`), the row reads Not paired as before, and a tap
        /// connects with any key.
        case otherKey
        /// Anything else: the words and the reconnect as before.
        case other
    }

    /// The Mac refused this device's key (-9825), or its certificate (-9829).
    static let keyRefused: Set<Int32> = [-9825, -9829]
    /// This device's pin refused the Mac's key.
    static let pinRefused: Int32 = -9808

    /// Whether a saved Mac's session that broke off at home may have been this device's key refused, the refusal lost
    /// (2026-12-26). With TLS 1.3 the device is ready, and its hello on its way, before the Mac has judged the key; the Mac then
    /// closes with that hello unread, which macOS answers with a reset, and a reset takes the refusal (-9825) that came just
    /// before it along: in five of six tries on one Mac the device heard "Broken pipe" and dialed for ever, a tap too, where it
    /// should have said that the Mac removed it. So: the pinned key answered (`ready`), then a reset, before the Mac said
    /// anything (`listed`: its window list came). It is asked for with a connection that says nothing (`askWhyReset`), whose
    /// refusal nothing can overtake, and never guessed: a network filter resets connections as well. At most once in
    /// `refusalAskGap`, since the Mac backs off from a device it refuses again and again.
    static func mayBeRefusal(trust: HomeTrust?, goodbye: String?, posix: Int32?, ready: Bool, listed: Bool,
                             sinceAsked: TimeInterval?) -> Bool {
        guard case .saved = trust, goodbye == nil, ready, !listed, let posix, resets.contains(posix) else { return false }
        return sinceAsked.map { $0 >= refusalAskGap } ?? true
    }

    /// How the other end's reset reads here: on a send (EPIPE), on a read (ECONNRESET), or on both (ECONNABORTED).
    static let resets: Set<Int32> = [EPIPE, ECONNRESET, ECONNABORTED]
    static let refusalAskGap: TimeInterval = 30
    /// How long the silent connection listens once it is ready: the refusal takes one round trip.
    static let refusalAskWait: TimeInterval = 1.5

    static func homeEnd(trust: HomeTrust?, goodbye: String?, tls: Int32?) -> HomeEnd {
        guard let trust, trust.tls else { return .other }   // a remote session, or a plain door (no keys)
        if goodbye == "removed" { return .removed }
        if goodbye == "pairingRequired" { return .pairingRequired }
        guard goodbye == nil, let tls else { return .other }
        switch trust {
        case .saved:
            if keyRefused.contains(tls) { return .removed }
            return tls == pinRefused ? .wrongKey : .other
        case .open(let seen):
            if seen != nil, tls == pinRefused { return .otherKey }
            return keyRefused.contains(tls) ? .pairingRequired : .other
        case .plain:
            return .other
        }
    }

    /// After a pinned dial of a saved Mac failed its pin (-9808): the next row to dial, pinned,
    /// among the rows its TXT tag names (`rows`: each row's id and the saved Mac its tag named), in
    /// the connect screen's order, leaving out those tried; nil once none is left (§7.6). A stranger
    /// replaying the Mac's tag makes a row that looks like it, so the words that tell the user to
    /// forget the Mac wait until every such row has failed.
    static func nextPinnedRow(macID: String, tried: [String], rows: [(id: String, macID: String?)]) -> String? {
        rows.first { $0.macID == macID && !tried.contains($0.id) }?.id
    }

    /// What a pinned dial of a saved Mac does once this device's pin refused the key that answered
    /// (-9808, the session's or the pinned ask's; Noah, 2026-09-27): the next row its tag names
    /// (`nextPinnedRow`) first; with none left, the Mac is paired again (`newKey`: SavedMac.newKey
    /// set, "‹Mac› has a new key since this ‹iPad› paired. Tap it to pair again.", no automatic
    /// reconnect, and a tap asks with any key, the Mac proving itself with its code), except that
    /// the automatic reconnect's row taken by its Bonjour name alone (`tagNamed` false, not
    /// `tapped`) is only skipped from then on: nobody chose it, and a stranger's tagless row under
    /// the saved Mac's name must not unpair the real one. The words never end a dial that came to
    /// nothing: before, a pin refused on a Bonjour row's connection was never reported, and the
    /// tap's "Connecting to ‹Mac›…" stayed for good.
    enum PinRefusedNext: Equatable {
        case nextRow(String)
        case newKey
        case skipRow
    }

    static func afterPinRefused(macID: String, tried: [String], rows: [(id: String, macID: String?)],
                                tagNamed: Bool, tapped: Bool) -> PinRefusedNext {
        if let next = nextPinnedRow(macID: macID, tried: tried, rows: rows) { return .nextRow(next) }
        return tagNamed || tapped ? .newKey : .skipRow
    }

    /// How long a dial that is not the automatic reconnect's (a tap's, the session after a pairing)
    /// may take to its first window list before it ends with `HomeCopy.noAnswer`'s words, so
    /// "Connecting to ‹Mac›…" never stays: 10 s, as a remote dial's first list. The automatic
    /// reconnect's own dial keeps its 5 s (StreamClient.reconnectDialWait) and looks again.
    static let tapDialDeadline: Double = 10

    /// What the device makes of the Mac's answer to its ask (kind 20, §7.5).
    enum AskAnswer: Equatable {
        /// Paired by itself over the USB cable: an ok without a proof, `method` "cable", to an ask
        /// that said `cable: true`, naming the key this connection saw (its Mac ID), with a 32-byte
        /// recognition key. Nothing else ever pairs without a proof.
        case pairedOverCable
        /// The Mac shows its code now: the home card, to scan it or type it.
        case shown
        /// The Mac showed no code by itself: choose Pair iPhone or iPad… on the Mac.
        case openOnMac
        /// The Mac is locked.
        case locked
        /// Busy: one silent retry, after this many seconds.
        case busy(Double)
        /// Any other refusal, or a reason this build does not know: as `openOnMac`.
        case refused
        /// An ok this device does not take (no cable claimed, a proof it cannot check, another Mac
        /// ID, no recognition key): nothing is saved ("Pairing didn't finish…").
        case invalid
    }

    static func askAnswer(ok: Bool, method: String?, hasProof: Bool, reason: String?, retryAfter: Double?,
                          askedCable: Bool, macIDMatches: Bool, recognitionKeyBytes: Int?) -> AskAnswer {
        if ok {
            guard method == "cable", askedCable, !hasProof, macIDMatches, recognitionKeyBytes == 32 else { return .invalid }
            return .pairedOverCable
        }
        switch reason {
        case "shown"?: return .shown
        case "openOnMac"?: return .openOnMac
        case "locked"?: return .locked
        case "busy"?: return .busy(min(max(retryAfter ?? 1, 0.2), 10))
        default: return .refused
        }
    }

    /// What the home card says for a proof the Mac refused (kind 20's `reason`, §7.7). The words
    /// follow what the Mac does next (AskLimits, PairingWindow.closedReason): a window the Mac's
    /// user cancelled, or one five wrong codes stopped, keeps this device quiet for 10 minutes, so a
    /// tap alone would get no new code, and those words send the person to the Sill menu on the Mac
    /// first ("stopped"; "closed", which is also a code another device used, where the menu's way
    /// works as well). A window that ran out quiets nobody, so "tap it for a new one" holds
    /// ("expired"). Anything else ("busy" a second time, or a reason this build does not know that
    /// came without the Mac's own words) reads as "closed".
    enum HomeRefusal: Equatable {
        case wrongCode(triesLeft: Int)
        case stopped
        case expired
        case closed
    }

    static func homeRefusal(reason: String?, triesLeft: Int?) -> HomeRefusal {
        switch reason {
        case "code"?: return .wrongCode(triesLeft: max(0, triesLeft ?? 0))
        case "stopped"?: return .stopped
        case "expired"?: return .expired
        default: return .closed
        }
    }

    /// Where a pairing link goes at home (§7.5): nil for the connection the ask reached, when the
    /// link's key is the one that connection saw (`askedKey`); else every home row with `p`, in the
    /// connect screen's order, each to be dialed pinned to the link's key, one at a time (the Mac
    /// whose code it is answers; a look-alike that answered the ask cannot), leaving out the asked
    /// row, whose key is known to be another. None answering, the link's own addresses follow (the
    /// caller's). `rows`: each row's id and door.
    static func linkRows(linkKey: Data, askedKey: Data?, askedRow: String?, rows: [(id: String, door: HomeDoor)]) -> [String]? {
        if let askedKey, askedKey == linkKey { return nil }
        return rows.filter { $0.door != .plain && !(askedKey != nil && $0.id == askedRow) }.map(\.id)
    }

    /// Pair This iPad…'s line over a session at home that speaks TLS (§7.5), from the Mac's answer to
    /// the ask the overlay makes on its own pairing connection (`answer`; nil when nothing answered):
    /// a code is showing only when the Mac says so ("shown"). Kind 21 on the session asked the same,
    /// but its answer never came back, and the overlay said a code was showing when the ask rule had
    /// opened none (the security review, 2026-09-27). Any other answer, a second "busy" and an ok
    /// this device does not take (it never claims the cable here) included, sends the person to the
    /// Mac's menu, as `openOnMac` does; "locked" says to unlock the Mac first.
    static func overlayLine(_ answer: AskAnswer?, mac: String, device: String) -> String {
        switch answer {
        case .shown?: return HomeCopy.overlayShowing(mac: mac)
        case .locked?: return HomeCopy.overlayLocked(mac: mac, device: device)
        case nil: return HomeCopy.noAnswerOverStream(mac: mac)
        case .openOnMac?, .refused?, .busy?, .invalid?, .pairedOverCable?: return HomeCopy.overlayOpenOnMac(mac: mac)
        }
    }

    /// Whether a kind 18 whose signature checked, signed by `signer`, speaks for this session's Mac
    /// (§7.6): only when that is the key the connection it came on showed in its TLS handshake
    /// (`connectionKey`; nil on a plain connection). Only then may it name the session's Mac, make
    /// the panel say "Paired", or refresh or rename a saved Mac. Its signature alone proves only
    /// that the Mac signed it once: a Mac hands its kind 18 to every session (an open door's
    /// included, and in plaintext at a plain door), so another Mac can replay it on a connection of
    /// its own (the security review, 2026-09-27).
    static func macInfoNamesSession(signer: Data, connectionKey: Data?) -> Bool {
        connectionKey == signer
    }

    /// Whether goodbye "removed" (or a saved Mac's key refused right after `.ready`) revokes the
    /// saved Mac whose key is `savedKey` (§7.6): only from a session that Mac's own key answered, a
    /// remote one (always pinned to it) or one at home whose connections are pinned to it
    /// (`pin(trust)`). Never from a plain session, which has no key, nor from an open one that saw
    /// another key: a look-alike's goodbye must not revoke the real Mac.
    static func removalRevokes(remote: Bool, trust: HomeTrust?, savedKey: Data?) -> Bool {
        guard let savedKey else { return false }
        if remote { return true }
        guard let trust else { return false }
        return pin(trust) == .key(savedKey)
    }

    /// The Settings panel's last group, Away from home (§7.6): "Paired" for a Mac this device saved,
    /// with how it is reached from afar under it; else Pair This iPad… wherever a pairing can start.
    enum AwayFromHome: Equatable {
        /// This device saved this Mac (its kind 18 verified against the saved key): "Paired".
        case paired(PairedReach)
        /// Not saved: Pair This iPad…. `atHome`: over a session at home that speaks TLS, which
        /// pairs at that session's own door whatever the Mac's Remote Access says (such a session
        /// is unpaired only while the Mac lets any device in: Require pairing off); otherwise over
        /// a plain one, through the remote door, which needs Remote Access on.
        case pairThisDevice(atHome: Bool)
        /// Not saved, over a plain session, with Remote Access off: nothing to pair with; how to
        /// turn it on.
        case turnOnRemoteAccess

        /// What the footnote under "Paired" says.
        enum PairedReach: Equatable {
            /// This session came through the remote door: "Connected through Tailscale."
            case connected
            /// "Away from home, Sill reaches Mac mini through Tailscale (…)."
            case reaches
            /// Remote Access is off on the Mac: how to turn it on (a Mac paired at home).
            case turnOnRemoteAccess
        }
    }

    /// `saved`: this session's Mac is one this device saved; `remoteSession`: the session came
    /// through the remote door; `remoteAccess`: the Mac's kind 18 says Remote Access is on;
    /// `tlsAtHome`: the session runs at home over TLS.
    static func awayFromHome(saved: Bool, remoteSession: Bool, remoteAccess: Bool, tlsAtHome: Bool) -> AwayFromHome {
        if saved { return .paired(remoteSession ? .connected : remoteAccess ? .reaches : .turnOnRemoteAccess) }
        if tlsAtHome && !remoteSession { return .pairThisDevice(atHome: true) }
        return remoteAccess ? .pairThisDevice(atHome: false) : .turnOnRemoteAccess
    }

    /// The connect screen's words for pairing and sessions at home (§7.7). `mac` is what the row
    /// calls the Mac; `device` this device's kind ("iPad").
    enum HomeCopy {
        static func pairing(mac: String, cable: Bool) -> String {
            cable ? String(localized: "Pairing with \(mac) over the cable\u{2026}") : String(localized: "Pairing with \(mac)\u{2026}")
        }
        static func pairedOverCable(mac: String) -> String { String(localized: "Paired with \(mac) over the cable.") }
        /// The status line while the home card is up, and the card's scan line.
        static func showing(mac: String, device: String) -> String { String(localized: "\(mac) is showing a code. Point this \(device) at it.") }
        /// The home card (§7.7): its title, a heading; its typed path's line, which is also the
        /// line it collapses to while the code has the keyboard; the viewfinder's caption, and
        /// what VoiceOver says for the viewfinder.
        static func cardTitle(mac: String) -> String { String(localized: "Pair with \(mac)") }
        static func typeCode(mac: String) -> String { String(localized: "Type the code \(mac) shows.") }
        /// Under the typed path's line while the code field is not being typed in (#502, #515): a Mac nobody can
        /// see shows its code only to the cable or to Screen Sharing with the Mac's switch on.
        static func cantSeeScreen(mac: String, device: String) -> String {
            String(localized: "Can\u{2019}t see \(mac)\u{2019}s screen? Connect this \(device) to it with a cable, or turn on Show the pairing window to screen sharing in Sill\u{2019}s Settings \u{203A} Devices on the Mac.")
        }
        static func viewfinderCaption(mac: String) -> String { String(localized: "Point at the code on \(mac)") }
        static func viewfinderLabel(mac: String) -> String { String(localized: "Camera. Point it at the code on \(mac).") }
        /// Pair This iPad… over a session at home that needs no pairing (the Settings panel's
        /// footnote, `AwayFromHome.pairThisDevice(atHome: true)`).
        static func pairThisDeviceAtHome(mac: String, device: String) -> String {
            String(localized: "\(mac) lets devices connect without pairing. Pair this \(device) once to keep connecting if that changes, and to reach \(mac) away from home while Remote Access is on. \(mac) shows a code; scan it with this \(device).")
        }
        /// Pair This iPad…'s errors over a stream at home, where no row can be tapped: the Mac
        /// could not prove it knows the code; nothing answered the pairing connection. (A refused
        /// code says what the remote path's does: choose Pair iPhone or iPad… on the Mac.)
        static func proofFailedOverStream(mac: String) -> String {
            String(localized: "Pairing didn\u{2019}t finish: \(mac) couldn\u{2019}t show it knows the code.")
        }
        static func noAnswerOverStream(mac: String) -> String { String(localized: "\(mac) didn\u{2019}t answer. Try again.") }
        /// Pair This iPad…'s line under its title over a session at home that speaks TLS, from the
        /// Mac's answer to its ask (`overlayLine`): asking; a code showing; none shown by itself;
        /// the Mac locked. Never "Tap": over a stream there is no row.
        static func overlayAsking(mac: String) -> String { String(localized: "Asking \(mac) for a code\u{2026}") }
        static func overlayShowing(mac: String) -> String { String(localized: "\(mac) is showing a code now.") }
        static func overlayOpenOnMac(mac: String) -> String {
            String(localized: "\(mac) didn\u{2019}t show a code by itself. On the Mac, choose Pair iPhone or iPad\u{2026} in the Sill menu.")
        }
        static func overlayLocked(mac: String, device: String) -> String {
            String(localized: "Unlock \(mac), then choose Pair This \(device)\u{2026} again.")
        }
        static func openOnMac(mac: String) -> String {
            String(localized: "\(mac) didn\u{2019}t show a code. On the Mac, choose Pair iPhone or iPad\u{2026} in the Sill menu, then tap \(mac) again.")
        }
        static func locked(mac: String) -> String { String(localized: "Unlock \(mac), then tap it again.") }
        static func removed(mac: String, device: String) -> String { String(localized: "\(mac) removed this \(device). Tap it to pair again.") }
        /// Another key answered as the saved Mac and no other row of it was left (`afterPinRefused`).
        static func newKey(mac: String, device: String) -> String {
            String(localized: "\(mac) has a new key since this \(device) paired. Tap it to pair again.")
        }
        static func pairingRequired(mac: String, device: String) -> String {
            String(localized: "\(mac) now asks devices to pair. Tap it to pair this \(device).")
        }
        /// Another key answered the automatic reconnect of a Mac this device was connected to
        /// without pairing (`HomeEnd.otherKey`).
        static func otherKey(mac: String, device: String) -> String {
            String(localized: "\(mac) answered with another key, so this \(device) didn\u{2019}t reconnect. Tap it to connect.")
        }
        /// The home card's errors, under its field or in its place (`homeRefusal`). After a stop
        /// or a closed code the Mac keeps this device quiet (a cancel on the Mac, a stop), so the
        /// words send the person to its menu first; after an expiry a tap is enough.
        static func stopped(mac: String) -> String {
            String(localized: "\(mac) stopped pairing after too many wrong codes. On the Mac, choose Pair iPhone or iPad\u{2026} in the Sill menu, then tap \(mac) again.")
        }
        static func expired(mac: String) -> String { String(localized: "That code expired. Tap \(mac) for a new one.") }
        static func closed(mac: String) -> String {
            String(localized: "That code no longer works. On the Mac, choose Pair iPhone or iPad\u{2026} in the Sill menu, then tap \(mac) again.")
        }
        static func proofFailed(mac: String) -> String {
            String(localized: "Pairing didn\u{2019}t finish: \(mac) couldn\u{2019}t show it knows the code. Tap it to try again.")
        }
        /// Nothing answered the ask or a proof at the row (it went, or Sill quit meanwhile).
        static func noAnswer(mac: String) -> String { String(localized: "\(mac) didn\u{2019}t answer. Check that Sill is open on it, then tap it again.") }
    }
}

