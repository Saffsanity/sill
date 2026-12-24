import Foundation

/// What a change of Sill's own display did to this Mac's screens, for the log (issues #333 and #380). macOS keeps one
/// arrangement for each set of displays, every display's mode in it, and sets all of them anew as Sill's display comes and
/// as it goes: a monitor can get another mode twice a pick, and one that does not take the change goes dark. The Mac's
/// screens are read just before the change and twice after it (`looks`), and a line is said only for one that changed.
///
/// Pure; Tests/checks/display-facts.
enum DisplayFacts {
    /// One of the Mac's screens as CoreGraphics reads it.
    struct Screen: Equatable {
        /// The same screen's when it comes back with another ID (CGDisplayCreateUUIDFromDisplayID).
        var uuid: String
        var name: String
        var widthPt: Int
        var heightPt: Int
        var scale: Int
        /// 0 for one that says none (many built-in screens).
        var hz: Int
        var asleep = false
        var mode: String { "\(widthPt)×\(heightPt)\(scale > 1 ? " @\(scale)×" : "")\(hz > 0 ? " at \(hz) Hz" : "")" }
    }

    enum Change: String { case came, went }

    /// When to look after a change, in seconds from it: once macOS has settled, and once more for a monitor that takes its
    /// time to go dark or to come back.
    static let looks: [Double] = [1.5, 6]

    /// `before` and `after`: the Mac's own screens (Sill's displays and macOS's stand-in left out), just before Sill's display
    /// `change` and `seconds` after it. One line for each screen that went, came, fell asleep or has another mode.
    static func lines(before: [Screen], after: [Screen], change: Change, seconds: Double) -> [String] {
        let when = "\(seconds == seconds.rounded() ? "\(Int(seconds))" : "\(seconds)") s after Sill's display \(change.rawValue)"
        var lines: [String] = []
        for was in before {
            guard let now = after.first(where: { $0.uuid == was.uuid }) else {
                lines.append("Displays: “\(was.name)” (\(was.mode)) is no longer one of this Mac's, \(when).")
                continue
            }
            if now.asleep, !was.asleep { lines.append("Displays: “\(was.name)” is asleep, \(when).") }
            if now.mode != was.mode { lines.append("Displays: “\(was.name)” went from \(was.mode) to \(now.mode), \(when).") }
        }
        for now in after where !before.contains(where: { $0.uuid == now.uuid }) {
            lines.append("Displays: “\(now.name)” (\(now.mode)) is there, \(when).")
        }
        return lines
    }
}
