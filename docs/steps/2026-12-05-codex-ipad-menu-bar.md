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
older hosts); the device shows Menu Bar and sends kind 52 (`menuBarExtraRequest`) only when its
window list says so. The host sends kind 53 (`menuBarExtraReply`) only to the device that asked. No
older peer receives either kind.

Verified: `Tests/checks/run-all.sh repo-rules protocol` pass (protocol: kinds 52 and 53, request and
reply round trips, the capability absent from older catalogs). Live, on the user's iPad mini with a
side-by-side test build of the host: the list loads and an item's menu opens.

Untested: Open on Desktop and Back to Previous View on a device; status items ControlCenter owns
(Wi-Fi, battery, Sound); items hidden behind the notch or by a menu bar manager.

For Noah: a new feature outside the current milestone, made on a fork; it needs your yes before it
goes upstream.

Kinds 52 and 53, and main merged (2026-12-28, main at e20a92cb): written with 48 and 49, which main holds for the
microphone and files, so the request moved to 52 and the reply to 53, the numbers Noah gave on the pull request on
2026-12-15. No public build carried the old numbers. With them moved: the held-numbers list in StreamMessage.swift; the
`protocol`, `pointer-control`, `compatibility` and `gamepad-wire` checks; `display-wake` (52 is a person at the device, as
a menu item chosen, kind 25, is; its mutant M88); `mac-trust` (52 goes to any Mac and 53 is heard from any, as kinds 25 and
24 are); docs/COMPATIBILITY.md and docs/LAYOUT.md. Not run again on a device since the merge.

The wire's registry (2026-12-28, main merged again at f75680af): `Tests/checks/wire-registry/registry.tsv` has this branch's
lines, all `claimed` with #486 as owner: kind 52 (gated: list.menuBarExtras) and kind 53 (answer) in place of the two
numbers held for it, the 13 fields of MenuBarExtra, MenuBarExtraCommand, MenuBarExtraRequest, MenuBarExtraReply and
WindowList.menuBarExtras, and the 11 cases of the request's and the reply's enums. docs/COMPATIBILITY.md no longer lists 52
and 53 among the held numbers. Once this is on main, `claimed` becomes `main` in those lines.

Verified at that merge (one Mac): both builds (the iOS app for the Simulator); 206 of the 208 pure checks. The other two,
`device-files` and `device-keys`, fail on this Mac on main without this branch too. The mutants of `wire-registry` (25),
`wire-floor` (6) and `display-wake` (105) are all caught. Not run again on a device.
