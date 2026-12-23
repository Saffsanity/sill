# An even picture: frames against the screen's refreshes

Noah, 2026-12-22, on his iPhone Duo over Wi-Fi at 2804×1700 and 120, with the screen asked for 120 Hz (#603,
docs/frame-pace-plan.md): "It looks incredible, definitely smoother but just a little microstuttering", the line dipping to 119
and 118; and then: "Can we work towards making it flawless?"

## Two causes, told apart

A refresh of the device's screen that has no new frame shows the last one again. Two things leave it without one:

1. **The Mac made none.** It skipped a refresh of its own. No device can fill that; only the Mac's side can mend it.
2. **The frame came late.** The Mac's display and the device's screen are two clocks of 120 a second, and over Wi-Fi a frame comes
   a few milliseconds sooner or later than the last. One that lands just after a refresh is shown a refresh late, and the next,
   right behind it, takes the same refresh: one of the two is never shown. How often depends on where the two clocks stand to each
   other, so the same link can look perfect for a while and rough a minute later.

Measured in his Mac's log that night (22:25 to 22:31, the Duo's build with the ask; 240 seconds at the full rate): the Mac skipped
at least 43 refreshes, 0.18 a second, in 39 of the seconds: 42 in the 182 seconds at 2804×1700, 1 in the 58 at the two smaller sizes
(another link and other content too, so the size is a lead, not a finding). The log's one line a second gives the longest gap
alone, so these are floors. In the same time the worst frame of a second came 6 ms later than the usual one (the
middle of 121 reports; 11 ms in one of ten).

iOS's own count of frames shown does not tell either: on the simulator's 60 Hz screen it said "120 shown, 0 dropped" for a
stream of 120 (#603's session), where half can never have been seen.

## What is counted (`FramePace.Evenness`, iOSClient/FrameCushion.swift)

Each second: refreshes that repeated a frame; those of them the Mac skipped, by its stamps on the frames (only the time between two
stamps counts, so the clocks need not agree); the longest a frame stayed on the screen; frames that shared a refresh (never seen).
Only while the frames come at the screen's rate: a film of 30, a blinking caret or a still page repeats refreshes by nature. In
Stats for Nerds ("3 repeated (1 the Mac skipped) · longest 16.7 ms", and the minute's), in the console (`-SillFrameLog 1`), and in
kind 12 for the Mac's log (`repeats`, `macSkips`, `longestMs`, `held`).

With iOS's layer it is worked out from when each frame arrived, taking 4 ms to decode it (`FramePace.ready`, taken, not measured);
with Picture Smoothing it is the screen's own word (`MTLDrawable.presentedTime`).

## The cushion (`FramePace.Cushion`, off; `-SillEvenPicture 1`)

Each frame gets a refresh of its own, in order: the first it can be ready for, or the one after where the frame before has that
one. So one refresh at most is added (8.3 ms at 120), and one frame held at most. It starts empty; the first two frames that come
for one refresh fill it, and from then on a late frame finds its refresh covered. A refresh nothing came for empties it: a still
picture, a stall, 60 a second or a key pressed now and then is never held. Two seconds held without need let it go again.
iOS's layer decodes at once and shows the frame at its time (`presentationTimeStamp` in place of "display immediately"); Sill's
renderer presents it at that time, with three drawables instead of two.

## What it gains and costs, in a model

Tests/checks/frame-pace, printed at every run: two clocks at 120, every phase between them (100 of 20 seconds), a random delay
that gives the 6 ms measured above, decoding in 4 ms. **A model, not a measurement of a device.** Each second:

| | repeated, as now | repeated, even | never shown, as now | even | added |
|---|---|---|---|---|---|
| USB (0.2 ms of delay), nothing skipped | 1.40 | 0.02 | 1.39 | 0.01 | 1.1 ms |
| tonight's Wi-Fi, nothing skipped | 9.36 | 0.11 | 9.36 | 0.08 | 6.0 ms |
| tonight's Wi-Fi, the Mac skips 0.18 | 9.40 | 0.29 | 9.21 | 0.07 | 5.7 ms |
| the same, the clocks 50 millionths apart | 9.46 | 0.29 | 9.27 | 0.07 | 5.7 ms |
| rougher Wi-Fi, 0.4 skipped | 17.97 | 1.58 | 17.55 | 1.12 | 6.0 ms |

So mending the Mac's skips alone would leave 9.36 of 9.40; the cushion alone leaves 0.29, of which the Mac's skips are 0.19; both
together 0.11. As now, the worst phase repeats about 30 a second and the best none.

## The first run on the Duo (2026-12-22, 23:00 to 23:09)

Noah's iPhone Duo, a Debug build with this branch at d5af5d80, 2804×1700 at 120, a test page moving, read from Stats for Nerds:

- With the cushion: shown 103 to 116 against 120 arriving over Wi-Fi, 106 to 120 on the USB cable.
- Without it, on the cable: shown 117 to 121. "Shown is steadier now but still varies from 117-121 and fps arriving is more variable now".

"Repeated", "longest" and "held" were not read out, so only shown and arriving are known.

**The two "shown" are not the same count.** Apple's header says a dropped frame is one "dropped prior to decoding or dropped because a
frame missed its display deadline". Without the cushion every frame is marked to be shown at once and has no deadline to miss, so
one that a newer frame replaced before any refresh is still counted as shown (120 "shown" on the simulator's 60 Hz screen). With
the cushion each has a time, and one that never showed is counted. So 117 to 121 is only what arrived, and says nothing of what
was lost; 103 to 116 may be the first honest count, of losses that are there without the cushion too.

**That the cushion did nothing is supposed, not proved.** It takes 4 ms from a frame's arriving to its being ready. If decoding
2804×1700 and what iOS needs ahead of a refresh take longer, frames miss the refresh they were given and meet the next one there,
as without it. The model with that in it (Tests/checks/frame-pace), frames never shown a second:

| ready in (taken: 4 ms) | link | as now | cushion, 4 ms taken | cushion, the right lead |
|---|---|---|---|---|
| 4 ms | Wi-Fi | 9.2 | 0.06 | 0.06 |
| 6 to 8 ms | Wi-Fi | 10.8 | 1.5 | 0.06 |
| 8 to 10 ms | Wi-Fi | 10.7 | 4.4 | 0.06 |
| 12.5 to 14.5 ms | Wi-Fi | 10.7 | 10.7 | 0.06 |
| 12.5 to 14.5 ms | USB | 5.1 | 5.1 | 0.01 |

The 4 to 17 lost over Wi-Fi fit the fourth line; that is a fit, not a proof. In the model the cushion is never worse than none; on
the Duo that is not known either: iOS's layer may treat a late frame in a way the model does not have.

**Arriving is the Mac's side.** The cushion acts after a frame has arrived. From the Mac's log, seconds with 110 captured or more:

| | seconds | captured a second (standard deviation) | with a gap of 12.5 ms or more | arriving, lowest and highest |
|---|---|---|---|---|
| Wi-Fi, cushion on | 191 | 1.4 | 48 (25%) | 106 to 134 |
| cable, on | 134 | 1.3 | 27 (20%) | 112 to 121 |
| cable, off | 56 | 2.3 | 16 (29%) | 107 to 120 |

The capture itself was less even in the last stretch, which is what he saw arriving.

## The next run on the Duo

`-SillFrameTest even` (a Debug build, no Mac, a minute and a quarter): eleven cases of the same uneven frames, over every moment of
a refresh. For each, on the screen: frames given to the layer, displayed, dropped, and how long after its time a frame showed; the
console has the rest. iOS gives no reason for a drop, only that lateness; for a frame on time it should be about half a refresh, 4.2 ms.

- A as now, B the same with times, so that iOS counts what never showed. **B drops many: the losses are there without the cushion.
  B drops none: the cushion makes them.**
  B drops nearly all: the layer throws away whatever comes late, and a lead too short costs frames that would have shown.
- C, D, E, F the cushion with a lead of 4, 8, 12 and 16 ms. The least that drops none is the right one, and `ready` becomes it.
  None does: the layer does not keep its times, and the cushion is for Sill's renderer alone or for nothing.
- G, H, I Sill's renderer without it, with 4 and with 12: the screen itself says when each was shown, and the decoding time is measured.
- J, K a look at each refresh at what iOS's layer has on the screen, as now and with a lead of 12: a count of its own. Apple's header says
  the layer may not answer; then the line says so.

In a session: `-SillEvenPicture 1 -SillEvenLead 12`. The Mac's log line then has the device's figures once the Mac's side prints `paceWords`.

## Open

- Whether iOS's layer keeps a frame's time on a real 120 Hz screen, what it does with one decoded too late, and the right lead
  (`FramePace.ready`): the run above.
- Stats for Nerds' "shown" without the cushion counts frames that never showed. Which count to put there, the same run says.
- The switch in Settings: a mockup for Noah first. Until then the launch argument alone.
