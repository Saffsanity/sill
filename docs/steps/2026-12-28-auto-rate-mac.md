**Automatic Frame Rate, step 2: the Mac runs it, for a device that asks (2026-12-28, branch `auto-rate-mac` on `auto-rate-rule`).** The plan's second step
(docs/auto-frame-rate-plan.md). A choice that is off: no Settings row asks for it yet, only a Debug build by `-SillAutoFrameRate 1`.

- **The wire**: `autoFrameRate`, optional, in the viewport (the device asks) and in kind 16 (this Mac can); "link" in Stats' `heldBy`. Nobody else hears or says anything new.
- **The server** hands each second of such a device to the coordinator (`onClientSecond`), with its usual picture's age and what a keyframe that crossed showed of the speed.
- **The coordinator** (`autoSecond`) keeps what each device asks (`clientFPS`) apart from what it counts as asking now (`askedNow`), which the rule may lower. A step is then a change of
  Frame Rate like any other: the same `select`, the same paces for a device beside a faster one.
- **When not** (`AutoFrameRates.Now`): while the stream starts for anything else, a setting or a flip waits for its restart, the Virtual Desktop is made, sized or followed, an encoder
  hung, a device records, a Connection Test runs, the Mac is locked or nobody looks. Those seconds do not count, nor the two after.
- **A person's change wins**: a rate picked on the device or the Mac's Frame Rate starts the rule again from that rate, at once; another Quality keeps the rate and judges again.
- **Sill's own display for a window keeps its rate** (`stageRate`): it was made at the stream's rate, so a step would have made it again, and the window would have gone home and come back.
- **A recording** is not stepped: another rate comes with other parameter sets, which end the video's part (RecordingPolicy.endsPart), so one video would have become two.
- **A device that left a moment ago** no longer holds the stream at its rate while Automatic holds one lower: it may be the same device, back on the same connection.

**Before and after**, on the server's own made-up link (Scripts/pacing, one run of 60 s each, seconds 20 to 59: pictures shown a second, how old the usual one is; no encoder):

| Link, Mbit/s | From 120: fixed | Automatic | its steps | From 60: fixed | Automatic | its steps |
|---|---|---|---|---|---|---|
| Balanced at home, 20 | 12, 182 ms | 58, 33 ms | 60 after 8 s; 120 tried at 40 s for 2 s | 60, 33 ms | 60, 33 ms | none |
| 10 | 11, 440 ms | 30, 46 ms | 60 after 8 s, 30 after 16; 40 tried at 48 s for 4 s | 11, 329 ms | 30, 47 ms | 30 after 8 s |
| 5 | 9, 804 ms | 11, 728 ms | 60, 30: too slow for Balanced | 11, 584 ms | 11, 712 ms | 30: the same |
| Low away, 5 | 40, 484 ms | 61, 72 ms | 60 after 8 s; 120 tried at 52 s for 2 s | 60, 34 ms | 60, 36 ms | none |
| 3 | 36, 1.3 s | 30, 124 ms | 60 after 8 s, 30 after 16 | 37, 1.0 s | 30, 45 ms | 30 after 8 s |
| 2 | 23, 2.0 s | 26, 2.4 s | 60, 30: too slow for Low | 24, 1.8 s | 25, 2.6 s | 30: the same |
| Balanced on 100, nothing for 0.1 s twice a second | 115, 8 ms | 120, 8 ms | none | | | |
| the same, 0.25 s once a second | 114, 9 ms | 120, 8 ms | none | | | |
| 100, but 10 from second 25 to 65 | 40, 455 ms | 43, 37 ms | 60 and 30 after 6 and 14 s; 40, 60, 120 again 6, 21 and 36 s after | | | |

A step: the stream starts again (nothing for 0.13 s here, as on a Mac's hardware encoder in the log), then a keyframe crosses (0.2 s for Balanced on 10). Where the new rate fits, the picture is
steady within 2 s at home; away, where more had queued, about 10 s on 3 Mbit/s.

**Found by the runs**: a bad second at the lowest rate has to stay bad, or 5 Mbit/s would have tried 40 for ever; and a keyframe's reading beside its own second's usual picture said 19 for 10
(that one waits behind it too), so tries came too soon: it is read beside the youngest usual one of ten seconds.

Scripts/pacing has `--auto`, Scripts/auto-rate-check/live.py runs the real coordinator. What is verified and what is not: the pull request says.
