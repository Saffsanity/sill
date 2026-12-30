import Foundation

// The Mac's modifier keys after a device's keys (CLAUDE.md, "The stuck command after Spotlight"):
// KeyStrokes (Sources/SillHost), the keyboard events InputInjector posts for a device's keys, put
// through a model of InputInjector's glue and of the Mac's HID state table.
//
// The model KeyStrokes is written against (inferred: nothing may be posted while this is built): the
// table holds the flags of the last keyboard event posted, a key's down or up or a modifier key's
// flags-changed, and every pointer or scroll event InputInjector makes from its source starts from
// them. Typed text goes out with no flags, a character's down and up. On 2026-09-23 the text typed
// after the Spotlight key inherited its command that way (InputInjector.type sets none since).
//
// The invariant: after every event, whatever shift, control, option or command the table holds is
// accounted for by a key down on the Mac, a modifier's own key or a key whose down carried it (a
// chord still under way), and so is every pointer event's. With nothing down, none is set.
//
// The inference has a tripwire, the check a quarter of a second after each key's up (KeyUpCheck): on
// a Mac that keeps its table through some ups (a modifier key's own, or any other key's), every
// modifier such an up leaves set that no key down accounts for is reported by the read after it, and
// on a Mac as the model says none ever is. And input with nowhere to land (DroppedInput) is dropped
// but for the up of a key or a button the Mac has down, so neither stays down there.
//
// The ISO keyboards' two extra keys (ISOKeys, asked for by mail, 2026-11-29): the Mac's keys for them
// (KeyStrokes.virtualKeys), and on the device ⌥ with them typed by iPadOS for a Mac without them and a
// key for one with them (ForwardedKeys.isoTyped), modelled with a Mac from before them, which drops them
// (`Mac.isoKeys`, `keysBefore`). A JIS keyboard's Kana and Eisu (LanguageKeys, #480): the Mac's keys for them,
// and on the device a key only while the Mac types the characters and has them (`Mac.languageKeys`).
// iPadOS's menus Sill takes out of its main menu (ForwardedKeys.menusTakenOut, #503).
//
// Compiled with Sources/StreamProtocol and Sources/SillHost/KeyStrokes.swift, iOSClient/KeyChords.swift
// and iOSClient/TextComposition.swift as one module (-package-name sill), as build.sh does.

var failures = 0, checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}

let command = KeyStrokes.command, shift = KeyStrokes.shift, control = KeyStrokes.control
let option = KeyStrokes.option, capsLock = KeyStrokes.capsLock
/// The four that change a click or a scroll while they are set.
let modifierBits: UInt64 = shift | control | option | command
/// fn (CGEventFlags' maskSecondaryFn), which only a gesture's shortcut carries (GestureChords): held
/// to the same rule.
let fn: UInt64 = 0x80_0000

/// The Mac's modifier keycodes (Carbon kVK_*) and the flag each holds: the model's own table.
let macModifiers: [UInt16: UInt64] = [55: command, 54: command, 56: shift, 60: shift,
                                      58: option, 61: option, 59: control, 62: control]

func names(_ flags: UInt64) -> String {
    let named: [(UInt64, String)] = [(capsLock, "caps lock"), (control, "control"), (option, "option"),
                                     (shift, "shift"), (command, "command"), (fn, "fn")]
    var held = named.filter { flags & $0.0 != 0 }.map(\.1)
    let rest = flags & ~(capsLock | modifierBits | fn)
    if rest != 0 { held.append("0x" + String(rest, radix: 16)) }
    return held.isEmpty ? "none" : held.joined(separator: " + ")
}

/// A device's connection: its ObjectIdentifier is the device KeyStrokes keeps keys for.
final class Conn {}

// HID usages the device sends, and the Mac's keycodes for them.
let uSpace: UInt16 = 0x2C, uEsc: UInt16 = 0x29, uS: UInt16 = 0x16, uC: UInt16 = 0x06
let uLeft: UInt16 = 0x50, uRight: UInt16 = 0x4F, uReturn: UInt16 = 0x28
let uA: UInt16 = 0x04, uE: UInt16 = 0x08, uP: UInt16 = 0x13, uZ: UInt16 = 0x1D, u1: UInt16 = 0x1E, u0: UInt16 = 0x27
let uDelete: UInt16 = 0x2A, uTab: UInt16 = 0x2B, uMinus: UInt16 = 0x2D, uSlash: UInt16 = 0x38, uCapsLock: UInt16 = 0x39
let uLCtrl: UInt16 = 0xE0, uLShift: UInt16 = 0xE1, uLOpt: UInt16 = 0xE2, uLCmd: UInt16 = 0xE3
let uRCtrl: UInt16 = 0xE4, uRShift: UInt16 = 0xE5, uROpt: UInt16 = 0xE6, uRCmd: UInt16 = 0xE7
let kSpace: UInt16 = 49, kEsc: UInt16 = 53, kS: UInt16 = 1, kC: UInt16 = 8, kLeft: UInt16 = 123, kRight: UInt16 = 124
let kCmd: UInt16 = 55, kRCmd: UInt16 = 54, kShift: UInt16 = 56, kOpt: UInt16 = 58, kCtrl: UInt16 = 59
/// The ISO keyboards' two extra keys (ISOKeys): Non-US \ (Apple's ISO keyboards' key left of 1: º on a Spanish one,
/// ⌥º its backslash) and Non-US #.
let uNonUSBackslash: UInt16 = 0x64, uNonUSHash: UInt16 = 0x32, uBackslash: UInt16 = 0x31, uGrave: UInt16 = 0x35
/// The keys of every Sill for Mac before the ISO keyboards' two (2026-11-29): KeyStrokes' table without them, and
/// without Kana and Eisu (LanguageKeys, 2026-12-15), which no Mac before had either.
let keysBefore = KeyStrokes.virtualKeys.filter { !ISOKeys.usages.contains($0.key) && !LanguageKeys.usages.contains($0.key) }
/// A JIS keyboard's Kana (LANG1) and Eisu (LANG2): LanguageKeys.
let uKana: UInt16 = 0x90, uEisu: UInt16 = 0x91

func key(_ usage: UInt16, _ down: Bool, _ modifiers: UInt64 = 0) -> InputEvent {
    .key(hidUsage: usage, down: down, modifiers: modifiers)
}
/// A shortcut as every device before this fix sends it, and a test client does: one key down and up,
/// both carrying the modifiers (the Spotlight key's ⌘Space, the key row's ⌘esc, a latched ⌘S).
func bare(_ usage: UInt16, _ modifiers: UInt64) -> [InputEvent] { [key(usage, true, modifiers), key(usage, false, modifiers)] }
let tap: [InputEvent] = [.pointer(.move, x: 0.5, y: 0.5), .pointer(.leftDown, x: 0.5, y: 0.5), .pointer(.leftUp, x: 0.5, y: 0.5)]
let scroll: InputEvent = .scroll(x: 0.5, y: 0.5, dx: 0, dy: 0.1)
/// The modifier keys in the order the trackpad presses them (KeyModifiers.keys): control, shift,
/// option, command; and the flag of each.
let pressOrder: [(UInt16, UInt64)] = [(uLCtrl, control), (uLShift, shift), (uLOpt, option), (uLCmd, command)]
/// What the portrait trackpad sends around a modified click (TrackpadSurface.pressModifiers and
/// releaseModifiers): each modifier's key down with the flags so far, the click, then the keys up in
/// reverse with the flags left.
func aroundClick(_ modifiers: UInt64) -> [InputEvent] {
    let keys = pressOrder.filter { modifiers & $0.1 != 0 }
    var held: UInt64 = 0, out: [InputEvent] = []
    for (u, f) in keys { held |= f; out.append(key(u, true, held)) }
    out += [.pointer(.leftDown, x: 0.5, y: 0.5), .pointer(.leftUp, x: 0.5, y: 0.5)]
    for (u, f) in keys.reversed() { held &= ~f; out.append(key(u, false, held)) }
    return out
}

/// InputInjector's glue as the model has it, and the Mac's side.
struct Mac {
    enum Event: Equatable, CustomStringConvertible {
        case key(UInt16, Bool, UInt64)   // a virtual key down or up, and the flags it carries
        case text                        // a typed character: its down and up, with no flags
        case pointer(UInt64)             // a pointer or scroll event, and the flags it starts from
        var description: String {
            switch self {
            case .key(let k, let d, let f): return "key \(k) \(d ? "down" : "up") (\(names(f)))"
            case .text: return "text"
            case .pointer(let f): return "pointer (\(names(f)))"
            }
        }
    }
    var keys = KeyStrokes()
    /// Whether this Mac has the ISO keyboards' two extra keys (ISOKeys, from 2026-11-29): one before has no key
    /// for them (`keysBefore`), so it posts nothing for them and nothing changes, as for any key it lacks.
    var isoKeys = true
    /// Whether this Mac has a JIS keyboard's Kana and Eisu (LanguageKeys, from 2026-12-15): one before has no key
    /// for them and drops them.
    var languageKeys = true
    /// The key events this Mac dropped: a usage it has no key for.
    var dropped: [InputEvent] = []
    /// The HID state table's flags: the last keyboard event's.
    var table: UInt64 = 0
    /// Keycodes whose down was posted and whose up has not been, with the flags the down carried.
    var down: [UInt16: UInt64] = [:]
    var log: [Event] = []
    var broken: [String] = []

    /// The check after each key's up (KeyUpCheck), as InputInjector runs it: every up that should take
    /// modifiers out of the table, until `read`, and a gesture's shortcut, checked its own way (#38's
    /// checkModifiersLeft: the chord's modifiers not set before it).
    var upCheck = KeyUpCheck()
    var armed: [(key: UInt16, id: Int, cleared: UInt64)] = []
    var gestureArmed: [UInt64] = []
    /// The table as the Mac holds it: what this host's events left (`real`: `table`, unless the Mac
    /// ignores some ups, `ignore`) with the Mac's own keyboard (`own`) on top.
    enum Ignore { case nothing, modifierUps, keyUps }
    var ignore = Ignore.nothing
    var real: UInt64 = 0
    var own: UInt64 = 0
    var macTable: UInt64 { real | own }

    /// The modifiers the keys down on the Mac account for: a modifier key its own flag, any other key
    /// the flags its down carried.
    var accounted: UInt64 { down.reduce(0) { $0 | (macModifiers[$1.key] ?? $1.value) } }

    /// One keyboard event posted; `checked`, as every device key's is (a gesture's are not).
    mutating func post(_ s: KeyStroke, checked: Bool = true) {
        if checked, let check = upCheck.posting(s, table: macTable, posted: table) { armed.append((s.virtualKey, check.id, check.cleared)) }
        log.append(.key(s.virtualKey, s.down, s.flags))
        table = s.flags
        if !ignores(s) { real = s.flags }
        if s.down { down[s.virtualKey] = s.flags } else { down[s.virtualKey] = nil }
        judge("after \(log.last!)")
    }
    func ignores(_ s: KeyStroke) -> Bool {
        switch ignore {
        case .nothing: return false
        case .modifierUps: return !s.down && macModifiers[s.virtualKey] != nil
        case .keyUps: return !s.down && macModifiers[s.virtualKey] == nil
        }
    }
    /// The checks armed so far, read now (as a quarter of a second after the last of them, with no key
    /// posted since): what each reports, keycode and modifiers (a gesture's as key 0); then none is armed.
    mutating func read() -> [(key: UInt16, left: UInt64)] {
        let keysLeft = armed.compactMap { a -> (key: UInt16, left: UInt64)? in
            let left = upCheck.read(a.id, table: macTable, posted: table, held: keys.heldFlags)
            return left == 0 ? nil : (a.key, left)
        }
        let gesturesLeft = gestureArmed.compactMap { carried -> (key: UInt16, left: UInt64)? in
            macTable & carried == 0 ? nil : (0, macTable & carried)
        }
        armed = []; gestureArmed = []
        return keysLeft + gesturesLeft
    }
    mutating func judge(_ when: String) {
        let stray = table & (modifierBits | fn) & ~accounted
        if stray != 0 {
            broken.append("\(when): the table holds \(names(stray)) with " + (down.isEmpty ? "nothing" : down.keys.sorted().map(String.init).joined(separator: ", ")) + " down")
        }
    }
    mutating func input(_ e: InputEvent, from c: Conn) {
        let d = ObjectIdentifier(c)
        switch e {
        case .key(let usage, let isDown, let modifiers):
            guard isoKeys || !ISOKeys.usages.contains(usage), languageKeys || !LanguageKeys.usages.contains(usage),
                  let strokes = keys.key(usage: usage, down: isDown, modifiers: modifiers, from: d) else { dropped.append(e); return }
            for s in strokes { post(s) }
        case .text(let string):
            for s in keys.text(from: d) { post(s) }
            for _ in string { log.append(.text); table = 0; real = 0 }   // a character (TypedKeys): no flag left after it
            judge("after text")
        case .inputSource: break                                     // not a key (Tests/checks/hardware-keys)
        case .specialKey: break                                      // macOS's own keys (Tests/checks/special-keys)
        // By its character: the keys an older Mac is sent for it (which key a layout has it on: Tests/checks/combination-keys).
        case .combination(let named, let held): for e in KeyChord.usPress(named, with: KeyModifiers(rawValue: held)) { input(e, from: c) }
        case .pointer, .scroll, .scrollGesture, .magnify, .rotate:
            log.append(.pointer(table))
            let stray = table & (modifierBits | fn) & ~accounted
            if stray != 0 { broken.append("a pointer event carries \(names(stray)), which no key down accounts for") }
        }
    }
    mutating func send(_ events: [InputEvent], from c: Conn) { for e in events { input(e, from: c) } }
    mutating func leave(_ c: Conn) { for s in keys.release(ObjectIdentifier(c)) { post(s) } }
    /// A trackpad gesture's shortcut (InputInjector.chord): the table read just before it, and its
    /// own check after it.
    mutating func gesture(_ keyCode: UInt16, _ flags: UInt64) {
        let before = macTable
        for s in KeyStrokes.chord(virtualKey: keyCode, flags: flags, before: before) { post(s, checked: false) }
        if flags & (modifierBits | fn) & ~before != 0 { gestureArmed.append(flags & (modifierBits | fn) & ~before) }
    }
    /// Everything posted since `from`.
    func since(_ from: Int) -> [Event] { Array(log[from...]) }
}

func expect(_ got: [Mac.Event], _ want: [Mac.Event], _ what: String, line: Int = #line) {
    check(got == want, "\(what): posted \(got), expected \(want)", line: line)
}
func clean(_ mac: Mac, _ what: String, line: Int = #line) {
    check(mac.broken.isEmpty, "\(what): " + mac.broken.joined(separator: "; "), line: line)
}

// MARK: Units

check(KeyStrokes.flags(fromDevice: 0) == 0, "no modifiers: no flags")
check(KeyStrokes.flags(fromDevice: 1 << 16) == capsLock && KeyStrokes.flags(fromDevice: 1 << 17) == shift
      && KeyStrokes.flags(fromDevice: 1 << 18) == control && KeyStrokes.flags(fromDevice: 1 << 19) == option
      && KeyStrokes.flags(fromDevice: 1 << 20) == command, "each device bit is the same CGEventFlags bit")
check(KeyStrokes.flags(fromDevice: (1 << 21) | (1 << 24) | 0xFFFF | (1 << 23)) == 0,
      "the numeric pad, iOS-only and low bits never reach the Mac")
check(KeyStrokes.flags(fromDevice: 0x1F_0000 | (1 << 21)) == capsLock | modifierBits, "all five, nothing else")
check(command == 0x10_0000 && shift == 0x02_0000 && control == 0x04_0000 && option == 0x08_0000 && capsLock == 0x01_0000,
      "CGEventFlags' masks")
check(KeyStrokes.virtualKeys.count == 86 && keysBefore.count == 82,
      "86 keys a device can send: the 82 every Sill for Mac has, the ISO keyboards' two, Kana and Eisu (got \(KeyStrokes.virtualKeys.count))")
let modifierKeycodes: [(UInt16, UInt16)] = [(uLCtrl, 59), (uLShift, 56), (uLOpt, 58), (uLCmd, 55), (uRCtrl, 62), (uRShift, 60), (uROpt, 61), (uRCmd, 54)]
check(modifierKeycodes.allSatisfy { KeyStrokes.virtualKeys[$0.0] == $0.1 }, "the eight modifier keys' keycodes")
check(KeyStrokes.virtualKeys[uSpace] == kSpace && KeyStrokes.virtualKeys[uEsc] == kEsc && KeyStrokes.virtualKeys[0x04] == 0
      && KeyStrokes.virtualKeys[uS] == kS && KeyStrokes.virtualKeys[uC] == kC && KeyStrokes.virtualKeys[uLeft] == kLeft
      && KeyStrokes.virtualKeys[uRight] == kRight && KeyStrokes.virtualKeys[0x27] == 29 && KeyStrokes.virtualKeys[0x45] == 111,
      "space, escape, letters, arrows, digits and F12 as before")
check(KeyStrokes.virtualKeys[0x68] == nil, "F13 is not a key a device sends")
// The ISO keyboards' two extra keys (ISOKeys, asked for by mail: a Spanish keyboard's backslash is ⌥ with the key left
// of 1, which a Mac before dropped): each the Mac key macOS makes of its usage from one of Apple's keyboards
// (IOHIDFamily's table): Non-US \ is kVK_ISO_Section, 10, where Spanish – ISO types º ª, ⌥ \ and ⌥⇧ °, and Non-US #
// is \'s key, 42. The grave accent's 0x35 stays kVK_ANSI_Grave, 50 (< > on Spanish – ISO): the two are not swapped,
// as macOS swaps them only for a few old Apple ISO keyboards and the generic ISO type.
check(KeyStrokes.virtualKeys[uNonUSBackslash] == 10, "Non-US \\ is the Mac's key 10, kVK_ISO_Section (º, and ⌥ \\, on Spanish – ISO)")
check(KeyStrokes.virtualKeys[uNonUSHash] == 42 && KeyStrokes.virtualKeys[uBackslash] == 42, "Non-US # is \\'s key, 42, as on every Mac")
check(KeyStrokes.virtualKeys[uGrave] == 50, "the grave accent's key stays 50 (kVK_ANSI_Grave), not swapped with Non-US \\")
check(ISOKeys.usages == [0x32, 0x64] && ISOKeys.nonUSHash == 0x32 && ISOKeys.nonUSBackslash == 0x64, "the ISO keyboards' two usages")
check(ISOKeys.usages.allSatisfy { keysBefore[$0] == nil && KeyStrokes.virtualKeys[$0] != nil },
      "the ISO keys: keys of this Mac, of none before it")
// A JIS keyboard's Kana and Eisu (#480: "pressing Eisu or Kana does nothing on the Mac"): the Mac keys macOS makes of
// LANG1 and LANG2 from a keyboard plugged into it, kVK_JIS_Kana (104) and kVK_JIS_Eisu (102), as the reporter named them.
check(KeyStrokes.virtualKeys[uKana] == 104, "Kana (LANG1, 0x90) is the Mac's key 104, kVK_JIS_Kana")
check(KeyStrokes.virtualKeys[uEisu] == 102, "Eisu (LANG2, 0x91) is the Mac's key 102, kVK_JIS_Eisu")
check(LanguageKeys.usages == [0x90, 0x91] && LanguageKeys.kana == 0x90 && LanguageKeys.eisu == 0x91, "Kana's and Eisu's usages")
check(LanguageKeys.usages.allSatisfy { keysBefore[$0] == nil && KeyStrokes.virtualKeys[$0] != nil },
      "Kana and Eisu: keys of this Mac, of none before it")
let modifierFlags: [(UInt16, UInt64)] = [(uLCtrl, control), (uLShift, shift), (uLOpt, option), (uLCmd, command),
                                         (uRCtrl, control), (uRShift, shift), (uROpt, option), (uRCmd, command)]
check(KeyStrokes.modifierKeys.count == 8 && modifierFlags.allSatisfy { KeyStrokes.modifierKeys[$0.0] == $0.1 },
      "the eight modifier keys and the flag each holds")
check(Set(KeyStrokes.virtualKeys.filter { $0.key != uNonUSHash }.values).count == KeyStrokes.virtualKeys.count - 1,
      "no two keys share a keycode but \\ and Non-US # (42), one Mac key, as on every Mac")
check(KeyStrokes.names(0) == "none" && KeyStrokes.names(command) == "command"
      && KeyStrokes.names(command | shift | control) == "control + shift + command"
      && KeyStrokes.names(capsLock | option) == "caps lock + option", "the flags' names, in the Mac's order")

// MARK: A shortcut sent as one key down and up (every device before this fix, and test clients)

// The Spotlight key: ⌘Space. The down carries command, which opens Spotlight; the up leaves nothing
// held, so the next tap is a plain click (it was a ⌘-click until something was typed).
do {
    var mac = Mac(); let a = Conn()
    mac.send(bare(uSpace, command) + tap, from: a)
    expect(mac.log, [.key(kSpace, true, command), .key(kSpace, false, 0), .pointer(0), .pointer(0), .pointer(0)],
           "the Spotlight key, then a tap")
    check(mac.table == 0 && mac.keys.heldFlags == 0, "nothing held after the Spotlight key")
    clean(mac, "the Spotlight key")
}
// The key row's ⌘esc and a latched ⌘S on the software keyboard, then a scroll.
do {
    var mac = Mac(); let a = Conn()
    mac.send(bare(uEsc, command) + bare(uS, command) + [scroll], from: a)
    expect(mac.log, [.key(kEsc, true, command), .key(kEsc, false, 0), .key(kS, true, command), .key(kS, false, 0), .pointer(0)],
           "⌘esc and ⌘S, then a scroll")
    clean(mac, "⌘esc and ⌘S")
}
// Two modifiers (the key row's ⌃⇧→), and caps lock: the down carries all it was sent with, the up
// none of them (caps lock is no key held down).
do {
    var mac = Mac(); let a = Conn()
    mac.send(bare(uRight, control | shift) + bare(uLeft, capsLock | option) + tap, from: a)
    expect(mac.log, [.key(kRight, true, control | shift), .key(kRight, false, 0),
                     .key(kLeft, true, capsLock | option), .key(kLeft, false, 0),
                     .pointer(0), .pointer(0), .pointer(0)], "⌃⇧→ and ⌥← with caps lock on")
    clean(mac, "⌃⇧→ and ⌥←")
}
// Plain keys are as they were: no flags either way.
do {
    var mac = Mac(); let a = Conn()
    mac.send(bare(uReturn, 0) + bare(uLeft, 0), from: a)
    expect(mac.log, [.key(36, true, 0), .key(36, false, 0), .key(kLeft, true, 0), .key(kLeft, false, 0)], "return and ←")
}
// A key no Mac key answers to posts nothing and changes nothing.
do {
    var mac = Mac(); let a = Conn()
    check(mac.keys.key(usage: 0x68, down: true, modifiers: command, from: ObjectIdentifier(a)) == nil, "F13: no event")
    mac.send([key(0x68, true, command)] + tap, from: a)
    expect(mac.log, [.pointer(0), .pointer(0), .pointer(0)], "F13 with command, then a tap")
    check(!mac.keys.isDown(0x68) && mac.keys.heldFlags == 0, "F13 is not down")
}

// MARK: Modifier keys of their own (the trackpad's modified clicks, hardware keyboards)

// The trackpad's latched ⌘-click: the ⌘ key down (a flags-changed with command), the click, which
// starts from command, then the ⌘ key up with nothing left; the tap after is plain.
do {
    var mac = Mac(); let a = Conn()
    mac.send(aroundClick(command) + tap, from: a)
    expect(mac.log, [.key(kCmd, true, command), .pointer(command), .pointer(command), .key(kCmd, false, 0),
                     .pointer(0), .pointer(0), .pointer(0)], "a latched ⌘-click, then a tap")
    clean(mac, "a latched ⌘-click")
}
// Three held around a click, each key with the flags so far, and each up leaving the rest.
do {
    var mac = Mac(); let a = Conn()
    mac.send(aroundClick(control | shift | command), from: a)
    let all = control | shift | command
    expect(mac.log, [.key(kCtrl, true, control), .key(kShift, true, control | shift), .key(kCmd, true, all),
                     .pointer(all), .pointer(all),
                     .key(kCmd, false, control | shift), .key(kShift, false, control), .key(kCtrl, false, 0)],
           "⌃⇧⌘ around a click")
    clean(mac, "⌃⇧⌘ around a click")
}
// A modifier's up that still carries its own flag (a hardware key's release, as a device may report
// it): posted without it.
do {
    var mac = Mac(); let a = Conn()
    mac.send([key(uLCmd, true, command), key(uLCmd, false, command)] + tap, from: a)
    expect(mac.log, [.key(kCmd, true, command), .key(kCmd, false, 0), .pointer(0), .pointer(0), .pointer(0)],
           "⌘ down and up, the up still saying command")
    clean(mac, "a ⌘ up saying command")
}
// A modifier's down that does not carry its own flag yet (the flags from before the press): posted with it.
do {
    var mac = Mac(); let a = Conn()
    mac.send([key(uLOpt, true, 0)] + tap + [key(uLOpt, false, 0)], from: a)
    expect(mac.log, [.key(kOpt, true, option), .pointer(option), .pointer(option), .pointer(option), .key(kOpt, false, 0)],
           "⌥ down saying nothing, a tap, ⌥ up")
}
// Left and right command: one up leaves the other's command.
do {
    var mac = Mac(); let a = Conn()
    mac.send([key(uLCmd, true, command), key(uRCmd, true, command), key(uLCmd, false, command)] + tap
             + [key(uRCmd, false, 0)] + tap, from: a)
    expect(mac.log, [.key(kCmd, true, command), .key(kRCmd, true, command), .key(kCmd, false, command),
                     .pointer(command), .pointer(command), .pointer(command),
                     .key(kRCmd, false, 0), .pointer(0), .pointer(0), .pointer(0)], "left and right command")
    clean(mac, "left and right command")
}
// The right-hand keys hold their flags as the left do.
do {
    var mac = Mac(); let a = Conn()
    mac.send([key(uRCtrl, true, control), key(uRShift, true, control | shift), key(uROpt, true, control | shift | option)], from: a)
    check(mac.keys.heldFlags == control | shift | option, "right control, shift and option held: \(names(mac.keys.heldFlags))")
    expect(mac.log, [.key(62, true, control), .key(60, true, control | shift), .key(61, true, control | shift | option)],
           "right control, shift and option down")
    mac.send([key(uROpt, false, control | shift), key(uRShift, false, control), key(uRCtrl, false, 0)], from: a)
    check(mac.table == 0 && mac.keys.heldFlags == 0, "and up")
    clean(mac, "the right-hand modifiers")
}
// A hardware ⌘C from a device that sends the ⌘ key's release: as a keyboard, the C up still with
// command (⌘ is still down), then the ⌘ up with nothing.
do {
    var mac = Mac(); let a = Conn()
    mac.send([key(uLCmd, true, command), key(uC, true, command), key(uC, false, command), key(uLCmd, false, 0)] + tap, from: a)
    expect(mac.log, [.key(kCmd, true, command), .key(kC, true, command), .key(kC, false, command), .key(kCmd, false, 0),
                     .pointer(0), .pointer(0), .pointer(0)], "a hardware ⌘C, the ⌘ key's release sent")
    clean(mac, "a hardware ⌘C")
}
// ⌘ let go before C: the C up carries nothing.
do {
    var mac = Mac(); let a = Conn()
    mac.send([key(uLCmd, true, command), key(uC, true, command), key(uLCmd, false, 0), key(uC, false, 0)], from: a)
    expect(mac.log, [.key(kCmd, true, command), .key(kC, true, command), .key(kCmd, false, 0), .key(kC, false, 0)],
           "⌘ let go before C")
    clean(mac, "⌘ let go before C")
}

// MARK: A device's own word on what it holds

// A hardware ⌘C from a device whose ⌘ release never comes (before this fix the device's text path
// took it). ⌘ stays down on the Mac, as the device last said, so a tap is a ⌘-click; the device's
// next text says it holds nothing, and the ⌘ key goes up before the text.
do {
    var mac = Mac(); let a = Conn()
    mac.send([key(uLCmd, true, command), key(uC, true, command), key(uC, false, command)] + tap, from: a)
    let n = mac.log.count
    mac.send([.text("x")] + tap, from: a)
    expect(mac.since(n), [.key(kCmd, false, 0), .text, .pointer(0), .pointer(0), .pointer(0)],
           "text after a ⌘ whose release was lost, then a tap")
    clean(mac, "a lost ⌘ release, then text")
}
// Or its next key, sent without command: the ⌘ key goes up first.
do {
    var mac = Mac(); let a = Conn()
    mac.send([key(uLCmd, true, command), key(uC, true, command), key(uC, false, command)], from: a)
    let n = mac.log.count
    mac.send(bare(uLeft, 0) + tap, from: a)
    expect(mac.since(n), [.key(kCmd, false, 0), .key(kLeft, true, 0), .key(kLeft, false, 0), .pointer(0), .pointer(0), .pointer(0)],
           "← without command after a lost ⌘ release")
    clean(mac, "a lost ⌘ release, then ←")
}
// A key that still says command keeps it: ⌘ held for two shortcuts in a row.
do {
    var mac = Mac(); let a = Conn()
    mac.send([key(uLCmd, true, command)] + bare(uC, command) + bare(uS, command) + [key(uLCmd, false, 0)], from: a)
    expect(mac.log, [.key(kCmd, true, command), .key(kC, true, command), .key(kC, false, command),
                     .key(kS, true, command), .key(kS, false, command), .key(kCmd, false, 0)], "⌘ held for ⌘C and ⌘S")
}
// A key sent with option while this device holds control and option: control goes up first, option stays.
do {
    var mac = Mac(); let a = Conn()
    mac.send([key(uLCtrl, true, control), key(uLOpt, true, control | option)], from: a)
    let n = mac.log.count
    mac.send(bare(uLeft, option), from: a)
    expect(mac.since(n), [.key(kCtrl, false, option), .key(kLeft, true, option), .key(kLeft, false, option)],
           "⌥← while ⌃ and ⌥ were held")
    check(mac.keys.heldFlags == option, "option still held")
}

// MARK: Leaving

// A device that leaves in the middle of a shortcut: its key goes up, and nothing is left.
do {
    var mac = Mac(); let a = Conn(), b = Conn()
    mac.send([key(uSpace, true, command)], from: a)
    mac.leave(a)
    mac.send(tap, from: b)
    expect(mac.log, [.key(kSpace, true, command), .key(kSpace, false, 0), .pointer(0), .pointer(0), .pointer(0)],
           "a device leaving between ⌘Space's down and up, then another device's tap")
    clean(mac, "a device leaving mid-shortcut")
}
// Holding ⌘ around a drag: its ⌘ key goes up.
do {
    var mac = Mac(); let a = Conn()
    mac.send([key(uLCmd, true, command), .pointer(.leftDown, x: 0.5, y: 0.5)], from: a)
    let n = mac.log.count
    mac.leave(a)
    expect(mac.since(n), [.key(kCmd, false, 0)], "a device leaving mid-⌘-drag")
    check(mac.table == 0 && mac.down.isEmpty, "nothing down after it left")
}
// Holding ⌃⇧ and C: C goes up with ⌃⇧ still held, then the modifiers, each leaving the rest.
do {
    var mac = Mac(); let a = Conn()
    mac.send([key(uLCtrl, true, control), key(uLShift, true, control | shift), key(uC, true, control | shift)], from: a)
    let n = mac.log.count
    mac.leave(a)
    expect(mac.since(n), [.key(kC, false, control | shift), .key(kShift, false, control), .key(kCtrl, false, 0)],
           "a device leaving while holding ⌃⇧C")
    clean(mac, "a device leaving while holding ⌃⇧C")
    check(mac.keys.release(ObjectIdentifier(a)).isEmpty, "a second release has nothing to let go")
}

// The host going (Quit, a signal it catches): every key down goes up, whoever pressed it, the
// other keys first with what is still held, then the modifiers from the right-hand ⌘ down.
do {
    var mac = Mac(); let a = Conn(), b = Conn()
    mac.send([key(uLCmd, true, command), key(uC, true, command)], from: a)
    mac.send([key(uLOpt, true, option), key(uEsc, true, option)], from: b)
    let n = mac.log.count
    for s in mac.keys.releaseAll() { mac.post(s) }
    expect(mac.since(n), [.key(kC, false, option | command), .key(kEsc, false, option | command),
                          .key(kCmd, false, option), .key(kOpt, false, 0)], "the host going with ⌘C and ⌥esc down")
    check(mac.table == 0 && mac.down.isEmpty && mac.keys.heldFlags == 0, "nothing down after it")
    check(mac.keys.releaseAll().isEmpty, "a second time: nothing")
    clean(mac, "the host going")
}
// A device's text with two modifier keys it never let go: ⌘ goes up first, then ⌃.
do {
    var mac = Mac(); let a = Conn()
    mac.send([key(uLCtrl, true, control), key(uLCmd, true, control | command)], from: a)
    let n = mac.log.count
    mac.send([.text("x")], from: a)
    expect(mac.since(n), [.key(kCmd, false, control), .key(kCtrl, false, 0), .text], "text with ⌃ and ⌘ still down")
}

// MARK: Two devices

// One device holds ⌘ (a ⌘-drag on its trackpad) while another sends ⌘Space: the up leaves the first
// device's ⌘, which its drag still needs, and its own ⌘ up then leaves nothing.
do {
    var mac = Mac(); let a = Conn(), b = Conn()
    mac.send([key(uLCmd, true, command)], from: a)
    mac.send(bare(uSpace, command), from: b)
    mac.send([.pointer(.move, x: 0.4, y: 0.4)], from: a)
    mac.send([key(uLCmd, false, 0)], from: a)
    mac.send(tap, from: b)
    expect(mac.log, [.key(kCmd, true, command), .key(kSpace, true, command), .key(kSpace, false, command), .pointer(command),
                     .key(kCmd, false, 0), .pointer(0), .pointer(0), .pointer(0)], "⌘Space from B while A holds ⌘")
    clean(mac, "two devices, one holding ⌘")
}
// A key's down carries what another device holds, as a Mac does with two keyboards.
do {
    var mac = Mac(); let a = Conn(), b = Conn()
    mac.send([key(uLOpt, true, option)], from: a)
    mac.send(bare(uEsc, 0), from: b)
    expect(mac.log, [.key(kOpt, true, option), .key(kEsc, true, option), .key(kEsc, false, option)], "esc from B while A holds ⌥")
}
// One device's text, its keys sent without a modifier and its leaving let go of nothing another holds.
do {
    var mac = Mac(); let a = Conn(), b = Conn()
    mac.send([key(uLCmd, true, command)], from: a)
    mac.send([.text("x")] + bare(uLeft, 0), from: b)
    mac.leave(b)
    check(mac.keys.heldFlags == command && mac.down[kCmd] != nil, "A's ⌘ still down after B's text, key and leaving")
    let n = mac.log.count
    mac.send([.text("y")], from: a)
    expect(mac.since(n), [.key(kCmd, false, 0), .text], "then A's own text lets it go")
}
// A key another device holds down stays down when this one leaves.
do {
    var mac = Mac(); let a = Conn(), b = Conn()
    mac.send([key(uLCmd, true, command), key(uC, true, command)], from: a)
    mac.send([key(uEsc, true, 0)], from: b)
    let n = mac.log.count
    mac.leave(b)
    expect(mac.since(n), [.key(kEsc, false, command)], "B leaving while A holds ⌘C: only B's escape goes up")
    check(mac.keys.isDown(uC) && mac.keys.isDown(uLCmd), "A's C and ⌘ still down")
}
// Both press ⌘; the first to leave leaves the other's.
do {
    var mac = Mac(); let a = Conn(), b = Conn()
    mac.send([key(uLCmd, true, command)], from: a)
    mac.send([key(uLCmd, true, command)], from: b)
    mac.leave(a)
    check(mac.keys.heldFlags == command && mac.keys.isDown(uLCmd), "B's ⌘ outlives A")
    mac.leave(b)
    check(mac.table == 0 && mac.keys.heldFlags == 0 && !mac.keys.isDown(uLCmd), "and goes with B")
    clean(mac, "both pressing ⌘")
}
// A move: the session's next connection sends the ⌘ key's release; it goes up, and the old
// connection's leaving has nothing left to let go.
do {
    var mac = Mac(); let a = Conn(), a2 = Conn()
    mac.send([key(uLCmd, true, command)], from: a)
    mac.send([key(uLCmd, false, 0)], from: a2)
    mac.leave(a)
    expect(mac.log, [.key(kCmd, true, command), .key(kCmd, false, 0)], "⌘ down on one connection, up on the next")
}
// A key's up on the next connection, then the old one leaving: the key is up, nothing more goes out.
do {
    var mac = Mac(); let a = Conn(), a2 = Conn()
    mac.send([key(uLCmd, true, command), key(uC, true, command)], from: a)
    mac.send([key(uC, false, command), key(uLCmd, false, 0)], from: a2)
    check(!mac.keys.isDown(uC) && !mac.keys.isDown(uLCmd), "C and ⌘ are up")
    let n = mac.log.count
    mac.leave(a)
    expect(mac.since(n), [], "the old connection leaving after its keys came up on the new one")
}
// The old connection leaving first lets go of its ⌘; the next one's release then posts an up with nothing.
do {
    var mac = Mac(); let a = Conn(), a2 = Conn()
    mac.send([key(uLCmd, true, command)], from: a)
    mac.leave(a)
    mac.send([key(uLCmd, false, 0)] + tap, from: a2)
    expect(mac.log, [.key(kCmd, true, command), .key(kCmd, false, 0), .key(kCmd, false, 0), .pointer(0), .pointer(0), .pointer(0)],
           "⌘ let go by the old connection's leaving, then released by the new one")
    clean(mac, "a move")
}

// MARK: A trackpad gesture's shortcut (GestureChords, InputInjector.chord)

// Mission Control (the Mission Control key, fn): down with exactly its own flags, up with what the
// table held before it, nothing; the tap after is plain.
do {
    check(KeyStrokes.chord(virtualKey: 160, flags: fn, before: 0) == [KeyStroke(virtualKey: 160, down: true, flags: fn),
                                                                      KeyStroke(virtualKey: 160, down: false, flags: 0)],
          "the Mission Control key: down with fn, up with nothing")
    var mac = Mac(); let a = Conn()
    mac.gesture(160, fn)
    mac.send(tap, from: a)
    expect(mac.log, [.key(160, true, fn), .key(160, false, 0), .pointer(0), .pointer(0), .pointer(0)], "Mission Control, then a tap")
    clean(mac, "Mission Control")
}
// The Space on the right (⌃→ with fn) while a device holds ⌘: the shortcut exactly (no command: that
// would be another), and its up puts command back.
do {
    var mac = Mac(); let a = Conn()
    mac.send([key(uLCmd, true, command)], from: a)
    mac.gesture(124, control | fn)
    mac.send(tap, from: a)
    expect(mac.log, [.key(kCmd, true, command), .key(kRight, true, control | fn), .key(kRight, false, command),
                     .pointer(command), .pointer(command), .pointer(command)], "⌃→ while a device holds ⌘")
    clean(mac, "⌃→ while ⌘ is held")
}
// Between an older device's ⌘Space down and up: the gesture's up leaves command for the Space still
// down, and the Space's up then clears it.
do {
    var mac = Mac(); let a = Conn()
    mac.send([key(uSpace, true, command)], from: a)
    mac.gesture(103, fn)
    mac.send([key(uSpace, false, command)] + tap, from: a)
    expect(mac.log, [.key(kSpace, true, command), .key(103, true, fn), .key(103, false, command), .key(kSpace, false, 0),
                     .pointer(0), .pointer(0), .pointer(0)], "Show Desktop (F11) inside ⌘Space")
    clean(mac, "a gesture inside a shortcut")
}

// MARK: What is down

do {
    var keys = KeyStrokes(); let a = ObjectIdentifier(Conn())
    _ = keys.key(usage: uSpace, down: true, modifiers: command, from: a)
    check(keys.isDown(uSpace) && !keys.isDown(uEsc), "Space is down, escape is not")
    _ = keys.key(usage: uSpace, down: false, modifiers: command, from: a)
    check(!keys.isDown(uSpace), "Space is up")
    _ = keys.key(usage: uRCmd, down: true, modifiers: command, from: a)
    check(keys.isDown(uRCmd) && keys.heldFlags == command, "right ⌘ is down and holds command")
    _ = keys.key(usage: uRCmd, down: false, modifiers: 0, from: a)
    check(!keys.isDown(uRCmd) && keys.heldFlags == 0, "right ⌘ is up")
}

// MARK: The check after a key's up (KeyUpCheck, InputInjector.checkKeyModifiersLeft)
//
// A quarter of a second after an up whose down put a modifier in the table, the table is read again.
// The review found none armed for anything this device sends: its shortcut's key comes up while the
// modifier's own key is still down (so that up keeps ⌘), and a modifier key's own up was never
// checked. Every key's up is judged now, whichever path made it.

/// `events` from one device on a Mac that ignores `ignoring`, with the Mac's own keyboard holding
/// `own`: each check armed ("keycode: modifiers"), and each report, read right after the event that
/// armed it.
func upChecks(_ events: [InputEvent], ignoring: Mac.Ignore = .nothing, own: UInt64 = 0) -> (armed: [String], reported: [String]) {
    var mac = Mac(); mac.ignore = ignoring; mac.own = own
    let a = Conn()
    var armed: [String] = [], reported: [String] = []
    for e in events {
        mac.input(e, from: a)
        armed += mac.armed.map { "\($0.key): \(names($0.cleared))" }
        reported += mac.read().map { "\($0.key): \(names($0.left))" }
    }
    return (armed, reported)
}
/// The same for the check's report: on a Mac as the model says, nothing; on a Mac ignoring `ups`,
/// `want`.
func tripwire(_ events: [InputEvent], _ want: [String], ignoring ups: Mac.Ignore, _ what: String, line: Int = #line) {
    let fine = upChecks(events), bad = upChecks(events, ignoring: ups)
    check(fine.armed == want && fine.reported.isEmpty, "\(what): armed \(fine.armed), reported \(fine.reported) on a Mac as the model says; expected \(want) armed", line: line)
    check(bad.reported == want, "\(what) on a Mac ignoring \(ups): reported \(bad.reported), expected \(want)", line: line)
}

// This device's Spotlight key: ⌘'s key up is checked for command (Space's up keeps it: ⌘ is down).
tripwire(KeyChord.spotlight, ["55: command"], ignoring: .modifierUps, "this device's Spotlight key")
// The clipboard's ⌘V (paste right away): the same, V's up keeping command while ⌘ is down.
tripwire(KeyChord.paste, ["55: command"], ignoring: .modifierUps, "Paste right away's ⌘V")
// The key row's ⌘esc, a latched ⌘S on the software keyboard, and ⌃⇧→: each modifier key's up.
tripwire(KeyChord.press(uEsc, with: .command), ["55: command"], ignoring: .modifierUps, "the key row's ⌘esc")
tripwire(KeyChord.press(uS, with: .command), ["55: command"], ignoring: .modifierUps, "a latched ⌘S")
tripwire(KeyChord.press(uRight, with: [.control, .shift]), ["56: shift", "59: control"], ignoring: .modifierUps, "⌃⇧→")
// The trackpad's ⌘-click, and a drag that ends.
tripwire(aroundClick(command), ["55: command"], ignoring: .modifierUps, "the trackpad's ⌘-click")
tripwire(KeyChord.modifiersDown(.option) + [.pointer(.leftDown, x: 0.2, y: 0.2), .pointer(.move, x: 0.3, y: 0.3), .pointer(.leftUp, x: 0.3, y: 0.3)]
         + KeyChord.modifiersUp(.option), ["58: option"], ignoring: .modifierUps, "the trackpad's ⌥-drag")
// A hardware ⌘C (ForwardedKeys): C's up keeps command, ⌘'s up is checked.
do {
    var kb = Keyboard()
    tripwire(kb.press(uLCmd) + kb.press(uC) + kb.release(uC) + kb.release(uLCmd), ["55: command"], ignoring: .modifierUps, "a hardware ⌘C")
}
// An older device's shortcut, one key down and up: the key's up is checked, for what it carried
// (caps lock is no modifier a click or a scroll starts from).
tripwire(bare(uSpace, command), ["49: command"], ignoring: .keyUps, "an older device's Spotlight key")
tripwire(bare(uLeft, capsLock | option), ["123: option"], ignoring: .keyUps, "an older device's ⌥← with caps lock on")
// The ups KeyStrokes makes itself: a lost ⌘ release let go before text (whose characters, with no
// flags, then put the table back on any Mac), and a device that leaves.
for ignoring in [Mac.Ignore.nothing, .modifierUps] {
    let lost = upChecks([key(uLCmd, true, command), key(uC, true, command), key(uC, false, command), .text("x")], ignoring: ignoring)
    check(lost.armed == ["55: command"] && lost.reported.isEmpty, "a lost ⌘ release, then text, on a Mac ignoring \(ignoring): \(lost)")
}
do {
    for ignoring in [Mac.Ignore.nothing, .modifierUps] {
        var mac = Mac(); mac.ignore = ignoring; let a = Conn()
        mac.send([key(uLCtrl, true, control), key(uLCmd, true, control | command), .pointer(.leftDown, x: 0.5, y: 0.5)], from: a)
        mac.leave(a)
        let armed = mac.armed.map { "\($0.key): \(names($0.cleared))" }, reported = mac.read().map { "\($0.key): \(names($0.left))" }
        check(armed == ["55: command", "59: control"] && reported == (ignoring == .nothing ? [] : ["55: command", "59: control"]),
              "a device leaving mid-⌃⌘-drag on a Mac ignoring \(ignoring): armed \(armed), reported \(reported)")
    }
}
// Nothing to check: plain keys, and a key's up while its modifier's key is still down.
check(upChecks(bare(uReturn, 0) + bare(uLeft, 0) + [.text("ab")] + tap).armed.isEmpty, "plain keys and text arm nothing")
check(upChecks([key(uLCmd, true, command)] + bare(uC, command) + bare(uS, command)).armed.isEmpty, "⌘ held for ⌘C and ⌘S: nothing yet")
// The Mac's own ⌘ held since before the Spotlight key: its up leaves it, and no check says otherwise;
// also once an earlier check for command has been read (a read check is done with).
do {
    let own = upChecks(KeyChord.spotlight + bare(uSpace, command), own: command)
    check(own.armed.isEmpty && own.reported.isEmpty, "the Mac's own ⌘ held: armed \(own.armed), reported \(own.reported)")
    var mac = Mac(); let a = Conn()
    mac.send(KeyChord.spotlight, from: a)
    let first = mac.read()
    mac.own = command
    mac.send(KeyChord.spotlight, from: a)
    check(first.isEmpty && mac.armed.isEmpty && mac.read().isEmpty, "the Mac's own ⌘ pressed after a check was read: armed \(mac.armed)")
}
// A down while a check is unread finds its modifiers in the table: on a Mac that left them, they are
// no keyboard's, and the down's own up is checked for them. (⌃⇧ let go around a drag, and the right
// ⌃ pressed before the read: the drag's ups are read with ⌃ held again, then ⌃'s up alone.)
do {
    var mac = Mac(); mac.ignore = .modifierUps; let a = Conn()
    mac.send([key(uLCtrl, true, control), key(uLShift, true, control | shift), .pointer(.leftDown, x: 0.5, y: 0.5),
              .pointer(.leftUp, x: 0.5, y: 0.5), key(uLShift, false, control), key(uLCtrl, false, 0), key(uRCtrl, true, control)], from: a)
    let masked = mac.read()
    mac.send([key(uRCtrl, false, 0)], from: a)
    check(masked.isEmpty && mac.read().map { "\($0.key): \(names($0.left))" } == ["62: control"],
          "an up left control while right ⌃ went down before the read: its up reports it")
}
// Left and right ⌘: only the last up takes command out.
check(upChecks([key(uLCmd, true, command), key(uRCmd, true, command), key(uLCmd, false, command), key(uRCmd, false, 0)]).armed == ["54: command"],
      "left then right ⌘ up: \(upChecks([key(uLCmd, true, command), key(uRCmd, true, command), key(uLCmd, false, command), key(uRCmd, false, 0)]).armed)")
// Each down is checked once: a second up of the same key (a move's next connection releasing what the
// old one's leaving let go) arms nothing more, and a key another device presses after an older
// device left mid-shortcut starts afresh.
do {
    var mac = Mac(); let a = Conn(), a2 = Conn()
    mac.send([key(uLCmd, true, command)], from: a)
    mac.leave(a)
    mac.send([key(uLCmd, false, 0)], from: a2)
    check(mac.armed.map(\.key) == [55], "⌘ let go by a leaving connection, then released on the next: \(mac.armed)")
    var two = Mac(); let b = Conn(), c = Conn()
    two.send([key(uSpace, true, command)], from: b)
    two.leave(b)
    two.send(bare(uSpace, 0), from: c)
    check(two.armed.map { "\($0.key): \(names($0.cleared))" } == ["49: command"], "an older device leaving mid-⌘Space, then a plain Space: \(two.armed)")
}
// A modifier pressed again before the read, or held by another key down: not reported.
check(KeyUpCheck.left(command, table: command, posted: 0, held: 0) == command, "the read: command still set")
check(KeyUpCheck.left(command, table: command, posted: command, held: 0) == 0, "the read: command pressed again since")
check(KeyUpCheck.left(command, table: command, posted: 0, held: command) == 0, "the read: command held by a key down")
check(KeyUpCheck.left(command, table: command | shift, posted: 0, held: 0) == command, "the read: only what the up should have taken out")
check(KeyUpCheck.left(command | option, table: 0, posted: 0, held: 0) == 0, "the read: the table put back")
// A gesture's shortcut is checked its own way (#38), not here.
do {
    var mac = Mac()
    mac.gesture(124, control | fn)
    check(mac.armed.isEmpty, "a gesture arms no key check: \(mac.armed)")
}
// Before the review: only a key sent with a modifier (not a modifier's own key) was remembered at its
// down and judged at its up, with what the up carried. This device's paths armed nothing.
do {
    struct Before {
        var keys = KeyStrokes(); var chords: [UInt16: UInt64] = [:]; var armed = 0
        mutating func send(_ events: [InputEvent], from c: Conn) {
            for e in events {
                guard case .key(let u, let d, let m) = e, let strokes = keys.key(usage: u, down: d, modifiers: m, from: ObjectIdentifier(c)) else { continue }
                let chord = KeyStrokes.flags(fromDevice: m) & modifierBits
                if d, chord != 0, KeyStrokes.modifierKeys[u] == nil { chords[u] = chord }
                if !d, let carried = chords.removeValue(forKey: u), let up = strokes.last, carried & ~up.flags != 0 { armed += 1 }
            }
        }
    }
    var before = Before(); let a = Conn()
    before.send(KeyChord.spotlight + KeyChord.press(uEsc, with: .command) + aroundClick(command), from: a)
    check(before.armed == 0, "the rule before the review arms nothing for this device's keys (\(before.armed))")
    var now = Mac()
    now.send(KeyChord.spotlight + KeyChord.press(uEsc, with: .command) + aroundClick(command), from: a)
    check(now.armed.count == 3, "now each arms one: \(now.armed)")
}

// MARK: Input with nowhere to land (DroppedInput, StreamCoordinator)
//
// Nothing streams (between sources, or the stream stopped: the window closed under a drag), or a
// switch drops what was held for an activation: the coordinator drops the input but for the up of a
// key or a button the Mac has down, which InputInjector posts, a button's where the pointer is. Before
// the review a button's up was dropped there: the Mac's button stayed down, and InputInjector posted
// every later move as a drag.

/// InputInjector's buttons and keys as the coordinator reaches them, the input placed on a source or
/// with nowhere to land.
struct Glue {
    var keys = KeyStrokes()
    var left = false, right = false
    var log: [String] = []
    mutating func input(_ e: InputEvent, placed: Bool, from c: Conn) {
        guard placed || DroppedInput.stillGoes(e, keyDown: keys.isDown, leftDown: left, rightDown: right) else { return }
        let at = placed ? "" : " where the pointer is"
        switch e {
        case .pointer(.move, _, _): log.append(left ? "left drag" : right ? "right drag" : "move")
        case .pointer(.leftDown, _, _): left = true; log.append("left down")
        case .pointer(.leftUp, _, _): left = false; log.append("left up" + at)
        case .pointer(.rightDown, _, _): right = true; log.append("right down")
        case .pointer(.rightUp, _, _): right = false; log.append("right up" + at)
        case .key(let u, let d, let m):
            for s in keys.key(usage: u, down: d, modifiers: m, from: ObjectIdentifier(c)) ?? [] {
                log.append("key \(s.virtualKey) \(s.down ? "down" : "up") (\(names(s.flags)))")
            }
        case .text: log.append("text")
        case .scroll, .scrollGesture, .magnify, .rotate, .inputSource: log.append("scroll")
        case .specialKey: log.append("special key")
        // By its character: the keys an older Mac is sent for it (which key a layout has it on: Tests/checks/combination-keys).
        case .combination(let named, let held): for e in KeyChord.usPress(named, with: KeyModifiers(rawValue: held)) { input(e, placed: placed, from: c) }
        }
    }
    mutating func send(_ events: [InputEvent], placed: Bool, from c: Conn) { for e in events { input(e, placed: placed, from: c) } }
}
let move: InputEvent = .pointer(.move, x: 0.5, y: 0.5)
// A drag whose window closes: the moves with nowhere to land are dropped, the button's up goes where
// the pointer is, and on the next source a move is a move.
do {
    var g = Glue(); let a = Conn()
    g.send([.pointer(.leftDown, x: 0.5, y: 0.5), move], placed: true, from: a)
    g.send([move, .pointer(.leftUp, x: 0.6, y: 0.6)], placed: false, from: a)
    g.send([move], placed: true, from: a)
    check(g.log == ["left down", "left drag", "left up where the pointer is", "move"], "a drag whose window closed: \(g.log)")
}
// The right button alike, and one button's up says nothing of the other's.
do {
    var g = Glue(); let a = Conn()
    g.send([.pointer(.rightDown, x: 0.5, y: 0.5)], placed: true, from: a)
    g.send([.pointer(.leftUp, x: 0.5, y: 0.5), .pointer(.rightUp, x: 0.5, y: 0.5), .pointer(.rightUp, x: 0.5, y: 0.5)], placed: false, from: a)
    g.send([move], placed: true, from: a)
    check(g.log == ["right down", "right up where the pointer is", "move"], "a right drag cut off: \(g.log)")
}
// A switch drops what was held: a click held whole goes nowhere (its down never went), a key's up
// whose down went goes, and downs, moves, scrolls and text never do.
do {
    var g = Glue(); let a = Conn()
    g.send([key(uLCmd, true, command)], placed: true, from: a)
    g.send([.pointer(.leftDown, x: 0.5, y: 0.5), move, .pointer(.leftUp, x: 0.5, y: 0.5), key(uC, true, command), key(uC, false, command),
            key(uLCmd, false, 0), .text("x"), scroll, .scrollGesture(.ended, x: 0.5, y: 0.5), .pointer(.rightDown, x: 0.5, y: 0.5)],
           placed: false, from: a)
    check(g.log == ["key 55 down (command)", "key 55 up (none)"], "a switch's drop: \(g.log)")
    check(!g.left && !g.right && !g.keys.isDown(uLCmd) && !g.keys.isDown(uC), "nothing down after it")
}
// A stray up (nothing down) goes nowhere either.
check(!DroppedInput.stillGoes(.pointer(.leftUp, x: 0, y: 0), keyDown: { _ in false }, leftDown: false, rightDown: true)
      && !DroppedInput.stillGoes(.pointer(.rightUp, x: 0, y: 0), keyDown: { _ in false }, leftDown: true, rightDown: false)
      && !DroppedInput.stillGoes(key(uC, false, 0), keyDown: { _ in false }, leftDown: true, rightDown: true)
      && DroppedInput.stillGoes(key(uC, false, 0), keyDown: { $0 == uC }, leftDown: false, rightDown: false),
      "an up goes only for what is down")
// Random: a device's finger and keys, each event placed or not; whatever it does, once it has let go
// of everything nothing is down on the Mac, and a move while none of its buttons is down is a move.
do {
    var rng = Rng(state: 0x0D_0A7E)
    var bad = 0
    for run in 0..<2000 {
        var g = Glue(); let a = Conn()
        var finger: PointerAction? = nil       // the device's button down (leftDown or rightDown)
        var held: [UInt16] = []                 // the device's keys down
        var problem: String? = nil
        for _ in 0..<(10 + rng.below(40)) {
            let placed = rng.chance(60)
            var e: InputEvent
            switch rng.below(8) {
            case 0, 1:
                if let f = finger { e = .pointer(f == .leftDown ? .leftUp : .rightUp, x: 0.5, y: 0.5); finger = nil }
                else { finger = rng.chance(70) ? .leftDown : .rightDown; e = .pointer(finger!, x: 0.5, y: 0.5) }
            case 2, 3: e = move
            case 4, 5:
                let u = rng.pick([uLCmd, uLShift, uC, uEsc])
                if let i = held.firstIndex(of: u) { held.remove(at: i); e = key(u, false, 0) }
                else { held.append(u); e = key(u, true, u == uLCmd ? command : u == uLShift ? shift : 0) }
            case 6: e = .text("z")
            default: e = scroll
            }
            let n = g.log.count
            g.input(e, placed: placed, from: a)
            if placed, e == move, finger == nil, g.log.count > n, g.log.last != "move", problem == nil {
                problem = "a move with no button down went as \(g.log.last!)"
            }
        }
        // It lets go of everything, each up placed or not.
        if let f = finger { g.input(.pointer(f == .leftDown ? .leftUp : .rightUp, x: 0.5, y: 0.5), placed: rng.chance(50), from: a) }
        for u in held { g.input(key(u, false, 0), placed: rng.chance(50), from: a) }
        if problem == nil, g.left || g.right || !g.keys.down.isEmpty {
            problem = "after it let go: left \(g.left), right \(g.right), keys \(g.keys.down.keys.sorted())"
        }
        if let problem { bad += 1; if bad <= 3 { print("FAIL: nowhere-to-land run \(run): \(problem)") } }
    }
    check(bad == 0, "input with nowhere to land: \(bad) of 2000 runs left something down")
}

// MARK: A device the Mac no longer serves (RevokedInput: StreamServer, StreamCoordinator)
//
// Security scan finding 10: when the Mac's user removed a paired device (or turned Remote Access or
// internet access off, or Require pairing on), its input kept landing until its connection closed (the
// goodbye handed to the network, or 0.25 s), and the input held for it while an app came forward (up to
// 0.6 s) was replayed, even once it had left. Now StreamServer marks its session revoked as it says
// goodbye: the receive loop hands on only a key's or a button's up (`mayLetGo`), and the coordinator,
// told in the same queue turn, posts only the up of a key or a button that device pressed and the Mac
// still has down (`stillGoes`), a button's where the pointer is; the replay of the held input and a
// switch's drop of it judge a revoked device, and one that left while it waited, the same way, and
// neither posts their gestures' shortcuts. The model is that glue (a copy: StreamServer and
// StreamCoordinator are not compiled here), over InputInjector's keys and buttons with their owners; the
// oracle reads who holds what off the events posted, not off RevokedInput.

/// A device: a new connection's identifier, the connection kept for the whole run, so no two devices
/// ever share one (a connection let go of at once can hand its address to the next one made).
var devicesMade: [Conn] = []
func newDevice() -> ObjectIdentifier { let c = Conn(); devicesMade.append(c); return ObjectIdentifier(c) }

/// One event posted (or a gesture's shortcut) for a device: whether it lets go of something, and what
/// (a key by its Mac keycode, a button; else "pointer", "text", "scroll" or "chord").
struct Posted { let what: String; let device: ObjectIdentifier; let up: Bool; let thing: String }

/// InputInjector as the coordinator reaches it: its keys (KeyStrokes) and its buttons with the device
/// whose down of each went last, and every event posted.
struct Board {
    var keys = KeyStrokes()
    var leftOwner: ObjectIdentifier?, rightOwner: ObjectIdentifier?     // while the button is down
    var posted: [Posted] = []
    /// InputInjector.releasesWhatItHolds.
    func letsGo(_ e: InputEvent, from d: ObjectIdentifier) -> Bool {
        RevokedInput.stillGoes(e, from: d, keyOwner: { keys.down[$0] }, leftOwner: leftOwner, rightOwner: rightOwner)
    }
    /// InputInjector.isUpOfSomethingDown.
    func upOfSomethingDown(_ e: InputEvent) -> Bool {
        DroppedInput.stillGoes(e, keyDown: keys.isDown, leftDown: leftOwner != nil, rightDown: rightOwner != nil)
    }
    /// The ups of what `d` holds down: its keys, its buttons.
    func ups(of d: ObjectIdentifier) -> [InputEvent] {
        keys.down.filter { $0.value == d }.keys.sorted().map { key($0, false, 0) }
            + (leftOwner == d ? [.pointer(.leftUp, x: 0.4, y: 0.4)] : []) + (rightOwner == d ? [.pointer(.rightUp, x: 0.4, y: 0.4)] : [])
    }
    mutating func post(_ s: KeyStroke, for d: ObjectIdentifier) {
        posted.append(Posted(what: "key \(s.virtualKey) \(s.down ? "down" : "up") (\(names(s.flags)))", device: d, up: !s.down,
                             thing: "key \(s.virtualKey)"))
    }
    mutating func apply(_ e: InputEvent, from d: ObjectIdentifier, placed: Bool = true) {
        let at = placed ? "" : " where the pointer is"
        switch e {
        case .pointer(.move, _, _):
            posted.append(Posted(what: leftOwner != nil ? "left drag" : rightOwner != nil ? "right drag" : "move", device: d, up: false, thing: "pointer"))
        case .pointer(.leftDown, _, _): leftOwner = d; posted.append(Posted(what: "left down", device: d, up: false, thing: "left"))
        case .pointer(.leftUp, _, _): leftOwner = nil; posted.append(Posted(what: "left up" + at, device: d, up: true, thing: "left"))
        case .pointer(.rightDown, _, _): rightOwner = d; posted.append(Posted(what: "right down", device: d, up: false, thing: "right"))
        case .pointer(.rightUp, _, _): rightOwner = nil; posted.append(Posted(what: "right up" + at, device: d, up: true, thing: "right"))
        case .key(let u, let down, let m):
            for s in keys.key(usage: u, down: down, modifiers: m, from: d) ?? [] { post(s, for: d) }
        case .text:
            for s in keys.text(from: d) { post(s, for: d) }
            posted.append(Posted(what: "text", device: d, up: false, thing: "text"))
        case .scroll, .scrollGesture, .magnify, .rotate, .inputSource: posted.append(Posted(what: "scroll", device: d, up: false, thing: "scroll"))
        case .specialKey: posted.append(Posted(what: "special key", device: d, up: false, thing: "special key"))
        // By its character: the keys an older Mac is sent for it (which key a layout has it on: Tests/checks/combination-keys).
        case .combination(let named, let held): for e in KeyChord.usPress(named, with: KeyModifiers(rawValue: held)) { apply(e, from: d, placed: placed) }
        }
    }
    /// A gesture's shortcut (InputInjector.chord): none of a device's keys, down and up at once.
    mutating func chord(for d: ObjectIdentifier) { posted.append(Posted(what: "chord", device: d, up: false, thing: "chord")) }
    /// A device left (the coordinator's onClientDisconnected): its keys go up, and a button it holds
    /// when the Mac no longer served it (InputInjector.releaseKeys, RevokedInput.buttonsLetGo), where the
    /// pointer is.
    var buttonsLetGo = 0
    mutating func leave(_ d: ObjectIdentifier, revoked: Bool = false) {
        for s in keys.release(d) { post(s, for: d) }
        for a in RevokedInput.buttonsLetGo(by: d, revoked: revoked, leftOwner: leftOwner, rightOwner: rightOwner) {
            apply(.pointer(a, x: 0.4, y: 0.4), from: d, placed: false); buttonsLetGo += 1
        }
    }
}

/// What waits in the coordinator's hold for an activation: a device's input, or a gesture's shortcut.
enum HeldItem { case input(InputEvent, ObjectIdentifier), chord(ObjectIdentifier) }

/// StreamServer's receive loop and StreamCoordinator's handling, hold, replay and a switch's drop, around
/// RevokedInput (`fixed`), or as they were before it. What the receive loop hands on waits for the main
/// actor in order (`inbox`: a Task each), and so does the server's mark of a device it cut off, behind what
/// it had already handed on. The Mac decides to cut a device off on the main actor (RemoteAccess), and
/// since the review of PR #254 the coordinator marks it there and then (`marksAtDecision`, `onCutOff`): every
/// session of its key the coordinator has registered. A session the door admits waits for the main actor to
/// be registered (`admitLate`, `unregistered`), ahead of its messages; one admitted while the Mac decided
/// registers only behind the decision, and since the resumed review it is cut off as it registers
/// (`checksAtRegistration`, RemoteAccess.stillServes: its key was cut, `cutKeys`). Sessions share a key
/// through `keyOf` (a move's second connection, or one a device opens when it sees the removal coming).
struct Host {
    let fixed: Bool
    var marksAtDecision = true
    var checksAtRegistration = true
    enum Job { case input(InputEvent, ObjectIdentifier), gesture(ObjectIdentifier), mark(ObjectIdentifier), register(ObjectIdentifier) }
    var inbox: [Job] = []
    var unregistered: Set<ObjectIdentifier> = []  // admitted by the server, its registration still waiting
    var keyOf: [ObjectIdentifier: ObjectIdentifier] = [:]   // a session's key, by default its own
    var cutKeys: Set<ObjectIdentifier> = []       // keys a decision cut off (the trust as it is now)
    var board = Board()
    var connected: Set<ObjectIdentifier> = []
    var marked: Set<ObjectIdentifier> = []        // StreamServer: Client.revoked
    var revoked: Set<ObjectIdentifier> = []       // StreamCoordinator.revoked
    var holding = false                            // an activation's hold (holdUntil not passed yet)
    var held: [HeldItem] = []
    var leftWhileHeld: [(device: ObjectIdentifier, revoked: Bool)] = []
    var dropped: [ObjectIdentifier: Int] = [:]     // in.revoked, by device
    init(fixed: Bool) { self.fixed = fixed }

    mutating func drop(_ d: ObjectIdentifier) { dropped[d, default: 0] += 1 }
    /// A device's input read off its connection (the receive loop), then handled (the coordinator), the
    /// main actor free.
    mutating func receive(_ e: InputEvent, from d: ObjectIdentifier) { read(e, from: d); drain() }
    /// A device's gesture (kind 28): its shortcut, behind what is held.
    mutating func gesture(from d: ObjectIdentifier) { readGesture(from: d); drain() }
    /// Read off its connection (the network queue): dropped there once the server has marked the device,
    /// but a key's or a button's up; else it waits for the main actor.
    mutating func read(_ e: InputEvent, from d: ObjectIdentifier) {
        guard connected.contains(d) else { return }                      // its connection has closed
        if fixed, marked.contains(d), !RevokedInput.mayLetGo(e) { drop(d); return }
        inbox.append(.input(e, d))
    }
    mutating func readGesture(from d: ObjectIdentifier) {
        guard connected.contains(d) else { return }
        if fixed, marked.contains(d) { drop(d); return }
        inbox.append(.gesture(d))
    }
    /// The main actor gets to what waits for it, in order (StreamCoordinator.handle, clientRevoked).
    mutating func drain() {
        while !inbox.isEmpty {
            switch inbox.removeFirst() {
            case .input(let e, let d):
                if fixed, revoked.contains(d) {
                    if board.letsGo(e, from: d) { deliver(.input(e, d), placed: false) } else { drop(d) }
                } else {
                    deliver(.input(e, d))
                }
            case .gesture(let d):
                if fixed, revoked.contains(d) { drop(d) } else { deliver(.chord(d)) }
            case .mark(let d):
                if fixed, connected.contains(d) { revoked.insert(d) }   // ignored once it has left (no route)
            case .register(let d):
                unregistered.remove(d)
                if fixed, checksAtRegistration, cutKeys.contains(key(d)) { revoked.insert(d) }
            }
        }
    }
    mutating func deliver(_ item: HeldItem, placed: Bool = true) {
        if holding || !held.isEmpty { held.append(item); return }
        switch item {
        case .input(let e, let d): board.apply(e, from: d, placed: placed)
        case .chord(let d): board.chord(for: d)
        }
    }
    func gone(_ d: ObjectIdentifier) -> Bool { fixed && (revoked.contains(d) || leftWhileHeld.contains { $0.device == d }) }
    /// The app came up, or the 0.6 s ran out (releaseHeldInput): what was held goes in order, a gone
    /// device's only as the up of what it holds and none of its shortcuts; then the keys of the devices
    /// that left meanwhile.
    mutating func replay() {
        drain()                                                          // what was read before it comes first
        holding = false
        let h = held; held = []
        for item in h {
            switch item {
            case .input(let e, let d):
                if !gone(d) { board.apply(e, from: d) }
                else if board.letsGo(e, from: d) { board.apply(e, from: d, placed: false) }
                else { drop(d) }
            case .chord(let d):
                if gone(d) { drop(d) } else { board.chord(for: d) }
            }
        }
        releaseLeft()
    }
    /// A switch drops what was held (StreamCoordinator.select): only the up of a key or a button the Mac
    /// has down goes (DroppedInput), a gone device's only if it holds it (RevokedInput), where the
    /// pointer is; a shortcut unless its device is gone; then the keys of the devices that left meanwhile.
    mutating func switchDrop() {
        drain()
        holding = false
        let h = held; held = []
        for item in h {
            switch item {
            case .input(let e, let d):
                if gone(d) ? board.letsGo(e, from: d) : board.upOfSomethingDown(e) { board.apply(e, from: d, placed: false) }
            case .chord(let d):
                if gone(d) { drop(d) } else { board.chord(for: d) }
            }
        }
        releaseLeft()
    }
    mutating func releaseLeft() { let left = leftWhileHeld; leftWhileHeld = []; for l in left { board.leave(l.device, revoked: l.revoked) } }
    /// The Mac cuts the device off, deciding on the main actor (RemoteAccess): the coordinator marks it there
    /// and then (`onCutOff`, since the review); the server marks its session as it says goodbye
    /// (closeSessions), and that mark reaches the coordinator behind what the receive loop had already
    /// handed on, but before anything it hands on later (`onClientRevoked`).
    mutating func revoke(_ d: ObjectIdentifier) {
        guard connected.contains(d) else { return }
        let k = key(d)
        cutKeys.insert(k)
        for c in connected.sorted() where key(c) == k {
            if fixed, marksAtDecision, !unregistered.contains(c) { revoked.insert(c) }   // the coordinator's routes
            marked.insert(c)                                                            // the server's clients
            inbox.append(.mark(c))
        }
    }
    func key(_ d: ObjectIdentifier) -> ObjectIdentifier { keyOf[d] ?? d }
    /// A session the server admits now (another connection of `as`'s key): its registration waits for the
    /// main actor, ahead of anything it sends.
    mutating func admitLate(_ d: ObjectIdentifier, as k: ObjectIdentifier) {
        connected.insert(d); keyOf[d] = key(k); unregistered.insert(d); inbox.append(.register(d))
    }
    /// Its connection closes (the goodbye handed to the network, or 0.25 s): onClientDisconnected, behind
    /// what was read before it.
    mutating func leave(_ d: ObjectIdentifier) {
        drain()
        guard connected.remove(d) != nil else { return }
        marked.remove(d)
        let cut = fixed && revoked.contains(d)        // read before it is forgotten, as the coordinator does
        if holding || !held.isEmpty { leftWhileHeld.append((d, cut)) } else { board.leave(d, revoked: cut) }
        revoked.remove(d)
    }
}

/// Who holds each key (by its keycode) and each button down, by the events posted alone: the device
/// whose down of it was posted last, until its up.
func owners(_ posted: ArraySlice<Posted>) -> [String: ObjectIdentifier] {
    var owner: [String: ObjectIdentifier] = [:]
    for p in posted where p.thing.hasPrefix("key") || p.thing == "left" || p.thing == "right" { owner[p.thing] = p.up ? nil : p.device }
    return owner
}
/// What was posted for `d` from `from` on: each must let go of something `d` held down then, by the
/// posted events alone. Nil when each does; else the first that does not.
func onlyLetsGo(_ posted: [Posted], of d: ObjectIdentifier, from: Int) -> String? {
    var owner: [String: ObjectIdentifier] = [:]
    for (i, p) in posted.enumerated() {
        if i >= from, p.device == d, !(p.up && owner[p.thing] == d) {
            return "\(p.what) at \(i), " + (p.up ? "which it did not hold down" : "not an up")
        }
        if p.thing.hasPrefix("key") || p.thing == "left" || p.thing == "right" { owner[p.thing] = p.up ? nil : p.device }
    }
    return nil
}
/// What a device's key or button up lets go of, as `owners` names it; nil for any other input.
func thing(_ e: InputEvent) -> String? {
    switch e {
    case .key(let u, false, _): return KeyStrokes.virtualKeys[u].map { "key \($0)" }
    case .pointer(.leftUp, _, _): return "left"
    case .pointer(.rightUp, _, _): return "right"
    default: return nil
    }
}
func whats(_ posted: [Posted], from: Int, of d: ObjectIdentifier? = nil) -> [String] {
    posted[from...].filter { d == nil || $0.device == d! }.map(\.what)
}

// What the receive loop hands on: a key's or a button's up, nothing else.
check(RevokedInput.mayLetGo(key(uC, false, 0)) && RevokedInput.mayLetGo(key(uLCmd, false, command))
      && RevokedInput.mayLetGo(.pointer(.leftUp, x: 0.5, y: 0.5)) && RevokedInput.mayLetGo(.pointer(.rightUp, x: 0.5, y: 0.5)),
      "a key's up and a button's up go on to the coordinator")
check(!RevokedInput.mayLetGo(key(uC, true, 0)) && !RevokedInput.mayLetGo(key(uLCmd, true, command))
      && !RevokedInput.mayLetGo(.pointer(.leftDown, x: 0.5, y: 0.5)) && !RevokedInput.mayLetGo(.pointer(.rightDown, x: 0.5, y: 0.5))
      && !RevokedInput.mayLetGo(.pointer(.move, x: 0.5, y: 0.5)) && !RevokedInput.mayLetGo(.text("x"))
      && !RevokedInput.mayLetGo(scroll) && !RevokedInput.mayLetGo(.scrollGesture(.began, x: 0.5, y: 0.5))
      && !RevokedInput.mayLetGo(.scrollGesture(.ended, x: 0.5, y: 0.5)) && !RevokedInput.mayLetGo(.scrollGesture(.momentumEnded, x: 0.5, y: 0.5)),
      "downs, moves, text, scrolls and a scroll gesture's phases go no further")
// What the coordinator posts of it: the up of what that device pressed and the Mac has down.
do {
    let a = newDevice(), b = newDevice()
    check(a != b, "two devices, two identifiers")
    let holders: [UInt16: ObjectIdentifier] = [uC: a, uLShift: b]
    let goes = { (e: InputEvent, l: ObjectIdentifier?, r: ObjectIdentifier?) in
        RevokedInput.stillGoes(e, from: a, keyOwner: { holders[$0] }, leftOwner: l, rightOwner: r)
    }
    check(goes(key(uC, false, 0), nil, nil) && goes(key(uC, false, command), nil, nil), "the up of a key it pressed goes")
    check(!goes(key(uLShift, false, 0), nil, nil), "the up of a key another device pressed last does not")
    check(!goes(key(uS, false, 0), nil, nil), "the up of a key that is not down does not")
    check(!goes(key(uC, true, 0), nil, nil) && !goes(key(uS, true, 0), nil, nil), "a key's down never goes")
    check(goes(.pointer(.leftUp, x: 0, y: 0), a, nil) && !goes(.pointer(.leftUp, x: 0, y: 0), b, nil)
          && !goes(.pointer(.leftUp, x: 0, y: 0), nil, a), "the left button's up: only while it pressed it, the right's owner says nothing")
    check(goes(.pointer(.rightUp, x: 0, y: 0), nil, a) && !goes(.pointer(.rightUp, x: 0, y: 0), nil, b)
          && !goes(.pointer(.rightUp, x: 0, y: 0), a, nil), "the right button's up likewise")
    check(!goes(.pointer(.leftDown, x: 0, y: 0), a, a) && !goes(.pointer(.move, x: 0, y: 0), a, a) && !goes(.text("x"), a, a)
          && !goes(scroll, a, a) && !goes(.scrollGesture(.ended, x: 0, y: 0), a, a),
          "downs, moves, text and scrolls never go, whatever it holds")
}
// Removed while it holds C, beside a device holding shift: what it sends until its connection closes
// lands not at all, but C's up (with B's shift, which it leaves down), and its leaving lets go of
// nothing more.
do {
    var h = Host(fixed: true); let A = newDevice(), B = newDevice()
    h.connected = [A, B]
    h.receive(key(uLShift, true, shift), from: B)
    h.receive(key(uC, true, 0), from: A)
    h.receive(move, from: A)
    let mark = h.board.posted.count
    h.revoke(A)
    for e in [move, .pointer(.leftDown, x: 0.2, y: 0.2), .pointer(.move, x: 0.3, y: 0.3), .pointer(.leftUp, x: 0.3, y: 0.3), .text("rm -rf"),
              key(uS, true, command), key(uS, false, command), scroll, key(uLShift, false, 0), key(uC, false, 0), key(uC, false, 0)] as [InputEvent] {
        h.receive(e, from: A)
    }
    h.gesture(from: A)
    h.leave(A)
    check(whats(h.board.posted, from: mark) == ["key 8 up (shift)"], "a removed device's input until it left: \(whats(h.board.posted, from: mark))")
    check(h.board.keys.down == [uLShift: B], "the other device still holds shift: \(h.board.keys.down)")
    check(h.dropped[A] == 11, "the rest dropped and counted: \(h.dropped[A] ?? 0)")
    // As it was before (no mark, no revoked set): all of it landed, the other's shift let go of by it.
    var old = Host(fixed: false); old.connected = [A, B]
    old.receive(key(uLShift, true, shift), from: B); old.receive(key(uC, true, 0), from: A)
    let oldMark = old.board.posted.count
    old.revoke(A)
    for e in [move, .pointer(.leftDown, x: 0.2, y: 0.2), .text("rm -rf"), key(uLShift, false, 0)] as [InputEvent] { old.receive(e, from: A) }
    old.gesture(from: A)
    check(whats(old.board.posted, from: oldMark) == ["move", "left down", "text", "key 56 up (none)", "chord"],
          "before the fix all of it landed: \(whats(old.board.posted, from: oldMark))")
}
// Its button: the up of a drag it began goes, where the pointer is; once another device pressed the
// button, its up does not (that device lets go of it); a down after the removal never went, so its up
// has nothing to let go of.
do {
    var h = Host(fixed: true); let A = newDevice(), B = newDevice()
    h.connected = [A, B]
    h.receive(.pointer(.leftDown, x: 0.5, y: 0.5), from: A)
    var mark = h.board.posted.count
    h.revoke(A)
    h.receive(.pointer(.move, x: 0.6, y: 0.6), from: A)
    h.receive(.pointer(.leftUp, x: 0.6, y: 0.6), from: A)
    check(whats(h.board.posted, from: mark) == ["left up where the pointer is"], "a removed device's drag: \(whats(h.board.posted, from: mark))")
    h.leave(A)
    let C = newDevice(); h.connected.insert(C)
    h.receive(.pointer(.rightDown, x: 0.5, y: 0.5), from: C)
    h.receive(.pointer(.rightDown, x: 0.5, y: 0.5), from: B)
    mark = h.board.posted.count
    h.revoke(C)
    h.receive(.pointer(.rightUp, x: 0.5, y: 0.5), from: C)
    h.receive(.pointer(.leftDown, x: 0.5, y: 0.5), from: C)
    h.receive(.pointer(.leftUp, x: 0.5, y: 0.5), from: C)
    check(whats(h.board.posted, from: mark).isEmpty && h.board.rightOwner == B,
          "its up of a button another device pressed since, and of one it pressed after the removal: \(whats(h.board.posted, from: mark))")
    h.receive(.pointer(.rightUp, x: 0.5, y: 0.5), from: B)
    check(h.board.rightOwner == nil, "the other device lets go of it")
}
// Removed while it holds a button, and gone before it lets go (its user dragging when the Mac's user clicked
// Remove, its connection closed first): the button goes up as it leaves, where the pointer is, so another
// device's next move is a move, not a drag (the review of PR #254: before it, the button stayed down until
// the host's end). Only its own; after its held input when it leaves while input is held; and a device that
// leaves unremoved keeps its button down, as before (its session may go on over a move's connection, whose
// up lets go of it).
do {
    var h = Host(fixed: true); let A = newDevice(), B = newDevice()
    h.connected = [A, B]
    h.receive(.pointer(.leftDown, x: 0.5, y: 0.5), from: A)
    h.revoke(A)
    h.receive(.pointer(.move, x: 0.6, y: 0.6), from: A)
    var mark = h.board.posted.count
    h.leave(A)
    h.receive(move, from: B)
    check(whats(h.board.posted, from: mark) == ["left up where the pointer is", "move"],
          "a removed device's drag cut off: its button up as it left, the other's next move a move: \(whats(h.board.posted, from: mark))")
    // As the branch had it before the review: nothing let go of but its keys, and the other's move a drag.
    var pr = Board(); let P = newDevice(), Q = newDevice()
    pr.apply(.pointer(.leftDown, x: 0.5, y: 0.5), from: P)
    pr.leave(P, revoked: false)
    let prMark = pr.posted.count
    pr.apply(move, from: Q)
    check(pr.leftOwner == P && whats(pr.posted, from: prMark) == ["left drag"],
          "before the review its button stayed down and the next move dragged: \(whats(pr.posted, from: prMark))")
    // Its right button, while B holds the left: only its own goes up.
    let C = newDevice(); h.connected.insert(C)
    h.receive(.pointer(.leftDown, x: 0.5, y: 0.5), from: B)
    h.receive(.pointer(.rightDown, x: 0.5, y: 0.5), from: C)
    h.revoke(C)
    mark = h.board.posted.count
    h.leave(C)
    check(whats(h.board.posted, from: mark) == ["right up where the pointer is"] && h.board.leftOwner == B,
          "a removed device lets go of its own button as it leaves, never another's: \(whats(h.board.posted, from: mark))")
    // Removed and gone while input is held: its held move dropped, its button up after the replay.
    let E = newDevice(); h.connected.insert(E)
    h.receive(.pointer(.leftUp, x: 0.5, y: 0.5), from: B)
    h.receive(.pointer(.leftDown, x: 0.5, y: 0.5), from: E)
    h.holding = true
    h.receive(.pointer(.move, x: 0.7, y: 0.7), from: E)
    h.revoke(E)
    h.leave(E)
    mark = h.board.posted.count
    h.replay()
    check(whats(h.board.posted, from: mark) == ["left up where the pointer is"] && h.board.leftOwner == nil,
          "removed and gone while its input was held: its button up after the replay: \(whats(h.board.posted, from: mark))")
    // Not removed: a device that leaves keeps its button down here; HeldButtons (below) says for how long.
    let F = newDevice(); h.connected.insert(F)
    h.receive(.pointer(.rightDown, x: 0.5, y: 0.5), from: F)
    mark = h.board.posted.count
    h.leave(F)
    check(whats(h.board.posted, from: mark).isEmpty && h.board.rightOwner == F, "RevokedInput lets go of no button of a device that leaves unremoved")
    check(RevokedInput.buttonsLetGo(by: F, revoked: true, leftOwner: F, rightOwner: F) == [.leftUp, .rightUp]
          && RevokedInput.buttonsLetGo(by: F, revoked: true, leftOwner: nil, rightOwner: nil).isEmpty
          && RevokedInput.buttonsLetGo(by: F, revoked: false, leftOwner: F, rightOwner: F).isEmpty
          && RevokedInput.buttonsLetGo(by: F, revoked: true, leftOwner: A, rightOwner: B).isEmpty,
          "buttonsLetGo: both of a removed device's own buttons, none of another's, none when not removed")
}
// Input held for an activation: removed while it waited, the device's held input and its gesture go no
// further but the up of a key it pressed before; another device's held input goes as it would.
do {
    var h = Host(fixed: true); let A = newDevice(), B = newDevice()
    h.connected = [A, B]
    h.receive(key(uLCmd, true, command), from: A)
    h.holding = true
    for e in [.pointer(.leftDown, x: 0.5, y: 0.5), .pointer(.leftUp, x: 0.5, y: 0.5), key(uS, true, command), key(uS, false, command),
              key(uLCmd, false, 0), .text("x")] as [InputEvent] {
        h.receive(e, from: A)
    }
    h.gesture(from: A)
    h.receive(move, from: B); h.receive(key(uC, true, 0), from: B); h.receive(key(uC, false, 0), from: B); h.gesture(from: B)
    let mark = h.board.posted.count
    h.revoke(A)
    h.receive(move, from: A)
    h.replay()
    check(whats(h.board.posted, from: mark, of: A) == ["key 55 up (none)"], "a removed device's held input: \(whats(h.board.posted, from: mark, of: A))")
    check(whats(h.board.posted, from: mark, of: B) == ["move", "key 8 down (none)", "key 8 up (none)", "chord"],
          "the other device's held input: \(whats(h.board.posted, from: mark, of: B))")
    h.leave(A)
    check(h.board.keys.down.isEmpty, "nothing down after it left: \(h.board.keys.down)")
}
// The same hold dropped by a switch (the stream moved to another source meanwhile): a removed device's
// own ups still go, where the pointer is (its command with B's shift, which B lets go of after it in the
// hold), and nothing else of it; another device's up of a key the Mac has down goes as before, its
// gesture too.
do {
    var h = Host(fixed: true); let A = newDevice(), B = newDevice()
    h.connected = [A, B]
    h.receive(key(uLCmd, true, command), from: A); h.receive(.pointer(.leftDown, x: 0.5, y: 0.5), from: A)
    h.receive(key(uLShift, true, shift), from: B)
    h.holding = true
    for e in [.pointer(.move, x: 0.6, y: 0.6), .pointer(.leftUp, x: 0.6, y: 0.6), key(uS, true, command), key(uLCmd, false, 0)] as [InputEvent] {
        h.receive(e, from: A)
    }
    h.gesture(from: A)
    h.receive(key(uLShift, false, 0), from: B); h.gesture(from: B)
    let mark = h.board.posted.count
    h.revoke(A)
    h.switchDrop()
    check(whats(h.board.posted, from: mark, of: A) == ["left up where the pointer is", "key 55 up (shift)"],
          "a removed device's held input at a switch: \(whats(h.board.posted, from: mark, of: A))")
    check(whats(h.board.posted, from: mark, of: B) == ["key 56 up (none)", "chord"], "the other device's at the switch: \(whats(h.board.posted, from: mark, of: B))")
    check(h.board.keys.down.isEmpty && h.board.leftOwner == nil, "nothing down after the switch")
}
// A device that left while its input was held (its pairing never removed: a lost connection, Direct
// Wireless turned off): its held downs and clicks never land after it left; the up of a key it pressed
// before goes, then its other keys are let go, as before.
do {
    var h = Host(fixed: true); let A = newDevice()
    h.connected = [A]
    h.receive(key(uLShift, true, shift), from: A)
    h.receive(key(uC, true, shift), from: A)
    h.holding = true
    for e in [.pointer(.leftDown, x: 0.5, y: 0.5), key(uS, true, shift), key(uC, false, shift)] as [InputEvent] { h.receive(e, from: A) }
    let mark = h.board.posted.count
    h.leave(A)
    h.replay()
    check(whats(h.board.posted, from: mark) == ["key 8 up (shift)", "key 56 up (none)"], "a departed device's held input: \(whats(h.board.posted, from: mark))")
    check(h.board.leftOwner == nil && h.board.keys.down.isEmpty, "nothing of it down")
    var old = Host(fixed: false); old.connected = [A]
    old.holding = true
    old.receive(.pointer(.leftDown, x: 0.5, y: 0.5), from: A)
    old.leave(A); old.replay()
    check(old.board.leftOwner == A, "before the fix its held click's down landed after it left, and the button stayed down")
}
// The Mac decides to remove a device (RemoteAccess, on the main actor) while messages of it wait for the
// main actor: read off the network while the Mac saved the change (the keychain's write; with a locked login
// keychain, while its prompt showed). The review of PR #254: the decision marks the device at once
// (`onCutOff`), so none of them lands but the up of a key it holds; marked only by the server, which says
// goodbye after the decision, the coordinator learned it behind them, and they all landed after it.
do {
    for atDecision in [true, false] {
        var h = Host(fixed: true); h.marksAtDecision = atDecision
        let A = newDevice(); h.connected = [A]
        h.receive(key(uC, true, 0), from: A)
        h.read(move, from: A); h.read(key(uS, true, 0), from: A); h.read(.text("x"), from: A); h.readGesture(from: A)
        h.read(key(uC, false, 0), from: A)
        let mark = h.board.posted.count
        h.revoke(A)
        h.read(.pointer(.leftDown, x: 0.5, y: 0.5), from: A)      // after the server's mark: dropped at the receive loop
        h.drain()
        let got = whats(h.board.posted, from: mark)
        if atDecision {
            check(got == ["key 8 up (none)"], "decided while its input waited: only the up of the key it held: \(got)")
            check(h.dropped[A] == 5, "what waited dropped and counted, and what came after the server's mark: \(h.dropped[A] ?? 0)")
        } else {
            check(got == ["move", "key 1 down (none)", "text", "chord", "key 8 up (none)"],
                  "marked only by the server (before the review), what waited landed after the decision: \(got)")
        }
    }
}
// A second connection of the device's key (a move's, or one a device opens when it sees the removal coming),
// admitted while the Mac decided: its registration waits on the main actor behind that decision, which cannot
// name it (the resumed review of PR #254). Cut off as it registers (RemoteAccess.stillServes), nothing it sent
// lands; registered unmarked, what it sent while the Mac saved the change landed after the decision, until the
// server's mark.
do {
    for atRegistration in [true, false] {
        var h = Host(fixed: true); h.checksAtRegistration = atRegistration
        let A = newDevice(); h.connected = [A]
        h.receive(key(uC, true, 0), from: A)                                 // A holds C
        let A2 = newDevice(); h.admitLate(A2, as: A)                          // while the Mac decides
        h.read(move, from: A2); h.read(key(uS, true, 0), from: A2); h.read(.pointer(.leftDown, x: 0.5, y: 0.5), from: A2)
        h.read(.text("x"), from: A2); h.readGesture(from: A2)
        let mark = h.board.posted.count
        h.revoke(A)                                                           // the decision: A marked, A2 not yet registered
        h.read(key(uS, false, 0), from: A2); h.read(.pointer(.leftUp, x: 0.5, y: 0.5), from: A2)   // after the server's mark
        h.drain()
        let got = whats(h.board.posted, from: mark)
        if atRegistration {
            check(got.isEmpty, "a connection admitted while the Mac decided, cut off as it registers: nothing of it lands: \(got)")
            check(h.dropped[A2] == 7, "its input dropped and counted: \(h.dropped[A2] ?? 0)")
        } else {
            check(got == ["move", "key 1 down (none)", "left down", "text", "chord", "key 1 up (none)", "left up where the pointer is"],
                  "registered unmarked (the review's branch), what it sent while the Mac decided landed after the decision: \(got)")
        }
        h.leave(A); h.leave(A2)
        check(h.board.keys.down.isEmpty && h.board.leftOwner == nil, "nothing of either down once both left")
    }
}
// Random sessions: A, removed at a random moment and gone a few events later (its connection closed),
// B alongside, C leaving at a random moment, holds for activations coming and going, each ended by the
// app coming up or by a switch; spells in which the main actor is busy and what is read waits for it, one
// of them ending with the Mac's decision to remove A (its keychain write); each sends downs, ups (its own,
// strays, and another's), moves, text, scrolls and gestures, and A, once removed, often the up of
// something it holds. In half the sessions a second connection of A's key (A2: a move's, or one a device
// opens when it sees the removal coming) is admitted as that spell begins, so it registers only behind the
// decision, and sends as A does. From the decision on nothing lands for A or A2 but the up of something each
// holds down by the posted events; the same for C's held input once it has left; A's own up of what it holds
// goes at once while nothing is held or waits; nothing of B's is dropped; once A, A2 and C have left, no key
// of theirs is down, and no button of A's or A2's. Without the check at registration (the review's branch),
// A2's input lands after the decision in many of the sessions that have it; marked only by the server (the
// branch before its review), A's input read while the Mac decided lands after the decision in many sessions;
// as the glue was before the fix, most sessions land A's input after its removal.
do {
    var rng = Rng(state: 0x0010_EE0E)
    var bad = 0, oldLanded = 0, serverMarkLanded = 0, lateLanded = 0, ownUps = 0, removed = 0, buttonsAtLeaving = 0, waited = 0
    var lateAtReview = 0, lateWithoutCheck = 0
    let things: [UInt16] = [uLCmd, uLShift, uLCtrl, uC, uS, uEsc]
    for (fixed, atDecision, atRegistration) in [(true, true, true), (true, true, false), (true, false, false), (false, false, false)] {
        for run in 0..<3000 {
            var h = Host(fixed: fixed); h.marksAtDecision = atDecision; h.checksAtRegistration = atRegistration
            let review = fixed && atDecision && atRegistration
            let A = newDevice(), B = newDevice(), C = newDevice()
            h.connected = [A, B, C]
            let revokeAt = 3 + rng.below(30), goneAfter = 1 + rng.below(12), cLeavesAt = 2 + rng.below(50)
            let busyBefore = rng.below(5)          // the decision's own spell: the keychain's write
            let late = busyBefore > 0 && rng.chance(50)
            var A2: ObjectIdentifier? = nil
            var mark: Int? = nil, cMark: Int? = nil
            var problem: String? = nil
            var busy = false
            for step in 0..<60 {
                if step == revokeAt - busyBefore {
                    busy = true
                    if late { let a2 = newDevice(); A2 = a2; h.admitLate(a2, as: A) }   // admitted while the Mac decides
                }
                if step == revokeAt {
                    if review, h.inbox.contains(where: { if case .input(_, let x) = $0 { return x == A } else { return false } }) { waited += 1 }
                    mark = h.board.posted.count; h.revoke(A); busy = false; h.drain()
                }
                if step == revokeAt + goneAfter { busy = false; h.leave(A); if let A2 { h.leave(A2) } }
                if step == cLeavesAt { busy = false; h.drain(); cMark = h.board.posted.count; h.leave(C) }   // what it sent before it left first
                if busy, step < revokeAt - busyBefore || step > revokeAt { if rng.chance(40) { busy = false; h.drain() } }
                else if !busy, rng.chance(6) { busy = true }
                if !busy, rng.chance(12) {
                    if !h.holding { h.holding = true } else if rng.chance(70) { h.replay() } else { h.switchDrop() }
                }
                let d = A2.map { rng.pick([A, A, $0, $0, B, C]) } ?? rng.pick([A, A, A, B, C])
                if rng.chance(5) { if busy { h.readGesture(from: d) } else { h.gesture(from: d) }; continue }
                var e: InputEvent
                let mine = h.board.ups(of: d)
                if d == A, h.marked.contains(A), !mine.isEmpty, rng.chance(50) {
                    e = rng.pick(mine)                                              // removed, it lets go of what it holds
                } else {
                    switch rng.below(9) {
                    case 0, 1:
                        let u = rng.pick(things)
                        let down = h.board.keys.down[u] != d || rng.chance(15)
                        e = key(u, down, rng.chance(30) ? command : 0)
                        if rng.chance(20) { e = key(u, false, 0) }                     // a stray or another's up
                    case 2:
                        let left = rng.chance(70)
                        let owner = left ? h.board.leftOwner : h.board.rightOwner
                        let down = owner != d || rng.chance(15)
                        e = .pointer(left ? (down ? .leftDown : .leftUp) : (down ? .rightDown : .rightUp), x: 0.4, y: 0.4)
                    case 3: e = .pointer(rng.chance(50) ? .leftUp : .rightUp, x: 0.4, y: 0.4)
                    case 4, 5: e = move
                    case 6: e = .text("z")
                    case 7: e = scroll
                    default: e = .scrollGesture(rng.pick([.began, .ended, .momentumBegan, .momentumEnded]), x: 0.4, y: 0.4)
                    }
                }
                // A's own up of what it holds (by what was posted), after its removal and while nothing
                // waits: it goes at once.
                let before = h.board.posted.count
                let lets = thing(e)
                let expectNow = fixed && !busy && d == A && h.marked.contains(A) && !h.holding && h.held.isEmpty
                    && lets != nil && owners(h.board.posted[...])[lets!] == A
                if busy { h.read(e, from: d) } else { h.receive(e, from: d) }
                if expectNow {
                    ownUps += 1
                    if !h.board.posted[before...].contains(where: { $0.device == A && $0.up && $0.thing == lets! }), problem == nil {
                        problem = "step \(step): A's own up \(e) did not go"
                    }
                }
            }
            h.drain()
            if h.holding || !h.held.isEmpty { if rng.chance(70) { h.replay() } else { h.switchDrop() } }
            h.leave(A); h.leave(C); if let A2 { h.leave(A2) }
            if mark != nil { removed += 1 }
            if A2 != nil, review { lateAtReview += 1 }
            if A2 != nil, fixed, atDecision, !atRegistration { lateWithoutCheck += 1 }
            if let mark, let p = onlyLetsGo(h.board.posted, of: A, from: mark) {
                if fixed && atDecision { problem = problem ?? "A after its removal: \(p)" } else if fixed { serverMarkLanded += 1 } else { oldLanded += 1 }
            }
            if fixed, atDecision, let mark, let A2, let p = onlyLetsGo(h.board.posted, of: A2, from: mark) {
                if review { problem = problem ?? "A2 (A's key, admitted while the Mac decided) after the decision: \(p)" } else { lateLanded += 1 }
            }
            if fixed, let cMark, let p = onlyLetsGo(h.board.posted, of: C, from: cMark), problem == nil { problem = "C after it left: \(p)" }
            if fixed, h.board.keys.down.values.contains(where: { $0 == A || $0 == C || $0 == A2 }), problem == nil {
                problem = "a key of a device that left is still down: \(h.board.keys.down)"
            }
            if fixed, [h.board.leftOwner, h.board.rightOwner].contains(where: { $0 != nil && ($0 == A || $0 == A2) }), problem == nil {
                problem = "a button of the removed device is still down after it left"
            }
            if review { buttonsAtLeaving += h.board.buttonsLetGo }
            if fixed, let n = h.dropped[B], problem == nil { problem = "\(n) of B's events dropped, though the Mac still served it" }
            if fixed, let problem {
                bad += 1
                if bad <= 3 { print("FAIL: revoked run \(run)\(review ? "" : atDecision ? " (no check at registration)" : " (marked by the server alone)"): \(problem)") }
            }
        }
    }
    check(removed == 12000, "every session removed A: \(removed) of 12000")
    check(bad == 0, "random sessions with a removal: \(bad) of 9000 landed input of a device the Mac no longer served, or left something down")
    check(waited > 1000, "the decision found A's input waiting for the main actor in many sessions: \(waited) of 3000")
    check(lateAtReview > 500, "a second connection of A's key admitted while the Mac decided, in many sessions: \(lateAtReview) of 3000")
    check(lateLanded > lateWithoutCheck / 5, "without the check at registration (the review's branch), its input landed after the decision in many of them: \(lateLanded) of \(lateWithoutCheck)")
    check(serverMarkLanded > 500, "marked by the server alone (before the review), A's input read while the Mac decided landed after the decision: \(serverMarkLanded) of 3000")
    check(ownUps > 500, "its own ups were tried at once in many sessions: \(ownUps)")
    check(oldLanded > 2000, "as the glue was before, most sessions landed its input after its removal: \(oldLanded) of 3000")
    check(buttonsAtLeaving > 100, "the removed device's buttons let go of as it left in many sessions: \(buttonsAtLeaving)")
    print("revoked: 3000 sessions with a removal and a departure, its input waiting at the decision in \(waited), a second connection of its key admitted while the Mac decided in \(lateAtReview); its own ups at once \(ownUps) times; its buttons let go of as it left \(buttonsAtLeaving) times; without the check at registration such a connection's input landed after the decision in \(lateLanded) of \(lateWithoutCheck); marked by the server alone \(serverMarkLanded) of 3000, before the fix \(oldLanded) of 3000 landed its input after the removal")
}

// MARK: What a device held as its connection went quiet or ended (HeldButtons: InputInjector)
//
// Until 2026-12-30 a drag cut off by a lost connection left the Mac's button down: every later move, any
// device's, was a drag. The model is InputInjector's glue (a copy, as Board's: `settleHeld`, `releaseKeys`,
// its timer) with a clock of its own; what is down is read off the events posted.
struct Desk {
    var held = HeldButtons()
    var keys = KeyStrokes()
    var left: ObjectIdentifier?
    var now = 100.0
    var heard: [ObjectIdentifier: Double] = [:]
    var timers: [(at: Double, device: ObjectIdentifier)] = []
    var posted: [String] = []
    /// The rule from before: no HeldButtons at all.
    var before = false

    mutating func came(_ d: ObjectIdentifier, key: String?) {
        if held.waits(d) { letGo(d) }
        held.came(d, key: key.map { Data($0.utf8) }, at: now); heard[d] = now
    }
    mutating func send(_ e: InputEvent, from d: ObjectIdentifier) {
        heard[d] = now
        if !before {
            for holder in Set(keys.down.values).union(left.map { [$0] } ?? []) where holder != d {
                switch held.step(holder, heardAt: heard[holder], e, from: d, now: now) {
                case .stays: break
                case .goesOn: if left == holder { left = d }; held.settled(holder)
                case .letGo: letGo(holder)
                }
            }
        }
        switch e {
        case .pointer(.move, _, _): posted.append(left != nil ? "drag" : "move")
        case .pointer(.leftDown, _, _): left = d; posted.append("down")
        case .pointer(.leftUp, _, _): left = nil; posted.append("up")
        case .key(let u, let down, let m):
            for s in keys.key(usage: u, down: down, modifiers: m, from: d) ?? [] { posted.append("key \(s.virtualKey) \(s.down ? "down" : "up")") }
        default: posted.append("other")
        }
    }
    mutating func letGo(_ d: ObjectIdentifier) {
        held.settled(d)
        for s in keys.release(d) { posted.append("key \(s.virtualKey) up") }
        if left == d { left = nil; posted.append("up") }
    }
    mutating func leave(_ d: ObjectIdentifier) {
        for s in keys.release(d) { posted.append("key \(s.virtualKey) up") }
        let heardAt = heard.removeValue(forKey: d) ?? now
        if before { return }
        switch held.left(d, holds: left == d, heardAt: heardAt, now: now) {
        case .letGo: letGo(d)
        case .goesOn(let next): if left == d { left = next }
        case .waits(let s): timers.append((now + s, d))
        }
    }
    /// Time passes; the devices in `talking` are heard at its end.
    mutating func wait(_ s: Double, _ talking: [ObjectIdentifier] = []) {
        now += s
        let due = timers.filter { $0.at <= now }
        timers.removeAll { $0.at <= now }
        for t in due where held.waits(t.device) { letGo(t.device) }
        for d in talking { heard[d] = now }
    }
}
let press = InputEvent.pointer(.leftDown, x: 0.5, y: 0.5), lift = InputEvent.pointer(.leftUp, x: 0.5, y: 0.5)
do {
    // The finding: the phone drags, its connection goes, the Mac drops it four seconds later, it comes back and moves.
    for before in [true, false] {
        var k = Desk(); k.before = before
        let A = newDevice(), A2 = newDevice()
        k.came(A, key: "phone"); k.send(press, from: A); k.send(move, from: A)
        k.wait(4); k.leave(A); k.wait(1); k.came(A2, key: "phone"); k.wait(1); k.send(move, from: A2)
        check(k.posted == (before ? ["down", "drag", "drag"] : ["down", "drag", "up", "move"]), "a drop mid-drag, \(before ? "before" : "now"): \(k.posted)")
    }
    // Back before the Mac noticed: the old connection still stands, quiet for three seconds; its keys too.
    var k = Desk(); var A = newDevice(), A2 = newDevice()
    k.came(A, key: "phone"); k.send(key(uLCmd, true, command), from: A); k.send(press, from: A)
    k.wait(3); k.came(A2, key: "phone"); k.send(move, from: A2)
    check(k.posted == ["key 55 down", "down", "key 55 up", "up", "move"], "back before the Mac noticed: \(k.posted)")
    k.leave(A); k.send(move, from: A2)
    check(k.posted.suffix(2) == ["move", "move"], "and its leaving posts nothing more: \(k.posted)")
    // Only a key held, by a device gone quiet: another device's click is no ⌘-click.
    k = Desk(); A = newDevice(); let B = newDevice()
    k.came(A, key: "phone"); k.came(B, key: "pad"); k.send(key(uLCmd, true, command), from: A)
    k.wait(1.9, [B]); k.send(move, from: B)
    check(k.posted == ["key 55 down", "move"], "heard 1.9 s ago: its key stays: \(k.posted)")
    k.wait(0.1, [B]); k.send(lift, from: B)
    check(k.posted == ["key 55 down", "move", "up"], "an up of another device asks nothing: \(k.posted)")
    k.send(press, from: B)
    check(k.posted.suffix(2) == ["key 55 up", "down"], "quiet for two seconds: its key goes up before the click: \(k.posted)")
    // It leaves as it talks (Disconnect mid-drag) and nobody else is there: the button goes up two seconds later by itself.
    k = Desk(); A = newDevice(); k.came(A, key: "phone"); k.send(press, from: A); k.wait(0.5); k.leave(A)
    k.wait(1.4); check(k.left == A, "it waits for the drag to go on elsewhere")
    k.wait(0.2); check(k.posted == ["down", "up"] && k.left == nil, "then goes up by itself: \(k.posted)")
    // Another device's move, or its click, in that wait: the button goes up first.
    for e in [move, press] {
        var k = Desk(); let A = newDevice(), B = newDevice()
        k.came(A, key: "phone"); k.came(B, key: "pad"); k.send(press, from: A); k.leave(A); k.wait(0.5, [B]); k.send(e, from: B)
        check(k.posted == ["down", "up", e == move ? "move" : "down"], "another device in the wait: \(k.posted)")
        k.wait(3, [B]); check(k.left == (e == move ? nil : B), "and the wait's end takes nothing of the other's")
    }
    // While the holder is there and heard, another device's move drags with it, as before, unpaired or not.
    for (a, b) in [("phone", "pad"), ("phone", nil), (nil, "pad")] as [(String?, String?)] {
        var k = Desk(); let A = newDevice(), B = newDevice()
        k.came(A, key: a); k.came(B, key: b); k.send(press, from: A); k.wait(1, [A, B]); k.send(move, from: B)
        check(k.posted == ["down", "drag"] && k.left == A, "two devices at once, as before: \(k.posted)")
    }
    // A second window of Sill's on the same iPad, there for a minute: it takes nothing over.
    k = Desk(); A = newDevice(); let W = newDevice()
    k.came(A, key: "pad"); k.came(W, key: "pad"); k.wait(60, [A, W]); k.send(press, from: A); k.send(move, from: W)
    check(k.left == A, "another window's move does not take the button over")
    k.leave(A); k.send(move, from: W); check(k.posted.suffix(2) == ["up", "move"], "its window closed mid-drag: \(k.posted)")
}
// A session that moves (to the cable, to Wi-Fi, home) with the finger down: the drag goes on, paired or not.
for name in ["phone", nil] as [String?] {
    // Behind the fence: the new connection is there, silent, and the old one closes.
    var k = Desk(); let A = newDevice(), N = newDevice()
    k.came(A, key: name); k.wait(100, [A]); k.send(press, from: A); k.send(move, from: A)
    k.came(N, key: name); k.wait(3.5, [A, N]); k.leave(A); k.wait(5, [N]); k.send(move, from: N); k.send(lift, from: N); k.send(move, from: N)
    check(k.posted == ["down", "drag", "drag", "up", "move"], "a move behind its fence: \(k.posted)")
    // The move's connection moves on once more, and then goes: its button is judged as any other's.
    var m = Desk(); let O = newDevice(), P = newDevice(), Q = newDevice()
    m.came(O, key: name); m.send(press, from: O); m.came(P, key: name); m.leave(O); m.wait(20, [P])
    m.came(Q, key: name); m.leave(P); m.send(move, from: Q); m.wait(4); m.leave(Q)
    check(m.posted == ["down", "drag", "up"], "two moves, then a drop: \(m.posted)")
    // The cable pulled: the drag's next move comes on Wi-Fi before the Mac knows the old connection is gone, or just after.
    for known in [false, true] {
        var c = Desk(); let A = newDevice(), N = newDevice()
        c.came(A, key: name); c.send(press, from: A); if known { c.wait(0.3); c.leave(A) }
        c.wait(1); c.came(N, key: name); c.send(move, from: N); c.wait(4, [N]); if !known { c.leave(A) }
        check(!c.held.waits(A), "the ended connection is forgotten once its button has gone on")
        c.send(move, from: N); c.send(lift, from: N)
        check(c.posted == ["down", "drag", "drag", "up"], "a cable pulled mid-drag, \(known ? "known" : "unknown"): \(c.posted)")
    }
    // A new press on the new connection: the finger had lifted.
    var p = Desk(); let R = newDevice(), S = newDevice()
    p.came(R, key: name); p.send(press, from: R); p.wait(1); p.came(S, key: name); p.send(press, from: S)
    check(p.posted == ["down", "up", "down"] && p.left == S, "a new press lets go of the old: \(p.posted)")
}
do {
    // The connection a session moved from, still there as the one it moved to drops, takes nothing back.
    var k = Desk(); let A = newDevice(), N = newDevice()
    k.came(A, key: "phone"); k.wait(1, [A]); k.came(N, key: "phone"); k.send(press, from: N); k.leave(N); k.wait(2.1, [A])
    check(k.posted == ["down", "up"], "an older connection takes nothing over: \(k.posted)")
}
do {
    // A connection's number given to a later one: what the ended one held goes up as that one comes.
    var k = Desk(); let A = newDevice()
    k.came(A, key: "phone"); k.send(press, from: A); k.leave(A); k.came(A, key: "pad"); k.send(move, from: A)
    check(k.posted == ["down", "up", "move"], "a number used again: \(k.posted)")
    k.send(press, from: A); k.wait(5, [A]); check(k.left == A, "and the old wait takes nothing of it")
}
// Random sessions: a phone that drags, loses its connection (its finger lifts unheard, the Mac drops it four seconds later or as
// it hears the end, it comes back two seconds or more after) and moves its session with its finger down; a pad beside it that
// moves and clicks. A drag is posted only while a finger that is really down is on a connection that lives or just ended, a
// session's move never lets go, and once all is quiet nothing is down.
do {
    var rng = Rng(state: 0x0012_3000)
    var bad = 0, dropsHeld = 0, movesHeld = 0, oldBad = 0
    for before in [false, true] {
        for run in 0..<3000 {
            var k = Desk(); k.before = before
            var problem: String?
            let pad = newDevice(); k.came(pad, key: "pad")
            var phone = newDevice(); k.came(phone, key: "phone")
            var finger = false, padFinger = false
            for _ in 0..<40 {
                k.wait(Double(1 + rng.below(6)) * 0.1, [phone, pad])
                let from = k.posted.count
                switch rng.below(12) {
                case 0, 1: if !padFinger { finger.toggle(); k.send(finger ? press : lift, from: phone) }
                case 2: if !finger { padFinger.toggle(); k.send(padFinger ? press : lift, from: pad) }
                case 3 where rng.chance(40):
                    if finger { dropsHeld += 1 }
                    finger = false                                          // lifted, and nobody hears it
                    if rng.chance(50) { k.wait(4, [pad]); k.leave(phone) } else { k.leave(phone); k.wait(2, [pad]) }
                    phone = newDevice(); k.came(phone, key: "phone")
                case 4 where rng.chance(40):
                    if finger { movesHeld += 1 }
                    let next = newDevice(); k.came(next, key: "phone"); k.wait(0.2, [phone, next, pad])
                    k.leave(phone); phone = next
                    if finger, k.posted.count != from, problem == nil { problem = "a session's move let go of the button" }
                case 5, 6, 7: k.send(move, from: pad)
                default: k.send(move, from: phone)
                }
                if !finger, !padFinger, k.posted[from...].contains("drag"), problem == nil { problem = "a drag with no finger down" }
                if finger || padFinger, k.left == nil, problem == nil { problem = "a finger is down and the button is not" }
            }
            k.leave(phone); k.leave(pad); k.wait(2.1)
            if k.left != nil || !k.keys.down.isEmpty, problem == nil { problem = "something down once both left" }
            if let problem {
                if before { oldBad += 1 } else { bad += 1; if bad <= 3 { print("FAIL: held run \(run): \(problem)") } }
            }
        }
    }
    check(bad == 0, "random drops and moves: \(bad) of 3000 sessions dragged with no finger down, or lost a drag")
    check(oldBad > 1000, "before HeldButtons most sessions did: \(oldBad) of 3000")
    check(dropsHeld > 500 && movesHeld > 500, "drops and moves with the finger down: \(dropsHeld), \(movesHeld)")
}

// MARK: Random sessions
//
// Two devices sending what devices from before this fix send: shortcuts as one key down and up with
// random modifiers, the trackpad's modified clicks and drags, a hardware keyboard judged again at
// each release (so a modifier's release is lost, or carries its own flag), text, taps and scrolls;
// with connections ending (the device back on a new one) and sessions moving to a new connection
// while the old one lingers. The invariant after every event; at the end, once the host has quit or
// every device has left, nothing down and no modifier set.

/// SplitMix64: the same runs every time.
struct Rng {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func below(_ n: Int) -> Int { Int(next() % UInt64(n)) }
    mutating func chance(_ percent: Int) -> Bool { below(100) < percent }
    mutating func pick<T>(_ xs: [T]) -> T { xs[below(xs.count)] }
    mutating func modifiers() -> UInt64 {
        var m: UInt64 = 0
        for f in [shift, control, option, command] where chance(35) { m |= f }
        if chance(10) { m |= capsLock }
        return m
    }
}

/// A hardware keyboard on a device from before this fix (InputOverlayView.forward): a key goes to the
/// Mac when it is "raw" at that moment (an arrow, escape, or any key while ⌘, ⌃ or ⌥ is held),
/// judged again at its release. UIKit reports the modifiers held after the change, or, `before`,
/// from before it (a modifier's release then still carries its own flag).
struct OldKeyboard {
    var physical: [UInt16] = []
    var before = false
    static let modifierOf: [UInt16: UInt64] = [0xE0: control, 0xE1: shift, 0xE2: option, 0xE3: command,
                                               0xE4: control, 0xE5: shift, 0xE6: option, 0xE7: command]
    var flags: UInt64 { physical.reduce(0) { $0 | (Self.modifierOf[$1] ?? 0) } }
    static func raw(_ usage: UInt16, _ flags: UInt64) -> Bool {
        flags & (command | control | option) != 0 || [uLeft, uRight, uEsc, 0x51, 0x52, 0x3A].contains(usage)
    }
    mutating func press(_ usage: UInt16) -> [InputEvent] {
        guard !physical.contains(usage) else { return [] }
        let was = flags
        physical.append(usage)
        let now = before ? was : flags
        if Self.raw(usage, now) { return [key(usage, true, now)] }
        return Self.modifierOf[usage] == nil ? [.text("x")] : []   // the text system types it
    }
    mutating func release(_ usage: UInt16) -> [InputEvent] {
        guard let i = physical.firstIndex(of: usage) else { return [] }
        let was = flags
        physical.remove(at: i)
        let now = before ? was : flags
        return Self.raw(usage, now) ? [key(usage, false, now)] : []
    }
}

struct Device {
    var conn = Conn()
    var lingering: [(conn: Conn, steps: Int)] = []   // a moved session's old connections, until they leave
    var keyboard = OldKeyboard()
    var dragMods: UInt64? = nil                      // a modified drag under way on the trackpad
}

/// Gestures' shortcuts as macOS 27 has them (GestureChords.defaults): the Mission Control and
/// Launchpad keys, ⌃ and an arrow with fn, F11, and ⌘ with the Mission Control key.
let gestureShortcuts: [(key: UInt16, flags: UInt64)] = [(160, fn), (126, control | fn), (125, control | fn), (124, control | fn),
                                                        (123, control | fn), (131, fn), (103, fn), (160, command | fn)]
/// The check after each key's up across a session (KeyUpCheck): its reads after every step, and
/// every modifier the Mac's table holds that no key down accounts for must have been reported by
/// then. On a Mac as the model says none is ever reported; on one that keeps its table through
/// some ups, what such an up leaves is.
struct Tripwire {
    var reported: UInt64 = 0
    var missed: String? = nil
    var falseReport: String? = nil
    mutating func step(_ mac: inout Mac, _ when: String) {
        let got = mac.read().reduce(0) { $0 | $1.left }
        if mac.ignore == .nothing, got != 0, falseReport == nil { falseReport = "\(when): \(names(got)) reported on a Mac as the model says" }
        reported |= got
        let stray = mac.macTable & (modifierBits | fn) & ~mac.accounted & ~reported
        if stray != 0, missed == nil { missed = "\(when): the Mac's table holds \(names(stray)), which no key down accounts for and no check reported" }
    }
}

var rng = Rng(state: 0x5111_5EED)
var runs = 0, events = 0, brokenRuns = 0, missedRuns = 0, falseReports = 0
var reportedRuns: [Mac.Ignore: Int] = [:]
let hardwareKeys: [UInt16] = [0xE0, 0xE1, 0xE2, 0xE3, 0xE4, 0xE7, uC, uS, uLeft, uEsc]
// A Mac as the model says (the invariant and no report), then Macs that keep their table through a
// modifier key's up, or through any other key's (every modifier left set reported).
for (ignore, count) in [(Mac.Ignore.nothing, 3000), (.modifierUps, 1000), (.keyUps, 1000)] {
for run in 0..<count {
    var mac = Mac(); mac.ignore = ignore
    var tripwire = Tripwire()
    var devices = [Device(), Device()]
    for i in devices.indices { devices[i].keyboard.before = rng.chance(30) }
    let steps = 20 + rng.below(60)
    for step in 0..<steps {
        let i = rng.below(devices.count)
        var d = devices[i]
        let c = d.conn
        switch rng.below(15) {
        case 0, 1: mac.send(bare(rng.pick([uSpace, uEsc, uS, uLeft, uRight, uReturn]), rng.modifiers()), from: c)
        case 2: mac.send(aroundClick(rng.modifiers() & modifierBits), from: c)
        case 3:
            if let m = d.dragMods {
                mac.send([.pointer(.leftUp, x: 0.3, y: 0.3)], from: c)
                var held = m
                for (u, f) in pressOrder.reversed() where m & f != 0 { held &= ~f; mac.input(key(u, false, held), from: c) }
                d.dragMods = nil
            } else {
                let m = rng.modifiers() & modifierBits
                var held: UInt64 = 0
                for (u, f) in pressOrder where m & f != 0 { held |= f; mac.input(key(u, true, held), from: c) }
                mac.send([.pointer(.leftDown, x: 0.3, y: 0.3)], from: c)
                d.dragMods = m
            }
        case 4, 5, 6: mac.send(d.keyboard.press(rng.pick(hardwareKeys)), from: c)
        case 7, 8, 9:
            if !d.keyboard.physical.isEmpty { mac.send(d.keyboard.release(d.keyboard.physical[rng.below(d.keyboard.physical.count)]), from: c) }
        case 10: mac.send([.text("ab")], from: c)
        case 11: mac.send(tap + [scroll], from: c)
        case 12:
            // The connection ends (Wi-Fi gone, the app in the background): its keys are let go; the
            // device comes back on a new one with nothing held.
            mac.leave(c)
            let lingering = d.lingering
            d = Device(); d.keyboard.before = rng.chance(30); d.lingering = lingering
        case 14 where rng.chance(50):
            // A trackpad gesture: one of the Mac's shortcuts for it (GestureChords.defaults).
            let shortcut = rng.pick(gestureShortcuts)
            mac.gesture(shortcut.key, shortcut.flags)
        case 13:
            // The session moves to a new connection; the old one leaves a few steps later.
            d.lingering.append((d.conn, 1 + rng.below(5)))
            d.conn = Conn()
        default:
            mac.send([.pointer(.move, x: 0.6, y: 0.6)], from: c)
        }
        for j in d.lingering.indices { d.lingering[j].steps -= 1 }
        for old in d.lingering where old.steps <= 0 { mac.leave(old.conn) }
        d.lingering.removeAll { $0.steps <= 0 }
        devices[i] = d
        tripwire.step(&mac, "step \(step)")
    }
    // The session ends: the host quits (its keys all let go first), or every device leaves.
    if rng.chance(30) { for s in mac.keys.releaseAll() { mac.post(s) } }
    for d in devices {
        for old in d.lingering { mac.leave(old.conn) }
        mac.leave(d.conn)
    }
    tripwire.step(&mac, "once every device left")
    // The invariant is the model's Mac's: a gesture's up gives back the table as it read it, which on
    // a Mac keeping it through some ups holds what they left.
    if ignore == .nothing { mac.judge("once every device left") } else { mac.broken = [] }
    if !mac.down.isEmpty { mac.broken.append("once every device left, keys \(mac.down.keys.sorted()) are still down") }
    runs += 1; events += mac.log.count
    if !mac.broken.isEmpty {
        brokenRuns += 1
        if brokenRuns <= 3 { print("FAIL: random run \(run): \(mac.broken.first!) (and \(mac.broken.count - 1) more)") }
    }
    if let missed = tripwire.missed {
        missedRuns += 1
        if missedRuns <= 3 { print("FAIL: random run \(run) on a Mac ignoring \(ignore): \(missed)") }
    }
    if let report = tripwire.falseReport {
        falseReports += 1
        if falseReports <= 3 { print("FAIL: random run \(run): \(report)") }
    }
    if tripwire.reported != 0 { reportedRuns[ignore, default: 0] += 1 }
}
}
check(brokenRuns == 0, "random sessions: \(brokenRuns) of \(runs) broke the invariant")
check(missedRuns == 0, "random sessions on a Mac keeping its table through some ups: \(missedRuns) of 2000 left a modifier set that no check reported")
check(falseReports == 0 && reportedRuns[.nothing] == nil, "random sessions on a Mac as the model says: \(falseReports) reported a modifier")
check((reportedRuns[.modifierUps] ?? 0) > 500 && (reportedRuns[.keyUps] ?? 0) > 500,
      "the Macs keeping their table report in most sessions: \(reportedRuns)")
print("random: \(runs) sessions, \(events) events posted; checks reported in \(reportedRuns[.modifierUps] ?? 0) of 1000 sessions on a Mac ignoring modifier keys' ups and \(reportedRuns[.keyUps] ?? 0) of 1000 ignoring other keys' ups")

// MARK: - The device (iOSClient/KeyChords.swift)
//
// What this device sends: a shortcut with the modifiers' own keys pressed around it, as a keyboard
// does and as the trackpad already did around a modified click, and a hardware key's up whenever
// its down went. Put through this Mac's rule and through the rule of every Mac before this fix (a
// key's flags exactly as the device sent them), which a device must keep working with (the
// compatibility floor, docs/COMPATIBILITY.md): on both, nothing is left held.

/// A Mac from before this fix (Sill.app 0.3.x, SillHost before 2026-09-27): each key event carries
/// exactly the device's modifiers; text goes out with none; a device leaving lets go of nothing.
struct OldMac {
    var table: UInt64 = 0
    var down: [UInt16: UInt64] = [:]
    var log: [Mac.Event] = []
    var accounted: UInt64 { down.reduce(0) { $0 | (macModifiers[$1.key] ?? $1.value) } }
    mutating func input(_ e: InputEvent) {
        switch e {
        case .key(let usage, let isDown, let modifiers):
            guard let k = keysBefore[usage] else { return }
            let f = KeyStrokes.flags(fromDevice: modifiers)
            log.append(.key(k, isDown, f)); table = f
            if isDown { down[k] = f } else { down[k] = nil }
        case .text: log.append(.text); table = 0
        case .pointer, .scroll, .scrollGesture, .magnify, .rotate, .inputSource: log.append(.pointer(table))
        case .specialKey: break         // no Mac from before the fix hears of one
        // By its character: the keys an older Mac is sent for it (which key a layout has it on: Tests/checks/combination-keys).
        case .combination(let named, let held): for e in KeyChord.usPress(named, with: KeyModifiers(rawValue: held)) { input(e) }
        }
    }
    mutating func send(_ events: [InputEvent]) { for e in events { input(e) } }
}

let ksCommand = KeyModifiers.command.rawValue, ksShift = KeyModifiers.shift.rawValue
let ksControl = KeyModifiers.control.rawValue, ksOption = KeyModifiers.option.rawValue
check(ksCommand == command && ksShift == shift && ksControl == control && ksOption == option,
      "the device's modifier bits are the Mac's")

// The Spotlight key: ⌘'s own key down, Space down and up with command, ⌘ up with nothing.
check(KeyChord.spotlight == [key(uLCmd, true, command), key(uSpace, true, command), key(uSpace, false, command), key(uLCmd, false, 0)],
      "the Spotlight key sends \(KeyChord.spotlight)")
// The clipboard's ⌘V after a Paste's receipt (paste right away, docs/clipboard-plan.md): the same shape,
// V for Space; on this Mac command for V alone and nothing held after, nor on a Mac from before
// 2026-09-27 (which posts each key's flags as they come), and ⌘'s up is the one up checked.
do {
    let uV: UInt16 = 0x19, kV: UInt16 = 9
    check(ClipboardPolicy.pasteKey == uV && KeyStrokes.virtualKeys[uV] == kV, "⌘V's key is V, the Mac's virtual key 9")
    check(KeyChord.paste == [.combination(character: "v", modifiers: command)], "Paste right away sends \(KeyChord.paste)")
    check(KeyChord.usPress("v", with: .command) == [key(uLCmd, true, command), key(uV, true, command), key(uV, false, command), key(uLCmd, false, 0)],
          "…and to a Mac from before combinations by their character \(KeyChord.usPress("v", with: .command))")
    var mac = Mac(); let a = Conn()
    mac.send(KeyChord.paste + tap, from: a)
    check(Array(mac.log.prefix(4)) == [.key(kCmd, true, command), .key(kV, true, command), .key(kV, false, command), .key(kCmd, false, 0)]
          && mac.log.dropFirst(4).allSatisfy { $0 == .pointer(0) } && mac.table == 0 && mac.down.isEmpty && mac.broken.isEmpty,
          "⌘V on this Mac, then a tap that is no ⌘-click: \(mac.log)")
    var old = OldMac()
    old.send(KeyChord.paste + tap)
    check(old.log.contains(.key(kV, true, command)) && old.table == 0 && old.down.isEmpty && old.log.last == .pointer(0),
          "⌘V on a Mac from before 2026-09-27 leaves nothing: \(old.log)")
}
// A key with nothing latched: the key alone, as before.
check(KeyChord.press(uEsc, with: []) == bare(uEsc, 0), "escape with nothing latched: \(KeyChord.press(uEsc, with: []))")
// Two latched: each modifier's key down in the trackpad's order with the flags so far, the key, the
// modifiers' keys up in reverse with the flags left.
check(KeyChord.press(uRight, with: [.control, .shift]) == [key(uLCtrl, true, control), key(uLShift, true, control | shift),
                                                          key(uRight, true, control | shift), key(uRight, false, control | shift),
                                                          key(uLShift, false, control), key(uLCtrl, false, 0)],
      "⌃⇧→: \(KeyChord.press(uRight, with: [.control, .shift]))")
check(KeyChord.modifiersDown([.command, .shift]) == [key(uLShift, true, shift), key(uLCmd, true, shift | command)]
      && KeyChord.modifiersUp([.command, .shift]) == [key(uLCmd, false, shift), key(uLShift, false, 0)],
      "the trackpad's ⌘⇧ around a click, as before")
check(KeyChord.modifiersDown([]).isEmpty && KeyChord.modifiersUp([]).isEmpty, "nothing latched: no modifier keys")
// The latched ones pressed around a click while fingers hold others down on Sill's own keyboard (LaptopKeys, #403): each says
// those too, all the while, and one a finger holds stays said when its latched twin comes up.
check(KeyChord.modifiersDown([.shift, .command], over: .option) == [
        .key(hidUsage: 0xE1, down: true, modifiers: KeyModifiers([.option, .shift]).rawValue),
        .key(hidUsage: 0xE3, down: true, modifiers: KeyModifiers([.option, .shift, .command]).rawValue)], "⇧⌘ pressed over a held ⌥")
check(KeyChord.modifiersUp([.shift, .command], over: .option) == [
        .key(hidUsage: 0xE3, down: false, modifiers: KeyModifiers([.option, .shift]).rawValue),
        .key(hidUsage: 0xE1, down: false, modifiers: KeyModifiers.option.rawValue)], "and let go over it")
check(KeyChord.modifiersUp(.command, over: .command) == [.key(hidUsage: 0xE3, down: false, modifiers: KeyModifiers.command.rawValue)],
      "⌘ let go while a finger holds the other ⌘")
check(KeyChord.modifiersDown(.shift) == KeyChord.modifiersDown(.shift, over: []) && KeyChord.modifiersUp(.shift) == KeyChord.modifiersUp(.shift, over: []), "nothing held, as ever")
check([(uLCtrl, KeyModifiers.control), (uLShift, .shift), (uLOpt, .option), (uLCmd, .command),
       (uRCtrl, .control), (uRShift, .shift), (uROpt, .option), (uRCmd, .command)].allSatisfy { KeyModifiers.flag(forKey: $0.0) == $0.1 }
      && KeyModifiers.flag(forKey: uSpace) == nil && KeyModifiers.flag(forKey: 0x39) == nil,
      "the eight modifier keys' modifiers, and none for Space or caps lock")

// Every latched combination with a few keys, on this Mac and on one from before this fix: the key
// goes out with its modifiers, and nothing is held after.
do {
    var combos = 0
    for bits in 0..<16 {
        var latched: KeyModifiers = []
        if bits & 1 != 0 { latched.insert(.control) }
        if bits & 2 != 0 { latched.insert(.shift) }
        if bits & 4 != 0 { latched.insert(.option) }
        if bits & 8 != 0 { latched.insert(.command) }
        for u in [uSpace, uEsc, uS, uLeft, uReturn] {
            var mac = Mac(), old = OldMac(); let a = Conn()
            let events = KeyChord.press(u, with: latched) + tap
            mac.send(events, from: a); old.send(events)
            let k = KeyStrokes.virtualKeys[u]!
            let sent = mac.log.contains(.key(k, true, latched.rawValue))
            check(sent && mac.table == 0 && mac.down.isEmpty && mac.broken.isEmpty,
                  "\(u) with \(names(latched.rawValue)) on this Mac: \(mac.log)")
            check(old.log.contains(.key(k, true, latched.rawValue)) && old.table == 0 && old.down.isEmpty
                  && !old.log.contains(where: { if case .pointer(let f) = $0 { return f != 0 }; return false }),
                  "\(u) with \(names(latched.rawValue)) on a Mac from before this fix: \(old.log)")
            combos += 1
        }
    }
    check(combos == 80, "80 combinations")
}
// The Spotlight key on a Mac from before this fix: the older device's ⌘Space left command there (the
// bug), this device's leaves nothing.
do {
    var old = OldMac()
    old.send(bare(uSpace, command) + tap)
    check(old.table == command && old.log.last == .pointer(command), "an older device's Spotlight key leaves command on an older Mac")
    var fixed = OldMac()
    fixed.send(KeyChord.spotlight + tap)
    check(fixed.table == 0 && fixed.log.last == .pointer(0), "this device's Spotlight key leaves nothing on an older Mac: \(fixed.log)")
}

// MARK: The key row's caps held (HeldCap, #162)
//
// Escape, tab and the arrows of the key row go down when a finger lands on them and up when it leaves
// (HeldCap), so the Mac repeats a cap held down (KeyRepeat, Tests/checks/key-repeat); what is latched
// goes down with the key, its modifiers' own keys first, and is spent at the touch; one cap at a time;
// the Button's own action after a touch sends nothing, and an assistive technology's activation (no
// touch) the whole press, as before.

let uUp: UInt16 = 0x52, uDown: UInt16 = 0x51

// A key going down and up with what is latched: `press` is exactly `down` then `up`.
check(KeyChord.down(uLeft, with: [.option]) == [key(uLOpt, true, option), key(uLeft, true, option)]
      && KeyChord.up(uLeft, with: [.option]) == [key(uLeft, false, option), key(uLOpt, false, 0)],
      "⌥←'s down and up: \(KeyChord.down(uLeft, with: [.option])) then \(KeyChord.up(uLeft, with: [.option]))")
check(KeyChord.down(uEsc, with: []) == [key(uEsc, true, 0)] && KeyChord.up(uEsc, with: []) == [key(uEsc, false, 0)],
      "escape with nothing latched: its down, its up")
do {
    var all = true
    for bits in 0..<16 {
        var latched: KeyModifiers = []
        if bits & 1 != 0 { latched.insert(.control) }
        if bits & 2 != 0 { latched.insert(.shift) }
        if bits & 4 != 0 { latched.insert(.option) }
        if bits & 8 != 0 { latched.insert(.command) }
        for u in [uEsc, uTab, uLeft, uRight, uUp, uDown] where KeyChord.press(u, with: latched) != KeyChord.down(u, with: latched) + KeyChord.up(u, with: latched) {
            all = false
        }
    }
    check(all, "a press is its down then its up, for every latch")
}

// A finger on escape, then off: its down at the touch, its up at the release; the Button's action as
// the finger lifts sends nothing more, before the press ends or after it.
do {
    var h = HeldCap()
    check(h.touchDown(uEsc, latched: [], at: 1.0) == [key(uEsc, true, 0)] && h.down?.usage == uEsc, "escape's touch: its down")
    check(h.touchUp(uEsc, at: 1.8) == [key(uEsc, false, 0)] && h.down == nil, "the release: its up")
    check(h.activated(uEsc, latched: [], at: 1.81).isEmpty, "the action just after: nothing")
    check(h.activated(uEsc, latched: [], at: 1.85) == KeyChord.press(uEsc, with: []), "a second activation after it is a press of its own")
    var g = HeldCap()
    _ = g.touchDown(uTab, latched: [.option], at: 1.0)
    check(g.activated(uTab, latched: [.shift], at: 1.5) == [key(uTab, false, option), key(uLOpt, false, 0)] && g.down == nil,
          "the action before the press's end is told: it is the release, the key and its ⌥ up")
    check(g.touchUp(uTab, at: 1.51).isEmpty, "then the press's end: nothing more")
    check(g.activated(uTab, latched: [], at: 3.0) == KeyChord.press(uTab, with: []), "a later activation: the whole press")
    // The latch is spent when a key goes down with it: a touch's down, a whole press; never by an up.
    check(HeldCap.spendsLatch(KeyChord.down(uEsc, with: [])) && HeldCap.spendsLatch(KeyChord.press(uTab, with: [.shift]))
          && !HeldCap.spendsLatch(KeyChord.up(uLeft, with: [.option])) && !HeldCap.spendsLatch([]),
          "the latch: spent by a down or a press, not by an up or nothing")
}
// With ⌥ latched: ⌥'s own key and ← go down at the touch, ← and then ⌥ come up at the release; a
// modifier latched meanwhile is not the held cap's (touchUp takes no latch).
do {
    var h = HeldCap()
    check(h.touchDown(uLeft, latched: [.option], at: 1.0) == [key(uLOpt, true, option), key(uLeft, true, option)], "⌥ latched: ⌥ and ← down")
    check(h.down?.modifiers == [.option], "the cap holds what it went down with")
    check(h.touchUp(uLeft, at: 2.0) == [key(uLeft, false, option), key(uLOpt, false, 0)], "the release: ← up, then ⌥ up")
}
// VoiceOver, Switch Control or a keyboard activates a cap with no touch: the whole press with what is
// latched, as before; also long after a touch that slid off the cap (no action came for it).
do {
    var h = HeldCap()
    check(h.activated(uTab, latched: [.shift], at: 5.0) == KeyChord.press(uTab, with: [.shift]), "an activation with no touch: ⇧Tab pressed")
    _ = h.touchDown(uEsc, latched: [], at: 6.0)
    _ = h.touchUp(uEsc, at: 6.2)
    check(h.activated(uEsc, latched: [], at: 7.0) == KeyChord.press(uEsc, with: []), "0.8 s after a slid-off touch: the whole press")
    _ = h.touchDown(uEsc, latched: [], at: 8.0)
    check(h.activated(uEsc, latched: [], at: 8.4) == [key(uEsc, false, 0)], "the action with the finger still on it, as told: its up")
    check(h.activated(uEsc, latched: [], at: 8.45) == KeyChord.press(uEsc, with: []), "a second activation: its own press")
    check(h.touchUp(uEsc, at: 8.5).isEmpty, "the press's end after: nothing more")
}
// A finger on a second cap: the first comes up first (one key at a time), then the second goes down;
// the first's own release and action later send nothing.
do {
    var h = HeldCap()
    check(h.touchDown(uLeft, latched: [.command], at: 1.0) == [key(uLCmd, true, command), key(uLeft, true, command)], "⌘←'s touch")
    check(h.touchDown(uRight, latched: [], at: 1.5) == [key(uLeft, false, command), key(uLCmd, false, 0), key(uRight, true, 0)],
          "a finger on →: ← and ⌘ up, then → down")
    check(h.touchUp(uLeft, at: 1.7).isEmpty && h.activated(uLeft, latched: [], at: 1.7).isEmpty, "←'s release and action: nothing")
    check(h.down?.usage == uRight, "→ is the cap down")
    check(h.touchUp(uRight, at: 2.0) == [key(uRight, false, 0)] && h.activated(uRight, latched: [], at: 2.0).isEmpty, "→'s release, its action")
}
// The same cap's press told twice (no release between): one down. Off the cap and back: up, then down.
do {
    var h = HeldCap()
    check(h.touchDown(uUp, latched: [], at: 1.0) == [key(uUp, true, 0)] && h.touchDown(uUp, latched: [.shift], at: 1.1).isEmpty,
          "a second press of the cap down: nothing, and the latch stays (nothing came back)")
    check(h.touchUp(uUp, at: 1.2) == [key(uUp, false, 0)] && h.touchDown(uUp, latched: [], at: 1.3) == [key(uUp, true, 0)]
          && h.touchUp(uUp, at: 1.4) == [key(uUp, false, 0)] && h.activated(uUp, latched: [], at: 1.4).isEmpty,
          "slid off and back on: up, down again, up, and its action nothing")
}
// The key row leaves the screen with a cap held: it comes up, with its modifiers; its release after
// sends nothing.
do {
    var h = HeldCap()
    check(h.releaseAll().isEmpty, "nothing held: nothing to let go")
    _ = h.touchDown(uDown, latched: [.shift, .control], at: 1.0)
    check(h.releaseAll() == [key(uDown, false, shift | control), key(uLShift, false, control), key(uLCtrl, false, 0)] && h.down == nil,
          "⌃⇧↓ held as the row goes: ↓, ⇧ and ⌃ up")
    check(h.touchUp(uDown, at: 1.5).isEmpty, "the release after: nothing")
}
// A quick tap in a row that slides (PhoneKeyStrip): the scroll view keeps the touch back until it has lifted, so the
// Button's action is told first, and the press after it, begun and ended at once. One tap is one press, in that order
// and in the usual one.
do {
    let ctrl = KeyModifiers.control
    // Noah's iPhone Duo, 2026-12-24 01:35, → with Control locked: its action at 88691.930, its press at .932.
    var h = HeldCap()
    check(h.activated(uRight, latched: ctrl, at: 88691.930) == KeyChord.press(uRight, with: ctrl), "a quick tap's action, told first: ⌃→ whole")
    check(h.touchDown(uRight, latched: ctrl, at: 88691.932).isEmpty && h.touchUp(uRight, at: 88691.932).isEmpty && h.down == nil,
          "its press, told 2 ms later: nothing, begun or ended")
    // The next quick tap, 0.65 s and 0.15 s on (the fastest finger): each its own press, never taken for the last one's end.
    for later in [0.65, 0.8] {
        check(h.activated(uRight, latched: ctrl, at: 88691.930 + later) == KeyChord.press(uRight, with: ctrl)
              && h.touchDown(uRight, latched: ctrl, at: 88691.932 + later).isEmpty && h.touchUp(uRight, at: 88691.932 + later).isEmpty,
              "the next quick tap, \(later) s on: ⌃→ once more")
    }
    // Control only tapped: the action spends it, and the row is drawn again before the press is told, 37 ms on (88759.674
    // and .710). That press sent a bare → before.
    var g = HeldCap()
    check(HeldCap.spendsLatch(g.activated(uRight, latched: ctrl, at: 88759.674)), "Control tapped: spent by the action")
    let late = g.touchDown(uRight, latched: [], at: 88759.710)
    check(late.isEmpty && !HeldCap.spendsLatch(late) && g.touchUp(uRight, at: 88759.710).isEmpty, "and no bare → after it")
    // A slow press in the same row is told in the usual order, right after a quick tap too: held for its length.
    check(g.touchDown(uRight, latched: [], at: 88760.0) == [key(uRight, true, 0)] && g.down?.usage == uRight
          && g.touchUp(uRight, at: 88761.3) == [key(uRight, false, 0)] && g.activated(uRight, latched: [], at: 88761.3).isEmpty,
          "then a hold: → down for 1.3 s, and its action nothing")
    // The late press is told once: a finger that lands again within the window goes down.
    var again = HeldCap()
    _ = again.activated(uTab, latched: [], at: 1.0)
    _ = again.touchDown(uTab, latched: [], at: 1.002); _ = again.touchUp(uTab, at: 1.002)
    check(again.touchDown(uTab, latched: [], at: 1.12) == [key(uTab, true, 0)] && again.touchUp(uTab, at: 1.3) == [key(uTab, false, 0)],
          "one late press for one action: the next touch 0.12 s on is held")
    // Two taps 0.15 s apart in a row that stands still, press first: two presses.
    var still = HeldCap()
    let two = [1.0, 1.15].flatMap { t in
        still.touchDown(uEsc, latched: [], at: t) + still.touchUp(uEsc, at: t + 0.06) + still.activated(uEsc, latched: [], at: t + 0.06)
    }
    check(two == KeyChord.press(uEsc, with: []) + KeyChord.press(uEsc, with: []), "two taps 0.15 s apart, press first: two presses")
    // The window: a busy moment's lateness is still the tap's; a touch after it, with no late press told, is a new one.
    check(HeldCap.latePress == 0.15, "a press told late: up to 0.15 s after its action")
    for (gap, own) in [(0.1, true), (0.149, true), (0.16, false), (0.5, false)] {
        var w = HeldCap()
        _ = w.activated(uUp, latched: [], at: 10)
        check(w.touchDown(uUp, latched: [], at: 10 + gap).isEmpty == own, "a press told \(gap) s after an action: the tap's own \(own)")
    }
    // A hold told so soon that it is taken for the tap's (the late press never told): one press still, at its lift.
    var taken = HeldCap()
    _ = taken.activated(uUp, latched: [], at: 10)
    check(taken.touchDown(uUp, latched: [], at: 10.1).isEmpty && taken.touchUp(uUp, at: 10.6).isEmpty
          && taken.activated(uUp, latched: [], at: 10.6) == KeyChord.press(uUp, with: []), "a hold taken for the tap's late press: one press as it lifts")
    // Each cap its own: ↓ held right after ↑'s quick tap goes down, and ↑'s late press still sends nothing.
    var pair = HeldCap()
    _ = pair.activated(uUp, latched: [], at: 1.0)
    check(pair.touchDown(uDown, latched: [], at: 1.001) == [key(uDown, true, 0)] && pair.touchDown(uUp, latched: [], at: 1.003).isEmpty
          && pair.touchUp(uUp, at: 1.003).isEmpty && pair.down?.usage == uDown, "↑'s late press leaves ↓, held by another finger, down")
    // A quick tap on a second cap: the cap held comes up first, as at a touch, and its own release sends nothing.
    var held = HeldCap()
    _ = held.touchDown(uLeft, latched: ctrl, at: 1.0)
    check(held.activated(uRight, latched: ctrl, at: 2.0) == KeyChord.up(uLeft, with: ctrl) + KeyChord.press(uRight, with: ctrl)
          && held.touchDown(uRight, latched: ctrl, at: 2.002).isEmpty && held.touchUp(uRight, at: 2.002).isEmpty,
          "→ tapped while ← is held: ← up, then → once")
    check(held.touchUp(uLeft, at: 2.5).isEmpty && held.activated(uLeft, latched: ctrl, at: 2.5).isEmpty, "←'s own release and action: nothing")
}
// Random fingers on the six caps as a row that slides and one that stands still tell them: quick taps in a row that slides
// action first, their press up to 40 ms late; every other touch press first, its action up to 30 ms either way of its end.
// Every touch is one press, a held one down on the Mac for as long as the finger is.
do {
    var rng = Rng(state: 0x0629_7A9)
    var wrong = 0, quick = 0, held = 0
    for run in 0..<2000 {
        var h = HeldCap(), mac = Mac(); let a = Conn()
        let slides = run % 2 == 0, caps: [UInt16] = [uEsc, uTab, uLeft, uRight, uUp, uDown]
        let locked: KeyModifiers = rng.chance(50) ? .control : []
        var t = 1.0
        for _ in 0..<(2 + rng.below(12)) {
            let u = rng.pick(caps), length = 0.03 + Double(rng.below(rng.chance(50) ? 100 : 900)) / 1000
            var events: [InputEvent] = []
            t += 0.05                                        // a finger's quickest way back to the glass
            if slides, length < 0.15 {
                t += length
                events += h.activated(u, latched: locked, at: t)
                let late = Double(rng.below(41)) / 1000
                events += h.touchDown(u, latched: locked, at: t + late) + h.touchUp(u, at: t + late)
                mac.send(events, from: a); quick += 1
                t += late
            } else {
                let began = h.touchDown(u, latched: locked, at: slides ? t + 0.15 : t)
                mac.send(began, from: a)
                if mac.down[KeyStrokes.virtualKeys[u]!] != locked.rawValue { wrong += 1 }
                t += length
                let ended = rng.chance(50)
                    ? h.touchUp(u, at: t) + h.activated(u, latched: locked, at: t + Double(rng.below(30)) / 1000)
                    : h.activated(u, latched: locked, at: t) + h.touchUp(u, at: t + 0.002)
                mac.send(ended, from: a); held += 1
                events = began + ended
            }
            if events != KeyChord.press(u, with: locked) || !mac.down.isEmpty { wrong += 1 }
            t += Double(rng.below(300)) / 1000
        }
    }
    check(wrong == 0 && quick > 2000 && held > 5000, "random taps and holds, told in either order: \(wrong) of \(quick) quick taps and \(held) touches not one press")
}
// Held on this Mac and on one from before 2026-09-27 (which posts each key's flags as they come): the
// key is down on the Mac from the touch to the release, carrying what was latched, and nothing is left
// held after; for every latch and every held cap.
do {
    var combos = 0, ok = true
    for bits in 0..<16 {
        var latched: KeyModifiers = []
        if bits & 1 != 0 { latched.insert(.control) }
        if bits & 2 != 0 { latched.insert(.shift) }
        if bits & 4 != 0 { latched.insert(.option) }
        if bits & 8 != 0 { latched.insert(.command) }
        for u in [uEsc, uTab, uLeft, uRight, uUp, uDown] {
            var mac = Mac(), old = OldMac(); let a = Conn()
            var h = HeldCap()
            let downs = h.touchDown(u, latched: latched, at: 1.0)
            mac.send(downs, from: a); old.send(downs)
            let k = KeyStrokes.virtualKeys[u]!
            let heldNow = mac.down[k] == latched.rawValue && old.down[k] == latched.rawValue
            let ups = h.touchUp(u, at: 2.0) + tap
            mac.send(ups, from: a); old.send(ups)
            if !(heldNow && mac.down.isEmpty && mac.table == 0 && mac.broken.isEmpty && old.down.isEmpty && old.table == 0) {
                ok = false; print("FAIL: \(u) held with \(names(latched.rawValue)): this Mac \(mac.log), older \(old.log)")
            }
            combos += 1
        }
    }
    check(ok && combos == 96, "96 held caps on this Mac and an older one: down while held, nothing left after")
}
// Random key row sessions: fingers landing on and leaving the six caps (two at once), their actions in
// the window or not, activations with no touch, latches made and spent as the key row spends them, and
// the row leaving the screen. Whenever no cap is down, nothing is held on this Mac or an older one;
// while one is down its key is the one down on the Mac, with what it went down with.
do {
    var rng = Rng(state: 0xCA95_4E1D)
    var broken = 0, sessions = 0, holds = 0, presses = 0
    let caps: [UInt16] = [uEsc, uTab, uLeft, uRight, uUp, uDown]
    for run in 0..<2000 {
        var mac = Mac(), old = OldMac(); let a = Conn()
        var h = HeldCap()
        var latched: KeyModifiers = []
        var t = 1.0
        var fingers: [UInt16] = []
        var problem: String?
        func send(_ events: [InputEvent]) { mac.send(events, from: a); old.send(events) }
        for step in 0..<(10 + rng.below(40)) {
            t += Double(rng.below(400)) / 1000
            switch rng.below(9) {
            case 0, 1, 2:
                let u = rng.pick(caps)
                let events = h.touchDown(u, latched: latched, at: t)
                send(events)
                if HeldCap.spendsLatch(events) { latched = []; holds += 1 }
                if !fingers.contains(u) { fingers.append(u) }
            case 3, 4:
                if let u = fingers.isEmpty ? nil : fingers[rng.below(fingers.count)] {
                    // The release: the press's end and the Button's action, in either order, or the end alone
                    // (the finger slid off the cap).
                    let action = rng.chance(70), first = rng.chance(50)
                    if action && first { send(h.activated(u, latched: latched, at: t)) }
                    send(h.touchUp(u, at: t))
                    fingers.removeAll { $0 == u }
                    if action && !first { t += Double(rng.below(30)) / 1000; send(h.activated(u, latched: latched, at: t)) }
                }
            case 5:
                let u = rng.pick(caps)
                if !fingers.contains(u) {
                    let events = h.activated(u, latched: latched, at: t + 1)
                    t += 1
                    send(events)
                    if HeldCap.spendsLatch(events) { latched = []; presses += 1 }
                }
            case 6, 7:
                latched.formSymmetricDifference(rng.pick([KeyModifiers.control, .shift, .option, .command]))
            default:
                if rng.chance(30) { send(h.releaseAll()); fingers = [] }
            }
            let modifierKeysDown = mac.down.keys.filter { macModifiers[$0] != nil }
            if let held = h.down {
                let k = KeyStrokes.virtualKeys[held.usage]!
                let others = mac.down.keys.filter { macModifiers[$0] == nil && $0 != k }
                if mac.down[k] != held.modifiers.rawValue || !others.isEmpty || old.down[k] != held.modifiers.rawValue {
                    problem = "step \(step): cap \(held.usage) down with \(names(held.modifiers.rawValue)), the Mac has \(mac.down)"
                }
            } else if !mac.down.isEmpty || mac.table & modifierBits != 0 || !old.down.isEmpty || old.table & modifierBits != 0 || !modifierKeysDown.isEmpty {
                problem = "step \(step): no cap down, yet this Mac has \(mac.down) (\(names(mac.table))), an older one \(old.down)"
            }
            if !mac.broken.isEmpty { problem = "step \(step): " + mac.broken[0] }
            if problem != nil { break }
        }
        if let problem { broken += 1; if broken <= 3 { print("FAIL: key row run \(run): \(problem)") } }
        sessions += 1
    }
    check(broken == 0, "key row sessions: \(broken) of \(sessions) left something held or the wrong key down")
    check(holds > 10_000 && presses > 1_000, "the sessions hold caps and press them: \(holds) holds, \(presses) presses")
}

// MARK: The device's hardware keyboard (ForwardedKeys)

/// A hardware keyboard on this device and what UIKit tells InputOverlayView: the modifiers held after
/// each change, or, `before`, from before it (so a modifier's release still carries its own flag and
/// its press does not yet).
struct Keyboard {
    var physical: [UInt16] = []
    var before = false
    var forwarded = ForwardedKeys()
    /// Who types the characters as each key goes down (KeyTyping: the overlay asks it at each press):
    /// iPadOS's text system, as before, unless a test says the Mac.
    var typing = KeyTyping.text
    /// Whether the session's Mac has the ISO keyboards' two extra keys (ISOKeys.macHasThem of its window
    /// list's `keyRepeat`; the overlay asks at each press): not, as every Mac before, unless a test says so.
    var macHasISOKeys = false
    /// Whether the session's Mac has Kana and Eisu (LanguageKeys.macHasThem of its window list's `keyRepeat`): not,
    /// as every Mac before, unless a test says so.
    var macHasLanguageKeys = false
    /// Caps Lock on: the iPad's own state, which its key toggles (that key is the text system's whoever
    /// types, and types nothing), carried in UIKit's flags as alphaShift.
    var capsLockOn = false
    /// The clock UIPress timestamps and the key commands' firing share (systemUptime).
    var time: Double = 1000
    var flags: UInt64 {
        physical.reduce(capsLockOn ? capsLock : 0) { $0 | (KeyModifiers.flag(forKey: $1)?.rawValue ?? 0) }
    }
    /// What the overlay does with an answer of `pressed` or `released`: to the Mac, to the text system
    /// (a character typed; a modifier alone, Caps Lock or a key's up types nothing), or nowhere.
    func outcome(_ p: ForwardedKeys.Press, _ u: UInt16, down: Bool) -> [InputEvent] {
        switch p {
        case .send(let e): return [e]
        case .text: return down && KeyModifiers.flag(forKey: u) == nil && u != uCapsLock ? [.text("x")] : []
        case .swallow: return []
        }
    }
    /// A key pressed, as pressesBegan has it (`pressed`): its down if it goes to the Mac as a key, else
    /// a character typed. Unseen (the overlay not taking keys), nothing. Caps Lock's press toggles it.
    mutating func press(_ u: UInt16, seen: Bool = true) -> [InputEvent] {
        guard !physical.contains(u) else { return [] }
        let was = flags
        physical.append(u)
        time += 0.2
        if u == uEsc { escSeen = seen }
        if u == uCapsLock { capsLockOn.toggle() }
        guard seen else { return [] }
        return outcome(forwarded.pressed(u, modifiers: before ? was : flags, at: time, typing: typing, macHasISOKeys: macHasISOKeys,
                                         macHasLanguageKeys: macHasLanguageKeys), u, down: true)
    }
    mutating func release(_ u: UInt16, seen: Bool = true) -> [InputEvent] {
        guard let i = physical.firstIndex(of: u) else { return [] }
        physical.remove(at: i)
        time += 0.2
        guard seen else { return [] }
        // UIKit's flags at a release: the up carries the modifier keys down on the Mac instead.
        return outcome(forwarded.released(u), u, down: false)
    }
    /// A press cancelled: the same up.
    mutating func cancel(_ u: UInt16) -> [InputEvent] {
        guard let i = physical.firstIndex(of: u) else { return [] }
        physical.remove(at: i)
        return outcome(forwarded.released(u), u, down: false)
    }

    /// How a device hands over a hardware Escape (InputOverlayView): `.commandOnly` keeps it from
    /// pressesBegan and fires the key command (the reported iPad); `.pressFirst` gives pressesBegan the
    /// press and fires the command only when pressesBegan hands it on (the iOS 27 simulator: never,
    /// as the overlay keeps Esc, but a device might fire both); `.commandFirst` fires the command, then
    /// gives pressesBegan the same press.
    enum EscOrder { case commandOnly, pressFirst, commandFirst }

    /// Esc pressed with what is held, its key command firing 2 ms after the press, in `order`. The
    /// command fires with UIKit's flags.
    mutating func esc(_ order: EscOrder) -> [InputEvent] {
        guard !physical.contains(uEsc) else { return [] }
        let held = flags
        physical.append(uEsc)
        time += 0.2
        let pressedAt = time, firedAt = time + 0.002
        switch order {
        case .commandOnly:
            escSeen = false
            return forwarded.commanded(uEsc, modifiers: held, at: firedAt)
        case .pressFirst:
            escSeen = true
            return outcome(forwarded.pressed(uEsc, modifiers: held, at: pressedAt, typing: typing), uEsc, down: true)
                + forwarded.commanded(uEsc, modifiers: held, at: firedAt)
        case .commandFirst:
            escSeen = true
            return forwarded.commanded(uEsc, modifiers: held, at: firedAt)
                + outcome(forwarded.pressed(uEsc, modifiers: held, at: pressedAt, typing: typing), uEsc, down: true)
        }
    }
    /// Whether pressesBegan saw the last Esc, so pressesEnded sees its release too.
    var escSeen = true
    /// Esc let go: pressesEnded only where pressesBegan had the press.
    mutating func releaseEsc() -> [InputEvent] { release(uEsc, seen: escSeen) }
}

// Which keys go to the Mac as keys: the ones the text system never delivers, ⌘, ⌃ and ⌥ themselves,
// any key while ⌘, ⌃ or ⌥ is held, and return and tab with shift (their "\n" and "\t" carry none);
// shift alone otherwise makes characters.
check([uLeft, uRight, 0x51, 0x52, uEsc, 0x4C, 0x4A, 0x4D, 0x4B, 0x4E, 0x3A, 0x45, uLCmd, uRCmd, uLCtrl, uRCtrl, uLOpt, uROpt]
        .allSatisfy { ForwardedKeys.goesAsKey($0, modifiers: 0, typing: .text) },
      "arrows, escape, forward delete, home, end, page up and down, F1 and F12, ⌘, ⌃, ⌥: as keys")
check(![uS, uSpace, 0x2A, uLShift, uRShift, 0x39].contains { ForwardedKeys.goesAsKey($0, modifiers: shift | capsLock, typing: .text) },
      "letters, space, delete, shift and caps lock with shift: to the text system")
check([uReturn, 0x2B].allSatisfy { ForwardedKeys.goesAsKey($0, modifiers: shift, typing: .text)
                                   && ForwardedKeys.goesAsKey($0, modifiers: shift | capsLock, typing: .text) },
      "return and tab with shift: as keys (the text system's \\n and \\t carry no shift)")
check(![uReturn, 0x2B].contains { ForwardedKeys.goesAsKey($0, modifiers: 0, typing: .text) || ForwardedKeys.goesAsKey($0, modifiers: capsLock, typing: .text) },
      "return and tab alone, or with caps lock: to the text system (an IME's return confirms its text)")
// ⇧Return and ⇧Tab: the key's down carries shift (the text system's, so no shift key went), its up
// the keys down: none; either Mac is left nothing.
for (u, name) in [(uReturn, "⇧Return"), (UInt16(0x2B), "⇧Tab")] {
    var kb = Keyboard()
    let events = kb.press(uLShift) + kb.press(u) + kb.release(u) + kb.release(uLShift)
    check(events == [key(u, true, shift), key(u, false, 0)], "\(name): \(events)")
    var mac = Mac(), old = OldMac(); let a = Conn()
    mac.send(events + tap, from: a); old.send(events + tap)
    check(mac.table == 0 && mac.broken.isEmpty && old.table == 0 && old.log.last == .pointer(0), "\(name) leaves nothing on either Mac")
}
check([uS, uSpace, uReturn, uLShift].allSatisfy { ForwardedKeys.goesAsKey($0, modifiers: command, typing: .text)
                                                  && ForwardedKeys.goesAsKey($0, modifiers: option, typing: .text)
                                                  && ForwardedKeys.goesAsKey($0, modifiers: control, typing: .text) },
      "any key while ⌘, ⌃ or ⌥ is held: as a key")

// ⌘C, ⌘ let go last: the ⌘ key's up goes to the Mac although UIKit no longer says command.
for before in [false, true] {
    var kb = Keyboard(); kb.before = before
    let events = kb.press(uLCmd) + kb.press(uC) + kb.release(uC) + kb.release(uLCmd)
    check(events == [key(uLCmd, true, command), key(uC, true, command), key(uC, false, before ? command : command), key(uLCmd, false, 0)],
          "⌘C (UIKit's flags \(before ? "before" : "after") each change): \(events)")
    var mac = Mac(), old = OldMac(); let a = Conn()
    mac.send(events + tap, from: a); old.send(events + tap)
    check(mac.table == 0 && mac.broken.isEmpty && old.table == 0 && old.log.last == .pointer(0), "⌘C leaves nothing on either Mac")
    check(kb.forwarded.down.isEmpty, "nothing forwarded is down")
}
// ⌘ let go before C: C's up still goes (its down did), with what UIKit says then.
do {
    var kb = Keyboard()
    let events = kb.press(uLCmd) + kb.press(uC) + kb.release(uLCmd) + kb.release(uC)
    check(events == [key(uLCmd, true, command), key(uC, true, command), key(uLCmd, false, 0), key(uC, false, 0)], "⌘ let go before C: \(events)")
}
// C pressed alone goes to the text system, and its up too, even while ⌘ is held by then.
do {
    var kb = Keyboard()
    let events = kb.press(uC) + kb.press(uLCmd) + kb.release(uC) + kb.release(uLCmd)
    check(events == [.text("x"), key(uLCmd, true, command), key(uLCmd, false, 0)], "C, then ⌘, C up, ⌘ up: \(events)")
}
// Shift held before ⌘ (shift alone is the text system's): the shortcut's down has both, but ⌘'s own
// key and every up carry only the modifier keys down on the Mac, so an older Mac is left no shift.
do {
    var kb = Keyboard()
    let events = kb.press(uLShift) + kb.press(uLCmd) + kb.press(uS) + kb.release(uS) + kb.release(uLCmd) + kb.release(uLShift)
    check(events == [key(uLCmd, true, command), key(uS, true, shift | command), key(uS, false, command), key(uLCmd, false, 0)],
          "⇧, then ⌘S: \(events)")
    var mac = Mac(), old = OldMac(); let a = Conn()
    mac.send(events + tap, from: a); old.send(events + tap)
    check(mac.table == 0 && mac.broken.isEmpty && old.table == 0 && old.log.last == .pointer(0), "⇧⌘S leaves nothing on either Mac")
}
// ⌘ let go before S while shift is still held: S's up carries nothing (shift is the text system's),
// so an older Mac is left no shift either.
do {
    var kb = Keyboard()
    let events = kb.press(uLShift) + kb.press(uLCmd) + kb.press(uS) + kb.release(uLCmd) + kb.release(uS) + kb.release(uLShift)
    check(events == [key(uLCmd, true, command), key(uS, true, shift | command), key(uLCmd, false, 0), key(uS, false, 0)],
          "⇧⌘S, ⌘ let go first: \(events)")
    var old = OldMac()
    old.send(events + tap)
    check(old.table == 0 && old.log.last == .pointer(0), "an older Mac is left nothing: \(old.log)")
}
// Left and right ⌘: the left's up keeps command while the right is down.
do {
    var kb = Keyboard()
    let events = kb.press(uLCmd) + kb.press(uRCmd) + kb.release(uLCmd) + kb.release(uRCmd)
    check(events == [key(uLCmd, true, command), key(uRCmd, true, command), key(uLCmd, false, command), key(uRCmd, false, 0)],
          "left and right ⌘: \(events)")
}
// A press cancelled (the app going to the background with ⌘ and C held): C's up with command, then ⌘'s.
do {
    var kb = Keyboard()
    let events = kb.press(uLCmd) + kb.press(uC) + kb.cancel(uC) + kb.cancel(uLCmd)
    check(events == [key(uLCmd, true, command), key(uC, true, command), key(uC, false, command), key(uLCmd, false, 0)],
          "⌘C cancelled: \(events)")
    check(kb.cancel(uS).isEmpty, "a press never made: nothing")
}
// The overlay no longer taking keys (the Settings panel, the tour) while ⌥, ⌘ and ← are down: every
// key down on the Mac goes up, the last pressed first; releases after that are the text system's.
do {
    var kb = Keyboard()
    _ = kb.press(uLOpt) + kb.press(uLCmd) + kb.press(uLeft)
    let ups = kb.forwarded.releaseAll()
    check(ups == [key(uLeft, false, option | command), key(uLCmd, false, option), key(uLOpt, false, 0)], "releaseAll: \(ups)")
    check(kb.forwarded.down.isEmpty && kb.forwarded.releaseAll().isEmpty, "then nothing is down")
    check(kb.release(uLCmd).isEmpty, "a release after that: nothing")
}

// Esc through its key command (#67): down and up at once, as the press would have sent them.
do {
    var kb = Keyboard()
    let events = kb.esc(.commandOnly) + kb.releaseEsc()
    check(events == [key(uEsc, true, 0), key(uEsc, false, 0)], "Esc by its key command alone: \(events)")
    check(kb.forwarded.down.isEmpty && kb.forwarded.swallowed.isEmpty, "then nothing is down or swallowed")
}
// ⇧Esc: the down carries shift (the text system's, so no shift key went), the up the keys down: none.
do {
    var kb = Keyboard()
    let events = kb.press(uLShift) + kb.esc(.commandOnly) + kb.releaseEsc() + kb.release(uLShift)
    check(events == [key(uEsc, true, shift), key(uEsc, false, 0)], "⇧Esc by its key command: \(events)")
    var mac = Mac(), old = OldMac(); let a = Conn()
    mac.send(events + tap, from: a); old.send(events + tap)
    check(mac.table == 0 && mac.broken.isEmpty && old.table == 0 && old.log.last == .pointer(0), "⇧Esc leaves nothing on either Mac")
}
// ⌘Esc, ⌘ forwarded first: Esc's down and up both carry command (⌘ is down on the Mac), then ⌘'s up.
do {
    var kb = Keyboard()
    let events = kb.press(uLCmd) + kb.esc(.commandOnly) + kb.releaseEsc() + kb.release(uLCmd)
    check(events == [key(uLCmd, true, command), key(uEsc, true, command), key(uEsc, false, command), key(uLCmd, false, 0)],
          "⌘Esc by its key command: \(events)")
    var mac = Mac(), old = OldMac(); let a = Conn()
    mac.send(events + tap, from: a); old.send(events + tap)
    check(mac.table == 0 && mac.broken.isEmpty && old.table == 0 && old.log.last == .pointer(0), "⌘Esc leaves nothing on either Mac")
}
// The two channels with one key press: the press first, then its command (sends nothing; the press's up
// follows), or the command first, then its press (swallowed, and its up): one Esc either way.
for order in [Keyboard.EscOrder.pressFirst, .commandFirst] {
    var kb = Keyboard()
    let events = kb.esc(order) + kb.releaseEsc()
    check(events == [key(uEsc, true, 0), key(uEsc, false, 0)], "Esc through both channels (\(order)): sent once: \(events)")
    check(kb.forwarded.down.isEmpty && kb.forwarded.swallowed.isEmpty, "Esc through both channels (\(order)): nothing left")
}
// The press the command sent is the one no later than it: a later Esc is a new press, sent.
do {
    var kb = Keyboard()
    _ = kb.esc(.commandFirst) + kb.releaseEsc()
    let again = kb.press(uEsc) + kb.release(uEsc)
    check(again == [key(uEsc, true, 0), key(uEsc, false, 0)], "a later Esc press after a command's: sent: \(again)")
}
// Held, the command repeats: each repeat a down and up; the press it came with swallowed with its up.
do {
    var f = ForwardedKeys()
    let first = f.commanded(uEsc, modifiers: 0, at: 5.0)
    let repeated = f.commanded(uEsc, modifiers: 0, at: 5.5)
    let press = f.pressed(uEsc, modifiers: 0, at: 4.999, typing: .text)
    let up = f.released(uEsc)
    check(first == [key(uEsc, true, 0), key(uEsc, false, 0)] && repeated == first && press == .swallow && up == .swallow,
          "a repeating command and its one press: \(first) \(repeated) \(press) \(up)")
    check(f.released(uEsc) == .text, "a second release of a swallowed press: the text system's")
}
// Esc down through pressesBegan (held): the command sends nothing while it is down.
do {
    var f = ForwardedKeys()
    let down = f.pressed(uEsc, modifiers: 0, at: 1.0, typing: .text)
    let command = f.commanded(uEsc, modifiers: 0, at: 1.1)
    let up = f.released(uEsc)
    check(down == .send(key(uEsc, true, 0)) && command.isEmpty && up == .send(key(uEsc, false, 0)),
          "the command while the press holds Esc down: nothing: \(down) \(command) \(up)")
}
// The overlay letting go (the Settings panel, the tour) forgets a swallowed press: UIKit sends no up.
do {
    var f = ForwardedKeys()
    _ = f.commanded(uEsc, modifiers: 0, at: 2.0)
    _ = f.pressed(uEsc, modifiers: 0, at: 1.99, typing: .text)
    check(f.swallowed == [uEsc], "a swallowed press is remembered")
    check(f.releaseAll().isEmpty && f.swallowed.isEmpty, "releaseAll forgets it")
}
// `pressed` and `released` are `began` and `ended` for every other key.
do {
    var f = ForwardedKeys()
    check(f.pressed(uS, modifiers: 0, at: 1, typing: .text) == .text && f.pressed(uLeft, modifiers: 0, at: 1, typing: .text) == .send(key(uLeft, true, 0))
          && f.released(uLeft) == .send(key(uLeft, false, 0)) && f.released(uS) == .text,
          "pressed and released for S and ←")
    check(f.commanded(uS, modifiers: 0, at: 2).isEmpty, "a key the text system takes: no command sends it")
}
// The ⌘ shortcuts' key commands on a Mac running the iPad app (#129: ⌘W, ⌘C, ⌘V, ⌘X, ⌘Z, ⌘A and the rest,
// each with ⇧, ⌃ and ⌥): each command's character and the key a US keyboard types it with, sent through
// `commanded` once whichever channel brings the press, and nothing left held on either Mac.
do {
    check(ForwardedKeys.shortcutUsage(forInput: "w") == 0x1A && ForwardedKeys.shortcutUsage(forInput: "W") == 0x1A
          && ForwardedKeys.shortcutUsage(forInput: "c") == uC && ForwardedKeys.shortcutUsage(forInput: "v") == 0x19
          && ForwardedKeys.shortcutUsage(forInput: "x") == 0x1B && ForwardedKeys.shortcutUsage(forInput: "z") == uZ
          && ForwardedKeys.shortcutUsage(forInput: "a") == uA && ForwardedKeys.shortcutUsage(forInput: ",") == 0x36
          && ForwardedKeys.shortcutUsage(forInput: nil) == nil && ForwardedKeys.shortcutUsage(forInput: "?") == nil
          && ForwardedKeys.shortcutUsage(forInput: "") == nil && ForwardedKeys.shortcutUsage(forInput: "ww") == nil,
          "shortcutUsage: a command's character, either case, to its key; nothing for any other input (#129)")
    check(ForwardedKeys.shortcutCommandKeys.allSatisfy {
              $0.input.count == 1 && ForwardedKeys.characterUsages.contains($0.usage)
                  && KeyStrokes.virtualKeys[$0.usage] != nil
                  && ForwardedKeys.shortcutUsage(forInput: $0.input) == $0.usage
          }, "every shortcut command key is a character usage every Sill for Mac answers to (#129)")
    // Each entry against a US keyboard's own keys, written out another way: the letters from A's usage on,
    // the digits from 1's with 0 last, the punctuation keys one by one. A wrong usage sends another key.
    func usKey(_ c: Character) -> UInt16? {
        if let a = c.asciiValue, (97...122).contains(a) { return 0x04 + UInt16(a - 97) }
        if let a = c.asciiValue, (49...57).contains(a) { return 0x1E + UInt16(a - 49) }
        let others: [Character: UInt16] = ["0": 0x27, "-": 0x2D, "=": 0x2E, "[": 0x2F, "]": 0x30, "\\": 0x31,
                                           ";": 0x33, "'": 0x34, "`": 0x35, ",": 0x36, ".": 0x37, "/": 0x38]
        return others[c]
    }
    let table = ForwardedKeys.shortcutCommandKeys
    let offKey = table.filter { $0.input.count != 1 || usKey(Character($0.input)) != $0.usage }
    check(offKey.isEmpty, "each command's character goes as the key a US keyboard types it with (#129): "
          + offKey.map { "\($0.input) as \(String($0.usage, radix: 16))" }.joined(separator: ", "))
    check(Set(table.map(\.input)).count == table.count && Set(table.map(\.usage)).count == table.count,
          "each character once, each key once (#129)")
    check(table.allSatisfy { $0.input == $0.input.lowercased() }, "each character as UIKit names a key command's: lowercase, ⇧ a flag (#129)")
    check(["w", "c", "v", "x", "z", "a"].allSatisfy { ForwardedKeys.shortcutUsage(forInput: $0) != nil },
          "the shortcuts #129 named: ⌘W, ⌘C, ⌘V, ⌘X, ⌘Z and ⌘A")
    check(ForwardedKeys.shortcutUsage(forInput: "q") == nil, "never ⌘Q: it quits Sill on this Mac (#129)")

    var f = ForwardedKeys()
    let cmdW = f.commanded(0x1A, modifiers: command, at: 3.0)
    let pressW = f.pressed(0x1A, modifiers: command, at: 2.999, typing: .keys)
    let upW = f.released(0x1A)
    check(cmdW == [key(0x1A, true, command), key(0x1A, false, 0)] && pressW == .swallow && upW == .swallow,
          "⌘W via priority key command: sent once, duplicate press and release swallowed (#129): \(cmdW)")
    _ = onBothMacs(cmdW, "⌘W via priority key command")

    // As a Mac hands them over: ⌘, and ⇧, ⌃ or ⌥ with it, down through pressesBegan (each its own key, or
    // ⇧ the text system's while iPadOS types), then the key's command fires (with its own flags, which
    // carry no caps lock), and pressesBegan may or may not get the same press after it, then everything
    // comes up: the Mac gets the shortcut once, its key carrying every flag of the command, then nothing
    // is left down on this Mac or on one from before, and nothing waits in `ForwardedKeys`. Every key,
    // every combination of the three, both typists, Caps Lock off and on, and both orders.
    let combos: [(name: String, keys: [UInt16], flags: UInt64)] = (0..<8).map { mask in
        var name = "", keys: [UInt16] = [uLCmd], flags = command
        if mask & 1 != 0 { name += "⇧"; keys.append(uLShift); flags |= shift }
        if mask & 2 != 0 { name += "⌃"; keys.append(uLCtrl); flags |= control }
        if mask & 4 != 0 { name += "⌥"; keys.append(uLOpt); flags |= option }
        return (name + "⌘", keys, flags)
    }
    var sequences = 0, wrong: [String] = []
    for entry in table {
        guard let virtualKey = KeyStrokes.virtualKeys[entry.usage] else { continue }
        for combo in combos {
            for typing in [KeyTyping.keys, .text] {
                for capsOn in [false, true] {
                    for pressAfter in [false, true] {
                        var kb = Keyboard(); kb.typing = typing; kb.capsLockOn = capsOn
                        var events: [InputEvent] = []
                        for m in combo.keys { events += kb.press(m) }
                        kb.time += 0.2
                        let firedAt = kb.time
                        events += kb.forwarded.commanded(entry.usage, modifiers: combo.flags, at: firedAt)
                        let what = "\(combo.name)\(entry.input) (\(typing), caps lock \(capsOn ? "on" : "off"), "
                            + (pressAfter ? "its press after the command)" : "the command alone)")
                        if pressAfter {
                            let press = kb.forwarded.pressed(entry.usage, modifiers: kb.flags, at: firedAt - 0.002, typing: typing)
                            let up = kb.forwarded.released(entry.usage)
                            if press != .swallow || up != .swallow { wrong.append("\(what): the press \(press), its up \(up)") }
                        }
                        for m in combo.keys.reversed() { events += kb.release(m) }
                        sequences += 1
                        // onBothMacs' test, without a check of its own for each of these sequences.
                        var mac = Mac(), old = OldMac(); let a = Conn()
                        mac.send(events, from: a); old.send(events)
                        let posted = mac.log
                        mac.send(tap, from: a); old.send(tap)
                        if !(mac.table == 0 && mac.broken.isEmpty && mac.down.isEmpty && old.table == 0 && old.down.isEmpty
                             && old.log.last == .pointer(0)) {
                            wrong.append("\(what) left something on a Mac: \(mac.log) / \(old.log)")
                        }
                        let downs = posted.filter { if case .key(virtualKey, true, _) = $0 { return true } else { return false } }
                        let ups = posted.filter { if case .key(virtualKey, false, _) = $0 { return true } else { return false } }
                        if downs.count != 1 || ups.count != 1 {
                            wrong.append("\(what): \(downs.count) downs and \(ups.count) ups of key \(virtualKey): \(posted)")
                        } else if case .key(_, _, let carried) = downs[0], carried & modifierBits != combo.flags {
                            wrong.append("\(what): its key carried \(names(carried)), not \(names(combo.flags))")
                        }
                        if !kb.forwarded.down.isEmpty || !kb.forwarded.swallowed.isEmpty {
                            wrong.append("\(what): left \(kb.forwarded.down) down and \(kb.forwarded.swallowed) swallowed")
                        }
                    }
                }
            }
        }
    }
    check(wrong.isEmpty && sequences == table.count * 64,
          "\(sequences) shortcut sequences as a Mac hands them over: each the shortcut once, every flag on its key, nothing left (#129)"
            + (wrong.isEmpty ? "" : ": " + wrong.prefix(3).joined(separator: "; ")))

    // The press first (pressesBegan has ⌘W, as on an iPad), then the command: the command sends nothing,
    // and the press's own up follows; then W alone is a new press, sent as it is.
    do {
        var kb = Keyboard(); kb.typing = .keys
        var events = kb.press(uLCmd) + kb.press(0x1A)
        let late = kb.forwarded.commanded(0x1A, modifiers: command, at: kb.time + 0.002)
        events += late + kb.release(0x1A) + kb.release(uLCmd)
        check(late.isEmpty && events == [key(uLCmd, true, command), key(0x1A, true, command), key(0x1A, false, command), key(uLCmd, false, 0)],
              "⌘W, the press first: the command sends nothing, the press's up follows (#129): \(events)")
        let w = kb.press(0x1A) + kb.release(0x1A)
        check(w == [key(0x1A, true, 0), key(0x1A, false, 0)], "then W alone while the Mac types: sent as it is (#129): \(w)")
        _ = onBothMacs(events + w, "⌘W, the press first, then W")
    }
    // The command first and alone (the press never reaches pressesBegan), then W typed alone later: a new
    // press, never swallowed for the command's.
    for typing in [KeyTyping.keys, .text] {
        var kb = Keyboard(); kb.typing = typing
        kb.time += 0.2
        var events = kb.press(uLCmd)
        kb.time += 0.2
        events += kb.forwarded.commanded(0x1A, modifiers: command, at: kb.time) + kb.release(uLCmd)
        let w = kb.press(0x1A) + kb.release(0x1A)
        check(events == [key(uLCmd, true, command), key(0x1A, true, command), key(0x1A, false, command), key(uLCmd, false, 0)]
              && w == (typing == .keys ? [key(0x1A, true, 0), key(0x1A, false, 0)] : [.text("x")]),
              "⌘W by its command alone, then W (\(typing)): the shortcut once, then W as it is (#129): \(events) \(w)")
    }
}

// MARK: Who types a hardware keyboard's characters (KeyTyping, #162's letters)

// While the Mac types them (`.keys`: a keyboard in the Latin alphabet selected on the iPad, nothing
// composed, nothing latched), every key that types a character goes to the Mac as a key, so the Mac
// repeats a held one and its own layout and dead keys apply; otherwise (`.text`) they go to iPadOS's text
// system, as before, and while an input method composes (`.composing`) the overlay hands every key to it
// before ForwardedKeys is asked (here, as the text system's).
let characterKeys = Set(0x04...0x1D).union(0x1E...0x27).union([uReturn, uDelete, uTab, uSpace]).union(0x2D...0x31)
    .union(0x33...0x38).union([uLShift, uRShift])
check(ForwardedKeys.characterUsages == characterKeys,
      "the character keys: the letters, the digits, Return, Delete, Tab, Space, - = [ ] \\ ; ' ` , . / and Shift's two: "
        + "\(ForwardedKeys.characterUsages.sorted().map { String($0, radix: 16) })")
check(characterKeys.allSatisfy { keysBefore[$0] != nil },
      "every character key is a key every Sill for Mac answers to (none is dropped by a Mac from before)")
check(characterKeys.allSatisfy { ForwardedKeys.goesAsKey($0, modifiers: 0, typing: .keys)
                                 && ForwardedKeys.goesAsKey($0, modifiers: shift | capsLock, typing: .keys) },
      "while the Mac types: every character key as a key, with shift or caps lock too")
check(!characterKeys.subtracting(ForwardedKeys.keyUsages).contains { u in
          [KeyTyping.text, .composing].contains { ForwardedKeys.goesAsKey(u, modifiers: 0, typing: $0)
                                                  || (u != uReturn && u != uTab && ForwardedKeys.goesAsKey(u, modifiers: shift | capsLock, typing: $0)) } },
      "while iPadOS types: the character keys to the text system, as before (⇧Return and ⇧Tab aside)")
check(ForwardedKeys.keyUsages.allSatisfy { u in [KeyTyping.keys, .text, .composing].allSatisfy { ForwardedKeys.goesAsKey(u, modifiers: 0, typing: $0) } },
      "the keys the text system never delivers: as keys whoever types")
check(characterKeys.allSatisfy { u in [KeyTyping.keys, .text].allSatisfy { ForwardedKeys.goesAsKey(u, modifiers: command, typing: $0)
                                                                         && ForwardedKeys.goesAsKey(u, modifiers: option, typing: $0) } },
      "a character key with ⌘ or ⌥: a shortcut, as a key whoever types")
// Caps Lock, the keypad, the ISO keyboards' Non-US # and \ and the international keys: no Sill for Mac
// before has a key for the last three (KeyStrokes.virtualKeys), and Caps Lock is the iPad's own state.
let textAlways: [UInt16] = [uCapsLock, 0x32, 0x64, 0x53, 0x54, 0x58, 0x59, 0x62, 0x63, 0x67, 0x85, 0x87, 0x89]
check(!textAlways.contains { ForwardedKeys.goesAsKey($0, modifiers: 0, typing: .keys) || ForwardedKeys.goesAsKey($0, modifiers: shift, typing: .keys) },
      "Caps Lock, the keypad, Non-US # and \\, the international keys: the text system's whoever types")
check(textAlways.filter { $0 != uCapsLock }.allSatisfy { keysBefore[$0] == nil },
      "the keys left to the text system are ones a Mac from before has no key for (but Caps Lock)")
check(textAlways.allSatisfy { u in [false, true].allSatisfy { !ForwardedKeys.goesAsKey(u, modifiers: 0, typing: .keys, macHasISOKeys: $0) } },
      "and they stay the text system's alone on a Mac with the ISO keys too")

// The ISO keyboards' two extra keys with ⌥ (asked for by mail: on a Spanish keyboard the backslash is ⌥ with the key
// left of 1, Apple's Non-US \, and a Mac before them dropped it as a key, as every ⌥ chord went). To a Mac without them
// iPadOS's text system types the character, ⇧ or caps lock or not, whoever types the rest; with ⌘ or ⌃ it is a key, a
// shortcut; to a Mac with them (`keyRepeat` 2 or more) ⌥ with them is a key too, so its own layout types it. Alone or
// with ⇧ they stay the text system's, as before. Every other key's ⌥ chord is a key, as before.
for u in ISOKeys.usages.sorted() {
    for typing in [KeyTyping.keys, .text] {
        check([option, option | shift, option | capsLock, option | shift | capsLock].allSatisfy { !ForwardedKeys.goesAsKey(u, modifiers: $0, typing: typing) },
              "usage \(u) with ⌥, ⇧ or caps lock or not, to a Mac without the ISO keys: the text system's (\(typing))")
        check([command, control, command | option, control | option, command | shift, command | control | option | shift, control | capsLock]
                .allSatisfy { m in [false, true].allSatisfy { ForwardedKeys.goesAsKey(u, modifiers: m, typing: typing, macHasISOKeys: $0) } },
              "usage \(u) with ⌘ or ⌃: a key, a shortcut, whoever has them (\(typing))")
        check([option, option | shift, option | capsLock].allSatisfy { ForwardedKeys.goesAsKey(u, modifiers: $0, typing: typing, macHasISOKeys: true) },
              "usage \(u) with ⌥ to a Mac with the ISO keys: a key (\(typing))")
        check([0, shift, capsLock].allSatisfy { m in [false, true].allSatisfy { !ForwardedKeys.goesAsKey(u, modifiers: m, typing: typing, macHasISOKeys: $0) } },
              "usage \(u) alone, with ⇧ or caps lock: the text system's whoever has them (\(typing))")
    }
}
check(Set<UInt16>(0x04...0xE7).subtracting(ISOKeys.usages).allSatisfy { u in
          [false, true].allSatisfy { ForwardedKeys.goesAsKey(u, modifiers: option, typing: .text, macHasISOKeys: $0)
                                     && ForwardedKeys.goesAsKey(u, modifiers: option | shift, typing: .keys, macHasISOKeys: $0) } },
      "every other key with ⌥: a key, as before, whatever the Mac has")
check(ForwardedKeys.isoTyped(uNonUSBackslash, modifiers: option, macHasISOKeys: false)
      && ForwardedKeys.isoTyped(uNonUSHash, modifiers: option | shift, macHasISOKeys: false)
      && !ForwardedKeys.isoTyped(uNonUSBackslash, modifiers: option, macHasISOKeys: true)
      && !ForwardedKeys.isoTyped(uNonUSBackslash, modifiers: shift, macHasISOKeys: false)
      && !ForwardedKeys.isoTyped(uNonUSBackslash, modifiers: option | command, macHasISOKeys: false)
      && !ForwardedKeys.isoTyped(uGrave, modifiers: option, macHasISOKeys: false),
      "isoTyped: the ISO keys with ⌥ and neither ⌘ nor ⌃, to a Mac without them; nothing else")
// A JIS keyboard's Kana and Eisu (#480): a key while the Mac types the characters (the iPad's keyboard one the Mac types
// for) and has them (`keyRepeat` 3 or more), so the Mac's own input source switches and composes; iPadOS's text system's
// otherwise, as before: while iPadOS types (its Japanese or Korean keyboard, which they switch), and to a Mac before
// them, which would drop them. With ⌘, ⌃ or ⌥ a key to every Mac, as every key's chord.
for u in LanguageKeys.usages.sorted() {
    check([0, shift, capsLock, shift | capsLock].allSatisfy { ForwardedKeys.goesAsKey(u, modifiers: $0, typing: .keys, macHasISOKeys: true, macHasLanguageKeys: true) },
          "usage \(u), alone or with ⇧ or caps lock, while the Mac types and has them: a key")
    check([0, shift, capsLock].allSatisfy { m in [false, true].allSatisfy { !ForwardedKeys.goesAsKey(u, modifiers: m, typing: .keys, macHasISOKeys: $0) } },
          "usage \(u) to a Mac without them: the text system's, whatever else the Mac has")
    check([KeyTyping.text, .composing].allSatisfy { t in [0, shift].allSatisfy { !ForwardedKeys.goesAsKey(u, modifiers: $0, typing: t, macHasISOKeys: true, macHasLanguageKeys: true) } },
          "usage \(u) while iPadOS types: the text system's (its own keyboards' switch), even to a Mac that has them")
    check([command, control, option, command | shift].allSatisfy { m in [false, true].allSatisfy { ForwardedKeys.goesAsKey(u, modifiers: m, typing: .text, macHasLanguageKeys: $0) } },
          "usage \(u) with ⌘, ⌃ or ⌥: a key, as before")
}
check(Set<UInt16>(0x04...0xE7).subtracting(LanguageKeys.usages).allSatisfy { u in
          [KeyTyping.keys, .text].allSatisfy { t in [0, shift].allSatisfy { m in
              ForwardedKeys.goesAsKey(u, modifiers: m, typing: t, macHasISOKeys: true, macHasLanguageKeys: true)
                  == ForwardedKeys.goesAsKey(u, modifiers: m, typing: t, macHasISOKeys: true) } } },
      "every other key goes where it went before, whether the Mac has Kana and Eisu or not")
do {
    // A press of Kana, then its release, on the device and on each Mac.
    var kb = Keyboard(); kb.typing = .keys; kb.macHasISOKeys = true; kb.macHasLanguageKeys = true
    let events = kb.press(uKana) + kb.release(uKana)
    check(events == [key(uKana, true), key(uKana, false)], "Kana while the Mac types: its down and up to the Mac, plain: \(events)")
    var mac = Mac(); let a = Conn()
    mac.send(events, from: a)
    check(mac.dropped.isEmpty && mac.table & modifierBits == 0, "a Mac with Kana posts it and is left with nothing held: dropped \(mac.dropped)")
    var old = Keyboard(); old.typing = .keys; old.macHasISOKeys = true
    check(old.press(uEisu) + old.release(uEisu) == [.text("x")], "Eisu to a Mac of the ISO keys alone (keyRepeat 2): the text system's, as before")
    var was = Mac(); was.isoKeys = false; was.languageKeys = false; let b = Conn()
    was.send([key(uKana, true), key(uKana, false)], from: b)
    check(was.dropped.count == 2, "a Mac before them drops Kana, as a device of this build never sends it there")
}
// Who has them: a Mac whose window list says `keyRepeat` 3 or more (LanguageKeys.generation); 2 (the ISO keys), 1 and nil
// do not. A device from before reads 3 as 2: the Mac repeats keys and has the ISO keys.
check(LanguageKeys.generation == 3 && !LanguageKeys.macHasThem(keyRepeat: nil) && !LanguageKeys.macHasThem(keyRepeat: 0)
      && !LanguageKeys.macHasThem(keyRepeat: 1) && !LanguageKeys.macHasThem(keyRepeat: 2) && LanguageKeys.macHasThem(keyRepeat: 3)
      && LanguageKeys.macHasThem(keyRepeat: 4),
      "a Mac has Kana and Eisu from keyRepeat 3 on, a later generation too; nil, 0, 1 and 2 never")
check(KeyTyping.macRepeats(keyRepeat: 3) && ISOKeys.macHasThem(keyRepeat: 3), "keyRepeat 3 still says the Mac repeats keys and has the ISO keys")
// iPadOS's Find menu (#503: ⌘F and ⌥⌘F never reached the Mac from an iPad's hardware keyboard, ⇧⌘F did): taken out of
// Sill's main menu (SillAppDelegate.buildMenu), and no other, so Edit's Copy, Paste and Undo stay iPadOS's as before.
check(ForwardedKeys.menusTakenOut == ["com.apple.menu.find"], "iPadOS's Find menu, alone, taken out: \(ForwardedKeys.menusTakenOut)")
// Who has them: a Mac whose window list says `keyRepeat` 2 or more (ISOKeys.generation); 1 (key repeat, 2026-10-29) and
// nil (before it) do not. A device from before reads 2 as 1: the Mac repeats keys (KeyTyping.macRepeats).
check(ISOKeys.generation == 2 && !ISOKeys.macHasThem(keyRepeat: nil) && !ISOKeys.macHasThem(keyRepeat: 0)
      && !ISOKeys.macHasThem(keyRepeat: 1) && ISOKeys.macHasThem(keyRepeat: 2) && ISOKeys.macHasThem(keyRepeat: 3),
      "a Mac has the ISO keys from keyRepeat 2 on, a later generation too; nil, 0 and 1 never")
check(KeyTyping.macRepeats(keyRepeat: 2) && KeyTyping.macRepeats(keyRepeat: 1), "keyRepeat 2 still says the Mac repeats keys")

/// A key's events on this Mac and on one from before (each left nothing held, the tap after plain): what
/// the Mac posted.
func onBothMacs(_ events: [InputEvent], _ what: String, line: Int = #line) -> [Mac.Event] {
    var mac = Mac(), old = OldMac(); let a = Conn()
    mac.send(events, from: a); old.send(events)
    let posted = mac.log
    mac.send(tap, from: a); old.send(tap)
    check(mac.table == 0 && mac.broken.isEmpty && mac.down.isEmpty && old.table == 0 && old.down.isEmpty && old.log.last == .pointer(0),
          "\(what) leaves nothing on either Mac: \(mac.log) / \(old.log)", line: line)
    return posted
}

// A held P, the reported key (Noah, 2026-10-29: "hold p didnt work"): its down goes at the press and its
// up at the release, so the Mac repeats it between them (KeyRepeat); the text system never sees it.
do {
    var kb = Keyboard(); kb.typing = .keys
    let events = kb.press(uP) + kb.release(uP)
    check(events == [key(uP, true, 0), key(uP, false, 0)], "P held while the Mac types: \(events)")
    expect(onBothMacs(events, "P held"), [.key(35, true, 0), .key(35, false, 0)], "P held: the Mac's P (kVK_ANSI_P)")
    var text = Keyboard()
    check(text.press(uP) + text.release(uP) == [.text("x")], "P while iPadOS types: the text system's, as before")
}
// E, which iPadOS's press and hold gave its accent popover: a key, the text system never sees it.
do {
    var kb = Keyboard(); kb.typing = .keys
    let events = kb.press(uE) + kb.release(uE)
    check(events == [key(uE, true, 0), key(uE, false, 0)], "E held while the Mac types: \(events)")
}
// Every character key alone: down and up as a key, nothing left down on the device.
do {
    var bad: [UInt16] = []
    for u in characterKeys.sorted() {
        var kb = Keyboard(); kb.typing = .keys
        let events = kb.press(u) + kb.release(u)
        let isShift = KeyModifiers.flag(forKey: u) == .shift
        let want = isShift ? [key(u, true, shift), key(u, false, 0)] : [key(u, true, 0), key(u, false, 0)]
        if events != want || !kb.forwarded.down.isEmpty { bad.append(u) }
    }
    check(bad.isEmpty, "each character key alone while the Mac types: \(bad.map { String($0, radix: 16) })")
}
// ⇧A: Shift's own key goes first (so the Mac knows it is held: the repeats of a held A follow it), then
// A with shift, A's up with shift still held, Shift's up with nothing.
do {
    var kb = Keyboard(); kb.typing = .keys
    let events = kb.press(uLShift) + kb.press(uA) + kb.release(uA) + kb.release(uLShift)
    check(events == [key(uLShift, true, shift), key(uA, true, shift), key(uA, false, shift), key(uLShift, false, 0)], "⇧A: \(events)")
    expect(onBothMacs(events, "⇧A"), [.key(56, true, shift), .key(0, true, shift), .key(0, false, shift), .key(56, false, 0)],
           "⇧A on the Mac: Shift's flags-changed, A with shift, Shift let go")
}
// Shift let go before A: Shift's up first (the Mac's repeats of A go on without it), then A's up.
do {
    var kb = Keyboard(); kb.typing = .keys
    let events = kb.press(uLShift) + kb.press(uA) + kb.release(uLShift) + kb.release(uA)
    check(events == [key(uLShift, true, shift), key(uA, true, shift), key(uLShift, false, 0), key(uA, false, 0)], "⇧A, ⇧ let go first: \(events)")
    _ = onBothMacs(events, "⇧A with ⇧ let go first")
}
// The right Shift, and both: the left's up keeps shift while the right is down.
do {
    var kb = Keyboard(); kb.typing = .keys
    let events = kb.press(uLShift) + kb.press(uRShift) + kb.press(uZ) + kb.release(uLShift) + kb.release(uZ) + kb.release(uRShift)
    check(events == [key(uLShift, true, shift), key(uRShift, true, shift), key(uZ, true, shift), key(uLShift, false, shift),
                     key(uZ, false, shift), key(uRShift, false, 0)], "both Shifts around Z: \(events)")
    _ = onBothMacs(events, "both Shifts around Z")
}
// Caps Lock on (the iPad's): a letter goes down with shift too, so the Mac types a capital whatever it
// makes of a posted caps lock flag; its up with nothing held. Caps Lock's own key types nothing.
do {
    var kb = Keyboard(); kb.typing = .keys
    let toggle = kb.press(uCapsLock) + kb.release(uCapsLock)
    check(toggle.isEmpty && kb.capsLockOn, "Caps Lock's key: the text system's, nothing typed: \(toggle)")
    let events = kb.press(uA) + kb.release(uA)
    check(events == [key(uA, true, capsLock | shift), key(uA, false, 0)], "A with Caps Lock on: \(events)")
    expect(onBothMacs(events, "A with Caps Lock on"), [.key(0, true, capsLock | shift), .key(0, false, 0)], "A with Caps Lock on, on the Mac")
    // A digit and a punctuation key: Caps Lock changes neither on a Mac, so no shift.
    let digit = kb.press(u1) + kb.release(u1) + kb.press(uSlash) + kb.release(uSlash)
    check(digit == [key(u1, true, capsLock), key(u1, false, 0), key(uSlash, true, capsLock), key(uSlash, false, 0)],
          "1 and / with Caps Lock on: no shift: \(digit)")
    // ⇧A with Caps Lock on: shift once.
    let shifted = kb.press(uLShift) + kb.press(uA) + kb.release(uA) + kb.release(uLShift)
    check(shifted == [key(uLShift, true, shift), key(uA, true, capsLock | shift), key(uA, false, shift), key(uLShift, false, 0)],
          "⇧A with Caps Lock on: \(shifted)")
    // ⌘A, ⌥E and ⌃A with Caps Lock on: the shortcut as it is, never ⌘⇧A.
    let chords = kb.press(uLCmd) + kb.press(uA) + kb.release(uA) + kb.release(uLCmd)
        + kb.press(uLOpt) + kb.press(uE) + kb.release(uE) + kb.release(uLOpt)
        + kb.press(uLCtrl) + kb.press(uA) + kb.release(uA) + kb.release(uLCtrl)
    check(chords == [key(uLCmd, true, command), key(uA, true, capsLock | command), key(uA, false, command), key(uLCmd, false, 0),
                     key(uLOpt, true, option), key(uE, true, capsLock | option), key(uE, false, option), key(uLOpt, false, 0),
                     key(uLCtrl, true, control), key(uA, true, capsLock | control), key(uA, false, control), key(uLCtrl, false, 0)],
          "⌘A, ⌥E and ⌃A with Caps Lock on: no shift added: \(chords)")
    _ = onBothMacs(events + digit + shifted + chords, "Caps Lock's keys")
    // Off again: plain letters.
    _ = kb.press(uCapsLock) + kb.release(uCapsLock)
    check(!kb.capsLockOn && kb.press(uA) + kb.release(uA) == [key(uA, true, 0), key(uA, false, 0)], "Caps Lock off again: a plain A")
    // While iPadOS types, Caps Lock's letters are the text system's as before.
    var text = Keyboard(); text.capsLockOn = true
    check(text.press(uA) + text.release(uA) == [.text("x")], "A with Caps Lock on while iPadOS types: the text system's")
}
check(ForwardedKeys.carried(uA, modifiers: capsLock) == capsLock | shift && ForwardedKeys.carried(uA, modifiers: 0) == 0
      && ForwardedKeys.carried(uZ, modifiers: capsLock) == capsLock | shift && ForwardedKeys.carried(0x1E, modifiers: capsLock) == capsLock
      && ForwardedKeys.carried(uA, modifiers: capsLock | command) == capsLock | command
      && ForwardedKeys.carried(uLeft, modifiers: capsLock) == capsLock,
      "carried: shift for a letter A to Z with Caps Lock on and no shortcut, nothing else")
check(KeyModifiers.capsLock.rawValue == capsLock, "the device's caps lock bit is the Mac's")
// ⌥E, then E: both keys, so the Mac's dead key makes é (as a keyboard plugged into it does); before,
// ⌥E went as a key and E as typed text.
do {
    var kb = Keyboard(); kb.typing = .keys
    let events = kb.press(uLOpt) + kb.press(uE) + kb.release(uE) + kb.release(uLOpt) + kb.press(uE) + kb.release(uE)
    check(events == [key(uLOpt, true, option), key(uE, true, option), key(uE, false, option), key(uLOpt, false, 0),
                     key(uE, true, 0), key(uE, false, 0)], "⌥E, then E while the Mac types: \(events)")
    expect(onBothMacs(events, "⌥E, E"), [.key(58, true, option), .key(14, true, option), .key(14, false, option), .key(58, false, 0),
                                       .key(14, true, 0), .key(14, false, 0)], "⌥E, then E on the Mac")
    var text = Keyboard()
    check(text.press(uLOpt) + text.press(uE) + text.release(uE) + text.release(uLOpt) + text.press(uE) + text.release(uE)
          == [key(uLOpt, true, option), key(uE, true, option), key(uE, false, option), key(uLOpt, false, 0), .text("x")],
          "⌥E, then E while iPadOS types: as before, E typed as text")
}
// Return, Delete, Tab and Space as keys; ⇧Return and ⇧Tab with Shift's own key around them.
do {
    var kb = Keyboard(); kb.typing = .keys
    let events = [uReturn, uDelete, uTab, uSpace].flatMap { kb.press($0) + kb.release($0) }
    check(events == [uReturn, uDelete, uTab, uSpace].flatMap { [key($0, true, 0), key($0, false, 0)] }, "Return, Delete, Tab, Space: \(events)")
    expect(onBothMacs(events, "Return, Delete, Tab, Space"), [36, 51, 48, 49].flatMap { [Mac.Event.key($0, true, 0), .key($0, false, 0)] },
           "Return, Delete, Tab, Space on the Mac")
    let shifted = kb.press(uLShift) + kb.press(uReturn) + kb.release(uReturn) + kb.press(uTab) + kb.release(uTab) + kb.release(uLShift)
    check(shifted == [key(uLShift, true, shift), key(uReturn, true, shift), key(uReturn, false, shift), key(uTab, true, shift),
                      key(uTab, false, shift), key(uLShift, false, 0)], "⇧Return, ⇧Tab while the Mac types: \(shifted)")
    _ = onBothMacs(shifted, "⇧Return, ⇧Tab")
}
// ⌘S, Esc and ← are as they were.
do {
    var kb = Keyboard(); kb.typing = .keys
    let events = kb.press(uLCmd) + kb.press(uS) + kb.release(uS) + kb.release(uLCmd) + kb.press(uLeft) + kb.release(uLeft)
        + kb.esc(.commandFirst) + kb.releaseEsc() + kb.press(uEsc) + kb.release(uEsc)
    var was = Keyboard()
    let before = was.press(uLCmd) + was.press(uS) + was.release(uS) + was.release(uLCmd) + was.press(uLeft) + was.release(uLeft)
        + was.esc(.commandFirst) + was.releaseEsc() + was.press(uEsc) + was.release(uEsc)
    check(events == before, "⌘S, ←, Esc by both channels and by its press: the same whoever types: \(events)")
}
// A key's way is decided at its down: A down while the Mac types, the keyboard switched to one iPadOS
// types (by the Globe key, say: ⌃Space lets the keys held come up at its Space, below), A's up still to the
// Mac; and the other way, nothing to the Mac.
do {
    var kb = Keyboard(); kb.typing = .keys
    var events = kb.press(uA)
    kb.typing = .text
    events += kb.release(uA)
    check(events == [key(uA, true, 0), key(uA, false, 0)], "A down while the Mac types, up after a switch: \(events)")
    var other = Keyboard(); other.typing = .text
    var typed = other.press(uA)
    other.typing = .keys
    typed += other.release(uA)
    check(typed == [.text("x")] && other.forwarded.down.isEmpty, "A down while iPadOS types, up after a switch: no stray up: \(typed)")
    // Shift held across a switch: its up follows its down to the Mac; a letter in between is the text system's.
    var held = Keyboard(); held.typing = .keys
    var around = held.press(uLShift)
    held.typing = .text
    around += held.press(uA) + held.release(uA) + held.release(uLShift)
    check(around == [key(uLShift, true, shift), .text("x"), key(uLShift, false, 0)], "Shift held across a switch: \(around)")
    _ = onBothMacs(events + around, "keys across a switch")
}
// ⌃Space as iPadOS's own switch between keyboards (two languages set up: TextInputRules.isKeyboardSwitch, judged
// in the overlay before `pressed`): the Space goes to iPadOS, so the Mac never hears a key go down, which on a Mac
// stops the key repeating before it (KeyRepeat). Every key down on the Mac but the modifiers' own comes up at the
// Space (ForwardedKeys.keyboardSwitch), the last pressed first, ⌃ (and ⇧) at their own releases; the keys' own
// releases later are the text system's. Before, a letter held across the switch went on repeating on the Mac, with
// control while ⌃ was down (⌃P, a line up), then plain until it came up.
extension Keyboard {
    /// The Space of ⌃Space taken by iPadOS (InputOverlayView.forward's switch): a key down the Mac never hears,
    /// and the ups the switch sends.
    mutating func iPadOSSwitch() -> [InputEvent] {
        guard !physical.contains(uSpace) else { return [] }
        physical.append(uSpace)
        time += 0.2
        return forwarded.keyboardSwitch()
    }
}
do {
    var kb = Keyboard(); kb.typing = .keys
    var events = kb.press(uP) + kb.press(uLCtrl) + kb.iPadOSSwitch()
    kb.typing = .text                                      // now Zhuyin, say
    events += kb.release(uSpace) + kb.release(uLCtrl) + kb.release(uP)
    check(events == [key(uP, true, 0), key(uLCtrl, true, control), key(uP, false, control), key(uLCtrl, false, 0)],
          "P held across iPadOS's ⌃Space: P up at the Space, ⌃ at its own release, P's release nothing: \(events)")
    check(kb.forwarded.down.isEmpty, "P held across iPadOS's ⌃Space: nothing left down")
    expect(onBothMacs(events, "P held across iPadOS's ⌃Space"),
           [.key(35, true, 0), .key(59, true, control), .key(35, false, control), .key(59, false, 0)],
           "P held across iPadOS's ⌃Space on the Mac: P's up while ⌃ is down, before any other key")
    // ⇧, P and ← held: both keys up, the last pressed first, with what the modifier keys hold; ⇧ stays down for
    // its own release.
    var two = Keyboard(); two.typing = .keys
    var held = two.press(uLShift) + two.press(uP) + two.press(uLeft) + two.press(uLCtrl) + two.iPadOSSwitch()
    held += two.release(uSpace) + two.release(uLCtrl) + two.release(uLeft) + two.release(uP) + two.release(uLShift)
    check(held == [key(uLShift, true, shift), key(uP, true, shift), key(uLeft, true, shift), key(uLCtrl, true, shift | control),
                   key(uLeft, false, shift | control), key(uP, false, shift | control), key(uLCtrl, false, shift), key(uLShift, false, 0)],
          "⇧, P and ← held across iPadOS's ⌃Space: \(held)")
    _ = onBothMacs(held, "⇧, P and ← held across iPadOS's ⌃Space")
    // An arrow held while iPadOS types the characters (it repeats on every Mac with key repeat): the same.
    var arrow = Keyboard()
    let a = arrow.press(uRight) + arrow.press(uLCtrl) + arrow.iPadOSSwitch() + arrow.release(uSpace) + arrow.release(uLCtrl)
        + arrow.release(uRight)
    check(a == [key(uRight, true, 0), key(uLCtrl, true, control), key(uRight, false, control), key(uLCtrl, false, 0)],
          "→ held across iPadOS's ⌃Space: \(a)")
    // Nothing held but ⌃: ⌃'s own keys alone, as before.
    var bare = Keyboard(); bare.typing = .keys
    let b = bare.press(uLCtrl) + bare.iPadOSSwitch() + bare.release(uSpace) + bare.release(uLCtrl)
    check(b == [key(uLCtrl, true, control), key(uLCtrl, false, 0)], "⌃Space with nothing held: \(b)")
    // A key pressed again after the switch goes down and up as any key does.
    var again = Keyboard(); again.typing = .keys
    _ = again.press(uP) + again.press(uLCtrl) + again.iPadOSSwitch() + again.release(uSpace) + again.release(uLCtrl) + again.release(uP)
    let next = again.press(uP) + again.release(uP)
    check(next == [key(uP, true, 0), key(uP, false, 0)], "P again after the switch: \(next)")
}
// Two letters held, one let go: each down and up once, the Mac repeating the last pressed (KeyRepeat).
do {
    var kb = Keyboard(); kb.typing = .keys
    let events = kb.press(uP) + kb.press(uE) + kb.release(uP) + kb.release(uE)
    check(events == [key(uP, true, 0), key(uE, true, 0), key(uP, false, 0), key(uE, false, 0)], "P and E held: \(events)")
}
// The overlay letting go (Settings, the tour) with Shift and P down: both come up, the last pressed first.
do {
    var kb = Keyboard(); kb.typing = .keys
    _ = kb.press(uLShift) + kb.press(uP)
    let ups = kb.forwarded.releaseAll()
    check(ups == [key(uP, false, shift), key(uLShift, false, 0)], "releaseAll with ⇧P down: \(ups)")
    check(kb.release(uP).isEmpty && kb.release(uLShift).isEmpty, "the releases after it: nothing")
    // Cancelled presses (the app going to the background): the same ups.
    var c = Keyboard(); c.typing = .keys
    let cancelled = c.press(uLShift) + c.press(uP) + c.cancel(uP) + c.cancel(uLShift)
    check(cancelled == [key(uLShift, true, shift), key(uP, true, shift), key(uP, false, shift), key(uLShift, false, 0)], "⇧P cancelled: \(cancelled)")
}
// A key no Sill for Mac has (the keypad's 1) stays the text system's while the Mac types.
do {
    var kb = Keyboard(); kb.typing = .keys
    check(kb.press(0x59) + kb.release(0x59) == [.text("x")], "the keypad's 1 while the Mac types: the text system's")
}
// UIKit's flags from before each change (a modifier's press not yet in its own flags): Shift's down still
// carries shift, as every modifier key's own down carries what the keys down hold.
do {
    var kb = Keyboard(); kb.typing = .keys; kb.before = true
    let events = kb.press(uLShift) + kb.press(uA) + kb.release(uA) + kb.release(uLShift)
    check(events == [key(uLShift, true, shift), key(uA, true, shift), key(uA, false, shift), key(uLShift, false, 0)],
          "⇧A with UIKit's flags from before each change: \(events)")
}

// MARK: The ISO keyboards' two extra keys (ISOKeys; asked for by mail, 2026-11-29)

// The reported key: on a Spanish keyboard the backslash is ⌥ with the key left of 1, Non-US \ on Apple's ISO keyboards.
// A device from before sent it as a key with option, and every Sill for Mac before this one dropped it: only ⌥'s own key
// reached the Mac, and a password with a backslash typed at its lock screen was rejected. This Mac has the key: the same
// events are its key 10 with option, which Spanish – ISO makes \, so an iPad of 0.6.2 types it.
do {
    let sent = [key(uLOpt, true, option), key(uNonUSBackslash, true, option), key(uNonUSBackslash, false, option), key(uLOpt, false, 0)]
    var was = Mac(); was.isoKeys = false; let a = Conn()
    was.send(sent + tap, from: a)
    expect(was.log, [.key(kOpt, true, option), .key(kOpt, false, 0), .pointer(0), .pointer(0), .pointer(0)],
           "⌥º from a device before, on a Mac before: only ⌥'s own key (the reported backslash lost)")
    check(was.dropped == [key(uNonUSBackslash, true, option), key(uNonUSBackslash, false, option)], "º's down and up dropped: \(was.dropped)")
    var mac = Mac(); mac.send(sent + tap, from: a)
    expect(mac.log, [.key(kOpt, true, option), .key(10, true, option), .key(10, false, option), .key(kOpt, false, 0),
                     .pointer(0), .pointer(0), .pointer(0)], "⌥º from a device before, on this Mac: ⌥ and its key 10")
    check(mac.dropped.isEmpty && mac.broken.isEmpty && mac.table == 0 && mac.keys.down.isEmpty, "nothing dropped or left on this Mac")
}
// This device, to a Mac without the ISO keys (its window list says `keyRepeat` 1, or nothing): ⌥º is iPadOS's text system's,
// which types \ and sends it as text, the Mac typing the letters or not. The Mac lets ⌥'s own key go before the text,
// which carries no flags; ⌥'s up later changes nothing.
do {
    var kb = Keyboard(); kb.typing = .keys
    let events = kb.press(uLOpt) + kb.press(uNonUSBackslash) + kb.release(uNonUSBackslash) + kb.release(uLOpt)
    check(events == [key(uLOpt, true, option), .text("x"), key(uLOpt, false, 0)],
          "⌥º to a Mac without the ISO keys: ⌥'s own key, then iPadOS's \\ as text: \(events)")
    var mac = Mac(); mac.isoKeys = false; let a = Conn()
    mac.send(events + tap, from: a)
    expect(mac.log, [.key(kOpt, true, option), .key(kOpt, false, 0), .text, .key(kOpt, false, 0), .pointer(0), .pointer(0), .pointer(0)],
           "⌥º on a Mac before: ⌥ let go before the text, the text, ⌥'s own up, a plain tap")
    check(mac.dropped.isEmpty && mac.broken.isEmpty && mac.table == 0 && mac.keys.down.isEmpty, "nothing dropped or left held")
    var old = OldMac(); old.send(events + tap)
    check(old.log == [.key(kOpt, true, option), .text, .key(kOpt, false, 0), .pointer(0), .pointer(0), .pointer(0)] && old.table == 0,
          "⌥º on a Mac from before the stuck-command fix: \(old.log)")
    var text = Keyboard()
    check(text.press(uLOpt) + text.press(uNonUSBackslash) + text.release(uNonUSBackslash) + text.release(uLOpt) == events,
          "⌥º while iPadOS types the letters: the same")
    var hash = Keyboard(); hash.typing = .keys
    check(hash.press(uLOpt) + hash.press(uLShift) + hash.press(uNonUSHash) + hash.release(uNonUSHash) + hash.release(uLShift) + hash.release(uLOpt)
          == [key(uLOpt, true, option), key(uLShift, true, option | shift), .text("x"), key(uLShift, false, option), key(uLOpt, false, 0)],
          "⌥⇧ with Non-US # to a Mac without them: the text system's too")
}
// To a Mac with them (`keyRepeat` 2): keys, so its own layout types them, as every ⌥ chord: ⌥º its key 10 (\ on Spanish –
// ISO), ⌥⇧º 10 with shift too (°), ⌥ with Non-US # its key 42 (} on Spanish – ISO, the ç key's).
do {
    var kb = Keyboard(); kb.typing = .keys; kb.macHasISOKeys = true
    let events = kb.press(uLOpt) + kb.press(uNonUSBackslash) + kb.release(uNonUSBackslash) + kb.release(uLOpt)
    check(events == [key(uLOpt, true, option), key(uNonUSBackslash, true, option), key(uNonUSBackslash, false, option), key(uLOpt, false, 0)],
          "⌥º to a Mac with the ISO keys: keys: \(events)")
    var mac = Mac(); let a = Conn()
    mac.send(events + tap, from: a)
    expect(mac.log, [.key(kOpt, true, option), .key(10, true, option), .key(10, false, option), .key(kOpt, false, 0),
                     .pointer(0), .pointer(0), .pointer(0)], "⌥º on this Mac: its key 10 with option")
    check(mac.dropped.isEmpty && mac.broken.isEmpty && mac.keys.down.isEmpty, "nothing dropped or left down")
    let more = kb.press(uLOpt) + kb.press(uLShift) + kb.press(uNonUSBackslash) + kb.release(uNonUSBackslash) + kb.release(uLShift)
        + kb.press(uNonUSHash) + kb.release(uNonUSHash) + kb.release(uLOpt)
    mac.send(more, from: a)
    check(Array(mac.log.suffix(8)) == [.key(kOpt, true, option), .key(kShift, true, option | shift), .key(10, true, option | shift),
                                       .key(10, false, option | shift), .key(kShift, false, option), .key(42, true, option),
                                       .key(42, false, option), .key(kOpt, false, 0)],
          "⌥⇧º and ⌥# on this Mac: its keys 10 and 42: \(mac.log.suffix(8))")
    check(mac.broken.isEmpty && mac.table == 0 && mac.keys.down.isEmpty, "then nothing held")
}
// ⌘ or ⌃ with them: a shortcut, a key to every Mac; one before drops it, as it always did, and holds nothing.
do {
    var kb = Keyboard()
    let events = kb.press(uLCmd) + kb.press(uNonUSBackslash) + kb.release(uNonUSBackslash) + kb.release(uLCmd)
    check(events == [key(uLCmd, true, command), key(uNonUSBackslash, true, command), key(uNonUSBackslash, false, command), key(uLCmd, false, 0)],
          "⌘ with Non-US \\: keys, to a Mac without the ISO keys too: \(events)")
    var was = Mac(); was.isoKeys = false; let a = Conn()
    was.send(events + tap, from: a)
    check(was.log == [.key(kCmd, true, command), .key(kCmd, false, 0), .pointer(0), .pointer(0), .pointer(0)] && was.dropped.count == 2,
          "⌘ with Non-US \\ on a Mac before: dropped, nothing held: \(was.log)")
    var mac = Mac(); mac.send(events + tap, from: a)
    expect(mac.log, [.key(kCmd, true, command), .key(10, true, command), .key(10, false, command), .key(kCmd, false, 0),
                     .pointer(0), .pointer(0), .pointer(0)], "⌘ with Non-US \\ on this Mac: its key 10 with command")
    var ctrl = Keyboard(); ctrl.macHasISOKeys = true
    check(ctrl.press(uLCtrl) + ctrl.press(uNonUSHash) + ctrl.release(uNonUSHash) + ctrl.release(uLCtrl)
          == [key(uLCtrl, true, control), key(uNonUSHash, true, control), key(uNonUSHash, false, control), key(uLCtrl, false, 0)],
          "⌃ with Non-US # to a Mac with them: keys")
}
// Alone or with ⇧ they stay the text system's while the Mac types the letters, whether it has them or not (º, ⇧#).
for has in [false, true] {
    var kb = Keyboard(); kb.typing = .keys; kb.macHasISOKeys = has
    let events = kb.press(uNonUSBackslash) + kb.release(uNonUSBackslash) + kb.press(uLShift) + kb.press(uNonUSHash) + kb.release(uNonUSHash)
        + kb.release(uLShift)
    check(events == [.text("x"), key(uLShift, true, shift), .text("x"), key(uLShift, false, 0)],
          "º and ⇧# while the Mac types (it has the ISO keys: \(has)): the text system's, as before: \(events)")
}
// ⌥ held through two backslashes, then a click before ⌥ comes up, on a Mac without them: ⌥ was let go at the first text,
// so the click is a plain one there (known: ⌥ is held on the Mac again only when pressed again); ⌥'s up changes nothing.
do {
    var kb = Keyboard()
    let events = kb.press(uLOpt) + kb.press(uNonUSBackslash) + kb.release(uNonUSBackslash) + kb.press(uNonUSBackslash)
        + kb.release(uNonUSBackslash)
    check(events == [key(uLOpt, true, option), .text("x"), .text("x")], "⌥ held, º twice: \(events)")
    var mac = Mac(); mac.isoKeys = false; let a = Conn()
    mac.send(events + tap, from: a)
    check(Array(mac.log.suffix(3)) == [.pointer(0), .pointer(0), .pointer(0)] && mac.table == 0 && mac.keys.down.isEmpty,
          "a click with ⌥ still held after \\ typed as text: plain on a Mac without the ISO keys: \(mac.log)")
    mac.send(kb.release(uLOpt), from: a)
    check(mac.log.last == .key(kOpt, false, 0) && mac.broken.isEmpty, "⌥'s own up after it: nothing held")
}
// \ and Non-US # at once (⌘ with each), the one Mac key two usages share (42): down twice, up twice, nothing left down,
// and the checks after the ups report nothing on a Mac as the model says.
do {
    var kb = Keyboard(); kb.macHasISOKeys = true
    let events = kb.press(uLCmd) + kb.press(uBackslash) + kb.press(uNonUSHash) + kb.release(uBackslash) + kb.release(uNonUSHash) + kb.release(uLCmd)
    var mac = Mac(); let a = Conn()
    mac.send(events + tap, from: a)
    expect(mac.log, [.key(kCmd, true, command), .key(42, true, command), .key(42, true, command), .key(42, false, command),
                     .key(42, false, command), .key(kCmd, false, 0), .pointer(0), .pointer(0), .pointer(0)],
           "⌘ with \\ and Non-US # at once: the one Mac key, down twice and up twice")
    check(mac.broken.isEmpty && mac.table == 0 && mac.keys.down.isEmpty && mac.down.isEmpty, "nothing left down or held")
    let reports = mac.read()
    check(reports.isEmpty, "the checks after their ups report nothing: \(reports)")
}

// Random sessions on this device alone: its shortcuts (latched or Spotlight), the trackpad's modified
// clicks and drags, a hardware keyboard (with presses cancelled and the overlay letting go, Return
// and Tab among its keys (⇧Return and ⇧Tab go as keys), Esc through its key command in each
// order, letters, digits, Delete, Shift and Caps Lock, typed by the Mac or by iPadOS's text system and
// the keyboard switched between the two mid-session), text and taps. This Mac keeps the invariant after
// every event; a Mac from before this fix holds no modifier whenever nothing is pressed on the device,
// and at the end; and once every key is let go nothing is down on the Mac.
do {
    var rng = Rng(state: 0xDE71_CE5E)
    var sessions = 0, oldBroken = 0, newBroken = 0, missed = 0, falseReports = 0, leftDown = 0, macTyped = 0, switched = 0, ctrlSpaceSwitches = 0, switchLeftDown = 0
    var isoLost = 0, isoTexted = 0, isoKeyed = 0
    var reported: [Mac.Ignore: Int] = [:]
    for (ignore, count) in [(Mac.Ignore.nothing, 2000), (.modifierUps, 500), (.keyUps, 500)] {
    for run in 0..<count {
        var mac = Mac(), old = OldMac(); let a = Conn()
        mac.ignore = ignore
        var tripwire = Tripwire()
        var kb = Keyboard(); kb.before = rng.chance(40); kb.typing = rng.chance(50) ? .keys : .text
        // Half the sessions with a Mac that has the ISO keyboards' two extra keys (its window list says so), half
        // with one before them, which drops them.
        kb.macHasISOKeys = rng.chance(50); mac.isoKeys = kb.macHasISOKeys
        // Kana and Eisu with them: a Mac of this build has both, one before either has neither (a Mac of the ISO keys
        // alone is in the scenarios: its keyRepeat 2 says it has no Kana). Kana and Eisu are not among these sessions'
        // keys, whose random stream stays as it was (docs/steps/2026-12-15-fix-071-keys.md): the scenarios have them.
        kb.macHasLanguageKeys = kb.macHasISOKeys; mac.languageKeys = kb.macHasLanguageKeys
        if kb.typing == .keys { macTyped += 1 }
        var drag: KeyModifiers? = nil
        var overlay = true
        var oldHeld: String? = nil
        func latched() -> KeyModifiers { KeyModifiers(rawValue: rng.modifiers() & modifierBits) }
        func send(_ events: [InputEvent]) { mac.send(events, from: a); old.send(events) }
        for step in 0..<(20 + rng.below(60)) {
            defer { tripwire.step(&mac, "step \(step)") }
            switch rng.below(13) {
            case 0: send(KeyChord.press(rng.pick([uSpace, uEsc, uS, uLeft, uRight, uReturn]), with: latched()))
            case 1: send(KeyChord.spotlight)
            case 2:
                let m = latched()
                send(KeyChord.modifiersDown(m) + [.pointer(.leftDown, x: 0.5, y: 0.5), .pointer(.leftUp, x: 0.5, y: 0.5)] + KeyChord.modifiersUp(m))
            case 3:
                if let m = drag { send([.pointer(.leftUp, x: 0.2, y: 0.2)] + KeyChord.modifiersUp(m)); drag = nil }
                else { let m = latched(); send(KeyChord.modifiersDown(m) + [.pointer(.leftDown, x: 0.2, y: 0.2)]); drag = m }
            case 4, 5, 6:
                let u = rng.pick([uLCmd, uRCmd, uLCtrl, uLOpt, uLShift, uRShift, uC, uS, uP, uA, u1, uDelete, uCapsLock, uLeft,
                                  uEsc, uSpace, uReturn, 0x2B, uNonUSBackslash, uNonUSHash])
                // Esc, half the time through its key command, in one of the three orders.
                if u == uEsc, overlay, rng.chance(50) {
                    send(kb.esc(rng.pick([.commandOnly, .pressFirst, .commandFirst])))
                } else {
                    // An ISO key with ⌥ and neither ⌘ nor ⌃: typed by iPadOS for a Mac without them, a key for one with them.
                    let isoChord = ISOKeys.usages.contains(u) && overlay && !kb.physical.contains(u)
                        && kb.flags & option != 0 && kb.flags & (command | control) == 0
                    let out = kb.press(u, seen: overlay)
                    if isoChord, out == [.text("x")] { isoTexted += 1 }
                    if isoChord, case .key(u, true, _)? = out.last { isoKeyed += 1 }
                    send(out)
                }
            case 7, 8:
                if !kb.physical.isEmpty {
                    let u = kb.physical[rng.below(kb.physical.count)]
                    send(kb.release(u, seen: overlay && (u != uEsc || kb.escSeen)))
                }
            case 9:
                if !kb.physical.isEmpty, overlay {
                    let u = kb.physical[rng.below(kb.physical.count)]
                    if u == uEsc, !kb.escSeen { kb.physical.removeAll { $0 == u } } else { send(kb.cancel(u)) }
                }
            case 10:
                // The overlay stops taking keys, or takes them again.
                if overlay { send(kb.forwarded.releaseAll()) }
                overlay.toggle()
            case 11:
                // The keyboard switched between one the Mac types and one iPadOS's text system types: by the
                // Globe key, keys down stay the way they went; by ⌃Space, iPadOS's switch (while the overlay
                // takes keys), whose Space the Mac never hears, every key down on the Mac but a modifier's own
                // comes up (ForwardedKeys.keyboardSwitch).
                if overlay, rng.chance(50), !kb.physical.contains(uSpace) {
                    let ctrl = !kb.physical.contains(uLCtrl)
                    if ctrl { send(kb.press(uLCtrl)) }
                    send(kb.iPadOSSwitch())
                    if kb.forwarded.down.contains(where: { KeyModifiers.flag(forKey: $0) == nil }) {
                        switchLeftDown += 1
                        if switchLeftDown <= 3 { print("FAIL: device run \(run): after iPadOS's ⌃Space \(kb.forwarded.down) still down") }
                    }
                    send(kb.release(uSpace))
                    if ctrl { send(kb.release(uLCtrl)) }
                    ctrlSpaceSwitches += 1
                }
                kb.typing = kb.typing == .keys ? .text : .keys
                switched += 1
            default: send([.text("y")] + tap)
            }
            if kb.physical.isEmpty, drag == nil, old.table & modifierBits != 0 {
                oldHeld = "nothing pressed, yet an older Mac holds \(names(old.table & modifierBits))"
                break
            }
        }
        if let m = drag { send([.pointer(.leftUp, x: 0.2, y: 0.2)] + KeyChord.modifiersUp(m)) }
        for u in kb.physical { send(kb.release(u, seen: overlay && (u != uEsc || kb.escSeen))) }
        if !mac.down.isEmpty || !kb.forwarded.down.isEmpty {
            leftDown += 1
            if leftDown <= 3 { print("FAIL: device run \(run): with every key let go, keys \(mac.down.keys.sorted()) are down on the Mac, \(kb.forwarded.down) forwarded") }
        }
        if oldHeld == nil, old.table & modifierBits != 0 || !old.down.filter({ macModifiers[$0.key] != nil }).isEmpty {
            oldHeld = "at the end an older Mac holds \(names(old.table & modifierBits)), down \(old.down.keys.sorted())"
        }
        if let oldHeld, ignore == .nothing {
            oldBroken += 1; if oldBroken <= 3 { print("FAIL: device run \(run): \(oldHeld)") }
        }
        // No ISO key's ⌥ chord lost: every one the Mac dropped carried ⌘ or ⌃ (a shortcut a Mac before has no key for).
        let lost = mac.dropped.filter { e in
            if case .key(let u, true, let m) = e { return ISOKeys.usages.contains(u) && m & option != 0 && m & (command | control) == 0 }
            return false
        }
        if !lost.isEmpty || (kb.macHasISOKeys && !mac.dropped.isEmpty) {
            isoLost += 1; if isoLost <= 3 { print("FAIL: device run \(run): the Mac (ISO keys: \(kb.macHasISOKeys)) dropped \(mac.dropped)") }
        }
        mac.leave(a)
        tripwire.step(&mac, "at the end")
        if ignore == .nothing {
            mac.judge("at the end")
            if !mac.broken.isEmpty || mac.table & modifierBits != 0 {
                newBroken += 1; if newBroken <= 3 { print("FAIL: device run \(run): \(mac.broken.first ?? "the table holds \(names(mac.table))")") }
            }
        }
        if let m = tripwire.missed { missed += 1; if missed <= 3 { print("FAIL: device run \(run) on a Mac ignoring \(ignore): \(m)") } }
        if let f = tripwire.falseReport { falseReports += 1; if falseReports <= 3 { print("FAIL: device run \(run): \(f)") } }
        if tripwire.reported != 0 { reported[ignore, default: 0] += 1 }
        sessions += 1
    }
    }
    check(leftDown == 0, "device sessions: \(leftDown) of \(sessions) left a key down on the Mac once every key was let go")
    check(isoLost == 0 && isoTexted > 50 && isoKeyed > 50,
          "the ISO keys' ⌥ chords: \(isoLost) sessions lost one; \(isoTexted) typed by iPadOS for a Mac without them, \(isoKeyed) keys to one with them")
    check(macTyped > 1000 && switched > 1000, "the Mac typed in \(macTyped) sessions, and keyboards switched \(switched) times")
    check(switchLeftDown == 0 && ctrlSpaceSwitches > 500,
          "iPadOS's ⌃Space: \(switchLeftDown) of \(ctrlSpaceSwitches) left a key but a modifier down on the Mac")
    check(newBroken == 0, "device sessions on this Mac: \(newBroken) of 2000 broke the invariant")
    check(oldBroken == 0, "device sessions on a Mac from before this fix: \(oldBroken) of 2000 left a modifier held")
    check(missed == 0, "device sessions on a Mac keeping its table through some ups: \(missed) of 1000 left a modifier set that no check reported")
    check(falseReports == 0 && reported[.nothing] == nil, "device sessions on a Mac as the model says: \(falseReports) reported a modifier")
    check((reported[.modifierUps] ?? 0) > 250, "this device's modifier keys' ups are checked: \(reported)")
    print("device: \(sessions) sessions (the Mac typing in \(macTyped), \(switched) keyboard switches); checks reported in \(reported[.modifierUps] ?? 0) of 500 on a Mac ignoring modifier keys' ups and \(reported[.keyUps] ?? 0) of 500 ignoring other keys' ups; an ISO key's ⌥ chord typed by iPadOS for a Mac without them \(isoTexted) times, a key to one with them \(isoKeyed) times")
}

// MARK: The key row's modifier caps: a tap latches, a hold locks (ModifierLock, #268)
//
// A tap on ⌘, ⇧, ⌃ or ⌥ latches it for the next key, character or click, and that use spends it. A
// finger held on the cap for a second locks it: every use after carries it, until the cap is tapped
// again. `latched` is what every sender reads; `locked` is the part a use leaves.

do {
    let cmd = KeyModifiers.command, sft = KeyModifiers.shift, opt = KeyModifiers.option, ctl = KeyModifiers.control
    typealias State = (latched: KeyModifiers, locked: KeyModifiers)
    func tap(_ f: KeyModifiers, _ s: State) -> State { ModifierLock.tapped(f, latched: s.latched, locked: s.locked) }
    func hold(_ f: KeyModifiers, _ s: State) -> State { ModifierLock.held(f, latched: s.latched, locked: s.locked) }
    func use(_ s: State) -> State { (ModifierLock.spent(locked: s.locked), s.locked) }
    func same(_ a: State, _ l: KeyModifiers, _ k: KeyModifiers) -> Bool { a.latched == l && a.locked == k }
    let none: State = ([], [])

    check(ModifierLock.holdSeconds == 1.0, "a lock takes a finger held for about a second")

    // A tap, as before: latched for the next use, spent by it, and a second tap unlatches.
    let tapped = tap(cmd, none)
    check(same(tapped, cmd, []), "a tap on ⌘ latches it, locks nothing: \(tapped)")
    check(same(use(tapped), [], []), "a use spends a tapped ⌘")
    check(same(tap(cmd, tapped), [], []), "a second tap on ⌘ unlatches it")
    check(same(tap(sft, tapped), [cmd, sft], []), "⇧ tapped beside a latched ⌘: both latched, neither locked")
    check(same(use(tap(sft, tapped)), [], []), "a use spends both")

    // A hold: locked, latched with it, and a use leaves it.
    let locked = hold(cmd, none)
    check(same(locked, cmd, cmd), "a hold on ⌘ latches and locks it: \(locked)")
    check(same(use(locked), cmd, cmd), "a use leaves a locked ⌘ latched")
    check(same(use(use(use(locked))), cmd, cmd), "three uses (⌘Z three times): still locked")
    check(same(hold(cmd, locked), cmd, cmd), "a hold on a locked ⌘ keeps it locked")
    check(same(hold(cmd, tapped), cmd, cmd), "a hold on a ⌘ already latched locks it")
    check(same(hold(cmd, tap(sft, none)), [cmd, sft], cmd), "a hold on ⌘ beside a latched ⇧ locks the ⌘ alone")

    // A tap on a locked modifier lets it go, whole: not latched for one more use.
    check(same(tap(cmd, locked), [], []), "a tap on a locked ⌘ lets it go: \(tap(cmd, locked))")
    check(same(use(tap(cmd, locked)), [], []), "and nothing waits for the next use")

    // Locked and latched modifiers together.
    let both = tap(sft, locked)
    check(same(both, [cmd, sft], cmd), "⇧ tapped over a locked ⌘: both latched, only ⌘ locked: \(both)")
    check(same(use(both), cmd, cmd), "a use spends ⇧ and leaves ⌘ locked")
    check(same(tap(cmd, both), sft, []), "a tap on the locked ⌘ leaves the latched ⇧")
    check(same(tap(sft, hold(opt, hold(cmd, none))), [cmd, opt, sft], [cmd, opt]), "two locked, one latched")
    check(same(use(hold(ctl, hold(sft, hold(opt, hold(cmd, none))))), [cmd, sft, opt, ctl], [cmd, sft, opt, ctl]), "all four locked, a use spends none")

    // What goes out: ⌘Z three times from one hold, each ⌘Z whole; from one tap, the first alone.
    var s = locked
    var undone = 0
    for _ in 0..<3 {
        if KeyChord.press(uZ, with: s.latched) == KeyChord.press(uZ, with: [.command]) { undone += 1 }
        s = use(s)
    }
    check(undone == 3, "⌘ locked: \(undone) of 3 presses of Z carried ⌘")
    s = tapped
    var carried: [Bool] = []
    for _ in 0..<3 {
        carried.append(KeyChord.press(uZ, with: s.latched) == KeyChord.press(uZ, with: [.command]))
        s = use(s)
    }
    check(carried == [true, false, false], "⌘ tapped: only the first press of Z carried it: \(carried)")

    // Random sessions: whatever the order of taps, holds and uses, what is locked stays latched, a use
    // leaves exactly what is locked, and a cap tapped while locked is let go of whole.
    var rng = Rng(state: 0x10C4_ED01)
    let flags: [KeyModifiers] = [.shift, .control, .option, .command]
    var broke = 0, locks = 0, releases = 0, spends = 0
    for _ in 0..<2000 {
        var st = none
        for step in 0..<rng.below(40) + 1 {
            let f = rng.pick(flags)
            switch rng.below(3) {
            case 0:
                let was = st.locked.contains(f)
                st = tap(f, st)
                if was { releases += 1; if st.latched.contains(f) || st.locked.contains(f) { broke += 1 } }
            case 1:
                st = hold(f, st)
                locks += 1
                if !st.locked.contains(f) || !st.latched.contains(f) { broke += 1 }
            default:
                let before = st.locked
                st = use(st)
                spends += 1
                if st.latched != before || st.locked != before { broke += 1 }
            }
            if !st.locked.isSubset(of: st.latched) { broke += 1; print("FAIL: step \(step): \(st)") }
        }
    }
    check(broke == 0, "random sessions: \(broke) steps broke a rule")
    check(locks > 5000 && releases > 1000 && spends > 5000, "the sessions locked \(locks), released \(releases), spent \(spends) times")

    // A use as the input view and the trackpad spend it (ModifierLock.used): what is latched after it, or
    // nothing to tell the key row when all it carried is locked, or it carried nothing.
    check(ModifierLock.used(latched: cmd, locked: []) == [], "a use spends a tapped ⌘")
    check(ModifierLock.used(latched: cmd, locked: cmd) == nil, "a use of a locked ⌘ alone spends nothing: the row is not told")
    check(ModifierLock.used(latched: [cmd, sft], locked: cmd) == cmd, "a use of ⌘ locked and ⇧ tapped leaves ⌘")
    check(ModifierLock.used(latched: [], locked: []) == nil, "a use with nothing carried spends nothing")

    // Hold to Lock Modifiers turned off: every lock let go whole, a tapped latch kept for its one use.
    check(ModifierLock.switchKey == "Sill.holdToLockModifiers", "the switch is stored as Sill.holdToLockModifiers: \(ModifierLock.switchKey)")
    check(ModifierLock.defaultOn == false, "Hold to Lock Modifiers is off unless turned on")
    let off = ModifierLock.switchedOff(latched: [cmd, sft, opt], locked: [cmd, opt])
    check(off.latched == sft && off.locked == [], "the switch off: ⌘ and ⌥ let go, the tapped ⇧ kept: \(off)")
    let offNone = ModifierLock.switchedOff(latched: ctl, locked: [])
    check(offNone.latched == ctl && offNone.locked == [], "the switch off with nothing locked changes nothing: \(offNone)")
}

// MARK: The key row's modifiers while no key row shows them (#268's hidden lock; ModifierLock.carried)
//
// What is latched and locked lives in the stream screen, which outlives the key row. On the device's
// side, in full screen and under the laptop pose's Keyboard toggle no key row is on screen; before this
// rule every key, character and click there went out with it, unseen: ⌘ locked upright, the device
// turned on its side, and "quit" typed there went out as ⌘Q (a hardware keyboard's letters too: while
// anything is latched they go through the text system, KeyTyping). The model: the stream screen's
// latched and locked; the layout (upright or on its side, the controls shown or hidden, the row
// displaced by the laptop pose's keyboard); the input view and the trackpad given their modifiers as
// the layouts give them (carried) and spending them after each use as they do (used, then the stream
// screen's spent); the key row's caps (tapped, and held with the switch on) only while it is on screen.

/// Whether an event carries a modifier: a key with any of the four, or a modifier's own key.
func carriesModifier(_ e: InputEvent) -> Bool {
    guard case .key(let usage, _, let modifiers) = e else { return false }
    return modifiers & modifierBits != 0 || KeyModifiers.flag(forKey: usage) != nil
}

/// The stream screen's key row state and the layout it is drawn in. `rule`: the layouts give their input
/// views what ModifierLock.carried gives; without it, what is latched as it is (the glue before the rule).
struct KeyRowScreen {
    var latched: KeyModifiers = []
    var locked: KeyModifiers = []
    var upright = true, hidden = false, displaced = false
    var switchOn = true
    var rule = true
    var rowShown: Bool { ModifierLock.keyRowOnScreen(upright: upright, controlsHidden: hidden, rowDisplaced: displaced) }
    /// What the layout on screen gives its input view and its trackpad.
    var given: (latched: KeyModifiers, locked: KeyModifiers) {
        guard rule else { return (latched, locked) }
        return (ModifierLock.carried(latched, keyRowOnScreen: rowShown), ModifierLock.carried(locked, keyRowOnScreen: rowShown))
    }
    /// A character typed (the on-screen keyboard's, or a hardware keyboard's through the text system): as
    /// the key carrying ⌘, ⌃ or ⌥ while one is given (InputOverlayView.sendLatched), else as typed text;
    /// then the use, as the input view spends it and the stream screen hears it.
    mutating func type(_ usage: UInt16, _ text: String) -> [InputEvent] {
        let g = given
        let events: [InputEvent] = g.latched.isDisjoint(with: .shortcutMakers) ? [.text(text)] : KeyChord.press(usage, with: g.latched)
        if ModifierLock.used(latched: g.latched, locked: g.locked) != nil { latched = ModifierLock.spent(locked: locked) }
        return events
    }
    /// The key row's own key (esc, tab, an arrow), and the trackpad's click: only while the row is on
    /// screen, both carrying what is latched (KeyChord.press; the click's modifiers' keys around it).
    mutating func rowKey(_ usage: UInt16) -> [InputEvent] {
        guard rowShown else { return [] }
        let g = given
        let events = KeyChord.press(usage, with: g.latched)
        if HeldCap.spendsLatch(events) { latched = ModifierLock.spent(locked: locked) }
        return events
    }
    mutating func tap(_ f: KeyModifiers) {
        guard rowShown else { return }
        (latched, locked) = ModifierLock.tapped(f, latched: latched, locked: locked)
    }
    mutating func hold(_ f: KeyModifiers) {
        guard rowShown, switchOn else { return }
        (latched, locked) = ModifierLock.held(f, latched: latched, locked: locked)
    }
    mutating func switchOff() {
        switchOn = false
        (latched, locked) = ModifierLock.switchedOff(latched: latched, locked: locked)
    }
}

do {
    let cmd = KeyModifiers.command, sft = KeyModifiers.shift
    let uQ: UInt16 = 0x14, uU: UInt16 = 0x18, uI: UInt16 = 0x0C, uT: UInt16 = 0x17
    let quit: [(UInt16, String)] = [(uQ, "q"), (uU, "u"), (uI, "i"), (uT, "t")]

    // Where a key row is on screen: upright, the controls shown, its caps in view.
    for upright in [false, true] {
        for hidden in [false, true] {
            for displaced in [false, true] {
                let shown = ModifierLock.keyRowOnScreen(upright: upright, controlsHidden: hidden, rowDisplaced: displaced)
                check(shown == (upright && !hidden && !displaced),
                      "upright \(upright), the controls hidden \(hidden), the row displaced \(displaced): a key row on screen \(shown)")
            }
        }
    }
    // What a key, a character or a click carries: everything while it shows, nothing while it does not.
    for bits in 0..<16 {
        let m = KeyModifiers(rawValue: (bits & 1 != 0 ? KeyModifiers.shift.rawValue : 0) | (bits & 2 != 0 ? KeyModifiers.control.rawValue : 0)
                             | (bits & 4 != 0 ? KeyModifiers.option.rawValue : 0) | (bits & 8 != 0 ? KeyModifiers.command.rawValue : 0))
        check(ModifierLock.carried(m, keyRowOnScreen: true) == m && ModifierLock.carried(m, keyRowOnScreen: false) == [],
              "\(names(m.rawValue)): carried in full while the row shows, not at all while it does not")
    }

    // #268's hidden lock, as the review found it: ⌘ locked upright, the device turned on its side, "quit"
    // typed. Before the rule ⌘Q; with it, q, u, i and t as typed text, and upright again ⌘ is locked as
    // it was, so Z goes out as ⌘Z.
    var before = KeyRowScreen(rule: false)
    before.hold(cmd)
    before.upright = false
    let sentBefore = quit.flatMap { before.type($0.0, $0.1) }
    check(sentBefore.first == key(0xE3, true, command) && sentBefore.contains(key(uQ, true, command)),
          "before the rule, \"quit\" typed sideways after ⌘ was locked upright went out as ⌘Q: \(sentBefore.prefix(4))")
    var s = KeyRowScreen()
    s.hold(cmd)
    s.upright = false
    let sent = quit.flatMap { s.type($0.0, $0.1) }
    check(sent == quit.map { InputEvent.text($0.1) }, "\"quit\" typed on its side goes out as typed text, no ⌘Q: \(sent)")
    check(s.latched == cmd && s.locked == cmd, "⌘ set aside, still locked: \(s.latched), \(s.locked)")
    s.upright = true
    check(s.type(uZ, "z") == KeyChord.press(uZ, with: .command), "upright again, Z goes out as ⌘Z")
    check(s.latched == cmd && s.locked == cmd, "and ⌘ stays locked")
    // The same in full screen, and under the laptop pose's Keyboard toggle; and a tapped latch likewise.
    for place in ["full screen", "the Keyboard toggle"] {
        var t = KeyRowScreen()
        t.hold(cmd)
        t.tap(sft)
        if place == "full screen" { t.hidden = true } else { t.displaced = true }
        let out = quit.flatMap { t.type($0.0, $0.1) } + t.rowKey(uEsc)
        check(out == quit.map { InputEvent.text($0.1) }, "\(place): \"quit\" as typed text, and no key of the row's: \(out)")
        check(t.latched == [cmd, sft] && t.locked == cmd, "\(place): ⌘ locked and ⇧ latched set aside: \(t.latched), \(t.locked)")
        t.hidden = false; t.displaced = false
        check(t.rowKey(uLeft) == KeyChord.press(uLeft, with: [cmd, sft]) && t.latched == cmd,
              "\(place) over: ⌘⇧← goes out, the ⇧ spent and ⌘ kept: \(t.latched)")
    }
    // A latch alone, as before the lock: set aside on its side, spent upright by its one use.
    var latch = KeyRowScreen()
    latch.tap(cmd)
    latch.upright = false
    check(latch.type(uC, "c") == [.text("c")] && latch.latched == cmd, "a tapped ⌘ on its side: C typed, ⌘ set aside")
    latch.upright = true
    check(latch.type(uC, "c") == KeyChord.press(uC, with: .command) && latch.latched == [], "upright again: ⌘C, and the latch spent")
    // A cap cannot be touched where no key row shows: nothing changes there.
    var unseen = KeyRowScreen()
    unseen.upright = false
    unseen.tap(cmd); unseen.hold(sft)
    check(unseen.latched == [] && unseen.locked == [], "no key row on screen, no cap changes anything")
    // The switch off: a hold does nothing, and turned off mid-session every lock goes.
    var offScreen = KeyRowScreen()
    offScreen.hold(cmd)
    offScreen.tap(sft)
    offScreen.switchOff()
    check(offScreen.latched == sft && offScreen.locked == [], "the switch turned off: ⌘'s lock let go, ⇧ kept: \(offScreen.latched)")
    offScreen.hold(cmd)
    check(offScreen.locked == [] && offScreen.latched == sft, "the switch off: a hold locks nothing")

    // Random sessions: taps, holds, characters, the row's keys and clicks, turns, full screen, the laptop
    // pose's keyboard and the switch, in any order. Nothing sent while no key row is on screen carries a
    // modifier; everything sent while one is carries exactly what is latched; a layout change never
    // changes what is latched or locked (set aside, never forgotten); a use while none shows spends
    // nothing; one while it shows leaves what is locked; locked stays within latched; and the switch off,
    // nothing is locked. Beside each, the glue before the rule, counting what it sent unseen.
    var rng = Rng(state: 0x2681_0C4D)
    let flags: [KeyModifiers] = [.shift, .control, .option, .command]
    let typed: [(UInt16, String)] = [(uQ, "q"), (uZ, "z"), (uC, "c"), (uS, "s"), (uA, "a")]
    var broke = 0, sideways = 0, hiddenSent = 0, unseenBefore = 0, shownSent = 0, sessionsLocked = 0
    for _ in 0..<3000 {
        var st = KeyRowScreen(), old = KeyRowScreen(rule: false)
        st.switchOn = rng.chance(80); old.switchOn = st.switchOn
        var everLocked = false
        for _ in 0..<(rng.below(60) + 1) {
            let shownBefore = st.rowShown
            let state = (st.latched, st.locked)
            switch rng.below(10) {
            case 0, 1:
                let f = rng.pick(flags); st.tap(f); old.tap(f)
            case 2:
                let f = rng.pick(flags); st.hold(f); old.hold(f)
            case 3, 4:
                let k = rng.pick(typed)
                let given = st.given
                let out = st.type(k.0, k.1), outOld = old.type(k.0, k.1)
                if !shownBefore {
                    hiddenSent += 1
                    if out.contains(where: carriesModifier) { broke += 1; print("FAIL: sent unseen: \(out)") }
                    if (st.latched, st.locked) != state { broke += 1; print("FAIL: a use while no key row shows spent something") }
                    if outOld.contains(where: carriesModifier) { unseenBefore += 1 }
                } else {
                    shownSent += 1
                    let want: [InputEvent] = given.latched.isDisjoint(with: .shortcutMakers) ? [.text(k.1)] : KeyChord.press(k.0, with: state.0)
                    if out != want || st.latched != st.locked { broke += 1; print("FAIL: shown, \(out) for \(want); after it \(st.latched)") }
                }
            case 5:
                let u = rng.pick([uEsc, uLeft, uRight])
                let out = st.rowKey(u); _ = old.rowKey(u)
                if !shownBefore && !out.isEmpty { broke += 1 }
                if shownBefore && (out != KeyChord.press(u, with: state.0) || st.latched != st.locked) { broke += 1 }
            case 6, 7, 8:
                // Another layout: upright with the row in view about half the time; else on its side, full
                // screen (either way up), or the laptop pose's keyboard over the row.
                switch rng.below(8) {
                case 0, 1, 2, 3: st.upright = true; st.hidden = false; st.displaced = false
                case 4: st.upright = false; st.displaced = false; sideways += 1
                case 5: st.hidden = true
                case 6: st.upright = true; st.displaced = true
                default: st.upright = false; st.hidden = rng.chance(50); st.displaced = false; sideways += 1
                }
                old.upright = st.upright; old.hidden = st.hidden; old.displaced = st.displaced
                if (st.latched, st.locked) != state { broke += 1; print("FAIL: a change of layout changed the state") }
            default:
                if rng.chance(30) { st.switchOff(); old.switchOff() }
            }
            if !st.locked.isSubset(of: st.latched) { broke += 1; print("FAIL: locked \(st.locked) not within latched \(st.latched)") }
            if !st.switchOn && !st.locked.isEmpty { broke += 1; print("FAIL: the switch off, \(st.locked) locked") }
            if !st.rowShown && (st.given.latched != [] || st.given.locked != []) { broke += 1 }
            if !st.locked.isEmpty { everLocked = true }
        }
        if everLocked { sessionsLocked += 1 }
    }
    check(broke == 0, "random sessions: \(broke) steps broke a rule")
    check(hiddenSent > 5000 && shownSent > 5000 && sideways > 3000 && sessionsLocked > 1000,
          "the sessions typed \(hiddenSent) characters with no key row on screen and \(shownSent) with one, turned on their side \(sideways) times, locked something in \(sessionsLocked)")
    check(unseenBefore > 1000, "before the rule, \(unseenBefore) of those \(hiddenSent) went out with a modifier no key row showed")
    print("hidden lock: \(hiddenSent) characters typed with no key row on screen, none carrying a modifier; before the rule \(unseenBefore) did")
}

// MARK: A finger held on a modifier's cap (ModifierHold, #268, with Hold to Lock Modifiers on)
//
// Each cap's touch on its own: its timer locks at holdSeconds if that finger is still on it, and the cap's
// action as the finger lifts (just before or after the press ends) is the hold's end, not a tap, which would
// let the lock go; an action with no touch, after a finger slid off, or for a touch that never locked, is a
// tap. Two fingers on two caps are two touches: before, one touch on ⇧ while ⌘ was held reset ⌘'s, and ⌘'s
// lift then let its lock go.

do {
    let cmd = KeyModifiers.command, sft = KeyModifiers.shift
    let window = HeldCap.actionWindow
    // A short touch: the timer stopped at the lift, the action a tap.
    var h = ModifierHold()
    _ = h.touchDown(cmd)
    h.touchUp(cmd, at: 10.4)
    check(h.activated(cmd, at: 10.41), "a short touch's action is a tap")
    // A hold: locked at the timer, the action at the lift its end (after the press's end, and before it).
    var g = ModifierHold()
    let id = g.touchDown(cmd)
    check(g.holdElapsed(cmd, touch: id), "the timer locks while the finger is on the cap")
    check(!g.holdElapsed(cmd, touch: id), "and only once")
    g.touchUp(cmd, at: 11.2)
    check(!g.activated(cmd, at: 11.25), "the hold's action at its lift is its end, not a tap")
    check(g.activated(cmd, at: 11.3), "the next action, with no touch, is a tap")
    var early = ModifierHold()
    let e1 = early.touchDown(cmd)
    _ = early.holdElapsed(cmd, touch: e1)
    check(!early.activated(cmd, at: 20), "the hold's action before its press ends is its end too")
    // The window after the lift: an action within it is the hold's, one after it a tap.
    for (delay, tap) in [(0.0, false), (window, false), (window + 0.01, true), (5.0, true)] {
        var w = ModifierHold()
        let i = w.touchDown(sft)
        _ = w.holdElapsed(sft, touch: i)
        w.touchUp(sft, at: 30)
        check(w.activated(sft, at: 30 + delay) == tap, "a hold's action \(delay) s after its lift: a tap \(tap)")
    }
    // A timer that is not the touch on the cap now: lifted already, or another touch since.
    var stale = ModifierHold()
    let first = stale.touchDown(cmd)
    stale.touchUp(cmd, at: 40.3)
    check(!stale.holdElapsed(cmd, touch: first), "a timer after its finger lifted locks nothing")
    let second = stale.touchDown(cmd)
    check(!stale.holdElapsed(cmd, touch: first) && stale.holdElapsed(cmd, touch: second), "a stale timer locks nothing; the new touch's does")
    // Two fingers: ⌘ held until it locks, ⇧ tapped meanwhile, ⌘ lifted: ⇧'s a tap, ⌘'s the hold's end.
    var two = ModifierHold()
    let c = two.touchDown(cmd)
    let s1 = two.touchDown(sft)
    check(two.holdElapsed(cmd, touch: c), "a touch on ⇧ does not stop ⌘'s hold")
    two.touchUp(sft, at: 50.2)
    check(two.activated(sft, at: 50.2), "⇧'s short touch is a tap")
    two.touchUp(cmd, at: 51)
    check(!two.activated(cmd, at: 51.05), "⌘'s lift is still its hold's end")
    check(!two.holdElapsed(sft, touch: s1), "⇧'s timer, stopped at its lift, never locks")
    // No touch at all (VoiceOver, Switch Control, Voice Control, Full Keyboard Access): a tap.
    var none = ModifierHold()
    check(none.activated(.option, at: 1), "an action with no touch is a tap")
    // A hold whose finger slid off: no action; the next one, later, is a tap.
    var slid = ModifierHold()
    let sl = slid.touchDown(.control)
    _ = slid.holdElapsed(.control, touch: sl)
    slid.touchUp(.control, at: 60)
    check(slid.activated(.control, at: 63), "after a hold slid off, a later action is a tap")
    // A lift told twice keeps the first: the window runs from when the finger left.
    var twice = ModifierHold()
    let tw = twice.touchDown(.option)
    _ = twice.holdElapsed(.option, touch: tw)
    twice.touchUp(.option, at: 70)
    twice.touchUp(.option, at: 72)
    check(twice.activated(.option, at: 72.2), "a hold lifted at 70 and told again at 72: an action at 72.2 is a tap")

    // A quick tap in a row that slides, its action told before its press (HeldCap's `latePress`): the action is the tap, and
    // the press after it, ended at once, starts no lock and ends none; the taps and the hold after it are their own.
    var late = ModifierHold()
    for time in [80.0, 80.15, 80.8] {
        check(late.activated(cmd, at: time), "a quick tap's action, told first, at \(time): a tap")
        let l = late.touchDown(cmd)
        late.touchUp(cmd, at: time + 0.037)
        check(!late.holdElapsed(cmd, touch: l), "its press, told late, locks nothing")
    }
    let hold = late.touchDown(cmd)
    check(late.holdElapsed(cmd, touch: hold), "a hold right after quick taps locks")
    late.touchUp(cmd, at: 82.2)
    check(!late.activated(cmd, at: 82.2), "and its action is its end")
    check(late.activated(cmd, at: 82.4), "a quick tap 0.2 s after a hold lets the lock go")
    _ = late.touchDown(cmd)
    late.touchUp(cmd, at: 82.402)
    check(late.activated(cmd, at: 82.6), "and the next latches")

    // Random sessions: touches on the four caps, overlapping as fingers do (never two on one cap), each a
    // tap (lifted before holdSeconds) or a hold (lifted after), its action as it lifts (up to 0.05 s
    // before or 0.3 s after, either way round) or none (slid off), and actions with no touch; the view's
    // timers as it runs them (started at a touch, stopped at its lift, firing at holdSeconds). Each action
    // must be what the person did: a tap's a tap, a hold's its end, one with no touch a tap; and the
    // key row's state through ModifierLock must end as the person left it.
    var rng = Rng(state: 0x4D0D_1F1E)
    let caps: [KeyModifiers] = [.shift, .control, .option, .command]
    var wrong = 0, holds = 0, taps = 0, bare = 0, overlapped = 0
    for _ in 0..<2000 {
        enum Step { case down(KeyModifiers, Int), timer(KeyModifiers, Int), up(KeyModifiers, Int), action(KeyModifiers, Int?) }
        var timeline: [(Double, Int, Step)] = []
        var busyUntil: [UInt64: Double] = [:]
        var intent: [Int: Bool] = [:]              // a touch's number: a hold?
        var order = 0
        var t = 0.0
        for n in 0..<(rng.below(12) + 1) {
            let cap = rng.pick(caps)
            t += Double(rng.below(120)) / 100
            let start = max(t, busyUntil[cap.rawValue] ?? 0)
            if rng.chance(15) {
                timeline.append((start, order, .action(cap, nil))); order += 1; bare += 1
                busyUntil[cap.rawValue] = start + 0.01
                continue
            }
            let isHold = rng.chance(50)
            let length = isHold ? ModifierLock.holdSeconds + 0.1 + Double(rng.below(150)) / 100
                                : 0.05 + Double(rng.below(80)) / 100
            intent[n] = isHold
            timeline.append((start, order, .down(cap, n))); order += 1
            timeline.append((start + ModifierLock.holdSeconds, order, .timer(cap, n))); order += 1
            timeline.append((start + length, order, .up(cap, n))); order += 1
            if rng.chance(85) {
                let at = start + length + (rng.chance(30) ? -Double(rng.below(5)) / 100 : Double(rng.below(30)) / 100)
                timeline.append((at, order, .action(cap, n))); order += 1
            }
            busyUntil[cap.rawValue] = start + length + window + 0.05
            if busyUntil.values.filter({ $0 > start }).count > 1 { overlapped += 1 }
        }
        timeline.sort { $0.0 != $1.0 ? $0.0 < $1.0 : $0.1 < $1.1 }
        var hold = ModifierHold()
        var ids: [Int: Int] = [:]                   // a touch's number: its id
        var down: [UInt64: Int] = [:]               // the touch a finger is on each cap with
        var state: (latched: KeyModifiers, locked: KeyModifiers) = ([], [])
        var want: (latched: KeyModifiers, locked: KeyModifiers) = ([], [])
        for (time, _, step) in timeline {
            switch step {
            case .down(let cap, let n):
                ids[n] = hold.touchDown(cap); down[cap.rawValue] = n
            case .timer(let cap, let n):
                // The view stops a touch's timer at its lift: it fires only while that finger is on the cap.
                guard down[cap.rawValue] == n, let id = ids[n] else { continue }
                if hold.holdElapsed(cap, touch: id) { state = ModifierLock.held(cap, latched: state.latched, locked: state.locked) }
            case .up(let cap, let n):
                if down[cap.rawValue] == n { down[cap.rawValue] = nil }
                hold.touchUp(cap, at: time)
            case .action(let cap, let n):
                let isTap = hold.activated(cap, at: time)
                let expected = n.map { !(intent[$0] ?? false) } ?? true
                if isTap != expected { wrong += 1; print("FAIL: touch \(n.map(String.init) ?? "none") on \(names(cap.rawValue)): a tap \(isTap)") }
                if isTap { state = ModifierLock.tapped(cap, latched: state.latched, locked: state.locked); taps += 1 } else { holds += 1 }
            }
            // What the person did, step by step: a hold locks at its timer, a tap toggles at its action.
            if case .timer(let cap, let n) = step, intent[n] == true, down[cap.rawValue] == n {
                want = ModifierLock.held(cap, latched: want.latched, locked: want.locked)
            }
            if case .action(let cap, let n) = step, n.map({ !(intent[$0] ?? false) }) ?? true {
                want = ModifierLock.tapped(cap, latched: want.latched, locked: want.locked)
            }
        }
        if state.latched != want.latched || state.locked != want.locked { wrong += 1; print("FAIL: the row ended \(state), the person left \(want)") }
    }
    check(wrong == 0, "random sessions: \(wrong) actions or end states not what the person did")
    check(holds > 1500 && taps > 2000 && bare > 1000 && overlapped > 1000,
          "the sessions ended \(holds) holds, tapped \(taps) times (\(bare) with no touch), with fingers on two caps at once \(overlapped) times")
    print("modifier hold: 2000 sessions, \(holds) holds ended as holds, \(taps) taps (\(bare) with no touch), fingers on two caps at once \(overlapped) times")
}

// MARK: Where the lock meets main's newer key row and the ⌘ shortcuts on a Mac (set-070-a, 2026-11-30)
//
// Since #397 was made, main gave an iPhone's key row the arrow keys (#410, PhoneKeyRow: ← ↓ ↑ → after shift,
// held caps as esc and tab are) and lifted a phone's rows above any keyboard (#418, PhoneKeyboardLift), and #404
// claims the ⌘ shortcuts with key commands on a Mac. What a lock does with each, as the key row and the input
// view do it.

do {
    let cmd = KeyModifiers.command, sft = KeyModifiers.shift
    let uUp: UInt16 = 0x52, uDown: UInt16 = 0x51
    let arrows: [(UInt16, String)] = [(uLeft, "←"), (uDown, "↓"), (uUp, "↑"), (uRight, "→")]

    // The arrow keys' row (#410): each arrow a held cap (HeldCap), its key down at the touch with what is latched
    // and up at the lift. With ⌘ locked, three presses of each are three ⌘-arrows, each down and up whole, and ⌘
    // stays locked through all twelve; with ⌘ only tapped, the first arrow alone carries it.
    var row = HeldCap()
    var state: (latched: KeyModifiers, locked: KeyModifiers) = ModifierLock.held(cmd, latched: [], locked: [])
    var whole = 0, kept = 0, t = 10.0
    for (usage, _) in arrows {
        for _ in 0..<3 {
            let events = row.touchDown(usage, latched: state.latched, at: t) + row.touchUp(usage, at: t + 0.1)
            if events == KeyChord.down(usage, with: cmd) + KeyChord.up(usage, with: cmd) { whole += 1 }
            if HeldCap.spendsLatch(events) { state.latched = ModifierLock.spent(locked: state.locked) }
            if state.latched == cmd && state.locked == cmd { kept += 1 }
            t += 1
        }
    }
    check(whole == 12 && kept == 12, "⌘ locked: ← ↓ ↑ → three times each from the arrow keys' row, \(whole) of 12 whole ⌘-arrows, ⌘ locked after \(kept)")
    var tappedRow = HeldCap()
    var tapped: (latched: KeyModifiers, locked: KeyModifiers) = ModifierLock.tapped(cmd, latched: [], locked: [])
    var carriedCmd: [Bool] = []
    for (usage, _) in arrows {
        let events = tappedRow.touchDown(usage, latched: tapped.latched, at: t) + tappedRow.touchUp(usage, at: t + 0.1)
        carriedCmd.append(events.contains(key(0xE3, true, command)))
        if HeldCap.spendsLatch(events) { tapped.latched = ModifierLock.spent(locked: tapped.locked) }
        t += 1
    }
    check(carriedCmd == [true, false, false, false], "⌘ tapped: the first arrow alone carries it: \(carriedCmd)")
    // A lock and a tapped ⇧ on the arrows: ⌘⇧← once, then ⌘← (the selection's word-by-word moves), ⌘ still locked.
    var mixed = HeldCap()
    var both = ModifierLock.tapped(sft, latched: cmd, locked: cmd)
    let first = mixed.touchDown(uLeft, latched: both.latched, at: t) + mixed.touchUp(uLeft, at: t + 0.1)
    if HeldCap.spendsLatch(first) { both.latched = ModifierLock.spent(locked: both.locked) }
    let second = mixed.touchDown(uLeft, latched: both.latched, at: t + 1) + mixed.touchUp(uLeft, at: t + 1.1)
    check(first == KeyChord.down(uLeft, with: [cmd, sft]) + KeyChord.up(uLeft, with: [cmd, sft])
          && second == KeyChord.down(uLeft, with: cmd) + KeyChord.up(uLeft, with: cmd) && both.latched == cmd && both.locked == cmd,
          "⌘ locked and ⇧ tapped: ⌘⇧← then ⌘←, ⌘ still locked")

    // The rows above any keyboard (#418): a phone's key row stays on screen with the keyboard up, so what is locked
    // rides what is typed there; a hardware keyboard's letters go through iPadOS's text system while anything is
    // latched (KeyTyping), so they carry it too. The Duo's laptop pose, whose keyboard can take the row's place
    // (the Keyboard toggle), is #397's `rowDisplaced`, above.
    let phoneTyping = KeyRowScreen()
    check(phoneTyping.rowShown, "a phone upright with its keyboard up: the key row on screen above it")
    var typing = KeyRowScreen()
    typing.hold(cmd)
    check(typing.type(uZ, "z") == KeyChord.press(uZ, with: .command) && typing.type(uZ, "z") == KeyChord.press(uZ, with: .command)
          && typing.latched == cmd && typing.locked == cmd, "the keyboard up, ⌘ locked: Z twice is ⌘Z twice, ⌘ still locked")
    let latchedTyping = KeyTyping.of(inputMode: "en-US", keyboards: ["en-US"], composing: false,
                                     latched: !ModifierLock.carried(typing.latched, keyRowOnScreen: typing.rowShown).isEmpty, macRepeats: true)
    var sideways = typing
    sideways.upright = false
    let sidewaysTyping = KeyTyping.of(inputMode: "en-US", keyboards: ["en-US"], composing: false,
                                      latched: !ModifierLock.carried(sideways.latched, keyRowOnScreen: sideways.rowShown).isEmpty, macRepeats: true)
    check(latchedTyping == .text && sidewaysTyping == .keys,
          "a hardware keyboard with ⌘ locked: iPadOS types while the row shows the lock (the letter carries it), the Mac on the device's side (it carries nothing)")

    // The ⌘ shortcuts' key commands on a Mac (#404): each claims a character with ⌘ held, so a letter typed with a
    // lock and no ⌘ held never meets one (it goes through the text system, above), and a command fired while ⌘ is
    // locked sends its own shortcut once, through `commanded`, whatever is latched: the input view hands it the
    // command's modifiers alone and spends nothing, as a press through pressesBegan carries UIKit's flags alone.
    var keys = ForwardedKeys()
    let cmdW = keys.commanded(0x1A, modifiers: command, at: 20)
    check(cmdW == [key(0x1A, true, command), key(0x1A, false, 0)] && keys.released(0x1A) == .text,
          "⌘ locked on the row, ⌘W by its key command on a Mac: ⌘W once, nothing left down: \(cmdW)")
    check(ForwardedKeys.shortcutCommandKeys.allSatisfy { ForwardedKeys.goesAsKey($0.usage, modifiers: command, typing: .text) },
          "every key a ⌘ command claims goes as a key with ⌘ held whoever types, as through pressesBegan")
    check(ModifierLock.used(latched: cmd, locked: cmd) == nil, "nothing a lock alone carries is spent by a use, a command's or another")
}

// MARK: The words (ModifierLock.Copy): Settings › This iPad › Keys, and the caps for VoiceOver

do {
    check(ModifierLock.Copy.group == "Keys" && ModifierLock.Copy.title == "Hold to Lock Modifiers", "the group and the switch's names")
    check(ModifierLock.Copy.footnote == "Touch and hold ctrl, opt, cmd or shift for a second to keep it on for every key and click, until you tap it again. A locked key shows a lock.",
          "the switch's footnote: \(ModifierLock.Copy.footnote)")
    check(ModifierLock.holdSeconds == 1 && ModifierLock.Copy.footnote.contains("for a second"), "the footnote's second is the hold's")
    check(ModifierLock.Copy.lockAction == "Lock until released", "the cap's accessibility action")
    check(ModifierLock.Copy.capLabel("Command", latched: false, locked: false) == "Command, hold for the next key", "a cap off, as before")
    check(ModifierLock.Copy.capLabel("Command", latched: true, locked: false) == "Command, on for the next key.",
          "a tapped cap: on for the next key, never \"held\", the gesture that locks: \(ModifierLock.Copy.capLabel("Command", latched: true, locked: false))")
    check(ModifierLock.Copy.capLabel("Command", latched: true, locked: true) == "Command, locked. Tap to release.", "a locked cap")
}

print(failures == 0 ? "ok: \(checks) checks" : "FAILED: \(failures) of \(checks) checks")
exit(failures == 0 ? 0 : 1)
