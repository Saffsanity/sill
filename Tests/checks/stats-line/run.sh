#!/bin/bash
# The Mac's one-second line in Sill.log (Sources/SillHost/Stats.swift) and what Sill uses of the processor
# (Sources/StreamProtocol/ProcessorUse.swift), as one module (module.txt).
#   Tests/checks/stats-line/run.sh             compile and run the check
#   Tests/checks/stats-line/run.sh --mutants   one-line mutants; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
