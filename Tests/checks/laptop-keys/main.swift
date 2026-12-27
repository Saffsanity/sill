import CoreGraphics
import Foundation

// LaptopKeys (iOSClient/LaptopKeys.swift, issue #403): fingers on Sill's own keyboard in the laptop pose. Hands press keys by
// what stands on them; every event goes to a Mac of the check's own (`Mac`), which keeps the keys that are down and objects to
// one pressed twice, let go twice, or an event that says other modifiers are held than are. Compiled by ../module.py.

var failures = 0, checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; if failures <= 60 { print("FAIL (line \(line)): \(what())") } }
}
typealias B = LaptopKeyboard

struct Rng {
    var s: UInt64
    mutating func next() -> UInt64 {
        s &+= 0x9E37_79B9_7F4A_7C15
        var z = s
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9; z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func below(_ n: Int) -> Int { Int(next() % UInt64(n)) }
    mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
}

func named(_ m: KeyModifiers) -> String {
    (m.contains(.control) ? "⌃" : "") + (m.contains(.option) ? "⌥" : "") + (m.contains(.shift) ? "⇧" : "") + (m.contains(.command) ? "⌘" : "")
}
func named(_ usage: UInt16) -> String {
    let others: [UInt16: String] = [0x29: "esc", 0x2B: "tab", 0x28: "return", 0x2A: "delete", 0x2C: "space", 0x50: "left", 0x4F: "right",
                                    0x51: "down", 0x52: "up", 0x4A: "home", 0x4D: "end", 0x4B: "page up", 0x4E: "page down", 0x4C: "forward delete",
                                    0xE0: "ctrl", 0xE1: "shift", 0xE2: "opt", 0xE3: "cmd", 0xE4: "right ctrl", 0xE5: "right shift", 0xE6: "right opt", 0xE7: "right cmd"]
    if let name = others[usage] ?? KeyLegends.us[usage]?.bare { return name }
    return (0x3A...0x45).contains(usage) ? "F\(usage - 0x39)" : "0x\(String(usage, radix: 16))"
}

/// The Mac: what is down on it, and what was pressed, in order ("⇧a", "missionControl").
struct Mac {
    var down: Set<UInt16> = []
    var pressed: [String] = []
    /// Every event by itself: "+shift", "+⇧a", "-⇧a", "-shift".
    var events: [String] = []
    var wrong: [String] = []
    var held: KeyModifiers { down.reduce(into: []) { $0.formUnion(KeyModifiers.flag(forKey: $1) ?? []) } }

    mutating func take(_ sent: [InputEvent]) {
        for event in sent {
            switch event {
            case .key(let usage, let isDown, let modifiers):
                if isDown == down.contains(usage) { wrong.append("\(named(usage)) \(isDown ? "pressed though down" : "let go though up")") }
                if isDown { down.insert(usage) } else { down.remove(usage) }
                let says = KeyModifiers(rawValue: modifiers), letter = (0x04...0x1D).contains(usage)
                // Shift without its key: a capital under Caps Lock.
                if says != held, !(letter && says == held.union(.shift) && held.isDisjoint(with: .shortcutMakers)) {
                    wrong.append("\(named(usage)) \(isDown ? "down" : "up") says \(named(says)), held \(named(held))")
                }
                let own = KeyModifiers.flag(forKey: usage) != nil
                if isDown, !own { pressed.append(named(says) + named(usage)) }
                events.append((isDown ? "+" : "-") + (own ? "" : named(says)) + named(usage))
            case .specialKey(let name, let modifiers):
                if KeyModifiers(rawValue: modifiers) != held { wrong.append("\(name) says \(named(KeyModifiers(rawValue: modifiers))), held \(named(held))") }
                pressed.append(named(held) + name)
                events.append("!" + named(held) + name)
            case .inputSource(let language):
                pressed.append("input source")
                events.append("input source")
                if language != nil { wrong.append("an input source by a language: \(language!)") }
            default: wrong.append("an event no key makes: \(event)")
            }
        }
    }
}

/// A key by what stands on it.
func key(_ name: String) -> B.Key {
    let codes: [String: B.Code] = ["shift": .modifier(0xE1), "right shift": .modifier(0xE5), "ctrl": .modifier(0xE0), "opt": .modifier(0xE2), "cmd": .modifier(0xE3),
                                   "right cmd": .modifier(0xE7), "caps": .capsLock, "fn": .fn, "keyboard": .keyboard]
    let code = codes[name] ?? B.keys.map(\.code).first { if case .key(let usage) = $0 { return named(usage) == name } else { return false } }
    return B.keys.first { $0.code == code }!
}

struct Hands {
    var keys = LaptopKeys()
    var rules = LaptopKeys.Rules()
    var mac = Mac()
    var t = 5_000.0
    var steps: [LaptopKeys.Step] = []
    var ticks: [LaptopKeys.Tick] = []

    mutating func take(_ out: LaptopKeys.Out) {
        mac.take(out.events)
        if let step = out.step { steps.append(step) }
        if let tick = out.tick { ticks.append(tick) }
    }
    mutating func down(_ name: String, by finger: Int = 1) { take(keys.down(finger, on: key(name), at: t, rules)) }
    mutating func up(by finger: Int = 1) { take(keys.up(finger, at: t, rules)) }
    mutating func slide(by finger: Int = 1) { take(keys.slid(finger)) }
    /// Time goes by, each hold doing its work as it comes due.
    mutating func wait(_ seconds: Double) {
        let end = t + seconds
        while let due = keys.next(rules), due <= end { t = due; take(keys.due(at: due, rules)) }
        t = end
    }
    mutating func tap(_ names: String..., for seconds: Double = 0.06) {
        for name in names { down(name, by: 90); wait(seconds); up(by: 90); wait(0.05) }
    }
    /// What happened since the last look, and that nothing was wrong.
    mutating func said(_ line: Int = #line) -> [String] {
        check(mac.wrong.isEmpty, "\(mac.wrong)", line: line)
        defer { mac.pressed = []; mac.events = []; mac.wrong = [] }
        return mac.pressed
    }
    mutating func told(_ line: Int = #line) -> [String] {
        check(mac.wrong.isEmpty, "\(mac.wrong)", line: line)
        defer { mac.pressed = []; mac.events = []; mac.wrong = [] }
        return mac.events
    }
}

func hands(_ change: (inout LaptopKeys.Rules) -> Void = { _ in }) -> Hands {
    var h = Hands()
    change(&h.rules)
    return h
}

check(LaptopKeys.holdSeconds == 0.5 && ModifierLock.holdSeconds == 1.0, "a hold is half a second, a lock a second")

// MARK: Keys

do {
    var h = hands()
    h.down("a"); check(h.told() == ["+a"], "a key goes down as the finger lands")
    check(h.keys.pressed == [key("a").id] && h.keys.next(h.rules) == nil, "its cap is pressed, nothing waits")
    h.wait(3); check(h.told() == [], "held, nothing more: the Mac repeats it")
    h.up(); check(h.told() == ["-a"] && h.keys.pressed.isEmpty, "and comes up with the finger")
    check(h.ticks == [.key], "one tick, as it lands")
    // Quick typing rolls: the second key lands before the first lifts.
    h.down("t", by: 1); h.down("h", by: 2); h.up(by: 1); h.down("e", by: 3); h.up(by: 2); h.up(by: 3)
    check(h.told() == ["+t", "+h", "-t", "+e", "-h", "-e"], "keys roll, each its own finger's")
    // Two fingers on one key: two presses, never a repeat.
    h.down("l", by: 1); h.down("l", by: 2); h.up(by: 1); h.up(by: 2)
    check(h.told() == ["+l", "-l", "+l", "-l"], "two fingers on one key press it twice")
    h.down("a", by: 1); h.slide(by: 1); h.up(by: 1)
    check(h.told() == ["+a", "-a"], "a finger that slides off lets the key go, and its lift does nothing more")
    h.up(by: 77); h.slide(by: 78)
    check(h.told() == [], "a finger that was never down does nothing")
    for name in ["esc", "tab", "return", "delete", "space", "left", "down", "up", "right", "`", "\\", "/", "1", "="] { h.tap(name) }
    check(h.said() == ["esc", "tab", "return", "delete", "space", "left", "down", "up", "right", "`", "\\", "/", "1", "="], "every kind of key is itself")
}

// MARK: Shift, control, option and command

do {
    var h = hands()
    h.tap("shift"); check(h.told() == [] && h.keys.latched == .shift && h.keys.active == .shift, "a tap latches, and sends nothing")
    h.tap("a"); check(h.told() == ["+shift", "+⇧a", "-⇧a", "-shift"] && h.keys.latched == [], "for the next key, which spends it")
    h.tap("b"); check(h.said() == ["b"], "and that one alone")
    h.tap("shift", "shift"); check(h.keys.latched == [] && h.told() == [], "tapped again it lets go")
    h.tap("cmd", "shift", "4"); check(h.told() == ["+shift", "+cmd", "+⇧⌘4", "-⇧⌘4", "-cmd", "-shift"], "two of them together")
    h.tap("right shift", "right cmd"); check(h.keys.latched == [.shift, .command], "the right ones latch the same")
    h.tap("shift", "cmd"); check(h.keys.latched == [], "and the left ones let them go")

    // Held under one finger while others type.
    h.down("shift", by: 1); check(h.told() == [] && h.keys.held == .shift && h.keys.active == .shift, "shift lands: nothing yet, its cap lit")
    h.tap("a", "b"); check(h.told() == ["+shift", "+⇧a", "-⇧a", "+⇧b", "-⇧b"], "its own key goes down once, with the first key")
    h.up(by: 1); check(h.told() == ["-shift"] && h.keys.latched == [], "and up with the finger; it was no tap")
    h.down("cmd", by: 1); h.tap("tab", "tab", "tab"); h.wait(2); h.tap("tab"); h.up(by: 1)
    check(h.told() == ["+cmd", "+⌘tab", "-⌘tab", "+⌘tab", "-⌘tab", "+⌘tab", "-⌘tab", "+⌘tab", "-⌘tab", "-cmd"], "⌘ held, tab four times: the app switcher")
    // Fast: the modifier lifts before the key does.
    h.down("shift", by: 1); h.down("i", by: 2); h.up(by: 1); h.up(by: 2)
    check(h.told() == ["+shift", "+⇧i", "-shift", "-i"], "rolled, shift leaves first")
    // Held and latched together.
    h.tap("cmd"); h.down("shift", by: 1); h.tap("z"); h.up(by: 1)
    check(h.told() == ["+shift", "+cmd", "+⇧⌘z", "-⇧⌘z", "-cmd", "-shift"] && h.keys.latched == [], "⌘ latched and shift held")
    // Latched, its key still down as the next lands: for that key alone.
    h.tap("shift"); h.down("a", by: 1); h.down("b", by: 2); h.up(by: 1); h.up(by: 2)
    check(h.told() == ["+shift", "+⇧a", "-shift", "+b", "-a", "-b"], "a latched shift is let go before the next key")
    // Latched ⌘ down for a key, and a finger on the same ⌘: pressed once, up once, after both.
    h.tap("cmd"); h.down("s", by: 1); h.down("cmd", by: 2); h.wait(0.6)
    check(h.told() == ["+cmd", "+⌘s"], "⌘ is down already for the key")
    h.up(by: 1); check(h.told() == ["-⌘s"], "the finger keeps it down"); h.up(by: 2); check(h.told() == ["-cmd"], "until it leaves")
    // Both shifts, by two fingers.
    h.down("shift", by: 1); h.down("right shift", by: 2); h.tap("a"); h.up(by: 1); h.tap("b"); h.up(by: 2)
    check(h.told() == ["+shift", "+right shift", "+⇧a", "-⇧a", "-shift", "+⇧b", "-⇧b", "-right shift"], "both shifts: one lifts, the other holds on")

    // Held alone: its own key goes down after half a second (a menu, a drawing), and it was no tap.
    h.down("opt", by: 1); check(h.keys.next(h.rules) == h.t + 0.5, "asked again half a second on")
    h.wait(0.49); check(h.told() == [], "not before"); h.wait(0.02); check(h.told() == ["+opt"] && h.keys.next(h.rules) == nil, "then down")
    h.wait(4); h.up(by: 1); check(h.told() == ["-opt"] && h.keys.latched == [], "up with the finger, nothing latched")
    h.down("opt", by: 1); h.wait(0.45); h.up(by: 1); check(h.told() == [] && h.keys.latched == .option, "an unhurried tap still latches")
    h.tap("opt"); check(h.keys.latched == [], "")
    h.down("ctrl", by: 1); h.t += 0.9; h.up(by: 1); check(h.keys.latched == [] && h.told() == [], "nor does one whose hold's time was never told")
    h.down("shift", by: 1); h.slide(by: 1); check(h.keys.latched == [] && h.told() == [], "slid off, no tap")
    check(!h.ticks.contains(.hold), "no hold's tick without Hold to Lock")
}

// MARK: Hold to Lock Modifiers

do {
    var h = hands { $0.holdToLock = true }
    h.down("shift"); h.wait(0.99); check(h.keys.locked == [], "a second"); h.wait(0.02)
    check(h.keys.locked == .shift && h.keys.latched == .shift && h.ticks.last == .hold, "locks, and is felt")
    h.up(); check(h.keys.locked == .shift && h.told() == ["+shift", "-shift"], "its lift lets nothing go")
    h.tap("a", "b"); check(h.said() == ["⇧a", "⇧b"] && h.keys.latched == .shift, "every key has it")
    h.tap("cmd"); h.tap("s"); h.tap("t"); check(h.said() == ["⇧⌘s", "⇧t"], "a tapped one beside it is spent alone")
    h.tap("shift"); check(h.keys.locked == [] && h.keys.latched == [], "a tap lets it go")
    h.down("cmd", by: 1); h.wait(0.3); h.tap("c"); h.wait(2); h.up(by: 1)
    check(h.keys.locked == [] && h.keys.latched == [] && h.said() == ["⌘c"], "one that is used locks nothing, however long it is held")
    // Nor when another key's hold comes due long after: the time is looked at then for every finger.
    h.down("cmd", by: 1); h.tap("c"); h.wait(1.2); h.down("opt", by: 2); h.wait(0.6); h.up(by: 2); h.up(by: 1)
    check(h.keys.locked == [] && h.keys.latched == [] && h.said() == ["⌘c"], "used, it locks nothing at another's hold either")
    h.down("fn", by: 1); h.tap("left"); h.wait(1.2); h.down("opt", by: 2); h.wait(0.6); h.up(by: 2); h.up(by: 1)
    check(h.keys.function == .off && h.said() == ["home"], "nor does a used fn")
    h.down("fn"); h.wait(1.1); h.up(); check(h.keys.function == .locked && h.keys.functionOn && h.keys.functionShown, "fn locks the same")
    h.rules.macTakesSpecialKeys = true
    h.tap("3", "4"); check(h.said() == ["missionControl", "spotlight"] && h.keys.function == .locked, "for every key")
    h.tap("fn"); check(h.keys.function == .off && h.keys.next(h.rules) == nil, "until it is tapped")
    var off = hands()
    off.down("shift"); off.wait(3); off.up(); off.down("fn"); off.wait(3); off.up()
    check(off.keys.locked == [] && off.keys.latched == [] && off.keys.function == .off, "with the switch off nothing locks")
}

// MARK: fn

do {
    var h = hands { $0.macTakesSpecialKeys = true }
    h.tap("fn"); check(h.told() == [] && h.keys.function == .latched && h.keys.functionShown, "fn latches, and sends nothing")
    h.down("3"); check(h.told() == [] && !h.keys.functionOn && h.keys.functionShown, "its icon waits for the lift; the caps stay F1 to F12 until then")
    h.up(); check(h.told() == ["!missionControl"] && !h.keys.functionShown, "a tap does what the icon shows")
    h.tap("3"); check(h.said() == ["3"], "fn was for one key")
    h.tap("fn"); h.down("3"); h.wait(0.5); check(h.told() == ["+F3"] && h.keys.functionDown(key("3").id) && h.ticks.last == .hold, "a hold presses F3 itself")
    h.wait(1); h.up(); check(h.told() == ["-F3"] && !h.keys.functionDown(key("3").id) && !h.keys.functionShown, "down until the finger lifts")
    h.tap("fn", "fn"); check(h.keys.function == .off && !h.keys.functionShown, "tapped again fn lets go")
    h.down("fn", by: 1); h.tap("1", "="); check(h.told() == ["+F1", "-F1", "+F12", "-F12"], "held, as on a Mac: the F keys themselves, at once")
    h.up(by: 1); check(h.keys.function == .off && h.keys.next(h.rules) == nil, "and its lift latches nothing")
    h.tap("fn"); h.down("5"); h.slide(); check(h.told() == [] && !h.keys.functionShown, "a cap slid off presses nothing")
    h.tap("cmd", "fn", "3"); check(h.told() == ["+cmd", "!⌘missionControl", "-cmd"] && h.keys.latched == [], "what is latched rides an icon, and is spent")
    h.down("shift", by: 1); h.tap("fn", "4"); h.up(by: 1); check(h.told() == ["+shift", "!⇧spotlight", "-shift"] && h.keys.latched == [], "and what is held")
    h.tap("opt", "fn"); h.down("1"); h.wait(0.6); h.up(); check(h.told() == ["+opt", "+⌥F1", "-⌥F1", "-opt"], "and the F key of a hold")
    // Everything else fn makes another of, and what it leaves alone.
    for (name, other) in [("left", "home"), ("right", "end"), ("up", "page up"), ("down", "page down"), ("delete", "forward delete")] {
        h.tap("fn", name, name); check(h.said() == [other, name], "fn and \(name)")
    }
    h.tap("fn", "a"); check(h.said() == ["a"] && h.keys.function == .off, "a key fn changes nothing of spends it")
    h.down("fn", by: 1); h.tap("left", "left"); h.up(by: 1); check(h.said() == ["home", "home"], "held, for as many as are pressed")

    // Standard Function Keys: the two the other way round.
    h.rules.standardFunctionKeys = true
    h.tap("fn", "3"); check(h.told() == ["+F3", "-F3"], "Standard Function Keys: a tap is F3")
    h.tap("fn"); h.down("3"); check(h.keys.pressed == [key("3").id], ""); h.wait(0.7)
    check(h.keys.pressed.isEmpty, "its work done, the cap is no longer pressed"); h.up(); check(h.told() == ["!missionControl"], "a hold its icon, once")
    h.down("fn", by: 1); h.down("3", by: 2); check(h.told() == ["!missionControl"], "and so is fn held"); h.up(by: 2); h.up(by: 1); check(h.told() == [], "nothing at the lifts")
    // A Mac before the icons: the F key, from the touch to the lift.
    h.rules.macTakesSpecialKeys = false
    for standard in [false, true] {
        h.rules.standardFunctionKeys = standard
        h.tap("fn"); h.down("3"); check(h.told() == ["+F3"], "an older Mac: F3 as the finger lands"); h.wait(1); h.up(); check(h.told() == ["-F3"], "to its lift")
        h.down("fn", by: 1); h.tap("5"); h.up(by: 1); check(h.told() == ["+F5", "-F5"], "and with fn held")
    }
}

// MARK: caps

do {
    var h = hands()
    h.tap("caps"); check(h.keys.capitals && h.told() == [], "caps makes capitals, the device's own")
    h.tap("a", "z", "1", ",", "space"); check(h.said() == ["⇧a", "⇧z", "1", ",", "space"], "letters go with shift, the rest as they are")
    h.tap("cmd", "a"); check(h.said() == ["⌘a"], "never a shortcut")
    h.tap("shift", "a"); check(h.told() == ["+shift", "+⇧a", "-⇧a", "-shift"], "with shift a capital still")
    h.down("q"); check(h.told() == ["+⇧q"], ""); h.up(); check(h.told() == ["-⇧q"], "up as it went down")
    h.down("q", by: 1); h.down("cmd", by: 2); h.wait(0.6); h.up(by: 1); h.up(by: 2)
    check(h.told() == ["+⇧q", "+cmd", "-⌘q", "-cmd"], "with ⌘ down by then, as a shortcut's key")
    h.tap("caps"); check(!h.keys.capitals, "tapped again it stops"); h.tap("a"); check(h.said() == ["a"], "")
    // Where the Mac's own Caps Lock switches its input source.
    h.rules.capsLockSwitches = true
    h.down("caps"); check(h.told() == [], "the switch waits for the lift"); h.wait(0.1); h.up(); check(h.told() == ["input source"] && !h.keys.capitals, "a tap switches")
    h.down("caps"); check(h.keys.next(h.rules) == h.t + 0.5, ""); h.wait(0.5); check(h.keys.capitals && h.ticks.last == .hold, "a hold is for capitals")
    h.wait(1); h.up(); check(h.told() == [] && h.keys.capitals, "and switches nothing")
    h.tap("a"); check(h.said() == ["⇧a"], ""); h.tap("caps"); check(!h.keys.capitals && h.told() == [], "with capitals on a tap ends them, and switches nothing")
    h.down("caps"); h.slide(); check(h.told() == [], "slid off, no switch")
    // A layout of the Mac's own: which keys Caps Lock makes capitals of (German ö, where a US keyboard has ;).
    h.rules.capsLockSwitches = false
    h.rules.legends = B.Legends(mac: KeyLegends.read { usage, shift in usage == 0x33 ? (shift ? "Ö" : "ö") : usage == 0x14 ? "1" : (shift ? KeyLegends.us[usage]?.shifted : KeyLegends.us[usage]?.bare) })
    h.tap("caps")
    h.down(";"); h.up(); check(h.mac.events == ["+⇧;", "-⇧;"], "the Mac's letters, by its own layout: \(h.mac.events)"); h.mac = Mac()
    h.tap("q"); check(h.said() == ["q"], "and none where it has a figure")
}

// MARK: The Keyboard key

do {
    var h = hands()
    h.down("keyboard"); check(h.steps == [] && h.keys.next(h.rules) == h.t + 0.5, "it waits"); h.wait(0.1); h.up()
    check(h.steps == [.putAway] && h.told() == [], "a tap puts the keyboard away")
    h.steps = []; h.down("keyboard"); h.wait(0.5); check(h.steps == [.systemKeyboard] && h.ticks.last == .hold, "a hold brings iOS's")
    h.wait(2); h.up(); check(h.steps == [.systemKeyboard], "once, and nothing at its lift")
    h.steps = []; h.down("keyboard"); h.slide(); check(h.steps == [], "slid off, neither")
    h.down("keyboard"); h.t += 0.9; h.up(); check(h.steps == [.putAway], "a hold whose time was never told is a tap")
}

// MARK: The trackpad, and the keyboard going away

do {
    var h = hands()
    h.down("cmd", by: 1); h.mac.take(h.keys.padUsed()); check(h.told() == ["+cmd"], "a click with ⌘ held: its own key goes down")
    h.mac.take(h.keys.padUsed()); check(h.told() == [], "once"); h.up(by: 1); check(h.told() == ["-cmd"] && h.keys.latched == [], "and it was no tap")
    h.down("fn", by: 1); h.mac.take(h.keys.padUsed()); h.up(by: 1); check(h.keys.function == .off, "nor was fn's")
    h.tap("shift"); h.mac.take(h.keys.padUsed()); check(h.told() == [] && h.keys.latched == .shift, "what is latched is the trackpad's own to press and to spend")
    h.tap("shift")
    h.down("shift", by: 1); h.down("opt", by: 2); h.down("k", by: 3); h.down("j", by: 4); h.tap("fn")
    check(h.keys.function == .latched, "fn latched last"); _ = h.told()
    h.mac.take(h.keys.releaseAll()); check(h.told() == ["-⌥⇧j", "-⌥⇧k", "-opt", "-shift"] && h.mac.down.isEmpty, "the keyboard goes away: everything comes up, the last first")
    check(h.keys.pressed.isEmpty && h.keys.function == .off && h.keys.latched == [] && h.keys.next(h.rules) == nil, "and nothing waits")
    h.up(by: 1); h.up(by: 3); check(h.told() == [] && h.keys.latched == [], "the fingers' lifts after it are no taps")
    // A key whose work went another way (Swipe to Type): the cap and the tick, and nothing on the Mac.
    h.ticks = []
    h.tap("shift"); _ = h.told()
    h.take(h.keys.silent(7, on: key("space"), at: h.t))
    check(h.told() == [] && h.ticks.last == .key && h.keys.pressed == [key("space").id] && h.keys.latched == .shift, "a silent key shows its finger, ticks and spends nothing")
    h.wait(2); check(h.told() == [] && h.keys.next(h.rules) == nil, "it holds nothing")
    h.up(by: 7); check(h.told() == [] && h.keys.pressed.isEmpty, "and lifts without a word")
    h.take(h.keys.silent(7, on: key("space"), at: h.t)); h.slide(by: 7); check(h.told() == [] && h.keys.pressed.isEmpty, "nor as it slides off")
}

// MARK: Any fingers at all

/// 6,000 sequences of up to 60 steps by up to five fingers, under every rule: no key is ever pressed twice, let go twice or
/// left down, no event says what is not held, nothing waits for a time gone by, and with no finger down no modifier is held.
var rng = Rng(s: 403)
var steps = 0, sent = 0
for sequence in 0..<6_000 {
    var h = hands { r in
        r.holdToLock = rng.below(2) == 0; r.macTakesSpecialKeys = rng.below(3) > 0
        r.standardFunctionKeys = rng.below(3) == 0; r.capsLockSwitches = rng.below(3) == 0
    }
    var fingers: Set<Int> = []
    let favourites = B.keys.filter { if case .key = $0.code { return rng.below(4) == 0 } else { return true } }
    for _ in 0..<(5 + rng.below(55)) {
        steps += 1
        let finger = rng.below(5)
        switch rng.below(10) {
        case 0...4 where !fingers.contains(finger):
            h.take(h.keys.down(finger, on: favourites[rng.below(favourites.count)], at: h.t, h.rules)); fingers.insert(finger)
        case 0...6:
            guard let finger = fingers.sorted().dropFirst(rng.below(max(1, fingers.count))).first else { continue }
            if rng.below(6) == 0 { h.slide(by: finger) } else { h.up(by: finger) }
            fingers.remove(finger)
        case 7:
            h.wait(rng.unit() * 1.4)
            if let due = h.keys.next(h.rules) { check(due > h.t, "sequence \(sequence): a hold still waits for a time gone by") }
        case 8: h.t += rng.unit() * 0.2
        default: h.mac.take(h.keys.padUsed())
        }
        sent += h.mac.events.count; h.mac.events = []; h.mac.pressed = []
        check(h.keys.held.isSubset(of: h.keys.active) && h.keys.locked.isSubset(of: h.keys.latched), "sequence \(sequence): what shows")
        if fingers.isEmpty { check(h.mac.down.isEmpty, "sequence \(sequence): no finger down, but \(h.mac.down.map(named))") }
        if !h.mac.wrong.isEmpty { check(false, "sequence \(sequence): \(h.mac.wrong)"); break }
    }
    h.mac.take(h.keys.releaseAll())
    check(h.mac.down.isEmpty && h.mac.wrong.isEmpty, "sequence \(sequence): gone, and \(h.mac.down.map(named)) down, \(h.mac.wrong)")
}
check(steps > 150_000 && sent > 50_000, "\(steps) steps, \(sent) events")

print("laptop-keys: \(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
