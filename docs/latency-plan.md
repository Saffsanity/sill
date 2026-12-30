# The whole delay: from the Mac drawing something to the device's screen

Noah, 2026-12-22: "Can we have another agent measure our E2E latency somehow? On a cable and wifi".

Until now only parts were known (a frame's time in the Mac's encoder, its way here, its decoding), each by another count. This
measures the whole at once: a window on the Mac writes the time into the picture, and the device reads it back out of the picture its
screen shows. **No figure of a real device is in here yet**: the first run is Noah's (below, "A run").

## How

1. **The Mac's window** (`Scripts/latency/codewindow.swift`, a tool started by hand, not part of Sill.app). At each refresh of the display
   it is on, it draws the Mac's clock as black and white squares (Sources/StreamProtocol/LatencyCode.swift): the time to a tenth of a millisecond, the
   wait to that display's refresh by macOS's word, the clicks it had and how long ago the last was, and 16 bits that check them.
2. **The device** (`-SillLatency 1`, DEBUG builds; iOSClient/LatencyTest.swift) reads the code of each picture as the screen takes it:
   - **iOS's layer**, which Sill uses unless Picture Smoothing is on: at each refresh, the picture iOS says is on the screen
     (`displayedPixelBuffer`, which answered on Noah's Duo on 2026-12-22).
   - **Sill's renderer** (Picture Smoothing's): each drawable's own time on the screen (`presentedTime`), and with it every part:
     which frame a picture came in, when that arrived and when it was decoded.
3. **The two clocks.** Sill did *not* have their distance: "frame age" took the two clocks as set alike (until 2026-12-30), and a pong only repeats the
   device's own time. So: each message carries the Mac's time as it leaves; the quickest of ten seconds' small ones is their distance plus
   the way here, and half the quickest ping's round trip is taken for that way (`LatencyMath.Clock`). No change on the wire or the Mac.
4. **A tap.** A click in the window counts in the code. The device knows when iOS sampled the finger (`UITouch.timestamp`), the code says how
   long after the click it was drawn, and the screen says when the answer showed.

A run: Sill's renderer 8 s, iOS's layer 8 s, iOS's layer with Even Motion 8 s, with nothing of the test on the screen; then ten taps
with the device's own settings. The result stays on the screen, goes to the console and to Library/Caches/latency with every picture's times.

## How good it is

| Part | Known to | Why |
|---|---|---|
| to the Mac's refresh; captured and encoded | 0.1 ms | one clock, the Mac's |
| decoded; to the screen (Sill's renderer) | 0.1 ms | one clock, the device's |
| on its way; the whole | half the quickest round trip, plus 0.25 ms | the two clocks: about ±0.75 ms at a round trip of 1 ms, ±2 at 3.5. The test says its own |
| the whole with iOS's layer | the same, and up to one refresh (8.3 ms) on top until checked | iOS says which picture is on the screen, not whether it already lights. The run has a second count beside it, iOS's own delay ("iOS counts"): the two agree, or differ by a refresh |
| a tap, finger lifting to answer | 0.1 ms with Sill's renderer, else as the line above | the device's clock alone |

A clock that is set during a run is noticed and said. The quickest message is only quick while the picture's frames are small: with a
film playing beside the window no small one may come, and then there is no figure rather than a wrong one.

## What it cannot see

- **The screen lighting up.** The time is when the screen takes the picture. It is drawn from the top down over up to one refresh (8.3 ms at 120 Hz),
  and the pixels then need their moment: taken as 1 to 10 ms, not measured, no figure of Apple's found.
- **The finger being sensed.** iOS's time for a touch is its sample's. Before it: the wait for the sample (up to 8.3 ms at 120 a second) and
  the glass's own work. For the whole of a tap in an app on the phone itself, touch to light, DXOMARK measured 35 ms on
  the iPhone 17 ([Notebookcheck](https://www.notebookcheck.net/Apple-iPhone-17-iPhone-Air-and-iPhone-17-Pro-Max-fail-to-make-top-20-in-DxOMark-display-analysis.1150256.0.html));
  the sensing is a part of that. Taken as 5 to 20 ms, not measured.
- **A tap's wait for the finger to lift.** A tap is a tap only then, so the click goes at the lift; both times are given.
- **The Mac's side in finer parts.** From the Mac's refresh to the capture handing over is what is left of "captured and encoded" once
  the Mac's own figure (capture to encoded, a mean) is taken off.

To check it all once: a slow-motion video (240 frames a second: 4.2 ms each) of a real display of the Mac and the device side by side,
the window on that display (`codewindow --main`) and that display streamed. The digits under the squares are the same clock: their
difference in one picture of the video is the whole delay, less the Mac's own display's.

## A run

`Scripts/latency/build.sh codewindow`, then with the device showing its Virtual Desktop `.build/latency/codewindow` (it takes a display of
Sill's own and no other unless told). The device's Debug build, optimised as a real one is
(`xcodebuild … -configuration Debug SWIFT_OPTIMIZATION_LEVEL=-O`), started with `-SillLatency 1`.

## What was proved without a device

- Tests/checks/latency: the code, finding it, the clocks, the parts and the taps, against made-up runs whose every part is known.
- `Scripts/latency/build.sh survive`: 40 pictures at each of six bitrates from 40 down to 3 Mbit/s through the software HEVC encoder and back at 1402×850:
  240 of 240 read, none wrong.
- The stand-in Mac (`feed`) on loopback: its clock 4,321.5 s ahead and 6 ms each way, found back to 0.16 ms.
- `Scripts/latency/run.py`: the app's own test against the stand-in Mac in the agents' simulator, a verdict for each part. **Queued, not yet run.**
