import Foundation
import StreamProtocol

// A device's press of a key of an Apple keyboard's function row, as its icon says (`InputEvent.specialKey`, SpecialKey,
// issue #297), as the events that key posts on this Mac.
//
// An Apple keyboard says what its own function row does (read on a Mac14,9 with a U.S. keyboard, macOS 27.3, in the IO
// registry's FnFunctionUsageMap): F1 and F2 its display's brightness, F3 Mission Control, F4 Spotlight (AC Search), F5
// Dictation, F6 Do Not Disturb, F7 Rewind, F8 Play/Pause, F9 Fast Forward, F10 Mute, F11 and F12 the volume. Two kinds reach
// macOS's apps and its window server:
//   - `keys`: a key of its own, by a keycode no other key has, with fn, which macOS's shortcut table looks for: brightness
//     down and up 145 and 144 (shortcuts 106 and 104), Mission Control 160 (108, as the trackpad gestures post it:
//     GestureChords), Dictation 176 (186), Spotlight 177 (187), Do Not Disturb 178 (189). The table was read on this Mac,
//     each entry on and stored with fn; CoreGraphics puts fn on an event it makes with any of the six, as a keyboard's has.
//     Which of 176, 177 and 178 is which is what Macs with these keys report; a press on a Mac is Noah's to try.
//   - `buttons`: no key at all but a system event (NSEvent's `.systemDefined`, subtype 8, NX_SUBTYPE_AUX_CONTROL_BUTTONS)
//     with one of ev_keymap.h's NX_KEYTYPE numbers in `data1`, going down (0xA) and up (0xB).
// Each goes down with the modifiers the device holds or says (⇧⌥ with the volume is a quarter of a step, ⌘ with Mission
// Control shows the desktop, as on the Mac's own keyboard) and up with only what is still held, so nothing of it is left for
// the next click (KeyStrokes).
//
// Pure: Foundation, StreamProtocol, KeyStrokes and KeyEventFlags only, checked with swiftc (Tests/checks/special-keys; its
// `package` access needs -package-name sill). Nothing here posts anything: InputInjector does.
package enum SpecialKeys {
    /// What to post for one press, in order.
    package enum Press: Equatable, Sendable {
        case keys([KeyStroke])
        case buttons([Button])
    }

    /// One of NX_KEYTYPE's buttons going down or up, with these flags (CGEventFlags bits).
    package struct Button: Equatable, Sendable {
        package var type: Int
        package var down: Bool
        package var flags: UInt64

        package init(type: Int, down: Bool, flags: UInt64) { self.type = type; self.down = down; self.flags = flags }

        /// NSEvent's `subtype` of such an event (NX_SUBTYPE_AUX_CONTROL_BUTTONS).
        package static let subtype: Int16 = 8
        /// NX_KEYDOWN and NX_KEYUP, as they stand in `data1` and, where every program that posts one puts them, in the
        /// event's own flags.
        private var state: Int { down ? 0xA : 0xB }
        /// The button and its state, NSEvent's `data1`.
        package var data1: Int { type << 16 | state << 8 }
        /// The flags of the event itself: the modifiers, and the state beside them.
        package var eventFlags: UInt64 { flags | UInt64(state) << 8 }

        /// The button and its state an event's `data1` says, for the TEST ONLY input log.
        package static func read(data1: Int) -> (type: Int, down: Bool) { (data1 >> 16 & 0xFFFF, data1 >> 8 & 0xFF == 0xA) }
    }

    package enum Way: Equatable, Sendable {
        /// Its own keycode, posted with fn.
        case key(UInt16)
        /// One of ev_keymap.h's NX_KEYTYPE numbers.
        case button(Int)
    }

    package static func way(_ key: SpecialKey) -> Way {
        switch key {
        case .brightnessDown: return .key(145)
        case .brightnessUp: return .key(144)
        case .missionControl: return .key(160)
        case .spotlight: return .key(177)
        case .dictation: return .key(176)
        case .doNotDisturb: return .key(178)
        case .rewind: return .button(20)            // NX_KEYTYPE_REWIND
        case .playPause: return .button(16)         // NX_KEYTYPE_PLAY
        case .fastForward: return .button(19)       // NX_KEYTYPE_FAST
        case .mute: return .button(7)               // NX_KEYTYPE_MUTE
        case .volumeDown: return .button(1)         // NX_KEYTYPE_SOUND_DOWN
        case .volumeUp: return .button(0)           // NX_KEYTYPE_SOUND_UP
        }
    }

    /// One press of `key`. `modifiers`: what the device says it holds (UIKeyModifierFlags bits; Caps Lock, a state and not a
    /// key held, is none of a shortcut's); `held`: what the devices' modifier keys hold on this Mac now (KeyStrokes.heldFlags).
    package static func press(_ key: SpecialKey, modifiers: UInt64, held: UInt64) -> Press {
        let flags = KeyStrokes.flags(fromDevice: modifiers) & ~KeyStrokes.capsLock | held
        switch way(key) {
        case .key(let code):
            return .keys([KeyStroke(virtualKey: code, down: true, flags: flags | KeyEventFlags.fn),
                          KeyStroke(virtualKey: code, down: false, flags: held)])
        case .button(let type):
            return .buttons([Button(type: type, down: true, flags: flags), Button(type: type, down: false, flags: held)])
        }
    }

    /// Whether the app in front has to be the streamed window's for it, as for a key: dictation writes there. The rest are
    /// macOS's own, whatever is in front.
    package static func needsFocus(_ key: SpecialKey) -> Bool { key == .dictation }
}
