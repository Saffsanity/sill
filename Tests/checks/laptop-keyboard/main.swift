import CoreGraphics
import Foundation

// LaptopKeyboard (iOSClient/LaptopKeyboard.swift, issue #403): when Sill's own keyboard stands over the trackpad in the iPhone
// Duo's laptop pose, its board against the approved mockup's numbers, which key a finger is for, what stands on every cap, and
// the words. And KeyLegends (StreamProtocol): what a Mac with another layout than a US one says its keys type. Compiled by
// ../module.py.

var failures = 0, checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; if failures <= 60 { print("FAIL (line \(line)): \(what())") } }
}
func near(_ a: CGFloat, _ b: CGFloat, _ e: CGFloat = 0.02) -> Bool { abs(a - b) <= e }
typealias K = LaptopKeyboard

struct Rng {
    var s: UInt64
    mutating func next() -> UInt64 {
        s &+= 0x9E37_79B9_7F4A_7C15
        var z = s
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9; z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func unit() -> CGFloat { CGFloat(next() >> 11) / CGFloat(1 << 53) }
}

// MARK: When it shows

check(K.switchKey == "Sill.laptopKeyboard" && !K.defaultOn, "Laptop Keyboard: this device's own, off unless turned on")
for bits in 0..<256 {
    let on = bits & 1 != 0, folded = bits & 2 != 0, hidden = bits & 4 != 0, system = bits & 8 != 0
    let hardware = bits & 16 != 0, controller = bits & 32 != 0, tour = bits & 64 != 0, away = bits & 128 != 0
    let s = K.Situation(switchOn: on, folded: folded, controlsHidden: hidden, systemKeyboard: system, hardwareKeyboard: hardware,
                        controller: controller, tour: tour, away: away)
    let has = on && folded && !hidden && !system && !hardware && !controller && !tour
    check(s.shows == (has && !away), "\(s): shows \(s.shows)")
    check(s.bringsBack == (has && away), "\(s): the Keyboard cap brings it back \(s.bringsBack)")
    let place = on && folded && !hardware && !controller
    check(s.takesPlace == place && s.clears == (place && !hidden), "\(s): the place is its own \(s.takesPlace), iOS's goes \(s.clears)")
}

// MARK: iOS's keyboard keeps away (Noah, 2026-12-27: "it brings the system keyboard over the laptop keyboard")

/// The stream screen around the three rules: InputOverlayProxy with the standing hold, TextFieldKeyboardLink and
/// LaptopKeyboardPlace, each step done and told back at once.
struct Stage {
    var policy = HardwareKeyboardPolicy(attached: false, standing: true)
    var rule = TextFieldKeyboard()
    var laptop = K.Situation(switchOn: true)
    /// Keyboard for Text Fields, as it is stored: nothing here changes it.
    let fieldSwitch: Bool
    /// The link says that Sill's own keyboard is in the place (false: as it was until 2026-12-27).
    let told: Bool
    var fullScreen = false, open = false, now = 0.0
    var cause = TextFieldKeyboard.Cause.person
    private var took = false, cleared = false

    init(fieldSwitch: Bool = true, told: Bool = true) {
        self.fieldSwitch = fieldSwitch; self.told = told
        change(.person) { $0.joined() }
    }
    var iOSKeyboard: Bool { policy.isOwn }
    var sills: Bool { var s = laptop; s.controlsHidden = fullScreen; s.systemKeyboard = iOSKeyboard; return s.shows }
    var field: TextFieldKeyboard.Situation {
        .init(switchOn: fieldSwitch, hardwareKeyboard: policy.attached, open: open, fullScreen: fullScreen, ownKeyboard: took)
    }
    mutating func change(_ by: TextFieldKeyboard.Cause, _ step: (inout HardwareKeyboardPolicy) -> [HardwareKeyboardPolicy.Action]) {
        let outer = cause
        cause = by
        for action in step(&policy) {
            switch action {
            case .take(let automatic): change(by) { $0.became(automatic: automatic) }
            case .letGo: change(by) { $0.resigned(); return [] }
            case .makeOwn, .makeAutomatic, .makeOwnWhenPlaced: break
            }
        }
        rule.keyboard(up: policy.isOwn, by: by)
        cause = outer
    }
    /// The screen is drawn again: LaptopKeyboardPlace's two words.
    mutating func drawn() {
        guard told else { return }
        laptop.controlsHidden = fullScreen; laptop.hardwareKeyboard = policy.attached
        took = laptop.takesPlace
        if laptop.clears, !cleared { change(.rule) { $0.madeWay() } }
        cleared = laptop.clears
    }
    mutating func act(_ step: TextFieldKeyboard.Step?) {
        guard let step else { return }
        change(.rule) { step == .raise ? $0.shown(true) : $0.isOwn ? $0.toggled() : [] }
    }
    mutating func fold(_ folded: Bool) { laptop.folded = folded; drawn() }
    mutating func turnSwitch(_ on: Bool) { laptop.switchOn = on; drawn() }
    mutating func controller(_ on: Bool) { laptop.controller = on; drawn() }
    mutating func hardware(_ on: Bool) { change(.person) { $0.keyboard(attached: on) }; drawn() }
    mutating func tapField() { now += 0.2; rule.click(); act(rule.heard(inField: true, tap: true, at: now, field)) }
    mutating func leaveField() { now += 0.2; act(rule.heard(inField: false, tap: false, at: now, field)); now += 1; act(rule.due(at: now, field)) }
    mutating func spotlight() { act(rule.spotlight(field)) }
    /// The key row's Keyboard cap where iOS's keyboard is its, and Laptop Keyboard's key held.
    mutating func hand() { change(.person) { $0.toggled() } }
    mutating func putBack() { if rule.comesBack, !took { change(.aside) { $0.shown(true) } } }
    /// Settings, or the tour, opened and closed, `meanwhile` in between.
    mutating func settings(_ meanwhile: (inout Stage) -> Void = { _ in }) {
        let was = iOSKeyboard
        change(.aside) { $0.shown(false) }; open = true; change(.person) { $0.takers([.settings]) }
        meanwhile(&self)
        open = false; change(.person) { $0.takers([]) }
        if was { putBack() }
    }
    mutating func hidden(_ meanwhile: (inout Stage) -> Void = { _ in }) {
        let was = iOSKeyboard
        change(.aside) { $0.isOwn ? $0.toggled() : [] }; fullScreen = true; drawn()
        meanwhile(&self)
        fullScreen = false
        if was { putBack() }
        drawn()
    }
    /// Something of iOS's took the keyboard and gave it back (an alert, another app, the way back from Picture in Picture).
    mutating func alert(_ meanwhile: (inout Stage) -> Void = { _ in }) {
        change(.person) { $0.resigned(); return [] }
        meanwhile(&self)
        change(.person) { $0.became(automatic: nil) }
    }
}

do {
    var before = Stage(told: false)
    before.fold(true)
    check(before.sills, "folded, before the mend: Laptop Keyboard shows")
    before.tapField()
    check(before.iOSKeyboard && !before.sills, "the fault as Noah saw it: a tap in a text field, and iOS's keyboard is over it")

    var s = Stage()
    s.fold(true); s.tapField()
    check(s.sills && !s.iOSKeyboard, "mended: a tap in a text field leaves Laptop Keyboard where it is")
    s.spotlight()
    check(s.sills && !s.iOSKeyboard, "so does Spotlight opened from here")
    s.laptop.away = true; s.tapField()
    check(!s.iOSKeyboard, "put away until the next fold, still none by itself")
    s.laptop.away = false
    s.hand()
    check(s.iOSKeyboard && !s.sills, "its key held: iOS's comes")
    s.tapField(); s.leaveField()
    check(s.iOSKeyboard, "and stays, the person's own")
    s.alert()
    check(s.iOSKeyboard, "through an alert too")
    s.hand()
    check(!s.iOSKeyboard && s.sills, "put away: Laptop Keyboard is back")
    s.fold(false)
    check(!s.iOSKeyboard && s.field.switchOn, "unfolded: nothing comes by itself, the switch as it is stored")
    s.tapField()
    check(s.iOSKeyboard, "and the next tap in a field brings the keyboard, as set")
    s.leaveField()
    check(!s.iOSKeyboard, "which goes as the cursor leaves")
}
do {
    var s = Stage()
    s.tapField()
    check(s.iOSKeyboard, "open flat, a field's keyboard up")
    s.fold(true)
    check(s.sills && !s.iOSKeyboard, "folded with it up: it goes, Laptop Keyboard shows")
    var own = Stage()
    own.hand(); own.fold(true)
    check(own.sills, "the person's own from before the fold too")
    var off = Stage()
    off.turnSwitch(false); off.fold(true); off.tapField()
    check(off.iOSKeyboard, "Laptop Keyboard off: the laptop pose as ever")
    off.turnSwitch(true)
    check(off.sills, "turned on in the pose: iOS's goes")
    off.turnSwitch(false); off.tapField()
    check(off.iOSKeyboard, "turned off in the pose: the by-itself switch acts again")
    var never = Stage(fieldSwitch: false)
    never.fold(true); never.tapField(); never.fold(false); never.tapField()
    check(!never.iOSKeyboard && !never.field.switchOn, "a by-itself switch that is off stays off")
}
do {
    var s = Stage()
    s.tapField(); s.settings { $0.fold(true) }
    check(s.sills, "folded while Settings was open over iOS's keyboard: it does not come back")
    var h = Stage()
    h.hand(); h.hidden { $0.fold(true) }
    check(h.sills, "nor folded in Full Screen")
    var a = Stage()
    a.hand(); a.alert { $0.fold(true) }
    check(a.sills, "nor given back by iOS after a fold (an alert, Picture in Picture)")
    var f = Stage()
    f.hidden { $0.hand(); $0.fold(true) }
    check(f.sills, "one brought up by hand in Full Screen goes as the controls come back")
    var u = Stage()
    u.hidden { $0.hand(); $0.fold(true); check($0.iOSKeyboard, "but not before: Laptop Keyboard does not show there") }
    var k = Stage()
    k.fold(true); k.hardware(true); k.tapField()
    check(!k.iOSKeyboard && !k.laptop.takesPlace, "a hardware keyboard: neither comes up")
    k.hand(); k.hardware(false)
    check(k.sills, "its bar, asked for, does not turn into iOS's keyboard as it goes")
    var c = Stage()
    c.fold(true); c.controller(true); c.tapField()
    check(c.iOSKeyboard, "the touch controller in the place, where Laptop Keyboard steps aside: the switch acts as set")
    c.controller(false)
    check(c.sills, "and Laptop Keyboard is back as it goes")
}
do {
    // Any order of it all: over Laptop Keyboard's place, iOS's keyboard is up only at the person's asking since it began.
    var g = Rng(s: 597), broken = 0, folds = 0, asked = 0
    for _ in 0..<20_000 {
        var s = Stage(), hands = false
        for _ in 0..<14 {
            let had = s.laptop.clears
            switch g.next() % 11 {
            case 0, 1: s.fold(!s.laptop.folded)
            case 2, 3: s.tapField()
            case 4: s.leaveField()
            case 5: s.spotlight()
            case 6: s.hand(); hands = s.iOSKeyboard
            case 7: let turn = g.next() % 2 == 0; s.settings { if turn { $0.fold(!$0.laptop.folded) } }
            case 8: let turn = g.next() % 2 == 0; s.hidden { if turn { $0.fold(!$0.laptop.folded) } }
            case 9: let turn = g.next() % 2 == 0; s.alert { if turn { $0.fold(!$0.laptop.folded) } }
            default: if g.next() % 2 == 0 { s.turnSwitch(!s.laptop.switchOn) } else { s.controller(!s.laptop.controller) }
            }
            if s.laptop.clears != had { hands = false }
            if s.laptop.clears { folds += 1; if s.iOSKeyboard { asked += 1; if !hands { broken += 1 } } }
        }
    }
    check(broken == 0 && folds > 20_000 && asked > 500, "20,000 random sessions: \(broken) of \(folds) moments with iOS's keyboard over the place unasked (\(asked) asked for)")
}

check(K.Copy.textFields == "When your iPhone is folded like a laptop, Laptop Keyboard takes its place."
      && K.Copy.apps == "With Laptop Keyboard on and your iPhone folded like a laptop, it always waits for that tap.", "what the two other switches say more")
check(K.Copy.textFieldsIPad == "When your iPad is held upright, Laptop Keyboard takes its place."
      && K.Copy.appsIPad == "With Laptop Keyboard on and your iPad held upright, it always waits for that tap.", "and on an iPad")
check(K.Copy.footnoteIPad == "With your iPad held upright, the lower half is a Mac keyboard and a trackpad together. Touch and hold its keyboard key for the iPad’s own: emoji, dictation and other languages."
      && K.Copy.systemKeyboardIPad == "Show the iPad’s keyboard", "its line on an iPad, and the Keyboard key's action")
for words in [K.Copy.footnoteIPad, K.Copy.textFieldsIPad, K.Copy.appsIPad, K.Copy.systemKeyboardIPad] {
    check(!words.contains("iPhone") && !words.contains("fold"), "nothing of a phone or a fold on an iPad: \(words)")
}

// MARK: The board, by the mockup

let rows: [[(String, CGFloat)]] = [
    [("esc", 1), ("1", 1), ("2", 1), ("3", 1), ("4", 1), ("5", 1), ("6", 1), ("7", 1), ("8", 1), ("9", 1), ("0", 1), ("-", 1), ("=", 1), ("delete", 1.5)],
    [("tab", 1.5), ("q", 1), ("w", 1), ("e", 1), ("r", 1), ("t", 1), ("y", 1), ("u", 1), ("i", 1), ("o", 1), ("p", 1), ("[", 1), ("]", 1), ("\\", 1)],
    [("caps", 1.75), ("a", 1), ("s", 1), ("d", 1), ("f", 1), ("g", 1), ("h", 1), ("j", 1), ("k", 1), ("l", 1), (";", 1), ("'", 1), ("return", 1.75)],
    [("shift", 1.25), ("`", 1), ("z", 1), ("x", 1), ("c", 1), ("v", 1), ("b", 1), ("n", 1), ("m", 1), (",", 1), (".", 1), ("/", 1), ("right shift", 2.25)],
    [("fn", 1), ("ctrl", 1), ("opt", 1), ("cmd", 1.25), ("space", 4), ("right cmd", 1.25), ("left", 1), ("down", 1), ("up", 1), ("right", 1), ("keyboard", 1)],
]
/// The keys by the usages of the USB HID tables, written out here on their own.
let codes: [String: K.Code] = {
    var map: [String: K.Code] = ["esc": .key(0x29), "delete": .key(0x2A), "tab": .key(0x2B), "space": .key(0x2C), "return": .key(0x28), "-": .key(0x2D), "=": .key(0x2E),
                                 "[": .key(0x2F), "]": .key(0x30), "\\": .key(0x31), ";": .key(0x33), "'": .key(0x34), "`": .key(0x35), ",": .key(0x36), ".": .key(0x37),
                                 "/": .key(0x38), "right": .key(0x4F), "left": .key(0x50), "down": .key(0x51), "up": .key(0x52), "0": .key(0x27), "caps": .capsLock,
                                 "shift": .modifier(0xE1), "right shift": .modifier(0xE5), "ctrl": .modifier(0xE0), "opt": .modifier(0xE2), "cmd": .modifier(0xE3),
                                 "right cmd": .modifier(0xE7), "fn": .fn, "keyboard": .keyboard]
    for (i, c) in "abcdefghijklmnopqrstuvwxyz".enumerated() { map[String(c)] = .key(0x04 + UInt16(i)) }
    for i in 1...9 { map[String(i)] = .key(0x1D + UInt16(i)) }
    return map
}()
let flat = rows.enumerated().flatMap { row in row.element.map { (row: row.offset, name: $0.0, units: $0.1) } }
check(K.keys.count == flat.count && K.keys.count == 65, "\(K.keys.count) keys")
for (key, want) in zip(K.keys, flat) {
    check(key.row == want.row && key.units == want.units && key.code == codes[want.name], "\(want.name): \(key)")
}
check(K.keys.enumerated().allSatisfy { $0.offset == $0.element.id }, "numbered row by row")
check(Set(K.keys.map(\.code)).count == K.keys.count, "no key twice")
for row in 0..<K.rows { check(near(K.keys.filter { $0.row == row }.map(\.units).reduce(0, +), K.units), "row \(row) is 14.5 wide") }
func key(_ name: String) -> K.Key { K.keys.first { $0.code == codes[name] }! }

check(K.top == 7 && K.keyHeight == 40 && K.gap == 5 && K.rowGap == 6 && K.radius == 9 && K.height == 224, "40 pt keys, 5 and 6 pt apart, 224 pt in all")
do {
    // The half folded inner display: 669 wide, 14 pt at each side.
    let board = K.Board(width: 641), unit = 646 / 14.5
    check(near(unit, 44.55, 0.01), "\(unit)")
    check(near(board.frames[key("q").id].width, 39.55) && board.frames[key("q").id].height == 40, "a letter 40 pt square: \(board.frames[key("q").id])")
    check(near(board.frames[key("space").id].width, 4 * unit - 5) && near(board.frames[key("space").id].minX, 4.25 * unit), "space: \(board.frames[key("space").id])")
    check(near(board.frames[key("return").id].width, 1.75 * unit - 5), "return: \(board.frames[key("return").id])")
    check(near(board.frames[key("a").id].minX, 1.75 * unit) && board.frames[key("a").id].minY == 92, "a: \(board.frames[key("a").id])")
    check(near(board.frames[key("z").id].minX, 2.25 * unit) && board.frames[key("z").id].minY == 138, "z: \(board.frames[key("z").id])")
}
for width in stride(from: CGFloat(320), through: 1400, by: 27) {
    let board = K.Board(width: width)
    for row in 0..<K.rows {
        let caps = K.keys.filter { $0.row == row }.map { board.frames[$0.id] }
        check(near(caps[0].minX, 0) && near(caps[caps.count - 1].maxX, width), "row \(row) from side to side at \(width)")
        check(zip(caps, caps.dropFirst()).allSatisfy { near($1.minX - $0.maxX, 5) }, "5 pt apart at \(width)")
        check(caps.allSatisfy { $0.minY == CGFloat(row) * 46 && $0.height == 40 && $0.width > 0 }, "row \(row)'s height at \(width)")
    }
}
check(K.Board(width: 0).frames.allSatisfy { $0.width >= 0 }, "no width, nothing negative")

// MARK: Larger keys on a larger screen (an iPad held upright: LaptopScreen)

// Each iPad's lower half less the crease's room and the margins, as PortraitStreamScreen has it: the board's width, the room under
// its top for it and the trackpad; then the key's height, by hand, and the trackpad that leaves.
for (name, width, room, key, pad) in [("the Duo", 641, 416, 40, 192), ("iPad mini", 716, 475, 45, 226), ("iPad 11-inch, 820 wide", 792, 499, 50, 225),
                                      ("iPad 11-inch, 834 wide", 806, 514, 51, 235), ("iPad 13-inch, 1024 wide", 996, 592, 56, 288),
                                      ("iPad 13-inch, 1032 wide", 1004, 597, 56, 293)] as [(String, CGFloat, CGFloat, CGFloat, CGFloat)] {
    let got = K.keyHeight(width: width, room: room)
    check(got == key, "\(name): keys \(got) tall, want \(key)")
    check(room - K.height(keys: got) == pad, "\(name): the trackpad \(room - K.height(keys: got)), want \(pad)")
}
check(K.largestKey == 56 && K.leastPad == 192, "the largest key, the Duo's trackpad")
check(K.height == K.height(keys: K.keyHeight), "the Duo's board")
for width in stride(from: CGFloat(641), through: 1600, by: 13) {
    for room in stride(from: CGFloat(340), through: 900, by: 7) {
        let key = K.keyHeight(width: width, room: room), at = "\(width) wide, \(room) under it"
        check(key >= 40 && key <= 56 && key == key.rounded(), "\(at): \(key)")
        check(key == 40 || K.height(keys: key) + 192 <= room, "\(at): larger keys leave the trackpad the Duo's height")
        check(key == 40 || key <= (width + 5) / 14.5 - 5 + 0.5, "\(at): no taller than wide")
        // One point more would break one of the three.
        let more = key + 1
        check(more > 56 || K.height(keys: more) + 192 > room || more > (width + 5) / 14.5 - 5 + 0.5, "\(at): as tall as it may be")
    }
}
for (width, tall) in [(CGFloat(716), CGFloat(45)), (1004, 56)] {
    let board = K.Board(width: width, keyHeight: tall)
    check(board.height == 5 * tall + 24 && board.frames[key("fn").id].maxY == board.height, "the board \(board.height) tall")
    for key in K.keys {
        let f = board.frames[key.id]
        check(f.height == tall && f.minY == CGFloat(key.row) * (tall + 6), "\(key): \(f)")
        for dy in [-2.9, 0.5, tall / 2, tall - 0.5, tall + 2.9] {
            check(board.key(at: CGPoint(x: f.midX, y: f.minY + dy)) == key, "\(key) \(dy) down its cap, \(tall) tall")
        }
    }
}

// MARK: Which key a finger is for

var rng = Rng(s: 403)
for width in [CGFloat(641), 420, 1000] {
    let board = K.Board(width: width)
    for key in K.keys {
        let f = board.frames[key.id]
        for (dx, dy) in [(0.5, 0.5), (0.02, 0.02), (0.98, 0.98), (0.02, 0.98), (0.98, 0.02)] as [(CGFloat, CGFloat)] {
            check(board.key(at: CGPoint(x: f.minX + dx * f.width, y: f.minY + dy * f.height)) == key, "\(key) at \(dx), \(dy) of its cap")
        }
    }
    for _ in 0..<4_000 {
        let p = CGPoint(x: -30 + rng.unit() * (width + 60), y: -20 + rng.unit() * (K.height + 40))
        // The row whose caps are nearest, then its nearest cap.
        func down(_ key: K.Key) -> CGFloat { let f = board.frames[key.id]; return max(f.minY - p.y, p.y - f.maxY, 0) }
        func across(_ key: K.Key) -> CGFloat { let f = board.frames[key.id]; return max(f.minX - p.x, p.x - f.maxX, 0) }
        let row = K.keys.min { a, b in down(a) < down(b) }!.row
        let want = K.keys.filter { $0.row == row }.min { a, b in across(a) < across(b) }!
        let got = board.key(at: p)
        // Half way between two, either.
        check(got == want || (abs(across(got) - across(want)) < 0.01 && abs(down(got) - down(want)) < 0.01), "at \(p): \(got), want \(want)")
    }
    let g = board.frames[key("g").id]
    check(board.holds(key("g"), at: CGPoint(x: g.maxX + 13, y: g.minY - 13)) && !board.holds(key("g"), at: CGPoint(x: g.maxX + 15, y: g.midY))
          && !board.holds(key("g"), at: CGPoint(x: g.midX, y: g.maxY + 15)), "a finger may slide 14 pt off its cap")
}

// MARK: fn, and the modifiers

for (i, name) in ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-", "="].enumerated() {
    guard case .key(let usage)? = codes[name] else { continue }
    check(K.function(usage) == FunctionKey(rawValue: i + 1), "fn and \(name) is F\(i + 1)")
}
let changed: [String: UInt16] = ["left": 0x4A, "right": 0x4D, "up": 0x4B, "down": 0x4E, "delete": 0x4C]   // home, end, page up, page down, forward delete
for key in K.keys {
    let name = flat[key.id].name
    guard case .key(let usage) = key.code else { check(K.fnChanges(key), "\(name) stays lit while fn is on"); continue }
    check(K.fnUsage(usage) == changed[name], "fn and \(name)")
    check((K.function(usage) != nil) == ("1234567890-=".contains(name) && name.count == 1), "\(name) an F key or not")
    check(K.fnChanges(key) == (K.function(usage) != nil || changed[name] != nil), "\(name) dimmed by fn or not")
}
check(K.flag(0xE0) == .control && K.flag(0xE1) == .shift && K.flag(0xE5) == .shift && K.flag(0xE2) == .option && K.flag(0xE3) == .command && K.flag(0xE7) == .command, "the modifiers' flags")

// MARK: What stands on the caps

let shifted: [String: String] = ["1": "!", "2": "@", "3": "#", "4": "$", "5": "%", "6": "^", "7": "&", "8": "*", "9": "(", "0": ")", "-": "_", "=": "+",
                                 "[": "{", "]": "}", "\\": "|", ";": ":", "'": "\"", "`": "~", ",": "<", ".": ">", "/": "?"]
let plain: [String: K.Face] = ["esc": .name("esc"), "tab": .name("tab"), "caps": .name("caps"), "shift": .name("shift"), "right shift": .name("shift"), "fn": .name("fn"),
                               "ctrl": .name("ctrl"), "opt": .name("opt"), "cmd": .name("cmd"), "right cmd": .name("cmd"), "space": .blank, "return": .symbol("return"),
                               "delete": .symbol("delete.left"), "left": .symbol("chevron.left"), "right": .symbol("chevron.right"), "up": .symbol("chevron.up"),
                               "down": .symbol("chevron.down"), "keyboard": .symbol("keyboard")]
let withFn: [String: K.Face] = ["left": .name("home"), "right": .name("end"), "up": .name("pg up"), "down": .name("pg dn"), "delete": .symbol("delete.right")]
for bits in 0..<8 {
    let look = K.Look(shift: bits & 1 != 0, capitals: bits & 2 != 0, fn: bits & 4 != 0)
    for key in K.keys {
        let name = flat[key.id].name, face = K.face(key, look)
        let want: K.Face
        if look.fn, let i = Array("1234567890-=").firstIndex(where: { String($0) == name }) { want = .function(FunctionKey(rawValue: i + 1)!) }
        else if look.fn, let other = withFn[name] { want = other }
        else if let same = plain[name] { want = same }
        else if "1234567890-=".contains(name) { want = .two(upper: shifted[name]!, lower: name, shifted: look.shift) }
        else if let upper = shifted[name] { want = .letter(look.shift ? upper : name) }
        else { want = .letter(look.shift || look.capitals ? name.uppercased() : name) }
        check(face == want, "\(name), \(look): \(face), want \(want)")
        let spoken = K.Copy.label(key, look, tap: .icon)
        check(!spoken.isEmpty, "\(name), \(look): VoiceOver says nothing")
    }
}
for (name, look, words) in [("a", K.Look(), "a"), ("a", K.Look(shift: true), "A"), ("a", K.Look(capitals: true), "A"), ("1", K.Look(), "1"), ("1", K.Look(shift: true), "!"),
                            ("space", K.Look(), "Space"), ("caps", K.Look(), "Caps Lock"), ("fn", K.Look(), "Function"), ("keyboard", K.Look(), "Hide the keyboard"),
                            ("ctrl", K.Look(), "Control"), ("opt", K.Look(), "Option"), ("cmd", K.Look(), "Command"), ("right shift", K.Look(), "Shift"),
                            ("esc", K.Look(), "Escape"), ("tab", K.Look(), "Tab"), ("return", K.Look(), "Return"), ("delete", K.Look(), "Delete"),
                            ("delete", K.Look(fn: true), "Forward delete"), ("left", K.Look(), "Left arrow"), ("left", K.Look(fn: true), "Home"), ("right", K.Look(), "Right arrow"),
                            ("right", K.Look(fn: true), "End"), ("up", K.Look(), "Up arrow"), ("up", K.Look(fn: true), "Page up"), ("down", K.Look(), "Down arrow"),
                            ("down", K.Look(fn: true), "Page down"), ("3", K.Look(fn: true), "Mission Control, F3")] as [(String, K.Look, String)] {
    check(K.Copy.label(key(name), look, tap: .icon) == words, "VoiceOver on \(name): \(K.Copy.label(key(name), look, tap: .icon)), want \(words)")
}
check(K.Copy.label(key("3"), K.Look(fn: true), tap: .key) == "F3, Mission Control", "and with the plain F key first")
check(K.Copy.title == "Laptop Keyboard" && K.Copy.systemKeyboard == "Show the iPhone’s keyboard", "the switch, the Keyboard key's action")
check(K.Copy.footnote == "With your iPhone folded like a laptop, the lower half is a Mac keyboard and a trackpad together. Touch and hold its keyboard key for the iPhone’s own: emoji, dictation and other languages.", "its line")

// MARK: The trackpad under it

check(near(K.padSpan(width: 640, video: CGSize(width: 1920, height: 1080)), 360) && near(K.padSpan(width: 641, video: CGSize(width: 1000, height: 1000)), 641),
      "as far down as across, by the picture's shape")
check(near(K.padSpan(width: 640, video: .zero), 400), "16:10 before a picture")

// MARK: The Mac's own layout (KeyLegends)

check(KeyLegends.order.count == 47 && Set(KeyLegends.order).count == 47 && KeyLegends.us.count == 47, "47 keys type a character")
for usage in KeyLegends.order { check(K.keys.contains { $0.code == .key(usage) }, "0x\(String(usage, radix: 16)) is on the board") }
for (name, upper) in shifted {
    guard case .key(let usage)? = codes[name] else { continue }
    check(KeyLegends.us[usage].map { $0.bare == name && $0.shifted == upper } == true, "a US \(name) and \(upper)")
}
for c in "abcdefghijklmnopqrstuvwxyz" {
    guard case .key(let usage)? = codes[String(c)] else { continue }
    check(KeyLegends.us[usage].map { $0.bare == String(c) && $0.shifted == String(c).uppercased() } == true, "a US \(c)")
}
check(KeyLegends.read { usage, shift in shift ? KeyLegends.us[usage]?.shifted : KeyLegends.us[usage]?.bare } == nil, "a US layout says nothing")
/// Apple's French layout, as far as the check needs it: A and Q, Z and W change places, the figures want shift.
let azerty: [UInt16: (String, String)] = [0x14: ("a", "A"), 0x04: ("q", "Q"), 0x1A: ("z", "Z"), 0x1D: ("w", "W"), 0x33: ("m", "M"), 0x10: (",", "?"),
                                          0x1E: ("&", "1"), 0x1F: ("é", "2"), 0x20: ("\"", "3"), 0x21: ("'", "4"), 0x22: ("(", "5"), 0x23: ("§", "6"), 0x24: ("è", "7"),
                                          0x25: ("!", "8"), 0x26: ("ç", "9"), 0x27: ("à", "0"), 0x2F: ("^", "¨"), 0x34: ("ù", "%")]
func french(_ usage: UInt16, _ shift: Bool) -> String? {
    let pair = azerty[usage] ?? KeyLegends.us[usage].map { ($0.bare, $0.shifted) }
    return shift ? pair?.1 : pair?.0
}
let sent = KeyLegends.read(french)
check(sent != nil && sent!.bare.count == 47 && sent!.shifted.count == 47, "another layout says all of its keys")
do {
    let there = Wire.decode(KeyLegends.self, from: Wire.encode(sent!))
    check(there == sent, "and they arrive as they left")
    let look = K.Look(legends: K.Legends(mac: there))
    check(K.face(key("q"), look) == .letter("a") && K.face(key("a"), look) == .letter("q") && K.face(key("z"), look) == .letter("w"), "the caps say what the keys type")
    check(K.face(key("1"), look) == .two(upper: "1", lower: "&", shifted: false), "a figure over its sign")
    var upper = look; upper.capitals = true
    check(K.face(key("q"), upper) == .letter("A") && K.face(key(";"), upper) == .letter("M"), "capitals of its own letters")
    check(K.face(key("m"), upper) == .letter(","), "and of nothing else")
    check(upper.legends.isLetter(0x33) && !upper.legends.isLetter(0x10) && upper.legends.isLetter(0x2D) == false && !upper.legends.isLetter(0x29), "which are letters")
    check(K.Copy.label(key("q"), look, tap: .icon) == "a", "VoiceOver too")
}
// One key different is enough; a few that cannot be read are left blank; most of them and it is no layout.
check(KeyLegends.read { usage, shift in usage == 0x31 && !shift ? "#" : (shift ? KeyLegends.us[usage]?.shifted : KeyLegends.us[usage]?.bare) } != nil, "one key different")
check(KeyLegends.read { usage, shift in usage == 0x31 && shift ? "'" : (shift ? KeyLegends.us[usage]?.shifted : KeyLegends.us[usage]?.bare) } != nil, "or one with shift")
check(KeyLegends.read { usage, shift in usage < 0x04 + 6 ? nil : french(usage, shift) } != nil, "six keys that say nothing")
check(KeyLegends.read { usage, shift in usage < 0x04 + 7 ? nil : french(usage, shift) } == nil, "seven: it could not be read")
check(KeyLegends.read { _, _ in nil } == nil, "nothing at all")
do {
    let gaps = KeyLegends.read { usage, shift in usage == 0x04 ? nil : usage == 0x05 && shift ? nil : french(usage, shift) }!
    check(gaps.pair(0x04) == nil && K.Legends(mac: gaps).pair(0x04)?.bare == "a", "a key that says nothing has the US one's cap")
    check(gaps.pair(0x05).map { $0.bare == "b" && $0.shifted == "b" } == true, "one with no shifted sign shows its own")
}
// What may stand on a cap.
for (text, ok) in [("a", true), ("ß", true), ("ก่", true), ("ij", true), ("abc", false), ("", false), (" ", false), ("\u{1b}", false), ("\u{7f}", false), ("\u{85}", false), ("\u{a0}", false), ("й", true)] as [(String, Bool)] {
    check((KeyLegends.legend(text) != nil) == ok, "\(text.unicodeScalars.map { String($0.value, radix: 16) }) on a cap: \(ok)")
}
check(KeyLegends.legend(nil) == nil, "nothing on a cap")
// A Mac's word taken with care: too few, too long, for a key it does not have.
let short = KeyLegends(bare: ["x"], shifted: [])
check(short.pair(0x04) == nil && short.pair(0x05) == nil && short.pair(0x29) == nil && K.Legends(mac: short).pair(0x04)?.bare == "a", "too short a word changes nothing")
check(KeyLegends(bare: ["a long one"] + Array(repeating: "q", count: 46), shifted: Array(repeating: "Q", count: 47)).pair(0x04) == nil, "nor one too long for a cap")

print("laptop-keyboard: \(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
