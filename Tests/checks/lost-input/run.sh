#!/bin/bash
# What becomes of a device's input that goes nowhere: each way out has its counter and, once a session, its line.
#   Tests/checks/lost-input/run.sh             read the input's way through the source, compile and run the check
#   Tests/checks/lost-input/run.sh --mutants   one-line mutants of the source; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 -I "$here/scan.py" "$root"
python3 "$here/../module.py" "$name" "$root" "$out/check"
