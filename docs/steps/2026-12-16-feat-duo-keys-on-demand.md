**The modifier keys on demand on the Duo held sideways (2026-12-16, branch `feat/duo-keys-on-demand`; issue #371).**
The iPhone Duo's inner display opens sideways, and sideways Sill has no key row, so ctrl, opt, cmd, shift, esc, tab
and the arrows need a turn of the device. Device only: no wire change, nothing on the Mac.
- What: the bar there (the book pose and open flat: `DuoPosture.offersSidewaysKeys`) has a Keys button, off until it
  is tapped and remembered on this device (`Sill.sidewaysKeys`). On, the halves' key row (`KeyRow`, `.sideways`) is
  under the picture, with the same latches and locks as upright (`latched`, `locked`: one state, so a ⌘ locked
  upright is the one shown here). While the software keyboard is up the row is just above it. In the book pose the
  six caps that name a key are before the fold and the rest after it, none on it.
- The trackpad: Touch Mode › Trackpad already makes the whole picture a trackpad in every layout, so the row's last
  cap switches that setting. No second trackpad is drawn.
- The picture's panel gives up 70 pt at its foot while the row shows (`sidewaysKeysRoom`), the same with the keyboard
  up or down. So one tap of Keys resizes a window that Aa fits, and the keyboard never does.
- From the review: the row's two shapes (whole, and split at the fold) are different views, so a cap held while one
  becomes the other would never hear its release; the row lets it up itself.
- Found live: a tap in the 4 pt between the row and the software keyboard went through to the picture and clicked the
  Mac. The row's black is now part of its own frame (padding, not a background drawn past it), so a near miss presses
  the nearest cap, or nothing, and never clicks.
- The second review: the row is hidden from VoiceOver while the app drawer dims it, as the phone's. Known, left: with six
  buttons the open Aa ruler's frame starts at x 487 in the book pose, 8.5 pt onto the fold's band (544 before).
- `ModifierLock.keyRowOnScreen` takes `sideways`: what is latched rides typing and clicks only while that row shows.
- The cover, an iPhone, an iPad, the Duo upright and full screen are as before. With the button the book pose's bar
  has six buttons in its right group, which still clears the fold at the Duo's size (checked in `duo`).
- Verified: `duo` 319,807 checks and 182 of 182 mutants, `key-strokes` 693 and 204 of 204; `run-all.sh`, all passed;
  the iOS app Debug and Release for the simulator, only the known `StreamClient` capture warning.
- Live, the iPhone Duo simulator (iOS 27.2, the inner display 951×669 pt, the fold x 455.5 to 495.5) against a loopback
  `--synthetic` host with its input log: an arrow, ⌘ then an arrow (the latch spent), an arrow held 1.2 s (10 repeats,
  then its up), ⌘ with a typed letter, esc; the trackpad's cap switching Touch Mode; the row 4 pt above the software
  keyboard, open flat and half open (iOS's keyboard is split there, its frame as reported); Keys off giving the picture
  its size back; the app drawer over the row; closed and upright without the button. The Aa ruler open over the bar,
  flat and half, in the layout harness.
- The let-go: the simulator's tools cannot hold a finger down while they move the hinge, so a scratch build split the row
  by a timer under a held arrow: without the fix the Mac's key repeated on after the finger lifted (164 repeats, no up),
  with it the key came up at the split.
- **Untested, for Noah:** a real iPhone Duo (its hinge moved with a cap held, the caps' size under a thumb, the row
  against a real fold); a real Mac; a modifier locked by a hold on the row sideways; full screen with Keys on; VoiceOver
  on the button and the row; `Scripts/harness-photos/sideways-keys-duo.cases` (written, not run).
