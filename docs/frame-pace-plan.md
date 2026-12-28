# The picture against the screen: 120 frames a second on the device

Noah, 2026-12-22, on his iPhone Duo's inner screen, on the cable, Stats for Nerds on: "honestly framerates are surprisingly
low? Nowhere near 120fps on a wired connection to my Duo on the inside screen. Any ideas why? Closer to the mid 50s on
average in all views? I feel like this should be locked at 120fps no? … If you find a speedup, explain the percentage gain
you expect and prove it empirically." This is the device's half (branch `perf-120-device`); the Mac's is branch `perf-120`.

## What was found

**1. What the device asks for.** One function decides it, `StreamClient.wantedFPS`: the fastest rate of the screen
(`UIScreen.maximumFramesPerSecond`), or 60 in Low Power Mode and away from home. It goes in every viewport.

| Where the picture is | Asks | From |
|---|---|---|
| iPhone Duo, inner screen flat, sideways (935×567 points) | 120 | eleven saved consoles of Noah's Duo ("viewport: … 120 fps") |
| … upright (653×367 to 653×439), a third of it (453×283) | 120 | the same |
| … bent, as a laptop (653×439, room 669×455.5) | 120 | the same |
| … Full Screen on it (2852×2006 pixels on the Mac) | 120 | his Mac's log |
| the Duo's cover, upright (366×228), sideways (578×372), Full Screen (678×384) | 120 | the same consoles: both screens are 120 Hz ones |
| an iPhone with ProMotion; an iPad Pro | 120 | the screen's own rate |
| an iPad mini, any 60 Hz iPhone or iPad | 60 | the screen's own rate |
| an iPad on an external display | the display's | the screen the window is on. A window dragged from one screen to the other without a new size kept the first one's rate until the next turn: fixed (`StreamClient.secondClosed`) |
| Picture in Picture | what was asked last | nothing new is asked while only the floating window shows |
| Low Power Mode; away from home | 60 | on purpose: iOS holds the screen to 60; half the data |

A turn, a fold, a new size and a reconnect ask again through the same function, so none of them drops to 60. What did: the
Mac's own **Frame Rate** setting, changed from the Duo's Settings at 01:38:21 that night, after which every stream was 60 until
he put it back at 01:59. The panel now says so: "Mac at 60 (its Frame Rate setting)".

**2. What limits showing 120.** iOS holds an iPhone's screen to 60 Hz for an app that asks for no more. The app must say that it
may ask (Info.plist's `CADisableMinimumFrameDurationOnPhone`, there since September) *and* ask, with a display link's or an
animation's frame rate range. Nothing in Sill asked while it streamed: the picture is iOS's own video layer, which asks for
nothing. (Apple, "Optimizing iPhone and iPad apps to support ProMotion displays": "Core Animation won't access higher frame
rates (above 60Hz)" without both; iPads need neither.)

The proof that the Duo's screen ran at 60 under Sill is in the Mac's log: UIKit hands touches over once a refresh, and in 1,290
seconds of scrolling and 2,014 of moving the pointer on streams at 120 it never handed over more than about 60 a second (median
53 scrolls, most 65). So a scroll made at most 60 different pictures a second, whatever the rest of the way could carry.

**3. Nothing holds a frame back.** A frame is handed to iOS's video layer the moment its last byte is in, marked to be shown at
once; there is no queue of Sill's. It then waits for the decoder and for the screen's next refresh: up to 16.7 ms at 60 Hz, up
to 8.3 at 120. Two frames that come within one refresh: the newer one shows and the older is lost. No copy or conversion lies
between the decoder and the screen, but with Picture Smoothing (its renderer decodes to BGRA and draws in two passes).

**4. A flick's coast** went to the Mac in 60 steps a second on purpose ("no visible gain on a 60 fps stream").

**5. Stats for Nerds' "fps"** counts frames that arrived; its panel had iOS's own count of those it showed; nothing told
decoded from shown, nor why one was lost.

## What changed

- (Since 2026-12-23 the screen is asked for the stream's own rate, 60 for 60, and for its fastest only where it has none that
  fits: docs/frame-pacing-plan.md, "The screen at the stream's rate"; since 2026-12-27 it follows the pictures that arrive, "The screen after the pictures" there. What follows is how it was first.)
- **The screen is asked for its full rate** (FrameClock, `FramePace.ask`): a display link on the main run loop, its range 80 to
  120 with 120 preferred (Apple's own for full-motion pictures), only while the Mac streams at more than 60, only on a screen
  that has more, and only while something moves: four frames within 0.15 s, or the person's touch, and half a second after.
  A caret that blinks or a page being read asks for nothing, and the screen rests. It follows the screen the window is on. No switch of its own: the Mac's Frame Rate at 60, and Low Power Mode, turn it off.
- **A drag's moves go as they come** (`FramePace.MovePace`). Moves were held 8 ms apart by a timer; at 120 a second they come
  8.3 ms apart, some a little sooner than the last, so a good part of them would have waited and some been replaced. In a model
  (moves up to 2 ms early or late, the timer 1 ms late as iOS lets it be) 76% waited, 4.5 ms on average, and 7% were lost; now
  none waits and none is lost. Still 125 a second at most in the long run. Scrolls were never held.
- **A flick coasts at the screen's rate** on such a stream (`FramePace.coast`); as far and as long as before.
- **What became of each second's frames** (`FramePace.Counts`): came, decoded, shown, dropped, overtaken (a newer one came before
  the screen's next refresh), the screen's own rate, and with Picture Smoothing the time from arriving to the screen, by the
  screen's own word (`MTLDrawable.presentedTime`). Stats for Nerds shows them, the Mac's log can (ClientStats' five fields), and
  a Debug build prints them (`-SillFrameLog 1`).
- **Why the Mac streams slower than this screen shows** (`FramePace.reason`), after "Mac at 60": the Mac's own word where it
  says one (kind 58's `heldBy`), else what the device can tell.
- **The link and the Mac's frames** in Stats for Nerds (Noah, 2026-12-22): "Wired, 480 Mb/s"; captured, encoded, sent, skipped
  (encoder busy) and dropped (link busy) a second; a target held for the cable. From kind 58's optional fields, which #601 fills
  in; from an older Mac each is left out.

## The frame test

`-SillFrameTest duo` (Debug builds; FrameTest.swift): the device alone, no Mac and no network. It encodes a second of moving
picture with its own encoder, plays it in a loop through the stream's own path at 120, with the screen asked and not asked, by
iOS's layer and by Sill's renderer, then counts how often a dragged finger's moves are handed over. About 80 seconds; each
result stays on the screen and goes to the console.

## Measured on the iPhone Duo, 2026-12-22

This branch, merged with the keyboard flash fix, was installed on Noah's Duo at 22:23. Before it, over Wi-Fi at 2804×1700 and 120
with the link clean (Direct Wireless Connection off since 22:16): "The stuttering is much improved! But still there a little bit".
With it (22:28): "It looks incredible, definitely smoother but just a little microstuttering. Showing very close to rock solid 120
fps line that slightly dips … fluctuates between 120 and very small dips to 119 or 118."

His Mac's log, streams at 120 alone, seconds with 20 moves or more. UIKit hands touches over once a refresh of the screen, so the
moves a second are the screen's rate as Sill had it:

| | pointer moves a second: middle, 90%, most | seconds over 65 | frames that arrived a second, middle |
|---|---|---|---|
| both logs, until 22:20 that night | 57, 61, 65 | 0 of 793 | 92 |
| 22:16 to 22:23, the link clean, without this | 58, 60, 61 | 0 of 14 | 119 |
| 22:23 to 22:29, with this | 114, 120, 122 | 39 of 52 | 120 |

So as many frames came in the minutes before, and the screen could show about half of them. Expected: +100% moves a second;
measured: +97% (58 to 114). Scrolls: only 8 such seconds came, the best 71 against 64 before: more than 60, not yet proven at 120.
Not measured on the Duo: the time from arriving to the screen, and the screen's rate by its own clock (Stats for Nerds' "Screen 120
Hz"), which nobody has read out.

What is left, the dips to 118 and 119, has two causes, the Mac's own missed refreshes and frames that come late for theirs:
branch `frame-pacing`.

## Measured on the simulator

The agents' Duo, iOS 27.1, with a stand-in Mac on this Mac (Scripts/frame-check), 2804×1700, 16 seconds each in the middle. It
proves the counts and what becomes of the frames, never a device's speed: its screen is a 60 Hz one and its decoder this Mac's.

| | came | dropped | overtaken | decoded in, worst | arriving to shown, worst |
|---|---|---|---|---|---|
| 60, iOS's layer | 60 | 0 | 0 | | |
| 120, iOS's layer, asked | 120 | 0 | 60 | | |
| 60, Picture Smoothing | 60 | 0 | 0 | 9.7 ms, 21 | 12.4 ms, 23.3 |
| 120, Picture Smoothing, asked | 120 | 0 | 60 | 10.3 ms, 21.9 | 13.1 ms, 24.8 |

At 120 on a 60 Hz screen every other frame is overtaken, as it must be. **iOS's own "shown" does not know that**: it said 120
shown for that stream. It counts the frames its layer took, so without Picture Smoothing "shown" is right only beside "overtaken".
