#!/bin/bash
# EvenCap (Sources/SillHost/EvenCap.swift) on its own: which of a display's frames a slower stream takes, evenly apart, against
# a model of a display, its capture and the timer that sends a frame held for its slot.
#   Tests/checks/even-cap/run.sh             compile and run the check
#   Tests/checks/even-cap/run.sh --mutants   one-line mutants of EvenCap.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
rm -f "$out/check"
swiftc -O Sources/SillHost/EvenCap.swift Sources/SillHost/StreamRate.swift "$here/main.swift" -o "$out/check"
"$out/check"
