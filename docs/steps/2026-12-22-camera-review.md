**Sill Camera shows the device's picture, and Sill Microphone stays on: what Noah's first try of both found (2026-12-22, branch `camera-review` from `test-build-071` at 2eb97483 with #580, #586 and #587 merged in, pull request #602).**

His words, from a real iPhone Duo and Sill for Mac 0.7.1 (2721): "Sill Camera didn't work in photo booth, showed backwards text. Please review." and
"Neither does Microphone it seems". Two causes on one evening, both on the Mac, both proven from the Mac's own logs and Apple's functions; the device
did as it was told in each. In full: docs/camera-plan.md §24, docs/microphone-plan.md §16.

**The camera.** Sill Camera could never show a device's picture, in any app. It described every picture of a size as it had described the first one,
which is always its own words; CoreMedia takes a picture only with a description of its own colour tags, refused each (-12743), and nothing said so.
The "4 fps" of the log were the last second of a camera that had run at 30, repeated for good after it stopped; the -50 was an app holding the camera's
settings to itself for a moment. Fixed in `CameraSamples`, used on both sides of the feed; `CameraFeedEngine` is Sill Camera without CoreMediaIO, so the
code between a device and an app runs in a check and in a test host for the first time.
**The microphone.** The engine that plays into Sill Microphone says once, 0.1 s after its start, that its configuration changed: its own move from the
Mac's output to the feed. Sill read that as "Sill Microphone is gone", then as "it is back", and the iPhone began a new recording each time, five a second.
The Mac's guard then refused it, and every minute anew, because the offer after the refusal was judged by the recordings before it. Now
`MicrophoneFeedPolicy` answers the engine, the guard forgets as time passes, and it stands at 30 recordings a minute, not six (a person who glances at
other apps reached six). #586's guard on the device's own engine neither cured nor hid this; `DeviceMicrophone.Starts` is the device's guard on the Mac's
word, for every Mac without this.

**The log says it next time**, one line for each use: `CameraWatch` and `MicrophoneWatch`, from the device to the app, naming the first step that gives
nothing. Settings, the menu and the device's rows say what a person can do, and so do Sill Camera's words, on two lines.

Decided here, for Noah to confirm:
- An upright picture is cropped to fill the wide frame, as with Continuity Camera; Crop an upright picture to fill the frame (Settings › Streaming,
  on) turns it off: the whole picture with black at its sides. Never turned on its side.
- Sill Camera's words are never drawn mirrored: everyone but the person's own preview sees them as they are.
- 30 recordings a minute before the Mac refuses a device's microphone for a minute.

Learned: a stand-in that ends where Sill hands something over proves nothing past it. Both faults sat in the last step before Apple's framework, in code
that only a person's own try had ever run. `SILL_TEST_CAMERA=app` and `SILL_TEST_MIC_ENGINE` stand there now.

@@VERIFIED@@

Untested, for Noah: CoreMediaIO between the two processes and AVAudioEngine started again on the feed; two minutes in Photo Booth and QuickTime Player
(docs/camera-plan.md §24.5, docs/microphone-plan.md §16.5).
