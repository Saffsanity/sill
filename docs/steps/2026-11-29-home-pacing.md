**A home device that cannot keep up no longer makes Sill queue video without end, and a slow one no longer floods the shared stream with keyframes (2026-11-29, branch `home-pacing` from main at 22ab5a3, issues #359 and #442; built on #443).**

Noah, 2026-11-24, on the analysis of a reporter's log in issue #359: "Post 359, fix the backlog". That made the draft #432
(branch `home-backlog`). On 2026-11-25 a contributor, Wangnov, opened issue #442 and pull request #443: the same fault,
seen from a phone's hotspot. Noah, 2026-11-18: "Make sure if a community member submitted a PR to add a feature you are
scoping, if the work is quality and doesn't conflict with other features, you build on it. Trust your judgement." A
comparison of the two measured both (`sill-handoff/next/home-backlog/compare-443/REPORT.md`, 2026-11-26) and
recommended building on #443 with three pieces of #432; this branch is that combination, and it replaces the draft #432
(closing #432 is Noah's to do). CLAUDE.md's rule decided the trade-offs: "Latency beats quality. Drop frames before
queuing them."

## The fault, from both ends

**Issue #359 (a reporter's log, analysed 2026-11-24 for #432; each line checked against the code there).** The iPad app
running on a Mac held five connections to Sill for Mac at once (most likely one per Sill window, which macOS reopens at
launch; not checked on a Mac), each on a link that carried about 4 to 9 Mbit/s, while the whole 1710×1106 Desktop
streamed at 60 fps and 15 Mbit/s. For 1 h 49 min Sill for Mac queued video for every connection: the one that reported
stats fell 0.42 s further behind every second, to 45 minutes; every [1s] line had as many frames dropped as sent (770,570
of each in 107 minutes, five times the 310,008 encoded: half of what went out were keyframes); when the connections finally
stalled, the link judge said 2,516.1, 3,524.6, 2,625.7 and 3,502.2 MB were waiting, Activity Monitor showed Sill at
17.64 GB on a 16 GB Mac, and the end was 258 "Client not draining … dropping" lines in 4 s. The bytes look like one copy
per connection, not shared: the four stalled queues add up to 12,168.6 MB, and #432's harness found five connections with
57.2 MB queued each holding 383 MB of memory (1.3 times their sum).

**Issue #442 (the contributor's log, 2026-11-25).** A Mac on an iPhone's own hotspot, streaming at Low (4 Mbit/s): the
192-icon catalog at connect, or a short pause in a scroll, put more than two messages in the queue, and the stream fell
into 28 keyframes a second (`enc.out 56 net.dropped 28 net.sent 28` every second), 5.8 MB queued, the round trip climbing
to 12.5 s, the picture blurry (the encoder squeezes each forced keyframe under its rate), until the drain backstop
dropped the device. And a Retina keyframe that takes several frame-times to leave Sill dropped its own followers.

**The cause (main's home branch of `StreamServer.broadcast`, unchanged since 0.6.2).** A delta dropped because more than
two messages waited asked the encoder for a keyframe at once, with no spacing; the keyframe that came was always sent,
with its parameter sets, whatever was queued. On a link that is behind for any reason the stream becomes every other frame
a keyframe, sent to every device, and the queue in Network.framework (in Sill's own memory) grows until the 4 s drain
backstop, which a link that takes a frame now and then never meets, or until the Mac gives out. The encoder is shared, so
one slow connection's requests made the stream keyframes for every device. Away from home all of this was bounded since
PR #34 (`paceRemote`); home was left without it on purpose then, a cable or good Wi-Fi being assumed.

## Two fixes and the comparison (compare-443, 2026-11-26)

- **#432** (FramePacing, one rule for both routes) bounded #359 but kept main's message rule for deltas, so on #442's
  links the followers of a big keyframe were dropped and the device waited 2 s: 1.5 and 1.3 fps with 2.5 MB keyframes on
  20 and 40 Mbit/s, about 2.2 s frozen after each short pause at 120 fps.
- **#443** (HomePacing, home only; `paceRemote` untouched) holds a keyframe's followers up to 512 KB, sends a recovery
  keyframe only onto a drained queue, pairs parameter sets with the keyframe they belong to, asks for a recovery keyframe
  only once the queue is idle and at most every 0.25 s, retries a request the encoder ignored, and runs the drain backstop
  at the sweep too. It fixed #442's case (59.8 fps where #432 showed 1.5) and bounded #359. It lacked a hard ceiling and
  one line per dropped device; spacing beside a device that keeps up (the calm one got 1.00 keyframes a second beside a
  6 Mbit/s one; five slow ones asked 2.83 a second); and it queued more on links slower than the stream (710–865 KB, about
  a second more frame age than #432, 35–57 sound packets skipped where #432 skipped 0–3).
- On good links (300 Mbit/s and loopback, 60 and 120 fps) neither differed from main in anything a person could see.

## What this branch is

1. **#443 merged as it is** (3400da95, its commit 2957a885 with no line changed), so GitHub shows #443 merged when this
   lands.
2. **The pacing harness at home** (from #432, `Scripts/pacing`): the home cases, `--max-seconds`, several devices at once,
   the host's memory each second, the comparison's cases as gates, a second relay for one slow device beside one that
   keeps up, `--home`, and the queue line (`instrument.py`: the largest queue each client reached, put into each side's
   copy of StreamServer.swift by build.sh, never into the repository) with the harness's own `hx.ask` and `hx.key`.
3. **The ceiling and one line per dropped device** (from #432; `Backlog`, pure): a device whose connection holds more
   than 64 MiB at any time, or whose oldest frame not taken has waited more than 10 s at home or 30 s away (after the
   8 s and 15 s graces), is dropped beside the drain backstop as before (4 s / 15 s, on #443's one drain clock); once, with
   one line, its connection cancelled, and an `evicted` flag that every frame, the sweep, the sound, the tick and the
   pointer's kind 26 look at, so nothing more is queued for it until its state handler forgets it. Away, `paceRemote` is
   untouched: only the ceiling and the flag reach a remote client.
4. **Spaced requests** (from #432, in #443's `HomePacing.Requests.due`): a device whose wait began after 2 s without a
   loss (a one-off) asks as soon as its queue has drained, as #443 did; one that keeps losing frames asks at most every
   2 s, and while another home device has lost nothing for 2 s only once 4 s have passed since the last request and since
   the last keyframe of any kind (the encoder's own interval). #443's 0.25 s between any two requests, its wait while
   another home client takes a keyframe, and its retry of a request the encoder ignored stay.
5. **A time cap** (from #432's `homeLate`): with no keyframe in flight, a frame other than a first keyframe is dropped
   once the oldest frame not taken has waited more than 1 s, counted from when the keyframe ahead of it was taken if that
   is later (`Backlog.FrameTimes.lateWait`, by the clock of system uptime). While a keyframe is still being taken the cap
   waits and #443's 512 KB hold alone bounds its followers, so a Retina keyframe that a hotspot takes in a second does not
   make its own followers late.
6. **The encoder's own keyframe not dropped for a thumbnail pass**: #443 dropped a periodic keyframe while more than two
   messages of any kind waited; it now counts frames, not messages (the 256 KB budget, a keyframe in flight and the time
   cap still hold it).
7. **The checks** (`Tests/checks/home-pacing`): pieces 3 to 6 at their edges, #443's cases moved to the new terms, and
   #432's model of a connection in virtual time carried over for the home rule (6 Mbit/s, five connections, links that
   carry the stream, a hotspot, a stall, a slow device beside a fast one, still windows, a dead link, a link far too slow).

Nothing on the wire changes (nothing under `Sources/StreamProtocol`), and no new statistic. The CLI's stdout changes only
in one new line, printed when a device is dropped past the ceiling: "Client too far behind (64.1 MB queued for it, its
oldest frame waiting 12 s), dropping: …"; the drain backstop's line is word for word as before, now printed once per drop.

## The numbers, with their reasons (Noah's to confirm)

| Number | Value | Why |
|---|---|---|
| Ceiling, bytes | 64 MiB, any device, any time | Twice the largest frame a device takes (`StreamMessage.maxFramePayload`, 32 MiB). The rules keep a queue to a few MB; this is the hard bound whatever they let through (a restart's first keyframe, the catalog, thumbnails). |
| Ceiling, oldest frame's wait | 10 s at home, 30 s away, after the 8 s / 15 s graces | Home: ten times the time cap and past the 4 s drain backstop. Away: twice the 15 s backstop and above the ~24 s remote pacing can hold on a 0.3 Mbit/s link (issue #427). |
| Calm (keeps up) | no loss for 2 s | A loss after 2 s without one is a one-off; the same 2 s as the spacing. |
| Spacing, a device that keeps losing frames | 2 s | The away rule's number since PR #34 (#432 measured it at home). |
| Spacing beside a calm home device | 4 s, and 4 s after any keyframe | The encoder's own interval (HEVCEncoder's `fps * 4` frames): a slow device gives one that keeps up no more keyframes than the encoder would; each Retina keyframe is a 50–100 ms hitch on a device that did not need it (2026-09-22, the trackpad stutter's cause 2). |
| Least time between two requests | 0.25 s (#443's) | One keyframe serves every device that waits. |
| Time cap at home | 1 s, from the keyframe's taking, not while one is taken | A link that holds a frame a second cannot carry the stream; Wi-Fi's dozes and AWDL's spells hold one 0.1–0.3 s. |
| Idle mark before a request | 32 KB (#443's) | Covers a full sound queue (~19 KB): sound never starves recovery. |
| Unchanged | #443's 256 KB budget, 512 KB hold, 128 KB slack; main's two-message rule for deltas; the 4 s / 15 s backstops | As before. |

## What each piece did, measured (the pacing harness on 127.0.0.1, its fake encoder; one run each)

Main is 22ab5a3e and #443 its commit as it is, both from hold 1 (the "before" column); each piece is the branch at that
piece's commit, from hold 2. Frame age is the device's, the median of its seconds' medians / the worst; the queue is
the largest Sill held for the device after 10 s (the harness's queue line); "keyframes" are those asked of the encoder
and those the device got, a second.

- **Piece 3, the ceiling and one line per drop** changed nothing while links live (homeslow: 16.1 fps and 163 KB on the
  piece, 16.5 and 163 KB on #443) and dropped each dead connection once, with one line ("not draining", as before): 1 for
  homeslow, 5 for homefive's five connections. The flood of #359 (258 lines in 4 s) did not reproduce on loopback on any
  side, so "once" is by construction (the `evicted` flag), not by measurement. The model of the check drops a dead link
  once at 24.6 s and a 0.15 Mbit/s link as too far behind at 10.1 s, its oldest frame 10.0 s old.
- **Piece 4, spaced requests**, did most of the work on links slower than the stream, by letting the path's hidden
  buffer drain before the next keyframe instead of asking again at once:

  | | #443 | piece 4 |
  |---|---|---|
  | #359's stream through 6 Mbit/s | 16.7 fps; 1.00 keyframes/s; queue 865 KB; age 2.3/2.6 s | 20.2 fps; 0.49/s; 250 KB; 1.2/1.9 s |
  | five connections, each on 6 Mbit/s | 15.9 fps; 2.73 asked/s; 804 KB; 2.2/2.8 s | 20.2 fps; 0.50/s; 250 KB; 1.4/2.0 s |
  | the device on 300 Mbit/s beside one on 6 | 1.06 keyframes/s | 0.25/s (the encoder's own) |
  | the one on 6 beside it | 16.9 fps; 2.7/3.1 s | 13.8 fps; 1.1/1.9 s |
  | the same at Retina sizes (1.5 MB / 83 KB): the fast one; the slow one | 0.36/s; 2.8 fps, 4.2 s | 0.28/s; 1.9 fps, 2.3 s |
  | 1.5 MB keyframes, 31 KB deltas, 30 Mbit/s | 39.4 fps (60.5 in the comparison) | 60.4 fps |
  | 2.5 MB keyframes, 31 KB deltas, 40 Mbit/s | 60.8 fps (33.4 in the comparison) | 60.0 fps |
- **Piece 5, the time cap**, changed nothing measurable where piece 4 already spaced the requests (6 Mbit/s: 20.2 fps,
  250 KB, 1.26/1.85 s on both); it is the backstop for what the byte rules let through. It kept #442's hotspot case
  smooth: 2.5 MB keyframes, Low's 8 KB deltas, 20 Mbit/s: 61.1 fps, the worst frame 1.0 s (#443: 60.9 fps, 1.5 s). With
  pieces 4 and 5 the sound stopped being skipped: 6 Mbit/s 0 packets skipped and 0 gaps (#443: 35 and 2), 20 Mbit/s with
  two 0.5 s pauses 54.8 fps and 0 skipped (#443: 21.4 fps and 27). 4 and 9 Mbit/s: 12.1 and 29.1 fps, 250 KB, 2.2/3.0 and
  0.9/1.3 s (#443: 11.1 and 23.3 fps, 865 KB, 3.6/4.2 and 1.4/1.6 s).
- **Piece 6, the encoder's own keyframe through a thumbnail pass**, showed no effect in four good-link runs (the
  coincidence it fixes did not happen in them); they read as main's: 60.0, 120.0, 60.0 and 119.9 fps (main 60.0, 119.9,
  60.1, 119.7), 0.00–0.10 keyframes asked a second (main 0.00–0.13). Kept: by reading it removes a loss of two frames and
  a keyframe, and it lets nothing more queue than a recovery keyframe may.

## Choosing the time cap (piece 5)

Measured from each frame's handing over, a 1 s cap would make a Retina keyframe's own followers late on a phone's
hotspot (2.5 MB at 20 Mbit/s takes about a second to leave Sill), and it would cut that case to a keyframe and a few
frames each time (a model of the path, below: 15.5 fps at a 0.5 s cap, two drops at 1 s). So the cap waits while a
keyframe is still being taken (#443's 512 KB hold bounds its followers then), and counts a follower's wait from when the
keyframe ahead of it was taken. The harness: the hotspot case 61.1 fps with the cap; the slow links as with piece 4
alone. A shorter cap than 1 s bought nothing in the model on any slow link, because once requests are spaced the queue
does not hold a second of frames anyway; 1 s is #432's number and is kept.

## A risk the harness cannot show: the path's hidden send buffer

What Sill hands its connection and the kernel has not sent yet is invisible to it; on loopback the harness's path holds
about 1 MB of it (the host's send buffer and the relay's), and macOS lets a real connection's grow from 128 KB to 4 MB.
A model of the path (Sill's queue, a kernel buffer of K bytes, the link; `sill-handoff/next/home-pacing/run1/model`, the
same rule as the check's model) shows that the 2 s spacing for a device that keeps losing frames is better than #443's
0.25 s when K is about 0.8 MB or more, and worse when it is 0.5 MB or less, where the device's frames come in short
bursts 2 s apart:

| K | #443's spacing (0.25 s) | this branch (2 s) |
|---|---|---|
| 128–256 KB | 17 fps at 6 Mbit/s; 33 fps with 1.5 MB keyframes on 30 Mbit/s (1.85 keyframes a second) | 3–9 fps; 9 fps (0.53 keyframes a second) |
| 512 KB | 17; 33 | 10; 60 |
| 1 MB (the harness) | 17 fps, 1.9 s behind; 33 | 20 fps, 1.0 s behind; 60 |
| 2 MB | 17 fps, 3.3 s behind; 60 | 20 fps, 2.4 s behind; 60 |

With a small buffer neither is good (#443's 33 fps there is mostly forced keyframes, which the real encoder blurs). Which
K a Mac's connection reaches on Wi-Fi under a backlog is not measured; #432's notes expected it to grow (up to 4 MB). A
1 s spacing would keep the 30 Mbit/s case at 60 fps from 512 KB up and give 17–18 fps in the small-buffer rows, but would
lose the gain on slow links (17 fps and 1.9 s behind at 6 Mbit/s with 1 MB, as #443). Noah's first test below, a
phone's hotspot, shows which side a real link is on; the spacing is one number (`HomePacing.repeatSpacing`).

## Verified (2026-11-29, four holds on this Mac and CI)

- **Hold 1** (13:07–13:48): the pacing harness's 33 cases at home, main's StreamServer.swift (22ab5a3e) against #443 as
  it is, each host at most 53 s on 127.0.0.1 (the "before" column; the comparison's figures reproduced, run to run).
- **Hold 2** (13:49–14:08): each piece's commit on its own cases; `Tests/checks/home-pacing` 170 of 170 (the model's
  figures above among them), its 67 mutants all caught, `Tests/checks/link-judge` and `Tests/checks/repo-rules` passed.
- **Hold 3** (14:21–15:11, after merging main at 2b2efe0a, where StreamServer.swift had not changed): the 14 away cases,
  main against this branch: every gate passed and every case's frames a second the same within 0.3 (stillend, a stream
  bigger than its link, 7.2 and 6.5, its drops, keyframes and still spells the same); `swift build -c release` in 74 s
  (only CaptureProbe's old warning); H2, main's CLI (built from `git archive` of 2b2efe0a in the same hold) against this
  one, both synthetic hosts on 127.0.0.1: idle 10 lines each and with one Desktop client 35 lines each, identical with
  digits masked, the [1s] lines naming the same statistics; `Tests/checks/run-all.sh` all passed (841 s).
- **Hold 4** (20:34–21:05; the head 40f52d73 on all 33 cases at home, one run each, and the good links a second time
  on main and on the head; the Mac's load 7 to 18 from another branch's mutants): every case a link cannot carry stayed
  bounded (the largest queue 3.0 MB, where main passed 400 MB in 17 cases), with more frames a second than #443 as it
  is, or the same, in all but five (6 Mbit/s: 20.2 fps and 1.2 s behind against 16.7 and 2.3; five connections 20.2
  against 15.9; #442's 30 Mbit/s case 60.5 against 39.4), no sound packet skipped where #443 skipped 27 to 35, and
  the good links, a cable and loopback at 60 and 120 fps as main's on both runs (60.0 and 60.1, 120.0 and 120.1, 60.0
  twice, 119.9 and 119.8). The five: a slow device beside one that keeps up (14.2 against 16.9 fps, and 1.4 against
  2.8 at Retina sizes: the 4 s spacing's price), a still window on 6 Mbit/s (11.8 against 12.7), `h442k25at40mid`
  (57.4 against 60.8) and the freeze below. The "this branch" figures in the pull request are this hold's.
- **Found by hold 4: about 2 s without a frame after a short pause at 120 fps.** `gpause300x120` (150 Mbit/s of video
  on 300 Mbit/s, pauses of 0.1, 0.2, 0.3 and 0.15 s): after each of the last three the device got 19 frames, then
  none for a whole second, then about 98, so 100.7 fps over the run where #443 as it is showed 117.8 (dips of a few
  frames) and main passed 400 MB. The host's lines say why: the keyframe asked for right after the pause did not
  reach the device (`hx.ask 1`, `net.dropped 2`, then `net.waitKey 120` for a second), and the next request waited
  out the 2 s spacing (`HomePacing.repeatSpacing`), where #443 asks again after 0.25 s. The same pauses at 60 fps
  (`gpause300`, `gpause50`) and on 600 Mbit/s (`gpause600x120`) cost what they cost on #443. Whole seconds without
  a frame, head against #443, in the other cases that differ: beside a device that keeps up 12 against 1 (31 against
  20 at Retina sizes), a still window on 6 Mbit/s 13 against 9 (11 against 9 with sound), sound on 20 Mbit/s with
  pauses 4 against 1 (at 49.1 fps against 21.4), `h442k25at40mid` 1 against 0. So the model's small-buffer rows
  (above) are not the only place the 2 s spacing shows: a repeat that fails costs 2 s. Changed since: "The quick
  repeat" below.
- **CI** on the pull request (#450): Build and check passed at eb19807c (the merge of main).

## The quick repeat (2026-12-07, after hold 4)

- **Why the first keyframe after a pause is lost.** In `gpause300x120` on the head every pause that cost a second shows
  the same lines: `hx.ask 1`, `net.dropped 2`, and the host's queue peaking at 2,624,070 bytes, the 2 MB keyframe and
  four 156 KB deltas. The keyframe is asked for as soon as Sill's own queue has drained (`idleBytes`), but the path
  below it (the host's send buffer and the relay's, about 1 MB) is still full of what piled up in the pause, so the
  kernel takes the keyframe slowly; its followers pass `holdCap` (512 KB, three such deltas), the fifth is dropped, and
  the device needs another keyframe, which waited out `repeatSpacing`. #443 asked again after 0.25 s and got through,
  the path drained by then. Asking later instead would need to see the kernel's buffer, which Sill cannot.
- **The rule** (`HomePacing.quickRepeats`, `quickLeft`, `asksSoon`): a loss after 2 s without one (a one-off) brings one
  quick repeat besides its first request: the next request may go at `keyframeSpacing` (0.25 s) instead of 2 s (or 4 s
  beside a calm device). It is kept when a keyframe ends the wait (what is lost next may be that keyframe's followers),
  spent by the next request (the frame's or the sweep's), and a loss before the device keeps up again brings no new
  one. A device that keeps losing frames gets at most one extra keyframe per spell, at its start.
- **How many.** The model of the path (`sill-handoff/next/freeze-fix/model`, run 1's with the rule), `gpause300x120`:

  | path buffer | none (the head) | one quick repeat | two |
  |---|---|---|---|
  | 512 KB | 112.7 fps, 1 s without a frame | 117.6, 0 | 117.6, 0 |
  | 1 MB (the harness) | 102.1 fps, 3 s | 116.8, 0 | 116.8, 0 |
  | 2 MB | 107.9 fps, 2 s | 117.7, 0 | 117.7, 0 |

  A second quick repeat gains nothing there and costs where the repeat fails for the same reason as the first (2.5 MB
  keyframes on 40 Mbit/s: 60.0 fps with none or one, 55.8 with two), so one. The model's other cases with one: the
  pauses at 60 fps and at 600 Mbit/s unchanged; #359's slow links 20.1 against 20.3 fps, 0.53 keyframes a second both;
  beside a calm device 0.29 keyframes a second both; #442's 30 Mbit/s pauses 52.9 against 51.4 fps (2 and 3 s without a
  frame), with sound on 20 Mbit/s 51.5 against 50.9 (2 and 1).
- **The check:** the quick repeat's cases (granted, kept through the keyframe, spent by a frame's or the sweep's request,
  not granted again before it keeps up), the pauses at 120 fps in the model (no second without a frame), and the slow
  device's requests with its quick repeat; mutants HP49–HP57, HP36, HP37, HP42 and HP43 moved to the new lines.
- **Measured:** hold 1 of `sill-handoff/next/freeze-fix` (the fix on the 14 cases against hold 4's runs of the head).

## Not verified, and why

- **A real device, a real link, the hardware encoder.** No device here, and the encoder is off limits while Noah may be
  streaming: everything is the harness's fake encoder on loopback and the check's model. The real encoder squeezes forced
  keyframes under its rate (#442's blurry picture), which moves sizes, not shapes.
- **The path's hidden buffer on a real link** (above): the harness's is about 1 MB; whether a Mac's connection on Wi-Fi
  under a backlog holds less, where the 2 s spacing starves a slow device, is only modelled.
- **The flood of "dropping" lines** (#359: 258 in 4 s) did not reproduce on loopback on any side; one line per drop is
  by construction (`evicted`).
- **The coincidence piece 6 fixes** (the encoder's own keyframe in a thumbnail pass) did not happen in the four
  good-link runs; its effect is by reading and the check.
- **Sill.app's TLS home door and the USB cable**: the same home rule (every `.home` route), not run (agents never run
  Sill.app).
- **Repeats**: one run per case and side; the good links' single losses are small counts.

## Still open (not part of this)

Whether a second connection from the same device is refused or folded (#359's five windows; #432's four choices in
`docs/steps/2026-11-24-home-backlog.md`): each connection still gets a copy of the stream, now each bounded.

## What only Noah can do, shortest first

Only Sill for Mac changes; the iPhone and iPad apps need nothing new. Each test needs this branch's Mac build installed
the usual way.

1. **The phone's own hotspot (issue #442's case), about 5 minutes.** A phone's hotspot carries a few tens of Mbit/s and
   a Retina window's keyframes are big; on main one passing jam turned the stream into keyframes only. This build should
   stay smooth. It also shows whether a real link's hidden send buffer is large enough for the 2 s spacing (the risk
   above). Turn on Personal Hotspot on the iPhone 15 Pro and join the Mac to it; open Sill on the iPhone, pick a detailed
   window at Pro or Balanced with Retina and a clock with seconds in view; scroll steadily for 30 s, stop, wait 30 s, twice.
   Failure: the picture blocky or coming in bursts a second or two apart, the clock falling behind, "can't keep up", or
   the connection dropping. Expected: smooth, the clock current.
2. **A slow link (issue #359's case), about 5 minutes.** A link slower than the stream must not let Sill pile video up in
   its memory. On the iPad mini turn on Network Link Conditioner (Settings › Developer) at 6 Mbit/s down; stream the
   Desktop at Balanced and scroll for a minute, with Activity Monitor showing Sill on the Mac and a clock in view.
   Failure: Sill's memory climbing by megabytes a second, or the delay growing. Expected: memory flat, the picture choppy
   (about 20 frames a second), about 1–2 s behind and not growing.
3. **Two devices, about 5 minutes.** One slow device must not make the other stutter: they share one encoder. The iPhone
   on normal Wi-Fi, the iPad mini through the 6 Mbit/s profile, both on the same window; scroll and watch the iPhone.
   Failure: the iPhone hitching about once a second (#443 as it is gave it a forced keyframe a second). Expected: no
   more than once every 4 s.
4. **Sound, about 5 minutes.** A held video queue made the sound wait too. As in test 2, with Send Audio on and music
   playing in the streamed window; listen on the iPad. Failure: clicks or gaps. Expected: none (the harness skipped no
   sound packet where #443 skipped 35).
5. **Good Wi-Fi, a few minutes.** On a link that carries the stream nothing should change. Use Sill normally at Pro, then
   at Extreme at 120 fps, scrolling and typing. Failure: any stutter main does not have. Expected: none.
6. **Close the draft #432** once this is merged (its pieces are here).

## Where things are

- `sill-handoff/next/home-pacing/run1/`: the holds' scripts and logs; `before/` (hold 1: main as base, #443 as new),
  `pieces/p3`–`p6` (hold 2), `away/` (hold 3), `final/` (hold 4); `table.py` (the side-by-side table), `driver.py`
  (one build's runs), `model/` (the Python model of the path and its sweeps), `h2.py`.
- The comparison of #432 and #443: `sill-handoff/next/home-backlog/compare-443/` (REPORT.md, runs/).
