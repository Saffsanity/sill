import Foundation
import StreamProtocol

/// Lock this Mac when the last device leaves (PrivacyPolicy; docs/privacy-mode-plan.md, part 1): the main actor's
/// side. It owns the rule's state and carries out what it says: the lock and the display sleep through ScreenLocker
/// (a dry run anywhere but in Sill.app itself: PrivacyPolicy.locksForReal), SessionLock's looks while a lock is
/// confirmed, the log's lines, and the status Settings › Devices and the App Nap hold read.
///
/// Its inputs, all on the main actor: the server's count of registered sessions (`sessions`, from the coordinator's
/// `onClientCountChanged`), each session's route as it registers (`joined`, from `onClientConnected`, which the server
/// calls after the count that took it: home or away, for Only after a device away from home), the three switches
/// (`switched`, from `setTarget` at once, never a restart), a change of SessionLock's reading (`readingChanged`, from
/// `lockChanged`) and Sill quitting (`quit`). While a wait or a confirmation runs it ticks every
/// `PrivacyPolicy.tick` on a main-actor Task (the CLI's dispatchMain drains the main queue on a worker thread, so
/// nothing here assumes isolation), reading the gate (`SessionLock.shared.gate`, which any thread may read, through
/// `PrivacyPolicy.mac`) and, at a wait's end, this Mac's displays (`PrivacyPolicy.typesAt`, or a test host's
/// SILL_TEST_PRIVACY_DISPLAYS) with what a device needs to get in again on a Mac with no screen (`wayBack`, the
/// coordinator's). The clock is ContinuousClock's, which keeps counting while the Mac sleeps: a wait that spans a sleep
/// ends at the first tick after the wake.
@MainActor
final class PrivacyLock {
    private var state: PrivacyPolicy.State { didSet { LeftBehind.owes(state.owed) } }
    private let locker: ScreenLocker
    private let status: HostStatus
    private let gate: LockGate
    /// TEST ONLY: a test host's displays to type a password at (SILL_TEST_PRIVACY_DISPLAYS), else this Mac's.
    private let testDisplays: Int?
    /// TEST ONLY: a test host's wait (SILL_TEST_PRIVACY_GRACE), which takes the place of Wait before locking's too.
    private let testWait: Double?
    /// The lines `start` prints: a test host's hooks, then the switch when it is on.
    let startLines: [String]
    /// Rule 10 on a Mac with no screen: what a device needs to get in again, from the coordinator, which makes Sill's
    /// displays (set at its init; until then nothing is known to be missing). Never asked while this Mac has a screen.
    var wayBack: @MainActor () -> PrivacyPolicy.WayBack = { PrivacyPolicy.WayBack() }
    /// TEST ONLY: the displays of a test host whose list is a script (SILL_TEST_HEADLESS); nil: this Mac's.
    var testRoles: @MainActor () -> [DesktopDisplays.Role]? = { nil }
    private var ticking: Task<Void, Never>?
    private let origin = ContinuousClock.now

    /// The three switches (HostConfig.lockAfterSession, lockSleepsDisplay, lockOnlyAfterAway), and since run 9 of PR #400
    /// Not if you unlocked it here meanwhile (`spares`: HostConfig.lockNotAfterUnlockHere while darkening is on, the
    /// coordinator's `sparesUnlockHere`). `wait`: Wait before locking (HostConfig.lockWait's seconds, 2026-12-08). `real`:
    /// Sill.app itself (PrivacyPolicy.locksForReal), whose locker locks; anything else gets the dry run. `testHost`:
    /// whether the TEST ONLY hooks count.
    init(on: Bool, sleeps: Bool, onlyAway: Bool, spares: Bool = false, wait: Double = PrivacyPolicy.grace, real: Bool, testHost: Bool,
         status: HostStatus, gate: LockGate, environment: [String: String] = ProcessInfo.processInfo.environment) {
        let hooks = PrivacyPolicy.testHooks(testHost: testHost, environment: environment)
        let grace = hooks.grace ?? PrivacyPolicy.grace
        testWait = hooks.grace
        let wait = hooks.grace ?? wait
        state = PrivacyPolicy.State(on: on, sleeps: sleeps, onlyAway: onlyAway, grace: grace, wait: wait, sparesUnlockHere: spares)
        locker = ScreenLocker(mode: real ? .real : .dry(noSymbol: hooks.noSymbol))
        self.status = status
        self.gate = gate
        testDisplays = hooks.displays
        startLines = hooks.lines + (on ? [PrivacyPolicy.Words.startLine(wait, drop: grace, sleeps: sleeps, onlyAway: onlyAway, dry: !real)] : [])
        publish(display: on ? typesAt() : nil)
    }

    // MARK: Inputs

    /// The server's count of registered sessions changed.
    func sessions(_ count: Int) {
        run(state.sessions(count, at: now()))
        if count > 0, state.on { publish(display: typesAt()) }
    }

    /// A registered session ended, just before its count (`sessions`): whether it was a dropped connection
    /// (DarkenPolicy.dropped of StreamServer's Departure), whose wait is at least 30 s whatever Wait before locking says,
    /// and whether its device was paired as it left (rule 10: on a Mac with no screen only such a device gets in again).
    func departed(dropped: Bool, paired: Bool) {
        state.departed(dropped: dropped, paired: paired)
    }

    /// A session registered (after its count): away from home or not (ClientRoute.isAway).
    func joined(away: Bool) {
        state.joined(away: away)
    }

    /// The switches as the coordinator's target has them now (at once): Lock this Mac when the last device leaves,
    /// Turn off its display too, Only after a device away from home, and Not if you unlocked it here meanwhile (`spares`,
    /// with darkening on: run 9), and Wait before locking (`wait`, its seconds: the next departure's; a test host's own
    /// wait stays).
    func switched(on: Bool, sleeps: Bool, onlyAway: Bool, spares: Bool = false, wait: Double = PrivacyPolicy.grace) {
        state.setSleeps(sleeps)
        state.setWait(testWait ?? wait)
        let wasOn = state.on
        // The switch first: turned off with the other change, the wait ends as the switch's.
        var actions = state.switched(on, at: now())
        actions += state.setOnlyAway(onlyAway, at: now())
        actions += state.setSparesUnlockHere(spares, at: now())
        guard !actions.isEmpty || on != wasOn else { return }
        run(actions)
        if on != wasOn { publish(display: on ? typesAt() : nil) }
    }

    /// A settled unlock, as the darkening tells it (run 9; DarkenPolicy's `unlockedHere`): at the Mac itself, or from a
    /// paired device.
    func unlocked(here: Bool) {
        run(state.unlocked(here: here, at: now()))
    }

    /// SessionLock's reading changed: a lock under confirmation is decided at once.
    func readingChanged() {
        guard state.pending else { return }
        tick()
    }

    /// Sill opened itself again (Reopener.launched) while this lock was owed: the devices the last one had dropped now.
    func takeOver(away: Bool) {
        run(state.takeOver(away: away, at: now()))
    }

    /// Sill is quitting: nothing locks from now on (a wait under way says so).
    func quit() {
        run(state.quit())
    }

    /// Settings › Devices opened: whether this Mac has a display to type its password at, again (a monitor plugged
    /// in or out since, a switch or a permission changed), for its warning.
    func lookAtDisplays() {
        guard state.on else { return }
        publish(display: typesAt())
    }

    /// The closed lid's lock (LidLock.Watch, Noah's "Closing the Mac lid should lock the mac even if Sill is connected"):
    /// through this lock's own locker, so only Sill.app itself locks and anything else says it would (ScreenLocker's dry
    /// run), whatever Lock this Mac when the last device leaves says. `line` says why. SessionLock looks again at once, so
    /// the reading (and LidLock's "spent") follow. With no SACLockScreenImmediate the displays sleep instead, as the
    /// privacy lock's failure does.
    func lockForLid(_ line: String) {
        print(line)
        locker.lock { [locker] call in
            if case .unavailable(let why) = call {
                print(LidLock.unavailableLine(why))
                locker.sleepDisplays()
            }
        }
        SessionLock.shared.lookNow(cause: "Sill asked macOS to lock this Mac (the lid closed)")
    }

    // MARK: The rule's actions

    private func run(_ actions: [PrivacyPolicy.Action]) {
        for action in actions {
            switch action {
            case .line(let line):
                print(line)
            case .look:
                SessionLock.shared.lookNow(cause: "Sill asked macOS to lock this Mac")
            case .sleepDisplays:
                locker.sleepDisplays()
            case .lock:
                locker.lock { [weak self] call in
                    Task { @MainActor in
                        guard let self else { return }
                        self.run(self.state.called(call, at: self.now()))
                        self.publish(display: nil)
                    }
                }
                // SessionLock reads afresh, so a lock that shows at once is confirmed at the next tick.
                SessionLock.shared.lookNow(cause: "Sill asked macOS to lock this Mac")
            }
        }
        publish(display: nil)
        followPending()
    }

    /// The tick runs while a wait or a confirmation does, and stops with them.
    private func followPending() {
        if state.pending {
            guard ticking == nil else { return }
            ticking = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(Int(PrivacyPolicy.tick * 1000)))
                    guard let self, !Task.isCancelled else { return }
                    self.tick()
                }
            }
        } else {
            ticking?.cancel()
            ticking = nil
        }
    }

    private func tick() {
        let mac = PrivacyPolicy.mac(gate.reading, established: gate.established)
        run(state.tick(at: now(), mac: mac, display: typesAt()))
    }

    // MARK: Readings

    /// Seconds since this object was made, on ContinuousClock (counting while the Mac sleeps).
    private func now() -> Double {
        let d = ContinuousClock.now - origin
        return Double(d.components.seconds) + Double(d.components.attoseconds) / 1e18
    }

    /// Rule 10: the displays online now by their roles (DesktopDisplays.role), with the way back in on a Mac with no
    /// screen; or a test host's count.
    private func typesAt() -> PrivacyPolicy.Display {
        if let testDisplays { return testDisplays > 0 ? .screen : .nowhere(.cannotMake) }
        let roles = testRoles() ?? WindowCatalog.onlineDisplayIDs().map { WindowCatalog.role(of: $0, madeByStage: false) }
        return PrivacyPolicy.typesAt(roles, back: wayBack())
    }

    /// The status Settings › Devices and Sill.app's App Nap hold read. `display`: a fresh look at the displays,
    /// nil to keep the last one.
    private func publish(display: PrivacyPolicy.Display?) {
        let s = state
        status.update {
            var p = $0.privacyLock
            p.on = s.on
            p.pending = s.pending
            p.failure = s.failure
            if let display { p.noDisplay = display.why }
            if !s.on { p.noDisplay = nil }
            $0.privacyLock = p
        }
    }
}
