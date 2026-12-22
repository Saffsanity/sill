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
/// `defaults write me.saffer.sill.mac Sill.encoderReadyRate off` (or `-Sill.encoderReadyRate off` on the
/// command line) goes back to the stream's own rate for a comparison.
///
/// Pure: Foundation only.
enum EncoderReadyRate {
    static let key = "Sill.encoderReadyRate"

    /// The rate the encoder is told for a stream of `fps` frames a second.
    static func rate(fps: Int) -> Int { max(240, fps * 2) }

    /// Whether the encoder is told that rate: unless the stored value is "off".
    static func on(stored: String?) -> Bool { stored?.lowercased() != "off" }

    /// What a session is told: the rate to expect, and the most it could be handed (nil: not said).
    static func told(fps: Int, software: Bool, stored: String?) -> (expected: Int, maximum: Int?) {
        guard !software, on(stored: stored) else { return (fps, nil) }
        return (rate(fps: fps), rate(fps: fps))
    }
}
