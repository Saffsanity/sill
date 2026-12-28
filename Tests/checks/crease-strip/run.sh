#!/bin/bash
# CreaseStrip (iOSClient/CreaseStrip.swift): the strip of controls in the iPhone Duo's crease over Laptop Keyboard: when it
# shows, where it is, what is on it, what a finger anywhere in its room is for, Aa's ruler, the words; and the wiring as text.
#   Tests/checks/crease-strip/run.sh             compile and run the check
#   Tests/checks/crease-strip/run.sh --mutants   one-line mutants; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
