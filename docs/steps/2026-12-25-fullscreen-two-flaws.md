**Two small flaws of a window in the Mac's full screen: its app hidden, and a tab switched there (2026-12-25, branch `fullscreen-two-flaws` from main at 582cc2a; PR #672).**

What was left when `fullscreen-exit` (#649) merged (docs/steps/2026-12-24-fullscreen-exit.md). Both are in `FullScreenExit`; the
catalog hands it two more readings; the coordinator is as it was.

- **Hidden (Command-H).** `follow` waited its 4 s for every watched window that was on no list but open in the window server,
  and a hidden app's window is that too. Now the look asks macOS whether its app is hidden (`NSRunningApplication.isHidden`), only
  for a watched window that was in full screen, or is on its way out, and is on no screen. If so it is gone at that look, as a
  closed one is, with a line: "Full screen: ‹app› was hidden, …". No slide brings a hidden app's window back.
- **A tab switched there.** `sift` held whatever took the place of a window in full screen for a second, titled or not, and the
  watched window counted meanwhile as one no screen shows, so a touch waited too. Now a window that has a title, fills the display
  and is open in a full-screen Space that shows (`tabs`) is the next tab at the look that finds it, as an ordinary window's tab is.
  The rest waits as before: without a title, or where the Spaces cannot be read.
- **Why a title is enough there.** Ten times in Noah's log (2026-12-24 and 25: Safari 3, Claude 3, Google Chrome, Games, Slay the
  Spire 2 twice) macOS's window stood where one leaving full screen had been: untitled every time.
- **Not fixed: a window its app takes off the screen by itself in full screen, the app not hidden.** It still waits up to 4 s.
  Nothing Sill reads tells it from one that slides: both are open in the window server, on no screen and in no Space.
  Accessibility's list of windows is no witness: as Safari and Chrome slid (00:39:33 and 02:09:17 on 2026-12-24) it had no window at the
  frame the watched one had had. What could shorten it is how long a real slide takes: the "is back after … ms" lines. None is in
  the log yet, for each exit since #649 was with the Desktop streaming or on Sill's own display.
- **`fs-follow-app` (#668)** judges another app's window, and only while the watched one is still in full screen. It changes
  `FullScreenPick` and the coordinator, this `FullScreenExit` and the catalog.
- **No loopback gate covers it:** a test host never reads the Mac's windows (SILL_TEST_NO_SCREEN).
- **Verified:** the release build at 16a67e292; `full-screen-exit` 372,109 checks, 20,000 random exits among them, and its 78
  mutants of 78, 13 of them new; `full-screen-windows` 703,846 checks; `catalog-windows` 107; `windows-by-id` 2,004.
- **Not proved:** no real window was put in full screen, hidden, or had a tab switched there. That is Noah's try (the pull request's steps).
