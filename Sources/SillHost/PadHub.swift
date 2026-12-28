import Foundation
import Network
import StreamProtocol

/// Devices' game controllers on this Mac (kind 55, Gamepad.swift; docs/game-controller-plan.md §7), on a queue of
/// their own.
///
/// The server hands it every kind 55 from its network queue with the lock's reading at its arrival (`received`),
/// never through the coordinator's `onMessage`, so no state costs the main actor a hop and none waits behind the
/// picture. Here each message is judged by the rules (GamepadHostPolicy), each player's controller made, fed and
/// removed (VirtualPads), and each device that reads it told what the Mac makes of its controllers (type 4, at
/// each change).
///
/// Threading: every decision, report and timer on `sill.pad` (user-interactive: input's priority). The main actor
/// pushes what it knows (`update`: the switch, the lock, each session's name, pairing, key and hello); the status
/// goes out through `sendStatus`, which the server makes thread-safe; `onPlayers` comes on `sill.pad`, and its
/// owner hops.
final class PadHub: @unchecked Sendable {
    let queue = DispatchQueue(label: "sill.pad", qos: .userInteractive)
    private var policy = GamepadHostPolicy()
    private let pads: VirtualPads
    private let sendStatus: (PadStatus, NWConnection) -> Void
    private var connections: [ObjectIdentifier: NWConnection] = [:]
    private var statusSent: [ObjectIdentifier: PadStatus] = [:]
    private var timer: DispatchSourceTimer?
    /// Each element as it changes, in the log, while its defaults key is set (PadWatch); looked at once a second.
    private var watch = PadWatch()
    private var watching = false
    private var watchLookedAt = -Double.infinity
    /// The players as `onPlayers` last had them, in Settings' words.
    private var playersSaid: [String] = []
    /// When the identity's defaults key was last looked at (VirtualPads.outdated).
    private var identityLookedAt = -Double.infinity
    /// What each player's controller read last, and when a button of each connected device was last pressed, by
    /// ProcessInfo's uptime (`lastPress`; written on `queue`, read from the main actor).
    private var read: [Int: PadState] = [:]
    private let pressLock = NSLock()
    private var pressedAt: [ObjectIdentifier: Double] = [:]
    /// The players as one line for Sill's Settings and log ("1 iPad (Xbox Wireless Controller)"), at each change.
    var onPlayers: (([GamepadHostPolicy.Player]) -> Void)?
    /// The switch as a test host's SILL_TEST_PADS sets it (`off` turns it off), else nil: the Mac's own.
    let testSwitch: Bool?

    init(mode: VirtualPads.Mode, testSwitch: Bool?, sendStatus: @escaping (PadStatus, NWConnection) -> Void) {
        pads = VirtualPads(mode: mode, queue: queue)
        self.testSwitch = testSwitch
        self.sendStatus = sendStatus
    }

    var canMake: Bool { pads.canMake }

    /// When a button of a controller of the device connected as `id` was last pressed. From any thread.
    func lastPress(from id: ObjectIdentifier) -> Double? {
        pressLock.lock(); defer { pressLock.unlock() }
        return pressedAt[id]
    }

    /// TEST ONLY lines for a test host's start, and the hook's value: SILL_TEST_PADS=log (no device; each report
    /// printed), off (the same with the switch off), cannot (a build that can't). Honoured only on a synthetic host;
    /// nothing printed when unset, so a host's output is what it was.
    static func testHook(synthetic: Bool, environment env: [String: String]) -> (value: String?, line: String?) {
        guard synthetic, let v = env["SILL_TEST_PADS"], ["log", "off", "cannot"].contains(v) else { return (nil, nil) }
        let words = v == "log" ? "each report printed, no device made" : v == "off" ? "the switch off, no device made" : "a build that can't make one"
        return (v, "Test pads: \(words)")
    }

    // MARK: What the main actor pushes

    /// The Mac's side: the switch, the lock.
    func update(on: Bool, lock: LockPolicy.Reading) {
        queue.async { [self] in
            let m = GamepadHostPolicy.Mac(on: testSwitch ?? on, canMake: pads.canMake, lock: Self.lock(lock))
            guard m != policy.mac else { return }
            apply(policy.update(m, now: now))
        }
    }

    /// The sessions now connected, each with its connection.
    func update(peers: [ObjectIdentifier: (GamepadHostPolicy.Peer, NWConnection)]) {
        queue.async { [self] in
            connections = peers.mapValues { $0.1 }
            for id in statusSent.keys where peers[id] == nil { statusSent[id] = nil }
            pressLock.lock(); pressedAt = pressedAt.filter { peers[$0.key] != nil }; pressLock.unlock()
            let p = peers.mapValues { $0.0 }
            guard p != policy.peers else { return }
            apply(policy.update(peers: p, now: now))
        }
    }

    /// A kind 55 from `connection`, with the lock's reading as it arrived. From the server's network queue.
    func received(_ message: StreamMessage, from connection: NWConnection, arrived: LockPolicy.Reading) {
        let payload = message.payload
        queue.async { [self] in
            let id = ObjectIdentifier(connection)
            // A message sent while the Mac read locked never acts after an unlock.
            if arrived.locked {
                Stats.shared.bump("pad.refused.locked")
                return
            }
            switch Gamepad.read(payload) {
            case .states(let s):
                Stats.shared.bump("pad.states")
                apply(policy.took(s, from: id, now: now))
                // One more than the players there are: the policy turns it away, and tells the device alone.
                if policy.players.count >= Gamepad.maxPads, policy.refusal(id) == nil, let key = policy.peers[id]?.key,
                   s.pads.contains(where: { pad in !policy.players.contains { $0.key == key && $0.slot == pad.slot } }) {
                    LostInputs.count(.padTooMany, from: id)
                }
            case .list(let l):
                Stats.shared.bump("pad.lists")
                apply(policy.took(l, from: id, now: now))
            case .status, .skipped:
                Stats.shared.bump("pad.skipped")
            }
        }
    }

    /// Sill quits: every controller removed. Waits a second at most (as FileHub.quit), so a call of IOKit's that does not
    /// come back never holds the quit; macOS takes the controllers away with the process all the same.
    func quit() {
        let done = DispatchSemaphore(value: 0)
        queue.async { [self] in
            apply(policy.removeAll())
            pads.removeAll()
            timer?.cancel(); timer = nil
            done.signal()
        }
        _ = done.wait(timeout: .now() + 1)
    }

    // MARK: On `sill.pad`

    private var now: Double { ProcessInfo.processInfo.systemUptime }

    private static func lock(_ r: LockPolicy.Reading) -> GamepadHostPolicy.Lock {
        switch r { case .unlocked: .unlocked; case .screenLocked: .screenLocked; case .offConsole: .offConsole }
    }

    private func apply(_ effects: [GamepadHostPolicy.Effect]) {
        for e in effects {
            switch e {
            case .make(let n):
                if let why = pads.make(n) {
                    print(PadCopy.couldNotMakeLine(code: why))
                    // A build that cannot make one says so from here on: every player goes, every device hears notReady.
                    apply(policy.update(GamepadHostPolicy.Mac(on: policy.mac.on, canMake: false, lock: policy.mac.lock), now: now))
                    return
                }
            case .report(let n, let state):
                pads.report(n, state)
                said(n, state)
                if GamepadHostPolicy.presses(state, after: read[n] ?? .neutral(slot: state.slot)),
                   let session = policy.players.first(where: { $0.number == n })?.session {
                    pressLock.lock(); pressedAt[session] = now; pressLock.unlock()
                }
                read[n] = state
            case .remove(let n): pads.remove(n); watch.forget(n); read[n] = nil
            case .line(let l): print(l)
            case .refused(let why): Stats.shared.bump("pad.refused.\(why.rawValue)")
            case .rateDropped: Stats.shared.bump("pad.rate")
            }
        }
        let words = policy.playing.map(PadCopy.playerWords)
        if words != playersSaid { playersSaid = words; onPlayers?(policy.playing) }
        tell()
        updateTimer()
    }

    /// The report's changes in the log while PadWatch's key is set, never while this Mac is locked or another user's.
    private func said(_ number: Int, _ state: PadState) {
        let t = now
        if t - watchLookedAt >= 1 {
            watchLookedAt = t
            let on = UserDefaults.standard.bool(forKey: PadWatch.key)
            if on != watching { watching = on; watch = PadWatch() }
        }
        guard watching, policy.mac.lock == .unlocked else { return }
        for line in watch.lines(number, state, as: pads.identity(number), now: t) { print(line) }
    }

    /// Each device that reads type 4 told what changed for it.
    private func tell() {
        for (id, connection) in connections {
            guard let s = policy.status(id), statusSent[id] != s else { continue }
            statusSent[id] = s
            sendStatus(s, connection)
        }
    }

    /// The defaults key names another controller than the players have (PadIdentity): each made again as that one, holding what
    /// its device holds. Looked at once a second.
    private func remakeIfAsked() {
        let t = now
        guard t - identityLookedAt >= 1 else { return }
        identityLookedAt = t
        for n in pads.outdated() {
            guard let p = policy.players.first(where: { $0.number == n }) else { continue }
            pads.remove(n)
            apply([.make(n), .report(n, p.state)])
        }
    }

    /// The watchdog's and the grace's clock: a tenth of a second while any player exists.
    private func updateTimer() {
        if policy.players.isEmpty { timer?.cancel(); timer = nil; return }
        guard timer == nil else { return }
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + 0.1, repeating: 0.1, leeway: .milliseconds(20))
        t.setEventHandler { [weak self] in
            guard let self else { return }
            self.remakeIfAsked()
            let effects = self.policy.tick(now: self.now)
            if !effects.isEmpty { self.apply(effects) } else if self.policy.players.isEmpty { self.updateTimer() }
        }
        timer = t
        t.resume()
    }
}
