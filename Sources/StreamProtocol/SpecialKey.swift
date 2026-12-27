import Foundation

// What the icons on an Apple keyboard's function row do (issue #297: F1 to F12 on the device, "with the Mac's key
// icons"): brightness, Mission Control, Spotlight, dictation, Do Not Disturb, the media keys and the volume. A device
// whose key shows such an icon says which it is (`InputEvent.specialKey`, by these names), and the Mac posts what that key
// of an Apple keyboard posts there (SpecialKeys, Sources/SillHost). F1 to F12 as such are keys like any other
// (`InputEvent.key`, HID usages 0x3A to 0x45), which every Sill for Mac has.
//
// One message is one press, down and up at once, so no lost release can leave one held on the Mac.
//
// Pure: Foundation only.
public enum SpecialKey: String, CaseIterable, Sendable {
    case brightnessDown, brightnessUp, missionControl, spotlight, dictation, doNotDisturb
    case rewind, playPause, fastForward, mute, volumeDown, volumeUp

    /// `WindowList.specialKeys` from a host that takes `InputEvent.specialKey`: 1. Nil from every host before it, which
    /// could not decode the case, so a device sends it the plain F1 to F12 instead.
    public static let generation = 1

    /// Whether a session's Mac takes them, by its window list.
    public static func macTakes(_ generation: Int?) -> Bool { (generation ?? 0) >= 1 }
}
