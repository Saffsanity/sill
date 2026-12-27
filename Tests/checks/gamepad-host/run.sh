#!/bin/bash
# GamepadHostPolicy and PadReports (Sources/SillHost; docs/game-controller-plan.md §7): the Mac's rules for devices'
# game controllers, and the controller it makes of each. Compiled with StreamProtocol's sources as one module
# (build.sh).
#   Tests/checks/gamepad-host/run.sh             compile and run the check
#   Tests/checks/gamepad-host/run.sh --mutants   one-line mutants of GamepadHostPolicy.swift and PadReports.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
rm -f "$out/check"
"$here/build.sh" "$root" "$out/check"
[ -x "$out/check" ] || { echo "$name: did not compile" >&2; exit 1; }
"$out/check"
