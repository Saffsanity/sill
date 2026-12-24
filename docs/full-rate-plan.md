# Every animation at the screen's full rate

Noah, 2026-12-23, asked whether Sill's other animations should get what Settings got: "Every animation should support up to 120Hz
yes", and: "That should include the pill effects we worked on earlier this week (battery, circles, dots, etc)".

## What was wrong

An iPhone gives an app that asks for nothing 60 refreshes a second. SwiftUI asks for nothing and has no public way to
(docs/settings-pane-plan.md, "At the screen's rate"), so every animation of Sill's ran at 60 on a 120 Hz screen, but where the
stream's clock happened to ask (docs/frame-pace-plan.md). The styles round the iPhone Duo's camera asked for 15.

## The mechanism

One, in three small parts, and nothing written where an animation is used:

1. **The curves say when they move** (iOSClient/FullRateAnimation.swift). SwiftUI asks a `CustomAnimation` for its place at every
   frame. Sill declares `.easeOut(duration:)`, `.easeIn`, `.easeInOut`, `.linear`, `.spring(duration:bounce:)` and `.snappy` under
   SwiftUI's own names; a name declared in the app is the one the app's code gets, so each is SwiftUI's own curve inside a `Watched`, which
   tells `Moves` each time it is asked. `withAnimation` is declared the same way, to ask a frame sooner.
2. **The screen is asked while something moves** (`FullRate`, one a window, `runsAtFullRate()` in SillApp; `FullRatePolicy`): a
   display link that asks for the screen's fastest while an animation gives its place, a finger is down, rows a finger landed on
   go on gliding, or the pointer moves, and half a second after. Then there is no link and the screen rests.
3. **SwiftUI's own clock runs at that rate too** (`FastClock`, since 2026-12-24): while an animation runs, a point of colour above
   the screen goes along in the layout at 1,000 pt a second, for which SwiftUI asks its own display link for 120, and everything
   animated beside it is moved on at each of those ticks. "Why 58", below.

It adds to the stream's ask and changes nothing of it: of two links the screen runs at the faster, so a 60 fps stream still rests
at 60 while nothing of Sill's moves and no finger is down (the check plays a minute of it). Low Power Mode and heat stay iOS's; a
60 Hz screen gets no link at all.

## Why 58 (2026-12-24)

Noah, on his iPhone Duo with parts 1 and 2 and a beat in part 3's place (a number a view reads, changed at each tick, to have
SwiftUI draw): "Most animations feel like they're at 120 FPS. The only things that really don't are opening and closing settings and
opening and closing menus within settings". The count there: the screen at 104 to 113 Hz, asked for 120, and Settings' moves 57 to 59
places a second, every other refresh; a move of the stream screen's 104. Main's work for a refresh was 0.7 to 2 ms, so not that.

Read in SwiftUI itself (SwiftUICore, SwiftUI and UIKitCore of the iOS 27.1 simulator, disassembled):

- **An animation goes on only at the ticks of SwiftUI's own display link.** Whatever else has SwiftUI draw while that link waits for
  a tick (`ViewGraphHost.nextRenderInterval`), it draws with no time gone by: every place twice. So the beat did nothing, and took
  the drawing back from SwiftUI's own thread each time (`cancelAsyncRendering`). The simulator had said so on 2026-12-23: 120 beats a
  second, 57 places.
- **That link is asked for more than the default, 60, by one thing**: a view on its way to another place or size in the layout, at
  320 pt a second or more (120; from 160 on, 80), in `AnimatableFrameAttributeVFD` through `ViewGraph.NextUpdate.maxVelocity`. (Also
  by an image or a text that changes into another.) A geometry effect, an offset, a scale or a fade asks for nothing. Settings has
  moved by a geometry effect since `MovedWhole`; the bars and the picture move in the layout, which is why they ran at 104.
- A `TimelineView` says when it wants the next frame, not how many a second; `Transaction.animationFrameInterval` is Apple's own.

So `FastClock` moves something in the layout, fast enough, for as long as anything of Sill's is animated. It is public SwiftUI and
relies on what SwiftUI does with it: if that changes, moves are at 60 again and the count says so ("its clock not asked").

A simulator never asks (UIKit's `_UIUpdateAdaptiveRateNeeded` is false there), so only a device shows the rate.

## A move ends when it looks ended

SwiftUI's spring of "0.35 s" with no bounce looks at rest after about that and went on for 1.1 s on the Duo (64 frames), creeping by
less than a pixel. `.settling(duration:)` (`Settling`) is the same spring, over at 0.45 s: nowhere more than 4 pt off the old one on
951 pt of way, less than half a point a refresh as it stops. Settings' pane coming up, a menu's page and going back use it
(`Animation.settingsMove`). Closing is as it was, 0.25 s, eased; Reduce Motion's fade too.

What leaves takes no touch from the moment it is told to go (`AnyTransition.lettingGo`, SettingsPager.swift). SwiftUI keeps a view that
leaves until its animation is wholly over, and one moved by an effect the layout does not see is touched where it stood: a page gone
back from kept Settings' first screen from every touch for 1.1 s. The same held for Settings closing over the stream (0.25 s), the bars
going into Full Screen and a thumbnail's lights (a spring's tail, over the whole screen), the connect screen's cards, and for a fifth
of a second the Apps list, the tour, the pairing overlay and the chips. All let go; the check looks at every `.transition` in the app.

## What it covers, and how it was found

By reading iOSClient/ for every way a thing can move (`rules.py` prints the count at each run): 85 curves in 14 files, used by 52
`withAnimation`, 24 `.animation(_:value:)`, 2 phase animators; 49 transitions ride on them. That each of the 85 and the 52 is
Sill's own and not SwiftUI's was proven with the compiler: Sill's marked deprecated in a copy of the app, it warned at 85 curves
and 52 `withAnimation`, every one the text has. They are the Apps list and its drawer, the thumbnails' row (reordering, the
menu's wiggle), the text size slider, going into and out of Full Screen, its swipe in and its hints, the keyboard's and the
trackpad's comings and goings in Sill's layout, Settings, its pages and the swipe back, the tour and its cards, What's New, the
pairing overlay, the connect screen's cards and tiles, every chip and notice (files, clipboard, camera, unlock, the link's line),
Copied in Stats for Nerds, the name after a swipe round the camera.

By touch and glide, with no curve: the 10 scroll views and lists (the thumbnails, the key row and its snap to whole keys, the Apps
list, Settings, the icon and camera tiles, the tour's words, Stats for Nerds, the connect screen, Thanks), and all that follows a
finger: drags, the trackpad, the Touch Controller, the full screen swipe. The pointer Sill draws says itself when it moves.

By Core Animation: the styles round the camera, and the microphone's level, which goes along at the full rate whenever the screen
runs at it and else at what the screen gives, as before.

Not Sill's, so not asked for by name, but begun by a finger and so mostly under the ask: the system keyboard's own slide, sheets,
alerts, menus, switches' thumbs, spinners, symbol effects.

## The style round the camera

How each is driven: Core Animation layers with animations that repeat for ever, run by iOS's render server; the app does nothing
per frame. Ripples (the circles): 6 rings on the side, 6 to 10 upright, each a path that grows and fades. Dots: a layer for each
band of dots, a wave through their opacity. Sun Rays: 36 rays on the side in a wheel that turns, 40 upright, each swinging in
length. Mac Battery: drawn once and still; it stays so. Until 2026-12-23 all three asked for 15 a second (10 to 20).

What 15 looks like: on its side the rings move 7 pt a second, 21 pixels: 1.4 pixels a step at 15, less than one at 30. Upright
they reach 28 pt a second at the foot, 84 pixels: 5.6 a step at 15, 2.8 at 30, 0.7 at 120. The rays under the
pill upright, with 300 pt of room, sway at up to about 110 pt a second, 340 pixels: 23 a step at 15, 11 at 30, 3 at 120. So upright the full
rate shows.

What the full rate always would cost: a style never stops, so it would hold the whole screen at 120 for as long as the cover
shows, also with nothing else moving. The render server would put together 432,000 frames an hour instead of 54,000 at 15 or
108,000 at 30, and the panel, which could otherwise slow down, would refresh as often. That is reasoned, not measured: what it is
in battery only the Duo says. While the picture moves at 120 the screen runs at 120 already, and the style at the full rate adds
only its own drawing.

The rule built (`CameraCorner.pace`): **the full rate whenever the screen runs at it anyway** (the picture moving at more than 60,
a finger, any move of Sill's, so also while the style is changed) **and a second after; else 30 a second.** 30 and not 15, which
showed. The change of rate does not move a style: each animation counts from when its layers were made. `alwaysFull = true` in
CameraCorner.swift makes it the full rate always; Noah's to choose. Still with Reduce Motion and in Low Power Mode, as before.

## Adding one

Write it as ever, with one of the six curves. `Tests/checks/full-rate` fails, and says what is needed, for: another of
SwiftUI's curves (a line in FullRateAnimation.swift), an animation by UIKit, a layer animated without `ScreenPace.range()`, a
display link, a timeline, a keyframe animator, a sheet or hosting controller (`runsAtFullRate()` round its content if anything in
it is animated: each is a SwiftUI graph of its own, which the window's beat does not draw).

## Reading it on a device

A Debug build with Stats for Nerds on shows the latest three moves at the screen's foot, in orange: "open settings 120 · app
drawer 119 · scrolled 118 a second", the last one last, named by the code that began them. The console has each move's whole line
(MoveCount). A line of a move ends with why it is short of the screen's rate, if it is: main's work for a refresh, whichever turn did
it (a refresh at 120 is 8.3 ms); the refreshes with nothing new; the steps SwiftUI's own time went on by; what SwiftUI asks its clock
for. At the full rate: steps of 8.3 ms, "its clock asked for 120", few refreshes with nothing new. One suspect away, each a launch
argument of a Debug build: `-SillFullRateClock 0` (SwiftUI's clock left alone), `-SillSettingsPlain 1` (plain cards for Settings' rows),
`-SillSettingsFade 0` (its rows' edges not masked), `-SillSettingsStill 0`, `-SillSettingsSpring 1` (the motion until 2026-12-24).
The camera's styles cannot be counted, as no code of Sill's runs at their frames; the console says what they ask for.

## Not known yet

- The rates on a device with `FastClock`: a simulator's screen is 60 Hz.
- What the first 55 to 98 ms of a move of Settings' on the Duo (a Debug build) are made of, before its first frame: its rows being
  made, by all signs, which `-SillSettingsPlain 1` says; and how long they are in a Release build, which counts nothing.
- Whether the render server draws a style at each refresh once it asks for it, and what that costs in battery.
- That the curves inside `Watched` cost nothing one sees: a few calls a frame, but on SwiftUI's side unknown.
