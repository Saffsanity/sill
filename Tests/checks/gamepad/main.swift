import Foundation
import CoreGraphics

// GamepadPolicy (iOSClient/GamepadPolicy.swift) against docs/game-controller-plan.md §6.2. Compiled with
// StreamProtocol's sources as one module (build.sh).
var failures = 0
var checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}
typealias G = GamepadPolicy

// MARK: The switch and when states go

check(G.switchKey == "Sill.gameController", "the switch's key")
check(!UserDefaults(suiteName: "gamepad-check-\(getpid())")!.bool(forKey: G.switchKey), "off unless turned on (a key never set reads false)")
for on in [false, true] { for connected in [false, true] { for active in [false, true] { for covered in [false, true] {
    for host in [nil, 0, 1, 2] as [Int?] {
        let want = on && connected && active && !covered && (host ?? 0) >= 1
        check(G.sends(switchOn: on, connected: connected, active: active, covered: covered, hostGamepads: host) == want,
              "sends(on \(on), connected \(connected), active \(active), covered \(covered), host \(String(describing: host)))")
        check(G.sendsList(switchOn: on, connected: connected, hostGamepads: host) == (on && connected && (host ?? 0) >= 1),
              "sendsList(on \(on), connected \(connected), host \(String(describing: host)))")
    }
}}}}

// MARK: The coalescer

do {
    var c = G.Coalescer()
    check(c.next(now: 0) == nil, "nothing read: nothing to send")
    c.read(PadState(slot: 0, held: [.south]))
    let first = c.next(now: 0)
    check(first?.pads == [PadState(slot: 0, held: [.south])] && first?.seq == 1, "the first state at once")
    c.read(PadState(slot: 0, held: [.south], lx: 500))
    check(c.next(now: 1) == nil, "nothing while the last is with the connection")
    c.read(PadState(slot: 0, held: [.south], lx: 900))
    c.taken()
    check(c.next(now: 1)?.pads == [PadState(slot: 0, held: [.south], lx: 900)], "once taken, the newest wins")
    c.taken()
    c.read(PadState(slot: 0, held: [.south], lx: 1000))
    check(c.next(now: 1.0009) == nil, "never closer than 1 ms")
    check(c.next(now: 1.00101)?.pads.first?.lx == 1000, "1 ms later it goes")
    c.taken()
    // A press and release between two sends.
    c.read(PadState(slot: 0, held: [.south, .east]))
    c.read(PadState(slot: 0, held: [.south]))
    let tap = c.next(now: 2)
    check(tap?.pads.first?.held == [.south] && tap?.pads.first?.tapped == [.east], "a press and release in between: tapped")
    c.taken()
    // A press already sent, let go: a plain release.
    c.read(PadState(slot: 0, held: [.south, .north]))
    _ = c.next(now: 3); c.taken()
    c.read(PadState(slot: 0, held: [.south]))
    let release = c.next(now: 4)
    check(release?.pads.first?.held == [.south] && release?.pads.first?.tapped == [], "a press already sent, let go: no tap")
    c.taken()
    // The heartbeat
    check(c.next(now: 4.2) == nil, "no heartbeat before 250 ms")
    check(c.next(now: 4.229) == nil, "nor a good while before it")
    check(c.next(now: 4.25)?.pads.first?.held == [.south], "the heartbeat at 250 ms while a button is held")
    c.taken()
    // The clock's tick comes a hair early as often as late: no beat is skipped for it.
    var beats = 0
    for tick in 1...40 { if c.next(now: 4.25 + Double(tick) * 0.25 + (tick % 2 == 0 ? 0.004 : -0.004)) != nil { beats += 1; c.taken() } }
    check(beats == 40, "a button held for 10 s: a beat every 250 ms (\(beats) of 40)")
    c = G.Coalescer()
    c.read(PadState(slot: 0, held: [.south])); _ = c.next(now: 4.25)
    c.taken()
    c.read(PadState(slot: 0))
    _ = c.next(now: 4.3); c.taken()
    check(c.next(now: 9) == nil, "no heartbeat at rest")
    c.read(PadState(slot: 1, rt: 40000))
    _ = c.next(now: 9.1); c.taken()
    check(c.next(now: 9.4)?.pads.map(\.slot) == [1], "a trigger held counts for the heartbeat, only its slot")
    c.taken()
    // Detached: the list without it unplugs its player; a state of it after that list would plug in a new one.
    c.read(PadState(slot: 1, held: [.north], rt: 40000))
    c.detach(1)
    check(c.next(now: 9.5) == nil && c.next(now: 9.8) == nil, "nothing more of a controller that is gone, at the heartbeat either")
    // Two controllers in one message
    c.read(PadState(slot: 2, held: [.west])); c.read(PadState(slot: 0, held: [.up]))
    check(c.next(now: 10)?.pads.map(\.slot) == [0, 2], "two changed controllers in one message, by slot")
    // Leaving
    c.read(PadState(slot: 0, held: [.down]))
    let leave = c.leave(now: 10.001)
    check(leave?.pads == [.neutral(slot: 0), .neutral(slot: 2)], "the leave: every controller there is neutral, at once, the one gone left out: \(String(describing: leave?.pads))")
    c.reset()
    check(c.next(now: 11) == nil, "nothing after the leave")
    var fresh = G.Coalescer()
    check(fresh.leave(now: 0) == nil, "no controller ever read: no leave")
    c.read(PadState(slot: 0, held: [.south]))
    c.reset()
    check(c.next(now: 12) != nil, "a reset (a new connection) lets the next go")
}

// MARK: The leave refused (a move's fence stands as Settings opens)

do {
    var c = G.Coalescer()
    c.read(PadState(slot: 0, held: [.south])); c.read(PadState(slot: 1, lx: 30000)); _ = c.next(now: 0); c.taken()
    _ = c.leave(now: 1); c.reset()
    check(c.leaveAgain() == nil, "a leave the connection took is not said again")
    c.read(PadState(slot: 0, held: [.south])); c.begin(); _ = c.next(now: 2); c.taken()
    _ = c.leave(now: 3); c.reset(); c.leaveRefused()
    c.read(PadState(slot: 0, held: [.east]))          // tried in Settings meanwhile
    let again = c.leaveAgain()
    check(again?.pads == [.neutral(slot: 0), .neutral(slot: 1)], "refused: neutral again, nothing of what is pressed in Settings: \(String(describing: again?.pads))")
    check(c.leaveAgain() == nil, "once it went, no more")
    c.leaveRefused(); c.detach(1)
    check(c.leaveAgain()?.pads == [.neutral(slot: 0)], "a controller gone meanwhile is left out: a state of it would plug in a new one")
    c.leaveRefused(); c.detach(0)
    check(c.leaveAgain() == nil, "none left: nothing")
    // Sending starts before it went: what each reads now, at once, though none of them changed.
    c = G.Coalescer()
    c.read(PadState(slot: 0, held: [.south])); _ = c.next(now: 0); c.taken()
    _ = c.leave(now: 1); c.reset(); c.leaveRefused()
    c.begin()
    check(c.next(now: 2)?.pads == [.neutral(slot: 0)], "Settings closed before it went: let go with the first state")
    c.taken()
    check(c.leaveAgain() == nil && c.next(now: 3) == nil, "and nothing owed after")
}

// MARK: Sending starts again (review-071-ios-input, 2)

do {
    // Settings open over a game, the controller tried there (its live reading invites that): A, B, Menu and Home pressed
    // and let go, X still held as Settings closes.
    var c = G.Coalescer()
    c.read(PadState(slot: 0, held: [.up])); _ = c.next(now: 0); c.taken()
    _ = c.leave(now: 1); c.reset()
    for button in [PadButtons.south, .east, .menu, .home] {
        c.read(PadState(slot: 0, held: [button])); c.read(PadState(slot: 0))
    }
    c.read(PadState(slot: 0, held: [.west]))
    check(c.tapped[0] == [.south, .east, .menu, .home], "what was pressed meanwhile is still read, for Settings' line")
    c.begin()
    let first = c.next(now: 5)
    check(first?.pads == [PadState(slot: 0, held: [.west])], "Settings closed: only what is held now goes, no press from before: \(String(describing: first?.pads))")
    c.taken()
    c.read(PadState(slot: 0))
    check(c.next(now: 6)?.pads == [.neutral(slot: 0)], "and its release, no tap")
    c.taken()
    c.read(PadState(slot: 0, held: [.south])); c.read(PadState(slot: 0))
    check(c.next(now: 7)?.pads.first?.tapped == [.south], "a tap in the game right after counts as ever")
    // Held as Settings closes and let go before anything went out: a press that began under Settings, so nothing of it.
    _ = c.leave(now: 8); c.reset()
    c.read(PadState(slot: 0, held: [.north])); c.begin(); c.read(PadState(slot: 0))
    check(c.next(now: 9)?.pads == [.neutral(slot: 0)], "held as Settings closed and let go at once: no tap")
    // Pressed before the first session connected: the same.
    var early = G.Coalescer()
    early.read(PadState(slot: 0, held: [.south])); early.read(PadState(slot: 0))
    early.begin()
    check(early.next(now: 0)?.pads == [.neutral(slot: 0)], "pressed before the session connected: nothing of it")
}

// MARK: What counts as the person's use (the device's auto-lock)

do {
    var c = G.Coalescer()
    c.read(.neutral(slot: 0))
    check(!c.inUse, "a controller at rest, or the touch controller coming on screen: no use")
    c.read(PadState(slot: 0, held: [.south]))
    check(c.inUse, "a button down: use")
    _ = c.next(now: 0); c.taken()
    c.read(PadState(slot: 0))
    _ = c.next(now: 1); c.taken()
    check(!c.inUse, "let go: none")
    c.read(PadState(slot: 0, lx: 12000))
    check(c.inUse, "a stick moved: use")
    c.read(PadState(slot: 0, held: [.east])); c.read(PadState(slot: 0))
    check(c.inUse, "a tap already let go: use")
}

// MARK: A send the connection refused (a move's fence)

do {
    var c = G.Coalescer()
    c.read(PadState(slot: 0, held: [.south], lx: 9000)); _ = c.next(now: 0); c.taken()
    // A let go and B tapped while the session moves to another connection: the fence refuses the message.
    c.read(PadState(slot: 0, held: [.south, .east]))
    c.read(PadState(slot: 0))
    let lost = c.next(now: 0.1)!
    check(lost.pads == [PadState(slot: 0, held: [], tapped: [.east])], "the release and the tap in one message")
    c.refused(lost)
    check(c.next(now: 0.1005) == nil, "not again within the spacing")
    let again = c.next(now: 0.12)
    check(again?.pads == lost.pads, "refused: the release and the tap go again, or A stayed down on the Mac and B was lost: \(String(describing: again?.pads))")
    c.taken()
    // A press the Mac never heard of, let go before the next try: a tap.
    c.read(PadState(slot: 0, held: [.north]))
    let press = c.next(now: 0.2)!
    c.refused(press)
    c.read(PadState(slot: 0))
    check(c.next(now: 0.22)?.pads == [PadState(slot: 0, held: [], tapped: [.north])], "a refused press let go meanwhile: a tap")
    c.taken()
    // A controller gone while its last message was refused stays gone.
    c.read(PadState(slot: 0, held: [.up]))
    let last = c.next(now: 0.3)!
    c.detach(0)
    c.refused(last)
    check(c.next(now: 0.4) == nil && c.next(now: 1) == nil, "a controller gone meanwhile is not sent after all")
}

// MARK: The list, and what the Mac is owed of it (review-071-ios-input, 4 and 5)

do {
    func pads(_ slots: Int...) -> PadList { PadList(pads: slots.map { PadList.Pad(slot: $0, kind: "xbox", name: "Pad \($0)", has: []) }) }
    var l = G.ListLedger()
    check(l.owed(pads(0), on: true, takes: false) == nil, "a Mac that takes none is told nothing")
    check(l.owed(pads(0), on: true, takes: true) == pads(0), "the first list")
    l.sent(pads(0))
    check(l.owed(pads(0), on: true, takes: true) == nil, "told once")
    check(l.owed(pads(0, 1), on: true, takes: true) == pads(0, 1), "a controller more: told")
    check(l.owed(pads(), on: true, takes: true) == pads(), "the last one gone: told, an empty list")
    // Settings open, the drawer, a turn: nothing of the list changes, so nothing is owed and the player stays.
    check(l.owed(pads(0), on: true, takes: true) == nil, "covered or turned: the list is what it was")
    // The switch off: the Mac hears once that they are gone.
    check(l.owed(pads(), on: false, takes: true) == PadList(pads: []), "the switch off: a list without any, or they stayed plugged in")
    l.sent(PadList(pads: []))
    check(l.owed(pads(), on: false, takes: true) == nil, "once")
    check(G.ListLedger().owed(pads(), on: false, takes: true) == nil, "off from the start: nothing ever goes")
    check(l.owed(pads(0), on: true, takes: true) == pads(0), "on again: told again")
    l.sent(pads(0))
    // The Mac locked, or its switch turned off and on: it may have let its players go.
    l.macStopped()
    check(l.owed(pads(0), on: true, takes: false) == nil && l.owed(pads(0), on: true, takes: true) == pads(0), "the Mac takes them again: told again")
    check(l.owed(pads(), on: false, takes: true) == PadList(pads: []), "the switch turned off while the Mac took none: still told they are gone")
    l.sent(pads(0))
    check(l.owed(pads(0), on: true, takes: true) == nil, "and once told, settled")

    // A move of the session to another connection, its fence standing for 300 ms: the Mac's players of the old one go 10 s
    // after it closes unless the new one names them. Nobody touches the controller, Settings is open (no state goes).
    func toldAfterMove(knowsOfMove: Bool) -> Double? {
        var ledger = G.ListLedger()
        ledger.sent(pads(0))
        if knowsOfMove { ledger.newConnection() }
        var t = 0.0
        while t < 10 {
            if let owed = ledger.owed(pads(0), on: true, takes: true) {
                if t >= 0.3 { ledger.sent(owed); return t }      // the fence is down: the connection takes it
            } else if !knowsOfMove { return nil }                // nothing owed: nothing is ever tried
            t += G.listRetry
        }
        return nil
    }
    check(toldAfterMove(knowsOfMove: false) == nil, "without the move's word the list was never sent on the new connection")
    let told = toldAfterMove(knowsOfMove: true)
    check(told.map { $0 >= 0.3 && $0 < 0.4 } == true, "with it, tried again until the fence is down: told after \(String(describing: told)) s, inside the Mac's 10")
    check(G.listRetry > 0.01 && G.listRetry <= 0.25, "tried again often enough, and not in a loop")
}

// MARK: A Mac's player numbers (review-071-ios-input, 16)

check((1...4).allSatisfy { G.playerIndex($0) == $0 - 1 }, "players 1 to 4: lights 0 to 3")
check(G.playerIndex(nil) == nil && [0, 5, -1, 99, Int.min, Int.max].allSatisfy { G.playerIndex($0) == nil },
      "no light for none, nor for a number that is no player's: Int.min crashed the app")

// MARK: Random runs against a model

do {
    var rng = SystemRandomNumberGenerator()
    for run in 0..<5000 {
        var c = G.Coalescer()
        var now = 0.0
        var inFlight = false
        var lastSent = -1.0
        var pressedEver: [UInt8: PadButtons] = [:]   // what was ever pressed, per slot
        var reached: [UInt8: PadButtons] = [:]       // what reached the Mac as held or tapped
        var newest: [UInt8: PadState] = [:]
        var lastOut: [UInt8: PadState] = [:]
        var ok = true
        for _ in 0..<60 where ok {
            switch Int.random(in: 0..<4, using: &rng) {
            case 0, 1:
                let slot = UInt8.random(in: 0...1, using: &rng)
                let s = PadState(slot: slot, held: PadButtons(rawValue: UInt32.random(in: 0...7, using: &rng)),
                                 lx: Int16.random(in: -5...5, using: &rng))
                c.read(s)
                pressedEver[slot, default: []].formUnion(s.held)
                newest[slot] = s
            case 2:
                if inFlight { c.taken(); inFlight = false }
            default:
                now += Double.random(in: 0...0.01, using: &rng)
            }
            if let m = c.next(now: now) {
                if inFlight { check(false, "run \(run): a state went while one was in flight"); ok = false }
                if lastSent >= 0, now - lastSent < G.spacing - 1e-12 { check(false, "run \(run): two sends \(now - lastSent) s apart"); ok = false }
                inFlight = true; lastSent = now
                for p in m.pads { reached[p.slot, default: []].formUnion(p.held.union(p.tapped)); lastOut[p.slot] = p }
            }
        }
        // Drain: take and step the clock until nothing is left.
        for _ in 0..<10 where ok {
            if inFlight { c.taken(); inFlight = false }
            now += 0.3
            if let m = c.next(now: now) {
                inFlight = true
                for p in m.pads { reached[p.slot, default: []].formUnion(p.held.union(p.tapped)); lastOut[p.slot] = p }
            }
        }
        if !ok { break }
        for (slot, pressed) in pressedEver where !pressed.isSubset(of: reached[slot] ?? []) {
            check(false, "run \(run): slot \(slot) pressed \(pressed.rawValue), the Mac saw \((reached[slot] ?? []).rawValue)"); ok = false
        }
        for (slot, s) in newest {
            var out = lastOut[slot]; out?.tapped = []
            if out != s { check(false, "run \(run): slot \(slot)'s last sent \(String(describing: out)) is not its newest \(s)"); ok = false }
        }
        if !ok { break }
    }
}

// MARK: Buttons and families

let b = G.buttons(south: true, east: false, west: true, north: false, leftShoulder: true, rightShoulder: false, leftStick: false,
                  rightStick: true, menu: true, view: false, home: true, share: false, up: true, down: false, left: false, right: true,
                  paddles: [false, true, false, true, true], touchpad: true)
check(b == [.south, .west, .leftShoulder, .rightStick, .menu, .home, .up, .right, .paddle2, .paddle4, .touchpad], "buttons by position: \(b.rawValue)")
check(G.buttons(south: false, east: true, west: false, north: true, leftShoulder: false, rightShoulder: true, leftStick: true,
                rightStick: false, menu: false, view: true, home: false, share: true, up: false, down: true, left: true, right: false)
      == [.east, .north, .rightShoulder, .leftStick, .view, .share, .down, .left], "the other buttons")
check(G.kind(category: "Xbox One") == "xbox" && G.kind(category: "DualSense") == "dualsense" && G.kind(category: "DualShock 4") == "dualshock"
      && G.kind(category: "Switch Pro Controller") == "switch" && G.kind(category: "Joy-Con (L/R)") == "switch" && G.kind(category: "MFi") == "other",
      "families from categories")

// MARK: Words

let mac = "Noah’s Mac", what = "Play games on Noah’s Mac with a controller connected to this iPad by Bluetooth or a cable."
let none = "No controller found. Pair one in Settings › Bluetooth, or plug one in."
check(G.title == "Game Controller", "the row's title")
/// Game Controller's footnote as Settings makes it (GameControllerNote).
func note(_ on: Bool, _ gamepads: Int?, _ status: PadStatus.State?, found: Bool) -> String {
    G.footnote(on: on, device: "iPad", mac: mac, waiting: G.waiting(device: "iPad", mac: mac, hostGamepads: gamepads, status: status), found: found)
}
check(note(false, 1, .on, found: true) == what && note(false, 0, .notReady, found: false) == what, "off: what it does")
for (gamepads, status) in [(nil, nil), (0, nil), (0, .off), (0, .notReady), (1, .unpaired), (1, .full), (nil, .locked), (nil, .offConsole), (nil, .off), (1, .on), (1, nil)]
    as [(Int?, PadStatus.State?)] {
    let why = G.waiting(device: "iPad", mac: mac, hostGamepads: gamepads, status: status), said = "\(gamepads.map(String.init) ?? "nil"), \(status?.rawValue ?? "nil")"
    check(note(true, gamepads, status, found: true) == why ?? what, "a controller there: the Mac's reason, or what it does (\(said))")
    check(note(true, gamepads, status, found: false) == ([none] + [why].compactMap { $0 }).joined(separator: "\n"), "none found, and where to pair one, then the Mac's reason (\(said))")
}
check(note(true, nil, nil, found: false) == none + "\nUpdate Sill on Noah’s Mac to use it there.", "an older Mac")
// A locked Mac's list says nothing of controllers, as an older Mac's: its own word says which (review-071-ios-input, 9).
check(note(true, nil, .locked, found: true) == "It waits while Noah’s Mac is locked.", "a locked Mac: it waits, never Update Sill")
check(note(true, nil, .off, found: false).hasSuffix("in Sill’s Settings on Noah’s Mac."), "locked with its switch off: turn it on there")
// Which controllers iOS hands over Sill reads: every extended gamepad, and one with an A button and something to steer by.
for (extended, a, stick, dpad, want) in [(true, false, false, false, true), (true, true, true, true, true), (false, true, true, false, true), (false, true, false, true, true),
                                         (false, true, false, false, false), (false, false, true, true, false), (false, false, false, false, false)] {
    check(G.reads(extended: extended, a: a, stick: stick, dpad: dpad) == want, "read: extended \(extended), A \(a), a stick \(stick), a D-pad \(dpad)")
}
do {
    // Connected Controllers: every controller iOS reports, whatever the switches and the Mac say (Noah, 2026-12-22, a paired Xbox
    // controller that worked in other apps "didn't work at all", and nothing in Settings showed it had been found).
    let seen = G.Seen(names: [2: "DualSense", 0: "Xbox Wireless Controller", 1: "Touch Controller"], touch: 1, unread: ["Remote"])
    func rows(_ seen: G.Seen, pads: Bool = true, touch: Bool = true, combined: Bool = false, players: [Int: Int] = [:], readings: [UInt8: String] = [:], joins: Bool = true) -> [String] {
        let r = G.rows(seen, pads: pads, touch: touch, combined: combined, players: players, readings: readings, joins: joins)
        check(Set(r.map(\.id)).count == r.count, "every row its own")
        return r.map { [$0.name, $0.status, $0.detail].compactMap { $0 }.joined(separator: " | ") }
    }
    check(G.listTitle == "Connected Controllers", "the list's title")
    let remote = "Remote | Not in use | Sill can’t read this controller."
    check(rows(seen, players: [0: 1, 1: 2], readings: [0: "A", 2: "B"])
            == ["Xbox Wireless Controller | Player 1 | A", "Touch Controller | Player 2", "DualSense | Not in use | B", remote], "each its own player, by slot, with what it reads")
    check(rows(seen, combined: true, players: [0: 1], readings: [0: "A", 2: "B"])
            == ["Xbox Wireless Controller | Player 1, combined | A", "Touch Controller | Player 1, combined", "DualSense | Player 1, combined | B", remote], "combined: all of them one player")
    check(rows(seen, pads: false, combined: true, players: [0: 1], readings: [0: "A"])
            == ["Xbox Wireless Controller | Not in use", "Touch Controller | Player 1", "DualSense | Not in use", remote], "Game Controller off: there, not in use, and the touch controller combined with nothing")
    check(rows(seen, touch: false, players: [0: 1, 1: 2]) == ["Xbox Wireless Controller | Player 1", "DualSense | Not in use", remote], "Touch Controller off: not listed, though not unplugged yet")
    let one = G.Seen(names: [1: "DualSense"])
    check(rows(one, touch: false, combined: true, players: [0: 3]) == ["DualSense | Player 3"], "one alone is combined with nothing")
    check(rows(one, combined: true, players: [0: 1]) == ["DualSense | Player 1", "Touch Controller | Not in use | Joins when Settings closes."], "Touch Controller just turned on")
    check(rows(one, joins: false) == ["DualSense | Not in use", "Touch Controller | Not in use"], "nor does it join a Mac that takes none")
    check(rows(G.Seen(names: [0: "A", 1: "B", 2: "C", 3: "D"])).last == "Touch Controller | Not in use", "nor with four there already")
    check(rows(G.Seen(names: [0: "A", 1: "B", 2: "C", 3: "D"]), combined: true).last == "Touch Controller | Not in use | Joins when Settings closes.", "combined, it joins the four: they are one player")
    check(rows(G.Seen(names: [0: "A", 1: "B", 2: "C", 3: "D", 4: "Touch Controller"], touch: 4), combined: true, players: [0: 2]).last == "Touch Controller | Player 2, combined", "and is that player")
    check(G.touchSlot(beside: [], combined: false) == 0 && G.touchSlot(beside: [0, 2], combined: true) == 1 && G.touchSlot(beside: [0, 1, 2], combined: false) == 3, "the touch controller's slot: the first free")
    check(G.touchSlot(beside: [0, 1, 2, 3], combined: false) == nil && G.touchSlot(beside: [0, 1, 2, 3], combined: true) == 4, "with four connected none, but combined a fifth of its own")
    // One table for every window: whichever asks first, a controller is the same player's, and the touch controller no other's.
    var t = G.Slots<String>()
    t.takeTouch(combined: false)
    check(t.touch == 0 && t.pad("xbox", combined: false) == 1 && t.pad("xbox", combined: false) == 1, "a second window has each where the first has it")
    t.takeTouch(combined: false)
    check(t.touch == 0, "and the touch controller, shown there too")
    check(["b", "c", "d"].map { t.pad($0, combined: false) } == [2, 3, nil] && t.pads.count == 3, "a fourth controller beside it: none left")
    t.gone("b")
    check(t.pad("d", combined: false) == 2 && t.pads["xbox"] == 1, "until one goes; the others where they were")
    check(t.pad("e", combined: true) == 0 && t.touch == 4, "combined, the touch controller makes room for the fourth")
    t.separate()
    check(t.touch == nil, "apart again with four: it is out of use")
    t.gone("c"); t.takeTouch(combined: true)
    check(t.touch == 3, "a free slot before the fifth")
    t.separate()
    check(t.touch == 3, "and there it stays when they part")
    t.touchOff()
    check(t.touch == nil && t.pad("f", combined: false) == 3, "its switch off: its slot is free")
    t.takeTouch(combined: true); t.gone("f"); t.separate()
    check(t.touch == 3, "from the fifth into a free one")
    check(rows(G.Seen(), touch: false).isEmpty && rows(G.Seen()) == ["Touch Controller | Not in use | Joins when Settings closes."], "none, nothing")
    check(G.status(player: 4, together: false) == "Player 4" && G.status(player: 9, together: true) == "Not in use" && G.status(player: .min, together: false) == "Not in use", "no player for a number that is none's")
}
// Why no game has them, alone (on the touch controller) and in both footnotes, once: nil only where they reach games.
for (gamepads, status, why) in [(nil, nil, "Update Sill on M to use it there."), (0, nil, "Turn on Use iPhone and iPad controllers in Sill’s Settings on M."),
                                (0, .off, "Turn on Use iPhone and iPad controllers in Sill’s Settings on M."), (0, .notReady, "This version of Sill on M can’t make game controllers yet."),
                                (1, .unpaired, "Pair this iPhone with M to use it."), (1, .full, "M has four controllers already."),
                                (nil, .locked, "It waits while M is locked."), (nil, .offConsole, "It waits while M is locked."), (1, .on, nil), (1, nil, nil)]
    as [(Int?, PadStatus.State?, String?)] {
    let said = G.waiting(device: "iPhone", mac: "M", hostGamepads: gamepads, status: status)
    check(said == why, "why no game has them (\(gamepads.map(String.init) ?? "nil"), \(status?.rawValue ?? "nil")): \(said ?? "nil")")
    for trackpad in [false, true] {
        let off = G.touchFootnote(on: false, trackpad: trackpad, mac: "M", waiting: said), on = G.touchFootnote(on: true, trackpad: trackpad, mac: "M", waiting: said)
        check(on == (why.map { $0 + " " } ?? "") + off, "Touch Controller on: why first, then what it does; off: what it does")
    }
}
check(G.spacing == 0.001 && G.heartbeat == 0.25, "1 ms between states, 250 ms heartbeat")
check(G.Coalescer().spacing == G.spacing && G.Coalescer(spacing: 0.004).spacing == 0.004, "the coalescer's spacing is the policy's unless given")

// MARK: Combine Controllers (Noah, 2026-12-24: "Make it a toggle in controller settings off by default")

do {
    check(G.combineSwitchKey == "Sill.combineControllers" && !UserDefaults(suiteName: "gamepad-check-\(getpid())")!.bool(forKey: G.combineSwitchKey), "off unless turned on")
    check(G.combineTitle == "Combine Controllers", "its title")
    check(G.combineFootnote(device: "iPad", mac: mac) == "The Touch Controller and every controller connected to this iPad are one player on Noah’s Mac; when this is off, each is its own player.", "its sentence")
    check(!G.Combiner().on, "each its own player until it is turned on")

    // The union.
    let a = PadState(slot: 1, held: [.south, .up], lx: 10_000, ly: 0, rx: -300, ry: 200, lt: 100, rt: 65_535)
    let b = PadState(slot: 2, held: [.east, .up], lx: -8_000, ly: -8_000, rx: 0, ry: 0, lt: 40_000, rt: 5)
    let both = PadState(slot: 0, held: [.south, .east, .up], lx: -8_000, ly: -8_000, rx: -300, ry: 200, lt: 40_000, rt: 65_535)
    check(G.union([a, b]) == both && G.union([b, a]) == both, "every button of either, the triggers' furthest, each stick whole from the one further out: \(G.union([a, b]))")
    check(G.union([PadState(slot: 0, lx: 500), PadState(slot: 1, lx: -500)]).lx == 500, "pushed alike: the first's")
    check(G.union([PadState(slot: 0, lx: -32_768, ly: -32_768), PadState(slot: 1, lx: 32_767)]).lx == -32_768, "as far as a stick goes")
    check(G.union([]).isNeutral && G.union([PadState(slot: 3, held: .home)]) == PadState(slot: 0, held: .home), "none, and one alone")

    // Through the coalescer: one controller, in the one slot.
    var m = G.Combiner(), c = G.Coalescer()
    func sent(_ t: Double) -> [PadState] { defer { c.taken() }; return c.next(now: t)?.pads ?? [] }
    m.attach(0); m.attach(1); m.attach(2)
    m.turn(true, &c)
    check(sent(1) == [.neutral(slot: 0)], "turned on: one controller, at rest")
    m.read(a, into: &c)
    m.read(b, into: &c)
    check(sent(2) == [both], "two controllers, one state")
    m.read(.neutral(slot: 1), into: &c)
    check(sent(3) == [PadState(slot: 0, held: [.east, .up], lx: -8_000, ly: -8_000, lt: 40_000, rt: 5)], "one let go: the other's stays, the button both held too")
    m.read(a, into: &c); _ = sent(4)
    m.detach(1, from: &c)
    check(sent(5) == [PadState(slot: 0, held: [.east, .up], lx: -8_000, ly: -8_000, lt: 40_000, rt: 5)], "one unplugged with its buttons down: they are let go, the other's stay")
    m.detach(2, from: &c)
    check(sent(6) == [.neutral(slot: 0)], "the other too, a third at rest there still: let go")
    m.detach(0, from: &c)
    check(sent(7).isEmpty && c.newest.isEmpty, "the last one gone: nothing after the list without it")
    m.attach(1); m.detach(1, from: &c)
    check(sent(7.5).isEmpty, "one that never said anything goes without a word")
    do {
        var m = G.Combiner(), c = G.Coalescer()
        m.turn(true, &c)
        m.attach(1); m.attach(2); m.detach(1, from: &c)
        check(c.next(now: 1) == nil, "nor does its going make another speak that never did")
    }
    // A press on one while the other holds the same button is none; a tap of another rides along.
    m.attach(1); m.attach(2)
    m.read(PadState(slot: 1, held: .south), into: &c); _ = sent(8)
    m.read(PadState(slot: 2, held: [.south, .north]), into: &c); m.read(.neutral(slot: 2), into: &c)
    check(sent(9) == [PadState(slot: 0, held: .south, tapped: .north)], "a tap within one send")
    // Turned off and on while both hold something.
    m.read(b, into: &c); _ = sent(10)
    m.turn(true, &c)
    check(sent(10.1).isEmpty, "on already: nothing")
    m.turn(false, &c)
    check(sent(12) == [PadState(slot: 1, held: .south), b], "off: each its own again, as it is held")
    check(Set(c.newest.keys) == [1, 2], "and no player left of the one they were")
    m.detach(1, from: &c)
    check(c.newest.keys.sorted() == [2] && sent(12.1).isEmpty, "each its own: one gone says nothing for the other")
    m.turn(true, &c)
    check(sent(14) == [G.union([b])] && c.newest.keys.sorted() == [0], "on: the one again")
    // Settings opens: all neutral, and nothing of before comes back with the next touch of another controller.
    _ = c.leave(now: 15); c.taken(); m.leave()
    m.attach(1)
    m.read(PadState(slot: 1, held: .east), into: &c)
    check(sent(16) == [PadState(slot: 0, held: .east)], "after a leave only what has reported since")
    m.attach(1)
    check(m.parts[1]?.held == .east, "attached twice: what it holds stays")
    do {
        // Four controllers and the touch controller, combined: a fifth's buttons are the one player's, and no message or list names its slot.
        var m = G.Combiner(), c = G.Coalescer()
        m.turn(true, &c)
        for slot in 0...4 { m.attach(UInt8(slot)) }
        m.read(PadState(slot: 4, held: .south), into: &c)
        check(c.next(now: 1)?.pads == [PadState(slot: 0, held: .south)], "a fifth controller's button, combined: the one player's")
        c.taken()
        let five = G.list((0...4).map { PadList.Pad(slot: $0, kind: "xbox", name: "\($0)") }, combined: true)
        check(five.pads?.map(\.slot) == [0] && PadList(payload: five.encoded()) == five, "one player in the list, as the Mac reads it")
        // One of the four goes, and then Combine Controllers: into its place, still held.
        m.detach(2, from: &c); _ = c.next(now: 2); c.taken()
        m.read(PadState(slot: 2, held: .south), into: &c); m.detach(4, from: &c)
        check(c.next(now: 2.1)?.pads == [PadState(slot: 0, held: .south)] && m.parts[4] == nil, "in another slot: the one player reads as before")
        c.taken()
        m.turn(false, &c)
        check(Set(c.newest.keys) == [0, 1, 2, 3] && c.newest[2]?.held == .south, "off: four players, each in a slot the Mac takes")
    }

    // 2,000 lives of up to four controllers against the plain rule: what the Mac reads last is the union of what is held.
    var seed: UInt64 = 7
    func random(_ n: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int((seed >> 33) % UInt64(n)) }
    var wrong = 0
    for _ in 0..<2_000 {
        var m = G.Combiner(), c = G.Coalescer(), now = 0.0
        var there: [UInt8: PadState] = [:], on = false, mac: [UInt8: PadState] = [:]
        for _ in 0..<30 {
            now += 0.01
            let slot = UInt8(random(4))
            switch random(8) {
            case 0: there[slot] = there[slot] ?? .neutral(slot: slot); m.attach(slot)
            case 1: there[slot] = nil; m.detach(slot, from: &c)
            case 2: on.toggle(); m.turn(on, &c)
            default:
                let s = PadState(slot: slot, held: PadButtons(rawValue: UInt32(random(16))), lx: Int16(random(60_000) - 30_000), ly: Int16(random(60_000) - 30_000), rt: UInt16(random(65_536)))
                there[slot] = s; m.read(s, into: &c)
            }
            // The Mac's side of the list: a slot no longer in it is let go.
            let listed: Set<UInt8> = there.isEmpty ? [] : on ? [0] : Set(there.keys)
            mac = mac.filter { listed.contains($0.key) }
            for p in c.next(now: now)?.pads ?? [] { mac[p.slot] = PadState(slot: p.slot, held: p.held, lx: p.lx, ly: p.ly, rx: p.rx, ry: p.ry, lt: p.lt, rt: p.rt) }
            c.taken()
            let want = there.isEmpty ? [:] : on ? [0: G.union(there.sorted { $0.key < $1.key }.map(\.value))] : there
            for slot in Set(want.keys).union(mac.keys) where (mac[slot] ?? .neutral(slot: slot)) != (want[slot] ?? .neutral(slot: slot)) { wrong += 1 }
        }
    }
    check(wrong == 0, "what the Mac reads is what is held, combined or not, through every change (\(wrong) wrong)")

    // The list.
    let xbox = PadList.Pad(slot: 2, kind: "xbox", name: "Xbox Wireless Controller", has: ["share", "rumble"])
    let touch = PadList.Pad(slot: 0, kind: "touch", name: "Touch Controller", has: [])
    check(G.list([xbox, touch], combined: false) == PadList(pads: [touch, xbox]), "each its own, by slot, and not a word of combining")
    let one = G.list([xbox, touch], combined: true)
    check(one == PadList(pads: [PadList.Pad(slot: 0, kind: "other", name: "Combined Controllers", has: ["rumble", "share"], parts: ["Touch Controller", "Xbox Wireless Controller"])], combined: true),
          "combined: one, of its parts: \(one)")
    check(G.list([xbox], combined: true) == PadList(pads: [PadList.Pad(slot: 0, kind: "xbox", name: "Xbox Wireless Controller", has: ["share", "rumble"])], combined: true), "one alone: itself, in the one slot")
    check(G.list([], combined: true) == PadList(pads: [], combined: true), "none")
    check(G.list([xbox, PadList.Pad(slot: 1, kind: "xbox")], combined: true).pads?.first?.kind == "xbox", "two of a family")
    check(G.macSlot(2, combined: false) == 2 && G.macSlot(2, combined: true) == 0, "the slot the Mac knows it by")
    var l = G.ListLedger()
    l.sent(G.list([touch], combined: false))
    check(l.owed(G.list([touch], combined: true), on: true, takes: true) != nil, "the switch alone is told: the Mac may keep a second player")
}

// MARK: The touch controller's switch, words and when it shows

check(G.touchSwitchKey == "Sill.touchController", "the touch controller's key")
check(!UserDefaults(suiteName: "gamepad-check-\(getpid())")!.bool(forKey: G.touchSwitchKey), "the touch controller off unless turned on")
for on in [false, true] { for connected in [false, true] { for active in [false, true] { for covered in [false, true] {
    check(G.touchShown(touchOn: on, connected: connected, active: active, covered: covered) == (on && connected && active && !covered),
          "touchShown(on \(on), connected \(connected), active \(active), covered \(covered))")
}}}}
check(G.touchTitle == "Touch Controller" && G.touchName == "Touch Controller", "the touch controller's titles")
check(G.touchFootnote(on: false, trackpad: false, mac: mac, waiting: nil) == "Sticks and buttons in place of the trackpad (over the picture held sideways), to play games on Noah’s Mac without a controller. Held upright, the picture still takes touches; held sideways or in Full Screen it takes none. There is no trackpad. Turn it off here to go back.",
      "the touch controller's footnote")
check(G.touchFootnote(on: false, trackpad: true, mac: mac, waiting: nil) == "Sticks and buttons in place of the trackpad (over the picture held sideways), to play games on Noah’s Mac without a controller. Held upright, the picture still takes touches; held sideways or in Full Screen it takes none. The trackpad is a small one in the middle. Turn it off here to go back.",
      "the touch controller's footnote with its trackpad on")
// Its trackpad (Noah, 2026-12-25: "The trackpad is on by default with a switch in settings to turn it off").
check(G.touchTrackpadKey == "Sill.touchControllerTrackpad" && G.touchTrackpadDefaultOn, "the trackpad's key, on unless turned off")
check(G.touchTrackpadTitle == "Trackpad" && G.touchTrackpadFootnote == "A trackpad in the middle of the controller that works like Sill’s own: drag to move the pointer, tap to click, two fingers to scroll. Over the picture it is hidden until you touch it.", "the trackpad's words")

// MARK: Paddles and extra buttons

check(G.paddles(xbox: [true, false, true, false], backRight: [nil, nil], backLeft: [nil, nil], sideRight: nil, sideLeft: nil) == [true, false, true, false],
      "an Xbox Elite's paddles as they are")
check(G.paddles(xbox: [nil, nil, nil, nil], backRight: [true, false], backLeft: [false, true], sideRight: nil, sideLeft: nil) == [true, false, false, true],
      "back buttons: right upper P1, right lower P2, left upper P3, left lower P4")
check(G.paddles(xbox: [nil, nil, nil, nil], backRight: [], backLeft: [], sideRight: true, sideLeft: true) == [true, false, true, false],
      "a grip's side buttons: right at P1, left at P3")
check(G.paddles(xbox: [nil, nil, nil, nil], backRight: [false, nil], backLeft: [false, nil], sideRight: true, sideLeft: true) == [false, true, false, true],
      "side buttons in the places back buttons leave free")
check(G.paddles(xbox: [false, false, false, false], backRight: [true, true], backLeft: [true, true], sideRight: true, sideLeft: true) == [false, false, false, false],
      "an Xbox Elite's paddles win; nothing else lands on them")
check(G.paddles(xbox: [], backRight: [], backLeft: [], sideRight: nil, sideLeft: nil) == [false, false, false, false], "no extra buttons: four false")

// MARK: The readout

check(G.readout(PadState(slot: 0)) == "Nothing pressed · L 0.00 0.00 · R 0.00 0.00 · LT 0.00 RT 0.00", "a controller at rest: \(G.readout(PadState(slot: 0)))")
let busy = PadState(slot: 1, held: [.south, .leftShoulder, .up, .paddle2], lx: 32767, ly: -16384, rx: 0, ry: 3277, lt: 65535, rt: 13107)
check(G.readout(busy, ms: 3.4) == "A LB ↑ P2 · L 1.00 −0.50 · R 0.00 0.10 · LT 1.00 RT 0.20 · 3 ms from the controller", "a busy controller: \(G.readout(busy, ms: 3.4))")
check(!G.readout(busy, ms: .nan).contains("ms"), "no time when iOS gives none")

// MARK: Latency on the device: the coalescer's delay from a controller's report to its send, 4 ms against 1 ms

/// Reports every `period` s (with up to a fifth of it of jitter) for 2 s, the connection taking each message 0.2 ms
/// after it is handed; on a 0.05 ms clock. The delay of each report: from its arrival to the send of a state that has it.
func delays(spacing: Double, period: Double) -> [Double] {
    var c = G.Coalescer(spacing: spacing)
    var rng = Lcg(seed: UInt64(period * 1e6))
    var next = 0.0, i = 0, takenAt = Double.infinity
    var waiting: [(index: Int, at: Double)] = []
    var out: [Double] = []
    var t = 0.0
    while t < 2.0 {
        if t >= next {
            i += 1
            c.read(PadState(slot: 0, held: i % 10 == 0 ? [.south] : [], lx: Int16(i)))
            waiting.append((i, t))
            next += period * (0.9 + 0.2 * Double(rng.next() % 1000) / 1000)
        }
        if t >= takenAt { c.taken(); takenAt = .infinity }
        if let m = c.next(now: t), let p = m.pads.first {
            let sent = Int(p.lx)
            out += waiting.filter { $0.index <= sent }.map { t - $0.at }
            waiting.removeAll { $0.index <= sent }
            takenAt = t + 0.0002
        }
        t += 0.00005
    }
    return out
}
struct Lcg { var s: UInt64; init(seed: UInt64) { s = seed | 1 }; mutating func next() -> UInt64 { s = s &* 6364136223846793005 &+ 1442695040888963407; return s >> 33 } }
func median(_ v: [Double]) -> Double { let s = v.sorted(); return s.isEmpty ? .nan : s[s.count / 2] }
for (hz, period) in [(1000, 0.001), (500, 0.002), (250, 0.004), (125, 0.008)] {
    let before = delays(spacing: 0.004, period: period), after = delays(spacing: G.spacing, period: period)
    let line = String(format: "device, a controller reporting %d times a second: the report to its send, 4 ms spacing median %.2f ms worst %.2f ms; 1 ms spacing median %.2f ms worst %.2f ms",
                      hz, median(before) * 1000, (before.max() ?? .nan) * 1000, median(after) * 1000, (after.max() ?? .nan) * 1000)
    print(line)
    check(after.count > 200 && (after.max() ?? 1) <= 0.0013, "\(hz) Hz: every report sent within 1.3 ms of its arrival (\(line))")
    check(median(after) <= median(before) + 1e-9, "\(hz) Hz: the median no worse than with 4 ms")
}

// MARK: The touch controller's layout (TouchPadLayout): arrangement A (Noah, 2026-12-20)

typealias L = TouchPadLayout
typealias P = TouchPadLayout.Placement
let want: [L.Kind] = [.stick(right: false), .dpad, .stick(right: true), .button(.south), .button(.east), .button(.west), .button(.north),
                      .trigger(right: false), .button(.leftShoulder), .trigger(right: true), .button(.rightShoulder), .button(.view), .button(.menu), .button(.leftStick), .button(.rightStick)]
/// Every arrangement walked, before View and Menu leave the middle (`L.arranged`), in one number (FNV-1a over its frames and
/// touch areas in 64ths of a point); and that `cs`, the controls there, differ from it in View and Menu alone, and upright alone.
var digest: UInt64 = 0xcbf29ce484222325, walked = 0
func onMain(size: CGSize, insets: L.Insets, fold: CGRect?, margins: [L.Margin], style: L.Style, _ cs: [L.Control], _ what: String) {
    let base = L.arranged(size: size, insets: insets, fold: fold, margins: margins, style: style)
    walked += 1
    for c in base { for r in [c.frame, c.hit] { for v in [r.minX, r.minY, r.width, r.height] {
        digest = (digest ^ UInt64(bitPattern: Int64((v * 64).rounded()))) &* 0x100000001b3
    }}}
    func same(_ a: L.Control, _ b: L.Control) -> Bool {
        if a == b { return true }
        guard style == .upright, fold == nil, a.kind == b.kind, a.kind == .button(.view) || a.kind == .button(.menu) else { return false }
        return a.frame.size == b.frame.size && a.hit.size == b.hit.size
    }
    check(base.count == cs.count && zip(base, cs).allSatisfy { same($0, $1) }, "\(what): nothing but View and Menu moved for the trackpad")
}
/// What holds for the controls `cs` of an area of `size` clear of `insets` and `fold` however they are arranged; `what` names
/// it. The area less its safe area and the tight margin, nil when a control is missing.
func checkPlaced(_ cs: [L.Control], size: CGSize, insets: L.Insets, fold: CGRect?, margins: [L.Margin], _ what: String) -> CGRect? {
    let least = margins.last!.edge
    check(cs.map(\.kind) == want, "\(what): every control once: \(cs.map(\.label))")
    guard cs.count == 15 else { return nil }
    // L3 and R3 beside their own sticks (within a thumb's slide), level, mirrored, each on its side of the middle or the fold.
    let ls = cs[0], rs = cs[2], l3 = cs[13], r3 = cs[14]
    check(L.apart(l3, ls) <= L.gap + 0.5 && L.apart(r3, rs) <= L.gap + 0.5, "\(what): L3 and R3 beside their sticks (\(L.apart(l3, ls)), \(L.apart(r3, rs)))")
    check(abs(l3.center.y - r3.center.y) < 0.5 && abs((l3.center.x - ls.center.x) + (r3.center.x - rs.center.x)) < 0.5, "\(what): L3 and R3 mirrored")
    let across = fold ?? CGRect(x: (insets.left + size.width - insets.right) / 2, y: 0, width: 0, height: 0)
    check(l3.frame.maxX <= across.minX && r3.frame.minX >= across.maxX, "\(what): L3 and R3 each on its side")
    // Inside the area less its safe area and at least the tight margin; never on the fold.
    let inner = CGRect(x: insets.left + least - 0.5, y: insets.top + least - 0.5,
                       width: size.width - insets.left - insets.right - 2 * least + 1,
                       height: size.height - insets.top - insets.bottom - 2 * least + 1)
    for c in cs {
        check(inner.contains(c.frame), "\(what): \(c.label) inside the area and clear of its safe area: \(c.frame) in \(inner)")
        check(c.hit.width >= L.minHit && c.hit.height >= L.minHit && c.hit.contains(c.frame), "\(what): \(c.label) 44 points to the touch: \(c.hit)")
        if let fold { check(!c.frame.intersects(fold), "\(what): \(c.label) off the fold") }
    }
    // Nothing overlapping: every two controls' frames at least the gap apart (a circle by its circle).
    for i in cs.indices { for j in cs.indices where j > i {
        check(L.apart(cs[i], cs[j]) >= L.tightGap - 0.5, "\(what): \(cs[i].label) and \(cs[j].label) apart (\(L.apart(cs[i], cs[j])))")
    }}
    // What is drawn is what a touch takes: every point of each control (a grid over its circle or tab) takes it.
    for (i, c) in cs.enumerated() {
        for fx in stride(from: 0.1, through: 0.9, by: 0.2) { for fy in stride(from: 0.1, through: 0.9, by: 0.2) {
            let p = CGPoint(x: c.frame.minX + c.frame.width * fx, y: c.frame.minY + c.frame.height * fy)
            if c.round && L.distance(p, c.center) > c.radius { continue }
            check(L.control(at: p, in: cs) == i, "\(what): a touch on \(c.label) at \(p) takes it (\(L.control(at: p, in: cs).map { cs[$0].label } ?? "none"))")
        }}
    }
    return inner
}
/// The line that says why no game has it (TouchPadRoom.note), where it has room: inside, off every control and the fold, in the
/// middle.
func checkNote(_ note: CGRect?, _ cs: [L.Control], inner: CGRect, fold: CGRect?, _ what: String) {
    guard let note else { return }
    let view = cs.first { $0.kind == .button(.view) }!, menu = cs.first { $0.kind == .button(.menu) }!
    check(inner.contains(note) && note.width >= 80 && note.width <= 280 && note.height >= (note.width < 96 ? 96 : 44), "\(what): the line inside, of a size to read (\(note))")
    for c in cs {
        let dx = max(0, max(note.minX, c.frame.minX) - min(note.maxX, c.frame.maxX)), dy = max(0, max(note.minY, c.frame.minY) - min(note.maxY, c.frame.maxY))
        check(hypot(dx, dy) >= L.tightGap - 0.5, "\(what): the line off \(c.label) (\(hypot(dx, dy)))")
    }
    if let fold { check(!note.intersects(fold), "\(what): the line off the fold") }
    // In the middle; or, with the face buttons too near it for the line, halfway between them and the D-pad.
    else {
        let middle = (view.center.x + menu.center.x) / 2, dpad = cs.first { $0.kind == .dpad }!.frame, west = cs.first { $0.kind == .button(.west) }!.frame
        check(abs(note.midX - middle) < 0.5 || (west.minX - L.tightGap - middle < 40 && abs(note.midX - (dpad.maxX + west.minX) / 2) < 0.5), "\(what): the line in the middle (\(note))")
    }
}
/// Every rule of arrangement A upright for the controls `cs` of an area of `size` clear of `insets` and `fold`; `what` names it.
func checkA(_ cs: [L.Control], size: CGSize, insets: L.Insets = L.Insets(), fold: CGRect? = nil, margins: [L.Margin] = L.usualMargins, _ what: String) {
    guard let inner = checkPlaced(cs, size: size, insets: insets, fold: fold, margins: margins, what) else { return }
    func at(_ k: L.Kind) -> L.Control { cs.first { $0.kind == k }! }
    let dpad = at(.dpad), ls = at(.stick(right: false)), rs = at(.stick(right: true))
    let faces = [at(.button(.south)), at(.button(.east)), at(.button(.west)), at(.button(.north))]
    let faceCentre = CGPoint(x: (faces[1].center.x + faces[2].center.x) / 2, y: (faces[0].center.y + faces[3].center.y) / 2)
    let left = insets.left, right = size.width - insets.right
    let mid = fold?.midX ?? (left + right) / 2
    // The D-pad at the outer left edge, the face buttons at the outer right edge, level with each other.
    check(dpad.frame.minX - left <= L.margin + 6, "\(what): the D-pad at the left edge (\(dpad.frame.minX - left))")
    check(right - faces[1].frame.maxX <= L.margin + 6, "\(what): the face buttons at the right edge (\(right - faces[1].frame.maxX))")
    check(abs(dpad.center.y - faceCentre.y) < 0.5, "\(what): the D-pad and the face buttons level")
    // The sticks below them and inward, mirrored, each on its own side of the middle (or the fold).
    check(ls.center.y > dpad.center.y - 0.5 && rs.center.y > faceCentre.y - 0.5, "\(what): the sticks below the D-pad and the face buttons")
    check(abs(ls.center.y - rs.center.y) < 0.5, "\(what): the sticks level")
    check(ls.center.x > dpad.center.x + ls.radius * 0.5 && rs.center.x < faceCentre.x - rs.radius * 0.5, "\(what): the sticks inset from the D-pad and the face buttons")
    check(abs((ls.center.x - left) - (right - rs.center.x)) < 0.5, "\(what): the sticks mirrored (\(ls.center.x - left), \(right - rs.center.x))")
    check(ls.frame.maxX <= mid && rs.frame.minX >= mid, "\(what): each stick on its side of the middle")
    check(ls.frame.maxY >= size.height - insets.bottom - L.margin - 6, "\(what): the sticks at the bottom")
    // Two thumbs' room: no more than a third of the way in wherever the D-pad and the face buttons leave room for that.
    if let roomy = L.controls(size: size, insets: insets, fold: fold, margins: margins, roomyOnly: true) {
        check(roomy == L.arranged(size: size, insets: insets, fold: fold, margins: margins), "\(what): the roomy arrangement where there is one")
        check(ls.center.x - left <= (right - left) / 3 + L.margin / 3 + 0.5, "\(what): the sticks a third of the way in at most (\(ls.center.x - left))")
    }
    // Shoulders and triggers in the top corners (the trigger at the corner), View and Menu at the top either side of the middle.
    let lt = at(.trigger(right: false)), lb = at(.button(.leftShoulder)), rt = at(.trigger(right: true)), rb = at(.button(.rightShoulder))
    check(lt.frame.minX - left <= L.margin + 0.5 && right - rt.frame.maxX <= L.margin + 0.5, "\(what): the triggers at the outer edges")
    for t in [lt, lb, rt, rb] { check(t.frame.minY - insets.top <= L.margin + t.frame.height + L.gap + 0.5 && t.frame.maxY < dpad.frame.minY, "\(what): \(t.label) at the top") }
    check(lb.frame.maxX <= mid && rb.frame.minX >= mid, "\(what): each shoulder on its side")
    let view = at(.button(.view)), menu = at(.button(.menu))
    check(view.frame.maxX <= (fold?.minX ?? mid) && menu.frame.minX >= (fold?.maxX ?? mid), "\(what): View and Menu either side of the middle")
    if abs(view.center.y - lb.center.y) < 0.01, view.frame.minX - lb.frame.maxX < 40 {
        // In the shoulders' row: the same space at both, and in a narrow area between them too.
        let space = view.frame.minX - lb.frame.maxX, middle = menu.frame.minX - view.frame.maxX
        check(space >= L.tightGap - 0.01 && abs(rb.frame.minX - menu.frame.maxX - space) < 0.51 && abs(menu.center.y - view.center.y) < 0.01, "\(what): View and Menu beside the shoulders (\(space))")
        check(abs(middle - space) < 0.51 || (middle >= 131.99 && abs(space - L.gap) < 0.51), "\(what): the middle clear for the trackpad (\(middle))")
    } else {
        check(view.frame.minY - insets.top <= L.margin + 4.5 && abs(menu.center.y - view.center.y) < 0.5 && dpad.frame.minY > view.frame.maxY,
              "\(what): View and Menu at the top, never between the D-pad and the face buttons")
        check(view.frame.maxX >= lb.frame.maxX && menu.frame.minX <= rb.frame.minX, "\(what): View and Menu between the shoulders")
    }
    checkNote(TouchPadRoom.note(controls: cs, fold: fold), cs, inner: inner, fold: fold, what)
    onMain(size: size, insets: insets, fold: fold, margins: margins, style: .upright, cs, what)
}
// The areas, from the real panes and the phone's own layout: upright the trackpad's place (the halves) or the trackpad's and
// the key row's (a phone); the panes on their side too, though they are arranged low now (below).
var areas: [(String, CGSize)] = [("Duo open sideways, its pane", CGSize(width: 935, height: 545)), ("Duo cover sideways", CGSize(width: 662, height: 390)),
                                 ("Duo cover sideways, the sketch", CGSize(width: 678, height: 466)), ("Duo cover sideways, its pane", CGSize(width: 575, height: 369)),
                                 ("Duo laptop, the trackpad", CGSize(width: 641, height: 300)), ("Duo laptop, the trackpad short", CGSize(width: 641, height: 230)),
                                 ("Duo open upright, the trackpad", CGSize(width: 641, height: 330)),
                                 ("iPhone sideways, its pane", CGSize(width: 836, height: 377)), ("iPhone SE sideways, its pane", CGSize(width: 600, height: 300)),
                                 ("iPad sideways", CGSize(width: 1350, height: 900)), ("iPad upright, the trackpad", CGSize(width: 1000, height: 420)),
                                 ("iPad mini upright, the trackpad", CGSize(width: 716, height: 380)), ("an iPad's narrow window, the trackpad", CGSize(width: 472, height: 300)), ("an iPad's Slide Over, the trackpad", CGSize(width: 292, height: 300))]
// A phone held upright: the trackpad's and the key row's place, from PhonePortraitLayout at each phone's stream screen (its
// screen less the top inset), and the Duo's cover upright.
for (name, size) in [("iPhone SE", CGSize(width: 375, height: 647)), ("iPhone 13 mini", CGSize(width: 375, height: 762)),
                     ("iPhone 15 Pro", CGSize(width: 393, height: 793)), ("iPhone 16 Pro Max", CGSize(width: 440, height: 894)),
                     ("iPhone Duo's cover upright", CGSize(width: 466, height: 648)), ("iPhone 17", CGSize(width: 402, height: 812))] {
    let phone = PhonePortraitLayout(size: size)
    let area = P.phoneArea(trackpad: phone.trackpad, keys: phone.keys, keyRowShown: false)
    check(area.minY == phone.keys.minY && area.maxY == phone.trackpad.maxY && area.width == phone.trackpad.width, "\(name): the key row's place and the trackpad's")
    check(area.maxY <= size.height && area.minY >= phone.strip.maxY, "\(name): under the thumbnails, never over the picture or row 1")
    areas.append(("\(name) upright, the key row and the trackpad", area.size))
}
for (name, size) in areas {
    let cs = L.controls(size: size)
    checkA(cs, size: size, name)
    // The cover sideways at the sketch's size: as large as the sketch's (sticks of 58 points or more).
    if size == CGSize(width: 678, height: 466) { check(cs[0].radius >= 56 && cs[1].radius >= 46, "the cover sideways: full-size sticks (\(cs[0].radius)) and D-pad (\(cs[1].radius))") }
}
// The safe area: the Duo's cover sideways with the camera's column at either edge and its pill; an iPhone's sides.
for (name, size, insets) in [("the cover, the column at the left", CGSize(width: 762, height: 466), L.Insets(top: 0, left: 84, bottom: 0, right: 0)),
                             ("the cover, the column at the right", CGSize(width: 762, height: 466), L.Insets(top: 0, left: 0, bottom: 0, right: 84)),
                             ("the cover upright, the pill", CGSize(width: 434, height: 240), L.Insets(top: 30, left: 0, bottom: 0, right: 0)),
                             ("an iPhone sideways full screen", CGSize(width: 932, height: 430), L.Insets(top: 0, left: 59, bottom: 21, right: 59)),
                             ("full screen, the swipe in's band", CGSize(width: 951, height: 669), L.Insets(top: 0, left: 16, bottom: 0, right: 0))] {
    checkA(L.controls(size: size, insets: insets), size: size, insets: insets, name)
}
// The book pose: the fold down the middle of the pane (40 points, the Duo's), and a wider one; and off centre.
for (name, fold) in [("the book pose", CGRect(x: 447.5, y: 0, width: 40, height: 545)), ("a wide fold", CGRect(x: 400, y: 0, width: 140, height: 545)),
                     ("a fold off centre", CGRect(x: 480, y: 0, width: 40, height: 545)), ("a fold to the right", CGRect(x: 600, y: 0, width: 40, height: 545))] {
    checkA(L.controls(size: CGSize(width: 935, height: 545), fold: fold), size: CGSize(width: 935, height: 545), fold: fold, name)
}
// Every size in between, every control in place and nothing overlapping: widths 375 to 1,400 from 220 tall, 350 to 374
// from 260 and 300 to 349 from 280 (the smallest real areas: an iPhone SE's key row and trackpad, 347 by 237; the Duo's cover upright,
// 434 by 182; an iPad's Slide Over trackpad, 292 by 300 and more).
var swept = 0
for w in stride(from: 300.0, through: 1400, by: 50) { for h in stride(from: w < 350 ? 280.0 : w < 375 ? 260.0 : 220.0, through: 1000, by: 40) {
    let size = CGSize(width: w, height: h)
    let cs = L.controls(size: size)
    let before = failures
    checkA(cs, size: size, "\(Int(w))×\(Int(h))")
    swept += 1
    if failures > before + 20 { break }
}}
print("gamepad: arrangement A checked in \(swept) sizes")
// MARK: On its side (TouchPadLayout.Style.side): the same parts low, by the bottom corners (Noah, 2026-12-22)

// A narrow place on its side with a fold off its middle, where L3's and R3's first places would lie on it (no device has one).
for fold in [CGRect(x: 103, y: 0, width: 24, height: 360), CGRect(x: 205, y: 0, width: 60, height: 360)] {
    let clicks = L.controls(size: CGSize(width: 350, height: 360), fold: fold, style: .side(.row)).filter { [.button(.leftStick), .button(.rightStick)].contains($0.kind) }
    check(clicks.count == 2 && clicks[0].frame.maxX <= fold.minX && clicks[1].frame.minX >= fold.maxX, "L3 and R3 either side of a fold off the middle: \(clicks.map(\.frame))")
}

/// Every rule of the arrangement on its side for the controls `cs` of an area of `size`; `what` names it.
func checkSide(_ cs: [L.Control], _ side: L.Side, size: CGSize, insets: L.Insets = L.Insets(), fold: CGRect? = nil,
               margins: [L.Margin] = L.usualMargins, _ what: String) {
    guard let inner = checkPlaced(cs, size: size, insets: insets, fold: fold, margins: margins, what) else { return }
    func at(_ k: L.Kind) -> L.Control { cs.first { $0.kind == k }! }
    let dpad = at(.dpad), ls = at(.stick(right: false)), rs = at(.stick(right: true))
    let faces = [at(.button(.south)), at(.button(.east)), at(.button(.west)), at(.button(.north))]
    let faceCentre = CGPoint(x: (faces[1].center.x + faces[2].center.x) / 2, y: (faces[0].center.y + faces[3].center.y) / 2)
    let left = insets.left, right = size.width - insets.right, foot = size.height - insets.bottom, edge = margins[0].edge
    let mid = fold?.midX ?? (left + right) / 2
    check(dpad.frame.minX - left <= edge + 4.5 && right - faces[1].frame.maxX <= edge + 4.5, "\(what): the D-pad and the face buttons at the outer edges")
    check(abs(dpad.center.y - faceCentre.y) < 0.5, "\(what): the D-pad and the face buttons level")
    // His earlier rule: the sticks inset and lower than both, mirrored, each on its own side of the middle (or the fold).
    check(ls.center.y - dpad.center.y >= ls.radius * 0.33 && abs(ls.center.y - rs.center.y) < 0.5, "\(what): the sticks lower than the D-pad and the face buttons (\(ls.center.y - dpad.center.y))")
    check(ls.center.x > dpad.center.x + ls.radius * 0.5 && rs.center.x < faceCentre.x - rs.radius * 0.5, "\(what): the sticks inset")
    check(abs((ls.center.x - left) - (right - rs.center.x)) < 0.5, "\(what): the sticks mirrored")
    check(ls.frame.maxX <= (fold?.minX ?? mid) && rs.frame.minX >= (fold?.maxX ?? mid), "\(what): each stick on its side of the middle")
    if let roomy = L.controls(size: size, insets: insets, fold: fold, margins: margins, style: .side(side), roomyOnly: true) {
        check(roomy == cs && ls.center.x - left <= (right - left) / 3 + L.margin / 3 + 0.5, "\(what): the sticks a third of the way in at most (\(ls.center.x - left))")
    }
    // Low and by the corners, however large the area: the sticks at its foot, everything within 353 points of that, and no
    // stick more than a thumb's reach in.
    let top = cs.map(\.frame.minY).min()!
    check(foot - ls.frame.maxY <= edge + 4.5 && ls.frame.maxY - top <= 353, "\(what): low (\(top) to \(ls.frame.maxY) of \(foot))")
    check(ls.center.x - left <= 287, "\(what): the sticks by the corners (\(ls.center.x - left))")
    // The triggers and shoulders right over the face buttons and as high over the D-pad, mirrored, the triggers at the edges.
    let lt = at(.trigger(right: false)), lb = at(.button(.leftShoulder)), rt = at(.trigger(right: true)), rb = at(.button(.rightShoulder))
    let over = faces[3].frame.minY - lb.frame.maxY
    check(over >= L.tightGap - 0.5 && over <= L.gap + 0.5, "\(what): the shoulders right over the face buttons (\(over))")
    check(lt.frame.minX - left <= edge + 0.5 && right - rt.frame.maxX <= edge + 0.5, "\(what): the triggers at the outer edges")
    let view = at(.button(.view)), menu = at(.button(.menu)), stacked = lt.frame.maxY < lb.frame.minY
    for (a, b) in [(lt, rt), (lb, rb)] + (fold == nil || !stacked ? [(view, menu)] : []) {
        check(abs(a.frame.minY - b.frame.minY) < 0.5 && abs((a.center.x - left) - (right - b.center.x)) < 0.5, "\(what): \(a.label) and \(b.label) mirrored")
    }
    if stacked {
        check(side == .stacked && abs(lt.frame.minX - lb.frame.minX) < 0.5, "\(what): LT above LB in the stacked arrangement alone")
        check(abs(view.center.y - ls.center.y) < 0.5 && view.frame.minX > ls.frame.maxX && menu.frame.maxX < rs.frame.minX
              && view.frame.maxX <= (fold?.minX ?? mid) && menu.frame.minX >= (fold?.maxX ?? mid), "\(what): View and Menu between the sticks")
    } else {
        check(abs(lt.frame.minY - lb.frame.minY) < 0.5 && lt.frame.maxX < lb.frame.minX, "\(what): LT beside LB, LT at the edge")
        let after = view.frame.minX - lb.frame.maxX
        check(abs(view.center.y - lb.center.y) < 0.5 && after >= L.tightGap - 0.5 && after <= L.gap + 0.5, "\(what): View and Menu at the ends of the row (\(after))")
    }
    checkNote(R.note(controls: cs, fold: fold, style: .side(side)), cs, inner: inner, fold: fold, what)
    onMain(size: size, insets: insets, fold: fold, margins: margins, style: .side(side), cs, what)
}
// Every size: each of the three, from 375 by 220 points (325 by 240) up.
var sideSwept = 0
for side in L.Side.allCases {
    for w in stride(from: 325.0, through: 1400, by: 25) { for h in stride(from: w < 375 ? 240.0 : 220.0, through: 1000, by: 60) {
        let size = CGSize(width: w, height: h), before = failures
        checkSide(L.controls(size: size, style: .side(side)), side, size: size, "\(side.rawValue), \(Int(w))×\(Int(h))")
        sideSwept += 1
        if failures > before + 20 { break }
    }}
}
print("gamepad: on its side checked in \(sideSwept) sizes")

// MARK: Where it stands (TouchPadRoom.standing): one place, in and out of Full Screen, on every screen and in every pose

typealias R = TouchPadRoom
/// A device held one way: its window and what iOS says of it there, in the window's space, and its layout with the controls
/// shown. `place`: where the controller belongs, in the window.
struct Held {
    var name: String, window: CGSize, safe: L.Insets, layout: R.Layout
    var hinge = DuoPosture.Hinge.unknown, fold: CGRect?, camera: CGRect?
    var place: CGRect
    /// What the stream screen hands over: with the controls shown its reader is inside the safe area but for the foot, hidden
    /// (Full Screen) it is the whole window, and iOS reports everything in the reader's own space.
    func screen(hidden: Bool) -> R.Screen {
        let x = hidden ? 0 : -safe.left, y = hidden ? 0 : -safe.top
        return R.Screen(size: hidden ? window : CGSize(width: window.width - safe.left - safe.right, height: window.height - safe.top), hidden: hidden,
                        safe: safe, posture: DuoPosture(hinge: hinge, fold: fold?.offsetBy(dx: x, dy: y)), camera: camera.map { [$0.offsetBy(dx: x, dy: y)] })
    }
    /// The controller there, its place in the window.
    func stands(hidden: Bool, _ side: L.Side) -> R.Standing {
        var s = R.standing(screen(hidden: hidden), layout, side: side)
        if !hidden { (s.rect, s.picture) = (s.rect.offsetBy(dx: safe.left, dy: safe.top), s.picture.offsetBy(dx: safe.left, dy: safe.top)) }
        return s
    }
}
func near(_ a: CGRect, _ b: CGRect) -> Bool {
    abs(a.minX - b.minX) < 0.01 && abs(a.minY - b.minY) < 0.01 && abs(a.width - b.width) < 0.01 && abs(a.height - b.height) < 0.01
}
func insets(_ t: CGFloat, _ l: CGFloat, _ b: CGFloat, _ r: CGFloat) -> L.Insets { L.Insets(top: t, left: l, bottom: b, right: r) }
/// An iPhone upright: its rows' own places (PhonePortraitLayout), in the window.
func phonePlace(_ window: CGSize, top: CGFloat, keyboard: CGFloat? = nil, keyRow: Bool = false) -> CGRect {
    let rows = PhonePortraitLayout(size: CGSize(width: window.width, height: window.height - top), keyboard: keyboard)
    return P.phoneArea(trackpad: rows.trackpad, keys: rows.keys, keyRowShown: keyRow).offsetBy(dx: 0, dy: top)
}
// The bars and the halves as Sill lays them out: 86 points and 78 on its side (BarMetrics); 180 for the halves' controls but
// for the trackpad, 14 in and 22 over the foot, 204, 14 and 16 in a narrow window (PortraitMetrics).
let wideBar = R.Layout.side(bar: 86), narrowBar = R.Layout.side(bar: 78)
let halves = R.Layout.halves(controls: 180, side: 14, foot: 22, aspect: 1.6), narrowHalves = R.Layout.halves(controls: 204, side: 14, foot: 16, aspect: 1.6)
let upright = R.Layout.phone(keyboard: nil, keyRowShown: false)
let duoSide = CGSize(width: 951, height: 669), duoUp = CGSize(width: 669, height: 951)
let coverUp = CGSize(width: 466, height: 678), coverSide = CGSize(width: 678, height: 466)
// What is kept of the cover's camera (CameraCorner.kept): upright the box and the pill, on its side the lens and 8 points
// round it, at the top left or, turned the other way, the bottom right.
let box = CGRect(x: 384, y: 0, width: 82, height: 170.4), lens = CGRect(x: 21.3, y: 21.3, width: 53, height: 53), otherLens = CGRect(x: 603.7, y: 391.7, width: 53, height: 53)
let flatFold = CGRect(x: 455.5, y: 0, width: 40, height: 669), acrossFold = CGRect(x: 0, y: 455.5, width: 669, height: 40)
let held: [Held] = [
    Held(name: "the Duo open flat, sideways", window: duoSide, safe: insets(0, 0, 34, 0), layout: wideBar, hinge: .fullyOpen, fold: flatFold,
         place: CGRect(x: 8, y: 94, width: 935, height: 567)),
    Held(name: "the Duo's book pose", window: duoSide, safe: insets(0, 0, 34, 0), layout: wideBar, hinge: .partiallyOpen, fold: flatFold,
         place: CGRect(x: 8, y: 94, width: 935, height: 567)),
    Held(name: "the Duo open flat, upright", window: duoUp, safe: insets(0, 0, 34, 0), layout: halves, hinge: .fullyOpen, fold: acrossFold,
         place: CGRect(x: 14, y: 582, width: 641, height: 347)),
    Held(name: "the Duo's laptop pose", window: duoUp, safe: insets(0, 0, 34, 0), layout: halves, hinge: .partiallyOpen, fold: acrossFold,
         place: CGRect(x: 14, y: 654, width: 641, height: 275)),
    Held(name: "the cover upright", window: coverUp, safe: insets(0, 0, 34, 84), layout: upright, hinge: .closed, camera: box,
         place: CGRect(x: 14, y: 398, width: 438, height: 264)),
    Held(name: "the cover upright, the keyboard up", window: coverUp, safe: insets(0, 0, 34, 84), layout: .phone(keyboard: nil, keyRowShown: true), hinge: .closed,
         camera: box, place: CGRect(x: 14, y: 452, width: 438, height: 210)),
    Held(name: "the cover upright, nothing read", window: coverUp, safe: insets(0, 0, 34, 84), layout: upright, hinge: .closed, place: CGRect(x: 14, y: 398, width: 354, height: 264)),
    Held(name: "the cover sideways", window: coverSide, safe: insets(0, 84, 34, 0), layout: narrowBar, hinge: .closed, camera: lens,
         place: CGRect(x: 0, y: 78, width: 678, height: 388)),
    Held(name: "the cover turned the other way", window: coverSide, safe: insets(0, 0, 34, 84), layout: narrowBar, hinge: .closed, camera: otherLens,
         place: CGRect(x: 8, y: 86, width: 578, height: 372)),
    Held(name: "the cover sideways, nothing read", window: coverSide, safe: insets(0, 84, 34, 0), layout: narrowBar, hinge: .closed, place: CGRect(x: 92, y: 86, width: 578, height: 372)),
    Held(name: "an iPhone upright", window: CGSize(width: 393, height: 852), safe: insets(59, 0, 34, 0), layout: upright, place: phonePlace(CGSize(width: 393, height: 852), top: 59)),
    Held(name: "an iPhone upright, the keyboard up", window: CGSize(width: 393, height: 852), safe: insets(59, 0, 34, 0), layout: .phone(keyboard: nil, keyRowShown: true),
         place: phonePlace(CGSize(width: 393, height: 852), top: 59, keyRow: true)),
    Held(name: "a large iPhone upright, Larger Picture", window: CGSize(width: 440, height: 956), safe: insets(62, 0, 34, 0), layout: .phone(keyboard: 320, keyRowShown: false),
         place: phonePlace(CGSize(width: 440, height: 956), top: 62, keyboard: 320)),
    Held(name: "an iPhone SE upright", window: CGSize(width: 375, height: 667), safe: insets(20, 0, 0, 0), layout: upright, place: phonePlace(CGSize(width: 375, height: 667), top: 20)),
    Held(name: "an iPhone sideways", window: CGSize(width: 852, height: 393), safe: insets(0, 59, 21, 59), layout: narrowBar, place: CGRect(x: 67, y: 86, width: 718, height: 299)),
    Held(name: "an iPhone SE sideways", window: CGSize(width: 667, height: 375), safe: insets(0, 0, 0, 0), layout: narrowBar, place: CGRect(x: 8, y: 86, width: 651, height: 281)),
    Held(name: "an iPad sideways", window: CGSize(width: 1366, height: 1024), safe: insets(32, 0, 20, 0), layout: wideBar, place: CGRect(x: 8, y: 126, width: 1350, height: 890)),
    Held(name: "an iPad upright", window: CGSize(width: 1024, height: 1366), safe: insets(32, 0, 20, 0), layout: halves, place: CGRect(x: 14, y: 857, width: 996, height: 487)),
    Held(name: "an iPad's narrow window", window: CGSize(width: 507, height: 1024), safe: insets(32, 0, 20, 0), layout: narrowHalves, place: CGRect(x: 14, y: 716, width: 479, height: 292)),
    // The windows of the photos of 2026-12-24 (safe area 24 over, 20 under): under half of them the controller had 156 and 201
    // points of height, and its controls lay on one another. The picture gives it 290 (347 across) and 224 (533 across).
    Held(name: "an iPad mini's narrowest window", window: CGSize(width: 375, height: 744), safe: insets(24, 0, 20, 0), layout: narrowHalves, place: CGRect(x: 14, y: 438, width: 347, height: 290)),
    Held(name: "an iPad Pro's narrowest window", window: CGSize(width: 375, height: 834), safe: insets(24, 0, 20, 0), layout: narrowHalves, place: CGRect(x: 14, y: 528, width: 347, height: 290)),
    Held(name: "an iPad mini's half window", window: CGSize(width: 561, height: 744), safe: insets(24, 0, 20, 0), layout: narrowHalves, place: CGRect(x: 14, y: 504, width: 533, height: 224)),
    // As it was: it fits under half of it.
    Held(name: "an iPad Pro's half window", window: CGSize(width: 600, height: 834), safe: insets(24, 0, 20, 0), layout: halves, place: CGRect(x: 14, y: 587, width: 572, height: 225)),
    Held(name: "an iPad mini upright", window: CGSize(width: 744, height: 1133), safe: insets(24, 0, 20, 0), layout: halves, place: CGRect(x: 14, y: 737, width: 716, height: 374)),
    Held(name: "an iPad mini sideways", window: CGSize(width: 1133, height: 744), safe: insets(24, 0, 20, 0), layout: wideBar, place: CGRect(x: 8, y: 118, width: 1117, height: 618)),
    Held(name: "an iPad Pro upright", window: CGSize(width: 834, height: 1210), safe: insets(24, 0, 20, 0), layout: halves, place: CGRect(x: 14, y: 775, width: 806, height: 413)),
    Held(name: "an iPad Pro sideways", window: CGSize(width: 1210, height: 834), safe: insets(24, 0, 20, 0), layout: wideBar, place: CGRect(x: 8, y: 118, width: 1194, height: 708))]
/// The least room between the picture and the controller under it, over every area upright.
var nearest = CGFloat.infinity
for h in held { for side in L.Side.allCases {
    let shown = h.stands(hidden: false, side), full = h.stands(hidden: true, side), cs = shown.controls
    let sideways: Bool
    if case .side = h.layout { sideways = true } else { sideways = false }
    if !sideways, side != .row { continue }
    let what = h.name + (sideways ? ", \(side.rawValue)" : "")
    check(near(shown.rect, h.place), "\(what): its place (\(shown.rect), not \(h.place))")
    // Noah, 2026-12-22: "I wouldn't move the buttons up when you fullscreen … Use the same locations as when not in full screen."
    check(near(full.rect, shown.rect), "\(what): the same place in Full Screen (\(full.rect), outside it \(shown.rect))")
    check(full.controls == cs && full.style == shown.style, "\(what): every control where it is outside Full Screen")
    check(shown.style == (sideways ? .side(side) : .upright), "\(what): low on its side alone")
    if sideways {
        checkSide(cs, side, size: shown.rect.size, insets: shown.insets, fold: shown.fold, margins: shown.margins, what)
    } else {
        checkA(cs, size: shown.rect.size, insets: shown.insets, fold: shown.fold, margins: shown.margins, what)
    }
    // The picture's touches (Noah, 2026-12-25: "when the Device is in portrait and the controls don't overlap at all with the
    // screen, I think the picture could be touchable same as when the controller is not active"): upright, and nowhere else.
    check(R.pictureTakesTouches(shown) == !sideways, "\(what): the picture \(sideways ? "takes no touch, under the controller" : "takes touches, clear of the controller") (\(shown.picture), \(shown.rect))")
    check(!R.pictureTakesTouches(full) && full.picture == CGRect(origin: .zero, size: h.window), "\(what): in Full Screen it takes none")
    check(shown.picture.width >= 100 && shown.picture.height >= 100 && CGRect(origin: .zero, size: h.window).contains(shown.picture), "\(what): the picture's place inside the window (\(shown.picture))")
    if sideways { check(shown.picture == shown.rect, "\(what): the controller over the whole picture") } else {
        // No control's touch area reaches the picture either, so no finger there is ever a control's.
        for c in cs { check(c.hit.offsetBy(dx: shown.rect.minX, dy: shown.rect.minY).minY > shown.picture.maxY, "\(what): \(c.label)'s touch under the picture") }
        nearest = min(nearest, shown.rect.minY - shown.picture.maxY)
    }
    // Off the fold that is in the way, off the camera, over the home indicator, inside the safe area but for the cover's column.
    let folded = h.hinge == .partiallyOpen ? h.fold : nil
    check((shown.fold != nil) == (sideways && folded != nil), "\(what): the fold told where it runs down the picture")
    if let fold = shown.fold, let folded {
        check(near(fold.offsetBy(dx: shown.rect.minX, dy: 0), CGRect(x: folded.minX, y: fold.minY, width: folded.width, height: folded.height)), "\(what): the fold where it is (\(fold))")
    }
    for c in cs {
        let frame = c.frame.offsetBy(dx: shown.rect.minX, dy: shown.rect.minY), hit = c.hit.offsetBy(dx: shown.rect.minX, dy: shown.rect.minY)
        if let folded { check(!frame.intersects(folded), "\(what): \(c.label) off the fold (\(frame))") }
        if let camera = h.camera { check(!hit.intersects(camera), "\(what): \(c.label) off the camera") }
        check(frame.maxY <= h.window.height - h.safe.bottom && frame.minY >= h.safe.top, "\(what): \(c.label) over the home indicator (\(frame.maxY))")
        check(shown.wide || (frame.minX >= h.safe.left && frame.maxX <= h.window.width - h.safe.right), "\(what): \(c.label) inside the safe area's sides")
    }
    // On the cover with its camera read clear of the place, the whole width of the screen, as the rows have it.
    let wide = h.name == "the cover sideways" || h.name.hasPrefix("the cover upright") && h.camera != nil
    check(shown.wide == wide && (wide ? shown.margins == R.coverMargins : shown.margins == L.usualMargins), "\(what): \(wide ? "from edge to edge" : "the usual margins")")
    if wide {
        let xs = cs.map { ($0.frame.minX + shown.rect.minX, $0.frame.maxX + shown.rect.minX) }
        let left = xs.map(\.0).min()!, right = h.window.width - xs.map(\.1).max()!
        check(abs(left - 14) < 0.5 && abs(right - 14) < 0.5, "\(what): 14 points from both edges, as the rows (\(left), \(right))")
        check(abs(xs[1].0 - 18) < 0.5 && abs(h.window.width - xs[4].1 - 18) < 0.5, "\(what): the D-pad and B at the edges")
        for (a, b) in [(0, 2), (7, 9), (8, 10), (11, 12)] {
            check(abs(xs[a].0 + xs[b].1 - h.window.width) < 0.5, "\(what): \(cs[a].label) and \(cs[b].label) mirrored about the screen's middle")
        }
    }
}}
print("gamepad: upright the picture ends \(nearest) points or more over the controller")
check(R.pictureTakesTouches(nil), "with no controller on screen the picture takes every touch")
do {
    // The rule is the two places alone: apart it takes touches, a sliver shared is apart, a point is not.
    var s = held.first { $0.name == "an iPad upright" }!.stands(hidden: false, .row)
    for (over, takes) in [(-20.0, true), (0, true), (0.4, true), (1, false), (200, false)] {
        s.picture = CGRect(x: 8, y: 8, width: 500, height: s.rect.minY - 8 + over)
        check(R.pictureTakesTouches(s) == takes, "a picture \(over) points into the controller's place takes \(takes ? "touches" : "none")")
    }
    // The picture's pane where the layouts draw it: 8 points in on the halves, a phone's own room for it.
    func picture(_ name: String) -> CGRect { held.first { $0.name == name }!.stands(hidden: false, .row).picture }
    check(picture("the Duo's laptop pose") == CGRect(x: 8, y: 8, width: 653, height: 439), "the laptop pose: the picture over the fold (\(picture("the Duo's laptop pose")))")
    let phone = PhonePortraitLayout(size: CGSize(width: 393, height: 793)).picture.offsetBy(dx: 0, dy: 59)
    check(near(picture("an iPhone upright"), phone), "an iPhone upright: its rows' picture (\(picture("an iPhone upright")))")
}
do {
    func stands(_ name: String) -> (Held, R.Standing) { let h = held.first { $0.name == name }!; return (h, h.stands(hidden: false, .row)) }
    // What Noah saw on the cover: the column kept clear all the way down, nothing past it and small sticks. And now.
    let (up, now) = stands("the cover upright"), (side, sideNow) = stands("the cover sideways")
    var kept = now
    (kept.insets, kept.margins) = (insets(0, 2, 18, 70), L.usualMargins)
    check(kept.controls.map { $0.frame.maxX + kept.rect.minX }.max()! <= 382 && kept.controls[0].radius <= 38, "before, upright: nothing past the column's edge, small sticks")
    check(now.controls[0].radius >= 44 && sideNow.controls[0].radius == L.Sizes.full.stick, "the cover: sticks of 45 upright (\(now.controls[0].radius)), full size sideways")
    // What is kept of the camera ending at the place's top, reaching into it, or beside it all: from edge to edge only in the
    // first, and never over it.
    for (why, camera, wide) in [("down to its top", CGRect(x: 384, y: 0, width: 82, height: 398), true), ("into its top", CGRect(x: 384, y: 0, width: 82, height: 420), false),
                                ("beside it", CGRect(x: 384, y: 300, width: 82, height: 170), false)] {
        var h = up
        h.camera = camera
        let s = h.stands(hidden: false, .row)
        check(s.wide == wide, "the cover upright, the camera \(why): \(wide ? "from edge to edge" : "the column kept clear")")
        for c in s.controls { check(!c.frame.offsetBy(dx: s.rect.minX, dy: s.rect.minY).intersects(camera), "the cover upright, the camera \(why): \(c.label) off it") }
    }
    check(R.overlaps(CGRect(x: 0, y: 0, width: 50, height: 50), CGRect(x: 0, y: 49, width: 50, height: 50)) && !R.overlaps(CGRect(x: 0, y: 0, width: 50, height: 50), CGRect(x: 0, y: 49.6, width: 50, height: 50))
          && !R.overlaps(CGRect(x: 0, y: 0, width: 50, height: 50), CGRect(x: 60, y: 0, width: 50, height: 50)), "a point shared is an overlap, a sliver or nothing none")
    var other = side
    other.camera = CGRect(x: 21.3, y: 60, width: 53, height: 53)
    check(!other.stands(hidden: false, .row).wide && other.stands(hidden: false, .row).rect.minX == 92, "the cover sideways, the camera beside the picture: the column kept clear")
    // Upright on the inner screen it stays as Noah has it ("looks good!"): these insets, the usual margins.
    for (name, foot) in [("the Duo open flat, upright", 12.0), ("the Duo's laptop pose", 12.0)] {
        let s = stands(name).1
        check(s.insets == insets(0, 2, foot, 0) && s.style == .upright, "\(name): as it was (\(s.insets))")
    }
    // Low: on the Duo's inner screen on its side everything in the lower half of the screen, but for the triggers' row.
    let (inner, low) = stands("the Duo open flat, sideways")
    let tops = low.controls.map { $0.frame.minY + low.rect.minY }
    check(tops.min()! >= 325 && low.controls[1].center.y + low.rect.minY >= inner.window.height * 0.69, "the Duo open flat, sideways: low (\(tops.min()!), the D-pad at \(low.controls[1].center.y + low.rect.minY))")
    check(low.controls[0].radius == L.Sizes.full.stick, "the Duo open flat, sideways: full size")
    // The three drawn for him, each lower than the one before.
    let heights = [L.Side.stacked, .row, .lowest].map { inner.stands(hidden: false, $0).controls.map(\.frame.minY).min()! }
    check(heights[0] + 40 < heights[1] && heights[1] + 40 < heights[2], "stacked, in a row, the lowest: each lower (\(heights))")
    // The picture's shape while Full Screen gives the Desktop another: the place follows it only through `aspect`, which
    // StreamScreen holds as it was (a taller picture pushes the trackpad down).
    var tall = stands("the Duo open flat, upright").0
    tall.layout = .halves(controls: 180, side: 14, foot: 22, aspect: 0.7)
    check(tall.stands(hidden: false, .row).rect.minY > 700, "a tall picture's trackpad begins lower")
    // The line that says why no game has it has room in every pose of the Duo and on an iPad.
    for name in ["the Duo open flat, sideways", "the Duo's book pose", "the Duo open flat, upright", "the Duo's laptop pose", "the cover upright", "the cover sideways", "an iPad sideways", "an iPad upright",
                 "an iPad mini's narrowest window", "an iPad Pro's narrowest window", "an iPad mini's half window"] {
        let s = stands(name).1
        check(R.note(controls: s.controls, fold: s.fold, style: s.style) != nil, "\(name): room for the line")
    }
}

// MARK: No control on another, in any window (the photos of 2026-12-24)

/// Every control there once, inside `area` and off every other. `least`: at its least size or larger, the usual gap apart.
func checkClear(_ cs: [L.Control], area: CGRect, least: Bool, _ what: String) {
    check(cs.count == 15, "\(what): every control (\(cs.count))")
    for c in cs {
        check(area.insetBy(dx: -0.01, dy: -0.01).contains(c.frame), "\(what): \(c.label) inside (\(c.frame) in \(area))")
        check(c.hit.width >= L.minHit && c.hit.height >= L.minHit, "\(what): \(c.label) 44 points to the touch")
        check(L.control(at: c.center, in: cs).map { cs[$0].kind } == c.kind, "\(what): a touch on \(c.label) takes it")
    }
    for i in cs.indices { for j in cs.indices where j > i {
        check(L.apart(cs[i], cs[j]) >= (least ? L.tightGap - 0.5 : 2), "\(what): \(cs[i].label) off \(cs[j].label) (\(L.apart(cs[i], cs[j])))")
    }}
    if least, cs.count == 15 { check(cs[3].radius >= L.Sizes.least.face && cs[0].radius >= L.Sizes.least.stick, "\(what): none under its least size (\(cs[3].radius), \(cs[0].radius))") }
}
func checkClear(_ s: R.Standing, least: Bool, _ what: String) {
    checkClear(s.controls, area: CGRect(x: s.insets.left, y: s.insets.top, width: s.rect.width - s.insets.left - s.insets.right,
                                        height: s.rect.height - s.insets.top - s.insets.bottom), least: least, what)
}
/// The layout a window of an iPad's gets (DuoLayout.of: upright under 600 points across the narrow halves; on its side under 560
/// tall the lower bar), with `top` and `foot` of safe area.
func padWindow(_ w: CGFloat, _ h: CGFloat, top: CGFloat = 24, foot: CGFloat = 20) -> R.Standing {
    let size = CGSize(width: w, height: h - top)
    let layout = size.width > size.height ? (size.height < 560 ? narrowBar : wideBar) : (size.width < 600 ? narrowHalves : halves)
    return R.standing(R.Screen(size: size, hidden: false, safe: insets(top, 0, foot, 0)), layout)
}
// Every window an iPad can give Sill, 320 points across to a large iPad's whole screen: at its least size or larger in every one
// 650 points tall or taller (an iPad's shortest screen is 744) and in every one on its side 384 or taller; in a shorter one
// smaller, never on one another.
var windows = 0, smallest: CGFloat = 99
for w in stride(from: 320.0, through: 1376, by: 11) { for h in stride(from: 400.0, through: 1376, by: 16) {
    for (top, foot) in [(24.0, 20.0), (32, 25), (0, 0)] {
        let s = padWindow(w, h, top: top, foot: foot), before = failures
        checkClear(s, least: w > h - top ? h >= 384 : h >= 650, "an iPad's window, \(Int(w))×\(Int(h)), \(Int(top)) over, \(Int(foot)) under")
        smallest = min(smallest, s.controls.count > 3 ? s.controls[3].radius : 0)
        windows += 1
        if failures > before + 5 { break }
    }
}}
print("gamepad: \(windows) iPad windows, the smallest face button \((2 * smallest).rounded()) points across")
// Where the picture gives way: only on an iPad, only where the controller needs it, and never more than that.
for (name, w, h, side, controls) in [("the mini's narrowest", 375.0, 720.0, 14.0, 204.0), ("the mini's half", 561, 720, 14, 204), ("the Pro's half", 600, 810, 14, 180),
                                     ("the mini upright", 744, 1109, 14, 180), ("a short one", 450, 460, 14, 204)] {
    let size = CGSize(width: w, height: h), natural = DuoPosture.portraitSplit(size, .inferred, aspect: 1.6, controls: controls)
    let split = R.halves(natural, size: size, fold: .inferred, controls: controls, side: side), room = h - split.controls - controls, need = R.leastRoom(width: w - 2 * side)
    check(split.picture == split.controls && split.picture <= natural.picture && split.picture >= 100, "\(name): the picture no larger than half, no smaller than a strip (\(split))")
    check(split == natural ? room >= need : (abs(room - need) < 1.01 || split.picture == 100), "\(name): the room the controller needs and no more (\(room), \(need))")
    for fold in [FoldInfo.known(nil), .known(CGRect(x: 0, y: h / 2 - 20, width: w, height: 40))] {
        check(R.halves(natural, size: size, fold: fold, controls: controls, side: side) == natural, "\(name): on the Duo the halves split where its hinge says")
    }
}
check(R.leastRoom(width: 300) == 290 && R.leastRoom(width: 350) == 290 && R.leastRoom(width: 420) == 224 && R.leastRoom(width: 900) == 224 && R.leastRoom(width: 385) == 257, "the room by the place's width")
// The narrowest window's picture is nearly all an iPhone's of its width has across it (16:10: 240 points with its margins).
check(padWindow(375, 744).rect.minY + 16 - 204 >= 226, "the mini's narrowest window: the picture keeps 226 points")
// Every iPhone, upright (the keyboard down) and on its side.
for (name, w, h, top, foot, sides) in [("SE", 375.0, 667.0, 20.0, 0.0, 0.0), ("13 mini", 375, 812, 50, 34, 50), ("16e", 390, 844, 47, 34, 47), ("16", 393, 852, 59, 34, 59),
                                       ("17", 402, 874, 62, 34, 62), ("Air", 420, 912, 68, 34, 68), ("14 Plus", 428, 926, 47, 34, 47), ("16 Plus", 430, 932, 59, 34, 59),
                                       ("17 Pro Max", 440, 956, 62, 34, 62)] {
    let up = R.standing(R.Screen(size: CGSize(width: w, height: h - top), hidden: false, safe: insets(top, 0, foot, 0)), upright)
    checkClear(up, least: true, "iPhone \(name) upright")
    let across = R.Screen(size: CGSize(width: h - 2 * sides, height: w), hidden: false, safe: insets(0, sides, foot == 0 ? 0 : 21, sides))
    checkClear(R.standing(across, narrowBar), least: true, "iPhone \(name) on its side")
}
// Smaller than everything's least, either way: the whole arrangement smaller, its parts still apart and inside, off the fold.
for side in [L.Style.upright, .side(.row)] {
    for w in stride(from: 180.0, through: 700, by: 40) { for h in stride(from: 120.0, through: 280, by: 20) {
        let size = CGSize(width: w, height: h), keep = insets(3, 2, 8, 0)
        let cs = L.controls(size: size, insets: keep, style: side, trackpad: false)
        checkClear(cs, area: CGRect(x: 2, y: 3, width: w - 2, height: h - 11), least: false, "\(side), \(Int(w))×\(Int(h))")
        // Still its own arrangement: View at the end of the shoulders' row on its side, by the middle upright.
        if w >= 460, let view = cs.first(where: { $0.kind == .button(.view) }), let lb = cs.first(where: { $0.kind == .button(.leftShoulder) }) {
            let after = view.frame.minX - lb.frame.maxX
            check(side == .upright ? after > 10.5 : after <= 10.5 && abs(view.center.y - lb.center.y) < 0.5, "\(side), \(Int(w))×\(Int(h)): View where it belongs (\(after))")
        }
    }}
}
do {
    let size = CGSize(width: 500, height: 150)
    for fold in [CGRect(x: 230, y: 0, width: 40, height: 150), CGRect(x: 180, y: 0, width: 140, height: 150)] {
        let cs = L.controls(size: size, fold: fold)
        checkClear(cs, area: CGRect(origin: .zero, size: size), least: false, "a short place with a fold \(fold.width) across")
        for c in cs { check(!c.frame.intersects(fold), "a short place with a fold \(fold.width) across: \(c.label) off it") }
    }
    check(L.controls(size: CGSize(width: 40, height: 30)).isEmpty, "nothing where no thumb could use it")
}
// Upright the line is under View and Menu; where it has no room there, Settings alone says it.
for (name, size, room) in [("Duo laptop", CGSize(width: 641, height: 300), true), ("iPhone 15 Pro upright", CGSize(width: 365, height: 345), true),
                           ("iPhone SE upright", CGSize(width: 347, height: 237), true), ("Slide Over", CGSize(width: 292, height: 300), false)] {
    check((R.note(controls: L.controls(size: size)) != nil) == room, "\(name): \(room ? "room" : "no room") for the line")
}
check(R.note(controls: []) == nil, "no controls, no line")
// A line narrower than 96 points wraps to so many lines that it needs 96 down too: 87 across, it is there from there on alone.
for h in stride(from: 253.0, through: 301, by: 6) {
    let note = R.note(controls: L.controls(size: CGSize(width: 330, height: h), trackpad: false))
    check(note == nil ? h < 268 : note!.width < 96 && note!.height >= 96, "330×\(Int(h)): a narrow line where it is tall enough alone (\(String(describing: note)))")
}
// Beside a fold as wide as a low pane leaves little room for: L3 and R3 off it, though the places tried first are on it.
for (w, h, fold) in [(565.0, 193.0, CGRect(x: 192.5, y: 0, width: 180, height: 193)), (565, 180, CGRect(x: 319, y: 0, width: 40, height: 180))] {
    for c in L.controls(size: CGSize(width: w, height: h), fold: fold) where c.kind == .button(.leftStick) || c.kind == .button(.rightStick) {
        check(!c.frame.intersects(fold), "\(Int(w))×\(Int(h)), a fold from \(fold.minX) to \(fold.maxX): \(c.label) off it (\(c.frame))")
    }
}

// The largest that fits: a sideways phone's pane gets full-size controls; a roomier one never smaller ones.
check(L.controls(size: CGSize(width: 836, height: 377))[0].radius >= 48, "an iPhone sideways: large sticks (\(L.controls(size: CGSize(width: 836, height: 377))[0].radius))")
for (name, size) in [("the cover sideways", CGSize(width: 575, height: 369)), ("the laptop pose's trackpad", CGSize(width: 641, height: 300)),
                     ("the book pose's pane", CGSize(width: 935, height: 545))] {
    check(L.controls(size: size, roomyOnly: true) != nil, "\(name): the sticks two thumbs apart")
}
check(L.controls(size: CGSize(width: 1350, height: 900))[0].radius == L.Sizes.full.stick, "an iPad sideways: full-size sticks")
// The D-pad for a thumb: as large as the face buttons' room lets it be, 80 points across at the very least.
check(L.Sizes.full.pad >= 64 && L.Sizes.least.pad >= 40 && L.Sizes.full.pad <= L.Sizes.full.faceReach, "the D-pad's sizes")
check(L.Sizes.at(0) == L.Sizes.least && L.Sizes.at(1) == L.Sizes.full, "the sizes from the least to the full")
check(2 * L.Sizes.least.face >= 42 && L.Sizes.least.spread * 2.0.squareRoot() >= max(52, 2 * L.Sizes.least.face + L.gap),
      "the least face buttons: 42 across, the gap apart, and a 52-point circle of each nearer it than any other")
check(L.Sizes.least.tab.height >= 30 && L.Sizes.least.tabWidth >= 44 && 2 * L.Sizes.least.small >= 30 && 2 * L.Sizes.least.stick >= 68, "the least tabs, View and Menu, and sticks")
// The D-pad and the face buttons go up to give the sticks two thumbs' room: at 592 by 377 at full size, at mid height the
// sticks would sit 205 points in, more than a third of 560; raised under the tabs, 171.
check(L.arrange(.full, rows: .init(stacked: false, viewBetween: false), margin: L.margin, gap: L.gap, size: CGSize(width: 592, height: 377),
                insets: .init(), fold: nil, roomy: true) != nil, "the D-pad and the face buttons raised for the sticks' room")
// The tabs stacked where the area is tall enough, side by side where it is short.
do {
    let tall = L.controls(size: CGSize(width: 935, height: 545)), short = L.controls(size: CGSize(width: 641, height: 230))
    check(tall[7].frame.maxY < tall[8].frame.minY && abs(tall[7].frame.minX - tall[8].frame.minX) < 0.5, "a tall area: LT above LB")
    check(abs(short[7].frame.minY - short[8].frame.minY) < 0.5 && short[7].frame.maxX < short[8].frame.minX, "a short area: LT beside LB, LT at the edge")
}

// What the controller takes the place of, upright (Noah, 2026-12-20: "this should completely replace it").
check(!P.trackpadShown(controllerOn: true) && P.trackpadShown(controllerOn: false), "no trackpad while it is on; the trackpad back when off")
check(!P.phoneKeyRowShown(controllerOn: true, keyboardUp: false) && P.phoneKeyRowShown(controllerOn: true, keyboardUp: true)
      && P.phoneKeyRowShown(controllerOn: false, keyboardUp: false) && P.phoneKeyRowShown(controllerOn: false, keyboardUp: true),
      "a phone's key row: gone into the controller's place while it is on and the keyboard is down, back with the keyboard")
check(P.phoneArea(trackpad: CGRect(x: 14, y: 500, width: 365, height: 277), keys: CGRect(x: 14, y: 446, width: 365, height: 44), keyRowShown: true)
        == CGRect(x: 14, y: 500, width: 365, height: 277), "with the key row shown, the trackpad's place alone")

do {
    // Two touch areas over one point: the control whose centre is nearer takes it.
    let a = L.Control(kind: .button(.south), frame: CGRect(x: 0, y: 0, width: 40, height: 40), hit: CGRect(x: -10, y: -10, width: 100, height: 60), label: "A")
    let b = L.Control(kind: .button(.east), frame: CGRect(x: 50, y: 0, width: 40, height: 40), hit: CGRect(x: 0, y: -10, width: 100, height: 60), label: "B")
    check(L.control(at: CGPoint(x: 30, y: 20), in: [a, b]) == 0 && L.control(at: CGPoint(x: 60, y: 20), in: [a, b]) == 1,
          "of two touch areas over a point, the nearer control takes it")
}

// Sticks and the D-pad
check(L.stick(offset: CGVector(dx: 2, dy: 2), radius: 60) == (0, 0), "a stick's dead zone")
check(L.stick(offset: CGVector(dx: 60, dy: 0), radius: 60) == (32767, 0), "full right at the rim")
check(L.stick(offset: CGVector(dx: 0, dy: -120), radius: 60) == (0, 32767), "up is positive y, held to the rim")
check(L.stick(offset: CGVector(dx: 0, dy: 60), radius: 60).y == -32767, "down is negative y")
let halfway = L.stick(offset: CGVector(dx: 30, dy: 0), radius: 60).x
check(halfway > 14000 && halfway < 17000, "halfway out reads about half: \(halfway)")
check(L.stick(offset: CGVector(dx: 5, dy: 5), radius: 0) == (0, 0), "no radius, nothing")
check(L.dpad(offset: CGVector(dx: 3, dy: 3), radius: 50) == [], "the D-pad's dead zone")
let ways: [(CGFloat, CGFloat, PadButtons)] = [(40, 0, .right), (30, -30, [.right, .up]), (0, -40, .up), (-30, -30, [.up, .left]), (-40, 0, .left),
                                              (-30, 30, [.left, .down]), (0, 40, .down), (30, 30, [.down, .right]), (40, -10, .right), (-40, 12, .left)]
for (dx, dy, want) in ways { check(L.dpad(offset: CGVector(dx: dx, dy: dy), radius: 50) == want, "the D-pad at (\(dx), \(dy)): \(L.dpad(offset: CGVector(dx: dx, dy: dy), radius: 50).rawValue)") }

// Every angle has its way, and a turn round the D-pad passes all eight in order without a gap.
do {
    var held: PadButtons = [], seen: [PadButtons] = []
    for degree in stride(from: 0.0, through: 720, by: 1) {
        let a = degree * .pi / 180, at = CGVector(dx: 40 * cos(a), dy: -40 * sin(a))
        let plain = L.dpad(offset: at, radius: 72)
        check(!plain.isEmpty && L.dpadWays.contains(plain), "the D-pad at \(degree)°: one of the eight ways")
        held = L.dpad(offset: at, radius: 72, was: held)
        check(!held.isEmpty, "the D-pad at \(degree)°: a direction held all the way round")
        if seen.last != held { seen.append(held) }
    }
    check(seen.count == 17 && Array(seen.prefix(8)) == L.dpadWays && seen[8] == .right, "round the D-pad: eight ways in order, each once a turn (\(seen.count))")
    // A thumb on the line between two keeps the one it holds, both ways; past it by more than `dpadStay` it changes.
    func at(_ degree: Double, _ was: PadButtons, reach: CGFloat = 40) -> PadButtons {
        L.dpad(offset: CGVector(dx: reach * cos(degree * .pi / 180), dy: -reach * sin(degree * .pi / 180)), radius: 72, was: was)
    }
    check(at(25, .right) == .right && at(20, [.right, .up]) == [.right, .up], "on the line between two: the one held stays")
    check(at(29, .right) == [.right, .up] && at(16, [.right, .up]) == .right, "past the line: the next")
    check(at(-25, .right) == .right && at(-29, .right) == [.down, .right] && at(181, .left) == .left && at(-179, .left) == .left, "the same below and at the far side")
    // The lower ways too, whose angles are counted the other way round (down is -90°, the sixth way 270°): one held stays on
    // its lines, both of them, as the upper ones do.
    check(at(-155, .left) == .left && at(-65, .down) == .down && at(-115, .down) == .down && at(-20, [.down, .right]) == [.down, .right],
          "on the lines of the lower half: the one held stays")
    check(at(-151, .left) == [.left, .down] && at(-61, .down) == [.down, .right] && at(-119, .down) == [.left, .down], "past them: the next")
    check(at(0, .right, reach: 72 * 0.2) == .right && at(0, [], reach: 72 * 0.2) == [] && at(0, .right, reach: 72 * 0.14) == [],
          "rolling over the middle: held to 15 % of the way, taken from 25 %")
}

// What lights of the D-pad (Noah, 2026-12-24: "when you click one of the diagonals on the D pad, the rectangles overlap, so make them
// smaller when selected"): counted over a fine grid of points round its middle.
do {
    let r: CGFloat = 66, half = r * L.dpadHalf, reach = r * L.dpadReach
    func lights(_ held: PadButtons) -> CGPath { L.dpadLight(held, radius: r) }
    var points: [CGPoint] = []
    for x in stride(from: -r, through: r, by: 0.5) { for y in stride(from: -r, through: r, by: 0.5) { points.append(CGPoint(x: x + 0.13, y: y + 0.17)) } }
    let arms: [PadButtons] = [.up, .right, .down, .left]
    var twice = 0, off = 0, lost = 0
    for p in points {
        let lit = arms.filter { lights($0).contains(p) }
        if lit.count > 1 { twice += 1 }
        if !lit.isEmpty, !((abs(p.x) <= half && abs(p.y) <= reach) || (abs(p.y) <= half && abs(p.x) <= reach)) { off += 1 }
        for way in L.dpadWays where lights(way).contains(p) != lit.contains(where: { way.contains($0) }) { lost += 1 }
    }
    check(twice == 0, "no point lights for two arms (\(twice))")
    check(off == 0, "what lights stays on the cross (\(off))")
    check(lost == 0, "a diagonal lights its two arms and nothing else (\(lost))")
    check(lights([]).isEmpty, "nothing held, nothing lit")
    let up = lights(.up)
    check(up.contains(CGPoint(x: 0, y: -reach + 1)) && up.contains(CGPoint(x: half - 1, y: -r * 0.6)) && !up.contains(CGPoint(x: 0, y: 1)), "up is up, to the arm's end and over its whole width, and not past the middle")
    check(lights(.right).contains(CGPoint(x: r * 0.6, y: 0)) && lights(.down).contains(CGPoint(x: 0, y: r * 0.6)) && lights(.left).contains(CGPoint(x: -r * 0.6, y: 0)), "each way its own arm")
}

// The tracker: fingers, slides, clicks
do {
    let cs = L.controls(size: CGSize(width: 935, height: 545))
    func at(_ k: L.Kind) -> L.Control { cs.first { $0.kind == k }! }
    var t = L.Tracker()
    check(!t.began(1, at: CGPoint(x: 467, y: 200), time: 0, controls: cs), "a touch off the controls is no control's")
    check(t.began(1, at: at(.button(.south)).center, time: 0, controls: cs), "a touch on A")
    check(t.state(slot: 2, controls: cs) == PadState(slot: 2, held: [.south]), "A held, as the slot asked")
    t.moved(1, to: at(.button(.east)).center, controls: cs)
    check(t.state(slot: 0, controls: cs).held == [.east], "slid from A to B: B held")
    t.moved(1, to: at(.button(.south)).center.applying(.init(translationX: 0, y: 200)), controls: cs)
    check(t.state(slot: 0, controls: cs).held == [], "slid off the face buttons: nothing held")
    _ = t.ended(1, time: 1, controls: cs)
    let ls = at(.stick(right: false))
    check(t.began(2, at: ls.center, time: 2, controls: cs), "a thumb on the left stick")
    t.moved(2, to: CGPoint(x: ls.center.x + ls.radius, y: ls.center.y), controls: cs)
    check(t.state(slot: 0, controls: cs).lx == 32767 && t.state(slot: 0, controls: cs).ly == 0, "the left stick pushed right")
    check(t.knobs(cs)[0] == CGPoint(x: ls.center.x + ls.radius, y: ls.center.y), "its knob at the rim")
    check(t.began(3, at: at(.trigger(right: true)).center, time: 2, controls: cs), "a second finger on RT")
    check(t.began(4, at: at(.dpad).center.applying(.init(translationX: 0, y: -40)), time: 2, controls: cs), "a third on the D-pad's up")
    let three = t.state(slot: 0, controls: cs)
    check(three.lx == 32767 && three.rt == 65535 && three.held == [.up] && three.lt == 0, "three fingers at once: \(three)")
    check(t.held(cs) == [0, 1, cs.firstIndex { $0.kind == .trigger(right: true) }!], "the three controls lit")
    t.moved(3, to: at(.trigger(right: true)).center.applying(.init(translationX: 0, y: 300)), controls: cs)
    check(t.state(slot: 0, controls: cs).rt == 0, "a finger slid well off RT lets it go")
    check(t.ended(2, time: 2.5, controls: cs) == [], "a long push of the stick is no click")
    check(t.state(slot: 0, controls: cs).lx == 0, "the stick let go is centred")
    let rs = at(.stick(right: true))
    _ = t.began(5, at: rs.center, time: 3, controls: cs)
    check(t.ended(5, time: 3.1, controls: cs) == .rightStick, "a quick tap on the right stick clicks it (R3)")
    _ = t.began(6, at: ls.center, time: 4, controls: cs)
    check(t.ended(6, time: 4.3, controls: cs) == [], "a tap held too long is no click")
    // The sticks' feel: from where the thumb landed on the cap, every push its own value, up to the rim.
    let cap = CGPoint(x: ls.center.x + ls.radius * 0.3, y: ls.center.y - ls.radius * 0.2)
    _ = t.began(7, at: cap, time: 5, controls: cs)
    check(t.state(slot: 0, controls: cs).lx == 0 && t.state(slot: 0, controls: cs).ly == 0, "a thumb resting off the middle of the cap pushes nothing")
    var last: Int16 = 0, values = Set<Int16>()
    for step in 1...50 {
        t.moved(7, to: CGPoint(x: cap.x + ls.radius * CGFloat(step) / 50, y: cap.y), controls: cs)
        let x = t.state(slot: 0, controls: cs).lx
        check(x >= last, "further out, never less (\(step): \(x) after \(last))")
        last = x; values.insert(x)
    }
    check(last == 32767 && values.count >= 47, "from nothing to full in \(values.count) steps of 50")
    check(t.ended(7, time: 5.1, controls: cs) == [], "a quick push is no click")
    _ = t.began(7, at: CGPoint(x: ls.center.x + ls.radius * 0.8, y: ls.center.y), time: 6, controls: cs)
    let rim = t.state(slot: 0, controls: cs).lx
    check(rim > 24000 && rim < 27500, "a thumb that lands by the rim is a push there at once: \(rim)")
    check(t.ended(7, time: 6.1, controls: cs) == [], "a tap by the rim is no click")
    _ = t.began(7, at: cap, time: 6.5, controls: cs)
    check(t.ended(7, time: 6.6, controls: cs) == .leftStick, "a quick tap anywhere on the cap clicks it (L3)")
    t.cancelAll()
    // The D-pad: held as long as the thumb is, and slid round without lifting, past its rim too.
    let pad = at(.dpad)
    func on(_ degree: Double, _ reach: CGFloat) -> CGPoint {
        CGPoint(x: pad.center.x + pad.radius * reach * cos(degree * .pi / 180), y: pad.center.y - pad.radius * reach * sin(degree * .pi / 180))
    }
    check(t.began(8, at: on(90, 0.7), time: 7, controls: cs) && t.state(slot: 0, controls: cs).held == .up, "a thumb on the D-pad's upper arm: up")
    for (degree, reach, want) in [(45, 0.7, [.up, .right]), (0, 0.7, .right), (-45, 1.6, [.right, .down]), (-90, 0.6, .down), (-90, 0.2, .down), (180, 0.6, .left)] as [(Double, CGFloat, PadButtons)] {
        t.moved(8, to: on(degree, reach), controls: cs)
        check(t.state(slot: 0, controls: cs).held == want, "slid to \(degree)°: \(t.state(slot: 0, controls: cs).held.rawValue), want \(want.rawValue)")
    }
    check(t.ended(8, time: 60, controls: cs) == [] && t.state(slot: 0, controls: cs).isNeutral, "held until it lifts, a minute later")
    // L3 and R3: down as long as the finger, wherever it goes; slid onto its stick it steers with the stick clicked in.
    for (id, click, stick, button) in [(9, L.Kind.button(.leftStick), L.Kind.stick(right: false), PadButtons.leftStick),
                                       (10, .button(.rightStick), .stick(right: true), .rightStick)] {
        let b = at(click), s = at(stick)
        _ = t.began(id, at: b.center, time: 70, controls: cs)
        check(t.state(slot: 0, controls: cs) == PadState(slot: 0, held: button), "\(b.label) held")
        t.moved(id, to: CGPoint(x: b.center.x, y: b.center.y + 90), controls: cs)
        check(t.state(slot: 0, controls: cs) == PadState(slot: 0, held: button), "\(b.label) held with the finger off it")
        t.moved(id, to: CGPoint(x: s.center.x, y: s.center.y - s.radius * 0.99), controls: cs)
        var now = t.state(slot: 0, controls: cs)
        check(now.held == button && (button == .leftStick ? now.ly : now.ry) > 32000 && (button == .leftStick ? now.ry : now.ly) == 0, "\(b.label) slid onto its stick: forward, clicked in (\(now))")
        t.moved(id, to: CGPoint(x: s.center.x + s.radius * 2, y: s.center.y), controls: cs)
        now = t.state(slot: 0, controls: cs)
        check(now.held == button && (button == .leftStick ? now.lx : now.rx) == 32767, "and past the rim: full, clicked in")
        check(t.held(cs) == [cs.firstIndex(of: b)!, cs.firstIndex(of: s)!] && t.knobs(cs)[cs.firstIndex(of: s)!] != nil, "both lit, the stick's knob with the finger")
        check(t.ended(id, time: 71, controls: cs) == [] && t.state(slot: 0, controls: cs).isNeutral, "lifted: neither")
    }
    _ = t.began(11, at: ls.center, time: 80, controls: cs)
    t.cancelAll()
    check(t.touches.isEmpty && t.state(slot: 0, controls: cs) == PadState(slot: 0), "cancelled: neutral")
}
// MARK: The trackpad in the middle (TouchPadTrackpad): one plain shape above the sticks, away from the controls

typealias T = TouchPadTrackpad
/// Points along the outline of `s`, about `step` apart, each piece's ends among them.
func along(_ s: T.Shape, step: CGFloat = 4) -> [CGPoint] {
    s.pieces.flatMap { piece -> [CGPoint] in
        switch piece {
        case .line(let a, let b):
            let n = max(1, Int(L.distance(a, b) / step))
            return (0...n).map { CGPoint(x: a.x + (b.x - a.x) * CGFloat($0) / CGFloat(n), y: a.y + (b.y - a.y) * CGFloat($0) / CGFloat(n)) }
        case .arc(let c, let r, let from, let to, _):
            let n = max(2, Int(abs(to - from) * r / step))
            return (0...n).map { let t = from + (to - from) * CGFloat($0) / CGFloat(n); return CGPoint(x: c.x + r * cos(t), y: c.y + r * sin(t)) }
        }
    }
}
/// How far `p` is from what is drawn of `c`: a circle, or a tab with its ends round (TouchPadView.redraw).
func fromDrawn(_ c: L.Control, _ p: CGPoint) -> CGFloat {
    if c.round { return L.distance(c.center, p) - c.radius }
    let r = c.frame.height / 2, x = min(max(p.x, c.frame.minX + r), c.frame.maxX - r)
    return hypot(p.x - x, p.y - c.frame.midY) - r
}
/// Every rule of the pad `s` among the controls `cs`; `what` names it.
func checkPad(_ s: T.Shape, _ cs: [L.Control], _ what: String) {
    let line = along(s), b = s.bounds, box = cs.reduce(cs[0].frame) { $0.union($1.frame) }.insetBy(dx: -0.01, dy: -0.01)
    // A trapezoid, flat at the top and the foot, wider at the top, its corners round: four lines and the four corners between them.
    guard s.pieces.count == 8, case .line(let topLeft, let topRight) = s.pieces[0], case .line(let r1, let r2) = s.pieces[2],
          case .line(let footRight, let footLeft) = s.pieces[4], case .line(let l1, let l2) = s.pieces[6] else { return check(false, "\(what): the pad of four sides") }
    check(abs(topLeft.y - topRight.y) < 0.01 && abs(footLeft.y - footRight.y) < 0.01 && topLeft.y < footLeft.y, "\(what): the pad flat at its top and foot")
    let lean = (r1.x - r2.x) / (r2.y - r1.y)
    check(abs(lean - 0.18) < 0.001 || abs(lean - 0.26) < 0.001, "\(what): the pad narrower at the foot (\(lean))")
    check(abs(lean - (l1.x - l2.x) / (l1.y - l2.y)) < 0.001 && abs(r1.x + l2.x - topLeft.x - topRight.x) < 0.01, "\(what): both sides of the pad the same")
    for i in [1, 3, 5, 7] {
        guard case .arc(_, let r, let from, let to, let outward) = s.pieces[i] else { check(false, "\(what): a round corner"); continue }
        check(r >= 11.99 && r <= 24.01 && to > from && outward, "\(what): the pad's corners round (\(r))")
    }
    // One closed line.
    for (i, piece) in s.pieces.enumerated() {
        let end = along(T.Shape(pieces: [piece])).last!, start = along(T.Shape(pieces: [s.pieces[(i + 1) % s.pieces.count]])).first!
        check(L.distance(end, start) < 0.01, "\(what): the outline joined at \(end), \(start)")
    }
    // Of a size to use: 100 by 52 to 400 by 170 where its sides meet its top, wide and low.
    let across = r1.x + lean * (r1.y - b.minY) - (l2.x - lean * (l2.y - b.minY))
    check(across >= 99.99 && across <= 400.01 && b.height >= 51.99 && b.height <= 170.01, "\(what): the pad of a size to use (\(across), \(b))")
    check(b.height <= 0.6 * (across + 1), "\(what): the pad wide and low (\(across), \(b.height))")
    // 16 points from everything drawn of every control and 20 from a stick, wholly above the sticks, inside the controls' box.
    for c in cs {
        var stick = false
        if case .stick = c.kind { stick = true }
        let near = line.map { fromDrawn(c, $0) }.min()!
        check(near >= (stick ? 19.99 : 15.99), "\(what): the pad away from \(c.label) (\(near))")
        check(!s.contains(c.center), "\(what): the pad not under \(c.label)")
        if stick { check(b.maxY <= c.frame.minY - 19.99, "\(what): the pad above the sticks (\(b.maxY), \(c.frame.minY))") }
    }
    check(line.allSatisfy { box.contains($0) }, "\(what): the pad inside the controls' own box (\(b) in \(box))")
    // What is drawn is what takes a touch, though a control's touch area may reach into it; the words' room is in it.
    for x in stride(from: b.minX + 1, to: b.maxX, by: 9) { for y in stride(from: b.minY + 1, to: b.maxY, by: 9) {
        let p = CGPoint(x: x, y: y), taker = L.taker(at: p, in: cs, pad: s)
        check(taker == (s.contains(p) ? .trackpad : L.control(at: p, in: cs).map(L.Taker.control) ?? .nobody), "\(what): a touch at \(p) (\(taker))")
    }}
    for (i, c) in cs.enumerated() { check(L.taker(at: c.center, in: cs, pad: s) == .control(i), "\(what): \(c.label) its own beside the pad") }
    let room = s.inside
    for x in [room.minX, room.midX, room.maxX] { for y in [room.minY, room.maxY] { check(s.contains(CGPoint(x: x, y: y)), "\(what): the words' room in the pad (\(room))") } }
    // The area as counted, against a grid's.
    let counted = stride(from: b.minY + 1, to: b.maxY, by: 2).reduce(0) { n, y in n + stride(from: b.minX + 1, to: b.maxX, by: 2).filter { s.contains(CGPoint(x: $0, y: y)) }.count }
    check(abs(CGFloat(counted) * 4 - s.area) < s.area * 0.04, "\(what): the area (\(s.area), counted \(counted * 4))")
}
/// The instructions this process has run so far, by the processor's own count; 0 where it keeps none (a virtual machine).
func instructionsRun() -> UInt64 {
    var info = rusage_info_v4()
    let read = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(getpid(), RUSAGE_INFO_V4, $0) } }
    return read == 0 ? info.ri_instructions : 0
}
/// How much work the pad among `cs` takes to find: the fewest instructions of three tries, in millions, and the least of this thread's
/// own running, in milliseconds. The limit is in instructions, which are the same on every core: the same search took 2.3 ms on a
/// performance core of the Mac the limit was set on, 12 to 13 ms on its efficiency cores (`taskpolicy -b`) and 5.7 ms on GitHub's Mac,
/// and a limit of 5 ms failed there with nothing wrong (2026-12-30). Never by the clock, which goes on while a busy machine runs
/// something else.
var slowest = 0.0, most = 0.0
func timed(_ cs: [L.Control]) -> T.Shape? {
    var best = Double.infinity, fewest = Double.infinity, found: T.Shape?
    for _ in 0..<3 {
        let ran = instructionsRun(), from = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
        found = T.shape(controls: cs)
        best = min(best, Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - from) / 1e6)
        fewest = min(fewest, Double(instructionsRun() &- ran) / 1e6)
    }
    slowest = max(slowest, best); most = max(most, fewest)
    return found
}
// Every iPhone iOS 27 runs on, by its screen and its safe area upright (the top) and on its side, both ways, and the iPads the
// mockup has; the Duo above. With each, the pad's size upright and on its side as Noah said yes to it (2026-12-25).
typealias Two = (CGSize, CGSize)
func by(_ w: CGFloat, _ h: CGFloat) -> CGSize { CGSize(width: w, height: h) }
let phones: [(String, CGSize, CGFloat, CGFloat, Two)] = [
    ("iPhone SE", by(375, 667), 20, 0, (by(103, 67), by(188, 117))), ("iPhone 12 and 13 mini", by(375, 812), 50, 50, (by(123, 58), by(223, 100))),
    ("iPhone 11 Pro", by(375, 812), 44, 44, (by(125, 56), by(235, 100))), ("iPhone 12, 13, 14, 16e, 17e", by(390, 844), 47, 47, (by(126, 62), by(242, 109))),
    ("iPhone 14 Pro, 15, 16", by(393, 852), 59, 59, (by(135, 65), by(234, 116))), ("iPhone 16 Pro, 17, 18 Pro", by(402, 874), 62, 62, (by(132, 63), by(230, 119))),
    ("iPhone 11", by(414, 896), 48, 48, (by(135, 76), by(272, 127))), ("iPhone 11 Pro Max", by(414, 896), 44, 44, (by(129, 76), by(280, 127))),
    ("iPhone Air", by(420, 912), 68, 68, (by(144, 78), by(248, 133))), ("iPhone 12 and 13 Pro Max, 14 Plus", by(428, 926), 47, 47, (by(142, 87), by(304, 141))),
    ("iPhone 14 Pro Max, 15 and 16 Plus", by(430, 932), 59, 59, (by(142, 81), by(286, 141))), ("iPhone 16, 17 and 18 Pro Max", by(440, 956), 62, 62, (by(144, 85), by(304, 141)))]
var approved: [String: CGSize] = ["the cover sideways": by(285, 104), "the cover turned the other way": by(201, 116), "the cover upright": by(158, 81),
                                  "the Duo open flat, sideways": by(391, 141), "the Duo's book pose": by(391, 141), "the Duo open flat, upright": by(257, 105),
                                  "the Duo's laptop pose": by(199, 105)]
var everywhere = held
for (name, size, top, side, pads) in phones {
    everywhere.append(Held(name: "\(name) upright", window: size, safe: insets(top, 0, side > 0 ? 34 : 0, 0), layout: upright, place: .zero))
    everywhere.append(Held(name: "\(name) sideways", window: by(size.height, size.width), safe: insets(0, side, side > 0 ? 21 : 0, side), layout: narrowBar, place: .zero))
    (approved["\(name) upright"], approved["\(name) sideways"]) = pads
}
for (name, w, h, up) in [("iPad mini", 744.0, 1133.0, by(327, 133)), ("11-inch iPad", 834, 1210, by(391, 170)), ("13-inch iPad", 1032, 1376, by(391, 170))] {
    everywhere.append(Held(name: "\(name) upright", window: by(w, h), safe: insets(32, 0, 20, 0), layout: halves, place: .zero))
    everywhere.append(Held(name: "\(name) sideways", window: by(h, w), safe: insets(32, 0, 20, 0), layout: wideBar, place: .zero))
    (approved["\(name) upright"], approved["\(name) sideways"]) = (up, by(391, 141))
}
// Where View and Menu are elsewhere than before the pad: an iPhone SE upright, the laptop pose, and the cover upright where
// nothing is read of its camera or the keyboard is up (the controller is under it then).
var gone: [String] = [], uneven: [String] = []
for h in everywhere {
    let s = h.stands(hidden: false, .row), cs = s.controls, base = L.arranged(size: s.rect.size, insets: s.insets, fold: s.fold, margins: s.margins, style: s.style)
    onMain(size: s.rect.size, insets: s.insets, fold: s.fold, margins: s.margins, style: s.style, cs, h.name)
    if base != cs { gone.append(h.name) }
    var without = s
    without.trackpad = false
    check(without.controls == base, "\(h.name): the trackpad off, the controller as before it")
    let pad = timed(cs)
    check(pad != nil, "\(h.name): the pad there")
    guard let pad else { continue }
    checkPad(pad, cs, h.name)
    if let want = approved[h.name] {
        check(abs(pad.bounds.width - want.width) <= 1 && abs(pad.bounds.height - want.height) <= 1, "\(h.name): the pad as Noah has it (\(pad.bounds), not \(want))")
        approved[h.name] = nil
    }
    let full = h.stands(hidden: true, .row)
    check(T.shape(controls: full.controls) == pad && near(full.rect, s.rect), "\(h.name): the pad stays in Full Screen")
    if abs(pad.bounds.midX - (cs[11].center.x + cs[12].center.x) / 2) > 0.5 { uneven.append(h.name) }
    // The line that says why no game has it: in the pad or nowhere, off the fold.
    if let line = R.note(controls: cs, pad: pad, fold: s.fold, style: s.style) {
        check(pad.bounds.contains(line) && line.width >= 110 && line.height >= 60, "\(h.name): the line in the pad (\(line))")
        for p in [CGPoint(x: line.minX, y: line.minY), CGPoint(x: line.maxX, y: line.minY), CGPoint(x: line.minX, y: line.maxY), CGPoint(x: line.maxX, y: line.maxY)] {
            check(pad.contains(p), "\(h.name): the line inside the pad's sides (\(line))")
        }
        if let fold = s.fold { check(line.maxX <= fold.minX - 7.99, "\(h.name): the line off the fold") }
    } else {
        check(pad.bounds.height < 73 || pad.bounds.width < 145, "\(h.name): room for the line in the pad (\(pad.bounds))")
    }
}
// Where the least pad fits with the one lean of its sides and not the other, it is there all the same, and the largest.
for (w, h, style, width) in [(292.0, 285.0, L.Style.upright, 93), (367, 232, .side(.lowest), 94.3)] {
    let pad = T.shape(controls: L.controls(size: CGSize(width: w, height: h), style: style, trackpad: true))
    check(pad != nil && abs(pad!.bounds.width - width) < 1, "\(Int(w))×\(Int(h)): the pad with one lean alone (\(String(describing: pad?.bounds)))")
}
check(approved.isEmpty, "every pad of the mockup looked at (\(approved.keys))")
check(gone.sorted() == ["an iPad Pro's half window", "an iPad mini's half window", "an iPhone SE upright", "iPhone SE upright", "the Duo's laptop pose", "the cover upright, nothing read", "the cover upright, the keyboard up"], "View and Menu out of the middle there alone (\(gone))")
check(uneven.sorted() == ["an iPhone SE upright", "iPhone SE upright", "the cover upright, nothing read"], "the pad in the middle of View and Menu but there (\(uneven))")
do {
    // Where they went: the SE's in the shoulders' row, the three spaces the same, 15 points; the laptop pose's beside LB and RB.
    func row(_ name: String) -> [CGRect] {
        let cs = everywhere.first { $0.name == name }!.stands(hidden: false, .row).controls
        return [cs[8], cs[11], cs[12], cs[10]].map(\.frame)
    }
    for (name, space) in [("iPhone SE upright", 15.0), ("the Duo's laptop pose", 10)] {
        let r = row(name)
        check(abs(r[1].minX - r[0].maxX - space) < 0.51 && abs(r[3].minX - r[2].maxX - space) < 0.51 && r.allSatisfy { abs($0.midY - r[0].midY) < 0.01 }, "\(name): View beside LB and Menu beside RB (\(r))")
    }
    let se = row("iPhone SE upright")
    check(abs(se[2].minX - se[1].maxX - (se[1].minX - se[0].maxX)) < 0.01, "iPhone SE upright: the three spaces the same")
}
// A finger's travel on it is measured as on the trackpad that place has without the controller.
do {
    func travel(_ name: String, _ video: CGSize = by(2560, 1600)) -> CGSize {
        let h = everywhere.first { $0.name == name }!
        return R.standing(h.screen(hidden: false), h.layout, video: video).travel
    }
    check(travel("the Duo open flat, sideways") == by(935, 567) && travel("the cover sideways") == by(678, 388), "on its side: the picture's pane, as Trackpad mode")
    check(travel("the Duo's laptop pose") == by(641, 275) && travel("the Duo open flat, upright") == by(641, 347), "the halves: the trackpad's own size")
    let phone = PhonePortraitLayout(size: by(393, 793))
    check(travel("iPhone 14 Pro, 15, 16 upright") == by(phone.trackpad.width, phone.trackpad.width / 1.6), "a phone upright: its trackpad's width, and a 16:10 picture's height")
    check(travel("the Duo open flat, upright", by(1000, 2000)) == by(641, 1282) && travel("iPhone 14 Pro, 15, 16 upright", by(1000, 2000)) == by(365, 730), "a picture taller than wide: its own shape")
    for h in everywhere { check(R.standing(h.screen(hidden: true), h.layout, video: by(2560, 1600)).travel == R.standing(h.screen(hidden: false), h.layout, video: by(2560, 1600)).travel, "\(h.name): the same travel in Full Screen") }
}
// The picture's touches on every device of the mockup and every screen above, whatever the picture's shape: upright it takes
// them, on its side and in Full Screen none.
var touched = 0
for h in everywhere { for aspect in [0.3, 0.7, 1.6, 2.4, 5] as [CGFloat] {
    var h = h
    let upright: Bool
    switch h.layout {
    case .side: upright = false
    case .halves(let controls, let side, let foot, _): (upright, h.layout) = (true, .halves(controls: controls, side: side, foot: foot, aspect: aspect))
    case .phone: upright = true
    }
    let shown = h.stands(hidden: false, .row), full = h.stands(hidden: true, .row)
    touched += 1
    check(R.pictureTakesTouches(shown) == upright && !R.pictureTakesTouches(full), "\(h.name), a picture \(aspect) wide: \(upright ? "touches upright" : "no touch on its side"), none in Full Screen (\(shown.picture), \(shown.rect))")
}}
print("gamepad: the picture's touches in \(touched) areas")
// When the trackpad's pane is drawn (TouchPadTrackpad.Pane; Noah, 2026-12-25): over the picture nothing until a finger is on it,
// clear of the picture always there; there while a finger is, gone 0.4 s after; one glint as the controller appears.
do {
    typealias P = T.Pane
    for h in everywhere {
        var upright = true
        if case .side = h.layout { upright = false }
        check(R.overPicture(h.stands(hidden: false, .row)) == !upright, "\(h.name): the trackpad \(upright ? "always there" : "hidden until touched")")
        check(R.overPicture(h.stands(hidden: true, .row)), "\(h.name): hidden until touched in Full Screen")
    }
    check(P.rest(overPicture: true, contrast: false) == .nothing && P.rest(overPicture: false, contrast: false) == .pane, "over the picture nothing at rest, clear of it the pane")
    check(P.rest(overPicture: true, contrast: true) == .line && P.rest(overPicture: false, contrast: true) == .pane, "Increase Contrast: a line over the picture")
    check(P.appear <= 0.2 && P.linger + P.fade < 0.5 && abs(P.linger + P.fade - 0.4) < 1e-9, "there within 0.2 s, gone under half a second after")
    // What is drawn as a clock goes by, looked at only when the rule says: the looks, each with its time.
    func looks(_ p: P, from: Double) -> [(Double, P.Look)] {
        var out = [(from, p.look(at: from))], now = from
        while let next = p.next(after: now) {
            check(next > now && out.count < 9, "the next look is later (\(next), \(now))")
            if next <= now || out.count > 8 { break }
            now = next
            out.append((now, p.look(at: now)))
        }
        return out
    }
    func same(_ a: [(Double, P.Look)], _ b: [(Double, P.Look)], _ what: String) {
        check(a.count == b.count && zip(a, b).allSatisfy { abs($0.0 - $1.0) < 1e-9 && $0.1 == $1.1 }, "\(what): \(a)")
    }
    var p = P()
    same(looks(p, from: 50), [(50, .rest)], "nothing laid out: nothing drawn, nothing to look at again")
    p.stands(.nothing, moved: true, at: 100)
    let glint: [(Double, P.Look)] = [(100, .rest), (100.6, .lit), (101.25, .leaving), (101.55, .rest)]
    same(looks(p, from: 100), glint, "the controller appears over the picture: one glint, then nothing")
    p.stands(.nothing, moved: true, at: 100.3)
    p.stands(.nothing, moved: false, at: 100.4)
    same(looks(p, from: 100), glint, "laid out again meanwhile: the same one glint")
    p.stands(.nothing, moved: true, at: 200)
    p.stands(.line, moved: false, at: 201)
    p.stands(.nothing, moved: true, at: 202)
    for now in [200.0, 201, 202, 202.7, 210] { same(looks(p, from: now), [(now, .rest)], "turned or laid out later: no other glint") }
    // A finger: there at once, for as long as it stays, nothing to look at meanwhile.
    check(p.touched(1, at: 300), "a finger lands: light spreads from it")
    same(looks(p, from: 300), [(300, .lit)], "a finger on it: there")
    same(looks(p, from: 900), [(900, .lit)], "and stays for as long as it does")
    check(!p.touched(2, at: 901) && !p.touched(1, at: 902), "a second finger lands, and lifts: no light spreads")
    same(looks(p, from: 902), [(902, .lit)], "one finger still on it")
    check(!p.touched(0, at: 903), "the last lifts")
    same(looks(p, from: 903), [(903, .lit), (903.1, .leaving), (903.4, .rest)], "gone 0.4 s after")
    check(!p.touched(0, at: 903.2) && p.look(at: 903.3) == .leaving && p.look(at: 903.45) == .rest, "no finger twice: it goes all the same")
    // Lands again: before it began to go no second light, as it goes a new one.
    var q = p
    _ = q.touched(1, at: 910); _ = q.touched(0, at: 911)
    check(!q.touched(1, at: 911.05) && q.look(at: 911.3) == .lit, "again at once: still there, no light spreads")
    _ = q.touched(0, at: 912)
    check(q.touched(1, at: 912.2) && q.look(at: 912.6) == .lit, "again as it goes: back, with its light")
    // A finger before the glint: it needs none any more.
    var early = P()
    early.stands(.nothing, moved: true, at: 100)
    check(early.touched(1, at: 100.2), "a finger before the glint")
    _ = early.touched(0, at: 100.3)
    same(looks(early, from: 100.3), [(100.3, .lit), (100.4, .leaving), (100.7, .rest)], "no glint after it")
    // Clear of the picture: no glint, the light under a finger the same; into Full Screen it goes, turned on its side it is gone.
    var up = P()
    up.stands(.pane, moved: true, at: 100)
    same(looks(up, from: 100), [(100, .rest)], "clear of the picture: there from the start, no glint")
    check(up.touched(1, at: 110), "a finger: the same light")
    _ = up.touched(0, at: 111)
    same(looks(up, from: 111), [(111, .lit), (111.1, .leaving), (111.4, .rest)], "and it ends the same")
    var turned = up, full = up
    turned.stands(.nothing, moved: true, at: 120)
    same(looks(turned, from: 120), [(120, .rest)], "turned on its side: gone, no glint")
    full.stands(.nothing, moved: false, at: 120)
    same(looks(full, from: 120), [(120, .leaving), (120.3, .rest)], "into Full Screen: it goes")
    full.stands(.pane, moved: false, at: 120.1)
    same(looks(full, from: 120.1), [(120.1, .rest)], "and out of it again: there")
    _ = up.touched(1, at: 130)
    up.stands(.nothing, moved: true, at: 131)
    check(up.look(at: 140) == .lit && up.next(after: 140) == nil, "laid out under a finger: there while it is")
}
// In every size the arrangements are checked in, upright and on its side: the pad by every rule, or none.
var padSwept = 0, pads = 0
for style in [L.Style.upright, .side(.row)] {
    for w in stride(from: 325.0, through: 1400, by: 75) { for h in stride(from: 240.0, through: 1000, by: 95) {
        let size = CGSize(width: w, height: h), cs = L.controls(size: size, style: style), before = failures
        padSwept += 1
        if let pad = timed(cs) { pads += 1; checkPad(pad, cs, "the pad, \(style), \(Int(w))×\(Int(h))") }
        if w >= 475 { check(T.shape(controls: cs) != nil, "\(style), \(Int(w))×\(Int(h)): room for the pad") }
        if failures > before + 20 { break }
    }}
}
print("gamepad: the trackpad checked in \(padSwept) sizes, there in \(pads); found in \(String(format: "%.1f", slowest)) ms and \(String(format: "%.1f", most)) million instructions at the most")
// Where the processor counts instructions, they are the limit: 90 million are 5 ms on a performance core of the Mac this was set on
// (40.9 million and 2.2 ms there). Where it counts none, this thread's own milliseconds, with room for a slower core.
if most > 0 { check(most < 90, "the pad found in under 90 million instructions, which is 5 ms on a performance core (\(most))") }
else { check(slowest < 20, "the pad found in under 20 ms, where the processor counts no instructions (\(slowest))") }
check(T.shape(controls: []) == nil, "no controls, no pad")
check(L.taker(at: CGPoint(x: 5, y: 5), in: [], pad: nil) == .nobody, "no pad and no control: nobody's")
// Every control but View and Menu is where it was before the pad (main at c325b0cff), in every area walked here, and those two
// where they were before `cleared` moves them: one number over all of it.
print("gamepad: \(walked) areas as before the trackpad, digest \(String(digest, radix: 16))")
check(digest == 0xea04addab7399c5d, "every control where it was before the trackpad, but for View and Menu (\(String(digest, radix: 16)))")
print(failures == 0 ? "gamepad: all \(checks) checks passed" : "gamepad: \(failures) of \(checks) checks FAILED")
exit(failures == 0 ? 0 : 1)
