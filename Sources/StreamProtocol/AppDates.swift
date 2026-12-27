import Foundation

// When the Mac's apps were last used and last updated (kind 63), for the Apps list's sorts of those names on a device
// (docs/steps/2026-12-23-apps-favorites.md). The dates are read only when a device asks, and a device asks only while its
// Apps list is open and sorted by one of them: nothing on the Mac looks through its apps for a list that is not.

/// Device → host: one of the two dates of every app in the list. Only to a host whose window list says `appDates` 1 or more.
public struct AppDatesAsk: Codable, Hashable {
    /// `AppDates.used` or `AppDates.updated`. A host answers no other word, so a later device may ask for more of a host
    /// that says 2.
    public var of: String

    public init(of: String) { self.of = of }

    /// An ask this host has an answer to, else nil.
    public static func read(_ payload: Data) -> AppDatesAsk? {
        guard payload.count <= 4096, let ask = Wire.decode(AppDatesAsk.self, from: payload), AppDates.known.contains(ask.of) else { return nil }
        return ask
    }
}

/// Host → device, only in answer to an ask, and to that device alone: the date of each app that has one.
public struct AppDates: Codable, Hashable {
    /// What a host says in its window list (`WindowList.appDates`): 1, both dates below.
    public static let generation = 1
    /// When the app was last in front on the Mac.
    public static let used = "used"
    /// When the app's files were last put on the Mac.
    public static let updated = "updated"
    public static let known: Set<String> = [used, updated]

    public var of: String
    /// Bundle identifier → seconds since 1970, whole. An app the Mac has no date for is not in it.
    public var dates: [String: Double]
    /// Of `updated` alone: the apps that are part of macOS, which every update of macOS dates anew all at once.
    public var system: [String]?

    public init(of: String, dates: [String: Double], system: [String]? = nil) {
        self.of = of; self.dates = dates; self.system = system
    }

    /// Whether a host with this in its window list takes an ask.
    public static func hostTakes(_ said: Int?) -> Bool { (said ?? 0) >= generation }

    /// An answer as a device may count with it: a date that is no time at all is left out. Nil for what is no answer.
    public static func read(_ payload: Data) -> AppDates? {
        guard var answer = Wire.decode(AppDates.self, from: payload), known.contains(answer.of) else { return nil }
        answer.dates = answer.dates.filter { $0.value.isFinite && $0.value > 0 && $0.value < 1e11 }
        return answer
    }
}
