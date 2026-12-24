import CoreGraphics
import Foundation

/// Where a device's Get Files from ‹Mac›… shows the Mac's Open panel (docs/files-plan.md §7.5; Noah, 2026-12-22: "Getting
/// files did not show the dialog box on the active screen"). His Mac's log of that night says why: the panel is a window of
/// Sill's own, and it came up where macOS puts one. A Desktop's capture leaves every window of Sill's out (the pairing code
/// above all), and a window's capture has that window alone, so no picture could show it, wherever it was. So now:
///
/// - **Which display** (`place`): the one the Desktop streams (the one stepped to, the Virtual Desktop). While one window
///   streams, the display it is on; for a window on Sill's own display (Virtual Display), which is no place for a panel,
///   and while nothing streams, the main display.
/// - **In the picture**: the Desktop's capture takes in that one window of Sill's and no other (StreamCoordinator's
///   `showFilesPick`). A window's picture cannot, so the Desktop of the panel's display shows for the pick (`shows`), and
///   what streamed before comes back after it.
/// - **The panel follows** the Desktop to the display a device steps to, held inside it (`origin`, `size`, `isPlaced`).
/// - **When no picture can show it** (`left`: Screen Recording not allowed, the Desktop did not start), it stays on the Mac's
///   own screen and the device is told to choose there; on a dark screen it closes and the device is told why.
/// - **The Mac goes back** to the app that was in front, unless somebody went on to another meanwhile (`givesBack`).
///
/// Pure (CoreGraphics' rectangles); Sill.app's FilePanels has the panel, StreamCoordinator the picture. Checked by
/// Tests/checks/pick-panel with mutants, and on loopback by Scripts/files-check/live.py's `pickplace`.
package enum PickPanel {
    /// What streams as a device asks (one stream for every device).
    package enum Stream: Equatable, Sendable { case nothing, window, desktop }

    /// What the devices are shown as one of them asks.
    package struct View: Equatable, Sendable {
        package var stream: Stream
        /// The display the Desktop's picture is of, while it streams.
        package var desktop: UInt32?
        /// The display the streamed window is on (`display(of:among:)`); nil for one on Sill's own display.
        package var window: UInt32?
        /// The Desktop's stops that have a display now, the main one first (DesktopDisplays.candidates).
        package var stops: [UInt32]
        /// Darken this Mac's screen has its black up.
        package var dark: Bool

        package init(stream: Stream, desktop: UInt32? = nil, window: UInt32? = nil, stops: [UInt32], dark: Bool = false) {
            self.stream = stream; self.desktop = desktop; self.window = window; self.stops = stops; self.dark = dark
        }
    }

    package enum Place: Equatable, Sendable {
        /// On this display, in the devices' picture: its Desktop streams, or (`shows`) shows for the pick.
        case picture(UInt32, shows: Bool)
        /// On the Mac's own screen alone, for the person at it.
        case mac
        /// Nobody could see it: it never opens, or closes, and the device is told why (FileReason.dark).
        case refuse
    }

    package static func place(_ v: View) -> Place {
        switch v.stream {
        case .desktop:
            if let d = v.desktop { return .picture(d, shows: false) }
        case .window, .nothing:
            if let d = v.stream == .window ? v.window : nil, v.stops.contains(d) { return .picture(d, shows: true) }
            if let main = v.stops.first { return .picture(main, shows: true) }
        }
        return left(dark: v.dark)
    }

    /// Where the panel is when no picture can show it.
    package static func left(dark: Bool) -> Place { dark ? .refuse : .mac }

    /// The display most of `window` is on; nil when it is on none of them.
    package static func display(of window: CGRect, among displays: [(id: UInt32, frame: CGRect)]) -> UInt32? {
        var best: (id: UInt32, area: CGFloat)?
        for d in displays {
            let on = window.intersection(d.frame)
            guard !on.isNull, on.width * on.height > (best?.area ?? 0) else { continue }
            best = (d.id, on.width * on.height)
        }
        return best?.id
    }

    // MARK: Its frame (AppKit's points, y up)

    /// The panel's size on a display whose usable area is `area`: its own, held to it (a small Virtual Desktop).
    package static func size(_ size: CGSize, in area: CGRect) -> CGSize {
        CGSize(width: min(size.width, area.width), height: min(size.height, area.height))
    }

    /// Its lower left corner there: in the middle; one that would not get small enough keeps its lower right corner, where
    /// its buttons are, inside.
    package static func origin(_ size: CGSize, in area: CGRect) -> CGPoint {
        CGPoint(x: size.width > area.width ? area.maxX - size.width : area.midX - size.width / 2,
                y: size.height > area.height ? area.minY : area.midY - size.height / 2)
    }

    /// Whether the panel is where a person looking at that display can use it: wholly inside `area`, or as much as it can be.
    package static func isPlaced(_ frame: CGRect, in area: CGRect) -> Bool {
        let inside = area.insetBy(dx: -1, dy: -1)
        return frame.maxX <= inside.maxX && frame.minY >= inside.minY
            && (frame.width > area.width || frame.minX >= inside.minX) && (frame.height > area.height || frame.maxY <= inside.maxY)
            && frame.minX < area.maxX && frame.maxX > area.minX && frame.maxY > area.minY
    }

    // MARK: The Mac, after it

    /// Whether the app that was in front as the panel came goes back in front once it is gone: Sill is still the active app
    /// (nobody went on to another), shows no other window of its own, and that app runs and is not Sill.
    package static func givesBack(sillActive: Bool, otherWindows: Bool, before: Int32?, own: Int32, runs: Bool) -> Bool {
        guard let before, before != own else { return false }
        return sillActive && !otherWindows && runs
    }

    // MARK: The log

    /// Why the panel is not in the picture.
    package enum Why: Equatable, Sendable {
        /// ScreenCaptureKit does not list its window.
        case notListed
        /// The Desktop did not start on that display.
        case noDesktop
        /// The Mac has no display the Desktop can show.
        case noDisplay

        var words: String {
            switch self {
            case .notListed: return "macOS does not list its window for the picture"
            case .noDesktop: return "the Desktop did not start there"
            case .noDisplay: return "there is no display to show"
            }
        }
    }

    /// "Files: the Open panel for iPad's Get Files is on display 2 of 3 (DELL P2219H), in the devices' picture." `back`: what
    /// comes back after it, when the Desktop shows for the pick.
    package static func line(device: String, display: String, back: String? = nil) -> String {
        "Files: the Open panel for \(device)'s Get Files is on \(display), in the devices' picture"
            + (back.map { "; the Desktop shows for it, then \($0) again" } ?? "") + "."
    }

    /// The same when no picture shows it.
    package static func leftLine(device: String, why: Why, dark: Bool) -> String {
        "Files: the Open panel for \(device)'s Get Files is not in the devices' picture (\(why.words)); "
            + (dark ? "closed, as this Mac's screen is dark." : "it is on this Mac's own screen.")
    }

    /// "Files: the Open panel moved to display 3 of 3 (Virtual Desktop) with the Desktop."
    package static func movedLine(display: String) -> String { "Files: the Open panel moved to \(display) with the Desktop." }

    /// How it came up, for the log: whether keys go to it at once.
    package static func frontLine(active: Bool, key: Bool) -> String {
        "Files: the Open panel is in front" + (active && key ? ", and takes the keys." : "; a click in it gives it the keys (Sill \(active ? "is" : "is not") the active app).")
    }

    // MARK: Test hosts

    /// TEST ONLY (SILL_TEST_FILES_PICK_VIEW on a test host): what streams, as though: `window:<display id>`, `staged` (a window
    /// on Sill's own display), `nothing`, each with `,dark` after it when the Mac's screen is dark. Nil for anything else.
    package static func testView(_ value: String, stops: [UInt32]) -> View? {
        var parts = value.split(separator: ",").map(String.init)
        let dark = parts.last == "dark"
        if dark { parts.removeLast() }
        guard parts.count == 1, let what = parts.first else { return nil }
        if what == "nothing" { return View(stream: .nothing, stops: stops, dark: dark) }
        if what == "staged" { return View(stream: .window, stops: stops, dark: dark) }
        guard what.hasPrefix("window:"), let id = UInt32(what.dropFirst("window:".count)) else { return nil }
        return View(stream: .window, window: id, stops: stops, dark: dark)
    }
}
