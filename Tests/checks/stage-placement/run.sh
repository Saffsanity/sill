#!/bin/bash
# StagePlacementWait (Sources/SillHost/StagePlacementWait.swift, PR #497) on its own: the wait for the window
# server to show a staged placement or a refit after a turn, the move onto the stage seen before any size write,
# and the hold on a window whose move was refused, against a simulated clock and window list.
#   Tests/checks/stage-placement/run.sh             compile and run the check
#   Tests/checks/stage-placement/run.sh --mutants   one-place mutants of StagePlacementWait.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
swiftc -O Sources/SillHost/StagePlacementWait.swift "$here/main.swift" -o "$out/check"
"$out/check"
