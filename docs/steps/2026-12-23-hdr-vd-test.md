**The HDR test build's tree with the Virtual Desktop at the device's own rate (2026-12-23, branch `hdr-vd-test`: `hdr-test-build` at 84a75a2e0 with `vd-full-rate` at 79e5203e2 merged in).**

Not to merge: a tree for Noah's builds. `hdr-trial`, `vd-full-rate` and `frame-pacing` go their own ways, each with its own step file.
The Mac's side also wants `encoder-ready-rate`.

How the two go together:
- **The display** is made once with both: HDR from its first settings (HDRPolicy.displayHDR), at the fastest connected screen's rate
  (VirtualDesktopSize.rate). A higher rate makes it again, as an HDR one if it should be; a lower one in place keeps it HDR
  (VirtualDisplay keeps `hdr` for its life and builds every later list of modes with it).
- **The cap** (EvenCap, CappedFrames) counts by a frame's display time and holds a 10-bit frame as any other: in WindowCapture the
  capture's settings are HDR's and its interval and buffers the cap's; the test pattern is turned into 10 bits before the cap.
- **The notice** (HDRPolicy.Pace) goes by the stream's rate and the frames the encoder skipped, never by those the cap left out, so a
  limit of 60 on a 120 Hz display says nothing. Its button "at 60 fps" now lowers the stream alone, the display staying as it is.

Verified: both apps and the CLI typecheck; the checks of both sides (below). `Scripts/desktop-check/hdr.py` has a run for the two
together (`capped`: an HDR display for a 60 Hz device, limit 30, every second 10-bit frame, evenly) and says each display's rate.
