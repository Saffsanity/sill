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

**With the controller clear of the picture, the picture takes touches (2026-12-25, the same branch).** Noah: "when the Device is in
portrait and the controls don't overlap at all with the screen, I think the picture could be touchable same as when the controller is
not active"; "This would obviously not be enabled if the user was using the Sill full screen functionality"; on a switch: "Don't add a
switch. I don't think it's necessary. The picture is very far away from the controller." How it works: docs/game-controller-plan.md
§10, "Clear of it, the picture keeps its touches".

- **The rule:** `TouchPadRoom.pictureTakesTouches`, from two rectangles of the layout (`Standing.rect` and the new `Standing.picture`),
  in place of `Placement.pictureTakesTouches`, which was the switch alone. Full Screen counts as the whole window: on the Duo's cover
  the picture there stands at its own shape somewhere in it, and could have been clear of the controller by itself.
- **The app:** StreamScreen works out the controller's place once a pass (`touchPadPlace`) and hands its layouts the answer
  (`\.pictureTakesTouches`); `PictureTouchGate` lays the old `PictureTouchSink` over the picture or not. No second path for touches.
- **The words:** Touch Controller's footnote says it for each way of holding the device.
- **Checked:** `Tests/checks/gamepad` alone (19 screens and poses, then 245 areas over five shapes of the picture): the picture ends 90 points
  or more over the controller's place, and no control's touch area reaches it. Its new mutants were matched as text, not run. **Not
  built**, so a type error in the views is possible, and untried under a finger.

**Hidden until touched, in Liquid Glass (2026-12-25, the same branch).** Noah: "I want the touchpad to be generally hidden most of
the time […] like a piece of glass getting hit by sunlight and appearing"; on the mockup: the bright one, "the glint should come from
where the finger touches it", "the edges are pretty pink […] more of like a liquid glass looking type of object", "it should stay
until the person lifts their finger. I would say, under half a second is pretty good"; then "You don't need to hide the trackpad in
portrait because it's not on top of the picture." How it works: docs/game-controller-plan.md §10, "Hidden until touched".

- **The rule:** `TouchPadTrackpad.Pane`, from the fingers and the clock; `TouchPadRoom.overPicture`, where it hides.
- **The glass:** `TouchPadPane`. UIKit's `UIGlassEffect` has no shape but a rounded rectangle (`cornerConfiguration`), so the pane is
  SwiftUI's `glassEffect(_:in:)` in a `UIHostingConfiguration`'s view, laid out beforehand and empty until it shows, so a touch makes no view.
  It comes and goes by `glassEffectTransition(.materialize)`: Apple says never to fade glass by its opacity.
- **Where the finger is:** `TrackpadSurface.onLead`, from its finger counter, nil on every other trackpad. The view's own touches end
  as the pan recognizes, after 10 points.
- **The full rate:** the pane's own graph has `FastClock` while it moves and not `.runsAtFullRate()`, whose display link would run beside
  the window's for as long as a thumb is on the controller. Tests/checks/full-rate holds both.
- **Defaults to confirm:** one glint as the controller appears over the picture; the thin still line over the picture with Increase Contrast.
- **Checked:** `Tests/checks/gamepad`, 1,378,458 checks; the changed files type-checked against the iOS 27.1 SDK.

**Built, photographed, its mutants run (2026-12-25, with main at ca88bff merged in).**

- **Photos** (`Scripts/harness-photos/pad-trackpad-{duo,iphone,ipad}.cases`, 40 in all, each looked at): the pad as the mockups have it, its size
  within 3 points of theirs (391 by 141 open flat, 158 by 81 on the cover upright, 199 by 105 in the laptop pose, 133 by 63 on an iPhone 17, 103 by 67
  on an iPhone SE, 328 by 136 on an iPad mini). Over the picture nothing at rest. The console: a touch on each control reaches the controls, on the pad
  the trackpad, beside its foot neither. The cases say now that games have the controller (`-SillTouchPadNote on`), or every pad had the line in it.
- **`gamepad`'s mutants:** 284 of 288 caught at first. L3 on the fold (survives on main too), a line narrower than 96 points and a pad of one lean show at
  few sizes, which the check's own stepped over: rows for those now. The fourth, the picture's place not moved back, changed nothing, as that move is by
  zero wherever it was read: the move is gone from `TouchPadRoom`, the mutant with it. All 287 are caught, and all
  80 of `full-rate` and 97 of `pointer-presence`.
- **Not verified:** nothing has been under a finger, and what the glass costs over a moving picture is not measured.
