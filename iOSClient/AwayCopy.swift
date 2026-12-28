import Foundation
// In the app StreamProtocol is its own module; the away-copy check compiles this file together with
// Sources/StreamProtocol/HostSettings.swift as one module, where there is nothing to import.
#if canImport(StreamProtocol)
import StreamProtocol
#endif

/// Away from home and the link, on the device (docs/remote-bundle-plan.md §5.8, §6.7 and §8): every
/// string the Settings panel and the stream screen show for them, which callout shows, and when the
/// stream screen's line comes and goes (`LinkLine`). Values only ever from the Mac's own state on this
/// connection (`away` and `link` in its kind 16), never a pending pick. Pure (Foundation and
/// StreamProtocol's HostSettings.swift), checked with swiftc (Tests/checks/away-copy).
enum AwayCopy {
    /// "Low · Standard", from the Mac's word.
    static func title(_ bitrate: Int, _ captureScale: Double) -> String {
        QualityPreset.shortTitle(bitrate: bitrate, captureScale: captureScale)
    }

    /// The same for VoiceOver: "Low, Standard", "12 megabits per second, Retina".
    static func spoken(_ bitrate: Int, _ captureScale: Double) -> String {
        let name = QualityPreset(rawValue: bitrate)?.name ?? String(localized: "\(QualityPreset.mbps(bitrate)) megabits per second")
        return String(localized: "\(name), \(captureScale >= 1.5 ? "Retina" : String(localized: "Standard"))")
    }

    /// A title kept whole on its line ("Low · Standard", "12 Mbps · Retina"): no-break spaces.
    static func whole(_ text: String) -> String {
        text.replacingOccurrences(of: " ", with: "\u{00A0}")
    }

    // MARK: The panel's header

    /// The header's line under the route line, while the Mac counts this connection as away:
    /// "Away: Low · Standard" while the away quality runs, "Home quality: Pro · Retina (a device at
    /// home is connected)" while it does not; and what VoiceOver adds to the header for it. Nil at
    /// home, and from a Mac that sends no `away` (an older one, SillHost without --remote or --pairing).
    static func headerLine(_ away: AwayQuality?) -> (text: String, spoken: String)? {
        guard let a = away, a.thisConnectionAway else { return nil }
        if a.awayRunning {
            return (String(localized: "Away: \(whole(title(a.awayBitrate, a.awayCaptureScale)))"),
                    String(localized: ", away quality, \(spoken(a.awayBitrate, a.awayCaptureScale))"))
        }
        return (String(localized: "Home quality: \(whole(title(a.homeBitrate, a.homeCaptureScale))) (a device at home is connected)"),
                String(localized: ", home quality, \(spoken(a.homeBitrate, a.homeCaptureScale)), because a device at home is connected"))
    }

    // MARK: The panel's footnote

    /// Under the stream rows' footer, one of three: away and running; away while a device at home is
    /// connected; at home, from a Mac that sent `away` and whose kind 18 says Remote Access is on. The
    /// qualities kept whole, as in the header, so a wrap never starts a line with "· Standard".
    static func footnote(_ away: AwayQuality?, mac: String, remoteAccessOn: Bool) -> String? {
        guard let a = away else { return nil }
        let home = whole(title(a.homeBitrate, a.homeCaptureScale))
        if a.thisConnectionAway, a.awayRunning {
            return String(localized: "Away from home, \(mac) streams at what you choose here and keeps it for next time. At home it goes back to \(home).")
        }
        if a.thisConnectionAway {
            return String(localized: "A device at home is connected, so \(mac) streams at its home quality, \(home). What you choose here applies once every device is away.")
        }
        guard remoteAccessOn else { return nil }
        return String(localized: "Away from home, \(mac) streams at \(whole(title(a.awayBitrate, a.awayCaptureScale))).")
    }

    // MARK: The link

    /// A suggestion as the device names it: "Low · Standard" when it changes the resolution, else the
    /// preset's name alone ("Balanced"); and spoken ("Low, Standard", "Balanced").
    static func suggestion(_ link: LinkReport) -> (title: String, spoken: String, change: HostSettingsChange)? {
        guard let bitrate = link.suggestedBitrate else { return nil }
        let change = HostSettingsChange(bitrate: bitrate, captureScale: link.suggestedCaptureScale)
        if let scale = link.suggestedCaptureScale {
            return (title(bitrate, scale), spoken(bitrate, scale), change)
        }
        let name = QualityPreset.name(forBitrate: bitrate)
        return (name, QualityPreset(rawValue: bitrate)?.name ?? String(localized: "\(QualityPreset.mbps(bitrate)) megabits per second"), change)
    }

    /// The callout while the link is behind, and its button. First match wins: away while a device at
    /// home is connected (the Mac keeps the home quality: nothing here would change it); the stream runs
    /// faster than 60 fps because of this device's High Frame Rate Away (`rateFromSwitch`, the rate:
    /// StreamFrameRate), which 60 fps would halve before any quality is given up; a suggestion;
    /// nothing lower. Nil while the link keeps up, and for "stalled", which is the Mac's alone: a
    /// report of it queues behind the backlog it describes, so it can only arrive once the path is
    /// back, when it is no longer true.
    struct Callout: Equatable {
        let text: String
        /// "Use Low · Standard", spoken "Use Low, Standard", and the change it sends; "Use 60 fps", which sends
        /// the Mac no change: it turns this device's High Frame Rate Away off (`change` nil); nil for none.
        let button: Button?
        struct Button: Equatable {
            let title: String
            let spoken: String
            let change: HostSettingsChange?
        }
    }

    /// The report the callout and the stream's line go by: the Mac's while it says behind; else, while one picture takes
    /// long to arrive here (`LatePicture`), this device's own, with Low · Standard to go to (at Low from Retina, Standard).
    /// The Mac's word of a weak link waits behind that very picture, so it can't be what says why nothing shows yet.
    static func report(_ host: HostSettingsState?, pictureLate: Bool) -> LinkReport? {
        guard let host, pictureLate, host.link?.isBehind != true else { return host?.link }
        var bitrate = host.settings.bitrate, scale = host.settings.captureScale
        if let a = host.away {
            bitrate = a.awayRunning ? a.awayBitrate : a.homeBitrate
            scale = a.awayRunning ? a.awayCaptureScale : a.homeCaptureScale
        }
        let low = QualityPreset.low.rawValue, retina = scale >= 1.5
        return LinkReport(state: LinkReport.behind, withheldPerSecond: 0, bitrate: bitrate,
                          suggestedBitrate: bitrate > low ? low : retina ? bitrate : nil, suggestedCaptureScale: retina ? 1 : nil)
    }

    static func callout(link: LinkReport?, away: AwayQuality?, mac: String, rateFromSwitch: Int? = nil) -> Callout? {
        guard let link, link.isBehind else { return nil }
        let quality = QualityPreset.name(forBitrate: link.bitrate)
        if let a = away, a.thisConnectionAway, !a.awayRunning {
            return Callout(text: String(localized: "The link can’t carry \(quality), which \(mac) keeps while a device at home is connected."), button: nil)
        }
        if let fps = rateFromSwitch {
            return Callout(text: String(localized: "The link can’t carry \(whole(String(localized: "\(fps) fps"))). \(whole(String(localized: "60 fps"))) is recommended."),
                           button: Callout.Button(title: String(localized: "Use \(whole(String(localized: "60 fps")))"), spoken: String(localized: "Use 60 frames per second"), change: nil))
        }
        if let s = suggestion(link) {
            return Callout(text: String(localized: "The link can’t carry \(quality). \(whole(s.title)) is recommended."),
                           button: Callout.Button(title: String(localized: "Use \(whole(s.title))"), spoken: String(localized: "Use \(s.spoken)"), change: s.change))
        }
        return Callout(text: String(localized: "The link to \(mac) is too slow for a steady picture, even at Low."), button: nil)
    }

    /// The old slow-link callout (the round trip over 250 ms away from home) shows only for a Mac that
    /// sent no `away`, an older one: a Mac that judges the link itself says when it cannot keep up,
    /// and a high round trip with nothing withheld is no reason to lower the quality.
    static func showsRttCallout(away: AwayQuality?, remote: Bool, slowLink: Bool) -> Bool {
        away == nil && remote && slowLink
    }

    /// The stream screen's line while the link is behind: "The link can’t keep up with Pro. Lower it in
    /// Settings." when the panel offers something to pick ("… with 120 fps. …" when that is 60 fps), else
    /// "The link to Mac mini can’t keep up."
    static func streamLine(link: LinkReport?, away: AwayQuality?, mac: String, rateFromSwitch: Int? = nil) -> String? {
        guard let c = callout(link: link, away: away, mac: mac, rateFromSwitch: rateFromSwitch), let link else { return nil }
        if let button = c.button {
            let what = button.change == nil ? rateFromSwitch.map { String(localized: "\($0) fps") } : nil
            return String(localized: "The link can’t keep up with \(what ?? QualityPreset.name(forBitrate: link.bitrate)). Lower it in Settings.")
        }
        return String(localized: "The link to \(mac) can’t keep up.")
    }
}

/// One frame that takes long to arrive (docs/steps/2026-12-28-weak-home.md): on a weak link a first picture can take 5 to 25 s,
/// and until it is there the screen is empty with no reason given. `late` from `after` seconds into one frame until `kept`
/// seconds after it is whole, by when the Mac's own report, sent behind it, has come. StreamClient tells it when a frame's
/// bytes begin (MessageReader.onBegin) and when it is whole, and looks once a second. A frame on a link that keeps up is
/// there in hundredths of a second.
struct LatePicture: Equatable {
    static let after = 3.0
    static let kept = 10.0
    private var beganAt: Double?
    private var lateUntil: Double?

    /// A message's payload begins: a frame's, or another's (which means no frame is on its way).
    mutating func began(frame: Bool, now: Double) { beganAt = frame ? now : nil }

    /// The message is whole.
    mutating func came(now: Double) {
        if let b = beganAt, now - b >= Self.after { lateUntil = now + Self.kept }
        beganAt = nil
    }

    func late(now: Double) -> Bool {
        if let b = beganAt, now - b >= Self.after { return true }
        return lateUntil.map { now < $0 } ?? false
    }
}

/// The stream screen's line over time (docs/remote-bundle-plan.md §6.7): it shows as soon as a
/// report of behind arrives, while the Settings panel, the drawer and the pairing overlay are closed
/// (`allowed`); it goes 2 s after the report clears, so a quick flip back does not flicker; and
/// VoiceOver hears it once a spell, as it first shows (a spell ends when the line goes). The linger
/// is for a line on screen only: a report that clears while something is open over the stream, or a
/// lingering line that something covers, ends its spell at once, so closing the panel right after
/// its callout's button never brings up, or speaks, a report that has gone (the review of
/// 2026-09-27).
struct LinkLine: Equatable {
    static let linger = 2.0
    /// The line's text through its spell, the linger included; nil once it has gone.
    private(set) var text: String?
    /// On screen: a text, and nothing open over the stream.
    private(set) var visible = false
    /// When the report cleared, while the line lingers.
    private var clearedAt: Double?
    private var announced = false

    /// A report's line now (nil: none, or not behind), whether nothing is open over the stream, and the
    /// time. Returns the text to announce, once a spell.
    mutating func update(report: String?, allowed: Bool, now: Double) -> String? {
        if let report {
            text = report
            clearedAt = nil
        } else if text != nil {
            let since = clearedAt ?? now
            clearedAt = since
            // Gone at the linger's end, or at once while nothing shows it: the linger keeps a line on
            // screen from flickering, and a line off screen has nothing to keep.
            if now >= since + Self.linger || !allowed {
                text = nil
                clearedAt = nil
                announced = false
            }
        }
        visible = text != nil && allowed
        guard visible, !announced, let t = text else { return nil }
        announced = true
        return t
    }

    /// When to look again: the linger's end, while the line lingers.
    var recheckAt: Double? { clearedAt.map { $0 + Self.linger } }
}
