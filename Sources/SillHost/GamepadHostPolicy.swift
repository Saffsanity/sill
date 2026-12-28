import Foundation
import StreamProtocol

/// The Mac's rules for devices' game controllers (kind 55, Gamepad.swift; docs/game-controller-plan.md §7.2): which
/// controller is which player, when a state counts, what a game's controller reads after it, and what each device
/// and the log are told. Pure: it decides, PadHub runs it on `sill.pad` and VirtualPads makes the controllers.
///
/// 1. **Taken:** a device's states and lists count only while the Mac's Use iPhone and iPad controllers is on, this
///    build can make a controller, the session is paired now, and the Mac reads unlocked. Otherwise they are
///    dropped and counted, and the device's status says why (`status`).
/// 2. **Players:** up to four on the Mac, each a (paired key, slot), in the order they came; a fifth's device hears
///    `full`. A player stays for as long as its device is connected (Noah, 2026-12-24, whose game saw its controller come and
///    go: "First it says in Xbox one controller is connected, and then it says it's disconnected"): one whose slot leaves its
///    device's list (Touch Controller off, a controller unplugged) is let go and kept `away`, and is the same controller to the
///    game when a controller comes back to that slot, on whichever connection of its device's: one that moved, or came back
///    within `grace`, with its switches off says nothing there. A player goes when its device's pairing goes, the switch goes off,
///    or another user is on the Mac's screen; when its session ends and no session of the same key comes back
///    within `grace` (a move or a quick reconnect keeps the player, and the game sees no disconnect); and an `away` one when
///    four are there and a fifth controller wants its place. A device with Combine Controllers on (`PadList.combined`) has one
///    player, the first it had: turned on once a person has played with any of them, a game may be running, so the others are let go and
///    kept `away` as well, and no game sees a controller disconnect; before that they go at once, and a game started later sees one.
/// 3. **The watchdog:** a player holding anything with no state for `quiet` goes neutral, with one line. Only silence this Mac
///    listened to counts: when the clock itself stood still (`stall`: the Mac busy, Sill not run), the states of that time are
///    waiting to be read, and a held button stays held. Such a look counts as one that came in time (`look`), so on a Mac so
///    busy that every one is late, silence still ends in the button let go, after ten of them.
/// 4. **Taps:** a `tapped` button makes a down report, then an up, before the state's own report.
/// 5. **The lock:** a locked screen lets every player go (neutral) and keeps them; off console removes them. The
///    next state after the unlock counts.
/// 6. **Rates:** at most `maxStatesPerSecond` type 1s and `maxListsPerSecond` type 2s a second per session; the
///    rest dropped and counted, the session kept.
package struct GamepadHostPolicy: Sendable {
    package typealias Session = ObjectIdentifier

    /// The Mac's screen as the lock reads it (LockPolicy.Reading's three cases, kept here so the rule is checked on
    /// its own).
    package enum Lock: Equatable, Sendable { case unlocked, screenLocked, offConsole }

    /// What the Mac knows of one connected session, pushed at each change.
    package struct Peer: Equatable, Sendable {
        /// Its device's name for the log, already one clean line.
        package var name: String
        /// Its key is on the trust list now (StreamCoordinator.sessionPaired).
        package var paired: Bool
        /// Its key's fingerprint: what a player is kept by across a move or a reconnect. Nil for a session with no
        /// key (the CLI's plain door), which is never paired.
        package var key: String?
        /// Its hello said `gamepads` 1: it reads type 4.
        package var takes: Bool

        package init(name: String, paired: Bool, key: String?, takes: Bool) {
            self.name = name; self.paired = paired; self.key = key; self.takes = takes
        }
    }

    /// The Mac's own side, pushed at each change.
    package struct Mac: Equatable, Sendable {
        /// Use iPhone and iPad controllers (HostConfig.deviceControllers).
        package var on = false
        /// This build can make a controller (VirtualPads.available: the entitlement, or a test host's log).
        package var canMake = false
        package var lock = Lock.unlocked
        package init(on: Bool = false, canMake: Bool = false, lock: Lock = .unlocked) {
            self.on = on; self.canMake = canMake; self.lock = lock
        }
    }

    /// One player: a device's controller made a game controller on the Mac.
    package struct Player: Equatable, Sendable {
        /// 1–4.
        package let number: Int
        /// The paired key and the device's slot it belongs to.
        package let key: String
        package fileprivate(set) var slot: UInt8
        /// The session it now plays through; nil while its session is gone (the grace).
        package var session: Session?
        /// Its device's name and its controller's, for the lines.
        package var device: String
        package var name: String
        /// What the game's controller reads now.
        package var state: PadState
        /// When its last state came (`now`'s clock).
        package var heardAt: Double
        /// Since when its session has been gone.
        package var goneAt: Double?
        /// The watchdog let it go and said so; a state clears it.
        package var quieted = false
        /// Its controller is not on its device's list now: let go, and kept for when one is again.
        package var away = false
        /// Something on it was pressed or moved since it was made: a game may be played with it.
        package var used = false
    }

    /// What PadHub does after a decision, in order.
    package enum Effect: Equatable, Sendable {
        /// Make the game controller of player `number`.
        case make(Int)
        /// The game controller of player `number` reads `state` (a report).
        case report(Int, PadState)
        /// Remove the game controller of player `number`.
        case remove(Int)
        /// One line for Sill's log.
        case line(String)
        /// A state, a list or a status refused for `why` (counted as `pad.refused.<why>`).
        case refused(PadStatus.State)
        /// Dropped for its rate (counted as `pad.rate`).
        case rateDropped
    }

    package static let quiet = 1.0
    /// The clock (`tick`) comes ten times a second; this long without it, nothing was listening.
    package static let stall = 0.5
    /// The time between two looks that come when they should.
    package static let look = 0.1
    package static let grace = 10.0
    package static let maxStatesPerSecond = 1000
    package static let maxListsPerSecond = 10

    package private(set) var mac = Mac()
    package private(set) var peers: [Session: Peer] = [:]
    package private(set) var players: [Player] = []
    /// The players a device has a controller for now, by number.
    package var playing: [Player] { players.filter { !$0.away }.sorted { $0.number < $1.number } }
    private var tickedAt: Double?
    /// Each session's controllers as its last list gave them: slot → name.
    private var lists: [Session: [UInt8: String]] = [:]
    /// Each session's controllers refused for `full`.
    private var turnedAway: [Session: Set<UInt8>] = [:]
    /// The refusal last said in the log for each session, so each is said once per change.
    private var refusalSaid: [Session: PadStatus.State] = [:]
    /// Each session's messages in its current second: (second, states, lists).
    private var rates: [Session: (second: Int, states: Int, lists: Int)] = [:]

    package init() {}

    // MARK: What is pushed in

    /// The Mac's side changed: the switch, whether it can, the lock.
    package mutating func update(_ new: Mac, now: Double) -> [Effect] {
        let old = mac
        mac = new
        var effects: [Effect] = []
        if !new.on || !new.canMake {
            effects += removeAll()
        } else if new.lock == .offConsole {
            let gone = players.map(\.number)
            effects += removeAll()
            if !gone.isEmpty { effects.append(.line(PadCopy.offConsoleLine(players: gone))) }
        } else if new.lock == .screenLocked, old.lock != .screenLocked {
            let held = players.filter { !$0.state.isNeutral }
            for p in held { effects += letGo(p.number) }
            if !players.isEmpty { effects.append(.line(PadCopy.lockedLine)) }
        }
        return effects
    }

    /// The sessions now connected: a new one, a pairing removed, a session gone (its players wait `grace`).
    package mutating func update(peers new: [Session: Peer], now: Double) -> [Effect] {
        var effects: [Effect] = []
        // A player kept without a controller (`away`) is its device's, not a connection's. A device whose switches are both off
        // says nothing on the connection it moved or came back to (GamepadPolicy.ListLedger.owed), so a connection of its key
        // has the player without a word; one with its controller still waits for its device's list, as ever.
        for i in players.indices where players[i].away {
            guard let there = new.first(where: { $0.value.key == players[i].key })?.key else { continue }
            players[i].session = there
            players[i].goneAt = nil
        }
        // Two of Sill's windows on one device are two connections, and each has said which controllers the device has: one of them
        // closing takes no player that the other has, and one that the other does not have is kept without a controller.
        for p in players where !p.away {
            guard let was = p.session, new[was] == nil else { continue }
            let others = lists.filter { new[$0.key]?.key == p.key }
            if let has = others.first(where: { $0.value[p.slot] != nil })?.key {
                if let i = index(p.number) { players[i].session = has }
            } else if let there = others.first?.key {
                effects += putAway(p.number, there)
            }
        }
        for (id, _) in peers where new[id] == nil { effects += left(id, now: now) }
        peers = new
        for (id, peer) in new where !peer.paired {
            // Its pairing went: its players go at once.
            for p in players where p.session == id || (peer.key != nil && p.key == peer.key) { effects += remove(p.number) }
            lists[id] = nil
        }
        return effects
    }

    private mutating func left(_ id: Session, now: Double) -> [Effect] {
        var effects: [Effect] = []
        lists[id] = nil; turnedAway[id] = nil; refusalSaid[id] = nil; rates[id] = nil
        let mine = players.filter { $0.session == id }
        for p in mine {
            effects += letGo(p.number)
            if let i = index(p.number) { players[i].session = nil; players[i].goneAt = now }
        }
        if let first = mine.first { effects.append(.line(PadCopy.leftLine(device: first.device, players: mine.map(\.number)))) }
        return effects
    }

    // MARK: A device's messages

    /// Why `session`'s controllers are refused now, or nil when they are taken.
    package func refusal(_ session: Session) -> PadStatus.State? {
        // First what no switch changes: a device is never sent to turn on a switch that would do nothing.
        if !mac.canMake { return .notReady }
        if !mac.on { return .off }
        if mac.lock == .offConsole { return .offConsole }
        if mac.lock == .screenLocked { return .locked }
        guard let peer = peers[session], peer.paired, peer.key != nil else { return .unpaired }
        return nil
    }

    /// A type 2 from `session`: the controllers its device has now. New ones become players while there is room;
    /// missing ones are let go and kept (`away`), but for one that another window of the device's still has: each window's own
    /// connection lists what it has, and only the one that shows the touch controller has that.
    package mutating func took(_ list: PadList, from session: Session, now: Double) -> [Effect] {
        guard counts(session, list: true, now: now) else { return [.rateDropped] }
        if let why = refusal(session) { return refused(session, why) }
        refusalSaid[session] = nil
        let peer = peers[session]!
        var named: [UInt8: String] = [:]
        for pad in list.pads ?? [] { if let s = pad.slot { named[UInt8(s)] = pad.title } }
        lists[session] = named
        var effects: [Effect] = []
        if list.combined == true, let key = peer.key {
            let played = players.contains { $0.key == key && $0.used }
            firstTakesCombinedSlot(key)
            for p in players where p.key == key && p.slot != Gamepad.combinedSlot && named[p.slot] == nil {
                effects += played ? putAway(p.number, session) : remove(p.number)
            }
        }
        let elsewhere = Set(lists.filter { peers[$0.key]?.key == peer.key }.flatMap(\.value.keys))
        for p in players where p.key == peer.key && named[p.slot] == nil && !elsewhere.contains(p.slot) { effects += putAway(p.number, session) }
        turnedAway[session] = turnedAway[session]?.filter { named[$0] != nil }
        for slot in named.keys.sorted() {
            effects += join(session, peer: peer, slot: slot, now: now)
            if let i = players.firstIndex(where: { $0.key == peer.key && $0.slot == slot }), players[i].name != named[slot]! {
                // Another controller in the same place, or one more or fewer combined there: the same player to the game.
                players[i].name = named[slot]!
                effects.append(.line(PadCopy.joinedLine(device: peer.name, controller: named[slot]!, player: players[i].number)))
            }
        }
        return effects
    }

    /// A type 1 from `session`: each controller's newest state, as reports.
    package mutating func took(_ states: PadStates, from session: Session, now: Double) -> [Effect] {
        guard counts(session, list: false, now: now) else { return [.rateDropped] }
        if let why = refusal(session) { return refused(session, why) }
        refusalSaid[session] = nil
        let peer = peers[session]!
        var effects: [Effect] = []
        for state in states.pads {
            effects += join(session, peer: peer, slot: state.slot, now: now)
            guard let i = players.firstIndex(where: { $0.key == peer.key && $0.slot == state.slot }) else { continue }
            players[i].heardAt = now
            players[i].quieted = false
            if state.holdsAnything || !state.tapped.isEmpty { players[i].used = true }
            let n = players[i].number
            var plain = state
            plain.tapped = []
            if !state.tapped.isEmpty {
                // A press shorter than a message: down, then up, then the state itself.
                var down = plain; down.held = state.held.union(state.tapped)
                var up = plain; up.held = state.held.subtracting(state.tapped)
                for s in [down, up] where s != players[i].state {
                    players[i].state = s
                    effects.append(.report(n, s))
                }
            }
            if plain != players[i].state {
                players[i].state = plain
                effects.append(.report(n, plain))
            }
        }
        return effects
    }

    /// The clock: the watchdog and the grace.
    package mutating func tick(now: Double) -> [Effect] {
        var effects: [Effect] = []
        if let last = tickedAt, now - last > Self.stall {
            for i in players.indices { players[i].heardAt = min(now, players[i].heardAt + (now - last - Self.look)) }
        }
        tickedAt = now
        for p in players {
            if let gone = p.goneAt, now - gone >= Self.grace {
                effects += remove(p.number)
            } else if p.session != nil, !p.quieted, p.state.holdsAnything, now - p.heardAt >= Self.quiet {
                effects += letGo(p.number)
                if let i = index(p.number) { players[i].quieted = true }
                effects.append(.line(PadCopy.quietLine(player: p.number, device: p.device)))
            }
        }
        return effects
    }

    /// What `session`'s device is told (type 4), nil for a device whose hello did not say `gamepads`.
    package func status(_ session: Session) -> PadStatus? {
        guard let peer = peers[session], peer.takes else { return nil }
        if let why = refusal(session) { return PadStatus(state: why) }
        let mine = playing.filter { $0.session == session }.sorted { $0.slot < $1.slot }
        let full = !(turnedAway[session] ?? []).isEmpty
        return PadStatus(state: full ? .full : .on, players: mine.map { PadStatus.Player(slot: Int($0.slot), player: $0.number) })
    }


    // MARK: Inside

    private func index(_ number: Int) -> Int? { players.firstIndex { $0.number == number } }

    private mutating func counts(_ session: Session, list: Bool, now: Double) -> Bool {
        let second = Int(now.rounded(.down))
        var r = rates[session] ?? (second, 0, 0)
        if r.second != second { r = (second, 0, 0) }
        if list { r.lists += 1 } else { r.states += 1 }
        rates[session] = r
        return list ? r.lists <= Self.maxListsPerSecond : r.states <= Self.maxStatesPerSecond
    }

    private mutating func refused(_ session: Session, _ why: PadStatus.State) -> [Effect] {
        var effects: [Effect] = [.refused(why)]
        if refusalSaid[session] != why {
            refusalSaid[session] = why
            if why == .unpaired { effects.append(.line(PadCopy.refusedLine(device: peers[session]?.name ?? "a device", why: why))) }
        }
        return effects
    }

    /// `slot` of `session`'s device as a player: the one it was (rebound after a move or a reconnect), a new one
    /// while fewer than four play, or turned away (`full`).
    private mutating func join(_ session: Session, peer: Peer, slot: UInt8, now: Double) -> [Effect] {
        guard let key = peer.key else { return [] }
        if let i = players.firstIndex(where: { $0.key == key && $0.slot == slot }) {
            players[i].session = session
            players[i].goneAt = nil
            players[i].device = peer.name
            guard players[i].away else { return [] }
            players[i].away = false
            players[i].name = lists[session]?[slot] ?? players[i].name
            return [.line(PadCopy.joinedLine(device: peer.name, controller: players[i].name, player: players[i].number))]
        }
        var effects: [Effect] = []
        if players.count >= Gamepad.maxPads, let unused = players.first(where: \.away) { effects += remove(unused.number) }
        guard players.count < Gamepad.maxPads else {
            turnedAway[session, default: []].insert(slot)
            return []
        }
        turnedAway[session]?.remove(slot)
        let number = (1...Gamepad.maxPads).first { n in !players.contains { $0.number == n } }!
        let name = lists[session]?[slot] ?? Gamepad.name(nil)
        players.append(Player(number: number, key: key, slot: slot, session: session, device: peer.name, name: name,
                              state: .neutral(slot: slot), heardAt: now))
        return effects + [.make(number), .line(PadCopy.joinedLine(device: peer.name, controller: name, player: number))]
    }

    /// Combined, the device's controllers are the first player it has, whichever slot that one was in: the game that listens to one
    /// controller listens to that one, and a new player beside it would be a controller nobody holds. The player that had the slot, if
    /// another, gets the first one's.
    private mutating func firstTakesCombinedSlot(_ key: String) {
        guard let first = players.filter({ $0.key == key }).map(\.number).min(), let i = index(first), players[i].slot != Gamepad.combinedSlot else { return }
        if let other = players.firstIndex(where: { $0.key == key && $0.slot == Gamepad.combinedSlot }) { reslot(other, players[i].slot) }
        reslot(i, Gamepad.combinedSlot)
    }

    private mutating func reslot(_ i: Int, _ slot: UInt8) { players[i].slot = slot; players[i].state.slot = slot }

    /// Player `number`'s controller left its device's list: let go, kept with `session`, which has the device now.
    private mutating func putAway(_ number: Int, _ session: Session) -> [Effect] {
        guard let i = index(number) else { return [] }
        players[i].session = session
        players[i].goneAt = nil
        guard !players[i].away else { return [] }
        players[i].away = true
        return letGo(number) + [.line(PadCopy.awayLine(player: number, device: players[i].device))]
    }

    /// Whether a controller that read `was` and reads `state` now had a button, the D-pad or a trigger newly pressed: a
    /// person's press, as a tap or a key is (FullScreenPick.Handover). A stick is none, for a worn one moves by itself.
    package static func presses(_ state: PadState, after was: PadState) -> Bool {
        !state.held.intersection(.known).subtracting(was.held).isEmpty
            || state.lt > Gamepad.triggerHeld && was.lt <= Gamepad.triggerHeld || state.rt > Gamepad.triggerHeld && was.rt <= Gamepad.triggerHeld
    }

    private mutating func letGo(_ number: Int) -> [Effect] {
        guard let i = index(number), !players[i].state.isNeutral else { return [] }
        players[i].state = .neutral(slot: players[i].slot)
        return [.report(number, players[i].state)]
    }

    private mutating func remove(_ number: Int) -> [Effect] {
        guard let i = index(number) else { return [] }
        let p = players.remove(at: i)
        return [.remove(number), .line(PadCopy.removedLine(player: number, device: p.device))]
    }

    /// Every player removed: the switch off, this build unable, off console, Sill quitting.
    package mutating func removeAll() -> [Effect] {
        var effects: [Effect] = []
        for p in players { effects.append(.remove(p.number)) }
        players = []
        turnedAway = [:]
        return effects
    }
}

/// Every sentence the Mac's side of game controllers writes in Sill's log (docs/game-controller-plan.md §11).
package enum PadCopy {
    package static func joinedLine(device: String, controller: String, player: Int) -> String {
        "Controllers: \(device)’s \(controller) is player \(player)."
    }
    package static func quietLine(player: Int, device: String) -> String {
        "Controllers: player \(player) (\(device)) heard nothing for 1 s; every button let go."
    }
    package static func refusedLine(device: String, why: PadStatus.State) -> String {
        "Controllers: refused from \(device): not paired."
    }
    package static let lockedLine = "Controllers: this Mac is locked; players let go."
    package static func offConsoleLine(players: [Int]) -> String {
        "Controllers: another user is on this Mac’s screen; \(list(players)) removed."
    }
    package static func leftLine(device: String, players: [Int]) -> String {
        "Controllers: \(device) left; \(list(players)) \(players.count == 1 ? "goes" : "go") in 10 s."
    }
    package static func awayLine(player: Int, device: String) -> String {
        "Controllers: player \(player) (\(device)) has no controller now; let go, and kept while the device is connected."
    }
    package static func removedLine(player: Int, device: String) -> String {
        "Controllers: player \(player) (\(device)) removed."
    }
    package static func couldNotMakeLine(code: String) -> String {
        "Controllers: couldn’t make a game controller (\(code))."
    }
    /// Sill's choice of controller with its net used (PadChoice.instead): which form, and why.
    package static func insteadLine(player: Int, connection: String?, form: PadIdentity) -> String {
        "Controllers: macOS calls player \(player)’s connection \(connection ?? "nothing"), not Bluetooth, though asked again; made as \(form.rawValue) instead, so that Steam reads it too."
    }
    /// One player for Sill's Settings: "1: iPad (Xbox Wireless Controller)".
    package static func playerWords(_ p: GamepadHostPolicy.Player) -> String { "\(p.number): \(p.device) (\(p.name))" }
    /// "player 1", "players 1 and 2", "players 1, 2 and 3".
    package static func list(_ players: [Int]) -> String {
        let n = players.sorted().map(String.init)
        guard n.count > 1 else { return "player " + (n.first ?? "") }
        return "players " + n.dropLast().joined(separator: ", ") + " and " + n.last!
    }
}
