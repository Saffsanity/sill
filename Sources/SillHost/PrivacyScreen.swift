import ApplicationServices
import CoreGraphics
import Foundation
import StreamProtocol

// Privacy mode, part 2 (docs/privacy-mode-plan.md; DarkenPolicy): this Mac's screens dark while a device uses it, the
// main actor's side. The two places where the Mac itself is touched are seams: in Sill.app itself (DarkenPolicy
// .darkensForReal, the lock's rule) its black windows with the pointer hidden over them (WindowCurtain, PointerHider) and
// its watch on this Mac's own keys, clicks and pointer (MonitorInput), all in PrivacyCurtain.swift, made as the probe G0
// of 2026-11-23 measured; on every other host (the CLI, the bare SillMenuBar binary, a test host) a dry run that only
// says what it would do.

/// The seam where this Mac's screens are actually darkened: DarkenPolicy's `raise`, `lift` and `hint`. Sill.app's is
/// WindowCurtain: one black window per screen at DarkenPolicy.windowLevel, ordered in by `raise` synchronously, before
/// the coordinator declares the connect's user activity (rule 5), and re-synced at every display change (`resync`: a new
/// screen's window in before an old one goes, rule 13).
@MainActor
protocol Curtain: AnyObject {
    /// Up on these screens (DarkenPolicy.screens' displays), now.
    func raise(_ screens: [UInt32])
    /// Down, now.
    func lift()
    /// The hint's two lines (DarkenPolicy.Words.hintFirst, `hintSecond(hint)`) on each dark screen for `seconds`, then
    /// faded.
    func hint(_ hint: DarkenPolicy.Hint, for seconds: Double)
    /// The displays changed while up: these are the screens to cover now.
    func resync(_ screens: [UInt32])
    /// Rule 15: this Mac's pointer hidden (only once the black is up) or shown again (before it comes down, and for the
    /// lock screen or another user's session). Sill.app's is PointerHider's, through WindowCurtain.
    func pointer(hidden: Bool)
    /// Rule 15, renewed (run 7): the pointer Sill has hidden, hidden again now (a show and a hide in one turn), for
    /// `cause` (DarkenPolicy.pointerCheck decides when). Sill.app's is PointerHider.renew.
    func renewPointer(_ cause: DarkenPolicy.PointerCause)
    /// Whether this Mac's pointer reads as showing now (CGCursorIsVisible, the window server's shared state); nil with
    /// nothing to read it. Read only.
    func pointerShowing() -> Bool?
    /// Sill's own hide is outstanding: PointerHider's in Sill.app; in the dry run, it would be (the calls found). A hide
    /// macOS never made (the calls missing or refused, said once) is never made again (rule 15, renewed).
    var pointerHeld: Bool { get }
    /// Rule 7 (run 9): the black takes this Mac's own clicks (no device is connected, so none of a device's can land on
    /// it) or lets every click through again. Sill.app's black windows are non-activating panels, so a click on one
    /// never brings Sill to the front.
    func clicks(taken: Bool)
}

/// The seam where Sill learns of input it cannot observe (run 9 of PR #400): secure input (a password field or Secure
/// Keyboard Entry keeps keys from every observer), the window server's count of key downs, which still counts them
/// (DarkenPolicy.hiddenKey), and VoiceOver turning on (DarkenPolicy's `voiceOver`). Sill.app's is SystemSigns
/// (PrivacyCurtain.swift: IsSecureEventInputEnabled, CGEventSourceCounterForEventType, NSWorkspace.isVoiceOverEnabled), a
/// test host's FileSigns (its input file's `secure on|off`, `hidden key [tagged]`, `voiceover on|off`). Read only: it
/// never sees which key, and never touches VoiceOver.
@MainActor
protocol QuietSigns: AnyObject {
    func secureInput() -> Bool
    func keyCount() -> UInt32
    /// While watching, `handler` hears VoiceOver turn on (true) or off; nil stops.
    func watchVoiceOver(_ handler: (@MainActor (Bool) -> Void)?)
}

/// The seam where this Mac's own keys, clicks and pointer are observed, only while it is dark (DarkenPolicy rule 7):
/// each event's kind and whether Sill posted it (DarkenPolicy.ownEvent), never a key code or a character. Sill.app's is
/// MonitorInput (NSEvent's global monitor, with a local one for events sent to Sill itself).
@MainActor
protocol LocalInput: AnyObject {
    func start(_ handler: @escaping @MainActor (DarkenPolicy.Local, _ own: Bool) -> Void)
    func stop()
}

/// Darken this Mac's screen while a device uses it (DarkenPolicy; docs/privacy-mode-plan.md, part 2): the rule's state
/// and what carries it out. Its inputs, all on the main actor: the registered sessions, away and at home, at every
/// connect (before the coordinator's `deviceActive(.connect)`: rule 5) and departure (`sessions`); the switches at once
/// (`switched`, from `setTarget`); a change of SessionLock's reading (`readingChanged`); a paired device's input taken
/// at the locked screen (`deviceInputAtLockedScreen`); the displays (`displaysChanged`, Sill.app's DisplayChanges while
/// darkening is on, which hears macOS's changes from SillDisplays' one reconfiguration callback through the coordinator:
/// `displaysReconfigured`); a quit (`quit`). While the rule waits on the clock it ticks every `DarkenPolicy.tick` on a
/// main-actor Task (the CLI's dispatchMain drains the main queue on a worker thread, so nothing here assumes isolation),
/// reading the lock's `pending` (HostStatus.privacyLock) for rule 6's hold. Its lock (rule 7) is ScreenLocker's (a dry
/// run anywhere but in Sill.app itself), confirmed by SessionLock's reading like the lock's own. While the black is up
/// the main actor beats once a second for PrivacyWatchdog (rule 12), which ends Sill.app if the beats stop for
/// `DarkenPolicy.hangLimit` (its dry run elsewhere only says so), and at each beat looks at the pointer while Sill has it
/// hidden (rule 15, renewed: `look`). Rule 15's renewal also hears the displays settle (`displaysChanged`), a device's
/// step to another Desktop stop (`stepped`, from the coordinator) and Sill's warp of the pointer home (`warped`). Rule 6's
/// hold for Sill's own display (the Virtual Desktop first) asks the coordinator at each tick (`sillDisplayGoes`) and hears
/// the same display changes.
@MainActor
final class PrivacyScreen {
    private var state: DarkenPolicy.State
    /// Sill.app itself (DarkenPolicy.darkensForReal): its seams are its own, its locker locks, its watchdog quits.
    private let real: Bool
    /// The two seams. The dry run has no input watch unless a test host reads one from a file.
    private let curtain: Curtain
    private let input: LocalInput?
    /// Run 9: secure input, the key count and VoiceOver (SystemSigns in Sill.app; a test host's FileSigns with an input
    /// file; nil otherwise: the CLI and the bare binary read none of them).
    private let signs: QuietSigns?
    private let locker: ScreenLocker
    private let watchdog: PrivacyWatchdog
    /// Run 9 (known defect 2): Silence this Mac's speakers too, its seam (SpeakerTap in Sill.app on macOS 14.2 and later,
    /// else the dry run's lines), whether they are silenced now and when it is tried again (DarkenPolicy.Speakers.Follow).
    private var silencesSpeakers: Bool
    private let speakers: SpeakerSeam?
    private var speakersFollow = DarkenPolicy.Speakers.Follow()
    private var speakersAgain: Task<Void, Never>?
    /// Sill.app's watch on display changes while darkening is on (nil on every other host, whose displays a test host
    /// fixes with SILL_TEST_PRIVACY_DISPLAYS, so macOS's own changes reach no test host's rule).
    private let displays: DisplayChanges?
    private let status: HostStatus
    private let gate: LockGate
    private let hooks: DarkenPolicy.TestHooks
    /// TEST ONLY: a test host's screens to cover (SILL_TEST_PRIVACY_DISPLAYS, and its input file's `displays N`), else
    /// this Mac's online displays.
    private var testScreens: Int?
    /// Rule 15, renewed: the pointer's hide made again once the displays have been still `DarkenPolicy.displaysSettle`.
    private var settling: Task<Void, Never>?
    /// Rule 6, the Virtual Desktop first: whether Sill's own display goes within the seconds given, is going, or went less
    /// than `DarkenPolicy.displaysReport` ago (the coordinator's: VirtualDesktopLife's rule, read, never acted on); nil
    /// answers no.
    var sillDisplayGoes: (@MainActor (Double) -> Bool)?
    /// When macOS last reported a display change while darkening is on (Sill.app's DisplayChanges; a test host's
    /// `displays N`): the hold for Sill's own display lasts until the displays have been still `DarkenPolicy.displaysSettle`.
    private var lastDisplayChange: Double?
    /// TEST ONLY: a test host's wait (SILL_TEST_PRIVACY_GRACE), which replaces Settings' Stay dark after the last device
    /// leaves as it replaces the lock's wait.
    private let testWait: Double?
    /// The lines `start` prints: a test host's hooks, the watchdog's reopening, then the switch when it is on.
    let startLines: [String]
    private var ticking: Task<Void, Never>?
    private var beating: Task<Void, Never>?
    /// Rule 15, renewed (run 9): the look at the pointer every `DarkenPolicy.lookEvery` while Sill has it hidden.
    private var looking: Task<Void, Never>?
    /// Rule 7 (run 9): the key count read every `DarkenPolicy.keyCountEvery` while the black is up, and its last value.
    private var counting: Task<Void, Never>?
    private var lastKeyCount: UInt32?
    private var watchingVoiceOver = false
    private var watching = false
    /// The coordinator's: a settled unlock told to #402's lock (`unlockedHere`, run 9).
    var onUnlockedHere: (@MainActor (Bool) -> Void)?
    /// TEST ONLY: SILL_TEST_PRIVACY_STALL has stopped the main thread once.
    private var stalled = false
    private let origin = ContinuousClock.now

    /// `real`: Sill.app itself (DarkenPolicy.darkensForReal, the lock's rule): its black windows, its watch on this Mac's
    /// own input, its locker and its watchdog act. Anything else gets the dry run: DryCurtain, a test host's FileInput,
    /// ScreenLocker's and PrivacyWatchdog's dry runs. `testHost`: whether the TEST ONLY hooks count.
    init(config: HostConfig, real: Bool, testHost: Bool, status: HostStatus, gate: LockGate,
         environment: [String: String] = ProcessInfo.processInfo.environment) {
        hooks = DarkenPolicy.testHooks(testHost: testHost, environment: environment)
        let lockHooks = PrivacyPolicy.testHooks(testHost: testHost, environment: environment)
        testScreens = lockHooks.displays
        self.real = real
        if real {
            curtain = WindowCurtain()
            input = MonitorInput()
            signs = SystemSigns()
        } else {
            curtain = DryCurtain(stamped: hooks.log)
            input = hooks.inputFile.map { FileInput(path: $0) }
            signs = hooks.inputFile.map { _ in FileSigns() }
        }
        locker = ScreenLocker(mode: real ? .real : .dry(noSymbol: lockHooks.noSymbol))
        silencesSpeakers = config.darkenSilencesSpeakers
        if real {
            if #available(macOS 14.2, *) { speakers = SpeakerTap() } else { speakers = nil }
        } else {
            speakers = DrySpeakers()
        }
        watchdog = PrivacyWatchdog(mode: real ? .real(bundlePath: Bundle.main.bundleURL.path) : .dry)
        displays = real ? DisplayChanges() : nil
        var lines = hooks.lines
        if real, DarkenPolicy.followsWatchdog(record: PrivacyWatchdog.lastReopen(), now: Date().timeIntervalSince1970) {
            lines.append(DarkenPolicy.Words.reopened)
        }
        let scope = config.darkenScreen
        testWait = lockHooks.grace
        let wait = lockHooks.grace ?? config.darkenWait.seconds
        let lockGrace = lockHooks.grace ?? DarkenPolicy.lockGrace
        state = DarkenPolicy.State(scope: scope, keysLock: config.darkenKeysLock, lockAfterSession: config.lockAfterSession,
                                   wait: wait, hidesPointer: config.darkenHidesPointer, coversDrops: config.darkenCoversDrops,
                                   voiceOverLocks: config.darkenVoiceOverLocks, lockGrace: lockGrace)
        if scope != .off {
            lines.append(DarkenPolicy.Words.startLine(scope, keysLock: config.darkenKeysLock, wait: wait,
                                                      hidesPointer: config.darkenHidesPointer, drops: config.darkenCoversDrops,
                                                      dropWait: lockGrace, voiceOver: config.darkenVoiceOverLocks, dry: !real))
        }
        startLines = lines
        self.status = status
        self.gate = gate
        displays?.onChange = { [weak self] in self?.displaysChanged() }
        (input as? FileInput)?.onWord = { [weak self] word in self?.testWord(word) }
        followDisplays()
        if scope != .off { run(state.screens(screenIDs().count, at: 0)) }
        run(state.reading(PrivacyPolicy.mac(gate.reading, established: gate.established), at: 0))
        run(state.raw(unlocking: gate.unlocking, at: 0))
    }

    // MARK: Inputs

    /// The registered sessions now (cut off ones left out), away from home and at home. At a connect the coordinator
    /// calls this before it declares the connect's user activity, so a sleeping panel lights up black (rule 5). At a
    /// departure, how it ended (StreamServer's `Departure`, run 9): a dropped connection keeps the old cover.
    func sessions(away: Int, home: Int, departure: DarkenPolicy.Departure? = nil) {
        let now = now()
        if state.scope != .off { run(state.screens(screenIDs().count, at: now)) }
        run(state.sessions(away: away, home: home, dropped: departure.map(DarkenPolicy.dropped) ?? false, at: now))
    }

    /// The switches, at once (`setTarget`).
    func switched(_ config: HostConfig) {
        let now = now()
        if config.darkenScreen != .off { run(state.screens(screenIDs().count, at: now)) }
        run(state.switched(scope: config.darkenScreen, keysLock: config.darkenKeysLock, lockAfterSession: config.lockAfterSession,
                           wait: testWait ?? config.darkenWait.seconds, hidesPointer: config.darkenHidesPointer,
                           coversDrops: config.darkenCoversDrops, voiceOverLocks: config.darkenVoiceOverLocks, at: now))
        if config.darkenSilencesSpeakers != silencesSpeakers {
            silencesSpeakers = config.darkenSilencesSpeakers
            followSpeakers()
        }
        followDisplays()
    }

    /// Run 9 (known defect 2): the speakers silent while the black is up with the switch on (DarkenPolicy.Speakers), read
    /// at a raise, a lift and the switch's change, never at a tick, and again after a while when they should be silent and
    /// are not. System Audio Recording is read only when they would be silenced (a test host's is taken as allowed: it has
    /// no answer of its own and mutes nothing).
    private func followSpeakers() {
        guard let speakers else { return }
        switch speakersFollow.look(on: silencesSpeakers, dark: state.up, access: { real ? AudioCaptureAccess.read() : .allowed }) {
        case .nothing: break
        case .silence(let saysWhy): speakersFollow.answered(speakers.silence(true, saysWhy: saysWhy))
        case .play: _ = speakers.silence(false, saysWhy: false)
        case .sayNotAllowed: print(DarkenPolicy.Speakers.notAllowed)
        }
        speakersAgain?.cancel()
        speakersAgain = speakersFollow.again.map { wait in
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(wait))
                guard !Task.isCancelled else { return }
                self?.followSpeakers()
            }
        }
    }

    /// macOS reported a display change: SillDisplays' one reconfiguration callback (its `watchReconfiguration`, the
    /// change's beginning left out there), handed here by the coordinator's handler before its own look. Sill.app's
    /// DisplayChanges passes it on to `displaysChanged` while darkening is on; every other host has no watch and hears
    /// nothing, as before.
    func displaysReconfigured() {
        displays?.reconfigured()
    }

    /// The displays changed (rule 13; Sill.app's DisplayChanges, from SillDisplays' reconfiguration callback and
    /// AppKit's screen parameters notification): the black windows follow the screens now, a new one's in before an old
    /// one's out, and the rule its count. With darkening off nothing is read. While Sill has the pointer hidden, its hide
    /// is made again once the displays have been still `DarkenPolicy.displaysSettle` (rule 15, renewed): one renewal
    /// after the last change of a burst, the black laid again before it.
    func displaysChanged() {
        guard state.scope != .off else { return }
        lastDisplayChange = now()
        let ids = screenIDs()
        if state.up { curtain.resync(ids) }
        run(state.screens(ids.count, at: now()))
        guard state.pointerHidden else { return }
        settling?.cancel()
        settling = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(Int(DarkenPolicy.displaysSettle * 1000)))
            guard let self, !Task.isCancelled else { return }
            self.settling = nil
            self.renew(.displays)
        }
    }

    /// A device stepped the Desktop to another stop (kind 47), after Sill moved the pointer there (StreamCoordinator's
    /// nextDesktopDisplay; a test host's step moves nothing): rule 15's hide made again now.
    func stepped() {
        renew(.step)
    }

    /// Sill moved the pointer to another display (the stage's warp home; called on the turn after the warp): rule 15's
    /// hide made again now.
    func warped() {
        renew(.warp)
    }

    /// SessionLock's reading changed.
    func readingChanged() {
        lookAtLock()
    }

    /// SessionLock's witnesses began or stopped saying unlocked while its settled reading is still locked (LockGate's
    /// `unlocking`, run 9): rule 8 decided at the raw unlock, the takeback undone if they say locked again first.
    func unlockingChanged() {
        lookAtLock()
    }

    /// Both of the gate's readings, in this order, whichever callback came first: the settled one, then the raw unlock.
    private func lookAtLock() {
        let now = now()
        run(state.reading(PrivacyPolicy.mac(gate.reading, established: gate.established), at: now))
        run(state.raw(unlocking: gate.unlocking, at: now))
    }

    /// A paired device's input was taken at the locked screen (rule 8's witness: the unlock that follows is its).
    func deviceInputAtLockedScreen(_ name: String) {
        state.deviceInputAtLockedScreen(name, at: now())
    }

    /// Sill is quitting: lit at once, nothing after.
    func quit() {
        run(state.quit(at: now()))
    }

    /// TEST ONLY (SILL_TEST_PRIVACY_LOG on a test host): a stamped line beside the dry curtain's, for rule 5's order.
    func testLog(_ what: String) {
        guard hooks.log else { return }
        print(String(format: "Test privacy: %.3f s %@", now(), what))
    }

    // MARK: The rule's actions

    private func run(_ actions: [DarkenPolicy.Action]) {
        for action in actions {
            switch action {
            case .raise:
                curtain.raise(screenIDs())
                watch(true)
                followSpeakers()
                if real, state.keysLock, !AXIsProcessTrusted() { print(DarkenPolicy.Words.noAccessibility) }
                stallOnceForTest()
            case .lift:
                curtain.lift()
                watch(false)
                followSpeakers()
            case .pointer(let hidden):
                curtain.pointer(hidden: hidden)
            case .renewPointer(let cause):
                curtain.renewPointer(cause)
            case .clicks(let taken):
                curtain.clicks(taken: taken)
            case .unlockedHere(let here):
                onUnlockedHere?(here)
            case .hint(let hint, let until):
                curtain.hint(hint, for: max(0, until - now()))
            case .lock:
                locker.lock { [weak self] call in
                    Task { @MainActor in
                        guard let self else { return }
                        self.run(self.state.called(call, at: self.now()))
                    }
                }
                SessionLock.shared.lookNow(cause: "Sill asked macOS to lock this Mac")
            case .look:
                SessionLock.shared.lookNow(cause: "Sill asked macOS to lock this Mac")
            case .line(let line):
                print(line)
            }
        }
        status.update { $0.privacyDark = state.up }
        followPending()
        followDark()
        followLook()
        followQuietSigns()
    }

    /// Rule 15, renewed: `cause` may have let macOS show the pointer again; the rule decides with what it reads now.
    /// Nothing is read while Sill has not hidden it (darkening off, the black down, Hide the pointer too off, the lock
    /// screen), so a step or a warp then costs nothing; nor when macOS never let Sill hide it (`Curtain.pointerHeld`:
    /// the calls missing or refused, which the log said once), so no line says it was hidden again.
    private func renew(_ cause: DarkenPolicy.PointerCause) {
        guard state.pointerHidden, curtain.pointerHeld else { return }
        let actions = state.pointerCheck(cause, showing: curtain.pointerShowing())
        if !actions.isEmpty { run(actions) }      // a look that reads hidden (ten a second) does nothing more
    }

    /// TEST ONLY (a test host's input file, SILL_TEST_PRIVACY_INPUT): `displays N` and `pointer showing|hidden`.
    private func testWord(_ word: DarkenPolicy.TestWord) {
        switch word {
        case .input:
            break       // FileInput hands this Mac's own input to the watch's handler
        case .displays(let count):
            testScreens = count
            displaysChanged()
        case .pointer(let showing):
            (curtain as? DryCurtain)?.testRead = showing
        case .secure(let on):
            (signs as? FileSigns)?.secure = on
        case .hiddenKey(let tagged):
            // As the window server counts a key: Sill's own post is counted too (InputInjector notes it first).
            if tagged { OwnPosts.posted(keyDown: true) }
            (signs as? FileSigns)?.count &+= 1
        case .voiceOver(let on):
            (signs as? FileSigns)?.voiceOver(on)
        }
    }

    /// The Mac's own input is observed only while the black is up.
    private func watch(_ on: Bool) {
        guard on != watching, let input else { return }
        watching = on
        if on {
            input.start { [weak self] kind, own in
                guard let self else { return }
                self.run(self.state.local(kind, tagged: own, at: self.now()))
            }
        } else {
            input.stop()
        }
    }

    /// The tick runs while the rule waits on the clock, and stops with it.
    private func followPending() {
        if state.pending {
            guard ticking == nil else { return }
            ticking = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(Int(DarkenPolicy.tick * 1000)))
                    guard let self, !Task.isCancelled else { return }
                    let now = self.now()
                    // Rule 6, the Virtual Desktop first: what Sill's own display and macOS's changes say now.
                    let goes = self.sillDisplayGoes?(DarkenPolicy.displaysHold) ?? false
                    let settling = self.lastDisplayChange.map { now - $0 < DarkenPolicy.displaysSettle } ?? false
                    self.run(self.state.tick(at: now, lockHolds: self.status.snapshot.privacyLock.pending,
                                             sillDisplayGoes: goes, displaysSettling: settling))
                }
            }
        } else {
            ticking?.cancel()
            ticking = nil
        }
    }

    /// Rule 12: while the black is up, the main actor beats once a second (`DarkenPolicy.beat`) for the watchdog, which
    /// watches the beats from a queue of its own; down, the watchdog rests.
    private func followDark() {
        if state.up {
            guard beating == nil else { return }
            watchdog.arm()
            beating = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    self?.watchdog.beat()
                    try? await Task.sleep(for: .milliseconds(Int(DarkenPolicy.beat * 1000)))
                }
            }
        } else {
            guard beating != nil else { return }
            beating?.cancel()
            beating = nil
            watchdog.disarm()
        }
    }

    /// Rule 15, renewed (run 9, known defect 13): while Sill has the pointer hidden, a look every `DarkenPolicy.lookEvery`
    /// (one read of the window server's shared state, no message), not once a second as before.
    private func followLook() {
        if state.pointerHidden, curtain.pointerHeld {
            guard looking == nil else { return }
            looking = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(Int(DarkenPolicy.lookEvery * 1000)))
                    guard let self, !Task.isCancelled else { return }
                    self.renew(.look)
                }
            }
        } else {
            looking?.cancel()
            looking = nil
        }
    }

    /// Rule 7 (run 9, known defects 5 and 12): while the black is up, the key count is read every
    /// `DarkenPolicy.keyCountEvery` (a rise under secure input with no key of Sill's own just before is a person's key:
    /// DarkenPolicy.hiddenKey), and VoiceOver is watched; down, neither.
    private func followQuietSigns() {
        guard let signs else { return }
        if state.up {
            if !watchingVoiceOver {
                watchingVoiceOver = true
                signs.watchVoiceOver { [weak self] on in
                    guard let self else { return }
                    self.run(self.state.voiceOver(on: on, ownInputAgo: OwnPosts.sinceAny(), at: self.now()))
                }
            }
            guard counting == nil else { return }
            lastKeyCount = signs.keyCount()
            counting = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(Int(DarkenPolicy.keyCountEvery * 1000)))
                    guard let self, !Task.isCancelled else { return }
                    self.lookAtKeyCount()
                }
            }
        } else {
            if watchingVoiceOver { watchingVoiceOver = false; signs.watchVoiceOver(nil) }
            counting?.cancel()
            counting = nil
            lastKeyCount = nil
        }
    }

    /// One read of the key count (run 9): a rise while secure input is on, with no key of Sill's own posted in the
    /// `DarkenPolicy.ownKeyQuiet` before, is a person's key at the Mac, for the rule as any other (`local`).
    private func lookAtKeyCount() {
        guard let signs, state.up else { return }
        let count = signs.keyCount()
        let rose = lastKeyCount.map { count != $0 } ?? false
        lastKeyCount = count
        guard DarkenPolicy.hiddenKey(secure: signs.secureInput(), countRose: rose, sinceOwnKey: OwnPosts.sinceKey()) else { return }
        // Said only when the rule acts on it (a lock at most once per confirmation, the hint at most once a second).
        let actions = state.local(.key, tagged: false, at: now())
        guard !actions.isEmpty else { return }
        Stats.shared.bump("priv.hiddenKey")
        print(DarkenPolicy.Words.hiddenKeyLine)
        run(actions)
    }

    /// Sill.app watches the displays while darkening is on, and only then.
    private func followDisplays() {
        displays?.watch(state.scope != .off)
    }

    /// TEST ONLY (SILL_TEST_PRIVACY_STALL on a test host): the main thread stops once, a second after the black first
    /// goes up, for the hook's seconds, so the watchdog's dry run speaks while the host goes on after it.
    private func stallOnceForTest() {
        guard let seconds = hooks.stall, !stalled else { return }
        stalled = true
        print("Test privacy: the main thread stops for \(PrivacyPolicy.Words.number(seconds)) s in 1 s (SILL_TEST_PRIVACY_STALL).")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            Thread.sleep(forTimeInterval: seconds)
            print("Test privacy: the main thread goes on after \(PrivacyPolicy.Words.number(seconds)) s (SILL_TEST_PRIVACY_STALL).")
        }
    }

    // MARK: Readings

    /// Seconds since this object was made, on ContinuousClock (counting while the Mac sleeps).
    private func now() -> Double {
        let d = ContinuousClock.now - origin
        return Double(d.components.seconds) + Double(d.components.attoseconds) / 1e18
    }

    /// Rule 13: the screens to cover, or a test host's count (SILL_TEST_PRIVACY_DISPLAYS: that many made-up ones).
    private func screenIDs() -> [UInt32] {
        if let testScreens { return (0..<testScreens).map { UInt32(1000 + $0) } }
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetOnlineDisplayList(count, &ids, &count) == .success else { return [] }
        let displays = ids.prefix(Int(count)).map { id in
            let b = CGDisplayBounds(id)
            return DarkenPolicy.Display(id: id, vendor: CGDisplayVendorNumber(id), product: CGDisplayModelNumber(id),
                                        width: Double(b.width), height: Double(b.height))
        }
        return DarkenPolicy.screens(displays)
    }
}

// MARK: The dry run's seams (everything but Sill.app itself)

/// The dry run's curtain (the CLI, the bare SillMenuBar binary, a test host): says what it would draw and counts it
/// (`priv.raise`, `priv.lift`, `priv.hint`); never a window.
@MainActor
final class DryCurtain: Curtain {
    private let stamped: Bool
    private let origin = ContinuousClock.now

    init(stamped: Bool) { self.stamped = stamped }

    func raise(_ screens: [UInt32]) {
        Stats.shared.bump("priv.raise")
        say(DarkenPolicy.Words.dryRaise(screens.count))
    }

    func lift() {
        Stats.shared.bump("priv.lift")
        say(DarkenPolicy.Words.dryLift)
    }

    func hint(_ hint: DarkenPolicy.Hint, for seconds: Double) {
        Stats.shared.bump("priv.hint")
        say(DarkenPolicy.Words.dryHint(hint))
    }

    /// A test host's displays are made up (SILL_TEST_PRIVACY_DISPLAYS, its input file's `displays N`): nothing to lay.
    func resync(_ screens: [UInt32]) {}

    /// Says what Sill.app would do with the pointer, and whether the private calls it would make and the read its look
    /// makes are found by name here (looked up, never called: PointerCalls); counts `priv.pointer`. The pointer itself is
    /// never touched.
    func pointer(hidden: Bool) {
        Stats.shared.bump("priv.pointer")
        wouldHold = hidden && PointerCalls.found != nil
        say(hidden ? DarkenPolicy.Words.dryPointerHide(found: PointerCalls.found != nil, reads: PointerCalls.isVisible != nil)
                   : DarkenPolicy.Words.dryPointerShow)
    }

    /// Sill.app would hold a hide now: the rule said hidden and the calls are found here.
    private var wouldHold = false
    var pointerHeld: Bool { wouldHold }

    /// Rule 15, renewed: says what Sill.app would do, and counts it as Sill.app does (the cause's key).
    func renewPointer(_ cause: DarkenPolicy.PointerCause) {
        Stats.shared.bump(cause.statsKey)
        say(DarkenPolicy.Words.dryPointerRenew(cause))
    }

    /// TEST ONLY: what a test host's input file last said the pointer reads as (`pointer showing|hidden`); nil until it
    /// says, and never this Mac's own pointer, which the dry run neither hides nor reads.
    var testRead: Bool?

    func pointerShowing() -> Bool? { testRead }

    /// Rule 7 (run 9): says what Sill.app's black would do with this Mac's own clicks; counts `priv.clicks`.
    func clicks(taken: Bool) {
        Stats.shared.bump(taken ? "priv.clicksTaken" : "priv.clicksLet")
        say(DarkenPolicy.Words.dryClicks(taken: taken))
    }

    private func say(_ line: String) {
        guard stamped else { print(line); return }
        let d = ContinuousClock.now - origin
        print(String(format: "%@ (test: %.3f s)", line, Double(d.components.seconds) + Double(d.components.attoseconds) / 1e18))
    }
}

/// A test host's view of this Mac's own input (SILL_TEST_PRIVACY_INPUT): while started, the file is read every quarter
/// second; its word (`key`, `click` or `move`, with ` tagged` for one Sill posted) is taken once and the file removed.
/// Never an event monitor, never this Mac's keyboard or mouse. Counts `priv.localDry`. Its other words (rule 15's
/// renewal, run 7: `displays N`, `pointer showing`, `pointer hidden`; DarkenPolicy.testWord) go to `onWord`.
@MainActor
final class FileInput: LocalInput {
    private let path: String
    private var polling: Task<Void, Never>?
    /// TEST ONLY: the file's words that are not this Mac's own input (PrivacyScreen's test words).
    var onWord: (@MainActor (DarkenPolicy.TestWord) -> Void)?

    init(path: String) { self.path = path }

    func start(_ handler: @escaping @MainActor (DarkenPolicy.Local, Bool) -> Void) {
        stop()
        let path = self.path
        polling = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                if let text = try? String(contentsOfFile: path, encoding: .utf8) {
                    try? FileManager.default.removeItem(atPath: path)
                    switch DarkenPolicy.testWord(text.trimmingCharacters(in: .whitespacesAndNewlines)) {
                    case .input(let kind, let tagged):
                        Stats.shared.bump("priv.localDry")
                        print("Test privacy: this Mac’s own \(kind)\(tagged ? " (tagged: Sill’s own)" : "") from \(path).")
                        handler(kind, tagged)
                    case .displays(let count):
                        print("Test privacy: this Mac’s screens to cover are now \(count), from \(path) (a display change, as Sill.app hears one).")
                        self?.onWord?(.displays(count))
                    case .pointer(let showing):
                        print("Test privacy: this Mac’s pointer reads as \(showing ? "showing" : "hidden") from now on, from \(path).")
                        self?.onWord?(.pointer(showing: showing))
                    case .secure(let on):
                        print("Test privacy: secure input is \(on ? "on" : "off") from now on (a password field \(on ? "has" : "lost") the keyboard), from \(path).")
                        self?.onWord?(.secure(on))
                    case .hiddenKey(let tagged):
                        print("Test privacy: the count of keys pressed rose by one\(tagged ? " (a key Sill posted)" : " (a key no observer saw)"), from \(path).")
                        self?.onWord?(.hiddenKey(tagged: tagged))
                    case .voiceOver(let on):
                        print("Test privacy: VoiceOver turned \(on ? "on" : "off"), from \(path).")
                        self?.onWord?(.voiceOver(on))
                    case nil:
                        print("Test privacy: \(path) said nothing the probe of this Mac’s own input takes (key, click or move, then tagged; displays N; pointer showing or hidden; secure on or off; hidden key, then tagged; voiceover on or off).")
                    }
                }
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
    }

    func stop() {
        polling?.cancel()
        polling = nil
    }
}

/// A test host's QuietSigns (run 9; its input file's `secure on|off`, `hidden key [tagged]` and `voiceover on|off`,
/// which PrivacyScreen hands here): never this Mac's secure input, key count or VoiceOver.
@MainActor
final class FileSigns: QuietSigns {
    var secure = false
    var count: UInt32 = 0
    private var handler: (@MainActor (Bool) -> Void)?

    func secureInput() -> Bool { secure }
    func keyCount() -> UInt32 { count }
    func watchVoiceOver(_ handler: (@MainActor (Bool) -> Void)?) { self.handler = handler }
    /// VoiceOver turned on or off, as NSWorkspace would say: to the watch, if one is on.
    func voiceOver(_ on: Bool) { handler?(on) }
}
