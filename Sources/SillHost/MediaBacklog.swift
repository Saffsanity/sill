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
