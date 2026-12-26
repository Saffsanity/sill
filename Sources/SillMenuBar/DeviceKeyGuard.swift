import AppKit
import SillHostCore

/// A device's key never acts on Sill itself (DeviceKeys, rule 1): each key on its way to Sill.app is looked at before a
/// window or the main menu gets it, and one a device sent goes no further. So ⌘Q typed on a device while Settings is in
/// front quits nothing; the Mac's own keyboard carries no such mark and works as ever. Nothing runs until a key comes.
@MainActor
enum DeviceKeyGuard {
    private static var monitor: Any?
    private static var said = false

    /// From AppDelegate, once, before the host starts.
    static func start() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged]) { event in
            guard DeviceKeys.turnsAway(userData: event.cgEvent?.getIntegerValueField(.eventSourceUserData) ?? 0) else { return event }
            let down = event.type == .keyDown
            MainActor.assumeIsolated { turnedAway(down: down) }
            return nil
        }
    }

    private static func turnedAway(down: Bool) {
        guard down else { return }
        DeviceKeys.count()
        guard !said else { return }
        said = true
        print(DeviceKeys.Words.window)
    }
}
