// A hardware keyboard's Shift around a click (README.md says what is checked).
import Foundation

var passes = 0, fails = 0
func eq<T: Equatable>(_ a: T, _ b: T, _ what: @autoclosure () -> String) {
    if a == b { passes += 1 } else { fails += 1; if fails < 40 { print("FAIL \(what()): \(a) (want \(b))") } }
}
let command = KeyModifiers.command.rawValue, shift = KeyModifiers.shift.rawValue, option = KeyModifiers.option.rawValue
let uShift: UInt16 = 0xE1, uRightShift: UInt16 = 0xE5, uCmd: UInt16 = 0xE3, uOpt: UInt16 = 0xE2, uA: UInt16 = 0x04, uLeft: UInt16 = 0x50

/// An iPad with a hardware keyboard, and the Mac behind it. `typing`: who types the characters (KeyTyping).
struct Session {
    var typing: KeyTyping
    var forwarded = ForwardedKeys(), shiftKeys = ShiftClick.Keys(), click = ShiftClick(), mac = KeyStrokes()
    var said: [String] = [], added = 0
    let me = ObjectIdentifier(Marker.self)
    final class Marker {}
    init(_ language: String, macRepeats: Bool = true) {
        typing = KeyTyping.of(inputMode: language, keyboards: [], composing: false, latched: false, macRepeats: macRepeats)
    }

    /// StreamClient.sendInput.
    mutating func send(_ event: InputEvent) {
        let keys = shiftKeys
        let s = click.around(event, held: { keys.held })
        added += s.before.count + s.after.count
        s.before.forEach { send($0) }
        switch event {
        case .key(let usage, let down, let modifiers): _ = mac.key(usage: usage, down: down, modifiers: modifiers, from: me)
        case .text(let text): _ = mac.text(from: me); said.append("\"\(text)\" \(KeyStrokes.names(mac.heldFlags))")
        case .pointer(let action, _, _): said.append("\(action) \(KeyStrokes.names(mac.heldFlags))")
        default: break
        }
        s.after.forEach { send($0) }
    }
    /// A key of the hardware keyboard (InputOverlayView.forward): to the Mac, or iPadOS's, which types `text`.
    mutating func key(_ usage: UInt16, _ down: Bool, _ modifiers: UInt64 = 0, types text: String? = nil) {
        shiftKeys.heard(usage, down: down)
        switch down ? forwarded.pressed(usage, modifiers: modifiers, at: 1, typing: typing) : forwarded.released(usage) {
        case .send(let event): send(event)
        case .text: if down, let text { send(.text(text)) }
        case .swallow: break
        }
    }
    mutating func press(_ events: [InputEvent]) { for event in events { send(event) } }
    mutating func pointers(_ actions: PointerAction...) { actions.forEach { send(.pointer($0, x: 0.5, y: 0.5)) } }
}
func after(_ language: String, macRepeats: Bool = true, _ act: (inout Session) -> Void) -> Session {
    var s = Session(language, macRepeats: macRepeats); act(&s); return s
}

// Shift held and a click, on each kind of keyboard (bug-ios-input-4). An English one has Shift down on the Mac itself.
for (language, own) in [("en-US", true), ("fr-FR", true), ("ru-RU", false), ("el-GR", false), ("ar", false), ("he-IL", false),
                        ("zh-Hans", false), ("zh-Hant", false), ("ja-JP", false), ("ko-KR", false), ("vi", false)] {
    for key in [uShift, uRightShift] {
        let s = after(language) {
            $0.pointers(.move, .leftDown, .leftUp)
            $0.key(key, true, shift); $0.pointers(.move, .leftDown, .leftUp); $0.key(key, false)
            $0.pointers(.leftDown, .leftUp)
        }
        eq(s.said.filter { !$0.hasPrefix("move") }, ["leftDown none", "leftUp none", "leftDown shift", "leftUp shift", "leftDown none", "leftUp none"], "\(language): a shift-click")
        eq(s.added, own ? 0 : 2, "\(language): Shift's key down and up beside the click, only where the Mac was not told")
        eq(s.mac.down.isEmpty, true, "\(language): nothing left down")
    }
}
var s = after("en-US", macRepeats: false) { $0.key(uShift, true, shift); $0.pointers(.leftDown, .leftUp) }
eq(s.said, ["leftDown shift", "leftUp shift"], "a Mac from before key repeat")

// A drag, a right click, both buttons, ⌘ with it.
s = after("ru-RU") { $0.key(uShift, true, shift); $0.pointers(.leftDown, .move); $0.key(uShift, false); $0.pointers(.move, .leftUp, .move) }
eq(s.said, ["leftDown shift", "move shift", "move shift", "leftUp shift", "move none"], "a drag keeps it to its end")
s = after("ru-RU") { $0.key(uShift, true, shift); $0.pointers(.rightDown, .rightUp) }
eq(s.said, ["rightDown shift", "rightUp shift"], "a right click")
s = after("ru-RU") { $0.key(uShift, true, shift); $0.pointers(.leftDown, .rightDown, .leftUp, .rightUp) }
eq(s.said, ["leftDown shift", "rightDown shift", "leftUp shift", "rightUp shift"], "both buttons")
eq(s.added, 2, "…one press of it"); eq(s.mac.down.isEmpty, true, "…and nothing left down")
// Only a click's first button decides: Shift pressed while one is down adds nothing at the second.
s = after("ru-RU") { $0.pointers(.leftDown); $0.key(uShift, true, shift); $0.pointers(.rightDown, .rightUp, .leftUp); $0.key(uShift, false) }
eq(s.said, ["leftDown none", "rightDown none", "rightUp none", "leftUp none"], "Shift pressed in a drag: its second button presses nothing"); eq(s.added, 0, "…and nothing is added")
// What it pressed for one click is forgotten with that click: the key row's Shift, down on the Mac by itself later, is let go by no click.
s = after("ru-RU") {
    $0.key(uShift, true, shift); $0.pointers(.leftDown, .leftUp); $0.key(uShift, false); $0.said = []
    $0.press(KeyChord.modifiersDown(.shift)); $0.pointers(.leftDown, .leftUp, .leftDown, .leftUp); $0.press(KeyChord.modifiersUp(.shift))
}
eq(s.said, ["leftDown shift", "leftUp shift", "leftDown shift", "leftUp shift"], "after a click it pressed Shift for: the key row's own Shift stays down through the next clicks")
eq(s.mac.down.isEmpty, true, "…until the row lets go of it")
// Only the modifiers' own keys are kept as down.
s = after("ru-RU") { $0.press([.key(hidUsage: uLeft, down: true, modifiers: 0)]) }
eq(s.click.down, [], "an arrow's key is nobody's modifier")
s = after("ru-RU") {
    $0.key(uShift, true, shift); $0.key(uCmd, true, command | shift); $0.pointers(.leftDown, .leftUp); $0.said.append(KeyStrokes.names($0.mac.heldFlags))
    $0.key(uShift, false, command); $0.pointers(.leftDown, .leftUp); $0.key(uCmd, false)
}
eq(s.said, ["leftDown shift + command", "leftUp shift + command", "command", "leftDown command", "leftUp command"], "⌘ held with it stays held")
eq(s.mac.down.isEmpty, true, "…until it comes up")
s = after("ru-RU") {
    $0.key(uCmd, true, command); $0.key(uShift, true, command | shift); $0.pointers(.leftDown, .leftUp); $0.said.append(KeyStrokes.names($0.mac.heldFlags))
    $0.key(uShift, false, command); $0.key(uCmd, false)
}
eq(s.said, ["leftDown shift + command", "leftUp shift + command", "shift + command"], "Shift pressed with ⌘ down goes as a key: nothing is added"); eq(s.added, 0, "…pressed once")
// The key row's ⌘ pressed around the same click, its key said before Shift's.
s = after("ru-RU") { $0.key(uShift, true, shift); $0.press(KeyChord.modifiersDown(.command)); $0.pointers(.leftDown, .leftUp); $0.press(KeyChord.modifiersUp(.command)) }
eq(s.said, ["leftDown shift + command", "leftUp shift + command"], "with the key row's cmd"); eq(s.mac.down.isEmpty, true, "…nothing left down")
// The key row's shift: not twice.
s = after("ru-RU") { $0.key(uShift, true, shift); $0.press(KeyChord.modifiersDown(.shift)); $0.pointers(.leftDown, .leftUp); $0.press(KeyChord.modifiersUp(.shift)) }
eq(s.said, ["leftDown shift", "leftUp shift"], "with the key row's shift"); eq(s.added, 0, "…pressed once")

// Typing: capitals stay text with nothing down, a click between them has Shift, text typed in a drag lets go of it, and Shift+Return is as ever.
s = after("ru-RU") {
    $0.key(uShift, true, shift); $0.key(uA, true, shift, types: "Ф"); $0.key(uA, false); $0.pointers(.leftDown, .leftUp)
    $0.key(uA, true, shift, types: "Ф"); $0.key(uA, false); $0.key(uShift, false); $0.pointers(.leftDown, .leftUp)
}
eq(s.said, ["\"Ф\" none", "leftDown shift", "leftUp shift", "\"Ф\" none", "leftDown none", "leftUp none"], "capitals and a click")
s = after("ru-RU") { $0.key(uShift, true, shift); $0.pointers(.leftDown); $0.key(uA, true, shift, types: "Ф"); $0.pointers(.leftUp) }
eq(s.said, ["leftDown shift", "\"Ф\" none", "leftUp none"], "typed during a drag"); eq(s.added, 1, "…its key is up already")
s = after("ru-RU") { $0.key(uShift, true, shift); $0.key(uLeft, true, shift); $0.key(uLeft, false); $0.pointers(.leftDown, .leftUp) }
eq(s.said, ["leftDown shift", "leftUp shift"], "after ⇧←")
// The keyboard is another field's now: its release never comes.
s = after("ru-RU") { $0.key(uShift, true, shift); $0.shiftKeys.letGo(); $0.pointers(.leftDown, .leftUp) }
eq(s.said, ["leftDown none", "leftUp none"], "let go with the keyboard")
s = after("ru-RU") { $0.key(uShift, true, shift); $0.key(uRightShift, true, shift); $0.key(uShift, false, shift); $0.pointers(.leftDown, .leftUp) }
eq(s.said, ["leftDown shift", "leftUp shift"], "both Shift keys, one let go")

// Random sessions: what the device takes to be down on the Mac is what KeyStrokes has, a press has Shift whenever it is held, and
// with everything let go nothing is down.
var seed: UInt64 = 20261230
func below(_ n: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int((seed >> 33) % UInt64(n)) }
var clicks = 0
for run in 0..<20_000 {
    var s = Session(run % 3 == 0 ? "en-US" : "ru-RU"), held: Set<UInt16> = [], buttons: Set<PointerAction> = []
    func flags() -> UInt64 { held.reduce(0) { $0 | (KeyModifiers.flag(forKey: $1)?.rawValue ?? 0) } }
    for _ in 0..<30 {
        switch below(6) {
        case 0, 1:
            let key = [uShift, uRightShift, uCmd, uOpt][below(4)]
            if held.contains(key) { held.remove(key); s.key(key, false) } else { held.insert(key); s.key(key, true, flags()) }
        case 2: let key = [uA, uLeft][below(2)]; s.key(key, true, flags(), types: "ф"); s.key(key, false)
        case 3: s.send(.combination(character: "c", modifiers: command)); _ = s.mac.text(from: s.me)      // the Mac's strokes end with nothing held
        case 4: s.pointers(.move)
        default:
            let down = below(2) == 0 ? PointerAction.leftDown : .rightDown
            if buttons.contains(down) { buttons.remove(down); s.pointers(down == .leftDown ? .leftUp : .rightUp) }
            else {
                s.pointers(down)
                if buttons.isEmpty, s.shiftKeys.held { clicks += 1; eq(s.said.last!.contains("shift"), true, "run \(run): a press with Shift held") }
                buttons.insert(down)
            }
        }
        eq(s.click.down, Set(s.mac.down.keys.filter { KeyModifiers.flag(forKey: $0) != nil }), "run \(run): what is down on the Mac")
    }
    for down in buttons { s.pointers(down == .leftDown ? .leftUp : .rightUp) }
    for key in held { s.key(key, false) }
    eq(s.mac.down.isEmpty, true, "run \(run): nothing left down")
}
eq(clicks > 10_000, true, "the sessions click with Shift held, \(clicks) times")

// Where the app hangs on it.
func source(_ path: String) -> String { try! String(contentsOfFile: path, encoding: .utf8) }
let client = source("iOSClient/StreamClient.swift"), view = source("iOSClient/InputOverlay.swift")
let sending = client.components(separatedBy: "private func sendInput(_ event: InputEvent, byPerson: Bool) {").last!
let order = ["onCaretMayMove?()", "shiftClick.around(event, held: shiftHeld)", "shift.before.forEach { sendInput($0, byPerson: byPerson) }",
             "defer { shift.after.forEach { sendInput($0, byPerson: byPerson) } }", "queue.async"].map { sending.range(of: $0)?.lowerBound }
eq(order.contains(nil), false, "sendInput asks for it")
eq(order.compactMap { $0 }, order.compactMap { $0 }.sorted(), "…after what was typed has gone, before the event does")
eq(client.contains("        hostCombinations = nil\n        shiftClick = ShiftClick()\n"), true, "a new session has nothing down")
eq(view.contains("shiftKeys.heard(usage, down: down)") && view.contains("{ shiftKeys.heard(UInt16(key.keyCode.rawValue), down: true) }"), true, "every key is heard, an input method's too")
eq(view.contains("forwarded.releaseAll() { send(up) }\n        shiftKeys.letGo()\n"), true, "let go with the keyboard's other keys")
eq(source("iOSClient/StreamScreen.swift").contains("client.shiftHeld = { [weak proxy] in proxy?.view?.shiftHeld ?? false }"), true, "the client asks the input view")

print("shift-click: \(passes) passed, \(fails) failed")
exit(fails == 0 ? 0 : 1)
