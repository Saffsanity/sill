import Foundation

// FunctionKeys (iOSClient/FunctionKeys.swift, issue #297): F1 to F12 in the key row, with a Mac keyboard's icons. What each
// cap is, what a tap and a hold press, the touches, the words; and random sessions judged by the Mac's own rules. Compiled by
// ../module.py with KeyChords (iOSClient) and the host's KeyStrokes, KeyEventFlags and SpecialKeys, -package-name sill.

var failures = 0, checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}
typealias F = FunctionKey

/// The Mac: KeyStrokes and SpecialKeys as InputInjector has them. What it would post, in a few words, and what is down there.
struct Mac {
    final class Conn {}
    let conn = Conn()
    var keys = KeyStrokes()
    var posted: [String] = []
    var macKeysDown: Set<UInt16> = []
    mutating func take(_ events: [InputEvent]) {
        for e in events {
            switch e {
            case .key(let usage, let down, let modifiers):
                for s in keys.key(usage: usage, down: down, modifiers: modifiers, from: ObjectIdentifier(conn)) ?? [] {
                    posted.append("\(s.virtualKey)\(s.down ? "↓" : "↑")")
                    if s.down { macKeysDown.insert(s.virtualKey) } else { macKeysDown.remove(s.virtualKey) }
                }
            case .specialKey(let name, let modifiers):
                guard let key = SpecialKey(rawValue: name) else { posted.append("?\(name)"); continue }
                _ = SpecialKeys.press(key, modifiers: modifiers, held: keys.heldFlags)
                posted.append(name + (modifiers == 0 ? "" : "+" + KeyStrokes.names(KeyStrokes.flags(fromDevice: modifiers))))
            default: posted.append("other")
            }
        }
    }
}
func posted(_ events: [InputEvent]) -> [String] { var m = Mac(); m.take(events); return m.posted }

// MARK: What each cap is

check(F.allCases.map(\.name) == (1...12).map { "F\($0)" }, "F1 to F12 in order: \(F.allCases.map(\.name))")
/// Carbon's kVK_F1 to kVK_F12.
let codes: [UInt16] = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111]
check(F.allCases.map { KeyStrokes.virtualKeys[$0.usage] ?? 0 } == codes, "each the F key the Mac has for it: \(F.allCases.map { KeyStrokes.virtualKeys[$0.usage] ?? 0 })")
check(F.allCases.allSatisfy { ForwardedKeys.keyUsages.contains($0.usage) }, "and the usage a hardware keyboard's own has")
check(F.allCases.map(\.special) == SpecialKey.allCases, "what the icons do, F1's to F12's: \(F.allCases.map(\.special))")
let faces: [(String, String)] = [("sun.min", "Brightness down"), ("sun.max", "Brightness up"), ("rectangle.3.group", "Mission Control"),
                                 ("magnifyingglass", "Spotlight"), ("mic", "Dictation on the Mac"), ("moon", "Do Not Disturb"),
                                 ("backward", "Rewind"), ("playpause", "Play or pause"), ("forward", "Fast forward"),
                                 ("speaker.slash", "Mute"), ("speaker.wave.1", "Volume down"), ("speaker.wave.3", "Volume up")]
for (key, face) in zip(F.allCases, faces) {
    check(key.symbol == face.0 && key.action == face.1, "\(key.name): \(key.symbol), \(key.action)")
}

// MARK: What a tap and a hold press

check(F.standardKey == "Sill.standardFunctionKeys" && F.standardDefault == false, "Standard Function Keys: this device's own, off unless turned on")
check(F.presses(macTakes: true, standard: false) == (.icon, .key), "a tap does what the icon shows, a hold the F key itself")
check(F.presses(macTakes: true, standard: true) == (.key, .icon), "the other way round with Standard Function Keys")
for standard in [false, true] {
    let p = F.presses(macTakes: false, standard: standard)
    check(p.tap == .key && p.hold == nil, "a Mac that does not take the icons: the F key alone, whatever the switch (\(standard))")
}
check(posted(FunctionCaps.press(.f12, .icon, latched: [])) == ["volumeUp"], "F12's icon: the volume, one press")
check(posted(FunctionCaps.press(.f12, .key, latched: [])) == ["111↓", "111↑"], "F12 itself: down and up")
check(posted(FunctionCaps.press(.f12, .icon, latched: [.shift, .option])) == ["56↓", "58↓", "volumeUp+option + shift", "58↑", "56↑"],
      "⇧⌥ latched ride it, their own keys around it, as a quarter of a step: \(posted(FunctionCaps.press(.f12, .icon, latched: [.shift, .option])))")
check(posted(FunctionCaps.press(.f3, .key, latched: .command)) == ["55↓", "99↓", "99↑", "55↑"], "⌘F3 itself")

// MARK: The touches

check(FunctionCaps.holdSeconds == 0.5, "half a second is a hold")
// A tap: nothing while the finger is down, one press as it lifts, whichever of its end and its action comes first.
for actionFirst in [true, false] {
    var caps = FunctionCaps(), out: [InputEvent] = []
    _ = caps.touchDown(.f8)
    if actionFirst {
        out += caps.activated(.f8, press: .icon, latched: [], at: 10.1); out += caps.touchUp(.f8, at: 10.1)
    } else {
        out += caps.touchUp(.f8, at: 10.1); out += caps.activated(.f8, press: .icon, latched: [], at: 10.11)
    }
    check(posted(out) == ["playPause"], "a tap: one press (its action \(actionFirst ? "before" : "after") its end): \(posted(out))")
}
// Quick taps in a row that slides: the action told first, the press after it, begun and ended at once (HeldCap.latePress):
// each tap one press, the late touch's timer holds nothing, and a hold after them is a hold.
do {
    var caps = FunctionCaps(), mac = Mac()
    for (tap, time) in [10.0, 10.15, 10.8].enumerated() {
        mac.take(caps.activated(.f12, press: .icon, latched: [], at: time))
        let late = caps.touchDown(.f12)
        mac.take(caps.touchUp(.f12, at: time + 0.037))
        mac.take(caps.holdElapsed(.f12, touch: late, press: .key, latched: []) ?? [])
        check(mac.posted == Array(repeating: "volumeUp", count: tap + 1), "quick tap \(tap + 1), its action first: one press: \(mac.posted)")
    }
    let hold = caps.touchDown(.f12)
    mac.take(caps.holdElapsed(.f12, touch: hold, press: .key, latched: []) ?? [])
    mac.take(caps.touchUp(.f12, at: 12)); mac.take(caps.activated(.f12, press: .icon, latched: [], at: 12))
    mac.take(caps.activated(.f12, press: .icon, latched: [], at: 12.2))
    check(mac.posted.suffix(3) == ["111↓", "111↑", "volumeUp"], "then a hold, F12 itself, and a quick tap 0.2 s after it: \(mac.posted)")
}
// A hold: the F key down at once, up as the finger leaves, nothing at the lift's action.
for actionFirst in [true, false] {
    var caps = FunctionCaps(), mac = Mac()
    let touch = caps.touchDown(.f5)
    guard let held = caps.holdElapsed(.f5, touch: touch, press: .key, latched: []) else { check(false, "the hold sends nothing"); continue }
    mac.take(held)
    check(mac.posted == ["96↓"] && mac.macKeysDown == [96] && caps.down.keys.contains(.f5), "a hold: F5 down while the finger is there: \(mac.posted)")
    check(caps.holdElapsed(.f5, touch: touch, press: .key, latched: []) == nil, "and down once")
    if actionFirst {
        mac.take(caps.activated(.f5, press: .icon, latched: [], at: 20.9)); mac.take(caps.touchUp(.f5, at: 20.9))
    } else {
        mac.take(caps.touchUp(.f5, at: 20.9)); mac.take(caps.activated(.f5, press: .icon, latched: [], at: 20.95))
    }
    check(mac.posted == ["96↓", "96↑"] && caps.down.isEmpty, "the lift lets it go and presses nothing else (its action \(actionFirst ? "before" : "after") its end): \(mac.posted)")
}
// A hold that presses the icon (Standard Function Keys): once, then nothing at the lift.
do {
    var caps = FunctionCaps(), mac = Mac()
    let touch = caps.touchDown(.f10)
    mac.take(caps.holdElapsed(.f10, touch: touch, press: .icon, latched: []) ?? [])
    check(mac.posted == ["mute"] && caps.down.isEmpty, "a hold on the icon: one press at once: \(mac.posted)")
    mac.take(caps.touchUp(.f10, at: 5)); mac.take(caps.activated(.f10, press: .key, latched: [], at: 5.02))
    check(mac.posted == ["mute"], "and no F10 at the lift: \(mac.posted)")
}
// The row slides from under the finger: the press ends with no action, before the hold or after it.
do {
    var caps = FunctionCaps(), mac = Mac()
    let first = caps.touchDown(.f1)
    mac.take(caps.touchUp(.f1, at: 1.2))
    check(mac.posted.isEmpty && caps.holdElapsed(.f1, touch: first, press: .key, latched: []) == nil, "a slide that starts on F1 presses nothing, its timer too late")
    let second = caps.touchDown(.f1)
    check(caps.holdElapsed(.f1, touch: first, press: .key, latched: []) == nil, "an older touch's timer never holds the next one's")
    mac.take(caps.holdElapsed(.f1, touch: second, press: .key, latched: []) ?? [])
    mac.take(caps.touchUp(.f1, at: 3))
    check(mac.posted == ["122↓", "122↑"], "a slide after a hold lets the key go: \(mac.posted)")
    // Its action never came; the next tap, long after, is a tap.
    _ = caps.touchDown(.f1)
    mac.take(caps.touchUp(.f1, at: 9)); mac.take(caps.activated(.f1, press: .icon, latched: [], at: 9.01))
    check(mac.posted.last == "brightnessDown", "the next tap is a tap: \(mac.posted)")
}
// VoiceOver, and a cap where a long press is a look: the action alone, a tap, long after any touch.
do {
    var caps = FunctionCaps()
    check(posted(caps.activated(.f4, press: .icon, latched: [], at: 1)) == ["spotlight"], "no touch: the tap")
    let touch = caps.touchDown(.f4)
    _ = caps.holdElapsed(.f4, touch: touch, press: .key, latched: [])
    _ = caps.touchUp(.f4, at: 2)
    check(posted(caps.activated(.f4, press: .icon, latched: [], at: 2 + HeldCap.actionWindow + 0.1)) == ["spotlight"], "an action well after a hold is no lift of it")
}
// Two fingers: F7 held, F11 tapped meanwhile.
do {
    var caps = FunctionCaps(), mac = Mac()
    let seven = caps.touchDown(.f7)
    mac.take(caps.holdElapsed(.f7, touch: seven, press: .key, latched: []) ?? [])
    _ = caps.touchDown(.f11)
    mac.take(caps.touchUp(.f11, at: 1)); mac.take(caps.activated(.f11, press: .icon, latched: [], at: 1))
    check(mac.posted == ["98↓", "volumeDown"] && mac.macKeysDown == [98], "F7 stays down under one finger while the other taps F11: \(mac.posted)")
    mac.take(caps.touchUp(.f7, at: 2))
    check(mac.macKeysDown.isEmpty, "and comes up with its own")
}
// The row goes: every F key held comes up, with the modifiers it went down with, and a late timer holds nothing.
do {
    var caps = FunctionCaps(), mac = Mac()
    let two = caps.touchDown(.f2), nine = caps.touchDown(.f9), ten = caps.touchDown(.f10)
    mac.take(caps.holdElapsed(.f9, touch: nine, press: .key, latched: .command) ?? [])
    mac.take(caps.holdElapsed(.f2, touch: two, press: .key, latched: []) ?? [])
    mac.take(caps.releaseAll())
    check(mac.macKeysDown.isEmpty && caps.down.isEmpty, "a row that goes lets go of all it holds: \(mac.posted)")
    check(caps.holdElapsed(.f10, touch: ten, press: .key, latched: []) == nil, "and nothing holds after")
    check(caps.releaseAll().isEmpty, "twice is once")
}
// What spends the latch.
do {
    var caps = FunctionCaps()
    let touch = caps.touchDown(.f6)
    let held = caps.holdElapsed(.f6, touch: touch, press: .key, latched: .control) ?? []
    check(FunctionCaps.spendsLatch(held), "a hold's key down spends what is latched")
    check(!FunctionCaps.spendsLatch(caps.touchUp(.f6, at: 1)), "its up does not")
    check(FunctionCaps.spendsLatch(FunctionCaps.press(.f6, .icon, latched: [])), "an icon's press does")
    check(!FunctionCaps.spendsLatch([]), "nothing does not")
}

// MARK: The words

check(F.f5.label(tap: .icon) == "Dictation on the Mac, F5" && F.f5.label(tap: .key) == "F5, Dictation on the Mac", "VoiceOver hears first what a tap does")
check(F.f5.otherAction(.key) == "Press F5" && F.f12.otherAction(.icon) == "Press Volume up", "the other one as the cap's action")
check(F.Copy.title == "Function Keys" && F.Copy.standardTitle == "Standard Function Keys", "the switches' names")
let adds = "Adds F1 to F12 to the key row, with a Mac keyboard’s icons. Swipe the row to reach them."
check(F.Copy.footnote(on: false, macTakes: true, standard: false, mac: "Studio") == adds
      && F.Copy.footnote(on: false, macTakes: false, standard: true, mac: "Studio") == adds, "off: what it adds")
check(F.Copy.footnote(on: true, macTakes: true, standard: false, mac: "Studio") == adds + " A tap does what the icon shows. Touch and hold for the F key itself.", "on: a tap and a hold")
check(F.Copy.footnote(on: true, macTakes: true, standard: true, mac: "Studio") == adds + " A tap presses the F key itself. Touch and hold for what the icon shows.", "the other way round")
check(F.Copy.footnote(on: true, macTakes: false, standard: false, mac: "Studio") == adds + " They press the plain F keys until you update Sill on Studio.", "an older Mac")

// MARK: Random sessions of fingers

// Fingers land, stay past the hold or not, slide off or lift with their action before or after the press's end; the latch
// changes; the row goes now and then. Every finger that lifts on its cap makes exactly one press, the tap's or the hold's;
// nothing stays down on the Mac.
struct Rng {
    var s: UInt64
    mutating func below(_ n: Int) -> Int {
        s &+= 0x9E37_79B9_7F4A_7C15
        var z = s
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9; z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return Int((z ^ (z >> 31)) % UInt64(n))
    }
}
var rng = Rng(s: 297)
let latches: [KeyModifiers] = [[], [], [], .command, .shift, [.shift, .option], .control]
var bad: [String: Int] = [:], taps = 0, holds = 0, slides = 0
for _ in 0..<20_000 {
    var caps = FunctionCaps(), mac = Mac(), t = 100.0
    let standard = rng.below(2) == 0, p = F.presses(macTakes: true, standard: standard)
    var fingers: [(key: F, touch: Int, held: Bool, latched: KeyModifiers)] = []
    for _ in 0..<(1 + rng.below(8)) {
        t += 0.05 + Double(rng.below(100)) / 100
        let latched = latches[rng.below(latches.count)]
        switch rng.below(5) {
        case 0, 1:
            let key = F.allCases[rng.below(12)]
            guard !fingers.contains(where: { $0.key == key }) else { continue }
            fingers.append((key, caps.touchDown(key), false, []))
        case 2:
            guard !fingers.isEmpty else { continue }
            let i = rng.below(fingers.count)
            let before = mac.posted.count
            mac.take(caps.holdElapsed(fingers[i].key, touch: fingers[i].touch, press: p.hold!, latched: latched) ?? [])
            if fingers[i].held { if mac.posted.count != before { bad["a second hold of one touch", default: 0] += 1 } }
            else { fingers[i].held = true; fingers[i].latched = latched; if mac.posted.count == before { bad["a hold sent nothing", default: 0] += 1 } }
        case 3:
            guard !fingers.isEmpty else { continue }
            let f = fingers.remove(at: rng.below(fingers.count))
            let before = mac.posted.count
            var sent: [InputEvent] = []
            if rng.below(2) == 0 {
                sent += caps.activated(f.key, press: p.tap, latched: latched, at: t); sent += caps.touchUp(f.key, at: t)
            } else {
                sent += caps.touchUp(f.key, at: t); sent += caps.activated(f.key, press: p.tap, latched: latched, at: t + 0.02)
            }
            mac.take(sent)
            let now = Array(mac.posted[before...])
            if f.held {
                holds += 1
                let want: [String] = p.hold == .key ? { var m = Mac(); m.take(KeyChord.down(f.key.usage, with: f.latched)); let n = m.posted.count; m.take(KeyChord.up(f.key.usage, with: f.latched)); return Array(m.posted[n...]) }() : []
                // Another cap held with the same modifier keeps that modifier's key: only the F key's own up is certain then.
                if p.hold == .key, !now.contains("\(codes[f.key.rawValue - 1])↑") { bad["a held key not let go at the lift", default: 0] += 1 }
                if fingers.allSatisfy({ !$0.held }), now != want { bad["a lift after a hold: \(now), want \(want)", default: 0] += 1 }
            } else {
                taps += 1
                let own = now.filter { $0.hasPrefix(f.key.special.rawValue) || $0 == "\(codes[f.key.rawValue - 1])↓" }
                if own.count != 1 { bad["a tap made \(own.count) presses", default: 0] += 1 }
                if own.first?.hasPrefix(f.key.special.rawValue) != (p.tap == .icon) { bad["a tap pressed the other one", default: 0] += 1 }
            }
        default:
            guard !fingers.isEmpty else { continue }
            let f = fingers.remove(at: rng.below(fingers.count))
            let before = mac.posted.count
            mac.take(caps.touchUp(f.key, at: t))
            slides += 1
            if !f.held, mac.posted.count != before { bad["a slide off a cap pressed something", default: 0] += 1 }
        }
    }
    mac.take(caps.releaseAll())
    if !mac.macKeysDown.isEmpty { bad["left down on the Mac", default: 0] += 1 }
    if !mac.keys.down.isEmpty { bad["left down by the Mac's count", default: 0] += 1 }
}
for (what, n) in bad.sorted(by: { $0.key < $1.key }).prefix(12) { check(false, "\(what) (\(n) times)") }
check(taps > 5_000 && holds > 1_000 && slides > 5_000, "20,000 sessions: \(taps) taps, \(holds) holds, \(slides) slides")

print("function-keys: \(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
