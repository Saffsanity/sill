import Foundation

/// When macOS stops the screen capture by itself, the host starts again what streamed. Before this rule it selected
/// nothing at every stop, and only a device's pick started a capture again: a Mac mini whose capture the system
/// stopped (−3821), whose connection to the capture service was then interrupted (−3805), streamed nothing for 4 h 40
/// min until Sill was quit and reopened (a report by mail, 2026-11-29); another, whose capture macOS stopped six times
/// in 20 minutes, streamed again each time only when its device connected again or picked (issue #318, a comment of
/// 2026-11-29).
///
/// The rule, events in and decisions out, the clock the caller's (seconds; one that goes back counts as no time):
/// - **Which stops** (`cause`, `retried`): ScreenCaptureKit's code says why. macOS stopping it (−3821), its connection
///   to the capture service interrupted or lost (−3805, −3804), what it captured gone (−3815, −3814, −3813: a window or
///   a display), a start, a stop or a look that did not answer in time (AnswerWithin), and any code the rule does not
///   know are started again. A person's stop at the Mac (−3817: macOS's menu bar control for screen sharing) and a
///   permission refused (−3801, −3803) are not: nothing streams until a device picks again, and the Mac says why.
/// - **Not while** (`Context`): no device is connected, this Mac is locked or another user is on its screen (LockPolicy
///   decides what streams then: the placeholder, and what comes back after the unlock), or the host quits. At a stop the
///   host then selects nothing, as it always did; at a try's time it leaves what streams to the lock (its placeholder,
///   which it may have put up meanwhile, is never stopped from here).
/// - **When** (`delays`): the first try 0.25 s after the stop (a user switch's lock reading lands 0.12 s after its
///   displays go, 2026-11-01), each next one 1, 2, 4, 8 and 15 s after the one before failed: six tries in about half a
///   minute. Each reads the windows and the displays afresh first, and wakes a display that reads asleep (the host's
///   part, through DisplayActivity). The first restarts the source in place (`restartsInPlace`: the devices keep their
///   last picture for that moment, as at any restart), but after an interrupted connection to the capture service,
///   whose next start can take seconds, nothing is selected first and the devices are told at once.
/// - **Counted** (`tries`): a try made, and a stop within `lasted` of a start, count on; a stream that ran `lasted` or
///   longer before it stopped begins a new count. So a capture that macOS stops every few minutes is started again
///   every time, and one that dies at once is not hammered.
/// - **What** (`Wanted`): what streamed when it stopped, the Desktop or a window. A device's pick of something else
///   meanwhile ends the plan (the person chose, and the pick is served as always). A window a fresh look does not find
///   is not tried again (nothing, with the truth said; a device's own rule asks for the Desktop then); the Desktop goes
///   to a display that is there (the catalog's choice: the stop a device chose if it is there, else the main display),
///   and with no display at all the rule waits for one (`waitingForDisplay`).
/// - **Giving up** (`gaveUp`): after the sixth try, saying why in the log and in the menu. A capture service that does
///   not answer (no answer in time, or its connection interrupted) is cured for certain only by a new process (the mail's
///   Mac captured at once after Sill was reopened), so the words say to quit and reopen Sill; for anything else a pick on
///   a device tries again. A device's pick, a new connection's included, is served as always, and a change of the
///   displays makes one more try.
/// Pure: Foundation only; checked with swiftc (Tests/checks/capture-restart).
struct CaptureRestart {
    // MARK: Why it stopped

    /// ScreenCaptureKit's error domain (SCStreamErrorDomain).
    static let streamErrorDomain = "com.apple.ScreenCaptureKit.SCStreamErrorDomain"

    /// Why a capture stopped, or a start failed.
    enum Cause: Equatable {
        /// −3821 (systemStoppedStream): macOS stopped it.
        case system
        /// −3805 (failedApplicationConnectionInterrupted), −3804 (…Invalid): the connection to the capture service.
        case interrupted
        /// −3815 (noCaptureSource), −3814 (noDisplayList), −3813 (noWindowList): what it captured is gone.
        case gone
        /// −3817 (userStopped): a person stopped it at the Mac (the menu bar's control for screen sharing).
        case person
        /// −3801 (userDeclined), −3803 (missingEntitlements): Sill may not record the screen.
        case permission
        /// A start, a stop or a look that did not answer in time (AnswerWithin.NoAnswer).
        case noAnswer
        /// Any other domain and code (a nil error from macOS reads as Foundation._GenericObjCError 0).
        case other(String, Int)
    }

    static func cause(domain: String, code: Int) -> Cause {
        if domain == AnswerWithin.NoAnswer.domain { return .noAnswer }
        guard domain == streamErrorDomain else { return .other(domain, code) }
        switch code {
        case -3821: return .system
        case -3805, -3804: return .interrupted
        case -3815, -3814, -3813: return .gone
        case -3817: return .person
        case -3801, -3803: return .permission
        default: return .other(domain, code)
        }
    }

    /// Whether a stop for this reason is started again.
    static func retried(_ cause: Cause) -> Bool {
        switch cause {
        case .person, .permission: return false
        case .system, .interrupted, .gone, .noAnswer, .other: return true
        }
    }

    /// The code's words in a line, "SCStreamErrorDomain -3821" (the domain's last part); nil for AnswerWithin's own,
    /// whose cause's words say it all.
    static func codeWords(domain: String, code: Int) -> String? {
        if domain == AnswerWithin.NoAnswer.domain { return nil }
        let short = domain.split(separator: ".").last.map(String.init) ?? domain
        return "\(short.isEmpty ? domain : short) \(code)"
    }

    /// The cause in a line's words.
    static func words(_ cause: Cause) -> String {
        switch cause {
        case .system: return "macOS stopped it"
        case .interrupted: return "its connection to macOS’s screen capture was interrupted"
        case .gone: return "what it captured is gone"
        case .person: return "stopped on this Mac, not by macOS"
        case .permission: return "Sill may not record the screen"
        case .noAnswer: return "macOS’s screen capture didn’t answer"
        case .other: return "it stopped"
        }
    }

    // MARK: The state

    /// What to start again.
    enum Wanted: Equatable {
        case desktop
        case window(UInt32)
    }

    /// Whether the lock stops the rule for `wanted` (Context's `locked`): only what the lock withholds. A Desktop while
    /// this session's own lock screen streams (`lockScreenStreams`: screen locked, LockPolicy's `display`) is started
    /// again as when unlocked, so a lid closed under it gets its picture on Sill's display (Noah's third try of
    /// 2026-12-15, 23:01:47: the capture lost the closed screen 0.1 s before macOS locked, the try at 0.25 s found the
    /// Mac locked and ended the rule, and nothing streamed until a new connection). A window, the placeholder, or
    /// anything off console stops as before.
    static func lockStops(_ wanted: Wanted?, locked: Bool, lockScreenStreams: Bool) -> Bool {
        locked && !(wanted == .desktop && lockScreenStreams)
    }

    /// What the host is doing as an event comes.
    struct Context: Equatable {
        /// Devices connected.
        var devices: Int
        /// This Mac locked, or another user, the login window or nobody on its console (LockPolicy's `locked`).
        var locked: Bool
        /// The host is quitting.
        var quitting: Bool
    }

    enum Phase: Equatable {
        /// Nothing planned: a stream runs, or nothing is wanted.
        case idle
        /// A try is due, or under way.
        case trying
        /// The Desktop found no display: a change of the displays tries again.
        case waitingForDisplay
        /// The tries are spent: a pick, a new connection's or a change of the displays tries again.
        case gaveUp
        /// A person's stop, or a permission refused: nothing until a device picks.
        case stoppedHere(Cause)
    }

    /// What the host does after an event.
    struct Decision: Equatable {
        /// Select nothing now, as the host did at every stop before this rule: nothing streams, the devices are told.
        var deselect = false
        /// A try of `wanted`, this many seconds from now; nil: none due.
        var tryIn: TimeInterval?
        /// The line for the log; nil: none.
        var line: String?
    }

    /// The waits before the first try and each next one: six tries in about half a minute.
    static let delays: [TimeInterval] = [0.25, 1, 2, 4, 8, 15]
    static var maxTries: Int { delays.count }
    /// A stream that ran this long before it stopped begins a new count (the sound's rule has the same 10 s).
    static let lasted: TimeInterval = 10
    /// How often the displays are looked at while the rule waits for a change of them (`watchesDisplays`).
    static let displayLook: TimeInterval = 2

    private(set) var phase: Phase = .idle
    /// What is started again, and its words in a line ("the whole desktop", a window's title).
    private(set) var wanted: Wanted?
    private(set) var what = ""
    /// Tries made in this count.
    private(set) var tries = 0
    /// Why the last stop, or the last try, failed.
    private(set) var lastCause: Cause?
    /// The last try started its stream (which then stopped again within `lasted`).
    private(set) var lastTryStarted = false
    /// When this count's first stop came, and when the last stream started.
    private(set) var countFrom: TimeInterval?
    private(set) var startedAt: TimeInterval?
    /// The plan's number, new at every event that plans or ends one: a try due from an older plan is not made (`due`).
    private(set) var plan = 0

    /// macOS refused the last capture for want of the permission (`.permission`): until one starts. A pick doesn't end it, as it
    /// ends the plan and its words: a device asks for the Desktop by itself every ten seconds while nothing streams, and each
    /// ask fails the same way (#505).
    private(set) var refused = false

    /// Whether macOS keeps Sill from recording the screen: what the last capture met, or its answer when asked (`allowed`,
    /// CGPreflightScreenCaptureAccess), which can still be yes in a process that was refused. Never while something streams,
    /// which says more than either.
    static func recordingOff(refused: Bool, allowed: Bool, streams: Bool) -> Bool { !streams && (refused || !allowed) }

    /// A capture asked for by a pick, a settings change, anything but the rule's own tries did not start.
    mutating func startFailed(_ cause: Cause) { if cause == .permission { refused = true } }

    /// The host looks at the displays every `displayLook` while this says so, and tells `displaysChanged`.
    var watchesDisplays: Bool { wanted != nil && (phase == .waitingForDisplay || phase == .gaveUp) }

    // MARK: Events

    /// A capture that had started stopped by itself (`cause`, its code's words `code`), while `wanted` streamed (nil:
    /// nothing the rule starts again: the placeholder, nothing at all).
    mutating func stopped(_ cause: Cause, code: String?, wanted: Wanted?, what: String, context: Context,
                          at now: TimeInterval) -> Decision {
        let ran = startedAt.map { max(0, now - $0) }
        startedAt = nil
        plan += 1
        // A stream that ran long enough, or none seen to start: a new count.
        if ran.map({ $0 >= Self.lasted }) ?? true {
            tries = 0
            countFrom = now
            lastTryStarted = false
        }
        if countFrom == nil { countFrom = now }
        lastCause = cause
        startFailed(cause)
        self.wanted = wanted
        self.what = what
        guard wanted != nil, !context.quitting else { phase = .idle; return Decision(deselect: !context.quitting) }
        guard context.devices > 0 else { phase = .idle; return Decision(deselect: true) }
        guard !context.locked else { phase = .idle; return Decision(deselect: true, line: Self.lockedLine) }
        guard Self.retried(cause) else {
            phase = .stoppedHere(cause)
            return Decision(deselect: true, line: Self.notRetriedLine(cause, code: code))
        }
        guard tries < Self.maxTries else { return giveUp(at: now, deselect: true) }
        phase = .trying
        let delay = Self.delays[tries]
        return Decision(deselect: !Self.restartsInPlace(cause), tryIn: delay,
                        line: "Capture: \(Self.words(cause))\(Self.inParens(code)); starting \(what) again in "
                        + "\(AnswerWithin.words(delay)) (try \(tries + 1) of \(Self.maxTries)).")
    }

    /// Whether the try after a stop for this reason restarts the source in place: `active` still names it, so the devices
    /// keep their last picture for that moment, as at any restart (a settings change, a rotation). Not when the
    /// connection to the capture service was interrupted or did not answer: its next start can take seconds, so nothing
    /// is selected first and the devices are told at once that nothing streams.
    static func restartsInPlace(_ cause: Cause) -> Bool {
        switch cause {
        case .interrupted, .noAnswer: return false
        default: return true
        }
    }

    /// A try's time came, for the plan it was made for: whether to make it now (its number), and what to do otherwise.
    mutating func due(plan p: Int, context: Context, at now: TimeInterval) -> (tryNumber: Int?, decision: Decision) {
        guard p == plan, phase == .trying, wanted != nil else { return (nil, Decision()) }
        if context.quitting { end(); return (nil, Decision()) }
        if context.devices == 0 { end(); return (nil, Decision()) }
        if context.locked { end(); return (nil, Decision(line: Self.lockedLine)) }    // the lock's placeholder, if up, stays
        tries += 1
        return (tries, Decision())
    }

    /// Just before a try's select, after its looks: nil when it goes on; else the plan ends as `due` would end it, or
    /// has ended already (a pick or a start meanwhile: nothing more to do).
    mutating func recheck(context: Context) -> Decision? {
        guard phase == .trying else { return Decision() }
        if context.quitting || context.devices == 0 { end(); return Decision() }
        if context.locked { end(); return Decision(line: Self.lockedLine) }
        return nil
    }

    /// Whether a try wakes the display first, as a key would (DisplayActivity): the display it starts on reads asleep
    /// (the Desktop's, else the main display), or none is on at all; never while the lock keeps a device's activity
    /// from waking it (LockPolicy's `wakeOnActivity`). A test host counts instead of declaring.
    static func wakesFirst(displayAsleep: Bool, noDisplay: Bool, wakeAllowed: Bool) -> Bool {
        wakeAllowed && (displayAsleep || noDisplay)
    }

    /// How a try went.
    enum Outcome: Equatable {
        /// Its stream started.
        case started
        /// It did not start: why, and the code's words.
        case failed(Cause, code: String?)
        /// The window is gone from a fresh look.
        case gone
        /// The Desktop: no display is on.
        case noDisplay
    }

    /// The outcome of the try `due` let the host make (nothing when that plan has ended meanwhile).
    mutating func tried(_ outcome: Outcome, context: Context, at now: TimeInterval) -> Decision {
        guard phase == .trying else { return Decision() }
        switch outcome {
        case .started:
            return started(at: now)
        case .failed(let cause, let code):
            lastCause = cause
            startFailed(cause)
            lastTryStarted = false
            plan += 1
            guard Self.retried(cause) else {
                phase = .stoppedHere(cause)
                return Decision(deselect: true, line: Self.notRetriedLine(cause, code: code))
            }
            guard tries < Self.maxTries else { return giveUp(at: now, deselect: true) }
            let delay = Self.delays[tries]
            return Decision(tryIn: delay, line: "Capture: \(what) didn’t start again (\(Self.words(cause))\(Self.inParens(code, joined: ", ")));"
                            + " trying again in \(AnswerWithin.words(delay)) (try \(tries + 1) of \(Self.maxTries)).")
        case .gone:
            let line = "Capture: \(what) is gone; nothing to start again."
            end()
            return Decision(deselect: true, line: line)
        case .noDisplay:
            phase = .waitingForDisplay
            plan += 1
            return Decision(deselect: true, line: "Capture: no display is on; \(what) starts again when one is.")
        }
    }

    /// A capture's stream started: the rule's own try, a device's pick, anything. Ends the plan; after tries, says so.
    mutating func started(at now: TimeInterval) -> Decision {
        startedAt = now
        refused = false
        let was = phase
        phase = .idle
        plan += 1
        switch was {
        case .trying:
            lastTryStarted = true
            let since = countFrom.map { AnswerWithin.words(Self.tenths(max(0, now - $0))) } ?? "0 s"
            return Decision(line: "Capture: \(what) streams again, \(since) after the capture stopped (try \(tries) of \(Self.maxTries)).")
        case .waitingForDisplay, .gaveUp:
            return Decision(line: "Capture: \(what) streams again.")
        case .idle, .stoppedHere:
            return Decision()
        }
    }

    /// A device picked `source` (nil: nothing). Another source than the plan's ends the plan (the person chose; their
    /// pick is served as always); the same one is served as a pick, and its start ends the plan anyway. Any pick ends a
    /// person's stop's wait.
    mutating func picked(_ source: Wanted?) {
        switch phase {
        case .idle: return
        case .stoppedHere: end()
        case .trying, .waitingForDisplay, .gaveUp: if source != wanted { end() }
        }
    }

    /// The displays changed while the rule waits for a display or has given up: one more try, at once.
    mutating func displaysChanged(context: Context, at now: TimeInterval) -> Decision {
        guard watchesDisplays, context.devices > 0, !context.locked, !context.quitting else { return Decision() }
        plan += 1
        phase = .trying
        tries = min(tries, Self.maxTries - 1)
        return Decision(tryIn: 0, line: "Capture: the displays changed; trying \(what) again.")
    }

    /// No device is connected any more: nothing is wanted, and the next one begins a new count.
    mutating func devicesLeft() {
        end()
        tries = 0
        countFrom = nil
        lastTryStarted = false
    }

    private mutating func end() {
        phase = .idle
        wanted = nil
        plan += 1
    }

    private mutating func giveUp(at now: TimeInterval, deselect: Bool) -> Decision {
        phase = .gaveUp
        plan += 1
        let spent = countFrom.map { AnswerWithin.words(Self.tenths(max(0, now - $0))) } ?? "0 s"
        let head = "Capture: gave up on \(what) after \(tries) tries in \(spent)"
        switch gaveUpReason {
        case .noAnswer:
            return Decision(deselect: deselect, line: head + ": macOS’s screen capture isn’t answering Sill. Quit and reopen Sill to stream again.")
        case .keepsStopping:
            return Decision(deselect: deselect, line: head + ": macOS keeps stopping it. A pick on a device tries again.")
        case .other:
            return Decision(deselect: deselect, line: head + " (\(lastCause.map(Self.words) ?? "it stopped")). A pick on a device tries again.")
        }
    }

    private enum GaveUpReason { case noAnswer, keepsStopping, other }

    /// Why the rule gave up, as its words say it: a capture service that does not answer (only a new process is
    /// certain to cure it), a capture that keeps stopping, or anything else.
    private var gaveUpReason: GaveUpReason {
        switch lastCause {
        case .noAnswer?, .interrupted?: return .noAnswer
        default: return lastTryStarted ? .keepsStopping : .other
        }
    }

    // MARK: Words

    /// The menu's words under "… Connected" now (StatusText), nil for its own ("Pick a window on the device…").
    var note: String? {
        switch phase {
        case .idle:
            return nil
        case .trying:
            switch lastCause {
            case .interrupted?, .noAnswer?: return String(localized: "macOS’s screen capture was interrupted. Starting it again…")
            default: return String(localized: "macOS stopped the capture. Starting it again…")
            }
        case .waitingForDisplay:
            return String(localized: "No display is on. The desktop streams again when one is.")
        case .gaveUp:
            switch gaveUpReason {
            case .noAnswer: return String(localized: "macOS’s screen capture isn’t answering. Quit and reopen Sill to stream again.")
            case .keepsStopping: return String(localized: "macOS keeps stopping the capture. Pick a window on the device to try again.")
            case .other: return String(localized: "The capture couldn’t start again. Pick a window on the device to try again.")
            }
        case .stoppedHere(let cause):
            return cause == .person
                ? String(localized: "Screen sharing was stopped on this Mac. Pick a window on the device to stream again.")
                : String(localized: "Sill can’t record the screen. Allow it in System Settings › Privacy & Security › Screen & System Audio Recording.")
        }
    }

    static let lockedLine = "Capture: not starting it again: this Mac is locked or another user is on its screen, and the lock decides what streams."

    static func notRetriedLine(_ cause: Cause, code: String?) -> String {
        switch cause {
        case .person:
            return "Capture: \(words(cause))\(inParens(code)); Sill won’t start it again until a device picks something."
        default:
            return "Capture: \(words(cause))\(inParens(code)); Sill won’t start it again until it may."
        }
    }

    /// " (SCStreamErrorDomain -3821)", or with `joined` before it inside parentheses already open; "" for none.
    private static func inParens(_ code: String?, joined: String? = nil) -> String {
        guard let code, !code.isEmpty else { return "" }
        if let joined { return joined + code }
        return " (\(code))"
    }

    /// Seconds to the tenth, for a line.
    static func tenths(_ s: TimeInterval) -> TimeInterval { (s * 10).rounded() / 10 }

    // MARK: TEST ONLY: the test pattern's capture, scripted

    /// TEST ONLY: `SILL_TEST_CAPTURE_STOP` on a --synthetic host scripts its test pattern's next starts as macOS's
    /// capture can go, so the rule's tries, spacing, giving up and words run in a gate with no capture at all: each
    /// start takes the next step. Honoured only by a --synthetic host; anywhere else one line says it is ignored.
    struct Script: Equatable {
        enum Step: Equatable {
            /// `ok`: the start runs as it would.
            case run
            /// `SECONDS:CODE`: it runs, then stops by itself that long after its start, with that SCStreamErrorDomain code.
            case stopAfter(TimeInterval, Int)
            /// `start:CODE`: the start fails with that SCStreamErrorDomain code.
            case failStart(Int)
            /// `hang`: the start never answers; it is waited for `hangAnswer`, as a real one is for 5 s (AnswerWithin).
            case hang
        }

        static let variable = "SILL_TEST_CAPTURE_STOP"
        /// At most this many steps in all, `*N` counted out.
        static let maxSteps = 64
        /// How long a test pattern's start that never answers is waited for: a real start's 5 s would make a gate's six
        /// tries half a minute longer.
        static let hangAnswer: TimeInterval = 1

        private(set) var steps: [Step]

        /// The next start's step; nil once the script is spent (a start then runs as it would).
        mutating func next() -> Step? { steps.isEmpty ? nil : steps.removeFirst() }

        /// Steps separated by commas, each `ok`, `hang`, `start:CODE` or `SECONDS:CODE` (0 to 600 s), any of them
        /// followed by `*N` for N of it; nil for anything else, an empty script or more than `maxSteps`.
        static func parse(_ raw: String) -> Script? {
            var steps: [Step] = []
            for part in raw.split(separator: ",", omittingEmptySubsequences: false) {
                var text = part.trimmingCharacters(in: .whitespaces)
                var count = 1
                if let star = text.firstIndex(of: "*") {
                    guard let n = Int(text[text.index(after: star)...]), n >= 1, n <= maxSteps else { return nil }
                    count = n
                    text = String(text[..<star])
                }
                let step: Step
                if text == "ok" {
                    step = .run
                } else if text == "hang" {
                    step = .hang
                } else if text.hasPrefix("start:") {
                    guard let code = Int(text.dropFirst("start:".count)) else { return nil }
                    step = .failStart(code)
                } else {
                    let bits = text.split(separator: ":", omittingEmptySubsequences: false)
                    guard bits.count == 2, let s = Double(bits[0]), s.isFinite, s >= 0, s <= 600, let code = Int(bits[1]) else { return nil }
                    step = .stopAfter(s, code)
                }
                steps += Array(repeating: step, count: count)
                guard steps.count <= maxSteps else { return nil }
            }
            return steps.isEmpty ? nil : Script(steps: steps)
        }

        /// The script, and the one line a host prints about it (nil when the variable is not set). The value itself is
        /// never echoed: the line says the steps it parsed.
        static func read(testHost: Bool, environment: [String: String]) -> (script: Script?, line: String?) {
            guard let raw = environment[variable], !raw.isEmpty else { return (nil, nil) }
            guard testHost else { return (nil, "\(variable) ignored: only a --synthetic host takes it.") }
            guard let script = parse(raw) else {
                return (nil, "\(variable) ignored: steps of ok, hang, start:CODE or SECONDS:CODE, each with *N for more, \(maxSteps) at most.")
            }
            return (script, "Test capture: the test pattern’s next \(script.steps.count) starts follow \(variable): \(script.words).")
        }

        /// The steps in a line's words, a run of one step as one: "stops 3 s in with -3821, a start that never answers ×12".
        var words: String {
            var runs: [(Step, Int)] = []
            for s in steps {
                if let last = runs.last, last.0 == s { runs[runs.count - 1].1 += 1 } else { runs.append((s, 1)) }
            }
            return runs.map { step, n in
                let one: String
                switch step {
                case .run: one = "a start that runs"
                case .stopAfter(let s, let code): one = "stops \(AnswerWithin.words(s)) in with \(code)"
                case .failStart(let code): one = "a start that fails with \(code)"
                case .hang: one = "a start that never answers"
                }
                return n > 1 ? "\(one) ×\(n)" : one
            }.joined(separator: ", ")
        }
    }
}
