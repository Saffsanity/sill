import Foundation

// HardwareKeyMap, OptionAsCommand, CapsLockUse and InputSourceFollow (iOSClient/HardwareKeyMap.swift), issues #549 and
// #482: what this device's hardware keyboard means to the Mac where iPadOS keeps a key for itself. A keyboard with the
// flags UIKit gives its keys goes through the overlay's own path (HardwareKeyMap, then ForwardedKeys) into the Mac's
// KeyStrokes: ⌥ as ⌘, the Hyper key, Caps Lock as the Mac's input source switch, and what each leaves held there. Then
// when the Mac follows the iPad's keyboard, the words, and random sessions.
// Compiled by ../module.py with KeyChords, TextComposition, KeyStrokes and StreamProtocol, -package-name sill.

var failures = 0, checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}

let shift = KeyModifiers.shift.rawValue, control = KeyModifiers.control.rawValue
let option = KeyModifiers.option.rawValue, command = KeyModifiers.command.rawValue, caps = KeyModifiers.capsLock.rawValue
let hyper = shift | control | option | command
let uA: UInt16 = 0x04, uK: UInt16 = 0x0E, uC: UInt16 = 0x06, uSpace: UInt16 = 0x2C, uTab: UInt16 = 0x2B, uEsc: UInt16 = 0x29, uCaps: UInt16 = 0x39, u4: UInt16 = 0x21
let uLCtrl: UInt16 = 0xE0, uLShift: UInt16 = 0xE1, uLOpt: UInt16 = 0xE2, uLCmd: UInt16 = 0xE3, uROpt: UInt16 = 0xE6, uRCmd: UInt16 = 0xE7
let flagOf: [UInt16: UInt64] = [0xE0: control, 0xE1: shift, 0xE2: option, 0xE3: command, 0xE4: control, 0xE5: shift, 0xE6: option, 0xE7: command]
final class Conn {}

/// The device: a keyboard, the overlay's path for its keys (InputOverlayView.forward), and the Mac they reach.
struct Rig {
    var use = CapsLockUse.standard, optionAs = OptionAsCommand.standard
    /// What the Mac's window list says, and the iPad's keyboards (primary languages) with the one selected.
    var mac = HardwareKeyMap.Mac(takesInputSource: true, capsLockSwitches: true)
    var keyboards = ["en-US"], selected = "en-US"
    var map = HardwareKeyMap(), forwarded = ForwardedKeys()
    /// What went to the Mac, and what its KeyStrokes makes of it ("55 down command").
    var sent: [InputEvent] = []
    var keys = KeyStrokes(), posted: [KeyStroke] = []
    let conn = Conn()
    /// What iPadOS's text system was given: usages down.
    var text: [UInt16] = []
    var time = 100.0
    /// The keyboard: keys down, and iPadOS's own Caps Lock.
    var held: [UInt16] = [], capsOn = false

    var typing: KeyTyping {
        KeyTyping.of(inputMode: HardwareKeyMap.macTypesAll(use, mac: mac) ? "en" : selected, keyboards: keyboards, composing: false, latched: false, macRepeats: true)
    }
    func role(_ typing: KeyTyping) -> HardwareKeyMap.Role {
        HardwareKeyMap.role(use, mac: mac, macTypes: typing == .keys,
                            deviceSwitches: KeyboardSwitchWait.maySwitch(usage: HardwareKeyMap.capsLock, modifiers: 0, keyboards: keyboards))
    }
    /// The flags UIKit gives an event now.
    var uikit: UInt64 { held.reduce(capsOn ? caps : 0) { $0 | (flagOf[$1] ?? 0) } }

    mutating func send(_ e: InputEvent) {
        sent.append(e)
        if case .key(let u, let d, let m) = e { posted += keys.key(usage: u, down: d, modifiers: m, from: ObjectIdentifier(conn)) ?? [] }
    }
    mutating func press(_ usage: UInt16, after wait: Double = 0.03) {
        time += wait
        if usage == uCaps { capsOn.toggle() } else { held.append(usage) }
        let now = typing, seen = role(now)
        let change = map.pressed(usage, modifiers: uikit, at: time, option: optionAs, role: { seen })
        apply(change, down: true, typing: now)
    }
    mutating func release(_ usage: UInt16, after wait: Double = 0.03, cancelled: Bool = false) {
        time += wait
        held.removeAll { $0 == usage }
        apply(map.released(usage, at: time, cancelled: cancelled), down: false, typing: typing)
    }
    mutating func apply(_ change: HardwareKeyMap.Change, down: Bool, typing: KeyTyping) {
        if change.switchesMac { send(.inputSource(language: nil)) }
        if let on = change.hyper { for e in forwarded.hyper(HardwareKeyMap.hyper, down: on) { send(e) } }
        guard let key = change.key else { return }
        let outcome = down ? forwarded.pressed(key.usage, modifiers: key.modifiers, at: time, typing: typing, macHasISOKeys: true, macHasLanguageKeys: true)
                           : forwarded.released(key.usage)
        switch outcome {
        case .send(let e): send(e)
        case .text: if down { text.append(key.usage) }
        case .swallow: break
        }
    }
    mutating func tap(_ usage: UInt16) { press(usage); release(usage) }
    mutating func letGo() { for up in forwarded.releaseAll() { send(up) }; map.letGo(); held = [] }
}
func names(_ s: [KeyStroke]) -> [String] { s.map { "\($0.virtualKey) \($0.down ? "down" : "up") \(KeyStrokes.names($0.flags))" } }
func posts(_ rig: Rig, _ want: [String], _ what: String, line: Int = #line) {
    check(names(rig.posted) == want, "\(what): \(names(rig.posted)), expected \(want)", line: line)
}
func nothingHeld(_ rig: Rig, _ what: String, line: Int = #line) {
    check(rig.keys.down.isEmpty && rig.keys.heldFlags == 0 && (rig.posted.last?.flags ?? 0) & hyper == 0, "\(what): nothing held on the Mac after it", line: line)
}

// MARK: ⌥ as ⌘ (issue #549)

// ⌘Space never reaches an app on an iPad. ⌥Space, with either ⌥ standing in, is exactly the Mac's ⌘Space.
do {
    var plain = Rig(); plain.press(uRCmd); plain.tap(uSpace); plain.release(uRCmd)          // were iPadOS to hand it over
    var rig = Rig(); rig.optionAs = .right
    rig.press(uROpt); rig.tap(uSpace); rig.release(uROpt)
    posts(rig, ["54 down command", "49 down command", "49 up command", "54 up none"], "right ⌥Space")
    check(rig.posted == plain.posted, "the same strokes as ⌘Space's: \(names(plain.posted))")
    check(rig.text.isEmpty, "none of it typed on the iPad")
    nothingHeld(rig, "right ⌥Space")
}
// ⌘Tab: ⌘ stays down on the Mac for as long as ⌥ is held, so its app switcher stays open.
do {
    var rig = Rig(); rig.optionAs = .both
    rig.press(uLOpt); rig.tap(uTab); rig.tap(uTab); rig.press(uLShift); rig.tap(uTab); rig.release(uLShift)
    check(rig.keys.heldFlags == command, "⌘ still down between Tabs")
    rig.release(uLOpt)
    posts(rig, ["55 down command", "48 down command", "48 up command", "48 down command", "48 up command", "56 down shift + command",
                "48 down shift + command", "48 up shift + command", "56 up command", "55 up none"], "⌥Tab, Tab, ⇧Tab")
}
// ⇧⌘4, and the other ⌥ still Option.
do {
    var rig = Rig(); rig.optionAs = .right
    rig.press(uROpt); rig.press(uLShift); rig.tap(u4); rig.release(uLShift); rig.release(uROpt)
    check(names(rig.posted)[2] == "21 down shift + command", "⌥⇧4: \(names(rig.posted))")
    rig.posted = []
    rig.press(uLOpt); rig.tap(uK); rig.release(uLOpt)
    posts(rig, ["58 down option", "40 down option", "40 up option", "58 up none"], "left ⌥K with the right one chosen")
    rig.posted = []
    rig.press(uLOpt); rig.press(uROpt); rig.tap(uK); rig.release(uROpt); rig.release(uLOpt)
    check(names(rig.posted)[2] == "40 down option + command", "both held: ⌥⌘K: \(names(rig.posted))")
    nothingHeld(rig, "both ⌥")
}
// Off, ⌥ is ⌥ and ⌘ is ⌘; and ⌘ itself is ⌘ whatever is chosen.
do {
    var rig = Rig(); rig.press(uROpt); rig.tap(uSpace); rig.release(uROpt)
    posts(rig, ["61 down option", "49 down option", "49 up option", "61 up none"], "⌥Space with the choice off")
    var cmd = Rig(); cmd.optionAs = .both; cmd.press(uLCmd); cmd.tap(uC); cmd.release(uLCmd)
    posts(cmd, ["55 down command", "8 down command", "8 up command", "55 up none"], "⌘C with both ⌥ chosen")
}
// The choice changed while ⌥ is held: it comes up as what it went down as.
do {
    var rig = Rig(); rig.optionAs = .left
    rig.press(uLOpt); rig.optionAs = .off; rig.release(uLOpt)
    posts(rig, ["55 down command", "55 up none"], "the choice turned off mid-hold")
}
// ⌥ pressed before the stream had the keyboard: only its flag is known, not which key.
do {
    let map = HardwareKeyMap(), ipad = { HardwareKeyMap.Role.iPadOS }
    check(map.flags(option, option: .both, role: ipad) == command, "both are ⌘, so it is")
    check(map.flags(option, option: .right, role: ipad) == option && map.flags(option, option: .left, role: ipad) == option, "with one of them, ⌥ as it says")
    check(map.flags(option | control, option: .off, role: ipad) == option | control, "off: as it says")
}
// Esc's key command says the modifiers alone.
do {
    var rig = Rig(); rig.optionAs = .right; rig.press(uROpt)
    check(rig.map.flags(option, option: .right, role: { .iPadOS }) == command, "⌥Esc's command with the right ⌥ down: ⌘Esc")
}

// MARK: The Hyper key (issue #549)

do {
    var rig = Rig(); rig.use = .hyper
    rig.press(uCaps); rig.tap(uK); rig.release(uCaps)
    posts(rig, ["59 down control", "56 down control + shift", "58 down control + option + shift", "55 down control + option + shift + command",
                "40 down control + option + shift + command", "40 up control + option + shift + command",
                "55 up control + option + shift", "58 up control + shift", "56 up control", "59 up none"], "Hyper K")
    check(rig.text.isEmpty, "Caps Lock is kept from iPadOS's text system: \(rig.text)")
    nothingHeld(rig, "Hyper K")
    // iPadOS turned its Caps Lock on with that press; what is typed next is not in capitals.
    rig.posted = []; rig.tap(uA)
    posts(rig, ["0 down none", "0 up none"], "A after Hyper, iPadOS's Caps Lock on")
}
// Space and Tab with Hyper go too: iPadOS sees no ⌘.
do {
    var rig = Rig(); rig.use = .hyper; rig.press(uCaps); rig.tap(uSpace); rig.tap(uTab); rig.release(uCaps)
    check(names(rig.posted).filter { $0.hasSuffix("control + option + shift + command") && ($0.hasPrefix("49 down") || $0.hasPrefix("48 down")) }.count == 2, "Hyper Space and Hyper Tab: \(names(rig.posted))")
    check(rig.map.flags(0, option: .off, role: { .hyper }) == 0, "its flags gone with it")
}
// A real ⌘ held under it stays the keyboard's own.
do {
    var rig = Rig(); rig.use = .hyper; rig.press(uLCmd); rig.press(uCaps); rig.release(uCaps)
    check(rig.keys.heldFlags == command, "⌘ was held before Hyper and is after it: \(names(rig.posted))")
    rig.release(uLCmd); nothingHeld(rig, "⌘ held under Hyper")
    var other = Rig(); other.use = .hyper; other.press(uCaps); other.press(uLCmd); other.release(uLCmd); other.tap(uK); other.release(uCaps)
    check(names(other.posted).contains("40 down control + option + shift + command"), "⌘ pressed and let go under Hyper: K still has all four: \(names(other.posted))")
    nothingHeld(other, "⌘ let go under Hyper")
    var again = Rig(); again.use = .hyper; again.tap(uCaps); again.press(uLCmd); again.tap(uCaps)
    check(again.keys.heldFlags == command, "Hyper once, then ⌘ held under it: still held after it: \(names(again.posted))")
    again.release(uLCmd); nothingHeld(again, "⌘ held under the second Hyper")
}
// The stream lets go of the keyboard while Hyper is held (Settings opens): nothing stays down, and its late release is nothing.
do {
    var rig = Rig(); rig.use = .hyper; rig.press(uCaps); rig.press(uK); rig.letGo()
    nothingHeld(rig, "Settings opened under Hyper")
    let n = rig.posted.count
    rig.release(uCaps)
    check(rig.posted.count == n && !rig.map.hyperHeld, "Caps Lock's release after it")
    check(rig.forwarded.hyper(HardwareKeyMap.hyper, down: false).isEmpty, "and Hyper has no key left to let go")
}
// Pressed again without its release (a lost one): not twice down.
do {
    var rig = Rig(); rig.use = .hyper; rig.press(uCaps); rig.press(uCaps)
    check(rig.posted.count == 4, "Hyper goes down once: \(names(rig.posted))")
}

// MARK: Caps Lock as the Mac's input source switch (issue #482)

func switches(_ rig: Rig) -> Int { rig.sent.filter { $0 == .inputSource(language: nil) }.count }
// An iPad with an English keyboard alone, and a Mac whose Caps Lock switches: a short press switches there.
do {
    var rig = Rig()
    rig.press(uCaps); check(switches(rig) == 0, "not before it comes up: it may be a hold")
    rig.release(uCaps, after: 0.1)
    check(switches(rig) == 1 && rig.posted.isEmpty && rig.text.isEmpty, "Caps Lock switches the Mac's input source, and is no key: \(rig.sent)")
    rig.posted = []; rig.tap(uA)
    posts(rig, ["0 down none", "0 up none"], "what is typed next is no capital, though iPadOS's Caps Lock went on")
}
// The first letter typed before Caps Lock is up again comes after the switch.
do {
    var rig = Rig(); rig.press(uCaps); rig.press(uA); rig.release(uCaps); rig.release(uA)
    check(rig.sent.first == .inputSource(language: nil) && switches(rig) == 1, "a quick press: the switch, then A, once: \(rig.sent)")
}
// Held, it turns capitals on, and the next short press turns them off, as on a Mac.
do {
    var rig = Rig()
    rig.press(uCaps); rig.release(uCaps, after: 0.6)
    check(switches(rig) == 0 && rig.map.capitals, "a hold switches nothing")
    rig.tap(uA)
    posts(rig, ["0 down caps lock + shift", "0 up none"], "capitals after a hold")
    rig.press(uCaps); rig.release(uCaps, after: 0.1)
    check(switches(rig) == 0 && !rig.map.capitals, "a short press turns them off, and switches nothing")
    rig.posted = []; rig.tap(uA); posts(rig, ["0 down none", "0 up none"], "and they are off")
    rig.press(uCaps); rig.release(uCaps, after: 0.1); check(switches(rig) == 1, "the next one switches")
    // iPadOS's own Caps Lock turns with every press, so it may be off as a hold turns the capitals on.
    if !rig.capsOn { rig.press(uCaps); rig.release(uCaps, after: 0.1) }
    rig.press(uCaps); rig.release(uCaps, after: 0.6)
    check(!rig.capsOn && rig.map.capitals, "a hold that turned iPadOS's own off")
    rig.posted = []; rig.tap(uA); posts(rig, ["0 down caps lock + shift", "0 up none"], "capitals all the same")
}
// With a modifier it is no switch, nor when the press was taken away (another app came).
do {
    var rig = Rig(); rig.press(uLShift); rig.press(uCaps); rig.release(uCaps); rig.release(uLShift)
    check(switches(rig) == 0, "⇧ and Caps Lock")
    rig.press(uCaps); rig.release(uCaps, cancelled: true); check(switches(rig) == 0, "a press cancelled")
    rig.press(uCaps); rig.letGo(); rig.release(uCaps, after: 0.05); check(switches(rig) == 0, "the keyboard let go under it")
}

// MARK: What Caps Lock is

typealias Role = HardwareKeyMap.Role
func role(_ use: CapsLockUse, takes: Bool = true, switches: Bool = true, macTypes: Bool = true, device: Bool = false) -> Role {
    HardwareKeyMap.role(use, mac: HardwareKeyMap.Mac(takesInputSource: takes, capsLockSwitches: switches), macTypes: macTypes, deviceSwitches: device)
}
check(role(.automatic) == .mac, "one Latin keyboard on the iPad, a Mac whose Caps Lock switches: the Mac's")
check(role(.automatic, device: true) == .iPadOS, "an iPad with a keyboard to switch to: iPadOS's, and the Mac follows")
check(role(.automatic, switches: false) == .iPadOS, "a Mac whose Caps Lock is only Caps Lock: capitals, as before")
check(role(.automatic, macTypes: false) == .iPadOS, "the iPad composes: its own Caps Lock")
check(role(.automatic, takes: false) == .iPadOS && role(.mac, takes: false) == .iPadOS, "an older Mac, or a locked one: as before")
check(role(.mac, device: true) == .mac && role(.mac, macTypes: false) == .mac, "the Mac's chosen: its, whatever the iPad has")
check(role(.mac, switches: false) == .mac, "and whatever the Mac's own Caps Lock does: it was chosen here")
check([true, false].allSatisfy { role(.hyper, takes: $0, switches: $0, macTypes: $0, device: $0) == .hyper }, "Hyper on every Mac")
check([true, false].allSatisfy { role(.device, takes: $0, switches: $0, macTypes: $0, device: $0) == .iPadOS }, "stays on this device: as before on every Mac")
check(CapsLockUse.acting(.hyper, isiOSAppOnMac: true) == .device && CapsLockUse.acting(.hyper, isiOSAppOnMac: false) == .hyper, "on a Mac running the iPad app Caps Lock is that Mac's")
check(HardwareKeyMap.macTypesAll(.mac, mac: .init(takesInputSource: true)) && !HardwareKeyMap.macTypesAll(.mac, mac: .init())
      && !HardwareKeyMap.macTypesAll(.automatic, mac: .init(takesInputSource: true, capsLockSwitches: true)), "the Mac types all of it for that choice alone, and only one that can be switched")
// Caps Lock that is iPadOS's goes on to its text system, down and up, with its capitals, as in 0.7.0.
for use in [CapsLockUse.device, .automatic] {
    var rig = Rig(); rig.use = use; rig.mac.capsLockSwitches = false
    rig.tap(uCaps); rig.tap(uA)
    check(rig.text == [uCaps] && switches(rig) == 0, "\(use): Caps Lock is the text system's: \(rig.text)")
    posts(rig, ["0 down caps lock + shift", "0 up none"], "\(use): capitals")
}
// The Mac only: the iPad's Chinese keyboard is selected and every key still goes to the Mac.
do {
    var rig = Rig(); rig.use = .mac; rig.keyboards = ["en-US", "zh-Hans"]; rig.selected = "zh-Hans"
    rig.tap(uCaps); rig.tap(uA)
    check(rig.text.isEmpty && switches(rig) == 1, "nothing for the iPad's keyboards: \(rig.text)")
    posts(rig, ["0 down none", "0 up none"], "and A is the Mac's to compose")
    rig.mac = .init(); rig.posted = []; rig.tap(uA)
    check(rig.text == [uA] && rig.posted.isEmpty, "with a Mac that cannot be switched the iPad composes, as before")
}
// A Mac whose own Caps Lock does not switch, with that choice: it switches all the same, and a hold makes capitals.
do {
    var rig = Rig(); rig.use = .mac; rig.mac.capsLockSwitches = false
    rig.tap(uCaps); rig.tap(uA)
    check(rig.text.isEmpty && switches(rig) == 1, "the Mac's to switch: \(rig.sent)")
    posts(rig, ["0 down none", "0 up none"], "and no capitals")
    rig.press(uCaps); rig.release(uCaps, after: 0.6); rig.posted = []; rig.tap(uA)
    posts(rig, ["0 down caps lock + shift", "0 up none"], "its capitals, by a hold")
}

// MARK: When the Mac follows the iPad's keyboard (issue #482)

typealias Follow = InputSourceFollow
do {
    var f = Follow(); f.took("en-US", at: 10)
    check(f.changed(to: "zh-Hans", at: 10.3, pressed: true, hardware: true) == "zh-Hans", "Caps Lock or ⌃Space, just after the stream took the keyboard")
    check(f.changed(to: "zh-Hans", at: 10.4, pressed: true, hardware: true) == nil, "said twice: once is enough")
    check(f.changed(to: "en-US", at: 20, pressed: false, hardware: true) == "en-US", "the Globe key, which no app is told of, with no keyboard drawn")
    check(f.changed(to: "zh-Hans", at: 30, pressed: false, hardware: false) == nil, "the globe on the on-screen keyboard is not the hardware keyboard's")
    check(f.changed(to: "en-US", at: 31, pressed: true, hardware: false) == "en-US", "but a hardware switch while it shows is")
}
do {
    var f = Follow(); f.took("en-US", at: 10)
    check(f.changed(to: "zh-Hans", at: 10.2, pressed: false, hardware: true) == nil, "iPadOS putting its last keyboard back as the stream takes over")
    check(f.changed(to: "en-US", at: 11.0, pressed: false, hardware: true) == "en-US", "a second later it is a key")
    check(f.changed(to: "emoji", at: 12, pressed: true, hardware: true) == nil && f.changed(to: "dictation", at: 12, pressed: true, hardware: true) == nil, "Emoji and dictation are no keyboard typed with")
    check(f.changed(to: "en-US", at: 13, pressed: true, hardware: true) == nil, "and back from Emoji nothing has changed")
    check(f.changed(to: nil, at: 14, pressed: true, hardware: true) == nil, "no keyboard said")
    f.letGo()
    check(f.changed(to: "ja-JP", at: 15, pressed: true, hardware: true) == nil, "not while Settings has the keyboard")
    f.took("ja-JP", at: 16)
    check(f.changed(to: "bad tag\n", at: 30, pressed: true, hardware: true) == nil, "nothing that is no tag goes out")
    var never = Follow()
    check(never.changed(to: "zh-Hans", at: 1, pressed: true, hardware: true) == nil, "before the stream ever had it")
}
check(CapsLockUse.allCases.filter(\.macFollows) == [.automatic, .hyper], "the Mac follows but where Caps Lock stays on this device, or is the Mac's alone")

// MARK: What is stored, and the words

check(OptionAsCommand.stored(nil) == .off && OptionAsCommand.stored("right") == .right && OptionAsCommand.stored("1") == .off && OptionAsCommand.standard == .off, "Use Option as ⌘: off unless chosen")
check(CapsLockUse.stored(nil) == .automatic && CapsLockUse.stored("hyper") == .hyper && CapsLockUse.stored("x") == .automatic, "Caps Lock: Automatic unless chosen")
check(CapsLockUse.allCases.map(\.rawValue) == ["automatic", "mac", "hyper", "device"], "the words stored, which a later build reads back")
check(OptionAsCommand.key == "Sill.optionAsCommand" && CapsLockUse.key == "Sill.capsLock", "their keys")
check(OptionAsCommand.off.commands.isEmpty && OptionAsCommand.left.commands == [uLOpt: uLCmd] && OptionAsCommand.right.commands == [uROpt: uRCmd]
      && OptionAsCommand.both.commands == [uLOpt: uLCmd, uROpt: uRCmd], "each ⌥ the ⌘ on its side")
let optionWords = OptionAsCommand.allCases.map { OptionAsCommand.Copy.footnote($0, mac: "Studio", keeper: "This iPad") }
check(Set(optionWords).count == 4 && optionWords.allSatisfy { $0.hasPrefix("This iPad keeps ⌘Space, ⌘Tab") && $0.contains("Studio") }, "four footnotes, each with why")
check(optionWords[1].contains("left Option key is ⌘") && optionWords[1].contains("right one is still Option") && optionWords[2].contains("right Option key is ⌘")
      && optionWords[2].contains("left one is still Option") && !optionWords[3].contains("still Option"), "which key is which")
let capsWords = CapsLockUse.allCases.flatMap { use in [true, false].map { CapsLockUse.Copy.footnote(use, mac: "Studio", device: "iPad", macSwitches: $0) } }
check(capsWords.allSatisfy { $0.contains("Studio") } && capsWords[0] != capsWords[1] && capsWords[2] == capsWords[3] && capsWords[4] == capsWords[5] && capsWords[6] == capsWords[7],
      "Caps Lock's footnotes say what the Mac's own does only where it matters")
check(capsWords[2].contains("only while you stream the Desktop"), "and where the Mac's own list of characters shows")
check(CapsLockUse.allCases.map { CapsLockUse.Copy.choice($0, device: "iPhone") } == ["Automatic", "Language on the Mac", "Hyper Key", "This iPhone Only"], "the four choices")
check(OptionAsCommand.allCases.map(OptionAsCommand.Copy.choice) == ["Off", "Left Option", "Right Option", "Both"], "and the other four")

// MARK: Random sessions

struct Seeded: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 { state &+= 0x9E3779B97F4A7C15; var z = state; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; return z ^ (z >> 31) }
}
var rng = Seeded(state: 549482)
let board: [UInt16] = [uA, uK, uC, uSpace, uTab, uEsc, uCaps, u4, 0x50, 0x28, uLCtrl, uLShift, uLOpt, uLCmd, 0xE4, 0xE5, uROpt, uRCmd]
for session in 0..<4000 {
    var rig = Rig()
    rig.use = CapsLockUse.allCases.randomElement(using: &rng)!
    rig.optionAs = OptionAsCommand.allCases.randomElement(using: &rng)!
    rig.mac = HardwareKeyMap.Mac(takesInputSource: Bool.random(using: &rng), capsLockSwitches: Bool.random(using: &rng))
    if Bool.random(using: &rng) { rig.keyboards = ["en-US", "zh-Hans"]; rig.selected = rig.keyboards.randomElement(using: &rng)! }
    var down: [UInt16] = []
    for step in 0..<Int.random(in: 1...50, using: &rng) {
        let i = rig.sent.count
        if let u = down.randomElement(using: &rng), Int.random(in: 0..<5, using: &rng) < 3 {
            down.removeAll { $0 == u }
            rig.release(u, after: Double.random(in: 0.01...0.8, using: &rng), cancelled: Int.random(in: 0..<20, using: &rng) == 0)
        } else if let u = board.randomElement(using: &rng), !down.contains(u) {
            down.append(u)
            rig.press(u, after: Double.random(in: 0.005...0.4, using: &rng))
            // A key that went as one carries what the choices make of what the keyboard holds, and nothing else.
            if case .key(let sent, true, let flags)? = rig.sent.last, rig.sent.count > i, u != uCaps, KeyModifiers.flag(forKey: sent) == nil {
                let optionKeys = down.filter { $0 == uLOpt || $0 == uROpt }
                let asCommand = optionKeys.filter { rig.optionAs.commands[$0] != nil }
                var want = down.reduce(UInt64(0)) { $0 | ($1 == uLOpt || $1 == uROpt ? 0 : flagOf[$1] ?? 0) }
                if !asCommand.isEmpty { want |= command }
                if optionKeys.count > asCommand.count { want |= option }
                if rig.map.hyperHeld { want |= hyper }
                let capitals = flags & shift != 0 && want & shift == 0 && flags & caps != 0      // a letter in capitals carries ⇧
                check(flags & hyper == want || (capitals && flags & hyper & ~shift == want), "session \(session).\(step): usage \(u) went with \(String(flags, radix: 16)), expected \(String(want, radix: 16))")
                if rig.use == .hyper { check(flags & caps == 0, "session \(session).\(step): no caps lock flag where it is Hyper") }
            }
            if u == uCaps, rig.use == .hyper || (rig.use == .mac && rig.mac.takesInputSource) {
                check(!rig.text.contains(uCaps), "session \(session).\(step): Caps Lock never given to iPadOS's keyboards there")
            }
        }
        if !rig.mac.takesInputSource || rig.use == .device || rig.use == .hyper { check(switches(rig) == 0, "session \(session).\(step): no switch to a Mac that takes none, or that was not asked for one") }
        // The Mac holds no modifier the keyboard does not.
        let real = down.reduce(UInt64(0)) { $0 | ($1 == uLOpt || $1 == uROpt ? command | option : flagOf[$1] ?? 0) } | (rig.map.hyperHeld ? hyper : 0)
        check(rig.keys.heldFlags & ~real == 0, "session \(session).\(step): the Mac holds \(KeyStrokes.names(rig.keys.heldFlags))")
    }
    if Bool.random(using: &rng) { rig.letGo() } else { for u in down.shuffled(using: &rng) { rig.release(u) } }
    nothingHeld(rig, "session \(session)")
}

print("\(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
