import AppKit
import CoreGraphics
import Foundation
import IOKit.hidsystem

// SpecialKeys and SpecialKey (issue #297): what a device's press of the function row's icons becomes on the Mac. The names of
// the wire; each key's code against the events CoreGraphics makes and each button's number against ev_keymap.h's (events are
// made here and read back, never posted); the flags of the down and the up. Compiled by ../module.py, -package-name sill.

var failures = 0, checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}
let fn = KeyEventFlags.fn
let shift = KeyStrokes.shift, control = KeyStrokes.control, option = KeyStrokes.option, command = KeyStrokes.command

// MARK: The wire

let names = ["brightnessDown", "brightnessUp", "missionControl", "spotlight", "dictation", "doNotDisturb",
             "rewind", "playPause", "fastForward", "mute", "volumeDown", "volumeUp"]
check(SpecialKey.allCases.map(\.rawValue) == names, "the twelve names, F1's to F12's, as they went out first: \(SpecialKey.allCases.map(\.rawValue))")
check(SpecialKey(rawValue: "eject") == nil, "a name this Mac does not know is none of them")
check(SpecialKey.generation == 1 && SpecialKey.macTakes(1) && SpecialKey.macTakes(2) && !SpecialKey.macTakes(0) && !SpecialKey.macTakes(nil),
      "a Mac takes them at 1 or more, never at nothing (a Mac before them)")
check(["spotlight", "missionControl", "dictation"].allSatisfy { SpecialKey(rawValue: $0) != nil },
      "the three that take the typing elsewhere (TextInputRules.movesCaret) are named as here")

// MARK: What each is on the Mac

let keys: [SpecialKey: UInt16] = [.brightnessDown: 145, .brightnessUp: 144, .missionControl: 160, .spotlight: 177, .dictation: 176, .doNotDisturb: 178]
let buttons: [SpecialKey: Int32] = [.rewind: NX_KEYTYPE_REWIND, .playPause: NX_KEYTYPE_PLAY, .fastForward: NX_KEYTYPE_FAST,
                                    .mute: NX_KEYTYPE_MUTE, .volumeDown: NX_KEYTYPE_SOUND_DOWN, .volumeUp: NX_KEYTYPE_SOUND_UP]
check(keys.count + buttons.count == SpecialKey.allCases.count, "six keys and six buttons")
let source = CGEventSource(stateID: .privateState)
for key in SpecialKey.allCases {
    switch SpecialKeys.way(key) {
    case .key(let code):
        check(keys[key] == code, "\(key): key \(code)")
        // An Apple keyboard's event for it has fn, and so has the one CoreGraphics makes: it is a key of the function row.
        if let made = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: true) {
            check(made.type == .keyDown && made.flags.rawValue & (fn | KeyEventFlags.numericPad) == fn, "\(key): CoreGraphics makes key \(code) with fn alone")
        }
        check(!KeyStrokes.virtualKeys.values.contains(code), "\(key): key \(code) is no key a device's keyboard sends")
    case .button(let type):
        check(buttons[key].map(Int.init) == type, "\(key): button \(type), ev_keymap.h's")
    }
}
check(GestureChords.defaults[108].map { SpecialKeys.way(.missionControl) == .key($0.keyCode) && $0.modifiers == fn } == true,
      "Mission Control's key is the one the trackpad gestures post (shortcut 108, stored with fn)")

// MARK: The buttons' event

for type in [0, 1, 7, 16, 19, 20] {
    for down in [true, false] {
        let b = SpecialKeys.Button(type: type, down: down, flags: shift | option)
        check(b.data1 == type * 65536 + (down ? 0xA00 : 0xB00), "button \(type) \(down): data1 \(String(b.data1, radix: 16))")
        check(SpecialKeys.Button.read(data1: b.data1) == (type, down), "button \(type) \(down): read back")
        check(b.eventFlags == shift | option | (down ? 0xA00 : 0xB00), "button \(type) \(down): the modifiers and the state beside them")
        let event = NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(b.eventFlags)),
                                       timestamp: 0, windowNumber: 0, context: nil, subtype: SpecialKeys.Button.subtype, data1: b.data1, data2: -1)
        guard let cg = event?.cgEvent, let back = NSEvent(cgEvent: cg) else { check(false, "button \(type): no event"); continue }
        check(back.type == .systemDefined && Int32(back.subtype.rawValue) == NX_SUBTYPE_AUX_CONTROL_BUTTONS && back.data1 == b.data1,
              "button \(type) \(down): the event a program hears: \(back.subtype.rawValue), \(String(back.data1, radix: 16))")
        check(cg.flags.rawValue & (shift | control | option | command) == shift | option, "button \(type) \(down): with ⇧⌥")
    }
}

// MARK: One press, with every set of modifiers said and held

let four = [shift, control, option, command]
func sets() -> [UInt64] { (0..<16).map { n in four.enumerated().reduce(0) { n >> $1.offset & 1 == 1 ? $0 | $1.element : $0 } } }
for key in SpecialKey.allCases {
    for said in sets() {
        for held in sets() {
            // The device's bits are UIKeyModifierFlags', at CGEventFlags' places; Caps Lock and the numeric pad ride along.
            let device = said | KeyStrokes.capsLock | 1 << 21
            switch SpecialKeys.press(key, modifiers: device, held: held) {
            case .keys(let strokes):
                guard case .key(let code) = SpecialKeys.way(key) else { check(false, "\(key): a key's events for a button"); continue }
                check(strokes == [KeyStroke(virtualKey: code, down: true, flags: said | held | fn), KeyStroke(virtualKey: code, down: false, flags: held)],
                      "\(key) with \(KeyStrokes.names(said)), \(KeyStrokes.names(held)) held: \(strokes)")
            case .buttons(let b):
                guard case .button(let type) = SpecialKeys.way(key) else { check(false, "\(key): a button's events for a key"); continue }
                check(b == [SpecialKeys.Button(type: type, down: true, flags: said | held), SpecialKeys.Button(type: type, down: false, flags: held)],
                      "\(key) with \(KeyStrokes.names(said)), \(KeyStrokes.names(held)) held: \(b)")
            }
        }
    }
}
// Through KeyEventFlags, as InputInjector posts them: fn on the down, nothing of the press left after its up.
do {
    var flags = KeyEventFlags()
    guard case .keys(let strokes) = SpecialKeys.press(.spotlight, modifiers: 0, held: 0) else { fatalError() }
    check(strokes.map { flags.posting($0) } == [fn, 0], "Spotlight's key: fn, then nothing")
    _ = flags.posting(KeyStroke(virtualKey: 55, down: true, flags: command))          // ⌘'s own key down first, as a device sends it
    guard case .keys(let chord) = SpecialKeys.press(.missionControl, modifiers: command, held: command) else { fatalError() }
    check(chord.map { flags.posting($0) } == [fn | command | 8, command | 8], "⌘ with Mission Control: left ⌘ and fn, then left ⌘ alone")
}

// MARK: Who has to be in front

check(SpecialKey.allCases.filter(SpecialKeys.needsFocus) == [.dictation], "dictation writes into the app in front; the rest are macOS's own")

print("special-keys: \(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
