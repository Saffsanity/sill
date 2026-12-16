import Foundation

/// Device → host (kind 51): whether this device is only the Mac's trackpad and keyboard, with no picture of
/// the Mac asked for, sent or shown (issue #551): the Mac is on a TV or across the desk, and its own screen
/// is what the person looks at. While it is on, the host sends this device no frames, thumbnails, sound or
/// pointer, stops capturing when no other device shows a picture, and lands the device's input where the
/// Mac's own pointer is, on whichever display that is: its `x` and `y` are not used, and the pointer moves
/// by `InputEvent.nudge`.
///
/// Each connection starts with a picture, so the device says it again on every one, once the window list
/// said the host knows it (`WindowList.trackpad`). HostSettings.swift's rules apply: JSON, and fields added
/// later are optional.
public struct TrackpadOnly: Codable, Equatable, Sendable {
    public var on: Bool

    public init(on: Bool) { self.on = on }

    /// `WindowList.trackpad` from a host that takes kind 51 and `InputEvent.nudge`.
    public static let generation = 1

    /// Whether a host whose window list says `trackpad` takes them.
    public static func takes(_ trackpad: Int?) -> Bool { (trackpad ?? 0) >= generation }
}
