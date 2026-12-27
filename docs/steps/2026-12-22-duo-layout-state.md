**The iPhone Duo open flat and upright stuck in two wrong layouts: a trackpad of 200 points, and a keyboard that took the controls away (2026-12-22, branch `duo-layout-state` from test-build-071 at 2eb97483).**

Noah, 2026-12-22, on his iPhone Duo: "you get a sort of small trackpad mode"; "it seemed wrong but when it is not in that
view it worked properly"; "Seeing a bug where bringing up the keyboard hides the UI and puts the keyboard button in the
bottom left of the picture? No idea why, there is plenty of space? An iOS app restart fixed it."

- **The small trackpad.** Open flat and upright the picture's pane took the picture's own shape, and since 2026-11-24 the
  Mac sizes the Virtual Desktop to the pane: each followed the other, so whatever shape came last stayed. Full Screen
  upright makes the desktop 669×951; the controls come back, the pane takes that shape as far as it goes (571 pt), the
  trackpad gets its least (200), the Mac fits the desktop to that, and only a new session ended it. It needs Full Screen
  upright and the controls brought back; the half fold in his sequence is not needed. `DuoPane.macFitsPicture`: a picture
  whose shape the Mac takes from the pane never gives the pane its shape (16:10, as a window with Aa set always had).
  A Virtual Desktop whose size was chosen on the Mac keeps its own shape: the Mac says so (`matchesDevice`, kind 16,
  optional; docs/COMPATIBILITY.md).
- **"It seemed wrong" there:** the 200 pt pad mapped its own height to the picture's, so a stroke went 2.7 times as fast
  down as across. `DuoPane.padSpan`: on so flat a pad as far down as across. Such a pad still comes under a tall window.
- **The keyboard.** The button on the picture's corner is what stands in for the rows when Sill cannot place the keyboard.
  After a bend, iOS reports the first keyboard open flat as the laptop pose's whole lower page (455.5 to the foot; his
  console of 2026-12-21 has it, followed there by the true 585), and #569 took that report for the laptop pose itself. A
  report that comes while Sill is reading the keyboard's place counts as a reading and does not replace the page, so the
  page can stay. `DuoPane.glass`: open flat that page is no keyboard's place: a reading since, else the last keyboard iOS
  reported open flat, else 327 pt; the key row then always has its room and the rows never go. Kept only in memory,
  which is why a restart cured it. The key row on the upper page, which #569's rule was for, stays impossible (the check).
- **Spotlight on its side** is where #569 put it, after Keyboard while a desktop streams. The corner button above exists
  upright only, where Spotlight is the last cap of the key row, and the fault had taken the key row away.
- **Mockups of a Small Trackpad as a choice** (`SmallTrackpadMock`, DEBUG, `-SillSmallTrackpad under|beside|corner`): no
  switch until Noah picks.
- **The harness** runs the mock in the simulator's own window with its real hinge (`-SillLayout device`), folds and taps in
  sequence (`--then`), keeps the console (`--log`), and has a mock Mac whose Virtual Desktop follows the picture.
  Cases: `duo-layout-state.cases`, `duo-small-trackpad.cases`.

Checked: `duo-pane` (19,302 checks, 44 of 44 mutants), `duo` (448,089), `compatibility` (391), `phone-portrait` (493),
`full-screen`, `ledger`, `repo-rules`; the iOS app typechecks in Debug and Release. The witness in `duo-pane` runs the old
rule beside a Mac that follows and gives his layout: a pane of 571 and a trackpad of 200.
Not yet: the photos before and after, on the simulator, and his iPhone Duo.
