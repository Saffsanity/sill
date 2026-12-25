**The keyboard's letters no longer flash from Picture in Picture's space: Sill lets the keyboard go while the picture is out (2026-12-25, branch `keyboard-flash` from main at 91f081a).**

What: the stream's input view holds the keyboard all session with nothing drawn (the standing hold of 2026-12-22). It kept
taking it while Picture in Picture had the picture too: iOS lays Sill out in the background for its snapshot of the Duo's
other screen, that makes the input view anew, and the new one took the keyboard there. Now `HardwareKeyboardPolicy.picture(out:)`
lets go as Picture in Picture starts, takes nothing while it is up, and takes again once it has ended; the person's own keyboard
comes back if it was up. `StreamClient.onPictureOut` says when. A text field's keyboard comes back only by its own rule.

What the flash is (his two recordings, every frame): a second copy of the keyboard's letters alone, still, at the screen's top
left corner, from the keyboard's first moving frame, for 2 to 4 frames at 60 Hz (33 to 67 ms), while the real keyboard rises in
its right place. So the keyboard is not late or misplaced as a whole: its letters are drawn once more at the origin.

The records, and what each proposed cause came to:
- 2026-12-21 and -22, an opening that asks UIKit for a new first responder: 8 of 20 sideways by hand. In: the standing hold gave
  0 of 41 the same evening. In main since.
- An opening within 0.4 s of the last hide. Out: with the hold, those begin at the bottom and none flashed.
- A begin of `0,0 0×0`. Not enough alone: 17 of the 38 openings of 12-23 and 10 of 45 on 12-24 began so; one flash was seen.
- 2026-12-23, once, inner screen sideways, "after activating Spotlight": the session holds the only two openings on record that
  begin in another window's space and end in the right place: `0,567 935×0`, at 01:28:55 and 01:29:05. 935×567 points was the
  picture's own size then (the Mac's log). On 12-24, with Picture in Picture's window at 274×171, reports read `0,171 274×0`.
- 2026-12-24: every start of Picture in Picture in the consoles, but the ones with a panel open, is followed by the input view
  taking the keyboard in the background and by reports in that window's space; after it iOS went on reporting a keyboard of no
  height (`0,408 653×0`, 31 openings). That is also why Sill's bar stayed under the keyboard (#663, branch
  `laptop-keyboard-bar`, which cures what Sill makes of it; this takes the cause away).

So for the one flash seen with the hold the cause is likely, not proved: iOS's keyboard is drawn by iOS, the flash was not
recorded that day, and nobody can say which of the two openings showed it.

If it comes back: the DEBUG recorder (Documents/keyboard-flash.log on the device) now says when Picture in Picture goes on and
off, every window of Sill's with its frame at each opening, `FROM ANOTHER WINDOW'S SPACE` at an opening that begins at one
width and ends at another, and `MARK` where a screenshot is taken: a screenshot right after a flash names the opening.

Also: twelve of the hardware-keyboard check's mutants had patterns that matched nothing since the standing hold; they are put
right, and the standing hold has four of its own.

Verified 2026-12-25: `Tests/checks/hardware-keyboard`, 113 checks (17 for this). Its mutants: 70 of 72 caught; of the two that got
away one was a line that did nothing (taken out), the other has a check now, and the five mutants those edits touch were run
again and caught, so 71 of 71. The app builds for the simulator (Debug).

Not verified: that the flash is gone (once in some 80 openings since 2026-12-22, on a real Duo alone), and Picture in Picture on
a device with this: no record says the Simulator shows it.
