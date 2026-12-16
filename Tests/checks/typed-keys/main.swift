import Foundation

// Tests/checks/typed-keys: LayoutKeys (the layout's table, typed text's keys or string) and TypedKeys (the events a
// typed text becomes, in order). Layouts are fixtures written from macOS's own (US/ABC on ANSI, French AZERTY):
// what UCKeyTranslate gives for a key plain, with Shift, Option and both, nil for a dead key.

var passed = 0
var failed = 0
func check(_ condition: Bool, _ label: String, _ detail: @autoclosure () -> String = "") {
    if condition { passed += 1; return }
    failed += 1
    let d = detail()
    print("FAIL \(label)" + (d.isEmpty ? "" : ": \(d)"))
}

typealias Press = LayoutKeys.Press
typealias Event = TypedKeys.Event
let shiftFlag: UInt64 = 0x02_0000

// MARK: Fixtures

/// A layout: key → (plain, Shift, Option, Shift+Option); "" for a dead key, nil for nothing listed.
struct Layout {
    var keys: [UInt16: [String?]] = [:]
    func translate(_ key: UInt16, _ shift: Bool, _ option: Bool) -> String? {
        guard let row = keys[key] else { return nil }
        let i = (shift ? 1 : 0) + (option ? 2 : 0)
        guard i < row.count, let s = row[i], !s.isEmpty else { return nil }
        return s
    }
}

// US (ABC) on an ANSI keyboard: the main block, the keypad (which the table leaves out), the control keys, a few
// Option characters and its dead keys (⌥E, ⌥U, ⌥I, ⌥N, ⌥`).
var us = Layout()
let usRows: [(UInt16, String, String)] = [
    (0, "a", "A"), (1, "s", "S"), (2, "d", "D"), (3, "f", "F"), (4, "h", "H"), (5, "g", "G"), (6, "z", "Z"),
    (7, "x", "X"), (8, "c", "C"), (9, "v", "V"), (11, "b", "B"), (12, "q", "Q"), (13, "w", "W"), (14, "e", "E"),
    (15, "r", "R"), (16, "y", "Y"), (17, "t", "T"), (18, "1", "!"), (19, "2", "@"), (20, "3", "#"), (21, "4", "$"),
    (22, "6", "^"), (23, "5", "%"), (24, "=", "+"), (25, "9", "("), (26, "7", "&"), (27, "-", "_"), (28, "8", "*"),
    (29, "0", ")"), (30, "]", "}"), (31, "o", "O"), (32, "u", "U"), (33, "[", "{"), (34, "i", "I"), (35, "p", "P"),
    (37, "l", "L"), (38, "j", "J"), (39, "'", "\""), (40, "k", "K"), (41, ";", ":"), (42, "\\", "|"), (43, ",", "<"),
    (44, "/", "?"), (45, "n", "N"), (46, "m", "M"), (47, ".", ">"), (49, " ", " "), (50, "`", "~"),
]
for (k, plain, shifted) in usRows { us.keys[k] = [plain, shifted, nil, nil] }
// Option: ⌥2 ™, ⌥⇧2 €, ⌥G ©, ⌥S ß, ⌥C ç, ⌥⇧C Ç, ⌥Space a no-break space; dead: ⌥E ´, ⌥U ¨, ⌥I ˆ, ⌥N ˜, ⌥` `.
us.keys[19]![2] = "™"; us.keys[19]![3] = "€"; us.keys[5]![2] = "©"; us.keys[1]![2] = "ß"
us.keys[8]![2] = "ç"; us.keys[8]![3] = "Ç"; us.keys[49]![2] = "\u{A0}"; us.keys[49]![3] = "\u{A0}"
for k: UInt16 in [14, 32, 34, 45, 50] { us.keys[k]![2] = "" }
// The control keys: Return, Tab, Delete, Escape, Forward Delete; and the keypad's digits, its Enter and its *.
us.keys[36] = ["\r", "\r", "\r", "\r"]; us.keys[48] = ["\t", "\t", "\t", "\t"]; us.keys[51] = ["\u{8}", "\u{8}", "\u{8}", "\u{8}"]
us.keys[53] = ["\u{1B}", "\u{1B}", "\u{1B}", "\u{1B}"]; us.keys[117] = ["\u{7F}", "\u{7F}", "\u{7F}", "\u{7F}"]
us.keys[76] = ["\u{3}", "\u{3}", "\u{3}", "\u{3}"]; us.keys[67] = ["*", "*", "*", "*"]
for (k, d) in [(82, "0"), (83, "1"), (84, "2"), (85, "3"), (86, "4"), (87, "5"), (88, "6"), (89, "7"), (91, "8"), (92, "9")] {
    us.keys[UInt16(k)] = [d, d, d, d]
}
// A key that types two units (as some layouts' keys do), left out.
us.keys[10] = ["ab", "AB", nil, nil]
let usTable = LayoutKeys.table(translate: us.translate)

// French (AZERTY), the keys that matter: A and Q, Z and W swapped; the digits with Shift; é, è, ç, à on their own
// keys; @ on its own key (10, the ISO key); ^ dead (33).
var fr = Layout()
let frRows: [(UInt16, String, String)] = [
    (12, "a", "A"), (0, "q", "Q"), (13, "z", "Z"), (6, "w", "W"), (14, "e", "E"), (46, ",", "?"), (41, "m", "M"),
    (18, "&", "1"), (19, "é", "2"), (20, "\"", "3"), (21, "'", "4"), (23, "(", "5"), (22, "§", "6"), (26, "è", "7"),
    (28, "!", "8"), (25, "ç", "9"), (29, "à", "0"), (10, "@", "#"), (49, " ", " "), (4, "h", "H"), (37, "l", "L"),
    (31, "o", "O"),
]
for (k, plain, shifted) in frRows { fr.keys[k] = [plain, shifted, nil, nil] }
fr.keys[33] = ["", "", nil, nil]          // ^ and ¨: dead
fr.keys[42] = ["`", "£", "@", "#"]         // ` and £; ⌥ gives @ again (the plain key wins)
let frTable = LayoutKeys.table(translate: fr.translate)

// MARK: 1. The table

check(usTable["a"] == Press(virtualKey: 0), "US a is key 0, plain")
check(usTable["A"] == Press(virtualKey: 0, shift: true), "US A is key 0 with Shift")
check(usTable["@"] == Press(virtualKey: 19, shift: true), "US @ is key 19 with Shift")
check(usTable[" "] == Press(virtualKey: 49), "US space is key 49, plain (Shift types it too: the plain key wins)")
check(usTable["1"] == Press(virtualKey: 18), "US 1 is the main block's key 18, never the keypad's 83")
check(usTable["*"] == Press(virtualKey: 28, shift: true), "US * is ⇧8 (key 28), never the keypad's 67")
check(usTable["0"] == Press(virtualKey: 29), "US 0 is key 29, never the keypad's 82")
check(!usTable.values.contains { LayoutKeys.keypad.contains($0.virtualKey) }, "no keypad key in the table")
check(usTable["\r"] == nil && usTable["\t"] == nil && usTable["\u{8}"] == nil && usTable["\u{1B}"] == nil
      && usTable["\u{7F}"] == nil && usTable["\u{3}"] == nil, "no control character in the table")
check(!usTable.keys.contains { $0.utf16.count != 1 } && !usTable.values.contains(Press(virtualKey: 10))
      && !usTable.values.contains(Press(virtualKey: 10, shift: true)), "nothing longer than one UTF-16 unit (key 10's \"ab\")")
// A layout whose characters only the keypad types gives nothing: every keypad key is left out.
var pad = Layout()
for (i, k) in LayoutKeys.keypad.sorted().enumerated() { let c = String(UnicodeScalar(0x3B1 + i)!); pad.keys[k] = [c, c.uppercased(), nil, nil] }
for k: UInt16 in [65, 67, 69, 71, 75, 76, 78, 81, 82, 83, 84, 85, 86, 87, 88, 89, 91, 92] where pad.keys[k] == nil { pad.keys[k] = ["?", "?", nil, nil] }
check(LayoutKeys.table(translate: pad.translate).isEmpty, "the keypad's 18 keys type nothing into the table")
check(usTable["™"] == Press(virtualKey: 19, option: true), "US ™ is ⌥2")
check(usTable["€"] == Press(virtualKey: 19, shift: true, option: true), "US € is ⌥⇧2")
check(usTable["ç"] == Press(virtualKey: 8, option: true), "US ç is ⌥C")
check(usTable["´"] == nil && usTable["é"] == nil && usTable["ñ"] == nil, "a dead key's accent and what it makes are not in the table")
check(usTable.count == 48 + 47 + 7, "US: 48 plain characters, 47 more with Shift (Space is plain) and 7 with Option", "\(usTable.count)")
check(frTable["a"] == Press(virtualKey: 12) && frTable["q"] == Press(virtualKey: 0), "AZERTY a is key 12, q key 0")
check(frTable["1"] == Press(virtualKey: 18, shift: true), "AZERTY 1 is ⇧&")
check(frTable["é"] == Press(virtualKey: 19), "AZERTY é is its own key, plain")
check(frTable["@"] == Press(virtualKey: 10), "AZERTY @ is its own plain key, not ⌥`")
check(frTable["^"] == nil && frTable["¨"] == nil, "AZERTY's dead ^ and ¨ are not in the table")
// Among equals the first found wins: plain before Shift before Option, and the lowest key.
var twin = Layout(); twin.keys[3] = ["x", "Y", "Z", nil]; twin.keys[2] = ["x", "Z", "Y", nil]; twin.keys[5] = [nil, nil, "W", "W"]
let twinTable = LayoutKeys.table(translate: twin.translate)
check(twinTable["x"] == Press(virtualKey: 2), "two keys type x plain: the lower key")
check(twinTable["Y"] == Press(virtualKey: 3, shift: true) && twinTable["Z"] == Press(virtualKey: 2, shift: true),
      "a character typed with Shift on one key and Option on another: the Shift key")
check(twinTable["W"] == Press(virtualKey: 5, option: true), "Option alone before Shift with Option")
check(LayoutKeys.better(Press(virtualKey: 9), than: Press(virtualKey: 1, shift: true))
      && !LayoutKeys.better(Press(virtualKey: 1, shift: true), than: Press(virtualKey: 9))
      && !LayoutKeys.better(Press(virtualKey: 9, option: true), than: Press(virtualKey: 1, shift: true)),
      "better: fewer modifiers only")
check(LayoutKeys.typable("a") == "a" && LayoutKeys.typable(nil) == nil && LayoutKeys.typable("") == nil
      && LayoutKeys.typable(" ") == " " && LayoutKeys.typable("\u{1F}") == nil && LayoutKeys.typable("😀") == nil,
      "typable: one unit, no control character")
check(LayoutKeys.typingPress(for: "A", in: usTable) == Press(virtualKey: 0, shift: true)
      && LayoutKeys.typingPress(for: "€", in: usTable) == nil && LayoutKeys.typingPress(for: "™", in: usTable) == nil
      && LayoutKeys.typingPress(for: "你", in: usTable) == nil, "typing takes plain and Shift keys, never Option")
// Every key the table gives types its character again (the round trip), on both layouts.
for (name, layout, table) in [("US", us, usTable), ("AZERTY", fr, frTable)] {
    let wrong = table.filter { c, p in layout.translate(p.virtualKey, p.shift, p.option) != String(c) }
    check(wrong.isEmpty, "\(name): every entry types its character again", "\(wrong)")
}

// MARK: 2. Keys or the string

check(LayoutKeys.typing(inputMethod: false, locked: false) == .keys, "a plain layout: keys")
check(LayoutKeys.typing(inputMethod: true, locked: false) == .text, "an input method on the Mac: the string")
check(LayoutKeys.typing(inputMethod: true, locked: true) == .keys, "an input method, the Mac locked: keys")
check(LayoutKeys.typing(inputMethod: false, locked: true) == .keys, "a plain layout, the Mac locked: keys")

// MARK: 3. The events, in order

func u(_ s: String) -> [UInt16] { Array(s.utf16) }
func key(_ k: UInt16, _ s: String, shift: Bool = false) -> [Event] {
    let f: UInt64 = shift ? shiftFlag : 0
    return [Event(k, down: true, flags: f, units: u(s)), Event(k, down: false, flags: f, units: u(s))]
}
func plain(_ k: UInt16) -> [Event] { [Event(k, down: true), Event(k, down: false)] }
let shiftDown = [Event(56, down: true, flags: shiftFlag)]
let shiftUp = [Event(56, down: false, flags: 0)]
func events(_ s: String, _ table: [Character: Press] = usTable, _ typing: LayoutKeys.Typing = .keys) -> [Event] {
    TypedKeys.events(for: s, table: table, typing: typing)
}

check(events("") == [], "nothing typed: no event")
check(events("hi") == key(4, "h") + key(34, "i"), "hi: keys 4 and 34, no flags, the string on each")
check(events("H") == shiftDown + key(4, "H", shift: true) + shiftUp, "H: Shift down, key 4 with Shift, Shift up")
check(events("WORD") == shiftDown + key(13, "W", shift: true) + key(31, "O", shift: true) + key(15, "R", shift: true)
      + key(2, "D", shift: true) + shiftUp, "WORD: one Shift around the run (10 events, not 16)")
check(events("Hi") == shiftDown + key(4, "H", shift: true) + shiftUp + key(34, "i"), "Hi: Shift up before i")
check(events("a@b") == key(0, "a") + shiftDown + key(19, "@", shift: true) + shiftUp + key(11, "b"), "a@b")
check(events("A\nB") == shiftDown + key(0, "A", shift: true) + shiftUp + plain(36) + shiftDown + key(11, "B", shift: true) + shiftUp,
      "Shift is up before Return (⇧Return is a chat's line break, not Send)")
check(events("A\tB") == shiftDown + key(0, "A", shift: true) + shiftUp + plain(48) + shiftDown + key(11, "B", shift: true) + shiftUp,
      "Shift is up before Tab (⇧Tab goes back)")
check(events("A\u{8}") == shiftDown + key(0, "A", shift: true) + shiftUp + plain(51), "Shift is up before Delete")
check(events("A\r\nb") == shiftDown + key(0, "A", shift: true) + shiftUp + plain(36) + key(11, "b"), "CRLF is one Return")
check(events("A€") == shiftDown + key(0, "A", shift: true) + shiftUp + key(0, "€"),
      "Shift is up before a character typed as key 0 (€, behind Option)")
check(events("é😀你") == key(0, "é") + key(0, "😀") + key(0, "你"), "é (dead key), emoji and Han: key 0 and the string")
check(events("e\u{301}") == key(0, "e\u{301}"), "a decomposed é is one character on key 0, its string whole")
check(events("Hello", usTable, .text) == key(0, "H") + key(0, "e") + key(0, "l") + key(0, "l") + key(0, "o"),
      "an input method on the Mac: every character key 0 with its string, no Shift, as main posted it")
check(events("x\ny", usTable, .text) == key(0, "x") + plain(36) + key(0, "y"), "the string's Return is still Return")
check(events("Hello", [:]) == key(0, "H") + key(0, "e") + key(0, "l") + key(0, "l") + key(0, "o"),
      "no table (a layout with no data): key 0 and the string")
check(events("1é@", frTable) == shiftDown + key(18, "1", shift: true) + shiftUp + key(19, "é") + key(10, "@"),
      "AZERTY: 1 with Shift, é and @ plain")

// The string the brief asks for, on US.
let brief = "Hello, World! é 你好 😀 @#€"
let briefEvents = events(brief)
let briefWant = shiftDown + key(4, "H", shift: true) + shiftUp + key(14, "e") + key(37, "l") + key(37, "l") + key(31, "o")
    + key(43, ",") + key(49, " ") + shiftDown + key(13, "W", shift: true) + shiftUp + key(31, "o") + key(15, "r")
    + key(37, "l") + key(2, "d") + shiftDown + key(18, "!", shift: true) + shiftUp + key(49, " ") + key(0, "é")
    + key(49, " ") + key(0, "你") + key(0, "好") + key(49, " ") + key(0, "😀") + key(49, " ")
    + shiftDown + key(19, "@", shift: true) + key(20, "#", shift: true) + shiftUp + key(0, "€")
check(briefEvents == briefWant, "\(brief): as the table gives it", "\(briefEvents.count) events")
check(briefEvents.count == 56 && brief.count == 24, "\(brief): 56 events for 24 characters (main posted 48)", "\(briefEvents.count)")

// MARK: 4. Rules over many strings

/// Replays events: keys down, Shift's state, the HID table's flags after each event; the strings typed in order.
func replay(_ events: [Event]) -> (balanced: Bool, endFlags: UInt64, typed: String, stray: String?) {
    var down = Set<UInt16>()
    var shift = false
    var flags: UInt64 = 0
    var typed: [UInt16] = []
    var stray: String?
    for e in events {
        if e.virtualKey == 56 && e.units.isEmpty {
            if e.down == shift { stray = stray ?? "Shift \(e.down ? "down" : "up") twice" }
            shift = e.down
            if e.flags != (shift ? shiftFlag : 0) { stray = stray ?? "Shift's event carries \(e.flags)" }
        } else {
            if e.down { if down.contains(e.virtualKey) { stray = stray ?? "key \(e.virtualKey) down twice" }; down.insert(e.virtualKey) }
            else { if !down.contains(e.virtualKey) { stray = stray ?? "key \(e.virtualKey) up, never down" }; down.remove(e.virtualKey) }
            if e.flags & ~shiftFlag != 0 { stray = stray ?? "a modifier besides Shift: \(e.flags)" }
            if (e.flags & shiftFlag != 0) != shift { stray = stray ?? "key \(e.virtualKey)'s Shift flag \(e.flags) with Shift \(shift ? "down" : "up")" }
            if e.flags & shiftFlag != 0, e.units.isEmpty { stray = stray ?? "Return, Tab or Delete under Shift" }
            if e.down { typed += e.units.isEmpty ? (e.virtualKey == 36 ? [10] : e.virtualKey == 48 ? [9] : [8]) : e.units }
        }
        flags = e.flags
    }
    return (down.isEmpty && !shift, flags, String(utf16CodeUnits: typed, count: typed.count), stray)
}
/// What the text types, Return, Tab and Delete as "\n", "\t", "\u{8}" ("\r" and "\r\n" are Return too).
func expected(_ s: String) -> String {
    String(s.map { c -> String in c == "\r" || c == "\r\n" ? "\n" : String(c) }.joined())
}

struct Seeded: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 { state &+= 0x9E37_79B9_7F4A_7C15; var z = state; z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9; z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB; return z ^ (z >> 31) }
}
var seeded = Seeded(state: 257)
let alphabet: [Character] = Array("aAbBzZ09!@#$ ,.?\n\r\t\u{8}é€ß™你😀👋🏽\r\n") + ["e\u{301}", "ç", "Ç", "^", "~", "`", "|"]
var bad: [String] = []
var savedVsMain = 0
for round in 0..<3000 {
    let s = String((0..<Int.random(in: 0...24, using: &seeded)).map { _ in alphabet.randomElement(using: &seeded)! })
    for (table, typing) in [(usTable, LayoutKeys.Typing.keys), (frTable, .keys), (usTable, .text)] {
        let evs = events(s, table, typing)
        let r = replay(evs)
        if !r.balanced || r.endFlags != 0 || r.stray != nil || r.typed != expected(s) {
            bad.append("round \(round) \(s.debugDescription): balanced \(r.balanced), end \(r.endFlags), \(r.stray ?? ""), typed \(r.typed.debugDescription)")
        }
        // Never more than 4 events a character (main posted 2), and with .text exactly main's 2.
        if evs.count > 4 * s.count || (typing == .text && evs.count != 2 * s.count) {
            bad.append("round \(round) \(s.debugDescription): \(evs.count) events for \(s.count) characters")
        }
        if typing == .text, evs.contains(where: { $0.virtualKey == 56 && $0.units.isEmpty }) { bad.append("round \(round): Shift with .text") }
        if typing == .keys, table == usTable {
            // Each character's key down is the table's own key for it, or key 0 where typing takes none.
            let downs = evs.filter { $0.down && !($0.virtualKey == 56 && $0.units.isEmpty) }
            for (c, e) in zip(s, downs) {
                let want: UInt16
                switch TypedText.step(for: c) {
                case .returnKey: want = 36
                case .tabKey: want = 48
                case .backspaceKey: want = 51
                case .unicode: want = LayoutKeys.typingPress(for: c, in: table)?.virtualKey ?? 0
                }
                if e.virtualKey != want { bad.append("round \(round) \(c.debugDescription): key \(e.virtualKey), not \(want)"); break }
            }
            savedVsMain += 2 * s.count + 2 * s.filter { LayoutKeys.typingPress(for: $0, in: table)?.shift == true }.count - evs.count
        }
    }
}
check(bad.isEmpty, "3,000 random strings on US, AZERTY and as text: every key up, no flag left, the text typed whole and in order",
      bad.prefix(3).joined(separator: "; "))
check(savedVsMain > 0, "a run of capitals under one Shift saves events against a Shift a character", "\(savedVsMain)")

print("typed-keys: \(passed) checks passed, \(failed) failed")
exit(failed == 0 ? 0 : 1)
