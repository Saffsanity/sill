#!/bin/bash
# ChipCorner (iOSClient/ChipCorner.swift): how far the chip over the picture begins from its edge, past the recording's light,
# compiled with StreamProtocol (module.txt).
#   Tests/checks/chip-corner/run.sh             compile and run the check
#   Tests/checks/chip-corner/run.sh --mutants   one-line mutants of ChipCorner.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
