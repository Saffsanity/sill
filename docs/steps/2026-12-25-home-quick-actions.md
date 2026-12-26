**Sill's Home Screen icon lists your Macs when it is held (2026-12-25, branch `home-quick-actions` from `widgets-groundwork` at fc20bb6, with `mac-kind` at c88d906 merged).**
Noah, 2026-12-25, to "Sill's icon held on the Home Screen, with your Macs in the list? Suggested: yes": "Suggested: yes", "Mockup looks great!".

What: iOS's own menu of Sill's icon lists up to four saved Macs, the one used last first, each by the name the connect screen gives
it and by its own kind's picture. A tap opens Sill and connects to that Mac as a tap on its row does.

Where: `IconMenu` (pure: the rows, the order, what a tap asks for), IconMenuDoor.swift (`UIApplication.shortcutItems`, the scene
delegate, the hand-over to the window's client), `StreamClient.quickOpen` (the groundwork's, which taps the Mac's row).

Decisions:
- Stacked on `widgets-groundwork`: the tap needs its whole path (the row waited for, only a row pinned to the saved key dialled,
  another Mac's session ended first, over at the person's own tap or after 60 s). `mac-kind` is merged in for `MacIcon`, so a Mac's
  picture is chosen in one place.
- UIKit alone: `UIApplicationShortcutItem`, a `UIWindowSceneDelegate`. No App Group, extension, entitlement or permission. The
  scene delegate is set as Apple's page on `UIApplicationDelegateAdaptor` has it; it implements the two calls about the menu and
  nothing else, so links and shared files still come through `onOpenURL`.
- A row holds a name, a picture and, unseen, the Mac's ID: iOS shows the menu to whoever holds the unlocked device.
- The Mac that streams already: Sill comes to the front on what it showed. A widget's tap will go to the Desktop there; this row
  names only the Mac.
- A Mac to be paired again stays in the list, as on the connect screen, and its tap only opens Sill.

Found and fixed on the way:
- `SavedMac.lastConnectedAt` was set by sessions away from home alone, so "used last" was wrong at home (for the widgets' first Mac
  too). A session at home sets it now (`SavedMacs.used`), also one whose Mac is known only by its kind 18.
- Quick launch to a Mac as Sill comes back from the background: the reconnect held for the return, or a dial it had already
  started, could connect to the last Mac instead. Both give way now (StreamClient+QuickOpen, `.connect`); the widgets' taps too.

Verified and not verified: the pull request says it. The menu is iOS's own, so no harness photo can show it.
