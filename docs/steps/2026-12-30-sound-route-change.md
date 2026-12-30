**Headphones that come or go no longer end Sill, and the Mac's sound comes back by itself (2026-12-30, branch `sound-route-change` from main at 6861903).**
Found by reading, not reported by anybody: two ends of one moment, the sound's engine started while the output is changing.

**The crash.** `AudioOutput.swift`, `SoundEngine.start()`: `engine.start()`, then `player.play()`, on the queue `sill.audio`. A change
of the output drops the engine (`configurationChanged`) and the sound's next packet, 10 to 20 ms later, starts another while the route
is still moving. `play()` cannot say that it could not start: it raises an exception, which Swift cannot catch. Read in iOS 27.1's own
AVFAudio (`AVAudioPlayerNodeImpl::StartImpl`): `play()` is `playAndReturnError:` with no place for the error, and with none it raises
"player did not see an IO cycle." when the engine runs and the output gives no cycle while it waits. With a place for the error it
returns one. That call, `playAudio()` in Swift, is new in iOS 27 and macOS 27.
- What the hunt had taken for the crash is not one on iOS 27: `play()` on an engine that has stopped plays nothing and says nothing
  (tried on macOS 27.3; the same words are in iOS 27.1). So the look at `engine.isRunning` that the microphone's start had since 12-25
  would not have been enough, for it or for the sound.
- `PlayerStart` (SillAudio) is now the one place that starts a player, three in `AudioOutput` and two in the Mac's `SillMicrophoneFeed`:
  `playAudio()` from iOS 27 and macOS 27, a look at the engine and `play()` before.

**The silence.** A start that failed set `activationBlocked`, and only Sill in front again, Mute off, an interruption's end or the microphone's
start took that back. A route that needs 0.3 s, or a call that iOS never called an interruption of this session, was the end of the
sound, with Send Audio on and Mute off in Settings. Now it is tried again (`SoundTries`): after 0.1, 0.2, 0.4, 0.8 and 1.6 s, then every 15 s,
the microphone's own numbers. A wait only lifts the block and the next packet makes the start, so nothing runs while the Mac is quiet,
Mute is on or Sill is away. An interruption that stands is never tried against, as before.

One pull request, not two: without the second part the first turns a crash into a sound that is gone for good.

**Cost.** In a call that refuses the sound, one start every 15 s, while the Mac plays. Otherwise nothing.

**Verified.** `player-start`: 15 checks with a real AVAudioEngine that renders into memory; with main's `play()` the same check ends in the
exception. `sound-tries`: 17 checks, a device on a simulated clock (a route that settles in up to 3 s, calls of 20 s to an hour).
**Not verified.** Nothing ran on a device, and nobody has seen this crash: the exception for a stalled output was read, not brought about
(the check raises it with a player connected to nothing, which leaves by the same way). On iOS 17 to 26 `playAudio()` does not exist: a
stalled output in that instant can still end Sill there. That iOS refuses the sound in every call is not known.
