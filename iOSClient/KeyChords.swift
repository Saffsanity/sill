import Foundation
import StreamProtocol

// The keys this device sends for a shortcut: the Spotlight key's ⌘Space, the clipboard's ⌘V after a
// Paste (paste right away), the portrait key row's keys with whatever is latched (held down from the
// touch to the release: `HeldCap`), a latched ⌘, ⌃ or ⌥ on the software keyboard (a latched shift with
// its return, tab, digits, marks and space too: `RowTyping`), the modifiers the portrait trackpad holds down around a click or a drag, and a
// hardware keyboard's keys (Esc also through a key command, and on a Mac running the iPad app the ⌘
// shortcuts too, #129, each sent once whichever channel UIKit uses; the letters, digits and the rest too
// while the Mac types them: `KeyTyping`). One place, so each goes out the way a keyboard sends it: a
// shortcut's modifiers pressed with their own keys around it, and every key's up after its down
// (2026-09-27, the stuck command after Spotlight). A shortcut sent as one key down and up carrying its
// modifiers left them set on every Mac from before that fix, which posted the up as it came, and the
// next click there was a ⌘-click.
//
// Pure: Foundation, StreamProtocol and TextComposition.swift's KeyTyping only, checked with swiftc beside
// the host's KeyStrokes (Tests/checks/key-strokes), which is what the Mac makes of these events.

/// The modifier bits an `InputEvent.key` carries: `UIKeyModifierFlags` raw values, which sit at the
/// same bit positions as the `CGEventFlags` the host posts with, so they travel unchanged.
struct KeyModifiers: OptionSet {
    let rawValue: UInt64

    static let shift   = KeyModifiers(rawValue: 1 << 17)
    static let control = KeyModifiers(rawValue: 1 << 18)
    static let option  = KeyModifiers(rawValue: 1 << 19)
    static let command = KeyModifiers(rawValue: 1 << 20)
    /// Caps Lock on (UIKeyModifierFlags.alphaShift): a state of the keyboard, never a key the device
    /// holds down for the Mac.
    static let capsLock = KeyModifiers(rawValue: 1 << 16)

    /// The three that make shortcuts instead of characters. Shift is not one of them: it changes
    /// which character the keyboard produces, which the text path already handles.
    static let shortcutMakers: KeyModifiers = [.control, .option, .command]

    /// Each latched modifier as its own key: the HID usage to press, and the bit it contributes.
    /// A pointer event has no modifier field, so a modified click has to hold these down around it.
    var keys: [(usage: UInt16, flag: KeyModifiers)] {
        var out: [(usage: UInt16, flag: KeyModifiers)] = []
        if contains(.control) { out.append((0xE0, .control)) }
        if contains(.shift)   { out.append((0xE1, .shift)) }
        if contains(.option)  { out.append((0xE2, .option)) }
        if contains(.command) { out.append((0xE3, .command)) }
        return out
    }

    /// The modifier a key is (a HID usage: left and right control, shift, option and command, 0xE0 to
    /// 0xE7), or nil for any other key.
    static func flag(forKey usage: UInt16) -> KeyModifiers? {
        switch usage {
        case 0xE0, 0xE4: return .control
        case 0xE1, 0xE5: return .shift
        case 0xE2, 0xE6: return .option
        case 0xE3, 0xE7: return .command
        default: return nil
        }
    }
}

/// The key row's modifier caps (#268). A tap latches a modifier for the next key, character or click,
/// and that use spends it, as a sticky key does; with Hold to Lock Modifiers on (`switchKey`: Settings ›
/// This iPad › Keys, off unless turned on), a finger held on the cap for `holdSeconds` locks it instead
/// (`ModifierHold`), and a locked modifier stays on through every use until its cap is tapped again, so ⌘
/// then Z three times is three undos. `latched` is everything the key row, the keyboard and the pad send
/// with, locked or not (what every sender already reads); `locked` is the part of it a use does not spend,
/// always within `latched`. Nothing here is held down on the Mac: a modifier goes out around the key or
/// click that uses it (`KeyChord`), so a lock left on when the stream ends leaves no key down there. And
/// both ride a key, a character or a click only while a key row is on screen to show them (`carried`): on
/// the device's side, in full screen and under the laptop pose's Keyboard toggle nothing carries them, and
/// the row shows them again when it comes back.
enum ModifierLock {
    /// How long a finger stays on a modifier's cap before it locks ("about one second", #268).
    static let holdSeconds = 1.0

    /// Hold to Lock Modifiers, this device's switch (Settings › This iPad › Keys): off unless turned on
    /// (`defaultOn`). Off, a finger held on a modifier's cap is a tap, as before the lock, and VoiceOver
    /// offers no lock. The device's own preference, never sent to the Mac.
    static let switchKey = "Sill.holdToLockModifiers"
    static let defaultOn = false

    /// A tap on `flag`'s cap: a locked modifier is let go; any other latches, or unlatches.
    static func tapped(_ flag: KeyModifiers, latched: KeyModifiers, locked: KeyModifiers)
        -> (latched: KeyModifiers, locked: KeyModifiers) {
        if locked.contains(flag) { return (latched.subtracting(flag), locked.subtracting(flag)) }
        return (latched.symmetricDifference(flag), locked)
    }

    /// A finger has stayed on `flag`'s cap for `holdSeconds`: it is locked, latched or not, and a lock
    /// held again stays one.
    static func held(_ flag: KeyModifiers, latched: KeyModifiers, locked: KeyModifiers)
        -> (latched: KeyModifiers, locked: KeyModifiers) {
        (latched.union(flag), locked.union(flag))
    }

    /// What is latched once a key, character or click has used it: what is locked.
    static func spent(locked: KeyModifiers) -> KeyModifiers { locked }

    /// A key, a character or a click went out with `latched` (what its sender carried), `locked` of it
    /// locked: what is latched after it, or nil when the use spends nothing (all of it locked, or nothing
    /// carried), so the key row is not told. What the input view and the trackpad do after each use.
    static func used(latched: KeyModifiers, locked: KeyModifiers) -> KeyModifiers? {
        latched.subtracting(locked).isEmpty ? nil : spent(locked: locked)
    }

    /// Hold to Lock Modifiers turned off: every lock is let go, whole, as a tap on its cap lets it go;
    /// what is only latched stays latched for its one use.
    static func switchedOff(latched: KeyModifiers, locked: KeyModifiers) -> (latched: KeyModifiers, locked: KeyModifiers) {
        (latched.subtracting(locked), [])
    }

    /// Whether a key row is on screen to show what is latched and locked: in a layout held upright (the
    /// halves, a phone's; none on its side has a key row), its controls shown (full screen hides them),
    /// and its caps in view (`rowDisplaced`: the laptop pose's software keyboard has taken their place
    /// with no row of its own, only the Keyboard toggle, or nothing while a reading of the keyboard is on
    /// its way: DuoPosture.KeyboardStandIn without a `row`).
    static func keyRowOnScreen(upright: Bool, controlsHidden: Bool, rowDisplaced: Bool) -> Bool {
        upright && !controlsHidden && !rowDisplaced
    }

    /// What a key, a character or a click carries of `modifiers` (what is latched, or what of it is
    /// locked): all of it while a key row is on screen to show it, nothing while none is, where a lock or
    /// a latch would ride every key unseen (⌘ locked upright, the device turned on its side, and "quit"
    /// typed there would go out as ⌘Q; a hardware keyboard's too). Set aside, not forgotten: a use while
    /// none shows spends nothing, and the key row shows them again when it comes back, as a turn of the
    /// device always kept a latch for upright again (docs/iphone-portrait-plan.md, P6).
    static func carried(_ modifiers: KeyModifiers, keyRowOnScreen: Bool) -> KeyModifiers {
        keyRowOnScreen ? modifiers : []
    }

    /// The words: Settings › This iPad › Keys, and the caps' for VoiceOver.
    enum Copy {
        /// The group's heading, under This iPad.
        static let group = String(localized: "Keys")
        static let title = String(localized: "Hold to Lock Modifiers")
        /// Under the switch ("for a second": `holdSeconds`).
        static let footnote = String(localized: "Touch and hold ctrl, opt, cmd or shift for a second to keep it on for every key and click, until you tap it again. A locked key shows a lock.")
        /// A modifier's cap's accessibility action, with the switch on, while it is not locked: the lock
        /// for anyone who cannot hold a cap (VoiceOver, Switch Control, Voice Control), and at the
        /// accessibility text sizes on a phone, where a long press shows the cap large instead.
        static let lockAction = String(localized: "Lock until released")

        /// A modifier's cap as VoiceOver reads it, by its name ("Command"): locked, latched for its one use
        /// (never "held", which is the gesture that locks), or neither.
        static func capLabel(_ name: String, latched: Bool, locked: Bool) -> String {
            if locked { return String(localized: "\(name), locked. Tap to release.") }
            if latched { return String(localized: "\(name), on for the next key.") }
            return String(localized: "\(name), hold for the next key")
        }
    }
}

/// The key row's modifier caps under a finger, with Hold to Lock Modifiers on (#268): a finger that stays
/// on a cap `ModifierLock.holdSeconds` locks its modifier (the view's timer asks `holdElapsed` when the
/// time is up), and the cap's own action as that finger lifts is the end of the hold, not a tap, which
/// would let the lock go (`activated`). Each cap on its own, as two fingers on two caps are two touches:
/// ⌘ held until it locks while another finger taps ⇧ still ends as a hold, and a touch on ⇧ never stops
/// ⌘'s hold from locking. An action with no touch (VoiceOver, Switch Control, Voice Control, Full Keyboard
/// Access) is a tap. With the switch off no touch is told here, and every action is the tap it was before.
struct ModifierHold {
    /// A finger's press on a modifier's cap whose action has not come: which touch it is (the hold's timer
    /// names it), when the finger left (nil while it is still on the cap), and whether its hold locked.
    private struct Touch { var id: Int; var endedAt: Double?; var locked: Bool }
    private var touches: [UInt64: Touch] = [:]
    private var lastID = 0

    /// A finger landed on `flag`'s cap: the touch the hold's timer, started now, is for.
    mutating func touchDown(_ flag: KeyModifiers) -> Int {
        lastID += 1
        touches[flag.rawValue] = Touch(id: lastID, endedAt: nil, locked: false)
        return lastID
    }

    /// The hold's timer for touch `id` on `flag`'s cap is up: whether the modifier locks now, which it
    /// does once, and only while that finger is still on the cap.
    mutating func holdElapsed(_ flag: KeyModifiers, touch id: Int) -> Bool {
        guard var touch = touches[flag.rawValue], touch.id == id, touch.endedAt == nil, !touch.locked else { return false }
        touch.locked = true
        touches[flag.rawValue] = touch
        return true
    }

    /// The finger left `flag`'s cap at `time` (systemUptime): lifted, slid off or cancelled.
    mutating func touchUp(_ flag: KeyModifiers, at time: Double) {
        guard var touch = touches[flag.rawValue], touch.endedAt == nil else { return }
        touch.endedAt = time
        touches[flag.rawValue] = touch
    }

    /// `flag`'s cap's action at `time`: a tap (true: ModifierLock.tapped), or the end of a hold that locked
    /// it (false: nothing more), which its Button sends as the finger lifts, just before or just after the
    /// press ends (within `HeldCap.actionWindow`, as for esc, tab and the arrows).
    mutating func activated(_ flag: KeyModifiers, at time: Double) -> Bool {
        guard let touch = touches.removeValue(forKey: flag.rawValue) else { return true }
        return !(touch.locked && time - (touch.endedAt ?? time) <= HeldCap.actionWindow)
    }
}

/// Shift held on a hardware keyboard whose characters iPadOS types (`KeyTyping.text`: a Russian, Greek, Arabic, Chinese, Japanese
/// or Korean keyboard selected, a Mac from before key repeat, something latched on the key row). Its key then is the text
/// system's and never goes to the Mac, where a click has only the modifiers whose keys are down: so it goes down there
/// just before the button and up after it, and the click is a shift-click, as with ⌘, ⌃ and ⌥, whose keys always go. Where the Mac
/// types, Shift is down there already and nothing is added. Every click goes through here, the picture's and every trackpad's
/// (StreamClient.sendInput). Checked in Tests/checks/shift-click.
struct ShiftClick {
    /// The modifiers' own keys down on the Mac, by what this device sent: as KeyStrokes keeps them there, letting go of each that a
    /// later key does not say, and of all at typed text.
    private(set) var down: Set<UInt16> = []
    private var buttons: Set<PointerAction> = []
    private var pressed = false
    private static let key: UInt16 = 0xE1

    /// What goes before `event` and after it. `held`: whether a hardware keyboard's Shift is down (`Keys`).
    mutating func around(_ event: InputEvent, held: () -> Bool) -> (before: [InputEvent], after: [InputEvent]) {
        switch event {
        case .key(let usage, let isDown, let said):
            down = down.filter { $0 == usage || (KeyModifiers.flag(forKey: $0)?.rawValue ?? 0) & said != 0 }
            guard KeyModifiers.flag(forKey: usage) != nil else { break }
            if isDown { down.insert(usage) } else { down.remove(usage) }
        case .text, .combination:
            down = []
        case .pointer(.leftDown, _, _), .pointer(.rightDown, _, _):
            let first = buttons.isEmpty
            if case .pointer(let action, _, _) = event { buttons.insert(action) }
            guard first, !flags.contains(.shift), held() else { break }
            pressed = true
            return ([.key(hidUsage: Self.key, down: true, modifiers: flags.union(.shift).rawValue)], [])
        case .pointer(.leftUp, _, _), .pointer(.rightUp, _, _):
            if case .pointer(let action, _, _) = event { buttons.remove(action == .leftUp ? .leftDown : .rightDown) }
            guard buttons.isEmpty, pressed else { break }
            pressed = false
            guard down.contains(Self.key) else { break }
            down.remove(Self.key)
            return ([], [.key(hidUsage: Self.key, down: false, modifiers: flags.rawValue)])
        default: break
        }
        return ([], [])
    }

    private var flags: KeyModifiers { down.reduce(into: []) { $0.formUnion(KeyModifiers.flag(forKey: $1) ?? []) } }

    /// The hardware keyboard's two Shift keys, down or not, whoever has them: the input view tells it of every key it hears.
    struct Keys {
        private var down: Set<UInt16> = []
        var held: Bool { !down.isEmpty }

        mutating func heard(_ usage: UInt16, down isDown: Bool) {
            guard KeyModifiers.flag(forKey: usage) == .shift else { return }
            if isDown { down.insert(usage) } else { down.remove(usage) }
        }
        /// The input view hears no more keys (another field has the keyboard, the stream is gone): nor their release.
        mutating func letGo() { down = [] }
    }
}

enum KeyChord {
    /// One key with `modifiers`, as a keyboard sends it: each modifier's own key down, the key down
    /// and up carrying them all, each modifier's key up (`modifiersDown`, `modifiersUp`). With nothing
    /// latched, the key alone. `down` then `up`, at once.
    static func press(_ usage: UInt16, with modifiers: KeyModifiers) -> [InputEvent] {
        down(usage, with: modifiers) + up(usage, with: modifiers)
    }

    /// A key going down with `modifiers`, as a keyboard presses it: each modifier's own key down, then
    /// the key down carrying them all. A key held so is repeated by the Mac (KeyRepeat, on the host)
    /// until its `up`.
    static func down(_ usage: UInt16, with modifiers: KeyModifiers) -> [InputEvent] {
        modifiersDown(modifiers) + [.key(hidUsage: usage, down: true, modifiers: modifiers.rawValue)]
    }

    /// Its release: the key up still carrying `modifiers`, then their own keys up in reverse.
    static func up(_ usage: UInt16, with modifiers: KeyModifiers) -> [InputEvent] {
        [.key(hidUsage: usage, down: false, modifiers: modifiers.rawValue)] + modifiersUp(modifiers)
    }

    /// Spotlight on the Mac: exactly ⌘Space, ⌘'s own key down, Space down and up, ⌘ up.
    static let spotlight: [InputEvent] = press(0x2C, with: .command)

    /// Paste on the Mac (the clipboard's Paste right away, once the Mac has the text: ClipboardPolicy's
    /// `pastesOnReceipt`): exactly ⌘V, whatever is latched, wherever that Mac's layout has V.
    static let paste: [InputEvent] = combination(ClipboardPolicy.pasteKey, with: .command)

    /// A combination of a key and `modifiers` as a person means it: ⌘Z is Undo wherever a keyboard has Z, so one with ⌘, ⌃
    /// or ⌥ goes by its key's character and the Mac presses the key that has it on its own layout (`InputEvent.combination`;
    /// StreamClient sends an older Mac `usPress`). A key that types no character (an arrow, Escape, F5), or the same one on
    /// every layout (Space, Return), goes as itself. The same key with Shift is another character in the Mac's menus for
    /// these three: ⌘+, ⌘? and ⌘:.
    static func combination(_ usage: UInt16, with modifiers: KeyModifiers) -> [InputEvent] {
        guard let key = KeyCombination.usKeys.first(where: { $0.value == usage })?.key else { return press(usage, with: modifiers) }
        if modifiers.contains(.shift), let shifted = ["=": "+", "/": "?", ";": ":"][key] as Character? {
            return combination(typed: shifted, with: modifiers.subtracting(.shift)) ?? press(usage, with: modifiers)
        }
        return combination(typed: key, with: modifiers) ?? press(usage, with: modifiers)
    }

    /// The same for a character typed on this device while `modifiers` are latched on the key row; nil for one that is no
    /// US key's, and with none of ⌘, ⌃ and ⌥, where it is no combination.
    static func combination(typed character: Character, with modifiers: KeyModifiers) -> [InputEvent]? {
        guard !modifiers.isDisjoint(with: .shortcutMakers), let small = KeyCombination.read(String(character)), KeyCombination.usKey(small) != nil else { return nil }
        return [.combination(character: String(small), modifiers: modifiers.rawValue)]
    }

    /// What a Mac from before `InputEvent.combination` is sent for one: the key a US keyboard has the character on, as ever.
    static func usPress(_ character: String, with modifiers: KeyModifiers) -> [InputEvent] {
        guard let key = KeyCombination.read(character).flatMap(KeyCombination.usKey) else { return [] }
        return press(key.usage, with: key.shift ? modifiers.union(.shift) : modifiers)
    }

    /// Each of `modifiers`' own keys going down, in `KeyModifiers.keys`' order, each carrying the
    /// flags in force once it is down: what a shortcut and the trackpad's modified click or drag
    /// press first. `others`: what fingers hold down already (LaptopKeys), in force all along.
    static func modifiersDown(_ modifiers: KeyModifiers, over others: KeyModifiers = []) -> [InputEvent] {
        var held = others
        return modifiers.keys.map { key in
            held.insert(key.flag)
            return .key(hidUsage: key.usage, down: true, modifiers: held.rawValue)
        }
    }

    /// The same keys going up in the reverse order, each carrying the flags still in force after it:
    /// what the shortcut and the click or the drag release after.
    static func modifiersUp(_ modifiers: KeyModifiers, over others: KeyModifiers = []) -> [InputEvent] {
        var held = modifiers.union(others)
        return modifiers.keys.reversed().map { key in
            if !others.contains(key.flag) { held.remove(key.flag) }
            return .key(hidUsage: key.usage, down: false, modifiers: held.rawValue)
        }
    }
}

/// The portrait key row's esc, tab and arrows, held (#162): a cap's key goes down when a finger lands on
/// it and comes up when the finger lifts, slides off or is cancelled, so the Mac repeats it while it is
/// held, after its own Delay Until Repeat and at its Key Repeat Rate, as it repeats a key of its own
/// keyboard (KeyRepeat, on the host: an event Sill posts never repeats by itself). What is latched goes
/// down with it, its modifiers' own keys first (`KeyChord.down`), and is spent at the touch, so a
/// modifier latched while the cap is held waits for the next key (the caller spends the latch when a
/// key goes down with it: `spendsLatch`). One cap at a time, as the Mac repeats one key at a time: a
/// finger on a second cap lets the first come up first. The cap's own action, which its Button sends as
/// the finger lifts on it, sends nothing more, or the up of a press whose end was not told yet (so a
/// release the press's end missed still lets the key up); a cap activated with no touch (VoiceOver,
/// Switch Control, Voice Control, Full Keyboard Access) sends its whole press at once, as every cap did
/// before. The latching modifiers, the Keyboard cap and Spotlight are taps, as before.
///
/// One finger's tap is one press whatever order its action and its press are told in. In a row that slides
/// (`PhoneKeyStrip`) the scroll view keeps a touch back until it knows it is no slide, so a quick tap has lifted by
/// then: the Button sends its action first, and the press after it, begun and ended at once (a tap on Noah's iPhone
/// Duo sent ⌃→ twice, 2026-12-24). The action finds no touch and sends the whole press; the press told within
/// `latePress` of it is that same tap's and sends nothing, nor does its end. A finger held on a cap there goes down
/// once the scroll view lets it, and is held as anywhere else.
struct HeldCap {
    /// The cap whose key is down on the Mac, with the modifiers it went down with.
    private(set) var down: (usage: UInt16, modifiers: KeyModifiers)?
    /// A finger's press on a cap whose action has not come: when the finger left it (nil while it is
    /// still on it). The cap's action then, or within `actionWindow` of the finger leaving, is its own.
    private struct Touch { var endedAt: Double? }
    private var touches: [UInt16: Touch] = [:]
    /// How long after the finger leaves a cap its Button's action counts as the touch's own: SwiftUI
    /// sends it as the press ends, just before or just after.
    static let actionWindow = 0.5
    /// When each cap's action last sent a whole press, until that tap's own press is told late (once each).
    private var sentWhole: [UInt16: Double] = [:]
    /// How long after its action a quick tap's press may still be told: 1 to 3 ms on Noah's Duo, 37 ms where the
    /// action's own work drew the row again first (a latch spent), and four times that for a busy moment. No other
    /// touch can be told so soon: a finger takes some 50 ms to lift and land again, and the scroll view then keeps it
    /// back about 150 ms more. Were one taken for it all the same, its action would still send its press.
    static let latePress = 0.15

    /// A finger landed on cap `usage` at `time` (systemUptime) with `latched` latched: the cap held
    /// before it comes up, then this cap's key goes down with `latched`; nothing when this cap is down
    /// already, or when the touch is a quick tap's told late, whose action has sent its press (`latePress`).
    mutating func touchDown(_ usage: UInt16, latched: KeyModifiers, at time: Double) -> [InputEvent] {
        if let sent = sentWhole.removeValue(forKey: usage), time - sent <= Self.latePress { return [] }
        touches[usage] = Touch(endedAt: nil)
        if down?.usage == usage { return [] }
        let before = releaseAll()
        down = (usage, latched)
        return before + KeyChord.down(usage, with: latched)
    }

    /// The finger left cap `usage` at `time` (lifted, slid off, cancelled): its key up, with the
    /// modifiers it went down with, if it is the cap down.
    mutating func touchUp(_ usage: UInt16, at time: Double) -> [InputEvent] {
        if touches[usage]?.endedAt == nil { touches[usage]?.endedAt = time }
        guard let held = down, held.usage == usage else { return [] }
        down = nil
        return KeyChord.up(usage, with: held.modifiers)
    }

    /// Cap `usage`'s action at `time`: after a touch, nothing (its key went down and up with it), or the
    /// up of the press if its end was not told yet: the action comes with the release; with no touch, the
    /// whole press with `latched`, the cap held before it coming up first, as at a touch.
    mutating func activated(_ usage: UInt16, latched: KeyModifiers, at time: Double) -> [InputEvent] {
        if let touch = touches.removeValue(forKey: usage), time - (touch.endedAt ?? time) <= Self.actionWindow {
            return down?.usage == usage ? touchUp(usage, at: time) : []
        }
        sentWhole[usage] = time
        return releaseAll() + KeyChord.press(usage, with: latched)
    }

    /// Whether what a cap sent spent the latch: a key went down with it (a touch's down, a whole press).
    static func spendsLatch(_ events: [InputEvent]) -> Bool {
        events.contains { event in
            switch event {
            case .key(_, true, _), .combination: return true
            default: return false
            }
        }
    }

    /// The cap down comes up: the key row leaving the screen, after which no release comes.
    mutating func releaseAll() -> [InputEvent] {
        guard let held = down else { return [] }
        down = nil
        return KeyChord.up(held.usage, with: held.modifiers)
    }
}

/// A hardware keyboard's keys on their way to the Mac (InputOverlayView's pressesBegan, pressesEnded
/// and pressesCancelled, and its key commands, Esc's and, on a Mac running the iPad app, the ⌘
/// shortcuts': `commanded`, `pressed`, `released`). A key goes to
/// the Mac as a key, or to the text system, when it goes down (by its usage, the modifier flags and who
/// types the characters then: `goesAsKey`, `KeyTyping`), and its up follows the same way whatever the
/// modifier flags or the typing say by then. Judged again at the release, as before, a key held while ⌘
/// was let go went up in the text system and stayed down on the Mac, and ⌘'s own release reached the
/// Mac with command still on it, or not at all (UIKit's flags at a modifier's release are those before
/// or after it), so the Mac kept ⌘ held.
///
/// A key's down carries the flags UIKit gives it (the shortcut: ⌘⇧S with shift held, whether Shift's own
/// key went to the Mac or to the text system; and Shift for a letter typed with Caps Lock on: `carried`);
/// a modifier's own key and every up carry only the modifier keys down on the Mac, as a keyboard would
/// leave them, so a Mac from before 2026-09-27, which posts each key's flags as they come, is left with
/// nothing this device does not hold there.
struct ForwardedKeys {
    /// The keys whose down went to the Mac and whose up has not, in the order they went down.
    private(set) var down: [UInt16] = []
    /// When a key command last sent each key (`commanded`; systemUptime, as UIPress timestamps are),
    /// so the press of the same key that UIKit may hand pressesBegan after it is known for the same
    /// key press.
    private var commandedAt: [UInt16: Double] = [:]
    /// The keys whose press a key command had sent already (`pressed` swallowed it): their up is
    /// swallowed too, never handed to the text system.
    private(set) var swallowed: Set<UInt16> = []
    /// The modifiers' own keys the Hyper key holds down (`hyper`).
    private var hyperKeys: [UInt16] = []

    /// The keys the text system never delivers, which go to the Mac as keys whatever is held: the
    /// arrows, escape, forward delete, home, end, page up and down, F1 to F12, and ⌘, ⌃ and ⌥
    /// themselves (so a click while one is held is a modified click on the Mac).
    static let keyUsages: Set<UInt16> = [
        0x4F, 0x50, 0x51, 0x52,                                                   // right, left, down, up
        0x29, 0x4C, 0x4A, 0x4D, 0x4B, 0x4E,                                       // escape, forward delete, home, end, page up and down
        0x3A, 0x3B, 0x3C, 0x3D, 0x3E, 0x3F, 0x40, 0x41, 0x42, 0x43, 0x44, 0x45,   // F1…F12
        0xE0, 0xE2, 0xE3, 0xE4, 0xE6, 0xE7,                                       // control, option, command, left and right
    ]

    /// Return and tab: with shift held they go as keys too. The text system hands them over as
    /// "\n" and "\t" with the shift gone, and the Mac then typed a plain Return (sending a chat
    /// message where ⇧Return means a new line) and a plain Tab (moving focus forward, not back).
    static let shiftedKeyUsages: Set<UInt16> = [0x28, 0x2B]

    /// The keys a keyboard types characters with, which go to the Mac as keys while the Mac types them
    /// (`KeyTyping.keys`), as from a keyboard plugged into it, so it repeats a held one and its own layout
    /// and dead keys apply: the letters, the digits, Return, Delete, Tab, Space, the punctuation keys
    /// every layout has (- = [ ] \ ; ' ` , . /), and Shift's two keys, so the Mac knows Shift is held
    /// (a held letter's repeats follow it, and a click with it held is a shift-click). Every one is a key
    /// every Sill for Mac answers to (KeyStrokes.virtualKeys), so a Mac from before key repeat types them
    /// too, once each. The keypad, the ISO keyboards' two extra keys (Non-US # and \) and Caps Lock stay
    /// the text system's whoever types: no Sill for Mac before 2026-11-29 has the first two (ISOKeys, and
    /// `isoTyped` for them with ⌥), and Caps Lock's state is the iPad's (a letter typed with it on carries
    /// Shift: `carried`).
    static let characterUsages: Set<UInt16> = Set(0x04...0x28).union([0x2A, 0x2B, 0x2C]).union(0x2D...0x31)
        .union(0x33...0x38).union([0xE1, 0xE5])

    /// The letters A to Z, by their keys' places (HID usages 0x04 to 0x1D).
    static let letterUsages: ClosedRange<UInt16> = 0x04...0x1D

    /// iPadOS's own menus Sill takes out of its main menu (SillAppDelegate.buildMenu), by identifier
    /// (UIMenu.Identifier's raw value), because their key commands take a hardware keyboard's ⌘ shortcuts
    /// before they reach `pressesBegan`, so the Mac never gets them (#503: ⌘F and ⌥⌘F did nothing on the
    /// Mac where ⇧⌘F, ⌘S and ⌘P went, on an iPad with a hardware keyboard, while Sill's own key row sent
    /// ⌘F): Edit › Find (Find ⌘F, Find and Replace ⌥⌘F, Find Next ⌘G, Find Previous ⇧⌘G, Use Selection
    /// for Find ⌘E), which nothing in Sill uses. Taken out on every device and on a Mac running the iPad
    /// app, whose own key commands send ⌘F there (`shortcutCommandKeys`).
    static let menusTakenOut: [String] = ["com.apple.menu.find"]

    /// The `⌘` shortcuts InputOverlayView claims with key commands on a Mac running the iPad app (issue
    /// #129: `⌘W`, `⌘C`, `⌘V`, `⌘X`, `⌘Z`, `⌘A`, `⌘F`, `⌘G`, `⌘H`, `⌘M`, `⌘N`, `⌘O`, `⌘P`, `⌘R`, `⌘S`,
    /// `⌘T`, `⌘B`, `⌘I`, `⌘U`, `⌘,`, `⌘/`, `⌘[`, `⌘]`, `⌘-`, `⌘=`, `⌘0`, ``⌘` ``, each also with ⇧, ⌃
    /// and ⌥), as the Mac's own menu bar there may take them before `pressesBegan`: each command's
    /// `input` (lowercase, as UIKit names a key command's character) and the key a US keyboard types it
    /// with, its HID usage, which is what goes to the Mac. Never ⌘Q: it quits Sill on this Mac.
    ///
    /// A key command names a character, not a key, and its action is told nothing of the key pressed.
    /// So where this Mac's layout types the character with another key than a US keyboard does
    /// (AZERTY's A, Z, W and M; QWERTZ's Z), the streamed Mac gets the US keyboard's key, which its own
    /// layout may read as another character: with AZERTY on both Macs ⌘A arrives as ⌘Q. A key that
    /// reaches `pressesBegan` goes as the key pressed (its usage), as on an iPad. Which of the three
    /// takes each shortcut on a Mac (these commands, the menu bar, `pressesBegan`) is for a Mac to show
    /// (docs/steps/2026-11-18-pr263-ready.md).
    static let shortcutCommandKeys: [(input: String, usage: UInt16)] = [
        ("a", 0x04), ("b", 0x05), ("c", 0x06), ("f", 0x09), ("g", 0x0A), ("h", 0x0B),
        ("i", 0x0C), ("m", 0x10), ("n", 0x11), ("o", 0x12), ("p", 0x13), ("r", 0x15),
        ("s", 0x16), ("t", 0x17), ("u", 0x18), ("v", 0x19), ("w", 0x1A), ("x", 0x1B),
        ("z", 0x1D), ("0", 0x27), ("-", 0x2D), ("=", 0x2E), ("[", 0x2F), ("]", 0x30),
        ("`", 0x35), (",", 0x36), ("/", 0x38),
    ]

    private static let shortcutUsagesByInput: [String: UInt16] = Dictionary(
        uniqueKeysWithValues: shortcutCommandKeys.map { ($0.input, $0.usage) }
    )

    /// The HID usage for a shortcut `UIKeyCommand`'s `input` string (case-insensitive), or nil.
    static func shortcutUsage(forInput input: String?) -> UInt16? {
        guard let key = input?.lowercased(), !key.isEmpty else { return nil }
        return shortcutUsagesByInput[key]
    }

    /// Whether a key pressed with these modifiers goes to the Mac as a key rather than to the text
    /// system: one of `keyUsages`, return or tab with shift held (`shiftedKeyUsages`), any key
    /// while ⌘, ⌃ or ⌥ is held, as those make shortcuts (⌘S, ⌃A, ⌥←) and never reach the text
    /// system, but for an ISO keyboard's extra key with ⌥ to a Mac without them (`isoTyped`), and,
    /// while the Mac types the characters (`KeyTyping.keys`), every key that types one
    /// (`characterUsages`). Otherwise shift alone makes characters, which the text system composes
    /// (shifted, dead-keyed, from an IME) and sends as text. `macHasISOKeys`: the session's Mac has the
    /// ISO keyboards' two extra keys (ISOKeys.macHasThem, its window list's `keyRepeat` 2 or more).
    /// A JIS keyboard's Kana and Eisu (LanguageKeys, #480) go as keys while the Mac types the characters
    /// and has them (`macHasLanguageKeys`: LanguageKeys.macHasThem, `keyRepeat` 3 or more), so they switch
    /// the Mac's input source, which composes; otherwise they stay iPadOS's, as before.
    static func goesAsKey(_ usage: UInt16, modifiers: UInt64, typing: KeyTyping, macHasISOKeys: Bool = false,
                          macHasLanguageKeys: Bool = false) -> Bool {
        keyUsages.contains(usage)
            || (modifiers & KeyModifiers.shortcutMakers.rawValue != 0 && !isoTyped(usage, modifiers: modifiers, macHasISOKeys: macHasISOKeys))
            || (shiftedKeyUsages.contains(usage) && modifiers & KeyModifiers.shift.rawValue != 0)
            || (typing == .keys && characterUsages.contains(usage))
            || (typing == .keys && macHasLanguageKeys && LanguageKeys.usages.contains(usage))
    }

    /// One of the ISO keyboards' two extra keys (ISOKeys: Non-US # and \, the key left of 1 on Apple's) pressed
    /// with ⌥, ⇧ or not, and neither ⌘ nor ⌃, to a Mac that has not said it has them: iPadOS's text system types
    /// its character (a Spanish keyboard's ⌥º, the backslash) and it goes as text, which every Sill for Mac
    /// types, where a Mac before them drops the key (asked for by mail, 2026-11-29). With ⌘ or ⌃ it is a
    /// shortcut, a key to every Mac; to a Mac that has them, ⌥ with it is a key too, so its own layout types it,
    /// as every other key's ⌥ chord.
    static func isoTyped(_ usage: UInt16, modifiers: UInt64, macHasISOKeys: Bool) -> Bool {
        !macHasISOKeys && ISOKeys.usages.contains(usage) && modifiers & KeyModifiers.option.rawValue != 0
            && modifiers & (KeyModifiers.command.rawValue | KeyModifiers.control.rawValue) == 0
    }

    /// The modifiers a key's down carries to the Mac: UIKit's flags, and Shift with them for a letter typed
    /// with Caps Lock on and neither ⌘, ⌃ nor ⌥ held (one goes to the Mac as a key only while the Mac
    /// types the characters), so the Mac types it in capitals whatever it makes of the caps lock flag a
    /// posted event carries: Caps Lock is the iPad's own (its key stays the text system's, and the Mac's
    /// caps lock is never turned on). A shortcut keeps its flags as they are: ⌘A with Caps Lock on is ⌘A,
    /// not ⌘⇧A.
    static func carried(_ usage: UInt16, modifiers: UInt64) -> UInt64 {
        guard letterUsages.contains(usage), modifiers & KeyModifiers.capsLock.rawValue != 0,
              modifiers & KeyModifiers.shortcutMakers.rawValue == 0 else { return modifiers }
        return modifiers | KeyModifiers.shift.rawValue
    }

    /// A key pressed, with the modifier flags UIKit gives it, who types the characters now and whether the
    /// Mac has the ISO keyboards' extra keys and the language keys: its down, when it goes to the Mac as a
    /// key; nil when the text system takes it.
    mutating func began(_ usage: UInt16, modifiers: UInt64, typing: KeyTyping, macHasISOKeys: Bool = false,
                        macHasLanguageKeys: Bool = false) -> InputEvent? {
        guard Self.goesAsKey(usage, modifiers: modifiers, typing: typing, macHasISOKeys: macHasISOKeys,
                             macHasLanguageKeys: macHasLanguageKeys) else { return nil }
        if !down.contains(usage) { down.append(usage) }
        let isModifier = KeyModifiers.flag(forKey: usage) != nil
        return .key(hidUsage: usage, down: true, modifiers: isModifier ? held : Self.carried(usage, modifiers: modifiers))
    }

    /// A key released, or its press cancelled (the app going to the background, the keyboard gone):
    /// its up, when its down went to the Mac, with the modifier keys still down there; nil when the
    /// text system had it.
    mutating func ended(_ usage: UInt16) -> InputEvent? {
        guard let i = down.firstIndex(of: usage) else { return nil }
        down.remove(at: i)
        return .key(hidUsage: usage, down: false, modifiers: held)
    }

    /// Every key still down on the Mac going up, the last pressed first, each with the modifier keys
    /// still down after it: the overlay no longer taking keys (the Settings panel, the tour) or leaving
    /// the screen, after which UIKit sends it no release.
    mutating func releaseAll() -> [InputEvent] {
        var ups: [InputEvent] = []
        while let usage = down.last, let up = ended(usage) { ups.append(up) }
        swallowed.removeAll()
        hyperKeys.removeAll()
        return ups
    }

    /// The Hyper key going down or up (Caps Lock where it is one, HardwareKeyMap; issue #549): the own keys of
    /// `modifiers`, down together as a keyboard presses all four, and up in reverse. One the keyboard holds down itself
    /// stays its own, down and up.
    mutating func hyper(_ modifiers: KeyModifiers, down isDown: Bool) -> [InputEvent] {
        guard isDown else {
            defer { hyperKeys.removeAll() }
            return hyperKeys.reversed().compactMap { ended($0) }
        }
        return modifiers.keys.compactMap { key in
            guard !down.contains(key.usage) else { return nil }
            down.append(key.usage)
            hyperKeys.append(key.usage)
            return .key(hidUsage: key.usage, down: true, modifiers: held)
        }
    }

    /// iPadOS took a key's press for its own switch between keyboards (⌃Space with keyboards in two
    /// languages: TextInputRules.isKeyboardSwitch), a key down the Mac never hears. On a Mac a key's down
    /// stops the key repeating before it (KeyRepeat, on the host), so every key down on the Mac but the
    /// modifiers' own comes up now, the last pressed first, each with the modifier keys still down there;
    /// a modifier's own key stays down for its own release (⌃'s, the switch's own). A key let go here has
    /// its release go to the text system later, as after `releaseAll`. Without it a letter or an arrow held
    /// across ⌃Space went on repeating on the Mac, with control while ⌃ was down (⌃P, a line up; ⌃→, the
    /// next Space), then plain, until it came up.
    mutating func keyboardSwitch() -> [InputEvent] {
        var ups: [InputEvent] = []
        for usage in down.reversed() where KeyModifiers.flag(forKey: usage) == nil {
            if let up = ended(usage) { ups.append(up) }
        }
        return ups
    }

    // MARK: A key command's key (Esc, and the ⌘ shortcuts on a Mac)

    // iPadOS can keep a hardware Escape from pressesBegan (#67), so InputOverlayView also has key
    // commands for it, asking for priority over the text system; on a Mac running the iPad app it has
    // them for the ⌘ shortcuts too (`shortcutCommandKeys`, #129). A key command has no up, so its key
    // goes down and up at once. A device that hands the same press to both must not send it twice:
    // the press came first (its down is in `down`), and the command sends nothing; or the command came
    // first, and the press, no later than the command, is swallowed with its up.

    /// What pressesBegan, pressesEnded and pressesCancelled do with a hardware key.
    enum Press: Equatable {
        /// To the Mac.
        case send(InputEvent)
        /// To the text system (super), which types it.
        case text
        /// Nowhere: a key command sent this press already.
        case swallow
    }

    /// A key command for `usage`, fired at `time` (systemUptime) with its modifiers: the key's down and
    /// up as `began` and `ended` make them. Nothing when the key is down on the Mac already: its press
    /// came first, and that press's own up follows. A key command's key is a key whoever types the
    /// characters: Esc is one of `keyUsages`, and a ⌘ shortcut's key goes down with ⌘.
    mutating func commanded(_ usage: UInt16, modifiers: UInt64, at time: Double) -> [InputEvent] {
        guard !down.contains(usage), let press = began(usage, modifiers: modifiers, typing: .text) else { return [] }
        commandedAt[usage] = time
        return [press] + (ended(usage).map { [$0] } ?? [])
    }

    /// A key pressed (pressesBegan), with UIKit's modifier flags, its press's timestamp, who types the
    /// characters now and whether the Mac has the ISO keyboards' extra keys and the language keys: `began`'s
    /// answer, unless a key command sent the same key press already (the same key, pressed no later than the
    /// command fired), which is swallowed, and its up with it.
    mutating func pressed(_ usage: UInt16, modifiers: UInt64, at time: Double, typing: KeyTyping, macHasISOKeys: Bool = false,
                          macHasLanguageKeys: Bool = false) -> Press {
        if let sent = commandedAt[usage], time <= sent {
            swallowed.insert(usage)
            return .swallow
        }
        return began(usage, modifiers: modifiers, typing: typing, macHasISOKeys: macHasISOKeys,
                     macHasLanguageKeys: macHasLanguageKeys).map { .send($0) } ?? .text
    }

    /// A key released or its press cancelled (pressesEnded, pressesCancelled): `ended`'s answer, or
    /// swallowed when its press was.
    mutating func released(_ usage: UInt16) -> Press {
        if swallowed.remove(usage) != nil { return .swallow }
        return ended(usage).map { .send($0) } ?? .text
    }

    /// The modifier flags of the modifier keys down on the Mac.
    private var held: UInt64 { down.reduce(0) { $0 | (KeyModifiers.flag(forKey: $1)?.rawValue ?? 0) } }
}
