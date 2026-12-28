// A key row of one's own (iOSClient/KeyRowLayout.swift, KeyRowKeys.swift, KeyRowStore.swift; Noah, 2026-12-27), compiled as one
// module with the files its keys are made of (module.txt). What it checks:
//   R1 the mockup's own answers (mockup.json, written from the logic.js and data.js he tried): every device and pose with every preset,
//      the row's gap and every line's to a thousandth of a point; every preset carried to every screen; 3,307 edits, step by step;
//   R2 the table he was shown: how many fit, how many can be pinned, how many are left, on every device; 45, 69.5 and 94;
//   R3 random layouts, on every width from 292 to 1,400, with keys this Mac cannot do: every key fits, none is lost or drawn twice,
//      no two closer than 4 points, none stretched, Pinned under half the row, the arrows together;
//   R4 the keys: every key of the mockup with its name, its group and its sentence; what each sends, against the table of
//      KEYS.md, to an older Mac only as events the first public Sill for Mac decodes, every key it presses let go; what Sill for
//      Mac does itself never offered nor drawn while the Mac does not say it does it, its place kept, and offered as soon as it does;
//   R5 Sill's Own is the row as it was: the same keys in the same order as PhoneKeyRow's, with every switch either way;
//   R6 what is saved: nothing until something changes, each screen its own, Undo, Reset, one switch, what a later Sill saved;
//   R7 Switch App's hold; a combination's key and words; moves by one place past a key that is not here;
//   R8 where a key let go in the editor goes; R9 the editor's words; R10 its hint;
//   R11 the keys the Mac does itself: which of its keys each is, what its answer has to say, Shortcut and Open set up.
import Foundation

// A mutant that never ends or never stops taking memory is stopped here: 120 s, 2 GB.
let watchdog = Thread {
    let began = Date()
    while true {
        Thread.sleep(forTimeInterval: 0.2)
        var use = rusage()
        getrusage(RUSAGE_SELF, &use)
        if Date().timeIntervalSince(began) > 120 || use.ru_maxrss > 2_000_000_000 { print("FAIL stopped: too long, or too much memory"); exit(9) }
    }
}
watchdog.start()

var fails = 0, passes = 0
func check(_ what: String, _ ok: Bool) { if ok { passes += 1 } else { fails += 1; if fails < 40 { print("FAIL \(what)") } } }
func eq<T: Equatable>(_ a: T, _ b: T, _ what: String) { check(a == b ? what : "\(what): \(a) (want \(b))", a == b) }

typealias L = KeyRowLayout
typealias Entry = KeyRowLayout.Entry

// MARK: R1 the mockup's answers

struct Mockup: Decodable {
    struct Device: Decodable { let id: String; let screen: Double; let like: String; let keyboard: Bool; let lines: Int }
    let devices: [Device], keys: [[String]], why: [[String]], presets: [[String]], carries: [[String]], edits: [[String]]
}
let mockup = try! JSONDecoder().decode(Mockup.self, from: Data(contentsOf: URL(fileURLWithPath: "Tests/checks/key-row-layout/mockup.json")))
let devices = Dictionary(uniqueKeysWithValues: mockup.devices.map { ($0.id, $0) })

func sign(_ e: Entry, _ w: L.Width? = nil) -> String { e.isBreak ? "|" : "\(e.key)*\(Int((w ?? e.width).rawValue * 2))" }
func sign(_ l: L, hidden: (Entry) -> Bool = { _ in false }) -> String {
    [l.list, l.pins].map { $0.filter { !hidden($0) }.map { sign($0) }.joined(separator: " ") }.joined(separator: " / ")
}
func thousandths(_ x: Double) -> Int { Int((x * 1000).rounded()) }
func sign(_ f: L.Fit) -> String {
    let pages = f.pages.indices.map { p in
        f.pages[p].lines.indices.map { i in f.pages[p].lines[i].map { sign($0.entry, $0.width) }.joined(separator: " ") + "@\(thousandths(f.spread(page: p, line: i)))" }.joined(separator: " + ")
    }.joined(separator: " ; ")
    return ["\(f.across)", "\(f.limit)", "\(thousandths(f.gap))", f.emptyEnd ? "1" : "0", f.kept.map { sign($0.entry, $0.width) }.joined(separator: " "),
            "\(f.out.count)", pages].joined(separator: " # ")
}
func parse(_ s: String) -> L {
    let parts = s.components(separatedBy: " / ")
    func entries(_ s: String) -> [Entry] {
        s.split(separator: " ").map { word in
            if word == "|" { return Entry(id: 0, key: Entry.pageBreak) }
            let star = word.lastIndex(of: "*")!
            return Entry(id: 0, key: String(word[..<star]), width: L.Width(rawValue: Double(word[word.index(after: star)...])! / 2)!)
        }
    }
    return L(list: entries(parts[0]), pins: entries(parts[1])).numbered()
}
func fnv(_ s: String) -> String { String(s.utf8.reduce(0xcbf2_9ce4_8422_2325 as UInt64) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 }, radix: 16) }

let macNames = Set(KeyRowKeys.all.compactMap { key -> String? in if case .mac(let name) = key.need { return name } else { return nil } })
func everything(_ halves: Bool) -> KeyRowKey.Here { .init(toggles: Set(PhoneKeyRow.Toggle.allCases), halves: halves, macDoes: macNames) }
func fit(_ l: L, _ d: Mockup.Device, hidden: (Entry) -> Bool = { _ in false }) -> L.Fit { l.fit(width: L.rowWidth(screen: d.screen), lines: d.lines, hidden: hidden) }
func across(_ d: Mockup.Device) -> Int { L.across(L.rowWidth(screen: devices[d.like]!.screen)) }

for one in mockup.presets {
    let d = devices[one[0]]!, what = "R1 \(one[1]) on \(d.id)"
    // The mockup had neither Mic nor Camera in Sill's Own: a Mac that takes neither.
    let here = one[1] == "own" ? KeyRowKey.Here(toggles: [.sound], halves: d.keyboard, macDoes: macNames) : everything(d.keyboard)
    let made = KeyRowPreset.named(one[1]).layout(across: across(d), here: here)
    eq(sign(made, hidden: here.hides), one[2], what)
    eq(sign(fit(made, d, hidden: here.hides)), one[3], what + ", laid out")
}
eq(mockup.presets.count, 220, "R1 twenty devices, eleven presets")
for one in mockup.carries {
    let d = devices[one[0]]!, from = devices["p402"]!, here = everything(false)
    let made = one[1] == "own" ? parse(mockup.presets.first { $0[0] == "p402" && $0[1] == "own" }![2]) : KeyRowPreset.named(one[1]).layout(across: across(from), here: here)
    eq(sign(made.carried(across: across(d), keyboard: d.keyboard)), one[2], "R1 \(one[1]) carried to \(d.id)")
}
var steps = 0, refused = 0
for one in mockup.edits {
    let d = devices[one[0]]!, limit = L.pinLimit(across: across(d))
    var l = parse(mockup.presets.first { $0[0] == d.id && $0[1] == one[1] }![2])
    for op in one[2].split(separator: "\n") {
        let w = op.split(separator: " ").map(String.init), want = w.last!
        func source(_ s: String) -> L.Source { s == "pins" ? .pins : .list }
        let new: L?
        switch w[0] {
        case "take": new = l.removing(source(w[1]), Int(w[2])!)
        case "put": new = l.adding(Entry(id: 0, key: w[1]), to: source(w[2]), at: Int(w[3])!, limit: limit)
        case "size": new = l.resizing(source(w[1]), Int(w[2])!, to: L.Width(rawValue: Double(w[3])! / 2)!, limit: limit)
        default: new = l.moving(source(w[1]), Int(w[2])!, to: source(w[3]), at: Int(w[4])!, limit: limit)
        }
        steps += 1
        if new == nil { refused += 1 }
        eq(new.map { fnv(sign($0) + " = " + sign(fit($0, d))) } ?? "no", want, "R1 \(d.id), \(one[1]), \(op)")
        l = new ?? l
        eq(Set(l.all.map(\.id)).count, l.all.count, "R1 every key its own number")
    }
}
eq([steps, refused], [3307, 45], "R1 the edits, and the ones Pinned had no room for")

// MARK: R2 the table

let table: [String: [Int]] = [
    "z320": [6, 2, 4], "p375": [7, 3, 4], "p390": [7, 3, 4], "p393": [7, 3, 4], "p402": [7, 3, 4], "p420": [8, 3, 5], "p430": [8, 3, 5], "p440": [8, 3, 5],
    "front": [9, 4, 5], "inner": [13, 6, 7], "laptop": [13, 6, 7], "small": [7, 3, 11], "half": [10, 4, 16], "mini": [14, 6, 8], "ipad11": [16, 7, 9],
    "ipad13": [20, 9, 11], "fside": [11, 5, 6], "iside": [18, 8, 10], "mside": [22, 10, 12], "13side": [27, 13, 14]]
for d in mockup.devices {
    let n = L.across(L.rowWidth(screen: d.screen)), limit = L.pinLimit(across: n)
    eq([n, limit, n * d.lines - limit], table[d.id]!, "R2 \(d.id)")
    check("R2 \(d.id): under half", Double(limit) < Double(n) / 2)
}
eq([L.points(.regular), L.points(.wide), L.points(.extraWide)], [45, 69.5, 94], "R2 the three widths")
eq([L.rowWidth(screen: L.duoScreen(.phone)), L.rowWidth(screen: L.duoScreen(.halves))], [438, 641], "R2 the Duo's two rows")

// MARK: R3 random layouts

struct Rng { var s: UInt64 = 20_261_227
    mutating func next(_ n: Int) -> Int { s = s &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407; return Int((s >> 33) % UInt64(max(1, n))) } }
var rng = Rng()
let ids = KeyRowKeys.all.map(\.id)
for _ in 0..<20_000 {
    let width = Double(292 + rng.next(1108)) + Double(rng.next(2)) / 2, lines = 1 + rng.next(2)
    let here = KeyRowKey.Here(toggles: Set(PhoneKeyRow.Toggle.allCases.filter { _ in rng.next(2) == 0 }), halves: rng.next(2) == 0, macDoes: rng.next(3) == 0 ? macNames : [])
    var l = L()
    func some(_ breaks: Bool) -> Entry {
        breaks && rng.next(9) == 0 ? Entry(id: 0, key: Entry.pageBreak) : Entry(id: 0, key: rng.next(60) == 0 ? "later" : ids[rng.next(ids.count)], width: L.Width.allCases[rng.next(3)])
    }
    l.list = (0..<rng.next(30)).map { _ in some(true) }
    l.pins = (0..<rng.next(8)).map { _ in some(false) }
    l = l.numbered()
    let f = l.fit(width: width, lines: lines, hidden: here.hides), drawn = f.pages.flatMap { $0.lines.flatMap { $0 } } + f.kept
    eq(Set(drawn.map(\.entry.id)), Set(l.all.filter { !$0.isBreak && !here.hides($0) }.map(\.id)), "R3 every key that is here, and no other")
    eq(drawn.count, Set(drawn.map(\.entry.id)).count, "R3 none twice")
    check("R3 Pinned under half", f.pinned < Double(f.across) / 2 && f.pinned <= Double(f.limit))
    check("R3 the gap", f.gap >= L.least - 0.02)
    eq(f.out.map(\.index), Array(f.out.map(\.index).sorted()), "R3 those next to the line give way first")
    if let out = f.out.last, let kept = f.kept.first { check("R3 and only those", out.index < kept.index) }
    for (p, page) in f.pages.enumerated() {
        for (i, line) in page.lines.enumerated() {
            let q = f.spread(page: p, line: i), keys = line.reduce(0) { $0 + $1.entry.count }, points = line.reduce(0.0) { $0 + $1.points }
            check("R3 no two closer than 4 points, nor further than 24 but for a row's own gap", q >= L.least - 0.02 && (q <= L.most + 0.01 || q == f.gap))
            check("R3 every line fits beside what is pinned", points + Double(max(0, keys - 1)) * q <= f.room(line: i) + 0.05)
            for item in line { check("R3 a key as wide as it was set, but the arrows", item.width == item.entry.width || item.entry.key == Entry.arrows) }
        }
        check("R3 no page is empty but a row's only one", f.pages.count == 1 || page.lines.contains { !$0.isEmpty })
    }
    let order = f.pages.flatMap { $0.lines.flatMap { $0 } }.filter { $0.source == .list }.map(\.index)
    eq(order, order.sorted(), "R3 in the person's order")
}
eq(L().fit(width: 0).pages.count, 1, "R3 no width: one page")
eq(L(list: [Entry(id: 1, key: "esc", width: .extraWide)]).fit(width: 40).pages.count, 1, "R3 narrower than a key: it is there all the same")

// MARK: R4 the keys

// The words on a key a person sets up say what it is, not the mockup's examples; the four keys that need fn wait for the Mac.
eq(mockup.keys.map { $0[0] }.sorted(), KeyRowKeys.all.map(\.id).sorted(), "R4 every key of the mockup, and no other")
for one in mockup.keys {
    guard let key = KeyRowKeys.byID[one[0]] else { continue }
    eq([key.group.rawValue, key.name, key.does], [one[1], one[2], one[3]], "R4 \(key.id)")
}
// Sill's Own said "What you have today." in the mockup: of a row somebody has changed that is not so.
eq(mockup.why.dropFirst().map { $0 }, KeyRowPreset.all.dropFirst().map { [$0.id, $0.name, $0.why] }, "R4 the presets' words")
eq([KeyRowPreset.all[0].name, KeyRowPreset.all[0].why], [mockup.why[0][1], "The row Sill comes with."], "R4 and Sill's Own")
let shift = KeyModifiers.shift, ctrl = KeyModifiers.control, opt = KeyModifiers.option, cmd = KeyModifiers.command
let combos: [String: (UInt16, KeyModifiers)] = [
    "win": (0x35, cmd), "expo": (0x51, ctrl), "desk": (0x44, []), "hide": (0x0B, [opt, cmd]), "full": (0x09, [ctrl, cmd]), "close": (0x1A, cmd),
    "undo": (0x1D, cmd), "redo": (0x1D, [shift, cmd]), "copy": (0x06, cmd), "paste": (0x19, cmd), "plain": (0x19, [opt, shift, cmd]),
    "zin": (0x2E, [shift, cmd]), "zout": (0x2D, cmd), "emoji": (0x2C, [ctrl, cmd]), "look": (0x07, [ctrl, cmd]),
    "shot": (0x21, [shift, cmd]), "recs": (0x22, [shift, cmd]), "lock": (0x14, [ctrl, cmd]),
    "back": (0x2F, cmd), "fwd": (0x30, cmd), "rel": (0x15, cmd), "addr": (0x0F, cmd), "newt": (0x17, cmd), "reop": (0x17, [shift, cmd]),
    "tabl": (0x2B, [ctrl, shift]), "tabr": (0x2B, ctrl), "find": (0x09, cmd)]
let held: [String: UInt16] = ["fdel": 0x4C, "home": 0x4A, "end": 0x4D, "pgup": 0x4B, "pgdn": 0x4E, "prev": 0x50, "next": 0x4F, "space": 0x2C, "ret": 0x28, "del": 0x2A]
let waits: [String: String] = ["scut": "shortcut", "open": "open", "left": "leftHalf", "right": "rightHalf", "fill": "fill", "disp": "nextDisplay", "stage": "stageManager",
    "outp": "soundOutput", "mmic": "muteMic", "awake": "stayAwake", "sleep": "sleep", "dark": "darkMode", "note": "quickNote",
    "noti": "notificationCenter", "cc": "controlCenter", "pick": "pickColor", "eject": "ejectDisks",
    "force": "forceQuit", "siri": "askSiri", "game": "gameOverlay"]
/// What is down on the Mac after `events`: nothing, for every press.
func left(_ events: [InputEvent]) -> Set<UInt16> {
    events.reduce(into: []) { if case .key(let usage, let down, _) = $1 { if down { $0.insert(usage) } else { $0.remove(usage) } } }
}
/// As StreamClient sends them to a Mac from before combinations by their character.
func older(_ events: [InputEvent]) -> [InputEvent] {
    events.flatMap { event -> [InputEvent] in
        if case .combination(let character, let modifiers) = event { return KeyChord.usPress(character, with: KeyModifiers(rawValue: modifiers)) } else { return [event] }
    }
}
for key in KeyRowKeys.all {
    if let (usage, modifiers) = combos[key.id] {
        eq(key.act, .chord(usage, modifiers), "R4 what \(key.id) presses")
        let events = KeyRowKeys.press(key, latched: [])!
        eq(events, KeyChord.combination(usage, with: modifiers), "R4 \(key.id), by its character where it has one")
        eq(older(events), KeyChord.press(usage, with: modifiers), "R4 \(key.id), to an older Mac as Sill has always sent a shortcut")
        eq(left(older(events)), [], "R4 \(key.id) leaves nothing down")
        eq(older(KeyRowKeys.press(key, latched: opt)!), KeyChord.press(usage, with: modifiers.union(opt)), "R4 \(key.id) with opt latched")
    } else if let usage = held[key.id] { eq(key.act, .key(usage), "R4 \(key.id) is held as esc is") }
    else if let name = waits[key.id] { eq([key.act == .mac, key.need == .mac(name)], [true, true], "R4 \(key.id) waits for Sill for Mac") }
    else if key.group == .symbols {
        eq(key.act, .text(String(key.id.dropFirst()).lowercased()), "R4 \(key.id) types itself")
        eq(KeyRowKeys.press(key, latched: [])!, [.text(String(key.id.dropFirst()).lowercased())], "R4 \(key.id) as text, right on every layout")
    }
}
eq(KeyRowKeys.all.filter { $0.act == .mac }.map(\.id).sorted(), waits.keys.sorted(), "R4 no other key waits")
func press(_ id: String, _ latched: KeyModifiers = [], locked: KeyModifiers = [], own: L.Own? = nil) -> [InputEvent]? {
    KeyRowKeys.press(KeyRowKeys.byID[id]!, own: own, latched: latched, locked: locked, today: "December 27, 2026")
}
eq(press("cJ", shift), [.text("J")], "R4 J with shift")
eq(press("cJ", cmd), [.combination(character: "j", modifiers: cmd.rawValue)], "R4 J with cmd is its shortcut")
eq(older(press("c{", cmd)!), KeyChord.press(0x2F, with: [cmd, shift]), "R4 { with cmd")
eq(press("black"), [.text("b")], "R4 Black Screen is b")
eq(press("date"), [.text("December 27, 2026")], "R4 the date")
eq(press("snip"), [], "R4 a snippet not set up types nothing")
eq(press("snip", own: .init(name: "Thanks", text: "Thank you so much!")), [.text("Thank you so much!")], "R4 a snippet")
eq(press("combo"), [], "R4 a combination not set up presses nothing")
eq(press("combo", own: .init(name: "", modifiers: ctrl.union(cmd).rawValue, usage: 0x0E)), [.combination(character: "k", modifiers: ctrl.union(cmd).rawValue)], "R4 a combination")
eq(press("combo", own: .init(name: "", modifiers: opt.rawValue, usage: 0x3E)), KeyChord.press(0x3E, with: opt), "R4 one of a key with no character")
let combo = KeyRowKeys.byID["combo"]!, snippet = KeyRowKeys.byID["snip"]!
eq([combo.waitsForSetUp(nil), combo.waitsForSetUp(.init(name: "", usage: 4)), snippet.waitsForSetUp(.init(name: "a", text: "")), snippet.waitsForSetUp(.init(name: "", text: "a")), KeyRowKeys.byID["undo"]!.waitsForSetUp(nil)],
   [true, false, true, false, false], "R4 a key not set up yet waits")
eq([combo.nameLeftEmpty(modifiers: [cmd, shift], usage: 0x0E, text: ""), snippet.nameLeftEmpty(modifiers: [], usage: nil, text: "Congratulations to all"), snippet.nameLeftEmpty(modifiers: [], usage: nil, text: " ")],
   ["⇧⌘K", "Congratul", ""], "R4 a name left empty")
eq(KeyRowKeys.byID["hist"]!.act, .chords(0x2C, cmd, then: 0x21, cmd), "R4 Clipboard History, in two steps")
eq([KeyRowKeys.byID["hidden"]!.act, KeyRowKeys.byID["drop"]!.act], [.finder(0x37, [shift, cmd]), .finder(0x15, [shift, cmd])], "R4 Finder's two")
eq([KeyRowKeys.byID["snap"]!.act == .savePicture, KeyRowKeys.byID["snap"]!.need == .nothing], [true, true], "R4 Save to Photos is this device's alone")
eq([KeyRowKeys.byID["ocr"]!.act == .copyText, KeyRowKeys.byID["ocr"]!.need == .nothing], [true, true], "R4 Copy Text too")
eq(KeyRowKeys.finder, "com.apple.finder", "R4 Finder")
for i in 1...12 { eq(KeyRowKeys.byID["f\(i)"]!.act, .today(.function(i - 1)), "R4 F\(i) is the cap it has been") }
eq(["esc", "tab", "ctrl", "opt", "cmd", "shift"].map { KeyRowKeys.byID[$0]!.act }, (0..<6).map { .today(.named($0)) }, "R4 the six are the caps they have been")
eq(["mic", "snd", "cam", "flip"].map { KeyRowKeys.byID[$0]!.need }, [.toggle(.microphone), .toggle(.sound), .toggle(.camera), .toggle(.flip)], "R4 the toggles need the Mac to take them")
check("R4 a word or a mark on every key", KeyRowKeys.all.allSatisfy { if case .text(let t, _) = $0.face { return !t.isEmpty } else { return true } })
eq(KeyRowKeys.all.filter(\.own).map(\.id), ["scut", "combo", "open", "snip"], "R4 the four a person sets up")
eq(KeyRowKeys.byID["combo"]!.word(.init(name: "Bold")), "Bold", "R4 a name of one's own on the key")
eq(KeyRowKeys.byID["combo"]!.word(.init(name: "")), "Combo", "R4 and none")
// A Mac that does not say what it does for a key: none of those is offered or drawn, in no preset, on no screen.
for halves in [false, true] {
    let old = KeyRowKey.Here(toggles: [.sound], halves: halves)
    let offered = KeyRowKeys.offered(L(), here: old).map(\.id)
    check("R4 nothing that waits is offered", Set(offered).isDisjoint(with: waits.keys) && !offered.contains("kb") && !offered.contains("mic") && offered.contains("snd"))
    eq(offered.count, KeyRowKeys.all.count - waits.count - 1 - 3, "R4 and everything else is")
    for preset in KeyRowPreset.all {
        for d in mockup.devices where d.like == d.id && d.keyboard == halves {
            let made = preset.layout(across: across(d), here: old)
            let drawn = made.all.filter { !old.hides($0) }.map(\.key)
            check("R4 \(preset.id) on \(d.id) without them", Set(drawn).isDisjoint(with: waits.keys))
            // Their places are kept: the Mac unlocked, or updated, has them all, each once.
            let able = KeyRowKey.Here(toggles: [.sound], halves: halves, macDoes: Set(waits.values))
            let want = Set(preset.pins + preset.list).filter { able.has(KeyRowKeys.byID[$0]!.need) && (halves || $0 != "spot") }
            eq(Set(made.all.filter { !able.hides($0) }.map(\.key)).subtracting(["kb"]).subtracting(preset.id == "own" ? ["A"] : []), want.subtracting(preset.id == "own" ? ["A"] : []), "R4 \(preset.id) on \(d.id), whole once the Mac does them")
            eq(made.all.contains { $0.key == "kb" }, halves, "R4 Keyboard where the row has it")
            let f = fit(made, d, hidden: old.hides)
            check("R4 and its first page is full but for less than a key", f.pages.count == 1 || f.pages[0].lines[0].reduce(0) { $0 + $1.size } > f.caps[0] - 4)
        }
    }
    var new = old
    new.macDoes = ["soundOutput"]
    check("R4 a Mac that says it does one", KeyRowKeys.offered(L(), here: new).map(\.id).contains("outp") && !KeyRowKeys.offered(L(), here: new).map(\.id).contains("mmic"))
}
let some = L(list: [Entry(id: 1, key: "undo"), Entry(id: 2, key: "combo")])
let offered = KeyRowKeys.offered(some, here: everything(true)).map(\.id)
check("R4 a key in the row is not offered again, but one a person sets up", !offered.contains("undo") && offered.contains("combo") && offered.contains("redo"))
eq(KeyRowKeys.offered(L(), here: everything(true), group: .slides).map(\.id), ["prev", "next", "black"], "R4 one group")
check("R4 a key a later Sill knows is kept and not drawn", everything(true).hides(Entry(id: 1, key: "later")) && !everything(true).hides(Entry(id: 1, key: Entry.pageBreak)))

// MARK: R5 Sill's Own is the row as it was

let capOf: (Entry) -> [PhoneKeyRow.Cap] = { entry in
    if entry.key == Entry.arrows { return (0..<4).map(PhoneKeyRow.Cap.arrow) }
    if case .today(let cap)? = KeyRowKeys.byID[entry.key]?.act { return [cap] }
    return []
}
for mask in 0..<64 {
    let bit = { (i: Int) in mask & (1 << i) != 0 }
    let arrows = bit(0), functions = bit(1), sound = bit(2), mic = bit(3), camera = bit(4), desktop = bit(5)
    let toggles = PhoneKeyRow.toggles(microphone: mic, sound: sound, camera: camera)
    let switches = KeyRowPreset.Switches(arrowKeys: arrows, functionKeys: functions, soundKey: true)
    let phone = KeyRowKey.Here(toggles: Set(toggles), halves: false), own = KeyRowPreset.all[0].layout(across: 9, here: phone, switches: switches)
    eq(own.list.filter { !phone.hides($0) }.flatMap(capOf), PhoneKeyRow.groups(toggles: toggles, arrowKeys: arrows, functionKeys: functions).flatMap(\.list), "R5 a phone's row, its keys in its order")
    eq(own.pins, [], "R5 nothing pinned on a phone")
    let halves = KeyRowKey.Here(toggles: Set(toggles), halves: true), inner = KeyRowPreset.all[0].layout(across: 13, here: halves, switches: switches)
    var keys = inner.list.filter { !halves.hides($0) }
    if !desktop { keys.removeAll { $0.key == "spot" } }
    eq(keys.flatMap(capOf), PhoneKeyRow.halves(toggles: toggles, spotlight: desktop, functionKeys: functions).flatMap(\.list), "R5 the halves' row, its keys in its order")
    eq(inner.pins.map(\.key), ["kb"], "R5 Keyboard in the corner")
}
check("R5 Sound Key off", !KeyRowPreset.all[0].layout(across: 9, here: everything(false), switches: .init(soundKey: false)).all.contains { $0.key == "snd" })
check("R5 Mic keeps its place while the Mac does not take it", KeyRowPreset.all[0].layout(across: 9, here: .init()).list.contains { $0.key == "mic" })
eq(KeyRowPreset.all.map(\.id).first, KeyRowPreset.own, "R5 it is the first")
eq(KeyRowPreset.named("gone").id, KeyRowPreset.own, "R5 a preset no longer there")

// MARK: R6 what is saved

let suite = "sill-key-row-check-\(getpid())", defaults = UserDefaults(suiteName: suite)!
defaults.removePersistentDomain(forName: suite)
var store = KeyRowStore(defaults)
eq(store.layouts, [:], "R6 nothing saved: Sill's own row")
eq([store.has(["snd"], in: .phone)], [nil], "R6 and its switches say")
store.turn(["A"], on: true)
eq([store.layouts.isEmpty, store.past.isEmpty, defaults.data(forKey: "Sill.keyRow.phone") == nil], [true, true, true], "R6 a switch turned saves no row")
let first = KeyRowPreset.named("code").layout(across: 9, here: everything(false)), second = KeyRowPreset.named("av").layout(across: 13, here: everything(true))
store.set(first, for: .phone)
eq([store.layouts[.halves] == nil, store.layouts[.phone] == first], [true, true], "R6 the outer screen's is its own")
store.set(second, for: .halves)
store.set(second, for: .halves)
eq(store.past.count, 2, "R6 no change, nothing to undo")
eq(KeyRowStore(defaults).layouts, [.phone: first, .halves: second], "R6 both kept")
eq([store.has(["snd"], in: .phone), store.has(["A"], in: .phone)], [false, true], "R6 a row of one's own says what it has")
store.turn(["snd"], on: true)
eq([store.has(["snd"], in: .phone), store.has(["snd"], in: .halves)], [true, true], "R6 Sound Key puts Sound in both")
store.turn(["A"], on: false)
eq([store.has(["A"], in: .phone), store.has(["A"], in: .halves)], [false, false], "R6 a switch takes them out")
store.undo()
store.turn(["A"], on: false, in: [.phone])
eq([store.has(["A"], in: .phone), store.has(["A"], in: .halves)], [false, true], "R6 Arrow Keys is the phone's row's alone")
eq(store.has(["A", "esc"], in: .phone), false, "R6 some of a switch's keys are not all of them")
store.undo()
store.undo()
eq(store.layouts, [.phone: first, .halves: second], "R6 Undo, a step at a time")
store.set(nil, for: .phone)
eq(KeyRowStore(defaults).layouts, [.halves: second], "R6 Reset leaves nothing behind")
store.undo()
eq(KeyRowStore(defaults).layouts, [.phone: first, .halves: second], "R6 and Undo brings it back")
defaults.set(Data("{\"list\":7}".utf8), forKey: KeyRowStore.key(.phone))
store = KeyRowStore(defaults)
eq(store.layouts, [.halves: second], "R6 what cannot be read is Sill's own row")
store.set(first, for: .halves)
eq(defaults.data(forKey: KeyRowStore.key(.phone)), Data("{\"list\":7}".utf8), "R6 and is left as it is")
for i in 0..<100 { store.set(i % 2 == 0 ? second : first, for: .phone) }
eq(store.past.count, 60, "R6 sixty steps back")
defaults.removePersistentDomain(forName: suite)

// MARK: R7 the rest

var hold = AppSwitchHold()
eq(hold.activated(at: 1), KeyChord.press(0x2B, with: cmd), "R7 a tap is ⌘tab")
let up = hold.holdElapsed()
eq(left(up), [0xE3], "R7 held: tab has come up, ⌘ is down")
eq(hold.holdElapsed(), [], "R7 once")
eq(left(up + hold.ended(at: 2)), [], "R7 the finger lifts: nothing down")
eq(hold.activated(at: 2.01), [], "R7 and its action sends nothing more")
eq(hold.activated(at: 3), KeyChord.press(0x2B, with: cmd), "R7 the next tap is a tap")
_ = hold.holdElapsed()
eq(left(up + hold.activated(at: 4)), [], "R7 the action before the end lets go")
eq(hold.ended(at: 4.01), [], "R7 once too")
eq([KeyRowKeys.key(typed: "k")?.usage, KeyRowKeys.key(typed: "?")?.usage, KeyRowKeys.key(typed: "é")?.usage], [0x0E, 0x38, nil], "R7 the key a character names")
eq([KeyRowKeys.key(typed: "k")?.modifiers, KeyRowKeys.key(typed: "?")?.modifiers], [[], shift], "R7 with Shift where it takes it")
eq([KeyRowKeys.words([cmd, shift, ctrl, opt], 0x0E), KeyRowKeys.words([], 0x3E), KeyRowKeys.words(cmd, 0x28)], ["⌃⌥⇧⌘K", "F5", "⌘return"], "R7 a combination's words")
check("R7 every named key has a name", KeyRowKeys.named.allSatisfy { KeyRowKeys.label($0.usage) == $0.name })
let row = L(list: ["esc", "mic", "tab"].enumerated().map { Entry(id: $0.offset + 1, key: $0.element) }, pins: [Entry(id: 4, key: "undo"), Entry(id: 5, key: "redo")])
let noMic = KeyRowKey.Here(toggles: [], halves: true)
eq(row.step(.list, 0, by: 1, hidden: noMic.hides), 3, "R7 Move Right goes past a key that is not here")
eq(row.moving(.list, 0, to: .list, at: 3, limit: 6)!.list.map(\.key), ["mic", "tab", "esc"], "R7 one place on screen")
eq(row.step(.list, 2, by: -1, hidden: noMic.hides), 0, "R7 and Move Left")
eq([row.step(.list, 0, by: -1), row.step(.list, 2, by: 1)], [nil, nil], "R7 not past an end")
eq([row.step(.pins, 0, by: 1), row.step(.pins, 1, by: -1)], [2, 0], "R7 the pinned ones on the right")
eq([row.pinning(on: .left).step(.pins, 0, by: 1), row.pinning(on: .left).step(.pins, 0, by: -1)], [nil, 2], "R7 on the left they run the other way")
let paged = L(list: [Entry(id: 1, key: "esc"), Entry(id: 2, key: Entry.pageBreak), Entry(id: 3, key: "tab")])
check("R7 the end of a page is never pinned", paged.moving(.list, 1, to: .pins, at: 0, limit: 6) == nil && paged.adding(Entry(id: 0, key: Entry.pageBreak), to: .pins, at: 0, limit: 6) == nil)
eq(paged.with(["esc", "snd"], on: true).list.map(\.key), ["esc", Entry.pageBreak, "tab", "snd"], "R7 a switch puts in what the row lacks, and nothing twice")
eq(paged.with(["esc"], on: true), paged, "R7 and nothing at all where it has them")
let shownAt = KeyRowBox.fitted(CGSize(width: 1600, height: 1000), in: CGSize(width: 400, height: 400))
eq(shownAt, CGRect(x: 0, y: 75, width: 400, height: 250), "R7 Copy Text: the picture whole, in the middle")
let drawnBox = KeyRowBox.between(CGPoint(x: 300, y: 200), CGPoint(x: 100, y: 20), within: shownAt)
eq(drawnBox, CGRect(x: 100, y: 75, width: 200, height: 125), "R7 a box drawn any way round, kept on the picture")
eq(KeyRowBox.pixels(drawnBox, of: shownAt, picture: CGSize(width: 1600, height: 1000)), CGRect(x: 400, y: 0, width: 800, height: 500), "R7 the same box in its pixels")
eq([KeyRowBox.fitted(.zero, in: CGSize(width: 1, height: 1)), KeyRowBox.pixels(drawnBox, of: .zero, picture: .zero)], [.zero, .zero], "R7 no picture, no box")
// A pinned key that is not here takes no room of the limit, and is not lost when it comes back.
let three = L(pins: ["mic", "undo", "redo"].enumerated().map { Entry(id: $0.offset + 1, key: $0.element) })
check("R7 a hidden pin takes no room", three.adding(Entry(id: 0, key: "copy"), to: .pins, at: 0, limit: 3, hidden: noMic.hides) != nil
      && three.adding(Entry(id: 0, key: "copy"), to: .pins, at: 0, limit: 3) == nil)

// MARK: R8 where a drop lands

func items(_ source: L.Source, _ indexes: [Int]) -> [L.Item] { indexes.map { .init(entry: Entry(id: $0 + 1, key: "esc"), source: source, index: $0, width: .regular) } }
eq((0...3).map { KeyRowAim.index(next: $0, items: items(.list, [4, 5, 7]), page: 1, lead: false, list: 9, pins: 2) }, [4, 5, 7, 8], "R8 on a page, before the key it is dropped at, past one that is not here")
eq(KeyRowAim.index(next: 0, items: [], page: 2, lead: false, list: 9, pins: 2), 9, "R8 on the empty page at the end")
eq((0...2).map { KeyRowAim.index(next: $0, items: items(.pins, [0]) + items(.list, [0]), page: 0, lead: false, list: 9, pins: 2) }, [0, 0, 1], "R8 beside a pinned key that gave way")
eq((0...2).map { KeyRowAim.index(next: $0, items: items(.pins, [1, 2]), page: nil, lead: false, list: 9, pins: 3) }, [1, 2, 3], "R8 among the pinned ones")
eq((0...2).map { KeyRowAim.index(next: $0, items: items(.pins, [2, 1]), page: nil, lead: true, list: 9, pins: 3) }, [3, 2, 1], "R8 on the left they run the other way")
eq(KeyRowAim.index(next: 0, items: [], page: nil, lead: true, list: 9, pins: 0), 0, "R8 the first one pinned")

// MARK: R9 the words

typealias C = KeyRowCopy
eq(C.fits(7, limit: 3), "7 fit across. You can pin up to 3.", "R9")
eq([0, 0.5, 1, 2.5].map(C.half), ["0", "½", "1", "2½"], "R9 halves")
eq(C.count(1.5, of: 3), "1½ of 3", "R9")
eq([C.out(["esc"]), C.out(["esc", "tab"])], ["esc doesn’t fit in Pinned here, so it’s first on page 1 until there’s room.", "esc and tab don’t fit in Pinned here, so they’re first on page 1 until there’s room."], "R9")
eq([C.hidden(["Mic"]), C.hidden(["Mic", "Camera", "Flip"])], ["Mic isn’t in the row right now, because your Mac can’t use it. It keeps its place.", "Mic, Camera and Flip aren’t in the row right now, because your Mac can’t use them. They keep their places."], "R9")
eq([C.full(.iPhone), C.full(.outer)], ["That’s all this iPhone can pin. Take one out first.", "That’s all the outer screen can pin. Take one out first."], "R9")
eq([C.noPin(size: 1, arrows: false, limit: 3, .inner), C.noPin(size: 4, arrows: true, limit: 3, .iPhone), C.noPin(size: 4, arrows: false, limit: 3, .iPad)],
   ["The inner screen can pin 3. Take one out first.", "They’re four keys, and this iPhone can pin 3", "It’s 4 keys wide, and this iPad can pin 3"], "R9")
eq([C.onlyRoom(0.5), C.onlyRoom(0)], ["Pinned only has room for ½ more", "Pinned is full"], "R9")
eq([C.carry(to: .inner), C.carried(to: .outer)], ["Use These Keys on the Inner Screen", "Done. The outer screen has these keys too."], "R9")
// Noah, 2026-12-27: "In Bar and Keys Duo Screen should read Outer and Inner not Front and Inner".
eq([C.duoScreen, C.outer, C.inner, C.carry(to: .outer)], ["Duo Screen", "Outer", "Inner", "Use These Keys on the Outer Screen"], "R9 the two screens of the Duo by name")
eq([C.spoken("cmd", .wide, pinned: true), C.spoken("esc", .regular, pinned: false)], ["cmd, Wide, pinned", "esc"], "R9")
eq(C.added("Undo", page: 2, does: "Takes back the last thing you did."), "Undo is on page 2. Takes back the last thing you did.", "R9")
eq([C.join(2), C.page(3), C.edited("Code"), C.removed("esc")], ["Join with Page 2", "Page 3", "Your own version of Code. Tap it to start over.", "esc is back in More Keys."], "R9")
check("R9 the laptop's sentence on the inner screen alone", C.duoNote(inner: true).contains("laptop") && !C.duoNote(inner: false).contains("laptop"))
eq([C.setUpFirst(["Key Combo"]), C.setUpFirst(["Key Combo", "Snippet"])], ["Key Combo isn’t set up yet. Tap it, then Set Up.", "Key Combo and Snippet aren’t set up yet. Tap one, then Set Up."], "R9")
eq(L.Width.allCases.map(C.width), ["Regular", "Wide", "Extra Wide"], "R9")

// MARK: R10 the hint

typealias H = KeyRowHint
eq([H.way(tapped: false, reduceMotion: false), H.way(tapped: false, reduceMotion: true), H.way(tapped: true, reduceMotion: false), H.way(tapped: true, reduceMotion: true)],
   [.moves, .words, .none, .none], "R10 until a key was tapped once; with Reduce Motion in words")
eq(H.once.map(\.step), [.rest, .lifted, .options(.regular), .options(.wide), .options(.extraWide), .options(.regular), .lifted], "R10 it lifts, shows what it can be, and settles")
eq(H.steps.last?.step, .rest, "R10 it ends with the key where it was")
let whole = H.steps.reduce(0) { $0 + $1.seconds }
check("R10 it is over within twelve seconds, twice shown: \(whole)", whole > 6 && whole < 12 && H.steps.count == 2 * H.once.count + 1)
eq([H.Step.options(.wide).width, H.Step.lifted.width], [.wide, .regular], "R10 as wide as the option lit")
eq([H.Step.options(.wide).shows, H.Step.lifted.shows, H.Step.rest.shows], [true, false, false], "R10 its options only then")
for d in mockup.devices {
    for preset in KeyRowPreset.all {
        let here = everything(d.keyboard), l = preset.layout(across: across(d), here: here), f = fit(l, d, hidden: here.hides)
        let id = H.key(f)
        check("R10 a key of page 1, never the arrows", f.pages[0].lines.flatMap { $0 }.contains { $0.entry.id == id && $0.entry.key != Entry.arrows })
    }
}
eq(H.key(L().fit(width: 374)), nil, "R10 an empty row has none")
eq(H.tappedKey, "Sill.keyRowTapped", "R10 kept apart from the rows, so Reset leaves it")
check("R10 its words", C.hint.hasPrefix("Tap a key") && C.back == "Bar and Keys")

// MARK: R11 the keys the Mac does itself

typealias M = KeyRowMac
for (id, name) in waits { eq(M.key(KeyRowKeys.byID[id]!), MacKey(rawValue: name), "R11 \(id) is the Mac's \(name)") }
eq(waits.values.filter { MacKey(rawValue: $0) == nil }, ["darkMode"], "R11 a Mac can do each but Dark Mode, which stays out")
eq(Set(MacKey.allCases).subtracting(waits.values.compactMap(MacKey.init)), [.switchApp], "R11 and Switch App has a key of its own")
check("R11 no other key is the Mac's", KeyRowKeys.all.allSatisfy { waits[$0.id] != nil || M.key($0) == nil })
eq([M.does(nil), M.does(["fill", "later"])], [[], ["fill", "later"]], "R11 what a Mac says")
eq([M.shortcutsAreOff(nil), M.shortcutsAreOff([]), M.shortcutsAreOff(["fill"]), M.shortcutsAreOff(["fill", "shortcut"])], [false, false, true, false], "R11 its switch off is told from an older Mac")
let toggled = L(list: ["undo", "mmic", "awake", "sleep"].enumerated().map { Entry(id: $0.offset + 1, key: $0.element) }).all
eq(M.toggles(toggled, here: everything(false)), [.muteMic, .stayAwake], "R11 the toggles in a row are asked how they stand")
eq(M.toggles(toggled, here: .init(macDoes: ["stayAwake"])), [.stayAwake], "R11 of a Mac that has them")
func answer(_ key: MacKey, _ say: String? = nil, done: Bool? = true, why: MacKeyAnswer.Why? = nil) -> String? {
    M.notice(key, MacKeyAnswer(key: key.rawValue, n: 1, done: done, why: why, say: say)).map { ($0.bad ? "! " : "") + $0.text }
}
eq([answer(.soundOutput, "Studio Display"), answer(.pickColor, "#3366FF"), answer(.ejectDisks, "You can unplug “Photos” now."), answer(.sleep), answer(.fill), answer(.muteMic), answer(.muteMic, "“A” can’t be muted by Sill, so apps can still hear it.")],
   ["Your Mac’s sound comes out of Studio Display now.", "#3366FF is copied on your Mac.", "You can unplug “Photos” now.", "Your Mac is going to sleep.", nil, nil, "“A” can’t be muted by Sill, so apps can still hear it."], "R11 what a key that worked says")
let opens: [MacKey] = [.forceQuit, .notificationCenter, .controlCenter, .gameOverlay, .askSiri]
eq(opens.map { answer($0) }, [nil, nil, nil, nil, nil], "R11 one that opened in the picture is a check mark alone")
eq(opens.map { answer($0, "It opened over there.") }, Array(repeating: "It opened over there.", count: 5), "R11 one that opened elsewhere: where, and no warning")
eq(opens.map { key in KeyRowKeys.all.first { M.key($0) == key }.map { $0.face == .symbol(M.notice(key, MacKeyAnswer(key: key.rawValue, done: true, say: "x"))!.symbol, word: $0.word(nil)) } }, Array(repeating: true, count: 5), "R11 under the picture on its key")
eq([answer(.fill, "There’s no window to move.", done: false, why: .nothing), answer(.fill, done: false, why: .failed), answer(.pickColor, done: false, why: .cancelled), M.notice(.fill, nil)?.text],
   ["! There’s no window to move.", "! Your Mac couldn’t do that.", nil, "Your Mac didn’t answer. Try that again."], "R11 and one that did not: the Mac's words")
eq([M.Notice(symbol: "", text: "Short.").seconds, M.Notice(symbol: "", text: String(repeating: "a", count: 98)).seconds, M.Notice(symbol: "", text: String(repeating: "a", count: 900)).seconds], [4, 7, 12], "R11 up as long as it takes to read")
eq(["~/Documents", "~", "/", " getsill.app ", "https://www.example.com/a", "/Volumes/Photos/2026 Holidays", "mail", "file:///etc", ""].map { M.place($0)?.name }, ["Documents", "Home", "/", "getsill", "example", "2026 Holi", nil, nil, nil], "R11 where Open goes, and its word")
eq([M.place(" getsill.app ")?.with, M.name("Clean Up Downloads")], ["getsill.app", "Clean Up"], "R11")
let shortcutKey = KeyRowKeys.byID["scut"]!, openKey = KeyRowKeys.byID["open"]!
eq([shortcutKey.waitsForSetUp(nil), shortcutKey.waitsForSetUp(.init(name: "a", with: "1")), openKey.waitsForSetUp(.init(name: "")), openKey.waitsForSetUp(.init(name: "", with: "~")), openKey.waitsForSetUp(.init(name: "", app: "com.apple.mail")), KeyRowKeys.byID["left"]!.waitsForSetUp(nil)],
   [true, false, true, false, false, false], "R11 a key not set up waits, one with nothing to set up never")
let kept = L(list: [Entry(id: 1, key: "scut", own: .init(name: "Coffee", with: "11111111-2222-3333-4444-555555555555", what: "Morning Coffee")), Entry(id: 2, key: "open", own: .init(name: "Mail", app: "com.apple.mail", what: "Mail"))])
eq(try? JSONDecoder().decode(L.self, from: JSONEncoder().encode(kept)), kept, "R11 what is set up is kept")
check("R11 the words name the Mac's switch", C.shortcutsOff.contains("Devices Can Run Your Shortcuts"))

print("\(passes) passed, \(fails) failed")
exit(fails == 0 ? 0 : 1)
