**The delay Even Motion adds after a bad spell goes away again (2026-12-30, branch `even-motion-back-down` from main at 6861903).**
Even Motion gives each frame a refresh at least one "lead" after it came (docs/frame-pacing-plan.md). iOS says how many frames it never
showed, and 6 in 4 seconds raise the lead by half a refresh (4.2 ms at 120), twice at most. Nothing but another size or another warmth of the
device ever took that back: a spell whose cause was not the decoding (another app's work, a call coming in) left every later frame of the
session 4.2 or 8.3 ms later. Read in `FramePace.Lead`, and held by its own check ("again, and no more than twice").

Noah's word for the switch is "Delay doesn't bother me right now", and evenness is what it is for, so the lead comes down only on
proof, one step at a time: 3,600 frames running (30 s of motion at 120) that each had a refresh of their own and lost none. Frames are
counted, not seconds, so a key typed now and then proves nothing. A step taken back is on trial for as many frames: 3 lost in 4 s and it is
back, and the next trial waits for twice as many. Never under what the measured decoding asks for.

The numbers are the check's model, printed at each run: after a spell of 2 s, 0.10 ms more a frame over an hour in place of 8.3. A device that
needs the step (it loses 2 a second without): let go 6 times in the hour, 44 frames lost of 432,000 in place of 8. That is the price.

Not measured: how often a spell happens in a real session. Stats for Nerds shows the lead ("Even Motion … ms") while the picture moves.
Battery: nothing either way: the same frames, decoded once.
