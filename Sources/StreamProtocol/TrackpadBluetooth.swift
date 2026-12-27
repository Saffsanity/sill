import CryptoKit
import Foundation

/// Experimental input over Bluetooth, authorized over a paired local Sill connection.
public enum TrackpadBluetooth {
    public static let generation = 1
    public static let characteristicID = UUID(uuid: (0x19, 0xBD, 0xB1, 0x76, 0x9E, 0x60, 0x48, 0x3D,
                                                      0x98, 0x3E, 0x80, 0xB4, 0xE2, 0x74, 0x8B, 0x60))
    public static let motionBytes = 53

    public struct Control: Codable {
        public enum Action: String, Codable { case request, offer, stop }
        public let action: Action
        public let id: UUID
        public let key: Data?
        public let message: String?

        public init(action: Action, id: UUID, key: Data? = nil, message: String? = nil) {
            self.action = action
            self.id = id
            self.key = key
            self.message = message
        }
    }

    public struct Frame {
        public let sequence: UInt64
        public let x: Double
        public let y: Double
        public let event: InputEvent?

        public init(sequence: UInt64, x: Double, y: Double, event: InputEvent?) {
            self.sequence = sequence
            self.x = x
            self.y = y
            self.event = event
        }

        fileprivate var valid: Bool {
            guard sequence != 0, x.isFinite, y.isFinite else { return false }
            guard let event else { return true }
            if case .nudge = event { return false }
            return TrackpadBluetooth.supports(event)
        }
    }

    public static func supports(_ event: InputEvent) -> Bool {
        switch event {
        case .pointer(let action, let x, let y): return action != .move && x.isFinite && y.isFinite
        case .nudge(let x, let y), .scrollGesture(_, let x, let y): return x.isFinite && y.isFinite
        case .scroll(let x, let y, let dx, let dy): return x.isFinite && y.isFinite && dx.isFinite && dy.isFinite
        default: return false
        }
    }

    /// Each frame carries cumulative movement so a later frame repairs a missed motion write. Edges and
    /// scroll phases are sent with response. A fresh key for each attempt binds packets to that attempt.
    public static func seal(_ frame: Frame, key: Data) -> Data? {
        guard key.count == 32, frame.valid else { return nil }
        var plain = Data()
        append(frame.sequence, to: &plain)
        append(frame.x.bitPattern, to: &plain)
        append(frame.y.bitPattern, to: &plain)
        switch frame.event {
        case nil:
            plain.append(0)
        case .pointer(let action, let x, let y):
            guard let index = buttons.firstIndex(of: action) else { return nil }
            plain.append(UInt8(index + 1))
            append(x.bitPattern, to: &plain)
            append(y.bitPattern, to: &plain)
        case .scrollGesture(let phase, let x, let y):
            guard let index = phases.firstIndex(of: phase) else { return nil }
            plain.append(UInt8(index + 5))
            append(x.bitPattern, to: &plain)
            append(y.bitPattern, to: &plain)
        case .scroll(let x, let y, let dx, let dy):
            plain.append(9)
            append(x.bitPattern, to: &plain)
            append(y.bitPattern, to: &plain)
            append(dx.bitPattern, to: &plain)
            append(dy.bitPattern, to: &plain)
        default:
            return nil
        }
        return (try? AES.GCM.seal(plain, using: SymmetricKey(data: key)))?.combined
    }

    public static func open(_ bytes: Data, key: Data) -> Frame? {
        guard key.count == 32, [motionBytes, motionBytes + 16, motionBytes + 32].contains(bytes.count),
              let box = try? AES.GCM.SealedBox(combined: bytes),
              let plain = try? AES.GCM.open(box, using: SymmetricKey(data: key)) else { return nil }
        return plain.withUnsafeBytes { bytes in
            func word(_ offset: Int) -> UInt64 {
                UInt64(littleEndian: bytes.loadUnaligned(fromByteOffset: offset, as: UInt64.self))
            }
            func number(_ offset: Int) -> Double { Double(bitPattern: word(offset)) }
            let event: InputEvent?
            switch (bytes[24], bytes.count) {
            case (0, 25): event = nil
            case (1...4, 41): event = .pointer(buttons[Int(bytes[24]) - 1], x: number(25), y: number(33))
            case (5...8, 41): event = .scrollGesture(phases[Int(bytes[24]) - 5], x: number(25), y: number(33))
            case (9, 57): event = .scroll(x: number(25), y: number(33), dx: number(41), dy: number(49))
            default: return nil
            }
            let frame = Frame(sequence: word(0), x: number(8), y: number(16), event: event)
            return frame.valid ? frame : nil
        }
    }

    private static let buttons: [PointerAction] = [.leftDown, .leftUp, .rightDown, .rightUp]
    private static let phases: [ScrollPhase] = [.began, .ended, .momentumBegan, .momentumEnded]

    private static func append(_ value: UInt64, to data: inout Data) {
        withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
    }

    public struct Receiver {
        private var sequence: UInt64 = 0
        private var x = 0.0, y = 0.0
        public init() {}

        public mutating func take(_ frame: Frame) -> [InputEvent]? {
            guard frame.valid, frame.sequence > sequence else { return nil }
            let dx = frame.x - x, dy = frame.y - y
            guard dx.isFinite, dy.isFinite else { return nil }
            sequence = frame.sequence
            x = frame.x
            y = frame.y
            var events: [InputEvent] = []
            if dx != 0 || dy != 0 { events.append(.nudge(dx: dx, dy: dy)) }
            if let event = frame.event { events.append(event) }
            return events
        }
    }

    public struct Queue {
        private var pending: [InputEvent] = []
        private var sequence: UInt64 = 0
        private var x = 0.0, y = 0.0
        public init() {}

        public var hasPending: Bool { !pending.isEmpty }
        public var nextIsReliable: Bool {
            if case .nudge? = pending.first { return false }
            return true
        }

        public mutating func push(_ event: InputEvent) -> Bool {
            guard TrackpadBluetooth.supports(event) else { return false }
            let merged: InputEvent
            switch (pending.last, event) {
            case (.nudge(let a, let b)?, .nudge(let dx, let dy)):
                merged = .nudge(dx: a + dx, dy: b + dy)
            case (.scroll(_, _, let a, let b)?, .scroll(let x, let y, let dx, let dy)):
                merged = .scroll(x: x, y: y, dx: a + dx, dy: b + dy)
            default:
                // Stop the trial if the radio is stalled and edges accumulate. Dropping an edge could start
                // a second click or leave a button held.
                guard pending.count < 64 else { return false }
                pending.append(event)
                return true
            }
            guard TrackpadBluetooth.supports(merged) else { return false }
            pending[pending.count - 1] = merged
            return true
        }

        public mutating func pop() -> Frame? {
            guard !pending.isEmpty else { return nil }
            let event = pending.removeFirst()
            if case .nudge(let dx, let dy) = event {
                x += dx
                y += dy
                return heartbeat()
            }
            sequence += 1
            return Frame(sequence: sequence, x: x, y: y, event: event)
        }

        public mutating func heartbeat() -> Frame {
            sequence += 1
            return Frame(sequence: sequence, x: x, y: y, event: nil)
        }
    }
}
