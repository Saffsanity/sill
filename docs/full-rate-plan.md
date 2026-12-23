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
3. **SwiftUI draws at each of those refreshes** (`Beat`): a number a view of no size reads changes at each tick while an animation
   runs, so SwiftUI draws, and an animation shows where it is at that time.

It adds to the stream's ask and changes nothing of it: of two links the screen runs at the faster, so a 60 fps stream still rests
at 60 while nothing of Sill's moves and no finger is down (the check plays a minute of it). Low Power Mode and heat stay iOS's; a
60 Hz screen gets no link at all.

If SwiftUI should turn out not to draw at the beat (the harness's `-SillFullRateBeat 120` says: "places a second" about 60 and not
120), only part 3 changes: `Watched` would work its place out for the link's next refresh. Parts 1 and 2 stand either way.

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
(MoveCount). The camera's styles cannot be counted, as no code of Sill's runs at their frames; the console says what they ask for.

## Not known yet

- The rates on a device, all of them: a simulator's screen is 60 Hz.
- Whether the render server draws a style at each refresh once it asks for it, and what that costs in battery.
- That the curves inside `Watched` cost nothing one sees: a few calls a frame, but on SwiftUI's side unknown.
