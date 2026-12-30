import Foundation

// The two language keys beside the space bar (issue #480): a Japanese (JIS) keyboard's Kana (かな, right of Space)
// and Eisu (英数, left of it), which switch the Mac's input source to Japanese and to English. USB HID's keyboard
// page names them LANG1 (0x90) and LANG2 (0x91); a Korean keyboard's Hangul and Hanja keys are the same two
// usages. macOS makes 0x90 its key 104 (kVK_JIS_Kana) and 0x91 its key 102 (kVK_JIS_Eisu) for a keyboard plugged
// into it (IOHIDFamily), so a device's are the Mac's same keys (KeyStrokes.virtualKeys).
//
// No Sill for Mac before this one has a key for either: it drops them. So a device sends them as keys only to a
// Mac that says it has them, by its window list's `keyRepeat` 3 or more (`generation`), and only while the Mac
// types the hardware keyboard's characters (KeyTyping.keys: the iPad's keyboard is one the Mac types for, so the
// Mac's own input source composes). Otherwise they stay iPadOS's text system's, as before, which switches the
// iPad's own keyboards with them if one of them is Japanese or Korean (ForwardedKeys.goesAsKey,
// iOSClient/KeyChords.swift). With ⌘, ⌃ or ⌥ held they are keys to every Mac, as every key's chord is.
//
// iPadOS keeps both to itself while something that takes text holds the keyboard: pressed with none of ⌘, ⌃ and ⌥
// they never come to `pressesBegan`, whether or not it has a keyboard to switch to. The device hears them from
// GameController instead (ForwardedKeys.languageKey).
//
// Pure: Foundation only. Checked with the device's rule and the Mac's keys (Tests/checks/key-strokes) and the
// host's window lists (Tests/checks/key-repeat).
public enum LanguageKeys {
    /// LANG1 (USB HID 0x90): a JIS keyboard's Kana, a Korean keyboard's Hangul.
    public static let kana: UInt16 = 0x90
    /// LANG2 (USB HID 0x91): a JIS keyboard's Eisu, a Korean keyboard's Hanja.
    public static let eisu: UInt16 = 0x91
    /// Both.
    public static let usages: Set<UInt16> = [kana, eisu]

    /// The window list's `keyRepeat` from which a Mac has them (KeyRepeat.generation on the host): 3. A Mac with
    /// the ISO keyboards' two extra keys and without these says 2 (ISOKeys.generation), one with key repeat
    /// alone 1, one before it nothing.
    public static let generation = 3

    /// Whether a session's Mac has them, by its window list's `keyRepeat`: 3 or more.
    public static func macHasThem(keyRepeat: Int?) -> Bool { (keyRepeat ?? 0) >= generation }
}
