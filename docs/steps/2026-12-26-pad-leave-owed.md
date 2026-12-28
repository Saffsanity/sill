**A controller's buttons let go at once as Settings opens, also while the session changes connection (2026-12-26, branch `pad-leave-owed` from main at 8ac07f8d3).**

Found by reading (the review of the controller drafts, 2026-12-25, left it as a suspicion; it is main's, as old as the feature).

- As Settings, the tour or anything else covers the stream, or Sill leaves the front, the device tells the Mac once that every controller is
  at rest (`Coalescer.leave`). `SessionLink.sendPad` refuses a controller's message while a move's fence stands, and the refusal was thrown
  away (`_ = send(data) {}`), so what was held stayed held in the game until the Mac's watchdog, a second after the last state. A list the
  same connection refused was already sent again; the leave was not.
- Now a refused leave is owed (`owesLeave`): tried again every 50 ms with the list (`GamepadLink.retryList`), neutral for each controller still
  there; one gone since is left out, since a state after the list without it would plug in a new one. If Settings closes before it went, the
  first state carries what is held then.
- The wire is as it was, and nothing runs unless something was refused.

Verified: `gamepad` passes with seven new lines and its four new mutants, and the two whose pattern moved, are caught; the changed files type-check for the
device, Debug and Release.

Not verified: a real move with a button held. `GamepadLink` itself, which sends, has no check: the rule it goes by has.

When Combine Controllers (`controllers-1224`) meets this: both change one line of `GamepadLink.update`, the send of the leave. Keep both, `combiner.leave()`
and the refusal.
