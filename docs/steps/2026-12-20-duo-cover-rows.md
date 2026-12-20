**The iPhone Duo's cover held upright: the rows under the picture reach the right edge (2026-12-20, branch `duo-cover-rows` from main at 43765e5).**
Noah, 2026-12-20, with his own iPhone Duo in hand for the first time: closed and upright, the cover's right 84 pt
were black from top to bottom. iOS keeps that column (the cover's safe area) for the camera and the status bar's
clock and Wi-Fi, but only its top holds anything (the simulator reports a box (382, 0, 84×170) with the status bar
shown, docs/iphone-duo-plan.md). He picked mockup A (`~/Downloads/sill-handoff/duo/mock/controls-right-closed-upright.png`,
the middle panel): every row under the picture uses the full width, to the right edge with the left edge's margin;
the picture, and anything beside the camera and the clock, stays where it is. No switch.

- What: `PhonePortraitLayout.Column` (the column's width and how far down iOS keeps it). Each row (row 1, the
  thumbnails' strip, the key row, the trackpad, the drawer under row 1) that starts at or below that reaches the
  screen's edge (438 pt from 14 to 452 instead of 354; the strip 454): wider buttons, caps and trackpad, not wider
  gaps, and the strip simply shows more. The picture keeps to the screen less the column (366×228, as before). The
  Menus button stays under Settings (at the strip's end where only the strip reaches). The drawer's dim covers the
  column below what iOS keeps, never above it.
- Where the number comes from: what iOS reports on the device, `GeometryProxy.reservedRegions(kind: .occlusion)` in
  the stream screen's own space (`DuoPosture.occlusions`, DuoPostureReader.swift), the lowest bottom of those that
  overlap the column (`Column.reading`). Nothing reported in the column, or nothing readable (before iOS 27.1): no
  row reaches into it, today's layout. A row that starts above it (iOS keeping the column further down than the
  picture's bottom) stays as before; the rows below it reach.
- Which pose: the cover upright only (`DuoPosture.coverColumn`: the trailing safe-area inset in `.closedUpright`,
  none in every other pose). The sideways cover is not touched (not decided), nor any other device.
- The stream screen keeps to the safe area as before; the phone arrangement's reader alone ignores the trailing
  safe area there (`.ignoresSafeArea(.container, edges: .trailing)`), so the rows are inside its bounds and take
  touches; the swipe in's preview, framed in the safe area, draws them that much wider all the same. Full screen
  (whose reader covers the display) gets the same rects, so nothing jumps as the controls slide back.
- The keyboard: a lift (PhoneKeyboardLift) that would take any row that reaches into the column up beside what iOS
  keeps of it places every row as without the column (`narrowed`) until the keyboard goes; a smaller lift keeps
  them wide. The rows' widths drawn are the lift's layout's.
- Also fixed for the wider rows: a thumbnail's lights under a thumbnail past the old edge are centred on it (they
  were clamped to the old edge), and their tap-to-dismiss layer covers the column below what iOS keeps, never above
  it (`WindowLightsMenu.cover`, `RectWithout`); the tour's lit part reaches the rows' parts in the column (it was cut
  at the old edge), only where it starts below what iOS keeps; and a tour card below what iOS keeps goes on over the
  column toward its targets (the Settings card's tail pointed at Desktop: `TourGeometry.cover`).
- Harness: `-SillWindowMenu N` opens the Nth thumbnail's lights (1 the first, as before).
- Not changed: the connect screen and the Settings pane in this pose have the same empty column, but both are
  scrolling columns whose content would pass under the camera as it scrolls: more than a few lines, left as they are.
- The harness: `-SillHinge closed` at 466x678 stands in for what iOS reports (`DuoPosture.standInOcclusions`, the
  probe's numbers); `-SillCoverBox N` makes the box N pt tall, `-SillCoverBox none` reads nothing.
- Checks: `phone-portrait` (the reading, mockup A's numbers, nothing read, taken to 300 and 500, the trackpad's
  corner inside the display's 59 pt corner, a grid of sizes, column widths and depths), `phone-keyboard-lift` (lifts
  that keep the rows wide and lifts that narrow them, a grid of depths and keyboards), `duo` (`coverColumn` in every
  pose, the stand-in); new mutants C1–C18, C1–C4, CC1–CC6.
- Verified (2026-12-20): harness photos on "Sill agents Duo" (iOS 27.1) against main 43765e5, pixel by pixel
  (`~/Downloads/sill-handoff/next/duo-cover-rows/photos*`): the closed-upright stream screen as mockup A (rows 438 pt,
  14 to 452), and identical to main: the other five poses, the sideways cover's tour, the connect screen and the
  Settings pane on the upright cover, the upright cover with nothing read (`-SillCoverBox none`), and a keyboard tall
  enough to lift row 1 beside the box (every row back to today's width). Taken to 300 (`-SillCoverBox 300`): row 1 as
  before, the rows under it to the edge. The tour's bar and Settings cards, the far thumbnail's lights, the swipe in's
  preview and Arrow Keys on, looked at one by one. Checks: phone-portrait 490 (mutants 89 of 89), phone-keyboard-lift
  195 (48 of 48), duo 315,502 (the six new mutants caught; the others' patterns all still apply), run-all for the
  touched checks; the iOS app for the simulator in Debug and Release; CI green.
- Untested, for Noah on his iPhone Duo: what the real device reports for the camera and the clock (the simulator's
  box is 84×170); touches on the rows' new right parts (the harness never taps; the rows are inside the view's real
  bounds there); a real keyboard on the cover.

**Part 2: the cover held sideways, the picture to the edge under the camera (2026-12-20, same branch).**
Noah, 2026-12-20: "Do 1" (the middle panel of `~/Downloads/sill-handoff/duo/mock/landscape-options-closed-side.png`).
Closed and sideways, iOS keeps the cover's left 84 pt as a column (the safe area), but only its top 82 pt hold the
camera and its box (docs/iphone-duo-plan.md: closed-side, 678×466, the box (0, 0, 84×82)). The controls stay across
the top exactly where they are; everything under them reaches the column's edge.

- What: `CoverSide` (DuoPosture.swift): the column's edge (the larger of the leading and trailing safe-area insets,
  on the cover sideways alone), its width, and what iOS keeps of it, read from the `.occlusion` regions in the stream
  screen's reader (`reading`: from the highest top to the lowest bottom of those in the column; nothing read or none
  in it, all of it). The landscape layout's area under the bar (the picture's panel, its letterbox, the pointer, the
  gestures, the drawer and its dim, the link's line and the recording light over the picture) reaches into it
  (`reach(pictureTop:)`) when all iOS keeps ends at or above the panel's top (the compact bar's 78 and the panel's 8
  pt margin: 86): the panel 662×372 from 8 to 670 instead of 578 wide, so the viewport the Mac is told (a Virtual
  Desktop, a fitted window) grows with it and touches map onto the wider picture as before (the input view is the
  picture's frame). The box's last 4 pt under the bar (78 to 82) are left out of the area's black and the drawer's
  dim (`hole`: nothing drawn, no touch; not a clip of the whole area, which would mask the video's layer). The column
  beside the bar stays empty (branch duo-corner draws its style there).
- The line: the brief said "the box reaches below the controls' bottom edge, today's layout"; the box is 82 pt and
  the bar 78, so that reading would change nothing. The picture's own top (86) is the line taken: the picture is
  never beside the box, and the 4 pt of margin beside it are left out.
- The other turn (the device turned the other way, interface landscapeLeft): the probe measured the camera and its
  box at the bottom trailing corner, (594, 384, 84×82), beside the picture, so the same rule keeps today's layout
  there. Nothing read (before iOS 27.1, or nothing reported in the column): today's layout.
- Full screen on the cover sideways: its room stopped at the column too (594×466). Where the shown picture reaches,
  it takes the room under the box to the edge (`room`: 678×384 from y 82), and the viewport's room with it, so a
  Virtual Desktop keeps nearly the shown picture's shape when the controls go. The swipe in's preview draws only the
  bar, as before; the tour's lit part reaches the picture's part in the column (TourOverlay's `side`).
- Harness: `-SillLayout 678x466 -SillHinge closed` stands in for the camera and its box (duo-corner's stand-in,
  copied verbatim so the two branches merge); with `-SillSafeArea 0,0,34,84` (the other turn) the harness turns them
  half a turn round, to the bottom trailing corner.
- Checks: `duo` (where the column is in every pose, the readings shown and full screen, the other turn, nothing read,
  the line at the picture's top, the hole, full screen's room, a grid of every box and both edges); mutants CS1–CS18.
- Verified (2026-12-20): harness photos on "Sill agents Duo" (iOS 27.1) against part 1's head 979a2c3f, pixel by pixel
  (`~/Downloads/sill-handoff/next/duo-cover-rows/photos-side*`): the sideways stream screen with its panel from 8 to
  670 pt (24 to 2010 px) under the unchanged bar, the drawer at 22 pt from the edge, a thumbnail's lights, the tour's
  touch card lit to the edge and its Settings card; full screen's hint at the room's new place (18 pt in, the room's
  middle 274); identical to before: the other turn (`-SillSafeArea 0,0,34,84`) shown, with the drawer and full screen,
  nothing read (`-SillCoverBox none`), the swipe in's preview, the Settings pane and the connect screen sideways, the
  cover upright, book, laptop, both flat poses, book with the drawer and full screen. Checks: duo 321,353 (CC and CS
  mutants 26 of 26, the other 169 patterns parse-checked), run-all for duo, full-screen, settings-pane, tour and
  repo-rules; the iOS app for the simulator in Debug and Release.
- Untested, for Noah on his iPhone Duo: what the real device reports for the camera's box sideways (the simulator's is
  82 pt, the line 86); taps and drags on the picture's new left part; the panel's bottom-left corner against the
  display's rounded corner (as the right one always was); the full-screen picture's shape with a real Mac.
