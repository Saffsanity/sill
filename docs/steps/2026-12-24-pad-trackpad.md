**A trackpad for the middle of the Touch Controller: its shape and a mockup, nothing in the app (2026-12-24, branch `pad-trackpad` from main at c325b0c).** Noah,
2026-12-24: "add a touchpad in the center of the controller? that can be disabled in settings with a toggle", and on a first
mockup drawn by eye: "RB and Y are clipping. I want a trackpad fit for the area left in the center of the current controller
[…] you can do trapezoidal shapes with curves to maximize area. Make it transparent of course. Also don't regress on the menu
and start buttons I like the current version. […] Show me a mockup. Support all models of phone."

- **The shape** (`TouchPadTrackpad.shape`, pure, used by nothing in the app): an input is TouchPadLayout's controls, so none
  moves. The largest trapezoid with curved sides 12 points off everything drawn of every control: widest at one height, never
  wider again above or below it, nowhere narrower than 44 points, corners of 28, 22 or 16 points. Lines and arcs, found exactly
  (where a coin's centre can go, moved out by its radius), and its hit test is its path. Both sides the same, but on an iPhone
  upright, where that costs more than a quarter of it. In the book pose, right of the fold. At most 520 points wide.
- **Left out** under 120 by 88 points or 10,000 square points: an iPhone SE upright alone of the real screens (and the cover
  upright where iOS says nothing of its camera, before iOS 27.1).
- **`form: .plain`**: the other shape on the page, without the parts under View and Menu.
- **The mockup:** `Scripts/trackpad-mockup/build.sh OUT.html` compiles the layout's own files and draws every device from them.
- **Verified:** the `gamepad` check (the pad on 43 screens and in 270 sizes); its 12 new mutants caught, tried with a check cut
  down to the pad's part, not with `mutants.py` whole.
- **Not verified:** the app was not built with the new file. The safe areas of the iPhones the repository had no numbers for
  (11, 11 Pro, 11 Pro Max, Air, 12 Pro Max, 14 Pro Max and theirs) are Apple's as known, not read from a simulator.
- **Waits for Noah:** which shape, what the pad does, its switch's default, the book pose. Wiring it in is the next step.
