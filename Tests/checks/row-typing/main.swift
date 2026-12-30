import Foundation

// The key row's modifiers and what is typed (iOSClient/RowTyping.swift; docs/steps/2026-12-22-typing-bugs.md has the
// table). A model of the input view (InputOverlayView.insert, .forward, .sendKeyCommand, .deleteBackward) says what
// goes to the Mac; `events` prints a scripted session's messages as JSON for Scripts/typed-keys-check/row.py.

var passed = 0, failed = 0
func check(_ ok: Bool, _ label: String, _ detail: @autoclosure () -> String = "") {
    if ok { passed += 1; if !quiet { print("ok   \(label)") } } else { failed += 1; print("FAIL \(label): \(detail())") }
}
let quiet = CommandLine.arguments.contains("events")

struct Device {
    var latched: KeyModifiers = [], locked: KeyModifiers = []
    var language: String? = "en-US"
    var composing = false
    var sent: [InputEvent] = []
    private var forwarded = ForwardedKeys()

    init(latched: KeyModifiers = [], locked: KeyModifiers = [], language: String? = "en-US") {
        (self.latched, self.locked, self.language) = (latched.union(locked), locked, language)
    }
    mutating func used() { if let left = ModifierLock.used(latched: latched, locked: locked) { latched = left } }
    /// `insertText` and `insertDictationResult`.
    mutating func types(_ text: String, dictated: Bool = false) {
        if !composing, !latched.isDisjoint(with: .shortcutMakers), text.count == 1, HIDKey.usage(for: text.first!) != nil, let events = RowTyping.events(for: text, row: latched) {
            sent += events; used(); return
        }
        if !composing, latched.contains(.shift), SoftNewlines.takesLatchedShift(text), let usage = HIDKey.usage(for: text.first!),
           ForwardedKeys.shiftedKeyUsages.contains(usage) {
            sent += KeyChord.press(usage, with: latched); used(); return
        }
        if !composing, !dictated, let events = RowTyping.events(for: text, row: latched, language: language) {
            sent += events; used(); return
        }
        var capitals = RowTyping.capitals(latched: latched, locked: locked)
        sent.append(.text(capitals.taken(by: text, language: language)))
        used()
    }
    mutating func eachKey(_ text: String) { for c in text { types(String(c)) } }
    /// One edit that goes out in pieces (`typedActions`: a dictated line break's lines, a correction's text): one
    /// `Capitals` for the whole of it.
    mutating func edits(_ pieces: [String]) {
        var capitals = RowTyping.capitals(latched: latched, locked: locked)
        for piece in pieces { sent.append(.text(capitals.taken(by: piece, language: language))) }
        used()
    }
    /// A hardware key, down and up.
    mutating func presses(_ usage: UInt16, _ modifiers: KeyModifiers = [], typing: KeyTyping = .text) {
        for down in [true, false] {
            let press = down ? forwarded.pressed(usage, modifiers: modifiers.rawValue, at: 1, typing: typing) : forwarded.released(usage)
            if case .send(let event) = RowTyping.carrying(latched, press) {
                if down, KeyModifiers.flag(forKey: usage) == nil { used() }
                sent.append(event)
            }
        }
    }
}

/// As a Mac from before combinations by their character is sent them (StreamClient.sendInput; `Tests/checks/combination-keys`).
func forOlderMac(_ events: [InputEvent]) -> [InputEvent] {
    events.flatMap { event -> [InputEvent] in
        if case .combination(let character, let modifiers) = event { return KeyChord.usPress(character, with: KeyModifiers(rawValue: modifiers)) } else { return [event] }
    }
}

/// What arrived there, short: text in quotes, a key's down by its usage with the modifiers it carries; ups and the
/// modifiers' own keys left out.
func arrived(_ events: [InputEvent]) -> String {
    forOlderMac(events).compactMap { event -> String? in
        switch event {
        case .text(let t): return "\"\(t)\""
        case .key(let usage, true, let m) where KeyModifiers.flag(forKey: usage) == nil:
            let f = KeyModifiers(rawValue: m)
            return (f.contains(.control) ? "⌃" : "") + (f.contains(.option) ? "⌥" : "") + (f.contains(.shift) ? "⇧" : "")
                + (f.contains(.command) ? "⌘" : "") + String(usage, radix: 16)
        default: return nil
        }
    }.joined(separator: " ")
}
func row(_ expected: String, _ label: String, latched: KeyModifiers = [], locked: KeyModifiers = [], language: String? = "en-US", _ act: (inout Device) -> Void) {
    var d = Device(latched: latched, locked: locked, language: language)
    act(&d)
    check(arrived(d.sent) == expected, label, "arrived \(arrived(d.sent)), expected \(expected)")
}

if quiet {
    // A scripted session, as the device sends it: shift locked, "abc 1-"; let go, "de"; shift tapped, "fg"; ⌘ locked, "+z".
    var d = Device(locked: .shift)
    d.eachKey("abc 1-")
    (d.latched, d.locked) = ([], []); d.eachKey("de")
    d.latched = .shift; d.eachKey("fg")
    (d.latched, d.locked) = (.command, .command); d.eachKey("+z")
    let encoder = JSONEncoder(); encoder.outputFormatting = .withoutEscapingSlashes
    for event in d.sent { print(String(decoding: try! encoder.encode(event), as: UTF8.self)) }
    exit(0)
}

// Shift, letters.
row("\"a\" \"b\" \"c\"", "no shift: as typed") { $0.eachKey("abc") }
row("\"1\" \"0\" \"-\" \" \" \"/\"", "no shift: digits, marks and a space as typed, as text, no keys") { $0.eachKey("10- /") }
row("\"A\" \"b\" \"c\"", "shift tapped: the next letter", latched: .shift) { $0.eachKey("abc") }
row("\"A\" \"B\" \"C\"", "shift locked: every letter (Noah, B27)", locked: .shift) { $0.eachKey("abc") }
row("\"A\" \"B\"", "the iOS keyboard's own shift alone") { $0.eachKey("AB") }
row("\"A\" \"B\"", "both shifts: capitals still", locked: .shift) { $0.eachKey("AB") }
// Shift, digits, marks, space, Return, Tab, backspace.
row("⇧1e \"b\"", "shift tapped, 1: its key with Shift, then nothing latched", latched: .shift) { $0.eachKey("1b") }
row("⇧1e ⇧27 ⇧2d ⇧2c", "shift locked: 1, 0, - and space as their keys with Shift", locked: .shift) { $0.eachKey("10- ") }
row("\"!\" \"?\"", "a mark typed with the iOS keyboard's shift is itself", locked: .shift) { $0.eachKey("!?") }
row("⇧28 ⇧2b", "shift locked: Return and Tab", locked: .shift) { $0.eachKey("\n\t") }
row("\"\r\n\" \"\n\n\"", "a voice keyboard's line breaks stay text", locked: .shift) { $0.types("\r\n"); $0.types("\n\n") }
// ⌘, ⌃ and ⌥.
row("⌘16 \"s\"", "⌘ tapped, s, then s", latched: .command) { $0.eachKey("ss") }
row("⌘1d ⌘1d", "⌘ locked, z twice", locked: .command) { $0.eachKey("zz") }
row("⌘16", "⌘ and the iOS keyboard's capital: ⌘S, not ⇧⌘S", latched: .command) { $0.eachKey("S") }
row("⇧⌘2e ⇧⌘38 ⇧⌘1e", "⌘ and a mark typed with Shift: ⌘+, ⌘?, ⌘!", locked: .command) { $0.eachKey("+?!") }
row("⌘2e", "⌘=", locked: .command) { $0.eachKey("=") }
row("⇧⌘1d ⇧⌘1e ⇧⌘2e", "⌘ and shift locked", locked: [.command, .shift]) { $0.eachKey("z1+") }
row("⌥1a ⌥1e ⌃6", "⌥w, ⌥1, ⌃c", locked: .option) { $0.eachKey("w1"); ($0.latched, $0.locked) = (.control, .control); $0.types("c") }
row("\"é\" \"😀\"", "⌘ and a character with no key: as text", locked: .command) { $0.eachKey("é😀") }
row("⌘6 \"с\"", "⌘ tapped, с on a Russian keyboard: ⌘C, then с", latched: .command, language: "ru-RU") { $0.eachKey("сс") }
row("⌘4 ⌃1d", "⌘ф is ⌘A, ⌃я ⌃Z", locked: .command, language: "ru-RU") { $0.types("Ф"); ($0.latched, $0.locked) = (.control, .control); $0.types("я") }
row("", "⌘ї, on an older Mac with no key for it: nothing, and no letter typed", latched: .command, language: "uk-UA") { $0.types("ї") }
row("\"с\" \"со\"", "dictated, or a word: text", locked: .command, language: "ru-RU") { $0.types("с", dictated: true); $0.types("со") }
row("\"с\"", "while an input method composes, its own", locked: .command, language: "ru-RU") { $0.composing = true; $0.types("с") }
check(RowTyping.shifted.count == 21 && RowTyping.shifted.values.allSatisfy { HIDKey.usage(for: $0) != nil }
      && RowTyping.shifted.keys.allSatisfy { HIDKey.usage(for: $0) == nil }, "the 21 marks a US keyboard types with Shift, each on a key of its own")
row("\"1\" \"-\" \" \"", "nothing latched: a digit, a mark and a space are text") { $0.eachKey("1- ") }
check(RowTyping.chord(for: "+", row: .command).map { $0.usage == 0x2E && $0.modifiers == [.command, .shift] } == true, "⌘ and +: the = key with Shift, as a US keyboard has it")
do {
    var once = RowTyping.Capitals.first
    let said = [once.taken(by: "ab", language: nil), once.taken(by: "cd", language: nil)]
    check(said == ["Ab", "cd"], "a tapped shift is spent within an edit of two parts", "\(said)")
}
// Words that come whole: a swiped word, dictation, an input method's pick.
row("\"HELLO THERE 2\"", "shift locked, words whole: every letter", locked: .shift) { $0.types("hello there 2") }
row("\" Hello\" \"x\"", "shift tapped, a word whole: its first letter, then none", latched: .shift) { $0.types(" hello"); $0.types("x") }
row("\"2nd\" \"x\"", "shift tapped, a word that starts with a digit: spent on it", latched: .shift) { $0.types("2nd"); $0.types("x") }
row("\"5\" \" \"", "a dictated digit and space are words, no keys", locked: .shift) { $0.types("5", dictated: true); $0.types(" ", dictated: true) }
row("\"1\"", "while an input method composes, its keys are its own", locked: .shift) { $0.composing = true; $0.types("1") }
row("\"Hello\" \"there\" \"x\"", "shift tapped, one edit in two pieces: the first letter of the first, then none", latched: .shift) { $0.edits(["hello", "there"]); $0.types("x") }
row("\" \" \"Hello\" \"there\"", "shift tapped, a space's piece first: kept for the first letter after it", latched: .shift) { $0.edits([" ", "hello", "there"]) }
row("\"HELLO\" \"THERE\" \"X\"", "shift locked, one edit in two pieces: every letter", locked: .shift) { $0.edits(["hello", "there"]); $0.types("x") }
// Other scripts.
row("\"Ж\" \"Ω\" \"É\"", "Cyrillic, Greek, accents", locked: .shift) { $0.eachKey("жωé") }
row("\"你\" \"か\" \"한\"", "scripts with no capitals", locked: .shift) { $0.eachKey("你か한") }
row("\"İ\" \"I\"", "a Turkish keyboard", locked: .shift, language: "tr-TR") { $0.eachKey("iı") }
row("\"I\"", "i on any other", locked: .shift, language: nil) { $0.eachKey("i") }
row("\"ß\"", "a letter whose capital is two characters stays one", locked: .shift) { $0.eachKey("ß") }
do {
    var all = RowTyping.Capitals.all
    let text = "straße ﬁne ŉ e\u{301} été 😀👍🏽 ΐ"
    check(all.taken(by: text, language: "de-DE").count == text.count, "as many characters as typed: the backspaces over them still fit")
    check(RowTyping.capitals(latched: .command, locked: .command) == .asTyped && RowTyping.capitals(latched: .shift, locked: .command) == .first, "only Shift capitalizes")
}
// A hardware keyboard.
row("⌘50 50", "⌘ tapped on the row, a hardware ←, then ←", latched: .command) { $0.presses(0x50); $0.presses(0x50) }
row("⇧4f ⇧4f", "shift locked on the row, a hardware → twice", locked: .shift) { $0.presses(0x4F); $0.presses(0x4F) }
row("⇧⌘16", "shift locked on the row, a hardware ⌘S", locked: .shift) { $0.presses(0x16, .command) }
do {
    var d = Device(locked: .shift)
    d.presses(0xE3, .command)
    check(d.sent == [.key(hidUsage: 0xE3, down: true, modifiers: KeyModifiers.command.rawValue), .key(hidUsage: 0xE3, down: false, modifiers: 0)]
          && d.latched == .shift, "a hardware ⌘ on its own stays as it is", "\(d.sent)")
    var one = Device(latched: .command)
    one.presses(0xE1, .shift, typing: .keys)
    check(one.latched == .command, "a modifier's own key spends no latch")
    one.presses(0x50)
    check(one.sent.last == .key(hidUsage: 0x50, down: false, modifiers: 0), "a key's up carries what is down on the Mac alone", "\(one.sent)")
    check(RowTyping.carrying(.command, .text) == .text && RowTyping.carrying(.command, .swallow) == .swallow, "a key that is not the Mac's stays")
}

print("row-typing: \(passed) passed, \(failed) failed")
exit(failed == 0 ? 0 : 1)
