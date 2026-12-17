/// The device's frame rate request in its viewport. The Mac can run the stream at a lower rate.
enum StreamFrameRate {
    static let highFrameRateAwayKey = "SillHighFrameRateAway"
    static let highFrameRateAwayDefault = false

    static let awayTitle = "High Frame Rate Away"
    static func awayFootnote(device: String) -> String {
        "Ask for up to 120 fps over a VPN or the internet. At 120 fps the target bitrate doubles. Your Mac’s frame rate limit and Low Power Mode still apply."
    }

    static func wanted(screenMaximum: Int, lowPowerMode: Bool, route: RemoteRoute? = nil,
                       highFrameRateAway: Bool = highFrameRateAwayDefault) -> Int {
        let cappedAway = route?.capsFrameRateByDefault == true && !highFrameRateAway
        return min(screenMaximum, lowPowerMode || cappedAway ? 60 : 120)
    }
}
