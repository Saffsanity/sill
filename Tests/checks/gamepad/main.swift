import Foundation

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
    check(c.next(now: 1.003) == nil, "never closer than 4 ms")
    check(c.next(now: 1.004)?.pads.first?.lx == 1000, "at 4 ms it goes")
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
    // Detached
    c.detach(1)
    check(c.next(now: 9.5)?.pads == [.neutral(slot: 1)], "a detached controller's neutral state goes")
    c.taken()
    // Two controllers in one message
    c.read(PadState(slot: 2, held: [.west])); c.read(PadState(slot: 0, held: [.up]))
    check(c.next(now: 10)?.pads.map(\.slot) == [0, 2], "two changed controllers in one message, by slot")
    // Leaving
    c.read(PadState(slot: 0, held: [.down]))
    let leave = c.leave(now: 10.001)
    check(leave?.pads == [.neutral(slot: 0), .neutral(slot: 1), .neutral(slot: 2)], "the leave: every known controller neutral, at once: \(String(describing: leave?.pads))")
    c.reset()
    check(c.next(now: 11) == nil, "nothing after the leave")
    var fresh = G.Coalescer()
    check(fresh.leave(now: 0) == nil, "no controller ever read: no leave")
    c.read(PadState(slot: 0, held: [.south]))
    c.reset()
    check(c.next(now: 12) != nil, "a reset (a new connection) lets the next go")
}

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

let mac = "Noah’s Mac", what = "Play games on Noah’s Mac with a controller connected to this iPad. Connect one in Settings › Bluetooth."
check(G.title == "Game Controller", "the row's title")
check(G.footnote(on: false, device: "iPad", mac: mac, hostGamepads: 1, status: .on, controllers: ["X"]) == what, "off: what it does")
check(G.footnote(on: true, device: "iPad", mac: mac, hostGamepads: nil, status: nil, controllers: []) == what + " Update Sill on Noah’s Mac to use it there.", "an older Mac")
check(G.footnote(on: true, device: "iPad", mac: mac, hostGamepads: 0, status: nil, controllers: []) == what + " Turn on Use iPhone and iPad controllers in Sill’s Settings on Noah’s Mac.", "the Mac's switch off, no status yet")
check(G.footnote(on: true, device: "iPad", mac: mac, hostGamepads: 0, status: .off, controllers: []).hasSuffix("in Sill’s Settings on Noah’s Mac."), "the Mac's switch off")
check(G.footnote(on: true, device: "iPad", mac: mac, hostGamepads: 0, status: .notReady, controllers: []) == what + " This version of Sill on Noah’s Mac can’t make game controllers yet.", "a Mac that can't")
check(G.footnote(on: true, device: "iPhone", mac: mac, hostGamepads: 1, status: .unpaired, controllers: []).hasSuffix("Pair this iPhone with Noah’s Mac to use it."), "unpaired")
check(G.footnote(on: true, device: "iPad", mac: mac, hostGamepads: 1, status: .full, controllers: []).hasSuffix("Noah’s Mac has four controllers already."), "full")
check(G.footnote(on: true, device: "iPad", mac: mac, hostGamepads: 1, status: .locked, controllers: []).hasSuffix("It waits while Noah’s Mac is locked."), "locked")
check(G.footnote(on: true, device: "iPad", mac: mac, hostGamepads: 1, status: .offConsole, controllers: []).hasSuffix("It waits while Noah’s Mac is locked."), "off console")
check(G.footnote(on: true, device: "iPad", mac: mac, hostGamepads: 1, status: .on, controllers: []) == "No controller is connected. Connect one in Settings › Bluetooth.", "none connected")
check(G.footnote(on: true, device: "iPad", mac: mac, hostGamepads: 1, status: .on, controllers: ["A · Player 1", "B"]) == "A · Player 1\nB", "each controller on a line")
check(G.controllerLine(name: "Xbox Wireless Controller", player: 2) == "Xbox Wireless Controller · Player 2" && G.controllerLine(name: "DualSense", player: nil) == "DualSense", "a controller's line")
check(G.spacing == 0.004 && G.heartbeat == 0.25, "4 ms between states, 250 ms heartbeat")

print(failures == 0 ? "gamepad: all \(checks) checks passed" : "gamepad: \(failures) of \(checks) checks FAILED")
exit(failures == 0 ? 0 : 1)
