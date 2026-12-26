**120 fps on an existing headless Retina display (2026-12-17, branch `headless-refresh` from main at 43765e5).**
Sill makes the sole display on a headless Mac at the first client's rate and keeps it between connections. A 60 Hz
display stayed at 60 after a 120 fps viewport arrived or the Frame Rate limit rose. The capture could only run at its
display's refresh rate, so comparing capture rates alone gave neither change a reason to restart it.

- A 120 fps request under the host and encoder limits can restart an unlocked headless Desktop and raise its existing
  60 Hz Retina mode in place. The point size, pixel size and display ID stay the same. The host starts capture at 120
  only after CoreGraphics reports the mode. A refused change is tried once per display. If macOS accepts the new mode
  list but fails to settle at the requested mode, Sill reapplies the old list and keeps the display.
- The display can stay at 120 Hz when capture drops to 60 fps. A 60 fps client joining a 30 Hz headless display keeps
  the existing behavior and streams at 30 fps. The refresh rate of a real display still caps its Desktop capture.

## Verification

The automated checks exercise late ProMotion demand and a raised Frame Rate limit, the 30 Hz case, and a late 120 fps
request to a loopback host using the software encoder. A real headless Mac still needs to confirm the 120 Hz switch
on its sole display. Start the Desktop at 60 fps with a ProMotion device on the local network and Retina selected.
Raise the Frame Rate limit to 120, check the matching display ID in the creation and mode-change lines, then check
that capture starts at 120 fps at the same dimensions. A continuously repainting source can verify the actual
capture cadence from `cap.complete` in the log.

## What Sill's own change after it does differently (2026-12-21, on test-build-071)

- Any lower rate goes up, not 60 to 120 alone: a display made while the Frame Rate was 30 stayed at 30.
- The change is the Virtual Desktop's (`VirtualDesktopSize.RateInPlace`, #568), one loop for both (`driveRate`); half a
  second in and still at the old rate, macOS is asked for the mode by name too, as above.
- One that will not take the rate is given its own back, and is asked again once a device connects after the last one
  left: above, one slow answer (1.5 s) kept it at 60 for as long as it lived.
- A real screen that returns while the rate changes makes it the Virtual Desktop, which then knows the rate it was asked
  for (`askedHz`). A display that says no rate is taken at the rate asked for, as before, not at 60.
- `Scripts/headless-check/live.py` runs it on a loopback host with the said display: `raise` (30 to 60 Hz in place, 344 ms,
  one restart) and `raiseno` (refused: once a session, the display kept). `software120` alone passed before this change too.
- Not tried on a real display.
