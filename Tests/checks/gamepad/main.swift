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
    let off = G.touchFootnote(on: false, mac: "M", waiting: said), on = G.touchFootnote(on: true, mac: "M", waiting: said)
    check(on == (why.map { $0 + " " } ?? "") + off, "Touch Controller on: why first, then what it does; off: what it does")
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
check(G.touchFootnote(on: false, mac: mac, waiting: nil) == "Sticks and buttons in place of the trackpad (over the picture held sideways), to play games on Noah’s Mac without a controller. While it’s on, the picture and the trackpad take no touches; turn it off here to use them again.",
      "the touch controller's footnote")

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
        check(roomy == cs, "\(what): the roomy arrangement where there is one")
        check(ls.center.x - left <= (right - left) / 3 + L.margin / 3 + 0.5, "\(what): the sticks a third of the way in at most (\(ls.center.x - left))")
    }
    // Shoulders and triggers in the top corners (the trigger at the corner), View and Menu at the top either side of the middle.
    let lt = at(.trigger(right: false)), lb = at(.button(.leftShoulder)), rt = at(.trigger(right: true)), rb = at(.button(.rightShoulder))
    check(lt.frame.minX - left <= L.margin + 0.5 && right - rt.frame.maxX <= L.margin + 0.5, "\(what): the triggers at the outer edges")
    for t in [lt, lb, rt, rb] { check(t.frame.minY - insets.top <= L.margin + t.frame.height + L.gap + 0.5 && t.frame.maxY < dpad.frame.minY, "\(what): \(t.label) at the top") }
    check(lb.frame.maxX <= mid && rb.frame.minX >= mid, "\(what): each shoulder on its side")
    let view = at(.button(.view)), menu = at(.button(.menu))
    check(view.frame.maxX <= (fold?.minX ?? mid) && menu.frame.minX >= (fold?.maxX ?? mid), "\(what): View and Menu either side of the middle")
    if abs(view.center.y - dpad.center.y) < 0.5 {
        // Too narrow for them beside the tabs: level with the D-pad, between it and the face buttons.
        check(view.frame.minX > dpad.frame.maxX && menu.frame.maxX < faces[2].frame.minX && abs(menu.center.y - view.center.y) < 0.5,
              "\(what): View and Menu between the D-pad and the face buttons")
        check(size.width - insets.left - insets.right < 420, "\(what): View and Menu leave the top only where it is narrow")
    } else {
        check(view.frame.minY - insets.top <= L.margin + 4.5 && abs(menu.center.y - view.center.y) < 0.5 && dpad.frame.minY > view.frame.maxY,
              "\(what): View and Menu at the top")
        check(view.frame.maxX >= lb.frame.maxX && menu.frame.minX <= rb.frame.minX, "\(what): View and Menu between the shoulders")
    }
    checkNote(TouchPadRoom.note(controls: cs, fold: fold), cs, inner: inner, fold: fold, what)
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
        if !hidden { s.rect = s.rect.offsetBy(dx: safe.left, dy: safe.top) }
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
    Held(name: "an iPad's narrow window", window: CGSize(width: 507, height: 1024), safe: insets(32, 0, 20, 0), layout: narrowHalves, place: CGRect(x: 14, y: 716, width: 479, height: 292))]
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
    for name in ["the Duo open flat, sideways", "the Duo's book pose", "the Duo open flat, upright", "the Duo's laptop pose", "the cover upright", "the cover sideways", "an iPad sideways", "an iPad upright"] {
        let s = stands(name).1
        check(R.note(controls: s.controls, fold: s.fold, style: s.style) != nil, "\(name): room for the line")
    }
}
// Upright the line is under View and Menu, or, where those took the middle, between the shoulders on the wider iPhones; else
// Settings alone says it.
for (name, size, room) in [("Duo laptop", CGSize(width: 641, height: 300), true), ("iPhone 15 Pro upright", CGSize(width: 365, height: 345), true),
                           ("iPhone SE upright", CGSize(width: 347, height: 237), false)] {
    check((R.note(controls: L.controls(size: size)) != nil) == room, "\(name): \(room ? "room" : "no room") for the line")
}
do {
    // Between the shoulders, over View and Menu where those are between the D-pad and the face buttons.
    let size = CGSize(width: 355, height: 240), cs = L.controls(size: size), note = R.note(controls: cs)
    check(note != nil && cs.first { $0.kind == .button(.view) }!.frame.minY > note!.maxY, "355×240: the line between the shoulders")
    checkNote(note, cs, inner: CGRect(origin: .zero, size: size), fold: nil, "355×240")
}
check(R.note(controls: []) == nil, "no controls, no line")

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

// Which touches what takes while the controller is on, upright and sideways (Noah, 2026-12-20: "this should completely
// replace it")
check(!P.pictureTakesTouches(controllerOn: true) && P.pictureTakesTouches(controllerOn: false), "the picture takes no touch while it is on, and every touch while off")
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
print(failures == 0 ? "gamepad: all \(checks) checks passed" : "gamepad: \(failures) of \(checks) checks FAILED")
exit(failures == 0 ? 0 : 1)
