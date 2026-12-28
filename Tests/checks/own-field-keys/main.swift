import CoreGraphics
import Foundation

// OwnField (iOSClient/OwnFieldKeys.swift; Noah, 2026-12-28: "if laptop mode is enabled and the keyboard is shown, then use the
// laptop mode keyboard. If the keyboard's not shown but laptop mode is enabled, then show the laptop keyboard. Obviously, if laptop
// mode is not enabled, everything should work as it usually does"). Keys are pressed on the board (LaptopKeys), and what comes of
// them goes into a field of the check's own (`Field`). Compiled by ../module.py.

var failures = 0, checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; if failures <= 60 { print("FAIL (line \(line)): \(what())") } }
}
typealias K = LaptopKeyboard
typealias O = OwnField

// MARK: When

for bits in 0..<64 {
    func on(_ n: Int) -> Bool { bits & (1 << n) != 0 }
    let keyboard = K.Situation(switchOn: on(0), folded: on(1), hardwareKeyboard: on(2), controller: on(3))
    let laptop = on(0) && on(1) && !on(2) && !on(3)
    check(keyboard.takesPlace == laptop, "\(bits): Laptop Keyboard is the keyboard")
    let s = O.Situation(takesPlace: keyboard.takesPlace, field: on(4) ? .text : nil, systemAsked: on(5))
    check(s.typing == (laptop && on(4)), "\(bits): typing")
    check(s.shows == (laptop && on(4) && !on(5)), "\(bits): the keys show")
    check(s.systemShows == (laptop && on(4) && on(5)), "\(bits): iOS's, asked for")
    check(!(s.shows && s.bringsSystem), "\(bits): never two keyboards")
    // Not the keyboard here: a field brings iOS's, as ever, and nothing of this shows.
    if !laptop { check(s.bringsSystem && !s.shows && !s.systemShows && !s.typing, "\(bits): as without Laptop Keyboard") }
    if laptop { check(s.bringsSystem == on(5), "\(bits): iOS's by the hold alone") }
}
// Over the stream: put away or shown, the person's own keyboard here is as it was once the field is left, and iOS's hides it meanwhile.
for away in [false, true] {
    func stream(_ s: O.Situation) -> K.Situation { K.Situation(switchOn: true, folded: true, systemKeyboard: s.systemShows, away: away) }
    let none = O.Situation(takesPlace: true), field = O.Situation(takesPlace: true, field: .text), system = O.Situation(takesPlace: true, field: .text, systemAsked: true)
    check(stream(none).shows == !away && stream(field).shows == !away, "away \(away): as it was, with a field and after it")
    check(!stream(system).shows, "away \(away): iOS's keyboard in the field and Sill's under it")
    check(O.listOverBend(keys: stream(none), field: none) == !away, "away \(away): the Apps list over the picture while the keys are up")
    check(O.listOverBend(keys: stream(field), field: field) && O.listOverBend(keys: stream(system), field: system), "away \(away): and while its field has the cursor")
}
check(!O.listOverBend(keys: K.Situation(switchOn: false, folded: true), field: O.Situation(takesPlace: false, field: .text)), "with the switch off it hangs from the bar")

// MARK: Hands and a field

func usage(_ name: String) -> UInt16 {
    let named: [String: UInt16] = ["esc": 0x29, "tab": 0x2B, "return": 0x28, "delete": 0x2A, "space": 0x2C, "left": 0x50, "right": 0x4F, "down": 0x51, "up": 0x52]
    return named[name] ?? KeyLegends.us.first { $0.value.bare == name }!.key
}
func key(_ name: String) -> K.Key {
    let codes: [String: K.Code] = ["shift": .modifier(0xE1), "right shift": .modifier(0xE5), "ctrl": .modifier(0xE0), "opt": .modifier(0xE2), "cmd": .modifier(0xE3), "caps": .capsLock, "fn": .fn]
    let code = codes[name] ?? .key(usage(name))
    return K.keys.first { $0.code == code }!
}

/// A field as UIKit has one: its text, what is selected, and what it was told besides.
struct Field {
    var text = ""
    var caret = O.Caret(from: 0, at: 0)
    var told: [O.Edit] = []
    mutating func carry(_ edit: O.Edit) {
        func replace(_ range: Range<Int>, _ with: String) {
            let s = NSMutableString(string: text)
            s.replaceCharacters(in: NSRange(location: range.lowerBound, length: range.count), with: with)
            text = s as String
            let at = range.lowerBound + with.utf16.count
            caret = O.Caret(from: at, at: at)
        }
        let now = O.Caret(selected: caret.range, last: caret)
        switch edit {
        case .insert(let s): replace(now.range, s)
        case .delete(let way, let unit): replace(now.deletes(way, unit, in: text), "")
        case .move(let way, let unit, let select): caret = now.moved(way, unit, select: select, in: text)
        case .selectAll: caret = O.Caret(from: 0, at: text.utf16.count)
        default: told.append(edit)
        }
    }
}

struct Hands {
    var keys = LaptopKeys()
    var typing = O.Typing()
    var field = Field()
    var kind = O.Kind.text
    var legends = K.Legends()
    var t = 1_000.0
    init(_ kind: O.Kind = .text, _ text: String = "", mac: KeyLegends? = nil) {
        self.kind = kind
        legends.mac = mac
        field.text = text
        field.caret = O.Caret(from: text.utf16.count, at: text.utf16.count)
    }
    var rules: LaptopKeys.Rules { LaptopKeys.Rules(legends: legends) }
    mutating func take(_ out: LaptopKeys.Out) {
        for event in out.events { if let edit = typing.took(event, kind: kind, legends: legends, at: t) { field.carry(edit) } }
    }
    /// Keys one after another; "shift+a": shift held under another finger.
    mutating func press(_ all: String...) {
        for combination in all {
            let parts = combination == "+" ? ["+"] : combination.split(separator: "+").map(String.init)
            for (n, name) in parts.enumerated() { take(keys.down(n, on: key(name), at: t, rules)); t += 0.03 }
            for n in parts.indices.reversed() { take(keys.up(n, at: t, rules)); t += 0.03 }
        }
    }
    mutating func type(_ s: String) { for c in s { press(c == " " ? "space" : String(c)) } }
    /// One key held `seconds`, the timer coming when asked for.
    mutating func hold(_ name: String, _ seconds: Double) {
        take(keys.down(9, on: key(name), at: t, rules))
        let end = t + seconds
        while let next = typing.next, next <= end { t = next; if let edit = typing.due(at: t) { field.carry(edit) } }
        t = end
        take(keys.up(9, at: t, rules))
        check(typing.next == nil, "\(name) let go: nothing goes on")
    }
}

do {
    var h = Hands()
    h.type("saf")
    check(h.field.text == "saf", "three letters: \(h.field.text)")
    h.press("shift+a", "caps", "b", "1", "caps", "c", "shift", "d", "e", "shift+1", "space", "/")
    check(h.field.text == "safAB1cDe! /", "shift held, capitals, shift tapped: \(h.field.text)")
    h.press("delete", "delete")
    check(h.field.text == "safAB1cDe!", "delete: \(h.field.text)")
    h.press("return")
    check(h.field.told == [.submit] && h.field.text == "safAB1cDe!", "return is the field's own")
    h.press("esc", "tab", "ctrl+a", "opt+a", "cmd+q", "cmd+w", "cmd+return", "cmd+opt+a", "ctrl+delete")
    check(h.field.told == [.submit, .leave] && h.field.text == "safAB1cDe!", "esc leaves; a Mac's shortcuts do nothing: \(h.field.told) \(h.field.text)")
    check(h.field.caret.range == 10..<10, "and select nothing: \(h.field.caret.range)")
    h.press("cmd+a", "x")
    check(h.field.text == "x", "all selected, typed over: \(h.field.text)")
    h.press("cmd+c", "cmd+x", "cmd+v", "cmd+z", "cmd+shift+z")
    check(h.field.told.suffix(5) == [.copy, .cut, .paste, .undo, .redo], "⌘C ⌘X ⌘V ⌘Z ⇧⌘Z: \(h.field.told)")
}
// Every key that types, bare and with shift.
for (usage, pair) in KeyLegends.us {
    check(O.edit(usage, [], kind: .text, legends: K.Legends()) == .insert(pair.bare) && O.edit(usage, .shift, kind: .text, legends: K.Legends()) == .insert(pair.shifted), "\(pair.bare) and \(pair.shifted)")
}
// What no field takes: the function keys, page up and down, a Mac's own keys, its input source.
for usage in Array(UInt16(0x3A)...0x45) + [0x2B, 0x4B, 0x4E] { check(O.edit(usage, [], kind: .text, legends: K.Legends()) == nil, "0x\(String(usage, radix: 16)) types nothing") }
do {
    var typing = O.Typing()
    for event in [InputEvent.specialKey(name: "missionControl", modifiers: 0), .inputSource(language: nil), .key(hidUsage: 0x04, down: false, modifiers: 0),
                  .key(hidUsage: 0xE1, down: true, modifiers: KeyModifiers.shift.rawValue), .text("")] {
        check(typing.took(event, kind: .text, legends: K.Legends(), at: 1) == nil && typing.next == nil, "\(event) is nobody's")
    }
    check(typing.took(.text("word"), kind: .text, legends: K.Legends(), at: 1) == .insert("word"), "text goes in as it is")
}

// MARK: Other layouts

func legends(_ changed: [UInt16: (String, String)]) -> KeyLegends {
    KeyLegends(bare: KeyLegends.order.map { changed[$0]?.0 ?? KeyLegends.us[$0]!.bare }, shifted: KeyLegends.order.map { changed[$0]?.1 ?? KeyLegends.us[$0]!.shifted })
}
let french = legends([0x14: ("a", "A"), 0x04: ("q", "Q"), 0x1A: ("z", "Z"), 0x1D: ("w", "W"), 0x33: ("m", "M"), 0x10: (",", "?"), 0x1E: ("&", "1"), 0x1F: ("é", "2"), 0x27: ("à", "0")])
let russian = legends([0x04: ("ф", "Ф"), 0x06: ("с", "С"), 0x19: ("м", "М"), 0x1B: ("ч", "Ч"), 0x1D: ("я", "Я")])
do {
    var h = Hands(mac: french)
    h.press("q", "w", "shift+1", "1", "caps", "q")
    check(h.field.text == "az1&A", "the letters a French Mac's caps show: \(h.field.text)")
    h.press("cmd+q")
    check(h.field.caret.range == 0..<5, "⌘A where its A is")
    h.press("cmd+a", "cmd+w")
    check(h.field.told == [.undo], "⌘Z where its Z is, and ⌘Q nothing: \(h.field.told)")
    var r = Hands(mac: russian)
    r.press("a", "shift+a")
    check(r.field.text == "фФ", "Russian letters: \(r.field.text)")
    r.press("cmd+c", "cmd+x", "cmd+v", "cmd+z", "cmd+a")
    check(r.field.told == [.copy, .cut, .paste, .undo] && r.field.caret.range == 0..<2, "its shortcuts by the places of a US keyboard: \(r.field.told)")
}

// MARK: Digits and a password

for mac in [nil, french] {
    var h = Hands(.digits, mac: mac)
    h.type("1234567890")
    h.press("shift+5", "a", "space", "-", "shift+a")
    check(h.field.text == "12345678905", "a code's digits on any layout, nothing else: \(h.field.text)")
    h.press("delete", "return", "cmd+v")
    check(h.field.text == "1234567890" && h.field.told == [.submit, .paste], "delete, return and paste as ever")
}
for usage in 0x00...0xFF as ClosedRange<UInt16> { check((O.digit(usage) != nil) == (0x1E...0x27).contains(usage), "a digit on 0x\(String(usage, radix: 16))") }
do {
    var h = Hands(.secret, "correct horse")
    h.press("cmd+a", "cmd+c", "cmd+x", "cmd+v")
    check(h.field.told == [.paste], "nothing copied out of a password: \(h.field.told)")
    h.press("right", "opt+left")
    check(h.field.caret.at == 0, "a word's jump goes to its start, and says nothing of its words")
    h.press("right", "opt+right")
    check(h.field.caret.at == 13, "or its end")
    h.press("opt+delete", "A".lowercased(), "shift+b")
    check(h.field.text == "aB", "typed as anywhere: \(h.field.text)")
}

// MARK: What repeats

for name in ["delete", "left", "right", "up", "down", "a", "space", "return", "1"] {
    var h = Hands(.text, String(repeating: "x", count: 40))
    if name == "right" || name == "down" { h.press("up") }
    let from = (h.field.text.count, h.field.caret.at)
    h.hold(name, 0.44)
    let once = (h.field.text.count, h.field.caret.at)
    var long = Hands(.text, String(repeating: "x", count: 40))
    if name == "right" || name == "down" { long.press("up") }
    long.hold(name, 0.45 + 0.06 * 5 + 0.01)
    switch name {
    case "delete": check(once.0 == from.0 - 1 && long.field.text.count == 40 - 7, "delete held: \(once.0), \(long.field.text.count)")
    case "left": check(once.1 == 39 && long.field.caret.at == 40 - 7, "left held: \(long.field.caret.at)")
    case "right": check(once.1 == 1 && long.field.caret.at == 7, "right held: \(long.field.caret.at)")
    case "up", "down": check(long.field.caret.at == once.1, "up or down held")
    case "return": check(long.field.told == [.submit], "return held submits once: \(long.field.told)")
    default: check(long.field.text.count == 41 && once.0 == 41, "\(name) held types once: \(long.field.text.count)")
    }
}
do {
    // Another key ends the first one's.
    var h = Hands(.text, "abcdef")
    h.take(h.keys.down(1, on: key("delete"), at: h.t, h.rules))
    h.take(h.keys.down(2, on: key("z"), at: h.t + 0.1, h.rules))
    check(h.typing.next == nil && h.field.text == "abcdez", "a letter while delete is held: \(h.field.text)")
    var typing = O.Typing()
    _ = typing.took(.key(hidUsage: 0x2A, down: true, modifiers: 0), kind: .text, legends: K.Legends(), at: 10)
    check(typing.due(at: 10.4) == nil && typing.due(at: 10.45) == .delete(.back, .letter), "not before its time")
    _ = typing.took(.key(hidUsage: 0x04, down: false, modifiers: 0), kind: .text, legends: K.Legends(), at: 10.46)
    check(typing.next != nil, "another key's release ends nothing")
    typing.rest()
    check(typing.next == nil && typing.due(at: 99) == nil, "the field left")
}

// MARK: The cursor

do {
    var h = Hands(.text, "one two, three")
    h.press("opt+left"); check(h.field.caret.at == 9, "a word back: \(h.field.caret.at)")
    h.press("opt+left"); check(h.field.caret.at == 4, "over the comma: \(h.field.caret.at)")
    h.press("opt+right"); check(h.field.caret.at == 7, "a word on: \(h.field.caret.at)")
    h.press("opt+right"); check(h.field.caret.at == 14, "and the next: \(h.field.caret.at)")
    h.press("opt+delete"); check(h.field.text == "one two, ", "a word deleted: \(h.field.text)")
    h.press("cmd+left"); check(h.field.caret.at == 0, "⌘←")
    h.press("cmd+right"); check(h.field.caret.at == 9, "⌘→")
    h.press("up"); check(h.field.caret.at == 0, "↑ the start")
    h.press("down"); check(h.field.caret.at == 9, "↓ the end")
    h.press("left", "left", "cmd+delete"); check(h.field.text == ", " && h.field.caret.at == 0, "⌘delete to the start: \(h.field.text)")
    h.press("left", "delete"); check(h.field.text == ", " && h.field.caret.at == 0, "nothing before the start")
    var n = Hands(.text, "mac12 pro")
    n.press("opt+left", "opt+left"); check(n.field.caret.at == 0, "figures are of the word: \(n.field.caret.at)")
    n.press("opt+right"); check(n.field.caret.at == 5, "on over them too: \(n.field.caret.at)")
    n.press("up")
    n.press("right", "right", "right", "right", "shift+left", "shift+left", "cmd+right"); check(n.field.caret.range == 9..<9, "⌘→ from a selection: \(n.field.caret.range)")
    n.press("left", "left", "shift+left", "cmd+left"); check(n.field.caret.range == 0..<0, "⌘← from one: \(n.field.caret.range)")
}
do {
    // fn: home, end and forward delete.
    var h = Hands(.text, "abcd")
    h.press("fn+left"); check(h.field.caret.at == 0, "home")
    h.press("fn+delete"); check(h.field.text == "bcd", "forward delete: \(h.field.text)")
    h.press("fn+right", "fn+delete"); check(h.field.caret.at == 3 && h.field.text == "bcd", "end, and nothing after it")
    h.press("fn+up", "fn+down"); check(h.field.caret.at == 3, "a page is none here")
}
do {
    // A selection grows and shrinks from the end that moves.
    var h = Hands(.text, "abcdef")
    h.press("left", "left", "shift+left", "shift+left")
    check(h.field.caret.range == 2..<4, "two back: \(h.field.caret.range)")
    h.press("shift+right")
    check(h.field.caret.range == 3..<4, "one of them given back: \(h.field.caret.range)")
    h.press("shift+right", "shift+right")
    check(h.field.caret.range == 4..<5, "past where it began: \(h.field.caret.range)")
    h.press("shift+up"); check(h.field.caret.range == 0..<4, "to the start: \(h.field.caret.range)")
    h.press("right"); check(h.field.caret.range == 4..<4, "an arrow goes to its end: \(h.field.caret.range)")
    h.press("shift+cmd+right"); check(h.field.caret.range == 4..<6, "⇧⌘→")
    h.press("left"); check(h.field.caret.range == 4..<4, "or its start")
    h.press("shift+left", "delete"); check(h.field.text == "abcef" && h.field.caret.at == 3, "delete takes what is selected: \(h.field.text)")
    h.press("shift+opt+left", "opt+delete"); check(h.field.text == "ef", "all of it, and no word more: \(h.field.text)")
    // The person moved the cursor by hand meanwhile: from what the field says.
    let moved = O.Caret(selected: 1..<3, last: O.Caret(from: 5, at: 2))
    check(moved == O.Caret(from: 1, at: 3) && O.Caret(selected: 2..<5, last: O.Caret(from: 5, at: 2)) == O.Caret(from: 5, at: 2), "a selection made by hand")
}
do {
    // Whole characters.
    let s = "a👩‍👩‍👧é🇫🇷b", ends = s.reduce(into: [0]) { $0.append($0.last! + String($1).utf16.count) }
    for (i, at) in ends.enumerated() {
        check(O.place(.back, .letter, from: at, in: s) == ends[max(0, i - 1)] && O.place(.on, .letter, from: at, in: s) == ends[min(ends.count - 1, i + 1)], "a character at \(at)")
    }
    for at in 0...s.utf16.count {
        for way in [O.Way.back, .on] { for unit in [O.Unit.letter, .word, .all] { check(ends.contains(O.place(way, unit, from: at, in: s)), "\(way) \(unit) from \(at) stops inside a character") } }
        check(O.place(.back, .letter, from: at, in: s) <= at && O.place(.on, .letter, from: at, in: s) >= at, "the way it goes, from \(at)")
    }
    check(ends[1] == 1 && O.place(.back, .letter, from: 3, in: s) == 1 && O.place(.on, .letter, from: 3, in: s) == ends[2], "from inside a character to its near side")
    var h = Hands(.text, s)
    h.press("left", "delete"); check(h.field.text == "a👩‍👩‍👧éb", "a flag is one delete: \(h.field.text)")
    h.press("delete", "delete"); check(h.field.text == "ab", "and a family: \(h.field.text)")
    check(O.place(.back, .letter, from: 99, in: "ab") == 0 && O.place(.on, .word, from: -3, in: "ab") == 2 && O.place(.on, .letter, from: 0, in: "") == 0, "a place that is none")
}

// MARK: Whose a key is

do {
    func down(_ u: UInt16) -> InputEvent { .key(hidUsage: u, down: true, modifiers: 0) }
    func up(_ u: UInt16) -> InputEvent { .key(hidUsage: u, down: false, modifiers: 0) }
    var route = O.Route()
    check(route.to(down(4), typing: false) == .mac && route.to(up(4), typing: false) == .mac && route.down.isEmpty, "over the stream: the Mac's")
    check(route.to(.text("word"), typing: false) == .mac && route.to(.specialKey(name: "mute", modifiers: 0), typing: false) == .mac, "words and its own keys too")
    // A key held as the field gets the cursor comes up on the Mac; what is pressed then is the field's, down and up.
    _ = route.to(down(5), typing: false)
    check(route.to(down(6), typing: true) == .field && route.to(up(6), typing: true) == .field, "with a field: the field's")
    check(route.to(up(5), typing: true) == .mac && route.down.isEmpty, "the Mac's key comes up there")
    check(route.to(up(5), typing: true) == .field, "once")
    check(route.to(.text("word"), typing: true) == .field && route.to(.specialKey(name: "mute", modifiers: 0), typing: true) == .field, "nothing else to the Mac")
    // Pressed in the field, let go after it: nothing of it reaches the Mac.
    _ = route.to(down(7), typing: true)
    check(route.to(up(7), typing: false) == .nobody, "a key of the field's let go over the stream")
}
do {
    // Any fingers, a field coming and going: the Mac is never told of a key pressed in a field, and every key it has down comes up.
    var s: UInt64 = 7
    func next(_ n: Int) -> Int { s = s &* 6364136223846793005 &+ 1442695040888963407; return Int((s >> 33) % UInt64(n)) }
    for _ in 0..<400 {
        var route = O.Route(), typing = false, held: [UInt16: Bool] = [:], mac: Set<UInt16> = []
        for _ in 0..<60 {
            let u = UInt16(4 + next(6))
            if next(5) == 0 { typing.toggle() }
            if let inField = held[u] {
                held[u] = nil
                let to = route.to(.key(hidUsage: u, down: false, modifiers: 0), typing: typing)
                check((to == .mac) == !inField, "\(u) let go: \(to), pressed in a field: \(inField)")
                if to == .mac { mac.remove(u) }
            } else {
                held[u] = typing
                let to = route.to(.key(hidUsage: u, down: true, modifiers: 0), typing: typing)
                check(to == (typing ? .field : .mac), "\(u) pressed: \(to)")
                if to == .mac { mac.insert(u) }
            }
            check(route.down == mac && mac == Set(held.filter { !$0.value }.keys), "what the Mac has down")
        }
    }
}

// MARK: Where they stand

do {
    // The Duo half folded: the fold from 455.5 to 495.5, as iOS gives it, the picture's pane 8 points over it.
    let screen = CGRect(x: 0, y: 0, width: 669, height: 951), fold = CGRect(x: 0, y: 455.5, width: 669, height: 40)
    let plain = O.Place(screen: screen, fold: fold, sides: 14, below: 32, strip: false, keysOnly: false)
    check(plain.keys == CGRect(x: 14, y: 503, width: 641, height: K.height), "under the fold, as over the stream: \(plain.keys)")
    check(plain.ground == CGRect(x: 0, y: 496, width: 669, height: 455), "and all under them: \(plain.ground)")
    let strip = O.Place(screen: screen, fold: fold, sides: 14, below: 32, strip: true, keysOnly: true)
    let crease = CreaseStrip.Place(line: fold.midY, width: 669, sides: 14, pictureFoot: 447)
    check(strip.keys.minY == crease.keysTop && strip.keys.size == plain.keys.size, "under the strip of controls: \(strip.keys)")
    check(strip.ground.minY == crease.touch.maxY && strip.ground.minY >= crease.strip.maxY, "which stays whole and keeps its fingers: \(strip.ground)")
    check(strip.ground.maxY == strip.keys.maxY + 5, "the keys alone with the Apps list, the trackpad in view")
    check(O.Place(screen: screen, fold: fold, sides: 14, below: 32, strip: true, trial: .init("down4"), keysOnly: true).keys.minY == strip.keys.minY + 4, "moved as the strip is for a try")
    let moved = O.Place(screen: screen.offsetBy(dx: 30, dy: 20), fold: fold, sides: 14, below: 32, strip: false, keysOnly: false)
    check(moved.keys == plain.keys.offsetBy(dx: 30, dy: 20) && moved.ground == plain.ground.offsetBy(dx: 30, dy: 20), "wherever the screen is in its window")
    for place in [plain, strip, moved] { check(place.ground.contains(place.keys) && place.keyHeight == K.keyHeight, "the keys on their ground, the Duo's size") }
    // On iPads held upright, where a crease would be (LaptopScreen.place): the same place, the keys as large as over the stream.
    for (width, height, line, tall) in [(CGFloat(744), CGFloat(1089), CGFloat(545), CGFloat(45)), (834, 1166, 583, 51), (1032, 1332, 666, 56)] {
        let ipad = CGRect(x: 0, y: 24, width: width, height: height), room = CGRect(x: 0, y: line, width: width, height: 40)
        let bare = O.Place(screen: ipad, fold: room, sides: 14, below: 32, strip: false, keysOnly: false)
        let under = O.Place(screen: ipad, fold: room, sides: 14, below: 32, strip: true, keysOnly: true)
        check(bare.keyHeight == K.keyHeight(width: width - 28, room: height - line - 47 - 32), "\(width): as over the stream: \(bare.keyHeight)")
        check(bare.keyHeight == tall && under.keyHeight == tall, "\(width): \(tall) tall: \(bare.keyHeight), \(under.keyHeight)")
        check(bare.keys == CGRect(x: 14, y: 24 + line + 47, width: width - 28, height: K.height(keys: tall)), "\(width): \(bare.keys)")
        check(bare.ground == CGRect(x: 0, y: 24 + line + 40, width: width, height: height - line - 40), "\(width): all under them: \(bare.ground)")
        check(under.keys.minY == 24 + CreaseStrip.Place(line: room.midY, width: width, sides: 14, pictureFoot: line - 8).keysTop, "\(width): under the strip")
        check(under.ground.maxY == under.keys.maxY + 5, "\(width): the trackpad in view with the Apps list")
    }
}
// What makes way: only as far as it takes, never past the top.
check(O.lift(top: 300, foot: 480, keys: 496, least: 60) == 0, "clear already")
check(O.lift(top: 380, foot: 570, keys: 496, least: 60) == 86, "an alert's foot over the keys: \(O.lift(top: 380, foot: 570, keys: 496, least: 60))")
check(O.lift(top: 100, foot: 700, keys: 496, least: 60) == 40, "never off the top")
check(O.lift(top: 40, foot: 700, keys: 496, least: 60) == 0, "nor down")

// MARK: The wiring, as text

let folder = ProcessInfo.processInfo.environment["SILL_CHECK_SOURCES"] ?? "iOSClient"
func source(_ name: String) -> String { (try? String(contentsOfFile: folder + "/" + name, encoding: .utf8)) ?? "" }
let glue = source("OwnFieldKeyboard.swift"), stream = source("StreamScreen.swift"), upright = source("PortraitStreamScreen.swift")
check(glue.contains("let none = !now.bringsSystem") && glue.contains("field.inputView = nothing"), "the rule says whether iOS's keyboard comes")
check(glue.contains("override var canBecomeKey: Bool { false }"), "the keys' window never takes the cursor from the field")
check(glue.contains("now.field = now.takesPlace ? field.map(Self.kind) : nil"), "nothing changes where Laptop Keyboard is not the keyboard")
check(glue.contains("hidesTouches: board.situation.field == .secret"), "a password's keys light up for nobody")
check(source("LaptopKeyboardView.swift").contains("pressed = hidesTouches ? [] : keys.pressed"), "and the caps go by it")
check(!glue.contains("sendInput") && !glue.contains("sendFromKeyRow") && !glue.contains("StreamClient"), "the glue has no way to the Mac but the one it is lent")
check(upright.contains("send: { event in OwnFieldBoard.shared.fromStream(event) { client.sendFromKeyRow($0) } },"), "the stream's own keys ask whose they are")
check(upright.contains("systemKeyboard: keyboardShown || ownFields.situation.systemShows,"), "Sill's keyboard makes way for iOS's in a field")
check(upright.contains("let overBend = OwnField.listOverBend(keys: laptopKeyboard, field: ownFields.situation)"), "the Apps list's place")
check(stream.contains(".modifier(OwnFieldPlace(screen: ownFieldScreen(geo, fold: layout == .portrait ? LaptopScreen.place(geo.size, fold: posed.info(in: geo.size)) : nil)))"), "the stream screen says where the keys go")
check(stream.contains("keysOnly: keyboardTakers.subtracting([.drawer]).isEmpty)"), "the trackpad in view with the Apps list alone")
check(source("ContentView.swift").contains(".modifier(ConnectFields())"), "and the connect screen")
check(glue.contains("let fold = LaptopScreen.place(geo.size, fold: posture.info(in: geo.size))"), "which an iPad has too")
check(glue.contains("keyHeight: place.keyHeight,"), "the keys drawn as large as their place")
let trials = source("TrialsPage.swift")
check(trials.contains(".modifier(ClearOfKeyboard(top: ownFields.top))"), "a test build's Trials end above the keys")
let panel = source("HostSettingsPanel.swift")
check(panel.contains("private var keysTop: CGFloat? { ownFields.top ?? keyboardTop }") && panel.components(separatedBy: ": ownFields.top))").count == 4, "Settings' rows end above the keys")
// Every text field of Sill's own is met before it gets the cursor; the three in alerts cannot be, and are met as they get it.
let files = ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []).filter { $0.hasSuffix(".swift") }.sorted()
var fields = 0, bare: [String] = []
for file in files {
    let lines = source(file).components(separatedBy: "\n")
    for (n, line) in lines.enumerated() where line.contains("TextField(") || line.contains("SecureField(") || line.contains("TextEditor(") {
        if line.trimmingCharacters(in: .whitespaces).hasPrefix("//") { continue }
        fields += 1
        if !(line.contains(".typedOnLaptopKeyboard()") || (n + 1 < lines.count && lines[n + 1].contains(".typedOnLaptopKeyboard()"))) { bare.append(file) }
    }
}
check(fields == 14, "\(fields) text fields in the app, 14 known")
check(bare == ["ContentView.swift", "ContentView.swift", "UnlockChip.swift"], "without .typedOnLaptopKeyboard(): \(bare)")

print("own-field-keys: \(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
