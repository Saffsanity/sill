**A window closed, hidden or minimized on Sill's own display gives way to the Desktop, as one streamed in place does (2026-12-30, branch `window-gone-from-sills-display` from main at 6861903).**
Found by reading, by four of the night's finders. With Virtual Display on, a watched window that is closed, hidden (Command-H) or
minimized left the device with an empty or a last picture until something else was picked. Known for a minimized one since
2026-12-23 (docs/steps/2026-12-23-apps-and-spaces.md, "not changed, put to Noah").

**One cause.** Whether the watched window is gone has a rule, `FullScreenExit` (2026-12-24): waited for by the clock, at most 4 s,
gone at once when its app is hidden. A window streamed where it is goes by it. One on Sill's display never did, in two places:
- The catalog put it back into the list from ScreenCaptureKit's list of every window ("pinned"), whatever had taken it off the
  screen, so the rule was told that it is listed; and the coordinator kept it for as long as the window server knows its number,
  which it does for a closed window its app keeps, a hidden and a minimized one.
- One destroyed in full screen was to be let go after "three polls", counted where nothing polls: `windowsChanged` runs only when
  the list differs, and it differs once.

**What changed.**
- `FullScreenExit.putAway`: a window on Sill's display that no screen shows and that is open in no Space was put away. It is not
  pinned but waited for by the same rule, in full screen or not. One open in a Space is still pinned for as long as it is: that is
  what the pin was made for (ScreenCaptureKit dropping a window that is well on that display). So is any where the Spaces cannot be read.
- Minimized: the Desktop at the look that sees it (the line of 2026-12-23, which such a window never reached). Hidden: gone at
  that look. Closed: gone after 4 s. Gone means what it means in place: nothing streams, and the device asks for the Desktop.
- The coordinator counts no looks for one on Sill's display; the catalog's word (`lost`) decides. One destroyed as it leaves full
  screen has 1.5 s, not none: its staging waits that long for a window the window server does not know (`VirtualStage.prepare`, 5c).
- One put away while a switch was in flight, which `select` refuses, is let go at the next poll.
- The look that asks ScreenCaptureKit for every window, and its line in the log, end with it: they went on every 2 s until now.

**Not changed:** a window streamed in place; the count of three looks there, which has the same fault for a window that covered a
display without being in the Mac's own full screen (bug-coordinator-3, 5).

**Verified:** `full-screen-exit`, with the catalog's and the coordinator's steps as they were and as they are around the real rule;
`full-screen-windows`, `window-restore`, `catalog-windows`; the changed files type-check. The mutants and the build: the pull request.

**Not verified:** nothing was closed, hidden or minimized on a Mac. That the window server's Spaces say of a window on Sill's
display what they say of one on a screen was read from the code that already goes by them, not tried.
