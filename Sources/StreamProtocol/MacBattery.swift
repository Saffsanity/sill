import Foundation

/// The Mac's battery as a host tells its devices (`WindowList.macBattery`; the iPhone Duo's Mac Battery style around its
/// cover's camera, iOSClient/CameraCorner.swift; docs/steps/2026-12-20-duo-corner.md). Read on the Mac without any
/// permission (IOKit's power sources, SillHost's MacBatteryWatch) and put in every window list, so a host sends it at the
/// start and again, in a list, only when it changes (a whole percent, the Mac going on power or off it, or its Low Power
/// Mode).
///
/// Additive (docs/COMPATIBILITY.md): an optional field an older device skips, and a list sent again only for a change
/// of it (every device before it takes the same list again unharmed: each of its fields is what it was). `{}` says this
/// Mac has no battery (a Mac mini, an iMac, a Mac Studio, a Mac Pro); the field left out says nothing is known (every
/// host before 2026-12-20, and SillHost under a test hook that says so).
public struct MacBattery: Codable, Equatable, Sendable {
    /// The charge, 0 to 100; nil: this Mac has no battery.
    public var percent: Int?
    /// It is on power: charging, or held full on its charger (the bolt shows for both); nil or false: on its battery.
    public var charging: Bool?
    /// The Mac's Low Power Mode is on (the ring is yellow then, as iOS's battery is in its own); nil or false: off, or a
    /// Mac whose Sill is from before it said (2026-12-22). An older device skips it.
    public var lowPower: Bool?

    public init(percent: Int?, charging: Bool? = nil, lowPower: Bool? = nil) {
        self.percent = percent.map { min(100, max(0, $0)) }
        self.charging = percent == nil ? nil : (charging == true ? true : nil)
        self.lowPower = percent == nil ? nil : (lowPower == true ? true : nil)
    }

    /// A Mac without a battery.
    public static let noBattery = MacBattery(percent: nil)

    /// This Mac has a battery to show.
    public var present: Bool { percent != nil }

    /// The word from one internal battery's reading (IOKit's power source description): `present` (the
    /// battery is there), its current and maximum capacity (a percent on a Mac: maximum 100), whether it is
    /// charging, and whether the Mac is in Low Power Mode. No battery, or a reading that makes no sense (no maximum, a maximum of 0 or below): `noBattery`. The
    /// percent is rounded to the nearest whole one and kept within 0 to 100.
    public static func reading(present: Bool, current: Int?, maximum: Int?, charging: Bool?, lowPower: Bool? = nil) -> MacBattery {
        guard present, let current, let maximum, maximum > 0 else { return .noBattery }
        let percent = Int((Double(current) * 100 / Double(maximum)).rounded())
        return MacBattery(percent: percent, charging: charging, lowPower: lowPower)
    }

    /// TEST ONLY: SILL_TEST_BATTERY's value, a made-up battery a test host sends instead of reading this Mac's
    /// (never changing it): "57" (57%), "57,charging", "57,lowpower", "57,charging,lowpower", "none" (a Mac without one), "unknown" (nothing sent, as an
    /// older Mac). `.some(nil)` for "unknown"; nil when the value does not parse.
    public static func test(_ raw: String) -> MacBattery?? {
        let parts = raw.lowercased().split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        guard let first = parts.first else { return nil }
        if parts.count == 1, first == "none" { return .some(MacBattery.noBattery) }
        if parts.count == 1, first == "unknown" { return .some(nil) }
        guard let percent = Int(first), (0...100).contains(percent) else { return nil }
        switch Array(parts.dropFirst()) {
        case []: return .some(MacBattery(percent: percent))
        case ["charging"]: return .some(MacBattery(percent: percent, charging: true))
        case ["lowpower"]: return .some(MacBattery(percent: percent, lowPower: true))
        case ["charging", "lowpower"]: return .some(MacBattery(percent: percent, charging: true, lowPower: true))
        default: return nil
        }
    }
}
