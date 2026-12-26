import Foundation

// What a held key does on the Mac after a keyboard switch, or after a Caps Lock that switched nothing, on an iPad with
// keyboards in two languages (issues #513, #534's defect, #482), in each of Caps Lock's four choices: the scripted iPad
// (ipad.swift: iPadOS's text system, and the input view by the app's own rules) into the Mac's KeyStrokes and KeyRepeat.
//   - After a Caps Lock that made capitals, a held key repeats on the Mac from its first repeat on, as if nothing had been
//     pressed before it.
//   - After a switch to a Chinese or a Russian keyboard, the first keys are that keyboard's, never the Mac's Latin keys.
//   - After a switch to a Latin one, a held letter repeats, before iPadOS says that the keyboard changed.
// Then 6,000 random sessions: nothing lost, typed twice, out of order or on the wrong keyboard, nothing left down.
//   check                                  the check
//   check --script CHOICE SCENE [before]   the events one scene sends, as "seconds<TAB>JSON", for Scripts/keyboard-check/live.py
// Compiled by ../module.py with ipad.swift, the app's files and the Mac's, -package-name sill.

var failures = 0, checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; if failures <= 60 { print("FAIL (line \(line)): \(what())") } }
}

// MARK: The Mac

/// What a Mac makes of it: each key posted (KeyStrokes), each held one repeated at Delay Until Repeat 0.5 s and Key Repeat
/// Rate 30 a second (KeyRepeat), text typed as it comes, its device heard four times a second.
struct Mac {
    final class Device {}
    private let device = Device()
    private var keys = KeyStrokes(), repeating = KeyRepeat()
    /// What was typed, a held key's repeats left out; and the repeats, by HID usage: when each came.
    private(set) var typed = "", downs: [UInt16: [Double]] = [:], repeats: [UInt16: [Double]] = [:], texts: [(at: Double, text: String)] = []
    private(set) var sources: [String?] = []
    var held: [UInt16] { keys.down.keys.sorted() }
    static let timing = KeyRepeat.timing(delay: 0.5, interval: 1.0 / 30)

    mutating func play(_ sent: [(at: Double, event: InputEvent)], until end: Double) {
        var next: Double?
        func due(_ limit: Double, _ mac: inout Mac) {
            while let at = next, at <= limit {
                switch mac.repeating.step(at: at, heard: (at / 0.25).rounded(.down) * 0.25, landing: .lands, holding: mac.keys.heldFlags) {
                case .post(let key, _, let then):
                    if let usage = KeyStrokes.virtualKeys.first(where: { $0.value == key })?.key { mac.repeats[usage, default: []].append(at) }
                    next = then
                case .wait(let until): next = max(until, at + 0.001)
                case .idle: next = nil
                }
            }
        }
        for (at, event) in sent {
            due(at, &self)
            switch event {
            case .key(let usage, let down, let flags):
                for stroke in keys.key(usage: usage, down: down, modifiers: flags, from: ObjectIdentifier(device)) ?? [] {
                    repeating.posted(virtualKey: stroke.virtualKey, down: stroke.down, flags: stroke.flags, by: ObjectIdentifier(device), at: at, timing: Self.timing)
                }
                if repeating.held?.pressedAt == at { next = repeating.held?.due }
                if down {
                    downs[usage, default: []].append(at)
                    if flags & (TextInputRules.control | TextInputRules.option | TextInputRules.command) == 0 {
                        typed += usage == uDelete ? "⌫" : IPad.types(usage, on: "en", shift: flags & TextInputRules.shift != 0, capitals: false).text
                    }
                }
            case .text(let text):
                repeating.stop()
                typed += text == "\u{8}" ? "⌫" : text
                texts.append((at, text))
            case .inputSource(let language): sources.append(language)
            default: break
            }
        }
        due(end, &self)
    }
}

// MARK: The scenes

/// What is pressed, on an iPad set up as it says. A key is then held from 1.3 s for a second and a half, a little after the
/// press that comes before it.
enum Scene: String, CaseIterable {
    /// English selected, Chinese beside it, Caps Lock makes capitals.
    case capitals
    /// Chinese selected: Caps Lock, or ⌃Space where Caps Lock is no switch of the iPad's, goes to English.
    case toLatin
    /// English selected: the same goes to Chinese.
    case toChinese
    /// Nothing pressed before the key.
    case plain
}
func ipad(_ use: CapsLockUse, _ scene: Scene, evidence: Bool = true) -> IPad {
    var pad = IPad(scene == .toLatin ? "zh-Hant" : "en-US")
    pad.use = use
    pad.capsLockSwitches = scene == .toLatin || scene == .toChinese
    pad.evidence = evidence
    return pad
}
/// Caps Lock tapped at 1 s, or ⌃Space.
func before(_ scene: Scene, _ use: CapsLockUse) -> [(Double, UInt16, Bool)] {
    if scene == .plain { return [] }
    if scene != .capitals, use == .hyper { return [(0.8, uCtrl, true), (0.85, uSpace, true), (0.9, uSpace, false), (0.95, uCtrl, false)] }
    return [(1.0, uCaps, true), (1.08, uCaps, false)]
}
func play(_ use: CapsLockUse, _ scene: Scene, _ usage: UInt16 = key("p"), at: Double = 1.3, evidence: Bool = true, late: Bool = false) -> (pad: IPad, mac: Mac) {
    var pad = ipad(use, scene, evidence: evidence), mac = Mac()
    pad.charactersLate = { late }
    pad.run(before(scene, use) + [(at, usage, true), (at + 1.49, usage, false)], until: 6)
    mac.play(pad.sent, until: 6)
    return (pad, mac)
}

if CommandLine.arguments.count > 1 {
    let words = Array(CommandLine.arguments.dropFirst())
    guard words.count >= 3, words[0] == "--script", let use = CapsLockUse(rawValue: words[1]), let scene = Scene(rawValue: words[2]) else {
        print("usage: check [--script \(CapsLockUse.allCases.map(\.rawValue).joined(separator: "|")) \(Scene.allCases.map(\.rawValue).joined(separator: "|")) [before]]"); exit(2)
    }
    for (at, event) in play(use, scene, evidence: words.last != "before").pad.sent {
        print(String(format: "%.3f", at) + "\t" + String(decoding: try! JSONEncoder().encode(event), as: UTF8.self))
    }
    exit(0)
}

let uP = key("p"), uE = key("e"), uJ = key("j")
func says(_ mac: Mac, _ usage: UInt16) -> String {
    "typed \(mac.typed.debugDescription), \(mac.repeats[usage]?.count ?? 0) repeats" + (mac.repeats[usage]?.first.map { String(format: ", the first at %.2f s", $0) } ?? "")
}

// MARK: A held key after Caps Lock made capitals: #534's defect

let plain = play(.device, .plain).mac.repeats[uP] ?? []
check(plain.count == 30 && abs(plain[0] - 1.8) < 0.01, "with nothing pressed before it, P held 1.5 s repeats from half a second on, 30 times: \(plain.count), \(plain.first ?? 0)")
for use in CapsLockUse.allCases {
    for (usage, name) in [(uP, "P"), (uE, "E"), (uMinus, "-"), (0x1E, "1"), (uSpace, "Space"), (uDelete, "Delete"), (uReturn, "Return")] as [(UInt16, String)] {
        let (pad, mac) = play(use, .capitals, usage)
        check(mac.repeats[usage]?.map { ($0 * 1000).rounded() } == plain.map { ($0 * 1000).rounded() }, "\(use.rawValue): Caps Lock, then \(name) held: \(says(mac, usage))")
        check(mac.typed == pad.meant && mac.texts.isEmpty, "\(use.rawValue): and \(name) typed once: \(mac.typed.debugDescription), meant \(pad.meant.debugDescription)")
        check(mac.held.isEmpty && pad.textDown.isEmpty, "\(use.rawValue), \(name): nothing left down")
    }
    // As #534 had it, where Caps Lock is the iPad's: the letter typed once, and never again while it is held.
    let old = play(use, .capitals, evidence: false).mac
    let has = use == .automatic || use == .device
    check((old.repeats[uP]?.count ?? 0) == (has ? 0 : 30), "\(use.rawValue), the wait without its evidence: \(says(old, uP))")
}
// Off again: capitals on, a letter, Caps Lock once more, and the next key held.
do {
    var pad = ipad(.automatic, .capitals), mac = Mac()
    pad.run([(1.0, uCaps, true), (1.08, uCaps, false), (1.3, uE, true), (1.38, uE, false), (1.6, uCaps, true), (1.66, uCaps, false), (1.85, uMinus, true), (3.34, uMinus, false)], until: 6)
    mac.play(pad.sent, until: 6)
    check(mac.typed == "E-" && mac.repeats[uMinus]?.count == 30, "capitals off again: \(says(mac, uMinus))")
}
// In capitals with the Chinese keyboard selected the iPad types, as ever.
do {
    var pad = IPad("zh-Hant"), mac = Mac()
    pad.run([(1.0, uCaps, true), (1.08, uCaps, false), (1.3, uP, true), (2.8, uP, false)], until: 6)
    mac.play(pad.sent, until: 6)
    check(mac.typed == "P" && mac.downs[uP] == nil, "capitals on a Chinese keyboard stay the iPad's: \(says(mac, uP))")
}

// MARK: The keys after a switch: #513, and a held one

for use in CapsLockUse.allCases {
    for early in [0.02, 0.05, 0.12, 0.3, 0.6] {
        // To Chinese: what comes first is composed on the iPad.
        let start = 1.0 + early
        for evidence in [true, false] {
            let (pad, mac) = play(use, .toChinese, uJ, at: start, evidence: evidence)
            if use == .mac {
                check(mac.typed == "j" && mac.repeats[uJ]?.count == 30, "mac: the Mac composes, and repeats: \(says(mac, uJ))")
            } else {
                check(mac.typed == "字" && mac.downs[uJ] == nil && mac.typed == pad.meant, "\(use.rawValue): J \(early) s after the switch to Chinese is the iPad's: \(says(mac, uJ))")
            }
        }
        // To English: a held letter repeats before iPadOS says so, and the Mac's input source is changed ahead of it. (Not
        // 20 ms after Caps Lock, before the text system has dealt with that: no hand is so quick.)
        for usage in [uP, uE] where early > 0.02 {
            let (pad, mac) = play(use, .toLatin, usage, at: start, late: early > 0.2)
            let first = mac.repeats[usage]?.first ?? 0
            check(mac.typed == pad.meant && mac.typed == (usage == uP ? "p" : "e"), "\(use.rawValue): \(usage) typed once, \(early) s after the switch to English: \(says(mac, usage)), meant \(pad.meant)")
            check((29...30).contains(mac.repeats[usage]?.count ?? 0) && first >= start + 0.5 && first <= start + 0.55, "\(use.rawValue): and repeats from its first repeat on: \(says(mac, usage))")
            check(mac.held.isEmpty && pad.textDown.isEmpty, "\(use.rawValue): nothing left down")
            if use.macFollows {
                let follows = pad.sent.firstIndex { $0.event == .inputSource(language: "en-US") } ?? .max
                let types = pad.sent.firstIndex { if case .key(usage, true, _) = $0.event { return true } else { return false } } ?? -1
                check(follows < types && mac.sources == ["en-US"], "\(use.rawValue): the Mac's input source first, and told once: \(mac.sources)")
            }
        }
    }
    let old = play(use, .toLatin, evidence: false).mac
    check((old.repeats[uP]?.count ?? 0) == (use == .mac ? 30 : 0), "\(use.rawValue), the wait without its evidence, to English: \(says(old, uP))")
}
// To Russian: its letters are the iPad's, also when the first key is one that every keyboard types alike.
do {
    for first in [key("j"), uMinus] {
        var pad = IPad("en-US"), mac = Mac()
        pad.keyboards = ["en-US", "ru-RU"]; pad.capsLockSwitches = true
        pad.run([(1.0, uCaps, true), (1.08, uCaps, false), (1.2, first, true), (1.28, first, false), (1.35, uJ, true), (1.45, uJ, false)], until: 6)
        mac.play(pad.sent, until: 6)
        check(mac.typed == pad.meant && mac.downs.isEmpty, "to Russian: \(mac.typed), meant \(pad.meant)")
    }
}
// A Vietnamese keyboard composes in the Latin alphabet: a letter it types is no word that the Mac may type.
do {
    var pad = IPad("en-US"), mac = Mac()
    pad.keyboards = ["en-US", "vi-VN"]
    pad.run([(0.95, uCtrl, true), (1.0, uSpace, true), (1.06, uSpace, false), (1.1, uCtrl, false), (1.3, uP, true), (1.4, uP, false)], until: 6)
    mac.play(pad.sent, until: 6)
    check(mac.typed == "p" && mac.downs[uP] == nil && mac.texts.count == 1, "to Vietnamese: the iPad types: \(says(mac, uP))")
}
// Quick typing right behind a switch, the text system slow: the first letter's word comes while the second is still to be typed,
// and the third key, pressed just then, does not overtake it.
for use in [CapsLockUse.automatic, .device] {
    var pad = ipad(use, .toLatin), mac = Mac()
    pad.lag = { 0.09 }
    let word = Array("then"), keys = word.enumerated().flatMap { i, letter in [(1.2 + 0.05 * Double(i), key(letter), true), (1.28 + 0.05 * Double(i), key(letter), false)] }
    pad.run(before(.toLatin, use) + keys, until: 6)
    mac.play(pad.sent, until: 6)
    check(mac.typed == "then" && mac.held.isEmpty && pad.textDown.isEmpty, "\(use.rawValue): then typed quickly after a switch to English: \(mac.typed)")
}
// What is left: a point held as the first key after a switch to English could be any keyboard's. Once, and never twice.
do {
    let (pad, mac) = play(.automatic, .toLatin, uMinus, at: 1.1)
    check(mac.typed == "-" && pad.meant == "-" && (mac.repeats[uMinus]?.count ?? 0) == 0, "a point as the first key after a switch: once: \(says(mac, uMinus))")
}

// MARK: Random sessions

struct Seeded: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 { state &+= 0x9E3779B97F4A7C15; var z = state; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; return z ^ (z >> 31) }
}
final class Dice { var rng: Seeded; init(_ seed: UInt64) { rng = Seeded(state: seed) }
    func from(_ a: Double, _ b: Double) -> Double { Double.random(in: a...b, using: &rng) }
    func pick<T>(_ all: [T]) -> T { all.randomElement(using: &rng)! }
    func one(in n: Int) -> Bool { Int.random(in: 0..<n, using: &rng) == 0 } }
let dice = Dice(534_582)
var asKeys = 0, asText = 0, repeated = 0
for session in 0..<6000 {
    let keyboards = dice.pick([["en-US", "zh-Hant"], ["en-US", "ru-RU"], ["en-US", "fr-FR", "zh-Hant"], ["zh-Hant", "en-US", "ru-RU"], ["en-US", "vi-VN", "zh-Hant"]])
    var pad = IPad(dice.pick(keyboards))
    pad.keyboards = keyboards
    pad.use = dice.pick([.automatic, .automatic, .device, .hyper])
    pad.capsLockSwitches = dice.one(in: 2)
    pad.mac.takesInputSource = !dice.one(in: 4)
    let slow = dice.one(in: 4)
    pad.lag = { slow || dice.one(in: 20) ? dice.from(0.06, 0.09) : dice.from(0.015, 0.03) }
    pad.word = { dice.from(0.8, 1.15) }
    pad.charactersLate = { dice.one(in: 2) }
    var keys: [(Double, UInt16, Bool)] = [], now = 1.0
    for _ in 0..<Int.random(in: 1...25, using: &dice.rng) {
        if dice.one(in: 5), pad.use != .hyper {
            // Caps Lock, the next key no sooner than a hand makes it.
            keys += [(now, uCaps, true), (now + 0.06, uCaps, false)]; now += dice.from(0.11, 0.5)
        } else if dice.one(in: 8) {
            keys += [(now, uCtrl, true), (now + 0.05, uSpace, true), (now + 0.1, uSpace, false), (now + 0.13, uCtrl, false)]; now += dice.from(0.15, 0.5)
        } else {
            let usage = dice.one(in: 6) ? dice.pick([uMinus, 0x1E, uDelete, uReturn, uSpace]) : UInt16.random(in: 0x04...0x1D, using: &dice.rng)
            let long = dice.one(in: 6) && usage != uSpace && usage != uDelete
            // Quick typing: the next key goes down before this one is up, at times.
            let up = now + (long ? dice.from(0.3, 1.6) : dice.from(0.03, 0.14))
            let shift = dice.one(in: 10) && usage != uReturn         // ⇧Return is always a key, and no part of this
            if shift { keys.append((now - 0.01, uShift, true)) }
            keys += [(now, usage, true), (up, usage, false)]
            if shift { keys.append((up + 0.01, uShift, false)) }
            now = long || shift ? up + dice.from(0.03, 0.3) : dice.one(in: 2) ? up + dice.from(0.02, 0.2) : now + dice.from(0.05, 0.3)
        }
    }
    // The same key is not pressed again before it is up.
    var free: [UInt16: Double] = [:], ok = true
    for (at, usage, down) in keys.sorted(by: { $0.0 < $1.0 }) { if down { ok = ok && free[usage] != .infinity; free[usage] = .infinity } else { free[usage] = at } }
    guard ok else { continue }
    var mac = Mac()
    pad.run(keys, until: now + 4)
    mac.play(pad.sent, until: now + 4)
    check(mac.typed == pad.meant, "session \(session) (\(pad.use.rawValue), \(pad.keyboards), Caps Lock \(pad.capsLockSwitches ? "switches" : "makes capitals")): typed \(mac.typed.debugDescription), meant \(pad.meant.debugDescription)")
    check(mac.held.isEmpty && pad.textDown.isEmpty, "session \(session): left down on the Mac \(mac.held), in the text system \(pad.textDown)")
    asKeys += mac.downs.values.reduce(0) { $0 + $1.count }; asText += mac.texts.count; repeated += mac.repeats.values.reduce(0) { $0 + $1.count }
}
check(asKeys > 5000 && asText > 5000 && repeated > 5000, "the sessions take every way: \(asKeys) keys, \(asText) texts, \(repeated) repeats")

print("\(checks) checks, \(failures) failed (\(asKeys) keys, \(asText) texts and \(repeated) repeats in the random sessions)")
exit(failures == 0 ? 0 : 1)
