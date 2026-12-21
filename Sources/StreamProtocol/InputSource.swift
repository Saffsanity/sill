import Foundation

// The Mac's input source following a device's keyboard (issue #482: "The input language switches on the iPad, but
// macOS remains on the previous input language").
//
// iPadOS keeps two switches between keyboards for itself: Caps Lock ("Use Caps Lock to switch to and from …") and
// ⌃Space. The Mac never heard of either, so with an English and a Chinese keyboard on both, the iPad could be in
// English and the Mac still in Pinyin, which then composed the English typed on the iPad. A device now says which
// keyboard a switch chose (`InputEvent.inputSource` with its language) and the Mac selects its own input source for
// that language, so the two are in step after every switch, whichever of them was where before. An iPad with one
// keyboard has nothing to switch: its Caps Lock then goes to the Mac as itself (`inputSource` with no language), if
// this Mac's own Caps Lock switches its input source (`WindowList.capsLockSwitches`).
//
// The Mac's half is InputSourceSwitch (which source, and how it is chosen) and the device's CapsLockKey and
// InputSourceFollow (iOSClient/HardwareKeyMap.swift).
//
// Pure: Foundation only.
public enum InputSource {
    /// `WindowList.inputSource` from a host that takes `InputEvent.inputSource`: 1. Nil from every host before it,
    /// which could not decode the case, so a device sends it only to one that says this.
    public static let generation = 1

    /// Whether a session's Mac takes it, by its window list.
    public static func macTakes(_ generation: Int?) -> Bool { (generation ?? 0) >= 1 }

    /// The longest language tag a device sends or a host reads ("zh-Hans", "sr-Latn-RS", "yue-Hant-HK").
    public static let longestTag = 35

    /// A language tag as it may go on the wire and into a log line: ASCII letters, digits and hyphens, one to
    /// `longestTag` of them. Nil for anything else.
    public static func tag(_ language: String) -> String? {
        guard (1...longestTag).contains(language.utf8.count),
              language.utf8.allSatisfy({ (0x30...0x39).contains($0) || (0x41...0x5A).contains($0) || (0x61...0x7A).contains($0) || $0 == 0x2D })
        else { return nil }
        return language
    }
}
