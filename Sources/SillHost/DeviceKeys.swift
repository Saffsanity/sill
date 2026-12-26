import Foundation
import StreamProtocol

// A device's key never acts on Sill itself (Noah's night list, 2026-12-26).
//
// A posted key goes to the app in front, whatever the device is shown. On the Desktop that can be Sill: its Settings,
// its log or its pairing window opened at the Mac. Sill's windows are left out of the picture, so nobody at the device
// sees that, and Sill's main menu answers ⌘Q (every device cut off), ⌘W, ⌘M and ⌘, while a field of its Settings takes
// the letters. So a key a device sent goes to another app or to macOS, never to Sill:
//
//  1. Sill.app turns it away at its own door (SillMenuBar's DeviceKeyGuard: NSEvent's local monitor, which sees every
//     key on its way to Sill before a window or a menu does), known by the tag every event InputInjector posts carries
//     (DarkenPolicy.eventTag). A person's keyboard carries none: every command of Sill's works at the Mac as before.
//     Judged where it arrives and not where it is posted, so what macOS takes for itself first (⌘Tab, ⌘Space, a
//     shortcut) still works from a device with Sill in front, and no window coming forward in between is missed.
//     One window of Sill's own is in the devices' picture and is theirs to type in: the Open panel of a device's Get Files
//     (PickPanel). Its keys go to it, a name, the arrows, Return and Escape, but for Sill's own commands (`own`).
//  2. While a menu of Sill's own is open (its menu bar menu, whose Quit Sill is ⌘Q too), the menu reads the keyboard in
//     a loop of its own, where no monitor is asked: InputInjector posts no key and no text then. The up of a key that is
//     down still goes, and a locked Mac's keys do (they are the lock screen's, never the menu's).
//
// Pure, so Tests/checks/device-keys can compile it with DarkenPolicy's tag alone; `package` for Sill.app.

package enum DeviceKeys {
    /// Rule 1: a key event on its way to Sill, by the `kCGEventSourceUserData` it carries: true for one a device sent.
    /// `inPickPanel`: the Open panel of a device's Get Files has the keys; `command`: ⌘ is held; `key`: what the key says, with
    /// the modifiers and without them (another keyboard's letters say the Latin one only with ⌘).
    package static func turnsAway(userData: Int64, inPickPanel: Bool, command: Bool, key: [String?]) -> Bool {
        guard userData == DarkenPolicy.eventTag else { return false }
        return !inPickPanel || (command && key.contains { own.contains($0?.lowercased() ?? "") })
    }

    /// Sill's own commands, by their keys with ⌘: what MainMenu's menus Sill and Window have. Its Edit menu's are the panel's too.
    static let own: Set<String> = [",", "q", "m", "w"]

    /// The main run loop's mode while Sill follows a menu of its own (AppKit's NSEventTrackingRunLoopMode; a drag of one
    /// of Sill's own windows or sliders reads the same, and Sill is in front then too).
    static let trackingMode = "NSEventTrackingRunLoopMode"

    /// Rule 2: whether a device's keys and text would go to an open menu of Sill's now. `mode`: the main run loop's, nil
    /// for a host that runs none (the CLI), which has no menu.
    static func menuTakes(mode: String?, locked: Bool) -> Bool { mode == trackingMode && !locked }

    /// Rule 2, one event of a device: a key and text while such a menu has the keyboard, but not the up of a key that is
    /// down on the Mac. Everything else goes: a click closes the menu, and a gesture's shortcut and the function row's
    /// keys are macOS's own.
    static func holdsBack(_ event: InputEvent, menuTakes: Bool, upOfSomethingDown: Bool) -> Bool {
        switch event {
        case .text: return menuTakes
        case .key(_, let down, _): return menuTakes && (down || !upOfSomethingDown)
        default: return false
        }
    }

    /// Said once a run each, never which key.
    package enum Words {
        package static let window = "Keys: a device typed while a window of Sill's own was in front on this Mac. Sill takes no key from a "
            + "device, so nothing was typed there; click another app's window to type in it."
        static let menu = "Keys: a device typed while Sill's own menu was open on this Mac. Sill takes no key from a device, so nothing "
            + "was typed; a click anywhere closes the menu."
    }

    /// The counter of the key downs and texts neither rule let through.
    static let counter = "in.ownKeys"
    package static func count() { Stats.shared.bump(counter) }
}
