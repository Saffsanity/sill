import Foundation

/// This device's own rules for Share Microphone, beside MicrophonePolicy's, which both ends share
/// (docs/microphone-plan.md §3.3, §3.5): what a call or an engine that would not start does to the recording and when it
/// is tried again (`Hold`), how often the voice engine may be made again as the sound's route changes (`Restarts`), how
/// often the Mac's word may start the recording over (`Starts`), the device's auto-lock while it records (`lastUse`), and
/// what the row adds then (`footnote`, `restless`). Pure: Foundation only, checked by Tests/checks/mic-device.
/// StreamClient+Microphone and AudioOutput carry them out.
enum DeviceMicrophone {
    // MARK: A call, and trying again

    /// What keeps this device's microphone from recording although the Mac wants it.
    ///
    /// iOS does not promise an interruption's end, so nothing waits for it: whatever says the microphone may be free
    /// again (Sill back in front, the switch turned on, a new session, a headset come or gone) has it tried again
    /// (`lookAgain`), and while Sill stays in front and the Mac wants it, so does every `lookEvery` seconds of a call.
    /// Should the call still be on, the engine does not start, nothing goes to the Mac, and the row reads "Paused during the
    /// call" all the while.
    struct Hold: Equatable {
        static let lookEvery: Double = 15

        enum Why: Equatable {
            /// An audio interruption (a call, Siri, another app's recording), as far as iOS has said.
            case call
            /// The voice engine would not start, or its route never settled (`Restarts`).
            case noMicrophone
            /// The Mac stopped and started it over and over (`Starts`): it rests.
            case restless
        }
        private(set) var why: Why?
        /// The microphone is being tried again: nothing is taken to hold it, though nothing shows yet that it is free.
        private(set) var trying = false

        init() {}

        /// Nothing records while it stands.
        var stands: Bool { why != nil && !trying }
        var interrupted: Bool { stands && why == .call }
        var failed: Bool { stands && why == .noMicrophone }
        var rests: Bool { stands && why == .restless }

        /// iOS: an interruption began.
        mutating func began() { why = .call; trying = false }

        /// iOS: it ended.
        mutating func ended() { self = Hold() }

        /// The Mac's word started it over once too often (`Starts`).
        mutating func startedTooOften() { why = .restless; trying = false }

        /// Something says the microphone may be free again. True when there was something to try again.
        mutating func lookAgain() -> Bool {
            guard stands else { return false }
            trying = true
            return true
        }

        /// The voice engine started: nothing holds it, whatever iOS said last.
        mutating func started() { self = Hold() }

        /// The voice engine did not start: the call is still on, if one was the last thing known; else no microphone.
        mutating func startFailed() {
            if why != .call { why = .noMicrophone }
            trying = false
        }

        /// What the row and the Mac's offer say holds it. While the engine is being started (`starting`) that is what held
        /// it last, until the engine runs: neither hears of a pause gone and back at every try of a call that is still on.
        /// Free as far as anyone knows, and nothing starting (the Mac's app stopped using it meanwhile): nothing.
        func told(starting: Bool) -> Why? { stands || starting ? why : nil }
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

    // MARK: A Mac that keeps stopping it

    /// The recording starts and stops at the Mac's word (kind 16: an app uses Sill Microphone, or none does), and a Mac whose
    /// word keeps turning would have it begin again and again, each time a new voice engine here and a new decoder there,
    /// and never a sound: on 2026-12-22 one did, six times in 1.3 s, each minute anew. At most `limit` starts in `span`
    /// seconds; past that the microphone rests for `rest` seconds, the Mac hears a pause, and the row says why
    /// (`restless`). Whatever the person does starts it afresh, and so does a new session. A Mac before 0.7.2 refuses the
    /// seventh start in a minute, and that refusal never ended: five and a minute's rest never reach it.
    struct Starts: Equatable {
        static let limit = 5
        static let span: Double = 10
        static let rest: Double = 60
        private(set) var made: [Double] = []

        init() {}

        /// Whether the recording may start at `now` (seconds of a clock that never goes back); counted when it may.
        mutating func start(at now: Double) -> Bool {
            made.removeAll { now - $0 >= Self.span }
            guard made.count < Self.limit else { return false }
            made.append(now)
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
        heard ? words + sentenceGap + awake(device: device) : words
    }

    static func restless(mac: String) -> String {
        String(localized: "\(mac) kept stopping this microphone, so it rests for a minute. Turn this off and on to try again now.")
    }

    static func awake(device: String) -> String { String(localized: "This \(device) stays awake meanwhile.") }
}

/// Between two sentences joined into one footnote: a space in English, none in Chinese and Japanese.
private var sentenceGap: String {
    String(localized: "SentenceGap", defaultValue: " ", comment: "Between two sentences joined into one footnote: a space in English; empty in Chinese.")
}
