import Foundation

/// This device's own rules for Share Microphone, beside MicrophonePolicy's, which both ends share
/// (docs/microphone-plan.md §3.3, §3.5): what a call or an engine that would not start does to the recording and when it
/// is tried again (`Hold`), how often and how soon the voice engine may be started again as the sound's route changes
/// (`Restarts`), the device's line of it in the Mac's log (`Report`), how often the Mac's word may start the recording over
/// (`Starts`), the device's auto-lock while it records (`lastUse`), and what the row adds then (`footnote`, `restless`).
/// Pure: Foundation only, checked by Tests/checks/mic-device. StreamClient+Microphone and AudioOutput carry them out.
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

    /// The voice engine stops itself each time the sound's configuration changes under it (a headset going from music to call
    /// quality as the microphone starts, one put on or taken off, an iPad's own microphone going into its voice mode), and is
    /// started again: at most `most` times in `window` seconds. A route that changes again at every start would have it
    /// started again for good, choppy and warm; past the limit the microphone stops, the row says so, and it is tried again as
    /// after any start that failed (`Hold`).
    ///
    /// Each start waits for the route to settle, `settle` seconds, twice as long at each one more in the window, and a start that
    /// fails is followed by the next: until 2026-12-25 it was started at once and given up at its first failure, and an iPad mini
    /// said "no microphone" within about a second of every start. A start that gives no sound at all in `silentAfter` seconds counts as
    /// one that failed, at most `mostSilent` times in a row.
    struct Restarts: Equatable {
        static let most = 5
        static let window: Double = 10
        static let settle: Double = 0.1
        static let silentAfter: Double = 2
        static let mostSilent = 2
        private(set) var times: [Double] = []
        /// Starts in a row that gave no sound.
        private(set) var silent = 0
        /// Which start of this recording the next one is, for the Mac's log (`Report`).
        private(set) var number = 1

        init() {}

        /// How long to wait before the engine may be started again, asked at `now` (seconds of a clock that never goes back) and
        /// counted; nil when it may not.
        mutating func again(at now: Double) -> Double? {
            times.removeAll { now - $0 >= Self.window }
            guard times.count < Self.most else { return nil }
            times.append(now)
            number += 1
            return Self.settle * pow(2, Double(times.count - 1))
        }

        /// The same after a start that gave no sound.
        mutating func againAfterSilence(at now: Double) -> Double? {
            guard silent < Self.mostSilent else { return nil }
            silent += 1
            return again(at: now)
        }

        /// The engine's sound comes.
        mutating func heard() { silent = 0 }
    }

    // MARK: The Mac's log

    /// What the device found at a start of its microphone, for its line in the Mac's log (StreamClient.noteForMac, to a paired
    /// Mac alone): the kind of input, never its name (a headset's can be a person's), and the sound's formats. On 2026-12-25 the
    /// log of a silent iPad held nothing of why.
    struct Report: Equatable {
        /// "the built-in microphone"; nil for a route without an input.
        var input: String?
        /// The hardware's channels and rate (the audio session's), and the rate asked of it.
        var channels = 0
        var rate: Double = 0
        var asked: Double = 0
        /// What the voice engine's input gives; 0 and 0 when it gives nothing.
        var engineChannels = 0
        var engineRate: Double = 0

        var words: String {
            "\(input ?? "no input"), \(channels) ch at \(Self.hertz(rate)) Hz (\(Self.hertz(asked)) asked), engine \(engineChannels) ch at \(Self.hertz(engineRate)) Hz"
        }
        private static func hertz(_ r: Double) -> Int { r.isFinite ? Int(min(max(r, 0), 1_000_000).rounded()) : 0 }

        /// Start `number` of a recording worked.
        func started(_ number: Int) -> String { "microphone start \(number) runs: \(words)" }
        /// It did not, or its engine stopped, or gave no sound: `why`, and whether another start follows.
        func ended(_ number: Int, why: String, again: Bool) -> String {
            "microphone start \(number) ended, \(again ? "trying again" : "given up"): \(why); \(words)"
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
