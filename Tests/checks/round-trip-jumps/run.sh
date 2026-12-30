#!/bin/bash
# RoundTripJumps (Sources/SillHost/RoundTripJumps.swift), with what it reads of the Mac (RadioState+Read.swift), as one module
# (module.txt): a device whose round trips jump in most two-second windows, noticed once as it begins and once as it ends.
#   Tests/checks/round-trip-jumps/run.sh             compile and run the check
#   Tests/checks/round-trip-jumps/run.sh --mutants   one-line mutants of RoundTripJumps.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
