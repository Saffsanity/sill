# `stage-placement`

**Checks:** A delayed AX-confirmed resize with an origin change, an AX-accepted
constrained size, a commit past the deadline, refused or unavailable AX sizing,
and a disappearing window, moves into the stage that commit late or never, and\nthe selection holds for a refused move or an unchanged viewport. A simulated clock and window list exercise the host's
placement wait without a real window.

**Compiles:** `Sources/SillHost/StagePlacementWait.swift`.

Run with `Tests/checks/run-all.sh stage-placement`.
