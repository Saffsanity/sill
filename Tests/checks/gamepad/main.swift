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
    check(c.next(now: 4.25)?.pads.first?.held == [.south], "the heartbeat at 250 ms while a button is held")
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
check(G.title == "Game Controller", "the row's title")
check(G.footnote(on: false, device: "iPad", mac: mac, hostGamepads: 1, status: .on, controllers: ["X"]) == what, "off: what it does")
check(G.footnote(on: true, device: "iPad", mac: mac, hostGamepads: nil, status: nil, controllers: []) == what + " Update Sill on Noah’s Mac to use it there.", "an older Mac")
// A locked Mac's list says nothing of controllers, as an older Mac's: its own word says which (review-071-ios-input, 9).
check(G.footnote(on: true, device: "iPad", mac: mac, hostGamepads: nil, status: .locked, controllers: ["X"]) == what + " It waits while Noah’s Mac is locked.", "a locked Mac: it waits, never Update Sill")
check(G.footnote(on: true, device: "iPad", mac: mac, hostGamepads: nil, status: .offConsole, controllers: []).hasSuffix("It waits while Noah’s Mac is locked."), "another user's: it waits")
check(G.footnote(on: true, device: "iPad", mac: mac, hostGamepads: nil, status: .off, controllers: []).hasSuffix("in Sill’s Settings on Noah’s Mac."), "locked with its switch off: turn it on there")
check(G.footnote(on: true, device: "iPad", mac: mac, hostGamepads: 0, status: nil, controllers: []) == what + " Turn on Use iPhone and iPad controllers in Sill’s Settings on Noah’s Mac.", "the Mac's switch off, no status yet")
check(G.footnote(on: true, device: "iPad", mac: mac, hostGamepads: 0, status: .off, controllers: []).hasSuffix("in Sill’s Settings on Noah’s Mac."), "the Mac's switch off")
check(G.footnote(on: true, device: "iPad", mac: mac, hostGamepads: 0, status: .notReady, controllers: []) == what + " This version of Sill on Noah’s Mac can’t make game controllers yet.", "a Mac that can't")
check(G.footnote(on: true, device: "iPhone", mac: mac, hostGamepads: 1, status: .unpaired, controllers: []).hasSuffix("Pair this iPhone with Noah’s Mac to use it."), "unpaired")
check(G.footnote(on: true, device: "iPad", mac: mac, hostGamepads: 1, status: .full, controllers: []).hasSuffix("Noah’s Mac has four controllers already."), "full")
check(G.footnote(on: true, device: "iPad", mac: mac, hostGamepads: 1, status: .locked, controllers: []).hasSuffix("It waits while Noah’s Mac is locked."), "locked")
check(G.footnote(on: true, device: "iPad", mac: mac, hostGamepads: 1, status: .offConsole, controllers: []).hasSuffix("It waits while Noah’s Mac is locked."), "off console")
check(G.footnote(on: true, device: "iPad", mac: mac, hostGamepads: 1, status: .on, controllers: []) == "No controller is connected. Pair one in Settings › Bluetooth, or plug one in.", "none connected")
check(G.footnote(on: true, device: "iPad", mac: mac, hostGamepads: 1, status: .on, controllers: ["A · Player 1", "B"]) == "A · Player 1\nB", "each controller on a line")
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
    for pads in [false, true] { for touch in [false, true] {
        check(G.noteOn(pads: pads, touch: touch, waiting: said) == (pads || (touch && why == nil)), "Game Controller's footnote speaks of the Mac (\(pads), \(touch))")
    }}
}
check(G.controllerLine(name: "Xbox Wireless Controller", player: 2) == "Xbox Wireless Controller · Player 2" && G.controllerLine(name: "DualSense", player: nil) == "DualSense", "a controller's line")
check(G.controllerLine(name: "DualSense", player: 9) == "DualSense" && G.controllerLine(name: "DualSense", player: .min) == "DualSense", "no player for a number that is none's")
check(G.spacing == 0.001 && G.heartbeat == 0.25, "1 ms between states, 250 ms heartbeat")
check(G.Coalescer().spacing == G.spacing && G.Coalescer(spacing: 0.004).spacing == 0.004, "the coalescer's spacing is the policy's unless given")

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
                      .trigger(right: false), .button(.leftShoulder), .trigger(right: true), .button(.rightShoulder), .button(.view), .button(.menu)]
/// Every rule of arrangement A for the controls `cs` of an area of `size` clear of `insets` and `fold`; `what` names it.
func checkA(_ cs: [L.Control], size: CGSize, insets: L.Insets = L.Insets(), fold: CGRect? = nil, margins: [L.Margin] = L.usualMargins, _ what: String) {
    let least = margins.last!.edge
    check(cs.map(\.kind) == want, "\(what): every control once: \(cs.map(\.label))")
    guard cs.count == 13 else { return }
    func at(_ k: L.Kind) -> L.Control { cs.first { $0.kind == k }! }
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
    // The line that says why no game has it (TouchPadRoom.note), where it has room: inside, off every control and the fold.
    if let note = TouchPadRoom.note(controls: cs, fold: fold) {
        check(inner.contains(note) && note.width >= 96 && note.width <= 280 && note.height >= 44, "\(what): the line inside, of a size to read (\(note))")
        for c in cs {
            let dx = max(0, max(note.minX, c.frame.minX) - min(note.maxX, c.frame.maxX)), dy = max(0, max(note.minY, c.frame.minY) - min(note.maxY, c.frame.maxY))
            check(hypot(dx, dy) >= L.tightGap - 0.5, "\(what): the line off \(c.label) (\(hypot(dx, dy)))")
        }
        if let fold { check(!note.intersects(fold), "\(what): the line off the fold") }
        else { check(abs(note.midX - (view.center.x + menu.center.x) / 2) < 0.5, "\(what): the line in the middle") }
    }
}
// The areas, from the real panes and the phone's own layout: sideways the picture's pane, upright the trackpad's place (the
// halves) or the trackpad's and the key row's (a phone), full screen the lower half or below the fold.
var areas: [(String, CGSize)] = [("Duo open sideways, its pane", CGSize(width: 935, height: 545)), ("Duo cover sideways", CGSize(width: 662, height: 390)),
                                 ("Duo cover sideways, the sketch", CGSize(width: 678, height: 466)), ("Duo cover sideways, its pane", CGSize(width: 575, height: 369)),
                                 ("Duo laptop, the trackpad", CGSize(width: 641, height: 300)), ("Duo laptop, the trackpad short", CGSize(width: 641, height: 230)),
                                 ("Duo open upright, the trackpad", CGSize(width: 641, height: 330)), ("Duo laptop full screen, below the fold", CGSize(width: 669, height: 455)),
                                 ("iPhone sideways, its pane", CGSize(width: 836, height: 377)), ("iPhone SE sideways, its pane", CGSize(width: 600, height: 300)),
                                 ("iPad sideways", CGSize(width: 1350, height: 900)), ("iPad upright, the trackpad", CGSize(width: 1000, height: 420)),
                                 ("iPad mini upright, the trackpad", CGSize(width: 716, height: 380)), ("an iPad's narrow window, the trackpad", CGSize(width: 472, height: 300)), ("an iPad's Slide Over, the trackpad", CGSize(width: 292, height: 300)),
                                 ("iPhone full screen upright, the lower half", CGSize(width: 393, height: 426))]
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
// The iPhone Duo's cover (TouchPadRoom; Noah, 2026-12-22, his Duo upright: "Doesn't use whole width"). Its screen, 466 by
// 678, its safe area (the camera's column 84 wide at one side from top to bottom, the home indicator's 34) and what is kept
// of the camera (CameraCorner.kept: upright the box and the pill, on its side the lens and 8 points round it).
typealias R = TouchPadRoom
struct Cover {
    var name: String, screen: CGSize, safe: (left: CGFloat, right: CGFloat), camera: CGRect, place: CGRect, kind: R.Place
    /// From the screen's side edges to the outermost control; the least left stick.
    var edge: CGFloat, stick: CGFloat
    /// The screen, the camera and the safe area's reach in the place's own space, as TouchPadView takes them.
    var screenIn: CGRect { CGRect(x: -place.minX, y: -place.minY, width: screen.width, height: screen.height) }
    var cameraIn: CGRect { camera.offsetBy(dx: -place.minX, dy: -place.minY) }
    var safeIn: L.Insets {
        L.Insets(top: 0, left: max(0, safe.left - place.minX), bottom: max(0, place.maxY - (screen.height - 34)),
                 right: max(0, place.maxX - (screen.width - safe.right)))
    }
    func room(camera: [CGRect]?) -> R.Room {
        R.room(area: place.size, screen: screenIn, safe: safeIn, swipe: max(24, safe.left), swipeOnCover: 24, place: kind, camera: camera)
    }
}
let coverRows = PhonePortraitLayout(size: CGSize(width: 466, height: 678), column: .init(width: 84, takenTo: 170.4))
let coverPlace = P.phoneArea(trackpad: coverRows.trackpad, keys: coverRows.keys, keyRowShown: false)
check(coverPlace.minX == 14 && coverPlace.maxX == 452, "the cover upright: the controller's place is as wide as the rows (\(coverPlace))")
let upright = CGRect(x: 384, y: 0, width: 82, height: 170.4), lens = CGRect(x: 21.3, y: 21.3, width: 53, height: 53)
let otherLens = CGRect(x: 603.7, y: 391.7, width: 53, height: 53)
let covers = [
    Cover(name: "the cover upright", screen: CGSize(width: 466, height: 678), safe: (0, 84), camera: upright, place: coverPlace, kind: .trackpad, edge: 14, stick: 44),
    Cover(name: "the cover upright, full screen", screen: CGSize(width: 466, height: 678), safe: (0, 84), camera: upright,
          place: P.fullScreenArea(screen: CGSize(width: 466, height: 678), foldBand: nil), kind: .fullScreen, edge: 24, stick: 48),
    Cover(name: "the cover sideways", screen: CGSize(width: 678, height: 466), safe: (84, 0), camera: lens,
          place: CGRect(x: 0, y: 78, width: 678, height: 388), kind: .pane, edge: 14, stick: 62),
    Cover(name: "the cover sideways, full screen", screen: CGSize(width: 678, height: 466), safe: (84, 0), camera: lens,
          place: CGRect(x: 0, y: 74.3, width: 678, height: 381), kind: .fullScreen, edge: 24, stick: 62),
    Cover(name: "the cover turned the other way, full screen", screen: CGSize(width: 678, height: 466), safe: (0, 84), camera: otherLens,
          place: CGRect(x: 0, y: 0, width: 678, height: 381), kind: .fullScreen, edge: 24, stick: 62)]
for c in covers {
    let room = c.room(camera: [c.cameraIn])
    check(room.wide, "\(c.name): from edge to edge")
    let cs = L.controls(size: c.place.size, insets: room.insets, margins: room.margins)
    checkA(cs, size: c.place.size, insets: room.insets, margins: room.margins, c.name)
    guard cs.count == 13 else { continue }
    let onScreen = cs.map { $0.frame.offsetBy(dx: c.place.minX, dy: c.place.minY) }
    let hits = cs.map { $0.hit.offsetBy(dx: c.place.minX, dy: c.place.minY) }
    // The whole width: LT and RT as near one edge as the other, the D-pad and B 4 points in from them.
    let left = onScreen.map(\.minX).min()!, right = c.screen.width - onScreen.map(\.maxX).max()!
    check(abs(left - c.edge) < 0.5 && abs(right - c.edge) < 0.5, "\(c.name): \(c.edge) points from both edges (\(left), \(right))")
    check(abs(onScreen[1].minX - c.edge - 4) < 0.5 && abs(c.screen.width - onScreen[4].maxX - c.edge - 4) < 0.5, "\(c.name): the D-pad and B at the edges")
    for (i, control) in cs.enumerated() {
        check(!hits[i].intersects(c.camera), "\(c.name): \(control.label) off the camera")
        check(onScreen[i].maxY <= c.screen.height - 34, "\(c.name): \(control.label) over the home indicator (\(onScreen[i].maxY))")
        check(c.kind != .fullScreen || onScreen[i].minX >= 23.5, "\(c.name): \(control.label) off the swipe in's band")
    }
    // Mirrored: the sticks, the triggers and the shoulders, View and Menu, about the screen's middle.
    for (a, b) in [(0, 2), (7, 9), (8, 10), (11, 12)] {
        check(abs(onScreen[a].midX + onScreen[b].midX - c.screen.width) < 0.5, "\(c.name): \(cs[a].label) and \(cs[b].label) mirrored")
    }
    check(cs[0].radius >= c.stick, "\(c.name): sticks of \(c.stick) points or more (\(cs[0].radius))")
    // As it was: the whole column kept clear. Still so where iOS says nothing of the camera, and where the camera is in
    // the place.
    for (why, camera) in [("nothing read", nil), ("no camera", []), ("the camera in the place", [CGRect(x: c.place.width / 2, y: 40, width: 53, height: 53)])] as [(String, [CGRect]?)] {
        let kept = c.room(camera: camera)
        check(!kept.wide && kept.margins == L.usualMargins && kept.insets.left >= c.safeIn.left && kept.insets.right == c.safeIn.right,
              "\(c.name), \(why): the column kept clear (\(kept.insets))")
        let old = L.controls(size: c.place.size, insets: kept.insets, margins: kept.margins)
        check(old[0].radius <= cs[0].radius && old[0].radius > 0, "\(c.name): the controls no smaller than with the column kept (\(old[0].radius), \(cs[0].radius))")
    }
    check(R.note(controls: cs) != nil, "\(c.name): room for the line")
}
do {
    // What Noah saw: 82 points and more of the screen's right side empty, sticks of 37 points.
    let c = covers[0], was = c.room(camera: nil), cs = L.controls(size: c.place.size, insets: was.insets, margins: was.margins)
    check(cs.map { $0.frame.maxX + c.place.minX }.max()! <= 382 && cs[0].radius <= 38, "before: nothing past the column's edge, small sticks")
    // A place right under the camera is clear of it; a point into it, not.
    let under = CGRect(x: 20, y: -60, width: 53, height: 60.4), into = CGRect(x: 20, y: -60, width: 53, height: 61)
    check(covers[2].room(camera: [under]).wide && !covers[2].room(camera: [into]).wide, "right under the camera, and a point into it")
    // Beside the camera (a picture taller than wide in full screen): 8 points inside the picture at the least.
    let beside = R.room(area: CGSize(width: 603.7, height: 466), screen: CGRect(x: -74.3, y: 0, width: 678, height: 466),
                        safe: L.Insets(top: 0, left: 9.7, bottom: 34, right: 0), swipe: 84, swipeOnCover: 24, place: .fullScreen,
                        camera: [CGRect(x: -53, y: 21.3, width: 53, height: 53)])
    check(beside.wide && beside.insets == L.Insets(top: 12, left: 24, bottom: 34, right: 24), "beside the camera (\(beside.insets))")
    let inPane = R.room(area: CGSize(width: 500, height: 300), screen: CGRect(x: -80, y: -80, width: 678, height: 466),
                        safe: L.Insets(top: 0, left: 4, bottom: 0, right: 0), swipe: 84, swipeOnCover: 24, place: .pane, camera: [CGRect(x: -60, y: -60, width: 53, height: 53)])
    check(inPane.insets == L.Insets(top: 12, left: 8, bottom: 0, right: 8), "a picture that stands in by itself: 8 points inside it (\(inPane.insets))")
}
// Everywhere else nothing changed: the safe area, the swipe in's band less the tight margin, the usual margins, whatever the place.
for place in [R.Place.trackpad, .pane, .fullScreen] {
    for (screen, safe, swipe, want) in [
        (CGRect(x: 0, y: 0, width: 951, height: 669), L.Insets(top: 0, left: 0, bottom: 34, right: 0), CGFloat(24), L.Insets(top: 0, left: 16, bottom: 34, right: 0)),
        (CGRect(x: -14, y: -500, width: 669, height: 951), L.Insets(top: 0, left: 0, bottom: 18, right: 0), 24, L.Insets(top: 0, left: 2, bottom: 18, right: 0)),
        (CGRect(x: 0, y: 0, width: 932, height: 430), L.Insets(top: 0, left: 59, bottom: 21, right: 59), 59, L.Insets(top: 0, left: 59, bottom: 21, right: 59)),
        (CGRect(x: -100, y: 0, width: 932, height: 430), L.Insets(), 24, L.Insets())] as [(CGRect, L.Insets, CGFloat, L.Insets)] {
        let room = R.room(area: CGSize(width: 600, height: 300), screen: screen, safe: safe, swipe: swipe, swipeOnCover: 24, place: place, camera: nil)
        check(room == R.Room(insets: want, margins: [.init(edge: 16, gap: 10), .init(edge: 8, gap: 8)], wide: false), "off the cover, \(place): as it was (\(room.insets))")
        // A camera read where no safe area is at a side (the cover's other ways): nothing to use.
        if safe.left == 0, safe.right == 0 {
            check(!R.room(area: CGSize(width: 600, height: 300), screen: screen, safe: safe, swipe: swipe, swipeOnCover: 24, place: place,
                          camera: [CGRect(x: 0, y: -99, width: 5, height: 5)]).wide, "no column in the place, \(place): as it was")
        }
    }
}
// The line has room in the Duo's open poses and an iPad's too; where View and Menu took the middle, between the shoulders
// on the wider iPhones, else Settings alone says it.
for (name, size, room) in [("Duo open sideways", CGSize(width: 935, height: 545), true), ("Duo laptop", CGSize(width: 641, height: 300), true),
                           ("iPhone 15 Pro upright", CGSize(width: 365, height: 345), true), ("iPhone SE upright", CGSize(width: 347, height: 237), false)] {
    check((R.note(controls: L.controls(size: size)) != nil) == room, "\(name): \(room ? "room" : "no room") for the line")
}
check(R.note(controls: []) == nil, "no controls, no line")

// The largest that fits: a sideways phone's pane gets full-size controls; a roomier one never smaller ones.
check(L.controls(size: CGSize(width: 836, height: 377))[0].radius >= 48, "an iPhone sideways: large sticks (\(L.controls(size: CGSize(width: 836, height: 377))[0].radius))")
for (name, size) in [("the cover sideways", CGSize(width: 575, height: 369)), ("the laptop pose's trackpad", CGSize(width: 641, height: 300)),
                     ("the book pose's pane", CGSize(width: 935, height: 545))] {
    check(L.controls(size: size, roomyOnly: true) != nil, "\(name): the sticks two thumbs apart")
}
check(L.controls(size: CGSize(width: 1350, height: 900))[0].radius == L.Sizes.full.stick, "an iPad sideways: full-size sticks")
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
check(P.fullScreenArea(screen: CGSize(width: 669, height: 951), foldBand: CGRect(x: 0, y: 455.5, width: 669, height: 40))
        == CGRect(x: 0, y: 495.5, width: 669, height: 455.5), "full screen in the laptop pose: below the fold")
check(P.fullScreenArea(screen: CGSize(width: 393, height: 800), foldBand: nil) == CGRect(x: 0, y: 400, width: 393, height: 400), "full screen upright: the lower half")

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

// The tracker: fingers, slides, clicks
do {
    let cs = L.controls(size: CGSize(width: 935, height: 545))
    func at(_ k: L.Kind) -> L.Control { cs.first { $0.kind == k }! }
    var t = L.Tracker()
    check(!t.began(1, at: CGPoint(x: 467, y: 200), time: 0, controls: cs), "a touch off the controls is no control's")
    check(t.began(1, at: at(.button(.south)).center, time: 0, controls: cs), "a touch on A")
    check(t.state(slot: 2, controls: cs) == PadState(slot: 2, held: [.south]), "A held, as the slot asked")
    t.moved(1, to: at(.button(.east)).center)
    check(t.state(slot: 0, controls: cs).held == [.east], "slid from A to B: B held")
    t.moved(1, to: at(.button(.south)).center.applying(.init(translationX: 0, y: 200)))
    check(t.state(slot: 0, controls: cs).held == [], "slid off the face buttons: nothing held")
    _ = t.ended(1, time: 1, controls: cs)
    let ls = at(.stick(right: false))
    check(t.began(2, at: ls.center, time: 2, controls: cs), "a thumb on the left stick")
    t.moved(2, to: CGPoint(x: ls.center.x + ls.radius, y: ls.center.y))
    check(t.state(slot: 0, controls: cs).lx == 32767 && t.state(slot: 0, controls: cs).ly == 0, "the left stick pushed right")
    check(t.knobs(cs)[0] == CGPoint(x: ls.center.x + ls.radius, y: ls.center.y), "its knob at the rim")
    check(t.began(3, at: at(.trigger(right: true)).center, time: 2, controls: cs), "a second finger on RT")
    check(t.began(4, at: at(.dpad).center.applying(.init(translationX: 0, y: -40)), time: 2, controls: cs), "a third on the D-pad's up")
    let three = t.state(slot: 0, controls: cs)
    check(three.lx == 32767 && three.rt == 65535 && three.held == [.up] && three.lt == 0, "three fingers at once: \(three)")
    check(t.held(cs) == [0, 1, cs.firstIndex { $0.kind == .trigger(right: true) }!], "the three controls lit")
    t.moved(3, to: at(.trigger(right: true)).center.applying(.init(translationX: 0, y: 300)))
    check(t.state(slot: 0, controls: cs).rt == 0, "a finger slid well off RT lets it go")
    check(t.ended(2, time: 2.5, controls: cs) == [], "a long push of the stick is no click")
    check(t.state(slot: 0, controls: cs).lx == 0, "the stick let go is centred")
    let rs = at(.stick(right: true))
    _ = t.began(5, at: rs.center, time: 3, controls: cs)
    check(t.ended(5, time: 3.1, controls: cs) == .rightStick, "a quick tap on the right stick clicks it (R3)")
    _ = t.began(6, at: ls.center, time: 4, controls: cs)
    check(t.ended(6, time: 4.3, controls: cs) == [], "a tap held too long is no click")
    t.cancelAll()
    check(t.touches.isEmpty && t.state(slot: 0, controls: cs) == PadState(slot: 0), "cancelled: neutral")
}
print(failures == 0 ? "gamepad: all \(checks) checks passed" : "gamepad: \(failures) of \(checks) checks FAILED")
exit(failures == 0 ? 0 : 1)
