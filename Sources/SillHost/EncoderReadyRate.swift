import Foundation

/// The frame rate the hardware HEVC encoder is told to be ready for (Noah, 2026-12-22: "framerates are
/// surprisingly low … nowhere near 120fps on a wired connection").
///
/// VideoToolbox's hardware encoder works at one of a few speeds and picks one by the picture's size and the
/// rate it was told to expect. Told only the stream's own rate (`ExpectedFrameRate`), it settles into a slow one
/// as soon as frames come sparsely, which is what a desktop does whenever little repaints, and stays there when
/// motion returns. Measured on an M2 Pro (macOS 27.3) at an iPhone Duo's largest picture, 2804×1700, frames that
/// all change for 3 s, then 3 a second for 8 s, then all changing again for 8 s (two runs each, the same to
/// within a frame):
///
///     asked for 120:  told 120 (before)   42 fps afterwards, 23.6 ms a frame, and it stays there
///                     told 240 (this)    116 fps afterwards,  8.7 ms a frame (120 for the first seconds)
///     asked for 60:   told 60 (before)    42 fps afterwards, 23.6 ms; 12.3 ms a frame even in steady motion
///                     told 240 (this)     60 fps afterwards,  6.9 ms a frame
///
/// with the same bits a frame and the same picture quality (luma PSNR 54.2 dB before and after). So the
/// encoder is told twice the stream's rate and at least 240, both as the rate to expect and, on macOS 15 and
/// later, as `MaximumRealTimeFrameRate`, which Apple documents for this ("allows the encoder to configure
/// itself to ensure this capability"). The stream's own rate still decides how many frames are captured and
/// sent, the keyframe interval and the bitrate, which is a second's worth whatever rate is said.
///
/// Hardware sessions only: the software encoder (the tests') is told what it always was.
/// OFF unless `defaults write me.saffer.sill.mac Sill.encoderReadyRate on` (see `on`).
///
/// Pure: Foundation only.
enum EncoderReadyRate {
    static let key = "Sill.encoderReadyRate"

    /// The rate the encoder is told for a stream of `fps` frames a second.
    static func rate(fps: Int) -> Int { max(240, fps * 2) }

    /// Whether the encoder is told that rate: only when the stored value is "on". It kept the encoder fast on
    /// generated frames, and changed nothing in Noah's real stream (2026-12-22: 83 of 107 frames a second with
    /// it and without it, same size, same cable), where `EncoderStamps` is what does.
    static func on(stored: String?) -> Bool { stored?.lowercased() == "on" }

    /// What a session is told: the rate to expect, and the most it could be handed (nil: not said).
    static func told(fps: Int, software: Bool, stored: String?) -> (expected: Int, maximum: Int?) {
        guard !software, on(stored: stored) else { return (fps, nil) }
        return (rate(fps: fps), rate(fps: fps))
    }
}

/// The presentation timestamps the hardware encoder is given (2026-12-22).
///
/// VideoToolbox's hardware HEVC encoder judges how fast it must work from the timestamps of the frames it is
/// handed. A capture's own timestamps are uneven (ScreenCaptureKit sends a frame only when something repainted,
/// and stamps it with its display time), and with them the encoder works in a slow mode. Measured on an M2 Pro
/// (macOS 27.3) on a real window, a browser's 120 fps test animation captured at 2560×2820 as Sill captures it
/// and encoded as Sill encodes it, sixteen 3-second runs, the two ways alternating:
///
///     the capture's own timestamps   18.3 to 19.7 ms a frame, all eight runs   (32 to 39 frames a second out)
///     evenly spaced timestamps       10.7 to 12.6 ms a frame, all eight runs   (43 to 70 frames a second out)
///
/// So every frame handed to a hardware session is stamped one frame after the last at the stream's own rate,
/// whenever it really came. Nothing reads the encoder's timestamps back: a frame's time on the wire is the
/// host's own clock when it is sent. What it changes besides speed: the encoder's rate control now budgets
/// each frame as one of `fps` a second, so a stretch of few frames is sent with fewer bits a second than
/// before (each frame its usual share, where it used to get more).
///
/// `defaults write me.saffer.sill.mac Sill.encoderEvenStamps off` goes back to the capture's timestamps.
///
/// Pure: Foundation only.
enum EncoderStamps {
    static let key = "Sill.encoderEvenStamps"

    /// Whether a session's frames get even stamps: hardware sessions, unless the stored value is "off".
    static func even(software: Bool, stored: String?) -> Bool { !software && stored?.lowercased() != "off" }

    /// The stamp of the `n`-th frame handed over (from 0), as a count and its timescale.
    static func stamp(frame n: Int64, fps: Int) -> (value: Int64, timescale: Int32) { (n, Int32(max(1, fps))) }
}
