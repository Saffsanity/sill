#!/bin/bash
# The ten seconds a new pairing's session has (StreamClient.afterPairingWatch): what the person does next ends them. Python alone: reads files, builds nothing.
#   Tests/checks/after-pairing/run.sh             the rules
#   Tests/checks/after-pairing/run.sh --mutants   each broken in a copy must be caught (a second)
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/rules.py" "$root"
