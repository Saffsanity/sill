/// The device's frame rate request in its viewport. The Mac can run the stream at a lower rate.
enum StreamFrameRate {
    static let highFrameRateAwayKey = "Sill.highFrameRateAway"
    static let highFrameRateAwayDefault = false

    static let awayTitle = "High Frame Rate Away"
    static func awayFootnote(device: String) -> String {
        "Through a VPN or over the internet, this \(device) asks for up to 120 fps instead of 60: smoother, at about twice the data. Your Mac’s Frame Rate and Low Power Mode still hold it."
    }

    static func wanted(screenMaximum: Int, lowPowerMode: Bool, route: RemoteRoute? = nil,
                       highFrameRateAway: Bool = highFrameRateAwayDefault) -> Int {
        let cappedAway = route?.capsFrameRateByDefault == true && !highFrameRateAway
        return min(screenMaximum, lowPowerMode || cappedAway ? 60 : 120)
    }
}
