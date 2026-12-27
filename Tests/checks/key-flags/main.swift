import CoreGraphics
import Foundation

// KeyEventFlags (Sources/SillHost/KeyEventFlags.swift): what a keyboard's own key event carries beside its modifiers,
// put back on a device's keys. The two tables against the events CoreGraphics itself makes (made here, never posted); the
// Mac's own shortcuts, which look for fn (⌃← switched no desktop: mails of 2026-12-16 and 12-18); the flags left after
// every key's up, which the next click starts from (KeyStrokes); and random sessions of two devices.
// Compiled by ../module.py with KeyStrokes, GestureChords and StreamProtocol's Input, -package-name sill.

var failures = 0, checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}
func hex(_ v: UInt64) -> String { "0x" + String(v, radix: 16) }

let command = KeyStrokes.command, shift = KeyStrokes.shift, control = KeyStrokes.control, option = KeyStrokes.option
let four = command | shift | control | option
let fn = KeyEventFlags.fn, keypad = KeyEventFlags.numericPad
/// The low bits a modifier's own key sets (IOLLEvent.h's NX_DEVICE…KEYMASK).
let sideBits: UInt64 = 0x207F
final class Conn {}

// MARK: The tables, against CoreGraphics

check(CGEventFlags.maskSecondaryFn.rawValue == fn && CGEventFlags.maskNumericPad.rawValue == keypad, "fn and the numeric pad are CGEventFlags' masks")
/// Bits CoreGraphics sets on every event it makes, a keyboard's or not.
let everywhere: UInt64 = 0x2000_0000 | 0x100
let source = CGEventSource(stateID: .privateState)          // nothing held at this Mac shows in it
var compared = 0
for (usage, key) in KeyStrokes.virtualKeys.sorted(by: { $0.key < $1.key }) where key != 57 {       // Caps Lock's own is its state
    guard let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: true) else { continue }
    compared += 1
    let made = event.flags.rawValue & ~everywhere
    if let side = KeyEventFlags.sides[key] {
        check(made == side.bit | side.flag, "key \(key) (usage \(hex(UInt64(usage)))): CoreGraphics gives \(hex(made)), the table \(hex(side.bit | side.flag))")
        check(KeyStrokes.modifierKeys[usage] == side.flag, "key \(key): the flag KeyStrokes holds for it")
    } else {
        check(made == KeyEventFlags.own(key), "key \(key) (usage \(hex(UInt64(usage)))): CoreGraphics gives \(hex(made)), the table \(hex(KeyEventFlags.own(key)))")
    }
}
check(compared == 0 || compared == 85, "every key a device sends but Caps Lock compared (\(compared))")
check(KeyEventFlags.sides.count == 8 && Set(KeyEventFlags.sides.values.map(\.bit)).count == 8, "eight modifier keys, each with a bit of its own")
check([123, 124, 125, 126].allSatisfy { KeyEventFlags.own($0) == fn | keypad } && KeyEventFlags.own(103) == fn && KeyEventFlags.own(115) == fn
      && KeyEventFlags.own(49) == 0 && KeyEventFlags.own(0) == 0 && KeyEventFlags.own(53) == 0 && KeyEventFlags.own(36) == 0,
      "the arrows fn and the numeric pad, F11 and Home fn; Space, A, Escape and Return nothing")

// MARK: The model: a device's keys through KeyStrokes, posted with KeyEventFlags' flags

struct Mac {
    struct Event: Equatable, CustomStringConvertible {
        var key: UInt16; var down: Bool; var flags: UInt64
        var description: String { "\(key) \(down ? "down" : "up") \(hex(flags))" }
    }
    var keys = KeyStrokes(), flags = KeyEventFlags()
    var posted: [Event] = []
    /// The HID state table: the last keyboard event's flags, as KeyStrokes infers.
    var table: UInt64 { posted.last?.flags ?? 0 }
    var strokes: [KeyStroke] = []
    mutating func key(_ usage: UInt16, _ down: Bool, _ modifiers: UInt64 = 0, from device: Conn) {
        for s in keys.key(usage: usage, down: down, modifiers: modifiers, from: ObjectIdentifier(device)) ?? [] { post(s) }
    }
    mutating func post(_ s: KeyStroke) { strokes.append(s); posted.append(Event(key: s.virtualKey, down: s.down, flags: flags.posting(s))) }
    mutating func leave(_ device: Conn) { for s in keys.release(ObjectIdentifier(device)) { post(s) } }
}
func expect(_ mac: Mac, _ want: [(UInt16, Bool, UInt64)], _ what: String, line: Int = #line) {
    let w = want.map { Mac.Event(key: $0.0, down: $0.1, flags: $0.2) }
    check(mac.posted == w, "\(what): \(mac.posted), expected \(w)", line: line)
}
let uLeft: UInt16 = 0x50, uUp: UInt16 = 0x52, uF11: UInt16 = 0x44, uS: UInt16 = 0x16, uSpace: UInt16 = 0x2C
let uLCtrl: UInt16 = 0xE0, uLShift: UInt16 = 0xE1, uLOpt: UInt16 = 0xE2, uLCmd: UInt16 = 0xE3, uRCtrl: UInt16 = 0xE4, uROpt: UInt16 = 0xE6, uRCmd: UInt16 = 0xE7

// MARK: The Mac's own shortcuts

// ⌃← from a device's keyboard: Move left a space is key 123 with control and fn, as this Mac's window server keeps it
// (GestureChords.defaults, read there on 2026-09-26, and again on macOS 27.3). KeyStrokes' flags alone have no fn.
do {
    let stored = GestureChords.defaults[79]!
    var mac = Mac(); let d = Conn()
    mac.key(uLCtrl, true, control, from: d); mac.key(uLeft, true, control, from: d); mac.key(uLeft, false, control, from: d); mac.key(uLCtrl, false, 0, from: d)
    expect(mac, [(59, true, control | 1), (123, true, control | 1 | fn | keypad), (123, false, control | 1), (59, false, 0)], "⌃←")
    check(stored.keyCode == 123 && mac.strokes[1].flags & (four | fn) != stored.modifiers, "without them it is not the shortcut: the cause")
    check(mac.posted[1].flags & (four | fn) == stored.modifiers, "with them it is: \(hex(mac.posted[1].flags)) against \(hex(stored.modifiers))")
}
for (id, usage, held, name) in [(32, uUp, control, "⌃↑, Mission Control"), (36, uF11, UInt64(0), "F11, Show Desktop")] {
    let stored = GestureChords.defaults[id]!
    var mac = Mac(); let d = Conn()
    if held != 0 { mac.key(uLCtrl, true, held, from: d) }
    mac.key(usage, true, held, from: d)
    let down = mac.posted.last!
    check(down.key == stored.keyCode && down.flags & (four | fn) == stored.modifiers, "\(name): \(down), stored \(hex(stored.modifiers))")
}

// MARK: Which key of a pair

do {
    var mac = Mac(); let d = Conn()
    mac.key(uLCmd, true, command, from: d); mac.key(uRCmd, true, command, from: d); mac.key(uS, true, command, from: d)
    mac.key(uS, false, command, from: d); mac.key(uLCmd, false, command, from: d); mac.key(uRCmd, false, 0, from: d)
    expect(mac, [(55, true, command | 8), (54, true, command | 0x18), (1, true, command | 0x18), (1, false, command | 0x18), (54 + 1, false, command | 0x10), (54, false, 0)],
           "both ⌘ keys: each its own bit, and what is left after one goes up")
}
do {
    var mac = Mac(); let d = Conn()
    mac.key(uRCtrl, true, control, from: d); mac.key(uROpt, true, control | option, from: d); mac.key(uLShift, true, control | option | shift, from: d)
    check(mac.table == control | option | shift | 0x2000 | 0x40 | 2, "right ⌃, right ⌥ and left ⇧: \(hex(mac.table))")
    mac.leave(d)
    check(mac.table == 0, "nothing left once their device leaves: \(hex(mac.table))")
}
// An older device's ⌘Space, one key down and up with the flag: no ⌘ key is down, so no side is claimed.
do {
    var mac = Mac(); let d = Conn()
    mac.key(uSpace, true, command, from: d); mac.key(uSpace, false, command, from: d)
    expect(mac, [(49, true, command), (49, false, 0)], "⌘ that only rides a key")
}
// A side is never said without its flag: a text's letting go, or a key the device says is without ⌘.
do {
    var flags = KeyEventFlags()
    _ = flags.posting(KeyStroke(virtualKey: 55, down: true, flags: command))
    check(flags.posting(KeyStroke(virtualKey: 49, down: true, flags: 0)) == 0, "a key posted without ⌘ while its key is down: no side either")
}

// MARK: A held key's repeats

do {
    var mac = Mac(); let d = Conn()
    mac.key(uLOpt, true, option, from: d); mac.key(uLeft, true, option, from: d)
    check(mac.flags.repeating(123, flags: option) == option | 0x20 | fn | keypad, "⌥← repeats as its down: \(hex(mac.flags.repeating(123, flags: option)))")
    mac.key(uLOpt, false, 0, from: d)
    check(mac.flags.repeating(123, flags: 0) == fn | keypad, "and plain once ⌥ is up")
}

// MARK: The log's words

check(KeyEventFlags.described(0) == nil && KeyEventFlags.described(command) == nil, "nothing beside the modifiers: no words")
check(KeyEventFlags.described(control | 1 | fn | keypad) == "fn, keypad, left control", "⌃←'s: \(KeyEventFlags.described(control | 1 | fn | keypad) ?? "nil")")
for (bit, name): (UInt64, String) in [(0x1, "left control"), (0x2000, "right control"), (0x20, "left option"), (0x40, "right option"),
                                      (0x2, "left shift"), (0x4, "right shift"), (0x8, "left command"), (0x10, "right command")] {
    check(KeyEventFlags.described(bit) == name, "\(name) by itself: \(KeyEventFlags.described(bit) ?? "nil")")
}
check(KeyEventFlags.described(0x207F) == "left control, right control, left option, right option, left shift, right shift, left command, right command",
      "all eight: \(KeyEventFlags.described(0x207F) ?? "nil")")

// MARK: Random sessions

struct Seeded: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 { state &+= 0x9E3779B97F4A7C15; var z = state; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; return z ^ (z >> 31) }
}
var rng = Seeded(state: 549)
let plain: [UInt16] = [0x04, uS, uSpace, uLeft, uUp, uF11, 0x4A, 0x4C, 0x28, 0x29, 0x3A]
let modifiers: [UInt16] = [0xE0, 0xE1, 0xE2, 0xE3, 0xE4, 0xE5, 0xE6, 0xE7]
for session in 0..<4000 {
    var mac = Mac(); let devices = [Conn(), Conn()]
    var down: [[UInt16]] = [[], []]
    func said(_ i: Int) -> UInt64 { down[i].reduce(0) { $0 | (KeyStrokes.modifierKeys[$1] ?? 0) } }
    for _ in 0..<Int.random(in: 1...40, using: &rng) {
        let i = Int.random(in: 0...1, using: &rng)
        if let held = down[i].randomElement(using: &rng), Bool.random(using: &rng) {
            down[i].removeAll { $0 == held }
            mac.key(held, false, said(i), from: devices[i])
        } else {
            let u = (Bool.random(using: &rng) ? plain : modifiers).randomElement(using: &rng)!
            if down[i].contains(u) || down[1 - i].contains(u) { continue }
            down[i].append(u)
            mac.key(u, true, said(i), from: devices[i])
        }
    }
    for (n, event) in mac.posted.enumerated() {
        let stroke = mac.strokes[n]
        check(event.flags & ~(fn | keypad | sideBits) == stroke.flags, "session \(session), event \(n): the modifiers are KeyStrokes' own")
        if !stroke.down { check(event.flags & (fn | keypad) == 0, "session \(session), event \(n): an up leaves no fn or keypad behind") }
        for (key, side) in KeyEventFlags.sides where event.flags & side.bit != 0 {
            check(event.flags & side.flag != 0, "session \(session), event \(n): key \(key)'s side with its flag")
        }
        if stroke.down, KeyEventFlags.sides[stroke.virtualKey] == nil { check(event.flags & (fn | keypad) == KeyEventFlags.own(stroke.virtualKey), "session \(session), event \(n): a key's own flags on its down") }
    }
    mac.leave(devices[0]); mac.leave(devices[1])
    check(mac.table == 0, "session \(session): nothing left when both devices have gone: \(hex(mac.table))")
}

print("\(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
