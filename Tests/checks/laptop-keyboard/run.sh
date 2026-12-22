#!/bin/bash
# LaptopKeyboard (iOSClient/LaptopKeyboard.swift) and KeyLegends (StreamProtocol): when Sill's own keyboard shows in the
# iPhone Duo's laptop pose (issue #403), its board, which key a finger is for, what stands on the caps, the words.
#   Tests/checks/laptop-keyboard/run.sh             compile and run the check
#   Tests/checks/laptop-keyboard/run.sh --mutants   one-line mutants of the two files; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
