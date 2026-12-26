**Sill lets the keyboard go while the picture is in Picture in Picture. It does NOT cure the keyboard's flash on the iPhone Duo (2026-12-25, branch `keyboard-flash` from main at 91f081a).**

Read the last part first: it was tried on his Duo on the evening of 2026-12-25 and changed nothing of what iOS does.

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

**2026-12-25, evening (keyboard-flash-2): the flash is in a build without this branch; what that evening's record says; Sill's window claimed as the picture comes back; the record's marks put right.**

Noah, 18:27: "Btw the keyboard flashing thing is in the current build". That build was main (6f4f3c644) with native touch: the
standing hold, none of this branch. Its record was copied off his Duo at 18:28 (2,784 lines, eight launches; the last from 18:03:18
to 18:27:47, the Duo first sideways, upright from 18:17:00).

What the record proves:
- **`FROM THE TOP` was the record's own mistake that day.** It marked a begin frame with no height as the top. The standing hold's
  begin frame is a line at the screen's FOOT (`0,951 669×0` upright, `0,669 951×0` sideways). 72 marked lines in the file, 18 of
  them in the last launch, and not one opening of that launch began at the top. By the rule as it is now, 18 of the file's 104
  openings begin there (`0,0 0×0`), none in the last launch.
- **Five of the last launch's eight openings END outside the screen.** 18:15:46, 18:17:39 and 18:18:14 end where a keyboard
  belongs (`0,621 669×330`, `0,624 669×327` twice). 18:22:57, 18:26:37, 18:27:41, 18:27:43 and 18:27:44 end at `254,0 327×653`.
  The last three are 1.5 and 0.9 s apart, the Keyboard button pressed again and again, three seconds before he left Sill to write.
- **What lies between the two groups is Picture in Picture, started with the person's keyboard up.** 18:18:37.077: with no
  WillHide before it, `DidChangeFrame: begin 500,0 178×274, end 0,951 669×327`. 18:18:37.229: `an input view in a window: own →
  none; take (hardware keyboard)`, its four reports in the same millisecond before `took the keyboard` (a take in the background:
  in front the reports come 30 to 40 ms after it). The Mac's log has the device connected and drawing 15 frames a second all
  through to 18:22:47, with no input: the picture was in Picture in Picture. 18:22:47.421: back in front.
- **Both odd frames are one window's, read through one turn.** The Mac streamed its built-in display, 3024×1964: at the Duo's 653
  points across that is 653×424, and Picture in Picture's window for it is 274×178. Turn a frame a quarter in a space 678 long (the
  cover's long side) and `500,0 178×274` is `0,0 274×178`, that window whole; `254,0 327×653` is `0,97 653×327`: the foot 327 points
  of a window 653×424, the picture's own size, which is where Picture in Picture's window is put back as it ends. So iOS placed
  the keyboard at the foot of Picture in Picture's hidden window. The console of 2026-12-24 says where that window is: `UIWindow
  274x171 on 466x678 … fold false`, the cover's screen, asked about once, at the first start, and never again (AVKit keeps it).
  It was made while the Duo was sideways, which is the turn.
- **Taking the keyboard again in front does not put it right.** Sill let go and took again in front at 18:23:57, 18:24:44 and
  18:26:22 (Settings); the next opening, 18:26:37, 15 s after the last, is `254,0 327×653` again.
- **The first opening after Picture in Picture is 3 or 4 points taller**, where the place is right: `669×330` for 327 (18:15:46,
  03:02:46), `951×245` for 241 (2026-12-23 01:28:55, the session of the flash he saw then; 12-24). The next ones are 327 and 241.

What it refutes: that every opening began at the top (none did); that a begin at the screen's foot is enough (all five began
there); that Picture in Picture was not in it. The build wrote no line with its name, but its window's sizes are in the frames:
18:07:51 `512,101 166×0` (166: its window's height for the picture streamed then, 2804×1700), 18:08:18 `765,562 664×0` (the frame
that follows `pip: started` in the consoles of 12-24), 18:18:37 `500,0 178×274` (its window for 3024×1964). And Sill was left four
more times after that (takes in the background at 18:23:30, 18:24:21, 18:25:05 and 18:27:47).

What it cannot say: whether iOS would have done the same had Sill held nothing while Picture in Picture was up. In every cycle
on record, that launch's and the eleven of the consoles of 12-24, Sill's view held the keyboard as it started and took it again
while it was up. So this branch's rule (hold nothing while the picture is out) is right by every line and proved by none. Nor which
window iOS had as the key one: no build wrote it down.

Why the key window, and why nothing in the background: UIKit's own names, read as text in the iOS 27.1 simulator's system
libraries. A keyboard's views are given to the scene UIKit counts as the key one, not to the scene of the view that asks
(`_setKeyWindowSceneInputViews:animationStyle:`, `_reloadInputViewsForKeyWindowSceneResponder:force:fromBecomeFirstResponder:`,
with a stack of key scenes, `_UIKeyWindowSceneStack`, and a keyboard window for each screen, `remoteKeyboardWindowForScreen:create:`).
AVKit's Picture in Picture window is a window with a scene of its own (`PGHostedWindow`, `_UIHostedWindowScene`). So a keyboard
asked for while that scene is the key one is built and placed for it, whichever window the asking view is in: which is what the
frames show. Names are not behaviour: this says the road exists, not that iOS took it.

The change:
- `HardwareKeyboardPolicy.picture(out: false)` answers `claimWindow` first: the proxy makes the view's window the key window
  (asked whatever UIKit says it is), and the record says which it was (`Sill's window was the key window already: made key` or
  `was NOT the key window: made key`, with every window of the app). Then the hold is taken as before.
- The same claim, only where Sill's window is not the key one, each time the person's keyboard is asked for (the proxy's `keepKey`):
  for a claim that came too early. The record says when it happened (`was NOT the key window as the person's keyboard was asked
  for`); where the window is the key one, which is always but for this, nothing is asked of UIKit.
- Picture in Picture ended while Sill is behind (its close button, the device's lock, ten minutes paused): the rule is told that
  the picture is back only once the view is in a window whose scene is in front (`HardwareKeyboardPolicy.pictureIsBack`; the proxy
  asks again as a scene comes to the front and as a view joins a window). Until then the picture counts as out, so nothing takes
  the keyboard in the background, where the key scene is not Sill's.
- The record (`KeyboardRecorder`, Debug builds): `FROM THE TOP` only for a keyboard that begins there; `BEGINS ELSEWHERE` and
  `ENDS ELSEWHERE` for a frame that is no keyboard's place on Sill's screen, each end by itself (the old mark compared widths and
  missed both that day's shape and a line with no height); the screen iOS names when it is another; every window, AVKit's too
  (UIKit asks the app's delegate about it, which is how Sill knows it at all); each scene's way to the back and the front. The
  rule for the marks is `KeyboardReportSpace`, pure, with that day's frames as its cases.
- `-SillPiPFresh 1` (Debug, off): AVKit's controller let go each time Picture in Picture ends and made anew, to see whether its
  window goes with it and the keyboard comes right. For the second trial, should the first fail.

For Noah, each under a minute, on the Debug build of this branch's head, then the record is read:
1. Upright, the keyboard open: go to the Home Screen so the picture floats, wait two seconds, come back, and tap Keyboard off and
   on three times. If letters show at the top, take a screenshot.
2. Sideways, the keyboard closed: the same.
The file then says, for each opening after `Picture in Picture off`, whether it ended at `0,624 669×327` (`0,428 951×241`
sideways) or carries `ELSEWHERE`, whether the first was 3 or 4 points taller, and which window was the key one. All in place and
no letters: cured. `ELSEWHERE` with `was NOT the key window`: the claim came too late or is not the cure, and the
windows say which. `ELSEWHERE` with Sill's window the key one all along: launch with `-SillPiPFresh 1` and do step 1 again.

Verified 2026-12-25 evening (Noah streamed from this Mac throughout, so one compile at a time and nothing heavy):
`Tests/checks/hardware-keyboard`, 149 checks (19 new: the claim, the wait for the front, and the record's marks against the frames
above). The four changed files of the app type-check, Debug and Release. The 94 mutants' patterns are each found exactly once in
the rule, by text. Its mutants were NOT run at this head: a device connected again as the run was to start (21 of the 94 are new or
changed here: O1, O5, O6, O11 to O16, R1 to R12).

Not verified: the mutants; the app built; anything on a device; Picture in Picture ended behind, on a device. That the flash is gone.

**2026-12-26, a review: the change was on his Duo that evening, and the record says it is no cure.**

His Duo's build from 20:22 on was test-all-1225 at 3e83f3e, which holds this branch whole (3de4b84). Its record, copied at 22:31, has
the launch of 20:24:54 with five times Picture in Picture on and off:
- Each time it went on with Sill holding the keyboard, Sill let go ("the picture goes into Picture in Picture: … let go").
- Each of the five times it ended, "Sill's window was the key window ALREADY: made key". So iOS had the right key window all along, and
  the claim had nothing to put right. "was NOT the key window" is nowhere in the file.
- After the fourth (20:30:20.550), the next eleven openings, 20:30:21.165 to 20:30:31.475, each end at `254,0 327×653`: the foot of
  Picture in Picture's hidden window again. Four more from 20:33:05. One in all that launch came in place after it.
- The windows named there are the news: from the first Picture in Picture on there is a second `UITextEffectsWindow` beside AVKit's
  own window, as large as it, on the cover's screen (`935×566 on 678×466`), and it stays.
- Reports of a keyboard with no height in another window's place go on after it too, so #663's cause is not taken away either;
  `laptop-keyboard-bar` (#692) cures what Sill makes of it.

And the flash: Noah, 22:31 the same evening, "Keyboard glitch happened, never used PiP". The launch he wrote from has no Picture in
Picture in it. So whatever is wrong with the keyboard after Picture in Picture, it is not (or not alone) what flashes.

What is left of this branch: the hold let go meanwhile and the person's keyboard back afterwards (never seen on a device: each start
on record had no keyboard of the person's up); the claim, which can go; and the trial that is still untried, `-SillPiPFresh 1`
(AVKit's controller, and with it that second window, let go each time). The flash itself is `keyboard-flash-trap`'s to catch (#718).
