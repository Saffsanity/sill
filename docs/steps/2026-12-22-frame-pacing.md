**An even picture at 120: repeated refreshes counted, and a cushion of one frame to try (2026-12-22, branch `frame-pacing` from `perf-120-device` at 4593b7b9).**

Noah, with #603 on his Duo: "definitely smoother but just a little microstuttering"; "Can we work towards making it flawless?" The
causes, the numbers and the model: docs/frame-pacing-plan.md.

- Counted: refreshes that repeated a frame, those the Mac skipped (by its stamps), the longest a frame stayed, frames never seen:
  Stats for Nerds, the console, kind 12's four optional fields. iOS's own "shown" cannot tell: it says 120 on a 60 Hz screen.
- The cushion (`-SillEvenPicture 1`), off: a refresh for each frame, one held at most, 8.3 ms at most. No row in Settings yet: a
  mockup for Noah first (his rule).

Decisions:
- The cushion fills by itself, when two frames first come for one refresh, not by a fixed delay: a link that needs none pays little.
- "Overtaken" is counted at the refresh a frame can be ready for, 4 ms after it arrived, so that it and the repeats agree.
- The Mac's client line (`paceWords`) says the four once #601 puts it there.

Verified: `frame-pace` with its mutants of the new file and the lines changed, `stats-for-nerds`, `compatibility`, `repo-rules`; the
app typechecks (simulator and device, Debug and Release). Not verified: anything on a real 120 Hz screen.

The first run on Noah's Duo (2026-12-22, 23:00): with the cushion 103 to 116 shown over Wi-Fi and 106 to 120 on the cable, without it 117 to
121. The two are not one count: iOS counts a frame that never showed only where it has a time. Supposed, not proved: 4 ms is too short a
lead, so the cushion did nothing. `-SillFrameTest even` now settles both on the device, and `-SillEvenLead` tries a lead in a session.
The cushion stayed off until the next run, below.

**Even Motion, later the same night.** Noah ran the frame test on his Duo (the table in the plan): without times iOS said 482 of 482
where 437 were seen; with times 436; leads of 4, 8, 12 and 16 ms lost 34, 29, 7 and 0; decoding 11.3 to 11.5 ms. Then a session at 16:
"The microstutter is so close to gone." His decisions: "Delay doesn't bother me right now. Build it as a switch that is on by default",
and the row's words. Built:
- The switch, Settings, Picture and Display, under Picture Smoothing, only on a screen faster than 60 Hz; `-SillEvenPicture` is gone.
- The lead is measured: the decoding time and half a refresh, up to the next half refresh (`FramePace.Lead`): 16.7 ms on that Duo.
- Every frame carries a time, so "shown" is true with the switch off too, and never over the screen's refreshes.
- Found on the way: Sill's renderer with two drawables showed exactly half of 120, with three exactly three quarters. Three now on a
  fast screen, and a frame waits decoded, not in a drawable. Not yet run on a device.
- The cushion no longer lets go by itself while the picture moves: that was a frame lost each time.
Not in the tour: it lists no row of this kind (Picture Smoothing and Stats for Nerds are not in it either).
