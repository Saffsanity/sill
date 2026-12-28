import Foundation

// Native touch (docs/steps/2026-12-25-native-touch.md): kind 57. The rules of HostSettings.swift apply (JSON only; strings,
// never enums, on the wire; a field added later is optional; never rename or retype a field).
//
// Pure: Foundation only, so it is checked on its own with swiftc (Tests/checks/native-touch).

/// Device → host (kind 57): the fingers on the stream, as fingers rather than a mouse, for the touchscreen the Mac
/// makes for the display the device is shown (the host's NativeTouchHub). Two uses, either or both in one message:
/// - `on`: this device's Touch Mode is Native Touch now (true), or no longer (false). The Mac makes the touchscreen for a
///   device that said true and takes it away once none does.
/// - `touches`: every finger on the picture at this moment, so a message says all there is and a newer one replaces an
///   older. A finger that left since the message before is in one more, with `end`. An empty list: none is left.
///
/// A device says `on` only to a host whose window list says `nativeTouch` at all, and begins a stroke of `touches` only while
/// it says 2 (`WindowList.nativeTouch`), which it then ends as one; every other host gets a finger as before (kind 8). While a finger is down the device sends
/// its fingers again every `NativeTouch.repeats` seconds, still or not: a Mac that hears nothing for `NativeTouch.silence`
/// takes them all back. A host from before maps kind 57 to `.unknown` and skips it.
///
/// `{"on":true}`, `{"touches":[{"id":1,"x":0.51234,"y":0.4},{"end":"up","id":2,"x":0.6,"y":0.4}]}`, `{"touches":[]}`.
///
/// No pressure: macOS's own touches carry none (NSTouch, macOS 27 SDK), and Apple's driver reads a finger's pressure as a
/// button held. The Apple Pencil keeps its own message, with its pressure (kind 45).
public struct TouchFrame: Codable, Equatable, Sendable {
    public var on: Bool?
    public var touches: [Finger]?

    public init(on: Bool? = nil, touches: [Finger]? = nil) {
        self.on = on
        self.touches = touches
    }

    /// One finger: its number while it is down (1 to 10, the device's own), and where it is, as a fraction of the
    /// streamed frame (InputEvent's space).
    public struct Finger: Codable, Equatable, Sendable {
        public var id: Int
        public var x: Double
        public var y: Double
        /// Nil while it is down; else how it left, `up` or `cancel`, at its last place.
        public var end: String?

        public init(id: Int, x: Double, y: Double, end: String? = nil) {
            self.id = id
            self.x = Self.rounded(x)
            self.y = Self.rounded(y)
            self.end = end
        }

        /// It lifted: a tap may have been made.
        public static let up = "up"
        /// It was taken back (a system gesture, a call): no tap.
        public static let cancel = "cancel"

        static func rounded(_ v: Double) -> Double { (v * 100_000).rounded() / 100_000 }
    }

    /// The message as a host acts on it, or nil for one it skips: more than `NativeTouch.fingers` fingers, a number twice
    /// or outside 1 to 10, a place that is not a number, an `end` it does not know, or nothing said at all.
    public func checked() -> TouchFrame? {
        guard on != nil || touches != nil else { return nil }
        guard let touches else { return self }
        guard touches.count <= NativeTouch.fingers, Set(touches.map(\.id)).count == touches.count else { return nil }
        for t in touches {
            guard (1...NativeTouch.fingers).contains(t.id), t.x.isFinite, t.y.isFinite,
                  t.end == nil || t.end == Finger.up || t.end == Finger.cancel else { return nil }
        }
        return self
    }
}

public enum NativeTouch {
    /// The most fingers at once.
    public static let fingers = 10
    /// How often a device sends the fingers that are down again, still or not, in seconds; and how long a Mac waits for
    /// them before it takes them back: a connection that stops under a finger never leaves one held on the Mac.
    public static let repeats = 0.1
    public static let silence = 0.7

    /// `WindowList.nativeTouch`. 0: not now, for what streams (the Mac's log says why). 1: it can, for a device that asks
    /// (`TouchFrame.on`). 2: the touchscreen is there: fingers may come.
    public static let not = 0, can = 1, ready = 2
}
