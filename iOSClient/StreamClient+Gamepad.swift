import Foundation
import GameController
import StreamProtocol

/// This device's game controllers on the Mac (kind 55; docs/game-controller-plan.md §6): every controller
/// GameController connects (an Xbox or PlayStation controller paired in Settings › Bluetooth, or a grip) read on a
/// queue of its own, never the main thread, and its state sent to the Mac by GamepadPolicy's rules, with input's
/// priority: handed straight to the session's connection (SessionLink.sendPad), never kept behind a fence or another
/// state, so the newest state goes as soon as the connection took the last.
///
/// Threading: every reading, decision and send on `sill.pad`. The main thread pushes whether the states go
/// (`update`), and hears the controllers' names (`onNames`) and the person's use (`onUse`, at most once a second).
final class GamepadLink {
    let queue = DispatchQueue(label: "sill.pad", qos: .userInteractive)
    private var coalescer = GamepadPolicy.Coalescer()
    /// Each controller's slot, 0–3, by the controller.
    private var slots: [ObjectIdentifier: UInt8] = [:]
    private var controllers: [UInt8: GCController] = [:]
    private var sends = false
    private var lists = false
    private var listSent: PadList?
    private var pumpScheduled = false
    private var heartbeat: DispatchSourceTimer?
    private var lastUse = -Double.infinity
    /// Hands one kind 55 to the session's connection; false when nothing was handed (a move's fence, no connection),
    /// and `taken` runs once the connection took it. Any thread.
    private let send: (Data, @escaping () -> Void) -> Bool
    /// The controllers' names by slot, at each attach and detach. On `sill.pad`.
    var onNames: (([UInt8: String]) -> Void)?
    /// The person pressed or moved something (the device's auto-lock hold). On `sill.pad`.
    var onUse: (() -> Void)?

    init(send: @escaping (Data, @escaping () -> Void) -> Bool) {
        self.send = send
        let center = NotificationCenter.default
        center.addObserver(forName: .GCControllerDidConnect, object: nil, queue: nil) { [weak self] note in
            guard let c = note.object as? GCController else { return }
            self?.queue.async { self?.attach(c) }
        }
        center.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: nil) { [weak self] note in
            guard let c = note.object as? GCController else { return }
            self?.queue.async { self?.detach(c) }
        }
        let existing = GCController.controllers()
        queue.async { [self] in for c in existing { attach(c) } }
    }

    /// Whether states go now and whether the list goes (GamepadPolicy.sends, sendsList). Stopping sends every
    /// controller's neutral state once. Any thread.
    func update(sends newSends: Bool, lists newLists: Bool) {
        queue.async { [self] in
            let was = sends
            sends = newSends
            lists = newLists
            if !newLists { listSent = nil }
            sendList()
            if was, !newSends, let m = coalescer.leave(now: now), let data = Self.message(m.encoded()) {
                coalescer.reset()
                _ = send(data) {}
            }
            updateHeartbeat()
            pump()
        }
    }

    /// The session's connection changed or ended: nothing is in flight on the new one, and the list goes again.
    func connectionChanged() {
        queue.async { [self] in
            coalescer.reset()
            listSent = nil
            sendList()
            pump()
        }
    }

    /// The Mac's players: each controller's lights show its number. On any thread.
    func players(_ status: PadStatus) {
        queue.async { [self] in
            for (slot, c) in controllers {
                let n = status.players?.first { $0.slot == Int(slot) }?.player
                c.playerIndex = n.flatMap { GCControllerPlayerIndex(rawValue: $0 - 1) } ?? .indexUnset
            }
        }
    }

    // MARK: On `sill.pad`

    private var now: Double { ProcessInfo.processInfo.systemUptime }

    private static func message(_ payload: Data?) -> Data? {
        payload.map { StreamMessage(kind: .gamepad, timestamp: Date().timeIntervalSince1970, isKeyframe: false, payload: $0).serialized() }
    }

    private func attach(_ c: GCController) {
        let id = ObjectIdentifier(c)
        guard slots[id] == nil, c.extendedGamepad != nil,
              let slot = (0..<UInt8(Gamepad.maxPads)).first(where: { controllers[$0] == nil }) else { return }
        slots[id] = slot
        controllers[slot] = c
        c.handlerQueue = queue
        c.extendedGamepad?.valueChangedHandler = { [weak self] pad, _ in self?.read(pad, slot: slot) }
        namesChanged()
        sendList()
    }

    private func detach(_ c: GCController) {
        guard let slot = slots.removeValue(forKey: ObjectIdentifier(c)) else { return }
        controllers[slot] = nil
        coalescer.detach(slot)
        namesChanged()
        sendList()
        pump()
    }

    private func namesChanged() {
        onNames?(controllers.mapValues { $0.vendorName ?? $0.productCategory })
    }

    private func sendList() {
        guard lists else { return }
        let list = PadList(pads: controllers.keys.sorted().map { slot in
            let c = controllers[slot]!
            var has: [String] = []
            if c.haptics != nil { has.append("rumble") }
            if let x = c.extendedGamepad as? GCXboxGamepad {
                if x.paddleButton1 != nil { has.append("paddles") }
                if x.buttonShare != nil { has.append("share") }
            }
            if c.extendedGamepad is GCDualSenseGamepad || c.extendedGamepad is GCDualShockGamepad { has.append("touchpad") }
            return PadList.Pad(slot: Int(slot), kind: GamepadPolicy.kind(category: c.productCategory),
                               name: c.vendorName ?? c.productCategory, has: has)
        })
        guard list != listSent, let data = Self.message(list.encoded()) else { return }
        if send(data, {}) { listSent = list }
    }

    /// One reading of a controller, by position.
    private func read(_ p: GCExtendedGamepad, slot: UInt8) {
        var paddles: [Bool] = []
        var share = false
        var touchpad = false
        if let x = p as? GCXboxGamepad {
            paddles = [x.paddleButton1, x.paddleButton2, x.paddleButton3, x.paddleButton4].map { $0?.isPressed ?? false }
            share = x.buttonShare?.isPressed ?? false
        }
        if let d = p as? GCDualSenseGamepad { touchpad = d.touchpadButton.isPressed }
        if let d = p as? GCDualShockGamepad { touchpad = d.touchpadButton.isPressed }
        let held = GamepadPolicy.buttons(
            south: p.buttonA.isPressed, east: p.buttonB.isPressed, west: p.buttonX.isPressed, north: p.buttonY.isPressed,
            leftShoulder: p.leftShoulder.isPressed, rightShoulder: p.rightShoulder.isPressed,
            leftStick: p.leftThumbstickButton?.isPressed ?? false, rightStick: p.rightThumbstickButton?.isPressed ?? false,
            menu: p.buttonMenu.isPressed, view: p.buttonOptions?.isPressed ?? false, home: p.buttonHome?.isPressed ?? false,
            share: share, up: p.dpad.up.isPressed, down: p.dpad.down.isPressed, left: p.dpad.left.isPressed,
            right: p.dpad.right.isPressed, paddles: paddles, touchpad: touchpad)
        coalescer.read(PadState(slot: slot, held: held,
                                lx: PadState.axis(Double(p.leftThumbstick.xAxis.value)), ly: PadState.axis(Double(p.leftThumbstick.yAxis.value)),
                                rx: PadState.axis(Double(p.rightThumbstick.xAxis.value)), ry: PadState.axis(Double(p.rightThumbstick.yAxis.value)),
                                lt: PadState.trigger(Double(p.leftTrigger.value)), rt: PadState.trigger(Double(p.rightTrigger.value))))
        if sends, now - lastUse >= 1 { lastUse = now; onUse?() }
        updateHeartbeat()
        pump()
    }

    /// The next state, if one may go now; else once the spacing allows.
    private func pump() {
        guard sends else { return }
        let t = now
        if let m = coalescer.next(now: t) {
            guard let data = Self.message(m.encoded()) else { coalescer.taken(); return }
            let handed = send(data) { [weak self] in
                self?.queue.async { self?.coalescer.taken(); self?.pump() }
            }
            // A move's fence or no connection: nothing went; the newest waits aside and is tried again shortly.
            if !handed { coalescer.reset(); schedule(after: 0.02) }
        } else if !coalescer.inFlight, !coalescer.dirty.isEmpty {
            schedule(after: max(0.001, coalescer.lastSent + GamepadPolicy.spacing - t))
        }
    }

    private func schedule(after seconds: Double) {
        guard !pumpScheduled else { return }
        pumpScheduled = true
        queue.asyncAfter(deadline: .now() + seconds) { [weak self] in
            self?.pumpScheduled = false
            self?.pump()
        }
    }

    /// The heartbeat's clock: while states go and a controller is attached.
    private func updateHeartbeat() {
        let wanted = sends && !controllers.isEmpty
        if !wanted { heartbeat?.cancel(); heartbeat = nil; return }
        guard heartbeat == nil else { return }
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + GamepadPolicy.heartbeat, repeating: GamepadPolicy.heartbeat, leeway: .milliseconds(10))
        t.setEventHandler { [weak self] in self?.pump() }
        heartbeat = t
        t.resume()
    }
}

extension StreamClient {
    /// Game Controller, this device's switch (GamepadPolicy.switchKey): off unless turned on.
    static var gameControllerOn: Bool { UserDefaults.standard.bool(forKey: GamepadPolicy.switchKey) }

    /// Whether the controllers' states go now, pushed to GamepadLink at each change of what it reads: the switch,
    /// the session, Sill in front, what covers the stream, the Mac's list. Main thread.
    func gamepadsChanged() {
        let on = Self.gameControllerOn
        gamepads.update(sends: GamepadPolicy.sends(switchOn: on, connected: connected, active: gamepadActive,
                                                   covered: gamepadCovered, hostGamepads: hostGamepads),
                        lists: GamepadPolicy.sendsList(switchOn: on, connected: connected, hostGamepads: hostGamepads))
    }

    /// Kind 55 from the Mac: what it makes of this device's controllers (type 4). From the network queue.
    func gamepadMessage(_ data: Data) {
        guard case .status(let s) = Gamepad.read(data) else { return }
        gamepads.players(s)
        DispatchQueue.main.async { if self.padStatus != s { self.padStatus = s } }
    }

    /// The lines Settings shows under Game Controller: each controller with its player on the Mac.
    var gamepadLines: [String] {
        padNames.keys.sorted().map { slot in
            GamepadPolicy.controllerLine(name: padNames[slot] ?? "Controller",
                                         player: padStatus?.players?.first { $0.slot == Int(slot) }?.player)
        }
    }
}
