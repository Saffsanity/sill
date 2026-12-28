**The device's own screen follows the pictures that arrive, and is at its full rate for any touch (2026-12-27, branch `screen-follows-picture` from main at 8a56543).**

Noah read "Screen 120 Hz (asked for 120)" beside "Mac at 90" in Stats for Nerds as the Mac's display. It was the Duo's own. Told so: "The Duo's screen should drop to 90 yes to match the refresh rate to the
fps"; then "we can drop the refresh to 10Hz when the phone is showing 1-10fps right? Save battery", "Can we ideally constantly ramp refresh rate up and down? … basically describing promotion", and "Ramp the app up to a
higher refresh rate (120Hz) for user interactions always!" The rate choices, 40 and 80, are #635's.

- **The rule** is `FramePace.Follow` (pure), what `FramePace.Motion` and `Hand` were. FrameClock runs it: one `apply()` for the ask, its pause and ScreenPace's word. docs/frame-pacing-plan.md,
  "The screen after the pictures", has the table, the arithmetic and what is not known.
- **At rest nothing is asked, not 10**: a new range counts from a display link's next tick on (Apple's page), up to 100 ms away at 10. iOS goes to 10 by itself.
- **A touch is 120 over any stream.** Until now it was the stream's rate, 60 at the least (2026-12-23). `FullRate` asked 120 for a finger already; keys, moves, a mouse and a controller did not.
- **ScreenPace** keeps what each asks and tells the styles round the camera when the fastest of them changes, or a style would have stayed at a finger's 120 over a picture at 60.
- **A coast's steps** are as many as before (`FramePace.coast`), as each is a picture of its own on the Mac.
- **The words**: each screen is named as whose it is. The Mac's display's rate is kind 58's `displayHz`, which every Mac that says `heldBy` sends: nothing new on the wire.

Found on the way: a film on a Virtual Desktop at 80 Hz is uneven as the Mac shows it, and even again on a device whose screen runs at the film's own rate with Even Motion on (the `frame-pace` check's model). Apple's
page has no 80 for an iPad Pro.

Checks: `frame-pace` (a stand-in display link plays films, touches, clumps and 400 mixes), `full-rate`, `stats-for-nerds`, `hdr`. The pull request says what ran. No device has run it.
