/// Which device's viewport the streamed window is sized to, where more than one is connected: the one that sent its last, until
/// it leaves. Then the one of those that stay that sent its last. A device sends its viewport when something of its own changes
/// (its panel, its rate, what it watches), and another's leaving is no such thing: until 2026-12-30 the window kept the shape of
/// the phone that had left, on the iPad that stayed, until the iPad turned.
///
/// The Virtual Desktop has its own rule (VirtualDesktopSize.matched: the device that asked for it).
///
/// Pure. `Tests/checks/window-viewports`.
struct WindowViewports<ID: Hashable> {
    /// The devices connected that sent one, the one that sent its last at the end.
    private var order: [ID] = []
    /// The device the window goes by.
    private(set) var leads: ID?

    mutating func sent(_ id: ID) {
        order.removeAll { $0 == id }
        order.append(id)
        leads = id
    }

    /// `id` left. The device the window goes by from now on, when that is another one: nil when the window went by another's
    /// all along, or with no other device. `looks`: whether anybody looks at that device's picture; one that nobody looks at
    /// only when there is no other.
    mutating func left(_ id: ID, looks: (ID) -> Bool) -> ID? {
        order.removeAll { $0 == id }
        guard leads == id else { return nil }
        leads = order.last(where: looks) ?? order.last
        return leads
    }

    /// "Viewport: the device the window was sized for left; sized for iPad mini now."
    static func line(now device: String) -> String {
        "Viewport: the device the window was sized for left; sized for \(device) now."
    }
}
