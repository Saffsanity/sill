import Foundation
import GameController
import StreamProtocol

/// This device's game controllers on the Mac (kind 55; docs/game-controller-plan.md §6): every controller
/// GameController connects, by Bluetooth or a cable alike (an Xbox or PlayStation controller paired in Settings ›
/// Bluetooth, one plugged into the USB-C port, a grip the phone sits in: iOS hands each over as the same GCController,
/// with the same connect and disconnect, whatever carries it), and the touch controller (TouchPadView, `touch`), read on a
/// queue of their own, never the main thread, and their states sent to the Mac by GamepadPolicy's rules, with input's
/// priority: handed straight to the session's connection (SessionLink.sendPad), never kept behind a fence or another
/// state, so the newest state goes as soon as the connection took the last.
///
/// Each controller is read whole, report by report: GameController's buffered input (`GCController.input`, iOS 17),
/// which keeps every report the controller sends until it is read (`inputStateQueueDepth`), so a press and release
/// inside one gap is never lost, and a report that moves a stick on both axes and presses a button is one state, not
/// three. Before 2026-12-20 it was read element by element (`valueChangedHandler`), so a report's second element waited
/// the 4 ms spacing behind its first.
///
/// While states go, the controllers' Home and Share buttons are the Mac's (`preferredSystemGestureState` disabled, where
/// the person's Game Controller settings let an app have them); otherwise iOS's.
///
/// One link a window (each StreamClient has its own); the controllers are read once for all of them (PadReader).
///
/// Threading: every reading, decision and send on `sill.pad`, one queue for every window's link. The main thread pushes
/// whether the states go (`update`), the touch controller's states (`touch`) and whether Settings shows readings
/// (`readingsWanted`), and hears the controllers' names (`onNames`), the person's use (`onUse`, at most once a second) and
/// each controller's live reading (`onReadings`, ten times a second while wanted).
final class GamepadLink {
    private let queue = PadReader.shared.queue
    private var coalescer = GamepadPolicy.Coalescer()
    /// Each controller's slot, 0–3, by the controller.
    private var slots: [ObjectIdentifier: UInt8] = [:]
    private var controllers: [UInt8: GCController] = [:]
    /// The touch controller's slot, from its first showing until its switch goes off: it stays plugged in on the Mac while
    /// something covers it, as a real controller does.
    private var touchSlot: UInt8?
    private var sends = false
    /// The session's Mac takes controllers (GamepadPolicy.sendsList), and a switch is on.
    private var macTakes = false
    private var switchOn = false
    /// Game Controller's switch: the connected controllers' states go only with it on (the touch controller's go with
    /// its own switch alone, `touchOn`).
    private var padsOn = false
    private var touchOn = false
    private var list = GamepadPolicy.ListLedger()
    private var listRetryScheduled = false
    private var pumpScheduled = false
    private var heartbeat: DispatchSourceTimer?
    private var lastUse = -Double.infinity
    /// How long iOS took to hand over each controller's last report (GCDevicePhysicalInputState.lastEventLatency), ms.
    private var latency: [UInt8: Double] = [:]
    private var readingsTimer: DispatchSourceTimer?
    private var readingsSent: [UInt8: String] = [:]
    /// Hands one kind 55 to the session's connection; false when nothing was handed (a move's fence, no connection),
    /// and `taken` runs once the connection took it. Any thread.
    private let send: (Data, @escaping () -> Void) -> Bool
    /// The controllers' names by slot, at each attach and detach. On `sill.pad`.
    var onNames: (([UInt8: String]) -> Void)?
    /// The person pressed or moved something (the device's auto-lock hold). On `sill.pad`.
    var onUse: (() -> Void)?
    /// Each controller's reading as Settings shows it (GamepadPolicy.readout), by slot. On `sill.pad`.
    var onReadings: (([UInt8: String]) -> Void)?

    init(send: @escaping (Data, @escaping () -> Void) -> Bool) {
        self.send = send
        PadReader.shared.add(self)
    }

    /// A window's link going: the controllers' Home and Share may be iOS's again.
    deinit { PadReader.shared.linkGone() }

    /// What the main thread knows, at each change: whether states go now (GamepadPolicy.sends), whether the session's Mac
    /// takes controllers (`takes`: sendsList, whatever the switches), and the two switches: Game Controller (`pads`) and
    /// Touch Controller (`touch`). Stopping sends every controller's neutral state once; a switch going off unplugs its
    /// controllers on the Mac, by the list. Any thread.
    func update(sends newSends: Bool, takes: Bool, pads: Bool, touch: Bool) {
        queue.async { [self] in
            let was = sends
            let padsWere = padsOn
            sends = newSends
            macTakes = takes
            switchOn = pads || touch
            padsOn = pads
            touchOn = touch
            if padsWere, !pads { for slot in controllers.keys { coalescer.detach(slot) } }
            if !touch, let slot = touchSlot {
                touchSlot = nil
                coalescer.detach(slot)
                namesChanged()
            }
            if !takes { list.macStopped() }
            if was, !newSends, let m = coalescer.leave(now: now), let data = Self.message(m.encoded()) {
                coalescer.reset()
                _ = send(data) {}
            }
            if !was, newSends { coalescer.begin() }
            sendList()
            if was != newSends || padsWere != pads { PadReader.shared.systemButtonsChanged() }
            updateHeartbeat()
            pump()
        }
    }

    /// The touch controller's state, or nil as its view goes (Settings, the Apps list or Control Center over it, a turn of
    /// the device): everything on it let go, and still plugged in on the Mac, as a real controller is then. It is unplugged
    /// when its switch goes off (`update`). Any thread.
    func touch(_ state: PadState?) {
        queue.async { [self] in
            guard var s = state else {
                if let slot = touchSlot { took(.neutral(slot: slot)) }
                return
            }
            if touchSlot == nil {
                guard touchOn, let free = freeSlot() else { return }
                touchSlot = free
                namesChanged()
                sendList()
            }
            s.slot = touchSlot!
            took(s)
        }
    }

    /// Whether Settings shows the controllers' readings (it covers the stream, so nothing else costs the main thread
    /// for them). Any thread.
    func readingsWanted(_ wanted: Bool) {
        queue.async { [self] in
            if !wanted { readingsTimer?.cancel(); readingsTimer = nil; readingsSent = [:]; return }
            guard readingsTimer == nil else { return }
            let t = DispatchSource.makeTimerSource(queue: queue)
            t.schedule(deadline: .now(), repeating: 0.1, leeway: .milliseconds(20))
            t.setEventHandler { [weak self] in self?.publishReadings() }
            readingsTimer = t
            t.resume()
        }
    }

    /// Another connection carries the session (a move too: StreamClient.finishMove), or it ended: nothing is in flight on
    /// the new one, and the list goes again there, or the Mac would let the players go 10 s after the old one closes.
    func connectionChanged() {
        queue.async { [self] in
            coalescer.reset()
            list.newConnection()
            sendList()
            pump()
        }
    }

    /// The Mac's players: each controller's lights show its number. On any thread.
    func players(_ status: PadStatus) {
        queue.async { [self] in
            for (slot, c) in controllers {
                let n = GamepadPolicy.playerIndex(status.players?.first { $0.slot == Int(slot) }?.player)
                c.playerIndex = n.flatMap { GCControllerPlayerIndex(rawValue: $0) } ?? .indexUnset
            }
        }
    }

    // MARK: On `sill.pad`

    private var now: Double { ProcessInfo.processInfo.systemUptime }

    private static func message(_ payload: Data?) -> Data? {
        payload.map { StreamMessage(kind: .gamepad, timestamp: Date().timeIntervalSince1970, isKeyframe: false, payload: $0).serialized() }
    }

    private func freeSlot() -> UInt8? {
        (0..<UInt8(Gamepad.maxPads)).first { controllers[$0] == nil && $0 != touchSlot }
    }

    /// A controller connected (PadReader).
    fileprivate func attach(_ c: GCController) {
        let id = ObjectIdentifier(c)
        guard slots[id] == nil, c.extendedGamepad != nil, let slot = freeSlot() else { return }
        slots[id] = slot
        controllers[slot] = c
        namesChanged()
        sendList()
    }

    /// It disconnected (PadReader): off the list, so the Mac unplugs its player.
    fileprivate func detach(_ c: GCController) {
        guard let slot = slots.removeValue(forKey: ObjectIdentifier(c)) else { return }
        controllers[slot] = nil
        latency[slot] = nil
        coalescer.detach(slot)
        namesChanged()
        sendList()
        updateHeartbeat()
    }

    /// One report of a controller (PadReader), read only while Game Controller is on.
    fileprivate func report(_ state: GCControllerInputState, from id: ObjectIdentifier) {
        guard padsOn, let slot = slots[id] else { return }
        read(state, slot: slot)
    }

    /// Home and Share are the Mac's while this window's states go (the game reads them), iOS's otherwise.
    fileprivate var takesSystemButtons: Bool { sends && padsOn }

    private func namesChanged() {
        var names = controllers.mapValues { $0.vendorName ?? $0.productCategory }
        if let t = touchSlot { names[t] = GamepadPolicy.touchName }
        onNames?(names)
    }

    /// The list, when the Mac is owed one (GamepadPolicy.ListLedger).
    private func sendList() {
        guard macTakes else { return }
        var pads = controllers.keys.sorted().filter { _ in padsOn }.map { slot in
            let c = controllers[slot]!
            var has: [String] = []
            if c.haptics != nil { has.append("rumble") }
            let buttons = c.physicalInputProfile.buttons
            if [GCInputXboxPaddleOne, GCInputXboxPaddleTwo].contains(where: { buttons[$0] != nil }) { has.append("paddles") }
            if buttons[GCInputButtonShare] != nil { has.append("share") }
            if buttons[GCInputDualShockTouchpadButton] != nil { has.append("touchpad") }
            if c.isAttachedToDevice { has.append("attached") }
            return PadList.Pad(slot: Int(slot), kind: GamepadPolicy.kind(category: c.productCategory),
                               name: c.vendorName ?? c.productCategory, has: has)
        }
        if let t = touchSlot { pads.append(PadList.Pad(slot: Int(t), kind: "touch", name: GamepadPolicy.touchName, has: [])) }
        let now = PadList(pads: pads.sorted { ($0.slot ?? 0) < ($1.slot ?? 0) })
        guard let owed = list.owed(now, on: switchOn, takes: macTakes), let data = Self.message(owed.encoded()) else { return }
        if send(data, {}) { list.sent(owed) } else { retryList() }
    }

    /// The connection refused the list (a move's fence stands for a round trip of the old connection): tried again shortly,
    /// states going or not, until it goes or the Mac takes none.
    private func retryList() {
        guard !listRetryScheduled else { return }
        listRetryScheduled = true
        queue.asyncAfter(deadline: .now() + GamepadPolicy.listRetry) { [weak self] in
            self?.listRetryScheduled = false
            self?.sendList()
        }
    }

    /// One report of a controller, whole, by position.
    private func read(_ s: GCControllerInputState, slot: UInt8) {
        let buttons = s.buttons
        func pressed(_ n: GCButtonElementName) -> Bool { buttons[n]?.pressedInput.isPressed ?? false }
        func has(_ n: GCButtonElementName) -> Bool? { buttons[n].map { $0.pressedInput.isPressed } }
        func named(_ raw: String) -> Bool? { has(GCButtonElementName(rawValue: raw)) }
        var backRight: [Bool?] = [], backLeft: [Bool?] = []
        var sideRight: Bool?, sideLeft: Bool?
        if #available(iOS 17.4, *) {
            backRight = [has(.backRightButton(position: 0)), has(.backRightButton(position: 1))]
            backLeft = [has(.backLeftButton(position: 0)), has(.backLeftButton(position: 1))]
        }
        if #available(iOS 26.4, *) {
            sideRight = has(.rightSideButton)
            sideLeft = has(.leftSideButton)
        }
        let paddles = GamepadPolicy.paddles(xbox: [GCInputXboxPaddleOne, GCInputXboxPaddleTwo, GCInputXboxPaddleThree, GCInputXboxPaddleFour].map(named),
                                            backRight: backRight, backLeft: backLeft, sideRight: sideRight, sideLeft: sideLeft)
        let dpad = s.dpads[.directionPad]
        let ls = s.dpads[.leftThumbstick], rs = s.dpads[.rightThumbstick]
        let held = GamepadPolicy.buttons(
            south: pressed(.a), east: pressed(.b), west: pressed(.x), north: pressed(.y),
            leftShoulder: pressed(.leftShoulder), rightShoulder: pressed(.rightShoulder),
            leftStick: pressed(.leftThumbstickButton), rightStick: pressed(.rightThumbstickButton),
            menu: pressed(.menu), view: pressed(.options), home: pressed(.home), share: pressed(.share),
            up: dpad?.up.isPressed ?? false, down: dpad?.down.isPressed ?? false,
            left: dpad?.left.isPressed ?? false, right: dpad?.right.isPressed ?? false,
            paddles: paddles, touchpad: named(GCInputDualShockTouchpadButton) ?? false)
        latency[slot] = s.lastEventLatency * 1000
        coalescer.read(PadState(slot: slot, held: held,
                                lx: PadState.axis(Double(ls?.xAxis.value ?? 0)), ly: PadState.axis(Double(ls?.yAxis.value ?? 0)),
                                rx: PadState.axis(Double(rs?.xAxis.value ?? 0)), ry: PadState.axis(Double(rs?.yAxis.value ?? 0)),
                                lt: PadState.trigger(Double(buttons[.leftTrigger]?.pressedInput.value ?? 0)),
                                rt: PadState.trigger(Double(buttons[.rightTrigger]?.pressedInput.value ?? 0))))
    }

    /// A state read (a controller's reports, or the touch controller's): the person's use, then a send if one may go.
    private func took(_ state: PadState) {
        coalescer.read(state)
        afterReads()
    }

    fileprivate func afterReads() {
        if sends, coalescer.inUse, now - lastUse >= 1 { lastUse = now; onUse?() }
        updateHeartbeat()
        pump()
    }

    /// Each controller's reading for Settings, when it changed.
    private func publishReadings() {
        var lines: [UInt8: String] = [:]
        for slot in controllers.keys { lines[slot] = GamepadPolicy.readout(coalescer.newest[slot] ?? .neutral(slot: slot), ms: latency[slot]) }
        guard lines != readingsSent else { return }
        readingsSent = lines
        onReadings?(lines)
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
            // A move's fence or no connection: nothing went; it is all owed again, and tried again shortly.
            if !handed { coalescer.refused(m); schedule(after: 0.02) }
        } else if !coalescer.inFlight, !coalescer.dirty.isEmpty {
            schedule(after: max(0.0005, coalescer.lastSent + coalescer.spacing - t))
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

    /// The heartbeat's clock: while states go and a controller (or the touch controller) is there.
    private func updateHeartbeat() {
        let wanted = sends && (!controllers.isEmpty || touchSlot != nil)
        if !wanted { heartbeat?.cancel(); heartbeat = nil; return }
        guard heartbeat == nil else { return }
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + GamepadPolicy.heartbeat, repeating: GamepadPolicy.heartbeat, leeway: .milliseconds(10))
        t.setEventHandler { [weak self] in self?.pump() }
        heartbeat = t
        t.resume()
    }
}

/// This device's game controllers, read once for every window of Sill's. GameController keeps one handler for a
/// controller's reports, so with each window's GamepadLink setting its own, the last window to open, only on its connect
/// screen too, took the controllers from the others, whose games went dead until a controller reconnected. Here each report
/// is read once and handed to every window's link, and each sends what its own Mac takes. On `sill.pad`.
private final class PadReader {
    static let shared = PadReader()
    let queue = DispatchQueue(label: "sill.pad", qos: .userInteractive)

    private struct Listener { weak var link: GamepadLink? }
    // On `queue`.
    private var listeners: [Listener] = []
    /// The connected controllers, in the order they came. Held here: GameController's objects refuse weak references
    /// (objc_initWeak aborted on the iOS 27.1 simulator, 2026-12-20), so a handler finds its controller by its identity.
    private var controllers: [GCController] = []

    private init() {
        let center = NotificationCenter.default
        center.addObserver(forName: .GCControllerDidConnect, object: nil, queue: nil) { [weak self] note in
            guard let c = note.object as? GCController else { return }
            self?.queue.async { self?.connected(c) }
        }
        center.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: nil) { [weak self] note in
            guard let c = note.object as? GCController else { return }
            self?.queue.async { self?.disconnected(c) }
        }
        let existing = GCController.controllers()
        queue.async { [self] in for c in existing { connected(c) } }
    }

    /// A window's link, from its making: it hears of the controllers there are, then of each that comes and goes, and
    /// every report. Any thread.
    func add(_ link: GamepadLink) {
        queue.async { [self, weak link] in
            guard let link else { return }
            listeners.removeAll { $0.link == nil }
            listeners.append(Listener(link: link))
            for c in controllers { link.attach(c) }
        }
    }

    /// A window's link went. Any thread.
    func linkGone() { queue.async { [self] in systemButtonsChanged() } }

    private var links: [GamepadLink] { listeners.compactMap(\.link) }

    private func connected(_ c: GCController) {
        guard c.extendedGamepad != nil, !controllers.contains(where: { $0 === c }) else { return }
        controllers.append(c)
        c.handlerQueue = queue
        // Every report, whole and in order: the buffered input keeps up to 16 between two reads (one is a few ms of a
        // controller's reports; a read takes microseconds), so none is dropped and no tap is lost.
        let input = c.input
        input.queue = queue
        input.inputStateQueueDepth = 16
        let id = ObjectIdentifier(c)
        input.inputStateAvailableHandler = { [weak self] _ in self?.read(id) }
        for link in links { link.attach(c) }
        systemButtonsChanged()
    }

    private func disconnected(_ c: GCController) {
        c.input.inputStateAvailableHandler = nil
        controllers.removeAll { $0 === c }
        for link in links { link.detach(c) }
    }

    /// A controller's reports since the last read, each to every window's link, which then sends if it may.
    private func read(_ id: ObjectIdentifier) {
        guard let c = controllers.first(where: { ObjectIdentifier($0) == id }) else { return }
        let input = c.input
        let hearing = links
        var any = false
        while let state = input.nextInputState() {
            for link in hearing { link.report(state, from: id) }
            any = true
        }
        if any { for link in hearing { link.afterReads() } }
    }

    /// Home and Share are the Mac's while any window's states go (the game reads them), iOS's otherwise. On `queue`.
    func systemButtonsChanged() {
        let state: GCControllerElement.SystemGestureState = links.contains(where: \.takesSystemButtons) ? .disabled : .enabled
        for c in controllers {
            for name in [GCInputButtonHome, GCInputButtonShare] {
                c.physicalInputProfile.buttons[name]?.preferredSystemGestureState = state
            }
        }
    }
}

extension StreamClient {
    /// Game Controller, this device's switch (GamepadPolicy.switchKey): off unless turned on.
    static var gameControllerOn: Bool { UserDefaults.standard.bool(forKey: GamepadPolicy.switchKey) }
    /// Touch Controller, this device's switch (GamepadPolicy.touchSwitchKey): off unless turned on.
    static var touchControllerOn: Bool { UserDefaults.standard.bool(forKey: GamepadPolicy.touchSwitchKey) }

    /// Whether the controllers' states go now, pushed to GamepadLink at each change of what it reads: the switches,
    /// the session, Sill in front, what covers the stream, the Mac's list; and whether the touch controller shows, and
    /// whether Settings reads the controllers live. The switches are the device's, so a change made in this window's
    /// Settings has every other window look too. Main thread.
    func gamepadsChanged() {
        let touch = Self.touchControllerOn
        let pads = Self.gameControllerOn
        let on = pads || touch
        gamepads.update(sends: GamepadPolicy.sends(switchOn: on, connected: connected, active: gamepadActive,
                                                   covered: gamepadCovered, hostGamepads: hostGamepads),
                        takes: GamepadPolicy.sendsList(switchOn: true, connected: connected, hostGamepads: hostGamepads),
                        pads: pads, touch: touch)
        let shown = GamepadPolicy.touchShown(touchOn: touch, connected: connected, active: gamepadActive, covered: gamepadCovered)
        if touchPadShown != shown { touchPadShown = shown }
        gamepads.readingsWanted(pads && gamepadCovered)
        let switches = [pads, touch]
        if Self.gamepadSwitches != switches {
            let first = Self.gamepadSwitches == nil
            Self.gamepadSwitches = switches
            if !first { NotificationCenter.default.post(name: Self.gamepadSwitchesChanged, object: self) }
        }
    }

    /// Why no game on the Mac has this device's controllers now (GamepadPolicy.waiting), nil while they reach games or
    /// without a session. The harness's `-SillTouchPadNote STATE` stands in for the Mac's word.
    var controllersWaiting: String? {
        let mac = macName.isEmpty ? "the Mac" : macName
        #if DEBUG
        if let word = TouchPadDebug.note {
            return GamepadPolicy.waiting(device: Self.deviceWord, mac: mac, hostGamepads: word == "update" ? nil : 0, status: PadStatus.State(rawValue: word))
        }
        #endif
        guard connected else { return nil }
        return GamepadPolicy.waiting(device: Self.deviceWord, mac: mac, hostGamepads: hostGamepads, status: padStatus?.why)
    }

    /// The two switches as some window last read them (`gamepadsChanged`), and the word to the others when they changed.
    private static var gamepadSwitches: [Bool]?
    static let gamepadSwitchesChanged = Notification.Name("SillGamepadSwitchesChanged")

    /// Another window's Settings turned Game Controller or Touch Controller on or off. From init.
    func observeGamepadSwitches() {
        NotificationCenter.default.addObserver(forName: Self.gamepadSwitchesChanged, object: nil, queue: .main) { [weak self] note in
            guard let self, note.object as AnyObject? !== self else { return }
            self.gamepadsChanged()
        }
    }

    /// Kind 55 from the Mac: what it makes of this device's controllers (type 4). From the network queue.
    func gamepadMessage(_ data: Data) {
        guard case .status(let s) = Gamepad.read(data) else { return }
        gamepads.players(s)
        DispatchQueue.main.async { if self.padStatus != s { self.padStatus = s } }
    }

    /// The lines Settings shows under Game Controller: each controller with its player on the Mac, and under it what it
    /// reads now (`readings`, PadReadings).
    func gamepadLines(readings: [UInt8: String]) -> [String] {
        padNames.keys.sorted().map { slot in
            let line = GamepadPolicy.controllerLine(name: padNames[slot] ?? "Controller",
                                                    player: padStatus?.players?.first { $0.slot == Int(slot) }?.player)
            return readings[slot].map { line + "\n" + $0 } ?? line
        }
    }
}

/// The controllers' live readings for Settings (GamepadLink.onReadings), apart from StreamClient so that ten changes a
/// second redraw only the footnote that shows them. Main thread.
final class PadReadings: ObservableObject {
    @Published var lines: [UInt8: String] = [:]
}
