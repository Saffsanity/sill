**The iPad's microphone: a voice engine the sound's configuration stopped is started again until the route has settled, and the Mac's log says how each start went (2026-12-25, branch `ipad-microphone` from main at 91f081a).**
Noah, 2026-12-25: "A bug I'm noticing on the iPad is that it won't use the microphone under the setting after I toggled it. It
says this iPad has no microphone to use right now." An iPad mini (iPad14,1, iPadOS 27.3), a Debug build of main; the iPhone Duo's
microphone had worked two hours before.

**What the Mac's log shows.** Six starts between 05:26:36 and 05:27:47, each the same. "is Sill Microphone's input now" is the first
type 1 with a codec, which the device sends once its voice engine has started. In the same second or the next (at most 0.57 s later in
the two starts the counters bound most closely) the Mac counted a second `mic.formats` without a second such line: the same epoch,
which is the device's pause (`unavailable`), sent while it still counted as recording. No packet (`mic.in`) ever came. A seventh start, at 05:35:47, went the same way
within 0.47 s. At each start
after a failed one in the same running Sill the Mac counted three plain offers where a fresh switch sends one: the offers of a device whose last start had failed
(`Hold.why` `.noMicrophone`: free, then not while the engine starts, then free again). So `AudioOutput.onMicrophoneFailed` came after
`onMicrophoneStarted`, and the audio session's `isInputAvailable` was not what said "no microphone".

**The cause.** After a start that worked, one thing leads there but the loss of the media services: `configurationChanged`. The
engine stopped itself (AVAudioEngineConfigurationChange), Sill made another at once, that one did not start, and one failure was the
end (`microphoneFailed`): nothing tried again until the person did something, and then the same happened. (The other way, five
changes in ten seconds, needs five more engines within the half second.) That is read from the code and the counters. Not known:
which step of the second start failed, and why the iPad's configuration changes as voice processing starts. Two reasons for the
failure are in the code, and both are gone now:
1. It was started in the moment of the change, while the input can read 0 Hz and no channels.
2. The notification's hop held the old AVAudioEngine, its voice-processing unit with it, until the new one had started.

**What it does now** (`DeviceMicrophone.Restarts`, AudioOutput).
- A voice engine the change stopped is halted and started again where it is, after 0.1 s; should that fail, a new one is made, the app's
  session kept active, after 0.2, 0.4, 0.8 and 1.6 s: at most five times in ten seconds, as before.
- A start that runs and gives no buffer in 2 s counts as one that failed, twice at most in a row.
- A recording's first start is tried again too, unless iOS refused the session (a call), which is said at once as before.
- While it waits nothing of the Mac's sound is decoded. The background, an interruption, the switch and a lost media service end the wait.
- `player.play()` on an engine the change stopped as it started would have ended Sill with an exception: looked at first now.
- The Mac's log has the device's line (`ClientStats.note`, a paired Mac alone, `DeviceMicrophone.Report`), for each start: "client iPad
  (iPad14,1) says: microphone start 1 runs: the built-in microphone, 1 ch at 48000 Hz (48000 asked), engine 1 ch at 48000 Hz", and for
  one that ended "microphone start 2 ended, trying again: the engine, error -10875; the built-in microphone, …" or "given up". The
  input's kind, never its name. A refused session is said once, not at every look of a call.

**The three hellos in 45 seconds.** 05:27:00: the same running Sill (the switch, which lives in memory and is off at every launch, was
still on 28 ms after the hello), 16 s after the last failed start and with no pause for the background before it; what ended that
connection is not in the log. 05:27:26 and 05:27:44: Sill opened afresh (the switch off, turned on 1.4 to 2 s later), each after the
device had said it was no longer in front. The microphone's start ended no session: each connection outlived its failed start by 7 s
or more, the last by minutes.

**Verified.** `mic-device`: 78 checks (the waits; routes that settle in 0 to 3 s are caught within twice that and 0.4 s, where the rule
before gave up; one that never settles, silent starts, the lines, at most 200 characters). The changed iOS files type-check with the
app's sources, Debug and not, against the iOS 27.1 SDK.
**Not verified.** No app was built and nothing ran on a device or a simulator (Noah was testing; the simulator never opens a
microphone). The mutants were not run: 40, nine new, each pattern matched once by text. No run-all.

**Run afterwards (2026-12-25, with main at ca88bff merged).** The iOS app in Debug and Release; every mutant of `mic-device`,
40 of 40.
