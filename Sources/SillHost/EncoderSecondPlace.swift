import Foundation

/// Whether a session lets a second frame inside VideoToolbox beside the one being encoded (2026-12-22,
/// docs/steps/2026-12-22-encoder-second-place.md).
///
/// The hardware HEVC encoder paces itself to the rhythm of the frames it is handed (2026-09-25: 9 ms a frame for a
/// session's first seconds, then 16 ms at 57 a second, just under the frame interval). Handed one frame at a time, the
/// next only once the last came back, the only rhythm it sees is its own. At 60 a second that is harmless. At 120 it
/// settles at about 10.5 ms a frame where 8.3 are there, frames drop in the mailbox, it sees fewer, and it can step
/// down again from there. Measured on an M2 Pro (macOS 27.3), a 120 Hz Virtual Desktop at 2804×1700 streamed to an
/// iPhone at 120 and 300 Mbit/s, the two ways a minute apart on the same content:
///
///     one frame inside     120 captured, 120 encoded for 3 s, then 94 to 98 (10.2 to 10.5 ms a frame), later 86 to 92
///     two frames inside    119 to 121 captured, all encoded, 8.3 ms a frame, 8 ms from capture to output
///
/// and the same through a loopback test host on a 120 Hz virtual display (`SILL_TEST_SYNTHETIC_DISPLAY`): 118.5 to
/// 119 of 119 against 71.5 to 103, alternated three times. On a Mac whose encoder was running slow besides, one
/// inside gave 36 to 38 of 105 (27 ms a frame: exactly a third) and two 65 to 103.
///
/// VideoToolbox still serves the frames one after the other (2026-09-25: 0 of 40,774 outputs out of order), so the
/// second frame waits its turn inside instead of in the mailbox. While the encoder keeps up that is a moment; when it
/// cannot (a picture too large for the rate), every frame waits one turn more than it would have in the mailbox,
/// where a newer frame could still have replaced it. A rule that closed the place whenever frames took long was tried
/// first and taken out: closing it is what handed the encoder its own rhythm again (the 36 of 105 above).
///
/// Pure: Foundation only.
enum EncoderSecondPlace {
    /// UserDefaults: "off" keeps every session at one frame inside, as every build before this.
    static let key = "Sill.encoderSecondPlace"

    /// From this stream rate on a hardware session has the second place. Below it a frame's interval is longer than
    /// a frame takes even at the pace the hardware settles into, nothing drops, and a second frame inside could only
    /// wait.
    static let fromFPS = 90

    /// How many frames a new session may hold inside VideoToolbox at once.
    static func limit(fps: Int, software: Bool, stored: String?) -> Int {
        (!software && fps >= fromFPS && stored != "off") ? 2 : 1
    }
}
