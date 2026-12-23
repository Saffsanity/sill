import Foundation

// HDR on the Virtual Desktop, a trial (branch hdr-trial; Noah, 2026-12-22: "Can we have a switch to toggle between the
// three? I want to think more about HLG vs PQ"): the three-way choice, what the two sides say of it, the notice's three
// ways out, and every sentence a person reads. The Mac's rules are HDRPolicy's, the device's HDRScreen's.
//
// The wire (docs/COMPATIBILITY.md), all optional and skipped by an older peer:
// - the hello's `hdr` (1) from a device whose screen shows HDR: a Mac sends 10-bit pictures to no other;
// - kind 16's `settings.hdr`, the choice, only from a Mac that can: a device without it shows no row and never sends it;
// - kind 17's `hdr`, from a paired device alone, as the Virtual Desktop's own switch;
// - kind 16's `hdr`, what runs now (`HDRState`).
// The colours need nothing of their own: the HEVC parameter sets carry them.

/// The choice (HostConfig.hdr): today's 8-bit picture, or a 10-bit one in either of the two HDR curves.
public enum HDRChoice: String, CaseIterable, Sendable {
    case off, hlg, pq

    public var isOn: Bool { self != .off }

    /// A stored or sent word, read: nothing, and one this build does not know, is off.
    public static func read(_ raw: String?) -> HDRChoice { raw.flatMap(HDRChoice.init(rawValue:)) ?? .off }
}

public enum HDRWire {
    /// What a device whose screen shows HDR says in its hello.
    public static let generation = 1
    /// Whether a device takes a 10-bit picture, by its hello's `hdr`.
    public static func deviceTakes(_ said: Int?) -> Bool { (said ?? 0) >= generation }

    /// How many times brighter than white a screen must go to count as one that shows HDR (UIScreen.potentialEDRHeadroom). By
    /// Apple's figures (WWDC 2021 and 2022) an iPhone's XDR screen goes to 8 and an iPad Pro's to 16; most other iPads reach
    /// about 2, where little shows and one of them would keep HDR from every other device.
    public static let leastHeadroom = 3.0
    public static func screenShows(potentialHeadroom: Double) -> Bool { potentialHeadroom >= leastHeadroom }
}

/// Kind 16's `hdr`, the same for every connection: from a Mac that can stream HDR, nil from any other. Plain strings, never
/// enums, as everything in kind 16.
public struct HDRState: Codable, Hashable, Sendable {
    /// What streams now: "hlg" or "pq"; nil while it is today's picture.
    public var running: String?
    /// HDR is chosen, and this connected device's screen can't show it, so every device gets today's picture: its name;
    /// "" for one that has none yet. Nil when none stands in the way.
    public var without: String?
    /// The encoder can't hold the stream's rate in HDR: about how many frames a second it does. Nil while it holds it.
    public var keepsUpAt: Int?

    public init(running: String? = nil, without: String? = nil, keepsUpAt: Int? = nil) {
        self.running = running; self.without = without; self.keepsUpAt = keepsUpAt
    }

    public var runs: HDRChoice { HDRChoice.read(running) }
}

/// What a person can do when HDR can't hold the rate (Noah, 2026-12-22: "offer the levers you described"): each changes the
/// setting of the same name, for every device.
public enum HDRLever: CaseIterable, Sendable {
    /// Frame Rate to 60.
    case sixty
    /// Resolution to Standard: a quarter of the pixels.
    case standard
    case off

    /// Those that would change something at `rate` frames a second and `captureScale` (2 Retina, 1 Standard).
    public static func offered(rate: Int, captureScale: Double) -> [HDRLever] {
        allCases.filter {
            switch $0 {
            case .sixty: return rate > 60
            case .standard: return captureScale >= 1.5
            case .off: return true
            }
        }
    }

    public var change: HostSettingsChange {
        switch self {
        case .sixty: return HostSettingsChange(maxFPS: 60)
        case .standard: return HostSettingsChange(captureScale: 1)
        case .off:
            var c = HostSettingsChange()
            c.hdr = HDRChoice.off.rawValue
            return c
        }
    }
}

/// When a device shows the notice (HDRLever's buttons): once a connection, and not again after it was closed; the same
/// buttons stay in Settings while the Mac says it.
public struct HDRNotice: Equatable, Sendable {
    private var closed = false
    public private(set) var state: HDRState?

    public init() {}
    /// Kind 16 came (`state`: its `hdr`); a new session starts afresh with `HDRNotice()`.
    public mutating func heard(_ state: HDRState?) {
        // It showed and is over (a lever taken, or the encoder caught up): not again this connection.
        if self.state?.keepsUpAt != nil, state?.keepsUpAt == nil { closed = true }
        self.state = state
    }
    public mutating func close() { closed = true }
    /// The frames a second to name while it shows; nil while it does not.
    public var shows: Int? { closed ? nil : state?.keepsUpAt }
}

/// Every sentence of HDR's that a person reads, on both sides, so a change of words is one edit here.
public enum HDRWords {
    /// The row's title, on the device and on the Mac.
    public static let row = "HDR"

    public static func name(_ c: HDRChoice) -> String {
        switch c {
        case .off: return "Off"
        case .hlg: return "HLG"
        case .pq: return "PQ"
        }
    }

    // MARK: A device's Settings, Picture and Display, under Virtual Desktop

    public static func footnote(virtualDesktopOn: Bool, mac: String) -> String {
        virtualDesktopOn
            ? "Brighter highlights in HDR videos, photos and games on the Virtual Desktop. Windows and \(mac)’s own screens keep the standard picture. HLG and PQ are two ways to send it: try both."
            : "Turn on Virtual Desktop to use it."
    }

    /// Another connected device's screen can't show HDR (`HDRState.without`).
    public static func without(_ device: String) -> String {
        "\(device.isEmpty ? "A connected device" : device) can’t show HDR, so every device gets the standard picture while it’s connected."
    }

    /// Under Picture Smoothing while HDR shows and a level but Automatic is chosen.
    public static let smoothing = "While HDR shows, the picture is drawn as on Automatic."

    // MARK: The notice, and Settings' callout, when the encoder can't hold the rate

    public static func noticeTitle(rate: Int) -> String { "HDR can’t keep up at \(rate) fps" }
    public static func noticeBody(mac: String, about: Int) -> String {
        "\(mac) can encode about \(about) a second in HDR at this size."
    }
    public static func lever(_ l: HDRLever, rate: Int) -> String {
        switch l {
        case .sixty: return "HDR at 60 fps"
        case .standard: return "HDR at \(rate) fps, Standard Resolution"
        case .off: return "Turn Off HDR"
        }
    }
    /// The notice's close button, to VoiceOver.
    public static let close = "Close"

    // MARK: Sill for Mac's Settings › Displays, Virtual Desktop

    public static let macFootnote = "HDR shows brighter highlights in HDR videos, photos and games. It needs an iPhone or iPad with an HDR screen; while one without is connected, every device gets the standard picture. HLG and PQ are two ways to send it."
    /// After the Virtual Desktop's size and rate while HDR streams: "Showing 1402 × 850 at 120 Hz, HDR".
    public static let macStatus = ", HDR"

    // MARK: Stats for Nerds

    /// The codec as Stats for Nerds names it: "HEVC", or "HEVC 10-bit, HDR (PQ)".
    public static func codec(_ c: HDRChoice) -> String { c.isOn ? "HEVC 10-bit, \(row) (\(name(c)))" : "HEVC" }
}
