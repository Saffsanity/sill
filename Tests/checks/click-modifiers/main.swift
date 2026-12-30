// The key row's modifiers around a click on the picture (README.md says what is checked).
import Foundation

var passes = 0, fails = 0
func eq<T: Equatable>(_ a: T, _ b: T, _ what: String) { if a == b { passes += 1 } else { fails += 1; print("FAIL \(what): \(a) (want \(b))") } }

let cmd = KeyModifiers.command, shift = KeyModifiers.shift, opt = KeyModifiers.option, ctrl = KeyModifiers.control

/// The input view's clicks (sendPointer), and the Mac behind them: `said` has each click as the Mac makes it, with the modifiers
/// down there.
struct Device {
    var latched: KeyModifiers = [], locked: KeyModifiers = []
    var click = ClickModifiers()
    var keyboard = ForwardedKeys()          // a hardware keyboard's keys down
    var board: KeyModifiers = []            // what fingers hold on Sill's own keyboard, its keys down on the Mac
    var mac = KeyStrokes()
    var said: [String] = [], sent: [InputEvent] = []
    let me = ObjectIdentifier(Marker.self)
    final class Marker {}

    init(latched: KeyModifiers = [], locked: KeyModifiers = []) { (self.latched, self.locked) = (latched.union(locked), locked) }

    mutating func send(_ event: InputEvent) {
        sent.append(event)
        switch event {
        case .key(let usage, let down, let modifiers): _ = mac.key(usage: usage, down: down, modifiers: modifiers, from: me)
        case .pointer(let action, _, _): said.append("\(action) \(KeyStrokes.names(mac.heldFlags))")
        default: break
        }
    }
    mutating func pointer(_ action: PointerAction, lands: Bool = true) {
        let c = click.around(action, lands: lands, latched: latched, others: keyboard.modifiersDown.union(board))
        c.before.forEach { send($0) }
        if lands { send(.pointer(action, x: 0.5, y: 0.5)) }
        c.after.forEach { send($0) }
        if c.uses, let left = ModifierLock.used(latched: latched, locked: locked) { latched = left }
    }
    mutating func pointers(_ actions: PointerAction...) { actions.forEach { pointer($0) } }
    mutating func hardware(_ usage: UInt16, _ down: Bool) {
        if down { if let e = keyboard.began(usage, modifiers: 0, typing: .keys) { send(e) } } else if let e = keyboard.ended(usage) { send(e) }
    }
}
func after(_ device: Device, _ act: (inout Device) -> Void) -> Device { var d = device; act(&d); return d }

// A tap, with nothing latched: as ever, the click alone.
var d = after(Device()) { $0.pointers(.move, .leftDown, .leftUp) }
eq(d.sent, [.pointer(.move, x: 0.5, y: 0.5), .pointer(.leftDown, x: 0.5, y: 0.5), .pointer(.leftUp, x: 0.5, y: 0.5)], "nothing latched: the click alone")

// cmd tapped, then a tap on the picture (bug-ios-input-1): a ⌘-click, once.
d = after(Device(latched: cmd)) { $0.pointers(.move, .leftDown, .leftUp, .move, .leftDown, .leftUp) }
eq(d.said, ["move none", "leftDown command", "leftUp command", "move none", "leftDown none", "leftUp none"], "cmd latched: the first tap alone is a ⌘-click")
eq(d.latched, [], "…and cmd is put out")
eq(d.sent.count, 8, "…its key down once and up once")
eq(d.sent[1], .key(hidUsage: 0xE3, down: true, modifiers: cmd.rawValue), "…cmd's own key, before the button")
eq(d.sent[4], .key(hidUsage: 0xE3, down: false, modifiers: 0), "…and after it")
for one in [ctrl, opt, shift, [cmd, shift], [ctrl, opt, shift, cmd]] as [KeyModifiers] {
    d = after(Device(latched: one)) { $0.pointers(.leftDown, .leftUp, .rightDown, .rightUp) }
    let held = KeyStrokes.names(one.rawValue)
    eq(d.said, ["leftDown \(held)", "leftUp \(held)", "rightDown none", "rightUp none"], "\(held) latched")
    eq(d.mac.down.isEmpty, true, "\(held): nothing left down")
}
// Locked: every click, until its key is tapped again.
d = after(Device(locked: shift)) { $0.pointers(.leftDown, .leftUp, .leftDown, .leftUp) }
eq(d.said, ["leftDown shift", "leftUp shift", "leftDown shift", "leftUp shift"], "shift locked: every click")
eq(d.latched, shift, "…and it stays")
d = after(Device(latched: cmd, locked: shift)) { $0.pointers(.leftDown, .leftUp, .leftDown, .leftUp) }
eq(d.said, ["leftDown shift + command", "leftUp shift + command", "leftDown shift", "leftUp shift"], "shift locked and cmd latched: cmd for one")

// A right click (the hold's, a mouse's), a drag, and a drag cancelled where it was.
d = after(Device(latched: cmd)) { $0.pointers(.move, .rightDown, .rightUp) }
eq(d.said, ["move none", "rightDown command", "rightUp command"], "the hold's right click")
d = after(Device(latched: opt)) { $0.pointers(.leftDown, .move, .move, .leftUp, .move) }
eq(d.said, ["leftDown option", "move option", "move option", "leftUp option", "move none"], "a drag: from the press to the release")
// One tapped during a drag is for what comes next.
d = after(Device()) { $0.pointers(.leftDown, .move); $0.latched = cmd; $0.pointers(.move, .leftUp) }
eq(d.said, ["leftDown none", "move none", "move none", "leftUp none"], "cmd tapped during a drag")
eq(d.latched, cmd, "…waits for the next")
// Two buttons at once: the modifiers until the last is up.
d = after(Device(latched: cmd)) { $0.pointers(.leftDown, .rightDown, .leftUp, .rightUp) }
eq(d.said, ["leftDown command", "rightDown command", "leftUp command", "rightUp command"], "both buttons")
eq(d.mac.down.isEmpty, true, "…and nothing left down")

// Beside the picture: no click, nothing spent; a release with no place still lets the modifiers go, and one with no press sends nothing more.
d = after(Device(latched: cmd)) { $0.pointer(.leftDown, lands: false) }
eq(d.sent, [], "a press beside the picture"); eq(d.latched, cmd, "…spends nothing")
d.pointers(.move, .leftUp)
eq(d.said, ["move none", "leftUp none"], "…and its release is as it was"); eq(d.latched, cmd, "…and spends nothing")
d = after(Device(latched: cmd)) { $0.pointer(.leftDown); $0.pointer(.leftUp, lands: false) }
eq(d.mac.down.isEmpty, true, "a release with no picture left: cmd comes up")

d.sent = []; d.pointer(.leftUp)
eq(d.sent, [.pointer(.leftUp, x: 0.5, y: 0.5)], "a release with no press lets nothing go again")

// A hardware keyboard's keys, and Sill's own keyboard's under a finger, stay down.
d = after(Device(latched: shift)) { $0.hardware(0xE3, true); $0.pointers(.leftDown, .leftUp); $0.said.append(KeyStrokes.names($0.mac.heldFlags)); $0.hardware(0xE3, false) }
eq(d.said, ["leftDown shift + command", "leftUp shift + command", "command"], "shift latched, a hardware cmd held: both, and cmd stays held")
d = after(Device(latched: cmd)) { $0.hardware(0xE3, true); $0.pointers(.leftDown, .leftUp); $0.said.append(KeyStrokes.names($0.mac.heldFlags)) }
eq(d.said, ["leftDown command", "leftUp command", "command"], "cmd latched and held: the held one is not let go")
d = after(Device(latched: [cmd, shift])) {
    $0.send(.key(hidUsage: 0xE2, down: true, modifiers: opt.rawValue)); $0.board = opt
    $0.pointers(.leftDown, .leftUp); $0.said.append(KeyStrokes.names($0.mac.heldFlags))
}
eq(d.said, ["leftDown option + shift + command", "leftUp option + shift + command", "option"], "opt under a finger on Sill's own keyboard")

// Where the input view hangs on it: every click on the picture goes out through sendPointer.
let view = try! String(contentsOfFile: "iOSClient/InputOverlay.swift", encoding: .utf8)
let way = view.components(separatedBy: "private func sendPointer(").last!.components(separatedBy: "// MARK:")[0]
let order = ["{ hands?.used() }", "clickModifiers.around(action, lands: p != nil, latched: latchedModifiers,", "others: forwarded.modifiersDown.union(hands?.held() ?? [])",
             "click.before.forEach(send)", "send(.pointer(action,", "click.after.forEach(send)", "if click.uses { consumeLatch() }"].map { way.range(of: $0)?.lowerBound }
eq(order.contains(nil), false, "sendPointer asks for them")
eq(order.compactMap { $0 }, order.compactMap { $0 }.sorted(), "…and sends them in their order")
for button in ["leftDown", "rightDown"] {
    let past = view.components(separatedBy: "\n").filter { $0.contains("send(.pointer(.\(button)") && !$0.contains("scriptPen") }
    eq(past.count, button == "leftDown" ? 1 : 0, "no other click but the script's pen (Debug): \(button)")
}
let screen = try! String(contentsOfFile: "iOSClient/PortraitStreamScreen.swift", encoding: .utf8)
eq(screen.contains("                         hands: typing.hands,\n"), true, "the upright picture knows of Sill's own keyboard")

print("click-modifiers: \(passes) passed, \(fails) failed")
exit(fails == 0 ? 0 : 1)
