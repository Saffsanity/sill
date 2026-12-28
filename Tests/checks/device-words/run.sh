#!/bin/bash
# No sentence of Sill for iPhone and iPad says iOS or iPhone on an iPad, or iPad on an iPhone. Python alone: reads files,
# builds nothing.
#   Tests/checks/device-words/run.sh             the rules
#   Tests/checks/device-words/run.sh --mutants   each rule broken in a copy must be caught (seconds)
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/check.py" "$root"
