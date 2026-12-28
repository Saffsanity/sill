**A window that does not go to Sill's display is fitted to the device where it is (2026-12-25, branch `refused-move-fit` from main at 91f081a).**

Found by the review of the Mac app of 2026-12-21 (host finding 3), still in main. With Virtual Display on, a window whose
app is too busy to move it, or refuses, streams from its own place. The hold that keeps Sill from trying the move again at
every turn (PR #497, `StageSelectionHold`) also kept it from being sized: it stayed at its Mac size, small and
letterboxed, and turning the device or changing the text size did nothing until it was picked again. Before that pull
request such a window was fitted as in regular mode; it is again. The move itself is still not tried again until the
window is picked, as that pull request meant.

- `blocksFitting` is false for a refused move, and a fit does not end that hold (`endsWithFit`).
- A device's new panel or text size fits a held window (`applyViewportToActiveWindow` goes on to `fitToViewport`).
- It goes back to its own frame when it stops streaming, as every window Sill sized does (`fits`).

Verified: `stage-placement` with the new rows; StreamCoordinator.swift type-checked with its module. Not verified: the
three new or turned mutants (listed; heavy work waited for Noah's test), and a real window that refuses the move: that
needs Sill's display on a real screen.

**Run afterwards (2026-12-25, with main at ca88bff merged).** The release build; every mutant of `stage-placement`, 17 of 17.
