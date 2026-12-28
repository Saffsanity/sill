**A check for the order of a recording's end (branch `recording-stop-check` from main at d46c44fd0, #777 merged in; draft PR #789).**

Follows notlikki's #777, the mend for their #776. Their commit is in this branch; the app's code is theirs, but for one
comment here (`StreamRecorder.stop` said "from any thread").

- **The fault, in main.** The light's work goes from main to `sill.net`, then to `sill.recorder`. `stopRecording` sent the
  taps' close to `sill.net` but the stop straight to `sill.recorder`. With `sill.net` busy at that moment the stop came
  first, `RecordingTimeline.begin` then did nothing (`stopped`), and the note said "Nothing was recorded."
- **#777** sends the stop from the block that closes the taps: behind the light, and behind every frame already in line.
  A second Start is refused while the phase is `.finishing`, which lasts until the outcome is back, as before.
- **The end's time** is still the tap's. The light's own moment is read when `sill.net` gets to it, so in this race it is
  after the tap and the movie's end lies before its 0:00. AVAssetWriter was tried with that on a Mac (macOS 27.3; samples
  copied from a system movie, nothing encoded; three pictures before 0:00, or one, with and without a sound track that
  gets nothing): it finishes, and the movie holds the pictures from before the light. A still window gives one
  picture and almost no length (0.002 s). iOS was not tried.
- **The check** (`Tests/checks/recording`): both orders on the timeline, and the app's source read for the way the light
  and the stop take. Nine mutants of the source, `run.sh --mutants wiring`; the first is main's order.

Not tried on a device: the network queue has to be busy in the instant of the light.
