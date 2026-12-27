#!/bin/bash
# LastRun (Sources/SillHost/LastRun.swift), compiled with StreamProtocol's SafeText (module.txt): how the last run of Sill
# for Mac ended, said at the next launch (issue #380).
#   Tests/checks/last-run/run.sh             compile and run the check
#   Tests/checks/last-run/run.sh --mutants   one-line mutants of LastRun.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
