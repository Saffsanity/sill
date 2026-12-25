**A trackpad in the middle of the Touch Controller (2026-12-24 to 12-25, branch `pad-trackpad` from main at c325b0c).** Noah, 2026-12-24:
"can you add a touchpad in the center of the controller? that can be disabled in settings with a toggle"; on the mockups: "I don't
want that entire area to have a weird oblong cutout […] kind of like a PlayStation 4 or 5 controller shaped trapezoidal-ish thing",
"you don't want someone's finger sliding off of the joystick right onto the trackpad", "Let it go across the fold. That's fine"; on
the last (2026-12-25): "The iPhone SE, view and menu as in the top row is drawn is good. Laptop pose, move view menu and menu beside
LB and RB for the taller trackpad. Looks good. I want the trackpad to act the same way that the regular sill trackpad works. The
trackpad is on by default with a switch in settings to turn it off." How it works: docs/game-controller-plan.md §10, "A trackpad in
its middle".

- **The layout:** `TouchPadLayout.cleared` moves View and Menu, and nothing else, after the arrangement is found (`arranged`, main's
  own). The laptop pose is told from the Duo open flat by the height left under View and Menu (under 85 points), from the cover by the
  width that stays between them (132).
- **The shape:** as the mockup's last (`TouchPadTrackpad`). Its search took up to 33 ms a layout in a release build; now about 2 ms
  at the most, by one look at the narrowest trackpad that would beat the one found and by giving up a top where the least does not
  fit. Same results within half a point.
- **The app:** `TouchPadView` holds a `TrackpadSurface`, the usual trackpad's own class, through `TrackpadView.surface()` and
  `hand(to:_:)`, which the usual one now uses too. New in it: `horizontalSpan`, nil everywhere else.
- **Found on the way:** this device's pointer hid on its side and in Full Screen (`TouchMode.showsPointer`), where the usual
  trackpad is not: shown now while the controller has its trackpad. A touch goes up the responder chain from the trackpad to the
  controller's view, which could have pressed a button whose touch area reaches into it: it takes its own touches alone.
- **The mockup tool** draws the app's layout as it is; it moves nothing itself any more.
