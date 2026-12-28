#!/bin/bash
# LaptopFlat (iOSClient/LaptopFlat.swift): Use When Open Flat, the iPhone Duo's laptop layout with the Duo open flat and held
# upright. Which layout the stream screen takes for every hinge, turn, switch and Full Screen; that open flat it is the laptop
# pose's to the point; and the wiring as text.
#   Tests/checks/laptop-flat/run.sh             compile and run the check
#   Tests/checks/laptop-flat/run.sh --mutants   one-line mutants of the rule and of its wiring; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
