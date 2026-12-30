import Foundation

/// Whether the Mac's current cursor is one of macOS's standard cursors or an app's own (kind 50,
/// CursorKind): a device shows a hovering Apple Pencil's pointer only over an app's own, a drawing
/// app's brush outline, and never an arrow under the Pencil (docs/pencil-pressure-plan.md, Q1).
/// Pure: CursorShapeWatcher reads the cursor and fingerprints it, this decides.
///
/// Recorded on macOS 27 (2026-10-14): the cursor the window server shows matched AppKit's own
/// standard cursor pixel for pixel for the arrow, the I-beam, the pointing hand and the window
/// edges' resize cursors, and Affinity's brush outline (68×68, one 1× image) and another app's tool
/// cursor (25×25) matched none.
package enum CursorClass {
    /// `fingerprint`: the cursor's, as CursorShapeWatcher makes it (its hotspot, its point size and
    /// its smallest bitmap's pixels); `standards`: the same of AppKit's standard cursors, made in this
    /// process (a Hasher's values differ between processes). `bitmapWidths` and `pointWidth`: the
    /// cursor's images in pixels and its width in points.
    ///
    /// A cursor whose fingerprint is a standard one's is standard. So is one with four images or more
    /// whose widest is 10× its width: the window server's own arrow and I-beam carry 1×, 2×, 5× and
    /// 10×, and in a process without an NSApplication (the CLI) AppKit's copies of those two have no
    /// image to fingerprint. Anything else is an app's own; when unsure, so: the pointer then shows,
    /// as it did before kind 50.
    package static func isStandard(fingerprint: Int, standards: Set<Int>, bitmapWidths: [Int], pointWidth: Double) -> Bool {
        if standards.contains(fingerprint) { return true }
        guard pointWidth > 0, bitmapWidths.count >= 4, let widest = bitmapWidths.max() else { return false }
        return Double(widest) >= 9.5 * pointWidth
    }
}

/// How often CursorShapeWatcher reads the Mac's cursor: twenty times a second while someone uses the Mac, here or from a
/// device, and for a second after, as the shape follows what they do; twice a second while nothing is touched. A read costs a
/// call to the window server and a fingerprint (0.2 ms and more); whether there was input costs nothing to ask. A cursor
/// an app changes by itself, nobody touching anything, then shows up to `still` late.
package struct CursorPace {
    package static let lingers = 1.0
    package static let still = 0.5
    /// Seconds between two looks: while it is used, and while it rests, when each one reads (a little over `still`, so that a
    /// timer that is early by a hair skips none).
    package static let look = 0.05, restingLook = 0.55

    private var events: UInt32?
    private var usedAt = -Double.infinity
    private var readAt = -Double.infinity

    package init() {}

    /// Input from a device just now.
    package mutating func used(at now: Double) { usedAt = now }

    /// Whether nobody has touched anything for so long that `restingLook` will do.
    package func rests(at now: Double) -> Bool { now - usedAt >= Self.lingers }

    /// Whether this look, one of twenty a second, reads the cursor. `events`: the window server's count of the session's
    /// input events so far (it wraps).
    package mutating func reads(events count: UInt32, at now: Double) -> Bool {
        if events != count { events = count; usedAt = now }
        guard now - usedAt < Self.lingers || now - readAt >= Self.still else { return false }
        readAt = now
        return true
    }
}
