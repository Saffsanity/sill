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
- Kept off: the cover's camera corner (its whole area, whatever style it shows, and the words under the pill), each
  touch control's touch rectangle (TouchPadView hands them to TouchPadLayer after each layout), the Unlock button's card,
  and the Duo's fold band in the book pose.
- With the touch controller on, its triggers take both top corners and its sticks and D-pad both bottom ones, so the
  panel had nowhere to open (and on a phone held sideways the strip had nowhere either). `StatsForNerds.place` now
  tries, after the four corners, the first free band down the left edge, the right edge and the middle (`band`), and
  the panel takes 88 points where 120 are nowhere (`placePanel`). From TouchPadLayout's real arrangement: an iPhone
  held sideways, the panel between View and Menu and the sticks, 103 points tall; the Duo's cover on its side, the same
  place, 102; the Duo as a book, under the left triggers, 114; an iPad, under the left triggers, 276. The strip goes
  under the left triggers (an iPad: its bottom left corner, beside the stick). Where any corner is free nothing changed.

Verified and not verified: see the PROGRESS notes in the handoff folder (next/stats-merge/PROGRESS.md) and below once
the holds are read.
