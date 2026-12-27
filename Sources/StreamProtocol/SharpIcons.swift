import Foundation

/// The larger icons of a few apps, for a paired device's widgets (2026-12-25). A Mac sends every app's icon 64 pixels square,
/// right for the Apps list; a widget draws the same picture up to 150 pixels wide. So a device names the few apps its widgets
/// show in its second's report (`ClientStats.sharpIcons`) and the Mac sends those again, `pixels` square, as the same message
/// (kind 4). Only what is asked, once for each connection: nothing larger goes to a device without widgets' apps, nor over a
/// slow link twice.
public enum SharpIcons {
    /// An icon's side: a widget's 50 points at three pixels each, less than which looks soft, and a little air.
    public static let pixels = 160
    /// The most apps one report names, and one connection gets: a widget's shelf of one Mac holds eight favorites and eight used last.
    public static let most = 16
    /// How often a device asks for one that does not come: a Mac from before this never answers.
    static let tries = 3

    /// The device's side, one for each connection.
    public struct Asks {
        private var asked: [String: Int] = [:]
        public init() {}

        /// The apps to name in this second's report, nil for none: those of `apps` whose icon has come (`width`, in pixels)
        /// smaller than a widget draws it, each in `tries` reports at most.
        public mutating func next(_ apps: [String], width: (String) -> Int?) -> [String]? {
            var out: [String] = []
            for app in apps where out.count < SharpIcons.most && !out.contains(app) {
                guard let wide = width(app), wide < SharpIcons.pixels, asked[app, default: 0] < SharpIcons.tries else { continue }
                asked[app, default: 0] += 1
                out.append(app)
            }
            return out.isEmpty ? nil : out
        }
    }

    /// The Mac's side: which of the apps a report names it sends now, given those this connection already got.
    public static func taken(_ asked: [String]?, sent: Set<String>) -> [String] {
        var out: [String] = []
        for app in asked ?? [] where out.count + sent.count < most && (1...155).contains(app.utf8.count) && !sent.contains(app) && !out.contains(app) {
            out.append(app)
        }
        return out
    }

    /// Whether an icon that arrives takes the place of the one a device has: never a smaller one.
    public static func replaces(_ now: Int?, with new: Int) -> Bool { new >= (now ?? 0) }
}
