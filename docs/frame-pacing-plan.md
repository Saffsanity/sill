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

With iOS's layer it is worked out from when each frame arrived and how long decoding takes (measured with Even Motion on, else 4 ms
taken); with Picture Smoothing it is the screen's own word (`MTLDrawable.presentedTime`).

## Even Motion (`FramePace.Cushion`, on by default)

Noah, 2026-12-22, after trying it at 16 ms on his Duo: "The microstutter is so close to gone"; "Delay doesn't bother me right now. Build
it as a switch that is on by default". Settings, Picture and Display, under Picture Smoothing, only on a screen faster than 60 Hz;
each device its own, never sent (`EvenMotion`, key `Sill.evenMotion`). The words are his: "Even Motion", "Better paced frametimes.
Slightly more delay. Avoids stutter. Recommended on." (2026-12-23; until then "… at 120 fps", but it works at 60 and 30 too)

Each frame gets a refresh of its own, in order: the first it can be ready for, or the one after where the frame before has that
one. So one frame is held at most, one refresh at most (8.3 ms at 120). It starts empty; the first two frames that come for one
refresh fill it, and from then on a late frame finds its refresh covered. A refresh nothing came for empties it: a still
picture, a stall or a key pressed now and then is never held. It acts on every screen faster than 60 Hz, whatever the stream's
rate (below). Until this evening it also let go after two seconds held without need; no more: that cost a frame never
shown each time, and in the model without it 0.03 a second are never shown over his Wi-Fi in place of 0.08, for 0.75 ms.

iOS's layer decodes at once and shows the frame at its time (`presentationTimeStamp` in place of "display immediately"). Sill's
renderer (Picture Smoothing) keeps the decoded frame and draws it when its time comes.

### The lead: how long before its refresh a frame must have come (`FramePace.Lead`)

**This device's own time to decode a frame of this stream, and half a refresh more, up to the next half refresh**; three refreshes at
most, two before anything is measured. On the Duo at 2804×1700, decoding in 11.3 to 11.5 ms, that is 16.7 ms: 16 lost none of 482, 12 lost 7.
Why half a refresh: a frame's time is set half a refresh before the one it is for, so that a clock a little off still takes the
right one; by then it must be decoded. The rounding up is room for a frame that takes longer.

- With Picture Smoothing each second's frames say how long decoding took.
- iOS's layer says nothing of it, so at a keyframe of a new size a second decoder, made as Picture Smoothing's is, decodes the next
  24 frames too (a fifth of a second), shows none, and goes (`DecodeTimer`). The quicker quarter of its times counts, as it shares
  the hardware with the layer. Again at the next keyframe once the device got warmer or cooler, or after half a minute.
- Between two of those iOS's count stands in: 6 frames lost in 4 seconds that had a refresh of their own raise it by half a refresh,
  twice at most, until the size or the warmth changes.
- A longer time counts at once, a shorter one only 1 ms under and for three readings, as each change costs a refresh.

`-SillEvenLead <ms>` takes a fixed one instead, in every build.

## What it gains and costs, in a model

Tests/checks/frame-pace, printed at every run: two clocks at 120, every phase between them (100 of 20 seconds), a random delay
that gives the 6 ms measured above, decoding in 4 ms. **A model, not a measurement of a device.** Each second:

| | repeated, as now | repeated, even | never shown, as now | even | added |
|---|---|---|---|---|---|
| USB (0.2 ms of delay), nothing skipped | 1.40 | 0.01 | 1.39 | 0.00 | 1.4 ms |
| tonight's Wi-Fi, nothing skipped | 9.36 | 0.08 | 9.36 | 0.03 | 6.8 ms |
| tonight's Wi-Fi, the Mac skips 0.18 | 9.40 | 0.26 | 9.21 | 0.04 | 6.0 ms |
| the same, the clocks 50 millionths apart | 9.46 | 0.26 | 9.27 | 0.03 | 6.0 ms |
| rougher Wi-Fi, 0.4 skipped | 17.97 | 1.58 | 17.55 | 1.12 | 6.0 ms |

So mending the Mac's skips alone would leave 9.36 of 9.40; the cushion alone leaves 0.26, of which the Mac's skips are 0.19; both
together 0.08. As now, the worst phase repeats about 30 a second and the best none.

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

The 4 to 17 lost over Wi-Fi fit the fourth line; that is a fit, not a proof. The frame test below settled it: 4 ms is too short.

**Arriving is the Mac's side.** The cushion acts after a frame has arrived. From the Mac's log, seconds with 110 captured or more:

| | seconds | captured a second (standard deviation) | with a gap of 12.5 ms or more | arriving, lowest and highest |
|---|---|---|---|---|
| Wi-Fi, cushion on | 191 | 1.4 | 48 (25%) | 106 to 134 |
| cable, on | 134 | 1.3 | 27 (20%) | 112 to 121 |
| cable, off | 56 | 2.3 | 16 (29%) | 107 to 120 |

The capture itself was less even in the last stretch, which is what he saw arriving.

## The frame test on the Duo (2026-12-22, his iPhone19,4, iOS 27.3.1, 120 Hz, thermal nominal, Low Power Mode off)

`-SillFrameTest even`: the same uneven frames eleven ways, 2804×1700 at 120, four seconds each, over every moment of a refresh.

| | | displayed (iOS's count, or the screen's) | dropped | |
|---|---|---|---|---|
| A | iOS's layer, no times (as it was) | 482 of 482 | 0 | |
| B | the same with times | 436 of 482 | 46 | |
| C | a lead of 4 ms | 448 of 482 | 34 | |
| D | 8 ms | 453 of 482 | 29 | |
| E | 12 ms | 475 of 482 | 7 | |
| F | 16 ms | 482 of 482 | 0 | |
| G | Sill's renderer, two drawables | 240 of 480 | 240 | decoded in 11.3 ms |
| H | with 4 ms, three | 321 of 480 | 159 | 30 repeated, 11.5 ms |
| I | with 12 ms, three | 361 of 480 | 120 | 121 repeated, 11.5 ms |
| J | A looked at, each refresh | 482 of 482 | 0 | 437 new pictures in 483 refreshes |
| K | E's lead, looked at | 479 of 482 | 3 | 477 new pictures in 483 |

What it says:

- **A count without times is not a count.** A says nothing was lost, a look at each refresh (J) finds 437 pictures, and B, the same
  frames with times, 436. So about one in eleven of these frames was never seen, and iOS says so only where a frame has a time.
  **Every frame has one now**, Even Motion on or off, while the screen's refreshes are known; it shows as soon as before (B and J have
  the same number of pictures). Stats for Nerds' "shown" and "dropped" are then true in both, and "shown" is never more than the
  screen's refreshes: 121 on a screen of 120 was two readings a little more than a second apart.
- **iOS's layer keeps its times** on this screen: F lost none.
- **The lead** follows (above). In the model of the check, which plays these same frames, each ready 11.5 to 14.5 ms after it came: 43.4,
  43.4, 37.9, 3.2 and 0.0 lost where the Duo lost 46, 34, 29, 7 and 0; by the rule none, whatever the phase. From arriving to the
  screen 24.1 ms on average there, 17.2 without.
- **Sill's renderer showed half the frames, and three quarters with three drawables**, exactly, whatever the lead. A drawable is out
  about four refreshes (drawn, waiting, shown, given back), so two of them carry 60 a second and three 90. That is reasoned from the two
  numbers. So the renderer has three on a fast screen now, not two, and a frame waits for its time decoded, before it takes a
  drawable, not in one. Whether that makes 120 only the Duo can say (E and F of the next run).

In a session after it (2804×1700 at 120, a lead of 16): "The microstutter is so close to gone. The only thing is the framerate is
varying from 119-121 same with shown", and "I can see it hitch for a frame though", while the Mac's log had a refresh the Mac itself
skipped about every 4 s. Those no device can fill.

## A session with the switch (2026-12-23)

Noah, streaming to the same Duo with the build of 8ad7cfb37 (the switch, the measured lead): "Even motion works great on and off". No
numbers were taken from that session, and it was before the screen's rate below, which has not run on a device.

## The next run on the Duo

`-SillFrameTest motion` (a Debug build, no Mac, under a minute): A without Even Motion, B with it, C with it and looked at, by iOS's
layer; D, E and F Sill's renderer without it with two drawables and with three, and with it; G and H the cover's size without and
with it. B, C and H say the lead they came to and the decoding time measured.

- Right: B, C and H drop none, B's lead about 16.7 ms from about 11.4. Wrong: B's lead is 20.8 or more (the second decoder slows
  itself down, and the rule must allow for it), or B drops some.
- E and F near 480 of 480: the renderer keeps up. F at 361 again: a drawable is out longer than thought, and Picture Smoothing is a
  picture of 90 at most.

## The screen at the stream's rate (2026-12-23)

Noah: "If a display is 60Hz, 75Hz, etc, the display should run at 75Hz and so should the stream and Sill. Let's not waste power
unnecessarily". Before, the device asked its screen for 120 for every stream of more than 60, and for nothing at 60 and less.

**The rule** (`FramePace.ask`): the slowest rate the screen has that shows each frame of the stream for as many refreshes as the next;
where it has none, its fastest. While the person touches or moves something, and for a second after, never less than 60.

| The stream | asked at rest | while the hand moves | as before |
|---|---|---|---|
| 120 | 120 | 120 | 120 |
| 75, 90 (a choice since 2026-12-24, below), 100, any other over 60 | 120 | 120 | 120 |
| 60 | 60 | 60 | nothing asked (an iPhone gives 60) |
| 30 | 30 | 60 | nothing asked |
| 24 | 24 | 120 | nothing asked |

The rates: Apple's table ("Optimizing iPhone and iPad apps to support ProMotion displays"): 120, 80, 60, 48, 40, 30, 24 and some slower on
an iPhone; 120, 60, 40, 30, 24 on an iPad. A display link's range is a hint, and iOS gives "the closest refresh rate possible".
So no screen has 75. The stream's rate is the Mac's own word (`stream.fps` in its settings, kind 16), sent again whenever it changes.

**75, by evenness first, then by power.** In the model of Tests/checks/frame-pace (the Wi-Fi and the decoding of Noah's Duo, 40 phases
of 20 s; **not measured on a device**), with Even Motion where not said, a second:

| | never shown | a refresh too long | longest | arriving to shown |
|---|---|---|---|---|
| 60 on 60, without | 3.00 | 2.84 | 33.3 ms | 21.3 ms |
| 60 on 60 | 0.00 | 0.01 | 33.3 ms | 33.0 ms |
| 60 on 120 | 0.00 | 0.03 | 25.0 ms | 27.2 ms |
| 75 on 60 | 14.94 | 0.00 | 16.7 ms | 41.6 ms |
| 75 on 80 | 0.06 | 4.81 | 25.0 ms | 30.7 ms |
| 75 on 120 | 0.00 | 0.00 | 16.7 ms | 26.9 ms |
| 30 on 30 | 0.00 | 0.01 | 66.7 ms | 40.4 ms |
| 30 on 60 | 0.00 | 0.01 | 50.0 ms | 31.6 ms |
| 120 on 120 | 0.03 | 0.04 | 16.7 ms | 27.5 ms |

On 120 the frames of 75 take one and two refreshes in turn (8.3 and 16.7 ms); on 80 one refresh each, but five times a second one
takes two, the hitch he sees. On 60 fifteen a second are never seen. So 120. For 60 and 30 their own rate is as even as 120 and costs
6 to 13 ms of delay. What a rate saves in battery is not measured: nothing public says, and a simulator cannot.

**90, a choice of Frame Rate since 2026-12-24** (Noah: "Add a new PR, 90 fps option"; a step for a Mac whose encoder does not hold
120). By Apple's table no iPhone or iPad screen has 90, and 120 is no whole number of times 90. In the same model, a second:

| | never shown | a refresh too long | longest | arriving to shown |
|---|---|---|---|---|
| 90 on 60 | 29.93 | 0.00 | 16.7 ms | 41.6 ms |
| 90 on 80 | 9.94 | 0.00 | 12.5 ms | 35.2 ms |
| 90 on 120, without | 1.24 | 0.13 | 25.0 ms | 17.2 ms |
| 90 on 120 | 0.00 | 0.00 | 16.7 ms | 27.1 ms |

So the screen is asked for 120, as for any rate over 60, and Even Motion gives three frames every four refreshes: 8.3, 8.3 and 16.7 ms
in turn, in that steady rhythm and with every frame seen. That is as even as such a screen can show 90, and not as even as 60 (each frame two
refreshes) or a 120 that is held. The Virtual Desktop itself refreshes at 90 then, and each of its frames is sent (Noah, 2026-12-27, offered it at 120 with
three of every four sent: "3 of every 4 frames is inconsistent"). The third frame's second refresh is its share, not a repeat (`Evenness.share`): Stats for Nerds
would else have counted 30 repeated a second for a perfect picture. The screen draws no less power than at 120; the Mac's encoder
has a quarter less to do.

**The touches.** UIKit hands them over once a refresh. Over 60 nothing changes: the ask is 120, at rest and under the hand, so the 114
a second to the Mac stay and there is nothing to switch. At 60 they come 60 a second, as they did before. Only for a stream of 30 or less
does the hand's rate differ, and it changes at the gesture's start and a second after its end, never during it.

**What the change costs.** Up, nothing. Down from 60 to 30 the frame on the screen can be for a refresh there no longer is, so about every
second time one frame stays one refresh of 60 longer (0.3 a second in the model with a gesture every 1.8 s), once, after the hand has gone. None is lost.

**Even Motion at each rate.** Its lead is time, not refreshes: the frame's time is set half a refresh of 120 before its refresh
(`FramePace.slot`), so the lead stays 16.7 ms on the Duo at 120, 75, 60 and 30, where half a refresh of 60 would have made it 25. A
stream slower than the screen is held to its own rhythm (`Cushion`'s `period`): 60 on 120 two refreshes each. A frame is still
held one refresh at most, now 16.7 ms at 60 and 33.3 at 30. "Repeated" is what goes beyond each frame's share, and "shown" is
capped at the screen's refreshes, in a second with a change the faster ones.

**On the Duo:** `-SillFrameTest rates` (a Debug build, no Mac, a little over a minute, a photo at "Done"): A 60 with the screen asked for
120, B 60 as before (without Even Motion), C 60 by the rule, D the same with the hand's 120 in between; E 75 by the rule (120), F asked for
80, G asked for 75; H 30, I 30 with the hand's 60 in between; J 120;
K 90 by the rule (120), L the same without Even Motion, M asked for 90.
- Right: C as few dropped and repeated as A, and "screen 60 Hz"; E none repeated, longest 16.7; J as `motion`'s B.
- F and G decide 75: G says what iOS gives for 75. If it says "screen 75 Hz" with nothing repeated, 75 belongs in `FramePace.slower`.
- K none dropped, none repeated, longest 16.7 ms; M says what iOS gives for 90: "screen 90 Hz" with nothing repeated would put 90
  in `FramePace.slower`.
- Wrong: C drops where A does not (the lead is too short at 60), or I repeats more than about one a gesture.

## The simulator's run of 2026-12-23 (8ad7cfb37, 60 Hz, iOS 27.1)

- The honest count: 120 on this screen of 60 without times "120 shown, 0 dropped", with times 60 shown and 60 dropped a second.
- 60 uneven frames a second on 60: 21 of 240 dropped and 15 repeated in 4 s without Even Motion; with it 1 and 1; looked at each
  refresh, 216 new pictures without, 237 with. Sill's renderer 19 repeated without, 0 with.
- A session at 60 on a screen of 60 holds nothing; at 120 half can be shown and the count says so, with the switch on and off. The lead
  it measured: 25 ms from 9 to 11.7 ms of decoding, in half refreshes of 60; by the rule above 16.7.
- The photos: the row on, off, in light, in large type, on the cover and as a book; no row on a screen of 60; Stats for Nerds' "Even Motion 16.7 ms".

## Open

- The screen at the stream's rate on a device (`-SillFrameTest rates`).
- A Mac display of 75: the device's screen stays at 120 until Noah or the Duo's case G says otherwise.
- The run above: the lead the rule comes to on the Duo, in numbers (by hand Even Motion was good there, on and off), and whether the
  second decoder costs the picture anything in its fifth of a second.
- Sill's renderer at 120.
- The refreshes the Mac skips: the Mac's side.
