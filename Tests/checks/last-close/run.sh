#!/bin/bash
# LastClose (iOSClient/LastClose.swift), compiled with StreamProtocol's SafeText (module.txt): how the last run of Sill on
# an iPhone or iPad ended when nobody ended it, and what "Copy Details for Support" copies of it (issue #526).
#   Tests/checks/last-close/run.sh             compile and run the check
#   Tests/checks/last-close/run.sh --mutants   one-line mutants of LastClose.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
