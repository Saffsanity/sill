#!/bin/bash
# ButtonHold and PointerDelta (Sources/SillHost/ButtonHold.swift, branch game-touch): a device's button stays
# down on the Mac at least 50 ms, whatever comes after its up waits behind it in order, a down never waits for
# the rule, and a move or a drag carries the pointer's travel in whole points. Scenarios with the exact times,
# then 20,000 random sessions against a model. Compiled with StreamProtocol's sources as one module (build.sh).
#   Tests/checks/button-hold/run.sh             compile and run the check
#   Tests/checks/button-hold/run.sh --mutants   one-line mutants of ButtonHold.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
rm -f "$out/check"
"$here/build.sh" "$root" "$out/check"
[ -x "$out/check" ] || { echo "$name: did not compile" >&2; exit 1; }
"$out/check"
