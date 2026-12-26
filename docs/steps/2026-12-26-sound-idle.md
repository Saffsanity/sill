**Sill for Mac stops capturing the Mac's sound while no connected device can hear it (2026-12-26, branch `sound-idle` from main at 8ac07f8).**

Noah's rule of 2026-12-23: the code is optimized for battery. Found by reading on 2026-12-26 while looking at `coreaudiod`: with Send
Audio on and every device muted, or away from Sill, the Mac's sound was still captured, 50 buffers a second, and thrown away. Only the
encoding stopped.

- The rule is `AudioIdle` (new, pure): who hears the sound (`heard`, which StreamServer asks), a grace of 5 s, and when to look again.
  `StreamCoordinator.audioKey` asks it, so the stop and the start are `AudioPipeline.follow`'s like every other, with
  `AudioSourceRule`'s retry. Nothing on the wire changed. docs/audio-plan.md, "Nobody hears it: the capture stops", has the whole of it.
- 5 s: long enough for a mute by mistake, or a look at a message, to cost nothing.
- Not chosen: keeping the capture but asking for fewer buffers. ScreenCaptureKit has no such setting for sound.
- Beside the branch `sound-hang` (#716, issue #706: a sound start that macOS never answers holds the picture's): each longer mute is
  now one more start. With #716 merged, a start left without an answer leaves the sound off until a device connects, so unmuting does
  not ask again; this branch is best merged after it. The two merge without a conflict; `Tests/checks/audio-idle/main.swift` then needs
  `leftOff: false` in its calls of `AudioSourceRule.decide` and `retryIn`.
- Found on the way: the sound and pacing harnesses (Scripts/audio, Scripts/pacing) did not build on main since native touch (#682):
  StreamServer reads `NativeTouchSettings`. Their lists name NativeTouchPolicy, TouchscreenReports and CaptureScale now, and AudioIdle.
  That mend is branch `harness-lists`' (#735), merged here the same day; only AudioIdle's lines are this branch's.

- The review of 2026-12-26: the server told whether anyone hears the sound before it told how many play it. When the last device left
  while muted, "nobody is left" counts as heard, so for a moment the coordinator had a listener and a sound that is heard, and could
  start a capture for a device that had just gone. The count goes first now, and `audio-idle` holds the order (32 checks, 18 mutants).

Verified (2026-12-26): `audio-idle`, 31 checks, 17 of 17 mutants; `Scripts/quiet-check/run.sh` on the release build, 43 gates, none
failed (cases 3 and 4 are this branch's). Unmuted after the capture had stopped, the first packet came 13, 14, 13, 15 and 12 ms after
the device said so, with the test tone, whose start takes no time; unmuted within the grace, 11 ms. macOS's own start, from the log of
one Mac: 0.15 s in the middle of 178, 0.48 s at most.
Not verified: a real capture stopping and starting this way (no test captures a Mac's sound), what it saves in power, and a real
device's own part of the wait. In four days of that Mac's log nobody heard the sound in 27 of 46,037 seconds of it, so there it would
have saved next to nothing: it is for a device kept muted.
