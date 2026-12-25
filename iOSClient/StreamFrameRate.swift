import Foundation
// In the app StreamProtocol is its own module; the away-rate check compiles this file with StreamProtocol's sources as
// one module, where there is nothing to import.
#if canImport(StreamProtocol)
import StreamProtocol
#endif

/// The frame rate this device asks its Mac for, in its viewport, and High Frame Rate Away (#561, by mrkinglollipop;
/// Noah, 2026-12-22: "make it a toggle that can be activated, but add a warning about reliability and data usage"): the
/// switch, when it counts, and its words. The Mac streams at the fastest rate its devices ask for and never above its own
/// Frame Rate (`StreamRate.stream`), so what is asked for here is a ceiling, not a promise.
///
/// Pure: Foundation and StreamProtocol's numbers, checked in Tests/checks/away-rate.
enum StreamFrameRate {
    /// This device's own, never sent: the Mac only ever sees the rate asked for. Off unless turned on, so a session away
    /// from home asks for 60 fps as it always did.
    static let highFrameRateAwayKey = "Sill.highFrameRateAway"
    static let highFrameRateAwayDefault = false

    /// The rate this device asks for: its screen's, up to 120; 60 while Low Power Mode is on, which holds the screen to 60
    /// anyway; and 60 on a route that counts as away (`RemoteRoute.capsFrameRateByDefault`: through a VPN or over the
    /// internet) unless High Frame Rate Away is on. `route` is nil at home, and by address runs as at home.
    static func wanted(screenMaximum: Int, lowPowerMode: Bool, route: RemoteRoute? = nil,
                       highFrameRateAway: Bool = highFrameRateAwayDefault) -> Int {
        let cappedAway = route?.capsFrameRateByDefault == true && !highFrameRateAway
        return min(screenMaximum, lowPowerMode || cappedAway ? 60 : 120)
    }

    /// The fastest this device's screen itself refreshes, for the Mac's Virtual Desktop (`ViewportScreen.hz`; Noah,
    /// 2026-12-23: 60 Hz for a device whose screen shows no more), from `reading`, UIScreen's maximumFramesPerSecond now:
    /// "the maximumFramesPerSecond this screen is capable of" in UIKit's own words, which say nothing of Low Power Mode. So
    /// a reading of 60 or less in Low Power Mode is not believed: `kept`, the reading of this screen taken with Low Power
    /// Mode off, is said instead, and nothing at all with none kept (the Mac takes that as 120, a display too fast rather
    /// than one made slow and made again). `keep`: what to keep now, nil to leave what is kept. Neither a connection away from
    /// home nor a Frame Rate limit is asked: they hold what is sent (`wanted`), never the screen.
    static func screen(reading: Int, lowPowerMode: Bool, kept: Int?) -> (say: Int?, keep: Int?) {
        if !lowPowerMode || reading > 60 { return (reading, reading) }
        return (kept, nil)
    }

    /// Where that reading is kept, on this device alone: by the screen's own pixels, held upright, so an iPad's external
    /// display and each of the iPhone Duo's two screens keep their own.
    static func screenKey(pixelWidth: Int, pixelHeight: Int) -> String { "Sill.screenRate.\(pixelWidth)x\(pixelHeight)" }

    /// The rate the switch is the reason for, nil when it is not: on a route that counts as away, with the switch on, this
    /// device asked for more than 60 (`wanted`) and the Mac's stream runs faster than 60 (`running`, its own word). When
    /// the link cannot carry that, 60 fps halves what it must carry, and is what to offer first (AwayCopy.callout).
    static func rateFromSwitch(route: RemoteRoute?, highFrameRateAway: Bool, wanted: Int, running: Int?) -> Int? {
        guard route?.capsFrameRateByDefault == true, highFrameRateAway, wanted > 60, let running, running > 60 else { return nil }
        return running
    }

    // MARK: The words

    static let awayTitle = String(localized: "High Frame Rate Away")

    /// Under the switch: what it asks for, and what still holds it.
    static func awayFootnote(device: String) -> String {
        String(localized: "Away from home, this \(device) asks for up to 120 fps instead of 60. Your Mac’s Frame Rate and Low Power Mode still hold it.")
    }

    /// Under that, the warning: what it costs in data and in steadiness. Orange with its sign while the switch is on (the
    /// panel's own warning footnote). `bitrate` is the Mac's quality away from home, per 60 fps, once the Mac has said it:
    /// the encoder aims for that quality's bits at the stream's rate and is held to them in every second, so the two
    /// figures are the most the picture takes in an hour, and a still picture takes far less.
    static func awayWarning(bitrate: Int?) -> String {
        var data = String(localized: "Uses up to twice the data, which counts toward a phone plan.")
        if let bitrate, bitrate > 0 {
            let quality = QualityPreset(rawValue: bitrate).map { String(localized: "\($0.name) quality") } ?? QualityPreset.name(forBitrate: bitrate)
            data = String(localized: "Uses up to twice the data, which counts toward a phone plan: \(gigabytesAnHour(bitrate, fps: 120)) GB an hour instead of \(gigabytesAnHour(bitrate, fps: 60)) at \(quality).")
        }
        return data + sentenceGap + String(localized: "On a slow or unsteady connection, the picture can stutter or lag more than at 60 fps.")
    }

    /// What an hour of a quality's picture takes at most, in gigabytes (10^9 bytes, as a phone's plan counts them), to a
    /// tenth: "1.8" for Low at 60 fps, "3.6" at 120, "18" for Pro at 60.
    static func gigabytesAnHour(_ bitrate: Int, fps: Int) -> String {
        let bytes = Double(StreamRate.bitrate(per60: bitrate, fps: fps)) / 8 * 3600
        let tenths = Int((bytes / 1e8).rounded())
        return tenths % 10 == 0 ? "\(tenths / 10)" : "\(tenths / 10).\(tenths % 10)"
    }
}

/// Between two sentences joined into one footnote: a space in English, none in Chinese and Japanese.
private var sentenceGap: String {
    String(localized: "SentenceGap", defaultValue: " ", comment: "Between two sentences joined into one footnote: a space in English; empty in Chinese.")
}
