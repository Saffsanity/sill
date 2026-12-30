import Foundation

/// When the Mac's encoder makes a keyframe (a whole picture) that nobody asked for.
///
/// Every device that needs one gets one on demand: as it joins, after a dropped frame (HomePacing, `paceRemote`), as its
/// person comes back (kind 65), and when it asks because its picture was interrupted (kind 44, since Sill 0.6.0). So the
/// encoder's own is only a bound on what nobody thought of, and each one costs every device a late frame: 437 to 772 KB
/// beside a usual frame's 30, and two to three times as long in the encoder (docs/steps/2026-12-30-keyframes-on-demand.md).
///
/// - `ownSeconds`' worth of frames for everyone, `interval`: the encoder's own, and the longest a device waits on a stream
///   at full rate for a keyframe it needs and nobody asked for.
/// - `leanedSeconds`' worth, as every host made them until 2026-12-30, while a connected device `leans` on them: one that
///   cannot ask (from before kind 44), one that records the stream (its video holds the stream's own pictures, and one can only
///   be jumped to from a keyframe), or one that has waited about 4 s (`patience`) for a keyframe, its first among them, so one that was
///   asked for and lost never leaves it without a picture.
///
/// Both count frames, as VideoToolbox does: a still window makes none. Pure: Tests/checks/keyframe-rhythm.
package struct KeyframeRhythm {
    package static let ownSeconds = 30
    package static let leanedSeconds = 4
    /// How long a device waits for a keyframe before the encoder makes them at `leanedSeconds`: 4 s by the server's look once a
    /// second, half a second taken off so a look a moment early never makes it 5. As long as a device that keeps losing frames
    /// waits to ask again beside one that keeps up (HomePacing.calmSpacing), so an ask that is due goes first.
    package static let patience: TimeInterval = 3.5

    /// The encoder's own interval, in frames (`kVTCompressionPropertyKey_MaxKeyFrameInterval`).
    package static func interval(fps: Int) -> Int { fps * ownSeconds }

    /// Whether a device needs the encoder's keyframes at `leanedSeconds`. `asks`: it can ask for one itself
    /// (DeviceGate.asksForKeyframes). `waitsSince`: since when it has waited for one, none sent to it since.
    package static func leans(asks: Bool, recording: Bool, waitsSince: TimeInterval?, now: TimeInterval) -> Bool {
        !asks || recording || waitsSince.map { now - $0 >= patience } ?? false
    }

    /// Frames handed to the encoder since the last keyframe.
    private var since = 0

    package init() {}

    /// The next frame goes to the encoder, as a keyframe already if `asked`: whether it must be one.
    package mutating func handed(asked: Bool, leaned: Bool, fps: Int) -> Bool {
        since += 1
        guard asked || (leaned && since >= fps * Self.leanedSeconds) else { return false }
        since = 0
        return true
    }

    /// A keyframe came out: one nobody forced (a session's first, or the encoder's own) starts the count too.
    package mutating func came() { since = 0 }
}
