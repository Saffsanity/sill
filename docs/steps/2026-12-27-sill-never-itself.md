**Sill for Mac never opens, moves or asks itself for a device (2026-12-27, branch `sill-never-itself` from main at 8a56543).**
Noah tapped Sill's own icon in a widget on his iPhone Duo, and Sill for Mac crashed: "The Mac went into a bad state because
I tried to open Sill on the Mac from a widget". The widgets' half is on `widgets-build` (#710).

- **The cause, from Sill.log and macOS's report (Sill-2026-12-27-064421.ips).** 06:43:39.984: Sill, asked for an app that runs
  without a window, asked itself for one "as a click in the Dock does", so its Settings window opened. 06:43:40.77
  (`captureTime`): `AppReach.bring`, on the queue `sill.app.waited`, moved that window through Accessibility. For its own
  process macOS sends nothing: `AXUIElementSetAttributeValue` runs AppKit's code at once, on the caller's thread, and AppKit
  trapped ("Must only be used from the main thread"). Every other app is moved by that same code safely, for its AppKit runs
  in its own process. On main since Bring Windows to the Desktop (kind 54); 0.7.1's drafts did not bring it.
- **"40 silent seconds" were none.** The process was dead from 06:43:40.77; 06:44:21 is when macOS had written the report. The
  main thread sat idle in its run loop: nothing hung.
- **Why it stayed gone.** Sill opens itself again from inside, by a watch on a stuck main thread (ReopenPolicy). A process that
  ended has no watch left, and Launch at Login starts an app at login alone. Not changed here (a question for Noah).
- **Now, two rules, each enough (`OwnApp`).** At the door, before anything is opened, looked for or waited for: an ask that names
  Sill (kinds 7 and 54) is refused with one line; the Desktop shows after kind 54, which would have shown it, and where nothing
  streams. The Apps list a Mac sends leaves Sill out, and a device leaves it out of an older Mac's. At Accessibility: every app
  element in the host comes from `AppElement.of`, nil for this process.
- **Found on the way, the same fault.** The text focus reader asked Sill's own field, on its queue, while a window of Sill's was in
  front on the Desktop, and hit-tested Sill's own black over a darkened screen at every click: both skipped now
  (`asksFocus`, `asksWhatLies`). `FilePanels.activateSill` (Get Files) made Sill active through Accessibility from a global
  queue, on the belief that the question comes back to the main thread; it now runs there.
- **Windows were safe already.** The catalog, a pick by number, the menus, the stage and the Virtual Desktop's moves leave Sill's
  own windows out, so only an app's name could reach it.
- **Drafts that make an element of their own** and fail `own-app` once merged after this: `EmptyMenuBar` and `WindowLights`
  (native-touch-ghost, #723), `focusedWindow` (key-row-mac-keys, #763, which skips Sill already). Each needs `AppElement.of`.
  cmd-q (#728) touches the same `guard let focused` in TextFocusReader; both hold.
