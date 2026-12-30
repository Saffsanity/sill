import Foundation

/// Stats for Nerds (docs/stats-plan.md): kind 58, the Mac's own figures for a device that shows them.
///
/// Both ways, as the clipboard's kind 32 is: a device's kind 58 (`StatsAsk`) subscribes its connection, `{}` while its
/// Stats for Nerds switch is on and `{"stop":true}` when it goes off; the host's kind 58 (`MacStats`) is one small JSON
/// object a second, sent only to a connection whose hello said `stats` 1 or more (`Hello.stats`) and that subscribed
/// since without a stop. A device sends its ask only to a host whose window list says `stats` 1 or more
/// (`WindowList.stats`). An older host never says it, so a device asks nothing of it and shows what it knows itself; an
/// older device never says it in its hello, so a host never sends it the kind (and an older host maps 58 to `.unknown`
/// and skips it, should anything send it one).
///
/// Additive (docs/COMPATIBILITY.md): every field optional, none renamed or retyped, strings where a later value may
/// come (`encoder`), so an older reader never fails on a newer word. A field the Mac does not know is left out, never
/// sent as 0: a device leaves its row out.
///
/// Pure: Foundation only, so it is checked on its own with swiftc (Tests/checks/compatibility, Tests/checks/protocol).
public enum StatsWire {
    /// What a hello and a window list say: 1, this generation of kind 58.
    public static let generation = 1
    /// The most a host's kind 58 or a device's ask may weigh: a reader drops one larger whole.
    public static let maxPayload = 4096
    /// The most often a host sends one connection its figures.
    public static let interval: Double = 1

    /// A device whose hello said `stats` (nil from every device before it) takes kind 58.
    public static func deviceTakes(_ helloStats: Int?) -> Bool { (helloStats ?? 0) >= generation }
    /// A host whose window list said `stats` (nil from every host before it) answers a device's kind 58.
    public static func hostSends(_ listStats: Int?) -> Bool { (listStats ?? 0) >= generation }

    /// A device's ask, decoded: true to subscribe, false to stop; nil for a payload that is not one (too large, not
    /// JSON), which a host ignores.
    public static func subscribes(_ payload: Data) -> Bool? {
        guard payload.count <= maxPayload, let ask = Wire.decode(StatsAsk.self, from: payload) else { return nil }
        return ask.stop != true
    }

    /// The device's two asks, byte for byte.
    public static let subscription = Wire.encode(StatsAsk())
    public static let stopping = Wire.encode(StatsAsk(stop: true))

    /// The host's figures, decoded; nil for one past the cap or not JSON (a device drops it whole).
    public static func figures(_ payload: Data) -> MacStats? {
        guard payload.count <= maxPayload else { return nil }
        return Wire.decode(MacStats.self, from: payload)
    }
}

/// Kind 58 from a device: subscribe (`{}`), or stop (`{"stop":true}`).
public struct StatsAsk: Codable, Equatable, Sendable {
    public var stop: Bool?
    public init(stop: Bool? = nil) { self.stop = stop == true ? true : nil }
}

/// Kind 58 from a host: the last second of the Mac's side of the stream, about once a second.
public struct MacStats: Codable, Equatable, Sendable {
    /// macOS's version: "27.2.1".
    public var macOS: String?
    /// The Mac's model identifier ("Mac15,3"): no name, no owner.
    public var model: String?
    /// The encoder the stream runs on: "hardware" or "software" (`StatsWire`'s words; a later word is shown as it is).
    public var encoder: String?
    /// Frames the capture handed over in the last second (a still window sends none: 0 is true).
    public var captured: Int?
    /// Frames the encoder put out in the last second.
    public var encoded: Int?
    /// Frames the capture gave that the encoder had no room for in the last second (a newer one took their place).
    public var skipped: Int?
    /// The time a frame spent in the encoder over the last second: the average and the longest, in milliseconds to a
    /// tenth; both left out for a second without a frame.
    public var encodeMs: Double?
    public var encodeMaxMs: Double?
    /// The frames a second the devices ask for, the highest of them (120 from an iPhone Duo).
    public var asked: Int?
    /// What holds the stream's rate under `asked`: "limit" (this Mac's Frame Rate setting), "display" (the refresh rate of
    /// the display it shows), "software" (the software encoder's 60) or "link" (Automatic Frame Rate, for a device whose
    /// connection can't carry more: 2026-12-28); left out when nothing does. A device says nothing of a later word it does not know.
    public var heldBy: String?
    /// The refresh rate of the display the stream shows, in Hz; left out where the Mac knows none.
    public var displayHz: Int?
    /// The time from a frame's capture until it left the encoder, the wait for the encoder included: the average and the
    /// longest over the last second, in milliseconds to a tenth.
    public var ageMs: Double?
    public var ageMaxMs: Double?
    /// Of the frames that left the encoder in the last second, those sent to the device this goes to, and those kept back
    /// because its connection had not taken the ones before them (with `skipped`, which the encoder had no room for, every
    /// frame that was captured and did not come).
    public var sent: Int?
    public var dropped: Int?
    /// The Mac's end of the link to the device this goes to: "cable" (the USB cable to it), "ethernet", "wifi" or "direct"
    /// (device to Mac, no router); left out away from home and where the Mac cannot tell. A later word is shown as nothing.
    public var link: String?
    /// The speed that link runs at, in Mb/s, where macOS says it: a cable's (480 for USB 2), an Ethernet port's (1000).
    public var linkMbps: Int?
    /// What the Quality asks at this rate, in Mb/s, while a USB cable's speed holds the stream's target under it.
    public var askedMbps: Int?

    public init(macOS: String? = nil, model: String? = nil, encoder: String? = nil, captured: Int? = nil, encoded: Int? = nil,
                skipped: Int? = nil, encodeMs: Double? = nil, encodeMaxMs: Double? = nil, asked: Int? = nil,
                heldBy: String? = nil, displayHz: Int? = nil, ageMs: Double? = nil, ageMaxMs: Double? = nil,
                sent: Int? = nil, dropped: Int? = nil, link: String? = nil, linkMbps: Int? = nil, askedMbps: Int? = nil) {
        self.macOS = macOS; self.model = model; self.encoder = encoder
        self.captured = captured.map { max(0, $0) }
        self.encoded = encoded.map { max(0, $0) }
        self.skipped = skipped.map { max(0, $0) }
        self.encodeMs = encodeMs.flatMap(Self.tenth)
        self.encodeMaxMs = encodeMaxMs.flatMap(Self.tenth)
        self.asked = asked.map { max(0, $0) }
        self.heldBy = heldBy
        self.displayHz = displayHz.map { max(0, $0) }
        self.ageMs = ageMs.flatMap(Self.tenth)
        self.ageMaxMs = ageMaxMs.flatMap(Self.tenth)
        self.sent = sent.map { max(0, $0) }
        self.dropped = dropped.map { max(0, $0) }
        self.link = link
        self.linkMbps = linkMbps.map { max(0, $0) }
        self.askedMbps = askedMbps.map { max(0, $0) }
    }

    public static let hardware = "hardware"
    public static let software = "software"
    /// `link`'s words.
    public static let cable = "cable", ethernet = "ethernet", wifi = "wifi", direct = "direct"
    /// `heldBy`'s words, with `software`.
    public static let limit = "limit"
    public static let display = "display"
    public static let connection = "link"

    /// To a tenth of a millisecond, never negative; nil for a value that is not a number.
    static func tenth(_ ms: Double) -> Double? {
        guard ms.isFinite else { return nil }
        return (max(0, ms) * 10).rounded() / 10
    }
}
