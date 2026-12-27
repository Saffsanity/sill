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

**An offer that came too soon**, found by the gate `removed`: a device answers the first window list with its offer, once, and the Mac threw it away
while the session was not taken in yet (Sill just opened, its main thread busy). `EarlyMessages` keeps it for the session, for the camera and the
microphone both.
**The switch turned while an app watches** changed nothing until the device turned: a VTPixelTransferSession keeps its first scaling mode while the sizes
stay (`camera-picture` found it); `CameraFit` makes one for each way of fitting.

**The log says it next time**, one line for each use: `CameraWatch` and `MicrophoneWatch`, from the device to the app, naming the first step that gives
nothing. Settings, the menu and the device's rows say what a person can do, and so do Sill Camera's words, on two lines.

**Sill refused as unchecked** (2026-12-23, his Mac, build 3047): macOS 27.3's CoreMediaIO passes Sill on to Sill Camera with an empty audit
token, and the look ended there. The main session's repair of the same night (6409c4fd9) is here as a rule of its own, `CameraFeedPolicy.named` and
`token`, with its check: an empty token or none leaves the life of the client's pid as it connected; a token of another process leaves nobody. Its second
net, the life the pid has as the client asks, is left out: it would answer for whoever has the pid by then. docs/camera-plan.md §23.4.

**The back camera "mirrored"** (2026-12-23, Noah in Photo Booth: "the back camera is flipped vertically", then "Sorry I meant horizontally, its
mirrored"). Nothing changed, and not yet settled. Read from the sensor to the app: one place in Sill can mirror a picture, `isVideoMirrored` in
`CameraCapture`, off for every camera; everything after it is the same for the front and the back, and the Mac's half is held by `camera-picture` (the
recorded pictures' numbers read from left to right at the app's side; left stays left however it is fitted). If Photo Booth shows every camera
mirrored, a face looks right in it and text wrong, with either camera; Apple documents none of this for Photo Booth, FaceTime or QuickTime Player beyond
Photo Booth's Edit › Flip Photo and Auto Flip New Items. What settles it: the same page of text held up to the Mac's own camera in the same window.

Decided here, for Noah to confirm:
- An upright picture is cropped to fill the wide frame, as with Continuity Camera; Crop an upright picture to fill the frame (Settings › Streaming,
  on) turns it off: the whole picture with black at its sides. Never turned on its side.
- Sill Camera's words are never drawn mirrored: everyone but the person's own preview sees them as they are.
- 30 recordings a minute before the Mac refuses a device's microphone for a minute.

Learned: a stand-in that ends where Sill hands something over proves nothing past it. Both faults sat in the last step before Apple's framework, in code
that only a person's own try had ever run. `SILL_TEST_CAMERA=app` and `SILL_TEST_MIC_ENGINE` stand there now.

Verified on 2026-12-22 (loopback, software decoder, synthetic hosts; no camera, microphone, extension or driver). At a6f169654: the release build; the gate
`seen` 9 of 9, against 1 of 9 with the fault put back (0 pictures, 178 words; now 351 and 3); the gate `engine` 16 of 16, against 0 of 16 (6 recordings and
the refusal; now 1); Scripts/mic-check/live.py all 52 of 52; Scripts/camera-check/live.py all 62 of 72, of which seven are answered in the commit
after it (H3's names and H12's first list were the gate's own, H6 the offer that came too soon) and three are H11's, whose stand-in has
never held (docs/steps/2026-11-18-camera.md): the relay's own socket holds two seconds of the uplink that the stand-in device cannot see. The checks
camera-picture (750), camera-feed (378), camera-app (4,882), camera-host (205) after that commit; camera, mic-feed, mic-host, microphone,
mic-device, mic-setup, away-quality and repo-rules before it. The previews and Sill Camera's words, looked at.

Untested, for Noah: CoreMediaIO between the two processes and AVAudioEngine started again on the feed; two minutes in Photo Booth and QuickTime Player
(docs/camera-plan.md §24.5, docs/microphone-plan.md §16.5).
