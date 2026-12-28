**Force Quit, Notification Center, Control Center, Game Overlay and Ask Siri say "done" only when the Mac shows them (2026-12-27, branch `system-keys` from `key-row-join` at c26d11d01).**

Noah tried build 4516: "The force button doesn't seem to work", "I can't tell if the game button is doing anything", "Siri button says unavailable", and
what do Alerts and Controls do? macOS's own log of those minutes says what became of each press.

- **Force Quit.** The window server took the posted ⌥⌘esc 17 times ("special key processInterrupt") and gave it to loginwindow, which logged nothing and
  showed no window. loginwindow's code (27.3, read as a file) drops an ⌥⌘esc without a word when the event has any flag beyond a few, and an event
  CoreGraphics makes begins with such a flag (0x20000000), which Sill takes off again. That the window server puts it back is likely, not measured. Deskflow's
  pull request 10460 says the same from outside: macOS ignores Force Quit posted with CGEventPost. So no posted key: **the Mac chooses "Force Quit…" in the
  Apple menu** of the app in front, else Finder's, by Accessibility, which Sill has. It is known by the shortcut beside it, ⌥⌘esc and nothing more: the item
  with Shift quits the app in front at once.
- **Game Overlay.** macOS's GamePolicyAgent logged "Game overlay hotkey pressed!" at each of the eight presses and never "Showing game overlay". Apple's page
  (support.apple.com/105118) has the overlay only while a game is in full screen. The shortcut (⌘esc, 260) is right; the key says so now when nothing came.
- **Ask Siri.** ⇧⌘6 (261) is macOS 27's shortcut for it. macOS's screenshot command began each time and gave up after 60 ms: "checkRichAnalysisAvailability:
  unavailable, CoreRecognition: OCR models not yet compiled"; SystemUIServer showed the word "unavailable" for two and a half seconds. macOS was still getting
  its text reading ready. The key passes that on.
- **Control Center** opened at each first press and closed at the next. At 20:44:06 and 20:44:10 it opened on the Virtual Desktop, where the app in front
  was, while the device showed the main display: macOS's own log names the display. **Notification Center** opened and closed too, within 0.2 s; its
  display is not in the log. In its code it asks for the display of the active menu bar.
- **`MacPanel`** looks at the windows on screen before the press and up to 2.5 s after it: owner, level, frame, no title, so no permission. New is opened, gone is
  closed, SystemUIServer's notice is Siri's no, and nothing is not done, with a reason. A window counts only from a program in /System or /usr.
- **The picture goes where it opened** on the Desktop (`showPanel`, the Desktop button's own step, now `showDesktop`), and the device says why. With one
  window streaming the device says to pick the Desktop.
- **One log line for each press**: what was pressed, what was seen (window, level, frame, after how long), what the device looks at. When nothing came it
  names the windows of macOS's own that came instead, so a sign that is wrong can be put right from the log.
- **On the wire**: `forceQuit`, `gameOverlay` (macOS 26 and later) and `askSiri` (27 and later) among kind 67's names. The device sent these three as keys before;
  on a Mac that does not name them they are not in More Keys. Before macOS 27 ⇧⌘6 was a picture of the Touch Bar.

- **Dark Mode** joined the same evening. Noah: "I think you can use the private call for now, and if it breaks in a future version, we should have tooling that
  checks that and figure out a new solution." `SLSSetAppearanceThemeLegacy(BOOL)`, looked up by name (`MacAppearance`): the one whose arguments are written down
  (Saagar Jha, 2018, and several projects since). `…Notifying` is said to fade more nicely, but nobody has written its arguments down, so it is not
  called blind. Its own getter is not used: after the press AppKit's effective appearance says what the Mac looks like, and only that is "done".
  The tooling: no call, no key and a line at the start; no change, a line and the device told; and `Tests/checks/private-calls`, which looks the name up on
  every run of the checks. docs/PRIVATE-CALLS.md is the list.

Looked at and left: IOHIDPostEvent for ⌥⌘esc (deprecated, and it would be a second way to post keys); pressing the menu bar's clock or Control Center's
icon on the display that shows (on 27 the icons are MenuBarAgent's, and what it says to Accessibility could not be read here).

What was verified and what only Noah's Mac can show: the pull request's description.

**2026-12-28: the Apple menu is read through `AppElement`.** Main has it since #764, where every app's Accessibility element in the host is made by
`AppElement.of`, never for Sill itself, and `own-app` fails any other maker. This branch stands on `key-row-join`, from before #764, so
`AppElement.swift`, `OwnApp.swift` and `SillItself.swift` are here exactly as on main (the same files, so the merge finds nothing to settle);
their other uses, their check and their lines in docs/LAYOUT.md come with main.
