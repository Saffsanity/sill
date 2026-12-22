#!/bin/bash
# PointerDelta and PointerTravel (Sources/SillHost/PointerDelta.swift), issue #481: the travel a device's pointer move
# and drag carry, as a mouse's do; where it is counted from; that a stroke's travels add up to where it went.
#   Tests/checks/pointer-delta/run.sh             compile and run the check
#   Tests/checks/pointer-delta/run.sh --mutants   one-line mutants of PointerDelta.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
