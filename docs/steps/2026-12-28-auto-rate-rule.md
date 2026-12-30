**Automatic Frame Rate, step 1: the rule and its check; nothing uses it (2026-12-28, branch `auto-rate-rule` on `auto-rate-scope`, #810).** The first
of the plan's steps (docs/auto-frame-rate-plan.md). Noah, 2026-12-28: "Build it"; whether it is on for everyone: "We will decide based on
performance"; how low: "30 fps". So it is a choice, off, and no default; the Quality is never touched.

- **`AutoFrameRate`** (Sources/SillHost), pure: a device's seconds in, a step out. The plan's numbers, as they stand there.
- **`Tests/checks/auto-rate/model.py` is the specification**, the scope's Python model made whole; the check holds the Swift to it second by second on 400
  made-up connections, and to the plan's tables, its 79 measured runs and Noah's log (52,045 seconds, one step down).

Three things the plan did not have, found while building:
- **A device's clock.** A picture's age is by two clocks. One a second off would have made a good connection look slow for good and held it at 30. No picture is
  older than the round trip, which is by one clock (the answer to a ping waits behind the same pictures): `usual`. On the 79 runs it changes no step.
- **A wrong reading.** A keyframe's reading that says there is room brings a try forward; one that was wrong would have brought the next as soon. It now has to
  read a quarter more after a try that failed.
- **A still picture tries nothing.** One step up is taken while nothing moves; the next waits until ten seconds have been in motion there. And a second with no more
  pictures than the lowest step has is never late: no lower rate would send fewer.

A wait that doubled is 30 seconds again once a step up has lasted four minutes, or with another Quality.

Verified and not: the pull request says. Nothing for Noah to try: nothing uses it.
