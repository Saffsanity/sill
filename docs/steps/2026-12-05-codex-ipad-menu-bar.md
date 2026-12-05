**Menu Bar in Apps: the Mac's right-hand menu bar items from the device (2026-12-05, branch `codex/ipad-menu-bar` from main at 16a7d44).**

What: the device's Apps panel gets a Menu Bar row. It lists the Mac's status items (the right-hand
side of the menu bar, every running app's, not only the frontmost one's), opens an item's menu as
native rows, and presses a command. An item with no menu the host can read (a popover, a SwiftUI
`MenuBarExtra(.window)`) answers "desktop required"; Open on Desktop switches the stream to the
Desktop of the display that holds the item and clicks the item there, and Back to Previous View
returns to the window or display shown before.

How: `MenuBarExtraReader` (host) reads each running app's `kAXExtrasMenuBarAttribute` through
Accessibility, the permission Sill already holds, on its own queue, and presses with `AXPress`.
`StreamCoordinator` answers per connection and keeps the item and command handles it gave out, so a
stale ID answers "The menu bar changed. Reopen Menu Bar and try again." The wire is
`MenuBarExtras.swift` in StreamProtocol.

Compatibility: additive only. The host sets `WindowList.menuBarExtras = true` (optional, absent from
older hosts); the device shows Menu Bar and sends kind 48 (`menuBarExtraRequest`) only when its
window list says so. The host sends kind 49 (`menuBarExtraReply`) only to the device that asked. No
older peer receives either kind.

Verified: `Tests/checks/run-all.sh repo-rules protocol` pass (protocol: kinds 48 and 49, request and
reply round trips, the capability absent from older catalogs). Live, on the user's iPad mini with a
side-by-side test build of the host: the list loads and an item's menu opens.

Untested: Open on Desktop and Back to Previous View on a device; status items ControlCenter owns
(Wi-Fi, battery, Sound); items hidden behind the notch or by a menu bar manager.

For Noah: a new feature outside the current milestone, made on a fork; it needs your yes before it
goes upstream.
