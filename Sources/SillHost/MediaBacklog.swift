import Foundation

/// How much of a device's camera (kind 46) and microphone (kind 48) the network queue hands on before it is dealt with
/// (CameraReceiver, MicrophoneReceiver; the security review of 2026-12-21, finding 10): the network queue never waits for
/// either, so what is not taken is dropped, and every kind of message has its bound. Pure; Tests/checks/camera-host.
package enum MediaBacklog {
    /// Beyond a stream's own bound, room for its small messages (a format, an end), which what follows makes no sense
    /// without: more of them than any device has under way.
    package static let reserve = 64 << 10

    /// Whether a message of `size` bytes is taken while `pending` wait, `most` being the stream's bound. A frame or packets
    /// (`sample`) past it are dropped, as the next ones replace them; so is anything longer than a small message may be
    /// (`small`: the wire refuses longer ones when it reads them, whatever type they say they are). A small message may
    /// still come within `reserve`; nothing past that.
    package static func takes(size: Int, pending: Int, most: Int, sample: Bool, small: Int) -> Bool {
        if pending + size <= most { return true }
        return !sample && size <= small && pending + size <= most + reserve
    }
}

/// What a device said of its camera or microphone before the Mac had taken its session in. The network queue hands a new
/// connection the last window list at once, the coordinator takes the session in on the main thread a moment later (longer
/// while Sill starts), and a device answers the list by offering its camera, once: an offer thrown away then left Share
/// Camera on with nothing behind it until the person turned it off and on again (found 2026-12-22 by the gate `removed`).
/// So the small messages of a connection not yet known wait here for its session, in their order; a frame or packets do not.
/// Judged only then, as any other: by its pairing, and by the lock as it was when they came. Each message holds its
/// connection (the receivers' `Message`), so its identifier cannot pass to another while anything waits under it.
package struct EarlyMessages<Message> {
    package static var perConnection: Int { 4 }
    package static var connections: Int { 16 }
    /// Seconds a message waits; a connection that never becomes a session is let go then.
    package static var lifetime: Double { 10 }

    private var held: [ObjectIdentifier: [(at: Double, message: Message)]] = [:]

    package init() {}
    package var isEmpty: Bool { held.isEmpty }

    /// Whether `message` waits now. `sample`: a frame or packets.
    package mutating func hold(_ message: Message, from id: ObjectIdentifier, sample: Bool, size: Int, small: Int, at now: Double) -> Bool {
        guard !sample, size <= small else { return false }
        let mine = held[id] ?? []
        guard mine.count < Self.perConnection, held[id] != nil || held.count < Self.connections else { return false }
        held[id] = mine + [(now, message)]
        return true
    }

    /// The session is there (its messages, oldest first, to be dealt with now) or the connection is gone (nobody reads them).
    package mutating func take(_ id: ObjectIdentifier, at now: Double) -> [Message] {
        (held.removeValue(forKey: id) ?? []).filter { now - $0.at < Self.lifetime }.map(\.message)
    }

    /// Once a second.
    package mutating func expire(at now: Double) {
        guard !held.isEmpty else { return }
        held = held.compactMapValues { list in
            let left = list.filter { now - $0.at < Self.lifetime }
            return left.isEmpty ? nil : left
        }
    }
}
