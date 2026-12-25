**The gamepad check holds a lower way of the D-pad on its lines (2026-12-24, branch `gamepad-dpad-wrap` from main at c325b0c).**
A check alone: no app code changed.

What: `Tests/checks/gamepad/main.swift` gained two rows. `TouchPadLayout.dpad(offset:radius:was:)` keeps the way a thumb holds
until it is `dpadStay` (5°) past the line to the next, and measures how far it is from the held way's angle with
`remainder(dividingBy: 360)`. The lower ways need that: down is -90° to `atan2` and 270° as the sixth of the eight ways, a whole
turn apart. No row held a lower way on one of its lines (the rows that did held right, right and up, or left at ±180°, where a
thumb past the line and one that never held give the same way), so the mutant "the D-pad's angle not wrapped" got through: 146 of
147 in the whole run of the controller's mutants on 2026-12-24, on a branch that changes none of this, and so on main.

The rows: left held at -155°, down at -65° and -115°, down and right at -20° stay (each 2.5° past its line); at -151°, -61° and
-119° the next way is taken (4° past the hold).

Verified and not: in the pull request.
