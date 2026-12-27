import Foundation

// What a keyboard's own key event carries beside its modifiers, for a device's keys (the brief of 2026-12-21 on
// #549: "Posted keys must look … to macOS like a keyboard's"; two people wrote in December that ⌃← on an iPad's
// keyboard does not switch the Mac's desktops).
//
// KeyStrokes says which modifiers each event holds, as CGEventFlags' four. A keyboard's event says two things more,
// and CoreGraphics puts both on an event as it makes one (read back from events made and never posted, macOS 27.3);
// setting the flags to the four alone took them off again:
//   - Its own flags (`own`): fn on the function keys, Home, End, Page Up, Page Down and Forward Delete, and fn with
//     the numeric pad on the arrows. The Mac's own shortcuts look for that fn: the window server keeps Move left a
//     space as key 123 with control and fn (0x840000), Mission Control as 126 with the same, Show Desktop as F11
//     with fn (SymbolicHotKeys; docs/trackpad-gestures-plan.md §2.3). Without it ⌃← was no shortcut of the Mac's at
//     all, only a key for the app in front, which is why the trackpad gestures post theirs with it (GestureChords).
//   - Which of a pair is down (`side`): NX_DEVICELCMDKEYMASK and the seven like it (IOLLEvent.h), the low bits that
//     tell left ⌘ from right ⌘. Most apps ask only whether ⌘ is held; one that follows each modifier's own key (a
//     game, a virtual machine, a shortcut app) reads these, and took a device's ⇧ or ⌃ for never pressed.
//
// A key's own flags ride its down and its repeats, never its up: an event posted leaves its flags in the HID system's
// state table, where the next click starts from (KeyStrokes), and an up must leave nothing there but what is held, as
// a gesture's shortcut does. The sides ride every keyboard event while their key is down, and go with it.
//
// Pure: Foundation and KeyStrokes only, checked with swiftc against the events CoreGraphics makes
// (Tests/checks/key-flags; its `package` access needs -package-name sill). Nothing here posts anything.
package struct KeyEventFlags: Sendable {
    /// CGEventFlags' maskSecondaryFn and maskNumericPad.
    package static let fn: UInt64 = 0x80_0000
    package static let numericPad: UInt64 = 0x20_0000

    /// The flags a key's own down carries from a keyboard, by its Mac keycode: the arrows' (123 to 126), and fn for
    /// F1 to F12, Home, Page Up, Forward Delete, End and Page Down; none for any other key a device sends.
    package static func own(_ virtualKey: UInt16) -> UInt64 {
        switch virtualKey {
        case 123, 124, 125, 126: return fn | numericPad
        case 122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111: return fn     // F1 to F12
        case 115, 116, 117, 119, 121: return fn                                    // Home, Page Up, Forward Delete, End, Page Down
        default: return 0
        }
    }

    /// Which key of a pair a modifier's own keycode is (IOLLEvent.h's NX_DEVICE…KEYMASK), and the flag it holds.
    package static let sides: [UInt16: (bit: UInt64, flag: UInt64)] = [
        59: (0x0000_0001, KeyStrokes.control), 62: (0x0000_2000, KeyStrokes.control),   // left and right control
        56: (0x0000_0002, KeyStrokes.shift), 60: (0x0000_0004, KeyStrokes.shift),       // left and right shift
        55: (0x0000_0008, KeyStrokes.command), 54: (0x0000_0010, KeyStrokes.command),   // left and right command
        58: (0x0000_0020, KeyStrokes.option), 61: (0x0000_0040, KeyStrokes.option),     // left and right option
    ]

    /// The modifiers' own keys down on the Mac, by keycode.
    private var down: Set<UInt16> = []

    package init() {}

    /// The flags to post `stroke` with: KeyStrokes' own, and what a keyboard's event has beside them. Told of every
    /// keyboard event of a device in the order they go out.
    package mutating func posting(_ stroke: KeyStroke) -> UInt64 {
        if Self.sides[stroke.virtualKey] != nil {
            if stroke.down { down.insert(stroke.virtualKey) } else { down.remove(stroke.virtualKey) }
        }
        return withSides(stroke.flags) | (stroke.down ? Self.own(stroke.virtualKey) : 0)
    }

    /// A held key's repeat (KeyRepeat): its down again, with what is held now.
    package func repeating(_ virtualKey: UInt16, flags: UInt64) -> UInt64 { withSides(flags) | Self.own(virtualKey) }

    /// `flags` with the side of every modifier in them whose own key is down. A modifier that only rides a key (an
    /// older device's ⌘Space, sent as one key) has no key down and no side, and a side never comes without its flag.
    private func withSides(_ flags: UInt64) -> UInt64 {
        down.reduce(flags) { held, key in
            guard let side = Self.sides[key], flags & side.flag != 0 else { return held }
            return held | side.bit
        }
    }

    /// What `flags` say beside the modifiers, for the TEST ONLY input log: "fn, keypad, left command", or nil.
    package static func described(_ flags: UInt64) -> String? {
        var said: [String] = []
        if flags & fn != 0 { said.append("fn") }
        if flags & numericPad != 0 { said.append("keypad") }
        let names: [(UInt16, String)] = [(59, "left control"), (62, "right control"), (58, "left option"), (61, "right option"),
                                         (56, "left shift"), (60, "right shift"), (55, "left command"), (54, "right command")]
        for (key, name) in names where flags & (sides[key]?.bit ?? 0) != 0 { said.append(name) }
        return said.isEmpty ? nil : said.joined(separator: ", ")
    }
}
