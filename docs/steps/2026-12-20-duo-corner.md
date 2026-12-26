**A style around the iPhone Duo's cover camera, swiped through, one of them the Mac's battery (2026-12-20, branch `duo-corner` from main at 43765e5, with `duo-cover-rows` merged in).**

Noah, 2026-12-20, his own iPhone Duo in hand: "Do 1 except make a cool pattern around the camera" / "Give the user the
option to swipe through them. Have some pull useful information (Mac battery percentage, charging state, etc). Have them
be animated." Of the animated mockup (handoff next/duo-corner/MOCKUP.js): "Love them". Then: "I want them to run as
efficiently as possible. Do the battery/charging indicator one" and "Except remove the charging animation just show the
percentage".

What it does. Closed, the Duo's cover keeps a column for its camera (the left 84 pt on its side, the right 84 pt upright,
docs/iphone-duo-plan.md), black until now. On the stream screen Sill draws a style in the part of it around the lens:
Ripples, Dots (the default), Sun Rays, Mac Battery, or None. A sideways swipe there steps through them (left the next,
right the one before, wrapping; None only from Settings), the style's name showing for 1.2 s in the area's corner for
words; This iPhone's Settings has the same choice as Around the Camera, a menu, on the Duo only. VoiceOver: one
adjustable element, "Around the camera", its value the style (the Mac Battery's with its percent and "charging"). The
choice is kept (`SillCameraCorner`).

- The Mac Battery does not move: a ring that is the level from the top clockwise (green, amber at 20% and under, red at
  10% and under) over a faint full ring, the percent in 9 pt, and a still bolt beside it while the Mac charges. Drawn
  again only when the Mac's word changes.
- Ripples, Dots and Sun Rays are Core Animation layers whose repeating animations the render server runs, asking for 15
  to 30 fps (20 preferred); the app builds them once and again only when the style, the place or whether they move
  changes. No Canvas, TimelineView, display link or timer. Still with Reduce Motion, in Low Power Mode, with the app
  inactive and while Settings, the tour or the pairing overlay is over the screen; the animations are removed then, not
  paused. Simplified from the mockup to fit: Dots' wave moves each ring of dots' brightness only (one layer per 3 pt
  ring, about 13, each drawn once into a bitmap), not each dot's size; Sun Rays' 36 rays are plain rounded bars whose length
  swings by a scale (a transform, nothing redrawn), turning as one layer.
- Where: from what iOS reports, the occlusion regions (`DuoPosture.occlusions`, duo-cover-rows' reading, merged in):
  the box at the screen's edge that holds the lens; on its side the whole box (84x82), upright its top as long as the
  column is wide (84x84 of the 84x170 box, the clock and the Wi-Fi under it left alone); nothing when no such pair is
  reported. Every shape keeps 1.5 pt clear of the lens's cut-out. The words go in the area's corner farthest from the
  lens that is not the screen's own rounded corner (top-right on its side, top-left upright).

The wire. `WindowList.macBattery` (MacBattery.swift): `{"percent":57,"charging":true}`, `{}` for a Mac without a
battery, left out by a host that says nothing. The host reads IOKit's power sources (no permission; MacBatteryWatch),
again on macOS's power-source notices, puts it in every list (a locked Mac's too) and sends the list again only when it
changes. Additive: a device from before skips the field and takes the repeated list as the same one (its handler sets
each field to what it was). No new kind. A Mac without a battery, or an older Sill for Mac: the Mac Battery is not in
the menu nor the swipe, and a device that chose it shows Dots until it is offered again. TEST ONLY: SILL_TEST_BATTERY on
a test host ("57", "57,charging", "none", "unknown", steps separated by ";" each 2 s after the one before).

Checks: `Tests/checks/camera-corner` (new; the rules, the shapes, the wire's round trip, the host watch's steps), and
`Tests/checks/duo` (the harness's stand-in for the camera and its box on the cover's side, 678x466, for photos).

Verified (2026-12-20). `swift build -c release`; the iOS app for the simulator in Debug and Release; `camera-corner`
(362 checks) with its mutants (70 of 70) and `duo` with its mutants (177 of 177); `run-all` all passed. A loopback test
host with SILL_TEST_BATTERY `57;57;58,charging;58,charging;none;9` and sillclient: lists said 57 at the start, 58,charging
at 3.4 s, none at 7.4 s and 9 at 9.4 s, the repeats nothing; `unknown`: no field; no hook: this Mac's own reading (100).
Harness photos (`Scripts/harness-photos/camera-corner-duo.cases`, against main 43765e5): every style in both closed
poses, the battery's colours and bolt, a Mac without a battery (Dots), nothing read (nothing drawn, identical to main),
None (identical to main on its side), the Settings row; the inner display's book, flat-landscape and flat-portrait
identical to main, laptop 4009 pixels by 2 levels at most in the window strip's fade (noise, nothing of this branch's).

Cost, measured with `ps` only on the agents' Duo simulator, the mock stream screen on the cover's side, 20 s or more per
style after launch: the app's own process 0.1 to 0.4% of a core with every style and with None (no work per frame). The
simulator's render server (backboardd, which runs Core Animation there on the Mac): about 3% (2.3 to 5) with None or the Mac Battery,
13% Ripples, 12% Dots, 10% Sun Rays (Sun Rays 15% and Dots 14% before the changes above). The simulator may not honour the rate asked
for: 20 to 15 a second changed it little. Not measured: the stream's frame rate and frame age with a style showing, which need a live
session in the simulator, which the agents' rules leave out (harness-photos.sh refuses -SillConnect); and a device's GPU.

Untested, for Noah's Duo: the touch so near the camera (a swipe there, against iOS's own edge gestures), whether the box
iOS reports on the device is the simulator's, the 9 pt percent's legibility, the motion's smoothness at 15 fps, and the
stream's frames with a style moving.
