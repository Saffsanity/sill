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

Scripts/pacing has `--auto`, Scripts/auto-rate-check/live.py runs the real coordinator. What is verified and what is not: the pull request says.
