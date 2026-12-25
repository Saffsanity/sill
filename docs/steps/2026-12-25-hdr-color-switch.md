**Changing Color no longer shows the Mac's main screen: another display takes the Virtual Desktop's place (2026-12-25, branch `hdr-color-switch` from `hdr` at f1e914a1f).**

Noah, 2026-12-25, of #652's known defect: "Let's have an agent look into the changing color rebuilding the desktop so the main screen shows for about 3 seconds."

**What happened until now** (Sill.log of 2026-12-25, his iPhone Duo; seconds after Color was changed, SDR to HDR at 03:59:10.731, HDR to SDR at 03:58:59.696):

| SDR to HDR | HDR to SDR | What | The device shows |
|---|---|---|---|
| 0.00 | 0.00 | Color changed | the Virtual Desktop |
| 0.15 | 0.15 | the Desktop's stream started on the main monitor | the Mac's main screen |
| 0.20 | 0.20 | its window moved to that monitor, the display removed | the main screen, the window on it |
| 3.22 | 3.22 | the 3 s between two changes of the displays are over; the new one is being made | the same |
| 3.75 | 3.73 | made (520 and 502 ms), and its window moved back 0.09 s later | the same |
| 3.97 | 3.95 | the stream's first frame from the new display | the Virtual Desktop |

So the main screen showed for 3.8 s. The Mac's own screens: the window came to the main monitor and went again. And the device, shown another shape of
picture, laid itself out anew, so the new display was made at the wrong size (979×550 for 979×612) and changed size two seconds later.

**What happens now.** VirtualDesktopLife answers `.swap` where it answered a removal, while a device shows the display (`StreamCoordinator.swapVirtualDesktop`):
1. The capture stops, so the devices keep the last picture.
2. `SillDisplays.makeInPlace`: a display just like the old one but for HDR, beside it. macOS makes one because an HDR display has a serial of its own already.
3. The windows go from the old one to the new one, once, through Accessibility; Sill waits until the window server shows them off the old one (StageRelease).
4. The new one is the Desktop's stop, the stream starts on it, and only then does the old one go.
5. One line: "Virtual Desktop: Color changed, so an HDR display took its place (id 184, then 185) in 840 ms; 1 window went over. The devices kept the last picture meanwhile."

By the figures above that is a still picture for about 0.8 s (0.52 the make, 0.09 the windows, 0.13 the stream), not measured. No new message, and nothing
changed on the device: a device keeps its last picture whenever no frame comes.

- **Two of Sill's displays at once** is no new thing: since #357 Sill makes one more beside its own when macOS gave it another display's number. That is also
  why the capture stops first: macOS numbers a display by how many are there, so at every other change of Color the new one gets the old one's number, and a stream of either
  would show the other. One more is made then, as ever, about half a second longer.
- **A new display that is no use** (never up, another mode, a number it shares to the end, not offered for streaming, taken by macOS) goes, and the old one is shown again as it was; Color
  asks no more until it is chosen again (`swapEnd`, `HDRPolicy.Seen.staysAsMade`). Until now one that failed was made again without HDR, the main screen showing meanwhile.
- **This Mac locked meanwhile**: the old one stays, and it is asked again after the unlock.
- **However it ends**, what stood still is started again: a display that goes at the wrong moment leaves no frozen picture.
- **The 3 s between two changes** hold between two swaps, and a swap counts as two changes in the minute (ten). Changing Color twice in 3 s: the second waits, on the Virtual Desktop.
- **Shown by no device** the display goes as before, its windows to the main display, as they would have at its wait's end.
- **As it was**: a higher Refresh Rate, and another display's number, still take the display away first (`remakeVirtualDesktop`, `.shares`): the new one would have the old one's identity, which macOS
  makes no second of.

**Can it be done with no second display at all?** Perhaps; not tried. What was measured on 2026-12-22 is less than the comment in HDRPolicy said: macOS's window server took HDR on a live display at
once (room 5.00, and 10.00 as a reference one), and only NSScreen in the very process that made the display went on saying 1.00. No other app was asked and nothing was captured. The comment says so now.

Verified: the five changed files of the host type-check. The checks: `virtual-desktop` about 140,000 (random sessions, 107 of them a swap), `sill-displays` 107, `hdr` 189, `lid-lock` 96, `stage-release` 9,935, `virtual-display-api` 333, `repo-rules` 13 of 13.
Every pattern of every check's mutants that is in a changed file is still there once (563, read as text). NOT verified: nothing was built, no display was made, no gate and no mutant was run.

Mutants to run: `virtual-desktop` SW1 to SW11 and the three "made anew for HDR" ones; `sill-displays` X1 to X14, N4, N12 and W6; `hdr` D3 and D4. The gate `Scripts/desktop-check/hdr.py` (its `toggles` now asks
that the main screen never streams), and `live.py` and `rate.py`, whose removals go through the same code.

For Noah, on a build, under two minutes: the Virtual Desktop on his iPhone, a window or two on it. Settings, Color, HDR. The picture stands still for about a second and goes on, the windows where they were.
Failure: the Mac's main screen shows on the iPhone, or a window is left on a monitor. Then back to SDR, the same.
