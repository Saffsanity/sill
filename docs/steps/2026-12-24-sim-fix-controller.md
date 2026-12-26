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

## Not checked

The photos of this branch and all of the controller's mutants were queued, not awaited (the pull request names the logs).
How small iPadOS 26 and later let a window get is not written down by Apple as far as found: under about 480 points tall and 450 across the
face buttons are under 35 points across. No real iPad has shown it.
