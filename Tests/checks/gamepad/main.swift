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

let mac = "Noah’s Mac", what = "Play games on Noah’s Mac with a controller connected to this iPad by Bluetooth or a cable."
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
check(G.footnote(on: true, device: "iPad", mac: mac, hostGamepads: 1, status: .on, controllers: []) == "No controller is connected. Pair one in Settings › Bluetooth, or plug one in.", "none connected")
check(G.footnote(on: true, device: "iPad", mac: mac, hostGamepads: 1, status: .on, controllers: ["A · Player 1", "B"]) == "A · Player 1\nB", "each controller on a line")
check(G.controllerLine(name: "Xbox Wireless Controller", player: 2) == "Xbox Wireless Controller · Player 2" && G.controllerLine(name: "DualSense", player: nil) == "DualSense", "a controller's line")
check(G.spacing == 0.001 && G.heartbeat == 0.25, "1 ms between states, 250 ms heartbeat")
check(G.Coalescer().spacing == G.spacing && G.Coalescer(spacing: 0.004).spacing == 0.004, "the coalescer's spacing is the policy's unless given")

// MARK: The touch controller's switch, words and when it shows

check(G.touchSwitchKey == "Sill.touchController" && G.touchLayoutKey == "Sill.touchControllerLayout", "the touch controller's keys")
check(!UserDefaults(suiteName: "gamepad-check-\(getpid())")!.bool(forKey: G.touchSwitchKey), "the touch controller off unless turned on")
for on in [false, true] { for connected in [false, true] { for active in [false, true] { for covered in [false, true] {
    check(G.touchShown(touchOn: on, connected: connected, active: active, covered: covered) == (on && connected && active && !covered),
          "touchShown(on \(on), connected \(connected), active \(active), covered \(covered))")
}}}}
check(G.touchTitle == "Touch Controller" && G.touchLayoutTitle == "Layout" && G.touchName == "Touch Controller", "the touch controller's titles")
check(G.touchFootnote(mac: mac) == "Sticks and buttons over the picture, to play games on Noah’s Mac without a controller. Touches between them still reach Noah’s Mac.",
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

// MARK: The touch controller's layout (TouchPadLayout)

typealias L = TouchPadLayout
check(L.Style.stored(nil) == .standard && L.Style.stored("compact") == .compact && L.Style.stored("x") == .standard, "Standard unless Compact is stored")
check(L.Style.standard.title == "Standard" && L.Style.compact.title == "Compact" && L.Style.allCases == [.standard, .compact], "the two layouts' names")
// The Duo's poses (the picture's pane sideways, open flat and on the cover; the controls' room in the laptop pose), an
// iPhone either way, an iPad either way.
let areas: [(String, CGSize)] = [("Duo open sideways", CGSize(width: 935, height: 545)), ("Duo cover sideways", CGSize(width: 662, height: 390)),
                                 ("Duo cover sideways, its pane", CGSize(width: 575, height: 369)), ("Duo laptop, the trackpad's room", CGSize(width: 637, height: 300)),
                                 ("Duo laptop, below the fold", CGSize(width: 669, height: 360)), ("Duo upright, under the bar", CGSize(width: 669, height: 380)),
                                 ("iPhone sideways", CGSize(width: 836, height: 377)), ("iPhone upright, the lower half", CGSize(width: 393, height: 426)),
                                 ("iPad sideways", CGSize(width: 1350, height: 900)), ("iPad upright, under the bar", CGSize(width: 1008, height: 640))]
for style in L.Style.allCases {
    for (name, size) in areas {
        let cs = L.controls(style, size: size)
        let what = "\(style.rawValue), \(name)"
        check(cs.count == 13, "\(what): thirteen controls (\(cs.count))")
        let kinds = cs.map(\.kind)
        let want: [L.Kind] = [.stick(right: false), .dpad, .stick(right: true), .button(.south), .button(.east), .button(.west), .button(.north),
                              .trigger(right: false), .button(.leftShoulder), .trigger(right: true), .button(.rightShoulder), .button(.view), .button(.menu)]
        check(kinds == want, "\(what): every control once: \(kinds)")
        let bounds = CGRect(origin: .zero, size: size).insetBy(dx: L.margin - 0.5, dy: L.margin - 0.5)
        for c in cs {
            check(bounds.contains(c.frame), "\(what): \(c.label) inside the margin: \(c.frame)")
            check(c.hit.width >= L.minHit && c.hit.height >= L.minHit && c.hit.contains(c.frame), "\(what): \(c.label) has a touch area of 44 points: \(c.hit)")
            check(c.radius >= 15, "\(what): \(c.label) large enough to see: \(c.radius)")
        }
        for i in cs.indices { for j in cs.indices where j > i {
            check(!cs[i].frame.insetBy(dx: 1, dy: 1).intersects(cs[j].frame), "\(what): \(cs[i].label) and \(cs[j].label) apart")
        }}
        // Each side's controls on its side; View and Menu clear of the middle's 40-point band (the Duo's fold).
        for c in cs {
            switch c.kind {
            case .stick(right: false), .dpad, .trigger(right: false), .button(.leftShoulder):
                check(c.frame.maxX <= size.width / 2, "\(what): \(c.label) on the left")
            case .stick(right: true), .trigger(right: true), .button(.rightShoulder), .button(.south), .button(.east), .button(.west), .button(.north):
                check(c.frame.minX >= size.width / 2, "\(what): \(c.label) on the right")
            case .button(.view), .button(.menu):
                check(c.frame.maxX <= size.width / 2 - 20 || c.frame.minX >= size.width / 2 + 20, "\(what): \(c.label) clear of a fold down the middle")
            default: break
            }
        }
        // A touch on each control's centre takes it; the sticks are at the bottom, the shoulders at the top or the sides.
        for (i, c) in cs.enumerated() { check(L.control(at: c.center, in: cs) == i, "\(what): a touch on \(c.label) takes it") }
        let leftStick = cs[0], rightStick = cs[2]
        check(leftStick.frame.maxY >= size.height - L.margin - 12 && rightStick.frame.maxY >= size.height - L.margin - 12, "\(what): the sticks at the bottom")
        check(leftStick.floating == (style == .compact) && !rightStick.floating, "\(what): only Compact's left stick floats")
        if size.width >= 560 { check(abs(cs[3].center.y - rightStick.center.y) < rightStick.radius * 2 && cs[3].center.x > rightStick.center.x, "\(what): wide, the face buttons beside the right stick") }
        // Between the controls the picture takes the touch (Standard: everywhere but the controls; Compact: but its zone).
        let middle = CGPoint(x: size.width / 2, y: size.height * 0.6)
        check(L.control(at: middle, in: cs) == nil, "\(what): the middle of the picture is the picture's")
        if style == .compact {
            let p = CGPoint(x: size.width * 0.3, y: size.height * 0.75)
            if L.control(at: p, in: cs.filter { !$0.floating }) == nil { check(L.control(at: p, in: cs) == 0, "\(what): the lower left floats the left stick") }
        }
        // The narrow layout stacks: the right stick under the face buttons.
        if size.width < 450 { check(cs[3].center.y < rightStick.center.y && abs(cs[3].center.x - rightStick.center.x) < rightStick.radius * 1.5, "\(what): narrow, the face buttons above the right stick") }
    }
}
check(L.controls(.standard, size: CGSize(width: 935, height: 545), fold: CGRect(x: 400, y: 0, width: 140, height: 545))
        .filter { $0.kind == .button(.view) || $0.kind == .button(.menu) }.allSatisfy { $0.frame.maxX <= 400 || $0.frame.minX >= 540 },
      "View and Menu either side of a fold the caller names")
let insetCs = L.controls(.standard, size: CGSize(width: 935, height: 545), insets: .init(top: 0, left: 47, bottom: 21, right: 47))
check(insetCs.allSatisfy { $0.frame.minX >= 47 + L.margin - 0.5 && $0.frame.maxX <= 935 - 47 - L.margin + 0.5 && $0.frame.maxY <= 545 - 21 - L.margin + 0.5 },
      "clear of the safe area")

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
    let cs = L.controls(.standard, size: CGSize(width: 935, height: 545))
    func at(_ k: L.Kind) -> L.Control { cs.first { $0.kind == k }! }
    var t = L.Tracker()
    check(!t.began(1, at: CGPoint(x: 467, y: 300), time: 0, controls: cs), "a touch off the controls is the picture's")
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
do {
    // Compact's floating stick centres under the thumb.
    let size = CGSize(width: 935, height: 545)
    let cs = L.controls(.compact, size: size)
    var t = L.Tracker()
    let land = CGPoint(x: size.width * 0.3, y: size.height * 0.7)
    if L.control(at: land, in: cs) == 0 {
        check(t.began(1, at: land, time: 0, controls: cs), "Compact: a thumb in the lower left")
        check(t.state(slot: 0, controls: cs).lx == 0, "Compact: the stick centred under it, nothing pushed")
        t.moved(1, to: CGPoint(x: land.x, y: land.y - cs[0].radius))
        check(t.state(slot: 0, controls: cs).ly == 32767, "Compact: pushed up from where it landed")
    } else { check(false, "Compact: the lower left is not the floating stick's") }
}

print(failures == 0 ? "gamepad: all \(checks) checks passed" : "gamepad: \(failures) of \(checks) checks FAILED")
exit(failures == 0 ? 0 : 1)
