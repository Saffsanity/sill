**The Touch Controller uses the cover's whole width, keeps its place in Full Screen and sits low on its side; a real controller always has its line in Settings (2026-12-22, branch `cover-controller`: origin/fixes-071-ios (#586), itself on test-build-071 at 2eb97483).**

Noah, 2026-12-22, trying the 0.7.1 test build on his iPhone Duo. A10, the cover upright: "Fail. Doesn't use whole width. Can
it even be used on a game?" B6: "I wouldn't move the buttons up when you fullscreen, otherwise muscle memory is lost when
everything shifts. Use the same locations as when not in full screen. Ideally, the landscape mode could get more compact
towards the bottom of the screen, portrait on inner screen looks good! Game controller on the outer screen is a fail, doesn't
use whole width in portrait or landscape." B7: "Didn't work with an Xbox Series X controller at all, it worked in other iOS
applications."

- The cover's width: the rows and the controller's place reach the screen's right edge since #566, but `TouchPadView` kept
  its controls clear of the window's whole safe area, which on the cover is the camera's column, 84 points from the top to
  the bottom. Of the 438 points of its place it used 368: about 96 points stood empty at the right against 28 at the
  left, and, being narrow, it took the small sizes (sticks of 37 points where full size is 62). Sideways the same column
  stayed empty at the camera's side. Now (`TouchPadRoom`, new, pure; docs/game-controller-plan.md §10), where the camera is
  not in the controller's place: 14 points from both edges like the rows, mirrored; sticks of 45 upright, full size sideways.
- Full Screen: the controller stood in another place there (the whole screen, or its lower half). One view over the layouts
  now (`TouchPadLayer` in StreamScreen), at the place the layout with the controls shown gives it, in Full Screen too
  (`TouchPadRoom.standing`). So the D-pad stands in the swipe in's band at the left edge: a finger on a control is always
  the control's (`EdgeBandControl`), beside the controls the edge is the swipe's.
- Low on its side (`TouchPadLayout.Side`): `row`, Sill's; `stacked` and `lowest`, drawn beside it for Noah to choose from,
  behind the DEBUG argument `-SillTouchPadSide`. Upright on the inner screen: as it was.
- "Can it even be used on a game?" Not yet, on any Mac: Sill for Mac needs Apple's entitlement for a virtual controller
  (docs/game-controller-plan.md §4, §12). The Mac's reason, in the words there were, now leads Touch Controller's own
  footnote and stands in the controller's middle until games have it. A Mac that cannot make controllers says that first,
  whatever its own switch.
- The real controller (B7): Settings' line under Game Controller gave the Mac's word ("This version of Sill on … can't make
  game controllers yet") in place of the controllers, so with every Mac there is so far no controller could have a line,
  read or not. It now says what the device sees first (each controller with what it reads, or "No controller found. Pair
  one in Settings › Bluetooth, or plug one in."), then the Mac's word. That explains the missing line for certain. Found on
  the way, each a way for iOS to hand Sill nothing, none proven to have happened: neither Info.plist said that Sill takes
  controllers (`GCSupportsControllerUserInteraction`, `GCSupportedGameControllers`); the names could be told before anybody
  listened; a controller connected before the switch was turned on relied on one look at launch (now looked for again
  whenever the switch turns on or Settings opens); on iOS 18 and later the window says it takes controller events
  (`GCEventInteraction`); a controller that is not an "extended gamepad" was dropped in silence (now read with an A button
  and a stick or a D-pad, else named as one Sill can't read).
- A Debug build prints every controller event ("controller: …").

Verified: `Tests/checks/gamepad` (1,000,854 checks: nineteen screens and poses, every control at the same point in and out of
Full Screen; 1,842 sizes on its side); the iPhone app type-checked, Debug and Release. Of the check's mutants, the 13 of the line that
says why no game has it; all of them, and the photos before and after (`Scripts/harness-photos/cover-controller-duo.cases`),
are queued, results in #599.

Not verified: a real controller, the real Duo (fingers, reach, the swipe in beside the D-pad), any game (none can have it yet).
