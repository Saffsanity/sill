import CoreGraphics
import StreamProtocol

/// Where the one chip over the picture that shows (a file's, a recording's note, the clipboard's) begins from its edge of the
/// picture, in the chips' corner (ClipboardPolicy.chipCorner). Pure: checked by Tests/checks/chip-corner with ClipboardPolicy's
/// corner; StreamScreen draws what this says.
///
/// (From 2026-12-21 to 2026-12-23 this was LiveSigns: the corner also held signs of Sill's own that this device's microphone
/// and camera were live on the Mac. Noah, 2026-12-23: "seems like clutter to me", "iOS will already have a symbol"; SystemDots.)
enum ChipCorner {
    /// From the picture's edges.
    static let inset: CGFloat = 8
    /// Between the recording's light and the chip past it.
    static let gap: CGFloat = 8
    /// What the recording's light (RecordingLight, #284) takes at its edge of the picture: its 10 pt and its capsule.
    static let recordingLight: CGFloat = 36
    /// A picture narrower than this does not hold the light and a chip side by side: a phone upright, the iPhone
    /// Duo's cover, a narrow window.
    static let sideBySide: CGFloat = 700

    /// How far from its edge of the picture the chip begins. The recording's light is in the leading corner of the same
    /// edge on a device's side, and upright while the link's line shows (both at the bottom then): where the light and a chip
    /// do not fit side by side, the chip begins past the light, which must be seen for as long as it records.
    static func edge(width: CGFloat, recording: Bool, landscape: Bool, linkLineShown: Bool) -> CGFloat {
        recording && (landscape || linkLineShown) && width < sideBySide ? recordingLight + gap : inset
    }
}
