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
///
/// With Combine Controllers on, all of them are one to the Mac (`Combiner`, `list`): made one here, so every Mac takes them.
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
        mutating func begin() {
            tapped = [:]; pressedSinceSend = [:]
            if owesLeave { dirty.formUnion(newest.keys); owesLeave = false }
        }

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

        /// The connection would not take the leave (a move's fence): it is owed still, or what was held as Settings opened stays
        /// held in the game until the Mac's watchdog, a second later. Paid by `leaveAgain`, or by the states as sending starts.
        private(set) var owesLeave = false
        mutating func leaveRefused() { owesLeave = true; inFlight = false }

        /// The leave once more, if it is owed: neutral for each controller still there. One gone since is left out: a state of it
        /// after the list without it would have the Mac plug in a new one.
        mutating func leaveAgain() -> PadStates? {
            guard owesLeave else { return nil }
            owesLeave = false
            guard !newest.isEmpty else { return nil }
            seq &+= 1
            return PadStates(seq: seq, pads: newest.keys.sorted().prefix(Gamepad.maxPads).map { .neutral(slot: $0) })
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

    /// The touch controller's slot beside `taken`, the connected controllers': the first of the four that is free. With all four
    /// taken it has a fifth while they are combined, this device's own number and never the Mac's (`list` and `Combiner` send
    /// `Gamepad.combinedSlot`): the Mac has room for the one player they are. Not combined there is none, and it is not in use.
    static func touchSlot(beside taken: Set<UInt8>, combined: Bool) -> UInt8? {
        (0..<UInt8(Gamepad.maxPads) + (combined ? 1 : 0)).first { !taken.contains($0) }
    }

    /// Which slot each controller of this device has. One table for every window of Sill's: each window has a connection of its own to
    /// the Mac, which knows a player by its device and its slot, so a window that numbered them for itself made one controller two
    /// players, or gave the touch controller's player to another one.
    struct Slots<Key: Hashable>: Equatable {
        private(set) var pads: [Key: UInt8] = [:]
        /// The touch controller's (`touchSlot`), from its first showing in any window until its switch goes off.
        private(set) var touch: UInt8?

        init() {}

        private var free: UInt8? { (0..<UInt8(Gamepad.maxPads)).first { slot in slot != touch && !pads.values.contains(slot) } }

        /// A connected controller's slot, the same for as long as it is connected; nil while there is none for it. `combined`, the touch
        /// controller makes room for the fourth.
        mutating func pad(_ key: Key, combined: Bool) -> UInt8? {
            if let has = pads[key] { return has }
            var slot = free
            if slot == nil, combined, let t = touch, t < Gamepad.maxPads { (slot, touch) = (t, UInt8(Gamepad.maxPads)) }
            pads[key] = slot
            return slot
        }

        mutating func gone(_ key: Key) { pads[key] = nil }

        /// The touch controller shows in some window.
        mutating func takeTouch(combined: Bool) {
            if touch == nil { touch = GamepadPolicy.touchSlot(beside: Set(pads.values), combined: combined) }
        }

        /// Combine Controllers went off: a fifth slot is no player's, so into a free one, or out of use.
        mutating func separate() { if let t = touch, t >= Gamepad.maxPads { touch = free } }

        mutating func touchOff() { touch = nil }
    }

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
                                             (.rightShoulder, "RB"), (.leftStick, "L3"), (.rightStick, "R3"), (.view, String(localized: "View")),
                                             (.menu, String(localized: "Menu")), (.home, String(localized: "Home (controller button)", defaultValue: "Home", comment: "A game controller’s Home button, as it is printed on it")), (.share, String(localized: "Share")), (.up, "↑"), (.down, "↓"),
                                             (.left, "←"), (.right, "→"), (.paddle1, "P1"), (.paddle2, "P2"), (.paddle3, "P3"),
                                             (.paddle4, "P4"), (.touchpad, String(localized: "Touchpad")), (.mute, String(localized: "Mute (controller button)", defaultValue: "Mute", comment: "A game controller’s microphone button, as its maker names it"))]
        let held = names.filter { s.held.contains($0.0) }.map(\.1)
        func axis(_ v: Int16) -> String { String(format: "%.2f", Double(v) / 32767).replacingOccurrences(of: "-", with: "−") }
        func trigger(_ v: UInt16) -> String { String(format: "%.2f", Double(v) / 65535) }
        var parts = [held.isEmpty ? String(localized: "Nothing pressed") : held.joined(separator: " "),
                     "L \(axis(s.lx)) \(axis(s.ly))", "R \(axis(s.rx)) \(axis(s.ry))",
                     String(localized: "LT \(trigger(s.lt)) RT \(trigger(s.rt))")]
        if let ms, ms.isFinite, ms >= 0 { parts.append(String(localized: "\(Int(ms.rounded())) ms from the controller")) }
        return parts.joined(separator: " · ")
    }

    // MARK: Words (Settings › This iPad / This iPhone)

    static let title = String(localized: "Game Controller")

    /// The footnote under the switch. Off: what it does. On: where to pair a controller while there is none (`found`), and why no
    /// game has them while none has (`waiting`); else what it does. What this device sees stands in Connected Controllers
    /// (`rows`), whatever the Mac says of it (Noah, 2026-12-22, his Xbox controller with a Mac that couldn't make one yet:
    /// "Didn't work … at all, it worked in other iOS applications").
    static func footnote(on: Bool, device: String, mac: String, waiting: String?, found: Bool) -> String {
        let what = String(localized: "Play games on \(mac) with a controller connected to this \(device) by Bluetooth or a cable.")
        guard on else { return what }
        let said = [found ? nil : String(localized: "No controller found. Pair one in Settings › Bluetooth, or plug one in."), waiting].compactMap { $0 }
        return said.isEmpty ? what : said.joined(separator: "\n")
    }

    /// Whether Sill reads a controller iOS handed over: one with the extended gamepad's elements (every console's), or with
    /// an A button and a stick or a D-pad at least, whatever iOS calls its profile.
    static func reads(extended: Bool, a: Bool, stick: Bool, dpad: Bool) -> Bool { extended || (a && (stick || dpad)) }

    /// Under the name of a controller Sill does not read (`reads`), so that it is never silently missing.
    static var unread: String { String(localized: "Sill can’t read this controller.") }

    /// What this device has: each controller's name by its slot, the touch controller's slot while it is plugged in on the
    /// Mac, and the names of the controllers Sill does not read (`reads`).
    struct Seen: Equatable {
        var names: [UInt8: String] = [:]
        var touch: UInt8?
        var unread: [String] = []
    }

    // MARK: Connected Controllers (Noah, 2026-12-24: "show connected controllers in the controllers settings page")

    static var listTitle: String { String(localized: "Connected Controllers") }

    /// One controller in the list: its name, which player it is on the Mac, and a line under it.
    struct Row: Equatable, Identifiable {
        let id: Int
        var name: String
        var status: String
        var detail: String?
    }

    /// The list: every controller iOS reports, by slot, whatever the switches say, and the touch controller while its switch is
    /// on; then those Sill does not read. Nothing when there is none. `pads`, `touch`, `combined`: the three switches;
    /// `players`: the Mac's word, by the slot it knows (`macSlot`); `readings`: what each reads now (`readout`); `joins`: the
    /// session's Mac would take a controller now, so a touch controller not on screen yet comes when Settings closes.
    static func rows(_ seen: Seen, pads: Bool, touch: Bool, combined: Bool, players: [Int: Int], readings: [UInt8: String], joins: Bool) -> [Row] {
        let mine = seen.names.keys.sorted().filter { touch || $0 != seen.touch }
        let playing = mine.filter { pads || $0 == seen.touch }
        var rows = mine.map { slot -> Row in
            let player = playing.contains(slot) ? players[Int(macSlot(slot, combined: combined))] : nil
            return Row(id: Int(slot), name: seen.names[slot] ?? String(localized: "Controller"), status: status(player: player, together: combined && playing.count > 1),
                       detail: playing.contains(slot) ? readings[slot] : nil)
        }
        if touch, seen.touch == nil {
            rows.append(Row(id: Gamepad.maxPads, name: touchName, status: status(player: nil, together: false),
                            detail: joins && touchSlot(beside: Set(seen.names.keys), combined: combined) != nil ? String(localized: "Joins when Settings closes.") : nil))
        }
        return rows + seen.unread.enumerated().map { Row(id: Gamepad.maxPads + 1 + $0.offset, name: $0.element, status: status(player: nil, together: false), detail: unread) }
    }

    /// A controller's player, "Player 1", or "Player 1, combined" where others are the same one; no player for a number that is
    /// none's.
    static func status(player: Int?, together: Bool) -> String {
        guard let n = playerIndex(player) else { return String(localized: "Not in use") }
        return together ? String(localized: "Player \(n + 1), combined") : String(localized: "Player \(n + 1)")
    }

    /// Why no game on the Mac has this device's controllers now, in words, or nil while they reach games. A Mac whose list
    /// says nothing of controllers is one to update only if it never said a word of them itself (`status`): a locked Mac's
    /// list leaves them out too, and its status says why. Under the switches in Settings, and on the touch controller
    /// itself (TouchPadRoom.note).
    static func waiting(device: String, mac: String, hostGamepads: Int?, status: PadStatus.State?) -> String? {
        if hostGamepads == nil, status == nil { return String(localized: "Update Sill on \(mac) to use it there.") }
        switch status {
        case .off?, nil where hostGamepads == 0:
            return String(localized: "Turn on Use iPhone and iPad controllers in Sill’s Settings on \(mac).")
        case .notReady?:
            return String(localized: "This version of Sill on \(mac) can’t make game controllers yet.")
        case .unpaired?:
            return String(localized: "Pair this \(device) with \(mac) to use it.")
        case .full?:
            return String(localized: "\(mac) has four controllers already.")
        case .locked?, .offConsole?:
            return String(localized: "It waits while \(mac) is locked.")
        default:
            return nil
        }
    }

    // MARK: Words (the touch controller)

    /// Touch Controller, this device's switch: off unless turned on.
    static let touchSwitchKey = "Sill.touchController"
    static let touchTitle = String(localized: "Touch Controller")
    /// The touch controller's name for the Mac and in Settings' lines.
    static let touchName = String(localized: "Touch Controller")

    /// The footnote under the touch controller's switch: while it is on and no game has it, why, first (`waiting`; Noah,
    /// 2026-12-22: "Can it even be used on a game?"); then where the picture still takes touches while it is on
    /// (TouchPadRoom.pictureTakesTouches: upright, since 2026-12-25), what became of the trackpad, and the way back (Noah,
    /// 2026-12-20: the regular touch back only "until they went to settings and toggled the regular touchscreen back").
    /// `trackpad`: its own trackpad is on (`touchTrackpadKey`), so there is one while the usual one is away.
    static func touchFootnote(on: Bool, trackpad: Bool, mac: String, waiting: String?) -> String {
        let what = [String(localized: "Sticks and buttons in place of the trackpad (over the picture held sideways), to play games on \(mac) without a controller."),
                    String(localized: "Held upright, the picture still takes touches; held sideways or in Full Screen it takes none."),
                    trackpad ? String(localized: "The trackpad is a small one in the middle.") : String(localized: "There is no trackpad."),
                    String(localized: "Turn it off here to go back.")].joined(separator: sentenceGap)
        guard on, let waiting else { return what }
        return waiting + sentenceGap + what
    }

    /// The trackpad in the middle of the touch controller (TouchPadTrackpad), this device's switch under Touch Controller's:
    /// on unless turned off (Noah, 2026-12-25: "The trackpad is on by default with a switch in settings to turn it off").
    static let touchTrackpadKey = "Sill.touchControllerTrackpad"
    static let touchTrackpadDefaultOn = true
    static var touchTrackpadTitle: String { String(localized: "Trackpad") }
    static var touchTrackpadFootnote: String { String(localized: "A trackpad in the middle of the controller that works like Sill’s own: drag to move the pointer, tap to click, two fingers to scroll. Over the picture it is hidden until you touch it.") }

    // MARK: Combine Controllers (Noah, 2026-12-24: "Make it a toggle in controller settings off by default")

    /// Combine Controllers, this device's switch: off unless turned on. Off, the touch controller and each controller connected
    /// to the device are players of their own on the Mac, which a game that takes only its first controller does not expect.
    static let combineSwitchKey = "Sill.combineControllers"
    static var combineTitle: String { String(localized: "Combine Controllers") }

    static func combineFootnote(device: String, mac: String) -> String {
        String(localized: "The Touch Controller and every controller connected to this \(device) are one player on \(mac); when this is off, each is its own player.")
    }

    /// The slot by which the Mac knows the controller in `slot`.
    static func macSlot(_ slot: UInt8, combined: Bool) -> UInt8 { combined ? Gamepad.combinedSlot : slot }

    /// Several controllers as one: every button held on any of them, each trigger as far as the one pulled furthest, and each
    /// stick, left and right for itself, from the controller that pushes it furthest from its centre (never a sum: two
    /// half-pushed sticks are no full push). Of two pushed alike, the first given.
    static func union(_ states: [PadState]) -> PadState {
        var all = PadState.neutral(slot: Gamepad.combinedSlot)
        func far(_ x: Int16, _ y: Int16) -> Int { Int(x) * Int(x) + Int(y) * Int(y) }
        for s in states {
            all.held.formUnion(s.held)
            all.lt = max(all.lt, s.lt)
            all.rt = max(all.rt, s.rt)
            if far(s.lx, s.ly) > far(all.lx, all.ly) { (all.lx, all.ly) = (s.lx, s.ly) }
            if far(s.rx, s.ry) > far(all.rx, all.ry) { (all.rx, all.ry) = (s.rx, s.ry) }
        }
        return all
    }

    /// The device's controllers on their way into the coalescer: each as it is, or with Combine Controllers on all as one, in
    /// `Gamepad.combinedSlot`. A controller that goes leaves the others' buttons as they are and lets go of its own.
    struct Combiner: Equatable {
        private(set) var on = false
        /// What each controller that is there reads, by slot.
        private(set) var parts: [UInt8: PadState] = [:]

        init() {}

        /// The states in the order of their slots, so that of two sticks pushed alike it is always the same one.
        private var all: PadState { GamepadPolicy.union(parts.sorted { $0.key < $1.key }.map(\.value)) }

        /// A controller is there; nothing is read of it yet.
        mutating func attach(_ slot: UInt8) { if parts[slot] == nil { parts[slot] = .neutral(slot: slot) } }

        /// A controller's reading.
        mutating func read(_ state: PadState, into c: inout Coalescer) {
            parts[state.slot] = state
            c.read(on ? all : state)
        }

        /// A controller is gone. The last one, or one that was a player of its own, is forgotten (Coalescer.detach).
        mutating func detach(_ slot: UInt8, from c: inout Coalescer) {
            parts[slot] = nil
            if !on { c.detach(slot) } else if parts.isEmpty { c.detach(Gamepad.combinedSlot) } else if c.newest[Gamepad.combinedSlot] != nil { c.read(all) }
        }

        /// The switch: what every controller holds goes on under the slots the Mac now has.
        mutating func turn(_ on: Bool, _ c: inout Coalescer) {
            guard on != self.on else { return }
            self.on = on
            for slot in c.newest.keys { c.detach(slot) }
            guard !parts.isEmpty else { return }
            if on { c.read(all) } else { for (_, state) in parts.sorted(by: { $0.key < $1.key }) { c.read(state) } }
        }

        /// Sending stopped: every controller neutral until it reports again, as in the coalescer (`Coalescer.leave`).
        mutating func leave() { for slot in parts.keys { parts[slot] = .neutral(slot: slot) } }
    }

    /// The list for the Mac (type 2) of the controllers there are: each its own, or combined, one in `Gamepad.combinedSlot` that
    /// names what it is made of, and the word that the device has no other.
    static func list(_ pads: [PadList.Pad], combined: Bool) -> PadList {
        let pads = pads.sorted { ($0.slot ?? 0) < ($1.slot ?? 0) }
        guard combined else { return PadList(pads: pads) }
        guard var one = pads.first else { return PadList(pads: [], combined: true) }
        one.slot = Int(Gamepad.combinedSlot)
        if pads.count > 1 {
            one.kind = Set(pads.map(\.family)).count == 1 ? one.kind : "other"
            one.name = "Combined Controllers"
            one.has = Set(pads.flatMap { $0.has ?? [] }).sorted()
            one.parts = pads.map { $0.name ?? "Controller" }
        }
        return PadList(pads: [one], combined: true)
    }
}

/// Between two sentences joined into one footnote: a space in English, none in Japanese or Chinese (the same key as
/// HostSettingsPanel's).
private var sentenceGap: String {
    String(localized: "SentenceGap", defaultValue: " ", comment: "Between two sentences joined into one footnote: a space in English; empty in Chinese.")
}
