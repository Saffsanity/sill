import CoreGraphics
import Foundation

// What the host reckons of devices that are only its trackpad (`TrackpadOnly`, issue #551), beside where their input
// lands (TrackpadPointer): who counts as a viewer, what a click after a movement is, and whose buttons are let go of when
// a device connects again.
//
// Pure: Foundation and CoreGraphics (Tests/checks/trackpad-sessions). The coordinator and InputInjector tell it what
// happened and act on what it says.

/// The registered sessions, and those of them that show a picture. A device that is only the trackpad still needs the
/// window list (its taskbar) and no picture, so what follows the windows goes by `sessions`, and what captures, encodes,
/// makes a display or photographs windows by `pictures`.
struct SessionCounts: Equatable {
    typealias Device = ObjectIdentifier
    private(set) var sessions = 0
    private(set) var trackpadOnly: Set<Device> = []

    var pictures: Int { max(0, sessions - trackpadOnly.count) }

    /// The server's count, with the registered devices that are only the trackpad. One not `known` here yet is arriving:
    /// it is told apart now, before its own arrival is handled, so that it never counts as a viewer for a moment and
    /// starts a capture nobody asked for. A known one's changes come by themselves (`set`), in the order it made them.
    mutating func counted(_ count: Int, trackpadOnly listed: Set<Device>, known: (Device) -> Bool) {
        sessions = count
        trackpadOnly.formUnion(listed.filter { !known($0) })
    }

    mutating func set(_ device: Device, trackpadOnly on: Bool) {
        if on { trackpadOnly.insert(device) } else { trackpadOnly.remove(device) }
    }

    /// The other trackpad connections of the device `device` is a connection of, by its pairing's `key`: what they hold is
    /// let go of as it takes over. A move to another link can cut a drag that way. Kept for the new connection instead, a
    /// button stayed down for good after a drop: the new pad has no finger down, and never sends its up.
    func takenOver(by device: Device, key: (Device) -> Data?) -> [Device] {
        guard trackpadOnly.contains(device), let mine = key(device) else { return [] }
        return trackpadOnly.filter { $0 != device && key($0) == mine }
    }
}

/// Which click of a row a button's down is: 2 is a double click, 3 a triple.
struct ClickCount: Equatable {
    /// Two downs of the same button within this time and distance are a double (then triple) click.
    static let interval: TimeInterval = 0.35
    static let slop: CGFloat = 12

    private(set) var clicks: Int64 = 1
    private var lastAt: TimeInterval = -1_000
    private var lastPoint = CGPoint.zero

    /// A down at `point`. `moved`: its device moved the pointer as a trackpad since its last down. A tap, then a drag that
    /// starts within the slop, is a drag of what is there and no double click, which would open a title bar's zoom or pick
    /// a word; two taps in place are still a double click.
    mutating func down(at point: CGPoint, now: TimeInterval, moved: Bool) {
        let far = hypot(point.x - lastPoint.x, point.y - lastPoint.y)
        clicks = !moved && now - lastAt <= Self.interval && far <= Self.slop ? clicks + 1 : 1
        lastAt = now
        lastPoint = point
    }
}
