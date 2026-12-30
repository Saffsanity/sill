import Foundation

/// How long the frames of a second took on the Mac, in the parts they are made of (HEVCEncoder adds each frame as it comes back
/// from the encoder; Stats for Nerds takes the second's sums, the log's line gets each part by name):
///
///     macOS hands the picture over ... its own turn in the encoder begins ... it is back, encoded
///     |------------- enc.wait -------------|------------ enc.ms ------------|
///     |--------------------- captured to encoded ---------------------------|
///
/// The capture's own stamp on a picture is not when it was handed over: it is the refresh of the Mac's screen the picture is for,
/// about 4 ms later, since macOS hands one over before it shows it. Until 2026-12-30 "captured to encoded" was counted from that
/// stamp, so it came out shorter than the time in the encoder it is meant to hold, in 93 of 100 seconds of motion, and below 0 it
/// was called 0. From the stamp it is another number, `enc.age`: how far behind the Mac's own screen the frame is as it leaves,
/// below 0 when it leaves sooner.
///
/// Pure: Tests/checks/encode-times. Times are seconds by one clock, the system's uptime (CACurrentMediaTime, the capture's stamps).
struct EncodeTimes: Equatable {
    struct Parts: Equatable {
        /// From macOS handing the picture over until its own turn in the encoder: held for its slot of a slower stream
        /// (EvenCap), in the mailbox, and beside the frame before it (EncoderSecondPlace).
        var wait: Double
        /// From macOS handing it over until it was back.
        var whole: Double
        /// From the refresh it is for until it was back.
        var age: Double
    }

    /// `turn`: how long the encoder had it to itself, ending at `back`.
    static func parts(handed: Double, refresh: Double, turn: Double, back: Double) -> Parts {
        Parts(wait: back - turn - handed, whole: back - handed, age: back - refresh)
    }

    private var turns = 0, turnSum = 0.0, turnMost = 0.0
    private var wholes = 0, wholeSum = 0.0, wholeMost = 0.0

    /// A frame came back; `parts` nil for one encoded once more, which nothing handed over.
    mutating func add(turn: Double, _ parts: Parts?) {
        turns += 1; turnSum += turn; turnMost = max(turnMost, turn)
        guard let parts else { return }
        wholes += 1; wholeSum += parts.whole; wholeMost = max(wholeMost, parts.whole)
    }

    /// The average and the longest since the last call, of a frame's turn and of captured to encoded (nil when every one was
    /// encoded once more), in milliseconds; nil when none came back. Counting starts again.
    mutating func take() -> (averageMs: Double, longestMs: Double, ageMs: Double?, oldestMs: Double?)? {
        let t = self
        self = EncodeTimes()
        guard t.turns > 0 else { return nil }
        return (t.turnSum / Double(t.turns) * 1000, t.turnMost * 1000,
                t.wholes > 0 ? t.wholeSum / Double(t.wholes) * 1000 : nil, t.wholes > 0 ? t.wholeMost * 1000 : nil)
    }
}
