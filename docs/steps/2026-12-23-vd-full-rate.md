**The Virtual Desktop always refreshes at 120 Hz, and the Frame Rate limit takes every second or fourth of its refreshes, evenly (2026-12-23, branch `vd-full-rate` from `test-build-071-fixes` at c66389614; changes #568 and #601).**

Noah, 2026-12-22: "That trade is acceptable to me, work on implementing it. Knowing how hard proper frame capping is, make sure
that this results in rock solid frametimes, framerates and consistency with lowest latency reasonable!"

## Why

A virtual display made at 30 Hz and changed to 120 in place (#568, when the Frame Rate limit changes) is at 120 for macOS, and
window moves are drawn at it, but an app on it (Chrome with a page that moves at 120) goes on drawing at about 30: its display
link keeps the rate the display was made with. Nothing Sill can ask macOS for cures it (the main session's runs: the same mode
selected again, 40 then 31 frames a second; the 120 Hz mode by name, 30 and 23; another size and back, 30). So a display's rate
must not be raised under running apps.

## What changed

- **The display** (`VirtualDesktopSize.rate`, `evenRate`): 120 Hz, for every device, whatever the device asks and the limit says;
  the display of a Mac with no screen too. For a 60 Hz device as well: a viewport carries only the rate asked for, 60 from a 120
  Hz iPhone in Low Power Mode or away, so the Mac cannot tell the two; and a display made at 60 would have to be removed and made
  again (its windows off and back, the main display for 3 s) when a 120 Hz device steps on. The cost is that apps on it may draw
  twice what a 60 Hz device sees. One exception keeps frames even: a stream's rate that does not divide 120 (an iPad's external
  display at 100 or 75 Hz) gets the highest rate under 120 that it does.
- **A chosen Refresh Rate** (Settings › Displays) is the display's, whatever the limit (90 Hz with a limit of 60, which does not
  divide it, is 60). Lowered: in place, as before. Raised: never in place; removed and made again (`RateStep.remake`,
  `remakeVirtualDesktop`), its windows out and back.
- **The cap** (`EvenCap`, pure; `CappedFrames` runs it for the real capture and the test host's): the capture is asked for every
  refresh (`StreamRate.captureInterval`: half a refresh, as #601 found) and one in N is taken (`StreamRate.every`: 2 for 60 of
  120, 4 for 30), when at least N refreshes have passed since the last one taken by the frames' own display times. After a
  still stretch the first change is taken at once. On Sill's own displays alone (below).
- **The Mac's own displays keep their own rate** (Noah, 2026-12-23, about 120 Hz for 60 Hz devices: "This should only be true on the
  virtual display. If a display is 60Hz, 75Hz, etc, the display should run at 75Hz and so should the stream and Sill. Let's not waste
  power unnecessarily"). The stream, the encoder and the capture run at the display's rate as before (75 on a 75 Hz monitor). The first
  form of this branch did raise one thing: with a slower stream on a faster screen of the Mac's own (60 on a MacBook's 120 Hz) the capture
  was asked for all 120 and half were thrown away. Now every refresh is asked for on Sill's own displays only (`sills` in
  `StreamRate.every`, `captureInterval`, `EvenCap`); a display of the Mac's own is asked for just what it was before this branch, at
  every rate (the check compares the two). So 60 on a MacBook's 120 Hz screen, and on a 75 Hz monitor, is not quite even, as before.
- **The last change of a movement**, which the design as briefed lost: a capture sends a frame only when something changed, so a
  frame simply left out would, when it is the last one, leave the device on an old picture for good. The newest frame left out is
  held, and goes out at its slot if nothing newer has come half a refresh past it. It fills the slot when the slot's own refresh
  was missed or came late, too, so the frames sent keep their distance.
- **An app beside the slots** (found in the main session's m1 of 2026-12-23: 776 of 870 frames held in the 30 fps stretch while that display's capture
  gave 60 a second): an app that draws at the stream's own rate and slips one refresh early drew beside every slot from then on, and
  each of its frames waited (up to 12.5 ms at 60) until it stood still. After two held in a row the slots now move to it; once a second at most.
- **What the device is told**: the running stream's rate with every settings message (kind 16, `RunningStream.fps`), sent to each
  device as soon as a stream starts at another rate (`status.onChange`, `publishSettings`); kind 58, once a second to a device that shows
  Stats for Nerds, adds what holds it (`heldBy`) and the display's own rate (`displayHz`). Nothing new on the wire.
- The stats line: `cap.complete` (taken), `cap.leftOut`, `cap.held`, `cap.gap` (average/longest, ms). The capture line: "@60 fps …
  asked every 4.2 ms of a 120 Hz display, one refresh in 2 taken (every 16.7 ms)".
- The encoder is made for the stream's rate as before. The stage (a window on Sill's own display) is still made at the stream's
  rate and made again when that changes, which gives its app the new rate.
- Words: Refresh Rate's first choice is "Automatic" (it was "Match the device", which the display no longer does), and the
  footnote under it says so. No new switch.

## Verified

- `Tests/checks/even-cap` (new, 62 checks, 25 mutants): 60, 30 and 24 on 120 Hz, 30 on 60, 119.88 and 59.94 Hz, ten minutes each: exactly every
  Nth refresh, 60 or 30 in every second, no drift on a display at 120.3 Hz called 120; missed and late refreshes; the last change of a
  movement sent within its slot and half a refresh; about 3,000 random lives.
- `Tests/checks/stream-rate` (100, 33 mutants), `virtual-desktop` (135,126).
- `CappedFrames` itself on a real queue and timer (a stand-alone program, 2026-12-23 00:18, this Mac at a load of 15), a 120 Hz source stamped
  as a display's, 6 s each: 60 fps: every second refresh, sent 16.67 ms apart at the median, 16.61 to 16.72 from the 1st to the 99th
  hundredth, 16.74 at most; 30 fps: every fourth, 33.33, 33.26 to 33.41, 35.18 at most; a movement that ends between two slots: its last
  picture sent 12.6 ms after it was shown at 60 (12.7 to 29.3 at 30).
- Queued at this writing (next/vd-full-rate/job.zsh, not run yet at 2026-12-23 02:10): the build, `Scripts/desktop-check/even.py` (with a 75 Hz monitor
  and the Virtual Desktop stepped between, and the limit on a 120 Hz screen), `rate.py`, `full-rate.py`, `live.py`, `apps.py`,
  `main_display.py`, `start.py`, `Scripts/away-rate-check/live.py`, `Scripts/headless-check/live.py`, run-all and the mutants of `virtual-desktop`.

- On a real 120 Hz virtual display with the hardware encoder, by the main session (2026-12-23, two runs of 130 s, before the slots moved to an
  app beside them; next/vd-full-rate/judge.py): run 2: 59 to 61 taken in each of 60 s at 60, 30 in each of 29 s at 30, 16.7/16.7 and 33.3/33.3 ms
  (average/longest) in every one. Run 1: the same but for one second of 89 (16.9/33.3) while the display's own capture gave 60 a second. That
  dip (10 to 30 s now and then, in every tree) is not explained. Frames encoded fell under those taken (42 of 60): the encoder's slow
  state, fixed on the main session's branch encoder-ready-rate, not here.

## Not verified

- The slots moved to an app beside them, on a real display.
- That an app draws at the new rate on a display made again for a higher one, and what a display lowered in place does to one.
- A Mac with no screen whose display macOS brings up slower than 120 is still raised in place (it is the only display and cannot be
  made again): an app already on it may keep the old rate.
