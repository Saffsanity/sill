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

**What a tap asked for was lost on its way (Noah, 2026-12-25, with a widget set to Claude: "The widgets open Sill but didn't open
Claude on the desktop it started me on (virtual, correct) for example when I picked it").** The Mac's log: a new connection, the
device's own request for the Desktop, and never one for the app, so it was dropped on the device. The log cannot say which of these it was
(a touch while nothing streams leaves no line on the Mac either), though the second is the least likely: the
device's own reconnect asks for the Desktop twice, as the log shows of others, and that connection asked once. Each drops it without a word, and each is mended with its cases and mutants:
- The row was given up when it could not be dialled that instant. A browser can list a Mac a moment before its record (`p`, how its door
  speaks), and a paired Mac's row reads "Update Sill" until then. `QuickOpenPolicy.row` now takes a row only once a tap would dial it
  pinned, and waits, up to the tap's 60 s.
- A session from before the tap was asked at once, though its connection could be gone without this device having heard of it: iOS or the Mac
  closed it while Sill was away. The request was counted as done and the reconnect showed the Desktop alone. It now waits for the Mac's answer
  to a ping sent after the tap (four pings a second), and a session's end hands the request to the next session (`here`, `heard`, `sessionEnded`).
- A finger on the black screen ended it. The Virtual Desktop took 3.3 s to be made in Noah's log, and input has nowhere to land on the Mac
  meanwhile. The person's input ends it only once something streams (`inputEnds`).
- Beside it, found on the way: with Bring Windows to the Desktop on, its default, the Desktop goes on streaming after a pick, so no window
  was ever remembered; Last Window opened the Desktop alone and Used Last stayed empty. What is brought is remembered now (`brought`).

Tried by hand: `-SillQuickOpenAgain 1` with `-SillQuickOpen` makes the tap at a word inside the simulator, while Sill runs.

**A review read all of it before anybody tested it (2026-12-26); four faults mended.**
- Two of Sill's windows (an iPad, the Duo): each kept its own copy of the apps' memory and wrote the whole file from it, and made the shelf of the Macs, names
  and favorites it had read as it opened. The one that wrote last took away what the other had learned. One memory for all windows now, and the shelf is made
  of what is stored (`QuickOpenShelf.memories`, `savedMacs`, `nicknames`, `favorites`).
- Sill away long enough for its session to end, then a tap for another Mac that reaches Sill before its window is back: the reconnect kept for the return
  (`reconnectAtReturn`) started after the tap's dial and took it away, so Sill ended on the Mac of before. The tap ends that one too now.
- Settings or the Apps list, left open as Sill was left, stayed over what a tap asked of the Mac that streams already. They go now (`quickOpenShown`).
- With Bring Windows to the Desktop off, a watched window whose title moves (a terminal at work) had the memory written and the shelf read at every window list,
  every 2 s for as long as it streamed, widgets or not. A title alone waits now until the session ends or Sill leaves (`sameApps`).
