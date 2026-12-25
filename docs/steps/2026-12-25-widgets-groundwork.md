**Quick launch: the groundwork for Sill's widgets and its Control Center button (2026-12-25, branch `widgets-groundwork` from main at 6f4f3c6).**
Noah, 2026-12-15: "Widgets: yes for quick launch", "As well as control center button"; 2026-12-25: "Have an agent work on
widgets and the control center buttons", after "Give mockups before doing anything." So nothing here can be seen: the mockup is with
him, and there is no widget, no extension target and no App Group yet. The branch `widgets` (#547, 2026-12-15) had built an
extension before the mockup; it stays as it is, and what holds of it is taken over here.

What: `QuickOpen` (the request, its link, the shelf), `QuickOpenPolicy` (pure rules), StreamClient+QuickOpen.swift (the wiring).
A tap will go to a saved Mac's Desktop, its Virtual Desktop, the window watched last there, or an app.

Decisions:
- Who may ask. Any app and any web page can open a `sill://` link, and a Mac's ID is no secret, so a link counts only with a pass of
  32 random bytes that stands in the App Group alone. Without it nothing happens, not even a question. #431's links (another
  person's request: connection links to share, with a question first) are another matter and not in here.
- It taps, it does not dial: the Mac's own row on the connect screen, only when it would be pinned to the saved key; then a
  thumbnail, an app in the Apps list, the Desktop button. So Bring Windows to the Desktop counts as for a tap. The person's own
  tap, click or key ends it; it is over after 60 s.
- It waits for the Desktop to stream before it asks for anything: a request before would race the device's own for the Desktop
  (DiscoveryPolicy.autoDesktop), whose next list would ask again. It costs about the second a person would need.
- The Virtual Desktop: the connection's hello says `desktopStart`, so a Mac that takes it starts there; else the Desktop button's
  steps. No new kind and no new field.
- The shelf holds names and IDs. Window titles stay in the app, in a file unreadable while the device is locked. Nothing is in a backup.
- The control's intent cannot be OpenURLIntent with `sill://`, as #547 had it: Apple documents that intent for universal links
  only. It has to be an OpenIntent compiled into the app and the extension, whose `perform` calls `quickOpen(_:)`.

Verified: `Tests/checks/quick-open` 154 cases and 17 source rules; every pattern of its 53 mutants matches; every changed file
type-checked for the simulator, Debug and Release. The pull request says what ran since.

Not verified: nothing has run on a device or a simulator. `-SillQuickOpen first,virtual` is the way to try it without a widget.
