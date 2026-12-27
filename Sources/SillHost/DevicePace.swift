import Foundation

/// Which frames of the one stream a device that asks for fewer is sent. Noah, 2026-12-27, of an iPhone at 120 and an iPad at 90: "Basically, you can
/// get 90 frames out of 120, but you can't get 120 out of 90. So render at 120 and only set 90 to 90 and send the full 120 to 120."
///
/// One encoder serves every device, and a frame can only be left out for one of them when no later frame is built on it, or that device's picture
/// breaks until the next keyframe. So while the devices' rates differ, the encoder is asked to build on every second frame alone (HEVCEncoder.layers):
/// the others may be left out (`leavable`, the encoder's own word for each frame), and nothing else ever is. An encoder that does not take that marks
/// none, and every device gets every frame, as before.
///
/// What a slower device gets, in motion (a `leavable` frame is every second one):
/// - 80 of 120 (his 90 is 80 since that morning): two frames of three. As only every second one can be left out, the gaps are 8.3, 8.3, 16.7 and
///   16.7 ms: uneven by nature. That is his decision for a slower device BESIDE a 120 one alone; by itself it has an 80 Hz display and every
///   frame (VirtualDesktopSize.rate).
/// - 60 of 120: every second frame, evenly.
/// - 60 of 80: three frames of four: gaps of 12.5, 12.5 and 25 ms, uneven.
/// - Less than half the stream's rate: half of it (30 or 40 beside 120 gets 60); 40 beside 80 is every second frame, evenly, for every other frame is one that later ones need.
/// A picture that changes less often than the device's rate loses nothing: a frame is left out by the time since the last ones, never by count.
///
/// The last frame of a movement is never lost: one left out is kept, and goes out after all when nothing newer came in `wait`.
///
/// Times are seconds, the display's own (`pts`). Pure (Foundation only), checked with its mutants by Tests/checks/device-pace. StreamServer runs it.
struct DevicePace: Equatable {
    /// What the device gets a second, and what the stream has.
    let rate: Int
    let stream: Int
    /// The frames it is owed: one goes out for each whole one, as good as whole at `whole` (display times are a little early or late).
    private(set) var owed = 0.0
    private var last: Double?

    static let whole = 0.9
    /// The most it is owed after a pause: a pause is no reason for a burst.
    static let most = 1.5

    /// Nil for a device that gets every frame: one that asks for the stream's rate or more.
    init?(asks: Int, stream: Int) {
        guard stream > 0, asks < stream else { return nil }
        rate = Self.sent(asks: asks, stream: stream, layers: true)
        self.stream = stream
    }

    /// What a device that asks for `asks` is sent of a stream of `stream`: its own rate, half the stream's at the least; all of it without `layers`.
    static func sent(asks: Int, stream: Int, layers: Bool) -> Int {
        guard layers, asks < stream else { return stream }
        return max(asks, (stream + 1) / 2)
    }

    /// Whether the encoder should make frames that can be left out: some device (`asks`, one a device) asks for less than the stream has.
    static func wantsLayers(asks: [Int], stream: Int) -> Bool { asks.contains { $0 < stream } }

    /// How long a frame left out is kept for want of a newer one: two of the stream's frames.
    var wait: Double { 2 / Double(stream) }

    /// A frame shown at `pts` came: whether it goes to the device. A keyframe, and any frame not `leavable`, always does.
    mutating func came(_ pts: Double, key: Bool, leavable: Bool) -> Bool {
        guard let last, !key, pts > last else {
            self.last = pts
            owed = 0
            return true
        }
        owed = min(Self.most, owed + (pts - last) * Double(rate))
        self.last = pts
        guard leavable, owed < Self.whole else {
            owed = max(-1, owed - 1)
            return true
        }
        return false
    }

    /// The frame left out last went out after all.
    mutating func keptGoes() { owed = max(-1, owed - 1) }
}
