import AppKit
import SillHostCore

/// A device's key never acts on Sill itself (DeviceKeys, rule 1): each key on its way to Sill.app is looked at before a
/// window or the main menu gets it, and one a device sent goes no further. So ⌘Q typed on a device while Settings is in
/// front quits nothing; the Mac's own keyboard carries no such mark and works as ever. The Open panel of a device's Get
/// Files, which the devices are shown, takes their keys all the same (`picks`). Nothing runs until a key comes.
@MainActor
enum DeviceKeyGuard {
    private static var monitor: Any?
    private static var said = false
    /// The Open panels of devices' Get Files while they are up (FilePanels puts each in and takes it out).
    static let picks = NSHashTable<NSWindow>.weakObjects()

    /// Whether the keys go to one of `picks`: it is the key window, or what the key window hangs on. With no key window at all
    /// nothing of Sill's takes a letter, and its commands are turned away in any case.
    private static var pickHasKeys: Bool {
        guard picks.anyObject != nil else { return false }
        guard var window = NSApp.keyWindow else { return true }
        while !picks.contains(window) {
            guard let next = window.sheetParent ?? window.parent else { return false }
            window = next
        }
        return true
    }

    /// From AppDelegate, once, before the host starts.
    static func start() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged]) { event in
            let tag = event.cgEvent?.getIntegerValueField(.eventSourceUserData) ?? 0, down = event.type == .keyDown
            let command = event.modifierFlags.contains(.command)
            let key = event.type == .flagsChanged ? [] : [event.characters, event.charactersIgnoringModifiers]
            let away = MainActor.assumeIsolated {
                let inPick = pickHasKeys
                guard DeviceKeys.turnsAway(userData: tag, inPickPanel: inPick, command: command, key: key) else { return false }
                turnedAway(down: down, inPick: inPick)
                return true
            }
            return away ? nil : event
        }
    }

    private static func turnedAway(down: Bool, inPick: Bool) {
        guard down else { return }
        DeviceKeys.count()
        guard !said, !inPick else { return }        // the line is of a window no device sees
        said = true
        print(DeviceKeys.Words.window)
    }
}
