#!/bin/bash
# GamepadPolicy (iOSClient; docs/game-controller-plan.md §6.2): when a device's game controllers' states go to the
# Mac, how fast, and every word the device shows of them. Compiled with StreamProtocol's sources as one module
# (build.sh).
#   Tests/checks/gamepad/run.sh             compile and run the check
#   Tests/checks/gamepad/run.sh --mutants   one-line mutants of GamepadPolicy.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
rm -f "$out/check"
"$here/build.sh" "$root" "$out/check"
[ -x "$out/check" ] || { echo "$name: did not compile" >&2; exit 1; }
"$out/check"
