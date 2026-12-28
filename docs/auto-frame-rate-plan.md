# Automatic Frame Rate

Noah, 2026-12-27: "how crazy is a dynamic framerate for an idea that steps through Duo refresh rate levels automatically based on
the connection?" and "Scope the auto frame rate after the two rate PRs land". Both are in main since 2026-12-28: 40 and 80 fps
(#635), and the device's screen that follows the picture (#768). This is the scope: what was measured, the plan, the questions.
The questions were answered on 2026-12-28 and steps 1 and 2 are being built (docs/steps, `auto-rate-rule` and `auto-rate-mac`), as a choice that is off.

**In three sentences.**
1. Not crazy, and worth it on a slow connection: a connection a little too slow for the rate does not lose a few pictures, it
   loses most of them, and a lower rate brings a steady picture back (measured: Balanced on 10 Mbit/s at 60 fps shows 10 to 34
   pictures a second, a third to over half a second old; at 30 fps it shows all 30, a twentieth of a second old).
2. It can't save a connection that is too slow for the Quality itself (Balanced under about 9 Mbit/s, Low under about 2.5), or one
   that loses packets: there a lower Quality is the answer, and the notice that offers it stays.
3. On your own connections it would almost never act: in the 52,045 seconds of streaming in this Mac’s log (December 25 to 28)
   the rule below steps down once.

## What Sill does today (measured 2026-12-28)

A quality's bits are per 60 fps, so each picture keeps its size and half the rate is half the data. With a keyframe every 4 s:

| Needs, Mbit/s | 120 | 80 | 60 | 40 | 30 |
|---|---|---|---|---|---|
| Balanced (what a Mac starts with at home) | 30 | 20.5 | 15.5 | 10.5 | 8 |
| Low (what it starts with away) | 8.1 | 5.5 | 4.3 | 3.0 | 2.3 |

That is a picture that changes all over at every frame, the worst case. Typing and reading take a small part of it.

Each cell: pictures shown a second, how old the usual one is when it arrives, and, where there were any, pictures the Mac kept back a second.

**At home, Balanced**

| The connection | 120 | 80 | 60 | 40 | 30 |
|---|---|---|---|---|---|
| 50 Mbit/s, large buffer | 120, 25 ms | 80, 25 ms | 60, 25 ms | 40, 25 ms | 30, 25 ms |
| 20 | **13, 184 ms, 108** | 72, 153 ms, 9 | 60, 33 ms | 40, 33 ms | 30, 33 ms |
| 20, large buffer | **34, 218 ms, 87** | not run | 60, 33 ms | not run | not run |
| 10 | 10, 440 ms, 109 | 10, 363 ms, 69 | **10, 328 ms, 49** | 36, 313 ms, 5 | 30, 46 ms |
| 10, large buffer | not run | not run | **34, 623 ms, 26** | not run | 30, 46 ms |
| 5 | 9, 655 ms, 111 | 9, 598 ms, 71 | 11, 577 ms, 50 | 8, 681 ms, 31 | 10, 732 ms, 19 |
| 3 | 8, 1.8 s, 112 | 8, 1.8 s, 72 | 8, 1.7 s, 52 | 8, 1.6 s, 32 | 8, 1.5 s, 22 |
| 20, 2 % lost | 5, 2.6 s, 115 | 5, 2.7 s, 75 | 5, 2.7 s, 55 | 5, 2.8 s, 35 | 5, 2.7 s, 25 |
| 100, nothing for 0.1 s twice a second | 120, 7 ms | 80, 7 ms | 60, 7 ms | 40, 7 ms | 30, 7 ms |
| 100, nothing for 0.25 s once a second | 120, 7 ms | 80, 7 ms | 60, 7 ms | 40, 7 ms | 30, 7 ms |

**Away, Low**

| The connection | 120 | 80 | 60 | 40 | 30 |
|---|---|---|---|---|---|
| 10 Mbit/s | 120, 27 ms | 80, 27 ms | 60, 27 ms | 40, 27 ms | 30, 27 ms |
| 5 | 36, 326 ms, 85 | 70, 726 ms, 11 | 60, 34 ms | 40, 34 ms | 30, 34 ms |
| 3 | 37, 1.4 s, 82 | 36, 0.9 s, 45 | **38, 1.0 s, 23** | 40, 0.5 s | 30, 63 ms |
| 2 | 23, 2.1 s, 96 | 24, 2.2 s, 55 | 24, 1.8 s, 35 | 25, 1.6 s, 15 | 26, 2.1 s, 4 |
| 1 | 10, 5.3 s, 108 | 11, 4.8 s, 68 | 11, 4.6 s, 49 | 12, 4.0 s, 30 | 12, 3.6 s, 18 |
| 5, 2 % lost | 21, 2.3 s, 99 | 20, 2.3 s, 61 | 21, 2.5 s, 38 | 21, 2.0 s, 19 | 22, 1.9 s, 10 |

How it was made: Scripts/pacing's harness at main cde2541, the real StreamServer (HomePacing, Backlog, LinkJudge) on loopback with
pictures of the sizes above made up, no encoder. The connection is the server's own test link (TestLink: 40 ms there and back; the
lossy ones 10 ms uneven too); the two with pauses are Scripts/pacing/bottleneck.py, 8 ms. One run of 32 s for each cell, six at a time, load
under 11; seconds 12 to 31 count. So one run each: a few milliseconds between two cells say nothing.

"Large buffer": TCP takes 1 MB ahead in place of 128 KB. macOS starts at 128 KB and may grow its own up to 4 MB, so a real connection is somewhere between the two rows.
With 128 KB and 40 ms no more than 26 Mbit/s fits through one connection however fast the link is, so a first run of the 50 Mbit/s row said 18 pictures of 120: the test's limit, not a finding.

**Which rule does what.** At home the Mac drops a picture as soon as more than two messages wait, then sends nothing until all of it is through and a
new keyframe is made (HomePacing). That keeps pictures young, and is why only 13 to 34 of 120 come on a link that carries 60 with ease. Away it
drops from 256 KB waiting, so more come and they are older. No rule lowers the Quality or the rate: the Mac only says that the
connection is too slow (LinkJudge, after 3 short seconds of 5) and suggests a Quality. A device is let go when nothing was taken for
4 s at home, 15 away, or its oldest picture waited 10 s, 30 away (Backlog). None of these runs was let go; at 0.5 to 2 Mbit/s
at home some are, before a first picture (docs/steps/2026-12-28-link-shaper.md), and Automatic would not mend that.

**What a change of rate costs.** The capture and the encoder start again, with one keyframe. On Noah's Mac, twice in the log (2026-12-26, 120 to 60 at 02:10,
60 to 120 at 02:59): 128 and 139 ms from the setting to the first new picture. The keyframe then crosses the connection: 0.2 s
for Balanced on 10 Mbit/s, 0.4 s for Low on 3. In the harness, a stream cut in mid-run to what a lower rate needs: Balanced on 10, clean within 2 s; Low on
3 at what 30 fps needs, about 20 s to work off what had queued; at what 40 needs, not in the 25 s watched. So 40 is too tight there, and the step has to leave room.

**What this Mac's own log says** (52,045 seconds of streaming, 21,624 of them moving; Sill.log and Sill.1.log). Pictures were kept back in
106 seconds, in 36 spells: 35 of them 1 to 5 seconds long and over by themselves at the full rate. They look like Wi-Fi gone for a moment, not
like a slow connection (that is a reading of the numbers, not a proof). Of 10,808 reports from the devices in motion, the usual picture was over
200 ms old in 2, and the worst of the second was over 100 ms old in 1,084. So the worst picture is a bad signal and the usual one a good one.

**What each side knows already, each second.** The Mac, for each device: pictures sent, kept back, bytes taken and waiting (LinkJudge.Second); and from
the device's report (kind 12): pictures arrived, the usual and the worst age, the round trip. The device: its own ages, and from the Mac only
"behind", what was carried and the suggestion (kind 16); sent and dropped only while Stats for Nerds is on (kind 58).

Two things found on the way:
- "The link carried" reads far too low when the Mac itself holds back: 4 Mbit/s taken on the link of 20. So a jump straight to
  "the rate that fits" would jump too low. One step at a time instead.
- A keyframe is a free speed test, every 4 s of motion: its size, over how much later it arrives than the usual picture. It read 10 to 11 for 10, 5.0 for 5, 3.0 for 3, 22 for
  20 and 54 for 50. It reads too low over Wi-Fi with pauses (8 and 19 for 100). So it may allow a try, never forbid one for good.

## What a person gets

**Automatic**, a choice in Frame Rate. The picture runs at the fastest rate your devices, the Mac's Frame Rate and High Frame Rate Away allow, as
now. When the connection can't carry it, it goes to half, stays steady there, and comes back up by itself when there is room.

It does nothing on a good connection, for a blink of the Wi-Fi, for a page that hardly changes, or when the encoder or the Mac's display is what
holds the rate. It doesn't touch the Quality. A rate a person picks (60, say) stays exactly that.

## The steps

| From | The steps | Why |
|---|---|---|
| 120 on the Virtual Desktop | 120, 60, 40, 30 | every one of 120 Hz's refreshes, or each 2nd, 3rd, 4th: even, and the display stays at 120 |
| 80 | 80, 40 | even at 80 Hz. 30 isn't: the Virtual Desktop would have to go to 60 Hz |
| 60 on a 60 Hz screen (iPad mini) | 60, 30 | 40 is uneven on 60 Hz |
| A window or a display of the Mac's own | the same rates; 60 and 30 on a 60 Hz display | on a faster display of the Mac's own, rates under it are uneven already today (StreamRate.captureInterval) |

- **Not 80 from 120**: it would change the Virtual Desktop's refresh rate each time, and 60 is steadier on the same connection.
- **Not 24 or 20**: 24 saves a fifth of 30's data and looks like film; a Mac holds 24 as the least there is. A lower Quality does more.
- **The screens**: both of the iPhone Duo's, an iPhone with ProMotion and an iPad Pro have 120, 60, 40 and 30; an iPad mini and other 60 Hz screens 60 and 30.

## The rule

A second is **bad** when the Mac kept back 3 pictures or more and at least a tenth of them (LinkJudge's own "short"), **or** the usual picture came more
than 200 ms later than in the best recent second. (The best second counts as 150 ms at most, or a connection that was slow from its start would never look late.)

- **Down**: 6 bad seconds of the last 8, or 9 of the last 20. To half: 120, 60, 30; 80, 40.
- **After a step**: 2 seconds don't count, while the new keyframe crosses.
- **Up**: one step (30, 40, 60, 120), after 15 good seconds if the last keyframes say there is room with a fifth to spare, else after 30.
- **A try that fails**: 2 bad seconds of 3 and it is back. The wait doubles, up to 4 minutes, as it does for a step down within a minute of one up.
- **At the lowest step and still bad**: it stays, and the notice "The link can't carry Balanced" offers a lower Quality, as now.
- A new connection, or another network, starts at the top again.
- **Added when it was built**: no picture counts as older than the round trip (a device's clock may be wrong); a second with no more than 30 pictures is never bad (no lower
  rate would send fewer); on a still picture it goes up one step and no further until that one has been in motion for ten seconds; after a try that failed the keyframes have to
  show a quarter more before they bring another forward; four minutes at a higher step, or another Quality, and the wait is 30 seconds again.

**Why 6 of 8 and not 3 of 5**, which is when the Mac says "too slow" today: on this Mac's own log 3 of 5 steps down 20 times, 4 of 5 14 times, 5 of 6
8 times, 6 of 8 once. Each of those 19 would have cost two restarts for a blink that was over. The price: a connection that is really too slow is bad for about 6 seconds before the step.

**Tried on paper** (a model in Python on the measured runs; no code of Sill's):
- The runs above with 128 KB: every cell where pictures were kept back all along, or came late, steps down after 5 to 7 s, or 14 and 17 s for the two that nearly fit
  (Balanced at 40 on 10, at 80 on 20). None of the cells that fit does, nor any with Wi-Fi's pauses.
- Ten minutes from 120 at Balanced, one second at a time:

| The connection | Steps | Bad seconds | At a fixed 120 |
|---|---|---|---|
| 50 all along (enough for 120) | 0 | 0 | 0 |
| 20 all along | 9: to 60, and four tries of 120 | 16 | 600 |
| 10 all along | 10: to 30, and four tries of 40 | 24 | 600 |
| 5 all along | 2: to 30, too little | 600 | 600 |
| 100, with 10 for 3 minutes | 9, back at 120 half a minute after | 18 | 180 |
| 100, gone for 3 or 5 s every minute | 0 | as fixed | |
| 20 and 100 by turns, 30 s each | 19 | 60 | 300 |

The last row is the one that moves a lot; each move is right, but restarts can be seen. If a real network does that, the wait after a climb that didn't last gets longer.

## Who decides, and what crosses the wire

**The Mac decides.** It has everything the rule reads for every device; a device would have to ask for more. And the rule can be tested on
loopback with the real server, no device needed.

- Device to Mac: `autoFrameRate`, optional, true in its viewport (kind 9) while Automatic is chosen. `fps` stays the most it takes.
- Mac to device: `autoFrameRate`, optional, true in kind 16: this Mac can do it. The rate that runs is `stream.fps`, as today, which the device's screen already follows. Stats' `heldBy`
  (kind 58) gets the word "link"; an older device says nothing of a word it doesn't know.
- **An older Mac** never says it: Automatic isn't offered there, and a device set to it asks for its top rate, as now. **An older device** never asks: nothing changes for it. No new kind, no
  change of the protocol's number. (docs/COMPATIBILITY.md gets the two fields when built.)

The other way, all on the device by asking for a lower `fps`, needs nothing new and works with today's Macs. But the device hears "too slow" only after 3 seconds and never the counts, so
it could not tell a blink from a slow connection.

**Several devices.** There is one stream, at the highest rate any device needs; a slower one gets its own rate of it, at the least half (DevicePace).
So a slow iPad away beside a phone at 120 can come down to 60, not 30, where the Mac's encoder makes pictures that can be left out, and not at all where it doesn't. Alone, it gets every step. A step can restart the stream for all of them once.

## With the rest

- **Quality and "too slow".** The rate goes first, then the notice speaks. While Automatic still has a step to take the notice waits; today it comes after 3 seconds.
  The Very Low quality (0.75 Mbit/s, a draft of its own now) goes with it: 30 fps there needs half of that and its keyframes.
- **High Frame Rate Away** still decides whether 120 is allowed away. Automatic never goes over it, as it is also about a phone plan's data.
- **The device's screen** follows by itself: 60, 40 or 30 Hz with the picture, 120 for any touch. The pointer Sill draws stays at 120; what a touch changes on the Mac comes at the picture's rate.
- **Picture Smoothing and Even Motion** take any rate. Even Motion starts over at a step.
- **HDR**: nothing special; a step restarts it as a change of Frame Rate does today. Not tried.
- **Recording**: the same stream, so a step is in the video as a short pause and another rate. It was built to go on through a new keyframe of the same size; not tried with this.
- **Battery**: fewer pictures to encode, send, decode and show while it is down, never more than today, plus one restart a step. The rule is a few additions a second
  on numbers already there: no timer of its own, nothing at rest. How much it saves is not measured. It never lowers the rate to save battery.

## What a person sees

In Settings › Picture and Display › Frame Rate: **Automatic** first, then the rates. English only here; all nine languages when it is built.

| Where | Words |
|---|---|
| The choice | "Automatic" |
| Under the row, while it is chosen | "Goes as fast as your connection allows. When it slows down, the picture drops to a lower rate and stays steady, then speeds up again." |
| Under the row, with an older Mac | "Update Sill on ‹Mac› to use Automatic." |
| Stats for Nerds, while it holds the rate | "Mac at 30 (the connection is too slow for 60)" |
| The Mac's log | "Frame Rate: 60 → 30 fps for ‹device› (6 of 8 seconds late)", "… 30 → 40 fps, there is room again" |

Nothing pops up at a step. A mockup of the row comes first: with Automatic there are six choices, and on an iPhone upright the row is a menu already.

## How it is proven

- **The rule**: a pure type with its check: the tables above as its cases, the log's 36 spells played back, random connections (never more than the steps allowed in a minute, always back at the
  top once there is room), and a fault test for each number.
- **The whole**: Scripts/pacing with a new `--auto`: the real server steps its made-up encoder on the test link. The bar: at 20, 10 and 3 Mbit/s no worse than the best fixed rate after 20 s; with the
  pauses not one step; with `down` changing in mid-run, back at the top within a minute.
- **Only a real host and devices can show**: a restart on the hardware encoder at each step, how a step looks, real Wi-Fi's edge and a real phone network, the keyframe's reading there, HDR and a recording through a step.

## Steps to build it

| # | One pull request each | Size | Risk |
|---|---|---|---|
| 1 | The rule and its check; nothing uses it | small: one file of about 200 lines, its check | little |
| 2 | The Mac runs it: the two fields, the restart, `--auto` in the harness, the log's lines | medium: five or six files, about 400 lines | **the risky one**: it restarts the stream by itself, beside switches, turns and the Virtual Desktop; several devices |
| 3 | The device: the choice, the words in nine languages, Stats, the notice that waits; mockup first | medium: about 300 lines and the tables | the row's width; touches files Very Low's draft touches |
| 4 | After the trial: the default | tiny | what every new person gets |

Maybe later: a step to half with no restart at all, by leaving out pictures the encoder already made to be left out (DevicePace's way). Whether that halves the data, and what it costs in quality, needs a measurement on the hardware encoder.

## Not measured

- Anything on a device, on real Wi-Fi or a phone network, or with a real encoder's sizes; every picture here changed fully.
- Pro, Ultra and Extreme, and High Frame Rate Away beyond the 120 column.
- The rule in Swift: it exists as a model only. Two devices at once. Recording, HDR and sound through a step. Battery.

## Questions for Noah

Answered, 2026-12-28: 1. "Build it". 2. "We will decide based on performance": a choice, off, and step 4 waits. 3. He asked for an explanation; built as the
plan has it, the rate alone. 4. "30 fps".

1. **Build it?** My pick: yes, after 0.8. It turns a broken picture into a steady one on a slow connection, but your own connections wouldn't show it, so it isn't worth holding 0.8 for.
2. **On for everyone, or a choice?** My pick: a choice first, off. Once you have seen it step on one slow connection, the default for anyone who never picked a rate; a picked rate stays.
3. **Smoothness first, or sharpness?** On a slow connection Automatic lowers the rate and leaves the Quality alone. My pick: keep it so, and let the notice offer the lower Quality. The other way (Quality lowered by itself) is a feature of its own.
4. **How low?** My pick: 30.
