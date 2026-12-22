import Foundation

/// When a hardware session lets a second frame inside VideoToolbox beside the one being encoded (EncoderMailbox has
/// what it is for and the measurements). Pure: Foundation only.
enum EncoderSecondPlace {
    /// UserDefaults: "off" keeps every session at one frame inside, as every build before 2026-12-22.
    static let key = "Sill.encoderSecondPlace"

    /// From this stream rate on a session may use the second place. Below it the frame interval is longer than a
    /// frame takes even at the speed the hardware paces itself down to (16 ms at 57 a second, 2026-09-25), nothing
    /// drops, and a second frame inside could only wait.
    static let fromFPS = 90

    /// How many frames a new session may hold: two for a hardware session at a high rate unless switched off.
    static func limit(fps: Int, software: Bool, stored: String?) -> Int {
        (!software && fps >= fromFPS && stored != "off") ? 2 : 1
    }

    /// The frames looked back over, and how many of them it takes to judge.
    static let window = 24
    static let minJudged = 8

    /// A frame's own turn may take this many frame intervals at the median and the second place stays open. Fast, a
    /// frame takes under one interval (8.2 of 8.3 ms at 3024×1898, 120 a second); paced down with one inside, 1.27
    /// (10.6 ms), which the second place cures; in the slow state 3.5 (29 ms), where a second frame inside waits a
    /// whole turn for nothing and the session is replaced instead (EncoderSlowState).
    static let openUpTo = 1.5

    /// Whether the second place is open, from the last frames' own turns (seconds, newest last). Open until there is
    /// enough to judge: a new session starts fast.
    static func open(turns: [CFTimeInterval], fps: Int) -> Bool {
        guard fps > 0, turns.count >= minJudged else { return true }
        let sorted = turns.suffix(window).sorted()
        return sorted[sorted.count / 2] <= openUpTo / Double(fps)
    }
}
