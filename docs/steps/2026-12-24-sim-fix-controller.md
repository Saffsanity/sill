**The Touch Controller's controls no longer lie on one another in an iPad's small window (2026-12-24, branch
`sim-fix-controller` from main at c325b0c).** Seen in the first photos of Sill on an iPad mini and an iPad Pro simulator
(pull request #655): in the narrowest window (375 points across) X lay on the right stick, R3 on A, L3 on the D-pad, View on
LB and Menu on RB; in the mini's half window R3 touched X and A ran into the home bar's strip.

## Why

- An iPad's window under 600 points across, upright, is drawn as two halves: the picture has half the height whatever it
  shows, and the bar and two key rows (204 points) come out of the other half. Of the mini's 720 points the controller got 156,
  of the Pro's 810 it got 201. At 347 points across it needs 233, at 533 it needs 174.
- An iPhone as narrow has a picture of a fixed 16:10 (240 points at 375 across) and gives the controller the key row's place
  too: 237 points on an iPhone SE, 350 and more on the others.
- `TouchPadLayout.controls` found nothing that fits and drew its smallest set as it fell (`force`). Its comment said that every
  real area is larger; these were not.

## What changed

- `TouchPadRoom.halves`: while the Touch Controller switch is on, an iPad's window too short for it gives it the height it
  needs (`leastRoom`) out of the picture: the mini's narrowest window 226 points of picture and 290 of controller (360 and 156
  before), the Pro's 316 and 290, the mini's half window 292 and 224. Only where it did not fit: the Pro's half window, whole
  screens, every iPhone and the Duo are as they were (the Duo by its hinge: `fold` known).
- Both key rows stay in the halves: the Keyboard key is there and nowhere else. That is why the picture gives way, not they.
- By the switch, not by whether the controller shows this moment: that goes off while Settings, Apps or a menu is open, and
  the picture would have jumped, and the Mac's window or Virtual Desktop with it, each time.
- `TouchPadLayout.shrunk` in place of `force`: where even the least sizes do not fit, the arrangement of the nearest larger area
  of the same shape, drawn down. Only windows under about 600 points tall come to it.

## Checked

`Tests/checks/gamepad`: 18,042 iPad windows, the seven windows of the photos and the Pro's by name, nine iPhones both ways.
Mutants: 15 new and 2 whose pattern moved, all
caught. PortraitStreamScreen.swift typechecked against the iOS SDK, debug and release.

## Run afterwards, and a review (2026-12-26)

- The photos, looked at one by one: ten of the iPad mini's, five of the iPad Pro's: no control on another in the narrowest, the half and
  the short window, the same places in Full Screen, the picture as tall as said, the controller off as before. The iPhone's three
  are main's pixel for pixel, and so are three of the Duo's five; the cover's two differ faintly (12 of 255 at most) round iOS's own
  pill at its camera, which iOS draws, and nowhere in Sill's screen.
- All of the controller's mutants: 146 of 147. The one that got away, "the D-pad's angle not wrapped", was main's own, and main has
  a case for it since; with main merged in (8ac07f8) it is caught, the check passes (3,975,368) and every pattern matches once.
- With #675 (Combine Controllers) and #651 it merges by itself. **With #671 (the trackpad in the controller's middle) five files
  conflict.** What counts there: in `TouchPadRoom.standing` the picture's pane has to come from the split that gave way
  (`let split = halves(DuoPosture.portraitSplit(…), …)`), not from the natural one, else the controller counts as over the
  picture in these windows, whose touches then go nowhere and whose trackpad hides. Settled so, the joint check passes
  (4,172,117): every one of these windows has room for that trackpad, and over the 2,413 areas #671 froze not one control moved.
- `shrunk` tries up to sixty sizes; the slowest window from 320 by 380 up takes 0.1 ms.

## Not checked

How small iPadOS 26 and later let a window get is not written down by Apple as far as found: under about 480 points tall and 450 across the
face buttons are under 35 points across. No real iPad has shown it.
