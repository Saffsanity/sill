/// When the Mac stops sending silence (docs/audio-plan.md, "Silence is not sent"). An app that
/// plays nothing still delivers buffers, every sample zero, a hundred packets a second of them: the device kept its
/// sound hardware on, and its Wi-Fi awake, for a whole session of silence.
///
/// - Only pure silence counts: every sample of a buffer exactly zero. The quietest sound is sent as before.
/// - After `after` seconds of it nothing more is encoded or sent (`rest`), while the capture goes on, so the first sound
///   is seen as it comes.
/// - The buffer that holds the first sound goes out whole and at once (`wake`), as a new segment, behind a packet's worth
///   of the silence before it (AudioPacketizer.lead): the codec's priming and the device's 5 ms fade in fall on that silence, never on
///   the sound.
/// - Only while every device that plays the sound says it takes it (`Hello.soundRests`: it holds a sound that wakes its
///   output until the output runs, AudioPlayout's rule 15). With an older device listening the silence goes on, as before.
/// - A new source carries a rest on (`sourceChanged`): the app picked next is as quiet until it plays.
///
/// Pure (Tests/checks/audio-packetizer). Times are the host clock's seconds, as the buffers'.
struct AudioQuiet {
    /// Silence for this long, then nothing.
    static let after = 10.0

    enum Step: Equatable {
        /// Encoded and sent, as ever.
        case send
        /// Nothing of it goes out.
        case rest
        /// It goes out at once, as a new segment behind a packet of silence.
        case wake
    }

    /// Nothing is sent now.
    private(set) var resting = false
    /// The first buffer of the silence there is now.
    private var silentSince: Double?

    init() {}

    static func silent(_ samples: [Float]) -> Bool { samples.allSatisfy { $0 == 0 } }

    /// One buffer, from its first frame to its end. `allowed`: every device that plays the sound takes a rest.
    mutating func take(silent: Bool, from: Double, to: Double, allowed: Bool) -> Step {
        guard silent else {
            silentSince = nil
            return end()
        }
        let since = silentSince ?? from
        silentSince = since
        guard allowed else { return end() }
        if resting { return .rest }
        guard to - since >= Self.after else { return .send }
        resting = true
        return .rest
    }

    private mutating func end() -> Step {
        guard resting else { return .send }
        resting = false
        return .wake
    }

    /// Another source, or the same one started again: its silence is counted from its own first buffer, unless nothing is
    /// sent now, which stays so until it plays.
    mutating func sourceChanged() { silentSince = nil }
}
