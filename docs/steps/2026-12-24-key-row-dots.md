**The key row's dots stand under the middle of the whole row (2026-12-24, branch `key-row-dots` from main at c325b0c).**

Noah, 2026-12-24, on the iPhone Duo's inner display held upright: "The next page dots underneath the menu bar isn't
centered, so it looks like it's a second page on the mic button or something."

What was wrong. On the halves' one line with Mic or Camera (`KeyRow.pinned`, `PhoneKeyRow.Pinned`) the row is a line
that slides and Keyboard beside it, which stands still. The dots (`KeyRowDots`) were laid under the middle of the line
that slides, not of the row. On the inner display that line has thirteen caps, so its middle is its seventh cap's: Mic's.
The dots read as Mic's own.

The mend. `PhoneKeyRow.Pinned.dotsShift`: half of Keyboard's cap and of the gap before it, which is how far right of
the line's middle the row's is. `SlidingKeys` draws its dots that far over (`dotsShift`, 0 where the line is the whole
row: a phone's row, the cover's, the halves' pages of F1 to F12). On the inner display they now stand between Mic and
Camera, the row's seventh and eighth caps of fourteen.

Verified: `Tests/checks/phone-key-row` (K11): at six rows the line's middle plus the shift is the row's middle; the
line's own middle on the inner display is a cap's, as he saw; two mutants (no shift, a whole cap) fail it. 170 pass.

Not verified: nothing was drawn. No photo of the inner display with the row was made, and the iOS app was not built
here (GitHub's check builds it). For Noah: on the Duo open and upright, with Mic or Camera in the row and Spotlight or
F1 to F12 making it slide, the dots are under the middle of the row.
