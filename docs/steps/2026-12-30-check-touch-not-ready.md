**The check of lost input reaches the touches Native Touch holds back at once (2026-12-30, branch `check-touch-not-ready` from main at 6861903).**

What: two cases more in `Tests/checks/lost-input/main.swift`. No code of the app changes.

Why: `NativeTouchState.took` counts `touch.notReady` in two places: for what waited for the touchscreen and was
given up (`forgetWaiting`), and at once, for a second device's fingers while one waits already and for a wait that
outlasted its patience as the next frame came. The check reached the first place alone, so its own mutant "the
touchscreen not ready, silent" (the line in `took` taken out) failed nothing: 44 of its 45 mutants were caught on
main. Found on 2026-12-30 by a mutant run of another branch that does not touch these files.

Verified on this Mac: the check holds (108 checks, 6 of 6 rules); with the line taken out by hand both new cases
fail ("one waits already: another device's are held back, and it is said", "still no touchscreen after too long:
its next one says so"), and nothing else does.

Untested for Noah: nothing, it is a check alone.
