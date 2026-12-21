**Stats for Nerds (#574) joined with the test build, and wired to its drafts: the Mac's battery row, the overlay kept off the cover's camera, the touch controller and the Unlock button (2026-12-21, branch `stats-on-build` from `test-build-071` at 9383805).**

A plain branch, no pull request: it exists to be merged into the test build (test-build-071) so that Noah tries Stats
for Nerds with the other drafts. Nothing here changes main.

The merge (origin/stats-nerds d8b03ed5): nine files conflicted, each where both sides added to the same list, count or
paragraph, and each kept both sides (the merge commit names how): sillclient.py's flags and kinds, the held numbers'
comment in StreamMessage.swift, display-wake's count of kinds (45) and pointer-control's kinds, compatibility's README,
docs/COMPATIBILITY.md, docs/LAYOUT.md, the Settings row (Game Controller's rows, then Stats for Nerds, before Keys) and
the hello (the build's desktopPick, sync, gamepads, camera, then stats).

The wiring (docs/stats-plan.md, "Wiring for the drafts"):
- The Mac's battery row in the panel and the copy, from the window list's `macBattery` (duo-real): "Battery 57%" and
  ", on power" while it charges; none from a Mac without a battery or one before it.
- Kept off: the cover's camera (its lens and the pill upright, whatever style it shows, and the words under the pill;
  first the style's whole area, which on its side pushed the panel off the top left corner in the photos), each
  touch control's touch rectangle (TouchPadView hands them to TouchPadLayer after each layout), the Unlock button's card,
  and the Duo's fold band in the book pose.
- With the touch controller on, its triggers take both top corners and its sticks and D-pad both bottom ones, so the
  panel had nowhere to open (and on a phone held sideways the strip had nowhere either). `StatsForNerds.place` now
  tries, after the four corners (unchanged wherever one is free), the best free band: the tallest (up to what it wants),
  then the highest, then the leftmost, in a column at the area's left edge or just right of a rectangle (`band`,
  `better`, `bandColumns`; any other free place slides left to one of those, as tall), and the panel takes 88 points
  where 120 are nowhere (`placePanel`). Two first tries are in the history: three columns only (the edges and the
  middle) left the panel no room in the photos, the real controls' touch rectangles being larger than the drawn ones;
  the highest band first put it in a 120-point slot beside the triggers while 300 points were free beside the D-pad. On a phone held sideways (an iPhone, the Duo's cover) the controls leave under
  88 points anywhere, so there the strip shows and a tap on it opens nothing (a question for Noah: let the panel cover
  the controls there while it is open?).

Verified and not verified: see the PROGRESS notes in the handoff folder (next/stats-merge/PROGRESS.md) and below once
the holds are read.
