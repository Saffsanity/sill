# `stage-placement`

**Checks:** the wait for the window server to show a staged window's placement (PR #497, a window resized
again after a device turns, with Virtual Display): an AX-confirmed resize that commits late with an origin
change, an AX-accepted constrained size, a commit past the one-second deadline, a transient size, a refused
or unavailable AX size, and a window that disappears; a move onto the stage seen in the window list before any
size is written, with one more try, and a window already there never moved or read; the hold on a window's
choice (`StageSelectionHold`: its window and its owner, a refused move held off the stage and fitted where it is, a fit never its end, a
restored window held from a fit to the same size only); a window that something else on the Mac keeps taking back (`StagePull`,
#714): the report's five seconds played for ten minutes with and without the rule, two put back and the third let go, a minute to
the second, each window for itself, sized back in place told from a person's drag, and the coordinator's side read as text. A simulated clock and window list, no real window.
Mutants: `mutants.py`, one place each in StagePlacementWait.swift and in the coordinator's wiring.

**Compiles:** `Sources/SillHost/StagePlacementWait.swift`
