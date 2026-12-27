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
/// (`readingsWanted`), and hears which controllers there are (`onSeen`), the person's use (`onUse`, at most once a second)
/// and each controller's live reading (`onReadings`, ten times a second while wanted).
///
/// A Debug build says each controller event on the console, "controller: …" (`PadLog`): what iOS lists and hands over, the
/// presses, and whether the states go to the Mac.
final class GamepadLink {
    private let queue = PadReader.shared.queue
    private var coalescer = GamepadPolicy.Coalescer()
    /// Every controller's state goes through it into the coalescer: each its own, or all as one (Combine Controllers).
    private var combiner = GamepadPolicy.Combiner()
    /// The Mac's last word, for the lights of a controller that comes later (`showPlayers`).
    private var status: PadStatus?
    /// Each controller's slot, 0–3, by the controller, as every window has it (PadReader.slots).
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
    /// The controllers there are, at each change. On `sill.pad`.
    private let onSeen: (GamepadPolicy.Seen) -> Void
    /// The person pressed or moved something (the device's auto-lock hold). On `sill.pad`.
    private let onUse: () -> Void
    /// Each controller's reading as Settings shows it (GamepadPolicy.readout), by slot. On `sill.pad`.
    private let onReadings: ([UInt8: String]) -> Void
    /// The controllers iOS handed over that Sill does not read (GamepadPolicy.reads), by name.
    private var unreadNames: [String] = []

    /// Everything it tells is given here, before a controller can attach on `sill.pad`: set after, the names of those
    /// already connected could be told to nobody.
    init(send: @escaping (Data, @escaping () -> Void) -> Bool, onSeen: @escaping (GamepadPolicy.Seen) -> Void,
         onUse: @escaping () -> Void, onReadings: @escaping ([UInt8: String]) -> Void) {
        self.send = send
        self.onSeen = onSeen
        self.onUse = onUse
        self.onReadings = onReadings
        PadReader.shared.add(self)
    }

    /// A window's link going: the controllers' Home and Share may be iOS's again.
    deinit { PadReader.shared.linkGone() }

    /// What the main thread knows, at each change: whether states go now (GamepadPolicy.sends), whether the session's Mac
    /// takes controllers (`takes`: sendsList, whatever the switches), and the three switches: Game Controller (`pads`), Touch
    /// Controller (`touch`) and Combine Controllers (`combined`). Stopping sends every controller's neutral state once; a
    /// switch going off unplugs its controllers on the Mac, by the list. Any thread.
    func update(sends newSends: Bool, takes: Bool, pads: Bool, touch: Bool, combined: Bool) {
        queue.async { [self] in
            let was = sends
            let padsWere = padsOn
            if [was, macTakes, padsOn, touchOn] != [newSends, takes, pads, touch] {
                PadLog.say("states \(newSends ? "go to the Mac" : "stay here") (Game Controller \(pads ? "on" : "off"), Touch Controller "
                           + "\(touch ? "on" : "off"), the Mac takes \(takes ? "them" : "none"))")
            }
            sends = newSends
            macTakes = takes
            switchOn = pads || touch
            padsOn = pads
            touchOn = touch
            if padsWere, !pads { for slot in controllers.keys { combiner.detach(slot, from: &coalescer) } }
            if !padsWere, pads { for slot in controllers.keys { combiner.attach(slot) } }
            // What changes who has which slot (GamepadPolicy.Slots); a controller that had none may have one then, once every window
            // has heard of it.
            let regroups = combined != combiner.on
            if !touch { PadReader.shared.slots.touchOff() }
            if !combined { PadReader.shared.slots.separate() }
            touchMoves()
            if regroups || !touch { queue.async { PadReader.shared.fill() } }
            if combined != combiner.on {
                combiner.turn(combined, &coalescer)
                PadLog.say("Combine Controllers \(combined ? "on" : "off")")
                showPlayers()
            }
            if !takes { list.macStopped() }
            if was, !newSends, let m = coalescer.leave(now: now), let data = Self.message(m.encoded()) {
                coalescer.reset()
                combiner.leave()
                if !send(data, {}) { coalescer.leaveRefused(); retryList() }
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
                guard touchOn else { return }
                PadReader.shared.slots.takeTouch(combined: combiner.on)
                guard let free = PadReader.shared.slots.touch else { return }
                touchSlot = free
                combiner.attach(free)
                seenChanged()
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
            self.status = status
            showPlayers()
        }
    }

    // MARK: On `sill.pad`

    /// Each controller's lights as the Mac last said, all alike while they are combined.
    private func showPlayers() {
        for (slot, c) in controllers {
            let known = Int(GamepadPolicy.macSlot(slot, combined: combiner.on))
            let n = GamepadPolicy.playerIndex(status?.players?.first { $0.slot == known }?.player)
            c.playerIndex = n.flatMap { GCControllerPlayerIndex(rawValue: $0) } ?? .indexUnset
        }
    }

    private var now: Double { ProcessInfo.processInfo.systemUptime }

    private static func message(_ payload: Data?) -> Data? {
        payload.map { StreamMessage(kind: .gamepad, timestamp: Date().timeIntervalSince1970, isKeyframe: false, payload: $0).serialized() }
    }

    /// Its controllers are one player here (Combine Controllers).
    fileprivate var combines: Bool { combiner.on }

    /// The touch controller where PadReader.slots has it now: in another slot, or out of use.
    private func touchMoves() {
        let now = PadReader.shared.slots.touch
        guard let was = touchSlot, was != now else { return }
        touchSlot = now
        // What it holds goes with it: combined, the Mac's one player reads as before.
        if let now, var held = combiner.parts[was] {
            held.slot = now
            combiner.read(held, into: &coalescer)
        }
        combiner.detach(was, from: &coalescer)
        seenChanged()
    }

    /// A controller connected (PadReader).
    fileprivate func attach(_ c: GCController) {
        let id = ObjectIdentifier(c)
        touchMoves()
        guard slots[id] == nil, let slot = PadReader.shared.slots.pads[id] else { return }
        slots[id] = slot
        controllers[slot] = c
        if padsOn { combiner.attach(slot) }
        // Combined, it may be a player's already: the Mac says nothing new of that one.
        if combiner.on, padsOn { showPlayers() }
        seenChanged()
        sendList()
    }

    /// The controllers Sill does not read changed (PadReader).
    fileprivate func unread(_ names: [String]) {
        unreadNames = names
        seenChanged()
    }

    /// It disconnected (PadReader): off the list, so the Mac unplugs its player. Combined, the others' player lets go of what this
    /// one held, at once: the state without it goes now, not with the next beat a quarter of a second on.
    fileprivate func detach(_ c: GCController) {
        guard let slot = slots.removeValue(forKey: ObjectIdentifier(c)) else { return }
        controllers[slot] = nil
        latency[slot] = nil
        combiner.detach(slot, from: &coalescer)
        seenChanged()
        sendList()
        updateHeartbeat()
        pump()
    }

    /// One report of a controller (PadReader), read only while Game Controller is on.
    fileprivate func report(_ state: GCControllerInputState, from id: ObjectIdentifier) {
        guard padsOn, let slot = slots[id] else { return }
        read(state, slot: slot)
    }

    /// Home and Share are the Mac's while this window's states go (the game reads them), iOS's otherwise.
    fileprivate var takesSystemButtons: Bool { sends && padsOn }

    private func seenChanged() {
        var names = controllers.mapValues(PadReader.name)
        if let t = touchSlot { names[t] = GamepadPolicy.touchName }
        onSeen(GamepadPolicy.Seen(names: names, touch: touchSlot, unread: unreadNames))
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
            return PadList.Pad(slot: Int(slot), kind: GamepadPolicy.kind(category: c.productCategory), name: PadReader.name(c), has: has)
        }
        if let t = touchSlot { pads.append(PadList.Pad(slot: Int(t), kind: "touch", name: GamepadPolicy.touchName, has: [])) }
        let now = GamepadPolicy.list(pads, combined: combiner.on)
        guard let owed = list.owed(now, on: switchOn, takes: macTakes), let data = Self.message(owed.encoded()) else { return }
        if send(data, {}) { list.sent(owed) } else { retryList() }
    }

    /// The neutral states of the leave again, where the connection refused them, while still nothing else goes.
    private func sendLeave() {
        guard !sends, macTakes, let m = coalescer.leaveAgain(), let data = Self.message(m.encoded()) else { return }
        if !send(data, {}) { coalescer.leaveRefused(); retryList() }
    }

    /// The connection refused the list, or the leave (a move's fence stands for a round trip of the old connection): tried again
    /// shortly, states going or not, until it goes or the Mac takes none.
    private func retryList() {
        guard !listRetryScheduled else { return }
        listRetryScheduled = true
        queue.asyncAfter(deadline: .now() + GamepadPolicy.listRetry) { [weak self] in
            self?.listRetryScheduled = false
            self?.sendLeave()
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
        let state = PadState(slot: slot, held: held,
                             lx: PadState.axis(Double(ls?.xAxis.value ?? 0)), ly: PadState.axis(Double(ls?.yAxis.value ?? 0)),
                             rx: PadState.axis(Double(rs?.xAxis.value ?? 0)), ry: PadState.axis(Double(rs?.yAxis.value ?? 0)),
                             lt: PadState.trigger(Double(buttons[.leftTrigger]?.pressedInput.value ?? 0)),
                             rt: PadState.trigger(Double(buttons[.rightTrigger]?.pressedInput.value ?? 0)))
        PadLog.report(state, was: combiner.parts[slot], from: controllers[slot], now: now)
        combiner.read(state, into: &coalescer)
    }

    /// A state read (a controller's reports, or the touch controller's): the person's use, then a send if one may go.
    private func took(_ state: PadState) {
        combiner.read(state, into: &coalescer)
        afterReads()
    }

    fileprivate func afterReads() {
        if sends, coalescer.inUse, now - lastUse >= 1 { lastUse = now; onUse() }
        updateHeartbeat()
        pump()
    }

    /// Each controller's reading for Settings, when it changed.
    private func publishReadings() {
        var lines: [UInt8: String] = [:]
        for slot in controllers.keys { lines[slot] = GamepadPolicy.readout(combiner.parts[slot] ?? .neutral(slot: slot), ms: latency[slot]) }
        guard lines != readingsSent else { return }
        readingsSent = lines
        onReadings(lines)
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
    /// A connected controller and its buffered input, whose handler reads it. Both held here: GameController's objects refuse
    /// weak references (objc_initWeak aborted on the iOS 27.1 simulator, 2026-12-20), so a handler finds its controller by
    /// its identity.
    private struct Pad { let controller: GCController, input: GCControllerLiveInput }
    // On `queue`.
    private var listeners: [Listener] = []
    /// The connected controllers Sill reads, in the order they came.
    private var pads: [Pad] = []
    /// Those iOS handed over that it does not (GamepadPolicy.reads).
    private var unread: [GCController] = []
    /// Which slot each has, in every window (GamepadPolicy.Slots).
    fileprivate var slots = GamepadPolicy.Slots<ObjectIdentifier>()

    static func name(_ c: GCController) -> String { c.vendorName ?? c.productCategory }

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
        look()
        #if DEBUG
        PadStandIn.connectIfAsked()
        #endif
    }

    /// The controllers iOS lists now, those not known yet read from here on: at the start, and again whenever Game Controller
    /// is looked at or turned on (StreamClient.gamepadsChanged), so none waits for a notice that went by. Main thread.
    func look() {
        let listed = GCController.controllers()
        PadLog.say("iOS lists \(listed.count)" + (listed.isEmpty ? "" : ": " + listed.map(Self.name).joined(separator: ", ")))
        queue.async { [self] in for c in listed { connected(c) } }
    }

    /// A window's link, from its making: it hears of the controllers there are, then of each that comes and goes, and
    /// every report. Any thread.
    func add(_ link: GamepadLink) {
        queue.async { [self, weak link] in
            guard let link else { return }
            listeners.removeAll { $0.link == nil }
            listeners.append(Listener(link: link))
            for p in pads { link.attach(p.controller) }
            if !unread.isEmpty { link.unread(unread.map(Self.name)) }
        }
    }

    /// A window's link went. Any thread.
    func linkGone() { queue.async { [self] in systemButtonsChanged() } }

    private var links: [GamepadLink] { listeners.compactMap(\.link) }

    private func connected(_ c: GCController) {
        guard !pads.contains(where: { $0.controller === c }), !unread.contains(where: { $0 === c }) else { return }
        let input = c.input, extended = c.extendedGamepad != nil
        let reads = GamepadPolicy.reads(extended: extended, a: input.buttons[.a] != nil, stick: input.dpads[.leftThumbstick] != nil,
                                        dpad: input.dpads[.directionPad] != nil)
        PadLog.say("connected: \(Self.name(c)) (\(c.productCategory)), \(extended ? "an extended gamepad" : "no extended gamepad"), "
                   + (reads ? "read" : "NOT read: no A button with a stick or a D-pad") + (c.isAttachedToDevice ? ", attached" : ""))
        guard reads else {
            unread.append(c)
            for link in links { link.unread(unread.map(Self.name)) }
            return
        }
        pads.append(Pad(controller: c, input: input))
        c.handlerQueue = queue
        // Every report, whole and in order: the buffered input keeps up to 16 between two reads (one is a few ms of a
        // controller's reports; a read takes microseconds), so none is dropped and no tap is lost.
        input.queue = queue
        input.inputStateQueueDepth = 16
        let id = ObjectIdentifier(c)
        input.inputStateAvailableHandler = { [weak self] _ in self?.read(id) }
        fill()
        systemButtonsChanged()
    }

    private func disconnected(_ c: GCController) {
        PadLog.say("disconnected: \(Self.name(c))")
        if unread.contains(where: { $0 === c }) {
            unread.removeAll { $0 === c }
            for link in links { link.unread(unread.map(Self.name)) }
        }
        pads.first { $0.controller === c }?.input.inputStateAvailableHandler = nil
        pads.removeAll { $0.controller === c }
        for link in links { link.detach(c) }
        slots.gone(ObjectIdentifier(c))
        fill()
    }

    /// A slot for each controller that has none, where there is one now, in every window. On `queue`.
    func fill() {
        let combined = links.contains(where: \.combines)
        for p in pads where slots.pads[ObjectIdentifier(p.controller)] == nil {
            guard slots.pad(ObjectIdentifier(p.controller), combined: combined) != nil else { continue }
            for link in links { link.attach(p.controller) }
        }
    }

    /// A controller's reports since the last read, each to every window's link, which then sends if it may.
    private func read(_ id: ObjectIdentifier) {
        guard let input = pads.first(where: { ObjectIdentifier($0.controller) == id })?.input else { return }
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
        for p in pads {
            for name in [GCInputButtonHome, GCInputButtonShare] {
                p.controller.physicalInputProfile.buttons[name]?.preferredSystemGestureState = state
            }
        }
    }
}

/// A Debug build's lines about the controllers, one for each event: "controller: iOS lists 1: …", "controller: connected: …",
/// "controller: Xbox Wireless Controller: A · L 0.00 0.00 · …" at each press and release (a stick or a trigger moving alone,
/// once a second), "controller: states go to the Mac (…)", "controller: the Mac says notReady". Nothing in a release build.
private enum PadLog {
    static func say(_ what: @autoclosure () -> String) {
        #if DEBUG
        print("controller: " + what())
        #endif
    }

    #if DEBUG
    private static var movedAt: [UInt8: Double] = [:]
    #endif

    /// A report `state` after `was`. On `sill.pad`.
    static func report(_ state: PadState, was: PadState?, from c: GCController?, now: Double) {
        #if DEBUG
        guard let c else { return }
        if state.held == was?.held {
            guard now - (movedAt[state.slot] ?? -.infinity) >= 1 else { return }
            movedAt[state.slot] = now
        }
        say("\(PadReader.name(c)): \(GamepadPolicy.readout(state))")
        #endif
    }
}

#if DEBUG
/// `-SillPadDemo 1`: a controller of GameController's own making for the harness (GCVirtualController with its drawing
/// hidden), handed to Sill as a real one is: iOS's connect notice, its buffered input, its reports. Then held: A and RB down,
/// the left stick up and right, the right trigger half way. So a simulator, which has no controller, shows the whole way
/// from iOS to Settings' line; what a console's controller has over it (Bluetooth, Home, Share, paddles) it cannot.
private enum PadStandIn {
    private static var pad: GCVirtualController?

    /// Main thread.
    static func connectIfAsked() {
        guard UserDefaults.standard.bool(forKey: "SillPadDemo"), pad == nil else { return }
        let asked = GCVirtualController.Configuration()
        asked.elements = [GCInputLeftThumbstick, GCInputRightThumbstick, GCInputButtonA, GCInputButtonB, GCInputButtonX, GCInputButtonY,
                          GCInputLeftShoulder, GCInputRightShoulder, GCInputLeftTrigger, GCInputRightTrigger]
        asked.isHidden = true
        let virtual = GCVirtualController(configuration: asked)
        pad = virtual
        virtual.connect { error in
            PadLog.say("the stand-in " + (error.map { "did not connect: \($0.localizedDescription)" } ?? "connected"))
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                virtual.setValue(1, forButtonElement: GCInputButtonA)
                virtual.setValue(1, forButtonElement: GCInputRightShoulder)
                virtual.setValue(0.5, forButtonElement: GCInputRightTrigger)
                virtual.setPosition(CGPoint(x: 0.6, y: 0.5), forDirectionPadElement: GCInputLeftThumbstick)
            }
        }
    }
}
#endif

extension StreamClient {
    /// Game Controller, this device's switch (GamepadPolicy.switchKey): off unless turned on.
    static var gameControllerOn: Bool { UserDefaults.standard.bool(forKey: GamepadPolicy.switchKey) }
    /// Touch Controller, this device's switch (GamepadPolicy.touchSwitchKey): off unless turned on.
    static var touchControllerOn: Bool { UserDefaults.standard.bool(forKey: GamepadPolicy.touchSwitchKey) }
    /// Combine Controllers, this device's switch (GamepadPolicy.combineSwitchKey): off unless turned on.
    static var combineControllersOn: Bool { UserDefaults.standard.bool(forKey: GamepadPolicy.combineSwitchKey) }

    /// Whether the controllers' states go now, pushed to GamepadLink at each change of what it reads: the switches,
    /// the session, Sill in front, what covers the stream, the Mac's list; and whether the touch controller shows, and
    /// whether Settings reads the controllers live. The switches are the device's, so a change made in this window's
    /// Settings has every other window look too. Main thread.
    func gamepadsChanged() {
        let touch = Self.touchControllerOn
        let pads = Self.gameControllerOn
        let combined = Self.combineControllersOn
        let on = pads || touch
        gamepads.update(sends: GamepadPolicy.sends(switchOn: on, connected: connected, active: gamepadActive,
                                                   covered: gamepadCovered, hostGamepads: hostGamepads),
                        takes: GamepadPolicy.sendsList(switchOn: true, connected: connected, hostGamepads: hostGamepads),
                        pads: pads, touch: touch, combined: combined)
        let shown = GamepadPolicy.touchShown(touchOn: touch, connected: connected, active: gamepadActive, covered: gamepadCovered)
        if touchPadShown != shown { touchPadShown = shown }
        gamepads.readingsWanted(pads && gamepadCovered)
        if pads { PadReader.shared.look() }
        takeControllerEvents(pads)
        let switches = [pads, touch, combined]
        if Self.gamepadSwitches != switches {
            let first = Self.gamepadSwitches == nil
            Self.gamepadSwitches = switches
            if !first { NotificationCenter.default.post(name: Self.gamepadSwitchesChanged, object: self) }
        }
    }

    /// While Game Controller is on, this window says that it takes a controller's events through GameController, whatever has
    /// focus in it. iOS 18 and later route them by the view in front: Apple's words for the interaction (SwiftUI's
    /// handlesGameControllerEvents) are "should be delivered through the GameController framework when the view, or one of its
    /// descendants has focus", and the stream's input view has it for the whole session. Main thread.
    private func takeControllerEvents(_ on: Bool) {
        guard #available(iOS 18.0, *), let window = displayView.window else { return }
        let taking = window.interactions.compactMap { $0 as? GCEventInteraction }
        if on, taking.isEmpty {
            let interaction = GCEventInteraction()
            interaction.handledEventTypes = .gamepad
            window.addInteraction(interaction)
        } else if !on {
            for interaction in taking { window.removeInteraction(interaction) }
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

    /// The three switches as some window last read them (`gamepadsChanged`), and the word to the others when they changed.
    private static var gamepadSwitches: [Bool]?
    static let gamepadSwitchesChanged = Notification.Name("SillGamepadSwitchesChanged")

    /// Another window's Settings turned Game Controller, Touch Controller or Combine Controllers on or off. From init.
    func observeGamepadSwitches() {
        NotificationCenter.default.addObserver(forName: Self.gamepadSwitchesChanged, object: nil, queue: .main) { [weak self] note in
            guard let self, note.object as AnyObject? !== self else { return }
            self.gamepadsChanged()
        }
    }

    /// Kind 55 from the Mac: what it makes of this device's controllers (type 4). From the network queue.
    func gamepadMessage(_ data: Data) {
        guard case .status(let s) = Gamepad.read(data) else { return }
        PadLog.say("the Mac says \(s.why.rawValue), \(s.players?.count ?? 0) player\(s.players?.count == 1 ? "" : "s")")
        gamepads.players(s)
        DispatchQueue.main.async { if self.padStatus != s { self.padStatus = s } }
    }

    /// Settings' Connected Controllers (GamepadPolicy.rows), the switches given as Settings has them. Main thread.
    func controllerRows(pads: Bool, touch: Bool, combined: Bool, readings: [UInt8: String]) -> [GamepadPolicy.Row] {
        #if DEBUG
        if let demo = PadsDemo.asked {
            return GamepadPolicy.rows(demo.seen(touch: touch), pads: pads, touch: touch, combined: combined, players: demo.players(combined: combined),
                                      readings: pads ? demo.readings : [:], joins: false)
        }
        #endif
        var players: [Int: Int] = [:]
        for p in padStatus?.players ?? [] { if let slot = p.slot, let player = p.player { players[slot] = player } }
        return GamepadPolicy.rows(padsSeen, pads: pads, touch: touch, combined: combined, players: players, readings: readings,
                                  joins: connected && controllersWaiting == nil)
    }

    /// Whether iOS reports a controller at all, for Game Controller's footnote. Main thread.
    var controllerFound: Bool {
        #if DEBUG
        if let demo = PadsDemo.asked { return demo.count > 0 }
        #endif
        return padsSeen.names.keys.contains { $0 != padsSeen.touch } || !padsSeen.unread.isEmpty
    }
}

#if DEBUG
/// `-SillPads 0|1|2`: Settings' Connected Controllers as with that many real controllers, for photos: an Xbox one with A held
/// and its left stick pushed, then a DualSense at rest; the touch controller after them while its switch is on, and every one
/// the player the Mac would make it. Nothing is connected, read or sent.
struct PadsDemo {
    let count: Int

    static var asked: PadsDemo? {
        UserDefaults.standard.string(forKey: "SillPads").flatMap(Int.init).map { PadsDemo(count: min(max(0, $0), 2)) }
    }

    func seen(touch: Bool) -> GamepadPolicy.Seen {
        var names: [UInt8: String] = [:]
        for (i, name) in ["Xbox Wireless Controller", "DualSense Wireless Controller"].prefix(count).enumerated() { names[UInt8(i)] = name }
        guard touch else { return GamepadPolicy.Seen(names: names) }
        names[UInt8(count)] = GamepadPolicy.touchName
        return GamepadPolicy.Seen(names: names, touch: UInt8(count))
    }

    func players(combined: Bool) -> [Int: Int] { combined ? [0: 1] : [0: 1, 1: 2, 2: 3] }

    var readings: [UInt8: String] {
        var out: [UInt8: String] = [:]
        if count > 0 { out[0] = GamepadPolicy.readout(PadState(slot: 0, held: .south, lx: 19660, ly: 16383), ms: 4) }
        if count > 1 { out[1] = GamepadPolicy.readout(.neutral(slot: 1), ms: 4) }
        return out
    }
}
#endif

/// The controllers' live readings for Settings (GamepadLink.onReadings), apart from StreamClient so that ten changes a
/// second redraw only the footnote that shows them. Main thread.
final class PadReadings: ObservableObject {
    @Published var lines: [UInt8: String] = [:]
}
