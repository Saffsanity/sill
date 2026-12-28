#!/bin/bash
# OwnApp (Sources/SillHost/OwnApp.swift) and SillItself (Sources/StreamProtocol/SillItself.swift): Sill for Mac never opens, moves or
# asks itself for a device; and rules.py, that every place in the host goes through them.
#   Tests/checks/own-app/run.sh             compile and run the check
#   Tests/checks/own-app/run.sh --mutants   one-place mutants of the rules and of the sources that use them; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
python3 "$here/rules.py"
