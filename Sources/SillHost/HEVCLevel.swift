import Foundation

/// The frame rate a hardware session is told to expect, and the level its parameter sets then declare. Pure
/// (Foundation only): checked on its own with swiftc (`Tests/checks/hevc-level`, which CI runs).
///
/// Why a hardware session is told another rate than the stream's (2026-12-23, the step file "encoder-second-place").
/// VideoToolbox's hardware HEVC encoder changes its ways after exactly three seconds' worth of frames at the rate it was
/// told to expect (kVTCompressionPropertyKey_ExpectedFrameRate): 90 frames told 30, 180 told 60, 360 told 120, 3,000
/// told 1,000, each measured to the second on an M2 Pro at 2804×1700. From then on a frame takes as long as the
/// encoder's rest between frames lets it: at 60 fps 23 to 25 ms where it took 12.2 (40 to 44 frames out of 60), at 120
/// with one frame inside 10 ms where it took 6.5 to 7.4 (96 to 105 out of 120). Told 10,000, 30,000, 60,000 or 65,536
/// it kept 59 to 61 of 60 at 12.1 ms and 119 to 121 of 120 at 6.5 ms for as long as it was run; told 100,000 it was slow
/// within two seconds, so the value is kept under that. The count does not start again when the property is set again,
/// and a rate raised after the first frame helped only in part. The bits a second are the same whatever it is told
/// (16 Mbit/s of the same picture told 60 and told 30,000), so the rate control does not take its budget from it.
///
/// The one thing it changes in the stream is what the parameter sets declare: the tier and the level of the VPS and the
/// SPS (level 8.5, the "no limit" value, told 30,000; every other byte of all three sets the same as told 60). So the
/// sets are given the level the stream's own size, rate and bitrate ask for by the standard's table (`declared`), which
/// is what VideoToolbox itself declares when told the true rate, at each of the 14 sizes, rates and bitrates measured
/// but one (60 fps at 300 Mbit/s, where it says Main tier, level 7.1; here High tier, level 6.1).
enum HEVCLevel {
    /// What a hardware session is told to expect: its slow ways would begin after `3 * expectedFrameRate` frames (25
    /// minutes of unbroken motion at 120 fps, 50 at 60), where EncoderSlowState gives the stream a new session.
    static let expectedFrameRate = 60_000

    /// The defaults key that takes it back (`defaults write me.saffer.sill.mac Sill.encoderExpectedRate stream`): the
    /// session is told the stream's own rate, as before 2026-12-23. For comparing on one Mac; read when a session is made.
    static let key = "Sill.encoderExpectedRate"

    /// What a session is told to expect: `expectedFrameRate` for a hardware session, the stream's own rate for the
    /// software encoder (which takes its budget and its speed from it) and where the key says "stream".
    static func expected(fps: Int, software: Bool, stored: String?) -> Int {
        software || stored == "stream" ? fps : expectedFrameRate
    }

    /// `general_level_idc` (30 times the level) and `general_tier_flag`.
    struct Declared: Equatable {
        let levelIDC: UInt8
        let highTier: Bool
    }

    /// A level's limits (ITU-T H.265, tables A.8 and A.9): its `general_level_idc`, the most luma samples in a picture
    /// and in a second, and the most bits a second in the Main and in the High tier.
    private static let levels: [(idc: UInt8, picture: Int, second: Int, main: Int, high: Int)] = [
        (153, 8_912_896, 534_773_760, 40_000_000, 160_000_000),          // 5.1
        (156, 8_912_896, 1_069_547_520, 60_000_000, 240_000_000),        // 5.2
        (180, 35_651_584, 1_069_547_520, 60_000_000, 240_000_000),       // 6
        (183, 35_651_584, 2_139_095_040, 120_000_000, 480_000_000),      // 6.1
        (186, 35_651_584, 4_278_190_080, 240_000_000, 800_000_000),      // 6.2
    ]

    /// What a stream of this size, rate and bitrate declares: the lowest level from 5.1 (VideoToolbox declares none
    /// lower) whose picture size, samples a second and High-tier bitrate hold it, 6.2 if none does; the High tier above
    /// level 5.1 or where the bitrate is over level 5.1's Main tier, else the Main tier.
    static func declared(width: Int, height: Int, fps: Int, bitrate: Int) -> Declared {
        let picture = width * height, second = picture * fps
        let level = levels.first { picture <= $0.picture && second <= $0.second && bitrate <= $0.high } ?? levels[levels.count - 1]
        return Declared(levelIDC: level.idc, highTier: level.idc > levels[0].idc || bitrate > levels[0].main)
    }

    /// A VPS or an SPS (a whole NAL unit, its two header bytes first, as CoreMedia gives it) with `general_tier_flag`
    /// and `general_level_idc` set to `declared`; any other NAL unit as it is. nil if the set is too short to hold them:
    /// the caller then sends what it has.
    ///
    /// Both sit in the general profile_tier_level, 12 bytes of the payload: the tier is bit 5 of its first byte, the
    /// level its last. It begins 4 bytes into a VPS's payload and 1 into an SPS's. The payload's bytes are counted
    /// without the emulation prevention bytes (a 3 after two zeros), which the flags between the two always hold. Neither
    /// new byte can need one or end the need for one. The first holds the profile, which is not 0, so it is not a zero
    /// before or after (nil if it is), and it never follows two zeros: the byte before a VPS's is 0xFF, and before an
    /// SPS's lies at most one zero, after a header byte that is never 0. The level is over 3 before and after (nil for
    /// one that is not), and a byte over 3 is never escaped and never part of a run of zeros.
    static func rewrite(_ set: Data, to declared: Declared) -> Data? {
        let bytes = [UInt8](set)
        guard bytes.count >= 2 else { return nil }
        let start: Int
        switch (bytes[0] >> 1) & 0x3F {
        case 32: start = 4      // VPS
        case 33: start = 1      // SPS
        default: return set
        }
        var at: [Int] = []      // where the payload's bytes start + 0 and start + 11 are in `bytes`
        var payload = 0, zeros = 0
        for i in 2 ..< bytes.count {
            if zeros >= 2, bytes[i] == 3 { zeros = 0; continue }
            if payload == start || payload == start + 11 { at.append(i) }
            if payload == start + 11 { break }
            payload += 1
            zeros = bytes[i] == 0 ? zeros + 1 : 0
        }
        guard at.count == 2, declared.levelIDC > 3, bytes[at[0]] & ~0x20 != 0 else { return nil }
        var out = bytes
        out[at[0]] = declared.highTier ? out[at[0]] | 0x20 : out[at[0]] & ~0x20
        out[at[1]] = declared.levelIDC
        return Data(out)
    }
}
