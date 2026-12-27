#!/bin/bash
# Kind 55 (Sources/StreamProtocol/Gamepad.swift; docs/game-controller-plan.md §8): game controllers' messages on the
# wire. Compiled with StreamProtocol's sources as one module.
#   Tests/checks/gamepad-wire/run.sh             compile and run the check
#   Tests/checks/gamepad-wire/run.sh --mutants   one-line mutants of Gamepad.swift and the flags; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
rm -f "$out/check"
swiftc -O -wmo Sources/StreamProtocol/*.swift "$here/main.swift" -o "$out/check" 2>&1 | grep -E "error" || true
[ -x "$out/check" ] || { echo "$name: did not compile" >&2; exit 1; }
"$out/check"
