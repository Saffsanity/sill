**Sill no longer pulls a window back and forth without end with a window manager (2026-12-30, branch `window-manager-pull` from main at 68619031d; #714, the first of its two findings).**
With Virtual Display on, Sill puts the picked window on its own display. A window manager still counts it among its tiles and puts it
back; `windowsChanged` saw `stage.windowLeftDisplay` and selected the same window again: placed, taken back about five seconds later,
placed again, and the picture started again each time. Nothing counted. (`StageFill.Hold` gives up on a size an app does not keep; the
place had no such rule.)

- `StagePull` (StagePlacementWait.swift, pure): the third taking back within a minute is let go. `StageSelectionHold.takenBack` then holds
  the window off Sill's display, and unlike a refused move's hold it is not fitted to the device either: what puts a window back sizes it
  back. The select that follows sends it home as ever (`releaseHome`), removes Sill's display, brings the window forward (from now on
  another window can cover it, and a covered window sends no frames) and streams it where it is. A pick of any window counts anew.
- The same loop was there in place, with Virtual Display off and a text size set: Sill fits the window, the manager sizes it back to its
  tile, the poll sees another size than the encoder's and selects again, which fits it again. `StagePull.sizedBack` counts only a window
  that is back at the size it had just before the fit, so a person dragging a corner is never counted.
- The menu's "real window (virtual display: …)" and Settings' "Streamed where it is: …" say "another app keeps moving it back", in all
  nine languages (needs review, as every draft). One line in the log.

Why three in a minute: dragging a window off by hand (Mission Control) must still be answered by putting it back, as until now, once and
again; the report's loop is over after about twenty seconds; a manager that acts every 25 s is caught too. One that takes the window back
less often than every 30 s is still answered each time.

Nothing here knows a window manager by name. The hand-over the reporter describes (a file protocol of that manager's, by which another app
claims a display or a window) is a feature and Noah's to decide; this needs none of it.

Verified: `stage-placement` (the report's five seconds played for ten minutes: 100 restarts without the rule, 3 with it), the host
type-checks. Not verified: a real window manager; nobody ran one here. An app that sizes its own window again and again on Sill's display
with Fill the Picture off is not covered (it stays there; only its size changes).
