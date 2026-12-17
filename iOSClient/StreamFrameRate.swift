/// The device's frame rate request in its viewport. The Mac can run the stream at a lower rate.
enum StreamFrameRate {
    static let highFrameRateAwayKey = "SillHighFrameRateAway"
    static let highFrameRateAwayDefault = false

    static func wanted(screenMaximum: Int, lowPowerMode: Bool, route: RemoteRoute? = nil,
                       highFrameRateAway: Bool = highFrameRateAwayDefault) -> Int {
        let cappedAway = route?.capsFrameRateByDefault == true && !highFrameRateAway
        return min(screenMaximum, lowPowerMode || cappedAway ? 60 : 120)
    }
}
