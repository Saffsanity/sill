import Foundation

/// The log's one line on whether an app that records from Sill Microphone gets the device's sound, and when it does not,
/// where it stops (docs/microphone-plan.md §13), as CameraWatch says it of the camera. On 2026-12-22 the log of a
/// recording that heard nothing held only "is Sill Microphone's input now", six times. Fed once a second by
/// MicrophoneReceiver while an app records and a device is asked for its microphone; Foundation only, checked with swiftc
/// (Tests/checks/mic-feed).
///
/// - The device's sound comes and the feed's timeline moves, for `soundAfter` seconds: said once for each use.
/// - `nothingAfter` seconds without a recording, or with one and no sound: said once, naming which. (Sound that came and
///   stopped is MicrophonePolicy.Host's own line.)
/// - The sound comes and the feed's timeline stands still for `stillAfter` seconds: said, and the feed is started again
///   (MicrophoneFeedPolicy.stood).
struct MicrophoneWatch: Equatable {
    /// One second of the path.
    struct Second: Equatable {
        var device: String
        /// The device's recording began, and its packets that came in this second.
        var recording: Bool
        var packets: Int
        /// The feed's timeline is not where it was a second ago.
        var moved: Bool
        /// From the device's microphone to Sill Microphone.
        var delayMs: Int
    }

    static let soundAfter = 2
    static let nothingAfter = 3
    static let stillAfter = 3

    private var device: String?
    private var sound = 0, nothing = 0, still = 0
    private var soundSaid = false, nothingSaid = false

    init() {}

    /// The second just closed (nil: no device is asked): the line to log, if any, and whether the feed stands still.
    mutating func second(_ s: Second?) -> (line: String?, stands: Bool) {
        guard let s else {
            self = MicrophoneWatch()
            return (nil, false)
        }
        if s.device != device {
            self = MicrophoneWatch()
            device = s.device
        }
        guard s.recording, s.packets > 0 else {
            sound = 0
            still = 0
            nothing += 1
            guard nothing >= Self.nothingAfter, !nothingSaid, !soundSaid else { return (nil, false) }
            nothingSaid = true
            return (s.recording ? "Microphone: \(s.device) records, but none of its sound has come in \(Self.nothingAfter) s."
                    : "Microphone: \(s.device) was asked for its microphone, and hasn’t started it in \(Self.nothingAfter) s.", false)
        }
        nothing = 0
        guard s.moved else {
            sound = 0
            still += 1
            guard still >= Self.stillAfter else { return (nil, false) }
            still = 0
            return ("Microphone: \(s.device)’s sound comes, but Sill Microphone’s feed on this Mac stands still; Sill starts it again.", true)
        }
        still = 0
        sound += 1
        guard sound >= Self.soundAfter, !soundSaid else { return (nil, false) }
        soundSaid = true
        return ("Microphone: \(s.device)’s sound goes into Sill Microphone: \(s.packets) packets a second, \(s.delayMs) ms behind.", false)
    }
}
