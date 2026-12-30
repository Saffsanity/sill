import CoreGraphics

/// When the catalog looks at the Mac's windows before its 2 s are over: something a device just did may have opened, closed,
/// moved or resized one, or shown another tab.
///
/// A look asks ScreenCaptureKit for the whole list, so it runs every 2 s (WindowCatalog.pollInterval) and what happened to a
/// window reached the devices a second later on the average, two and more at worst: the window of an app opened from the
/// device, a streamed window closed with Command-W, another tab. For a few seconds after a device's click, key or opened app
/// the catalog now reads the window server's own list of what is on the screens, four times a second (numbers and frames
/// alone, about 0.3 ms, off the main thread), and looks as soon as that has changed and stood still for a quarter of a second:
/// a window on the move or being resized is waited for, as every look at one may start its picture anew. Nothing of this runs
/// while nobody touches anything: then it is the 2 s, as before.
///
/// Pure (CoreGraphics' rectangles only): checked by `Tests/checks/window-news`.
struct WindowNews {
    struct Seen: Hashable {
        var id: UInt32
        var frame: CGRect
    }

    /// Seconds between two readings, and for how long after a click or a key, or an app opened from a device.
    static let every = 0.25
    static let afterUse = 6.0, afterLaunch = 20.0

    private var until = 0.0
    /// As the last look found it, and as the last reading did.
    private var looked: Set<Seen>?, last: Set<Seen>?

    /// A device did something that may change the windows. True when nobody was watching for it yet.
    mutating func expects(for seconds: Double, now: Double) -> Bool {
        let began = !watches(now: now)
        until = max(until, now + seconds)
        return began
    }

    func watches(now: Double) -> Bool { now < until }

    /// A look begins, with this on the screens (nil: the window server does not say).
    mutating func looks(_ seen: Set<Seen>?) { looked = seen; last = seen }

    /// Read again: whether to look now. `watched`: the window that streams. Gone from the screens at the last look already, it
    /// may be on its way in or out of full screen, which the coordinator gives a few looks: they stay 2 s apart.
    /// `held`: a device holds a button down, a window under it perhaps: not before it lets go.
    mutating func reads(_ seen: Set<Seen>?, watched: UInt32?, held: Bool) -> Bool {
        defer { last = seen }
        guard let seen, let looked, !held, seen == last, seen != looked else { return false }
        guard let watched else { return true }
        return looked.contains { $0.id == watched }
    }
}
