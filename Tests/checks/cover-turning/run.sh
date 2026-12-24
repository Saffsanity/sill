#!/bin/bash
# CoverTurning (iOSClient/CoverTurning.swift): which ways up Sill takes on the closed iPhone Duo (sideways only with the
# hinge at the bottom, unless Hinge Down When Sideways is off), and that the app asks UIKit by it. Compiled with
# DuoPosture.swift, whose hinge it takes.
#   Tests/checks/cover-turning/run.sh             compile and run the check
#   Tests/checks/cover-turning/run.sh --mutants   one-line mutants of the rule and its wiring; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
swiftc -O iOSClient/CoverTurning.swift iOSClient/DuoPosture.swift "$here/main.swift" -o "$out/check"
"$out/check" "$root/iOSClient"
