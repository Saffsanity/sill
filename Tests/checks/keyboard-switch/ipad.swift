import Foundation

// An iPad with a hardware keyboard, for Tests/checks/keyboard-switch and Scripts/keyboard-check/live.py: iPadOS's text
// system as a device has been seen to behave (what it types, how late, and how late it says that the keyboard changed), and
// the stream's input view, whose own rules (HardwareKeyMap, KeyTyping, KeyboardSwitchWait, ForwardedKeys, TextComposition,
// InputSourceFollow) are called where InputOverlayView calls them. Time is simulated: `run` plays the keys pressed and gives
// what went to the Mac, and when.

let uCaps: UInt16 = 0x39, uSpace: UInt16 = 0x2C, uDelete: UInt16 = 0x2A, uReturn: UInt16 = 0x28, uMinus: UInt16 = 0x2D
let uCtrl: UInt16 = 0xE0, uShift: UInt16 = 0xE1
/// A letter key by its letter on a US keyboard, whose places every keyboard here has.
func key(_ letter: Character) -> UInt16 { UInt16(letter.asciiValue! - 97) + 0x04 }
let flagOf: [UInt16: UInt64] = [0xE0: TextInputRules.control, 0xE1: TextInputRules.shift, 0xE2: TextInputRules.option, 0xE3: TextInputRules.command,
                                0xE4: TextInputRules.control, 0xE5: TextInputRules.shift, 0xE6: TextInputRules.option, 0xE7: TextInputRules.command]

struct IPad {
    // The person's: the Caps Lock row, the keyboards set up, iPadOS's "Caps Lock to switch to and from Latin".
    var use = CapsLockUse.standard
    var keyboards = ["en-US", "zh-Hant"]
    var capsLockSwitches = false
    /// What the Mac's window list says.
    var mac = HardwareKeyMap.Mac(takesInputSource: true, capsLockSwitches: false)
    /// False: the wait as pull request #534 had it, which only iPadOS's word or its limit ends.
    var evidence = true

    // iPadOS.
    /// What `textInputMode` says, and the keyboard the text system has, which is the new one from the switch's press on.
    var selected: String, real: String
    /// Its Caps Lock: capitals.
    var capitals = false
    /// How long the text system takes with a key, in seconds; and iPadOS to say that the keyboard changed. (Two lines: in one
    /// `var`, Swift 6.4 with -O gave both the first one's closure.)
    var lag: () -> Double = { 0.02 }
    var word: () -> Double = { 1.0 }
    /// Whether UIKit still has the keyboard before the switch for a key's characters.
    var charactersLate: () -> Bool = { false }

    // The input view.
    private var map = HardwareKeyMap(), forwarded = ForwardedKeys(), wait = KeyboardSwitchWait()
    private var follow = InputSourceFollow(), composition = TextComposition()

    /// What went to the Mac.
    private(set) var sent: [(at: Double, event: InputEvent)] = []
    /// The keys down in the text system: each must come up there too.
    private(set) var textDown: [UInt16] = []
    /// What each key pressed ought to type, by the keyboard the text system had at its press.
    private(set) var meant = ""

    private enum Happening {
        case key(UInt16, down: Bool)
        /// The text system deals with a key: it types `text`, or composes it first (`marks`).
        case types(UInt16, String, marks: Bool)
        case deletes(UInt16)
        /// iPadOS repeats the key by itself, if it is still held: the press with this number.
        case repeats(UInt16, String, press: Int)
        /// It has dealt with a Caps Lock that switches.
        case capsLockDealtWith
        case says(String)
    }
    private var queue: [(at: Double, order: Int, what: Happening)] = [], order = 0
    private var held: [UInt16] = [], busyUntil = 0.0
    /// The last key pressed but a modifier's, the one iPadOS repeats: which, and the how manieth press it was.
    private var last: UInt16 = 0, presses = 0, repeating = 0
    /// UIKit has capitals on for a Caps Lock that switches until the text system has dealt with it.
    private var passing = false

    init(_ selected: String) { self.selected = selected; real = selected; follow.took(selected, at: -10) }

    /// Plays `keys` (seconds, usage, down) and whatever comes of them, up to `end`.
    mutating func run(_ keys: [(Double, UInt16, Bool)], until end: Double) {
        for (at, usage, down) in keys { put(at, .key(usage, down: down)) }
        while let i = queue.indices.min(by: { (queue[$0].at, queue[$0].order) < (queue[$1].at, queue[$1].order) }), queue[i].at <= end {
            let (now, _, what) = queue.remove(at: i)
            switch what {
            case .key(let usage, down: true): press(usage, now)
            case .key(let usage, down: false): release(usage, now)
            case .types(let usage, let text, let marks):
                if marks { compose("ㄨ") }
                insertText(text, now)
                startRepeating(usage, text, now)
            case .deletes(let usage):
                if evidence { wait.dealt(composes: false) }
                out(composition.deleteBackward(), now)
                startRepeating(usage, "", now)
            case .repeats(let usage, let text, let press):
                guard held.contains(usage), textDown.contains(usage), press == presses else { break }
                // It comes a moment later, as a key does: after the key's own release, at times.
                if usage == uDelete { put(now + lag(), .deletes(usage)) } else if types(again: usage, text) { put(now + lag(), .types(usage, text, marks: false)) }
                put(now + 0.1, .repeats(usage, text, press: press))
            case .capsLockDealtWith: passing = false
            case .says(let language):
                selected = language
                followSwitch(language, now)
                wait.changed()
            }
        }
    }
    private mutating func put(_ at: Double, _ what: Happening) { order += 1; queue.append((at, order, what)) }
    private mutating func startRepeating(_ usage: UInt16, _ text: String, _ now: Double) {
        guard held.contains(usage), last == usage, repeating != presses else { return }
        repeating = presses
        put(now + 0.4, .repeats(usage, text, press: presses))
    }

    /// iPadOS repeats Space itself; a letter with accents it types again while it is held and no letter stands before the
    /// caret, or shows them (-[_UIKeyboardStateManager handleKeyEvent:executionContext:], iOS 27.1); any other it types once.
    private func types(again usage: UInt16, _ text: String) -> Bool {
        usage == uSpace || (KeyTyping.typesOnMac(real) && "aceinosuyz".contains(text.lowercased()) && composition.sent.isEmpty)
    }

    // MARK: iPadOS's text system

    static func types(_ usage: UInt16, on keyboard: String, shift: Bool, capitals: Bool) -> (text: String, marks: Bool) {
        switch usage {
        case uSpace: return (" ", false)
        case uReturn: return ("\n", false)
        case uMinus: return (shift ? "_" : "-", false)
        case 0x1E...0x26: return (String(usage - 0x1D), false)
        case 0x04...0x1D:
            let latin = String(UnicodeScalar(UInt8(usage - 0x04) + 97)), upper = shift || capitals
            if KeyTyping.typesOnMac(keyboard) || KeyTyping.composesLatin(keyboard) { return (upper ? latin.uppercased() : latin, false) }
            if keyboard.hasPrefix("ru") {
                let letter = String(UnicodeScalar(UInt32(usage - 0x04) + 0x430)!)
                return (upper ? letter.uppercased() : letter, false)
            }
            return capitals ? (latin.uppercased(), false) : ("字", true)       // Chinese: composed, and typed as it is with capitals on
        default: return ("", false)
        }
    }

    /// A key the view handed on.
    private mutating func give(_ usage: UInt16, flags: UInt64, _ now: Double) {
        textDown.append(usage)
        busyUntil = max(busyUntil, now + lag())
        if usage == uCaps, flags & (TextInputRules.shift | TextInputRules.control | TextInputRules.option | TextInputRules.command) == 0 {
            if switchesByCapsLock {
                put(busyUntil, .capsLockDealtWith)
                switched(to: keyboards.first { KeyTyping.typesOnMac($0) != KeyTyping.typesOnMac(real) }!, now)
            }
        } else if usage == uSpace, flags & TextInputRules.control != 0 {
            if Set(keyboards).count > 1 { switched(to: keyboards[(keyboards.firstIndex(of: real)! + 1) % keyboards.count], now) }
        } else if usage == uDelete {
            put(busyUntil, .deletes(usage))
        } else {
            let (text, marks) = Self.types(usage, on: real, shift: flags & TextInputRules.shift != 0, capitals: capitals)
            if !text.isEmpty { put(busyUntil, .types(usage, text, marks: marks)) }
        }
    }
    private var switchesByCapsLock: Bool { capsLockSwitches && keyboards.contains(where: KeyTyping.typesOnMac) && !keyboards.allSatisfy(KeyTyping.typesOnMac) }
    private mutating func switched(to language: String, _ now: Double) {
        real = language
        queue.removeAll { if case .says = $0.what { return true } else { return false } }     // its list of keyboards stays up
        put(now + word(), .says(language))
    }

    // MARK: The keyboard, as UIKit gives its keys to the input view

    private mutating func press(_ usage: UInt16, _ now: Double) {
        // iPadOS's event server: Caps Lock turns capitals, but not where it switches keyboards. UIKit's own state turns
        // either way, and back once its text system has dealt with the press.
        if usage == uCaps { if switchesByCapsLock { passing = true } else { capitals.toggle() } } else { held.append(usage) }
        let flags = held.reduce(capitals || passing ? TextInputRules.capsLock : 0) { $0 | (flagOf[$1] ?? 0) }
        if flagOf[usage] == nil, usage != uCaps, flags & (TextInputRules.control | TextInputRules.option | TextInputRules.command) == 0 {
            meant += usage == uDelete ? "⌫" : Self.types(usage, on: macTypesAll ? "en" : real, shift: flags & TextInputRules.shift != 0,
                                                         capitals: capitals && !macTypesAll && use != .hyper).text
        }
        if flagOf[usage] == nil { last = usage; presses += 1 }
        pressesBegan(usage, flags: flags, now)
    }
    private mutating func release(_ usage: UInt16, _ now: Double) {
        held.removeAll { $0 == usage }
        // InputOverlayView.forward, a key coming up.
        guard let key = mapped(map.released(usage, at: now), now) else { return }
        let shared = evidence && wait.released(key.usage, at: now)
        if case .send(let up) = forwarded.released(key.usage) { send(up, now); if !shared { return } }
        textDown.removeAll { $0 == usage }
    }

    // MARK: InputOverlayView

    private var macTypesAll: Bool { HardwareKeyMap.macTypesAll(use, mac: mac) }
    private func typing(_ now: Double) -> KeyTyping {
        KeyTyping.of(inputMode: macTypesAll || (evidence && wait.inLatin(at: now)) ? "en" : selected, keyboards: keyboards, composing: composition.isComposing,
                     latched: false, macRepeats: true, switching: !macTypesAll && wait.waiting(at: now))
    }
    private mutating func mapped(_ change: HardwareKeyMap.Change, _ now: Double) -> HardwareKeyMap.Change.Key? {
        if change.switchesMac { send(.inputSource(language: nil), now) }
        if let on = change.hyper { forwarded.hyper(HardwareKeyMap.hyper, down: on).forEach { send($0, now) } }
        return change.key
    }
    private mutating func pressesBegan(_ usage: UInt16, flags: UInt64, _ now: Double) {
        if evidence { wait.key(usage, modifiers: flags, at: now) }
        let who = typing(now)
        if who == .composing { give(usage, flags: flags, now); return }
        let role = HardwareKeyMap.role(use, mac: mac, macTypes: who == .keys,
                                       deviceSwitches: KeyboardSwitchWait.maySwitch(usage: uCaps, modifiers: 0, keyboards: keyboards))
        guard let key = mapped(map.pressed(usage, modifiers: flags, at: now, option: .off, role: { role }), now) else { return }
        if !macTypesAll, TextInputRules.isKeyboardSwitch(usage: key.usage, modifiers: key.modifiers, keyboards: keyboards) {
            wait.pressed(at: now, capsLock: false)
            forwarded.keyboardSwitch().forEach { send($0, now) }
            give(usage, flags: flags, now)
            return
        }
        if !macTypesAll, KeyboardSwitchWait.maySwitch(usage: key.usage, modifiers: key.modifiers, keyboards: keyboards) {
            wait.pressed(at: now, capsLock: key.usage == uCaps)
        }
        switch forwarded.pressed(key.usage, modifiers: key.modifiers, at: now, typing: who, macHasISOKeys: true, macHasLanguageKeys: true) {
        case .send(let down): forget(now); send(down, now)
        case .text:
            if evidence, wait.waiting(at: now) {
                // UIKey.characters: what the key says on the keyboard UIKit has, a Zhuyin letter on the Chinese one.
                let says = Self.types(usage, on: charactersLate() ? selected : real, shift: flags & TextInputRules.shift != 0, capitals: flags & TextInputRules.capsLock != 0)
                wait.gave(key.usage, characters: says.marks ? "ㄣ" : says.text, modifiers: key.modifiers, at: now, keyboards: keyboards)
            }
            give(usage, flags: flags, now)
        case .swallow: break
        }
    }
    private mutating func compose(_ text: String) {
        if evidence { wait.dealt(composes: true) }
        _ = composition.setMarked(text, selected: NSRange(location: 1, length: 0))
    }
    private mutating func insertText(_ text: String, _ now: Double) {
        if evidence, !composition.isComposing, composition.selection == nil, composition.retype.isEmpty {
            let known = wait.latin
            let what = wait.typed(text, at: now)
            if wait.latin, !known, !KeyTyping.typesOnMac(selected) { followSwitch(keyboards.first(where: KeyTyping.typesOnMac), now) }
            if what != .text {
                _ = composition.insert(text)
                forget(now)
                if case .key(let usage) = what, case .send(let down) = forwarded.pressed(usage, modifiers: 0, at: now, typing: .keys) { send(down, now) }
                return
            }
        }
        out(composition.insert(text), now)
    }
    private mutating func followSwitch(_ language: String?, _ now: Double) {
        guard let language = follow.changed(to: language, at: now, pressed: wait.recent(at: now), hardware: true), use.macFollows, mac.takesInputSource else { return }
        send(.inputSource(language: language), now)
    }
    private mutating func forget(_ now: Double) { out(composition.forget(), now) }
    private mutating func out(_ outputs: [TextComposition.Output], _ now: Double) {
        for output in outputs {
            switch output {
            case .text(let text): send(.text(text), now)
            case .backspaces(let n): for _ in 0..<n { send(.text("\u{8}"), now) }
            }
        }
    }
    private mutating func send(_ event: InputEvent, _ now: Double) { sent.append((now, event)) }
}
