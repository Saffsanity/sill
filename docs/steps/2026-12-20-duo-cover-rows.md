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
