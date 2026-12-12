import Foundation

// The two keys only ISO keyboards have, between a device and a Mac (asked for by mail, 2026-11-29: on a
// Spanish keyboard the backslash is ⌥ with the key left of 1, and it never reached the Mac). USB HID's
// keyboard page names them by where a PC's ISO keyboard has them: Non-US # and ~ (0x32), left of Return,
// and Non-US \ and | (0x64), right of the left Shift.
//
// Apple's ISO keyboards have the second left of 1 instead, and the grave accent's usage (0x35) right of the
// left Shift: Linux swaps the two back for them (hid-apple's iso_layout, the Magic Keyboards of 2015, 2021
// and 2024 among them). macOS makes 0x64 its key 10 (kVK_ISO_Section) and 0x35 its key 50 (kVK_ANSI_Grave)
// for every keyboard but a few old Apple ISO models and the generic ISO type, for which it swaps those two
// (IOHIDFamily: Cosmo_USB2ADB.c's table and its translator's ISO list), and 0x31 and 0x32 both its key 42
// (kVK_ANSI_Backslash). Its layouts agree: Spanish – ISO types º ª on key 10, \ with ⌥ (° with ⌥⇧), and
// < > on key 50, whatever the Mac's own keyboard (one table for every keyboard type; read with
// UCKeyTranslate on macOS 27.2, docs/steps/2026-11-29-iso-keys.md). So a device's 0x64 is the Mac's key 10
// and its 0x32 the Mac's key 42, as for one of Apple's keyboards plugged into the Mac (KeyStrokes.virtualKeys).
//
// No Sill for Mac before this one has a key for either: it drops them, and with them every chord a device
// sends with ⌘, ⌃ or ⌥ held. So a device sends one of them as a key with ⌥ only to a Mac that says it has
// them, by its window list's `keyRepeat` 2 or more (`generation`), and to any other leaves ⌥ with it (⇧ or
// not, neither ⌘ nor ⌃) to iPadOS's text system, which types its character as text, as it types the key
// without ⌥ (ForwardedKeys.goesAsKey, iOSClient/KeyChords.swift). With ⌘ or ⌃ it is a shortcut, a key to
// every Mac.
//
// Pure: Foundation only. Checked with the device's rule and the Mac's keys (Tests/checks/key-strokes) and
// the host's window lists (Tests/checks/key-repeat).

public enum ISOKeys {
    /// Non-US # and ~ (USB HID 0x32): a PC's ISO keyboard's key left of Return.
    public static let nonUSHash: UInt16 = 0x32
    /// Non-US \ and | (USB HID 0x64): Apple's ISO keyboards' key left of 1 (º on a Spanish one), a PC's key
    /// right of the left Shift.
    public static let nonUSBackslash: UInt16 = 0x64
    /// Both.
    public static let usages: Set<UInt16> = [nonUSHash, nonUSBackslash]

    /// The window list's `keyRepeat` from which a Mac has them (KeyRepeat.generation on the host): 2. A Mac
    /// before key repeat says nothing, one with key repeat and without them 1.
    public static let generation = 2

    /// Whether a session's Mac has them, by its window list's `keyRepeat`: 2 or more.
    public static func macHasThem(keyRepeat: Int?) -> Bool { (keyRepeat ?? 0) >= generation }
}
