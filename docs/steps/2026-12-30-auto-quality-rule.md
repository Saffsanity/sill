**Automatic Quality, step 1: the rule for how many bits a slow connection gets, and its check; nothing uses it (2026-12-30, branch `auto-quality-rule`, on `auto-bitrate-scope`, #814).**
The hunt of 2026-12-30 for a factor of ten in the picture found one: a connection slower than the Quality picked. Balanced on 10 Mbit/s shows 10 pictures a second, 329 ms old; with the running
encoder's bits at what the connection carries, 57 to 60 and about 33 ms. docs/auto-bitrate-plan.md has the measurements, the plan, its four questions for Noah and, at the end, what was built.

- **`AutoBitrate`** (Sources/SillHost), pure: a device's seconds in, a step out, with how long nothing should be encoded first. **`LinkReading`**: what the connection carried while something
  waited for it, or, where something on the way acknowledges for the device, how much the late pictures came to.
- **`Tests/checks/auto-bitrate`** runs it against HomePacing, a copy of `paceRemote`'s rule, LinkJudge and TestLink's model of TCP in virtual time (`link.swift`). Without the rule the model says today's
  measured numbers, to a picture a second; so a change of the pacing that makes a slow connection better or worse shows there.
- **The hardware check of the plan was run** (2026-12-28, the main session): the average is taken while the encoder runs; the limits go down and do not come up again. So a step is the average alone.

Decisions:
- **Named for what people read** ("Quality"), typed as what it is (`AutoBitrate`): the plan's switch is "Automatic Quality".
- **All bits are the whole stream's**, not per 60 fps: what a connection carries does not depend on the frame rate, so another one keeps what was learned.
- **What failed stays known, gone is not slow, a still page says nothing, a picture that drags comes back**: the plan's end has why.
- **`paceRemote` is copied into the check** (its rule is StreamServer's own, not a type): 20 lines, with its numbers. Moving it out would touch what other drafts change.

Verified: the check, and its 77 fault tests, each caught. Not: anything outside the model; step 2 (`auto-quality-mac`) runs the rule on the real server.
Untested for Noah: nothing to test. Nothing uses it.

From lie5860's #485: the idea that the running session takes another average, the limits left at the top, down at once and up in small steps, the slowest device decides. Its sensing is not used (the plan says why).
