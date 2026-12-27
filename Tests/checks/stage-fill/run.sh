#!/bin/bash
# StageFill (Sources/SillHost/StageFill.swift; issue #518, on pull request #385): what a window whose app will not make it
# as small as the device's picture is asked for next, played against apps that answer at once, late, never, with a least
# size, a fixed side, a grid, with the stage's own wait (StagePlacementWait) on a simulated clock; the hold on an app that
# does not keep the size; the room its display leaves; FillPictureWords, the switch's words on both sides; and, read from
# the repository, that the stage and the fit on the Mac's own screen ask by it.
# Compiled with the files in module.txt as one module.
#   Tests/checks/stage-fill/run.sh             compile and run the check
#   Tests/checks/stage-fill/run.sh --mutants   one-line mutants of StageFill.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
