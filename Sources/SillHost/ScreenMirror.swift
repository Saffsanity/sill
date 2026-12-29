import CoreGraphics
import Foundation

/// The Virtual Desktop shown on this Mac's own screens too (HostConfig.virtualDesktopMirrored; Settings › Displays, Show it on
/// this Mac's screens too): each screen mirrors Sill's display, so the device and the Mac show one desktop, at the device's
/// shape, with every window on it. Issue #212's second way ("match the device's aspect while streaming, and restore it on
/// disconnect"), without changing a screen's own size: macOS fits the picture into it, with black bars where the shapes differ.
///
/// While it holds, Sill's display is the main one on purpose: the rule that gives the main place back (MainDisplay,
/// VirtualDesktopLife's `handBack`) does not count it, and the screens are no stops of the Desktop's
/// (DesktopDisplays.candidates). It ends before Sill's display goes, so its windows have a screen to go to.
///
/// Asked for this run of Sill only (`.forAppOnly`): macOS undoes it by itself when Sill exits, a crash too.
///
/// Pure: compiled and checked by Tests/checks/virtual-desktop. The coordinator makes the calls (`followMirror`, `endMirror`).
struct ScreenMirror: Equatable {
    /// One of the Mac's own screens that works (MainDisplay.Place's `screen`).
    struct Screen: Equatable {
        var id: UInt32
        /// The display it mirrors, nil for none.
        var mirrors: UInt32?
    }

    enum Step: Equatable {
        case none
        /// These screens are to mirror Sill's display.
        case mirror([UInt32])
        /// Sill's mirroring is to end, each screen as it was.
        case end
    }

    /// How often Sill asks in one display's life: macOS may drop it at a display change, and a monitor may come; more, and
    /// something else wants it otherwise (the person in System Settings), which Sill does not fight.
    static let triesMax = 5
    private(set) var tries = 0
    /// Sill asked for it and has not ended it.
    private(set) var ours = false

    /// Whether it is wanted: its switch and the Virtual Desktop's on, and this Mac's screen never darkened (DarkenPolicy): a
    /// screen that mirrors is no screen of its own to cover, so darkening would hide nothing, or the device's picture too.
    static func wanted(on: Bool, virtualDesktop: Bool, darkens: Bool) -> Bool { on && virtualDesktop && !darkens }

    /// Whether any of the Mac's screens shows Sill's display.
    static func holds(_ screens: [Screen], sills: UInt32) -> Bool { sills != 0 && screens.contains { $0.mirrors == sills } }

    /// What to do now. `sills`: Sill's display while it is the Virtual Desktop, 0 without one.
    func step(wanted: Bool, screens: [Screen], sills: UInt32) -> Step {
        guard wanted, sills != 0 else { return ours ? .end : .none }
        let missing = screens.filter { $0.id != sills && $0.mirrors != sills }.map(\.id)
        return missing.isEmpty || tries >= Self.triesMax ? .none : .mirror(missing)
    }

    mutating func asked() { tries += 1; ours = true }
    /// macOS did not do it: not asked again in this display's life, or the screens would flicker for nothing.
    mutating func refused() { tries = Self.triesMax }
    mutating func ended() { ours = false }
    /// Another display was made: what was counted of the last one's life is over.
    mutating func made() { tries = 0 }

    /// Where the displays go as it ends: each screen where it was, so the main one is the main one again, and Sill's display to
    /// the right of the rightmost, level with its top, as MainDisplay puts it. Nothing without a screen at the origin: macOS
    /// arranges them.
    static func origins(was: [UInt32: CGRect], sills: UInt32?) -> [UInt32: CGPoint] {
        guard was.values.contains(where: { $0.origin == .zero }) else { return [:] }
        var origins = was.mapValues(\.origin)
        if let sills, let right = was.values.max(by: { ($0.maxX, -$0.minY) < ($1.maxX, -$1.minY) }) {
            origins[sills] = CGPoint(x: right.maxX, y: right.minY)
        }
        return origins
    }

    // MARK: The lines (Sill.log)

    static func line(screens: Int, took: Bool, code: Int32) -> String {
        let what = screens == 1 ? "this Mac's screen" : "this Mac's \(screens) screens"
        if took { return "Virtual Desktop: \(what) \(screens == 1 ? "shows" : "show") it too." }
        return "Virtual Desktop: macOS did not show it on \(what) too ("
            + (code == 0 ? "it answered yes and changed nothing" : "CoreGraphics error \(code)") + "); it stays beside them."
    }

    static func endedLine(code: Int32) -> String {
        "Virtual Desktop: this Mac's screens show their own desktop again" + (code == 0 ? "." : ", as macOS arranges them (CoreGraphics error \(code)).")
    }
}
