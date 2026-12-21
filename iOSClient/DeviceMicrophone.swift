import Foundation

/// This device's own rules for Share Microphone, beside MicrophonePolicy's, which both ends share
/// (docs/microphone-plan.md §3.3, §3.5): what a call or an engine that would not start does to the recording and when it
/// is tried again (`Hold`), how often the voice engine may be made again as the sound's route changes (`Restarts`), the
/// device's auto-lock while it records (`lastUse`), and what the row adds then (`footnote`). Pure: Foundation only,
/// checked by Tests/checks/mic-device. StreamClient+Microphone and AudioOutput carry them out.
enum DeviceMicrophone {
    // MARK: A call, and trying again

    /// What keeps this device's microphone from recording although the Mac wants it: an audio interruption (a call, Siri,
    /// another app's recording), or a voice engine that would not start.
    ///
    /// iOS does not promise an interruption's end, so nothing waits for it: whatever says the microphone may be free
    /// again (Sill back in front, the switch turned on, a new session, a headset come or gone) has it tried again
    /// (`lookAgain`). Should the call still be on, the engine does not start, and the row reads "Paused during the call"
    /// as before, until the next look.
    struct Hold: Equatable {
        /// An interruption holds the audio, as far as iOS has said.
        private(set) var interrupted = false
        /// The voice engine would not start, or its route never settled (`Restarts`).
        private(set) var failed = false
        /// Being tried again after an interruption whose end never came: an engine that does not start now means the
        /// call is still on, not that there is no microphone.
        private(set) var retrying = false

        init() {}

        /// Nothing records while either stands.
        var stands: Bool { interrupted || failed }

        /// iOS: an interruption began.
        mutating func began() { interrupted = true; retrying = false }

        /// iOS: it ended.
        mutating func ended() { self = Hold() }

        /// Something says the microphone may be free again. True when there was something to try again.
        mutating func lookAgain() -> Bool {
            guard stands else { return false }
            let call = interrupted
            self = Hold()
            retrying = call
            return true
        }

        /// The voice engine started.
        mutating func started() { retrying = false }

        /// The voice engine did not start.
        mutating func startFailed() {
            if retrying { interrupted = true } else { failed = true }
            retrying = false
        }
    }

    // MARK: A route that won't settle

    /// The voice engine is made again each time the sound's output changes its configuration under it (a headset going
    /// from music to call quality as the microphone starts, one put on or taken off): at most `most` times in `window`
    /// seconds. A route that changes again at every start would have it made again for good, choppy and warm; past the
    /// limit the microphone stops, the row says so, and it is tried again as after any start that failed (`Hold`).
    struct Restarts: Equatable {
        static let most = 5
        static let window: Double = 10
        private(set) var times: [Double] = []

        init() {}

        /// Whether the engine may be made again at `now` (seconds of a clock that never goes back); counted when it may.
        mutating func again(at now: Double) -> Bool {
            times.removeAll { now - $0 >= Self.window }
            guard times.count < Self.most else { return false }
            times.append(now)
            return true
        }
    }

    // MARK: Awake

    /// When the microphone last counted as the person's use (DeviceIdlePolicy.Uses.microphone; docs/microphone-plan.md
    /// §3.3 rule 9, question 10): now while it records, so a call where the person only talks never locks the device;
    /// after it, the moment it stopped (`stoppedAt`), nil when it never recorded. All systemUptime.
    static func lastUse(recording: Bool, stoppedAt: Double?, now: Double) -> Double? { recording ? now : stoppedAt }

    // MARK: Words

    /// The row's words (MicrophonePolicy.row's `footnote`), with what this device does meanwhile added while the Mac
    /// hears its microphone (`heard`).
    static func footnote(_ words: String, heard: Bool, device: String) -> String {
        heard ? words + " " + awake(device: device) : words
    }

    static func awake(device: String) -> String { "This \(device) stays awake meanwhile." }
}
