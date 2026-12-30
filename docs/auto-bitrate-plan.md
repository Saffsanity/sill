# Automatic Bitrate

Noah, 2026-12-28, after the plan for Automatic Frame Rate (docs/auto-frame-rate-plan.md): "What about Automatic Bitrate?" and "Scope it".
This is the scope: what was measured, the plan, the questions. Since 2026-12-30 the reading and the rule are built, and the Mac can run them, off ("Built", at the end).

**In three sentences.**
1. This is the stronger of the two on a slow connection: with the picture's data stepped down to what the connection carries, a pretend link of 10, 5, 3 or 2 Mbit/s shows
   55 to 60 pictures a second about 0.03 s old, where Balanced today shows 5 to 11, a third of a second to nearly 3 seconds old.
2. The price is sharpness while things move (text ragged in a fast scroll at the lowest steps, clean again once it stops), and at 1 Mbit/s the picture is still half a second behind.
3. It needs no restart, so a wrong step costs a softer picture for some seconds and nothing else; whether the Mac's hardware encoder takes the change while it runs is the one thing to
   check first, a four-minute check that is written and not yet run.

## Measured (2026-12-28)

### What a person would see

Pictures shown a second, and how old the usual one is as it comes. The picture changes all over at every frame, the worst case.

**At home, Balanced (15 Mbit/s, Retina), 60 fps**

| The connection | Today | Only the rate lowered, to 30 | Bits set by hand to fit | Bits set by the trial rule | …which went to |
|---|---|---|---|---|---|
| 20 Mbit/s | 60, 33 ms | 30, 33 ms | fits already | 60, 33 ms | stays at 15 |
| 10 | 10, 329 ms | 30, 46 ms | 60, 33 ms (7.2 Mbit/s) | 57, 33 ms | 7 to 12, tries included |
| 5 | 11, 583 ms | 10, 732 ms | 60, 33 ms (3.6) | 59, 35 ms | 3.6 to 5.2 |
| 3 | 8, 1.7 s | 8, 1.5 s | 60, 33 ms (2.1) | 60, 33 ms | 2.1 to 2.6 |
| 2 | 5, 2.7 s | not run | 60, 51 ms (1.4) | 60, 31 ms | 1.2 |
| 1 | 3, 5.4 s | not run | 54, 1.3 s (0.75) | 55, 0.5 s | 0.75, the least |
| 20, 2 % lost | 5, 2.7 s | 5, 2.7 s | 60, 40 ms (0.75) | 60, 36 ms | 0.75 to 0.9 |
| 100, nothing for 0.1 s twice a second | 60, 7 ms | 30, 7 ms | fits already | 60, 7 ms | stays at 15 |
| 100, nothing for 0.25 s once a second | 60, 7 ms | 30, 7 ms | fits already | 60, 7 ms | stays at 15 |

**Away, Low (4 Mbit/s, Standard), 60 fps**

| The connection | Today | Only the rate lowered, to 30 | Bits set by hand to fit | Bits set by the trial rule | …which went to |
|---|---|---|---|---|---|
| 5 Mbit/s | 60, 34 ms | 30, 34 ms | fits already | 60, 47 ms | stays at 4 |
| 3 | 36, 1.0 s | 30, 63 ms | 60, 39 ms (2.0) | 60, 77 ms | 1.9 to 2.2 |
| 2 | 23, 2.0 s | 26, 2.1 s | 60, 154 ms (1.3) | 60, 93 ms | 1.2 to 1.7 |
| 1 | 11, 4.6 s | 12, 3.6 s | 59, 1.7 s (0.75) | 55, 0.6 s | 0.75, the least |
| 5, 2 % lost | 21, 2.5 s | 22, 1.9 s | 60, 115 ms (0.75) | 60, 88 ms | 0.75 to 0.9 |

How it was made: Scripts/pacing's harness, the real StreamServer (HomePacing, Backlog, LinkJudge) on loopback, on the branch `auto-rate-mac` with counters and a trial rule that are not
in any branch. Made-up pictures, **no encoder**. The link is the server's own test link (TestLink: 40 ms there and back, 128 KB taken ahead; the lossy ones 10 ms uneven), the two with pauses
Scripts/pacing/bottleneck.py. **One run a cell**, six at a time, load under 13; today: seconds 12 to 31 of 32, by hand: 20 to 39 of 40 (changed at 8), the rule: 30 to 59 of 60. A few
milliseconds between two cells say nothing. "Only the rate", both lossy ones today, the two with pauses today and 5 Mbit/s away today are the frame-rate study's runs of the same day. A picture is
bits ÷ 8 ÷ 60; a keyframe 250 KB at Balanced and 150 KB at Low, as the harness has always had them, and shrinks below that as the encoder's did (next table). The change reaches the data over 0.5 s.

A connection that falls from 50 to 5 Mbit/s in mid-stream and comes back half a minute later: today 11 to 20 pictures a second, 0.9 to 2.5 s old, until it is over. With the trial rule: one step, 15 to 3.8,
2 seconds after the fall; 60 pictures a second again after 5 s, under 0.1 s old after 9; back at 15 in full 32 s after the connection came back.

### What the encoder does with a change while it runs

Apple's **software** encoder with Sill's own settings, 900 × 600 points, a detailed picture in motion; one run each.

| Change, no restart, no keyframe asked for | Taken? | How soon |
|---|---|---|
| 15 to 5 Mbit/s, Retina | yes | under 5 from the next picture on (1.8 in the first quarter second), at 4 to 5 from half a second |
| 4 to 1, Standard | yes | at 1 or under from the next picture on |
| 5 back to 15, Retina | yes | at once, then too much: up to 27 Mbit/s for a second, then under half of what was asked, and swinging still after 3 s in one of two runs |
| 1 back to 4, Standard | yes | 11 in the first quarter second, even after 2 s |
| The data rate limits, up or down | **no** (-12900: this encoder has no such limit at all) | |

So down is quick, and up must go in small steps: one large one is a burst of up to three times the asked, on a link that is just enough.

**A keyframe** (KB, the middle of three, asked for in motion). It gets much smaller with the bits at Retina, little at Standard, and it is what a low rate pays for:

| | 15 Mbit/s | 4 | 2 | 1 | 0.5 |
|---|---|---|---|---|---|
| Text, Retina | 458 | 163 | not run | 53 | not run |
| Text, Standard | not run | 221 | 175 | 144 | 137 |
| Moving picture, Retina | 98 | 37 | not run | 9 | not run |
| Moving picture, Standard | not run | 25 | 18 | 13 | 7 |

144 KB is 1.2 s of a 1 Mbit/s link (the harness's own, about 95 KB, is 0.8 s), and one comes every 4 s of motion. With the 128 KB TCP takes ahead, that is most likely why 1 Mbit/s stays behind; it was not taken apart.

**The same bits over 60 or 30 pictures**: how near a moving picture is to the true one, in dB (more is sharper; 3 dB is a small step, 10 a large one). That moving text is ragged under about 28 is my reading of the numbers: no stills of a scroll were made.

| Mbit/s | Text, Standard: 60, 30 | Text, Retina: 60, 30 | Moving picture, Standard: 60, 30 | Moving picture, Retina: 60, 30 |
|---|---|---|---|---|
| 4 | 45.7, 48.1 | 35.6, 38.4 | 46.5, 49.7 | 45.9, 47.9 |
| 2 | 36.2, 38.3 | not run | 42.6, 45.1 | not run |
| 1 | 26.3, 28.7 | 21.9, 22.7 | 39.3, 41.7 | 39.2, 40.9 |
| 0.5 | 20.3, 20.9 | not run | 34.7, 38.0 | not run |

The text scrolls 500 points a second here, faster than anyone reads. Standing still it is clean at 0.5: the stills of the study before Very Low show that, and not what a scroll looks like.

### Why "the link carried about N Mbps" is wrong while the Mac holds back

It is **missing**, not low, in the worst cases, and the "4 Mbit/s on a link of 20" the frame-rate plan names is not that number: it is the bytes sent a second. Counted on the path, Balanced at home:

| The connection | Carried in all | Time with nothing sent, waiting for a keyframe | The notice's number | The same bytes over only the time the Mac had something waiting |
|---|---|---|---|---|
| 20 Mbit/s, 120 fps | 4.3 | 0.79 s of each second | none in 19 of 19 seconds | 17.4 |
| 10, 60 fps | 3.5 | 0.68 s | none in 19 of 19 | 9.1 |
| 5 | 3.7 | 0.31 s | 4.5, in 9 of 19 | 4.7 |
| 3, 2, 1 | 2.9, 1.9, 1.0 | none | 2.9, 1.9, 0.9 | 2.9, 1.9, 1.0 |

**The cause.** After it drops a picture at home the Mac sends nothing until a new keyframe, which it asks for at most every 2 seconds (HomePacing.repeatSpacing). On the link of 10 that is 0.9 MB in 0.69 s, then
1.3 s of nothing, again and again. LinkJudge counts whole seconds, and only those that end with 16 KB waiting: here none does, so it has no number and suggests one Quality down, whatever the link carries.

**What can be steered by**: the bytes taken over the time something waited (the last column; new, a few additions a message). One case fools it: when the bytes wait somewhere on the way and not in the Mac
(a router, a VPN's box), it read 13 to 145 for a link of 5. There, what the device got in a second in which its pictures came late read 5.0 every time; but that one reads low while the Mac
holds back (7.2 for 10, 3.7 for 5). **So: the smaller of the two.** Too low by a quarter at the worst, and the climb makes that good. A keyframe's lateness, which the frame-rate rule reads, does not work here: it is
right only while nothing waits, and usually read 8 to 36 on links of 1 to 20 once something did.

### What is in #485 already

lie5860's open pull request #485 has a live change of the running encoder for devices away. It was read, not run.

| | |
|---|---|
| **Sound; taken, with credit** | The change itself: the average set on the encoder's own queue, no restart, kept when a slow session is replaced by a new one. The care with the data rate limits. Never above the Quality picked. Down at once, up in small steps after good seconds only (without its side-by-side connections; with them it jumps to 3.5). The slowest device decides |
| **Not taken as it is** | It cuts after one bad second, a blink of the Wi-Fi too. It calls a link full whenever the usual picture is over 135 ms old: far away that is always, so it would go down to 0.3 Mbit/s and stay. Every stream away begins at 0.65 Mbit/s and needs about 30 s of motion to be at Low again. Its reading is bytes a second, which is right away and too low at home. It climbs back into the same wall every few seconds: nothing remembers it. No switch, no word to a person, no check; what the encoder answers is not looked at |
| **Not this plan's** | Its several connections side by side, its order of icons (main has its own since), a keyframe every 30 s away |

**Its claim about the limits** (changing them on a running session breaks Apple silicon's hardware encoder) can't be tried on the software encoder, which has none. The plan follows it until the check below says otherwise.

## What a person gets

With **Automatic** on for Quality, the Quality you picked is the most it uses. When the connection can't carry it, the picture gets softer within 2 or 3 seconds and stays smooth and close behind; when there is
room it gets sharper again by itself.

It does nothing on a connection that carries the Quality, for Wi-Fi's short pauses, on a page that hardly changes, when the connection is gone rather than slow, or when the encoder is what holds the picture up.

## The range

- **The most**: the Quality picked, home and away each their own. It never goes over it.
- **The least**: 0.75 Mbit/s in all, Very Low's figure (#809), whatever the frame rate.
- **Resolution stays.** Another one restarts the stream and resizes it. The price: at Retina moving text is ragged from about 1 Mbit/s (21.9 dB, against 26.3 at Standard), so at its least the notice
  offers Very Low, which is Standard, and the person decides. That needs #809.

## The rule

A second is **bad** as Automatic Frame Rate has it (AutoFrameRate, #811): 3 pictures or more kept back and a tenth of them, or the usual picture over 200 ms later than in the best second of the last minute.

- **Down**: 2 bad seconds of 3. To 80 % of what the connection carried (the smaller reading above), less a keyframe every 4 s; never by less than a fifth. No reading: to 70 %.
- **Gone, not slow**: where it carried over one and a half times what is asked, no step. Fewer bits would not have helped.
- **What already waits goes first**: with the step the Mac encodes nothing for as long as that takes (3 s at the most; 0.1 to 0.7 s each time at 1 Mbit/s). A picture that was never encoded needs no keyframe after it. This is what brought 1 Mbit/s from 2.6 s
  behind to 0.6 away.
- **After a step** 2 seconds don't count, and up to 6 more while the queue empties.
- **Up**: a fifth more after 4 good seconds in motion. Near what the connection carried, or what failed last, only after 15, as a try.
- **A try that fails**: back to where it was, and the wait doubles, up to 4 minutes.
- **At the least and still bad**: it stays, lets the queue empty, and the notice speaks.
- A new connection starts at the Quality picked. Another Quality is judged afresh.

**Not fooled by**: Wi-Fi's pauses of 0.1 and 0.25 s (not one step in a minute of each), and a single slow keyframe (one second, and it takes two).

**Why 2 of 3 here and 6 of 8 for the rate**: a step of the rate is a restart, this one isn't. On this Mac's own log (52,045 seconds of streaming, December 25 to 28) 2 of 3 comes 18 times, 6 of 8 once. Those 18 are blinks; "gone, not slow"
is there to leave them alone, and the log can't say how many it would, since it does not hold the reading.

**What the trial rule still does badly**: at 10 Mbit/s it tried 11.8, and that second showed no picture; the row's 57 instead of 60 is that. On a connection
gone for 3 s three times in a minute it took three steps it should not have (15 to 7.7). "Gone, not slow" was written for that afterwards and has not been run.

## With Automatic Frame Rate: which gives way first?

This is the question left open there: smoothness first, or sharpness?

| | Fewer bits a picture | Fewer pictures |
|---|---|---|
| How far it reaches | from 15 Mbit/s to 0.75: a twentieth | from 60 to 30: half (from 120: a quarter) |
| What it saves at home on links of 10, 5, 3, 2 | all four | only 10 |
| What a step costs | nothing seen but softness | a restart: 0.13 s and a keyframe |
| What you lose at the same data | 2 to 3 dB of sharpness in each picture | half the pictures |

**My pick: sharpness gives way first, down to a line; then the rate; then sharpness again.** Down to about 4 Mbit/s per 60 fps at Retina and 2 at Standard the softness is mild (36 dB). Under that text begins to break up, and there half the pictures
buys more than the last bits do. So: 1. bits down to the line, 2. the rate to 60, 40, 30 by its own rule, 3. bits down to the least. Up in the other order.

**Two small rules, one order.** The bits' rule goes first and answers in 3 seconds; the rate's rule (6 of 8) hears only the seconds in which the bits have nothing left to give above the line. With Automatic Frame Rate off, the bits go straight to the
least. With only that one on, it works as it is being built. **Not tried together**: the harness ran each alone.

## Who decides, and what crosses the wire

**The Mac decides**, as for the rate: it has the readings, and the encoder is its own.

There is one stream and one Quality for every device already, so this is one setting of the Mac's, not each device's own.
- Mac to device, kind 16's settings: `autoQuality`, optional, true or false. A Mac without it says nothing, and the device shows no switch. The report of what runs gets the bits now (`kbps`, which #809 adds).
- Device to Mac, kind 17: `autoQuality`, optional, sent only to a Mac that said it.
- Device to Mac, kind 12: the bytes it got in the second, optional. An older Mac skips it. An older device doesn't say it, and the Mac goes by its own reading alone.
- No new kind, no change of the protocol's number. An **older device** on a new Mac shows the softer picture and nothing about why. An **older Mac** never does it.

**Several devices**: the slowest one that has the picture up decides, for all of them. That is a change: today a slow iPad beside a fast phone loses its own pictures and the phone none; with this both get softer. The Mac's log names the device.

## With the rest

- **"The link can't carry Balanced"** waits while Automatic still has a step to take, and speaks at the least: "The link can’t carry Balanced. Very Low is recommended." Today it comes after 3 seconds. With Automatic off, nothing about it changes, but its number should be mended on its own (step 1).
- **Very Low** is a Quality for someone who knows the connection is bad: Standard and 30 fps from the first picture on. With it chosen there is nothing below, and Automatic does nothing.
- **High Frame Rate Away** decides as now whether 120 is allowed. **Away** the first picture is as large as today; beginning lower, as #485 does, would help only the first seconds of a very slow connection.
- **HDR**: the same change on the same session. 10 bits need more, so the line may have to be higher. Not tried.
- **Recording**: the same stream, so the softer seconds are in the video. No new keyframe and no restart, so nothing in the file changes. Not tried.
- **Sound** has its own 0.13 Mbit/s, which the reading includes; the picture's share is what is left. Not measured together.
- **Connection Test**: no second of it counts, as for the rate.
- **Battery**: fewer bytes to send and to receive while it is down, the same number of pictures to encode, decode and show. The counting is a few additions a message, only while Automatic is on; no timer, nothing at rest. What it saves is not measured; a lower rate should save more, as it is less work on both ends.

## What a person sees

A switch right under Quality, on the device in Settings and on the Mac in Settings › Streaming, one for home and away. Not a choice inside Quality: there it would take the place of the Quality that is its limit. English only here; all nine languages when it is built.

| Where | Words |
|---|---|
| The switch | "Automatic Quality" |
| Under it | "When your connection slows down, the picture gets softer to stay smooth, then sharp again. It never goes above the Quality you picked." |
| Under it, with an older Mac | "Update Sill on ‹Mac› to use Automatic Quality." |
| Stats for Nerds, while it is down | "Quality 3.6 of 15 Mbps (the connection is too slow for more)" |
| The Mac's log | "Quality: 15 → 3.6 Mbps for ‹device› (2 of 3 seconds late, the link carried about 4.7 Mbps)", "Quality: 3.6 → 4.3 Mbps, there is room again" |

"Bitrate" is not a word Sill's screens use, so the switch says Quality. Nothing pops up at a step. A mockup first.

## How it is proven

- **The rule**: a pure type with its check: these tables as cases, the log's spells played back, random connections (never above the Quality, never under the least, no more than so many steps a minute, always back at the top once there is room), a fault test for each number.
- **The reading**: the harness, whose true rate is known, with the bytes waiting in the Mac and on the way: within a third of the truth.
- **The whole**: Scripts/pacing with a new `--auto-quality`, the real server and the real rule. The bar is the "by hand" column: 55 pictures a second and 100 ms at 10, 5, 3 and 2 Mbit/s; not one step with the pauses.
- **The hardware encoder** needs one check on this Mac, **not run yet**, while no device is connected and on power, about 4 minutes:

  `/bin/zsh ~/Downloads/sill-handoff/tools/heavy.sh "auto-bitrate-scope hardware" -- /bin/zsh ~/Downloads/sill-handoff/next/auto-bitrate-scope/hardware/check.zsh`

  It draws pictures in memory and encodes them with Sill's settings, nothing on a screen; `hardware/result.txt` then settles: whether the average is taken live (its answer 0) and the data follows within a second; whether changing the limits breaks the session (#485's claim:
  its "errors" and "empty" are not 0 in the "both" and "limits" rows, and 0 in the "average" rows); how large the burst on the way up is with the limits left at the top; and what a keyframe costs. If the average is not taken live, each step is a restart, and the
  rule has to be as slow as the rate's.
- **Only devices and real networks can show**: whether the softening is seen as a fault, Wi-Fi's edge, a phone network, real pictures' sizes, HDR, a recording.

## Steps to build it

| # | One pull request each | Size | Risk |
|---|---|---|---|
| 0 | The hardware check above (no pull request) | 4 minutes | none; it may change the rest |
| 1 | The reading: LinkJudge's number over the time something waited. The notice names a better Quality from it at once, with or without the rest | small: about 80 lines, two checks | little, but it changes what the notice suggests today |
| 2 | The encoder takes another bit rate while it runs; nothing uses it. **From #485**, its author credited, his commits in the branch where they still apply | small: about 60 lines | the hardware; a session replaced in mid-change |
| 3 | The rule and its check; nothing uses it | medium: about 200 lines and the check | little |
| 4 | The Mac runs it: the setting, the pause, the slowest device, the order with the frame rate, the harness, the log's lines | medium: about 350 lines, six files | **the risky one**: it changes everybody's picture by itself. After #811 and #812 |
| 5 | The device and the Mac's Settings: the switch, nine languages, Stats, the notice that waits; mockup first | medium: about 300 lines and the tables | little; after #809, which touches the same rows |
| 6 | After the trial: the default | tiny | what every new person gets |

## Not measured

- The hardware encoder, a device, real Wi-Fi, a phone network, real pictures on the link.
- The two rules together, two devices at once, sound, HDR, a recording, battery.
- Anything at 120 or 80 fps with the bits lowered, and Pro and above.
- More than one run a cell. The rule exists only as a trial in the harness, not as Sill's code.

## Questions for Noah

1. **Smoothness first, or sharpness?** My pick: keep it smooth. Let the picture get softer first, down to about Low; only then fewer pictures; then softer still. It reaches ten times as far and needs no restart.
2. **Build it?** My pick: yes, after the hardware check and after Automatic Frame Rate is in; not for 0.8.
3. **One slow device softens the picture for every device. All right?** My pick: yes. Quality is shared already, and a second device is rare. The other way is that Automatic waits whenever two devices watch.
4. **A switch of its own, "Automatic Quality", off at first?** My pick: yes, and you decide about on for everyone once you have seen it on a slow connection, as with the frame rate.

## Built (2026-12-30)

### The hardware encoder's answer (the check above, run 2026-12-28 on an M2 Pro, macOS 27.3.1, the moving picture at 1032 × 1376)

| Change while it runs | Taken? | What the data did |
|---|---|---|
| The average alone, 15 to 5 Mbit/s, Retina | yes, no error, no keyframe | 5 within half a second, 4.3 in seconds 3 to 5 |
| 15 to 1, Retina; 4 to 1, Standard | yes | at 1 from the first quarter second on |
| Back up: 5 or 1 to 15 | yes | 11 in the first quarter second, then 3 to 13 and swinging for some 4 s. It gave 8.4 of the 15 before any change |
| The data rate limits, down, with the average or alone | yes, no error | as good as alone, and about a third less than asked |
| The limits back **up** | no error, and **no effect**: it stayed at 3.3 of 15, at 0.8 of 15 | |

So a step changes the average and nothing else. #485 leaves the limits alone too, for another reason: its author saw errors, which this run did not. A step up is no burst of three times
here, as the software encoder's was, but it swings; a fifth at a time stays.

### Step 3 before step 2: the rule and the reading (`AutoBitrate`, `LinkReading`; Tests/checks/auto-bitrate)

The check runs the rule against the host's own pacing on made-up links in virtual time. Without the rule the model says what the harness measured with the real server; that is what makes the
other column worth reading. Pictures a second, and how old the usual one is:

| The connection | Today | With the rule | The bits, seconds 30 to 59 |
|---|---|---|---|
| Balanced at home, 20 Mbit/s | 60, 33 ms | the same, no step | 15 |
| 10 | 10, 321 ms | 59, 36 ms | 7.4 to 10 |
| 5 | 11, 822 ms | 60, 35 ms | 4.2 |
| 3 | 8, 1.7 s | 60, 32 ms | 2.1 |
| 2 | 5, 2.6 s | 60, 32 ms | 1.4 |
| 1 | 2, 5.3 s | 56, 0.2 s | 0.75, the least |
| 20, 2 % lost | 5, 2.9 s | 59, 51 ms | 0.9 to 1.1 |
| 20, at 120 fps | 12, 175 ms | 119, 28 ms | 15 to 20 |
| 10, at 120 fps | 12, 440 ms | 118, 28 ms | 7.5 to 10 |
| Low away, 5 | 60, 34 ms | the same, no step | 4 |
| 3 | 35, 1.0 s | 60, 32 ms | 2.1 |
| 2 | 23, 1.7 s | 60, 32 ms | 1.3 |
| 1 | 11, 4.6 s | 54, 0.4 s | 0.75, the least |
| 5, 2 % lost | 20, 2.3 s | 60, 40 ms | 0.8 |
| Balanced at home, 5 and 10 behind something that acknowledges | 6 and 11, 0.6 and 0.3 s | 60, 110 and 36 ms | 4.6 and 8.5 |
| 100, pauses of 0.1 or 0.25 s, or gone for 3 s three times | 60 (52) | the same, no step | 15 |
| 50, but 5 for half a minute | 48, 25 ms | 60, 25 ms | 3.6, and 15 again 51 s after it is over |

What is not as the plan had it, each found by a run:
- **Gone is not slow.** The trial took three steps it should not have on a connection gone for 3 s three times, and with "gone, not slow" as the plan words it still fell to 1.1 Mbit/s:
  the 3 s in which nothing crossed counted as time the connection was slow. A wait of over 0.3 s in which nothing at all was acknowledged is no part of the reading now, and such a second counts for nothing. Nor does one in which the device, which pings four times a second, was not heard.
- **What failed stays known.** In the trial a try that held opened the way to the next step at once, so it ran into the same wall every half minute. Now what failed is forgotten only once the bits have been
  there and held.
- **A picture that drags is brought back too.** With a rule that knows only "late" (200 ms) a step could end just under it: 19.6 on a connection of 20, the picture a steady 0.14 s old. Once the rule holds
  the stream lower, 5 seconds in a row more than 80 ms later than the best bring the next step down, and none of them counts for a step up. At the Quality picked nothing is changed by this.
- **A page that hardly changes says nothing.** A good second counts towards a step up only where the stream used 0.4 of its bits; else a page read for half a minute brought back the Quality that the next scroll can't have.
- **The second reading needs nothing of the device.** The plan has the device say how many bytes it got. It says how many pictures came already, and the Mac knows how large they were.
- **A keyframe's share** is the last one's, made smaller as the root of the bits.

### Steps 2 and 4: the Mac runs it, off

`HEVCEncoder.setAverage` (the average, before the next frame; what waits goes first, and the last picture captured meanwhile goes after it), `StreamServer.readLinks` and `onLinkSecond` (the reading),
`AutoBitrates` (each device's rule, the slowest that looks deciding) and the coordinator between them. **Off**, for everyone: no switch, nothing on the wire, no new word on a screen. A hidden setting of
Sill for Mac turns it on for a trial (docs/BUILD-AND-RUN.md), and it is not set by anything.

The real StreamServer with the real rule (Scripts/pacing, `--auto-quality`; loopback, made-up pictures, no encoder, one run a cell, six at a time, load under 27). Pictures a second and the usual one's age,
today seconds 12 to 31, with the rule 30 to 59:

| The connection | Today | With the rule | Steps, Mbit/s |
|---|---|---|---|
| Balanced at home, 20 Mbit/s | 60, 33 ms | 60, 33 ms | none |
| 10 | 10, 330 ms | 60, 45 ms | 15, 7, 8.4, 10.1 |
| 5 | 10, 619 ms | 60, 35 ms | 15, 3.5, 4.2 |
| 3 | 8, 1.7 s | 60, 32 ms | 15, 2.1 |
| 2 | 5, 2.5 s | 60, 32 ms | 15, 1.4 |
| 1 | 3, 5.4 s | 56, 0.7 s | 15, 0.75 |
| 20, 2 % lost | 5, 2.7 s | 60, 46 ms | 15, 1.9, 1.3, 1, 0.75 |
| 20, at 120 fps | 13, 180 ms | 119, 27 ms | 30, 13.6, 16.3, 19.6, 15, 18.1 |
| 10, at 120 fps | 10, 428 ms | 118, 28 ms | 30, 7.1, 8.5, 10.2, 7.5, 9 |
| Low away, 5 | 60, 105 ms | 60, 34 ms | none |
| 3 | 36, 1.0 s | 60, 31 ms | 4, 1.8 |
| 2 | 23, 1.6 s | 59, 31 ms | 4, 1, 1.2 |
| 1 | 11, 4.6 s | 54, 0.8 s | 4, 0.75 |
| 5, 2 % lost | 21, 2.1 s | 60, 61 ms | 4, 1.4, 0.8 |
| Balanced at home, 5 and 10 behind a relay that acknowledges | 16 and 31, 1.6 and 0.8 s | 60, 18 and 21 ms | to 3.3 and 6.3, then up |
| 100, nothing for 0.1 s twice a second, or 0.25 s once a second | 60, 7 ms | 60, 7 ms | none |
| 50, but 5 from second 20 to 50 (seconds 26 to 49) | 16, 2.2 s | 62, 16 ms | 15, 4, 2.8, then up |
| 100, a relay that passes nothing on for 3 s, three times | 51, 7 ms | 60, 5 ms | **15, 0.75**, then up a fifth every 4 s |

**The last row is a wrong step**: the relay's own sockets went on taking a little, so the connection read as very slow and not as gone, and the picture was softer than it had to be for most of a minute. A
real connection that is gone acknowledges nothing, and the device is not heard; those seconds count for nothing (the model's rows). Whether a phone network has such spells only a trial shows.

That harness found what the model had not, all mended: the icons that go as a device connects made the second reading ten times too low, so it is asked only where the first cannot be right; and the pictures' age
never reached the rule, for two clocks with different beginnings.

