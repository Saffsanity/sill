#!/bin/bash
# CatalogHold (Sources/SillHost/CatalogHold.swift): the picture before the icons, for a device away from home (issues
# #427 and #484): what waits and in which order it goes, the rounds, the device's reports, a model of slow, relayed and
# good paths against everything at once as it was, and its wiring in StreamServer.swift read as text.
# Compiled with the files in module.txt as one module (../module.py).
#   Tests/checks/catalog-hold/run.sh             compile and run the check
#   Tests/checks/catalog-hold/run.sh --mutants   one-line mutants of the rule and its wiring; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
