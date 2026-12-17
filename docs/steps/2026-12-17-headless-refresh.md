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
