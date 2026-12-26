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

Verified (2026-12-21, on this Mac, Xcode 27.1 27A9275, the iOS 27.1 runtime):
- `swift build -c release` (at 229a1511; nothing on the Mac's side changed after it); the iOS app for the simulator,
  Debug and Release, BUILD SUCCEEDED at every head up to 197f8741 (one warning, StreamClient.swift's from September).
- `Tests/checks/run-all.sh` at 229a1511: every check passed but `asc` and `recording-notice`, which this merge does not
  touch and which passed when run again on their own (hold 3); `stats-for-nerds` 189 checks (three runs in a row at
  f792b98b, again at 197f8741), its 56 mutants 56 caught; compatibility's 14 kind 58 mutants 14 caught, protocol's 1
  of 1; display-wake and pointer-control with kind 58 (in run-all); repo-rules 13 of 13.
- The loopback gate `Scripts/stats-check/run.sh` on the merged host: 0 failed (kind 58 once a second to the device that
  asked, none after its stop, none to one that never said it or to an older one, which were still served; never the
  hardware encoder).
- Harness photos on the agents' Duo (iOS 27.1): Stats for Nerds' 41 cases at 3b8a605d (every pose, both sizes, the
  touch controller on in nine, the cover with the Mac's battery, CPU), the cover's nine again at 197f8741. CPU of a
  core over 30 s, the figures changing once a second: switch off 0.37%, strip 1.57%, panel 2.07% (an earlier run at
  229a1511: 0.27%, 1.00%, 1.33%).

Not verified: on a real device (the Duo's real camera and occlusions, the Mac's real battery from a Mac running
duo-real's host, the touch controller with real thumbs and the panel between its controls, Unlock with the overlay on;
no harness hook shows the Unlock button, so its keep-off is checked only by the pure model). No iPad runtime here: the
iPad cases are its size drawn on the Duo.

Known: on a phone held sideways (an iPhone, the Duo's cover) with the touch controller on, its controls leave the
panel under 88 points anywhere, so only the strip shows and a tap on it opens nothing. On its side the cover's overlay
starts right of the camera's column (the safe area's, as #574 placed it).
