// A combination by its key's character, from the device to the key a Mac presses (README.md says what is checked).
import Foundation

// A mutant that never ends or never stops taking memory is stopped here: 60 s, 2 GB.
let watchdog = Thread {
    let began = Date()
    while true {
        Thread.sleep(forTimeInterval: 0.2)
        var use = rusage()
        getrusage(RUSAGE_SELF, &use)
        if Date().timeIntervalSince(began) > 60 || use.ru_maxrss > 2_000_000_000 { print("stopped: 60 s or 2 GB"); exit(9) }
    }
}
watchdog.start()

var passes = 0, fails = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String) { if ok { passes += 1 } else { fails += 1; if fails < 40 { print("FAIL \(what())") } } }
func eq<T: Equatable>(_ a: T, _ b: T, _ what: @autoclosure () -> String) { check(a == b, "\(what()): \(a) (want \(b))") }

let shift = KeyModifiers.shift, ctrl = KeyModifiers.control, opt = KeyModifiers.option, cmd = KeyModifiers.command
typealias K = CombinationKeys

// MARK: The layouts

struct Fixture {
    let rows: [UInt16: [String?]]
    func types(_ key: UInt16, _ shift: Bool, _ option: Bool, _ command: Bool) -> String? {
        guard let row = rows[key] else { return nil }
        return command ? (shift || option ? nil : row[4]) : row[(shift ? 1 : 0) + (option ? 2 : 0)]
    }
}
let fixtures = try! JSONDecoder().decode([String: [String: [String?]]].self, from: Data(contentsOf: URL(fileURLWithPath: "Tests/checks/combination-keys/layouts.json")))
    .mapValues { rows in Fixture(rows: Dictionary(uniqueKeysWithValues: rows.map { (UInt16($0.key)!, $0.value) })) }
let layouts = fixtures.mapValues { K.Layout(translate: $0.types) }
eq(layouts.keys.sorted(), ["DVORAK-QWERTYCMD", "Dvorak", "French", "German", "Russian", "Spanish-ISO", "SwissFrench", "Turkish-QWERTY-PC", "US"], "the nine")

/// "⌘13": the Mac key pressed, by its number, with what is held.
func said(_ press: K.Press?) -> String {
    func held(_ f: UInt64) -> String {
        [(KeyStrokes.control, "⌃"), (KeyStrokes.option, "⌥"), (KeyStrokes.shift, "⇧"), (KeyStrokes.command, "⌘"), (0x80_0000, "fn")].filter { f & $0.0 != 0 }.map(\.1).joined()
    }
    switch press {
    case .key(let usage, let modifiers)?: return held(modifiers) + "\(KeyStrokes.virtualKeys[usage] ?? 999)"
    case .macOS(let key, let flags)?: return "macOS " + held(flags) + "\(key)"
    case nil: return "none"
    }
}
/// What a new device's events press on a new Mac with that layout.
func pressed(_ events: [InputEvent], _ layout: String, hotKeys: [Int: HotKey] = [:]) -> String {
    events.map { event in
        guard case .combination(let text, let modifiers) = event else { return "?" }
        return said(KeyCombination.read(text).flatMap { K.press($0, modifiers: modifiers, layout: layouts[layout]!, hotKeys: hotKeys) })
    }.joined(separator: " ")
}
func by(_ character: Character, _ modifiers: KeyModifiers) -> [InputEvent] { KeyChord.combination(KeyCombination.usKeys[character]!, with: modifiers) }

// MARK: The key row's combinations, key by key. A Mac key's number is its place: 6 is Z's on a US keyboard, W's on a French one.

let wanted: [(name: String, key: Character, held: KeyModifiers, on: [String: String])] = [
    ("Undo", "z", cmd, ["US": "⌘6", "French": "⌘13", "German": "⌘16", "Dvorak": "⌘44", "DVORAK-QWERTYCMD": "⌘6", "Russian": "⌘6", "SwissFrench": "⌘16"]),
    ("Redo", "z", [shift, cmd], ["US": "⇧⌘6", "French": "⇧⌘13", "German": "⇧⌘16", "Dvorak": "⇧⌘44", "Russian": "⇧⌘6"]),
    ("Close", "w", cmd, ["US": "⌘13", "French": "⌘6", "German": "⌘13", "Dvorak": "⌘43", "DVORAK-QWERTYCMD": "⌘13"]),
    ("Copy", "c", cmd, ["US": "⌘8", "French": "⌘8", "Dvorak": "⌘34"]),
    ("Paste", "v", cmd, ["US": "⌘9", "French": "⌘9", "Dvorak": "⌘47", "DVORAK-QWERTYCMD": "⌘9", "Russian": "⌘9"]),
    ("Quit", "q", cmd, ["US": "⌘12", "French": "⌘0", "Dvorak": "⌘7"]),
    ("Lock Screen", "q", [ctrl, cmd], ["US": "⌃⌘12", "French": "⌃⌘0", "German": "⌃⌘12", "Dvorak": "⌃⌘7"]),
    ("Hide Others", "h", [opt, cmd], ["US": "⌥⌘4", "French": "⌥⌘4", "Dvorak": "⌥⌘38"]),
    ("Zoom In", "=", [shift, cmd], ["US": "⇧⌘24", "French": "⇧⌘44", "German": "⌘30", "Dvorak": "⇧⌘30", "DVORAK-QWERTYCMD": "⇧⌘24", "Russian": "⇧⌘24", "Spanish-ISO": "⌘30"]),
    ("Zoom Out", "-", cmd, ["US": "⌘27", "French": "⌘24", "German": "⌘44", "Dvorak": "⌘39", "DVORAK-QWERTYCMD": "⌘27"]),
    ("Back", "[", cmd, ["US": "⌘33", "French": "⌥⇧⌘23", "German": "⌥⌘23", "Dvorak": "⌘27"]),
    ("Forward", "]", cmd, ["US": "⌘30", "French": "⌥⇧⌘27", "German": "⌥⌘22", "Dvorak": "⌘24"]),
    ("Hidden Files", ".", [shift, cmd], ["US": "⇧⌘47", "French": "⇧⌘43", "German": "⇧⌘47", "Dvorak": "⇧⌘14"]),
    ("Clipboard History", "4", cmd, ["US": "⌘21", "French": "⌘21", "German": "⌘21", "Dvorak": "⌘21"]),
    ("Screenshot", "4", [shift, cmd], ["US": "⇧⌘21", "French": "⇧⌘21", "German": "⇧⌘21", "Dvorak": "⇧⌘21"]),
    ("Next Window", "`", cmd, ["US": "⌘50", "German": "⌘50", "French": "⌘50"]),
    ("Help", "/", [shift, cmd], ["US": "⇧⌘44", "French": "⇧⌘46", "German": "⇧⌘27", "Dvorak": "⇧⌘33"]),
    ("the start of a line", "a", ctrl, ["US": "⌃0", "French": "⌃12", "Dvorak": "⌃0", "Russian": "⌃0"]),
]
for one in wanted { for (layout, key) in one.on { eq(pressed(by(one.key, one.held), layout), key, "\(one.name) on \(layout)") } }
// The fault this is for: what the key in the US place is there.
eq(fixtures["French"]!.types(6, false, false, true), "w", "the US place of Z has W on a French keyboard, which closed the window")
eq(fixtures["Dvorak"]!.types(9, false, false, true), "k", "and Paste pressed ⌘K on Dvorak")

// MARK: Every character, on every layout, on a key that types it

let characters = Array(KeyCombination.usKeys.keys) + Array(KeyCombination.usShifted.keys)
eq(characters.count, 47 + 21, "the characters of a US keyboard")
for (name, fixture) in fixtures {
    let typable = Set(fixture.rows.values.flatMap { $0 }.compactMap { $0 })
    for character in characters {
        for held: KeyModifiers in [cmd, [shift, cmd], [ctrl, cmd], [opt, cmd], [ctrl, opt, shift, cmd], ctrl, opt] {
            guard case .key(let usage, let modifiers)? = K.press(character, modifiers: held.rawValue, layout: layouts[name]!), let key = KeyStrokes.virtualKeys[usage] else {
                check(false, "\(name): \(character) has a key"); continue
            }
            check(modifiers & held.rawValue == held.rawValue, "\(name) \(character): what the combination holds stays held")
            let added = modifiers & ~held.rawValue, digit = character.isNumber
            check(added & ~(KeyStrokes.shift | KeyStrokes.option) == 0, "\(name) \(character): nothing but Shift and Option is added")
            if digit { check(added & KeyStrokes.shift == 0, "\(name) \(character): a digit is its key alone") }
            let row = fixture.rows[key] ?? [], there = row.compactMap { $0 }.contains(String(character))
            // Dvorak – QWERTY ⌘ has its marks behind Shift where the plain ones are while ⌘ is down.
            let base = KeyCombination.usShifted[character].map(String.init), moved = base != nil && row.count == 5 && row[4] == base && modifiers & KeyStrokes.shift != 0
            check(there || moved || !typable.contains(String(character)) || usage == KeyCombination.usKey(character)!.usage, "\(name) \(character) with \(KeyStrokes.names(held.rawValue)): key \(key) types it")
            if !typable.contains(String(character)) { eq(usage, KeyCombination.usKey(character)!.usage, "\(name) has no \(character): the US place, as before") }
        }
    }
    // The letters, with ⌘ down: the key that has the letter then, and no other.
    for letter in "abcdefghijklmnopqrstuvwxyz" {
        guard case .key(let usage, KeyStrokes.command)? = K.press(letter, modifiers: cmd.rawValue, layout: layouts[name]!) else { check(false, "\(name) ⌘\(letter)"); continue }
        if name != "Turkish-QWERTY-PC" || letter != "i" { eq(fixture.types(KeyStrokes.virtualKeys[usage]!, false, false, true), String(letter), "\(name) ⌘\(letter)") }
    }
}
// "+" is ⇧4 on a Turkish keyboard, and ⇧⌘4 takes a screenshot.
eq(pressed(by("=", [shift, cmd]), "Turkish-QWERTY-PC"), "⇧⌘24", "Zoom In is never a screenshot")
eq(pressed(by("4", [shift, cmd]), "Turkish-QWERTY-PC"), "⇧⌘21", "and the screenshot is one")
eq(said(K.press("é", modifiers: cmd.rawValue, layout: layouts["French"]!)), "⌘19", "a character of the layout's own, from a later device")
eq(said(K.press("ж", modifiers: cmd.rawValue, layout: layouts["US"]!)), "none", "one no key has")
eq(said(K.press("z", modifiers: cmd.rawValue | 1 << 16 | 1 << 40, layout: layouts["US"]!)), "⌘6", "Caps Lock and what no Mac knows are left out")
eq(K.press("z", modifiers: cmd.rawValue | 1 << 16 | 1 << 40, layout: layouts["US"]!), .key(usage: 0x1D, modifiers: cmd.rawValue), "not a bit of them")
eq(pressed(by("w", ctrl), "DVORAK-QWERTYCMD"), "⌃43", "⌃W on Dvorak – QWERTY ⌘ is Dvorak's: only ⌘ moves the keys")
eq(said(K.press("a", modifiers: ctrl.rawValue, layout: K.Layout(command: ["a": 5]))), "⌃5", "⌃ on a layout that has its Latin letters only with ⌘")
eq(said(K.press("z", modifiers: cmd.rawValue, layout: K.Layout())), "⌘6", "a layout that cannot be read: the US place")

// MARK: macOS's own two, by the shortcut set on this Mac

let asShipped = [27: HotKey(enabled: true, keyCode: 50, modifiers: 0x10_0000), 70: HotKey(enabled: true, keyCode: 2, modifiers: 0x14_0000)]
eq(pressed(by("`", cmd), "French", hotKeys: asShipped), "macOS ⌘50", "the next window, by its place")
eq(pressed(by("d", [ctrl, cmd]), "Dvorak", hotKeys: asShipped), "macOS ⌃⌘2", "Look Up, by its place")
eq(pressed(by("`", cmd), "US", hotKeys: [27: HotKey(enabled: true, keyCode: 122, modifiers: 0x80_0000 | 0x4_0000 | 0x100)]), "macOS ⌃fn122", "one the person set otherwise")
eq(K.press("`", modifiers: cmd.rawValue, layout: layouts["US"]!, hotKeys: [27: HotKey(enabled: true, keyCode: 122, modifiers: 0x4_0000 | 0x100)]), .macOS(keyCode: 122, flags: 0x4_0000), "without the bits the window server keeps for itself")
eq(pressed(by("`", cmd), "US", hotKeys: [27: HotKey(enabled: false, keyCode: 122, modifiers: 0)]), "⌘50", "one that is off is a combination like any other")
eq(pressed(by("`", cmd), "US", hotKeys: [27: HotKey(enabled: true, keyCode: 65535, modifiers: 0)]), "⌘50", "and so is one with no key")
eq(pressed(by("d", cmd), "Dvorak", hotKeys: asShipped), "⌘4", "⌘D is no Look Up")
eq(K.macOS.keys.sorted(), [27, 70], "no others")

// MARK: What goes to the Mac's keys, and that all of it comes up

let device = ObjectIdentifier(watchdog)
for mask in 0..<16 {
    let held = [ctrl, opt, shift, cmd].enumerated().reduce(into: KeyModifiers()) { if mask & 1 << $1.offset != 0 { $0.insert($1.element) } }
    let strokes = K.strokes(usage: 0x1D, modifiers: held.rawValue)
    eq(strokes.map { InputEvent.key(hidUsage: $0.usage, down: $0.down, modifiers: $0.modifiers) }, KeyChord.press(0x1D, with: held), "pressed as a device's own keys are, \(mask)")
    var keys = KeyStrokes(), last: UInt64 = 1
    for s in strokes { last = keys.key(usage: s.usage, down: s.down, modifiers: s.modifiers, from: device)!.last!.flags }
    check(keys.down.isEmpty && last == 0, "nothing is left down, \(mask)")
}

// MARK: The device's side

eq(by("z", cmd), [.combination(character: "z", modifiers: cmd.rawValue)], "⌘Z by its character")
eq([by("=", [shift, cmd]), by("/", [shift, cmd]), by(";", [shift, cmd])], ["+", "?", ":"].map { [.combination(character: $0, modifiers: cmd.rawValue)] }, "⌘+, ⌘? and ⌘:, as the Mac's menus have them")
eq(by(".", [shift, cmd]), [.combination(character: ".", modifiers: cmd.union(shift).rawValue)], "⇧⌘. stays that")
eq(KeyChord.combination(0x52, with: ctrl), KeyChord.press(0x52, with: ctrl), "an arrow is itself")
eq(KeyChord.combination(0x2C, with: cmd), KeyChord.press(0x2C, with: cmd), "and Space, on every layout")
eq(KeyChord.combination(0x1D, with: shift), KeyChord.press(0x1D, with: shift), "a key with Shift alone is no combination")
eq(KeyChord.paste, [.combination(character: "v", modifiers: cmd.rawValue)], "the clipboard's paste")
eq(RowTyping.events(for: "Z", row: cmd), [.combination(character: "z", modifiers: cmd.rawValue)], "a latched ⌘ and the keyboard's capital Z")
eq(RowTyping.events(for: ":", row: cmd), [.combination(character: ":", modifiers: cmd.rawValue)], "a mark is the mark typed")
eq(RowTyping.events(for: " ", row: cmd), KeyChord.press(0x2C, with: cmd), "Space")
eq(RowTyping.events(for: "1", row: shift), KeyChord.press(0x1E, with: shift), "Shift alone: the key, for the Mac's layout to say")
check(RowTyping.events(for: "é", row: cmd) == nil && RowTyping.events(for: "zz", row: cmd) == nil, "what has no key is text")
check(HeldCap.spendsLatch(by("z", cmd)), "one spends what is latched")
eq(pressed(RowTyping.events(for: "z", row: cmd)!, "French"), "⌘13", "a latched ⌘ and z is Undo on a French Mac")
eq(pressed(RowTyping.events(for: "?", row: cmd)!, "German"), "⇧⌘27", "and ? is Help on a German one")
for (character, usage) in KeyCombination.usKeys { eq(HIDKey.usage(for: character), usage, "one table of the US keyboard: \(character)") }

// MARK: A letter of another alphabet (bug-ios-input-2): ⌘ on the row and с on a Russian keyboard is ⌘C, on every Mac

let alphabets = try! JSONDecoder().decode([String: [String: [String?]]].self, from: Data(contentsOf: URL(fileURLWithPath: "Tests/checks/combination-keys/alphabets.json")))
    .mapValues { rows in Fixture(rows: Dictionary(uniqueKeysWithValues: rows.map { (UInt16($0.key)!, $0.value) })) }
    .merging(["Russian": fixtures["Russian"]!]) { $1 }
let everyLayout = layouts.merging(alphabets.mapValues { K.Layout(translate: $0.types) }) { $1 }
eq(RowTyping.onLatinKeys.keys.sorted(), ["ar", "el", "he", "ru"], "the four alphabets with a table")
for (language, name) in [("ru", "Russian"), ("el", "Greek"), ("he", "Hebrew"), ("ar", "Arabic")] {
    let table = Array(RowTyping.onLatinKeys[language]!.unicodeScalars)
    eq(table.count, 26, "\(name): a letter for each of A to Z")
    for (at, latin) in "abcdefghijklmnopqrstuvwxyz".enumerated() {
        // The key macOS has the Latin letter on while ⌘ is down, and what it types without.
        let key = alphabets[name]!.rows.first { $0.value[4] == String(latin) }!
        let typed = key.value[0]!.first!
        eq(Character(table[at]), typed.isLetter ? typed : " ", "\(name)'s \(latin)")
        guard typed.isLetter else { continue }
        for capital in [String(typed), typed.uppercased()] where capital.count == 1 && capital.lowercased() == String(typed) {
            for tag in [language, language + "-XX", language + "_XX"] {
                eq(RowTyping.events(for: capital, row: cmd, language: tag), [.combination(character: String(latin), modifiers: cmd.rawValue)], "⌘ \(capital) on \(tag)")
            }
        }
        // On a Mac with that layout it is the very key, and on every other the one that has the Latin letter.
        guard let events = RowTyping.events(for: String(typed), row: cmd, language: language) else { check(false, "none"); continue }
        eq(events.map { event in if case .combination(let c, let m) = event { return said(K.press(KeyCombination.read(c)!, modifiers: m, layout: everyLayout[name]!)) } else { return "?" } }, ["⌘\(key.key)"], "\(name) \(typed)")
        for layout in layouts.keys { eq(pressed(events, layout), pressed(by(latin, cmd), layout), "\(name) \(typed) on \(layout)") }
    }
}
eq(RowTyping.events(for: "я", row: [ctrl, opt], language: "ru-RU"), [.combination(character: "z", modifiers: KeyModifiers([ctrl, opt]).rawValue)], "⌃⌥ as well")
// A letter with no place in the table, and a keyboard with none: by itself. A Mac that has it presses its key, any other nothing, and none is typed.
eq(RowTyping.events(for: "Б", row: cmd, language: "ru-RU"), [.combination(character: "б", modifiers: cmd.rawValue)], "⌘Б by itself")
eq(pressed(RowTyping.events(for: "Б", row: cmd, language: "ru-RU")!, "Russian"), "⌘43", "…the comma's key on a Russian Mac")
eq(pressed(RowTyping.events(for: "Б", row: cmd, language: "ru-RU")!, "US"), "none", "…and none on a US one")
eq(RowTyping.events(for: "с", row: cmd, language: "bg-BG"), [.combination(character: "с", modifiers: cmd.rawValue)], "a Bulgarian keyboard has с on another key: by itself")
eq(RowTyping.events(for: "с", row: cmd), [.combination(character: "с", modifiers: cmd.rawValue)], "a keyboard iOS does not name")
for one in ["ї", "ა", "ह", "ำ", "٣"] { check(RowTyping.events(for: one, row: cmd, language: "xx") != nil, "never typed over what is selected: \(one)") }
// Shift alone makes no shortcut of a letter that goes by itself either (a keyboard iOS does not name, a Bulgarian one): it is
// text, for the capital to be made of it (`Capitals`). One that is in the table is refused by KeyChord.combination as well, so
// the cases below could not tell.
check(RowTyping.events(for: "ψ", row: shift) == nil && RowTyping.events(for: "с", row: shift, language: "bg-BG") == nil,
      "Shift alone and a letter that goes by itself: text, never a shortcut")
eq(KeyChord.usPress("б", with: cmd), [], "an older Mac is sent nothing for one")
eq(KeyChord.usPress("c", with: cmd), KeyChord.press(0x06, with: cmd), "and ⌘C for the one that is C's")
// As text, as ever: Shift alone, nothing latched, a word, an accent, an emoji, what an input method writes.
for (text, row) in [("с", shift), ("с", []), ("со", cmd), ("é", cmd), ("😀", cmd), ("你", cmd), ("か", cmd), ("한", cmd), ("ㄱ", cmd)] as [(String, KeyModifiers)] {
    check(RowTyping.events(for: text, row: row, language: "ru-RU") == nil, "as text: \(text)")
}
check(source("iOSClient/InputOverlay.swift").contains("let events = RowTyping.events(for: text, row: latchedModifiers, language: textInputMode?.primaryLanguage) {\n            sendLatched(events)"),
      "the input view says which keyboard typed it")

// MARK: An older peer, on each side

/// `InputEvent` as a Mac before combinations reads it: the case is none of its own.
enum Before: Codable, Equatable { case text(String), key(hidUsage: UInt16, down: Bool, modifiers: UInt64) }
for modifiers: KeyModifiers in [cmd, [shift, cmd], [opt, cmd], [ctrl, cmd], ctrl, opt, [ctrl, opt, shift, cmd]] {
    for (_, usage) in KeyCombination.usKeys {
        let new = KeyChord.combination(usage, with: modifiers)
        // What StreamClient.sendInput sends a Mac whose list says no `combinations`.
        let old = new.flatMap { event -> [InputEvent] in if case .combination(let c, let m) = event { return KeyChord.usPress(c, with: KeyModifiers(rawValue: m)) } else { return [event] } }
        eq(old, KeyChord.press(usage, with: modifiers), "an older Mac gets the events it always got, \(usage)")
        check(old.allSatisfy { Wire.decode(Before.self, from: Wire.encode($0)) != nil }, "each of which it reads")
        check(new.allSatisfy { Wire.decode(Before.self, from: Wire.encode($0)) == nil }, "and it could not read the new one, which is why it is sent none")
    }
}
for character in characters {
    for row: KeyModifiers in [cmd, [cmd, shift], opt] {
        let chord = RowTyping.chord(for: String(character), row: row)!
        eq(RowTyping.events(for: String(character), row: row)!.flatMap { event -> [InputEvent] in if case .combination(let c, let m) = event { return KeyChord.usPress(c, with: KeyModifiers(rawValue: m)) } else { return [event] } },
           KeyChord.press(chord.usage, with: chord.modifiers), "typed with a latch, for an older Mac: \(character)")
    }
}
check(!KeyCombination.macTakes(nil) && !KeyCombination.macTakes(0) && KeyCombination.macTakes(1) && KeyCombination.macTakes(2) && KeyCombination.generation == 1, "a Mac says it takes them")
var list = WindowList(macName: "Mac", windows: [], active: .desktop)
check(!String(decoding: Wire.encode(list), as: UTF8.self).contains("combinations"), "a list without it has no key for it")
list.combinations = KeyCombination.generation
check(String(decoding: Wire.encode(list), as: UTF8.self).contains(#""combinations":1"#), "by this name")
struct ListBefore: Decodable { let macName: String }
eq(Wire.decode(ListBefore.self, from: Wire.encode(list))?.macName, "Mac", "an older device reads the list and skips it")
eq(String(decoding: Wire.encode(InputEvent.combination(character: "z", modifiers: 1 << 20)), as: UTF8.self).contains(#""combination":{"#), true, "the case's name")
eq(Wire.decode(InputEvent.self, from: Data(#"{"combination":{"character":"z","modifiers":1048576,"later":1}}"#.utf8)), .combination(character: "z", modifiers: 1 << 20), "its fields, and a later one skipped")
eq(["z", "Z", "é", "+", "", "zz", " ", "\n", "\u{7F}", "👍", String(repeating: "z\u{301}", count: 9)].map(KeyCombination.read), ["z", "z", "é", "+", nil, nil, nil, nil, nil, nil, nil], "one character and nothing else")

// MARK: Where the app and the Mac hang on it

func source(_ path: String) -> String { try! String(contentsOfFile: path, encoding: .utf8) }
let client = source("iOSClient/StreamClient.swift"), injector = source("Sources/SillHost/InputInjector.swift")
check(client.contains("            guard KeyCombination.macTakes(hostCombinations) else {\n                KeyChord.usPress(character, with: KeyModifiers(rawValue: modifiers)).forEach { sendInput($0, byPerson: byPerson) }\n                return\n            }\n"),
      "the last word before the wire: an older Mac's keys")
check(client.contains("        hostCombinations = nil\n") && client.contains("self.hostCombinations = list.combinations\n"), "what a Mac said goes with its session")
check(source("Sources/SillHost/StreamCoordinator.swift").contains("        list.combinations = KeyCombination.generation\n") && source("Sources/SillHost/LockPolicy.swift").contains("        l.combinations = nil\n"), "the list says it, a locked Mac's not")
check(injector.contains("    private func combination(_ text: String, modifiers: UInt64, from device: KeyStrokes.Device) {\n        if lockReading?().locked == true {"), "none is pressed on a locked Mac")
check(source("Sources/SillHost/LayoutReader.swift").contains("(command ? 0x01 : 0) | (shift ? 0x02 : 0) | (option ? 0x08 : 0)"), "the layout is read with ⌘ down too")

print("\(passes) passed, \(fails) failed")
exit(fails == 0 ? 0 : 1)
