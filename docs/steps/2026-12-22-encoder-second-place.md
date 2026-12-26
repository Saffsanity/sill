**The Mac's hardware encoder keeps its full speed: told to expect 60,000 frames a second, and given a second frame at 90 a second and up (begun 2026-12-22, branch `encoder-ready-rate`, from `test-build-071` at 2eb974838, main merged at 0c776bc5e).**

The name is the one the code's comments cite; the branch is `encoder-ready-rate`. It stands on the tested build (#581),
not on main alone.

**What was wrong.** On a large Virtual Desktop (2804×1700, an iPhone Duo's inner screen) the hardware encoder ran well for
three seconds, then slowed for good. At 60 a second a frame went from 12.2 ms to 23 to 25 ms, so 40 to 44 frames of 60 were
sent. At 120, one frame at a time, 120 became 94 to 98, later 86 to 92.

**The cause, as measured.** VideoToolbox's hardware HEVC encoder goes slow after exactly three seconds' worth of frames at the
rate it is told to expect (`kVTCompressionPropertyKey_ExpectedFrameRate`): 90 frames told 30, 180 told 60, 360 told 120,
3,000 told 1,000. It happened in every session. Apple documents none of this.

| told | 2804×1700 |
|---|---|
| 60, at 60 fps | 12.2 ms a frame, then 23 to 25 ms: 40 to 44 of 60 |
| 10,000 to 65,536, at 60 fps | 60 of 60 at 12.1 ms |
| 30,000, at 120 fps, one frame inside | 120 of 120 at 6.5 ms |
| 100,000 | slow within 2 s |

The bits a second stay the same (16 Mbit/s of the same picture either way). Telling it again mid-stream does not help, and
raising the rate after the first frame helps only in part.

**What changed**
- `HEVCLevel` (new): a hardware session is told 60,000. The software encoder is still told the stream's own rate, since it
  takes its budget and speed from it.
- The high rate changes two bytes of the stream: the tier and the level in the VPS and the SPS (it says level 8.5, "no
  limit"). Sill puts back what the stream's size, rate and bitrate ask for by the standard's table. Of 17 streams compared
  with what the encoder declares itself when told the true rate, 16 agree; at 60 fps and 300 Mbit/s it says Main tier 7.1
  and Sill says High tier 6.1. A set that cannot be read goes out as it is.
- `EncoderSecondPlace` (new): a hardware session at 90 fps or more may hold two frames inside VideoToolbox. It serves them one
  after the other, so it sees the capture's rhythm and not its own. Under 90, and in software, one as before.
- `EncoderSlowState`, the safety net: slow was 25 ms a frame or more, which this size never reached clearly (23 ms at 60,
  12.6 at 120). Now, while a session returns at most nine tenths of what is captured, slow is anything longer than the
  capture's own interval. The net is still needed: told 60,000, the slow ways would begin after 180,000 frames (25 minutes
  of unbroken motion at 120, 50 at 60).

**Tried and taken out**
- Telling the encoder twice the stream's rate, at least 240: no gain in real use. The cause above explains why.
- Evenly spaced timestamps: no gain in real use.
- A rule that closed the second place while frames took long: closing it is what brought the slow rhythm back.

**Switches, for comparing on one Mac** (docs/BUILD-AND-RUN.md; neither shows in Settings): `Sill.encoderExpectedRate` =
`stream` and `Sill.encoderSecondPlace` = `off`.

**Verified** (one Mac: M2 Pro, macOS 27.3.1)
- The bare encoder for 900 s at 120, one frame inside, told 60,000, 30 Mbit/s: 894 seconds with 118 frames or more, 6.73 ms a
  frame on average. The six others lie between seconds 199 and 674. Only this summary was kept, not each second. A first
  attempt was cut off after 45 s and its last two seconds read 85 and 63 frames; why is not recorded.
- Sill itself on a loopback test host, 2804×1700 at 60, three runs of 45 s: 59 to 61 encoded in every second, none dropped.
  The same three runs with only the new net lost frames in 33 of 44 seconds each, most at 40 to 42 of 60, with a new
  session about every 11 seconds.
- Sill itself at 120, two runs of 75 s off a 120 Hz virtual display: every captured frame encoded, none dropped. The capture
  mostly gave 104 to 113 a second, not 120, and in one run 59 to 73 for about 18 seconds. Two places were open, so these runs do
  not show what the expected rate alone does at 120 inside Sill.
- One place against two in a real stream to an iPhone Duo over the cable, 120 and 300 Mbit/s, before the expected rate
  changed: 94 to 98 encoded of 120, against 119 to 121 of 119 to 121 at 8.3 ms.
- Checks, run again after main was merged: `hevc-level` 129 and 44 of 44 mutants, `encoder-slowstate` 2,819 (35 of 35 mutants
  before the merge, which changed nothing it reads), `encoder-mailbox` 96,700. Its mutants, rewritten when the closing
  rule was taken out: 37 of 38 on 2026-12-23. The one that lived changed nothing that can happen (a second guard: one frame
  has just come out, so there is room), so mutants.py names it as left out and has another of the same line, caught.

**Not verified**
- Any other Mac: Intel, M1, M3, M4. The three seconds and the 60,000 were found on one M2 Pro. Any macOS but 27.3.1.
- Other sizes than 2804×1700, but for the levels the encoder declared.
- The bare encoder with 60,000 at more than 30 Mbit/s.
- A decoder other than Apple's reading the level Sill writes. It is what the stream needs by the table.
- 25 minutes of unbroken motion at 120, where the net would have to step in.

**Open**
- The capture itself falls to about 60 for 10 to 30 s now and then on the held 120 Hz test display, in every version tried.
- Whether the second place is still needed: told 60,000, the bare encoder keeps 120 with one frame inside. Two cost up to
  one turn of waiting when a picture is too large for the rate.
