**The Touch Controller from edge to edge on the iPhone Duo's cover, and it says why no game has it yet (2026-12-22, branch `cover-controller`: origin/fixes-071-ios (#586), itself on test-build-071 at 2eb97483).**

Noah, 2026-12-22, trying the 0.7.1 test build on his iPhone Duo, the cover upright (step A10): "Fail. Doesn't use whole
width. Can it even be used on a game?"

- What was wrong: the rows and the controller's place reach the screen's right edge since #566, but `TouchPadView` kept
  its controls clear of the window's whole safe area, which on the cover is the camera's column, 84 points from the top to
  the bottom. Of the 438 points of its place it used 368: about 96 points stood empty at the right against 28 at the
  left, and, being narrow, it took the small sizes (sticks of 37 points where full size is 62) with two margins one
  inside the other. The Compact layout was not it: there is one arrangement since 2026-12-20. Sideways the same column
  stayed empty at the camera's side.
- The rule (`TouchPadRoom`, new, pure; docs/game-controller-plan.md §10): on the closed cover, where the camera is not in
  the controller's place, from edge to edge and mirrored about the screen's middle; else as it was. Upright: 14 points from
  both edges like the rows, sticks of 45. Sideways: full size, the D-pad and B 18 points from the edges. The
  arrangement is A as Noah chose it, the sticks inset from the D-pad and the face buttons.
- Full Screen sideways: the swipe in's band there is as wide as the column, so the D-pad would have stood in it; a
  finger landing on a control is the control's from EdgeSwipe's own 24 points on (`EdgeBandControl`).
- "Can it even be used on a game?" Not yet, on any Mac: Sill for Mac needs Apple's entitlement for a virtual controller
  (docs/game-controller-plan.md §4, §12). Settings said so only under the row above, Game Controller, and the
  controller itself said nothing. Now the Mac's reason, in the words there were, leads Touch Controller's own footnote and
  stands in the controller's middle until games have it. A Mac that cannot make controllers says that first, whatever its
  own switch: until now a device was sent to turn on a switch that would have done nothing.

Verified: VERIFIED

Not verified: the real Duo (fingers, reach, the swipe in beside the D-pad in Full Screen), any game (none can have it yet).
