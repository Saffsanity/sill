import CoreGraphics
import StreamProtocol

/// Where the signs stand that this device's camera and microphone are live on the Mac (CameraChip, MicrophoneLight; App
/// Review 2.5.14, docs/camera-plan.md §6.1 point 9, docs/microphone-plan.md §8), among the chips over the picture. Pure:
/// checked by Tests/checks/live-signs with ClipboardPolicy's corner; StreamScreen draws what this says.
///
/// - **One stack.** The signs and the one chip that shows (a file's, a recording's note, the clipboard's) are one column in
///   the chips' corner (ClipboardPolicy.chipCorner), the signs nearest it: nothing there can lie over a sign, whatever
///   comes and goes. (Until 2026-12-21 the microphone's sign was drawn on the picture by itself, in the corner the chips
///   use on a device's side: Share Camera's chip, a file's or the clipboard's hid it, and the link's line upright.)
/// - **Always there.** They show whatever is open over the stream but Settings, which covers the whole screen and says both
///   in its rows. The drawing order keeps them above the picture, the link's line, the Apps list, the tour with its cards
///   and the pairing overlay, and Stats for Nerds keeps off them (`statsKeepOff`).
/// - **Small over a panel.** While the Apps list, the tour or the pairing overlay is open each is its symbol alone, as Share
///   Camera's is in Full Screen, so that they do not cover the panel in their turn where it reaches their corner (the list
///   on the iPhone Duo's cover on its side, and upright with Larger Picture). Over the tour and the pairing overlay they are
///   a row at the picture's top: upright the tour's card fills the picture, its Next at the chips' corner, and only the end
///   of its title's line is at the top.
enum LiveSigns {
    /// What the corner holds: the camera's sign, the microphone's, the chip.
    enum Item: Hashable, CaseIterable { case camera, microphone, chip }

    /// What is open over the picture: nothing, the Apps list, or the tour or the pairing overlay.
    enum Panel: Equatable, CaseIterable { case none, appsList, overlay }

    /// The corner of the picture they stand in: the chips', and the top trailing one over the tour and the pairing overlay.
    static func corner(landscape: Bool, linkLineShown: Bool, panel: Panel) -> ClipboardPolicy.Corner {
        panel == .overlay ? .topTrailing : ClipboardPolicy.chipCorner(landscape: landscape, linkLineShown: linkLineShown)
    }

    /// The column in `corner`, from the top down: the signs nearest the corner's edge, the camera's first, then the chip.
    static func stack(camera: Bool, microphone: Bool, chip: Bool, settingsOpen: Bool, corner: ClipboardPolicy.Corner) -> [Item] {
        var out: [Item] = []
        if camera, !settingsOpen { out.append(.camera) }
        if microphone, !settingsOpen { out.append(.microphone) }
        if chip { out.append(.chip) }
        return corner == .topTrailing ? out : out.reversed()
    }

    /// Over the tour and the pairing overlay, `stack` as a row instead, from the leading side: the camera's sign in the
    /// corner itself, the microphone's beside it. Nil elsewhere: a column.
    static func row(_ stack: [Item], panel: Panel) -> [Item]? { panel == .overlay ? stack.reversed() : nil }

    /// Each sign as its symbol alone: the camera's in Full Screen and while a panel is open over the picture, the
    /// microphone's while one is (in Full Screen iOS's own dot is gone, so its word stays).
    static func compact(_ item: Item, fullScreen: Bool, panel: Panel) -> Bool {
        switch item {
        case .camera: return fullScreen || panel != .none
        case .microphone: return panel != .none
        case .chip: return false
        }
    }

    // MARK: The recording's light

    /// From the picture's edges, and between two things in the column.
    static let inset: CGFloat = 8
    static let gap: CGFloat = 8
    /// What the recording's light (RecordingLight, #284) takes at its edge of the picture: its 10 pt and its capsule.
    static let recordingLight: CGFloat = 36
    /// A picture narrower than this does not hold the light and a wide chip side by side: a phone upright, the iPhone
    /// Duo's cover, a narrow window.
    static let sideBySide: CGFloat = 700

    /// How far from its edge of the picture the column begins. The recording's light is in the leading corner of the same
    /// edge on a device's side, and upright while the link's line shows (both at the bottom then): where the light and a
    /// wide thing in the column (`wide`: a chip, the camera's sign with its words) do not fit side by side, the column
    /// begins past the light, which must be seen for as long as it records.
    static func edge(width: CGFloat, wide: Bool, recording: Bool, landscape: Bool, linkLineShown: Bool) -> CGFloat {
        recording && wide && (landscape || linkLineShown) && width < sideBySide ? recordingLight + gap : inset
    }

    /// Whether the column holds a wide thing: a chip, or the camera's sign with its words and Stop.
    static func wide(_ column: [Item], fullScreen: Bool, panel: Panel) -> Bool {
        column.contains { $0 == .chip || $0 == .camera && !compact(.camera, fullScreen: fullScreen, panel: panel) }
    }
}
