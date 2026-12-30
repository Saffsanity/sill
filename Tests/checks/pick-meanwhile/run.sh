#!/bin/bash
# PickMeanwhile (Sources/SillHost/PickMeanwhile.swift): a device's second tap while the first window still opens; random taps
# over a stand-in of the coordinator's way, and StreamCoordinator.swift's use of it, read as text.
#   Tests/checks/pick-meanwhile/run.sh             compile and run the check
#   Tests/checks/pick-meanwhile/run.sh --mutants   one-line mutants of the rule and of its use; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
rm -f "$out/check"
swiftc -O Sources/SillHost/PickMeanwhile.swift "$here/main.swift" -o "$out/check"
"$out/check" Sources/SillHost/StreamCoordinator.swift
