**In the Duo's laptop pose the Keyboard button stays in reach after Picture in Picture (2026-12-25, branch `laptop-keyboard-bar` from main at e3e0421).**

Noah, 2026-12-25, on his iPhone Duo: "On the HDR build for some reason, when I put the duo into laptop mode and open the
keyboard, the menu bar doesn't move up so that I can close the keyboard again".

- **What is wrong.** Once Picture in Picture has shown Sill's picture, iOS can go on reporting every keyboard in that
  window's space: a line of no height at its foot, `0,408 653×0` upright and `0,567 935×0` sideways. His seven consoles of
  2026-12-24 have 116 shows of his keyboard: the 48 before Picture in Picture in their launch all with a true place, of the
  68 after it 54 with none (31 of them in a run of the `-SillKeyboardHolder 1` experiment) and 14 true. In one with none he
  typed "ufo" on it, so it was on the screen. Taking the keyboard again does not end it.
  `KeyboardFrameMonitor.changed` counted a report of no height as no keyboard, so `frame` was nil, `DuoPane.glass` nil and
  `DuoPosture.keyboardStandIn` nil: "the controls as they are". Below the fold those are all under the keyboard, the window
  bar and the key row with its Keyboard cap both. Open flat they are clear of it under a 16:10 picture.
- **Not HDR's.** HDR changes none of the files that place the keyboard's row, and two of the four consoles with such reports
  are of builds without it (no line of the frames' format, which every build with it prints). Main has the fault. When it came in is not known: Picture in Picture and the keyboard held for the whole
  session (2026-12-22) are both in it, and no older console has a show after Picture in Picture.
- **The mend.** `DuoPane.unplaced`: a show's report with no height, not at the screen's foot and as wide as it (how iOS says
  no keyboard), while Sill's input view holds the person's keyboard and no hardware one is attached, is a keyboard with no
  place. `DuoPane.unplacedFrame` says what it is taken for: in the laptop pose the page iOS reports there for every
  keyboard, so what follows is as ever, the key row over the glass as Sill last read it there, or with nothing ever read the
  Keyboard toggle on the picture; open flat the last keyboard there, else 327 pt. `KeyboardFrameMonitor` makes no look and
  no reload for such a keyboard (their answers have no place either, and each would count as a new change). A true report
  replaces it at once.
- **The cover and an iPhone** (added after the photos, where the cover's keyboard hid the lower half of the key row): the last
  keyboard reported there as itself, before any on the cover its English one, 258 pt (`unplacedPhoneFrame`, `phoneHeight`). An
  iPhone that has reported none since Sill opened leaves its rows as they are, row 1's Keyboard button in reach. An iPad's
  halves never followed the keyboard.

Checked: `duo-pane`, whose new cases are his consoles' own reports: in the laptop pose the key row or the toggle is in reach
for every height last read from 20 to 495 pt and for none, and the witness is the fault. 13 new mutants (U1 to U13), their
patterns found once each. The three changed files type-check in Debug and Release.

Not verified: nothing was built or drawn, and the mutants were not run (Noah was testing on this Mac). That Picture in
Picture had run in the launch he saw is not known: no console of it. No simulator gives such reports by itself:
`-SillKeyboardNoPlace 1` (DEBUG) makes every one of them so. For the photos: the iPhone Duo's simulator on iOS 27.1 in the
laptop pose, `-SillLayout 669x951 -SillHinge half -SillHardwareKeyboard 0 -SillKeyboardToggle 3 -SillKeyboardNoPlace 1`,
the picture taken after 6 s: the toggle on the picture's lower left corner (or, where that simulator has read the keyboard
before, the key row over it), and on the console `keyboard frame: top 455.5 … (iOS gave it no place …)`. The same on main,
where the argument does nothing, cannot show the fault.
For Noah: leave Sill so that its picture floats, come back, bend the Duo, open the keyboard.
