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
