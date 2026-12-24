// Which devices get the row Color and say in their hello that they show HDR (the HDR trial; Noah, 2026-12-23: "Only give
// devices with OLED screens the option for HDR", "And Mini-LED iPads", then "Just have an exclusion list instead that is
// filled with all LCD non mini led devices that support Sill"). Pure; Tests/checks/hdr. iOS has no call that names a screen's
// kind, so the model says it. The device's alone: a Mac goes by the hello (HDRWire.deviceTakes).

public enum HDRDevices {
    /// Every iPhone and iPad with an ordinary LCD screen (not Mini-LED) that runs Sill, which needs iOS 17: no Color row. No
    /// iPod touch does (the last one stops at iOS 15). Models and names: Xcode 27.1's own list (iPhoneOS.platform's
    /// device_traits.db, 2026-12-23); which screens are LCD: Apple's specifications ("Liquid Retina" and "Retina" are LCD,
    /// "Super Retina" and "Ultra Retina" OLED, "Liquid Retina XDR" Mini-LED on an iPad). A new LCD model goes in here.
    public static let lcd: [String: String] = [
        "iPhone11,8": "iPhone XR",
        "iPhone12,1": "iPhone 11",
        "iPhone12,8": "iPhone SE (2nd generation)",
        "iPhone14,6": "iPhone SE (3rd generation)",
        "iPad7,1": "iPad Pro (12.9-inch) (2nd generation)", "iPad7,2": "iPad Pro (12.9-inch) (2nd generation)",
        "iPad7,3": "iPad Pro (10.5-inch)", "iPad7,4": "iPad Pro (10.5-inch)",
        "iPad7,5": "iPad (6th generation)", "iPad7,6": "iPad (6th generation)",
        "iPad7,11": "iPad (7th generation)", "iPad7,12": "iPad (7th generation)",
        "iPad8,1": "iPad Pro (11-inch)", "iPad8,2": "iPad Pro (11-inch)", "iPad8,3": "iPad Pro (11-inch)", "iPad8,4": "iPad Pro (11-inch)",
        "iPad8,5": "iPad Pro (12.9-inch) (3rd generation)", "iPad8,6": "iPad Pro (12.9-inch) (3rd generation)",
        "iPad8,7": "iPad Pro (12.9-inch) (3rd generation)", "iPad8,8": "iPad Pro (12.9-inch) (3rd generation)",
        "iPad8,9": "iPad Pro (11-inch) (2nd generation)", "iPad8,10": "iPad Pro (11-inch) (2nd generation)",
        "iPad8,11": "iPad Pro (12.9-inch) (4th generation)", "iPad8,12": "iPad Pro (12.9-inch) (4th generation)",
        "iPad11,1": "iPad mini (5th generation)", "iPad11,2": "iPad mini (5th generation)",
        "iPad11,3": "iPad Air (3rd generation)", "iPad11,4": "iPad Air (3rd generation)",
        "iPad11,6": "iPad (8th generation)", "iPad11,7": "iPad (8th generation)",
        "iPad12,1": "iPad (9th generation)", "iPad12,2": "iPad (9th generation)",
        "iPad13,1": "iPad Air (4th generation)", "iPad13,2": "iPad Air (4th generation)",
        "iPad13,4": "iPad Pro (11-inch) (3rd generation)", "iPad13,5": "iPad Pro (11-inch) (3rd generation)",
        "iPad13,6": "iPad Pro (11-inch) (3rd generation)", "iPad13,7": "iPad Pro (11-inch) (3rd generation)",
        "iPad13,16": "iPad Air (5th generation)", "iPad13,17": "iPad Air (5th generation)",
        "iPad13,18": "iPad (10th generation)", "iPad13,19": "iPad (10th generation)",
        "iPad14,1": "iPad mini (6th generation)", "iPad14,2": "iPad mini (6th generation)",
        "iPad14,3": "iPad Pro (11-inch) (4th generation)", "iPad14,4": "iPad Pro (11-inch) (4th generation)",
        "iPad14,8": "iPad Air 11-inch (M2)", "iPad14,9": "iPad Air 11-inch (M2)", "iPad14,10": "iPad Air 13-inch (M2)", "iPad14,11": "iPad Air 13-inch (M2)",
        "iPad15,3": "iPad Air 11-inch (M3)", "iPad15,4": "iPad Air 11-inch (M3)", "iPad15,5": "iPad Air 13-inch (M3)", "iPad15,6": "iPad Air 13-inch (M3)",
        "iPad15,7": "iPad (A16)", "iPad15,8": "iPad (A16)",
        "iPad16,1": "iPad mini (A17 Pro)", "iPad16,2": "iPad mini (A17 Pro)",
        "iPad16,8": "iPad Air 11-inch (M4)", "iPad16,9": "iPad Air 11-inch (M4)", "iPad16,10": "iPad Air 13-inch (M4)", "iPad16,11": "iPad Air 13-inch (M4)",
    ]

    /// The iPads this build knows to be Mini-LED (iPad Pro 12.9-inch, 5th and 6th generation) or OLED (iPad Pro M4 and M5), so
    /// that the net below never asks one of them. Named rather than counted: Apple gives numbers out of order (iPad16,8 came
    /// out after iPad17,1).
    static let otherIPads: Set<String> = [
        "iPad13,8", "iPad13,9", "iPad13,10", "iPad13,11", "iPad14,5", "iPad14,6",
        "iPad16,3", "iPad16,4", "iPad16,5", "iPad16,6", "iPad17,1", "iPad17,2", "iPad17,3", "iPad17,4",
    ]

    /// The net for a model newer than this build (Noah, 2026-12-23: "I like it"): its own screen must go to this many times
    /// ordinary white (UIScreen.potentialEDRHeadroom). By Apple's figures (WWDC 2021 and 2022) an iPhone's XDR screen goes to 8,
    /// an iPad Pro's to 16 and most other iPads to about 2; and Apple still brings out iPads with an LCD.
    public static let leastRoom = 3.0

    /// Whether a device shows HDR. Not one on the list; every other iPhone (all since the iPhone SE of 2022 are OLED) and every
    /// iPad known to be Mini-LED or OLED; anything else only if its own screen passes the net.
    /// `room`: the device's own screen's; a display plugged into it never counts.
    public static func shows(model: String, room: Double) -> Bool {
        if lcd[model] != nil { return false }
        return model.hasPrefix("iPhone") || otherIPads.contains(model) || room >= leastRoom
    }
}
