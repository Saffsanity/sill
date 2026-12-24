**The capture gate's `locked` case follows the rule of #533, and `away` is a case of its own (2026-12-24, branch `capture-check-locked` from main at c325b0c).**
A gate alone: no app code changed.

What: `Scripts/capture-check/live.py` failed two of its 34 verdicts on main, both in the case `locked` ("the try at its time not
made, said" and "no fourth try"). The gate was written when a lock of either kind ended the tries to start a stopped capture again.
Since #533 (`CaptureRestart.lockStops`: a lid closed under the Desktop) a locked screen does not end them, because this Mac's lock
screen is then the Desktop's own picture; only another user on the screen does. The app was right and the gate was not.

Now `locked` writes "1" to the test host's lock file (this Mac's screen locked) and expects the third try made and the fourth due,
with no line that the lock decides; the new case `away` writes "2" (another user on the screen) and expects what `locked` used to:
the try at its time not made, said, and no fourth try. Both share `lock_after_second_try`.

Verified (2026-12-24, loopback test hosts on the software encoder, nothing captured): on main the old gate fails the same two
verdicts three runs of three (32 of 34; one run also failed "hang: within the host's minute" once, beside another heavy job, which
is not this change's). The corrected `locked` and `away` on main: 6 of 6. A branch that does not touch the restart (#649) fails the
old gate the same way, three of three.

Not verified: the corrected gate's other five cases were not run again with it, as it changes none of them.
