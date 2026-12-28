import Foundation

// HDR: the choice, what the two sides say of it, the notice's three ways out, and every sentence a person reads. The setting
// is called Color (Noah, 2026-12-23) and its values SDR and HDR (Noah, 2026-12-24: "Yes, SDR and HDR only for now"), SDR by
// default; what is HDR on the Mac is HDR on the device, and nothing else (Noah, 2026-12-23: "like for like"). HDR is sent in PQ:
// that name is the wire's, the log's and the code's, never a person's. The wire and the saved key keep `hdr`, "off" and "pq".
// The Mac's rules are HDRPolicy's; which devices show it, HDRDevices'.
//
// The wire (docs/COMPATIBILITY.md), all optional and skipped by an older peer:
// - the hello's `hdr` (1) from a device whose screen shows HDR (HDRDevices): a Mac sends 10-bit pictures to no other;
// - kind 16's `settings.hdr`, the choice, only from a Mac that can: a device without it shows no row and never sends it;
// - kind 17's `hdr`, from a paired device alone, as the Virtual Desktop's own switch;
// - kind 16's `hdr`, what runs now and which choices the Mac has (`HDRState`).
// The colours need nothing of their own: the HEVC parameter sets carry them.

/// The choice (HostConfig.hdr): today's 8-bit picture (`off`, SDR to a person), or a 10-bit one in an HDR curve (HDR to a person).
/// `hlg` was a choice in test builds of 2026-12-23, never in a public one. No row offers it and no Mac keeps it (`asOffered`); its
/// word is never used for anything else, and a picture or a Mac's word that says it is still read as HDR.
public enum HDRChoice: String, CaseIterable, Sendable {
    case off, hlg, pq

    public var isOn: Bool { self != .off }

    /// The row's two values, SDR first. Not HLG: macOS's own HLG frames end at 377 nits, so an HDR video's highlights come out
    /// flat (HDRPolicy), and turning PQ into HLG would cost a pass over every frame and still end at 5 times white.
    public static let offered: [HDRChoice] = [.off, .pq]
    /// What a Mac keeps of one saved or sent: HLG is SDR, so that HDR is never on without somebody having chosen it here.
    public var asOffered: HDRChoice { Self.offered.contains(self) ? self : .off }
    /// The value of a device's row that stands for a Mac's word: HDR for every one that is HDR, a test build's "hlg" too, since
    /// that Mac's picture is.
    public var onRow: HDRChoice { isOn ? .pq : .off }
    /// What a device's row offers, by the Mac's word (`HDRState.choices`): both where it says none, as a test build's.
    public static func offered(by words: [String]?) -> [HDRChoice] {
        guard let words else { return offered }
        return offered.filter { $0 == .off || words.contains($0.rawValue) }
    }

    /// A word typed after `SillHost --hdr=`: as Settings names them, in small letters, or as the wire does ("off", "pq"); nil for
    /// any other, and for one not offered.
    public static func typed(_ word: String) -> HDRChoice? {
        (["sdr": .off, "hdr": .pq][word] ?? HDRChoice(rawValue: word)).flatMap { offered.contains($0) ? $0 : nil }
    }

    /// A stored or sent word, read: nothing, and one this build does not know, is off.
    public static func read(_ raw: String?) -> HDRChoice { raw.flatMap(HDRChoice.init(rawValue:)) ?? .off }
}

public enum HDRWire {
    /// What a device whose screen shows HDR says in its hello.
    public static let generation = 1
    /// Whether a device takes a 10-bit picture, by its hello's `hdr`.
    public static func deviceTakes(_ said: Int?) -> Bool { (said ?? 0) >= generation }
}

extension HDRState {
    public var runs: HDRChoice { HDRChoice.read(running) }
}

/// What a person can do when HDR can't hold the rate (Noah, 2026-12-22: "offer the levers you described"): each changes the
/// setting of the same name, for every device.
public enum HDRLever: CaseIterable, Sendable {
    /// Frame Rate to 80, in place of 60 where the Mac holds about that many and the device's screen has an 80 (2026-12-27).
    case eighty
    /// Frame Rate to 60.
    case sixty
    /// Resolution to Standard: a quarter of the pixels.
    case standard
    case off

    /// Those that would change something at `rate` frames a second and `captureScale` (2 Retina, 1 Standard). `about`: how many the Mac says it
    /// encodes (HDRState.keepsUpAt), and `rates`, the Frame Rates this device's row has (SettingsChoices.even). `paired`: the Mac
    /// takes HDR's own choice from this session (HostSettingsState.takesVirtualDesktop).
    public static func offered(rate: Int, about: Int, rates: [Int], captureScale: Double, paired: Bool) -> [HDRLever] {
        let holds80 = rate > 80 && about >= 80 && rates.contains(80)
        return allCases.filter {
            switch $0 {
            case .eighty: return holds80
            case .sixty: return rate > 60 && !holds80
            case .standard: return captureScale >= 1.5
            case .off: return paired
            }
        }
    }

    public var change: HostSettingsChange {
        switch self {
        case .eighty: return HostSettingsChange(maxFPS: 80)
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
    /// The row's title, on the device and on the Mac (Noah, 2026-12-23: "titled Color").
    public static let row = String(localized: "Color")

    public static func name(_ c: HDRChoice) -> String {
        c.isOn ? "HDR" : "SDR"
    }

    // MARK: A device's Settings, Picture and Display, under Virtual Desktop

    public static func footnote(mac: String) -> String {
        String(localized: "HDR shows brighter highlights in HDR videos, photos and games. It works on the Virtual Desktop and on any screen of \(mac) that’s HDR, with its windows. SDR is the standard picture.")
    }

    /// Another connected device's screen can't show HDR (`HDRState.without`).
    public static func without(_ device: String) -> String {
        String(localized: "\(device.isEmpty ? String(localized: "A connected device") : device) can’t show HDR, so every device gets SDR while it’s connected.")
    }

    /// Under Picture Smoothing while HDR shows and a level but Automatic is chosen.
    public static let smoothing = String(localized: "While HDR shows, the picture is drawn as on Automatic.")

    // MARK: The notice, and Settings' callout, when the encoder can't hold the rate

    public static func noticeTitle(rate: Int) -> String { String(localized: "HDR can’t keep up at \(rate) fps") }
    public static func noticeBody(mac: String, about: Int) -> String {
        String(localized: "\(mac) can encode about \(about) a second in HDR at this size.")
    }
    public static func lever(_ l: HDRLever, rate: Int) -> String {
        switch l {
        case .eighty: return String(localized: "HDR at 80 fps")
        case .sixty: return String(localized: "HDR at 60 fps")
        case .standard: return String(localized: "HDR at \(rate) fps, Standard Resolution")
        case .off: return String(localized: "SDR at \(rate) fps")
        }
    }
    /// The notice's close button, to VoiceOver.
    public static let close = String(localized: "Close")

    // MARK: Sill for Mac's Settings › Displays, Virtual Desktop

    public static let macFootnote = String(localized: "HDR shows brighter highlights in HDR videos, photos and games. It works on the Virtual Desktop and on any screen of this Mac that’s HDR, with its windows. It needs an iPhone or iPad with an HDR screen; while one without is connected, every device gets SDR, the standard picture.")
    /// After the Virtual Desktop's size and rate while HDR streams: "Showing 1402 × 850 at 120 Hz, HDR".
    public static let macStatus = ", HDR"

    /// `SillHost --hdr=` with a word it does not know.
    public static let typed = String(localized: "--hdr takes sdr or hdr.")

    // MARK: Stats for Nerds

    /// The codec as Stats for Nerds names it: "HEVC", or "HEVC 10-bit, HDR".
    public static func codec(_ c: HDRChoice) -> String { c.isOn ? "HEVC 10-bit, HDR" : "HEVC" }

    /// How bright the device's screen goes while HDR shows: "This iPhone’s screen up to 2.4× white now, 8× at most".
    public static func room(now: Double, most: Double, device: String) -> String { "This \(device)’s screen up to \(times(now))× white now, \(times(most))× at most" }
    /// One decimal, none for a whole number; a point, as Stats for Nerds' other numbers.
    private static func times(_ v: Double) -> String {
        guard v.isFinite else { return "?" }
        let tenths = Int((min(max(v, 0), 999) * 10).rounded())
        return tenths % 10 == 0 ? "\(tenths / 10)" : "\(tenths / 10).\(tenths % 10)"
    }
}

/// How the row draws HDR while chosen (Noah, 2026-12-23: "be colorful when selected"; ColorSegments, both apps): from mint to
/// violet, three colours, bright enough for dark words at every point. SDR has none: it is an ordinary selected segment.
public enum HDRPaint {
    /// 0xRRGGBB, from the leading top to the trailing bottom.
    public static func colors(_ c: HDRChoice) -> [UInt32] {
        c.isOn ? [0x63E6C4, 0x66BDFF, 0xB9A2FF] : []
    }
    /// The words over them, in light and dark alike.
    public static let ink: UInt32 = 0x16181C
}
