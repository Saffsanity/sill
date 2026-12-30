import Foundation

/// An app a device opened (kind 7: its Apps list, a key of its key row), whose first window streams for it once it shows.
/// Until 2026-12-30 that had no end but the Mac's lock: an app that showed no window took the picture minutes or hours later,
/// from a window picked since, or from the next device to connect. Now, as an app waited for on the Desktop
/// (VirtualDesktopApps.Waits):
///
/// - It ends after `seconds`, with one line. A window the app shows later is listed as any other.
/// - It ends with what a device picks after it (`ends`), and with the last device leaving. The Desktop asked for while nothing
///   streams leaves it: a device asks for that by itself, and the Mac can't tell that from a tap. So does a pick made before
///   the app was opened that waited its turn (a restart, a window coming out of the Dock).
/// - A window that shows while the picture is changing is kept for the next look (`heldBack`): `select` would refuse it, and the
///   list does not change again for it.
///
/// Pure: the clock is the caller's (seconds). `Tests/checks/launched-app`.
struct LaunchedApp: Equatable {
    static let seconds: Double = 30

    let bundleID: String
    /// When the device asked.
    let at: Double
    /// Its window showed while the picture was changing.
    private(set) var heldBack = false

    init(_ bundleID: String, at: Double) { self.bundleID = bundleID; self.at = at }

    private func over(at now: Double) -> Bool { now - at >= Self.seconds }

    /// Whether a pick made at `picked` is a later wish than this one, so that the app takes nothing any more. `desktop`: of the
    /// Desktop; `streams`: something streams already.
    func ends(picked: Double, desktop: Bool, streams: Bool) -> Bool {
        picked >= at && (streams || !desktop)
    }

    enum Look: Equatable {
        /// No window yet.
        case waits
        /// It shows, and the picture is changing: looked at again.
        case later
        /// Its window streams now.
        case streams
        /// Too late: waited for no more.
        case over
    }

    /// One look at the windows. `listed`: one of the app's is there; `switching`: the picture is changing.
    mutating func look(listed: Bool, switching: Bool, now: Double) -> Look {
        if over(at: now) { return .over }
        guard listed else { return .waits }
        heldBack = switching
        return switching ? .later : .streams
    }

    /// Whether the catalog's poll looks too, and not only a change of the window list: for a window kept back, and for the end.
    func looksAgain(now: Double) -> Bool { heldBack || over(at: now) }

    /// "Open: Pages showed no window within 30 s; one it opens later is not streamed by itself."
    static func expiredLine(app: String) -> String {
        "Open: \(app) showed no window within \(Int(seconds)) s; one it opens later is not streamed by itself."
    }
}
