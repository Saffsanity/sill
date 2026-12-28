import Foundation

/// Switch App's ⌘, held on the Mac while its app switcher is open (Trackpad Only). ⌘Tab sent as one press goes to the
/// last app and closes the switcher at once, so there was nothing to choose from. Held, the switcher stays, further
/// presses go along it, and the pad's pointer can pick an app in it.
///
/// ⌘ comes up after the next click (the click first, so it still lands in the switcher), after `idleSeconds` without
/// input, and whenever the pad is left (Settings, the background, another screen, the session's end): a ⌘ left down
/// would make every later click and key on the Mac a shortcut. Pure: the screen turns each step into the key it is
/// (TrackpadOnlyScreen), checked by Tests/checks/trackpad-only-duo.
struct SwitcherHold: Equatable {
    enum Step: Equatable { case commandDown, tab, commandUp }

    static let idleSeconds = 5.0
    /// How long ⌘ stays down after a click that went by Bluetooth: the ⌘ goes by the connection, and one that overtook
    /// the click would close the switcher on another app, with the click landing on whatever is under it.
    static let bluetoothClickSeconds = 0.3

    /// When ⌘ comes up by itself; nil while it is not held. Times are any clock's that only goes forward.
    private(set) var deadline: Double?
    var holding: Bool { deadline != nil }
    /// A click by Bluetooth picked an app: ⌘ comes up at the deadline, which input no longer moves on.
    private var picked = false

    /// Switch App was pressed: the switcher opens, or goes one app further.
    mutating func press(at now: Double) -> [Step] {
        let steps: [Step] = holding ? [.tab] : [.commandDown, .tab]
        deadline = now + Self.idleSeconds
        picked = false
        return steps
    }

    /// The pad is in use (the pointer moves): the switcher stays for another `idleSeconds`.
    mutating func input(at now: Double) {
        if holding, !picked { deadline = now + Self.idleSeconds }
    }

    /// A click went out: it picked an app.
    mutating func clicked(byBluetooth: Bool, at now: Double) -> [Step] {
        guard holding, byBluetooth else { return release() }
        if !picked { deadline = now + Self.bluetoothClickSeconds }
        picked = true
        return []
    }

    /// The wait is over at `now`, unless input has moved it on.
    mutating func elapsed(at now: Double) -> [Step] {
        guard let deadline, now >= deadline else { return [] }
        return release()
    }

    /// ⌘ comes up, if it is down.
    mutating func release() -> [Step] {
        guard holding else { return [] }
        deadline = nil
        picked = false
        return [.commandUp]
    }
}
