import Foundation
import StreamProtocol

/// The device's rules for its game controllers (docs/game-controller-plan.md §6.2): when a controller's state goes
/// to the Mac (kind 55, Gamepad.swift), how fast, and every word the device shows about it. Pure: StreamClient+Gamepad
/// reads the controllers (GameController) and sends; this decides. Checked with Tests/checks/gamepad.
///
/// Latency is the point: a state goes as soon as the connection took the one before it (never queued behind
/// another, so a slow link carries the newest state, never a backlog), at most every `spacing` (1 ms: faster than any
/// controller reports, so the spacing never holds back a controller's own rate; StreamClient+Gamepad reads each
/// controller report whole, never element by element); a button pressed and
/// let go in between rides in `tapped`, so no press is lost; while anything is held the state goes again every
/// `heartbeat`, so the Mac's watchdog never lets go of a held button; and when the device stops sending (Sill leaves
/// the front, Settings opens, the switch goes off, the session ends) every controller goes neutral once. What is
/// pressed meanwhile (to try a controller in Settings) is never sent (`Coalescer.begin`).
///
/// The Mac keeps a controller plugged in for as long as this device's list has it (type 2, `ListLedger`), and since 2026-12-24
/// for as long as the device is connected (GamepadHostPolicy): a controller leaves the list when it disconnects or its switch goes
/// off, and at nothing else, so no look at Settings, no turn of the device and no move of the session to another connection makes
/// a game lose its player.
enum GamepadPolicy {
    /// Game Controller, this device's switch: off unless turned on (Noah, 2026-12-15: "Toggles on both sides, off by
    /// default").
    static let switchKey = "Sill.gameController"

    /// The least time between two states: 1 ms (2026-12-20; 4 ms before). A Bluetooth controller reports every 4 to
    /// 8 ms and a wired one every 1 to 4 ms, so each report goes as it comes; the Mac takes up to 1,000 a second
    /// (GamepadHostPolicy.maxStatesPerSecond).
    static let spacing = 0.001
    static let heartbeat = 0.25
    /// How much under `heartbeat` after the last send a beat still goes. The clock ticks every `heartbeat` and is as often a
    /// hair early as late; without this every second beat was skipped (2 states a second for a held button in Noah's log,
    /// 2026-12-23, where 4 were meant), half the way to the Mac's watchdog, which lets go after 1 s.
    static let heartbeatSlack = 0.02

    /// Whether the controllers' states go to the Mac now: the switch on, a session, Sill in front and nothing over
    /// the stream (Settings, the tour, pairing, the drawer, the menus), and a Mac whose list says it makes
    /// controllers (`WindowList.gamepads` 1; a locked Mac's list leaves it out).
    static func sends(switchOn: Bool, connected: Bool, active: Bool, covered: Bool, hostGamepads: Int?) -> Bool {
        switchOn && connected && active && !covered && (hostGamepads ?? 0) >= Gamepad.generation
    }

    /// Whether the touch controller shows: its switch on, a session, Sill in front and nothing over the stream. It shows
    /// whatever the Mac says (its states go only as `sends` says), so it can be tried with any Mac.
    static func touchShown(touchOn: Bool, connected: Bool, active: Bool, covered: Bool) -> Bool {
        touchOn && connected && active && !covered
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
        /// The least time between two sends (`GamepadPolicy.spacing`; another only in the check's measurement).
        let spacing: Double

        init(spacing: Double = GamepadPolicy.spacing) { self.spacing = spacing }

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

        /// Something is pressed or moved now (PadState.holdsAnything), or was tapped since the last send: the person's use.
        /// A controller at rest is none, however often it reports, nor is the touch controller coming on screen.
        var inUse: Bool { !tapped.isEmpty || newest.values.contains(where: \.holdsAnything) }

        /// Sending starts (Settings closed, Sill back in front, the session connected): what was pressed and let go while
        /// nothing went is not for the game. What is held now goes, as it is held now.
        mutating func begin() { tapped = [:]; pressedSinceSend = [:] }

        /// A controller gone: its slot forgotten, nothing more sent of it. The list without it (`ListLedger`) has the Mac
        /// unplug its player with everything it held; a state of it after that list, a neutral one too, would have the Mac
        /// plug in a new one.
        mutating func detach(_ slot: UInt8) {
            newest[slot] = nil
            tapped[slot] = nil
            pressedSinceSend[slot] = nil
            dirty.remove(slot)
        }

        /// What to send now, if anything: nothing while the last is with the connection or within `spacing` of it;
        /// the changed slots, or every held one when `heartbeat` has passed. Marks it in flight.
        mutating func next(now: Double) -> PadStates? {
            guard !inFlight, now - lastSent >= spacing else { return nil }
            var slots = dirty
            if now - lastSent >= GamepadPolicy.heartbeat - GamepadPolicy.heartbeatSlack {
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

        /// The connection would not take `m` (a move's fence, none yet): all of it is owed again, its taps with it, and a
        /// press in it that is let go before it goes out is a tap then. Without this a button let go during a move stayed
        /// down on the Mac until its watchdog, and a tap was lost.
        mutating func refused(_ m: PadStates) {
            inFlight = false
            for p in m.pads where newest[p.slot] != nil {
                dirty.insert(p.slot)
                if !p.tapped.isEmpty { tapped[p.slot, default: []].formUnion(p.tapped) }
                pressedSinceSend[p.slot, default: []].formUnion(p.held)
            }
        }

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

    /// What the Mac was told of this device's controllers on the session's connection (type 2), and what it is owed.
    struct ListLedger: Equatable {
        /// The list the connection last took; nil: none yet.
        private(set) var told: PadList?
        /// The Mac stopped taking controllers since (its switch, its lock), and may have let its players go: told again
        /// once it takes them, though nothing changed here.
        private(set) var doubtful = false

        init() {}

        /// What to send now, if anything. `now`: the controllers there are; `on`: a switch is on (Game Controller, Touch
        /// Controller); `takes`: a session whose Mac takes controllers (`sendsList`). With the switches off, once, a list
        /// without any, if the Mac knew of some: else they would stay plugged in there for the rest of the session.
        func owed(_ now: PadList, on: Bool, takes: Bool) -> PadList? {
            guard takes else { return nil }
            if on { return told == now && !doubtful ? nil : now }
            return told?.pads?.isEmpty ?? true ? nil : PadList(pads: [])
        }

        /// The connection took `list`.
        mutating func sent(_ list: PadList) { told = list; doubtful = false }

        /// The Mac takes no controllers now.
        mutating func macStopped() { doubtful = true }

        /// Another connection carries the session (a move too), or it ended: the Mac knows nothing on a new one.
        mutating func newConnection() { self = ListLedger() }
    }

    /// How long after a list the connection refused (a move's fence) it is tried again, states going or not.
    static let listRetry = 0.05

    /// The light GameController shows on a controller for the player the Mac says it is: 0 for player 1 to 3 for player 4;
    /// nil, no light, for none, and for a number that is no player's, whatever a Mac sends.
    static func playerIndex(_ player: Int?) -> Int? {
        player.flatMap { (1...Gamepad.maxPads).contains($0) ? $0 - 1 : nil }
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

    /// A controller's extra buttons as the four paddles, by place: an Xbox Elite's paddles as they are (P1 upper right,
    /// P2 lower right, P3 upper left, P4 lower left); else the back buttons iOS names by side and position (a DualSense
    /// Edge's, a grip's), right then left, the upper first; and a grip's side buttons (iOS 26.4) in a place still free,
    /// the right one at P1 or P2, the left at P3 or P4. Nil for a button the controller does not have.
    static func paddles(xbox: [Bool?], backRight: [Bool?], backLeft: [Bool?], sideRight: Bool?, sideLeft: Bool?) -> [Bool] {
        var slots: [Bool?] = xbox.count == 4 && xbox.contains(where: { $0 != nil }) ? xbox
            : [backRight.first ?? nil, backRight.dropFirst().first ?? nil, backLeft.first ?? nil, backLeft.dropFirst().first ?? nil]
        for (side, places) in [(sideRight, [0, 1]), (sideLeft, [2, 3])] {
            guard let side, let free = places.first(where: { slots[$0] == nil }) else { continue }
            slots[free] = side
        }
        return slots.map { $0 ?? false }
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

    /// What a controller's state reads as, live, under its line in Settings (to try a controller before the Mac makes
    /// one): the buttons held by their Xbox names, each stick's x and y, the triggers, and how long iOS took to hand
    /// over its last report when it says (`ms`).
    static func readout(_ s: PadState, ms: Double? = nil) -> String {
        let names: [(PadButtons, String)] = [(.south, "A"), (.east, "B"), (.west, "X"), (.north, "Y"), (.leftShoulder, "LB"),
                                             (.rightShoulder, "RB"), (.leftStick, "L3"), (.rightStick, "R3"), (.view, "View"),
                                             (.menu, "Menu"), (.home, "Home"), (.share, "Share"), (.up, "↑"), (.down, "↓"),
                                             (.left, "←"), (.right, "→"), (.paddle1, "P1"), (.paddle2, "P2"), (.paddle3, "P3"),
                                             (.paddle4, "P4"), (.touchpad, "Touchpad"), (.mute, "Mute")]
        let held = names.filter { s.held.contains($0.0) }.map(\.1)
        func axis(_ v: Int16) -> String { String(format: "%.2f", Double(v) / 32767).replacingOccurrences(of: "-", with: "−") }
        func trigger(_ v: UInt16) -> String { String(format: "%.2f", Double(v) / 65535) }
        var parts = [held.isEmpty ? "Nothing pressed" : held.joined(separator: " "),
                     "L \(axis(s.lx)) \(axis(s.ly))", "R \(axis(s.rx)) \(axis(s.ry))",
                     "LT \(trigger(s.lt)) RT \(trigger(s.rt))"]
        if let ms, ms.isFinite, ms >= 0 { parts.append("\(Int(ms.rounded())) ms from the controller") }
        return parts.joined(separator: " · ")
    }

    // MARK: Words (Settings › This iPad / This iPhone)

    static let title = "Game Controller"

    /// The footnote under the switch. Off: what it does. On: what this device sees, whatever the Mac says of it: each
    /// controller with what it reads (`controllers`, `controllerLine` and `readout`), or that there is none and where to
    /// pair one; then why no game has them, while none has (`waiting`). Until 2026-12-22 the Mac's word stood in place of
    /// the controllers: with a Mac that can't make one yet, which is every Mac so far, a controller iOS had handed over
    /// had no line here and looked as if it had never been found (Noah, his Xbox controller: "Didn't work … at all, it
    /// worked in other iOS applications").
    static func footnote(on: Bool, device: String, mac: String, waiting: String?, controllers: [String]) -> String {
        guard on else { return "Play games on \(mac) with a controller connected to this \(device) by Bluetooth or a cable." }
        let seen = controllers.isEmpty ? ["No controller found. Pair one in Settings › Bluetooth, or plug one in."] : controllers
        return (seen + [waiting].compactMap { $0 }).joined(separator: "\n")
    }

    /// Whether Sill reads a controller iOS handed over: one with the extended gamepad's elements (every console's), or with
    /// an A button and a stick or a D-pad at least, whatever iOS calls its profile.
    static func reads(extended: Bool, a: Bool, stick: Bool, dpad: Bool) -> Bool { extended || (a && (stick || dpad)) }

    /// The line of a controller Sill does not read (`reads`), so that it is never silently missing.
    static func unreadLine(name: String) -> String { "\(name): Sill can’t read this controller." }

    /// What this device has: each controller's name by its slot, the touch controller's slot while it is plugged in on the
    /// Mac, and the names of the controllers Sill does not read (`reads`).
    struct Seen: Equatable {
        var names: [UInt8: String] = [:]
        var touch: UInt8?
        var unread: [String] = []
    }

    /// The lines under the switch: each controller with its player on the Mac (`players`, by slot) and under it what it reads
    /// now (`readings`, `readout`), by slot, then those Sill does not read. Real controllers while Game Controller is on
    /// (`pads`); the touch controller whenever it is plugged in.
    static func lines(_ seen: Seen, pads: Bool, players: [Int: Int], readings: [UInt8: String]) -> [String] {
        seen.names.keys.sorted().filter { pads || $0 == seen.touch }.map { slot in
            let line = controllerLine(name: seen.names[slot] ?? "Controller", player: players[Int(slot)])
            return readings[slot].map { line + "\n" + $0 } ?? line
        } + (pads ? seen.unread.map(unreadLine) : [])
    }

    /// Why no game on the Mac has this device's controllers now, in words, or nil while they reach games. A Mac whose list
    /// says nothing of controllers is one to update only if it never said a word of them itself (`status`): a locked Mac's
    /// list leaves them out too, and its status says why. Under the switches in Settings, and on the touch controller
    /// itself (TouchPadRoom.note).
    static func waiting(device: String, mac: String, hostGamepads: Int?, status: PadStatus.State?) -> String? {
        if hostGamepads == nil, status == nil { return "Update Sill on \(mac) to use it there." }
        switch status {
        case .off?, nil where hostGamepads == 0:
            return "Turn on Use iPhone and iPad controllers in Sill’s Settings on \(mac)."
        case .notReady?:
            return "This version of Sill on \(mac) can’t make game controllers yet."
        case .unpaired?:
            return "Pair this \(device) with \(mac) to use it."
        case .full?:
            return "\(mac) has four controllers already."
        case .locked?, .offConsole?:
            return "It waits while \(mac) is locked."
        default:
            return nil
        }
    }

    /// Whether Game Controller's footnote speaks of the Mac and the controllers: its own switch on; or Touch Controller's
    /// alone while its controller reaches games (its line is there then). While it does not, Touch Controller's own
    /// footnote says why (`touchFootnote`), once.
    static func noteOn(pads: Bool, touch: Bool, waiting: String?) -> Bool { pads || (touch && waiting == nil) }

    // MARK: Words (the touch controller)

    /// Touch Controller, this device's switch: off unless turned on.
    static let touchSwitchKey = "Sill.touchController"
    static let touchTitle = "Touch Controller"
    /// The touch controller's name for the Mac and in Settings' lines.
    static let touchName = "Touch Controller"

    /// The footnote under the touch controller's switch: while it is on and no game has it, why, first (`waiting`; Noah,
    /// 2026-12-22: "Can it even be used on a game?"); then where the picture still takes touches while it is on
    /// (TouchPadRoom.pictureTakesTouches: upright, since 2026-12-25), what became of the trackpad, and the way back (Noah,
    /// 2026-12-20: the regular touch back only "until they went to settings and toggled the regular touchscreen back").
    /// `trackpad`: its own trackpad is on (`touchTrackpadKey`), so there is one while the usual one is away.
    static func touchFootnote(on: Bool, trackpad: Bool, mac: String, waiting: String?) -> String {
        let what = "Sticks and buttons in place of the trackpad (over the picture held sideways), to play games on \(mac) without a controller. "
            + "Held upright, the picture still takes touches; held sideways or in Full Screen it takes none. "
            + (trackpad ? "The trackpad is a small one in the middle." : "There is no trackpad.") + " Turn it off here to go back."
        guard on, let waiting else { return what }
        return waiting + " " + what
    }

    /// The trackpad in the middle of the touch controller (TouchPadTrackpad), this device's switch under Touch Controller's:
    /// on unless turned off (Noah, 2026-12-25: "The trackpad is on by default with a switch in settings to turn it off").
    static let touchTrackpadKey = "Sill.touchControllerTrackpad"
    static let touchTrackpadDefaultOn = true
    static let touchTrackpadTitle = "Trackpad"
    static let touchTrackpadFootnote = "A trackpad in the middle of the controller that works like Sill’s own: drag to move the pointer, tap to click, two fingers to scroll. Over the picture it is hidden until you touch it."

    /// One line per controller: "Xbox Wireless Controller · Player 1" (no player for a number that is none's).
    static func controllerLine(name: String, player: Int?) -> String {
        playerIndex(player).map { "\(name) · Player \($0 + 1)" } ?? name
    }
}
