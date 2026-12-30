/// AirDrop and Hidden Files on a device's key row, as the Mac gets them: Finder opened (kind 7), then, 0.8 s later, the shortcut
/// that only Finder has (⇧⌘R, ⇧⌘.). An app a device opens takes no focus on the Mac, so until 2026-12-30 the shortcut went to
/// whatever app was in front: ⇧⌘R loads a page again in a browser. Now that shortcut, from the device that has just opened
/// Finder, brings Finder forward and is pressed there, or nowhere.
///
/// Pure: the clock is the caller's (seconds). `Tests/checks/finder-keys`.
struct FinderKeys<Device: Equatable> {
    static var finder: String { "com.apple.finder" }
    /// How long after Finder was opened its shortcut may come: a device sends it after 0.8 s, and a slow connection holds it up.
    static var within: Double { 3 }
    /// How long Finder has to come forward. It takes 50 to 200 ms, and longer when it is busy with a disk.
    static var waits: Double { 2 }

    /// ⇧ and ⌘, and nothing else that makes a shortcut (KeyModifiers' bits, CGEventFlags').
    private static var shift: UInt64 { 1 << 17 }
    private static var command: UInt64 { 1 << 20 }
    private static var makers: UInt64 { 1 << 17 | 1 << 18 | 1 << 19 | 1 << 20 }
    static func isOne(_ character: String, _ modifiers: UInt64) -> Bool {
        ["r", "."].contains(character) && modifiers & makers == shift | command
    }

    private var opened: (by: Device, at: Double)?

    /// A device opened an app. Another one than Finder: what it presses next is for that.
    mutating func opened(_ bundleID: String, by device: Device, at now: Double) {
        if bundleID == Self.finder { opened = (device, now) } else if opened?.by == device { opened = nil }
    }

    /// Whether this combination is Finder's: once for each time a device opened Finder.
    mutating func takes(_ character: String, _ modifiers: UInt64, from device: Device, at now: Double) -> Bool {
        guard let o = opened, o.by == device, now - o.at < Self.within, Self.isOne(character, modifiers) else { return false }
        opened = nil
        return true
    }
}
