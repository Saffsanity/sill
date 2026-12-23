import Foundation
import StreamProtocol

/// What one connection says of its device's app icon (issue #495): its hello names it, and each second's stats say it
/// again (`Hello.appIcon`, `ClientStats.appIcon`), since a device's Settings change it only during a session. Sill.app
/// hears a name once, when it first comes and when it changes, at most one a `spacing`: a change inside it waits for a
/// later report, so a device that sends reports without end moves the menu bar no faster than a person would.
///
/// Pure: checked in Tests/checks/menu-bar-icon.
struct DeviceIconWatch: Equatable {
    /// Less than the second between two reports, so a person's change is taken by the first report that carries it.
    static let spacing: Double = 0.9

    /// The name last handed on; nil before any.
    private(set) var name: String?
    private var at: Double = -.infinity

    /// This connection said `raw` at `now` (seconds, a clock that never steps back). The name to hand on, or nil:
    /// nothing said (a device from before the field), no name (AppIconName.clean), the one handed on already, or too soon.
    mutating func said(_ raw: String?, now: Double) -> String? {
        guard let said = AppIconName.clean(raw), said != name, now - at >= Self.spacing else { return nil }
        name = said
        at = now
        return said
    }
}
