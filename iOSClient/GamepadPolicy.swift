import Foundation
import StreamProtocol

/// The device's rules for its game controllers (docs/game-controller-plan.md §6.2): when a controller's state goes
/// to the Mac (kind 55, Gamepad.swift), how fast, and every word the device shows about it. Pure: StreamClient+Gamepad
/// reads the controllers (GameController) and sends; this decides. Checked with Tests/checks/gamepad.
///
/// Latency is the point: a state goes as soon as the connection took the one before it (never queued behind
/// another, so a slow link carries the newest state, never a backlog), at most every `spacing`; a button pressed and
/// let go in between rides in `tapped`, so no press is lost; while anything is held the state goes again every
/// `heartbeat`, so the Mac's watchdog never lets go of a held button; and when the device stops sending (Sill leaves
/// the front, Settings opens, the switch goes off, the session ends) every controller goes neutral once.
enum GamepadPolicy {
    /// Game Controller, this device's switch: off unless turned on (Noah, 2026-12-15: "Toggles on both sides, off by
    /// default").
    static let switchKey = "Sill.gameController"

    static let spacing = 0.004
    static let heartbeat = 0.25

    /// Whether the controllers' states go to the Mac now: the switch on, a session, Sill in front and nothing over
    /// the stream (Settings, the tour, pairing, the drawer, the menus), and a Mac whose list says it makes
    /// controllers (`WindowList.gamepads` 1; a locked Mac's list leaves it out).
    static func sends(switchOn: Bool, connected: Bool, active: Bool, covered: Bool, hostGamepads: Int?) -> Bool {
        switchOn && connected && active && !covered && (hostGamepads ?? 0) >= Gamepad.generation
    }

    /// Whether the list of controllers goes to the Mac (type 2): as `sends`, since a Mac that makes none has no use
    /// for it.
    static func sendsList(switchOn: Bool, connected: Bool, hostGamepads: Int?) -> Bool {
        switchOn && connected && (hostGamepads ?? 0) >= Gamepad.generation
    }

    /// The coalescer: each controller's newest state, what was tapped since the last send, and whether the
    /// connection has taken the last message.
    struct Coalescer: Equatable {
        /// Each slot's newest state (held, sticks, triggers), as read.
        private(set) var newest: [UInt8: PadState] = [:]
        /// Each slot's buttons pressed and let go since its last send.
        private(set) var tapped: [UInt8: PadButtons] = [:]
        /// The slots changed since the last send.
        private(set) var dirty: Set<UInt8> = []
        /// A message is with the connection, not taken yet.
        private(set) var inFlight = false
        private(set) var lastSent = -Double.infinity
        private(set) var seq: UInt16 = 0

        init() {}

        /// A controller's reading changed: a button that was held and is not any more, and was pressed since the
        /// last send, is a tap.
        mutating func read(_ state: PadState) {
            let slot = state.slot
            let was = newest[slot]?.held ?? []
            let released = was.subtracting(state.held)
            // A button let go before its press went out: the press would be lost without its tap.
            let unsent = released.intersection(pressedSinceSend[slot] ?? [])
            if !unsent.isEmpty { tapped[slot, default: []].formUnion(unsent) }
            pressedSinceSend[slot, default: []].formUnion(state.held.subtracting(was))
            var s = state
            s.tapped = []
            newest[slot] = s
            dirty.insert(slot)
        }

        /// Buttons pressed since the last send, per slot (to tell a tap from a release of something already sent).
        private var pressedSinceSend: [UInt8: PadButtons] = [:]

        /// A controller detached: its slot forgotten, after its neutral state goes (`leave`).
        mutating func detach(_ slot: UInt8) {
            newest[slot] = .neutral(slot: slot)
            tapped[slot] = nil
            pressedSinceSend[slot] = nil
            dirty.insert(slot)
        }

        /// What to send now, if anything: nothing while the last is with the connection or within `spacing` of it;
        /// the changed slots, or every held one when `heartbeat` has passed. Marks it in flight.
        mutating func next(now: Double) -> PadStates? {
            guard !inFlight, now - lastSent >= GamepadPolicy.spacing else { return nil }
            var slots = dirty
            if now - lastSent >= GamepadPolicy.heartbeat {
                slots.formUnion(newest.filter { $0.value.holdsAnything }.map(\.key))
            }
            guard !slots.isEmpty else { return nil }
            let pads = slots.sorted().prefix(Gamepad.maxPads).map { slot -> PadState in
                var s = newest[slot] ?? .neutral(slot: slot)
                s.tapped = tapped[slot] ?? []
                return s
            }
            for p in pads { dirty.remove(p.slot); tapped[p.slot] = nil; pressedSinceSend[p.slot] = nil }
            seq &+= 1
            inFlight = true
            lastSent = now
            return PadStates(seq: seq, pads: Array(pads))
        }

        /// The connection took the last message.
        mutating func taken() { inFlight = false }

        /// The connection is gone or replaced: nothing is in flight on it.
        mutating func reset() { inFlight = false }

        /// Sending stops: every known controller's neutral state, once, now (whatever is in flight), and nothing
        /// pending after it. Nil when no controller ever sent anything.
        mutating func leave(now: Double) -> PadStates? {
            let slots = newest.keys.sorted()
            newest = Dictionary(uniqueKeysWithValues: slots.map { ($0, PadState.neutral(slot: $0)) })
            tapped = [:]; pressedSinceSend = [:]; dirty = []
            guard !slots.isEmpty else { return nil }
            seq &+= 1
            inFlight = true
            lastSent = now
            return PadStates(seq: seq, pads: slots.prefix(Gamepad.maxPads).map { .neutral(slot: $0) })
        }
    }

    /// A reading's buttons from the controller's elements, by position.
    static func buttons(south: Bool, east: Bool, west: Bool, north: Bool, leftShoulder: Bool, rightShoulder: Bool,
                        leftStick: Bool, rightStick: Bool, menu: Bool, view: Bool, home: Bool, share: Bool,
                        up: Bool, down: Bool, left: Bool, right: Bool, paddles: [Bool] = [], touchpad: Bool = false) -> PadButtons {
        var b: PadButtons = []
        let pairs: [(Bool, PadButtons)] = [(south, .south), (east, .east), (west, .west), (north, .north),
                                           (leftShoulder, .leftShoulder), (rightShoulder, .rightShoulder),
                                           (leftStick, .leftStick), (rightStick, .rightStick), (menu, .menu), (view, .view),
                                           (home, .home), (share, .share), (up, .up), (down, .down), (left, .left), (right, .right),
                                           (touchpad, .touchpad)]
        for (on, button) in pairs where on { b.insert(button) }
        let paddleBits: [PadButtons] = [.paddle1, .paddle2, .paddle3, .paddle4]
        for (i, on) in paddles.prefix(4).enumerated() where on { b.insert(paddleBits[i]) }
        return b
    }

    /// The family a controller's product category names (GCController.productCategory), for the Mac's log.
    static func kind(category: String) -> String {
        let c = category.lowercased()
        if c.contains("xbox") { return "xbox" }
        if c.contains("dualsense") { return "dualsense" }
        if c.contains("dualshock") { return "dualshock" }
        if c.contains("switch") || c.contains("joy-con") { return "switch" }
        return "other"
    }

    // MARK: Words (Settings › This iPad / This iPhone)

    static let title = "Game Controller"

    /// The footnote under the switch: what it does, and what the Mac said.
    static func footnote(on: Bool, device: String, mac: String, hostGamepads: Int?, status: PadStatus.State?, controllers: [String]) -> String {
        let what = "Play games on \(mac) with a controller connected to this \(device). Connect one in Settings › Bluetooth."
        guard on else { return what }
        if hostGamepads == nil { return what + " " + "Update Sill on \(mac) to use it there." }
        switch status {
        case .off?, nil where hostGamepads == 0:
            return what + " " + "Turn on Use iPhone and iPad controllers in Sill’s Settings on \(mac)."
        case .notReady?:
            return what + " " + "This version of Sill on \(mac) can’t make game controllers yet."
        case .unpaired?:
            return what + " " + "Pair this \(device) with \(mac) to use it."
        case .full?:
            return what + " " + "\(mac) has four controllers already."
        case .locked?, .offConsole?:
            return what + " " + "It waits while \(mac) is locked."
        default:
            if controllers.isEmpty { return "No controller is connected. Connect one in Settings › Bluetooth." }
            return controllers.joined(separator: "\n")
        }
    }

    /// One line per controller: "Xbox Wireless Controller · Player 1".
    static func controllerLine(name: String, player: Int?) -> String {
        player.map { "\(name) · Player \($0)" } ?? name
    }
}
