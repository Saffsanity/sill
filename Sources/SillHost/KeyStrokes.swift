import Foundation
import StreamProtocol

// A device's key (kind 8's `.key`: a USB HID usage going down or up, with UIKeyModifierFlags bits) as
// the keyboard events InputInjector posts for it: the Mac's virtual key, and the flags each carries.
// Beside it, the check a quarter of a second after each key's up (`KeyUpCheck`), what of the input
// with nowhere to land still goes (`DroppedInput`), and what still goes of a device the Mac no longer
// serves (`RevokedInput`).
//
// The flags are what a keyboard would give (2026-09-27, the stuck command after Spotlight). The Mac
// keeps the modifier state of the source InputInjector posts from in the HID system's state table:
// each keyboard event posted leaves its flags there (CGEventSource.h: the source's "accumulated
// information on modifier flag state", placed in effect by posting events), and every pointer and
// scroll event made from the source afterwards starts from them. A device sends a shortcut as one
// key down and up, each carrying its modifiers (the Spotlight key's ⌘Space, the key row's ⌘esc, a
// latched ⌘S), not with the modifier's own key pressed around it as a keyboard does; posted as it
// came, the up left command in the table, and the next tap was a ⌘-click until typed text (posted
// with no flags) cleared it. So:
//   - a key's down carries the modifiers its device sent and whatever modifier keys are down (a
//     Mac with two keyboards does the same): the shortcut acts on the down;
//   - a key's up carries only the modifiers the modifier keys down hold, never its chord's own;
//   - a modifier's own key (a latched modifier pressed around a click, a hardware keyboard's) is a
//     flags-changed event with what is held once it is down or up: never its own flag after its up
//     (unless the same modifier's other key is down), whatever the device said;
//   - a device's key or text saying it no longer holds a modifier lets go of that modifier's key
//     first (a device from before this fix never sent a hardware ⌘'s release);
//   - a device that leaves has every key it still holds down let go, and so does the host at its end
//     (Sill.app's Quit, and a signal: the CLI's default path lets go of them and then dies of it);
//   - a trackpad gesture's shortcut (`chord`) goes down with its own flags and up with those the table
//     held before it.
// Pointer and scroll events are made from the source as before, so they start from what is held.
// Inferred, not observed: nothing may be posted while this is built, so every key's up is checked a
// quarter of a second later (`KeyUpCheck`). Typed text is InputInjector's (TypedKeys): after `text` has
// let go of the device's modifier keys, it goes out with no flags but Shift's, Shift's own key pressed around
// the characters that need it and let go before the text ends, so it too leaves no flag in the table.
//
// Pure: Foundation and StreamProtocol only, checked on its own with swiftc (Tests/checks/key-strokes;
// its `package` access needs -package-name sill). Nothing here posts anything: InputInjector makes
// each event from its source and posts it.

/// One keyboard event to post: a virtual key (Carbon's kVK_*) going down or up, carrying these flags
/// (CGEventFlags bits). A modifier's own key (54 to 62) becomes a flags-changed event: CoreGraphics
/// makes one for those keycodes.
package struct KeyStroke: Equatable, Sendable {
    package var virtualKey: UInt16
    package var down: Bool
    package var flags: UInt64

    package init(virtualKey: UInt16, down: Bool, flags: UInt64) {
        self.virtualKey = virtualKey; self.down = down; self.flags = flags
    }
}

package struct KeyStrokes: Sendable {
    /// A device's connection (the ObjectIdentifier of its NWConnection): whose key is down.
    package typealias Device = ObjectIdentifier

    /// Every key whose down went to the Mac and whose up has not, with the device that pressed it
    /// (the last to, if two did). Only usages with a Mac key (`virtualKeys`), so at most 84.
    package private(set) var down: [UInt16: Device] = [:]

    package init() {}

    /// The flags the modifier keys down hold between them.
    package var heldFlags: UInt64 { down.keys.reduce(0) { $0 | (Self.modifierKeys[$1] ?? 0) } }

    /// Whether `usage`'s down went to the Mac and its up has not.
    package func isDown(_ usage: UInt16) -> Bool { down[usage] != nil }

    /// A device's key: the events to post, in order, or nil for a usage no Mac key answers to (the
    /// injector drops it and counts it; nothing changes). First the ups of this device's modifier keys
    /// that `modifiers` no longer has (but this key), then the key: a modifier key with what is held
    /// once it is down or up, any other key's down with the device's modifiers and what is held, and
    /// its up with what is held.
    package mutating func key(usage: UInt16, down isDown: Bool, modifiers: UInt64, from device: Device) -> [KeyStroke]? {
        guard let virtualKey = Self.virtualKeys[usage] else { return nil }
        let said = Self.flags(fromDevice: modifiers)
        var strokes = letGo(of: device, keeping: said, except: usage)
        let flags: UInt64
        if Self.modifierKeys[usage] != nil {
            down[usage] = isDown ? device : nil
            flags = heldFlags
        } else if isDown {
            down[usage] = device
            flags = said | heldFlags
        } else {
            down[usage] = nil
            flags = heldFlags
        }
        strokes.append(KeyStroke(virtualKey: virtualKey, down: isDown, flags: flags))
        return strokes
    }

    /// Text from a device, which InputInjector types with no flags: the events to post first. A
    /// device types text only while it holds no ⌘, ⌃ or ⌥ (those make its keys shortcuts) and never
    /// holds a modifier's own key for it, so its modifier keys still down go up.
    package mutating func text(from device: Device) -> [KeyStroke] {
        letGo(of: device, keeping: 0, except: nil)
    }

    /// A device left (its connection closed): the ups of every key it still holds down, its other
    /// keys first with what is still held, then its modifier keys, each leaving the rest. A key
    /// another device pressed last stays down.
    package mutating func release(_ device: Device) -> [KeyStroke] { letGoOfKeys { $0 == device } }

    /// The host is going (the app's Quit, a signal): the ups of every key down, whoever pressed it, in
    /// `release`'s order, so no modifier outlives Sill on the Mac.
    package mutating func releaseAll() -> [KeyStroke] { letGoOfKeys { _ in true } }

    private mutating func letGoOfKeys(pressedBy owner: (Device) -> Bool) -> [KeyStroke] {
        var strokes: [KeyStroke] = []
        for usage in down.keys.sorted() where Self.modifierKeys[usage] == nil {
            guard let who = down[usage], owner(who) else { continue }
            down[usage] = nil
            strokes.append(KeyStroke(virtualKey: Self.virtualKeys[usage] ?? 0, down: false, flags: heldFlags))
        }
        for usage in down.keys.sorted(by: >) where Self.modifierKeys[usage] != nil {
            guard let who = down[usage], owner(who) else { continue }
            down[usage] = nil
            strokes.append(KeyStroke(virtualKey: Self.virtualKeys[usage] ?? 0, down: false, flags: heldFlags))
        }
        return strokes
    }

    /// A trackpad gesture's shortcut (InputInjector.chord, GestureChords): its key down with exactly
    /// the flags the Mac stored for it (fn included; no other modifier, or it would be another
    /// shortcut), and its up with `before`, the flags the HID state table held just before the chord
    /// (what the devices' modifier keys hold, and the Mac's own keyboard), so the chord leaves none of
    /// its own. The key is none of a device's, and goes down and up at once.
    package static func chord(virtualKey: UInt16, flags: UInt64, before: UInt64) -> [KeyStroke] {
        [KeyStroke(virtualKey: virtualKey, down: true, flags: flags),
         KeyStroke(virtualKey: virtualKey, down: false, flags: before)]
    }

    /// The ups of `device`'s modifier keys down whose flag `keeping` lacks, `except` left alone: from
    /// 0xE7 down (the right-hand keys, then command, option, shift and control: the reverse of the
    /// order the trackpad presses them in), each with what is held after it.
    private mutating func letGo(of device: Device, keeping: UInt64, except: UInt16?) -> [KeyStroke] {
        var strokes: [KeyStroke] = []
        for usage in down.keys.sorted(by: >) where usage != except && down[usage] == device {
            guard let flag = Self.modifierKeys[usage], keeping & flag == 0 else { continue }
            down[usage] = nil
            strokes.append(KeyStroke(virtualKey: Self.virtualKeys[usage] ?? 0, down: false, flags: heldFlags))
        }
        return strokes
    }

    /// "command", "control + shift" (in the Mac's order: caps lock, control, option, shift,
    /// command), or "none": for the log.
    package static func names(_ flags: UInt64) -> String {
        let named: [(UInt64, String)] = [(capsLock, "caps lock"), (control, "control"), (option, "option"),
                                         (shift, "shift"), (command, "command")]
        let held = named.filter { flags & $0.0 != 0 }.map(\.1)
        return held.isEmpty ? "none" : held.joined(separator: " + ")
    }

    /// The modifiers' own keys (HID usages 0xE0 to 0xE7: left and right control, shift, option and
    /// command) and the flag each holds while down.
    package static let modifierKeys: [UInt16: UInt64] = [
        0xE0: control, 0xE1: shift, 0xE2: option, 0xE3: command,
        0xE4: control, 0xE5: shift, 0xE6: option, 0xE7: command,
    ]

    /// The client sends UIKeyModifierFlags bits. They sit at the same bit positions as the
    /// CGEventFlags masks, but build the flags explicitly rather than reinterpreting the number:
    /// anything else in there (numeric pad, iOS-only bits) has no business reaching the Mac.
    package static func flags(fromDevice modifiers: UInt64) -> UInt64 {
        var flags: UInt64 = 0
        if modifiers & (1 << 16) != 0 { flags |= capsLock }
        if modifiers & (1 << 17) != 0 { flags |= shift }
        if modifiers & (1 << 18) != 0 { flags |= control }
        if modifiers & (1 << 19) != 0 { flags |= option }
        if modifiers & (1 << 20) != 0 { flags |= command }
        return flags
    }

    /// CGEventFlags' masks, as plain bits (CoreGraphics is not imported here): maskAlphaShift,
    /// maskShift, maskControl, maskAlternate, maskCommand.
    package static let capsLock: UInt64 = 0x01_0000
    package static let shift: UInt64 = 0x02_0000
    package static let control: UInt64 = 0x04_0000
    package static let option: UInt64 = 0x08_0000
    package static let command: UInt64 = 0x10_0000

    /// USB HID usage (UIKeyboardHIDUsage on the client) → macOS virtual keycode (Carbon kVK_*).
    /// Only the keys a phone keyboard can send; anything else is dropped and counted. The ISO keyboards'
    /// two extra keys since 2026-11-29 (ISOKeys: a Mac before dropped them, and a Spanish keyboard's ⌥º, the
    /// backslash, with them), each the Mac key macOS makes of its usage from one of Apple's keyboards:
    /// Non-US # is \'s key, as on every Mac, the one key two usages share.
    /// The language keys beside the space bar since 2026-12-15 (LanguageKeys, #480: a JIS keyboard's Kana and
    /// Eisu), each the Mac key macOS makes of its usage.
    package static let virtualKeys: [UInt16: UInt16] = [
        // Letters, 0x04…0x1D = A…Z
        0x04: 0, 0x05: 11, 0x06: 8, 0x07: 2, 0x08: 14, 0x09: 3, 0x0A: 5, 0x0B: 4, 0x0C: 34,
        0x0D: 38, 0x0E: 40, 0x0F: 37, 0x10: 46, 0x11: 45, 0x12: 31, 0x13: 35, 0x14: 12,
        0x15: 15, 0x16: 1, 0x17: 17, 0x18: 32, 0x19: 9, 0x1A: 13, 0x1B: 7, 0x1C: 16, 0x1D: 6,
        // Digits, 0x1E…0x27 = 1…9 then 0
        0x1E: 18, 0x1F: 19, 0x20: 20, 0x21: 21, 0x22: 23, 0x23: 22, 0x24: 26, 0x25: 28,
        0x26: 25, 0x27: 29,
        // Editing and punctuation
        0x28: 36,   // Return
        0x29: 53,   // Escape
        0x2A: 51,   // Delete (backspace)
        0x2B: 48,   // Tab
        0x2C: 49,   // Space
        0x2D: 27,   // -
        0x2E: 24,   // =
        0x2F: 33,   // [
        0x30: 30,   // ]
        0x31: 42,   // \
        0x32: 42,   // Non-US # (an ISO keyboard's key left of Return): \'s key (kVK_ANSI_Backslash), as macOS makes it
        0x33: 41,   // ;
        0x34: 39,   // '
        0x35: 50,   // `
        0x36: 43,   // ,
        0x37: 47,   // .
        0x38: 44,   // /
        0x39: 57,   // Caps Lock
        0x64: 10,   // Non-US \ (Apple's ISO keyboards' key left of 1: § on a British one, º on a Spanish one): kVK_ISO_Section, as macOS makes it
        // F1…F12
        0x3A: 122, 0x3B: 120, 0x3C: 99, 0x3D: 118, 0x3E: 96, 0x3F: 97,
        0x40: 98, 0x41: 100, 0x42: 101, 0x43: 109, 0x44: 103, 0x45: 111,
        // Navigation
        0x4A: 115,  // Home
        0x4B: 116,  // Page Up
        0x4C: 117,  // Forward Delete
        0x4D: 119,  // End
        0x4E: 121,  // Page Down
        0x4F: 124,  // Right
        0x50: 123,  // Left
        0x51: 125,  // Down
        0x52: 126,  // Up
        // The language keys beside the space bar (LanguageKeys, issue #480: a JIS keyboard's Kana and Eisu, a
        // Korean one's Hangul and Hanja), as macOS makes them
        0x90: 104,  // LANG1, Kana: kVK_JIS_Kana
        0x91: 102,  // LANG2, Eisu: kVK_JIS_Eisu
        // Modifiers, in case the client sends them as keys as well as flags
        0xE0: 59,   // Left Control
        0xE1: 56,   // Left Shift
        0xE2: 58,   // Left Option
        0xE3: 55,   // Left Command
        0xE4: 62,   // Right Control
        0xE5: 60,   // Right Shift
        0xE6: 61,   // Right Option
        0xE7: 54,   // Right Command
    ]
}

/// The check a quarter of a second after a key's up (InputInjector, `in.keyModifiersLeft`): whether
/// the up took out of the HID state table the modifiers its down put there, as KeyStrokes' flags infer
/// it does. Every key's up is judged, whichever path made it: a modifier's own key (this device's
/// Spotlight key, the key row and a latched ⌘S press ⌘ around the key; the trackpad around a click; a
/// hardware ⌘), a shortcut's key (an older device's ⌘Space, whose up takes command out), and the ups
/// KeyStrokes makes itself (a lost release, a device that left). A device test then shows at once,
/// in the log, a key whose up did not put the table back. As the gestures' chords are checked
/// (InputInjector.checkModifiersLeft, #38).
package struct KeyUpCheck: Sendable {
    /// Each key whose down went to the Mac and whose up has not (by its Mac keycode, which names one
    /// key: KeyStrokes' table has no two alike but \ and Non-US #, one Mac key, as on every Mac; both down
    /// at once leave the last down here, the first up is checked against it and the second is not): the
    /// modifiers the down carried, and those the table held that this host had not put there (the Mac's
    /// own keyboard), which its up leaves alone.
    private var downs: [UInt16: (carried: UInt64, outside: UInt64)] = [:]
    /// The checks armed and not read yet, by number, with the modifiers each reads for. A down meanwhile
    /// that finds them in the table cannot tell an up that left them from the Mac's own keyboard, and
    /// takes them for this host's: taken for the Mac's own, its up would go unchecked.
    private var unread: [Int: UInt64] = [:]
    private var armed = 0

    package init() {}

    /// A stroke about to be posted: `table` is the HID state table's flags read just before it (only
    /// a down's are used) and `posted` those of the last keyboard event this host posted. For an up
    /// whose post should take modifiers out of the table, the check to read later: its number and
    /// those modifiers, the ones its down carried that it does not, and that were not the Mac's own
    /// before the down. Nil for a down, and for an up that leaves every modifier where it is (Space's
    /// up while ⌘'s key is still down).
    package mutating func posting(_ stroke: KeyStroke, table: UInt64, posted: UInt64) -> (id: Int, cleared: UInt64)? {
        if stroke.down {
            let unreadFlags = unread.values.reduce(0, |)
            downs[stroke.virtualKey] = (stroke.flags & Self.modifiers, table & ~posted & ~unreadFlags & Self.modifiers)
            return nil
        }
        guard let down = downs.removeValue(forKey: stroke.virtualKey) else { return nil }
        let cleared = down.carried & ~stroke.flags & ~down.outside
        guard cleared != 0 else { return nil }
        armed += 1
        unread[armed] = cleared
        return (armed, cleared)
    }

    /// The read of check `id`, a quarter of a second after its up, with the table's flags now: what
    /// it still holds that it should not (`left`). The check is done.
    package mutating func read(_ id: Int, table: UInt64, posted: UInt64, held: UInt64) -> UInt64 {
        guard let cleared = unread.removeValue(forKey: id) else { return 0 }
        return Self.left(cleared, table: table, posted: posted, held: held)
    }

    /// Of `cleared`, what the table (`table`) still holds that neither the last keyboard event posted
    /// since (`posted`: a modifier pressed again meanwhile) nor a modifier key down on the Mac (`held`)
    /// accounts for. Not 0: the up did not put the table back.
    package static func left(_ cleared: UInt64, table: UInt64, posted: UInt64, held: UInt64) -> UInt64 {
        table & cleared & ~posted & ~held
    }

    /// Shift, control, option and command: the modifiers that change a click or a scroll.
    package static let modifiers = KeyStrokes.shift | KeyStrokes.control | KeyStrokes.option | KeyStrokes.command
}

/// Input with nowhere to land (StreamCoordinator): nothing streams (between sources, or the stream
/// stopped: the window closed under a drag), or a switch dropped what was held for an activation.
/// It is dropped, all but the up of a key or a button the Mac has down (its down was posted, its up
/// has not been), which still goes, a button's where the pointer is: a modifier left down makes every
/// later click a ⌘-click, and a button left down every later move a drag.
package enum DroppedInput {
    /// Whether `event` still goes: a key's up when `keyDown` says that key is down on the Mac, a
    /// button's up when that button is (`leftDown`, `rightDown`). Downs, moves, scrolls, text and a
    /// scroll gesture's boundaries never do (InputInjector's scroll watchdog closes a gesture left
    /// open).
    package static func stillGoes(_ event: InputEvent, keyDown: (UInt16) -> Bool, leftDown: Bool, rightDown: Bool) -> Bool {
        switch event {
        case .key(let usage, false, _): return keyDown(usage)
        case .pointer(.leftUp, _, _): return leftDown
        case .pointer(.rightUp, _, _): return rightDown
        default: return false
        }
    }
}

/// Input from a device the Mac no longer serves (security scan finding 10): its pairing removed, Remote
/// Access or internet access turned off, Require pairing turned on (StreamServer.closeSessions, which
/// marks its session revoked as it says goodbye), or one that left while its input was held for an
/// activation (StreamCoordinator). None of it lands, but the up of a key or a button that device
/// pressed and the Mac still has down, a button's where the pointer is: nothing new reaches the Mac
/// from it in the quarter of a second until its connection closes, or from the input held for it (up
/// to 0.6 s), and nothing it pressed stays down there for want of its up (a modifier would make every
/// later click a ⌘-click, a button every later move a drag). The keys it still holds when it leaves go
/// up as any leaving device's do (KeyStrokes.release), and so does a button it holds (`buttonsLetGo`).
package enum RevokedInput {
    /// What a revoked session's receive loop still hands on (StreamServer, on its network queue): a
    /// key's up, or a button's, which may let go of something the device holds. Its downs, moves,
    /// scrolls, scroll gestures and text, and every other message it sends, go no further.
    package static func mayLetGo(_ event: InputEvent) -> Bool {
        switch event {
        case .key(_, false, _), .pointer(.leftUp, _, _), .pointer(.rightUp, _, _): return true
        default: return false
        }
    }

    /// Whether the coordinator still posts it (as it comes, as the input held for an activation is
    /// replayed, or as a switch drops what was held): the up of a key or a button that `device`
    /// pressed and the Mac still has down. `keyOwner`: the device whose down of that key went last
    /// (KeyStrokes.down), nil while it is up; `leftOwner` and `rightOwner` likewise for the buttons
    /// (InputInjector). A key or a button another device pressed since stays down: that device lets go
    /// of it. Downs, moves, scrolls and text never go.
    package static func stillGoes(_ event: InputEvent, from device: KeyStrokes.Device,
                                  keyOwner: (UInt16) -> KeyStrokes.Device?,
                                  leftOwner: KeyStrokes.Device?, rightOwner: KeyStrokes.Device?) -> Bool {
        switch event {
        case .key(let usage, false, _): return keyOwner(usage) == device
        case .pointer(.leftUp, _, _): return leftOwner == device
        case .pointer(.rightUp, _, _): return rightOwner == device
        default: return false
        }
    }

    /// A device left (its connection closed): which of its buttons go up as it goes, where the pointer
    /// is, after its keys (InputInjector.releaseKeys). A device the Mac no longer served (`revoked`) lets
    /// go of a button whose down it made last (`leftOwner`, `rightOwner`, nil while the button is up):
    /// its up would still have gone (`stillGoes`), but its connection closed first (a drag the Mac's user
    /// cut off), and left down the button would make every later move, any device's, a drag. Any other
    /// device's buttons are HeldButtons' to say: its session may go on over another connection.
    package static func buttonsLetGo(by device: KeyStrokes.Device, revoked: Bool,
                                     leftOwner: KeyStrokes.Device?, rightOwner: KeyStrokes.Device?) -> [PointerAction] {
        guard revoked else { return [] }
        return (leftOwner == device ? [.leftUp] : []) + (rightOwner == device ? [.rightUp] : [])
    }
}

/// What a device holds down on the Mac when its connection goes quiet or ends with no up sent: a drag cut
/// off by a lost Wi-Fi, Sill closed on the device, a session taken up again before the Mac noticed the old
/// connection was gone. Its up never comes (it was sent into the dead connection), and until 2026-12-30 the
/// button stayed down until somebody's next click: every move until then, any device's, dragged the window,
/// the text or the file along. Its keys went up as it left, but only then: up to four seconds at home, eight
/// away, after it had gone quiet.
///
/// A button outlives the last word of its connection by at most `quiet`, unless the drag goes on over
/// another connection of the same device. A device moves its session (to the cable, to Wi-Fi, home) with the
/// finger still down: the new connection is there before the old one closes, the moves and the up come on
/// it, and nothing on the wire says so, so a move that comes on it in time is what says the drag goes on.
/// Pure; InputInjector keeps one, says who came and left, and posts the ups.
package struct HeldButtons {
    package typealias Device = KeyStrokes.Device

    /// A connected device pings four times a second, so one not heard from for this long is not holding
    /// anything; and how long a button waits, from its connection's last word, for the drag to go on over
    /// another.
    package static let quiet = 2.0
    /// A connection the session moved to came at most this long ago: the old one closes once its fence has
    /// returned or its 3 s have run out (the device's SessionLink). An older connection of the same device is
    /// another window of Sill's on it, which holds nothing of this one's.
    package static let moveTakes = 10.0

    private struct Session {
        /// The key it showed; nil unpaired.
        var key: Data?
        var cameAt: Double
        /// Set once its connection has ended while it held a button: when it was last heard from.
        var endedHeardAt: Double?
    }
    private var sessions: [Device: Session] = [:]

    package init() {}

    /// A device's connection was registered.
    package mutating func came(_ device: Device, key: Data?, at now: Double) {
        sessions[device] = Session(key: key, cameAt: now)
    }

    /// Whether `device`'s connection has ended and a button of it waits.
    package func waits(_ device: Device) -> Bool { sessions[device]?.endedHeardAt != nil }

    /// Its buttons are up, or another's: nothing of an ended connection is kept.
    package mutating func settled(_ device: Device) { if waits(device) { sessions[device] = nil } }

    /// What becomes of a button as the connection that holds it ends.
    package enum Leaving: Equatable {
        case letGo
        /// The session has moved to this connection, whose up lets go of it.
        case goesOn(Device)
        /// Let go in so many seconds, unless `step` said otherwise by then.
        case waits(Double)
    }

    /// `device`'s connection ended, last heard from at `heardAt`. `holds`: a button of it is down.
    package mutating func left(_ device: Device, holds: Bool, heardAt: Double, now: Double) -> Leaving {
        let was = sessions.removeValue(forKey: device)
        guard holds, let was, now - heardAt < Self.quiet else { return .letGo }
        let next = sessions.filter { movedTo($0.value, from: was, now: now) }.max { $0.value.cameAt < $1.value.cameAt }
        if let next { return .goesOn(next.key) }
        sessions[device] = Session(key: was.key, cameAt: was.cameAt, endedHeardAt: heardAt)
        return .waits(Self.quiet - max(now - heardAt, 0))
    }

    /// What becomes of what `holder` holds as another device's input comes, before that lands.
    package enum Step: Equatable {
        case stays
        /// Its buttons are the other connection's from now on.
        case goesOn
        case letGo
    }

    /// `event` comes from `other`, not from `holder`, last heard from at `heardAt` (nil: not known, so taken as
    /// heard now; an ended connection's is its own). A holder that has gone quiet lets go. An up goes as ever.
    package func step(_ holder: Device, heardAt: Double?, _ event: InputEvent, from other: Device, now: Double) -> Step {
        switch event {
        case .pointer(.leftUp, _, _), .pointer(.rightUp, _, _), .key(_, false, _): return .stays
        default: break
        }
        guard let was = sessions[holder] else { return .stays }
        if now - (was.endedHeardAt ?? heardAt ?? now) >= Self.quiet { return .letGo }
        guard case .pointer(let action, _, _) = event else { return .stays }
        // The same device over its next connection: a move carries the drag on, a new press means the finger
        // had lifted.
        if let next = sessions[other], movedTo(next, from: was, now: now) { return action == .move ? .goesOn : .letGo }
        return was.endedHeardAt != nil ? .letGo : .stays
    }

    private func movedTo(_ next: Session, from was: Session, now: Double) -> Bool {
        next.endedHeardAt == nil && next.key == was.key && next.cameAt >= was.cameAt && now - next.cameAt <= Self.moveTakes
    }
}
