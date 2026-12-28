import Foundation

// Game controllers (docs/game-controller-plan.md §8): kind 55, both ways. A controller connected to the
// iPhone or iPad (iOS's GameController framework) reaches the Mac as numbers, and the Mac builds every byte of
// the controller a game there reads (the host's PadReports). Neither side ever parses the other's HID bytes.
//
// The first payload byte is the message's type. A reader skips a type it does not know and drops a message past
// its type's cap whole, never truncated. Numbers are big endian, as every binary payload here.
//
// | Type | Direction      | Payload            | Cap         |
// |------|----------------|--------------------|-------------|
// | 1    | device → host  | binary `PadStates` | 88 bytes    |
// | 2    | device → host  | JSON `PadList`     | 4,096 bytes |
// | 3    | host → device  | rumble: reserved for generation 2, never sent by this build                    |
// | 4    | host → device  | JSON `PadStatus`   | 4,096 bytes |
//
// Who sends what (the compatibility floor: nothing new to a peer that did not say it takes it):
// - A device sends types 1 and 2 only to a host whose window list says `gamepads` 1 (`WindowList.gamepads`).
//   Every host before 2026-12-15 leaves it out, and maps kind 55 to `.unknown` anyway.
// - A host sends type 4 only to a device whose hello said `gamepads` 1 (`Hello.gamepads`). Every device before
//   leaves it out, and maps kind 55 to `.unknown` anyway.

/// The buttons of one controller as bits (`PadState.held`, `.tapped`), by position, not by label: the bottom face
/// button is `south` (Xbox A, PlayStation Cross). Bits 22–31 are reserved: sent as 0, ignored by a reader that does
/// not know them (`known`).
public struct PadButtons: OptionSet, Sendable, Hashable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }

    public static let south = PadButtons(rawValue: 1 << 0)
    public static let east = PadButtons(rawValue: 1 << 1)
    public static let west = PadButtons(rawValue: 1 << 2)
    public static let north = PadButtons(rawValue: 1 << 3)
    public static let leftShoulder = PadButtons(rawValue: 1 << 4)
    public static let rightShoulder = PadButtons(rawValue: 1 << 5)
    public static let leftStick = PadButtons(rawValue: 1 << 6)
    public static let rightStick = PadButtons(rawValue: 1 << 7)
    /// Menu (Xbox), Options (PlayStation).
    public static let menu = PadButtons(rawValue: 1 << 8)
    /// View (Xbox), Create or Share (PlayStation).
    public static let view = PadButtons(rawValue: 1 << 9)
    public static let home = PadButtons(rawValue: 1 << 10)
    /// Share on an Xbox Series controller.
    public static let share = PadButtons(rawValue: 1 << 11)
    public static let up = PadButtons(rawValue: 1 << 12)
    public static let down = PadButtons(rawValue: 1 << 13)
    public static let left = PadButtons(rawValue: 1 << 14)
    public static let right = PadButtons(rawValue: 1 << 15)
    public static let paddle1 = PadButtons(rawValue: 1 << 16)
    public static let paddle2 = PadButtons(rawValue: 1 << 17)
    public static let paddle3 = PadButtons(rawValue: 1 << 18)
    public static let paddle4 = PadButtons(rawValue: 1 << 19)
    public static let touchpad = PadButtons(rawValue: 1 << 20)
    public static let mute = PadButtons(rawValue: 1 << 21)

    /// Every bit generation 1 gives a meaning; the rest are masked off by a reader.
    public static let known = PadButtons(rawValue: (1 << 22) - 1)
}

/// One controller's state at one moment: what is held, what was pressed and let go since the previous type 1
/// (`tapped`, so a press shorter than the gap between two messages still reaches the Mac), the sticks (x right,
/// y up, −32767…32767) and the triggers (0…65535).
public struct PadState: Equatable, Sendable {
    /// The device's own number for the controller, 0–3 (`Gamepad.maxPads`).
    public var slot: UInt8
    public var held: PadButtons
    public var tapped: PadButtons
    public var lx: Int16, ly: Int16, rx: Int16, ry: Int16
    public var lt: UInt16, rt: UInt16

    public init(slot: UInt8, held: PadButtons = [], tapped: PadButtons = [], lx: Int16 = 0, ly: Int16 = 0,
                rx: Int16 = 0, ry: Int16 = 0, lt: UInt16 = 0, rt: UInt16 = 0) {
        self.slot = slot; self.held = held; self.tapped = tapped
        self.lx = lx; self.ly = ly; self.rx = rx; self.ry = ry; self.lt = lt; self.rt = rt
    }

    /// Every button up, the sticks centred, the triggers released: what goes once when the device stops sending
    /// (Sill leaves the front, Settings opens, the switch goes off), and what the Mac's watchdog puts a silent
    /// player in.
    public static func neutral(slot: UInt8) -> PadState { PadState(slot: slot) }

    /// Nothing held, no tap, sticks and triggers at rest.
    public var isNeutral: Bool { self == .neutral(slot: slot) }

    /// Whether anything is held enough to count (the device's heartbeat, the Mac's watchdog): a button, a trigger
    /// past 5 %, a stick past 10 % on either axis.
    public var holdsAnything: Bool {
        !held.intersection(.known).isEmpty || max(lt, rt) > Gamepad.triggerHeld
            || [lx, ly, rx, ry].contains { abs(Int($0)) > Int(Gamepad.stickHeld) }
    }

    /// A stick's axis from a reading in −1…1 (GameController's), held to the wire's range; a reading that is no
    /// number is centred.
    public static func axis(_ value: Double) -> Int16 {
        guard value.isFinite else { return 0 }
        return Int16((max(-1, min(1, value)) * 32767).rounded())
    }

    /// A trigger from a reading in 0…1.
    public static func trigger(_ value: Double) -> UInt16 {
        guard value.isFinite else { return 0 }
        return UInt16((max(0, min(1, value)) * 65535).rounded())
    }
}

/// Type 1: the newest state of up to four controllers, numbered so a reader can tell a late message.
public struct PadStates: Equatable, Sendable {
    /// Wraps at 65,535. Logged; never acted on.
    public var seq: UInt16
    public var pads: [PadState]

    public init(seq: UInt16, pads: [PadState]) { self.seq = seq; self.pads = pads }

    /// Bytes per controller: slot, held, tapped, four axes, two triggers.
    public static let padBytes = 1 + 4 + 4 + 4 * 2 + 2 * 2
    /// The header: type, seq, count.
    public static let headBytes = 1 + 2 + 1

    /// The payload of a kind 55; nil for one that would break the rules (no controller, more than four, a slot
    /// past 3 or twice), which a sender never sends.
    public func encoded() -> Data? {
        guard Self.valid(pads) else { return nil }
        var d = Data(capacity: Self.headBytes + pads.count * Self.padBytes)
        d.append(Gamepad.TypeByte.states.rawValue)
        d.appendBigEndian(seq)
        d.append(UInt8(pads.count))
        for p in pads {
            d.append(p.slot)
            d.appendBigEndian(p.held.intersection(.known).rawValue)
            d.appendBigEndian(p.tapped.intersection(.known).rawValue)
            d.appendBigEndian(p.lx); d.appendBigEndian(p.ly); d.appendBigEndian(p.rx); d.appendBigEndian(p.ry)
            d.appendBigEndian(p.lt); d.appendBigEndian(p.rt)
        }
        return d
    }

    /// A type 1 as the host reads it: refused whole (nil) unless its length is exactly what its count says, the
    /// count 1–4, and every slot 0–3 and once. Reserved bits are masked off; −32768 reads as −32767.
    public init?(payload d: Data) {
        guard d.count >= Self.headBytes, d.count <= Gamepad.maxStatesBytes,
              d[d.startIndex] == Gamepad.TypeByte.states.rawValue else { return nil }
        let count = Int(d[d.startIndex + 3])
        guard (1...Gamepad.maxPads).contains(count), d.count == Self.headBytes + count * Self.padBytes else { return nil }
        seq = d.readBigEndian(UInt16.self, at: 1)
        var pads: [PadState] = []
        var at = Self.headBytes
        for _ in 0..<count {
            func axis(_ o: Int) -> Int16 { max(-32767, d.readBigEndian(Int16.self, at: at + o)) }
            let p = PadState(slot: d[d.startIndex + at],
                             held: PadButtons(rawValue: d.readBigEndian(UInt32.self, at: at + 1)).intersection(.known),
                             tapped: PadButtons(rawValue: d.readBigEndian(UInt32.self, at: at + 5)).intersection(.known),
                             lx: axis(9), ly: axis(11), rx: axis(13), ry: axis(15),
                             lt: d.readBigEndian(UInt16.self, at: at + 17), rt: d.readBigEndian(UInt16.self, at: at + 19))
            pads.append(p)
            at += Self.padBytes
        }
        guard Self.valid(pads) else { return nil }
        self.pads = pads
    }

    static func valid(_ pads: [PadState]) -> Bool {
        (1...Gamepad.maxPads).contains(pads.count)
            && pads.allSatisfy { Int($0.slot) < Gamepad.maxPads }
            && Set(pads.map(\.slot)).count == pads.count
    }
}

/// Type 2: the controllers attached to the device now, at each attach and detach. A controller missing from a
/// later list is gone. Every field optional, so `{}` decodes.
public struct PadList: Codable, Equatable, Sendable {
    public struct Pad: Codable, Equatable, Sendable {
        public var slot: Int?
        /// `xbox`, `dualsense`, `dualshock`, `switch`, `touch` (the device's touch controller, 2026-12-20) or `other`: an
        /// unknown string reads as `other` (`family`), as a host before `touch` reads it.
        public var kind: String?
        /// The controller's product name, as iOS gives it. The Mac cleans it (`Gamepad.name`).
        public var name: String?
        /// What it has beyond the extended gamepad: `rumble`, `paddles`, `share`, `touchpad`, `attached` (a grip the device
        /// sits in: GCController.isAttachedToDevice). Logged only in
        /// generation 1.
        public var has: [String]?
        /// The names of the controllers this one stands for, two or more (Combine Controllers, 2026-12-25); left out for a
        /// controller that is itself. A host before it shows `name`.
        public var parts: [String]?

        public init(slot: Int? = nil, kind: String? = nil, name: String? = nil, has: [String]? = nil, parts: [String]? = nil) {
            self.slot = slot; self.kind = kind; self.name = name; self.has = has; self.parts = parts
        }

        /// What the Mac calls it: its clean name, or those of its parts ("Touch Controller + Xbox Wireless Controller").
        public var title: String {
            guard let parts, parts.count > 1 else { return Gamepad.name(name) }
            return parts.prefix(Gamepad.maxPads).map { Gamepad.name($0) }.joined(separator: " + ")
        }

        public static let kinds = ["xbox", "dualsense", "dualshock", "switch", "touch", "other"]
        public var family: String { Self.kinds.contains(kind ?? "") ? kind! : "other" }
    }

    public var pads: [Pad]?
    /// True from a device whose controllers are one player (Combine Controllers, 2026-12-25), in the slot
    /// `Gamepad.combinedSlot`: the host then has no other of the device's players play. Left out otherwise, and a host before it
    /// skips it: to that one the device simply has one controller.
    public var combined: Bool?

    public init(pads: [Pad]? = nil, combined: Bool? = nil) { self.pads = pads; self.combined = combined }

    /// The payload of a kind 55: type 2, then the JSON.
    public func encoded() -> Data {
        var d = Data([Gamepad.TypeByte.list.rawValue])
        d.append(Wire.encode(self))
        return d
    }

    /// A type 2 as the host reads it: nil past its cap or unreadable. Entries without a slot in 0–3, and a
    /// slot's second entry, are left out; more than four entries are cut to the first four.
    public init?(payload d: Data) {
        guard d.count >= 1, d.count <= Gamepad.maxJSONBytes, d[d.startIndex] == Gamepad.TypeByte.list.rawValue,
              let list = Wire.decode(PadList.self, from: d.dropFirst()) else { return nil }
        combined = list.combined
        var seen = Set<Int>()
        pads = (list.pads ?? []).filter { p in
            guard let s = p.slot, (0..<Gamepad.maxPads).contains(s), !seen.contains(s) else { return false }
            seen.insert(s)
            return true
        }
    }
}

/// Type 4: what the Mac makes of this device's controllers, sent to a device whose hello said `gamepads` at each
/// change: whether they reach games there (`state`), and which player each is.
public struct PadStatus: Codable, Equatable, Sendable {
    /// Why the Mac takes or refuses this device's controllers. An unknown string reads as `off` (`why`).
    public enum State: String, Codable, Sendable, CaseIterable {
        /// They reach games on the Mac.
        case on
        /// The Mac's Use iPhone and iPad controllers is off.
        case off
        /// This Sill for Mac cannot make game controllers (it lacks Apple's HID Virtual Device entitlement, or the
        /// first one failed).
        case notReady
        /// This device is not paired with the Mac: only paired devices' controllers are taken.
        case unpaired
        /// The Mac has four players already.
        case full
        /// The Mac's screen is locked.
        case locked
        /// Another user is on the Mac's screen.
        case offConsole
    }

    public struct Player: Codable, Equatable, Sendable {
        public var slot: Int?
        /// 1–4.
        public var player: Int?
        public init(slot: Int?, player: Int?) { self.slot = slot; self.player = player }
    }

    public var state: String?
    public var players: [Player]?

    public init(state: State, players: [Player]? = nil) { self.state = state.rawValue; self.players = players }

    public var why: State { state.flatMap(State.init(rawValue:)) ?? .off }

    public func encoded() -> Data {
        var d = Data([Gamepad.TypeByte.status.rawValue])
        d.append(Wire.encode(self))
        return d
    }

    public init?(payload d: Data) {
        guard d.count >= 1, d.count <= Gamepad.maxJSONBytes, d[d.startIndex] == Gamepad.TypeByte.status.rawValue,
              let s = Wire.decode(PadStatus.self, from: d.dropFirst()) else { return nil }
        self = s
    }
}

/// The constants and the dispatch of kind 55.
public enum Gamepad {
    /// What `Hello.gamepads` and `WindowList.gamepads` say for this build's types 1, 2 and 4.
    public static let generation = 1
    /// Controllers per device, and players per Mac.
    public static let maxPads = 4
    /// The slot of a device's one player while its controllers are combined (`PadList.combined`).
    public static let combinedSlot: UInt8 = 0
    /// Type 1's cap: the header and four controllers.
    public static let maxStatesBytes = PadStates.headBytes + maxPads * PadStates.padBytes
    /// Types 2 and 4.
    public static let maxJSONBytes = 4096
    /// A controller's name on the Mac: at most this many characters, one clean line.
    public static let nameLimit = 40

    /// A trigger past 5 % and a stick past 10 % count as held (`PadState.holdsAnything`).
    public static let triggerHeld: UInt16 = 3277
    public static let stickHeld: Int16 = 3277

    public enum TypeByte: UInt8, Sendable {
        case states = 1, list = 2, rumble = 3, status = 4
    }

    /// One kind 55 as a reader sees it.
    public enum Message: Equatable, Sendable {
        case states(PadStates)
        case list(PadList)
        case status(PadStatus)
        /// A type this build does not take (3, or one from a later generation), or one past its cap or broken:
        /// skipped without closing anything.
        case skipped
    }

    /// Reads a kind 55's payload. Never traps, whatever the bytes.
    public static func read(_ payload: Data) -> Message {
        guard let first = payload.first, let type = TypeByte(rawValue: first) else { return .skipped }
        switch type {
        case .states: return PadStates(payload: payload).map(Message.states) ?? .skipped
        case .list: return PadList(payload: payload).map(Message.list) ?? .skipped
        case .status: return PadStatus(payload: payload).map(Message.status) ?? .skipped
        case .rumble: return .skipped
        }
    }

    /// A controller's name as the Mac shows and logs it: one clean line of at most `nameLimit` characters, or
    /// "Controller" for none.
    public static func name(_ raw: String?) -> String {
        let clean = SafeText.label(raw ?? "", limit: nameLimit)
        return clean.isEmpty ? "Controller" : clean
    }
}
