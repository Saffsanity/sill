#!/bin/bash
# LaptopKeys (iOSClient/LaptopKeys.swift): fingers on Sill's own keyboard in the laptop pose (issue #403), and every event
# that goes to the Mac for them, against a Mac that must never have a key pressed twice, left down, or told a false modifier.
#   Tests/checks/laptop-keys/run.sh             compile and run the check
#   Tests/checks/laptop-keys/run.sh --mutants   one-line mutants of LaptopKeys.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
